import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

import '../platform_info.dart';
import 'app_log.dart';
import 'hub.dart';
import 'services.dart' show kGMetrics, metricOn, gInfoBase, DataLogger;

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
  // ฝั่งรถ: วัดคิวค้างของเน็ตเอง (ปิงหาตัวเองผ่าน broker ทุก 1 วิ) → เน็ตช้า = ลดความถี่ส่ง ไม่ให้ค่าค้างคิวจนพิทดีเลย์สะสม
  Timer? _pingT;
  DateTime? _pingOut;
  double rttMs = 0;
  int _div = 1, _pubN = 0;
  int sent = 0;

  // ---- ฝั่งพิท ----
  bool pit = false; // true = โหมดรับ (หน้า Pit เปิดอยู่)
  TeleFrame? last;

  /// ดีเลย์ รถ → พิท (วินาที, เฉลี่ย) · null = ไม่รู้ (นาฬิกา 2 เครื่องไม่ตรงกัน)
  double? delay;
  final frames = <TeleFrame>[]; // ย้อนหลังไว้วาดกราฟ (~10 นาที)
  final trail = <List<double>>[]; // ตำแหน่ง GPS ที่ได้รับ
  final laps = <Map<String, dynamic>>[];
  IOSink? _log;
  List<String> _logCols = const [];
  String logFile = ''; // ไฟล์ที่กำลังบันทึก ('' = ไม่ได้บันทึก)
  String lastLogFile = ''; // ไฟล์ล่าสุด (ไว้เปิดโฟลเดอร์ / โชว์ชื่อ)
  int logRows = 0;
  String? _logDir;
  final _logBuf = <TeleFrame>[]; // เฟรมแรก ๆ รอรวมชื่อค่าทั้งหมดก่อนเขียนหัวตาราง
  final _newKeyRun = <String, int>{}; // ค่าใหม่ที่โผล่ติดกันกี่เฟรม
  DateTime? _lastFrameAt;

  // NETPIE ส่งหากันได้เฉพาะ topic ที่ขึ้นต้นด้วย @msg/ (และอุปกรณ์ต้องอยู่ Group เดียวกัน)
  String get _base => '${teleNetpie(hub.settings.teleHost) ? '@msg/' : ''}didissnap/${hub.settings.teleCar}';

  void _onSettings() {
    final s = hub.settings;
    final want = pit || (!kDesktop && s.teleOn);
    final sig = '$want|${s.teleHost}|${s.telePort}|${s.teleUser}|${s.telePass}|${s.teleCar}|${s.teleClientId}|$pit';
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
    _pingT?.cancel();
    _pingT = null;
    _pingOut = null;
    _div = 1;
    _holdGps(false);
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
    final netpie = teleNetpie(s.teleHost);
    if (netpie && s.teleClientId.isEmpty) {
      status = 'NETPIE: ยังไม่ได้ใส่ Client ID';
      notifyListeners();
      return;
    }
    // NETPIE: Client ID ต้องเป็นของอุปกรณ์ที่สร้างไว้ · Token = ชื่อผู้ใช้ · Secret = รหัสผ่าน
    final id = netpie ? s.teleClientId : 'didi-${pit ? 'pit' : 'car'}-${s.teleCar}-${DateTime.now().millisecondsSinceEpoch % 100000}';
    final c = MqttServerClient.withPort(s.teleHost, id, s.telePort)
      ..secure = s.telePort == 8883 || s.telePort == 443 || (netpie && s.telePort == 1884)
      // เช็กสายทุก 5 วิ · ไม่ตอบใน 8 วิ = ถือว่าหลุด → ต่อใหม่ทันที (เดิม 20 วิ: เน็ต 4G หลุดเงียบ ๆ กว่าจะรู้ตัว 20–40 วิ)
      ..keepAlivePeriod = 5
      ..disconnectOnNoResponsePeriod = 8
      ..autoReconnect = true
      ..resubscribeOnAutoReconnect = true
      ..connectTimeoutPeriod = 8000
      ..logging(on: false);
    c.setProtocolV311(); // MQTT 3.1.1 — ใช้ได้ทั้ง EMQX และ HiveMQ Cloud
    c.connectionMessage = MqttConnectMessage().withClientIdentifier(id).startClean();
    c.onConnected = () {
      status = 'ต่อแล้ว';
      notifyListeners();
    };
    c.onAutoReconnected = () {
      AppLog.i('Telemetry: ต่อกลับแล้ว');
      status = 'ต่อแล้ว';
      notifyListeners();
    };
    c.onAutoReconnect = () {
      AppLog.i('Telemetry: เน็ตหลุด → กำลังต่อใหม่');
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
      c.subscribe('$_base/ack', MqttQos.atLeastOnce);
      try {
        _logDir = (await DataLogger.dir()).path;
      } catch (e) {
        AppLog.e('Pit log', e);
      }
    } else {
      c.subscribe('$_base/msg', MqttQos.atLeastOnce);
      c.subscribe('$_base/cmd', MqttQos.atLeastOnce);
      _holdGps(true); // เปิด GPS ไว้ตลอดที่ส่งสด (พิทเห็นตำแหน่ง แม้ยังไม่เริ่มจับเวลา)
      c.subscribe('$_base/ping', MqttQos.atMostOnce);
      _pubT = Timer.periodic(Duration(milliseconds: 1000 ~/ _hz), (_) {
        if (++_pubN % _div == 0) _publish();
      });
      _pingT = Timer.periodic(const Duration(seconds: 2), (_) => _ping());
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
        final s = hub.settings;
        hint = RegExp(r'[^\x20-\x7E]').hasMatch(s.teleUser + s.telePass)
            ? 'ชื่อผู้ใช้/รหัสมีตัวอักษรไทย — แป้นพิมพ์เป็นภาษาไทยตอนพิมพ์ เปลี่ยนเป็น EN แล้วพิมพ์ใหม่'
            : 'ตรวจชื่อผู้ใช้/รหัสผ่าน ให้ตรงกับที่ตั้งในเว็บของเซิร์ฟเวอร์ (EMQX → Access Control → Authentication) · กดรูปตาดูรหัสที่พิมพ์ได้';
        return rc == MqttConnectReturnCode.notAuthorized ? 'ต่อไม่ได้: เซิร์ฟเวอร์ไม่อนุญาต (รหัส/สิทธิ์)' : 'ต่อไม่ได้: รหัสผ่านไม่ถูก';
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

  /// EMQX Cloud Serverless จำกัดรถ 1 คันส่งได้ไม่เกิน 10 ข้อความ/วินาที (เกิน = broker ชะลอรับ → ค่าค้างคิว ดีเลย์สะสม)
  ///  ค่าสดส่งไม่เกิน 6 ครั้ง/วิ + ปิง 1 ครั้ง/2 วิ + รอบ/ตอบคำสั่ง (นาน ๆ ครั้ง) = ไม่ชนเพดาน
  int get _hz => hub.settings.teleHz.clamp(1, teleCapped(hub.settings.teleHost) ? 6 : 10);

  /// เซิร์ฟเวอร์ที่จำกัด 10 ข้อความ/วิ/เครื่อง (EMQX Cloud Serverless) · HiveMQ / เซิร์ฟเวอร์เอง = ไม่จำกัด ส่งได้ถึง 10 ครั้ง/วิ
  static bool teleCapped(String host) => host.contains('emqxsl') || host.contains('emqx');
  static bool teleNetpie(String host) => host.contains('netpie');
  static bool teleFlespi(String host) => host.contains('flespi');

  void _ping() {
    final o = _pingOut;
    final now = DateTime.now();
    if (o != null) {
      // ปิงก่อนยังไม่กลับ = คิวค้าง → ถือเวลาที่รอเป็น RTT ไปก่อน
      final w = now.difference(o).inMilliseconds;
      if (w > 2500) _adapt(w.toDouble());
      if (w < 6000) return;
    }
    _pingOut = now;
    _send('$_base/ping', {'t': now.millisecondsSinceEpoch});
  }

  void _pong(int ms) {
    _pingOut = null;
    rttMs = rttMs == 0 ? ms.toDouble() : rttMs * 0.6 + ms * 0.4;
    _adapt(rttMs);
  }

  /// RTT สูง = ส่งห่างขึ้นทีละเท่า (ต่ำสุด 1 ครั้ง/วิ) · RTT ต่ำ = กลับมาถี่ตามที่ตั้ง
  void _adapt(double rtt) {
    final hz = _hz;
    final old = _div;
    if (rtt > 1200) {
      _div = (_div * 2).clamp(1, hz);
    } else if (rtt < 500 && _div > 1) {
      _div = (_div ~/ 2).clamp(1, hz);
    }
    if (_div != old) AppLog.i('Telemetry: RTT ${rtt.round()} ms → ส่ง ${(hz / _div).toStringAsFixed(1)} ครั้ง/วิ');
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
        v[gInfoBase(m, s).$1] = double.parse(x.toStringAsFixed(m.dec + 1));
      }
    }
    final j = <String, dynamic>{'t': DateTime.now().millisecondsSinceEpoch, 'v': v, 'cv': 2}; // cv = รุ่นคำสั่งพิทที่รถรองรับ
    if (lt.lat != null && lt.hasFix) {
      j['g'] = [
        double.parse(lt.lat!.toStringAsFixed(6)),
        double.parse(lt.lon!.toStringAsFixed(6)),
        double.parse((lt.gpsKmh ?? 0).toStringAsFixed(1)),
        (lt.heading ?? 0).round(),
      ];
    }
    final tl = lt.line;
    if (tl != null) {
      j['ln'] = [tl.lat, tl.lon];
      j['tn'] = tl.name.isEmpty ? 'สนามที่ตั้งเอง' : tl.name; // ชื่อสนาม (หน้าพิทโชว์)
      if (tl.splits.isNotEmpty) j['sp'] = [for (final x in tl.splits) [x.lat, x.lon]];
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
        'st': ses.start.millisecondsSinceEpoch, // เวลาเริ่ม session (หน้าพิทคิด Total time)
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
      if (m.topic.endsWith('/cmd')) {
        if (!pit) _onCmd(j);
        continue;
      }
      if (m.topic.endsWith('/ping')) {
        final t = j['t'];
        if (!pit && t is num) _pong(DateTime.now().millisecondsSinceEpoch - t.toInt());
        continue;
      }
      if (m.topic.endsWith('/ack')) {
        if (pit) {
          ack = ('${j['m'] ?? ''}', j['ok'] == true, DateTime.now());
          notifyListeners();
        }
        continue;
      }
      if (!pit) continue;
      if (m.topic.endsWith('/lap')) {
        laps
          ..clear()
          ..addAll([for (final x in (j['laps'] as List? ?? [])) (x as Map).cast<String, dynamic>()]);
        _lapJson = j;
        _saveLaps();
        notifyListeners();
      } else if (m.topic.endsWith('/live')) {
        final f = TeleFrame(DateTime.now(), j);
        final st = j['t'];
        if (st is num) {
          final dl = (f.at.millisecondsSinceEpoch - st) / 1000;
          if (dl > -0.5 && dl < 15) {
            final x = dl < 0 ? 0.0 : dl;
            delay = delay == null ? x : delay! * 0.85 + x * 0.15;
          }
        }
        final ln = f.lap?['ln'];
        if (ln is List && ln.length >= 2) {
          final e = jsonEncode(ln);
          if (e != _lapLine) {
            _lapLine = e;
            _saveLaps();
          }
        }
        last = f;
        frames.add(f);
        if (frames.length > 7000) frames.removeRange(0, frames.length - 6000);
        final g = f.gps;
        if (g != null) {
          trail.add(g);
          if (trail.length > 22000) trail.removeRange(0, trail.length - 20000);
        }
        _writeLog(f);
        notifyListeners();
      }
    }
  }

  /// พิท → คนขับ
  // ---------------- พิท → รถ: สั่งจับเวลา ----------------
  /// คำตอบล่าสุดจากรถ (ข้อความ, สำเร็จ, เวลา)
  (String, bool, DateTime)? ack;

  /// c: start · stop · line · split · clrsplit · relink (รีเซ็ต Superlink)  (line/split ใส่ lat/lon/hdg ได้ = ตั้งตรงจุดที่คลิกบนแผนที่)
  int _cmdN = 0;
  void sendCmd(String c, {double? lat, double? lon, double? hdg}) => _send(
      '$_base/cmd',
      {
        'c': c,
        't': DateTime.now().millisecondsSinceEpoch,
        'id': '${DateTime.now().microsecondsSinceEpoch}-${++_cmdN}',
        if (lat != null && lon != null && hdg != null) ...{'lat': lat, 'lon': lon, 'hdg': hdg},
      },
      q: MqttQos.atLeastOnce);

  bool _gpsHeld = false;
  void _holdGps(bool on) {
    if (on == _gpsHeld) return;
    _gpsHeld = on;
    hub.lap.view(on);
  }

  final _cmdDone = <String>[];

  /// ฝั่งรถ: ทำตามคำสั่งจากพิท แล้วตอบกลับ
  Future<void> _onCmd(Map<String, dynamic> j) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final t = j['t'];
    // ไม่เทียบเวลา (นาฬิกาจอรถมักไม่ตรงกับคอมพิวเตอร์) · กันคำสั่งเดิมซ้ำด้วยรหัสคำสั่ง (QoS1 อาจส่งซ้ำ)
    final id = '${j['id'] ?? t}';
    if (_cmdDone.contains(id)) return;
    _cmdDone.add(id);
    if (_cmdDone.length > 50) _cmdDone.removeAt(0);
    final lt = hub.lap, c = '${j['c']}';
    final la = (j['lat'] as num?)?.toDouble(), lo = (j['lon'] as num?)?.toDouble(), hd = (j['hdg'] as num?)?.toDouble();
    final at = la != null && lo != null && hd != null;
    String? err;
    var ok = '';
    switch (c) {
      case 'start':
        if (lt.active) {
          err = 'จับเวลาอยู่แล้ว';
        } else {
          await lt.startSession();
          ok = 'เริ่มจับเวลาแล้ว';
        }
      case 'stop':
        if (!lt.active) {
          err = 'ยังไม่ได้เริ่มจับเวลา';
        } else {
          await lt.stopSession();
          ok = 'หยุดจับเวลา + บันทึกแล้ว';
        }
      case 'line':
        err = at ? lt.setLineAt(la, lo, hd) : lt.setLineHere();
        ok = 'ตั้งเส้นสตาร์ตแล้ว';
      case 'split':
        err = at ? lt.addSplitAt(la, lo, hd) : lt.addSplitHere();
        ok = 'เพิ่มจุดแบ่ง sector แล้ว';
      case 'clrsplit':
        if (lt.line == null) {
          err = 'ยังไม่มีเส้นสตาร์ต';
        } else {
          lt.clearSplits(lt.line!);
          ok = 'ล้างจุดแบ่งแล้ว';
        }
      case 'relink':
        ok = await hub.resetLink();
      default:
        return;
    }
    AppLog.i('Pit cmd: $c → ${err ?? ok}');
    _send('$_base/ack', {'c': c, 'ok': err == null, 'm': err ?? ok, 't': now}, q: MqttQos.atLeastOnce);
  }

  void sendToDriver(String text) => _send('$_base/msg', {'m': text, 't': DateTime.now().millisecondsSinceEpoch}, q: MqttQos.atLeastOnce);

  void clearPit() {
    frames.clear();
    trail.clear();
    last = null;
    notifyListeners();
  }

  // ---------------- ฝั่งพิท: บันทึก log ----------------
  //  · บันทึกเองตลอดเมื่อเปิดหน้า PIT (ปิด/เปิดได้ที่ปุ่ม REC · จำค่าไว้)
  //  · ขึ้นไฟล์ใหม่เอง: รถเงียบเกิน 30 วิ (เซสชันใหม่) หรือชุดค่าที่ส่งมาเปลี่ยน
  bool get recording => _log != null;
  bool get recOn => hub.settings.pitRec;

  /// ปุ่ม REC: เปิด/ปิดการบันทึก
  Future<void> setRec(bool on) async {
    hub.settings.pitRec = on;
    if (!on) await _closeLog();
    notifyListeners();
  }

  /// ปิดไฟล์เดิม แล้วขึ้นไฟล์ใหม่ (เฟรมถัดไป)
  Future<void> newLog() async {
    await _closeLog();
    notifyListeners();
  }

  void _openLog() {
    final dir = _logDir;
    if (dir == null) return;
    try {
      final n = DateTime.now();
      String two(int x) => x.toString().padLeft(2, '0');
      logFile = '$dir${Platform.pathSeparator}pit_${hub.settings.teleCar}_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}${two(n.second)}.csv';
      lastLogFile = logFile;
      _log = File(logFile).openWrite();
      _logCols = const [];
      logRows = 0;
      _t0 = null;
      _saveLaps();
    } catch (e) {
      _log = null;
      logFile = '';
      AppLog.e('Pit log', e);
    }
  }

  // รถเริ่ม/หยุดจับเวลา (กด START ที่พิทหรือในรถ) → พิทเริ่ม/หยุด REC ตามเอง (ไฟล์ใหม่ต่อเซสชัน)
  bool _sesOn = false, _recBySes = false;
  void _followSession(TeleFrame f) {
    final on = f.lap != null;
    if (on == _sesOn) return;
    _sesOn = on;
    if (on) {
      if (!recOn) {
        hub.settings.pitRec = true;
        _recBySes = true;
      }
      unawaited(_closeLog()); // เริ่มเซสชัน = ไฟล์ใหม่
      AppLog.i('Pit: รถเริ่มจับเวลา → REC');
    } else if (_recBySes) {
      _recBySes = false;
      unawaited(setRec(false));
      AppLog.i('Pit: รถหยุดจับเวลา → หยุด REC');
    }
    notifyListeners();
  }

  void _writeLog(TeleFrame f) {
    _followSession(f);
    final prev = _lastFrameAt;
    _lastFrameAt = f.at;
    if (!recOn || _logDir == null) return;
    if (f.v.isEmpty && f.gps == null) return;
    // เซสชันใหม่: รถเงียบไปนานเกิน 30 วิ → ไฟล์ใหม่
    if (_log != null && prev != null && f.at.difference(prev).inSeconds >= 30) {
      unawaited(_closeLog());
    }
    if (_log == null) {
      _openLog();
      if (_log == null) return;
      notifyListeners();
    }
    if (_logCols.isEmpty) {
      // รอ 10 เฟรมแรก (~2 วิ) ให้ได้ชื่อค่าครบ ก่อนเขียนหัวตาราง
      _logBuf.add(f);
      if (_logBuf.length < 10) return;
      final keys = <String>[];
      for (final b in _logBuf) {
        for (final k in b.v.keys) {
          if (!keys.contains(k)) keys.add(k);
        }
      }
      _logCols = keys;
      _t0 = _logBuf.first.at;
      _log!.writeln(['time_s', 'clock', 'lap', 'lap_ms', 'lat', 'lon', ..._logCols.map((k) => k.replaceAll(',', ' '))].join(','));
      final buf = List<TeleFrame>.of(_logBuf);
      _logBuf.clear();
      for (final b in buf) {
        _row(b);
      }
      return;
    }
    // ชุดค่าเปลี่ยน: มีค่าใหม่ที่ไม่อยู่ในหัวตาราง โผล่ติดกัน 5 เฟรม → ไฟล์ใหม่ (ค่าไม่หาย)
    final fresh = f.v.keys.where((k) => !_logCols.contains(k)).toSet();
    _newKeyRun.removeWhere((k, _) => !fresh.contains(k));
    for (final k in fresh) {
      _newKeyRun[k] = (_newKeyRun[k] ?? 0) + 1;
    }
    if (_newKeyRun.values.any((n) => n >= 5)) {
      _newKeyRun.clear();
      unawaited(_closeLog());
      _openLog();
      if (_log == null) return;
      _logBuf.add(f);
      notifyListeners();
      return;
    }
    _row(f);
  }

  void _row(TeleFrame f) {
    final o = _log;
    if (o == null) return;
    final v = f.v;
    final lap = f.lap, g = f.gps;
    String two(int x) => x.toString().padLeft(2, '0');
    o.writeln([
      (f.at.difference(_t0 ?? f.at).inMilliseconds / 1000).toStringAsFixed(2),
      '${two(f.at.hour)}:${two(f.at.minute)}:${two(f.at.second)}',
      lap?['n'] ?? '',
      lap?['cur'] ?? '',
      g == null ? '' : g[0],
      g == null ? '' : g[1],
      for (final k in _logCols) v[k] ?? '',
    ].join(','));
    logRows++;
  }

  DateTime? _t0;

  /// รายการรอบล่าสุดจากรถ (เวลารอบ / sector แม่น ๆ) — เก็บคู่ไฟล์ log เป็น <ชื่อไฟล์>_laps.json
  Map<String, dynamic>? _lapJson;
  String? _lapLine; // ตำแหน่งเส้นสตาร์ต [lat, lon] จากค่าสด

  void _saveLaps() {
    final f = logFile, j = _lapJson;
    if (f.isEmpty || j == null) return;
    try {
      File(f.replaceAll(RegExp(r'\.csv$'), '_laps.json'))
          .writeAsStringSync(jsonEncode({...j, if (_lapLine != null) 'ln': jsonDecode(_lapLine!)}));
    } catch (e) {
      AppLog.e('Pit laps', e);
    }
  }

  Future<void> _closeLog() async {
    final o = _log;
    final path = logFile;
    final rows = logRows;
    // เฟรมที่ค้างอยู่ (ยังไม่ครบ 10) เขียนทิ้งไว้ด้วย ไม่ให้หาย
    if (o != null && _logCols.isEmpty && _logBuf.isNotEmpty) {
      final keys = <String>[];
      for (final b in _logBuf) {
        for (final k in b.v.keys) {
          if (!keys.contains(k)) keys.add(k);
        }
      }
      _logCols = keys;
      _t0 = _logBuf.first.at;
      o.writeln(['time_s', 'clock', 'lap', 'lap_ms', 'lat', 'lon', ..._logCols.map((k) => k.replaceAll(',', ' '))].join(','));
      for (final b in _logBuf) {
        _row(b);
      }
    }
    final wrote = logRows;
    _logBuf.clear();
    _newKeyRun.clear();
    _log = null;
    logFile = '';
    _logCols = const [];
    if (o != null) {
      try {
        await o.flush();
        await o.close();
      } catch (_) {}
      // ไฟล์ว่าง (ไม่มีข้อมูล) ไม่ต้องเก็บ
      if (wrote == 0 && rows == 0 && path.isNotEmpty) {
        try {
          await File(path).delete();
        } catch (_) {}
        try {
          final lj = File(path.replaceAll(RegExp(r'\.csv$'), '_laps.json'));
          if (lj.existsSync()) await lj.delete();
        } catch (_) {}
        if (lastLogFile == path) lastLogFile = '';
      }
    }
  }

  /// เปิดโฟลเดอร์ log ใน Explorer (เลือกไฟล์ล่าสุดไว้)
  Future<void> openLogFolder() async {
    final f = lastLogFile;
    final dir = _logDir ?? (await DataLogger.dir()).path;
    try {
      if (Platform.isWindows) {
        if (f.isNotEmpty && File(f).existsSync()) {
          await Process.start('explorer.exe', ['/select,', f]);
        } else {
          await Process.start('explorer.exe', [dir]);
        }
      } else if (Platform.isMacOS) {
        await Process.start('open', [dir]);
      } else if (Platform.isLinux) {
        await Process.start('xdg-open', [dir]);
      }
    } catch (e) {
      AppLog.e('Open folder', e);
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
