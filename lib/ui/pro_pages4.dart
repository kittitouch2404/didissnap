import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;

import '../data/laptimer.dart';
import 'dash_slots.dart';
import 'live.dart';
import 'paint_utils.dart';

// ======================================================================
//  Lap tach: หน้าเกจสนาม — เกจรอบใหญ่กลางจอ (แถบส้มวิ่งตามรอบ) + เกียร์ตัวใหญ่ + รอบที่ / ความเร็ว / ทริป
//  ซ้าย: เกจโค้งน้ำ · AFR · น้ำมันเครื่อง · เวลารอบปัจจุบัน
//  ขวา: เกจโค้งบูสต์ · GPS · รอบที่เร็วสุด · เวลาเร็วสุด · เวลาคาดการณ์
//  ล่าง: แถบ delta (เร็ว = เขียวไปซ้าย · ช้า = แดงไปขวา)
//  ลูกเล่น: เปิดหน้าแถบรอบกวาดสุดแล้วลง · ขีดค้างรอบสูงสุด · แถบรอบเปลี่ยนสี/กะพริบใกล้รอบตัด (ไฟเปลี่ยนเกียร์)
//          เกียร์กะพริบแดงที่รอบตัด · ทำรอบใหม่ = ป้ายเวลารอบล่าสุด 4 วิ (ทำลายสถิติ = BEST LAP สีทอง)
//          น้ำร้อน = เกจกะพริบ · ไม่มี GPS = ไอคอนกะพริบ · กดค้างช่องค่าเลือกค่าเองได้ (6 ช่อง)
//  ส่วนที่ไม่ขยับวาดครั้งเดียวเก็บเป็นภาพ (ไม่มีเบลอ = เบาเครื่อง)
// ======================================================================
class LapTachPainter extends CustomPainter {
  LapTachPainter(this.f, this.lt);
  final Frame f;
  final LapTimer lt;

  static const _c = Offset(500, 210);
  static const _r = 200.0;
  static const _a0 = math.pi * 0.75, _sw = math.pi * 1.39; // 135° → ~385°
  static const _or = Color(0xFFFF8A1F);
  static const _lab = Color(0xFFFF6A2A);
  static const _blue = Color(0xFF3FA9FF);
  // เกจโค้งซ้าย (น้ำ) / ขวา (บูสต์)
  static const _gl = Offset(250, 205), _gr = Offset(750, 205);
  static const _gR = 168.0;

  static ui.Picture? _bg;
  static String _bgKey = '';
  static final _clk = Stopwatch()..start();
  static double _lastT = -10, _sweepT0 = -10, _peak = 0, _peakAt = 0;
  static int _seenLaps = -1;
  static double _lapFlashT = -10;
  static bool _lapWasBest = false;
  static final _trail = <double>[];

  /// เข็มชี้รอบแบบใบมีดนูน: ซีกซ้ายสว่าง ซีกขวาเข้ม (ดูมีสัน) + เงาตก + แสงเรืองปลอม (เส้นโปร่งซ้อน ไม่ใช้เบลอ)
  void _blade(Canvas c, double a, {double ghost = 0, bool hot = false}) {
    final dir = Offset(math.cos(a), math.sin(a)), n = Offset(-dir.dy, dir.dx);
    final tip = _c + dir * (_r * 1.05), mid = _c + dir * (_r * 0.86), base = _c + dir * (_r * 0.80);
    Path half(Offset o, double side) => Path()
      ..moveTo((tip + o).dx, (tip + o).dy)
      ..lineTo((mid + n * (8 * side) + o).dx, (mid + n * (8 * side) + o).dy)
      ..lineTo((base + o).dx, (base + o).dy)
      ..close();
    if (ghost > 0) {
      final p = _fill(Color.fromRGBO(255, 170, 80, ghost));
      c.drawPath(half(Offset.zero, 1), p);
      c.drawPath(half(Offset.zero, -1), p);
      return;
    }
    final full = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo((mid + n * 8).dx, (mid + n * 8).dy)
      ..lineTo(base.dx, base.dy)
      ..lineTo((mid - n * 8).dx, (mid - n * 8).dy)
      ..close();
    c.drawPath(full.shift(const Offset(4, 6)), _fill(const Color(0x80000000))); // เงาตก
    final glow = hot ? const Color(0xFFFF3A2A) : const Color(0xFFFF9A3A);
    c.drawPath(full, _stroke(glow.withValues(alpha: 0.18), 12)..strokeJoin = StrokeJoin.round);
    c.drawPath(full, _stroke(glow.withValues(alpha: 0.35), 6)..strokeJoin = StrokeJoin.round);
    c.drawPath(half(Offset.zero, 1), _fill(hot ? const Color(0xFFFF6A5A) : Colors.white));
    c.drawPath(half(Offset.zero, -1), _fill(hot ? const Color(0xFFB01A10) : const Color(0xFFB8B8B8)));
    c.drawLine(tip, base, _stroke(const Color(0x55000000), 1)); // สันกลาง
  }
  static int? _lapFlashMs;

  @override
  void paint(Canvas canvas, Size size) {
    DashSlots.begin('laptach', size);
    drawStage(canvas, size, _draw);
  }

  double _ang(double v) => _a0 + _sw * clampD(v / f.maxRpm, 0, 1);
  static double _ease(double x) {
    x = clampD(x, 0, 1);
    return x * x * (3 - 2 * x);
  }

  static Paint _fill(Color c) => Paint()..color = c;
  static Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w;
  static Offset _pol(Offset c, double a, double r) => c + Offset(math.cos(a), math.sin(a)) * r;

  // เกจโค้ง: ซ้าย = 185°→265° (ขึ้นไปทางขวา) · ขวา = 355°→275° (กระจก)
  static (double, double) _gArc(bool right) => right ? (-math.pi * 5 / 180, -math.pi * 80 / 180) : (math.pi * 185 / 180, math.pi * 80 / 180);

  void _gaugeStatic(Canvas c, bool right, String label, double? lo, double? hi) {
    final ctr = right ? _gr : _gl;
    final (a0, sw) = _gArc(right);
    final rect = Rect.fromCircle(center: ctr, radius: _gR);
    // ร่องแถบ + โซนสี (จาง)
    c.drawArc(rect, a0, sw, false, _stroke(const Color(0xFF1C1C1C), 26));
    const zones = [Color(0xFF1E3A5A), Color(0xFF1F4A26), Color(0xFF4A4418), Color(0xFF5A1C1C)];
    for (var i = 0; i < 4; i++) {
      c.drawArc(rect, a0 + sw * i / 4, sw / 4, false, _stroke(zones[i], 22));
    }
    c.drawArc(Rect.fromCircle(center: ctr, radius: _gR + 15), a0, sw, false, _stroke(const Color(0xFF8A8A8A), 1.5));
    for (var k = 0; k <= 4; k++) {
      final a = a0 + sw * k / 4;
      c.drawLine(_pol(ctr, a, _gR + 15), _pol(ctr, a, _gR + 23), _stroke(Colors.white, 2));
      if (lo != null && hi != null) {
        final v = lo + (hi - lo) * k / 4;
        drawText(c, (hi - lo >= 8 || v == v.roundToDouble()) ? v.round().toString() : v.toStringAsFixed(1), _pol(ctr, a, _gR + 31),
            size: 15, weight: FontWeight.w700, color: const Color(0xFFDDDDDD), anchor: Alignment.center, italic: true);
      }
    }
    drawText(c, label, Offset(right ? kVW - 14 : 14, 10),
        size: 19, weight: FontWeight.w800, italic: true, color: _lab, anchor: right ? Alignment.topRight : Alignment.topLeft);
  }

  ui.Picture _makeBg(List<(String, double?, double?)> g) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const all = Rect.fromLTWH(0, 0, kVW, kVH);
    c.drawRect(
        all,
        Paint()
          ..shader = const RadialGradient(center: Alignment(0, -0.1), radius: 0.85, colors: [Color(0xFF1C1C1E), Color(0xFF050505)])
              .createShader(all));
    // แผงซ้าย/ขวา: เส้นแบ่งแถว
    final ln = _stroke(const Color(0xFF3A3A3A), 1.2);
    for (final y in const [258.0, 318.0]) {
      c.drawLine(Offset(10, y), Offset(262, y), ln);
      c.drawLine(Offset(kVW - 262, y), Offset(kVW - 10, y), ln);
    }
    _gaugeStatic(c, false, g[0].$1, g[0].$2, g[0].$3);
    _gaugeStatic(c, true, g[1].$1, g[1].$2, g[1].$3);

    // เกจรอบ: เงา + ขอบ + หน้าปัด
    c.drawCircle(_c + const Offset(0, 8), _r + 14, _fill(const Color(0xAA000000)));
    c.drawCircle(
        _c,
        _r + 12,
        Paint()
          ..shader = const SweepGradient(colors: [
            Color(0xFF6E6E6E), Color(0xFF242424), Color(0xFFB8B8B8), Color(0xFF2C2C2C),
            Color(0xFF8E8E8E), Color(0xFF242424), Color(0xFF6E6E6E),
          ]).createShader(Rect.fromCircle(center: _c, radius: _r + 12)));
    c.drawCircle(
        _c,
        _r + 4,
        Paint()
          ..shader = const RadialGradient(colors: [Color(0xFF1A1A1C), Color(0xFF0A0A0A), Color(0xFF000000)], stops: [0, 0.7, 1])
              .createShader(Rect.fromCircle(center: _c, radius: _r + 4)));
    final rect = Rect.fromCircle(center: _c, radius: _r * 0.95);
    c.drawArc(rect, _a0, _sw, false, _stroke(const Color(0xFF1E1E1E), 18)); // ร่องแถบรอบ
    // โซนแดง (ด้านใน)
    final red = _ang(f.redline.toDouble());
    final rz = Rect.fromCircle(center: _c, radius: _r * 0.80);
    if (f.redline < f.maxRpm) c.drawArc(rz, red, _a0 + _sw - red, false, _stroke(const Color(0xFFE02020), 14));
    c.drawArc(Rect.fromCircle(center: _c, radius: _r * 0.84), _a0, _sw, false, _stroke(const Color(0xFFBBBBBB), 1.5));
    final max = f.maxRpm.toDouble();
    for (var v = 0.0; v <= max + 1; v += 250) {
      final a = _ang(v);
      final maj = v % 1000 == 0;
      // ขีดแบบสลัก: เงาดำเยื้องล่างขวา + ขีดเทา (ติดไฟตอนรอบผ่าน = วาดทับตอนขยับ)
      final p0 = _pol(_c, a, _r * 0.84), p1 = _pol(_c, a, _r * (maj ? 0.905 : 0.875));
      c.drawLine(p0 + const Offset(1.2, 1.6), p1 + const Offset(1.2, 1.6), _stroke(const Color(0xFF000000), maj ? 4 : 2));
      c.drawLine(p0, p1, _stroke(maj ? const Color(0xFF8A8A8A) : const Color(0xFF555555), maj ? 3 : 1.5));
    }
    for (var k = 1; k * 1000 <= max; k++) {
      final hot = k * 1000 >= f.redline;
      drawText(c, '$k', _pol(_c, _ang(k * 1000.0), _r * 0.68),
          size: 44, weight: FontWeight.w900, italic: true, anchor: Alignment.center, color: hot ? const Color(0xFFFF3A2A) : Colors.white, shadow: const Color(0xAA000000));
    }
    // จานกลาง
    c.drawCircle(_c, _r * 0.50, _fill(const Color(0xFF070708)));
    c.drawCircle(_c, _r * 0.50, _stroke(const Color(0xFF3A3A3A), 2));
    drawText(c, 'x1000 RPM', _c + const Offset(0, -86), size: 12, weight: FontWeight.w700, color: const Color(0xFF8A8A8A), anchor: Alignment.center);
    // ป้าย LAP + ช่องความเร็ว + ช่องทริป
    drawText(c, 'LAP', const Offset(402, 288), size: 24, weight: FontWeight.w800, italic: true, color: _blue, anchor: Alignment.centerLeft);
    for (final r in const [Rect.fromLTWH(505, 280, 95, 36), Rect.fromLTWH(430, 326, 140, 26)]) {
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(4));
      c.drawRRect(rr, _fill(const Color(0xFFEDEDED)));
    }
    // แถบ delta ล่าง
    const bar = Rect.fromLTWH(10, 428, kVW - 20, 24);
    c.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(3)), _fill(const Color(0xFF151515)));
    c.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(3)), _stroke(const Color(0xFF444444), 1));
    drawText(c, 'FAST', const Offset(18, 440), size: 13, weight: FontWeight.w800, italic: true, color: const Color(0xFF7CFF7C), anchor: Alignment.centerLeft);
    drawText(c, 'SLOW', const Offset(kVW - 18, 440), size: 13, weight: FontWeight.w800, italic: true, color: const Color(0xFFFF6A6A), anchor: Alignment.centerRight);
    return rec.endRecording();
  }

  // ---------- ส่วนขยับ ----------
  void _gaugeVal(Canvas c, bool right, SlotV o, bool warn, bool blink) {
    final ctr = right ? _gr : _gl;
    final (a0, sw) = _gArc(right);
    final fr = clampD(o.frac ?? 0, 0, 1);
    if (fr > 0.002) {
      final col = warn ? (blink ? kRed : const Color(0xFF8A1A1A)) : Color.lerp(const Color(0xFF39B6FF), fr < 0.5 ? const Color(0xFF4CFF5A) : fr < 0.8 ? const Color(0xFFFFD23A) : const Color(0xFFFF3A2A), clampD(fr * 2, 0, 1))!;
      c.drawArc(Rect.fromCircle(center: ctr, radius: _gR), a0, sw * fr, false, _stroke(col, 18));
      final a = a0 + sw * fr;
      c.drawLine(_pol(ctr, a, _gR - 14), _pol(ctr, a, _gR + 14), _stroke(Colors.white, 4)..strokeCap = StrokeCap.round);
    }
    drawText(c, o.value, Offset(right ? kVW - 160 : 160, 150),
        size: 44, weight: FontWeight.w900, italic: true, anchor: Alignment.center, color: warn && blink ? kRed : Colors.white, shadow: const Color(0xCC000000));
    if (o.unit.isNotEmpty) {
      drawText(c, o.unit, Offset(right ? kVW - 160 : 160, 182), size: 13, weight: FontWeight.w700, color: const Color(0xFF9A9A9A), anchor: Alignment.center);
    }
  }

  void _row(Canvas c, bool right, double y, String label, String value, {Color color = Colors.white, double size = 46, Color? labCol}) {
    final x = right ? kVW - 14 : 14.0;
    drawText(c, label, Offset(x, y), size: 15, weight: FontWeight.w800, italic: true, color: labCol ?? _lab, anchor: right ? Alignment.topRight : Alignment.topLeft);
    drawText(c, value, Offset(right ? kVW - 14 : 262, y + 56),
        size: size, weight: FontWeight.w900, italic: true, color: color, anchor: Alignment.bottomRight, shadow: const Color(0xCC000000));
  }

  void _draw(Canvas c) {
    final blink = (f.time * 8).floor().isEven;
    final now = _clk.elapsedMicroseconds / 1e6;
    final dt = now - _lastT;
    if (dt > 1.5) {
      _sweepT0 = now;
      _peak = 0;
    }
    _lastT = now;

    // ช่องที่เลือกค่าเองได้: 0 เกจน้ำ · 1 เกจบูสต์ · 2 AFR · 3 น้ำมันเครื่อง · 4 ความเร็ว · 5 ทริป
    final wv = DashSlots.v(f, 0, const Rect.fromLTWH(10, 10, 250, 200), 'WATER TEMP', '°C', fmt(f.ect),
        frac: f.ect == null ? null : clampD((f.ect! - 50) / 80, 0, 1), lo: '50', hi: '130');
    final bv = DashSlots.v(f, 1, const Rect.fromLTWH(kVW - 260, 10, 250, 200), 'BOOST', 'bar', fmt(f.boost, 2),
        frac: f.boost == null ? null : clampD((f.boost! + 1) / 3, 0, 1), lo: '-1', hi: '2');
    final g = [
      (wv.label, double.tryParse(wv.lo ?? ''), double.tryParse(wv.hi ?? '')),
      (bv.label, double.tryParse(bv.lo ?? ''), double.tryParse(bv.hi ?? '')),
    ];
    final key = '${f.maxRpm}/${f.redline}/${g.map((e) => '${e.$1}|${e.$2}|${e.$3}').join(';')}';
    if (_bg == null || key != _bgKey) {
      _bg?.dispose();
      _bg = _makeBg(g);
      _bgKey = key;
    }
    c.drawPicture(_bg!);

    _gaugeVal(c, false, wv, !wv.over && f.ectHot, blink);
    _gaugeVal(c, true, bv, false, blink);

    final av = DashSlots.v(f, 2, const Rect.fromLTWH(10, 210, 252, 48), 'AFR', '', fmt(f.afr, 1));
    final ov = DashSlots.v(f, 3, const Rect.fromLTWH(10, 260, 252, 58), 'OIL TEMP', '°C', fmt(f.oil));
    _row(c, false, 212, av.labelUnit, av.value, color: const Color(0xFFFFE14A), size: 40);
    _row(c, false, 264, ov.labelUnit, ov.value, size: 40);

    // ---- เวลารอบ ----
    final best = lt.cur?.best;
    final cur = lt.curMs;
    _row(c, false, 324, 'CURRENT LAP', lt.active ? (cur == null ? 'OUT' : fmtLap(cur)) : '--:--.--', size: 56);
    // GPS
    final fix = lt.hasFix;
    if (fix || blink) {
      c.drawCircle(const Offset(kVW - 26, 222), 7, _fill(fix ? const Color(0xFF4CFF5A) : const Color(0xFF777777)));
    }
    drawText(c, 'GPS', const Offset(kVW - 40, 222), size: 13, weight: FontWeight.w800, color: fix ? const Color(0xFF4CFF5A) : const Color(0xFF777777), anchor: Alignment.centerRight);
    drawText(c, 'FASTEST LAP', const Offset(kVW - 120, 212), size: 15, weight: FontWeight.w800, italic: true, color: _lab, anchor: Alignment.topRight);
    drawText(c, best == null ? '-' : '${best.n}', const Offset(kVW - 120, 254),
        size: 36, weight: FontWeight.w900, italic: true, anchor: Alignment.bottomRight, shadow: const Color(0xCC000000));
    _row(c, true, 264, 'FASTEST', fmtLap(best?.ms), size: 40);
    final d = lt.liveDelta;
    final pred = best == null || d == null ? null : best.ms + (d * 1000).round();
    _row(c, true, 324, 'PREDICTED', fmtLap(pred),
        size: 46, color: d == null ? Colors.white : d <= 0 ? const Color(0xFF6CFF6C) : const Color(0xFFFF6A5A));

    // ---- แถบ delta ----
    if (d != null) {
      final w = (kVW / 2 - 70) * clampD(d.abs() / 2, 0, 1);
      final col = d <= 0 ? const Color(0xFF3CDC3C) : const Color(0xFFE83A2A);
      c.drawRect(d <= 0 ? Rect.fromLTWH(kVW / 2 - w, 431, w, 18) : Rect.fromLTWH(kVW / 2, 431, w, 18), _fill(col));
    }
    c.drawLine(const Offset(kVW / 2, 426), const Offset(kVW / 2, 454), _stroke(const Color(0xFFFFB020), 4));

    // ---- เกจรอบ ----
    final max = f.maxRpm.toDouble();
    final st = now - _sweepT0;
    final sweeping = st < 1.1;
    final rpm = !sweeping
        ? f.rpm
        : st < 0.55
            ? max * _ease(st / 0.55)
            : max + (f.rpm - max) * _ease((st - 0.55) / 0.55);
    final shift = f.shiftStart > 0 ? f.shiftStart.toDouble() : f.redline - 1000.0;
    final atRed = !sweeping && f.atRedline;
    final col = atRed
        ? (blink ? Colors.white : const Color(0xFFFF2A2A))
        : !sweeping && rpm >= shift
            ? Color.lerp(_or, const Color(0xFFFF2A2A), clampD((rpm - shift) / math.max(1, f.redline - shift), 0, 1))!
            : _or;
    final rect = Rect.fromCircle(center: _c, radius: _r * 0.95);
    final a = _ang(rpm);
    final redA = _ang(f.redline.toDouble());
    // ขีดติดไฟ: ขีดที่รอบผ่านแล้วสว่าง (ส้ม · โซนแดง = แดง) เหมือนไฟ LED รอบวง
    for (var v = 0.0; v <= max + 1 && _ang(v) <= a + 0.0001; v += 250) {
      final ta = _ang(v);
      final maj = v % 1000 == 0;
      c.drawLine(_pol(_c, ta, _r * 0.84), _pol(_c, ta, _r * (maj ? 0.905 : 0.875)),
          _stroke(ta >= redA ? const Color(0xFFFF4A3A) : maj ? Colors.white : const Color(0xFFFFB25A), maj ? 3 : 1.8));
    }
    // ตัวเลขพันรอบที่ใกล้เข็มที่สุด: ขยายขึ้นเล็กน้อย + สีส้ม
    final kNow = (rpm / 1000).round();
    if (!sweeping && kNow >= 1 && kNow * 1000 <= max && (rpm - kNow * 1000).abs() < 450) {
      final hot = kNow * 1000 >= f.redline;
      drawText(c, '$kNow', _pol(_c, _ang(kNow * 1000.0), _r * 0.68),
          size: 52, weight: FontWeight.w900, italic: true, anchor: Alignment.center,
          color: hot ? const Color(0xFFFF5A3A) : const Color(0xFFFFB25A), shadow: const Color(0xCC000000));
    }
    if (a > _a0 + 0.001) {
      // แถบรอบเป็นหลอด: ไล่สีตามวง (เหลือง → ส้ม → แดง) + เงาล่าง + แสงสะท้อนบน
      final fill = atRed
          ? (Paint()..color = col)
          : (Paint()
            ..shader = SweepGradient(
              startAngle: 0,
              endAngle: _sw,
              colors: const [Color(0xFFFFD23A), Color(0xFFFF8A1F), Color(0xFFFF3A1A)],
              stops: const [0, 0.6, 1],
              transform: const GradientRotation(_a0),
            ).createShader(rect));
      fill
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16;
      c.drawArc(rect, _a0, a - _a0, false, fill);
      c.drawArc(Rect.fromCircle(center: _c, radius: _r * 0.95 + 5.5), _a0, a - _a0, false, _stroke(const Color(0x66000000), 3));
      c.drawArc(Rect.fromCircle(center: _c, radius: _r * 0.95 - 4), _a0, a - _a0, false, _stroke(const Color(0x73FFFFFF), 2.2));
      if (!atRed && rpm >= shift) c.drawArc(rect, _a0, a - _a0, false, _stroke(col.withValues(alpha: 0.55), 16)); // ใกล้รอบตัด = แดงทับ
    }
    // หางเข็ม: ตอนรอบขึ้นเร็ว เห็นเงาจาง ๆ ไล่หลัง 4 ตำแหน่ง
    _trail.insert(0, a);
    if (_trail.length > 5) _trail.removeLast();
    for (var i = 1; i < _trail.length; i++) {
      if ((a - _trail[i]).abs() < 0.01) continue;
      _blade(c, _trail[i], ghost: 0.28 * (1 - i / _trail.length));
    }
    _blade(c, a, hot: atRed && blink);
    if (!sweeping) {
      if (f.rpm >= _peak) {
        _peak = f.rpm;
        _peakAt = now;
      } else if (now - _peakAt > 3) {
        _peak = math.max(f.rpm, _peak - 4000 * dt);
      }
      if (_peak > f.rpm + 200) {
        final pa = _ang(_peak);
        final dir = Offset(math.cos(pa), math.sin(pa)), n = Offset(-dir.dy, dir.dx);
        final tip = _c + dir * (_r * 0.99), b0 = _c + dir * (_r * 1.08);
        Path tri(Offset o) => Path()
          ..moveTo((tip + o).dx, (tip + o).dy)
          ..lineTo((b0 + n * 7 + o).dx, (b0 + n * 7 + o).dy)
          ..lineTo((b0 - n * 7 + o).dx, (b0 - n * 7 + o).dy)
          ..close();
        c.drawPath(tri(const Offset(2, 3)), _fill(const Color(0x88000000)));
        c.drawPath(tri(Offset.zero), _fill(const Color(0xFFFFE14A)));
        c.drawLine(tip, b0 + n * 7, _stroke(const Color(0xFFFFF6C0), 1.2));
      }
    }

    // เกียร์ตัวใหญ่
    drawText(c, f.gear, _c + const Offset(0, -6),
        size: 150, weight: FontWeight.w900, italic: true, anchor: Alignment.center,
        color: atRed && blink ? const Color(0xFFFF2A2A) : Colors.white, shadow: const Color(0xCC000000), shadowOffset: const Offset(0, 5));

    // รอบที่ + ความเร็ว + ทริป
    final laps = lt.cur?.laps.length ?? 0;
    if (_seenLaps < 0 || laps < _seenLaps) _seenLaps = laps;
    if (laps > _seenLaps) {
      _seenLaps = laps;
      _lapFlashT = now;
      _lapFlashMs = lt.lastLapMs;
      _lapWasBest = best != null && lt.lastLapMs == best.ms && laps > 1;
    }
    final newLap = now - _lapFlashT < 4;
    drawText(c, lt.active ? '${lt.lapNo}' : '-', const Offset(456, 288),
        size: 32, weight: FontWeight.w900, italic: true, anchor: Alignment.centerLeft, color: newLap && blink ? _blue : Colors.white);
    final sv = DashSlots.v(f, 4, const Rect.fromLTWH(505, 280, 95, 36), 'SPEED', 'km/h', fmt(f.speed));
    drawText(c, sv.value, const Offset(562, 298), size: 28, weight: FontWeight.w900, italic: true, color: Colors.black, anchor: Alignment.centerRight);
    drawText(c, sv.unit.isEmpty ? sv.label : sv.unit, const Offset(596, 312), size: 11, weight: FontWeight.w800, color: const Color(0xFF333333), anchor: Alignment.bottomRight);
    final tv = DashSlots.v(f, 5, const Rect.fromLTWH(430, 326, 140, 26), 'TRIP', 'km', fmt(f.trip, 1));
    drawText(c, '${tv.value} ${tv.unit}', const Offset(500, 339), size: 17, weight: FontWeight.w800, color: Colors.black, anchor: Alignment.center);

    // ทำรอบใหม่: ป้ายเวลารอบล่าสุด 4 วิ (ทำลายสถิติ = BEST LAP ทอง)
    if (newLap && _lapFlashMs != null) {
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(500, 384), width: 250, height: 52), const Radius.circular(8));
      c.drawRRect(r, _fill(_lapWasBest ? const Color(0xFFFFC21A) : const Color(0xFF1C2A3A)));
      c.drawRRect(r, _stroke(_lapWasBest ? Colors.white : _blue, 2));
      drawText(c, _lapWasBest ? 'BEST LAP' : 'LAP TIME', const Offset(500, 368), size: 12, weight: FontWeight.w900, color: _lapWasBest ? Colors.black : _blue, anchor: Alignment.center);
      drawText(c, fmtLap(_lapFlashMs), const Offset(500, 394), size: 28, weight: FontWeight.w900, italic: true, color: _lapWasBest ? Colors.black : Colors.white, anchor: Alignment.center);
    } else {
      drawText(c, 'DELTA', const Offset(452, 386), size: 13, weight: FontWeight.w800, italic: true, color: _lab, anchor: Alignment.centerRight);
      drawText(c, d == null ? '--.--' : fmtDelta(d), const Offset(462, 386),
          size: 26, weight: FontWeight.w900, italic: true, anchor: Alignment.centerLeft,
          color: d == null ? const Color(0xFF9A9A9A) : d <= 0 ? const Color(0xFF6CFF6C) : const Color(0xFFFF6A5A));
    }
  }

  @override
  bool shouldRepaint(covariant LapTachPainter old) => true;
}
