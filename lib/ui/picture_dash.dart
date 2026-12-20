import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/pic_dash_cfg.dart';
import '../platform_info.dart';
import 'cached_gif.dart';
import 'dash_slots.dart';
import 'live.dart';
import 'paint_utils.dart';
import 'pixel_font.dart';

/// หน้า 3: รูปพื้นหลังของตัวเอง (รองรับ GIF)
/// 1 รูป = ภาพนิ่ง, หลายรูป = เปลี่ยนรูปตามช่วงรอบ (แบ่งเท่า ๆ กันถึง redline)
class PictureDash extends StatelessWidget {
  const PictureDash({super.key, required this.f});
  final Frame f;

  @override
  Widget build(BuildContext context) {
    final path = f.s.pictureFor(f.rpm);
    Widget bg;
    if (path == null) {
      bg = const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2A1240), Color(0xFF06030C)],
          ),
        ),
      );
    } else if (kLauncher && path.toLowerCase().endsWith('.gif')) {
      // จอรถ: GIF พื้นหลังเต็มจอ ถอดครั้งเดียวที่ 640 px เก็บไว้วนเล่น (เดิมถอดเต็มขนาดใหม่ทุกรอบ → ส่วนวาดภาพค้าง/แอปหลุด)
      bg = CachedGif(key: ValueKey(path), path: path, maxW: 640, holdable: false, minStepMs: 66);
    } else {
      bg = Image.file(
        File(path),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: kLauncher ? 1280 : null, // จอรถ: ไม่ถอดรูปใหญ่เกินจอ
        errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        bg,
        CustomPaint(painter: _OverlayPainter(f, hasPics: path != null)),
      ],
    );
  }
}

class _OverlayPainter extends CustomPainter {
  _OverlayPainter(this.f, {required this.hasPics});
  final Frame f;
  final bool hasPics;

  static double _px(double size) {
    final v = (size / 7).roundToDouble();
    return v < 1 ? 1 : v;
  }

  late final PicDashCfg cfg = f.s.picDash;
  bool get _pixel => cfg.font == 'pixel';
  String? get _family => cfg.font == 'pixel' || cfg.font == 'default' ? null : cfg.font;

  double? _value(String k) => switch (k) {
        'rpm' => f.rpm,
        'speed' => f.speed,
        'ect' => f.ect,
        'iat' => f.iat,
        'volt' => f.volt,
        'load' => f.load,
        'tps' => f.tps,
        'map' => f.map,
        'boost' => f.boost,
        'maf' => f.maf,
        'afr' => f.afr,
        'fuel' => f.fuel,
        'oil' => f.oil,
        'cvt' => f.cvtTemp,
        'timing' => f.timing,
        _ => null,
      };

  void _val(Canvas c, String label, String value, Offset at, double size, Color col, Color labelCol) {
    if (_pixel) {
      final lp = _px(size * 0.3);
      if (label.isNotEmpty) drawPixelText(c, label, at, px: lp, color: labelCol);
      drawPixelText(c, value, at + Offset(0, label.isEmpty ? 0 : lp * 7 + lp * 3),
          px: _px(size * 0.875), color: col);
      return;
    }
    if (label.isNotEmpty) {
      drawText(c, label, at,
          size: size * 0.32, color: labelCol, outline: Colors.black, outlineWidth: 3, family: _family);
    }
    drawText(c, value, at + Offset(0, label.isEmpty ? 0 : size * 0.36),
        size: size,
        weight: FontWeight.w900,
        color: col,
        outline: Colors.black,
        outlineWidth: size * 0.12,
        family: _family);
  }

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    DashSlots.begin('picture', s);
    final blink = (f.time * 8).floor().isEven;
    final x = w * 0.04;

    // 4 ช่อง: ขนาด / ตำแหน่งเดิม · ค่า ข้อความ สี ตามที่ตั้ง
    const ys = [0.11, 0.34, 0.54, 0.70];
    const sz = [0.15, 0.12, 0.09, 0.09];
    for (int i = 0; i < 4; i++) {
      final sl = cfg.slots[i];
      if (!sl.on) continue;
      DashSlots.reg(i, Rect.fromLTWH(x, h * ys[i], w * 0.45, h * sz[i] * 1.45));
      final dec = PicDashCfg.keys[sl.key]?.$3 ?? 0;
      final v = _value(sl.key);
      Color col = Color(sl.valueColor);
      if (sl.key == 'rpm' && f.atRedline && blink) col = kRed;
      if (sl.key == 'ect' && f.ectHot) col = blink ? kRed : const Color(0xFFFF8A3A);
      _val(c, sl.label, fmt(v, dec), Offset(x, h * ys[i]), h * sz[i], col, Color(sl.labelColor));
    }

    // เกียร์มุมขวาล่าง
    if (cfg.gear) {
      if (_pixel) {
        drawPixelText(c, f.gear, Offset(w * 0.96, h * 0.9),
            px: _px(h * 0.2), color: Color(cfg.gearColor), anchor: Alignment.bottomRight);
      } else {
        drawText(c, f.gear, Offset(w * 0.96, h * 0.9),
            size: h * 0.2,
            weight: FontWeight.w900,
            color: Color(cfg.gearColor),
            outline: Colors.black,
            outlineWidth: h * 0.02,
            anchor: Alignment.bottomRight,
            family: _family);
      }
    }

    if (cfg.bar) _bar(c, w, h, blink);

    if (!hasPics) {
      drawText(c, 'MENU → รูปพื้นหลัง เพื่อเพิ่มรูปของคุณ (JPG/PNG/GIF)',
          Offset(w * 0.62, h * 0.45),
          size: h * 0.04, color: Colors.white60, anchor: Alignment.center);
    }
  }

  void _bar(Canvas c, double w, double h, bool blink) {
    // แถบรอบด้านล่าง
    final y = h * 0.955, x0 = w * 0.03, x1 = w * 0.97;
    final t = clampD(f.rpm / f.maxRpm, 0, 1);
    if (_pixel) {
      _pixelBar(c, x0, x1, y, h, t, blink);
    } else {
    c.drawLine(Offset(x0, y), Offset(x1, y),
        Paint()
          ..color = Colors.black54
          ..strokeWidth = h * 0.025
          ..strokeCap = StrokeCap.round);
    final col = f.atRedline
        ? (blink ? kRed : Colors.white)
        : (f.rpm >= f.shiftStart ? kAccent : Colors.white);
    final xe = x0 + (x1 - x0) * t;
    if (t > 0) {
      c.drawLine(Offset(x0, y), Offset(xe, y),
          Paint()
            ..color = col.withAlpha(140)
            ..strokeWidth = h * 0.03
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      c.drawLine(Offset(x0, y), Offset(xe, y),
          Paint()
            ..color = col
            ..strokeWidth = h * 0.014
            ..strokeCap = StrokeCap.round);
    }
    }

  }

  /// แถบรอบแบบบล็อก (เขียว → เหลือง → แดง) สไตล์เกม 16-bit
  void _pixelBar(Canvas c, double x0, double x1, double y, double h, double t,
      bool blink) {
    final b = clampD((h * 0.032).roundToDouble(), 4, 40);
    final gap = clampD((b / 4).roundToDouble(), 1, 10);
    final n = ((x1 - x0) / (b + gap)).floor();
    if (n <= 0) return;
    final lit = (t * n).ceil();
    final max = f.maxRpm.toDouble();
    final shade = Paint()..color = Colors.black;
    final off = Paint()..color = const Color(0x88000000);
    for (var i = 0; i < n; i++) {
      final r = Rect.fromLTWH(x0 + i * (b + gap), y - b / 2, b, b);
      c.drawRect(r.inflate(gap / 2 + 1), shade);
      if (i >= lit) {
        c.drawRect(r, off);
        continue;
      }
      final v = (i + 0.5) / n * max;
      Color col = v >= f.redline
          ? kRed
          : (v >= f.shiftStart ? const Color(0xFFFFD23F) : const Color(0xFF3CE05A));
      if (f.atRedline && blink) col = Colors.white;
      c.drawRect(r, Paint()..color = col);
      // ไฮไลต์มุมบน ให้ดูเป็นบล็อกเกม
      c.drawRect(Rect.fromLTWH(r.left, r.top, b, gap),
          Paint()..color = Colors.white.withAlpha(90));
    }
  }

  @override
  bool shouldRepaint(covariant _OverlayPainter old) => true;
}
