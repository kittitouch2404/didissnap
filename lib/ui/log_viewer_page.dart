// ดู log แบบ Time plot (Windows) — แถบหลายค่าเรียงตามเวลา · เคอร์เซอร์ + ตารางค่าด้านขวา · Navigator ด้านล่าง
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart' show HardwareKeyboard, KeyDownEvent, KeyRepeatEvent, KeyEvent, LogicalKeyboardKey;
import '../i18n.dart';
import 'metric_colors.dart';

import '../data/hub.dart';
import '../data/log_run.dart';
import '../data/log_layouts.dart';
import 'graph_style.dart';
import '../data/run_report.dart';
import '../data/services.dart';

class LogViewerPage extends StatefulWidget {
  const LogViewerPage({super.key, required this.hub});
  final DataHub hub;

  @override
  State<LogViewerPage> createState() => _LogViewerPageState();
}

const _palette = [
  Color(0xFF3D8BFF), Color(0xFFE0E040), Color(0xFF3DFF6E), Color(0xFF20D4FF), Color(0xFFFF7A00),
  Color(0xFFFF3D8B), Color(0xFFB05CFF), Color(0xFFFFD200), Color(0xFF9BE7FF), Color(0xFFFF6B4A),
];

class _LogViewerPageState extends State<LogViewerPage> {
  List<File> _files = const [];
  LogRun? _run;
  List<List<int>> _panels = []; // แถบกราฟ (แต่ละแถบซ้อนได้หลายค่า แบบ MegaLogViewer)
  List<int> get _chan => [for (final p in _panels) ...p];
  double _t0 = 0, _t1 = 1, _tMin = 0, _tMax = 1;
  double? _cur; // เวลาที่เคอร์เซอร์ชี้
  bool _pinned = false;
  int _stepMs = 0; // ก้าวของ ← → : 0 = ทีละแถวข้อมูล · มากกว่า 0 = มิลลิวินาที
  bool _loading = false;

  static final _defaults = ['RPM', 'SPEED', 'TPS', 'MAP', 'BOOST', 'AFR', 'TIMING', 'KNOCK', 'DUTY', 'F.TRIM', 'COOLANT', 'IAT', 'VOLT'];

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
    widget.hub.settings.addListener(_onSet);
    _scan();
  }

  void _onSet() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.hub.settings.removeListener(_onSet);
    HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  // ---- คีย์ลัด: ← → เส้นเหลืองทีละแถว (กราฟนิ่ง) · Ctrl + ← → เลื่อนกราฟ · ↑ ซูมเข้า · ↓ ซูมออก · Shift = ก้าวใหญ่ · Home = ดูทั้งไฟล์
  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return false;
    if (_run == null || !mounted || ModalRoute.of(context)?.isCurrent != true) return false;
    final k = e.logicalKey;
    final big = HardwareKeyboard.instance.isShiftPressed;
    final span = _t1 - _t0;
    final mid = (_cur != null && _cur! >= _t0 && _cur! <= _t1) ? _cur! : (_t0 + _t1) / 2;
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      final dir = k == LogicalKeyboardKey.arrowLeft ? -1 : 1;
      final r = _run!;
      if (HardwareKeyboard.instance.isControlPressed) {
        // Ctrl + ← → = เลื่อนกราฟ (เส้นเหลืองอยู่ที่เวลาเดิม)
        _pan(span * (big ? 0.5 : 0.1) * dir);
        return true;
      }
      // ← → = เลื่อนเส้นเหลือง (ทีละแถว หรือทีละ ms ตามที่ตั้ง · Shift = ×10) · กราฟอยู่นิ่ง · เส้นหยุดที่ขอบจอ
      final inView = _cur != null && _cur! >= _t0 && _cur! <= _t1;
      if (_stepMs > 0) {
        final c0 = inView ? _cur! : (_t0 + _t1) / 2;
        final c = inView ? (c0 + dir * _stepMs / 1000 * (big ? 10 : 1)).clamp(math.max(_t0, _tMin), math.min(_t1, _tMax)) : c0;
        setState(() {
          _cur = c.toDouble();
          _pinned = true;
        });
        return true;
      }
      var i = inView ? _ix(_cur!) : _ix((_t0 + _t1) / 2);
      if (inView) {
        var steps = big ? 10 : 1;
        while (steps > 0) {
          final j = i + dir;
          if (j < 0 || j >= r.t.length) break;
          if (r.t[j].isNaN) {
            i = j;
            continue;
          }
          if (r.t[j] < _t0 || r.t[j] > _t1) break;
          i = j;
          steps--;
        }
      }
      if (i < 0 || i >= r.t.length || r.t[i].isNaN) return true;
      setState(() {
        _cur = r.t[i];
        _pinned = true;
      });
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _zoom(big ? 0.5 : 0.8, mid);
    } else if (k == LogicalKeyboardKey.arrowDown) {
      _zoom(big ? 2.0 : 1.25, mid);
    } else if (k == LogicalKeyboardKey.home) {
      setState(() {
        _t0 = _tMin;
        _t1 = _tMax;
      });
    } else {
      return false;
    }
    return true;
  }

  Directory? _root;
  Future<void> _scan() async {
    final f = await DataLogger.logs();
    final root = await DataLogger.dir();
    if (mounted) {
      setState(() {
        _root = root;
        _files = [...LogRun.extraFiles, ...f];
      });
    }
  }

  /// กลุ่มไฟล์ทางซ้าย: โฟลเดอร์ทะเบียน/ชื่อรถ · ไม่ระบุรถ · ไฟล์ที่เปิดเพิ่ม
  Map<String, List<File>> _groups() {
    final g = <String, List<File>>{};
    for (final f in _files) {
      final extra = LogRun.extraFiles.any((x) => x.path == f.path);
      final car = extra ? '\u0000extra' : (_root == null ? '' : DataLogger.carOf(f, _root!));
      (g[car] ??= []).add(f);
    }
    final keys = g.keys.toList()
      ..sort((a, b) {
        int rank(String k) => k == '\u0000extra' || k == LogRun.importDir ? 2 : (k.isEmpty ? 1 : 0);
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.toLowerCase().compareTo(b.toLowerCase());
      });
    return {for (final k in keys) k: g[k]!};
  }

  // ---- สีเส้นกราฟ (ตั้งเองได้ จำไว้ทุกไฟล์) ----
  Color _colOf(int m) => metricColor(m, widget.hub.settings);

  Future<void> _pickColor(int m) async {
    await pickMetricColor(context, m, widget.hub.settings, mLabel(m, widget.hub.settings));
    if (mounted) setState(() {});
  }

  Future<void> _more() async {
    if (await LogRun.pickMore() > 0) await _scan();
  }

  Future<void> _open(File f) async {
    setState(() => _loading = true);
    final r = await LogRun.load(f);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r == null || r.t.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('อ่านไฟล์นี้ไม่ได้')));
        return;
      }
      _run = r;
      final ts = r.t.where((x) => !x.isNaN);
      _tMin = ts.isEmpty ? 0 : ts.first;
      _tMax = ts.isEmpty ? 1 : ts.last;
      if (_tMax <= _tMin) _tMax = _tMin + 1;
      _t0 = _tMin;
      _t1 = _tMax;
      _cur = null;
      _pinned = false;
      // ค่าเริ่มต้น: ตัวที่มีในไฟล์ (MAP มีแล้วไม่ต้องโชว์ BOOST ซ้ำ · AFR เป้าซ้อนในแถบ AFR)
      _applyLayoutTo(r);
    });
  }

  /// หาดัชนีค่าจากชื่อ (kGMetrics / kExtra / ชื่อ Custom PID ที่มีคำนั้น) · null = ไฟล์นี้ไม่มี
  int? _mi(LogRun r, String n) {
    final u = n.toUpperCase();
    final g = kGMetrics.indexWhere((m) => m.name.toUpperCase() == u);
    if (g >= 0 && r.cols.containsKey(g)) return g;
    final e = kExtra.indexWhere((x) => x.$1 == u);
    if (e >= 0 && r.cols.containsKey(-1 - e)) return -1 - e;
    // ค่าที่มาจาก Custom PID เช่น KNOCK → "KNOCK RTD" · INJ → "INJ MS" · DUTY → "INJ DUTY"
    final alias = {'KNOCK': 'KNOCK', 'INJ': 'INJ MS', 'DUTY': 'INJ DUTY'}[u] ?? u;
    for (final k in r.cols.keys) {
      if (k >= 0 && kGMetrics[k].custom != null && mLabel(k, widget.hub.settings).toUpperCase().contains(alias)) return k;
    }
    return null;
  }

  String _mName(int m) => m >= 0 ? kGMetrics[m].name : kExtra[-1 - m].$1;

  void _applyLayoutTo(LogRun r) {
    final s = widget.hub.settings;
    final l = LogLayouts.all(s).firstWhere((x) => x.name == s.logLayout, orElse: () => kLogLayoutsBuiltIn.first);
    var p = <List<int>>[];
    if (l.panels.isNotEmpty) {
      p = [
        for (final pn in l.panels) [for (final n in pn) if (_mi(r, n) case final i?) i].toSet().toList(),
      ].where((x) => x.isNotEmpty).toList();
    }
    if (p.isEmpty) {
      // Default: แยกแถบละค่า (MAP มีแล้วไม่ต้องโชว์ BOOST ซ้ำ)
      final hasMap = r.cols.containsKey(extraIx('MAP'));
      p = [
        for (final n in _defaults)
          if (!(n == 'BOOST' && hasMap))
            if (_mi(r, n) case final i?) [i],
      ];
    }
    _panels = p;
  }

  void _useLayout(String name) {
    widget.hub.settings.logLayout = name;
    final r = _run;
    if (r != null) setState(() => _applyLayoutTo(r));
  }

  /// แก้ / สร้าง Logger Layout จากแถบที่โชว์อยู่ตอนนี้ แล้วตั้งชื่อเก็บไว้
  Future<void> _editLayout() async {
    final r = _run;
    if (r == null) return;
    final s = widget.hub.settings;
    final cur = LogLayouts.all(s).firstWhere((x) => x.name == s.logLayout, orElse: () => kLogLayoutsBuiltIn.first);
    final name = TextEditingController(text: cur.builtIn ? '' : cur.name);
    final panels = [for (final p in _panels) List<int>.from(p)];
    final avail = (r.cols.keys.where((m) => m != extraIx('AFRT')).toList()
      ..sort((a, b) => (a < 0 ? 1000 - a : a).compareTo(b < 0 ? 1000 - b : b)));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return AlertDialog(
          title: const Text('Logger Layout'),
          content: SizedBox(
            width: 640,
            height: 460,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'ชื่อ Layout', hintText: 'เช่น GK Turbo ไดโน')),
              const SizedBox(height: 8),
              const Text('แต่ละแถบ = 1 กราฟ ใส่ได้หลายค่า (ซ้อนกันคนละสเกล)', style: TextStyle(fontSize: 12, color: Colors.white54)),
              const SizedBox(height: 4),
              Expanded(
                child: ListView(children: [
                  for (var k = 0; k < panels.length; k++)
                    Card(
                      color: const Color(0xFF1A1F28),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
                        child: Row(children: [
                          Text('Graph ${k + 1}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Wrap(spacing: 4, runSpacing: 2, children: [
                              for (final m in panels[k])
                                InputChip(
                                  visualDensity: VisualDensity.compact,
                                  avatar: CircleAvatar(radius: 5, backgroundColor: _colOf(m)),
                                  label: Text(mLabel(m, s), style: const TextStyle(fontSize: 12)),
                                  onDeleted: () => set(() => panels[k].remove(m)),
                                ),
                              PopupMenuButton<int>(
                                tooltip: tr('เพิ่มค่าในแถบนี้'),
                                icon: const Icon(Icons.add_circle_outline, size: 20),
                                itemBuilder: (_) => [
                                  for (final m in avail)
                                    if (!panels[k].contains(m)) PopupMenuItem(value: m, child: Text(mLabel(m, s))),
                                ],
                                onSelected: (m) => set(() => panels[k].add(m)),
                              ),
                            ]),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.arrow_upward, size: 18),
                            onPressed: k == 0 ? null : () => set(() => panels.insert(k - 1, panels.removeAt(k))),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.arrow_downward, size: 18),
                            onPressed: k == panels.length - 1 ? null : () => set(() => panels.insert(k + 1, panels.removeAt(k))),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: () => set(() => panels.removeAt(k)),
                          ),
                        ]),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('เพิ่มแถบกราฟ'),
                      onPressed: () => set(() => panels.add([])),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('บันทึก Layout')),
          ],
        );
      }),
    );
    if (ok != true) return;
    final n = name.text.trim().isEmpty ? 'Layout ${LogLayouts.user(s).length + 1}' : name.text.trim();
    if (kLogLayoutsBuiltIn.any((x) => x.name == n)) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ชื่อ "$n" ซ้ำกับชุดสำเร็จ — ตั้งชื่ออื่น')));
      return;
    }
    LogLayouts.save(s, LogLayout(n, [
      for (final p in panels)
        if (p.isNotEmpty) [for (final m in p) _mName(m)],
    ]));
    setState(() => _panels = panels.where((p) => p.isNotEmpty).toList());
  }

  int _ix(double t) {
    final ts = _run!.t;
    var lo = 0, hi = ts.length - 1;
    while (lo < hi) {
      final m = (lo + hi) >> 1;
      if ((ts[m].isNaN ? -1e18 : ts[m]) < t) {
        lo = m + 1;
      } else {
        hi = m;
      }
    }
    if (lo > 0 && (t - ts[lo - 1]).abs() < (ts[lo] - t).abs()) return lo - 1;
    return lo;
  }

  void _zoom(double f, double around) {
    final span = ((_t1 - _t0) * f).clamp(0.5, _tMax - _tMin);
    final p = ((around - _t0) / (_t1 - _t0)).clamp(0.0, 1.0);
    var a = around - span * p;
    a = a.clamp(_tMin, _tMax - span);
    setState(() {
      _t0 = a;
      _t1 = a + span;
    });
  }

  void _pan(double dt) {
    final span = _t1 - _t0;
    final a = (_t0 + dt).clamp(_tMin, _tMax - span);
    setState(() {
      _t0 = a;
      _t1 = a + span;
    });
  }

  /// เวลาแบบละเอียด นาที:วินาที.มิลลิวินาที
  String _fmtMs(double t) {
    final s = t - _tMin;
    final m = s ~/ 60;
    return '$m:${(s - m * 60).toStringAsFixed(3).padLeft(6, '0')}';
  }

  String _fmt(double t) {
    final s = t - _tMin;
    final m = s ~/ 60;
    return '$m:${(s - m * 60).toStringAsFixed(1).padLeft(4, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.hub.settings;
    final r = _run;
    return Scaffold(
      appBar: AppBar(
        title: Text(r == null ? 'ดู log (Time plot)' : 'ดู log · ${r.name} (${r.source})'),
        actions: [
          if (r != null)
            TextButton.icon(
              icon: const Icon(Icons.zoom_out_map),
              label: const Text('ดูทั้งไฟล์'),
              onPressed: () => setState(() {
                _t0 = _tMin;
                _t1 = _tMax;
              }),
            ),
          if (r != null)
            TextButton.icon(
              icon: const Icon(Icons.description_outlined),
              label: const Text('รายงาน'),
              onPressed: () async {
                final f = await RunReport.build(r.file, s);
                if (f != null) await RunReport.open(f);
              },
            ),
          if (r != null) ...[
            const Text('← → ก้าวละ', style: TextStyle(color: Colors.white60, fontSize: 13)),
            const SizedBox(width: 6),
            DropdownButton<int>(
              value: _stepMs,
              underline: const SizedBox(),
              items: [
                const DropdownMenuItem(value: 0, child: Text('1 แถวข้อมูล')),
                for (final ms in const [5, 10, 20, 25, 50, 100, 200, 500, 1000]) DropdownMenuItem(value: ms, child: Text('$ms ms')),
              ],
              onChanged: (v) => setState(() => _stepMs = v ?? 0),
            ),
            const SizedBox(width: 8),
          ],
          IconButton(tooltip: tr('รีเฟรชรายการ'), icon: const Icon(Icons.refresh), onPressed: _scan),
        ],
      ),
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ---- ไฟล์
        SizedBox(
          width: 230,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.folder_open, size: 18),
                label: const Text('เปิดไฟล์อื่น (Hondata ฯลฯ)'),
                onPressed: _more,
              ),
            ),
            Expanded(
              child: ListView(children: [
                for (final g in _groups().entries)
                  ExpansionTile(
                    key: PageStorageKey('grp_${g.key}'),
                    dense: true,
                    initiallyExpanded: g.key.isNotEmpty && g.key != '\u0000extra' && g.key != LogRun.importDir || g.value.any((f) => f.path == r?.file.path) || _groups().length == 1,
                    leading: Icon(g.key == '\u0000extra' || g.key == LogRun.importDir ? Icons.file_open_outlined : (g.key.isEmpty ? Icons.folder_outlined : Icons.directions_car), size: 20),
                    title: Text(g.key == '\u0000extra' ? 'ไฟล์ที่เปิดเพิ่ม' : (g.key.isEmpty ? 'ไม่ระบุรถ' : g.key),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                    subtitle: Text('${g.value.length} ไฟล์', style: const TextStyle(fontSize: 11)),
                    tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                    childrenPadding: EdgeInsets.zero,
                    children: [
                      for (final f in g.value)
                        ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.only(left: 22, right: 8),
                          selected: r?.file.path == f.path,
                          title: Text(
                              LogRun.base(f.path)
                                  .replaceFirst(RegExp(r'^log_'), '')
                                  .replaceFirst(RegExp(r'\.csv$', caseSensitive: false), '')
                                  .replaceFirst(g.key.isEmpty || g.key == '\u0000extra' ? '\u0000' : '${g.key}_', ''),
                              maxLines: 2),
                          subtitle: Text('${(f.lengthSync() / 1024).toStringAsFixed(0)} KB'),
                          onTap: () => _open(f),
                        ),
                    ],
                  ),
              ]),
            ),
          ]),
        ),
        const VerticalDivider(width: 1),
        // ---- กราฟ
        Expanded(
          child: r == null
              ? Center(
                  child: _loading
                      ? const CircularProgressIndicator()
                      : const Text('เลือกไฟล์ทางซ้าย', style: TextStyle(color: Colors.white54)),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  // Logger Layout
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                    child: Row(children: [
                      const Text('Logger Layout', style: TextStyle(color: Colors.white60, fontSize: 13)),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: LogLayouts.all(s).any((x) => x.name == s.logLayout) ? s.logLayout : kLogLayoutsBuiltIn.first.name,
                        isDense: true,
                        items: [for (final l in LogLayouts.all(s)) DropdownMenuItem(value: l.name, child: Text(l.name))],
                        onChanged: (v) => _useLayout(v ?? kLogLayoutsBuiltIn.first.name),
                      ),
                      IconButton(
                        tooltip: tr('แก้ / บันทึก Layout (ตั้งชื่อเอง)'),
                        icon: const Icon(Icons.dashboard_customize_outlined, size: 20),
                        onPressed: _editLayout,
                      ),
                      if (LogLayouts.user(s).any((x) => x.name == s.logLayout))
                        IconButton(
                          tooltip: tr('ลบ Layout นี้'),
                          icon: const Icon(Icons.delete_outline, size: 20),
                          onPressed: () {
                            LogLayouts.remove(s, s.logLayout);
                            _useLayout(s.logLayout);
                          },
                        ),
                      const Spacer(),
                      GraphStyleButton(s: s, compact: true),
                    ]),
                  ),
                  // เลือกค่า
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
                    child: Wrap(spacing: 6, runSpacing: 4, children: [
                      for (final m in (r.cols.keys.toList()..sort((a, b) => (a < 0 ? 1000 - a : a).compareTo(b < 0 ? 1000 - b : b))))
                        if (m != extraIx('AFRT'))
                          GestureDetector(
                            onSecondaryTap: () => _pickColor(m),
                            onLongPress: () => _pickColor(m),
                            child: FilterChip(
                              visualDensity: VisualDensity.compact,
                              showCheckmark: false,
                              avatar: _chan.contains(m) ? CircleAvatar(radius: 6, backgroundColor: _colOf(m)) : null,
                              label: Text(mLabel(m, s), style: const TextStyle(fontSize: 12)),
                              tooltip: tr('คลิกขวา = เปลี่ยนสีเส้น'),
                              selected: _chan.contains(m),
                              onSelected: (v) => setState(() => _panels = v
                                  ? [..._panels, [m]]
                                  : [for (final p in _panels) p.where((x) => x != m).toList()].where((p) => p.isNotEmpty).toList()),
                            ),
                          ),
                    ]),
                  ),
                  Expanded(
                    child: _chan.isEmpty
                        ? const Center(child: Text('เลือกค่าที่จะดูด้านบน', style: TextStyle(color: Colors.white54)))
                        : LayoutBuilder(builder: (context, box) {
                            const l = 8.0, rr = 8.0;
                            final w = box.maxWidth - l - rr;
                            double tAt(double x) => _t0 + ((x - l) / w).clamp(0.0, 1.0) * (_t1 - _t0);
                            return Listener(
                              onPointerSignal: (e) {
                                if (e is PointerScrollEvent) _zoom(e.scrollDelta.dy > 0 ? 1.25 : 0.8, tAt(e.localPosition.dx));
                              },
                              child: GestureDetector(
                                onTapUp: (d) => setState(() {
                                  _pinned = !_pinned;
                                  _cur = tAt(d.localPosition.dx);
                                }),
                                onHorizontalDragUpdate: (d) => _pan(-d.delta.dx / w * (_t1 - _t0)),
                                child: MouseRegion(
                                  onHover: (e) {
                                    if (!_pinned) setState(() => _cur = tAt(e.localPosition.dx));
                                  },
                                  child: CustomPaint(
                                    size: Size(box.maxWidth, box.maxHeight),
                                    painter: _StripsPainter(
                                      run: r,
                                      panels: _panels,
                                      smooth: smoothWin(s),
                                      lineW: lineW(s),
                                      cursorW: cursorW(s),
                                      t0: _t0,
                                      t1: _t1,
                                      cur: _cur,
                                      curIx: _cur == null ? null : _ix(_cur!),
                                      s: s,
                                      fmt: _fmt,
                                      pinned: _pinned,
                                      colOf: _colOf,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                  ),
                  // Navigator
                  SizedBox(
                    height: 64,
                    child: LayoutBuilder(builder: (context, box) {
                      const l = 8.0;
                      final w = box.maxWidth - 16;
                      double tAt(double x) => _tMin + ((x - l) / w).clamp(0.0, 1.0) * (_tMax - _tMin);
                      void center(double x) {
                        final span = _t1 - _t0;
                        final a = (tAt(x) - span / 2).clamp(_tMin, _tMax - span);
                        setState(() {
                          _t0 = a;
                          _t1 = a + span;
                        });
                      }

                      return GestureDetector(
                        onTapDown: (d) => center(d.localPosition.dx),
                        onPanUpdate: (d) => center(d.localPosition.dx),
                        child: CustomPaint(
                          size: Size(box.maxWidth, 64),
                          painter: _NavPainter(run: r, tMin: _tMin, tMax: _tMax, t0: _t0, t1: _t1, fmt: _fmt),
                        ),
                      );
                    }),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(8, 2, 8, 6),
                    child: Text('ชี้ = ดูค่า · คลิก = ปักเคอร์เซอร์/ปลด · ลูกกลิ้ง = ซูม · ลากซ้ายขวา = เลื่อน · Navigator ด้านล่าง = กระโดดไปช่วงนั้น',
                        style: TextStyle(fontSize: 11.5, color: Colors.white54)),
                  ),
                ]),
        ),
        // ---- ตารางค่า
        if (r != null) ...[
          const VerticalDivider(width: 1),
          SizedBox(width: 250, child: _params(r, s)),
        ],
      ]),
    );
  }

  Widget _params(LogRun r, dynamic s) {
    final i = _cur == null ? null : _ix(_cur!);
    final keys = r.cols.keys.toList()..sort((a, b) => (a < 0 ? 1000 - a : a).compareTo(b < 0 ? 1000 - b : b));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: const Color(0xFF1A1A1A),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Parameter List', style: TextStyle(fontWeight: FontWeight.w900)),
          Text(i == null ? 'เลื่อนเมาส์บนกราฟ' : 'เวลา ${_fmtMs(_cur ?? r.t[i])}${_pinned ? '  (ปักไว้)' : ''}',
              style: const TextStyle(fontSize: 12, color: Colors.white60)),
          if (i != null && r.status.length > i && r.status[i].isNotEmpty)
            Text(r.status[i], style: const TextStyle(fontSize: 12, color: Color(0xFFFFD200))),
        ]),
      ),
      Expanded(
        child: ListView(children: [
          for (final m in keys)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: Row(children: [
                if (_chan.contains(m))
                  InkWell(
                    onTap: () => _pickColor(m),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: CircleAvatar(radius: 6, backgroundColor: _colOf(m)),
                    ),
                  ),
                Expanded(
                  child: Text(mLabel(m, widget.hub.settings),
                      style: TextStyle(fontSize: 12.5, color: _chan.contains(m) ? _colOf(m) : Colors.white70)),
                ),
                Text(
                  i == null || r.cols[m]!.length <= i || r.cols[m]![i].isNaN
                      ? '-'
                      : '${r.cols[m]![i].toStringAsFixed(mDec(m))} ${mUnit(m, widget.hub.settings)}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ]),
            ),
        ]),
      ),
    ]);
  }
}

class _StripsPainter extends CustomPainter {
  _StripsPainter({
    required this.run,
    required this.panels,
    required this.t0,
    required this.t1,
    required this.cur,
    required this.curIx,
    required this.s,
    required this.fmt,
    required this.pinned,
    required this.colOf,
    this.smooth = 1,
    this.lineW = 1.4,
    this.cursorW = 2,
  });
  final Color Function(int) colOf;
  final int smooth;
  final double lineW, cursorW;
  final LogRun run;
  final List<List<int>> panels;
  final double t0, t1;
  final double? cur;
  final int? curIx;
  final dynamic s;
  final String Function(double) fmt;
  final bool pinned;

  static const l = 8.0, r = 8.0, axisH = 18.0;

  void _txt(Canvas c, String t, Offset at, {Color col = Colors.white54, double size = 11, bool bold = false, Color? bg}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: col, fontSize: size, fontWeight: bold ? FontWeight.w800 : FontWeight.w400)),
      textDirection: TextDirection.ltr,
    )..layout();
    if (bg != null) c.drawRect(Rect.fromLTWH(at.dx - 3, at.dy - 1, tp.width + 6, tp.height + 2), Paint()..color = bg);
    tp.paint(c, at);
  }

  int _lower(List<double> ts, double t) {
    var lo = 0, hi = ts.length;
    while (lo < hi) {
      final m = (lo + hi) >> 1;
      if ((ts[m].isNaN ? -1e18 : ts[m]) < t) {
        lo = m + 1;
      } else {
        hi = m;
      }
    }
    return lo;
  }

  /// เส้นของค่าหนึ่งตัวในช่วงที่มองเห็น · จุดเยอะกว่าพิกเซล = ใช้ค่าต่ำสุด/สูงสุดต่อคอลัมน์ (ไม่หายแม้ซูมออก)
  Path _path(List<double> v, List<double> ts, int i0, int i1, double w, double Function(double) py) {
    final p = Path();
    final n = i1 - i0;
    double px(double t) => l + (t - t0) / (t1 - t0) * w;
    var pen = false;
    if (n <= w * 2) {
      for (var i = i0; i < i1; i++) {
        if (v[i].isNaN || ts[i].isNaN) {
          pen = false;
          continue;
        }
        final o = Offset(px(ts[i]), py(v[i]));
        pen ? p.lineTo(o.dx, o.dy) : p.moveTo(o.dx, o.dy);
        pen = true;
      }
      return p;
    }
    var col = -1;
    var lo = double.infinity, hi = -double.infinity;
    void flush() {
      if (col < 0 || !lo.isFinite) return;
      final x = l + col.toDouble();
      pen ? p.lineTo(x, py(lo)) : p.moveTo(x, py(lo));
      p.lineTo(x, py(hi));
      pen = true;
    }

    for (var i = i0; i < i1; i++) {
      if (v[i].isNaN || ts[i].isNaN) continue;
      final c = px(ts[i]).floor() - l.toInt();
      if (c != col) {
        flush();
        col = c;
        lo = double.infinity;
        hi = -double.infinity;
      }
      lo = math.min(lo, v[i]);
      hi = math.max(hi, v[i]);
    }
    flush();
    return p;
  }

  /// ค่าเฉลี่ยเคลื่อนที่ (เฉพาะช่วงที่มองเห็น) — เส้นไม่ยึกยัก
  static List<double> _smooth(List<double> v, int i0, int i1, int win) {
    final out = List<double>.filled(v.length, double.nan);
    final h = win ~/ 2;
    for (var i = i0; i < i1 && i < v.length; i++) {
      if (v[i].isNaN) continue;
      var sum = 0.0, n = 0;
      for (var k = math.max(0, i - h); k <= math.min(v.length - 1, i + h); k++) {
        final x = v[k];
        if (x.isNaN) continue;
        sum += x;
        n++;
      }
      out[i] = n == 0 ? double.nan : sum / n;
    }
    return out;
  }

  @override
  void paint(Canvas c, Size size) {
    final w = size.width - l - r;
    final ts = run.t;
    final i0 = math.max(0, _lower(ts, t0) - 1), i1 = math.min(ts.length, _lower(ts, t1) + 1);
    final n = panels.length;
    final hh = (size.height - axisH) / n;
    final grid = Paint()..color = const Color(0xFF242424);
    final sep = Paint()..color = const Color(0xFF3A3A3A);
    c.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), Paint()..color = const Color(0xFF0D0F14));
    // เส้นเวลา
    final span = t1 - t0;
    final step = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600].firstWhere((x) => span / x <= 12, orElse: () => 1200).toDouble();
    for (var t = (t0 / step).ceil() * step; t <= t1; t += step) {
      final x = l + (t - t0) / span * w;
      c.drawLine(Offset(x, 0), Offset(x, size.height - axisH), grid);
      _txt(c, fmt(t), Offset(x - 14, size.height - axisH + 2));
    }
    final afrT = run.cols[extraIx('AFRT')];
    final iAfr = metricIx('AFR');
    final ci = curIx;
    final cu = cur;
    for (var k = 0; k < n; k++) {
      final chans = panels[k];
      final top = k * hh;
      c.drawLine(Offset(0, top + hh), Offset(size.width, top + hh), sep);
      // เส้นกลางแถบ (50%) แบบ MegaLogViewer
      for (var x = l; x < size.width - r; x += 8) {
        c.drawLine(Offset(x, top + hh / 2), Offset(x + 3, top + hh / 2), grid);
      }
      var ly = top + 3.0;
      for (var j = 0; j < chans.length; j++) {
        final m = chans[j];
        final raw = run.cols[m];
        if (raw == null) continue;
        final v = smooth > 1 ? _smooth(raw, i0, i1, smooth) : raw;
        final over = m == iAfr && afrT != null && !chans.contains(extraIx('AFRT')) ? afrT : null;
        // สเกลแกนตั้งของแต่ละเส้น (จากช่วงที่มองเห็น)
        var lo = double.infinity, hi = -double.infinity;
        for (var i = i0; i < i1 && i < v.length; i++) {
          final x = v[i];
          if (x.isNaN || (m == iAfr && x > 22)) continue;
          lo = math.min(lo, x);
          hi = math.max(hi, x);
        }
        if (over != null) {
          for (var i = i0; i < i1 && i < over.length; i++) {
            if (!over[i].isNaN && over[i] < 22) {
              lo = math.min(lo, over[i]);
              hi = math.max(hi, over[i]);
            }
          }
        }
        if (!lo.isFinite) {
          lo = 0;
          hi = 1;
        }
        if (hi - lo < 1e-6) {
          hi += 0.5;
          lo -= 0.5;
        }
        final pad = (hi - lo) * 0.1;
        lo -= pad;
        hi += pad;
        double py(double x) => top + 4 + (hh - 8) * (1 - ((math.min(x, hi) - lo) / (hi - lo)).clamp(0.0, 1.0));
        final col = colOf(m);
        c.save();
        c.clipRect(Rect.fromLTWH(l, top, w, hh));
        if (over != null) {
          c.drawPath(
              _path(over, ts, i0, math.min(i1, over.length), w, py),
              Paint()
                ..color = const Color(0xFF2F5FD0)
                ..style = PaintingStyle.stroke
                ..strokeWidth = lineW + 0.2);
        }
        c.drawPath(
            _path(v, ts, i0, math.min(i1, v.length), w, py),
            Paint()
              ..color = col
              ..style = PaintingStyle.stroke
              ..strokeWidth = lineW);
        c.restore();
        // ป้ายชื่อ + ค่าที่เคอร์เซอร์ (ซ้าย) · ต่ำสุด/สูงสุด/เฉลี่ย ในช่วงที่เห็น (ขวา) — เรียงลงทีละเส้น
        String val(List<double> a) => ci == null || ci >= a.length || a[ci].isNaN ? '' : a[ci].toStringAsFixed(mDec(m));
        final unit = mUnit(m, s);
        if (ly < top + hh - 14) {
          _txt(c, '${mLabel(m, s)}${unit.isEmpty ? '' : ' ($unit)'}   ${val(raw)}', Offset(l + 6, ly),
              col: col, size: 12, bold: true, bg: const Color(0xCC0D0F14));
          var mn = double.infinity, mx = -double.infinity, sum = 0.0, cnt = 0;
          for (var i = i0; i < i1 && i < raw.length; i++) {
            final x = raw[i];
            if (x.isNaN || ts[i].isNaN || ts[i] < t0 || ts[i] > t1) continue;
            mn = math.min(mn, x);
            mx = math.max(mx, x);
            sum += x;
            cnt++;
          }
          if (cnt > 0) {
            final d = mDec(m);
            final stat = TextPainter(
              text: TextSpan(style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700), children: [
                TextSpan(text: '▼ ${mn.toStringAsFixed(d)}   ', style: TextStyle(color: chans.length > 1 ? col : const Color(0xFF5AA8FF))),
                TextSpan(text: '▲ ${mx.toStringAsFixed(d)}   ', style: TextStyle(color: chans.length > 1 ? col : const Color(0xFFFF5A5A))),
                TextSpan(text: '⌀ ${(sum / cnt).toStringAsFixed(d)}', style: TextStyle(color: chans.length > 1 ? col : const Color(0xFFFFA53D))),
              ]),
              textDirection: TextDirection.ltr,
            )..layout();
            final at = Offset(size.width - r - stat.width - 6, ly);
            c.drawRect(Rect.fromLTWH(at.dx - 3, at.dy - 1, stat.width + 6, stat.height + 2), Paint()..color = const Color(0xCC0D0F14));
            stat.paint(c, at);
          }
          ly += 16;
          if (over != null && ly < top + hh - 14) {
            _txt(c, 'AFR เป้าหมาย   ${val(over)}', Offset(l + 6, ly), col: const Color(0xFF6E9BFF), size: 11.5, bg: const Color(0xCC0D0F14));
            ly += 15;
          }
        }
        if (chans.length == 1) {
          _txt(c, '${lo.toStringAsFixed(mDec(m))} – ${hi.toStringAsFixed(mDec(m))}', Offset(size.width - r - 90, top + hh - 15), size: 10);
        }
        // จุด + บนเส้นตรงเคอร์เซอร์
        if (ci != null && cu != null && ci < v.length && !v[ci].isNaN && cu >= t0 && cu <= t1) {
          final x = l + (cu - t0) / (t1 - t0) * w, y = py(v[ci]);
          final pp = Paint()
            ..color = const Color(0xFFFFE000)
            ..strokeWidth = 2;
          c.drawLine(Offset(x - 6, y), Offset(x + 6, y), pp);
          c.drawLine(Offset(x, y - 6), Offset(x, y + 6), pp);
        }
      }
    }
    // เคอร์เซอร์
    if (cu != null && cu >= t0 && cu <= t1) {
      final x = l + (cu - t0) / span * w;
      c.drawLine(
          Offset(x, 0),
          Offset(x, size.height - axisH),
          Paint()
            ..color = pinned ? const Color(0xFFFFD200) : const Color(0xAAFFD200)
            ..strokeWidth = pinned ? cursorW : 1.2);
    }
  }

  @override
  bool shouldRepaint(_StripsPainter o) => true;
}

class _NavPainter extends CustomPainter {
  _NavPainter({required this.run, required this.tMin, required this.tMax, required this.t0, required this.t1, required this.fmt});
  final LogRun run;
  final double tMin, tMax, t0, t1;
  final String Function(double) fmt;

  @override
  void paint(Canvas c, Size size) {
    const l = 8.0;
    final w = size.width - 16, h = size.height - 16;
    c.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), Paint()..color = const Color(0xFF101822));
    final v = run.col('RPM').isNotEmpty ? run.col('RPM') : (run.cols.values.isEmpty ? const <double>[] : run.cols.values.first);
    final ts = run.t;
    var hi = 1.0;
    for (final x in v) {
      if (!x.isNaN) hi = math.max(hi, x);
    }
    // ค่าสูงสุดต่อคอลัมน์ (ภาพรวมทั้งไฟล์)
    final cols = List<double>.filled(w.ceil() + 1, double.nan);
    for (var i = 0; i < v.length && i < ts.length; i++) {
      if (v[i].isNaN || ts[i].isNaN) continue;
      final k = ((ts[i] - tMin) / (tMax - tMin) * w).floor().clamp(0, cols.length - 1);
      if (cols[k].isNaN || v[i] > cols[k]) cols[k] = v[i];
    }
    final p = Path()..moveTo(l, 4 + h);
    for (var k = 0; k < cols.length; k++) {
      final y = cols[k].isNaN ? 4 + h : 4 + h * (1 - cols[k] / hi);
      p.lineTo(l + k.toDouble(), y);
    }
    p
      ..lineTo(l + w, 4 + h)
      ..close();
    c.drawPath(p, Paint()..color = const Color(0xFF2A78D6));
    // ช่วงที่กำลังดู
    final a = l + (t0 - tMin) / (tMax - tMin) * w, b = l + (t1 - tMin) / (tMax - tMin) * w;
    c.drawRect(Rect.fromLTRB(a, 2, math.max(b, a + 3), size.height - 12), Paint()..color = const Color(0x40FFFFFF));
    c.drawRect(
        Rect.fromLTRB(a, 2, math.max(b, a + 3), size.height - 12),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    final tp = TextPainter(
      text: TextSpan(text: 'Navigator · ${fmt(tMin)} – ${fmt(tMax)}', style: const TextStyle(color: Colors.white54, fontSize: 10)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(l + 4, size.height - 13));
  }

  @override
  bool shouldRepaint(_NavPainter o) => true;
}
