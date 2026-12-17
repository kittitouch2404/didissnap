import 'dart:math' as math;
import 'dart:ui';

import '../data/hub.dart';
import '../data/services.dart' show kGMetrics, metricOn, gInfo, gVal, gDec;
import 'lap_dash.dart' show dashVal;
import 'live.dart';
import 'paint_utils.dart' show kVW, kVH;

/// ช่องค่าในหน้าปัด: ค่าที่ผู้ใช้เลือกแทนค่าเดิม (กดค้างที่ช่อง → เลือกค่า)
///  painter เรียก [DashSlots.v] ตอนวาดแต่ละช่อง → ได้ค่าที่จะโชว์ + จดตำแหน่งช่องไว้ให้กดค้างหาเจอ
class SlotV {
  const SlotV(this.label, this.unit, this.value, this.color, {this.frac, this.lo, this.hi, this.over = false});
  final String label, unit, value;
  final Color color;
  final double? frac; // 0..1 ตามช่วงค่า (แถบ / เข็มเล็ก)
  final String? lo, hi; // ข้อความช่วงค่า (ต่ำสุด / สูงสุด)
  final bool over; // true = ผู้ใช้เปลี่ยนค่าช่องนี้
  /// ชื่อ + หน่วยรวมกัน (หน้าที่เขียนแบบ 'COOLANT °C')
  String get labelUnit => unit.isEmpty ? label : '$label $unit';
}

class DashSlots {
  static DataHub? hub;
  static String _page = '';
  static final Map<String, List<(int, Rect, bool)>> _rects = {};
  static final Map<String, Size> _size = {};

  /// เริ่มวาดหน้า [page] (ขนาดพื้นที่วาดจริง)
  static void begin(String page, Size size) {
    _page = page;
    _rects[page] = [];
    _size[page] = size;
  }

  /// ค่าของช่อง [i] · [r] = ตำแหน่งช่อง (stage 1000x460 ถ้า [stage] ไม่งั้นพิกัดจอ) · ค่าเดิม = label/unit/value/color/frac
  static SlotV v(Frame f, int i, Rect r, String label, String unit, String value,
      {Color color = const Color(0xFFFFFFFF), double? frac, String? lo, String? hi, bool stage = true}) {
    _rects[_page]?.add((i, r, stage));
    final h = hub;
    final id = h?.settings.pageSlot(_page, i) ?? '';
    if (h == null || id.isEmpty) return SlotV(label, unit, value, color, frac: frac, lo: lo, hi: hi);
    final s = h.settings;
    if (id.startsWith('m:')) {
      final name = id.substring(2);
      for (final m in kGMetrics) {
        if (!metricOn(m, s) || m.name != name) continue;
        final (lab, u, mlo, mhi) = gInfo(m, s);
        final val = m.name == 'RPM' ? f.rpm : gVal(m, h.data, s);
        final dec = gDec(m, s);
        final fr = val == null || !val.isFinite || mhi <= mlo ? null : ((val - mlo) / (mhi - mlo)).clamp(0.0, 1.0);
        return SlotV(lab.toUpperCase(), u, val == null || !val.isFinite ? '-' : val.toStringAsFixed(dec), const Color(0xFFFFFFFF),
            frac: fr, lo: mlo.toStringAsFixed(mlo.abs() < 10 && mlo != mlo.roundToDouble() ? 1 : 0), hi: mhi.toStringAsFixed(mhi.abs() < 10 && mhi != mhi.roundToDouble() ? 1 : 0), over: true);
      }
    }
    final d = dashVal(h, f, id);
    return SlotV(d.$2.toUpperCase(), d.$3, d.$1, const Color(0xFFFFFFFF), over: true);
  }

  /// จดตำแหน่งช่องอย่างเดียว (หน้าที่มีระบบเลือกค่าของตัวเอง)
  static void reg(int i, Rect r, {bool stage = false}) => _rects[_page]?.add((i, r, stage));

  /// ช่องที่ตำแหน่ง [p] (พิกัดบนหน้า) · null = ไม่โดนช่องไหน
  static int? hit(String page, Offset p) {
    final l = _rects[page], sz = _size[page];
    if (l == null || sz == null) return null;
    final k = math.min(sz.width / kVW, sz.height / kVH);
    final ox = (sz.width - kVW * k) / 2, oy = (sz.height - kVH * k) / 2;
    final ps = Offset((p.dx - ox) / k, (p.dy - oy) / k);
    int? best;
    double area = double.infinity;
    for (final (i, r, stage) in l) {
      final q = stage ? ps : p;
      final rr = r.inflate(stage ? 6 : 6 * k);
      if (!rr.contains(q)) continue;
      final a = r.width * r.height;
      if (a < area) {
        area = a;
        best = i;
      }
    }
    return best;
  }
}
