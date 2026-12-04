// ดู log แบบ Time plot (Windows) — แถบหลายค่าเรียงตามเวลา · เคอร์เซอร์ + ตารางค่าด้านขวา · Navigator ด้านล่าง
import 'dart:async';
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
import 'styled_tile.dart' show StyledTile, tileMenu;

class LogViewerPage extends StatefulWidget {
  const LogViewerPage({super.key, required this.hub, this.mega = false});
  final DataHub hub;

  /// true = หน้า MegaLog (หน้าตาแบบ MegaLogViewer: Quick Views ซ้าย · มาตรวัดทุกค่าด้านล่าง · เล่นย้อน log)
  final bool mega;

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
  // ---- MegaLog
  Timer? _play;
  int _speed = 100; // % ความเร็วเล่น
  bool _showFiles = true; // แถบซ้าย: ไฟล์ / Quick Views
  Map<int, (double, double)> _rng = const {}; // ต่ำสุด-สูงสุดทั้งไฟล์ (ไว้ทำมาตรวัด)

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
    _play?.cancel();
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
    } else if (k == LogicalKeyboardKey.space && widget.mega) {
      _togglePlay();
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
      _stop();
      _showFiles = false;
      _rng = {
        for (final e in r.cols.entries)
          e.key: () {
            var lo = double.infinity, hi = -double.infinity;
            for (final x in e.value) {
              if (x.isNaN) continue;
              if (x < lo) lo = x;
              if (x > hi) hi = x;
            }
            return lo.isFinite ? (lo, hi) : (0.0, 1.0);
          }(),
      };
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
    if (widget.mega) return _buildMega(context);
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
            Expanded(child: _fileList(r)),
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
                        : _plot(r, s)
                  ),
                  // Navigator
                  _nav(r, 64),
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


  Widget _fileList(LogRun? r) => ListView(children: [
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
    ]);

  // =================== MegaLog (หน้าตาแบบ MegaLogViewer) ===================
  void _stop() {
    _play?.cancel();
    _play = null;
  }

  /// เล่น log ตามเวลาจริง (× ความเร็ว) · เส้นเหลืองวิ่ง กราฟเลื่อนตามเมื่อถึงขอบ
  void _togglePlay() {
    if (_run == null) return;
    if (_play != null) {
      setState(_stop);
      return;
    }
    if (_cur == null || _cur! >= _tMax) _cur = _t0;
    _pinned = true;
    _play = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted) return;
      final c = (_cur ?? _t0) + 0.05 * _speed / 100;
      setState(() {
        if (c >= _tMax) {
          _cur = _tMax;
          _stop();
          return;
        }
        _cur = c;
        if (c > _t1 || c < _t0) {
          final span = _t1 - _t0;
          final a = (c - span * 0.1).clamp(_tMin, _tMax - span);
          _t0 = a;
          _t1 = a + span;
        }
      });
    });
    setState(() {});
  }

  void _jump(int dir) {
    // |◀ ▶| = ต้น / ท้ายไฟล์
    setState(() {
      _stop();
      final span = _t1 - _t0;
      if (dir < 0) {
        _t0 = _tMin;
        _t1 = _tMin + span;
        _cur = _tMin;
      } else {
        _t1 = _tMax;
        _t0 = _tMax - span;
        _cur = _tMax;
      }
      _pinned = true;
    });
  }

  List<int> _avail(LogRun r) =>
      r.cols.keys.where((m) => m != extraIx('AFRT')).toList()..sort((a, b) => (a < 0 ? 1000 - a : a).compareTo(b < 0 ? 1000 - b : b));

  Widget _buildMega(BuildContext context) {
    final s = widget.hub.settings;
    final r = _run;
    final layouts = LogLayouts.all(s);
    final curL = layouts.any((x) => x.name == s.logLayout) ? s.logLayout : kLogLayoutsBuiltIn.first.name;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        toolbarHeight: 44,
        title: Text(r == null ? 'MegaLog' : 'MegaLog · ${r.name} (${r.source})', style: const TextStyle(fontSize: 16)),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.folder_open, size: 18),
            label: const Text('เปิดไฟล์อื่น'),
            onPressed: _more,
          ),
          if (r != null)
            TextButton.icon(
              icon: const Icon(Icons.description_outlined, size: 18),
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
          ],
          GraphStyleButton(s: s, compact: true),
          IconButton(tooltip: tr('รีเฟรชรายการ'), icon: const Icon(Icons.refresh), onPressed: _scan),
        ],
      ),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ---- แท็บ Logger Layout (Default · Tuning · L-Series ...)
        Container(
          color: const Color(0xFF15181E),
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
          child: Row(children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final l in layouts)
                    Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: InkWell(
                        onTap: () => _useLayout(l.name),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: l.name == curL ? const Color(0xFF2E3644) : const Color(0xFF1C2028),
                            border: Border(top: BorderSide(color: l.name == curL ? const Color(0xFF3D8BFF) : Colors.transparent, width: 3)),
                          ),
                          child: Text(l.name,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: l.name == curL ? Colors.white : Colors.white60)),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            IconButton(
              tooltip: tr('แก้ / บันทึก Layout (ตั้งชื่อเอง)'),
              icon: const Icon(Icons.dashboard_customize_outlined, size: 20),
              onPressed: r == null ? null : _editLayout,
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
          ]),
        ),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(width: 230, child: _side(r, s)),
            const VerticalDivider(width: 1),
            Expanded(
              child: r == null
                  ? Center(
                      child: _loading
                          ? const CircularProgressIndicator()
                          : const Text('เลือกไฟล์ทางซ้าย', style: TextStyle(color: Colors.white54)),
                    )
                  : _chan.isEmpty
                      ? const Center(child: Text('เพิ่มค่าใน Quick Views ทางซ้าย', style: TextStyle(color: Colors.white54)))
                      : _plot(r, s),
            ),
          ]),
        ),
        if (r != null) ...[
          _nav(r, 34),
          _status(r),
          SizedBox(height: 196, child: _gauges(r, s)),
        ],
      ]),
    );
  }

  /// แถบซ้าย: สลับ ไฟล์ / Quick Views
  Widget _side(LogRun? r, dynamic s) {
    final files = _showFiles || r == null;
    Widget tab(String t, bool on, VoidCallback f) => Expanded(
          child: InkWell(
            onTap: f,
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 7),
              color: on ? const Color(0xFF2E3644) : const Color(0xFF15181E),
              child: Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.white : Colors.white54)),
            ),
          ),
        );
    return Container(
      color: const Color(0xFF101318),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          tab('ไฟล์', files, () => setState(() => _showFiles = true)),
          tab('Quick Views', !files, () => setState(() => _showFiles = r == null)),
        ]),
        Expanded(child: files ? _fileList(r) : _quickViews(r!, s)),
      ]),
    );
  }

  Widget _quickViews(LogRun r, dynamic s) {
    final avail = _avail(r);
    Widget pick(Widget child, void Function(int) on, {List<int> skip = const []}) => PopupMenuButton<int>(
          tooltip: tr('เลือกค่า'),
          itemBuilder: (_) => [
            for (final m in avail)
              if (!skip.contains(m))
                PopupMenuItem(
                  value: m,
                  height: 32,
                  child: Row(children: [
                    CircleAvatar(radius: 5, backgroundColor: _colOf(m)),
                    const SizedBox(width: 8),
                    Text(mLabel(m, s)),
                  ]),
                ),
          ],
          onSelected: on,
          child: child,
        );
    return ListView(padding: const EdgeInsets.fromLTRB(6, 6, 6, 12), children: [
      for (var k = 0; k < _panels.length; k++) ...[
        Row(children: [
          Text('Graph ${k + 1}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const Spacer(),
          PopupMenuButton<String>(
            tooltip: tr('จัดการกราฟนี้'),
            icon: const Icon(Icons.more_horiz, size: 20),
            itemBuilder: (_) => [
              if (k > 0) const PopupMenuItem(value: 'up', child: Text('ย้ายขึ้น')),
              if (k < _panels.length - 1) const PopupMenuItem(value: 'down', child: Text('ย้ายลง')),
              const PopupMenuItem(value: 'del', child: Text('ลบกราฟนี้')),
            ],
            onSelected: (v) => setState(() {
              if (v == 'up') _panels.insert(k - 1, _panels.removeAt(k));
              if (v == 'down') _panels.insert(k + 1, _panels.removeAt(k));
              if (v == 'del') _panels.removeAt(k);
            }),
          ),
        ]),
        for (var j = 0; j < _panels[k].length; j++)
          Container(
            margin: const EdgeInsets.only(bottom: 3),
            decoration: BoxDecoration(color: const Color(0xFF1E232C), border: Border.all(color: const Color(0xFF303846))),
            child: Row(children: [
              Expanded(
                child: pick(
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 2, 6),
                    child: Row(children: [
                      Expanded(
                        child: Text(mLabel(_panels[k][j], s),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                      ),
                      const Icon(Icons.arrow_drop_down, size: 20, color: Colors.white54),
                    ]),
                  ),
                  (m) => setState(() => _panels[k][j] = m),
                  skip: _panels[k],
                ),
              ),
              InkWell(
                onTap: () => _pickColor(_panels[k][j]),
                child: Tooltip(
                  message: tr('เปลี่ยนสีเส้น'),
                  child: Container(width: 14, height: 14, margin: const EdgeInsets.symmetric(horizontal: 4), color: _colOf(_panels[k][j])),
                ),
              ),
              InkWell(
                onTap: () => setState(() {
                  _panels[k].removeAt(j);
                  if (_panels[k].isEmpty) _panels.removeAt(k);
                }),
                child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close, size: 16, color: Colors.white38)),
              ),
            ]),
          ),
        pick(
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
            child: Row(children: [
              Icon(Icons.add, size: 16, color: Colors.white54),
              SizedBox(width: 4),
              Text('เพิ่มค่าในกราฟนี้', style: TextStyle(fontSize: 12.5, color: Colors.white54)),
            ]),
          ),
          (m) => setState(() => _panels[k].add(m)),
          skip: _panels[k],
        ),
        const SizedBox(height: 8),
      ],
      pick(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          child: Row(children: [
            Icon(Icons.add_chart, size: 18, color: Color(0xFF3D8BFF)),
            SizedBox(width: 6),
            Text('เพิ่ม Graph', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF3D8BFF))),
          ]),
        ),
        (m) => setState(() => _panels.add([m])),
      ),
    ]);
  }

  /// แถบสถานะ: Record x of N · Zoom · ความเร็วเล่น · ปุ่มเล่น
  Widget _status(LogRun r) {
    final n = r.t.length;
    final i = _cur == null ? 0 : _ix(_cur!);
    final zoom = (_tMax - _tMin) / math.max(1e-6, _t1 - _t0);
    Widget b(IconData ic, String tip, VoidCallback f) =>
        IconButton(visualDensity: VisualDensity.compact, iconSize: 20, tooltip: tip, icon: Icon(ic), onPressed: f);
    return Container(
      color: const Color(0xFF15181E),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(children: [
        Text('Record $i of ${n - 1}  ·  Zoom: ${zoom.toStringAsFixed(2)}x  ·  ${tr('เวลา')} ${_fmtMs(_cur ?? _t0)}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        const Spacer(),
        b(Icons.first_page, tr('ไปต้นไฟล์'), () => _jump(-1)),
        b(_play != null ? Icons.pause : Icons.play_arrow, tr('เล่น / หยุด (Space)'), _togglePlay),
        b(Icons.last_page, tr('ไปท้ายไฟล์'), () => _jump(1)),
        const SizedBox(width: 6),
        const Text('Play speed', style: TextStyle(color: Colors.white60, fontSize: 13)),
        const SizedBox(width: 6),
        DropdownButton<int>(
          value: _speed,
          isDense: true,
          underline: const SizedBox(),
          items: [for (final v in const [10, 25, 50, 100, 200, 400, 800]) DropdownMenuItem(value: v, child: Text('$v%'))],
          onChanged: (v) => setState(() => _speed = v ?? 100),
        ),
        b(Icons.zoom_in, tr('ซูมเข้า (↑)'), () => _zoom(0.8, _cur ?? (_t0 + _t1) / 2)),
        b(Icons.zoom_out, tr('ซูมออก (↓)'), () => _zoom(1.25, _cur ?? (_t0 + _t1) / 2)),
        b(Icons.zoom_out_map, tr('ดูทั้งไฟล์ (Home)'), () => setState(() {
              _t0 = _tMin;
              _t1 = _tMax;
            })),
      ]),
    );
  }

  /// มาตรวัดทุกค่าในไฟล์ (ค่าที่เส้นเหลือง) · เปิดสไตล์ช่อง A–F = ใช้ช่องแบบใหม่แทน
  Widget _gauges(LogRun r, dynamic s) {
    final i = _cur == null ? null : _ix(_cur!);
    final keys = _avail(r);
    double? at(int m) {
      final v = r.cols[m]!;
      return i == null || i >= v.length || v[i].isNaN ? null : v[i];
    }

    String txt(int m) => at(m)?.toStringAsFixed(mDec(m)) ?? 'NaN';
    return LayoutBuilder(builder: (context, box) {
      final tiles = s.tileStyleOn as bool;
      final cols = math.max(1, (box.maxWidth / (tiles ? 200 : 300)).floor());
      final w = (box.maxWidth - 8) / cols - 4;
      return Container(
        color: const Color(0xFF0B0D11),
        padding: const EdgeInsets.all(4),
        child: SingleChildScrollView(
          child: Wrap(spacing: 4, runSpacing: 4, children: [
            for (final m in keys)
              if (tiles)
                GestureDetector(
                  onSecondaryTapDown: (d) => tileMenu(context, d.globalPosition, s, _mName(m), mLabel(m, s), () => _pickColor(m)),
                  onLongPressStart: (d) => tileMenu(context, d.globalPosition, s, _mName(m), mLabel(m, s), () => _pickColor(m)),
                  child: StyledTile(
                    s: s,
                    name: _mName(m),
                    label: mLabel(m, s),
                    unit: mUnit(m, s),
                    value: at(m),
                    text: txt(m),
                    color: _colOf(m),
                    lo: _rng[m]?.$1 ?? 0,
                    hi: _rng[m]?.$2 ?? 1,
                    minMax: '',
                    history: i == null ? null : r.cols[m]!.sublist(math.max(0, i - 100), math.min(r.cols[m]!.length, i + 1)),
                    width: w,
                    height: 90,
                  ),
                )
              else
                GestureDetector(
                  onSecondaryTap: () => _pickColor(m),
                  child: Container(
                    width: w,
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(color: const Color(0xFF161A21), border: Border.all(color: const Color(0xFF2A303B))),
                    child: Row(children: [
                      SizedBox(
                        width: 62,
                        height: 36,
                        child: CustomPaint(
                          painter: _MiniGauge(
                            at(m) == null
                                ? null
                                : (((at(m)! - (_rng[m]?.$1 ?? 0)) / math.max(1e-9, (_rng[m]?.$2 ?? 1) - (_rng[m]?.$1 ?? 0))).clamp(0.0, 1.0)).toDouble(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('${mLabel(m, s)}: ${txt(m)}${at(m) == null || mUnit(m, s).isEmpty ? '' : ' ${mUnit(m, s)}'}',
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _chan.contains(m) ? _colOf(m) : Colors.white)),
                      ),
                    ]),
                  ),
                ),
          ]),
        ),
      );
    });
  }

  Widget _plot(LogRun r, dynamic s) => LayoutBuilder(builder: (context, box) {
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
                                      mega: widget.mega,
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
                          });

  Widget _nav(LogRun r, double h) => SizedBox(
                    height: h,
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
                          size: Size(box.maxWidth, h),
                          painter: _NavPainter(run: r, tMin: _tMin, tMax: _tMax, t0: _t0, t1: _t1, fmt: _fmt),
                        ),
                      );
                    }),
                  );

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
    this.mega = false,
  });
  final bool mega; // ป้ายแบบ MegaLogViewer: Max/Min ซ้าย · ค่า + ชื่อ ขวา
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
    c.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), Paint()..color = mega ? Colors.black : const Color(0xFF0D0F14));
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
        if (mega) {
          var mn = double.infinity, mx = -double.infinity;
          for (var i = i0; i < i1 && i < raw.length; i++) {
            final x = raw[i];
            if (x.isNaN || ts[i].isNaN || ts[i] < t0 || ts[i] > t1) continue;
            mn = math.min(mn, x);
            mx = math.max(mx, x);
          }
          final d = mDec(m);
          const bg = Color(0xCC000000);
          final rowH = 18.0;
          final nCh = chans.length;
          if (mn.isFinite && 3 + (j + 1) * rowH < hh / 2) {
            _txt(c, 'Max = ${mx.toStringAsFixed(d)}', Offset(l + 4, top + 3 + j * rowH), col: col, size: 13.5, bold: true, bg: bg);
            _txt(c, 'Min = ${mn.toStringAsFixed(d)}', Offset(l + 4, top + hh - 4 - (nCh - j) * rowH), col: col, size: 13.5, bold: true, bg: bg);
          }
          if (3 + (j + 1) * rowH < hh) {
            final v0 = val(raw);
            final tp = TextPainter(
              text: TextSpan(
                  text: '${v0.isEmpty ? 'NaN' : v0} ${mLabel(m, s)}${unit.isEmpty ? '' : ' ($unit)'}',
                  style: TextStyle(color: col, fontSize: 13.5, fontWeight: FontWeight.w800)),
              textDirection: TextDirection.ltr,
            )..layout();
            final at = Offset(size.width - r - tp.width - 6, top + 3 + j * rowH);
            c.drawRect(Rect.fromLTWH(at.dx - 3, at.dy - 1, tp.width + 6, tp.height + 2), Paint()..color = bg);
            tp.paint(c, at);
          }
        } else if (ly < top + hh - 14) {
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
        if (chans.length == 1 && !mega) {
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

/// มาตรวัดครึ่งวงกลมเล็ก (เขียว → เหลือง → แดง) แบบ MegaLogViewer · f = 0..1 ตามช่วงต่ำสุด-สูงสุดของไฟล์
class _MiniGauge extends CustomPainter {
  _MiniGauge(this.f);
  final double? f;
  @override
  void paint(Canvas c, Size sz) {
    final cx = sz.width / 2, cy = sz.height - 2, rad = math.min(sz.width / 2, sz.height) - 2;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: rad);
    const segs = [(0.0, 0.55, Color(0xFF2EC46D)), (0.55, 0.8, Color(0xFFF4C430)), (0.8, 1.0, Color(0xFFE5383B))];
    for (final (a, b, col) in segs) {
      c.drawArc(rect, math.pi + a * math.pi, (b - a) * math.pi, true, Paint()..color = col);
    }
    c.drawCircle(Offset(cx, cy), rad * 0.18, Paint()..color = Colors.black);
    final v = f;
    if (v == null) return;
    final ang = math.pi + v * math.pi;
    c.drawLine(
        Offset(cx, cy),
        Offset(cx + math.cos(ang) * rad * 0.95, cy + math.sin(ang) * rad * 0.95),
        Paint()
          ..color = Colors.black
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_MiniGauge o) => o.f != f;
}
