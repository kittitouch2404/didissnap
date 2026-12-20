import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;

import '../data/hub.dart';
import '../data/laptimer.dart' show fmtLap, GeoProj;
import '../data/telemetry.dart';
import '../i18n.dart';
import '../platform_info.dart';
import '../settings.dart' show kPitQuickDef;
import 'lap_page.dart' show MapStyleButton;
import 'lap_compose_page.dart';
import 'live_video.dart';
import 'map_tiles.dart';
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
  final cid = TextEditingController(text: s.teleClientId);
  final showPw = ValueNotifier(false);
  // ปุ่มลัดเลือกเซิร์ฟเวอร์ → เติมที่อยู่ + พอร์ตให้
  void preset(String h, int p) {
    host.text = h;
    port.text = '$p';
  }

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
                  subtitle: const Text('ต้องมีเน็ตในรถ (ซิมในวิทยุ หรือฮอตสปอตมือถือ) · ปิดเองทุกครั้งที่เปิดแอปใหม่ จะใช้ค่อยกดเปิด'),
                  value: s.teleOn,
                  onChanged: (v) => s.teleOn = v,
                ),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ActionChip(label: const Text('flespi'), onPressed: () => preset('mqtt.flespi.io', 8883)),
                ActionChip(label: const Text('NETPIE (ไทย)'), onPressed: () => preset('mqtt.netpie.io', 1884)),
                ActionChip(label: const Text('HiveMQ'), onPressed: () => preset('xxxx.s1.eu.hivemq.cloud', 8883)),
                ActionChip(label: const Text('EMQX'), onPressed: () => preset('baae2e1a.ala.asia-southeast1.emqxsl.com', 8883)),
              ]),
              Row(children: [
                Expanded(
                  flex: 3,
                  child: TextField(controller: host, decoration: InputDecoration(labelText: tr('ที่อยู่ broker (MQTT)'), hintText: 'mqtt.flespi.io · mqtt.netpie.io · xxxx.hivemq.cloud')),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(controller: port, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('พอร์ต'))),
                ),
              ]),
              TextField(controller: user, decoration: InputDecoration(labelText: tr('ชื่อผู้ใช้ / Token'))),
              ValueListenableBuilder<bool>(
                valueListenable: showPw,
                builder: (_, show, __) => TextField(
                  controller: pass,
                  obscureText: !show,
                  decoration: InputDecoration(
                    labelText: tr('รหัสผ่าน / Secret'),
                    suffixIcon: IconButton(
                      tooltip: tr(show ? 'ซ่อนรหัส' : 'ดูรหัส'),
                      icon: Icon(show ? Icons.visibility_off : Icons.visibility, size: 20),
                      onPressed: () => showPw.value = !show,
                    ),
                  ),
                ),
              ),
              // พิมพ์ตอนแป้นเป็นภาษาไทย = ได้ตัวอักษรไทยแทน (ช่องรหัสซ่อนไว้ มองไม่เห็น) → เตือน
              ListenableBuilder(
                listenable: Listenable.merge([user, pass]),
                builder: (_, __) => RegExp(r'[^\x20-\x7E]').hasMatch(user.text + pass.text)
                    ? Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(tr('มีตัวอักษรไทย/พิเศษในชื่อผู้ใช้หรือรหัส — แป้นพิมพ์อาจเป็นภาษาไทยอยู่ (กด ~ หรือ Alt+Shift เปลี่ยนเป็น EN แล้วพิมพ์ใหม่)'),
                            style: const TextStyle(fontSize: 12, color: Colors.orangeAccent, fontWeight: FontWeight.w700)),
                      )
                    : const SizedBox.shrink(),
              ),
              TextField(controller: cid, decoration: InputDecoration(labelText: tr('Client ID (เฉพาะ NETPIE · คนละอันระหว่างรถกับพิท)'))),
              TextField(controller: car, decoration: InputDecoration(labelText: tr('รหัสรถ (ใส่ให้ตรงกันทั้งรถและพิท)'))),
              if (!kDesktop) ...[
                const SizedBox(height: 8),
                Row(children: [
                  const Text('ส่ง '),
                  DropdownButton<int>(
                    value: () {
                      final opts = Telemetry.teleCapped(s.teleHost) ? const [2, 4, 6] : const [2, 5, 10];
                      return opts.lastWhere((o) => o <= s.teleHz, orElse: () => opts.first);
                    }(),
                    items: [
                      for (final h in Telemetry.teleCapped(s.teleHost) ? const [2, 4, 6] : const [2, 5, 10])
                        DropdownMenuItem(value: h, child: Text('$h'))
                    ],
                    onChanged: (v) => s.teleHz = v ?? 6,
                  ),
                  const Text(' ครั้ง/วินาที'),
                ]),
                if (Telemetry.teleCapped(s.teleHost))
                  const Text('สูงสุด 6 — EMQX Serverless รับได้ 10 ข้อความ/วินาที/คัน เกินแล้วดีเลย์สะสม', style: TextStyle(fontSize: 12, color: Colors.white54)),
              ],
              const SizedBox(height: 10),
              Text('${tr('สถานะ')}: ${tr(hub.tele.status)}${!kDesktop && hub.tele.connected ? ' · ${tr('ส่งแล้ว')} ${hub.tele.sent}' : ''}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: hub.tele.connected ? const Color(0xFF4CD964) : Colors.orangeAccent)),
              if (hub.tele.hint.isNotEmpty)
                Text(tr(hub.tele.hint), style: const TextStyle(fontSize: 12, color: Colors.orangeAccent)),
              const SizedBox(height: 8),
              Text(tr(_teleHelp(s.teleHost)), style: const TextStyle(fontSize: 12, color: Colors.white60)),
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
              s.teleClientId = cid.text;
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

String _teleHelp(String h) {
  if (langEn.value) return _teleHelpEn(h);
  if (Telemetry.teleNetpie(h)) {
    return 'NETPIE (เซิร์ฟเวอร์ในไทย · ฟรี 9 ล้านข้อความ/เดือน · 10 อุปกรณ์)\n'
        '1) netpie.io → สร้าง Project → สร้าง Device 2 ตัว (รถ 1 · พิท 1) แล้วจับไว้ใน Group เดียวกัน\n'
        '2) แต่ละเครื่องใส่ Client ID / Token / Secret ของ Device ตัวเอง · พอร์ต 1884 (TLS)\n'
        '3) รหัสรถใส่ให้ตรงกันทั้งรถและพิท · ส่ง 10 ครั้ง/วิ ≈ 36,000 ข้อความ/ชม. (ฝั่งพิทรับนับด้วย) · log เต็มยังบันทึกในรถครบ';
  }
  if (Telemetry.teleFlespi(h)) {
    return 'flespi (ฟรี · 20,000 ข้อความ/นาที · 50 การเชื่อมต่อ)\n'
        '1) flespi.io สมัครฟรี → Tokens → สร้าง Token (หรือใช้ Master token ที่มีให้)\n'
        '2) ช่องชื่อผู้ใช้ใส่ Token · รหัสผ่านเว้นว่าง · พอร์ต 8883\n'
        '3) ใช้ Token เดียวกันทั้งรถและพิท · รหัสรถให้ตรงกัน · log เต็มยังบันทึกในรถครบ แม้สัญญาณหลุด';
  }
  return 'วิธีเตรียม (ครั้งเดียว): เลือกปุ่มลัดด้านบน แล้วใส่ชื่อผู้ใช้/รหัสผ่านที่สร้างในเว็บของเซิร์ฟเวอร์นั้น\n'
      'HiveMQ: app.hivemq.com → สร้าง broker แบบ Serverless → Access Management เพิ่มชื่อผู้ใช้/รหัสผ่าน · พอร์ต 8883\n'
      'ใช้ข้อมูลชุดเดียวกันทั้งรถและพิท · log เต็มยังบันทึกในรถครบ แม้สัญญาณหลุด';
}

String _teleHelpEn(String h) {
  if (Telemetry.teleNetpie(h)) {
    return 'NETPIE (servers in Thailand · free 9M messages/month · 10 devices)\n'
        '1) netpie.io → create a Project → create 2 Devices (car + pit) and put them in the same Group\n'
        '2) Each machine uses its own Device Client ID / Token / Secret · port 1884 (TLS)\n'
        '3) Same car ID on car and pit · 10/s ≈ 36,000 messages/hour (pit receive counts too) · full log still saved in the car';
  }
  if (Telemetry.teleFlespi(h)) {
    return 'flespi (free · 20,000 messages/min · 50 connections)\n'
        '1) Sign up at flespi.io → Tokens → create a token (or use the Master token)\n'
        '2) Put the token in Username · leave Password empty · port 8883\n'
        '3) Same token on car and pit · same car ID · full log still saved in the car';
  }
  return 'One-time setup: pick a server button above, then enter the username/password created on that server\'s website\n'
      'HiveMQ: app.hivemq.com → create a Serverless broker → Access Management add credentials · port 8883\n'
      'Same details on car and pit · full log still saved in the car even if signal drops';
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

  // ---- ลูกศรรถบนแผนที่: เดินต่อเองระหว่างจุด GPS + ค่อย ๆ ดึงเข้าตำแหน่งจริง (ไม่กระโดด)
  //  GPS จอรถอัพเดท ~1 ครั้ง/วิ แต่รถส่งค่ามา 6–10 ครั้ง/วิ (ตำแหน่งซ้ำเดิม) → นับเวลาจากตอน "ตำแหน่งเปลี่ยน" ไม่ใช่ตอนรับข้อความ
  List<double>? _fix; // [lat, lon, km/h, hdg] จุด GPS จริงล่าสุด
  DateTime _fixAt = DateTime.now();
  double _eLat = 0, _eLon = 0; // ส่วนต่างที่เหลือจากตำแหน่งที่แสดงอยู่ (จางหายใน ~0.4 วิ)
  DateTime _eAt = DateTime.now();
  double? _hdgShown;

  (double, double) _predict(List<double> g, double dt) {
    if (g.length < 4 || g[2] <= 3) return (g[0], g[1]);
    final d = g[2] / 3.6 * dt.clamp(0.0, 1.6), h = g[3] * math.pi / 180;
    return (g[0] + d * math.cos(h) / 111320, g[1] + d * math.sin(h) / (111320 * math.cos(g[0] * math.pi / 180)));
  }

  /// ตำแหน่ง + ทิศของลูกศรที่จะวาดตอนนี้
  List<double>? _carNow(List<double>? g) {
    if (g == null || g.length < 2) return null;
    final now = DateTime.now();
    double sec(DateTime a) => now.difference(a).inMicroseconds / 1e6;
    final old = _fix;
    if (old == null || old[0] != g[0] || old[1] != g[1]) {
      // จุดใหม่: เก็บว่าเดิมลูกศรอยู่ตรงไหน → ไหลเข้าจุดใหม่แทนการกระโดด
      if (old != null) {
        final (pl, po) = _predict(old, sec(_fixAt));
        final k = math.exp(-sec(_eAt) / 0.4);
        final el = pl + _eLat * k - g[0], eo = po + _eLon * k - g[1];
        final far = (el * 111320).abs() > 80 || (eo * 111320).abs() > 80; // ห่างเกิน 80 ม. = เพิ่งต่อใหม่ → ไปเลย
        _eLat = far ? 0 : el;
        _eLon = far ? 0 : eo;
      }
      _eAt = now;
      _fix = g;
      _fixAt = now;
    }
    final (la, lo) = _predict(g, sec(_fixAt));
    final k = math.exp(-sec(_eAt) / 0.4);
    // ทิศ: หมุนนุ่ม ๆ ทางที่สั้นกว่า
    final ht = g.length >= 4 ? g[3] : 0.0;
    final hs = _hdgShown ?? ht;
    final dh = ((ht - hs + 540) % 360) - 180;
    _hdgShown = (hs + dh * 0.25 + 360) % 360;
    return [la + _eLat * k, lo + _eLon * k, g.length >= 3 ? g[2] : 0, _hdgShown!];
  }

  @override
  void initState() {
    super.initState();
    t.setPit(true);
    _ackSeen = t.ack?.$3;
    t.addListener(_onTele);
    // วาดใหม่ ~30 ครั้ง/วิ: เวลารอบเดินต่อเนื่อง + ลูกศรรถเลื่อนนุ่ม (ประมาณตำแหน่งระหว่างจุด GPS)
    _tick = Timer.periodic(const Duration(milliseconds: 33), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    t.removeListener(_onTele);
    t.setPit(false);
    super.dispose();
  }

  // ---------- สั่งจับเวลาจากพิท ----------
  DateTime? _ackSeen;
  final _xf = _MapXf();

  /// รถตอบคำสั่งกลับมา → โชว์แถบแจ้ง
  void _onTele() {
    final a = t.ack;
    if (a == null || a.$3 == _ackSeen || !mounted) return;
    _ackSeen = a.$3;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 3),
      backgroundColor: a.$2 ? const Color(0xFF1E7D3A) : const Color(0xFFB3261E),
      content: Text('${tr('รถ')}: ${tr(a.$1)}'),
    ));
  }

  Future<bool> _ask(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ตกลง')),
          ],
        ),
      ) ??
      false;

  Future<void> _cmd(String c, {double? lat, double? lon, double? hdg, bool timing = false}) async {
    if (c == 'stop' && !await _ask(tr('หยุดจับเวลา?'), tr('จบ session ในรถ และบันทึกไฟล์รอบ'))) return;
    if (c == 'line' && timing && !await _ask(tr('ตั้งเส้นสตาร์ตใหม่?'), tr('รอบที่กำลังวิ่งจะเริ่มนับใหม่ตอนผ่านเส้นใหม่'))) return;
    if (c == 'clrsplit' && !await _ask(tr('ล้างจุดแบ่ง sector?'), tr('ลบจุดแบ่งทั้งหมดของสนามนี้ในรถ'))) return;
    if (c == 'relink' && !await _ask(tr('รีเซ็ต Superlink ในรถ?'), tr('Superlink จะรีสตาร์ต แล้วแอปในรถต่อใหม่เอง (ค่ารถหายไปประมาณ 5–10 วินาที)'))) return;
    final at = DateTime.now();
    t.sendCmd(c, lat: lat, lon: lon, hdg: hdg);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text(tr('ส่งคำสั่งแล้ว รอรถตอบ…'))));
    // ไม่มีคำตอบใน 6 วิ → บอกสาเหตุที่น่าจะเป็น
    Future.delayed(const Duration(seconds: 6), () {
      final a = t.ack;
      if (!mounted || (a != null && !a.$3.isBefore(at))) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 6),
        backgroundColor: const Color(0xFFB3261E),
        content: Text(tr('รถไม่ตอบคำสั่ง — อัพแอปในรถเป็น v1.0.57 ขึ้นไป และเช็กว่าหน้า PIT ยังขึ้น ● LIVE')),
      ));
    });
  }

  /// คลิกบนแผนที่ → หาจุดบนเส้นทางที่ใกล้สุด → ตั้งเส้นสตาร์ต / จุดแบ่ง ตรงนั้น
  Future<void> _mapTap(TapUpDetails e, bool live, bool timing) async {
    final tr0 = t.trail;
    if (!live || tr0.length < 5 || _xf.sc <= 0) return;
    var bi = -1;
    var bd = 28.0; // px
    for (var i = 0; i < tr0.length; i++) {
      final q = _xf.m(merc(tr0[i][0], tr0[i][1]));
      final d = (q - e.localPosition).distance;
      if (d < bd) {
        bd = d;
        bi = i;
      }
    }
    if (bi < 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('คลิกบนเส้นทางที่รถวิ่งผ่าน (ต้องรู้ทิศที่วิ่ง)'))));
      return;
    }
    // ทิศจากจุดก่อน/หลัง (ห่างกันพอ)
    final p = tr0[bi];
    var a = bi, b = bi;
    final pr = GeoProj(p[0], p[1]);
    while (a > 0 && pr.xy(tr0[a][0], tr0[a][1]).distance < 8) {
      a--;
    }
    while (b < tr0.length - 1 && pr.xy(tr0[b][0], tr0[b][1]).distance < 8) {
      b++;
    }
    final v = pr.xy(tr0[b][0], tr0[b][1]) - pr.xy(tr0[a][0], tr0[a][1]);
    if (v.distance < 5) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('จุดนี้รถจอดนิ่ง ไม่รู้ทิศ — เลือกจุดที่รถวิ่งผ่าน'))));
      return;
    }
    final hdg = (math.atan2(v.dx, v.dy) * 180 / math.pi + 360) % 360;
    final box = context.findRenderObject() as RenderBox?;
    final g = e.globalPosition;
    final sz = box?.size ?? const Size(2000, 1200);
    final pick = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(g.dx, g.dy, sz.width - g.dx, sz.height - g.dy),
      items: [
        PopupMenuItem(value: 'line', child: Text(tr('ตั้งเส้นสตาร์ต / เส้นชัย ตรงนี้'))),
        PopupMenuItem(value: 'split', child: Text(tr('เพิ่มจุดแบ่ง sector ตรงนี้'))),
      ],
    );
    if (pick == null) return;
    await _cmd(pick, lat: p[0], lon: p[1], hdg: hdg, timing: timing);
  }

  /// ปุ่มสั่งจับเวลาในรถ
  Widget _ctrl(bool live, bool timing, bool hasLine) {
    ButtonStyle st(Color c) => OutlinedButton.styleFrom(
        foregroundColor: c, side: BorderSide(color: c.withValues(alpha: 0.6)), visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: timing
              ? OutlinedButton.icon(
                  style: st(const Color(0xFFFF5A5A)),
                  onPressed: live ? () => _cmd('stop') : null,
                  icon: const Icon(Icons.stop, size: 18),
                  label: const Text('STOP'))
              : FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1E9E4A), visualDensity: VisualDensity.compact),
                  onPressed: live ? () => _cmd('start') : null,
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: const Text('START')),
        ),
      ]),
      const SizedBox(height: 4),
      Wrap(spacing: 4, runSpacing: 4, children: [
        OutlinedButton(
            style: st(Colors.white70),
            onPressed: live ? () => _cmd('line', timing: timing) : null,
            child: Text(tr('ตั้งเส้นสตาร์ต (ที่รถ)'), style: const TextStyle(fontSize: 12))),
        OutlinedButton(
            style: st(Colors.white70),
            onPressed: live && hasLine ? () => _cmd('split') : null,
            child: Text(tr('+ จุดแบ่ง (ที่รถ)'), style: const TextStyle(fontSize: 12))),
        OutlinedButton(
            style: st(Colors.white54),
            onPressed: live && hasLine ? () => _cmd('clrsplit') : null,
            child: Text(tr('ล้างจุดแบ่ง'), style: const TextStyle(fontSize: 12))),
        OutlinedButton.icon(
            style: st(const Color(0xFFFFB020)),
            onPressed: live ? () => _cmd('relink') : null,
            icon: const Icon(Icons.restart_alt, size: 16),
            label: Text(tr('รีเซ็ต Superlink'), style: const TextStyle(fontSize: 12))),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(tr('หรือคลิกบนเส้นทางในแผนที่ เพื่อตั้งเส้น/จุดแบ่งตรงนั้น'), style: TextStyle(fontSize: 11, color: Ui.text3)),
      ),
      if (live && t.last?.j['cv'] == null)
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(tr('แอปในรถรุ่นเก่า ยังรับคำสั่งจากพิทไม่ได้ — อัพเป็น v1.0.57 ขึ้นไป'),
              style: const TextStyle(fontSize: 11.5, color: Colors.orangeAccent, fontWeight: FontWeight.w700)),
        ),
      const Divider(),
    ]);
  }

  void _send(String m) {
    if (m.trim().isEmpty) return;
    t.sendToDriver(m.trim());
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text('${tr('ส่งถึงคนขับ')}: $m')));
  }

  /// แถบบันทึก log: ● REC · ชื่อไฟล์ · จำนวนแถว · ไฟล์ใหม่ · เปิดโฟลเดอร์
  Widget _recBar() {
    final on = t.recOn, rec = t.recording;
    final name = (rec ? t.logFile : t.lastLogFile).split(RegExp(r'[\\/]')).last;
    final red = const Color(0xFFFF3B30);
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: Ui.panel, borderRadius: BorderRadius.circular(8)),
      child: Row(children: [
        Tooltip(
          message: tr(on ? 'กดเพื่อหยุดบันทึก' : 'กดเพื่อเริ่มบันทึก'),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => t.setRec(!on),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: on ? red.withValues(alpha: rec ? 0.22 : 0.10) : Colors.white10,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: on ? red : Colors.white24),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(on ? Icons.fiber_manual_record : Icons.stop_circle_outlined, size: 16, color: on ? (rec ? red : red.withValues(alpha: 0.5)) : Colors.white54),
                const SizedBox(width: 6),
                Text(on ? 'REC' : tr('หยุดบันทึก'), style: TextStyle(fontWeight: FontWeight.w900, color: on ? red : Colors.white70)),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            !on
                ? (name.isEmpty ? tr('ไม่ได้บันทึก log') : '${tr('ไฟล์ล่าสุด')}: $name')
                : rec
                    ? '$name  ·  ${t.logRows} ${tr('แถว')}'
                    : tr('รอค่าจากรถ… จะเริ่มบันทึกเองเมื่อค่าเข้ามา'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: rec ? Colors.white : Colors.white60, fontSize: 13),
          ),
        ),
        if (on)
          TextButton.icon(
            onPressed: rec ? t.newLog : null,
            icon: const Icon(Icons.note_add_outlined, size: 18),
            label: Text(tr('ไฟล์ใหม่')),
          ),
        TextButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LapComposePage(hub: widget.hub))),
          icon: const Icon(Icons.compare_arrows, size: 18),
          label: Text(tr('เทียบรอบ')),
        ),
        TextButton.icon(
          onPressed: t.openLogFolder,
          icon: const Icon(Icons.folder_open, size: 18),
          label: Text(tr('เปิดโฟลเดอร์')),
        ),
      ]),
    );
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
                        ? '● LIVE${t.delay == null ? '' : ' · ${tr('ดีเลย์')} ${t.delay!.toStringAsFixed(1)} s'}'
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
          _recBar(),
          const SizedBox(height: 8),
          Expanded(
            flex: 6,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(width: 300, child: _lapPanel(lap, live ? f!.at : null, live, (lap?['ln'] ?? f?.j['ln']) != null, f)),
              const SizedBox(width: 8),
              Expanded(
                  child: _panel(
                      'แผนที่',
                      Stack(children: [
                        Positioned.fill(
                            child: GestureDetector(
                                onTapUp: (e) => _mapTap(e, live, lap != null),
                                child: ClipRect(
                                    child: CustomPaint(
                                        painter: _TrailPainter(t.trail, lap?['ln'] ?? f?.j['ln'], MapStyle.of(widget.hub.settings.pitMap), f?.gps,
                                            live ? age : null, f?.j['sp'], _xf, carLL: live ? _carNow(f?.gps) : null))))),
                        Positioned(
                          top: 6,
                          right: 6,
                          child: MapStyleButton(
                              value: widget.hub.settings.pitMap, onChanged: (v) => setState(() => widget.hub.settings.pitMap = v)),
                        ),
                      ]))),
              const SizedBox(width: 8),
              SizedBox(width: 360, child: _values(f)),
            ]),
          ),
          const SizedBox(height: 8),
          Expanded(
              flex: 3,
              child: LayoutBuilder(
                builder: (_, bc) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                      child: _panel('กราฟ (ล่าสุด 60 วินาที · คลิกชื่อค่าทางขวาเพื่อเลือก)',
                          CustomPaint(painter: _PitGraph(t.frames, _graph.toList(), [for (final k in _graph) widget.hub.settings.pitLineW(k)])))),
                  // ช่องดูไลฟ์สดสนาม (Windows · พับเก็บได้) · กว้างตามสัดส่วน 16:9 ของความสูง
                  if (kDesktop) ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      width: widget.hub.settings.pitLiveOpen ? math.min(bc.maxWidth * 0.45, (bc.maxHeight - 32) * 16 / 9) : 30,
                      child: LiveVideoPanel(settings: widget.hub.settings),
                    ),
                  ],
                ]),
              )),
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

  Widget _lapPanel(Map<String, dynamic>? lap, DateTime? at, bool live, bool hasLine, TeleFrame? f) {
    // ชื่อสนาม: เจอแล้ว = ชื่อ · ยังไม่เจอ = Track Search
    final tn = (f?.j['tn'] as String?) ?? (hasLine ? (lap?['trk'] as String?) ?? tr('เจอเส้นสตาร์ตแล้ว') : null);
    // Total time = เวลาตั้งแต่เริ่ม session (คิดจากนาฬิการถ ไม่ขึ้นกับนาฬิกาคอม)
    final st = (lap?['st'] as num?)?.toInt(), ft = (f?.j['t'] as num?)?.toInt();
    int? total;
    if (st != null && ft != null && f != null) total = ft - st + (live ? DateTime.now().difference(f.at).inMilliseconds.clamp(0, 5000).toInt() : 0);
    String hms(int ms) {
      final s = ms ~/ 1000;
      return '${(s ~/ 3600).toString().padLeft(2, '0')}:${(s ~/ 60 % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
    }
    final blink = (DateTime.now().millisecondsSinceEpoch ~/ 600).isEven;
    // เวลารอบเดินต่อเองระหว่างรอค่าถัดไป (ค่าจริงจากรถจะมาแก้ทุกครั้งที่รับ)
    var cur = (lap?['cur'] as num?)?.toInt();
    if (cur != null && at != null) cur += DateTime.now().difference(at).inMilliseconds.clamp(0, 2000).toInt();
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
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: (tn != null ? const Color(0xFF3DDC84) : const Color(0xFFFFB020)).withValues(alpha: 0.12),
            border: Border.all(color: tn != null ? const Color(0xFF3DDC84) : const Color(0xFFFFB020)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(children: [
            Icon(tn != null ? Icons.flag : Icons.travel_explore, size: 18, color: tn != null ? const Color(0xFF3DDC84) : (blink ? const Color(0xFFFFB020) : const Color(0x66FFB020))),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tn ?? 'Track Search…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: tn != null ? const Color(0xFF3DDC84) : const Color(0xFFFFB020))),
            ),
          ]),
        ),
        _ctrl(live, lap != null, hasLine),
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
        kv('Total time', total == null ? '--:--:--' : hms(total)),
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
                      if (_graph.contains(e.key)) _lineWBtn(e.key),
                      Text('${e.value}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, fontFamily: Ui.numFont, color: Ui.text)),
                    ]),
                  ),
                ),
            ]),
    );
  }

  Color _colOf(String k) => _kCols[_graph.toList().indexOf(k) % _kCols.length];

  /// เลือกความหนาเส้นกราฟของค่านี้ (จำไว้)
  Widget _lineWBtn(String k) {
    final s = widget.hub.settings;
    final cur = s.pitLineW(k);
    return PopupMenuButton<double>(
      tooltip: tr('ความหนาเส้น'),
      padding: EdgeInsets.zero,
      iconSize: 18,
      icon: Icon(Icons.line_weight, size: 18, color: _colOf(k)),
      itemBuilder: (_) => [
        for (final (w, n) in const [(1.0, 'บาง'), (1.8, 'ปกติ'), (3.0, 'หนา'), (4.5, 'หนามาก')])
          PopupMenuItem(
            value: w,
            child: Row(children: [
              SizedBox(width: 40, child: Container(height: w, color: _colOf(k))),
              const SizedBox(width: 10),
              Text(n, style: TextStyle(fontWeight: (cur - w).abs() < 0.05 ? FontWeight.w900 : FontWeight.w400)),
            ]),
          ),
      ],
      onSelected: (w) => setState(() => s.setPitLineW(k, w)),
    );
  }

  /// แก้คำบนปุ่มข้อความด่วน (คลิกขวา / กดค้าง) · ว่าง = ซ่อนปุ่มนี้
  Future<void> _editQuick(int i) async {
    final s = widget.hub.settings;
    final c = TextEditingController(text: s.pitQuick[i]);
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${tr('แก้ปุ่มข้อความ')} ${i + 1}'),
        content: SizedBox(
          width: 380,
          child: TextField(
            controller: c,
            autofocus: true,
            maxLength: 40,
            decoration: InputDecoration(helperText: tr('ปล่อยว่าง = ซ่อนปุ่มนี้')),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, kPitQuickDef[i]), child: Text(tr('คืนค่าเดิม'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('บันทึก')),
        ],
      ),
    );
    if (r != null) setState(() => s.setPitQuick(i, r.trim()));
  }

  Widget _msgBar() {
    const cols = [Color(0xFFFF7A1A), Color(0xFF4CD964), Color(0xFFFFE14D), Color(0xFFFF5A5A), Color(0xFF8FD3FF)];
    final q = widget.hub.settings.pitQuick;
    Widget b(int i) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Tooltip(
            message: tr('คลิกขวา / กดค้าง = แก้คำ'),
            waitDuration: const Duration(milliseconds: 800),
            child: GestureDetector(
              onSecondaryTap: () => _editQuick(i),
              onLongPress: () => _editQuick(i),
              child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: cols[i], foregroundColor: Colors.black), onPressed: () => _send(q[i]), child: Text(q[i])),
            ),
          ),
        );
    return Row(children: [
      Text('${tr('ส่งถึงคนขับ')}: ', style: TextStyle(color: Ui.text2)),
      for (var i = 0; i < q.length; i++)
        if (q[i].isNotEmpty) b(i),
      if (q.every((x) => x.isEmpty))
        TextButton(onPressed: () => _editQuick(0), child: Text(tr('+ ปุ่มข้อความ'))),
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

/// การแปลง merc → จุดบนจอของแผนที่ PIT (ใช้ทั้งวาดและคลิก)
class _MapXf {
  Offset cen = Offset.zero;
  double sc = 0;
  Size size = Size.zero;
  Offset m(Offset o) => Offset(size.width / 2 + (o.dx - cen.dx) * sc, size.height / 2 + (o.dy - cen.dy) * sc);
}

class _TrailPainter extends CustomPainter {
  _TrailPainter(this.pts, this.line, this.style, this.now, this.age, this.splits, this.xf, {this.carLL}) : super(repaint: style.isNone ? null : TileCache.i);
  final List<double>? carLL; // [lat, lon, km/h, ทิศ] ตำแหน่งลูกศรที่เกลี่ยแล้ว (หน้าพิทคำนวณให้)
  final Object? splits; // [[lat, lon], …] จุดแบ่ง sector
  final _MapXf xf; // เก็บการแปลงพิกัด ไว้ให้คลิกบนแผนที่
  final List<List<double>> pts;
  final Object? line;
  final MapStyle style;
  final List<double>? now; // [lat, lon, km/h, heading] ล่าสุด
  final double? age; // วินาทีตั้งแต่รับค่าล่าสุด (ไว้ประมาณตำแหน่งต่อ)

  @override
  void paint(Canvas c, Size sz) {
    c.drawRect(Offset.zero & sz, Paint()..color = const Color(0xFF101214));
    if (pts.isEmpty) {
      xf.sc = 0;
      final tp = TextPainter(text: TextSpan(text: tr('รอสัญญาณ GPS จากรถ'), style: TextStyle(color: Ui.text3)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset((sz.width - tp.width) / 2, (sz.height - tp.height) / 2));
      return;
    }
    // Web Mercator: ย่อ/ขยายให้เห็นเส้นทางทั้งหมด (อย่างน้อย ~250 ม.)
    final xy = [for (final p in pts) merc(p[0], p[1])];
    var minX = xy.first.dx, maxX = minX, minY = xy.first.dy, maxY = minY;
    for (final o in xy) {
      minX = math.min(minX, o.dx);
      maxX = math.max(maxX, o.dx);
      minY = math.min(minY, o.dy);
      maxY = math.max(maxY, o.dy);
    }
    final minSpan = 250 / mercMeters(pts.last[0]);
    final w = math.max(maxX - minX, minSpan), h = math.max(maxY - minY, minSpan);
    final sc = math.min((sz.width - 40) / w, (sz.height - 40) / h);
    final cen = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    xf
      ..cen = cen
      ..sc = sc
      ..size = sz;
    Offset m(Offset o) => xf.m(o);
    paintTiles(c, sz, style, cen, sc);
    if (!style.isNone) c.drawRect(Offset.zero & sz, Paint()..color = const Color(0x40000000));
    if (xy.length >= 2) {
      final path = Path()..moveTo(m(xy.first).dx, m(xy.first).dy);
      for (final o in xy.skip(1)) {
        path.lineTo(m(o).dx, m(o).dy);
      }
      c.drawPath(path, Paint()
        ..color = Colors.black54
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5);
      c.drawPath(path, Paint()
        ..color = const Color(0xFFFFD24D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5);
    }
    final ln = line;
    if (ln is List && ln.length >= 2) {
      final o = m(merc((ln[0] as num).toDouble(), (ln[1] as num).toDouble()));
      c.drawCircle(o, 7, Paint()..color = Colors.black);
      c.drawCircle(o, 5, Paint()..color = Colors.white);
    }
    final sp = splits;
    if (sp is List) {
      for (var i = 0; i < sp.length; i++) {
        final x = sp[i];
        if (x is! List || x.length < 2) continue;
        final o = m(merc((x[0] as num).toDouble(), (x[1] as num).toDouble()));
        c.drawCircle(o, 6, Paint()..color = Colors.black);
        c.drawCircle(o, 4.5, Paint()..color = const Color(0xFF8FD3FF));
        final tp = TextPainter(
            text: TextSpan(text: 'S${i + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(blurRadius: 3)])),
            textDirection: TextDirection.ltr)
          ..layout();
        tp.paint(c, o + const Offset(8, -7));
      }
    }
    // รถ: ลูกศรตามทิศ
    var car = m(xy.last);
    // ประมาณตำแหน่งต่อจากจุด GPS ล่าสุด ตามความเร็ว + ทิศ (สูงสุด 1.5 วิ) → ลูกศรไม่กระโดด
    final g = now, a = age, cc = carLL;
    if (cc != null) {
      car = m(merc(cc[0], cc[1]));
    } else if (g != null && g.length >= 4 && a != null && g[2] > 3) {
      final dt = a.clamp(0.0, 1.5).toDouble();
      final dist = g[2] / 3.6 * dt, h = g[3] * math.pi / 180;
      final la = g[0] + dist * math.cos(h) / 111320;
      final lo = g[1] + dist * math.sin(h) / (111320 * math.cos(g[0] * math.pi / 180));
      car = m(merc(la, lo));
    }
    final double hd = (cc != null ? cc[3] : (now != null && now!.length >= 4) ? now![3] : 0.0) * math.pi / 180;
    c.save();
    c.translate(car.dx, car.dy);
    c.rotate(hd);
    final arrow = Path()
      ..moveTo(0, -12)
      ..lineTo(8, 9)
      ..lineTo(0, 4)
      ..lineTo(-8, 9)
      ..close();
    c.drawPath(arrow, Paint()..color = Ui.accent);
    c.drawPath(arrow, Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5);
    c.restore();
    if (now != null && now!.length >= 3) {
      final tp = TextPainter(
          text: TextSpan(text: '${now![2].round()} km/h', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(blurRadius: 3)])),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(c, car + const Offset(12, -8));
    }
    if (!style.isNone) {
      final tp = TextPainter(text: TextSpan(text: style.attr, style: const TextStyle(fontSize: 10, color: Colors.white70)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset(sz.width - tp.width - 6, sz.height - tp.height - 4));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => true;
}

class _PitGraph extends CustomPainter {
  _PitGraph(this.frames, this.keys, this.widths);
  final List<TeleFrame> frames;
  final List<String> keys;
  final List<double> widths; // ความหนาเส้นแยกตามค่า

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
        ..strokeWidth = j < widths.length ? widths[j] : 1.8);
      final last = (fs.lastWhere((f) => f.v[k] != null, orElse: () => fs.last).v[k]);
      final tp = TextPainter(text: TextSpan(text: '$k ${last ?? '-'}', style: TextStyle(fontSize: 12, color: col)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset(6, 4 + j * 15.0));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => true;
}
