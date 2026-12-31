// ระบบสิทธิ์ (HWID) บน Windows จริง + เซิร์ฟเวอร์จำลองในเครื่อง (server/license/local.mjs) — รันจาก build-lictest.yml
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:didissnap/data/license.dart';
import 'package:didissnap/data/license_server.dart';
import 'package:didissnap/settings.dart';
import 'package:didissnap/ui/license_page.dart';

const _admin = String.fromEnvironment('LIC_ADMIN');

Future<AppSettings> _s([Map<String, Object> init = const {}]) async {
  License.inGrace = false;
  SharedPreferences.setMockInitialValues(init);
  return AppSettings.load();
}

Future<void> _drop() async {
  final c = HttpClient();
  await (await (await c.getUrl(Uri.parse('$kLicenseServer/_drop'))).close()).drain<void>();
  c.close();
}

void main() {
  if (!Platform.isWindows || _admin.isEmpty) {
    test('ข้าม: ต้องรันบน Windows จาก build-lictest.yml', () {}, skip: true);
    return;
  }
  setUp(() => HttpOverrides.global = null); // Flutter ปิดเน็ตในเทสไว้ → เปิดให้ต่อเซิร์ฟเวอร์จำลองในเครื่อง
  var n = 0;
  Future<String> acc({int exp = 0}) async {
    final id = 'win${n++}';
    final r = await LicenseServer.admin(_admin, 'create', {'id': id, 'pass': 'password1', 'feat': 0x7f, 'exp_days': exp});
    expect(r.ok, isTrue, reason: r.msg);
    return id;
  }

  test('อ่านรหัสเครื่องได้', () {
    expect(License.displayId(), matches(RegExp(r'^DL-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$')));
    expect(kLicenseOn, isTrue);
  });

  test('ล็อกอิน → ได้คีย์ที่ใช้กับเครื่องนี้ได้เท่านั้น', () async {
    final s = await _s(), id = await acc();
    expect((await LicenseServer.login(s, id, 'ผิด')).code, 'bad_login');
    expect(s.licenseKey, '');
    final r = await LicenseServer.login(s, ' ${id.toUpperCase()} ', 'password1');
    expect(r.ok, isTrue, reason: r.msg);
    expect(License.verify(s.licenseKey).valid, isTrue);
    expect(License.verify(s.licenseKey, forMid: 'bbbbbbbbbbbb').valid, isFalse);
    expect(License.has(s.licenseKey, 'dyno'), isTrue);
    final k = s.licenseKey;
    expect(License.verify('${k.substring(0, k.length - 6)}AAAAAA').valid, isFalse);
  });

  test('เน็ตหลุดตอนต่ออายุ (เซิร์ฟเวอร์ทำแล้ว คำตอบหาย) → คีย์ยังอยู่ และต่อครั้งหน้าได้', () async {
    final s = await _s(), id = await acc();
    await LicenseServer.login(s, id, 'password1');
    final k = s.licenseKey, t = s.licToken;
    await _drop();
    expect((await LicenseServer.renewIfNeeded(s, force: true)).code, 'net');
    expect((s.licenseKey, s.licToken), (k, t));
    final r = await LicenseServer.renewIfNeeded(s, force: true);
    expect(r.ok, isTrue, reason: '${r.code} ${r.msg}');
    expect(s.licToken, isNot(t));
  });

  test('token ไม่ตรงเฉย ๆ → ไม่ลบคีย์', () async {
    final s = await _s(), id = await acc();
    await LicenseServer.login(s, id, 'password1');
    s.licToken = 'x' * 64;
    expect((await LicenseServer.renewIfNeeded(s, force: true)).code, 'relogin');
    expect(License.verify(s.licenseKey).valid, isTrue);
  });

  for (final (name, body, code) in [
    ('ระงับบัญชี', {'disabled': true}, 'disabled'),
    ('ปลดเครื่อง', {'unbind': true}, 'revoked'),
    ('ตั้งรหัสใหม่', {'pass': 'password2'}, 'revoked'),
    ('บัญชีหมดอายุ', {'exp_days': 1}, 'expired'),
  ]) {
    test('$name → เช็กสิทธิ์แล้วคีย์ถูกลบ', () async {
      final s = await _s(), id = await acc();
      await LicenseServer.login(s, id, 'password1');
      expect((await LicenseServer.admin(_admin, 'update', {'id': id, ...body})).ok, isTrue);
      expect((await LicenseServer.renewIfNeeded(s, force: true)).code, code);
      expect(s.licenseKey, '');
    });
  }

  group('ไม่ต่อเน็ต 7 วัน', () {
    tearDown(() => License.clock = DateTime.now);
    bool open(AppSettings s) => License.gate(s.licenseKey, s.licSeen).valid;
    void at(int days, [int hours = 0]) => License.clock = () => DateTime.now().add(Duration(days: days, hours: hours));

    test('ใช้ได้ถึงวันที่ 7 แล้วต้องเช็กสิทธิ์', () async {
      final s = await _s(), id = await acc();
      await LicenseServer.login(s, id, 'password1');
      expect(open(s), isTrue);
      at(6);
      expect(open(s), isTrue);
      at(9);
      expect(open(s), isFalse);
      License.clock = DateTime.now;
      expect((await LicenseServer.renewIfNeeded(s)).code, 'skip'); // เพิ่งได้คีย์วันนี้
    });

    test('ตั้งนาฬิกาย้อน / แก้ตราเวลา → ต้องต่อเน็ต', () async {
      final s = await _s(), id = await acc();
      await LicenseServer.login(s, id, 'password1');
      at(5);
      expect(open(s), isTrue);
      LicenseServer.touch(s);
      at(1);
      expect(open(s), isFalse);
      at(4, 6);
      expect(open(s), isTrue); // เพี้ยนไม่ถึงวัน
      final keep = s.licSeen;
      s.licSeen = '';
      expect(open(s), isFalse);
      s.licSeen = '${DateTime.now().millisecondsSinceEpoch}.${keep.split('.').last}';
      expect(open(s), isFalse);
      LicenseServer.touch(s);
      expect(open(s), isFalse); // ไม่ออกตราใหม่ให้เอง
      License.clock = DateTime.now;
      expect((await LicenseServer.renewIfNeeded(s, force: true)).ok, isTrue);
      expect(open(s), isTrue);
    });

    test('นาฬิกาเครื่องผิดเกินวัน → ไม่ออกคีย์ให้ และของเดิมยังต่อได้', () async {
      final s = await _s(), id = await acc();
      at(-40);
      expect((await LicenseServer.login(s, id, 'password1')).code, 'clock');
      expect(s.licenseKey, '');
      License.clock = DateTime.now;
      expect((await LicenseServer.login(s, id, 'password1')).ok, isTrue);
      final k = s.licenseKey;
      at(-3);
      expect((await LicenseServer.renewIfNeeded(s, force: true)).code, 'clock');
      expect(s.licenseKey, k);
      License.clock = DateTime.now;
      expect((await LicenseServer.renewIfNeeded(s, force: true)).ok, isTrue);
    });
  });

  testWidgets('เปิดหลังเกิน 7 วัน: เช็กเองแล้วเข้าได้เลย · ไม่มีเน็ตมีปุ่มลองอีกครั้ง', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 760));
    final s = await _s();
    await t.runAsync(() async => LicenseServer.login(s, await acc(), 'password1'));
    s.licSeen = '';
    Future<void> show() async {
      await t.pumpWidget(MaterialApp(key: UniqueKey(), home: ActivationPage(settings: s, next: () => const Text('เข้าแล้ว'))));
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.runAsync(_drop);
    await show();
    expect(find.text('ลองอีกครั้ง'), findsOneWidget);
    expect(find.text('เข้าแล้ว'), findsNothing);
    await show();
    expect(find.text('เข้าแล้ว'), findsOneWidget);
    expect(License.gate(s.licenseKey, s.licSeen).valid, isTrue);
    await t.pump(const Duration(seconds: 3)); // ให้ตัวเขียน log จบก่อน
  });

  group('ช่วงผ่อนผัน (เครื่องที่ใช้อยู่ก่อน)', () {
    tearDown(() => License.clock = DateTime.now);
    void at(int days, [int hours = 1]) => License.clock = () => DateTime.now().add(Duration(days: days, hours: hours));

    test('เครื่องใหม่ไม่ได้ · เครื่องเก่าได้ 7 วัน', () async {
      final a = await _s();
      expect(LicenseServer.graceLeft(a), 0);
      a.setUpdateSeen(1, ''); // เช็กอัปเดตทีหลังในหน้าล็อกอิน ต้องไม่กลายเป็น "เครื่องเก่า"
      expect(LicenseServer.graceLeft(a), 0);
      final s = await _s({'flutter.updateLast': 1});
      expect(LicenseServer.graceLeft(s), 7);
      at(3);
      expect(LicenseServer.graceLeft(s), 4);
      at(6, 23);
      expect(LicenseServer.graceLeft(s), 1);
      at(7);
      expect(LicenseServer.graceLeft(s), 0);
    });

    test('ตั้งนาฬิกาย้อน / แก้ตราเวลา ไม่ได้วันเพิ่ม', () async {
      final s = await _s({'flutter.updateLast': 1});
      LicenseServer.graceLeft(s);
      at(5);
      expect(LicenseServer.graceLeft(s), 2);
      License.clock = DateTime.now;
      expect(LicenseServer.graceLeft(s), 0);
      at(5);
      s.licGrace = '${DateTime.now().add(const Duration(days: 5)).millisecondsSinceEpoch}.${s.licGrace.split('.').last}';
      expect(LicenseServer.graceLeft(s), 0);
    });

    test('ล็อกอินแล้วถูกระงับ → ไม่ย้อนกลับมาใช้ช่วงผ่อนผัน', () async {
      final s = await _s({'flutter.updateLast': 1}), id = await acc();
      expect(LicenseServer.graceLeft(s), 7);
      expect((await LicenseServer.login(s, id, 'password1')).ok, isTrue);
      await LicenseServer.admin(_admin, 'update', {'id': id, 'disabled': true});
      expect((await LicenseServer.renewIfNeeded(s, force: true)).code, 'disabled');
      expect(LicenseServer.graceLeft(s), 0);
    });

    testWidgets('หน้าล็อกอินมีปุ่มใช้ต่อก่อน เฉพาะช่วงผ่อนผัน', (t) async {
      await t.binding.setSurfaceSize(const Size(1280, 760));
      final s = await _s({'flutter.updateLast': 1});
      var ok = 0;
      await t.pumpWidget(MaterialApp(home: ActivationPage(settings: s, grace: LicenseServer.graceLeft(s), onOk: () => ok++, next: () => const Text('เข้าแล้ว'))));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(License.has('', 'dyno'), isFalse);
      await t.tap(find.text('ใช้ต่อก่อน (เหลือ 7 วัน)'));
      await t.pumpAndSettle();
      expect(find.text('เข้าแล้ว'), findsOneWidget);
      expect((ok, s.unlocked, License.has('', 'dyno')), (1, true, true));
      await t.pumpWidget(MaterialApp(key: UniqueKey(), home: ActivationPage(settings: s, next: () => const SizedBox())));
      await t.pump();
      expect(find.textContaining('ใช้ต่อก่อน'), findsNothing);
      await t.pump(const Duration(seconds: 3));
    });
  });

  testWidgets('ปุ่มแอดมินในหน้าล็อกอิน: มีเฉพาะตัวทดสอบ (ตัวขายจริงไม่มี)', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 760));
    final s = await _s();
    await t.pumpWidget(MaterialApp(home: ActivationPage(settings: s, next: () => const SizedBox())));
    await t.pump();
    expect(find.text('เข้าสู่ระบบ'), findsNWidgets(2));
    expect(find.text('บัญชีลูกค้า'), kLicTest > 0 ? findsOneWidget : findsNothing);
    expect(t.takeException(), isNull);
  });
}
