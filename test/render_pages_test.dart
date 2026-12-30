// ภาพตัวอย่างหน้าเกจ / เมนู (CI: flutter test --update-goldens test/render_pages_test.dart → test/goldens/*.png)
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/data/hub.dart' show DataHub, LinkState;
import 'package:didissnap/data/custom_pid.dart' show encodeHdr, evalFormula;
import 'package:didissnap/data/native.dart';
import 'package:didissnap/data/obdb_presets.dart';
import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/anime_pages.dart';
import 'package:didissnap/ui/avatar3d_acts.dart';
import 'package:didissnap/ui/cvt_svc_card.dart';
import 'package:didissnap/ui/cyd_flash_page.dart';
import 'package:didissnap/ui/obdb_preset_page.dart';
import 'package:didissnap/ui/settings_page.dart' show kCvtPresets;
import 'package:didissnap/ui/live.dart';
import 'package:didissnap/ui/menu_carousel.dart';
import 'package:didissnap/data/car_lamps.dart';
import 'package:didissnap/ui/pro_pages5.dart';
import 'package:didissnap/ui/pro_pages6.dart';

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
    await _font('SairaCond', ['assets/fonts/SairaCondensed-Black.ttf']);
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
  testWidgets('rtach', (t) async {
    final s = await settings();
    await shot(t, 'rtach', CustomPaint(painter: BigTachPainter(frame(s, 5140), lamps: const {Lamp.left, Lamp.low}), child: const SizedBox.expand()));
    expect(t.takeException(), isNull);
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

  // ---- ตัวกำกับท่าของตัวละคร 3D
  group('acts', () {
    late AppSettings s;
    late ActDirector d;
    late AnimeState st;
    var time = 0.0;
    setUp(() async {
      s = await settings();
      d = ActDirector(seed: 3);
      st = AnimeState();
      time = 0;
      ActDirector.greeted = null;
    });
    // เดินเวลา sec วินาที คืนท่าที่เจอทั้งหมดตามลำดับ (ไม่ซ้ำติดกัน)
    List<String> run(double sec, {double rpm = 850, double speed = 0, double ect = 88, double volt = 14.2, bool on = true, bool talk = false, bool record = false}) {
      final l = <String>[];
      final end = time + sec;
      while (time < end) {
        time += 0.05;
        final f = Frame(s: s, link: LinkState.connected, time: time, rpm: rpm, speed: speed, gear: '3', ect: ect, iat: 34, volt: volt, tps: 10, afr: 14);
        st.tick(f);
        final o = d.next(f, st, on: on, talking: talk, record: record, slot: (m) => a3dSlotOf(s, m));
        record = false;
        final n = o.act.isEmpty ? (o.base.isEmpty ? '-' : o.base) : o.act;
        if (l.isEmpty || l.last != n) l.add(n);
      }
      return l;
    }

    test('ติดเครื่อง = โบกมือครั้งเดียว · ดับ = โบกลา', () {
      expect(run(4.5), ['-', 'wave', '-']);
      expect(run(3, speed: 40), contains('wheel'));
      expect(run(3, on: false, rpm: 0, speed: 40), contains('bye'));
      ActDirector.greeted = DateTime.now();
      d = ActDirector();
      st = AnimeState();
      expect(run(4), isNot(contains('wave'))); // ปัดหน้าไปมา ไม่ทักซ้ำ
    });
    test('ร้อน: ชี้ช่องก่อน แล้วพัดสลับปาดเหงื่อ', () {
      ActDirector.greeted = DateTime.now();
      run(2, speed: 60);
      final l = run(20, speed: 60, ect: 115);
      expect(l.take(3), ['point', 'fan', 'wipe']);
      s.a3dActs &= ~kActPoint;
      expect(run(20, speed: 60, ect: 115), isNot(contains('point')));
    });
    test('redline = ห้าม · ไฟต่ำ = ชี้ · พูด · สถิติ', () {
      ActDirector.greeted = DateTime.now();
      run(2, speed: 60);
      expect(run(1, speed: 60, rpm: s.redline + 50.0).last, 'stop');
      expect(run(4, speed: 60).last, 'wheel');
      expect(run(5, speed: 60, volt: 11.2), contains('point'));
      run(3, speed: 60);
      expect(run(1, speed: 60, talk: true).last, 'talk');
      expect(run(1, speed: 60, record: true).last, 'cheer');
    });
    test('จอด: ท่าว่างสุ่มไม่ซ้ำติดกัน → 3 นาทีหลับ → ออกรถสะดุ้งตื่น', () {
      ActDirector.greeted = DateTime.now();
      final l = run(170).where((a) => a != '-').toList();
      expect(l.length, greaterThan(6));
      for (var i = 1; i < l.length; i++) {
        expect(l[i] != l[i - 1], true);
      }
      expect(run(20).last, 'nap');
      expect(run(1, speed: 20), contains('wake'));
      expect(run(2, speed: 20).last, 'wheel');
    });
    test('แตะ · ปิดท่า · เต้น', () {
      ActDirector.greeted = DateTime.now();
      run(1);
      d.touch(true, s);
      expect(run(1).last, 'pat');
      s.a3dActs = 0;
      d.touch(true, s);
      expect(run(200).toSet(), {'pat', '-'});
      s.a3dActs = kActMotion;
      expect(run(3).last, 'dance');
      s.a3dMotion = '/x.vrma';
      expect(run(1).last, 'motion');
      expect(run(3, speed: 40).last, '-');
    });
    test('สถิติ / ไฟล์ท่า', () {
      expect(ActDirector.isRecord([{'0-100': 9.0}, {'0-100': 9.5}]), true);
      expect(ActDirector.isRecord([{'0-100': 9.6}, {'0-100': 9.5}]), false);
      List<int> glb(String j) => [...'glTF'.codeUnits, 2, 0, 0, 0, 0, 0, 0, 0, j.length, 0, 0, 0, ...'JSON'.codeUnits, ...j.codeUnits];
      expect(vrmaProblem(glb('{"extensions":{"VRMC_vrm_animation":{}}}')), isNull);
      expect(vrmaProblem(glb('{"extensions":{"VRMC_vrm":{}}}')), contains('ตัวละคร'));
      expect(vrmaProblem([1, 2, 3]), isNotNull);
    });
  });
  testWidgets('a3d_acts_page', (t) async {
    final s = await settings();
    s.a3dPath = '/none.vrm';
    final sent = <Map<Object?, Object?>>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('didissnap/avatar'), (c) async {
      if (c.method == 'open') return 1;
      if (c.method == 'info') return {'state': 'ok', 'title': 'Test', 'motion': ''};
      if (c.method == 'set') sent.add(c.arguments as Map);
      return null;
    });
    final hub = DataHub(s);
    await shot(t, 'a3d_acts', A3dActsPage(hub: hub));
    await t.tap(find.byIcon(Icons.play_circle_outline).at(1));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(sent.last['act'], 'punch');
    await t.tap(find.byType(Switch).first);
    await t.pump();
    expect(s.a3dActs & kActWheel, 0);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });

  test('CVTF ของ Jazz/Fit GK: ถอดคำตอบจริงของรถ', () {
    // 18DA0EF1 · 222301 · ข้อมูลหลัง 62 23 01 (OBDb Honda-Fit 2018: วิ่ง 31 กม./ชม. เกียร์ร้อน 65 °C)
    const raw = '9E7FEF601F000005E205DE05F73C4A6D22532A29778D5F00643E698F00754D';
    final b = [for (var i = 0; i < raw.length; i += 2) int.parse(raw.substring(i, i + 2), radix: 16)];
    final car = kObdbCars.firstWhere((c) => c.repo == 'Honda-Fit');
    double v(String id) => evalFormula(car.sigs.firstWhere((s) => s.id == id).formula, b)!;
    expect(v('FIT_CVTF_T_0E'), 65);
    expect(v('FIT_CVT_IN_0E'), 1502);
    expect(v('FIT_CVT_OUT_0E'), 1527);
    expect(v('FIT_CVT_RATIO_0E'), closeTo(0.98, 0.01));
    final p = kCvtPresets.first;
    expect((p.hdr, p.req, b[p.byte] - 40), ('18DA0EF1', '222301', 65));
    expect(encodeHdr(p.hdr), 0xF00E);
  });

  testWidgets('cvt_svc_card', (t) async {
    final s = await settings();
    final hub = DataHub(s);
    await shot(t, 'cvt_svc', Scaffold(body: ObdbPresetView(settings: s, top: CvtSvcCard(hub: hub))));
    await t.tap(find.byIcon(Icons.radio_button_off).at(1));
    await t.pump(const Duration(milliseconds: 100));
    expect((s.cvtTempOn, s.cvtHdr, s.cvtReq, s.cvtByte, s.cvtFml), (true, '18DAEFF1', '22A220', 26, 0));
    await t.tap(find.byIcon(Icons.radio_button_off).first);
    await t.pump(const Duration(milliseconds: 100));
    expect((s.cvtHdr, s.cvtReq), ('18DA0EF1', '222301'));
    expect(cvtSvcStatus(on: true, temp: 71, ageS: 1, raw: '62 23 01', connected: true), '71 °C');
    expect(cvtSvcStatus(on: true, temp: null, ageS: 99, raw: '7F 22 31', connected: true), contains('ไม่รองรับ'));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });

  testWidgets('cyd_flash_page', (t) async {
    final s = await settings();
    final calls = <String>[];
    var devs = <Map<String, Object>>[];
    final mm = t.binding.defaultBinaryMessenger;
    mm.setMockMethodCallHandler(Native.m, (c) async {
      calls.add(c.method);
      return switch (c.method) { 'flashList' => devs, 'flashOpen' => 'มีแอปอื่นใช้บอร์ดนี้อยู่', 'flashClose' => true, _ => null };
    });
    addTearDown(() => mm.setMockMethodCallHandler(Native.m, null));
    final hub = DataHub(s);
    await shot(t, 'cyd_flash', CydFlashPage(hub: hub));
    expect(find.text('ยังไม่เจอบอร์ด'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    devs = [{'id': '/dev/1', 'label': 'CH340 (1A86:7523)', 'perm': true}];
    await t.pump(const Duration(milliseconds: 1100));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('CH340'), findsOneWidget);
    // เลือกไฟล์ของชิปอื่น → บอกเหตุผล · ไฟล์ถูก → เริ่มได้ และเปิดพอร์ตไม่ได้ต้องแจ้ง
    final dir = Directory.systemTemp.createTempSync('cyd');
    Future<void> pick(int chip) async {
      final b = Uint8List(0x2000);
      b[0] = 0xE9;
      b[12] = chip;
      b.setAll(32, const [0x32, 0x54, 0xCD, 0xAB]);
      final f = File('${dir.path}/f$chip.bin')..writeAsBytesSync(b);
      Native.pickFileMock = () async => f.path;
      await t.tap(find.byIcon(Icons.file_open_outlined));
      for (var i = 0; i < 15; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 30));
      }
    }

    addTearDown(() => Native.pickFileMock = null);
    await pick(9);
    expect(find.textContaining('ESP32-S3'), findsOneWidget);
    await pick(0);
    expect(find.textContaining('เก็บค่าในจอ'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'เริ่มอัปโหลด'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.widgetWithText(FilledButton, 'เริ่ม'));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(calls, containsAll(['flashOpen', 'flashClose']));
    expect(find.text('มีแอปอื่นใช้บอร์ดนี้อยู่'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });
}
