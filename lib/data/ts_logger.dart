import 'dart:convert';
import 'dart:io';

import '../platform_info.dart' show kToyota;
import 'app_dirs.dart';
import 'elm_source.dart' show J2534Transport;

/// ตัวบันทึก J2534 (Didis J2534 Logger) — ให้โปรแกรมวิเคราะห์ (เช่น Techstream) ใช้แทนสายจริง แล้วจดข้อความไว้
///  ไฟล์ j2534log.dll (32 บิต) อยู่ในโฟลเดอร์โปรแกรม · ลงทะเบียนใน registry (ต้องสิทธิ์ admin ครั้งเดียว)
///  ส่งผ่านอย่างเดียว: ไม่สร้าง / ไม่แก้ / ไม่บล็อกคำสั่ง · การวิเคราะห์ใช้เฉพาะคำขออ่านค่า (01 / 09 / 21 / 22)
class TsLogger {
  /// Didislivelog_T = Techstream · Didislivelog (Honda) = HDS — ชื่อ / โฟลเดอร์แยกกัน ลงทั้งสองโปรแกรมในเครื่องเดียวได้
  static const name = kToyota ? 'Didis J2534 Logger' : 'Didis J2534 Logger (HDS)';
  static const tool = kToyota ? 'Techstream' : 'HDS';
  static const _key = r'HKLM\SOFTWARE\WOW6432Node\PassThruSupport.04.04\' + name;

  static String get _dir => File(Platform.resolvedExecutable).parent.path;
  static String get dll => '$_dir${Platform.pathSeparator}j2534log.dll';
  static String get _ini => '$_dir${Platform.pathSeparator}j2534log.ini';

  static Future<Directory> logDir() async {
    final d = Directory('${(await appDocs()).path}${Platform.pathSeparator}${kToyota ? 'techstream' : 'hds_log'}');
    await d.create(recursive: true);
    return d;
  }

  static bool get hasDll => File(dll).existsSync();

  /// สายจริงที่ตั้งไว้ (ส่งต่อไปที่ DLL นี้)
  static String get realDll {
    try {
      for (final l in File(_ini).readAsLinesSync()) {
        if (l.startsWith('dll=')) return l.substring(4).trim();
      }
    } catch (_) {}
    return '';
  }

  static Future<void> setReal(String realDll) async {
    final d = await logDir();
    await File(_ini).writeAsString('dll=$realDll\r\nlogdir=${d.path}\r\n');
  }

  static Future<bool> installed() async {
    final r = await Process.run('reg', ['query', _key, '/v', 'FunctionLibrary']);
    return r.exitCode == 0;
  }

  /// ลงทะเบียน / ถอน (ขอสิทธิ์ admin ผ่านหน้าต่าง UAC) · คืน true = สำเร็จ
  static Future<bool> install() async {
    final reg = StringBuffer()
      ..write('Windows Registry Editor Version 5.00\r\n\r\n')
      ..write('[${_key.replaceFirst('HKLM', 'HKEY_LOCAL_MACHINE')}]\r\n')
      ..write('"Name"="$name"\r\n')
      ..write('"Vendor"="Didissnap"\r\n')
      ..write('"FunctionLibrary"="${dll.replaceAll(r'\', r'\\')}"\r\n')
      ..write('"ConfigApplication"=""\r\n');
    for (final p in const ['CAN', 'ISO15765', 'ISO9141', 'ISO14230', 'J1850VPW', 'J1850PWM']) {
      reg.write('"$p"=dword:00000001\r\n');
    }
    final f = File('${Directory.systemTemp.path}${Platform.pathSeparator}didis_j2534log.reg');
    await f.writeAsBytes([0xFF, 0xFE, ..._utf16le(reg.toString())]);
    await _elevated('reg.exe', 'import "${f.path}"');
    return installed();
  }

  static Future<bool> uninstall() async {
    await _elevated('reg.exe', 'delete "$_key" /f');
    return !(await installed());
  }

  static List<int> _utf16le(String s) {
    final out = <int>[];
    for (final c in s.codeUnits) {
      out
        ..add(c & 0xFF)
        ..add(c >> 8);
    }
    return out;
  }

  static Future<void> _elevated(String exe, String args) async {
    final a = args.replaceAll("'", "''");
    await Process.run('powershell', ['-NoProfile', '-Command', "Start-Process -FilePath '$exe' -ArgumentList '$a' -Verb RunAs -Wait -WindowStyle Hidden"]);
  }

  /// สายจริงที่เลือกได้ (ไม่รวมตัวบันทึกเอง)
  static Future<List<(String, String)>> realDevices() async {
    final l = await J2534Transport.devices();
    return [
      for (final d in l)
        if (!d.dll.toLowerCase().endsWith('j2534log.dll')) (d.name, d.dll),
    ];
  }

  /// ไฟล์ใหม่สำหรับบันทึกจากโหมดดักฟังบัส CAN (Superlink) · รูปแบบเดียวกับตัวบันทึก J2534
  static Future<File> newCaptureFile() async {
    final d = await logDir();
    final t = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return File('${d.path}${Platform.pathSeparator}cap_${t.year}${two(t.month)}${two(t.day)}_${two(t.hour)}${two(t.minute)}${two(t.second)}.j2l');
  }

  static Future<List<File>> files() async {
    final d = await logDir();
    final l = d.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.j2l')).toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return l;
  }

  /// อ่านไฟล์บันทึก → คำขออ่านค่าที่มีคำตอบ: (header, คำสั่ง hex, [(ms, ไบต์หลัง echo)])
  static Future<List<TsReq>> parse(File f) async {
    final lines = const LineSplitter().convert(await f.readAsString());
    final pend = <int, (String, List<int>)>{}; // CAN ID ที่ส่ง → คำขอล่าสุด
    final out = <String, TsReq>{};
    for (final l in lines) {
      if (l.startsWith('#')) continue;
      final c = l.split('\t');
      if (c.length < 5) continue;
      final ms = double.tryParse(c[0]) ?? 0;
      final proto = int.tryParse(c[2]) ?? 0;
      final st = int.tryParse(c[3], radix: 16) ?? 0;
      final hex = c[4].trim();
      if ((proto != 5 && proto != 6) || hex.length < 10) continue; // CAN / ISO15765 เท่านั้น
      final b = [for (var i = 0; i + 1 < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)];
      final id = (b[0] << 24) | (b[1] << 16) | (b[2] << 8) | b[3];
      final p = b.sublist(4);
      if (p.isEmpty) continue;
      if (c[1] == 'TX') {
        if (const [0x01, 0x09, 0x21, 0x22].contains(p[0])) {
          pend[id] = (p.map((x) => x.toRadixString(16).padLeft(2, '0')).join().toUpperCase(), p);
        }
        continue;
      }
      if (c[1] != 'RX' || st & 1 == 1) continue; // ข้าม echo ของที่ส่งเอง
      // คู่คำตอบ: 11 บิต 7E8 ← 7E0 · 29 บิต 18DAF1xx ← 18DAxxF1
      final req = id <= 0x7FF ? id - 8 : (0x18DA0000 | ((id & 0xFF) << 8) | 0xF1);
      final q = pend[req] ?? pend[id <= 0x7FF ? 0x7DF : 0x18DB33F1]; // ถามตรง ไม่งั้นถามทุกกล่อง
      if (q == null) continue;
      final rq = q.$2;
      if (p[0] != rq[0] + 0x40 || p.length <= rq.length) continue;
      var ok = true;
      for (var i = 1; i < rq.length; i++) {
        if (p[i] != rq[i]) ok = false;
      }
      if (!ok) continue;
      final hdr = req <= 0x7FF ? req.toRadixString(16).toUpperCase() : req.toRadixString(16).toUpperCase().padLeft(8, '0');
      final k = '$hdr ${q.$1}';
      (out[k] ??= TsReq(hdr, q.$1)).samples.add((ms, p.sublist(rq.length)));
    }
    return out.values.toList()..sort((a, b) => a.key.compareTo(b.key));
  }
}

class TsReq {
  TsReq(this.hdr, this.cmd);
  final String hdr, cmd;
  final samples = <(double, List<int>)>[];
  String get key => '$hdr $cmd';
}
