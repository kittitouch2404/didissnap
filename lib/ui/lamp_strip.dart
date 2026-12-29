import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/car_lamps.dart';
import '../data/hub.dart';
import '../data/mono.dart';

// ไฟเลี้ยว / ไฟหน้า ของรถ บนหน้าเกจและหน้าหลัก Launcher · ดับหมด = ไม่โชว์อะไร (ไม่บังหน้าเกจ)
const _green = Color(0xFF2EE66B), _blue = Color(0xFF3E8BFF), _red = Color(0xFFFF3B3B), _white = Color(0xFFF2F2F2);

Color lampColor(Lamp l) => switch (l) {
      Lamp.high => _blue,
      Lamp.hand || Lamp.door => _red,
      Lamp.reverse => _white,
      _ => _green,
    };

/// สัญลักษณ์ 1 ดวง
class LampIcon extends StatelessWidget {
  const LampIcon(this.lamp, {super.key, this.size = 28, this.on = true});
  final Lamp lamp;
  final double size;
  final bool on;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: LampPainter(lamp, on ? lampColor(lamp) : const Color(0x33FFFFFF), glow: on));
}

class LampPainter extends CustomPainter {
  const LampPainter(this.lamp, this.color, {this.glow = false});
  final Lamp lamp;
  final Color color;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    if (glow) canvas.drawCircle(const Offset(12, 12), 9, Paint()..color = color.withValues(alpha: 0.28)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    final f = Paint()..color = color;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // โคมครึ่งวงรี หันไปทางขวา (d = 1) / ซ้าย (d = -1) · x = ขอบเรียบ
    void lens(double x, double w, double h, double d) {
      final path = Path()
        ..moveTo(x, 12 - h)
        ..cubicTo(x + d * w * 1.3, 12 - h, x + d * w * 1.3, 12 + h, x, 12 + h)
        ..close();
      canvas.drawPath(path, p);
    }

    void text(String t, double sz) {
      final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(color: color, fontSize: sz, fontWeight: FontWeight.w900, height: 1)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(12 - tp.width / 2, 12 - tp.height / 2));
    }

    switch (lamp) {
      case Lamp.left || Lamp.right:
        if (lamp == Lamp.right) {
          canvas.translate(24, 0);
          canvas.scale(-1, 1);
        }
        canvas.drawPath(
            Path()
              ..moveTo(1.5, 12)
              ..lineTo(12, 3)
              ..lineTo(12, 8)
              ..lineTo(22.5, 8)
              ..lineTo(22.5, 16)
              ..lineTo(12, 16)
              ..lineTo(12, 21)
              ..close(),
            f);
      case Lamp.low || Lamp.high:
        lens(12.5, 7.6, 7, 1);
        for (var i = 0; i < 4; i++) {
          final y = 5.6 + i * 4.0;
          final dy = lamp == Lamp.low ? 2.2 : 0.0;
          canvas.drawLine(Offset(9.6, y + (lamp == Lamp.low ? -0.8 : 0.3)), Offset(2.2, y + dy + (lamp == Lamp.low ? 0 : 0.3)), p);
        }
      case Lamp.park:
        for (final d in const [-1.0, 1.0]) {
          final x = 12 + d * 1.4;
          lens(x, 4.6, 4.6, d);
          for (final a in const [-0.6, 0.0, 0.6]) {
            final c = Offset(x, 12), v = Offset(d * math.cos(a), math.sin(a));
            canvas.drawLine(c + v * 7.4, c + v * 9.6, p);
          }
        }
      case Lamp.hand:
        canvas.drawCircle(const Offset(12, 12), 6.4, p);
        canvas.drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 10), 2.5, 1.28, false, p);
        canvas.drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 10), -0.64, 1.28, false, p);
        text('P', 9);
      case Lamp.reverse:
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(3.5, 3.5, 20.5, 20.5), const Radius.circular(4)), p);
        text('R', 13);
      case Lamp.door:
        // รถมองจากบน เปิดประตูขวา (คนขับรถไทย)
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(6, 2.5, 16, 21.5), const Radius.circular(4)), p);
        canvas.drawLine(const Offset(8.5, 8), const Offset(13.5, 8), p);
        canvas.drawLine(const Offset(16, 9), const Offset(21.5, 14), p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LampPainter o) => o.lamp != lamp || o.color != color || o.glow != glow;
}

/// ตัวจับสถานะไฟ: สร้างใหม่เฉพาะตอนดวงที่ติดเปลี่ยน (ไม่กินเครื่อง)
class LampWatch extends StatefulWidget {
  const LampWatch({super.key, required this.hub, required this.builder});
  final DataHub hub;

  /// lit = ดวงที่ต้องสว่างตอนนี้ (ไฟเลี้ยวกะพริบให้แล้ว) · turn = ไฟเลี้ยวที่เปิดอยู่ (รวมจังหวะดับ)
  final Widget Function(BuildContext context, Set<Lamp> lit, Set<Lamp> turn) builder;
  @override
  State<LampWatch> createState() => _LampWatchState();
}

class _LampWatchState extends State<LampWatch> {
  Timer? _t;
  Set<Lamp> _lit = const {}, _turn = const {};
  DateTime? _t0;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 60), (_) => _tick());
  }

  void _tick() {
    final h = widget.hub;
    if (!h.lamps.enabled) {
      if (_lit.isNotEmpty || _turn.isNotEmpty) setState(() => _lit = _turn = const {});
      return;
    }
    final hide = h.settings.lampHide;
    final on = h.lamps.lit..removeWhere((l) => hide.contains(l.name));
    final turn = on.intersection(const {Lamp.left, Lamp.right});
    if (turn.isEmpty) {
      _t0 = null;
    } else {
      final t0 = _t0 ??= mono();
      if (mono().difference(t0).inMilliseconds % 700 >= 380) on.removeAll(turn); // ~85 ครั้ง/นาที เท่าไฟเลี้ยวทั่วไป
    }
    if (on.length == _lit.length && on.containsAll(_lit) && turn.length == _turn.length && turn.containsAll(_turn)) return;
    setState(() {
      _lit = on;
      _turn = turn;
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _lit, _turn);
}

/// แถบไฟ: ◀  (หรี่ ต่ำ สูง เบรกมือ ถอย ประตู)  ▶
class LampStrip extends StatelessWidget {
  const LampStrip({super.key, required this.hub, this.size, this.plate = true});
  final DataHub hub;
  final double? size;

  /// แผ่นดำรองหลัง (หน้าเกจพื้นสว่างก็ยังอ่านออก)
  final bool plate;

  @override
  Widget build(BuildContext context) => LampWatch(
        hub: hub,
        builder: (_, lit, turn) {
          final mid = [for (final l in Lamp.values) if (l != Lamp.left && l != Lamp.right && lit.contains(l)) l];
          if (mid.isEmpty && turn.isEmpty) return const SizedBox.shrink();
          final sz = size ?? const [24.0, 34.0, 48.0][hub.settings.lampSize];
          // ที่ของลูกศรจองไว้ทั้งสองข้าง ไอคอนกลางไม่ขยับตอนเปิดไฟเลี้ยว
          Widget arrow(Lamp l) => SizedBox.square(dimension: sz, child: turn.contains(l) ? LampIcon(l, size: sz, on: lit.contains(l)) : null);
          final row = Row(mainAxisSize: MainAxisSize.min, children: [
            arrow(Lamp.left),
            for (final l in mid) Padding(padding: EdgeInsets.only(left: sz * 0.35), child: LampIcon(l, size: sz)),
            SizedBox(width: sz * 0.35),
            arrow(Lamp.right),
          ]);
          if (!plate) return row;
          return Container(
            padding: EdgeInsets.symmetric(horizontal: sz * 0.35, vertical: sz * 0.14),
            decoration: BoxDecoration(color: const Color(0xE0000000), borderRadius: BorderRadius.circular(sz)),
            child: row,
          );
        },
      );
}

/// ลูกศรไฟเลี้ยวใหญ่ที่ขอบจอซ้าย / ขวา (เลือกเปิดได้)
class LampBigArrows extends StatelessWidget {
  const LampBigArrows({super.key, required this.hub});
  final DataHub hub;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: LampWatch(
          hub: hub,
          builder: (context, lit, _) {
            if (!hub.settings.lampBig) return const SizedBox.shrink();
            final sz = (MediaQuery.sizeOf(context).shortestSide * 0.2).clamp(56.0, 160.0);
            return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (final l in const [Lamp.left, Lamp.right])
                Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: SizedBox.square(dimension: sz, child: lit.contains(l) ? LampIcon(l, size: sz) : null)),
            ]);
          },
        ),
      );
}
