import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

import '../platform_info.dart';
import 'app_log.dart';
import 'hub.dart';
import 'services.dart' show kGMetrics, metricOn, gInfo, DataLogger;

// ======================================================================
//  Telemetry: ส่งค่าสดจากรถไปที่พิทผ่านอินเทอร์เน็ต (MQTT)
//  รถ (แอปแอนดรอยด์) = ส่ง  ·  พิท (โปรแกรม Windows) = รับ
//  หัวข้อ: didissnap/<รหัสรถ>/live (ค่าสด) · /lap (รอบล่าสุด, เก็บค้าง) · /msg (พิท → คนขับ)
// ======================================================================

/// ข้อความจากพิทที่ส่งมาให้คนขับ (จอในรถโชว์ตัวใหญ่)
final ValueNotifier<(String, DateTime)?> pitMessage = ValueNotifier(null);

/// ค่าสดหนึ่งชุดที่พิทได้รับ
class TeleFrame {
  TeleFrame(this.at, this.j);
  final DateTime at;
  final Map<String, dynamic> j;
  Map<String, dynamic> get v => (j['v'] as Map?)?.cast<String, dynamic>() ?? const {};
  Map<String, dynamic>? get lap => (j['lap'] as Map?)?.cast<String, dynamic>();
  List<double>? get gps {
    final g = j['g'];
    if (g is! List || g.length < 2) return null;
    return [for (final x in g) (x as num).toDouble()];
  }
}

class Telemetry extends ChangeNotifier {
  Telemetry(this.hub) {
    hub.settings.addListener(_onSettings);
    _onSettings();
  }
  final DataHub hub;

  MqttServerClient? _c;
  String _sig = '';
  String status = 'ปิดอยู่';
  bool get connected => _c?.connectionStatus?.state == MqttConnectionState.connected;
  Timer? _pubT;
  int sent = 0;

  // ---- ฝั่งพิท ----
  bool pit = false; // true = โหมดรับ (หน้า Pit เปิดอยู่)
  TeleFrame? last;
  final frames = <TeleFrame>[]; // ย้อนหลังไว้วาดกราฟ (~10 นาที)
  final trail = <List<double>>[]; // ตำแหน่ง GPS ที่ได้รับ
  final laps = <Map<String, dynamic>>[];
  IOSink? _log;
  List<String> _logCols = const [];
  String logFile = '';

  String get _base => 'didissnap/${hub.settings.teleCar}';

  void _onSettings() {
    final s = hub.settings;
    final want = pit || (!kDesktop && s.teleOn);
    final sig = '$want|${s.teleHost}|${s.telePort}|${s.teleUser}|${s.telePass}|${s.teleCar}|$pit';
    if (sig == _sig) return;
    _sig = sig;
    unawaited(_restart(want));
  }

  /// หน้า Pit เปิด/ปิด (โปรแกรม Windows)
  void setPit(bool on) {
    pit = on;
    _sig = '';
    _onSettings();
  }

  Future<void> _restart(bool want) async {
    _pubT?.cancel();
    _pubT = null;
    final old = _c;
    _c = null;
    try {
      old?.disconnect();
    } catch (_) {}
    if (!want) {
      await _closeLog();
      status = 'ปิดอยู่';
      notifyListeners();
      return;
    }
    final s = hub.settings;
    if (s.teleHost.isEmpty) {
      status = 'ยังไม่ได้ใส่ที่อยู่ broker';
      notifyListeners();
      return;
    }
    final id = 'didi-${pit ? 'pit' : 'car'}-${s.teleCar}-${DateTime.now().millisecondsSinceEpoch % 100000}';
    final c = MqttServerClient.withPort(s.teleHost, id, s.telePort)
      ..secure = s.telePort == 8883 || s.telePort == 443
      ..keepAlivePeriod = 20
      ..autoReconnect = true
      ..resubscribeOnAutoReconnect = true
      ..connectTimeoutPeriod = 8000
      ..logging(on: false);
    c.connectionMessage = MqttConnectMessage().withClientIdentifier(id).startClean();
    c.onConnected = () {
      status = 'ต่อแล้ว';
      notifyListeners();
    };
    c.onAutoReconnected = () {
      status = 'ต่อแล้ว';
      notifyListeners();
    };
    c.onAutoReconnect = () {
      status = 'กำลังต่อใหม่...';
      notifyListeners();
    };
    c.onDisconnected = () {
      if (_c == c) {
        status = 'หลุด';
        notifyListeners();
      }
    };
    _c = c;
    hint = '';
    status = 'กำลังต่อ...';
    notifyListeners();
    try {
      await c.connect(s.teleUser.isEmpty ? null : s.teleUser, s.telePass.isEmpty ? null : s.telePass);
    } catch (e) {
      if (_c == c) {
        status = _why(c, e);
        notifyListeners();
      }
      AppLog.e('Telemetry', e);
      return;
    }
    if (_c != c || !connected) return;
    c.updates?.listen(_onMsg);
    if (pit) {
      c.subscribe('$_base/live', MqttQos.atMostOnce);
      c.subscribe('$_base/lap', MqttQos.atLeastOnce);
      await _openLog();
    } else {
      c.subscribe('$_base/msg', MqttQos.atLeastOnce);
      _pubT = Timer.periodic(Duration(milliseconds: 1000 ~/ s.teleHz), (_) => _publish());
    }
    status = 'ต่อแล้ว';
    notifyListeners();
  }

  /// เหตุผลที่ต่อไม่ได้ แบบอ่านเข้าใจ (ตามรหัสที่ broker ตอบกลับ)
  /// คำอธิบายเพิ่มของสถานะ (โชว์ในหน้าตั้งค่า · แถบบนโชว์แค่ status สั้น ๆ)
  String hint = '';

  /// เหตุผลที่ต่อไม่ได้ แบบสั้น (ตามรหัสที่ broker ตอบกลับ) · รายละเอียดเก็บใน hint
  String _why(MqttServerClient c, Object e) {
    final rc = c.connectionStatus?.returnCode;
    final t = e.toString();
    switch (rc) {
      case MqttConnectReturnCode.badUsernameOrPassword:
      case MqttConnectReturnCode.notAuthorized:
        hint = 'ตรวจชื่อผู้ใช้/รหัสผ่าน ให้ตรงกับที่ตั้งใน EMQX → Access Control → Authentication';
        return 'ต่อไม่ได้: รหัสผ่านไม่ถูก';
      case MqttConnectReturnCode.brokerUnavailable:
        hint = 'deployment อาจหยุดอยู่ — เปิดในเว็บ EMQX';
        return 'ต่อไม่ได้: broker ไม่พร้อม';
      default:
        break;
    }
    if (t.contains('HandshakeException') || t.contains('CERTIFICATE')) {
      hint = t.split('\n').first;
      return 'ต่อไม่ได้: ใบรับรอง TLS';
    }
    if (t.contains('SocketException') || t.contains('Failed host lookup')) {
      hint = 'เช็กที่อยู่ broker / พอร์ต 8883 / เน็ต';
      return 'ต่อไม่ได้: ไม่มีเน็ต / หาไม่เจอ';
    }
    hint = t.split('\n').first;
    return 'ต่อไม่ได้';
  }

  void _send(String topic, Object j, {MqttQos q = MqttQos.atMostOnce, bool retain = false}) {
    final c = _c;
    if (c == null || !connected) return;
    final b = MqttClientPayloadBuilder()..addUTF8String(jsonEncode(j));
    c.publishMessage(topic, q, b.payload!, retain: retain);
  }

  // ---------------- ฝั่งรถ: ส่งค่าสด ----------------
  int _lastLaps = -1;

  void _publish() {
    final s = hub.settings, d = hub.data, lt = hub.lap;
    final v = <String, num>{};
    if (hub.state == LinkState.connected) {
      for (final m in kGMetrics) {
        if (!metricOn(m, s)) continue;
        final x = m.get(d, s);
        if (x == null || !x.isFinite) continue;
        v[gInfo(m, s).$1] = double.parse(x.toStringAsFixed(m.dec + 1));
      }
    }
    final j = <String, dynamic>{'t': DateTime.now().millisecondsSinceEpoch, 'v': v};
    if (lt.lat != null && lt.hasFix) {
      j['g'] = [
        double.parse(lt.lat!.toStringAsFixed(6)),
        double.parse(lt.lon!.toStringAsFixed(6)),
        double.parse((lt.gpsKmh ?? 0).toStringAsFixed(1)),
        (lt.heading ?? 0).round(),
      ];
    }
    final ses = lt.cur;
    if (ses != null) {
      j['lap'] = {
        'n': lt.lapNo,
        'cur': lt.curMs,
        'last': lt.lastLapMs,
        'best': ses.best?.ms,
        'd': lt.liveDelta == null ? null : double.parse(lt.liveDelta!.toStringAsFixed(2)),
        'ld': lt.lastLapDelta == null ? null : double.parse(lt.lastLapDelta!.toStringAsFixed(2)),
        'sec': lt.curSector,
        'trk': ses.trackName,
        if (ses.line != null) 'ln': [ses.line!.lat, ses.line!.lon],
      };
      // รอบใหม่ครบ → ส่งรายการรอบทั้งหมด (เก็บค้างไว้ พิทเปิดทีหลังก็เห็น)
      if (ses.laps.length != _lastLaps) {
        _lastLaps = ses.laps.length;
        _send('$_base/lap', {
          'trk': ses.trackName,
          'start': ses.start.toIso8601String(),
          'laps': [
            for (final l in ses.laps) {'n': l.n, 'ms': l.ms, 'top': l.top.round(), 'sec': l.sectors(ses.nSplits)},
          ],
        }, q: MqttQos.atLeastOnce, retain: true);
      }
    } else {
      _lastLaps = -1;
    }
    _send('$_base/live', j);
    sent++;
    if (sent % 25 == 0) notifyListeners();
  }

  // ---------------- รับข้อความ ----------------
  void _onMsg(List<MqttReceivedMessage<MqttMessage>> l) {
    for (final m in l) {
      final p = m.payload;
      if (p is! MqttPublishMessage) continue;
      final txt = MqttPublishPayload.bytesToStringAsString(p.payload.message);
      Map<String, dynamic>? j;
      try {
        j = (jsonDecode(txt) as Map).cast<String, dynamic>();
      } catch (_) {
        continue;
      }
      if (m.topic.endsWith('/msg')) {
        pitMessage.value = ('${j['m'] ?? ''}', DateTime.now());
        continue;
      }
      if (!pit) continue;
      if (m.topic.endsWith('/lap')) {
        laps
          ..clear()
          ..addAll([for (final x in (j['laps'] as List? ?? [])) (x as Map).cast<String, dynamic>()]);
        notifyListeners();
      } else if (m.topic.endsWith('/live')) {
        final f = TeleFrame(DateTime.now(), j);
        last = f;
        frames.add(f);
        if (frames.length > 6000) frames.removeRange(0, frames.length - 6000);
        final g = f.gps;
        if (g != null) {
          trail.add(g);
          if (trail.length > 20000) trail.removeRange(0, trail.length - 20000);
        }
        _writeLog(f);
        notifyListeners();
      }
    }
  }

  /// พิท → คนขับ
  void sendToDriver(String text) => _send('$_base/msg', {'m': text, 't': DateTime.now().millisecondsSinceEpoch}, q: MqttQos.atLeastOnce);

  void clearPit() {
    frames.clear();
    trail.clear();
    last = null;
    notifyListeners();
  }

  // ---------------- ฝั่งพิท: บันทึก log ----------------
  Future<void> _openLog() async {
    await _closeLog();
    try {
      final d = await DataLogger.dir();
      final n = DateTime.now();
      String two(int x) => x.toString().padLeft(2, '0');
      logFile = '${d.path}/pit_${hub.settings.teleCar}_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}${two(n.second)}.csv';
      _log = File(logFile).openWrite();
      _logCols = const [];
    } catch (e) {
      AppLog.e('Pit log', e);
    }
  }

  void _writeLog(TeleFrame f) {
    final o = _log;
    if (o == null) return;
    final v = f.v;
    if (_logCols.isEmpty) {
      if (v.isEmpty) return;
      _logCols = v.keys.toList();
      o.writeln(['time_s', 'clock', 'lap', 'lap_ms', 'lat', 'lon', ..._logCols.map((k) => k.replaceAll(',', ' '))].join(','));
      _t0 = f.at;
    }
    final lap = f.lap, g = f.gps;
    String two(int x) => x.toString().padLeft(2, '0');
    o.writeln([
      (f.at.difference(_t0!).inMilliseconds / 1000).toStringAsFixed(2),
      '${two(f.at.hour)}:${two(f.at.minute)}:${two(f.at.second)}',
      lap?['n'] ?? '',
      lap?['cur'] ?? '',
      g == null ? '' : g[0],
      g == null ? '' : g[1],
      for (final k in _logCols) v[k] ?? '',
    ].join(','));
  }

  DateTime? _t0;

  Future<void> _closeLog() async {
    final o = _log;
    _log = null;
    if (o != null) {
      try {
        await o.flush();
        await o.close();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    hub.settings.removeListener(_onSettings);
    _pubT?.cancel();
    try {
      _c?.disconnect();
    } catch (_) {}
    _closeLog();
    super.dispose();
  }
}
