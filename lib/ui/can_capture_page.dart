import 'dart:async';
import 'dart:io';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart' hide Text;

import '../data/c3_source.dart';
import '../data/hub.dart';
import '../data/ts_logger.dart';
import '../i18n.dart';
import '../platform_info.dart' show kToyota;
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

class CanCapturePage extends StatefulWidget {
  const CanCapturePage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<CanCapturePage> createState() => _CanCapturePageState();
}

class _CanCapturePageState extends State<CanCapturePage> {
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

  void _start() {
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
    if (_on) widget.hub.c3?.capture(0, 0);
    _on = false;
    _recStop();
  }

  Future<void> _recStart() async {
    final f = await TsLogger.newCaptureFile();
    final s = f.openWrite();
    s.writeln('# Didis CAN capture (Superlink listen-only) · mode ${_mode == 1 ? 'diag' : 'all'}');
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
      appBar: AppBar(title: Text(tr('ดักฟังบัส CAN (Superlink)'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Text(
            '${tr('ฟังอย่างเดียว: Superlink ไม่ส่งอะไรออกบัส (ไม่ตอบ ACK) · ระหว่างดักฟังจะหยุดถามค่ารถ · ปิดหน้านี้ = กลับไปอ่านค่าตามปกติ')}\n'
            '${tr('ใช้กับรถของคุณเอง · เสียบ Superlink กับเครื่องมือ')} $tool ${tr('พร้อมกันผ่านสายแยก OBD (Y) หรือแท็ปสาย CAN')}',
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
        const SizedBox(height: 10),
        Wrap(spacing: 12, runSpacing: 8, children: [
          _seg<int>(tr('ดัก'), _mode, [(1, tr('ข้อความวินิจฉัย')), (2, tr('ทุก ID (ที่เปลี่ยน)'))], (v) => _mode = v),
          _seg<int>(tr('ความเร็ว'), _baud, [(0, tr('หาเอง')), (1, '500k'), (2, '250k'), (3, '1M')], (v) => _baud = v),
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
