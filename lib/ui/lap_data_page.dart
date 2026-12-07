import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:path_provider/path_provider.dart';

import '../data/laptimer.dart';
import '../data/native.dart';
import '../i18n.dart';
import '../platform_info.dart' show kDlFolder;

// ======================================================================
//  ดูค่ารถย้อนหลังของ session จับเวลาสนาม: เลือกรอบ → กราฟค่าต่าง ๆ ตามเวลาในรอบ
//  (เทียบกับรอบดีสุดเป็นเส้นจาง) + ตารางต่ำสุด / เฉลี่ย / สูงสุด · ส่งออก CSV
// ======================================================================

/// log ที่อ่านจากไฟล์ _data.csv
class LapLog {
  LapLog(this.names);
  final List<String> names; // ชื่อคอลัมน์ค่า (ไม่รวม t_s lap lat lon)
  final t = <int>[]; // ms (เวลาเดียวกับ Lap.t0/t1)
  final rows = <List<double?>>[];

  static Future<LapLog?> load(String path) async {
    try {
      final f = File(path);
      if (!await f.exists()) return null;
      final lines = await f.readAsLines();
      if (lines.length < 2) return null;
      final head = lines.first.split(',');
      final log = LapLog(head.length > 4 ? head.sublist(4) : const []);
      for (final l in lines.skip(1)) {
        final c = l.split(',');
        if (c.length < 4) continue;
        final ts = double.tryParse(c[0]);
        if (ts == null) continue;
        log.t.add((ts * 1000).round());
        log.rows.add([for (var i = 4; i < head.length; i++) i < c.length ? double.tryParse(c[i]) : null]);
      }
      return log;
    } catch (_) {
      return null;
    }
  }

  /// ช่วง index ของแถวที่อยู่ในเวลา [t0, t1]
  (int, int) range(int t0, int t1) {
    var a = 0;
    while (a < t.length && t[a] < t0) {
      a++;
    }
    var b = a;
    while (b < t.length && t[b] <= t1) {
      b++;
    }
    return (a, b);
  }

  bool has(int k) => rows.any((r) => r[k] != null);
}

const _cols = [
  Color(0xFFFF9F1C), Color(0xFF4CC9F0), Color(0xFF8BD346), Color(0xFFFF5D8F), Color(0xFFC77DFF), Color(0xFFFFE14D),
  Color(0xFF2EC4B6), Color(0xFFFF7A5C),
];

class LapDataPage extends StatefulWidget {
  const LapDataPage({super.key, required this.s, this.lap});
  final LapSession s;
  final Lap? lap;
  @override
  State<LapDataPage> createState() => _LapDataPageState();
}

class _LapDataPageState extends State<LapDataPage> {
  LapLog? _log;
  bool _loading = true;
  Lap? _sel;
  final _on = <int>[];
  double? _cur; // ตำแหน่งเคอร์เซอร์ (0..1 ของความยาวรอบ)

  @override
  void initState() {
    super.initState();
    _sel = widget.lap ?? widget.s.best;
    _load();
  }

  Future<void> _load() async {
    final l = await LapLog.load(widget.s.dataFile);
    if (l != null) {
      // ค่าเริ่มต้น: รอบ ความเร็ว คันเร่ง AFR (ที่มีข้อมูล)
      for (final want in const ['RPM', 'SPEED', 'TPS', 'AFR']) {
        final k = l.names.indexWhere((n) => n.startsWith(want));
        if (k >= 0 && l.has(k)) _on.add(k);
      }
      if (_on.isEmpty) {
        for (var k = 0; k < l.names.length && _on.length < 3; k++) {
          if (l.has(k)) _on.add(k);
        }
      }
    }
    if (mounted) {
      setState(() {
        _log = l;
        _loading = false;
      });
    }
  }

  /// ช่วงเวลาที่ดู: รอบที่เลือก หรือทั้ง session
  (int, int) _span(Lap? l) {
    final log = _log!;
    if (l != null) return (l.t0, l.t1);
    return (log.t.isEmpty ? 0 : log.t.first, log.t.isEmpty ? 0 : log.t.last);
  }

  Future<void> _export() async {
    final src = File(widget.s.dataFile);
    if (!await src.exists()) return;
    final name = src.path.split('/').last;
    final tmp = File('${(await getTemporaryDirectory()).path}/$name');
    await src.copy(tmp.path);
    final ok = await Native.saveToDownloads(tmp.path, name, 'text/csv');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ok ? '${tr('บันทึกไว้ที่')} Download/$kDlFolder/$name' : 'บันทึกไม่สำเร็จ')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final log = _log;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('${s.trackName} · ค่ารถรายรอบ'),
        actions: [
          if (log != null) TextButton.icon(onPressed: _export, icon: const Icon(Icons.download), label: const Text('CSV')),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : log == null || log.t.isEmpty
              ? const Center(
                  child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('session นี้ไม่มีบันทึกค่ารถ (บันทึกได้ตั้งแต่เวอร์ชันนี้ขึ้นไป · ต้องต่อรถอยู่ตอนวิ่ง)',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
                ))
              : _body(log),
    );
  }

  Widget _body(LapLog log) {
    final s = widget.s;
    final best = s.best;
    final sel = _sel;
    final (t0, t1) = _span(sel);
    final (a, b) = log.range(t0, t1);
    final cmp = sel != null && best != null && !identical(sel, best) ? best : null;
    final (ca, cb) = cmp == null ? (0, 0) : log.range(cmp.t0, cmp.t1);
    // ค่าที่เคอร์เซอร์ชี้
    int? ci;
    if (_cur != null && b > a) {
      final tt = t0 + (_cur! * (t1 - t0)).round();
      var i = a;
      while (i < b - 1 && log.t[i] < tt) {
        i++;
      }
      ci = i;
    }
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ---- เลือกรอบ
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(label: const Text('ทั้ง session'), selected: sel == null, onSelected: (_) => setState(() => _sel = null)),
            ),
            for (final l in s.laps)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text('L${l.n} ${fmtLap(l.ms)}${identical(l, best) ? ' ★' : ''}'),
                  selected: identical(l, sel),
                  onSelected: (_) => setState(() {
                    _sel = l;
                    _cur = null;
                  }),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        // ---- เลือกค่า
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (var k = 0; k < log.names.length; k++)
            if (log.has(k))
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: Text(log.names[k], style: TextStyle(fontSize: 12, color: _on.contains(k) ? _cols[_on.indexOf(k) % _cols.length] : null)),
                selected: _on.contains(k),
                onSelected: (v) => setState(() => v ? _on.add(k) : _on.remove(k)),
              ),
        ]),
        const SizedBox(height: 8),
        // ---- กราฟ
        Expanded(
          flex: 5,
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              onTapDown: (d) => setState(() => _cur = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0)),
              onHorizontalDragUpdate: (d) => setState(() => _cur = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0)),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF0B0B0B),
                  border: Border.all(color: const Color(0xFF262626)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: CustomPaint(
                  size: Size(box.maxWidth, box.maxHeight),
                  painter: _LapGraph(log: log, on: List.of(_on), a: a, b: b, t0: t0, t1: t1, ca: ca, cb: cb, ct0: cmp?.t0 ?? 0, cur: _cur),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
            cmp == null
                ? 'แตะ / ลากบนกราฟ = ดูค่า ณ จุดนั้น'
                : 'เส้นจาง = รอบดีสุด L${cmp.n} (${fmtLap(cmp.ms)}) · แตะ / ลากบนกราฟ = ดูค่า ณ จุดนั้น',
            style: const TextStyle(fontSize: 11, color: Colors.white54)),
        const SizedBox(height: 6),
        // ---- ตารางสรุป
        Expanded(
          flex: 3,
          child: SingleChildScrollView(
            child: Table(
              columnWidths: const {0: FlexColumnWidth(2.4), 1: FlexColumnWidth(1), 2: FlexColumnWidth(1), 3: FlexColumnWidth(1), 4: FlexColumnWidth(1)},
              children: [
                TableRow(
                  decoration: const BoxDecoration(color: Color(0xFF1A1A1A)),
                  children: [
                    for (final h in ['ค่า', ci == null ? 'ตอนนี้' : '@ ${((log.t[ci] - t0) / 1000).toStringAsFixed(1)} s', 'ต่ำสุด', 'เฉลี่ย', 'สูงสุด'])
                      Padding(padding: const EdgeInsets.all(4), child: Text(h, style: const TextStyle(fontSize: 12, color: Colors.white54))),
                  ],
                ),
                for (var k = 0; k < log.names.length; k++)
                  if (log.has(k)) _row(log, k, a, b, ci),
              ],
            ),
          ),
        ),
      ]),
    );
  }

  TableRow _row(LapLog log, int k, int a, int b, int? ci) {
    double? lo, hi;
    var sum = 0.0, n = 0;
    for (var i = a; i < b; i++) {
      final v = log.rows[i][k];
      if (v == null) continue;
      lo = lo == null ? v : math.min(lo, v);
      hi = hi == null ? v : math.max(hi, v);
      sum += v;
      n++;
    }
    final dec = log.names[k].startsWith('AFR') || log.names[k].startsWith('BOOST') || log.names[k].startsWith('VOLT') ? 2 : 1;
    String f(double? v) => v == null ? '-' : v.toStringAsFixed(v.abs() >= 100 ? 0 : dec);
    final on = _on.indexOf(k);
    final col = on >= 0 ? _cols[on % _cols.length] : Colors.white;
    return TableRow(children: [
      Padding(padding: const EdgeInsets.all(4), child: Text(log.names[k], style: TextStyle(fontSize: 13, color: col))),
      for (final v in [ci == null ? null : log.rows[ci][k], lo, n == 0 ? null : sum / n, hi])
        Padding(padding: const EdgeInsets.all(4), child: Text(f(v), style: TextStyle(fontSize: 13, color: col))),
    ]);
  }
}

class _LapGraph extends CustomPainter {
  _LapGraph({required this.log, required this.on, required this.a, required this.b, required this.t0, required this.t1,
      required this.ca, required this.cb, required this.ct0, this.cur});
  final LapLog log;
  final List<int> on;
  final int a, b, t0, t1, ca, cb, ct0;
  final double? cur;

  @override
  void paint(Canvas c, Size sz) {
    final grid = Paint()..color = const Color(0xFF1E1E1E);
    for (var i = 1; i < 4; i++) {
      c.drawLine(Offset(0, sz.height * i / 4), Offset(sz.width, sz.height * i / 4), grid);
    }
    final span = math.max(1, t1 - t0);
    for (var j = 0; j < on.length; j++) {
      final k = on[j];
      final col = _cols[j % _cols.length];
      // สเกลของค่านี้: รวมรอบที่ดู + รอบเทียบ
      double? lo, hi;
      void scan(int x, int y) {
        for (var i = x; i < y; i++) {
          final v = log.rows[i][k];
          if (v == null) continue;
          lo = lo == null ? v : math.min(lo!, v);
          hi = hi == null ? v : math.max(hi!, v);
        }
      }
      scan(a, b);
      scan(ca, cb);
      if (lo == null) continue;
      if (hi! - lo! < 1e-6) {
        hi = hi! + 1;
        lo = lo! - 1;
      }
      double y(double v) => sz.height - 6 - (v - lo!) / (hi! - lo!) * (sz.height - 12);
      Path line(int x0, int x1, int base) {
        final p = Path();
        var first = true;
        for (var i = x0; i < x1; i++) {
          final v = log.rows[i][k];
          if (v == null) continue;
          final x = (log.t[i] - base) / span * sz.width;
          if (first) {
            p.moveTo(x, y(v));
            first = false;
          } else {
            p.lineTo(x, y(v));
          }
        }
        return p;
      }
      if (cb > ca) {
        c.drawPath(line(ca, cb, ct0), Paint()
          ..color = col.withValues(alpha: 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4);
      }
      c.drawPath(line(a, b, t0), Paint()
        ..color = col
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
      // ป้ายต่ำสุด/สูงสุด
      final tp = TextPainter(
          text: TextSpan(text: '${log.names[k]}  ${lo!.toStringAsFixed(1)}–${hi!.toStringAsFixed(1)}', style: TextStyle(fontSize: 11, color: col)),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(c, Offset(6, 4 + j * 14.0));
    }
    // แกนเวลา
    final secs = span / 1000;
    final step = secs > 120 ? 30 : (secs > 40 ? 10 : 5);
    for (var s = step; s < secs; s += step) {
      final x = s * 1000 / span * sz.width;
      c.drawLine(Offset(x, 0), Offset(x, sz.height), grid);
      final tp = TextPainter(text: TextSpan(text: '${s}s', style: const TextStyle(fontSize: 10, color: Colors.white38)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset(x + 2, sz.height - 14));
    }
    if (cur != null) {
      final x = cur! * sz.width;
      c.drawLine(Offset(x, 0), Offset(x, sz.height), Paint()
        ..color = const Color(0xFFFFE14D)
        ..strokeWidth = 1.2);
    }
  }

  @override
  bool shouldRepaint(covariant _LapGraph o) => true;
}
