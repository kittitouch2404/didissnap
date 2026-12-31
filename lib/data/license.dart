// license.dart — สิทธิ์ใช้งานโปรแกรม Windows: ผูกกับรหัสเครื่อง (MCID) + คีย์ที่เซ็นด้วยลายเซ็นดิจิทัล
//  โปรแกรมมีแค่ "กุญแจสาธารณะ" ใช้ตรวจคีย์เท่านั้น สร้างคีย์ปลอมไม่ได้
//  เจ้าของสร้างคีย์ได้ด้วย "โหมดเจ้าของ": วางไฟล์ didissnap_master.key (กุญแจลับ) ไว้ข้าง ๆ โปรแกรม
//  คีย์หนึ่งใบ = (รหัสเครื่อง, วันหมดอายุ, ฟีเจอร์ที่เปิด) เซ็นรวมกัน → ก๊อปไปเครื่องอื่นใช้ไม่ได้
//
//  รูปแบบ payload (ก่อนเซ็น):  D1|<mid12>|<expDays>|<featHex>
//    mid12   = 12 ตัว hex แรกของ SHA-256(salt + MachineGuid)  (ตรงกับรหัสที่โชว์ DL-XXXX-XXXX-XXXX)
//    expDays = จำนวนวันนับจาก 2020-01-01 (UTC) ที่คีย์หมดอายุ · 0 = ใช้ได้ตลอดไป
//    featHex = บิตมาสก์ฟีเจอร์ (hex)
//  คีย์ที่ให้ลูกค้า = base64url(payload) + "." + base64url(signature64)
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ed25519_edwards/ed25519_edwards.dart' as ed;

import '../platform_info.dart' show kToyota;
import 'win_machine.dart';

/// กุญแจสาธารณะ (32 ไบต์ hex) — ใช้ตรวจคีย์เท่านั้น ปลอดภัยที่จะเปิดเผย
///  อยากได้คู่กุญแจที่ไม่มีใครเคยเห็นกุญแจลับ: ใช้ "โหมดเจ้าของ" สร้าง master key ใหม่ แล้วเอา public key ที่ได้มาใส่ตรงนี้ build ใหม่
const String kLicensePubHex = '4a72e210d073db38e621dff0eebac1fd65de88a785630f1dc6a809b585a90234';

/// กุญแจสาธารณะของเซิร์ฟเวอร์สิทธิ์ (Cloudflare) — คีย์ที่ได้จากการล็อกอินเซ็นด้วยกุญแจนี้
///  ได้มาจาก Actions → Deploy license server (หน้า Summary) · '' = ยังไม่ได้ตั้งเซิร์ฟเวอร์
const String kServerPubHex = String.fromEnvironment('LIC_PUB', defaultValue: '1d6e9e6c10b45c6873d3d50c6253fbca36fa64a665546cca47da7ceb26fee9bb');

/// ที่อยู่เซิร์ฟเวอร์สิทธิ์ · '' = ยังไม่มี (หน้าเปิดใช้งานจะมีแค่ช่องวางคีย์)
const String kLicenseServer = String.fromEnvironment('LIC_SERVER', defaultValue: 'https://didis-license.kittitouchqwer.workers.dev');

const String _midSalt = 'didissnap-mcid-v1:';
final DateTime _epoch = DateTime.utc(2020, 1, 1);

/// ฟีเจอร์ที่แบ่งระดับได้ (บิต, คีย์, ชื่อไทย) · บิต 0 = ตัวโปรแกรมหลัก (เปิดเสมอ)
const List<(int, String, String)> kLicenseFeatures = [
  (1, 'log', 'ดู / วิเคราะห์ไฟล์ล็อก (Timeplot · MultiLog · ตารางน้ำมันไฟ · Lap log)'),
  (2, 'race', 'จอแข่ง + จับเวลารอบ (Lap / Sector)'),
  (3, 'dyno', 'ไดโน่ประเมินแรงม้า'),
  (4, 'ecu', 'กล่องแต่ง ECU (Link · MaxxECU · FuelTech · Haltech · MoTeC)'),
  (5, 'honda', 'สแกนค่า Honda + Custom PID'),
  (6, 'perf', 'จับเวลาออกตัว 0-100 / 1/4 ไมล์'),
];

/// ไม่ต่อเน็ตได้กี่วันก่อนต้องเช็กสิทธิ์ใหม่ (ค่าจริงอยู่ที่ GRACE_DAYS ในเซิร์ฟเวอร์ · ตรงนี้ใช้กับข้อความ + รอบต่ออายุ)
const int kOfflineDays = 7;

class LicenseInfo {
  LicenseInfo(this.valid, {this.reason = '', this.feat = 0, this.expDays = 0, this.server = false});
  final bool valid;
  final String reason;
  final int feat; // บิตมาสก์
  final int expDays; // 0 = ตลอดไป
  final bool server; // เซ็นโดยเซิร์ฟเวอร์ (ล็อกอิน) · false = คีย์จากโหมดเจ้าของ

  DateTime? get expiry => expDays == 0 ? null : _epoch.add(Duration(days: expDays));
}

/// บังคับล็อกอิน (ใช้เฉพาะบน Windows — แอนดรอยด์ไม่เกี่ยว) · ตัว Toyota ยังไม่บังคับ:
///  บัญชีหนึ่งมี token ได้ใบเดียว ถ้าเปิดทั้งสองโปรแกรมในเครื่องเดียวกันจะแย่งกันจนต้องล็อกอินใหม่เรื่อย ๆ
const kLicenseOn = kLicTest > 0 || !kToyota;

/// เครื่องที่ใช้โปรแกรมอยู่ก่อนเปิดระบบล็อกอิน: ใช้ต่อได้กี่วันโดยยังไม่ล็อกอิน
const int kGraceDays = 7;

/// ตัวทดสอบระบบสิทธิ์ (0 = ตัวปกติ): แยกค่าตั้งจากโปรแกรมจริง · ไม่อัปเดตตัวเอง · หน้าล็อกอินมีปุ่มบัญชีลูกค้า (แอดมิน)
const int kLicTest = int.fromEnvironment('LICTEST');

class License {
  /// นาฬิกา (เทสเปลี่ยนได้)
  static DateTime Function() clock = DateTime.now;

  /// MachineGuid ดิบ (ไว้ debug) · '' ถ้าไม่ใช่ Windows
  static String get machineGuid => winMachineGuid();

  /// รหัสเครื่อง 12 hex (ใช้ใน payload)
  static String mid12() {
    final g = machineGuid;
    if (g.isEmpty) return '';
    final h = sha256.convert(utf8.encode('$_midSalt${g.toLowerCase()}')).bytes;
    return h.take(6).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// ลายนิ้วมือเครื่องตัวที่ 2 (จาก UUID เมนบอร์ด) 16 hex · '' ถ้าอ่านไม่ได้ — ส่งให้เซิร์ฟเวอร์ตอนล็อกอินเท่านั้น
  static String hw2() {
    final b = winBiosUuid();
    if (b.length < 8) return '';
    final h = sha256.convert(utf8.encode('didis-hw2-v1:$b')).bytes;
    return h.take(8).map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  }

  /// รหัสเครื่องแบบโชว์ให้ลูกค้า: DL-XXXX-XXXX-XXXX
  static String displayId() {
    final m = mid12();
    if (m.isEmpty) return '-';
    final u = m.toUpperCase();
    return 'DL-${u.substring(0, 4)}-${u.substring(4, 8)}-${u.substring(8, 12)}';
  }

  static Uint8List _b64(String s) => base64Url.decode(base64Url.normalize(s.trim()));

  /// เครื่องนี้เปิดฟีเจอร์ [feat] ไหม (จากคีย์ [key]) · ไม่มีไลเซนส์ (เช่นแอนดรอยด์) = เปิดหมด
  static bool has(String key, String feat) {
    if (!kLicenseOn || !Platform.isWindows || inGrace) return true;
    // หน้ากราฟวาดใหม่หลายครั้ง/วิ → ตรวจลายเซ็นครั้งเดียวต่อคีย์ต่อวัน
    final day = clock().toUtc().difference(_epoch).inDays;
    final c = _hasCache;
    final r = c != null && c.$1 == key && c.$2 == day ? c.$3 : verify(key);
    _hasCache = (key, day, r);
    if (!r.valid) return false;
    for (final f in kLicenseFeatures) {
      if (f.$2 == feat) return r.feat & (1 << f.$1) != 0;
    }
    return true;
  }

  /// กำลังใช้ในช่วงผ่อนผัน (ยังไม่ล็อกอิน) = เปิดทุกฟีเจอร์เหมือนเดิม
  static bool inGrace = false;
  static (String, int, LicenseInfo)? _hasCache;

  /// ตรวจคีย์กับเครื่องนี้ · [forMid] = ตรวจกับรหัสเครื่องอื่น (ตอนสร้างคีย์ไว้ดูตัวอย่าง)
  static LicenseInfo verify(String key, {String? forMid}) {
    final mine = forMid ?? mid12();
    if (mine.isEmpty) return LicenseInfo(false, reason: 'อ่านรหัสเครื่องไม่ได้ (ใช้ได้เฉพาะ Windows)');
    final clean = key.replaceAll(RegExp(r'\s'), '');
    if (clean.isEmpty) return LicenseInfo(false, reason: 'ยังไม่ได้ใส่คีย์');
    final parts = clean.split('.');
    if (parts.length != 2) return LicenseInfo(false, reason: 'รูปแบบคีย์ไม่ถูกต้อง');
    Uint8List payload, sig;
    try {
      payload = _b64(parts[0]);
      sig = _b64(parts[1]);
    } catch (_) {
      return LicenseInfo(false, reason: 'คีย์เสียหาย (อ่านไม่ออก)');
    }
    var server = false;
    try {
      // ยอมรับคีย์ที่เซ็นโดยเจ้าของ (โหมดเจ้าของ) หรือโดยเซิร์ฟเวอร์ (ล็อกอิน)
      var ok = ed.verify(ed.PublicKey(_hex(kLicensePubHex)), payload, sig);
      if (!ok && kServerPubHex.length == 64) ok = server = ed.verify(ed.PublicKey(_hex(kServerPubHex)), payload, sig);
      if (!ok) {
        return LicenseInfo(false, reason: 'คีย์ไม่ถูกต้อง (ลายเซ็นไม่ตรง)');
      }
    } catch (_) {
      return LicenseInfo(false, reason: 'ตรวจลายเซ็นไม่ได้');
    }
    final text = utf8.decode(payload, allowMalformed: true);
    final f = text.split('|');
    if (f.length != 4 || f[0] != 'D1') return LicenseInfo(false, reason: 'คีย์รุ่นไม่รองรับ');
    if (f[1] != mine) return LicenseInfo(false, reason: 'คีย์นี้เป็นของเครื่องอื่น');
    final expDays = int.tryParse(f[2]) ?? -1;
    if (expDays < 0) return LicenseInfo(false, reason: 'คีย์เสียหาย');
    final feat = int.tryParse(f[3], radix: 16) ?? 0;
    if (expDays != 0) {
      final today = clock().toUtc().difference(_epoch).inDays;
      if (today > expDays) {
        final d = _epoch.add(Duration(days: expDays));
        return LicenseInfo(false, reason: 'คีย์หมดอายุแล้ว (${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')})', feat: feat, expDays: expDays, server: server);
      }
    }
    return LicenseInfo(true, feat: feat | 1, expDays: expDays, server: server);
  }

  // ---------- เวลาล่าสุดที่เคยเห็น (กันตั้งนาฬิกาย้อนเพื่อยืดวันใช้ออฟไลน์) ----------
  static const _seenSlack = Duration(hours: 24); // เผื่อโซนเวลา / นาฬิกาเพี้ยนเล็กน้อย

  static String _seenSig(int ms, String key) => sha256.convert(utf8.encode('didis-seen-v1:${mid12()}:$ms:${key.replaceAll(RegExp(r'\s'), '')}')).toString().substring(0, 24);

  /// ตราเวลาผูกกับเครื่อง + คีย์ใบนี้ (แก้ตัวเลขเองแล้วลายเซ็นไม่ตรง)
  static String seenStamp(DateTime t, String key) {
    final ms = t.millisecondsSinceEpoch;
    return '$ms.${_seenSig(ms, key)}';
  }

  /// null = ไม่มี / ถูกแก้ / เป็นของคีย์ใบอื่น
  static DateTime? readSeen(String stamp, String key) {
    final p = stamp.split('.');
    final ms = p.length == 2 ? int.tryParse(p[0]) : null;
    return ms != null && p[1] == _seenSig(ms, key) ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
  }

  /// ตรวจตอนเปิดโปรแกรม: คีย์ + นาฬิกา (คีย์จากโหมดเจ้าของไม่มีรอบออฟไลน์ → ดูแค่คีย์)
  static LicenseInfo gate(String key, String stamp) {
    final v = verify(key);
    if (!v.valid || !v.server) return v;
    final seen = readSeen(stamp, key);
    if (seen == null) return LicenseInfo(false, reason: 'ต้องต่อเน็ตเพื่อเช็กสิทธิ์', server: true);
    if (clock().isBefore(seen.subtract(_seenSlack))) {
      return LicenseInfo(false, reason: 'วันที่ของเครื่องย้อนหลัง ตั้งวันเวลาให้ถูกแล้วต่อเน็ตเช็กสิทธิ์', server: true);
    }
    return v;
  }

  // ---------- โหมดเจ้าของ: สร้างคีย์ (ต้องมีไฟล์ master key ข้างโปรแกรม) ----------

  /// โฟลเดอร์ที่โปรแกรมอยู่
  static String get _exeDir {
    try {
      return File(Platform.resolvedExecutable).parent.path;
    } catch (_) {
      return '.';
    }
  }

  static File get _masterFile => File('$_exeDir${Platform.pathSeparator}didissnap_master.key');

  /// มีไฟล์ master key ข้างโปรแกรมไหม (= เครื่องนี้เป็นเครื่องเจ้าของ สร้างคีย์ได้)
  static bool get isOwnerMachine => Platform.isWindows && _masterFile.existsSync();

  /// อ่าน seed (32 ไบต์) จากไฟล์ master key · null ถ้าไม่มี / ไฟล์เสีย
  static Uint8List? _ownerSeed() {
    try {
      final hex = _masterFile.readAsStringSync().replaceAll(RegExp(r'\s'), '');
      final b = _hex(hex);
      return b.length == 32 ? b : null;
    } catch (_) {
      return null;
    }
  }

  /// สร้างคีย์ให้เครื่องรหัส [mid] (12 hex) · [expDays]=0 ตลอดไป · [feat]=บิตมาสก์ฟีเจอร์
  ///  คืน (คีย์, ข้อความผิดพลาด) — คีย์ว่าง = ทำไม่ได้
  static (String, String) issue(String mid, int expDays, int feat) {
    final seed = _ownerSeed();
    if (seed == null) return ('', 'ไม่พบไฟล์ didissnap_master.key ข้างโปรแกรม (หรือไฟล์เสีย)');
    final m = mid.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toLowerCase();
    if (m.length != 12) return ('', 'รหัสเครื่องต้องเป็น 12 ตัว (เช่น DL-ABCD-EF12-3456)');
    final payload = utf8.encode('D1|$m|$expDays|${(feat | 1).toRadixString(16)}');
    try {
      final priv = ed.newKeyFromSeed(seed);
      // ตรวจว่า master ตรงกับ public key ที่ฝังไว้ (กันไฟล์ผิดคู่)
      final pub = ed.public(priv);
      if (_hexStr(pub.bytes) != kLicensePubHex) {
        return ('', 'ไฟล์ master key ไม่ตรงกับกุญแจสาธารณะในโปรแกรมรุ่นนี้');
      }
      final sig = ed.sign(priv, Uint8List.fromList(payload));
      return ('${base64Url.encode(payload).replaceAll('=', '')}.${base64Url.encode(sig).replaceAll('=', '')}', '');
    } catch (_) {
      return ('', 'สร้างคีย์ไม่สำเร็จ');
    }
  }

  /// สร้าง master key ใหม่ (คู่กุญแจที่ไม่มีใครเคยเห็น) · เขียนไฟล์ข้างโปรแกรม
  ///  คืน (public key hex, ข้อความ) — เอา public key ไปใส่ kLicensePubHex แล้ว build ใหม่
  static (String, String) createMaster({bool overwrite = false}) {
    if (!Platform.isWindows) return ('', 'ใช้ได้เฉพาะ Windows');
    if (_masterFile.existsSync() && !overwrite) return ('', 'มีไฟล์ master key อยู่แล้ว (เลือกเขียนทับถ้าต้องการสร้างใหม่)');
    try {
      final kp = ed.generateKey();
      final seed = ed.seed(kp.privateKey); // 32 ไบต์
      _masterFile.writeAsStringSync(_hexStr(seed));
      return (_hexStr(kp.publicKey.bytes), '');
    } catch (e) {
      return ('', 'สร้างไม่สำเร็จ: $e');
    }
  }

  static Uint8List _hex(String s) {
    final c = s.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    return Uint8List.fromList([for (var i = 0; i + 1 < c.length; i += 2) int.parse(c.substring(i, i + 2), radix: 16)]);
  }

  static String _hexStr(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
}
