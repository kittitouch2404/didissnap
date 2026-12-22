import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;

import 'dash_slots.dart';
import 'live.dart';
import 'paint_utils.dart';

// หน้าดีไซน์เพิ่ม 2 แบบ (พื้นที่สมมติ 1000x460 เหมือนหน้าอื่น)
//  ส่วนที่ไม่ขยับวาดครั้งเดียวเก็บเป็นภาพ (ui.Picture) ใช้ซ้ำทุกเฟรม · ไม่มีเบลอ = เบาเครื่อง

Paint _fill(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w;
Offset _pol(Offset c, double a, double r) => c + Offset(math.cos(a), math.sin(a)) * r;
bool _blink(Frame f) => (f.time * 8).floor().isEven;
double _ease(double x) {
  x = clampD(x, 0, 1);
  return x * x * (3 - 2 * x);
}

const _yl = Color(0xFFF2D24A);

/// เข็มเรียว + เงาตกบนหน้าปัด + ดุมกลางนูน
void _needle(Canvas c, Offset ctr, double a, double len, Color col) {
  final dir = Offset(math.cos(a), math.sin(a));
  final nrm = Offset(-dir.dy, dir.dx);
  Path shape(Offset o) {
    final b = ctr + o - dir * (len * 0.15), t = ctr + o + dir * len;
    return Path()
      ..moveTo((b + nrm * 5).dx, (b + nrm * 5).dy)
      ..lineTo((t + nrm * 1.3).dx, (t + nrm * 1.3).dy)
      ..lineTo((t - nrm * 1.3).dx, (t - nrm * 1.3).dy)
      ..lineTo((b - nrm * 5).dx, (b - nrm * 5).dy)
      ..close();
  }

  c.drawPath(shape(const Offset(5, 7)), _fill(const Color(0x73000000)));
  c.drawPath(shape(Offset.zero), _fill(col));
  c.drawLine(ctr + dir * 6, ctr + dir * (len * 0.92), _stroke(const Color(0x59FFFFFF), 1.2));
  c.drawCircle(ctr + const Offset(3, 5), 15, _fill(const Color(0x66000000)));
  c.drawCircle(
      ctr,
      14,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.45),
          colors: [Color(0xFFFF8A8A), Color(0xFFD01010), Color(0xFF6A0000)],
          stops: [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: ctr, radius: 14)));
}

// ======================================================================
//  Twin dial: เกจรอบ (ซ้าย) + เกจความเร็ว (ขวา) วงเหลือง ขอบโลหะ · 4 ช่องซ้าย + 4 ช่องขวา
//  ช่องข้อมูลมุมล่างขวาของแต่ละเกจ · กดค้างที่ช่องไหนเลือกค่าเองได้
// ======================================================================
class TwinDialPainter extends CustomPainter {
  TwinDialPainter(this.f);
  final Frame f;

  static const _l = Offset(330, 234), _r = Offset(670, 234);
  static const _rad = 164.0;
  static const _a0 = math.pi / 2, _sw = math.pi * 1.5;
  static const _cx = [8.0, 842.0];
  static const _cw = 150.0, _chh = 103.0;

  static ui.Picture? _bg;
  static String _bgKey = '';
  static final _clk = Stopwatch()..start();
  static double _lastT = -10, _sweepT0 = -10, _peak = 0, _peakAt = 0;

  @override
  void paint(Canvas canvas, Size size) {
    DashSlots.begin('twin', size);
    drawStage(canvas, size, _draw);
  }

  double _speedMax() => (f.maxSpeed / 20).ceil() * 20.0;

  // ---------- ส่วนนิ่ง ----------
  void _cellBody(Canvas c, double x, double y, bool right) {
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, _cw, _chh), const Radius.circular(6));
    c.drawRRect(r.shift(const Offset(0, 5)), _fill(const Color(0x99000000)));
    c.drawRRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF3E3E3E), Color(0xFF262626), Color(0xFF171717)],
            stops: [0, 0.45, 1],
          ).createShader(r.outerRect));
    c.drawRRect(r, _stroke(const Color(0xFF0A0A0A), 1.5));
    c.drawLine(Offset(x + 6, y + 1.5), Offset(x + _cw - 6, y + 1.5), _stroke(const Color(0x38FFFFFF), 1.5));
  }

  void _dialFace(Canvas c, Offset ctr, double max, double red, double step, double labelStep, double div, bool tach) {
    double ang(double v) => _a0 + _sw * clampD(v / max, 0, 1);
    final rect = Rect.fromCircle(center: ctr, radius: _rad);
    void sector(double from, double to, Color col) {
      if (to <= from) return;
      c.drawPath(Path()..moveTo(ctr.dx, ctr.dy)..arcTo(rect, from, to - from, false)..close(), _fill(col));
    }

    c.drawCircle(ctr + const Offset(0, 9), _rad + 9, _fill(const Color(0xAA000000)));
    c.drawCircle(
        ctr,
        _rad + 6,
        Paint()
          ..shader = const SweepGradient(colors: [
            Color(0xFF8E8E8E), Color(0xFF2E2E2E), Color(0xFFD8D8D8), Color(0xFF3A3A3A),
            Color(0xFFB0B0B0), Color(0xFF2E2E2E), Color(0xFF8E8E8E),
          ]).createShader(Rect.fromCircle(center: ctr, radius: _rad + 6)));
    c.drawCircle(ctr, _rad + 1, _fill(const Color(0xFF111111)));
    final ra = red > 0 && red < max ? ang(red) : _a0 + _sw;
    sector(_a0, ra, _yl);
    sector(ra, _a0 + _sw, const Color(0xFFD41818));
    sector(0, math.pi / 2, const Color(0xFF151515));
    // ขอบหน้าปัดด้านในมืด = ดูโค้งลึก
    c.drawCircle(
        ctr,
        _rad,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0x00000000), Color(0x00000000), Color(0x66000000)],
            stops: [0, 0.74, 1],
          ).createShader(rect));
    for (var v = 0.0; v <= max + 0.01; v += step) {
      final a = ang(v);
      final maj = (v / labelStep - (v / labelStep).round()).abs() < 0.001;
      c.drawLine(_pol(ctr, a, _rad * (maj ? 0.86 : 0.92)), _pol(ctr, a, _rad - 1), _stroke(const Color(0xFF1E1E1E), maj ? 3 : 1.5));
    }
    for (var v = 0.0; v <= max + 0.01; v += labelStep) {
      final hot = red > 0 && v >= red;
      drawText(c, (v / div).round().toString(), _pol(ctr, ang(v), _rad * 0.76),
          size: tach ? 30 : 20,
          weight: FontWeight.w800,
          anchor: Alignment.center,
          color: hot ? Colors.white : const Color(0xFF1E1E1E),
          shadow: hot ? const Color(0x88000000) : const Color(0x55FFFFFF),
          shadowOffset: const Offset(0, 1.5));
    }
    // จานกลาง
    c.drawCircle(ctr + const Offset(0, 4), _rad * 0.63, _fill(const Color(0x88000000)));
    c.drawCircle(
        ctr,
        _rad * 0.62,
        Paint()
          ..shader = const RadialGradient(center: Alignment(0, -0.4), colors: [Color(0xFF242424), Color(0xFF050505)])
              .createShader(Rect.fromCircle(center: ctr, radius: _rad * 0.62)));
    c.drawCircle(ctr, _rad * 0.55, _stroke(const Color(0xFFB89A2A), 3));
    drawText(c, tach ? 'x1000 RPM' : 'km/h', ctr + const Offset(0, -44),
        size: 13, weight: FontWeight.w700, color: const Color(0xFF9A9A9A), anchor: Alignment.center);
    // ช่องข้อมูลมุมล่างขวา (2 ช่องซ้อน)
    for (final (y, h) in [(14.0, 50.0), (68.0, 42.0)]) {
      final o = RRect.fromRectAndRadius(Rect.fromLTWH(ctr.dx + 12, ctr.dy + y, 112, h), const Radius.circular(5));
      c.drawRRect(o.shift(const Offset(0, 3)), _fill(const Color(0x99000000)));
      c.drawRRect(
          o,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF3A3A3A), Color(0xFF0C0C0C)],
            ).createShader(o.outerRect));
      c.drawRRect(o, _stroke(const Color(0xFF5A5A5A), 1));
    }
  }

  ui.Picture _makeBg() {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const all = Rect.fromLTWH(0, 0, kVW, kVH);
    c.drawRect(
        all,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0, -0.1),
            radius: 0.9,
            colors: [Color(0xFF2C2C2C), Color(0xFF0C0C0C)],
          ).createShader(all));
    // ลายเส้นทแยงจาง ๆ (พื้นผิวแบบโลหะขัด)
    final ln = _stroke(const Color(0x0CFFFFFF), 1);
    for (var x = -kVH; x < kVW; x += 9) {
      c.drawLine(Offset(x, kVH), Offset(x + kVH, 0), ln);
    }
    for (var i = 0; i < 4; i++) {
      _cellBody(c, _cx[0], 12 + i * 111.0, false);
      _cellBody(c, _cx[1], 12 + i * 111.0, true);
    }
    final rmax = f.maxRpm.toDouble();
    _dialFace(c, _l, rmax, f.redline.toDouble(), 250, 1000, 1000, true);
    final smax = _speedMax();
    final lab = smax <= 140 ? 10.0 : 20.0;
    _dialFace(c, _r, smax, 0, lab / 2, lab, 1, false);
    drawBrand(c, const Offset(500, 436), 24);
    return rec.endRecording();
  }

  // ---------- ส่วนขยับ ----------
  void _cells(Canvas c, int col, List<(String, String, String, double, bool)> list, bool blink) {
    final x = _cx[col];
    final right = col == 1;
    for (var i = 0; i < list.length; i++) {
      final y = 12 + i * 111.0;
      final r = Rect.fromLTWH(x, y, _cw, _chh);
      final d = list[i];
      final o = DashSlots.v(f, col * 4 + i, r, d.$1, d.$2, d.$3, frac: d.$4);
      final warn = !o.over && d.$5;
      // แถบขีดแนวตั้ง 8 ขั้น
      const n = 8;
      final on = (clampD(o.frac ?? 0, 0, 1) * n).round();
      final mx = right ? x + _cw - 30 : x + 10;
      for (var k = 0; k < n; k++) {
        c.drawRect(Rect.fromLTWH(mx, y + _chh - 14 - k * 10.5, 20, 6.5), _fill(k < on ? _yl : const Color(0xFF3A3626)));
      }
      final tx = right ? x + _cw - 40 : x + 40;
      final an = right ? Alignment.bottomRight : Alignment.bottomLeft;
      drawText(c, o.value, Offset(tx, y + 62),
          size: 46, weight: FontWeight.w900, anchor: an, color: warn && blink ? kRed : _yl, shadow: const Color(0xCC000000));
      drawText(c, o.label, Offset(tx, y + 72),
          size: 12, weight: FontWeight.w700, color: const Color(0xFFBBBBBB), anchor: right ? Alignment.topRight : Alignment.topLeft);
      if (o.unit.isNotEmpty) {
        drawText(c, o.unit, Offset(right ? x + 8 : x + _cw - 8, y + _chh - 8),
            size: 12, weight: FontWeight.w700, color: const Color(0xFF8A8A8A), anchor: right ? Alignment.bottomLeft : Alignment.bottomRight);
      }
    }
  }

  void _boxes(Canvas c, Offset ctr, int base, (String, String, String) top, (String, String, String) bot) {
    for (final (k, y, h, d) in [(0, 14.0, 50.0, top), (1, 68.0, 42.0, bot)]) {
      final r = Rect.fromLTWH(ctr.dx + 12, ctr.dy + y, 112, h);
      final o = DashSlots.v(f, base + k, r, d.$1, d.$2, d.$3);
      drawText(c, o.value, Offset(r.left + 8, r.top + (k == 0 ? 6 : 4)), size: k == 0 ? 28 : 24, weight: FontWeight.w800, shadow: const Color(0xAA000000));
      drawText(c, o.label, Offset(r.left + 8, r.bottom - 4), size: 10, weight: FontWeight.w700, color: const Color(0xFFAAAAAA), anchor: Alignment.bottomLeft);
      if (o.unit.isNotEmpty) {
        drawText(c, o.unit, Offset(r.right - 6, r.top + 5), size: 10, weight: FontWeight.w700, color: const Color(0xFFAAAAAA), anchor: Alignment.topRight);
      }
    }
  }

  void _draw(Canvas c) {
    final blink = _blink(f);
    final now = _clk.elapsedMicroseconds / 1e6;
    final dt = now - _lastT;
    if (dt > 1.5) {
      _sweepT0 = now;
      _peak = 0;
    }
    _lastT = now;
    final key = '${f.maxRpm}/${f.redline}/${f.maxSpeed}';
    if (_bg == null || key != _bgKey) {
      _bg?.dispose();
      _bg = _makeBg();
      _bgKey = key;
    }
    c.drawPicture(_bg!);

    _cells(c, 0, [
      ('MAP', 'kPa', fmt(f.map), (f.map ?? 0) / 250, false),
      ('COOLANT', '°C', fmt(f.ect), ((f.ect ?? 40) - 40) / 80, f.ectHot),
      ('INTAKE AIR', '°C', fmt(f.iat), (f.iat ?? 0) / 80, false),
      ('ENGINE LOAD', '%', fmt(f.load), (f.load ?? 0) / 100, false),
    ], blink);
    _cells(c, 1, [
      ('IGN TIMING', '°', fmt(f.timing), ((f.timing ?? 0) + 10) / 60, false),
      ('THROTTLE', '%', fmt(f.tps), (f.tps ?? 0) / 100, false),
      ('BATTERY', 'V', fmt(f.volt, 1), ((f.volt ?? 10) - 10) / 6, false),
      ('AFR', '', fmt(f.afr, 1), ((f.afr ?? 10) - 10) / 10, false),
    ], blink);

    // เปิดหน้า: เข็มทั้งสองกวาดขึ้นสุดแล้วลงมาหาค่าจริง
    final st = now - _sweepT0;
    final sweeping = st < 1.1;
    double show(double v, double max) => !sweeping
        ? v
        : st < 0.55
            ? max * _ease(st / 0.55)
            : max + (v - max) * _ease((st - 0.55) / 0.55);
    final rmax = f.maxRpm.toDouble(), smax = _speedMax();
    double angR(double v) => _a0 + _sw * clampD(v / rmax, 0, 1);
    double angS(double v) => _a0 + _sw * clampD(v / smax, 0, 1);

    // โซนแดงสว่างขึ้นเมื่อเข้าใกล้รอบเปลี่ยนเกียร์ · ถึงรอบตัดกะพริบ
    if (!sweeping && f.shiftStart > 0 && f.rpm >= f.shiftStart && f.redline > f.shiftStart && f.redline < rmax) {
      final k = f.atRedline ? (blink ? 0.55 : 0.15) : 0.35 * (f.rpm - f.shiftStart) / (f.redline - f.shiftStart);
      final red = angR(f.redline.toDouble());
      c.drawPath(
          Path()
            ..addArc(Rect.fromCircle(center: _l, radius: _rad), red, _a0 + _sw - red)
            ..arcTo(Rect.fromCircle(center: _l, radius: _rad * 0.63), _a0 + _sw, red - _a0 - _sw, false)
            ..close(),
          _fill(Color.fromRGBO(255, 230, 200, clampD(k, 0, 0.6))));
    }
    // ขีดค้างรอบสูงสุด 3 วิ
    if (!sweeping) {
      if (f.rpm >= _peak) {
        _peak = f.rpm;
        _peakAt = now;
      } else if (now - _peakAt > 3) {
        _peak = math.max(f.rpm, _peak - 4000 * dt);
      }
      if (_peak > f.rpm + 200) {
        final a = angR(_peak);
        c.drawLine(_pol(_l, a, _rad * 0.86), _pol(_l, a, _rad + 2), _stroke(Colors.white, 4)..strokeCap = StrokeCap.round);
      }
    }

    _boxes(c, _l, 8, ('RPM', '', fmt(f.rpm)), ('FUEL', '%', fmt(f.fuel)));
    _boxes(c, _r, 10, ('SPEED', 'km/h', fmt(f.speed)), ('GEAR', '', f.gear));

    _needle(c, _l, angR(show(f.rpm, rmax)), _rad * 0.95,
        !sweeping && f.atRedline && blink ? Colors.white : const Color(0xFFE01010));
    _needle(c, _r, angS(show(f.speed, smax)), _rad * 0.95, const Color(0xFFE01010));
  }

  @override
  bool shouldRepaint(covariant TwinDialPainter old) => true;
}

// ======================================================================
//  Six arc: 6 เกจครึ่งวงในกรอบดำ (3 x 2) · แถบส้มทองแดงตามค่า · กดค้างที่เกจไหนเลือกค่าเองได้
// ======================================================================
class SixArcPainter extends CustomPainter {
  SixArcPainter(this.f);
  final Frame f;

  static const _gap = 12.0, _m = 10.0;
  static const _w = (kVW - 2 * _m - 2 * _gap) / 3, _h = (kVH - 2 * _m - _gap) / 2;
  static const _r = 86.0;
  static const _a0 = math.pi * 160 / 180, _sw = math.pi * 220 / 180;
  static const _band = Color(0xFFD9825B);

  static ui.Picture? _bg;
  static String _bgKey = '';

  @override
  void paint(Canvas canvas, Size size) {
    DashSlots.begin('six', size);
    drawStage(canvas, size, _draw);
  }

  Rect _card(int i) => Rect.fromLTWH(_m + (i % 3) * (_w + _gap), _m + (i ~/ 3) * (_h + _gap), _w, _h);
  Offset _ctr(Rect r) => Offset(r.center.dx, r.top + 124);

  static String _num(double v, double span) =>
      span >= 20 || v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  ui.Picture _makeBg(List<(String, String, double?, double?)> cfg) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(const Rect.fromLTWH(0, 0, kVW, kVH), _fill(const Color(0xFF000000)));
    for (var i = 0; i < 6; i++) {
      final r = _card(i);
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(10));
      c.drawRRect(
          rr,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF141414), Color(0xFF050505)],
            ).createShader(r));
      c.drawRRect(rr, _stroke(const Color(0xFF5E5E5E), 1.5));
      c.drawLine(Offset(r.left + 10, r.top + 1.5), Offset(r.right - 10, r.top + 1.5), _stroke(const Color(0x22FFFFFF), 1.2));
      final ctr = _ctr(r);
      final arc = Rect.fromCircle(center: ctr, radius: _r);
      c.drawArc(arc, _a0, _sw, false, _stroke(const Color(0xFF2A2A2A), 14)); // ร่องแถบ
      c.drawArc(Rect.fromCircle(center: ctr, radius: _r + 8), _a0, _sw, false, _stroke(Colors.white, 2.2));
      final (label, unit, lo, hi) = cfg[i];
      const n = 8;
      for (var k = 0; k <= n; k++) {
        final a = _a0 + _sw * k / n;
        c.drawLine(_pol(ctr, a, _r + 8), _pol(ctr, a, _r + 16), _stroke(Colors.white, 2));
        if (lo != null && hi != null) {
          drawText(c, _num(lo + (hi - lo) * k / n, hi - lo), _pol(ctr, a, _r + 29),
              size: 14, weight: FontWeight.w600, color: const Color(0xFFDDDDDD), anchor: Alignment.center);
        }
      }
      if (unit.isNotEmpty) {
        drawText(c, unit, ctr + const Offset(0, -34), size: 17, weight: FontWeight.w700, color: const Color(0xFFDDDDDD), anchor: Alignment.center);
      }
      // ป้ายชื่อขาว (แตะค้างเปลี่ยนค่า)
      final lb = Rect.fromCenter(center: Offset(ctr.dx, r.bottom - 22), width: 140, height: 24);
      c.drawRRect(RRect.fromRectAndRadius(lb, const Radius.circular(3)), _fill(const Color(0xFFEDEDED)));
      drawText(c, label, Offset(lb.center.dx - 6, lb.center.dy), size: 15, weight: FontWeight.w800, color: Colors.black, anchor: Alignment.center);
      drawText(c, '▾', Offset(lb.right - 10, lb.center.dy), size: 12, weight: FontWeight.w800, color: const Color(0xFF555555), anchor: Alignment.center);
    }
    return rec.endRecording();
  }

  void _draw(Canvas c) {
    final blink = _blink(f);
    final smax = (f.maxSpeed / 25).ceil() * 25.0;
    final rk = f.maxRpm / 1000;
    final defs = <(String, String, String, double?, double, double, bool)>[
      ('SPEED', 'KM/H', fmt(f.speed), f.speed, 0, smax, false),
      ('TACHO', 'X1000', fmt(f.rpm), f.rpm / 1000, 0, rk, f.atRedline),
      ('WATER.T', '°C', fmt(f.ect), f.ect, 50, 130, f.ectHot),
      ('BATTERY', 'V', fmt(f.volt, 1), f.volt, 10, 16, false),
      ('INTAKE', '°C', fmt(f.iat), f.iat, 0, 80, false),
      ('AFR', 'X:1', fmt(f.afr, 1), f.afr, 10, 20, false),
    ];
    final slots = <(SlotV, bool)>[];
    for (var i = 0; i < 6; i++) {
      final d = defs[i];
      final fr = d.$4 == null ? null : clampD((d.$4! - d.$5) / (d.$6 - d.$5), 0, 1);
      final o = DashSlots.v(f, i, _card(i), d.$1, d.$2, d.$3,
          frac: fr, lo: _num(d.$5, d.$6 - d.$5), hi: _num(d.$6, d.$6 - d.$5));
      slots.add((o, !o.over && d.$7));
    }
    // ส่วนนิ่งขึ้นกับค่าที่เลือก (ชื่อ / หน่วย / ช่วงค่า) → สร้างภาพใหม่เมื่อเปลี่ยน
    final cfg = [
      for (final (o, _) in slots) (o.label, o.unit, double.tryParse(o.lo ?? ''), double.tryParse(o.hi ?? '')),
    ];
    final key = cfg.map((e) => '${e.$1}|${e.$2}|${e.$3}|${e.$4}').join(';');
    if (_bg == null || key != _bgKey) {
      _bg?.dispose();
      _bg = _makeBg(cfg);
      _bgKey = key;
    }
    c.drawPicture(_bg!);

    for (var i = 0; i < 6; i++) {
      final (o, warn) = slots[i];
      final r = _card(i);
      final ctr = _ctr(r);
      final fr = clampD(o.frac ?? 0, 0, 1);
      if (fr > 0.002) {
        c.drawArc(Rect.fromCircle(center: ctr, radius: _r), _a0, _sw * fr, false,
            _stroke(warn ? (blink ? kRed : const Color(0xFF8A1A1A)) : _band, 12));
      }
      drawText(c, o.value, ctr + const Offset(0, 18),
          size: 50, weight: FontWeight.w800, anchor: Alignment.center, color: warn && blink ? kRed : Colors.white, shadow: const Color(0xAA000000));
    }
  }

  @override
  bool shouldRepaint(covariant SixArcPainter old) => true;
}
