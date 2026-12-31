// license_server.dart — คุยกับเซิร์ฟเวอร์สิทธิ์ (Cloudflare Worker)
//  ล็อกอิน ID / รหัสผ่าน → เซิร์ฟเวอร์ผูกบัญชีกับเครื่องนี้ → ได้คีย์ (อายุ ≤ 7 วัน ใช้ออฟไลน์ได้) + token ของเครื่อง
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
  final String code; // bad_login · other_pc · disabled · expired · relogin · revoked · locked · clock · net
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

  /// นาฬิกาเครื่องต่างจากเซิร์ฟเวอร์เกิน 1 วัน → ไม่รับคีย์ (ไม่งั้นตั้งย้อนไว้ก่อนแล้วต่ออายุ จะได้วันออฟไลน์เกินจริง)
  static LicRes? _clockBad(LicRes r) {
    final now = r.data['now'];
    if (now is! num) return null;
    final d = License.clock().difference(DateTime.fromMillisecondsSinceEpoch(now.toInt())).abs();
    return d > const Duration(hours: 24) ? LicRes(false, 'วันเวลาของเครื่องไม่ตรง ตั้งให้ถูกก่อนแล้วลองใหม่', code: 'clock') : null;
  }

  static void _save(AppSettings s, String key, String token) {
    s.licenseKey = key;
    s.licToken = token;
    s.licSeen = License.seenStamp(License.clock(), key);
    endGrace(s); // ล็อกอินแล้ว = จบช่วงผ่อนผัน (ถูกระงับทีหลังจะได้ไม่ย้อนกลับมาใช้ฟรี)
  }

  // ---------- ช่วงผ่อนผัน: เครื่องที่ใช้อยู่ก่อนเปิดระบบล็อกอิน ----------
  static const _gKey = 'grace', _gSeen = 'grace-seen';

  static void endGrace(AppSettings s) {
    s.licGrace = 'none';
    License.inGrace = false;
  }

  /// เหลือใช้ได้อีกกี่วันโดยยังไม่ล็อกอิน · 0 = ต้องล็อกอิน · ตัดสินครั้งเดียวตอนเปิดรุ่นนี้ครั้งแรก
  static int graceLeft(AppSettings s) {
    final now = License.clock();
    if (s.licGrace.isEmpty) {
      if (!s.usedBefore || s.licenseKey.isNotEmpty || s.licAcct.isNotEmpty) {
        s.licGrace = 'none';
        return 0;
      }
      s.licGrace = License.seenStamp(now, _gKey);
      s.licGraceSeen = License.seenStamp(now, _gSeen);
      AppLog.i('สิทธิ์ใช้งาน: เครื่องนี้ใช้อยู่ก่อน · ใช้ต่อได้ $kGraceDays วันก่อนต้องล็อกอิน');
    }
    final start = License.readSeen(s.licGrace, _gKey), seen = License.readSeen(s.licGraceSeen, _gSeen);
    if (start == null || seen == null || now.isBefore(seen.subtract(const Duration(hours: 24)))) return 0; // ถูกแก้ / นาฬิกาย้อน
    final t = now.isAfter(seen) ? now : seen;
    s.licGraceSeen = License.seenStamp(t, _gSeen);
    final left = kGraceDays - t.difference(start).inDays;
    return left < 0 ? 0 : left;
  }

  static final Stopwatch _run = Stopwatch()..start();
  static Duration _mark = Duration.zero;

  /// จดเวลาล่าสุด (เรียกตอนเปิดผ่าน + ทุก 10 นาที) · นาฬิกาย้อน / หยุด = บวกเวลาที่ใช้งานจริงแทน
  static void touch(AppSettings s) {
    final used = _run.elapsed - _mark;
    _mark = _run.elapsed;
    if (License.inGrace) {
      graceLeft(s);
      return;
    }
    final seen = License.readSeen(s.licSeen, s.licenseKey);
    if (seen == null) return; // ถูกแก้ / คีย์จากโหมดเจ้าของ → ไม่สร้างให้ใหม่
    final now = License.clock(), min = seen.add(used);
    s.licSeen = License.seenStamp(now.isAfter(min) ? now : min, s.licenseKey);
  }

  /// ล็อกอิน: สำเร็จ = บันทึกคีย์ + token ลงเครื่อง
  static Future<LicRes> login(AppSettings s, String id, String pass) async {
    final r = await _post('/v1/login', {'id': id.trim(), 'pass': pass, ..._hw()});
    if (r.ok) {
      final bad = _clockBad(r);
      if (bad != null) return bad;
      final key = '${r.data['key'] ?? ''}';
      final v = License.verify(key);
      if (!v.valid) return LicRes(false, 'คีย์จากเซิร์ฟเวอร์ใช้ไม่ได้: ${v.reason}');
      s.licAcct = id;
      _save(s, key, '${r.data['token'] ?? ''}');
      AppLog.i('สิทธิ์ใช้งาน: ล็อกอิน ${s.licAcct} สำเร็จ · คีย์ใช้ได้ถึง ${v.expiry?.toLocal().toString().split(' ').first ?? '-'}');
    } else {
      AppLog.i('สิทธิ์ใช้งาน: ล็อกอินไม่ผ่าน (${r.code}) ${r.msg}');
    }
    return r;
  }

  /// ต่ออายุคีย์เบื้องหลัง (ตอนเปิดโปรแกรม) — คีย์ใบเก่ากว่า 1 วัน = ลองต่อ (นับออฟไลน์ 7 วันใหม่ทุกครั้งที่ต่อเน็ต)
  ///  เซิร์ฟเวอร์ปฏิเสธจริง (ระงับ / หมดอายุ / ถูกปลดเครื่อง) = ลบคีย์ → เปิดครั้งหน้าต้องล็อกอินใหม่ · เน็ตไม่มี = ไม่ทำอะไร
  ///  relogin (token ไม่ตรง เช่น เน็ตหลุดกลางทาง) = คีย์เดิมใช้ต่อได้จนหมดอายุ ลองต่อใหม่ครั้งหน้า · [force] = ปุ่มเช็กสิทธิ์เดี๋ยวนี้
  static Future<LicRes> renewIfNeeded(AppSettings s, {bool force = false}) async {
    if (!available || s.licAcct.isEmpty || s.licToken.isEmpty) return LicRes(false, 'ยังไม่ได้ล็อกอินบัญชี', code: 'none');
    final v = License.verify(s.licenseKey);
    if (v.valid && v.expDays != 0) {
      final left = v.expiry!.difference(DateTime.now().toUtc()).inDays;
      if (left >= kOfflineDays - 1 && !force) return LicRes(true, 'ยังไม่ถึงรอบต่ออายุ', code: 'skip');
    }
    final r = await _post('/v1/renew', {'id': s.licAcct, 'token': s.licToken, ..._hw()});
    if (r.ok) {
      final bad = _clockBad(r);
      if (bad != null) return bad; // ถือ token เดิมต่อได้ (เซิร์ฟเวอร์ยังรับใบก่อนหน้า)
      final key = '${r.data['key'] ?? ''}';
      if (License.verify(key).valid) {
        _save(s, key, '${r.data['token'] ?? ''}');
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
    s.licSeen = '';
  }

  // ---------- แอดมิน ----------
  static Future<LicRes> admin(String token, String cmd, [Map<String, dynamic> body = const {}]) =>
      _post('/v1/admin/$cmd', body, admin: token);
}
