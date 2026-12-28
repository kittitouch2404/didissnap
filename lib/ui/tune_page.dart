import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import '../data/mono.dart';
import '../i18n.dart';

import '../data/hub.dart';
import '../data/honda_db.dart' show HondaLive;
import '../data/services.dart';
import '../data/units.dart' show decOf;
import '../settings.dart';
import 'desk_tools.dart' show knockNow, customNamed;
import 'live_data_page.dart' show LiveGraph;
import 'live_table_page.dart' show LiveTableStore;
import 'metric_colors.dart';
import 'styled_tile.dart' show zoneColor, StyledTile, tileMenu;
import 'ui_theme.dart';

/// หน้าที่ 5 (คอม): แดชบอร์ดจูน — ตาราง AFR สด (MAP × รอบ) · ข้อมูลช่อง · รายการค่า · Engine Protection · TPS · กราฟ · ค่าตัวใหญ่
class TunePage extends StatefulWidget {
  const TunePage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<TunePage> createState() => _TunePageState();
}

class _TunePageState extends State<TunePage> {
  late final LiveTableStore st = LiveTableStore.of(widget.hub);
  Timer? _t;
  bool _err = false; // โชว์ AFR − เป้า แทน AFR
  static const _minN = 3;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 66), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  AppSettings get s => widget.hub.settings;
  int _ix(String n) => kGMetrics.indexWhere((m) => m.name == n);
  double? _g(String n) {
    final i = _ix(n);
    final h = widget.hub;
    if (i < 0 || h.state != LinkState.connected) return null;
    final v = kGMetrics[i].get(h.data, s);
    if (v != null && !v.isNaN) return v;
    // รถไม่ตอบ PID มาตรฐาน → ใช้ WB AFR (Superlink) / ค่าจากกล่อง Honda ที่ติ๊กไว้แทน
    final d = h.data;
    final wbOk = d.wbAfr != null && mono().difference(d.wbAt).inMilliseconds < 2000;
    if (n == 'AFR' && wbOk) return d.wbAfr;
    if (n == 'LAMBDA' && wbOk) return d.wbAfr! / 14.7;
    return HondaLive.std(n);
  }

  double? get _map => widget.hub.state == LinkState.connected ? widget.hub.data.map : null;

  /// เป้า AFR ตาม MAP (ใช้ค่าเดียวกับตาราง Live data หน้า 3)
  double _tgt(int c) {
    final m = s.afrTargets('MAP')[c];
    if (m != null) return m;
    return c < 70 ? 14.7 : (c < 90 ? 13.8 : (c <= 105 ? 12.8 : 11.8));
  }

  Color _afrCol(double afr, double tgt) {
    final e = afr - tgt;
    if (e.abs() <= 0.3) return const Color(0xFF34C759);
    if (e < 0) return Color.lerp(const Color(0xFF7FD0FF), const Color(0xFF1E5BFF), ((-e - 0.3) / 1.5).clamp(0.0, 1.0))!;
    return Color.lerp(const Color(0xFFFFE14D), const Color(0xFFE5383B), ((e - 0.3) / 1.5).clamp(0.0, 1.0))!;
  }

  String _f(double? v, int d) => v == null || !v.isFinite ? '-' : v.toStringAsFixed(d);

  Widget _panel(String title, Widget child, {Widget? action}) => Container(
        decoration: BoxDecoration(color: Ui.panel, border: Border.all(color: Ui.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Ui.header(title, action: action),
          Expanded(child: child),
        ]),
      );

  /// ปุ่มพับเล็ก ๆ ที่หัวแผง
  Widget _fold(IconData ic, String tip, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Tooltip(message: tr(tip), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: Icon(ic, size: 18, color: Ui.headText))),
      );

  /// แถบแคบตอนพับ: คลิกเพื่อเปิด
  Widget _foldBar(String title, IconData ic, VoidCallback onTap, {bool vertical = false}) => Material(
        color: Ui.head,
        child: InkWell(
          onTap: onTap,
          child: Tooltip(
            message: tr('คลิกเพื่อเปิด'),
            child: vertical
                ? SizedBox(
                    width: 26,
                    child: Column(children: [
                      const SizedBox(height: 6),
                      Icon(ic, size: 18, color: Ui.headText),
                      const SizedBox(height: 8),
                      RotatedBox(quarterTurns: 1, child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Ui.headText))),
                    ]),
                  )
                : SizedBox(
                    height: 24,
                    child: Row(children: [
                      const SizedBox(width: 8),
                      Icon(ic, size: 18, color: Ui.headText),
                      const SizedBox(width: 6),
                      Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Ui.headText)),
                    ]),
                  ),
          ),
        ),
      );

  // ---------------- ตาราง AFR สด (แถว MAP · คอลัมน์ รอบ)
  Widget _table() {
    final cells = st.cells[LiveTableStore.key('MAP', LiveTableStore.iAfr)] ?? {};
    var top = LiveTableStore.rpmTop;
    var hiMap = 110;
    for (final k in cells.keys) {
      top = math.max(top, k.$1);
      hiMap = math.max(hiMap, k.$2);
    }
    if (st.curM != null) hiMap = math.max(hiMap, st.curM!);
    final rpms = [for (var r = LiveTableStore.rpmStep * 2; r <= top; r += LiveTableStore.rpmStep) r];
    final maps = [for (var m = hiMap; m >= 20; m -= 10) m];
    return LayoutBuilder(builder: (context, box) {
      const hw = 40.0, hh = 20.0;
      final cw = (box.maxWidth - hw) / rpms.length, ch = math.max(14.0, (box.maxHeight - hh) / maps.length);
      Widget head(String t, double w, double h, {bool on = false}) => Container(
            width: w,
            height: h,
            alignment: Alignment.center,
            color: on ? Ui.sel : Ui.head,
            child: FittedBox(child: Text(t, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Ui.text2))),
          );
      return SingleChildScrollView(
        child: Column(children: [
          Row(children: [head('kPa', hw, hh), for (final r in rpms) head('$r', cw, hh, on: r == st.curR)]),
          for (final m in maps)
            Row(children: [
              head('$m', hw, ch, on: m == st.curM),
              for (final r in rpms)
                Builder(builder: (_) {
                  final c = cells[(r, m)];
                  final ok = c != null && c.n >= _minN;
                  final here = r == st.curR && m == st.curM;
                  final v = ok ? (_err ? c.avg - _tgt(m) : c.avg) : 0.0;
                  return Tooltip(
                    message: c == null
                        ? '$r rpm · $m kPa'
                        : '$r rpm · $m kPa\nAFR ${c.avg.toStringAsFixed(2)} · เป้า ${_tgt(m).toStringAsFixed(1)} · ${c.n} จุด',
                    waitDuration: const Duration(milliseconds: 300),
                    child: Container(
                      width: cw,
                      height: ch,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: ok ? _afrCol(c.avg, _tgt(m)) : (c == null ? Ui.cellEmpty : Ui.cellHas),
                        border: Border.all(color: here ? Ui.text : Ui.bg, width: here ? 2.5 : 0.5),
                      ),
                      child: ok
                          ? FittedBox(
                              child: Text(_err ? '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)}' : v.toStringAsFixed(1),
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.black)),
                            )
                          : null,
                    ),
                  );
                }),
            ]),
        ]),
      );
    });
  }

  // ---------------- ข้อมูลช่องปัจจุบัน + สรุปตาราง
  Widget _cellInfo() {
    final cells = st.cells[LiveTableStore.key('MAP', LiveTableStore.iAfr)] ?? {};
    final c = st.curR == null || st.curM == null ? null : cells[(st.curR!, st.curM!)];
    final tgt = st.curM == null ? null : _tgt(st.curM!);
    double lean = -1, rich = 99;
    var ok = 0;
    for (final e in cells.entries) {
      if (e.value.n < _minN) continue;
      ok++;
      if (e.key.$2 >= 95) {
        lean = math.max(lean, e.value.avg);
        rich = math.min(rich, e.value.avg);
      }
    }
    final total = (LiveTableStore.rpmTop ~/ LiveTableStore.rpmStep - 1) * 10;
    Widget l(String a, String b, {Color? c}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(child: Text(a, style: TextStyle(fontSize: 13, color: Ui.text3))),
            Text(b, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: c ?? Ui.text)),
          ]),
        );
    final afrNow = _g('AFR');
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // จอเตี้ย (โน้ตบุ๊ก) = เลื่อนดูได้ ปุ่มด้านล่างไม่โดนตัด
        Expanded(
          child: ListView(padding: EdgeInsets.zero, children: [
        l('MAP (kPa)', _f(_map, 0), c: const Color(0xFFFFD200)),
        l('รอบ (rpm)', _f(_g('RPM'), 0), c: const Color(0xFF5AB0FF)),
        l('AFR ตอนนี้', _f(afrNow, 2), c: afrNow == null || tgt == null ? null : _afrCol(afrNow, tgt)),
        const Divider(height: 14),
        l('ช่อง / เป้า', c == null || c.n < _minN || tgt == null ? '- / ${_f(tgt, 1)}' : '${c.avg.toStringAsFixed(2)} / ${tgt.toStringAsFixed(1)}'),
        l('Δ (บวก = บาง)', c == null || c.n < _minN || tgt == null ? '-' : (c.avg - tgt).toStringAsFixed(2),
            c: c == null || c.n < _minN || tgt == null ? null : _afrCol(c.avg, tgt)),
        l('จุดในช่อง', c == null ? '0' : '${c.n}'),
        const Divider(height: 14),
        l('AFR บางสุด @โหลด', lean < 0 ? '-' : lean.toStringAsFixed(1), c: lean > 13.2 ? const Color(0xFFFF5A5A) : null),
        l('AFR หนาสุด @โหลด', rich > 50 ? '-' : rich.toStringAsFixed(1)),
        l('ครอบคลุมตาราง', '${total == 0 ? 0 : (ok / total * 100).clamp(0, 100).toStringAsFixed(0)}%', c: const Color(0xFF34C759)),
          ]),
        ),
        Row(children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(shape: BoxShape.circle, color: st.recNow ? const Color(0xFFE5383B) : Ui.border),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(st.recNow ? 'กำลังเก็บลงตาราง' : (st.manual ? 'กดอัดเอง' : 'รอเงื่อนไข (รอบ ≥ ${st.aRpm})'),
                style: TextStyle(fontSize: 12, color: Ui.text3)),
          ),
          TextButton(onPressed: () => st.set(() => st.manual = !st.manual), child: Text(st.manual ? 'หยุดอัด' : 'กดอัดเอง')),
          TextButton(onPressed: st.clear, child: const Text('ล้าง')),
        ]),
      ]),
    );
  }

  // ---------------- รายการค่า
  // แถว Tuning: ค่าเริ่มต้น · คลิกขวา (กดค้าง) ที่แถว = เลือกค่าอื่นมาแสดง (จำไว้)
  static const _tuneDef = ['RPM', 'MAP', 'BOOST', 'AFR', 'LAMBDA', 'F.TRIM', 'TIMING', 'TPS', 'LOAD', 'AIRFLOW', 'VOLT'];
  static const _tuneName = {
    'RPM': 'Engine Speed (RPM)', 'MAP': 'MAP (kPa)', 'BOOST': 'Boost (bar)', 'AFR': 'AFR', 'LAMBDA': 'Lambda (λ)', 'F.TRIM': 'STFT (%)',
    'TIMING': 'Ignition (°BTDC)', 'TPS': 'Throttle (%)', 'LOAD': 'Engine Load (%)', 'AIRFLOW': 'MAF (g/s)', 'VOLT': 'Battery (V)',
  };
  static const _tuneDec = {'BOOST': 2, 'AFR': 2, 'LAMBDA': 3, 'VOLT': 2, 'RPM': 0, 'MAP': 0};

  List<String> get _tuneRows {
    final l = [..._tuneDef];
    for (final e in s.tuneRows.entries) {
      final i = int.tryParse(e.key);
      if (i != null && i >= 0 && i < l.length) l[i] = e.value;
    }
    return l;
  }

  Future<void> _pickTuneRow(int row, Offset at) async {
    final cur = _tuneRows[row];
    final ov = Overlay.of(context).context.findRenderObject() as RenderBox;
    final v = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(at & const Size(1, 1), Offset.zero & ov.size),
      constraints: const BoxConstraints(maxWidth: 420, maxHeight: 520),
      items: [
        if (s.tuneRows.containsKey('$row'))
          PopupMenuItem(value: '', height: 34, child: Text('${tr('คืนค่าเดิม')} (${_tuneName[_tuneDef[row]] ?? _tuneDef[row]})')),
        for (final m in kGMetrics)
          if (metricOn(m, s))
            PopupMenuItem(
              value: m.name,
              height: 30,
              child: Row(children: [
                SizedBox(width: 20, child: m.name == cur ? Icon(Icons.check, size: 15, color: Ui.accent) : null),
                Flexible(child: Text(_rowName(m.name), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
              ]),
            ),
      ],
    );
    if (v == null || !mounted) return;
    s.setTuneRow(row, v.isEmpty || v == _tuneDef[row] ? null : v);
    setState(() {});
  }

  String _rowName(String n) {
    final t = _tuneName[n];
    if (t != null) return t;
    final i = _ix(n);
    if (i < 0) return n;
    final (lab, unit, _, _) = gInfo(kGMetrics[i], s);
    return unit.isEmpty ? lab : '$lab ($unit)';
  }

  Widget _tuning() {
    final names = _tuneRows;
    final rows = <(String, double?, int)>[
      for (final n in names)
        (
          _rowName(n),
          n == 'MAP' ? _map : _g(n),
          decOf(n, _tuneDec[n] ?? (_ix(n) >= 0 ? kGMetrics[_ix(n)].dec : 1), s),
        ),
    ];
    return ListView(padding: const EdgeInsets.symmetric(vertical: 2), children: [
      for (final (k, (n, v, d)) in rows.indexed)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onSecondaryTapUp: (e) => _pickTuneRow(k, e.globalPosition),
          onLongPressStart: (e) => _pickTuneRow(k, e.globalPosition),
          child: Tooltip(
            message: tr('คลิกขวา = เลือกค่าที่แสดงในแถวนี้'),
            waitDuration: const Duration(milliseconds: 900),
            child: Container(
              color: k.isEven ? Ui.stripe : Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              child: Row(children: [
                Expanded(child: Text(n, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Color(0xFF7FC4FF)))),
                Text(_f(v, d), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
    ]);
  }

  // ---------------- Engine Protection (เกณฑ์เดียวกับแจ้งเตือนบนจอ)
  Widget _protect() {
    final kn = knockNow(widget.hub);
    final rpm = _g('RPM') ?? 0, tps = _g('TPS') ?? 0, map = _map ?? 0, afr = _g('AFR');
    final wot = rpm >= 2500 && (tps >= 90 || map >= 95);
    final ect = _g('COOLANT'), iat = _g('IAT'), trim = _g('F.TRIM');
    final items = <(String, String, bool)>[
      ('Knock Retard (°)', kn == null ? 'ไม่มีค่า' : kn.toStringAsFixed(1), kn != null && s.dAlertKnock10 > 0 && kn >= s.dAlertKnock10 / 10),
      ('Lean @ Load', wot && afr != null ? 'AFR ${afr.toStringAsFixed(1)}' : '-',
          wot && afr != null && s.dAlertLean10 > 0 && afr >= s.dAlertLean10 / 10 && afr < 22),
      ('Fuel Trim High', trim == null ? '-' : '${trim.toStringAsFixed(1)}%', trim != null && trim.abs() >= 15),
      ('Water temp', ect == null ? '-' : '${ect.toStringAsFixed(0)}°C', ect != null && s.dAlertEct > 0 && ect >= s.dAlertEct),
      ('IAT High', iat == null ? '-' : '${iat.toStringAsFixed(0)}°C', iat != null && s.dAlertIat > 0 && iat >= s.dAlertIat),
      ('Over Rev', '${rpm.toStringAsFixed(0)} rpm', s.dAlertRpm > 0 && rpm >= s.dAlertRpm),
      ('Battery Low', _g('VOLT') == null ? '-' : '${_g('VOLT')!.toStringAsFixed(1)} V',
          s.dAlertVolt10 > 0 && (_g('VOLT') ?? 99) > 5 && (_g('VOLT') ?? 99) < s.dAlertVolt10 / 10),
      ('Injector Duty', customNamed(widget.hub, 'INJ DUTY') == null ? 'ไม่มีค่า' : '${customNamed(widget.hub, 'INJ DUTY')!.toStringAsFixed(2)}%',
          s.dAlertDuty > 0 && (customNamed(widget.hub, 'INJ DUTY') ?? 0) >= s.dAlertDuty),
      ('Injector PW', customNamed(widget.hub, 'INJ MS') == null ? 'ไม่มีค่า' : '${customNamed(widget.hub, 'INJ MS')!.toStringAsFixed(2)} ms',
          s.dAlertInjMs10 > 0 && (customNamed(widget.hub, 'INJ MS') ?? 0) >= s.dAlertInjMs10 / 10),
    ];
    // แถวที่ผู้ใช้เปลี่ยนเอง (คลิกขวา): ค่า + เกณฑ์ ≥ / ≤
    for (final e in s.protRows.entries) {
      final i = int.tryParse(e.key);
      final p = e.value.split(';');
      if (i == null || i < 0 || i >= items.length || p.length < 3) continue;
      final v = _g(p[0]), thr = double.tryParse(p[2]), le = p[1] == 'le';
      final on = v != null && thr != null && (le ? v <= thr : v >= thr);
      items[i] = ('${_rowName(p[0])} ${le ? '≤' : '≥'} ${p[2]}', v == null ? '-' : _f(v, decOf(p[0], _ix(p[0]) >= 0 ? kGMetrics[_ix(p[0])].dec : 1, s)), on);
    }
    return ListView(padding: const EdgeInsets.symmetric(vertical: 2), children: [
      for (final (k, (n, v, on)) in items.indexed)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onSecondaryTap: () => _editProt(k),
          onLongPress: () => _editProt(k),
          child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          color: on ? const Color(0xFF7A1010) : Ui.stripe,
          child: Row(children: [
            Expanded(
              child: Text(n,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: on ? const Color(0xFFFF8A8A) : const Color(0xFFFF6B6B))),
            ),
            Text(v, style: TextStyle(fontSize: 12, color: Ui.text2)),
            const SizedBox(width: 8),
            Text(on ? 'Active' : 'Inactive',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: on ? const Color(0xFFFFD200) : const Color(0xFFE0B000))),
          ]),
        ),
        ),
    ]);
  }

  /// คลิกขวาที่แถว Engine Protection = เปลี่ยนเป็นค่าอื่น + เกณฑ์เอง
  Future<void> _editProt(int row) async {
    final cur = s.protRows['$row']?.split(';');
    var m = cur != null && cur.isNotEmpty ? cur[0] : 'AFR';
    var le = cur != null && cur.length > 1 && cur[1] == 'le';
    final thr = TextEditingController(text: cur != null && cur.length > 2 ? cur[2] : '');
    final names = [for (final g in kGMetrics) if (metricOn(g, s)) g.name];
    if (!names.contains(m) && names.isNotEmpty) m = names.first;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return AlertDialog(
          title: Text(tr('แถวเตือน (Engine Protection)')),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DropdownButton<String>(
                value: m,
                isExpanded: true,
                items: [for (final n in names) DropdownMenuItem(value: n, child: Text(_rowName(n), overflow: TextOverflow.ellipsis))],
                onChanged: (v) => set(() => m = v ?? m),
              ),
              const SizedBox(height: 8),
              Row(children: [
                SegmentedButton<bool>(
                  segments: const [ButtonSegment(value: false, label: Text('≥')), ButtonSegment(value: true, label: Text('≤'))],
                  selected: {le},
                  onSelectionChanged: (v) => set(() => le = v.first),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: thr,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: InputDecoration(isDense: true, border: const OutlineInputBorder(), labelText: tr('เกณฑ์ (Active เมื่อถึงค่านี้)')),
                  ),
                ),
              ]),
            ]),
          ),
          actions: [
            if (cur != null) TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(tr('คืนค่าเดิม'))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
            FilledButton(
                onPressed: () {
                  final t = double.tryParse(thr.text.trim());
                  if (t == null) return;
                  Navigator.pop(ctx, '$m;${le ? 'le' : 'ge'};${thr.text.trim()}');
                },
                child: const Text('ตกลง')),
          ],
        );
      }),
    );
    thr.dispose();
    if (r == null || !mounted) return;
    s.setProtRow(row, r.isEmpty ? null : r);
    setState(() {});
  }

  // ---------------- แถบ TPS
  Widget _tps() {
    final v = (_g('TPS') ?? 0).clamp(0.0, 100.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: Column(children: [
        Text('${v.toStringAsFixed(1)} %', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFFFF5A5A))),
        const SizedBox(height: 6),
        Expanded(
          child: Container(
            width: 26,
            decoration: BoxDecoration(border: Border.all(color: Ui.border), color: Ui.cellEmpty),
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(heightFactor: v / 100, child: Container(color: const Color(0xFFE8E8E8))),
          ),
        ),
      ]),
    );
  }

  // ---------------- ค่าตัวใหญ่ด้านล่าง
  Widget _runtime() {
    final afr = _g('AFR');
    final tgt = st.curM == null ? 14.7 : _tgt(st.curM!);
    Color? z(String n) => s.tileStyleOn ? zoneColor(_g(n), s.tileZone(n)) : null;
    final tiles = <(String, String, Color?, Color)>[
      ('Engine Speed (RPM)', _f(_g('RPM'), 0), z('RPM'), const Color(0xFF34C759)),
      ('MAP (kPa)', _f(_map, 0), null, Ui.text2),
      ('TP (%)', _f(_g('TPS'), 1), z('TPS'), Ui.text2),
      ('ECT (°C)', _f(_g('COOLANT'), 0), z('COOLANT'), const Color(0xFFFF5A5A)),
      ('IAT (°C)', _f(_g('IAT'), 0), z('IAT'), Ui.text2),
      ('IG (°BTDC)', _g('TIMING') == null ? '-' : '${_g('TIMING')! >= 0 ? '+' : ''}${_g('TIMING')!.toStringAsFixed(1)}', z('TIMING'), const Color(0xFFFF7AE0)),
      ('STFT (%)', _f(_g('F.TRIM'), 1), z('F.TRIM'), const Color(0xFF20D4FF)),
      ('AFR', _f(afr, 2), afr == null ? null : _afrCol(afr, tgt), Ui.text),
    ];
    if (s.tileStyleOn) {
      // สไตล์ช่อง A–F (คลิกขวาที่ช่อง = เลือกแบบ / เกณฑ์สี / สี)
      const keys = ['RPM', 'MAP', 'TPS', 'COOLANT', 'IAT', 'TIMING', 'F.TRIM', 'AFR'];
      return LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / keys.length - 4;
        return Row(children: [
          for (var k = 0; k < keys.length; k++)
            Padding(
              padding: const EdgeInsets.all(2),
              child: Builder(builder: (context) {
                final key = keys[k];
                final i = _ix(key);
                final val = key == 'MAP' ? _map : _g(key);
                final (lo, hi) = key == 'MAP' ? (0.0, 250.0) : (gInfo(kGMetrics[i], s).$3, gInfo(kGMetrics[i], s).$4);
                final col = key == 'MAP' ? tiles[k].$4 : metricColor(i, s);
                return GestureDetector(
                  onSecondaryTapDown: (d) => tileMenu(context, d.globalPosition, s, key, tiles[k].$1,
                      () => i < 0 ? null : pickMetricColor(context, i, s, tiles[k].$1)),
                  onLongPressStart: (d) => tileMenu(context, d.globalPosition, s, key, tiles[k].$1,
                      () => i < 0 ? null : pickMetricColor(context, i, s, tiles[k].$1)),
                  child: StyledTile(
                    s: s,
                    name: key,
                    label: tiles[k].$1,
                    unit: '',
                    value: val,
                    text: tiles[k].$2,
                    color: key == 'AFR' && tiles[k].$3 != null ? tiles[k].$3! : col,
                    lo: lo,
                    hi: hi,
                    minMax: '',
                    history: i >= 0 ? widget.hub.history.v[i] : null,
                    width: w,
                    height: box.maxHeight - 4,
                  ),
                );
              }),
            ),
        ]);
      });
    }
    return Row(children: [
      for (final (n, v, bg, lc) in tiles)
        Expanded(
          child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(color: bg ?? Ui.panel, border: Border.all(color: Ui.border)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(n, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: bg == null ? lc : Colors.black87)),
              FittedBox(
                child: Text(v,
                    style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, fontFamily: Ui.numFont, color: bg == null ? Ui.text : Colors.black)),
              ),
            ]),
          ),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final gix = [
      for (final n in s.liveGraph)
        if (_ix(n) case final i when i >= 0) i,
    ];
    final name = (int i) => gInfo(kGMetrics[i], s).$1;
    return Container(
      color: Ui.bg,
      padding: const EdgeInsets.fromLTRB(6, 36, 6, 14),
      child: Column(children: [
        Expanded(
          flex: 11,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              flex: 13,
              child: _panel(
                _err ? 'ตาราง AFR − เป้า (MAP × รอบ) · สด' : 'ตาราง AFR (MAP × รอบ) · สด',
                _table(),
                action: Row(mainAxisSize: MainAxisSize.min, children: [
                  TextButton(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6)),
                    onPressed: () => setState(() => _err = !_err),
                    child: Text(_err ? 'โชว์ AFR' : 'โชว์ AFR − เป้า', style: const TextStyle(fontSize: 12)),
                  ),
                  if (!s.tuneSideOpen) _fold(Icons.chevron_left, 'เปิดแผงช่องปัจจุบัน', () => setState(() => s.tuneSideOpen = true)),
                ]),
              ),
            ),
            const SizedBox(width: 6),
            if (s.tuneSideOpen)
              Expanded(
                flex: 5,
                child: _panel('ช่องปัจจุบัน / สรุปตาราง', _cellInfo(),
                    action: _fold(Icons.chevron_right, 'พับแผงเก็บ', () => setState(() => s.tuneSideOpen = false))),
              )
            else
              _foldBar('ช่องปัจจุบัน / สรุปตาราง', Icons.chevron_left, () => setState(() => s.tuneSideOpen = true), vertical: true),
          ]),
        ),
        const SizedBox(height: 6),
        if (!s.tuneLowOpen)
          _foldBar('Tuning · Engine Protection · TPS · Live Time Plot', Icons.expand_less, () => setState(() => s.tuneLowOpen = true))
        else
        Expanded(
          flex: 9,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 240,
              child: _panel('Tuning', _tuning(),
                  action: _fold(Icons.expand_more, 'พับแผงล่างเก็บ', () => setState(() => s.tuneLowOpen = false))),
            ),
            const SizedBox(width: 6),
            SizedBox(width: 300, child: _panel('Engine Protection', _protect())),
            const SizedBox(width: 6),
            SizedBox(width: 80, child: _panel('TPS', _tps())),
            const SizedBox(width: 6),
            Expanded(
              child: _panel(
                'Live Time Plot',
                LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    child: LiveGraph(
                      hub: widget.hub,
                      ix: gix,
                      lineColor: (i) => metricColor(i, s),
                      textColor: (i) => metricColor(i, s),
                      name: name,
                      fmt: (v, i) => v == null || !v.isFinite ? '-' : v.toStringAsFixed(decOf(kGMetrics[i].name, metricDec(kGMetrics[i]), s)),
                      height: math.max(80, box.maxHeight - 60),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 6),
        if (s.tuneStripOpen)
          Stack(children: [
            SizedBox(height: s.tileStyleOn ? 104 : 84, child: _runtime()),
            Positioned(
              right: 2,
              top: 0,
              child: Material(
                color: Ui.head,
                child: _fold(Icons.expand_more, 'พับแถบตัวเลขเก็บ', () => setState(() => s.tuneStripOpen = false)),
              ),
            ),
          ])
        else
          _foldBar('แถบตัวเลข', Icons.expand_less, () => setState(() => s.tuneStripOpen = true)),
      ]),
    );
  }
}
