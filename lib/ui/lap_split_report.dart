// lap_split_report.dart — Split report (ตัดเวลาตามโค้ง แบบ AiM Race Studio)
//  แบ่งรอบเป็นช่วงอัตโนมัติจากโค้งในรอบอ้างอิง (GPS) แล้วเทียบเวลาทุกรอบทีละช่วง
//  ตาราง: เวลารอบ + เวลาแต่ละช่วง · ดีสุดของช่วง = เขียว · ช้าสุด = แดง · รอบดีสุด = พื้นเหลือง
//  สรุปล่าง: เฉลี่ย · มัธยฐาน · ดีสุดตามทฤษฎี · ช้าสุด · ส่วนเบี่ยงเบน
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;

import '../data/lap_compose.dart';
import '../data/laptimer.dart' show fmtLap;
import '../i18n.dart';
import 'ui_theme.dart';

enum SplitMode { corners, equal10, sectors }

class SplitResult {
  SplitResult(this.bounds, this.corners, this.trace);
  /// จุดแบ่ง (ระยะ m บนรอบอ้างอิง) ไม่รวม 0 / ปลายรอบ
  final List<double> bounds;
  /// ตำแหน่งยอดโค้ง (ระยะ m) — ใช้เขียนเลขบนแผนที่
  final List<double> corners;
  /// เส้นทางรอบอ้างอิง (x, y เมตร) ทุก 5 m
  final List<Offset> trace;
}

/// หาโค้งจากเส้นทางรอบอ้างอิง → จุดแบ่งช่วง (กลางทางตรงระหว่างโค้ง)
SplitResult splitByCorners(LcLap ref, {double sens = 1}) {
  const step = 5.0;
  final pts = <Offset>[];
  (double, double)? p0;
  for (var x = 0.0; x <= ref.dist; x += step) {
    final p = ref.latLon(x, true);
    if (p == null) {
      pts.add(pts.isEmpty ? Offset.zero : pts.last);
      continue;
    }
    p0 ??= p;
    final kx = math.cos(p0.$1 * math.pi / 180) * 111320.0;
    pts.add(Offset((p.$2 - p0.$2) * kx, (p.$1 - p0.$1) * 110540.0));
  }
  final n = pts.length;
  if (n < 20) return SplitResult(const [], const [], pts);
  // ทิศ (องศา) จากจุดห่าง ±10 m · ต่อเนื่อง (ไม่กระโดด 360)
  final hdg = List<double>.filled(n, 0);
  double? prev;
  for (var i = 0; i < n; i++) {
    final a = pts[math.max(0, i - 2)], b = pts[math.min(n - 1, i + 2)];
    var h = math.atan2(b.dx - a.dx, b.dy - a.dy) * 180 / math.pi;
    if (prev != null) {
      while (h - prev > 180) {
        h -= 360;
      }
      while (h - prev < -180) {
        h += 360;
      }
    }
    hdg[i] = h;
    prev = h;
  }
  // ความโค้ง (องศา / เมตร) เกลี่ย ±15 m
  final cv = List<double>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    final a = math.max(0, i - 3), b = math.min(n - 1, i + 3);
    cv[i] = b == a ? 0 : (hdg[b] - hdg[a]) / ((b - a) * step);
  }
  // ช่วงที่เป็นโค้ง: |ความโค้ง| เกินเกณฑ์ และเลี้ยวรวม ≥ 25°
  final thr = 0.45 / sens;
  final runs = <(int, int, int)>[]; // (เริ่ม, จบ, ยอดโค้ง)
  var i = 0;
  while (i < n) {
    if (cv[i].abs() < thr) {
      i++;
      continue;
    }
    final sg = cv[i].sign;
    var j = i, apex = i;
    while (j + 1 < n && cv[j + 1].abs() >= thr * 0.6 && cv[j + 1].sign == sg) {
      j++;
      if (cv[j].abs() > cv[apex].abs()) apex = j;
    }
    final turn = (hdg[j] - hdg[i]).abs() + thr * 6 * step;
    if (turn >= 25 && j - i >= 1) {
      // โค้งทิศเดียวกันที่ห่างกันน้อยกว่า 40 m = โค้งเดียวกัน
      if (runs.isNotEmpty && (i - runs.last.$2) * step < 40 && cv[runs.last.$3].sign == sg) {
        final l = runs.removeLast();
        runs.add((l.$1, j, cv[apex].abs() > cv[l.$3].abs() ? apex : l.$3));
      } else {
        runs.add((i, j, apex));
      }
    }
    i = j + 1;
  }
  final bounds = <double>[];
  for (var k = 0; k + 1 < runs.length; k++) {
    bounds.add((runs[k].$2 + runs[k + 1].$1) / 2 * step);
  }
  return SplitResult(bounds, [for (final r in runs) r.$3 * step], pts);
}

/// แผงตาราง Split report
class SplitReport extends StatefulWidget {
  const SplitReport({super.key, required this.ref, required this.laps, required this.ticked, required this.colorOf, this.best});
  final LcLap ref;
  final List<LcLap> laps; // ทุกรอบในไฟล์ที่เปิด
  final List<LcLap> ticked; // รอบที่ติ๊กทางซ้าย (ค่าเริ่มต้นโชว์เฉพาะพวกนี้)
  final Color? Function(LcLap) colorOf; // สีของรอบที่ติ๊กอยู่ (null = ไม่ได้ติ๊ก)
  final LcLap? best;

  @override
  State<SplitReport> createState() => _SplitReportState();
}

class _SplitReportState extends State<SplitReport> {
  SplitMode _mode = SplitMode.corners;
  bool _all = false; // false = เฉพาะรอบที่ติ๊กทางซ้าย · true = ทุกรอบในไฟล์
  double _sens = 1;
  int? _hiSeg;

  String _f(double ms) => fmtLap(ms.round());
  String _fs(double ms) {
    final s = ms / 1000;
    return s >= 60 ? fmtLap(ms.round()) : s.toStringAsFixed(3);
  }

  @override
  Widget build(BuildContext context) {
    final ref = widget.ref;
    final gps = ref.hasGps;
    var mode = _mode;
    if (!gps && mode != SplitMode.sectors) mode = SplitMode.sectors;
    // ---- จุดแบ่ง (ระยะบนรอบอ้างอิง) ----
    SplitResult? sr;
    List<double> bounds;
    switch (mode) {
      case SplitMode.corners:
        sr = splitByCorners(ref, sens: _sens);
        bounds = sr.bounds;
      case SplitMode.equal10:
        sr = splitByCorners(ref, sens: _sens);
        bounds = [for (var k = 1; k < 10; k++) ref.dist * k / 10];
      case SplitMode.sectors:
        bounds = ref.sectorD;
    }
    final src = _all ? widget.laps : [for (final l in widget.laps) if (widget.ticked.contains(l)) l];
    final laps = [for (final l in src) if (mode == SplitMode.sectors ? (l.sectors?.length ?? 0) >= 2 : l.hasGps) l];
    final nSeg = mode == SplitMode.sectors ? (ref.sectors?.length ?? 0) : bounds.length + 1;

    // ---- เวลาแต่ละช่วงของทุกรอบ (ms · รวมกัน = เวลารอบ) ----
    final rows = <(LcLap, List<double>)>[];
    for (final l in laps) {
      if (mode == SplitMode.sectors) {
        final sc = l.sectors!;
        if (sc.length != nSeg) continue;
        rows.add((l, [for (final x in sc) x.toDouble()]));
        continue;
      }
      final k = l.dist / math.max(1, ref.dist); // ระยะของรอบนี้ / รอบอ้างอิง
      final tb = <double>[0, for (final b in bounds) l.tAtD(b * k), l.t.isEmpty ? 0 : l.t.last];
      final raw = [for (var s = 0; s + 1 < tb.length; s++) math.max(0.0, tb[s + 1] - tb[s])];
      final tot = raw.fold(0.0, (a, b) => a + b);
      final sc = tot <= 0 ? 0.0 : l.ms / tot; // วินาที → ms และปรับให้รวมแล้วเท่ากับเวลารอบจริง
      rows.add((l, [for (final r in raw) r * sc]));
    }
    if (rows.isEmpty || nSeg < 1) {
      return Center(
          child: Text(
              gps ? 'ไม่มีรอบที่ใช้ได้' : 'รอบนี้ไม่มี GPS — แบ่งตามโค้งไม่ได้ (ใช้ sector ที่ตั้งในรถ ถ้ามี)',
              style: TextStyle(color: Ui.text3)));
    }
    // ---- สถิติต่อช่วง ----
    List<double> col(int s) => [for (final r in rows) r.$2[s]];
    double mean(List<double> a) => a.reduce((x, y) => x + y) / a.length;
    double med(List<double> a) {
      final b = [...a]..sort();
      return b.length.isOdd ? b[b.length ~/ 2] : (b[b.length ~/ 2 - 1] + b[b.length ~/ 2]) / 2;
    }

    double sd(List<double> a) {
      final m = mean(a);
      return math.sqrt(a.map((x) => (x - m) * (x - m)).reduce((x, y) => x + y) / a.length);
    }

    final lapT = [for (final r in rows) r.$1.ms.toDouble()];
    final bestS = [for (var s = 0; s < nSeg; s++) col(s).reduce(math.min)];
    final worstS = [for (var s = 0; s < nSeg; s++) col(s).reduce(math.max)];
    final bestLap = rows.map((r) => r.$1).reduce((a, b) => a.ms <= b.ms ? a : b);
    final theo = bestS.fold(0.0, (a, b) => a + b);

    const cw = 74.0, lw = 215.0;
    final hiC = Ui.accent;
    Widget cell(String s, {Color? c, bool bold = false, double w = cw, Color? bg, TextAlign al = TextAlign.right}) => Container(
          width: w,
          height: 22,
          alignment: al == TextAlign.right ? Alignment.centerRight : Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          color: bg,
          child: Text(s,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: TextStyle(fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()], color: c ?? Ui.text, fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
        );
    Color? segBg(int s) => _hiSeg == s ? hiC.withValues(alpha: 0.16) : null;

    final head = Row(children: [
      cell(tr('รอบ / เวลารอบ'), w: lw, c: Ui.text2, al: TextAlign.left),
      for (var s = 0; s < nSeg; s++)
        InkWell(
          onTap: () => setState(() => _hiSeg = _hiSeg == s ? null : s),
          child: Container(
            width: cw,
            height: 24,
            alignment: Alignment.center,
            margin: const EdgeInsets.only(bottom: 2),
            decoration: BoxDecoration(
              color: _hiSeg == s ? hiC : Ui.panel,
              border: Border.all(color: Ui.border),
            ),
            child: Text('${s + 1}', style: TextStyle(fontWeight: FontWeight.w900, color: _hiSeg == s ? Colors.black : Ui.text)),
          ),
        ),
    ]);

    final body = <Widget>[
      for (final r in rows)
        Builder(builder: (_) {
          final l = r.$1;
          final isBest = identical(l, bestLap);
          final lc = widget.colorOf(l);
          return Container(
            color: isBest ? const Color(0xFFF4D03F).withValues(alpha: 0.18) : null,
            child: Row(children: [
              SizedBox(
                width: lw,
                child: Row(children: [
                  Container(width: 4, height: 18, color: lc ?? Colors.transparent),
                  Expanded(
                      child: cell('L${l.n} · ${_f(l.ms.toDouble())}${l.file.tag > 0 ? '  #${l.file.tag}' : ''}',
                          w: lw - 4, al: TextAlign.left, bold: isBest, c: isBest ? const Color(0xFF7CE3A0) : Ui.text)),
                ]),
              ),
              for (var s = 0; s < nSeg; s++)
                cell(_fs(r.$2[s]),
                    bg: segBg(s),
                    bold: r.$2[s] == bestS[s],
                    c: r.$2[s] == bestS[s]
                        ? const Color(0xFF3CE07A)
                        : r.$2[s] == worstS[s] && rows.length > 2
                            ? const Color(0xFFFF6B6B)
                            : Ui.text),
            ]),
          );
        }),
      Divider(height: 8, color: Ui.border),
      for (final (name, vals, lap, c) in [
        (tr('เฉลี่ย'), [for (var s = 0; s < nSeg; s++) mean(col(s))], mean(lapT), Ui.text2),
        (tr('มัธยฐาน'), [for (var s = 0; s < nSeg; s++) med(col(s))], med(lapT), Ui.text2),
        (tr('ดีสุดตามทฤษฎี'), bestS, theo, const Color(0xFF3CE07A)),
        (tr('ช้าสุด'), worstS, lapT.reduce(math.max), const Color(0xFFFF6B6B)),
        (tr('ส่วนเบี่ยงเบน'), [for (var s = 0; s < nSeg; s++) sd(col(s))], sd(lapT), Ui.text3),
      ])
        Row(children: [
          cell('$name · ${_f(lap)}', w: lw, al: TextAlign.left, c: c, bold: true),
          for (var s = 0; s < nSeg; s++) cell(_fs(vals[s]), c: c, bg: segBg(s)),
        ]),
    ];

    final ctrl = Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 4, children: [
      Text(tr('แบ่งช่วงตาม'), style: TextStyle(color: Ui.text2)),
      SegmentedButton<SplitMode>(
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: [
          ButtonSegment(value: SplitMode.corners, label: Text(tr('โค้ง (อัตโนมัติ)')), enabled: gps),
          ButtonSegment(value: SplitMode.equal10, label: Text(tr('10 ช่วงเท่ากัน')), enabled: gps),
          ButtonSegment(value: SplitMode.sectors, label: const Text('Sector'), enabled: (ref.sectors?.length ?? 0) >= 2),
        ],
        selected: {mode},
        onSelectionChanged: (v) => setState(() => _mode = v.first),
      ),
      if (mode == SplitMode.corners) ...[
        Text(tr('ความไวหาโค้ง'), style: TextStyle(color: Ui.text2)),
        SizedBox(
          width: 140,
          child: Slider(value: _sens, min: 0.5, max: 2, divisions: 6, label: _sens.toStringAsFixed(2), onChanged: (v) => setState(() => _sens = v)),
        ),
      ],
      FilterChip(
        label: Text(_all ? tr('ทุกรอบในไฟล์') : tr('เฉพาะรอบที่ติ๊ก')),
        tooltip: tr('ปิด = โชว์เฉพาะรอบที่ติ๊กทางซ้าย · เปิด = ทุกรอบในไฟล์ที่เปิด'),
        selected: _all,
        onSelected: (v) => setState(() => _all = v),
      ),
      Text('${tr('รอบอ้างอิง')} L${ref.n} · $nSeg ${tr('ช่วง')} · ${rows.length} lap · ${tr('ดีสุดตามทฤษฎี')} ${_f(theo)}',
          style: TextStyle(color: Ui.text3, fontSize: 12)),
    ]);

    return Container(
      color: const Color(0xFF111315),
      padding: const EdgeInsets.all(8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ctrl,
        const SizedBox(height: 6),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Scrollbar(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: lw + nSeg * cw,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      head,
                      Expanded(child: ListView(children: body)),
                    ]),
                  ),
                ),
              ),
            ),
            if (sr != null && sr.trace.length > 10)
              SizedBox(
                width: 260,
                child: Column(children: [
                  Expanded(
                    child: CustomPaint(
                      painter: _SegMap(sr.trace, mode == SplitMode.corners ? bounds : bounds, ref.dist, _hiSeg, mode == SplitMode.corners ? sr.corners : const []),
                      size: Size.infinite,
                    ),
                  ),
                  Text(tr('คลิกเลขช่วงด้านบน = ไฮไลต์บนแผนที่'), style: TextStyle(fontSize: 11, color: Ui.text3)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// แผนที่ย่อ: เส้นทางรอบอ้างอิง สีสลับตามช่วง + เลขช่วง
class _SegMap extends CustomPainter {
  _SegMap(this.pts, this.bounds, this.dist, this.hi, this.corners);
  final List<Offset> pts;
  final List<double> bounds, corners;
  final double dist;
  final int? hi;
  static const _cols = [Color(0xFF2EC4B6), Color(0xFFF08A24), Color(0xFF8E7CF0), Color(0xFFE5383B), Color(0xFF8BD346), Color(0xFF4AA3FF)];

  @override
  void paint(Canvas c, Size sz) {
    if (pts.length < 2) return;
    var r = Rect.fromPoints(pts.first, pts.first);
    for (final p in pts) {
      r = r.expandToInclude(Rect.fromCenter(center: p, width: 0.1, height: 0.1));
    }
    final s = math.min((sz.width - 30) / math.max(1, r.width), (sz.height - 30) / math.max(1, r.height));
    Offset tx(Offset p) => Offset(sz.width / 2 + (p.dx - r.center.dx) * s, sz.height / 2 - (p.dy - r.center.dy) * s);
    int segOf(double x) {
      var k = 0;
      while (k < bounds.length && x >= bounds[k]) {
        k++;
      }
      return k;
    }

    for (var i = 1; i < pts.length; i++) {
      final g = segOf(i * 5.0);
      final col = _cols[g % _cols.length];
      c.drawLine(
          tx(pts[i - 1]),
          tx(pts[i]),
          Paint()
            ..color = hi == null || hi == g ? col : col.withValues(alpha: 0.25)
            ..strokeWidth = hi == g ? 5 : 3
            ..strokeCap = StrokeCap.round);
    }
    // เส้นสตาร์ต
    c.drawCircle(tx(pts.first), 5, Paint()..color = Colors.white);
    // เลขช่วง ตรงกลางของแต่ละช่วง
    final edges = [0.0, ...bounds, dist];
    for (var g = 0; g + 1 < edges.length; g++) {
      final mid = ((edges[g] + edges[g + 1]) / 2 / 5).round().clamp(0, pts.length - 1);
      final tp = TextPainter(
          text: TextSpan(text: '${g + 1}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: hi == g ? Colors.black : Colors.white)),
          textDirection: TextDirection.ltr)
        ..layout();
      final p = tx(pts[mid]);
      c.drawCircle(p, 9, Paint()..color = hi == g ? const Color(0xFFF4D03F) : Colors.black87);
      tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _SegMap o) => true;
}
