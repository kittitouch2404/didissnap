import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../data/app_log.dart';
import '../data/c3_source.dart';
import '../data/car_lamps.dart';
import '../data/hub.dart';
import '../data/mono.dart';
import '../data/native.dart';
import '../i18n.dart';
import '../settings.dart';
import 'lamp_strip.dart';
import 'paint_utils.dart';
import 'ui_theme.dart';

const kLampFw = '2026.12.30';
const _opendbc = 'https://github.com/commaai/opendbc';

/// ตั้งค่าไฟเลี้ยว / ไฟหน้า ของรถ (โหมดเซอร์วิส → ขั้นสูง)
class LampsPage extends StatefulWidget {
  const LampsPage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<LampsPage> createState() => _LampsPageState();
}

class _LampsPageState extends State<LampsPage> {
  Timer? _t;
  AppSettings get s => widget.hub.settings;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  /// เฟิร์มแวร์เก่ากว่าที่ต้องใช้ (รู้แน่ว่าเก่า = true)
  bool get _oldFw {
    final h = widget.hub;
    final fw = (h.c3pair.fw.isNotEmpty ? h.c3pair.fw : h.c3ota.fwVer).split(' ').where((x) => RegExp(r'^\d{4}\.\d{2}\.\d{2}').hasMatch(x)).join();
    return fw.isNotEmpty && fw.compareTo(kLampFw) < 0;
  }

  bool get _canCap => s.source == SourceType.c3 && widget.hub.c3 != null && !_oldFw;

  (String, Color) _status() {
    final h = widget.hub, l = h.lamps;
    if (s.lampCar.isEmpty) return ('ปิดอยู่ · เลือกแบบรถด้านล่างเพื่อเปิด', kGrey);
    if (s.source == SourceType.demo) return ('โหมดจำลอง: วนโชว์ทุกดวง', kAmber);
    if (s.source != SourceType.c3) return ('ใช้ได้เฉพาะตอนต่อผ่าน Superlink (ตัวอ่าน ELM327 ฟังเฟรมพวกนี้ไม่ได้)', kRed);
    if (h.c3?.isCan == null) return ('รอต่อรถ…', kAmber);
    if (h.c3?.isCan == false) return ('รถคันนี้คุยทาง K-Line ไม่มีข้อมูลไฟให้อ่าน (เช่น Jazz GD)', kRed);
    if (_oldFw) return ('ต้องอัปเดตเฟิร์มแวร์ Superlink เป็น $kLampFw ขึ้นไปก่อน', kRed);
    if (!l.enabled) return ('ยังไม่มีดวงไหนตั้งไว้ · กด "หา" ทีละดวง', kAmber);
    final fresh = l.pktAt != null && mono().difference(l.pktAt!).inSeconds < 5;
    if (!fresh) return ('รอ Superlink ส่งข้อมูลไฟ… (ถ้าเกิน 20 วิ ให้เช็กว่าเฟิร์มแวร์เป็น $kLampFw ขึ้นไป)', kAmber);
    final ids = {for (final b in l.bits.values) b.id};
    final seen = ids.where((i) => l.frames[i] != null && mono().difference(l.frames[i]!.$2).inSeconds < 3).length;
    if (seen == 0) return ('รถคันนี้ไม่ส่งเฟรมของแบบที่เลือก · ลอง "เช็กรถคันนี้" หรือกด "หา" เอง', kRed);
    return ('ได้ข้อมูลจากรถ $seen/${ids.length} เฟรม · ลองเปิดไฟทีละอย่างแล้วดูว่าตรงไหม', kGreen);
  }

  bool _busy = false;

  /// ดักฟัง 4 วิ แล้วดูว่ามี ID ของแบบไหน
  Future<void> _detect() async {
    final cap = _Cap(widget.hub);
    final ids = <int>{};
    if (!cap.start((fl) => ids.addAll([for (final f in fl) if (!f.ext) f.id]))) {
      _toast(tr('ต่อ Superlink ก่อน'));
      return;
    }
    setState(() => _busy = true);
    // เปิดโหมดฟังใช้เวลา ~1 วิ → นับ 4 วิ หลังได้เฟรมแรก (รอไม่เกิน 8 วิ)
    for (var i = 0; i < 80 && ids.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (ids.isNotEmpty) await Future<void>.delayed(const Duration(seconds: 4));
    cap.stop();
    if (!mounted) return;
    setState(() => _busy = false);
    AppLog.i('ไฟรถ: เห็น ${ids.length} ID · ${guessLampPreset(ids) ?? 'ไม่ตรงแบบไหน'}');
    if (ids.isEmpty) return _toast(tr('ไม่ได้ยินเฟรมจากรถเลย · บิดกุญแจ ON แล้วลองใหม่ (ช่อง OBD ของรถบางรุ่นไม่ปล่อยข้อมูลนี้ออกมา)'));
    final g = guessLampPreset(ids);
    if (g == null) return _toast('${tr('ไม่ตรงกับแบบที่มี · ใช้ "หาเอง" แทน')} (${ids.length} ID)');
    s.lampCar = g;
    _toast('${tr('รถคันนี้ตรงกับ')}: ${lampPreset(g)!.name}');
  }

  Future<void> _find(Lamp l) async {
    final b = await Navigator.of(context).push<LampBit>(MaterialPageRoute(builder: (_) => LampFindPage(hub: widget.hub, lamp: l)));
    if (b == null || !mounted) return;
    if (s.lampCar.isEmpty) s.lampCar = 'own';
    s.lampOwn = encodeLampOwn({...decodeLampOwn(s.lampOwn), l: b});
    AppLog.i('ไฟรถ: ${l.name} = ${b.encode()} (หาเอง)');
  }

  Widget _row(Lamp l) {
    final lp = widget.hub.lamps;
    final b = lp.bits[l];
    final own = decodeLampOwn(s.lampOwn).containsKey(l);
    final on = lp.on(l);
    final f = b == null ? null : lp.frames[b.id];
    final hide = s.lampHide;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        LampIcon(l, size: 32, on: on == true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(kLampName[l]!, style: TextStyle(fontWeight: FontWeight.w800, color: Ui.text)),
            Text(
                b == null
                    ? 'ยังไม่ได้ตั้ง'
                    : '${b.text}${own ? ' · ${tr('หาเอง')}' : ''}${f == null || on == null ? '' : ' · ${f.$1.map((x) => x.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ')}'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: Ui.text3)),
          ]),
        ),
        SizedBox(width: 74, child: Text(b == null ? '—' : on == null ? 'ไม่มีข้อมูล' : on ? 'ติด' : 'ดับ', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: on == true ? lampColor(l) : Ui.text3))),
        if (own)
          IconButton(
            tooltip: tr('ลบค่าที่หาเอง'),
            icon: const Icon(Icons.undo, size: 20),
            onPressed: () => s.lampOwn = encodeLampOwn(decodeLampOwn(s.lampOwn)..remove(l)),
          ),
        OutlinedButton(onPressed: _busy || !_canCap ? null : () => _find(l), child: const Text('หา')),
        Switch(value: !hide.contains(l.name), onChanged: b == null ? null : (v) => s.lampHide = v ? (hide..remove(l.name)) : (hide..add(l.name))),
      ]),
    );
  }

  Widget _chips<T>(String t, T v, List<(T, String)> items, void Function(T) on) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: 120, child: Text(t, style: TextStyle(color: Ui.text2))),
          for (final (k, n) in items) ChoiceChip(label: Text(n), selected: v == k, onSelected: (_) => on(k)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final (st, col) = _status();
    final h1 = TextStyle(fontWeight: FontWeight.w900, color: Ui.accent);
    return Scaffold(
      backgroundColor: Ui.bg,
      appBar: AppBar(backgroundColor: Ui.panel, title: const Text('ไฟเลี้ยว / ไฟหน้า ของรถ')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 24), children: [
        Row(children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
          const SizedBox(width: 10),
          Expanded(child: Text(st, style: TextStyle(color: Ui.text, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text('แบบรถ', style: h1)),
          OutlinedButton.icon(
            onPressed: !_canCap || _busy ? null : _detect,
            icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.search, size: 18),
            label: Text(_busy ? 'กำลังฟัง…' : 'เช็กรถคันนี้'),
          ),
        ]),
        for (final (k, n, note) in [('', 'ปิด', ''), for (final p in kLampPresets) (p.key, p.name, p.note)])
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(s.lampCar == k ? Icons.radio_button_checked : Icons.radio_button_off, color: s.lampCar == k ? Ui.accent : Ui.text3),
            title: Text(n, style: TextStyle(fontSize: 15, color: Ui.text)),
            subtitle: note.isEmpty ? null : Text(note, style: TextStyle(fontSize: 12, color: Ui.text3)),
            onTap: () => s.lampCar = k,
          ),
        if (s.lampCar.isNotEmpty) ...[
          const Divider(),
          Row(children: [Expanded(child: Text('แต่ละดวง', style: h1)), Text('สวิตช์ = โชว์บนจอ', style: TextStyle(fontSize: 12, color: Ui.text3))]),
          for (final l in Lamp.values) _row(l),
          const Divider(),
          Text('การแสดงผล', style: h1),
          _chips<int>('ตำแหน่งบนหน้าเกจ', s.lampPos, const [(0, 'บน'), (1, 'ล่าง')], (v) => s.lampPos = v),
          _chips<int>('ขนาด', s.lampSize, const [(0, 'เล็ก'), (1, 'กลาง'), (2, 'ใหญ่')], (v) => s.lampSize = v),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('ลูกศรไฟเลี้ยวใหญ่ที่ขอบจอ'),
            value: s.lampBig,
            onChanged: (v) => s.lampBig = v,
          ),
        ],
        const Divider(),
        Text('ฟังอย่างเดียว ไม่ส่งคำสั่งไปควบคุมไฟ · ไฟเลี้ยวบนจอกะพริบเอง ไม่ได้ตรงจังหวะหลอดจริง · ใช้ดูประกอบ อย่าใช้แทนไฟเตือนบนหน้าปัดรถ (หลอดขาดก็ยังขึ้นว่าติดได้)',
            style: TextStyle(fontSize: 12, color: Ui.text3)),
        InkWell(
          onTap: () => Native.openUrl(_opendbc),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('ตำแหน่งบิต: opendbc © Comma.ai, Inc. (MIT License) · github.com/commaai/opendbc', style: TextStyle(fontSize: 11.5, color: Ui.text3)),
          ),
        ),
      ]),
    );
  }
}

/// ยืมโหมดดักฟังของ Superlink (ฟังอย่างเดียว · ระหว่างนี้หยุดอ่านค่ารถ)
class _Cap {
  _Cap(this.hub);
  final DataHub hub;
  Timer? _keep;
  void Function(int, int, List<CapFrame>)? _cb, _old;

  bool start(void Function(List<CapFrame>) on) {
    if (!(hub.c3?.capture(2, 0) ?? false)) return false;
    _old = C3Source.onCap;
    C3Source.onCap = _cb = (_, __, f) => on(f);
    _keep = Timer.periodic(const Duration(milliseconds: 1500), (_) => hub.c3?.capture(2, 0));
    return true;
  }

  void stop() {
    if (_cb == null) return;
    _keep?.cancel();
    hub.c3?.capture(0, 0);
    if (C3Source.onCap == _cb) C3Source.onCap = _old;
    _cb = null;
  }
}

/// (คำสั่งตอน "ปิด", คำสั่งตอน "เปิด")
(String, String) lampSteps(Lamp l) => switch (l) {
      Lamp.left => ('ก้านไฟเลี้ยวอยู่ตรงกลาง (ไม่เปิด)', 'เปิดไฟเลี้ยวซ้ายค้างไว้'),
      Lamp.right => ('ก้านไฟเลี้ยวอยู่ตรงกลาง (ไม่เปิด)', 'เปิดไฟเลี้ยวขวาค้างไว้'),
      Lamp.park => ('ปิดไฟหน้าทั้งหมด', 'บิดไปที่ไฟหรี่'),
      Lamp.low => ('บิดไปที่ไฟหรี่', 'บิดไปที่ไฟต่ำ'),
      Lamp.high => ('เปิดไฟต่ำ', 'ดันก้านเปิดไฟสูงค้างไว้'),
      Lamp.hand => ('ปลดเบรกมือ (เหยียบเบรกไว้)', 'ดึงเบรกมือ'),
      Lamp.reverse => ('อยู่เกียร์ว่าง / P', 'เหยียบเบรกแล้วเข้าเกียร์ถอย (เครื่องดับ กุญแจ ON)'),
      Lamp.door => ('ปิดประตูคนขับ', 'เปิดประตูคนขับ'),
    };

/// หาบิตของดวงเดียว: ปิด → เปิด → ปิด → เปิด → ปิด
class LampFindPage extends StatefulWidget {
  const LampFindPage({super.key, required this.hub, required this.lamp});
  final DataHub hub;
  final Lamp lamp;
  @override
  State<LampFindPage> createState() => _LampFindPageState();
}

class _LampFindPageState extends State<LampFindPage> {
  static const _n = 5;
  late final _Cap _cap = _Cap(widget.hub);
  LampFinder _f = LampFinder();
  int _step = 0; // ช่วงที่กำลังจะเก็บ
  bool _sampling = false, _ok = false;
  DateTime? _rx;
  Timer? _ui;
  List<LampCand>? _res;

  @override
  void initState() {
    super.initState();
    _ok = _cap.start((fl) {
      _rx = mono();
      for (final f in fl) {
        if (!f.ext) _f.add(f.id, f.data);
      }
    });
    _ui = Timer.periodic(const Duration(milliseconds: 300), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ui?.cancel();
    _cap.stop();
    super.dispose();
  }

  Future<void> _sample() async {
    setState(() => _sampling = true);
    _f.begin();
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    _f.settled();
    await Future<void>.delayed(const Duration(milliseconds: 2800));
    _f.end();
    if (!mounted) return;
    setState(() {
      _sampling = false;
      _step++;
      if (_step >= _n) {
        _res = _f.result(prefer: lampPreset(widget.hub.settings.lampCar)?.bits[widget.lamp]);
        AppLog.i('ไฟรถ: หา ${widget.lamp.name} · ${_f.idCount} ID · เจอ ${_res!.length} บิต');
      }
    });
  }

  void _again() => setState(() {
        _f = LampFinder();
        _step = 0;
        _res = null;
      });

  @override
  Widget build(BuildContext context) {
    final (off, on) = lampSteps(widget.lamp);
    final alive = _rx != null && mono().difference(_rx!).inSeconds < 3;
    final res = _res;
    final Widget body;
    if (!_ok) {
      body = Center(child: Text('ต่อ Superlink ก่อน', style: TextStyle(color: Ui.text)));
    } else if (res != null) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(res.isEmpty ? 'ไม่เจอบิตที่เปลี่ยนตามสวิตช์' : 'เจอ ${res.length} ตัวเลือก · แตะตัวบนสุดก่อน แล้วดูว่าติด / ดับตรงไหม',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Ui.text)),
        const SizedBox(height: 6),
        if (res.isEmpty)
          Text('อาจกดก่อนเปลี่ยนสวิตช์เสร็จ ให้ลองใหม่อีกรอบ · ถ้าไม่เจอซ้ำ ๆ แปลว่าช่อง OBD ของรถคันนี้ไม่ปล่อยข้อมูลดวงนี้ออกมา', style: TextStyle(color: Ui.text3)),
        Expanded(
          child: ListView(children: [
            for (final c in res.take(12))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: LampIcon(widget.lamp, size: 28),
                title: Text(c.bit.text, style: TextStyle(color: Ui.text)),
                subtitle: Text(c.blink ? 'กะพริบตามหลอดไฟ' : 'ติดค้างตามสวิตช์', style: TextStyle(color: Ui.text3, fontSize: 12)),
                trailing: const Icon(Icons.check_circle_outline),
                onTap: () => Navigator.pop(context, c.bit),
              ),
          ]),
        ),
        OutlinedButton(onPressed: _again, child: const Text('ทำใหม่')),
      ]);
    } else {
      final isOn = _step.isOdd;
      body = Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('ขั้นที่ ${_step + 1} / $_n', style: TextStyle(color: Ui.text3)),
        const SizedBox(height: 10),
        LampIcon(widget.lamp, size: 84, on: isOn),
        const SizedBox(height: 14),
        Text(isOn ? on : off, textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Ui.text)),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _sampling || !alive ? null : _sample,
          style: FilledButton.styleFrom(minimumSize: const Size(260, 56)),
          child: Text(_sampling ? 'กำลังเก็บข้อมูล อย่าเพิ่งขยับสวิตช์…' : 'ทำแล้ว เก็บข้อมูล'),
        ),
        const SizedBox(height: 14),
        Text(alive ? 'ได้ยินรถ ${_f.idCount} ID' : 'กำลังเปิดโหมดฟัง… (บิดกุญแจ ON)', style: TextStyle(color: alive ? kGreen : kAmber)),
      ]);
    }
    return Scaffold(
      backgroundColor: Ui.bg,
      appBar: AppBar(backgroundColor: Ui.panel, title: Text('${tr('หา')} ${tr(kLampName[widget.lamp]!)}')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Expanded(child: SizedBox(width: double.infinity, child: body)),
          Text('ทำตอนจอดนิ่ง ดับเครื่อง กุญแจ ON · ระหว่างนี้หยุดอ่านค่ารถ ออกจากหน้านี้แล้วต่อเอง', style: TextStyle(fontSize: 12, color: Ui.text3)),
        ]),
      ),
    );
  }
}
