import 'data/screen_send.dart';
import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart' hide Text;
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
import 'ui/boot_logo.dart';
import 'ui/lock_page.dart';
import 'ui/custom_logo.dart';
import 'ui/boot_video.dart';
import 'ui/dash_shell.dart';
import 'ui/paint_utils.dart';
import 'ui/ui_theme.dart';
import 'ui/desk_intro.dart';
import 'ui/gif_pages.dart' show gifFreeUnused;
import 'platform_info.dart';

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
    AppLog.i('เปิดแอป $kVersion (build $kBuild)');
    runApp(DashApp(settings: settings, hub: hub));
  }, (err, st) => AppLog.e('Uncaught', err, st));
}

class DashApp extends StatefulWidget {
  const DashApp({super.key, required this.settings, required this.hub});
  final AppSettings settings;
  final DataHub hub;

  @override
  State<DashApp> createState() => _DashAppState();
}

class _DashAppState extends State<DashApp> with WidgetsBindingObserver {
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
    if (!kDesktop) {
      // จอวิทยุแรมน้อย: จำรูปไว้ไม่เกิน 32 MB (ค่าเดิมของ Flutter 100 MB) · ถูกซ่อน / แรมใกล้หมด = คืนแรม
      PaintingBinding.instance.imageCache.maximumSizeBytes = 32 << 20;
      WidgetsBinding.instance.addObserver(this);
    }
    // เต็มจอ (ซ่อนแถบ) · ระหว่างแบ่งจอไม่ซ่อน — จอวิทยุบางรุ่นตีความว่า "ขอเต็มจอ" แล้วยกเลิกแบ่งจอ
    if (kDesktop) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      Native.m.invokeMethod<bool>('inSplit').then((v) => _split(v == true), onError: (_) => _split(false));
    }
    _applySystem();
    if (widget.settings.unlocked) {
      widget.hub.start();
    }
    Native.syncAutoStart();   // เปิด service เบื้องหลัง (ถ้าเปิดส่งค่าให้จอ CYD หรือเปิดแอปอัตโนมัติไว้)
    // เสียงบิดกุญแจ: แอปเปิดอยู่แล้วตอนรถติด / แอปถูกเปิดเองเพราะรถติด
    Native.m.setMethodCallHandler((call) async {
      if (call.method == 'carWake') unawaited(KeySound.play(widget.settings));
      if (call.method == 'screenProgress' && call.arguments is int) ScreenSend.progress.value = call.arguments as int;
      if (call.method == 'split') _split(call.arguments == true);
      return null;
    });
    Native.launchReason().then((r) {
      if (r != null || widget.settings.keySoundAlways) KeySound.play(widget.settings);
    });
  }

  void _freeRam() {
    PaintingBinding.instance.imageCache.clear();
    gifFreeUnused();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) _freeRam();
  }

  @override
  void didHaveMemoryPressure() => _freeRam();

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
    widget.hub.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OBD2_Didissnap',
      debugShowCheckedModeBanner: false,
      // คอม: ลากด้วยเมาส์เลื่อนหน้าปัด / รายการได้เหมือนปัดนิ้ว
      scrollBehavior: const MaterialScrollBehavior().copyWith(
          dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus}),
      builder: (context, child) {
        final c = LangScope(child: child ?? const SizedBox());
        if (!kDesktop || Ui.scale == 1) return c;
        // คอม: ขนาดตัวหนังสือทั้งโปรแกรม (ตั้งในหน้าตาโปรแกรม)
        return MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(Ui.scale)), child: c);
      },
      theme: Ui.theme(kAccent),
      home: !widget.settings.unlocked
          ? LockPage(
              settings: widget.settings,
              onUnlock: () => widget.hub.restart(),
              next: _home,
            )
          : _home(),
    );
  }

  /// หน้าแรกหลังปลดล็อก: โลโก้ / คลิป -> หน้าปัด
  Widget _home() {
    // คอม: หน้าเปิด Didislivelog OBD2 (ไม่มีเสียง) แล้วเข้าหน้าปัด
    if (kDesktop) {
      Widget dash() => DashShell(settings: widget.settings, hub: widget.hub);
      return DeskIntro(
          next: () => CustomLogoPage.has(widget.settings) ? CustomLogoPage(settings: widget.settings, next: dash) : dash());
    }
    return switch (widget.settings.bootMode) {
        1 => BootVideoPage(
            settings: widget.settings,
            next: () => DashShell(settings: widget.settings, hub: widget.hub),
          ),
        2 => BootLogoPage(
            settings: widget.settings,
            // โลโก้ของฉัน เล่นต่อจากโลโก้สุ่ม (ถ้าตั้งไว้)
            next: () => CustomLogoPage.has(widget.settings)
                ? CustomLogoPage(
                    settings: widget.settings,
                    next: () => DashShell(settings: widget.settings, hub: widget.hub),
                  )
                : DashShell(settings: widget.settings, hub: widget.hub),
          ),
        _ => DashShell(settings: widget.settings, hub: widget.hub),
      };
  }
}
