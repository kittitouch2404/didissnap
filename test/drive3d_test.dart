// หน้ารถ 3D ที่ผู้ใช้นำเข้า: แกะไฟล์ · แทรกตัวเชื่อม · แปลงหน่วย · รายการหน้า
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/data/drive_pack.dart';
import 'package:didissnap/data/hub.dart';
import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/drive3d_page.dart';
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
  test('แกะ apk แล้วแทรกตัวเชื่อมก่อนปิด head', () async {
    final raw = _zip({'AndroidManifest.xml': 'x', 'assets/small.html': '<html>', 'assets/didi_monitor.html': _html});
    final out = utf8.decode([for (final p in drivePackHtml(raw)) ...p]);
    expect(out, _html.replaceFirst('</head>', '$kDriveShim</head>'));
    expect(() => drivePackHtml(_zip({'a.html': '<head></head>'})), throwsA(isA<DrivePackError>()));
    expect(() => drivePackHtml(_zip({'classes.dex': 'x'})), throwsA(isA<DrivePackError>()));
    expect(() => drivePackHtml(Uint8List.fromList([1, 2, 3, 4, 5])), throwsA(isA<DrivePackError>()));
    expect(() => drivePackHtml(Uint8List.fromList([0x50, 0x4B, 3, 4, 9, 9, 9, 9])), throwsA(isA<DrivePackError>()));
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
}
