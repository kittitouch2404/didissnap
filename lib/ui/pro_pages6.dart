import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;

import '../data/car_lamps.dart';
import '../i18n.dart';
import 'dash_slots.dart';
import 'lamp_strip.dart' show LampPainter, lampColor;
import 'live.dart';
import 'paint_utils.dart' show clampD, fmt;

// rtach = เข็มยักษ์: วัดรอบครึ่งวงใหญ่ + ความเร็วตัวเอียง + กล่องเกียร์ + 4 ช่อง + ไฟเลี้ยวไล่ดวงเต็มขอบล่าง
//  ไม่ใช้พื้นที่ 1000x460 แบบหน้าอื่น: กว้าง 1280 คงที่ สูงตามจอจริง → เต็มจอ 9 นิ้ว (1024x600 / 1280x720) และจอแบนก็ไม่เหลือขอบดำ
//  ช่องค่ากดค้าง = เลือกเอง · ไม่มีเบลอ = เบาเครื่อง

const _rd = Color(0xFFFF3B30), _am = Color(0xFFFFB020), _in = Color(0xFFF5F2ED), _mu = Color(0xFF8B8F97);
const _big = 'SairaCond', _font = 'Rajdhani';

/// ลูกเล่นของหน้านี้ (บิตใน AppSettings.rtFx)
const kRtSeq = 1, kRtAmber = 2, kRtMag = 4, kRtTrail = 8, kRtPeak = 16, kRtSweep = 32, kRtEdge = 64, kRtTint = 128, kRtPop = 256;
const kRtDefault = 511 & ~kRtAmber;
const kRtList = [
  (kRtSeq, 'ไฟเลี้ยววิ่งไล่ดวง'),
  (kRtAmber, 'ไฟเลี้ยวสีส้ม (ปิด = เขียว)'),
  (kRtMag, 'เลขรอบขยายตามเข็ม'),
  (kRtTrail, 'หางแสงตามเข็ม'),
  (kRtPeak, 'ขีดค้างรอบสูงสุด'),
  (kRtSweep, 'กวาดเข็มตอนเปิดหน้า'),
  (kRtEdge, 'ขอบจอแดงตอนถึงเรดไลน์'),
  (kRtTint, 'สีเปลี่ยนตามรอบ'),
  (kRtPop, 'เลขเกียร์เด้ง + กะพริบตอนถึงรอบเปลี่ยนเกียร์'),
];

/// สีหลักที่เลือกได้ (AppSettings.rtCol)
const kRtColors = [Color(0xFFFF7A1A), Color(0xFFFF4038), Color(0xFF2FB4FF), Color(0xFF7BE04A), Color(0xFFF1EEE8)];

class _St {
  double lastT = -1, lag = 0, peak = 0, peakAt = 0, turnT0 = -1, popAt = -9;
  String gear = '';
}

/// ตัวหนังสือวางตามเส้นฐาน (ตัวใหญ่ชิดกันได้แม่น) · [skew] = เอียงแบบรถแข่ง · คืนความกว้าง
double _tx(Canvas c, String t, double x, double y, double size, Color col,
    {double al = 0, double skew = 0, String family = _big, Color? edge, double edgeW = 0}) {
  TextPainter mk(Paint? fg) => TextPainter(
      text: TextSpan(
          text: tr(t),
          style: TextStyle(
              fontFamily: family,
              fontSize: size,
              height: 1,
              fontFeatures: const [ui.FontFeature.tabularFigures()],
              color: fg == null ? col : null,
              foreground: fg)),
      textDirection: TextDirection.ltr)
    ..layout();
  final tp = mk(null);
  final w = tp.width;
  final at = Offset(-w * al, -tp.computeDistanceToActualBaseline(TextBaseline.alphabetic));
  c.save();
  c.translate(x, y);
  if (skew != 0) c.skew(-skew, 0);
  if (edge != null) {
    final ep = mk(Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = edgeW
      ..color = edge);
    ep.paint(c, at);
    ep.dispose();
  }
  tp.paint(c, at);
  c.restore();
  tp.dispose();
  return w;
}

Path _poly(List<Offset> p) => Path()..addPolygon(p, true);
Paint _fill(Color c) => Paint()..color = c;

class BigTachPainter extends CustomPainter {
  BigTachPainter(this.f, {this.lamps});
  final Frame f;

  /// null = อ่านจากรถ (hub) · ใส่เอง = ไว้ทดสอบ
  final Set<Lamp>? lamps;

  static _St _st = _St();

  @override
  void paint(Canvas canvas, Size size) {
    DashSlots.begin('rtach', size);
    canvas.drawRect(Offset.zero & size, _fill(const Color(0xFF060607)));
    if (size.width < 10 || size.height < 10) return;
    final h = clampD(1280 * size.height / size.width, 580, 820);
    final k0 = math.min(size.width / 1280, size.height / h);
    final off = Offset((size.width - 1280 * k0) / 2, (size.height - h * k0) / 2);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(off.dx, off.dy);
    canvas.scale(k0);
    _draw(canvas, h, (r) => Rect.fromLTWH(off.dx + r.left * k0, off.dy + r.top * k0, r.width * k0, r.height * k0), (Offset.zero & size), off, k0);
    canvas.restore();
  }

  void _draw(Canvas c, double h, Rect Function(Rect) toPx, Rect full, Offset off, double k0) {
    final s = f.s, fx = s.rtFx;
    bool on(int b) => fx & b != 0;
    final hub = DashSlots.hub;
    final lit = lamps ?? (hub == null ? const <Lamp>{} : (hub.lamps.lit..removeWhere((l) => s.lampHide.contains(l.name))));

    // ---- สถานะข้ามเฟรม
    if (f.time < _st.lastT) _st = _St();
    final st = _st;
    final dt = st.lastT < 0 ? 0.0 : math.min(0.2, f.time - st.lastT);
    st.lastT = f.time;
    final maxR = f.maxRpm.toDouble(), red = f.redline.toDouble();
    var rpm = f.rpm;
    if (on(kRtSweep) && f.time < 1.6) {
      final x = f.time / 0.8;
      final e = x <= 1 ? x * x * (3 - 2 * x) : 1 - (x - 1) * (x - 1) * (3 - 2 * (x - 1));
      rpm = math.max(rpm, maxR * clampD(e, 0, 1));
    }
    st.lag += (rpm - st.lag) * math.min(1, dt * 4.5);
    if (f.rpm >= st.peak || f.time - st.peakAt > 4) {
      st.peak = f.rpm;
      st.peakAt = f.time;
    }
    final gear = lit.contains(Lamp.reverse) ? 'R' : (f.gear.isEmpty ? '-' : f.gear);
    if (gear != st.gear) {
      if (st.gear.isNotEmpty) st.popAt = f.time;
      st.gear = gear;
    }
    final turn = lit.contains(Lamp.left) || lit.contains(Lamp.right);
    if (!turn) {
      st.turnT0 = -1;
    } else if (st.turnT0 < 0) {
      st.turnT0 = f.time;
    }

    // ---- จัดวางตามความสูงจอ
    final cy = h - 114, r = math.min(530.0, h - 190), k = r / 530, cx = r - 60;
    final x0 = cx + r - 4 + (530 - r) * 0.3, cw = 1244 - x0;
    final wide = cw > 380;
    const gTop = 58.0;
    final gh = math.min(272.0, h * 0.36), gw = gh * 0.86;
    final ctr = Offset(cx, cy);
    double ang(double v) => math.pi + math.pi * clampD(v / maxR, 0, 1);
    Offset pt(double q, double a) => ctr + Offset(math.cos(a), math.sin(a)) * (q * k);

    final base = kRtColors[s.rtCol.clamp(0, kRtColors.length - 1)];
    var col = base;
    if (on(kRtTint)) {
      final t = clampD((rpm / math.max(1, red) - 0.57) / 0.43, 0, 1);
      col = t < 0.5 ? Color.lerp(base, _am, t * 2)! : Color.lerp(_am, _rd, t * 2 - 1)!;
    }

    // ---- วัดรอบ
    c.drawPath(
        Path()
          ..addArc(Rect.fromCircle(center: ctr, radius: 452 * k), math.pi, math.pi)
          ..close(),
        _fill(const Color(0xFF0D0E10)));
    const n = 90;
    // รวมช่องสีเดียวกันเป็น path เดียว = วาด 4 ครั้งแทน 90
    final seg = <Color, Path>{};
    for (var i = 0; i < n; i++) {
      final v = (i + 0.5) / n * maxR;
      final a = ang(i / n * maxR) + 0.004, b = ang((i + 1) / n * maxR) - 0.004;
      final o = 488 + 32 * i / n;
      final q = v >= red;
      final cc = v <= rpm ? (q ? _rd : col) : (q ? const Color(0xFF4A1410) : const Color(0xFF1C1E22));
      (seg[cc] ??= Path()).addPolygon([pt(456, a + 0.012), pt(o, a), pt(o, b), pt(456, b + 0.012)], true);
    }
    seg.forEach((cc, p) => c.drawPath(p, _fill(cc)));

    final a1 = ang(rpm);
    final hot = rpm >= red;
    if (on(kRtTrail)) {
      final a0 = ang(st.lag), m = 14;
      if ((a1 - a0).abs() > 0.004) {
        for (var i = 0; i < m; i++) {
          final a = a0 + (a1 - a0) * i / m, b = a0 + (a1 - a0) * (i + 1) / m;
          c.drawPath(_poly([pt(300, a), pt(452, a), pt(452, b), pt(300, b)]), _fill((hot ? _rd : col).withValues(alpha: 0.42 * i / m)));
        }
      }
    }
    if (on(kRtPeak) && st.peak > 1200) {
      final a = ang(st.peak);
      c.drawPath(_poly([pt(530, a - 0.012), pt(530, a + 0.012), pt(456, a + 0.004), pt(456, a - 0.004)]), _fill(Colors.white));
    }
    final needle = _poly([pt(524, a1 - 0.006), pt(524, a1 + 0.006), pt(292, a1 + 0.022), pt(292, a1 - 0.022)]);
    for (final (w, al) in const [(20.0, 0.10), (9.0, 0.20)]) {
      c.drawPath(
          needle,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = w * k
            ..color = (hot ? _rd : Colors.white).withValues(alpha: al));
    }
    c.drawPath(needle, _fill(hot ? _rd : Colors.white));
    for (var i = 0; i * 1000 <= maxR; i++) {
      final a = ang(i * 1000.0);
      final m = on(kRtMag) ? math.max(0.0, 1 - (rpm / 1000 - i).abs() / 1.1) : 0.0;
      final p = pt(394 - m * 14, a), z = (52 + m * 58) * k;
      _tx(c, '$i', p.dx + 4, math.min(p.dy + z * 0.34, cy - 2), z, i * 1000 >= red ? _rd : Color.lerp(_mu, Colors.white, m)!,
          al: 0.5, skew: 0.2, edge: const Color(0xFF0D0E10), edgeW: 14 * k);
    }
    _tx(c, fmt(f.speed), cx, cy - 10 * k, 232 * k, _in, al: 0.5, skew: 0.2);
    _tx(c, 'km/h', cx, cy - 202 * k, 32 * k, _mu, al: 0.5, family: _font);

    // ---- กล่องเกียร์
    const sk = 0.2;
    final gx = 1268 - gw;
    final shift = f.rpm >= f.shiftStart || f.atRedline;
    final flash = on(kRtPop) && shift && f.time % 0.16 < 0.08;
    c.drawPath(_poly([Offset(gx, gTop), Offset(gx + gw, gTop), Offset(gx + gw - gh * sk, gTop + gh), Offset(gx - gh * sk, gTop + gh)]),
        _fill(flash ? Colors.white : (shift ? _rd : col)));
    final pop = on(kRtPop) ? math.max(0.0, 1 - (f.time - st.popAt) / 0.35) : 0.0;
    final gc = Offset(gx + gw / 2 - gh * sk / 2, gTop + gh / 2);
    c.save();
    c.translate(gc.dx, gc.dy);
    c.scale(1 + pop * 0.22);
    // เอียงรอบเส้นกลางกล่อง (ฐานตัวอักษรเลื่อนซ้ายตามแนวเอียง)
    _tx(c, gear, -gh * 0.366 * sk, gh * 0.366, gh * 1.03, const Color(0xFF070708), al: 0.5, skew: sk);
    c.restore();
    if (wide) {
      _tx(c, fmt((f.rpm / 10).roundToDouble() * 10), x0, gTop + gh * 0.62, gh * 0.42, _in, skew: 0.12);
      _tx(c, 'RPM', x0, gTop + gh * 0.62 + 34, 28, _mu, family: _font);
    }

    // ---- ไฟของรถ (ไฟเลี้ยวอยู่ขอบล่าง)
    final icY = gTop + gh + 34, icS = math.min(cw / 6, 62.0);
    var i = 0;
    for (final l in const [Lamp.park, Lamp.low, Lamp.high, Lamp.hand, Lamp.reverse, Lamp.door]) {
      c.save();
      c.translate(x0 + icS * i++ + 2, icY - 18);
      LampPainter(l, lit.contains(l) ? lampColor(l) : const Color(0x30FFFFFF)).paint(c, const Size.square(36));
      c.restore();
    }

    // ---- 4 ช่องค่า
    final y0 = icY + (wide ? 66 : 62), rowsN = wide ? 2 : 4;
    final dy = math.min(64.0, (cy - y0) / (rowsN - 1)), z = math.min(50.0, dy * 0.86);
    final w = wide ? (cw - 40) / 2 : cw;
    final blink = (f.time * 4).floor().isEven;
    final vals = [
      ('TEMP', '°C', f.ect, 0, f.ectHot),
      ('AFR', '', f.afr, 1, false),
      ('BATT', 'V', f.volt, 1, (f.volt ?? 13) < 11.8),
      ('IAT', '°C', f.iat, 0, false),
    ];
    for (var j = 0; j < 4; j++) {
      final row = wide ? j ~/ 2 : j;
      final x = x0 + (wide ? (j % 2) * (w + 40) : 0), y = y0 + row * dy;
      final (lab, unit, val, dec, bad) = vals[j];
      final v = DashSlots.v(f, j, toPx(Rect.fromLTWH(x, y - dy + 14, w, dy)), lab, unit, fmt(val, dec), color: _in, stage: false);
      if (row > 0) c.drawRect(Rect.fromLTWH(x, y - dy + 13, w, 1.5), _fill(const Color(0xFF26282D)));
      final warn = bad && !v.over;
      // ชื่อที่ผู้ใช้เลือกเองอาจยาว: ย่อให้ไม่ชนตัวเลข
      final tw = _measure(v.value, z), lw = _measure(v.label, 26, _font);
      final room = w - 40 - tw - 6;
      _tx(c, v.label, x, y - 3, lw > room && room > 20 ? math.max(13, 26 * room / lw) : 26, _mu, family: _font);
      _tx(c, v.value, x + w - 36, y, z, warn && blink ? _rd : v.color, al: 1, skew: 0.12);
      if (v.unit.isNotEmpty) {
        final uw = _measure(v.unit, 22, _font);
        _tx(c, v.unit, x + w - 30, y - 2, uw > 34 ? 22 * 34 / uw : 22, _mu, family: _font);
      }
    }

    // ---- ขอบจอแดง (ก่อนไฟเลี้ยว: ไฟเลี้ยวต้องอยู่บนสุดเสมอ)
    if (on(kRtEdge) && f.atRedline) {
      final a = 0.35 + 0.45 * math.sin(f.time * 14).abs();
      final rr = Rect.fromLTRB(-off.dx / k0, -off.dy / k0, (full.width - off.dx) / k0, (full.height - off.dy) / k0);
      c.drawRect(rr, Paint()..shader = ui.Gradient.radial(rr.center, 760, [const Color(0x00FF2819), Color.fromRGBO(255, 40, 25, a)], const [0.57, 1]));
    }

    // ---- ไฟเลี้ยว: ลูกศร 9 ดวงต่อข้าง ไล่จากกลางจอออกไป
    final tc = on(kRtAmber) ? const Color(0xFFFF9A1F) : const Color(0xFF2EE66B);
    final p = turn ? (f.time - st.turnT0) % 0.7 : 1.0;
    final top = h - 88;
    const m9 = 9, sw = 42.0, gap = 22.0, th = 66.0, tip = th * 0.42;
    final offP = Path(), onP = Path();
    for (final (l, d) in const [(Lamp.left, -1.0), (Lamp.right, 1.0)]) {
      for (var q = 0; q < m9; q++) {
        final x = 640 + d * (28 + q * (sw + gap));
        final lo = lit.contains(l) && p < (on(kRtSeq) ? 0.5 : 0.38) && (!on(kRtSeq) || p >= q / m9 * 0.3);
        (lo ? onP : offP).addPolygon([
          Offset(x, top), Offset(x + d * sw, top), Offset(x + d * (sw + tip), top + th / 2),
          Offset(x + d * sw, top + th), Offset(x, top + th), Offset(x + d * tip, top + th / 2), //
        ], true);
      }
    }
    c.drawPath(offP, _fill(const Color(0xFF1B1D21)));
    if (p < 0.5) {
      for (final (gwid, al) in const [(22.0, 0.10), (10.0, 0.20)]) {
        c.drawPath(
            onP,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = gwid
              ..color = tc.withValues(alpha: al));
      }
      c.drawPath(onP, _fill(tc));
    }
  }

  static double _measure(String t, double size, [String family = _big]) {
    final tp = TextPainter(
        text: TextSpan(text: tr(t), style: TextStyle(fontFamily: family, fontSize: size, height: 1, fontFeatures: const [ui.FontFeature.tabularFigures()])),
        textDirection: TextDirection.ltr)
      ..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }

  @override
  bool shouldRepaint(covariant BigTachPainter o) => true;
}
