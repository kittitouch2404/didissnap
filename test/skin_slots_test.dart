// หน้าสกิน: นำเข้า .zip → กดค้างที่ช่อง → เลือกค่า → ชื่อ / หน่วย / สเกล / ค่า เปลี่ยนตาม
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/data/hub.dart';
import 'package:didissnap/data/services.dart';
import 'package:didissnap/data/skin.dart';
import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/lap_dash.dart' show pickDashValue;
import 'package:didissnap/ui/skin_page.dart';
import 'package:didissnap/ui/skin_slots.dart';

File _zip(Directory d, String name, Map<String, String> files) {
  final a = Archive();
  files.forEach((k, v) {
    final b = utf8.encode(v);
    a.addFile(ArchiveFile(k, b.length, b));
  });
  return File('${d.path}/$name')..writeAsBytesSync(ZipEncoder().encode(a)!);
}

void main() {
  test('niceScale: ลงตัวทุกค่าในแอป และครอบช่วงเดิม', () {
    expect(niceScale(0, 8000), (0.0, 8000.0, 1000.0));
    expect(niceScale(40, 130), (40.0, 130.0, 10.0));
    for (final m in kGMetrics) {
      final (a, b, st) = niceScale(m.lo, m.hi);
      final n = (b - a) / st;
      expect((n - n.round()).abs() < 1e-6 && n >= 4 && n <= 10.0001, isTrue, reason: '${m.name} $a $b $st');
      expect(a <= m.lo + 1e-6 && b >= m.hi - 1e-6, isTrue, reason: m.name);
    }
  });

  test('ชื่อยาวตัด 2 บรรทัด', () {
    expect(skinLabelLines('ECU FUEL PRESS', 2), 'ECU FUEL\nPRESS');
    expect(skinLabelLines('COOLANT', 2), 'COOLANT');
    expect(skinLabelLines('WATER TEMP', 1), 'WATER TEMP');
  });

  testWidgets('กดค้างเปลี่ยนค่าในสกิน', (t) async {
    final dir = Directory.systemTemp.createTempSync('skin');
    addTearDown(() => dir.deleteSync(recursive: true));
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (c) async => dir.path);
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    final hub = DataHub(s);
    Map<String, dynamic> box(String type, int n, double x) =>
        {'type': type, 'slot': n, 'x': x, 'y': 100, 'w': 300, 'h': 300, 'a0': -180, 'a1': 90, 'size': type == 'scale' ? 0.1 : 30, 'align': 'center', 'color': '#ffffff'};
    final skin = {
      'format': 'didissnap-skin', 'version': 1, 'name': 'Slot Test', 'w': 1280, 'h': 720,
      'slots': [
        {'x': 100, 'y': 100, 'w': 300, 'h': 300, 'metric': 'map', 'label': 'MAP', 'unit': 'kPa', 'min': 0, 'max': 300, 'major': 50, 'sub': 10, 'dec': 0},
        {'x': 700, 'y': 100, 'w': 300, 'h': 300, 'metric': 'ect', 'label': 'WATER TEMP', 'unit': '°C', 'min': 0, 'max': 120, 'major': 20, 'dec': 0},
      ],
      'items': [
        for (var i = 0; i < 2; i++)
          for (final k in ['scale', 'label', 'unit', 'value', 'needle', 'arc']) box(k, i, i == 0 ? 100 : 700),
      ],
    };
    await t.runAsync(() async {
      // ธีม Torque: บอกว่าคนละแบบ
      final tq = _zip(dir, 'tq.zip', {'properties.txt': 'x=1', 'dial_background.png': 'x'});
      await expectLater(SkinStore.importZip(tq.path, s), throwsA(contains('Torque')));
      expect(await SkinStore.importZip(_zip(dir, 'a.zip', {'skin.json': jsonEncode(skin)}).path, s), 'Slot Test');
      await SkinStore.load('slot-test');
    });
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    hub.data
      ..map = 98
      ..ect = 88
      ..rpm = 4250
      ..supportedPids.addAll({0x0C, 0x05, 0x0B});
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SkinPage(id: 'slot-test', hub: hub))));
    Future<void> run([int n = 12]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300))); // โหลดไฟล์สกินจริง
    await run();
    expect(t.takeException(), isNull);
    expect(find.text('MAP'), findsOneWidget);
    expect(find.text('WATER TEMP'), findsOneWidget);
    expect(find.text('98'), findsOneWidget);
    expect(find.text('88'), findsOneWidget);

    // ช่องแรก → RPM
    await t.longPressAt(const Offset(250, 250));
    await run(6);
    expect(find.text('Best Time · เวลารอบดีสุด'), findsNothing);
    await t.ensureVisible(find.widgetWithText(ChoiceChip, 'RPM'));
    await t.tap(find.widgetWithText(ChoiceChip, 'RPM'));
    await run(20);
    expect(t.takeException(), isNull);
    expect(s.pageSlot('skin:slot-test', 0), 'm:RPM');
    expect(find.text('RPM\nx1000'), findsOneWidget);
    expect(find.text('MAP'), findsNothing);
    expect(find.text('4250'), findsOneWidget);
    expect(find.text('WATER TEMP'), findsOneWidget); // อีกช่องไม่เปลี่ยน

    // นำเข้าสกินเดิมซ้ำ = ค่าที่เลือกไว้ยังอยู่ · กดค่าเดิมของหน้า = กลับ
    await t.longPressAt(const Offset(250, 250));
    await run(6);
    await t.tap(find.byType(ActionChip).first);
    await run();
    expect(s.pageSlot('skin:slot-test', 0), '');
    expect(find.text('MAP'), findsOneWidget);
    expect(find.text('98'), findsOneWidget);

    // กดค้างนอกช่อง = ไม่มีอะไรขึ้น
    await t.longPressAt(const Offset(640, 650));
    await run(6);
    expect(find.byType(ChoiceChip), findsNothing);

    // ทุกค่าในแอป วาดได้ ไม่พัง
    for (final m in kGMetrics) {
      s.setPageSlot('skin:slot-test', 1, 'm:${m.name}');
      await run(2);
      expect(t.takeException(), isNull, reason: m.name);
    }
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });

  testWidgets('หน้าเกจที่มากับแอป: ลงเอง · ลบแล้วไม่กลับมา · ใส่คืนได้ · ไฟล์หายแตกใหม่ได้', (t) async {
    final dir = Directory.systemTemp.createTempSync('skinb');
    addTearDown(() => dir.deleteSync(recursive: true));
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (c) async => dir.path);
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    bool has(String id) => s.allPages.any((p) => p.$1 == 'skin:$id');
    await t.runAsync(() async {
      expect(await SkinStore.installBuiltin(s), 2);
      expect(s.skins.map((e) => e.$1), SkinStore.builtin); // id ในไฟล์ตรงกับชื่อไฟล์
      expect(SkinStore.builtin.every(has), isTrue);
      expect(await SkinStore.installBuiltin(s), 0);
      await SkinStore.delete('didislivedata', s);
      expect(await SkinStore.installBuiltin(s), 0);
      expect(has('didislivedata'), isFalse);
      // แอปรุ่นใหม่แก้ไฟล์: ทับเฉพาะตัวที่ยังใช้ · หน้าที่ซ่อนไว้ยังซ่อน
      s.builtinSkinRev = SkinStore.builtinRev; // เคยลงแล้ว
      expect(has('didislivedata'), isFalse);
      expect(await SkinStore.installBuiltin(s, restore: true), 2);
      expect(has('didislivedata'), isTrue);
      // กู้คืนการตั้งค่าในเครื่องใหม่: ไฟล์ไม่มี
      Directory('${dir.path}/skins').deleteSync(recursive: true);
      for (final id in SkinStore.builtin) {
        SkinStore.forget(id);
        final d = await SkinStore.load(id);
        expect(d.slots.length, 6);
        expect(identical(await SkinStore.load(id), d), isTrue); // จำไว้แล้ว ไม่โหลดซ้ำ
      }
    });
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final hub = DataHub(s);
    hub.data
      ..rpm = 4250
      ..map = 98
      ..supportedPids.addAll({0x0C, 0x0B});
    for (final id in SkinStore.builtin) {
      await t.pumpWidget(MaterialApp(home: Scaffold(body: SkinPage(key: ValueKey(id), id: id, hub: hub))));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(t.takeException(), isNull, reason: id);
      debugPrint('$id: ${t.widgetList<Text>(find.byType(Text)).map((e) => e.data).toList()}');
      expect(find.text('4250'), findsOneWidget, reason: id);
      expect(find.text('THROTTLE'), findsOneWidget, reason: id);
    }
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });

  testWidgets('ตัวเลือกปกติยังมีหมวดเวลารอบ', (t) async {
    SharedPreferences.setMockInitialValues({});
    final hub = DataHub(await AppSettings.load());
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(onPressed: () => pickDashValue(c, hub, ''), child: const Text('go')))));
    await t.tap(find.text('go'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('เวลารอบ'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });
}
