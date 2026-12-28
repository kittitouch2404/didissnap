import 'dart:typed_data';

import 'mono.dart';
/// ค่าจากรถล่าสุด (null = ยังไม่มีค่า / รถไม่รองรับ)
class CarData {
  /// นาฬิกากลางสำหรับประทับเวลาค่าความเร็ว (ใช้จับเวลาออกตัว)
  static final Stopwatch clock = Stopwatch()..start();

  double rpm = 0;

  /// นับครั้งที่ได้ค่าจากรถ (ใช้คิดอัตรา ครั้ง/วินาที ที่โชว์ในหน้า Live data)
  int upd = 0;
  double _speed = 0; // ความเร็วจากรถ (OBD หลังชดเชย)
  double? _gps; // ความเร็ว GPS ล่าสุด km/h
  int _gpsT = 0, _obdT = 0;

  /// แหล่งความเร็วที่โชว์: 0 = OBD · 1 = GPS (ไม่มีสัญญาณ → OBD) · 2 = AUTO (OBD หาย → GPS)
  int speedSrc = 0;

  /// เวลา (µs) และลำดับ ของค่าความเร็วล่าสุด
  int speedT = 0;
  int speedSeq = 0;

  /// ตอนนี้โชว์ความเร็วจาก GPS อยู่ไหม
  bool get speedFromGps {
    if (speedSrc == 0 || _gps == null) return false;
    final now = clock.elapsedMicroseconds;
    if (now - _gpsT > 2500000) return false; // GPS ไม่อัปเดตเกิน 2.5 วิ = หลุด
    return speedSrc == 1 || now - _obdT > 2000000; // AUTO: ใช้ GPS เมื่อ OBD เงียบเกิน 2 วิ
  }

  double get speed => speedFromGps ? _gps! : _speed;
  set speed(double v) {
    _speed = v;
    _obdT = clock.elapsedMicroseconds;
    if (!speedFromGps) {
      speedT = _obdT;
      speedSeq++;
    }
  }

  /// ความเร็วจากรถ (ไม่สนโหมด GPS)
  double get obdSpeed => _speed;
  double? get gpsSpeed => _gps;

  /// ค่าจาก GPS (null = ไม่มีสัญญาณ)
  void gpsFix(double? kmh) {
    _gps = kmh;
    if (kmh == null) return;
    _gpsT = clock.elapsedMicroseconds;
    if (speedFromGps) {
      speedT = _gpsT;
      speedSeq++;
    }
  }

  /// PID ที่รถรองรับ (Mode 01) และไบต์ดิบล่าสุดของแต่ละ PID
  final Set<int> supportedPids = {};
  /// สถานะการหา PID (โชว์บนหัวหน้า "ค่า OBD2 ทั้งหมด") · ว่าง = แหล่งข้อมูลไม่ได้บอก
  String pidNote = '';
  final Map<int, List<int>> pidBytes = {};
  double? ect; // น้ำหล่อเย็น °C
  double? iat; // อากาศเข้า °C
  double? volt; // แบตเตอรี่ V
  double? load; // engine load %
  double? tps; // ลิ้นเร่ง %
  double? map; // kPa
  double? maf; // g/s
  double? fuel; // น้ำมัน %
  double? lambda; // lambda จากเซนเซอร์ A/F (PID 34/24) -> AFR = lambda x stoich
  double? cvtTemp; // อุณหภูมิน้ำมันเกียร์ CVT °C (ทดลอง)
  /// Custom PID 4 ช่อง: ค่าล่าสุด / เวลาที่ได้ / คำตอบดิบ
  // Custom PID 1-12 (AppSettings.nCustom)
  final List<double?> cust = List<double?>.filled(12, null);
  final List<DateTime> custAt = List<DateTime>.filled(12, DateTime.fromMillisecondsSinceEpoch(0));
  final List<String> custRaw = List<String>.filled(12, '');
  double? custNow(int k) =>
      cust[k] != null && mono().difference(custAt[k]).inSeconds < 5 ? cust[k] : null;
  /// ก้อนข้อมูล Honda ล่าสุด: DID → (คำตอบเริ่มที่ 62, เวลา)
  final Map<int, (Uint8List, DateTime)> hblk = {};
  double speedRaw = 0; // ความเร็วดิบจาก OBD (ก่อนชดเชย) ใช้เทียบกับ GPS
  double? oil; // อุณหภูมิน้ำมันเครื่อง °C (PID 5C บางรุ่นมี)
  double? timing; // องศาจุดระเบิด ° ก่อนศูนย์ตายบน (PID 0E)
  /// ค่าเทอร์โบ / DI มาตรฐาน (PID 70/72/23/59/6F/52/61/62) · ชื่อ → (ค่า, เวลา) · โชว์ในรายการค่าเมื่อรถตอบจริง
  final Map<String, (double, DateTime)> turbo = {};
  static final Set<String> turboSeen = {};
  double? tv(String n) {
    final e = turbo[n];
    return e == null || mono().difference(e.$2).inSeconds > 5 ? null : e.$1;
  }

  /// ค่าเทอร์โบจาก Superlink (DN_TURBO) — ลำดับตาม kTurboStd / DidiNowTurbo
  void putTurbo(String n, double v) {
    if (!v.isFinite) return;
    turbo[n] = (v, mono());
    turboSeen.add(n);
  }

  /// แยกคำตอบ PID เทอร์โบ (ไบต์หลัง 41 xx) · บิตแรกของ 70/72/6F = บอกว่ามีค่าไหน
  bool applyTurbo(String p, List<int> b) {
    final now = mono();
    var any = false;
    void put(String n, double v) {
      if (!v.isFinite) return;
      turbo[n] = (v, now);
      turboSeen.add(n);
      any = true;
    }

    int w(int i) => b[i] * 256 + b[i + 1];
    switch (p) {
      case '70':   // A = บิตที่มี · B,C = บูสสั่ง A · D,E = บูสจริง A (kPa abs ×0.03125)
        if (b.length >= 5) {
          if (b[0] & 1 == 1) put('BOOST CMD', (w(1) * 0.03125 - 101.3) / 100);
          if (b[0] & 2 == 2) put('BOOST ACT', (w(3) * 0.03125 - 101.3) / 100);
        }
      case '72':   // A = บิตที่มี · B = เวสต์เกตสั่ง · C = ตำแหน่งจริง
        if (b.length >= 3) {
          if (b[0] & 1 == 1) put('WG CMD', b[1] * 100 / 255);
          if (b[0] & 2 == 2) put('WG POS', b[2] * 100 / 255);
        }
      case '23':
        if (b.length >= 2) put('RAIL PRESS', w(0) / 100);
      case '59':
        if (b.length >= 2) put('RAIL ABS', w(0) / 100);
      case '6F':
        if (b.length >= 2 && b[0] & 1 == 1) put('TURBO IN', b[1].toDouble());
      case '52':
        if (b.isNotEmpty) put('ETHANOL', b[0] * 100 / 255);
      case '61':
        if (b.isNotEmpty) put('TQ DEMAND', b[0] - 125.0);
      case '62':
        if (b.isNotEmpty) put('TQ ACTUAL', b[0] - 125.0);
    }
    return any;
  }

  /// Wideband AFR ที่ต่อสายเข้า Superlink เอง (AEM 0-5V) · null = ไม่ได้ต่อ
  double? wbAfr;
  DateTime wbAt = DateTime(0);
  /// เคยได้ค่า WB AFR แล้ว (โชว์ในรายการค่า)
  static bool wbSeen = false;
  /// ค่าเพิ่มจากกล่องแต่ง Link / MaxxECU / FuelTech (ผ่าน Superlink) · ลำดับตาม DN_LINKX · null = ไม่มี
  final List<double?> linkx = List<double?>.filled(40, null);
  DateTime linkAt = DateTime.fromMillisecondsSinceEpoch(0);
  static bool linkSeen = false;
  /// ช่องที่กล่องส่งค่ามาจริง (ไม่ใช่ 0 อย่างน้อยครั้งหนึ่ง) — ใช้ซ่อนค่าที่กล่องไม่มี
  static final List<bool> linkxSeen = List<bool>.filled(40, false);
  double? lx(int i) => mono().difference(linkAt).inSeconds < 3 ? linkx[i] : null;
  /// อัตราสิ้นเปลือง: ลิตร/ชม. จาก MAF ล่าสุด + ตัวนับสำหรับค่าเฉลี่ย (นับเฉพาะช่วงที่อ่าน MAF ได้ต่อเนื่อง)
  double? fuelLph;
  double fuelUsedL = 0, fuelKm = 0;
  DateTime mafAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// เรียกทุกครั้งที่ได้ MAF ใหม่  stoich = AFR ของน้ำมัน, dens = ความหนาแน่น g/L
  void mafSample(double stoich, double dens) {
    final m = maf;
    if (m == null) return;
    final now = mono();
    final lph = m * 3600 / (stoich * dens);
    final dt = now.difference(mafAt).inMilliseconds / 1000.0;
    if (dt > 0 && dt < 10) {
      fuelUsedL += lph * dt / 3600;
      fuelKm += speed * dt / 3600;
    }
    fuelLph = lph;
    mafAt = now;
  }
  String cvtRaw = ''; // คำตอบดิบล่าสุดจากกล่องเกียร์ (ไว้ทดสอบ PID)
  DateTime cvtAt = DateTime.fromMillisecondsSinceEpoch(0);
  double trip = 0; // km (คำนวณจากความเร็ว ไม่ถูกล้างตอนต่อใหม่)

  void reset() {
    hblk.clear();
    rpm = 0;
    speed = 0;
    ect = null;
    iat = null;
    volt = null;
    load = null;
    tps = null;
    map = null;
    maf = null;
    fuel = null;
    lambda = null;
    cvtTemp = null;
    oil = null;
    for (var k = 0; k < cust.length; k++) {
      cust[k] = null;
    }
    timing = null;
    fuelLph = null;
    supportedPids.clear();
    pidBytes.clear();
  }
}

/// เดาเกียร์จากอัตราส่วน ความเร็ว / (รอบ/1000)
/// type: 0 = ธรรมดา · 1 = ออโต้ (มีทอร์คคอนเวอร์เตอร์ ลื่นได้ → เผื่อคลาดมากขึ้น) · 2 = CVT (ไม่มีเกียร์ตายตัว → โชว์ D)
String estimateGear(double rpm, double speed, List<double> ratios, {int type = 0}) {
  if (type == 2) return speed < 3 || rpm < 400 ? '-' : 'D';
  if (speed < 3 || rpm < 400) return type == 1 ? '-' : 'N';
  final r = speed / (rpm / 1000.0);
  var best = -1;
  var bestErr = 1e9;
  for (var i = 0; i < ratios.length; i++) {
    if (ratios[i] <= 0) continue;
    final e = (r - ratios[i]).abs() / ratios[i];
    if (e < bestErr) {
      bestErr = e;
      best = i;
    }
  }
  if (best < 0 || bestErr > (type == 1 ? 0.18 : 0.12)) return type == 1 ? 'D' : '-';
  return '${best + 1}';
}

/// พรีเซ็ตเกียร์: อัตราทดแต่ละเกียร์ + เฟืองท้าย + ขนาดยางเดิม → km/h ต่อ 1000 rpm
class GearPreset {
  const GearPreset(this.name, this.type, this.gears, this.fd, this.tire);
  final String name;
  final int type; // 0 ธรรมดา · 1 ออโต้ · 2 CVT
  final List<double> gears;
  final double fd;
  final String tire; // เช่น 175/65R14

  /// เส้นรอบวงยาง (เมตร) จาก 175/65R14
  static double circ(String t) {
    final m = RegExp(r'(\d+)/(\d+)R(\d+)').firstMatch(t);
    if (m == null) return 1.9;
    final w = double.parse(m[1]!), a = double.parse(m[2]!), r = double.parse(m[3]!);
    return 3.14159265 * (r * 25.4 + 2 * w * a / 100) / 1000;
  }

  List<double> get kmh => [for (final g in gears) circ(tire) * 60 / (g * fd)];
}

const kGearPresets = [
  GearPreset('Jazz / City GD · 5MT', 0, [3.462, 1.870, 1.321, 0.970, 0.757], 4.294, '175/65R14'),
  GearPreset('Jazz / City GE · 5MT', 0, [3.308, 1.870, 1.303, 0.949, 0.727], 4.62, '175/65R15'),
  GearPreset('Jazz GK RS · 6MT', 0, [3.461, 1.869, 1.235, 0.948, 0.809, 0.727], 4.62, '185/55R16'),
  GearPreset('Jazz GE · 5AT', 1, [2.996, 1.679, 1.067, 0.756, 0.550], 4.56, '175/65R15'),
  GearPreset('Civic FD 1.8 (R18) · 5MT', 0, [3.143, 1.870, 1.235, 0.949, 0.727], 4.294, '205/55R16'),
  GearPreset('Civic EK / EG (B16 เกียร์ไฮดรอลิก) · 5MT', 0, [3.230, 2.105, 1.458, 1.107, 0.848], 4.4, '195/55R15'),
  GearPreset('เกียร์ธรรมดา 5 สปีด (ทั่วไป)', 0, [3.4, 1.9, 1.3, 0.97, 0.76], 4.3, '185/60R15'),
  GearPreset('เกียร์ธรรมดา 6 สปีด (ทั่วไป)', 0, [3.4, 1.9, 1.3, 1.0, 0.82, 0.70], 4.3, '205/55R16'),
  GearPreset('CVT (GE / GK / FC / FK / City ฯลฯ)', 2, [], 1, ''),
];
