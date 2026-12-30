// pixel_page.dart — หน้าเกจตัวละครพิกเซล (เต้นตามรอบเครื่อง) · เฉพาะ Didi Launcher
//  ภาพทั้งหน้าวาดโดยหน้าเว็บในแอป (packages/didi_avatar · assets/pxc · WebGL2) — แอปส่งค่ารถไปให้ ~15 ครั้ง/วินาที
//  แตะ = เปลี่ยนท่าเต้น · กดค้างที่ช่องค่า = เลือกค่า · กดค้างที่ตัวละคร = แต่งตัว
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../data/app_log.dart';
import '../data/hub.dart';
import '../data/native.dart';
import '../data/services.dart' show kGMetrics, metricOn, gInfo, gVal, gDec;
import '../i18n.dart';
import '../settings.dart';
import 'avatar3d_acts.dart' show vrmaProblem;
import 'dash_slots.dart';
import 'live.dart';
import 'ui_theme.dart';

/// ช่องตัวละคร (กดค้าง = เปิดหน้าแต่งตัว)
const kPixelCharSlot = 100;

/// ความกว้างของหน้าเมื่อสูง 300 (ยืดตามสัดส่วนจอ) — สูตรเดียวกับ fit() ในหน้าเว็บ
double pixelWidth(Size z) => z.height <= 0 ? 512 : (300 * (z.width / z.height).clamp(440 / 300, 760 / 300)).roundToDouble();

/// ตำแหน่งช่อง 0-6 (0-2 ช่องเล็ก · 3 กราฟ · 4 ตัวใหญ่ · 5 เกียร์ · 6 แถบบน) — สูตรเดียวกับ slots() ใน engine.js
List<Rect> pixelSlots(double w) {
  final r = w - 238, gw = math.min(110.0, (r * .315).floorToDouble()), t = ((r - 8) / 3).floorToDouble();
  Rect b(double x, double y, double ww, double h) => Rect.fromLTWH(x, y, ww, h);
  return [
    b(232, 187, t, 52), b(236 + t, 187, t, 52), b(240 + t * 2, 187, w - 6 - (240 + t * 2), 52), b(232, 243, r, 52), //
    b(232, 55, r - gw - 4, 128), b(w - 6 - gw, 55, gw, 128), b(6, 5, w - 12, 46),
  ];
}

/// ค่าเดิมของแต่ละช่อง
const _def = ['COOLANT', 'AFR', 'VOLT', 'TPS', 'SPEED', '', 'RPM'];

/// ค่าทุกช่อง + สถานะรถ → JSON ที่หน้าเว็บใช้ · จดตำแหน่งช่องไว้ให้กดค้างด้วย
Map<String, Object?> pixelLive(DataHub hub, Frame f, Size size) {
  final s = hub.settings;
  DashSlots.begin('pixel', size);
  final w = pixelWidth(size), k = math.min(size.width / w, size.height / 300), ox = (size.width - w * k) / 2, oy = (size.height - 300 * k) / 2;
  Rect on(Rect r) => Rect.fromLTWH(ox + r.left * k, oy + r.top * k, r.width * k, r.height * k);
  DashSlots.reg(kPixelCharSlot, on(const Rect.fromLTWH(6, 55, 222, 240)));
  final rects = pixelSlots(w);
  final mk = math.max(1, (f.maxRpm / 1000).ceil());
  final v = <Map<String, Object?>>[];
  for (var i = 0; i < 7; i++) {
    final id = s.pageSlot('pixel', i);
    SlotV q;
    var base = _def[i];
    if (i == 5) {
      q = DashSlots.v(f, i, on(rects[i]), 'GEAR', '', f.gear, stage: false);
    } else {
      final m = kGMetrics.firstWhere((m) => m.name == base);
      final (lab, u, lo, hi) = gInfo(m, s);
      final x = i == 6 ? f.rpm : i == 4 ? gVal(m, hub.data, s) ?? f.speed : gVal(m, hub.data, s);
      final ok = x != null && x.isFinite;
      q = DashSlots.v(f, i, on(rects[i]), lab.toUpperCase(), u, ok ? x.toStringAsFixed(gDec(m, s)) : '-',
          frac: !ok || hi <= lo ? null : ((x - lo) / (hi - lo)).clamp(0.0, 1.0), stage: false);
    }
    // แถบบนที่เป็นรอบเครื่อง: สเกล 0..รอบสูงสุด พร้อมเลข x1000
    final tach = i == 6 && (id.isEmpty || id == 'm:RPM');
    v.add({
      'id': id.isEmpty ? base : id,
      'l': tach ? 'TACHOMETER' : q.label,
      'u': tach ? 'RPM' : q.unit,
      't': q.value,
      'f': tach ? (f.rpm / (mk * 1000)).clamp(0.0, 1.0) : q.frac,
      'lo': tach ? '' : q.lo ?? ' ',
      'hi': tach ? '' : q.hi ?? '',
    });
  }
  return {
    'v': v,
    'rpm': f.rpm.round(),
    'spd': double.parse(f.speed.toStringAsFixed(1)),
    'tps': (f.tps ?? 0).round(),
    'max': f.maxRpm,
    'mk': mk,
    'red': f.redline / (mk * 1000),
    'hot': f.rpm >= f.redline && f.redline > 0,
  };
}

class PixelLink {
  static const ch = MethodChannel('didissnap/pixel');

  /// หน้าแต่งตัวเปิดอยู่ = หน้าเกจข้างหลังปล่อย WebView (เปิดทีละตัว ประหยัดแรมจอรถ)
  static final editing = ValueNotifier<int>(0);
  static final Map<String, void Function(Map<String, dynamic>)> _on = {};
  static bool _init = false;

  static bool get supported => Platform.isAndroid && !kIsWeb;

  static void listen(String mode, void Function(Map<String, dynamic>) f) {
    _on[mode] = f;
    if (_init) return;
    _init = true;
    ch.setMethodCallHandler((c) async {
      if (c.method != 'msg') return;
      final a = (c.arguments as Map).cast<String, dynamic>();
      try {
        _on[a['mode']]?.call((jsonDecode('${a['s']}') as Map).cast<String, dynamic>());
      } catch (_) {}
    });
  }

  static void unlisten(String mode, void Function(Map<String, dynamic>) f) {
    if (_on[mode] == f) _on.remove(mode);
  }

  static void js(String mode, String code) => ch.invokeMethod<void>('js', {'mode': mode, 'code': code}).catchError((_) {});

  /// ส่งแบบที่บันทึกไว้ให้หน้าเว็บ (ไฟล์ของผู้ใช้อยู่ในเครื่อง หน้าเว็บอ่านผ่านแอป)
  static Future<void> push(String mode, AppSettings s) async {
    try {
      await ch.invokeMethod<void>('files', {'model': s.pxModel, 'motion': s.pxMotion});
    } catch (_) {}
    js(mode, 'PXA.set(${jsonEncode(look(s))})');
  }

  static Map<String, dynamic> look(AppSettings s) {
    try {
      return (jsonDecode(s.pxLook) as Map).cast<String, dynamic>();
    } catch (_) {
      return {};
    }
  }

  static String why(Map<String, dynamic> m) => m['t'] == 'gone'
      ? 'จอนี้แรมไม่พอ ตัวละครถูกปิดไป\nลองเลือก "เบาเครื่อง" ในหน้าแต่งตัว'
      : 'จอนี้แสดงตัวละครแบบนี้ไม่ได้\nลองอัปเดตแอป "Android System WebView" ของจอก่อน';
}

class PixelPage extends StatefulWidget {
  const PixelPage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<PixelPage> createState() => _PixelPageState();
}

class _PixelPageState extends State<PixelPage> {
  AppSettings get s => widget.hub.settings;
  bool _ready = false, _shown = false;
  String _err = '';
  int _try = 0, _nFps = 0;
  bool _fps = false;
  Timer? _slow;
  DateTime _sent = DateTime.fromMillisecondsSinceEpoch(0);
  late final void Function(Map<String, dynamic>) _cb = _msg;

  @override
  void initState() {
    super.initState();
    PixelLink.listen('view', _cb);
    PixelLink.editing.addListener(_edit);
    _wait();
  }

  @override
  void dispose() {
    _slow?.cancel();
    PixelLink.editing.removeListener(_edit);
    PixelLink.unlisten('view', _cb);
    super.dispose();
  }

  void _wait() {
    _slow?.cancel();
    if (!PixelLink.supported) return;
    _slow = Timer(const Duration(seconds: 25), () {
      if (mounted && !_ready && PixelLink.editing.value == 0) setState(() => _err = PixelLink.why(const {'t': 'nogl'}));
    });
  }

  void _edit() {
    if (!mounted) return;
    setState(() {
      _ready = _shown = false;
      _err = '';
    });
    if (PixelLink.editing.value == 0) _wait();
  }

  void _msg(Map<String, dynamic> m) {
    if (!mounted) return;
    switch (m['t']) {
      case 'ready':
        _slow?.cancel();
        setState(() {
          _ready = true;
          _err = '';
        });
        PixelLink.push('view', s);
      case 'shown':
        if (!_shown) setState(() => _shown = true);
      case 'nogl' || 'gone':
        _slow?.cancel();
        AppLog.i('ตัวละครพิกเซล: ${m['t']} ${m['m'] ?? ''}');
        setState(() {
          _ready = false;
          _err = PixelLink.why(m);
        });
      case 'err':
        AppLog.i('ตัวละครพิกเซล: ${m['m']}');
      case 'fps':
        // จดความลื่นครั้งเดียวต่อการเปิด (ไว้ดูใน log ว่าจอไหวแค่ไหน)
        if (_shown && !_fps && ++_nFps > 2) {
          _fps = true;
          AppLog.i('ตัวละครพิกเซล: วาดได้ ${m['v']} ภาพ/วินาที');
        }
    }
  }

  void _retry() {
    setState(() {
      _err = '';
      _ready = _shown = false;
      _try++;
    });
    _wait();
  }

  Widget _note(String t, {bool retry = false}) => Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xE6151210), borderRadius: BorderRadius.circular(8)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(t, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.4)),
            if (retry) TextButton(onPressed: _retry, child: const Text('ลองอีกครั้ง')),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final show = PixelLink.supported && PixelLink.editing.value == 0 && _err.isEmpty;
    final body = ColoredBox(
      color: const Color(0xFF060506),
      child: Stack(fit: StackFit.expand, children: [
        if (show) IgnorePointer(child: AndroidView(key: ValueKey('px$_try'), viewType: 'didissnap/pixel', creationParams: 'view', creationParamsCodec: const StandardMessageCodec())),
        if (show && !_shown) _note('กำลังโหลดตัวละคร...'),
        if (_err.isNotEmpty) _note(_err, retry: true),
        if (!PixelLink.supported) _note('หน้านี้ใช้ได้บนจอแอนดรอยด์'),
      ]),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => PixelLink.js('view', 'PXA.next()'),
      child: LayoutBuilder(
        builder: (_, box) => LiveBuilder(
          hub: widget.hub,
          builder: (_, f) {
            final now = DateTime.now();
            if (now.difference(_sent).inMilliseconds.abs() >= 66) {
              _sent = now;
              final d = pixelLive(widget.hub, f, box.biggest);
              if (_ready) PixelLink.js('view', 'PXA.live(${jsonEncode(d)})');
            }
            return body;
          },
        ),
      ),
    );
  }
}

/// หน้าแต่งตัว: ชุด · ผม · ของแต่ง · สี · ท่าเต้น · ใส่ไฟล์ .vrm / .vrma ของตัวเอง
class PixelSetupPage extends StatefulWidget {
  const PixelSetupPage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<PixelSetupPage> createState() => _PixelSetupPageState();
}

class _PixelSetupPageState extends State<PixelSetupPage> {
  AppSettings get s => widget.hub.settings;
  bool _ready = false, _busy = false;
  String _err = '';
  late final void Function(Map<String, dynamic>) _cb = _msg;

  @override
  void initState() {
    super.initState();
    PixelLink.listen('edit', _cb);
    WidgetsBinding.instance.addPostFrameCallback((_) => PixelLink.editing.value++);
  }

  @override
  void dispose() {
    PixelLink.unlisten('edit', _cb);
    WidgetsBinding.instance.addPostFrameCallback((_) => PixelLink.editing.value = math.max(0, PixelLink.editing.value - 1));
    super.dispose();
  }

  void _msg(Map<String, dynamic> m) {
    switch (m['t']) {
      case 'ready':
        if (mounted) setState(() => _ready = true);
        PixelLink.push('edit', s);
      case 'save':
        final o = (m['s'] as Map).cast<String, dynamic>();
        s.pxLook = jsonEncode(o);
        // เลิกใช้ไฟล์ของตัวเองแล้ว → ลบไฟล์ที่ก๊อปไว้
        if ('${o['own'] ?? ''}'.isEmpty) _drop(true);
        if ('${o['mot'] ?? ''}'.isEmpty) _drop(false);
      case 'pickModel':
        _pick(true);
      case 'pickMotion':
        _pick(false);
      case 'nogl' || 'gone':
        AppLog.i('ตัวละครพิกเซล (แต่งตัว): ${m['t']} ${m['m'] ?? ''}');
        if (mounted) setState(() => _err = PixelLink.why(m));
      case 'err':
        AppLog.i('ตัวละครพิกเซล (แต่งตัว): ${m['m']}');
    }
  }

  void _drop(bool model) {
    if (_busy) return; // กำลังเลือกไฟล์ใหม่
    final p = model ? s.pxModel : s.pxMotion;
    if (p.isEmpty) return;
    model ? s.pxModel = '' : s.pxMotion = '';
    try {
      File(p).deleteSync();
    } catch (_) {}
  }

  /// ตัวเลือกไฟล์อาจทำให้หน้านี้ถูกสร้างใหม่ → บันทึกลงค่าตั้งเสมอ แล้วค่อยแจ้งหน้าเว็บ
  Future<void> _pick(bool model) async {
    if (_busy) return;
    _busy = true;
    final msg = ScaffoldMessenger.maybeOf(context);
    void say(String t) {
      if (msg != null && msg.mounted) msg.showSnackBar(SnackBar(content: Text(t), duration: const Duration(seconds: 6)));
    }

    String? src;
    try {
      src = await Native.pickFile();
      if (src == null) {
        if ((await Native.pickInfo()).contains('· ok')) say('อ่านไฟล์ที่เลือกไม่ได้ ลองย้ายไฟล์มาไว้ในโฟลเดอร์ดาวน์โหลดของเครื่องก่อน');
        return;
      }
      final f = File(src), len = await f.length();
      if (len > (model ? 120 : 40) << 20) {
        say(model ? 'ไฟล์โมเดลใหญ่เกินไป (ไม่เกิน 120 MB)' : 'ไฟล์ท่าทางใหญ่เกินไป (ไม่เกิน 40 MB)');
        return;
      }
      if (model) {
        final h = String.fromCharCodes(await f.openRead(0, 4).fold<List<int>>([], (a, b) => a..addAll(b)));
        if (h != 'glTF') {
          say(h.startsWith('PK') ? 'เป็นไฟล์ zip ต้องแตกไฟล์ก่อน แล้วเลือก .vrm หรือ .glb' : 'ไฟล์นี้ไม่ใช่โมเดล ใช้ได้เฉพาะ .vrm หรือ .glb');
          return;
        }
      } else {
        final why = vrmaProblem(await f.readAsBytes());
        if (why != null) {
          say(why);
          return;
        }
      }
      final docs = await getApplicationDocumentsDirectory(), t = DateTime.now().millisecondsSinceEpoch;
      final dst = '${docs.path}/${model ? 'pixel_$t.vrm' : 'pixel_$t.vrma'}';
      await f.copy(dst);
      final old = model ? s.pxModel : s.pxMotion;
      model ? s.pxModel = dst : s.pxMotion = dst;
      final o = PixelLink.look(s)..['t'] = t;
      if (model) {
        o.addAll({'own': 'ไฟล์ของฉัน', 'hr': '', 'tl': '', 'hair': 0, 'top': 0, 'bot': 0, 'suit': 0, 'pat': 0});
      } else {
        o['mot'] = 'ไฟล์ของฉัน';
      }
      s.pxLook = jsonEncode(o);
      if (old.isNotEmpty) {
        try {
          File(old).deleteSync();
        } catch (_) {}
      }
      AppLog.i('ตัวละครพิกเซล: ใส่ไฟล์${model ? 'โมเดล' : 'ท่า'}แล้ว ${len ~/ 1024} KB');
      await PixelLink.push('edit', s);
    } catch (e) {
      AppLog.i('ตัวละครพิกเซล: คัดลอกไม่ได้ $e');
      say('คัดลอกไฟล์ไม่ได้ (พื้นที่เต็มหรือเปล่า)');
    } finally {
      _busy = false;
      if (src != null) {
        try {
          File(src).deleteSync();
        } catch (_) {}
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF0B0A0A),
        appBar: AppBar(backgroundColor: Ui.panel, toolbarHeight: 44, title: const Text('แต่งตัวละครพิกเซล')),
        body: Stack(fit: StackFit.expand, children: [
          if (PixelLink.supported && _err.isEmpty)
            AndroidView(
              viewType: 'didissnap/pixel',
              creationParams: 'edit',
              creationParamsCodec: const StandardMessageCodec(),
              gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())},
            ),
          if (_err.isNotEmpty || !PixelLink.supported || !_ready)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_err.isNotEmpty ? _err : PixelLink.supported ? 'กำลังโหลดตัวละคร...' : 'หน้านี้ใช้ได้บนจอแอนดรอยด์',
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.4)),
              ),
            ),
        ]),
      );
}

/// มีค่านี้ในรายการไหม (ใช้ในเทส)
@visibleForTesting
bool pixelDefaultsOk(AppSettings s) => _def.every((n) => n.isEmpty || kGMetrics.any((m) => m.name == n && metricOn(m, s)));
