import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart' hide Text;

import '../data/c3_source.dart';
import '../data/elm_source.dart' show J2534Transport;
import '../data/hub.dart';
import '../data/ts_logger.dart';
import '../i18n.dart';
import '../platform_info.dart' show kToyota, kDesktop;
import '../settings.dart';
import 'paint_utils.dart';
import 'toyota_scan_page.dart';

// ======================================================================
//  ดักฟังบัส CAN ผ่าน Superlink (ฟังอย่างเดียว ไม่ส่งอะไรออกบัส ไม่ส่ง ACK)
//   · เฉพาะข้อความวินิจฉัย: ใช้คู่กับเครื่องมือของศูนย์ (HDS + MVCI / Techstream ฯลฯ) ที่เสียบอยู่พร้อมกัน
//     → ต่อเฟรมยาว (ISO-TP) แล้วบันทึกเป็นไฟล์ .j2l แบบเดียวกับตัวบันทึก J2534 → เปิดวิเคราะห์ / ตั้งเป็น Custom PID ได้
//   · ทุก ID (เฉพาะที่ข้อมูลเปลี่ยน): หา ID / บิตของไฟเลี้ยว ประตู ฯลฯ
// ======================================================================
const _mono = [FontFeature.tabularFigures()];

class _Row {
  _Row(this.id, this.ext);
  final int id;
  final bool ext;
  List<int> data = const [];
  int count = 0;
  final List<int> chgAt = List<int>.filled(8, 0); // เวลา (ms) ที่ไบต์นั้นเปลี่ยนล่าสุด
  String get hex => ext ? id.toRadixString(16).toUpperCase().padLeft(8, '0') : id.toRadixString(16).toUpperCase().padLeft(3, '0');
}

/// ดักฟังผ่านสาย J2534 (Windows): เปิด j2534bridge.exe --capture <baud> แล้วอ่านเฟรมจาก stdout
class _J2534Cap {
  Process? _p;
  bool get on => _p != null;

  Future<String?> start(String dll, int baud, void Function(int kbps, List<CapFrame> f) onFrames, void Function(String) onEnd) async {
    final exe = J2534Transport.exe;
    if (!File(exe).existsSync()) return tr('ไม่พบ j2534bridge.exe ในโฟลเดอร์โปรแกรม — ติดตั้งโปรแกรมเวอร์ชันใหม่');
    final p = await Process.start(exe, [if (dll.isNotEmpty) ...['--dll', dll], '--capture', '$baud']);
    _p = p;
    var kbps = 0;
    var err = '';
    p.stderr.transform(latin1.decoder).transform(const LineSplitter()).listen((l) {
      if (l.startsWith('ERR')) err = l.substring(4).trim();
    });
    p.stdout.transform(latin1.decoder).transform(const LineSplitter()).listen((l) {
      if (l.startsWith('BAUD ')) {
        kbps = (int.tryParse(l.substring(5).trim()) ?? 0) ~/ 1000;
        onFrames(kbps, const []);
        return;
      }
      final c = l.trim().split(' ');
      if (c.length < 3) return;
      final id = int.tryParse(c[1], radix: 16);
      if (id == null) return;
      final hx = c.length > 3 ? c[3] : '';
      final d = [for (var i = 0; i + 1 < hx.length; i += 2) int.parse(hx.substring(i, i + 2), radix: 16)];
      onFrames(kbps, [CapFrame(id, c[2] == '1', d)]);
    });
    unawaited(p.exitCode.then((code) {
      if (_p == p) {
        _p = null;
        onEnd(code == 0 ? '' : (err.isEmpty ? tr('สาย J2534 หลุด / เปิดสายไม่ได้') : err));
      }
    }));
    return null;
  }

  Future<void> stop() async {
    final p = _p;
    _p = null;
    if (p == null) return;
    try {
      await p.stdin.close(); // ตัวกลางเห็น stdin ปิด → ปิดสายแล้วออกเอง
      await p.exitCode.timeout(const Duration(seconds: 3));
    } catch (_) {
      p.kill();
    }
  }
}

class CanCapturePage extends StatefulWidget {
  const CanCapturePage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<CanCapturePage> createState() => _CanCapturePageState();
}

class _CanCapturePageState extends State<CanCapturePage> {
  bool _viaJ = false; // true = ใช้สาย J2534 (Windows) แทน Superlink
  final _jcap = _J2534Cap();
  List<(String, String)> _jDevs = const [];
  String _jDll = '';
  bool _reconnect = false; // ตัดการเชื่อมต่อหลักให้ (สายเดียวกัน) → ต่อกลับตอนเลิกดัก
  int _mode = 1; // 1 = วินิจฉัย · 2 = ทุก ID
  int _baud = 0; // 0 หาเอง · 1 500k · 2 250k · 3 1M
  bool _on = false;
  int _kbps = 0, _drops = 0, _frames = 0, _msgs = 0;
  final Map<int, _Row> _rows = {};
  final Stopwatch _sw = Stopwatch()..start();
  Timer? _keep, _ui;
  IOSink? _rec;
  File? _recFile;
  final Map<int, (int, List<int>)> _tp = {}; // ID → (ความยาวรวม, ไบต์ที่ได้แล้ว) ของเฟรมยาว

  @override
  void initState() {
    super.initState();
    C3Source.onCap = _onCap;
    if (kDesktop) {
      _jDll = widget.hub.settings.j2534Dll;
      J2534Transport.devices().then((l) {
        if (!mounted) return;
        setState(() {
          _jDevs = [for (final d in l) if (!d.dll.toLowerCase().endsWith('j2534log.dll')) (d.name, d.dll)];
          if (!_jDevs.any((d) => d.$2 == _jDll) && _jDevs.isNotEmpty) _jDll = _jDevs.first.$2;
        });
      }).catchError((_) {});
    }
    _ui = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted && _on) setState(() {});
    });
  }

  @override
  void dispose() {
    _stop();
    _ui?.cancel();
    if (C3Source.onCap == _onCap) C3Source.onCap = null;
    super.dispose();
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _startJ() async {
    final hub = widget.hub;
    // โปรแกรมใช้สาย J2534 อ่านค่าอยู่ → ปล่อยสายก่อน (สายเปิดได้ทีละโปรแกรม)
    if (hub.settings.source == SourceType.j2534 && !hub.userOff) {
      _reconnect = true;
      await hub.disconnectUser();
      await Future<void>.delayed(const Duration(milliseconds: 800));
    }
    final baud = _baud == 2 ? 250000 : _baud == 3 ? 1000000 : 500000;
    final e = await _jcap.start(_jDll, baud, (k, f) => _onCap(k, 0, f), (why) {
      if (!mounted) return;
      setState(() => _on = false);
      _recStop();
      if (why.isNotEmpty) _toast(why);
    });
    if (e != null) {
      _toast(e);
      return;
    }
    setState(() {
      _on = true;
      _rows.clear();
      _tp.clear();
      _frames = 0;
      _msgs = 0;
      _drops = 0;
      _kbps = 0;
    });
  }

  void _start() {
    if (_viaJ) {
      _startJ();
      return;
    }
    final c3 = widget.hub.c3;
    if (c3 == null || !c3.capture(_mode, _baud)) {
      _toast(tr('ต่อ Superlink (Bluetooth) ก่อน · ต้องเป็นเฟิร์มแวร์ 2026.12.23 ขึ้นไป'));
      return;
    }
    setState(() {
      _on = true;
      _rows.clear();
      _tp.clear();
      _frames = 0;
      _msgs = 0;
      _drops = 0;
      _kbps = 0;
    });
    _keep?.cancel();
    _keep = Timer.periodic(const Duration(milliseconds: 1500), (_) => widget.hub.c3?.capture(_mode, _baud));
  }

  void _stop() {
    _keep?.cancel();
    _keep = null;
    if (_on && !_viaJ) widget.hub.c3?.capture(0, 0);
    if (_jcap.on) {
      _jcap.stop().then((_) {
        if (_reconnect) {
          _reconnect = false;
          widget.hub.connectUser();
        }
      });
    } else if (_reconnect) {
      _reconnect = false;
      widget.hub.connectUser();
    }
    _on = false;
    _recStop();
  }

  // สาย J2534 ส่งมาทุกเฟรม → กรองในแอป (Superlink กรองให้ในตัว)
  final Map<int, List<int>> _last = {};
  bool _keepFrame(CapFrame f) {
    if (!_viaJ) return true;
    if (_mode == 1) {
      final id = f.id;
      return f.ext ? ((id >> 16) == 0x18DA || (id >> 16) == 0x18DB) : (id == 0x7DF || (id >= 0x7E0 && id <= 0x7EF));
    }
    final k = f.id | (f.ext ? 0x20000000 : 0);
    final o = _last[k];
    if (o != null && o.length == f.data.length) {
      var same = true;
      for (var i = 0; i < o.length; i++) {
        if (o[i] != f.data[i]) same = false;
      }
      if (same) return false;
    }
    _last[k] = f.data;
    return true;
  }

  Future<void> _recStart() async {
    final f = await TsLogger.newCaptureFile();
    final s = f.openWrite();
    s.writeln('# Didis CAN capture (${_viaJ ? 'J2534' : 'Superlink listen-only'}) · mode ${_mode == 1 ? 'diag' : 'all'}');
    setState(() {
      _recFile = f;
      _rec = s;
    });
  }

  void _recStop() {
    final s = _rec;
    _rec = null;
    s?.close();
    if (mounted) setState(() {});
  }

  /// ทิศทาง: คำถามจากเครื่องมือ (TX) / คำตอบจากกล่อง (RX)
  static bool _isReq(int id, bool ext) =>
      ext ? ((id >> 16) == 0x18DB || ((id >> 16) == 0x18DA && (id & 0xFF) == 0xF1)) : (id == 0x7DF || (id >= 0x7E0 && id <= 0x7E7));

  static String _hx(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0').toUpperCase()).join();

  void _write(String dir, int proto, int id, List<int> payload) {
    final s = _rec;
    if (s == null) return;
    final idb = [(id >> 24) & 0xFF, (id >> 16) & 0xFF, (id >> 8) & 0xFF, id & 0xFF];
    s.writeln('${_sw.elapsedMilliseconds}\t$dir\t$proto\t0\t${_hx([...idb, ...payload])}');
  }

  /// ต่อเฟรมยาว (ISO 15765-2) → ข้อความเต็ม
  void _isoTp(CapFrame f) {
    final d = f.data;
    if (d.isEmpty) return;
    final pci = d[0] >> 4;
    List<int>? done;
    if (pci == 0) {
      final n = d[0] & 15;
      if (n > 0 && n < d.length) done = d.sublist(1, 1 + n);
    } else if (pci == 1 && d.length >= 2) {
      _tp[f.id] = (((d[0] & 15) << 8) | d[1], d.sublist(2));
    } else if (pci == 2) {
      final p = _tp[f.id];
      if (p != null) {
        final buf = [...p.$2, ...d.sublist(1)];
        if (buf.length >= p.$1) {
          done = buf.sublist(0, p.$1);
          _tp.remove(f.id);
        } else {
          _tp[f.id] = (p.$1, buf);
        }
      }
    }
    if (done == null) return;
    _msgs++;
    _write(_isReq(f.id, f.ext) ? 'TX' : 'RX', 6, f.id, done);
  }

  void _onCap(int kbps, int drop, List<CapFrame> fl) {
    _kbps = kbps;
    _drops += drop;
    final now = _sw.elapsedMilliseconds;
    for (final f in fl) {
      if (!_keepFrame(f)) continue;
      _frames++;
      final key = f.id | (f.ext ? 0x20000000 : 0);
      final r = _rows[key] ??= _Row(f.id, f.ext);
      for (var i = 0; i < f.data.length && i < 8; i++) {
        if (i >= r.data.length || r.data[i] != f.data[i]) r.chgAt[i] = now;
      }
      r.data = f.data;
      r.count++;
      if (_mode == 1) {
        _isoTp(f);
      } else {
        _write('RX', 5, f.id, f.data);
      }
    }
  }

  Widget _seg<T>(String label, T v, List<(T, String)> items, void Function(T) on) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text('$label ', style: const TextStyle(fontSize: 12, color: kGrey)),
        for (final (k, t) in items)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ChoiceChip(label: Text(t), selected: v == k, onSelected: _on ? null : (_) => setState(() => on(k))),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    final now = _sw.elapsedMilliseconds;
    final rows = _rows.values.toList()..sort((a, b) => a.ext != b.ext ? (a.ext ? 1 : -1) : a.id.compareTo(b.id));
    final tool = kToyota ? 'Techstream' : 'HDS + MVCI';
    return Scaffold(
      appBar: AppBar(title: Text(tr('ดักฟังบัส CAN'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Text(
            '${tr('ฟังอย่างเดียว: Superlink ไม่ส่งอะไรออกบัส (ไม่ตอบ ACK) · ระหว่างดักฟังจะหยุดถามค่ารถ · ปิดหน้านี้ = กลับไปอ่านค่าตามปกติ')}\n'
            '${tr('ใช้กับรถของคุณเอง · เสียบ Superlink กับเครื่องมือ')} $tool ${tr('พร้อมกันผ่านสายแยก OBD (Y) หรือแท็ปสาย CAN')}',
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
        const SizedBox(height: 10),
        if (kDesktop) ...[
          Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _seg<bool>(tr('ฟังผ่าน'), _viaJ, [(false, 'Superlink'), (true, tr('สาย J2534 (SM2 / Tactrix ฯลฯ)'))], (v) => _viaJ = v),
            if (_viaJ)
              DropdownButton<String>(
                value: _jDevs.any((d) => d.$2 == _jDll) ? _jDll : null,
                hint: Text(_jDevs.isEmpty ? tr('ไม่พบไดรเวอร์สาย J2534 ในเครื่อง') : tr('เลือกสาย')),
                items: [for (final d in _jDevs) DropdownMenuItem(value: d.$2, child: Text(d.$1))],
                onChanged: _on ? null : (v) => setState(() => _jDll = v ?? ''),
              ),
          ]),
          if (_viaJ)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  tr('สาย J2534 ไม่มีโหมดฟังอย่างเดียว: ตัวสายจะตอบรับ (ACK) เหมือนกล่องอื่นในรถ แต่ไม่ส่งข้อความใด ๆ · ต้องตั้งความเร็วบัสให้ถูก (Honda / Toyota OBD ส่วนใหญ่ 500k) · ใช้สายคนละเส้นกับที่เครื่องมือของศูนย์ใช้อยู่'),
                  style: const TextStyle(fontSize: 12, color: kAmber)),
            ),
          const SizedBox(height: 8),
        ],
        Wrap(spacing: 12, runSpacing: 8, children: [
          _seg<int>(tr('ดัก'), _mode, [(1, tr('ข้อความวินิจฉัย')), (2, tr('ทุก ID (ที่เปลี่ยน)'))], (v) => _mode = v),
          _seg<int>(tr('ความเร็ว'), _viaJ && _baud == 0 ? 1 : _baud, [if (!_viaJ) (0, tr('หาเอง')), (1, '500k'), (2, '250k'), (3, '1M')], (v) => _baud = v),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _on
              ? FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: kRed), onPressed: () => setState(_stop), icon: const Icon(Icons.stop), label: Text(tr('หยุด')))
              : FilledButton.icon(onPressed: _start, icon: const Icon(Icons.hearing), label: Text(tr('เริ่มดักฟัง'))),
          if (_on && _rec == null) OutlinedButton.icon(onPressed: _recStart, icon: const Icon(Icons.fiber_manual_record, color: kRed), label: Text(tr('บันทึกเป็นไฟล์'))),
          if (_rec != null) OutlinedButton.icon(onPressed: _recStop, icon: const Icon(Icons.stop_circle_outlined), label: Text(tr('หยุดบันทึก'))),
          TextButton.icon(
            onPressed: () {
              _stop();
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => ToyotaScanPage(hub: widget.hub, loggerOnly: !kToyota)));
            },
            icon: const Icon(Icons.analytics_outlined),
            label: Text(tr('เปิดวิเคราะห์ไฟล์')),
          ),
        ]),
        const SizedBox(height: 8),
        Text(
            _on
                ? '${_kbps > 0 ? '${tr('บัส')} ${_kbps}k' : tr('กำลังหาความเร็วบัส / บัสเงียบ')} · ${tr('เฟรม')} $_frames · ID ${_rows.length}'
                    '${_mode == 1 ? ' · ${tr('ข้อความ')} $_msgs' : ''}${_drops > 0 ? ' · ${tr('ส่งไม่ทัน')} $_drops' : ''}'
                    '${_rec != null ? ' · ${tr('กำลังบันทึก')} ${_recFile?.path.split(RegExp(r'[\\/]')).last ?? ''}' : ''}'
                : tr('ยังไม่ได้ดักฟัง'),
            style: TextStyle(color: _on ? kAccent : kGrey, fontWeight: FontWeight.w700)),
        if (_mode == 1)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                tr('ขั้นตอน: เริ่มดักฟัง → บันทึกเป็นไฟล์ → เปิด Data List ในเครื่องมือของศูนย์ ปล่อยเดินเบา / เร่งเครื่องสักพัก → หยุดบันทึก → เปิดวิเคราะห์ไฟล์ (ดูไบต์ที่ขยับ แตะ = ตั้งเป็น Custom PID)'),
                style: const TextStyle(fontSize: 12, color: Colors.white60)),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(tr('ทำทีละอย่าง เช่น เปิดไฟเลี้ยวซ้ายค้าง / เปิดประตูทีละบาน แล้วดูไบต์สีส้ม (เพิ่งเปลี่ยน) ว่าอยู่ ID ไหน'),
                style: const TextStyle(fontSize: 12, color: Colors.white60)),
          ),
        const SizedBox(height: 8),
        for (final r in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 3),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x22FFFFFF)))),
            child: Row(children: [
              SizedBox(width: 92, child: Text(r.hex, style: const TextStyle(color: kAccent, fontWeight: FontWeight.w700, fontFeatures: _mono))),
              for (var i = 0; i < 8; i++)
                SizedBox(
                  width: 30,
                  child: Text(i < r.data.length ? r.data[i].toRadixString(16).padLeft(2, '0').toUpperCase() : '··',
                      style: TextStyle(
                          fontFeatures: _mono,
                          fontWeight: FontWeight.w700,
                          color: i >= r.data.length
                              ? Colors.white24
                              : now - r.chgAt[i] < 1500
                                  ? kAmber
                                  : Colors.white)),
                ),
              const SizedBox(width: 8),
              Text('×${r.count}', style: const TextStyle(fontSize: 11, color: kGrey)),
            ]),
          ),
      ]),
    );
  }
}
