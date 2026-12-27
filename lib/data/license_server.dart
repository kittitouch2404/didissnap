// license_server.dart — คุยกับเซิร์ฟเวอร์สิทธิ์ (Cloudflare Worker)
//  ล็อกอิน ID / รหัสผ่าน → เซิร์ฟเวอร์ผูกบัญชีกับเครื่องนี้ → ได้คีย์ (อายุ ≤ 30 วัน ใช้ออฟไลน์ได้) + token ของเครื่อง
//  แอปต่ออายุคีย์เองด้วย token (ไม่เก็บรหัสผ่าน) · แอดมินจัดการบัญชีด้วยรหัสแอดมิน
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../settings.dart';
import 'app_log.dart';
import 'license.dart';
import 'updater.dart' show kVersion;

class LicRes {
  LicRes(this.ok, this.msg, {this.code = '', this.data = const {}});
  final bool ok;
  final String msg;
  final String code; // bad_login · other_pc · disabled · expired · relogin · revoked · locked · net
  final Map<String, dynamic> data;
}

class LicenseServer {
  static bool get available => kLicenseServer.isNotEmpty && kServerPubHex.length == 64;

  static Future<LicRes> _post(String path, Map<String, dynamic> body, {String? admin}) async {
    if (kLicenseServer.isEmpty) return LicRes(false, 'ยังไม่ได้ตั้งเซิร์ฟเวอร์สิทธิ์', code: 'net');
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final rq = await c.postUrl(Uri.parse('$kLicenseServer$path'));
      rq.headers.contentType = ContentType.json;
      if (admin != null) rq.headers.set('authorization', 'Bearer $admin');
      rq.add(utf8.encode(jsonEncode(body)));
      final rs = await rq.close().timeout(const Duration(seconds: 20));
      final txt = await rs.transform(utf8.decoder).join();
      final j = jsonDecode(txt) as Map<String, dynamic>;
      return LicRes(j['ok'] == true, '${j['msg'] ?? ''}', code: '${j['code'] ?? ''}', data: j);
    } catch (e) {
      return LicRes(false, 'ต่อเซิร์ฟเวอร์ไม่ได้ (เช็กอินเทอร์เน็ต)', code: 'net');
    } finally {
      c.close(force: true);
    }
  }

  static Map<String, dynamic> _hw() => {'hw': License.mid12(), 'hw2': License.hw2(), 'ver': kVersion};

  /// ล็อกอิน: สำเร็จ = บันทึกคีย์ + token ลงเครื่อง
  static Future<LicRes> login(AppSettings s, String id, String pass) async {
    final r = await _post('/v1/login', {'id': id.trim(), 'pass': pass, ..._hw()});
    if (r.ok) {
      final key = '${r.data['key'] ?? ''}';
      final v = License.verify(key);
      if (!v.valid) return LicRes(false, 'คีย์จากเซิร์ฟเวอร์ใช้ไม่ได้: ${v.reason}');
      s.licenseKey = key;
      s.licAcct = id;
      s.licToken = '${r.data['token'] ?? ''}';
      AppLog.i('สิทธิ์ใช้งาน: ล็อกอิน ${s.licAcct} สำเร็จ · คีย์ใช้ได้ถึง ${v.expiry?.toLocal().toString().split(' ').first ?? '-'}');
    } else {
      AppLog.i('สิทธิ์ใช้งาน: ล็อกอินไม่ผ่าน (${r.code}) ${r.msg}');
    }
    return r;
  }

  /// ต่ออายุคีย์เบื้องหลัง (ตอนเปิดโปรแกรม) — เหลือน้อยกว่า 25 วัน = ลองต่อ
  ///  เซิร์ฟเวอร์ปฏิเสธจริง (ระงับ / หมดอายุ / ถูกปลดเครื่อง) = ลบคีย์ → เปิดครั้งหน้าต้องล็อกอินใหม่ · เน็ตไม่มี = ไม่ทำอะไร
  ///  relogin (token ไม่ตรง เช่น เน็ตหลุดกลางทาง) = คีย์เดิมใช้ต่อได้จนหมดอายุ ลองต่อใหม่ครั้งหน้า · [force] = ปุ่มเช็กสิทธิ์เดี๋ยวนี้
  static Future<LicRes> renewIfNeeded(AppSettings s, {bool force = false}) async {
    if (!available || s.licAcct.isEmpty || s.licToken.isEmpty) return LicRes(false, 'ยังไม่ได้ล็อกอินบัญชี', code: 'none');
    final v = License.verify(s.licenseKey);
    if (v.valid && v.expDays != 0) {
      final left = v.expiry!.difference(DateTime.now().toUtc()).inDays;
      if (left > 25 && !force) return LicRes(true, 'ยังไม่ถึงรอบต่ออายุ', code: 'skip');
    }
    final r = await _post('/v1/renew', {'id': s.licAcct, 'token': s.licToken, ..._hw()});
    if (r.ok) {
      final key = '${r.data['key'] ?? ''}';
      if (License.verify(key).valid) {
        s.licenseKey = key;
        s.licToken = '${r.data['token'] ?? ''}';
        AppLog.i('สิทธิ์ใช้งาน: ต่ออายุคีย์แล้ว');
      } else {
        return LicRes(false, 'คีย์จากเซิร์ฟเวอร์ใช้ไม่ได้');
      }
    } else if (r.code == 'disabled' || r.code == 'expired' || r.code == 'other_pc' || r.code == 'revoked') {
      AppLog.i('สิทธิ์ใช้งาน: เซิร์ฟเวอร์ไม่ต่ออายุ (${r.code}) ${r.msg}');
      logout(s);
    } else {
      AppLog.i('สิทธิ์ใช้งาน: ต่ออายุไม่ได้ตอนนี้ (${r.code}) · คีย์เดิมใช้ต่อได้จนหมดอายุ');
    }
    return r;
  }

  static void logout(AppSettings s) {
    s.licenseKey = '';
    s.licToken = '';
  }

  // ---------- แอดมิน ----------
  static Future<LicRes> admin(String token, String cmd, [Map<String, dynamic> body = const {}]) =>
      _post('/v1/admin/$cmd', body, admin: token);
}
