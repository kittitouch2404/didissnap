// หน้ารถ 3D ที่ผู้ใช้นำเข้า: แกะไฟล์ · แทรกตัวเชื่อม · แปลงหน่วย · รายการหน้า
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/data/drive_pack.dart';
import 'package:didissnap/data/hub.dart';
import 'package:didissnap/data/native.dart';
import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/drive3d_page.dart';
import 'package:didissnap/ui/launcher_home.dart';
import 'package:didissnap/ui/live.dart';

const _html = '<!doctype html><head><title>ก</title></head><body><canvas id="roadGL"></canvas><script>window.fromAndroid=1</script></body>';

Uint8List _zip(Map<String, String> m) {
  final a = Archive();
  m.forEach((k, v) {
    final b = utf8.encode(v);
    a.addFile(ArchiveFile(k, b.length, b));
  });
  return Uint8List.fromList(ZipEncoder().encode(a)!);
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

  test('แกะ apk แล้วแทรกตัวเชื่อมก่อนปิด head', () async {
    final raw = _zip({'AndroidManifest.xml': 'x', 'assets/small.html': '<html>', 'assets/didi_monitor.html': _html});
    final out = utf8.decode([for (final p in drivePackHtml(raw)) ...p]);
    expect(out, _html.replaceFirst('</head>', '$kDriveShim</head>'));
    expect(() => drivePackHtml(_zip({'a.html': '<head></head>'})), throwsA(isA<DrivePackError>()));
    expect(() => drivePackHtml(_zip({'classes.dex': 'x'})), throwsA(isA<DrivePackError>()));
    expect(() => drivePackHtml(Uint8List.fromList([1, 2, 3, 4, 5])), throwsA(isA<DrivePackError>()));
    expect(() => drivePackHtml(Uint8List.fromList([0x50, 0x4B, 3, 4, 9, 9, 9, 9])), throwsA(isA<DrivePackError>()));
    // zip แจก: พรีวิว .html ใหญ่กว่า + .apk ซ้อนข้างใน → ต้องได้หน้าใน .apk
    final nest = Archive()
      ..addFile(ArchiveFile('Preview.html', 9000, utf8.encode('<head></head>${'x' * 8987}')))
      ..addFile(ArchiveFile('อ่าน.txt', 1, [65]))
      ..addFile(ArchiveFile('DidiMonitor_v1.12.0.apk', raw.length, raw));
    expect(utf8.decode([for (final p in drivePackHtml(Uint8List.fromList(ZipEncoder().encode(nest)!))) ...p]), out);
    expect(() => drivePackHtml(_zip({'a.apk': 'ไม่ใช่ apk'})), throwsA(isA<DrivePackError>()));
    // ไฟล์จริง (เฉพาะเครื่องที่มี): --dart-define=DRIVE_REAL=<zip>
    const real = String.fromEnvironment('DRIVE_REAL');
    if (real.isNotEmpty) expect(drivePackHtml(File(real).readAsBytesSync()).last.length, greaterThan(50 << 20));
    final d = Directory.systemTemp.createTempSync('dp');
    File('${d.path}/a.apk').writeAsBytesSync(raw);
    await importDrivePack('${d.path}/a.apk', '${d.path}/o.html');
    expect(File('${d.path}/o.html').readAsStringSync(), out);
    d.deleteSync(recursive: true);
  });

  testWidgets('ค่า + หน้า', (t) async {
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    expect(s.allPages.any((p) => p.$1 == 'drive3d'), isFalse);
    s.drivePack = '/ไม่มี/x.html';
    expect(s.allPages.any((p) => p.$1 == 'drive3d'), isFalse); // ยังไม่เปิดในโหมดเซอร์วิส
    s.svcDrive3dOn = true;
    expect(s.allPages.any((p) => p.$1 == 'drive3d'), isTrue);
    final hub = DataHub(s);
    final f = Frame(s: s, link: LinkState.connected, time: 1, rpm: 3000, speed: 50, gear: '3', ect: 90, maf: 10, map: 151.3);
    final v = driveValues(hub, f);
    expect(v['maf'], 36);
    expect(v['boost'], closeTo(.5, 1e-9));
    expect(v['gear'], 3);
    expect(v.containsKey('oilTemp'), isFalse);
    expect(v.containsKey('left'), isFalse);
    expect(driveValues(hub, Frame(s: s, link: LinkState.connected, time: 1, rpm: 800, speed: 0, gear: 'N')).containsKey('gear'), isFalse);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Drive3dPage(hub: hub))));
    await t.pump(const Duration(milliseconds: 200));
    expect(t.takeException(), isNull);
    removeDrivePack(s);
    expect(s.drivePack, '');
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 50));
  });

  testWidgets('ธีมหน้าหลัก รถ 3D', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(Native.m, (c) async => null);
    SharedPreferences.setMockInitialValues({'boot': false});
    final s = await AppSettings.load();
    final hub = DataHub(s);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 720);
    await t.binding.setSurfaceSize(const Size(1280, 720));
    Future<void> show() async {
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: LauncherHome(settings: s, hub: hub)));
      await t.pump(const Duration(milliseconds: 200));
    }

    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    // ยังไม่เปิดในโหมดเซอร์วิส / ยังไม่นำเข้า = ธีมเดิม แม้ค่าธีม 3D ค้างอยู่
    s.lnTheme3d = true;
    await show();
    expect(find.byType(Drive3dPage), findsNothing);
    s.svcDrive3dOn = true;
    await show();
    expect(find.byType(Drive3dPage), findsNothing);
    s.lnTheme3d = false;
    s.drivePack = '/ไม่มี/x.html';
    await show();
    expect(find.byType(Drive3dPage), findsNothing);
    Future<void> pick(String name) async {
      final c = find.widgetWithText(ChoiceChip, name);
      await t.ensureVisible(c);
      await settle();
      await t.tap(c);
      await settle();
    }

    // เลือกจากธีมหน้าปัด
    await t.tap(find.byIcon(Icons.wallpaper_outlined));
    await settle();
    await pick('รถ 3D');
    expect(s.lnTheme3d, isTrue);
    expect(find.byType(Drive3dPage), findsOneWidget);
    await pick('Showcase');
    expect(s.lnTheme3d, isFalse);
    expect(s.lnTheme, 4);
    expect(find.byType(Drive3dPage), findsNothing);
    s.lnTheme3d = true;
    await show();
    expect(find.byType(Drive3dPage), findsOneWidget);
    lnCovered.value = true; // หน้าปัดทับ → ถอดหน้า 3D
    await settle();
    expect(find.byType(Drive3dPage), findsNothing);
    lnCovered.value = false;
    await settle();
    expect(find.byType(Drive3dPage), findsOneWidget);
    // เปิดไม่ขึ้น (ไม่มีไฟล์) ต้องมีปุ่มออก
    await t.tap(find.text('เปลี่ยนธีม'));
    await settle();
    await pick('Cockpit');
    expect(find.byType(Drive3dPage), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 50));
  });
}
