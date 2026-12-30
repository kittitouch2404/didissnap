// menu_carousel.dart — เมนูแบบการ์ดเลื่อน (GAUGES / TOOLS) โทนดำ-ส้ม
//  GAUGES = หน้าปัดทั้งหมดที่เปิดไว้ (แตะ = ไปหน้านั้น) · TOOLS = เมนูตั้งค่าเดิมทุกอัน
//  ปัดซ้ายขวา หรือกด « » · การ์ดกลางใหญ่ การ์ดข้างเอียงเข้าหา
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;

import '../i18n.dart';

/// การ์ดหนึ่งใบ
class CarouselItem {
  const CarouselItem(this.title, this.sub, this.icon, this.onTap, {this.chip, this.thai = false});
  final String title, sub;
  final IconData icon;
  final VoidCallback onTap;
  final String? chip; // ป้ายค่าสดใต้ชื่อ (เช่น 7140 rpm)
  final bool thai; // ชื่อเป็นภาษาไทย (ไม่ใช้ฟอนต์ตัวเลขแข่ง)
}

/// ชื่อ / คำรอง / ไอคอน ของหน้าปัดแต่ละหน้า (การ์ด GAUGES)
(String, String, IconData) gaugeCardInfo(String id) {
  if (id.startsWith('gif')) return ('GIF ${id.substring(3)}', 'ANIME', Icons.gif_box_outlined);
  if (id.startsWith('skin:')) return ('SKIN', id.substring(5).toUpperCase(), Icons.palette_outlined);
  return switch (id) {
    'lapdash' => ('LAP', 'RACE TIMER', Icons.flag_outlined),
    'aimdark' => ('RACE', 'DARK', Icons.sports_score),
    'aimlight' => ('RACE', 'LIGHT', Icons.sports_score_outlined),
    'race' => ('DIGITAL', 'RACE', Icons.dialpad),
    'round' => ('ROUND', 'NEEDLE', Icons.speed),
    'sweep' => ('SWEEP', 'CLASSIC', Icons.network_check),
    'arc' => ('ARC', 'YELLOW', Icons.data_usage),
    'yellow' => ('YELLOW', 'BOX', Icons.view_quilt_outlined),
    'bars' => ('BARS', 'GRAPH', Icons.bar_chart),
    'redstripe' => ('STRIPE', 'RED', Icons.donut_large),
    'ecu' => ('ECU', 'BIG RPM', Icons.memory),
    'center' => ('CENTER', 'TACH', Icons.adjust),
    'twin' => ('TWIN', 'DIAL', Icons.av_timer),
    'six' => ('SIX', 'ARC', Icons.apps),
    'osweep' => ('RACE', 'SWEEP', Icons.speed),
    'ohud' => ('HUD', 'HEAD-UP', Icons.center_focus_strong_outlined),
    'avn' => ('ANIME', 'CHARACTER', Icons.face_retouching_natural),
    'a3d' => ('ANIME 3D', 'CHARACTER', Icons.view_in_ar_outlined),
    'drive3d' => ('DRIVE 3D', 'MY CAR', Icons.directions_car_filled_outlined),
    'pixel' => ('PIXEL', 'DANCER', Icons.accessibility_new),
    'amanga' => ('MANGA', 'COMIC', Icons.auto_stories_outlined),
    'laptach' => ('LAP', 'TACH', Icons.timer_outlined),
    'perf' => ('RECORD', '0-100 · 1/4', Icons.timer),
    'pids' => ('PIDS', 'TABLE', Icons.table_rows_outlined),
    'picture' => ('PICTURE', 'MY PHOTO', Icons.image_outlined),
    'graph' => ('GRAPH', 'LIVE', Icons.show_chart),
    'loglive' => ('LOG', 'LIVE', Icons.stacked_line_chart),
    'ltable' => ('TABLE', 'LIVE DATA', Icons.grid_on),
    'tune' => ('TUNE', 'MONITOR', Icons.tune),
    'live' => ('LIVE', 'DATA', Icons.list_alt),
    _ => (id.toUpperCase(), '', Icons.speed),
  };
}

class CarouselMenu extends StatefulWidget {
  const CarouselMenu({
    super.key,
    required this.accent,
    required this.gauges,
    required this.tools,
    required this.onBack,
    this.initialGauge = 0,
    this.header,
    this.onTitleTap,
    this.subtitle = '',
  });
  final Color accent;
  final List<CarouselItem> gauges, tools;
  final VoidCallback onBack;
  final int initialGauge;
  final Widget? header; // ปุ่มเล็กมุมขวาบน
  final VoidCallback? onTitleTap; // แตะชื่อแอป (โหมดเซอร์วิส)
  final String subtitle;

  @override
  State<CarouselMenu> createState() => _CarouselMenuState();
}

class _CarouselMenuState extends State<CarouselMenu> {
  static int _lastTab = 0;
  static int _lastTool = 0;
  int _tab = _lastTab;
  late PageController _pc;
  double _pos = 0;

  List<CarouselItem> get _items => _tab == 0 ? widget.gauges : widget.tools;

  @override
  void initState() {
    super.initState();
    _pc = _mk(_tab == 0 ? widget.initialGauge : _lastTool);
  }

  PageController _mk(int i) {
    final n = _items.length;
    final p = n == 0 ? 0 : i.clamp(0, n - 1);
    _pos = p.toDouble();
    return PageController(initialPage: p, viewportFraction: 0.34)
      ..addListener(() {
        if (_pc.hasClients && _pc.position.haveDimensions) setState(() => _pos = _pc.page ?? _pos);
      });
  }

  void _setTab(int t) {
    if (t == _tab) return;
    if (_tab == 1) _lastTool = _pos.round();
    final old = _pc;
    setState(() {
      _tab = _lastTab = t;
      _pc = _mk(t == 0 ? widget.initialGauge : _lastTool);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    if (_tab == 1) _lastTool = _pos.round();
    _pc.dispose();
    super.dispose();
  }

  void _go(int d) {
    final n = _items.length;
    if (n == 0) return;
    final t = (_pos.round() + d).clamp(0, n - 1);
    _pc.animateToPage(t, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.accent;
    final items = _items;
    final cur = items.isEmpty ? 0 : _pos.round().clamp(0, items.length - 1);
    return Scaffold(
      backgroundColor: const Color(0xFF070605),
      body: CustomPaint(
        painter: _HexBg(a),
        child: SafeArea(
          child: Column(children: [
            // ---- หัว: กลับ · แท็บ · ชื่อแอป
            SizedBox(
              height: 64,
              child: Row(children: [
                IconButton(onPressed: widget.onBack, icon: Icon(Icons.chevron_left, size: 38, color: a)),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(children: [
                    Expanded(child: _TabBtn('GAUGES', _tab == 0, a, () => _setTab(0), first: true)),
                    const SizedBox(width: 10),
                    Expanded(child: _TabBtn('TOOLS', _tab == 1, a, () => _setTab(1))),
                  ]),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTitleTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(widget.subtitle, style: const TextStyle(fontSize: 12, color: Color(0xFF8A7E72), letterSpacing: 1)),
                  ),
                ),
                if (widget.header != null) widget.header!,
                const SizedBox(width: 8),
              ]),
            ),
            // ---- การ์ด
            Expanded(
              child: Stack(alignment: Alignment.center, children: [
                if (items.isEmpty)
                  Text('ไม่มีรายการ', style: TextStyle(color: a))
                else
                  PageView.builder(
                    controller: _pc,
                    itemCount: items.length,
                    itemBuilder: (_, i) => _card(items[i], i - _pos, a, () {
                      if (i == cur) {
                        items[i].onTap();
                      } else {
                        _pc.animateToPage(i, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
                      }
                    }),
                  ),
                Positioned(left: 8, child: _Chev(true, a, () => _go(-1))),
                Positioned(right: 8, child: _Chev(false, a, () => _go(1))),
              ]),
            ),
            Text('TAP TO OPEN', style: TextStyle(fontFamily: 'Rajdhani', fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 5, color: a.withValues(alpha: 0.6))),
            const SizedBox(height: 8),
            // ---- แถบล่าง: « · ช่องตำแหน่ง · 02/12 · »
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: SizedBox(
                height: 40,
                child: Row(children: [
                  _BarBtn('«', a, () => _go(-1), left: true),
                  const SizedBox(width: 16),
                  Expanded(child: _Dots(items.length, cur, a)),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 74,
                    child: Text('${(cur + 1).toString().padLeft(2, '0')}/${items.length.toString().padLeft(2, '0')}',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontFamily: 'Rajdhani', fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFFB9B1A8))),
                  ),
                  const SizedBox(width: 12),
                  _BarBtn('»', a, () => _go(1)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  /// การ์ด: d = ระยะจากตรงกลาง (0 = ใบกลาง) → ย่อ / เอียง / จาง
  Widget _card(CarouselItem it, double d, Color a, VoidCallback onTap) {
    final ad = d.abs().clamp(0.0, 1.6);
    final center = ad < 0.5;
    final scale = 1 - 0.2 * ad.clamp(0.0, 1.0);
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateY(-d.clamp(-1.2, 1.2) * 0.55);
    final side = Color.lerp(a, const Color(0xFF6A3A12), (ad).clamp(0.0, 1.0))!;
    return Center(
      child: Transform(
        alignment: Alignment.center,
        transform: m,
        child: Transform.scale(
          scale: scale,
          child: Opacity(
            opacity: (1 - 0.45 * ad.clamp(0.0, 1.0)).clamp(0.2, 1.0),
            child: GestureDetector(
              onTap: onTap,
              child: LayoutBuilder(builder: (context, box) {
                final h = math.min(box.maxHeight * 0.92, 380.0);
                final w = math.min(box.maxWidth * 0.96, h * 0.95);
                return CustomPaint(
                  painter: _CardFrame(side, center),
                  child: SizedBox(
                    width: w,
                    height: h,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        SizedBox(
                          width: h * 0.34,
                          height: h * 0.34,
                          child: CustomPaint(
                            painter: _Hexagon(side, center),
                            child: Center(child: Icon(it.icon, size: h * 0.14, color: center ? Colors.white : side)),
                          ),
                        ),
                        SizedBox(height: h * 0.05),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(it.title,
                              maxLines: 1,
                              style: TextStyle(
                                  fontFamily: it.thai ? null : 'RussoOne',
                                  fontSize: center ? h * 0.12 : h * 0.09,
                                  fontWeight: it.thai ? FontWeight.w800 : FontWeight.w400,
                                  color: center ? Colors.white : const Color(0xFFB9B1A8))),
                        ),
                        if (it.sub.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(it.sub,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'Rajdhani', fontSize: h * 0.05, fontWeight: FontWeight.w700, letterSpacing: 2, color: side)),
                          ),
                        if (center && it.chip != null) ...[
                          SizedBox(height: h * 0.04),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                            decoration: BoxDecoration(
                              color: a.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(40),
                              border: Border.all(color: a.withValues(alpha: 0.5)),
                            ),
                            child: Text(it.chip!, style: TextStyle(fontFamily: 'RussoOne', fontSize: h * 0.055, color: Colors.white)),
                          ),
                        ],
                      ]),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

// ---- ชิ้นส่วน ----

class _TabBtn extends StatelessWidget {
  const _TabBtn(this.t, this.on, this.a, this.onTap, {this.first = false});
  final String t;
  final bool on, first;
  final Color a;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: CustomPaint(
          painter: _Slant(on ? a : const Color(0xFF17120E), on ? a : const Color(0xFF3A2A1C), first),
          child: SizedBox(
            height: 44,
            child: Center(
              child: Text(t,
                  style: TextStyle(
                      fontFamily: 'Rajdhani',
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 3,
                      color: on ? const Color(0xFF140A02) : const Color(0xFF8A7E72))),
            ),
          ),
        ),
      );
}

/// แท็บเอียง (สี่เหลี่ยมด้านขนาน)
class _Slant extends CustomPainter {
  _Slant(this.fill, this.line, this.first);
  final Color fill, line;
  final bool first;
  @override
  void paint(Canvas c, Size s) {
    const k = 18.0;
    final p = Path()
      ..moveTo(k, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width - k, s.height)
      ..lineTo(0, s.height)
      ..close();
    c.drawPath(p, Paint()..color = fill);
    c.drawPath(p, Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(covariant _Slant o) => o.fill != fill || o.line != line;
}

/// กรอบการ์ด: ตัดมุม + มุมวงเล็บ
class _CardFrame extends CustomPainter {
  _CardFrame(this.c, this.center);
  final Color c;
  final bool center;
  @override
  void paint(Canvas cv, Size s) {
    const cut = 18.0;
    final p = Path()
      ..moveTo(cut, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width, s.height - cut)
      ..lineTo(s.width - cut, s.height)
      ..lineTo(0, s.height)
      ..lineTo(0, cut)
      ..close();
    cv.drawPath(
        p,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: center ? [const Color(0xFF2A1A0C), const Color(0xFF120C07)] : [const Color(0xFF17110C), const Color(0xFF0B0806)],
          ).createShader(Offset.zero & s));
    cv.drawPath(p, Paint()
      ..color = c.withValues(alpha: center ? 1 : 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = center ? 2.4 : 1.5);
    final b = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    cv.drawLine(const Offset(6, cut + 8), const Offset(cut + 8, 6), b);
    cv.drawLine(Offset(s.width - 10, 10), Offset(s.width - 30, 10), b);
    cv.drawLine(Offset(s.width - 10, 10), Offset(s.width - 10, 30), b);
    cv.drawLine(Offset(10, s.height - 10), Offset(30, s.height - 10), b);
    cv.drawLine(Offset(10, s.height - 10), Offset(10, s.height - 30), b);
  }

  @override
  bool shouldRepaint(covariant _CardFrame o) => o.c != c || o.center != center;
}

class _Hexagon extends CustomPainter {
  _Hexagon(this.c, this.center);
  final Color c;
  final bool center;
  @override
  void paint(Canvas cv, Size s) {
    final r = s.shortestSide / 2;
    final ctr = s.center(Offset.zero);
    Path hex(double rr) {
      final p = Path();
      for (var k = 0; k < 6; k++) {
        final a = math.pi / 3 * k - math.pi / 2;
        final o = ctr + Offset(math.cos(a), math.sin(a)) * rr;
        k == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      return p..close();
    }

    if (center) cv.drawPath(hex(r), Paint()..color = c.withValues(alpha: 0.14));
    cv.drawPath(hex(r - 2), Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3);
    cv.drawPath(hex(r * 0.8), Paint()
      ..color = c.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2);
  }

  @override
  bool shouldRepaint(covariant _Hexagon o) => o.c != c || o.center != center;
}

class _Chev extends StatelessWidget {
  const _Chev(this.left, this.a, this.onTap);
  final bool left;
  final Color a;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        iconSize: 52,
        icon: Icon(left ? Icons.keyboard_double_arrow_left : Icons.keyboard_double_arrow_right, color: a.withValues(alpha: 0.85)),
      );
}

class _BarBtn extends StatelessWidget {
  const _BarBtn(this.t, this.a, this.onTap, {this.left = false});
  final String t;
  final Color a;
  final VoidCallback onTap;
  final bool left;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: CustomPaint(
          painter: _Slant(const Color(0xFF17120E), a.withValues(alpha: 0.6), left),
          child: SizedBox(
            width: 96,
            height: 40,
            child: Center(child: Text(t, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: a))),
          ),
        ),
      );
}

class _Dots extends StatelessWidget {
  const _Dots(this.n, this.i, this.a);
  final int n, i;
  final Color a;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = n == 0 ? 0.0 : ((box.maxWidth - (n - 1) * 5) / n).clamp(6.0, 40.0);
        return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var k = 0; k < n; k++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: EdgeInsets.only(left: k == 0 ? 0 : 5),
              width: k == i ? w * 2.2 : w,
              height: 12,
              decoration: BoxDecoration(color: k == i ? a : const Color(0xFF2A2018), borderRadius: BorderRadius.circular(2)),
            ),
        ]);
      });
}

/// พื้นรังผึ้งจาง ๆ + แสงส้มกลางจอ
class _HexBg extends CustomPainter {
  _HexBg(this.a);
  final Color a;
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF070605));
    c.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = RadialGradient(colors: [a.withValues(alpha: 0.10), a.withValues(alpha: 0)], radius: 0.8)
              .createShader(Offset.zero & s));
    const r = 28.0;
    final w = math.sqrt(3) * r;
    final pen = Paint()
      ..color = a.withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var row = -1; row * r * 1.5 < s.height + r; row++) {
      for (var col = -1; col * w < s.width + w; col++) {
        final cx = col * w + (row.isOdd ? w / 2 : 0), cy = row * r * 1.5;
        final p = Path();
        for (var k = 0; k < 6; k++) {
          final an = math.pi / 3 * k - math.pi / 2;
          final o = Offset(cx + r * math.cos(an), cy + r * math.sin(an));
          k == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
        }
        c.drawPath(p..close(), pen);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HexBg o) => o.a != a;
}
