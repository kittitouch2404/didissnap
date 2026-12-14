import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent, PointerDeviceKind, kPrimaryButton, kSecondaryMouseButton;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart' show KeyDownEvent, KeyRepeatEvent, LogicalKeyboardKey, HardwareKeyboard;

import '../data/hub.dart';
import '../data/log_run.dart';
import '../data/lap_compose.dart';
import '../data/laptimer.dart' show fmtLap, LapTimer;
import '../data/services.dart' show DataLogger;
import '../i18n.dart';
import 'lap_page.dart' show MapStyleButton;
import 'map_tiles.dart';
import 'lap_split_report.dart';
import 'car_import.dart';
import 'fold_side.dart';
import 'ui_theme.dart';
import 'map_table_page.dart';
import 'xy_plot_page.dart';

// ======================================================================
//  Lap log composition (Windows) — เทียบรอบจาก log พิท / log ในรถ
//  ซ้าย: ไฟล์ + รอบ (ติ๊กเทียบ) · กลาง: Gap เทียบรอบอ้างอิง + กราฟค่า (แกนระยะ / เวลา)
//  ล่าง: ตารางเวลารอบ / sector / สรุป · ขวา: แผนที่ + จุดรถตามเคอร์เซอร์
// ======================================================================

const _kLc = [
  Color(0xFF2EC4B6), Color(0xFFFFB347), Color(0xFF4CC9F0), Color(0xFFFF5D8F),
  Color(0xFF8BD346), Color(0xFFC77DFF), Color(0xFFFFE14D), Color(0xFFFF7A5C),
];
const _kGood = Color(0xFF4CD964);

class LapComposePage extends StatefulWidget {
  const LapComposePage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<LapComposePage> createState() => _LapComposePageState();
}

class _LapComposePageState extends State<LapComposePage> {
  final _files = <LcFile>[];
  var _avail = <File>[];
  final _lapN = <String, int>{}; // จำนวน lap ของแต่ละไฟล์ในรายการ
  final _on = <LcLap>[]; // รอบที่ติ๊ก (ตามลำดับ = สี)
  LcLap? _ref;
  bool _byDist = true;
  final _params = <String>[];
  // ลากเลือกช่วง / คลิกขวา
  double? _pDown, _sa, _sb;
  double _pMoved = 0;
  bool _pSel = false, _pPan = false, _pRight = false;

  /// สเกลแกน Y กำหนดเอง (ต่อชื่อค่า · จำไว้)
  (double, double)? _lcScale(String name) {
    final v = widget.hub.settings.lcScale[name.replaceAll(RegExp(r'[|=]'), ' ')];
    if (v == null) return null;
    final p = v.split(',');
    final a = double.tryParse(p[0]), b = p.length > 1 ? double.tryParse(p[1]) : null;
    return a == null || b == null || b <= a ? null : (a, b);
  }

  /// คลิกขวาที่กราฟ → Graph Properties: ค่าที่โชว์ · ลำดับ · สเกล อัตโนมัติ / กำหนดเอง
  Future<void> _props() async {
    final st = widget.hub.settings;
    final ps = [..._params];
    final man = {for (final p in ps) p: _lcScale(p)};
    final ctl = <String, (TextEditingController, TextEditingController)>{};
    (TextEditingController, TextEditingController) ctlOf(String p) => ctl.putIfAbsent(p, () {
          final m = man[p];
          return (TextEditingController(text: m == null ? '' : '${m.$1}'), TextEditingController(text: m == null ? '' : '${m.$2}'));
        });
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return AlertDialog(
          title: const Text('Graph Properties'),
          content: SizedBox(
            width: 560,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (ps.isEmpty) Text(tr('ยังไม่ได้เลือกค่า'), style: TextStyle(color: Ui.text3)),
              for (var i = 0; i < ps.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(child: Text(ps[i], maxLines: 1, overflow: TextOverflow.ellipsis)),
                    DropdownButton<bool>(
                      value: man[ps[i]] != null,
                      isDense: true,
                      underline: const SizedBox(),
                      items: const [
                        DropdownMenuItem(value: false, child: Text('อัตโนมัติ')),
                        DropdownMenuItem(value: true, child: Text('กำหนดเอง')),
                      ],
                      onChanged: (v) => set(() => man[ps[i]] = v == true ? (man[ps[i]] ?? (0.0, 100.0)) : null),
                    ),
                    const SizedBox(width: 6),
                    for (final j in const [0, 1])
                      SizedBox(
                        width: 72,
                        child: man[ps[i]] == null
                            ? const SizedBox()
                            : Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: TextField(
                                  controller: j == 0 ? ctlOf(ps[i]).$1 : ctlOf(ps[i]).$2,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                  style: const TextStyle(fontSize: 13),
                                  decoration: InputDecoration(isDense: true, labelText: j == 0 ? 'Min' : 'Max', border: const OutlineInputBorder()),
                                  onChanged: (_) {
                                    final c = ctlOf(ps[i]);
                                    final a = double.tryParse(c.$1.text), b = double.tryParse(c.$2.text);
                                    if (a != null && b != null && b > a) man[ps[i]] = (a, b);
                                  },
                                ),
                              ),
                      ),
                    IconButton(
                      tooltip: tr('ย้ายขึ้น'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_upward, size: 18),
                      onPressed: i == 0 ? null : () => set(() => ps.insert(i - 1, ps.removeAt(i))),
                    ),
                    IconButton(
                      tooltip: tr('เอาค่านี้ออก'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => set(() => ps.removeAt(i)),
                    ),
                  ]),
                ),
              const SizedBox(height: 6),
              Text(tr('เพิ่มค่า = ปุ่ม "เลือกค่า" บนแถบเครื่องมือ · กำหนดเอง = ล็อกแกนตั้ง Min / Max (จำไว้)'), style: TextStyle(fontSize: 11.5, color: Ui.text3)),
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
    for (final e in man.entries) {
      st.setLcScale(e.key, e.value);
    }
    setState(() {
      _params
        ..clear()
        ..addAll(ps);
    });
  }
  double? _cur; // ตำแหน่งเคอร์เซอร์ (หน่วยแกน X)
  final _kf = FocusNode(debugLabel: 'lapcomp');
  double? _xa, _xb; // ช่วงที่ซูม (null = ทั้งรอบ)
  bool _follow = false;
  int _view = 0; // 0 กราฟ · 1 Split report · 2 XY scatter · 3 ตารางน้ำมัน/ไฟ
  bool get _split => _view == 1;
  // รอบที่เลือก → LogRun (ใช้กับ XY / ตาราง) · สร้างใหม่เมื่อรายการรอบหรือหน้าเปลี่ยน (XY แปลงหน่วยในสำเนาของตัวเอง)
  String _runsKey = '';
  Future<List<LogRun>>? _runsF;
  Future<List<LogRun>> _lapRuns(String k) {
    if (_runsF == null || k != _runsKey) {
      _runsKey = k;
      final laps = List<LcLap>.from(_on);
      _runsF = Future.wait([for (final l in laps) LogRun.fromLap('${l.file.path}#L${l.n}', l.label, l.t, l.v)])
          .then((v) => v.whereType<LogRun>().toList());
    }
    return _runsF!;
  }

  Widget _lapView(bool xy) {
    final k = '${_on.map((l) => l.id).join('|')}#$xy';
    return FutureBuilder<List<LogRun>>(
      key: ValueKey(k),
      future: _lapRuns(k),
      builder: (ctx, s) => !s.hasData
          ? const Center(child: CircularProgressIndicator())
          : s.data!.isEmpty
              ? Center(child: Text('รอบที่เลือกไม่มีค่ารถใน log', style: TextStyle(color: Ui.text3)))
              : xy
                  ? XyPlotPage(key: ValueKey('xy$k'), hub: widget.hub, runs: s.data)
                  : MapTablePage(key: ValueKey('mt$k'), hub: widget.hub, runs: s.data),
    );
  }
        },
      );
  String _msg = '';
  double? _seekAt; // จุดที่กด MAX/MIN ล่าสุด
  String _seekMsg = '';
  bool _busy = false;
  int _tagN = 0;

  @override
  void initState() {
    super.initState();
    _scan(); // เปิดหน้าเปล่า ไม่โหลดไฟล์เอง — ผู้ใช้เลือกไฟล์จากรายการ / เปิดไฟล์… เอง
  }

  // ---------------- ไฟล์ ----------------
  Future<void> _scan({bool autoLoad = false}) async {
    final out = <File>[];
    for (final fn in [DataLogger.dir, LapTimer.dir]) {
      try {
        final d = await fn();
        out.addAll(d.listSync(recursive: true).whereType<File>().where((f) => LcFile.isLapLog(f.path)));
      } catch (_) {}
    }
    out.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    if (!mounted) return;
    setState(() => _avail = out);
    // นับ lap ของแต่ละไฟล์ (ทีละไฟล์ ไม่ค้างหน้าจอ)
    for (final f in out.take(60)) {
      final n = await LcFile.quickLapCount(f.path);
      if (!mounted) return;
      if (_lapN[f.path] != n) setState(() => _lapN[f.path] = n);
    }
    // เปิดหน้า → โหลดไฟล์ล่าสุดที่ "มีรอบ" (ไม่ใช่ไฟล์ล่าสุดที่ไม่มีรอบ แล้วขึ้น no laps)
    if (autoLoad && _files.isEmpty) {
      final f = out.where((f) => (_lapN[f.path] ?? 0) > 0).firstOrNull;
      if (f != null) await _load(f.path);
    }
  }

  Future<void> _pick() async {
    final fs = await openFiles(acceptedTypeGroups: const [
      XTypeGroup(label: 'Lap log (pit_*.csv / *_data.csv)', extensions: ['csv']),
    ]);
    for (final f in fs) {
      await _load(f.path);
    }
  }

  Future<void> _load(String path) async {
    if (_files.any((f) => f.path == path)) return;
    setState(() {
      _busy = true;
      _msg = '';
    });
    final (lf, err) = await LcFile.load(path);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (lf == null) {
        _msg = '${lf == null ? path.split(RegExp(r'[\\/]')).last : ''}: ${tr(err)}';
        return;
      }
      lf.tag = ++_tagN;
      _files.add(lf);
      // ยังไม่มีรอบที่เลือก → เลือกรอบดีสุด 2 รอบของไฟล์นี้
      if (_on.isEmpty) {
        final s = List.of(lf.laps)..sort((a, b) => a.ms.compareTo(b.ms));
        for (final l in s.take(2)) {
          _toggle(l, true);
        }
      }
      _autoParams();
    });
  }

  void _close(LcFile f) {
    setState(() {
      _files.remove(f);
      _on.removeWhere((l) => l.file == f);
      if (_ref?.file == f) _ref = _on.isEmpty ? null : _on.first;
      _cur = null;
      _xa = _xb = null;
    });
  }

  void _toggle(LcLap l, bool on) {
    if (on) {
      if (_on.length >= _kLc.length || _on.contains(l)) return;
      _on.add(l);
      _ref ??= l;
    } else {
      _on.remove(l);
      if (_ref == l) _ref = _on.isEmpty ? null : _on.first;
    }
    _xa = _xb = null;
  }

  List<String> get _keys {
    final k = <String>[];
    for (final l in _on.isEmpty ? [for (final f in _files) ...f.laps] : _on) {
      for (final x in l.v.keys) {
        if (!k.contains(x)) k.add(x);
      }
    }
    return k;
  }

  void _autoParams() {
    _params.removeWhere((p) => !_keys.contains(p));
    if (_params.isNotEmpty) return;
    final l = _ref;
    if (l == null) return;
    for (final k in [l.v.containsKey(kGpsSpeed) ? kGpsSpeed : l.speedKey, l.rpmKey, l.tpsKey]) {
      if (k != null && !_params.contains(k)) _params.add(k);
    }
    if (_params.isEmpty) _params.addAll(l.v.keys.take(2));
  }

  Future<void> _chooseParams() async {
    final keys = _keys;
    final sel = List<String>.of(_params);
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('เลือกค่า (สูงสุด 4)'),
          content: SizedBox(
            width: 420,
            height: 460,
            child: ListView(children: [
              for (final k in keys)
                CheckboxListTile(
                  dense: true,
                  value: sel.contains(k),
                  title: Text(k),
                  onChanged: (v) => set(() {
                    if (v == true) {
                      if (sel.length < 4) sel.add(k);
                    } else {
                      sel.remove(k);
                    }
                  }),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
            FilledButton(
                onPressed: () {
                  setState(() => _params
                    ..clear()
                    ..addAll(sel));
                  Navigator.pop(ctx);
                },
                child: const Text('ตกลง')),
          ],
        ),
      ),
    );
  }

  // ---------------- แกน X ----------------
  /// ตัวคูณระยะ ให้ทุกรอบยาวเท่ารอบอ้างอิง (Distance scaled to reference)
  double _k(LcLap l) {
    final r = _ref;
    if (!_byDist || r == null || l.dist <= 0 || r.dist <= 0) return 1;
    return r.dist / l.dist;
  }

  double get _xMax {
    if (_on.isEmpty) return 1;
    if (_byDist) return math.max(_ref?.dist ?? 1, 1);
    return _on.map((l) => l.t.isEmpty ? 0.0 : l.t.last).reduce((a, b) => math.max(a, b)).clamp(1.0, 1e9).toDouble();
  }

  double get _a => _xa ?? 0;
  double get _b => _xb ?? _xMax;

  /// ตำแหน่งจริงในรอบ l ของ x บนกราฟ
  double _real(LcLap l, double x) => _byDist ? x / _k(l) : x;

  Color _col(LcLap l) => _kLc[_on.indexOf(l) % _kLc.length];

  bool get _distOk => _on.isNotEmpty && _on.every((l) => l.hasGps);

  @override
  void dispose() {
    _kf.dispose();
    super.dispose();
  }

  /// คีย์ลัดแบบหน้า Timeplot: ← → เลื่อนเคอร์เซอร์ (Shift ×10) · Ctrl + ← → เลื่อนกราฟ · ↑ ↓ ซูม · Home ทั้งรอบ
  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (_on.isEmpty) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final hk = HardwareKeyboard.instance;
    final a = _a, b = _b, w = b - a;
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      final dir = k == LogicalKeyboardKey.arrowRight ? 1.0 : -1.0;
      if (hk.isControlPressed) {
        // เลื่อนช่วงที่ซูม 10 %
        if (_xa != null) {
          final na = (a + dir * w * 0.1).clamp(0.0, math.max(0.0, _xMax - w)).toDouble();
          setState(() {
            _xa = na;
            _xb = na + w;
          });
        }
        return KeyEventResult.handled;
      }
      // ก้าวละ 5 m (ระยะทาง) / 0.1 s (เวลา) · Shift = ×10
      final step = (_byDist ? 5.0 : 0.1) * (hk.isShiftPressed ? 10 : 1);
      final c = ((_cur ?? (a + w / 2)) + dir * step).clamp(0.0, _xMax).toDouble();
      setState(() {
        _cur = c;
        // เคอร์เซอร์ออกนอกจอ → เลื่อนกราฟตาม
        if (_xa != null && (c < a || c > b)) {
          final na = (c < a ? c - w * 0.1 : c - w * 0.9).clamp(0.0, math.max(0.0, _xMax - w)).toDouble();
          _xa = na;
          _xb = na + w;
        }
      });
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      _zoom(_cur ?? (a + w / 2), k == LogicalKeyboardKey.arrowUp ? 0.8 : 1.25);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.home) {
      setState(() => _xa = _xb = null);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _zoom(double at, double f) {
    final a = _a, b = _b;
    var na = at - (at - a) * f, nb = at + (b - at) * f;
    final full = _xMax;
    if (nb - na >= full) {
      _xa = _xb = null;
    } else {
      if (na < 0) {
        nb -= na;
        na = 0;
      }
      if (nb > full) {
        na -= nb - full;
        nb = full;
      }
      _xa = math.max(0, na);
      _xb = nb;
    }
    setState(() {});
  }

  // ---------------- ข้อมูลกราฟ ----------------
  List<_Ser> _serOf(String k) => [
        for (final l in _on.reversed) // อ้างอิงวาดทีหลัง (อยู่บนสุด)
          if (l.v[k] != null)
            _Ser(_col(l), [for (var i = 0; i < l.t.length; i++) _byDist ? l.d[i] * _k(l) : l.t[i]], l.v[k]!, 'L${l.n}',
                l == _ref ? 2.2 : 1.5),
      ];

  List<_Ser> _gapSer() {
    final r = _ref;
    if (r == null || !_byDist) return const [];
    const n = 600;
    final out = <_Ser>[];
    for (final l in _on.reversed) {
      if (l == r) continue;
      final xs = <double>[], ys = <double?>[];
      for (var i = 0; i <= n; i++) {
        final x = r.dist * i / n;
        xs.add(x);
        ys.add(l.tAtD(_real(l, x)) - r.tAtD(x));
      }
      // เกลี่ยเส้น (เฉลี่ย ±3 จุด ≈ ±1.5 % ของรอบ) ให้อ่านง่าย ไม่ยึกยัก
      final sm = List<double?>.filled(ys.length, null);
      for (var i = 0; i < ys.length; i++) {
        var sum = 0.0, c = 0;
        for (var j = math.max(0, i - 3); j <= math.min(ys.length - 1, i + 3); j++) {
          final y = ys[j];
          if (y != null && y.isFinite) {
            sum += y;
            c++;
          }
        }
        sm[i] = c == 0 ? null : sum / c;
      }
      ys
        ..clear()
        ..addAll(sm);
      out.add(_Ser(_col(l), xs, ys, 'L${l.n}', 1.8));
    }
    return out;
  }

  // ---------------- หน้าจอ ----------------
  @override
  Widget build(BuildContext context) {
    if (_byDist && _on.isNotEmpty && !_distOk) _byDist = false;
    return Scaffold(
      backgroundColor: Ui.bg,
      appBar: AppBar(
        backgroundColor: Ui.panel,
        title: const Text('Lap log composition'),
        actions: [
          if (_busy) const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
          carImportButton(context, _scan),
          TextButton.icon(onPressed: _pick, icon: const Icon(Icons.folder_open), label: const Text('เปิดไฟล์…')),
          IconButton(tooltip: tr('ค้นหาไฟล์ใหม่'), onPressed: _scan, icon: const Icon(Icons.refresh)),
          const SizedBox(width: 6),
        ],
      ),
      body: Focus(
        focusNode: _kf,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FoldSide(s: widget.hub.settings, id: 'lapcomp', label: 'รอบ', width: 290, child: _left()),
          const SizedBox(width: 8),
          Expanded(child: _center()),
          const SizedBox(width: 8),
          _isOpen('lc_map') ? SizedBox(width: 400, child: _mapPanel()) : _vStrip('lc_map', 'แผนที่'),
        ]),
      ),
      ),
    );
  }

  Widget _box(String title, Widget child, {Widget? action}) => Container(
        decoration: BoxDecoration(color: Ui.panel, border: Border.all(color: Ui.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Ui.header(title, action: action),
          Expanded(child: child),
        ]),
      );

  // ---------- พับ/เปิด หัวข้อ (จำไว้) ----------
  bool _isOpen(String k) => widget.hub.settings.sideOpen(k);
  void _flip(String k) => setState(() => widget.hub.settings.setSideOpen(k, !_isOpen(k)));

  /// แถบพับแนวนอน: ▸ ชื่อ (คลิก = เปิด)
  Widget _hStrip(String k, String title) => InkWell(
        onTap: () => _flip(k),
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(color: Ui.panel, border: Border.all(color: Ui.border)),
          child: Row(children: [
            Icon(Icons.chevron_right, size: 16, color: Ui.text2),
            const SizedBox(width: 4),
            Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Ui.text2, fontWeight: FontWeight.w700))),
          ]),
        ),
      );

  /// ปุ่มพับเล็ก ๆ มุมซ้ายบนของหัวข้อที่เปิดอยู่
  Widget _foldBtn(String k) => Tooltip(
        message: tr('พับ'),
        child: InkWell(
          onTap: () => _flip(k),
          child: Container(
            width: 20,
            height: 18,
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)),
            child: Icon(Icons.expand_more, size: 16, color: Ui.text2),
          ),
        ),
      );

  /// แถบพับแนวตั้ง (แผงขวา): ‹ + ชื่อแนวตั้ง
  Widget _vStrip(String k, String title) => InkWell(
        onTap: () => _flip(k),
        child: Tooltip(
          message: tr('เปิด'),
          child: Container(
            width: 30,
            color: Ui.panel,
            child: Column(children: [
              const SizedBox(height: 10),
              Icon(Icons.chevron_left, color: Ui.text2),
              const SizedBox(height: 8),
              RotatedBox(quarterTurns: 1, child: Text(tr(title), style: TextStyle(color: Ui.text3, fontWeight: FontWeight.w800))),
            ]),
          ),
        ),
      );

  /// กราฟที่พับได้ (เปิด = Expanded / ความสูงที่ตั้ง · พับ = แถบชื่อ)
  List<Widget> _foldChart(String k, String title, Widget chart, {double? h, String? seek}) {
    if (!_isOpen(k)) return [_hStrip(k, title), const SizedBox(height: 4)];
    final w = Stack(children: [
      Positioned.fill(child: chart),
      Positioned(left: 2, top: 1, child: _foldBtn(k)),
      if (seek != null)
        Positioned(
          right: 4,
          top: 2,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _seekBtn(seek, true),
            const SizedBox(width: 4),
            _seekBtn(seek, false),
          ]),
        ),
    ]);
    return [h == null ? Expanded(child: w) : SizedBox(height: h, child: w), const SizedBox(height: 4)];
  }

  /// ปุ่มหาค่าสูงสุด / ต่ำสุด ของค่านี้ (ทุกรอบที่ติ๊ก) → ย้ายเคอร์เซอร์ไปจุดนั้น + แผนที่ชี้ตำแหน่ง
  Widget _seekBtn(String k, bool hi) => Tooltip(
        message: tr(hi ? 'ไปจุดสูงสุดของค่านี้' : 'ไปจุดต่ำสุดของค่านี้'),
        child: InkWell(
          onTap: () => _seek(k, hi),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: Colors.black54, border: Border.all(color: Ui.border), borderRadius: BorderRadius.circular(3)),
            child: Text(hi ? 'MAX ▲' : 'MIN ▼', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: hi ? const Color(0xFFFF6B5B) : const Color(0xFF5BB8FF))),
          ),
        ),
      );

  void _seek(String k, bool hi) {
    LcLap? bl;
    var bi = -1;
    double? bv;
    for (final l in _on) {
      final a = l.v[k];
      if (a == null) continue;
      for (var i = 0; i < a.length && i < l.t.length; i++) {
        final x = a[i];
        if (x == null) continue;
        if (bv == null || (hi ? x > bv : x < bv)) {
          bv = x;
          bl = l;
          bi = i;
        }
      }
    }
    if (bl == null || bv == null) return;
    final x = _byDist ? bl.d[bi] * _k(bl) : bl.t[bi];
    final v = bv;
    setState(() {
      _cur = x;
      // อยู่นอกช่วงที่ซูม → เลื่อนให้จุดนั้นอยู่กลาง
      if (_xa != null && (x < _a || x > _b)) {
        final w = _b - _a;
        final na = (x - w / 2).clamp(0.0, math.max(0.0, _xMax - w)).toDouble();
        _xa = na;
        _xb = na + w;
      }
      _seekAt = x;
      _seekMsg = '$k ${hi ? 'MAX' : 'MIN'} ${v.toStringAsFixed(v.abs() >= 100 ? 0 : 1)} · L${bl!.n} @ ${_byDist ? '${x.toStringAsFixed(0)} m' : '${x.toStringAsFixed(2)} s'}';
    });
    _kf.requestFocus();
  }

  /// ป้ายจำนวน lap (เขียว = มี lap · เทา = ไม่มี · ว่าง = กำลังนับ)
  Widget _lapTag(int? n) {
    if (n == null) return const SizedBox(width: 44);
    final has = n > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: has ? const Color(0xFF22B455).withValues(alpha: 0.22) : Colors.white10,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: has ? const Color(0xFF22B455) : Colors.white24),
      ),
      child: Text(has ? '$n lap' : tr('ไม่มี lap'),
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: has ? const Color(0xFF7CE3A0) : Ui.text3)),
    );
  }

  // ---------- ซ้าย: ไฟล์ + รอบ ----------
  Widget _left() {
    final notLoaded = _avail.where((f) => !_files.any((x) => x.path == f.path)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: Ui.panel,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        // เมนูไฟล์เด้งออกไปทางขวา (ไม่ทับรายการรอบ · รอบที่ติ๊กไว้ยังเห็นอยู่)
        child: LayoutBuilder(
          builder: (context, box) => PopupMenuButton<String>(
            enabled: _avail.isNotEmpty,
            tooltip: tr('เพิ่มไฟล์'),
            position: PopupMenuPosition.under,
            offset: Offset(box.maxWidth + 8, -34),
            constraints: const BoxConstraints(minWidth: 360, maxWidth: 520),
            itemBuilder: (_) => [
              // ทุกไฟล์อยู่ในรายการเสมอ (ไฟล์ที่เปิดแล้วมี ✓ ไม่หายไปจากรายการ)
              for (final f in _avail.take(60))
                PopupMenuItem(
                  value: f.path,
                  height: 36,
                  enabled: _lapN[f.path] != 0, // ไม่มีรอบ = โหลดไม่ได้อยู่แล้ว
                  child: Row(children: [
                    SizedBox(
                      width: 22,
                      child: _files.any((x) => x.path == f.path) ? Icon(Icons.check, size: 16, color: Ui.accent) : null,
                    ),
                    Expanded(child: Text(f.path.split(RegExp(r'[\\/]')).last, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
                    const SizedBox(width: 6),
                    _lapTag(_lapN[f.path]),
                  ]),
                ),
            ],
            onSelected: _load, // ไฟล์ที่เปิดอยู่แล้ว = ไม่ทำอะไร (_load ข้ามเอง)
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(
                  child: Text(notLoaded.isEmpty ? 'ไม่มีไฟล์อื่นในโฟลเดอร์ log' : '+ เพิ่มไฟล์ (${notLoaded.length})',
                      style: TextStyle(color: Ui.text2, fontSize: 13)),
                ),
                Icon(Icons.arrow_right, color: Ui.text3),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Expanded(
        child: _box(
          'รอบ — ติ๊กเพื่อเทียบ',
          _files.isEmpty
              ? Center(
                  child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                      _msg.isNotEmpty
                          ? _msg
                          : 'ยังไม่มีไฟล์\n\nใช้ได้ 2 แบบ:\n• log จากหน้า PIT (pit_….csv)\n• log ในรถ (lap_…_data.csv + lap_….json) ก๊อปจากมือถือมาแล้วกด "เปิดไฟล์…"',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Ui.text3)),
                ))
              : ListView(padding: const EdgeInsets.symmetric(vertical: 4), children: [
                  if (_msg.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(_msg, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12))),
                  for (final f in _files) ..._fileRows(f),
                ]),
        ),
      ),
      if (_on.isNotEmpty) ...[
        const SizedBox(height: 6),
        if (_isOpen('lc_style'))
          Stack(children: [_style(), Positioned(right: 2, top: 2, child: _foldBtn('lc_style'))])
        else
          _hStrip('lc_style', tr('สรุปการขับ (คันเร่งสุด / เบรกหนัก / เข้าโค้ง)')),
      ],
    ]);
  }

  List<Widget> _fileRows(LcFile f) {
    final best = f.laps.reduce((a, b) => a.ms <= b.ms ? a : b);
    return [
      Container(
        color: Ui.bg,
        padding: const EdgeInsets.fromLTRB(8, 4, 0, 4),
        child: Row(children: [
          Icon(f.kind == 'pit' ? Icons.podcasts : Icons.directions_car, size: 16, color: Ui.text3),
          const SizedBox(width: 6),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.short, style: TextStyle(fontWeight: FontWeight.w800, color: Ui.text)),
              Text('${f.track.isEmpty ? f.name : f.track} · ${f.laps.length} ${tr('รอบ')}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Ui.text3)),
            ]),
          ),
          IconButton(tooltip: tr('ปิดไฟล์'), iconSize: 18, onPressed: () => _close(f), icon: Icon(Icons.close, color: Ui.text3)),
        ]),
      ),
      for (final l in f.laps)
        InkWell(
          onTap: () => setState(() {
            _toggle(l, !_on.contains(l));
            _autoParams();
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            child: Row(children: [
              Checkbox(
                value: _on.contains(l),
                activeColor: _on.contains(l) ? _col(l) : null,
                visualDensity: VisualDensity.compact,
                onChanged: (v) => setState(() {
                  _toggle(l, v == true);
                  _autoParams();
                }),
              ),
              SizedBox(width: 38, child: Text('L${l.n}', style: TextStyle(color: Ui.text2))),
              Expanded(
                child: Text('${fmtLap(l.ms)}${l.estimated ? ' ~' : ''}',
                    style: TextStyle(fontWeight: FontWeight.w800, fontFamily: Ui.numFont, color: l == best ? _kGood : Ui.text)),
              ),
              if (l == _ref)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(border: Border.all(color: Ui.accent), borderRadius: BorderRadius.circular(4)),
                  child: Text('REF', style: TextStyle(fontSize: 10, color: Ui.accent, fontWeight: FontWeight.w900)),
                ),
              const SizedBox(width: 6),
            ]),
          ),
        ),
    ];
  }

  /// แถบสรุปการขับ (คันเร่งสุด / เบรกหนัก / เข้าโค้ง)
  Widget _style() {
    Widget bar(String k, double? f, Color c) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Row(children: [
            SizedBox(width: 96, child: Text(k, style: TextStyle(fontSize: 11, color: Ui.text3))),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(value: f ?? 0, minHeight: 7, color: c, backgroundColor: Colors.white10),
              ),
            ),
            SizedBox(
                width: 40,
                child: Text(f == null ? '-' : '${(f * 100).round()}%',
                    textAlign: TextAlign.right, style: TextStyle(fontSize: 11, color: Ui.text2))),
          ]),
        );
    return Container(
      constraints: const BoxConstraints(maxHeight: 260),
      color: Ui.panel,
      padding: const EdgeInsets.all(8),
      child: ListView(shrinkWrap: true, children: [
        for (final l in _on) ...[
          Text('${l.label}   ${fmtLap(l.ms)}', style: TextStyle(fontWeight: FontWeight.w800, color: _col(l), fontSize: 12)),
          bar(tr('คันเร่งสุด'), l.fullThrottle, _col(l)),
          bar(tr('เบรกหนัก'), l.heavyBraking, _col(l)),
          bar(tr('เข้าโค้ง'), l.cornering, _col(l)),
          const SizedBox(height: 6),
        ],
      ]),
    );
  }

  // ---------- กลาง: กราฟ + ตาราง ----------
  Widget _center() {
    final r = _ref;
    if (_on.isEmpty || r == null) {
      return _box('กราฟ', Center(child: Text('เลือกรอบทางซ้ายเพื่อดูกราฟ', style: TextStyle(color: Ui.text3))));
    }
    final xu = _byDist ? 'm' : 's';
    final gap = _byDist && _on.length > 1;
    if (_view >= 2) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _toolbar(),
        const SizedBox(height: 6),
        Expanded(child: _lapView(_view == 2)),
      ]);
    }
    if (_split) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _toolbar(),
        const SizedBox(height: 6),
        Expanded(
          child: SplitReport(
            ref: r,
            laps: [for (final f in _files) ...f.laps],
            ticked: _on,
            colorOf: (l) => _on.contains(l) ? _col(l) : null,
          ),
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _toolbar(),
      const SizedBox(height: 6),
      if (gap) ..._foldChart('lc_gap', 'Time compared (${tr('เทียบรอบอ้างอิง')}, s)', _chart('Time compared (${tr('เทียบรอบอ้างอิง')}, s)', _gapSer(), zero: true, dec: 2),
          h: _params.any((p) => _isOpen('lc_p_$p')) ? 150 : null),
      for (final p in _params) ..._foldChart('lc_p_$p', p, _chart(p, _serOf(p)), seek: p),
      if (_params.isEmpty) Expanded(child: Center(child: Text('ยังไม่ได้เลือกค่า', style: TextStyle(color: Ui.text3)))),
      if (_params.isNotEmpty && !_params.any((p) => _isOpen('lc_p_$p')) && !(gap && _isOpen('lc_gap'))) const Spacer(),
      _cursorLine(xu),
      const SizedBox(height: 4),
      if (_isOpen('lc_table'))
        Stack(children: [_table(), Positioned(right: 2, top: 2, child: _foldBtn('lc_table'))])
      else
        _hStrip('lc_table', tr('ตารางเทียบรอบ')),
    ]);
  }

  Widget _toolbar() {
    final r = _ref!;
    Widget lab(String s) => Padding(padding: const EdgeInsets.only(right: 6), child: Text(s, style: TextStyle(color: Ui.text2)));
    return Container(
      color: Ui.panel,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 14, runSpacing: 4, children: [
        SegmentedButton<int>(
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: [
            ButtonSegment(value: 0, icon: const Icon(Icons.show_chart, size: 16), label: Text(tr('กราฟ'))),
            const ButtonSegment(value: 1, icon: Icon(Icons.table_chart_outlined, size: 16), label: Text('Split report')),
            const ButtonSegment(value: 2, icon: Icon(Icons.scatter_plot_outlined, size: 16), label: Text('XY Scatter')),
            ButtonSegment(value: 3, icon: const Icon(Icons.grid_on, size: 16), label: Text(tr('ตารางน้ำมัน / ไฟ'))),
          ],
          selected: {_view},
          onSelectionChanged: (v) => setState(() => _view = v.first),
        ),
        if (_view == 0) Row(mainAxisSize: MainAxisSize.min, children: [
          lab(tr('แกน X')),
          SegmentedButton<bool>(
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              ButtonSegment(value: true, label: const Text('ระยะทาง'), enabled: _distOk),
              const ButtonSegment(value: false, label: Text('เวลา')),
            ],
            selected: {_byDist},
            onSelectionChanged: (v) => setState(() {
              _byDist = v.first;
              _cur = null;
              _xa = _xb = null;
            }),
          ),
        ]),
        if (_view < 2) Row(mainAxisSize: MainAxisSize.min, children: [
          lab(tr('รอบอ้างอิง')),
          DropdownButton<LcLap>(
            value: r,
            underline: const SizedBox.shrink(),
            items: [for (final l in _on) DropdownMenuItem(value: l, child: Text('${l.label}  ${fmtLap(l.ms)}', style: TextStyle(color: _col(l))))],
            onChanged: (l) => setState(() {
              _ref = l;
              _cur = null;
              _xa = _xb = null;
            }),
          ),
        ]),
        if (_view == 0) OutlinedButton.icon(onPressed: _chooseParams, icon: const Icon(Icons.tune, size: 18), label: Text('${tr('เลือกค่า')} (${_params.length}/4)')),
        if (_xa != null && _view == 0)
          TextButton.icon(
              onPressed: () => setState(() => _xa = _xb = null), icon: const Icon(Icons.zoom_out_map, size: 18), label: const Text('ดูทั้งรอบ')),
        if (_view == 0) Text(tr('ลากซ้ายแล้วปล่อย = ซูม · ล้อเมาส์ = ซูม · ดับเบิลคลิก = ทั้งรอบ · คลิกขวา = Graph Properties · คลิกขวาลาก / Ctrl + ลาก = เลื่อน · ← → เลื่อนเคอร์เซอร์ (Shift ×10) · ↑ ↓ ซูม · Home ทั้งรอบ'), style: TextStyle(fontSize: 11, color: Ui.text3)),
      ]),
    );
  }

  Widget _chart(String title, List<_Ser> ser, {bool zero = false, int dec = 1}) {
    return Container(
      decoration: BoxDecoration(color: const Color(0xFF111315), border: Border.all(color: Ui.border)),
      child: LayoutBuilder(builder: (ctx, c) {
        double xOf(double px) => _a + ((px - _LcChart.left) / math.max(1, c.maxWidth - _LcChart.left - _LcChart.right)).clamp(0.0, 1.0).toDouble() * (_b - _a);
        final pw = math.max(1.0, c.maxWidth - _LcChart.left - _LcChart.right);
        void pan(double dxPx) => setState(() {
              if (_xa == null) return;
              final dx = -dxPx / pw * (_b - _a);
              final w = _b - _a;
              final na = (_a + dx).clamp(0.0, math.max(0.0, _xMax - w)).toDouble();
              _xa = na;
              _xb = na + w;
            });
        // คลิกซ้ายลาก = เลือกช่วง → ปล่อย = ซูม · คลิกขวาลาก / Ctrl + ลาก / นิ้ว = เลื่อน · คลิกขวา = Graph Properties
        return Listener(
          onPointerSignal: (e) {
            if (e is PointerScrollEvent) _zoom(xOf(e.localPosition.dx), e.scrollDelta.dy > 0 ? 1.25 : 0.8);
          },
          onPointerDown: (e) {
            _pDown = e.localPosition.dx;
            _pMoved = 0;
            _pSel = false;
            _pRight = e.kind == PointerDeviceKind.mouse && (e.buttons & kSecondaryMouseButton) != 0;
            _pPan = e.kind == PointerDeviceKind.touch || (e.buttons & kPrimaryButton) == 0 || HardwareKeyboard.instance.isControlPressed;
          },
          onPointerMove: (e) {
            final x0 = _pDown;
            if (x0 == null) return;
            _pMoved += e.delta.dx.abs() + e.delta.dy.abs();
            if (_pPan) {
              if (_pRight && _pMoved < 5) return;
              pan(e.delta.dx);
              return;
            }
            if (!_pSel && (e.localPosition.dx - x0).abs() < 5) return;
            setState(() {
              _pSel = true;
              _sa = xOf(x0);
              _sb = xOf(e.localPosition.dx);
            });
          },
          onPointerUp: (e) {
            final x0 = _pDown;
            _pDown = null;
            if (x0 == null) return;
            if (_pSel) {
              final a = math.min(_sa!, _sb!), b = math.max(_sa!, _sb!);
              setState(() {
                _sa = _sb = null;
                if (b - a > (_byDist ? 5 : 0.05)) {
                  _xa = math.max(0, a);
                  _xb = math.min(_xMax, b);
                }
              });
            } else if (_pRight && _pMoved < 5) {
              _props();
            } else if (!_pPan && _pMoved < 5) {
              _kf.requestFocus();
              setState(() => _cur = xOf(e.localPosition.dx));
            }
            _pSel = _pPan = _pRight = false;
          },
          onPointerCancel: (_) {
            _pDown = null;
            _pSel = _pPan = _pRight = false;
            setState(() => _sa = _sb = null);
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.precise,
            child: GestureDetector(
              onDoubleTap: () => setState(() => _xa = _xb = null),
              child: CustomPaint(
                size: Size.infinite,
                painter: _LcChart(title, ser, _a, _b, _cur,
                    zero: zero, dec: dec, xUnit: _byDist ? 'm' : 's', man: _lcScale(title), selA: _sa, selB: _sb),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _cursorLine(String xu) {
    final x = _cur, r = _ref!;
    final parts = <String>[];
    if (x != null && x == _seekAt && _seekMsg.isNotEmpty) parts.add(_seekMsg);
    if (x != null) {
      parts.add(_byDist ? '${tr('ระยะ')} ${x.toStringAsFixed(0)} m' : '${tr('เวลา')} ${x.toStringAsFixed(2)} s');
      if (_byDist) {
        for (final l in _on) {
          if (l == r) continue;
          final g = l.tAtD(_real(l, x)) - r.tAtD(x);
          parts.add('L${l.n} ${g >= 0 ? '+' : '−'}${g.abs().toStringAsFixed(2)} s');
        }
      }
    }
    return Text(x == null ? tr('เลื่อนเมาส์บนกราฟเพื่อดูค่า') : parts.join('   |   '),
        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Ui.text2));
  }

  Widget _table() {
    final r = _ref!;
    final ns = _on.map((l) => l.sectors?.length ?? 0).fold<int>(0, (a, b) => math.max(a, b));
    int? bestS(int i) {
      int? b;
      for (final l in _on) {
        final sc = l.sectors;
        if (sc == null || i >= sc.length) continue;
        b = b == null ? sc[i] : math.min(b, sc[i]);
      }
      return b;
    }
    final bestMs = _on.map((l) => l.ms).reduce((a, b) => math.min(a, b));
    TextStyle st({Color? c, bool b = false}) => TextStyle(fontSize: 12.5, color: c ?? Ui.text, fontWeight: b ? FontWeight.w800 : FontWeight.w500, fontFamily: Ui.numFont);
    Widget cell(String s, {Color? c, bool b = false, TextAlign a = TextAlign.right}) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3), child: Text(s, textAlign: a, style: st(c: c, b: b)));
    Widget hd(String s) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(s, textAlign: TextAlign.right, style: TextStyle(fontSize: 11.5, color: Ui.text3, fontWeight: FontWeight.w700)));
    String n0(double? x) => x == null ? '-' : x.toStringAsFixed(0);
    String n1(double? x) => x == null ? '-' : x.toStringAsFixed(1);
    return Container(
      constraints: const BoxConstraints(maxHeight: 190),
      decoration: BoxDecoration(color: Ui.panel, border: Border.all(color: Ui.border)),
      child: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(decoration: BoxDecoration(color: Ui.bg), children: [
                hd(tr('รอบ')), hd(tr('เวลา')), hd('Gap (s)'),
                for (var i = 0; i < ns; i++) hd('S${i + 1}'),
                hd(tr('ระยะ (m)')), hd('V max'), hd('V min'), hd('RPM max'), hd('TPS ≥95%'),
              ]),
              for (final l in _on)
                TableRow(children: [
                  cell(l.label, c: _col(l), b: true, a: TextAlign.left),
                  cell('${fmtLap(l.ms)}${l.estimated ? ' ~' : ''}', c: l.ms == bestMs ? _kGood : null, b: true),
                  cell(l == r ? 'REF' : '${l.ms >= r.ms ? '+' : '−'}${((l.ms - r.ms).abs() / 1000).toStringAsFixed(3)}',
                      c: l == r ? Ui.accent : (l.ms < r.ms ? _kGood : const Color(0xFFFF6B6B))),
                  for (var i = 0; i < ns; i++)
                    () {
                      final sc = l.sectors;
                      if (sc == null || i >= sc.length) return cell('-');
                      return cell((sc[i] / 1000).toStringAsFixed(3), c: sc[i] == bestS(i) ? _kGood : null, b: sc[i] == bestS(i));
                    }(),
                  cell(l.hasGps ? l.dist.toStringAsFixed(0) : '-'),
                  cell(n1(l.maxOf(l.speedKey))),
                  cell(n1(l.minOf(l.speedKey))),
                  cell(n0(l.maxOf(l.rpmKey))),
                  cell(l.fullThrottle == null ? '-' : '${(l.fullThrottle! * 100).round()}%'),
                ]),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- ขวา: แผนที่ ----------
  Widget _mapPanel() {
    final s = widget.hub.settings;
    final trk = _ref?.file.track ?? '';
    return _box(
      trk.isEmpty ? 'แผนที่' : '${tr('แผนที่')} · $trk',
      action: IconButton(
          tooltip: tr('พับแผนที่'),
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          onPressed: () => _flip('lc_map'),
          icon: Icon(Icons.chevron_right, color: Ui.text2)),
      Stack(children: [
        Positioned.fill(
          child: ClipRect(
            child: CustomPaint(
              painter: _LcMap(
                laps: List.of(_on),
                ref: _ref,
                cols: {for (final l in _on) l: _col(l)},
                pos: (l) => _cur == null ? null : l.latLon(_real(l, _cur!), _byDist),
                style: MapStyle.of(s.pitMap),
                follow: _follow,
              ),
            ),
          ),
        ),
        Positioned(
          top: 6,
          right: 6,
          child: Row(children: [
            _mapBtn(_follow ? 'ตามเคอร์เซอร์' : 'ทั้งสนาม', _follow ? Icons.my_location : Icons.fit_screen, () => setState(() => _follow = !_follow)),
            const SizedBox(width: 6),
            MapStyleButton(value: s.pitMap, onChanged: (v) => setState(() => s.pitMap = v)),
          ]),
        ),
      ]),
    );
  }

  Widget _mapBtn(String t, IconData i, VoidCallback on) => InkWell(
        onTap: on,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(8)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(i, size: 16, color: Colors.white70),
            const SizedBox(width: 4),
            Text(t, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ]),
        ),
      );
}

// ======================================================================
//  กราฟ
// ======================================================================
class _Ser {
  _Ser(this.col, this.xs, this.ys, this.name, this.w);
  final Color col;
  final List<double> xs;
  final List<double?> ys;
  final String name;
  final double w;
}

double _nice(double raw) {
  if (raw <= 0 || !raw.isFinite) return 1;
  final e = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / e;
  return (f < 1.5 ? 1 : f < 3 ? 2 : f < 7 ? 5 : 10) * e;
}

class _LcChart extends CustomPainter {
  _LcChart(this.title, this.ser, this.xa, this.xb, this.cur, {this.zero = false, this.dec = 1, this.xUnit = '', this.man, this.selA, this.selB});
  final (double, double)? man; // สเกลกำหนดเอง (คลิกขวา → Graph Properties)
  final double? selA, selB; // ช่วงที่กำลังลากเลือก
  static const left = 54.0, right = 10.0, top = 18.0, bottom = 18.0;
  final String title;
  final List<_Ser> ser;
  final double xa, xb;
  final double? cur;
  final bool zero;
  final int dec;
  final String xUnit;

  void _txt(Canvas c, String s, Offset o, {Color col = const Color(0xFF8A8F98), double size = 10.5, bool right = false, bool center = false, Color? bg}) {
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: size, color: col, fontWeight: bg != null ? FontWeight.w800 : FontWeight.w500)), textDirection: TextDirection.ltr)
      ..layout();
    var p = o;
    if (right) p = Offset(o.dx - tp.width, o.dy);
    if (center) p = Offset(o.dx - tp.width / 2, o.dy);
    if (bg != null) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(p.dx - 3, p.dy - 1, tp.width + 6, tp.height + 2), const Radius.circular(3)), Paint()..color = bg);
    }
    tp.paint(c, p);
  }

  @override
  void paint(Canvas c, Size sz) {
    final w = sz.width - left - right, h = sz.height - top - bottom;
    if (w <= 10 || h <= 10 || xb <= xa) return;
    _txt(c, title, const Offset(left + 4, 2), col: const Color(0xFFD0D4DA), size: 11.5);
    // ช่วงแกน Y จากข้อมูลที่เห็น
    double? lo, hi;
    for (final s in ser) {
      for (var i = 0; i < s.xs.length; i++) {
        final x = s.xs[i], y = s.ys[i];
        if (y == null || x < xa || x > xb) continue;
        lo = lo == null ? y : math.min(lo, y);
        hi = hi == null ? y : math.max(hi, y);
      }
    }
    if (zero) {
      lo = math.min(lo ?? 0.0, 0.0);
      hi = math.max(hi ?? 0.0, 0.0);
    }
    if (lo == null || hi == null) {
      _txt(c, tr('ไม่มีข้อมูล'), Offset(left + w / 2, top + h / 2 - 6), center: true);
      return;
    }
    if (hi - lo < 1e-6) {
      hi += 1;
      lo -= 1;
    }
    final pad = (hi - lo) * 0.06;
    var yl = lo - pad, yh = hi + pad;
    final mm = man;
    if (mm != null) {
      yl = mm.$1;
      yh = mm.$2;
    }
    double px(double x) => left + (x - xa) / (xb - xa) * w;
    double py(double y) => top + h - (y - yl) / (yh - yl) * h;
    final grid = Paint()
      ..color = const Color(0xFF24282D)
      ..strokeWidth = 1;
    // แนวนอน
    final ys = _nice((yh - yl) / 5);
    for (var y = (yl / ys).ceil() * ys; y <= yh; y += ys) {
      c.drawLine(Offset(left, py(y)), Offset(left + w, py(y)), grid);
      _txt(c, y.toStringAsFixed(ys < 1 ? (ys < 0.1 ? 2 : 1) : 0), Offset(left - 4, py(y) - 6), right: true);
    }
    // แนวตั้ง
    final xs = _nice((xb - xa) / 8);
    for (var x = (xa / xs).ceil() * xs; x <= xb; x += xs) {
      c.drawLine(Offset(px(x), top), Offset(px(x), top + h), grid);
      final lab = xUnit == 'm' && xs >= 100 ? '${(x / 1000).toStringAsFixed(xs >= 1000 ? 0 : 1)} km' : '${x.toStringAsFixed(xs < 1 ? 1 : 0)} $xUnit';
      _txt(c, lab, Offset(px(x), top + h + 3), center: true);
    }
    if (selA != null && selB != null) {
      final a = px(math.max(xa, math.min(selA!, selB!))), b = px(math.min(xb, math.max(selA!, selB!)));
      if (b > a) {
        c.drawRect(Rect.fromLTRB(a, top, b, top + h), Paint()..color = const Color(0x33FFD200));
        final bp = Paint()
          ..color = const Color(0xCCFFD200)
          ..strokeWidth = 1;
        c.drawLine(Offset(a, top), Offset(a, top + h), bp);
        c.drawLine(Offset(b, top), Offset(b, top + h), bp);
      }
    }
    if (zero) {
      c.drawLine(Offset(left, py(0)), Offset(left + w, py(0)), Paint()
        ..color = const Color(0xFF6A7078)
        ..strokeWidth = 1);
    }
    c.save();
    c.clipRect(Rect.fromLTWH(left, top, w, h));
    for (final s in ser) {
      final p = Path();
      var pen = false;
      double lastX = -1e9;
      for (var i = 0; i < s.xs.length; i++) {
        final x = s.xs[i], y = s.ys[i];
        if (y == null) {
          pen = false;
          continue;
        }
        if (x < xa - (xb - xa) * 0.02 || x > xb + (xb - xa) * 0.02) {
          pen = false;
          continue;
        }
        final X = px(x);
        if (pen && (X - lastX).abs() < 0.6 && i + 1 < s.xs.length) continue;
        if (pen) {
          p.lineTo(X, py(y));
        } else {
          p.moveTo(X, py(y));
          pen = true;
        }
        lastX = X;
      }
      c.drawPath(p, Paint()
        ..color = s.col
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.w
        ..strokeJoin = StrokeJoin.round);
    }
    c.restore();
    // ชื่อเส้น
    var lx = left + w - 6;
    for (final s in ser.reversed.toList().reversed) {
      final tp = TextPainter(text: TextSpan(text: '— ${s.name}', style: TextStyle(fontSize: 10.5, color: s.col)), textDirection: TextDirection.ltr)..layout();
      lx -= tp.width + 10;
      tp.paint(c, Offset(lx, 2));
    }
    // เคอร์เซอร์
    final x = cur;
    if (x != null && x >= xa && x <= xb) {
      final X = px(x);
      c.drawLine(Offset(X, top), Offset(X, top + h), Paint()
        ..color = const Color(0xFFFF3B30)
        ..strokeWidth = 1);
      var ly = top + 2.0;
      for (final s in ser.reversed) {
        final y = _at(s, x);
        if (y == null) continue;
        c.drawCircle(Offset(X, py(y)), 3, Paint()..color = s.col);
        _txt(c, y.toStringAsFixed(dec), Offset(X + 6, ly), col: Colors.black, size: 11, bg: s.col);
        ly += 17;
      }
    }
  }

  static double? _at(_Ser s, double x) {
    final xs = s.xs;
    if (xs.isEmpty || x < xs.first || x > xs.last) return null;
    var lo = 0, hi = xs.length - 1;
    while (hi - lo > 1) {
      final m = (lo + hi) >> 1;
      if (xs[m] <= x) {
        lo = m;
      } else {
        hi = m;
      }
    }
    final a = s.ys[lo], b = s.ys[hi];
    if (a == null) return b;
    if (b == null) return a;
    final span = xs[hi] - xs[lo];
    return span <= 0 ? a : a + (b - a) * (x - xs[lo]) / span;
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => true;
}

// ======================================================================
//  แผนที่
// ======================================================================
class _LcMap extends CustomPainter {
  _LcMap({required this.laps, required this.ref, required this.cols, required this.pos, required this.style, required this.follow})
      : super(repaint: style.isNone ? null : TileCache.i);
  final List<LcLap> laps;
  final LcLap? ref;
  final Map<LcLap, Color> cols;
  final (double, double)? Function(LcLap) pos;
  final MapStyle style;
  final bool follow;

  @override
  void paint(Canvas c, Size sz) {
    c.drawRect(Offset.zero & sz, Paint()..color = const Color(0xFF101214));
    final pts = <Offset>[];
    for (final l in laps) {
      for (var i = 0; i < l.lat.length; i++) {
        final a = l.lat[i], o = l.lon[i];
        if (a != null && o != null) pts.add(merc(a, o));
      }
    }
    if (pts.length < 2) {
      final tp = TextPainter(text: TextSpan(text: tr('ไม่มีพิกัด GPS ในรอบที่เลือก'), style: TextStyle(color: Ui.text3)), textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(c, Offset((sz.width - tp.width) / 2, (sz.height - tp.height) / 2));
      return;
    }
    var minX = pts.first.dx, maxX = minX, minY = pts.first.dy, maxY = minY;
    for (final o in pts) {
      minX = math.min(minX, o.dx);
      maxX = math.max(maxX, o.dx);
      minY = math.min(minY, o.dy);
      maxY = math.max(maxY, o.dy);
    }
    final lat0 = ref?.lat.firstWhere((x) => x != null, orElse: () => null);
    final minSpan = 200 / mercMeters(lat0 ?? 0);
    final w = math.max(maxX - minX, minSpan), h = math.max(maxY - minY, minSpan);
    var sc = math.min((sz.width - 40) / w, (sz.height - 60) / h);
    var cen = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    final r = ref;
    final rp = r == null ? null : pos(r);
    if (follow && rp != null) {
      cen = merc(rp.$1, rp.$2);
      sc *= 4;
    }
    Offset m(Offset o) => Offset(sz.width / 2 + (o.dx - cen.dx) * sc, sz.height / 2 + (o.dy - cen.dy) * sc);
    paintTiles(c, sz, style, cen, sc);
    if (!style.isNone) c.drawRect(Offset.zero & sz, Paint()..color = const Color(0x55000000));
    // เส้นทางแต่ละรอบ (อ้างอิงวาดทีหลัง)
    for (final l in [...laps.where((x) => x != r), if (r != null && laps.contains(r)) r]) {
      final p = Path();
      var pen = false;
      for (var i = 0; i < l.lat.length; i++) {
        final a = l.lat[i], o = l.lon[i];
        if (a == null || o == null) continue;
        final q = m(merc(a, o));
        if (pen) {
          p.lineTo(q.dx, q.dy);
        } else {
          p.moveTo(q.dx, q.dy);
          pen = true;
        }
      }
      final isRef = l == r;
      if (isRef) {
        c.drawPath(p, Paint()
          ..color = Colors.black54
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5);
      }
      c.drawPath(p, Paint()
        ..color = (cols[l] ?? Colors.white).withValues(alpha: isRef ? 1 : 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isRef ? 2.6 : 1.6);
    }
    // เส้นสตาร์ต + จุดแบ่งช่วงของรอบอ้างอิง
    if (r != null) {
      final ln = r.file.line;
      if (ln != null) {
        final q = m(merc(ln.$1, ln.$2));
        c.drawCircle(q, 7, Paint()..color = Colors.black);
        c.drawCircle(q, 5, Paint()..color = Colors.white);
        _lab(c, 'S/F', q + const Offset(9, -7));
      }
      final sd = r.sectorD;
      for (var i = 0; i < sd.length; i++) {
        final ll = r.latLon(sd[i], true);
        if (ll == null) continue;
        final q = m(merc(ll.$1, ll.$2));
        c.drawCircle(q, 5, Paint()..color = const Color(0xFFB0B6BE));
        _lab(c, 'S${i + 1}|S${i + 2}', q + const Offset(8, -7));
      }
    }
    // จุดรถตามเคอร์เซอร์
    for (final l in laps.reversed) {
      final ll = pos(l);
      if (ll == null) continue;
      final q = m(merc(ll.$1, ll.$2));
      c.drawCircle(q, 7.5, Paint()..color = Colors.black);
      c.drawCircle(q, 6, Paint()..color = cols[l] ?? Colors.white);
    }
    if (!style.isNone) {
      final tp = TextPainter(text: TextSpan(text: style.attr, style: const TextStyle(fontSize: 10, color: Colors.white70)), textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(c, Offset(sz.width - tp.width - 6, sz.height - tp.height - 4));
    }
  }

  void _lab(Canvas c, String s, Offset o) {
    final tp = TextPainter(
        text: TextSpan(text: s, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w700, shadows: [Shadow(blurRadius: 3)])),
        textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(c, o);
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => true;
}
