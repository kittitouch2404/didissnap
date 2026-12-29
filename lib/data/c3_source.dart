import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'package:flutter/services.dart';

import 'mono.dart';
import 'app_log.dart';
import 'car_data.dart';
import 'c3_cal.dart';
import 'custom_pid.dart';
import 'c3_winble.dart';
import '../platform_info.dart';
import '../settings.dart' show AppSettings;
import 'c3_link.dart';
import 'elm_source.dart';
import 'hub.dart';
import 'native.dart';
import 'pids.dart';
import 'services.dart' show kTurboStd;
import 'honda_db.dart';

/// แหล่งข้อมูล: ESP32-C3 ที่ช่อง OBD2 (อ่าน CAN / K-line เอง) ต่อทาง Bluetooth BLE
///  C3 ส่งค่ารถมาเอง ~30 ครั้ง/วินาที (DidiNowGw) · DTC / Custom PID / CVT TEMP ฝากให้ C3 ถามรถ
///  รูปแบบแพ็กเก็ตตรงกับ didinow.h (little-endian)
/// รถที่ Superlink ต่ออยู่ (เฟิร์มแวร์ 2026.12.22 ขึ้นไป) · จำแต่ละคันด้วย VIN / ลายนิ้วมือ
class C3Car {
  C3Car(this.state, this.proto, this.nCars, this.bad, this.good, this.nPids, this.vin);
  final int state; // 1 = คันใหม่ (กำลังเรียนรู้) · 2 = รู้จักแล้ว
  final int proto, nCars, bad, good, nPids;
  final String vin;
  static const protoNames = ['search', 'DEMO', 'CAN 500k', 'CAN 250k', 'K ISO9141', 'K KWP fast', 'K KWP slow', 'CAN 500k 29bit', 'CAN 250k 29bit'];
  String get protoName => proto < protoNames.length ? protoNames[proto] : '#$proto';
  static C3Car? parse(Uint8List e) {
    if (e.length < 29) return null;
    final v = String.fromCharCodes(e.sublist(11, 29).takeWhile((c) => c != 0));
    return C3Car(e[5], e[6], e[7], e[8], e[9], e[10], v);
  }
}

/// เฟรมจากโหมดดักฟังบัส CAN (DN_CAPFR)
class CapFrame {
  const CapFrame(this.id, this.ext, this.data);
  final int id;
  final bool ext;
  final List<int> data;
}

class C3Source implements CarSource {
  static final ValueNotifier<C3Car?> car = ValueNotifier<C3Car?>(null);

  /// หน้าดักฟังบัส CAN รับเฟรม: (ความเร็วบัส kbps, จำนวนที่ทิ้ง, เฟรม)
  static void Function(int kbps, int drop, List<CapFrame> f)? onCap;
  late final C3Link _tr; // BLE หรือ WiFi (ตามที่ตั้ง)
  static const int _magic = 0x31444944; // "DID1"
  static const _proto = ['search', 'DEMO', 'CAN 500k', 'CAN 250k', 'K ISO9141', 'K KWP fast', 'K KWP slow', 'CAN 500k 29bit', 'CAN 250k 29bit',
      'Link ECU 1M', 'Link ECU 500k', 'MaxxECU 500k', 'MaxxECU 1M', 'FuelTech FTCAN', 'Haltech 1M', 'MoTeC 1M', 'MoTeC 500k', 'Honda ROM CN2'];

  DataHub? _hub;
  StreamSubscription<dynamic>? _sub;
  Timer? _watch, _cust, _pidT;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  String _bleState = '';
  /// สแกนแบบไม่กรองรอบล่าสุดเห็นอุปกรณ์ BLE กี่ตัว (-1 = ยังไม่รู้) — โชว์ค้างไว้ระหว่างหารอบถัดไป
  int _bleSeen = -1;
  /// รหัสสแกนล้มเหลวล่าสุดของระบบ (0 = ไม่มี) เช่น 2 = ระบบไม่ให้ลงทะเบียนสแกน (ช่องสแกน BLE ของจอเต็ม)
  int _scanErr = 0;
  String _curAddr = '', _pairAddr = '';
  Timer? _authT;
  DateTime _connAt = DateTime.fromMillisecondsSinceEpoch(0), _anyRx = DateTime.fromMillisecondsSinceEpoch(0);
  bool _kicked = false;
  bool _dropPending = false; // หลุดกลางทาง → กำลังจะต่อใหม่แบบเริ่มจากศูนย์
  DateTime _staleKick = DateTime.fromMillisecondsSinceEpoch(0);
  bool _authed = false;
  bool _authSt = false; // กล่องตอบผลยืนยันตัวแล้ว (สาย USB: ยังไม่ตอบ = ขอซ้ำเรื่อย ๆ)
  DateTime _authAsk = DateTime.fromMillisecondsSinceEpoch(0);
  int _link = 1, _proto0 = 0, _rate = 0;
  String _info = '';
  int _myId = 0x2000;
  final Map<int, Completer<Uint8List>> _wait = {};
  bool _running = false;

  @override
  void start(DataHub hub) {
    _hub = hub;
    _tr = switch (hub.settings.c3Link) {
      1 => C3UdpLink(),
      2 => C3SppLink(hub.settings.c3SppAddr),
      3 => kDesktop ? C3SerialLink(hub.settings.c3ComPort) : C3AndroidUsbLink(),
      _ => kDesktop ? C3WinBleLink() : C3BleLink(),
    };
    hub.c3ota.writer = (_tr is C3SppLink || _tr is C3SerialLink || _tr is C3WinBleLink || _tr is C3AndroidUsbLink) ? _tr.write : null; // OTA ทาง Bluetooth ธรรมดา ส่งผ่านช่องเดียวกัน
    _running = true;
    _run();
  }

  Future<void> _run() async {
    final hub = _hub!;
    if (_tr is C3BleLink || _tr is C3SppLink) {
      hub.setLink(this, LinkState.connecting, 'ขอสิทธิ์ Bluetooth...');
      if (!await BtTransport.ensurePermission()) {
        hub.setLink(this, LinkState.error, 'ไม่ได้รับสิทธิ์ Bluetooth (อนุญาต "อุปกรณ์ใกล้เคียง" ให้แอป)');
        return;
      }
    }
    if (!_running) return;
    _sub = _tr.events.listen(_onEvent);
    await _tr.start(hub.settings.c3PairAddr);
    _pairAddr = hub.settings.c3PairAddr;
    hub.setLink(this, LinkState.connecting, 'กำลังหา Superlink...');
    _watch = Timer.periodic(const Duration(milliseconds: 500), (_) => _status());
    _pidT = Timer.periodic(const Duration(milliseconds: 100), (_) => _pidTick());
    // ส่งค่าตั้ง Custom PID / CVT TEMP ให้ C3 (C3 ถามรถเองแล้วส่งค่าให้ทุกจอ) — ส่งซ้ำทุก 15 วิ กัน C3 รีบูต
    hub.settings.addListener(_cfgChanged);
    _cust = Timer.periodic(const Duration(seconds: 15), (_) => _sendCfg(force: true));
  }

  void _onEvent(dynamic e) {
    if (e is String) {
      if (e.startsWith('addr:')) {
        _curAddr = e.substring(5);
        return;
      }
      if (e != _bleState) AppLog.i('Superlink ${_tr is C3AndroidUsbLink ? 'USB' : 'BLE'}: $e');
      if (e == 'connected' && _bleState != 'connected') {
        // ยืนยันตัวกับ C3 ก่อน (จับคู่) — C3 เฟิร์มแวร์เก่าไม่ตอบใน 3 วิ = ใช้ได้ตามเดิม
        _authed = false;
        _authSt = false;
        _connAt = mono();
        _kicked = false;
        final pair = _hub?.c3pair;
        // ส่งคำขอยืนยันซ้ำหลายครั้ง: ตอนเพิ่งต่อ (เปิดเครื่อง/Bluetooth ธรรมดา) แพ็กแรกมักหลุด
        for (final ms in const [300, 1100, 1900, 2700, 3500, 4300]) {
          Timer(Duration(milliseconds: ms), () {
            if (_bleState == 'connected' && !_authed && pair != null) _write(pair.packet(0));
          });
        }
        _authT?.cancel();
        _authT = Timer(const Duration(milliseconds: 5200), () {
          if (_bleState == 'connected' && !_authed) {
            if (_tr is C3AndroidUsbLink) {
              // สาย USB ใช้ได้เฉพาะเฟิร์มแวร์ที่ยืนยันตัวเป็น: มีค่ามาแต่คำตอบยืนยันหาย = สายส่งไม่ครบ ไม่ใช่เฟิร์มแวร์เก่า
              if (_anyRx.isAfter(_connAt)) _linkUp();
              return;
            }
            AppLog.i('Superlink: no pairing reply (old firmware)');
            _hub?.c3pair.setLegacy();
            _linkUp();
          }
        });
      } else if (e != 'connected') {
        _authT?.cancel();
        _authed = false;
        _hub?.c3cal.sender = null;
        HondaLive.sender = null;
        _hub?.c3pair.sender = null;
        _hub?.c3wifi.sender = null;
        _hub?.c3pair.linkChanged();
        car.value = null;
        if (_bleState == 'connected') {
          _hub?.c3ota.onLink(false);
          // สาย USB เปิดพอร์ตได้แต่ยังไม่ตอบ: ตัวต่อสายลองเองอยู่แล้ว (ต่อใหม่ทั้งหมด = ข้อความบอกสาเหตุหายก่อนอ่านทัน)
          if (!(_tr is C3AndroidUsbLink && e.startsWith('usb ไม่มีข้อมูล'))) _fullReconnect('${_tr is C3BleLink ? 'BLE' : 'ลิงก์'} หลุด ($e)');
        }
      }
      _bleState = e;
      if (e.startsWith('no C3 in pairing mode|')) {
        _bleSeen = int.tryParse(e.split('|').last) ?? -1;
        _scanErr = 0;
      }
      if (e.startsWith('scan failed ')) _scanErr = int.tryParse(e.substring(12)) ?? -1;
      if (e == 'connected') _scanErr = 0;
      _status();
      return;
    }
    if (e is! Uint8List || e.length < 6) return;
    _anyRx = mono();
    final b = ByteData.sublistView(e);
    if (b.getUint32(0, Endian.little) != _magic) return;
    switch (e[4]) {
      case 4: // DN_GW
        if (e.length >= 64) _gw(b, e.length);
      case 3: // DN_DTC
        if (e.length >= 10) _complete(b.getUint16(8, Endian.little), e);
      case 6: // DN_GWINFO
        final info = String.fromCharCodes(e.sublist(5).takeWhile((c) => c != 0));
        if (info != _info) AppLog.i('Superlink: $info'); // เก็บทุกข้อความตรวจสาย (ดูย้อนหลังใน "ส่ง log ปัญหา")
        _info = info;
      case 8: // DN_RAWRES
        if (e.length >= 8) _complete(b.getUint16(6, Endian.little), e);
      case 15: // DN_OTAST: สถานะอัปเดตเฟิร์มแวร์ / เวอร์ชัน
        _hub?.c3ota.onStatus(e);
        _hub?.updater.setFam(_hub!.c3ota.fwVer);
      case 13: // DN_CAL: ค่าปรับ gain/offset ปัจจุบันใน C3
        if (e.length >= 112 && e[5] == 0) _calIn(b);
      case 10: // DN_CUST: ค่าของทุกช่อง
        if (e.length >= 28) _custVals(b);
      case 12: // DN_CUSTRAW: คำตอบดิบล่าสุดของช่อง (โชว์ในหน้าทดสอบ)
        if (e.length >= 7) _custRaw(e);
      case 17: // DN_AUTHST: ผลจับคู่
        _authIn(e);
      case 22: // DN_BLK: ก้อนข้อมูล Honda (ถามวน / สแกน)
        HondaLive.onBlk(e);
      case 23: // DN_LINKX: ค่าเพิ่มจากกล่องแต่ง (Link / MaxxECU / FuelTech)
        if (e.length >= 8 + 30 * 4) {
          final d = _hub?.data;
          if (d != null) {
            final n = ((e.length - 8) ~/ 4).clamp(0, d.linkx.length);
            for (var i = 0; i < n; i++) {
              final v = b.getFloat32(8 + i * 4, Endian.little);
              d.linkx[i] = v <= -998 || v.isNaN ? null : v;
              if (d.linkx[i] != null && d.linkx[i] != 0) CarData.linkxSeen[i] = true;
            }
            d.linkAt = mono();
            CarData.linkSeen = true;
          }
        }
      case 19: // DN_WIFIST: สถานะ WiFi ของ C3
        _hub?.c3wifi.onStatus(e);
      case 26: // DN_CAPFR: เฟรมจากโหมดดักฟังบัส CAN
        final cb = onCap;
        if (cb != null && e.length >= 8) {
          final n = e[5];
          final fl = <CapFrame>[];
          for (var i = 0; i < n && 8 + i * 15 + 15 <= e.length; i++) {
            final o = 8 + i * 15;
            final raw = b.getUint32(o, Endian.little);
            final dlc = e[o + 6].clamp(0, 8);
            fl.add(CapFrame(raw & 0x1FFFFFFF, raw & 0x80000000 != 0, e.sublist(o + 7, o + 7 + dlc)));
          }
          cb(e[6] * 10, e[7], fl);
        }
      case 28: // DN_WATCHFR: เฟรมไฟเลี้ยว / ไฟหน้า ที่ขอให้ Superlink ฟัง (รูปแบบเดียวกับ DN_CAPFR)
        if (e.length >= 8) {
          _hub?.lamps.onFrames({
            for (var i = 0; i < e[5] && 8 + i * 15 + 15 <= e.length; i++)
              b.getUint32(8 + i * 15, Endian.little) & 0x7FF: e.sublist(15 + i * 15, 15 + i * 15 + e[14 + i * 15].clamp(0, 8)),
          });
        }
      case 25: // DN_TURBO: ค่าเทอร์โบ / DI มาตรฐาน (เฟิร์มแวร์ 2026.12.23 ขึ้นไป) · NAN = รถไม่มีค่านั้น
        final h = _hub;
        if (h != null && e.length >= 8) {
          final bd = ByteData.sublistView(e);
          final n = e[5];
          for (var i = 0; i < n && i < kTurboStd.length && 8 + i * 4 + 4 <= e.length; i++) {
            h.data.putTurbo(kTurboStd[i].$1, bd.getFloat32(8 + i * 4, Endian.little));
          }
        }
      case 24: // DN_CAR: รถที่ต่ออยู่ (จำแต่ละคัน)
        final c = C3Car.parse(e);
        if (c != null) {
          final old = car.value;
          if (old == null || old.vin != c.vin || old.state != c.state) {
            AppLog.i('Superlink: ${c.state == 2 ? 'รู้จักรถคันนี้แล้ว' : 'รถคันใหม่ กำลังเรียนรู้'} · ${c.protoName} · '
                'VIN ${c.vin.isEmpty ? '-' : c.vin} · PID ${c.nPids} · จำไว้ ${c.nCars} คัน · ข้าม ${c.bad.toRadixString(16)}');
          }
          car.value = c;
        }
    }
  }

  // ---------------- จับคู่ C3
  void _authIn(Uint8List e) {
    final hub = _hub;
    if (hub == null) return;
    _authSt = true;
    final r = hub.c3pair.onStatus(e, _curAddr);
    if (r == 0) {
      // C3 ตัวนี้จับคู่กับจออื่น (คันอื่น) → ตัดแล้วหาตัวอื่น
      AppLog.i('Superlink $_curAddr denied (paired with another car)');
      _tr.reject();
      return;
    }
    if (r > 0 && !_authed) {
      AppLog.i('Superlink ${hub.c3pair.c3}: ${r == 2 ? 'paired NEW' : 'paired ok'} (${hub.c3pair.screens.join(', ')})');
      _pairAddr = hub.settings.c3PairAddr;
      _linkUp();
    }
    hub.updater.setFam(hub.c3pair.fw);
  }

  void _linkUp() {
    if (_authed) return;
    _authed = true;
    _authT?.cancel();
    Timer(const Duration(milliseconds: 200), () => _sendCfg(force: true));
    _hub?.c3cal.sender = _write;
    HondaLive.sender = _write;
    _hub?.c3pair.sender = _write;
    _hub?.c3wifi.sender = _write;
    _hub?.c3wifi.viaWifi = _tr.isWifi;
    _hub?.c3wifi.query();
    _hub?.c3pair.linkChanged();
    _hub?.c3ota.onLink(!_tr.isWifi); // อัปเดตเฟิร์มแวร์ได้เฉพาะทาง Bluetooth
    _hub?.updater.checkC3(); // เทียบเวอร์ชันเฟิร์มแวร์ C3 กับตัวล่าสุดบน GitHub
  }

  /// เปลี่ยน/ลืม C3 ที่จับคู่ → บอกตัวต่อ BLE
  void _pairChanged() {
    final a = _hub?.settings.c3PairAddr ?? '';
    if (a == _pairAddr) return;
    _pairAddr = a;
    _tr.setPair(a);
  }

  void _gw(ByteData b, int n) {
    final hub = _hub;
    if (hub == null) return;
    final d = hub.data;
    d.upd++;
    double f(int o) => b.getFloat32(o, Endian.little);
    final link = b.getUint8(5);
    if (link == 2 && _link != 2) {
      // เพิ่งต่อรถได้ (อาจเป็นรถคันใหม่) → อ่านรายการ PID ใหม่
      _pidReset(d);
      CarData.linkxSeen.fillRange(0, CarData.linkxSeen.length, false); // รถ / กล่องใหม่ → สแกนค่าใหม่
    }
    _link = link;
    _proto0 = b.getUint8(6);
    // กล่องยังอยู่โหมด Link แต่ในแอปปิดไปแล้ว → สั่งกลับโหมด OBD (ไม่เกินทุก 3 วิ)
    if (_proto0 >= 9 && _proto0 <= 16 && !hub.settings.linkEcu && mono().difference(_linkOffAt).inSeconds >= 3) {
      _linkOffAt = mono();
      _tr.write(_cmd(3, 0));
    }
    final afrMode = b.getUint8(7);
    _rate = b.getUint16(10, Endian.little);
    _last = mono();
    if (_link != 2 && _link != 0) return; // ยังไม่ได้ค่ารถ
    // C3 ปรับค่าให้แล้ว (gain/offset) · ความเร็วดิบ = ถอดเกนของ C3 ออก (ไว้เทียบ GPS)
    final cal = hub.c3cal;
    final gs = cal.have && cal.g[C3Cal.iSpd] > 0.2 ? cal.g[C3Cal.iSpd] : 1.0;
    d.rpm = f(16);
    final sp = f(20);
    d.speed = sp;
    d.speedRaw = sp / gs;
    d.ect = f(24);
    d.iat = f(28);
    final v = f(32);
    if (v > 1) d.volt = v;
    d.load = f(36);
    d.tps = f(40);
    final map = f(44);
    if (map > 0) d.map = map;
    final maf = f(48);
    if (maf > 0) {
      d.maf = maf;
      d.mafSample(hub.settings.afrStoich10 / 10.0, 745);
    }
    d.fuel = f(52);
    final stft = f(56);
    d.pidBytes[0x06] = [((stft * 128 / 100) + 128).round().clamp(0, 255)];
    final afr = f(60);
    if ((afrMode == 1 || afrMode == 3) && afr > 5) d.lambda = afr / 14.7;
    if (n >= 72) {
      final t = f(64), o = f(68);
      if (t > -100) d.timing = t;
      if (o > -100) d.oil = o;
    }
    if (n >= 76) {
      final w = f(72);
      if (w > 5 && w < 30) {
        d.wbAfr = w;
        d.wbAt = mono();
        CarData.wbSeen = true;
      } else {
        d.wbAfr = null;
      }
    }
    if (hub.pidPageViews > 0) _fastPids(d);
  }

  // ---------------- หน้า "ค่า OBD2 ทั้งหมด" แบบไว: PID ที่ Superlink อ่านอยู่แล้ว (ส่งมา ~20 ครั้ง/วิ) เติมลงตารางทันที
  //  ไม่ต้องถามซ้ำทีละตัว → PID ที่เหลือวนรอบเร็วขึ้น
  static const _fast = {0x04, 0x05, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F, 0x10, 0x11, 0x2F, 0x42, 0x5C};
  void _fastPids(CarData d) {
    final sp = d.supportedPids;
    int b(num v) => v.round().clamp(0, 255).toInt();
    List<int> w(num v) {
      final x = v.round().clamp(0, 65535).toInt();
      return [x >> 8, x & 255];
    }

    void put(int p, List<int> v) {
      if (sp.contains(p)) d.pidBytes[p] = v;
    }

    if (d.rpm > 0) put(0x0C, w(d.rpm * 4));
    put(0x0D, [b(d.speedRaw)]);
    if (d.ect != null) put(0x05, [b(d.ect! + 40)]);
    if (d.iat != null) put(0x0F, [b(d.iat! + 40)]);
    if (d.load != null) put(0x04, [b(d.load! * 2.55)]);
    if (d.tps != null) put(0x11, [b(d.tps! * 2.55)]);
    if (d.map != null) put(0x0B, [b(d.map!)]);
    if (d.maf != null) put(0x10, w(d.maf! * 100));
    if (d.fuel != null && d.fuel! > 0) put(0x2F, [b(d.fuel! * 2.55)]);
    if (d.timing != null) put(0x0E, [b((d.timing! + 64) * 2)]);
    if (d.volt != null) put(0x42, w(d.volt! * 1000));
    if (d.oil != null) put(0x5C, [b(d.oil! + 40)]);
  }

  /// หลุดกลางทาง: ต่อใหม่แบบเริ่มจากศูนย์ (เหมือนกดยกเลิกแล้วเชื่อมต่อใหม่)
  ///  — ต่อกลับเองแบบเดิมสถานะค้างจากรอบก่อน → ค่าเพี้ยน / ค้างไม่ขยับ
  void _fullReconnect(String why) {
    final hub = _hub;
    if (hub == null || !_running || _dropPending || hub.c3ota.running) return;
    if (mono().difference(hub.c3pair.deniedAt).inSeconds < 20) return; // ตัดเองเพราะจับคู่กับคันอื่น
    _dropPending = true;
    AppLog.i('Superlink: $why -> ต่อใหม่ทั้งหมด');
    // สาย USB: ตัวต่อสายเปิดพอร์ตใหม่เองใน 1 วิ → ต้องเริ่มใหม่ก่อนหน้านั้น (เดิม 1.2 วิ = เพิ่งเปิดได้ก็ถูกปิดแล้วเปิดซ้ำ)
    Timer(Duration(milliseconds: _tr is C3AndroidUsbLink ? 500 : 1200), () {
      if (_running) hub.restart();
    });
  }

  void _status() {
    final hub = _hub;
    if (hub == null || !_running) return;
    // สาย USB หลุดแล้ว = บอกทันที ไม่รอค่าเก่าหมดอายุ (เดิมยังขึ้นว่าต่ออยู่อีก 1.5 วิ บังข้อความสายหลุด)
    final fresh = mono().difference(_last).inMilliseconds < 1500 && (_tr is! C3AndroidUsbLink || _bleState == 'connected');
    if (_tr is C3AndroidUsbLink && _bleState == 'connected' && !_authSt && !hub.c3ota.running &&
        mono().difference(_connAt).inSeconds >= 5 && mono().difference(_authAsk).inSeconds >= 2) {
      _authAsk = mono();
      _write(hub.c3pair.packet(0));
    }
    // ต่ออยู่ ยืนยันแล้ว เคยได้ค่ารถในรอบนี้ แต่ค่ารถหยุดมาเกิน 8 วิ (ค่าค้าง) → ต่อใหม่ทั้งหมด (ไม่เกินทุก 30 วิ)
    final now = mono();
    if (_bleState == 'connected' && _authed && _last.isAfter(_connAt) && !hub.c3ota.running && !hub.dynoActive &&
        now.difference(_last).inSeconds >= 8 && now.difference(_staleKick).inSeconds >= 30) {
      _staleKick = now;
      _fullReconnect('ค่ารถหยุดมา 8 วิ ทั้งที่ยังต่ออยู่');
      return;
    }
    // ต่อติดแต่ไม่มีอะไรส่งมาเลยเกิน 10 วิ (ลิงก์ค้างตอนเปิดเครื่อง) → ต่อใหม่เอง ไม่ต้องกดเอง
    if (_bleState == 'connected' && !_kicked && !hub.c3ota.running) {
      final since = _anyRx.isAfter(_connAt) ? _anyRx : _connAt;
      if (mono().difference(since).inSeconds >= 10) {
        _kicked = true;
        AppLog.i('Superlink: connected but silent 10 s -> reconnect');
        hub.restart();
        return;
      }
    }
    if (hub.dynoActive && _bleState == 'connected') {
      // วัดไดโน: ให้ C3 ถามแค่รอบ/ความเร็ว/TPS (ต่ออายุทุก 1 วิ — C3 หมดอายุเองใน 2.5 วิ)
      final now = mono();
      if (now.difference(_dynoSent).inMilliseconds >= 900) {
        _dynoSent = now;
        _tr.write(_cmd(5, 0));
      }
    }
    if (hub.c3ota.running) {
      hub.setLink(this, LinkState.connecting, 'กำลังอัปเดตเฟิร์มแวร์ Superlink ${(hub.c3ota.progress * 100).round()}%');
    } else if (fresh && (_link == 2 || _link == 0)) {
      final p = _proto0 < _proto.length ? _proto[_proto0] : '?';
      hub.setLink(this, LinkState.connected, _link == 0 ? 'Superlink DEMO (จำลอง)' : 'Superlink · $p · $_rate/s');
    } else if (fresh) {
      hub.setLink(this, LinkState.connecting, _info.isEmpty ? 'Superlink ต่อแล้ว — กำลังหารถ' : 'Superlink: $_info');
    } else if (_bleState == 'connected') {
      hub.setLink(this, LinkState.connecting, _authed ? (_tr is C3AndroidUsbLink && C3AndroidUsbLink.quality.isNotEmpty ? 'สาย USB ส่งไม่ครบ — ${C3AndroidUsbLink.quality}' : 'Superlink ต่อแล้ว — รอค่า') : _tr is C3AndroidUsbLink ? 'เปิดสาย USB ${C3AndroidUsbLink.current} แล้ว — รอ Superlink ตอบ' : 'Superlink ต่อแล้ว — กำลังยืนยันการจับคู่');
    } else {
      final denied = mono().difference(hub.c3pair.deniedAt).inSeconds < 20;
      hub.setLink(
          this,
          LinkState.connecting,
          _bleState == 'Bluetooth off'
              ? 'เปิด Bluetooth ของเครื่องก่อน'
              : _bleState == 'searching C3 (wifi)'
              ? (hub.settings.c3PairAddr.isEmpty
                  ? 'กำลังหา Superlink ทาง WiFi... (จอกับ Superlink ต้องต่อฮอตสปอตเดียวกัน · Superlink ต้องรอจับคู่)'
                  : 'กำลังหา Superlink ทาง WiFi... (จอกับ Superlink ต้องต่อฮอตสปอตเดียวกัน)')
              : _bleState == 'wifi error'
              ? 'เปิดช่อง WiFi ไม่ได้ — ปิดแล้วเปิดแอปใหม่'
              : _bleState == 'location off'
              ? 'จอนี้เป็น Android 11 หรือต่ำกว่า: ต้องเปิด "ตำแหน่ง (Location)" ในตั้งค่าเครื่อง ถึงจะหา Superlink เจอ'
              : _bleState == 'no location permission'
              ? 'อนุญาต "ตำแหน่ง" ให้แอปนี้ก่อน (Android 11 หรือต่ำกว่าต้องใช้หา Bluetooth BLE) แล้วกด เชื่อมต่อใหม่'
              : _bleState == 'spp no device'
              ? 'ยังไม่ได้เลือกตัว Superlink — เมนู การเชื่อมต่อ → เลือกอุปกรณ์ → ค้นหาอุปกรณ์ใกล้ ๆ หรือใส่ที่อยู่ (MAC) เอง'
              : _bleState == 'spp connecting'
              ? 'กำลังต่อ Bluetooth ${hub.settings.c3SppName.isEmpty ? hub.settings.c3SppAddr : hub.settings.c3SppName}...'
              : _bleState.startsWith('spp failed')
              ? 'ต่อ Bluetooth ไม่ได้ — เสียบ Superlink อยู่ไหม? (บอร์ด 30 ขาเท่านั้น · รุ่น ESP32-C3 ใช้ Bluetooth ธรรมดาไม่ได้) จะลองใหม่เรื่อยๆ'
              : _bleState == 'usb no device'
              ? 'ไม่เจอสาย USB ของ Superlink — เสียบสายเข้าช่อง USB ของจอ (ช่องที่เสียบแฟลชไดรฟ์ได้) · Superlink ต้องมีไฟเลี้ยง'
              : _bleState.startsWith('usb perm')
              ? 'เจอ ${_bleState.substring(9)} แล้ว — กด "ตกลง / อนุญาต" ในหน้าต่างที่ขึ้นมา (ติ๊ก "ใช้เป็นค่าเริ่มต้น" จะไม่ถามอีก)'
              : _bleState == 'usb no port'
              ? 'ไม่เจอพอร์ต COM — เสียบสาย USB ของ Superlink (ติดตั้งไดรเวอร์ CP210x / CH340 ถ้าไม่ขึ้นใน Device Manager)'
              : _bleState.startsWith('usb opening')
              ? 'กำลังลอง ${_bleState.substring(12)}...'
              : _bleState.startsWith('usb busy')
              ? 'เปิด ${_bleState.substring(9)} ไม่ได้ — ปิด Serial Monitor / โปรแกรมอื่นที่ใช้พอร์ตนี้อยู่'
              : _bleState.startsWith('usb ไม่มีข้อมูล')
              ? 'พอร์ตนี้ไม่ตอบ (${_bleState.substring(4)}) — ไม่ใช่ Superlink หรือเฟิร์มแวร์เก่า (ต้อง 2026.12.02 ขึ้นไป) กำลังหาต่อ'
              : _bleState.startsWith('usb สายหลุด')
              ? 'สาย USB หลุด${_bleState.contains('หาย') ? ' (จอมองไม่เห็นบอร์ด)' : _bleState.contains('อ่านไม่ได้') ? ' (เห็นบอร์ดแต่อ่านไม่ได้)' : ''} — กำลังต่อใหม่'
              : _bleState.startsWith('usb ')
              ? 'สาย USB: ${_bleState.substring(4)} — กำลังต่อใหม่'
              : _bleState == 'no BLE'
              ? 'จอนี้ไม่มี Bluetooth BLE ให้แอปใช้ — เลือกช่องทาง "Bluetooth ธรรมดา" (Superlink บอร์ด 30 ขา) หรือ WiFi แทน'
              : denied
                  ? 'Superlink ที่เจอเป็นของคันอื่น — กำลังหาตัวของเรา'
                  : _bleState.startsWith('no C3 in pairing mode|0')
                      ? 'จอสแกน Bluetooth แล้วไม่เห็นอุปกรณ์อะไรเลย — ชิป Bluetooth ของจอนี้อาจให้แอปสแกน BLE ไม่ได้ → ใช้ช่องทาง WiFi แทน'
                  : _bleState.startsWith('no C3 in pairing mode|')
                      ? 'ไม่เจอ Superlink ที่รอจับคู่ (จอเห็นอุปกรณ์ Bluetooth รอบตัว ${_bleState.split('|').last} ตัว) — ถอดเสียบ Superlink ใหม่ หรือกด "เพิ่มจอใหม่" จากจอที่จับคู่แล้ว'
                  : _bleState == 'no C3 in pairing mode'
                      ? 'ไม่เจอ Superlink ที่รอจับคู่ — ถอดเสียบ Superlink ใหม่ หรือกด "เพิ่มจอใหม่" จากจอที่จับคู่แล้ว'
                      : hub.settings.c3PairAddr.isEmpty
                          ? _scanErr != 0
                              ? 'ระบบ Bluetooth ของจอไม่ให้แอปสแกน (รหัส $_scanErr) — ปิดแอปอื่นที่ใช้ Bluetooth / ปิดแล้วเปิด Bluetooth ของระบบใหม่ · ถ้ายังไม่ได้ ใช้ช่องทาง WiFi'
                              : 'กำลังหา Superlink เพื่อจับคู่...${_bleSeen < 0 ? '' : _bleSeen == 0 ? ' · รอบก่อนจอสแกนไม่เห็นอุปกรณ์ Bluetooth เลย (ชิปของจออาจสแกน BLE ไม่ได้ → ใช้ WiFi)' : ' · รอบก่อนเห็นอุปกรณ์ Bluetooth $_bleSeen ตัว แต่ไม่มี Superlink'}'
                          : 'กำลังหา Superlink (${hub.settings.c3PairName.isEmpty ? hub.settings.c3PairAddr : hub.settings.c3PairName})...');
    }
  }

  // ---------------- คำขอที่รอคำตอบ (DTC / คำสั่งดิบ)
  void _complete(int id, Uint8List e) {
    final c = _wait.remove(id);
    if (c != null && !c.isCompleted) c.complete(e);
  }

  Future<Uint8List?> _ask(Uint8List pkt, int id, Duration tmo) async {
    final c = Completer<Uint8List>();
    _wait[id] = c;
    final ok = await _tr.write(pkt);
    if (!ok) {
      _wait.remove(id);
      return null;
    }
    try {
      return await c.future.timeout(tmo);
    } on TimeoutException {
      _wait.remove(id);
      return null;
    }
  }

  DateTime _linkOffAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// ลืมรถคันที่ต่ออยู่ แล้วให้ Superlink หารถ / เรียนรู้ใหม่ (เฟิร์มแวร์ 2026.12.22 ขึ้นไป)
  bool rescanCar() {
    if (_bleState != 'connected') return false;
    _tr.write(_cmd(13, 0));
    car.value = null;
    return true;
  }

  /// ดักฟังบัส CAN (เฟิร์มแวร์ 2026.12.23 ขึ้นไป) · mode 0 หยุด · 1 เฉพาะข้อความวินิจฉัย · 2 ทุก ID (เฉพาะที่เปลี่ยน)
  ///  baud 0 หาเอง · 1 500k · 2 250k · 3 1M · ต้องเรียกซ้ำทุก ≤ 2 วิ (Superlink หยุดเองใน 5 วิ แล้วกลับไปถามรถ)
  bool capture(int mode, int baud) {
    if (_bleState != 'connected') return false;
    _tr.write(_cmd(14, (mode & 15) | ((baud & 15) << 4)));
    return true;
  }

  /// รีเซ็ต Superlink (เฟิร์มแวร์ 2026.12.11 ขึ้นไป) → false = ยังไม่ได้ต่อ Bluetooth
  bool reboot() {
    if (_bleState != 'connected') return false;
    _tr.write(_cmd(12, 0));
    return true;
  }

  Uint8List _cmd(int cmd, int id) {
    final b = ByteData(8);
    b.setUint32(0, _magic, Endian.little);
    b.setUint8(4, 5); // DN_GWCMD
    b.setUint8(5, cmd);
    b.setUint16(6, id, Endian.little);
    return b.buffer.asUint8List();
  }

  /// Honda K-Line (ภาษา Honda แบบเครื่อง HDS): op 1 = ปลุกกล่อง (arg 0 แบบ Honda / 1 แบบ fast init) · 2 = อ่านตาราง arg · 3 = จบ
  ///  คืน (n, ไบต์ดิบ) · n: -1 ไม่ตอบ · -2 ไม่รองรับ (รถ CAN / เฟิร์มแวร์เก่า) · -3 ยังไม่ได้ปลุก · -9 หมดเวลา
  Future<(int, List<int>)> hondaK(int op, int arg) async {
    final id = (++_myId) & 0xFFFF;
    final b = ByteData(17);
    b.setUint32(0, _magic, Endian.little);
    b.setUint8(4, 7); // DN_RAWREQ
    b.setUint8(5, 2);
    b.setUint16(6, id, Endian.little);
    b.setUint16(8, 0xFFF1, Endian.little); // DN_HK_HDR
    b.setUint8(10, op);
    b.setUint8(11, arg & 0xFF);
    final r = await _ask(b.buffer.asUint8List(), id, Duration(seconds: op == 1 ? 5 : 3));
    if (r == null || r.length < 8) return (-9, const <int>[]);
    final n = ByteData.sublistView(r).getInt8(5);
    return (n, [for (var i = 0; i < n && 8 + i < r.length; i++) r[8 + i]]);
  }

  /// คำสั่งดิบ -> คำตอบเป็นข้อความ hex แบบ ELM (เช่น "620F1078") ให้ parseUds ใช้ต่อ
  Future<String> raw(int hdr, String hex) async {
    final clean = CustomPid.cleanHex(hex);
    final n = (clean.length ~/ 2).clamp(1, 7);
    final id = (++_myId) & 0xFFFF;
    final b = ByteData(17);
    b.setUint32(0, _magic, Endian.little);
    b.setUint8(4, 7); // DN_RAWREQ
    b.setUint8(5, n);
    b.setUint16(6, id, Endian.little);
    b.setUint16(8, hdr, Endian.little);
    for (var i = 0; i < n; i++) {
      b.setUint8(10 + i, int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16));
    }
    final r = await _ask(b.buffer.asUint8List(), id, const Duration(seconds: 3));
    if (r == null || r.length < 8) return 'TIMEOUT';
    final cnt = ByteData.sublistView(r).getInt8(5);
    if (cnt == -2) return 'K-LINE: ใช้ header อื่นไม่ได้';
    if (cnt <= 0) return 'NO DATA';
    return [for (var i = 0; i < cnt && 8 + i < r.length; i++) r[8 + i].toRadixString(16).padLeft(2, '0').toUpperCase()].join();
  }

  // ---------------- หน้า "ค่า OBD2 ทั้งหมด": ถามทุก PID ที่รถรองรับผ่าน C3 (เฉพาะตอนเปิดหน้านั้น ไม่ถ่วงค่าหลัก)
  DateTime _dynoSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _pidBusy = false;
  int _pidIdx = 0, _pidMaskTry = 0;

  static List<int>? _hexBytes(String r) {
    if (r.isEmpty || r.length.isOdd || !RegExp(r'^[0-9A-F]+$').hasMatch(r)) return null;
    return [for (var i = 0; i < r.length; i += 2) int.parse(r.substring(i, i + 2), radix: 16)];
  }

  // หาไม่ได้จากรายการ (0100) → ไล่ถาม PID ที่แอปรู้จักทีละตัว เก็บเฉพาะตัวที่รถตอบจริง
  List<int>? _scan;
  int _scanIdx = 0, _scanTo = 0;
  bool _scanDone = false;
  final Set<int> _scanHit = {};
  static bool _rescanReq = false;

  /// ปุ่ม "สแกนใหม่" ในหน้า ค่า OBD2 ทั้งหมด: ลืม PID ที่จำไว้ของรถคันนี้ แล้วหาใหม่
  static void requestPidRescan() => _rescanReq = true;

  String get _carKey => car.value?.vin ?? '';

  void _pidReset(CarData d) {
    d.supportedPids.clear();
    d.pidBytes.clear();
    d.pidNote = '';
    _pidMaskTry = 0;
    _scan = null;
    _scanIdx = 0;
    _scanTo = 0;
    _scanHit.clear();
    _scanDone = false;
  }

  void _pidSave(CarData d) {
    final k = _carKey;
    if (k.isNotEmpty && d.supportedPids.isNotEmpty) _hub?.settings.setPidScan(k, d.supportedPids);
  }

  Future<void> _pidTick() async {
    final hub = _hub;
    if (hub == null || !_running || _pidBusy || hub.pidPageViews <= 0 || _link != 2) return;
    _pidBusy = true;
    try {
      final d = hub.data;
      if (_rescanReq) {
        _rescanReq = false;
        final k = _carKey;
        if (k.isNotEmpty) hub.settings.clearPidScan(k);
        _pidReset(d);
      }
      final sc = _scan;
      if (sc != null) {
        // กำลังสแกน: ทีละ 2 ตัวต่อรอบ (ไม่ถ่วงค่าหลัก)
        for (var k = 0; k < 2 && _scanIdx < sc.length && hub.pidPageViews > 0; k++) {
          final p = sc[_scanIdx++];
          final r = await raw(0, '01${p.toRadixString(16).padLeft(2, '0')}');
          final b = _hexBytes(r);
          if (b != null && b.length >= 3 && b[0] == 0x41 && b[1] == p) {
            _scanHit.add(p);
            d.supportedPids.add(p);
            d.pidBytes[p] = b.sublist(2);
            _scanTo = 0;
          } else if (r == 'TIMEOUT') {
            _scanTo++;
          }
          if (_scanTo >= 6 && _scanHit.isEmpty) {
            _scan = null;
            _scanDone = true;
            d.pidNote = 'Superlink ถามค่าเพิ่มจากรถไม่ได้ (ไม่ตอบ) · โชว์เฉพาะค่าที่ Superlink อ่านอยู่';
            return;
          }
        }
        d.pidNote = 'สแกนหาค่า ${_scanIdx}/${sc.length} · เจอ ${_scanHit.length} ค่า';
        if (_scanIdx >= sc.length) {
          _scan = null;
          _scanDone = true;
          d.pidNote = _scanHit.isEmpty
              ? 'สแกนครบแล้ว ไม่เจอค่าเพิ่ม · โชว์เฉพาะค่าที่ Superlink อ่านอยู่'
              : 'สแกนครบ · รถตอบ ${_scanHit.length} ค่า (จำไว้แล้ว ครั้งหน้าขึ้นทันที)';
          _pidSave(d);
        }
        return;
      }
      if (d.supportedPids.isEmpty) {
        // 1) เคยหาเจอกับรถคันนี้แล้ว → ใช้เลย
        final ck = _carKey;
        final mem = ck.isEmpty ? const <int>[] : hub.settings.pidScan(ck);
        if (mem.isNotEmpty) {
          d.supportedPids.addAll(mem);
          d.pidNote = 'ใช้รายการที่จำไว้ของรถคันนี้ (${mem.length} ค่า)';
          return;
        }
        if (_scanDone) return; // สแกนจบแล้ว (ไม่เจอ / ไม่ตอบ) · กด "สแกนใหม่" เพื่อหาอีกรอบ
        // 2) ถามรายการจากรถ: 0100, 0120, 0140 ... อ่านต่อเมื่อบิตสุดท้ายบอกว่ามีชุดถัดไป
        if (_pidMaskTry++ < 2) {
          d.pidNote = 'กำลังถามรายการ PID จากรถ...';
          for (var base = 0; base <= 0xC0; base += 0x20) {
            final b = _hexBytes(await raw(0, '01${base.toRadixString(16).padLeft(2, '0')}'));
            if (b == null || b.length < 6 || b[0] != 0x41 || b[1] != base) break;
            final mask = (b[2] << 24) | (b[3] << 16) | (b[4] << 8) | b[5];
            for (var i = 0; i < 32; i++) {
              if ((mask >> (31 - i)) & 1 == 1) d.supportedPids.add(base + i + 1);
            }
            if (mask & 1 == 0) break;
          }
          if (d.supportedPids.any((p) => !isBitmapPid(p))) {
            d.pidNote = '';
            _pidSave(d);
          } else {
            d.supportedPids.clear();
          }
          return;
        }
        // 3) รถไม่ตอบรายการ → สแกนเอง
        _scan = (kPidDefs.keys.where((p) => !isBitmapPid(p)).toList()..sort());
        _scanIdx = 0;
        _scanTo = 0;
        _scanHit.clear();
        d.pidNote = 'รถไม่ตอบรายการ PID → สแกนหาเอง...';
        return;
      }
      // PID ที่ได้จากค่าหลักอยู่แล้ว (_fastPids) ไม่ต้องถามซ้ำ
      final ids = d.supportedPids.where((p) => !isBitmapPid(p) && !_fast.contains(p)).toList()..sort();
      if (ids.isEmpty) return;
      for (var k = 0; k < 4 && hub.pidPageViews > 0; k++) {
        final p = ids[_pidIdx++ % ids.length];
        final b = _hexBytes(await raw(0, '01${p.toRadixString(16).padLeft(2, '0')}'));
        if (b != null && b.length >= 3 && b[0] == 0x41 && b[1] == p) d.pidBytes[p] = b.sublist(2);
      }
    } finally {
      _pidBusy = false;
    }
  }

  // ---------------- Custom PID / CVT TEMP: C3 ถามเอง
  String _cfgSig = '';
  bool _lampWas = false;
  Timer? _cfgDeb;
  void _cfgChanged() {
    _pairChanged();
    // พิมพ์ header/คำสั่งทีละตัว → รอให้หยุดพิมพ์ก่อนค่อยส่ง (ไม่ยิง BLE ทุกตัวอักษร)
    _cfgDeb?.cancel();
    _cfgDeb = Timer(const Duration(milliseconds: 600), _sendCfg);
    _speedPush();
  }

  Future<bool> _write(Uint8List p) => _tr.write(p);

  // ---------------- ชดเชยความเร็วของแอป (ตั้งเอง / GPS) = SPEED GAIN ใน C3 (ค่าเดียวกันทุกจอ)
  void _calIn(ByteData b) {
    final hub = _hub;
    if (hub == null) return;
    final cal = hub.c3cal;
    final first = !cal.have;
    if (!cal.fromPacket(b)) return;
    final s = hub.settings;
    final gs = cal.g[C3Cal.iSpd];
    if ((s.speedCal - gs).abs() < 0.0005) return;
    final auto = s.speedCalAutoOn && s.speedCalAutoN >= 20;
    // C3 ยังไม่เคยตั้ง แต่แอปตั้งไว้ → ย้ายค่าของแอปไป C3 · โหมด GPS อัตโนมัติ → แอปเป็นคนกำหนด
    if (auto || (first && cal.ver == 0 && (s.speedCal - 1).abs() > 0.0005)) {
      _speedPush();
    } else {
      s.speedCal1000 = (gs * 1000).round(); // ปรับจากจอ S3 / หน้าตั้งค่า C3 → ใช้ค่าของ C3
    }
  }

  void _speedPush() {
    final cal = _hub?.c3cal;
    if (cal == null || !cal.have || !cal.connected) return;
    final v = _hub!.settings.speedCal;
    if ((v - cal.g[C3Cal.iSpd]).abs() < 0.0005) return;
    cal.setGain(C3Cal.iSpd, v);
  }

  static String _ascii(String t, int n) {
    final a = t.replaceAll('°', '').replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
    return a.length > n ? a.substring(0, n) : a;
  }

  /// สูตร CVT TEMP แบบเลือกจากเมนู -> สูตรตัวอักษร (เลื่อน A/B ตามไบต์ที่เลือก)
  static String _cvtFml(int f, int byte) {
    // ชื่อไบต์แบบ Torque: 0-25 = A-Z · 26-51 = AA-AZ
    String L(int k) => k < 26 ? String.fromCharCode(65 + k) : 'A${String.fromCharCode(65 + k - 26)}';
    final k = byte.clamp(0, 50);
    final a = L(k), bb = L(k + 1);
    return switch (f) {
      1 => a,
      2 => '($a*256+$bb)/10-40',
      3 => '(($a*256+$bb)-2731)/10',
      4 => '$a-50',
      5 => '($a*9/5-58-32)*5/9',
      _ => '$a-40',
    };
  }

  Uint8List _custPkt(int slot, bool on, int hdr, String cmdHex, int dec, double lo, double hi, String name, String unit, String fml) {
    final b = ByteData(84);
    b.setUint32(0, _magic, Endian.little);
    b.setUint8(4, 9); // DN_CUSTSET
    b.setUint8(5, slot);
    final cmd = CustomPid.cleanHex(cmdHex);
    final n = (cmd.length ~/ 2).clamp(0, 7);
    b.setUint8(6, on && n > 0 ? 1 : 0);
    b.setUint8(7, n);
    b.setUint16(8, hdr, Endian.little);
    for (var i = 0; i < n; i++) {
      b.setUint8(10 + i, int.parse(cmd.substring(i * 2, i * 2 + 2), radix: 16));
    }
    b.setUint8(17, dec.clamp(0, 2));
    b.setFloat32(18, lo, Endian.little);
    b.setFloat32(22, hi, Endian.little);
    void str(int off, int len, String t) {
      final u = ascii.encode(_ascii(t, len - 1));
      for (var i = 0; i < u.length; i++) {
        b.setUint8(off + i, u[i]);
      }
    }
    str(26, 12, name);
    str(38, 6, unit);
    str(44, 40, fml.toUpperCase());
    return b.buffer.asUint8List();
  }

  List<Uint8List> _cfgPkts() {
    final s = _hub!.settings;
    final out = <Uint8List>[];
    // ช่องใน Superlink: 0-3 = CUSTOM 1-4 · 4 = CVT TEMP · 5-12 = CUSTOM 5-12 (เฟิร์มแวร์ 2026.12.25 ขึ้นไป · ตัวเก่าไม่สนช่อง 5 ขึ้นไป)
    for (var k = 0; k < AppSettings.nCustom; k++) {
      if (k == 4) {
        final h = encodeHdr(s.cvtHdr);
        out.add(_custPkt(4, s.cvtTempOn && s.cvtReq.length >= 4 && h != null, h ?? 0, s.cvtReq, 0, 40,
            120, 'CVT TEMP', 'C', _cvtFml(s.cvtFml, s.cvtByte)));
      }
      final c = s.customPid(k);
      out.add(_custPkt(_slotOf(k), c.valid, encodeHdr(c.hdr) ?? 0, c.cmd, c.dec, c.lo, c.hi,
          c.label, c.unit, c.formula));
    }
    // ก้อนข้อมูล Honda ที่ต้องถามวน (จากค่าที่เลือกในหน้าสแกน) · ว่าง = หยุดถาม
    //  ถี่สุด (0) ต้องเฟิร์มแวร์ 2026.12.06a ขึ้นไป (สลับกับ OBD 1:1) · ตัวเก่า gap 0 = ถามแต่ก้อน รอบ/ความเร็วหยุด → ใช้ 50 ms แทน
    final fw = (_hub?.c3ota.fwVer ?? '').split(' ').last;
    final oldFw = RegExp(r'^\d{4}\.\d{2}\.\d{2}').hasMatch(fw) && fw.compareTo('2026.12.06a') < 0;
    // ไฟเลี้ยว / ไฟหน้า: ให้ Superlink ฟังเฟรมของรถไปด้วย (เฟิร์มแวร์ 2026.12.30 ขึ้นไป · ตัวเก่าไม่สนใจ)
    if (_hub!.lamps.enabled) out.add(_hub!.lamps.packet());
    out.add(HondaLive.packet(HondaLive.neededDids(s), gapMs: s.hondaGap == 0 && (oldFw || fw.isEmpty) ? 50 : s.hondaGap));
    // Link ECU Generic Dash: ให้ Superlink ฟังสตรีมจากกล่อง (ไม่ส่งอะไรออกบัส) · ต้องเฟิร์มแวร์ 2026.12.09a ขึ้นไป
    if (s.ecuKind == 1) out.add(_cmd(6, s.linkId));
    if (s.ecuKind == 2) out.add(_cmd(7, s.maxxId));
    if (s.ecuKind == 3) out.add(_cmd(8, 0));
    if (s.ecuKind == 4) out.add(_cmd(9, s.linkId));
    if (s.ecuKind == 5) out.add(_cmd(10, 0)); // Haltech (fw 2026.12.10b+)
    if (s.ecuKind == 6) out.add(_cmd(11, 0)); // MoTeC Set 3 (fw 2026.12.10b+)
    return out;
  }

  Future<void> _sendCfg({bool force = false}) async {
    if (_hub == null || !_running || _bleState != 'connected') return;
    final pk = _cfgPkts();
    final sig = pk.map((p) => base64.encode(p)).join();
    if (!force && sig == _cfgSig) return;
    _cfgSig = sig;
    // เพิ่งปิดฟังก์ชันไฟ → บอกให้เลิกฟัง 1 ครั้ง (ไม่ส่งซ้ำ เผื่อจออีกเครื่องยังใช้อยู่)
    final lampOn = _hub!.lamps.enabled;
    if (_lampWas && !lampOn) await _tr.write(_hub!.lamps.packet());
    _lampWas = lampOn;
    for (final p in pk) {
      await _tr.write(p);
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  }

  /// CUSTOM k (0-11) → ช่องใน Superlink (ข้ามช่อง 4 = CVT TEMP)
  static int _slotOf(int k) => k < 4 ? k : k + 1;

  /// ช่องใน Superlink → CUSTOM k (-1 = CVT TEMP)
  static int _custOf(int slot) => slot < 4 ? slot : (slot == 4 ? -1 : slot - 1);

  void _custVals(ByteData b) {
    final d = _hub?.data;
    if (d == null) return;
    final now = mono();
    void put(int slot, double v) {
      final k = _custOf(slot);
      if (k < 0) {
        d.cvtTemp = v;
        d.cvtAt = now;
      } else if (k < d.cust.length) {
        d.cust[k] = v;
        d.custAt[k] = now;
      }
    }

    final have = b.getUint8(5);
    for (var i = 0; i < 5; i++) {
      if ((have >> i) & 1 != 0) put(i, b.getFloat32(8 + i * 4, Endian.little));
    }
    // ส่วนต่อท้าย (เฟิร์มแวร์ 2026.12.25+): ช่อง 5-12
    if (b.lengthInBytes >= 64) {
      final have2 = b.getUint8(28);
      for (var i = 0; i < 8; i++) {
        if ((have2 >> i) & 1 != 0) put(5 + i, b.getFloat32(32 + i * 4, Endian.little));
      }
    }
  }

  void _custRaw(Uint8List e) {
    final d = _hub?.data;
    if (d == null) return;
    final slot = e[5];
    final n = ByteData.sublistView(e).getInt8(6);
    final txt = n == -2
        ? 'K-LINE: ใช้ header อื่นไม่ได้'
        : n <= 0
            ? 'NO DATA'
            : [for (var i = 0; i < n && 7 + i < e.length; i++) e[7 + i].toRadixString(16).padLeft(2, '0').toUpperCase()].join();
    final k = _custOf(slot);
    if (k < 0) {
      d.cvtRaw = txt;
    } else if (k < d.custRaw.length) {
      d.custRaw[k] = txt;
    }
  }

  // ---------------- DTC
  Future<Uint8List?> _dtc(int cmd) => _ask(_cmd(cmd, (++_myId) & 0xFFFF), _myId & 0xFFFF, const Duration(seconds: 12));

  @override
  Future<List<String>> readDtc() async {
    final r = await _dtc(1);
    if (r == null) throw Exception('Superlink ไม่ตอบ');
    if (r[5] != 1) throw Exception('อ่านโค้ดไม่สำเร็จ');
    final n = r[6].clamp(0, 16);
    return [
      for (var i = 0; i < n && 10 + i * 6 + 5 <= r.length; i++)
        String.fromCharCodes(r.sublist(10 + i * 6, 10 + i * 6 + 6).takeWhile((c) => c != 0)),
    ];
  }

  @override
  Future<bool> clearDtc() async {
    final r = await _dtc(2);
    return r != null && r[5] == 1;
  }

  /// รถที่ต่ออยู่คุยทาง CAN (ไฟเลี้ยว / ไฟหน้า ฟังได้เฉพาะรถ CAN) · null = ยังไม่ได้ต่อรถ
  bool? get isCan => _link == 2 && _bleState == 'connected' ? _isCanProto : null;
  bool get _isCanProto => _proto0 == 2 || _proto0 == 3 || _proto0 == 7 || _proto0 == 8;

  @override
  Future<List<String>> readPending() async {
    final r = await raw(0, '07');
    if (!RegExp(r'^47[0-9A-F]*$').hasMatch(r)) return const [];
    return ElmSource.parseDtc(r, _isCanProto, '47');
  }

  @override
  Future<String?> obdRaw(String hex) async {
    final r = await raw(0, hex);
    return RegExp(r'^[0-9A-F]+$').hasMatch(r) ? r : null;
  }

  @override
  Future<void> stop() async {
    _running = false;
    _hub?.settings.removeListener(_cfgChanged);
    _hub?.c3cal.sender = null;
    _hub?.c3ota.onLink(false);
    _watch?.cancel();
    _cust?.cancel();
    _cfgDeb?.cancel();
    _pidT?.cancel();
    _authT?.cancel();
    _hub?.c3pair.sender = null;
    _hub?.c3wifi.sender = null;
    await _sub?.cancel();
    _sub = null;
    await _tr.stop();
  }
}
