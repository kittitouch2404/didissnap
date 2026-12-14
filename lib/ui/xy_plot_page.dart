// XY Scatter Plot (Windows)
import '../platform_info.dart' show kToyota;
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/hub.dart';
import '../data/log_run.dart';
import 'log_groups.dart';
import '../data/services.dart';
import 'fold_side.dart';
import 'ui_theme.dart';

/// XY Scatter Plot (แบบจุด): แต่ละแถวใน log = 1 จุด · เลือกแกน X / แกน Y / สีจุด เอง
///  หลายไฟล์ = รูปทรงจุดต่างกัน · ลากกรอบ = ซูม · ดับเบิลคลิก = กลับ · ชี้จุด = ดูค่าทั้งแถว
class XyPlotPage extends StatefulWidget {
  const XyPlotPage({super.key, required this.hub, this.runs});
  final DataHub hub;
  /// ใส่มา = ฝังในหน้าอื่น (รอบจาก Lap compose): ไม่มีรายการไฟล์ ไม่มีแถบหัว
  final List<LogRun>? runs;

  @override
  State<XyPlotPage> createState() => _XyPlotPageState();
}

class _Pt {
  const _Pt(this.x, this.y, this.c, this.run, this.row);
  final double x, y, c;
  final int run, row;
}

const _fileColors = [
  Color(0xFFFF7A00), Color(0xFF20D4FF), Color(0xFF3DFF6E),
  Color(0xFFFF3D8B), Color(0xFFFFD200), Color(0xFFB05CFF),
];
const _shapes = ['●', '■', '▲', '◆', '✚', '✖'];

Color heat(double t) {
  t = t.clamp(0.0, 1.0);
  return Ui.heat(t, const [Color(0xFF2F7DE1), Color(0xFF2EC4B6), Color(0xFF8BD346), Color(0xFFF4D03F), Color(0xFFF08A24), Color(0xFFE5383B)]);
}

class _XyPlotPageState extends State<XyPlotPage> {
  List<File> _files = const [];
  final List<LogRun> _runs = [];
  int _x = metricIx('RPM'), _y = metricIx('AFR');
  int? _c = extraIx('MAP'); // null = สีตามไฟล์
  int _tpsMin = 0, _rpmMin = 0;
  String _st = '';
  Rect? _zoom; // ช่วงที่ซูม (หน่วยข้อมูล)
  Offset? _dragA, _dragB, _hover;
  int _ver = 0; // เปลี่ยนเมื่อข้อมูล/ซูมเปลี่ยน → วาดจุดใหม่
  List<_Pt> _cache = const [];
  int _cacheVer = -1;

  @override
  void initState() {
    super.initState();
    final rs = widget.runs;
    if (rs != null) {
      _runs.addAll(rs.take(_maxRuns));
      _afterPreset();
      return;
    }
    _scan();
  }

  int get _maxRuns => _fileColors.length;
  void _afterPreset() {
    for (final r in _runs) {
      r.applyUnits();
    }
    if (_c != null && !_runs.any((x) => x.cols.containsKey(_c))) _c = null;
    _ver++;
  }

  /// คลิกขวาเปลี่ยนชื่อ/ย้ายไฟล์แล้ว: ไฟล์ที่เลือกอยู่ โหลดใหม่จากที่ใหม่
  Future<void> _fileMoved(File o, File n) async {
    final i = _runs.indexWhere((r) => r.file.path == o.path);
    if (i >= 0) {
      final r = await LogRun.load(n);
      r?.applyUnits();
      if (!mounted) return;
      setState(() {
        if (r == null) {
          _runs.removeAt(i);
        } else {
          _runs[i] = r;
        }
        _ver++;
      });
    }
    await _scan();
  }

  Future<void> _scan() async {
    final f = await DataLogger.logs();
    if (mounted) setState(() => _files = [...LogRun.extraFiles, ...f]);
  }

  Future<void> _more() async {
    if (await LogRun.pickMore() > 0) await _scan();
  }

  Future<void> _toggle(File f) async {
    final i = _runs.indexWhere((r) => r.file.path == f.path);
    if (i >= 0) {
      setState(() {
        _runs.removeAt(i);
        _ver++;
      });
      return;
    }
    if (_runs.length >= _fileColors.length) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('เลือกได้สูงสุด ${_fileColors.length} ไฟล์')));
      return;
    }
    final r = await LogRun.load(f);
    r?.applyUnits(); // แสดงตามหน่วยที่ตั้ง
    if (r == null || !mounted) return;
    setState(() {
      _runs.add(r);
      // ไฟล์ Hondata ไม่มี MAP แบบเรา → เลือกสีให้ตรงกับที่มี
      if (_c != null && !_runs.any((x) => x.cols.containsKey(_c))) _c = r.cols.containsKey(extraIx('MAP')) ? extraIx('MAP') : null;
      _ver++;
    });
  }

  void _preset(String x, String y, String? c) => setState(() {
        _x = metricIx(x);
        _y = metricIx(y);
        _c = c == null ? null : metricIx(c);
        _zoom = null;
        _ver++;
      });

  List<int> _avail() {
    final s = <int>{};
    for (final r in _runs) {
      s.addAll(r.cols.keys);
    }
    final l = s.toList()..sort((a, b) => (a < 0 ? 1000 - a : a).compareTo(b < 0 ? 1000 - b : b));
    return l;
  }

  List<String> _statuses() {
    final o = <String>{};
    for (final r in _runs) {
      o.addAll(r.status.where((x) => x.isNotEmpty));
    }
    return o.toList()..sort();
  }

  List<_Pt> _points() {
    final out = <_Pt>[];
    for (var ri = 0; ri < _runs.length; ri++) {
      final r = _runs[ri];
      final xs = r.cols[_x], ys = r.cols[_y];
      if (xs == null || ys == null) continue;
      final cs = _c == null ? null : r.cols[_c];
      final tps = r.col('TPS'), rpm = r.col('RPM'), st = r.status;
      final afrY = _y == metricIx('AFR'), afrX = _x == metricIx('AFR');
      for (var k = 0; k < xs.length && k < ys.length; k++) {
        final x = xs[k], y = ys[k];
        if (x.isNaN || y.isNaN) continue;
        if ((afrY && y > 22) || (afrX && x > 22)) continue; // ตัดน้ำมัน (AFR 29.4)
        if (_tpsMin > 0 && (k >= tps.length || tps[k].isNaN || tps[k] < _tpsMin)) continue;
        if (_rpmMin > 0 && (k >= rpm.length || rpm[k].isNaN || rpm[k] < _rpmMin)) continue;
        if (_st.isNotEmpty && st.length > k && st[k] != _st) continue;
        final c = cs == null || k >= cs.length ? double.nan : cs[k];
        out.add(_Pt(x, y, c, ri, k));
      }
    }
    return out;
  }

  static double _nice(double range) {
    if (range <= 0) return 1;
    final e = math.pow(10, (math.log(range / 8) / math.ln10).floor()).toDouble();
    final f = range / 8 / e;
    return (f < 1.5 ? 1 : f < 3 ? 2 : f < 7 ? 5 : 10) * e;
  }

  Future<void> _props(Rect view) async {
    final c = [
      for (final v in [view.left, view.right, view.top, view.bottom]) TextEditingController(text: v.toStringAsFixed(v.abs() < 10 ? 2 : 0)),
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Graph Properties'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (k, lab) in const [(0, 'X Min'), (1, 'X Max'), (2, 'Y Min'), (3, 'Y Max')])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: TextField(
                  controller: c[k],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: InputDecoration(isDense: true, labelText: lab, border: const OutlineInputBorder()),
                ),
              ),
            Text(tr('ช่วงแกนที่โชว์ · ดับเบิลคลิกที่กราฟ = กลับเป็นอัตโนมัติ'), style: TextStyle(fontSize: 11.5, color: Ui.text3)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          TextButton(
              onPressed: () {
                setState(() {
                  _zoom = null;
                  _ver++;
                });
                Navigator.pop(ctx, false);
              },
              child: const Text('อัตโนมัติ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ตกลง')),
        ],
      ),
    );
    final v = [for (final x in c) double.tryParse(x.text)];
    for (final x in c) {
      x.dispose();
    }
    if (ok != true || !mounted || v.any((x) => x == null) || v[1]! <= v[0]! || v[3]! <= v[2]!) return;
    setState(() {
      _zoom = Rect.fromLTRB(v[0]!, v[2]!, v[1]!, v[3]!);
      _ver++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.hub.settings;
    final avail = _avail();
    if (_cacheVer != _ver) {   // ชี้เมาส์ไม่ต้องคำนวณจุดใหม่
      _cache = _points();
      _cacheVer = _ver;
    }
    final pts = _cache;
    var x0 = double.infinity, x1 = -double.infinity, y0 = double.infinity, y1 = -double.infinity;
    var c0 = double.infinity, c1 = -double.infinity;
    for (final p in pts) {
      x0 = math.min(x0, p.x);
      x1 = math.max(x1, p.x);
      y0 = math.min(y0, p.y);
      y1 = math.max(y1, p.y);
      if (!p.c.isNaN) {
        c0 = math.min(c0, p.c);
        c1 = math.max(c1, p.c);
      }
    }
    if (!x0.isFinite) {
      x0 = 0;
      x1 = 1;
      y0 = 0;
      y1 = 1;
    }
    final px = (x1 - x0) * 0.03 + 1e-6, py = (y1 - y0) * 0.05 + 1e-6;
    var view = Rect.fromLTRB(x0 - px, y0 - py, x1 + px, y1 + py);
    if (_zoom != null) view = _zoom!;
    if (!c0.isFinite) {
      c0 = 0;
      c1 = 1;
    }
    String lab(int m) => '${mLabel(m, s)}${mUnit(m, s).isEmpty ? '' : ' (${mUnit(m, s)})'}';
    DropdownButton<int?> dd(int? v, ValueChanged<int?> on, {bool none = false}) => DropdownButton<int?>(
          value: avail.contains(v) || (none && v == null) ? v : null,
          hint: const Text('—'),
          items: [
            if (none) const DropdownMenuItem<int?>(value: null, child: Text('สีตามไฟล์')),
            for (final m in avail) DropdownMenuItem<int?>(value: m, child: Text(lab(m))),
          ],
          onChanged: (x) => setState(() {
            on(x);
            _zoom = null;
            _ver++;
          }),
        );

    return Scaffold(
      appBar: widget.runs != null ? null : AppBar(
        title: const Text('XY Scatter Plot'),
        actions: [IconButton(tooltip: tr('รีเฟรชรายการ'), icon: const Icon(Icons.refresh), onPressed: _scan)],
      ),
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ---- ไฟล์ (พับได้)
        if (widget.runs == null) FoldSide(
          s: widget.hub.settings,
          id: 'xy',
          label: 'ไฟล์',
          width: 280,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Text('เลือกไฟล์ (สูงสุด ${_fileColors.length} · รูปจุดต่างกัน)', style: TextStyle(color: Ui.text2)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.folder_open, size: 18),
                label: Text(kToyota ? 'เปิดไฟล์อื่น (CSV)' : 'เปิดไฟล์อื่น (Hondata ฯลฯ)'),
                onPressed: _more,
              ),
            ),
            Expanded(
              child: LogGroups(
                onFileChanged: _fileMoved,
                files: _files,
                selected: (f) => _runs.any((r) => r.file.path == f.path),
                item: (f, short) {
                  final k = _runs.indexWhere((r) => r.file.path == f.path);
                  return logTreeRow(
                    checked: k >= 0,
                    color: k >= 0 ? _fileColors[k] : null,
                    onTap: () => _toggle(f),
                    title: '${k >= 0 ? '${_shapes[k]}  ' : ''}$short',
                    sub: k >= 0 ? '${_runs[k].t.length} แถว' : '${(f.lengthSync() / 1024).toStringAsFixed(0)}K',
                  );
                },
              ),
            ),
          ]),
        ),
        if (widget.runs == null) const VerticalDivider(width: 1),
        // ---- กราฟ
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('ชุดสำเร็จ:', style: TextStyle(color: Ui.text3)),
                ActionChip(label: const Text('RPM × AFR · สี MAP'), onPressed: () => _preset('RPM', 'AFR', 'MAP')),
                ActionChip(label: const Text('MAP × ไฟ · สี knock'), onPressed: () => _preset('MAP', 'TIMING', 'KNOCK')),
                ActionChip(label: const Text('RPM × หัวฉีด% · สี MAP'), onPressed: () => _preset('RPM', 'DUTY', 'MAP')),
                ActionChip(label: const Text('RPM × ไฟ · สี knock'), onPressed: () => _preset('RPM', 'TIMING', 'KNOCK')),
              ]),
              Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                const Text('X', style: TextStyle(fontWeight: FontWeight.w900)),
                dd(_x, (v) => _x = v ?? _x),
                const Text('Y', style: TextStyle(fontWeight: FontWeight.w900)),
                dd(_y, (v) => _y = v ?? _y),
                const Text('สี', style: TextStyle(fontWeight: FontWeight.w900)),
                dd(_c, (v) => _c = v, none: true),
                const SizedBox(width: 8),
                Text('คันเร่ง ≥', style: TextStyle(color: Ui.text3)),
                DropdownButton<int>(
                  value: _tpsMin,
                  items: [for (final v in const [0, 30, 50, 70, 80, 90]) DropdownMenuItem(value: v, child: Text(v == 0 ? 'ทั้งหมด' : '$v%'))],
                  onChanged: (v) => setState(() {
                    _tpsMin = v ?? 0;
                    _ver++;
                  }),
                ),
                Text('รอบ ≥', style: TextStyle(color: Ui.text3)),
                DropdownButton<int>(
                  value: _rpmMin,
                  items: [for (final v in const [0, 1000, 2000, 3000, 4000, 5000]) DropdownMenuItem(value: v, child: Text(v == 0 ? 'ทั้งหมด' : '$v'))],
                  onChanged: (v) => setState(() {
                    _rpmMin = v ?? 0;
                    _ver++;
                  }),
                ),
                if (_statuses().isNotEmpty) ...[
                  Text('Fuel Status', style: TextStyle(color: Ui.text3)),
                  DropdownButton<String>(
                    value: _statuses().contains(_st) ? _st : '',
                    items: [
                      const DropdownMenuItem(value: '', child: Text('ทั้งหมด')),
                      for (final x in _statuses()) DropdownMenuItem(value: x, child: Text(x)),
                    ],
                    onChanged: (v) => setState(() {
                      _st = v ?? '';
                      _ver++;
                    }),
                  ),
                ],
                if (_zoom != null)
                  TextButton.icon(
                    icon: const Icon(Icons.zoom_out_map, size: 18),
                    label: const Text('ยกเลิกซูม'),
                    onPressed: () => setState(() {
                      _zoom = null;
                      _ver++;
                    }),
                  ),
              ]),
              const SizedBox(height: 6),
              Expanded(
                child: _runs.isEmpty
                    ? Center(child: Text('เลือกไฟล์ทางซ้าย', style: TextStyle(color: Ui.text3)))
                    : pts.isEmpty
                        ? Center(child: Text('ไม่มีจุดที่ตรงเงื่อนไข — ลองเปลี่ยนค่า / ตัวกรอง', style: TextStyle(color: Ui.text3)))
                        : LayoutBuilder(builder: (context, box) {
                            final sz = Size(box.maxWidth, box.maxHeight);
                            final geo = _Geo(sz, view);
                            final hit = _hover == null ? null : _nearest(pts, geo, _hover!);
                            return GestureDetector(
                              // คลิกขวา = Graph Properties (กำหนดช่วงแกน X / Y เอง)
                              onSecondaryTapUp: (_) => _props(view),
                              onDoubleTap: () => setState(() {
                                _zoom = null;
                                _ver++;
                              }),
                              onPanStart: (d) => setState(() {
                                _dragA = d.localPosition;
                                _dragB = d.localPosition;
                              }),
                              onPanUpdate: (d) => setState(() => _dragB = d.localPosition),
                              onPanEnd: (_) => setState(() {
                                final a = _dragA, b = _dragB;
                                _dragA = _dragB = null;
                                if (a == null || b == null || (a - b).distance < 12) return;
                                final p = geo.toData(a), q = geo.toData(b);
                                _zoom = Rect.fromLTRB(math.min(p.dx, q.dx), math.min(p.dy, q.dy), math.max(p.dx, q.dx), math.max(p.dy, q.dy));
                                _ver++;
                              }),
                              child: MouseRegion(
                                onHover: (e) => setState(() => _hover = e.localPosition),
                                onExit: (_) => setState(() => _hover = null),
                                child: Stack(children: [
                                  RepaintBoundary(
                                    child: CustomPaint(
                                      size: sz,
                                      painter: _DotsPainter(
                                        pts: pts,
                                        geo: geo,
                                        c0: c0,
                                        c1: c1,
                                        byFile: _c == null,
                                        xLab: lab(_x),
                                        yLab: lab(_y),
                                        cLab: _c == null ? '' : lab(_c!),
                                        xDec: mDec(_x),
                                        yDec: mDec(_y),
                                        cDec: _c == null ? 0 : mDec(_c!),
                                        ver: _ver,
                                        nice: _nice,
                                      ),
                                    ),
                                  ),
                                  CustomPaint(size: sz, painter: _OverlayPainter(geo: geo, hit: hit, dragA: _dragA, dragB: _dragB)),
                                  if (hit != null) _tip(hit, geo, sz, s),
                                ]),
                              ),
                            );
                          }),
              ),
              const SizedBox(height: 4),
              Text('${pts.length} จุด · ลากกรอบ = ซูม · ดับเบิลคลิก = กลับ · ชี้จุด = ดูค่าทั้งแถว',
                  style: TextStyle(fontSize: 12, color: Ui.text3)),
            ]),
          ),
        ),
      ]),
    );
  }

  _Pt? _nearest(List<_Pt> pts, _Geo g, Offset at) {
    _Pt? best;
    var bd = 100.0; // ระยะ² (10 px)
    for (final p in pts) {
      final o = g.toPx(p.x, p.y);
      final d = (o - at).distanceSquared;
      if (d < bd) {
        bd = d;
        best = p;
      }
    }
    return best;
  }

  Widget _tip(_Pt p, _Geo g, Size sz, dynamic s) {
    final r = _runs[p.run];
    final lines = <String>[
      '${_shapes[p.run]} ${r.name} · ${r.t.length > p.row ? r.t[p.row].toStringAsFixed(2) : '?'} s',
      for (final m in [_x, _y, if (_c != null) _c!, metricIx('RPM'), extraIx('MAP'), metricIx('TPS'), metricIx('AFR'), metricIx('TIMING'), extraIx('KNOCK'), extraIx('DUTY')].toSet())
        if (r.cols[m] != null && r.cols[m]!.length > p.row && !r.cols[m]![p.row].isNaN)
          '${mLabel(m, widget.hub.settings)}: ${r.cols[m]![p.row].toStringAsFixed(mDec(m))} ${mUnit(m, widget.hub.settings)}',
      if (r.status.length > p.row && r.status[p.row].isNotEmpty) r.status[p.row],
    ];
    final o = g.toPx(p.x, p.y);
    const w = 250.0;
    final left = o.dx + 14 + w > sz.width ? o.dx - 14 - w : o.dx + 14;
    final top = math.min(o.dy + 10, sz.height - 20.0 * lines.length - 16);
    return Positioned(
      left: left,
      top: math.max(0, top),
      child: IgnorePointer(
        child: Container(
          width: w,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xF0151515),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _fileColors[p.run]),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            for (final l in lines) Text(l, style: const TextStyle(fontSize: 12.5, height: 1.35)),
          ]),
        ),
      ),
    );
  }
}

/// แปลงหน่วยข้อมูล ↔ พิกเซล
class _Geo {
  _Geo(this.size, this.view);
  final Size size;
  final Rect view; // left=x0 top=y0 right=x1 bottom=y1 (หน่วยข้อมูล)
  static const l = 64.0, r = 86.0, t = 8.0, b = 40.0;
  double get w => size.width - l - r;
  double get h => size.height - t - b;
  Offset toPx(double x, double y) =>
      Offset(l + w * (x - view.left) / (view.right - view.left), t + h * (1 - (y - view.top) / (view.bottom - view.top)));
  Offset toData(Offset p) => Offset(
        view.left + (p.dx - l) / w * (view.right - view.left),
        view.top + (1 - (p.dy - t) / h) * (view.bottom - view.top),
      );
}

class _DotsPainter extends CustomPainter {
  _DotsPainter({
    required this.pts,
    required this.geo,
    required this.c0,
    required this.c1,
    required this.byFile,
    required this.xLab,
    required this.yLab,
    required this.cLab,
    required this.xDec,
    required this.yDec,
    required this.cDec,
    required this.ver,
    required this.nice,
  });
  final List<_Pt> pts;
  final _Geo geo;
  final double c0, c1;
  final bool byFile;
  final String xLab, yLab, cLab;
  final int xDec, yDec, cDec, ver;
  final double Function(double) nice;

  void _txt(Canvas c, String s, Offset at, {Color? col, double size = 11, TextAlign al = TextAlign.left}) {
    col ??= Ui.text3;
    final tp = TextPainter(text: TextSpan(text: tr(s), style: TextStyle(color: col, fontSize: size)), textDirection: TextDirection.ltr)
      ..layout();
    final dx = al == TextAlign.right ? -tp.width : (al == TextAlign.center ? -tp.width / 2 : 0.0);
    tp.paint(c, at + Offset(dx, 0));
  }

  @override
  void paint(Canvas c, Size size) {
    final g = geo, v = g.view;
    c.drawRect(Rect.fromLTWH(_Geo.l, _Geo.t, g.w, g.h), Paint()..color = const Color(0xFF0B0B0B));
    final grid = Paint()
      ..color = Ui.grid
      ..strokeWidth = 1;
    final sx = nice(v.right - v.left), sy = nice(v.bottom - v.top);
    for (var x = (v.left / sx).ceil() * sx; x <= v.right; x += sx) {
      final p = g.toPx(x, v.top);
      c.drawLine(Offset(p.dx, _Geo.t), Offset(p.dx, _Geo.t + g.h), grid);
      _txt(c, x.toStringAsFixed(sx < 1 ? (sx < 0.1 ? 2 : 1) : 0), Offset(p.dx, _Geo.t + g.h + 4), al: TextAlign.center);
    }
    for (var y = (v.top / sy).ceil() * sy; y <= v.bottom; y += sy) {
      final p = g.toPx(v.left, y);
      c.drawLine(Offset(_Geo.l, p.dy), Offset(_Geo.l + g.w, p.dy), grid);
      _txt(c, y.toStringAsFixed(sy < 1 ? (sy < 0.1 ? 2 : 1) : 0), Offset(_Geo.l - 6, p.dy - 7), al: TextAlign.right);
    }
    _txt(c, xLab, Offset(_Geo.l + g.w / 2, size.height - 16), col: Ui.text, size: 13, al: TextAlign.center);
    _txt(c, yLab, const Offset(_Geo.l + 6, _Geo.t + 4), col: Ui.text, size: 13);

    c.save();
    c.clipRect(Rect.fromLTWH(_Geo.l, _Geo.t, g.w, g.h));
    // จัดกลุ่มตาม (ไฟล์, สี 24 ระดับ) แล้ววาดทีเดียว (เร็วพอสำหรับหลายหมื่นจุด)
    final groups = <int, List<Offset>>{};
    for (final p in pts) {
      final o = g.toPx(p.x, p.y);
      final ci = byFile || p.c.isNaN ? 0 : (((p.c - c0) / (c1 - c0 + 1e-9)) * 23).round().clamp(0, 23);
      (groups[p.run * 100 + ci] ??= <Offset>[]).add(o);
    }
    groups.forEach((k, list) {
      final run = k ~/ 100, ci = k % 100;
      final col = byFile ? _fileColors[run] : heat(ci / 23);
      final paint = Paint()
        ..color = col.withValues(alpha: 0.85)
        ..strokeWidth = 5
        ..style = PaintingStyle.fill;
      switch (run % 6) {
        case 0:
          paint.strokeCap = StrokeCap.round;
          c.drawPoints(ui.PointMode.points, list, paint);
        case 1:
          paint.strokeCap = StrokeCap.square;
          paint.strokeWidth = 4.5;
          c.drawPoints(ui.PointMode.points, list, paint);
        default:
          final path = Path();
          for (final o in list) {
            switch (run % 6) {
              case 2: // ▲
                path.addPolygon([o + const Offset(0, -3.5), o + const Offset(3.2, 2.5), o + const Offset(-3.2, 2.5)], true);
              case 3: // ◆
                path.addPolygon([o + const Offset(0, -3.6), o + const Offset(3.6, 0), o + const Offset(0, 3.6), o + const Offset(-3.6, 0)], true);
              default: // ✚ / ✖
                final d = run % 6 == 4 ? const [Offset(-3.5, 0), Offset(3.5, 0), Offset(0, -3.5), Offset(0, 3.5)] : const [Offset(-3, -3), Offset(3, 3), Offset(-3, 3), Offset(3, -3)];
                path
                  ..moveTo(o.dx + d[0].dx, o.dy + d[0].dy)
                  ..lineTo(o.dx + d[1].dx, o.dy + d[1].dy)
                  ..moveTo(o.dx + d[2].dx, o.dy + d[2].dy)
                  ..lineTo(o.dx + d[3].dx, o.dy + d[3].dy);
            }
          }
          if (run % 6 >= 4) {
            paint
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6;
          }
          c.drawPath(path, paint);
      }
    });
    c.restore();

    // แถบสี
    if (!byFile) {
      final r = Rect.fromLTWH(size.width - _Geo.r + 20, _Geo.t + 18, 16, g.h - 30);
      final shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [Color(0xFF2F7DE1), Color(0xFF2EC4B6), Color(0xFF8BD346), Color(0xFFF4D03F), Color(0xFFF08A24), Color(0xFFE5383B)],
      ).createShader(r);
      c.drawRect(r, Paint()..shader = shader);
      _txt(c, c1.toStringAsFixed(cDec), Offset(r.right + 4, r.top - 6));
      _txt(c, c0.toStringAsFixed(cDec), Offset(r.right + 4, r.bottom - 6));
      _txt(c, cLab, Offset(size.width - _Geo.r + 4, _Geo.t), col: Ui.text2, size: 11);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter o) => o.ver != ver || o.geo.size != geo.size || o.geo.view != geo.view;
}

class _OverlayPainter extends CustomPainter {
  _OverlayPainter({required this.geo, required this.hit, required this.dragA, required this.dragB});
  final _Geo geo;
  final _Pt? hit;
  final Offset? dragA, dragB;

  @override
  void paint(Canvas c, Size size) {
    final h = hit;
    if (h != null) {
      final o = geo.toPx(h.x, h.y);
      final p = Paint()
        ..color = Ui.text
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      c.drawCircle(o, 7, p);
      final cross = Paint()..color = Ui.border;
      c.drawLine(Offset(o.dx, _Geo.t), Offset(o.dx, _Geo.t + geo.h), cross);
      c.drawLine(Offset(_Geo.l, o.dy), Offset(_Geo.l + geo.w, o.dy), cross);
    }
    final a = dragA, b = dragB;
    if (a != null && b != null) {
      final r = Rect.fromPoints(a, b);
      c.drawRect(r, Paint()..color = const Color(0x3320D4FF));
      c.drawRect(
          r,
          Paint()
            ..color = const Color(0xFF20D4FF)
            ..style = PaintingStyle.stroke);
    }
  }

  @override
  bool shouldRepaint(_OverlayPainter o) => true;
}
