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

Future<AppSettings> _s() async {
  SharedPreferences.setMockInitialValues({});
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

  testWidgets('หน้าล็อกอินของตัวทดสอบมีปุ่มแอดมิน', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 760));
    final s = await _s();
    await t.pumpWidget(MaterialApp(home: ActivationPage(settings: s, next: () => const SizedBox())));
    await t.pump();
    expect(find.text('เข้าสู่ระบบ'), findsNWidgets(2));
    expect(find.text('บัญชีลูกค้า'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
