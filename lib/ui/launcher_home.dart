import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/scheduler.dart';
import 'package:path_provider/path_provider.dart';

import '../data/app_log.dart';
import '../data/car_data.dart' show estimateGear;
import '../data/honda_db.dart' show HondaLive;
import '../data/hub.dart';
import '../data/native.dart';
import '../data/updater.dart' show kVersion;
import '../data/services.dart' show kGMetrics, metricOn, gInfo, gVal, gDec, GMetric;
import '../i18n.dart';
import '../settings.dart';
import 'cached_gif.dart';
import 'gfx.dart';
import 'gallery_picker.dart';
import 'ln_fx.dart';
import 'ln_tilepics.dart';
import 'ln_minimap.dart';
import 'map_tiles.dart' show MapStyle, TileCache;
import 'gif_pages.dart' show purgeGifPageCache;
import 'dash_shell.dart';
import 'drive3d_page.dart';
import 'perf_page.dart';
import 'service_page.dart' show SvcTap, openServiceMode;
import 'lamp_strip.dart';
import 'live.dart' show Smooth;
import 'launcher_extras.dart';
import 'marquee_text.dart';

// Didi Launcher: หน้าหลัก (Home) ของจอแอนดรอยด์ในรถ
//  ออกแบบที่ 1280×720 แล้วย่อ/ขยายให้พอดีจอ · หน้าปัดย่อ (เกจเลือกได้ 4 แบบ) + เพลง + แอปใช้ประจำ + ปุ่มลัด
//  แตะหน้าปัดย่อ = เปิดหน้าปัดเต็มของ Didissnap · กดค้างที่ช่อง / เกจ / แอป = เปลี่ยน

const _bg = Color(0xFF0D0F12);
const _panel = Color(0xFF171A1F);
const _line = Color(0xFF262A31);
const _cell = Color(0xFF0F1216);
const _ink = Color(0xFFF2F2F2);
const _mute = Color(0xFF9AA3AD);
const _acc = Color(0xFFFF7A1A);

// สไตล์แผง: 0 เรียบ · 1 กระจกฝ้า · 2 นูน-จม · 3 ขอบไฟนีออน
int _lnFx = 0;
int _lnFpsNow = 0; // เฟรมต่อวินาทีจริงของหน้าปัด (ตัววัดความลื่น)
double _lnRpmF = 0, _lnRedF = 1; // ตำแหน่งรอบ/เรดไลน์ 0..1 (ขอบนีออนเรืองตามรอบ)

const _neonA = Color(0xFF00D2FF), _neonB = Color(0xFF7A5CFF), _neonC = Color(0xFFFF3B6B);

Color _neonCol() {
  final f = _lnRpmF.clamp(0.0, 1.0);
  if (f >= _lnRedF) return (DateTime.now().millisecondsSinceEpoch ~/ 110).isEven ? _neonC : const Color(0xFF5A1426);
  return f < 0.5 ? Color.lerp(_neonA, _neonB, f * 2)! : Color.lerp(_neonB, _neonC, (f - 0.5) * 2)!;
}

/// กรอบแผงตามสไตล์ที่เลือก · [hi] = ปุ่มที่เน้น (ส้ม) · [live] = แผงหน้าปัด (นีออนเรืองตามรอบ)
BoxDecoration lnDeco({double r = 20, bool hi = false, bool live = false}) {
  final rad = BorderRadius.circular(r);
  switch (_lnFx) {
    case 1:
      return BoxDecoration(
        borderRadius: rad,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: hi
              ? [const Color(0x55FF7A1A), const Color(0x22FF7A1A)]
              : [const Color(0x2EFFFFFF), const Color(0x0FFFFFFF), const Color(0x08FFFFFF)],
        ),
        border: Border.all(color: hi ? const Color(0xCCFF9A4D) : const Color(0x40FFFFFF), width: 1.3),
      );
    case 2:
      return BoxDecoration(
        borderRadius: rad,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: hi ? [const Color(0xFF3A2A16), const Color(0xFF21170C)] : [const Color(0xFF2A303A), const Color(0xFF14171C)],
        ),
        border: Border.all(color: hi ? const Color(0xFFFF9A4D) : const Color(0xFF353B46), width: 1.2),
        boxShadow: const [
          BoxShadow(color: Color(0xB3000000), blurRadius: 16, offset: Offset(0, 8)),
          BoxShadow(color: Color(0x14FFFFFF), blurRadius: 0, offset: Offset(0, -1)),
        ],
      );
    case 3:
      final c = live ? _neonCol() : (hi ? _acc : const Color(0xFF2A3346));
      final g = live ? 0.35 + 0.55 * _lnRpmF.clamp(0.0, 1.0) : (hi ? 0.6 : 0.0);
      return BoxDecoration(
        borderRadius: rad,
        color: const Color(0xFF0C0F16),
        border: Border.all(color: c, width: live || hi ? 1.8 : 1.2),
        boxShadow: g <= 0 ? null : [BoxShadow(color: c.withValues(alpha: g), blurRadius: live ? 10 + 18 * _lnRpmF.clamp(0.0, 1.0) : 12)],
      );
    default:
      return BoxDecoration(
        color: hi ? const Color(0xFF24180E) : _panel,
        border: Border.all(color: hi ? const Color(0xFF5A3510) : _line),
        borderRadius: rad,
      );
  }
}

/// ช่องค่าในแผงหน้าปัด
BoxDecoration lnCellDeco() => switch (_lnFx) {
      1 => BoxDecoration(
          color: const Color(0x12FFFFFF), border: Border.all(color: const Color(0x2EFFFFFF)), borderRadius: BorderRadius.circular(14)),
      2 => BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF090B0E), Color(0xFF1A1E25)]),
          border: Border.all(color: const Color(0xFF000000)),
          borderRadius: BorderRadius.circular(14),
        ),
      3 => BoxDecoration(
          color: const Color(0xFF121722),
          border: Border(left: BorderSide(color: _neonCol(), width: 3)),
        ),
      _ => BoxDecoration(color: _cell, borderRadius: BorderRadius.circular(14)),
    };
const _font = 'KanitUI';

TextStyle _t(double size, {Color c = _ink, FontWeight w = FontWeight.w400, double? h}) =>
    TextStyle(fontFamily: _font, fontSize: size, color: c, fontWeight: w, height: h);

/// แอปในเครื่อง (รายชื่อ / ไอคอน / เปิด)
class LnApp {
  const LnApp(this.pkg, this.label);
  final String pkg, label;
}

class AppCatalog {
  static Future<List<LnApp>>? _f;
  static final Map<String, String> labels = {};
  static final Map<String, Future<Uint8List?>> _icons = {};

  static Future<List<LnApp>> apps({bool refresh = false}) {
    if (refresh) _f = null;
    return _f ??= _load();
  }

  static Future<List<LnApp>> _load() async {
    try {
      final r = await Native.m.invokeMethod<List<dynamic>>('apps');
      final l = [for (final m in r ?? const []) LnApp('${(m as Map)['pkg']}', '${m['label']}')];
      labels
        ..clear()
        ..addEntries(l.map((a) => MapEntry(a.pkg, a.label)));
      return l;
    } catch (_) {
      return const [];
    }
  }

  static bool has(String pkg) => pkg.isNotEmpty && labels.containsKey(pkg);

  static Future<Uint8List?> icon(String pkg) => _icons[pkg] ??=
      Native.m.invokeMethod<Uint8List>('appIcon', {'pkg': pkg, 'px': 128}).then((v) => v, onError: (_) => null);

  static Future<bool> launch(String pkg) async {
    try {
      return await Native.m.invokeMethod<bool>('launchApp', {'pkg': pkg}) == true;
    } catch (_) {
      return false;
    }
  }
}

/// ไอคอนแอป (ยังไม่มา = ตัวอักษรแรก)
class AppIcon extends StatelessWidget {
  const AppIcon(this.pkg, {super.key, this.size = 58, this.label = ''});
  final String pkg, label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ph = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: const Color(0xFF13202E), borderRadius: BorderRadius.circular(size * 0.27)),
      child: Text(label.isEmpty ? '?' : label.characters.first.toUpperCase(), style: _t(size * 0.45, c: const Color(0xFF6FB2FF), w: FontWeight.w500)),
    );
    if (pkg.isEmpty) return ph;
    return FutureBuilder<Uint8List?>(
      future: AppCatalog.icon(pkg),
      builder: (_, snap) => snap.data == null
          ? ph
          : ClipRRect(
              borderRadius: BorderRadius.circular(size * 0.22),
              child: Image.memory(snap.data!, width: size, height: size, gaplessPlayback: true, filterQuality: FilterQuality.medium),
            ),
    );
  }
}

GMetric? _metric(String name) {
  for (final m in kGMetrics) {
    if (m.name == name) return m;
  }
  return null;
}

String _fmt(double? v, int dec) {
  if (v == null || v.isNaN) return '—';
  if (dec == 0) {
    final n = v.round();
    final s = n.abs().toString();
    final b = StringBuffer(n < 0 ? '-' : '');
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }
  return v.toStringAsFixed(dec);
}

const _wd = ['จันทร์', 'อังคาร', 'พุธ', 'พฤหัสบดี', 'ศุกร์', 'เสาร์', 'อาทิตย์'];
const _wdEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _moEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _mo = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];

class LauncherHome extends StatefulWidget {
  const LauncherHome({super.key, required this.settings, required this.hub});
  final AppSettings settings;
  final DataHub hub;

  @override
  State<LauncherHome> createState() => _LauncherHomeState();
}

/// หน้าหลักถูกบังด้วยหน้าเต็มจอหน้าอื่นอยู่ไหม (หน้าปัด / เมนู / จับเวลา ...) — ป๊อปอัป / แผ่นล่าง ไม่นับ
///  ถูกบัง = คืนแรมรูป / GIF ของหน้าหลัก · กลับมา = โหลดใหม่ (สลับกันใช้แรม)
final lnCovered = ValueNotifier<bool>(false);
final lnNavObs = _LnNavObs();

/// กดปุ่มโฮมของจอ (นับครั้ง) → หน้าหลักเลื่อนกลับหน้าที่ตั้งไว้
final lnHomeKey = ValueNotifier<int>(0);

class _LnNavObs extends NavigatorObserver {
  final _pages = <Route<dynamic>>[];
  void _upd() => lnCovered.value = _pages.length > 1; // หน้าแรก = หน้าหลัก
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _pages.add(route);
    _upd();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _pages.remove(route);
    _upd();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _pages.remove(route);
    _upd();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _pages.remove(oldRoute);
    if (newRoute is PageRoute) _pages.add(newRoute);
    _upd();
  }
}

class _LauncherHomeState extends State<LauncherHome> with WidgetsBindingObserver {
  void _coveredChanged() {
    if (lnCovered.value) {
      // มีหน้าอื่นเต็มจอทับ: คืนแรมรูปของหน้าหลักทันที
      cachedGifHold = true;
      purgeCachedGifs(all: true);
      TileCache.i.trimMem();
      PaintingBinding.instance.imageCache.clear();
      AppLog.i('หน้าหลักถูกบัง → คืนแรมรูป / GIF');
    } else {
      cachedGifHold = false;
      purgeGifPageCache(); // GIF ของหน้าปัดที่ปิดไปแล้ว
      if (mounted) setState(() {});
    }
  }

  Timer? _tick;
  int _tickN = 0;
  // คำอธิบายวิธีใช้: โชว์ 30 วินาทีหลังเปิด/กลับมาหน้าหลัก แล้วจางหาย
  DateTime _hintFrom = DateTime.now();
  bool get _hintOn => DateTime.now().difference(_hintFrom).inSeconds < 30;
  Widget _hint(Widget w) => AnimatedOpacity(opacity: _hintOn ? 1 : 0, duration: const Duration(milliseconds: 1500), child: w);
  // เพลงที่กำลังเล่น (ต้องเปิดสิทธิ์เข้าถึงการแจ้งเตือน)
  Map<Object?, Object?> _np = const {};

  AppSettings get s => widget.settings;

  // หน้าหลัก 2 หน้า: 0 = หน้าเดิม · 1 = รถ 3D (มีเมื่อนำเข้าไฟล์แล้ว)
  bool get _has3d => s.drivePack.isNotEmpty && s.lnHome3d > 0;
  int get _homeDef => _has3d && s.lnHome3d == 2 ? 1 : 0;
  late int _hp = _homeDef;
  late final PageController _hpc = PageController(initialPage: _homeDef);

  /// เปิด / ปิดหน้ารถ 3D ระหว่างใช้งาน: จำให้ตรงกับหน้าที่โชว์อยู่จริง
  void _syncHp() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final p = _hpc.hasClients ? (_hpc.page ?? 0).round() : 0;
        if (p != _hp) setState(() => _hp = p);
      });

  void _homeKey() {
    if (_hpc.hasClients && _hp != _homeDef) _hpc.animateToPage(_homeDef, duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    lnHomeKey.addListener(_homeKey);
    lnCovered.addListener(_coveredChanged);
    AppCatalog.apps().then((_) {
      if (mounted) setState(() {});
    });
    _checkHome(log: true);
    // ค่ารถ + นาฬิกา: วาดใหม่ 10 ครั้ง/วินาที
    _tick = Timer.periodic(const Duration(milliseconds: 100), (_) {
      // วาดหน้าหลักใหม่เฉพาะตอนเห็นอยู่ — ถูกหน้าอื่นบัง (เมนู / หน้าปัด) หรือแอปอยู่เบื้องหลัง = ไม่ต้องวาด
      //  (เดิมวาดหน้าหลักซ่อนอยู่ 10 ครั้ง/วิ ซ้อนกับหน้าที่เปิดอยู่ → เครื่องช้า / กดไม่ติด)
      //  อยู่หน้ารถ 3D = หน้านั้นวาดเอง
      if (mounted && !lnCovered.value && _fg && !(_has3d && _hp == 1)) setState(() {});
      _pushMini();
      if (++_tickN % 10 == 0 && (s.lnFavMode == 1 || s.lnCard == 0)) _pollNp();
      if (_tickN % 3 == 0 && (s.lnFxSpark || s.lnFxMm || s.lnFxFlip)) _sampleTiles();
      if (_tickN % 600 == 0) _logMem(); // ทุก 1 นาที (หาว่าอะไรโตจนจอค้างตอน ~10 นาที)
      // ทุก 2 นาที: คืนแรมรูป / GIF ที่ไม่ได้โชว์อยู่ (ตัวที่โชว์อยู่ไม่ถูกแตะ)
      if (_tickN % 1200 == 600) {
        purgeCachedGifs();
        purgeGifPageCache();
        PaintingBinding.instance.imageCache.clear();
      } // ทุก 5 นาที: แรมว่าง + แรม GIF (ดูย้อนหลังใน log ว่าแรมค่อย ๆ หมดไหม)
    });
    _pollNp();
  }

  void _logMem([String why = '']) {
    Native.m.invokeMethod<Map<Object?, Object?>>('memInfo').then((m) {
      if (m == null) return;
      AppLog.i('แรม$why: ว่าง ${m['avail']}/${m['total']}MB · ต่ำ=${m['low']} · แอปใช้ ${m['app']}MB (กราฟิก ${m['gfx']} · อื่นๆ ${m['oth']} · native ${m['nat']} · Java ${m['java']}/${m['limit']}MB · แสงเรือง ${glowOff ? 'ปิด' : 'เปิด'}) · ${m['proc'] ?? ''} · GIF ${(cachedGifBytes() / 1048576).toStringAsFixed(0)}MB '
          '· รูป ${(PaintingBinding.instance.imageCache.currentSizeBytes / 1048576).toStringAsFixed(0)}MB');
    }, onError: (_) {});
  }

  /// Android แจ้งว่าแรมใกล้หมด: คืนแรมที่ไม่ได้โชว์อยู่ทันที (ก่อนโดนระบบปิดแอป)
  @override
  void didHaveMemoryPressure() {
    purgeCachedGifs();
    purgeGifPageCache();
    TileCache.i.trimMem();
    PaintingBinding.instance.imageCache.clear();
    _logMem(' ใกล้เต็ม (คืนแรมแล้ว)');
  }

  bool _fg = true; // แอปอยู่หน้าจอ

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    _fg = st == AppLifecycleState.resumed || st == AppLifecycleState.inactive;
    // ไปอยู่เบื้องหลัง (เปิดแอปอื่น): คืนแรมภาพ/GIF/แผนที่ ให้ระบบไม่ปิดหน้าหลักทิ้ง (กลับมาแล้วต้องเปิดใหม่ทั้งหมด)
    if (st == AppLifecycleState.paused || st == AppLifecycleState.hidden) {
      purgeCachedGifs(all: true);
      purgeGifPageCache();
      TileCache.i.trimMem();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    }
    // กลับมาหน้าหลัก: อาจเพิ่ง ลง / ลบ แอป
    if (st == AppLifecycleState.resumed) {
      _checkHome();
      _hintFrom = DateTime.now();
      _sweepFrom = DateTime.now();
      _pollNp();
      AppCatalog.apps(refresh: true).then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    lnCovered.removeListener(_coveredChanged);
    lnHomeKey.removeListener(_homeKey);
    _hpc.dispose();
    super.dispose();
  }

  /// เปิดหน้าปัดเต็ม: คืนแรม GIF / รูปของหน้าหลักก่อน (หน้าปัด GIF ใหญ่ + รูปหน้าหลักค้างในแรมพร้อมกัน = จอรถค้าง)
  ///  กลับมาแล้วทิ้ง GIF ของหน้าปัดที่ไม่ใช้แล้วด้วย
  ///  (คืน / ดึงแรมทำที่ lnCovered — ใช้กับทุกหน้าเต็มจอ ไม่ใช่แค่หน้าปัด)
  void _openDash([String? id]) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DashShell(settings: s, hub: widget.hub, initialId: id)));
  }

  /// ปุ่ม Lap → หน้าจับเวลารอบ (สนาม GPS) ตรง ๆ · ปิดหน้า Record ไว้ = เปิดหน้าจับเวลาแยก
  void _openLap() {
    widget.hub.lap.lapMode = !s.lapHidden;   // จับเวลารอบสนามซ่อนไว้ (โหมดเซอร์วิส) → เปิดหน้าออกตัวแทน
    if (s.pages.contains('perf')) {
      _openDash('perf');
      return;
    }
    widget.hub.pollMode = PollMode.perf;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(children: [
            Positioned.fill(child: PerfPage(hub: widget.hub)),
            Positioned(
              left: 4,
              top: 4,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white70),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ]),
        ),
      );
    })).then((_) => widget.hub.pollMode = PollMode.normal);
  }

  Future<String?> _pickApp() =>
      Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => AppsPage(settings: s, pick: true)));

  Future<void> _launchOrPick(String pkg, void Function(String) set) async {
    if (AppCatalog.has(pkg) && await AppCatalog.launch(pkg)) return;
    final p = await _pickApp();
    if (p != null) set(p);
  }

  Future<void> _slotMenu(String pkg, void Function(String) set) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _panel,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (pkg.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(AppCatalog.labels[pkg] ?? pkg, style: _t(18, w: FontWeight.w500)),
            ),
          ListTile(leading: const Icon(Icons.swap_horiz, color: _ink), title: Text('เปลี่ยนแอป', style: _t(17)), onTap: () => Navigator.pop(ctx, 'pick')),
          if (pkg.isNotEmpty)
            ListTile(leading: const Icon(Icons.remove_circle_outline, color: _ink), title: Text('เอาออก', style: _t(17)), onTap: () => Navigator.pop(ctx, 'clear')),
        ]),
      ),
    );
    if (v == 'clear') set('');
    if (v == 'pick') {
      final p = await _pickApp();
      if (p != null) set(p);
    }
  }

  Future<String?> _pickMetric(String cur, String title) => showModalBottomSheet<String>(
        context: context,
        backgroundColor: _panel,
        isScrollControlled: true,
        builder: (ctx) => _MetricPicker(hub: widget.hub, cur: cur, title: title),
      );

  bool _texMode = false; // โหมดวาดภาพสำรอง (TextureView) — เก็บฝั่ง Android อ่านตอนเปิดแอป

  /// ตั้งค่า Launcher: พื้นหลัง
  Future<void> _launcherSettings() async {
    try {
      _texMode = await Native.m.invokeMethod<bool>('texMode') ?? false;
    } catch (_) {}
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('จอค้าง / กราฟิก', style: _t(18, w: FontWeight.w500)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: _acc,
                title: Text('โหมดประหยัดกราฟิก', style: _t(16)),
                subtitle: Text('หยุดภาพเคลื่อนไหว (GIF) ทุกหน้า · พื้นหลังเป็นสีเรียบ — เปิดไว้ถ้าจอค้างบ่อย', style: _t(13, c: _mute)),
                value: s.gfxLite,
                onChanged: (v) {
                  s.gfxLite = v;
                  gfxLite.value = v;
                  AppLog.i('โหมดประหยัดกราฟิก: ${v ? 'เปิด' : 'ปิด'}');
                  set(() {});
                  if (mounted) setState(() {});
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: _acc,
                title: Text('แสงเรืองบนหน้าปัด', style: _t(16)),
                subtitle: Text('สวยขึ้น แต่ชิปกราฟิกต้องเบลอภาพใหม่ตลอด — จอรถบางรุ่นค้างหลังใช้ ~10 นาที (แนะนำปิด)', style: _t(13, c: _mute)),
                value: s.lnGlow,
                onChanged: (v) {
                  s.lnGlow = v;
                  gfxGlow.value = v;
                  AppLog.i('แสงเรืองบนหน้าปัด: ${v ? 'เปิด' : 'ปิด'}');
                  set(() {});
                  if (mounted) setState(() {});
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: _acc,
                title: Text('โหมดวาดภาพสำรอง', style: _t(16)),
                subtitle: Text('ส่งภาพขึ้นจออีกวิธี (จอบางรุ่นค้างน้อยลง ใช้ชิปกราฟิกมากขึ้นเล็กน้อย) · มีผลหลังเปิดแอปใหม่', style: _t(13, c: _mute)),
                value: _texMode,
                onChanged: (v) async {
                  final r = await Native.m.invokeMethod<bool>('texMode', v).catchError((_) => null);
                  _texMode = r ?? v;
                  AppLog.i('โหมดวาดภาพสำรอง: ${_texMode ? 'เปิด' : 'ปิด'} (มีผลหลังเปิดแอปใหม่)');
                  set(() {});
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('มีผลหลังปิดแล้วเปิดแอปใหม่')));
                },
              ),
              const Divider(height: 20),
              _home3dSetting(set),
              Text('ธีมหน้าปัด', style: _t(18, w: FontWeight.w500)),
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 8, children: [
                for (final (i, n) in const [(0, 'เดิม'), (1, 'Cockpit'), (2, 'Arc band'), (3, 'Night minimal'), (4, 'Showcase')])
                  ChoiceChip(
                    label: Text(n, style: _t(16, c: s.lnTheme == i ? Colors.black : _ink)),
                    selected: s.lnTheme == i,
                    selectedColor: _acc,
                    backgroundColor: _cell,
                    onSelected: (_) {
                      s.lnTheme = i;
                      set(() {});
                      if (mounted) setState(() {});
                    },
                  ),
              ]),
              const SizedBox(height: 14),
              Text('ฟอนต์ DESIGN BY DIDISSNAP.', style: _t(16, c: _mute)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final f in const ['Orbitron', 'Michroma', 'Audiowide', 'RussoOne', 'Rajdhani', 'BebasNeue', 'Teko', 'ShareTechMono', 'BlackOpsOne', 'Bungee'])
                  ChoiceChip(
                    label: Text(f, style: TextStyle(fontFamily: f, fontSize: 15, color: s.lnBrandFont == f ? Colors.black : _ink)),
                    selected: s.lnBrandFont == f,
                    selectedColor: _acc,
                    backgroundColor: _cell,
                    onSelected: (_) {
                      s.lnBrandFont = f;
                      set(() {});
                      if (mounted) setState(() {});
                    },
                  ),
              ]),
              if (s.lnTheme == 2 || s.lnTheme == 3)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: _acc,
                  title: Text('ใช้เกจเข็มแทนแถบ', style: _t(16)),
                  subtitle: Text('ใช้แบบเข็มที่เลือกไว้ (กดค้างที่หน้าปัด → แบบเกจ)', style: _t(13, c: _mute)),
                  value: s.lnThemeNeedle,
                  onChanged: (v) {
                    s.lnThemeNeedle = v;
                    set(() {});
                    if (mounted) setState(() {});
                  },
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: _acc,
                title: Text('สัญลักษณ์ค่าแบบไฟหน้าปัด', style: _t(16)),
                subtitle: Text('สีเปลี่ยนตามค่า · น้ำ/น้ำมันร้อน หรือแบตต่ำ = แดงกะพริบ', style: _t(13, c: _mute)),
                value: s.lnIcons,
                onChanged: (v) {
                  s.lnIcons = v;
                  set(() {});
                  if (mounted) setState(() {});
                },
              ),
              const SizedBox(height: 10),
              Text('ลูกเล่นเกจ', style: _t(18, w: FontWeight.w500)),
              for (final (t, sub, get, put) in <(String, String, bool Function(), void Function(bool))>[
                ('ไฟเปลี่ยนเกียร์รอบวงเกจ', 'เขียว → เหลือง → แดง · ถึงเรดไลน์ทั้งวงกะพริบ (เกจวงกลม)', () => s.lnFxShift, (v) => s.lnFxShift = v),
                ('เข็มกวาดตอนบิดกุญแจ', 'ขึ้นสุดแล้วกลับลงตอนเปิด/กลับมาหน้าหลัก', () => s.lnFxSweep, (v) => s.lnFxSweep = v),
                ('หางเข็มเรืองแสง', 'แสงจาง ๆ ตามหลังเข็มตอนรอบเปลี่ยนเร็ว (เกจเข็ม)', () => s.lnFxTrail, (v) => s.lnFxTrail = v),
                ('ขีดค่าสูงสุดค้าง 10 วิ', 'ขีดเหลืองที่ค่าสูงสุดล่าสุด แล้วค่อย ๆ ลดลง', () => s.lnFxPeak, (v) => s.lnFxPeak = v),
                ('ขอบกรอบเต้นแดงตอนชนเรดไลน์', '', () => s.lnFxPulse, (v) => s.lnFxPulse = v),
                ('เลขเกียร์', 'คำนวณจากความเร็ว/รอบ (ตั้งอัตราทดที่ หน้าปัด → เกียร์)', () => s.lnFxGear, (v) => s.lnFxGear = v),
              ])
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: _acc,
                  title: Text(t, style: _t(16)),
                  subtitle: sub.isEmpty ? null : Text(sub, style: _t(13, c: _mute)),
                  value: get(),
                  onChanged: (v) {
                    put(v);
                    set(() {});
                    if (mounted) setState(() {});
                  },
                ),
              const SizedBox(height: 10),
              Text('ลูกเล่นช่องค่า', style: _t(18, w: FontWeight.w500)),
              for (final (t, sub, get, put) in <(String, String, bool Function(), void Function(bool))>[
                ('เตือนด้วยสี', 'เกินเกณฑ์ = กรอบส้ม · อันตราย = แดงกะพริบ', () => s.lnFxWarn, (v) => s.lnFxWarn = v),
                ('เส้นกราฟจาง ๆ หลังตัวเลข', 'ย้อนหลัง 30 วิ', () => s.lnFxSpark, (v) => s.lnFxSpark = v),
                ('ตัวเลขหมุนแบบมาตรวัด', '', () => s.lnFxRoll, (v) => s.lnFxRoll = v),
                ('แถบสีตามช่วงค่า + WARM UP', 'น้ำ/น้ำมันต่ำกว่า 70°C = ฟ้า + ป้าย WARM UP', () => s.lnFxBand, (v) => s.lnFxBand = v),
                ('ค่าต่ำสุด/สูงสุด', 'มุมขวาบนของช่อง · กดค้างช่อง = รีเซ็ต (Showcase)', () => s.lnFxMm, (v) => s.lnFxMm = v),
                ('แตะช่องแล้วพลิกเป็นกราฟใหญ่', 'แตะอีกครั้ง = พลิกกลับ', () => s.lnFxFlip, (v) => s.lnFxFlip = v),
              ])
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: _acc,
                  title: Text(t, style: _t(16)),
                  subtitle: sub.isEmpty ? null : Text(sub, style: _t(13, c: _mute)),
                  value: get(),
                  onChanged: (v) {
                    put(v);
                    set(() {});
                    if (mounted) setState(() {});
                  },
                ),
              const SizedBox(height: 10),
              Text('รูปในช่องค่า', style: _t(18, w: FontWeight.w500)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: _acc,
                title: Text('แสดงรูป / GIF ในช่องค่า (แทนเส้นกราฟ)', style: _t(16)),
                subtitle: Text('คลังรูป ${s.lnPicLib.length} รูป', style: _t(13, c: _mute)),
                value: s.lnPicOn,
                onChanged: (v) {
                  s.lnPicOn = v;
                  set(() {});
                  if (mounted) setState(() {});
                },
              ),
              Wrap(spacing: 8, runSpacing: 6, children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final n = await TilePics.add(s, context);
                    if (n > 0) s.lnPicOn = true;
                    set(() {});
                    if (mounted) setState(() {});
                  },
                  icon: const Icon(Icons.add_photo_alternate_outlined, color: _ink),
                  label: Text('นำเข้าชุดรูป (เลือกหลายไฟล์)', style: _t(15)),
                ),
                if (s.lnPicLib.isNotEmpty)
                  TextButton.icon(
                    onPressed: () async {
                      await TilePics.clear(s);
                      set(() {});
                      if (mounted) setState(() {});
                    },
                    icon: const Icon(Icons.delete_outline, color: _mute),
                    label: Text('ล้างคลัง', style: _t(15, c: _mute)),
                  ),
              ]),
              for (final (t, sub, get, put) in <(String, String, bool Function(), void Function(bool))>[
                ('แจกท่าให้ทุกช่องอัตโนมัติ', 'ช่องละท่าไม่ซ้ำ ตามลำดับชื่อไฟล์ · ช่องที่ตั้งเองใช้ท่าที่ตั้ง', () => s.lnPicAuto, (v) => s.lnPicAuto = v),
                ('เปลี่ยนท่าตามสถานะ', 'ค่าเข้าสถานะไหน ตัวละครเปลี่ยนเป็นท่าที่ตั้งไว้ · กลับปกติ = ท่าเดิม', () => s.lnPicState, (v) => s.lnPicState = v),
              ])
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: _acc,
                  title: Text(t, style: _t(16)),
                  subtitle: Text(sub, style: _t(13, c: _mute)),
                  value: get(),
                  onChanged: (v) {
                    put(v);
                    set(() {});
                    if (mounted) setState(() {});
                  },
                ),
              if (s.lnPicState)
                for (final (k, n) in const [('alarm', 'อันตราย (แดงกะพริบ)'), ('warn', 'ระวัง (ส้ม)'), ('warm', 'WARM UP (น้ำ/น้ำมันยังเย็น)')])
                  ListTile(
                    contentPadding: const EdgeInsets.only(left: 12),
                    leading: SizedBox(width: 44, height: 44, child: _picThumb(s.lnPicFor(k))),
                    title: Text(n, style: _t(15)),
                    subtitle: Text(s.lnPicFor(k).isEmpty || s.lnPicFor(k) == '-' ? 'ไม่เปลี่ยนท่า' : 'แตะเพื่อเปลี่ยน', style: _t(13, c: _mute)),
                    onTap: () async {
                      final p = await _pickPic(n, allowAuto: false);
                      if (p != null) s.setLnPicFor(k, p);
                      set(() {});
                      if (mounted) setState(() {});
                    },
                  ),
              Text('เปลี่ยนท่าทีละช่อง: กดค้างที่ช่องค่า → รูปในช่อง', style: _t(13, c: _mute)),
              const SizedBox(height: 14),
              Text('พื้นหลังในกรอบ', style: _t(18, w: FontWeight.w500)),
              const SizedBox(height: 6),
              for (final (k, n) in const [('dash', 'กรอบหน้าปัด / เกจ'), ('vals', 'กรอบค่ารถ (Showcase)'), ('music', 'กรอบเพลง'), ('fav', 'กรอบแอปโปรด')]) ...[
                const SizedBox(height: 8),
                Text(n, style: _t(15, c: _mute)),
                const SizedBox(height: 6),
                Row(children: [
                  for (final (i, bn) in const [(0, 'ไม่มี'), (1, 'คาร์บอน'), (2, 'อะลูมิเนียม'), (3, 'รังผึ้ง'), (4, 'รูปของฉัน')])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: GestureDetector(
                          onTap: () async {
                            if (i == 4 && (s.lnFrImg(k).isEmpty || !File(s.lnFrImg(k)).existsSync())) {
                              final d = await _pickImg('lnfr_${k}_');
                              if (d == null) return;
                              final old = s.lnFrImg(k);
                              s.setLnFrImg(k, d);
                              if (old.isNotEmpty && old != d) {
                                try {
                                  File(old).deleteSync();
                                } catch (_) {}
                              }
                            }
                            s.setLnFrBg(k, i);
                            set(() {});
                            if (mounted) setState(() {});
                          },
                          child: Column(children: [
                            AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Container(
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  color: _cell,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: s.lnFrBg(k) == i ? _acc : _line, width: s.lnFrBg(k) == i ? 2.5 : 1),
                                ),
                                child: LnFrameBg(style: i, path: s.lnFrImg(k), dim: s.lnFrDim(k), preview: true),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(bn, style: _t(13, c: s.lnFrBg(k) == i ? _acc : _ink)),
                          ]),
                        ),
                      ),
                    ),
                ]),
                if (s.lnFrBg(k) == 4)
                  Row(children: [
                    TextButton.icon(
                      onPressed: () async {
                        final d = await _pickImg('lnfr_${k}_');
                        if (d == null) return;
                        final old = s.lnFrImg(k);
                        s.setLnFrImg(k, d);
                        if (old.isNotEmpty && old != d) {
                          try {
                            File(old).deleteSync();
                          } catch (_) {}
                        }
                        set(() {});
                        if (mounted) setState(() {});
                      },
                      icon: const Icon(Icons.image_outlined, color: _acc),
                      label: Text('เปลี่ยนรูป', style: _t(15, c: _acc)),
                    ),
                    Text('ความมืด', style: _t(15, c: _mute)),
                    Expanded(
                      child: Slider(
                        value: s.lnFrDim(k).toDouble(),
                        min: 0,
                        max: 85,
                        divisions: 17,
                        activeColor: _acc,
                        label: '${s.lnFrDim(k)}%',
                        onChanged: (v) {
                          s.setLnFrDim(k, v.round());
                          set(() {});
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
                  ]),
              ],
              const SizedBox(height: 18),
              Text('พื้นหลัง', style: _t(18, w: FontWeight.w500)),
              const SizedBox(height: 12),
              Row(children: [
                for (final (i, n) in const [(0, 'ดำสนิท'), (1, 'ไล่สีเข้ม'), (2, 'คาร์บอน'), (3, 'กริดเทคนิค'), (4, 'รูปของฉัน')])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: GestureDetector(
                        onTap: () async {
                          if (i == 4 && (s.lnBgPath.isEmpty || !File(s.lnBgPath).existsSync())) {
                            if (!await _pickBg()) return;
                          }
                          s.lnBg = i;
                          set(() {});
                          if (mounted) setState(() {});
                        },
                        child: Column(children: [
                          AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Container(
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: s.lnBg == i ? _acc : _line, width: s.lnBg == i ? 2.5 : 1),
                              ),
                              child: LnBackground(style: i, path: s.lnBgPath, dim: s.lnBgDim, preview: true),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(n, style: _t(15, c: s.lnBg == i ? _acc : _ink)),
                        ]),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: _acc,
                title: Text('English', style: _t(17)),
                subtitle: Text(langEn.value ? 'On — tap to switch to Thai' : 'ปิด — แอปเป็นภาษาไทย', style: _t(14, c: _mute)),
                value: langEn.value,
                onChanged: (v) {
                  s.langEn = v;
                  langEn.value = v;
                  set(() {});
                  if (mounted) setState(() {});
                },
              ),
              const SizedBox(height: 18),
              Text('สไตล์แผง', style: _t(18, w: FontWeight.w500)),
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 8, children: [
                for (final (i, n) in const [(0, 'เรียบ'), (1, 'กระจกฝ้า'), (2, 'นูน-จม'), (3, 'ขอบไฟนีออน')])
                  ChoiceChip(
                    label: Text(n, style: _t(16, c: s.lnFx == i ? Colors.black : _ink)),
                    selected: s.lnFx == i,
                    selectedColor: _acc,
                    backgroundColor: _cell,
                    onSelected: (_) {
                      s.lnFx = i;
                      set(() {});
                      if (mounted) setState(() {});
                    },
                  ),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: _acc,
                title: Text('แสดง FPS (วัดความลื่นของหน้าปัด)', style: _t(16)),
                value: s.lnFps,
                onChanged: (v) {
                  s.lnFps = v;
                  set(() {});
                  if (mounted) setState(() {});
                },
              ),
              if (s.lnBg == 4) ...[
                const SizedBox(height: 14),
                Row(children: [
                  TextButton.icon(
                    onPressed: () async {
                      if (await _pickBg()) {
                        set(() {});
                        if (mounted) setState(() {});
                      }
                    },
                    icon: const Icon(Icons.image_outlined, color: _acc),
                    label: Text('เปลี่ยนรูป', style: _t(16, c: _acc)),
                  ),
                  const SizedBox(width: 16),
                  Text('ความมืด', style: _t(16, c: _mute)),
                  Expanded(
                    child: Slider(
                      value: s.lnBgDim.toDouble(),
                      min: 0,
                      max: 80,
                      divisions: 16,
                      activeColor: _acc,
                      label: '${s.lnBgDim}%',
                      onChanged: (v) {
                        s.lnBgDim = v.round();
                        set(() {});
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                ]),
              ],
              const Divider(height: 28),
              // แตะ 7 ครั้ง = โหมดเซอร์วิส (ใส่รหัส) — แบบเดียวกับหัว SETTINGS
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => SvcTap.tap(ctx, widget.hub),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('DIDI LAUNCHER · $kVersion', style: _t(13, c: _mute)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// เลือกรูปแล้วก๊อปเก็บในแอป → path ใหม่ (null = ยกเลิก/ไม่ใช่รูป)
  Future<String?> _pickImg(String prefix) async {
    final src = await Native.pickImageFile();
    if (src == null) return null;
    final f = File(src);
    try {
      final head = await f.openRead(0, 12).fold<List<int>>([], (a, b) => a..addAll(b));
      String? ext;
      if (head.length >= 3 && head[0] == 0xFF && head[1] == 0xD8) {
        ext = '.jpg';
      } else if (head.length >= 4 && head[0] == 0x89 && head[1] == 0x50 && head[2] == 0x4E && head[3] == 0x47) {
        ext = '.png';
      } else if (head.length >= 12 && String.fromCharCodes(head.sublist(0, 4)) == 'RIFF' && String.fromCharCodes(head.sublist(8, 12)) == 'WEBP') {
        ext = '.webp';
      } else if (head.length >= 4 && String.fromCharCodes(head.sublist(0, 4)) == 'GIF8') {
        ext = '.gif';   // พื้นหลังกรอบเป็น GIF ได้ (ถอดย่อตามขนาดกรอบ)
      }
      if (ext == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ใช้ได้เฉพาะรูป JPG / PNG / WEBP / GIF')));
        return null;
      }
      final docs = await getApplicationDocumentsDirectory();
      final dst = '${docs.path}/$prefix${DateTime.now().millisecondsSinceEpoch}$ext';
      await f.copy(dst);
      return dst;
    } catch (_) {
      return null;
    } finally {
      try {
        f.deleteSync();
      } catch (_) {}
    }
  }

  /// เลือกรูปพื้นหลัง แล้วก๊อปเก็บไว้ในแอป
  Future<bool> _pickBg() async {
    final src = await Native.pickImageFile();
    if (src == null) return false;
    final f = File(src);
    try {
      final head = await f.openRead(0, 12).fold<List<int>>([], (a, b) => a..addAll(b));
      String? ext;
      if (head.length >= 3 && head[0] == 0xFF && head[1] == 0xD8) {
        ext = '.jpg';
      } else if (head.length >= 4 && head[0] == 0x89 && head[1] == 0x50 && head[2] == 0x4E && head[3] == 0x47) {
        ext = '.png';
      } else if (head.length >= 12 && String.fromCharCodes(head.sublist(0, 4)) == 'RIFF' && String.fromCharCodes(head.sublist(8, 12)) == 'WEBP') {
        ext = '.webp';
      }
      if (ext == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ใช้ได้เฉพาะรูป JPG / PNG / WEBP')));
        return false;
      }
      final docs = await getApplicationDocumentsDirectory();
      final dst = '${docs.path}/lnbg_${DateTime.now().millisecondsSinceEpoch}$ext';
      await f.copy(dst);
      final old = s.lnBgPath;
      s.lnBgPath = dst;
      if (old.isNotEmpty && old != dst) {
        try {
          File(old).deleteSync();
        } catch (_) {}
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      try {
        f.deleteSync();
      } catch (_) {}
    }
  }

  Future<void> _gaugeMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('แบบเกจ', style: _t(18, w: FontWeight.w500)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (i, n) in const [(0, 'โค้ง'), (1, 'เข็ม'), (2, 'แท่ง LED'), (3, 'ตัวเลข + ไฟเปลี่ยนเกียร์'), (4, 'เข็มคลาสสิก'), (5, 'เข็มส้มกลางคืน'), (6, 'เข็มสปอร์ต'), (7, 'เข็มแถบขาว'), (8, 'A · Crimson Fill'), (9, 'B · Night Blue'), (10, 'C · Carbon Sport'), (11, 'D · Halo Ring')])
                  ChoiceChip(
                    label: Text(n, style: _t(16, c: s.lnGauge == i ? Colors.black : _ink)),
                    selected: s.lnGauge == i,
                    selectedColor: _acc,
                    backgroundColor: _cell,
                    onSelected: (_) {
                      s.lnGauge = i;
                      set(() {});
                    },
                  ),
              ]),
              const SizedBox(height: 14),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('ค่าในเกจ', style: _t(17)),
                trailing: Text(_label(s.lnGaugeM), style: _t(17, c: _acc)),
                onTap: () async {
                  final m = await _pickMetric(s.lnGaugeM, 'ค่าในเกจ');
                  if (m != null) s.lnGaugeM = m;
                  set(() {});
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('ตัวเลขใหญ่', style: _t(17)),
                trailing: Text(_label(s.lnBigM), style: _t(17, c: _acc)),
                onTap: () async {
                  final m = await _pickMetric(s.lnBigM, 'ตัวเลขใหญ่');
                  if (m != null) s.lnBigM = m;
                  set(() {});
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }

  String _label(String name) {
    final m = _metric(name);
    return m == null ? name : gInfo(m, s).$1;
  }

  /// (ค่าที่โชว์, หน่วย, ชื่อ, ค่าตัวเลข, ต่ำ, สูง)
  (String, String, String, double?, double, double) _val(String name) {
    final m = _metric(name);
    if (m == null) return ('—', '', name, null, 0, 1);
    final i = gInfo(m, s);
    final raw = widget.hub.state == LinkState.connected ? gVal(m, widget.hub.data, s) : null;
    final v = _smooth(name, raw);
    return (_fmt(v, gDec(m, s)), i.$2, i.$1, v, i.$3, i.$4);
  }

  // เดาค่าระหว่างรอบอ่าน (แบบหน้าปัด Didissnap): K-Line ได้ค่าใหม่แค่ไม่กี่ครั้ง/วินาที
  //  → ใช้สปริงนุ่ม ๆ ไล่ไปหาค่าล่าสุดทุกเฟรม เข็ม/ตัวเลขวิ่งต่อเนื่อง ไม่กระโดดเป็นขั้น
  final _sm = <String, Smooth>{};
  final _smAt = <String, int>{};
  final _clock = Stopwatch()..start();

  static double _omega(String name) {
    final n = name.toUpperCase();
    if (n == 'RPM') return 22;
    if (n.contains('SPEED') || n == 'KM/H') return 12;
    if (n.contains('TEMP') || n.contains('COOLANT') || n == 'ECT' || n == 'IAT' || n.contains('OIL')) return 4;
    if (n.contains('VOLT') || n.contains('BATT')) return 5;
    if (n.contains('FUEL')) return 3;
    return 10;
  }

  // แบบเดียวกับหน้าเกจ Didissnap: สปริงนุ่ม ก้าว 1 ครั้งต่อเฟรมจอ ใช้เวลาเฟรมจริง (vsync)
  int _frame = 0, _frameAt = -1000000;
  double _frameDt = 0;
  final _stepped = <String, int>{};

  void _onFrame(double dt) {
    _frame++;
    _frameDt = dt;
    _frameAt = _clock.elapsedMicroseconds;
  }

  double? _smooth(String name, double? raw) {
    if (raw == null || !raw.isFinite) {
      _sm.remove(name);
      _smAt.remove(name);
      _stepped.remove(name);
      return raw;
    }
    final now = _clock.elapsedMicroseconds;
    final sm = _sm.putIfAbsent(name, Smooth.new);
    if (now - _frameAt < 100000) {
      // หน้าปัดกำลังวาดอยู่: ก้าวสปริงเฉพาะครั้งแรกของเฟรมนี้
      if (_stepped[name] != _frame) {
        sm.step(raw, _frameDt, _omega(name));
        _stepped[name] = _frame;
        _smAt[name] = now;
      }
      return sm.x;
    }
    // หน้าหลักถูกบัง (เช่นแบ่งจอ) ไม่มีเฟรม: ก้าวตามเวลาจริงแทน
    final dt = math.min(0.1, (now - (_smAt[name] ?? now)) / 1e6);
    _smAt[name] = now;
    sm.step(raw, dt, _omega(name));
    return sm.x;
  }

  /// เกจใหญ่: (ตำแหน่ง 0..1, เรดไลน์ 0..1, ค่าเรดไลน์)
  (double, double, double) _gaugePos((String, String, String, double?, double, double) g) {
    final red = s.lnGaugeM == 'RPM' ? s.redline.toDouble() : g.$5 + (g.$6 - g.$5) * 0.9;
    final span = (g.$6 - g.$5) == 0 ? 1.0 : g.$6 - g.$5;
    final f = g.$4 == null ? 0.0 : ((g.$4! - g.$5) / span).clamp(0.0, 1.0);
    return (f, ((red - g.$5) / span).clamp(0.0, 1.0), red);
  }

  /// ส่งค่าให้หน้าปัดย่อ (แบ่งจอ) — หน้าต่างนั้นไม่ต่อรถเอง อ่านจากตรงนี้
  void _pushMini() {
    final g = _val(s.lnGaugeM), big = _val(s.lnBigM);
    final (f, rf, red) = _gaugePos(g);
    final st = widget.hub.state;
    final j = jsonEncode({
      'c': st == LinkState.connected ? 2 : st == LinkState.connecting ? 1 : 0,
      'st': s.lnGauge,
      'g': {'t': g.$1, 'u': g.$2.isEmpty ? g.$3 : g.$2, 'f': f, 'rf': rf, 'lo': g.$5, 'hi': g.$6, 'red': red},
      'b': {'t': big.$1, 'u': big.$2.isEmpty ? big.$3 : big.$2},
      'tl': [
        for (final n in s.lnTiles.take(4))
          () {
            final v = _val(n);
            return {'l': v.$3, 't': v.$1, 'u': v.$2};
          }(),
      ],
    });
    Native.m.invokeMethod<void>('miniPut', j).then((_) {}, onError: (_) {});
  }

  Future<void> _openMini() async {
    bool ok = false;
    try {
      ok = await Native.m.invokeMethod<bool>('openMini') == true;
    } catch (_) {}
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('เปิดหน้าปัดย่อไม่ได้')));
      return;
    }
    if (!await Native.splitHelperOn()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 6),
        content: Text('ใช้โหมดแบ่งจอของจอ แล้วเลือก "Didi หน้าปัดย่อ" คู่กับแอปอื่น · หรือเปิด "ตัวช่วยแบ่งจอ" ในตั้งค่า ให้แบ่งเองอัตโนมัติ'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    _lnFx = s.lnFx;
    return PopScope(
      canPop: false, // หน้าหลัก: ปุ่มย้อนกลับไม่ปิดแอป
      child: Scaffold(
        backgroundColor: Colors.black,
        body: !_has3d
            ? _home1()
            : Stack(children: [
                PageView.builder(
                  controller: _hpc,
                  itemCount: 2,
                  onPageChanged: (i) => setState(() => _hp = i),
                  itemBuilder: (_, i) => i == 0 ? _home1() : _home3d(),
                ),
                // ขีดบอกว่าอยู่หน้าไหน
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 3,
                  child: IgnorePointer(
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (var i = 0; i < 2; i++)
                        Container(
                          key: ValueKey('hp$i'),
                          width: _hp == i ? 28 : 14,
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(color: _hp == i ? _acc : const Color(0x66FFFFFF), borderRadius: BorderRadius.circular(2)),
                        ),
                    ]),
                  ),
                ),
              ]),
      ),
    );
  }

  Widget _home1() => Stack(children: [
        Positioned.fill(child: RepaintBoundary(child: LnBackground(style: s.lnBg, path: s.lnBgPath, dim: s.lnBgDim))),
        SafeArea(
          child: Center(
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(width: 1280, height: 720, child: _body()),
            ),
          ),
        ),
      ]);

  /// หน้าหลักรถ 3D · มีหน้าอื่นทับเต็มจอ = ถอดออก (หยุดวาด 3D คืนแรงเครื่องให้หน้าที่เปิดอยู่)
  Widget _home3d() => ValueListenableBuilder<bool>(
        valueListenable: lnCovered,
        builder: (_, covered, __) => covered
            ? const ColoredBox(color: Color(0xFF050A10), child: SizedBox.expand())
            : SafeArea(child: Drive3dPage(key: ValueKey('home3d${s.drivePack}'), hub: widget.hub, onDash: _openDash, onSettings: _launcherSettings)),
      );

  /// เลือกว่าจะใช้รถ 3D เป็นหน้าหลักแบบไหน (ในตั้งค่า Launcher)
  Widget _home3dSetting(StateSetter set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('หน้าหลักรถ 3D', style: _t(18, w: FontWeight.w500)),
        const SizedBox(height: 4),
        Text(s.drivePack.isEmpty ? 'นำเข้าไฟล์ Didi Monitor (.apk) ก่อน แล้วจะมีหน้าหลักเพิ่มอีกหน้า' : 'ปัดซ้าย / ขวาที่หน้าหลักเพื่อสลับ · ปุ่มโฮมของจอกลับมาหน้าแรกที่เลือก',
            style: _t(13, c: _mute)),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 8, children: [
          if (s.drivePack.isNotEmpty)
            for (final (i, n) in const [(0, 'ไม่ใช้'), (1, 'เป็นหน้าที่ 2'), (2, 'เปิดมาเจอก่อน')])
              ChoiceChip(
                label: Text(n, style: _t(16, c: s.lnHome3d == i ? Colors.black : _ink)),
                selected: s.lnHome3d == i,
                selectedColor: _acc,
                backgroundColor: _cell,
                onSelected: (_) {
                  s.lnHome3d = i;
                  set(() {});
                  if (mounted) setState(() {});
                  _syncHp();
                },
              ),
          ActionChip(
            backgroundColor: _cell,
            label: Text(_pack3d ? 'กำลังนำเข้า...' : s.drivePack.isEmpty ? 'นำเข้าไฟล์' : 'เปลี่ยนไฟล์', style: _t(16)),
            onPressed: _pack3d ? null : () => _import3d(set),
          ),
        ]),
        const Divider(height: 28),
      ]);

  bool _pack3d = false;
  Future<void> _import3d(StateSetter set) async {
    final msg = ScaffoldMessenger.maybeOf(context);
    void upd() {
      if (!mounted) return;
      setState(() {});
      try {
        set(() {}); // แผ่นตั้งค่าอาจถูกปิดไปแล้ว
      } catch (_) {}
    }

    final r = await pickDrivePack(s, onBusy: () {
      _pack3d = true;
      upd();
    });
    _pack3d = false;
    upd();
    _syncHp();
    if (r != null && msg != null && msg.mounted) msg.showSnackBar(SnackBar(content: Text(r)));
  }

  Widget _body() {
    final now = DateTime.now();
    final st = widget.hub.state;
    final (pillBg, pillFg, dot, pillTx) = switch (st) {
      LinkState.connected => (const Color(0xFF13261A), const Color(0xFF7EE2A8), const Color(0xFF3DDC84), 'Superlink · เชื่อมต่อแล้ว'),
      LinkState.connecting => (const Color(0xFF2A2310), const Color(0xFFFFD27A), const Color(0xFFFFB300), 'กำลังเชื่อมต่อ…'),
      _ => (_panel, _mute, const Color(0xFF5B636D), 'ยังไม่เชื่อมต่อรถ'),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
      child: Column(children: [
        SizedBox(
          height: 48,
          child: Row(children: [
            Text('${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}', style: _t(34, w: FontWeight.w500)),
            const SizedBox(width: 14),
            Text(langEn.value ? '${_wdEn[now.weekday - 1]} ${now.day} ${_moEn[now.month - 1]}' : '${_wd[now.weekday - 1]} ${now.day} ${_mo[now.month - 1]}', style: _t(17, c: _mute)),
            // ไฟเลี้ยว / ไฟหน้า ของรถ (ปิดฟังก์ชัน / ดับหมด = ว่าง)
            Expanded(child: Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: FittedBox(fit: BoxFit.scaleDown, child: LampStrip(hub: widget.hub, size: 38, plate: false))))),
            if (_notHome) ...[
              Material(
                color: const Color(0xFF3A2206),
                shape: const StadiumBorder(side: BorderSide(color: Color(0xFFFF9A4D))),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: _askHome,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.home_outlined, color: Color(0xFFFF9A4D), size: 20),
                      const SizedBox(width: 8),
                      Text('ตั้งเป็นหน้าหลักถาวร', style: _t(15, c: const Color(0xFFFFB27A))),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            // แตะ = ตั้งค่า Launcher · กดค้าง = โหมดเซอร์วิส (ใส่รหัส) — ไม่ใส่ tooltip เพราะ tooltip แย่งกดค้าง
            InkResponse(
              onTap: _launcherSettings,
              onLongPress: () => openServiceMode(context, widget.hub),
              radius: 24,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.wallpaper_outlined, color: _mute, size: 26),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: _panel,
              shape: const StadiumBorder(side: BorderSide(color: _line)),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: _openMini,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.vertical_split_outlined, color: _ink, size: 20),
                    const SizedBox(width: 8),
                    Text('แบ่งจอ', style: _t(15)),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(color: pillBg, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 9, height: 9, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text(pillTx, style: _t(15, c: pillFg)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        if (s.lnTheme == 4)
          Expanded(child: _showcase())
        else ...[
        SizedBox(
          height: 462,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(width: 776, child: RepaintBoundary(child: _FrameTick(builder: _dashPanel, onFrame: _onFrame))),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _musicCard()),
                const SizedBox(height: 16),
                SizedBox(height: 150, child: _favCard()),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        SizedBox(height: 112, child: _dock()),
        ],
      ]),
    );
  }

  BoxDecoration get _box => lnDeco();

  /// กรอบ + พื้นหลังที่เลือกเองของกรอบนั้น (k = dash / music / fav)
  Widget _framed(String k, BoxDecoration deco, EdgeInsets pad, Widget child, {double r = 20}) {
    final bg = s.lnFrBg(k);
    return Container(
      decoration: deco,
      child: Stack(children: [
        if (bg != 0)
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(1.5),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(r - 1.5),
                child: RepaintBoundary(child: LnFrameBg(style: bg, path: s.lnFrImg(k), dim: s.lnFrDim(k))),
              ),
            ),
          ),
        Padding(padding: pad, child: child),
      ]),
    );
  }

  /// แผ่นรองตัวเลข: มีพื้นหลังในกรอบ = แผ่นทึบ 72% อ่านชัดทุกพื้น
  BoxDecoration _plate({double r = 14}) =>
      s.lnFrBg('dash') != 0 ? BoxDecoration(color: const Color(0xB805070B), borderRadius: BorderRadius.circular(r)) : lnCellDeco();

  Widget _brand() => Align(
        alignment: Alignment.centerRight,
        child: Text('DESIGN BY DIDISSNAP.', style: TextStyle(fontFamily: s.lnBrandFont, fontSize: 15, color: const Color(0xFF7A8490), letterSpacing: 2, height: 1)),
      );

  Widget _dashPanel() {
    final g = _val(s.lnGaugeM);
    final gp = _gaugePos(g);
    final red = gp.$3;
    _lnRpmF = gp.$1;
    _lnRedF = gp.$2;
    final th = s.lnTheme;
    final night = th == 3;
    final body = switch (th) {
      1 => _dashCockpit(g, red),
      2 => _dashArc(g, red),
      3 => _dashNight(g, red),
      _ => _dashClassic(g, red),
    };
    return GestureDetector(
      onTap: _openDash,
      onLongPress: _gaugeMenu,
      child: _pulse(_framed(
        'dash',
        night
            ? BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0x22FFFFFF)))
            : lnDeco(live: true),
        th == 0 ? const EdgeInsets.fromLTRB(24, 20, 24, 20) : const EdgeInsets.fromLTRB(22, 16, 22, 16),
        Stack(children: [
          body,
          if (s.lnFps)
            Positioned(
              right: 0,
              top: 0,
              child: Text('$_lnFpsNow fps', style: _t(14, c: _lnFpsNow >= 50 ? const Color(0xFF3DDC84) : _lnFpsNow >= 30 ? const Color(0xFFFFC53D) : const Color(0xFFFF4D4D))),
            ),
        ]),
      )),
    );
  }

  Widget _dashClassic((String, String, String, double?, double, double) g, double red) {
    final big = _val(s.lnBigM);
    final tiles = s.lnTiles;
    return Row(children: [
      SizedBox(width: 400, height: 400, child: _gauge(g, red)),
      const SizedBox(width: 20),
      Expanded(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(big.$1, style: _t(110, w: FontWeight.w500, h: 1)))),
            const SizedBox(width: 10),
            Text(big.$2.isEmpty ? big.$3 : big.$2, style: _t(24, c: _mute)),
          ]),
          const SizedBox(height: 16),
          for (var r = 0; r < 2; r++) ...[
            Row(children: [
              for (var c = 0; c < 2; c++) ...[
                if (c == 1) const SizedBox(width: 12),
                Expanded(child: _tile(r * 2 + c, tiles[r * 2 + c])),
              ],
            ]),
            const SizedBox(height: 12),
          ],
          _hint(Text('แตะเพื่อเปิดหน้าปัดเต็มจอ · กดค้างเพื่อเปลี่ยนค่า', style: _t(14, c: _mute))),
          const SizedBox(height: 12),
          _brand(),
        ]),
      ),
    ]);
  }

  /// แถบไฟเปลี่ยนเกียร์ 12 ดวง (เริ่มติดที่ 55% ของเรดไลน์ · ถึงเรดไลน์ = แดงกะพริบทั้งแถบ)
  Widget _shiftBar(double h) {
    final f = _sweep(_lnRpmF), rf = _lnRedF <= 0 ? 1.0 : _lnRedF;
    final blink = f >= rf && (DateTime.now().millisecondsSinceEpoch ~/ 110).isEven;
    return SizedBox(
      height: h,
      child: Row(children: [
        for (var k = 0; k < 12; k++) ...[
          if (k > 0) const SizedBox(width: 5),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                color: f >= rf
                    ? (blink ? const Color(0xFFFF3B3B) : const Color(0xFF3A1010))
                    : f >= rf * (0.55 + 0.45 * k / 11)
                        ? (k < 6 ? const Color(0xFF3DDC84) : k < 9 ? const Color(0xFFFFD166) : const Color(0xFFFF4D4D))
                        : const Color(0x1FFFFFFF),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  /// ช่องค่าแบบมีสัญลักษณ์ (+ แถบระดับ)
  // ---- ลูกเล่นช่องค่า: ประวัติ 30 วิ (ทุก 0.3 วิ) · ค่าต่ำ/สูงสุด · ช่องที่พลิกอยู่
  final _hist = <String, List<double>>{};
  final _mm = <String, (double, double)>{};
  final _flip = <String>{};

  void _sampleTiles() {
    if (widget.hub.state != LinkState.connected) return;
    for (final name in s.lnTiles.toSet()) {
      final v = _val(name).$4;
      if (v == null || !v.isFinite) continue;
      final h = _hist.putIfAbsent(name, () => <double>[]);
      h.add(v);
      if (h.length > 100) h.removeAt(0);
      final m = _mm[name];
      _mm[name] = m == null ? (v, v) : (math.min(m.$1, v), math.max(m.$2, v));
    }
  }

  Widget _vtile(int i, {double h = 96, bool bar = true, double vs = 28, bool line = false, VoidCallback? onLong}) {
    final name = s.lnTiles[i];
    final v = _val(name);
    final span = (v.$6 - v.$5) == 0 ? 1.0 : v.$6 - v.$5;
    final fr = v.$4 == null ? 0.0 : ((v.$4! - v.$5) / span).clamp(0.0, 1.0);
    final warn = lnSymWarn(name, v.$4);
    final kind = lnSymKind(name, v.$2);
    final key = '$i:$name';
    final flipped = s.lnFxFlip && _flip.contains(key);
    final hist = _hist[name] ?? const <double>[];
    final mm = _mm[name];
    // ค4: น้ำ/น้ำมันยังเย็น (< 70°C) = ฟ้า + WARM UP
    final cold = s.lnFxBand && (kind == 'coolant' || kind == 'oilt') && v.$4 != null && v.$4! < 70;
    final barCol = cold ? const Color(0xFF2A9DFF) : (kind == null ? _acc : lnSymColor(kind, warn));
    final pic = _tilePic(i, warn, (kind == 'coolant' || kind == 'oilt') && v.$4 != null && v.$4! < 70);
    // มีรูป / GIF ในช่อง: ตัวหนังสือขอบดำคม (เงา 8 ทิศ ไม่เบลอ) + เงาฟุ้งนิดหน่อย → อ่านออกบนรูปสีสด
    List<Shadow>? ol(double w) => pic == null
        ? null
        : [
            for (final (dx, dy) in const [(-1.0, -1.0), (0.0, -1.0), (1.0, -1.0), (-1.0, 0.0), (1.0, 0.0), (-1.0, 1.0), (0.0, 1.0), (1.0, 1.0)])
              Shadow(color: Colors.black, offset: Offset(dx * w, dy * w)),
            const Shadow(color: Color(0xCC000000), blurRadius: 4),
          ];
    TextStyle sm(double size) => _t(size, c: pic == null ? _mute : const Color(0xFFE8E8E8)).copyWith(shadows: ol(1.2));
    final valStyle = _t(vs, w: FontWeight.w500, h: 1.05, c: warn == 2 ? const Color(0xFFFF5A5A) : _ink)
        .copyWith(shadows: pic == null ? null : const [Shadow(color: Color(0xCC000000), blurRadius: 5)]);
    // มีรูปในช่อง: ขอบดำจริงรอบตัวอักษร (ตัวเลขหนาตามขนาด · ชื่อ / หน่วยบางกว่า)
    final vStroke = pic == null ? 0.0 : math.max(3.0, vs * 0.14);
    final sStroke = pic == null ? 0.0 : 2.6;
    final blink = (DateTime.now().millisecondsSinceEpoch ~/ 300).isEven;
    final front = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        if (s.lnIcons && kind != null) ...[lnSym(name, v.$4, 22, unit: v.$2, glow: !line), const SizedBox(width: 6)],
        Expanded(child: LnOutlineText(v.$3, sm(13), stroke: sStroke, maxLines: 1, overflow: TextOverflow.ellipsis)),
        if (cold)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(color: const Color(0xFF1E5BD8), borderRadius: BorderRadius.circular(6)),
            child: Text('WARM UP', style: _t(9.5, w: FontWeight.w700)),
          )
        else if (s.lnFxMm && mm != null)
          LnOutlineText('↓${_fmt(mm.$1, 0)} ↑${_fmt(mm.$2, 0)}', sm(10.5), stroke: sStroke),
      ]),
      const Spacer(),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Padding(
          // เผื่อที่ให้ขอบดำ (ไม่ให้โดนตัดขอบซ้าย)
          padding: EdgeInsets.symmetric(horizontal: vStroke / 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            s.lnFxRoll ? LnRollText(v.$1, valStyle, stroke: vStroke) : LnOutlineText(v.$1, valStyle, stroke: vStroke),
            if (v.$2.isNotEmpty) LnOutlineText(' ${v.$2}', sm(14), stroke: sStroke),
          ]),
        ),
      ),
      if (bar) ...[
        const SizedBox(height: 6),
        Container(
          height: 4,
          decoration: BoxDecoration(color: const Color(0x22FFFFFF), borderRadius: BorderRadius.circular(2)),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: fr,
            child: Container(decoration: BoxDecoration(color: barCol, borderRadius: BorderRadius.circular(2))),
          ),
        ),
      ],
    ]);
    // ค6: ด้านหลัง = กราฟ 30 วิ + ต่ำ/สูงสุด
    final back = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('${v.$3} · 30 วิ', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12, c: _mute))),
        if (mm != null) Text('↓${_fmt(mm.$1, 1)} ↑${_fmt(mm.$2, 1)}', style: _t(10.5, c: _mute)),
      ]),
      const SizedBox(height: 4),
      Expanded(child: CustomPaint(painter: LnSparkPainter(hist, const Color(0xFFFFB27A), big: true, lo: v.$5, hi: v.$6), size: Size.infinite)),
    ]);
    // ค1: กรอบเรืองส้ม / แดงกะพริบเมื่อค่าเกินเกณฑ์
    final warnDeco = !s.lnFxWarn || warn == 0 || line
        ? null
        : BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: warn == 2 ? (blink ? const Color(0xFFFF2A2A) : const Color(0x66FF2A2A)) : const Color(0xFFFFB000), width: 2),
            boxShadow: [BoxShadow(color: (warn == 2 ? const Color(0xFFFF2A2A) : const Color(0xFFFFB000)).withValues(alpha: warn == 2 && !blink ? 0.15 : 0.45), blurRadius: 14)],
          );
    return GestureDetector(
      onTap: s.lnFxFlip ? () => setState(() => _flip.contains(key) ? _flip.remove(key) : _flip.add(key)) : null,
      onLongPress: onLong ?? () => _scTileMenu(i, allowDel: false),
      child: Container(
        height: h,
        clipBehavior: line ? Clip.none : Clip.antiAlias,
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
        decoration: line ? const BoxDecoration(border: Border(top: BorderSide(color: Color(0x33FFFFFF)))) : _plate(),
        foregroundDecoration: warnDeco,
        child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
          // รูป / GIF ในช่อง (แทนเส้นกราฟ) · ชิดขวา เต็มความสูงช่อง
          if (pic != null && !flipped)
            Positioned(
              right: -8,
              top: -6,
              bottom: -6,
              child: IgnorePointer(child: AspectRatio(aspectRatio: 1, child: RepaintBoundary(child: _picThumb(pic)))),
            ),
          // ค2: เส้นกราฟจาง ๆ หลังตัวเลข
          if (pic == null && s.lnFxSpark && !flipped && hist.length > 2)
            Positioned(
              left: -12,
              right: -10,
              bottom: bar ? 10 : -8,
              height: 34,
              child: IgnorePointer(child: CustomPaint(painter: LnSparkPainter(hist, cold ? const Color(0xFF2A9DFF) : barCol, lo: v.$5, hi: v.$6))),
            ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            transitionBuilder: (w, a) => AnimatedBuilder(
              animation: a,
              builder: (_, c) => Transform(alignment: Alignment.center, transform: Matrix4.identity()..rotateY((1 - a.value) * math.pi / 2), child: c),
              child: w,
            ),
            child: KeyedSubtree(key: ValueKey(flipped), child: flipped ? back : front),
          ),
        ]),
      ),
    );
  }

  (String, String) _bigVal() {
    final b = _val(s.lnBigM);
    return (b.$1, b.$2.isEmpty ? b.$3 : b.$2);
  }

  String _gTxt((String, String, String, double?, double, double) g) => '${g.$1} ${g.$2.isEmpty ? g.$3 : g.$2}';

  // ---- ธีม 1 Cockpit: ไฟเปลี่ยนเกียร์ + เกจเข็มเดิม + ความเร็วใหญ่ + 6 ช่องมีแถบระดับ
  Widget _dashCockpit((String, String, String, double?, double, double) g, double red) {
    final (bv, bu) = _bigVal();
    return Column(children: [
      _shiftBar(14),
      const SizedBox(height: 12),
      Expanded(
        child: Row(children: [
          SizedBox(width: 362, height: 362, child: _gauge(g, red)),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(bv, style: _t(92, w: FontWeight.w500, h: 1)))),
                const SizedBox(width: 8),
                Text(bu, style: _t(20, c: _mute)),
              ]),
              const SizedBox(height: 2),
              Text(_gTxt(g), style: _t(18, c: const Color(0xFFFFB020))),
              const Spacer(),
              for (var r = 0; r < 2; r++) ...[
                if (r == 1) const SizedBox(height: 10),
                Row(children: [
                  for (var c = 0; c < 3; c++) ...[
                    if (c > 0) const SizedBox(width: 10),
                    Expanded(child: _vtile(r * 3 + c, h: 100, vs: 24)),
                  ],
                ]),
              ],
              const SizedBox(height: 10),
              _brand(),
            ]),
          ),
        ]),
      ),
    ]);
  }

  // ---- ธีม 2 Arc band: แถบรอบโค้งพาดหัว (หรือเกจเข็ม) + ความเร็วตัวใหญ่ + 5 ช่องเรียงแถว
  Widget _dashArc((String, String, String, double?, double, double) g, double red) {
    final (bv, bu) = _bigVal();
    final top = s.lnThemeNeedle
        ? Row(children: [
            SizedBox(width: 280, height: 280, child: _gauge(g, red)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                FittedBox(fit: BoxFit.scaleDown, child: Text(bv, style: _t(130, w: FontWeight.w500, h: 1))),
                Text('$bu · ${_gTxt(g)}', style: _t(18, c: _mute)),
              ]),
            ),
          ])
        : Stack(children: [
            Positioned.fill(child: CustomPaint(painter: LnBandPainter(_sweep(_lnRpmF), _lnRedF))),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(children: [
                FittedBox(fit: BoxFit.scaleDown, child: Text(bv, style: _t(128, w: FontWeight.w500, h: 1))),
                Text('$bu · ${_gTxt(g)}', style: _t(18, c: _mute)),
              ]),
            ),
          ]);
    return Column(children: [
      Expanded(child: top),
      const SizedBox(height: 12),
      Row(children: [
        for (var c = 0; c < 5; c++) ...[
          if (c > 0) const SizedBox(width: 10),
          Expanded(child: _vtile(c, h: 98, vs: 24)),
        ],
      ]),
      const SizedBox(height: 8),
      _brand(),
    ]);
  }

  // ---- ธีม 3 Night minimal: ดำสนิท · ตัวเลขใหญ่ · เส้นบาง (หรือเกจเข็ม)
  Widget _dashNight((String, String, String, double?, double, double) g, double red) {
    final (bv, bu) = _bigVal();
    const amber = Color(0xFFFF9F1C);
    final f = _sweep(_lnRpmF);
    final left = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FittedBox(fit: BoxFit.scaleDown, child: Text(bv, style: _t(150, w: FontWeight.w500, h: 1, c: Colors.white))),
      Text(bu, style: _t(18, c: const Color(0xFF777777))),
      const SizedBox(height: 14),
      if (!s.lnThemeNeedle) ...[
        Container(
          height: 6,
          decoration: BoxDecoration(color: const Color(0xFF1C1C1C), borderRadius: BorderRadius.circular(3)),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: f.clamp(0.0, 1.0),
            child: Container(decoration: BoxDecoration(color: f >= _lnRedF ? const Color(0xFFFF3B3B) : amber, borderRadius: BorderRadius.circular(3))),
          ),
        ),
        const SizedBox(height: 6),
        Text(_gTxt(g), style: _t(18, c: amber)),
      ],
      const Spacer(),
      Row(children: [
        for (var c = 0; c < 3; c++) ...[
          if (c > 0) const SizedBox(width: 16),
          Expanded(child: _vtile(c, h: 90, bar: false, vs: 30, line: true)),
        ],
      ]),
    ]);
    return Row(children: [
      Expanded(child: left),
      if (s.lnThemeNeedle) ...[const SizedBox(width: 18), SizedBox(width: 330, height: 330, child: _gauge(g, red))],
    ]);
  }

  Widget _tile(int i, String name) {
    final v = _val(name);
    return GestureDetector(
      onLongPress: () async {
        final m = await _pickMetric(name, '${tr('ช่องที่')} ${i + 1}');
        if (m != null) s.setLnTile(i, m);
      },
      child: Container(
        height: 86,
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
        decoration: _plate(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (s.lnIcons && lnSymKind(name, v.$2) != null) ...[lnSym(name, v.$4, 20, unit: v.$2), const SizedBox(width: 6)],
            Expanded(child: Text(v.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(14, c: _mute))),
          ]),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: RichText(
                text: TextSpan(children: [
              TextSpan(text: v.$1, style: _t(32, w: FontWeight.w500, h: 1.1)),
              if (v.$2.isNotEmpty) TextSpan(text: ' ${v.$2}', style: _t(16, c: _mute)),
            ])),
          ),
        ]),
      ),
    );
  }

  // กวาดเข็มตอนเปิด/กลับมาหน้าหลัก: 0 → สุด → ค่าจริง (1.8 วินาที)
  DateTime _sweepFrom = DateTime.now();
  double _sweep(double f) {
    if (!s.lnFxSweep) return f;
    final t = DateTime.now().difference(_sweepFrom).inMilliseconds / 1000.0;
    if (t >= 1.8) return f;
    if (t < 0.9) return math.sin(t / 0.9 * math.pi / 2);
    final k = math.sin((t - 0.9) / 0.9 * math.pi / 2);
    return 1 - k + f * k;
  }

  // ---- ลูกเล่นเกจ: ค่าสูงสุดค้าง 10 วิ · หางเข็ม (ตำแหน่งย้อนหลังสั้น ๆ)
  double _pkF = 0;
  DateTime _pkAt = DateTime.fromMillisecondsSinceEpoch(0);
  final _trail = <double>[];

  String get _gearTxt {
    final d = widget.hub.data;
    if (widget.hub.state != LinkState.connected) return '–';
    final gr = estimateGear(HondaLive.gearRpm(d), d.speed, s.gearRatios, type: s.gearType);
    return gr.isEmpty ? 'N' : gr;
  }

  Widget _gauge((String, String, String, double?, double, double) g, double red) {
    final (f, rf, _) = _gaugePos(g);
    final b = _val(s.lnBigM);
    final ff = _sweep(f);
    final now = DateTime.now();
    // ค่าสูงสุดค้าง: ใหม่สูงกว่า = จำ · เกิน 10 วิ = ค่อย ๆ ลดตามค่าจริง
    if (ff >= _pkF) {
      _pkF = ff;
      _pkAt = now;
    } else if (now.difference(_pkAt).inMilliseconds > 10000) {
      _pkF = math.max(ff, _pkF - 0.01);
    }
    _trail.add(ff);
    if (_trail.length > 4) _trail.removeAt(0);
    final round = lnGaugeGeom(s.lnGauge, const Size(10, 10)) != null;
    // เกียร์: เกจเข็มแบบ 4–11 โชว์ตรงกลาง (แทนตัวเลขใหญ่) · แบบอื่นเป็นป้ายมุมซ้ายบน
    final gearMid = s.lnFxGear && s.lnGauge >= 4;
    final base = lnGauge(s.lnGauge, g.$1, g.$2.isEmpty ? g.$3 : g.$2, ff, rf, g.$5, g.$6, red,
        center: gearMid ? _gearTxt : b.$1, centerUnit: gearMid ? 'GEAR' : (b.$2.isEmpty ? b.$3 : b.$2));
    if (!s.lnFxShift && !s.lnFxPeak && !s.lnFxTrail && !(s.lnFxGear && !gearMid)) return base;
    final pkAge = now.difference(_pkAt).inMilliseconds;
    final pkVal = g.$5 + (g.$6 - g.$5) * _pkF;
    return Stack(fit: StackFit.expand, children: [
      base,
      IgnorePointer(
        child: CustomPaint(
          painter: LnGaugeFxPainter(
            style: s.lnGauge,
            f: ff,
            rf: rf,
            shift: s.lnFxShift,
            peak: _pkF,
            peakAlpha: !s.lnFxPeak || _pkF - ff < 0.02 ? 0 : (1 - pkAge / 12000).clamp(0.35, 1.0),
            trailLo: s.lnFxTrail ? _trail.reduce(math.min) : 0,
            trailHi: s.lnFxTrail ? _trail.reduce(math.max) : 0,
            peakText: round ? '' : _fmt(pkVal, 0),
            gear: s.lnFxGear && !gearMid ? _gearTxt : '',
            blink: (now.millisecondsSinceEpoch ~/ 110).isEven,
          ),
        ),
      ),
    ]);
  }

  /// ขอบกรอบเกจเต้นแดงตอนชนเรดไลน์
  Widget _pulse(Widget child, {double r = 20}) {
    if (!s.lnFxPulse) return child;
    final on = _lnRpmF >= (_lnRedF <= 0 ? 1.0 : _lnRedF) && widget.hub.state == LinkState.connected && (DateTime.now().millisecondsSinceEpoch ~/ 160).isEven;
    return Container(
      foregroundDecoration: on
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(r),
              border: Border.all(color: const Color(0xFFFF2A2A), width: 3),
              boxShadow: const [BoxShadow(color: Color(0x88FF2A2A), blurRadius: 24, spreadRadius: 2)],
            )
          : null,
      child: child,
    );
  }

  // ---- เป็นหน้าหลักถาวรหรือยัง (ไม่ใช่ = ระบบถาม "ใช้แอปไหนเป็นหน้าหลัก" ทุกครั้งที่บิดกุญแจ/กด Home)
  bool _notHome = false;
  Future<void> _checkHome({bool log = false}) async {
    try {
      final m = await Native.m.invokeMethod<Map<Object?, Object?>>('homeState');
      if (m == null || !mounted) return;
      final def = m['default'] == true;
      if (log || def == _notHome) AppLog.i('หน้าหลักเริ่มต้น: ${def ? 'Didi Launcher' : 'ยังไม่ได้ตั้ง (${m['holder']})'} · role=${m['role']} · API ${m['sdk']}');
      if (def == _notHome) setState(() => _notHome = !def);
    } catch (_) {}
  }

  Future<void> _askHome() async {
    try {
      await Native.m.invokeMethod<bool>('requestHome');
    } catch (_) {}
    await Future<void>.delayed(const Duration(seconds: 2));
    await _checkHome();
  }

  // ---- แผนที่เล็ก (ช่องล่างซ้าย Showcase)
  String get _mapPkg {
    if (AppCatalog.has(s.lnMapApp)) return s.lnMapApp;
    const g = 'com.google.android.apps.maps';
    return AppCatalog.has(g) ? g : '';
  }

  void _openMapApp() => _launchOrPick(_mapPkg, (p) => setState(() => s.lnMapApp = p));

  Future<void> _mapMenu({bool big = false}) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _panel,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 8), child: Text('แผนที่', style: _t(18, w: FontWeight.w500))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(spacing: 8, children: [
              for (final i in [1, 2, 3])
                ChoiceChip(
                  label: Text(MapStyle.of(i).name, style: _t(15, c: s.lnMapStyle == i ? Colors.black : _ink)),
                  selected: s.lnMapStyle == i,
                  selectedColor: _acc,
                  backgroundColor: _cell,
                  onSelected: (_) => Navigator.pop(ctx, 'st$i'),
                ),
            ]),
          ),
          ListTile(
            leading: const Icon(Icons.map_outlined, color: _ink),
            title: Text('แอปที่เปิดเมื่อแตะ: ${AppCatalog.labels[_mapPkg] ?? 'ยังไม่ได้เลือก'}', style: _t(16)),
            onTap: () => Navigator.pop(ctx, 'app'),
          ),
          ListTile(
            leading: const Icon(Icons.gif_box_outlined, color: _ink),
            title: Text('กลับไปใช้ภาพ GIF', style: _t(16)),
            onTap: () => Navigator.pop(ctx, 'gif'),
          ),
        ]),
      ),
    );
    if (v == null || !mounted) return;
    if (v.startsWith('st')) s.lnMapStyle = int.parse(v.substring(2));
    if (v == 'gif') {
      if (big) {
        s.lnBigCard = 0;
      } else {
        s.lnSmallCard = 0;
      }
    }
    if (v == 'app') {
      final p = await _pickApp();
      if (p != null) s.lnMapApp = p;
    }
    if (mounted) setState(() {});
  }

  Future<void> _pollNp() async {
    try {
      final r = await Native.m.invokeMethod<Map<Object?, Object?>>('nowPlaying');
      if (r != null && mounted) _np = r;
    } catch (_) {}
  }

  bool get _npOk => _np['ok'] == true;
  String get _npTitle => '${_np['title'] ?? ''}';
  String get _npArtist => '${_np['artist'] ?? ''}';

  /// ปุ่มเพลง: สั่งแอปเพลงที่เลือกไว้ตรง ๆ (ไม่มีแอปเลือก = สั่งแอปที่เล่นอยู่)
  ///  แอปเลือกไว้ยังไม่เปิด → ส่งปุ่ม Play ให้แอปนั้น ถ้ายังไม่เล่นใน 2 วิ = เปิดแอปให้
  Future<void> _media(String key) async {
    final pkg = AppCatalog.has(s.lnMusic) ? s.lnMusic : '';
    String? r;
    try {
      r = await Native.m.invokeMethod<String>('mediaKey', {'key': key, 'pkg': pkg});
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await _pollNp();
    if (mounted) setState(() {});
    if (key == 'play' && pkg.isNotEmpty && r == 'bcast') {
      await Future<void>.delayed(const Duration(milliseconds: 1600));
      await _pollNp();
      if (!mounted) return;
      if (!(_np['pkg'] == pkg && _np['playing'] == true)) await AppCatalog.launch(pkg);
      setState(() {});
    }
  }

  /// ช่องเพลง: ใส่รูป / GIF เป็นพื้นหลัง (เลือก · ปรับความมืด · เอาออก)
  Future<void> _musicBgSheet() async {
    Future<void> pick() async {
      final d = await _pickImg('lnfr_music_');
      if (d == null) return;
      final old = s.lnFrImg('music');
      s.setLnFrImg('music', d);
      s.setLnFrBg('music', 4);
      if (old.isNotEmpty && old != d) {
        try {
          File(old).deleteSync();
        } catch (_) {}
      }
      if (mounted) setState(() {});
    }

    if (s.lnFrBg('music') != 4) {
      await pick();
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('พื้นหลังช่องเพลง', style: _t(18, w: FontWeight.w500)),
              const SizedBox(height: 8),
              SizedBox(
                height: 90,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LnFrameBg(style: 4, path: s.lnFrImg('music'), dim: s.lnFrDim('music'), preview: true),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.image_outlined, color: _acc),
                title: Text('เปลี่ยนรูป / GIF', style: _t(16)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await pick();
                },
              ),
              Row(children: [
                const SizedBox(width: 16),
                Text('ความมืด', style: _t(15, c: _mute)),
                Expanded(
                  child: Slider(
                    value: s.lnFrDim('music').toDouble(),
                    min: 0,
                    max: 85,
                    divisions: 17,
                    activeColor: _acc,
                    label: '${s.lnFrDim('music')}%',
                    onChanged: (v) {
                      s.setLnFrDim('music', v.round());
                      set(() {});
                      if (mounted) setState(() {});
                    },
                  ),
                ),
              ]),
              ListTile(
                leading: const Icon(Icons.hide_image_outlined, color: _mute),
                title: Text('เอาพื้นหลังออก', style: _t(16)),
                onTap: () {
                  s.setLnFrBg('music', 0);
                  Navigator.pop(ctx);
                  if (mounted) setState(() {});
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// ช่องเพลงเล็ก (แทนแอปใช้ประจำ): ชื่อเพลงเต็มแถว (ยาวเกิน = เลื่อนให้เห็นครบ) · ปุ่มกลับ · เล่น · ถัดไป อยู่แถวล่าง
  Widget _miniMusic() {
    final playing = _np['playing'] == true;
    Widget b(IconData ic, String key, {bool main = false, double sz = 50}) => SizedBox(
          width: main ? sz + 10 : sz,
          height: main ? sz + 10 : sz,
          child: Material(
            color: main ? _acc : (s.lnFrBg('music') != 0 ? const Color(0x99000000) : Colors.transparent),
            shape: CircleBorder(side: main ? BorderSide.none : const BorderSide(color: Color(0xFF333944))),
            child: InkWell(customBorder: const CircleBorder(), onTap: () => _media(key), child: Icon(ic, color: main ? Colors.black : _ink, size: main ? 30 : 24)),
          ),
        );
    final title = _npTitle;
    final icon = GestureDetector(
      onTap: () => _launchOrPick(s.lnMusic, (p) => setState(() => s.lnMusic = p)),
      onLongPress: () => _slotMenu(s.lnMusic, (p) => setState(() => s.lnMusic = p)),
      child: AppCatalog.has(s.lnMusic)
          ? AppIcon(s.lnMusic, size: 50, label: AppCatalog.labels[s.lnMusic]!)
          : Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(border: Border.all(color: const Color(0xFF5A3510)), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.library_music_outlined, color: Color(0xFFFF9A4D), size: 26),
            ),
    );
    final info = !AppCatalog.has(s.lnMusic) && _npTitle.isEmpty
        ? GestureDetector(
            onTap: () => _launchOrPick('', (p) => setState(() => s.lnMusic = p)),
            child: Text('แตะเพื่อเลือกแอปเพลง', maxLines: 2, style: _t(15, c: const Color(0xFFFFB27A))),
          )
        : !_npOk
        ? GestureDetector(
            onTap: () => showMediaAccessGuide(context),
            child: Text('${AppCatalog.labels[s.lnMusic] ?? ''}\nแตะเพื่อเปิดสิทธิ์โชว์ชื่อเพลง', maxLines: 2, style: _t(14, c: const Color(0xFFFFB27A))),
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            MarqueeText(title.isEmpty ? '—' : title, style: _t(19, w: FontWeight.w500)),
            if (_npArtist.isNotEmpty) MarqueeText(_npArtist, style: _t(14, c: _mute)),
          ]);
    final header = Row(children: [
      const Icon(Icons.music_note_rounded, color: _mute, size: 18),
      const SizedBox(width: 6),
      Text('เพลง', style: _t(15, c: _mute)),
      const Spacer(),
      InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: _musicBgSheet,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(s.lnFrBg('music') == 4 ? Icons.image_rounded : Icons.add_photo_alternate_outlined, color: _mute, size: 20),
        ),
      ),
      const SizedBox(width: 6),
      InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => s.lnFavMode = 0),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.apps_rounded, color: _mute, size: 20),
            const SizedBox(width: 4),
            Text('แอปใช้ประจำ', style: _t(13, c: _mute)),
          ]),
        ),
      ),
    ]);
    // พื้นหลังใช้ชุดเดียวกับ "กรอบเพลง" (รูป / GIF / ลาย) · ตั้งเร็วได้จากปุ่มรูปที่หัวช่อง
    return _framed(
      'music',
      _box,
      const EdgeInsets.fromLTRB(18, 12, 18, 12),
      LayoutBuilder(builder: (context, box) {
        // สูงพอ: ชื่อเพลงเต็มแถว แล้วปุ่มลงไปแถวล่าง · เตี้ย: แถวเดียวแบบเดิม (ชื่อเพลงยังเลื่อนได้)
        final tall = box.maxHeight >= 150;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          header,
          const Spacer(),
          if (tall) ...[
            Row(children: [icon, const SizedBox(width: 12), Expanded(child: info)]),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              b(Icons.skip_previous_rounded, 'prev', sz: 46),
              const SizedBox(width: 18),
              b(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, 'play', main: true, sz: 46),
              const SizedBox(width: 18),
              b(Icons.skip_next_rounded, 'next', sz: 46),
            ]),
          ] else
            Row(children: [
              icon,
              const SizedBox(width: 12),
              Expanded(child: info),
              const SizedBox(width: 10),
              b(Icons.skip_previous_rounded, 'prev'),
              const SizedBox(width: 8),
              b(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, 'play', main: true),
              const SizedBox(width: 8),
              b(Icons.skip_next_rounded, 'next'),
            ]),
          const Spacer(),
        ]);
      }),
    );
  }

  Widget _musicCard() {
    if (s.lnCard == 1) return RepaintBoundary(child: LnGifCard(settings: s, onChanged: () => mounted ? setState(() {}) : null));
    final pkg = s.lnMusic;
    final has = AppCatalog.has(pkg);
    Widget btn(IconData ic, String key, {bool main = false}) => SizedBox(
          width: main ? 68 : 56,
          height: main ? 68 : 56,
          child: Material(
            color: main ? _acc : Colors.transparent,
            shape: CircleBorder(side: main ? BorderSide.none : const BorderSide(color: Color(0xFF333944))),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _media(key),
              child: Icon(main && _np['playing'] == true ? Icons.pause_rounded : ic, color: main ? Colors.black : _ink, size: main ? 30 : 24),
            ),
          ),
        );
    return _framed(
      'music',
      _box,
      const EdgeInsets.fromLTRB(22, 20, 22, 20),
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Row(children: [
          Expanded(child: Text(_hintOn ? 'เพลง · ปุ่มควบคุมใช้กับแอปที่กำลังเล่นอยู่' : 'เพลง', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(14, c: _mute))),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () async {
              s.lnCard = 1;
              setState(() {});
              if (s.lnGifs.isEmpty) await LnGifCard.manage(context, s);
              if (mounted) setState(() {});
            },
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.gif_box_outlined, color: _mute, size: 22),
                const SizedBox(width: 4),
                Text('ภาพ GIF', style: _t(13, c: _mute)),
              ]),
            ),
          ),
        ]),
        GestureDetector(
          onTap: () => _launchOrPick(pkg, (p) => s.lnMusic = p),
          onLongPress: () => _slotMenu(pkg, (p) => s.lnMusic = p),
          child: Row(children: [
            AppIcon(has ? pkg : '', size: 52, label: has ? AppCatalog.labels[pkg]! : '♪'),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(has ? AppCatalog.labels[pkg]! : 'เลือกแอปเพลง', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(24, w: FontWeight.w500)),
                if (_npOk && _npTitle.isNotEmpty)
                  MarqueeText(_npArtist.isEmpty ? _npTitle : '$_npTitle · $_npArtist', style: _t(15, c: _ink))
                else if (has)
                  _hint(Text('แตะเพื่อเปิด · กดค้างเพื่อเปลี่ยน', style: _t(15, c: _mute)))
                else
                  Text('แตะเพื่อเลือกแอปที่ใช้ฟังเพลง', style: _t(15, c: _mute)),
              ]),
            ),
          ]),
        ),
        Row(children: [
          btn(Icons.skip_previous_rounded, 'prev'),
          const SizedBox(width: 14),
          btn(Icons.play_arrow_rounded, 'play', main: true),
          const SizedBox(width: 14),
          btn(Icons.skip_next_rounded, 'next'),
        ]),
      ]),
    );
  }

  Widget _favCard() {
    if (s.lnFavMode == 1) return _miniMusic();
    final fav = s.lnFav;
    return _framed(
      'fav',
      _box,
      const EdgeInsets.fromLTRB(18, 12, 18, 10),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('แอปใช้ประจำ', style: _t(15, c: _mute)),
          const SizedBox(width: 10),
          Expanded(child: _hint(Text('กดค้างที่แอปเพื่อเปลี่ยน', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(13, c: _mute)))),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              setState(() => s.lnFavMode = 1);
              _pollNp();
            },
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.music_note_rounded, color: _mute, size: 20),
                const SizedBox(width: 4),
                Text('เพลง', style: _t(13, c: _mute)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Expanded(
          child: Row(children: [
            for (var i = 0; i < 4; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _launchOrPick(fav[i], (p) => s.setLnFav(i, p)),
                  onLongPress: () => _slotMenu(fav[i], (p) => s.setLnFav(i, p)),
                  child: AppCatalog.has(fav[i])
                      ? Column(children: [
                          AppIcon(fav[i], size: 58, label: AppCatalog.labels[fav[i]]!),
                          const SizedBox(height: 4),
                          Text(AppCatalog.labels[fav[i]]!, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(13)),
                        ])
                      : Column(children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                                border: Border.all(color: const Color(0xFF5A3510)), borderRadius: BorderRadius.circular(16)),
                            child: const Icon(Icons.add, color: Color(0xFFFF9A4D), size: 28),
                          ),
                          const SizedBox(height: 4),
                          Text('เพิ่มแอป', style: _t(13, c: const Color(0xFFFFB27A))),
                        ]),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  // ---- ธีม 4 Showcase: แถบแอปซ้าย · รูป/GIF ใหญ่ · เกจเข็ม · เพลง/แอปใช้ประจำ · ค่าจาก Superlink พร้อมสัญลักษณ์
  Widget _showcase() => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 76, child: _rail()),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 396,
              child: Stack(fit: StackFit.expand, children: [
                if (s.lnBigCard == 1)
                  LnMiniMap(hub: widget.hub, deco: lnDeco(), onTap: _openMapApp, onLong: () => _mapMenu(big: true), onNavTap: (p) => AppCatalog.launch(p))
                else
                  RepaintBoundary(child: LnGifCard(settings: s, onChanged: () => mounted ? setState(() {}) : null)),
                Positioned(
                    left: 16,
                    bottom: s.lnBigCard == 1 ? 24 : 12,
                    child: IgnorePointer(child: _hint(_hintChip(s.lnBigCard == 1 ? 'แตะ = เปิดแผนที่ · กดค้าง = ตั้งค่า' : 'แตะ = ภาพถัดไป · กดค้าง = จัดการภาพ')))),
              ]),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: 300,
                  child: Stack(fit: StackFit.expand, children: [
                    if (s.lnSmallCard == 1)
                      LnMiniMap(hub: widget.hub, deco: lnDeco(), onTap: _openMapApp, onLong: _mapMenu, onNavTap: (p) => AppCatalog.launch(p))
                    else
                      RepaintBoundary(child: LnGifCard(k: 1, settings: s, onChanged: () => mounted ? setState(() {}) : null)),
                    Positioned(
                        left: 10,
                        bottom: s.lnSmallCard == 1 ? 22 : 10,
                        child: IgnorePointer(child: _hint(_hintChip(s.lnSmallCard == 1 ? 'แตะ = เปิดแผนที่ · กดค้าง = ตั้งค่า' : 'กดค้าง = จัดการภาพ')))),
                  ]),
                ),
                const SizedBox(width: 16),
                Expanded(child: _favCard()),
              ]),
            ),
          ]),
        ),
        const SizedBox(width: 16),
        SizedBox(width: 400, child: RepaintBoundary(child: _FrameTick(builder: _showRight, onFrame: _onFrame))),
      ]);

  Widget _showRight() {
    final g = _val(s.lnGaugeM);
    final gp = _gaugePos(g);
    _lnRpmF = gp.$1;
    _lnRedF = gp.$2;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 396,
        child: GestureDetector(
          onTap: _openDash,
          onLongPress: _gaugeMenu,
          child: _pulse(_framed(
            'dash',
            lnDeco(live: true),
            const EdgeInsets.all(26),
            Stack(clipBehavior: Clip.none, children: [
              Center(child: AspectRatio(aspectRatio: 1, child: _gauge(g, gp.$3))),
              Positioned(left: 0, right: 0, top: -18, child: IgnorePointer(child: Center(child: _hint(_hintChip('แตะ = หน้าปัดเต็มจอ · กดค้าง = เปลี่ยนเกจ'))))),
              Positioned(
                left: 0,
                right: 0,
                bottom: -20,
                child: IgnorePointer(
                  child: Center(
                    child: Text('DESIGN BY DIDISSNAP.',
                        style: TextStyle(fontFamily: s.lnBrandFont, fontSize: 11.5, color: const Color(0xFF7A8490), letterSpacing: 2, height: 1)),
                  ),
                ),
              ),
              if (s.lnFps)
                Positioned(right: 0, top: 0, child: Text('$_lnFpsNow fps', style: _t(13, c: _lnFpsNow >= 50 ? const Color(0xFF3DDC84) : const Color(0xFFFFC53D)))),
            ]),
          )),
        ),
      ),
      const SizedBox(height: 16),
      Expanded(child: _framed('vals', lnDeco(), const EdgeInsets.all(10), _scVals())),
    ]);
  }

  Widget _hintChip(String m) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(10)),
        child: Text(m, style: _t(13, c: _mute)),
      );

  /// ช่องค่ารถของ Showcase: 1..6 ช่อง · กดค้าง = เปลี่ยน/เอาออก · ช่อง + = เพิ่ม
  Widget _scVals() {
    final n = s.lnScN;
    final cells = n + (n < 6 ? 1 : 0);
    final cols = cells <= 3 ? cells : (cells == 4 ? 2 : 3);
    final rows = (cells + cols - 1) ~/ cols;
    Widget cell(int k) {
      if (k >= cells) return const SizedBox();
      if (k == n) {
        return Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              final m = await _pickMetric(s.lnTiles[n], '${tr('ช่องที่')} ${n + 1}');
              if (m == null) return;
              s.setLnTile(n, m);
              s.lnScN = n + 1;
            },
            child: DecoratedBox(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x33FFFFFF))),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.add, color: _mute, size: 22),
                  _hint(Text('เพิ่มค่า', style: _t(12, c: _mute))),
                ]),
              ),
            ),
          ),
        );
      }
      return _vtile(k, h: double.infinity, vs: 22, onLong: () => _scTileMenu(k));
    }

    return Column(children: [
      for (var r = 0; r < rows; r++) ...[
        if (r > 0) const SizedBox(height: 8),
        Expanded(
          child: Row(children: [
            for (var c = 0; c < cols; c++) ...[
              if (c > 0) const SizedBox(width: 10),
              Expanded(child: cell(r * cols + c)),
            ],
          ]),
        ),
      ],
    ]);
  }

  // ---- รูปในช่องค่า
  bool _picOk(String p) => p.isNotEmpty && p != '-' && s.lnPicLib.contains(p);

  /// รูปที่ช่องนี้ควรโชว์ตอนนี้ (null = ไม่มี)
  String? _tilePic(int i, int warn, bool cold) {
    if (!s.lnPicOn) return null;
    final lib = s.lnPicLib;
    if (lib.isEmpty) return null;
    if (s.lnPicState) {
      final st = warn == 2 ? 'alarm' : warn == 1 ? 'warn' : cold ? 'warm' : '';
      if (st.isNotEmpty && _picOk(s.lnPicFor(st))) return s.lnPicFor(st);
    }
    final m = s.lnPicFor('tile$i');
    if (m == '-') return null;
    if (_picOk(m)) return m;
    return s.lnPicAuto ? lib[i % lib.length] : null;
  }

  Widget _picThumb(String p, {BoxFit fit = BoxFit.contain}) {
    if (!_picOk(p)) return const Icon(Icons.image_not_supported_outlined, color: _mute);
    return p.toLowerCase().endsWith('.gif')
        ? CachedGif(key: ValueKey(p), path: p, maxW: 192, fit: fit, filter: FilterQuality.none)
        : Image.file(File(p), fit: fit, cacheWidth: 192, gaplessPlayback: true, filterQuality: FilterQuality.none);
  }

  /// เลือกรูปจากคลัง → path · '' = อัตโนมัติ · '-' = ไม่มีรูป · null = ยกเลิก
  Future<String?> _pickPic(String title, {bool allowAuto = true}) => showModalBottomSheet<String>(
        context: context,
        backgroundColor: _panel,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: _t(18, w: FontWeight.w500)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                if (allowAuto) ActionChip(label: Text('อัตโนมัติ', style: _t(14)), onPressed: () => Navigator.pop(ctx, '')),
                ActionChip(label: Text(allowAuto ? 'ไม่มีรูป' : 'ไม่เปลี่ยนท่า', style: _t(14)), onPressed: () => Navigator.pop(ctx, '-')),
              ]),
              const SizedBox(height: 10),
              if (s.lnPicLib.isEmpty)
                Text('ยังไม่มีรูปในคลัง: ตั้งค่าหน้าหลัก → รูปในช่องค่า → นำเข้าชุดรูป', style: _t(14, c: _mute))
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: GridView.count(
                    shrinkWrap: true,
                    crossAxisCount: 6,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    children: [
                      for (final p in s.lnPicLib)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => Navigator.pop(ctx, p),
                          child: Ink(decoration: lnCellDeco(), child: Padding(padding: const EdgeInsets.all(4), child: _picThumb(p))),
                        ),
                    ],
                  ),
                ),
            ]),
          ),
        ),
      );

  Future<void> _scTileMenu(int i, {bool allowDel = true}) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _panel,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.swap_horiz, color: _ink), title: Text('เปลี่ยนค่า', style: _t(17)), onTap: () => Navigator.pop(ctx, 'chg')),
          if (s.lnPicOn)
            ListTile(leading: const Icon(Icons.image_outlined, color: _ink), title: Text('รูปในช่อง', style: _t(17)), onTap: () => Navigator.pop(ctx, 'pic')),
          if (allowDel && s.lnScN > 1)
            ListTile(leading: const Icon(Icons.remove_circle_outline, color: _ink), title: Text('เอาออก', style: _t(17)), onTap: () => Navigator.pop(ctx, 'del')),
          ListTile(leading: const Icon(Icons.restart_alt, color: _ink), title: Text('รีเซ็ตต่ำสุด/สูงสุด + กราฟ', style: _t(17)), onTap: () => Navigator.pop(ctx, 'rst')),
        ]),
      ),
    );
    if (v == 'del') s.removeLnScTile(i);
    if (v == 'pic') {
      final p = await _pickPic('${tr('รูปในช่อง')} ${i + 1}');
      if (p != null) s.setLnPicFor('tile$i', p);
    }
    if (v == 'rst') {
      _mm.remove(s.lnTiles[i]);
      _hist.remove(s.lnTiles[i]);
    }
    if (v == 'chg') {
      final m = await _pickMetric(s.lnTiles[i], '${tr('ช่องที่')} ${i + 1}');
      if (m != null) s.setLnTile(i, m);
    }
    if (mounted) setState(() {});
  }

  /// แถบแอปแนวตั้ง (ธีม Showcase): เพิ่ม/ลบ/เรียงเองได้ · กดค้าง = เมนู · ปุ่ม + = เพิ่ม
  Widget _rail() {
    final items = s.lnRail;
    Widget btn(Widget icon, String label, VoidCallback onTap, {VoidCallback? onLong, bool hi = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: SizedBox(
            width: 76,
            height: 76,
            child: _PressScale(
              child: Material(
                type: MaterialType.transparency,
                child: Ink(
                  decoration: lnDeco(r: 16, hi: hi),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: onTap,
                    onLongPress: onLong,
                    // ไม่มีชื่อใต้ไอคอน · ไอคอนทุกปุ่มขนาดเท่ากัน (ชื่อยังอ่านได้ด้วยโปรแกรมอ่านจอ)
                    child: Semantics(label: label, child: Center(child: SizedBox(width: 40, height: 40, child: FittedBox(child: icon)))),
                  ),
                ),
              ),
            ),
          ),
        );
    Widget item(int i) {
      final k = items[i];
      void set(String v) {
        final l = List<String>.from(items);
        l[i] = v;
        s.lnRail = l;
        if (mounted) setState(() {});
      }

      final long = () => _railMenu(i);
      switch (k) {
        case '@dash':
          return btn(const Icon(Icons.speed, color: _acc, size: 26), 'หน้าปัด', () => _openDash(), onLong: long);
        case '@lap':
          return btn(const Icon(Icons.timer_outlined, color: _ink, size: 26), 'Lap', _openLap, onLong: long);
        case '@all':
          return btn(const Icon(Icons.apps, color: Color(0xFFFF9A4D), size: 26), 'แอป',
              () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppsPage(settings: s))),
              onLong: long, hi: true);
      }
      final has = AppCatalog.has(k);
      final fb = k.contains('maps')
          ? ('แผนที่', Icons.place_outlined)
          : k == 'com.android.settings'
              ? ('ตั้งค่า', Icons.settings_outlined)
              : ('แอป', Icons.add_box_outlined);
      return btn(
        has ? AppIcon(k, size: 28, label: AppCatalog.labels[k]!) : Icon(fb.$2, color: _ink, size: 26),
        has ? AppCatalog.labels[k]! : fb.$1,
        () => _launchOrPick(k, set),
        onLong: long,
      );
    }

    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < items.length; i++) item(i),
        if (items.length < 7)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SizedBox(
              height: 76,
              width: 76,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _railAdd(),
                  child: DecoratedBox(
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x33FFFFFF))),
                    child: const Center(child: Icon(Icons.add, color: _mute, size: 30)),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  Future<String?> _railChoose() async {
    final v = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _panel,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (k, n, ic) in const [
            ('@dash', 'หน้าปัด', Icons.speed),
            ('@lap', 'Lap', Icons.timer_outlined),
            ('@all', 'แอปทั้งหมด', Icons.apps),
            ('pick', 'เลือกแอป…', Icons.add_box_outlined),
          ])
            ListTile(leading: Icon(ic, color: _ink), title: Text(n, style: _t(17)), onTap: () => Navigator.pop(ctx, k)),
        ]),
      ),
    );
    if (v == 'pick') return _pickApp();
    return v;
  }

  Future<void> _railAdd() async {
    final v = await _railChoose();
    if (v == null || v.isEmpty) return;
    s.lnRail = [...s.lnRail, v];
    if (mounted) setState(() {});
  }

  Future<void> _railMenu(int i) async {
    final l = List<String>.from(s.lnRail);
    final v = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _panel,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.swap_horiz, color: _ink), title: Text('เปลี่ยน', style: _t(17)), onTap: () => Navigator.pop(ctx, 'chg')),
          if (i > 0)
            ListTile(leading: const Icon(Icons.arrow_upward, color: _ink), title: Text('เลื่อนขึ้น', style: _t(17)), onTap: () => Navigator.pop(ctx, 'up')),
          if (i < l.length - 1)
            ListTile(leading: const Icon(Icons.arrow_downward, color: _ink), title: Text('เลื่อนลง', style: _t(17)), onTap: () => Navigator.pop(ctx, 'down')),
          if (l.length > 1)
            ListTile(leading: const Icon(Icons.remove_circle_outline, color: _ink), title: Text('เอาออก', style: _t(17)), onTap: () => Navigator.pop(ctx, 'del')),
        ]),
      ),
    );
    if (v == null) return;
    if (v == 'chg') {
      final n = await _railChoose();
      if (n == null || n.isEmpty) return;
      l[i] = n;
    } else if (v == 'up') {
      l.insert(i - 1, l.removeAt(i));
    } else if (v == 'down') {
      l.insert(i + 1, l.removeAt(i));
    } else if (v == 'del') {
      l.removeAt(i);
    }
    s.lnRail = l;
    if (mounted) setState(() {});
  }

  Widget _dock() {
    final dock = s.lnDock;
    const names = ['แผนที่', 'เพลง', 'วิทยุ', 'ตั้งค่า'];
    const icons = [Icons.place_outlined, Icons.music_note_outlined, Icons.radio_outlined, Icons.tune];
    Widget btn(Widget icon, String label, VoidCallback onTap, {VoidCallback? onLong, bool hi = false}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: _PressScale(
              child: Material(
                type: MaterialType.transparency,
                child: Ink(
                  decoration: lnDeco(r: 18, hi: hi),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: onTap,
                    onLongPress: onLong,
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      icon,
                      const SizedBox(height: 8),
                      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(15, c: hi ? const Color(0xFFFFB27A) : _ink)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
    return Row(children: [
      btn(const Icon(Icons.speed, color: _acc, size: 30), 'หน้าปัด', () => _openDash()),
      btn(const Icon(Icons.timer_outlined, color: _ink, size: 30), 'จับเวลา / Lap', _openLap),
      for (var i = 0; i < 4; i++)
        btn(
          AppCatalog.has(dock[i]) && i != 3 ? AppIcon(dock[i], size: 32, label: AppCatalog.labels[dock[i]]!) : Icon(icons[i], color: _ink, size: 30),
          AppCatalog.has(dock[i]) && i != 3 ? AppCatalog.labels[dock[i]]! : names[i],
          () => _launchOrPick(dock[i], (p) => s.setLnDock(i, p)),
          onLong: () => _slotMenu(dock[i], (p) => s.setLnDock(i, p)),
        ),
      btn(const Icon(Icons.apps, color: Color(0xFFFF9A4D), size: 30), 'แอปทั้งหมด',
          () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppsPage(settings: s))),
          hi: true),
    ]);
  }
}

/// เกจใหญ่ 4 แบบ (ใช้ทั้งหน้าหลักและหน้าปัดย่อ) · [f] = ตำแหน่ง 0..1 · [rf] = เรดไลน์ 0..1
Widget lnGauge(int style, String text, String unit, double f, double rf, double lo, double hi, double red, {String center = '', String centerUnit = ''}) {
    final g = (text, unit, unit, null, lo, hi);
    if (style >= 4) return CustomPaint(painter: LnDialPainter(style, f, rf, lo, hi, text, unit, center: center, centerUnit: centerUnit), size: Size.infinite);
    switch (style) {
      case 1:
        return CustomPaint(
          painter: LnNeedlePainter(f, rf, g.$5, g.$6),
          child: Align(
            alignment: const Alignment(0, 0.55),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(g.$1, style: _t(40, w: FontWeight.w500)),
              Text(unit, style: _t(17, c: _mute)),
            ]),
          ),
        );
      case 2:
        const n = 20;
        final lit = (f * n).round();
        final redAt = (rf * n).floor();
        return Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(g.$1, style: _t(96, w: FontWeight.w500, h: 1)))),
            const SizedBox(width: 10),
            Text(unit, style: _t(20, c: _mute)),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            for (var i = 0; i < n; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: Container(
                  height: 72,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    color: i >= redAt
                        ? (i < lit ? const Color(0xFFFF3B30) : const Color(0xFF3A1A1A))
                        : i >= n * 0.5
                            ? (i < lit ? const Color(0xFFFFD200) : const Color(0xFF3A3418))
                            : (i < lit ? const Color(0xFF2ECC71) : const Color(0xFF1F3A2A)),
                  ),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(_fmt(g.$5, 0), style: _t(16, c: _mute)),
            Text(_fmt(g.$6, 0), style: _t(16, c: const Color(0xFFFF6B6B))),
          ]),
        ]);
      case 3:
        // ไฟเปลี่ยนเกียร์ 10 ดวง: เริ่มติดที่ 60% ของช่วงถึงเรดไลน์
        final start = rf * 0.6;
        final k = f <= start ? 0 : ((f - start) / (rf - start) * 10).clamp(0, 10).round();
        final flash = f >= rf && DateTime.now().millisecond < 500;
        return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 10; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: flash
                      ? const Color(0xFF2F7BFF)
                      : i < k
                          ? (i < 4 ? const Color(0xFF2ECC71) : i < 7 ? const Color(0xFFFFD200) : const Color(0xFFFF3B30))
                          : const Color(0xFF1A1D22),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 18),
          FittedBox(fit: BoxFit.scaleDown, child: Text(g.$1, style: _t(120, w: FontWeight.w600, h: 1))),
          const SizedBox(height: 12),
          Text('$unit · ${tr('ไฟเปลี่ยนเกียร์ที่')} ${_fmt(red, 0)}', style: _t(20, c: _mute)),
        ]);
      default:
        return CustomPaint(
          painter: LnArcPainter(f, rf),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SizedBox(height: 8),
            FittedBox(fit: BoxFit.scaleDown, child: Text(g.$1, style: _t(86, w: FontWeight.w500, h: 1))),
            Text(unit, style: _t(22, c: _mute)),
          ]),
        );
    }
  }

/// เกจโค้ง 270° (แบบในดีไซน์)
class LnArcPainter extends CustomPainter {
  LnArcPainter(this.f, this.rf);
  final double f, rf;

  @override
  void paint(Canvas c, Size z) {
    final r = math.min(z.width, z.height) * 0.43;
    final ctr = Offset(z.width / 2, z.height / 2 + z.height * 0.024);
    final rect = Rect.fromCircle(center: ctr, radius: r);
    const start = math.pi * 0.75, sweep = math.pi * 1.5;
    Paint p(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = 26
      ..strokeCap = StrokeCap.round;
    c.drawArc(rect, start, sweep, false, p(_line));
    c.drawArc(rect, start + sweep * rf, sweep * (1 - rf), false, p(const Color(0xFF5A1F1F)));
    if (f > 0.002) c.drawArc(rect, start, sweep * f, false, p(f >= rf ? const Color(0xFFFF3B30) : _acc));
  }

  @override
  bool shouldRepaint(LnArcPainter o) => o.f != f || o.rf != rf;
}

/// เกจเข็ม 270° มีขีด 8 ช่วง + เรดไลน์
class LnNeedlePainter extends CustomPainter {
  LnNeedlePainter(this.f, this.rf, this.lo, this.hi);
  final double f, rf, lo, hi;

  @override
  void paint(Canvas c, Size z) {
    final r = math.min(z.width, z.height) * 0.47;
    final ctr = Offset(z.width / 2, z.height / 2 + z.height * 0.024);
    c.drawCircle(ctr, r, Paint()..color = _cell);
    c.drawCircle(ctr, r, Paint()
      ..color = _line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
    const start = math.pi * 0.75, sweep = math.pi * 1.5;
    for (var k = 0; k <= 40; k++) {
      final a = start + sweep * k / 40;
      final major = k % 5 == 0;
      final red = k / 40 >= rf;
      final col = red ? const Color(0xFFFF4D4D) : (major ? _ink : const Color(0xFF5B636D));
      final o = Offset(math.cos(a), math.sin(a));
      c.drawLine(ctr + o * (r - 10), ctr + o * (r - 10 - (major ? 22 : 10)),
          Paint()
            ..color = col
            ..strokeWidth = major ? 4 : 2
            ..strokeCap = StrokeCap.round);
      if (major) {
        final v = lo + (hi - lo) * k / 40;
        final big = hi - lo >= 1000;
        final tp = TextPainter(
          text: TextSpan(text: big ? (v / 1000).round().toString() : v.round().toString(), style: _t(24, c: col, w: FontWeight.w500)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(c, ctr + o * (r - 56) - Offset(tp.width / 2, tp.height / 2));
      }
    }
    final a = start + sweep * f;
    final o = Offset(math.cos(a), math.sin(a));
    c.drawLine(ctr - o * 24, ctr + o * (r - 30),
        Paint()
          ..color = _acc
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round);
    c.drawCircle(ctr, 16, Paint()..color = _acc);
    c.drawCircle(ctr, 6, Paint()..color = _bg);
  }

  @override
  bool shouldRepaint(LnNeedlePainter o) => o.f != f || o.rf != rf || o.lo != lo || o.hi != hi;
}

/// เลือกค่ารถ (ค้นหา + รายการพร้อมค่าตอนนี้)
class _MetricPicker extends StatefulWidget {
  const _MetricPicker({required this.hub, required this.cur, required this.title});
  final DataHub hub;
  final String cur, title;

  @override
  State<_MetricPicker> createState() => _MetricPickerState();
}

class _MetricPickerState extends State<_MetricPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final s = widget.hub.settings;
    final conn = widget.hub.state == LinkState.connected;
    final list = [
      for (final m in kGMetrics)
        if (metricOn(m, s) || m.name == widget.cur)
          if (_q.isEmpty || gInfo(m, s).$1.toLowerCase().contains(_q.toLowerCase())) m,
    ];
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${tr('เลือกค่า')} · ${widget.title}', style: _t(22, w: FontWeight.w500)),
            const SizedBox(height: 10),
            TextField(
              style: _t(17),
              decoration: InputDecoration(
                hintText: tr('ค้นหา เช่น บูส น้ำ AFR'),
                prefixIcon: const Icon(Icons.search, color: _mute),
                filled: true,
                fillColor: _cell,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 300, mainAxisExtent: 60, crossAxisSpacing: 10, mainAxisSpacing: 10),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final m = list[i];
                  final inf = gInfo(m, s);
                  final v = conn ? gVal(m, widget.hub.data, s) : null;
                  final sel = m.name == widget.cur;
                  return Material(
                    color: sel ? const Color(0xFF2A1A0C) : _cell,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14), side: BorderSide(color: sel ? _acc : _line, width: sel ? 2 : 1)),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.pop(context, m.name),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(children: [
                          Expanded(child: Text(inf.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(17))),
                          Text('${_fmt(v, gDec(m, s))} ${inf.$2}', style: _t(16, c: _mute)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// แอปทั้งหมด · pick = เลือกแอปแล้วคืน package
class AppsPage extends StatefulWidget {
  const AppsPage({super.key, required this.settings, this.pick = false});
  final AppSettings settings;
  final bool pick;

  @override
  State<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends State<AppsPage> {
  String _q = '';
  List<LnApp> _apps = const [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    AppCatalog.apps(refresh: true).then((l) {
      if (mounted) {
        setState(() {
          _apps = l;
          _loaded = true;
        });
      }
    });
  }

  Future<void> _menu(LnApp a) async {
    final s = widget.settings;
    final v = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _panel,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 6), child: Text(a.label, style: _t(18, w: FontWeight.w500))),
            for (var i = 0; i < 4; i++)
              ListTile(title: Text('${tr('ปักไว้แอปใช้ประจำ ช่อง')} ${i + 1}', style: _t(17)), onTap: () => Navigator.pop(ctx, 'f$i')),
            for (var i = 0; i < 4; i++)
              ListTile(
                  title: Text('${tr('ปักแถบล่าง แทน')} ${const ['แผนที่', 'เพลง', 'วิทยุ', 'ตั้งค่า'][i]}', style: _t(17)),
                  onTap: () => Navigator.pop(ctx, 'd$i')),
            ListTile(title: Text('ตั้งเป็นแอปเพลง', style: _t(17)), onTap: () => Navigator.pop(ctx, 'm')),
          ]),
        ),
      ),
    );
    if (v == null) return;
    if (v == 'm') s.lnMusic = a.pkg;
    if (v.startsWith('f')) s.setLnFav(int.parse(v.substring(1)), a.pkg);
    if (v.startsWith('d')) s.setLnDock(int.parse(v.substring(1)), a.pkg);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('ปักแล้ว')} · ${a.label}')));
  }

  @override
  Widget build(BuildContext context) {
    final list = _q.isEmpty ? _apps : _apps.where((a) => a.label.toLowerCase().contains(_q.toLowerCase())).toList();
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Column(children: [
            Row(children: [
              Material(
                color: _panel,
                shape: const StadiumBorder(side: BorderSide(color: _line)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => Navigator.pop(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.chevron_left, color: _ink),
                      Text(widget.pick ? 'ยกเลิก' : 'หน้าหลัก', style: _t(17)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Text(widget.pick ? 'เลือกแอป' : 'แอปทั้งหมด', style: _t(26, w: FontWeight.w500)),
              const SizedBox(width: 18),
              Expanded(
                child: TextField(
                  style: _t(17),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: tr('ค้นหาแอป'),
                    prefixIcon: const Icon(Icons.search, color: _mute),
                    filled: true,
                    fillColor: _panel,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                  ),
                  onChanged: (v) => setState(() => _q = v.trim()),
                ),
              ),
              if (!widget.pick) ...[
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: () => Native.m.invokeMethod<bool>('requestHome').then((_) {}, onError: (_) {}),
                  icon: const Icon(Icons.home_outlined, color: _acc),
                  label: Text('ตั้งเป็นหน้าหลัก', style: _t(16, c: _acc)),
                ),
              ],
            ]),
            const SizedBox(height: 16),
            Expanded(
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator(color: _acc))
                  : list.isEmpty
                      ? Center(child: Text('ไม่พบแอป', style: _t(18, c: _mute)))
                      : GridView.builder(
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 200, mainAxisExtent: 150, crossAxisSpacing: 16, mainAxisSpacing: 16),
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final a = list[i];
                            return Material(
                              color: _panel,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: _line)),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () async {
                                  if (widget.pick) {
                                    Navigator.pop(context, a.pkg);
                                  } else {
                                    await AppCatalog.launch(a.pkg);
                                  }
                                },
                                onLongPress: widget.pick ? null : () => _menu(a),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                    AppIcon(a.pkg, size: 72, label: a.label),
                                    const SizedBox(height: 10),
                                    Text(a.label, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: _t(15)),
                                  ]),
                                ),
                              ),
                            );
                          },
                        ),
            ),
            if (!widget.pick)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('กดค้างที่แอปเพื่อปักไว้หน้าหลัก', style: _t(14, c: _mute)),
              ),
          ]),
        ),
      ),
    );
  }
}


/// พื้นหลัง Didi Launcher 5 แบบ
class LnBackground extends StatelessWidget {
  const LnBackground({super.key, required this.style, required this.path, required this.dim, this.preview = false});
  final int style;
  final String path;
  final int dim;
  final bool preview;

  // วาดแยกชั้น (RepaintBoundary): ตัวเลข/เข็มขยับ พื้นหลังไม่ต้องวาดใหม่ · โหมดประหยัดกราฟิก = สีเรียบ
  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ValueListenableBuilder<bool>(
          valueListenable: gfxLite,
          builder: (ctx, lite, _) => lite && !preview && style >= 2 ? const ColoredBox(color: Color(0xFF05070C)) : _bg(ctx),
        ),
      );

  Widget _bg(BuildContext context) {
    switch (style) {
      case 1:
        return const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF16233F), Color(0xFF0A0F1C), Color(0xFF05070C)],
            ),
          ),
        );
      case 2:
        return CustomPaint(painter: _CarbonPainter(preview ? 3 : 6));
      case 3:
        return CustomPaint(painter: _GridPainter(preview ? 10 : 40));
      case 4:
        final f = File(path);
        if (path.isEmpty || !f.existsSync()) return const ColoredBox(color: Colors.black);
        return Stack(fit: StackFit.expand, children: [
          // เบลอครั้งเดียวที่ครึ่งความละเอียด (ความเบลอเท่าเดิม) แล้วแสดงเป็นภาพนิ่ง
          BlurredFileImage(path: path, w: preview ? 320 : 640, sigma: preview ? 2 : 4),
          ColoredBox(color: Colors.black.withValues(alpha: dim / 100)),
        ]);
      default:
        return const ColoredBox(color: Colors.black);
    }
  }
}

/// ลายคาร์บอน (ทอสองทิศ) + เงามืดขอบจอ
class _CarbonPainter extends CustomPainter {
  _CarbonPainter(this.c);
  final double c;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0E1013));
    final a = Paint()..color = const Color(0xFF181B20);
    final b = Paint()..color = const Color(0xFF131519);
    for (double y = 0; y < size.height; y += c) {
      for (double x = 0; x < size.width; x += c) {
        final odd = ((x / c).floor() + (y / c).floor()).isOdd;
        canvas.drawRect(Rect.fromLTWH(x, y, c * 0.92, c * 0.92), odd ? a : b);
      }
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(radius: 0.9, colors: [Color(0x00000000), Color(0xAA000000)])
            .createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_CarbonPainter o) => o.c != c;
}

/// กริดเทคนิคจาง ๆ
class _GridPainter extends CustomPainter {
  _GridPainter(this.c);
  final double c;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF080B10));
    final p = Paint()
      ..color = const Color(0xFF151C26)
      ..strokeWidth = 1;
    final pb = Paint()
      ..color = const Color(0xFF1C2532)
      ..strokeWidth = 1;
    var i = 0;
    for (double x = 0; x < size.width; x += c, i++) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), i % 5 == 0 ? pb : p);
    }
    i = 0;
    for (double y = 0; y < size.height; y += c, i++) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), i % 5 == 0 ? pb : p);
    }
  }

  @override
  bool shouldRepaint(_GridPainter o) => o.c != c;
}


/// การ์ด GIF (แทนการ์ดเพลง): หลายภาพ เล่นวน/สุ่ม · แตะ = ภาพถัดไป · กดค้าง = จัดการภาพ
///  ไฟล์ก๊อปเก็บในแอป (โฟลเดอร์ lngif) ไม่ต้องเลือกใหม่
class LnGifCard extends StatefulWidget {
  const LnGifCard({super.key, required this.settings, required this.onChanged, this.k = 0});
  final AppSettings settings;
  final int k;
  final VoidCallback onChanged;

  static Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/lngif');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  /// เลือกหลายไฟล์ แล้วก๊อปเก็บในแอป → จำนวนที่เพิ่ม
  static Future<int> add(AppSettings s, BuildContext context, {int k = 0}) async {
    final picked = await pickImagesSmart(context);
    if (picked.isEmpty) return 0;
    final dir = await _dir();
    final list = s.lnGifsK(k);
    var n = 0;
    for (final (i, src) in picked.indexed) {
      final f = File(src);
      try {
        final head = await f.openRead(0, 12).fold<List<int>>([], (a, b) => a..addAll(b));
        String? ext;
        if (head.length >= 6 && head[0] == 0x47 && head[1] == 0x49 && head[2] == 0x46) {
          ext = '.gif';
        } else if (head.length >= 3 && head[0] == 0xFF && head[1] == 0xD8) {
          ext = '.jpg';
        } else if (head.length >= 4 && head[0] == 0x89 && head[1] == 0x50 && head[2] == 0x4E && head[3] == 0x47) {
          ext = '.png';
        } else if (head.length >= 12 && head[0] == 0x52 && head[1] == 0x49 && head[8] == 0x57 && head[9] == 0x45) {
          ext = '.webp';
        }
        if (ext == null) continue;
        final dst = '${dir.path}/g_${DateTime.now().millisecondsSinceEpoch}_$i$ext';
        await f.copy(dst);
        list.add(dst);
        n++;
      } catch (_) {
      } finally {
        try {
          f.deleteSync();
        } catch (_) {}
      }
    }
    if (n > 0) s.setLnGifsK(k, list);
    return n;
  }

  /// หน้าจัดการภาพ GIF
  static Future<void> manage(BuildContext context, AppSettings s, {int k = 0}) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: _panel,
        isScrollControlled: true,
        builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
          final gifs = s.lnGifsK(k).where((p) => File(p).existsSync()).toList();
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text('ภาพ GIF', style: _t(18, w: FontWeight.w500)),
                    const SizedBox(width: 8),
                    Text('${gifs.length}', style: _t(16, c: _mute)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () async {
                        await add(s, context, k: k);
                        set(() {});
                      },
                      icon: const Icon(Icons.add_photo_alternate_outlined, color: _acc),
                      label: Text('เพิ่มภาพ (เลือกได้หลายไฟล์)', style: _t(16, c: _acc)),
                    ),
                  ]),
                  Text(
                      k == 1
                          ? 'ขนาดที่พอดีช่อง: 300×200 px (3:2)'
                          : s.lnTheme == 4
                              ? 'ขนาดที่พอดีช่อง: 724×396 px (ประมาณ 11:6)'
                              : 'ขนาดที่พอดีช่อง: 440×296 px (3:2)',
                      style: _t(14, c: _mute)),
                  Text('ภาพถูกครอปให้เต็มช่อง (ขอบที่เกินถูกตัด) · GIF ไม่เกิน 180 เฟรม / 5 MB ลื่นสุด', style: _t(13, c: _mute)),
                  const SizedBox(height: 8),
                  Flexible(
                    child: gifs.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 30),
                            child: Center(child: Text('ยังไม่มีภาพ · กด "เพิ่มภาพ"', style: _t(16, c: _mute))),
                          )
                        : GridView.builder(
                            shrinkWrap: true,
                            itemCount: gifs.length,
                            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 150, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 1.3),
                            itemBuilder: (_, i) => Stack(fit: StackFit.expand, children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(File(gifs[i]), fit: BoxFit.cover, cacheWidth: 200, gaplessPlayback: true, filterQuality: FilterQuality.low),
                              ),
                              Positioned(
                                right: 2,
                                top: 2,
                                child: Material(
                                  color: Colors.black54,
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () {
                                      try {
                                        File(gifs[i]).deleteSync();
                                      } catch (_) {}
                                      s.setLnGifsK(k, s.lnGifsK(k).where((p) => p != gifs[i]).toList());
                                      set(() {});
                                    },
                                    child: const Padding(padding: EdgeInsets.all(5), child: Icon(Icons.close, color: _ink, size: 18)),
                                  ),
                                ),
                              ),
                            ]),
                          ),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: _acc,
                    title: Text('เล่นสุ่ม', style: _t(17)),
                    subtitle: Text('ปิด = เล่นเรียงตามลำดับ', style: _t(14, c: _mute)),
                    value: s.lnGifRandK(k),
                    onChanged: (v) {
                      s.setLnGifRandK(k, v);
                      set(() {});
                    },
                  ),
                  Text('เปลี่ยนภาพทุก', style: _t(16, c: _mute)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final (sec, n) in const [(10, '10 วิ'), (30, '30 วิ'), (60, '1 นาที'), (300, '5 นาที'), (0, 'แตะเพื่อเปลี่ยนเอง')])
                      ChoiceChip(
                        label: Text(n, style: _t(15, c: s.lnGifSecK(k) == sec ? Colors.black : _ink)),
                        selected: s.lnGifSecK(k) == sec,
                        selectedColor: _acc,
                        backgroundColor: _cell,
                        onSelected: (_) {
                          s.setLnGifSecK(k, sec);
                          set(() {});
                        },
                      ),
                  ]),
                  const SizedBox(height: 10),
                  if (k == 1 || s.lnTheme == 4)
                    TextButton.icon(
                      onPressed: () {
                        if (k == 1) {
                          s.lnSmallCard = 1;
                        } else {
                          s.lnBigCard = 1;
                        }
                        Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.map_outlined, color: _mute),
                      label: Text('สลับช่องนี้เป็นแผนที่', style: _t(16, c: _mute)),
                    ),
                  if (k == 0 && s.lnTheme != 4)
                  TextButton.icon(
                    onPressed: () {
                      s.lnCard = 0;
                      Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.music_note_outlined, color: _mute),
                    label: Text('กลับไปใช้การ์ดเพลง', style: _t(16, c: _mute)),
                  ),
                ]),
              ),
            ),
          );
        }),
      );

  @override
  State<LnGifCard> createState() => _LnGifCardState();
}

class _LnGifCardState extends State<LnGifCard> {
  int get k => widget.k;
  final _rnd = math.Random();
  Timer? _timer;
  int _idx = 0;
  int _sec = -1;

  AppSettings get s => widget.settings;

  @override
  void initState() {
    super.initState();
    final n = s.lnGifsK(k).length;
    if (n > 1 && s.lnGifRandK(k)) _idx = _rnd.nextInt(n);
    _arm();
  }

  void _arm() {
    _sec = s.lnGifSecK(k);
    _timer?.cancel();
    if (_sec > 0) _timer = Timer.periodic(Duration(seconds: _sec), (_) => _next());
  }

  int get _w => widget.k == 0 ? 728 : 320; // ถอดตามขนาดช่องจริง (ช่องใหญ่ 724 · เล็ก 300 px)
  static bool _isGif(String p) => p.toLowerCase().endsWith('.gif');

  ImageProvider _img(String p) => ResizeImage(FileImage(File(p)), width: widget.k == 0 ? 728 : 320, policy: ResizeImagePolicy.fit);

  bool _busy = false;

  /// ภาพถัดไป: ถอดรหัสภาพใหม่ให้เสร็จก่อนแล้วค่อยสลับ (ค่อย ๆ จางเข้า ไม่กะพริบ)
  Future<void> _next() async {
    final gifs = s.lnGifsK(k);
    final n = gifs.length;
    if (n < 2 || !mounted || _busy) return;
    int j;
    if (s.lnGifRandK(k)) {
      j = _rnd.nextInt(n - 1);
      if (j >= _idx % n) j++;
    } else {
      j = (_idx + 1) % n;
    }
    _busy = true;
    try {
      if (_isGif(gifs[j])) {
        await loadGifFrames(gifs[j], _w).first; // GIF: ถอดเก็บในแคชครั้งเดียว
      } else {
        await precacheImage(_img(gifs[j]), context);
      }
    } catch (_) {}
    _busy = false;
    if (mounted) setState(() => _idx = j);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_sec != s.lnGifSecK(k)) _arm();
    final gifs = s.lnGifsK(k);
    final path = gifs.isEmpty ? null : gifs[_idx % gifs.length];
    return GestureDetector(
      onTap: _next,
      onLongPress: () async {
        await LnGifCard.manage(context, s, k: k);
        widget.onChanged();
        if (mounted) setState(() {});
      },
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: lnDeco(),
        child: path == null || !File(path).existsSync()
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.gif_box_outlined, color: _mute, size: 48),
                  const SizedBox(height: 8),
                  Text('กดค้างเพื่อเพิ่มภาพ GIF', style: _t(16, c: _mute)),
                ]),
              )
            : AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, if (cur != null) cur]),
                child: _isGif(path)
                    ? CachedGif(key: ValueKey(path), path: path, maxW: _w)
                    : Image(
                  key: ValueKey(path),
                  image: _img(path),
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.low,
                ),
              ),
      ),
    );
  }
}


/// วาดหน้าปัดย่อใหม่ทุกเฟรมจอ (เฉพาะส่วนนี้ ไม่ลากทั้งหน้าหลัก) ให้ค่าที่เดาไว้วิ่งลื่น
class _FrameTick extends StatefulWidget {
  const _FrameTick({required this.builder, required this.onFrame});
  final Widget Function() builder;
  final void Function(double dt) onFrame;
  @override
  State<_FrameTick> createState() => _FrameTickState();
}

class _FrameTickState extends State<_FrameTick> with SingleTickerProviderStateMixin {
  Duration _last = Duration.zero, _fpsAt = Duration.zero;
  int _fpsN = 0;
  late final Ticker _t;

  @override
  void initState() {
    super.initState();
    // ต้องสร้าง+เริ่มที่นี่ (late final แบบประกาศพร้อมค่า = ไม่เริ่มจนกว่าจะถูกเรียกใช้ → เดิมไม่เคยเริ่มเลย)
    _t = createTicker(_tick)..start();
  }

  void _tick(Duration e) {
    // จอรถ: วาดหน้าปัดไม่เกิน 30 ภาพ/วิ (โหมดประหยัดกราฟิก 15) — เดิมวาดทุกเฟรมจอ 60 ภาพ/วิ ตลอดเวลา
    final minUs = gfxLite.value ? 66000 : 33000;
    if (_last != Duration.zero && (e - _last).inMicroseconds < minUs) return;
    final dt = ((e - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = e;
    _fpsN++;
    if (e - _fpsAt >= const Duration(seconds: 1)) {
      _lnFpsNow = _fpsN;
      _fpsN = 0;
      _fpsAt = e;
    }
    widget.onFrame(dt);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder();
}


/// เกจเข็มแบบละเอียด 4 แบบ (4 คลาสสิก · 5 ส้มกลางคืน · 6 สปอร์ต · 7 แถบขาว)
class LnDialPainter extends CustomPainter {
  LnDialPainter(this.style, this.f, this.rf, this.lo, this.hi, this.text, this.unit, {this.center = '', this.centerUnit = ''});
  /// ตัวเลขกลาง (แบบ A–D = ความเร็ว)
  final String center, centerUnit;
  final int style;
  final double f, rf, lo, hi;
  final String text, unit;

  static Offset _p(Offset c, double r, double deg) {
    final t = deg * math.pi / 180;
    return c + Offset(math.cos(t), math.sin(t)) * r;
  }

  void _txt(Canvas? cv, String s, Offset at, double size, Color col, {FontWeight w = FontWeight.w500, double ls = 0, String? family}) {
    if (cv == null) return;
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: family ?? _font, fontSize: size, color: col, fontWeight: w, letterSpacing: ls, height: 1)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(cv, at - Offset(tp.width / 2, tp.height / 2));
  }

  void _ln(Canvas? cv, Offset c, double r0, double r1, double deg, Color col, double w, [StrokeCap cap = StrokeCap.butt]) =>
      cv?.drawLine(_p(c, r0, deg), _p(c, r1, deg), Paint()
        ..color = col
        ..strokeWidth = w
        ..strokeCap = cap);

  void _arc(Canvas? cv, Offset c, double r, double a0, double sw, double f0, double f1, Color col, double w) => cv?.drawArc(
      Rect.fromCircle(center: c, radius: r),
      (a0 + sw * f0) * math.pi / 180,
      sw * (f1 - f0) * math.pi / 180,
      false,
      Paint()
        ..color = col
        ..style = PaintingStyle.stroke
        ..strokeWidth = w);

  void _band(Canvas? cv, Offset c, double r0, double r1, double a0, double sw, double f0, double f1, Color col) =>
      _arc(cv, c, (r0 + r1) / 2, a0, sw, f0, f1, col, r1 - r0);

  /// ป้ายตัวเลขบนหน้าปัด: รอบ = หลักพัน · ค่าอื่น = ตามช่วง
  bool get _k => hi - lo >= 1000;
  int get _majors => _k ? math.max(1, ((hi - lo) / 1000).round()) : 8;
  String _lab(int i) {
    final v = lo + (hi - lo) * i / _majors;
    if (_k) return (v / 1000).round().toString();
    final span = hi - lo;
    return span <= 8 ? v.toStringAsFixed(1) : v.round().toString();
  }

  String get _unitLabel => _k ? 'x1000 ${unit.isEmpty ? 'rpm' : unit}' : unit;

  void _needle(Canvas cv, Offset c, double deg, double len, double tail, Color col, double w) =>
      cv.drawLine(_p(c, -tail, deg), _p(c, len, deg), Paint()
        ..color = col
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round);

  void _ticks(Canvas? cv, Offset c, double r, int minor, double lMaj, double lMin, double wMaj, double wMin, Color col, Color red,
      double a0, double sw, {Color? majCol}) {
    if (cv == null) return;
    final tot = _majors * minor;
    for (var i = 0; i <= tot; i++) {
      final t = i / tot, maj = i % minor == 0;
      _ln(cv, c, r, r - (maj ? lMaj : lMin), a0 + sw * t, t >= rf - 1e-6 ? red : (maj ? (majCol ?? col) : col), maj ? wMaj : wMin);
    }
  }

  void _nums(Canvas? cv, Offset c, double r, double size, Color col, Color red, double a0, double sw,
      {FontWeight w = FontWeight.w500, String? family}) {
    if (cv == null) return;
    for (var i = 0; i <= _majors; i++) {
      final t = i / _majors;
      _txt(cv, _lab(i), _p(c, r, a0 + sw * t), size, t >= rf - 1e-6 ? red : col, w: w, family: family);
    }
  }

  @override
  static final _faceCache = <String, ui.Picture>{};

  void paint(Canvas cv, Size z) {
    final side = math.min(z.width, z.height);
    final c = Offset(z.width / 2, z.height / 2);
    cv.save();
    cv.translate(c.dx, c.dy);
    // ออกแบบที่ 210×210 (แบบแถบขาว 600×600) แล้วย่อ/ขยายให้พอดีช่อง
    final base = style >= 8 ? 680.0 : style == 7 ? 600.0 : 210.0;
    cv.scale(side / base);
    final ff0 = f.clamp(0.0, 1.0);
    if (style == 8 || style == 11) _under(cv, ff0); // ชั้นล่างที่ขยับ (แถบแดง / วงแสง) อยู่ใต้หน้าปัด
    // หน้าปัด (ขีด/ตัวเลข/ป้าย) วาดครั้งเดียวแล้วเก็บไว้ · ทุกเฟรมวาดแค่เข็ม
    final key = '$style|$lo|$hi|${rf.toStringAsFixed(3)}|$unit';
    var pic = _faceCache[key];
    if (pic == null) {
      if (_faceCache.length > 12) _faceCache.clear();
      final rec = ui.PictureRecorder();
      _draw(Canvas(rec), true, 0);
      pic = _faceCache[key] = rec.endRecording();
    }
    cv.drawPicture(pic);
    _draw(cv, false, ff0);
    cv.restore();
  }

  void _draw(Canvas cv, bool face, double ff) {
    if (style >= 8) {
      face ? _face2(cv) : _dyn2(cv, ff);
      return;
    }
    const o = Offset.zero;
    final Canvas? fc = face ? cv : null; // เฟรมปกติ: ข้ามส่วนหน้าปัด (วาดจากภาพที่เก็บไว้)
    switch (style) {
      case 4: // คลาสสิก: หน้าดำ ขีดขาว เข็มแดง
        const a0 = 135.0, sw = 270.0;
        fc?.drawCircle(o, 100, Paint()..color = const Color(0xFF1A1C20));
        fc?.drawCircle(o, 92, Paint()..color = const Color(0xFF0B0C0E));
        _ticks(fc, o, 88, 2, 14, 7, 3.6, 2, const Color(0xFFF2F2F2), const Color(0xFFFF3B30), a0, sw);
        _nums(fc, o, 62, 18, const Color(0xFFF2F2F2), const Color(0xFFFF3B30), a0, sw);
        _txt(fc, 'RPM', const Offset(0, 40), 15, const Color(0xFFF2F2F2), ls: 1);
        _txt(fc, _k ? 'x1000' : unit, const Offset(0, 56), 11, _mute);
        if (!face) _needle(cv, o, a0 + sw * ff, 78, 16, const Color(0xFFFF3B30), 4.2);
        if (!face) cv.drawCircle(o, 15, Paint()..color = const Color(0xFF2A2D33));
        if (!face) cv.drawCircle(o, 9, Paint()..color = const Color(0xFF3A3E45));
      case 5: // ส้มกลางคืน
        const a0 = 135.0, sw = 270.0;
        const amb = Color(0xFFFF8A1F);
        fc?.drawCircle(o, 96, Paint()
          ..color = const Color(0xFF3A2410)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
        _arc(fc, o, 90, a0, sw, 0, 1, amb, 3);
        _arc(fc, o, 90, a0, sw, rf, 1, amb, 9);
        _ticks(fc, o, 88, 5, 13, 6, 3, 1.5, amb, amb, a0, sw);
        _nums(fc, o, 64, 15, const Color(0xFFFFA24D), const Color(0xFFFFA24D), a0, sw);
        _txt(fc, _unitLabel, const Offset(0, -28), 11, const Color(0xFFFFA24D));
        final box = Rect.fromCenter(center: const Offset(0, 56), width: 82, height: 24);
        fc?.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(3)), Paint()
          ..color = amb
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
        if (!face) _txt(cv, text, box.center, 15, const Color(0xFFFFB65C), family: 'monospace');
        if (!face) _needle(cv, o, a0 + sw * ff, 76, 14, const Color(0xFFFFB65C), 3.5);
        if (!face) cv.drawCircle(o, 11, Paint()..color = const Color(0xFF140C04));
        if (!face) {
        cv.drawCircle(o, 11, Paint()
          ..color = amb
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
        }
      case 6: // สปอร์ต: 240° โซนแดงหนา
        const a0 = 150.0, sw = 240.0;
        fc?.drawCircle(o, 98, Paint()..color = const Color(0xFF101215));
        fc?.drawCircle(o, 98, Paint()
          ..color = const Color(0xFF2A2D33)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
        _arc(fc, o, 86, a0, sw, rf, 1, const Color(0xFFE5484D), 6);
        _ticks(fc, o, 90, 5, 13, 6, 3, 1.5, const Color(0xFFE8EEF5), const Color(0xFFE5484D), a0, sw);
        _nums(fc, o, 66, 15, const Color(0xFFE8EEF5), const Color(0xFFE5484D), a0, sw);
        _txt(fc, 'RPM', const Offset(0, 40), 16, const Color(0xFFE8EEF5), ls: 1.5);
        _txt(fc, _k ? 'x1000' : unit, const Offset(0, 57), 11, _mute);
        if (!face) _needle(cv, o, a0 + sw * ff, 80, 16, const Color(0xFFFF4D3D), 4);
        if (!face) cv.drawCircle(o, 13, Paint()..color = const Color(0xFF4A4F57));
        if (!face) cv.drawCircle(o, 7, Paint()..color = const Color(0xFF7A8089));
      default: // 7 แถบขาว: ขีดตัดเข้าแถบ + สามเหลี่ยมขีดหลัก
        const a0 = 135.0, sw = 270.0;
        const wh = Color(0xFFF4F4F2), fcol = Color(0xFF0D0E10), red = Color(0xFFE0322B);
        fc?.drawCircle(o, 290, Paint()..color = const Color(0xFF0C0D0F));
        fc?.drawCircle(o, 282, Paint()..color = const Color(0xFF26282C));
        fc?.drawCircle(o, 270, Paint()..color = const Color(0xFF060708));
        fc?.drawCircle(o, 262, Paint()..color = fcol);
        _band(fc, o, 214, 246, a0, sw, 0, 1, wh);
        _band(fc, o, 214, 246, a0, sw, rf, 1, red);
        const minor = 5;
        final tot = _majors * minor;
        for (var i = 0; i <= tot; i++) {
          final deg = a0 + sw * i / tot;
          if (i % minor == 0) {
            _ln(fc, o, 247, 224, deg, fcol, 6);
          } else {
            _ln(fc, o, 247, i % minor == 2 || i % minor == 3 ? 236 : 236, deg, fcol, 3);
          }
        }
        for (var i = 0; i <= _majors; i++) {
          final deg = a0 + sw * i / _majors;
          final p0 = _p(o, 213, deg), p1 = _p(o, 195, deg + 3.4), p2 = _p(o, 195, deg - 3.4);
          fc?.drawPath(Path()
            ..moveTo(p0.dx, p0.dy)
            ..lineTo(p1.dx, p1.dy)
            ..lineTo(p2.dx, p2.dy)
            ..close(), Paint()..color = i / _majors >= rf - 1e-6 ? red : wh);
        }
        _nums(fc, o, 158, 50, wh, red, a0, sw, w: FontWeight.w700);
        _txt(fc, 'RPM', const Offset(0, 92), 44, wh, w: FontWeight.w700, ls: 2);
        _txt(fc, _k ? 'x1000' : unit, const Offset(0, 130), 26, wh, w: FontWeight.w500, ls: 2);
        if (!face) {
        final deg = a0 + sw * ff;
        final tip = _p(o, 206, deg), l = _p(o, 8, deg + 90), r = _p(o, 8, deg - 90), b = _p(o, -40, deg);
        cv.drawPath(Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo(l.dx, l.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(r.dx, r.dy)
          ..close(), Paint()..color = const Color(0xFFFF2D20));
        }
        if (!face) cv.drawCircle(o, 44, Paint()..color = const Color(0xFF141517));
        if (!face) cv.drawCircle(o, 40, Paint()..color = const Color(0xFF1E1F22));
    }
  }


  // ---------------- แบบ A–D (8 Crimson Fill · 9 Night Blue · 10 Carbon Sport · 11 Halo Ring) · ออกแบบที่ 680×680
  static const _a0 = 135.0, _sw = 270.0;
  static const _num = 'RussoOne';
  // โหมดประหยัดกราฟิก: ไม่วาดแสงเรือง (เบลอทุกเฟรม = หนักสำหรับจอรถ)
  static Paint _glow(Color c, double sigma) => glowOff
      ? (Paint()..color = const Color(0x00000000))
      : (Paint()
        ..color = c
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma));

  void _disk(Canvas cv, double r, Color c) => cv.drawCircle(Offset.zero, r, Paint()..color = c);
  void _diskG(Canvas cv, double r, Gradient g) => cv.drawCircle(Offset.zero, r, Paint()..shader = g.createShader(Rect.fromCircle(center: Offset.zero, radius: r)));

  /// เข็มเรียว (เริ่มที่รัศมี r0 ถึง r1) + เงาตกบนหน้าปัด + แสงเรือง
  void _needle2(Canvas cv, double ff, double r0, double r1, double w, Color col, Color? glow) {
    final deg = _a0 + _sw * ff;
    cv.save();
    cv.rotate(deg * math.pi / 180);
    final p = Path()
      ..moveTo(r0, -w)
      ..lineTo(r1, -1.4)
      ..lineTo(r1, 1.4)
      ..lineTo(r0, w)
      ..close();
    cv.save();
    cv.translate(5, 5);
    cv.drawPath(p, _glow(const Color(0xA6000000), 5));
    cv.restore();
    if (glow != null) cv.drawPath(p, _glow(glow, 10));
    cv.drawPath(p, Paint()..color = col);
    cv.restore();
  }

  void _gloss(Canvas cv, double r) {
    final rect = Rect.fromCenter(center: Offset(0, -r * 0.35), width: r * 1.7, height: r * 1.1);
    cv.drawOval(
        rect,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x1CFFFFFF), Color(0x00FFFFFF)])
              .createShader(rect));
  }

  void _under(Canvas cv, double ff) {
    const o = Offset.zero;
    if (style == 8) {
      _disk(cv, 330, const Color(0xFF05060A));
      _disk(cv, 318, const Color(0xFF111318));
      _disk(cv, 308, const Color(0xFF06070A));
      if (ff <= 0.001) return;
      final rect = Rect.fromCircle(center: o, radius: 296);
      final g = const RadialGradient(colors: [Color(0x00FF281E), Color(0x40FF281E), Color(0xF2FF1E14)], stops: [0.4, 0.7, 1.0]).createShader(rect);
      cv.drawArc(rect, _a0 * math.pi / 180, _sw * ff * math.pi / 180, true, _glow(const Color(0x99FF281E), 16));
      cv.drawArc(rect, _a0 * math.pi / 180, _sw * ff * math.pi / 180, true, Paint()..shader = g);
    } else {
      _disk(cv, 334, const Color(0xFF040507));
      _arc(cv, o, 306, _a0, _sw, 0, 1, const Color(0xFF121820), 18);
      if (ff <= 0.001) return;
      final hc = ff >= rf - 1e-6 ? const Color(0xFFFF3B4D) : const Color(0xFF2AD4FF);
      final rect = Rect.fromCircle(center: o, radius: 306);
      cv.drawArc(rect, _a0 * math.pi / 180, _sw * ff * math.pi / 180, false, _glow(hc, 14)..style = PaintingStyle.stroke..strokeWidth = 22);
      cv.drawArc(rect, _a0 * math.pi / 180, _sw * ff * math.pi / 180, false, Paint()
        ..color = hc
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round);
    }
  }

  void _face2(Canvas cv) {
    const o = Offset.zero;
    const red = Color(0xFFFF3B30);
    final cu = centerUnit.isEmpty ? 'km/h' : centerUnit;
    switch (style) {
      case 8:
        _disk(cv, 170, const Color(0xFF06070A));
        _ticks(cv, o, 296, 5, 34, 16, 7, 3, const Color(0xFFF2F2F2), red, _a0, _sw, majCol: red);
        _nums(cv, o, 232, 52, Colors.white, red, _a0, _sw, family: _num);
        cv.drawCircle(o, 92, _glow(const Color(0xCCFF2D20), 8)..style = PaintingStyle.stroke..strokeWidth = 8);
        cv.drawCircle(o, 92, Paint()
          ..color = const Color(0xFFFF2D20)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5);
        _txt(cv, cu, const Offset(0, 128), 22, const Color(0xFFC9D1DC));
        _txt(cv, _unitLabel, const Offset(0, 196), 18, _mute);
      case 9:
        _diskG(cv, 334, const RadialGradient(colors: [Color(0xFF1A1D22), Color(0xFF050608)], stops: [0.84, 1]));
        cv.drawCircle(
            o,
            300,
            Paint()
              ..shader = const RadialGradient(center: Alignment(0, -0.2), radius: 1, colors: [Color(0xFF14203A), Color(0xFF060A14)])
                  .createShader(Rect.fromCircle(center: o, radius: 300)));
        _ticks(cv, o, 290, 10, 40, 16, 6, 2.5, const Color(0xFFE8EEF5), red, _a0, _sw, majCol: red);
        _nums(cv, o, 222, 54, Colors.white, red, _a0, _sw, family: _num);
        _disk(cv, 86, const Color(0xFF070B14));
        cv.drawCircle(o, 86, Paint()
          ..color = red
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4);
        _txt(cv, cu, const Offset(0, 124), 22, const Color(0xFFC9D1DC));
        _txt(cv, _unitLabel, const Offset(0, 196), 18, _mute);
      case 10:
        cv.drawCircle(
            o,
            334,
            Paint()
              ..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFD9DEE5), Color(0xFF6B727C), Color(0xFFC4CAD2)])
                  .createShader(Rect.fromCircle(center: o, radius: 334)));
        _disk(cv, 316, const Color(0xFF0A0B0D));
        cv.save();
        cv.clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: 308)));
        final pa = Paint()..color = const Color(0xFF1E2126), pb = Paint()..color = const Color(0xFF131519);
        for (double y = -316; y < 316; y += 8) {
          for (double x = -316; x < 316; x += 8) {
            cv.drawRect(Rect.fromLTWH(x, y, 7.4, 7.4), (((x + 316) / 8).floor() + ((y + 316) / 8).floor()).isOdd ? pa : pb);
          }
        }
        cv.drawCircle(
            o,
            310,
            Paint()
              ..shader = const RadialGradient(colors: [Color(0x00000000), Color(0xBF000000)], stops: [0.3, 1])
                  .createShader(Rect.fromCircle(center: o, radius: 310)));
        cv.restore();
        _arc(cv, o, 282, _a0, _sw, 0, rf - 0.004, const Color(0xFF36B8D8), 10);
        _arc(cv, o, 282, _a0, _sw, rf, 1, const Color(0xFFE5484D), 16);
        _ticks(cv, o, 272, 4, 26, 12, 6, 3, Colors.white, const Color(0xFFFF4D4D), _a0, _sw);
        _nums(cv, o, 214, 60, Colors.white, const Color(0xFFFF4D4D), _a0, _sw, family: _num);
        final box = RRect.fromRectAndRadius(const Rect.fromLTWH(-90, 100, 180, 66), const Radius.circular(8));
        cv.drawRRect(box, Paint()..color = Colors.black);
        cv.drawRRect(box, Paint()
          ..color = const Color(0xFF30343B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
        _txt(cv, cu, const Offset(0, 188), 20, const Color(0xFF9AA3AD));
        _txt(cv, _unitLabel, const Offset(0, -120), 18, const Color(0xFF9AA3AD));
      default: // 11
        _disk(cv, 288, const Color(0xFF080B10));
        _ticks(cv, o, 276, 5, 22, 10, 5, 2, const Color(0xFF9FB3C8), const Color(0xFFFF3B4D), _a0, _sw, majCol: const Color(0xFFE8EEF5));
        _nums(cv, o, 222, 46, const Color(0xFFE8EEF5), const Color(0xFFFF3B4D), _a0, _sw, family: _num);
        _txt(cv, cu, const Offset(0, 150), 22, const Color(0xFF7F8EA0));
        _txt(cv, _unitLabel, const Offset(0, 196), 16, const Color(0xFF5B6878));
    }
  }

  void _dyn2(Canvas cv, double ff) {
    const o = Offset.zero;
    final c = center.isEmpty ? '—' : center;
    switch (style) {
      case 8:
        _needle2(cv, ff, 150, 280, 6, const Color(0xFFFF8A3D), const Color(0xE6FF7828));
        _txt(cv, c, const Offset(0, -2), 66, Colors.white, w: FontWeight.w700, family: _num);
        _gloss(cv, 320);
      case 9:
        final a = (_a0 + _sw * ff) * math.pi / 180;
        if (ff > 0.02) {
          final rect = Rect.fromCircle(center: o, radius: 270);
          cv.drawArc(
              rect,
              a - 0.6,
              0.6,
              true,
              Paint()
                ..shader = SweepGradient(
                  startAngle: a - 0.6,
                  endAngle: a,
                  colors: const [Color(0x003CAAFF), Color(0x593CAAFF)],
                ).createShader(rect));
        }
        _needle2(cv, ff, 96, 252, 7, const Color(0xFF3FB2FF), const Color(0xF23FB2FF));
        _txt(cv, c, const Offset(0, 0), 60, Colors.white, w: FontWeight.w700, family: _num);
        _gloss(cv, 300);
      case 10:
        _needle2(cv, ff, -60, 262, 7, const Color(0xFFFF3B30), const Color(0x99FF3B30));
        cv.drawCircle(
            o,
            46,
            Paint()
              ..shader = const RadialGradient(center: Alignment(-0.25, -0.25), colors: [Color(0xFF5A6069), Color(0xFF0E0F12)])
                  .createShader(Rect.fromCircle(center: o, radius: 46)));
        _txt(cv, c, const Offset(0, 133), 50, const Color(0xFFF2F2F2), w: FontWeight.w700, family: 'monospace');
        _gloss(cv, 316);
      default:
        final hc = ff >= rf - 1e-6 ? const Color(0xFFFF3B4D) : const Color(0xFF2AD4FF);
        final tip = _p(o, 250, _a0 + _sw * ff);
        cv.drawCircle(tip, 16, _glow(hc, 10));
        cv.drawCircle(tip, 9, Paint()..color = hc);
        _needle2(cv, ff, -40, 250, 4, Colors.white, null);
        cv.drawCircle(o, 14, Paint()..color = Colors.white);
        _txt(cv, c, const Offset(0, 92), 74, Colors.white, w: FontWeight.w700, family: _num);
    }
  }

  @override
  bool shouldRepaint(LnDialPainter o) =>
      o.style != style || o.f != f || o.rf != rf || o.lo != lo || o.hi != hi || o.text != text || o.unit != unit || o.center != center;
}




/// กดแล้วยุบลงนิดหนึ่ง (ปุ่มแถวล่าง)
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child});
  final Widget child;
  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: AnimatedScale(scale: _down ? 0.95 : 1, duration: const Duration(milliseconds: 110), child: widget.child),
      );
}

/// เปิดสิทธิ์อ่านชื่อเพลง: Android 13+ ล็อกสิทธิ์นี้กับแอปที่ลงจากไฟล์ APK → บอกขั้นตอนปลดล็อกก่อน · รุ่นเก่ากว่า = เปิดหน้าสิทธิ์เลย
Future<void> showMediaAccessGuide(BuildContext context) async {
  Future<void> go(String m) async {
    try {
      await Native.m.invokeMethod<bool>(m);
    } catch (_) {}
  }

  int sdk = 0;
  try {
    sdk = await Native.m.invokeMethod<int>('sdkInt') ?? 0;
  } catch (_) {}
  if (sdk < 33 || !context.mounted) return go('mediaAccess');
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('เปิดสิทธิ์โชว์ชื่อเพลง'),
      content: const SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Text(
            '1. กด "เปิดหน้าสิทธิ์" → Didi Launcher → เปิดสวิตช์\n'
            '    เปิดได้เลย = เสร็จ · ขึ้น "การตั้งค่าที่จำกัด" = กดตกลง แล้วทำข้อ 2\n\n'
            '2. กลับมาที่นี่ กด "เปิดรายการแอป" → Didi Launcher → จุด ⋮ มุมขวาบน → "อนุญาตการตั้งค่าที่จำกัด"\n\n'
            '3. กด "เปิดหน้าสิทธิ์" อีกครั้ง แล้วเปิดสวิตช์\n\n'
            'ไม่มีจุด ⋮ = จอรุ่นนี้ตัดเมนูออก ต้องสั่งผ่านคอม (ADB):\n'
            'adb shell appops set com.didissnap.launcher ACCESS_RESTRICTED_SETTINGS allow',
            style: TextStyle(fontSize: 15, height: 1.45),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด')),
        TextButton(onPressed: () => go('appList'), child: const Text('เปิดรายการแอป')),
        FilledButton(onPressed: () => go('mediaAccess'), child: const Text('เปิดหน้าสิทธิ์')),
      ],
    ),
  );
}
