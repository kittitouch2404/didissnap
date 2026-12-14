// ดู log แบบ Time plot (Windows) — แถบหลายค่าเรียงตามเวลา · เคอร์เซอร์ + ตารางค่าด้านขวา · Navigator ด้านล่าง
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerScrollEvent, PointerDeviceKind, kPrimaryButton, kSecondaryMouseButton;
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
import 'dyno_page.dart';
import '../data/license.dart';
import 'fold_side.dart';
import 'ui_theme.dart';
import 'log_groups.dart' show logFileMenuArea;
import '../platform_info.dart' show kDesktop, kToyota;
import 'car_import.dart';

class LogViewerPage extends StatefulWidget {
  /// หน้า Live data ในหน้าปัด (embedded) วางเส้นเหลืองไว้ = ← → ใช้เลื่อนเส้น ไม่เปลี่ยนหน้า (dash_shell เช็กค่านี้)
  static bool embedPinned = false;

  const LogViewerPage({super.key, required this.hub, this.mega = false, this.live = false, this.embedded = false});

  /// true = อยู่ในหน้าหลัก (Prev / Next) — ไม่รับคีย์ลูกศร (ใช้เปลี่ยนหน้า)
  final bool embedded;
  final DataHub hub;

  /// true = ดูค่าสดแบบหน้า Timeplot (แถบแยกค่า · ข้อมูลจากรถตอนนี้ ย้อนดูได้ 10 นาที)
  final bool live;

  /// true = หน้า MultiLog (หน้าตาแบบ MegaLogViewer: Quick Views ซ้าย · มาตรวัดทุกค่าด้านล่าง · เล่นย้อน log)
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

  /// จำนวนค่าต่อ Graph (2–6) — ตั้งที่เดียว ใช้กับทุก Graph · ค่าที่เกินจำนวนนี้ซ่อนไว้ (เพิ่มจำนวนแล้วกลับมา)
  int get _n => widget.hub.settings.logSlots;
  List<int> _vis(List<int> p) => p.length > _n ? p.sublist(0, _n) : p;
  List<double> _ph = []; // ความสูงของแต่ละ Graph (สัดส่วน · 1 = ปกติ)
  double _w(int k) => k < _ph.length ? _ph[k] : 1.0;
  List<int> get _chan => [for (final p in _panels) ..._vis(p)];
  double _t0 = 0, _t1 = 1, _tMin = 0, _tMax = 1;
  // คลิกซ้ายลาก = เลือกช่วง → ปล่อย = ซูมเข้าช่วงนั้น · ดับเบิลคลิก = ซูมออกทั้งหมด
  double? _selA, _selB;
  double? _downX;
  bool _dragSel = false, _dragPan = false;
  bool _rcDown = false; // คลิกขวา (ไม่ลาก) = Graph Properties
  double _moved = 0;
  double? _cur; // เวลาที่เคอร์เซอร์ชี้
  bool _pinned = false;
  int _stepMs = 0; // ก้าวของ ← → : 0 = ทีละแถวข้อมูล · มากกว่า 0 = มิลลิวินาที
  bool _loading = false;
  // ---- MultiLog
  Timer? _play;
  int _speed = 100; // % ความเร็วเล่น
  bool _showFiles = true; // แถบซ้าย: ไฟล์ / Quick Views
  final _openG = <String>{}; // กลุ่มไฟล์ที่กางอยู่ (เข้าหน้า = หุบหมด)
  double? _gh; // ความสูงช่องเกจด้านล่าง (ลากปรับ · จำไว้)
  final _gsc = ScrollController();
  Map<int, (double, double)> _rng = const {}; // ต่ำสุด-สูงสุดทั้งไฟล์ (ไว้ทำมาตรวัด)
  final _stripCache = _StripCache(); // ภาพเส้นกราฟ (เลื่อนเส้นเหลืองไม่วาดใหม่)

  static final _defaults = ['RPM', 'SPEED', 'TPS', 'MAP', 'BOOST', 'AFR', 'TIMING', 'KNOCK', 'DUTY', 'F.TRIM', 'COOLANT', 'IAT', 'VOLT'];

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
    widget.hub.settings.addListener(_onSet);
    if (widget.live) {
      _liveT = Timer.periodic(const Duration(milliseconds: 100), (_) => _liveTick());
    } else {
      _scan();
    }
  }

  // ---------------- โหมดสด ----------------
  Timer? _liveT;
  bool _follow = true; // ขอบขวา = ตอนนี้ (เลื่อนตามเอง)
  double _win = 30; // ช่วงที่โชว์ (วินาที)
  final _seen = <int>{}; // ค่าที่เคยมีข้อมูล
  bool _autoLayout = true; // ยังไม่ได้เลือกค่าเอง → จัดตาม Layout ใหม่เมื่อมีค่าเพิ่ม

  bool _wasConn = false;

  void _liveTick() {
    if (!mounted) return;
    // ตัดการเชื่อมต่อ (F3 / หลุด) = เส้นหยุดนิ่งตรงนั้นเลย ไม่เลื่อนต่อ · ต่อใหม่ = กลับมาวิ่งสดเอง
    final conn = widget.hub.state == LinkState.connected;
    if (!conn) {
      if (_wasConn) setState(() => _follow = false);
      _wasConn = false;
      if (_run != null) return;
    } else if (!_wasConn) {
      _wasConn = true;
      if (_run != null && !_pinned) _follow = true;
    }
    final h = widget.hub.history, s = widget.hub.settings;
    final v = h.v;
    final len = v.isEmpty ? 0 : v[0].length;
    if (len < 2) return;
    final n0 = h.n - len;
    final t = List<double>.generate(len, (j) => (n0 + j) / History.hz);
    var grew = false;
    for (var i = 0; i < kGMetrics.length && i < v.length; i++) {
      if (!_seen.contains(i) && metricOn(kGMetrics[i], s) && v[i].isNotEmpty && !v[i].last.isNaN) {
        _seen.add(i);
        grew = true;
      }
    }
    final cols = <int, List<double>>{
      for (final i in _seen)
        if (v[i].length == len) i: List<double>.of(v[i]),
    };
    final r = LogRun(File('live'), tr('ค่าสด'), t, cols, const [], 'Live')..unitsApplied = true; // History แปลงหน่วยแล้ว
    setState(() {
      final first = _run == null;
      _run = r;
      _tMin = t.first;
      _tMax = math.max(t.last, t.first + 1);
      if (_follow) {
        _t1 = _tMax;
        _t0 = math.max(_tMin, _tMax - _win);
      } else {
        final span = _t1 - _t0;
        if (_t0 < _tMin) {
          _t0 = _tMin;
          _t1 = _tMin + span;
        }
      }
      if (first || (grew && _autoLayout)) _applyLayoutTo(r);
    });
  }

  void _goLive() => setState(() {
        _follow = true;
        _pinned = false;
        _cur = null;
        if (widget.embedded) LogViewerPage.embedPinned = false;
      });

  void _onSet() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _liveT?.cancel();
    _play?.cancel();
    _stripCache.pic?.dispose();
    widget.hub.settings.removeListener(_onSet);
    HardwareKeyboard.instance.removeHandler(_key);
    if (widget.embedded) LogViewerPage.embedPinned = false;
    super.dispose();
  }

  // ---- คีย์ลัด: ← → เส้นเหลืองทีละแถว (กราฟนิ่ง) · Ctrl + ← → เลื่อนกราฟ · ↑ ซูมเข้า · ↓ ซูมออก · Shift = ก้าวใหญ่ · Home = ดูทั้งไฟล์
  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return false;
    if (_run == null || !mounted || ModalRoute.of(context)?.isCurrent != true) return false;
    final k = e.logicalKey;
    if (widget.embedded) {
      // หน้า Live data ในหน้าปัด: ยังไม่ได้คลิกวางเส้น = ← → เปลี่ยนหน้าตามเดิม · วางเส้นแล้ว = ← → เลื่อนเส้น · Esc = เอาเส้นออก
      if (!_pinned) return false;
      if (k == LogicalKeyboardKey.escape) {
        setState(() {
          _pinned = false;
          _cur = null;
        });
        LogViewerPage.embedPinned = false;
        return true;
      }
      if (k != LogicalKeyboardKey.arrowLeft && k != LogicalKeyboardKey.arrowRight) return false;
    }
    if (k == LogicalKeyboardKey.escape && _selA != null) {
      setState(() => _selA = _selB = null);
      return true;
    }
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
    r?.applyUnits(); // แสดงตามหน่วยที่ตั้ง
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
    final e = extraIx(u);
    if (e != 0 && r.cols.containsKey(e)) return e;
    // ค่า Honda แบบก้อนในไฟล์ (H.xxxx) แทนชื่อในชุดสำเร็จ
    final hk = {'KNOCK': '2662:KNRTD', 'INJ': '2610:TOUT', 'DUTY': 'CALC:DUTY', 'VTS': '2612:VTS', 'VTEC': '2612:VTS', 'VTC': '2612:VTCANGL'}[u];
    if (hk != null) {
      final x = extraIx(hk);
      if (x != 0 && r.cols.containsKey(x)) return x;
    }
    // ค่าที่มาจาก Custom PID เช่น KNOCK → "KNOCK RTD" · INJ → "INJ MS" · DUTY → "INJ DUTY"
    final alias = {'KNOCK': 'KNOCK', 'INJ': 'INJ MS', 'DUTY': 'INJ DUTY'}[u] ?? u;
    for (final k in r.cols.keys) {
      if (k >= 0 && kGMetrics[k].custom != null && mLabel(k, widget.hub.settings).toUpperCase().contains(alias)) return k;
    }
    return null;
  }

  String _mName(int m) => mKey(m);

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
    _ph = [];
    _panels = [for (final x in p) x.length > 6 ? x.sublist(0, 6) : x]; // กราฟละไม่เกิน 6 ค่า (แสดงตาม "ค่าต่อ Graph")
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
              TextField(controller: name, decoration: InputDecoration(labelText: tr('ชื่อ Layout'), hintText: tr('เช่น GK Turbo ไดโน'))),
              const SizedBox(height: 8),
              Text('แต่ละแถบ = 1 กราฟ ใส่ได้หลายค่า (ซ้อนกันคนละสเกล)', style: TextStyle(fontSize: 12, color: Ui.text3)),
              const SizedBox(height: 4),
              Expanded(
                child: ListView(children: [
                  for (var k = 0; k < panels.length; k++)
                    Card(
                      color: Ui.cellHas,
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
                                constraints: const BoxConstraints(maxWidth: 520),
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
      if (widget.live) {
        _win = span;
        if (_follow) {
          _t1 = _tMax;
          _t0 = math.max(_tMin, _tMax - span);
        }
      }
    });
  }

  void _pan(double dt) {
    final span = _t1 - _t0;
    final a = (_t0 + dt).clamp(_tMin, _tMax - span);
    setState(() {
      _t0 = a;
      _t1 = a + span;
      if (widget.live) _follow = _t1 >= _tMax - 0.05; // เลื่อนย้อนดู = หยุดตาม · ลากกลับมาขอบขวา = ตามต่อ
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
    final live = widget.live;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        toolbarHeight: widget.embedded ? 44 : null,
        // แอนดรอยด์ (หน้าในจอรถ): เว้นที่ให้ไฟสถานะมุมซ้ายบน / ปุ่ม MENU มุมขวาบน
        titleSpacing: widget.embedded && !kDesktop ? 130 : null,
        title: Text(live ? 'Live data' : (r == null ? 'Timeplot' : 'Timeplot · ${r.name} (${r.source})')),
        actions: live
            ? [
                if (widget.hub.state != LinkState.connected)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Text(tr('ยังไม่ได้ต่อรถ'), style: const TextStyle(color: Colors.orangeAccent)),
                  ),
                if (License.has(widget.hub.settings.licenseKey, 'dyno'))
                  TextButton.icon(
                    icon: const Icon(Icons.speed, size: 18),
                    label: const Text('ไดโน (แรงม้า)'),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DynoPage(hub: widget.hub))),
                  ),
                const SizedBox(width: 8),
                Text(tr('ช่วงที่โชว์'), style: TextStyle(color: Ui.text3, fontSize: 13)),
                const SizedBox(width: 6),
                DropdownButton<int>(
                  value: const [10, 30, 60, 120, 300, 600].contains(_win.round()) ? _win.round() : null,
                  hint: Text('${_win.round()} s'),
                  underline: const SizedBox(),
                  items: [for (final w in const [10, 30, 60, 120, 300, 600]) DropdownMenuItem(value: w, child: Text(w < 60 ? '$w s' : '${w ~/ 60} min'))],
                  onChanged: (v) => setState(() {
                    _win = (v ?? 30).toDouble();
                    _follow = true;
                  }),
                ),
                const SizedBox(width: 8),
                _follow
                    ? FilledButton.tonalIcon(
                        onPressed: () => setState(() => _follow = false), icon: const Icon(Icons.pause, size: 18), label: const Text('หยุดดู'))
                    : FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1E9E4A)),
                        onPressed: _goLive,
                        icon: const Icon(Icons.play_arrow, size: 18),
                        label: const Text('กลับไปดูสด')),
                SizedBox(width: widget.embedded && !kDesktop ? 90 : 10),
              ]
            : [
          if (kDesktop)
            IconButton(
              tooltip: tr('หน้าตาโปรแกรม (ธีม · ฟอนต์ · ขนาดตัวหนังสือ · สี)'),
              icon: const Icon(Icons.palette_outlined),
              onPressed: () => showUiThemeDialog(context, widget.hub.settings),
            ),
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
            Text('← → ก้าวละ', style: TextStyle(color: Ui.text3, fontSize: 13)),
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
          if (kDesktop) carImportButton(context, _scan),
          IconButton(tooltip: tr('รีเฟรชรายการ'), icon: const Icon(Icons.refresh), onPressed: _scan),
        ],
      ),
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ---- ไฟล์ (พับได้)
        if (!live && s.logFilesOpen)
          SizedBox(
            width: 230,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 2, 4),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.folder_open, size: 18),
                      label: Text(kToyota ? 'เปิดไฟล์อื่น (CSV)' : 'เปิดไฟล์อื่น (Hondata ฯลฯ)'),
                      onPressed: _more,
                    ),
                  ),
                  IconButton(
                    tooltip: tr('พับรายการไฟล์'),
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => s.logFilesOpen = false,
                  ),
                ]),
              ),
              Expanded(child: _fileList(r)),
            ]),
          ),
        if (!live && !s.logFilesOpen)
          InkWell(
            onTap: () => s.logFilesOpen = true,
            child: Tooltip(
              message: tr('เปิดรายการไฟล์'),
              child: Container(
                width: 30,
                color: Ui.panel,
                child: Column(children: [
                  const SizedBox(height: 10),
                  Icon(Icons.chevron_right, color: Ui.text2),
                  const SizedBox(height: 8),
                  RotatedBox(quarterTurns: 1, child: Text(tr('ไฟล์'), style: TextStyle(color: Ui.text3, fontWeight: FontWeight.w800))),
                ]),
              ),
            ),
          ),
        if (!live) const VerticalDivider(width: 1),
        // ---- กราฟ
        Expanded(
          child: r == null
              ? Center(
                  child: _loading
                      ? const CircularProgressIndicator()
                      : Text(live ? 'รอข้อมูลจากรถ…' : 'เลือกไฟล์ทางซ้าย', style: TextStyle(color: Ui.text3)),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  // Logger Layout
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                    child: Row(children: [
                      Text('Logger Layout', style: TextStyle(color: Ui.text3, fontSize: 13)),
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
                      const SizedBox(width: 8),
                      // พับ / กางแถบเลือกค่า (จำไว้)
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: Ui.text2, visualDensity: VisualDensity.compact),
                        onPressed: () => s.logChipsOpen = !s.logChipsOpen,
                        icon: Icon(s.logChipsOpen ? Icons.expand_less : Icons.expand_more, size: 20),
                        label: Text('${tr(s.logChipsOpen ? 'พับแถบเลือกค่า' : 'กางแถบเลือกค่า')} (${_chan.length}/${r.cols.length})',
                            style: const TextStyle(fontSize: 12.5)),
                      ),
                      const Spacer(),
                      GraphStyleButton(s: s, compact: true),
                    ]),
                  ),
                  // เลือกค่า
                  if (s.logChipsOpen)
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
                              onSelected: (v) => setState(() {
                                _autoLayout = false;
                                if (v) {
                                  _panels = [..._panels, [m]];
                                } else {
                                  for (final p in _panels) {
                                    p.remove(m); // แก้ในที่เดิม (จำนวนช่องของแต่ละกราฟยังอยู่)
                                  }
                                  _ph = [for (var i = 0; i < _panels.length; i++) if (_panels[i].isNotEmpty) _w(i)];
                                  _panels = _panels.where((p) => p.isNotEmpty).toList();
                                }
                              }),
                            ),
                          ),
                    ]),
                  ),
                  Expanded(
                    child: _chan.isEmpty
                        ? Center(child: Text('เลือกค่าที่จะดูด้านบน', style: TextStyle(color: Ui.text3)))
                        : _plot(r, s)
                  ),
                  // Navigator
                  _nav(r, 64),
                  Padding(
                    padding: EdgeInsets.fromLTRB(8, 2, 8, 6),
                    child: Text(
                        live
                            ? 'ขอบขวา = ตอนนี้ · ลากซ้ายแล้วปล่อย = ซูมเข้าช่วงนั้น · ดับเบิลคลิก = ซูมออก · คลิกขวาลาก / Ctrl + ลาก = ย้อนดู · ลูกกลิ้ง = ซูม · คลิก = ปักเคอร์เซอร์ · ย้อนดูได้ 10 นาทีล่าสุด'
                            : 'คลิก = วางเส้นเหลือง · ลากซ้ายแล้วปล่อย = ซูมเข้าช่วงนั้น · ดับเบิลคลิก = ซูมออกทั้งไฟล์ · คลิกขวา = Graph Properties · คลิกขวาลาก / Ctrl + ลาก = เลื่อน · ลูกกลิ้ง = ซูม · Navigator ด้านล่าง = กระโดดไปช่วงนั้น',
                        style: TextStyle(fontSize: 11.5, color: Ui.text3)),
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


  /// รายการไฟล์แบบ tree เล็ก ๆ · เข้าหน้านี้ = หุบทุกกลุ่ม (กดเปิดเฉพาะที่อยากดู)
  Widget _fileList(LogRun? r) {
    final gs = _groups();
    return ListView(padding: const EdgeInsets.symmetric(vertical: 4), children: [
      for (final g in gs.entries) ...[
        _treeRow(
          depth: 0,
          open: _openG.contains(g.key),
          icon: g.key == '\u0000extra' || g.key == LogRun.importDir ? Icons.file_open_outlined : (g.key.isEmpty ? Icons.folder_outlined : Icons.directions_car_outlined),
          title: g.key == '\u0000extra' ? 'ไฟล์ที่เปิดเพิ่ม' : (g.key.isEmpty ? 'ไม่ระบุรถ' : g.key),
          trail: '${g.value.length}',
          bold: true,
          onTap: () => setState(() => _openG.contains(g.key) ? _openG.remove(g.key) : _openG.add(g.key)),
        ),
        if (_openG.contains(g.key))
          for (var i = 0; i < g.value.length; i++)
            logFileMenuArea(
              file: g.value[i],
              onChanged: (o, n) async {
                final wasOpen = r?.file.path == o.path;
                await _scan();
                if (wasOpen) await _open(n);
              },
              child: _treeRow(
              depth: 1,
              last: i == g.value.length - 1,
              icon: Icons.insert_drive_file_outlined,
              title: LogRun.base(g.value[i].path)
                  .replaceFirst(RegExp(r'^log_'), '')
                  .replaceFirst(RegExp(r'\.csv$', caseSensitive: false), '')
                  .replaceFirst(g.key.isEmpty || g.key == '\u0000extra' ? '\u0000' : '${g.key}_', ''),
              trail: '${(g.value[i].lengthSync() / 1024).toStringAsFixed(0)}K',
              selected: r?.file.path == g.value[i].path,
              onTap: () => _open(g.value[i]),
            ),
            ),
      ],
    ]);
  }

  Widget _treeRow({
    required int depth,
    required IconData icon,
    required String title,
    String trail = '',
    bool open = false,
    bool last = false,
    bool bold = false,
    bool selected = false,
    required VoidCallback onTap,
  }) {
    final col = selected ? Ui.accent : Ui.text;
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 26,
        color: selected ? Ui.accent.withValues(alpha: 0.14) : null,
        padding: const EdgeInsets.only(left: 4, right: 8),
        child: Row(children: [
          if (depth == 0)
            Icon(open ? Icons.expand_more : Icons.chevron_right, size: 16, color: Ui.text3)
          else
            // เส้นกิ่ง tree
            SizedBox(width: 26, height: 26, child: CustomPaint(painter: _TreeLine(last, Ui.border))),
          const SizedBox(width: 2),
          Icon(icon, size: 14, color: depth == 0 ? Ui.accent : Ui.text3),
          const SizedBox(width: 6),
          Expanded(
            child: Tooltip(
              message: title,
              waitDuration: const Duration(milliseconds: 600),
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: bold || selected ? FontWeight.w700 : FontWeight.w400, color: col)),
            ),
          ),
          if (trail.isNotEmpty) Text(trail, style: TextStyle(fontSize: 11, color: Ui.text3)),
        ]),
      ),
    );
  }

  // =================== MultiLog (หน้าตาแบบ MegaLogViewer) ===================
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
      backgroundColor: Ui.bg,
      appBar: AppBar(
        toolbarHeight: 44,
        title: Text(r == null ? 'MultiLog' : 'MultiLog · ${r.name} (${r.source})', style: const TextStyle(fontSize: 16)),
        actions: [
          if (kDesktop)
            IconButton(
              tooltip: tr('หน้าตาโปรแกรม (ธีม · ฟอนต์ · ขนาดตัวหนังสือ · สี)'),
              icon: const Icon(Icons.palette_outlined),
              onPressed: () => showUiThemeDialog(context, widget.hub.settings),
            ),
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
            Text('← → ก้าวละ', style: TextStyle(color: Ui.text3, fontSize: 13)),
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
          if (kDesktop) carImportButton(context, _scan),
          IconButton(tooltip: tr('รีเฟรชรายการ'), icon: const Icon(Icons.refresh), onPressed: _scan),
        ],
      ),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ---- แท็บ Logger Layout (Default · Tuning · L-Series ...)
        Container(
          color: Ui.panel,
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
                            color: l.name == curL ? Ui.sel : Ui.tile,
                            border: Border(top: BorderSide(color: l.name == curL ? const Color(0xFF3D8BFF) : Colors.transparent, width: 3)),
                          ),
                          child: Text(l.name,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: l.name == curL ? Ui.text : Ui.text3)),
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
            FoldSide(s: widget.hub.settings, id: 'mega', label: 'Quick Views', width: 230, child: _side(r, s)),
            const VerticalDivider(width: 1),
            Expanded(
              child: r == null
                  ? Center(
                      child: _loading
                          ? const CircularProgressIndicator()
                          : Text('เลือกไฟล์ทางซ้าย', style: TextStyle(color: Ui.text3)),
                    )
                  : _chan.isEmpty
                      ? Center(child: Text('เพิ่มค่าใน Quick Views ทางซ้าย', style: TextStyle(color: Ui.text3)))
                      : _plot(r, s),
            ),
          ]),
        ),
        if (r != null) ...[
          _nav(r, 34),
          _status(r),
          _gaugeBar(),
          SizedBox(height: _gh ??= widget.hub.settings.logGaugeH, child: _gauges(r, s)),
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
              color: on ? Ui.sel : Ui.panel,
              child: Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: on ? Ui.text : Ui.text3)),
            ),
          ),
        );
    return Container(
      color: Ui.panel,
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
          constraints: const BoxConstraints(maxWidth: 520),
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
      // จำนวนค่าต่อ Graph: ตั้งที่เดียว บังคับทุก Graph เท่ากัน
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: Ui.tile, border: Border.all(color: Ui.accent.withValues(alpha: 0.5))),
        child: Row(children: [
          Expanded(child: Text(tr('ค่าต่อ Graph (ทุก Graph)'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
          DropdownButton<int>(
            value: _n,
            isDense: true,
            underline: const SizedBox(),
            items: [for (var c = 2; c <= 6; c++) DropdownMenuItem(value: c, child: Text('$c ${tr('ค่า')}'))],
            onChanged: (v) => setState(() => widget.hub.settings.logSlots = v ?? 2),
          ),
        ]),
      ),
      for (var k = 0; k < _panels.length; k++) ...[
        Row(children: [
          Text('Graph ${k + 1}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(width: 6),
          Text('${_vis(_panels[k]).length}/$_n', style: TextStyle(fontSize: 12, color: Ui.text3)),
          const Spacer(),
          PopupMenuButton<String>(
            constraints: const BoxConstraints(maxWidth: 520),
            tooltip: tr('จัดการกราฟนี้'),
            icon: const Icon(Icons.more_horiz, size: 20),
            itemBuilder: (_) => [
              if (k > 0) const PopupMenuItem(value: 'up', child: Text('ย้ายขึ้น')),
              if (k < _panels.length - 1) const PopupMenuItem(value: 'down', child: Text('ย้ายลง')),
              const PopupMenuItem(value: 'del', child: Text('ลบกราฟนี้')),
            ],
            onSelected: (v) => setState(() {
              _ph = [for (var i = 0; i < _panels.length; i++) _w(i)];
              if (v == 'up') {
                _panels.insert(k - 1, _panels.removeAt(k));
                _ph.insert(k - 1, _ph.removeAt(k));
              }
              if (v == 'down') {
                _panels.insert(k + 1, _panels.removeAt(k));
                _ph.insert(k + 1, _ph.removeAt(k));
              }
              if (v == 'del') {
                _panels.removeAt(k);
                _ph.removeAt(k);
              }
            }),
          ),
        ]),
        for (var j = 0; j < _vis(_panels[k]).length; j++)
          Container(
            margin: const EdgeInsets.only(bottom: 3),
            decoration: BoxDecoration(color: Ui.tile, border: Border.all(color: Ui.border)),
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
                      Icon(Icons.arrow_drop_down, size: 20, color: Ui.text3),
                    ]),
                  ),
                  (m) => setState(() => _panels[k][j] = m),
                  skip: _panels[k],
                ),
              ),
              _seekBtn(_panels[k][j], true),
              _seekBtn(_panels[k][j], false),
              InkWell(
                onTap: () => _pickColor(_panels[k][j]),
                child: Tooltip(
                  message: tr('เปลี่ยนสีเส้น'),
                  child: Container(width: 14, height: 14, margin: const EdgeInsets.symmetric(horizontal: 4), color: _colOf(_panels[k][j])),
                ),
              ),
              InkWell(
                onTap: () => setState(() => _panels[k].removeAt(j)), // ช่องยังอยู่ (ว่าง) · ลบกราฟได้ที่ ⋯
                child: Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close, size: 16, color: Ui.text3)),
              ),
            ]),
          ),
        // ช่องว่างที่เหลือ (ตามจำนวนที่ตั้ง) — ยังไม่เลือก = ไม่ขึ้นในกราฟ
        if (_panels[k].length > _n)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 3),
            child: Text('${tr('ซ่อนอยู่')} ${_panels[k].length - _n} ${tr('ค่า (เพิ่ม "ค่าต่อ Graph" เพื่อแสดง)')}',
                style: TextStyle(fontSize: 11.5, color: Ui.text3)),
          ),
        for (var j = _panels[k].length; j < _n; j++)
          Container(
            margin: const EdgeInsets.only(bottom: 3),
            decoration: BoxDecoration(border: Border.all(color: Ui.border.withValues(alpha: 0.6))),
            child: pick(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                child: Row(children: [
                  Icon(Icons.add, size: 16, color: Ui.text3),
                  const SizedBox(width: 4),
                  Text('${tr('ช่อง')} ${j + 1} — ${tr('เลือกค่า')}', style: TextStyle(fontSize: 12.5, color: Ui.text3)),
                ]),
              ),
              (m) => setState(() => _panels[k].add(m)),
              skip: _panels[k],
            ),
          ),
        const SizedBox(height: 8),
      ],
      InkWell(
        onTap: () => setState(() => _panels.add(<int>[])), // กราฟใหม่: ช่องว่างตาม "ค่าต่อ Graph" · ยังไม่เลือกค่า = ยังไม่ขึ้น
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          child: Row(children: [
            Icon(Icons.add_chart, size: 18, color: Color(0xFF3D8BFF)),
            SizedBox(width: 6),
            Text('เพิ่ม Graph', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF3D8BFF))),
          ]),
        ),
      ),
    ]);
  }

  /// ปุ่มหาค่าสูงสุด / ต่ำสุด ทั้งไฟล์ → ย้ายเส้นเหลืองไปจุดนั้น (เลื่อนกราฟให้เห็น)
  Widget _seekBtn(int m, bool hi) => InkWell(
        onTap: () => _seek(m, hi),
        child: Tooltip(
          message: tr(hi ? 'ไปจุดสูงสุดของค่านี้' : 'ไปจุดต่ำสุดของค่านี้'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Icon(hi ? Icons.vertical_align_top : Icons.vertical_align_bottom, size: 16, color: hi ? const Color(0xFFFF6B5B) : const Color(0xFF5BB8FF)),
          ),
        ),
      );

  void _seek(int m, bool hi) {
    final r = _run;
    final a = r?.cols[m];
    if (r == null || a == null) return;
    var bi = -1;
    var bv = 0.0;
    for (var i = 0; i < a.length && i < r.t.length; i++) {
      final x = a[i];
      if (x.isNaN || r.t[i].isNaN) continue;
      if (bi < 0 || (hi ? x > bv : x < bv)) {
        bv = x;
        bi = i;
      }
    }
    if (bi < 0) return;
    final c = r.t[bi];
    setState(() {
      _stop();
      if (widget.live) _follow = false;
      _cur = c;
      _pinned = true;
      if (c < _t0 || c > _t1) {
        final span = _t1 - _t0;
        final a0 = (c - span / 2).clamp(_tMin, math.max(_tMin, _tMax - span)).toDouble();
        _t0 = a0;
        _t1 = a0 + span;
      }
    });
  }

  /// แถบสถานะ: Record x of N · Zoom · ความเร็วเล่น · ปุ่มเล่น
  Widget _status(LogRun r) {
    final n = r.t.length;
    final i = _cur == null ? 0 : _ix(_cur!);
    final zoom = (_tMax - _tMin) / math.max(1e-6, _t1 - _t0);
    Widget b(IconData ic, String tip, VoidCallback f) =>
        IconButton(visualDensity: VisualDensity.compact, iconSize: 20, tooltip: tr(tip), icon: Icon(ic), onPressed: f);
    return Container(
      color: Ui.panel,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(children: [
        Text('Record $i of ${n - 1}  ·  Zoom: ${zoom.toStringAsFixed(2)}x  ·  ${tr('เวลา')} ${_fmtMs(_cur ?? _t0)}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        const Spacer(),
        b(Icons.first_page, tr('ไปต้นไฟล์'), () => _jump(-1)),
        b(_play != null ? Icons.pause : Icons.play_arrow, tr('เล่น / หยุด (Space)'), _togglePlay),
        b(Icons.last_page, tr('ไปท้ายไฟล์'), () => _jump(1)),
        const SizedBox(width: 6),
        Text('Play speed', style: TextStyle(color: Ui.text3, fontSize: 13)),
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
  /// แถบเหนือช่องเกจ: ลากขึ้น-ลง = ปรับความสูง · ปุ่มสี = สีพื้นหลัง / สีช่อง
  Widget _gaugeBar() {
    final st = widget.hub.settings;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeUpDown,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (d) => setState(() => _gh = ((_gh ?? st.logGaugeH) - d.delta.dy).clamp(60.0, 640.0)),
        onVerticalDragEnd: (_) => st.logGaugeH = _gh ?? st.logGaugeH,
        onDoubleTap: () => setState(() => st.logGaugeH = _gh = 196),
        child: Container(
          height: 18,
          color: Ui.bg,
          child: Row(children: [
            const Spacer(),
            Tooltip(
              message: tr('ลากขึ้น-ลง = ปรับความสูง · ดับเบิลคลิก = ขนาดเดิม · ในช่องเลื่อนด้วยล้อเมาส์'),
              child: Container(width: 60, height: 4, decoration: BoxDecoration(color: Ui.text3, borderRadius: BorderRadius.circular(2))),
            ),
            const Spacer(),
            PopupMenuButton<String>(
              constraints: const BoxConstraints(maxWidth: 520),
              tooltip: tr('สีช่องเกจ'),
              padding: EdgeInsets.zero,
              iconSize: 16,
              icon: Icon(Icons.palette_outlined, size: 16, color: Ui.text3),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'theme', child: Text('ธีมทั้งโปรแกรม...')),
                PopupMenuItem(value: 'bg', child: Text('สีพื้นหลัง')),
                PopupMenuItem(value: 'tile', child: Text('สีช่องค่า')),
                PopupMenuItem(value: 'reset', child: Text('สีเดิม')),
              ],
              onSelected: (v) async {
                if (v == 'theme') {
                  await showUiThemeDialog(context, st);
                } else if (v == 'reset') {
                  st.logGaugeBg = 0;
                  st.logGaugeTile = 0;
                } else {
                  final c = await _pickBg(v == 'bg' ? st.logGaugeBg : st.logGaugeTile);
                  if (c == null) return;
                  if (v == 'bg') {
                    st.logGaugeBg = c;
                  } else {
                    st.logGaugeTile = c;
                  }
                }
                if (mounted) setState(() {});
              },
            ),
            const SizedBox(width: 4),
          ]),
        ),
      ),
    );
  }

  /// เลือกสี (0 = สีเดิมของธีม)
  Future<int?> _pickBg(int cur) => showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Ui.panel,
          surfaceTintColor: Colors.transparent,
          title: const Text('เลือกสี'),
          content: SizedBox(
            width: 360,
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in const [
                0xFF000000, 0xFF0B0C0E, 0xFF15171A, 0xFF1E2126, 0xFF2A2E35, 0xFF3A3F47,
                0xFF0D1B2A, 0xFF102A43, 0xFF1B263B, 0xFF0B2E24, 0xFF14352B, 0xFF2B1B0E,
                0xFF3B1F0B, 0xFF3A0E12, 0xFF2D0F3A, 0xFF41474F, 0xFF6B7280, 0xFF9CA3AF,
                0xFFD1D5DB, 0xFFE9ECEF, 0xFFFFFFFF, 0xFFFFF4D6, 0xFFDCEBFF, 0xFFDDF5E6,
              ])
                InkWell(
                  onTap: () => Navigator.pop(ctx, c),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Color(c),
                      border: Border.all(color: c == cur ? Ui.accent : Colors.white24, width: c == cur ? 3 : 1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 0), child: const Text('สีเดิม')),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          ],
        ),
      );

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
      final st = widget.hub.settings;
      final tileBg = st.logGaugeTile == 0 ? Ui.tile : Color(st.logGaugeTile);
      // ช่องสีอ่อน (เช่น ขาว) → ตัวหนังสือดำ · สีค่าที่ติ๊กไว้ทำให้เข้มขึ้นจะได้อ่านออก
      final light = tileBg.computeLuminance() > 0.45;
      final txtCol = light == Ui.light ? Ui.text : (light ? const Color(0xFF111111) : const Color(0xFFEDEDED));
      final bdCol = light == Ui.light ? Ui.border : (light ? const Color(0x33000000) : const Color(0x33FFFFFF));
      Color chCol(Color c) {
        if (!light) return c;
        final h = HSLColor.fromColor(c);
        return h.withLightness(math.min(h.lightness, 0.32)).withSaturation(math.min(1.0, h.saturation + 0.1)).toColor();
      }
      return Container(
        color: st.logGaugeBg == 0 ? Ui.panel : Color(st.logGaugeBg),
        padding: const EdgeInsets.all(4),
        child: Scrollbar(
          controller: _gsc,
          thumbVisibility: true,
          child: SingleChildScrollView(
          controller: _gsc,
          padding: const EdgeInsets.only(right: 10),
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
                    decoration: BoxDecoration(color: tileBg, border: Border.all(color: bdCol)),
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
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _chan.contains(m) ? chCol(_colOf(m)) : txtCol)),
                      ),
                    ]),
                  ),
                ),
          ]),
        ),
        ),
      );
    });
  }

  Widget _plot(LogRun r, dynamic s) => LayoutBuilder(builder: (context, box) {
                            const l = 8.0, rr = 8.0;
                            final w = box.maxWidth - l - rr;
                            double tAt(double x) => _t0 + ((x - l) / w).clamp(0.0, 1.0) * (_t1 - _t0);
                            void tap(double x) => setState(() {
                                  final t = tAt(x);
                                  if (_selA != null && (t < math.min(_selA!, _selB!) || t > math.max(_selA!, _selB!))) _selA = _selB = null;
                                  _pinned = true;
                                  _cur = t;
                                  if (widget.embedded) LogViewerPage.embedPinned = true;
                                });
                            return Listener(
                              onPointerSignal: (e) {
                                if (e is PointerScrollEvent) _zoom(e.scrollDelta.dy > 0 ? 1.25 : 0.8, tAt(e.localPosition.dx));
                              },
                              // คลิกซ้ายลาก = เลือกช่วง · คลิกขวา / ปุ่มกลาง / Ctrl + ลาก = เลื่อนกราฟ · คลิกเฉย ๆ = วางเส้นเหลือง
                              onPointerDown: (e) {
                                _downX = e.localPosition.dx;
                                _dragSel = false;
                                _moved = 0;
                                _rcDown = e.kind == PointerDeviceKind.mouse && (e.buttons & kSecondaryMouseButton) != 0;
                                _dragPan = e.kind == PointerDeviceKind.touch || (e.buttons & kPrimaryButton) == 0 || HardwareKeyboard.instance.isControlPressed;   // นิ้ว (จอสัมผัส) = เลื่อนแบบเดิม
                              },
                              onPointerMove: (e) {
                                final x0 = _downX;
                                if (x0 == null) return;
                                if (_dragPan) {
                                  _moved += e.delta.dx.abs() + e.delta.dy.abs();
                                  if (_rcDown && _moved < 5) return;
                                  _pan(-e.delta.dx / w * (_t1 - _t0));
                                  return;
                                }
                                if (!_dragSel && (e.localPosition.dx - x0).abs() < 5) return;
                                setState(() {
                                  _dragSel = true;
                                  _selA = tAt(x0);
                                  _selB = tAt(e.localPosition.dx);
                                });
                              },
                              onPointerUp: (e) {
                                final x0 = _downX;
                                _downX = null;
                                if (x0 == null) return;
                                if (_dragSel) {
                                  // ลากแล้วปล่อย = ซูมเข้าช่วงนั้นทันที
                                  _dragSel = false;
                                  final a = math.max(_tMin, math.min(_selA!, _selB!));
                                  final b = math.min(_tMax, math.max(_selA!, _selB!));
                                  setState(() {
                                    _selA = _selB = null;
                                    if (b - a >= 0.1) {
                                      _t0 = a;
                                      _t1 = b;
                                      if (widget.live) {
                                        _win = b - a;
                                        _follow = false;
                                      }
                                    }
                                  });
                                  return;
                                }
                                if (!_dragPan && (e.localPosition.dx - x0).abs() < 5) tap(e.localPosition.dx);
                                if (_rcDown && _moved < 5) _graphProps(r);
                                _dragPan = false;
                                _rcDown = false;
                              },
                              onPointerCancel: (_) {
                                _downX = null;
                                _dragSel = _dragPan = false;
                              },
                              child: GestureDetector(
                                onDoubleTap: () {
                                  {
                                    setState(() {
                                      _t0 = _tMin;
                                      _t1 = _tMax;
                                      if (widget.live) _win = _tMax - _tMin;
                                    });
                                  }
                                },
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.precise,
                                  child: CustomPaint(
                                    size: Size(box.maxWidth, box.maxHeight),
                                    painter: _StripsPainter(
                                      run: r,
                                      panels: [for (final p in _panels) if (p.isNotEmpty) _vis(p)],
                                      weights: [for (var k = 0; k < _panels.length; k++) if (_panels[k].isNotEmpty) _w(k)],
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
                                      selA: _selA,
                                      selB: _selB,
                                      cache: _stripCache,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          });

  /// คลิกขวาที่กราฟ → Graph Properties (แบบ MoTeC i2): Graph / ค่าในแต่ละ Graph / สเกล อัตโนมัติ-กำหนดเอง / ขนาด
  Future<void> _graphProps(LogRun r) async {
    final s = widget.hub.settings;
    final panels = [for (final p in _panels) List<int>.from(p)];
    final ph = [for (var k = 0; k < panels.length; k++) _w(k)];
    final scale = <int, (double, double)?>{
      for (final p in panels)
        for (final m in p) m: s.logScale(m),
    };
    final ctl = <int, (TextEditingController, TextEditingController)>{};
    (TextEditingController, TextEditingController) ctlOf(int m) => ctl.putIfAbsent(m, () {
          final sc = scale[m] ?? _rng[m] ?? (0.0, 100.0);
          final d = mDec(m);
          return (TextEditingController(text: sc.$1.toStringAsFixed(d)), TextEditingController(text: sc.$2.toStringAsFixed(d)));
        });
    final avail = (r.cols.keys.where((m) => m != extraIx('AFRT')).toList()
      ..sort((a, b) => (a < 0 ? 1000 - a : a).compareTo(b < 0 ? 1000 - b : b)));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Widget addPick(int k) => PopupMenuButton<int>(
              constraints: const BoxConstraints(maxWidth: 520),
              tooltip: tr('เพิ่มค่า'),
              itemBuilder: (_) => [
                for (final m in avail)
                  if (!panels[k].contains(m))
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
              onSelected: (m) => set(() {
                panels[k].add(m);
                scale.putIfAbsent(m, () => s.logScale(m));
              }),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(34, 4, 8, 4),
                child: Row(children: [
                  Icon(Icons.add, size: 16, color: Ui.accent),
                  const SizedBox(width: 4),
                  Text(tr('เพิ่มค่า'), style: TextStyle(fontSize: 12.5, color: Ui.accent)),
                ]),
              ),
            );
        Widget chanRow(int k, int j) {
          final m = panels[k][j];
          final man = scale[m] != null;
          final hidden = j >= _n;
          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 1, 0, 1),
            child: Row(children: [
              InkWell(
                onTap: () async {
                  await pickMetricColor(ctx, m, s, mLabel(m, s));
                  set(() {});
                },
                child: Container(width: 14, height: 14, margin: const EdgeInsets.only(right: 8), color: _colOf(m)),
              ),
              Expanded(
                child: Text(mLabel(m, s) + (hidden ? '  (${tr('ซ่อนอยู่')})' : ''),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: hidden ? Ui.text3 : Ui.text)),
              ),
              DropdownButton<bool>(
                value: man,
                isDense: true,
                underline: const SizedBox(),
                items: const [
                  DropdownMenuItem(value: false, child: Text('อัตโนมัติ')),
                  DropdownMenuItem(value: true, child: Text('กำหนดเอง')),
                ],
                onChanged: (v) => set(() {
                  if (v == true) {
                    final c = ctlOf(m);
                    final a = double.tryParse(c.$1.text) ?? 0, b = double.tryParse(c.$2.text) ?? 100;
                    scale[m] = (a, b > a ? b : a + 1);
                  } else {
                    scale[m] = null;
                  }
                }),
              ),
              const SizedBox(width: 6),
              for (final i in const [0, 1])
                SizedBox(
                  width: 72,
                  child: man
                      ? Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: TextField(
                            controller: i == 0 ? ctlOf(m).$1 : ctlOf(m).$2,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(isDense: true, labelText: i == 0 ? 'Min' : 'Max', border: const OutlineInputBorder()),
                            onChanged: (_) {
                              final c = ctlOf(m);
                              final a = double.tryParse(c.$1.text), b = double.tryParse(c.$2.text);
                              if (a != null && b != null && b > a) scale[m] = (a, b);
                            },
                          ),
                        )
                      : const SizedBox(),
                ),
              IconButton(
                tooltip: tr('เอาค่านี้ออก'),
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 18, color: Ui.text3),
                onPressed: () => set(() => panels[k].removeAt(j)),
              ),
            ]),
          );
        }

        return AlertDialog(
          title: const Text('Graph Properties'),
          content: SizedBox(
            width: 640,
            height: 460,
            child: ListView(children: [
              for (var k = 0; k < panels.length; k++) ...[
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  color: Ui.head,
                  child: Row(children: [
                    Text('Graph ${k + 1}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Ui.headText)),
                    const SizedBox(width: 16),
                    Text(tr('ขนาด'), style: TextStyle(fontSize: 12, color: Ui.headText)),
                    SizedBox(
                      width: 150,
                      child: Slider(
                        value: ph[k].clamp(0.5, 3.0),
                        min: 0.5,
                        max: 3,
                        divisions: 10,
                        label: '×${ph[k].toStringAsFixed(2)}',
                        onChanged: (v) => set(() => ph[k] = v),
                      ),
                    ),
                    Text('×${ph[k].toStringAsFixed(2)}', style: TextStyle(fontSize: 12, color: Ui.headText)),
                    const Spacer(),
                    IconButton(
                      tooltip: tr('ย้ายขึ้น'),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.arrow_upward, size: 18, color: Ui.headText),
                      onPressed: k == 0
                          ? null
                          : () => set(() {
                                panels.insert(k - 1, panels.removeAt(k));
                                ph.insert(k - 1, ph.removeAt(k));
                              }),
                    ),
                    IconButton(
                      tooltip: tr('ย้ายลง'),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.arrow_downward, size: 18, color: Ui.headText),
                      onPressed: k == panels.length - 1
                          ? null
                          : () => set(() {
                                panels.insert(k + 1, panels.removeAt(k));
                                ph.insert(k + 1, ph.removeAt(k));
                              }),
                    ),
                    IconButton(
                      tooltip: tr('ลบ Graph นี้'),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.delete_outline, size: 18, color: Ui.headText),
                      onPressed: () => set(() {
                        panels.removeAt(k);
                        ph.removeAt(k);
                      }),
                    ),
                  ]),
                ),
                for (var j = 0; j < panels[k].length; j++) chanRow(k, j),
                addPick(k),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('เพิ่ม Graph'),
                  onPressed: () => set(() {
                    panels.add(<int>[]);
                    ph.add(1);
                  }),
                ),
              ),
              const SizedBox(height: 6),
              Text('สี่เหลี่ยมสี = เปลี่ยนสีเส้น · กำหนดเอง = ล็อกแกนตั้ง Min / Max (จำไว้ทุกหน้า) · ขนาด = ความสูงของ Graph',
                  style: TextStyle(fontSize: 11.5, color: Ui.text3)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ตกลง')),
          ],
        );
      }),
    );
    for (final c in ctl.values) {
      c.$1.dispose();
      c.$2.dispose();
    }
    if (ok != true || !mounted) return;
    for (final e in scale.entries) {
      if (e.value != s.logScale(e.key)) s.setLogScale(e.key, e.value);
    }
    final mx = panels.fold<int>(0, (a, p) => math.max(a, p.length));
    if (mx > _n && mx <= 6) s.logSlots = mx;
    setState(() {
      _autoLayout = false;
      _ph = [for (var k = 0; k < panels.length; k++) if (panels[k].isNotEmpty) ph[k]];
      _panels = panels.where((p) => p.isNotEmpty).toList();
    });
  }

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
        color: Ui.head,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Parameter List', style: TextStyle(fontWeight: FontWeight.w900)),
          Text(i == null ? 'คลิกบนกราฟ' : 'เวลา ${_fmtMs(_cur ?? r.t[i])}${_pinned ? '  (ปักไว้)' : ''}',
              style: TextStyle(fontSize: 12, color: Ui.text3)),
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
                      style: TextStyle(fontSize: 12.5, color: _chan.contains(m) ? _colOf(m) : Ui.text2)),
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

/// ภาพชั้นล่างของกราฟ (เก็บข้ามเฟรม · สร้างใหม่เมื่อข้อมูล/ช่วง/ขนาด/สี เปลี่ยน)
class _StripCache {
  int? key;
  ui.Picture? pic;
  List<_StripMeta> metas = const [];
}

class _StripMeta {
  _StripMeta(this.k, this.j, this.m, this.nCh, this.top, this.hh, this.lo, this.hi, this.col, this.raw, this.v, this.over, this.mn, this.mx, this.avg);
  final int k, j, m, nCh;
  final double top, hh, lo, hi, mn, mx, avg;
  final Color col;
  final List<double> raw, v;
  final List<double>? over;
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
    this.selA,
    this.selB,
    this.weights = const [],
    this.cache,
  });
  final _StripCache? cache;
  final double? selA, selB;
  final List<double> weights;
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

  void _txt(Canvas c, String t, Offset at, {Color? col, double size = 11, bool bold = false, Color? bg}) {
    col ??= Ui.text3;
    final tp = TextPainter(
      text: TextSpan(text: tr(t), style: TextStyle(color: col, fontSize: size, fontWeight: bold ? FontWeight.w800 : FontWeight.w400)),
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
    final n = panels.length;
    final span = t1 - t0;
    // ---- ชั้นล่าง (เส้นกราฟ · กริด) วาดครั้งเดียวแล้วเก็บเป็นภาพ — เลื่อนเส้นเหลืองไม่ต้องวาดเส้นกราฟใหม่ทั้งหมด (ลื่นขึ้นมาก)
    final key = Object.hashAll([
      identityHashCode(run), ts.length, t0, t1, size.width, size.height, smooth, lineW, mega, Ui.bg, Ui.grid, Ui.border,
      ...weights,
      for (final p in panels) ...[p.length, for (final m in p) ...[m, colOf(m), s.logScale(m)]],
    ]);
    final ch = cache;
    if (ch == null || ch.key != key || ch.pic == null) {
      final rec = ui.PictureRecorder();
      final metas = _base(Canvas(rec), size);
      final pic = rec.endRecording();
      if (ch != null) {
        ch.pic?.dispose();
        ch.key = key;
        ch.pic = pic;
        ch.metas = metas;
        c.drawPicture(pic);
        _over(c, size, metas);
      } else {
        c.drawPicture(pic);
        _over(c, size, metas);
        pic.dispose();
      }
    } else {
      c.drawPicture(ch.pic!);
      _over(c, size, ch.metas);
    }
    // ช่วงที่กำลังลากเลือก (ปล่อย = ซูมเข้า)
    if (selA != null && selB != null) {
      final a = (math.min(selA!, selB!) - t0) / span, b = (math.max(selA!, selB!) - t0) / span;
      final x0 = l + a.clamp(0.0, 1.0) * w, x1 = l + b.clamp(0.0, 1.0) * w;
      if (x1 > x0) {
        final rc = Rect.fromLTRB(x0, 0, x1, size.height - axisH);
        c.drawRect(rc, Paint()..color = const Color(0x33FFD200));
        final bp = Paint()
          ..color = const Color(0xCCFFD200)
          ..strokeWidth = 1;
        c.drawLine(rc.topLeft, rc.bottomLeft, bp);
        c.drawLine(rc.topRight, rc.bottomRight, bp);
        _txt(c, fmt(math.max(selA!, selB!) - math.min(selA!, selB!)), Offset(x0 + 4, 2), col: const Color(0xFFFFD200), size: 11, bold: true, bg: const Color(0xAA000000));
      }
    }
    // เคอร์เซอร์
    final cu = cur;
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

  /// ชั้นล่าง: พื้น · กริด · เส้นกราฟ (+ คำนวณสเกล/สถิติไว้ให้ชั้นบน)
  List<_StripMeta> _base(Canvas c, Size size) {
    final metas = <_StripMeta>[];
    final w = size.width - l - r;
    final ts = run.t;
    final i0 = math.max(0, _lower(ts, t0) - 1), i1 = math.min(ts.length, _lower(ts, t1) + 1);
    final n = panels.length;
    final wts = [for (var k = 0; k < n; k++) (k < weights.length ? weights[k] : 1.0).clamp(0.2, 5.0)];
    final wSum = wts.fold<double>(0, (a, b) => a + b);
    final tops = <double>[];
    var acc = 0.0;
    for (final x in wts) {
      tops.add(acc);
      acc += (size.height - axisH) * x / wSum;
    }
    final grid = Paint()..color = Ui.grid;
    final sep = Paint()..color = Ui.border;
    c.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), Paint()..color = Ui.bg);
    final span = t1 - t0;
    final step = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600].firstWhere((x) => span / x <= 12, orElse: () => 1200).toDouble();
    for (var t = (t0 / step).ceil() * step; t <= t1; t += step) {
      final x = l + (t - t0) / span * w;
      c.drawLine(Offset(x, 0), Offset(x, size.height - axisH), grid);
      _txt(c, fmt(t), Offset(x - 14, size.height - axisH + 2));
    }
    final afrT = run.cols[extraIx('AFRT')];
    final iAfr = metricIx('AFR');
    for (var k = 0; k < n; k++) {
      final chans = panels[k];
      final top = tops[k];
      final hh = (size.height - axisH) * wts[k] / wSum;
      c.drawLine(Offset(0, top + hh), Offset(size.width, top + hh), sep);
      for (var x = l; x < size.width - r; x += 8) {
        c.drawLine(Offset(x, top + hh / 2), Offset(x + 3, top + hh / 2), grid);
      }
      for (var j = 0; j < chans.length; j++) {
        final m = chans[j];
        final raw = run.cols[m];
        if (raw == null) continue;
        final v = smooth > 1 ? _smooth(raw, i0, i1, smooth) : raw;
        final over = m == iAfr && afrT != null && !chans.contains(extraIx('AFRT')) ? afrT : null;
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
        final man = s.logScale(m) as (double, double)?; // สเกลกำหนดเอง
        if (man != null) {
          lo = man.$1;
          hi = man.$2;
        }
        final lo0 = lo, hi0 = hi;
        double py(double x) => top + 4 + (hh - 8) * (1 - ((math.min(x, hi0) - lo0) / (hi0 - lo0)).clamp(0.0, 1.0));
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
        // สถิติในช่วงที่เห็น
        var mn = double.infinity, mx = -double.infinity, sum = 0.0, cnt = 0;
        for (var i = i0; i < i1 && i < raw.length; i++) {
          final x = raw[i];
          if (x.isNaN || ts[i].isNaN || ts[i] < t0 || ts[i] > t1) continue;
          mn = math.min(mn, x);
          mx = math.max(mx, x);
          sum += x;
          cnt++;
        }
        metas.add(_StripMeta(k, j, m, chans.length, top, hh, lo0, hi0, col, raw, v, over, mn, mx, cnt == 0 ? double.nan : sum / cnt));
      }
    }
    return metas;
  }

  /// ชั้นบน (วาดทุกครั้ง): ป้ายชื่อ + ค่าที่เคอร์เซอร์ · สถิติ · จุด + บนเส้น
  void _over(Canvas c, Size size, List<_StripMeta> metas) {
    final w = size.width - l - r;
    final ci = curIx;
    final cu = cur;
    final ly = <int, double>{};
    for (final e in metas) {
      final m = e.m, top = e.top, hh = e.hh, col = e.col, raw = e.raw, j = e.j;
      double py(double x) => top + 4 + (hh - 8) * (1 - ((math.min(x, e.hi) - e.lo) / (e.hi - e.lo)).clamp(0.0, 1.0));
      String val(List<double> a) => ci == null || ci >= a.length || a[ci].isNaN ? '' : a[ci].toStringAsFixed(mDec(m));
      final unit = mUnit(m, s);
      final mn = e.mn, mx = e.mx;
      if (mega) {
        final d = mDec(m);
        const bg = Color(0xCC000000);
        const rowH = 18.0;
        if (mn.isFinite && 3 + (j + 1) * rowH < hh / 2) {
          _txt(c, 'Max = ${mx.toStringAsFixed(d)}', Offset(l + 4, top + 3 + j * rowH), col: col, size: 13.5, bold: true, bg: bg);
          _txt(c, 'Min = ${mn.toStringAsFixed(d)}', Offset(l + 4, top + hh - 4 - (e.nCh - j) * rowH), col: col, size: 13.5, bold: true, bg: bg);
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
      } else {
        var y = ly[e.k] ?? top + 3.0;
        if (y < top + hh - 14) {
          _txt(c, '${mLabel(m, s)}${unit.isEmpty ? '' : ' ($unit)'}   ${val(raw)}', Offset(l + 6, y), col: col, size: 12, bold: true, bg: Ui.labelBg);
          if (mn.isFinite) {
            final d = mDec(m);
            final multi = e.nCh > 1;
            final stat = TextPainter(
              text: TextSpan(style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700), children: [
                TextSpan(text: '▼ ${mn.toStringAsFixed(d)}   ', style: TextStyle(color: multi ? col : const Color(0xFF5AA8FF))),
                TextSpan(text: '▲ ${mx.toStringAsFixed(d)}   ', style: TextStyle(color: multi ? col : const Color(0xFFFF5A5A))),
                TextSpan(text: '⌀ ${e.avg.toStringAsFixed(d)}', style: TextStyle(color: multi ? col : const Color(0xFFFFA53D))),
              ]),
              textDirection: TextDirection.ltr,
            )..layout();
            final at = Offset(size.width - r - stat.width - 6, y);
            c.drawRect(Rect.fromLTWH(at.dx - 3, at.dy - 1, stat.width + 6, stat.height + 2), Paint()..color = Ui.labelBg);
            stat.paint(c, at);
          }
          y += 16;
          if (e.over != null && y < top + hh - 14) {
            _txt(c, 'AFR เป้าหมาย   ${val(e.over!)}', Offset(l + 6, y), col: const Color(0xFF6E9BFF), size: 11.5, bg: Ui.labelBg);
            y += 15;
          }
          ly[e.k] = y;
        }
      }
      if (e.nCh == 1 && !mega) {
        _txt(c, '${e.lo.toStringAsFixed(mDec(m))} – ${e.hi.toStringAsFixed(mDec(m))}', Offset(size.width - r - 90, top + hh - 15), size: 10);
      }
      final v = e.v;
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
    c.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), Paint()..color = Ui.panel);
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
          ..color = Ui.text
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    final tp = TextPainter(
      text: TextSpan(text: 'Navigator · ${fmt(tMin)} – ${fmt(tMax)}', style: TextStyle(color: Ui.text3, fontSize: 10)),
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

/// เส้นกิ่ง tree ของแถวไฟล์ (├ / └)
class _TreeLine extends CustomPainter {
  _TreeLine(this.last, this.col);
  final bool last;
  final Color col;

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = col
      ..strokeWidth = 1;
    const x = 11.0;
    c.drawLine(const Offset(x, 0), Offset(x, last ? s.height / 2 : s.height), p);
    c.drawLine(Offset(x, s.height / 2), Offset(s.width - 2, s.height / 2), p);
  }

  @override
  bool shouldRepaint(_TreeLine o) => o.last != last || o.col != col;
}
