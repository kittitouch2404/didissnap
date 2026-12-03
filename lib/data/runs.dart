// runs.dart — เก็บรอบวิ่งตามรถ (คอม): โฟลเดอร์ = ทะเบียน · ชื่อไฟล์ = ทะเบียน_runN_วันที่_เวลา(_หมายเหตุ).csv
//  ข้อมูลรถ/รอบ เก็บไฟล์ .json คู่กับ .csv (ชื่อเดียวกัน) ไว้ใช้ทำรายงาน
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../settings.dart';
import 'services.dart';

class RunMeta {
  RunMeta(this.m);
  final Map<String, dynamic> m;
  String get model => '${m['model'] ?? ''}';
  String get plate => '${m['plate'] ?? ''}';
  String get customer => '${m['customer'] ?? ''}';
  String get carNote => '${m['carNote'] ?? ''}';
  String get note => '${m['note'] ?? ''}';
  int get run => (m['run'] as num?)?.toInt() ?? 0;
  bool get auto => m['auto'] == true;
  String get date => '${m['date'] ?? ''}';

  /// อ่าน .json ที่อยู่คู่กับไฟล์ log (ไม่มี = เดาจากชื่อไฟล์/โฟลเดอร์)
  static RunMeta of(File csv) {
    final j = File(csv.path.replaceFirst(RegExp(r'\.[A-Za-z]+$'), '.json'));
    try {
      if (j.existsSync()) {
        final v = jsonDecode(j.readAsStringSync());
        if (v is Map<String, dynamic>) return RunMeta(v);
      }
    } catch (_) {}
    final name = csv.path.split(RegExp(r'[\\/]')).last;
    final r = RegExp(r'_run(\d+)_').firstMatch(name);
    final parts = csv.path.split(RegExp(r'[\\/]'));
    return RunMeta({
      'plate': r != null && parts.length > 1 ? parts[parts.length - 2] : '',
      'run': r == null ? 0 : int.parse(r[1]!),
      'date': csv.existsSync() ? csv.lastModifiedSync().toString().substring(0, 19) : '',
    });
  }
}

class Runs {
  /// ชื่อโฟลเดอร์รถ (ทะเบียน ถ้าไม่มีใช้รุ่น)
  static String carFolder(AppSettings s) {
    final p = DataLogger.safe(s.runCar);
    return p.isNotEmpty ? p : DataLogger.safe(s.sessModel);
  }

  static Future<Directory?> carDir(AppSettings s) async {
    final c = carFolder(s);
    if (c.isEmpty) return null;
    final root = await DataLogger.dir();
    return Directory('${root.path}${Platform.pathSeparator}$c');
  }

  /// เลขรอบถัดไปของรถคันนี้
  static Future<int> nextRun(AppSettings s) async {
    final d = await carDir(s);
    if (d == null || !d.existsSync()) return 1;
    var n = 0;
    for (final f in d.listSync().whereType<File>()) {
      final m = RegExp(r'_run(\d+)_').firstMatch(f.path.split(RegExp(r'[\\/]')).last);
      if (m != null) n = math.max(n, int.parse(m[1]!));
    }
    return n + 1;
  }

  /// ย้ายไฟล์ log ที่เพิ่งอัดเข้าโฟลเดอร์รถ + เขียน .json ข้อมูลรถ/รอบ · คืนไฟล์ใหม่ (null = ไม่ได้ย้าย)
  static Future<File?> save(AppSettings s, String path, {String note = '', bool auto = false}) async {
    final src = File(path);
    if (!src.existsSync()) return null;
    final nn = DataLogger.safe(note);
    final d = await carDir(s);
    if (d == null) {
      if (nn.isEmpty) return src;
      final dst = path.replaceFirst(RegExp(r'\.csv$'), '_$nn.csv');
      await src.rename(dst);
      return File(dst);
    }
    await d.create(recursive: true);
    final n = await nextRun(s);
    final t = src.lastModifiedSync();
    String two(int x) => x.toString().padLeft(2, '0');
    final stamp = '${t.year}-${two(t.month)}-${two(t.day)}_${two(t.hour)}-${two(t.minute)}-${two(t.second)}';
    final cn = carFolder(s);
    final name = '${cn}_run${n}_$stamp${nn.isEmpty ? '' : '_$nn'}.csv';
    final dst = File('${d.path}${Platform.pathSeparator}$name');
    try {
      await src.rename(dst.path);
    } catch (_) {
      await src.copy(dst.path);
      await src.delete();
    }
    try {
      await File(dst.path.replaceFirst(RegExp(r'\.csv$'), '.json')).writeAsString(jsonEncode({
        'model': s.sessModel,
        'plate': s.runCar,
        'customer': s.sessCustomer,
        'carNote': s.sessNote,
        'note': note.trim(),
        'run': n,
        'auto': auto,
        'date': '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}',
      }));
    } catch (_) {}
    return dst;
  }
}
