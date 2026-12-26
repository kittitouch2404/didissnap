import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;

import '../data/services.dart' show kGMetrics;
import 'dash_slots.dart';
import 'live.dart';
import 'paint_utils.dart';

// หน้าเกจโทนดำ-ส้ม 2 แบบ (พื้นที่สมมติ 1000x460 เหมือนหน้าอื่น)
//  osweep = แถบรอบโค้งเป็นช่อง ๆ + ความเร็วกลาง + 6 ช่องซ้ายขวา + PEAK / TOP
//  ohud   = แถบรอบยาวด้านบน + ความเร็วใหญ่ + สเกลเลื่อนซ้าย (ความเร็ว) / ขวา (รอบ) + 4 ช่องล่าง
//  ช่องค่าทุกช่อง กดค้าง = เลือกค่าเอง · ส่วนที่ไม่ขยับ (ลายพื้น / พื้นสนาม) วาดครั้งเดียวเก็บเป็นภาพ · ไม่มีเบลอ = เบาเครื่อง

const _or = Color(0xFFFF7A00); // ส้มหลัก
const _am = Color(0xFFFFB020); // ส้มอ่อน (ต้นแถบ)
const _rd = Color(0xFFFF2A3A); // แดง redline
const _txt = Color(0xFFF4EEE8);
const _lab = Color(0xFFB9B1A8);
const _dim = Color(0xFF7C746C);
const _off = Color(0xFF241C15); // ช่องแถบที่ยังไม่ติด
const _offRed = Color(0xFF3A1210);

const _digit = 'RussoOne';
const _font = 'Rajdhani';

Paint _fill(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w;
Offset _pol(Offset c, double a, double r) => c + Offset(math.cos(a), math.sin(a)) * r;
bool _blink(Frame f) => (f.time * 8).floor().isEven;

/// สีแถบตามตำแหน่ง 0..1 (ส้มอ่อน → ส้ม)
Color _ramp(double t) => Color.lerp(_am, _or, clampD(t, 0, 1))!;

// ---------------------------------------------------------------------------
// ลูกเล่น (เลือกเปิด/ปิดได้ใน หน้าปัด → ลูกเล่นหน้าเกจดำส้ม) · บิตใน AppSettings.fxFlags
// ---------------------------------------------------------------------------
const kFxFloor = 1, kFxTint = 2, kFxGlow = 4, kFxDepth = 8, kFxSpark = 16, kFxSweep = 32, kFxEdge = 64, kFxStreak = 128, kFxPulse = 256;
const kFxAll = 511;

/// รายการลูกเล่น (บิต, ชื่อ) — ใช้ในหน้าตั้งค่า
const kFxList = [
  (kFxFloor, 'พื้นสนามเลื่อนตามความเร็ว'),
  (kFxTint, 'สีพื้นแดงขึ้นตามรอบ'),
  (kFxGlow, 'นีออนเรืองแสง (ตัวเลข / แถบรอบ)'),
  (kFxDepth, 'ช่องค่ามีมิติ (เงา + ขอบสว่าง)'),
  (kFxSpark, 'ประกายที่ปลายแถบรอบ'),
  (kFxSweep, 'กวาดแถบรอบตอนเปิดหน้า'),
  (kFxEdge, 'ขอบจอแดงตอนถึงรอบ'),
  (kFxStreak, 'เส้นความเร็วตอนเร่ง'),
  (kFxPulse, 'ช่องเตือนเรืองแดงเป็นจังหวะ'),
];

/// สถานะที่ต้องจำข้ามเฟรม (แยกต่อหน้า)
class _FxState {
  double lastT = -1, phase = 0, prevSpeed = 0, accel = 0;
}

final _fxs = <String, _FxState>{};

/// อัปเดตระยะพื้นสนาม + อัตราเร่ง (km/h ต่อวินาที, กรองแล้ว)
_FxState _fxTick(String page, Frame f) {
  final st = _fxs.putIfAbsent(page, _FxState.new);
  final dt = st.lastT < 0 || f.time < st.lastT ? 0.0 : math.min(0.2, f.time - st.lastT);
  st.lastT = f.time;
  if (dt > 0) {
    st.phase = (st.phase + f.speed / 3.6 * dt / 6) % 1000; // เส้นพื้นทุก ๆ 6 ม.
    final a = (f.speed - st.prevSpeed) / dt;
    st.accel += (a - st.accel) * math.min(1, dt * 3);
  }
  st.prevSpeed = f.speed;
  return st;
}

/// รอบที่ใช้วาดแถบ: ช่วงแรกหลังเปิดหน้า = กวาดไปสุดแล้วกลับ
double _sweepRpm(Frame f, int fx) {
  if (fx & kFxSweep == 0 || f.time > 1.6) return f.rpm;
  final x = f.time / 0.8;
  final e = x <= 1 ? x * x * (3 - 2 * x) : 1 - math.pow(x - 1, 2) * (3 - 2 * (x - 1));
  return math.max(f.rpm, f.maxRpm * clampD(e.toDouble(), 0, 1));
}

/// ตัวเลขเรืองแสง: ขอบฟุ้ง 2 ชั้น (ไม่ใช้เบลอ = เบาเครื่อง) แล้วค่อยตัวจริง
void _glowText(Canvas c, String s, Offset at, double size, Color col, Color glow, {bool italic = false, bool on = true}) {
  if (on) {
    for (final (w, a) in [(size * 0.16, 0.10), (size * 0.08, 0.22)]) {
      drawText(c, s, at, size: size, weight: FontWeight.w400, italic: italic, family: _digit, color: const Color(0x00000000),
          anchor: Alignment.center, outline: glow.withValues(alpha: a), outlineWidth: w);
    }
  }
  drawText(c, s, at, size: size, weight: FontWeight.w400, italic: italic, family: _digit, color: col, anchor: Alignment.center,
      shadow: on ? null : const Color(0xAAFF7A00), shadowOffset: const Offset(0, 5));
}

/// ประกายดาว 4 แฉก
void _spark(Canvas c, Offset o, double t, Color col) {
  final k = 0.75 + 0.25 * math.sin(t * 9);
  c.drawCircle(o, 30 * k, Paint()..shader = ui.Gradient.radial(o, 30 * k, [col.withValues(alpha: 0.55), col.withValues(alpha: 0)]));
  final p = _fill(const Color(0xFFFFF6EA));
  for (final (dx, dy, l) in [(1.0, 0.0, 26.0), (0.0, 1.0, 26.0), (0.7, 0.7, 10.0), (0.7, -0.7, 10.0)]) {
    final d = Offset(dx, dy), n = Offset(-dy, dx);
    final path = Path()
      ..moveTo((o + d * l * k).dx, (o + d * l * k).dy)
      ..lineTo((o + n * 2).dx, (o + n * 2).dy)
      ..lineTo((o - d * l * k).dx, (o - d * l * k).dy)
      ..lineTo((o - n * 2).dx, (o - n * 2).dy)
      ..close();
    c.drawPath(path, p);
  }
}

/// สีพื้นตามรอบ (ดำอมส้ม → แดง)
void _tint(Canvas c, double fr, Offset ctr) {
  final col = Color.lerp(_or, _rd, clampD((fr - 0.5) * 2, 0, 1))!;
  final a = 0.05 + 0.30 * fr * fr;
  c.drawRect(const Rect.fromLTWH(0, 0, kVW, kVH),
      Paint()..shader = ui.Gradient.radial(ctr, 560, [col.withValues(alpha: a), col.withValues(alpha: a * 0.25)]));
}

/// พื้นสนามแบบมุมมอง เส้นขวางเลื่อนเข้าหาตามระยะที่วิ่ง
void _floorGrid(Canvas c, Rect r, Offset vp, double phase, {double alpha = 0.19}) {
  c.save();
  c.clipRect(r);
  final ln = _stroke(_or.withValues(alpha: alpha), 1);
  for (var i = -12; i <= 12; i++) {
    final x = r.center.dx + i * r.width / 11;
    final t = (r.top - vp.dy) / (r.bottom - vp.dy);
    c.drawLine(Offset(vp.dx + (x - vp.dx) * t, r.top), Offset(x, r.bottom), ln);
  }
  const n = 7;
  final fr = phase - phase.floor();
  for (var k = 0; k < n; k++) {
    final z = (k + fr) / n;
    final y = r.top + r.height * math.pow(z, 1.8);
    c.drawLine(Offset(r.left, y), Offset(r.right, y), _stroke(_or.withValues(alpha: alpha * (0.4 + z)), 1));
  }
  c.restore();
}

/// เส้นความเร็วพุ่งออกจากกลาง (แรงตามอัตราเร่ง)
void _streaks(Canvas c, Offset ctr, double accel, double t) {
  final k = clampD((accel - 3) / 12, 0, 1);
  if (k <= 0) return;
  for (var i = 0; i < 22; i++) {
    final a = i * math.pi * 2 / 22 + (i.isOdd ? 0.09 : -0.05);
    final u = (t * 1.6 + i * 0.377) % 1;
    final r0 = 150 + u * 420;
    final p = Paint()
      ..strokeWidth = 2 + 2 * u
      ..strokeCap = StrokeCap.round
      ..color = Color.lerp(_am, Colors.white, u)!.withValues(alpha: k * 0.55 * (1 - u * 0.6));
    c.drawLine(_pol(ctr, a, r0), _pol(ctr, a, r0 + 40 + 60 * u), p);
  }
}

/// ขอบจอเรืองแดง (ถึง redline)
void _edgeGlow(Canvas c, bool on) {
  if (!on) return;
  const w = 34.0;
  for (final (r, b, e) in const [
    (Rect.fromLTWH(0, 0, kVW, w), Alignment.topCenter, Alignment.bottomCenter),
    (Rect.fromLTWH(0, kVH - w, kVW, w), Alignment.bottomCenter, Alignment.topCenter),
    (Rect.fromLTWH(0, 0, w, kVH), Alignment.centerLeft, Alignment.centerRight),
    (Rect.fromLTWH(kVW - w, 0, w, kVH), Alignment.centerRight, Alignment.centerLeft),
  ]) {
    c.drawRect(r, Paint()..shader = LinearGradient(begin: b, end: e, colors: const [Color(0xCCFF2A3A), Color(0x00FF2A3A)]).createShader(r));
  }
}

// ---------------------------------------------------------------------------
// พื้นหลัง: ดำ + ลายรังผึ้งจาง ๆ + ขอบมุม (วาดครั้งเดียว)
// ---------------------------------------------------------------------------
ui.Picture? _bgPic;

ui.Picture _bg() {
  final p = _bgPic;
  if (p != null) return p;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(const Rect.fromLTWH(0, 0, kVW, kVH), _fill(const Color(0xFF070605)));
  // แสงส้มจาง ๆ กลางจอ
  c.drawRect(
      const Rect.fromLTWH(0, 0, kVW, kVH),
      Paint()
        ..shader = ui.Gradient.radial(const Offset(kVW / 2, kVH * 0.45), 420,
            [const Color(0x1AFF7A00), const Color(0x00FF7A00)]));
  // รังผึ้ง
  const r = 26.0;
  final w = math.sqrt(3) * r;
  final hex = _stroke(const Color(0x10FF7A00), 1);
  for (var row = -1; row * r * 1.5 < kVH + r; row++) {
    for (var col = -1; col * w < kVW + w; col++) {
      final cx = col * w + (row.isOdd ? w / 2 : 0), cy = row * r * 1.5;
      final path = Path();
      for (var k = 0; k < 6; k++) {
        final a = math.pi / 3 * k - math.pi / 2;
        final o = Offset(cx + r * math.cos(a), cy + r * math.sin(a));
        k == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      c.drawPath(path..close(), hex);
    }
  }
  // ขอบมุมจอ
  final cp = _stroke(const Color(0x66FF7A00), 2);
  for (final (x, y, sx, sy) in const [(4.0, 4.0, 1.0, 1.0), (kVW - 4, 4.0, -1.0, 1.0), (4.0, kVH - 4, 1.0, -1.0), (kVW - 4, kVH - 4, -1.0, -1.0)]) {
    c.drawLine(Offset(x, y), Offset(x + 22 * sx, y), cp);
    c.drawLine(Offset(x, y), Offset(x, y + 22 * sy), cp);
  }
  return _bgPic = rec.endRecording();
}

// ---------------------------------------------------------------------------
// ช่องค่า: ตัดมุมซ้ายบน · ขีดเฉียงส้ม · มุมวงเล็บ · ค่าใหญ่ชิดขวา · แถบช่องเล็กด้านล่าง
// ---------------------------------------------------------------------------
void _tile(Canvas c, Rect r, SlotV v,
    {bool warn = false, bool blink = false, double big = 58, Color? valColor, bool depth = false, double pulse = -1}) {
  const cut = 16.0;
  final shape = Path()
    ..moveTo(r.left + cut, r.top)
    ..lineTo(r.right, r.top)
    ..lineTo(r.right, r.bottom)
    ..lineTo(r.left, r.bottom)
    ..lineTo(r.left, r.top + cut)
    ..close();
  if (depth) c.drawPath(shape.shift(const Offset(0, 7)), _fill(const Color(0xB0000000)));
  // ช่องเตือน: ขอบเรืองแดงเป็นจังหวะ
  if (warn && pulse >= 0) {
    c.drawPath(shape, _stroke(_rd.withValues(alpha: 0.18 + 0.22 * pulse), 8 + 10 * pulse));
    c.drawPath(shape, _fill(_rd.withValues(alpha: 0.06 + 0.10 * pulse)));
  }
  c.drawPath(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [const Color(0xFF17120E), const Color(0xFF0A0807)]));
  final hot = warn && blink;
  c.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..shader = ui.Gradient.linear(r.topLeft, r.bottomRight,
            hot ? [_rd, _rd] : [_or, const Color(0xFF5A3210), const Color(0xFF8A4A12)], hot ? null : [0, 0.55, 1]));
  if (depth) c.drawLine(Offset(r.left + cut + 2, r.top + 2), Offset(r.right - 2, r.top + 2), _stroke(const Color(0x40FFE0C0), 1.5));
  // ขีดเฉียงมุมตัด
  c.drawLine(Offset(r.left + 6, r.top + cut + 2), Offset(r.left + cut + 2, r.top + 6), _stroke(warn ? _rd : _or, 3));
  // วงเล็บมุมขวาบน / ซ้ายล่าง
  final bp = _stroke(warn ? _rd : const Color(0xFFFF9A40), 2);
  c.drawLine(Offset(r.right - 8, r.top + 8), Offset(r.right - 22, r.top + 8), bp);
  c.drawLine(Offset(r.right - 8, r.top + 8), Offset(r.right - 8, r.top + 22), bp);
  c.drawLine(Offset(r.left + 8, r.bottom - 8), Offset(r.left + 22, r.bottom - 8), bp);
  c.drawLine(Offset(r.left + 8, r.bottom - 8), Offset(r.left + 8, r.bottom - 22), bp);
  final sc = r.height / 136;
  drawText(c, v.label, Offset(r.left + 34, r.top + 10 * sc), size: 26 * sc, weight: FontWeight.w700, color: _lab, family: _font, letterSpacing: 1);
  if (v.unit.isNotEmpty) {
    drawText(c, v.unit, Offset(r.right - 28, r.top + 12 * sc), size: 21 * sc, weight: FontWeight.w600, color: _dim, family: _font, anchor: Alignment.topRight);
  }
  final vc = warn ? (blink ? _rd : _txt) : (valColor ?? _txt);
  drawText(c, v.value, Offset(r.right - 24, r.top + r.height * 0.56), size: big * sc, weight: FontWeight.w400, color: vc, family: _digit,
      anchor: Alignment.centerRight, shadow: const Color(0x55FF7A00), shadowOffset: const Offset(0, 3));
  // แถบช่องเล็ก
  const n = 12;
  final bw = r.width * 0.42, x0 = r.left + 26, y = r.bottom - 22 * sc, sh = 7 * sc;
  final seg = bw / n;
  final lit = v.frac == null ? 0 : (v.frac! * n).round();
  for (var k = 0; k < n; k++) {
    final x = x0 + k * seg;
    final p = Path()
      ..moveTo(x + 3, y)
      ..lineTo(x + seg - 1, y)
      ..lineTo(x + seg - 4, y + sh)
      ..lineTo(x, y + sh)
      ..close();
    c.drawPath(p, _fill(k < lit ? (warn ? _rd : _ramp(k / n)) : _off));
  }
}

/// ค่าในช่องตามค่าเดิมของหน้า (ช่องที่ผู้ใช้เลือกเองจะถูกแทนใน DashSlots.v)
SlotV _slot(Frame f, int i, Rect r, String label, String unit, double? v, int dec, double lo, double hi) =>
    DashSlots.v(f, i, r, label, unit, fmt(v, dec),
        frac: v == null ? null : clampD((v - lo) / (hi - lo), 0, 1),
        lo: lo.toStringAsFixed(0),
        hi: hi.toStringAsFixed(0));

/// ค่าสูงสุดตั้งแต่กดล้าง PEAK (รอบ / ความเร็ว)
(double?, double?) _peaks() {
  final h = DashSlots.hub;
  if (h == null) return (null, null);
  double? top(String n) {
    for (final e in h.peaks.hl.entries) {
      if (e.key < kGMetrics.length && kGMetrics[e.key].name == n) return e.value.$2;
    }
    return null;
  }

  return (top('RPM'), top('SPEED'));
}

// ===========================================================================
// osweep: แถบรอบโค้ง + 6 ช่อง
// ===========================================================================
class OrangeSweepPainter extends CustomPainter {
  OrangeSweepPainter(this.f);
  final Frame f;

  static const _ctr = Offset(500, 204);
  static const _rOut = 182.0, _rIn = 150.0;
  static const _a0 = math.pi * 0.75, _sw = math.pi * 1.5;
  static const _n = 40;

  static const _tw = 262.0, _th = 136.0, _gap = 12.0, _top = 14.0;
  static Rect _tl(int k) => Rect.fromLTWH(16, _top + k * (_th + _gap), _tw, _th);
  static Rect _tr(int k) => Rect.fromLTWH(kVW - 16 - _tw, _top + k * (_th + _gap), _tw, _th);

  @override
  void paint(Canvas canvas, Size size) {
    DashSlots.begin('osweep', size);
    drawStage(canvas, size, _draw);
  }

  void _draw(Canvas c) {
    c.drawPicture(_bg());
    final fx = f.s.fxFlags;
    final st = _fxTick('osweep', f);
    final blink = _blink(f);
    final pulse = fx & kFxPulse != 0 ? 0.5 + 0.5 * math.sin(f.time * 6) : -1.0;
    final maxR = f.maxRpm.toDouble();
    final fr = clampD(_sweepRpm(f, fx) / maxR, 0, 1);
    final red = clampD(f.redline / maxR, 0, 1);
    final glow = fx & kFxGlow != 0;

    if (fx & kFxTint != 0) _tint(c, clampD(f.rpm / maxR, 0, 1), _ctr);
    if (fx & kFxFloor != 0) _floorGrid(c, const Rect.fromLTRB(290, 318, 710, 460), const Offset(500, 240), st.phase, alpha: 0.16);
    if (fx & kFxStreak != 0) _streaks(c, _ctr, st.accel, f.time);

    // ---- ช่องซ้าย / ขวา
    final tiles = <(Rect, SlotV, bool)>[
      (_tl(0), _slot(f, 0, _tl(0), 'TEMP', '°C', f.ect, 0, 50, 130), f.ectHot),
      (_tl(1), _slot(f, 1, _tl(1), 'BATT', 'V', f.volt, 1, 10, 16), (f.volt ?? 13) < 11.8),
      (_tl(2), _slot(f, 2, _tl(2), 'IAT', '°C', f.iat, 0, 0, 80), false),
      (_tr(0), _slot(f, 3, _tr(0), 'AFR', '', f.afr, 1, 10, 20), false),
      (_tr(1), _slot(f, 4, _tr(1), 'TPS', '%', f.tps, 0, 0, 100), false),
      (_tr(2), _slot(f, 5, _tr(2), 'IGN', 'deg', f.timing, 1, -10, 50), false),
    ];
    for (final (r, v, w) in tiles) {
      _tile(c, r, v, warn: !v.over && w, blink: blink, valColor: !v.over && v.label == 'AFR' ? _am : null, depth: fx & kFxDepth != 0, pulse: pulse);
    }

    // ---- แสงหลังตัวเลข
    c.drawCircle(_ctr, 150, Paint()..shader = ui.Gradient.radial(_ctr, 150, [const Color(0x33FF7A00), const Color(0x00FF7A00)]));

    // ---- แถบรอบเป็นช่อง ๆ
    final lit = (fr * _n).ceil();
    final segA = _sw / _n;
    final band = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _rOut - _rIn;
    final arcR = Rect.fromCircle(center: _ctr, radius: (_rOut + _rIn) / 2);
    // แสงฟุ้งใต้ช่องที่ติด
    if (glow && lit > 0) {
      final gc = f.atRedline ? _rd : (fr >= red ? _rd : _or);
      final sw = _sw * math.min(lit, _n) / _n;
      c.drawArc(arcR, _a0, sw, false, _stroke(gc.withValues(alpha: 0.10), _rOut - _rIn + 26));
      c.drawArc(arcR, _a0, sw, false, _stroke(gc.withValues(alpha: 0.16), _rOut - _rIn + 12));
    }
    for (var k = 0; k < _n; k++) {
      final t = (k + 0.5) / _n;
      final inRed = t >= red;
      final on = k < lit;
      Color col;
      if (on) {
        col = inRed || f.atRedline ? (blink || !f.atRedline ? _rd : const Color(0xFF7A1010)) : _ramp(t / math.max(0.01, red));
      } else {
        col = inRed ? _offRed : _off;
      }
      band.color = col;
      c.drawArc(arcR, _a0 + k * segA + segA * 0.14, segA * 0.72, false, band);
    }
    // เส้นขอบนอก + ขีดทุก 1000 รอบ
    c.drawArc(Rect.fromCircle(center: _ctr, radius: _rOut + 6), _a0, _sw, false, _stroke(const Color(0x55FF7A00), 1.5));
    final kk = (maxR / 1000).floor();
    for (var i = 0; i <= kk; i++) {
      final a = _a0 + _sw * (i * 1000 / maxR);
      final rd = i * 1000 >= f.redline;
      c.drawLine(_pol(_ctr, a, _rOut + 8), _pol(_ctr, a, _rOut + 18), _stroke(rd ? _rd : const Color(0xFFFF9A40), i.isEven ? 3 : 1.5));
      if (i > 0 && i.isEven) {
        drawText(c, '$i', _pol(_ctr, a, _rIn - 22), size: 24, weight: FontWeight.w600, color: rd ? _rd : _dim, family: _font, anchor: Alignment.center);
      }
    }
    // เส้นบางด้านใน (ตามรอบ)
    final innerR = Rect.fromCircle(center: _ctr, radius: _rIn - 6);
    c.drawArc(innerR, _a0, _sw, false, _stroke(const Color(0xFF1E1712), 3));
    if (fr > 0) c.drawArc(innerR, _a0, _sw * fr, false, _stroke(f.atRedline ? _rd : const Color(0xFFFF5A1F), 3));
    if (fx & kFxSpark != 0 && fr > 0.02) _spark(c, _pol(_ctr, _a0 + _sw * fr, (_rOut + _rIn) / 2), f.time, fr >= red ? _rd : _am);

    // ---- ความเร็ว + รอบ
    _glowText(c, fmt(f.speed), _ctr + const Offset(0, -12), 124, const Color(0xFFFFF1E4), _or, italic: true, on: glow);
    drawText(c, 'km/h', _ctr + const Offset(0, 62), size: 26, weight: FontWeight.w700, color: _or, family: _font, anchor: Alignment.center, letterSpacing: 1);
    drawText(c, 'RPM', _ctr + const Offset(-62, 116), size: 22, weight: FontWeight.w700, color: _dim, family: _font, anchor: Alignment.centerRight);
    drawText(c, fmt(f.rpm), _ctr + const Offset(-50, 114), size: 52, weight: FontWeight.w400, family: _digit,
        color: f.atRedline && blink ? _rd : _txt, anchor: Alignment.centerLeft);
    if (f.gear.isNotEmpty && f.gear != '-') {
      drawText(c, f.gear, _ctr + const Offset(0, -94), size: 28, weight: FontWeight.w400, family: _digit, color: _or, anchor: Alignment.center);
    }

    // ---- PEAK / TOP
    final (pk, top) = _peaks();
    const pr = Rect.fromLTWH(332, 396, 336, 50);
    final pp = Path()
      ..moveTo(pr.left + 14, pr.top)
      ..lineTo(pr.right, pr.top)
      ..lineTo(pr.right - 14, pr.bottom)
      ..lineTo(pr.left, pr.bottom)
      ..close();
    c.drawPath(pp, _fill(const Color(0xFF120E0B)));
    c.drawPath(pp, _stroke(const Color(0xFF8A4A12), 1.6));
    drawText(c, 'PEAK', Offset(pr.left + 30, pr.center.dy), size: 22, weight: FontWeight.w700, color: _dim, family: _font, anchor: Alignment.centerLeft);
    drawText(c, fmt(pk), Offset(pr.left + 88, pr.center.dy), size: 28, weight: FontWeight.w400, color: _am, family: _digit, anchor: Alignment.centerLeft);
    drawText(c, 'TOP', Offset(pr.left + 196, pr.center.dy), size: 22, weight: FontWeight.w700, color: _dim, family: _font, anchor: Alignment.centerLeft);
    drawText(c, fmt(top), Offset(pr.left + 244, pr.center.dy), size: 28, weight: FontWeight.w400, color: _am, family: _digit, anchor: Alignment.centerLeft);
    _edgeGlow(c, fx & kFxEdge != 0 && f.atRedline && blink);
  }

  @override
  bool shouldRepaint(covariant OrangeSweepPainter o) => true;
}

// ===========================================================================
// ohud: ความเร็วใหญ่ + แถบรอบด้านบน + สเกลเลื่อนซ้ายขวา + 4 ช่องล่าง
// ===========================================================================
ui.Picture? _floorPic;

ui.Picture _floor() {
  final p = _floorPic;
  if (p != null) return p;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  const top = 262.0, bot = 342.0, vp = Offset(500, 160);
  c.save();
  c.clipRect(const Rect.fromLTRB(170, top, 830, bot));
  final ln = _stroke(const Color(0x30FF7A00), 1);
  for (var i = -12; i <= 12; i++) {
    final x = 500 + i * 60.0;
    // เส้นจากจุดลับตาลงมาถึงขอบล่าง
    final t = (top - vp.dy) / (bot - vp.dy);
    c.drawLine(Offset(vp.dx + (x - vp.dx) * t, top), Offset(x, bot), ln);
  }
  for (var k = 0; k < 7; k++) {
    final y = top + (bot - top) * math.pow(k / 6, 1.8);
    c.drawLine(Offset(170, y), Offset(830, y), ln);
  }
  c.restore();
  return _floorPic = rec.endRecording();
}

class OrangeHudPainter extends CustomPainter {
  OrangeHudPainter(this.f);
  final Frame f;

  static const _tw = (kVW - 48 - 3 * 14) / 4, _ty = 352.0, _th = 96.0;
  static Rect _tile4(int k) => Rect.fromLTWH(24 + k * (_tw + 14), _ty, _tw, _th);

  @override
  void paint(Canvas canvas, Size size) {
    DashSlots.begin('ohud', size);
    drawStage(canvas, size, _draw);
  }

  void _draw(Canvas c) {
    c.drawPicture(_bg());
    final fx = f.s.fxFlags;
    final st = _fxTick('ohud', f);
    final blink = _blink(f);
    final pulse = fx & kFxPulse != 0 ? 0.5 + 0.5 * math.sin(f.time * 6) : -1.0;
    final maxR = f.maxRpm.toDouble();
    final fr = clampD(_sweepRpm(f, fx) / maxR, 0, 1);
    final red = clampD(f.redline / maxR, 0, 1);
    final glow = fx & kFxGlow != 0;
    if (fx & kFxTint != 0) _tint(c, clampD(f.rpm / maxR, 0, 1), const Offset(500, 205));
    if (fx & kFxFloor != 0) {
      _floorGrid(c, const Rect.fromLTRB(170, 262, 830, 342), const Offset(500, 160), st.phase);
    } else {
      c.drawPicture(_floor());
    }
    c.drawLine(const Offset(170, 262), const Offset(830, 262), _stroke(const Color(0x66FF2A3A), 1.5));
    if (fx & kFxStreak != 0) _streaks(c, const Offset(500, 205), st.accel, f.time);

    // ---- แถบรอบด้านบน (ช่องเอียง)
    const n = 48, x0 = 40.0, x1 = 960.0, y0 = 16.0, bh = 26.0;
    final seg = (x1 - x0) / n;
    final lit = (fr * n).ceil();
    if (glow && lit > 0) {
      final gc = f.atRedline || fr >= red ? _rd : _or;
      final gw = math.min(lit, n) * seg;
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x0 - 6, y0 - 6, gw + 8, bh + 12), const Radius.circular(8)), _fill(gc.withValues(alpha: 0.12)));
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x0 - 2, y0 - 2, gw, bh + 4), const Radius.circular(4)), _fill(gc.withValues(alpha: 0.16)));
    }
    for (var k = 0; k < n; k++) {
      final t = (k + 0.5) / n;
      final inRed = t >= red;
      final x = x0 + k * seg;
      final p = Path()
        ..moveTo(x + 8, y0)
        ..lineTo(x + seg - 2, y0)
        ..lineTo(x + seg - 10, y0 + bh)
        ..lineTo(x, y0 + bh)
        ..close();
      final on = k < lit;
      c.drawPath(
          p,
          _fill(on
              ? (inRed || f.atRedline ? (blink || !f.atRedline ? _rd : const Color(0xFF7A1010)) : _ramp(t / math.max(0.01, red)))
              : (inRed ? _offRed : _off)));
    }
    c.drawLine(Offset(x0 + (x1 - x0) * red, y0 + bh + 6), Offset(x1, y0 + bh + 6), _stroke(_rd, 3));
    if (fx & kFxSpark != 0 && fr > 0.02) _spark(c, Offset(x0 + (x1 - x0) * fr - 4, y0 + bh / 2), f.time, fr >= red ? _rd : _am);
    drawText(c, fmt(f.rpm), const Offset(44, 58), size: 32, weight: FontWeight.w400, family: _digit, color: f.atRedline && blink ? _rd : _txt);
    drawText(c, 'RPM', const Offset(44 + 96, 66), size: 22, weight: FontWeight.w700, family: _font, color: _dim);
    if (f.gear.isNotEmpty && f.gear != '-') {
      drawText(c, 'GEAR', const Offset(956, 66), size: 22, weight: FontWeight.w700, family: _font, color: _dim, anchor: Alignment.topRight);
      drawText(c, f.gear, const Offset(956 - 62, 58), size: 32, weight: FontWeight.w400, family: _digit, color: _or, anchor: Alignment.topRight);
    }

    // ---- กรอบมุมรอบความเร็ว + แสง
    const box = Rect.fromLTRB(300, 92, 700, 318);
    c.drawCircle(box.center, 170, Paint()..shader = ui.Gradient.radial(box.center, 170, [const Color(0x30FF7A00), const Color(0x00FF7A00)]));
    final bp = _stroke(const Color(0xAAFF7A00), 2);
    for (final (x, y, sx, sy) in [(box.left, box.top, 1.0, 1.0), (box.right, box.top, -1.0, 1.0), (box.left, box.bottom, 1.0, -1.0), (box.right, box.bottom, -1.0, -1.0)]) {
      c.drawLine(Offset(x, y), Offset(x + 26 * sx, y), bp);
      c.drawLine(Offset(x, y), Offset(x, y + 26 * sy), bp);
    }
    _glowText(c, fmt(f.speed), box.center + const Offset(0, -6), 196, const Color(0xFFFFF1E4), _or, italic: true, on: glow);
    final kb = Rect.fromCenter(center: Offset(box.center.dx, box.bottom + 2), width: 120, height: 28);
    c.drawRect(kb, _fill(const Color(0xFF0A0807)));
    drawText(c, 'KM/H', kb.center, size: 24, weight: FontWeight.w700, family: _font, color: _or, anchor: Alignment.center, letterSpacing: 3);

    // ---- สเกลเลื่อนซ้าย: ความเร็ว
    _tape(c, left: true, value: f.speed, step: 5, label: 10, pxPer: 6.0, text: fmt(f.speed), col: _or);
    // ---- สเกลเลื่อนขวา: รอบ x1000
    _tape(c, left: false, value: f.rpm / 1000, step: 0.5, label: 1, pxPer: 60.0, text: (f.rpm / 1000).toStringAsFixed(1),
        col: f.atRedline ? _rd : const Color(0xFFE0452A), redFrom: f.redline / 1000);

    // ---- 4 ช่องล่าง
    final tiles = <(Rect, SlotV, bool)>[
      (_tile4(0), _slot(f, 0, _tile4(0), 'TEMP', '°C', f.ect, 0, 50, 130), f.ectHot),
      (_tile4(1), _slot(f, 1, _tile4(1), 'AFR', '', f.afr, 1, 10, 20), false),
      (_tile4(2), _slot(f, 2, _tile4(2), 'TPS', '%', f.tps, 0, 0, 100), false),
      (_tile4(3), _slot(f, 3, _tile4(3), 'BATT', 'V', f.volt, 1, 10, 16), (f.volt ?? 13) < 11.8),
    ];
    for (final (r, v, w) in tiles) {
      _tile(c, r, v, warn: !v.over && w, blink: blink, big: 64, valColor: !v.over && v.label == 'AFR' ? _am : null, depth: fx & kFxDepth != 0, pulse: pulse);
    }
    _edgeGlow(c, fx & kFxEdge != 0 && f.atRedline && blink);
  }

  /// สเกลแนวตั้งที่เลื่อนตามค่า + ป้ายชี้ค่า
  void _tape(Canvas c,
      {required bool left, required double value, required double step, required double label, required double pxPer,
      required String text, required Color col, double? redFrom}) {
    const yTop = 96.0, yBot = 318.0, yc = (yTop + yBot) / 2;
    final ax = left ? 150.0 : 850.0;
    final dir = left ? -1.0 : 1.0;
    c.drawLine(Offset(ax, yTop), Offset(ax, yBot), _stroke(const Color(0x66FF7A00), 2));
    c.save();
    c.clipRect(Rect.fromLTRB(left ? 60 : ax - 2, yTop, left ? ax + 2 : 940, yBot));
    final span = (yc - yTop) / pxPer;
    final first = ((value - span) / step).floor() * step;
    for (var v = first; v <= value + span + step; v += step) {
      if (v < 0) continue;
      final y = yc - (v - value) * pxPer;
      final major = ((v / label) - (v / label).round()).abs() < 1e-6;
      final rc = redFrom != null && v >= redFrom - 1e-6;
      c.drawLine(Offset(ax, y), Offset(ax + dir * (major ? 18 : 9), y), _stroke(rc ? _rd : const Color(0xFFFF9A40), major ? 2.2 : 1.2));
      if (major) {
        drawText(c, label >= 1 && v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1), Offset(ax + dir * 26, y),
            size: 24, weight: FontWeight.w600, family: _font, color: rc ? _rd : _dim, anchor: left ? Alignment.centerRight : Alignment.centerLeft);
      }
    }
    c.restore();
    // ป้ายชี้ค่า (ลูกศรชี้เข้าหาแกน)
    const h = 36.0, w = 92.0;
    final tip = Offset(ax + dir * 4, yc);
    final back = ax + dir * (w + 4);
    final p = Path()
      ..moveTo(tip.dx, yc)
      ..lineTo(tip.dx + dir * 14, yc - h / 2)
      ..lineTo(back, yc - h / 2)
      ..lineTo(back, yc + h / 2)
      ..lineTo(tip.dx + dir * 14, yc + h / 2)
      ..close();
    c.drawPath(p, _fill(col));
    drawText(c, text, Offset((tip.dx + dir * 14 + back) / 2, yc), size: 26, weight: FontWeight.w400, family: _digit, color: const Color(0xFF140A02), anchor: Alignment.center);
  }

  @override
  bool shouldRepaint(covariant OrangeHudPainter o) => true;
}
