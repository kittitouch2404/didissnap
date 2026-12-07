import 'dart:async';

import 'package:flutter/material.dart';

import '../data/hub.dart';
import '../settings.dart';
import 'live.dart';

/// สีให้เลือกของหน้าเตือน SHIFT (ชุดเดียวกับจอ 7B)
const kShiftPalette = <int>[
  0xFF00E040, 0xFFFF1A1A, 0xFFFFE000, 0xFFB8F000, 0xFFFF7A00,
  0xFF00B4FF, 0xFF1E50FF, 0xFFB040FF, 0xFFFFFFFF, 0xFF000000,
];

Color _pal(int i) => Color(kShiftPalette[(i < 0 || i >= kShiftPalette.length) ? 0 : i]);

/// ภาพหน้าเตือน: พื้นสี + SHIFT ตัวใหญ่ · กระพริบ = สลับพื้น 1 / พื้น 2
class ShiftVisual extends StatelessWidget {
  const ShiftVisual({super.key, required this.s, required this.phase});
  final AppSettings s;
  final bool phase;

  @override
  Widget build(BuildContext context) {
    final b = s.shiftFullBri.clamp(10, 100) / 100.0;
    Color dim(Color c) => Color.lerp(Colors.black, c, b)!;
    final bg = dim(_pal(phase ? s.shiftFullBg2 : s.shiftFullBg1));
    final tx = dim(_pal(s.shiftFullTx));
    return ColoredBox(
      color: bg,
      child: Center(
        child: FractionallySizedBox(
          widthFactor: 0.86,
          child: FittedBox(
            fit: BoxFit.contain,
            child: Text('SHIFT',
                style: TextStyle(
                    color: tx,
                    fontSize: 300,
                    fontWeight: FontWeight.w900,
                    fontFamily: s.alertFont.isEmpty ? null : s.alertFont,
                    fontStyle: s.alertFont.isEmpty ? FontStyle.italic : FontStyle.normal,
                    height: 1,
                    letterSpacing: 6)),
          ),
        ),
      ),
    );
  }
}

bool _flashPhase(AppSettings s) {
  final hz = s.shiftFullHz;
  if (hz <= 0) return false;
  final ms = DateTime.now().millisecondsSinceEpoch;
  return (ms * hz * 2 ~/ 1000) % 2 == 1;
}

/// หน้าเตือนเต็มจอบนหน้าปัด: รอบถึงที่ตั้ง → ขึ้น · ลดลง 150 รอบ → กลับหน้าเดิม (ไม่กินการแตะ ปัดหน้าได้ตามปกติ)
class ShiftAlert extends StatefulWidget {
  const ShiftAlert({super.key, required this.hub, required this.settings});
  final DataHub hub;
  final AppSettings settings;
  @override
  State<ShiftAlert> createState() => _ShiftAlertState();
}

class _ShiftAlertState extends State<ShiftAlert> {
  bool _on = false;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LiveBuilder(
        hub: widget.hub,
        builder: (context, f) {
          final s = widget.settings;
          final thr = s.shiftFullAt;
          final live = f.link == LinkState.connected;
          if (!s.shiftFullOn || !live) {
            _on = false;
          } else {
            _on = _on ? f.rpm >= thr - 150 : f.rpm >= thr;
          }
          if (!_on) return const SizedBox.shrink();
          return ShiftVisual(s: s, phase: _flashPhase(s));
        },
      ),
    );
  }
}

/// ดูตัวอย่างเต็มจอ (จากหน้าตั้งค่า) แตะ = ปิด · ปิดเองใน 2.5 วิ
Future<void> showShiftPreview(BuildContext context, AppSettings s) {
  return Navigator.of(context).push(PageRouteBuilder(
    opaque: true,
    transitionDuration: Duration.zero,
    pageBuilder: (ctx, _, __) => _ShiftPreview(s: s),
  ));
}

class _ShiftPreview extends StatefulWidget {
  const _ShiftPreview({required this.s});
  final AppSettings s;
  @override
  State<_ShiftPreview> createState() => _ShiftPreviewState();
}

class _ShiftPreviewState extends State<_ShiftPreview> {
  Timer? _t, _end;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 30), (_) {
      if (mounted) setState(() {});
    });
    _end = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _end?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).maybePop(),
        child: ShiftVisual(s: widget.s, phase: _flashPhase(widget.s)),
      );
}
