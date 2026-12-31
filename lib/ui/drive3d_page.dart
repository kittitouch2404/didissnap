// drive3d_page.dart — หน้ารถ 3D (Didi Monitor ที่ผู้ใช้นำเข้า) รับค่าจาก Superlink ของแอปเรา ไม่ต่อ BLE เอง
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../data/app_log.dart';
import '../data/car_lamps.dart';
import '../data/drive_pack.dart';
import '../data/hub.dart';
import '../data/native.dart';
import '../i18n.dart';
import '../settings.dart';
import 'launcher_home.dart' show AppCatalog;
import 'live.dart';
import 'pixel_page.dart' show PixelLink;
import 'ui_theme.dart';

/// ค่ารถ → ชื่อค่า / หน่วยของ Didi Monitor (ค่าที่รถไม่ส่ง = ไม่ใส่ หน้าจะขึ้นขีด)
Map<String, num> driveValues(DataHub hub, Frame f) {
  final d = hub.data, m = <String, num>{};
  void n(String k, double? v, [int dec = 2]) {
    if (v != null && v.isFinite) m[k] = double.parse(v.toStringAsFixed(dec));
  }

  double? trim(int pid) {
    final b = d.pidBytes[pid];
    return b == null || b.isEmpty ? null : (b[0] - 128) * 100 / 128;
  }

  n('rpm', f.rpm, 0);
  n('speed', f.speed, 1);
  n('water', f.ect, 1);
  n('volts', f.volt);
  n('maf', f.maf == null ? null : f.maf! * 3.6); // g/s → kg/h
  n('load', f.load, 1);
  n('throttle', f.tps, 1);
  n('map', f.map, 1);
  n('boost', f.boost);
  n('iat', f.iat, 1);
  n('fuelRate', f.fuelLph);
  n('stft', trim(0x06));
  n('ltft', trim(0x07));
  n('lambda', d.lambda, 3);
  n('afr', f.afr);
  n('ignition', f.timing, 1);
  n('fuelLevel', f.fuel, 0);
  n('oilTemp', f.oil, 1);
  n('trip', f.trip, 1);
  n('gear', double.tryParse(f.gear), 0);
  final baro = d.pidBytes[0x33];
  if (baro != null && baro.isNotEmpty) n('baro', baro[0] * 10.0, 0); // kPa → mbar
  // เวลารอบสนาม (เฉพาะตอนจับเวลาอยู่) · หน่วยวินาที
  final lt = hub.lap, ses = lt.cur;
  if (ses != null) {
    double? sec(int? ms) => ms == null ? null : ms / 1000;
    n('lap', lt.lapNo.toDouble(), 0);
    n('lapTime', sec(lt.curMs));
    n('lapLast', sec(lt.lastLapMs));
    n('lapBest', sec(ses.best?.ms));
    n('delta', lt.liveDelta);
  }
  void l(String k, bool? v) {
    if (v != null) m[k] = v ? 1 : 0;
  }

  final p = hub.lamps;
  if (p.enabled) {
    final a = p.on(Lamp.left), b = p.on(Lamp.right), hi = p.on(Lamp.high), lo = p.on(Lamp.low);
    final both = a == true && b == true;
    l('hazard', a == null && b == null ? null : both);
    l('left', a == null ? null : a && !both);
    l('right', b == null ? null : b && !both);
    l('headlight', lo == null && hi == null ? null : lo == true || hi == true);
    l('highBeam', hi);
    l('parkBrake', p.on(Lamp.hand));
    l('door', p.on(Lamp.door));
  }
  return m;
}

/// นำเข้า / ลบ (หน้าตั้งค่า) · คืนข้อความผลลัพธ์ · null = ยกเลิก
Future<String?> pickDrivePack(AppSettings s, {VoidCallback? onBusy}) async {
  final src = await Native.pickFile();
  if (src == null) return (await Native.pickInfo()).contains('· ok') ? 'อ่านไฟล์ที่เลือกไม่ได้ ลองย้ายไฟล์มาไว้ในโฟลเดอร์ดาวน์โหลดของเครื่องก่อน' : null;
  onBusy?.call();
  try {
    final docs = await getApplicationDocumentsDirectory();
    final dst = '${docs.path}/drive3d_${DateTime.now().millisecondsSinceEpoch}.html';
    await importDrivePack(src, dst);
    final old = s.drivePack;
    s.drivePack = dst;
    if (old.isNotEmpty) {
      try {
        File(old).deleteSync();
      } catch (_) {}
    }
    AppLog.i('หน้ารถ 3D: นำเข้าแล้ว ${File(dst).lengthSync() ~/ 1024} KB');
    return 'นำเข้าแล้ว เลือกได้ที่ ตั้งค่า Launcher → ธีมหน้าปัด → รถ 3D';
  } on DrivePackError catch (e) {
    return e.msg;
  } catch (e) {
    AppLog.i('หน้ารถ 3D: นำเข้าไม่ได้ $e');
    return 'นำเข้าไม่ได้ (พื้นที่เต็มหรือเปล่า)';
  } finally {
    try {
      File(src).deleteSync();
    } catch (_) {}
  }
}

void removeDrivePack(AppSettings s) {
  final p = s.drivePack;
  s.drivePack = '';
  if (PixelLink.supported) PixelLink.ch.invokeMethod<void>('drop', {'mode': 'drive'}).catchError((_) {});
  try {
    if (p.isNotEmpty) File(p).deleteSync();
  } catch (_) {}
}

/// ตั้งค่าในโหมดเซอร์วิส: นำเข้าจากแอป Didi Monitor (.apk) + ใช้เป็นหน้าหลักแบบไหน
class DriveSetup extends StatefulWidget {
  const DriveSetup({super.key, required this.s});
  final AppSettings s;
  @override
  State<DriveSetup> createState() => _DriveSetupState();
}

class _DriveSetupState extends State<DriveSetup> {
  bool _busy = false;
  AppSettings get s => widget.s;

  Future<void> _pick() async {
    // ตัวเลือกไฟล์อาจทำให้หน้านี้ถูกสร้างใหม่ → จำ messenger ไว้ก่อน
    final msg = ScaffoldMessenger.maybeOf(context);
    final r = await pickDrivePack(s, onBusy: () {
      if (mounted) setState(() => _busy = true);
    });
    if (mounted) setState(() => _busy = false);
    if (r != null && msg != null && msg.mounted) msg.showSnackBar(SnackBar(content: Text(r)));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 32, right: 16, bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.directions_car_filled_outlined, color: Ui.accent),
            title: Text(s.drivePack.isEmpty ? 'นำเข้าหน้ารถ 3D (ไฟล์ Didi Monitor .apk / .zip)' : 'หน้ารถ 3D ใส่แล้ว · แตะเพื่อเปลี่ยนไฟล์'),
            subtitle: const Text('เก็บในเครื่องนี้เท่านั้น · ใช้ค่าจาก Superlink ของแอปนี้'),
            trailing: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : s.drivePack.isEmpty
                    ? null
                    : IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => removeDrivePack(s))),
            onTap: _busy ? null : _pick,
          ),
          if (s.drivePack.isNotEmpty)
            Text('ใช้เป็นหน้าหลัก: ตั้งค่า Launcher → ธีมหน้าปัด → รถ 3D', style: TextStyle(color: Ui.text3, fontSize: 12)),
        ]),
      );
}

class Drive3dPage extends StatefulWidget {
  const Drive3dPage({super.key, required this.hub, this.onDash, this.onSettings});
  final DataHub hub;

  /// อยู่บนหน้าหลัก Launcher: เมนูในหน้ามีทางไปหน้าเกจ / ตั้งค่าของ Launcher ด้วย
  final VoidCallback? onDash, onSettings;
  @override
  State<Drive3dPage> createState() => _Drive3dPageState();
}

class _Drive3dPageState extends State<Drive3dPage> {
  AppSettings get s => widget.hub.settings;
  bool _ready = false, _grab = false;
  String _err = '';
  int _try = 0;
  Timer? _slow;
  DateTime _sent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _has = false;
  late final void Function(Map<String, dynamic>) _cb = _msg;

  @override
  void initState() {
    super.initState();
    _has = s.drivePack.isNotEmpty && File(s.drivePack).existsSync();
    PixelLink.listen('drive', _cb);
    _wait();
  }

  @override
  void dispose() {
    _slow?.cancel();
    PixelLink.unlisten('drive', _cb);
    super.dispose();
  }

  void _wait() {
    _slow?.cancel();
    if (!PixelLink.supported) return;
    _slow = Timer(const Duration(seconds: 45), () {
      if (mounted && !_ready) setState(() => _err = PixelLink.why(const {'t': 'nogl'}));
    });
  }

  void _js(Map<String, Object?> m) => PixelLink.js('drive', 'window.fromAndroid&&fromAndroid(${jsonEncode(m)})');

  void _say(String t) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t)));

  Future<void> _msg(Map<String, dynamic> m) async {
    if (!mounted) return;
    switch (m['t']) {
      case 'ready':
        _start();
      case 'cmd':
        final b = '${m['b'] ?? ''}';
        switch (m['a']) {
          case 'ready':
            _js(const {'kind': 'init', 'ble': true, 'protocol': 'json', 'launcher': false});
            _start();
          case 'apps':
            final l = await AppCatalog.apps();
            final out = <Map<String, String>>[];
            for (final a in l) {
              final ic = await AppCatalog.icon(a.pkg);
              out.add({'id': a.pkg, 'label': a.label, 'icon': ic == null ? '' : 'data:image/png;base64,${base64Encode(ic)}'});
            }
            _js({'kind': 'appList', 'items': out});
          case 'dash':
            widget.onDash?.call();
          case 'lnset':
            widget.onSettings?.call();
          case 'openApp':
            if (!await AppCatalog.launch(b)) _js({'kind': 'appError', 'text': tr('เปิดแอปนี้ไม่ได้')});
        }
      case 'csv':
        await _csv('${m['s'] ?? ''}');
      case 'link':
        _say('หน้านี้ใช้ค่าจาก Superlink ของแอปอยู่แล้ว');
      case 'grab':
        final on = m['on'] == true;
        if (on != _grab) setState(() => _grab = on);
      case 'nogl' || 'gone':
        _slow?.cancel();
        AppLog.i('หน้ารถ 3D: ${m['t']} ${m['m'] ?? ''}');
        setState(() {
          _ready = false;
          _err = m['t'] == 'gone' ? 'จอนี้แรมไม่พอ หน้ารถ 3D ถูกปิดไป' : PixelLink.why(m);
        });
    }
  }

  void _start() {
    _slow?.cancel();
    PixelLink.js('drive', 'window.PXH=${widget.onDash != null}');
    if (!_ready) setState(() => _ready = true);
  }

  Future<void> _csv(String t) async {
    try {
      final d = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final name = 'DidiMonitor_${d.year}${two(d.month)}${two(d.day)}_${two(d.hour)}${two(d.minute)}${two(d.second)}.csv';
      final f = File('${(await getTemporaryDirectory()).path}/$name');
      await f.writeAsString(t);
      final ok = await Native.saveToDownloads(f.path, name, 'text/csv');
      try {
        f.deleteSync();
      } catch (_) {}
      if (ok) _js(const {'kind': 'saved'});
      if (mounted) _say(ok ? 'บันทึก CSV แล้ว อยู่ในโฟลเดอร์ดาวน์โหลด' : 'บันทึก CSV ไม่ได้');
    } catch (e) {
      AppLog.i('หน้ารถ 3D: บันทึก CSV ไม่ได้ $e');
    }
  }

  Widget _note(String t, {VoidCallback? retry}) => Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xE6151210), borderRadius: BorderRadius.circular(8)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(t, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.4)),
            if (retry != null) TextButton(onPressed: retry, child: const Text('ลองอีกครั้ง')),
            // หน้าหลักเปิดไม่ขึ้น ต้องมีทางออกเสมอ
            if (widget.onSettings != null) TextButton(onPressed: widget.onSettings, child: const Text('เปลี่ยนธีม')),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final has = _has;
    final show = PixelLink.supported && has && _err.isEmpty;
    final body = ColoredBox(
      color: const Color(0xFF050A10),
      child: Stack(fit: StackFit.expand, children: [
        if (show)
          AndroidView(
            key: ValueKey('dr$_try${s.drivePack}'),
            viewType: 'didissnap/pixel',
            creationParams: 'drive|${s.drivePack}',
            creationParamsCodec: const StandardMessageCodec(),
            // หน้าหลัก: ลากหมุนรถได้เลย · หน้าเกจ: ปัดซ้าย/ขวา = เปลี่ยนหน้า · โหมดดูรถ 360° = ลากหมุนรถได้ทุกทาง
            gestureRecognizers: {
              if (_grab || widget.onDash != null) Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()) else Factory<OneSequenceGestureRecognizer>(() => VerticalDragGestureRecognizer()),
            },
          ),
        if (show && !_ready) _note('กำลังโหลดรถ 3D...'),
        if (_err.isNotEmpty)
          _note(_err, retry: () {
            setState(() {
              _err = '';
              _ready = false;
              _try++;
            });
            _wait();
          }),
        if (!has) _note('ไม่พบไฟล์หน้ารถ 3D ในเครื่อง\nนำเข้าใหม่ที่ โหมดเซอร์วิส → รถ 3D'),
        if (has && !PixelLink.supported) _note('หน้านี้ใช้ได้บนจอแอนดรอยด์'),
      ]),
    );
    return LiveBuilder(
      hub: widget.hub,
      builder: (_, f) {
        final now = DateTime.now();
        if (_ready && now.difference(_sent).inMilliseconds.abs() >= 80) {
          _sent = now;
          final on = f.link == LinkState.connected;
          final v = on ? driveValues(widget.hub, f) : const <String, num>{};
          PixelLink.js('drive', 'window.PXD&&PXD($on,${jsonEncode(v)},${v.length})');
        }
        return body;
      },
    );
  }
}
