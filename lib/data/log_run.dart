// ไฟล์ log ภายนอกที่รองรับ: Hondata FlashPro / KManager (Tab) · ไฟล์ CSV ทั่วไปที่ชื่อคอลัมน์ตรงกับ _alias
// log_run.dart — อ่านไฟล์ log รอบวิ่ง (ของ Didissnap เอง หรือของ Hondata FlashPro / KManager ฯลฯ)
//  ตัวคั่นหาเอง: Tab / , / ;  · ชื่อคอลัมน์จับคู่ตามตาราง _alias
//  ค่าเพิ่ม (ไม่มีใน kGMetrics): MAP kPa, Knock retard, หัวฉีด ms / %, AFR เป้าหมาย, AFR − เป้า
//  ดัชนีค่า: ≥ 0 = kGMetrics · ลบ = kExtra (-1 = ตัวแรก)
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';

import '../settings.dart';
import 'services.dart';

/// (key, ชื่อ, หน่วย, ทศนิยม)
const kExtra = [
  ('MAP', 'MAP', 'kPa', 0),
  ('KNOCK', 'Knock retard', '°', 1),
  ('INJ', 'หัวฉีด', 'ms', 2),
  ('DUTY', 'หัวฉีด %', '%', 0),
  ('AFRT', 'AFR เป้าหมาย', '', 1),
  ('AFRERR', 'AFR − เป้า', '', 2),
];

int extraIx(String key) {
  final i = kExtra.indexWhere((e) => e.$1 == key);
  return i < 0 ? 0 : -1 - i;
}

int metricIx(String name) {
  final i = kGMetrics.indexWhere((m) => m.name == name);
  if (i >= 0) return i;
  final e = kExtra.indexWhere((e) => e.$1 == name);
  return e < 0 ? 0 : -1 - e;
}

String mLabel(int m, AppSettings s) => m >= 0 ? gInfo(kGMetrics[m], s).$1 : kExtra[-1 - m].$2;
String mUnit(int m, AppSettings s) => m >= 0 ? gInfo(kGMetrics[m], s).$2 : kExtra[-1 - m].$3;
int mDec(int m) => m >= 0 ? kGMetrics[m].dec : kExtra[-1 - m].$4;

class LogRun {
  LogRun(this.file, this.name, this.t, this.cols, this.status, this.source);
  final File file;
  final String name;
  final List<double> t;
  final Map<int, List<double>> cols; // ดัชนีค่า -> ค่าแต่ละแถว
  final List<String> status; // Fuel Status (Hondata) — ว่าง = ไม่มี
  final String source; // 'Didissnap' / 'Hondata'

  /// ไฟล์ที่เปิดเพิ่มจากที่อื่น (ใช้ร่วมกันทุกหน้าในรอบที่เปิดโปรแกรม)
  static final List<File> extraFiles = [];

  static String base(String p) => p.split(RegExp(r'[\\/]')).last;

  /// เปิดไฟล์ log จากที่ไหนก็ได้ (เช่น ไฟล์ Hondata) → เพิ่มเข้ารายการ
  static Future<int> pickMore() async {
    final fs = await openFiles(acceptedTypeGroups: const [
      XTypeGroup(label: 'Log (csv / txt / tsv)', extensions: ['csv', 'txt', 'tsv', 'log']),
    ]);
    var n = 0;
    for (final x in fs) {
      if (extraFiles.any((f) => f.path == x.path)) continue;
      extraFiles.insert(0, File(x.path));
      n++;
    }
    return n;
  }

  // ชื่อคอลัมน์ (ตัวใหญ่ ตัดหน่วยในวงเล็บ) -> ค่าของเรา · @ = ค่าที่ต้องแปลงต่อ
  static const _alias = <String, String>{
    'TIME': '@T', 'TIME_S': '@T', 'TIME (S)': '@T',
    'RPM': 'RPM', 'ENGINE SPEED': 'RPM',
    'SPEED': 'SPEED', 'VEHICLE SPEED': 'SPEED', 'VSS': 'SPEED',
    'MANIFOLD PRESSURE': '@MAP', 'MAP': '@MAP',
    'IGNITION': 'TIMING', 'IGNITION ADVANCE': 'TIMING', 'IGN': 'TIMING',
    'PRIMARY O2': '@O2', 'O2': '@O2', 'A/F': '@O2',
    'AEM WIDEBAND': '@WB', 'WIDEBAND': '@WB', 'WB': '@WB', 'WIDEBAND AFR': '@WB',
    'SHORT TERM TRIM': 'F.TRIM', 'STFT': 'F.TRIM', 'S.TRIM': 'F.TRIM',
    'TH PLATE': 'TPS', 'THROTTLE': 'TPS', 'THROTTLE PLATE': 'TPS',
    'ECT': 'COOLANT', 'COOLANT TEMP': 'COOLANT',
    'IAT': 'IAT', 'INTAKE TEMP': 'IAT',
    'BATTERY VOLTAGE': 'VOLT', 'BATTERY': 'VOLT',
    'KNOCK RETARD': '#KNOCK', 'KNOCK': '#KNOCK',
    'INJECTOR': '#INJ', 'INJ DURATION': '#INJ', 'INJECTOR DURATION': '#INJ',
    'TARGET AIR FUEL': '#AFRT', 'TARGET AFR': '#AFRT', 'AF TARGET': '#AFRT',
    'FUEL STATUS': '@ST',
  };

  static Future<LogRun?> load(File f) async {
    try {
      final text = utf8.decode(await f.readAsBytes(), allowMalformed: true);
      final lines = const LineSplitter().convert(text).where((l) => l.trim().isNotEmpty).toList();
      if (lines.length < 3) return null;
      final h0 = lines.first;
      final sep = h0.contains('\t') ? '\t' : (';'.allMatches(h0).length > ','.allMatches(h0).length ? ';' : ',');
      final head = h0.split(sep);
      final met = <int, int>{}; // คอลัมน์ -> ดัชนีค่า
      int? tC, mapC, o2C, wbC, stC;
      var ours = false;
      for (var c = 0; c < head.length; c++) {
        final raw = head[c].trim().toUpperCase();
        final h = raw.split(' (').first.trim();
        // ไฟล์ของเราเอง: ชื่อตรงกับ kGMetrics
        final i = kGMetrics.indexWhere((m) => m.name.toUpperCase() == h);
        if (i >= 0 && !_alias.containsKey(h)) {
          met[c] = i;
          ours = true;
          continue;
        }
        final a = _alias[h] ?? _alias[raw];
        if (a == null) {
          if (i >= 0) met[c] = i;
          continue;
        }
        switch (a) {
          case '@T':
            tC = c;
          case '@MAP':
            mapC = c;
          case '@O2':
            o2C = c;
          case '@WB':
            wbC = c;
          case '@ST':
            stC = c;
          default:
            met[c] = a.startsWith('#') ? extraIx(a.substring(1)) : metricIx(a);
        }
      }
      if (h0.toLowerCase().startsWith('time_s')) ours = true;
      tC ??= 0;
      final cols = <int, List<double>>{};
      List<double> col(int k) => cols[k] ??= <double>[];
      for (final k in met.values) {
        col(k);
      }
      final iAfr = metricIx('AFR'), iBoost = metricIx('BOOST'), iRpm = metricIx('RPM');
      final iMap = extraIx('MAP'), iInj = extraIx('INJ'), iDuty = extraIx('DUTY');
      final iAfrT = extraIx('AFRT'), iErr = extraIx('AFRERR');
      final hasAfr = o2C != null || wbC != null || met.values.contains(iAfr);
      if (o2C != null || wbC != null) col(iAfr);
      if (mapC != null) {
        col(iMap);
        col(iBoost);
      } else if (met.values.contains(iBoost)) {
        col(iMap);
      }
      if (met.values.contains(iInj) && met.values.contains(iRpm)) col(iDuty);
      if (hasAfr && met.values.contains(iAfrT)) col(iErr);

      final t = <double>[];
      final st = <String>[];
      double num(List<String> p, int? c) => c == null || c >= p.length ? double.nan : (double.tryParse(p[c].trim()) ?? double.nan);
      for (final l in lines.skip(1)) {
        final p = l.split(sep);
        if (p.length < 2) continue;
        t.add(num(p, tC));
        final row = <int, double>{};
        met.forEach((c, k) {
          final v = num(p, c);
          row[k] = v;
          cols[k]!.add(v);
        });
        if (o2C != null || wbC != null) {
          // ใช้ wideband ถ้ามีค่า (Hondata เขียน 0 เมื่อไม่ได้ต่อ) ไม่งั้นใช้ O2 เดิมของรถ
          final wb = num(p, wbC), o2 = num(p, o2C);
          final afr = (!wb.isNaN && wb > 5) ? wb : o2;
          row[iAfr] = afr;
          cols[iAfr]!.add(afr);
        }
        if (mapC != null) {
          final kpa = num(p, mapC);
          cols[iMap]!.add(kpa);
          cols[iBoost]!.add(kpa.isNaN ? double.nan : (kpa - 101.3) / 100);
        } else if (cols.containsKey(iMap)) {
          final b = row[iBoost] ?? double.nan;
          cols[iMap]!.add(b.isNaN ? double.nan : b * 100 + 101.3);
        }
        if (cols.containsKey(iDuty)) {
          final inj = row[iInj] ?? double.nan, rpm = row[iRpm] ?? double.nan;
          cols[iDuty]!.add(inj.isNaN || rpm.isNaN || rpm < 100 ? double.nan : inj / (120000 / rpm) * 100);
        }
        if (cols.containsKey(iErr)) {
          final a = row[iAfr] ?? double.nan, tg = row[iAfrT] ?? double.nan;
          cols[iErr]!.add(a.isNaN || tg.isNaN || a > 22 || tg > 22 ? double.nan : a - tg);
        }
        if (stC != null) st.add(stC < p.length ? p[stC].trim() : '');
      }
      // คอลัมน์ที่เป็น 0 ทั้งหมด (เช่น wideband ที่ไม่ได้ต่อ) = ไม่มีค่า
      cols.removeWhere((k, v) => v.every((x) => x.isNaN));
      var n = base(f.path).replaceFirst(RegExp(r'\.(csv|txt|tsv|log)$', caseSensitive: false), '');
      n = n.replaceFirst(RegExp(r'^log_'), '');
      return LogRun(f, n, t, cols, st, ours ? 'Didissnap' : 'Hondata');
    } catch (_) {
      return null;
    }
  }

  List<double> col(String name) => cols[metricIx(name)] ?? const [];
  bool has(String name) => cols.containsKey(metricIx(name));
}
