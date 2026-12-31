import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/hub.dart';
import '../data/services.dart';
import '../data/skin.dart';
import '../data/skin_build.dart' show niceScale;
export '../data/skin_build.dart' show niceScale;
import '../settings.dart';
import 'live.dart';

/// ======================================================================
///  ช่องที่กดค้างเปลี่ยนค่าได้ในหน้าสกิน
///  skin.json: "slots": [{x, y, w, h, metric, label, unit, min, max, major, sub, div, dec}]
///  ของในสกินที่มี "slot": n จะใช้ค่า / ช่วง / ชื่อ / หน่วย ของช่องนั้น
///  ชนิดเพิ่ม: label (ชื่อค่า) · unit (หน่วย) · scale (ขีด + ตัวเลขรอบหน้าปัด)
/// ======================================================================

double _n(Map<String, dynamic> m, String k, double def) => (m[k] as num?)?.toDouble() ?? def;

/// ช่องหนึ่งช่องหลังรวมค่าที่ผู้ใช้เลือกแล้ว
class SkinSlot {
  SkinSlot._(this.label, this.unit, this.lo, this.hi, this.major, this.sub, this.div, this.dec, this.metric, this.pick, {this.own = false});
  final String label, unit;
  final double lo, hi, major, div;
  final int sub, dec;

  /// ค่าที่มากับสกิน (ชื่อใน kSkinMetrics) — ใช้เมื่อผู้ใช้ไม่ได้เลือกเอง
  final String metric;
  final GMetric? pick;

  /// ค่าที่ตั้งมากับสกินเอง (ไม่ใช่กดค้างเปลี่ยน) → เก็บช่วงสีแดง / เตือนของสกินไว้
  final bool own;
  final Smooth _sm = Smooth();
  double? _v;

  static SkinSlot of(Map<String, dynamic> j, AppSettings s, String page, int i) {
    final own = '${j['pick'] ?? ''}', cur = s.pageSlot(page, i);
    final id = cur.isEmpty ? own : cur;
    if (id.startsWith('m:')) {
      for (final m in kGMetrics) {
        if (m.name != id.substring(2)) continue;
        // ค่ากล่องแต่ง / เทอร์โบ ที่ยังไม่ส่งมา = โชว์ -- รอไว้ · Custom / Honda ที่ถูกลบไปแล้ว = กลับค่าเดิมของสกิน
        if ((m.custom != null || m.honda != null) && !metricOn(m, s)) continue;
        final (lab, unit, a, b) = gInfo(m, s);
        final mine = id == own;
        // ช่วงที่ตั้งเองในหน้าจัดวาง (ให้ตรงกับเลขในรูป) ใช้ได้เฉพาะค่าที่มากับสกิน
        final fix = mine && j['fix'] == true && j['min'] is num && j['max'] is num;
        final (lo, hi, st) = fix ? (_n(j, 'min', a), _n(j, 'max', b), _n(j, 'major', 10)) : niceScale(a, b);
        final div = hi.abs() >= 3000 ? 1000.0 : 1.0;
        // ขีดย่อยให้ลงตัว: ห่างช่องละ 2 / 20 → 4 ช่องย่อย · อื่น ๆ 5
        final lead = st / math.pow(10, (math.log(st) / math.ln10 + 1e-9).floor());
        return SkinSlot._(mine && j['label'] is String ? j['label'] as String : div > 1 && !mine ? '$lab\nx1000' : lab, unit, lo, hi, st, (lead - 2).abs() < 0.01 ? 4 : 5, div, gDec(m, s), '', m, own: mine);
      }
    }
    final k = (j['metric'] as String?) ?? 'rpm';
    final info = kSkinMetrics[k];
    final lo = _n(j, 'min', info?.$4 ?? 0), hi = _n(j, 'max', info?.$5 ?? 100);
    return SkinSlot._((j['label'] as String?) ?? info?.$1 ?? k, (j['unit'] as String?) ?? info?.$2 ?? '', lo, hi,
        _n(j, 'major', niceScale(lo, hi).$3), (j['sub'] as num?)?.toInt() ?? 5, math.max(1, _n(j, 'div', 1)), (j['dec'] as num?)?.toInt() ?? info?.$3 ?? 0, k, null);
  }

  /// ค่าของช่องที่ผู้ใช้เลือก (ทำให้เข็มเดินนุ่ม) · null = ยังไม่มีค่า
  double? step(DataHub hub, Frame f, double dt) {
    final m = pick;
    if (m == null) return null;
    final v = gVal(m, hub.data, hub.settings);
    if (v == null || !v.isFinite) return _v = null;
    _sm.step(v, dt, 10);
    return _v = _sm.x;
  }

  double? get value => _v;

  /// ของในสกินที่ผูกช่องนี้: ใส่ช่วง / ทศนิยมของช่องแทนค่าที่เขียนในไฟล์
  Map<String, dynamic> apply(Map<String, dynamic> it) => {
        ...it,
        if (pick == null) 'metric': metric,
        'min': lo,
        'max': hi,
        'dec': dec,
        if (pick != null) ...{if (!own) ...{'warnAbove': null, 'warnBelow': null, 'redFrom': null}, 'unit': false, 'metric': ''},
      };
}

/// ชื่อค่า / หน่วย: ย่อให้พอดีกรอบเอง · lines = 2 → ชื่อยาวตัดเป็น 2 บรรทัดที่ช่องว่าง
String skinLabelLines(String s, int lines) {
  if (lines < 2 || s.contains('\n') || s.length < 9) return s;
  var best = -1;
  for (var i = 0; i < s.length; i++) {
    if (s[i] == ' ' && (best < 0 || (i - s.length / 2).abs() < (best - s.length / 2).abs())) best = i;
  }
  return best < 0 ? s : '${s.substring(0, best)}\n${s.substring(best + 1)}';
}

/// ขีด + ตัวเลขรอบหน้าปัด (วาดใหม่เฉพาะตอนเปลี่ยนค่าในช่อง)
class SkinScalePainter extends CustomPainter {
  SkinScalePainter(this.it, this.slot, this.family, this.color);
  final Map<String, dynamic> it;
  final SkinSlot slot;
  final String? family;
  final Color color;

  @override
  void paint(Canvas cv, Size sz) {
    final r = math.min(sz.width, sz.height) / 2;
    final c = sz.center(Offset.zero);
    final a0 = _n(it, 'a0', -135), a1 = _n(it, 'a1', 135);
    final out = r * _n(it, 'rOut', 0.766); // ปลายขีดด้านนอก
    final len = r * _n(it, 'tick', 0.088), wid = r * _n(it, 'tickW', 0.0215);
    final size = r * _n(it, 'size', 0.1);
    final rNum = r * _n(it, 'rNum', 0.575), rLim = r * _n(it, 'rLim', 0.66);
    final n = ((slot.hi - slot.lo) / slot.major).round();
    if (n < 1 || n > 40) return;
    final sub = slot.sub.clamp(1, 20);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    for (var i = 0; i <= n * sub; i++) {
      final a = (a0 + (a1 - a0) * i / (n * sub)) * math.pi / 180;
      final d = Offset(math.sin(a), -math.cos(a));
      final big = i % sub == 0, mid = sub.isEven && i % (sub ~/ 2) == 0;
      p.strokeWidth = wid * (big ? 1 : (mid ? 0.45 : 0.3));
      cv.drawLine(c + d * (out - len * (big ? 1 : (mid ? 0.72 : 0.42))), c + d * out, p);
    }
    // ทศนิยมของตัวเลขรอบหน้าปัด = เท่าที่ช่วงต้องใช้
    final st = slot.major / slot.div;
    var dec = 0;
    while (dec < 3 && ((st * math.pow(10, dec)) - (st * math.pow(10, dec)).round()).abs() > 1e-6) {
      dec++;
    }
    for (var i = 0; i <= n; i++) {
      final a = (a0 + (a1 - a0) * i / n) * math.pi / 180;
      var v = (slot.lo + slot.major * i) / slot.div;
      if (v.abs() < 1e-9) v = 0; // กัน "-0"
      final tp = TextPainter(
        text: TextSpan(
            text: v.toStringAsFixed(dec),
            style: TextStyle(fontFamily: family, fontSize: size, height: 1, color: color, fontStyle: it['italic'] == true ? FontStyle.italic : FontStyle.normal)),
        textDirection: TextDirection.ltr,
      )..layout();
      // เลขกว้าง (4 หลัก / ทศนิยม) ขยับเข้าใน ไม่ทับขีด
      final rr = math.min(rNum, rLim - math.sin(a).abs() * tp.width / 2 - math.cos(a).abs() * tp.height * 0.37);
      tp.paint(cv, c + Offset(math.sin(a) * rr - tp.width / 2, -math.cos(a) * rr - tp.height / 2));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant SkinScalePainter o) => o.slot != slot || o.color != color || o.family != family;
}
