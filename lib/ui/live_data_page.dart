import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/hub.dart';
import '../data/services.dart';
import '../settings.dart';
import 'metric_colors.dart';

/// หน้า Live data (Windows) — รายการค่าทางซ้าย: Pin = โชว์เป็นช่องตัวเลขใหญ่ · ✓ = โชว์ในตาราง Value / Min / Avg / Max
class LiveDataPage extends StatefulWidget {
  const LiveDataPage({super.key, required this.hub});
  final DataHub hub;

  @override
  State<LiveDataPage> createState() => _LiveDataPageState();
}

class _Stat {
  double lo = double.infinity, hi = -double.infinity, sum = 0;
  int n = 0;
  void add(double v) {
    lo = math.min(lo, v);
    hi = math.max(hi, v);
    sum += v;
    n++;
  }
}

class _LiveDataPageState extends State<LiveDataPage> {
  Timer? _t;
  final Map<int, _Stat> _st = {};

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  double? _v(int i) {
    final h = widget.hub;
    if (h.state != LinkState.connected) return null;
    final x = kGMetrics[i].get(h.data, h.settings);
    return x == null || x.isNaN ? null : x;
  }

  void _tick() {
    for (var i = 0; i < kGMetrics.length; i++) {
      final x = _v(i);
      if (x != null) (_st[i] ??= _Stat()).add(x);
    }
    if (mounted) setState(() {});
  }

  /// สีตัวหนังสือ/ตัวเลข: ขาวล้วน หรือสีประจำค่า
  Color _tc(int i, AppSettings s) => s.liveWhite ? Colors.white : metricColor(i, s);

  /// กราฟย่อ: ค่าที่ติ๊ก "กราฟ" · แต่ละเส้นสเกลของตัวเอง · ย้อนหลังตามวินาทีที่เลือก
  Widget _graph(AppSettings s) {
    final ix = [
      for (final n in s.liveGraph)
        if (kGMetrics.indexWhere((m) => m.name == n) case final i when i >= 0) i,
    ];
    return Container(
      decoration: BoxDecoration(color: const Color(0xFF151515), border: Border.all(color: const Color(0xFF2A2A2A))),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Wrap(spacing: 14, runSpacing: 2, children: [
              for (final i in ix)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 10, height: 3, color: metricColor(i, s)),
                  const SizedBox(width: 5),
                  Text('${_name(i)} ${_f(_v(i), i)}', style: TextStyle(fontSize: 12, color: _tc(i, s))),
                ]),
            ]),
          ),
          DropdownButton<int>(
            value: const [10, 30, 60, 120].contains(s.liveGraphSec) ? s.liveGraphSec : 30,
            isDense: true,
            underline: const SizedBox(),
            items: [for (final x in const [10, 30, 60, 120]) DropdownMenuItem(value: x, child: Text('$x วิ'))],
            onChanged: (v) => s.liveGraphSec = v ?? 30,
          ),
        ]),
        const SizedBox(height: 4),
        SizedBox(
          height: 150,
          child: CustomPaint(
            painter: _MiniGraph(
              lines: [for (final i in ix) (widget.hub.history.v[i], metricColor(i, s))],
              n: s.liveGraphSec * History.hz,
            ),
          ),
        ),
      ]),
    );
  }

  String _name(int i) => gInfo(kGMetrics[i], widget.hub.settings).$1;
  String _unit(int i) => gInfo(kGMetrics[i], widget.hub.settings).$2;
  String _f(double? v, int i) => v == null || !v.isFinite ? '-' : v.toStringAsFixed(kGMetrics[i].dec);

  @override
  Widget build(BuildContext context) {
    final s = widget.hub.settings;
    final pins = s.livePins, rows = s.liveRows;
    final all = [
      for (var i = 0; i < kGMetrics.length; i++)
        if (kGMetrics[i].custom == null || s.customPid(kGMetrics[i].custom!).valid) i,
    ];
    final conn = widget.hub.state == LinkState.connected;
    return Container(
      color: const Color(0xFF1B1B1B),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ---- เลือกค่า
        SizedBox(
          width: 300,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              color: const Color(0xFF242424),
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: const Row(children: [
                SizedBox(width: 36, child: Text('Pin', style: TextStyle(fontSize: 12, color: Colors.white60))),
                SizedBox(width: 36, child: Text('✓', style: TextStyle(fontSize: 12, color: Colors.white60))),
                SizedBox(width: 36, child: Text('กราฟ', style: TextStyle(fontSize: 11, color: Colors.white60))),
                Text('Parameter', style: TextStyle(fontSize: 12, color: Colors.white60)),
              ]),
            ),
            Expanded(
              child: ListView(children: [
                for (final i in all)
                  Container(
                    height: 30,
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFF2A2A2A)))),
                    child: Row(children: [
                      SizedBox(
                        width: 36,
                        child: Checkbox(
                          visualDensity: VisualDensity.compact,
                          value: pins.contains(kGMetrics[i].name),
                          onChanged: (v) => s.setLive(kGMetrics[i].name, pin: v == true),
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: Checkbox(
                          visualDensity: VisualDensity.compact,
                          value: rows.contains(kGMetrics[i].name),
                          onChanged: (v) => s.setLive(kGMetrics[i].name, row: v == true),
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: Checkbox(
                          visualDensity: VisualDensity.compact,
                          value: s.liveGraph.contains(kGMetrics[i].name),
                          onChanged: (v) => s.setLiveGraph(kGMetrics[i].name, v == true),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onSecondaryTap: () => pickMetricColor(context, i, s, _name(i)),
                          onLongPress: () => pickMetricColor(context, i, s, _name(i)),
                          child: Row(children: [
                            InkWell(
                              onTap: () => pickMetricColor(context, i, s, _name(i)),
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(color: metricColor(i, s), shape: BoxShape.circle, border: Border.all(color: Colors.white30)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_name(i), style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
                          ]),
                        ),
                      ),
                    ]),
                  ),
              ]),
            ),
          ]),
        ),
        const VerticalDivider(width: 1, color: Color(0xFF333333)),
        // ---- ช่องใหญ่ + ตาราง
        Expanded(
          child: ListView(padding: const EdgeInsets.all(10), children: [
            Row(children: [
              Text(conn ? 'Live Data' : 'Live Data · ยังไม่ได้ต่อรถ',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white70)),
              const Spacer(),
              PopupMenuButton<int>(
                tooltip: tr('สีตัวเลข'),
                icon: const Icon(Icons.palette_outlined, color: Colors.white70),
                itemBuilder: (_) => [
                  CheckedPopupMenuItem(value: 1, checked: s.liveWhite, child: const Text('ตัวเลขสีขาวล้วน')),
                  const PopupMenuItem(value: 2, child: Text('คืนค่าสีเริ่มต้น (ทุกค่า)')),
                ],
                onSelected: (v) {
                  if (v == 1) s.liveWhite = !s.liveWhite;
                  if (v == 2) {
                    s.liveWhite = false;
                    s.resetLogColors();
                  }
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('รีเซ็ต Min / Max'),
                onPressed: () => setState(_st.clear),
              ),
              const SizedBox(width: 90), // เว้นที่ให้ป้าย MENU มุมขวาบน
            ]),
            const SizedBox(height: 6),
            if (pins.isNotEmpty)
              LayoutBuilder(builder: (context, box) {
                final cols = math.max(1, (box.maxWidth / 260).floor());
                final w = (box.maxWidth - (cols - 1) * 8) / cols;
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final n in pins)
                    if (kGMetrics.indexWhere((m) => m.name == n) case final i when i >= 0)
                      GestureDetector(
                        onSecondaryTap: () => pickMetricColor(context, i, s, _name(i)),
                        onLongPress: () => pickMetricColor(context, i, s, _name(i)),
                        child: Container(
                        width: w,
                        height: 140,
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF242424),
                          border: Border(left: BorderSide(color: _tc(i, s), width: 4)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_name(i), style: TextStyle(fontSize: 13, color: _tc(i, s), fontWeight: FontWeight.w700)),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                child: Text(_f(_v(i), i),
                                    style: TextStyle(fontSize: 52, fontWeight: FontWeight.w900, fontFamily: 'monospace', color: _tc(i, s))),
                              ),
                            ),
                          ),
                          Row(children: [
                            Text(_unit(i), style: const TextStyle(fontSize: 12, color: Colors.white54)),
                            const Spacer(),
                            Text('▼ ${_f(_st[i]?.lo, i)}  ▲ ${_f(_st[i]?.hi, i)}',
                                style: const TextStyle(fontSize: 11.5, color: Colors.white54)),
                          ]),
                        ]),
                      ),
                      ),
                ]);
              }),
            const SizedBox(height: 12),
            if (s.liveGraph.isNotEmpty) ...[
              _graph(s),
              const SizedBox(height: 12),
            ],
            if (rows.isNotEmpty)
              Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Table(
                    columnWidths: const {0: FlexColumnWidth(2.2), 1: FlexColumnWidth(1.2), 2: FlexColumnWidth(1), 3: FlexColumnWidth(1), 4: FlexColumnWidth(1)},
                    children: [
                      TableRow(
                        decoration: const BoxDecoration(color: Color(0xFF242424)),
                        children: [
                          for (final h in const ['Parameter', 'Value', 'Min', 'Avg', 'Max'])
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              child: Text(h, style: const TextStyle(fontSize: 12.5, color: Colors.white60)),
                            ),
                        ],
                      ),
                      for (final (k, n) in rows.indexed)
                        if (kGMetrics.indexWhere((m) => m.name == n) case final i when i >= 0)
                          TableRow(
                            decoration: BoxDecoration(color: k.isEven ? const Color(0xFF1E1E1E) : const Color(0xFF222222)),
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                child: Row(children: [
                                  Container(width: 8, height: 8, decoration: BoxDecoration(color: metricColor(i, s), shape: BoxShape.circle)),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text('${_name(i)}${_unit(i).isEmpty ? '' : ' (${_unit(i)})'}',
                                        style: TextStyle(fontSize: 13, color: _tc(i, s))),
                                  ),
                                ]),
                              ),
                              for (final t in [
                                _f(_v(i), i),
                                _f(_st[i]?.lo, i),
                                _st[i] == null ? '-' : _f(_st[i]!.sum / _st[i]!.n, i),
                                _f(_st[i]?.hi, i),
                              ])
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                  child: Text(t, style: TextStyle(fontSize: 13, color: _tc(i, s))),
                                ),
                            ],
                          ),
                    ],
                  ),
                ),
              ),
            if (pins.isEmpty && rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('ติ๊ก Pin = ช่องตัวเลขใหญ่ · ติ๊ก ✓ = แสดงในตาราง (ทางซ้าย)', style: TextStyle(color: Colors.white54)),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _MiniGraph extends CustomPainter {
  _MiniGraph({required this.lines, required this.n});
  final List<(List<double>, Color)> lines;
  final int n;

  @override
  void paint(Canvas c, Size size) {
    final grid = Paint()..color = const Color(0xFF262626);
    for (var k = 1; k < 4; k++) {
      final y = size.height * k / 4;
      c.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (var k = 1; k < 6; k++) {
      final x = size.width * k / 6;
      c.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (final (v, col) in lines) {
      if (v.isEmpty) continue;
      final i0 = math.max(0, v.length - n);
      var lo = double.infinity, hi = -double.infinity;
      for (var i = i0; i < v.length; i++) {
        final x = v[i];
        if (x.isNaN) continue;
        lo = math.min(lo, x);
        hi = math.max(hi, x);
      }
      if (!lo.isFinite) continue;
      if (hi - lo < 1e-6) {
        hi += 0.5;
        lo -= 0.5;
      }
      final pad = (hi - lo) * 0.08;
      lo -= pad;
      hi += pad;
      final p = Path();
      var pen = false;
      for (var i = i0; i < v.length; i++) {
        final x = v[i];
        if (x.isNaN) {
          pen = false;
          continue;
        }
        // ขวาสุด = ตอนนี้ · ช่วงที่ยังไม่มีข้อมูลเว้นว่างทางซ้าย
        final px = size.width * (1 - (v.length - 1 - i) / math.max(1, n - 1));
        final py = size.height * (1 - (x - lo) / (hi - lo));
        pen ? p.lineTo(px, py) : p.moveTo(px, py);
        pen = true;
      }
      c.drawPath(
          p,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6);
    }
  }

  @override
  bool shouldRepaint(_MiniGraph o) => true;
}
