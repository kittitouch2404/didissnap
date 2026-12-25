// ======================================================================
//  Didi Launcher: สัญลักษณ์ค่าแบบไฟหน้าปัด (มีแสงเรือง) + พื้นหลังในกรอบ
// ======================================================================
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;

import 'cached_gif.dart';
import 'gfx.dart';

// ---------------------------------------------------------------- path จากสตริงแบบ SVG
/// รองรับคำสั่ง M L H V Q C A Z (ตัวใหญ่/เล็ก) · พิกัดในกรอบ 100×100
Path lnSvgPath(String d) {
  final p = Path();
  final tk = RegExp(r'[A-Za-z]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?').allMatches(d).map((m) => m.group(0)!).toList();
  final isCmd = RegExp(r'^[A-Za-z]$');
  var i = 0;
  var cmd = 'M';
  double x = 0, y = 0, sx = 0, sy = 0;
  double n() => double.parse(tk[i++]);
  while (i < tk.length) {
    if (isCmd.hasMatch(tk[i])) cmd = tk[i++];
    final rel = cmd == cmd.toLowerCase();
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    switch (cmd.toUpperCase()) {
      case 'M':
        x = ox + n();
        y = oy + n();
        p.moveTo(x, y);
        sx = x;
        sy = y;
        cmd = rel ? 'l' : 'L';
      case 'L':
        x = ox + n();
        y = oy + n();
        p.lineTo(x, y);
      case 'H':
        x = ox + n();
        p.lineTo(x, y);
      case 'V':
        y = oy + n();
        p.lineTo(x, y);
      case 'Q':
        final cx = ox + n(), cy = oy + n();
        x = ox + n();
        y = oy + n();
        p.quadraticBezierTo(cx, cy, x, y);
      case 'C':
        final c1x = ox + n(), c1y = oy + n(), c2x = ox + n(), c2y = oy + n();
        x = ox + n();
        y = oy + n();
        p.cubicTo(c1x, c1y, c2x, c2y, x, y);
      case 'A':
        final rx = n(), ry = n(), rot = n(), large = n(), sweep = n();
        x = ox + n();
        y = oy + n();
        p.arcToPoint(Offset(x, y), radius: Radius.elliptical(rx, ry), rotation: rot, largeArc: large != 0, clockwise: sweep != 0);
      case 'Z':
        p.close();
        x = sx;
        y = sy;
        if (i < tk.length && !isCmd.hasMatch(tk[i])) i++; // กันวนไม่จบถ้ามีตัวเลขเกิน
      default:
        i++;
    }
  }
  return p;
}

// ---------------------------------------------------------------- สัญลักษณ์
/// ชิ้นส่วนของสัญลักษณ์: (path, เป็นเส้น?, evenOdd?)
typedef _Part = (String, bool, bool);

const Map<String, List<_Part>> _kSym = {
  'coolant': [
    ('M45 8h10v56h-10z M39 68a11 11 0 1 0 22 0a11 11 0 1 0 -22 0z M56 18h12v5h-12z M56 30h9v5h-9z M56 42h12v5h-12z', false, false),
    ('M14 86q6 -6 12 0q6 6 12 0q6 -6 12 0q6 6 12 0q6 -6 12 0q6 6 12 0 M14 96q6 -6 12 0q6 6 12 0q6 -6 12 0q6 6 12 0q6 -6 12 0q6 6 12 0', true, false),
  ],
  'oilp': [
    ('M8 50h54l20 -14l12 5l-24 30H14z M20 40h26v10h-26z M28 32h10v9h-10z M8 50l-4 -8l6 -2l4 10z M93 58c0 6 4 9 4 13a4 4 0 0 1 -8 0c0 -4 4 -7 4 -13z', false, false),
  ],
  'oilt': [
    ('M4 58h42l15 -11l9 4l-18 23H8z M14 50h20v8h-20z M73 10h9v50h-9z M67.5 68a10 10 0 1 0 20 0a10 10 0 1 0 -20 0z', false, false),
    ('M60 88q5 -5 10 0q5 5 10 0q5 -5 10 0', true, false),
  ],
  'batt': [
    ('M8 30h84v52h-84z M20 52h16v6h-16z M69 47h6v5h5v6h-5v5h-6v-5h-5v-6h5z', false, true),
    ('M18 20h16v10h-16z M66 20h16v10h-16z', false, false),
  ],
  'afr': [
    ('M50 6a44 44 0 1 1 0 88a44 44 0 1 1 0 -88z M50 16a34 34 0 1 0 0 68a34 34 0 1 0 0 -68z', false, true),
    ('M34 76l14 -34l-4 -10h-6v-8h12l20 52h-10l-9 -24l-9 24z', false, false),
  ],
  'boost': [
    ('M44 20a34 34 0 1 1 0 68a34 34 0 1 1 0 -68z M44 40a14 14 0 1 0 0 28a14 14 0 1 0 0 -28z', false, true),
    ('M44 20h40v18H74z M78 6l16 14l-16 14z', false, false),
  ],
  'tps': [
    ('M34 12l38 6l-20 60l-34 -6z M14 84h60v9h-60z M78 30l14 -8v6h6v4h-6v6z', false, false),
  ],
  'fuel': [
    ('M14 12h44v78h-44z M22 20h28v20h-28z', false, true),
    ('M8 88h56v8h-56z M58 40h10l10 10v30a7 7 0 0 1 -14 0v-18h-6v-8h12v26h2v-26l-8 -8h-6z', false, false),
  ],
  'iat': [
    ('M14 8h10v56h-10z M8 70a11 11 0 1 0 22 0a11 11 0 1 0 -22 0z', false, false),
    ('M40 28h34a8 8 0 1 0 -8 -8 M40 48h46a8 8 0 1 1 -8 8 M40 68h28', true, false),
  ],
  'load': [
    ('M22 30h14v-8h24v8h10l8 8h10v26h-10l-8 8h-40l-8 -10h-10v-18h10z M34 14h30v7h-30z M4 44h8v18h-8z', false, false),
  ],
};

const _kSymCol = {
  'coolant': Color(0xFF4FA3FF),
  'oilp': Color(0xFFFF4D4D),
  'oilt': Color(0xFFFFB020),
  'batt': Color(0xFF3DDC84),
  'afr': Color(0xFFC58CFF),
  'boost': Color(0xFF4FA3FF),
  'tps': Color(0xFF3DDC84),
  'fuel': Color(0xFFFFB020),
  'iat': Color(0xFF9FE1CB),
  'load': Color(0xFFFFB020),
};

/// ชื่อค่า → ชนิดสัญลักษณ์ (null = ไม่มีสัญลักษณ์)
String? lnSymKind(String name, [String unit = '']) {
  final n = name.toUpperCase();
  if (n.contains('COOLANT') || n == 'ECT' || n.contains('WATER')) return 'coolant';
  if (n.contains('OIL') && (n.contains('PRESS') || unit == 'bar' || unit == 'kPa' || unit == 'psi')) return 'oilp';
  if (n.contains('OIL') || n.contains('CVT TEMP') || n.contains('ATF') || (n.contains('TRAN') && n.contains('TEMP'))) return 'oilt';
  if (n.contains('VOLT') || n.contains('BATT')) return 'batt';
  if (n.contains('AFR') || n.contains('LAMBDA') || n.contains('O2')) return 'afr';
  if (n.contains('BOOST') || n == 'MAP') return 'boost';
  if (n.contains('TPS') || n.contains('THROTTLE') || n.contains('PEDAL')) return 'tps';
  if (n.contains('FUEL')) return 'fuel';
  if (n.contains('IAT') || n.contains('INTAKE') || n.contains('AIR')) return 'iat';
  if (n.contains('LOAD')) return 'load';
  return null;
}

/// ระดับเตือน: 0 ปกติ · 1 ระวัง (ส้ม) · 2 อันตราย (แดงกะพริบ)
int lnSymWarn(String name, double? v) {
  if (v == null) return 0;
  final n = name.toUpperCase();
  if (n.contains('COOLANT') || n == 'ECT') return v >= 108 ? 2 : v >= 102 ? 1 : 0;
  if (n.contains('OIL') || n.contains('CVT TEMP') || n.contains('ATF') || (n.contains('TRAN') && n.contains('TEMP'))) return v >= 130 ? 2 : v >= 120 ? 1 : 0;
  if (n.contains('VOLT') || n.contains('BATT')) return v < 11.5 ? 2 : v < 12.2 ? 1 : 0;
  if (n == 'IAT') return v >= 65 ? 2 : v >= 55 ? 1 : 0;
  return 0;
}

Color lnSymColor(String kind, int warn) {
  if (warn == 2) return (DateTime.now().millisecondsSinceEpoch ~/ 400).isEven ? const Color(0xFFFF3B3B) : const Color(0xFF5A1414);
  if (warn == 1) return const Color(0xFFFF8A1F);
  return _kSymCol[kind] ?? const Color(0xFFE8EEF5);
}

final _symCache = <String, List<(Path, bool, bool)>>{};

class LnSymPainter extends CustomPainter {
  LnSymPainter(this.kind, this.color, {this.glow = true});
  final String kind;
  final Color color;
  final bool glow;

  @override
  void paint(Canvas c, Size size) {
    final parts = _symCache.putIfAbsent(kind, () => [for (final (d, st, eo) in _kSym[kind] ?? const <_Part>[]) (lnSvgPath(d)..fillType = eo ? PathFillType.evenOdd : PathFillType.nonZero, st, eo)]);
    c.save();
    final k = math.min(size.width, size.height) / 100;
    c.translate((size.width - 100 * k) / 2, (size.height - 100 * k) / 2);
    c.scale(k);
    void draw(Paint base) {
      for (final (p, st, _) in parts) {
        final pt = Paint()
          ..color = base.color
          ..maskFilter = base.maskFilter
          ..isAntiAlias = true;
        if (st) {
          pt
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;
        }
        c.drawPath(p, pt);
      }
    }

    if (glow && !glowOff) draw(Paint()
      ..color = color.withValues(alpha: 0.75)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    draw(Paint()..color = color);
    c.restore();
  }

  @override
  bool shouldRepaint(LnSymPainter o) => o.kind != kind || o.color != color || o.glow != glow;
}

/// สัญลักษณ์ค่า (วาดแยกชั้น ไม่วาดใหม่ทุกเฟรม ถ้าสีไม่เปลี่ยน)
Widget lnSym(String name, double? v, double size, {String unit = '', bool glow = true}) {
  final k = lnSymKind(name, unit);
  if (k == null) return SizedBox(width: size, height: size);
  return RepaintBoundary(
    child: SizedBox(width: size, height: size, child: CustomPaint(painter: LnSymPainter(k, lnSymColor(k, lnSymWarn(name, v)), glow: glow))),
  );
}

// ---------------------------------------------------------------- พื้นหลังในกรอบ
/// 0 ไม่มี · 1 คาร์บอน · 2 อะลูมิเนียมขัด · 3 รังผึ้ง · 4 รูปของฉัน (เบลอ + หรี่)
class LnFrameBg extends StatelessWidget {
  const LnFrameBg({super.key, required this.style, this.path = '', this.dim = 55, this.preview = false});
  final int style;
  final String path;
  final int dim;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ValueListenableBuilder<bool>(
        valueListenable: gfxLite,
        builder: (ctx, lite, _) => lite && !preview ? const SizedBox.shrink() : _bg(),
      ),
    );
  }

  Widget _bg() {
    switch (style) {
      case 1:
        return CustomPaint(painter: _WeavePainter(preview ? 4 : 8));
      case 2:
        return CustomPaint(painter: _BrushedPainter());
      case 3:
        return CustomPaint(painter: _HexPainter(preview ? 8 : 16));
      case 4:
        final f = File(path);
        if (path.isEmpty || !f.existsSync()) return const ColoredBox(color: Color(0xFF0B0D11));
        if (path.toLowerCase().endsWith('.gif')) {
          // GIF: เล่นวน (ไม่เบลอ — เบลอทุกเฟรมหนักเกินจอรถ) · ถอดย่อตามขนาดกรอบ · หยุด / คืนแรมเองตอนหน้าหลักถูกบัง
          return Stack(fit: StackFit.expand, children: [
            CachedGif(key: ValueKey(path), path: path, maxW: preview ? 240 : 640),
            ColoredBox(color: Colors.black.withValues(alpha: dim / 100)),
          ]);
        }
        return Stack(fit: StackFit.expand, children: [
          BlurredFileImage(path: path, w: preview ? 240 : 450, sigma: preview ? 1.5 : 3),
          ColoredBox(color: Colors.black.withValues(alpha: dim / 100)),
        ]);
      default:
        return const SizedBox.shrink();
    }
  }
}

class _WeavePainter extends CustomPainter {
  _WeavePainter(this.c);
  final double c;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF101216));
    final a = Paint()..color = const Color(0xFF1B1F26);
    final ln = Paint()
      ..color = const Color(0xFF262B34)
      ..strokeWidth = 1;
    for (double y = 0; y < size.height; y += c * 2) {
      for (double x = 0; x < size.width; x += c * 2) {
        canvas.drawRect(Rect.fromLTWH(x, y, c, c), a);
        canvas.drawRect(Rect.fromLTWH(x + c, y + c, c, c), a);
        canvas.drawLine(Offset(x, y + c), Offset(x + c, y + c), ln);
        canvas.drawLine(Offset(x + c, y), Offset(x + c, y + c), ln);
      }
    }
  }

  @override
  bool shouldRepaint(_WeavePainter o) => o.c != c;
}

class _BrushedPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2B2F36), Color(0xFF3A3F47), Color(0xFF22262C)],
          ).createShader(r));
    final rnd = math.Random(7);
    final p = Paint()..strokeWidth = 1;
    for (double y = 0; y < size.height; y += 2) {
      p.color = Color.fromARGB((6 + rnd.nextInt(10)), 255, 255, 255);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_BrushedPainter o) => false;
}

class _HexPainter extends CustomPainter {
  _HexPainter(this.s);
  final double s;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0C0F14));
    final p = Paint()
      ..color = const Color(0xFF1F2733)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final w = s * math.sqrt(3), h = s * 1.5;
    var row = 0;
    for (double y = 0; y < size.height + s; y += h, row++) {
      for (double x = row.isOdd ? w / 2 : 0; x < size.width + w; x += w) {
        final path = Path();
        for (var k = 0; k < 6; k++) {
          final a = math.pi / 180 * (60 * k - 30);
          final pt = Offset(x + s * math.cos(a), y + s * math.sin(a));
          k == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
        }
        canvas.drawPath(path..close(), p);
      }
    }
  }

  @override
  bool shouldRepaint(_HexPainter o) => o.s != s;
}

// ---------------------------------------------------------------- แถบรอบโค้ง (ธีม Arc band)
class LnBandPainter extends CustomPainter {
  LnBandPainter(this.f, this.rf);
  final double f, rf;

  @override
  void paint(Canvas c, Size size) {
    const sw = 18.0;
    final r = Rect.fromLTWH(sw, sw, size.width - sw * 2, (size.height - sw) * 2 - sw);
    final bg = Paint()
      ..color = const Color(0x22FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round;
    c.drawArc(r, math.pi, math.pi, false, bg);
    c.drawArc(r, math.pi + math.pi * rf, math.pi * (1 - rf), false, bg..color = const Color(0x55FF3B3B));
    final hot = f >= rf && (DateTime.now().millisecondsSinceEpoch ~/ 110).isEven;
    final col = hot
        ? const Color(0xFFFF3B3B)
        : f < 0.5
            ? Color.lerp(const Color(0xFF3DDC84), const Color(0xFFFFD166), f * 2)!
            : Color.lerp(const Color(0xFFFFD166), const Color(0xFFFF4D4D), (f - 0.5) * 2)!;
    if (f > 0.002) {
      c.drawArc(
          r,
          math.pi,
          math.pi * f.clamp(0.0, 1.0),
          false,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = sw
            ..strokeCap = StrokeCap.round);
    }
    // ขีดแบ่ง 10 ช่อง
    final tp = Paint()
      ..color = const Color(0x55FFFFFF)
      ..strokeWidth = 2;
    final cx = r.center.dx, cy = r.center.dy, rx = r.width / 2, ry = r.height / 2;
    for (var k = 0; k <= 10; k++) {
      final a = math.pi + math.pi * k / 10;
      final o = Offset(cx + (rx + sw * 0.9) * math.cos(a), cy + (ry + sw * 0.9) * math.sin(a));
      final i = Offset(cx + (rx + sw * 0.5) * math.cos(a), cy + (ry + sw * 0.5) * math.sin(a));
      c.drawLine(i, o, tp);
    }
  }

  @override
  bool shouldRepaint(LnBandPainter o) => true;
}
