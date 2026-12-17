import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../settings.dart';
import 'gallery_picker.dart';

/// Didi Launcher · คลังรูปในช่องค่า: นำเข้าหลายไฟล์ครั้งเดียว (ก๊อปเก็บในแอป · เรียงตามชื่อไฟล์)
class TilePics {
  static Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/lnpic');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static String _name(String p) => p.split(RegExp(r'[\\/]')).last.toLowerCase();

  /// เลือกหลายไฟล์ → เพิ่มต่อท้ายคลัง · คืนจำนวนที่เพิ่ม
  static Future<int> add(AppSettings s, BuildContext context) async {
    final picked = await pickImagesSmart(context);
    if (picked.isEmpty) return 0;
    picked.sort((a, b) => _name(a).compareTo(_name(b)));
    final dir = await _dir();
    final list = s.lnPicLib;
    var n = 0;
    for (final (i, src) in picked.indexed) {
      final f = File(src);
      try {
        final head = await f.openRead(0, 12).fold<List<int>>([], (a, b) => a..addAll(b));
        String? ext;
        if (head.length >= 6 && head[0] == 0x47 && head[1] == 0x49 && head[2] == 0x46) {
          ext = '.gif';
        } else if (head.length >= 3 && head[0] == 0xFF && head[1] == 0xD8) {
          ext = '.jpg';
        } else if (head.length >= 4 && head[0] == 0x89 && head[1] == 0x50 && head[2] == 0x4E && head[3] == 0x47) {
          ext = '.png';
        } else if (head.length >= 12 && head[0] == 0x52 && head[1] == 0x49 && head[8] == 0x57 && head[9] == 0x45) {
          ext = '.webp';
        }
        if (ext == null) continue;
        final dst = '${dir.path}/p_${DateTime.now().millisecondsSinceEpoch}_$i$ext';
        await f.copy(dst);
        list.add(dst);
        n++;
      } catch (_) {
      } finally {
        try {
          if (src.contains('/cache/')) f.deleteSync();
        } catch (_) {}
      }
    }
    s.lnPicLib = list;
    return n;
  }

  /// ล้างคลัง + ค่าที่ตั้งไว้ทั้งหมด
  static Future<void> clear(AppSettings s) async {
    for (final p in s.lnPicLib) {
      try {
        File(p).deleteSync();
      } catch (_) {}
    }
    s.lnPicLib = [];
    for (final k in ['alarm', 'warn', 'warm', for (var i = 0; i < 6; i++) 'tile$i']) {
      s.setLnPicFor(k, '');
    }
  }
}
