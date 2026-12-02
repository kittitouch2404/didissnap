import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/hub.dart';
import '../data/services.dart';
import '../settings.dart';

/// เทียบรอบวิ่ง: เลือกไฟล์ CSV หลายรอบ ซ้อนกราฟกัน (แกน X = รอบเครื่อง หรือ เวลา)
///  แกนรอบ: เฉลี่ยค่าเป็นช่วงละ 100 rpm (เส้นเรียบ ใช้เทียบ AFR / องศาไฟ / แรงม้า ก่อน-หลังจูน)
///  เลือก "เฉพาะคันเร่งสุด" = ใช้เฉพาะจุดที่ TPS ≥ ค่าที่ตั้ง (ช่วงลากรอบบนไดโน่)
class RunComparePage extends StatefulWidget {
  const RunComparePage({super.key, required this.hub});
  final DataHub hub;

  @override
  State<RunComparePage> createState() => _RunComparePageState();
}

class LogRun {
  LogRun(this.file, this.name, this.t, this.cols);
  final File file;
  final String name;
  final List<double> t;
  final Map<int, List<double>> cols; // index ใน kGMetrics -> ค่า

  static String base(String p) => p.split(RegExp(r'[\\/]')).last;

  static Future<LogRun?> load(File f) async {
    try {
      final lines = await f.readAsLines();
      if (lines.length < 3) return null;
      final head = lines.first.split(',');
      final map = <int, int>{};
      for (var c = 0; c < head.length; c++) {
        final h = head[c].split(' (').first.trim().toUpperCase();
        for (var i = 0; i < kGMetrics.length; i++) {
          if (kGMetrics[i].name.toUpperCase() == h) map[c] = i;
        }
      }
      final cols = <int, List<double>>{for (final i in map.values) i: <double>[]};
      final t = <double>[];
      for (final l in lines.skip(1)) {
        final p = l.split(',');
        if (p.length < 2) continue;
        t.add(double.tryParse(p[0]) ?? double.nan);
        map.forEach((c, i) => cols[i]!.add(c < p.length ? (double.tryParse(p[c]) ?? double.nan) : double.nan));
      }
      var n = base(f.path).replaceFirst(RegExp(r'\.csv$'), '');
      n = n.replaceFirst(RegExp(r'^log_'), '');
      return LogRun(f, n, t, cols);
    } catch (_) {
      return null;
    }
  }

  List<double> col(String name) {
    final i = kGMetrics.indexWhere((m) => m.name == name);
    return i < 0 ? const [] : (cols[i] ?? const []);
  }
}

class _RunComparePageState extends State<RunComparePage> {
  static const colors = [
    Color(0xFFFF7A00), Color(0xFF20D4FF), Color(0xFF3DFF6E),
    Color(0xFFFF3D8B), Color(0xFFFFD200), Color(0xFFB05CFF),
  ];
  List<File> _files = const [];
  final List<LogRun> _runs = [];
  bool _rpmX = true, _wot = true;
  int _wotTps = 80;
  List<int> _metrics = [];
  double? _hoverX; // 0..1 ของความกว้างกราฟ

  @override
  void initState() {
    super.initState();
    int ix(String n) => kGMetrics.indexWhere((m) => m.name == n);
    _metrics = [ix('AFR'), ix('TIMING'), ix('HP (ประมาณ)')].where((i) => i >= 0).toList();
    _scan();
  }

  Future<void> _scan() async {
    final d = await DataLogger.dir();
    final f = d.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.csv')).toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    if (mounted) setState(() => _files = f);
  }

  Future<void> _toggle(File f) async {
    final i = _runs.indexWhere((r) => r.file.path == f.path);
    if (i >= 0) {
      setState(() => _runs.removeAt(i));
      return;
    }
    if (_runs.length >= colors.length) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('เทียบได้สูงสุด ${colors.length} รอบ')));
      return;
    }
    final r = await LogRun.load(f);
    if (r == null || !mounted) return;
    setState(() => _runs.add(r));
  }

  /// จุด (x, y) ของรอบ r สำหรับค่า m
  List<Offset> _series(LogRun r, int m) {
    final v = r.cols[m];
    if (v == null) return const [];
    final rpm = r.col('RPM'), tps = r.col('TPS');
    bool ok(int k) => !_wot || tps.isEmpty || (k < tps.length && !tps[k].isNaN && tps[k] >= _wotTps);
    if (_rpmX) {
      // เฉลี่ยเป็นช่วงละ 100 rpm
      final sum = <int, double>{}, cnt = <int, int>{};
      for (var k = 0; k < v.length && k < rpm.length; k++) {
        if (v[k].isNaN || rpm[k].isNaN || rpm[k] < 800 || !ok(k)) continue;
        final b = (rpm[k] / 100).round();
        sum[b] = (sum[b] ?? 0) + v[k];
        cnt[b] = (cnt[b] ?? 0) + 1;
      }
      final keys = sum.keys.toList()..sort();
      return [for (final b in keys) Offset(b * 100.0, sum[b]! / cnt[b]!)];
    }
    // แกนเวลา: เริ่มนับจากจุดเหยียบสุดครั้งแรก (ถ้าเลือก) ไม่งั้นจากต้นไฟล์
    var t0 = 0.0;
    if (_wot && tps.isNotEmpty) {
      final k = tps.indexWhere((x) => !x.isNaN && x >= _wotTps);
      if (k >= 0 && k < r.t.length) t0 = r.t[k];
    }
    return [
      for (var k = 0; k < v.length && k < r.t.length; k++)
        if (!v[k].isNaN && !r.t[k].isNaN && r.t[k] >= t0) Offset(r.t[k] - t0, v[k]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.hub.settings;
    final pickable = [
      for (var i = 0; i < kGMetrics.length; i++)
        if (kGMetrics[i].custom == null || s.customPid(kGMetrics[i].custom!).valid) i,
    ];
    // ช่วงแกน X รวมทุกรอบ
    var x0 = double.infinity, x1 = -double.infinity;
    final data = <int, List<List<Offset>>>{};
    for (final m in _metrics) {
      data[m] = [for (final r in _runs) _series(r, m)];
      for (final l in data[m]!) {
        for (final p in l) {
          x0 = math.min(x0, p.dx);
          x1 = math.max(x1, p.dx);
        }
      }
    }
    if (!x0.isFinite) {
      x0 = 0;
      x1 = _rpmX ? 8000 : 30;
    }
    if (x1 <= x0) x1 = x0 + 1;
    final hx = _hoverX == null ? null : x0 + (x1 - x0) * _hoverX!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('เทียบรอบวิ่ง'),
        actions: [
          if (Platform.isWindows)
            TextButton.icon(
              icon: const Icon(Icons.folder_open),
              label: const Text('เปิดโฟลเดอร์ log'),
              onPressed: () async => Process.run('explorer', [(await DataLogger.dir()).path.replaceAll('/', '\\')]),
            ),
          IconButton(tooltip: tr('รีเฟรชรายการ'), icon: const Icon(Icons.refresh), onPressed: _scan),
        ],
      ),
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ---- รายการไฟล์
        SizedBox(
          width: 300,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Text('เลือกรอบที่จะเทียบ (สูงสุด ${colors.length})', style: const TextStyle(color: Colors.white70)),
            ),
            Expanded(
              child: _files.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('ยังไม่มีไฟล์ — กด REC ที่หน้าปัดตอนวิ่ง แล้วกดอีกครั้งเพื่อหยุดและตั้งชื่อรอบ',
                          style: TextStyle(color: Colors.white54)),
                    )
                  : ListView(children: [
                      for (final f in _files)
                        Builder(builder: (context) {
                          final k = _runs.indexWhere((r) => r.file.path == f.path);
                          final kb = (f.lengthSync() / 1024).toStringAsFixed(0);
                          return CheckboxListTile(
                            dense: true,
                            value: k >= 0,
                            activeColor: k >= 0 ? colors[k] : null,
                            onChanged: (_) => _toggle(f),
                            title: Text(LogRun.base(f.path).replaceFirst(RegExp(r'^log_'), ''),
                                style: TextStyle(color: k >= 0 ? colors[k] : null, fontWeight: k >= 0 ? FontWeight.w800 : null)),
                            subtitle: Text('$kb KB'),
                          );
                        }),
                    ]),
            ),
          ]),
        ),
        const VerticalDivider(width: 1),
        // ---- กราฟ
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('แกน X = รอบ')),
                    ButtonSegment(value: false, label: Text('แกน X = เวลา')),
                  ],
                  selected: {_rpmX},
                  onSelectionChanged: (v) => setState(() => _rpmX = v.first),
                ),
                FilterChip(
                  label: Text('เฉพาะคันเร่ง ≥ $_wotTps%'),
                  selected: _wot,
                  onSelected: (v) => setState(() => _wot = v),
                ),
                if (_wot)
                  DropdownButton<int>(
                    value: _wotTps,
                    items: [for (final v in const [50, 70, 80, 90, 95]) DropdownMenuItem(value: v, child: Text('TPS $v%'))],
                    onChanged: (v) => setState(() => _wotTps = v ?? 80),
                  ),
                const Text('ค่า:', style: TextStyle(color: Colors.white60)),
                for (final i in pickable)
                  FilterChip(
                    label: Text(gInfo(kGMetrics[i], s).$1),
                    selected: _metrics.contains(i),
                    onSelected: (v) => setState(() {
                      if (v) {
                        _metrics = [..._metrics, i];
                      } else if (!v) {
                        _metrics = _metrics.where((x) => x != i).toList();
                      }
                    }),
                  ),
              ]),
              const SizedBox(height: 8),
              Expanded(
                child: _runs.isEmpty || _metrics.isEmpty
                    ? const Center(child: Text('เลือกไฟล์ทางซ้าย และค่าที่จะดู (เลือกได้ไม่จำกัด)', style: TextStyle(color: Colors.white54)))
                    : LayoutBuilder(builder: (context, box) {
                        // จอกว้าง = 2 คอลัมน์ · กราฟสูงอย่างน้อย 200 px · เกินจอ = เลื่อนลง (ลูกกลิ้งเมาส์)
                        final per = box.maxWidth >= 1000 && _metrics.length > 1 ? 2 : 1;
                        final rows = (_metrics.length / per).ceil();
                        final cw = (box.maxWidth - (per - 1) * 8) / per;
                        final ch = math.max(200.0, (box.maxHeight - (rows - 1) * 8) / rows);
                        return SingleChildScrollView(
                          child: Wrap(spacing: 8, runSpacing: 8, children: [
                            for (final m in _metrics)
                              SizedBox(
                                width: cw,
                                height: ch,
                                child: MouseRegion(
                                  onHover: (e) => setState(() => _hoverX = ((e.localPosition.dx - 56) / (cw - 64)).clamp(0.0, 1.0)),
                                  onExit: (_) => setState(() => _hoverX = null),
                                  child: CustomPaint(
                                    painter: _ChartPainter(
                                      title: '${gInfo(kGMetrics[m], s).$1}${gInfo(kGMetrics[m], s).$2.isEmpty ? '' : ' (${gInfo(kGMetrics[m], s).$2})'}',
                                      dec: kGMetrics[m].dec,
                                      series: data[m]!,
                                      colors: colors,
                                      x0: x0,
                                      x1: x1,
                                      rpmX: _rpmX,
                                      hoverX: hx,
                                    ),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              ),
                          ]),
                        );
                      }),
              ),
              if (_runs.isNotEmpty) _summary(s, data),
            ]),
          ),
        ),
      ]),
    );
  }

  /// ตารางสรุป: ค่าสูงสุดของแต่ละรอบ (และรอบเครื่องตรงนั้น)
  Widget _summary(AppSettings s, Map<int, List<List<Offset>>> data) {
    String at(Offset p) => _rpmX ? '@${p.dx.toStringAsFixed(0)}' : '@${p.dx.toStringAsFixed(1)}s';
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 28,
        dataRowMinHeight: 26,
        dataRowMaxHeight: 30,
        columns: [
          const DataColumn(label: Text('รอบวิ่ง')),
          for (final m in _metrics) DataColumn(label: Text('${gInfo(kGMetrics[m], s).$1} สูงสุด / ต่ำสุด')),
        ],
        rows: [
          for (var r = 0; r < _runs.length; r++)
            DataRow(cells: [
              DataCell(Text(_runs[r].name, style: TextStyle(color: colors[r], fontWeight: FontWeight.w800))),
              for (final m in _metrics)
                DataCell(Builder(builder: (_) {
                  final l = data[m]![r];
                  if (l.isEmpty) return const Text('-');
                  final hi = l.reduce((a, b) => b.dy > a.dy ? b : a), lo = l.reduce((a, b) => b.dy < a.dy ? b : a);
                  final d = kGMetrics[m].dec;
                  return Text('${hi.dy.toStringAsFixed(d)} ${at(hi)}  /  ${lo.dy.toStringAsFixed(d)} ${at(lo)}');
                })),
            ]),
        ],
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.title,
    required this.dec,
    required this.series,
    required this.colors,
    required this.x0,
    required this.x1,
    required this.rpmX,
    required this.hoverX,
  });
  final String title;
  final int dec;
  final List<List<Offset>> series;
  final List<Color> colors;
  final double x0, x1;
  final bool rpmX;
  final double? hoverX;

  static const left = 56.0, bottom = 18.0;

  void _txt(Canvas c, String t, Offset at, {Color col = Colors.white54, double size = 11, bool right = false}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: col, fontSize: size)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, right ? at - Offset(tp.width, 0) : at);
  }

  @override
  void paint(Canvas c, Size sz) {
    var y0 = double.infinity, y1 = -double.infinity;
    for (final l in series) {
      for (final p in l) {
        y0 = math.min(y0, p.dy);
        y1 = math.max(y1, p.dy);
      }
    }
    if (!y0.isFinite) {
      y0 = 0;
      y1 = 1;
    }
    final pad = (y1 - y0) * 0.08 + 0.01;
    y0 -= pad;
    y1 += pad;
    final w = sz.width - left - 8, h = sz.height - bottom - 4;
    double px(double x) => left + w * (x - x0) / (x1 - x0);
    double py(double y) => 4 + h * (1 - (y - y0) / (y1 - y0));

    final grid = Paint()
      ..color = Colors.white10
      ..strokeWidth = 1;
    c.drawRect(Rect.fromLTWH(left, 4, w, h), Paint()..color = const Color(0xFF0E0E0E));
    for (var k = 0; k <= 4; k++) {
      final y = 4 + h * k / 4;
      c.drawLine(Offset(left, y), Offset(left + w, y), grid);
      _txt(c, (y1 - (y1 - y0) * k / 4).toStringAsFixed(dec), Offset(left - 6, y - 7), right: true);
    }
    for (var k = 0; k <= 8; k++) {
      final x = left + w * k / 8;
      c.drawLine(Offset(x, 4), Offset(x, 4 + h), grid);
      final v = x0 + (x1 - x0) * k / 8;
      _txt(c, rpmX ? v.toStringAsFixed(0) : '${v.toStringAsFixed(1)}s', Offset(x - 14, 4 + h + 2));
    }
    _txt(c, title, const Offset(left + 8, 8), col: Colors.white, size: 13);

    for (var i = 0; i < series.length; i++) {
      final l = series[i];
      if (l.length < 2) continue;
      final path = Path()..moveTo(px(l.first.dx), py(l.first.dy));
      for (final p in l.skip(1)) {
        path.lineTo(px(p.dx), py(p.dy));
      }
      c.drawPath(
          path,
          Paint()
            ..color = colors[i % colors.length]
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeJoin = StrokeJoin.round);
    }

    // เส้นชี้ค่า (เอาเมาส์วางบนกราฟ)
    final hx = hoverX;
    if (hx != null) {
      final x = px(hx);
      c.drawLine(Offset(x, 4), Offset(x, 4 + h), Paint()..color = Colors.white38);
      var row = 0;
      _txt(c, rpmX ? '${hx.toStringAsFixed(0)} rpm' : '${hx.toStringAsFixed(1)} s', Offset(x + 6, 8), col: Colors.white);
      for (var i = 0; i < series.length; i++) {
        final l = series[i];
        if (l.isEmpty) continue;
        var best = l.first;
        for (final p in l) {
          if ((p.dx - hx).abs() < (best.dx - hx).abs()) best = p;
        }
        if ((best.dx - hx).abs() > (x1 - x0) * 0.03) continue;
        row++;
        _txt(c, best.dy.toStringAsFixed(dec), Offset(x + 6, 8 + row * 15.0), col: colors[i % colors.length], size: 13);
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) => true;
}
