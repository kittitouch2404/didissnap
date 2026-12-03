import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/hub.dart';
import '../data/native.dart';
import '../data/services.dart';

/// ตาราง Live data (Windows): เก็บค่าจากรถสด ๆ ลงตาราง รอบ × MAP หรือ รอบ × TPS
///  ช่อง = ค่าเฉลี่ย องศาไฟ / AFR / Custom PID (เช่น VVT/VTC ที่ตั้งเองใน Custom PID)
///  บันทึก: กดเอง (REC) หรืออัตโนมัติเมื่อ รอบ ≥ X และ (คันเร่ง ≥ Y หรือ MAP ≥ Z)
class LiveTablePage extends StatefulWidget {
  const LiveTablePage({super.key, required this.hub});
  final DataHub hub;

  @override
  State<LiveTablePage> createState() => _LiveTablePageState();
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

class _LiveTablePageState extends State<LiveTablePage> {
  Timer? _t;
  String _x = 'MAP'; // แกนนอน: MAP / TPS
  int _val = 0; // ดัชนี kGMetrics ของค่าในช่อง
  bool _auto = true, _manual = false, _showN = false;
  int _aRpm = 3000, _aTps = 95, _aMap = 95, _minN = 3;
  // ค่าทุกตัวเก็บพร้อมกัน · เปลี่ยนค่าที่ดูได้โดยไม่ต้องวิ่งใหม่
  final Map<int, Map<(int, int), _Cell>> _cells = {}; // แกนนอน+ค่า → ช่อง
  int _pts = 0;
  bool _recNow = false;
  int? _curR, _curC;
  double? _rpm, _map, _tps;

  int get _iTiming => kGMetrics.indexWhere((m) => m.name == 'TIMING');
  int get _iAfr => kGMetrics.indexWhere((m) => m.name == 'AFR');
  int get _iRpm => kGMetrics.indexWhere((m) => m.name == 'RPM');
  int get _iTps => kGMetrics.indexWhere((m) => m.name == 'TPS');

  /// ค่าที่เลือกใส่ตารางได้: องศาไฟ · AFR · Custom PID ที่ตั้งไว้ (VVT ฯลฯ)
  List<int> _vals() {
    final s = widget.hub.settings;
    return [
      _iTiming,
      _iAfr,
      for (var i = 0; i < kGMetrics.length; i++)
        if (kGMetrics[i].custom != null && s.customPid(kGMetrics[i].custom!).valid) i,
    ];
  }

  @override
  void initState() {
    super.initState();
    _val = _iTiming;
    _t = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  int _key(String x, int v) => (x == 'MAP' ? 0 : 1) * 1000 + v;

  int _bin(double v, int step) => ((v / step).round() * step);

  void _tick() {
    final h = widget.hub, s = h.settings, d = h.data;
    final conn = h.state == LinkState.connected;
    double? g(int i) => i < 0 ? null : kGMetrics[i].get(d, s);
    final rpm = conn ? g(_iRpm) : null, map = conn ? d.map : null, tps = conn ? g(_iTps) : null;
    _rpm = rpm;
    _map = map;
    _tps = tps;
    var rec = false;
    if (rpm != null && rpm > 300) {
      if (_manual) {
        rec = true;
      } else if (_auto) {
        rec = rpm >= _aRpm && ((tps != null && tps >= _aTps) || (map != null && map >= _aMap));
      }
    }
    _recNow = rec;
    final r = rpm == null ? null : _bin(rpm, 500);
    final cm = map == null ? null : _bin(map, 10), ct = tps == null ? null : _bin(tps, 10);
    _curR = r;
    _curC = _x == 'MAP' ? cm : ct;
    if (rec && r != null) {
      for (final v in _vals()) {
        final x = g(v);
        if (x == null || x.isNaN) continue;
        if (cm != null) ((_cells[_key('MAP', v)] ??= {})[(r, cm)] ??= _Cell()).add(x);
        if (ct != null) ((_cells[_key('TPS', v)] ??= {})[(r, ct)] ??= _Cell()).add(x);
      }
      _pts++;
    }
    if (mounted) setState(() {});
  }

  Color _heat(double t) {
    t = t.clamp(0.0, 1.0);
    const stops = [Color(0xFF2F7DE1), Color(0xFF2EC4B6), Color(0xFF8BD346), Color(0xFFF4D03F), Color(0xFFF08A24), Color(0xFFE5383B)];
    final p = t * (stops.length - 1);
    final i = p.floor().clamp(0, stops.length - 2);
    return Color.lerp(stops[i], stops[i + 1], p - i)!;
  }

  String _vName(int v) => gInfo(kGMetrics[v], widget.hub.settings).$1;
  int _dec(int v) => kGMetrics[v].dec;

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
      if (_map != null) hi = math.max(hi, _bin(_map!, 10));
      cols = [for (var c = 20; c <= hi; c += 10) c];
    }
    return (rows: rows, cols: cols);
  }

  Future<void> _export() async {
    final cells = _cells[_key(_x, _val)] ?? {};
    final a = _axes(cells);
    final b = StringBuffer()..writeln(['RPM \\ $_x', ...a.cols].join(','));
    for (final r in a.rows) {
      b.writeln([
        r,
        for (final c in a.cols)
          (cells[(r, c)] != null && cells[(r, c)]!.n >= _minN) ? cells[(r, c)]!.avg.toStringAsFixed(_dec(_val)) : '',
      ].join(','));
    }
    final dir = await DataLogger.dir();
    final n = DateTime.now();
    String two(int x) => x.toString().padLeft(2, '0');
    final name = 'livetable_${DataLogger.safe(_vName(_val)).replaceAll(' ', '')}_${_x}_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}.csv';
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
    final vals = _vals();
    if (!vals.contains(_val)) _val = vals.first;
    final cells = _cells[_key(_x, _val)] ?? {};
    var lo = double.infinity, hi = -double.infinity;
    for (final c in cells.values) {
      if (c.n < _minN) continue;
      lo = math.min(lo, c.avg);
      hi = math.max(hi, c.avg);
    }
    final a = _axes(cells);
    String f(double? v, int d) => v == null || v.isNaN ? '-' : v.toStringAsFixed(d);
    return Scaffold(
      appBar: AppBar(
        title: const Text('ตาราง Live data'),
        actions: [
          TextButton.icon(icon: const Icon(Icons.save_alt), label: const Text('Export CSV'), onPressed: cells.isEmpty ? null : _export),
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: const Text('ล้างตาราง'),
            onPressed: () => setState(() {
              _cells.clear();
              _pts = 0;
            }),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final v in vals)
              ChoiceChip(
                label: Text(v == _iTiming ? 'Ignition timing (องศาไฟ)' : v == _iAfr ? 'AFR' : _vName(v)),
                selected: _val == v,
                onSelected: (_) => setState(() => _val = v),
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
                style: FilledButton.styleFrom(backgroundColor: _manual ? const Color(0xFFE5383B) : const Color(0xFF333A44)),
                icon: Icon(_manual ? Icons.stop : Icons.fiber_manual_record),
                label: Text(_manual ? 'หยุดอัด' : 'กดอัดเอง'),
                onPressed: () => setState(() => _manual = !_manual),
              ),
              FilterChip(
                label: const Text('อัดอัตโนมัติ'),
                selected: _auto,
                onSelected: (v) => setState(() => _auto = v),
              ),
              _num('รอบ ≥', _aRpm, const [2000, 2500, 3000, 3500, 4000, 5000], (v) => _aRpm = v),
              const Text('และ', style: TextStyle(color: Colors.white60)),
              _num('คันเร่ง ≥', _aTps, const [50, 70, 80, 90, 95, 99], (v) => _aTps = v),
              const Text('หรือ', style: TextStyle(color: Colors.white60)),
              _num('MAP ≥', _aMap, const [80, 90, 95, 100, 120, 150], (v) => _aMap = v),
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
                color: !conn ? Colors.white24 : (_recNow ? const Color(0xFFE5383B) : const Color(0xFF3A3A3A)),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              !conn
                  ? 'ยังไม่ได้ต่อรถ'
                  : '${_recNow ? 'กำลังอัด' : 'รอเงื่อนไข'} · รอบ ${f(_rpm, 0)} · MAP ${f(_map, 0)} kPa · TPS ${f(_tps, 0)}% · ${_vName(_val)} ${f(_val < 0 ? null : kGMetrics[_val].get(h.data, h.settings), _dec(_val))} · เก็บแล้ว $_pts จุด',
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
            for (final r in a.rows.reversed)
              Row(children: [
                head('$r', w: hw, on: r == _curR),
                for (final c in a.cols)
                  Builder(builder: (_) {
                    final cell = cells[(r, c)];
                    final ok = cell != null && cell.n >= _minN;
                    final here = r == _curR && c == _curC;
                    final bg = !ok
                        ? (cell == null ? const Color(0xFF0E0E0E) : const Color(0xFF1A1A1A))
                        : _heat(hi > lo ? (cell.avg - lo) / (hi - lo) : 0.5);
                    final txt = cell == null ? '' : (_showN ? '${cell.n}' : (ok ? cell.avg.toStringAsFixed(_dec(_val)) : '·'));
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
