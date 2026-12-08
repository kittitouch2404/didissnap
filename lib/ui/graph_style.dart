import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../settings.dart';

/// Smooth (ค่าเฉลี่ยเคลื่อนที่): จำนวนจุดต่อระดับ
const kSmoothWin = [1, 3, 7, 15];
const kSmoothName = ['ปิด', 'เบา', 'กลาง', 'มาก'];

int smoothWin(AppSettings s) => kSmoothWin[s.graphSmooth.clamp(0, kSmoothWin.length - 1)];
double lineW(AppSettings s) => s.graphLineW10 / 10;
double cursorW(AppSettings s) => s.graphCursorW10 / 10;

/// ปุ่มตั้งกราฟ: Smooth · ความหนาเส้น · ความหนาเส้นเหลือง (ใช้ร่วมทุกกราฟ)
class GraphStyleButton extends StatelessWidget {
  const GraphStyleButton({super.key, required this.s, this.compact = false});
  final AppSettings s;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      constraints: const BoxConstraints(maxWidth: 520),
      tooltip: tr('Smooth / ความหนาเส้น'),
      icon: Icon(Icons.tune, size: compact ? 20 : 24, color: s.graphSmooth > 0 ? const Color(0xFFFFD200) : Colors.white70),
      itemBuilder: (_) => [
        const PopupMenuItem(enabled: false, height: 28, child: Text('Smooth / Filter (เส้นไม่ยึกยัก)', style: TextStyle(fontSize: 12))),
        for (var i = 0; i < kSmoothWin.length; i++)
          CheckedPopupMenuItem(value: 's$i', checked: s.graphSmooth == i, child: Text(kSmoothName[i])),
        const PopupMenuDivider(),
        const PopupMenuItem(enabled: false, height: 28, child: Text('ความหนาเส้นกราฟ', style: TextStyle(fontSize: 12))),
        for (final w in const [10, 15, 20, 30])
          CheckedPopupMenuItem(value: 'w$w', checked: s.graphLineW10 == w, child: Text((w / 10).toStringAsFixed(1))),
        const PopupMenuDivider(),
        const PopupMenuItem(enabled: false, height: 28, child: Text('ความหนาเส้นเหลือง', style: TextStyle(fontSize: 12))),
        for (final w in const [10, 20, 30, 40])
          CheckedPopupMenuItem(value: 'c$w', checked: s.graphCursorW10 == w, child: Text((w / 10).toStringAsFixed(1))),
      ],
      onSelected: (v) {
        final n = int.parse(v.substring(1));
        switch (v[0]) {
          case 's':
            s.graphSmooth = n;
          case 'w':
            s.graphLineW10 = n;
          case 'c':
            s.graphCursorW10 = n;
        }
      },
    );
  }
}

/// ค่าเฉลี่ยเคลื่อนที่ (เฉพาะช่วง i0..i1) · NaN คงเป็น NaN
List<double> smoothRange(List<double> v, int i0, int i1, int win) {
  if (win <= 1) return v;
  final out = List<double>.filled(v.length, double.nan);
  final h = win ~/ 2;
  for (var i = i0 < 0 ? 0 : i0; i < i1 && i < v.length; i++) {
    if (v[i].isNaN) continue;
    var sum = 0.0, n = 0;
    final a = i - h < 0 ? 0 : i - h, b = i + h >= v.length ? v.length - 1 : i + h;
    for (var k = a; k <= b; k++) {
      final x = v[k];
      if (x.isNaN) continue;
      sum += x;
      n++;
    }
    out[i] = n == 0 ? double.nan : sum / n;
  }
  return out;
}
