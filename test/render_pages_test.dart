// ภาพตัวอย่างหน้าเกจ / เมนู (CI: flutter test --update-goldens test/render_pages_test.dart → test/goldens/*.png)
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/data/hub.dart' show DataHub, LinkState;
import 'package:didissnap/data/native.dart';
import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/anime_pages.dart';
import 'package:didissnap/ui/live.dart';
import 'package:didissnap/ui/menu_carousel.dart';
import 'package:didissnap/ui/pro_pages5.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final b = File(f).readAsBytesSync();
    l.addFont(Future.value(ByteData.view(b.buffer)));
  }
  await l.load();
}

void main() {
  setUpAll(() async {
    await _font('RussoOne', ['assets/fonts/RussoOne-Regular.ttf']);
    await _font('Rajdhani', ['assets/fonts/Rajdhani-Bold.ttf']);
    await _font('Roboto', ['assets/fonts/Kanit-SemiBold.ttf']);
    final root = Platform.environment['FLUTTER_ROOT'] ?? '';
    final mi = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (mi.existsSync()) await _font('MaterialIcons', [mi.path]);
  });

  Future<AppSettings> settings() async {
    SharedPreferences.setMockInitialValues({});
    return AppSettings.load();
  }

  Frame frame(AppSettings s, double rpm) => Frame(
      s: s, link: LinkState.connected, time: 0.3, rpm: rpm, speed: 87, gear: '3',
      ect: 88, iat: 34, volt: 14.2, tps: 58, afr: 13.2, timing: 22);

  Future<void> shot(WidgetTester t, String name, Widget w) async {
    await t.binding.setSurfaceSize(const Size(1280, 590));
    t.view.physicalSize = const Size(1280, 590);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeData.dark(), home: Scaffold(body: RepaintBoundary(key: const Key('s'), child: w))));
    await t.pump(const Duration(milliseconds: 400));
    await expectLater(find.byKey(const Key('s')), matchesGoldenFile('goldens/$name.png'));
  }

  testWidgets('osweep', (t) async {
    final s = await settings();
    await shot(t, 'osweep', CustomPaint(painter: OrangeSweepPainter(frame(s, 5140)), child: const SizedBox.expand()));
  });
  testWidgets('osweep_redline', (t) async {
    final s = await settings();
    await shot(t, 'osweep_red', CustomPaint(painter: OrangeSweepPainter(frame(s, 7140)), child: const SizedBox.expand()));
  });
  testWidgets('ohud', (t) async {
    final s = await settings();
    await shot(t, 'ohud', CustomPaint(painter: OrangeHudPainter(frame(s, 5140)), child: const SizedBox.expand()));
  });
  for (final tod in [0, 1, 2]) {
    testWidgets('anime_$tod', (t) async {
      final s = await settings();
      await shot(t, 'avn_$tod', CustomPaint(painter: AnimeVnPainter(frame(s, 5140), AnimeState()..accel = 10, timeOf: tod), child: const SizedBox.expand()));
      expect(t.takeException(), isNull);
      await shot(t, 'manga_$tod', CustomPaint(painter: AnimeMangaPainter(frame(s, 7140), AnimeState()..accel = 10, timeOf: tod), child: const SizedBox.expand()));
      expect(t.takeException(), isNull);
    });
  }
  for (final bar in [0, 1, 2, 3, 4]) {
    for (final rpm in [0.0, 5140.0, 7600.0]) {
      testWidgets('anime_bar_${bar}_$rpm', (t) async {
        final s = await settings();
        s.anBar = bar;
        await shot(t, 'avn_bar${bar}_${rpm.round()}', CustomPaint(painter: AnimeVnPainter(frame(s, rpm), AnimeState(), timeOf: 1), child: const SizedBox.expand()));
        expect(t.takeException(), isNull);
      });
    }
  }
  testWidgets('anime_setup_colors', (t) async {
    final s = await settings();
    s.setAnCol('avn', 'main', 0xFF4FB8FF);
    s.setAnCol('avn', 'bar', 0xFFFF6FB5);
    s.setAnCol('avn', 'num', 0xFFFFE34D);
    s.setAnCol('amanga', 'main', 0xFFFF6FB5);
    await shot(t, 'avn_col', CustomPaint(painter: AnimeVnPainter(frame(s, 5140), AnimeState(), timeOf: 2), child: const SizedBox.expand()));
    await shot(t, 'manga_col', CustomPaint(painter: AnimeMangaPainter(frame(s, 5140), AnimeState(), timeOf: 0), child: const SizedBox.expand()));
    expect(t.takeException(), isNull);
  });
  testWidgets('anime_box', (t) async {
    final s = await settings();
    final st = AnimeState()
      ..box = 1
      ..msg = ('น้ำร้อน 108 องศาแล้วนะคะ จอดพักก่อนดีกว่าค่ะ', 2, 1)
      ..msgAt = DateTime.now();
    await shot(t, 'avn_box', CustomPaint(painter: AnimeVnPainter(frame(s, 3000), st, timeOf: 1), child: const SizedBox.expand()));
    expect(t.takeException(), isNull);
  });
  testWidgets('menu', (t) async {
    final items = [
      for (final id in ['round', 'osweep', 'ohud', 'perf', 'pids'])
        () {
          final (a, b, c) = gaugeCardInfo(id);
          return CarouselItem(a, b, c, () {}, chip: '7140 rpm');
        }(),
    ];
    await shot(
        t,
        'menu',
        CarouselMenu(
            accent: const Color(0xFFFF7A00),
            gauges: items,
            tools: const [],
            initialGauge: 1,
            onBack: () {},
            subtitle: 'Superlink ● · 1.1.32',
            header: const Icon(Icons.view_list)));
  });

  // ตัวเลือกไฟล์ของมือถือเปิดแนวตั้ง → หน้าตั้งค่าสลับแนวระหว่างเลือก: ไฟล์ที่เลือกต้องไม่หาย
  for (final (name, head, ok) in const [('vrm', 'glTF', true), ('pmx', 'Pmx ', false)]) {
    testWidgets('a3d_pick_rotate_$name', (t) async {
      final s = await settings();
      final dir = Directory.systemTemp.createTempSync('a3d');
      final picked = File('${dir.path}/picked')..writeAsStringSync('$head${'x' * 100}');
      final reply = Completer<String?>();
      final calls = <String>[];
      final mm = t.binding.defaultBinaryMessenger;
      Native.pickFileMock = () {
        calls.add('pickFile');
        return reply.future;
      };
      addTearDown(() => Native.pickFileMock = null);
      mm.setMockMethodCallHandler(const MethodChannel('didissnap/avatar'), (c) async => null);
      mm.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (c) async => dir.path);
      final hub = DataHub(s);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1280, 590);
      await t.binding.setSurfaceSize(const Size(1280, 590));
      await t.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: AnimeSetupPage(id: 'a3d', hub: hub)));
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(find.byIcon(Icons.view_in_ar_outlined).first);
      await t.pump(const Duration(milliseconds: 100));
      for (final z in const [Size(590, 1280), Size(1280, 590)]) {
        t.view.physicalSize = z;
        await t.binding.setSurfaceSize(z);
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(calls, contains('pickFile'));
      reply.complete(picked.path);
      for (var i = 0; i < 60; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 30));
      }
      expect(s.a3dPath.isNotEmpty, ok);
      expect(find.byType(SnackBar), ok ? findsNothing : findsOneWidget);
      await t.pumpWidget(const SizedBox());
      hub.dispose();
      await t.pump(const Duration(seconds: 20));   // DataHub มีตัวจับเวลา 15 วิ
    });
  }
}
