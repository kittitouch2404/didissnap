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

import 'package:didissnap/data/hub.dart';
import 'package:didissnap/data/skin.dart';
import 'package:didissnap/data/skin_build.dart';
import 'package:didissnap/settings.dart';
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
