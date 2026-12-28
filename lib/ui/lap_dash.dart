import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart' hide Text;

import '../data/hub.dart';
import '../data/laptimer.dart' show fmtLap;
import '../data/services.dart' show kGMetrics, metricOn, gInfo, gInfoRaw, gVal, gDec, metricDec;
import '../data/units.dart' show unitConv;
import '../i18n.dart';
import 'live.dart';
import 'ui_theme.dart';

// ======================================================================
//  จอแข่ง (แบบหน้าปัด AiM): ไฟเปลี่ยนเกียร์ด้านบน · ไฟข้างซ้าย = เร็ว/ช้ากว่ารอบดีสุด · ไฟข้างขวา = เตือน
//  ซ้าย 2 ช่อง (ขาว / ดำ) · ขวา 3 ช่อง (เหลือง / แดง / เขียว) · แตะช่องไหนก็ได้ = เลือกค่าที่จะดู
//  กด START จับเวลา → แอปสลับมาหน้านี้เอง
// ======================================================================

/// ตัวเลือกของแต่ละช่อง: 'lap:…' = เวลารอบ · 'gear' · 'm:<ชื่อค่า>' = ค่ารถ
const kLapDashLap = [
  ('lap:cur', 'Lap Time', 'เวลารอบนี้'),
  ('lap:pred', 'Predictive Time', 'เวลาคาดการณ์ (ดีสุด + ส่วนต่างตอนนี้)'),
  ('lap:best', 'Best Time', 'รอบดีสุด'),
  ('lap:last', 'Last Lap', 'รอบล่าสุด'),
  ('lap:delta', 'Delta', 'เร็ว/ช้ากว่ารอบดีสุด ตอนนี้'),
  ('lap:no', 'Lap', 'รอบที่'),
  ('lap:sec', 'Sector', 'ช่วง (sector)'),
  ('gear', 'Gear', 'เกียร์'),
  ('info', 'Info', 'สนาม · รอบที่ · รอบล่าสุด · sector'),
  ('clock', 'Clock', 'นาฬิกา'),
];

const _kBg = [Colors.white, Colors.black, Color(0xFFF2D21B), Color(0xFFE3201B), Color(0xFF1DB954)];
const _kFg = [Colors.black, Colors.white, Colors.black, Colors.white, Colors.white];

class LapDashPage extends StatelessWidget {
  const LapDashPage({super.key, required this.hub});
  final DataHub hub;

  @override
  Widget build(BuildContext context) => LiveBuilder(hub: hub, builder: (ctx, f) => _Dash(hub: hub, f: f));
}

class _Dash extends StatelessWidget {
  const _Dash({required this.hub, required this.f});
  final DataHub hub;
  final Frame f;

  /// (ค่า, ชื่อช่อง, หน่วย, ค่าย่อยใต้ตัวเลข)
  (String, String, String, String?) _val(String id) {
    final lt = hub.lap, s = hub.settings;
    final best = lt.cur?.best?.ms;
    switch (id) {
      case 'lap:cur':
        final c = lt.curMs;
        return (lt.active ? (c == null ? 'OUT' : fmtLap(c)) : '--:--.--', 'Lap Time', '', null);
      case 'lap:pred':
        final d = lt.liveDelta;
        final p = best == null || d == null ? null : best + (d * 1000).round();
        return (fmtLap(p), 'Predictive Time', '', d == null ? null : '${d >= 0 ? '+' : '−'}${d.abs().toStringAsFixed(2)}');
      case 'lap:best':
        return (fmtLap(best), 'Best Time', '', null);
      case 'lap:last':
        final ld = lt.lastLapDelta;
        return (fmtLap(lt.lastLapMs), 'Last Lap', '', ld == null ? null : '${ld >= 0 ? '+' : '−'}${ld.abs().toStringAsFixed(2)}');
      case 'lap:delta':
        final d = lt.liveDelta;
        return (d == null ? '--.--' : '${d >= 0 ? '+' : '−'}${d.abs().toStringAsFixed(2)}', 'Delta', 's', null);
      case 'lap:no':
        return (lt.active ? '${lt.lapNo}' : '-', 'Lap', '', null);
      case 'lap:sec':
        return (lt.active ? 'S${lt.curSector + 1}' : '-', 'Sector', '', null);
      case 'gear':
        return (f.gear, 'Gear', '', null);
      case 'info':
        return (
          lt.active ? '${lt.cur?.trackName ?? ''} · L${lt.lapNo} · ${fmtLap(lt.lastLapMs)} · S${lt.curSector + 1}' : '-',
          'Info',
          '',
          null
        );
      case 'clock':
        final n = DateTime.now();
        return ('${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')}', 'Clock', '', null);
    }
    if (id.startsWith('m:')) {
      final name = id.substring(2);
      for (final m in kGMetrics) {
        if (!metricOn(m, s)) continue;
        final (lab, unit, _, _) = gInfo(m, s);
        if (m.name != name && lab != name) continue;
        // RPM / ความเร็ว ใช้ค่าที่ทำให้นุ่มแล้ว (ตัวเลขไม่สั่น)
        final v = m.name == 'RPM'
            ? f.rpm
            : m.name == 'SPEED'
                ? (unitConv('SPEED', gInfoRaw(m, s).$2, metricDec(m), s)?.raw(f.speed) ?? f.speed)
                : gVal(m, hub.data, s);
        return (v == null || !v.isFinite ? '-' : v.toStringAsFixed(gDec(m, s)), lab, unit, null);
      }
      return ('-', name, '', null);
    }
    return ('-', id, '', null);
  }

  Future<void> _pick(BuildContext context, int slot) async {
    final pick = await pickDashValue(context, hub, hub.settings.lapDashSlots[slot]);
    if (pick != null) hub.settings.setLapDashSlot(slot, pick);
  }

  Widget _box(BuildContext context, int slot, {bool border = false}) {
    final id = hub.settings.lapDashSlots[slot];
    final (v, lab, unit, sub) = _val(id);
    final fg = _kFg[slot];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _pick(context, slot),
      onLongPress: () => _pick(context, slot),
      child: Container(
        decoration: BoxDecoration(color: _kBg[slot], border: border ? Border.all(color: Colors.white, width: 3) : null),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Row(children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.contain,
                  alignment: Alignment.centerRight,
                  child: Text(v,
                      style: TextStyle(
                          color: fg, fontWeight: FontWeight.w900, fontFamily: Ui.numFont, height: 1, fontFeatures: const [FontFeature.tabularFigures()])),
                ),
              ),
              if (sub != null) ...[
                const SizedBox(width: 8),
                Text(sub, style: TextStyle(color: fg, fontSize: 26, fontWeight: FontWeight.w900, fontFamily: Ui.numFont)),
              ],
            ]),
          ),
          Row(children: [
            Expanded(child: Text(lab, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w800))),
            if (unit.isNotEmpty) Text(unit, style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w800)),
          ]),
        ]),
      ),
    );
  }

  Widget _led(Color c, bool on, double sz) => Container(
        width: sz * 1.9,
        height: sz,
        margin: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: on ? c : c.withAlpha(35),
          borderRadius: BorderRadius.circular(sz),
          boxShadow: on ? [BoxShadow(color: c.withAlpha(150), blurRadius: 10)] : null,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final lt = hub.lap;
    final blink = (f.time * 8).floor().isEven;
    // ---- ไฟเปลี่ยนเกียร์ 10 ดวง ----
    const n = 10;
    final span = (f.redline - f.shiftStart).clamp(1, 100000);
    final lit = (((f.rpm - f.shiftStart) / span).clamp(0.0, 1.0) * n).ceil();
    final top = [
      for (var i = 0; i < n; i++)
        f.atRedline
            ? _led(const Color(0xFF2F7BFF), blink, 16)
            : _led(i < 3 ? const Color(0xFF2BD43B) : (i < 7 ? const Color(0xFFFFD21A) : const Color(0xFFFF2A1F)), i < lit, 16),
    ];
    // ---- ไฟข้างซ้าย: เร็วกว่ารอบดีสุด = เขียว · ช้ากว่า = แดง (ยิ่งต่างมากติดมาก) ----
    final d = lt.liveDelta;
    final dl = d == null ? 0 : (d.abs() >= 0.6 ? 3 : d.abs() >= 0.25 ? 2 : d.abs() >= 0.05 ? 1 : 0);
    final dc = (d ?? 0) <= 0 ? const Color(0xFF2BD43B) : const Color(0xFFFF2A1F);
    // ---- ไฟข้างขวา: เตือน ----
    final warn = [
      (const Color(0xFFFF2A1F), f.ectHot), // น้ำร้อน
      (const Color(0xFFFFD21A), (f.volt ?? 14) < 12.3), // แบตต่ำ
      (const Color(0xFF2F7BFF), f.atRedline && blink), // ถึงรอบตัด
    ];
    final ses = lt.cur;
    final info = !lt.active
        ? tr('กด START ในหน้าจับเวลา (หรือจากพิท) · แตะช่องเพื่อเลือกค่า')
        : '${ses?.trackName ?? ''}  ·  L${lt.lapNo}  ·  ${tr('ล่าสุด')} ${fmtLap(lt.lastLapMs)}  ·  S${lt.curSector + 1}';

    return Container(
      color: const Color(0xFF060708),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: top),
        const SizedBox(height: 6),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 0; i < 3; i++) _led(dc, i < dl, 14)]),
            const SizedBox(width: 6),
            Expanded(
              flex: 46,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(flex: 55, child: _box(context, 0)),
                const SizedBox(height: 8),
                Expanded(flex: 45, child: _box(context, 1, border: true)),
              ]),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 54,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _box(context, 2)),
                const SizedBox(height: 6),
                Expanded(child: _box(context, 3)),
                const SizedBox(height: 6),
                Expanded(child: _box(context, 4)),
              ]),
            ),
            const SizedBox(width: 6),
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [for (final w in warn) _led(w.$1, w.$2, 14)]),
          ]),
        ),
        const SizedBox(height: 4),
        Text(info, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

/// ค่าของช่อง (ใช้ร่วมกับหน้า AiM อื่น ๆ): (ค่า, ชื่อช่อง, หน่วย, ค่าย่อย)
(String, String, String, String?) dashVal(DataHub hub, Frame f, String id) => _Dash(hub: hub, f: f)._val(id);

/// เลือกค่าที่ช่องจะแสดง (เวลารอบ / เกียร์ / ค่ารถ) · คืน id หรือ null ถ้ายกเลิก
/// [reset] = มีปุ่ม "ค่าเดิมของหน้า" (คืน '') · [lap] = มีหมวดเวลารอบ / เกียร์ (เกจที่มีสเกลใช้ไม่ได้ → ปิด)
Future<String?> pickDashValue(BuildContext context, DataHub hub, String cur, {bool reset = false, bool lap = true}) {
  final s = hub.settings;
  return showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF15171A),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          child: ListView(children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('ช่องนี้แสดง…', style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent))),
            if (reset)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
                child: Wrap(children: [
                  ActionChip(avatar: const Icon(Icons.restart_alt, size: 18), label: const Text('ค่าเดิมของหน้า'), onPressed: () => Navigator.pop(ctx, '')),
                ]),
              ),
            if (lap) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 2), child: Text('เวลารอบ', style: TextStyle(color: Ui.text3))),
            if (lap) Wrap(children: [
              for (final o in kLapDashLap)
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: ChoiceChip(
                    label: Text('${o.$2} · ${tr(o.$3)}'),
                    selected: cur == o.$1,
                    onSelected: (_) => Navigator.pop(ctx, o.$1),
                  ),
                ),
            ]),
            Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 2), child: Text('ค่ารถ', style: TextStyle(color: Ui.text3))),
            Wrap(children: [
              for (final m in kGMetrics)
                if (metricOn(m, s))
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: ChoiceChip(
                      label: Text(gInfo(m, s).$1),
                      selected: cur == 'm:${m.name}',
                      onSelected: (_) => Navigator.pop(ctx, 'm:${m.name}'),
                    ),
                  ),
            ]),
            const SizedBox(height: 12),
          ]),
        ),
      ),
    );
}
