import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart' show Clipboard, ClipboardData, HardwareKeyboard, KeyDownEvent, KeyRepeatEvent, KeyEvent, LogicalKeyboardKey;
import '../i18n.dart';

import '../data/honda_db.dart' show HondaLive;
import '../data/hub.dart';
import '../data/services.dart';
import '../settings.dart';
import '../platform_info.dart' show kDesktop, kToyota;
import 'metric_colors.dart';
import 'graph_style.dart';
import 'styled_tile.dart';
import 'ui_theme.dart';

/// หน้า Live data (Windows) — รายการค่าทางซ้าย: Pin = โชว์เป็นช่องตัวเลขใหญ่ · ✓ = โชว์ในตาราง Value / Min / Avg / Max
class LiveDataPage extends StatefulWidget {
  const LiveDataPage({super.key, required this.hub});
  final DataHub hub;

  @override
  State<LiveDataPage> createState() => _LiveDataPageState();
}

class _Stat {
  double lo = double.infinity, hi = -double.infinity, sum = 0;
  int n = 0;
  void add(double v) {
    lo = math.min(lo, v);
    hi = math.max(hi, v);
    sum += v;
    n++;
  }
}

class _LiveDataPageState extends State<LiveDataPage> {
  Timer? _t;
  final Map<int, _Stat> _st = {};

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 40), (_) => _tick());   // ~25 ครั้ง/วิ ตัวเลขไม่หน่วง
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  double? _v(int i) {
    final h = widget.hub;
    if (h.state != LinkState.connected) return null;
    final x = gVal(kGMetrics[i], h.data, h.settings); // หน่วยที่ตั้งไว้
    return x == null || x.isNaN ? null : x;
  }

  void _tick() {
    for (var i = 0; i < kGMetrics.length; i++) {
      final x = _v(i);
      if (x != null) (_st[i] ??= _Stat()).add(x);
    }
    if (mounted) setState(() {});
  }

  /// สีตัวหนังสือ/ตัวเลขหน้านี้: เริ่มต้นสีขาว · คลิกขวาตั้งเองได้
  Color _tc(int i, AppSettings s) {
    final c = s.liveColors[kGMetrics[i].name];
    return c == null ? Ui.text : Color(c);
  }

  /// สีเส้นกราฟ: สีที่ตั้งเองในหน้านี้ ไม่งั้นใช้สีประจำค่า (เส้นแยกกันออก)
  Color _lc(int i, AppSettings s) {
    final c = s.liveColors[kGMetrics[i].name];
    return c == null ? metricColor(i, s) : Color(c);
  }

  Future<void> _pick(int i) async {
    final s = widget.hub.settings;
    final v = await pickColorDialog(context, 'สี ${_name(i)}', _tc(i, s).toARGB32(), 'สีขาว (เริ่มต้น)');
    if (v == null) return;
    s.setLiveColor(kGMetrics[i].name, v == -1 ? null : v);
  }

  /// คลิกขวาที่ช่อง (สไตล์เดิม): เปลี่ยนค่า · เลือกสี · เอาออก
  Future<void> _plainMenu(String n, int i, Offset at) async {
    final s = widget.hub.settings;
    final v = await showMenu<int>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx + 1, at.dy + 1),
      items: const [
        PopupMenuItem(value: 0, child: Text('เปลี่ยนค่า (Parameter)…')),
        PopupMenuItem(value: 3, child: Text('เปลี่ยนชื่อที่แสดง…')),
        PopupMenuItem(value: 1, child: Text('เลือกสีตัวเลข…')),
        PopupMenuDivider(),
        PopupMenuItem(value: 2, child: Text('เอาช่องนี้ออก')),
      ],
    );
    if (v == 0) _change(n, at);
    if (v == 1) _pick(i);
    if (v == 2) s.setLive(n, pin: false);
    if (v == 3) _rename(n, i);
  }

  /// เลือกค่าใหม่ให้ช่องนี้ (รายการโชว์ค่าสดทุกตัว) · เลือกแล้วช่องเปลี่ยนทันที
  Future<void> _change(String n, Offset at) async {
    final s = widget.hub.settings;
    final pins = s.livePins;
    final ix = [
      for (var i = 0; i < kGMetrics.length; i++)
        if (metricOn(kGMetrics[i], s) || kGMetrics[i].name == n) i,
    ];
    final size = MediaQuery.of(context).size;
    final sel = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, size.width - at.dx, size.height - at.dy),
      constraints: const BoxConstraints(minWidth: 300, maxWidth: 360, maxHeight: 520),
      items: [
        for (final i in ix)
          PopupMenuItem<String>(
            value: kGMetrics[i].name,
            height: 36,
            child: Row(children: [
              Icon(kGMetrics[i].name == n ? Icons.radio_button_checked : (pins.contains(kGMetrics[i].name) ? Icons.push_pin_outlined : Icons.radio_button_unchecked),
                  size: 16, color: kGMetrics[i].name == n ? Ui.accent : Ui.text3),
              const SizedBox(width: 8),
              Expanded(child: Text(_name(i), overflow: TextOverflow.ellipsis)),
              _LiveVal(() => '${_f(_v(i), i)} ${_unit(i)}'),
            ]),
          ),
      ],
    );
    if (sel != null) s.replaceLivePin(n, sel);
  }

  /// กราฟ: ค่าที่ติ๊ก "กราฟ" · ใช้งานแบบหน้า Timeplot (หยุด · เลื่อน · ซูม · เคอร์เซอร์)
  Widget _graph(AppSettings s) {
    final ix = [
      for (final n in s.liveGraph)
        if (kGMetrics.indexWhere((m) => m.name == n) case final i when i >= 0) i,
    ];
    return LiveGraph(
      hub: widget.hub,
      ix: ix,
      lineColor: (i) => _lc(i, s),
      textColor: (i) => _tc(i, s),
      name: _name,
      fmt: _f,
    );
  }

  // ---- พรีเซ็ต (เปลี่ยนรถตอนจูน): เก็บค่าที่ปัก / ตาราง / กราฟ / สี / สไตล์ช่อง (+ กล่อง ECU)
  Widget _presetMenu(AppSettings s) {
    final ps = s.livePresets, cur = s.livePresetCur;
    final names = ps.keys.toList()..sort();
    return PopupMenuButton<String>(
      constraints: const BoxConstraints(minWidth: 240, maxWidth: 420),
      tooltip: tr('พรีเซ็ต (เปลี่ยนรถ)'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.bookmarks_outlined, size: 20, color: Ui.text2),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(cur.isEmpty || !ps.containsKey(cur) ? 'พรีเซ็ต' : cur,
                overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: Ui.text2, fontWeight: FontWeight.w700)),
          ),
          Icon(Icons.arrow_drop_down, color: Ui.text2),
        ]),
      ),
      itemBuilder: (_) => [
        if (names.isEmpty) const PopupMenuItem(enabled: false, child: Text('ยังไม่มีพรีเซ็ต')),
        for (final n in names)
          CheckedPopupMenuItem(
            value: 'a:$n',
            checked: n == cur,
            child: Text(ps[n]!['ecuKind'] is int ? '$n  ·  ${_ecuName(ps[n]!['ecuKind'] as int)}' : n, overflow: TextOverflow.ellipsis),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'new', child: Text('บันทึกเป็นพรีเซ็ตใหม่...')),
        if (ps.containsKey(cur)) PopupMenuItem(value: 'over', child: Text('${tr('บันทึกทับ')} "$cur"', overflow: TextOverflow.ellipsis)),
        if (names.isNotEmpty) const PopupMenuItem(value: 'manage', child: Text('เปลี่ยนชื่อ / ลบพรีเซ็ต...')),
        const PopupMenuDivider(),
        if (names.isNotEmpty) const PopupMenuItem(value: 'copy', child: Text('คัดลอกพรีเซ็ตทั้งหมด (ไปเครื่องอื่น)')),
        const PopupMenuItem(value: 'paste', child: Text('วางพรีเซ็ตจากคลิปบอร์ด')),
      ],
      onSelected: (v) async {
        if (v.startsWith('a:')) {
          final n = v.substring(2);
          final p = ps[n];
          if (p == null) return;
          s.applyLive(p);
          s.livePresetCur = n;
          // ผลสแกน Honda ของรถคันนั้น (ไว้เลือกก้อนที่ตอบ) → ใช้แทนของคันเดิม
          if (p['honda'] is Map) {
            try {
              final m = s.hondaScan.isEmpty ? const <String, dynamic>{} : jsonDecode(s.hondaScan) as Map<String, dynamic>;
              HondaLive.scan.value = {for (final e in m.entries) int.parse(e.key, radix: 16): ((e.value as num).toInt(), null)};
            } catch (_) {}
          }
          _st.clear();
          setState(() {});
          _snack('${tr('ใช้พรีเซ็ต')} "$n"');
        } else if (v == 'new') {
          await _saveNew(s);
        } else if (v == 'over') {
          final had = ps[cur]?['ecuKind'] is int;
          s.setLivePreset(cur, s.liveSnapshot(ecu: had));
          _snack('${tr('บันทึกทับแล้ว')} "$cur"');
        } else if (v == 'manage') {
          await _manage(s);
        } else if (v == 'copy') {
          await Clipboard.setData(ClipboardData(text: jsonEncode({'didi_live_presets': ps})));
          _snack(tr('คัดลอกแล้ว — ไปวางในเมนูพรีเซ็ตของเครื่องอื่น'));
        } else if (v == 'paste') {
          final t = (await Clipboard.getData('text/plain'))?.text ?? '';
          var n = 0;
          try {
            final m = jsonDecode(t);
            final x = m is Map ? m['didi_live_presets'] : null;
            if (x is Map) {
              for (final e in x.entries) {
                if (e.value is Map) {
                  s.setLivePreset('${e.key}', Map<String, dynamic>.from(e.value as Map));
                  n++;
                }
              }
            }
          } catch (_) {}
          _snack(n > 0 ? '${tr('เพิ่มพรีเซ็ตแล้ว')} $n' : tr('คลิปบอร์ดไม่มีพรีเซ็ต'));
        }
      },
    );
  }

  /// คอม: ลากช่องด้วยเมาส์ไปวางบนช่องอื่น = ย้ายตำแหน่ง (ลากไปข้างหน้า = วางหลังช่องนั้น · ลากถอยหลัง = วางหน้าช่องนั้น)
  /// เมนูกดค้างของช่องเล็ก / แถวรายการ — ใช้เมนูเดียวกับช่องใหญ่ตามโหมดสไตล์ที่ตั้งไว้
  void _tileMenuAt(AppSettings s, String n, int i, Offset pos) {
    if (s.tileStyleOn) {
      tileMenu(context, pos, s, kGMetrics[i].name, _name(i), () => _pick(i),
          onRemove: () => s.setLive(n, pin: false), onChange: () => _change(n, pos), onRename: () => _rename(n, i));
    } else {
      _plainMenu(n, i, pos);
    }
  }

  /// ช่องเล็กมีชื่อกำกับ (row=false) หรือแถวรายการ ชื่อซ้าย ค่าขวา (row=true)
  Widget _compactTile(AppSettings s, int i, double w, {required bool row}) {
    final c = _tc(i, s);
    final num = TextStyle(fontSize: row ? 20 : 22, fontWeight: FontWeight.w800, fontFamily: Ui.numFont ?? 'monospace', color: c, height: 1.05);
    final unit = Text(_unit(i), maxLines: 1, overflow: TextOverflow.clip, style: TextStyle(fontSize: 11, color: Ui.text3));
    if (row) {
      return Container(
        width: w,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: Ui.tile, border: Border(left: BorderSide(color: c, width: 3))),
        child: Row(children: [
          Expanded(
            child: Text(_name(i), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: Ui.text2, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 6),
          FittedBox(child: Text(_f(_v(i), i), style: num)),
          const SizedBox(width: 4),
          SizedBox(width: 34, child: unit),
        ]),
      );
    }
    return Container(
      width: w,
      height: 56,
      padding: const EdgeInsets.fromLTRB(7, 4, 7, 3),
      decoration: BoxDecoration(color: Ui.tile, border: Border(top: BorderSide(color: c, width: 2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_name(i), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: Ui.text2, fontWeight: FontWeight.w700)),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Align(alignment: Alignment.bottomLeft, child: FittedBox(child: Text(_f(_v(i), i), style: num))),
            ),
            const SizedBox(width: 3),
            Padding(padding: const EdgeInsets.only(bottom: 2), child: unit),
          ]),
        ),
      ]),
    );
  }

  Widget _dnd(AppSettings s, String n, double w, Widget tile) {
    if (!kDesktop) return tile;
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != n,
      onAcceptWithDetails: (d) => s.moveLivePin(d.data, n),
      builder: (context, cand, _) => Draggable<String>(
        data: n,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: Material(
          color: Colors.transparent,
          child: Transform.translate(
            offset: Offset(-w / 2, -30),
            child: Opacity(opacity: 0.85, child: SizedBox(width: w, child: IgnorePointer(child: tile))),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.25, child: tile),
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: Container(
            foregroundDecoration: cand.isNotEmpty ? BoxDecoration(border: Border.all(color: const Color(0xFFFFD200), width: 2)) : null,
            child: tile,
          ),
        ),
      ),
    );
  }

  /// true = ติ๊กครบทุกค่าที่เห็น · false = ไม่มีเลย · null = บางค่า
  static bool? _allState(List<int> shown, List<String> cur) {
    if (shown.isEmpty) return false;
    final n = shown.where((i) => cur.contains(kGMetrics[i].name)).length;
    return n == 0 ? false : n == shown.length ? true : null;
  }

  Widget _grpHdr(String t, bool? open, VoidCallback? onTap) => Material(
        color: Ui.tile,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Ui.border))),
            child: Row(children: [
              if (open != null) Icon(open ? Icons.expand_more : Icons.chevron_right, size: 18, color: Ui.text2),
              if (open != null) const SizedBox(width: 4),
              Expanded(child: Text(t, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Ui.text2))),
            ]),
          ),
        ),
      );

  static String _ecuName(int k) =>
      const ['OBD', 'Link', 'MaxxECU', 'FuelTech', 'Auto', 'Haltech', 'MoTeC'][k.clamp(0, 6)];

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), duration: const Duration(seconds: 2)));
  }

  Future<void> _saveNew(AppSettings s) async {
    final c = TextEditingController();
    var ecu = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('บันทึกพรีเซ็ต'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: c,
                autofocus: true,
                decoration: InputDecoration(labelText: tr('ชื่อ (เช่น Civic FD K20 · EG Link)'), border: const OutlineInputBorder()),
                onSubmitted: (_) => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 8),
              const Text('เก็บ: ค่าที่ปัก · ตาราง · กราฟ · สี · สไตล์ช่อง · ช่วงกราฟ', style: TextStyle(fontSize: 12)),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: ecu,
                onChanged: (v) => set(() => ecu = v == true),
                title: Text('${tr('รวมการตั้ง "กล่อง ECU" ด้วย')} (${_ecuName(s.ecuKind)})'),
                subtitle: const Text('เลือกพรีเซ็ตแล้วสลับกล่อง ECU ให้เอง (Link / MaxxECU / OBD ฯลฯ)'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('บันทึก')),
          ],
        ),
      ),
    );
    final n = c.text.trim();
    if (ok != true || n.isEmpty) return;
    s.setLivePreset(n, s.liveSnapshot(ecu: ecu));
    s.livePresetCur = n;
    _snack('${tr('บันทึกพรีเซ็ตแล้ว')} "$n"');
  }

  Future<void> _manage(AppSettings s) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final names = s.livePresets.keys.toList()..sort();
        return AlertDialog(
          title: const Text('พรีเซ็ต'),
          content: SizedBox(
            width: 420,
            child: ListView(shrinkWrap: true, children: [
              for (final n in names)
                ListTile(
                  dense: true,
                  title: Text(n),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: tr('เปลี่ยนชื่อ'),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () async {
                        final c = TextEditingController(text: n);
                        final ok = await showDialog<bool>(
                          context: ctx,
                          builder: (c2) => AlertDialog(
                            title: const Text('เปลี่ยนชื่อ'),
                            content: TextField(controller: c, autofocus: true, onSubmitted: (_) => Navigator.pop(c2, true)),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('ยกเลิก')),
                              FilledButton(onPressed: () => Navigator.pop(c2, true), child: const Text('ตกลง')),
                            ],
                          ),
                        );
                        final nn = c.text.trim();
                        if (ok != true || nn.isEmpty || nn == n) return;
                        final p = s.livePresets[n];
                        if (p == null) return;
                        s.setLivePreset(nn, p);
                        s.setLivePreset(n, null);
                        if (s.livePresetCur == n) s.livePresetCur = nn;
                        set(() {});
                      },
                    ),
                    IconButton(
                      tooltip: tr('ลบ'),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () {
                        s.setLivePreset(n, null);
                        if (s.livePresetCur == n) s.livePresetCur = '';
                        set(() {});
                      },
                    ),
                  ]),
                ),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด'))],
        );
      }),
    );
    if (mounted) setState(() {});
  }

  String _name(int i) {
    final c = widget.hub.settings.liveLabel(kGMetrics[i].name);
    return c.isNotEmpty ? c : gInfo(kGMetrics[i], widget.hub.settings).$1;
  }

  /// เปลี่ยนชื่อที่แสดงของค่านี้ (ว่าง = กลับเป็นชื่อเดิม)
  Future<void> _rename(String n, int i) async {
    final s = widget.hub.settings;
    final c = TextEditingController(text: s.liveLabel(n));
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${tr('เปลี่ยนชื่อที่แสดง')} · ${gInfoBase(kGMetrics[i], s).$1}'),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: c,
            autofocus: true,
            maxLength: 40,
            decoration: InputDecoration(hintText: gInfoBase(kGMetrics[i], s).$1, helperText: tr('ปล่อยว่าง = ใช้ชื่อเดิม')),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('บันทึก')),
        ],
      ),
    );
    if (r != null) s.setLiveLabel(n, r);
  }
  String _unit(int i) => gInfo(kGMetrics[i], widget.hub.settings).$2;
  String _f(double? v, int i) => v == null || !v.isFinite ? '-' : v.toStringAsFixed(gDec(kGMetrics[i], widget.hub.settings));

  @override
  Widget build(BuildContext context) {
    final s = widget.hub.settings;
    final pins = s.livePins, rows = s.liveRows;
    final all = [
      for (var i = 0; i < kGMetrics.length; i++)
        // ค่าที่ปัก / ติ๊ก / อยู่ในกราฟ โชว์ในรายการเสมอ (แม้ยังไม่มีค่า เช่น HONDA 21 ที่ยังไม่ได้ตั้ง) จะได้ติ๊กออกได้
        if (metricOn(kGMetrics[i], s) || pins.contains(kGMetrics[i].name) || rows.contains(kGMetrics[i].name) || s.liveGraph.contains(kGMetrics[i].name)) i,
    ];
    // ค่า OBD II ทั่วไป (พับได้ · พับแล้วเหลือแค่ค่าที่ปัก / ติ๊ก / อยู่ในกราฟ) แล้วตามด้วยค่า Honda / Custom / ECU
    bool isObd(int i) {
      final m = kGMetrics[i];
      return m.custom == null && m.honda == null && m.name != 'WB AFR' && !kEcuSlot.containsKey(m.name);
    }
    final obd = [for (final i in all) if (isObd(i)) i];
    final other = [for (final i in all) if (!isObd(i)) i];
    bool used(int i) {
      final n = kGMetrics[i].name;
      return pins.contains(n) || rows.contains(n) || s.liveGraph.contains(n);
    }
    final shown = [for (final i in obd) if (s.liveObdOpen || used(i)) i, ...other];
    final firstOther = other.isEmpty ? -1 : other.first;
    final conn = widget.hub.state == LinkState.connected;
    // แอนดรอยด์ (Didislivelog): เว้นขอบบนให้ไฟสถานะ / ปุ่มเมนูที่ลอยอยู่ · จอแคบ = แถบเลือกค่า / ตารางแคบลง
    final narrow = !kDesktop && MediaQuery.sizeOf(context).width < 1100;
    final hz = widget.hub.rateHz;
    final page = Container(
      color: Ui.bg,
      padding: EdgeInsets.only(top: kDesktop ? 0 : 40),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ---- เลือกค่า (พับเก็บได้ → เหลือแถบแคบ คลิกเพื่อเปิด)
        if (!s.liveSideOpen)
          Material(
            color: Ui.tile,
            child: InkWell(
              onTap: () => setState(() => s.liveSideOpen = true),
              child: Tooltip(
                message: tr('เปิดแถบเลือกค่า'),
                child: SizedBox(
                  width: 26,
                  child: Column(children: [
                    const SizedBox(height: 8),
                    Icon(Icons.chevron_right, size: 20, color: Ui.text2),
                    const SizedBox(height: 10),
                    RotatedBox(
                      quarterTurns: 1,
                      child: Text('Parameter', style: TextStyle(fontSize: 12, color: Ui.text3)),
                    ),
                  ]),
                ),
              ),
            ),
          )
        else
        SizedBox(
          width: narrow ? 230 : 300,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              color: Ui.tile,
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: Row(children: [
                SizedBox(width: 36, child: Text('Pin', style: TextStyle(fontSize: 12, color: Ui.text3))),
                SizedBox(width: 36, child: Text('✓', style: TextStyle(fontSize: 12, color: Ui.text3))),
                SizedBox(width: 36, child: Text('กราฟ', style: TextStyle(fontSize: 11, color: Ui.text3))),
                Text('Parameter', style: TextStyle(fontSize: 12, color: Ui.text3)),
                const Spacer(),
                InkWell(
                  onTap: () => setState(() => s.liveSideOpen = false),
                  child: Tooltip(
                    message: tr('พับแถบเก็บ'),
                    child: Icon(Icons.chevron_left, size: 20, color: Ui.text2),
                  ),
                ),
              ]),
            ),
            // เลือกทั้งหมด / ไม่เลือกเลย ต่อคอลัมน์ (มีผลกับค่าที่เห็นในรายการตอนนี้)
            Container(
              color: Ui.tile,
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
              child: Row(children: [
                for (final (key, cur) in [('livePins', pins), ('liveRows', rows), ('liveGraph', s.liveGraph)])
                  SizedBox(
                    width: 36,
                    child: Tooltip(
                      message: tr('เลือกทั้งหมด / ไม่เลือกเลย'),
                      child: Checkbox(
                        visualDensity: VisualDensity.compact,
                        tristate: true,
                        value: _allState(shown, cur),
                        onChanged: (_) => s.setLiveAll(key, [for (final i in shown) kGMetrics[i].name], _allState(shown, cur) != true),
                      ),
                    ),
                  ),
                Expanded(
                  child: Text('ทั้งหมด (ค่าที่เห็น)', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Ui.text3)),
                ),
              ]),
            ),
            Expanded(
              child: ListView(children: [
                _grpHdr(
                  '${tr('ค่า OBD II ทั่วไป')} (${obd.length})${s.liveObdOpen ? '' : ' · ${tr('โชว์เฉพาะที่เลือก')}'}',
                  s.liveObdOpen,
                  () => setState(() => s.liveObdOpen = !s.liveObdOpen),
                ),
                for (final i in shown) ...[
                  if (i == firstOther) _grpHdr(tr(kToyota ? 'ค่า Custom / ECU' : 'ค่า Honda / Custom / ECU'), null, null),
                  Container(
                    height: 30,
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Ui.border))),
                    child: Row(children: [
                      SizedBox(
                        width: 36,
                        child: Checkbox(
                          visualDensity: VisualDensity.compact,
                          value: pins.contains(kGMetrics[i].name),
                          onChanged: (v) => s.setLive(kGMetrics[i].name, pin: v == true),
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: Checkbox(
                          visualDensity: VisualDensity.compact,
                          value: rows.contains(kGMetrics[i].name),
                          onChanged: (v) => s.setLive(kGMetrics[i].name, row: v == true),
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: Checkbox(
                          visualDensity: VisualDensity.compact,
                          value: s.liveGraph.contains(kGMetrics[i].name),
                          onChanged: (v) => s.setLiveGraph(kGMetrics[i].name, v == true),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onSecondaryTap: () => _pick(i),
                          onLongPress: () => _pick(i),
                          child: Row(children: [
                            InkWell(
                              onTap: () => _pick(i),
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(color: _tc(i, s), shape: BoxShape.circle, border: Border.all(color: Ui.text3)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_name(i), style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
                          ]),
                        ),
                      ),
                    ]),
                  ),
                ],
              ]),
            ),
          ]),
        ),
        VerticalDivider(width: 1, color: Ui.border),
        // ---- ช่องใหญ่ (กลาง) · ตาราง Min/Avg/Max (ขวา พับได้) · กราฟ (ล่างสุด พับได้)
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
          child: ListView(padding: const EdgeInsets.all(10), children: [
            Row(children: [
              Text(conn ? 'Live Data' : 'Live Data · ยังไม่ได้ต่อรถ',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Ui.text2)),
              const Spacer(),
              _presetMenu(s),
              PopupMenuButton<int>(
                constraints: const BoxConstraints(maxWidth: 520),
                tooltip: tr('สีตัวเลข'),
                icon: Icon(Icons.palette_outlined, color: Ui.text2),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 2, child: Text('คืนค่าเป็นสีขาวทั้งหมด')),
                  const PopupMenuDivider(),
                  CheckedPopupMenuItem(value: 10, checked: s.tileStyleOn, child: const Text('ใช้สไตล์ช่องแบบใหม่ (คลิกขวาที่ช่อง = เลือกแบบ)')),
                  const PopupMenuItem(enabled: false, height: 26, child: Text('ขนาดช่อง', style: TextStyle(fontSize: 12))),
                  for (final (k, t) in const [(0, 'ใหญ่ (เดิม)'), (1, 'กลาง · เห็น min/max'), (2, 'เล็ก มีชื่อกำกับ'), (3, 'แถวรายการ ชื่อซ้าย ค่าขวา')])
                    CheckedPopupMenuItem(value: 40 + k, checked: s.liveTileSize == k, child: Text(t)),
                  const PopupMenuItem(enabled: false, height: 26, child: Text('ขนาดตัวเลข (ช่องใหญ่)', style: TextStyle(fontSize: 12))),
                  for (final (k, t) in const [(0, 'เล็ก'), (1, 'ปกติ'), (2, 'ใหญ่')])
                    CheckedPopupMenuItem(value: 20 + k, checked: s.tileNumSize == k, child: Text(t)),
                  const PopupMenuItem(enabled: false, height: 26, child: Text('ฟอนต์ตัวเลข', style: TextStyle(fontSize: 12))),
                  for (final (k, t) in const [(0, 'หนา'), (1, 'ตัวเลขดิจิทัล'), (2, 'บาง')])
                    CheckedPopupMenuItem(value: 30 + k, checked: s.tileNumFont == k, child: Text(t)),
                ],
                onSelected: (v) {
                  if (v == 2) s.resetLiveColors();
                  if (v == 10) s.tileStyleOn = !s.tileStyleOn;
                  if (v >= 20 && v < 23) s.tileNumSize = v - 20;
                  if (v >= 30 && v < 33) s.tileNumFont = v - 30;
                  if (v >= 40 && v < 44) s.liveTileSize = v - 40;
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('รีเซ็ต Min / Max'),
                onPressed: () => setState(_st.clear),
              ),
            ]),
            const SizedBox(height: 6),
            if (pins.isNotEmpty)
              LayoutBuilder(builder: (context, box) {
                // ขนาดช่อง: ใหญ่ (เดิม) / กลาง / เล็กมีชื่อ / แถวรายการ — ให้จอโทรศัพท์เห็นได้หลายค่าในจอเดียว
                final ts = s.liveTileSize.clamp(0, 3);
                final minW = [narrow ? 200.0 : 260.0, narrow ? 150.0 : 190.0, narrow ? 112.0 : 140.0, narrow ? 190.0 : 240.0][ts];
                final gap = ts >= 2 ? 4.0 : 8.0;
                final cols = math.max(1, ((box.maxWidth + gap) / (minW + gap)).floor());
                final w = (box.maxWidth - (cols - 1) * gap) / cols;
                return Wrap(spacing: gap, runSpacing: gap, children: [
                  for (final n in pins)
                    if (kGMetrics.indexWhere((m) => m.name == n) case final i when i >= 0)
                      _dnd(s, n, w, ts >= 2
                        ? GestureDetector(
                          onSecondaryTapDown: (d) => _tileMenuAt(s, n, i, d.globalPosition),
                          onLongPressStart: (d) => _tileMenuAt(s, n, i, d.globalPosition),
                          child: _compactTile(s, i, w, row: ts == 3),
                        )
                        : s.tileStyleOn
                        ? GestureDetector(
                          onSecondaryTapDown: (d) => tileMenu(context, d.globalPosition, s, kGMetrics[i].name, _name(i), () => _pick(i),
                              onRemove: () => s.setLive(n, pin: false), onChange: () => _change(n, d.globalPosition), onRename: () => _rename(n, i)),
                          onLongPressStart: (d) => tileMenu(context, d.globalPosition, s, kGMetrics[i].name, _name(i), () => _pick(i),
                              onRemove: () => s.setLive(n, pin: false), onChange: () => _change(n, d.globalPosition), onRename: () => _rename(n, i)),
                          child: StyledTile(
                            s: s,
                            name: kGMetrics[i].name,
                            label: _name(i),
                            unit: _unit(i),
                            value: _v(i),
                            text: _f(_v(i), i),
                            color: _tc(i, s),
                            lo: gInfo(kGMetrics[i], s).$3,
                            hi: gInfo(kGMetrics[i], s).$4,
                            minMax: '▼ ${_f(_st[i]?.lo, i)}  ▲ ${_f(_st[i]?.hi, i)}',
                            history: ts == 1 ? null : widget.hub.history.v[i],
                            width: w,
                            height: ts == 1 ? 92 : 140,
                          ),
                        )
                      : GestureDetector(
                        onSecondaryTapDown: (d) => _plainMenu(n, i, d.globalPosition),
                        onLongPressStart: (d) => _plainMenu(n, i, d.globalPosition),
                        child: Container(
                        width: w,
                        height: ts == 1 ? 92 : 140,
                        padding: ts == 1 ? const EdgeInsets.fromLTRB(8, 6, 8, 4) : const EdgeInsets.fromLTRB(12, 10, 12, 8),
                        decoration: BoxDecoration(
                          color: Ui.tile,
                          border: Border(left: BorderSide(color: _tc(i, s), width: 4)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_name(i), style: TextStyle(fontSize: 13, color: _tc(i, s), fontWeight: FontWeight.w700)),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                child: Text(_f(_v(i), i),
                                    style: TextStyle(fontSize: 52, fontWeight: FontWeight.w900, fontFamily: Ui.numFont ?? 'monospace', color: _tc(i, s))),
                              ),
                            ),
                          ),
                          Row(children: [
                            Text(_unit(i), style: TextStyle(fontSize: 12, color: Ui.text3)),
                            const Spacer(),
                            Flexible(
                              child: Text('▼ ${_f(_st[i]?.lo, i)}  ▲ ${_f(_st[i]?.hi, i)}',
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Ui.text3)),
                            ),
                          ]),
                        ]),
                      ),
                      )),
                ]);
              }),
            const SizedBox(height: 8),
            if (pins.isEmpty && rows.isEmpty)
              Padding(
                padding: EdgeInsets.all(24),
                child: Text('ติ๊ก Pin = ช่องตัวเลขใหญ่ · ติ๊ก ✓ = แสดงในตาราง (ทางซ้าย)', style: TextStyle(color: Ui.text3)),
              ),
          ]),
          ),
          if (rows.isNotEmpty) ...[
            VerticalDivider(width: 1, color: Ui.border),
            if (s.liveTableOpen)
              SizedBox(
                width: narrow ? 300 : 380,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _bar('Parameter · Min / Avg / Max', Icons.chevron_right, 'พับตารางเก็บ', () => setState(() => s.liveTableOpen = false)),
                  Expanded(child: SingleChildScrollView(child: _table(s, rows))),
                ]),
              )
            else
              _vbar('ตาราง Min / Max', () => setState(() => s.liveTableOpen = true)),
          ],
          ]),
          ),
          if (s.liveGraph.isNotEmpty) ...[
            Divider(height: 1, color: Ui.border),
            if (s.liveGraphOpen) ...[
              _bar('กราฟ', Icons.expand_more, 'พับกราฟเก็บ', () => setState(() => s.liveGraphOpen = false)),
              Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 6), child: _graph(s)),
            ] else
              _bar('กราฟ', Icons.expand_less, 'เปิดกราฟ', () => setState(() => s.liveGraphOpen = true), whole: true),
          ],
          ]),
        ),
      ]),
    );
    // อัตราการได้ค่าจากรถ (ครั้ง/วินาที) มุมขวาล่าง · เขียว ≥ 15 · เหลือง ≥ 6 · แดง ต่ำกว่า
    return Stack(children: [
      Positioned.fill(child: page),
      if (conn)
        Positioned(
          right: 10,
          bottom: 6,
          child: IgnorePointer(
            child: Text('${hz.toStringAsFixed(0)} ${tr('ครั้ง/วิ')}',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: hz >= 15 ? const Color(0xFF3DDC84) : hz >= 6 ? const Color(0xFFFFC53D) : const Color(0xFFFF5252))),
          ),
        ),
    ]);
  }

  /// หัวแผงพับได้ · whole = ทั้งแถบกดได้ (ตอนพับอยู่)
  Widget _bar(String title, IconData ic, String tip, VoidCallback onTap, {bool whole = false}) {
    final row = Container(
      color: Ui.head,
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(children: [
        Expanded(child: Text(title, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Ui.headText))),
        Tooltip(message: tr(tip), child: InkWell(onTap: onTap, child: Icon(ic, size: 20, color: Ui.headText))),
      ]),
    );
    return whole ? InkWell(onTap: onTap, child: row) : row;
  }

  /// แถบแนวตั้งตอนพับตารางขวา · คลิกเพื่อเปิด
  Widget _vbar(String title, VoidCallback onTap) => Material(
        color: Ui.head,
        child: InkWell(
          onTap: onTap,
          child: Tooltip(
            message: tr('คลิกเพื่อเปิด'),
            child: SizedBox(
              width: 26,
              child: Column(children: [
                const SizedBox(height: 6),
                Icon(Icons.chevron_left, size: 20, color: Ui.headText),
                const SizedBox(height: 8),
                RotatedBox(quarterTurns: 1, child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Ui.headText))),
              ]),
            ),
          ),
        ),
      );

  /// ตาราง Parameter / Value / Min / Avg / Max (ค่าที่ติ๊ก ✓)
  Widget _table(AppSettings s, List<String> rows) => Table(
                    columnWidths: const {0: FlexColumnWidth(2.2), 1: FlexColumnWidth(1.2), 2: FlexColumnWidth(1), 3: FlexColumnWidth(1), 4: FlexColumnWidth(1)},
                    children: [
                      TableRow(
                        decoration: BoxDecoration(color: Ui.tile),
                        children: [
                          for (final h in const ['Parameter', 'Value', 'Min', 'Avg', 'Max'])
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              child: Text(h, style: TextStyle(fontSize: 12.5, color: Ui.text3)),
                            ),
                        ],
                      ),
                      for (final (k, n) in rows.indexed)
                        if (kGMetrics.indexWhere((m) => m.name == n) case final i when i >= 0)
                          TableRow(
                            decoration: BoxDecoration(color: k.isEven ? Ui.tile : Ui.stripe),
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                child: Row(children: [
                                  Container(width: 8, height: 8, decoration: BoxDecoration(color: _tc(i, s), shape: BoxShape.circle)),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text('${_name(i)}${_unit(i).isEmpty ? '' : ' (${_unit(i)})'}',
                                        style: TextStyle(fontSize: 13, color: _tc(i, s))),
                                  ),
                                ]),
                              ),
                              for (final t in [
                                _f(_v(i), i),
                                _f(_st[i]?.lo, i),
                                _st[i] == null ? '-' : _f(_st[i]!.sum / _st[i]!.n, i),
                                _f(_st[i]?.hi, i),
                              ])
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                  child: Text(t, style: TextStyle(fontSize: 13, color: _tc(i, s))),
                                ),
                            ],
                          ),
                    ],
                  );
}


/// กราฟหน้า Live data: สดตามเวลา · หยุดได้ · ลากเลื่อนย้อนหลัง · ลูกกลิ้ง/ปุ่ม ซูม · ชี้ = ดูค่า · คลิก = ปักเคอร์เซอร์
class LiveGraph extends StatefulWidget {
  const LiveGraph({super.key, required this.hub, required this.ix, required this.lineColor, required this.textColor, required this.name, required this.fmt, this.height = 170});
  final double height;
  final DataHub hub;
  final List<int> ix;
  final Color Function(int) lineColor, textColor;
  final String Function(int) name;
  final String Function(double?, int) fmt;

  @override
  State<LiveGraph> createState() => LiveGraphState();
}

class LiveGraphState extends State<LiveGraph> {
  /// กราฟที่ปักเส้นเหลืองอยู่ → ปุ่ม ← → ใช้เลื่อนเส้น (หน้าปัดไม่เปลี่ยนหน้า)
  static final Set<LiveGraphState> _all = {};
  static bool get capturing => _all.any((g) => g.mounted && g._pin && g._cur != null);

  @override
  void initState() {
    super.initState();
    _all.add(this);
    HardwareKeyboard.instance.addHandler(_key);
    widget.hub.settings.addListener(_onSet);
  }

  void _onSet() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _all.remove(this);
    HardwareKeyboard.instance.removeHandler(_key);
    widget.hub.settings.removeListener(_onSet);
    super.dispose();
  }

  // ← → = เลื่อนเส้นเหลืองทีละจุด (Shift = 10) · เส้นหยุดที่ขอบกราฟ · กราฟอยู่นิ่ง
  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return false;
    if (!mounted || !_pin || _cur == null || ModalRoute.of(context)?.isCurrent != true) return false;
    final k = e.logicalKey;
    if (k != LogicalKeyboardKey.arrowLeft && k != LogicalKeyboardKey.arrowRight) return false;
    final step = (HardwareKeyboard.instance.isShiftPressed ? 10 : 1) * (k == LogicalKeyboardKey.arrowLeft ? -1 : 1);
    final lo = math.max(0, (_e - _n).ceil()), hi = math.min(_len - 1, _e.floor() - 1);
    setState(() => _cur = (_cur! + step).clamp(lo, math.max(lo, hi)));
    return true;
  }

  bool _pause = false;
  List<List<double>>? _snap; // ข้อมูลตอนกดหยุด
  double _end = 0; // ดัชนี (จุด) ปลายขวาของช่วงที่ดู ตอนหยุด
  int? _cur; // ดัชนีเคอร์เซอร์
  bool _pin = false;

  AppSettings get _s => widget.hub.settings;
  int get _n => (_s.liveGraphSec * History.hz).clamp(20, History.keep);
  List<List<double>> get _data => _pause ? (_snap ?? widget.hub.history.v) : widget.hub.history.v;
  int get _len => _data.isEmpty ? 0 : _data[0].length;

  void _freeze() {
    if (_pause) return;
    _snap = [for (final l in widget.hub.history.v) List<double>.from(l)];
    _end = _len.toDouble();
    _pause = true;
  }

  void _resume() => setState(() {
        _pause = false;
        _snap = null;
        _cur = null;
        _pin = false;
      });

  double get _e => _pause ? _end : _len.toDouble();

  void _zoom(double f, [double? at]) {
    final n0 = _n.toDouble();
    final n1 = (n0 * f).clamp(5.0 * History.hz, History.keep.toDouble());
    if (_pause && at != null) {
      // ซูมรอบจุดที่ชี้
      final frac = (_e - at) / n0;
      _end = (at + frac * n1).clamp(math.min(n1, _len.toDouble()), _len.toDouble());
    }
    _s.liveGraphSec = (n1 / History.hz).round();
    setState(() {});
  }

  void _pan(double dPts) {
    _freeze();
    setState(() => _end = (_end - dPts).clamp(math.min(_n.toDouble(), _len.toDouble()), _len.toDouble()));
  }

  String _ago(double pts) {
    final s = (_len - pts) / History.hz;
    return s <= 0.05 ? 'ตอนนี้' : '-${s.toStringAsFixed(1)} วิ';
  }

  @override
  Widget build(BuildContext context) {
    final ix = widget.ix;
    final data = _data;
    final cur = _cur;
    String val(int i) {
      if (cur != null && cur >= 0 && cur < data[i].length) {
        final v = data[i][cur];
        return widget.fmt(v.isNaN ? null : v, i);
      }
      final l = data[i];
      return widget.fmt(l.isEmpty || l.last.isNaN ? null : l.last, i);
    }

    Widget btn(IconData ic, String tip, VoidCallback on, {Color? c}) => IconButton(
          tooltip: tr(tip),
          visualDensity: VisualDensity.compact,
          icon: Icon(ic, size: 20, color: c ?? Ui.text2),
          onPressed: on,
        );
    return Container(
      decoration: BoxDecoration(color: Ui.panel, border: Border.all(color: Ui.border)),
      padding: const EdgeInsets.fromLTRB(10, 4, 6, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Wrap(spacing: 14, runSpacing: 2, children: [
              for (final i in ix)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 10, height: 3, color: widget.lineColor(i)),
                  const SizedBox(width: 5),
                  Text('${widget.name(i)} ${val(i)}', style: TextStyle(fontSize: 12.5, color: widget.textColor(i), fontWeight: FontWeight.w700)),
                ]),
            ]),
          ),
          Text(
            cur != null ? _ago(cur.toDouble() + 1) : (_pause ? 'หยุดอยู่ · ${_ago(_e)}' : 'สด'),
            style: TextStyle(fontSize: 12, color: _pause ? const Color(0xFFFFD200) : Ui.text3),
          ),
          const SizedBox(width: 6),
          btn(_pause ? Icons.play_arrow : Icons.pause, _pause ? 'กลับไปดูสด' : 'หยุดกราฟ', () {
            if (_pause) {
              _resume();
            } else {
              setState(_freeze);
            }
          }, c: _pause ? const Color(0xFFFFD200) : null),
          GraphStyleButton(s: _s, compact: true),
          btn(Icons.zoom_in, 'ซูมเข้า', () => _zoom(0.5, _e - _n / 2)),
          btn(Icons.zoom_out, 'ซูมออก', () => _zoom(2, _e - _n / 2)),
          Text('${_s.liveGraphSec} วิ', style: TextStyle(fontSize: 12, color: Ui.text3)),
        ]),
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth;
            double ptAt(double x) => _e - _n + x / w * _n;
            return Listener(
              onPointerSignal: (ev) {
                if (ev is PointerScrollEvent) _zoom(ev.scrollDelta.dy > 0 ? 1.25 : 0.8, ptAt(ev.localPosition.dx));
              },
              child: GestureDetector(
                onHorizontalDragUpdate: (d) => _pan(d.delta.dx / w * _n),
                onTapUp: (d) => setState(() {
                  _freeze();
                  _pin = true;
                  _cur = ptAt(d.localPosition.dx).round().clamp(0, math.max(0, _len - 1));
                }),
                child: MouseRegion(
                  cursor: SystemMouseCursors.precise,
                  child: CustomPaint(
                    size: Size(w, 170),
                    painter: _GraphPainter(
                      lines: [
                        for (final i in ix)
                          (smoothRange(data[i], math.max(0, (_e - _n).floor() - 1), math.min(data[i].length, _e.ceil() + 1), smoothWin(_s)), widget.lineColor(i)),
                      ],
                      lineW: lineW(_s),
                      cursorW: cursorW(_s),
                      end: _e,
                      n: _n,
                      cur: cur,
                      pin: _pin,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        Text(kDesktop
                ? 'ลากซ้าย-ขวา = เลื่อนย้อนดู · ลูกกลิ้ง = ซูม · คลิก = หยุด + ปักเส้น · ← → = เลื่อนเส้นเหลือง (Shift = 10 จุด) · ▶ = กลับไปดูสด'
                : 'ลากซ้าย-ขวา = เลื่อนย้อนดู · ปุ่มแว่นขยาย = ซูม · แตะ = หยุด + ปักเส้น · ▶ = กลับไปดูสด',
            style: TextStyle(fontSize: 11, color: Ui.text3)),
      ]),
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({required this.lines, required this.end, required this.n, required this.cur, required this.pin, this.lineW = 1.6, this.cursorW = 2});
  final double lineW, cursorW;
  final List<(List<double>, Color)> lines;
  final double end;
  final int n;
  final int? cur;
  final bool pin;

  @override
  void paint(Canvas c, Size size) {
    final grid = Paint()..color = Ui.grid;
    for (var k = 1; k < 4; k++) {
      final y = size.height * k / 4;
      c.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (var k = 1; k < 6; k++) {
      final x = size.width * k / 6;
      c.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    final start = end - n;
    double px(num i) => (i - start) / n * size.width;
    for (final (v, col) in lines) {
      if (v.isEmpty) continue;
      final i0 = math.max(0, start.floor() - 1), i1 = math.min(v.length, end.ceil() + 1);
      var lo = double.infinity, hi = -double.infinity;
      for (var i = i0; i < i1; i++) {
        final x = v[i];
        if (x.isNaN) continue;
        lo = math.min(lo, x);
        hi = math.max(hi, x);
      }
      if (!lo.isFinite) continue;
      if (hi - lo < 1e-6) {
        hi += 0.5;
        lo -= 0.5;
      }
      final pad = (hi - lo) * 0.08;
      lo -= pad;
      hi += pad;
      double py(double x) => size.height * (1 - (x - lo) / (hi - lo));
      final p = Path();
      var pen = false;
      for (var i = i0; i < i1; i++) {
        final x = v[i];
        if (x.isNaN) {
          pen = false;
          continue;
        }
        pen ? p.lineTo(px(i), py(x)) : p.moveTo(px(i), py(x));
        pen = true;
      }
      c.save();
      c.clipRect(Offset.zero & size);
      c.drawPath(
          p,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = lineW);
      // จุด + ตรงเคอร์เซอร์
      final k = cur;
      if (k != null && k >= 0 && k < v.length && !v[k].isNaN) {
        final o = Offset(px(k), py(v[k]));
        final pp = Paint()
          ..color = const Color(0xFFFFE000)
          ..strokeWidth = 2;
        c.drawLine(o - const Offset(5, 0), o + const Offset(5, 0), pp);
        c.drawLine(o - const Offset(0, 5), o + const Offset(0, 5), pp);
      }
      c.restore();
    }
    final k = cur;
    if (k != null) {
      final x = px(k);
      c.drawLine(
          Offset(x, 0),
          Offset(x, size.height),
          Paint()
            ..color = pin ? const Color(0xFFFFD200) : const Color(0xAAFFD200)
            ..strokeWidth = pin ? cursorW : 1.2);
    }
  }

  @override
  bool shouldRepaint(_GraphPainter o) => true;
}

/// ตัวเลขสดในเมนูเลือกค่า (อัปเดตเองทุก 0.2 วิ)
class _LiveVal extends StatefulWidget {
  const _LiveVal(this.text);
  final String Function() text;
  @override
  State<_LiveVal> createState() => _LiveValState();
}

class _LiveValState extends State<_LiveVal> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 200), (_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Text(widget.text(), style: TextStyle(fontSize: 13, fontFamily: Ui.numFont ?? 'monospace', color: Ui.text2));
}
