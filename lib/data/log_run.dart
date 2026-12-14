// ไฟล์ log ภายนอกที่รองรับ: Hondata FlashPro / KManager (Tab) · ไฟล์ CSV ทั่วไปที่ชื่อคอลัมน์ตรงกับ _alias
// log_run.dart — อ่านไฟล์ log รอบวิ่ง (ของ Didissnap เอง หรือของ Hondata FlashPro / KManager ฯลฯ)
//  ตัวคั่นหาเอง: Tab / , / ;  · ชื่อคอลัมน์จับคู่ตามตาราง _alias
//  ค่าเพิ่ม (ไม่มีใน kGMetrics): MAP kPa, Knock retard, หัวฉีด ms / %, AFR เป้าหมาย, AFR − เป้า
//  ดัชนีค่า: ≥ 0 = kGMetrics · ลบ = kExtra (-1 = ตัวแรก)
import '../platform_info.dart' show kToyota;
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';

import '../settings.dart';
import 'services.dart';
import 'honda_db.dart';
import 'units.dart';

/// (key, ชื่อ, หน่วย, ทศนิยม)
const kExtra = [
  ('MAP', 'MAP', 'kPa', 0),
  ('KNOCK', 'Knock retard', '°', 1),
  ('INJ', 'หัวฉีด', 'ms', 2),
  ('DUTY', 'หัวฉีด %', '%', 2),
  ('AFRT', 'AFR เป้าหมาย', '', 1),
  ('AFRERR', 'AFR − เป้า', '', 2),
];

/// ค่าเพิ่มที่เจอในไฟล์ระหว่างใช้งาน (เช่นคอลัมน์ค่า Honda "H.2610:NE") · ดัชนีต่อจาก kExtra
final List<(String, String, String, int)> kDyn = [];
(String, String, String, int) _ex(int m) {
  final j = -1 - m;
  if (j < kExtra.length) return kExtra[j];
  final k = j - kExtra.length;
  return k < kDyn.length ? kDyn[k] : ('?', '?', '', 1);
}

int extraIx(String key) {
  final i = kExtra.indexWhere((e) => e.$1 == key);
  if (i >= 0) return -1 - i;
  final k = kDyn.indexWhere((e) => e.$1 == key);
  return k < 0 ? 0 : -1 - kExtra.length - k;
}

/// ลงทะเบียนค่า Honda จากชื่อคอลัมน์ (คืนดัชนี)
int dynIx(String key) {
  final k = kDyn.indexWhere((e) => e.$1 == key);
  if (k >= 0) return -1 - kExtra.length - k;
  final h = HondaDb.byKey[key];
  kDyn.add((key, h?.label ?? key, h?.unit ?? '', h?.dec ?? 2));
  return -1 - kExtra.length - (kDyn.length - 1);
}

/// ชื่อสั้นของค่า (ไว้จำสี / Layout)
String mKey(int m) => m >= 0 ? kGMetrics[m].name : _ex(m).$1;

int metricIx(String name) {
  final i = kGMetrics.indexWhere((m) => m.name == name);
  if (i >= 0) return i;
  final e = kExtra.indexWhere((e) => e.$1 == name);
  return e < 0 ? 0 : -1 - e;
}

String mLabel(int m, AppSettings s) {
  if (m >= 0) return gInfo(kGMetrics[m], s).$1;
  final e = _ex(m);
  return HondaDb.byKey[e.$1]?.label ?? e.$2; // ชื่อที่ตั้งเองในหน้าสแกนเปลี่ยนทันที
}

/// การแปลงหน่วยตอนแสดงผลของค่า m (ตามหน้าหน่วย) · null = ตามเดิม
UConv? mConv(int m) {
  final s = metricSettings;
  if (s == null) return null;
  if (m >= 0) {
    final g = kGMetrics[m];
    return unitConv(g.name, gInfoRaw(g, s).$2, metricDec(g), s);
  }
  final e = _ex(m);
  return unitConv(e.$1, e.$3, e.$4, s);
}

/// หน่วย / ทศนิยมที่โชว์ (ใช้คู่กับ LogRun.applyUnits) · …Raw = หน่วยเดิมในไฟล์ (ใช้คำนวณ / รายงาน / ตาราง MAP)
String mUnit(int m, AppSettings s) => mConv(m)?.unit ?? mUnitRaw(m, s);
String mUnitRaw(int m, AppSettings s) => m >= 0 ? gInfoRaw(kGMetrics[m], s).$2 : _ex(m).$3;
int mDec(int m) => mConv(m)?.dec ?? mDecRaw(m);
int mDecRaw(int m) => m >= 0 ? metricDec(kGMetrics[m]) : _ex(m).$4;

class LogRun {
  LogRun(this.file, this.name, this.t, this.cols, this.status, this.source);
  final File file;
  final String name;
  final List<double> t;
  final Map<int, List<double>> cols; // ดัชนีค่า -> ค่าแต่ละแถว

  /// แปลงค่าทุกคอลัมน์เป็นหน่วยที่โชว์ (เรียกครั้งเดียวหลังโหลด · เฉพาะหน้าดูกราฟ — หน้าตาราง MAP / รายงาน ใช้ค่าเดิม)
  bool unitsApplied = false;
  void applyUnits() {
    if (unitsApplied) return;
    unitsApplied = true;
    for (final e in cols.entries) {
      final c = mConv(e.key);
      if (c == null) continue;
      final l = e.value;
      for (var i = 0; i < l.length; i++) {
        l[i] = c.raw(l[i]);
      }
    }
  }
  final List<String> status; // Fuel Status (Hondata) — ว่าง = ไม่มี
  final String source; // 'Didissnap' / 'Hondata'

  /// ไฟล์ที่เปิดเพิ่มจากที่อื่น (ไม่ใช้แล้ว: ไฟล์ที่เปิดจะถูกคัดลอกเข้าโฟลเดอร์ของโปรแกรมแทน)
  static final List<File> extraFiles = [];

  /// โฟลเดอร์ย่อยในโฟลเดอร์ log ที่เก็บไฟล์ที่นำเข้า (Hondata ฯลฯ) · อยู่ถาวร ไม่หายตอนอัปเดต/ปิดเปิดโปรแกรม
  static const importDir = 'ไฟล์นำเข้า';

  static String base(String p) => p.split(RegExp(r'[\\/]')).last;

  /// เปิดไฟล์ log จากที่ไหนก็ได้ (เช่น ไฟล์ Hondata) → คัดลอกเก็บไว้ในโปรแกรม (โฟลเดอร์ "ไฟล์นำเข้า")
  static Future<int> pickMore() async {
    final fs = await openFiles(acceptedTypeGroups: const [
      XTypeGroup(label: 'Log (csv / txt / tsv)', extensions: ['csv', 'txt', 'tsv', 'log']),
    ]);
    if (fs.isEmpty) return 0;
    final root = await DataLogger.dir();
    final d = Directory('${root.path}${Platform.pathSeparator}$importDir');
    await d.create(recursive: true);
    var n = 0;
    for (final x in fs) {
      final src = File(x.path);
      if (src.path.startsWith(d.path)) continue; // อยู่ในโปรแกรมแล้ว
      final len = await src.length();
      var name = base(x.path);
      // ชื่อซ้ำ: ไฟล์เดียวกัน (ขนาดเท่ากัน) = ข้าม · คนละไฟล์ = ต่อท้าย (2), (3) ...
      final dot = name.lastIndexOf('.');
      final stem = dot > 0 ? name.substring(0, dot) : name, ext = dot > 0 ? name.substring(dot) : '';
      var k = 1, dup = false;
      while (File('${d.path}${Platform.pathSeparator}$name').existsSync()) {
        if (File('${d.path}${Platform.pathSeparator}$name').lengthSync() == len) {
          dup = true;
          break;
        }
        k++;
        name = '$stem ($k)$ext';
      }
      if (dup) continue;
      try {
        await src.copy('${d.path}${Platform.pathSeparator}$name');
        n++;
      } catch (_) {}
    }
    return n;
  }

  // ชื่อคอลัมน์ (ตัวใหญ่ ตัดหน่วยในวงเล็บ) -> ค่าของเรา · @ = ค่าที่ต้องแปลงต่อ
  static const _alias = <String, String>{
    'TIME': '@T', 'TIME_S': '@T', 'TIME (S)': '@T',
    'RPM': 'RPM', 'ENGINE SPEED': 'RPM',
    'SPEED': 'SPEED', 'VEHICLE SPEED': 'SPEED', 'VSS': 'SPEED',
    'MANIFOLD PRESSURE': '@MAP', 'MAP': '@MAP',
    'IGNITION': 'TIMING', 'IGNITION ADVANCE': 'TIMING', 'IGN': 'TIMING', 'IGNITION TIMING': 'TIMING',
    'MAF': 'AIRFLOW', 'AIR FLOW': 'AIRFLOW',
    'AF LAMBDA': 'LAMBDA', 'LAMBDA': 'LAMBDA',
    'CALCULATED LOAD VALUE': 'LOAD', 'ENGINE LOAD': 'LOAD',
    'PRIMARY O2': '@O2', 'O2': '@O2', 'A/F': '@O2',
    'AEM WIDEBAND': '@WB', 'WIDEBAND': '@WB', 'WB': '@WB', 'WIDEBAND AFR': '@WB',
    'SHORT TERM TRIM': 'F.TRIM', 'STFT': 'F.TRIM', 'S.TRIM': 'F.TRIM',
    'TH PLATE': 'TPS', 'THROTTLE': 'TPS', 'THROTTLE PLATE': 'TPS',
    'ECT': 'COOLANT', 'COOLANT TEMP': 'COOLANT',
    'IAT': 'IAT', 'INTAKE TEMP': 'IAT',
    'BATTERY VOLTAGE': 'VOLT', 'BATTERY': 'VOLT',
    'KNOCK RETARD': '#KNOCK', 'KNOCK': '#KNOCK',
    'INJECTOR': '#INJ', 'INJ DURATION': '#INJ', 'INJECTOR DURATION': '#INJ', 'PULSEWIDTH': '#INJ', 'PULSE WIDTH': '#INJ',
    'INJECTOR DUTY': '#DUTY', 'INJ DUTY': '#DUTY',
    'TARGET AIR FUEL': '#AFRT', 'TARGET AFR': '#AFRT', 'AF TARGET': '#AFRT',
    'FUEL STATUS': '@ST', 'FUEL SYSTEM SUPPLY': '@ST',
  };

  /// สร้างจากรอบในหน้ารวมรอบ (Lap compose) · ใช้กับ XY / ตารางน้ำมัน-ไฟ
  static Future<LogRun?> fromLap(String id, String name, List<double> ts, Map<String, List<double?>> v) async {
    final names = v.keys.toList();
    final b = StringBuffer('time_s,${names.map((n) => n.replaceAll('*', '').replaceAll(',', ' ')).join(',')}\n');
    for (var i = 0; i < ts.length; i++) {
      b.write(ts[i].toStringAsFixed(3));
      for (final n in names) {
        final c = v[n]!;
        final x = i < c.length ? c[i] : null;
        b.write(',');
        if (x != null) b.write(x);
      }
      b.write('\n');
    }
    final r = await load(File(id), text: b.toString());
    return r == null ? null : LogRun(r.file, name, r.t, r.cols, r.status, r.source);
  }

  static Future<LogRun?> load(File f, {String? text}) async {
    try {
      text ??= utf8.decode(await f.readAsBytes(), allowMalformed: true);
      final lines = const LineSplitter().convert(text).where((l) => l.trim().isNotEmpty).toList();
      if (lines.length < 3) return null;
      final h0 = lines.first;
      final sep = h0.contains('\t') ? '\t' : (';'.allMatches(h0).length > ','.allMatches(h0).length ? ';' : ',');
      final head = h0.split(sep);
      final met = <int, int>{}; // คอลัมน์ -> ดัชนีค่า (1 ค่า = 1 คอลัมน์ · ชื่อซ้ำใช้คอลัมน์แรก)
      final unit = <int, String>{}; // คอลัมน์ -> หน่วยในหัวคอลัมน์ เช่น "(kPa)"
      int? tC, mapC, o2C, wbC, stC;
      var ours = false;
      void put(int c, int k) {
        if (!met.containsValue(k)) met[c] = k;
      }

      await HondaDb.load();
      for (var c = 0; c < head.length; c++) {
        final raw = head[c].trim().toUpperCase();
        // ค่า Honda แบบก้อน: H.<DID>:<ค่า> (หน่วย)
        if (raw.startsWith('H.')) {
          put(c, dynIx(raw.substring(2).split(' (').first.trim()));
          ours = true;
          continue;
        }
        final h = raw.split(RegExp(r' ?[\(\[]')).first.trim();
        final u = RegExp(r'[\(\[]([^\)\]]*)[\)\]]').firstMatch(raw)?.group(1)?.trim() ?? '';
        if (u.isNotEmpty) unit[c] = u;
        // ไฟล์ของเราเอง: ชื่อตรงกับ kGMetrics
        final i = kGMetrics.indexWhere((m) {
          final n = m.name.toUpperCase();
          return n == h || n == raw || raw.startsWith('$n (');
        });
        if (i >= 0 && !_alias.containsKey(h)) {
          put(c, i);
          ours = true;
          continue;
        }
        final a = _alias[h] ?? _alias[raw];
        if (a == null) {
          if (i >= 0) put(c, i);
          continue;
        }
        switch (a) {
          case '@T':
            tC ??= c;
          case '@MAP':
            mapC ??= c;
          case '@O2':
            o2C ??= c;
          case '@WB':
            wbC ??= c;
          case '@ST':
            stC ??= c;
          default:
            put(c, a.startsWith('#') ? extraIx(a.substring(1)) : metricIx(a));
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
      // ค่าที่คำนวณเอง (AFR จาก O2/wideband · BOOST จาก MAP) → ไม่ใช้คอลัมน์ชื่อเดียวกันในไฟล์ซ้ำ ไม่งั้นค่าเติม 2 ครั้ง/แถว เลื่อนเวลา
      if (o2C != null || wbC != null) {
        // คอลัมน์ AFR ตรงๆ ในไฟล์ (เช่น HDS) → ใช้เป็นตัวสำรองแทน O2 ตอน wideband ไม่มีค่า
        if (o2C == null) {
          for (final e in met.entries) {
            if (e.value == iAfr) o2C = e.key;
          }
        }
        met.removeWhere((c, k) => k == iAfr);
      }
      if (mapC != null) met.removeWhere((c, k) => k == iBoost);
      final hasAfr = o2C != null || wbC != null || met.values.contains(iAfr);
      if (o2C != null || wbC != null) col(iAfr);
      if (mapC != null) {
        col(iMap);
        col(iBoost);
      } else if (met.values.contains(iBoost)) {
        col(iMap);
      }
      final calcDuty = !met.values.contains(iDuty) && met.values.contains(iInj) && met.values.contains(iRpm);
      if (calcDuty) col(iDuty);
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
          cols[iMap]!.add(num(p, mapC)); // ค่าดิบ แปลงหน่วยทีหลัง (_fixUnits)
          cols[iBoost]!.add(double.nan);
        } else if (cols.containsKey(iMap)) {
          final b = row[iBoost] ?? double.nan;
          cols[iMap]!.add(b.isNaN ? double.nan : b * 100 + 101.3);
        }
        if (calcDuty) {
          final inj = row[iInj] ?? double.nan, rpm = row[iRpm] ?? double.nan;
          cols[iDuty]!.add(inj.isNaN || rpm.isNaN || rpm < 100 ? double.nan : inj / (120000 / rpm) * 100);
        }
        if (stC != null) st.add(stC < p.length ? p[stC].trim() : '');
      }
      _fixUnits(cols, met, unit, mapC);
      // AFR − เป้า (หลังแปลงหน่วยแล้ว) · ไม่นับช่วงตัดน้ำมัน (AFR เกิน 22) และเป้าที่ไม่มีค่า
      if (cols.containsKey(iErr)) {
        final a = cols[iAfr] ?? const <double>[], tg = cols[iAfrT] ?? const <double>[];
        final e = cols[iErr]!;
        for (var j = 0; j < t.length; j++) {
          final x = j < a.length ? a[j] : double.nan, y = j < tg.length ? tg[j] : double.nan;
          e.add(x.isNaN || y.isNaN || x > 22 || y > 22 ? double.nan : x - y);
        }
      }
      // คอลัมน์ที่เป็น 0 ทั้งหมด (เช่น wideband ที่ไม่ได้ต่อ) = ไม่มีค่า
      cols.removeWhere((k, v) => v.every((x) => x.isNaN));
      var n = base(f.path).replaceFirst(RegExp(r'\.(csv|txt|tsv|log)$', caseSensitive: false), '');
      n = n.replaceFirst(RegExp(r'^log_'), '');
      return LogRun(f, n, t, cols, st, ours ? 'Didissnap' : (kToyota ? 'CSV' : 'Hondata'));
    } catch (_) {
      return null;
    }
  }

  // ---- แปลงหน่วย: ดูหน่วยในหัวคอลัมน์ก่อน ไม่มีค่อยเดาจากช่วงค่าในไฟล์ ----
  static double _max(List<double> v) => v.fold(-1e18, (a, x) => x.isNaN ? a : math.max(a, x));
  static double _min(List<double> v) => v.fold(1e18, (a, x) => x.isNaN ? a : math.min(a, x));
  static void _map(List<double> v, double Function(double) f) {
    for (var j = 0; j < v.length; j++) {
      if (!v[j].isNaN) v[j] = f(v[j]);
    }
  }

  static String _unitOf(Map<int, int> met, Map<int, String> unit, int k) {
    for (final e in met.entries) {
      if (e.value == k) return unit[e.key]?.toUpperCase() ?? '';
    }
    return '';
  }

  static void _fixUnits(Map<int, List<double>> cols, Map<int, int> met, Map<int, String> unit, int? mapC) {
    final iMap = extraIx('MAP'), iBoost = metricIx('BOOST');
    // MAP → kPa (absolute)
    final m = cols[iMap];
    if (mapC != null && m != null) {
      final u = (unit[mapC] ?? '').toUpperCase();
      final hi = _max(m), lo = _min(m);
      double Function(double)? f;
      if (u.contains('HPA') || u.contains('MBAR')) {
        f = (x) => x / 10;
      } else if (u.contains('PSI')) {
        f = (lo < 0 || u.contains('G')) ? (x) => x * 6.89476 + 101.3 : (x) => x * 6.89476;
      } else if (u.contains('INHG')) {
        f = (x) => x * 3.38639;
      } else if (u == 'BAR' || u.contains('BAR')) {
        f = lo < 0 ? (x) => x * 100 + 101.3 : (x) => x * 100;
      } else if (u.contains('KPA')) {
        f = null;
      } else if (lo < 0) {
        // ติดลบ = บูสต์เทียบบรรยากาศ: ช่วงกว้าง = psi · แคบ = bar
        f = (lo < -1.2 || hi > 3.5) ? (x) => x * 6.89476 + 101.3 : (x) => x * 100 + 101.3;
      } else if (hi > 450) {
        f = (x) => x / 10; // hPa / mbar / kPa×10
      } else if (hi > 0 && hi <= 5) {
        f = (x) => x * 100; // bar absolute
      }
      if (f != null) _map(m, f);
      final b = cols[iBoost];
      if (b != null) {
        for (var j = 0; j < m.length && j < b.length; j++) {
          b[j] = m[j].isNaN ? double.nan : (m[j] - 101.3) / 100;
        }
      }
    }
    // อุณหภูมิ °F → °C (หัวคอลัมน์บอก F หรือค่าน้ำเกิน 130)
    final iEct = metricIx('COOLANT'), iIat = metricIx('IAT');
    final ect = cols[iEct];
    final fByHead = _unitOf(met, unit, iEct).contains('F') || _unitOf(met, unit, iIat).contains('F');
    final isF = fByHead || (ect != null && _max(ect) > 130);
    if (isF) {
      for (final k in [iEct, iIat]) {
        final v = cols[k];
        if (v != null) _map(v, (x) => (x - 32) / 1.8);
      }
    }
    // ความเร็ว mph → km/h (ดูจากหัวคอลัมน์เท่านั้น)
    final iSpd = metricIx('SPEED');
    if (_unitOf(met, unit, iSpd).contains('MPH') && cols[iSpd] != null) _map(cols[iSpd]!, (x) => x * 1.60934);
    // AFR ที่จริงเป็น lambda (ค่าไม่เกิน 2.5) → ×14.7
    for (final k in [metricIx('AFR'), extraIx('AFRT')]) {
      final v = cols[k];
      if (v != null && _max(v) > 0 && _max(v) <= 2.5) _map(v, (x) => x * 14.7);
    }
    // AFR เป้าหมาย < 5 = ไม่มีค่า (Hondata / HDS เขียน 0 ตอนตัดน้ำมัน)
    final tg = cols[extraIx('AFRT')];
    if (tg != null) {
      for (var j = 0; j < tg.length; j++) {
        if (tg[j] < 5) tg[j] = double.nan;
      }
    }
  }

  List<double> col(String name) => cols[metricIx(name)] ?? const [];
  bool has(String name) => cols.containsKey(metricIx(name));
}
