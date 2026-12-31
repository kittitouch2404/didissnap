// นำเข้าสกินโดยไม่มี skin.json: รูป · zip รูป · ธีม Torque (รวมแบบซ้อน zip) + หน้าจัดวาง
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show debugPrintThrottled;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/data/dash20.dart';
import 'package:didissnap/data/hub.dart';
import 'package:didissnap/data/skin.dart';
import 'package:didissnap/data/skin_build.dart';
import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/dash20_page.dart';
import 'package:didissnap/ui/skin_edit.dart';
import 'package:didissnap/ui/skin_page.dart';

Uint8List _png(int w, int h, [int c = 0x204060]) {
  final i = im.Image(width: w, height: h, numChannels: 4);
  im.fill(i, color: im.ColorRgba8(c >> 16 & 255, c >> 8 & 255, c & 255, 255));
  return Uint8List.fromList(im.encodePng(i));
}

/// เข็ม: พื้นใส มีแถบทึบจาก y0 ถึง y1
Uint8List _needle(int y0, int y1) {
  final i = im.Image(width: 40, height: 400, numChannels: 4);
  im.fillRect(i, x1: 10, y1: y0, x2: 30, y2: y1, color: im.ColorRgba8(255, 0, 0, 255));
  return Uint8List.fromList(im.encodePng(i));
}

Uint8List _zip(Map<String, List<int>> m) {
  final a = Archive();
  m.forEach((k, v) => a.addFile(ArchiveFile(k, v.length, v)));
  return Uint8List.fromList(ZipEncoder().encode(a)!);
}

const _dash = '''
class0=x
x0=475.0
y0=27.0
pid0=5
label0=WATER TEMP
unit0=\\u00B0C
scale0=1.0
min0=-40.0
max0=120.0
class1=x
x1=91.0
y1=30.0
pid1=12
label1=RPM
scale1=1000.0
min1=0.0
max1=9.0
class2=x
x2=91.0
y2=366.0
pid2=16716292
min2=0
max2=1
''';

/// พิมพ์บรรทัดยาวไม่ตัด
void _say(String t) => debugPrintThrottled(t);

void main() {
  final theme = {
    'properties.txt': utf8.encode('# My Theme | 1.0\nglobalDialStartAngle=0\nglobalDialStopAngle=90\nglobalHideTicks=false\ndisplayTextTitleColour=#102030\ndialNeedleColour=red'),
    'dial_background.png': _png(200, 200),
    'background.jpg': _png(320, 180),
    'needle.png': _needle(40, 300),
  };

  test('แยกชนิดไฟล์', () {
    expect(probeSkin(_png(20, 20), 'a.b.png').pics.single.$1, 'a.b');
    final p = probeSkin(_zip({'x/2.png': _png(20, 20), 'x/1.jpg': _png(30, 20), '__MACOSX/3.png': _png(9, 9), 'bad.png': utf8.encode('ไม่ใช่รูปนะ จริง ๆ'), 'a.html': [1], 'skin.json': utf8.encode('{"other":1}')}), 'z.zip');
    expect(p.kind, SkinFile.pictures);
    expect(p.pics.map((e) => e.$1), ['1', '2']);
    expect(() => probeSkin(_zip({'a.html': utf8.encode('<html>')}), 'z.zip'), throwsA(contains('.html')));
    expect(() => probeSkin(_zip({'a.txt': [1]}), 'z.zip'), throwsA(isA<String>()));
    expect(() => probeSkin(_zip({'m.apk': [1], 'p.png': _png(9, 9)}), 'z.zip'), throwsA(contains('รถ 3D')));
    expect(() => probeSkin(Uint8List.fromList(utf8.encode('Rar!....')), 'z.rar'), throwsA(contains('.rar')));
    expect(() => probeSkin(Uint8List.fromList([0x50, 0x4B, 3, 4, 9, 9, 9, 9]), 'z.zip'), throwsA(isA<String>()));
    expect(() => probeSkin(Uint8List(0), 'z'), throwsA(isA<String>()));
    final own = _zip({'k/skin.json': utf8.encode('{"format":"didissnap-skin","name":"A"}')});
    expect(probeSkin(own, 'z.zip').kind, SkinFile.own);
    expect(probeSkin(_zip({'pic.png': _png(9, 9), 'in/own.zip': own}), 'z.zip').zip, own);
  });

  test('ธีม Torque → สกิน (ไม่มี .dash = 6 หน้าปัด · มี .dash = ตามไฟล์ แม้ธีมซ้อน zip)', () {
    final a = probeSkin(_zip(theme), 'z.zip');
    expect(a.kind, SkinFile.torque);
    expect(a.json!['name'], 'My Theme');
    expect(a.files.keys, containsAll(['dial.png', 'bg.png', 'needle.png']));
    final e = (a.json!['edit'] as List).cast<Map>();
    expect(e.length, 6);
    expect((e.first['a0'], e.first['a1'], e.first['style'], e.first['c'], e.first['nc']), (-180, 90, 'needle', '#102030', '#FF3246'));
    for (final x in e) {
      expect(x['x'] >= 0 && x['y'] >= 0 && x['x'] + x['w'] <= 1280 && x['y'] + x['h'] <= 720, isTrue);
    }
    // needle.png ที่เป็นแค่หัวชี้ = แถบโค้ง
    expect(((probeSkin(_zip({...theme, 'needle.png': _needle(2, 60)}), 'z').json!['edit'] as List).first as Map)['style'], 'arc');
    final k = probeSkin(_zip({'Theme.zip': _zip(theme), 'Preview.png': _png(99, 99), 'L/obd_1280x720.dash': utf8.encode(_dash), 'L/needle_1280x720.dash': utf8.encode('class0=x')}), 'kit.zip');
    expect(k.kind, SkinFile.torque);
    _say('TQNEEDLE ${jsonEncode(a.json)}');
    _say('TQARC ${jsonEncode(probeSkin(_zip({...theme, 'needle.png': _needle(2, 60), 'properties.txt': utf8.encode('globalHideTicks=true\ndisplayTextTitleColour=#FFE224\ndisplayTextValueColour=#FFE512')}), 'z').json)}');
    final s = (k.json!['slots'] as List).cast<Map>();
    expect(s.map((x) => x['metric']), ['rpm', 'ect']); // ซ้าย → ขวา · PID ที่ไม่รู้จักข้าม
    expect((s[0]['max'], s[0]['div'], s[1]['label'], s[1]['min']), (9000.0, 1000, 'WATER TEMP', -40.0));
  });

  test('ประกอบสกิน: ทุกชนิดอยู่ในกรอบ · ช่วงที่ตั้งเอง', () {
    for (final (k, _, w, h) in kSkinKinds) {
      final j = buildSkin(name: 'x', w: 1280, h: 720, edit: [{'k': k, 'x': 100.0, 'y': 50.0, 'w': w, 'h': h, 'm': 'speed', 'cover': '#000000', 'txt': 'A'}]);
      expect(j['slots'], hasLength(k == 'text' || k == 'box' ? 0 : 1));
      for (final i in (j['items'] as List).cast<Map>()) {
        expect(i['x'] >= 99.9 && i['y'] >= 49.9 && i['x'] + i['w'] <= 100.2 + w && i['y'] + i['h'] <= 50.2 + h, isTrue, reason: '$k $i');
      }
      expect(jsonDecode(jsonEncode(j)), isA<Map>());
    }
    Map one(String k) => (buildSkin(name: 'x', w: 1280, h: 720, edit: [{'k': k, 'x': 0, 'y': 0, 'w': 200, 'h': 200, 'm': 'map', 'lo': 0, 'hi': 255}])['slots'] as List).single as Map;
    expect(one('needle')['max'], 255); // เข็มทับรูป = เป๊ะตามเลขในรูป
    expect(one('dial')['max'], 300); // วาดขีดเอง = ขยายให้ลงขีด
  });

  const core = "window.Dash20={};D.names=['','Blue Apex','Yellow Arc'];D.draw=function(){};";
  const apkHtml = '<html><script>x(["RaceGrid", "400", "AAA"], ["D20", "700", "QUJD"], ["D20I", "700", "REVG"])</script><style>a{font:1em D20}</style><script>$core</script><script>จบ</script></html>';
  Uint8List preset(int n, [Map<String, Object> slots = const {}]) =>
      Uint8List.fromList(utf8.encode(jsonEncode({'format': 'DidiMonitor.GaugePresets', 'pages': [{'id': n, 'name': 'Face $n', 'rendererId': n, 'slotOverrides': slots}]})));

  test('หน้าปัดชุด Didi: .json · ตัววาดใน .apk / .html · รวมกัน', () {
    final j = probeSkin(_zip({'b.json': preset(21), 'a.json': preset(2, {'0': 'water', '1': 'x;bad()', 'z': 'op'}), 'handheld.jpg': _png(9, 9)}), 'j.zip');
    expect((j.kind, j.engine), (SkinFile.dash, null)); // มีรูปติดมาด้วยก็ยังเป็นหน้าปัด
    expect(j.faces.map((f) => f.no), [2, 21]);
    expect(j.faces.first.slots, {'0': 'water'}); // ชื่อค่าแปลก ๆ ตัดทิ้ง
    expect(j.faces.first.id, 'd20-02');
    expect(probeSkin(preset(3), 'a.json').faces.single.no, 3);
    expect(() => probeSkin(Uint8List.fromList(utf8.encode('{"a":1}')), 'a.json'), throwsA(contains('.json')));
    final apk = _zip({'classes.dex': [1], 'assets/didi_monitor.html': utf8.encode(apkHtml)});
    for (final z in [apk, _zip({'Start.html': utf8.encode('<html>'), 'm.apk': apk, 'p.png': _png(9, 9)}), Uint8List.fromList(utf8.encode(apkHtml))]) {
      final p = probeSkin(z, 'x');
      expect(p.kind, SkinFile.dash);
      expect(p.faces.map((f) => f.title), ['01 Blue Apex', '02 Yellow Arc']);
      expect(dashEngineNames(p.engine!), ['', 'Blue Apex', 'Yellow Arc']);
      expect(p.engine, allOf(contains(core), contains('font-family:D20;'), contains('font-family:D20I;'), contains('REVG'), isNot(contains('RaceGrid')), isNot(contains('จบ'))));
    }
    expect(dashEngine(Uint8List.fromList(utf8.encode('<style>@font-face{font-family:Kanit;src:a}@font-face{font-family:D20R;src:b}</style><script>$core</script>'))),
        allOf(contains('font-family:D20R'), isNot(contains('Kanit'))));
    expect(probeSkin(_zip({'a.json': preset(1), 'm.apk': apk}), 'x').faces.single.name, 'Face 1');
    // หน้าพรีวิว (.html) เปิดหน้าเลือกหน้าปัดของตัวเองต่อท้าย → ต้องตัดทิ้ง ไม่งั้นเบียดหน้าปัดออกนอกจอ
    final pv = dashEngine(Uint8List.fromList(utf8.encode('<script>$core\nwindow.Dash20.install({native:false,blocked:()=>false,read:()=>({mode:"DEMO",values:{}})});\n</script>')))!;
    expect(pv, allOf(contains(core), isNot(contains('Dash20.install(')), contains('body>*:not(#c){display:none!important}'), contains('window.D20=')));
    expect(dashFix(pv), pv);
    // ไฟล์ที่แอปรุ่นก่อนเก็บไว้ (ตัวขับเก่า) → ได้ตัวขับใหม่ ส่วนตัววาดเหมือนเดิม
    expect(dashFix('${pv.substring(0, pv.lastIndexOf('<script>'))}<script>(function(){เก่า})();</script></body></html>'), pv);
    expect('</script>'.allMatches(pv).length, 3); // ตัดเฉพาะคำสั่งนั้น
  });

  testWidgets('หน้าปัดชุด Didi: ยังไม่มีตัววาด → ใช้ตัววาดที่นำเข้า → เลือกแบบ → เป็นหน้าเกจ', (t) async {
    final dir = Directory.systemTemp.createTempSync('skd');
    addTearDown(() => dir.deleteSync(recursive: true));
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (c) async => dir.path);
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    final hub = DataHub(s);
    late SkinImport r;
    await t.runAsync(() async {
      final f = File('${dir.path}/a.zip')..writeAsBytesSync(_zip({'a.json': preset(2, {'0': 'water', '1': 'op'}), 'b.json': preset(9)}));
      expect((await SkinStore.importAny(f.path, s)).names, isEmpty);
      final e = File('${dir.path}/m.html')..writeAsStringSync(apkHtml);
      expect((await SkinStore.importAny(e.path, s)).names, ['', 'Blue Apex', 'Yellow Arc']);
      // ไฟล์ที่แอป 1.2.4 เก็บไว้ (ยังไม่แก้) → แก้ให้เองตอนเปิด ไม่ต้องนำเข้าใหม่
      final old = File('${dir.path}/dash20.html');
      old.writeAsStringSync(old.readAsStringSync().replaceAll(RegExp(r'/\*d20fix1\*/.*?(?=</style>)'), ''));
      SkinStore.forgetEngine();
      expect((await SkinStore.dashEngineFile())!.readAsStringSync(), contains('#c{position:fixed'));
      r = await SkinStore.importAny(f.path, s);
      expect(r.names.length, 3); // ครั้งต่อไปไม่ต้องเลือกไฟล์ตัววาดอีก
      expect(await SkinStore.addFace(r.faces.first, s), 'd20-02');
      expect((await SkinStore.load('d20-02')).json['kind'], 'dash20');
    });
    expect(s.allPages.last.$1, 'skin:d20-02');
    expect(s.skinEditable('d20-02'), isFalse);
    // ช่องที่กดค้างเลือกค่าเอง
    s.setPageSlot('skin:d20-02', 1, 'm:CVT TEMP');
    final c = dash20Slots({'0': 'water', '1': 'op'}, s, 'skin:d20-02');
    expect(c.slots, {'0': 'water', '1': 'u1'});
    expect(c.fix, isEmpty);
    s.setPageSlot('skin:d20-02', 21, 'm:LOAD'); // ค่าที่ตัววาดเขียนตายตัว (ความเร็ว)
    final c2 = dash20Slots({'0': 'water'}, s, 'skin:d20-02');
    expect(c2.fix, {'speed': 'u21'});
    expect((c2.slots['21'], c2.src['u21']!.name), (null, 'LOAD'));
    expect((c.vars['u1']![0], c.src['u1']!.name), ('CVT TEMP', 'CVT TEMP'));
    t.view.physicalSize = const Size(1024, 600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SkinPage(id: 'd20-02', hub: hub))));
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(Dash20View), findsOneWidget);
    expect(t.takeException(), isNull);
    // หน้าเลือกแบบ
    List<DashFace>? got;
    await t.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: Builder(
            builder: (c) => TextButton(
                onPressed: () async => got = await Navigator.of(c).push(MaterialPageRoute(builder: (_) => DashFacePicker(faces: [for (var i = 1; i <= 20; i++) DashFace(i, 'Face $i')], have: const {'d20-02'}, note: 'x'))),
                child: const Text('go')))));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('02 Face 2 · มีแล้ว'), findsOneWidget);
    await t.tap(find.text('05 Face 5'));
    await t.tap(find.text('03 Face 3'));
    await t.pumpAndSettle();
    await t.tap(find.text('ใช้ 2 แบบ'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(got!.map((f) => f.no), [3, 5]);
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('ไฟล์ตัวอย่างที่แจกคู่กับข้อกำหนด: นำเข้าแล้ววาดครบ', (t) async {
    final dir = Directory.systemTemp.createTempSync('sks');
    addTearDown(() => dir.deleteSync(recursive: true));
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (c) async => dir.path);
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    final hub = DataHub(s);
    await t.runAsync(() async {
      final r = await SkinStore.importAny('test/data/skin_sample.zip', s);
      expect(r.name, 'Sample Blue');
      await SkinStore.load(r.id);
    });
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    hub.data
      ..rpm = 4250
      ..ect = 88
      ..supportedPids.addAll({0x0C, 0x05});
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SkinPage(id: 'sample-blue', hub: hub))));
    for (var i = 0; i < 12; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.takeException(), isNull);
    for (final x in ['COOLANT', 'THROTTLE', '°C', 'km/h', '88']) {
      expect(find.text(x), findsWidgets, reason: x);
    }
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });

  testWidgets('นำเข้ารูป → วางเกจ → ลาก → เปลี่ยนค่า → บันทึก → ใช้เป็นหน้าเกจ', (t) async {
    final dir = Directory.systemTemp.createTempSync('ski');
    addTearDown(() => dir.deleteSync(recursive: true));
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (c) async => dir.path);
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    final hub = DataHub(s);
    t.view.physicalSize = const Size(1024, 600); // จอ 7-9 นิ้วส่วนใหญ่
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    late String id;
    await t.runAsync(() async {
      final f = File('${dir.path}/หน้าปัด.png')..writeAsBytesSync(_png(400, 200));
      final r = await SkinStore.importAny(f.path, s);
      expect(r.pics.single.$1, 'หน้าปัด');
      id = await SkinStore.fromPicture(r.pics.single.$1, r.pics.single.$2, s);
      final b = await SkinStore.fromPicture('หน้าปัด', r.pics.single.$2, s);
      expect(b, isNot(id)); // ชื่อซ้ำไม่ทับกัน
      await SkinStore.delete(b, s);
      expect((await SkinStore.load(id)).h, 640); // สัดส่วนตามรูป
      // ธีม Torque ชื่อเดียวกับสกินอื่น ไม่ทับของเดิม · นำเข้าซ้ำ = ทับตัวเอง
      s.addSkin('my-theme', 'ของเดิม');
      Directory('${dir.path}/skins/my-theme').createSync(recursive: true);
      final z = File('${dir.path}/t.zip')..writeAsBytesSync(_zip(theme));
      expect((await SkinStore.importAny(z.path, s)).id, 'my-theme-2');
    });
    expect(s.skinEditable(id), isTrue);
    Future<void> run([int n = 6]) async {
      for (var i = 0; i < n; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: const Scaffold(body: Text('หน้าก่อน'))));
    t.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => SkinEditPage(id: id, hub: hub)));
    await run(12);
    for (final (_, name, _, _) in kSkinKinds) {
      await t.tap(find.widgetWithText(ActionChip, name));
      await run(2);
      expect(t.takeException(), isNull, reason: name);
      // แผงของชิ้นนี้เลื่อนดูได้ครบ ไม่ล้น
      await t.drag(find.byType(ListView), const Offset(0, -900));
      await run(2);
      expect(t.takeException(), isNull, reason: '$name แผง');
      await t.drag(find.byType(ListView), const Offset(0, 1500));
      await run(2);
      await t.tap(find.byIcon(Icons.check));
      await run(2);
    }
    // ลากชิ้นสุดท้ายไปมุม แล้วขยาย
    final last = find.byKey(const ValueKey('el6'));
    final p0 = t.getTopLeft(last);
    await t.drag(last, const Offset(170, 90));
    await run(2);
    expect(t.getTopLeft(last).dx, greaterThan(p0.dx + 90));
    final w0 = t.getSize(last).width;
    await t.drag(find.byKey(const ValueKey('resize')), const Offset(-60, -40));
    await run(2);
    expect(t.getSize(last).width, lessThan(w0 - 20));
    await t.tap(find.byIcon(Icons.undo)); // ย้อน = ขนาดเดิม
    await run(2);
    expect(t.getSize(last).width, closeTo(w0, 1));
    // เปลี่ยนค่าของตัวเลขชิ้นแรก
    await t.tap(find.byIcon(Icons.check));
    await run(2);
    await t.tapAt(t.getTopLeft(find.byKey(const ValueKey('el0'))) + const Offset(4, 4));
    await run(2);
    await t.tap(find.byIcon(Icons.speed).first);
    await run(5);
    await t.tap(find.widgetWithText(ChoiceChip, 'AFR'));
    await run(8);
    expect(find.text('ค่า: AFR'), findsOneWidget);
    await t.tap(find.text('บันทึก'));
    await run(12);
    expect(t.takeException(), isNull);
    expect(find.text('หน้าก่อน'), findsOneWidget); // บันทึกแล้วกลับ
    await t.pumpWidget(const SizedBox());

    hub.data
      ..rpm = 4250
      ..supportedPids.addAll({0x0C});
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SkinPage(id: id, hub: hub))));
    await run(16);
    expect(t.takeException(), isNull);
    late Map<String, dynamic> j;
    await t.runAsync(() async => j = (await SkinStore.load(id)).json);
    expect(j['edit'], hasLength(7));
    expect((j['edit'] as List).first['m'], 'afr');
    expect(find.text('AFR'), findsOneWidget);
    expect(find.text('DIDIS'), findsOneWidget);
    _say('SKINJSON ${jsonEncode(j)}');
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });
}
