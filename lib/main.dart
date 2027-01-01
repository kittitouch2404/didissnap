import 'data/screen_send.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/scheduler.dart';
import 'i18n.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:wakelock_plus/wakelock_plus.dart';

import 'data/app_log.dart';
import 'data/hub.dart';
import 'data/key_sound.dart';
import 'data/native.dart';
import 'settings.dart';
import 'data/updater.dart';
import 'ui/assistant_ui.dart';
import 'ui/mini_dash.dart';
import 'ui/gfx.dart';
import 'ui/boot_logo.dart';
import 'ui/lock_page.dart';
import 'ui/custom_logo.dart';
import 'ui/boot_video.dart';
import 'ui/dash_shell.dart';
import 'ui/paint_utils.dart';
import 'ui/ui_theme.dart';
import 'ui/desk_intro.dart';
import 'ui/launcher_home.dart';
import 'ui/cached_gif.dart' show purgeCachedGifs;
import 'ui/gallery_picker.dart' show appNav, galleryHook;
import 'ui/gif_pages.dart' show purgeGifPageCache;
import 'ui/license_page.dart';
import 'data/draw_watch.dart';
import 'data/skin.dart';
import 'data/license.dart';
import 'data/license_server.dart';
import 'platform_info.dart';

/// Didi Launcher: หน้าปัดย่อสำหรับแบ่งจอ (MiniDashActivity เรียก)
@pragma('vm:entry-point')
void miniMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MiniDashApp());
}

/// Didi Launcher: ข้ามหน้าเปิด (แอปถูกเปิดใหม่ระหว่างใช้งาน ไม่ใช่เพิ่งเปิดเครื่อง)
bool gSkipBoot = false;

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await AppLog.init();
    // เก็บ error ทุกชนิดไว้ใน log (ส่งให้ช่วยดูได้จากเมนู)
    FlutterError.onError = (d) {
      AppLog.e('Flutter: ${d.exceptionAsString()}', null, d.stack);
      FlutterError.presentError(d);
    };
    PlatformDispatcher.instance.onError = (err, st) {
      AppLog.e('Platform', err, st);
      return true;
    };
    final settings = await AppSettings.load();
    langEn.value = settings.langEn;
    final hub = DataHub(settings);
    Native.gallery = galleryHook; // เลือกรูป: แกลเลอรีในแอปก่อน (จอบางรุ่นตัวเลือกไฟล์ของระบบเปิดไม่ขึ้น)
    // ก่อนโหลดไฟล์อัปเดตใหญ่: คืนแรมจากแคชภาพ (GIF ที่ไม่ได้โชว์อยู่) กันแอปเด้งตอนใกล้เสร็จ
    hub.updater.onBeforeDownload = () {
      purgeCachedGifs();
      purgeGifPageCache();
      PaintingBinding.instance.imageCache.clear();
    };
    // Didi Launcher: หน้าเปิด (โลโก้/คลิป) เฉพาะตอนเปิดเครื่อง · ระบบปิดแอปแล้วเปิดใหม่ (กด Home) = เข้าหน้าหลักทันที
    if (kLauncher) {
      // เดิมเทียบเวลาเปิดเครื่อง → จอรถส่วนใหญ่ "หลับ" ตอนดับรถ (ไม่ได้ปิดเครื่องจริง) เลยข้ามโลโก้ทุกครั้ง
      // ใหม่: ข้ามเฉพาะถ้าหน้าหลักเพิ่งทำงานอยู่ไม่เกิน 90 วิ (ระบบปิดแล้วเปิดใหม่ระหว่างใช้งาน)
      final nowS = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final alive = settings.lnAliveAt;
      gSkipBoot = alive > 0 && nowS - alive >= 0 && nowS - alive < 90;
      settings.lnAliveAt = nowS;
      Timer.periodic(const Duration(seconds: 20), (_) => settings.lnAliveAt = DateTime.now().millisecondsSinceEpoch ~/ 1000);
      if (gSkipBoot) AppLog.i('หน้าหลักถูกเปิดใหม่ระหว่างใช้งาน · ข้ามโลโก้/เสียง');
    }
    AppLog.i('เปิดแอป $kVersion (build $kBuild)');
    // Telemetry (ส่งค่าสดขึ้นเน็ต) ปิดทุกครั้งที่เปิดแอป — จะใช้ค่อยกดเปิดเอง (กินเครื่องตอนเน็ตช้า / ไม่มีเน็ต)
    if (settings.teleOn) {
      settings.teleOn = false;
      AppLog.i('Telemetry: ปิดไว้ก่อน (เปิดแอปใหม่) · จะใช้กดเปิดในเมนู Telemetry');
    }
    if (kLauncher) unawaited(SkinStore.installBuiltin(settings)); // หน้าเกจ Didislivedata (เหลือง / ขาว)
    if (kLauncher) {
      gfxLite.value = settings.gfxLite;
      gfxGlow.value = settings.lnGlow;
      if (settings.gfxLite) AppLog.i('โหมดประหยัดกราฟิก: เปิด (GIF หยุด · พื้นหลังสีเรียบ)');
      // จอรถแรมน้อย: จำกัดแคชรูปของ Flutter (ค่าเริ่ม 100 MB / 1000 รูป)
      PaintingBinding.instance.imageCache
        ..maximumSizeBytes = 40 << 20
        ..maximumSize = 300;
      // แคชภาพในชิปกราฟิก (Skia) ใหญ่ขึ้น: เฟรม GIF ที่ส่งเข้าชิปแล้วไม่ต้องส่งซ้ำทุกรอบ (ลดงานส่วนแสดงผลของจอรถ)
      //  (เดิม 96 MB → ภาพเบลอของแสงเรืองสะสมในชิปจนจอค้าง · ตอนนี้ 32 MB ให้คืนเร็วขึ้น)
      SystemChannels.skia.invokeMethod<void>('Skia.setResourceCacheMaxBytes', 32 << 20).catchError((_) {});
      Native.m.invokeMethod<Map<Object?, Object?>>('memInfo').then((m) {
        if (m == null) return;
        AppLog.i('แรม: ทั้งหมด ${m['total']}MB · ว่าง ${m['avail']}MB · ต่ำ=${m['low']} · แอปใช้ ${m['app']}MB · Java ต่อแอป ${m['limit']}/${m['large']}MB · Android API ${m['sdk']}');
        final ex = '${m['exit'] ?? ''}';
        if (ex.isNotEmpty) AppLog.i('ปิดครั้งก่อนเพราะ: $ex');
      }, onError: (_) {});
    }
    runApp(DashApp(settings: settings, hub: hub));
  }, (err, st) => AppLog.e('Uncaught', err, st));
}

// ตัวจับ "วาดภาพค้าง" (ดู wdPing)
final _wd = DrawWatch();
// นาฬิกาที่ไม่นับเวลาที่เครื่องหลับ (DateTime นับ → ดับรถจอดทิ้งไว้ = "ค้าง" หลายชั่วโมง)
final Stopwatch _wdClock = Stopwatch()..start();

class DashApp extends StatefulWidget {
  const DashApp({super.key, required this.settings, required this.hub});
  final AppSettings settings;
  final DataHub hub;

  @override
  State<DashApp> createState() => _DashAppState();
}

class _DashAppState extends State<DashApp> {
  bool? _flip;
  bool? _keepOn;
  String _uiSig = '';

  /// ค่าธีม (คอม) — เปลี่ยนเมื่อไหร่ค่อยสร้างธีมใหม่
  String _sig() {
    final s = widget.settings;
    return [s.uiTheme, s.uiScale, s.uiFont, s.uiNum, s.uiHead, s.uiHeat, for (final k in const ['bg', 'panel', 'head', 'accent', 'text']) s.uiColor(k)].join(',');
  }

  @override
  void initState() {
    super.initState();
    Ui.s = widget.settings;
    widget.settings.addListener(_applySystem);
    // เต็มจอ (ซ่อนแถบ) · ระหว่างแบ่งจอไม่ซ่อน — จอวิทยุบางรุ่นตีความว่า "ขอเต็มจอ" แล้วยกเลิกแบ่งจอ
    if (kDesktop) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      Native.m.invokeMethod<bool>('inSplit').then((v) => _split(v == true), onError: (_) => _split(false));
    }
    _applySystem();
    if (Platform.isWindows) {
      // Windows ไม่มีหน้า PIN: ผ่านด่านสิทธิ์ = เริ่มต่อรถ (เดิมเครื่องที่ลงใหม่ไม่เริ่มเอง จนกว่าจะเปลี่ยนแหล่งข้อมูล)
      _licOk = !kLicenseOn || License.gate(widget.settings.licenseKey, widget.settings.licSeen).valid;
      _grace = _licOk! ? 0 : LicenseServer.graceLeft(widget.settings);
      widget.settings.unlocked = _licOk!;
      // restart ไม่ใช่ start: เปลี่ยน unlocked แล้ว hub สั่งต่อเองด้วย (start ซ้ำ = มีตัวต่อรถ 2 ตัว)
      if (_licOk!) unawaited(widget.hub.restart());
    } else if (widget.settings.unlocked) {
      widget.hub.start();
    }
    Native.syncAutoStart();   // เปิด service เบื้องหลัง (ถ้าเปิดส่งค่าให้จอ CYD หรือเปิดแอปอัตโนมัติไว้)
    // เสียงบิดกุญแจ: แอปเปิดอยู่แล้วตอนรถติด / แอปถูกเปิดเองเพราะรถติด
    Native.m.setMethodCallHandler((call) async {
      // ตัวจับจอค้างฝั่ง Android ถามทุก 2 วิ: ตอบ = โค้ดยังทำงาน · ค่าที่ตอบ = กี่ ms แล้วที่ไม่ได้วาดภาพขึ้นจอ
      //  (สั่งวาด 1 เฟรมทุกครั้งที่ถาม — วาดไม่ออกนาน ๆ = ส่วนวาดภาพค้าง ทั้งที่โค้ดยังทำงาน)
      if (call.method == 'wdPing') {
        final ls = SchedulerBinding.instance.lifecycleState;
        final vis = ls == null || ls == AppLifecycleState.resumed || ls == AppLifecycleState.inactive;
        final stall = _wd.ping(_wdClock.elapsedMilliseconds, visible: vis);
        if (!vis) return 0;
        SchedulerBinding.instance.addPostFrameCallback((_) => _wd.frame(_wdClock.elapsedMilliseconds));
        SchedulerBinding.instance.scheduleFrame();
        return stall;
      }
      if (call.method == 'carWake') unawaited(KeySound.play(widget.settings));
      // Didi Launcher: กดปุ่มโฮมของจอ = ปิดหน้าเกจ / หน้าต่าง / เมนูที่ซ้อนอยู่ทั้งหมด กลับหน้าหลัก
      if (call.method == 'homeKey' && kLauncher) appNav.currentState?.popUntil((r) => r.isFirst);
      if (call.method == 'screenProgress' && call.arguments is int) ScreenSend.progress.value = call.arguments as int;
      if (call.method == 'split') _split(call.arguments == true);
      return null;
    });
    Native.launchReason().then((r) {
      // Didi Launcher ถูกระบบเปิดใหม่ระหว่างใช้งาน (ไม่ใช่บิดกุญแจ) = ไม่เล่นเสียง
      if (kLauncher && gSkipBoot && r == null) return;
      if (r != null || widget.settings.keySoundAlways) KeySound.play(widget.settings);
    });
  }

  void _split(bool on) =>
      SystemChrome.setEnabledSystemUIMode(on ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky);

  void _applySystem() {
    final s = widget.settings;
    final sig = _sig();
    if (sig != _uiSig) {
      final first = _uiSig.isEmpty;
      _uiSig = sig;
      if (!first && mounted) setState(() {});
    }
    // กลับจอ: สั่งเฉพาะตอนเปิด FLIP หรือเพิ่งปิด FLIP · ค่าปกติใช้แนวนอนจาก manifest
    // (สั่งล็อกแนวจอตอนแอปเพิ่งเปิดในแบ่งจอ → จอวิทยุยกเลิกแบ่งจอ แล้วให้แอปนี้เต็มจอ)
    if (_flip != s.flip && (s.flip || _flip == true)) {
      _flip = s.flip;
      SystemChrome.setPreferredOrientations(s.flip
          ? [DeviceOrientation.landscapeRight]
          : [DeviceOrientation.landscapeLeft]);
    } else {
      _flip = s.flip;
    }
    if (_keepOn != s.keepScreenOn) {
      _keepOn = s.keepScreenOn;
      WakelockPlus.toggle(enable: s.keepScreenOn);
    }
  }

  @override
  void dispose() {
    widget.settings.removeListener(_applySystem);
    _licTimer?.cancel();
    widget.hub.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNav,
      navigatorObservers: [if (kLauncher) lnNavObs],
      title: kAppName,
      debugShowCheckedModeBanner: false,
      // คอม: ลากด้วยเมาส์เลื่อนหน้าปัด / รายการได้เหมือนปัดนิ้ว
      scrollBehavior: const MaterialScrollBehavior().copyWith(
          dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus}),
      builder: (context, child) {
        final c0 = LangScope(child: child ?? const SizedBox());
        // ผู้ช่วยเตือน: กล่องข้อความมุมซ้ายล่างเหนือทุกหน้า
        final c = kDesktop
            ? c0
            : Stack(children: [
                Positioned.fill(child: c0),
                Positioned(left: 16, bottom: 16, child: AssistantBubble(as: widget.hub.assistant, settings: widget.settings)),
              ]);
        if (!kDesktop || Ui.scale == 1) return c;
        // คอม: ขนาดตัวหนังสือทั้งโปรแกรม (ตั้งในหน้าตาโปรแกรม)
        return MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(Ui.scale)), child: c);
      },
      theme: Ui.theme(kAccent),
      home: _gate(),
    );
  }

  /// ผลตรวจสิทธิ์ตอนเปิดโปรแกรม (ตรวจครั้งเดียว: ถูกระงับระหว่างใช้ = มีผลตอนเปิดครั้งหน้า ไม่เด้งออกกลางงาน)
  bool? _licOk;
  int _grace = 0;
  bool _licRenewed = false;
  Timer? _licTimer;

  /// ด่านเข้าโปรแกรม: Windows = ยืนยันสิทธิ์ (ผูกเครื่อง) · แอนดรอยด์ = รหัสเข้าแอป (PIN)
  Widget _gate() {
    if (Platform.isWindows) {
      if (kLicenseOn) _licTimer ??= Timer.periodic(const Duration(minutes: 10), (t) {
        LicenseServer.touch(widget.settings);
        if (t.tick % 36 == 0) unawaited(LicenseServer.renewIfNeeded(widget.settings)); // เปิดค้างหลายวัน: ลองต่ออายุทุก 6 ชม.
      });
      if (_licOk == false) {
        return ActivationPage(
          settings: widget.settings,
          next: _home,
          grace: _grace,
          updater: widget.hub.updater,
          onOk: () {
            _licOk = _licRenewed = true;
            unawaited(widget.hub.restart());
          },
        );
      }
      // บัญชีล็อกอิน: ต่ออายุคีย์เบื้องหลังเมื่อเหลือน้อย (เน็ตไม่มี = ใช้คีย์เดิมต่อ)
      if (kLicenseOn && !_licRenewed) {
        _licRenewed = true;
        LicenseServer.touch(widget.settings);
        unawaited(LicenseServer.renewIfNeeded(widget.settings));
      }
      return _home();
    }
    if (!widget.settings.unlocked) {
      return LockPage(settings: widget.settings, onUnlock: () => widget.hub.restart(), next: _home);
    }
    return _home();
  }

  /// หน้าแรกหลังปลดล็อก: โลโก้ / คลิป -> หน้าปัด
  Widget _home() {
    // คอม: หน้าเปิด Didislivelog OBD2 (ไม่มีเสียง) แล้วเข้าหน้าปัด
    // Didislivelog (แอนดรอยด์): หน้าเปิดแบบเดียวกับคอม
    if (kDesktop || kLivelog) {
      Widget dash() => DashShell(settings: widget.settings, hub: widget.hub);
      return DeskIntro(
          next: () => CustomLogoPage.has(widget.settings) ? CustomLogoPage(settings: widget.settings, next: dash) : dash());
    }
    // Didi Launcher: หน้าเปิด (คลิป / โลโก้ / โลโก้ของฉัน) ตอนเปิดเครื่องครั้งแรกเท่านั้น แล้วเข้าหน้าหลัก
    //  (กดปุ่ม Home ทีหลังไม่เล่นซ้ำ — หน้านี้สร้างครั้งเดียวตอนแอปเริ่ม)
    Widget first() => kLauncher
        ? LauncherHome(settings: widget.settings, hub: widget.hub)
        : DashShell(settings: widget.settings, hub: widget.hub);
    Widget mine() => CustomLogoPage.has(widget.settings) ? CustomLogoPage(settings: widget.settings, next: first) : first();
    if (kLauncher && gSkipBoot) return first();
    return switch (widget.settings.bootMode) {
        1 => BootVideoPage(settings: widget.settings, next: first),
        2 => BootLogoPage(
            settings: widget.settings,
            // โลโก้ของฉัน เล่นต่อจากโลโก้สุ่ม (ถ้าตั้งไว้)
            next: mine,
          ),
        3 => BootVideoPage(settings: widget.settings, logo: true, next: first), // โลโก้ DIDIS (ไฟหน้า)
        4 => mine(), // โลโก้ของฉันอย่างเดียว
        _ => first(),
      };
  }
}
