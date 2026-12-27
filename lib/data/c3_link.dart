import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'app_log.dart';
import 'native.dart';
import 'winserial.dart';

/// ทางเชื่อมแอป ↔ C3: Bluetooth BLE (ปกติ) หรือ WiFi (ฮอตสปอตเดียวกัน — จอรถที่ไม่มี BLE)
/// events: String = สถานะ ('connected' / 'disconnected' / 'addr:XX' / ...) · Uint8List = แพ็กเก็ตจาก C3
abstract class C3Link {
  Stream<dynamic> get events;
  Future<void> start(String pairAddr);
  Future<void> stop();
  Future<bool> write(Uint8List p);
  void reject();
  void setPair(String addr);
  bool get isWifi;
}

class C3BleLink implements C3Link {
  static const _ev = EventChannel('didissnap/c3');
  @override
  Stream<dynamic> get events => _ev.receiveBroadcastStream();
  @override
  Future<void> start(String pairAddr) async => Native.m.invokeMethod('c3Start', {'addr': pairAddr});
  @override
  Future<void> stop() async {
    try {
      await Native.m.invokeMethod('c3Stop');
    } catch (_) {}
  }

  @override
  Future<bool> write(Uint8List p) async => await Native.m.invokeMethod<bool>('c3Write', {'b': p}) ?? false;
  @override
  void reject() => Native.m.invokeMethod('c3Reject');
  @override
  void setPair(String addr) => Native.m.invokeMethod('c3SetPair', {'addr': addr});
  @override
  bool get isWifi => false;
}

/// WiFi: C3 ประกาศตัว (DN_BEACON) ทุก 1 วิ ที่พอร์ต 35101 → เลือก C3 ของเรา → ส่ง/รับแพ็กเก็ตทาง UDP
class C3UdpLink implements C3Link {
  static const portC3 = 35100, portApp = 35101;
  static const _magic = 0x31444944;
  final _ctrl = StreamController<dynamic>.broadcast();
  RawDatagramSocket? _s;
  InternetAddress? _peer;
  String _peerMac = '', _pair = '';
  DateTime _lastRx = DateTime.fromMillisecondsSinceEpoch(0);
  final _rejected = <String, DateTime>{};
  Timer? _t;
  DateTime _lastBeacon = DateTime.fromMillisecondsSinceEpoch(0);
  bool _run = false;

  @override
  bool get isWifi => true;
  @override
  Stream<dynamic> get events => _ctrl.stream;

  @override
  Future<void> start(String pairAddr) async {
    _pair = pairAddr.toUpperCase();
    _run = true;
    try {
      await Native.m.invokeMethod('wifiLock', {'on': true}); // ให้เครื่องรับ broadcast ได้ (บางจอกรองทิ้ง)
    } catch (_) {}
    await _bind();
    _t = Timer.periodic(const Duration(milliseconds: 1500), (_) => _tick());
  }

  Future<void> _bind() async {
    try {
      final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, portApp, reuseAddress: true);
      s.broadcastEnabled = true;
      s.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        Datagram? d;
        while ((d = s.receive()) != null) {
          _in(d!);
        }
      });
      _s = s;
      _ctrl.add('searching C3 (wifi)');
    } catch (e) {
      _ctrl.add('wifi error');
    }
  }

  static String _str(Uint8List b, int off, int len) {
    final out = <int>[];
    for (var i = off; i < off + len && i < b.length && b[i] != 0; i++) {
      out.add(b[i]);
    }
    return String.fromCharCodes(out);
  }

  void _in(Datagram d) {
    final b = d.data;
    if (b.length < 6 || ByteData.sublistView(b).getUint32(0, Endian.little) != _magic) return;
    if (b[4] == 20) {
      // DN_BEACON: open(5) pad(6,7) mac[18](8) name[16](26)
      _lastBeacon = DateTime.now();
      if (_peer != null) return;
      final open = b[5] == 1;
      final mac = _str(b, 8, 18).toUpperCase();
      final rj = _rejected[mac];
      if (rj != null && DateTime.now().difference(rj).inSeconds < 60) return;
      if (_pair.isNotEmpty ? mac != _pair : !open) {
        if (_pair.isEmpty) _ctrl.add('no C3 in pairing mode');
        return;
      }
      _peer = d.address;
      _peerMac = mac;
      _lastRx = DateTime.now();
      _ctrl.add('addr:$mac');
      _ctrl.add('connected');
      return;
    }
    if (_peer != null && d.address == _peer) {
      _lastRx = DateTime.now();
      _ctrl.add(Uint8List.fromList(b));
    }
  }

  void _tick() {
    if (!_run) return;
    if (_s == null) {
      _bind();
      return;
    }
    if (_peer != null) {
      if (DateTime.now().difference(_lastRx).inSeconds > 4) {
        _drop();
        return;
      }
      // ping (DN_WIFI แบบสั้น) ให้ C3 รู้ว่ายังอยู่
      final p = ByteData(8)
        ..setUint32(0, _magic, Endian.little)
        ..setUint8(4, 18);
      _send(p.buffer.asUint8List());
    } else if (DateTime.now().difference(_lastBeacon).inSeconds > 4) {
      _ctrl.add('searching C3 (wifi)');
    }
  }

  void _drop() {
    if (_peer == null) return;
    _peer = null;
    _peerMac = '';
    _ctrl.add('disconnected');
  }

  bool _send(Uint8List p) {
    final s = _s, a = _peer;
    if (s == null || a == null) return false;
    try {
      return s.send(p, a, portC3) > 0;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> write(Uint8List p) async => _send(p);

  @override
  void reject() {
    if (_peerMac.isNotEmpty) _rejected[_peerMac] = DateTime.now();
    _drop();
  }

  @override
  void setPair(String addr) {
    _pair = addr.toUpperCase();
    if (_peer != null && _pair.isNotEmpty && _peerMac != _pair) _drop();
    if (_pair.isEmpty) _drop();
  }

  @override
  Future<void> stop() async {
    _run = false;
    _t?.cancel();
    _drop();
    _s?.close();
    _s = null;
    try {
      await Native.m.invokeMethod('wifiLock', {'on': false});
    } catch (_) {}
  }
}

/// Bluetooth ธรรมดา (SPP) — ESP32-Superlink รุ่น ESP32 (จอแอนดรอยด์จีนที่ไม่มี BLE ให้แอป)
/// แพ็กเก็ตเดียวกับ BLE ส่งเป็นบรรทัด "~" + base64 + "\n" ทั้งสองทาง
/// ต้องจับคู่ "DIDI-SL-xxxx" ในตั้งค่า Bluetooth ของเครื่องก่อน แล้วเลือกตัวนั้นในแอป
class C3SppLink implements C3Link {
  C3SppLink(this.address);
  final String address;
  final _ctrl = StreamController<dynamic>.broadcast();
  StreamSubscription<dynamic>? _sub;
  int _gen = -1;
  bool _run = false, _up = false, _busy = false;
  String _buf = '';
  DateTime _retryAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _t;

  @override
  bool get isWifi => false;
  @override
  Stream<dynamic> get events => _ctrl.stream;

  @override
  Future<void> start(String pairAddr) async {
    _run = true;
    if (address.isEmpty) {
      Timer(const Duration(milliseconds: 50), () => _ctrl.add('spp no device'));
      return;
    }
    _sub = const EventChannel('didissnap/bt/stream').receiveBroadcastStream().listen(_onNative);
    _t = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _tick();
  }

  void _onNative(dynamic ev) {
    if (ev is! Map || ev['g'] != _gen) return;
    if (ev['t'] == 'data') {
      _buf += ev['d'] as String;
      var i = _buf.indexOf('\n');
      while (i >= 0) {
        final line = _buf.substring(0, i).trim();
        _buf = _buf.substring(i + 1);
        if (line.length > 1 && line.codeUnitAt(0) == 0x7E) {
          try {
            _ctrl.add(Uint8List.fromList(base64.decode(line.substring(1))));
          } catch (_) {}
        }
        i = _buf.indexOf('\n');
      }
      if (_buf.length > 2000) _buf = '';
    } else if (ev['t'] == 'closed') {
      _lost(2);
    }
  }

  void _lost(int waitS) {
    _gen = -1;
    _buf = '';
    _retryAt = DateTime.now().add(Duration(seconds: waitS));
    if (_up) {
      _up = false;
      _ctrl.add('disconnected');
    }
  }

  Future<void> _tick() async {
    if (!_run || _up || _busy || DateTime.now().isBefore(_retryAt)) return;
    _busy = true;
    _ctrl.add('spp connecting');
    try {
      final g = await Native.m.invokeMethod<int>('connect', {'address': address});
      if (!_run) {
        await Native.m.invokeMethod('disconnect');
        return;
      }
      _gen = g ?? -1;
      _up = true;
      _ctrl.add('addr:${address.toUpperCase()}');
      _ctrl.add('connected');
    } on PlatformException catch (e) {
      _ctrl.add('spp failed:${e.message ?? ''}');
      _retryAt = DateTime.now().add(const Duration(seconds: 3));
    } catch (_) {
      _retryAt = DateTime.now().add(const Duration(seconds: 3));
    } finally {
      _busy = false;
    }
  }

  @override
  Future<bool> write(Uint8List p) async {
    if (!_up) return false;
    try {
      return await Native.m.invokeMethod<bool>('write', {'data': '~${base64.encode(p)}\n'}) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  void reject() {
    // Superlink ตัวนี้จับคู่กับคันอื่น → ตัดแล้วรอ 10 วิค่อยลองใหม่ (อาจเปิดโหมดจับคู่แล้ว)
    try {
      Native.m.invokeMethod('disconnect');
    } catch (_) {}
    _lost(10);
  }

  @override
  void setPair(String addr) {}

  @override
  Future<void> stop() async {
    _run = false;
    _t?.cancel();
    await _sub?.cancel();
    _sub = null;
    _up = false;
    _gen = -1;
    try {
      await Native.m.invokeMethod('disconnect');
    } catch (_) {}
  }
}


/// Windows: สาย USB ต่อ Superlink (หรือ Bluetooth ที่จับคู่ใน Windows = พอร์ต COM)
/// บรรทัด "~" + base64 แบบเดียวกับ Bluetooth ธรรมดา · บรรทัดอื่น (log ของเฟิร์มแวร์) ทิ้ง
/// port ว่าง = หาเอง: ลองทีละพอร์ต ต่อแล้วไม่มีแพ็กเก็ตใน 4 วิ → ข้ามไปพอร์ตถัดไป
class C3SerialLink implements C3Link {
  C3SerialLink(this.port, {this.baud = 115200});
  final String port;
  final int baud;
  static const _magic = 0x31444944;
  final _ctrl = StreamController<dynamic>.broadcast();
  WinSerial? _sp;
  String _cur = '', _buf = '';
  bool _run = false, _up = false, _gotPkt = false;
  DateTime _openAt = DateTime.now(), _lastPkt = DateTime.now(), _retryAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastPing = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _t, _poll;
  int _scanIx = 0;
  final _bad = <String, DateTime>{};

  /// พอร์ตที่ต่ออยู่ตอนนี้ (โชว์ในหน้าตั้งค่า)
  static String current = '';

  @override
  bool get isWifi => false;
  @override
  Stream<dynamic> get events => _ctrl.stream;

  @override
  Future<void> start(String pairAddr) async {
    _run = true;
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    _poll = Timer.periodic(const Duration(milliseconds: 15), (_) => _read());
    _tick();
  }

  String? _nextPort() {
    if (port.isNotEmpty) return port;
    final now = DateTime.now();
    // หาเอง: ข้ามพอร์ต Bluetooth ของ Windows (เปิดพอร์ตแล้วค้างได้หลายวินาที) — เลือกเองในรายการได้
    final all = WinSerial.list().where((p) => !p.isBluetooth && !(_bad[p.name]?.isAfter(now) ?? false)).toList();
    if (all.isEmpty) return null;
    _scanIx = (_scanIx + 1) % all.length;
    return all[_scanIx].name;
  }

  void _tick() {
    if (!_run) return;
    final now = DateTime.now();
    if (_up) {
      if (_sp?.ok != true) {
        _lost('สายหลุด', 2);
        return;
      }
      if (!_gotPkt && now.difference(_openAt).inMilliseconds > 4000) {
        // ไม่ใช่ Superlink (หรือเฟิร์มแวร์เก่าที่ยังไม่มีโหมดสาย USB)
        if (port.isEmpty) _bad[_cur] = now.add(const Duration(seconds: 20));
        _lost('ไม่มีข้อมูลจาก $_cur', port.isEmpty ? 0 : 3);
        return;
      }
      if (_gotPkt && now.difference(_lastPkt).inSeconds > 6) {
        _lost('$_cur เงียบ', 1);
        return;
      }
      if (now.difference(_lastPing).inMilliseconds >= 1500) {
        _lastPing = now;
        final p = ByteData(8)
          ..setUint32(0, _magic, Endian.little)
          ..setUint8(4, 18); // ping (DN_WIFI แบบสั้น) ให้ Superlink รู้ว่าคอมยังต่ออยู่
        write(p.buffer.asUint8List());
      }
      return;
    }
    if (now.isBefore(_retryAt)) return;
    final p = _nextPort();
    if (p == null) {
      _ctrl.add('usb no port');
      _retryAt = now.add(const Duration(seconds: 2));
      return;
    }
    _ctrl.add('usb opening $p');
    final sp = WinSerial.open(p, baud);
    if (sp == null) {
      if (port.isEmpty) _bad[p] = now.add(const Duration(seconds: 10));
      _ctrl.add('usb busy $p');
      _retryAt = now.add(Duration(seconds: port.isEmpty ? 0 : 2));
      return;
    }
    _sp = sp;
    _cur = p;
    _buf = '';
    _up = true;
    _gotPkt = false;
    _openAt = now;
    _lastPing = DateTime.fromMillisecondsSinceEpoch(0);
    current = p;
    _ctrl.add('connected');
  }

  void _read() {
    final sp = _sp;
    if (!_run || sp == null || !sp.ok) return;
    final d = sp.read();
    if (d.isEmpty) return;
    _buf += latin1.decode(d, allowInvalid: true);
    var i = _buf.indexOf('\n');
    while (i >= 0) {
      final line = _buf.substring(0, i).trim();
      _buf = _buf.substring(i + 1);
      if (line.length > 1 && line.codeUnitAt(0) == 0x7E) {
        try {
          final b = Uint8List.fromList(base64.decode(line.substring(1)));
          _gotPkt = true;
          _lastPkt = DateTime.now();
          _ctrl.add(b);
        } catch (_) {}
      }
      i = _buf.indexOf('\n');
    }
    if (_buf.length > 4000) _buf = '';
  }

  void _lost(String why, int waitS) {
    _sp?.close();
    _sp = null;
    current = '';
    _retryAt = DateTime.now().add(Duration(seconds: waitS));
    if (_up) {
      _up = false;
      _ctrl.add('disconnected');
    }
    _ctrl.add('usb $why');
  }

  @override
  Future<bool> write(Uint8List p) async {
    final sp = _sp;
    if (!_up || sp == null) return false;
    return sp.write(latin1.encode('~${base64.encode(p)}\n'));
  }

  @override
  void reject() => _lost('ถูกปฏิเสธ', 10);

  @override
  void setPair(String addr) {}

  @override
  Future<void> stop() async {
    _run = false;
    _t?.cancel();
    _poll?.cancel();
    _sp?.close();
    _sp = null;
    _up = false;
    current = '';
  }
}

/// สาย USB บนแอนดรอยด์ (จอเป็น USB host): Superlink ESP32-C3 / บอร์ด 30 ขา (CP210x / CH340)
///  ไดรเวอร์อยู่ฝั่ง Kotlin (UsbSerial.kt) · แพ็กเก็ตเป็นบรรทัด "~base64" แบบเดียวกับ Windows
///  ไม่ต้องจับคู่ (Superlink ถือว่าสายเสียบอยู่ = เจ้าของ)
class C3AndroidUsbLink implements C3Link {
  static const _ev = EventChannel('didissnap/usb');
  static const _magic = 0x31444944;
  final _ctrl = StreamController<dynamic>.broadcast();
  StreamSubscription<dynamic>? _sub;
  Timer? _t;
  String _buf = '';
  bool _run = false, _up = false, _gotPkt = false, _mute = false;
  DateTime _openAt = DateTime.now(), _lastPkt = DateTime.now(), _lastPing = DateTime.fromMillisecondsSinceEpoch(0);

  /// อุปกรณ์ที่ต่ออยู่ (โชว์ในหน้าตั้งค่า)
  static String current = '';

  /// คุณภาพสาย (ช่วง ~5 วิ ล่าสุด): แพ็กเก็ตค่ารถที่ได้ / ที่หาย (ดูจากเลขลำดับ) · บรรทัดเสีย · '' = ปกติ
  static String quality = '';

  /// เวลาที่สายหลุด (1 นาทีล่าสุด) + สาเหตุครั้งล่าสุด — ไม่ล้างตอนต่อใหม่ จะได้เห็นว่าหลุดบ่อย
  static final List<DateTime> _drops = [];
  static String _dropWhy = '';
  static void clearDrops() => _drops.clear();
  static String get dropNote {
    final now = DateTime.now();
    _drops.removeWhere((d) => now.difference(d).inSeconds > 60);
    if (_drops.length < 2) return '';
    return 'สาย USB หลุด ${_drops.length} ครั้งใน 1 นาที — ${_dropWhy.contains('หาย') ? 'จอมองไม่เห็นบอร์ดเป็นพัก ๆ: เช็กสาย D+ / D- / GND จุดบัดกรี หรือลองสายสำเร็จรูป / ช่อง USB อื่น' : 'จอเห็นบอร์ดแต่อ่านไม่ได้: สัญญาณในสายไม่ดี หรือมีแอปอื่นใช้บอร์ดนี้อยู่ (ปิดแอป Didis ตัวอื่น)'}';
  }

  int _ok = 0, _lost = 0, _bad = 0, _seq = -1, _errs = 0, _errs0 = 0;
  DateTime _qAt = DateTime.now();

  void _count(Uint8List b) {
    if (b.length < 10 || b[4] != 4) return; // DN_GW: ~30 ครั้ง/วิ · เลขลำดับ 16 บิตที่ไบต์ 8
    final n = b[8] | b[9] << 8;
    final gap = _seq < 0 ? 0 : (n - _seq - 1) & 0xFFFF;
    _seq = n;
    _ok++;
    if (gap < 1000) _lost += gap; // มากกว่านี้ = กล่องเพิ่งเริ่มใหม่
  }

  void _checkQuality(DateTime now) {
    if (now.difference(_qAt).inMilliseconds < 5000) return;
    _qAt = now;
    Native.m.invokeMethod<int>('usbErrs').then((v) => _errs = v ?? 0).catchError((_) => 0);
    final e = _errs >= _errs0 ? _errs - _errs0 : _errs;
    _errs0 = _errs;
    final all = _ok + _lost;
    final was = quality;
    // กล่องส่งค่ารถ ~30 ครั้ง/วิ เสมอ (แม้ยังหารถไม่เจอ)
    quality = _gotPkt && (_ok < 60 || _lost * 5 > all || _bad > 5)
        ? 'ได้ค่า ${(_ok / 5).toStringAsFixed(1)} ครั้ง/วิ (ปกติ ~30) · หาย ${all == 0 ? 0 : (_lost * 100 / all).round()}% · เสีย $_bad'
        : '';
    if (quality.isNotEmpty || was.isNotEmpty) AppLog.i('Superlink USB: ${quality.isEmpty ? 'สายกลับมาปกติ' : quality} (อ่านว่าง $e)');
    _ok = _lost = _bad = 0;
  }

  @override
  bool get isWifi => false;
  @override
  Stream<dynamic> get events => _ctrl.stream;

  @override
  Future<void> start(String pairAddr) async {
    _run = true;
    _sub = _ev.receiveBroadcastStream().listen(_onNative);
    try {
      await Native.m.invokeMethod('usbStart');
    } catch (_) {
      _ctrl.add('usb แอปเวอร์ชันนี้ยังไม่รองรับสาย USB');
    }
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
  }

  void _onNative(dynamic e) {
    if (!_run) return;
    if (e is String) {
      if (e == 'connected') {
        _up = true;
        _seq = -1;
        _ok = _lost = _bad = _errs = _errs0 = 0;
        _qAt = DateTime.now();
        quality = '';
        _mute = false;
        _gotPkt = false;
        _buf = '';
        _openAt = DateTime.now();
        _lastPing = DateTime.fromMillisecondsSinceEpoch(0);
        Native.m.invokeMethod<String>('usbCurrent').then((v) => current = v ?? '').catchError((_) => '');
      } else if (e == 'disconnected') {
        _up = false;
        current = '';
      } else if (e.startsWith('usb สายหลุด')) {
        _dropWhy = e;
        _drops.add(DateTime.now());
      }
      _ctrl.add(e);
      return;
    }
    if (e is! Uint8List) return;
    _buf += latin1.decode(e, allowInvalid: true);
    var i = _buf.indexOf('\n');
    while (i >= 0) {
      final line = _buf.substring(0, i).trim();
      _buf = _buf.substring(i + 1);
      if (line.length > 1 && line.codeUnitAt(0) == 0x7E) {
        try {
          final b = Uint8List.fromList(base64.decode(line.substring(1)));
          _gotPkt = true;
          _lastPkt = DateTime.now();
          _count(b);
          _ctrl.add(b);
        } catch (_) {
          _bad++;
        }
      }
      i = _buf.indexOf('\n');
    }
    if (_buf.length > 4000) _buf = '';
  }

  void _tick() {
    if (!_run || !_up) return;
    final now = DateTime.now();
    _checkQuality(now);
    if (_mute) {
      // บอกสาเหตุค้างไว้ 4 วิ ให้อ่านทัน แล้วขอยืนยันตัวใหม่ (Superlink ตอบเฉพาะหลังได้คำขอยืนยัน — ping อย่างเดียวไม่ตอบ)
      if (now.difference(_openAt).inMilliseconds < 4000) return;
      _mute = false;
      _openAt = now;
      _ctrl.add('connected');
    } else if (!_gotPkt && now.difference(_openAt).inMilliseconds > 4500) {
      _mute = true;
      _openAt = now;
      _ctrl.add('usb ไม่มีข้อมูล $current');
      return;
    }
    if (_gotPkt && now.difference(_lastPkt).inSeconds > 6) {
      _gotPkt = false;
      _openAt = now;
      _ctrl.add('usb $current เงียบ');
    }
    if (now.difference(_lastPing).inMilliseconds >= 1500) {
      _lastPing = now;
      final p = ByteData(8)
        ..setUint32(0, _magic, Endian.little)
        ..setUint8(4, 18); // ping ให้ Superlink รู้ว่าจอยังต่ออยู่ (เริ่ม / ส่งค่าต่อ)
      write(p.buffer.asUint8List());
    }
  }

  @override
  Future<bool> write(Uint8List p) async {
    if (!_up) return false;
    try {
      return await Native.m.invokeMethod<bool>('usbWrite', {'b': Uint8List.fromList(latin1.encode('~${base64.encode(p)}\n'))}) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  void reject() {}

  @override
  void setPair(String addr) {}

  @override
  Future<void> stop() async {
    _run = false;
    _up = false;
    current = '';
    quality = '';
    _t?.cancel();
    await _sub?.cancel();
    try {
      await Native.m.invokeMethod('usbStop');
    } catch (_) {}
  }
}
