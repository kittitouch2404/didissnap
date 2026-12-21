import 'package:flutter/material.dart';

import 'gfx.dart';

/// ข้อความยาวเกินช่อง (เช่นชื่อเพลง): ค้างต้นข้อความ 1.5 วิ → เลื่อนไปจนเห็นท้าย → ค้าง 1.5 วิ → เลื่อนกลับ
/// สั้นพอดีช่อง = นิ่ง · โหมดประหยัดกราฟิก = ไม่เลื่อน (ตัดท้ายเป็น …)
class MarqueeText extends StatefulWidget {
  const MarqueeText(this.text, {super.key, required this.style, this.speed = 45});

  final String text;
  final TextStyle style;

  /// ความเร็วเลื่อน (px/วินาที)
  final double speed;

  @override
  State<MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<MarqueeText> with SingleTickerProviderStateMixin {
  static const _pauseMs = 1500;
  late final AnimationController _c = AnimationController(vsync: this);
  double _over = 0; // ข้อความยาวเกินช่องกี่ px
  int _moveMs = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _setup(double over, bool lite) {
    final want = lite ? 0.0 : over;
    if ((want - _over).abs() < 0.5) return;
    _over = want;
    if (want <= 0) {
      _c.stop();
      _c.value = 0;
      return;
    }
    _moveMs = (want / widget.speed * 1000).round().clamp(300, 60000);
    _c.duration = Duration(milliseconds: 2 * _pauseMs + 2 * _moveMs);
    _c.repeat();
  }

  double _offset() {
    if (_over <= 0) return 0;
    final total = 2 * _pauseMs + 2 * _moveMs;
    final t = _c.value * total;
    if (t < _pauseMs) return 0;
    if (t < _pauseMs + _moveMs) return _over * (t - _pauseMs) / _moveMs;
    if (t < 2 * _pauseMs + _moveMs) return _over;
    return _over * (1 - (t - 2 * _pauseMs - _moveMs) / _moveMs);
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, box) {
      final tp = TextPainter(
        text: TextSpan(text: widget.text, style: widget.style),
        maxLines: 1,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final w = tp.width, h = tp.height;
      tp.dispose();
      final over = box.maxWidth.isFinite ? w - box.maxWidth : 0.0;
      final lite = gfxLite.value;
      if ((((lite ? 0.0 : over) - _over).abs() >= 0.5)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _setup(over, gfxLite.value);
        });
      }
      if (over <= 0 || lite) {
        return Text(widget.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: widget.style);
      }
      return RepaintBoundary(
        child: SizedBox(
          height: h,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, child) => Transform.translate(offset: Offset(-_offset(), 0), child: child),
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                minWidth: 0,
                maxWidth: double.infinity,
                child: Text(widget.text, maxLines: 1, softWrap: false, style: widget.style),
              ),
            ),
          ),
        ),
      );
    });
  }
}
