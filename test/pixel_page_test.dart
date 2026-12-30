// หน้าตัวละครพิกเซล: ตำแหน่งช่องตรงกับหน้าเว็บ · ค่าที่ส่ง · กดค้างเปลี่ยนค่า · เมนู
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/data/hub.dart';
import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/dash_slots.dart';
import 'package:didissnap/ui/live.dart';
import 'package:didissnap/ui/pixel_page.dart';

const _js = '[[440,[[232,187,64,52],[300,187,64,52],[368,187,66,52],[232,243,202,52],[232,55,135,128],[371,55,63,128],[6,5,428,46]]],[512,[[232,187,88,52],[324,187,88,52],[416,187,90,52],[232,243,274,52],[232,55,184,128],[420,55,86,128],[6,5,500,46]]],[533,[[232,187,95,52],[331,187,95,52],[430,187,97,52],[232,243,295,52],[232,55,199,128],[435,55,92,128],[6,5,521,46]]],[760,[[232,187,171,52],[407,187,171,52],[582,187,172,52],[232,243,522,52],[232,55,408,128],[644,55,110,128],[6,5,748,46]]]]'; // จาก slots() ใน engine.js

void main() {
  test('ช่องตรงกับหน้าเว็บ', () {
    for (final e in jsonDecode(_js) as List) {
      final r = pixelSlots((e[0] as num).toDouble());
      for (var i = 0; i < 7; i++) {
        final q = (e[1][i] as List).cast<num>();
        expect(r[i], Rect.fromLTWH(q[0].toDouble(), q[1].toDouble(), q[2].toDouble(), q[3].toDouble()), reason: 'w=${e[0]} ช่อง $i');
      }
    }
  });

  testWidgets('ค่าที่ส่ง + กดค้างหาช่องเจอ + เปลี่ยนค่า', (t) async {
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    final hub = DataHub(s);
    DashSlots.hub = hub;
    expect(pixelDefaultsOk(s), isTrue);
    hub.data
      ..rpm = 4000
      ..speed = 88
      ..ect = 91
      ..volt = 14.1;
    final f = Frame(s: s, link: LinkState.connected, time: 1, rpm: 4000, speed: 88, gear: '3', ect: 91, volt: 14.1);
    const z = Size(1024, 600);
    List<dynamic> v() => (jsonDecode(jsonEncode(pixelLive(hub, f, z)))['v'] as List);
    var a = v();
    expect(a[0]['t'], '91');
    expect(a[1]['t'], '-');
    expect(a[2]['t'], '14.1');
    expect(a[4]['t'], '88');
    expect(a[5]['t'], '3');
    expect(a[6]['l'], 'TACHOMETER');
    expect(a[6]['f'], closeTo(4000 / ((s.maxRpm / 1000).ceil() * 1000), 1e-6));
    expect(DashSlots.hit('pixel', const Offset(620, 200)), 4);
    expect(DashSlots.hit('pixel', const Offset(500, 40)), 6);
    expect(DashSlots.hit('pixel', const Offset(520, 430)), 0);
    expect(DashSlots.hit('pixel', const Offset(200, 350)), kPixelCharSlot);
    s.setPageSlot('pixel', 4, 'm:VOLT');
    s.setPageSlot('pixel', 6, 'm:COOLANT');
    a = v();
    expect(a[4]['t'], '14.1');
    expect(a[6]['t'], '91');
    expect(a[6]['lo'], isNot(''));
    await t.pumpWidget(MaterialApp(home: PixelPage(hub: hub)));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), isNull);
    await t.pumpWidget(MaterialApp(home: PixelSetupPage(hub: hub)));
    await t.pump(const Duration(milliseconds: 500));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 26));
  });

  testWidgets('หน้าอยู่ในรายการเมื่อเปิดหน้าเกจอนิเมะ', (t) async {
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    expect(s.allPages.any((p) => p.$1 == 'pixel'), isFalse);
    s.svcAnimeOn = true;
    expect(s.allPages.any((p) => p.$1 == 'pixel'), isTrue);
  });
}
