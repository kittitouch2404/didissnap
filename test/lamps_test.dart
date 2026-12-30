// ไฟเลี้ยว / ไฟหน้า จาก CAN: ถอดบิต · แพ็กเก็ต · หาบิตเอง · แถบไฟบนจอ
// รัน: flutter test --dart-define=TEST_ANDROID=true --dart-define=LAUNCHER=true test/lamps_test.dart
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/data/car_lamps.dart';
import 'package:didissnap/data/hub.dart';
import 'package:didissnap/data/native.dart';
import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/dash_shell.dart';
import 'package:didissnap/ui/lamp_strip.dart';
import 'package:didissnap/ui/dash_slots.dart';
import 'package:didissnap/ui/launcher_home.dart';
import 'package:didissnap/ui/lamps_page.dart';
import 'package:didissnap/ui/live.dart';
import 'package:didissnap/ui/pro_pages6.dart';

Future<AppSettings> _s([Map<String, Object> v = const {}]) async {
  SharedPreferences.setMockInitialValues(v);
  return AppSettings.load();
}

void main() {
  // ฟอนต์จริงของแอป (ฟอนต์เทสกว้าง / สูงกว่า → ฟ้องล้นผิด ๆ)
  setUpAll(() async {
    for (final e in const {
      'RussoOne': ['assets/fonts/RussoOne-Regular.ttf'],
      'Audiowide': ['assets/fonts/Audiowide-Regular.ttf'],
      'Orbitron': ['assets/fonts/Orbitron-VF.ttf'],
      'Teko': ['assets/fonts/Teko-VF.ttf'],
      'BebasNeue': ['assets/fonts/BebasNeue-Regular.ttf'],
      'Rajdhani': ['assets/fonts/Rajdhani-Bold.ttf'],
      'BlackOpsOne': ['assets/fonts/BlackOpsOne-Regular.ttf'],
      'ShareTechMono': ['assets/fonts/ShareTechMono-Regular.ttf'],
      'Kanit': ['assets/fonts/Kanit-SemiBold.ttf'],
      'Michroma': ['assets/fonts/Michroma-Regular.ttf'],
      'Bungee': ['assets/fonts/Bungee-Regular.ttf'],
      'DSEG7': ['assets/fonts/DSEG7Classic-BoldItalic.ttf'],
      'KanitUI': ['assets/fonts/Kanit-Regular.ttf', 'assets/fonts/Kanit-Bold.ttf'],
      'PromptUI': ['assets/fonts/Prompt-Regular.ttf', 'assets/fonts/Prompt-Bold.ttf'],
      'SarabunUI': ['assets/fonts/Sarabun-Regular.ttf', 'assets/fonts/Sarabun-Bold.ttf'],
      'RobotoMono': ['assets/fonts/RobotoMono-VF.ttf'],
      'Roboto': ['assets/fonts/Kanit-SemiBold.ttf'],
    }.entries) {
      final l = FontLoader(e.key);
      for (final f in e.value) {
        l.addFont(Future.value(ByteData.view(File(f).readAsBytesSync().buffer)));
      }
      await l.load();
    }
  });

  test('GK: ถอดบิตตรงกับ opendbc', () async {
    final s = await _s({'lampCar': 'gk'});
    final l = CarLamps(s);
    expect(l.lit, isEmpty);
    expect(l.on(Lamp.left), isNull); // ยังไม่มีข้อมูล ≠ ดับ
    l.onFrames({0x294: [0x24, 0, 0, 0, 0, 0, 0, 0], 0x1A6: [0x02, 0, 0, 0, 0, 0, 0, 0]});
    expect(l.lit, {Lamp.left, Lamp.low});
    expect(l.on(Lamp.right), isFalse);
    l.onFrames({0x294: [0x44, 0, 0, 0, 0, 0, 0, 0], 0x1A6: [0x07, 0, 4, 0, 0, 0, 0, 0x80]});
    expect(l.lit, {Lamp.left, Lamp.right, Lamp.high, Lamp.hand, Lamp.reverse, Lamp.door}); // ซ้ายเพิ่งดับ < 0.7 วิ = ยังนับ
    await Future<void>.delayed(const Duration(milliseconds: 800));
    expect(l.on(Lamp.left), isFalse);
    expect(l.on(Lamp.right), isTrue);
  });

  test('FC / FD', () async {
    final s = await _s({'lampCar': 'fc'});
    final l = CarLamps(s);
    l.onFrames({0x326: [0, 0, 0, 0x04, 0, 0, 0, 0], 0x37B: [0, 0, 0, 0, 0x18, 0, 0, 0]});
    expect(l.lit, {Lamp.left, Lamp.park, Lamp.low});
    s.lampCar = 'fd';
    l.onFrames({0x164: [5, 0, 0, 0, 0, 0, 0, 0], 0x294: [0, 0, 0, 0, 0, 0, 0, 0]});
    expect(l.lit, {Lamp.park});
  });

  test('แพ็กเก็ต DN_WATCH + ค่าที่หาเอง', () async {
    final s = await _s({'lampCar': 'gk'});
    final l = CarLamps(s);
    var p = l.packet();
    expect(p.length, 28);
    expect(ByteData.sublistView(p).getUint32(0, Endian.little), 0x31444944);
    expect([p[4], p[5]], [27, 2]);
    expect(p.sublist(8, 12), [0x94, 0x02, 0x60, 0]);
    expect(p.sublist(18), [0xA6, 0x01, 0x07, 0, 0x04, 0, 0, 0, 0, 0x80]);
    const own = {Lamp.left: LampBit(0x12F, 3, 0x10, 0x00)};
    expect(decodeLampOwn(encodeLampOwn(own)), own);
    expect(decodeLampOwn('left=999.0.20.20;x=1;right=294.9.1.1;;low=1A6.0.03.04'), isEmpty);
    s.lampOwn = encodeLampOwn(own);
    expect(l.bits[Lamp.left], own[Lamp.left]);
    expect(l.bits[Lamp.right], const LampBit(0x294, 0, 0x40, 0x40));
    s.lampCar = '';
    expect(l.enabled, isFalse);
    expect(l.packet().length, 8);
    expect(l.packet()[5], 0);
  });

  test('เดาแบบรถจาก ID', () {
    expect(guessLampPreset({0x294, 0x1A6, 0x17C}), 'gk');
    expect(guessLampPreset({0x294, 0x164}), 'fd');
    expect(guessLampPreset({0x326, 0x37B, 0x374}), 'fc');
    expect(guessLampPreset({0x17C}), isNull);
  });

  // บัสจำลอง: ตัวนับ/checksum เปลี่ยนทุกเฟรม · ค่าสุ่ม · ส่งเฉพาะเฟรมที่เปลี่ยน (แบบ Superlink) · คิวเต็มหล่นบ้าง
  void bus(LampFinder f, Random r, bool on, int ms, Map<int, List<int>> sent, {bool blink = false}) {
    for (var t = 0; t < ms; t += 10) {
      final lit = on && (!blink || (t ~/ 350).isEven);
      for (final e in {
        0x294: [lit ? 0x24 : 0x04, 0, 0, 0, 0, 0, 0, (t ~/ 10 % 4) << 4 | r.nextInt(16)],
        0x1A6: [0x02, 0, 0, 0, 0, 0, 0, 0], // นิ่งตลอด
        0x17C: [r.nextInt(256), r.nextInt(256), 0, 0, 0, 0, 0, r.nextInt(256)],
        0x305: [on || r.nextInt(400) == 0 ? 1 : 0, 0, 0, 0, 0, 0, 0], // คล้ายแต่มีหลุด
      }.entries) {
        final o = sent[e.key];
        if (o != null && '$o' == '${e.value}') continue;
        if (r.nextInt(5) == 0) continue;
        sent[e.key] = e.value;
        f.add(e.key, e.value);
      }
    }
  }

  for (final blink in [false, true]) {
    test('หาบิตเอง (${blink ? 'กะพริบ' : 'ติดค้าง'})', () {
      for (var seed = 0; seed < 30; seed++) {
        final f = LampFinder(), r = Random(seed), sent = <int, List<int>>{};
        bus(f, r, false, 1500, sent);
        for (var i = 0; i < 5; i++) {
          bus(f, r, i.isOdd, 900, sent, blink: blink); // ผู้ใช้เปลี่ยนสวิตช์ก่อนกด
          f.begin();
          bus(f, r, i.isOdd, 1200, sent, blink: blink);
          f.settled();
          bus(f, r, i.isOdd, 2800, sent, blink: blink);
          f.end();
        }
        final res = f.result(prefer: const LampBit(0x294, 0, 0x20, 0x20));
        expect(res, isNotEmpty, reason: 'seed $seed');
        expect(res.first.bit, const LampBit(0x294, 0, 0x20, 0x20));
        expect(res.first.blink, blink);
        expect(res.where((c) => c.bit.id == 0x17C || c.bit.id == 0x1A6), isEmpty);
      }
    });
  }

  Future<void> wrap(WidgetTester t, Widget w) async {
    await t.binding.setSurfaceSize(const Size(1280, 720));
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: w));
  }

  testWidgets('แถบไฟ: ดับหมด = ไม่โชว์ · ติด = ขึ้น · ซ่อนได้', (t) async {
    final s = await _s({'lampCar': 'gk', 'lampBig': true});
    final hub = DataHub(s);
    await wrap(t, Scaffold(body: Stack(children: [const SizedBox.expand(), LampStrip(hub: hub), Positioned.fill(child: LampBigArrows(hub: hub))])));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(LampIcon), findsNothing);
    hub.lamps.onFrames({0x294: [0x20, 0, 0, 0, 0, 0, 0, 0], 0x1A6: [0x03, 0, 0, 0, 0, 0, 0, 0]});
    await t.pump(const Duration(milliseconds: 100));
    await t.pump();
    Iterable<Lamp> icons() => t.widgetList<LampIcon>(find.byType(LampIcon)).map((w) => w.lamp);
    expect(icons(), containsAll([Lamp.left, Lamp.high]));
    expect(icons(), isNot(contains(Lamp.right)));
    s.lampHide = {'high'};
    await t.pump(const Duration(milliseconds: 100));
    await t.pump();
    expect(icons(), isNot(contains(Lamp.high)));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });

  for (final home in [false, true]) {
    testWidgets(home ? 'หน้าหลัก Launcher มีแถบไฟ' : 'หน้าเกจมีแถบไฟ บน / ล่าง', (t) async {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(Native.m, (c) async => null);
      final s = await _s({'lampCar': 'gk', 'lampSize': 2, 'boot': false});
      final hub = DataHub(s);
      void lit() => hub.lamps.onFrames({0x294: [0x60, 0, 0, 0, 0, 0, 0, 0], 0x1A6: [0x06, 0, 4, 0, 0, 0, 0, 0x80]});
      await wrap(t, home ? LauncherHome(settings: s, hub: hub) : DashShell(settings: s, hub: hub, initialId: 'race'));
      lit();
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(LampIcon), findsNWidgets(6));
      final y = t.getCenter(find.byType(LampIcon).first).dy;
      expect(y, lessThan(120));
      if (!home) {
        s.lampPos = 1;
        lit();
        await t.pump(const Duration(milliseconds: 100));
        await t.pump(const Duration(milliseconds: 100));
        expect(find.byType(LampIcon), findsNWidgets(6));
        expect(t.getCenter(find.byType(LampIcon).first).dy, greaterThan(600));
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      hub.dispose();
      await t.pump(const Duration(seconds: 30));
    });
  }

  // หน้าเข็มยักษ์: ไฟเลี้ยวติดถูกข้าง ถูกตำแหน่ง ทุกขนาดจอ
  testWidgets('เข็มยักษ์: ไฟเลี้ยวถูกข้าง + ช่องค่ากดค้างเจอ', (t) async {
    final s = await _s({'lampCar': 'gk'});
    final hub = DataHub(s);
    DashSlots.hub = hub;
    Frame fr(double time, {double rpm = 5140, String gear = '3'}) =>
        Frame(s: s, link: LinkState.connected, time: time, rpm: rpm, speed: 121, gear: gear, ect: 88, iat: 34, volt: 14.2, afr: 13.2);
    for (final sz in const [Size(1024, 600), Size(1280, 720), Size(1024, 552), Size(1280, 590), Size(800, 480), Size(1280, 800), Size(1600, 600), Size(480, 800)]) {
      final h = (1280 * sz.height / sz.width).clamp(580.0, 820.0), k = min(sz.width / 1280, sz.height / h);
      final ox = (sz.width - 1280 * k) / 2, oy = (sz.height - h * k) / 2;
      for (final (lamps, l, r) in const [({Lamp.left, Lamp.low}, true, false), ({Lamp.right}, false, true), ({Lamp.left, Lamp.right}, true, true), (<Lamp>{}, false, false)]) {
        ByteData? px;
        await t.runAsync(() async {
          final rec = ui.PictureRecorder();
          // เฟรมแรก = เริ่มกะพริบ · เฟรมที่ 0.35 วิ = ติดครบทุกดวง
          BigTachPainter(fr(5, gear: '2'), lamps: lamps).paint(Canvas(ui.PictureRecorder()), sz);
          BigTachPainter(fr(5.35, rpm: 7600), lamps: lamps).paint(Canvas(rec), sz);
          final im = await rec.endRecording().toImage(sz.width.round(), sz.height.round());
          px = await im.toByteData();
        });
        bool green(double x) {
          final ix = (ox + x * k).round(), iy = (oy + (h - 55) * k).round(), o = (iy * sz.width.round() + ix) * 4;
          return px!.getUint8(o + 1) > 180 && px!.getUint8(o) < 90;
        }

        for (final q in [0, 4, 8]) {
          final d = 28 + q * 64 + 45.0;
          expect(green(640 - d), l, reason: '$sz ซ้าย $q $lamps');
          expect(green(640 + d), r, reason: '$sz ขวา $q $lamps');
        }
      }
      final hits = {for (var y = 0.0; y < sz.height; y += 6) for (var x = 0.0; x < sz.width; x += 6) DashSlots.hit('rtach', Offset(x, y))};
      expect(hits, containsAll([0, 1, 2, 3]), reason: '$sz');
    }
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });

  testWidgets('เข็มยักษ์ในแอป: ไม่มีแถบไฟซ้ำ · เปลี่ยนหน้าแล้วจำชื่อหน้า', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(Native.m, (c) async => null);
    final s = await _s({'lampCar': 'gk', 'lampBig': true, 'boot': false});
    final hub = DataHub(s);
    void lit() => hub.lamps.onFrames({0x294: [0x60, 0, 0, 0, 0, 0, 0, 0], 0x1A6: [0x06, 0, 4, 0, 0, 0, 0, 0x80]});
    await wrap(t, DashShell(settings: s, hub: hub, initialId: 'rtach'));
    lit();
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is BigTachPainter), findsOneWidget);
    expect(find.byType(LampIcon), findsNothing);
    expect(t.takeException(), isNull);
    final ids = s.pages, n = ids.indexOf('rtach');
    expect(n, greaterThan(0));
    s.startPage = n + 1;
    expect(s.startIndex(ids), n + 1);
    expect(s.startIndex([...ids]..insert(0, 'x')), n + 2);
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 30));
    final old = await _s({'startPage': n});
    expect(old.startIndex(old.pages), n + 1);
  });

  testWidgets('หน้าตั้งค่า + หน้าหา วาดได้ ไม่ล้น', (t) async {
    final s = await _s({'lampCar': 'gk'});
    final hub = DataHub(s);
    for (final sz in const [Size(1280, 720), Size(800, 480), Size(400, 800)]) {
      await wrap(t, LampsPage(hub: hub));
      await t.binding.setSurfaceSize(sz);
      t.view.physicalSize = sz;
      await t.pump(const Duration(milliseconds: 200));
      expect(t.takeException(), isNull, reason: '$sz');
      await wrap(t, LampFindPage(hub: hub, lamp: Lamp.left));
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull, reason: '$sz');
    }
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });
}
