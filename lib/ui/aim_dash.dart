// aim_dash.dart — จอแข่งอีก 2 แบบ (หน้าตาแนวหน้าปัดรถแข่ง)
//  aimdark : จอดำ · เกียร์ตัวใหญ่ซ้าย · ความเร็ว + รอบมุมขวาบน · แถบรอบโค้งสีขาว (เกินรอบตัด = แดง) · 5 ช่องค่าด้านล่าง
//  aimlight: จอฟ้าอ่อน · แถบรอบโค้งสีเงินเต็มความกว้าง · กล่องเกียร์ขวา · 7 ช่องค่า
//  ทั้งสองหน้า: ไฟเปลี่ยนเกียร์ด้านบน · ไฟเตือนด้านข้าง · แตะช่องไหนก็ได้ = เลือกค่า (เวลารอบ / ค่ารถ)
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart' hide Text;

import '../data/hub.dart';
import '../data/laptimer.dart' show fmtLap;
import '../i18n.dart';
import 'lap_dash.dart' show dashVal, pickDashValue;
import 'live.dart';
import 'ui_theme.dart';

const _kDarkKey = 'aimDarkSlots';
const _kDarkDef = ['m:SPEED', 'm:RPM', 'lap:no', 'lap:cur', 'm:IAT', 'm:COOLANT', 'm:VOLT', 'info', 'clock'];
const _kLightKey = 'aimLightSlots';
const _kLightDef = ['m:SPEED', 'm:RPM', 'lap:no', 'lap:cur', 'm:IAT', 'm:COOLANT', 'm:VOLT', 'info', 'clock'];

const _tab = [FontFeature.tabularFigures()];

// ---------------------------------------------------------------------
//  แถบรอบโค้ง: ซ้ายล่างโค้งขึ้นแล้ววิ่งตรงไปทางขวา · เติมตามรอบ · เกินรอบตัด = แดง · เลขพัน (1 2 3 …) ใต้แถบ
// ---------------------------------------------------------------------
class _RpmArc extends CustomPainter {
  _RpmArc({required this.rpm, required this.max, required this.red, required this.fill, required this.track, required this.tick, required this.labelsAbove});
  final double rpm;
  final int max, red;
  final Color fill, track, tick;
  final bool labelsAbove;

  @override
  void paint(Canvas c, Size sz) {
    final w = sz.width, h = sz.height;
    final lab = h * 0.26; // ที่ให้ตัวเลข
    final top = labelsAbove ? lab : 0.0, bot = labelsAbove ? h : h - lab;
    final bh = (bot - top) * 0.42; // ความหนาแถบช่วงตรง
    final x0 = w * 0.16; // ปลายช่วงโค้ง
    // ขอบบนของแถบ: เริ่มต่ำซ้ายสุด โค้งขึ้นถึงด้านบนที่ x0
    double upper(double x) {
      if (x >= x0) return top;
      final t = x / x0;
      final e = 1 - math.pow(1 - t, 2.2).toDouble();
      return bot - (bot - top) * e;
    }

    Path band(double xEnd) {
      final p = Path()..moveTo(0, bot);
      for (var x = 0.0; x <= xEnd; x += 2) {
        p.lineTo(x, upper(x));
      }
      p.lineTo(xEnd, upper(xEnd));
      // ขอบล่าง: ช่วงตรงหนา bh · ช่วงโค้งบางลงจนเหลือ 0 ที่ซ้ายสุด
      for (var x = xEnd; x >= 0; x -= 2) {
        final u = upper(x);
        p.lineTo(x, math.min(bot, u + bh));
      }
      p.close();
      return p;
    }

    c.drawPath(band(w), Paint()..color = track);
    final fx = (rpm / max).clamp(0.0, 1.0) * w;
    final rx = (red / max).clamp(0.0, 1.0) * w;
    if (fx > 0) {
      c.save();
      c.clipRect(Rect.fromLTWH(0, 0, math.min(fx, rx), h));
      c.drawPath(band(w), Paint()..color = fill);
      c.restore();
      if (fx > rx) {
        c.save();
        c.clipRect(Rect.fromLTRB(rx, 0, fx, h));
        c.drawPath(band(w), Paint()..color = const Color(0xFFE3201B));
        c.restore();
      }
    }
    // เส้นแดงช่วงรอบตัดใต้แถบ
    final redY = math.min(bot, upper(rx) + bh) + 3;
    c.drawLine(Offset(rx, redY), Offset(w, redY), Paint()
      ..color = const Color(0xFFE3201B)
      ..strokeWidth = 4);
    // ขีดทุก 1000 รอบ + เลข
    final fs = lab * 0.62;
    for (var k = 1; k * 1000 <= max; k++) {
      final x = k * 1000 / max * w;
      final u = upper(x), th = math.min(bot, u + bh) - u;
      c.drawLine(Offset(x, u), Offset(x, u + th), Paint()
        ..color = tick
        ..strokeWidth = 1.5);
      final tp = TextPainter(
          text: TextSpan(text: '$k', style: TextStyle(color: tick, fontSize: fs, fontWeight: FontWeight.w900, fontFamily: Ui.numFont)),
          textDirection: TextDirection.ltr)
        ..layout();
      final ty = labelsAbove ? u - tp.height - 2 : u + th + 4;
      tp.paint(c, Offset((x - tp.width / 2).clamp(0, w - tp.width), ty));
    }
  }

  @override
  bool shouldRepaint(covariant _RpmArc o) => o.rpm != rpm || o.max != max || o.red != red || o.fill != fill;
}

/// ไฟเปลี่ยนเกียร์ด้านบน (เขียว → เหลือง → แดง · ถึงรอบตัด = กระพริบน้ำเงิน)
Widget _shiftLeds(Frame f, {int n = 10, double sz = 14, List<Color>? cols}) {
  final blink = (f.time * 8).floor().isEven;
  final span = (f.redline - f.shiftStart).clamp(1, 100000);
  final lit = (((f.rpm - f.shiftStart) / span).clamp(0.0, 1.0) * n).ceil();
  Color colOf(int i) {
    if (cols != null) return cols[(i * cols.length / n).floor().clamp(0, cols.length - 1)];
    return i < n * 0.3 ? const Color(0xFF2BD43B) : (i < n * 0.7 ? const Color(0xFFFFD21A) : const Color(0xFFFF2A1F));
  }

  return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
    for (var i = 0; i < n; i++) _led(f.atRedline ? const Color(0xFF2F7BFF) : colOf(i), f.atRedline ? blink : i < lit, sz),
  ]);
}

Widget _led(Color c, bool on, double sz) => Container(
      width: sz * 1.5,
      height: sz,
      margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
      decoration: BoxDecoration(
        color: on ? c : c.withAlpha(40),
        borderRadius: BorderRadius.circular(sz),
        boxShadow: on ? [BoxShadow(color: c.withAlpha(160), blurRadius: 10)] : null,
      ),
    );

/// ไฟเตือนด้านข้าง (น้ำร้อน / แบตต่ำ / รอบตัด)
List<(Color, bool)> _warns(Frame f) {
  final blink = (f.time * 8).floor().isEven;
  return [
    (const Color(0xFFFF2A1F), f.ectHot),
    (const Color(0xFFFFD21A), (f.volt ?? 14) < 12.3),
    (const Color(0xFF2BD43B), f.atRedline && blink),
  ];
}

/// แถบล่าง: 2 ช่องเล็ก (ซ้าย = slot 7 · ขวา = slot 8) แตะเลือกค่าได้เหมือนช่องอื่น
Widget _barSlot(BuildContext context, DataHub hub, Frame f, String key, List<String> def, int i, Color fg, {bool right = false}) {
  final id = hub.settings.dashSlots(key, def)[i];
  String txt;
  if (id == 'info' && !hub.lap.active) {
    txt = tr('กด START ในหน้าจับเวลา (หรือจากพิท) · แตะช่องเพื่อเลือกค่า');
  } else {
    final (v, lab, unit, _) = dashVal(hub, f, id);
    txt = id == 'info' || id == 'clock' ? v : '$lab  $v${unit.isEmpty ? '' : ' $unit'}';
  }
  return GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () async {
      final p = await pickDashValue(context, hub, id);
      if (p != null) hub.settings.setDashSlot(key, def, i, p);
    },
    onLongPress: () async {
      final p = await pickDashValue(context, hub, id);
      if (p != null) hub.settings.setDashSlot(key, def, i, p);
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text(txt,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: right ? TextAlign.right : TextAlign.left,
          style: TextStyle(color: fg, fontSize: 14, fontWeight: FontWeight.w800, fontFeatures: _tab)),
    ),
  );
}


/// ช่องค่า: ตัวเลขใหญ่ + หน่วยเล็ก · ชื่อค่าใต้ตัวเลข · แตะ = เลือกค่า
class _Cell extends StatelessWidget {
  const _Cell({required this.hub, required this.f, required this.keyName, required this.def, required this.i, required this.fg, required this.sub, this.bg, this.border, this.align = Alignment.centerRight});
  final DataHub hub;
  final Frame f;
  final String keyName;
  final List<String> def;
  final int i;
  final Color fg, sub;
  final Color? bg, border;
  final Alignment align;

  @override
  Widget build(BuildContext context) {
    final id = hub.settings.dashSlots(keyName, def)[i];
    final (v, lab, unit, extra) = dashVal(hub, f, id);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () async {
        final p = await pickDashValue(context, hub, id);
        if (p != null) hub.settings.setDashSlot(keyName, def, i, p);
      },
      onLongPress: () async {
        final p = await pickDashValue(context, hub, id);
        if (p != null) hub.settings.setDashSlot(keyName, def, i, p);
      },
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
          border: border == null ? null : Border.all(color: border!, width: 1.5),
        ),
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.contain,
              alignment: align,
              child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text(v, style: TextStyle(color: fg, fontSize: 60, fontWeight: FontWeight.w900, fontFamily: Ui.numFont, height: 1, fontFeatures: _tab)),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Text(unit, style: TextStyle(color: fg, fontSize: 22, fontWeight: FontWeight.w800)),
                ],
                if (extra != null) ...[
                  const SizedBox(width: 8),
                  Text(extra, style: TextStyle(color: fg, fontSize: 24, fontWeight: FontWeight.w900, fontFamily: Ui.numFont)),
                ],
              ]),
            ),
          ),
          Text(lab.toUpperCase(),
              textAlign: align == Alignment.centerRight ? TextAlign.right : TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: sub, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1)),
        ]),
      ),
    );
  }
}

// =====================================================================
//  หน้า 1: จอดำ
// =====================================================================
class AimDarkPage extends StatelessWidget {
  const AimDarkPage({super.key, required this.hub});
  final DataHub hub;

  @override
  Widget build(BuildContext context) => LiveBuilder(
        hub: hub,
        builder: (ctx, f) {
          Widget cell(int i, {Alignment a = Alignment.centerRight}) =>
              _Cell(hub: hub, f: f, keyName: _kDarkKey, def: _kDarkDef, i: i, fg: Colors.white, sub: Colors.white70, align: a);
          final w = _warns(f);
          return Container(
            color: Colors.black,
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
            child: Column(children: [
              _shiftLeds(f, n: 10, sz: 14),
              const SizedBox(height: 4),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      // ---- เกียร์ + ความเร็ว + รอบ ----
                      Expanded(
                        flex: 30,
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(
                            flex: 30,
                            child: FittedBox(
                              alignment: Alignment.centerLeft,
                              child: Text(f.gear,
                                  style: const TextStyle(color: Colors.white, fontSize: 200, fontWeight: FontWeight.w900, height: 1)),
                            ),
                          ),
                          Expanded(flex: 35, child: cell(0)),
                          const SizedBox(width: 6),
                          Expanded(flex: 35, child: cell(1)),
                        ]),
                      ),
                      // ---- แถบรอบโค้ง ----
                      Expanded(
                        flex: 26,
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: _RpmArc(
                              rpm: f.rpm, max: f.maxRpm, red: f.redline, fill: Colors.white, track: const Color(0xFF1E2024), tick: Colors.white, labelsAbove: false),
                        ),
                      ),
                      const SizedBox(height: 4),
                      // ---- ช่องค่า: แถว 1 (2 ช่อง) · แถว 2 (3 ช่อง) ----
                      Expanded(
                        flex: 20,
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const Spacer(flex: 1),
                          Expanded(flex: 1, child: cell(2)),
                          const SizedBox(width: 6),
                          Expanded(flex: 1, child: cell(3)),
                        ]),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        flex: 20,
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(child: cell(4)),
                          const SizedBox(width: 6),
                          Expanded(child: cell(5)),
                          const SizedBox(width: 6),
                          Expanded(child: cell(6)),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Column(mainAxisAlignment: MainAxisAlignment.center, children: [for (final x in w) _led(x.$1, x.$2, 14)]),
                ]),
              ),
              // ---- แถบข้อมูลล่าง ----
              Container(
                color: const Color(0xFF15305A),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                child: Row(children: [
                  Expanded(flex: 7, child: _barSlot(context, hub, f, _kDarkKey, _kDarkDef, 7, Colors.white)),
                  const SizedBox(width: 10),
                  Expanded(flex: 3, child: _barSlot(context, hub, f, _kDarkKey, _kDarkDef, 8, Colors.white, right: true)),
                ]),
              ),
            ]),
          );
        },
      );
}

// =====================================================================
//  หน้า 2: จอฟ้า
// =====================================================================
class AimLightPage extends StatelessWidget {
  const AimLightPage({super.key, required this.hub});
  final DataHub hub;

  @override
  Widget build(BuildContext context) => LiveBuilder(
        hub: hub,
        builder: (ctx, f) {
          const ink = Color(0xFF0E2A4A), soft = Color(0xFF4B6684), box = Color(0x33FFFFFF), line = Color(0x99FFFFFF);
          Widget cell(int i) => _Cell(hub: hub, f: f, keyName: _kLightKey, def: _kLightDef, i: i, fg: ink, sub: soft, bg: box, border: line);
          final w = _warns(f);
          final blink = (f.time * 8).floor().isEven;
          return Container(
            color: Colors.black,
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
            child: Column(children: [
              _shiftLeds(f, n: 14, sz: 12, cols: const [
                Color(0xFFFFFFFF), Color(0xFF2BD43B), Color(0xFFFFD21A), Color(0xFFFF8A1F), Color(0xFFFF2A1F), Color(0xFFD23CFF), Color(0xFF2F9BFF),
              ]),
              const SizedBox(height: 4),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  // ไฟซ้าย: เร็ว/ช้ากว่ารอบดีสุด
                  Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < 3; i++) _led((hub.lap.liveDelta ?? 0) <= 0 ? const Color(0xFF2BD43B) : const Color(0xFFFF2A1F), _deltaLit(hub) > i, 13),
                  ]),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        gradient: const LinearGradient(
                            begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFDDE9F4), Color(0xFFA9C3DD), Color(0xFF8FB0D0)]),
                      ),
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(
                          flex: 30,
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: _RpmArc(
                                rpm: f.rpm, max: f.maxRpm, red: f.redline, fill: Colors.white, track: const Color(0xFF7F97B0), tick: ink, labelsAbove: true),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Expanded(
                          flex: 46,
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Expanded(
                              flex: 70,
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  Expanded(flex: 42, child: cell(0)),
                                  const SizedBox(width: 6),
                                  Expanded(flex: 58, child: cell(1)),
                                ])),
                                const SizedBox(height: 6),
                                Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  Expanded(flex: 42, child: cell(2)),
                                  const SizedBox(width: 6),
                                  Expanded(flex: 58, child: cell(3)),
                                ])),
                              ]),
                            ),
                            const SizedBox(width: 8),
                            // กล่องเกียร์
                            Expanded(
                              flex: 30,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: f.atRedline && blink ? const Color(0xFFE3201B) : ink, width: 4),
                                ),
                                child: FittedBox(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    child: Text(f.gear, style: const TextStyle(color: ink, fontSize: 200, fontWeight: FontWeight.w900, height: 1.05)),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          flex: 22,
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Expanded(child: cell(4)),
                            const SizedBox(width: 6),
                            Expanded(child: cell(5)),
                            const SizedBox(width: 6),
                            Expanded(child: cell(6)),
                          ]),
                        ),
                        const SizedBox(height: 2),
                        Row(children: [
                          Expanded(flex: 7, child: _barSlot(context, hub, f, _kLightKey, _kLightDef, 7, ink)),
                          const SizedBox(width: 10),
                          Expanded(flex: 3, child: _barSlot(context, hub, f, _kLightKey, _kLightDef, 8, ink, right: true)),
                        ]),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Column(mainAxisAlignment: MainAxisAlignment.center, children: [for (final x in w) _led(x.$1, x.$2, 13)]),
                ]),
              ),
            ]),
          );
        },
      );
}

int _deltaLit(DataHub hub) {
  final d = hub.lap.liveDelta;
  if (d == null) return 0;
  final a = d.abs();
  return a >= 0.6 ? 3 : a >= 0.25 ? 2 : a >= 0.05 ? 1 : 0;
}
