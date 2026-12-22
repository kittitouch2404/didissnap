import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/hub.dart';
import 'dash_slots.dart';
import 'live.dart';
import 'paint_utils.dart';

// หน้าดีไซน์เพิ่มอีก 3 แบบ (วาดบนพื้นที่สมมติ 1000x460 เหมือน pro_pages.dart)

Paint _fill(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w;
Offset _pol(Offset c, double a, double r) =>
    c + Offset(math.cos(a), math.sin(a)) * r;
bool _blink(Frame f) => (f.time * 8).floor().isEven;
const _green = Color(0xFF2EC84A);

// ======================================================================
//  Red stripe: เกจรอบวงใหญ่ซ้าย + พื้นแถบแดง + 4 ค่าด้านขวา + ไฟ shift ล่าง
// ======================================================================
class RedStripePainter extends CustomPainter {
  RedStripePainter(this.f);
  final Frame f;

  @override
  void paint(Canvas canvas, Size size) {
    DashSlots.begin('redstripe', size);
    drawStage(canvas, size, _draw);
  }

  void _draw(Canvas c) {
    final blink = _blink(f);
    final max = f.maxRpm.toDouble();

    // กรอบคาร์บอน
    c.drawRect(const Rect.fromLTWH(0, 0, kVW, kVH), _fill(const Color(0xFF161616)));
    final hatch = _stroke(const Color(0xFF262626), 2);
    for (double i = -kVH; i < kVW; i += 8) {
      c.drawLine(Offset(i, 0), Offset(i + kVH, kVH), hatch);
    }

    const sx = 12.0, sy = 12.0, sw = kVW - 24, sh = kVH - 50;
    c.save();
    c.clipRect(const Rect.fromLTWH(sx, sy, sw, sh));
    for (var i = 0; i < 9; i++) {
      c.drawRect(
          Rect.fromLTWH(sx, sy + i * sh / 9, sw, sh / 9 + 1),
          _fill(i.isOdd ? const Color(0xFFB80E18) : const Color(0xFFD01420)));
    }

    final rows = <(String, String, String, bool)>[
      (fmt(f.iat), '°C', 'INTAKE AIR TEMP', false),
      (fmt(f.ect), '°C', 'WATER TEMP', f.ectHot),
      (fmt(f.volt, 1), 'V', 'BATTERY', false),
      (fmt(f.load), '%', 'ENGINE LOAD', false),
    ];
    const top = sy + 34;
    const rh = (sh - 34) / 4;
    for (var i = 0; i < rows.length; i++) {
      final y = top + i * rh - 8;
      c.drawRect(Rect.fromLTWH(560, y + 4, sw, rh - 6),
          _fill(Color(i.isOdd ? 0x38000000 : 0x14000000)));
      final r0 = rows[i];
      final o = DashSlots.v(f, i, Rect.fromLTWH(560, y + 4, kVW - 572, rh - 6), r0.$3, r0.$2, r0.$1);
      final r = (o.value, o.unit, o.label, !o.over && r0.$4);
      drawText(c, r.$1, Offset(930, y + 60),
          size: 58,
          weight: FontWeight.w900,
          italic: true,
          anchor: Alignment.bottomRight,
          color: r.$4 && blink ? const Color(0xFFFFE14A) : Colors.white);
      drawText(c, r.$2, Offset(975, y + 30),
          size: 20, weight: FontWeight.w800, anchor: Alignment.centerRight);
      drawText(c, r.$3, Offset(975, y + 68),
          size: 24, weight: FontWeight.w800, anchor: Alignment.topRight);
    }

    // ---- เกจ ----
    const ctr = Offset(265, 232);
    const rad = 225.0;
    const a0 = 120 * math.pi / 180, sweep = 300 * math.pi / 180;
    double ang(double v) => a0 + sweep * clampD(v / max, 0, 1);
    c.drawCircle(ctr, rad, _fill(const Color(0xFF0C0C0C)));
    const n = 100;
    for (var i = 0; i < n; i++) {
      final v = (i + 0.5) / n * max;
      final a = ang(v);
      final lit = v < f.rpm;
      final p = _pol(ctr, a, rad * 0.9);
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(a);
      c.drawRect(
          const Rect.fromLTWH(-7, -4, 14, 8),
          _fill(lit
              ? (v >= f.redline ? const Color(0xFFFF3A3A) : const Color(0xFFF2F2F2))
              : const Color(0xFF5A5A5A)));
      c.restore();
    }
    for (var k = 0; k * 1000 <= max; k++) {
      final a = ang(k * 1000.0);
      final p = _pol(ctr, a, rad * 0.97);
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(a);
      c.drawRect(const Rect.fromLTWH(-6, -5, 12, 10), _fill(const Color(0xFFFF2A2A)));
      c.restore();
      drawText(c, '$k', _pol(ctr, a, rad * 0.76),
          size: 34,
          weight: FontWeight.w900,
          italic: true,
          anchor: Alignment.center,
          color: k * 1000 >= f.redline
              ? const Color(0xFFFF6A6A)
              : const Color(0xFFE8E8E8));
    }

    const ri = rad * 0.6;
    final faceRect = Rect.fromCircle(center: ctr, radius: ri);
    c.drawCircle(
        ctr,
        ri,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFEEEEEE), Color(0xFF888888), Color(0xFFDDDDDD)],
          ).createShader(faceRect));
    c.drawCircle(
        ctr,
        ri - 7,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0, 0.25),
            radius: 0.55,
            colors: [Color(0xFF2A0000), Color(0xFF8A0008), Color(0xFFE0101C)],
            stops: [0, 0.55, 1],
          ).createShader(faceRect));

    // ตัวชี้สามเหลี่ยมเหลือง
    final pa = ang(f.rpm);
    final pp = _pol(ctr, pa, ri + 22);
    c.save();
    c.translate(pp.dx, pp.dy);
    c.rotate(pa);
    c.drawPath(
        Path()
          ..moveTo(-14, 0)
          ..lineTo(10, -12)
          ..lineTo(10, 12)
          ..close(),
        _fill(const Color(0xFFFFD21E)));
    c.restore();

    // กรอบเกียร์ทรงคางหมู
    c.drawPath(
        Path()
          ..moveTo(ctr.dx - 80, ctr.dy - ri + 4)
          ..lineTo(ctr.dx + 80, ctr.dy - ri + 4)
          ..lineTo(ctr.dx + 52, ctr.dy - ri + 70)
          ..lineTo(ctr.dx - 52, ctr.dy - ri + 70)
          ..close(),
        _fill(const Color(0xFFE0141E)));
    drawText(c, f.gear, Offset(ctr.dx, ctr.dy - ri + 38),
        size: 56,
        weight: FontWeight.w900,
        anchor: Alignment.center,
        color: f.atRedline && blink ? const Color(0xFFFFE14A) : Colors.white);
    final rv = DashSlots.v(f, 10, Rect.fromLTWH(ctr.dx - 120, ctr.dy - 32, 240, 88), 'RPM', '', fmt(f.rpm));
    drawText(c, rv.value, Offset(ctr.dx, ctr.dy + 12),
        size: rv.over ? 70 : 86, weight: FontWeight.w900, italic: true, anchor: Alignment.center);
    c.drawRect(Rect.fromLTWH(ctr.dx - 100, ctr.dy + 58, 200, 4), _fill(Colors.white));
    final sv = DashSlots.v(f, 11, Rect.fromLTWH(ctr.dx - 100, ctr.dy + 64, 200, 74), 'KMH', '', fmt(f.speed));
    drawText(c, sv.value, Offset(ctr.dx, ctr.dy + 92),
        size: 50, weight: FontWeight.w900, anchor: Alignment.center);
    drawText(c, sv.labelUnit, Offset(ctr.dx, ctr.dy + 124),
        size: 20, weight: FontWeight.w800, anchor: Alignment.center);
    c.restore();

    // ---- แถบเงินล่าง + ไฟ shift ----
    const by = kVH - 34;
    c.drawRect(
        const Rect.fromLTWH(sx, by, sw, 26),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE8E8E8), Color(0xFF9A9A9A)],
          ).createShader(const Rect.fromLTWH(sx, by, sw, 26)));
    const nl = 10;
    final span = math.max(1, f.redline - f.shiftStart);
    final lit = (clampD((f.rpm - f.shiftStart) / span, 0, 1) * nl).ceil();
    for (var i = 0; i < nl; i++) {
      var col = i < lit
          ? (i < 4 ? kGreen : (i < 7 ? kAmber : kRed))
          : const Color(0xFF3A3A3A);
      if (f.atRedline) col = blink ? kBlue : const Color(0xFF3A3A3A);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(330.0 + i * 36, by + 5, 28, 16), const Radius.circular(4)),
          _fill(col));
    }
  }

  @override
  bool shouldRepaint(covariant RedStripePainter old) => true;
}

// ======================================================================
//  ECU: รอบตัวใหญ่ + แถบรอบไล่สีด้านบน + เกียร์/ความเร็วตัวใหญ่ + แถวค่าล่าง
// ======================================================================
class EcuPainter extends CustomPainter {
  EcuPainter(this.f);
  final Frame f;
  static const _y = Color(0xFFF5C518);

  @override
  void paint(Canvas canvas, Size size) {
    DashSlots.begin('ecu', size);
    drawStage(canvas, size, _draw);
  }

  void _lab(Canvas c, String s, Offset at, Alignment a) =>
      drawText(c, s, at, size: 20, weight: FontWeight.w700, color: _y, anchor: a);

  void _box(Canvas c, double x, double w, String title, double frac, Color col) {
    c.drawRect(Rect.fromLTWH(x, 418, w, 34), _stroke(const Color(0xFF666666), 2));
    c.drawRect(Rect.fromLTWH(x + 2, 420, (w - 4) * clampD(frac, 0, 1), 30), _fill(col));
    drawText(c, title, Offset(x + w / 2, 435),
        size: 16, weight: FontWeight.w800, color: Colors.black, anchor: Alignment.center);
  }

  void _draw(Canvas c) {
    final blink = _blink(f);
    final max = f.maxRpm.toDouble();
    final rv = DashSlots.v(f, 10, const Rect.fromLTWH(10, 16, 330, 84), 'RPM', '', fmt(f.rpm),
        color: f.atRedline && blink ? kRed : Colors.white);
    drawText(c, rv.value, const Offset(20, 24),
        size: 72,
        weight: FontWeight.w900,
        color: rv.color);
    drawText(c, rv.labelUnit, const Offset(250, 74),
        size: 24, weight: FontWeight.w700, anchor: Alignment.bottomLeft);

    const bx = 20.0, bw = 960.0, by = 104.0, bh = 30.0;
    c.drawRect(const Rect.fromLTWH(bx, by, bw, bh), _fill(const Color(0xFF1A1A1A)));
    final ss = clampD(f.shiftStart / max, 0, 1);
    final rl = clampD(f.redline / max, ss, 1);
    c.drawRect(
        Rect.fromLTWH(bx, by, bw * clampD(f.rpm / max, 0, 1), bh),
        Paint()
          ..shader = LinearGradient(
            colors: const [
              Color(0xFFFFE600),
              Color(0xFFFFB000),
              Color(0xFFFF5A00),
              Color(0xFFFF1010)
            ],
            stops: [0, ss, rl, 1],
          ).createShader(const Rect.fromLTWH(bx, by, bw, bh)));
    for (var k = 1; k * 1000 <= max; k++) {
      final x = bx + bw * k * 1000 / max;
      c.drawRect(Rect.fromLTWH(x - 1, by, 2, bh), _fill(Colors.black));
      drawText(c, '$k', Offset(x, by + bh + 6),
          size: 18,
          anchor: Alignment.topCenter,
          color: k * 1000 >= f.redline ? kRed : const Color(0xFFDDDDDD));
    }

    final tr0 = DashSlots.v(f, 11, const Rect.fromLTWH(20, 164, 236, 70), 'TRIP', 'km', fmt(f.trip, 1));
    _lab(c, tr0.labelUnit, const Offset(250, 170), Alignment.topRight);
    drawText(c, tr0.value, const Offset(250, 196),
        size: 30, weight: FontWeight.w800, anchor: Alignment.topRight);
    final fu0 = DashSlots.v(f, 12, const Rect.fromLTWH(20, 234, 236, 70), 'FUEL', '%', fmt(f.fuel));
    _lab(c, fu0.labelUnit, const Offset(250, 240), Alignment.topRight);
    drawText(c, fu0.value, const Offset(250, 266),
        size: 30, weight: FontWeight.w800, anchor: Alignment.topRight);

    _lab(c, 'GEAR', const Offset(430, 170), Alignment.topCenter);
    drawText(c, f.gear, const Offset(430, 268),
        size: 140, weight: FontWeight.w900, anchor: Alignment.center);
    final sp0 = DashSlots.v(f, 13, const Rect.fromLTWH(560, 164, 420, 166), 'SPEED', 'km/h', fmt(f.speed));
    _lab(c, sp0.label, const Offset(920, 170), Alignment.topRight);
    drawText(c, sp0.value, const Offset(920, 268),
        size: sp0.over ? 110 : 140, weight: FontWeight.w900, anchor: Alignment.centerRight);
    drawText(c, sp0.unit, const Offset(975, 320),
        size: 20, color: const Color(0xFFCCCCCC), anchor: Alignment.bottomRight);

    final cols = <(String, String, bool)>[
      ('WATER °C', fmt(f.ect), f.ectHot),
      ('BATT V', fmt(f.volt, 1), false),
      ('BOOST bar', fmt(f.boost, 2), false),
      ('LOAD %', fmt(f.load), false),
      ('IAT °C', fmt(f.iat), false),
    ];
    for (var i = 0; i < cols.length; i++) {
      final x = 100.0 + i * 200;
      final o = DashSlots.v(f, i, Rect.fromLTWH(x - 98, 336, 196, 76), cols[i].$1, '', cols[i].$2);
      final col = (o.labelUnit, o.value, !o.over && cols[i].$3);
      _lab(c, col.$1, Offset(x, 342), Alignment.topCenter);
      drawText(c, col.$2, Offset(x, 368),
          size: i == 2 ? 40 : 34,
          weight: FontWeight.w900,
          anchor: Alignment.topCenter,
          color: col.$3
              ? (blink ? kRed : const Color(0xFFFF8A3A))
              : Colors.white);
    }

    _box(c, 20, 180, 'TPS ${fmt(f.tps)}%', (f.tps ?? 0) / 100, _green);
    _box(c, 220, 360, 'FUEL', (f.fuel ?? 0) / 100, _green);
    for (final v in const [0, 50, 100]) {
      drawText(c, '$v', Offset(220 + 360 * v / 100, 412),
          size: 13, anchor: Alignment.bottomCenter, color: const Color(0xFFAAAAAA));
    }
    _box(c, 600, 180, 'ENGINE', 1,
        f.rpm > 400 ? (f.ectHot ? kRed : _green) : const Color(0xFF555555));
    _box(c, 800, 180, 'LINK', 1, f.link == LinkState.connected ? _green : kAmber);
  }

  @override
  bool shouldRepaint(covariant EcuPainter old) => true;
}

// ======================================================================
//  Center tach: เกจกลางจอ (เหลือง/แดง) + 4 ช่องซ้าย + 4 ช่องขวา
//  แสงเงา: ช่องนูน · ขอบโลหะ · เงาเข็ม · กระจกสะท้อน (ไม่มีเบลอ = เบาเครื่อง)
//  ส่วนที่ไม่ขยับ (พื้น ช่อง หน้าปัด ตัวเลข) วาดครั้งเดียวเก็บเป็นภาพ แล้วใช้ซ้ำทุกเฟรม
//  ลูกเล่น: เปิดหน้าแล้วเข็มกวาดสุดแล้วกลับ · ขีดค้างรอบสูงสุด 3 วิ · โซนแดงสว่างขึ้นเมื่อใกล้รอบเปลี่ยนเกียร์
// ======================================================================
class CenterTachPainter extends CustomPainter {
  CenterTachPainter(this.f);
  final Frame f;
  static const _yl = Color(0xFFF2E04A);
  static const _ctr = Offset(500, 232);
  static const _rad = 220.0;
  static const _a0 = math.pi / 2, _sweep = math.pi * 1.5;
  static const _cw = 255.0, _ch = 100.0;

  // ภาพส่วนที่ไม่ขยับ (สร้างใหม่เมื่อรอบสูงสุด/รอบตัดเปลี่ยน)
  static ui.Picture? _bg, _glass;
  static String _bgKey = '';
  // เวลาจริง: ใช้จับ "เพิ่งเปิดหน้า" (ไม่ได้วาดนานกว่า 1.5 วิ) + ขีดค้างรอบสูงสุด
  static final _clk = Stopwatch()..start();
  static double _lastT = -10, _sweepT0 = -10, _peak = 0, _peakAt = 0;

  @override
  void paint(Canvas canvas, Size size) {
    DashSlots.begin('center', size);
    drawStage(canvas, size, _draw);
  }

  double _ang(double v) => _a0 + _sweep * clampD(v / f.maxRpm, 0, 1);

  static double _ease(double x) {
    x = clampD(x, 0, 1);
    return x * x * (3 - 2 * x);
  }

  // ---------- ส่วนนิ่ง ----------
  void _cellBody(Canvas c, double x, double y, bool right) {
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, _cw, _ch), const Radius.circular(7));
    c.drawRRect(r.shift(const Offset(0, 6)), _fill(const Color(0x99000000))); // เงาใต้ช่อง
    c.drawRRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF474747), Color(0xFF2A2A2A), Color(0xFF1A1A1A)],
            stops: [0, 0.45, 1],
          ).createShader(r.outerRect));
    c.drawRRect(r, _stroke(const Color(0xFF0A0A0A), 1.5));
    c.drawLine(Offset(x + 7, y + 1.5), Offset(x + _cw - 7, y + 1.5), _stroke(const Color(0x38FFFFFF), 1.5)); // ขอบบนสะท้อนแสง
    // ร่องแถบขีด
    final sx = right ? x + _cw - 28 : x + 4;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(sx, y + 6, 24, _ch - 12), const Radius.circular(3)), _fill(const Color(0xFF0E0E0E)));
  }

  void _boxFrame(Canvas c, double x, double y, double w, double h) {
    final o = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(6));
    c.drawRRect(o.shift(const Offset(0, 4)), _fill(const Color(0x99000000)));
    c.drawRRect(
        o,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF4F4F4), Color(0xFF9A9A9A)],
          ).createShader(o.outerRect));
    final i = RRect.fromRectAndRadius(Rect.fromLTWH(x + 3, y + 3, w - 6, h - 6), const Radius.circular(4));
    c.drawRRect(
        i,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF050505), Color(0xFF242424)],
          ).createShader(i.outerRect));
  }

  ui.Picture _makeBg() {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const all = Rect.fromLTWH(0, 0, kVW, kVH);
    c.drawRect(
        all,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0, -0.2),
            radius: 0.9,
            colors: [Color(0xFF333333), Color(0xFF101010)],
          ).createShader(all));
    for (var i = 0; i < 4; i++) {
      _cellBody(c, 16, 14.0 + i * 110, false);
      _cellBody(c, kVW - 271, 14.0 + i * 110, true);
    }

    final max = f.maxRpm.toDouble();
    final rect = Rect.fromCircle(center: _ctr, radius: _rad);
    void sector(double from, double to, Color col) {
      if (to <= from) return;
      c.drawPath(Path()..moveTo(_ctr.dx, _ctr.dy)..arcTo(rect, from, to - from, false)..close(), _fill(col));
    }

    // เงาใต้เกจ + ขอบโลหะ
    c.drawCircle(_ctr + const Offset(0, 9), _rad + 13, _fill(const Color(0xAA000000)));
    c.drawCircle(
        _ctr,
        _rad + 12,
        Paint()
          ..shader = const SweepGradient(colors: [
            Color(0xFF8E8E8E), Color(0xFF2E2E2E), Color(0xFFD8D8D8), Color(0xFF3A3A3A),
            Color(0xFFB0B0B0), Color(0xFF2E2E2E), Color(0xFF8E8E8E),
          ]).createShader(Rect.fromCircle(center: _ctr, radius: _rad + 12)));
    c.drawCircle(_ctr, _rad + 3, _fill(const Color(0xFF111111)));
    final red = _ang(f.redline.toDouble());
    sector(_a0, red, const Color(0xFFE8DC5A));
    sector(red, _a0 + _sweep, const Color(0xFFD41818));
    sector(0, math.pi / 2, const Color(0xFF4A4A4A));
    // เงาขอบด้านในหน้าปัด (ขอบมืด กลางสว่าง = ดูโค้งลึก)
    c.drawCircle(
        _ctr,
        _rad,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0x00000000), Color(0x00000000), Color(0x66000000)],
            stops: [0, 0.72, 1],
          ).createShader(rect));
    for (var v = 0; v <= max; v += 250) {
      final a = _ang(v.toDouble());
      final maj = v % 1000 == 0;
      c.drawLine(_pol(_ctr, a, _rad * (maj ? 0.86 : 0.92)), _pol(_ctr, a, _rad), _stroke(const Color(0xFF1E1E1E), maj ? 3 : 1.5));
    }
    for (var k = 0; k * 1000 <= max; k++) {
      final hot = k * 1000 >= f.redline;
      drawText(c, '$k', _pol(_ctr, _ang(k * 1000.0), _rad * 0.75),
          size: 34,
          weight: FontWeight.w800,
          anchor: Alignment.center,
          color: hot ? Colors.white : const Color(0xFF222222),
          shadow: hot ? const Color(0x88000000) : const Color(0x55FFFFFF),
          shadowOffset: hot ? const Offset(0, 2) : const Offset(0, 1.5));
    }
    // จานกลาง: เงารอบนอก + ไล่เข้ม + วงเหลือง
    c.drawCircle(_ctr + const Offset(0, 4), _rad * 0.61, _fill(const Color(0x88000000)));
    final inner = Rect.fromCircle(center: _ctr, radius: _rad * 0.6);
    c.drawCircle(
        _ctr,
        _rad * 0.6,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0, -0.4),
            colors: [Color(0xFF262626), Color(0xFF060606)],
          ).createShader(inner));
    c.drawCircle(_ctr, _rad * 0.56, _stroke(_yl, 4));
    c.drawCircle(_ctr, _rad * 0.56 - 3, _stroke(const Color(0x66000000), 2));
    drawText(c, 'OYT', Offset(_ctr.dx, _ctr.dy - 50),
        size: 40, weight: FontWeight.w900, italic: true, color: _yl, anchor: Alignment.center, shadow: const Color(0xAA000000));
    _boxFrame(c, _ctr.dx + 14, _ctr.dy + 18, 58, 78);
    _boxFrame(c, _ctr.dx + 78, _ctr.dy + 18, 110, 78);
    _boxFrame(c, _ctr.dx + 14, _ctr.dy + 102, 174, 58);
    return rec.endRecording();
  }

  /// กระจกหน้าปัด: แสงสะท้อนโค้งครึ่งบน (วาดทับเข็ม)
  static ui.Picture _makeGlass() {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: _ctr, radius: _rad)));
    final g = Rect.fromCenter(center: _ctr + const Offset(-30, -_rad * 0.42), width: _rad * 1.75, height: _rad * 1.1);
    c.drawOval(
        g,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x2EFFFFFF), Color(0x00FFFFFF)],
          ).createShader(g));
    c.restore();
    return rec.endRecording();
  }

  // ---------- ส่วนขยับ ----------
  void _strip(Canvas c, double x, double y, double h, double frac) {
    const n = 10;
    final on = (clampD(frac, 0, 1) * n).round();
    for (var i = 0; i < n; i++) {
      c.drawRect(Rect.fromLTWH(x, y + h - 6 - (i + 1) * (h - 8) / n, 16, (h - 8) / n - 3), _fill(i < on ? _yl : const Color(0xFF34342A)));
    }
  }

  void _cells(Canvas c, double x, bool right, List<(String, String, double, bool)> list, bool blink, int base) {
    for (var i = 0; i < list.length; i++) {
      final y = 14.0 + i * 110;
      final r = Rect.fromLTWH(x, y, _cw, _ch);
      final i0 = list[i];
      final o = DashSlots.v(f, base + i, r, i0.$1, '', i0.$2, frac: i0.$3);
      final it = (o.labelUnit, o.value, o.frac ?? 0, !o.over && i0.$4);
      _strip(c, right ? x + _cw - 24 : x + 8, y, _ch, it.$3);
      final tx = right ? x + _cw - 36 : x + 34;
      drawText(c, it.$2, Offset(tx, y + 70),
          size: 58,
          weight: FontWeight.w900,
          anchor: right ? Alignment.bottomRight : Alignment.bottomLeft,
          color: it.$4 && blink ? kRed : _yl,
          shadow: const Color(0xCC000000));
      drawText(c, it.$1, Offset(tx, y + 84),
          size: 13,
          weight: FontWeight.w700,
          color: const Color(0xFFBBBBBB),
          anchor: right ? Alignment.topRight : Alignment.topLeft,
          shadow: const Color(0xAA000000),
          shadowOffset: const Offset(0, 1.5));
    }
  }

  void _boxVal(Canvas c, double x, double y, double w, double h, String v, String l) {
    drawText(c, v, Offset(x + w / 2, y + h * 0.42), size: h * 0.5, weight: FontWeight.w800, anchor: Alignment.center, shadow: const Color(0xAA000000));
    drawText(c, l, Offset(x + w / 2, y + h - 12), size: 11, weight: FontWeight.w700, color: const Color(0xFFBBBBBB), anchor: Alignment.center);
  }

  void _needle(Canvas c, double rpm, Color col) {
    final a = _ang(rpm);
    final dir = Offset(math.cos(a), math.sin(a));
    final nrm = Offset(-dir.dy, dir.dx);
    Path shape(Offset o) => Path()
      ..moveTo((_ctr + o - dir * (_rad * 0.16) + nrm * 5).dx, (_ctr + o - dir * (_rad * 0.16) + nrm * 5).dy)
      ..lineTo((_ctr + o + dir * (_rad * 0.97) + nrm * 1.4).dx, (_ctr + o + dir * (_rad * 0.97) + nrm * 1.4).dy)
      ..lineTo((_ctr + o + dir * (_rad * 0.97) - nrm * 1.4).dx, (_ctr + o + dir * (_rad * 0.97) - nrm * 1.4).dy)
      ..lineTo((_ctr + o - dir * (_rad * 0.16) - nrm * 5).dx, (_ctr + o - dir * (_rad * 0.16) - nrm * 5).dy)
      ..close();
    c.drawPath(shape(const Offset(5, 7)), _fill(const Color(0x73000000))); // เงาเข็มตกบนหน้าปัด
    c.drawPath(shape(Offset.zero), _fill(col));
    c.drawLine(_ctr + dir * 6, _ctr + dir * (_rad * 0.9), _stroke(const Color(0x59FFFFFF), 1.2)); // สันเข็มสะท้อนแสง
    // ดุมกลางนูน
    c.drawCircle(_ctr + const Offset(3, 5), 17, _fill(const Color(0x66000000)));
    c.drawCircle(
        _ctr,
        16,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.35, -0.45),
            colors: [Color(0xFFFF8A8A), Color(0xFFD01010), Color(0xFF6A0000)],
            stops: [0, 0.55, 1],
          ).createShader(Rect.fromCircle(center: _ctr, radius: 16)));
  }

  void _draw(Canvas c) {
    final blink = _blink(f);
    final now = _clk.elapsedMicroseconds / 1e6;
    final dt = now - _lastT;
    if (dt > 1.5) {
      _sweepT0 = now; // เพิ่งเปิดหน้านี้ → เข็มกวาด
      _peak = 0;
    }
    _lastT = now;

    final key = '${f.maxRpm}/${f.redline}';
    if (_bg == null || key != _bgKey) {
      _bg?.dispose();
      _bg = _makeBg();
      _bgKey = key;
    }
    _glass ??= _makeGlass();
    c.drawPicture(_bg!);

    _cells(c, 16, false, [
      ('MANIFOLD PRESSURE', fmt(f.map), (f.map ?? 0) / 250, false),
      ('BOOST', fmt(f.boost, 1), ((f.boost ?? -1) + 1) / 3, false),
      ('THROTTLE POSITION', fmt(f.tps), (f.tps ?? 0) / 100, false),
      ('FUEL LEVEL', fmt(f.fuel), (f.fuel ?? 0) / 100, false),
    ], blink, 0);
    _cells(c, kVW - 271, true, [
      ('COOLANT TEMP', fmt(f.ect), ((f.ect ?? 40) - 40) / 80, f.ectHot),
      ('INTAKE AIR TEMP', fmt(f.iat), (f.iat ?? 0) / 80, false),
      ('BATTERY', fmt(f.volt, 1), ((f.volt ?? 10) - 10) / 6, false),
      ('ENGINE LOAD', fmt(f.load), (f.load ?? 0) / 100, false),
    ], blink, 4);

    final max = f.maxRpm.toDouble();
    // เข็มที่โชว์: ช่วงเปิดหน้า กวาดขึ้นสุด 0.55 วิ แล้วลงมาหาค่าจริง 0.55 วิ
    final st = now - _sweepT0;
    final sweeping = st < 1.1;
    final rpm = !sweeping
        ? f.rpm
        : st < 0.55
            ? max * _ease(st / 0.55)
            : max + (f.rpm - max) * _ease((st - 0.55) / 0.55);

    // โซนแดงสว่างขึ้นเมื่อเข้าใกล้รอบเปลี่ยนเกียร์ · ถึงรอบตัดกะพริบ
    if (!sweeping && f.shiftStart > 0 && f.rpm >= f.shiftStart && f.redline > f.shiftStart) {
      final k = f.atRedline ? (blink ? 0.55 : 0.15) : 0.35 * (f.rpm - f.shiftStart) / (f.redline - f.shiftStart);
      final red = _ang(f.redline.toDouble());
      final rect = Rect.fromCircle(center: _ctr, radius: _rad);
      c.drawPath(
          Path()
            ..addArc(rect, red, _a0 + _sweep - red)
            ..arcTo(Rect.fromCircle(center: _ctr, radius: _rad * 0.62), _a0 + _sweep, red - _a0 - _sweep, false)
            ..close(),
          _fill(Color.fromRGBO(255, 230, 200, clampD(k, 0, 0.6))));
    }

    // ขีดค้างรอบสูงสุด 3 วิ แล้วค่อย ๆ ลง
    if (!sweeping) {
      if (f.rpm >= _peak) {
        _peak = f.rpm;
        _peakAt = now;
      } else if (now - _peakAt > 3) {
        _peak = math.max(f.rpm, _peak - 4000 * dt);
      }
      if (_peak > f.rpm + 200) {
        final a = _ang(_peak);
        c.drawLine(_pol(_ctr, a, _rad * 0.88), _pol(_ctr, a, _rad + 2), _stroke(Colors.white, 4)..strokeCap = StrokeCap.round);
      }
    }

    _boxVal(c, _ctr.dx + 14, _ctr.dy + 18, 58, 78, f.gear, 'GEAR');
    final sv = DashSlots.v(f, 10, Rect.fromLTWH(_ctr.dx + 78, _ctr.dy + 18, 110, 78), 'SPEED KPH', '', fmt(f.speed));
    _boxVal(c, _ctr.dx + 78, _ctr.dy + 18, 110, 78, sv.value, sv.labelUnit);
    final rv = DashSlots.v(f, 11, Rect.fromLTWH(_ctr.dx + 14, _ctr.dy + 102, 174, 58), 'RPM', '', fmt(f.rpm));
    _boxVal(c, _ctr.dx + 14, _ctr.dy + 102, 174, 58, rv.value, rv.labelUnit);

    _needle(c, rpm, !sweeping && f.atRedline && blink ? Colors.white : const Color(0xFFE01010));
    c.drawPicture(_glass!);
  }

  @override
  bool shouldRepaint(covariant CenterTachPainter old) => true;
}
