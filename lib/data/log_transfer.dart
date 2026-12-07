// log_transfer.dart — ย้าย log จากจอรถ (แอนดรอยด์) ไปคอม (Windows)
//  จอรถ: รวม log หน้าปัด (CSV ตามโฟลเดอร์ชื่อรถ) + รอบสนาม (lap_….json + lap_…_data.csv) เป็นไฟล์ .zip ไว้ใน Download
//  คอม: "นำเข้าจากจอรถ (.zip)" → แตกไฟล์เข้าโฟลเดอร์ log / laps ของโปรแกรม แล้วเปิดใน Timeplot / Lap log composition ได้ทันที
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';

import 'laptimer.dart' show LapTimer;
import 'native.dart';
import 'services.dart' show DataLogger;

String _rel(String base, String p) {
  final b = base.replaceAll('\\', '/'), q = p.replaceAll('\\', '/');
  return q.startsWith('$b/') ? q.substring(b.length + 1) : q.split('/').last;
}

/// จอรถ: สร้าง .zip ของ log (days = 0 ทั้งหมด / 1 วันนี้ / 7 สัปดาห์นี้) แล้วเก็บไว้ใน Download
/// คืน (ชื่อไฟล์ หรือ null ถ้าไม่สำเร็จ, จำนวนไฟล์)
Future<(String?, int)> exportCarLogs({int days = 0}) async {
  final a = Archive();
  var n = 0;
  final now = DateTime.now();
  final from = days <= 0 ? null : DateTime(now.year, now.month, now.day).subtract(Duration(days: days - 1));
  bool keep(File f) {
    if (from == null) return true;
    try {
      return !f.lastModifiedSync().isBefore(from);
    } catch (_) {
      return false;
    }
  }

  void add(String prefix, Directory d, bool Function(String name) want) {
    if (!d.existsSync()) return;
    for (final f in d.listSync(recursive: true).whereType<File>()) {
      final name = f.path.replaceAll('\\', '/').split('/').last;
      if (!want(name) || !keep(f)) continue;
      try {
        final b = f.readAsBytesSync();
        a.addFile(ArchiveFile('$prefix/${_rel(d.path, f.path)}', b.length, b));
        n++;
      } catch (_) {}
    }
  }

  add('logs', await DataLogger.dir(), (x) => x.endsWith('.csv') || x.endsWith('.json'));
  add('laps', await LapTimer.dir(), (x) => x.startsWith('lap_') && (x.endsWith('.json') || x.endsWith('_data.csv')));
  if (n == 0) return (null, 0);
  final out = ZipEncoder().encode(a);
  String two(int x) => x.toString().padLeft(2, '0');
  final name = 'didislivelog_logs_${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}.zip';
  final t = File('${(await getTemporaryDirectory()).path}/$name');
  await t.writeAsBytes(out);
  final ok = await Native.saveToDownloads(t.path, name, 'application/zip');
  try {
    t.deleteSync();
  } catch (_) {}
  return (ok ? name : null, n);
}

/// คอม: แตกไฟล์ .zip จากจอรถเข้าโฟลเดอร์ log / laps (ไฟล์ที่มีอยู่แล้วขนาดเท่ากัน = ข้าม)
/// คืน (ไฟล์ใหม่, ข้ามเพราะมีแล้ว) · โยน Exception ถ้าไม่ใช่ไฟล์จากจอรถ
Future<(int, int)> importCarLogs(String zipPath) async {
  final arc = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());
  final logs = await DataLogger.dir(), laps = await LapTimer.dir();
  var added = 0, same = 0, seen = 0;
  for (final e in arc.files) {
    if (!e.isFile) continue;
    final n = e.name.replaceAll('\\', '/');
    final Directory base;
    String rel;
    if (n.startsWith('logs/')) {
      base = logs;
      rel = n.substring(5);
    } else if (n.startsWith('laps/')) {
      base = laps;
      rel = n.substring(5);
    } else {
      continue;
    }
    if (rel.contains('..') || rel.isEmpty) continue;
    seen++;
    final f = File('${base.path}/$rel');
    final data = e.content as List<int>;
    if (f.existsSync() && f.lengthSync() == data.length) {
      same++;
      continue;
    }
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data);
    added++;
  }
  if (seen == 0) throw Exception('ไม่ใช่ไฟล์ log จากจอรถ (ต้องเป็น didislivelog_logs_….zip)');
  return (added, same);
}
