import 'dart:typed_data';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:archive/archive.dart';

import '../settings.dart';
import 'app_log.dart';
import 'native.dart';
import '../platform_info.dart';
import 'license.dart' show kLicTest;
import '../i18n.dart' show langEn;

/// เลข build ของแอปนี้ (ใส่ตอน build บน GitHub: --dart-define=BUILD=<run_number>)
const int kBuild = int.fromEnvironment('BUILD');

/// เลข build ตัวสุดท้ายก่อนเริ่มนับเวอร์ชันใหม่ (build 161 = 1.0.1)
const int kVerBase = 160;

/// เลข build (ภายใน ใช้เทียบอัปเดต) -> ชื่อเวอร์ชันที่โชว์ เช่น 161 -> "v1.0.1"
/// คอม: build 44 ขึ้นไป = Win 1.1.x (44 = 1.1.1)
const kWinBase = 43;

/// คอม: build 85 ขึ้นไป = 1.2.0 แล้วนับต่อ · ครบ 50 ครั้งขึ้นเลขกลาง (1.2.49 → 1.3.0) — ต้องตรงกับ build-windows.yml
const kWin12 = 85;
String winVer(int b) {
  if (b >= kWin12) {
    final x = b - kWin12;
    return '1.${2 + x ~/ 50}.${x % 50}';
  }
  return b > kWinBase ? '1.1.${b - kWinBase}' : '1.0.$b';
}

String verName(int b) => b <= 0
    ? '?'
    : (kDesktop ? (kToyota ? 'Win 1.0.$b' : 'Win ${winVer(b)}') : (kLauncher ? 'v1.${b ~/ 50}.${b % 50}' : kLivelog ? 'v1.0.$b' : (b <= kVerBase ? 'build-$b' : 'v1.0.${b - kVerBase}')));

/// เวอร์ชันของแอปนี้
String get kVersion => kLicTest > 0 ? 'LicTest $kLicTest' : verName(kBuild);

/// เช็ก/โหลดเวอร์ชันใหม่จาก Releases ของ GitHub
///  repo เป็น private ได้: ใส่ token (อ่านอย่างเดียว) ในแอป -> เก็บไว้ในเครื่องนี้เท่านั้น ไม่ได้อยู่ในไฟล์ APK
///  แอปโหลด APK เองแล้วเปิดหน้าติดตั้ง (ไม่มีลิงก์สาธารณะ)
class Updater extends ChangeNotifier {
  Updater(this.s);
  final AppSettings s;
  /// บอกสาเหตุให้ตรง (เดิมขึ้น "ไม่มีเน็ต?" ทุกกรณี)
  static String _why(Object e) {
    if (e is HandshakeException || e is TlsException) {
      return 'เช็กไม่ได้: เชื่อมต่อปลอดภัยไม่ผ่าน — วันที่/เวลาในเครื่องตรงไหม? (${'$e'.split('\n').first})';
    }
    if (e is TimeoutException) return 'เช็กไม่ได้: GitHub ตอบช้าเกิน (เน็ตช้า/สัญญาณอ่อน)';
    if (e is SocketException) return 'เช็กไม่ได้: ไม่มีเน็ต / หา GitHub ไม่เจอ';
    final t = '$e';
    if (t.contains('HTTP')) return 'เช็กไม่ได้: GitHub ตอบ ${t.replaceAll('Exception: ', '')}';
    return 'เช็กไม่ได้: $t';
  }

  static const _api = 'https://api.github.com/repos/kittitouch2404/didissnap/releases/latest';
  /// คอม: release ของโปรแกรม Windows เป็น prerelease ชื่อ win-N (ไม่ใช่ "latest")
  ///  รายการ release ของ GitHub ไม่ได้เรียงตามวันที่ → ถามรายชื่อ tag win-* ตรง ๆ แล้วเปิด release ของเลขสูงสุด
  static const _apiList = 'https://api.github.com/repos/kittitouch2404/didissnap/git/matching-refs/tags/win-';
  /// แอป Didislivelog: release ชื่อ lla-N (prerelease เหมือน Windows)
  static const _apiListLl = 'https://api.github.com/repos/kittitouch2404/didissnap/git/matching-refs/tags/lla-';
  /// แอป Didi Launcher: release ชื่อ dla-N
  static const _apiListDl = 'https://api.github.com/repos/kittitouch2404/didissnap/git/matching-refs/tags/dla-';
  /// แอป Didislivelog_T (Toyota): release ชื่อ llt-N
  static const _apiListLt = 'https://api.github.com/repos/kittitouch2404/didissnap/git/matching-refs/tags/llt-';
  /// โปรแกรม Windows ของ Didislivelog_T: release ชื่อ wint-N
  static const _apiListWt = 'https://api.github.com/repos/kittitouch2404/didissnap/git/matching-refs/tags/wint-';
  static String get _tagPre => kToyota ? (kDesktop ? 'wint-' : 'llt-') : kLivelog ? 'lla-' : kLauncher ? 'dla-' : 'win-';

  int latest = 0;
  String assetApi = ''; // URL ของไฟล์ผ่าน API (ใช้ token โหลด)
  bool _assetIsSetup = false;
  String status = '';
  bool busy = false;
  bool dismissed = false;
  double progress = -1; // 0..1 ระหว่างโหลด
  /// เรียกก่อนเริ่มโหลดไฟล์อัปเดต (หน้าหลักใช้คืนแรม เช่น แคช GIF)
  VoidCallback? onBeforeDownload;

  void dismiss() {
    dismissed = true;
    notifyListeners();
  }

  bool get hasNew => kBuild > 0 && latest > kBuild;

  /// คอม: ของใหม่ในเวอร์ชันล่าสุด (จากคำอธิบาย release บน GitHub)
  String notes = '';

  /// ส่วน "มีอะไรใหม่" (ไทย) / "What's new" (อังกฤษ) ของคำอธิบาย release ตามภาษาที่ตั้ง
  static String notesOf(String body) {
    var t = body.replaceAll('\r', '');
    final j = t.indexOf('\n---');
    if (j >= 0) t = t.substring(0, j);
    String sec(String head) {
      final i = t.indexOf(head);
      if (i < 0) return '';
      final nl = t.indexOf('\n', i);
      var x = nl < 0 ? '' : t.substring(nl + 1);
      final k = x.indexOf('\n###');
      if (k >= 0) x = x.substring(0, k);
      return x.trim();
    }

    final th = sec('มีอะไรใหม่'), en = sec("What's new");
    if (langEn.value && en.isNotEmpty) return en;
    return th.isNotEmpty ? th : en;
  }

  /// ส่วนบนสุดของ assets/changes_win.md (ที่ติดมากับโปรแกรม) → (เวอร์ชัน, รายการ)
  static (String, String) topNotes(String md) {
    final parts = md.replaceAll('\r', '').split(RegExp(r'^## ', multiLine: true)).where((p) => p.trim().isNotEmpty).toList();
    if (parts.isEmpty) return ('', '');
    final l = parts.first.split('\n');
    final two = l.skip(1).join('\n').split(RegExp(r'^### EN\s*$', multiLine: true));
    final th = two.first.trim(), en = two.length > 1 ? two[1].trim() : '';
    return (l.first.trim(), langEn.value && en.isNotEmpty ? en : th);
  }

  /// แอปผูกเน็ตไว้กับ WiFi ตอนต่อ ESP32 / ELM327 WiFi / ส่งรูปเข้าจอ (WiFi พวกนั้นไม่มีอินเทอร์เน็ต)
  ///  → ตอนเช็ก/โหลดจาก GitHub ปลดออกก่อน แล้วผูกกลับถ้าโหมดที่ใช้อยู่ต้องใช้
  Future<void> _netOpen() async => Native.unbindWifi();
  Future<void> _netClose() async {
    if (s.source == SourceType.esp32 || s.source == SourceType.wifiElm) await Native.bindWifi();
  }

  /// คอม (Windows): เครื่องที่ไม่ค่อยเปิดเว็บมักยังไม่มีใบรับรองหลักของ GitHub ในเครื่อง
  ///  (Windows โหลดเพิ่มให้เฉพาะ Edge/Chrome) → ใช้ชุดใบรับรองมาตรฐานที่แนบมากับโปรแกรมด้วย
  static SecurityContext? _ctx;
  static Future<void> _ensureCtx() async {
    if (_ctx != null || !kDesktop) return;
    try {
      final pem = await rootBundle.load('assets/certs/cacert.pem');
      _ctx = SecurityContext(withTrustedRoots: true)..setTrustedCertificatesBytes(pem.buffer.asUint8List());
    } catch (e) {
      AppLog.e('โหลดชุดใบรับรองไม่ได้', e);
    }
  }

  HttpClient _client() => HttpClient(context: _ctx)..connectionTimeout = const Duration(seconds: 10);

  void _auth(HttpClientRequest rq) {
    rq.headers.set('User-Agent', 'didissnap-app');
    final t = s.ghToken.trim();
    if (t.isNotEmpty) rq.headers.set('Authorization', 'Bearer $t');
  }

  /// auto = เช็กเองตอนเปิดแอป (ไม่เกินทุก 6 ชม.)
  Future<void> check({bool auto = false}) async {
    if (busy) return;
    if (auto) {
      if (!s.updateAuto) return;
      final last = DateTime.fromMillisecondsSinceEpoch(s.updateLast);
      if (!kDesktop && DateTime.now().difference(last).inHours < 6 && s.updateSeen > 0) {   // คอม: เช็กจริงทุกครั้ง (ต้องรู้ว่าไฟล์เป็น Setup หรือ zip)
        latest = s.updateSeen;
        assetApi = s.updateUrl;
        notifyListeners();
        return;
      }
    }
    busy = true;
    status = 'กำลังเช็ก...';
    notifyListeners();
    await _ensureCtx();
    final c = _client();
    await _netOpen();
    try {
      final rq = await c.getUrl(Uri.parse(kToyota ? (kDesktop ? _apiListWt : _apiListLt) : kLivelog ? _apiListLl : kLauncher ? _apiListDl : (kDesktop ? _apiList : _api)));
      rq.headers.set('Accept', 'application/vnd.github+json');
      _auth(rq);
      final rs = await rq.close().timeout(const Duration(seconds: 12));
      final body = await rs.transform(utf8.decoder).join();
      if (rs.statusCode == 404 || rs.statusCode == 401) {
        status = s.ghToken.trim().isEmpty ? 'repo เป็นส่วนตัว: ใส่ token ก่อน' : 'token ใช้ไม่ได้ / หมดอายุ';
        return;
      }
      if (rs.statusCode == 403 || rs.statusCode == 429) {
        // GitHub ให้เช็กแบบไม่มี token ได้ 60 ครั้ง/ชม. ต่อ IP (เน็ตมือถือ/ฮอตสปอตใช้ IP ร่วมกับคนอื่น → เต็มเร็ว)
        final reset = int.tryParse(rs.headers.value('x-ratelimit-reset') ?? '');
        final mins = reset == null ? null : ((reset * 1000 - DateTime.now().millisecondsSinceEpoch) / 60000).ceil();
        status = 'GitHub จำกัดจำนวนครั้งเช็ก' + (mins != null && mins > 0 && mins < 120 ? ' — ลองใหม่ใน $mins นาที' : '') +
            (s.ghToken.trim().isEmpty ? ' (ใส่ token = ไม่ติดลิมิต)' : '');
        AppLog.i('เช็กอัปเดต: HTTP ${rs.statusCode} rate limit');
        return;
      }
      if (rs.statusCode != 200) throw Exception('HTTP ${rs.statusCode}');
      if (kDesktop || kLivelog || kLauncher) {
        var n = 0;
        for (final r in (jsonDecode(body) as List)) {
          final ref = '${(r as Map)['ref'] ?? ''}';
          final k = int.tryParse(ref.split(_tagPre).last) ?? 0;
          if (k > n) n = k;
        }
        latest = n;
        assetApi = '';
        if (n > 0) {
          final rq2 = await c.getUrl(Uri.parse('$_apiRel' '$_tagPre$n'));
          rq2.headers.set('Accept', 'application/vnd.github+json');
          _auth(rq2);
          final rs2 = await rq2.close().timeout(const Duration(seconds: 12));
          final b2 = await rs2.transform(utf8.decoder).join();
          if (rs2.statusCode == 200) {
            notes = notesOf('${(jsonDecode(b2) as Map)['body'] ?? ''}');
            // ใช้ตัวติดตั้ง (Setup.exe) ก่อน — Windows ยอมให้ติดตั้งทับแบบเงียบ · ไม่มีค่อยใช้ zip
            final all = (((jsonDecode(b2) as Map)['assets'] as List?) ?? []).cast<Map>();
            final setup = all.where((a) => '${a['name']}'.toLowerCase().endsWith(kLivelog || kLauncher ? '.apk' : 'setup.exe'));
            final zip = all.where((a) => '${a['name']}'.endsWith('.zip'));
            _assetIsSetup = setup.isNotEmpty;
            if (setup.isNotEmpty) {
              assetApi = '${setup.first['url']}';
            } else if (zip.isNotEmpty) {
              assetApi = '${zip.first['url']}';
            }
          }
          if (assetApi.isEmpty) latest = kBuild;   // ยังสร้างไฟล์ไม่เสร็จ → ถือว่ายังไม่มีตัวใหม่
        }
      } else {
      final j = jsonDecode(body) as Map<String, dynamic>;
      latest = int.tryParse('${j['tag_name'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      final assets = (j['assets'] as List?) ?? [];
      assetApi = assets.isNotEmpty ? '${assets.first['url']}' : '';
      }
      s.setUpdateSeen(latest, assetApi);
      status = hasNew ? 'มีเวอร์ชันใหม่ ${verName(latest)}' : 'ล่าสุดแล้ว ($kVersion)';
      AppLog.i('เช็กอัปเดต: $status');
    } catch (e) {
      status = _why(e);
      AppLog.e('เช็กอัปเดตไม่ได้', e);
    } finally {
      c.close(force: true);
      await _netClose();
      busy = false;
      notifyListeners();
    }
  }

  // ---------------- เฟิร์มแวร์ C3 ล่าสุด (release c3-latest ที่ CI สร้าง)
  static const _apiRel = 'https://api.github.com/repos/kittitouch2404/didissnap/releases/tags/';
  /// รุ่นของตัวที่ต่ออยู่: 'c3' = ESP32-C3 · 'sl' = ESP32 รุ่นแรก (Bluetooth ธรรมดา) — ใช้ไฟล์คนละตัว
  String fam = 'c3';
  void setFam(String fw) {
    final f = fw.startsWith('sl ') ? 'sl' : (fw.startsWith('c3 ') ? 'c3' : '');
    if (f.isEmpty || f == fam) return;
    fam = f;
    c3Latest = '';
    c3Asset = '';
    checkC3(force: true);
  }
  String c3Latest = ''; // เช่น "c3 2026.11.26b" ("" = ยังไม่รู้)
  String c3Asset = '';
  DateTime _c3At = DateTime.fromMillisecondsSinceEpoch(0);
  bool _c3Busy = false;

  /// เช็กเวอร์ชันเฟิร์มแวร์ C3 ล่าสุด (ไม่เกินทุก 1 ชม. ยกเว้น force)
  Future<void> checkC3({bool force = false}) async {
    if (_c3Busy || (!force && DateTime.now().difference(_c3At).inMinutes < 60)) return;
    _c3Busy = true;
    await _ensureCtx();
    final c = _client();
    await _netOpen();
    try {
      // เน็ต 4G ในสนามช้า/สะดุดได้: รอนานขึ้น + ลองใหม่ 3 รอบ
      late HttpClientResponse rs;
      late String body;
      for (var t = 1;; t++) {
        try {
          final rq = await c.getUrl(Uri.parse('$_apiRel$fam-latest')).timeout(const Duration(seconds: 20));
          rq.headers.set('Accept', 'application/vnd.github+json');
          _auth(rq);
          rs = await rq.close().timeout(const Duration(seconds: 25));
          body = await rs.transform(utf8.decoder).join().timeout(const Duration(seconds: 25));
          break;
        } catch (e) {
          if (t >= 3) rethrow;
          AppLog.i('เช็กเฟิร์มแวร์ Superlink: ลองใหม่ ($t) $e');
          await Future<void>.delayed(Duration(seconds: 2 * t));
        }
      }
      if (rs.statusCode != 200) throw Exception('HTTP ${rs.statusCode}');
      final j = jsonDecode(body) as Map<String, dynamic>;
      final m = RegExp('FW:\\s*($fam [0-9.]+[a-z]?)').firstMatch('${j['body'] ?? ''}');
      c3Latest = m?.group(1) ?? '';
      c3Asset = '';
      for (final a in (j['assets'] as List? ?? [])) {
        if ('${a['name']}' == (fam == 'sl' ? 'didi_sl_esp32.bin' : 'didi_c3_gateway.bin')) c3Asset = '${a['url']}';
      }
      _c3At = DateTime.now();
      AppLog.i('Superlink firmware latest: ${c3Latest.isEmpty ? '?' : c3Latest}');
      notifyListeners();
    } catch (e) {
      AppLog.e('เช็กเฟิร์มแวร์ Superlink ไม่ได้', e);
    } finally {
      c.close(force: true);
      await _netClose();
      _c3Busy = false;
    }
  }

  /// ไฟล์เฟิร์มแวร์จอล่าสุด (release screens-latest) · คืน (ไฟล์, วันที่บิลด์) · null = โหลดไม่ได้
  Future<(Uint8List, String)?> downloadScreen(String name) async {
    await _ensureCtx();
    final c = _client();
    await _netOpen();
    String url = '', at = '';
    try {
      final rq = await c.getUrl(Uri.parse('${_apiRel}screens-latest')).timeout(const Duration(seconds: 20));
      rq.headers.set('Accept', 'application/vnd.github+json');
      _auth(rq);
      final rs = await rq.close().timeout(const Duration(seconds: 25));
      final body = await rs.transform(utf8.decoder).join().timeout(const Duration(seconds: 25));
      if (rs.statusCode != 200) throw Exception('HTTP ${rs.statusCode}');
      for (final a in ((jsonDecode(body) as Map)['assets'] as List? ?? [])) {
        if ('${a['name']}' == name) {
          url = '${a['url']}';
          at = '${a['updated_at'] ?? ''}'.split('T').first;
        }
      }
    } catch (e) {
      AppLog.e('เช็กเฟิร์มแวร์จอไม่ได้', e);
    } finally {
      c.close(force: true);
      await _netClose();
    }
    if (url.isEmpty) return null;
    final b = await _download(url);
    return b == null ? null : (b, at);
  }

  /// โหลดไฟล์เฟิร์มแวร์ C3 ล่าสุด (สำหรับอัปเดตผ่าน Bluetooth)
  Future<Uint8List?> downloadC3() async {
    if (c3Asset.isEmpty) await checkC3(force: true);
    if (c3Asset.isEmpty) return null;
    return _download(c3Asset);
  }

  Future<Uint8List?> _download(String asset) async {
    await _ensureCtx();
    await _netOpen();
    try {
      // เน็ต 4G ในสนามช้า/สะดุดได้: ลองใหม่ 3 รอบ · หยุดนิ่งเกิน 30 วิ = ถือว่าสะดุด
      for (var t = 1; t <= 3; t++) {
        final c = _client()..autoUncompress = false;
        try {
          final rq = await c.getUrl(Uri.parse(asset)).timeout(const Duration(seconds: 20));
          rq.followRedirects = false;
          rq.headers.set('Accept', 'application/octet-stream');
          _auth(rq);
          var rs = await rq.close().timeout(const Duration(seconds: 30));
          if (rs.isRedirect || rs.statusCode == 302 || rs.statusCode == 301) {
            final loc = rs.headers.value(HttpHeaders.locationHeader);
            await rs.drain<void>();
            if (loc == null) return null;
            final rq2 = await c.getUrl(Uri.parse(loc)).timeout(const Duration(seconds: 20));
            rq2.headers.set('User-Agent', 'didissnap-app');
            rs = await rq2.close().timeout(const Duration(seconds: 30));
          }
          if (rs.statusCode != 200) throw Exception('HTTP ${rs.statusCode}');
          final b = <int>[];
          await for (final ch in rs.timeout(const Duration(seconds: 30))) {
            b.addAll(ch);
          }
          return Uint8List.fromList(b);
        } catch (e) {
          AppLog.e('โหลดเฟิร์มแวร์ไม่ได้ (ครั้งที่ $t)', e);
          if (t < 3) await Future<void>.delayed(Duration(seconds: 2 * t));
        } finally {
          c.close(force: true);
        }
      }
      return null;
    } finally {
      await _netClose();
    }
  }


  /// โหลด APK มาไว้ในแอป แล้วเปิดหน้าติดตั้ง
  Future<void> downloadAndInstall() async {
    if (busy || assetApi.isEmpty) return;
    busy = true;
    progress = 0;
    status = 'กำลังโหลด...';
    notifyListeners();
    await _ensureCtx();
    onBeforeDownload?.call(); // คืนแรม (แคช GIF ฯลฯ) ก่อนโหลดไฟล์ใหญ่
    final c = _client()..autoUncompress = false;
    await _netOpen();
    try {
      final d = await getTemporaryDirectory();
      final dir = Directory('${d.path}/updates');
      await dir.create(recursive: true);
      final winSetup = kDesktop && _assetIsSetup;
      final f = File('${dir.path}/${kToyota && !kDesktop ? 'Didislivelog_T.apk' : kLivelog ? 'Didislivelog.apk' : kLauncher ? 'DidiLauncher.apk' : !kDesktop ? 'Didissnap.apk' : (winSetup ? 'Didissnap_Setup.exe' : 'Didissnap_Windows.zip')}');
      // โหลดต่อจากที่ค้าง: ไฟล์ .part ของเวอร์ชันเดียวกัน (แอปเด้ง/เน็ตหลุดกลางทาง ไม่ต้องเริ่มใหม่)
      final part = File('${f.path}.part');
      final tagF = File('${f.path}.tag');
      final want = '$latest|$assetApi';
      var have = 0;
      try {
        if (part.existsSync() && tagF.existsSync() && tagF.readAsStringSync() == want) {
          have = part.lengthSync();
        } else {
          if (part.existsSync()) part.deleteSync();
          tagF.writeAsStringSync(want);
        }
      } catch (_) {
        have = 0;
      }
      // 1) API ของไฟล์ -> ได้ลิงก์ชั่วคราว (redirect)  2) โหลดจากลิงก์นั้นโดยไม่ส่ง token ต่อ
      final rq = await c.getUrl(Uri.parse(assetApi));
      rq.followRedirects = false;
      rq.headers.set('Accept', 'application/octet-stream');
      _auth(rq);
      var rs = await rq.close();
      if (rs.isRedirect || rs.statusCode == 302 || rs.statusCode == 301) {
        final loc = rs.headers.value(HttpHeaders.locationHeader);
        await rs.drain<void>();
        if (loc == null) throw Exception('no redirect');
        final rq2 = await c.getUrl(Uri.parse(loc));
        rq2.headers.set('User-Agent', 'didissnap-app');
        if (have > 0) rq2.headers.set('Range', 'bytes=$have-');
        rs = await rq2.close();
      }
      if (rs.statusCode == 416) {
        // ไฟล์ .part ครบแล้ว (หรือเสีย) → ถ้าครบก็ใช้ได้เลย
        await rs.drain<void>();
      } else if (rs.statusCode != 200 && rs.statusCode != 206) {
        throw Exception('HTTP ${rs.statusCode}');
      }
      if (rs.statusCode == 200) have = 0; // เซิร์ฟเวอร์ไม่รับโหลดต่อ → เริ่มใหม่
      final total = rs.statusCode == 416 ? have : (rs.contentLength > 0 ? have + rs.contentLength : -1);
      if (rs.statusCode != 416) {
        final sink = part.openWrite(mode: have > 0 ? FileMode.append : FileMode.write);
        var got = have;
        var lastUi = DateTime.now();
        // addStream = เขียนลงดิสก์ทันตามที่โหลดมา (ไม่กองข้อมูลค้างในแรมจนแอปเด้ง)
        await sink.addStream(rs.map((ch) {
          got += ch.length;
          final now = DateTime.now();
          if (total > 0 && now.difference(lastUi).inMilliseconds >= 250) {
            lastUi = now;
            progress = got / total;
            notifyListeners();
          }
          return ch;
        }));
        await sink.flush();
        await sink.close();
        if (total > 0 && got < total) throw Exception('โหลดไม่ครบ ($got/$total) — กดอีกครั้งเพื่อโหลดต่อ');
      }
      if (f.existsSync()) f.deleteSync();
      part.renameSync(f.path);
      try {
        tagF.deleteSync();
      } catch (_) {}
      if (kDesktop) {
        status = 'โหลดเสร็จ — กำลังติดตั้ง โปรแกรมจะปิดแล้วเปิดใหม่เอง';
        progress = -1;
        notifyListeners();
        if (winSetup) {
          await _runSetup(f);
        } else {
          await _installWin(f);
        }
        return;
      }
      status = 'โหลดเสร็จ — กด "ติดตั้ง" ในหน้าต่างที่ขึ้นมา';
      progress = -1;
      notifyListeners();
      final ok = await Native.installApk(f.path);
      if (!ok) status = 'เปิดหน้าติดตั้งไม่ได้ — อนุญาต "ติดตั้งแอปที่ไม่รู้จัก" ให้แอปนี้ แล้วกดอีกครั้ง';
    } catch (e) {
      status = 'โหลดไม่สำเร็จ ($e)';
      AppLog.e('โหลดอัปเดตไม่สำเร็จ', e);
    } finally {
      c.close(force: true);
      await _netClose();
      busy = false;
      progress = -1;
      notifyListeners();
    }
  }

  /// คอม: รันตัวติดตั้งแบบเงียบ (ไม่มีหน้าต่าง ไม่ต้องกดอะไร) → Setup ปิดโปรแกรมเก่า ติดตั้งทับ แล้วเปิดตัวใหม่ให้เอง
  Future<void> _runSetup(File setup) async {
    final log = '${setup.parent.path}${Platform.pathSeparator}didissnap_setup.log';
    AppLog.i('อัปเดตโปรแกรม Windows ด้วยตัวติดตั้ง: ${setup.path} (log: $log)');
    try {
      await Process.start(setup.path, ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CLOSEAPPLICATIONS', '/LOG=$log'],
          mode: ProcessStartMode.detached);
    } catch (e) {
      status = 'เปิดตัวติดตั้งไม่ได้ ($e) — เปิดไฟล์ ${setup.path} เองได้';
      AppLog.e('เปิดตัวติดตั้งไม่ได้', e);
      notifyListeners();
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    exit(0);
  }

  /// คอม: แตกไฟล์ zip ไว้ข้าง ๆ → สคริปต์ PowerShell รอโปรแกรมปิด → คัดลอกทับโฟลเดอร์เดิม → เปิดใหม่
  Future<void> _installWin(File zip) async {
    final sep = Platform.pathSeparator;
    final tmp = Directory('${zip.parent.path}${sep}win_new');
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    tmp.createSync(recursive: true);
    final arc = ZipDecoder().decodeBytes(await zip.readAsBytes());
    for (final e in arc) {
      final p = '${tmp.path}$sep${e.name.replaceAll('/', sep)}';
      if (e.isFile) {
        final o = File(p);
        o.parent.createSync(recursive: true);
        o.writeAsBytesSync(e.content as List<int>);
      } else {
        Directory(p).createSync(recursive: true);
      }
    }
    final inner = Directory('${tmp.path}${sep}Didissnap');
    final src = inner.existsSync() ? inner.path : tmp.path;
    final exe = Platform.resolvedExecutable;
    final dst = File(exe).parent.path;
    String q(String x) => "'${x.replaceAll("'", "''")}'";
    final ps = File('${zip.parent.path}${sep}didissnap_update.ps1');
    final script = [
      r"$ErrorActionPreference = 'SilentlyContinue'",
      'Start-Transcript -Path ${q('${zip.parent.path}${sep}didissnap_update.log')} -Force',
      '\$p = $pid',
      r'for ($i = 0; $i -lt 150 -and (Get-Process -Id $p); $i++) { Start-Sleep -Milliseconds 200 }',
      'Copy-Item -Path (Join-Path ${q(src)} "*") -Destination ${q(dst)} -Recurse -Force',
      'Start-Process -FilePath ${q(exe)}',
      'Remove-Item -Recurse -Force ${q(tmp.path)}',
      'Remove-Item -Force ${q(zip.path)}',
    ].join('\r\n');
    await ps.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(script)]);   // BOM: PowerShell อ่านชื่อโฟลเดอร์ภาษาไทยถูก
    AppLog.i('อัปเดตโปรแกรม Windows: $src -> $dst');
    await Process.start('powershell.exe',
        ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ps.path],
        mode: ProcessStartMode.detached);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    exit(0);
  }
}
