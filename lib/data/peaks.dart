import 'package:flutter/foundation.dart';

import '../settings.dart';
import 'car_data.dart';
import 'services.dart';

/// ค่าสูงสุด / ต่ำสุดตั้งแต่กดล้าง (ปุ่ม PEAK บนคอม) — เก็บ 10 ครั้ง/วินาที เฉพาะตอนต่อรถอยู่
class PeakTracker extends ChangeNotifier {
  /// ค่าที่โชว์ (ชื่อใน kGMetrics)
  static const shown = ['RPM', 'SPEED', 'TPS', 'LOAD', 'AFR', 'BOOST', 'TIMING', 'AIRFLOW', 'COOLANT', 'IAT', 'VOLT', 'HP (ประมาณ)'];

  final Map<int, (double, double)> hl = {}; // index ใน kGMetrics -> (ต่ำสุด, สูงสุด)
  DateTime since = DateTime.now();
  int _n = 0;

  void tick(CarData d, AppSettings s) {
    for (var i = 0; i < kGMetrics.length; i++) {
      final m = kGMetrics[i];
      if (!shown.contains(m.name)) continue;
      final v = gVal(m, d, s); // หน่วยที่โชว์
      if (v == null || v.isNaN) continue;
      if (m.name == 'RPM' && v < 300) continue;   // ดับเครื่อง ไม่นับเป็นต่ำสุด
      final o = hl[i];
      hl[i] = o == null ? (v, v) : (v < o.$1 ? v : o.$1, v > o.$2 ? v : o.$2);
    }
    if (++_n % 5 == 0) notifyListeners();   // อัปเดตหน้าจอ 2 ครั้ง/วินาที
  }

  void reset() {
    hl.clear();
    since = DateTime.now();
    notifyListeners();
  }
}
