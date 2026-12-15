import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../settings.dart';
import 'ui_theme.dart';

/// สีตามเกณฑ์: ต่ำกว่า low = ฟ้า · ≥ warn = เหลือง · ≥ danger = แดง · null = ไม่เข้าเกณฑ์
Color? zoneColor(double? v, (double?, double?, double?) z) {
  if (v == null || !v.isFinite) return null;
  final (low, warn, danger) = z;
  if (danger != null && v >= danger) return const Color(0xFFE5383B);
  if (warn != null && v >= warn) return const Color(0xFFF4C430);
  if (low != null && v < low) return const Color(0xFF2F7DE1);
  return null;
}

const kTileStyles = [
  ('A', 'A · เรียบ + แถบสีซ้าย'),
  ('B', 'B · มินิกราฟ'),
  ('C', 'C · แถบระดับ'),
  ('D', 'D · สีพื้นตามเกณฑ์'),
  ('E', 'E · แถบโซนสี เขียว เหลือง แดง'),
  ('F', 'F · แถบ LED'),
];

/// ช่องตัวเลขแบบใหม่ (หน้า Live data) — แบบ A-F ตามที่ตั้งต่อค่า
class StyledTile extends StatelessWidget {
  const StyledTile({
    super.key,
    required this.s,
    required this.name,
    required this.label,
    required this.unit,
    required this.value,
    required this.text,
    required this.color,
    required this.lo,
    required this.hi,
    required this.minMax,
    this.history,
    this.width = 260,
    this.height = 140,
  });
  final AppSettings s;
  final String name, label, unit, text, minMax;
  final double? value;
  final Color color;
  final double lo, hi; // ช่วงของแถบ
  final List<double>? history;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final st = s.tileStyle(name);
    final z = s.tileZone(name);
    final zc = zoneColor(value, z);
    final bgD = st == 'D' && zc != null;
    final fg = bgD ? Colors.white : (zc ?? color);
    final small = height < 110; // ช่องเตี้ย (แดชบอร์ดจูน / MultiLog) — ย่อทุกอย่าง
    final size = [40.0, 52.0, 64.0][s.tileNumSize.clamp(0, 2)] * (small ? 0.7 : 1);
    final font = s.tileNumFont;
    final numStyle = TextStyle(
      fontSize: size,
      fontWeight: font == 2 ? FontWeight.w300 : FontWeight.w900,
      fontFamily: font == 1 ? 'RobotoMono' : Ui.numFont,
      color: bgD ? Colors.white : fg,
    );
    final frac = value == null || !value!.isFinite || hi <= lo ? 0.0 : ((value! - lo) / (hi - lo)).clamp(0.0, 1.0);
    Widget? extra;
    switch (st) {
      case 'B':
        if (history != null) extra = SizedBox(height: small ? 12 : 22, child: CustomPaint(painter: _Spark(history!, color), size: Size.infinite));
      case 'C':
        extra = ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: small ? 5 : 8,
            child: Stack(children: [
              Container(color: Ui.border),
              FractionallySizedBox(widthFactor: frac, child: Container(color: zc ?? color)),
            ]),
          ),
        );
      case 'E':
        final (low, warn, danger) = z;
        double f(double? x) => x == null ? 0 : ((x - lo) / (hi - lo)).clamp(0.0, 1.0);
        final a = f(low), b = warn == null ? (danger == null ? 1.0 : f(danger)) : f(warn), c = danger == null ? 1.0 : f(danger);
        extra = LayoutBuilder(
          builder: (_, bx) => SizedBox(
            height: small ? 9 : 16,
            child: Stack(children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (a > 0) Expanded(flex: (a * 1000).round().clamp(1, 1000), child: Container(height: small ? 6 : 10, color: const Color(0xFF2F7DE1))),
                Expanded(flex: (math.max(0.001, b - a) * 1000).round().clamp(1, 1000), child: Container(height: small ? 6 : 10, color: const Color(0xFF2EC46D))),
                if (c > b) Expanded(flex: ((c - b) * 1000).round().clamp(1, 1000), child: Container(height: small ? 6 : 10, color: const Color(0xFFF4C430))),
                if (c < 1) Expanded(flex: ((1 - c) * 1000).round().clamp(1, 1000), child: Container(height: small ? 6 : 10, color: const Color(0xFFE5383B))),
              ]),
              Positioned(left: (bx.maxWidth - 3) * frac, top: 0, child: Container(width: 3, height: small ? 9 : 16, color: Colors.white)),
            ]),
          ),
        );
      case 'F':
        const n = 12;
        final on = (frac * n).round();
        extra = Row(children: [
          for (var k = 0; k < n; k++)
            Expanded(
              child: Container(
                height: small ? 7 : 12,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                color: k >= on
                    ? Ui.border
                    : (k >= n * 0.85 ? const Color(0xFFE5383B) : (k >= n * 0.65 ? const Color(0xFFF4C430) : const Color(0xFF2EC46D))),
              ),
            ),
        ]);
    }
    return Container(
      width: width,
      height: height,
      padding: small ? const EdgeInsets.fromLTRB(8, 4, 8, 4) : const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: bgD ? zc : Ui.tile,
        border: st == 'A' || st == 'D' ? Border(left: BorderSide(color: bgD ? Colors.white54 : fg, width: 4)) : null,
        borderRadius: st == 'B' ? BorderRadius.circular(8) : null,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(small && unit.isNotEmpty && !label.contains('(') ? '$label ($unit)' : label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: small ? 11.5 : 13, color: bgD ? Colors.white : fg, fontWeight: FontWeight.w700)),
        Expanded(child: Center(child: FittedBox(child: Text(text, style: numStyle)))),
        if (extra != null) ...[extra, SizedBox(height: small ? 2 : 4)],
        if (!small) Row(children: [
          Text(unit, style: TextStyle(fontSize: 12, color: bgD ? Colors.white70 : Ui.text3)),
          const Spacer(),
          Text(minMax, style: TextStyle(fontSize: 11.5, color: bgD ? Colors.white70 : Ui.text3)),
        ]),
      ]),
    );
  }
}

class _Spark extends CustomPainter {
  _Spark(this.v, this.c);
  final List<double> v;
  final Color c;
  @override
  void paint(Canvas cv, Size sz) {
    final n = math.min(200, v.length);
    if (n < 2) return;
    final i0 = v.length - n;
    var lo = double.infinity, hi = -double.infinity;
    for (var i = i0; i < v.length; i++) {
      if (v[i].isNaN) continue;
      lo = math.min(lo, v[i]);
      hi = math.max(hi, v[i]);
    }
    if (!lo.isFinite) return;
    if (hi - lo < 1e-6) {
      hi += 0.5;
      lo -= 0.5;
    }
    final p = Path();
    var pen = false;
    for (var i = i0; i < v.length; i++) {
      if (v[i].isNaN) {
        pen = false;
        continue;
      }
      final x = (i - i0) / (n - 1) * sz.width, y = sz.height * (1 - (v[i] - lo) / (hi - lo));
      pen ? p.lineTo(x, y) : p.moveTo(x, y);
      pen = true;
    }
    cv.drawPath(
        p,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_Spark o) => true;
}

/// เมนูคลิกขวาที่ช่อง (เมื่อเปิดสไตล์ใหม่): เลือกแบบ · ตั้งเกณฑ์สี · เลือกสี
Future<void> tileMenu(BuildContext context, Offset at, AppSettings s, String name, String label, VoidCallback pickColor, {VoidCallback? onRemove, VoidCallback? onChange, VoidCallback? onRename}) async {
  final cur = s.tileStyle(name);
  final v = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx + 1, at.dy + 1),
    items: [
      if (onChange != null) ...[
        const PopupMenuItem(value: 'change', child: Text('เปลี่ยนค่า (Parameter)…')),
        if (onRename != null) const PopupMenuItem(value: 'rename', child: Text('เปลี่ยนชื่อที่แสดง…')),
        const PopupMenuDivider(),
      ],
      for (final (k, t) in kTileStyles) CheckedPopupMenuItem(value: k, checked: cur == k, child: Text(t)),
      const PopupMenuDivider(),
      const PopupMenuItem(value: 'zone', child: Text('ตั้งเกณฑ์สี (ฟ้า / เหลือง / แดง)…')),
      const PopupMenuItem(value: 'color', child: Text('เลือกสีตัวเลข…')),
      if (onRemove != null) ...[
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'remove', child: Text('เอาช่องนี้ออก')),
      ],
    ],
  );
  if (v == null || !context.mounted) return;
  if (v == 'change') {
    onChange?.call();
  } else if (v == 'rename') {
    onRename?.call();
  } else if (v == 'remove') {
    onRemove?.call();
  } else if (v == 'color') {
    pickColor();
  } else if (v == 'zone') {
    await _zoneDialog(context, s, name, label);
  } else {
    s.setTileStyle(name, v);
  }
}

Future<void> _zoneDialog(BuildContext context, AppSettings s, String name, String label) async {
  final (a, b, c) = s.tileZone(name);
  String t(double? x) => x == null ? '' : x.toString();
  final lo = TextEditingController(text: t(a)), w = TextEditingController(text: t(b)), d = TextEditingController(text: t(c));
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('เกณฑ์สี · $label'),
      content: SizedBox(
        width: 320,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: lo, decoration: InputDecoration(labelText: tr('ต่ำกว่า = ฟ้า (ว่าง = ไม่ใช้)'))),
          TextField(controller: w, decoration: InputDecoration(labelText: tr('ตั้งแต่ = เหลือง (เตือน)'))),
          TextField(controller: d, decoration: InputDecoration(labelText: tr('ตั้งแต่ = แดง (อันตราย)'))),
          const SizedBox(height: 8),
          Text('ใช้กับแบบ C D E (สีแถบ / สีพื้น) และสีตัวเลข', style: TextStyle(fontSize: 12, color: Ui.text3)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('บันทึก')),
      ],
    ),
  );
  if (ok != true) return;
  s.setTileZone(name, double.tryParse(lo.text.trim()), double.tryParse(w.text.trim()), double.tryParse(d.text.trim()));
}
