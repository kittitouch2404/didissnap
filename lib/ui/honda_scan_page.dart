// หน้าสแกนค่า Honda (คอม): สแกนรถครั้งเดียว → รู้ว่าอ่านค่าอะไรได้บ้าง → ติ๊กเลือก (สูงสุด 24 ค่า)
//  ค่าที่เลือก = ช่อง HONDA 1..24 ใช้ได้ทุกหน้า (Live data · กราฟ · ตาราง · บันทึก log · MultiLog · แจ้งเตือน)
//  Superlink ถามแค่ "ก้อน" ที่จำเป็น (1 ก้อน = หลายสิบค่า) · อ่านอย่างเดียว ไม่เขียนลงกล่อง
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/honda_db.dart';
import '../data/hub.dart';
import '../settings.dart';
import 'honda_k_page.dart';
import 'fold_side.dart';
import 'ui_theme.dart';

class HondaScanPage extends StatefulWidget {
  const HondaScanPage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<HondaScanPage> createState() => _HondaScanPageState();
}

String _l(String th, String en) => langEn.value ? en : th;

String _when(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int x) => x.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

class _HondaScanPageState extends State<HondaScanPage> {
  Timer? _t;
  String _q = '';
  int? _did; // กรองตามก้อน
  bool _onlyOk = true;
  bool _onlySel = false;
  AppSettings get s => widget.hub.settings;

  @override
  void initState() {
    super.initState();
    HondaDb.load().then((_) {
      if (mounted) setState(_restore);
    });
    _t = Timer.periodic(const Duration(milliseconds: 300), (_) {
      if (mounted) setState(() {});
    });
  }

  /// ผลสแกนครั้งก่อน (จำไว้ในเครื่อง)
  void _restore() {
    if (HondaLive.scan.value.isNotEmpty || s.hondaScan.isEmpty) return;
    try {
      final m = jsonDecode(s.hondaScan) as Map<String, dynamic>;
      HondaLive.scan.value = {for (final e in m.entries) int.parse(e.key, radix: 16): ((e.value as num).toInt(), null)};
    } catch (_) {}
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _scan() async {
    // เฟิร์มแวร์ Superlink เก่ากว่า 2026.12.04a ยังไม่มีคำสั่งสแกนก้อน → บอกให้อัปเดตก่อน (ไม่ต้องรอสแกนเปล่า)
    final fw = widget.hub.c3ota.fwVer.trim().split(' ').last;
    if (!HondaLive.demo && s.source == SourceType.c3 && fw.isNotEmpty && RegExp(r'^\d{4}\.\d{2}\.\d{2}').hasMatch(fw) && fw.compareTo('2026.12.04a') < 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(_l('เฟิร์มแวร์ Superlink ตอนนี้ $fw ยังสแกนไม่ได้ — อัปเดตเป็น 2026.12.04a ขึ้นไปก่อน (MENU → อัปเดต / log → เฟิร์มแวร์ Superlink)',
              'Superlink firmware $fw cannot scan yet — update to 2026.12.04a or newer first (MENU → Update / log → Superlink firmware)'))));
      return;
    }
    try {
      // ยังไม่ได้ตั้งกล่อง = หาเองก่อน (ลอง 18DA10F1 / 11 / 0E)
      if (s.hondaAddr.isEmpty) {
        final a = await HondaLive.detectEcu(widget.hub.rawHdr);
        if (a == null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(_l('หากล่องเครื่องไม่เจอ — เช็กว่าเครื่องติด / ต่อ Superlink / เป็นรถ CAN (Jazz GD เป็น K-Line ใช้ไม่ได้) · ลองสแกนด้วย 18DA10F1',
                  'Engine ECU not found — check engine running / Superlink connected / CAN car (Jazz GD is K-Line) · trying 18DA10F1'))));
        }
      }
      await HondaLive.runScan();
      var ok = HondaLive.scan.value.values.where((v) => v.$1 > 0).length;
      var moved = '';
      if (ok == 0) {
        // กล่องที่เลือกไม่ตอบ → ลองหากล่องเองที่ 10 / 11 / 0E แล้วสแกนใหม่ที่กล่องที่เจอ
        final before = s.hondaAddr;
        final a = await HondaLive.detectEcu(widget.hub.rawHdr);
        if (a != null && a != before) {
          await HondaLive.runScan();
          ok = HondaLive.scan.value.values.where((v) => v.$1 > 0).length;
          moved = _l(' (18DA${before.isEmpty ? '10' : before}F1 ไม่ตอบ → เจอที่ 18DA${a}F1 ${HondaLive.ecuNote[a] ?? ''})',
              ' (18DA${before.isEmpty ? '10' : before}F1 silent → found 18DA${a}F1 ${HondaLive.ecuNote[a] ?? ''})');
        }
      }
      final cur = s.hondaAddr.isEmpty ? '10' : s.hondaAddr;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(ok == 0
                ? _l('กล่อง 18DA${cur}F1 ไม่ตอบ และหาที่ 10 / 11 / 0E ก็ไม่เจอ — เช็กว่าเครื่องติด / เป็นรถ Honda CAN (Jazz GD เป็น K-Line ใช้ไม่ได้)',
                    'ECU 18DA${cur}F1 did not answer and nothing found at 10 / 11 / 0E — check engine running / Honda CAN car (Jazz GD is K-Line)')
                : _l('สแกนเสร็จ: กล่อง 18DA${cur}F1 ตอบ $ok ก้อน$moved', 'Scan done: ECU 18DA${cur}F1 answered $ok blocks$moved'))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(duration: const Duration(seconds: 8), content: Text('$e'.replaceFirst('Exception: ', ''))));
      }
    }
  }

  void _toggle(String key, bool on) {
    final l = [...s.hondaSel];
    if (on) {
      if (l.contains(key)) return;
      if (l.length >= AppSettings.nHonda) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_l('เลือกได้สูงสุด ${AppSettings.nHonda} ค่า', 'Up to ${AppSettings.nHonda} values'))));
        return;
      }
      l.add(key);
    } else {
      l.remove(key);
    }
    s.hondaSel = l;
    setState(() {});
  }

  void _preset() {
    final sc = HondaLive.scan.value;
    final l = [...s.hondaSel];
    for (final k in kHondaPreset) {
      if (l.length >= AppSettings.nHonda) break;
      if (l.contains(k)) continue;
      final h = HondaDb.byKey[k];
      if (h == null) continue;
      // สแกนแล้ว: ใส่เฉพาะก้อนที่รถตอบ
      if (sc.isNotEmpty && (sc[h.did]?.$1 ?? -1) <= 0) continue;
      l.add(k);
    }
    s.hondaSel = l;
    setState(() {});
  }

  /// ตั้งชื่อเอง (ขึ้นทุกหน้า: เกจ · กราฟ · log viewer) · ค้นด้วยชื่อนี้ได้
  Future<void> _rename(HSig h, String key) async {
    final c = TextEditingController(text: s.hondaName(key) ?? '');
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_l('ตั้งชื่อค่า', 'Rename value')),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${h.parts.isEmpty ? _l('คำนวณ', 'calculated') : hex4(h.did)} · ${h.sym}', style: TextStyle(fontSize: 12, color: Ui.text3)),
            Text('${_l('ชื่อเดิม', 'Original')}: ${h.baseLabel}', style: TextStyle(fontSize: 12.5, color: Ui.text2)),
            const SizedBox(height: 10),
            TextField(
              controller: c,
              autofocus: true,
              maxLength: 32,
              decoration: InputDecoration(border: const OutlineInputBorder(), hintText: h.baseLabel, labelText: _l('ชื่อใหม่', 'New name')),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(_l('ใช้ชื่อเดิม', 'Use original'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_l('ยกเลิก', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(_l('บันทึก', 'Save'))),
        ],
      ),
    );
    c.dispose();
    if (r == null || !mounted) return;
    s.setHondaName(key, r);
    setState(() {});
  }

  /// ค่าตอนนี้: สดจากการถามวน ไม่งั้นจากคำตอบตอนสแกน
  String _now(HSig h) {
    final key = h.parts.isEmpty ? 'CALC:${h.sym}' : h.key;
    final t = HondaLive.text(key);
    if (t != null) return t;
    var v = HondaLive.value(key);
    if (v == null && h.parts.isNotEmpty) {
      final r = HondaLive.scan.value[h.did]?.$2;
      if (r != null) {
        final dv = h.decode(r);
        if (dv?.$2 != null) return dv!.$2!;
        v = dv?.$1;
      }
    }
    if (v == null || v.isNaN) return '-';
    return '${v.toStringAsFixed(h.dec)}${h.unit.isEmpty ? '' : ' ${h.unit}'}';
  }

  Widget _didChip(int did, (int, Uint8List?)? r) {
    final n = r?.$1;
    final String txt;
    final Color col;
    if (n == null) {
      txt = _l('ยังไม่สแกน', 'not scanned');
      col = Ui.text3;
    } else if (n > 0) {
      txt = _l('$n ไบต์ · ${HondaDb.ofDid(did).length} ค่า', '$n bytes · ${HondaDb.ofDid(did).length} values');
      col = const Color(0xFF34C759);
    } else if (n == -3) {
      txt = _l('ปฏิเสธ', 'rejected');
      col = const Color(0xFFFF8A00);
    } else {
      txt = _l('ไม่ตอบ', 'no answer');
      col = Ui.text3;
    }
    final sel = _did == did;
    return InkWell(
      onTap: () => setState(() => _did = sel ? null : did),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        color: sel ? Ui.sel : null,
        child: Row(children: [
          Text(hex4(did), style: TextStyle(fontFamily: 'RobotoMono', fontWeight: FontWeight.w800, color: Ui.text)),
          const SizedBox(width: 10),
          Expanded(child: Text(txt, style: TextStyle(fontSize: 12.5, color: col))),
          if (HondaLive.neededDids(s).contains(did)) Icon(Icons.sync, size: 16, color: Ui.accent),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sc = HondaLive.scan.value;
    final sel = s.hondaSel;
    final scanned = sc.isNotEmpty;
    final dids = HondaDb.dids.keys.toList()..sort();
    final q = _q.trim().toLowerCase();
    final sigs = [
      for (final h in HondaDb.sigs)
        if ((_did == null || h.did == _did) &&
            (!_onlyOk || !scanned || (sc[h.did]?.$1 ?? -1) > 0) &&
            (!_onlySel || sel.contains(h.key)) &&
            (q.isEmpty || hondaMatch(h, q)))
          h,
    ];
    // ค่าคำนวณ (Injector Duty · Boost) อยู่บนสุด
    for (final ck in const ['CALC:BOOST', 'CALC:DUTY']) {
      final d = HondaDb.byKey[ck];
      if (d == null || !(_did == null || _did == 0x2610)) continue;
      if (q.isNotEmpty && !hondaMatch(d, q)) continue;
      if (_onlyOk && scanned && (sc[0x2610]?.$1 ?? -1) <= 0) continue;
      if (!_onlySel || sel.contains(ck)) sigs.insert(0, d);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('สแกนค่า Honda (อ่านจากกล่องโดยตรง)'),
        actions: [
          // รถ K-Line (Jazz GD ฯลฯ): สแกนด้วยภาษา Honda K-Line (ทดลอง)
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HondaKPage(hub: widget.hub))),
            icon: const Icon(Icons.cable, size: 18),
            label: const Text('รถ K-Line'),
          ),
          const SizedBox(width: 8),
          // กล่องเครื่อง: Auto scan ตอนกดสแกน (ถ้ายังไม่ได้ตั้ง) หรือเลือกเอง
          const Text('ECU ', style: TextStyle(fontSize: 13)),
          DropdownButton<String>(
            value: s.hondaAddr,
            underline: const SizedBox(),
            items: [
              for (final a in HondaLive.ecuAddrs) DropdownMenuItem(value: a, child: Text('18DA${a}F1 (${HondaLive.ecuNote[a]})')),
              const DropdownMenuItem(value: '', child: Text('Auto scan')),
            ],
            onChanged: (v) => setState(() => s.hondaAddr = v ?? ''),
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: tr('ยิ่งถี่ ค่า Honda ยิ่งไว แต่ค่า OBD หลัก (รอบ / ความเร็ว) จะช้าลงบ้าง'),
            child: Row(children: [
              const Text('ถามก้อนทุก ', style: TextStyle(fontSize: 13)),
              DropdownButton<int>(
                value: const [0, 50, 100, 200, 400].contains(s.hondaGap) ? s.hondaGap : 0,
                underline: const SizedBox(),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('ถี่สุด (แนะนำ)')),
                  DropdownMenuItem(value: 50, child: Text('50 ms')),
                  DropdownMenuItem(value: 100, child: Text('100 ms')),
                  DropdownMenuItem(value: 200, child: Text('200 ms')),
                  DropdownMenuItem(value: 400, child: Text('400 ms')),
                ],
                onChanged: (v) => setState(() => s.hondaGap = v ?? 0),
              ),
            ]),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // ---- ซ้าย: ปุ่มสแกน + ก้อนข้อมูล (พับได้)
              FoldSide(
                s: widget.hub.settings,
                id: 'hscan',
                label: 'ก้อนข้อมูล',
                width: 290,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: ValueListenableBuilder<bool>(
                      valueListenable: HondaLive.scanning,
                      builder: (_, busy, __) => FilledButton.icon(
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                        icon: busy
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
                            : const Icon(Icons.manage_search),
                        label: Text(busy ? _l('กำลังสแกน ${sc.length} / ${dids.length}', 'Scanning ${sc.length} / ${dids.length}') : (scanned ? 'สแกนใหม่' : 'สแกนรถ')),
                        onPressed: busy ? null : _scan,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: Text(
                        _l('เครื่องติด · ต่อ Superlink · ใช้เวลาไม่กี่วินาที · อ่านอย่างเดียว\n'
                            'กล่อง ${s.hondaAddr.isEmpty ? 'หาเองตอนกดสแกน (Auto scan)' : '18DA${s.hondaAddr}F1 (${HondaLive.ecuNote[s.hondaAddr] ?? ''})'}',
                            'Engine running · Superlink connected · takes a few seconds · read-only\n'
                            'ECU ${s.hondaAddr.isEmpty ? 'found automatically when scanning' : '18DA${s.hondaAddr}F1 (${HondaLive.ecuNote[s.hondaAddr] ?? ''})'}'),
                        style: TextStyle(fontSize: 12, color: Ui.text3)),
                  ),
                  if (scanned && s.hondaScanAt > 0)
                    Container(
                      margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF22B455).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF22B455)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.save_outlined, size: 18, color: Color(0xFF7CE3A0)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                              _l('บันทึกผลสแกนไว้แล้ว · ${_when(s.hondaScanAt)} · กล่อง 18DA${s.hondaScanAddr}F1\nไม่ต้องสแกนใหม่ (สแกนใหม่เมื่อเปลี่ยนรถ / อัปเดตกล่อง)',
                                  'Scan saved · ${_when(s.hondaScanAt)} · ECU 18DA${s.hondaScanAddr}F1\nNo need to scan again (rescan after changing car / ECU update)'),
                              style: const TextStyle(fontSize: 11.5, color: Color(0xFF7CE3A0))),
                        ),
                      ]),
                    ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Text(
                        scanned
                            ? _l('ก้อนที่ตอบ ${sc.values.where((v) => v.$1 > 0).length} / ${dids.length} (คลิก = ดูเฉพาะก้อนนั้น)',
                                'Blocks answered ${sc.values.where((v) => v.$1 > 0).length} / ${dids.length} (click = that block only)')
                            : _l('ก้อนข้อมูลของกล่องเครื่อง (${dids.length})', 'Engine ECU data blocks (${dids.length})'),
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Ui.text2)),
                  ),
                  Expanded(
                    child: ListView(children: [
                      for (final did in dids)
                        if (!scanned || !_onlyOk || (sc[did]?.$1 ?? -1) > 0) _didChip(did, sc[did]),
                    ]),
                  ),
                ]),
              ),
              const VerticalDivider(width: 1),
              // ---- ขวา: ค่าทั้งหมด
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                    child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      SizedBox(
                        width: 260,
                        child: TextField(
                          decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search, size: 20), hintText: _l('ค้นชื่อ เช่น knock, แคม, บูส, แรงดันน้ำมัน', 'Search, e.g. knock, cam, boost, fuel pressure')),
                          onChanged: (v) => setState(() => _q = v),
                        ),
                      ),
                      FilterChip(
                        label: const Text('เฉพาะก้อนที่รถตอบ'),
                        selected: _onlyOk,
                        onSelected: (v) => setState(() => _onlyOk = v),
                      ),
                      FilterChip(
                        label: Text(_l('ที่เลือก (${sel.length}/${AppSettings.nHonda})', 'Selected (${sel.length}/${AppSettings.nHonda})')),
                        selected: _onlySel,
                        onSelected: (v) => setState(() => _onlySel = v),
                      ),
                      OutlinedButton.icon(icon: const Icon(Icons.auto_awesome, size: 18), label: const Text('ใส่ชุดแนะนำ (จูน)'), onPressed: _preset),
                      TextButton(onPressed: sel.isEmpty ? null : () => setState(() => s.hondaSel = []), child: const Text('ล้างที่เลือก')),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                    child: Text(
                        _l('ติ๊ก = ใช้ค่านี้ (ช่อง HONDA 1-${AppSettings.nHonda}) · ชื่อซ้ำกันหลายตัว = รุ่นต่างกันใช้คนละแบบ ดูตัวที่ค่าสมเหตุสมผล · '
                            'ถามวนเฉพาะก้อนที่มีค่าถูกเลือก (ตอนนี้ ${HondaLive.neededDids(s).length} ก้อน)',
                            'Tick = use it (slots HONDA 1-${AppSettings.nHonda}) · duplicate names = different models, pick the one that looks right · '
                            'only blocks with ticked values are polled (now ${HondaLive.neededDids(s).length})'),
                        style: TextStyle(fontSize: 12, color: Ui.text3)),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: !HondaDb.loaded
                        ? const Center(child: CircularProgressIndicator())
                        : ListView.builder(
                            itemCount: sigs.length,
                            itemBuilder: (_, i) {
                              final h = sigs[i];
                              final key = h.parts.isEmpty ? 'CALC:${h.sym}' : h.key;
                              final on = sel.contains(key);
                              return Container(
                                color: i.isEven ? Ui.stripe.withValues(alpha: 0.5) : null,
                                child: CheckboxListTile(
                                  dense: true,
                                  value: on,
                                  onChanged: (v) => _toggle(key, v ?? false),
                                  controlAffinity: ListTileControlAffinity.leading,
                                  title: Row(children: [
                                    Expanded(
                                      child: Text(h.label,
                                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                                    ),
                                    IconButton(
                                      tooltip: _l('ตั้งชื่อเอง', 'Rename'),
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(s.hondaName(key) != null ? Icons.edit : Icons.edit_outlined,
                                          size: 18, color: s.hondaName(key) != null ? Ui.accent : Ui.text3),
                                      onPressed: () => _rename(h, key),
                                    ),
                                    SizedBox(
                                      width: 150,
                                      child: Text(_now(h),
                                          textAlign: TextAlign.right,
                                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, fontFamily: Ui.numFont, color: Ui.accent)),
                                    ),
                                  ]),
                                  subtitle: Text(
                                      '${h.parts.isEmpty ? _l('คำนวณ', 'calculated') : hex4(h.did)} · ${h.sym}${s.hondaName(key) != null ? ' · ${h.baseLabel}' : ''}${h.desc.isNotEmpty && !h.label.contains(h.desc) ? ' · ${h.desc}' : ''}${on ? ' · ${_l('ช่อง', 'slot')} HONDA ${sel.indexOf(key) + 1}' : ''}',
                                      style: TextStyle(fontSize: 11.5, color: Ui.text3)),
                                ),
                              );
                            },
                          ),
                  ),
                ]),
              ),
            ]),
    );
  }
}
