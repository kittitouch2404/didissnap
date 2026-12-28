import 'dart:async';
import 'mono.dart';
import 'app_dirs.dart';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../settings.dart';
import 'car_data.dart';
import 'dyno.dart';
import 'app_log.dart';
import 'native.dart';
import 'honda_db.dart';
import 'units.dart';

// ======================================================================
//  ค่าที่เลือกได้ในกราฟ / บันทึก CSV
// ======================================================================
class GMetric {
  const GMetric(this.name, this.unit, this.lo, this.hi, this.dec, this.get, {this.custom, this.honda});
  final String name, unit;
  final int? custom;

  /// ช่องค่า Honda แบบก้อน (0..23) — ชื่อ/หน่วยมาจากค่าที่เลือกในหน้าสแกน
  final int? honda;
  final double lo, hi;
  final int dec;
  final double? Function(CarData d, AppSettings s) get;
}

/// ค่าเพิ่มจากกล่องแต่ง: (ช่องใน DN_LINKX, ชื่อ, หน่วย, ต่ำ, สูง, ทศนิยม)
const kEcuX = [
    (0, 'ECU BOOST', 'kPa', -100.0, 250.0, 0), (1, 'ECU BARO', 'kPa', 80.0, 110.0, 1), (2, 'ECU INJ DUTY', '%', 0.0, 100.0, 1),
    (3, 'ECU ETHANOL', '%', 0.0, 100.0, 0), (4, 'ECU INJ PW', 'ms', 0.0, 20.0, 2), (5, 'ECU GEAR', '', 0.0, 6.0, 0),
    (6, 'ECU INJ TIMING', '°', 0.0, 720.0, 0), (7, 'ECU CAM IN 1', '°', -50.0, 50.0, 1), (8, 'ECU CAM IN 2', '°', -50.0, 50.0, 1),
    (9, 'ECU CAM EX 1', '°', -50.0, 50.0, 1), (10, 'ECU CAM EX 2', '°', -50.0, 50.0, 1), (29, 'ECU LAMBDA 1', 'λ', 0.6, 1.4, 3),
    (11, 'ECU LAMBDA 2', 'λ', 0.6, 1.4, 3), (30, 'ECU LAMBDA TARGET', 'λ', 0.6, 1.4, 3), (31, 'ECU BOOST TARGET', 'kPa', 0.0, 300.0, 0),
    (32, 'ECU FUEL TRIM', '%', -25.0, 25.0, 1), (14, 'ECU FUEL PRESS', 'kPa', 0.0, 600.0, 0), (15, 'ECU OIL PRESS', 'kPa', 0.0, 800.0, 0),
    (34, 'ECU WATER PRESS', 'kPa', 0.0, 300.0, 0), (33, 'ECU EGT MAX', '°C', 0.0, 1100.0, 0), (35, 'ECU TRANS TEMP', '°C', 20.0, 150.0, 0),
    (16, 'ECU WHEEL LF', 'km/h', 0.0, 300.0, 1), (17, 'ECU WHEEL LR', 'km/h', 0.0, 300.0, 1), (18, 'ECU WHEEL RF', 'km/h', 0.0, 300.0, 1),
    (19, 'ECU WHEEL RR', 'km/h', 0.0, 300.0, 1), (38, 'ECU SLIP', '%', 0.0, 100.0, 1), (36, 'ECU IGN CUT', '%', 0.0, 100.0, 0),
    (37, 'ECU FUEL CUT', '%', 0.0, 100.0, 0), (39, 'ECU FUEL FLOW', 'L/min', 0.0, 10.0, 2),
    (20, 'ECU KNOCK 1', '', 0.0, 1000.0, 0), (21, 'ECU KNOCK 2', '', 0.0, 1000.0, 0), (22, 'ECU KNOCK 3', '', 0.0, 1000.0, 0),
    (23, 'ECU KNOCK 4', '', 0.0, 1000.0, 0), (24, 'ECU KNOCK 5', '', 0.0, 1000.0, 0), (25, 'ECU KNOCK 6', '', 0.0, 1000.0, 0),
    (26, 'ECU KNOCK 7', '', 0.0, 1000.0, 0), (27, 'ECU KNOCK 8', '', 0.0, 1000.0, 0), (13, 'ECU FAULT', '', 0.0, 1000.0, 0),
    (12, 'ECU TRIG ERR', '', 0.0, 1000.0, 0),
];
final kEcuSlot = {for (final e in kEcuX) e.$2: e.$1};

final List<GMetric> kGMetrics = [
  GMetric('RPM', 'rpm', 0, 8000, 0, (d, s) => d.rpm),
  GMetric('SPEED', 'km/h', 0, 200, 0, (d, s) => d.speed),
  GMetric('TPS', '%', 0, 100, 0, (d, s) => d.tps),
  GMetric('LOAD', '%', 0, 100, 0, (d, s) => d.load),
  GMetric('AFR', '', 10, 20, 1, (d, s) => d.lambda == null ? null : d.lambda! * s.afrStoich10 / 10),
  GMetric('BOOST', 'bar', -1, 1, 2, (d, s) => d.map == null ? null : (d.map! - 101.3) / 100),
  GMetric('AIRFLOW', 'g/s', 0, 120, 1, (d, s) => d.maf),
  GMetric('COOLANT', '°C', 40, 130, 0, (d, s) => d.ect),
  GMetric('IAT', '°C', -10, 80, 0, (d, s) => d.iat),
  GMetric('VOLT', 'V', 11, 15, 1, (d, s) => d.volt),
  GMetric('TIMING', '°', -10, 50, 0, (d, s) => d.timing),
  GMetric('F.TRIM', '%', -25, 25, 1, (d, s) {
    final b = d.pidBytes[0x06];
    return b == null || b.isEmpty ? null : (b[0] - 128) * 100 / 128;
  }),
  GMetric('OIL', '°C', 40, 140, 0, (d, s) => d.oil),
  GMetric('FUEL L/h', 'L/h', 0, 20, 1, (d, s) => d.fuelLph),
  GMetric('FUEL km/L', 'km/L', 0, 30, 1, (d, s) {
    final l = d.fuelLph;
    return l == null || d.speed < 3 ? null : (d.speed / (l < 0.2 ? 0.2 : l)).clamp(0, 99.9).toDouble();
  }),
  GMetric('LAMBDA', '', 0.7, 1.3, 2, (d, s) => d.lambda),
  GMetric('CVT RATIO', '', 0.4, 2.6, 2, (d, s) {
    if (d.speed < 8 || d.rpm < 500) return null;
    final v = d.rpm / (d.speed * 1000 / 60 / 1.91 * 4.989);
    return v < 0.3 || v > 3.2 ? null : v;
  }),
  GMetric('CVT TEMP', '°C', 40, 120, 0, (d, s) =>
      d.cvtTemp != null && mono().difference(d.cvtAt).inSeconds < 5 ? d.cvtTemp : null),
  for (var k = 0; k < 4; k++)
    GMetric('CUSTOM ${k + 1}', '', 0, 100, 1, (d, s) => d.custNow(k), custom: k),
  // แรงม้าโดยประมาณจากอากาศเข้า (เบนซิน) — ไว้ดูแนวโน้ม ใช้หน้าไดโนถ้าจะวัดจริง
  GMetric('HP (ประมาณ)', 'PS', 0, 200, 0, (d, s) => DynoCfg.of(s).livePs(d.maf, d.map, d.rpm, d.iat)),
  // ค่า Honda แบบก้อน (ต่อท้ายสุด ไม่ให้ลำดับค่าเดิมเลื่อน)
  for (var k = 0; k < AppSettings.nHonda; k++)
    GMetric('HONDA ${k + 1}', '', 0, 100, 2, (d, s) {
      final sel = s.hondaSel;
      return k < sel.length ? HondaLive.value(sel[k]) : null;
    }, honda: k),
  // Wideband AFR ที่ต่อเข้า Superlink เอง (ต่อท้ายสุด ไม่ให้ลำดับค่าเดิมเลื่อน)
  GMetric('WB AFR', '', 10, 20, 2, (d, s) => d.wbAfr != null && mono().difference(d.wbAt).inSeconds < 3 ? d.wbAfr : null),
  // ---- กล่องแต่ง Link / MaxxECU / FuelTech (Superlink ฟังสตรีม) · ต่อท้ายเสมอ (ดัชนีเดิมไม่เลื่อน)
  for (final (k, n, u, lo, hi, dc) in kEcuX)
    GMetric(n, u, lo, hi, dc, (d, s) => d.lx(k)),
  // ---- ค่าเทอร์โบ / DI มาตรฐาน (ถามเองในลูปหลัก) · ต่อท้ายเสมอ
  for (final (n, u, lo, hi, dc) in kTurboStd)
    GMetric(n, u, lo, hi, dc, (d, s) => d.tv(n)),
  // ---- Custom PID 5-12 · ต่อท้ายเสมอ (ดัชนีเดิมไม่เลื่อน)
  for (var k = 4; k < AppSettings.nCustom; k++)
    GMetric('CUSTOM ${k + 1}', '', 0, 100, 1, (d, s) => d.custNow(k), custom: k),
];

/// ค่าเทอร์โบ / DI มาตรฐาน: (ชื่อ, หน่วย, ต่ำ, สูง, ทศนิยม) — ชื่อตรงกับ CarData.applyTurbo
const kTurboStd = [
  ('BOOST CMD', 'bar', -1.0, 2.0, 2),
  ('BOOST ACT', 'bar', -1.0, 2.0, 2),
  ('WG CMD', '%', 0.0, 100.0, 0),
  ('WG POS', '%', 0.0, 100.0, 0),
  ('RAIL PRESS', 'MPa', 0.0, 25.0, 1),
  ('RAIL ABS', 'MPa', 0.0, 25.0, 1),
  ('TURBO IN', 'kPa', 0.0, 255.0, 0),
  ('ETHANOL', '%', 0.0, 100.0, 0),
  ('TQ DEMAND', '%', 0.0, 100.0, 0),
  ('TQ ACTUAL', '%', 0.0, 100.0, 0),
];

AppSettings? _metricSettings;
void setMetricSettings(AppSettings s) => _metricSettings = s;
AppSettings? get metricSettings => _metricSettings;

/// ทศนิยมที่โชว์ (ช่อง Custom ใช้ค่าที่ตั้งไว้ เช่น INJ DUTY = 2)
int metricDec(GMetric m) {
  final k = m.custom, s = _metricSettings;
  final h = m.honda;
  if (h != null && s != null) {
    final sel = s.hondaSel;
    final g = h < sel.length ? HondaDb.byKey[sel[h]] : null;
    return g?.dec ?? m.dec;
  }
  if (k != null && s != null) {
    final c = s.customPid(k);
    if (c.valid) return c.dec.clamp(0, 4);
  }
  return m.dec;
}

/// ชื่อ / หน่วย / ช่วง ที่โชว์ (แปลงหน่วยตามที่ตั้งในหน้าหน่วยแล้ว) — ใช้แสดงผลเท่านั้น
///  ชื่อ = ชื่อที่ผู้ใช้ตั้งเอง (หน้าหน่วย → ชื่อที่โชว์ / หน้า Live data) ถ้ามี · มีผลทุกหน้าที่โชว์ค่า
(String, String, double, double) gInfo(GMetric m, AppSettings s) {
  final r = gInfoBase(m, s);
  final l = s.liveLabel(m.name).trim();
  return l.isEmpty ? r : (l, r.$2, r.$3, r.$4);
}

/// เหมือน gInfo แต่ไม่ใช้ชื่อที่ตั้งเอง (ชื่อเดิม: ส่งพิท / ค้นคอลัมน์ / ช่องใส่ชื่อ)
(String, String, double, double) gInfoBase(GMetric m, AppSettings s) {
  final r = gInfoRaw(m, s);
  final c = unitConv(m.name, r.$2, metricDec(m), s);
  if (c == null) return r;
  final a = c.raw(r.$3), b = c.raw(r.$4);
  return (r.$1, c.unit, a < b ? a : b, a < b ? b : a);
}

/// ค่าที่โชว์ (แปลงหน่วยแล้ว) · m.get = หน่วยเดิม (ใช้คำนวณ / บันทึก / ส่งพิท)
double? gVal(GMetric m, CarData d, AppSettings s) {
  final v = m.get(d, s);
  if (v == null) return null;
  final c = unitConv(m.name, gInfoRaw(m, s).$2, metricDec(m), s);
  return c == null ? v : c.raw(v);
}

/// ทศนิยมที่โชว์ (ตามหน่วยที่แปลง)
int gDec(GMetric m, AppSettings s) => unitConv(m.name, gInfoRaw(m, s).$2, metricDec(m), s)?.dec ?? metricDec(m);

/// ชื่อ / หน่วยเดิม (ไม่แปลง) — ใช้หัวไฟล์ log / คำนวณ
(String, String, double, double) gInfoRaw(GMetric m, AppSettings s) {
  final h = m.honda;
  if (h != null) {
    final sel = s.hondaSel;
    final g = h < sel.length ? HondaDb.byKey[sel[h]] : null;
    if (g == null) return (m.name, '', m.lo, m.hi);
    final (lo, hi) = g.range;
    return (g.label, g.unit, lo, hi);
  }
  final k = m.custom;
  if (k == null) return (m.name, m.unit, m.lo, m.hi);
  final c = s.customPid(k);
  return c.valid ? (c.label, c.unit, c.lo, c.hi) : (m.name, '', m.lo, m.hi);
}

/// ช่องนี้ใช้งานอยู่ไหม (ช่อง Custom / Honda ที่ยังไม่ได้ตั้ง = ซ่อน)
bool metricOn(GMetric m, AppSettings s) {
  if (m.custom != null) return s.customPid(m.custom!).valid;
  if (m.honda != null) return m.honda! < s.hondaSel.length && HondaDb.byKey.containsKey(s.hondaSel[m.honda!]);
  if (m.name == 'WB AFR') return CarData.wbSeen;
  if (kTurboStd.any((t) => t.$1 == m.name)) return CarData.turboSeen.contains(m.name); // โชว์เมื่อรถตอบจริง
  final es = kEcuSlot[m.name];
  if (es != null) return CarData.linkSeen && CarData.linkxSeen[es]; // โชว์เฉพาะค่าที่กล่องส่งมาจริง (สแกนเอง)
  return true;
}

// ======================================================================
//  ประวัติค่าย้อนหลัง (หน้ากราฟ) 10 ครั้ง/วินาที เก็บ 120 วินาที
// ======================================================================
class History {
  static const int hz = 20, keep = 600 * hz; // 20 จุด/วินาที เส้นกราฟไม่เป็นขั้นบันได · เก็บ 10 นาที (หน้า Live data เลื่อนย้อนดูได้)
  final List<List<double>> v = [for (final _ in kGMetrics) <double>[]];
  int n = 0; // จำนวนตัวอย่างทั้งหมดที่เคยเก็บ (ใช้เลื่อนกราฟ)

  void add(CarData d, AppSettings s) {
    for (var i = 0; i < kGMetrics.length; i++) {
      final x = gVal(kGMetrics[i], d, s); // กราฟ / min-max ในหน้า Live data = หน่วยที่โชว์
      final l = v[i];
      l.add(x ?? double.nan);
      _trim(l);
    }
    n++;
  }

  /// เต็ม 10 นาทีแล้ว: เดิมตัดหัวทิ้งทีละจุด = เลื่อนค่าทั้งก้อน (24 ค่า × 12,000 จุด) ทุก 1/20 วิ
  ///  → เครื่องช้า (จอรถ) ทำไม่ทัน จอค้างตรงนาทีที่ 10 ทุกครั้ง · ตอนนี้ปล่อยเกินได้อีก 1 นาที แล้วตัดทีเดียว
  static void _trim(List<double> l) {
    if (l.length > keep + 60 * hz) l.removeRange(0, l.length - keep);
  }

  /// ช่องว่าง 1 จุด (ตัด / ต่อใหม่) · เส้นกราฟจะไม่ลากเชื่อมข้ามช่วงที่ไม่ได้ต่อ
  void gap() {
    if (v.isEmpty || v[0].isEmpty || v[0].last.isNaN) return;
    for (final l in v) {
      l.add(double.nan);
      _trim(l);
    }
    n++;
  }
}

// ======================================================================
//  เตือน: เสียง + แถบบนจอ
// ======================================================================
class AlertEngine {
  AlertEngine(this.s);
  final AppSettings s;

  /// เสียงเตือนที่เลือกได้ (id ตรงกับฝั่ง Kotlin playAlert)
  static const List<String> sounds = [
    'บี๊บสั้น', 'บี๊บคู่', 'ไซเรนแหลม', 'เตือนภัยยาว', 'ติ๊ด ๆ เร็ว', 'เสียงผิดพลาด', 'ติ๊ง-ต่อง',
    'ระฆังเตือน', 'ไซเรนรถแข่ง', '8-bit alarm', '', 'ปิดเสียง',
  ];

  /// id ที่เลือกได้ในเมนู (10 = เดิมเป็นเสียงพูด เอาออกแล้ว)
  static const List<int> choices = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11];

  /// ประเภทเตือน: (key, ชื่อ, เสียงเริ่มต้น)
  static const List<(String, String, int)> kinds = [
    ('ect', 'น้ำร้อน', 2),
    ('volt', 'แบตต่ำ', 3),
    ('shift', 'ถึงรอบเปลี่ยนเกียร์', 1),
    ('speed', 'ขับเร็วเกิน', 0),
    ('oil', 'ถึงระยะเปลี่ยนน้ำมันเครื่อง', 6),
  ];

  /// เล่นเสียงของเตือนชนิดนี้ (text = คำพูดถ้าเลือกเสียงพูด)
  Future<void> play(String key, String text, {int times = 1}) async {
    var id = s.alertSound(key);
    if (id >= 11) return;
    if (id == 10) id = 1; // เคยตั้งเป็นเสียงพูด -> บี๊บคู่
    for (var i = 0; i < times; i++) {
      await Native.alertSound(id, s.alertVol, text);
      if (i < times - 1) await Future<void>.delayed(Duration(milliseconds: id >= 7 ? 1700 : 1000));
    }
  }

  /// ข้อความเตือนที่โชว์อยู่ (key, ข้อความ, ร้ายแรง)  null = ไม่มี
  final ValueNotifier<(String, String, bool)?> banner = ValueNotifier(null);

  /// แตะปิดหน้าเตือน = เงียบเรื่องนั้น 2 นาที (ยังเห็นแถบเล็ก)
  final Map<String, DateTime> _snooze = {};
  void snooze(String key) {
    _snooze[key] = mono().add(const Duration(minutes: 2));
    _bump.value++;
  }

  final ValueNotifier<int> _bump = ValueNotifier(0);
  Listenable get changes => Listenable.merge([banner, _bump]);
  bool snoozed(String key) {
    final t = _snooze[key];
    return t != null && mono().isBefore(t);
  }

  static final _t0 = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _ectAt = _t0, _voltAt = _t0, _spdAt = _t0;
  DateTime? _connAt;
  bool _shiftArmed = true;
  int _voltLowN = 0;
  bool _oilShown = false, _oilBeeped = false;

  void tick(CarData d, bool connected) {
    final now = mono();
    if (!connected) {
      _connAt = null;
      banner.value = null;
      return;
    }
    _connAt ??= now;
    final settled = now.difference(_connAt!).inSeconds > 8; // เพิ่งต่อติด: ค่ายังไม่นิ่ง
    (String, String, bool)? show;

    // น้ำร้อน: เตือนทันที แล้วซ้ำทุก 60 วินาทีถ้ายังร้อน
    final ect = d.ect;
    if (s.alertEct && ect != null && ect >= s.ectWarn) {
      show = ('ect', 'น้ำร้อน ${ect.round()}°C', true);
      if (now.difference(_ectAt).inSeconds >= 60 && !snoozed('ect')) {
        _ectAt = now;
        play('ect', 'เตือน น้ำร้อน ${ect.round()} องศา', times: 3);
      }
    }
    // แบตต่ำ: ต่ำติดกัน ~3 วินาที (กันวูบตอนสตาร์ต)
    final v = d.volt;
    if (s.alertVolt && settled && v != null && v < s.alertVolt10 / 10 && d.rpm > 400) {
      _voltLowN++;
      if (_voltLowN > 30) {
        show ??= ('volt', 'แบตต่ำ ${v.toStringAsFixed(1)} V', true);
        if (now.difference(_voltAt).inSeconds >= 120 && !snoozed('volt')) {
          _voltAt = now;
          play('volt', 'เตือน แบตเตอรี่ต่ำ ${v.toStringAsFixed(1)} โวลต์', times: 2);
        }
      }
    } else {
      _voltLowN = 0;
    }
    // รอบถึงจุดเปลี่ยนเกียร์: เสียงครั้งเดียวต่อการเร่ง (ไม่ขึ้นหน้าเตือน)
    final sr = s.alertShiftRpm > 0 ? s.alertShiftRpm : s.shiftStart;
    if (s.alertShift) {
      if (_shiftArmed && d.rpm >= sr) {
        _shiftArmed = false;
        play('shift', 'เปลี่ยนเกียร์');
      } else if (d.rpm < sr - 600) {
        _shiftArmed = true;
      }
    }
    // ขับเร็วเกิน: ซ้ำทุก 6 วินาที
    if (s.alertSpeed && d.speed > s.alertSpeedKmh) {
      show ??= ('speed', 'เร็วเกิน ${d.speed.round()} km/h', false);
      if (now.difference(_spdAt).inSeconds >= 6 && !snoozed('speed')) {
        _spdAt = now;
        play('speed', 'ขับเร็วเกิน', times: 2);
      }
    }
    // ถึงระยะเปลี่ยนน้ำมันเครื่อง: โชว์ ~10 วินาทีหลังต่อติด (ครั้งเดียวต่อการเปิดแอป)
    if (!_oilShown && settled && s.oilEvery > 0 && s.live('oilKm') >= s.oilEvery) {
      final t = now.difference(_connAt!).inSeconds;
      if (t < 20 && !snoozed('oil')) {
        show ??= ('oil', 'ถึงระยะเปลี่ยนน้ำมันเครื่อง (${s.live('oilKm').round()} km)', false);
        if (!_oilBeeped) {
          _oilBeeped = true;
          play('oil', 'ถึงระยะเปลี่ยนน้ำมันเครื่องแล้ว');
        }
      } else {
        _oilShown = true;
      }
    }
    if (banner.value != show) {
      if (show != null && banner.value?.$1 != show.$1) AppLog.i('เตือน: ${show.$2}');
      banner.value = show;
    }
  }
}

// ======================================================================
//  บันทึกค่าเป็น CSV (เปิดด้วย Excel / Google Sheets ได้)
// ======================================================================
class DataLogger {
  DataLogger(this.s);
  final AppSettings s;
  IOSink? _out;
  String? file;
  DateTime? _t0;
  DateTime _m0 = mono(); // จับเวลาผ่านไป (นาฬิกาเครื่องอาจถูกตั้งใหม่กลางไฟล์)
  int rows = 0;
  int _skip = 0;
  List<GMetric> _cols = const []; // คอลัมน์ของไฟล์นี้ (ช่อง Honda ที่ไม่ได้เลือก = ไม่ใส่)

  static Future<Directory> dir() async {
    final b = await appDocs();
    final d = Directory('${b.path}/logs');
    await d.create(recursive: true);
    return d;
  }

  bool get recording => _out != null;

  /// ไฟล์ log ทั้งหมด (รวมโฟลเดอร์ย่อยตามทะเบียน/ชื่อรถ) ใหม่สุดก่อน · ไม่รวมไฟล์ตารางที่ export
  static Future<List<File>> logs() async {
    final d = await dir();
    final l = d.listSync(recursive: true).whereType<File>().where((f) {
      final n = f.path.split(RegExp(r'[\\/]')).last.toLowerCase();
      return n.endsWith('.csv') && !n.startsWith('table_') && !n.startsWith('livetable_');
    }).toList();
    l.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return l;
  }

  /// ชื่อโฟลเดอร์รถของไฟล์ ('' = ไม่ได้อยู่ในโฟลเดอร์รถ)
  static String carOf(File f, Directory root) {
    final rp = root.path.replaceAll('\\', '/');
    final fp = f.path.replaceAll('\\', '/');
    if (!fp.startsWith('$rp/')) return '';
    final rel = fp.substring(rp.length + 1).split('/');
    return rel.length > 1 ? rel.first : '';
  }

  /// ชื่อไฟล์ที่ปลอดภัย (ตัดอักขระที่ Windows ใช้ไม่ได้)
  static String safe(String s) => s.trim().replaceAll(RegExp(r'[\\/:*?"<>|,]'), '_');

  Future<void> _open() async {
    final d = await dir();
    final n = DateTime.now();
    String two(int x) => x.toString().padLeft(2, '0');
    final name = 'log_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}${two(n.second)}.csv';
    file = '${d.path}/$name';
    _out = File(file!).openWrite();
    _t0 = n;
    _m0 = mono();
    rows = 0;
    String head(GMetric m) {
      if (m.honda != null) {
        final sel = s.hondaSel;
        if (m.honda! >= sel.length) return m.name;
        final g = HondaDb.byKey[sel[m.honda!]];
        // ชื่อคอลัมน์ H.<DID>:<ค่า> → เปิดดู log ทีหลังได้แม้เปลี่ยนค่าที่เลือกไปแล้ว
        return 'H.${sel[m.honda!]}${g == null || g.unit.isEmpty ? '' : ' (${g.unit})'}';
      }
      if (m.custom != null) {
        final c = s.customPid(m.custom!);
        return c.valid ? '${m.name} (${c.label.replaceAll(',', ' ')}${c.unit.isEmpty ? '' : ' ${c.unit}'})' : m.name;
      }
      return m.unit.isEmpty ? m.name : '${m.name} (${m.unit})';
    }
    _cols = [for (final m in kGMetrics) if (m.honda == null || metricOn(m, s)) m];
    _out!.writeln(['time_s', 'clock', for (final m in _cols) head(m)].join(','));
  }

  Future<void> close() async {
    final o = _out;
    _out = null;
    if (o != null) {
      await o.flush();
      await o.close();
    }
  }

  /// เรียกทุก 40 ms (25 ครั้ง/วินาที) · เขียนตามความถี่ที่ตั้ง (1–25)
  Future<void> tick(CarData d, bool connected) async {
    if (!s.logOn || !connected) {
      if (_out != null) await close();
      return;
    }
    final every = (25 / s.logHz).round().clamp(1, 25);
    if (++_skip < every) return;
    _skip = 0;
    if (_out == null) await _open();
    final o = _out;
    if (o == null) return;
    final now = DateTime.now();
    String f(double? v, int dec) => v == null || v.isNaN ? '' : v.toStringAsFixed(dec);
    String two(int x) => x.toString().padLeft(2, '0');
    o.writeln([
      (mono().difference(_m0).inMilliseconds / 1000).toStringAsFixed(s.logHz > 10 ? 2 : 1),
      '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
      for (final m in _cols) f(m.get(d, s), metricDec(m) + 1),
    ].join(','));
    rows++;
  }
}


// ======================================================================
//  ปรับความเร็วอัตโนมัติด้วย GPS: เทียบความเร็ว GPS กับ OBD ตอนวิ่งนิ่ง ๆ
// ======================================================================
class GpsCal extends ChangeNotifier {
  GpsCal(this.s, this.d) {
    s.addListener(_sync);
    _sync();
  }
  final AppSettings s;
  final CarData d;
  StreamSubscription<dynamic>? _sub;
  int _views = 0; // หน้าตั้งค่าเปิดดูอยู่ = เปิด GPS แม้โหมดตั้งเอง
  double? gpsKmh, sacc;
  String err = '';
  double? _prev;
  double? est; // อัตราส่วนที่เรียนรู้ได้ (GPS / OBD)
  int n = 0;
  DateTime last = DateTime.fromMillisecondsSinceEpoch(0);

  bool get on => s.speedCalAutoOn || s.speedSrc != 0 || _views > 0;
  DateTime _calAt = DateTime.fromMillisecondsSinceEpoch(0);

  void view(bool open) {
    _views += open ? 1 : -1;
    if (_views < 0) _views = 0;
    _sync();
  }

  void _sync() {
    d.speedSrc = s.speedSrc;
    if (on && _sub == null) {
      est = s.speedCalAutoN > 0 ? s.speedCalAuto1000 / 1000 : null;
      n = s.speedCalAutoN;
      _sub = Native.gps.receiveBroadcastStream().listen(_onFix, onError: (Object e) {
        err = '$e';
        notifyListeners();
      });
    } else if (!on && _sub != null) {
      _sub?.cancel();
      _sub = null;
      gpsKmh = null;
      d.gpsFix(null);
    }
  }

  void reset() {
    est = null;
    n = 0;
    s.setSpeedCalAuto(1000, 0);
    notifyListeners();
  }

  void _onFix(dynamic e) {
    if (e is! Map) return;
    if (e['err'] != null) {
      err = e['err'] == 'perm' ? 'ยังไม่ได้อนุญาตตำแหน่ง (GPS)' : '${e['err']}';
      _sub?.cancel();
      _sub = null;
      d.gpsFix(null);
      notifyListeners();
      return;
    }
    err = '';
    last = mono();
    final spd = (e['spd'] as num?)?.toDouble() ?? -1;
    final sa = (e['sacc'] as num?)?.toDouble() ?? -1;
    sacc = sa;
    if (spd < 0 || (sa > 0 && sa > 3)) {   // ไม่มีความเร็ว / คลาดเคลื่อนเกิน ±3 m/s
      gpsKmh = null;
      d.gpsFix(null);
      notifyListeners();
      return;
    }
    final g = spd * 3.6;
    gpsKmh = g;
    d.gpsFix(g < 2 ? 0 : g);   // จอดนิ่ง GPS ชอบแกว่ง 0-2 km/h
    // เรียนรู้ตัวคูณ: ใช้ตัวอย่างห่างกัน ≥ 0.9 วิ (GPS บางเครื่องส่งถี่ 5-10 ครั้ง/วิ)
    final now = mono();
    if (now.difference(_calAt).inMilliseconds < 900) {
      notifyListeners();
      return;
    }
    _calAt = now;
    final obd = d.speedRaw;
    final steady = _prev != null && (g - _prev!).abs() < 1.5;
    _prev = g;
    // เก็บเฉพาะตอนวิ่ง 40+ km/h ความเร็วนิ่ง และ GPS แม่น
    if (steady && g >= 40 && obd >= 35 && (sa < 0 || sa < 1.0)) {
      final r = g / obd;
      if (r > 0.85 && r < 1.15) {
        n++;
        est = est == null ? r : est! + (r - est!) * (n < 10 ? 1 / n : 0.05);
        if (n % 5 == 0 || n == 20) s.setSpeedCalAuto((est! * 1000).round(), n);
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    s.removeListener(_sync);
    super.dispose();
  }
}
