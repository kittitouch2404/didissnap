import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/hub.dart';
import '../data/native.dart';
import '../data/services.dart';
import '../data/log_run.dart';

/// ตารางน้ำมัน / ไฟ จากรอบวิ่งที่บันทึกไว้ (ดูอย่างเดียว ไม่ได้แก้กล่อง ECU)
///  แถว = รอบเครื่อง · คอลัมน์ = MAP (kPa) / LOAD / TPS · ช่อง = ค่าเฉลี่ยที่วัดได้จริงตอนเครื่องอยู่ในช่องนั้น
class MapTablePage extends StatefulWidget {
  const MapTablePage({super.key, required this.hub});
  final DataHub hub;

  @override
  State<MapTablePage> createState() => _MapTablePageState();
}

class _Cell {
  double sum = 0, lo = double.infinity, hi = -double.infinity;
  int n = 0;
  void add(double v) {
    sum += v;
    n++;
    lo = math.min(lo, v);
    hi = math.max(hi, v);
  }

  double get avg => sum / n;
}

class _MapTablePageState extends State<MapTablePage> {
  List<File> _files = const [];
  final List<LogRun> _runs = [];
  String _val = 'AFR'; // ค่าในช่อง
  String _x = 'MAP'; // แกนนอน: MAP / LOAD / TPS
  int _rpmStep = 500, _minN = 3;
  bool _noDecel = true, _showN = false;

  String _st = ''; // กรอง Fuel Status (ไฟล์ Hondata) · '' = ทั้งหมด

  static const _vals = [
    ('AFR', 'น้ำมัน (AFR)'),
    ('TIMING', 'ไฟ (องศา)'),
    ('KNOCK', 'Knock retard'),
    ('AFRERR', 'AFR − เป้า'),
    ('DUTY', 'หัวฉีด %'),
    ('INJ', 'หัวฉีด ms'),
    ('F.TRIM', 'Fuel trim %'),
    ('LAMBDA', 'Lambda'),
  ];

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    final d = await DataLogger.dir();
    final f = d.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.csv')).toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    if (mounted) setState(() => _files = [...LogRun.extraFiles, ...f]);
  }

  Future<void> _more() async {
    if (await LogRun.pickMore() > 0) await _scan();
  }

  Future<void> _toggle(File f) async {
    final i = _runs.indexWhere((r) => r.file.path == f.path);
    if (i >= 0) {
      setState(() => _runs.removeAt(i));
      return;
    }
    final r = await LogRun.load(f);
    if (r != null && mounted) setState(() => _runs.add(r));
  }

  /// แกนนอนของแต่ละจุด
  List<double> _xCol(LogRun r) {
    return r.col(_x); // MAP = kPa (ไฟล์เรา: แปลงจาก BOOST · Hondata: Manifold Pressure)
  }

  ({List<int> rows, List<int> cols, Map<(int, int), _Cell> cells, int dec}) _build() {
    final cells = <(int, int), _Cell>{};
    final xStep = _x == 'MAP' ? 10 : 10;
    var maxX = _x == 'MAP' ? 110 : 100, maxR = 3000;
    for (final r in _runs) {
      final v = r.col(_val), rpm = r.col('RPM'), xs = _xCol(r), tps = r.col('TPS'), st = r.status;
      for (var k = 0; k < v.length && k < rpm.length && k < xs.length; k++) {
        final y = v[k], rp = rpm[k], x = xs[k];
        if (y.isNaN || rp.isNaN || x.isNaN || rp < 400) continue;
        if (_st.isNotEmpty && st.length > k && st[k] != _st) continue;
        // ถอนคันเร่ง (ECU ตัดน้ำมัน → AFR พุ่ง) ไม่นับ
        if (_noDecel && tps.length > k && !tps[k].isNaN && tps[k] < 2 && rp > 1500) continue;
        if ((_val == 'AFR' && (y < 8 || y > 22)) || (_val == 'LAMBDA' && (y < 0.55 || y > 1.5))) continue;
        final ri = (rp / _rpmStep).round() * _rpmStep;
        final xi = (x / xStep).round() * xStep;
        (cells[(ri, xi)] ??= _Cell()).add(y);
        maxR = math.max(maxR, ri);
        maxX = math.max(maxX, xi);
      }
    }
    final x0 = _x == 'MAP' ? 20 : 0;
    return (
      rows: [for (var r = _rpmStep; r <= maxR; r += _rpmStep) r],
      cols: [for (var c = x0; c <= maxX; c += xStep) c],
      cells: cells,
      dec: _val == 'TIMING' ? 1 : mDec(metricIx(_val)),
    );
  }

  List<String> _statuses() {
    final o = <String>{};
    for (final r in _runs) {
      o.addAll(r.status.where((x) => x.isNotEmpty));
    }
    return o.toList()..sort();
  }

  /// สีช่อง: ต่ำ = ฟ้า → เขียว → เหลือง → สูง = แดง (แบบโปรแกรมจูน)
  Color _heat(double t) {
    t = t.clamp(0.0, 1.0);
    const stops = [Color(0xFF2F7DE1), Color(0xFF2EC4B6), Color(0xFF8BD346), Color(0xFFF4D03F), Color(0xFFF08A24), Color(0xFFE5383B)];
    final p = t * (stops.length - 1);
    final i = p.floor().clamp(0, stops.length - 2);
    return Color.lerp(stops[i], stops[i + 1], p - i)!;
  }

  Future<void> _export(({List<int> rows, List<int> cols, Map<(int, int), _Cell> cells, int dec}) t) async {
    final b = StringBuffer()..writeln(['RPM \\ $_x', ...t.cols].join(','));
    for (final r in t.rows) {
      b.writeln([
        r,
        for (final c in t.cols)
          (t.cells[(r, c)]?.n ?? 0) >= _minN ? t.cells[(r, c)]!.avg.toStringAsFixed(t.dec) : '',
      ].join(','));
    }
    final dir = await DataLogger.dir();
    final name = 'table_${_val.replaceAll('.', '')}_$_x.csv';
    final f = File('${dir.path}${Platform.pathSeparator}$name');
    await f.writeAsString(b.toString());
    final ok = await Native.saveToDownloads(f.path, name, 'text/csv');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'บันทึก $name ไว้ใน Downloads แล้ว' : 'บันทึกไม่สำเร็จ')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _build();
    final shown = [for (final c in t.cells.values) if (c.n >= _minN) c.avg];
    final lo = shown.isEmpty ? 0.0 : shown.reduce(math.min), hi = shown.isEmpty ? 1.0 : shown.reduce(math.max);
    final xName = _x == 'MAP' ? 'MAP kPa' : '$_x %';

    return Scaffold(
      appBar: AppBar(
        title: const Text('ตารางน้ำมัน / ไฟ'),
        actions: [
          if (_runs.isNotEmpty)
            TextButton.icon(icon: const Icon(Icons.download), label: const Text('ส่งออก CSV'), onPressed: () => _export(t)),
          IconButton(tooltip: tr('รีเฟรชรายการ'), icon: const Icon(Icons.refresh), onPressed: _scan),
        ],
      ),
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 280,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Text('เลือกรอบวิ่ง (รวมกันได้หลายไฟล์)', style: TextStyle(color: Colors.white70)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.folder_open, size: 18),
                label: const Text('เปิดไฟล์อื่น (Hondata ฯลฯ)'),
                onPressed: _more,
              ),
            ),
            Expanded(
              child: _files.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('ยังไม่มีไฟล์ — กด REC ที่หน้าปัดตอนวิ่ง', style: TextStyle(color: Colors.white54)),
                    )
                  : ListView(children: [
                      for (final f in _files)
                        CheckboxListTile(
                          dense: true,
                          value: _runs.any((r) => r.file.path == f.path),
                          onChanged: (_) => _toggle(f),
                          title: Text(LogRun.base(f.path).replaceFirst(RegExp(r'^log_'), '')),
                          subtitle: Text('${(f.lengthSync() / 1024).toStringAsFixed(0)} KB'),
                        ),
                    ]),
            ),
          ]),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                for (final (k, l) in _vals)
                  if (k == 'AFR' || k == 'TIMING' || _runs.isEmpty || _runs.any((r) => r.has(k)))
                    ChoiceChip(label: Text(l), selected: _val == k, onSelected: (_) => setState(() => _val = k)),
                const Text('แกนนอน', style: TextStyle(color: Colors.white60)),
                DropdownButton<String>(
                  value: _x,
                  items: const [
                    DropdownMenuItem(value: 'MAP', child: Text('MAP (kPa)')),
                    DropdownMenuItem(value: 'LOAD', child: Text('LOAD %')),
                    DropdownMenuItem(value: 'TPS', child: Text('TPS %')),
                  ],
                  onChanged: (v) => setState(() => _x = v ?? 'MAP'),
                ),
                const Text('ช่วงรอบ', style: TextStyle(color: Colors.white60)),
                DropdownButton<int>(
                  value: _rpmStep,
                  items: [for (final s in const [250, 500, 1000]) DropdownMenuItem(value: s, child: Text('$s rpm'))],
                  onChanged: (v) => setState(() => _rpmStep = v ?? 500),
                ),
                const Text('ขั้นต่ำ', style: TextStyle(color: Colors.white60)),
                DropdownButton<int>(
                  value: _minN,
                  items: [for (final s in const [1, 3, 5, 10, 20]) DropdownMenuItem(value: s, child: Text('$s จุด'))],
                  onChanged: (v) => setState(() => _minN = v ?? 3),
                ),
                if (_statuses().isNotEmpty) ...[
                  const Text('Fuel Status', style: TextStyle(color: Colors.white60)),
                  DropdownButton<String>(
                    value: _statuses().contains(_st) ? _st : '',
                    items: [
                      const DropdownMenuItem(value: '', child: Text('ทั้งหมด')),
                      for (final x in _statuses()) DropdownMenuItem(value: x, child: Text(x)),
                    ],
                    onChanged: (v) => setState(() => _st = v ?? ''),
                  ),
                ],
                FilterChip(
                  label: const Text('ตัดช่วงถอนคันเร่ง'),
                  selected: _noDecel,
                  onSelected: (v) => setState(() => _noDecel = v),
                ),
                FilterChip(
                  label: const Text('โชว์จำนวนจุด'),
                  selected: _showN,
                  onSelected: (v) => setState(() => _showN = v),
                ),
              ]),
              const SizedBox(height: 8),
              Expanded(
                child: _runs.isEmpty
                    ? const Center(child: Text('เลือกไฟล์รอบวิ่งทางซ้าย', style: TextStyle(color: Colors.white54)))
                    : t.cells.isEmpty
                        ? Center(child: Text('ไฟล์ที่เลือกไม่มีค่า $_val หรือ $xName', style: const TextStyle(color: Colors.white54)))
                        : _grid(t, lo, hi, xName),
              ),
              const SizedBox(height: 6),
              Text(
                _val == 'KNOCK'
                    ? 'Knock retard = องศาที่ ECU ดึงไฟออกเพราะได้ยินน็อค · ช่องที่มีค่า = ควรลดไฟ / เพิ่มน้ำมัน / ลดบูสต์ในช่องนั้น'
                    : _val == 'AFRERR'
                    ? 'AFR จริง − AFR ที่กล่องตั้งเป้า · บวก = บางกว่าเป้า · ลบ = หนากว่าเป้า'
                    : _val == 'DUTY' || _val == 'INJ'
                    ? 'หัวฉีด % = เวลาเปิดหัวฉีดเทียบกับเวลา 1 รอบการทำงาน · เกิน ~85-90% = หัวฉีดใกล้เต็ม'
                    : _val == 'TIMING'
                    ? 'องศาไฟที่ ECU จ่ายจริง (ก่อน TDC) · ช่องที่ต่ำกว่าข้าง ๆ ผิดปกติ = อาจถูกดึงไฟ (น็อค)'
                    : _val == 'F.TRIM'
                        ? 'Fuel trim: + = ECU เติมน้ำมันเพิ่ม (ตารางบาง) · − = ECU ตัดน้ำมัน (ตารางหนา)'
                        : 'AFR ต่ำ = หนา · สูง = บาง · คันเร่งสุดส่วนใหญ่ ~12.5-13 · เซนเซอร์เดิมของรถอาจไม่แม่นช่วงคันเร่งสุด (wideband แม่นกว่า)',
                style: const TextStyle(fontSize: 12, color: Colors.white54),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _grid(({List<int> rows, List<int> cols, Map<(int, int), _Cell> cells, int dec}) t, double lo, double hi, String xName) {
    const cw = 62.0, ch = 30.0, hw = 70.0;
    Widget head(String s, {double w = cw}) => Container(
          width: w,
          height: ch,
          alignment: Alignment.center,
          color: const Color(0xFF1E1E1E),
          child: Text(s, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white70)),
        );
    return Scrollbar(
      child: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [head('rpm \\ ${xName.split(' ').first}', w: hw), for (final c in t.cols) head('$c')]),
            for (final r in t.rows)
              Row(children: [
                head('$r', w: hw),
                for (final c in t.cols)
                  Builder(builder: (_) {
                    final cell = t.cells[(r, c)];
                    final ok = cell != null && cell.n >= _minN;
                    final bg = !ok
                        ? (cell == null ? const Color(0xFF0E0E0E) : const Color(0xFF1A1A1A))
                        : _heat(hi > lo ? (cell.avg - lo) / (hi - lo) : 0.5);
                    final txt = cell == null ? '' : (_showN ? '${cell.n}' : (ok ? cell.avg.toStringAsFixed(t.dec) : '·'));
                    final box = Container(
                      width: cw,
                      height: ch,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: bg, border: Border.all(color: Colors.black, width: 0.5)),
                      child: Text(txt,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: ok ? Colors.black : Colors.white38)),
                    );
                    if (cell == null) return box;
                    return Tooltip(
                      message: '$r rpm · $c ${xName.split(' ').last}\n'
                          'เฉลี่ย ${cell.avg.toStringAsFixed(t.dec)} · ต่ำสุด ${cell.lo.toStringAsFixed(t.dec)} · สูงสุด ${cell.hi.toStringAsFixed(t.dec)}\n'
                          '${cell.n} จุด${ok ? '' : ' (น้อยกว่าขั้นต่ำ)'}',
                      waitDuration: const Duration(milliseconds: 300),
                      child: box,
                    );
                  }),
              ]),
          ]),
        ),
      ),
    );
  }
}
