// หน้าเปิด Didi Launcher: ค่าเริ่ม = โลโก้ DIDIS · คนที่ตั้งโลโก้ของฉันไว้แล้วคงแบบเดิม · เล่นวิดีโอไม่ได้ก็ไม่ค้าง
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/boot_video.dart';
import 'package:didissnap/ui/custom_logo.dart';

Future<AppSettings> _s(Map<String, Object> m) {
  SharedPreferences.setMockInitialValues(m);
  return AppSettings.load();
}

void main() {
  test('ค่าเริ่มของหน้าเปิด', () async {
    expect((await _s({})).bootMode, 3);
    expect((await _s({'myLogoOn': true, 'myLogoPath': '/x.gif'})).bootMode, 2);
    expect((await _s({'bootMode': 0})).bootMode, 0);
    expect((await _s({'bootMode': 1})).bootMode, 1);
  });

  testWidgets('โลโก้ DIDIS: เล่นวิดีโอไม่ได้ → ภาพนิ่ง → หน้าหลัก', (t) async {
    final s = await _s({});
    await t.pumpWidget(MaterialApp(home: BootVideoPage(settings: s, logo: true, next: () => const Text('home'))));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('home'), findsNothing);
    await t.pump(const Duration(milliseconds: 1600));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('home'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('โลโก้ DIDIS: แตะ = ข้าม', (t) async {
    final s = await _s({});
    await t.pumpWidget(MaterialApp(home: BootVideoPage(settings: s, logo: true, next: () => const Text('home'))));
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(find.byType(BootVideoPage));
    await t.pump(const Duration(milliseconds: 350));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('home'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('โลโก้ของฉันอย่างเดียว: แสดงตามเวลาที่ตั้ง แล้วเข้าหน้าหลัก', (t) async {
    final f = File('assets/logo_didis.png');
    final s = await _s({'bootMode': 4, 'myLogoOn': true, 'myLogoPath': f.path, 'myLogoSec': 2});
    expect(CustomLogoPage.has(s), isTrue);
    await t.pumpWidget(MaterialApp(home: CustomLogoPage(settings: s, next: () => const Text('home'))));
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('home'), findsNothing);
    await t.pump(const Duration(milliseconds: 900));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('home'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
