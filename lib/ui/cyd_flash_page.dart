// cyd_flash_page.dart — โหมดเซอร์วิส: อัปโหลดเฟิร์มแวร์เข้าจอ CYD 2.8" ผ่านสาย USB (จอรถ / มือถือเป็นตัวส่ง)
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/app_log.dart';
import '../data/esp_flasher.dart';
import '../data/hub.dart';
import '../data/native.dart';
import '../i18n.dart';
import 'ui_theme.dart';

/// พอร์ต USB ของเครื่อง Android (UsbFlashPort.kt)
class AndroidFlashPort implements EspPort {
  static const _ev = EventChannel('didissnap/usbflash');

  static Future<List<Map<String, dynamic>>> list() async {
    try {
      final l = await Native.m.invokeListMethod<Map<Object?, Object?>>('flashList') ?? const [];
      return [for (final m in l) m.map((k, v) => MapEntry('$k', v))];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> ask(String id) async {
    try {
      await Native.m.invokeMethod<bool>('flashAsk', {'id': id});
    } catch (_) {}
  }

  final _c = StreamController<List<int>>.broadcast();
  StreamSubscription<dynamic>? _sub;

  /// '' = เปิดได้
  Future<String> open(String id) async {
    _sub = _ev.receiveBroadcastStream().listen((e) {
      if (_c.isClosed) return;
      if (e is Uint8List) {
        _c.add(e);
      } else {
        _c.addError('gone');
      }
    });
    try {
      return await Native.m.invokeMethod<String>('flashOpen', {'id': id}) ?? 'เปิดพอร์ต USB ไม่ได้';
    } catch (e) {
      return 'เปิดพอร์ต USB ไม่ได้';
    }
  }

  Future<void> close() async {
    try {
      await Native.m.invokeMethod<bool>('flashClose');
    } catch (_) {}
    await _sub?.cancel();
    await _c.close();
  }

  @override
  Stream<List<int>> get input => _c.stream;
  @override
  Future<bool> write(Uint8List b) async => await Native.m.invokeMethod<bool>('flashWrite', {'b': b}) ?? false;
  @override
  Future<void> lines({required bool dtr, required bool rts}) async => Native.m.invokeMethod<bool>('flashLines', {'dtr': dtr, 'rts': rts});
  @override
  Future<void> baud(int v) async => Native.m.invokeMethod<bool>('flashBaud', {'v': v});
}

class CydFlashPage extends StatefulWidget {
  const CydFlashPage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<CydFlashPage> createState() => _CydFlashPageState();
}

class _CydFlashPageState extends State<CydFlashPage> {
  List<Map<String, dynamic>> _devs = const [];
  String _dev = '';
  Timer? _t;

  /// 0 = ตัวล่าสุด (เก็บค่าในจอ) · 1 = ลงใหม่ทั้งหมด · 2 = ไฟล์ของเราเอง
  int _src = 0;
  EspImage? _own;
  String _ownName = '';

  bool _busy = false;
  EspFlasher? _fl;
  String _msg = '', _err = '';
  double? _prog;
  bool _done = false, _boot = false;
  final _log = <String>[];

  @override
  void initState() {
    super.initState();
    _scan();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_busy) _scan();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _fl?.cancelled = true;
    super.dispose();
  }

  Future<void> _scan() async {
    final l = await AndroidFlashPort.list();
    if (!mounted) return;
    setState(() {
      _devs = l;
      if (!l.any((d) => d['id'] == _dev)) _dev = l.isEmpty ? '' : '${l.first['id']}';
    });
  }

  void _add(String t) {
    AppLog.i('แฟลช CYD: $t');
    _log.add(t);
    if (_log.length > 40) _log.removeAt(0);
    if (mounted) setState(() {});
  }

  Future<void> _pick() async {
    final p = await Native.pickFile();
    if (p == null) return;
    try {
      final b = await File(p).readAsBytes();
      final img = EspImage.parse(b);
      _own = img;
      _ownName = '${img.kind == EspKind.app ? 'ไฟล์โปรแกรม · เก็บค่าในจอ' : 'ไฟล์เต็ม · ล้างค่าในจอ'} · ${b.length ~/ 1024} KB';
      _src = 2;
      _err = '';
    } on EspFail catch (e) {
      _err = '$e';
    } catch (_) {
      _err = 'อ่านไฟล์ที่เลือกไม่ได้';
    } finally {
      try {
        File(p).deleteSync();
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  Future<bool> _ask(String title, String body, String yes) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (c) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
            ],
          ),
        ) ??
        false;
  }

  void _step(EspStep st, double p) {
    if (!mounted) return;
    setState(() {
      _boot = st == EspStep.needBoot;
      _prog = st == EspStep.write || st == EspStep.done ? p : null;
      _msg = switch (st) {
        EspStep.connect => 'กำลังต่อกับจอ…',
        EspStep.needBoot => 'กดปุ่ม BOOT บนบอร์ดค้างไว้',
        EspStep.check => 'ตรวจบอร์ด…',
        EspStep.erase => 'ลบของเดิม… (อาจนิ่งไปถึงครึ่งนาที)',
        EspStep.write => 'กำลังเขียน ${(p * 100).round()}%',
        EspStep.verify => 'ตรวจความถูกต้อง…',
        EspStep.done => 'เสร็จแล้ว จอกำลังเปิดใหม่',
      };
    });
  }

  Future<void> _start() async {
    final wipe = _src == 1 || (_src == 2 && _own?.kind == EspKind.full);
    if (!await _ask('อัปโหลดเข้าจอ CYD 2.8"',
        'เช็กว่าสายที่เสียบอยู่คือจอ CYD ไม่ใช่ Superlink${wipe ? '\nค่าที่ตั้งไว้ในจอจะถูกล้างทั้งหมด' : ''}\nห้ามถอดสายจนกว่าจะเสร็จ', 'เริ่ม')) {
      return;
    }
    setState(() {
      _busy = true;
      _done = false;
      _boot = false;
      _err = '';
      _msg = 'เตรียมไฟล์…';
      _prog = null;
      _log.clear();
    });
    final hub = widget.hub;
    final relink = !hub.userOff;
    AndroidFlashPort? port;
    try {
      EspImage img;
      if (_src == 2) {
        img = _own!;
      } else {
        final r = await hub.updater.downloadScreen(_src == 0 ? 'CYD_app.bin' : 'CYD_full.bin');
        if (r == null) throw EspFail('โหลดไฟล์ไม่ได้ เช็กอินเทอร์เน็ตแล้วลองใหม่ หรือเลือกไฟล์ .bin เอง');
        _add('ไฟล์ล่าสุด ${r.$2} · ${r.$1.length ~/ 1024} KB');
        img = EspImage.parse(r.$1);
      }
      // สิทธิ์ USB (หน้าต่างของระบบ)
      final id = _dev;
      var ok = false;
      for (var i = 0; i < 60 && !ok; i++) {
        final d = (await AndroidFlashPort.list()).where((x) => x['id'] == id);
        if (d.isEmpty) throw EspFail('ไม่พบบอร์ด ถอดแล้วเสียบสายใหม่');
        ok = d.first['perm'] == true;
        if (!ok) {
          if (i % 30 == 0) await AndroidFlashPort.ask(id);
          if (mounted) setState(() => _msg = 'กดอนุญาตให้แอปใช้ USB');
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
      if (!ok) throw EspFail('ยังไม่ได้อนุญาตให้ใช้ USB');
      // พัก Superlink ระหว่างแฟลช (กันแย่งช่อง USB)
      if (relink) await hub.disconnectUser();
      port = AndroidFlashPort();
      final e = await port.open(id);
      if (e.isNotEmpty) throw EspFail(e);
      final fl = _fl = EspFlasher(port, onStep: _step, log: _add, confirm: (q) => _ask('แน่ใจไหม', q, 'ใช่ เป็นจอ CYD'));
      final sw = Stopwatch()..start();
      await fl.run(img);
      _add('สำเร็จใน ${sw.elapsed.inSeconds} วินาที');
      _done = true;
    } on EspFail catch (e) {
      _err = '$e';
      _add('ไม่สำเร็จ: $e');
    } catch (e) {
      _err = 'อัปโหลดไม่สำเร็จ ลองใหม่อีกครั้ง';
      _add('ผิดพลาด: $e');
    } finally {
      _fl = null;
      await port?.close();
      if (relink && hub.userOff) unawaited(hub.connectUser());
      _busy = false;
      _boot = false;
      if (mounted) setState(() {});
    }
  }

  Widget _opt(int v, String t, String sub, {VoidCallback? onTap}) => ListTile(
        dense: true,
        enabled: !_busy,
        leading: Icon(_src == v ? Icons.radio_button_checked : Icons.radio_button_off, color: Ui.accent),
        title: Text(t),
        subtitle: Text(sub, style: TextStyle(color: Ui.text3, fontSize: 12)),
        trailing: v == 2 ? const Icon(Icons.file_open_outlined) : null,
        onTap: _busy ? null : onTap ?? () => setState(() => _src = v),
      );

  @override
  Widget build(BuildContext context) {
    final can = !_busy && _dev.isNotEmpty && (_src != 2 || _own != null);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: Ui.bg,
        appBar: AppBar(backgroundColor: Ui.panel, title: const Text('อัปโหลดเข้าจอ CYD 2.8"')),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 24), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text('1. เสียบจอ CYD', style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
            ),
            if (_devs.isEmpty)
              ListTile(
                leading: const Icon(Icons.usb_off),
                title: const Text('ยังไม่เจอบอร์ด'),
                subtitle: Text('ต่อสาย USB จากจอ CYD เข้าเครื่องนี้ (มือถือใช้หัวแปลง OTG) · ต้องเป็นสายที่ส่งข้อมูลได้ ไม่ใช่สายชาร์จอย่างเดียว',
                    style: TextStyle(color: Ui.text3, fontSize: 12)),
              )
            else
              for (final d in _devs)
                ListTile(
                  dense: true,
                  enabled: !_busy,
                  leading: Icon(_dev == d['id'] ? Icons.radio_button_checked : Icons.radio_button_off, color: Ui.accent),
                  title: Text('เจอบอร์ด ${d['label']}'),
                  onTap: _busy ? null : () => setState(() => _dev = '${d['id']}'),
                ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('2. เลือกไฟล์', style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
            ),
            _opt(0, 'ตัวล่าสุด (แนะนำ)', 'โหลดจากเน็ตให้เอง · ค่าที่ตั้งในจอยังอยู่'),
            _opt(1, 'ตัวล่าสุด · ลงใหม่ทั้งหมด', 'ใช้กับจอใหม่ หรือจอที่เปิดไม่ขึ้น · ล้างค่าในจอ'),
            _opt(2, 'เลือกไฟล์ .bin เอง', _own == null ? 'ไฟล์ .ino.bin หรือ _full.bin ของจอ CYD 2.8"' : _ownName, onTap: _pick),
            const SizedBox(height: 8),
            if (_busy || _done) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  if (_done) ...[const Icon(Icons.check_circle, color: Colors.lightGreenAccent), const SizedBox(width: 8)],
                  Expanded(child: Text(_msg, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _boot ? Colors.amber : null))),
                ]),
              ),
              Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: LinearProgressIndicator(value: _prog, minHeight: 8)),
            ],
            if (_boot)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text('กดค้างไว้จนขึ้นว่ากำลังลบ แล้วปล่อยได้ · ถ้ายังไม่เข้า ให้กด BOOT ค้างแล้วแตะ RST หนึ่งครั้ง',
                    style: TextStyle(color: Ui.text3, fontSize: 13)),
              ),
            if (_err.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(_err, style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700)),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _busy
                  ? OutlinedButton(onPressed: _fl == null ? null : () => _fl?.cancelled = true, child: const Text('ยกเลิก'))
                  : FilledButton.icon(
                      icon: const Icon(Icons.upload), label: Text(_done ? 'อัปโหลดอีกครั้ง' : 'เริ่มอัปโหลด'), onPressed: can ? _start : null),
            ),
            if (_log.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: SelectableText(_log.join('\n'), style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: Ui.text3)),
              ),
          ]),
        ),
      ),
    );
  }
}
