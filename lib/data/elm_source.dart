import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'app_log.dart';
import 'car_data.dart';
import 'custom_pid.dart';
import 'honda_db.dart';
import 'hub.dart';
import 'native.dart';
import 'pids.dart';
import '../settings.dart' show AppSettings;
import '../i18n.dart' show tr;
import 'winserial.dart';

// ======================================================================
//  Transport: ท่อส่งข้อความไป/กลับ ELM327 (Bluetooth หรือ WiFi)
// ======================================================================

abstract class ElmTransport {
  Stream<String> get incoming;
  Future<void> open();
  Future<void> write(String s);
  Future<void> close();
}

class BtDevice {
  const BtDevice(this.name, this.address);
  final String name;
  final String address;
}

/// Bluetooth Classic (SPP) ผ่านโค้ด Kotlin
class BtTransport implements ElmTransport {
  BtTransport(this.address);
  final String address;

  final _ctrl = StreamController<String>.broadcast();
  StreamSubscription<dynamic>? _sub;
  int _gen = -1;

  static Future<bool> ensurePermission() async =>
      (await Native.m.invokeMethod<bool>('ensurePermission')) ?? false;

  /// รายการอุปกรณ์ที่จับคู่ (pair) ไว้แล้วในมือถือ
  static Future<List<BtDevice>> bonded() async {
    if (!await ensurePermission()) {
      throw Exception('ไม่ได้รับสิทธิ์ Bluetooth (อนุญาต "อุปกรณ์ใกล้เคียง" ให้แอป)');
    }
    final raw =
        await Native.m.invokeMethod<List<dynamic>>('bonded') ?? const [];
    return raw
        .whereType<Map>()
        .map((m) => BtDevice('${m['name']}', '${m['address']}'))
        .toList();
  }

  /// ค้นหาอุปกรณ์ใกล้ ๆ (รวมตัวที่ยังไม่จับคู่) ~12 วิ
  static Future<List<BtDevice>> scan() async {
    if (!await ensurePermission()) return const [];
    final raw = await Native.m.invokeMethod<List<dynamic>>('scanBt') ?? const [];
    return raw.whereType<Map>().map((m) => BtDevice('${m['name']}', '${m['address']}')).toList();
  }

  /// จับคู่จากในแอป (ใส่ PIN ให้เอง) → 'ok' / 'failed' / 'timeout' / ...
  static Future<String> bond(String address, {String pin = '1234'}) async =>
      (await Native.m.invokeMethod<String>('bondBt', {'address': address, 'pin': pin})) ?? 'error';

  @override
  Stream<String> get incoming => _ctrl.stream;

  @override
  Future<void> open() async {
    if (address.isEmpty) {
      throw Exception('ยังไม่ได้เลือกอุปกรณ์ Bluetooth (MENU → การเชื่อมต่อ)');
    }
    if (!await ensurePermission()) {
      throw Exception('ไม่ได้รับสิทธิ์ Bluetooth');
    }
    _sub = Native.btStream.receiveBroadcastStream().listen((ev) {
      if (ev is! Map) return;
      if (ev['g'] != _gen) return;
      if (ev['t'] == 'data') {
        _ctrl.add(ev['d'] as String);
      } else if (ev['t'] == 'closed') {
        _ctrl.addError(Exception('Bluetooth หลุดการเชื่อมต่อ'));
      }
    });
    try {
      final g = await Native.m.invokeMethod<int>('connect', {'address': address});
      _gen = g ?? -1;
    } on PlatformException catch (e) {
      throw Exception('ต่อ Bluetooth ไม่ได้: ${e.message}');
    }
  }

  @override
  Future<void> write(String s) async {
    try {
      await Native.m.invokeMethod('write', {'data': s});
    } on PlatformException catch (e) {
      throw Exception('ส่งข้อมูล Bluetooth ไม่ได้: ${e.message}');
    }
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    _sub = null;
    try {
      await Native.m.invokeMethod('disconnect');
    } catch (_) {}
  }
}

/// Windows: ELM327 แบบสาย USB / Bluetooth ที่จับคู่ใน Windows (พอร์ต COM)
class SerialTransport implements ElmTransport {
  SerialTransport(this.port, this.baud);
  final String port;
  final int baud;
  WinSerial? _sp;
  Timer? _t;
  final _ctrl = StreamController<String>.broadcast();

  @override
  Stream<String> get incoming => _ctrl.stream;

  @override
  Future<void> open() async {
    if (port.isEmpty) throw Exception('ยังไม่ได้เลือกพอร์ต COM (MENU → การเชื่อมต่อ)');
    final sp = WinSerial.open(port, baud);
    if (sp == null) throw Exception('เปิด $port ไม่ได้ (ไม่มีพอร์ตนี้ หรือโปรแกรมอื่นใช้อยู่)');
    _sp = sp;
    _t = Timer.periodic(const Duration(milliseconds: 10), (_) {
      final s = _sp;
      if (s == null) return;
      if (!s.ok) {
        _ctrl.addError(Exception('$port หลุดการเชื่อมต่อ'));
        _t?.cancel();
        return;
      }
      final d = s.read();
      if (d.isNotEmpty) _ctrl.add(latin1.decode(d, allowInvalid: true));
    });
  }

  @override
  Future<void> write(String s) async {
    final sp = _sp;
    if (sp == null || !sp.write(latin1.encode(s))) throw Exception('ส่งข้อมูลไป $port ไม่ได้');
  }

  @override
  Future<void> close() async {
    _t?.cancel();
    _sp?.close();
    _sp = null;
  }
}

/// ELM327 แบบ WiFi (TCP)
class TcpTransport implements ElmTransport {
  TcpTransport(this.host, this.port);
  final String host;
  final int port;
  Socket? _s;
  final _ctrl = StreamController<String>.broadcast();

  @override
  Stream<String> get incoming => _ctrl.stream;

  @override
  Future<void> open() async {
    await Native.bindWifi();
    final s = await Socket.connect(host, port,
        timeout: const Duration(seconds: 5));
    s.setOption(SocketOption.tcpNoDelay, true);
    _s = s;
    s.listen(
      (d) => _ctrl.add(latin1.decode(d, allowInvalid: true)),
      onError: (Object e) => _ctrl.addError(e),
      onDone: () => _ctrl.addError(Exception('WiFi หลุดการเชื่อมต่อ')),
    );
  }

  @override
  Future<void> write(String s) async {
    final sock = _s;
    if (sock == null) throw Exception('ยังไม่ได้เชื่อมต่อ');
    sock.add(latin1.encode(s));
    await sock.flush();
  }

  @override
  Future<void> close() async {
    final s = _s;
    _s = null;
    s?.destroy();
  }
}

/// ไดรเวอร์ J2534 ที่ลงไว้ใน Windows
class J2534Device {
  const J2534Device(this.name, this.vendor, this.dll);
  final String name, vendor, dll;
}

/// Windows: สาย J2534 (Tactrix OpenPort 2.0 ฯลฯ)
///  ไดรเวอร์ J2534 เป็น DLL 32 บิต โปรแกรมเราเป็น 64 บิต → เปิด j2534bridge.exe (32 บิต) ที่พูดแบบ ELM327 แล้วคุยผ่าน stdin/stdout
class J2534Transport implements ElmTransport {
  J2534Transport(this.dll, {this.verbose = false, this.kgap = 0});
  final String dll;

  /// โหมดเซอร์วิส: log ทุกคำขอ · ล็อกช่วงเว้น K-Line (ms, 0 = ปรับเอง)
  final bool verbose;
  final int kgap;
  Process? _p;
  bool _closing = false;
  String _err = '';
  final _ctrl = StreamController<String>.broadcast();

  static String get exe => '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}j2534bridge.exe';

  static Exception _noExe() => Exception('ไม่พบ j2534bridge.exe ในโฟลเดอร์โปรแกรม — ติดตั้งโปรแกรมเวอร์ชันใหม่');

  /// รายชื่อไดรเวอร์ J2534 ในเครื่อง (อ่านจาก registry โดยตัวกลาง 32 บิต)
  static Future<List<J2534Device>> devices() async {
    if (!File(exe).existsSync()) throw _noExe();
    final r = await Process.run(exe, const ['--list']);
    final out = <J2534Device>[];
    for (final l in '${r.stdout}'.split('\n')) {
      final f = l.split('\t');
      if (f.length >= 3 && f[2].trim().isNotEmpty) out.add(J2534Device(f[0].trim(), f[1].trim(), f[2].trim()));
    }
    return out;
  }

  @override
  Stream<String> get incoming => _ctrl.stream;

  @override
  Future<void> open() async {
    if (!File(exe).existsSync()) throw _noExe();
    // ตัวกลางรอบก่อนที่ค้าง (โปรแกรมปิดไม่สนิท) ยังจับสายอยู่ → สายเปิดไม่ได้ "Tactrix not found" · ปิดทิ้งก่อน
    try {
      await Process.run('taskkill', const ['/F', '/IM', 'j2534bridge.exe']);
    } catch (_) {}
    final p = await Process.start(exe, [
      if (dll.isNotEmpty) ...['--dll', dll],
      if (verbose) '--verbose',
      if (kgap > 0) ...['--kgap', '$kgap'],
    ]);
    _p = p;
    p.stdout.listen((d) => _ctrl.add(latin1.decode(d, allowInvalid: true)));
    final errDone = p.stderr.transform(latin1.decoder).transform(const LineSplitter()).listen((l) {
      AppLog.i('J2534: $l');
      if (l.startsWith('ERR')) _err = l.substring(4).trim();
    }).asFuture<void>();
    unawaited(p.exitCode.then((c) async {
      if (_closing) return;
      try {
        await errDone.timeout(const Duration(seconds: 1));
      } catch (_) {}
      if (_closing) return;
      final why = switch (c) {
        2 => 'ไม่พบไดรเวอร์ J2534 / โหลดไดรเวอร์ไม่ได้ — ลงไดรเวอร์ Tactrix OpenPort ก่อน',
        3 => 'เปิดสาย J2534 ไม่ได้ — ถอดสาย USB แล้วเสียบใหม่ / ปิดโปรแกรมอื่นที่ใช้สายอยู่ (EcuFlash, RomRaider ฯลฯ)',
        _ => 'สาย J2534 หลุดการเชื่อมต่อ',
      };
      _ctrl.addError(Exception(_err.isEmpty ? why : '$why ($_err)'));
    }));
  }

  @override
  Future<void> write(String s) async {
    final p = _p;
    if (p == null) throw Exception('ยังไม่ได้เชื่อมต่อ');
    try {
      p.stdin.add(latin1.encode(s));
      await p.stdin.flush();
    } catch (_) {
      throw Exception('สาย J2534 หลุดการเชื่อมต่อ');
    }
  }

  @override
  Future<void> close() async {
    _closing = true;
    final p = _p;
    _p = null;
    if (p == null) return;
    try {
      await p.stdin.close();   // ตัวกลางเจอ EOF → ปิดสายแล้วออกเอง (ปล่อยสายให้โปรแกรมอื่น)
      await p.exitCode.timeout(const Duration(seconds: 6));   // กำลังหาโปรโตคอล (K-Line init นานหลายวิ) → รอให้ปิดสายเองก่อน ค่อยบังคับปิด
    } catch (_) {
      p.kill();
    }
  }
}

// ======================================================================
//  ElmSession: ส่งคำสั่งทีละคำสั่ง แล้วรอจนเจอ prompt '>'
// ======================================================================

class ElmSession {
  ElmSession(this.t);
  final ElmTransport t;

  final StringBuffer _buf = StringBuffer();
  Completer<String>? _pending;
  StreamSubscription<String>? _sub;
  bool dead = false;
  Object? deadReason;

  Future<void> open() async {
    _sub = t.incoming.listen(_onData, onError: _fail);
    await t.open();
  }

  void _onData(String s) {
    _buf.write(s);
    final str = _buf.toString();
    final i = str.indexOf('>');
    if (i < 0) return;
    _buf.clear();
    _buf.write(str.substring(i + 1));
    final p = _pending;
    _pending = null;
    if (p != null && !p.isCompleted) p.complete(str.substring(0, i));
  }

  void _fail(Object e) {
    dead = true;
    deadReason = e;
    final p = _pending;
    _pending = null;
    if (p != null && !p.isCompleted) p.completeError(e);
  }

  Future<String> cmd(String c,
      {Duration timeout = const Duration(seconds: 3)}) async {
    if (dead) throw deadReason ?? StateError('closed');
    _buf.clear();
    final comp = Completer<String>();
    _pending = comp;
    await t.write('$c\r');
    try {
      final raw = await comp.future.timeout(timeout);
      return _clean(raw, c);
    } on TimeoutException {
      if (identical(_pending, comp)) _pending = null;
      rethrow;
    }
  }

  static String _clean(String raw, String c) {
    final echo = c.replaceAll(' ', '').toUpperCase();
    final s = raw
        .replaceAll('\r', '\n')
        .toUpperCase()
        .replaceAll('SEARCHING...', '');
    return s
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && l.replaceAll(' ', '') != echo)
        .join('\n');
  }

  Future<void> close() async {
    dead = true;
    await _sub?.cancel();
    try {
      await t.close();
    } catch (_) {}
  }
}

// ======================================================================
//  ElmSource: เริ่มต้น ELM327 แล้ววนอ่านค่า PID
// ======================================================================

class ElmSource implements CarSource {
  ElmSource(this.label, this.makeTransport, {this.honda = false});
  final String label;

  /// สาย J2534: ถามกล่องอื่น / ID 29 บิตได้ → อ่านก้อนข้อมูล Honda + สแกน + Custom PID 18DAxxF1
  final bool honda;
  String get _nm => honda ? 'J2534' : 'ELM327';

  /// เวลารอคำตอบต่อคำสั่ง: สาย J2534 + K-Line อาจต้อง init ใหม่แบบ 5 baud (~3 วิ) ก่อนถาม
  ///  ถ้ารอสั้นกว่านั้น คำตอบที่มาช้าจะไปตกที่คำสั่งถัดไป → ค่าสลับช่อง / ขึ้น ...
  Duration get _cmdT => honda ? const Duration(seconds: 8) : const Duration(seconds: 2);
  final ElmTransport Function() makeTransport;

  DataHub? _hub;
  bool _running = false;
  ElmSession? _ses;
  bool _isCan = true;
  bool _oneResp = true;

  /// คำสั่งขอหลายค่าในครั้งเดียว (เฉพาะรถ CAN) เช่น "010C0D11040B341"  null = อ่านทีละค่า
  String? _multi;

  /// จำนวนไบต์ข้อมูลของแต่ละ PID (ใช้แยกคำตอบแบบหลายค่า)
  static const Map<int, int> _pidLen = {
    0x04: 1, 0x05: 1, 0x06: 1, 0x0B: 1, 0x0C: 2, 0x0D: 1, 0x0F: 1,
    0x10: 2, 0x11: 1, 0x24: 4, 0x2F: 1, 0x34: 4,
  };

  /// แยกคำตอบหลายค่า เช่น "0:410C1AF80D32\n1:11FF04CC0B9634..." -> {0x0C:[..], 0x0D:[..], ...}
  static Map<int, List<int>> parseMulti(String r) {
    final sb = StringBuffer();
    for (var line in r.split('\n')) {
      line = line.replaceAll(' ', '').trim();
      final c = line.indexOf(':');
      if (c >= 0 && c <= 2) line = line.substring(c + 1);          // "0:" "1:" ของเฟรมต่อเนื่อง
      if (line.length == 3 && int.tryParse(line, radix: 16) != null) continue;   // บรรทัดบอกความยาว
      sb.write(line);
    }
    final h = sb.toString();
    final out = <int, List<int>>{};
    var i = h.indexOf('41');
    if (i < 0) return out;
    int? hx(int at) => at + 2 <= h.length ? int.tryParse(h.substring(at, at + 2), radix: 16) : null;
    while (i + 2 <= h.length) {
      if (hx(i) == 0x41) {                                   // หัว 41 ของแต่ละคำตอบ (ECU ตอบแยกเป็นชุด ๆ)
        i += 2;
        continue;
      }
      final pid = hx(i);
      final n = pid == null ? null : _pidLen[pid];
      if (pid == null || n == null || i + 2 + n * 2 > h.length) break;
      final b = <int>[];
      for (var k = 0; k < n; k++) {
        b.add(hx(i + 2 + k * 2)!);
      }
      out[pid] = b;
      i += 2 + n * 2;
    }
    return out;
  }
  Future<void> _lock = Future<void>.value();

  /// ให้คำสั่งวิ่งทีละคำสั่ง (การอ่านค่ากับการอ่าน DTC จะไม่ชนกัน)
  Future<T> _x<T>(Future<T> Function() f) {
    final prev = _lock;
    final done = Completer<void>();
    _lock = done.future;
    return prev.then((_) => f()).whenComplete(() => done.complete());
  }

  void _set(LinkState s, String m) => _hub?.setLink(this, s, m);

  @override
  void start(DataHub hub) {
    _hub = hub;
    _running = true;
    unawaited(_loop());
  }

  @override
  Future<void> stop() async {
    _running = false;
    _dropSender();
    await _ses?.close();
  }

  Future<void> _loop() async {
    while (_running) {
      try {
        await _session();
      } catch (e) {
        if (_running) {
          _set(LinkState.error,
              e is TimeoutException ? '$_nm ไม่ตอบสนอง (timeout)' : errText(e));
        }
      }
      _dropSender();
      final s = _ses;
      _ses = null;
      await s?.close();
      if (!_running) break;
      await Future<void>.delayed(const Duration(seconds: 3));
    }
  }

  Future<void> _session() async {
    final hub = _hub!;
    _set(LinkState.connecting, honda ? 'กำลังเปิดสาย $label...' : 'กำลังเชื่อมต่อ ELM327 ($label)...');
    final ses = ElmSession(makeTransport());
    _ses = ses;
    await ses.open();
    if (!_running) return;

    _set(LinkState.connecting, 'เริ่มต้น $_nm...');
    try {
      await _x(() => ses.cmd('ATZ', timeout: const Duration(seconds: 5)));
    } on TimeoutException {
      // บางตัวไม่ส่ง prompt หลัง reset ไม่เป็นไร
    }
    await Future<void>.delayed(const Duration(milliseconds: 800));
    for (final c in const ['ATE0', 'ATL0', 'ATS0', 'ATH0', 'ATAT1', 'ATSP0']) {
      await _x(() => ses.cmd(c));
    }

    _set(LinkState.connecting, 'กำลังค้นหาโปรโตคอลของรถ...');
    final r = await _x(
        () => ses.cmd('0100', timeout: const Duration(seconds: 20)));
    if (!r.replaceAll(' ', '').contains('4100')) {
      if (r.contains('UNABLE') || r.contains('NO DATA') || r.contains('ERROR')) {
        throw Exception('${tr('ต่อ ECU ไม่ได้ — เปิดสวิตช์กุญแจ (ON) หรือยัง?')} [$r]');
      }
      throw Exception('ECU ตอบไม่ถูกต้อง: $r');
    }
    // ---- PID ที่รถรองรับ (0100, 0120, 0140 ...) ----
    final sup = hub.data.supportedPids..clear();
    var base = 0;
    var bm = r;
    while (true) {
      final b = parsePid(bm, pidHex(base));
      if (b == null || b.length < 4) break;
      for (var i = 0; i < 32; i++) {
        if ((b[i ~/ 8] >> (7 - i % 8)) & 1 == 1) sup.add(base + i + 1);
      }
      if (!sup.contains(base + 0x20) || base >= 0xC0) break;
      base += 0x20;
      try {
        bm = await _x(() => ses.cmd('01${pidHex(base)}'));
      } on TimeoutException {
        break;
      }
    }

    final dpn = (await _x(() => ses.cmd('ATDPN'))).split('\n').last.trim();
    _isCan = dpn.isNotEmpty && '6789ABC'.contains(dpn[dpn.length - 1]);
    if (!_isCan) {
      // ตัว ELM เลียนแบบบางรุ่นตอบ ATDPN แปลก ๆ -> ดูชื่อโปรโตคอลแทน
      try {
        final dp = await _x(() => ses.cmd('ATDP'));
        if (dp.contains('15765') || dp.contains('CAN')) _isCan = true;
      } catch (_) {}
    }
    final t = await _x(() => ses.cmd('010C1'));
    _oneResp = t.replaceAll(' ', '').contains('410C');

    // ---- ทดสอบขอหลายค่าในคำสั่งเดียว (CAN เท่านั้น สูงสุด 6 PID) ----
    _multi = null;
    {                                                        // ลองทุกคัน: ถ้ารถ/ตัว ELM รับได้ก็ใช้ (K-line จะไม่รับเอง)
      final want = <int>[0x0C, 0x0D, 0x11, 0x04, 0x0B];
      if (sup.contains(0x34)) {
        want.add(0x34);
      } else if (sup.contains(0x24)) {
        want.add(0x24);
      }
      final pids = want.where((p) => p == 0x0C || p == 0x0D || sup.isEmpty || sup.contains(p)).toList();
      final base = '01${pids.map(pidHex).join()}';
      for (final c in ['${base}1', base]) {
        try {
          final rr = await _x(() => ses.cmd(c, timeout: const Duration(seconds: 2)));
          final m = parseMulti(rr);
          if (m.containsKey(0x0C) && m.length >= 3) {
            _multi = c;
            if (!honda) _isCan = true;   // สาย J2534 รู้โปรโตคอลจริงจาก ATDPN อยู่แล้ว (K-Line บางกล่องก็รับหลาย PID)
            break;
          }
        } on TimeoutException {
          // ลองแบบถัดไป
        }
      }
    }
    if (_multi == null) {
      // อ่านทีละค่า: ให้ ELM จับจังหวะ ECU แบบเร่ง (ตอบเร็วขึ้น)
      try {
        await _x(() => ses.cmd('ATAT2'));
      } catch (_) {}
    }

    _set(LinkState.connected,
        '${honda ? label : 'ELM327 $label'} · ${_isCan ? (_multi != null ? 'CAN (หลายค่า/คำสั่ง)' : 'CAN') : 'K-Line/อื่น ๆ'}');

    if (honda && _isCan) HondaLive.sender = _blkSend;

    // ---- วนอ่านค่า: รอบ+ความเร็วทุกรอบ, ค่าอื่นสลับกันทีละตัว ----
    final d = hub.data;
    // 67/68 = น้ำ / อากาศเข้า แบบมาตรฐานใหม่ (Honda CAN 29 บิต เช่น Civic 1.5T, City 1.0T ไม่มี 05/0F)
    const slowAll = ['05', '0F', '67', '68', 'RV', '04', '11', '0B', '10', '2F', '34', '06', '5C', '0E'];   // 5C = น้ำมันเครื่อง, 0E = องศาจุดระเบิด   // 34 = AFR (lambda), 06 = fuel trim (ส่งให้จอ CYD)
    // ค่าที่มากับคำสั่งหลายค่าแล้ว ไม่ต้องอ่านแยก
    final inMulti = _multi == null
        ? const <String>{}
        : {'11', '04', '0B', '34', '24'}.where((p) => _multi!.contains(p)).toSet();
    // ค่าเทอร์โบ / ไดเร็กอินเจ็กชันมาตรฐาน (บูส PID 70, เวสต์เกต 72, รางหัวฉีด 23 ฯลฯ): ถามเองแบบค่าปกติ (เดิมต้องตั้ง Custom PID ซึ่งช้า)
    //  รถบอกรายการ PID ได้ → ถามเฉพาะที่รองรับ · ไม่รู้ → ลองก่อน ไม่ตอบก็พักเอง (canTry)
    final sp0 = hub.data.supportedPids;
    bool tOk(String p) => _isCan && (sp0.isEmpty || sp0.contains(int.parse(p, radix: 16)));
    final tOthers = ['72', '23'].where(tOk).toList();
    final tFast = tOk('70') ? [for (final x in (tOthers.isEmpty ? [''] : tOthers)) ...['70', if (x.isNotEmpty) x]] : tOthers;
    final tSlow = ['59', '6F', '52', '61', '62'].where(tOk).toList();
    _tNative = {...tFast, ...tSlow};
    final slow = [...slowAll.where((p) => !inMulti.contains(p)), ...tSlow];
    var cyc = 0;
    final miss = <String, int>{};
    // ค่าที่อ่านพลาดติดกัน 4 ครั้ง: เดิมทิ้งถาวร (ต้องเข้าหน้ารวม OBD2 ถึงจะกลับมา)
    //  ตอนนี้พักไว้แล้วลองใหม่เป็นระยะ: รถบอกว่ารองรับ = ทุก 10 วิ · ไม่ได้บอก = ทุก 60 วิ
    final retryAt = <String, DateTime>{};
    bool canTry(String p) => (miss[p] ?? 0) < 4 || !DateTime.now().isBefore(retryAt[p] ?? DateTime(0));
    void afterTry(String p, bool ok) {
      if (ok) {
        miss[p] = 0;
        retryAt.remove(p);
        return;
      }
      final n = miss[p] = (miss[p] ?? 0) + 1;
      if (n >= 4) {
        final pid = p.length == 2 ? int.tryParse(p, radix: 16) : null;
        final sup = hub.data.supportedPids;
        final known = pid != null && sup.contains(pid);
        retryAt[p] = DateTime.now().add(Duration(seconds: known ? 10 : 60));
      }
    }
    var si = 0;
    var timeouts = 0;
    var ai = 0;
    var ct = 0;
    var cpi = 0, cpc = 0;
    while (_running && !ses.dead) {
      final mode = hub.pollMode;
      final List<String> order;
      final all = hub.data.supportedPids
          .where((p) => !isBitmapPid(p) && p != 0x0C && p != 0x0D)
          .toList()
        ..sort();
      if (mode == PollMode.perf) {
        // จับเวลา: อ่านความเร็วถี่ที่สุด
        order = ['0D', '0D', '0C'];
      } else if (mode == PollMode.allPids && all.isNotEmpty) {
        ai = ai % all.length;
        order = ['0C', '0D', pidHex(all[ai]), pidHex(all[(ai + 1) % all.length])];
        ai += 2;
      } else {
        cyc++;
        // ค่าที่หน้าจอใช้และเปลี่ยนตามเท้า (TPS/Load/MAP/AirFlow/AFR) = กลุ่มเร็ว
        final fast = hub.focusPids
            .where((p) => const {'11', '04', '0B', '10', '34'}.contains(p) &&
                !inMulti.contains(p) && canTry(p))
            .toList();
        if (_multi != null) {
          order = <String>['MULTI'];                         // รอบ+ความเร็ว+TPS+Load+MAP+AFR ในคำสั่งเดียว
          if (fast.isNotEmpty && cyc.isEven) order.add(fast[(cyc ~/ 2) % fast.length]);
        } else if (cyc.isEven || fast.isEmpty) {
          order = <String>['0C', '0D'];                      // K-line: รอบทุกครั้ง สลับกับ ความเร็ว / ค่ากลุ่มเร็ว
        } else {
          order = <String>['0C', fast[(cyc ~/ 2) % fast.length]];
        }
        // ค่าเทอร์โบ: รอบเว้นรอบ (บูสบ่อยสุด)
        if (tFast.isNotEmpty && cyc.isOdd) {
          final p = tFast[(cyc ~/ 2) % tFast.length];
          if (canTry(p)) order.add(p);
        }
        // อุณหภูมิเกียร์ CVT (ทดลอง): ต้องเปลี่ยน header ไปกล่องเกียร์ จึงขอแค่ราว 1-2 วินาทีครั้ง (CAN เท่านั้น)
        final cs = hub.settings;
        if (cs.cvtTempOn && _isCan && cs.cvtReq.length >= 4 && cs.cvtHdr.length == 3 && ++ct >= 24) {
          ct = 0;
          order.add('CT');
        }
        // Custom PID: วนทีละช่องทุก ~8 รอบ (ช่องที่ใช้ header อื่น = CAN เท่านั้น)
        if (++cpc >= 8) {
          cpc = 0;
          for (var k = 0; k < AppSettings.nCustom; k++) {
            final idx = (cpi + k) % AppSettings.nCustom;
            final c = cs.customPid(idx);
            final h = CustomPid.cleanHex(c.hdr);
            if (!c.valid || (h.isNotEmpty && h != '7DF' && !_isCan)) continue;
            if ((h.isEmpty || h == '7DF') && _tNative.any((p) => CustomPid.cleanHex(c.cmd) == '01$p')) continue; // ได้จากค่าปกติแล้ว
            order.add('Q$idx');
            cpi = idx + 1;
            break;
          }
        }
        // ก้อนข้อมูล Honda ที่เลือกในหน้าสแกน (สาย J2534 · รถ CAN): ทีละก้อน เว้นตามที่ตั้ง
        if (honda && _isCan && HondaLive.neededDids(cs).isNotEmpty &&
            DateTime.now().difference(_hAt).inMilliseconds >= cs.hondaGap) {
          order.add('H');
        }
        // ค่าที่เปลี่ยนช้า (น้ำ/แบต/IAT ...) แทรกทุก 4 รอบ ให้รอบเครื่องได้คิวมากที่สุด
        for (var k = 0; k < slow.length && cyc % 4 == 0; k++) {
          final p = slow[si];
          si = (si + 1) % slow.length;
          if (fast.contains(p)) continue;                    // อยู่กลุ่มเร็วแล้ว
          if (canTry(p)) {
            order.add(p);
            break;
          }
        }
      }
      for (final p in order) {
        if (!_running || ses.dead) break;
        try {
          final ok = await _poll(ses, p, d);
          if (ok) d.upd++;
          afterTry(p, ok);
          timeouts = 0;
        } on TimeoutException {
          if (++timeouts >= 4) {
            throw Exception('$_nm ไม่ตอบสนอง — กำลังเชื่อมต่อใหม่');
          }
        }
      }
    }
    if (_running && ses.dead) {
      throw ses.deadReason ?? Exception('หลุดการเชื่อมต่อ');
    }
  }

  Future<bool> _poll(ElmSession ses, String p, CarData d) async {
    if (p == 'MULTI') {
      final r = await _x(() => ses.cmd(_multi!, timeout: _cmdT));
      final m = parseMulti(r);
      if (!m.containsKey(0x0C)) return false;
      m.forEach((pid, b) => _apply(pidHex(pid), b, d));
      return true;
    }
    if (p == 'CT') return _pollCvt(ses, d);
    if (p == 'H') return _pollBlk(ses);
    if (p.length >= 2 && p[0] == 'Q') return _pollCustom(ses, d, int.parse(p.substring(1)));
    if (p == 'RV') {
      final r = await _x(() => ses.cmd('ATRV'));
      final m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(r);
      if (m == null) return false;
      d.volt = double.parse(m.group(1)!);
      return true;
    }
    final r = await _x(() => ses.cmd('01$p${_oneResp ? '1' : ''}', timeout: _cmdT));
    final b = parsePid(r, p);
    if (b == null || b.isEmpty) return false;
    return _apply(p, b, d);
  }

  // ---------------- สาย J2534: ถามกล่องอื่น / ก้อนข้อมูล Honda (อ่านอย่างเดียว: 22 + DID) ----------------
  DateTime _hAt = DateTime(2000);
  int _hi = 0;

  void _dropSender() {
    if (HondaLive.sender == _blkSend) HondaLive.sender = null;
  }

  /// header แบบ encodeHdr → คำสั่ง AT (F0xx = 18DAxxF1 · อื่น ๆ = ID 11 บิต)
  static List<String> _hdrCmds(int hdr) => (hdr & 0xF000) == 0xF000
      ? ['ATCP18', 'ATSHDA${(hdr & 0xFF).toRadixString(16).padLeft(2, '0').toUpperCase()}F1']
      : ['ATSH${(hdr == 0 ? 0x7DF : hdr).toRadixString(16).padLeft(3, '0').toUpperCase()}'];

  /// เปลี่ยนกล่อง → ถาม → กลับมาคุยกับกล่องเครื่อง (ATSH7DF) ทั้งชุดใน lock เดียว ไม่ให้ลูปอ่านค่าแทรกกลาง
  Future<String?> _hdrCmd(ElmSession ses, List<String> pre, String req) => _x(() async {
        try {
          for (final c in pre) {
            await ses.cmd(c);
          }
          final r = await ses.cmd(req, timeout: const Duration(seconds: 3));
          return (r.contains('NO DATA') || r.contains('?') || r.contains('ERROR') || r.contains('UNABLE')) ? null : r;
        } on TimeoutException {
          return null;
        } finally {
          if (pre.isNotEmpty) {
            try {
              await ses.cmd('ATSH7DF');
            } catch (_) {}
          }
        }
      });

  static String _firstHex(String r) => r
      .split('\n')
      .map((l) => l.replaceAll(' ', '').trim())
      .firstWhere((l) => l.length >= 2 && RegExp(r'^[0-9A-F]+$').hasMatch(l), orElse: () => '');

  /// ถามกล่องที่เลือกเอง (เหมือน C3Source.raw) · คืน hex ของคำตอบ หรือ null
  Future<String?> raw(int hdr, String hex) async {
    final ses = _ses;
    if (!honda || ses == null || ses.dead || _hub?.state != LinkState.connected) return null;
    final r = await _hdrCmd(ses, _hdrCmds(hdr), CustomPid.cleanHex(hex));
    if (r == null) return null;
    final l = _firstHex(r);
    return l.isEmpty ? null : l;
  }

  /// อ่านก้อน 22 <DID> → คำตอบเต็ม (62 DID ... หรือ 7F 22 NRC) หรือ null = ไม่ตอบ
  Future<Uint8List?> _blk(ElmSession ses, int hdr, int did) async {
    final r = await _hdrCmd(ses, _hdrCmds(hdr), '22${hex4(did)}');
    if (r == null) return null;
    final h = _firstHex(r);
    final b = <int>[];
    for (var i = 0; i + 1 < h.length; i += 2) {
      b.add(int.parse(h.substring(i, i + 2), radix: 16));
    }
    return b.isEmpty ? null : Uint8List.fromList(b);
  }

  /// แพ็กเก็ตแบบ DN_BLK ของ Superlink → ส่งให้ HondaLive.onBlk (ใช้หน้าสแกน/ค่าที่เลือกชุดเดิม)
  static Uint8List _blkPkt(int kind, int did, Uint8List? r) {
    final n = r == null ? 0 : math.min(r.length, 127);
    final b = ByteData(10 + n);
    b.setUint32(0, 0x31444944, Endian.little);
    b.setUint8(4, 22);
    b.setUint8(5, kind);
    b.setInt8(6, r == null ? -1 : n);
    b.setUint16(8, did, Endian.little);
    final u = b.buffer.asUint8List();
    if (r != null) u.setRange(10, 10 + n, r);
    return u;
  }

  /// รับคำสั่ง DN_BLKSET จากหน้าสแกน: แบบสแกน = ถามครบชุดแล้วแจ้งจบ · แบบถามวน = ลูปอ่านค่าอ่านรายการเอง
  Future<bool> _blkSend(Uint8List p) async {
    if (p.length < 10 || p[4] != 21) return false;
    if (p[7] != 1) return true;
    final b = ByteData.sublistView(p);
    final hdr = b.getUint16(8, Endian.little);
    final dids = [for (var i = 0; i < p[5] && 11 + i * 2 < p.length; i++) b.getUint16(10 + i * 2, Endian.little)];
    unawaited(() async {
      for (final did in dids) {
        final ses = _ses;
        Uint8List? r;
        if (ses != null && !ses.dead) r = await _blk(ses, hdr, did);
        HondaLive.onBlk(_blkPkt(1, did, r));
      }
      HondaLive.onBlk(_blkPkt(2, 0, null));
    }());
    return true;
  }

  /// ความยาวข้อมูลของแต่ละก้อน (เรียนจากคำตอบทีละก้อน) · ถามหลายก้อนในคำสั่งเดียวได้เมื่อรู้ความยาวครบ
  final Map<int, int> _blkLen = {};
  bool _blkMultiOff = false;

  Future<bool> _pollBlk(ElmSession ses) async {
    final dids = HondaLive.neededDids(_hub!.settings);
    _hAt = DateTime.now();
    if (dids.isEmpty) return true;
    _hi %= dids.length;
    // แบบ HDS: ถามทีละ 5 ก้อน (22 D1 D2 ... D5) → เร็วกว่าถามทีละก้อน 2-3 เท่า · ใช้เฉพาะก้อนที่รู้ความยาวแล้ว
    if (!_blkMultiOff) {
      final grp = <int>[];
      for (var k = 0; k < dids.length && grp.length < 5; k++) {
        final d = dids[(_hi + k) % dids.length];
        if (_blkLen[d] == null) break;
        grp.add(d);
      }
      if (grp.length >= 2) {
        if (await _blkMulti(ses, HondaLive.hdr16, grp)) {
          _hi = (_hi + grp.length) % dids.length;
          return true;
        }
        _blkMultiOff = true; // กล่องไม่รับ → ถามทีละก้อนตามเดิม
        AppLog.i('J2534: กล่องไม่รับการถามหลายก้อนพร้อมกัน → ถามทีละก้อน');
      }
    }
    final did = dids[_hi++];
    final r = await _blk(ses, HondaLive.hdr16, did);
    if (r == null || r[0] != 0x62) return false;
    if (r.length > 3) _blkLen[did] = r.length - 3;
    HondaLive.onBlk(_blkPkt(0, did, r));
    return true;
  }

  /// 22 D1 D2 ... → แยกคำตอบ 62 D1 <ข้อมูล> D2 <ข้อมูล> ... ส่งให้ HondaLive ทีละก้อน · false = ใช้ไม่ได้
  Future<bool> _blkMulti(ElmSession ses, int hdr, List<int> grp) async {
    final r = await _hdrCmd(ses, _hdrCmds(hdr), '22${grp.map(hex4).join()}');
    if (r == null) return false;
    final h = _firstHex(r);
    final b = <int>[for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];
    if (b.length < 3 || b[0] != 0x62) return false;
    var p = 1;
    final parts = <(int, List<int>)>[];
    for (final d in grp) {
      final n = _blkLen[d]!;
      if (p + 2 + n > b.length || b[p] != d >> 8 || b[p + 1] != (d & 0xFF)) return false;
      parts.add((d, b.sublist(p, p + 2 + n)));
      p += 2 + n;
    }
    for (final (d, x) in parts) {
      HondaLive.onBlk(_blkPkt(0, d, Uint8List.fromList([0x62, ...x])));
    }
    return true;
  }

  /// อ่านอุณหภูมิน้ำมันเกียร์ CVT: ATSH<กล่องเกียร์> -> คำสั่ง Mode 22/21 -> ATSH7DF (กลับมาคุยกับเครื่องยนต์)
  Future<bool> _pollCvt(ElmSession ses, CarData d) async {
    final s = _hub!.settings;
    final req = s.cvtReq;
    String r = '';
    if (honda) {
      final e = encodeHdr(s.cvtHdr);
      r = e == null ? 'NO DATA' : await _hdrCmd(ses, e == 0 ? const [] : _hdrCmds(e), req) ?? 'NO DATA';
    } else {
      try {
        await _x(() => ses.cmd('ATSH${s.cvtHdr}'));
        r = await _x(() => ses.cmd(req, timeout: const Duration(seconds: 2)));
      } on TimeoutException {
        r = 'TIMEOUT';
      } finally {
        try {
          await _x(() => ses.cmd('ATSH7DF'));
        } catch (_) {}
      }
    }
    d.cvtRaw = r.replaceAll('\r', ' ').replaceAll('\n', ' ').trim();
    final b = parseUds(r, req);
    if (b == null || b.length <= s.cvtByte) return false;
    final i = s.cvtByte;
    final a = b[i], bb = i + 1 < b.length ? b[i + 1] : 0;
    final v = cvtFormula(s.cvtFml, a, bb);
    if (v < -40 || v > 200) return false;
    d.cvtTemp = v;
    d.cvtAt = DateTime.now();
    return true;
  }

  /// Custom PID: (ATSH header) -> คำสั่ง -> (ATSH7DF) แล้วคิดสูตร
  Future<bool> _pollCustom(ElmSession ses, CarData d, int k) async {
    final c = _hub!.settings.customPid(k);
    final cmd = CustomPid.cleanHex(c.cmd);
    final h = CustomPid.cleanHex(c.hdr);
    final sw = h.length == 3 && h != '7DF';
    String r = '';
    if (honda) {
      final e = encodeHdr(h);
      r = e == null ? 'NO DATA' : await _hdrCmd(ses, e == 0 ? const [] : _hdrCmds(e), cmd) ?? 'NO DATA';
    } else {
      try {
        if (sw) await _x(() => ses.cmd('ATSH$h'));
        r = await _x(() => ses.cmd(cmd, timeout: const Duration(seconds: 2)));
      } on TimeoutException {
        r = 'TIMEOUT';
      } finally {
        if (sw) {
          try {
            await _x(() => ses.cmd('ATSH7DF'));
          } catch (_) {}
        }
      }
    }
    d.custRaw[k] = r.replaceAll('\r', ' ').replaceAll('\n', ' ').trim();
    final b = parseUds(r, cmd);
    if (b == null) return false;
    final v = evalFormula(c.formula, b);
    if (v == null) return false;
    d.cust[k] = v;
    d.custAt[k] = DateTime.now();
    return true;
  }

  /// สูตรที่เลือกได้ (A = ไบต์ที่เลือก, B = ไบต์ถัดไป)
  static double cvtFormula(int f, int a, int b) => switch (f) {
        1 => a.toDouble(),
        2 => (a * 256 + b) / 10 - 40,
        3 => ((a * 256 + b) - 2731) / 10,
        4 => a - 50.0,
        5 => (a * 9 / 5 - 58 - 32) * 5 / 9,
        _ => a - 40.0,
      };

  /// คำตอบ Mode 22/21: SID+0x40 ตามด้วย echo ของคำสั่ง แล้วจึงเป็นข้อมูล (รองรับหลายเฟรม "0: 1: ...")
  static List<int>? parseUds(String r, String req) {
    if (req.length < 2) return null;
    final sid = int.tryParse(req.substring(0, 2), radix: 16);
    if (sid == null) return null;
    final key = (sid + 0x40).toRadixString(16).toUpperCase().padLeft(2, '0') + req.substring(2);
    final lines = r.split(RegExp(r'[\r\n]')).map((l) => l.replaceAll(' ', '').trim()).where((l) => l.isNotEmpty);
    final framed = RegExp(r'^[0-9A-F]:');
    final fl = lines.where((l) => framed.hasMatch(l)).toList();
    final all = fl.isNotEmpty ? fl.map((l) => l.substring(2)).join() : lines.join();
    final i = all.indexOf(key);
    if (i < 0) return null;
    final hex = all.substring(i + key.length);
    final out = <int>[];
    for (var j = 0; j + 1 < hex.length; j += 2) {
      final v = int.tryParse(hex.substring(j, j + 2), radix: 16);
      if (v == null) break;
      out.add(v);
    }
    return out.isEmpty ? null : out;
  }

  /// PID เทอร์โบที่ถามเองในลูปหลัก (ช่อง Custom ที่ตั้ง PID เดียวกันไว้ จะได้ค่าจากตรงนี้แทน ไม่ต้องถามซ้ำ)
  Set<String> _tNative = const {};

  /// ช่อง Custom ที่ตั้งเป็น PID เดียวกัน (header มาตรฐาน) → ใส่ค่าจากคำตอบนี้เลย
  void _mirrorCustom(String p, List<int> b, CarData d) {
    final s = _hub?.settings;
    if (s == null) return;
    for (var k = 0; k < AppSettings.nCustom; k++) {
      final c = s.customPid(k);
      final h = CustomPid.cleanHex(c.hdr);
      if (!c.valid || (h.isNotEmpty && h != '7DF') || CustomPid.cleanHex(c.cmd) != '01$p') continue;
      final v = evalFormula(c.formula, b);
      if (v == null) continue;
      d.cust[k] = v;
      d.custAt[k] = DateTime.now();
    }
  }

  bool _apply(String p, List<int> b, CarData d) {
    if (const {'70', '72', '23', '59', '6F', '52', '61', '62'}.contains(p)) {
      final ok = d.applyTurbo(p, b);
      if (ok) _mirrorCustom(p, b, d);
      d.pidBytes[int.parse(p, radix: 16)] = b;
      return ok;
    }
    d.pidBytes[int.parse(p, radix: 16)] = b;
    final a = b[0];
    if ((p == '34' || p == '24') && b.length >= 2) {
      final lam = (a * 256 + b[1]) * 2 / 65536;
      if (lam > 0.5 && lam < 8) d.lambda = lam;              // ตัดค่าเพี้ยน/ตอนตัดน้ำมัน
      return true;
    }
    final bb = b.length > 1 ? b[1] : 0;
    switch (p) {
      case '0C':
        if (b.length < 2) return false;
        d.rpm = (a * 256 + bb) / 4.0;
      case '0D':
        d.speedRaw = a.toDouble();
        d.speed = a * _hub!.settings.speedCal;   // ชดเชยให้ตรงความเร็วจริง
      case '05':
        d.ect = a - 40.0;
      case '67':   // A = บิตเซ็นเซอร์ · B = น้ำตัวที่ 1 · C = ตัวที่ 2
        if (b.length >= 2 && (a & 1) == 1) {
          d.ect = b[1] - 40.0;
        } else if (b.length >= 3 && (a & 2) == 2) {
          d.ect = b[2] - 40.0;
        } else {
          return false;
        }
      case '68':   // A = บิตเซ็นเซอร์ · B = อากาศเข้าตัวที่ 1 · C = ตัวที่ 2 (เทอร์โบ: หลังอินเตอร์)
        if (b.length >= 3 && (a & 2) == 2) {
          d.iat = b[2] - 40.0;
        } else if (b.length >= 2 && (a & 1) == 1) {
          d.iat = b[1] - 40.0;
        } else {
          return false;
        }
      case '0F':
        d.iat = a - 40.0;
      case '04':
        d.load = a * 100 / 255;
      case '11':
        d.tps = a * 100 / 255;
      case '0B':
        d.map = a.toDouble();
      case '10':
        if (b.length < 2) return false;
        d.maf = (a * 256 + bb) / 100.0;
        d.mafSample(_hub!.settings.afrStoich10 / 10.0, 745);
      case '2F':
        d.fuel = a * 100 / 255;
      case '5C':
        d.oil = a - 40.0;
      case '0E':
        d.timing = a / 2 - 64;
      default:
        break;
    }
    return true;
  }

  /// ดึงไบต์ข้อมูลจากคำตอบ เช่น "410C1AF8" → [0x1A, 0xF8]
  static List<int>? parsePid(String r, String pid) {
    final key = '41$pid';
    for (final line in r.split('\n')) {
      final l = line.replaceAll(' ', '').trim();
      final i = l.indexOf(key);
      if (i < 0) continue;
      final hex = l.substring(i + key.length);
      final out = <int>[];
      for (var j = 0; j + 1 < hex.length; j += 2) {
        final v = int.tryParse(hex.substring(j, j + 2), radix: 16);
        if (v == null) break;
        out.add(v);
      }
      if (out.isNotEmpty) return out;
    }
    return null;
  }

  /// แปลงคำตอบ Mode 03 เป็นรายการรหัส DTC
  static List<String> parseDtc(String r, bool isCan, [String sid = '43']) {
    final lines = r
        .split('\n')
        .map((l) => l.replaceAll(' ', '').trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final framed = RegExp(r'^[0-9A-F]:');
    final chunks = <String>[];
    final multi = lines.where((l) => framed.hasMatch(l)).toList();
    if (multi.isNotEmpty) {
      var s = multi.map((l) => l.substring(2)).join();
      final i = s.indexOf(sid);
      if (i >= 0) {
        s = s.substring(i + 2);
        if (isCan && s.length >= 2) s = s.substring(2);
        chunks.add(s);
      }
    } else {
      for (final l in lines) {
        if (!l.startsWith(sid)) continue;
        var s = l.substring(2);
        if (isCan && s.length >= 2) s = s.substring(2);
        chunks.add(s);
      }
    }
    final codes = <String>[];
    for (final s in chunks) {
      for (var j = 0; j + 3 < s.length; j += 4) {
        final c = s.substring(j, j + 4);
        if (c == '0000') continue;
        final n = int.tryParse(c[0], radix: 16);
        if (n == null) continue;
        final code = '${'PCBU'[n >> 2]}${n & 3}${c.substring(1)}';
        if (!codes.contains(code)) codes.add(code);
      }
    }
    return codes;
  }

  @override
  Future<List<String>> readDtc() async {
    final ses = _ses;
    if (ses == null || ses.dead || _hub?.state != LinkState.connected) {
      throw Exception('ยังไม่ได้เชื่อมต่อกับรถ');
    }
    final r =
        await _x(() => ses.cmd('03', timeout: const Duration(seconds: 10)));
    if (r.contains('NO DATA')) return [];
    return parseDtc(r, _isCan);
  }

  @override
  Future<List<String>> readPending() async {
    final ses = _ses;
    if (ses == null || ses.dead || _hub?.state != LinkState.connected) return const [];
    final r = await _x(() => ses.cmd('07', timeout: const Duration(seconds: 10)));
    if (r.contains('NO DATA') || r.contains('?')) return const [];
    return parseDtc(r, _isCan, '47');
  }

  @override
  Future<String?> obdRaw(String hex) async {
    final ses = _ses;
    if (ses == null || ses.dead || _hub?.state != LinkState.connected) return null;
    final r = await _x(() => ses.cmd(hex, timeout: const Duration(seconds: 3)));
    if (r.contains('NO DATA') || r.contains('?')) return null;
    return r;
  }

  @override
  Future<bool> clearDtc() async {
    final ses = _ses;
    if (ses == null || ses.dead || _hub?.state != LinkState.connected) {
      throw Exception('ยังไม่ได้เชื่อมต่อกับรถ');
    }
    final r =
        await _x(() => ses.cmd('04', timeout: const Duration(seconds: 10)));
    return r.replaceAll(' ', '').contains('44');
  }
}
