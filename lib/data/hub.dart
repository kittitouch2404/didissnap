import 'dart:async';

import 'package:flutter/foundation.dart';

import 'mono.dart';
import '../settings.dart';
import 'assistant.dart';
import 'c3_cal.dart';
import 'peaks.dart';
import 'c3_ota.dart';
import 'c3_pair.dart';
import 'c3_wifi.dart';
import 'c3_source.dart';
import 'car_data.dart';
import 'car_lamps.dart';
import 'cyd_link.dart';
import 'demo_source.dart';
import 'elm_source.dart';
import 'esp32_source.dart';
import 'perf.dart';
import 'laptimer.dart';
import 'telemetry.dart';
import 'services.dart';
import 'updater.dart';
import 'app_log.dart';
import 'honda_db.dart';

enum LinkState { idle, connecting, connected, error }

/// โหมดการอ่านค่า: ปกติ / เน้นความเร็ว (จับเวลา) / อ่านทุก PID (หน้าตาราง)
enum PollMode { normal, perf, allPids }

abstract class CarSource {
  void start(DataHub hub);
  Future<void> stop();
  Future<List<String>> readDtc();

  /// รหัสรอยืนยัน (Mode 07: เกิดแล้วแต่ยังไม่ติดไฟโชว์)
  Future<List<String>> readPending();

  /// ส่งคำสั่ง OBD ดิบ (เช่น "020C00") → คำตอบเป็นข้อความ hex · null = แหล่งข้อมูลนี้ทำไม่ได้
  Future<String?> obdRaw(String hex);
  Future<bool> clearDtc();
}

String errText(Object e) {
  final s = e.toString();
  return s.startsWith('Exception: ') ? s.substring(11) : s;
}

/// ศูนย์กลางข้อมูล: ถือค่ารถล่าสุด + สถานะการเชื่อมต่อ
/// หน้าปัดอ่าน [data] ตรง ๆ ทุกเฟรม (ไม่ notify ทุกค่า เพื่อความลื่น)
class DataHub extends ChangeNotifier {
  DataHub(this.settings) {
    setMetricSettings(settings);
    settings.addListener(_onSettings);
    _tripTimer = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    // กราฟย้อนหลัง 20 ครั้ง/วินาที (History.hz) + อัตราการได้ค่าจากรถ (ครั้ง/วินาที)
    _histTimer = Timer.periodic(Duration(milliseconds: 1000 ~/ History.hz), (_) {
      if (state == LinkState.connected) history.add(data, settings);
      final now = mono();
      final ms = now.difference(_rateAt).inMilliseconds;
      if (ms >= 1000) {
        rateHz = (data.upd - _rateN) * 1000 / ms;
        _rateN = data.upd;
        _rateAt = now;
      }
    });
    // บันทึก CSV แยกจังหวะ: ทุก 40 ms (สูงสุด 25 แถว/วินาที) ให้ log ละเอียดเท่าค่าที่เข้ามาจริง
    _logTimer = Timer.periodic(const Duration(milliseconds: 40), (_) => logger.tick(data, state == LinkState.connected));
    cyd = CydLink(settings, this)..start();
    gps.on; // เริ่ม GPS ถ้าตั้งโหมดอัตโนมัติไว้
    Timer(const Duration(seconds: 15), () => updater.check(auto: true));
    Timer(const Duration(seconds: 2), () => tele);   // เริ่มส่งค่าสด ถ้าเปิดไว้
  }

  late final AlertEngine alerts = AlertEngine(settings);
  /// ผู้ช่วยเตือน (พูดภาษาไทย + กล่องข้อความ)
  late final DriveAssistant assistant = DriveAssistant(settings);
  late final GpsCal gps = GpsCal(settings, data);
  /// ค่าปรับ gain/offset ที่เก็บใน C3 (โหมด C3)
  final C3Cal c3cal = C3Cal();
  /// อัปเดตเฟิร์มแวร์ C3 ทาง BLE
  final C3Ota c3ota = C3Ota();
  late final Updater updater = Updater(settings);
  late final DataLogger logger = DataLogger(settings);
  final PeakTracker peaks = PeakTracker();
  final History history = History();
  DateTime _lastTick = mono(), _lastFlush = mono();

  /// ทุก 0.1 วินาที: ทริป / น้ำมัน / เตือน / บันทึก / กราฟ
  void _tick() {
    final now = mono();
    final dt = (now.difference(_lastTick).inMicroseconds / 1e6).clamp(0.0, 1.0);
    _lastTick = now;
    final conn = state == LinkState.connected;
    if (conn) {
      final km = data.speed * dt / 3600;
      data.trip += km;
      final lph = data.fuelLph;
      final fresh = lph != null && now.difference(data.mafAt).inSeconds < 5;
      settings.addTrip(km, fresh ? lph * dt / 3600 : 0, fresh ? km : 0);
    }
    if (now.difference(_lastFlush).inSeconds >= 10) {
      _lastFlush = now;
      settings.flushTrip();
    }
    alerts.tick(data, conn);
    assistant.tick(data, conn);
    if (conn) peaks.tick(data, settings);
  }

  /// ส่งค่าต่อให้จอ ESP32 CYD ทาง WiFi
  late final CydLink cyd;

  Timer? _tripTimer, _logTimer, _histTimer;

  /// ได้ค่าจากรถกี่ครั้ง/วินาที (คำตอบจากรถ หรือแพ็กเก็ตจาก Superlink)
  double rateHz = 0;
  int _rateN = 0;
  DateTime _rateAt = mono();

  /// หน้าที่กำลังแสดงอยู่บอกว่าควรอ่านค่าแบบไหน
  PollMode pollMode = PollMode.normal;

  /// PID ที่หน้าจอปัจจุบันโชว์อยู่ (ให้ K-line อ่านถี่กว่าค่าอื่น)  หน้า GIF ตั้งตามช่องที่เลือก
  List<String> focusPids = const ['11', '04'];

  /// หน้า "ค่า OBD2 ทั้งหมด" เปิดอยู่กี่หน้า (โหมด C3: แอปถาม PID ทั้งหมดเองเฉพาะตอนเปิดหน้านี้)
  int pidPageViews = 0;

  /// กำลังวัดไดโน (โหมด C3: บอก C3 ให้ถามรอบ/ความเร็วถี่ขึ้น)
  bool dynoActive = false;

  /// ตัวจับเวลาออกตัว
  late final PerfRecorder perf = PerfRecorder(this);
  late final LapTimer lap = LapTimer(this);
  /// ส่งค่าสดไปพิท (รถ) / รับค่าสดจากรถ (พิท) ผ่าน MQTT
  late final Telemetry tele = Telemetry(this);
  late final C3Pair c3pair = C3Pair(settings);
  late final C3Wifi c3wifi = C3Wifi();

  final AppSettings settings;
  final CarData data = CarData();
  /// ไฟเลี้ยว / ไฟหน้า ที่ฟังจาก CAN (ผ่าน Superlink)
  late final CarLamps lamps = CarLamps(settings);
  LinkState state = LinkState.idle;
  String message = '';

  CarSource? _src;
  String _sig = '';
  int _gen = 0;
  bool _disposed = false;

  String _signature() => '${settings.source.index}|${settings.btAddress}|${settings.elmComPort}@${settings.elmBaud}|${settings.c3ComPort}|'
      '${settings.elmHost}:${settings.elmPort}|${settings.j2534Dll}|${settings.svcJ2534Verbose}|${settings.svcKGap}|'
      '${settings.espHost}:${settings.espPort}';

  /// ผู้ใช้กดตัดการเชื่อมต่อเอง (ปุ่ม / F3) — ไม่ต่อใหม่เองจนกว่าจะกดต่อ
  bool userOff = false;

  /// ตัดการเชื่อมต่อ (ปล่อยสาย/พอร์ตให้โปรแกรมอื่นใช้ได้)
  Future<void> disconnectUser() async {
    if (userOff) return;
    userOff = true;
    if (state == LinkState.connected) history.gap();
    final g = ++_gen;
    final old = _src;
    _src = null;
    state = LinkState.idle;
    message = 'ตัดการเชื่อมต่อแล้ว (F3 / ปุ่ม เชื่อมต่อ = ต่อใหม่)';
    AppLog.i('การเชื่อมต่อ: ผู้ใช้ตัดเอง');
    notifyListeners();
    await old?.stop();
    if (g == _gen && userOff) {
      state = LinkState.idle;
      notifyListeners();
    }
  }

  /// ต่อกลับ (หลังตัดเอง) หรือเชื่อมต่อใหม่
  Future<void> connectUser() async {
    userOff = false;
    await restart();
  }

  Future<void> toggleLink() => userOff ? connectUser() : disconnectUser();

  void _onSettings() {
    if (!settings.unlocked) return; // ยังไม่ใส่รหัสเข้าแอป = ไม่ต่อรถ
    if (userOff) return; // ตัดเองอยู่ = ไม่ต่อใหม่จนกว่าจะกดต่อ
    if (_signature() != _sig) restart();
  }

  void start() {
    _sig = _signature();
    data.reset();
    HondaLive.s = settings;
    HondaLive.d = data;
    HondaLive.demo = settings.source == SourceType.demo;
    HondaDb.load();
    final CarSource s = switch (settings.source) {
      SourceType.demo => DemoSource(settings),
      SourceType.btElm =>
        ElmSource('Bluetooth', () => BtTransport(settings.btAddress)),
      SourceType.wifiElm => ElmSource(
          'WiFi', () => TcpTransport(settings.elmHost, settings.elmPort)),
      SourceType.esp32 => Esp32Source(settings.espHost, settings.espPort),
      SourceType.c3 => C3Source(),
      SourceType.comElm => ElmSource('USB', () => SerialTransport(settings.elmComPort, settings.elmBaud)),
      SourceType.j2534 => ElmSource('OpenPort',
          () => J2534Transport(settings.j2534Dll, verbose: settings.svcJ2534Verbose, kgap: settings.svcKGap), honda: true),
    };
    _src = s;
    s.start(this);
  }

  /// รีเซ็ต Superlink จากระยะไกล (หน้าพิทสั่ง): สั่งบอร์ดรีสตาร์ต แล้วต่อใหม่ · ไม่ใช่ Superlink = ต่อใหม่อย่างเดียว
  Future<String> resetLink() async {
    final src = _src;
    if (src is C3Source && src.reboot()) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      await restart();
      return 'รีเซ็ต Superlink แล้ว กำลังต่อใหม่';
    }
    await restart();
    return 'ต่อ OBD ใหม่แล้ว';
  }

  Future<void> restart() async {
    userOff = false;
    final g = ++_gen;
    final old = _src;
    _src = null;
    await old?.stop();
    if (_disposed || g != _gen) return;
    start();
  }

  /// แหล่งข้อมูลเรียกเพื่ออัปเดตสถานะ (ถ้าไม่ใช่แหล่งปัจจุบันจะถูกเมิน)
  // สถิติการเชื่อมต่อ (โหมดเซอร์วิส)
  int linkConnects = 0, linkDrops = 0;
  DateTime? connectedAt;
  final DateTime openedAt = DateTime.now();

  void setLink(CarSource from, LinkState s, String msg) {
    if (_disposed || !identical(from, _src)) return;
    // ไม่จดทุกครั้งที่แค่ตัวเลข "x/s" เปลี่ยน (เดิมจดทุกวินาที → log เกือบทั้งไฟล์เป็นบรรทัดนี้)
    String strip(String m) => m.replaceAll(RegExp(r' · \d+/s\b'), '');
    if (s != state || strip(msg) != strip(message)) AppLog.i('การเชื่อมต่อ: ${s.name} · $msg');
    if (s == LinkState.connected && state != LinkState.connected) {
      linkConnects++;
      connectedAt = DateTime.now();
    } else if (s != LinkState.connected && state == LinkState.connected) {
      linkDrops++;
      connectedAt = null;
      history.gap();
    }
    state = s;
    message = msg;
    notifyListeners();
  }

  /// แหล่งข้อมูล ESP32 ที่ใช้อยู่ (null = ไม่ได้ใช้โหมด ESP32)
  Esp32Source? get esp32 {
    final s = _src;
    return s is Esp32Source ? s : null;
  }

  Future<List<String>> readDtc() {
    final s = _src;
    if (s == null) return Future.error(Exception('ยังไม่ได้เชื่อมต่อ'));
    return s.readDtc();
  }

  Future<bool> clearDtc() {
    final s = _src;
    if (s == null) return Future.error(Exception('ยังไม่ได้เชื่อมต่อ'));
    return s.clearDtc();
  }

  Future<List<String>> readPending() async {
    final s = _src;
    if (s == null) return const [];
    try {
      return await s.readPending();
    } catch (_) {
      return const [];
    }
  }

  /// ถามกล่องที่เลือกเอง (header 16 บิตแบบ encodeHdr) — Superlink หรือสาย J2534 · null = ทำไม่ได้
  Future<String?> rawHdr(int hdr, String hex) async {
    final s = _src;
    if (state != LinkState.connected) return null;
    try {
      if (s is ElmSource && s.honda) return await s.raw(hdr, hex);
      if (s is! C3Source) return null;
      return await s.raw(hdr, hex);
    } catch (_) {
      return null;
    }
  }

  /// Superlink ที่ต่ออยู่ (สำหรับสแกน Honda K-Line) · null = ไม่ได้ใช้ Superlink
  C3Source? get c3 {
    final s = _src;
    return s is C3Source ? s : null;
  }

  bool get canRawHdr {
    final s = _src;
    return s is C3Source || (s is ElmSource && s.honda);
  }

  /// เตือนเฟิร์มแวร์ไม่ตรงกัน (โชว์ในเมนูการเชื่อมต่อ)
  List<String> get fwWarnings {
    if (settings.source != SourceType.c3) return const [];
    final w = <String>[];
    final p = c3pair;
    final fw = p.fw.isNotEmpty ? p.fw : c3ota.fwVer;
    final latest = updater.c3Latest;
    if (p.legacy) w.add('Superlink เฟิร์มแวร์เก่า ยังไม่มีระบบจับคู่ — อัปเดต Superlink');
    if (fw.isNotEmpty && latest.isNotEmpty && fw.startsWith(latest.substring(0, 2)) && fw.compareTo(latest) < 0) w.add('Superlink มีเวอร์ชันใหม่ $latest (ตอนนี้ $fw)');
    if (p.legacyN > 0) w.add('มีจอรุ่นเก่า (ไม่มีระบบจับคู่) พยายามต่อ Superlink ${p.legacyN} ครั้ง — อัปโหลดโค้ดจอ S3 / CYD ชุดใหม่');
    return w;
  }

  Future<String?> obdRaw(String hex) async {
    final s = _src;
    if (s == null || state != LinkState.connected) return null;
    try {
      return await s.obdRaw(hex);
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _tripTimer?.cancel();
    _logTimer?.cancel();
    _histTimer?.cancel();
    settings.flushTrip();
    logger.close();
    cyd.dispose();
    perf.dispose();
    lap.dispose();
    settings.removeListener(_onSettings);
    _src?.stop();
    super.dispose();
  }
}
