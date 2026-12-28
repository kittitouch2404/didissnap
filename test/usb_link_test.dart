// ช่องทาง "สาย USB" บนแอนดรอยด์: กดเลือกแล้วต้องใช้สายจริง (เคยถูกอ่านกลับเป็น BLE) + Superlink จำลอง
// รัน: flutter test --dart-define=TEST_ANDROID=true --dart-define=LAUNCHER=true test/usb_link_test.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/data/c3_link.dart';
import 'package:didissnap/data/hub.dart';
import 'package:didissnap/data/native.dart';
import 'package:didissnap/platform_info.dart';
import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/settings_page.dart' show ConnectionTab;

const _usb = EventChannel('didissnap/usb');

Future<AppSettings> _settings(Map<String, Object> v) async {
  SharedPreferences.setMockInitialValues(v);
  return AppSettings.load();
}

Uint8List _authSt() {
  final b = Uint8List(97 + 16);
  ByteData.sublistView(b).setUint32(0, 0x31444944, Endian.little);
  b[4] = 17;
  b[5] = 1; // DN_AUTHR_OK
  b.setAll(8, latin1.encode('Superlink-T'));
  b.setAll(97, latin1.encode('2026.12.25'));
  return b;
}

/// ค่ารถ (DN_GW) เลขลำดับ [seq] · ต่อรถแล้ว CAN 500k 29bit
Uint8List _gw(int seq) {
  final b = Uint8List(80);
  final d = ByteData.sublistView(b);
  d.setUint32(0, 0x31444944, Endian.little);
  b[4] = 4;
  b[5] = 2;
  b[6] = 7;
  d.setUint16(8, seq, Endian.little);
  d.setUint16(10, 250, Endian.little);
  return b;
}

/// ฝั่ง Android + กล่องจำลอง: ตอบเฉพาะคำขอยืนยันตัว (DN_AUTH) — ping (18) อย่างเดียวไม่ตอบ เหมือนเฟิร์มแวร์จริง
class _Box {
  _Box(this.mm, {this.answer = true, this.first = 'connected'}) {
    mm.setMockStreamHandler(_usb, MockStreamHandler.inline(onListen: (_, s) {
      sink = s;
    }, onCancel: (_) {
      sink = null;
    }));
    mm.setMockMethodCallHandler(Native.m, (c) async {
      calls.add(c.method);
      if (c.method == 'usbStart') {
        Timer(const Duration(milliseconds: 50), () => sink?.success(first));
        return true;
      }
      if (c.method == 'usbCurrent') return 'ESP32-C3 (303A:1001)';
      if (c.method == 'usbWrite') {
        final line = latin1.decode((c.arguments as Map)['b'] as Uint8List).trim();
        final p = base64.decode(line.substring(1));
        types.add(p[4]);
        if (answer && p[4] == 16) {
          final out = latin1.encode('[log] x\n~${base64.encode(_authSt())}\n');
          sink?.success(Uint8List.fromList(out.sublist(0, 30))); // มาเป็นท่อน
          sink?.success(Uint8List.fromList(out.sublist(30)));
        }
        return true;
      }
      return null;
    });
  }
  final TestDefaultBinaryMessenger mm;
  bool answer;
  final String first;
  MockStreamHandlerEventSink? sink;
  final calls = <String>[];
  void send(Uint8List p) => sink?.success(Uint8List.fromList(latin1.encode('~${base64.encode(p)}\n')));
  final types = <int>[];
}

void main() {
  if (kDesktop) {
    test('ข้าม: ต้องรันด้วย --dart-define=TEST_ANDROID=true', () {}, skip: true);
    return;
  }
  final b = TestWidgetsFlutterBinding.ensureInitialized();

  test('ค่าที่เลือก "สาย USB" ต้องอ่านกลับเป็นสาย USB', () async {
    final s = await _settings({});
    expect(s.c3Link, 0);
    for (final v in [3, 1, 2, 0, 3]) {
      s.c3Link = v;
      expect(s.c3Link, v);
    }
    expect((await _settings({'c3Link': 3})).c3Link, 3); // เปิดแอปใหม่ยังจำ
    expect((await _settings({'c3Link': 9})).c3Link, 0);
  });

  testWidgets('กด "สาย USB" ในหน้าการเชื่อมต่อ → เปิดสายจริง ไม่กลับไป BLE', (t) async {
    final box = _Box(t.binding.defaultBinaryMessenger, first: 'usb no device');
    final s = await _settings({'source': SourceType.c3.index});
    s.source = SourceType.c3;
    final hub = DataHub(s);
    t.view.physicalSize = const Size(1280, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ConnectionTab(settings: s, hub: hub))));
    await t.pump(const Duration(milliseconds: 300));
    await t.ensureVisible(find.text('สาย USB'));
    await t.pump();
    await t.tap(find.text('สาย USB'));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(s.c3Link, 3);
    expect(t.widget<SegmentedButton<int>>(find.byWidgetPredicate((w) => w is SegmentedButton<int> && w.segments.length == 4)).selected, {3});
    expect(box.calls, contains('usbStart'));
    expect(box.calls.skip(box.calls.indexOf('usbStart')), isNot(contains('c3Start')));
    expect(hub.message, contains('ไม่เจอสาย USB'));
    await t.pumpWidget(const SizedBox());
    hub.dispose();
    await t.pump(const Duration(seconds: 20));
  });

  test('ต่อสายกับ Superlink จำลอง: ยืนยันตัวผ่านโดยไม่ต้องจับคู่', () async {
    final box = _Box(b.defaultBinaryMessenger);
    final s = await _settings({'c3Link': 3, 'source': SourceType.c3.index});
    s.source = SourceType.c3;
    final hub = DataHub(s);
    unawaited(hub.restart());
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    expect(box.types, contains(16));
    expect(hub.c3pair.connected, isTrue);
    expect(hub.c3pair.fw, '2026.12.25');
    expect(hub.message, 'Superlink ต่อแล้ว — รอค่า');
    hub.dispose();
  });

  test('เปิดสายได้แต่ไม่ตอบ: บอกสาเหตุค้างไว้ แล้วพอกล่องพร้อมก็ต่อติดเอง', () async {
    final box = _Box(b.defaultBinaryMessenger, answer: false);
    final s = await _settings({'c3Link': 3, 'source': SourceType.c3.index});
    s.source = SourceType.c3;
    final hub = DataHub(s);
    unawaited(hub.restart());
    await Future<void>.delayed(const Duration(milliseconds: 2000));
    expect(hub.message, contains('รอ Superlink ตอบ'));
    await Future<void>.delayed(const Duration(milliseconds: 5000)); // 7 วิ
    expect(hub.message, contains('พอร์ตนี้ไม่ตอบ'));
    expect(hub.c3pair.connected, isFalse);
    box.answer = true;
    await Future<void>.delayed(const Duration(milliseconds: 4500)); // 11.5 วิ
    expect(hub.c3pair.connected, isTrue);
    expect(box.calls.where((c) => c == 'usbStart').length, 1); // ไม่ได้เริ่มใหม่ทั้งหมด
    hub.dispose();
  });

  Future<(DataHub, _Box)> open({required bool answer}) async {
    final box = _Box(b.defaultBinaryMessenger, answer: answer);
    final s = await _settings({'c3Link': 3, 'source': SourceType.c3.index});
    s.source = SourceType.c3;
    final hub = DataHub(s);
    unawaited(hub.restart());
    return (hub, box);
  }

  test('อาการในรถ: ได้ค่าทีละก้อนทุก 4 วิ และคำตอบยืนยันหาย → บอกว่าสายส่งไม่ครบ ไม่ใช่เฟิร์มแวร์เก่า', () async {
    final (hub, box) = await open(answer: false);
    final seen = <String>{};
    hub.addListener(() => seen.add(hub.message));
    for (var i = 0; i < 4; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      box.send(_gw(i));
      await Future<void>.delayed(const Duration(milliseconds: 3000));
    }
    expect(seen.any((m) => m.contains('สาย USB ส่งไม่ครบ') && m.contains('ปกติ ~30')), isTrue, reason: '$seen');
    expect(hub.c3pair.legacy, isFalse);
    expect(box.types.where((x) => x == 16).length, greaterThan(7)); // ขอยืนยันซ้ำ
    box.answer = true;
    await Future<void>.delayed(const Duration(milliseconds: 3000));
    expect(hub.c3pair.fw, '2026.12.25');
    hub.dispose();
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('สายปกติ 30 ครั้ง/วิ: ต่อค้าง ไม่กระพริบ ไม่เตือนสาย', () async {
    final (hub, box) = await open(answer: true);
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    var n = 65500; // ผ่านจุดเลขลำดับวนกลับ 0
    final tm = Timer.periodic(const Duration(milliseconds: 33), (_) => box.send(_gw(n++ & 0xFFFF)));
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    final st = <LinkState>{};
    hub.addListener(() => st.add(hub.state));
    await Future<void>.delayed(const Duration(milliseconds: 12000));
    expect(st, {LinkState.connected});
    expect(hub.message, 'Superlink · CAN 500k 29bit · 250/s');
    expect(C3AndroidUsbLink.quality, '');
    tm.cancel();
    hub.dispose();
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('สายหลุดเป็นพัก ๆ: บอกทันที นับครั้ง และเปิดพอร์ตใหม่รอบเดียวต่อการหลุด 1 ครั้ง', () async {
    C3AndroidUsbLink.clearDrops();
    final (hub, box) = await open(answer: true);
    var n = 0;
    final tm = Timer.periodic(const Duration(milliseconds: 33), (_) => box.send(_gw(n++)));
    for (final why in ['usb สายหลุด: หาย', 'usb สายหลุด: หาย']) {
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      expect(hub.state, LinkState.connected);
      final before = box.calls.where((c) => c == 'usbStart').length;
      box.sink?.success('disconnected');
      box.sink?.success(why);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(hub.message, contains('จอมองไม่เห็นบอร์ด'));
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      expect(hub.state, LinkState.connected);
      expect(box.calls.where((c) => c == 'usbStart').length, before + 1);
    }
    expect(C3AndroidUsbLink.dropNote, contains('หลุด 2 ครั้ง'));
    tm.cancel();
    hub.dispose();
  }, timeout: const Timeout(Duration(seconds: 60)));

  // ต้องตั้งนาฬิกาเครื่องได้ (CI: sudo) — CLOCK_JUMP=true
  for (final jump in const [-40, 40]) {
    test('จอตั้งนาฬิกาใหม่ ($jump วิ) ระหว่างใช้งาน: ต้องไม่หลุด', () async {
      final (hub, box) = await open(answer: true);
      final sw = Stopwatch()..start();
      var pings = 0, n = 0, ping = 0;
      // กล่องจริง: ไม่ได้รับอะไรจากจอเกิน 6 วิ = เลิกส่ง
      final tm = Timer.periodic(const Duration(milliseconds: 33), (_) {
        final p = box.types.length;
        if (p != pings) {
          pings = p;
          ping = sw.elapsedMilliseconds;
        }
        if (sw.elapsedMilliseconds - ping < 6000) box.send(_gw(n++ & 0xFFFF));
      });
      await Future<void>.delayed(const Duration(seconds: 3));
      final st = <LinkState>{};
      hub.addListener(() => st.add(hub.state));
      Future<void> shift(int s) async {
        final r = await Process.run('sudo', ['date', '-s', '@${DateTime.now().millisecondsSinceEpoch ~/ 1000 + s}']);
        expect(r.exitCode, 0, reason: '${r.stderr}');
      }

      final t0 = DateTime.now();
      await shift(jump);
      expect((DateTime.now().difference(t0).inSeconds - jump).abs(), lessThan(5)); // นาฬิกาเปลี่ยนจริง
      await Future<void>.delayed(const Duration(seconds: 16));
      await shift(-jump);
      tm.cancel();
      final starts = box.calls.where((c) => c == 'usbStart').length;
      hub.dispose();
      expect(st, {LinkState.connected});
      expect(starts, 1);
    }, timeout: const Timeout(Duration(seconds: 60)), skip: !const bool.fromEnvironment('CLOCK_JUMP'));
  }
}
