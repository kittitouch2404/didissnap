// anime_pages.dart — หน้าเกจแนวอนิเมะ 2 แบบ (ใส่รูปตัวละคร / ฉากหลังเองได้ทั้งหมด · ไม่มีรูปแถมในแอป)
//  avn    = ตัวละครกลางจอ สีหน้าเปลี่ยนตามรถ (5 รูป) + กล่องข้อความแบบนิยายภาพตอนมีเรื่องเตือน
//  amanga = หน้ามังงะแบ่งช่อง ลายสกรีน เส้นสปีด (กลางวันขาว / กลางคืนดำ)
//  กดค้างที่ช่องค่า = เลือกค่า · กดค้างที่ตัวละคร / ฉาก = หน้าใส่รูปและลูกเล่น
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;
import 'package:path_provider/path_provider.dart';

import '../data/assistant.dart';
import '../data/hub.dart';
import '../data/native.dart';
import '../i18n.dart';
import '../settings.dart';
import 'assistant_ui.dart' show AssistantBubble;
import 'avatar3d.dart';
import 'cached_gif.dart';
import 'dash_slots.dart';
import 'gfx.dart';
import 'lap_dash.dart' show pickDashValue;
import 'live.dart';
import 'paint_utils.dart';
import 'ui_theme.dart';

const _rd = Color(0xFFFF2A3A);
const _txt = Color(0xFFF7F1EA);
const _lab = Color(0xFFC9C0B6);
const _digit = 'RussoOne';
const _font = 'Rajdhani';
const _thai = 'Kanit';

/// ช่องพิเศษใน DashSlots: กดค้าง = เปิดหน้าใส่รูป (ไม่ใช่เลือกค่า)
const kAnimePicSlot = 100;

// ลูกเล่น (บิตใน AppSettings.anFx)
const kAnLines = 1, kAnScroll = 2, kAnShake = 4, kAnTime = 8, kAnBreath = 16;
const kAnAll = 31;
const kAnList = [
  (kAnLines, 'เส้นสปีดตอนเร่ง'),
  (kAnScroll, 'ฉากเลื่อนตามความเร็ว'),
  (kAnShake, 'จอสั่นตอนถึงรอบ'),
  (kAnTime, 'กลางวัน / เย็น / กลางคืน'),
  (kAnBreath, 'ตัวละครหายใจ'),
];

/// ช่องรูปของแต่ละหน้า (คีย์, ชื่อ)
const kAnPics = {
  'a3d': [
    ('vn_run', 'ตัวจิ๋ววิ่ง (แถบรอบ)'),
    ('vn_bg', 'ฉากหลัง (กลางวัน)'),
    ('vn_bgE', 'ฉากหลัง (เย็น)'),
    ('vn_bgN', 'ฉากหลัง (กลางคืน)'),
  ],
  'avn': [
    ('vn_ok', 'ขับปกติ (รูปหลัก)'),
    ('vn_idle', 'จอดนิ่ง'),
    ('vn_go', 'กำลังเร่ง'),
    ('vn_red', 'ถึง redline'),
    ('vn_hot', 'น้ำร้อน / เกียร์ร้อน'),
    ('vn_run', 'ตัวจิ๋ววิ่ง (แถบรอบ)'),
    ('vn_bg', 'ฉากหลัง (กลางวัน)'),
    ('vn_bgE', 'ฉากหลัง (เย็น)'),
    ('vn_bgN', 'ฉากหลัง (กลางคืน)'),
  ],
  'amanga': [
    ('mg_ok', 'ตัวละคร'),
    ('mg_bg', 'ฉากหลังช่องตัวละคร'),
  ],
};

/// แถบรอบหน้าตัวละคร (ค่าใน AppSettings.anBar, ชื่อ)
const kAnBars = [
  (4, 'วงโค้งหลังตัวละคร'),
  (2, 'หลอดพลังแบบเกม'),
  (1, 'ไฟไล่เข้ากลาง'),
  (3, 'ตัวจิ๋ววิ่ง'),
  (0, 'ช่องสี่เหลี่ยม'),
];

/// สีที่ปรับได้ (คีย์, ชื่อ) · 4 ตัวแรกใช้ทั้ง 2 หน้า
const kAnColKeys = [
  ('main', 'สีหลัก (กรอบ / หน่วย)'),
  ('bar0', 'แถบ: สีต้น'),
  ('bar', 'แถบ: สีปลาย'),
  ('red', 'โซนแดง / เตือน'),
  ('num', 'ตัวเลข'),
  ('box', 'พื้นช่องค่า'),
];

/// ช่องค่าที่เปลี่ยนได้ (หมายเลขใน DashSlots, ชื่อ, ค่าเดิม)
const kAnSlots = {
  'a3d': [
    (7, 'แถบ', 'RPM'),
    (4, 'ช่องใหญ่ซ้าย', 'ความเร็ว'),
    (5, 'ช่องใหญ่ขวา · บน', 'RPM'),
    (6, 'ช่องใหญ่ขวา · ล่าง', 'GEAR'),
    (0, 'ช่องเล็กซ้าย · บน', 'TEMP'),
    (1, 'ช่องเล็กซ้าย · ล่าง', 'BATT'),
    (2, 'ช่องเล็กขวา · บน', 'IAT'),
    (3, 'ช่องเล็กขวา · ล่าง', 'TPS'),
  ],
  'avn': [
    (7, 'แถบ', 'RPM'),
    (4, 'ช่องใหญ่ซ้าย', 'ความเร็ว'),
    (5, 'ช่องใหญ่ขวา · บน', 'RPM'),
    (6, 'ช่องใหญ่ขวา · ล่าง', 'GEAR'),
    (0, 'ช่องเล็กซ้าย · บน', 'TEMP'),
    (1, 'ช่องเล็กซ้าย · ล่าง', 'BATT'),
    (2, 'ช่องเล็กขวา · บน', 'IAT'),
    (3, 'ช่องเล็กขวา · ล่าง', 'TPS'),
  ],
  'amanga': [
    (4, 'แถบ', 'RPM'),
    (3, 'เลขใหญ่', 'ความเร็ว'),
    (5, 'ช่องกลางล่าง', 'GEAR'),
    (0, 'ช่องขวา · 1', 'TEMP'),
    (1, 'ช่องขวา · 2', 'BATT'),
    (2, 'ช่องขวา · 3', 'AFR'),
  ],
};

const kAnColors = [
  0xFFFF7A00, 0xFFFFB020, 0xFFFFE34D, 0xFF7CE35A, 0xFF4FE3C1, 0xFF4FB8FF, 0xFF3D6BFF, 0xFFB78CFF,
  0xFFFF6FB5, 0xFFFF2A3A, 0xFFFFFFFF, 0xFFA0A0A0, 0xFF0A0807, 0xFF141A2E, 0xFF2A1022, 0xFF102018,
];

Paint _fill(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = w;

/// ช่วงเวลา: 0 กลางวัน · 1 เย็น · 2 กลางคืน
int anTimeOf(DateTime t) {
  final h = t.hour + t.minute / 60;
  if (h >= 6 && h < 16.5) return 0;
  if (h >= 16.5 && h < 18.75) return 1;
  return 2;
}

// ---------------------------------------------------------------------------
// รูปที่ผู้ใช้ใส่เอง (PNG / JPG / WEBP / GIF) — ถอดครั้งเดียว ใช้แคชเดียวกับ GIF ของแอป
// ---------------------------------------------------------------------------
class AnimePics {
  final _m = <String, GifFrames>{};
  final _used = <String>{};

  void begin() => _used.clear();

  ui.Image? get(String path, int maxW, double t) {
    if (path.isEmpty) return null;
    final k = '$path|$maxW';
    _used.add(k);
    var g = _m[k];
    if (g == null || g.disposed) {
      g = loadGifFrames(path, maxW);
      g.users++;
      _m[k] = g;
    }
    final n = g.frames.length;
    if (n == 0) return null;
    if (n == 1 || gfxLite.value) return g.frames.first;
    var tot = 0;
    for (var i = 0; i < n; i++) {
      tot += g.ms[i];
    }
    if (tot <= 0) return g.frames.first;
    var x = (t * 1000).round() % tot;
    for (var i = 0; i < n; i++) {
      x -= g.ms[i];
      if (x < 0) return g.frames[i];
    }
    return g.frames.last;
  }

  /// เลิกใช้รูปที่รอบวาดนี้ไม่ได้เรียก
  void end() => _m.removeWhere((k, g) {
        if (_used.contains(k)) return false;
        g.users--;
        return true;
      });

  void dispose() {
    for (final g in _m.values) {
      g.users--;
    }
    _m.clear();
  }
}

/// สถานะที่จำข้ามเฟรม
class AnimeState {
  final pics = AnimePics();
  double lastT = -1, dist = 0, prevSpeed = 0, accel = 0, stopS = 99;
  String mood = 'ok', prevMood = 'ok';
  double moodAt = -9;
  double box = 0; // กล่องข้อความ 0..1
  double bar = 0, dt = 0; // แถบ (ค่าอื่นที่ไม่ใช่รอบ) · เวลาต่อเฟรม

  // ข้อความจากผู้ช่วย
  AssistMsg? msg;
  DateTime msgAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime muteUntil = DateTime.fromMillisecondsSinceEpoch(0);

  void tick(Frame f) {
    final dt = lastT < 0 || f.time < lastT ? 0.0 : math.min(0.2, f.time - lastT);
    lastT = f.time;
    this.dt = dt;
    if (dt > 0) {
      dist = (dist + f.speed / 3.6 * dt) % 1e6;
      final a = (f.speed - prevSpeed) / dt;
      accel += (a - accel) * math.min(1, dt * 3);
      stopS = f.speed < 1 ? stopS + dt : 0;
    }
    prevSpeed = f.speed;
    final m = _moodOf(f);
    // อันตราย / redline เปลี่ยนทันที · นอกนั้นค้างอย่างน้อย 0.8 วิ กันกะพริบ
    if (m != mood && (m == 'hot' || m == 'red' || f.time - moodAt > 0.8 || f.time < moodAt)) {
      prevMood = mood;
      mood = m;
      moodAt = f.time;
    }
    final want = message(f) == null ? 0.0 : 1.0;
    box += (want - box) * math.min(1, dt * 9);
    if ((want - box).abs() < 0.004) box = want;
  }

  bool _cvtHot(Frame f) => f.cvtTemp != null && f.cvtTemp! >= f.s.asCvtHot;

  String _moodOf(Frame f) {
    if (f.ectHot || _cvtHot(f)) return 'hot';
    if (f.atRedline) return 'red';
    if (accel > (mood == 'go' ? 2.5 : 5)) return 'go';
    if (stopS > 2) return 'idle';
    return 'ok';
  }

  /// ข้อความที่ต้องโชว์ตอนนี้ (ข้อความ, ระดับ) · ปิดผู้ช่วยอยู่ก็ยังเตือนเรื่องร้อนให้
  (String, int)? message(Frame f) {
    final now = DateTime.now();
    final m = msg;
    if (m != null && now.difference(msgAt).inSeconds < (m.$2 >= 2 ? 12 : 8)) return (m.$1, m.$2);
    if (now.isBefore(muteUntil)) return null;
    if (f.ectHot) return ('น้ำร้อน ${f.ect!.round()} องศา หาที่จอดพักเครื่องก่อน', 2);
    if (_cvtHot(f)) return ('น้ำมันเกียร์ร้อน ${f.cvtTemp!.round()} องศา ขับเบา ๆ หรือจอดพัก', 2);
    return null;
  }

  /// แตะกล่อง = ปิด (เรื่องร้อนที่ยังไม่หาย เตือนใหม่ใน 60 วิ)
  void closeMsg() {
    msg = null;
    muteUntil = DateTime.now().add(const Duration(seconds: 60));
  }
}

// ---------------------------------------------------------------------------
// ตัวช่วยวาดร่วม
// ---------------------------------------------------------------------------
abstract class _AnimePainter extends CustomPainter {
  _AnimePainter(this.f, this.st, this.page, {this.timeOf, this.layer = 0});
  /// 0 = วาดทั้งหมด · 1 = เฉพาะหลังตัวละคร · 2 = เฉพาะหน้าตัวละคร (หน้า 3D มีโมเดลคั่นกลาง)
  final int layer;
  final Frame f;
  final AnimeState st;
  final String page;
  final int? timeOf; // บังคับช่วงเวลา (ทดสอบ)

  AppSettings get s => f.s;
  int get fx => gfxLite.value ? s.anFx & kAnTime : s.anFx;
  /// สีที่ตั้งเอง (0 = อัตโนมัติ)
  Color _col(String k, Color d) {
    final v = s.anCol(page, k);
    return v == 0 ? d : Color(v);
  }

  Color get acc => _col('main', const Color(0xFFFF7A00));
  Color get cRed => _col('red', _rd);
  Color get cBar => _col('bar', acc);
  Color get cBar0 => _col('bar0', Color.lerp(cBar, const Color(0xFFFFE08A), 0.55)!);

  // ---- ค่าที่แถบแสดง (ปกติ = รอบเครื่อง · กดค้างที่แถบ = เปลี่ยน)
  double _fr = 0, _red = 1.01;
  bool _hot = false, _barRpm = true;
  String _barLab = 'RPM';
  /// ขีดบนแถบ (ตำแหน่ง 0..1, ข้อความ, อยู่ในโซนแดง)
  List<(double, String, bool)> _ticks = const [];

  void barInit(int i, Rect r) {
    final v = DashSlots.v(f, i, r, 'RPM', 'rpm', fmt(f.rpm), frac: clampD(f.rpm / f.maxRpm, 0, 1));
    _barLab = v.labelUnit;
    _barRpm = !v.over || (DashSlots.hub?.settings.pageSlot(page, i) == 'm:RPM');
    if (_barRpm) {
      _fr = clampD(f.rpm / f.maxRpm, 0, 1);
      _red = clampD(f.redline / f.maxRpm, 0.05, 1);
      _hot = f.atRedline;
      _ticks = [for (var k = 0; k <= f.maxRpm; k += 1000) (k / f.maxRpm, '${k ~/ 1000}', k >= f.redline)];
      return;
    }
    // ค่าอื่น: ทำให้ลื่น (ค่าจากรถมาเป็นจังหวะ) · ไม่มีโซนแดง
    st.bar += ((v.frac ?? 0) - st.bar) * math.min(1, st.dt * 10);
    _fr = clampD(st.bar, 0, 1);
    _red = 1.01;
    _hot = false;
    final lo = double.tryParse(v.lo ?? '') ?? 0, hi = double.tryParse(v.hi ?? '') ?? 100;
    final dec = (hi - lo) < 10 ? 1 : 0;
    _ticks = [for (var k = 0; k <= 5; k++) (k / 5, (lo + (hi - lo) * k / 5).toStringAsFixed(dec), false)];
  }

  bool get _blinkOn => (f.time * 8).floor().isEven;

  /// สีแถบที่ตำแหน่ง t (ต้นแถบ → ปลายแถบ → แดง)
  Color _barCol(double t) => t >= _red ? cRed : Color.lerp(cBar0, cBar, clampD(t / _red, 0, 1))!;

  /// ย่อตัวหนังสือให้พอดีความกว้าง
  double _fit(String v, double size, double maxW) => math.min(size, maxW / (math.max(1, v.length) * 0.66));
  int get tod => fx & kAnTime == 0 ? 0 : (timeOf ?? anTimeOf(DateTime.now()));

  void draw(Canvas c, Rect full);

  @override
  void paint(Canvas canvas, Size size) {
    if (layer != 2) {
      DashSlots.begin(page, size);
      st.pics.begin();
      st.tick(f);
    }
    final k = math.min(size.width / kVW, size.height / kVH);
    final ox = (size.width - kVW * k) / 2, oy = (size.height - kVH * k) / 2;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(ox, oy);
    canvas.scale(k);
    draw(canvas, Rect.fromLTRB(-ox / k, -oy / k, kVW + ox / k, kVH + oy / k));
    canvas.restore();
    if (layer != 1) st.pics.end();
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => true;

  /// ระยะสั่น (ถึง redline)
  Offset get shake => fx & kAnShake != 0 && f.atRedline
      ? Offset(math.sin(f.time * 71) * 4, math.cos(f.time * 83) * 3)
      : Offset.zero;

  /// แรงของเส้นสปีด 0..1 ตามอัตราเร่ง
  double get rush => fx & kAnLines == 0 ? 0 : clampD((st.accel - 3) / 12, 0, 1);

  /// วาดฉาก: เลื่อนตามระยะที่วิ่ง ต่อภาพแบบกลับด้านสลับกัน (ไม่เห็นรอยต่อ)
  void scene(Canvas c, Rect r, ui.Image img, {Paint? paint}) {
    final p = paint ?? Paint();
    p.filterQuality = FilterQuality.low;
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final k = math.max(r.width / iw, r.height / ih);
    final w = iw * k, h = ih * k;
    final top = r.top - (h - r.height) * s.anBgY / 100;
    final src = Rect.fromLTWH(0, 0, iw, ih);
    c.save();
    c.clipRect(r);
    if (fx & kAnScroll == 0) {
      c.drawImageRect(img, src, Rect.fromLTWH(r.center.dx - w / 2, top, w, h), p);
    } else {
      final off = (st.dist * 2) % (2 * w);
      for (var i = 0; r.left - off + i * w < r.right; i++) {
        final x = r.left - off + i * w;
        if (x + w < r.left) continue;
        if (i.isEven) {
          c.drawImageRect(img, src, Rect.fromLTWH(x, top, w + 0.5, h), p);
        } else {
          c.save();
          c.translate(x + w, 0);
          c.scale(-1, 1);
          c.drawImageRect(img, src, Rect.fromLTWH(-0.5, top, w + 0.5, h), p);
          c.restore();
        }
      }
    }
    c.restore();
  }

  /// วาดตัวละคร: ยืนบนเส้น [bottom] กึ่งกลาง [cx] สูง [h] (ก่อนคูณขนาดที่ตั้ง)
  void chara(Canvas c, ui.Image img, double cx, double bottom, double h, {double alpha = 1, bool gray = false}) {
    final sc = s.anScale(page) / 100;
    final hh = h * sc, w = hh * img.width / img.height;
    final x = cx + s.anX(page), y = bottom + s.anY(page);
    final br = fx & kAnBreath != 0 ? math.sin(f.time * math.pi * 2 / 3.6) : 0.0;
    final p = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(255, 255, 255, alpha);
    if (gray) {
      p.colorFilter = const ColorFilter.matrix(
          [0.30, 0.59, 0.11, 0, 0, 0.30, 0.59, 0.11, 0, 0, 0.30, 0.59, 0.11, 0, 0, 0, 0, 0, 1, 0]);
    }
    // หายใจ: ยืดขึ้นจากฐานนิดเดียว
    final hb = hh * (1 + 0.009 * br);
    c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(x - w / 2, y - hb, w, hb), p);
  }

  /// ยังไม่ใส่รูป: เงาคน + บอกวิธีใส่
  void ghost(Canvas c, double cx, double bottom, double h, Color body, Color line, Color text, {String hint = 'กดค้างเพื่อใส่รูป'}) {
    final k = h / 400, y = bottom - h;
    final br = fx & kAnBreath != 0 ? math.sin(f.time * math.pi * 2 / 3.6) * 2 : 0.0;
    final p = Path()
      ..moveTo(cx - 150 * k, bottom + 10)
      ..cubicTo(cx - 150 * k, y + 250 * k, cx - 90 * k, y + 225 * k + br, cx - 34 * k, y + 212 * k + br)
      ..lineTo(cx - 34 * k, y + 185 * k + br)
      ..cubicTo(cx - 110 * k, y + 150 * k + br, cx - 100 * k, y + 10 * k + br, cx, y + 10 * k + br)
      ..cubicTo(cx + 100 * k, y + 10 * k + br, cx + 110 * k, y + 150 * k + br, cx + 34 * k, y + 185 * k + br)
      ..lineTo(cx + 34 * k, y + 212 * k + br)
      ..cubicTo(cx + 90 * k, y + 225 * k + br, cx + 150 * k, y + 250 * k, cx + 150 * k, bottom + 10)
      ..close();
    c.drawPath(p, _fill(body));
    c.drawPath(p, _stroke(line, 2.5));
    drawText(c, hint, Offset(cx, y + 290 * k), size: 22, family: _thai, color: text, anchor: Alignment.center);
  }

  /// เส้นสปีดพุ่งจากขอบเข้าหากลาง (สลับรูปแบบ 14 ครั้ง/วิ แบบอนิเมะ)
  void speedLines(Canvas c, Rect r, Offset ctr, Color col, double k, {double inner = 0.55, double base = 0}) {
    final a = math.max(k, base);
    if (a <= 0) return;
    final seed = k > 0 ? (f.time * 14).floor() : 3;
    final rnd = math.Random(seed);
    final R = r.longestSide;
    final n = 34 + (30 * k).round();
    final path = Path();
    for (var i = 0; i < n; i++) {
      final an = (i + rnd.nextDouble()) * math.pi * 2 / n;
      final rr = inner * (1 - 0.28 * k) * (0.85 + rnd.nextDouble() * 0.45);
      final wd = (0.004 + rnd.nextDouble() * 0.012) * (0.7 + k);
      final tip = ctr + Offset(math.cos(an) * r.width * rr, math.sin(an) * r.height * rr);
      final o1 = ctr + Offset(math.cos(an - wd), math.sin(an - wd)) * R, o2 = ctr + Offset(math.cos(an + wd), math.sin(an + wd)) * R;
      path
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(o1.dx, o1.dy)
        ..lineTo(o2.dx, o2.dy)
        ..close();
    }
    c.save();
    c.clipRect(r);
    c.drawPath(path, _fill(col));
    c.restore();
  }

  SlotV slot(int i, Rect r, String label, String unit, double? v, int dec) => DashSlots.v(f, i, r, label, unit, fmt(v, dec));
}

/// ข้อความหลายบรรทัด (ตัดบรรทัดเอง)
void _para(Canvas c, String t, Rect r, double size, Color col) {
  final tp = TextPainter(
    text: TextSpan(text: tr(t), style: TextStyle(fontFamily: _thai, fontSize: size, height: 1.35, color: col)),
    textDirection: TextDirection.ltr,
    maxLines: 2,
    ellipsis: '…',
  )..layout(maxWidth: r.width);
  tp.paint(c, Offset(r.left, r.center.dy - tp.height / 2));
  tp.dispose();
}

// ---------------------------------------------------------------------------
// ฉากเมืองที่แอปวาดเอง (ใช้ตอนยังไม่ใส่รูปฉาก) — วาดครั้งเดียวต่อช่วงเวลา เก็บเป็นภาพ
// ---------------------------------------------------------------------------
final _city = <int, ui.Image>{};
const _cw = 1200.0, _ch = 460.0;

ui.Image _cityImg(int tod) => _city.putIfAbsent(tod, () {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      final (a, b, far, near, win, orb) = switch (tod) {
        0 => (const Color(0xFF5E93C4), const Color(0xFFD9E4E6), const Color(0xFF8FA9BC), const Color(0xFF54697C), const Color(0x55FFFFFF), const Color(0xFFFFF6DC)),
        1 => (const Color(0xFF3A1E3C), const Color(0xFFE07A2C), const Color(0xFF5B2B34), const Color(0xFF23151B), const Color(0x99FFC060), const Color(0xFFFFB057)),
        _ => (const Color(0xFF05070F), const Color(0xFF1A1E38), const Color(0xFF12162A), const Color(0xFF080A14), const Color(0x88FFC060), const Color(0xFFE6E9F5)),
      };
      const r = Rect.fromLTWH(0, 0, _cw, _ch);
      c.drawRect(r, Paint()..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [a, b]));
      final rnd = math.Random(11);
      if (tod == 2) {
        for (var i = 0; i < 70; i++) {
          c.drawCircle(Offset(rnd.nextDouble() * _cw, rnd.nextDouble() * 200), 0.6 + rnd.nextDouble(), _fill(const Color(0xAAFFFFFF)));
        }
      }
      c.drawCircle(Offset(760, tod == 1 ? 235 : 90), tod == 1 ? 62 : 34, _fill(orb));
      void row(double base, double lo, double hi, Color col, bool lights) {
        var x = 0.0;
        while (x < _cw) {
          final w = 44 + rnd.nextDouble() * 56, h = lo + rnd.nextDouble() * (hi - lo);
          c.drawRect(Rect.fromLTRB(x, base - h, x + w + 1, _ch), _fill(col));
          if (lights) {
            for (var yy = base - h + 10; yy < _ch - 20; yy += 18) {
              for (var xx = x + 8; xx < x + w - 10; xx += 14) {
                if (rnd.nextDouble() < 0.35) c.drawRect(Rect.fromLTWH(xx, yy, 6, 8), _fill(win));
              }
            }
          }
          x += w;
        }
      }

      row(330, 60, 170, far, false);
      row(380, 50, 150, near, true);
      final pic = rec.endRecording();
      final img = pic.toImageSync(_cw.toInt(), _ch.toInt());
      pic.dispose();
      return img;
    });

// ===========================================================================
// avn: ตัวละคร + กล่องข้อความ
// ===========================================================================
class AnimeVnPainter extends _AnimePainter {
  AnimeVnPainter(Frame f, AnimeState st, {int? timeOf, String page = 'avn', int layer = 0}) : super(f, st, page, timeOf: timeOf, layer: layer);

  // ตัวจิ๋ววิ่งสูงกว่าแถบอื่น → ยกกล่องขึ้น
  Rect get boxR => s.anBar == 3 ? const Rect.fromLTRB(20, 288, 980, 384) : const Rect.fromLTRB(20, 304, 980, 414);

  Color get cNum => _col('num', _txt);
  Color get cBox => _col('box', const Color(0xFF0A0807));

  /// วงโค้งหลังตัวละคร (ครึ่งบน ไม่โดนกล่องข้อความ)
  void _barArc(Canvas c) {
    const ctr = Offset(500, 262);
    const rad = 184.0, a0 = 172 * math.pi / 180, sw = 196 * math.pi / 180;
    const n = 48;
    final box = Rect.fromCircle(center: ctr, radius: rad);
    c.drawArc(box, a0 - 0.02, sw + 0.04, false, _stroke(const Color(0xB0080605), 30));
    final all = _hot;
    if (_fr > 0) c.drawArc(box, a0, sw * _fr, false, _stroke((all ? cRed : cBar).withValues(alpha: 0.28), 34));
    const seg = sw / n;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20;
    for (var i = 0; i < n; i++) {
      final x = (i + 0.5) / n;
      final on = x < _fr;
      p.color = on ? (all ? (_blinkOn ? cRed : cRed.withValues(alpha: 0.35)) : _barCol(x)) : _barCol(x).withValues(alpha: 0.2);
      c.drawArc(box, a0 + i * seg + seg * 0.12, seg * 0.76, false, p);
    }
    for (final (x, label, red) in _ticks) {
      final a = a0 + sw * x;
      drawText(c, label, ctr + Offset(math.cos(a), math.sin(a)) * (rad + 24), size: 21, family: _font,
          color: red ? cRed : _txt, anchor: Alignment.center, outline: const Color(0xC0080605), outlineWidth: 4);
    }
  }

  /// ไฟไล่จากสองข้างเข้ากลาง (ถึง redline = กะพริบแดงทั้งแถว)
  void _barLeds(Canvas c) {
    const n = 16, y = 434.0;
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(16, y - 15, 984, y + 15), const Radius.circular(15)), _fill(const Color(0xC0080605)));
    for (var i = 0; i < n; i++) {
      // ช่วงไฟเต็มที่ redline (ชนกันกลางจอ = ถึงรอบ)
      final on = _hot ? _blinkOn : (i + 0.5) / n < _fr / math.min(1, _red);
      final base = _hot || (_barRpm && i >= n - 3) ? cRed : _barCol((i + 0.5) / n * _red * 0.99);
      for (final x in [36 + i * 29.8, 964 - i * 29.8]) {
        if (on) c.drawCircle(Offset(x, y), 14, _fill(base.withValues(alpha: 0.28)));
        c.drawCircle(Offset(x, y), 9.5, _fill(on ? base : base.withValues(alpha: 0.18)));
      }
    }
  }

  /// หลอดพลังแบบเกม
  void _barGame(Canvas c) {
    const x0 = 28.0, w = 928.0, y0 = 420.0, y1 = 448.0, k = 14.0;
    Path bar(double a, double b, [double ya = y0, double yb = y1]) => Path()
      ..moveTo(x0 + a * w + k * (y1 - ya) / (y1 - y0), ya)
      ..lineTo(x0 + b * w + k * (y1 - ya) / (y1 - y0), ya)
      ..lineTo(x0 + b * w + k * (y1 - yb) / (y1 - y0), yb)
      ..lineTo(x0 + a * w + k * (y1 - yb) / (y1 - y0), yb)
      ..close();
    c.drawPath(bar(0, 1), _fill(const Color(0xD0120C09)));
    if (_barRpm) c.drawPath(bar(_red, 1), _fill(cRed.withValues(alpha: 0.28)));
    if (_fr > 0.002) {
      final hot = _hot && _blinkOn;
      c.drawPath(
          bar(0, _fr),
          hot
              ? _fill(cRed)
              : (Paint()..shader = ui.Gradient.linear(const Offset(x0, 0), const Offset(x0 + w, 0), [cBar0, cBar, _barRpm ? cRed : cBar], [0, math.min(0.98, _red * 0.75), 1])));
      c.drawPath(bar(0, _fr, y0 + 3, y0 + 9), _fill(const Color(0x66FFFFFF)));
      c.drawPath(bar(math.max(0, _fr - 0.006), _fr), _fill(const Color(0xFFFFFAEE)));
    }
    for (final (x, _, _) in _ticks) {
      if (x <= 0 || x >= 0.99) continue;
      c.drawPath(bar(x, x + 0.002, y1 - 9, y1), _fill(const Color(0xAA000000)));
    }
    c.drawPath(bar(0, 1), _stroke(_txt, 3));
  }

  /// ตัวจิ๋ววิ่งไปหาเส้น GOAL
  void _barRunner(Canvas c) {
    const x0 = 40.0, w = 890.0, y = 444.0;
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(16, y - 14, 984, y + 12), const Radius.circular(10)), _fill(const Color(0xB0080605)));
    c.drawLine(const Offset(x0, y), const Offset(x0 + w, y), _stroke(const Color(0xFF9A8672), 4));
    if (_barRpm) c.drawLine(Offset(x0 + w * _red, y), const Offset(x0 + w, y), _stroke(cRed, 5));
    for (final (tx, _, red) in _ticks) {
      if (tx <= 0 || tx >= 0.99) continue;
      final x = x0 + w * tx;
      c.drawLine(Offset(x, y - 7), Offset(x, y), _stroke(red ? cRed : const Color(0xFF9A8672), 2));
    }
    drawText(c, 'GOAL', const Offset(978, y - 1), size: 17, family: _font, color: cRed, anchor: Alignment.centerRight);
    final x = x0 + w * _fr;
    final run = f.rpm > 300 || _fr > 0.03;
    final step = (0.6 + _fr * 1.6) * f.time; // ก้าว/วิ เร็วขึ้นตามรอบ
    final ph = step * 2 * math.pi * 1.6;
    // ฝุ่น / เส้นลมด้านหลัง
    if (run) {
      for (var i = 0; i < 9; i++) {
        final u = (step * 1.7 + i * 0.37) % 1;
        final len = 14 + 34 * _fr, xx = x - 26 - u * (60 + 200 * _fr);
        if (xx - len < x0) continue;
        c.drawLine(Offset(xx, y - 9 - (i % 3) * 13), Offset(xx - len, y - 9 - (i % 3) * 13), _stroke(acc.withValues(alpha: 0.7 * (1 - u)), 3));
      }
    }
    final hop = run ? math.sin(ph).abs() * 5 : 0.0;
    final img = st.pics.get(s.anPic('vn_run'), 200, f.time);
    if (img != null) {
      const h = 60.0;
      final iw = h * img.width / img.height;
      c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(x - iw / 2, y - h - hop, iw, h),
          Paint()..filterQuality = FilterQuality.medium);
      return;
    }
    // ยังไม่ใส่รูป: คนวิ่งแบบง่าย ๆ
    final leg = Paint()
      ..color = _txt
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6;
    final hip = Offset(x, y - 20 - hop), sho = Offset(x + (run ? 5 : 0), y - 38 - hop);
    final a = run ? math.sin(ph) : 0.18;
    for (final d in [a, -a]) {
      c.drawLine(hip, hip + Offset(13 * d, 17), leg);
      c.drawLine(sho, sho + Offset(-11 * d, 12), leg..strokeWidth = 5);
    }
    c.drawLine(hip, sho, _stroke(acc, 11)..strokeCap = StrokeCap.round);
    c.drawCircle(sho + const Offset(2, -13), 9, _fill(_txt));
  }

  /// ช่องสี่เหลี่ยม
  void _barBlocks(Canvas c) {
    const n = 60, x0 = 20.0, y = 426.0, h = 14.0;
    const seg = 960 / n;
    final lit = (_fr * n).round();
    c.drawRect(const Rect.fromLTRB(16, y - 4, 984, y + h + 4), _fill(const Color(0xB0080605)));
    for (var i = 0; i < n; i++) {
      final col = (i + 0.5) / n >= _red ? cRed : _barCol((i + 0.5) / n);
      c.drawRect(Rect.fromLTWH(x0 + i * seg, y, seg - 3, h), _fill(i < lit ? col : col.withValues(alpha: 0.16)));
    }
  }

  static const _moods = ['ok', 'idle', 'go', 'red', 'hot'];
  bool get _hasPic => _moods.any((m) => s.anPic('vn_$m').isNotEmpty);

  ui.Image? _face(String mood) {
    for (final m in [mood, 'ok']) {
      final i = st.pics.get(s.anPic('vn_$m'), 720, f.time);
      if (i != null) return i;
    }
    // ไม่มีรูปหลัก: ใช้รูปไหนก็ได้ที่มี
    for (final m in const ['idle', 'go', 'red', 'hot']) {
      final i = st.pics.get(s.anPic('vn_$m'), 720, f.time);
      if (i != null) return i;
    }
    return null;
  }

  void _bg(Canvas c, Rect r) {
    final own = switch (tod) { 1 => s.anPic('vn_bgE'), 2 => s.anPic('vn_bgN'), _ => '' };
    var img = own.isEmpty ? null : st.pics.get(own, 1280, f.time);
    var tint = false;
    if (img == null && s.anPic('vn_bg').isNotEmpty) {
      img = st.pics.get(s.anPic('vn_bg'), 1280, f.time);
      tint = tod > 0;
    }
    if (img != null) {
      scene(c, r, img);
      if (tint) c.drawRect(r, _fill(tod == 1 ? const Color(0x40E0701C) : const Color(0x9905081A)));
    } else {
      scene(c, r, _cityImg(fx & kAnTime == 0 ? 1 : tod));
    }
    if (s.anDim > 0) c.drawRect(r, _fill(Colors.black.withValues(alpha: s.anDim / 100)));
  }

  void _panel(Canvas c, Rect r) {
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(12));
    c.drawRRect(rr, _fill(cBox.withValues(alpha: 0.77)));
    c.drawRRect(rr, _stroke(acc.withValues(alpha: 0.75), 2));
  }

  void _val(Canvas c, Rect r, SlotV v, {bool warn = false}) {
    drawText(c, v.label, Offset(r.left + 14, r.center.dy), size: 22, family: _font, color: _lab, anchor: Alignment.centerLeft);
    drawText(c, v.unit, Offset(r.right - 12, r.center.dy + 6), size: 19, family: _font, color: _lab, anchor: Alignment.centerRight);
    drawText(c, v.value, Offset(r.right - (v.unit.isEmpty ? 14 : 48), r.center.dy), size: _fit(v.value, 38, 120), weight: FontWeight.w400, family: _digit, color: warn ? cRed : cNum,
        anchor: Alignment.centerRight);
  }

  @override
  void draw(Canvas c, Rect full) {
    const pSpd = Rect.fromLTRB(20, 46, 270, 206), pRpm = Rect.fromLTRB(730, 46, 980, 206);
    const p0 = Rect.fromLTRB(20, 218, 270, 288), p1 = Rect.fromLTRB(20, 300, 270, 370);
    const p2 = Rect.fromLTRB(730, 218, 980, 288), p3 = Rect.fromLTRB(730, 300, 980, 370);
    DashSlots.reg(kAnimePicSlot + 1, full, stage: true); // ฉาก
    DashSlots.reg(kAnimePicSlot, const Rect.fromLTRB(290, 40, 710, 460), stage: true); // ตัวละคร

    final arc = s.anBar == 4;
    barInit(7, arc ? const Rect.fromLTRB(330, 50, 670, 116) : Rect.fromLTRB(16, s.anBar == 3 ? 384 : 416, 984, 460));

    // ---- ส่วนที่สั่นได้: ฉาก · เส้น · ตัวละคร · กรอบ
    c.save();
    c.translate(shake.dx, shake.dy);
    if (layer != 2) {
    final wide = full.inflate(6);
    _bg(c, wide);
    final k = rush;
    speedLines(c, wide, const Offset(500, 210), Color.lerp(acc, Colors.white, 0.55)!.withValues(alpha: 0.75 * k), k);
    // วงโค้ง: อยู่หลังตัวละคร และไม่สั่นตาม (อ่านรอบได้) · ย่อตัวละครให้พอดีในวง
    if (arc) {
      c.save();
      c.translate(-shake.dx, -shake.dy);
      _barArc(c);
      c.restore();
    }
    }
    final ch = arc ? 355.0 : 430.0;
    if (layer == 0) {
    // เรียกทุกรูปไว้ก่อน (โหลดค้างในแรม) → เปลี่ยนสีหน้าแล้วไม่กะพริบ
    for (final m in _moods) {
      st.pics.get(s.anPic('vn_$m'), 720, f.time);
    }
    final img = _face(st.mood);
    if (img == null && _hasPic) {
      // กำลังโหลดรูป
    } else if (img == null) {
      ghost(c, 500 + s.anX(page).toDouble(), full.bottom + s.anY(page), (ch - 25) * s.anScale(page) / 100, const Color(0xE0140F0C), acc, _txt);
    } else {
      final x = clampD((f.time - st.moodAt) / 0.18, 0, 1);
      final old = x < 1 && f.time >= st.moodAt ? _face(st.prevMood) : null;
      if (old != null && !identical(old, img)) {
        chara(c, old, 500, full.bottom, ch);
        chara(c, img, 500, full.bottom, ch, alpha: x);
      } else {
        chara(c, img, 500, full.bottom, ch);
      }
    }
    }
    if (layer == 1) {
      // หน้า 3D ที่ยังไม่เลือกโมเดล
      if (s.a3dPath.isEmpty) ghost(c, 500, full.bottom, ch - 25, const Color(0xE0140F0C), acc, _txt, hint: 'กดค้างเพื่อเลือกโมเดล 3D');
      c.restore();
      return;
    }
    for (final r in const [pSpd, pRpm, p0, p1, p2, p3]) {
      _panel(c, r);
    }
    c.restore();

    // ---- ตัวเลข (อยู่นิ่งเสมอ)
    //  ช่องใหญ่ก็กดค้างเปลี่ยนค่าได้: 4 = ซ้าย · 5 = ขวาบน · 6 = ขวาล่าง
    final a = DashSlots.v(f, 4, pSpd, '', 'km/h', fmt(f.speed));
    drawText(c, a.value, pSpd.center + const Offset(0, -14), size: _fit(a.value, 104, 232), weight: FontWeight.w400, family: _digit, color: cNum, anchor: Alignment.center,
        shadow: acc.withValues(alpha: 0.65), shadowOffset: const Offset(0, 4));
    drawText(c, a.over ? a.labelUnit : a.unit, pSpd.center + const Offset(0, 56), size: 25, family: _font, color: acc, anchor: Alignment.center);
    final b = DashSlots.v(f, 5, const Rect.fromLTRB(730, 46, 980, 146), 'RPM', '', fmt(f.rpm));
    final hotR = !b.over && f.atRedline && _blinkOn;
    drawText(c, b.value, pRpm.center + const Offset(0, -38), size: _fit(b.value, 62, 226), weight: FontWeight.w400, family: _digit, color: hotR ? cRed : cNum, anchor: Alignment.center);
    drawText(c, b.labelUnit, pRpm.center + const Offset(0, 8), size: 22, family: _font, color: acc, anchor: Alignment.center);
    final g = DashSlots.v(f, 6, const Rect.fromLTRB(730, 148, 980, 206), 'GEAR', '', f.gear.isEmpty ? '-' : f.gear);
    drawText(c, g.labelUnit, pRpm.center + const Offset(-14, 48), size: _fit(g.labelUnit, 22, 150), family: _font, color: _lab, anchor: Alignment.centerRight);
    drawText(c, g.value, pRpm.center + const Offset(6, 48), size: _fit(g.value, 44, 112), weight: FontWeight.w400, family: _digit, color: cNum, anchor: Alignment.centerLeft);
    final v0 = slot(0, p0, 'TEMP', '°C', f.ect, 0), v1 = slot(1, p1, 'BATT', 'V', f.volt, 1);
    final v2 = slot(2, p2, 'IAT', '°C', f.iat, 0), v3 = slot(3, p3, 'TPS', '%', f.tps, 0);
    _val(c, p0, v0, warn: !v0.over && f.ectHot);
    _val(c, p1, v1, warn: !v1.over && (f.volt ?? 13) < 11.8);
    _val(c, p2, v2);
    _val(c, p3, v3);

    // ---- แถบรอบล่างจอ (วงโค้งวาดไว้หลังตัวละครแล้ว)
    switch (s.anBar) {
      case 0:
        _barBlocks(c);
      case 1:
        _barLeds(c);
      case 2:
        _barGame(c);
      case 3:
        _barRunner(c);
    }
    // แถบแสดงค่าอื่นที่ไม่ใช่รอบ → บอกชื่อค่าไว้
    if (!_barRpm) {
      final at = arc ? const Offset(500, 58) : Offset(500, s.anBar == 3 ? 404 : 408);
      drawText(c, _barLab, at, size: 20, family: _font, color: acc, anchor: Alignment.center, outline: const Color(0xC0080605), outlineWidth: 5);
    }

    _dialog(c);
  }

  void _dialog(Canvas c) {
    final b = st.box;
    if (b <= 0.01) return;
    final m = st.message(f);
    final lv = m?.$2 ?? 0;
    final col = lv >= 2 ? cRed : acc;
    c.save();
    c.translate(0, (1 - b) * 170);
    final rr = RRect.fromRectAndRadius(boxR, const Radius.circular(14));
    c.drawRRect(rr, _fill(const Color(0xF20C0908)));
    c.drawRRect(rr, _stroke(col, 3));
    final tag = Path()
      ..moveTo(boxR.left + 38, boxR.top - 20)
      ..lineTo(boxR.left + 208, boxR.top - 20)
      ..lineTo(boxR.left + 194, boxR.top + 16)
      ..lineTo(boxR.left + 24, boxR.top + 16)
      ..close();
    c.drawPath(tag, _fill(col));
    drawText(c, lv >= 2 ? 'ระวัง' : lv == 1 ? 'เตือน' : 'ข้อความ', Offset(boxR.left + 116, boxR.top - 2), size: 21, family: _thai, color: const Color(0xFF140A02), anchor: Alignment.center);
    if (m != null) _para(c, m.$1, Rect.fromLTRB(boxR.left + 34, boxR.top + 18, boxR.right - 50, boxR.bottom - 6), 28, _txt);
    final ty = boxR.bottom - 24 + 3 * math.sin(f.time * 5);
    c.drawPath(Path()
      ..moveTo(boxR.right - 38, ty)
      ..lineTo(boxR.right - 18, ty)
      ..lineTo(boxR.right - 28, ty + 13)
      ..close(), _fill(col));
    c.restore();
  }
}

// ===========================================================================
// amanga: หน้ามังงะ
// ===========================================================================
ui.Image? _toneImg;
Color? _toneCol;

/// ลายสกรีนไล่ขนาดจุด (วาดครั้งเดียวต่อสี) 420x290
ui.Image _tone(Color col) {
  if (_toneImg != null && _toneCol == col) return _toneImg!;
  final old = _toneImg;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec)..scale(2);
  final p = _fill(col);
  for (var j = 0; j * 9 < 300; j++) {
    for (var i = 0; i * 9 < 430; i++) {
      final y = j * 9.0, r = (y - 20) / 72;
      if (r > 0.4) c.drawCircle(Offset(i * 9 + (j.isOdd ? 4.5 : 0), y), r, p);
    }
  }
  final pic = rec.endRecording();
  _toneImg = pic.toImageSync(840, 580);
  _toneCol = col;
  pic.dispose();
  old?.dispose();
  return _toneImg!;
}

Path _poly(List<Offset> p) => Path()..addPolygon(p, true);

class AnimeMangaPainter extends _AnimePainter {
  AnimeMangaPainter(Frame f, AnimeState st, {int? timeOf}) : super(f, st, 'amanga', timeOf: timeOf);

  static final _a = _poly(const [Offset(12, 40), Offset(622, 40), Offset(566, 290), Offset(12, 290)]);
  static final _b = _poly(const [Offset(638, 40), Offset(988, 40), Offset(988, 290), Offset(582, 290)]);
  static final _c = _poly(const [Offset(12, 306), Offset(500, 306), Offset(476, 448), Offset(12, 448)]);
  static final _d = _poly(const [Offset(516, 306), Offset(700, 306), Offset(724, 448), Offset(492, 448)]);
  static final _e = _poly(const [Offset(716, 306), Offset(988, 306), Offset(988, 448), Offset(740, 448)]);

  @override
  void draw(Canvas c, Rect full) {
    // กระดาษขาว (กลางวัน) / ดำ (เย็น-กลางคืน หรือเลือกเอง)
    final dark = switch (s.anMgInk) { 1 => false, 2 => true, _ => tod > 0 };
    final paper = dark ? const Color(0xFF0D0C0C) : const Color(0xFFFAF8F4);
    final ink = dark ? const Color(0xFFF1ECE4) : const Color(0xFF141212);
    final gut = dark ? const Color(0xFF242120) : const Color(0xFFE4E0D9);
    DashSlots.reg(kAnimePicSlot, const Rect.fromLTRB(600, 40, 988, 290), stage: true);
    final sh = shake;
    c.drawRect(full, _fill(gut));

    void panel(Path p, void Function() d) {
      c.save();
      c.translate(sh.dx, sh.dy);
      c.drawPath(p, _fill(paper));
      c.save();
      c.clipPath(p);
      d();
      c.restore();
      c.drawPath(p, _stroke(ink, 5));
      c.restore();
    }

    panel(_a, () {
      final k = rush;
      speedLines(c, const Rect.fromLTRB(12, 40, 622, 290), const Offset(300, 160), ink, k, inner: 0.47, base: 0.01);
    });
    panel(_b, () {
      const r = Rect.fromLTRB(578, 40, 992, 294);
      final bg = st.pics.get(s.anPic('mg_bg'), 900, f.time);
      if (bg != null) {
        final p = Paint();
        if (s.anMgGray) {
          p.colorFilter = const ColorFilter.matrix(
              [0.30, 0.59, 0.11, 0, 0, 0.30, 0.59, 0.11, 0, 0, 0.30, 0.59, 0.11, 0, 0, 0, 0, 0, 1, 0]);
        }
        scene(c, r, bg, paint: p);
      } else {
        final t = _tone(dark ? const Color(0xFF5A544E) : ink);
        c.drawImageRect(t, const Rect.fromLTWH(0, 0, 840, 580), const Rect.fromLTWH(574, 8, 420, 290), Paint()..filterQuality = FilterQuality.low);
      }
      final img = st.pics.get(s.anPic('mg_ok'), 640, f.time);
      if (img != null) {
        chara(c, img, 794, 292, 250, gray: s.anMgGray);
      } else if (s.anPic('mg_ok').isEmpty) {
        ghost(c, 794 + s.anX(page).toDouble(), 292.0 + s.anY(page), 236.0 * s.anScale(page) / 100, dark ? const Color(0xFF2B2724) : const Color(0xFF3A3532), ink, const Color(0xFFF7F1EA));
      }
    });
    panel(_c, () => c.drawRect(const Rect.fromLTRB(8, 300, 504, 452), _fill(dark ? const Color(0xFF050505) : ink)));
    panel(_d, () {});
    panel(_e, () {});

    // ---- ตัวเลข (อยู่นิ่ง)
    //  กดค้างเปลี่ยนค่าได้: 3 = เลขใหญ่ · 4 = แถบ · 5 = เกียร์
    final a = DashSlots.v(f, 3, const Rect.fromLTRB(60, 60, 540, 280), '', 'km/h', fmt(f.speed));
    final sp = a.value, sz = _fit(sp, 168, 470);
    drawText(c, sp, const Offset(298, 156), size: sz, weight: FontWeight.w400, family: _digit, color: ink, anchor: Alignment.center,
        outline: paper, outlineWidth: 14);
    drawText(c, sp, const Offset(304, 161), size: sz, weight: FontWeight.w400, family: _digit, color: acc, anchor: Alignment.center);
    drawText(c, sp, const Offset(298, 156), size: sz, weight: FontWeight.w400, family: _digit, color: ink, anchor: Alignment.center);
    drawText(c, a.over ? a.labelUnit : a.unit, const Offset(300, 262), size: 28, family: _font, color: ink, anchor: Alignment.center, outline: paper, outlineWidth: 8);

    // แถบไล่ความสูง
    const barR = Rect.fromLTRB(12, 306, 490, 448);
    barInit(4, barR);
    final bv = DashSlots.v(f, 4, barR, '', 'rpm', fmt(f.rpm));
    drawText(c, bv.over ? '${bv.label} ${bv.value} ${bv.unit}' : '${bv.value} rpm', const Offset(34, 336), size: 36, weight: FontWeight.w400, family: _digit,
        color: _hot && _blinkOn ? cRed : const Color(0xFFF7F1EA), anchor: Alignment.centerLeft);
    const n = 26;
    final lit = (_fr * n).round();
    for (var i = 0; i < n; i++) {
      final x = 34 + i * 16.6, h = 20 + i * 2.6;
      final col = _barCol((i + 0.5) / n);
      c.drawPath(_poly([Offset(x + 4, 434 - h), Offset(x + 16, 434 - h), Offset(x + 12, 434), Offset(x, 434)]), _fill(i < lit ? col : col.withValues(alpha: 0.2)));
    }

    final g = DashSlots.v(f, 5, const Rect.fromLTRB(512, 306, 706, 448), 'GEAR', '', f.gear.isEmpty ? '-' : f.gear);
    drawText(c, g.labelUnit, const Offset(608, 328), size: _fit(g.labelUnit, 22, 170), family: _font, color: ink, anchor: Alignment.center);
    drawText(c, g.value, const Offset(608, 392), size: _fit(g.value, 92, 160), weight: FontWeight.w400, family: _digit, color: ink, anchor: Alignment.center);

    const defs = [Rect.fromLTRB(746, 312, 980, 355), Rect.fromLTRB(746, 356, 980, 399), Rect.fromLTRB(746, 400, 980, 443)];
    final v = [
      slot(0, defs[0], 'TEMP', '°C', f.ect, 0),
      slot(1, defs[1], 'BATT', 'V', f.volt, 1),
      slot(2, defs[2], 'AFR', '', f.afr, 1),
    ];
    for (var i = 0; i < 3; i++) {
      final r = defs[i];
      final warn = !v[i].over && ((i == 0 && f.ectHot) || (i == 1 && (f.volt ?? 13) < 11.8));
      drawText(c, v[i].label, Offset(r.left + 8, r.center.dy), size: 24, family: _font, color: ink.withValues(alpha: 0.65), anchor: Alignment.centerLeft);
      drawText(c, v[i].value, Offset(r.right - 38, r.center.dy), size: _fit(v[i].value, 33, 110), weight: FontWeight.w400, family: _digit, color: warn ? cRed : ink, anchor: Alignment.centerRight);
      drawText(c, v[i].unit, Offset(r.right - 4, r.center.dy + 5), size: 18, family: _font, color: ink.withValues(alpha: 0.65), anchor: Alignment.centerRight);
      if (i < 2) c.drawLine(Offset(r.left + 6, r.bottom), Offset(r.right - 4, r.bottom), _stroke(ink.withValues(alpha: 0.22), 1.5));
    }
  }
}

// ===========================================================================
// ตัวหน้า (ใช้ทั้งหน้าปัดจริง และตัวอย่างในหน้าใส่รูป)
// ===========================================================================
/// ตัวอย่างในหน้าใส่รูปตอนยังไม่ต่อรถ: ค่าจำลองวิ่งขึ้นลง
Frame animeDemoFrame(Frame f) {
  final x = math.sin(f.time * 0.8);
  return Frame(s: f.s, link: f.link, time: f.time, rpm: f.maxRpm * (0.52 + 0.44 * x), speed: 62 + 12 * x, gear: '3', ect: 88, iat: 34, volt: 14.2, tps: 45, afr: 14.6);
}

class AnimePage extends StatefulWidget {
  const AnimePage({super.key, required this.id, required this.hub, this.preview = false});
  final String id;
  final DataHub hub;
  final bool preview;
  @override
  State<AnimePage> createState() => _AnimePageState();
}

class _AnimePageState extends State<AnimePage> {
  final st = AnimeState();

  bool get _vn => widget.id == 'avn' && !widget.preview;

  @override
  void initState() {
    super.initState();
    if (_vn) widget.hub.assistant.msg.addListener(_onMsg);
  }

  void _onMsg() {
    st.msg = widget.hub.assistant.msg.value;
    st.msgAt = DateTime.now();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // หน้านี้มีกล่องข้อความเอง → ซ่อนกล่องมุมจอ (เฉพาะตอนไม่มีเมนูเปิดทับ)
    if (_vn) AssistantBubble.hidden = ModalRoute.of(context)?.isCurrent ?? true;
  }

  @override
  void dispose() {
    if (_vn) {
      widget.hub.assistant.msg.removeListener(_onMsg);
      AssistantBubble.hidden = false;
    }
    st.pics.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.preview || widget.id != 'avn'
            ? null
            : () {
                if (st.box > 0.5) {
                  st.closeMsg();
                  Native.ttsStop();
                }
              },
        child: LiveBuilder(
          hub: widget.hub,
          builder: (_, f0) {
            final f = widget.preview && f0.link != LinkState.connected ? animeDemoFrame(f0) : f0;
            return CustomPaint(painter: widget.id == 'avn' ? AnimeVnPainter(f, st) : AnimeMangaPainter(f, st), child: const SizedBox.expand());
          },
        ),
      );
}

// ===========================================================================
// หน้าใส่รูป + ลูกเล่น
// ===========================================================================
class AnimeSetupPage extends StatefulWidget {
  const AnimeSetupPage({super.key, required this.id, required this.hub});
  final String id;
  final DataHub hub;
  @override
  State<AnimeSetupPage> createState() => _AnimeSetupPageState();
}

class _AnimeSetupPageState extends State<AnimeSetupPage> {
  AppSettings get s => widget.hub.settings;
  String get id => widget.id;
  double _s0 = 100, _x = 0, _y = 0;
  final _listKey = GlobalKey();   // สลับแนวตั้ง/แนวนอนแล้วใช้รายการเดิม ไม่สร้างใหม่ (เลือกไฟล์ค้างอยู่ไม่หลุด)

  void _del(String path) {
    if (path.isEmpty) return;
    try {
      File(path).deleteSync();
    } catch (_) {}
  }

  Future<void> _pick(String key) async {
    final r = await Native.pickImageRaw();
    if (r == null) return;
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dst = '${docs.path}/anime_${key}_${DateTime.now().millisecondsSinceEpoch}${r.ext}';
      await File(dst).writeAsBytes(r.bytes, flush: true);
      final old = s.anPic(key);
      s.setAnPic(key, dst);
      _del(old);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('บันทึกรูปไม่ได้ (พื้นที่เต็มหรือเปล่า)')));
    }
    if (mounted) setState(() {});
  }

  void _clear(String key) {
    final old = s.anPic(key);
    s.setAnPic(key, '');
    _del(old);
    setState(() {});
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Text(t, style: TextStyle(color: Ui.accent, fontWeight: FontWeight.w800, fontSize: 15)),
      );

  Widget _slider(String t, int v, int lo, int hi, ValueChanged<int> on, {String unit = ''}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          SizedBox(width: 130, child: Text(t, style: const TextStyle(fontSize: 13.5))),
          Expanded(
            child: Slider(value: v.clamp(lo, hi).toDouble(), min: lo.toDouble(), max: hi.toDouble(), onChanged: (x) => setState(() => on(x.round()))),
          ),
          SizedBox(width: 56, child: Text('$v$unit', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
        ]),
      );

  /// สีที่จะโชว์ในช่องตัวอย่าง (อัตโนมัติ = คิดจากสีหลัก)
  Color _colNow(String k) {
    final v = s.anCol(id, k);
    if (v != 0) return Color(v);
    return switch (k) {
      'main' => const Color(0xFFFF7A00),
      'bar' => _colNow('main'),
      'bar0' => Color.lerp(_colNow('bar'), const Color(0xFFFFE08A), 0.55)!,
      'red' => _rd,
      'num' => _txt,
      _ => const Color(0xFF0A0807),
    };
  }

  Widget _colRow(String k, String name) => ListTile(
        dense: true,
        leading: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: _colNow(k), shape: BoxShape.circle, border: Border.all(color: Colors.white38, width: 1.5)),
        ),
        title: Text(name),
        subtitle: s.anCol(id, k) == 0 ? Text('อัตโนมัติ', style: TextStyle(color: Ui.text3, fontSize: 12)) : null,
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          final v = await showDialog<int>(context: context, builder: (_) => _ColorDialog(name, _colNow(k)));
          if (v != null) setState(() => s.setAnCol(id, k, v));
        },
      );

  /// ค่าที่แต่ละช่องแสดง (เหมือนกดค้างที่ช่องในหน้าปัด)
  Widget _slotRow(int i, String name, String def) {
    final cur = s.pageSlot(id, i);
    return ListTile(
      dense: true,
      title: Text(name),
      trailing: Text(cur.isEmpty ? tr(def) : cur.startsWith('m:') ? cur.substring(2) : cur, style: TextStyle(color: cur.isEmpty ? Ui.text3 : Ui.accent)),
      onTap: () async {
        final p = await pickDashValue(context, widget.hub, cur, reset: true);
        if (p != null) setState(() => s.setPageSlot(id, i, p));
      },
    );
  }

  Widget _picRow(String key, String name) {
    final p = s.anPic(key);
    final has = p.isNotEmpty && File(p).existsSync();
    return ListTile(
      dense: true,
      leading: Container(
        width: 48,
        height: 48,
        color: const Color(0xFF23201E),
        child: has
            ? Image.file(File(p), fit: BoxFit.contain, cacheWidth: 96, gaplessPlayback: true)
            : Icon(Icons.add_photo_alternate_outlined, color: Ui.text3),
      ),
      title: Text(name),
      subtitle: has ? null : Text('ยังไม่ใส่', style: TextStyle(color: Ui.text3, fontSize: 12)),
      trailing: has ? IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _clear(key)) : null,
      onTap: () => _pick(key),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pics = kAnPics[id]!;
    final preview = Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      AspectRatio(
        aspectRatio: 1000 / 520,
        child: LayoutBuilder(builder: (context, box) {
          final k = box.maxWidth / kVW;
          return GestureDetector(
            onScaleStart: (_) {
              _s0 = s.anScale(id).toDouble();
              _x = s.anX(id).toDouble();
              _y = s.anY(id).toDouble();
            },
            onScaleUpdate: (d) {
              _x += d.focalPointDelta.dx / k;
              _y += d.focalPointDelta.dy / k;
              setState(() {
                s.setAnPos(id, _x.round().clamp(-500, 500), _y.round().clamp(-400, 400), (_s0 * d.scale).round().clamp(30, 300));
              });
            },
            child: id == 'a3d' ? Anime3dPage(hub: widget.hub, preview: true) : AnimePage(id: id, hub: widget.hub, preview: true),
          );
        }),
      ),
      const SizedBox(height: 8),
      Text(widget.hub.state == LinkState.connected ? 'ลากตัวละครเพื่อย้าย · กาง 2 นิ้วเพื่อย่อ/ขยาย' : 'ลากตัวละครเพื่อย้าย · กาง 2 นิ้วเพื่อย่อ/ขยาย · ตัวเลขเป็นค่าจำลอง', style: TextStyle(color: Ui.text3, fontSize: 12.5)),
    ]);
    final list = ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      if (id == 'a3d') ...[Avatar3dOptions(hub: widget.hub)],
      if (id != 'amanga') ...[
        _head('แถบ'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (v, n) in kAnBars)
              ChoiceChip(label: Text(n), selected: s.anBar == v, onSelected: (_) => setState(() => s.anBar = v)),
          ]),
        ),
        if (s.anBar == 3)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
            child: Text('ใส่รูปตัวจิ๋วได้ที่ "ตัวจิ๋ววิ่ง (แถบรอบ)" ด้านล่าง · GIF ท่าวิ่งหันขวาสวยที่สุด · ไม่ใส่ = คนวิ่งที่แอปวาด',
                style: TextStyle(color: Ui.text3, fontSize: 12.5)),
          ),
      ],
      _head('รูปที่ใส่เอง'),
      for (final (k, n) in pics)
        if (k != 'vn_run' || s.anBar == 3) _picRow(k, n),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Text(
            id == 'a3d'
                ? 'ใช้ฉากชุดเดียวกับหน้าตัวละคร · ไม่ใส่ = ฉากเมืองที่แอปวาด'
                : id == 'avn'
                ? 'ตัวละคร: PNG พื้นหลังใสสวยที่สุด · ใส่ไม่ครบ 5 รูปได้ ช่องที่ว่างใช้ "ขับปกติ" แทน · ให้ตัวละครอยู่ตำแหน่ง/ขนาดเดียวกันทุกรูป\nฉากหลัง: ไม่ใส่ = ฉากเมืองที่แอปวาด · ไม่ใส่เย็น/กลางคืน = ใช้รูปกลางวันแล้วปรับสีให้'
                : 'ตัวละคร: PNG พื้นหลังใสสวยที่สุด · ไม่ใส่ฉากหลัง = ลายสกรีน',
            style: TextStyle(color: Ui.text3, fontSize: 12.5)),
      ),
      _head('ค่าที่แสดง'),
      for (final (i, n, d) in kAnSlots[id]!) _slotRow(i, n, d),
      _head('ตำแหน่งตัวละคร'),
      _slider('ขนาด', s.anScale(id), 30, 300, (v) => s.setAnPos(id, s.anX(id), s.anY(id), v), unit: '%'),
      _slider('ซ้าย / ขวา', s.anX(id), -500, 500, (v) => s.setAnPos(id, v, s.anY(id), s.anScale(id))),
      _slider('ขึ้น / ลง', s.anY(id), -400, 400, (v) => s.setAnPos(id, s.anX(id), v, s.anScale(id))),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(onPressed: () => setState(() => s.setAnPos(id, 0, 0, 100)), child: const Text('คืนตำแหน่งเดิม')),
      ),
      _head('ฉากหลัง'),
      _slider('เลื่อนฉากขึ้น / ลง', s.anBgY, 0, 100, (v) => s.anBgY = v, unit: '%'),
      if (id != 'amanga') _slider('ทำฉากให้มืด', s.anDim, 0, 80, (v) => s.anDim = v, unit: '%'),
      if (id == 'amanga') ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Wrap(spacing: 8, children: [
            for (final (v, n) in const [(0, 'ตามเวลา'), (1, 'พื้นขาว'), (2, 'พื้นดำ')])
              ChoiceChip(label: Text(n), selected: s.anMgInk == v, onSelected: (_) => setState(() => s.anMgInk = v)),
          ]),
        ),
        SwitchListTile(
          dense: true,
          title: const Text('ทำรูปเป็นขาวดำแบบมังงะ'),
          value: s.anMgGray,
          onChanged: (v) => setState(() => s.anMgGray = v),
        ),
      ],
      _head('ลูกเล่น (ใช้ร่วมกันทุกหน้าอนิเมะ)'),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (bit, name) in kAnList)
            FilterChip(
              label: Text(name),
              selected: s.anFx & bit != 0,
              onSelected: (v) => setState(() => s.anFx = v ? s.anFx | bit : s.anFx & ~bit),
            ),
        ]),
      ),
      _head('สี'),
      for (final (k, n) in id == 'amanga' ? kAnColKeys.take(4) : kAnColKeys) _colRow(k, n),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
            onPressed: () => setState(() {
                  for (final (k, _) in kAnColKeys) {
                    s.setAnCol(id, k, 0);
                  }
                }),
            child: const Text('คืนสีเดิมทั้งหมด')),
      ),
    ]);
    return Scaffold(
      backgroundColor: Ui.bg,
      appBar: AppBar(backgroundColor: Ui.panel, title: Text(id == 'a3d' ? 'อนิเมะ 3D' : id == 'avn' ? 'อนิเมะ: ตัวละคร + กล่องข้อความ' : 'อนิเมะ: หน้ามังงะ')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth > box.maxHeight
              ? Row(children: [
                  Expanded(child: Padding(padding: const EdgeInsets.all(12), child: preview)),
                  Expanded(child: KeyedSubtree(key: _listKey, child: list)),
                ])
              : Column(children: [preview, Expanded(child: KeyedSubtree(key: _listKey, child: list))]),
        ),
      ),
    );
  }
}

/// เลือกสี: ช่องสีสำเร็จ + เลื่อนปรับเอง · คืน ARGB · 0 = อัตโนมัติ · null = ยกเลิก
class _ColorDialog extends StatefulWidget {
  const _ColorDialog(this.name, this.cur);
  final String name;
  final Color cur;
  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late HSVColor _h = HSVColor.fromColor(widget.cur);

  Widget _bar(String t, double v, double max, ValueChanged<double> on) => Row(children: [
        SizedBox(width: 74, child: Text(t, style: const TextStyle(fontSize: 13))),
        Expanded(child: Slider(value: v.clamp(0, max), max: max, activeColor: _h.toColor(), onChanged: (x) => setState(() => on(x)))),
      ]);

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Row(children: [
          Container(width: 34, height: 34, decoration: BoxDecoration(color: _h.toColor(), shape: BoxShape.circle, border: Border.all(color: Colors.white54, width: 2))),
          const SizedBox(width: 12),
          Expanded(child: Text(widget.name)),
        ]),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Wrap(spacing: 9, runSpacing: 9, children: [
                for (final v in kAnColors)
                  InkWell(
                    onTap: () => setState(() => _h = HSVColor.fromColor(Color(v))),
                    child: Container(
                        width: 40, height: 40, decoration: BoxDecoration(color: Color(v), shape: BoxShape.circle, border: Border.all(color: Colors.white30, width: 1.5))),
                  ),
              ]),
              const SizedBox(height: 10),
              _bar('เฉดสี', _h.hue, 359, (x) => _h = _h.withHue(x)),
              _bar('ความเข้ม', _h.saturation, 1, (x) => _h = _h.withSaturation(x)),
              _bar('ความสว่าง', _h.value, 1, (x) => _h = _h.withValue(x)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 0), child: const Text('อัตโนมัติ')),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(context, _h.withAlpha(1).toColor().toARGB32()), child: const Text('ใช้สีนี้')),
        ],
      );
}
