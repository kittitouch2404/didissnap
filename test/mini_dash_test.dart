// หน้าปัดย่อ (แบ่งจอ): ค่าสด = ปกติ · หน้าหลักหยุดส่ง = บอกว่าค่าหยุด ไม่โชว์เหมือนเป็นค่าสด
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:didissnap/ui/mini_dash.dart';

void main() {
  testWidgets('ค่าสด → ค่าหยุด → แตะเปิดใหม่ → กลับมาสด', (t) async {
    var old = false;
    final calls = <String>[];
    final j = jsonEncode({
      'c': 2, 'st': 0,
      'g': {'t': '900', 'u': 'rpm', 'f': .1, 'rf': .9, 'lo': 0, 'hi': 8000, 'red': 7000},
      'b': {'t': '42', 'u': 'km/h'},
      'tl': [for (var i = 0; i < 4; i++) {'l': 'L$i', 't': '8$i', 'u': ''}],
    });
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('didissnap/mini'), (c) async {
      if (c.method != 'get') calls.add(c.method);
      return c.method == 'get' ? (old ? '!$j' : j) : true;
    });
    for (final size in const [Size(640, 720), Size(1280, 360)]) {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> run() async {
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 60));
        }
      }

      calls.clear();
      old = false;
      await t.pumpWidget(const MiniDashApp());
      await run();
      expect(find.text('Superlink'), findsOneWidget);
      expect(find.textContaining('ค่าหยุดอัปเดต'), findsNothing);
      old = true;
      await run();
      expect(find.text('Superlink'), findsNothing);
      expect(find.textContaining('แตะเพื่อเปิด'), findsOneWidget);
      await t.tapAt(size.center(Offset.zero));
      expect(calls, ['main']);
      old = false;
      await run();
      expect(find.text('Superlink'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });
}
