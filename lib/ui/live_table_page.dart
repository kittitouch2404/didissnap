import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/hub.dart';
import '../data/native.dart';
import '../data/services.dart';

/// ตาราง Live data (Windows) — หน้าที่ 3 ของหน้าปัด
///  เก็บค่าจากรถสด ๆ ลงตาราง รอบ × MAP หรือ รอบ × TPS ตลอดเวลา (แม้ไม่ได้เปิดหน้านี้)
///  ช่อง = ค่าเฉลี่ย องศาไฟ / AFR / Custom PID (เช่น VVT/VTC ที่ตั้งเองใน Custom PID)
///  บันทึก: กดเอง หรืออัตโนมัติเมื่อ รอบ ≥ X และ (คันเร่ง ≥ Y หรือ MAP ≥ Z)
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

class LiveTableStore extends ChangeNotifier {
  LiveTableStore._(this.hub) {
    _t = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }
  static LiveTableStore? _one;
  static LiveTableStore of(DataHub hub) => _one ??= LiveTableStore._(hub);

  final DataHub hub;
  Timer? _t;
  bool auto = true, manual = false;
  int aRpm = 3000, aTps = 95, aMap = 95;
  final Map<int, Map<(int, int), _Cell>> cells = {}; // แกนนอน+ค่า → ช่อง
  int pts = 0;
  bool recNow = false;
  int? curR, curM, curT;
  double? rpm, map, tps;
  int _n = 0;

  static int get iTiming => kGMetrics.indexWhere((m) => m.name == 'TIMING');
  static int get iAfr => kGMetrics.indexWhere((m) => m.name == 'AFR');
  static int get iRpm => kGMetrics.indexWhere((m) => m.name == 'RPM');
  static int get iTps => kGMetrics.indexWhere((m) => m.name == 'TPS');

  /// ค่าที่เลือกใส่ตารางได้: องศาไฟ · AFR · Custom PID ที่ตั้งไว้ (VVT ฯลฯ)
  List<int> vals() {
    final s = hub.settings;
    return [
      iTiming,
      iAfr,
      for (var i = 0; i < kGMetrics.length; i++)
        if (kGMetrics[i].custom != null && s.customPid(kGMetrics[i].custom!).valid) i,
    ];
  }

  static int key(String x, int v) => (x == 'MAP' ? 0 : 1) * 1000 + v;
  static int bin(double v, int step) => ((v / step).round() * step);

  void clear() {
    cells.clear();
    pts = 0;
    notifyListeners();
  }

  void set(void Function() f) {
    f();
    notifyListeners();
  }

  void _tick() {
    final h = hub, s = h.settings, d = h.data;
    final conn = h.state == LinkState.connected;
    double? g(int i) => i < 0 ? null : kGMetrics[i].get(d, s);
    final r0 = conn ? g(iRpm) : null, m0 = conn ? d.map : null, t0 = conn ? g(iTps) : null;
    rpm = r0;
    map = m0;
    tps = t0;
    var rec = false;
    if (r0 != null && r0 > 300) {
      if (manual) {
        rec = true;
      } else if (auto) {
        rec = r0 >= aRpm && ((t0 != null && t0 >= aTps) || (m0 != null && m0 >= aMap));
      }
    }
    recNow = rec;
    final r = r0 == null ? null : bin(r0, 500);
    final cm = m0 == null ? null : bin(m0, 10), ct = t0 == null ? null : bin(t0, 10);
    curR = r;
    curM = cm;
    curT = ct;
    if (rec && r != null) {
      for (final v in vals()) {
        final x = g(v);
        if (x == null || x.isNaN) continue;
        if (cm != null) ((cells[key('MAP', v)] ??= {})[(r, cm)] ??= _Cell()).add(x);
        if (ct != null) ((cells[key('TPS', v)] ??= {})[(r, ct)] ??= _Cell()).add(x);
      }
      pts++;
    }
    if (++_n % 2 == 0 && hasListeners) notifyListeners(); // วาดใหม่ 5 ครั้ง/วินาที
  }
}

/// หน้าตาราง Live data (ใช้เป็นหน้าในหน้าปัด หรือเปิดเป็นหน้าแยก)
class LiveTablePage extends StatefulWidget {
  const LiveTablePage({super.key, required this.hub, this.embedded = false});
  final DataHub hub;
  final bool embedded;

  @override
  State<LiveTablePage> createState() => _LiveTablePageState();
}

class _LiveTablePageState extends State<LiveTablePage> {
  late final LiveTableStore st = LiveTableStore.of(widget.hub);
  String _x = 'MAP'; // แกนนอน: MAP / TPS
  int _val = LiveTableStore.iTiming; // ดัชนี kGMetrics ของค่าในช่อง
  bool _err = false; // โหมด AFR − เป้า (ใช้ช่อง AFR + เป้าต่อคอลัมน์)

  /// เป้า AFR ของคอลัมน์ (ตั้งเองได้ · ค่าเริ่มต้นตามภาระเครื่อง)
  double _tgt(int c) {
    final m = widget.hub.settings.afrTargets(_x)[c];
    if (m != null) return m;
    if (_x == 'TPS') return c < 30 ? 14.7 : (c < 60 ? 13.8 : (c < 90 ? 13.0 : 12.6));
    return c < 70 ? 14.7 : (c < 90 ? 13.8 : (c <= 105 ? 12.8 : 11.8));
  }

  /// ค่าที่โชว์ในช่อง: ค่าเฉลี่ย หรือ AFR − เป้า
  double _cv(_Cell cell, int c) => _err ? cell.avg - _tgt(c) : cell.avg;

  /// สีโหมด AFR − เป้า: ฟ้า = หนากว่าเป้า · เขียว = ตรงเป้า (±0.3) · ส้ม/แดง = บางกว่าเป้า
  Color _errCol(double e) {
    if (e.abs() <= 0.3) return const Color(0xFF8BD346);
    if (e < 0) return Color.lerp(const Color(0xFF8FC7FF), const Color(0xFF2F7DE1), ((-e - 0.3) / 1.2).clamp(0.0, 1.0))!;
    return Color.lerp(const Color(0xFFF4D03F), const Color(0xFFE5383B), ((e - 0.3) / 1.2).clamp(0.0, 1.0))!;
  }

  Future<void> _editTgt(int c) async {
    final t = TextEditingController(text: _tgt(c).toStringAsFixed(1));
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('เป้า AFR ช่อง $c ${_x == 'MAP' ? 'kPa' : '%'}'),
        content: TextField(
          controller: t,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: (x) => Navigator.pop(ctx, x),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('ค่าเริ่มต้น')),
          FilledButton(onPressed: () => Navigator.pop(ctx, t.text), child: const Text('ตกลง')),
        ],
      ),
    );
    if (v == null) return;
    final d = double.tryParse(v.trim());
    widget.hub.settings.setAfrTarget(_x, c, d == null || d < 8 || d > 20 ? null : d);
    if (mounted) setState(() {});
  }
  bool _showN = false;
  int _minN = 3;

  int? get _curC => _x == 'MAP' ? st.curM : st.curT;

  @override
  void initState() {
    super.initState();
    st.addListener(_on);
  }

  void _on() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    st.removeListener(_on);
    super.dispose();
  }

  int _bin(double v, int step) => LiveTableStore.bin(v, step);

  Color _heat(double t) {
    t = t.clamp(0.0, 1.0);
    const stops = [Color(0xFF2F7DE1), Color(0xFF2EC4B6), Color(0xFF8BD346), Color(0xFFF4D03F), Color(0xFFF08A24), Color(0xFFE5383B)];
    final p = t * (stops.length - 1);
    final i = p.floor().clamp(0, stops.length - 2);
    return Color.lerp(stops[i], stops[i + 1], p - i)!;
  }

  String _vName(int v) => gInfo(kGMetrics[v], widget.hub.settings).$1;
  int _dec(int v) => metricDec(kGMetrics[v]);

  ({List<int> rows, List<int> cols}) _axes(Map<(int, int), _Cell> cells) {
    final s = widget.hub.settings;
    var top = ((s.redline + 499) ~/ 500) * 500;
    for (final k in cells.keys) {
      top = math.max(top, k.$1);
    }
    final rows = [for (var r = 500; r <= math.max(top, 3000); r += 500) r];
    List<int> cols;
    if (_x == 'TPS') {
      cols = [for (var c = 0; c <= 100; c += 10) c];
    } else {
      var hi = 110;
      for (final k in cells.keys) {
        hi = math.max(hi, k.$2);
      }
      if (st.map != null) hi = math.max(hi, _bin(st.map!, 10));
      cols = [for (var c = 20; c <= hi; c += 10) c];
    }
    return (rows: rows, cols: cols);
  }

  Future<void> _export() async {
    final cells = st.cells[LiveTableStore.key(_x, _val)] ?? {};
    final a = _axes(cells);
    final b = StringBuffer()..writeln(['RPM \\ $_x', ...a.cols].join(','));
    for (final r in a.rows) {
      b.writeln([
        r,
        for (final c in a.cols)
          (cells[(r, c)] != null && cells[(r, c)]!.n >= _minN) ? _cv(cells[(r, c)]!, c).toStringAsFixed(_err ? 2 : _dec(_val)) : '',
      ].join(','));
    }
    final dir = await DataLogger.dir();
    final n = DateTime.now();
    String two(int x) => x.toString().padLeft(2, '0');
    final name = 'livetable_${_err ? 'AFRerr' : DataLogger.safe(_vName(_val)).replaceAll(' ', '')}_${_x}_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}.csv';
    final f = File('${dir.path}${Platform.pathSeparator}$name');
    await f.writeAsString(b.toString());
    final ok = await Native.saveToDownloads(f.path, name, 'text/csv');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'บันทึกแล้ว: Downloads/$name' : 'บันทึกไม่สำเร็จ')));
    }
  }

  Widget _num(String label, int v, List<int> opts, ValueChanged<int> on) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: const TextStyle(color: Colors.white60)),
        const SizedBox(width: 4),
        DropdownButton<int>(
          value: opts.contains(v) ? v : opts.first,
          items: [for (final o in opts) DropdownMenuItem(value: o, child: Text('$o'))],
          onChanged: (x) => setState(() => on(x ?? v)),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final h = widget.hub;
    final conn = h.state == LinkState.connected;
    final vals = st.vals();
    if (!vals.contains(_val)) _val = vals.first;
    if (_err) _val = LiveTableStore.iAfr;
    final cells = st.cells[LiveTableStore.key(_x, _val)] ?? {};
    var lo = double.infinity, hi = -double.infinity;
    for (final e in cells.entries) {
      if (e.value.n < _minN) continue;
      final v = _cv(e.value, e.key.$2);
      lo = math.min(lo, v);
      hi = math.max(hi, v);
    }
    final a = _axes(cells);
    String f(double? v, int d) => v == null || v.isNaN ? '-' : v.toStringAsFixed(d);
    final acts = [
      TextButton.icon(icon: const Icon(Icons.save_alt), label: const Text('Export CSV'), onPressed: cells.isEmpty ? null : _export),
      TextButton.icon(icon: const Icon(Icons.delete_outline), label: const Text('ล้างตาราง'), onPressed: st.clear),
    ];
    return Scaffold(
      backgroundColor: widget.embedded ? Colors.black : null,
      appBar: widget.embedded ? null : AppBar(title: const Text('ตาราง Live data'), actions: acts),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.embedded)
            Row(children: [
              const Text('ตาราง Live data', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const Spacer(),
              ...acts,
            ]),
          Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final v in vals)
              ChoiceChip(
                label: Text(v == LiveTableStore.iTiming ? 'Ignition timing (องศาไฟ)' : v == LiveTableStore.iAfr ? 'AFR' : _vName(v)),
                selected: !_err && _val == v,
                onSelected: (_) => setState(() {
                  _val = v;
                  _err = false;
                }),
              ),
            if (vals.contains(LiveTableStore.iAfr))
              ChoiceChip(
                label: const Text('AFR − เป้า'),
                selected: _err,
                onSelected: (_) => setState(() => _err = true),
              ),
            const Text('แกนนอน', style: TextStyle(color: Colors.white60)),
            DropdownButton<String>(
              value: _x,
              items: const [
                DropdownMenuItem(value: 'MAP', child: Text('RPM × MAP (kPa)')),
                DropdownMenuItem(value: 'TPS', child: Text('RPM × TPS %')),
              ],
              onChanged: (v) => setState(() => _x = v ?? 'MAP'),
            ),
            _num('ขั้นต่ำ', _minN, const [1, 3, 5, 10, 20], (v) => _minN = v),
            FilterChip(label: const Text('โชว์จำนวนจุด'), selected: _showN, onSelected: (v) => setState(() => _showN = v)),
          ]),
          const SizedBox(height: 4),
          // ---- การบันทึก
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFF15181E), borderRadius: BorderRadius.circular(8)),
            child: Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: st.manual ? const Color(0xFFE5383B) : const Color(0xFF333A44)),
                icon: Icon(st.manual ? Icons.stop : Icons.fiber_manual_record),
                label: Text(st.manual ? 'หยุดอัด' : 'กดอัดเอง'),
                onPressed: () => st.set(() => st.manual = !st.manual),
              ),
              FilterChip(
                label: const Text('อัดอัตโนมัติ'),
                selected: st.auto,
                onSelected: (v) => st.set(() => st.auto = v),
              ),
              _num('รอบ ≥', st.aRpm, const [2000, 2500, 3000, 3500, 4000, 5000], (v) => st.aRpm = v),
              const Text('และ', style: TextStyle(color: Colors.white60)),
              _num('คันเร่ง ≥', st.aTps, const [50, 70, 80, 90, 95, 99], (v) => st.aTps = v),
              const Text('หรือ', style: TextStyle(color: Colors.white60)),
              _num('MAP ≥', st.aMap, const [80, 90, 95, 100, 120, 150], (v) => st.aMap = v),
              const Text('kPa', style: TextStyle(color: Colors.white60)),
            ]),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: !conn ? Colors.white24 : (st.recNow ? const Color(0xFFE5383B) : const Color(0xFF3A3A3A)),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              !conn
                  ? 'ยังไม่ได้ต่อรถ'
                  : '${st.recNow ? 'กำลังอัด' : 'รอเงื่อนไข'} · รอบ ${f(st.rpm, 0)} · MAP ${f(st.map, 0)} kPa · TPS ${f(st.tps, 0)}% · ${_vName(_val)} ${f(_val < 0 ? null : kGMetrics[_val].get(h.data, h.settings), _dec(_val))} · เก็บแล้ว ${st.pts} จุด',
              style: const TextStyle(fontSize: 13, color: Colors.white70),
            ),
          ]),
          const SizedBox(height: 6),
          Expanded(child: _grid(cells, a, lo, hi)),
          const SizedBox(height: 4),
          const Text(
            'ช่อง = ค่าเฉลี่ยที่วัดได้ตอนเครื่องอยู่ในช่องนั้น · กรอบขาว = ตำแหน่งตอนนี้ · VVT/VTC ไม่มีใน OBD มาตรฐาน: ตั้งเป็น Custom PID ก่อน แล้วจะมีให้เลือกด้านบน',
            style: TextStyle(fontSize: 12, color: Colors.white54),
          ),
        ]),
      ),
    );
  }

  Widget _grid(Map<(int, int), _Cell> cells, ({List<int> rows, List<int> cols}) a, double lo, double hi) {
    const cw = 58.0, ch = 28.0, hw = 66.0;
    Widget head(String s, {double w = cw, bool on = false}) => Container(
          width: w,
          height: ch,
          alignment: Alignment.center,
          color: on ? const Color(0xFF3A3F4A) : const Color(0xFF1E1E1E),
          child: Text(s, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white70)),
        );
    return Scrollbar(
      child: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [head('rpm \\ $_x', w: hw), for (final c in a.cols) head('$c', on: c == _curC)]),
            if (_err)
              Row(children: [
                head('เป้า AFR', w: hw),
                for (final c in a.cols)
                  InkWell(
                    onTap: () => _editTgt(c),
                    child: Container(
                      width: cw,
                      height: ch,
                      alignment: Alignment.center,
                      color: const Color(0xFF16243A),
                      child: Text(_tgt(c).toStringAsFixed(1),
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: widget.hub.settings.afrTargets(_x).containsKey(c) ? const Color(0xFF8FC7FF) : Colors.white60)),
                    ),
                  ),
              ]),
            for (final r in a.rows.reversed)
              Row(children: [
                head('$r', w: hw, on: r == st.curR),
                for (final c in a.cols)
                  Builder(builder: (_) {
                    final cell = cells[(r, c)];
                    final ok = cell != null && cell.n >= _minN;
                    final here = r == st.curR && c == _curC;
                    final bg = !ok
                        ? (cell == null ? const Color(0xFF0E0E0E) : const Color(0xFF1A1A1A))
                        : (_err ? _errCol(_cv(cell, c)) : _heat(hi > lo ? (cell.avg - lo) / (hi - lo) : 0.5));
                    final cv = cell == null ? 0.0 : _cv(cell, c);
                    final txt = cell == null
                        ? ''
                        : (_showN ? '${cell.n}' : (ok ? (_err ? '${cv > 0 ? '+' : ''}${cv.toStringAsFixed(2)}' : cv.toStringAsFixed(_dec(_val))) : '·'));
                    final box = Container(
                      width: cw,
                      height: ch,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: bg,
                        border: Border.all(color: here ? Colors.white : Colors.black, width: here ? 2.5 : 0.5),
                      ),
                      child: Text(txt,
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ok ? Colors.black : Colors.white38)),
                    );
                    if (cell == null) return box;
                    final d = _dec(_val);
                    return Tooltip(
                      message: '$r rpm · $c ${_x == 'MAP' ? 'kPa' : '%'}\n'
                          'เฉลี่ย ${cell.avg.toStringAsFixed(d)} · ต่ำสุด ${cell.lo.toStringAsFixed(d)} · สูงสุด ${cell.hi.toStringAsFixed(d)}\n'
                          '${_err ? 'เป้า ${_tgt(c).toStringAsFixed(1)} · ต่าง ${_cv(cell, c).toStringAsFixed(2)} (บวก = บาง / ลบ = หนา)\n' : ''}'
                          '${cell.n} จุด',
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
