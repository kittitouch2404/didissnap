import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/log_run.dart' show kExtra;
import '../data/services.dart' show kGMetrics;
import '../settings.dart';

/// สีประจำค่า — ใช้ร่วมกันทุกหน้า (กราฟสด · ดู log · Live data) · ตั้งสีเองได้ (เก็บใน settings.logColors)
const _byName = <String, int>{
  'RPM': 0xFFFF7A00,
  'SPEED': 0xFF20D4FF,
  'TPS': 0xFF3DFF6E,
  'LOAD': 0xFF9CFF3D,
  'AFR': 0xFFFF3D8B,
  'BOOST': 0xFFB05CFF,
  'AIRFLOW': 0xFF9BE7FF,
  'COOLANT': 0xFF3D8BFF,
  'IAT': 0xFFE0E040,
  'VOLT': 0xFFFFD200,
  'TIMING': 0xFFFF5A5A,
  'F.TRIM': 0xFFFF7AE0,
  'OIL': 0xFFFFA53D,
  'LAMBDA': 0xFFFF6B9E,
  'FUEL L/h': 0xFF2EC4B6,
  'FUEL km/L': 0xFF8BD346,
  'CVT RATIO': 0xFF7A7AFF,
  'CVT TEMP': 0xFFFF6B4A,
  // ค่าจากไฟล์ log (Hondata ฯลฯ)
  'MAP': 0xFFB78CFF,
  'KNOCK': 0xFFFF3D3D,
  'INJ': 0xFF2EC4B6,
  'DUTY': 0xFF20B2AA,
  'AFRT': 0xFF6E9BFF,
  'AFRERR': 0xFFFFFFFF,
};

const _spare = [0xFF9BE7FF, 0xFFFFD200, 0xFF3DFF6E, 0xFFFF7AE0, 0xFFB05CFF, 0xFF20D4FF];

String _nameOf(int m) => m >= 0 ? (m < kGMetrics.length ? kGMetrics[m].name : '') : (-1 - m < kExtra.length ? kExtra[-1 - m].$1 : '');

/// m: ดัชนีค่า (≥ 0 = kGMetrics · ลบ = ค่าจากไฟล์ log)
Color metricColor(int m, AppSettings s) {
  final c = s.logColors[m];
  if (c != null) return Color(c);
  final d = _byName[_nameOf(m)];
  return Color(d ?? _spare[m.abs() % _spare.length]);
}

const _swatches = [
  0xFF3D8BFF, 0xFF20D4FF, 0xFF9BE7FF, 0xFF3DFF6E, 0xFF9CFF3D, 0xFFE0E040, 0xFFFFD200, 0xFFFF7A00,
  0xFFFF6B4A, 0xFFFF3D3D, 0xFFFF3D8B, 0xFFFF7AE0, 0xFFB05CFF, 0xFF7A7AFF, 0xFFFFFFFF, 0xFFA0A0A0,
];

/// หน้าต่างเลือกสี · คืน ARGB · -1 = ปุ่มรีเซ็ต · null = ยกเลิก
Future<int?> pickColorDialog(BuildContext context, String title, int cur, String resetLabel) => showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 300,
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            for (final c in _swatches)
              InkWell(
                onTap: () => Navigator.pop(ctx, c),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: cur == c ? const Color(0xFFFFA53D) : Colors.black26, width: 3),
                  ),
                ),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, -1), child: Text(resetLabel)),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
        ],
      ),
    );

/// เลือกสีของค่า (ใช้ร่วมทุกหน้า) · "สีอัตโนมัติ" = กลับเป็นสีประจำค่า
Future<void> pickMetricColor(BuildContext context, int m, AppSettings s, String label) async {
  final v = await pickColorDialog(context, 'สีเส้น $label', metricColor(m, s).toARGB32(), 'สีอัตโนมัติ');
  if (v == null) return;
  s.setLogColor(m, v == -1 ? null : v);
}
