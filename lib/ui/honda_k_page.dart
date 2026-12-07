import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../data/hub.dart';
import '../data/native.dart';
import '../data/services.dart' show DataLogger;
import '../i18n.dart';
import '../platform_info.dart';
import 'ui_theme.dart';

// ======================================================================
//  สแกน Honda K-Line (ทดลอง) — รถ Honda รุ่น K-Line (Jazz GD ฯลฯ) ผ่าน Superlink
//  คุยด้วยภาษา Honda เอง (แบบเครื่อง HDS): ปลุกกล่อง → ไล่อ่าน "ตาราง" 00–FF → ตารางไหนตอบ = มีค่าให้อ่าน
//  เฝ้าดูตาราง: ไบต์ที่เปลี่ยนจะติดสี (เร่งเครื่อง / เปิดแอร์ แล้วดูว่าไบต์ไหนขยับ = จับคู่ค่าได้)
//  อ่านอย่างเดียว: Superlink สร้างคำสั่งเอง ส่งได้แค่ "ปลุก" กับ "อ่านตาราง"
//  ระหว่างใช้หน้านี้ ค่า OBD ปกติจะหยุด · ออกจากหน้า = กลับไปคุย OBD เอง
// ======================================================================

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ');
String _h2(int x) => x.toRadixString(16).padLeft(2, '0').toUpperCase();

/// ไบต์ข้อมูลในคำตอบ: 02 ยาว 71 tt [ข้อมูล…] cs → [ข้อมูล…] (ถ้ารูปแบบไม่ตรง คืนทั้งก้อน)
List<int> _payload(int t, List<int> r) {
  if (r.length >= 5 && r[2] == 0x71 && r[3] == t && r[1] <= r.length && r[1] >= 5) return r.sublist(4, r[1] - 1);
  return r;
}

class HondaKPage extends StatefulWidget {
  const HondaKPage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<HondaKPage> createState() => _HondaKPageState();
}

class _HondaKPageState extends State<HondaKPage> {
  int _kind = 0; // 0 = ปลุกแบบ Honda · 1 = แบบ fast init
  bool _awake = false, _busy = false, _stop = false;
  String _st = '';
  final _log = <String>[];
  final _found = <int, List<int>>{}; // ตาราง → คำตอบดิบ
  int _prog = -1;
  bool _full = false; // สแกน 00–FF (ไม่งั้น 00–3F)

  // เฝ้าดู
  final _watch = <int>{};
  bool _watching = false;
  final _cur = <int, List<int>>{}, _min = <int, List<int>>{}, _max = <int, List<int>>{};
  final _chg = <int, List<DateTime>>{};
  int _reads = 0;
  DateTime _wt0 = DateTime.now();

  @override
  void dispose() {
    _stop = true;
    _watching = false;
    widget.hub.c3?.hondaK(3, 0); // กลับไปคุย OBD
    super.dispose();
  }

  void _addLog(String s) {
    _log.add(s);
    if (_log.length > 300) _log.removeAt(0);
  }

  String? _why() {
    final c3 = widget.hub.c3;
    if (c3 == null) return 'ต้องต่อรถผ่าน Superlink (ESP32) ก่อน — หน้านี้ยังไม่รองรับ ELM327 / OpenPort';
    final fw = widget.hub.c3ota.fwVer.trim().split(' ').last;
    if (fw.isNotEmpty && RegExp(r'^\d{4}\.\d{2}\.\d{2}').hasMatch(fw) && fw.compareTo('2026.12.06b') < 0) {
      return 'เฟิร์มแวร์ Superlink ตอนนี้ $fw — อัปเดตเป็น 2026.12.06b ขึ้นไปก่อน (MENU → อัปเดต)';
    }
    return null;
  }

  Future<bool> _wake() async {
    final c3 = widget.hub.c3;
    if (c3 == null) return false;
    setState(() => _st = tr('กำลังปลุกกล่อง…'));
    final (n, b) = await c3.hondaK(1, _kind);
    _addLog('WAKE(${_kind == 0 ? 'honda' : 'fast'}) → ${n < 0 ? 'n=$n' : (b.isEmpty ? '(no reply)' : _hex(b))}');
    if (n == -2) {
      _st = tr('Superlink ตอบว่าใช้ไม่ได้ — รถคันนี้ต่อแบบ CAN (ใช้หน้าสแกนค่า Honda ปกติ) หรือเฟิร์มแวร์เก่า');
      _awake = false;
    } else if (n < 0) {
      _st = '${tr('ปลุกไม่สำเร็จ')} (n=$n)';
      _awake = false;
    } else {
      _awake = true;
      _st = n > 0 ? '${tr('กล่องตอบตอนเริ่ม')}: ${_hex(b)}' : tr('ปลุกแล้ว (ยังไม่มีคำตอบตอนเริ่ม — ลองอ่านตารางต่อได้)');
    }
    if (mounted) setState(() {});
    return _awake;
  }

  Future<(int, List<int>)> _read(int t) async {
    final c3 = widget.hub.c3;
    if (c3 == null) return (-9, const <int>[]);
    var r = await c3.hondaK(2, t);
    if (r.$1 == -3) {
      // หลุดจากโหมด Honda (เงียบเกิน 5 วิ) → ปลุกใหม่แล้วถามซ้ำ
      if (await _wake()) r = await c3.hondaK(2, t);
    }
    return r;
  }

  Future<void> _scan() async {
    final w = _why();
    if (w != null) return _snack(w);
    setState(() {
      _busy = true;
      _stop = false;
      _found.clear();
      _prog = 0;
    });
    if (!_awake && !await _wake()) {
      setState(() => _busy = false);
      return;
    }
    final last = _full ? 0xFF : 0x3F;
    var miss = 0;
    for (var t = 0; t <= last && !_stop; t++) {
      final (n, b) = await _read(t);
      if (!mounted) return;
      _prog = t;
      if (n > 0) {
        _found[t] = b;
        _addLog('T${_h2(t)} → ${_hex(b)}');
        miss = 0;
      } else {
        miss++;
      }
      if (n == -9 && miss >= 5) {
        _st = tr('Superlink ไม่ตอบ — หยุดสแกน');
        break;
      }
      setState(() {});
    }
    _addLog('scan done: ${_found.length} tables');
    setState(() {
      _busy = false;
      _prog = -1;
      if (!_st.startsWith('Superlink')) _st = '${tr('สแกนเสร็จ')}: ${_found.length} ${tr('ตารางที่ตอบ')}';
    });
  }

  Future<void> _watchLoop() async {
    if (_watch.isEmpty) return;
    final w = _why();
    if (w != null) return _snack(w);
    setState(() {
      _watching = true;
      _stop = false;
      _cur.clear();
      _min.clear();
      _max.clear();
      _chg.clear();
      _reads = 0;
      _wt0 = DateTime.now();
    });
    if (!_awake && !await _wake()) {
      setState(() => _watching = false);
      return;
    }
    while (_watching && !_stop && mounted) {
      for (final t in List.of(_watch)) {
        if (!_watching || !mounted) break;
        final (n, b) = await _read(t);
        if (n <= 0) continue;
        final p = _payload(t, b);
        final old = _cur[t];
        final now = DateTime.now();
        final ch = _chg[t] ?? List.filled(p.length, DateTime(2000));
        final mn = _min[t] ?? List.of(p), mx = _max[t] ?? List.of(p);
        for (var i = 0; i < p.length; i++) {
          if (i >= ch.length) ch.add(DateTime(2000));
          if (i >= mn.length) mn.add(p[i]);
          if (i >= mx.length) mx.add(p[i]);
          if (old != null && i < old.length && old[i] != p[i]) ch[i] = now;
          if (p[i] < mn[i]) mn[i] = p[i];
          if (p[i] > mx[i]) mx[i] = p[i];
        }
        _cur[t] = p;
        _chg[t] = ch;
        _min[t] = mn;
        _max[t] = mx;
        _reads++;
        if (mounted) setState(() {});
      }
    }
    if (mounted) setState(() => _watching = false);
  }

  String _report() {
    final b = StringBuffer();
    b.writeln('Didissnap · Honda K-Line scan · ${DateTime.now()}');
    b.writeln('wake: ${_kind == 0 ? 'honda 70/130' : 'fast 25/25'} · fw ${widget.hub.c3ota.fwVer}');
    b.writeln('');
    b.writeln('== tables that answered (${_found.length}) ==');
    for (final e in _found.entries) {
      b.writeln('T${_h2(e.key)}: ${_hex(e.value)}');
    }
    if (_cur.isNotEmpty) {
      b.writeln('');
      b.writeln('== watch (current / min / max) ==');
      for (final t in _cur.keys) {
        b.writeln('T${_h2(t)} now: ${_hex(_cur[t]!)}');
        b.writeln('T${_h2(t)} min: ${_hex(_min[t]!)}');
        b.writeln('T${_h2(t)} max: ${_hex(_max[t]!)}');
      }
    }
    b.writeln('');
    b.writeln('== log ==');
    for (final l in _log) {
      b.writeln(l);
    }
    return b.toString();
  }

  Future<void> _save() async {
    final txt = _report();
    await Clipboard.setData(ClipboardData(text: txt));
    final n = DateTime.now();
    String two(int x) => x.toString().padLeft(2, '0');
    final name = 'honda_kline_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}.txt';
    try {
      if (kDesktop) {
        final d = await DataLogger.dir();
        final f = File('${d.path}${Platform.pathSeparator}$name');
        await f.writeAsString(txt);
        _snack('${tr('คัดลอกแล้ว + บันทึกไฟล์')}: ${f.path}');
      } else {
        final d = await getTemporaryDirectory();
        final f = File('${d.path}/$name');
        await f.writeAsString(txt);
        final ok = await Native.saveToDownloads(f.path, name, 'text/plain');
        _snack(ok ? '${tr('คัดลอกแล้ว + บันทึกไว้ที่')} Download/$kDlFolder/$name' : tr('คัดลอกแล้ว (บันทึกไฟล์ไม่สำเร็จ)'));
      }
    } catch (e) {
      _snack('${tr('คัดลอกแล้ว')} · $e');
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 6), content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final why = _why();
    final running = _busy || _watching;
    return Scaffold(
      backgroundColor: Ui.bg,
      appBar: AppBar(
        backgroundColor: Ui.panel,
        title: const Text('สแกน Honda K-Line (ทดลอง)'),
        actions: [
          TextButton.icon(
              onPressed: _found.isEmpty && _log.isEmpty ? null : _save, icon: const Icon(Icons.save_alt), label: const Text('บันทึก / คัดลอกผล')),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Ui.panel, border: Border.all(color: Ui.border)),
          child: Text(
            'สำหรับ Honda รุ่น K-Line (เช่น Jazz GD) · คุยด้วยภาษา Honda เอง ได้ค่ามากกว่า OBD ปกติ\n'
            '1) ติดเครื่อง  2) กด สแกน (ไล่อ่านตาราง ~10–40 วิ)  3) ติ๊กตารางที่ตอบ แล้วกด เฝ้าดู  4) เร่งเครื่อง / เปิดแอร์ ดูว่าไบต์ไหนเปลี่ยน\n'
            '5) กด บันทึก / คัดลอกผล ส่งมาให้ช่วยจับคู่ค่า · ระหว่างนี้ค่า OBD ปกติจะหยุด ออกจากหน้านี้แล้วกลับมาเอง · อ่านอย่างเดียว ไม่เขียนกล่อง',
            style: TextStyle(color: Ui.text2, height: 1.5),
          ),
        ),
        if (why != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr(why), style: const TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.w700))),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SegmentedButton<int>(
            segments: const [ButtonSegment(value: 0, label: Text('ปลุกแบบ Honda')), ButtonSegment(value: 1, label: Text('ปลุกแบบ fast init'))],
            selected: {_kind},
            onSelectionChanged: running
                ? null
                : (v) => setState(() {
                      _kind = v.first;
                      _awake = false;
                    }),
          ),
          FilterChip(label: const Text('สแกนครบ 00–FF'), selected: _full, onSelected: running ? null : (v) => setState(() => _full = v)),
          FilledButton.icon(
              onPressed: running || why != null ? null : _scan, icon: const Icon(Icons.search), label: const Text('สแกน')),
          if (running)
            OutlinedButton.icon(
                onPressed: () => setState(() {
                      _stop = true;
                      _watching = false;
                    }),
                icon: const Icon(Icons.stop),
                label: const Text('หยุด')),
          FilledButton.tonalIcon(
              onPressed: running || why != null || _watch.isEmpty ? null : _watchLoop,
              icon: const Icon(Icons.visibility),
              label: Text('${tr('เฝ้าดู')} (${_watch.length})')),
        ]),
        if (_prog >= 0) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(value: (_prog + 1) / ((_full ? 0xFF : 0x3F) + 1)),
          Text('T${_h2(_prog)}', style: TextStyle(color: Ui.text3, fontSize: 12)),
        ],
        if (_st.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(_st, style: TextStyle(color: Ui.text))),
        const SizedBox(height: 10),
        if (_watching || _cur.isNotEmpty) _watchView(),
        Text('${tr('ตารางที่ตอบ')} (${_found.length}) — ${tr('ติ๊กเพื่อเฝ้าดู (สูงสุด 4)')}', style: TextStyle(fontWeight: FontWeight.w800, color: Ui.accent)),
        const SizedBox(height: 4),
        for (final e in _found.entries)
          CheckboxListTile(
            dense: true,
            value: _watch.contains(e.key),
            onChanged: running
                ? null
                : (v) => setState(() {
                      if (v == true) {
                        if (_watch.length < 4) _watch.add(e.key);
                      } else {
                        _watch.remove(e.key);
                      }
                    }),
            title: Text('T${_h2(e.key)}  ·  ${_payload(e.key, e.value).length} ${tr('ไบต์')}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: SelectableText(_hex(e.value), style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          ),
        if (_found.isEmpty && !running) Text(tr('ยังไม่มี — กด สแกน'), style: TextStyle(color: Ui.text3)),
        const Divider(height: 24),
        ExpansionTile(
          title: Text('${tr('บันทึกการคุย')} (${_log.length})'),
          children: [
            for (final l in _log.reversed.take(120))
              Align(alignment: Alignment.centerLeft, child: SelectableText(l, style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
          ],
        ),
      ]),
    );
  }

  Widget _watchView() {
    final now = DateTime.now();
    final secs = now.difference(_wt0).inMilliseconds / 1000;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: const Color(0xFF0E1012), border: Border.all(color: Ui.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${tr('เฝ้าดู')} · ${_reads} ${tr('ครั้ง')} · ${(secs > 0 ? _reads / secs : 0).toStringAsFixed(1)} ${tr('ครั้ง/วิ')} · ${tr('สีส้ม = เพิ่งเปลี่ยน · ช่องล่าง = ต่ำสุด–สูงสุด')}',
            style: TextStyle(color: Ui.text3, fontSize: 12)),
        const SizedBox(height: 6),
        for (final t in _cur.keys) ...[
          Text('T${_h2(t)}', style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
          Wrap(spacing: 4, runSpacing: 4, children: [
            for (var i = 0; i < _cur[t]!.length; i++)
              Builder(builder: (_) {
                final ago = now.difference(_chg[t]![i]).inMilliseconds;
                final hot = ago < 1500;
                final v = _cur[t]![i];
                return Container(
                  width: 58,
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  decoration: BoxDecoration(
                    color: hot ? const Color(0xFFFF7A1A).withValues(alpha: 1 - ago / 1500 * 0.7) : const Color(0xFF1A1D21),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Column(children: [
                    Text('[$i]', style: TextStyle(fontSize: 10, color: hot ? Colors.black : Ui.text3)),
                    Text('${_h2(v)} · $v',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, fontFamily: 'monospace', color: hot ? Colors.black : Ui.text)),
                    Text('${_min[t]![i]}–${_max[t]![i]}', style: TextStyle(fontSize: 10, color: hot ? Colors.black87 : Ui.text3)),
                  ]),
                );
              }),
          ]),
          const SizedBox(height: 8),
        ],
      ]),
    );
  }
}
