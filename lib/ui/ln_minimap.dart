import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;

import '../data/mono.dart';
import '../data/hub.dart';
import '../data/native.dart';
import '../i18n.dart';
import 'map_tiles.dart';

/// Didi Launcher: แผนที่เล็ก (ตำแหน่งรถจาก GPS · หมุดลูกศรตามทิศ) · แตะ = เปิดแอปแผนที่ · กดค้าง = ตั้งค่า
class LnMiniMap extends StatefulWidget {
  const LnMiniMap({super.key, required this.hub, required this.onTap, required this.onLong, this.deco, this.onNavTap});
  final DataHub hub;
  final VoidCallback onTap, onLong;
  /// กำลังนำทาง: แตะ = เปิดแอปที่นำทางอยู่ (ชื่อแพ็กเกจ)
  final void Function(String pkg)? onNavTap;
  final Decoration? deco;

  @override
  State<LnMiniMap> createState() => _LnMiniMapState();
}

class _LnMiniMapState extends State<LnMiniMap> {
  Timer? _t;
  static double? _lastLat, _lastLon, _lastHdg; // ตำแหน่งล่าสุด (เปิดกลับมาแล้วไม่ว่าง)

  // ---- นำทางจาก Google Maps (อ่านจากแจ้งเตือน)
  bool _nav = false;
  String _navTitle = '', _navText = '', _navSub = '', _navPkg = '';
  Uint8List? _navIcon;
  int _tickN = 0;

  Future<void> _pollNav() async {
    try {
      final m = await Native.m.invokeMethod<Map<Object?, Object?>>('navInfo');
      if (m == null || !mounted) return;
      _nav = m['ok'] == true && m['active'] == true;
      _navTitle = '${m['title'] ?? ''}';
      _navText = '${m['text'] ?? ''}';
      _navSub = '${m['sub'] ?? ''}';
      _navPkg = '${m['pkg'] ?? ''}';
      final ic = m['icon'];
      if (ic is Uint8List) {
        final o = _navIcon;
        // ภาพลูกศรเปลี่ยนเมื่อไรค่อยถอดใหม่
        if (o == null || o.length != ic.length || (ic.length > 64 && o[ic.length ~/ 2] != ic[ic.length ~/ 2])) _navIcon = ic;
      } else {
        _navIcon = null;
      }
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    widget.hub.lap.view(true); // เปิด GPS ระหว่างโชว์แผนที่
    _pollNav();
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      if (++_tickN % 2 == 0) await _pollNav();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    widget.hub.lap.view(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.hub.settings, lap = widget.hub.lap;
    if (lap.lat != null && lap.lon != null) {
      _lastLat = lap.lat;
      _lastLon = lap.lon;
      if (lap.heading != null) _lastHdg = lap.heading;
    }
    final fresh = mono().difference(lap.lastFix).inSeconds < 5;
    final st = MapStyle.of(s.lnMapStyle);
    Widget zb(IconData ic, int dz) => Material(
          color: const Color(0xCC111418),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => setState(() => s.lnMapZoom = s.lnMapZoom + dz),
            child: Padding(padding: const EdgeInsets.all(8), child: Icon(ic, color: Colors.white, size: 22)),
          ),
        );
    return GestureDetector(
      onTap: _nav && widget.onNavTap != null && _navPkg.isNotEmpty ? () => widget.onNavTap!(_navPkg) : widget.onTap,
      onLongPress: widget.onLong,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: widget.deco,
        child: Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: Color(0xFF0E1216)),
          if (_lastLat != null)
            RepaintBoundary(
              child: CustomPaint(
                painter: _MapPainter(st, _lastLat!, _lastLon!, _lastHdg, s.lnMapZoom, fresh),
              ),
            ),
          if (_lastLat == null)
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.satellite_alt_outlined, color: Color(0xFF8A96A3), size: 36),
                const SizedBox(height: 6),
                Text(lap.err.isNotEmpty ? lap.err : 'รอสัญญาณ GPS...', textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF8A96A3), fontSize: 15)),
              ]),
            ),
          if (_nav)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                color: const Color(0xE6127A5E),
                child: Row(children: [
                  if (_navIcon != null)
                    Image.memory(_navIcon!, width: 40, height: 40, gaplessPlayback: true, filterQuality: FilterQuality.medium)
                  else
                    const Icon(Icons.navigation_rounded, color: Colors.white, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(_navTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
                      if (_navText.isNotEmpty)
                        Text(_navText, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFDDF5EC), fontSize: 13)),
                      if (_navSub.isNotEmpty)
                        Text(_navSub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFBFE8D9), fontSize: 12)),
                    ]),
                  ),
                ]),
              ),
            ),
          if (!_nav)
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xCC111418), borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle, size: 9, color: fresh ? const Color(0xFF2BD96B) : const Color(0xFFFFB000)),
                const SizedBox(width: 6),
                Text(fresh && lap.gpsKmh != null ? '${lap.gpsKmh!.round()} km/h' : 'แผนที่', style: const TextStyle(color: Colors.white, fontSize: 13)),
              ]),
            ),
          ),
          Positioned(right: 8, bottom: 8, child: Column(mainAxisSize: MainAxisSize.min, children: [zb(Icons.add, 1), const SizedBox(height: 6), zb(Icons.remove, -1)])),
          if (st.attr.isNotEmpty)
            Positioned(left: 8, bottom: 4, child: Text(st.attr, style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 9))),
        ]),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.st, this.lat, this.lon, this.hdg, this.zoom, this.fresh) : super(repaint: TileCache.i);
  final MapStyle st;
  final double lat, lon;
  final double? hdg;
  final int zoom;
  final bool fresh;

  @override
  void paint(Canvas c, Size size) {
    final ctr = merc(lat, lon);
    // ×dpr ไม่จำเป็น: tile ขยายพอดีกรอบ · ยก zoom ขึ้นนิดให้คม
    paintTiles(c, size, st, ctr, math.pow(2, zoom).toDouble());
    final o = Offset(size.width / 2, size.height / 2);
    // หมุดรถ: วงแสง + ลูกศรตามทิศ (ไม่มีทิศ = จุดกลม)
    final col = fresh ? const Color(0xFF2A9DFF) : const Color(0xFF8A96A3);
    c.drawCircle(o, 22, Paint()..color = col.withValues(alpha: 0.18));
    if (hdg == null) {
      c.drawCircle(o, 9, Paint()..color = Colors.white);
      c.drawCircle(o, 7, Paint()..color = col);
      return;
    }
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(hdg! * math.pi / 180);
    final p = ui.Path()
      ..moveTo(0, -16)
      ..lineTo(11, 12)
      ..lineTo(0, 6)
      ..lineTo(-11, 12)
      ..close();
    c.drawShadow(p, Colors.black, 4, false);
    c.drawPath(p, Paint()..color = Colors.white);
    c.drawPath(p, Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round);
    c.restore();
  }

  @override
  bool shouldRepaint(_MapPainter o) => o.lat != lat || o.lon != lon || o.hdg != hdg || o.zoom != zoom || o.st != st || o.fresh != fresh;
}
