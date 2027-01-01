import 'dart:convert';
import 'dart:math' show Random;

import 'data/pic_dash_cfg.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/custom_pid.dart';
import 'data/units.dart';
import 'data/gif_cfg.dart';
import 'platform_info.dart';

/// แหล่งข้อมูลรถ
enum SourceType { demo, btElm, wifiElm, esp32, c3, comElm, j2534 }

/// หน้าปัดทั้งหมดตามลำดับ (id, ชื่อที่แสดงในเมนู)
const List<(String, String)> kPages = [
  ('lapdash', 'จอแข่ง จับเวลารอบ (แบบ AiM · แตะช่องเลือกค่า)'),
  ('aimdark', 'จอแข่ง จอดำ (เกียร์ใหญ่ + แถบรอบโค้ง · แตะช่องเลือกค่า)'),
  ('aimlight', 'จอแข่ง จอฟ้า (แถบรอบโค้ง + กล่องเกียร์ · แตะช่องเลือกค่า)'),
  ('race', 'จอดิจิทัลรถแข่ง'),
  ('round', 'เกจกลมมีเข็ม'),
  ('sweep', 'Sweep (แถบรอบโค้ง + 6 ช่อง)'),
  ('arc', 'Arc (วงรอบเหลือง + ความเร็วกล่องใหญ่)'),
  ('yellow', 'Yellow box (ช่องเหลือง + เกียร์ฟ้า)'),
  ('bars', 'Bar graph (กราฟแท่ง + 8 ช่อง)'),
  ('redstripe', 'Red stripe (เกจวงใหญ่ + พื้นแถบแดง)'),
  ('ecu', 'ECU (รอบตัวใหญ่ + เกียร์/ความเร็วกลาง)'),
  ('center', 'Center tach (เกจกลางจอ + 8 ช่อง)'),
  ('twin', 'Twin dial (เกจรอบ + เกจความเร็ว + 8 ช่อง)'),
  ('six', 'Six arc (6 เกจครึ่งวง · กดค้างเลือกค่า)'),
  ('osweep', 'Race sweep ดำส้ม (แถบรอบโค้ง + ความเร็วกลาง + 6 ช่อง · กดค้างเลือกค่า)'),
  ('ohud', 'HUD ดำส้ม (ความเร็วใหญ่ + แถบรอบ + สเกลเลื่อน + 4 ช่อง · กดค้างเลือกค่า)'),
  ('avn', 'อนิเมะ: ตัวละครเปลี่ยนสีหน้า + กล่องข้อความ (กดค้างที่ตัวละคร = ใส่รูป)'),
  ('a3d', 'อนิเมะ 3D: ตัวละครโมเดล .vrm (กดค้างที่ตัวละคร = เลือกโมเดล)'),
  ('drive3d', 'รถ 3D (Didi Monitor ที่นำเข้าเอง · แตะชื่อรถ = เลือกรุ่น / สี)'),
  ('pixel', 'ตัวละครพิกเซล เต้นตามรอบเครื่อง (แตะ = เปลี่ยนท่า · กดค้างที่ค่า = เลือกค่า · กดค้างที่ตัวละคร = แต่งตัว)'),
  ('amanga', 'อนิเมะ: หน้ามังงะ (กดค้างที่ตัวละคร = ใส่รูป)'),
  ('laptach', 'Lap tach (เกจสนาม: เกียร์ใหญ่ + เวลารอบ + delta)'),
  ('perf', 'Record (จับเวลาออกตัว 0-100, 1/4 ไมล์)'),
  ('pids', 'ตารางค่า OBD2 ทั้งหมด'),
  ('picture', 'รูปพื้นหลังของคุณ'),
  ('graph', 'กราฟสด (3 ค่า ย้อนหลัง)'),
  ('gif1', 'GIF 1 (แบบหน้า 9 จอ CYD)'),
  ('gif2', 'GIF 2 (แบบหน้า 10 จอ CYD)'),
  ('gif3', 'GIF 3 (แบบหน้า 11 จอ CYD)'),
  ('gif4', 'GIF 4 (แบบหน้า 12 จอ CYD)'),
  ('gif5', 'GIF 5 (แบบหน้า 13 จอ CYD)'),
];

/// ฟอนต์ที่เลือกได้สำหรับหน้าเตือน (family, ชื่อที่โชว์)
const kAlertFonts = [
  ('RussoOne', 'Russo One'), ('BlackOpsOne', 'Black Ops'), ('Bungee', 'Bungee'), ('Teko', 'Teko'),
  ('Orbitron', 'Orbitron'), ('Audiowide', 'Audiowide'), ('BebasNeue', 'Bebas Neue'), ('Michroma', 'Michroma'), ('', 'เดิม (ตัวเอียง)'),
];

/// ปุ่มข้อความด่วนหน้า PIT (ค่าเริ่มต้น)
const kPitQuickDef = ['BOX', 'PUSH', 'SLOW', 'น้ำร้อน ผ่อน', 'LAST LAP'];

const List<double> kDefaultGears = [7.6, 13.4, 19.6, 25.9, 32.4];

/// ค่าตั้งทั้งหมดของแอป เก็บถาวรด้วย SharedPreferences
class AppSettings extends ChangeNotifier {
  AppSettings._(this._p);
  final SharedPreferences _p;

  static Future<AppSettings> load() async =>
      AppSettings._(await SharedPreferences.getInstance());

  int _i(String k, int d) => _p.getInt(k) ?? d;
  String _s(String k, String d) => _p.getString(k) ?? d;
  bool _b(String k, bool d) => _p.getBool(k) ?? d;

  void _setI(String k, int v) {
    _p.setInt(k, v);
    notifyListeners();
  }

  void _setB(String k, bool v) {
    _p.setBool(k, v);
    notifyListeners();
  }

  // ---------- หน่วย (แสดงผล) ----------
  /// หน่วยของหมวด ('' = หน่วยเดิม) · ค่าใดตั้งแยกไว้ ใช้ค่านั้นก่อน
  String unitOf(String name, UCat c) => unitOverrides[name] ?? _s('u_${c.name}', '');
  String unitCatOf(UCat c) => _s('u_${c.name}', '');
  void setUnitCat(UCat c, String v) {
    _p.setString('u_${c.name}', v);
    notifyListeners();
  }

  Map<String, String>? _uov;
  /// หน่วยที่ตั้งแยกรายค่า (ชื่อค่า → หน่วย)
  Map<String, String> get unitOverrides {
    final c = _uov;
    if (c != null) return c;
    try {
      return _uov = (jsonDecode(_s('unitOv', '{}')) as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return _uov = {};
    }
  }

  /// v = null → กลับไปใช้หน่วยของหมวด
  void setUnitOverride(String name, String? v) {
    final m = Map<String, String>.of(unitOverrides);
    if (v == null) {
      m.remove(name);
    } else {
      m[name] = v;
    }
    _uov = m;
    _p.setString('unitOv', jsonEncode(m));
    notifyListeners();
  }

  Map<String, int>? _dov;
  /// ทศนิยมที่ตั้งแยกรายค่า (ชื่อค่า → 0-3)
  Map<String, int> get decOverrides {
    final c = _dov;
    if (c != null) return c;
    try {
      return _dov = (jsonDecode(_s('decOv', '{}')) as Map).map((k, v) => MapEntry('$k', (v as num).toInt().clamp(0, 3)));
    } catch (_) {
      return _dov = {};
    }
  }

  /// v = null → กลับไปใช้ทศนิยมเดิม
  void setDecOverride(String name, int? v) {
    final m = Map<String, int>.of(decOverrides);
    if (v == null) {
      m.remove(name);
    } else {
      m[name] = v.clamp(0, 3);
    }
    _dov = m;
    _p.setString('decOv', jsonEncode(m));
    notifyListeners();
  }

  /// ชุดสำเร็จ: เมตริก (หน่วยเดิมทั้งหมด) / อิมพีเรียล (°F · psi · mph)
  void unitPreset(bool imperial) {
    for (final c in UCat.values) {
      _p.setString('u_${c.name}', !imperial ? '' : switch (c) { UCat.temp => 'F', UCat.press => 'psi', UCat.speed => 'mph', _ => '' });
    }
    _uov = {};
    _p.setString('unitOv', '{}');
    notifyListeners();
  }

  // ---------- โหมดเซอร์วิส ----------
  /// รหัสเซอร์วิส (เก็บแบบ hash + salt ของเครื่องนี้ · ว่าง = ยังไม่ได้ตั้ง)
  String get svcPinHash => _s('svcPin', '');
  String get svcSalt {
    var v = _s('svcSalt', '');
    if (v.isEmpty) {
      final r = Random.secure();
      v = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      _p.setString('svcSalt', v);
    }
    return v;
  }

  void setSvcPinHash(String h) {
    _p.setString('svcPin', h);
    notifyListeners();
  }

  /// J2534: log ทุกคำขอ (ไว้ไล่ปัญหา)
  /// หน้า "ค่า OBD2 ทั้งหมด": PID ที่รถคันนี้ตอบจริง (จำแยกตามรถ — VIN / ลายนิ้วมือจาก Superlink)
  List<int> pidScan(String car) => [
        for (final e in (_p.getString('pidscan_$car') ?? '').split(','))
          if ((int.tryParse(e, radix: 16) ?? 0) > 0) int.parse(e, radix: 16)
      ];
  void setPidScan(String car, Iterable<int> l) => _p.setString('pidscan_$car', [for (final e in l) e.toRadixString(16)].join(','));
  void clearPidScan(String car) => _p.remove('pidscan_$car');
  /// โหมดเซอร์วิส (Didislivelog แอนดรอย / Didi Launcher): เปิดจับเวลารอบสนาม = จอแข่ง (lapdash) + โหมด "สนาม GPS" ในหน้าออกตัว
  /// ค่าเริ่ม ปิด → เหลือแค่จับเวลาออกตัว
  bool get svcLapOn => _b('svcLapOn', false);
  set svcLapOn(bool v) => _setB('svcLapOn', v);
  bool get lapHidden => (kLivelog || kLauncher) && !kDesktop && !svcLapOn;
  /// โหมดเซอร์วิส: ผู้ช่วยเตือน (พูดภาษาไทย) · ค่าเริ่ม ซ่อน (ซ่อน = ไม่ทำงานด้วย)
  bool get svcAssistOn => _b('svcAssistOn', false);
  set svcAssistOn(bool v) => _setB('svcAssistOn', v);
  bool get assistHidden => (kLivelog || kLauncher) && !kDesktop && !svcAssistOn;

  /// หน้าเกจดำส้ม (Race sweep / HUD) + ลูกเล่น — ปกติซ่อน เปิดได้ในโหมดเซอร์วิส
  bool get svcOrangeOn => _b('svcOrangeOn', false);
  set svcOrangeOn(bool v) => _setB('svcOrangeOn', v);

  /// หน้าเกจอนิเมะ (ตัวละคร + กล่องข้อความ / มังงะ) — ปกติซ่อน เปิดได้ในโหมดเซอร์วิส
  /// รถ 3D (หน้าเกจ + หน้าหลัก Launcher) · เปิดในโหมดเซอร์วิส
  bool get svcDrive3dOn => _b('svcDrive3dOn', false);
  set svcDrive3dOn(bool v) => _setB('svcDrive3dOn', v);
  bool get svcAnimeOn => _b('svcAnimeOn', false);
  set svcAnimeOn(bool v) => _setB('svcAnimeOn', v);
  /// รูปที่ใส่เอง (คีย์ใน kAnPics) · '' = ไม่มี
  String anPic(String k) => _s('anPic_$k', '');
  void setAnPic(String k, String v) => _setStrN('anPic_$k', v);
  /// ตำแหน่ง / ขนาดตัวละคร แยกแต่ละหน้า
  int anX(String page) => _i('anX_$page', 0);
  int anY(String page) => _i('anY_$page', 0);
  int anScale(String page) => _i('anS_$page', 100);
  void setAnPos(String page, int x, int y, int scale) {
    _p.setInt('anX_$page', x);
    _p.setInt('anY_$page', y);
    _setI('anS_$page', scale);
  }
  /// หน้าอนิเมะ 3D: ไฟล์โมเดล (.vrm / .glb) · มุมกล้อง 0 ครึ่งตัว 1 เต็มตัว 2 ใบหน้า · ความละเอียด 0 เบา 1 กลาง 2 สวย · เฟรมต่อวินาที
  String get a3dPath => _s('a3dPath', '');
  set a3dPath(String v) => _setStrN('a3dPath', v);
  int get a3dFrame => _i('a3dFrame', 0).clamp(0, 2);
  set a3dFrame(int v) => _setI('a3dFrame', v);
  int get a3dQ => _i('a3dQ', 0).clamp(0, 2);
  set a3dQ(int v) => _setI('a3dQ', v);
  int get a3dFps => _i('a3dFps', 24).clamp(10, 60);
  set a3dFps(int v) => _setI('a3dFps', v);
  /// หน้ารถ 3D ที่ผู้ใช้นำเข้า (path ไฟล์ html ในเครื่อง · '' = ยังไม่มี)
  String get drivePack => _s('drivePack', '');
  set drivePack(String v) => _setStrN('drivePack', v);
  /// ธีมหน้าหลัก Launcher = รถ 3D (lnTheme = ธีมเดิมที่จะกลับไปเมื่อเลิกใช้)
  bool get lnTheme3d => _b('lnTheme3d', false);
  set lnTheme3d(bool v) => _setB('lnTheme3d', v);
  /// หน้าตัวละครพิกเซล: แบบที่แต่งไว้ (JSON) + ไฟล์ของผู้ใช้
  String get pxLook => _s('pxLook', '');
  set pxLook(String v) => _setStrN('pxLook', v);
  String get pxModel => _s('pxModel', '');
  set pxModel(String v) => _setStrN('pxModel', v);
  String get pxMotion => _s('pxMotion', '');
  set pxMotion(String v) => _setStrN('pxMotion', v);
  /// ท่าทางตัวละคร 3D ที่เปิดใช้ (บิตใน avatar3d_acts.dart) · ค่าเริ่ม = ทุกท่ายกเว้นเต้น / ไฟล์ท่า
  int get a3dActs => _i('a3dActs', 0x7FF);
  set a3dActs(int v) => _setI('a3dActs', v);
  /// ไฟล์ท่าทาง .vrma ที่ใส่เอง · เล่นตอนไหน 0 เฉพาะตอนจอด 1 ตลอดเวลา
  String get a3dMotion => _s('a3dMotion', '');
  set a3dMotion(String v) => _setStrN('a3dMotion', v);
  int get a3dMotionWhen => _i('a3dMotionWhen', 0).clamp(0, 1);
  set a3dMotionWhen(int v) => _setI('a3dMotionWhen', v);
  int get anBgY => _i('anBgY', 50).clamp(0, 100);
  set anBgY(int v) => _setI('anBgY', v);
  int get anDim => _i('anDim', 15).clamp(0, 80);
  set anDim(int v) => _setI('anDim', v);
  /// ลูกเล่นหน้าอนิเมะ (บิต kAn* ใน anime_pages.dart)
  int get anFx => _i('anFx', 31);
  set anFx(int v) => _setI('anFx', v);
  /// แถบรอบหน้าตัวละคร: 0 ช่อง · 1 ไฟไล่เข้ากลาง · 2 หลอดพลัง · 3 ตัวจิ๋ววิ่ง · 4 วงโค้งหลังตัวละคร
  int get anBar => _i('anBar', 4).clamp(0, 4);
  set anBar(int v) => _setI('anBar', v);
  /// สีของหน้าอนิเมะ แยกแต่ละหน้า (คีย์ kAnColKeys) · 0 = อัตโนมัติ
  int anCol(String page, String k) => _i('anC_${page}_$k', 0);
  void setAnCol(String page, String k, int v) => _setI('anC_${page}_$k', v);
  /// หน้ามังงะ: 0 ตามเวลา · 1 พื้นขาว · 2 พื้นดำ
  int get anMgInk => _i('anMgInk', 0);
  set anMgInk(int v) => _setI('anMgInk', v);
  bool get anMgGray => _b('anMgGray', true);
  set anMgGray(bool v) => _setB('anMgGray', v);

  /// เมนูแบบการ์ด (GAUGES / TOOLS) — ปกติปิด เปิดได้ในโหมดเซอร์วิส
  bool get svcCarouselOn => _b('svcCarouselOn', false);
  set svcCarouselOn(bool v) => _setB('svcCarouselOn', v);
  bool get carouselOn => !kDesktop && svcCarouselOn && menuCarousel;
  bool get svcJ2534Verbose => _b('svcJVerb', false);
  set svcJ2534Verbose(bool v) => _setB('svcJVerb', v);

  /// J2534 K-Line: ล็อกช่วงเว้นระหว่างคำขอ (ms · 0 = ปรับเอง)
  // ---- ไฟของรถจาก CAN (ไฟเลี้ยว / ไฟหน้า) · ดู data/car_lamps.dart
  /// แบบรถ: '' = ปิด · gk / fc / fd / own
  String get lampCar => _s('lampCar', '');
  set lampCar(String v) => _setStrN('lampCar', v);
  /// บิตที่หาเอง (ทับของแบบรถ): "left=294.0.20.20;..."
  String get lampOwn => _s('lampOwn', '');
  set lampOwn(String v) => _setStrN('lampOwn', v);
  /// ดวงที่ไม่โชว์บนจอ (ชื่อ Lamp)
  Set<String> get lampHide => _s('lampHide', '').split(',').where((x) => x.isNotEmpty).toSet();
  set lampHide(Set<String> v) => _setStrN('lampHide', v.join(','));
  /// ตำแหน่งบนหน้าเกจ: 0 บน · 1 ล่าง
  int get lampPos => _i('lampPos', 0).clamp(0, 1);
  set lampPos(int v) => _setI('lampPos', v);
  /// ขนาด: 0 เล็ก · 1 กลาง · 2 ใหญ่
  int get lampSize => _i('lampSize', 1).clamp(0, 2);
  set lampSize(int v) => _setI('lampSize', v);
  /// ลูกศรไฟเลี้ยวใหญ่ที่ขอบจอซ้าย / ขวา
  bool get lampBig => _b('lampBig', false);
  set lampBig(bool v) => _setB('lampBig', v);

  int get svcKGap => _i('svcKGap', 0);
  set svcKGap(int v) => _setI('svcKGap', v);

  /// รหัสเครื่อง (สุ่มครั้งแรก · ไว้ใช้กับระบบซีเรียลในอนาคต)
  String get deviceId {
    var v = _s('devId', '');
    if (v.isEmpty) {
      final r = Random.secure();
      v = List.generate(4, (_) => r.nextInt(0x10000).toRadixString(16).padLeft(4, '0').toUpperCase()).join('-');
      _p.setString('devId', v);
    }
    return v;
  }

  /// ค่าตั้งทั้งหมด (ตัดรหัสผ่าน / token ออก) — ใส่ในไฟล์แจ้งปัญหา
  Map<String, Object?> dumpSafe() {
    final out = <String, Object?>{};
    final keys = _p.getKeys().toList()..sort();
    for (final k in keys) {
      final l = k.toLowerCase();
      if (l.contains('pass') || l.contains('pin') || l.contains('token') || l.contains('salt') || l.contains('secret') || l == 'teleuser' || l == 'licensekey') {
        out[k] = '***';
      } else {
        out[k] = _p.get(k);
      }
    }
    return out;
  }

  /// ล้างค่าทั้งหมดกลับค่าโรงงาน (ต้องเปิดแอปใหม่)
  Future<void> factoryReset() => _p.clear();

  // ---------- การเชื่อมต่อ ----------
  SourceType get source {
    final i = _i('source', 0);
    if (kLivelog) return i == SourceType.c3.index ? SourceType.c3 : SourceType.demo; // Didislivelog: Demo / Superlink (Bluetooth / BLE / WiFi)
    if (kDesktop) return i == SourceType.c3.index ? SourceType.c3 : i == SourceType.j2534.index ? SourceType.j2534 : SourceType.demo;   // คอม: Demo / Superlink / J2534
    return (i >= 0 && i < SourceType.values.length)
        ? SourceType.values[i]
        : SourceType.demo;
  }

  set source(SourceType v) => _setI('source', v.index);

  String get btName => _s('btName', '');
  String get btAddress => _s('btAddress', '');
  void setBtDevice(String name, String address) {
    _p.setString('btName', name);
    _p.setString('btAddress', address);
    notifyListeners();
  }

  String get elmHost => _s('elmHost', '192.168.0.10');
  int get elmPort => _i('elmPort', 35000);
  void setElm(String host, int port) {
    _p.setString('elmHost', host);
    _p.setInt('elmPort', port);
    notifyListeners();
  }

  String get espHost => _s('espHost', '192.168.4.1');
  int get espPort => _i('espPort', 3333);
  void setEsp(String host, int port) {
    _p.setString('espHost', host);
    _p.setInt('espPort', port);
    notifyListeners();
  }

  // ---------- หน้าปัด ----------
  /// จับคู่ C3: ที่อยู่ / ชื่อ C3 ที่จับคู่ ("" = ยังไม่จับคู่) + กุญแจของแอป (hex 16 ตัว)
  String get c3PairAddr => _s('c3PairAddr', '');
  set c3PairAddr(String v) {
    _p.setString('c3PairAddr', v);
    notifyListeners();
  }

  /// หน้า Live data (คอม): ค่าที่ปักเป็นช่องใหญ่ / ค่าที่แสดงในตาราง (ชื่อตาม kGMetrics)
  List<String> get livePins => _p.getStringList('livePins') ?? const ['RPM', 'SPEED', 'TPS', 'AFR', 'BOOST', 'TIMING', 'COOLANT', 'IAT'];
  /// ชื่อที่ตั้งเองของค่าในหน้า Live data (ว่าง = ชื่อเดิม)
  String liveLabel(String name) {
    for (final e in _s('liveLabels', '').split('\u0001')) {
      final i = e.indexOf('\u0002');
      if (i > 0 && e.substring(0, i) == name) return e.substring(i + 1);
    }
    return '';
  }

  void setLiveLabel(String name, String label) {
    final m = <String, String>{};
    for (final e in _s('liveLabels', '').split('\u0001')) {
      final i = e.indexOf('\u0002');
      if (i > 0) m[e.substring(0, i)] = e.substring(i + 1);
    }
    final v = label.trim();
    v.isEmpty ? m.remove(name) : m[name] = v;
    _p.setString('liveLabels', [for (final e in m.entries) '${e.key}\u0002${e.value}'].join('\u0001'));
    notifyListeners();
  }

  /// เปลี่ยนค่าของช่อง Live data (คลิกขวา) · ค่าใหม่ปักอยู่แล้ว = สลับตำแหน่งกัน
  void replaceLivePin(String old, String nw) {
    if (old == nw) return;
    final l = List<String>.from(livePins);
    final a = l.indexOf(old), b = l.indexOf(nw);
    if (a < 0) return;
    if (b >= 0) {
      l[b] = old;
    }
    l[a] = nw;
    _p.setStringList('livePins', l);
    notifyListeners();
  }

  /// ลากช่อง Live data ไปวางบนช่อง target (ลากไปข้างหน้า = หลัง target · ถอยหลัง = หน้า target)
  void moveLivePin(String name, String target) {
    final l = List<String>.from(livePins);
    final from = l.indexOf(name), to = l.indexOf(target);
    if (from < 0 || to < 0 || from == to) return;
    l.removeAt(from);
    l.insert(from < to ? l.indexOf(target) + 1 : l.indexOf(target), name);
    _p.setStringList('livePins', l);
    notifyListeners();
  }

  List<String> get liveRows =>
      _p.getStringList('liveRows') ?? const ['RPM', 'SPEED', 'TPS', 'LOAD', 'AFR', 'BOOST', 'AIRFLOW', 'COOLANT', 'IAT', 'VOLT', 'TIMING', 'F.TRIM'];
  /// ค่าที่โชว์ในกราฟย่อของหน้า Live data
  List<String> get liveGraph => _p.getStringList('liveGraph') ?? const ['RPM', 'AFR', 'BOOST'];
  /// ช่วงเวลากราฟย่อ (วินาที)
  int get liveGraphSec => _i('liveGraphSec', 30);
  set liveGraphSec(int v) => _setI('liveGraphSec', v);
  /// หน้า Live data: ตัวหนังสือ/ตัวเลขสีขาวล้วน (ไม่ใช้สีประจำค่า)
  bool get liveWhite => _b('liveWhite', false);
  set liveWhite(bool v) => _setB('liveWhite', v);

  /// สีที่ตั้งเองในหน้า Live data (ชื่อค่า → ARGB) · ไม่ตั้ง = สีขาว
  Map<String, int> get liveColors {
    final m = <String, int>{};
    for (final x in _s('liveColors', '').split('|')) {
      final i = x.lastIndexOf(':');
      if (i > 0) {
        final v = int.tryParse(x.substring(i + 1));
        if (v != null) m[x.substring(0, i)] = v;
      }
    }
    return m;
  }

  void setLiveColor(String name, int? argb) {
    final m = liveColors;
    if (argb == null) {
      m.remove(name);
    } else {
      m[name] = argb;
    }
    _p.setString('liveColors', m.entries.map((e) => '${e.key}:${e.value}').join('|'));
    notifyListeners();
  }

  void resetLiveColors() {
    _p.remove('liveColors');
    notifyListeners();
  }

  /// เลือกทั้งหมด / ไม่เลือกเลย (key = livePins / liveRows / liveGraph) · ค่าที่เพิ่มต่อท้ายตามลำดับรายการ
  void setLiveAll(String key, List<String> names, bool on) {
    final cur = key == 'livePins' ? livePins : key == 'liveRows' ? liveRows : liveGraph;
    final l = List<String>.from(cur)..removeWhere(names.contains);
    if (on) {
      l
        ..clear()
        ..addAll(cur)
        ..addAll(names.where((n) => !cur.contains(n)));
    }
    _p.setStringList(key, l);
    notifyListeners();
  }

  void setLiveGraph(String name, bool on) {
    final l = List<String>.from(liveGraph)..remove(name);
    if (on) l.add(name);
    _p.setStringList('liveGraph', l);
    notifyListeners();
  }

  /// คืนสีประจำค่าทั้งหมดเป็นค่าเริ่มต้น
  void resetLogColors() {
    _p.remove('logColors');
    notifyListeners();
  }

  void setLive(String name, {bool? pin, bool? row}) {
    if (pin != null) {
      final l = List<String>.from(livePins)..remove(name);
      if (pin) l.add(name);
      _p.setStringList('livePins', l);
    }
    if (row != null) {
      final l = List<String>.from(liveRows)..remove(name);
      if (row) l.add(name);
      _p.setStringList('liveRows', l);
    }
    notifyListeners();
  }

  // ---------- สไตล์ช่องตัวเลข (หน้า Live data / แดชบอร์ดจูน) ----------
  /// เปิดใช้สไตล์ช่องแบบใหม่ (ปิด = แบบเดิม)
  // ---------- ธีมหน้าตาโปรแกรม (คอม) — ดู lib/ui/ui_theme.dart ----------
  //  คีย์ชุดใหม่ (…2): ทุกเครื่องเริ่มที่หน้าตา Didislivelog (ดำคาร์บอน + ส้ม · Kanit · สีตารางเดิม) ไม่ติดค่าที่เคยลองตั้ง
  int get uiTheme => _i('uiTheme2', 0);
  set uiTheme(int v) => _setI('uiTheme2', v);
  int get uiScale => _i('uiScale', 100); // % ขนาดตัวหนังสือทั้งโปรแกรม
  set uiScale(int v) => _setI('uiScale', v);
  int get uiFont => _i('uiFont2', 1); // 0 ปกติ · 1 Kanit · 2 Prompt · 3 Sarabun
  set uiFont(int v) => _setI('uiFont2', v);
  int get uiNum => _i('uiNum', 0); // ตัวเลข: 0 ตามธีม · 1 ปกติ · 2 monospace
  set uiNum(int v) => _setI('uiNum', v);
  int get uiHead => _i('uiHead', 0); // หัวข้อแผง: 0 เต็มแถบ · 1 เส้นใต้
  set uiHead(int v) => _setI('uiHead', v);
  int get uiHeat => _i('uiHeat2', 0); // สีตาราง: 0 ฟ้า-เขียว-เหลือง-แดง · 1 น้ำเงิน-ขาว-แดง · 2 เขียว-เหลือง-แดง · 3 สีเดียวไล่เข้ม
  set uiHeat(int v) => _setI('uiHeat2', v);
  /// สีที่ตั้งเอง (ทับธีม) · 0 = ตามธีม · key: bg panel head accent text
  int uiColor(String k) => _i('uiC2_$k', 0);
  void setUiColor(String k, int v) => _setI('uiC2_$k', v);
  void resetUiColors() {
    for (final k in const ['bg', 'panel', 'head', 'accent', 'text']) {
      _p.remove('uiC2_$k');
    }
    notifyListeners();
  }

  /// หน้าจูน: พับแผงขวา (ช่องปัจจุบัน) · แผงล่าง (Tuning / Protection / TPS / กราฟ) · แถบตัวเลขล่างสุด
  bool get tuneSideOpen => _b('tuneSideOpen', true);
  set tuneSideOpen(bool v) => _setB('tuneSideOpen', v);
  bool get tuneLowOpen => _b('tuneLowOpen', true);
  set tuneLowOpen(bool v) => _setB('tuneLowOpen', v);
  bool get tuneStripOpen => _b('tuneStripOpen', true);
  set tuneStripOpen(bool v) => _setB('tuneStripOpen', v);
  /// หน้า Live Data: แถบเลือกค่าด้านซ้าย เปิด / พับเก็บ
  bool get liveSideOpen => _b('liveSideOpen', true);
  /// หน้า Live Data: ตาราง Min/Avg/Max ด้านขวา · กราฟด้านล่าง เปิด / พับ
  bool get liveTableOpen => _b('liveTableOpen', true);
  set liveTableOpen(bool v) => _setB('liveTableOpen', v);
  bool get liveGraphOpen => _b('liveGraphOpen', true);
  set liveGraphOpen(bool v) => _setB('liveGraphOpen', v);
  set liveSideOpen(bool v) => _setB('liveSideOpen', v);
  /// หน้า Live Data: กลุ่ม "ค่า OBD II ทั่วไป" ในแถบเลือกค่า เปิด / พับ (พับ = โชว์แค่ค่าที่เลือกใช้อยู่)
  bool get liveObdOpen => _b('liveObdOpen', true);
  set liveObdOpen(bool v) => _setB('liveObdOpen', v);
  bool get tileStyleOn => _b('tileStyleOn', false);
  set tileStyleOn(bool v) => _setB('tileStyleOn', v);
  /// ขนาดตัวเลข 0 เล็ก · 1 ปกติ · 2 ใหญ่ · ฟอนต์ 0 หนา · 1 ตัวเลขดิจิทัล (monospace) · 2 บาง
  /// ขนาดช่อง Live Data: 0 ใหญ่ (เดิม) · 1 กลาง · 2 เล็กมีชื่อ · 3 แถวรายการ
  int get liveTileSize => _i('liveTileSize', 0);
  set liveTileSize(int v) => _setI('liveTileSize', v);
  int get tileNumSize => _i('tileNumSize', 1);
  set tileNumSize(int v) => _setI('tileNumSize', v);
  int get tileNumFont => _i('tileNumFont', 1);
  set tileNumFont(int v) => _setI('tileNumFont', v);

  Map<String, String> _kv(String key) {
    final m = <String, String>{};
    for (final x in _s(key, '').split('|')) {
      final i = x.indexOf('=');
      if (i > 0) m[x.substring(0, i)] = x.substring(i + 1);
    }
    return m;
  }

  void _setKv(String key, Map<String, String> m) {
    _p.setString(key, m.entries.map((e) => '${e.key}=${e.value}').join('|'));
    notifyListeners();
  }

  /// แบบช่องของแต่ละค่า: A เรียบ · B มินิกราฟ · C แถบระดับ · D สีพื้นตามเกณฑ์ · E แถบโซนสี · F แถบ LED
  String tileStyle(String name) => _kv('tileStyles')[name] ?? 'A';
  /// กล่อง ECU แต่ง: 0 = กล่องเดิม (OBD / Honda) · 1 = Link (Generic Dash) · 2 = MaxxECU (Default) · 3 = FuelTech (FTCAN 2.0)
  ///  Superlink ฟังสตรีมจากกล่องอย่างเดียว แทนการถาม OBD
  int get ecuKind => _i('ecuKind', 0).clamp(0, 6); // 4 = หาเอง · 5 Haltech · 6 MoTeC
  set ecuKind(int v) => _setI('ecuKind', v);
  bool get linkEcu => ecuKind != 0;
  int get linkId => _i('linkId', 1000);
  set linkId(int v) => _setI('linkId', v);
  int get maxxId => _i('maxxId', 0x520);
  set maxxId(int v) => _setI('maxxId', v);

  /// พรีเซ็ตค่า Honda ที่บันทึกเอง: ชื่อ → key คั่นด้วย ,
  Map<String, List<String>> get hondaPresets => {for (final e in _kv('hondaPresets').entries) e.key: e.value.split(',').where((x) => x.isNotEmpty).toList()};
  void setHondaPreset(String name, List<String>? keys) {
    final kv = _kv('hondaPresets');
    if (keys == null) {
      kv.remove(name);
    } else {
      kv[name.replaceAll(RegExp(r'[|=,]'), ' ').trim()] = keys.join(',');
    }
    _setKv('hondaPresets', kv);
  }

  /// พรีเซ็ตหน้า Live Data (เปลี่ยนรถตอนจูน): ชื่อ → ค่าที่ปัก / ตาราง / กราฟ / สี / สไตล์ช่อง / ช่วงกราฟ (+ กล่อง ECU ถ้าเลือก)
  Map<String, Map<String, dynamic>> get livePresets {
    try {
      final m = jsonDecode(_s('livePresets', '{}'));
      if (m is Map) return {for (final e in m.entries) if (e.value is Map) '${e.key}': Map<String, dynamic>.from(e.value as Map)};
    } catch (_) {}
    return {};
  }

  void setLivePreset(String name, Map<String, dynamic>? v) {
    final m = livePresets;
    if (v == null) {
      m.remove(name);
    } else {
      m[name.trim()] = v;
    }
    _p.setString('livePresets', jsonEncode(m));
    notifyListeners();
  }

  /// พรีเซ็ตที่ใช้อยู่ล่าสุด (โชว์ในเมนู · บันทึกทับ)
  String get livePresetCur => _s('livePresetCur', '');
  set livePresetCur(String v) {
    _p.setString('livePresetCur', v);
    notifyListeners();
  }

  Map<String, dynamic> liveSnapshot({bool ecu = false}) => {
        'pins': livePins,
        'rows': liveRows,
        'graph': liveGraph,
        'sec': liveGraphSec,
        'colors': _s('liveColors', ''),
        'tiles': _s('tileStyles', ''),
        // ของประจำรถ: ค่า Honda ที่เลือก (ช่อง HONDA 1-24) + รุ่น / กล่อง / ผลสแกน / ชื่อที่ตั้งเอง · Custom PID 4 ช่อง · เกียร์
        //  (เดิมไม่ได้บันทึก → เปลี่ยนพรีเซ็ตแล้วช่อง HONDA ยังเป็นค่าของรถคันเดิม)
        'honda': {
          'sel': hondaSel,
          'model': hondaModel,
          'addr': hondaAddr,
          'scan': hondaScan,
          'names': _s('hondaNames', ''),
        },
        'cp': [for (var i = 0; i < nCustom; i++) _s('cp$i', '{}')],
        'gears': _p.getStringList('gears') ?? const <String>[],
        'gearType': gearType,
        if (ecu) ...{'ecuKind': ecuKind, 'linkId': linkId, 'maxxId': maxxId},
      };

  void applyLive(Map<String, dynamic> p) {
    List<String>? l(String k) => p[k] is List ? [for (final x in p[k] as List) '$x'] : null;
    final pins = l('pins'), rows = l('rows'), graph = l('graph');
    if (pins != null) _p.setStringList('livePins', pins);
    if (rows != null) _p.setStringList('liveRows', rows);
    if (graph != null) _p.setStringList('liveGraph', graph);
    if (p['sec'] is int) _p.setInt('liveGraphSec', p['sec'] as int);
    if (p['colors'] is String) _p.setString('liveColors', p['colors'] as String);
    if (p['tiles'] is String) _p.setString('tileStyles', p['tiles'] as String);
    if (p['ecuKind'] is int) _p.setInt('ecuKind', (p['ecuKind'] as int).clamp(0, 6));
    if (p['linkId'] is int) _p.setInt('linkId', p['linkId'] as int);
    if (p['maxxId'] is int) _p.setInt('maxxId', p['maxxId'] as int);
    final h = p['honda'];
    if (h is Map && !kToyota) {
      if (h['sel'] is List) _p.setStringList('hondaSel', [for (final x in h['sel'] as List) '$x'].take(nHonda).toList());
      if (h['model'] is String) _p.setString('hondaModel', h['model'] as String);
      if (h['addr'] is String) _p.setString('hondaAddr', h['addr'] as String);
      if (h['scan'] is String) _p.setString('hondaScan', h['scan'] as String);
      if (h['names'] is String) _p.setString('hondaNames', h['names'] as String);
    }
    final cp = p['cp'];
    if (cp is List) {
      for (var i = 0; i < nCustom && i < cp.length; i++) {
        if (cp[i] is String) _p.setString('cp$i', cp[i] as String);
      }
      _cpCache.clear();
    }
    final g = l('gears');
    if (g != null && g.isNotEmpty) _p.setStringList('gears', g);
    if (p['gearType'] is int) _p.setInt('gearType', p['gearType'] as int);
    notifyListeners();
  }

  /// สเกลแกนตั้งกำหนดเองของหน้า Lap log composition: ชื่อค่า → lo,hi
  Map<String, String> get lcScale => _kv('lcScale');
  void setLcScale(String name, (double, double)? r) {
    final kv = _kv('lcScale');
    final k = name.replaceAll(RegExp(r'[|=]'), ' ');
    if (r == null) {
      kv.remove(k);
    } else {
      kv[k] = '${r.$1},${r.$2}';
    }
    _setKv('lcScale', kv);
  }

  /// แถว Engine Protection ที่เปลี่ยนเอง: ลำดับแถว → "ชื่อค่า;ge|le;เกณฑ์"
  Map<String, String> get protRows => _kv('protRows');
  void setProtRow(int row, String? v) {
    final kv = _kv('protRows');
    if (v == null) {
      kv.remove('$row');
    } else {
      kv['$row'] = v;
    }
    _setKv('protRows', kv);
  }

  /// แถว Tuning ในหน้าจูนที่เปลี่ยนเอง: ลำดับแถว → ชื่อค่า (GMetric)
  Map<String, String> get tuneRows => _kv('tuneRows');
  void setTuneRow(int row, String? metric) {
    final kv = _kv('tuneRows');
    if (metric == null) {
      kv.remove('$row');
    } else {
      kv['$row'] = metric;
    }
    _setKv('tuneRows', kv);
  }

  /// ชื่อที่ตั้งเองของค่า Honda (key เช่น 2612:VTCANGL / CALC:BOOST) · ว่าง = ใช้ชื่อเดิม
  String? hondaName(String key) => _kv('hondaNames')[key];
  void setHondaName(String key, String name) {
    final kv = _kv('hondaNames');
    if (name.trim().isEmpty) {
      kv.remove(key);
    } else {
      kv[key] = name.replaceAll(RegExp(r'[|=]'), ' ').trim();
    }
    _setKv('hondaNames', kv);
  }
  /// สเกลแกนตั้งแบบกำหนดเองของกราฟ log (ต่อค่า) · null = อัตโนมัติ
  (double, double)? logScale(int m) {
    final v = _kv('logScale')['$m'];
    if (v == null) return null;
    final p = v.split(',');
    final a = double.tryParse(p[0]), b = p.length > 1 ? double.tryParse(p[1]) : null;
    return a == null || b == null || b <= a ? null : (a, b);
  }

  void setLogScale(int m, (double, double)? r) {
    final kv = _kv('logScale');
    if (r == null) {
      kv.remove('$m');
    } else {
      kv['$m'] = '${r.$1},${r.$2}';
    }
    _setKv('logScale', kv);
  }
  void setTileStyle(String name, String st) => _setKv('tileStyles', _kv('tileStyles')..[name] = st);

  /// เกณฑ์สี: (ต่ำกว่า = ฟ้า, เตือน ≥ = เหลือง, อันตราย ≥ = แดง) · null = ไม่ใช้ข้อนั้น
  static const _zoneDef = <String, String>{
    'RPM': ',6000,7000',
    'COOLANT': ',100,105',
    'IAT': ',50,60',
    'VOLT': '12.0,,',
    'AFR': '11.0,13.2,14.0',
    'BOOST': ',1.0,1.3',
    'TPS': ',,',
  };
  (double?, double?, double?) tileZone(String name) {
    final v = (_kv('tileZones')[name] ?? _zoneDef[name] ?? ',,').split(',');
    double? d(int k) => k < v.length ? double.tryParse(v[k].trim()) : null;
    return (d(0), d(1), d(2));
  }

  void setTileZone(String name, double? low, double? warn, double? danger) =>
      _setKv('tileZones', _kv('tileZones')..[name] = '${low ?? ''},${warn ?? ''},${danger ?? ''}');

  // ---------- กราฟ (หน้า Timeplot / Live data / แดชบอร์ดจูน) ----------
  /// Smooth: 0 ปิด · 1 เบา · 2 กลาง · 3 มาก
  int get graphSmooth => _i('graphSmooth', 0);
  set graphSmooth(int v) => _setI('graphSmooth', v);
  /// ความหนาเส้น ×10 (เช่น 15 = 1.5)
  int get graphLineW10 => _i('graphLineW10', 15);
  set graphLineW10(int v) => _setI('graphLineW10', v);
  /// ความหนาเส้นเหลือง (เคอร์เซอร์) ×10
  int get graphCursorW10 => _i('graphCursorW10', 20);
  set graphCursorW10(int v) => _setI('graphCursorW10', v);

  // ---------- Logger Layout ของหน้า Timeplot ----------
  String get logLayout => _s('logLayout', 'Default (แยกทุกค่า)');
  set logLayout(String v) {
    _p.setString('logLayout', v);
    notifyListeners();
  }

  String get logLayoutsJson => _s('logLayouts', '[]');
  set logLayoutsJson(String v) {
    _p.setString('logLayouts', v);
    notifyListeners();
  }

  // ---------- เตือนเพิ่ม: แบต · หัวฉีด ----------
  /// แบตต่ำกว่า (V ×10) · 0 = ปิด
  int get dAlertVolt10 => _i('dAlertVolt10', 120);
  set dAlertVolt10(int v) => _setI('dAlertVolt10', v);
  /// Injector Duty ≥ (%) · 0 = ปิด
  int get dAlertDuty => _i('dAlertDuty', 85);
  set dAlertDuty(int v) => _setI('dAlertDuty', v);
  /// Injector PW ≥ (ms ×10) · 0 = ปิด
  int get dAlertInjMs10 => _i('dAlertInjMs10', 0);
  set dAlertInjMs10(int v) => _setI('dAlertInjMs10', v);

  // ---------- ข้อมูลรถ / งานจูน (คอม) — ทะเบียนใช้ runCar ----------
  String get sessModel => _s('sessModel', '');
  set sessModel(String v) {
    _p.setString('sessModel', v);
    notifyListeners();
  }

  String get sessCustomer => _s('sessCustomer', '');
  set sessCustomer(String v) {
    _p.setString('sessCustomer', v);
    notifyListeners();
  }

  String get sessNote => _s('sessNote', '');
  set sessNote(String v) {
    _p.setString('sessNote', v);
    notifyListeners();
  }

  // ---------- อัด log อัตโนมัติ (คอม) ----------
  bool get autoRecOn => _b('autoRecOn', false);
  set autoRecOn(bool v) => _setB('autoRecOn', v);
  int get autoRecRpm => _i('autoRecRpm', 3000);
  set autoRecRpm(int v) => _setI('autoRecRpm', v);
  int get autoRecTps => _i('autoRecTps', 90);
  set autoRecTps(int v) => _setI('autoRecTps', v);
  int get autoRecMap => _i('autoRecMap', 95);
  set autoRecMap(int v) => _setI('autoRecMap', v);

  /// หยุดเมื่อคันเร่ง < ค่านี้ ต่อเนื่อง autoRecHold วินาที
  int get autoRecStopTps => _i('autoRecStopTps', 20);
  set autoRecStopTps(int v) => _setI('autoRecStopTps', v);
  int get autoRecHold => _i('autoRecHold', 2);
  set autoRecHold(int v) => _setI('autoRecHold', v);

  // ---------- แจ้งเตือนบนจอคอม ----------
  bool get dAlertOn => _b('dAlertOn', true);
  set dAlertOn(bool v) => _setB('dAlertOn', v);
  bool get dAlertSound => _b('dAlertSound', true);
  set dAlertSound(bool v) => _setB('dAlertSound', v);
  /// knock retard ≥ ค่านี้ (องศา ×10) · AFR บาง ≥ (×10) ตอนคันเร่งสุด · น้ำ ≥ · IAT ≥ · 0 = ปิดข้อนั้น
  int get dAlertKnock10 => _i('dAlertKnock10', 10);
  set dAlertKnock10(int v) => _setI('dAlertKnock10', v);
  int get dAlertLean10 => _i('dAlertLean10', 132);
  set dAlertLean10(int v) => _setI('dAlertLean10', v);
  int get dAlertEct => _i('dAlertEct', 105);
  set dAlertEct(int v) => _setI('dAlertEct', v);
  /// รอบเครื่อง ≥ (0 = ปิด)
  int get dAlertRpm => _i('dAlertRpm', 0);
  set dAlertRpm(int v) => _setI('dAlertRpm', v);
  int get dAlertIat => _i('dAlertIat', 60);
  set dAlertIat(int v) => _setI('dAlertIat', v);

  // ---------- เป้า AFR ของตาราง Live data (ต่อคอลัมน์ MAP / TPS) ----------
  Map<int, double> afrTargets(String axis) {
    final m = <int, double>{};
    for (final x in _s('afrTgt$axis', '').split(',')) {
      final p = x.split(':');
      if (p.length == 2) {
        final k = int.tryParse(p[0]), v = double.tryParse(p[1]);
        if (k != null && v != null) m[k] = v;
      }
    }
    return m;
  }

  void setAfrTarget(String axis, int col, double? v) {
    final m = afrTargets(axis);
    if (v == null) {
      m.remove(col);
    } else {
      m[col] = v;
    }
    _p.setString('afrTgt$axis', m.entries.map((e) => '${e.key}:${e.value}').join(','));
    notifyListeners();
  }

  /// ทะเบียน / ชื่อรถ ล่าสุดที่ใช้ตั้งชื่อรอบวิ่ง (โฟลเดอร์ log)
  String get runCar => _s('runCar', '');
  set runCar(String v) {
    _p.setString('runCar', v);
    notifyListeners();
  }

  /// สีเส้นกราฟในหน้า Timeplot: "ดัชนีค่า:ARGB,..." (ค่าที่ไม่ได้ตั้ง = สีตามลำดับ)
  Map<int, int> get logColors {
    final m = <int, int>{};
    for (final x in _s('logColors', '').split(',')) {
      final p = x.split(':');
      if (p.length == 2) {
        final k = int.tryParse(p[0]), v = int.tryParse(p[1]);
        if (k != null && v != null) m[k] = v;
      }
    }
    return m;
  }

  void setLogColor(int metric, int? argb) {
    final m = logColors;
    if (argb == null) {
      m.remove(metric);
    } else {
      m[metric] = argb;
    }
    _p.setString('logColors', m.entries.map((e) => '${e.key}:${e.value}').join(','));
    notifyListeners();
  }

  String get c3PairName => _s('c3PairName', '');
  set c3PairName(String v) {
    _p.setString('c3PairName', v);
    notifyListeners();
  }

  /// ต่อ C3 ทาง WiFi แทน Bluetooth (จอรถที่ไม่มี BLE — C3 กับจอต่อฮอตสปอตเดียวกัน)
  bool get c3Wifi => c3Link == 1;
  set c3Wifi(bool v) => c3Link = v ? 1 : 0;

  /// ช่องทางต่อ Superlink: 0 = Bluetooth BLE · 1 = WiFi (ฮอตสปอต) · 2 = Bluetooth ธรรมดา (ESP32 รุ่นแรกเท่านั้น)
  ///   3 = สาย USB (แอนดรอยด์: จอเป็น USB host · Windows: พอร์ต COM)
  int get c3Link {
    if (kDesktop) {
      final d = _p.getInt('c3Link') ?? 3; // คอม: 3 = สาย USB (ค่าเริ่มต้น) · 0 = BLE · 1 = WiFi (ไม่มี SPP)
      return d == 0 || d == 1 ? d : 3;
    }
    final v = _p.getInt('c3Link') ?? ((_p.getBool('c3Wifi') ?? false) ? 1 : 0);
    if (v == 3 && kLivelog) return 0; // Didislivelog ไม่มีหน้าเลือกช่องทาง
    return v >= 0 && v <= 3 ? v : 0;
  }
  set c3Link(int v) => _setI('c3Link', v);

  /// Windows: พอร์ต COM ของ Superlink ('' = หาเอง) / ของ ELM327 USB + ความเร็วพอร์ต ELM327
  String get c3ComPort => _s('c3ComPort', '');
  set c3ComPort(String v) {
    _p.setString('c3ComPort', v);
    notifyListeners();
  }

  String get elmComPort => _s('elmComPort', '');
  set elmComPort(String v) {
    _p.setString('elmComPort', v);
    notifyListeners();
  }

  /// สาย J2534 (OpenPort 2.0 ฯลฯ): DLL ไดรเวอร์ที่เลือก · ว่าง = เลือก OpenPort/Tactrix ให้เอง
  String get j2534Dll => _s('j2534Dll', '');
  set j2534Dll(String v) {
    _p.setString('j2534Dll', v);
    notifyListeners();
  }

  int get elmBaud => _i('elmBaud', 38400);
  set elmBaud(int v) => _setI('elmBaud', v);

  /// ตัว Superlink (ESP32) ที่จับคู่บลูทูธไว้ในเครื่อง — ใช้กับ Bluetooth ธรรมดา
  String get c3SppAddr => _s('c3SppAddr', '');
  String get c3SppName => _s('c3SppName', '');
  void setC3Spp(String name, String addr) {
    _p.setString('c3SppName', name);
    _p.setString('c3SppAddr', addr);
    notifyListeners();
  }
  String get c3WifiSsid => _s('c3WifiSsid', '');
  set c3WifiSsid(String v) => _p.setString('c3WifiSsid', v);
  /// WiFi ของ Superlink: false = ต่อฮอตสปอตมือถือ · true = Superlink ปล่อย WiFi เอง
  bool get c3WifiAp => _b('c3WifiAp', false);
  set c3WifiAp(bool v) => _setB('c3WifiAp', v);

  String get c3Token => _s('c3Token', '');
  set c3Token(String v) => _p.setString('c3Token', v);

  /// แผนที่หน้าสนาม GPS: 0 ไม่มี · 1 มืด · 2 ถนน · 3 ดาวเทียม
  int get lapMap => _i('lapMap', 1);
  set lapMap(int v) => _setI('lapMap', v);

  int get maxRpm => _i('maxRpm', 8000);
  set maxRpm(int v) => _setI('maxRpm', v);

  int get redline => _i('redline', 7000);
  set redline(int v) => _setI('redline', v);

  int get shiftStart => _i('shiftStart', 5000);
  set shiftStart(int v) => _setI('shiftStart', v);

  int get maxSpeed => _i('maxSpeed', 240);
  set maxSpeed(int v) => _setI('maxSpeed', v);

  /// AFR = lambda x stoich (14.7 เบนซิน, E20 13.8, E85 9.8, ดีเซล 14.5) เก็บ x10
  int get afrStoich10 => _i('afrStoich10', 147);
  set afrStoich10(int v) => _setI('afrStoich10', v);

  int get ectWarn => _i('ectWarn', 105);
  set ectWarn(int v) => _setI('ectWarn', v);

  bool get keepScreenOn => _b('keepScreenOn', true);
  set keepScreenOn(bool v) => _setB('keepScreenOn', v);

  bool get flip => _b('flip', false);
  set flip(bool v) => _setB('flip', v);

  /// หน้าที่เปิดค้างไว้ล่าสุด (ไม่ notify เพื่อไม่ให้ทั้งแอป rebuild)
  // ---------- Didi Launcher ----------
  /// แบบเกจใหญ่: 0 โค้ง · 1 เข็ม · 2 แท่ง LED · 3 ตัวเลข + ไฟเปลี่ยนเกียร์
  /// พื้นหลัง: 0 ดำสนิท · 1 ไล่สีเข้ม · 2 คาร์บอน · 3 กริดเทคนิค · 4 รูปของฉัน (เบลอ + ทำมืด)
  int get lnBg => _i('lnBg', 0).clamp(0, 4);
  set lnBg(int v) => _setI('lnBg', v);
  String get lnBgPath => _s('lnBgPath', '');
  set lnBgPath(String v) => _setStrN('lnBgPath', v);
  /// ความมืดทับรูป 0..80 (%)
  int get lnBgDim => _i('lnBgDim', 55).clamp(0, 80);
  set lnBgDim(int v) => _setI('lnBgDim', v);
  /// การ์ดขวาบน: 0 เพลง · 1 GIF
  int get lnCard => _i('lnCard', 0).clamp(0, 1);
  set lnCard(int v) => _setI('lnCard', v);
  /// GIF ในการ์ด (path ในแอป บรรทัดละไฟล์)
  List<String> get lnGifs => _s('lnGifs', '').split('\n').where((e) => e.isNotEmpty).toList();
  set lnGifs(List<String> v) => _setStrN('lnGifs', v.join('\n'));
  /// ชุดภาพ GIF แยกช่อง: k 0 = กรอบหลัก · 1 = กรอบเล็ก (Showcase)
  String _gk(String b, int k) => k == 0 ? b : '$b$k';
  List<String> lnGifsK(int k) => _s(_gk('lnGifs', k), '').split('\n').where((e) => e.isNotEmpty).toList();
  void setLnGifsK(int k, List<String> v) => _setStrN(_gk('lnGifs', k), v.join('\n'));
  bool lnGifRandK(int k) => _b(_gk('lnGifRand', k), true);
  void setLnGifRandK(int k, bool v) => _setB(_gk('lnGifRand', k), v);
  int lnGifSecK(int k) => _i(_gk('lnGifSec', k), 30);
  void setLnGifSecK(int k, int v) => _setI(_gk('lnGifSec', k), v);
  /// ฟอนต์ลายเซ็น DESIGN BY DIDISSNAP.
  String get lnBrandFont => _s('lnBrandFont', 'Michroma');
  /// Didi Launcher Showcase: ช่องเล็กล่างซ้าย 0 = ภาพ GIF · 1 = แผนที่
  /// เวลาเปิดเครื่องครั้งล่าสุด (นาที epoch) · ใช้แยก "เปิดเครื่อง" กับ "แอปถูกเปิดใหม่"
  /// หน้าหลักทำงานอยู่ล่าสุดเมื่อไร (วินาที epoch · อัปเดตทุก 20 วิ) — แยก "สตาร์ทรถ" กับ "ระบบเปิดแอปใหม่ระหว่างใช้"
  int get lnAliveAt => _i('lnAliveAt', 0);
  set lnAliveAt(int v) => _p.setInt('lnAliveAt', v); // ไม่แจ้ง listener (เขียนบ่อย)
  /// Showcase ช่องรูปใหญ่: 0 = ภาพ GIF · 1 = แผนที่
  int get lnBigCard => _i('lnBig', 0).clamp(0, 1);
  set lnBigCard(int v) => _setI('lnBig', v);
  int get lnSmallCard => _i('lnSm', 0).clamp(0, 1);
  set lnSmallCard(int v) => _setI('lnSm', v);
  int get lnMapZoom => _i('lnMz', 16).clamp(12, 18);
  set lnMapZoom(int v) => _setI('lnMz', v);
  int get lnMapStyle => _i('lnMst', 1).clamp(1, 3);
  set lnMapStyle(int v) => _setI('lnMst', v);
  String get lnMapApp => _s('lnMapApp', '');
  set lnMapApp(String v) => _setStrN('lnMapApp', v);
  set lnBrandFont(String v) => _setStrN('lnBrandFont', v);
  bool get lnGifRand => _b('lnGifRand', true);
  set lnGifRand(bool v) => _setB('lnGifRand', v);
  /// เปลี่ยนภาพทุก ๆ กี่วินาที (0 = ไม่เปลี่ยนเอง แตะเพื่อเปลี่ยน)
  int get lnGifSec => _i('lnGifSec', 30);
  set lnGifSec(int v) => _setI('lnGifSec', v);
  /// สไตล์แผง: 0 เรียบ · 1 กระจกฝ้า · 2 นูน-จม · 3 ขอบไฟนีออน
  int get lnFx => _i('lnFx', 0).clamp(0, 3);
  // ---- Didi Launcher ลูกเล่นเกจ (ก1–ก6) / ช่องค่า (ค1–ค6)
  bool get lnFxShift => _b('lnFxShift', true);
  set lnFxShift(bool v) => _setB('lnFxShift', v);
  bool get lnFxSweep => _b('lnFxSweep', true);
  set lnFxSweep(bool v) => _setB('lnFxSweep', v);
  bool get lnFxTrail => _b('lnFxTrail', true);
  set lnFxTrail(bool v) => _setB('lnFxTrail', v);
  bool get lnFxPeak => _b('lnFxPeak', true);
  set lnFxPeak(bool v) => _setB('lnFxPeak', v);
  bool get lnFxPulse => _b('lnFxPulse', true);
  set lnFxPulse(bool v) => _setB('lnFxPulse', v);
  bool get lnFxGear => _b('lnFxGear', false);
  set lnFxGear(bool v) => _setB('lnFxGear', v);
  bool get lnFxWarn => _b('lnFxWarn', true);
  set lnFxWarn(bool v) => _setB('lnFxWarn', v);
  bool get lnFxSpark => _b('lnFxSpark', true);
  set lnFxSpark(bool v) => _setB('lnFxSpark', v);
  bool get lnFxRoll => _b('lnFxRoll', false);
  set lnFxRoll(bool v) => _setB('lnFxRoll', v);
  bool get lnFxBand => _b('lnFxBand', true);
  set lnFxBand(bool v) => _setB('lnFxBand', v);
  bool get lnFxMm => _b('lnFxMm', false);
  set lnFxMm(bool v) => _setB('lnFxMm', v);
  bool get lnFxFlip => _b('lnFxFlip', true);
  set lnFxFlip(bool v) => _setB('lnFxFlip', v);
  // ---- Didi Launcher รูปในช่องค่า (คลังรูป · แจกอัตโนมัติ · ท่าตามสถานะ · ตั้งทีละช่อง)
  bool get lnPicOn => _b('lnPicOn', false);
  set lnPicOn(bool v) => _setB('lnPicOn', v);
  bool get lnPicAuto => _b('lnPicAuto', true);
  set lnPicAuto(bool v) => _setB('lnPicAuto', v);
  bool get lnPicState => _b('lnPicState', false);
  set lnPicState(bool v) => _setB('lnPicState', v);
  List<String> get lnPicLib => _s('lnPicLib', '').split('\n').where((e) => e.isNotEmpty).toList();
  set lnPicLib(List<String> v) => _setStrN('lnPicLib', v.join('\n'));
  /// รูปของช่อง / สถานะ: key = tile0..tile5 / alarm / warn / warm · '' = อัตโนมัติ · '-' = ไม่มีรูป · อื่น = path
  String lnPicFor(String key) => _s('lnPic_$key', '');
  void setLnPicFor(String key, String v) => _setStrN('lnPic_$key', v);
  /// ช่องค่าในหน้าปัด (กดค้างที่ช่อง → เลือกค่า): '' = ค่าเดิมของหน้า · 'm:<metric>' / 'lap:..' / 'gear' / 'clock'
  String pageSlot(String page, int i) => _s('ds_${page}_$i', '');
  void setPageSlot(String page, int i, String v) => _setStrN('ds_${page}_$i', v);
  bool get lnFps => _b('lnFps', false);
  /// ช่องขวาล่าง: 0 แอปใช้ประจำ · 1 ช่องเพลงเล็ก
  int get lnFavMode => _i('lnFavMode', 0).clamp(0, 1);
  set lnFavMode(int v) => _setI('lnFavMode', v);
  set lnFps(bool v) => _setB('lnFps', v);
  set lnFx(int v) => _setI('lnFx', v);
  int get lnGauge => _i('lnGauge', 0).clamp(0, 11);
  set lnGauge(int v) => _setI('lnGauge', v);
  /// ค่าในเกจใหญ่ / ตัวเลขใหญ่ / 4 ช่องเล็ก (ชื่อใน kGMetrics)
  String get lnGaugeM => _s('lnGaugeM', 'RPM');
  set lnGaugeM(String v) => _setStrN('lnGaugeM', v);
  String get lnBigM => _s('lnBigM', 'SPEED');
  set lnBigM(String v) => _setStrN('lnBigM', v);
  /// แถบแอปซ้ายของธีม Showcase: '@dash' หน้าปัด · '@lap' จับเวลา · '@all' แอปทั้งหมด · หรือชื่อแพ็กเกจแอป
  List<String> get lnRail => _p.getStringList('lnRail') ?? const ['@dash', 'com.google.android.apps.maps', 'com.android.settings'];
  set lnRail(List<String> v) => _p.setStringList('lnRail', v);
  List<String> get lnTiles {
    final l = _p.getStringList('lnTiles') ?? const ['COOLANT', 'BOOST', 'AFR', 'VOLT', 'TPS', 'IAT'];
    const def = ['COOLANT', 'BOOST', 'AFR', 'VOLT', 'TPS', 'IAT'];
    return [for (var i = 0; i < 6; i++) i < l.length ? l[i] : def[i]];
  }
  /// ธีมหน้าปัด: 0 เดิม · 1 Cockpit · 2 Arc band · 3 Night minimal · 4 Showcase (ทั้งหน้า: รูป/GIF + เกจ + เพลง/แอป + ค่า)
  int get lnTheme => _i('lnTheme', 0).clamp(0, 4);
  set lnTheme(int v) => _setI('lnTheme', v);
  /// ธีม Arc band / Night: ใช้เกจเข็มแทนแถบ
  bool get lnThemeNeedle => _b('lnThemeNeedle', false);
  set lnThemeNeedle(bool v) => _setB('lnThemeNeedle', v);
  /// สัญลักษณ์ค่าแบบไฟหน้าปัด
  bool get lnIcons => _b('lnIcons', true);
  set lnIcons(bool v) => _setB('lnIcons', v);
  /// พื้นหลังในกรอบ (k = dash / music / fav): 0 ไม่มี · 1 คาร์บอน · 2 อะลูมิเนียม · 3 รังผึ้ง · 4 รูปของฉัน
  int lnFrBg(String k) => _i('lnFrBg_$k', 0).clamp(0, 4);
  void setLnFrBg(String k, int v) => _setI('lnFrBg_$k', v);
  String lnFrImg(String k) => _s('lnFrImg_$k', '');
  void setLnFrImg(String k, String v) => _setStrN('lnFrImg_$k', v);
  int lnFrDim(String k) => _i('lnFrDim_$k', 55).clamp(0, 85);
  void setLnFrDim(String k, int v) => _setI('lnFrDim_$k', v);
  /// ธีม Showcase: จำนวนช่องค่ารถที่โชว์ 1..6 (ใช้ lnTiles ตัวแรกๆ)
  int get lnScN => _i('lnScN', 6).clamp(1, 6);
  set lnScN(int v) => _setI('lnScN', v.clamp(1, 6));
  /// เอาช่องที่ i ออก: เลื่อนค่าที่เหลือขึ้นมา (ค่าที่เอาออกไปต่อท้าย เผื่อเพิ่มกลับ)
  void removeLnScTile(int i) {
    final l = List<String>.from(lnTiles);
    l.add(l.removeAt(i));
    _p.setStringList('lnTiles', l);
    lnScN = lnScN - 1;
  }
  void setLnTile(int i, String v) {
    final l = List<String>.from(lnTiles);
    l[i] = v;
    _p.setStringList('lnTiles', l);
    notifyListeners();
  }
  /// แอปใช้ประจำ 4 ช่อง / ปุ่มลัด 4 ช่องในแถบล่าง (package · '' = ว่าง) · แอปเพลง
  List<String> get lnFav {
    final l = _p.getStringList('lnFav') ?? const ['com.google.android.apps.maps', '', '', ''];
    return [for (var i = 0; i < 4; i++) i < l.length ? l[i] : ''];
  }
  void setLnFav(int i, String v) {
    final l = List<String>.from(lnFav);
    l[i] = v;
    _p.setStringList('lnFav', l);
    notifyListeners();
  }
  List<String> get lnDock {
    final l = _p.getStringList('lnDock') ?? const ['com.google.android.apps.maps', '', '', 'com.android.settings'];
    return [for (var i = 0; i < 4; i++) i < l.length ? l[i] : ''];
  }
  void setLnDock(int i, String v) {
    final l = List<String>.from(lnDock);
    l[i] = v;
    _p.setStringList('lnDock', l);
    notifyListeners();
  }
  // ---------- ผู้ช่วยเตือน (พูดภาษาไทย + กล่องข้อความ) ----------
  bool get asOn => _b('asOn', false);
  set asOn(bool v) => _setB('asOn', v);
  /// พูดออกเสียง (ปิด = โชว์แค่กล่องข้อความ)
  bool get asVoice => _b('asVoice', true);
  set asVoice(bool v) => _setB('asVoice', v);
  /// น้ำเสียง: 0 สุภาพ · 1 เป็นกันเอง · 2 กวน ๆ · 3 ผู้ช่วยนักเรียน (ร่าเริง) · 4 รุ่นพี่สายชิล (ง่วง ๆ)
  int get asStyle => _i('asStyle', 1).clamp(0, 4);
  set asStyle(int v) => _setI('asStyle', v);
  /// ลงท้าย: 0 ครับ · 1 ค่ะ · 2 ไม่มี
  int get asEnd => _i('asEnd', 0).clamp(0, 2);
  set asEnd(int v) => _setI('asEnd', v);
  /// ความเร็วเสียงพูด % (50-200)
  int get asRate => _i('asRate', 100).clamp(50, 200);
  set asRate(int v) => _setI('asRate', v);
  /// ระดับเสียงพูด (สูง/ต่ำ) % (50-200)
  int get asPitch => _i('asPitch', 100).clamp(50, 200);
  set asPitch(int v) => _setI('asPitch', v);
  /// คำที่ผู้ช่วยใช้เรียกผู้ใช้ (น้ำเสียงผู้ช่วยนักเรียน / รุ่นพี่สายชิล)
  String get asCall => _s('asCall', 'เซนเซย์');
  set asCall(String v) => _setStrN('asCall', v);
  /// หน้าตากล่องข้อความ: 0 มืด · 1 ฟ้า-ขาว
  int get asTheme => _i('asTheme', 0).clamp(0, 1);
  /// ขนาดรูปตัวละครข้างกล่องข้อความ (px)
  int get asPicSize => _i('asPicSize', 120).clamp(60, 220);
  set asPicSize(int v) => _setI('asPicSize', v);
  set asTheme(int v) => _setI('asTheme', v);
  int get asVol => _i('asVol', 90).clamp(0, 100);
  set asVol(int v) => _setI('asVol', v);
  /// เตือนขับเร็วเกิน (km/h)
  int get asSpeedKmh => _i('asSpeedKmh', 120);
  set asSpeedKmh(int v) => _setI('asSpeedKmh', v);
  /// เตือนพักหลังขับต่อเนื่อง (นาที) · 0 = ปิด
  int get asRestMin => _i('asRestMin', 120);
  set asRestMin(int v) => _setI('asRestMin', v);
  /// เตือนน้ำมันเกียร์ / CVT ร้อน (°C)
  int get asCvtHot => _i('asCvtHot', 105);
  set asCvtHot(int v) => _setI('asCvtHot', v);
  /// เรื่องที่ปิดไว้ (key คั่นด้วย ,)
  bool asRule(String k) => !_s('asOff', '').split(',').contains(k);
  void setAsRule(String k, bool on) {
    final l = _s('asOff', '').split(',').where((e) => e.isNotEmpty && e != k).toList();
    if (!on) l.add(k);
    _setStrN('asOff', l.join(','));
  }
  /// รูป / GIF ตัวละครผู้ช่วย ('' = ไอคอน)
  String get asPic => _s('asPic', '');
  set asPic(String v) => _setStrN('asPic', v);
  String get lnMusic => _s('lnMusic', '');
  set lnMusic(String v) => _setStrN('lnMusic', v);
  void _setStrN(String k, String v) {
    _p.setString(k, v);
    notifyListeners();
  }

  int get startPage => _i('startPage', 0);
  set startPage(int v) {
    _p.setInt('startPage', v);
  }

  // ---------- เกียร์ (km/h ต่อ 1000 rpm) ----------
  List<double> get gearRatios {
    final l = _p.getStringList('gears');
    if (l == null || l.isEmpty) return List<double>.of(kDefaultGears);
    return l.map((e) => double.tryParse(e) ?? 10.0).toList();
  }

  set gearRatios(List<double> v) {
    _p.setStringList(
        'gears', v.map((e) => (e < 1 ? 1.0 : e).toStringAsFixed(2)).toList());
    notifyListeners();
  }

  /// ชนิดเกียร์: 0 ธรรมดา · 1 ออโต้ · 2 CVT
  int get gearType => _i('gearType', 0);
  set gearType(int v) => _setI('gearType', v);

  void resetGears() {
    _p.remove('gears');
    notifyListeners();
  }

  // ---------- หน้า GIF 1-5 ----------
  final Map<int, GifCfg> _gifCache = {};
  GifCfg gifCfg(int i) {
    final c = _gifCache[i];
    if (c != null) return c;
    GifCfg g;
    try {
      final j = jsonDecode(_s('gp$i', '{}'));
      g = GifCfg(j is Map<String, dynamic> ? j : <String, dynamic>{});
    } catch (_) {
      g = GifCfg(<String, dynamic>{});
    }
    return _gifCache[i] = g;
  }

  void setGifCfg(int i, GifCfg c) {
    _gifCache[i] = c;
    _p.setString('gp$i', jsonEncode(c.toJson()));
    notifyListeners();
  }

  // ---------- ส่งค่าให้จอ ESP32 CYD ทาง WiFi (โค้ด Kotlin อ่านค่านี้ด้วย: เปิด service ให้แอปทำงานเบื้องหลัง) ----------
  bool get cydLink => !kLivelog && _b('cydLink', true); // Didislivelog: ไม่มีส่งค่าให้จอ CYD
  set cydLink(bool v) => _setB('cydLink', v);

  // ---------- ไดโน (วัดแรงม้า/แรงบิด) ----------
  String get dynoCfg => _s('dynoCfg', '');
  set dynoCfg(String v) {
    _p.setString('dynoCfg', v);
    notifyListeners();
  }

  String get dynoRuns => _s('dynoRuns', '[]');
  set dynoRuns(String v) => _p.setString('dynoRuns', v);

  // ---------- รุ่นรถ Honda (ค่าเฉพาะ Honda ผ่าน Custom PID) ----------
  String get hondaModel => _s('hondaModel', 'jazz_gk');
  set hondaModel(String v) {
    _p.setString('hondaModel', v);
    notifyListeners();
  }

  /// address กล่องเครื่อง '' = ตามรุ่น
  String get hondaAddr => _s('hondaAddr', '');
  set hondaAddr(String v) {
    _p.setString('hondaAddr', v);
    notifyListeners();
  }

  List<String> get hondaParams => _p.getStringList('hondaParams') ?? const ['knrtd', 'tout', 'duty', 'vts'];
  set hondaParams(List<String> v) {
    _p.setStringList('hondaParams', v);
    notifyListeners();
  }

  // ---------- ค่า Honda แบบก้อน (สแกนรถ → เลือกค่า · 1 คำถามได้หลายค่า) ----------
  static const int nHonda = 24;

  /// ค่าที่เลือก "DID:SYMBOL" เช่น "2610:NE" · ตำแหน่ง = ช่อง HONDA 1..24
  List<String> get hondaSel => kToyota ? const [] : (_p.getStringList('hondaSel') ?? const []);
  set hondaSel(List<String> v) {
    _p.setStringList('hondaSel', v.take(nHonda).toList());
    notifyListeners();
  }

  /// เว้นระหว่างคำถามก้อน (ms) · ยิ่งน้อย ค่า Honda ยิ่งไว แต่ค่า OBD หลักช้าลง
  //  'hondaGap2': ค่าเริ่มต้นใหม่ = ถี่สุด (0) — เฟิร์มแวร์ 2026.12.06a ขึ้นไปสลับกับ OBD 1:1 ไม่แย่งรอบ/ความเร็ว
  int get hondaGap => _i('hondaGap2', 0);
  set hondaGap(int v) => _setI('hondaGap2', v);

  /// ผลสแกนล่าสุด (JSON: DID → จำนวนไบต์ / -1 ไม่ตอบ)
  String get hondaScan => _s('hondaScan', '');
  set hondaScan(String v) => _p.setString('hondaScan', v);
  /// ผลสแกนที่บันทึกไว้: เวลา (ms) + กล่องที่สแกน — เปิดครั้งต่อไปใช้ต่อได้เลย ไม่ต้องสแกนใหม่
  int get hondaScanAt => _i('hondaScanAt', 0);
  String get hondaScanAddr => _s('hondaScanAddr', '');
  void markHondaScan(String addr) {
    _p.setInt('hondaScanAt', DateTime.now().millisecondsSinceEpoch);
    _p.setString('hondaScanAddr', addr);
  }

  // ---------- Custom PID 4 ช่อง (แบบ Torque) ----------
  /// ช่อง Custom PID (1-4 เดิม + 5-12 ใหม่ · Superlink ต้องเฟิร์มแวร์ 2026.12.25 ขึ้นไปถึงจะถามช่อง 5-12)
  static const int nCustom = 12;
  final Map<int, CustomPid> _cpCache = {};
  CustomPid customPid(int i) {
    final c = _cpCache[i];
    if (c != null) return c;
    CustomPid g;
    try {
      final j = jsonDecode(_s('cp$i', '{}'));
      g = CustomPid(j is Map<String, dynamic> ? j : <String, dynamic>{});
    } catch (_) {
      g = CustomPid(<String, dynamic>{});
    }
    // Injector Duty โชว์ทศนิยม 2 ตำแหน่ง (ค่าที่ตั้งจากรุ่นเก่าเป็น 0)
    if (g.name.trim().toUpperCase() == 'INJ DUTY' && g.dec < 2) g.dec = 2;
    return _cpCache[i] = g;
  }

  void setCustomPid(int i, CustomPid c) {
    _cpCache[i] = c;
    _p.setString('cp$i', jsonEncode(c.toJson()));
    notifyListeners();
  }

  // ---------- อุณหภูมิน้ำมันเกียร์ CVT (ทดลอง: PID เฉพาะยี่ห้อ ส่งไปที่กล่องเกียร์) ----------
  bool get cvtTempOn => !kLivelog && _b('cvtTempOn', false);
  set cvtTempOn(bool v) => _setB('cvtTempOn', v);
  /// header ของกล่องเกียร์ (CAN 11 บิต) ปกติ 7E1 -> ตอบกลับ 7E9
  String get cvtHdr => _s('cvtHdr', '7E1');
  set cvtHdr(String v) {
    _p.setString('cvtHdr', v.toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), ''));
    notifyListeners();
  }
  /// คำสั่งเต็ม เช่น 22xxxx (UDS) หรือ 21xx (KWP)
  String get cvtReq => _s('cvtReq', '');
  set cvtReq(String v) {
    _p.setString('cvtReq', v.toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), ''));
    notifyListeners();
  }
  /// ค่า CVT ที่บันทึกไว้เอง (JSON list: n ชื่อ, h header, r คำสั่ง, b ไบต์, f สูตร)
  String get cvtMine => _s('cvtMine', '[]');
  set cvtMine(String v) {
    _p.setString('cvtMine', v);
    notifyListeners();
  }

  /// ไบต์ที่เป็น A (นับจาก 0 หลัง echo ของคำสั่ง)
  int get cvtByte => _i('cvtByte', 0);
  set cvtByte(int v) => _setI('cvtByte', v);
  /// สูตร (ดู kCvtFormulas)
  int get cvtFml => _i('cvtFml', 0);
  set cvtFml(int v) => _setI('cvtFml', v);

  // ---------- เปิดแอปอัตโนมัติ (โค้ด Kotlin อ่านค่าเหล่านี้โดยตรง) ----------
  bool get autoBoot => _b('autoBoot', false);
  set autoBoot(bool v) => _setB('autoBoot', v);
  bool get autoWake => _b('autoWake', false);
  set autoWake(bool v) => _setB('autoWake', v);
  bool get autoPower => _b('autoPower', false);
  set autoPower(bool v) => _setB('autoPower', v);
  /// เปิดแอปเมื่อเจอ Superlink ทาง BLE (รถติด)
  bool get autoBle => _b('autoBle', false);
  set autoBle(bool v) => _setB('autoBle', v);
  bool get autoBt => _b('autoBt', false);
  set autoBt(bool v) => _setB('autoBt', v);
  String get autoBtName => _s('autoBtName', '');
  String get autoBtAddress => _s('autoBtAddress', '');
  void setAutoBtDevice(String name, String address) {
    _p.setString('autoBtName', name);
    _p.setString('autoBtAddress', address);
    notifyListeners();
  }

  bool get showOnLock => _b('showOnLock', false);
  set showOnLock(bool v) => _setB('showOnLock', v);

  // ---------- คลิปตอนเปิดแอป ----------
  /// ตอนเปิดแอป: 0 = เข้าหน้าปัดเลย, 1 = คลิปวิดีโอ, 2 = โลโก้สุ่มแบบจอ ESP32-S3, 3 = โลโก้ DIDIS (ไฟหน้า), 4 = โลโก้ของฉันอย่างเดียว
  /// ค่าเริ่ม: Didi Launcher = 3 (ถ้าเคยตั้งโลโก้ของฉันไว้ คงแบบเดิม = 2) · แอปอื่น = 2
  int get bootMode => kLivelog ? 0 : _i('bootMode', kLauncher && !myLogoOn ? 3 : 2); // Didislivelog: ไม่มีโลโก้ตอนเปิด
  set bootMode(int v) => _setI('bootMode', v);
  /// เสียงตอนบิดกุญแจ: 0 ปิด, 1 8-bit, 2 Whoosh, 3 เครื่องยนต์, 4 ไฟล์ของฉัน
  int get keySound => kLivelog ? 0 : _i('keySound', 1); // Didislivelog: ไม่มีเสียงบิดกุญแจ
  set keySound(int v) => _setI('keySound', v);
  String get keySoundPath => _s('keySoundPath', '');
  set keySoundPath(String v) {
    _p.setString('keySoundPath', v);
    notifyListeners();
  }
  int get keySoundVol => _i('keySoundVol', 100);
  set keySoundVol(int v) => _setI('keySoundVol', v);
  /// เล่นทุกครั้งที่เปิดแอป (ปิด = เฉพาะตอนแอปเปิดเองเพราะรถติด/จอตื่น)
  bool get keySoundAlways => _b('keySoundAlways', false);
  set keySoundAlways(bool v) => _setB('keySoundAlways', v);
  /// โลโก้ของฉัน (เล่นต่อจากโลโก้สุ่ม OYT): รูป / GIF / วิดีโอ
  bool get myLogoOn => !kLivelog && _b('myLogoOn', false);
  set myLogoOn(bool v) => _setB('myLogoOn', v);
  String get myLogoPath => _s('myLogoPath', '');
  set myLogoPath(String v) {
    _p.setString('myLogoPath', v);
    notifyListeners();
  }
  /// รูป/GIF: ค้างกี่วินาที
  int get myLogoSec => _i('myLogoSec', 3);
  set myLogoSec(int v) => _setI('myLogoSec', v);
  /// true = เต็มจอ (ครอปขอบ), false = พอดีจอ (มีขอบดำ)
  bool get myLogoFill => _b('myLogoFill', false);
  set myLogoFill(bool v) => _setB('myLogoFill', v);
  /// วิดีโอ: เปิดเสียงของคลิป
  bool get myLogoSound => _b('myLogoSound', false);
  set myLogoSound(bool v) => _setB('myLogoSound', v);
  int get bootLastColor => _i('bootLastColor', -1);
  set bootLastColor(int v) => _p.setInt('bootLastColor', v);
  bool get bootClip => _b('bootClip', true);
  set bootClip(bool v) => _setB('bootClip', v);
  bool get bootSound => _b('bootSound', true);
  set bootSound(bool v) => _setB('bootSound', v);

  // ---------- หน้าที่เปิดใช้ ----------
  // เก็บเป็น "หน้าที่ปิดไว้" เพื่อให้หน้าใหม่ในเวอร์ชันถัดไปโผล่ขึ้นมาเอง
  // ---------- จำนวนหน้า GIF (เพิ่ม/ลบเองได้ 1-20) ----------
  int get gifPageCount => _i('gifPages', 5).clamp(1, 20);

  /// หน้าทั้งหมด: หน้า GIF ตามจำนวนที่ตั้ง (gif1..gifN) แทรกตรงตำแหน่งหน้า GIF เดิม
  List<(String, String)> get allPages {
    const cydNo = [9, 10, 11, 12, 13];
    final out = <(String, String)>[];
    var done = false;
    if (kDesktop) {
      // คอม: ตาราง OBD2 · กราฟสด · ตาราง Live data
      return const [
        ('pids', 'ตารางค่า OBD2 ทั้งหมด'),
        ('loglive', 'Live data (กราฟแยกค่า · ย้อนดู 10 นาที)'),
        ('ltable', 'ตาราง Live data (RPM × MAP / TPS)'),
        ('live', 'Live data (ช่องใหญ่ + Min / Avg / Max)'),
        ('tune', 'แดชบอร์ดจูน (ตาราง AFR สด + กราฟ + Engine Protection)'),
      ];
    }
    // Didislivelog: จอแข่ง (สนาม GPS) → ออกตัว → ตาราง OBD2
    for (final p in kPages) {
      if (kLivelog && (kLivelogNoPages.contains(p.$1) || p.$1.startsWith('gif'))) continue;
      if (kLauncher && kLauncherNoPages.contains(p.$1)) continue;
      if (!kLivelog && (p.$1 == 'aimdark' || p.$1 == 'aimlight')) continue; // 2 หน้านี้มีเฉพาะ Didislivelog
      if (kPhone && p.$1 == 'lapdash') continue; // Didisdashboard (โทรศัพท์): ไม่มีจอแข่งจับเวลารอบ
      if (lapHidden && p.$1 == 'lapdash') continue; // Didislivelog / Didi Launcher: จอแข่งซ่อนไว้ (เปิดได้ในโหมดเซอร์วิส)
      if ((p.$1 == 'a3d' || p.$1 == 'pixel') && !kLauncher) continue;
      if (p.$1 == 'drive3d' && (!kLauncher || !svcDrive3dOn || drivePack.isEmpty)) continue; // เปิดในโหมดเซอร์วิส + นำเข้าไฟล์แล้ว
      if (!svcAnimeOn && (p.$1 == 'avn' || p.$1 == 'amanga' || p.$1 == 'a3d' || p.$1 == 'pixel')) continue; // หน้าอนิเมะ: ซ่อนไว้ (เปิดได้ในโหมดเซอร์วิส)
      if (!svcOrangeOn && (p.$1 == 'osweep' || p.$1 == 'ohud')) continue; // หน้าเกจดำส้ม: ซ่อนไว้ (เปิดได้ในโหมดเซอร์วิส)
      if (p.$1.startsWith('gif')) {
        if (done) continue;
        done = true;
        for (var i = 1; i <= gifPageCount; i++) {
          out.add(('gif$i', i <= 5 ? 'GIF $i (แบบหน้า ${cydNo[i - 1]} จอ CYD)' : 'GIF $i (เพิ่มเอง)'));
        }
      } else {
        out.add(p);
      }
    }
    // Didislivelog: หน้า Live data แบบคอม (ช่องใหญ่ + ตาราง Min / Avg / Max + กราฟ) · ไม่มีแดชบอร์ดจูน
    if (kLivelog) out.add(('live', 'Live data (ช่องใหญ่ + Min / Avg / Max)'));
    for (final k in skins) {
      out.add(('skin:${k.$1}', 'สกิน: ${k.$2}'));
    }
    return out;
  }

  // ---------- สกินหน้าปัดที่นำเข้า (ออกแบบเองจากเว็บ) ----------
  List<(String, String)> get skins => [
        for (final e in _p.getStringList('skins') ?? const <String>[])
          if (e.contains('|')) (e.substring(0, e.indexOf('|')), e.substring(e.indexOf('|') + 1)),
      ];

  /// สกินที่แก้การจัดวางในแอปได้ (มาจากรูป / ธีม Torque)
  bool skinEditable(String id) => (_p.getStringList('skinsEdit') ?? const <String>[]).contains(id);

  void addSkin(String id, String name, {bool edit = false}) {
    final ed = List<String>.from(_p.getStringList('skinsEdit') ?? const <String>[])..remove(id);
    _p.setStringList('skinsEdit', [...ed, if (edit) id]);
    final l = List<String>.from(_p.getStringList('skins') ?? const <String>[]);
    final i = l.indexWhere((e) => e.startsWith('$id|'));
    if (i >= 0) {
      l[i] = '$id|$name';
    } else {
      l.add('$id|$name');
    }
    _p.setStringList('skins', l);
    // ให้หน้าใหม่โผล่ (ไม่อยู่ในรายการที่ปิด)
    final off = List<String>.from(_p.getStringList('pagesOff') ?? const <String>[])..remove('skin:$id');
    _p.setStringList('pagesOff', off);
    skinRev++;
    notifyListeners();
  }

  /// ไฟล์สกินเปลี่ยน (รายการหน้าเหมือนเดิม) → ให้หน้าสกินโหลดใหม่
  void skinChanged() {
    skinRev++;
    notifyListeners();
  }

  /// หน้าเกจที่มากับแอป ลงให้แล้วถึงรุ่นไหน (0 = ยังไม่เคย)
  int get builtinSkinRev => _p.getInt('builtinSkinRev') ?? 0;
  set builtinSkinRev(int v) => _p.setInt('builtinSkinRev', v);

  void removeSkin(String id) {
    final l = List<String>.from(_p.getStringList('skins') ?? const <String>[])..removeWhere((e) => e.startsWith('$id|'));
    _p.setStringList('skinsEdit', List<String>.from(_p.getStringList('skinsEdit') ?? const <String>[])..remove(id));
    _p.setStringList('skins', l);
    skinRev++;
    notifyListeners();
  }

  /// เพิ่มทุกครั้งที่นำเข้า/ลบสกิน (ให้หน้าสกินโหลดไฟล์ใหม่)
  int skinRev = 0;

  /// เพิ่มหน้า GIF ใหม่ (ต่อท้าย) -> คืน index (0-based)
  int addGifPage() {
    final n = gifPageCount;
    if (n >= 20) return -1;
    _p.setInt('gifPages', n + 1);
    _p.remove('gp$n');
    _gifCache.remove(n);
    notifyListeners();
    return n;
  }

  /// ลบหน้า GIF i (0-based): เลื่อนค่าตั้งหน้าที่อยู่ถัดไปขึ้นมา
  void deleteGifPage(int i) {
    final n = gifPageCount;
    if (n <= 1 || i < 0 || i >= n) return;
    for (var k = i; k < n - 1; k++) {
      final nx = _p.getString('gp${k + 1}');
      if (nx != null) {
        _p.setString('gp$k', nx);
      } else {
        _p.remove('gp$k');
      }
    }
    _p.remove('gp${n - 1}');
    _gifCache.clear();
    _p.setInt('gifPages', n - 1);
    notifyListeners();
  }

  List<String> get pages {
    final all = allPages.map((e) => e.$1).toList();
    final off = _p.getStringList('pagesOff') ?? const <String>[];
    final r = all.where((id) => !off.contains(id)).toList();
    return r.isEmpty ? all : r;
  }

  set pages(List<String> v) {
    _p.setStringList('pagesOff',
        allPages.map((e) => e.$1).where((id) => !v.contains(id)).toList());
    notifyListeners();
  }

  // ---------- รูปพื้นหลัง ----------
  List<String> get pictures => _p.getStringList('pictures') ?? const <String>[];
  set pictures(List<String> v) {
    _p.setStringList('pictures', v);
    // ล้างค่าตั้งของรูปที่ถูกลบไปแล้ว
    final cfg = _picCfg();
    cfg.removeWhere((k, _) => !v.contains(k));
    _p.setString('picCfg', jsonEncode(cfg));
    _cfgCache = cfg;
    notifyListeners();
  }

  /// หน้ารูปพื้นหลังใช้ฟอนต์พิกเซลแบบ 16-bit
  /// หน้ารูปพื้นหลัง: ช่องค่า / ข้อความ / สี / ฟอนต์
  String? _picDashTxt;
  PicDashCfg? _picDash;
  PicDashCfg get picDash {
    final t = _p.getString('picDash');
    if (_picDash == null || t != _picDashTxt) {
      _picDashTxt = t;
      _picDash = PicDashCfg.decode(t, pixelFont);
    }
    return _picDash!;
  }
  set picDash(PicDashCfg v) {
    _p.setString('picDash', v.encode());
    notifyListeners();
  }
  bool get pixelFont => _b('pixelFont', true);
  set pixelFont(bool v) => _setB('pixelFont', v);

  /// true = แบ่งช่วงรอบเท่า ๆ กันอัตโนมัติ, false = กำหนดรอบเริ่มของแต่ละรูปเอง
  bool get picAuto => _b('picAuto', true);
  set picAuto(bool v) {
    if (!v && picAuto) {
      // ตอนเปลี่ยนเป็นกำหนดเอง เริ่มจากค่าที่แบ่งอัตโนมัติไว้
      final cfg = _picCfg();
      for (final e in activePictures()) {
        cfg[e.$1] = {...(cfg[e.$1] as Map? ?? const {}), 'rpm': e.$2};
      }
      _p.setString('picCfg', jsonEncode(cfg));
      _cfgCache = cfg;
    }
    _setB('picAuto', v);
  }

  Map<String, dynamic>? _cfgCache;
  Map<String, dynamic> _picCfg() {
    final c = _cfgCache;
    if (c != null) return Map<String, dynamic>.of(c);
    try {
      final j = jsonDecode(_s('picCfg', '{}'));
      _cfgCache = j is Map<String, dynamic> ? j : <String, dynamic>{};
    } catch (_) {
      _cfgCache = <String, dynamic>{};
    }
    return Map<String, dynamic>.of(_cfgCache!);
  }

  /// แสดงรูปนี้ไหม
  bool picOn(String path) {
    final m = _picCfg()[path];
    return m is Map && m['on'] is bool ? m['on'] as bool : true;
  }

  /// รอบเริ่มของรูป (ใช้ตอนกำหนดเอง)
  int picRpm(String path) {
    final m = _picCfg()[path];
    return m is Map && m['rpm'] is num ? (m['rpm'] as num).toInt() : 0;
  }

  void setPic(String path, {bool? on, int? rpm}) {
    final cfg = _picCfg();
    final m = <String, dynamic>{...(cfg[path] as Map? ?? const {})};
    if (on != null) m['on'] = on;
    if (rpm != null) m['rpm'] = rpm < 0 ? 0 : rpm;
    cfg[path] = m;
    _p.setString('picCfg', jsonEncode(cfg));
    _cfgCache = cfg;
    notifyListeners();
  }

  List<(String, int)>? _activeCache;

  /// รูปที่เปิดแสดง พร้อมรอบเริ่ม เรียงจากรอบน้อยไปมาก
  List<(String, int)> activePictures() {
    final cached = _activeCache;
    if (cached != null) return cached;
    final pics = pictures.where(picOn).toList();
    List<(String, int)> out;
    if (pics.isEmpty) {
      out = const [];
    } else if (picAuto) {
      final band = redline / pics.length;
      out = [for (var i = 0; i < pics.length; i++) (pics[i], (band * i).round())];
    } else {
      out = [for (final p in pics) (p, picRpm(p))]
        ..sort((a, b) => a.$2.compareTo(b.$2));
    }
    _activeCache = out;
    return out;
  }

  /// เลือกรูปที่จะแสดงตามรอบ (null = ไม่มีรูปที่เปิดไว้)
  String? pictureFor(double rpm) {
    final l = activePictures();
    if (l.isEmpty) return null;
    var pick = l.first.$1;
    for (final e in l) {
      if (rpm >= e.$2) pick = e.$1;
    }
    return pick;
  }

  @override
  void notifyListeners() {
    _activeCache = null;
    super.notifyListeners();
  }

  // ---------- เช็กอัปเดตแอป ----------
  /// ใส่รหัสเข้าแอปถูกแล้วในเครื่องนี้ (ไม่ถูกสำรอง/ไม่ติดไปกับโปรไฟล์)
  bool get unlocked => _b('unlocked', false);
  set unlocked(bool v) => _setB('unlocked', v);

  /// คีย์สิทธิ์ใช้งาน (Windows) — ผูกกับรหัสเครื่อง · ไม่ถูกสำรอง/ไม่ติดไปกับโปรไฟล์
  String get licenseKey => _s('licenseKey', '');
  set licenseKey(String v) {
    _p.setString('licenseKey', v.trim());
    notifyListeners();
  }

  /// บัญชีสิทธิ์ใช้งาน (Windows): ID ที่ล็อกอิน + token ของเครื่องไว้ต่ออายุคีย์ (ไม่เก็บรหัสผ่าน) — ไม่ถูกสำรอง
  String get licAcct => _s('licAcct', '');
  set licAcct(String v) => _p.setString('licAcct', v.trim().toLowerCase());
  String get licToken => _s('licToken', '');
  set licToken(String v) => _p.setString('licToken', v);
  /// ตราเวลาล่าสุดที่เปิดโปรแกรม (กันตั้งนาฬิกาย้อน) — ผูกกับเครื่อง + คีย์
  String get licSeen => _s('licSeen', '');
  set licSeen(String v) => _p.setString('licSeen', v);
  /// ช่วงผ่อนผันของเครื่องที่ใช้โปรแกรมอยู่ก่อนเปิดระบบล็อกอิน: '' = ยังไม่ตัดสิน · 'none' = ไม่มี · อื่น ๆ = ตราเวลาวันเริ่มนับ
  String get licGrace => _s('licGrace', '');
  set licGrace(String v) => _p.setString('licGrace', v);
  String get licGraceSeen => _s('licGraceSeen', '');
  set licGraceSeen(String v) => _p.setString('licGraceSeen', v);
  /// เคยเปิดโปรแกรมรุ่นก่อนมีระบบล็อกอินบนเครื่องนี้แล้วไหม (เคยเช็กอัปเดต / เคยเห็นหน้ามีอะไรใหม่ / เคยใส่รหัสเข้าแอป)
  bool get usedBefore => updateLast > 0 || notesSeen > 0 || unlocked;
  /// รหัสแอดมินเซิร์ฟเวอร์สิทธิ์ (เก็บเฉพาะเครื่องเจ้าของ ถ้าเลือกจำไว้) — ไม่ถูกสำรอง
  String get licAdmin => _s('licAdmin', '');
  set licAdmin(String v) => _p.setString('licAdmin', v.trim());

  /// token GitHub (อ่านอย่างเดียว) สำหรับเช็ก/โหลดอัปเดตจาก repo ส่วนตัว — ไม่ถูกสำรองลงไฟล์
  String get ghToken => _s('ghToken', '');
  set ghToken(String v) {
    _p.setString('ghToken', v.trim());
    notifyListeners();
  }

  bool get updateAuto => _b('updateAuto', true);
  set updateAuto(bool v) => _setB('updateAuto', v);
  int get updateLast => _i('updateLast', 0);
  /// เลข build ที่โชว์หน้าต่าง "มีอะไรใหม่" ไปแล้ว
  int get notesSeen => _i('notesSeen', 0);
  set notesSeen(int v) => _p.setInt('notesSeen', v);

  int get updateSeen => _i('updateSeen', 0);
  String get updateUrl => _s('updateUrl', '');
  void setUpdateSeen(int b, String url) {
    _p.setInt('updateLast', DateTime.now().millisecondsSinceEpoch);
    _p.setInt('updateSeen', b);
    _p.setString('updateUrl', url);
  }

  // ---------- ภาษา (ไทย / English) ----------
  bool get langEn => _b('langEn', false);
  set langEn(bool v) => _setB('langEn', v);

  // ---------- สีเมนู (Racing HUD) ----------
  /// ลูกเล่นหน้าเกจดำส้ม (บิต kFx* ใน pro_pages5.dart) · ค่าเริ่มต้น = เปิดทุกอย่าง
  int get fxFlags => _i('fxFlags', 511);
  set fxFlags(int v) => _setI('fxFlags', v);

  /// เมนูแบบการ์ดเลื่อน (GAUGES / TOOLS) · false = แบบรายการเดิม
  bool get menuCarousel => _b('menuCarousel', true);
  set menuCarousel(bool v) => _setB('menuCarousel', v);

  int get menuColor => _i('menuColor', 0xFFFF7A00);
  set menuColor(int v) => _setI('menuColor', v);

  // ---------- ความเร็ว: ชดเชยให้ตรงจริง (x1000 เช่น 1035 = +3.5%) ----------
  int get speedCal1000 => _i('speedCal', 1000);
  set speedCal1000(int v) => _setI('speedCal', v);
  /// 0 = ตั้งเอง, 1 = อัตโนมัติด้วย GPS
  int get speedCalMode => _i('speedCalMode', 0);
  set speedCalMode(int v) => _setI('speedCalMode', v);
  int get speedCalAuto1000 => _i('speedCalAuto', 1000);
  int get speedCalAutoN => _i('speedCalAutoN', 0);
  void setSpeedCalAuto(int v1000, int n) {
    _p.setInt('speedCalAuto', v1000);
    _p.setInt('speedCalAutoN', n);
    notifyListeners();
  }

  /// แหล่งความเร็วที่โชว์: 0 = OBD · 1 = GPS · 2 = AUTO (OBD + GPS ปรับตัวคูณให้เอง + OBD หาย → GPS)
  int get speedSrc => _i('speedSrc', 0);
  set speedSrc(int v) => _setI('speedSrc', v);

  /// เรียนรู้ตัวคูณจาก GPS อยู่ไหม (เลือกอัตโนมัติ หรือแหล่งความเร็ว = AUTO)
  bool get speedCalAutoOn => speedCalMode == 1 || speedSrc == 2;

  /// ค่าที่ใช้จริง: โหมด GPS ใช้ค่าที่เรียนรู้ได้ (เมื่อมีตัวอย่างพอ) ไม่งั้นใช้ค่าตั้งเอง
  double get speedCal =>
      (speedCalAutoOn && speedCalAutoN >= 20 ? speedCalAuto1000 : speedCal1000) / 1000.0;

  // ---------- ทริป A / B + น้ำมัน (เก็บถาวร ไม่หายตอนปิดแอป) ----------
  double _d(String k) => _p.getDouble(k) ?? 0;
  double get tripA => _d('tripA');
  double get tripB => _d('tripB');
  double get fuelA => _d('fuelA');
  double get fuelB => _d('fuelB');
  double get fuelKmA => _d('fuelKmA');
  double get fuelKmB => _d('fuelKmB');
  double get oilKm => _d('oilKm');

  /// เพิ่มระยะ/น้ำมัน (เรียกจาก DataHub)  save = เขียนลงเครื่อง
  final Map<String, double> _acc = {};
  void addTrip(double km, double fuelL, double fuelKm) {
    for (final k in ['tripA', 'tripB', 'oilKm']) {
      _acc[k] = (_acc[k] ?? _d(k)) + km;
    }
    for (final k in ['fuelA', 'fuelB']) {
      _acc[k] = (_acc[k] ?? _d(k)) + fuelL;
    }
    for (final k in ['fuelKmA', 'fuelKmB']) {
      _acc[k] = (_acc[k] ?? _d(k)) + fuelKm;
    }
  }

  double live(String k) => _acc[k] ?? _d(k);

  void flushTrip() {
    _acc.forEach((k, v) => _p.setDouble(k, v));
    _acc.clear();
  }

  void resetTrip(String ab) {
    for (final k in ['trip$ab', 'fuel$ab', 'fuelKm$ab']) {
      _acc.remove(k);
      _p.setDouble(k, 0);
    }
    notifyListeners();
  }

  // ---------- เตือนเปลี่ยนถ่ายน้ำมันเครื่อง ----------
  int get oilEvery => _i('oilEvery', 5000);
  set oilEvery(int v) => _setI('oilEvery', v);
  void resetOil() {
    _acc.remove('oilKm');
    _p.setDouble('oilKm', 0);
    notifyListeners();
  }

  // ---------- เตือน (เสียง + แถบบนจอ) ----------
  bool get alertEct => _b('alertEct', true);
  set alertEct(bool v) => _setB('alertEct', v);
  bool get alertVolt => _b('alertVolt', true);
  set alertVolt(bool v) => _setB('alertVolt', v);
  int get alertVolt10 => _i('alertVolt10', 118);
  set alertVolt10(int v) => _setI('alertVolt10', v);
  bool get alertShift => _b('alertShift', false);
  set alertShift(bool v) => _setB('alertShift', v);
  int get alertShiftRpm => _i('alertShiftRpm', 0); // 0 = ใช้ค่าไฟ Shift
  set alertShiftRpm(int v) => _setI('alertShiftRpm', v);
  // หน้าเตือน SHIFT เต็มจอ (เหมือนจอ 7B): สีจาก kShiftPalette (index)
  bool get shiftFullOn => _b('shiftFullOn', false);
  set shiftFullOn(bool v) => _setB('shiftFullOn', v);
  int get shiftFullRpm => _i('shiftFullRpm', 0); // 0 = ใช้ "รอบเปลี่ยนเกียร์" (shiftStart)
  int get shiftFullAt => shiftFullRpm == 0 ? shiftStart : shiftFullRpm;
  set shiftFullRpm(int v) => _setI('shiftFullRpm', v);
  int get shiftFullHz => _i('shiftFullHz', 6);
  set shiftFullHz(int v) => _setI('shiftFullHz', v);
  int get shiftFullBri => _i('shiftFullBri', 100);
  set shiftFullBri(int v) => _setI('shiftFullBri', v);
  int get shiftFullBg1 => _i('shiftFullBg1', 0);
  set shiftFullBg1(int v) => _setI('shiftFullBg1', v);
  int get shiftFullBg2 => _i('shiftFullBg2', 1);
  set shiftFullBg2(int v) => _setI('shiftFullBg2', v);
  /// ฟอนต์หน้าเตือนเต็มจอ (SHIFT / น้ำร้อน / แบตต่ำ …) · '' = ฟอนต์เดิม (ตัวเอียง)
  String get alertFont => _s('alertFont', 'RussoOne');
  set alertFont(String v) {
    _p.setString('alertFont', v);
    notifyListeners();
  }

  int get shiftFullTx => _i('shiftFullTx', 9);
  set shiftFullTx(int v) => _setI('shiftFullTx', v);
  bool get alertSpeed => _b('alertSpeed', false);
  set alertSpeed(bool v) => _setB('alertSpeed', v);
  int get alertSpeedKmh => _i('alertSpeedKmh', 120);
  set alertSpeedKmh(int v) => _setI('alertSpeedKmh', v);
  /// เสียงของเตือนแต่ละชนิด (index ใน AlertEngine.sounds)
  int alertSound(String key) => _i('alertSnd_$key', const {'ect': 2, 'volt': 3, 'shift': 1, 'speed': 0, 'oil': 6}[key] ?? 0);
  void setAlertSound(String key, int v) => _setI('alertSnd_$key', v);
  /// หน้าเตือน: 0 แถบเล็ก, 1 เต็มจอแดงกะพริบเฉพาะเรื่องร้ายแรง (น้ำร้อน/แบตต่ำ), 2 เต็มจอทุกเรื่อง
  int get alertStyle => _i('alertStyle', 2);
  set alertStyle(int v) => _setI('alertStyle', v);
  int get alertVol => _i('alertVol', 80);
  set alertVol(int v) => _setI('alertVol', v);

  // ---------- โหมดกลางคืน (หรี่จอตามเวลา) ----------
  bool get nightOn => _b('nightOn', false);
  set nightOn(bool v) => _setB('nightOn', v);
  int get nightFrom => _i('nightFrom', 18);
  set nightFrom(int v) => _setI('nightFrom', v);
  int get nightTo => _i('nightTo', 6);
  set nightTo(int v) => _setI('nightTo', v);
  int get nightLevel => _i('nightLevel', 35);
  set nightLevel(int v) => _setI('nightLevel', v);
  int get dayLevel => _i('dayLevel', 0); // 0 = ตามระบบ
  set dayLevel(int v) => _setI('dayLevel', v);

  // ---------- ส่งค่าสดไปพิท (Telemetry ผ่าน MQTT) ----------
  //  รถ (แอปแอนดรอยด์) ส่ง · โปรแกรม Windows ที่พิทรับ · ใช้รหัสรถเดียวกัน
  /// โหมดประหยัดกราฟิก (Didi Launcher): หยุด GIF ทุกที่ · พื้นหลังสีเรียบ
  bool get gfxLite => _b('gfxLite', false);
  set gfxLite(bool v) => _setB('gfxLite', v);
  /// แสงเรืองแบบเบลอบนหน้าปัด Didi Launcher (ค่าเริ่ม ปิด — ทำให้จอรถค้าง)
  bool get lnGlow => _b('lnGlow', false);
  set lnGlow(bool v) => _setB('lnGlow', v);
  bool get teleOn => _b('teleOn', false);
  set teleOn(bool v) => _setB('teleOn', v);
  /// ค่าเริ่มต้น = EMQX Cloud Serverless ของทีม Didissnap (ต้องใส่ชื่อผู้ใช้/รหัสผ่านเองเสมอ)
  String get teleHost => _s('teleHost', 'baae2e1a.ala.asia-southeast1.emqxsl.com');
  set teleHost(String v) {
    _p.setString('teleHost', v.trim());
    notifyListeners();
  }
  int get telePort => _i('telePort', 8883);
  set telePort(int v) => _setI('telePort', v);
  String get teleUser => _s('teleUser', '');
  set teleUser(String v) {
    _p.setString('teleUser', v.trim());
    notifyListeners();
  }
  String get telePass => _s('telePass', '');
  set telePass(String v) {
    _p.setString('telePass', v);
    notifyListeners();
  }
  /// รหัสรถ (หัวข้อ MQTT) — สุ่มให้ครั้งแรก · ฝั่งพิทใส่รหัสเดียวกัน
  String get teleCar {
    var v = _s('teleCar', '');
    if (v.isEmpty) {
      const a = 'abcdefghjkmnpqrstuvwxyz23456789';
      final r = DateTime.now().microsecondsSinceEpoch;
      v = List.generate(8, (i) => a[(r ~/ (i * 7 + 3) + i * 13) % a.length]).join();
      _p.setString('teleCar', v);
    }
    return v;
  }
  set teleCar(String v) {
    _p.setString('teleCar', v.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), ''));
    notifyListeners();
  }
  /// ครั้ง/วินาที ที่ส่ง (1–10)
  // NETPIE: Client ID ของอุปกรณ์ (แต่ละเครื่องคนละอัน · สร้างในเว็บ NETPIE)
  String get teleClientId => _s('teleClientId', '');
  set teleClientId(String v) {
    _p.setString('teleClientId', v.trim());
    notifyListeners();
  }

  int get teleHz => _i('teleHz2', 10).clamp(1, 20);
  set teleHz(int v) => _setI('teleHz2', v);
  /// หน้า PIT: บันทึก CSV ค่าที่รับจากรถ
  bool get pitRec => _b('pitRec', true);
  set pitRec(bool v) => _setB('pitRec', v);
  /// แถบซ้ายของหน้าต่าง ๆ (XY Scatter Plot / ตาราง / เทียบรอบ / สแกน Honda ฯลฯ) เปิด / พับ
  bool sideOpen(String id) => _b('side_$id', true);
  void setSideOpen(String id, bool v) => _setB('side_$id', v);

  /// หน้า Timeplot: รายการไฟล์ทางซ้าย เปิด / พับ
  bool get logFilesOpen => _b('lgFilesOpen', true);
  set logFilesOpen(bool v) => _setB('lgFilesOpen', v);
  bool get logChipsOpen => _b('lgChipsOpen', true);
  set logChipsOpen(bool v) => _setB('lgChipsOpen', v);

  /// MultiLog: จำนวนค่าต่อ Graph (2–6 · ใช้กับทุก Graph)
  int get logSlots => _i('lgSlots', 2).clamp(2, 6);
  set logSlots(int v) => _setI('lgSlots', v.clamp(2, 6));

  /// MultiLog: ความสูงช่องเกจด้านล่าง (ลากปรับ) · สีพื้นหลัง / สีช่อง (0 = ตามธีม)
  double get logGaugeH => _p.getDouble('lgGaugeH') ?? 196;
  set logGaugeH(double v) {
    _p.setDouble('lgGaugeH', v);
    notifyListeners();
  }

  int get logGaugeBg => _i('lgGaugeBg', 0);
  set logGaugeBg(int v) => _setI('lgGaugeBg', v);
  int get logGaugeTile => _i('lgGaugeTile', 0);
  set logGaugeTile(int v) => _setI('lgGaugeTile', v);

  /// หน้า PIT: ความหนาเส้นกราฟแยกตามค่า (ชื่อค่า → px · ไม่มี = 1.8)
  double pitLineW(String k) {
    for (final e in _s('pitLineW', '').split('|')) {
      final i = e.lastIndexOf('=');
      if (i > 0 && e.substring(0, i) == k) return double.tryParse(e.substring(i + 1)) ?? 1.8;
    }
    return 1.8;
  }

  void setPitLineW(String k, double w) {
    final m = <String, String>{};
    for (final e in _s('pitLineW', '').split('|')) {
      final i = e.lastIndexOf('=');
      if (i > 0) m[e.substring(0, i)] = e.substring(i + 1);
    }
    m[k.replaceAll('|', ' ')] = w.toStringAsFixed(1);
    _p.setString('pitLineW', [for (final e in m.entries) '${e.key}=${e.value}'].join('|'));
    notifyListeners();
  }

  /// หน้า PIT: คำบนปุ่มข้อความด่วน 5 ปุ่ม (แก้ได้ · ว่าง = ซ่อน)
  List<String> get pitQuick {
    final l = _p.getStringList('pitQuick');
    return l != null && l.length == kPitQuickDef.length ? l : List.of(kPitQuickDef);
  }

  void setPitQuick(int i, String v) {
    final l = List<String>.of(pitQuick);
    l[i] = v;
    _p.setStringList('pitQuick', l);
    notifyListeners();
  }

  /// หน้าแบบ AiM อื่น ๆ (aimdark / aimlight): ค่าของแต่ละช่อง (แตะเลือกได้)
  List<String> dashSlots(String key, List<String> def) {
    final l = _p.getStringList(key) ?? def;
    return l.length == def.length ? l : def;
  }

  void setDashSlot(String key, List<String> def, int i, String id) {
    final l = List<String>.of(dashSlots(key, def));
    l[i] = id;
    _p.setStringList(key, l);
    notifyListeners();
  }

  /// จอแข่ง (lapdash): ค่าของ 5 ช่อง (ขาว · ดำ · เหลือง · แดง · เขียว)
  List<String> get lapDashSlots {
    const def = ['m:SPEED', 'm:RPM', 'lap:cur', 'lap:pred', 'lap:best'];
    final l = _p.getStringList('ldSlots') ?? def;
    return l.length == 5 ? l : def;
  }

  void setLapDashSlot(int i, String id) {
    final l = List<String>.of(lapDashSlots);
    l[i] = id;
    _p.setStringList('ldSlots', l);
    notifyListeners();
  }

  /// กด START จับเวลา → สลับไปจอแข่งเอง
  bool get lapDashAuto => _b('ldAuto', true);
  /// กด START แล้วเด้งไปหน้าไหน (lapdash / aimdark / aimlight)
  String get lapDashTarget => _s('ldTarget', 'lapdash');
  set lapDashTarget(String v) {
    _p.setString('ldTarget', v);
    notifyListeners();
  }
  /// เจอสนามที่รู้จัก + วิ่งผ่านเส้นสตาร์ต = เริ่มจับเวลาเอง (แอนดรอยด์)
  bool get lapAuto => _b('lapAuto', true);
  /// Didislivelog: ทำหน้าตั้งค่าครั้งแรกแล้ว / นำเข้าค่าจาก Didissnap แล้ว
  bool get llSetupDone => _b('llSetupDone', false);
  set llSetupDone(bool v) => _setB('llSetupDone', v);
  bool get llImported => _b('llImported', false);
  set llImported(bool v) => _setB('llImported', v);
  set lapAuto(bool v) => _setB('lapAuto', v);
  set lapDashAuto(bool v) => _setB('ldAuto', v);

  /// หน้า PIT: แบบแผนที่ (0 ไม่มี · 1 มืด · 2 ถนน · 3 ดาวเทียม)
  int get pitMap => _i('pitMap', 3);
  set pitMap(int v) => _setI('pitMap', v);
  // หน้าพิท: ลิงก์ไลฟ์สด (YouTube ฯลฯ) + เปิด/พับช่องดู
  String get pitLive => _s('pitLive', '');
  set pitLive(String v) => _setStrN('pitLive', v.trim());
  bool get pitLiveOpen => _b('pitLiveOpen', true);
  set pitLiveOpen(bool v) => _setB('pitLiveOpen', v);

  // ---------- บันทึกค่า (CSV) ----------
  bool get logOn => _b('logOn', false);
  set logOn(bool v) => _setB('logOn', v);
  /// ครั้ง/วินาที 1–25 · 'logHz2' ค่าเริ่มต้นใหม่: คอม 25 (เรียลไทม์) · มือถือ/วิทยุ 10
  int get logHz => _i('logHz2', kDesktop ? 25 : 10).clamp(1, 25);
  set logHz(int v) => _setI('logHz2', v);

  // ---------- หน้ากราฟ: 3 ค่า ----------
  List<int> get graphSel {
    final l = _p.getStringList('graphSel');
    final v = l?.map((e) => int.tryParse(e) ?? 0).toList() ?? [0, 2, 4];
    return v.length >= 1 && v.length <= 6 ? v : [0, 2, 4];
  }

  set graphSel(List<int> v) {
    _p.setStringList('graphSel', v.map((e) => '$e').toList());
    notifyListeners();
  }

  int get graphSec => _i('graphSec', 30);
  set graphSec(int v) => _setI('graphSec', v);

  // ---------- โปรไฟล์รถ + สำรองค่าตั้ง ----------
  static const _noCopy = {'profNames', 'profCur', 'lastProfileSwitch', 'ghToken', 'unlocked', 'licenseKey', 'licAcct', 'licToken', 'licSeen', 'licAdmin', 'licGrace', 'licGraceSeen'};
  bool _isProfKey(String k) => k.startsWith('prof_') || _noCopy.contains(k);

  /// ค่าตั้งทั้งหมดเป็น JSON (ไม่รวมโปรไฟล์อื่น)
  Map<String, dynamic> snapshot() {
    flushTrip();
    final m = <String, dynamic>{};
    for (final k in _p.getKeys()) {
      if (_isProfKey(k)) continue;
      final v = _p.get(k);
      if (v is List) {
        m[k] = {'l': v.map((e) => '$e').toList()};
      } else if (v is bool) {
        m[k] = {'b': v};
      } else if (v is int) {
        m[k] = {'i': v};
      } else if (v is double) {
        m[k] = {'d': v};
      } else if (v is String) {
        m[k] = {'s': v};
      }
    }
    return m;
  }

  Future<void> applySnapshot(Map<String, dynamic> m) async {
    _acc.clear();
    for (final k in _p.getKeys().toList()) {
      if (!_isProfKey(k)) await _p.remove(k);
    }
    for (final e in m.entries) {
      if (_isProfKey(e.key)) continue;
      final v = e.value;
      if (v is! Map) continue;
      if (v.containsKey('b')) await _p.setBool(e.key, v['b'] == true);
      if (v.containsKey('i')) await _p.setInt(e.key, (v['i'] as num).toInt());
      if (v.containsKey('d')) await _p.setDouble(e.key, (v['d'] as num).toDouble());
      if (v.containsKey('s')) await _p.setString(e.key, '${v['s']}');
      if (v.containsKey('l')) await _p.setStringList(e.key, (v['l'] as List).map((x) => '$x').toList());
    }
    _gifCache.clear();
    _cpCache.clear();
    notifyListeners();
  }

  List<String> get profiles => _p.getStringList('profNames') ?? ['รถคันที่ 1'];
  int get profCur => _i('profCur', 0).clamp(0, profiles.length - 1);

  Future<void> switchProfile(int to) async {
    final names = profiles;
    if (to < 0 || to >= names.length || to == profCur) return;
    await _p.setString('prof_${profCur}', jsonEncode(snapshot()));
    final raw = _p.getString('prof_$to');
    await _p.setInt('profCur', to);
    if (raw != null) {
      try {
        await applySnapshot(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }
    notifyListeners();
  }

  /// เพิ่มรถคันใหม่ (เริ่มจากค่าตั้งของคันปัจจุบัน)
  Future<void> addProfile(String name) async {
    final names = [...profiles, name];
    await _p.setStringList('profNames', names);
    await _p.setString('prof_${names.length - 1}', jsonEncode(snapshot()));
    await switchProfile(names.length - 1);
  }

  Future<void> renameProfile(int i, String name) async {
    final names = [...profiles];
    if (i < 0 || i >= names.length) return;
    names[i] = name;
    await _p.setStringList('profNames', names);
    notifyListeners();
  }

  Future<void> deleteProfile(int i) async {
    final names = [...profiles];
    if (names.length <= 1 || i == profCur) return;
    // เลื่อนข้อมูลโปรไฟล์ที่อยู่หลังขึ้นมา
    for (var k = i; k < names.length - 1; k++) {
      final nx = _p.getString('prof_${k + 1}');
      if (nx != null) {
        await _p.setString('prof_$k', nx);
      } else {
        await _p.remove('prof_$k');
      }
    }
    await _p.remove('prof_${names.length - 1}');
    names.removeAt(i);
    final cur = profCur;
    await _p.setStringList('profNames', names);
    if (i < cur) await _p.setInt('profCur', cur - 1);
    notifyListeners();
  }

  /// สำรองทั้งหมด (ค่าตั้งปัจจุบัน + ทุกโปรไฟล์)
  String exportAll() {
    final profs = <String, dynamic>{};
    for (var i = 0; i < profiles.length; i++) {
      final r = _p.getString('prof_$i');
      if (r != null) profs['$i'] = r;
    }
    return const JsonEncoder.withIndent(' ').convert({
      'app': 'didissnap',
      'ver': 1,
      'current': snapshot(),
      'profNames': profiles,
      'profCur': profCur,
      'profiles': profs,
    });
  }

  Future<bool> importAll(String text) async {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      if (j['app'] != 'didissnap') return false;
      final names = (j['profNames'] as List?)?.map((e) => '$e').toList() ?? ['รถคันที่ 1'];
      for (final k in _p.getKeys().toList()) {
        if (k.startsWith('prof_')) await _p.remove(k);
      }
      await _p.setStringList('profNames', names);
      await _p.setInt('profCur', ((j['profCur'] as num?) ?? 0).toInt().clamp(0, names.length - 1));
      final profs = (j['profiles'] as Map?) ?? {};
      for (final e in profs.entries) {
        await _p.setString('prof_${e.key}', '${e.value}');
      }
      await applySnapshot((j['current'] as Map).cast<String, dynamic>());
      return true;
    } catch (_) {
      return false;
    }
  }
}
