// c3_winble.dart — Windows: ต่อ Superlink ทาง Bluetooth BLE (ใช้ Bluetooth ในโน้ตบุ๊ก ไม่ต้องเสียบสาย)
// ทำงานเหมือน C3Ble.kt ของแอปแอนดรอยด์:
//  หา Superlink จาก service UUID → จับคู่แล้ว = ต่อตัวเดิม · ยังไม่จับคู่ = ฟัง 3 วิ เลือกตัวที่เปิดโหมดจับคู่ สัญญาณแรงสุด
//  → เปิดแจ้งเตือน DATA (ค่ารถ) · ส่งคำสั่งทาง CMD · หลุดแล้วหาใหม่เองจนกว่าจะ stop()
import 'dart:async';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import 'mono.dart';
import 'c3_link.dart';

class C3WinBleLink implements C3Link {
  static const svc = 'd1d15500-6f0b-4e8b-9c4e-0b5d1d150000';
  static const dataCh = 'd1d15501-6f0b-4e8b-9c4e-0b5d1d150000';
  static const cmdCh = 'd1d15502-6f0b-4e8b-9c4e-0b5d1d150000';

  final _ctrl = StreamController<dynamic>.broadcast();
  bool _run = false, _scanning = false, _busy = false;
  String _pair = '';
  String? _cur; // deviceId ที่ต่ออยู่
  final _seen = <String, (int, int)>{}; // deviceId -> (RSSI, โหมดจับคู่ 1/0/-1)
  final _rejected = <String, DateTime>{};
  StreamSubscription<Uint8List>? _valSub;
  StreamSubscription<bool>? _conSub;
  Timer? _retryT, _pickT, _stopT;

  /// อุปกรณ์ที่ต่ออยู่ตอนนี้ (โชว์ในหน้าตั้งค่า)
  static String current = '';

  @override
  bool get isWifi => false;
  @override
  Stream<dynamic> get events => _ctrl.stream;

  @override
  Future<void> start(String pairAddr) async {
    _pair = pairAddr.toLowerCase();
    _run = true;
    UniversalBle.onScanResult = _onScan;
    _scan();
  }

  int _openFlag(BleDevice d) {
    for (final m in d.manufacturerDataList) {
      final p = m.payload;
      if (m.companyId == 0xFFFF && p.length >= 3 && p[0] == 0x44 && p[1] == 0x4E) return p[2] & 1; // 'D' 'N'
    }
    return -1;
  }

  void _onScan(BleDevice d) {
    if (!_scanning || !_run) return;
    final id = d.deviceId.toLowerCase();
    if (_pair.isNotEmpty) {
      if (id != _pair) return; // จับคู่แล้ว: ต่อเฉพาะตัวเดิม
      _stopScan();
      _connect(d.deviceId);
      return;
    }
    _seen[id] = (d.rssi ?? -999, _openFlag(d));
  }

  String? _pickBest() {
    final now = mono();
    String? best, legacy;
    var bestR = -9999;
    _seen.forEach((a, v) {
      if (_rejected[a]?.isAfter(now.subtract(const Duration(seconds: 60))) ?? false) return;
      if (v.$2 == 1 && v.$1 > bestR) {
        best = a;
        bestR = v.$1;
      }
      if (v.$2 < 0) legacy ??= a;
    });
    return best ?? legacy;
  }

  Future<void> _scan() async {
    if (!_run || _scanning || _cur != null) return;
    try {
      final st = await UniversalBle.getBluetoothAvailabilityState();
      if (st == AvailabilityState.unsupported) {
        _ctrl.add('no BLE');
        _retry(5);
        return;
      }
      if (st != AvailabilityState.poweredOn) {
        _ctrl.add('Bluetooth off');
        _retry(3);
        return;
      }
      _seen.clear();
      await UniversalBle.startScan(scanFilter: ScanFilter(withServices: [svc]));
      _scanning = true;
      _ctrl.add(_pair.isEmpty ? 'searching C3 (pairing)' : 'searching C3');
      if (_pair.isEmpty) {
        _pickT = Timer(const Duration(seconds: 3), () {
          if (!_scanning || _pair.isNotEmpty) return;
          final b = _pickBest();
          if (b != null) {
            _stopScan();
            _connect(b);
          }
        });
      }
      _stopT = Timer(const Duration(seconds: 8), () {
        if (!_scanning) return;
        _stopScan();
        if (_pair.isEmpty) _ctrl.add('no C3 in pairing mode');
        _retry(2);
      });
    } catch (e) {
      _scanning = false;
      _ctrl.add('scan error: $e');
      _retry(3);
    }
  }

  void _stopScan() {
    _pickT?.cancel();
    _stopT?.cancel();
    if (!_scanning) return;
    _scanning = false;
    UniversalBle.stopScan().catchError((_) {});
  }

  void _retry(int s) {
    _retryT?.cancel();
    if (_run) _retryT = Timer(Duration(seconds: s), _scan);
  }

  Future<void> _connect(String id) async {
    if (_busy) return;
    _busy = true;
    _cur = id;
    _ctrl.add('connecting ${id.toUpperCase()}');
    try {
      await UniversalBle.connect(id, timeout: const Duration(seconds: 12));
      if (!_run) {
        await UniversalBle.disconnect(id);
        return;
      }
      _conSub = UniversalBle.connectionStream(id).listen((up) {
        if (!up) _lost();
      });
      await UniversalBle.discoverServices(id);
      try {
        await UniversalBle.requestMtu(id, 185);
      } catch (_) {} // Windows ตกลงขนาดเองอยู่แล้ว
      _valSub = UniversalBle.characteristicValueStream(id, dataCh).listen((v) => _ctrl.add(Uint8List.fromList(v)));
      await UniversalBle.subscribeNotifications(id, svc, dataCh);
      current = id.toUpperCase();
      _ctrl.add('addr:${id.toUpperCase()}');
      _ctrl.add('connected');
    } catch (e) {
      _ctrl.add('connect failed: $e');
      _cleanup();
      try {
        await UniversalBle.disconnect(id);
      } catch (_) {}
      _retry(2);
    } finally {
      _busy = false;
    }
  }

  void _cleanup() {
    _valSub?.cancel();
    _valSub = null;
    _conSub?.cancel();
    _conSub = null;
    _cur = null;
    current = '';
  }

  void _lost() {
    if (_cur == null) return;
    _cleanup();
    _ctrl.add('disconnected');
    _retry(2);
  }

  @override
  Future<bool> write(Uint8List p) async {
    final id = _cur;
    if (id == null) return false;
    try {
      await UniversalBle.write(id, svc, cmdCh, p, timeout: const Duration(seconds: 3));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// ตัวนี้ไม่ใช่ Superlink ของเรา (Superlink ปฏิเสธ) → ตัดแล้วหาตัวอื่น
  @override
  void reject() {
    final id = _cur;
    if (id == null) return;
    _rejected[id.toLowerCase()] = mono();
    UniversalBle.disconnect(id).catchError((_) {});
  }

  /// เปลี่ยนตัวที่จับคู่ ('' = ลืม) แล้วต่อใหม่
  @override
  void setPair(String addr) {
    _pair = addr.toLowerCase();
    final id = _cur;
    if (id != null && (_pair.isEmpty || id.toLowerCase() != _pair)) UniversalBle.disconnect(id).catchError((_) {});
  }

  @override
  Future<void> stop() async {
    _run = false;
    _retryT?.cancel();
    _stopScan();
    UniversalBle.onScanResult = null;
    final id = _cur;
    _cleanup();
    if (id != null) {
      try {
        await UniversalBle.disconnect(id);
      } catch (_) {}
    }
  }
}
