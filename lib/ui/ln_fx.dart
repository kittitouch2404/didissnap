import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'gfx.dart';

/// Didi Launcher · ลูกเล่นเกจ / ช่องค่า (วาดทับเกจทุกแบบ ไม่ต้องแก้ทีละแบบ)

/// รูปทรงของเกจแต่ละแบบ: จุดกลาง · รัศมีวงไฟ · มุมเริ่ม/กวาด (องศา) · มีเข็มไหม
/// แบบ 2 (แท่ง LED) / 3 (ตัวเลข + ไฟเปลี่ยนเกียร์) ไม่ใช่วงกลม → null
({Offset c, double r, double a0, double sw, bool needle})? lnGaugeGeom(int style, Size z) {
  if (style == 2 || style == 3) return null;
  final side = math.min(z.width, z.height);
  final c = style <= 1 ? Offset(z.width / 2, z.height / 2 + z.height * 0.024) : Offset(z.width / 2, z.height / 2);
  return (c: c, r: side * 0.485, a0: style == 6 ? 150.0 : 135.0, sw: style == 6 ? 240.0 : 270.0, needle: style != 0);
}

class LnGaugeFxPainter extends CustomPainter {
  LnGaugeFxPainter({
    required this.style,
    required this.f,
    required this.rf,
    required this.shift,
    required this.peak,
    required this.peakAlpha,
    required this.trailLo,
    required this.trailHi,
    required this.peakText,
    required this.gear,
    required this.blink,
  });
  final int style;
  final double f, rf, peak, peakAlpha, trailLo, trailHi;
  final bool shift, blink;
  final String peakText, gear; // peakText = ป้าย MAX (เกจที่ไม่ใช่วงกลม) · gear = เกียร์ (โชว์มุมบนสำหรับเกจที่ไม่มีช่องกลาง)

  @override
  void paint(Canvas cv, Size z) {
    final g = lnGaugeGeom(style, z);
    final side = math.min(z.width, z.height);
    final red = rf <= 0 ? 1.0 : rf;
    if (g != null) {
      double ang(double t) => (g.a0 + g.sw * t.clamp(0.0, 1.0)) * math.pi / 180;
      final rect = Rect.fromCircle(center: g.c, radius: g.r);
      // หางเข็มเรืองแสง (ใต้วงไฟ)
      if (g.needle && trailHi - trailLo > 0.012) {
        final p = Path()
          ..moveTo(g.c.dx, g.c.dy)
          ..arcTo(Rect.fromCircle(center: g.c, radius: g.r * 0.86), ang(trailLo), ang(trailHi) - ang(trailLo), false)
          ..close();
        cv.drawPath(
            p,
            Paint()
              ..shader = RadialGradient(colors: const [Color(0x00FF8A3C), Color(0x55FF8A3C)], stops: const [0.25, 1])
                  .createShader(Rect.fromCircle(center: g.c, radius: g.r * 0.86)));
      }
      // วงไฟเปลี่ยนเกียร์
      if (shift) {
        const n = 36;
        final w = side * 0.024;
        final flash = f >= red && blink;
        for (var i = 0; i < n; i++) {
          final t0 = i / n, t1 = (i + 1) / n;
          final lit = t0 < f;
          final col = flash
              ? const Color(0xFFFF3B3B)
              : t0 >= red
                  ? const Color(0xFFFF2A2A)
                  : t0 >= red * 0.75
                      ? const Color(0xFFFFB000)
                      : const Color(0xFF2BD96B);
          final a = ang(t0) + 0.018, b = ang(t1) - 0.018;
          if ((lit || flash) && !glowOff) {
            cv.drawArc(rect, a, b - a, false, Paint()
              ..color = col.withValues(alpha: 0.55)
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * 2
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
          }
          cv.drawArc(rect, a, b - a, false, Paint()
            ..color = lit || flash ? col : const Color(0x14FFFFFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = w);
        }
      }
      // ขีดค่าสูงสุดค้าง
      if (peakAlpha > 0 && peak > 0.02) {
        final a = ang(peak), o = Offset(math.cos(a), math.sin(a));
        final col = const Color(0xFFFFD23A).withValues(alpha: peakAlpha);
        if (!glowOff) cv.drawLine(g.c + o * (g.r * 0.80), g.c + o * (g.r + side * 0.012), Paint()
          ..color = col.withValues(alpha: peakAlpha * 0.6)
          ..strokeWidth = side * 0.022
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
        cv.drawLine(g.c + o * (g.r * 0.80), g.c + o * (g.r + side * 0.012), Paint()
          ..color = col
          ..strokeWidth = side * 0.011
          ..strokeCap = StrokeCap.round);
      }
    } else if (peakAlpha > 0 && peakText.isNotEmpty) {
      _txt(cv, 'MAX $peakText', Offset(z.width - 4, 2), side * 0.05, const Color(0xFFFFD23A).withValues(alpha: peakAlpha), right: true);
    }
    // เกียร์ (เกจที่ไม่มีช่องกลาง): ป้ายมุมซ้ายบน
    if (gear.isNotEmpty) {
      final s = side * 0.11;
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(2, 2, s * 1.25, s * 1.25), Radius.circular(s * 0.25));
      cv.drawRRect(r, Paint()..color = const Color(0xCC0B1020));
      cv.drawRRect(r, Paint()
        ..color = f >= red ? const Color(0xFFFF3B3B) : const Color(0x66FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
      _txt(cv, gear, r.center - Offset(0, s * 0.55), s, f >= red ? const Color(0xFFFF5A5A) : Colors.white, center: true);
    }
  }

  void _txt(Canvas cv, String s, Offset at, double size, Color col, {bool right = false, bool center = false}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontSize: size, color: col, fontWeight: FontWeight.w700, fontFamily: 'RussoOne')),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(cv, right ? at - Offset(tp.width, 0) : center ? at - Offset(tp.width / 2, 0) : at);
  }

  @override
  bool shouldRepaint(LnGaugeFxPainter o) => true;
}

/// เส้นกราฟจาง ๆ หลังตัวเลข / กราฟใหญ่ตอนพลิกช่อง
class LnSparkPainter extends CustomPainter {
  LnSparkPainter(this.h, this.col, {this.big = false, this.lo = 0, this.hi = 1});
  final List<double> h;
  final Color col;
  final bool big;
  final double lo, hi; // ช่วงค่าของ metric (กันเส้นแกว่งแรงตอนค่านิ่ง)

  @override
  void paint(Canvas cv, Size z) {
    if (h.length < 2) return;
    var mn = h.reduce(math.min), mx = h.reduce(math.max);
    final minSpan = (hi - lo).abs() * 0.08;
    if (mx - mn < minSpan) {
      final m = (mx + mn) / 2;
      mn = m - minSpan / 2;
      mx = m + minSpan / 2;
    }
    final pad = big ? 6.0 : 2.0;
    double y(double v) => z.height - pad - (v - mn) / (mx - mn) * (z.height - pad * 2);
    final p = Path();
    for (var i = 0; i < h.length; i++) {
      final x = i / (h.length - 1) * z.width;
      i == 0 ? p.moveTo(x, y(h[i])) : p.lineTo(x, y(h[i]));
    }
    final fill = Path.from(p)
      ..lineTo(z.width, z.height)
      ..lineTo(0, z.height)
      ..close();
    cv.drawPath(fill, Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [col.withValues(alpha: big ? 0.35 : 0.22), col.withValues(alpha: 0)])
          .createShader(Offset.zero & z));
    cv.drawPath(p, Paint()
      ..color = col.withValues(alpha: big ? 0.95 : 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = big ? 2.5 : 1.8
      ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(LnSparkPainter o) => true;
}

/// ตัวเลขหมุนแบบมาตรวัด: เฉพาะหลักที่เปลี่ยนเลื่อนขึ้น/ลง
/// ตัวหนังสือมีขอบดำจริง (เส้นขอบรอบตัวอักษร ไม่ใช่เงา) · stroke 0 = ตัวหนังสือธรรมดา
///  ใช้กับช่องค่าที่มีรูป / GIF ด้านหลัง ให้อ่านออกบนรูปสีสด
class LnOutlineText extends StatelessWidget {
  const LnOutlineText(this.text, this.style, {super.key, this.stroke = 0, this.maxLines, this.overflow});
  final String text;
  final TextStyle style;
  final double stroke;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    if (stroke <= 0) return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF000000);
    return Stack(children: [
      Text(text, style: style.copyWith(foreground: edge), maxLines: maxLines, overflow: overflow),
      Text(text, style: style.copyWith(shadows: const []), maxLines: maxLines, overflow: overflow),
    ]);
  }
}

/// ตัดเฉพาะบน-ล่าง (ให้ตัวเลขเลื่อนขึ้นลง) · ซ้าย-ขวาเผื่อไว้ให้ขอบดำไม่โดนตัด
class _VClip extends CustomClipper<Rect> {
  const _VClip(this.pad);
  final double pad;
  @override
  Rect getClip(Size size) => Rect.fromLTRB(-pad, 0, size.width + pad, size.height);
  @override
  bool shouldReclip(_VClip o) => o.pad != pad;
}

class LnRollText extends StatelessWidget {
  const LnRollText(this.text, this.style, {super.key, this.stroke = 0});
  final String text;
  final TextStyle style;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    final chars = text.split('');
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < chars.length; i++)
        ClipRect(
          clipper: _VClip(stroke + 2),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (w, a) => SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, 0.9), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
              child: FadeTransition(opacity: a, child: w),
            ),
            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.center, children: [...prev, if (cur != null) cur]),
            child: LnOutlineText(chars[i], style, stroke: stroke, key: ValueKey<String>('${chars.length - i}:${chars[i]}')),
          ),
        ),
    ]);
  }
}
