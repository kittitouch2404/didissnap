import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;

import '../data/hub.dart';
import '../data/laptimer.dart' show GeoProj, fmtLap;
import '../data/telemetry.dart';
import '../i18n.dart';
import '../platform_info.dart';
import 'ui_theme.dart';

// ======================================================================
//  ตั้งค่า Telemetry (ใช้ทั้งรถและพิท)
// ======================================================================
Future<void> showTeleSettings(BuildContext context, DataHub hub) {
  final s = hub.settings;
  final host = TextEditingController(text: s.teleHost);
  final port = TextEditingController(text: '${s.telePort}');
  final user = TextEditingController(text: s.teleUser);
  final pass = TextEditingController(text: s.telePass);
  final car = TextEditingController(text: s.teleCar);
  return showDialog<void>(
    context: context,
    builder: (ctx) => ListenableBuilder(
      listenable: Listenable.merge([s, hub.tele]),
      builder: (ctx, _) => AlertDialog(
        title: Text(kDesktop ? 'Telemetry · รับค่าสดจากรถ (พิท)' : 'Telemetry · ส่งค่าสดไปพิท'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (!kDesktop)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('ส่งค่าสดไปพิท'),
                  subtitle: const Text('ต้องมีเน็ตในรถ (ซิมในวิทยุ หรือฮอตสปอตมือถือ)'),
                  value: s.teleOn,
                  onChanged: (v) => s.teleOn = v,
                ),
              Row(children: [
                Expanded(
                  flex: 3,
                  child: TextField(controller: host, decoration: InputDecoration(labelText: tr('ที่อยู่ broker (MQTT)'), hintText: 'xxxx.ala.asia-southeast1.emqxsl.com')),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(controller: port, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('พอร์ต'))),
                ),
              ]),
              TextField(controller: user, decoration: InputDecoration(labelText: tr('ชื่อผู้ใช้'))),
              TextField(controller: pass, obscureText: true, decoration: InputDecoration(labelText: tr('รหัสผ่าน'))),
              TextField(controller: car, decoration: InputDecoration(labelText: tr('รหัสรถ (ใส่ให้ตรงกันทั้งรถและพิท)'))),
              if (!kDesktop) ...[
                const SizedBox(height: 8),
                Row(children: [
                  const Text('ส่ง '),
                  DropdownButton<int>(
                    value: s.teleHz,
                    items: [for (final h in const [1, 2, 5, 10]) DropdownMenuItem(value: h, child: Text('$h'))],
                    onChanged: (v) => s.teleHz = v ?? 5,
                  ),
                  const Text(' ครั้ง/วินาที'),
                ]),
              ],
              const SizedBox(height: 10),
              Text('${tr('สถานะ')}: ${tr(hub.tele.status)}${!kDesktop && hub.tele.connected ? ' · ${tr('ส่งแล้ว')} ${hub.tele.sent}' : ''}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: hub.tele.connected ? const Color(0xFF4CD964) : Colors.orangeAccent)),
              if (hub.tele.hint.isNotEmpty)
                Text(tr(hub.tele.hint), style: const TextStyle(fontSize: 12, color: Colors.orangeAccent)),
              const SizedBox(height: 8),
              const Text(
                  'วิธีเตรียม (ครั้งเดียว): สมัคร EMQX Cloud → สร้าง Deployment แบบ Serverless (ฟรี)\n'
                  'Access Control → Authentication เพิ่มชื่อผู้ใช้/รหัสผ่าน · เอา "Address" จากหน้า Overview มาใส่ช่องที่อยู่ (xxxx.emqxsl.com) · พอร์ต 8883\n'
                  'ใช้ข้อมูลชุดเดียวกันทั้งรถและพิท · ฟรีเดือนละ 1 GB (ส่ง 5 ครั้ง/วิ ≈ 7 MB/ชม.) · log เต็มยังบันทึกในรถครบ แม้สัญญาณหลุด',
                  style: TextStyle(fontSize: 12, color: Colors.white60)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด')),
          FilledButton(
            onPressed: () {
              s.teleHost = host.text;
              s.telePort = int.tryParse(port.text.trim()) ?? 8883;
              s.teleUser = user.text;
              s.telePass = pass.text;
              s.teleCar = car.text;
              car.text = s.teleCar;
            },
            child: const Text('บันทึก + เชื่อมต่อ'),
          ),
        ],
      ),
    ),
  );
}

// ======================================================================
//  ข้อความจากพิท บนจอในรถ (เต็มจอ 8 วินาที · แตะ = ปิด)
// ======================================================================
class PitMessageOverlay extends StatefulWidget {
  const PitMessageOverlay({super.key});
  @override
  State<PitMessageOverlay> createState() => _PitMessageOverlayState();
}

class _PitMessageOverlayState extends State<PitMessageOverlay> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    pitMessage.addListener(_on);
  }

  void _on() {
    _t?.cancel();
    _t = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() {});
    });
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    pitMessage.removeListener(_on);
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = pitMessage.value;
    if (m == null || m.$1.isEmpty || DateTime.now().difference(m.$2).inSeconds >= 8) return const SizedBox.shrink();
    return GestureDetector(
      onTap: () => pitMessage.value = null,
      child: Container(
        color: const Color(0xF5FF7A1A),
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 32),
        child: Column(children: [
          const Text('PIT', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Colors.black54, letterSpacing: 6)),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Text(m.$1,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 96, fontWeight: FontWeight.w900, color: Colors.black, height: 1.15)),
                ),
              ),
            ),
          ),
          const Text('แตะเพื่อปิด', style: TextStyle(fontSize: 18, color: Colors.black54)),
        ]),
      ),
    );
  }
}

// ======================================================================
//  หน้า Pit (โปรแกรม Windows): เวลารอบสด · แผนที่ · ค่ารถ · กราฟ · ส่งข้อความหาคนขับ
// ======================================================================
class PitPage extends StatefulWidget {
  const PitPage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<PitPage> createState() => _PitPageState();
}

class _PitPageState extends State<PitPage> {
  Telemetry get t => widget.hub.tele;
  Timer? _tick;
  final _msg = TextEditingController();
  final _graph = <String>{'RPM', 'SPEED', 'TPS'};

  @override
  void initState() {
    super.initState();
    t.setPit(true);
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    t.setPit(false);
    super.dispose();
  }

  void _send(String m) {
    if (m.trim().isEmpty) return;
    t.sendToDriver(m.trim());
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text('${tr('ส่งถึงคนขับ')}: $m')));
  }

  @override
  Widget build(BuildContext context) {
    final f = t.last;
    final age = f == null ? null : DateTime.now().difference(f.at).inMilliseconds / 1000;
    final live = age != null && age < 2.5;
    final lap = f?.lap;
    return Scaffold(
      backgroundColor: Ui.bg,
      appBar: AppBar(
        backgroundColor: Ui.panel,
        title: Text('PIT · ${widget.hub.settings.teleCar}'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                f == null
                    ? tr(t.status)
                    : live
                        ? '● LIVE'
                        : '${tr('สัญญาณหลุด')} ${(age ?? 0).toStringAsFixed(0)} s',
                style: TextStyle(fontWeight: FontWeight.w800, color: live ? const Color(0xFF4CD964) : Colors.orangeAccent),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              ),
            ),
          ),
          IconButton(tooltip: tr('ล้างกราฟ / เส้นทาง'), icon: const Icon(Icons.layers_clear), onPressed: t.clearPit),
          IconButton(tooltip: tr('ตั้งค่า Telemetry'), icon: const Icon(Icons.settings), onPressed: () => showTeleSettings(context, widget.hub)),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            flex: 6,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(width: 300, child: _lapPanel(lap)),
              const SizedBox(width: 8),
              Expanded(child: _panel('แผนที่', CustomPaint(painter: _TrailPainter(t.trail, lap?['ln'])))),
              const SizedBox(width: 8),
              SizedBox(width: 360, child: _values(f)),
            ]),
          ),
          const SizedBox(height: 8),
          Expanded(flex: 3, child: _panel('กราฟ (ล่าสุด 60 วินาที · คลิกชื่อค่าทางขวาเพื่อเลือก)', CustomPaint(painter: _PitGraph(t.frames, _graph.toList())))),
          const SizedBox(height: 8),
          _msgBar(),
        ]),
      ),
    );
  }

  Widget _panel(String title, Widget child) => Container(
        decoration: BoxDecoration(color: Ui.panel, border: Border.all(color: Ui.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Ui.header(title),
          Expanded(child: child),
        ]),
      );

  Widget _lapPanel(Map<String, dynamic>? lap) {
    final cur = lap?['cur'] as int?;
    final d = (lap?['d'] as num?)?.toDouble();
    final ld = (lap?['ld'] as num?)?.toDouble();
    Widget kv(String k, String v, {Color? c}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(child: Text(k, style: TextStyle(color: Ui.text3))),
            Text(v, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c ?? Ui.text)),
          ]),
        );
    return _panel(
      lap == null ? 'เวลารอบ (รถยังไม่กด START)' : 'เวลารอบ · ${lap['trk'] ?? ''}',
      ListView(padding: const EdgeInsets.all(10), children: [
        Text(lap == null ? '--:--.--' : (cur == null ? 'OUT LAP' : fmtLap(cur)),
            style: TextStyle(fontSize: 46, fontWeight: FontWeight.w900, fontFamily: Ui.numFont, color: Ui.text)),
        if (d != null)
          Text('${d >= 0 ? '+' : '−'}${d.abs().toStringAsFixed(2)}',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: d <= 0 ? const Color(0xFF4CD964) : const Color(0xFFFF5A5A))),
        const SizedBox(height: 8),
        kv('รอบที่', '${lap?['n'] ?? '-'}'),
        kv('รอบล่าสุด', fmtLap(lap?['last'] as int?),
            c: ld == null ? null : (ld <= 0 ? const Color(0xFF4CD964) : const Color(0xFFFF5A5A))),
        kv('ดีสุด', fmtLap(lap?['best'] as int?), c: const Color(0xFF8FD3FF)),
        kv('ช่วง (sector)', lap == null ? '-' : 'S${(lap['sec'] as int? ?? 0) + 1}'),
        const Divider(),
        for (final l in t.laps.reversed)
          Row(children: [
            SizedBox(width: 40, child: Text('L${l['n']}', style: TextStyle(color: Ui.text3))),
            Expanded(child: Text(fmtLap(l['ms'] as int?), style: const TextStyle(fontWeight: FontWeight.w700))),
            Text('${l['top']} km/h', style: TextStyle(color: Ui.text3)),
          ]),
      ]),
    );
  }

  Widget _values(TeleFrame? f) {
    final v = f?.v ?? const {};
    return _panel(
      'ค่ารถสด',
      v.isEmpty
          ? Center(child: Text(f == null ? 'ยังไม่ได้รับค่าจากรถ' : 'รถยังไม่ได้ต่อ OBD', style: TextStyle(color: Ui.text3)))
          : ListView(padding: const EdgeInsets.all(6), children: [
              for (final e in v.entries)
                InkWell(
                  onTap: () => setState(() => _graph.contains(e.key) ? _graph.remove(e.key) : _graph.add(e.key)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                    child: Row(children: [
                      Icon(_graph.contains(e.key) ? Icons.show_chart : Icons.remove, size: 16, color: _graph.contains(e.key) ? _colOf(e.key) : Ui.text3),
                      const SizedBox(width: 6),
                      Expanded(child: Text(e.key, style: TextStyle(color: Ui.text2))),
                      Text('${e.value}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, fontFamily: Ui.numFont, color: Ui.text)),
                    ]),
                  ),
                ),
            ]),
    );
  }

  Color _colOf(String k) => _kCols[_graph.toList().indexOf(k) % _kCols.length];

  Widget _msgBar() {
    Widget b(String m, Color c) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: FilledButton(style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.black), onPressed: () => _send(m), child: Text(m)),
        );
    return Row(children: [
      Text('${tr('ส่งถึงคนขับ')}: ', style: TextStyle(color: Ui.text2)),
      b('BOX', const Color(0xFFFF7A1A)),
      b('PUSH', const Color(0xFF4CD964)),
      b('SLOW', const Color(0xFFFFE14D)),
      b('น้ำร้อน ผ่อน', const Color(0xFFFF5A5A)),
      b('LAST LAP', const Color(0xFF8FD3FF)),
      Expanded(
        child: TextField(
          controller: _msg,
          decoration: InputDecoration(isDense: true, hintText: tr('พิมพ์ข้อความเอง แล้วกด Enter')),
          onSubmitted: (v) {
            _send(v);
            _msg.clear();
          },
        ),
      ),
    ]);
  }
}

const _kCols = [Color(0xFFFF9F1C), Color(0xFF4CC9F0), Color(0xFF8BD346), Color(0xFFFF5D8F), Color(0xFFC77DFF), Color(0xFFFFE14D)];

class _TrailPainter extends CustomPainter {
  _TrailPainter(this.pts, this.line);
  final List<List<double>> pts;
  final Object? line;

  @override
  void paint(Canvas c, Size sz) {
    if (pts.length < 2) {
      final tp = TextPainter(text: TextSpan(text: tr('รอสัญญาณ GPS จากรถ'), style: TextStyle(color: Ui.text3)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset((sz.width - tp.width) / 2, (sz.height - tp.height) / 2));
      return;
    }
    final pr = GeoProj(pts.first[0], pts.first[1]);
    final xy = [for (final p in pts) pr.xy(p[0], p[1])];
    var minX = xy.first.dx, maxX = minX, minY = xy.first.dy, maxY = minY;
    for (final o in xy) {
      minX = math.min(minX, o.dx);
      maxX = math.max(maxX, o.dx);
      minY = math.min(minY, o.dy);
      maxY = math.max(maxY, o.dy);
    }
    final w = math.max(maxX - minX, 20.0), h = math.max(maxY - minY, 20.0);
    final k = math.min((sz.width - 20) / w, (sz.height - 20) / h);
    Offset m(Offset o) => Offset(10 + (o.dx - minX) * k + (sz.width - 20 - w * k) / 2, sz.height - 10 - (o.dy - minY) * k - (sz.height - 20 - h * k) / 2);
    final path = Path()..moveTo(m(xy.first).dx, m(xy.first).dy);
    for (final o in xy.skip(1)) {
      path.lineTo(m(o).dx, m(o).dy);
    }
    c.drawPath(path, Paint()
      ..color = Ui.text3
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
    final ln = line;
    if (ln is List && ln.length >= 2) {
      final o = m(pr.xy((ln[0] as num).toDouble(), (ln[1] as num).toDouble()));
      c.drawCircle(o, 6, Paint()..color = Colors.white);
    }
    c.drawCircle(m(xy.last), 7, Paint()..color = Ui.accent);
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => true;
}

class _PitGraph extends CustomPainter {
  _PitGraph(this.frames, this.keys);
  final List<TeleFrame> frames;
  final List<String> keys;

  @override
  void paint(Canvas c, Size sz) {
    if (frames.isEmpty) return;
    final end = frames.last.at;
    final from = end.subtract(const Duration(seconds: 60));
    final fs = frames.where((f) => f.at.isAfter(from)).toList();
    for (var j = 0; j < keys.length; j++) {
      final k = keys[j];
      double? lo, hi;
      for (final f in fs) {
        final v = (f.v[k] as num?)?.toDouble();
        if (v == null) continue;
        lo = lo == null ? v : math.min(lo, v);
        hi = hi == null ? v : math.max(hi, v);
      }
      if (lo == null || hi == null) continue;
      if (hi - lo < 1e-6) {
        hi += 1;
        lo -= 1;
      }
      final col = _kCols[j % _kCols.length];
      final p = Path();
      var first = true;
      for (final f in fs) {
        final v = (f.v[k] as num?)?.toDouble();
        if (v == null) continue;
        final x = (1 - end.difference(f.at).inMilliseconds / 60000) * sz.width;
        final y = sz.height - 4 - (v - lo) / (hi - lo) * (sz.height - 8);
        if (first) {
          p.moveTo(x, y);
          first = false;
        } else {
          p.lineTo(x, y);
        }
      }
      c.drawPath(p, Paint()
        ..color = col
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8);
      final last = (fs.lastWhere((f) => f.v[k] != null, orElse: () => fs.last).v[k]);
      final tp = TextPainter(text: TextSpan(text: '$k ${last ?? '-'}', style: TextStyle(fontSize: 12, color: col)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset(6, 4 + j * 15.0));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => true;
}
