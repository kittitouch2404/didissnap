import 'dart:typed_data';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';

import 'app_log.dart';

/// คอม (Windows): ไม่มีโค้ด Kotlin → ใช้ตัวเลือกไฟล์ของ Windows แทน
bool get _desk => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

Future<String?> _deskPick(List<String> ext) async {
  try {
    final f = await openFile(acceptedTypeGroups: [
      if (ext.isEmpty) const XTypeGroup(label: 'ทุกไฟล์') else XTypeGroup(label: ext.join(', '), extensions: ext),
    ]);
    if (f == null) return null;
    // คัดลอกไปโฟลเดอร์ชั่วคราว (โค้ดเดิมลบไฟล์ที่เลือกหลังใช้ — ห้ามลบไฟล์ต้นฉบับของผู้ใช้)
    final tmp = await getTemporaryDirectory();
    final name = f.path.split(RegExp(r'[\\/]')).last;
    final out = File('${tmp.path}${Platform.pathSeparator}pick_${DateTime.now().millisecondsSinceEpoch}_$name');
    await File(f.path).copy(out.path);
    return out.path;
  } catch (_) {
    return null;
  }
}

/// ช่องทางคุยกับโค้ด Kotlin (MainActivity.kt)
class Native {
  static const MethodChannel m = MethodChannel('didissnap/native');
  static const EventChannel btStream = EventChannel('didissnap/bt/stream');

  /// ผูกการเชื่อมต่อเน็ตของแอปเข้ากับ WiFi
  /// (จำเป็นตอนต่อ WiFi ที่ไม่มีอินเทอร์เน็ต เช่น ESP32 / ELM327 WiFi
  /// ไม่งั้น Android อาจส่งข้อมูลออกทางเน็ตมือถือแทน)
  static Future<bool> canOverlay() async {
    try {
      return (await m.invokeMethod<bool>('canOverlay')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _call(String name) async {
    try {
      await m.invokeMethod(name);
    } catch (_) {}
  }

  static Future<void> requestOverlay() => _call('requestOverlay');
  static Future<void> batterySettings() => _call('batterySettings');
  static Future<void> requestNotif() => _call('requestNotif');

  /// ขอสิทธิ์สแกน BLE เบื้องหลัง (เปิดแอปเมื่อเจอ Superlink) · true = ครบแล้ว
  static Future<bool> bleAutoPerm() async {
    try {
      return await m.invokeMethod<bool>('bleAutoPerm') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// สถานะสแกน BLE เบื้องหลัง: supported / missing / armed / err / seen (วินาที, -1 = ยังไม่เคยเจอ) / btOn
  static Future<Map<String, dynamic>> bleAutoStatus() async {
    try {
      final r = await m.invokeMethod<Map<dynamic, dynamic>>('bleAutoStatus');
      return {for (final e in (r ?? const {}).entries) '${e.key}': e.value};
    } catch (_) {
      return const {};
    }
  }

  /// บอกฝั่ง Android ว่าตอนนี้เปิดหน้าไหน (ตัวจับจอค้างจดลง log ว่าค้างที่หน้าไหน)
  static void setCurPage(String id) {
    if (!Platform.isAndroid) return;
    try {
      m.invokeMethod('curPage', id).catchError((_) => null);
    } catch (_) {}
  }

  /// ให้ฝั่ง Android เริ่ม/หยุด service และอัปเดตการแสดงบนหน้าล็อก
  static Future<void> syncAutoStart() => _call('syncAutoStart');

  /// แอปถูกเปิดเองเพราะอะไร (boot / wake / acc / power / bluetooth) null = ผู้ใช้เปิดเอง
  static Future<String?> launchReason() async {
    try {
      return await m.invokeMethod<String>('launchReason');
    } catch (_) {
      return null;
    }
  }

  /// เลือกไฟล์เสียงจากเครื่อง -> path ของไฟล์ที่ก๊อปไว้ในแอป (null = ยกเลิก)
  static Future<String?> pickAudio() async {
    if (_desk) return _deskPick(const ['mp3', 'm4a', 'wav', 'ogg', 'aac']);
    try {
      return await m.invokeMethod<String>('pickAudio');
    } catch (_) {
      return null;
    }
  }

  /// เสียงเตือน (0 บี๊บ, 1 เตือนแรง, 2 shift, 3 เตือนยาว)
  /// เสียงเตือนแบบที่เลือก (ดู AlertEngine.sounds)  text = คำพูดของเสียงพูด
  static Future<void> alertSound(int id, int vol, String text) async {
    try {
      await m.invokeMethod('alertSound', {'id': id, 'vol': vol, 'text': text});
    } catch (_) {}
  }

  /// ผู้ช่วยเตือน: พูดภาษาไทย (rate / vol เป็น %)
  /// ประมาณเวลาที่เสียงพูดจะจบ (ใช้ขยับปากตัวละคร 3D)
  static DateTime ttsUntil = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<void> ttsSpeak(String text, {int rate = 100, int vol = 90, int pitch = 100}) async {
    ttsUntil = DateTime.now().add(Duration(milliseconds: 300 + text.length * 7200 ~/ (rate < 30 ? 30 : rate)));
    try {
      await m.invokeMethod('ttsSpeak', {'text': text, 'rate': rate, 'vol': vol, 'pitch': pitch});
    } catch (_) {}
  }

  static Future<void> ttsStop() async {
    ttsUntil = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      await m.invokeMethod('ttsStop');
    } catch (_) {}
  }

  /// 'init' · 'ok' (มีเสียงไทย) · 'no-thai' · 'none' · '' = ใช้ไม่ได้ (Windows / แอปเก่า)
  static Future<String> ttsStatus() async {
    try {
      return await m.invokeMethod<String>('ttsStatus') ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<bool> ttsSettings() async {
    try {
      return await m.invokeMethod<bool>('ttsSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> tone(int kind, int ms, int vol) async {
    try {
      await m.invokeMethod('tone', {'kind': kind, 'ms': ms, 'vol': vol});
    } catch (_) {}
  }

  /// ความสว่างจอของแอป 0..1  (ติดลบ = ตามระบบ)
  static Future<void> brightness(double v) async {
    try {
      await m.invokeMethod('brightness', {'v': v});
    } catch (_) {}
  }

  static Future<bool> saveToDownloads(String path, String name, String mime) async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      // คอม: คัดลอกไปโฟลเดอร์ Downloads ของผู้ใช้
      try {
        final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '';
        if (home.isEmpty) return false;
        final dir = Directory('$home${Platform.pathSeparator}Downloads');
        if (!dir.existsSync()) dir.createSync(recursive: true);
        await File(path).copy('${dir.path}${Platform.pathSeparator}$name');
        return true;
      } catch (_) {
        return false;
      }
    }
    try {
      return (await m.invokeMethod<bool>('saveToDownloads', {'path': path, 'name': name, 'mime': mime})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> pickText() async {
    if (_desk) {
      final p = await _deskPick(const ['txt', 'csv', 'json']);
      return p == null ? null : File(p).readAsString();
    }
    try {
      return await m.invokeMethod<String>('pickText');
    } catch (_) {
      return null;
    }
  }

  static const EventChannel gps = EventChannel('didissnap/gps');
  static const EventChannel gpsFast = EventChannel('didissnap/gpsfast');

  static Future<String> deviceInfo() async {
    if (_desk) return 'PC ${Platform.operatingSystem} ${Platform.operatingSystemVersion} · CPU ${Platform.numberOfProcessors}';
    try {
      return (await m.invokeMethod<String>('deviceInfo')) ?? '?';
    } catch (_) {
      return '?';
    }
  }

  static Future<bool> installApk(String path) async {
    try {
      return (await m.invokeMethod<bool>('installApk', {'path': path})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openUrl(String url) async {
    if (Platform.isWindows) {
      try {
        await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
        return true;
      } catch (_) {
        return false;
      }
    }
    try {
      return (await m.invokeMethod<bool>('openUrl', {'url': url})) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Bluetooth ของแอนดรอยด์: {feature, le, adapter, on, sdk} · null = เช็กไม่ได้ (Windows / แอปเก่า)
  static Future<Map<String, dynamic>?> btSysInfo() async {
    if (Platform.isWindows) return null;
    try {
      final r = await m.invokeMethod<Map<dynamic, dynamic>>('btSysInfo');
      return r?.map((k, v) => MapEntry('$k', v));
    } catch (_) {
      return null;
    }
  }

  /// เรียกหน้าต่างเปิด Bluetooth ของระบบ: 'perm' (ขอสิทธิ์ก่อน) · 'request' · 'settings' · 'all' · 'none'
  static Future<String> btSysEnable() async {
    try {
      return (await m.invokeMethod<String>('btSysEnable')) ?? 'none';
    } catch (_) {
      return 'none';
    }
  }

  /// ขอสิทธิ์ GPS (true = มีสิทธิ์แล้ว)
  static Future<bool> gpsPermission() async {
    try {
      return (await m.invokeMethod<bool>('gpsPermission')) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// แผนที่แบ่งจอ: exit = ออกจากแบ่งจอ
  /// คืน 'split' (แบ่งจอแล้ว) · 'adjacent' · 'full' (แบ่งไม่ได้ เปิดเต็มจอ) · 'nomaps' · 'exit' · 'noexit'
  static Future<String> mapSplit({bool exit = false}) async {
    try {
      return await m.invokeMethod<String>('mapSplit', {'exit': exit}) ?? 'full';
    } catch (_) {
      return 'full';
    }
  }

  /// ตัวช่วยแบ่งจอ (Accessibility service) เปิดอยู่ไหม
  static Future<bool> splitHelperOn() async {
    try {
      return await m.invokeMethod<bool>('splitHelperOn') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openAccessibility() async {
    try {
      await m.invokeMethod('openAccessibility');
    } catch (_) {}
  }

  /// เลือกไฟล์ใดก็ได้ -> path ไฟล์ที่ก๊อปไว้ใน cache
  static Future<String?> Function()? pickFileMock;   // เทสเท่านั้น
  static Future<String?> pickFile({String mime = '*/*'}) async {
    if (pickFileMock != null) return pickFileMock!();
    if (_desk) {
      return _deskPick(switch (mime) {
        'image/*' => const ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'],
        'application/zip' => const ['zip'],
        'application/octet-stream' => const ['bin'],
        _ when mime.startsWith('audio') => const ['mp3', 'm4a', 'wav', 'ogg'],
        _ => const <String>[],
      });
    }
    try {
      final r = await m.invokeMethod<String>('pickFile', {'mime': mime});
      if (r == null) AppLog.i('เลือกไฟล์ ($mime): ไม่ได้ไฟล์ · ${await pickInfo()}');
      return r;
    } catch (_) {
      return null;
    }
  }

  /// ตัวเลือกไฟล์ครั้งล่าสุดตอบอะไรกลับมา (มี "· ok" = ผู้ใช้เลือกไฟล์แล้ว)
  static Future<String> pickInfo() async {
    if (_desk) return '';
    try {
      return await m.invokeMethod<String>('pickInfo') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// เลือกหลายไฟล์ (Android) → path ไฟล์ที่ก๊อปไว้ใน cache · ว่าง = ยกเลิก
  static Future<List<String>> pickFiles({String mime = '*/*'}) async {
    if (_desk) {
      final p = await pickFile(mime: mime);
      return p == null ? const [] : [p];
    }
    try {
      final r = await m.invokeMethod<String>('pickFile', {'mime': mime, 'multi': true});
      final l = r == null ? const <String>[] : r.split('\n').where((e) => e.isNotEmpty).toList();
      // เลือกไม่ได้ → ลง log ว่าตัวเลือกไฟล์ของจอตอบอะไรกลับมา
      final info = await m.invokeMethod<String>('pickInfo').catchError((_) => '');
      AppLog.i('เลือกไฟล์ ($mime): ${l.length} ไฟล์ · $info');
      return l;
    } catch (_) {
      return const [];
    }
  }

  /// แกลเลอรีในแอป (ตั้งจาก main) · คืน null = ใช้ไม่ได้ (ไม่ได้สิทธิ์) → ใช้ตัวเลือกไฟล์ของระบบแทน
  static Future<List<String>?> Function(bool multi)? gallery;

  /// เลือกรูป 1 รูป → path ไฟล์ใน cache · แอนดรอยด์ใช้แกลเลอรีในแอปก่อน (จอบางรุ่นตัวเลือกไฟล์ของระบบเปิดไม่ขึ้น)
  static Future<String?> pickImageFile() async {
    if (!_desk && gallery != null) {
      final r = await gallery!(false);
      if (r != null) return r.isEmpty ? null : r.first;
    }
    return pickFile(mime: 'image/*');
  }

  /// เลือกรูปด้วยตัวเลือกไฟล์ของระบบ → ไบต์ต้นฉบับ + นามสกุลจริง (.gif/.jpg/.png/.webp)
  ///  (ตัวเลือกรูปจากแกลเลอรีบางเครื่องแปลง GIF เคลื่อนไหวเป็นภาพนิ่ง) · null = ยกเลิก/ไม่ใช่รูป
  static Future<({Uint8List bytes, String ext})?> pickImageRaw() async {
    final p = await pickImageFile();
    if (p == null) return null;
    final f = File(p);
    try {
      final b = await f.readAsBytes();
      String? ext;
      if (b.length >= 6 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) {
        ext = '.gif';
      } else if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8) {
        ext = '.jpg';
      } else if (b.length >= 4 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
        ext = '.png';
      } else if (b.length >= 12 && b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) {
        ext = '.webp';
      }
      return ext == null ? null : (bytes: b, ext: ext);
    } catch (_) {
      return null;
    } finally {
      try {
        f.deleteSync();
      } catch (_) {}
    }
  }

  static Future<void> unbindWifi() async {
    try {
      await m.invokeMethod('bindWifi', {'on': false});
    } catch (_) {}
  }

  static Future<void> bindWifi() async {
    try {
      await m.invokeMethod('bindWifi', {'on': true});
    } catch (_) {}
  }
}
