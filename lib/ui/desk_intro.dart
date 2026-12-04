// หน้าเปิดโปรแกรม Windows: โลโก้ Didislivelog OBD2 (แบบ C · ฟอนต์ Teko · ลูกเล่น Telemetry · ไม่มีเสียง)
//  เส้นกราฟ log วิ่งผ่านจอ → ยืดเป็นเส้นเหลือง → ชื่อชัดขึ้น → OBD2 → กริด/เครดิตขึ้น → เข้าหน้าปัดเอง
//  คลิก / กดปุ่มใดก็ได้ = ข้าม
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/updater.dart' show kVersion;

class DeskIntro extends StatefulWidget {
  const DeskIntro({super.key, required this.next});
  final Widget Function() next;
  @override
  State<DeskIntro> createState() => _DeskIntroState();
}

class _DeskIntroState extends State<DeskIntro> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3000));
  final FocusNode _f = FocusNode();
  bool _gone = false;
  late final List<double> _trace = _mkTrace();

  static List<double> _mkTrace() {
    final r = math.Random(7);
    return [for (var i = 0; i <= 80; i++) (math.sin(i / 4.4).abs() * 60 * (1 - i / 88)) + r.nextDouble() * 14];
  }

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(_go);
  }

  void _go() {
    if (_gone || !mounted) return;
    _gone = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      pageBuilder: (_, __, ___) => widget.next(),
      transitionDuration: const Duration(milliseconds: 350),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardListener(
      focusNode: _f,
      autofocus: true,
      onKeyEvent: (e) {
        if (e is KeyDownEvent) _go();
      },
      child: GestureDetector(
        onTap: _go,
        child: ColoredBox(
          color: const Color(0xFF0A0A0A),
          child: Center(
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, __) => CustomPaint(painter: _IntroPainter(_c.value * 3000, _trace), size: Size.infinite),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IntroPainter extends CustomPainter {
  _IntroPainter(this.ms, this.trace);
  final double ms; // เวลาที่ผ่านไป (ms)
  final List<double> trace;

  static const _yel = Color(0xFFFFD200), _txt = Color(0xFFEDEDED);

  /// 0..1 ของช่วงเวลา a→b (ms) แบบนุ่ม
  double _p(double a, double b) {
    final t = ((ms - a) / (b - a)).clamp(0.0, 1.0);
    return 1 - math.pow(1 - t, 3).toDouble();
  }

  void _text(Canvas c, String t, Offset at, double size, Color col,
      {String font = 'Teko', double sp = 0, TextAlign al = TextAlign.center, double blur = 0, double op = 1}) {
    if (op <= 0) return;
    final tp = TextPainter(
      text: TextSpan(
          text: t,
          style: TextStyle(
            fontFamily: font,
            fontSize: size,
            letterSpacing: sp,
            height: 1,
            foreground: Paint()
              ..color = col.withValues(alpha: op)
              ..maskFilter = blur > 0.2 ? MaskFilter.blur(BlurStyle.normal, blur) : null,
          )),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (al) { TextAlign.center => tp.width / 2, TextAlign.right => tp.width, _ => 0.0 };
    tp.paint(c, Offset(at.dx - dx, at.dy - tp.height));
  }

  @override
  void paint(Canvas c, Size size) {
    // วาดในพิกัด 1280×720 แล้วย่อ/ขยายให้พอดีจอ
    c.save();
    c.scale(size.width / 1280, size.height / 720);
    c.drawRect(const Rect.fromLTWH(0, 0, 1280, 720), Paint()..color = const Color(0xFF0A0A0A));

    // 1) เส้นกราฟ log วิ่งผ่านจอ (0-900 ms) แล้วจางหาย (1000-1300)
    final pt = _p(100, 1000), fadeTrace = 1 - _p(1000, 1300);
    if (fadeTrace > 0) {
      final path = Path();
      final n = (trace.length * pt).ceil().clamp(1, trace.length);
      for (var i = 0; i < n; i++) {
        final x = i * 16.0, y = 470 - trace[i];
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      c.drawPath(
          path,
          Paint()
            ..color = _yel.withValues(alpha: fadeTrace)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeJoin = StrokeJoin.round);
    }

    // 2) เส้นเหลืองยืดออกจากกลาง (1000-1400)
    final lp = _p(1000, 1400);
    if (lp > 0) {
      final half = 420 * lp;
      c.drawLine(Offset(640 - half, 470), Offset(640 + half, 470), Paint()
        ..color = _yel
        ..strokeWidth = 2);
    }

    // 3) ชื่อชัดขึ้นจากเบลอ (1200-1800)
    final tp = _p(1200, 1800);
    _text(c, 'DIDISLIVELOG', const Offset(640, 368), 132, _txt, sp: 8, blur: (1 - tp) * 10, op: tp);

    // 4) ป้าย OBD2 (1600-1850)
    final op = _p(1600, 1850);
    if (op > 0) {
      c.drawRect(const Rect.fromLTWH(590, 385, 100, 36), Paint()..color = _yel.withValues(alpha: op));
      _text(c, 'OBD2', const Offset(640, 418), 30, const Color(0xFF0A0A0A), sp: 3, op: op);
    }

    // 5) กริด มุมจอ เครดิต (1700-2300)
    final gp = _p(1700, 2100);
    if (gp > 0) {
      final g = Paint()..color = const Color(0xFF181818).withValues(alpha: gp);
      c.drawLine(const Offset(0, 180), const Offset(1280, 180), g);
      c.drawLine(const Offset(0, 540), const Offset(1280, 540), g);
      c.drawLine(const Offset(200, 0), const Offset(200, 720), g);
      c.drawLine(const Offset(1080, 0), const Offset(1080, 720), g);
      _text(c, 'LIVE DATA ACQUISITION', const Offset(220, 212), 14, const Color(0xFF5A5A5A),
          font: 'Michroma', sp: 4, al: TextAlign.left, op: gp);
      _text(c, kVersion, const Offset(1060, 212), 14, const Color(0xFF5A5A5A), font: 'Michroma', sp: 4, al: TextAlign.right, op: gp);
    }
    const credits = [('BY', 220.0, false), ('DIDISSNAP', 400.0, true), ('×', 520.0, false), ('ALONEPERFS', 640.0, true), ('×', 760.0, false), ('NTUNED', 880.0, true)];
    for (var k = 0; k < credits.length; k++) {
      final (t, x, name) = credits[k];
      final cp = _p(1800 + k * 90, 2100 + k * 90);
      final col = t == '×' ? _yel : (name ? _txt : const Color(0xFF8C8C8C));
      _text(c, t, Offset(x, 515 + (1 - cp) * 8), t == 'BY' ? 22 : 28, col,
          sp: 3, al: t == 'BY' ? TextAlign.left : TextAlign.center, op: cp);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_IntroPainter o) => o.ms != ms;
}
