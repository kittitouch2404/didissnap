import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'laptimer.dart';

// ======================================================================
//  Lap log composition: อ่าน log แล้วแยกเป็นรอบ ไว้เทียบกันตามระยะทาง / เวลา
//  รองรับ 2 แบบ
//   · log จากพิท  pit_<รถ>_*.csv   (time_s, clock, lap, lap_ms, lat, lon, ค่า…) + <ชื่อ>_laps.json
//   · log จากรถ   lap_*_data.csv  (t_s, lap, lat, lon, ค่า…)               + lap_*.json (session)
// ======================================================================

const kGpsSpeed = 'GPS Speed (km/h)';

/// หนึ่งรอบที่แยกออกมาแล้ว
class LcLap {
  LcLap(this.file, this.n, this.ms, this.sectors, this.estimated);
  final LcFile file;
  final int n;
  final int ms; // เวลารอบ
  final List<int>? sectors; // เวลาแต่ละช่วง (ms)
  final bool estimated; // เวลารอบประมาณจาก log (ไม่มีไฟล์รายการรอบ)
  final t = <double>[]; // วินาที นับจากเริ่มรอบ
  final d = <double>[]; // ระยะสะสม (เมตร)
  final lat = <double?>[];
  final lon = <double?>[];
  final v = <String, List<double?>>{};

  String get id => '${file.tag}#$n';
  String get label => 'L$n  ·  ${file.short}';
  double get dist => d.isEmpty ? 0 : d.last;
  bool get hasGps => dist > 50;

  /// ตำแหน่งแบ่งช่วง (เมตร จริงในรอบนี้)
  List<double> get sectorD {
    final sc = sectors;
    if (sc == null || sc.length < 2) return const [];
    final out = <double>[];
    var acc = 0;
    for (var i = 0; i < sc.length - 1; i++) {
      acc += sc[i];
      out.add(dAtT(acc / 1000));
    }
    return out;
  }

  // ---------- ค้นหา / ประมาณค่า ----------
  static int _lower(List<double> a, double x) {
    var lo = 0, hi = a.length;
    while (lo < hi) {
      final m = (lo + hi) >> 1;
      if (a[m] < x) {
        lo = m + 1;
      } else {
        hi = m;
      }
    }
    return lo;
  }

  /// (index ซ้าย, สัดส่วน) ของตำแหน่ง x ในแกน a
  (int, double) _pos(List<double> a, double x) {
    if (a.isEmpty) return (0, 0.0);
    if (x <= a.first) return (0, 0.0);
    if (x >= a.last) return (a.length - 1, 0.0);
    final j = _lower(a, x);
    final i = math.max(0, j - 1);
    final span = a[j] - a[i];
    return (i, span <= 0 ? 0.0 : (x - a[i]) / span);
  }

  // ระยะ → เวลา แบบเรียบ: GPS อัปเดตช้ากว่าค่ารถ ทำให้ระยะซ้ำหลายแถว (ขั้นบันได)
  //  ใช้เฉพาะแถวที่ระยะเพิ่มจริง (เวลาแรกที่ไปถึงระยะนั้น) แล้วลากเส้นตรงระหว่างจุด
  List<double>? _md, _mt;
  void _mono() {
    if (_md != null) return;
    final md = <double>[], mt = <double>[];
    var last = double.negativeInfinity;
    for (var i = 0; i < d.length && i < t.length; i++) {
      if (d[i] > last + 0.05) {
        md.add(d[i]);
        mt.add(t[i]);
        last = d[i];
      }
    }
    if (md.isNotEmpty && t.isNotEmpty && mt.last < t.last && d.last >= md.last) {
      // ปลายรอบ: ใช้เวลาจบรอบจริง
      md.add(md.last + 0.01);
      mt.add(t.last);
    }
    _md = md;
    _mt = mt;
  }

  double tAtD(double dd) {
    if (d.isEmpty) return 0;
    _mono();
    final md = _md!, mt = _mt!;
    if (md.length < 2) return t.first;
    final (i, f) = _pos(md, dd);
    if (i + 1 >= mt.length) return mt[i];
    return mt[i] + (mt[i + 1] - mt[i]) * f;
  }

  double dAtT(double tt) {
    if (t.isEmpty) return 0;
    final (i, f) = _pos(t, tt);
    if (i + 1 >= d.length) return d[i];
    return d[i] + (d[i + 1] - d[i]) * f;
  }

  /// index ของแถวที่ตำแหน่ง x (ระยะ m จริง หรือ เวลา s)
  (int, double) at(double x, bool byDist) => _pos(byDist ? d : t, x);

  double? value(String k, double x, bool byDist) {
    final a = v[k];
    if (a == null || a.isEmpty) return null;
    final (i, f) = at(x, byDist);
    final y0 = a[i];
    if (i + 1 >= a.length) return y0;
    final y1 = a[i + 1];
    if (y0 == null) return y1;
    if (y1 == null) return y0;
    return y0 + (y1 - y0) * f;
  }

  (double, double)? latLon(double x, bool byDist) {
    final (i, f) = at(x, byDist);
    final a0 = lat[i], o0 = lon[i];
    if (a0 == null || o0 == null) return null;
    if (i + 1 < lat.length && lat[i + 1] != null && lon[i + 1] != null) {
      return (a0 + (lat[i + 1]! - a0) * f, o0 + (lon[i + 1]! - o0) * f);
    }
    return (a0, o0);
  }

  // ---------- สรุปรอบ ----------
  String? key(List<String> want) {
    for (final w in want) {
      for (final k in v.keys) {
        if (k.toUpperCase().startsWith(w)) return k;
      }
    }
    return null;
  }

  String? get speedKey => key(const ['SPEED', 'VSS', 'ความเร็ว']) ?? (v.containsKey(kGpsSpeed) ? kGpsSpeed : null);
  String? get rpmKey => key(const ['RPM', 'รอบเครื่อง']);
  String? get tpsKey => key(const ['TPS', 'THROTTLE', 'คันเร่ง']);

  double? maxOf(String? k) {
    final a = k == null ? null : v[k];
    if (a == null) return null;
    double? m;
    for (final x in a) {
      if (x != null) m = m == null ? x : math.max(m, x);
    }
    return m;
  }

  double? minOf(String? k) {
    final a = k == null ? null : v[k];
    if (a == null) return null;
    double? m;
    for (final x in a) {
      if (x != null) m = m == null ? x : math.min(m, x);
    }
    return m;
  }

  /// สัดส่วนเวลา (0..1) ที่เข้าเงื่อนไข
  double? _frac(List<double?>? a, bool Function(double) ok) {
    if (a == null || t.length < 2) return null;
    var tot = 0.0, yes = 0.0;
    for (var i = 0; i + 1 < t.length; i++) {
      final dt = t[i + 1] - t[i];
      if (dt <= 0 || dt > 2) continue;
      final x = a[i];
      if (x == null) continue;
      tot += dt;
      if (ok(x)) yes += dt;
    }
    return tot <= 0 ? null : yes / tot;
  }

  double? get fullThrottle => _frac(tpsKey == null ? null : v[tpsKey!], (x) => x >= 95);
  double? get heavyBraking => _frac(_accLong, (x) => x <= -0.35);
  double? get cornering => _frac(_accLat, (x) => x.abs() >= 0.35);

  List<double?>? _accLong, _accLat;

  // ---------- สร้างช่องคำนวณจาก GPS ----------
  void _derive() {
    final n = t.length;
    if (n < 3 || !hasGps) return;
    // ความเร็ว GPS จากระยะ/เวลา ในหน้าต่าง ±0.6 วินาที
    final spd = List<double?>.filled(n, null);
    final hdg = List<double?>.filled(n, null);
    var j0 = 0, j1 = 0;
    for (var i = 0; i < n; i++) {
      while (j0 < i && t[i] - t[j0] > 0.6) {
        j0++;
      }
      if (j1 < i) j1 = i;
      while (j1 + 1 < n && t[j1 + 1] - t[i] <= 0.6) {
        j1++;
      }
      final dt = t[j1] - t[j0];
      if (dt > 0.15) spd[i] = (d[j1] - d[j0]) / dt * 3.6;
      final a0 = lat[j0], o0 = lon[j0], a1 = lat[j1], o1 = lon[j1];
      if (a0 != null && o0 != null && a1 != null && o1 != null && d[j1] - d[j0] > 2) {
        final p = GeoProj(a0, o0).xy(a1, o1);
        hdg[i] = math.atan2(p.dx, p.dy);
      }
    }
    v[kGpsSpeed] = [for (final x in spd) x == null ? null : double.parse(x.toStringAsFixed(1))];
    // ความเร่งตามยาว / ด้านข้าง (g)
    final al = List<double?>.filled(n, null), ay = List<double?>.filled(n, null);
    j0 = 0;
    j1 = 0;
    for (var i = 0; i < n; i++) {
      while (j0 < i && t[i] - t[j0] > 0.5) {
        j0++;
      }
      if (j1 < i) j1 = i;
      while (j1 + 1 < n && t[j1 + 1] - t[i] <= 0.5) {
        j1++;
      }
      final dt = t[j1] - t[j0];
      if (dt < 0.3) continue;
      final s0 = spd[j0], s1 = spd[j1], h0 = hdg[j0], h1 = hdg[j1], s = spd[i];
      if (s0 != null && s1 != null) al[i] = (s1 - s0) / 3.6 / dt / 9.81;
      if (h0 != null && h1 != null && s != null && s > 15) {
        var dh = h1 - h0;
        while (dh > math.pi) {
          dh -= 2 * math.pi;
        }
        while (dh < -math.pi) {
          dh += 2 * math.pi;
        }
        ay[i] = s / 3.6 * (dh / dt) / 9.81;
      }
    }
    _accLong = al;
    _accLat = ay;
  }
}

/// ไฟล์ log หนึ่งไฟล์ ที่แยกรอบแล้ว
class LcFile {
  LcFile(this.path, this.kind);
  final String path;
  final String kind; // 'pit' | 'car'
  String track = '';
  (double, double)? line; // เส้นสตาร์ต
  final names = <String>[];
  final laps = <LcLap>[];
  int tag = 0; // เลขกำกับ (ไว้แยกไฟล์ในรายการรอบ)

  String get name => path.split(RegExp(r'[\\/]')).last;

  /// ชื่อสั้น ๆ : วันที่ เวลา
  String get short {
    final m = RegExp(r'(\d{8})_?(\d{4,6})').firstMatch(name);
    if (m == null) return name;
    final a = m.group(1)!, b = m.group(2)!;
    return '${a.substring(6, 8)}/${a.substring(4, 6)} ${b.substring(0, 2)}:${b.substring(2, 4)}${kind == 'pit' ? ' · PIT' : ''}';
  }

  static final _lapCnt = <String, (int, int)>{}; // path → (mtime ms, จำนวน lap)

  /// นับจำนวน lap ในไฟล์แบบเร็ว (ใช้โชว์ในรายการไฟล์) · จำไว้ตามเวลาแก้ไขไฟล์
  ///  ดูจากไฟล์รอบคู่กัน (_laps.json / lap_….json) ก่อน · ไม่มี = นับจากคอลัมน์ lap ใน csv
  static Future<int> quickLapCount(String path) async {
    try {
      final f = File(path);
      final mt = (await f.lastModified()).millisecondsSinceEpoch;
      final c = _lapCnt[path];
      if (c != null && c.$1 == mt) return c.$2;
      var n = -1;
      final car = path.toLowerCase().endsWith('_data.csv');
      final jf = File(car ? path.replaceAll(RegExp(r'_data\.csv$'), '.json') : path.replaceAll(RegExp(r'\.csv$'), '_laps.json'));
      if (await jf.exists()) {
        try {
          final l = (jsonDecode(await jf.readAsString()) as Map)['laps'];
          if (l is List) n = l.length;
        } catch (_) {}
      }
      if (n < 0) {
        // นับจำนวนครั้งที่เลข lap เพิ่มขึ้น (= รอบที่วิ่งครบ)
        final lines = await f.readAsLines();
        final head = lines.isEmpty ? <String>[] : lines.first.split(',');
        final iLap = head.length > 2 && head[0] == 'time_s' ? 2 : (head.length > 1 && head[0] == 't_s' ? 1 : -1);
        n = 0;
        if (iLap >= 0) {
          int? prev;
          for (final l in lines.skip(1)) {
            final c = l.split(',');
            if (c.length <= iLap) continue;
            final v = int.tryParse(c[iLap]) ?? double.tryParse(c[iLap])?.round();
            if (v == null) continue;
            if (prev != null && v > prev && prev > 0) n++;
            prev = v;
          }
        }
      }
      _lapCnt[path] = (mt, n);
      return n;
    } catch (_) {
      return 0;
    }
  }

  static bool isLapLog(String path) {
    final n = path.split(RegExp(r'[\\/]')).last.toLowerCase();
    return n.endsWith('.csv') && (n.startsWith('pit_') || n.endsWith('_data.csv'));
  }

  /// อ่านไฟล์ · คืน null + ข้อความ ถ้าอ่านไม่ได้
  static Future<(LcFile?, String)> load(String path) async {
    try {
      final f = File(path);
      if (!await f.exists()) return (null, 'ไม่พบไฟล์');
      final lines = await f.readAsLines();
      if (lines.length < 3) return (null, 'ไฟล์ไม่มีข้อมูล');
      final head = lines.first.split(',');
      int iT, iLap, iLat, iLon, v0;
      int? iMs;
      String kind;
      if (head.length > 6 && head[0] == 'time_s' && head[1] == 'clock') {
        kind = 'pit';
        iT = 0;
        iLap = 2;
        iMs = 3;
        iLat = 4;
        iLon = 5;
        v0 = 6;
      } else if (head.length > 4 && head[0] == 't_s' && head[1] == 'lap') {
        kind = 'car';
        iT = 0;
        iLap = 1;
        iLat = 2;
        iLon = 3;
        v0 = 4;
      } else {
        return (null, 'ไม่ใช่ log รอบสนาม (ต้องเป็นไฟล์ pit_… หรือ …_data.csv)');
      }
      final lf = LcFile(path, kind);
      for (final h in head.sublist(v0)) {
        var n = h.trim().isEmpty ? 'col${lf.names.length + 1}' : h.trim();
        while (lf.names.contains(n)) {
          n = '$n*';
        }
        lf.names.add(n);
      }
      // ---- อ่านแถว ----
      final T = <double>[], L = <int>[], MS = <int?>[], LA = <double?>[], LO = <double?>[];
      final V = <List<double?>>[];
      for (final l in lines.skip(1)) {
        final c = l.split(',');
        if (c.length <= iLon) continue;
        final tt = double.tryParse(c[iT]);
        if (tt == null) continue;
        T.add(tt);
        L.add(int.tryParse(c[iLap]) ?? double.tryParse(c[iLap])?.round() ?? 0);
        MS.add(iMs == null ? null : int.tryParse(c[iMs]) ?? double.tryParse(c[iMs])?.round());
        final la = double.tryParse(c[iLat]), lo = double.tryParse(c[iLon]);
        final ok = la != null && lo != null && (la.abs() > 0.001 || lo.abs() > 0.001);
        LA.add(ok ? la : null);
        LO.add(ok ? lo : null);
        V.add([for (var i = v0; i < head.length; i++) i < c.length ? double.tryParse(c[i]) : null]);
      }
      if (T.isEmpty) return (null, 'ไฟล์ไม่มีข้อมูล');

      // ---- ข้อมูลรอบ (แม่นกว่า) ----
      final info = <int, (int, List<int>?)>{}; // n → (ms, sectors)
      LapSession? ses;
      if (kind == 'car') {
        final jf = File(path.replaceAll(RegExp(r'_data\.csv$'), '.json'));
        if (await jf.exists()) {
          try {
            ses = LapSession.fromJson((jsonDecode(await jf.readAsString()) as Map).cast<String, dynamic>());
            lf.track = ses.trackName;
            if (ses.line != null) lf.line = (ses.line!.lat, ses.line!.lon);
          } catch (_) {}
        }
      } else {
        final jf = File(path.replaceAll(RegExp(r'\.csv$'), '_laps.json'));
        if (await jf.exists()) {
          try {
            final j = (jsonDecode(await jf.readAsString()) as Map).cast<String, dynamic>();
            lf.track = '${j['trk'] ?? ''}';
            final ln = j['ln'];
            if (ln is List && ln.length >= 2) lf.line = ((ln[0] as num).toDouble(), (ln[1] as num).toDouble());
            for (final x in (j['laps'] as List? ?? [])) {
              final m = (x as Map).cast<String, dynamic>();
              final n = (m['n'] as num?)?.toInt(), ms = (m['ms'] as num?)?.toInt();
              if (n == null || ms == null) continue;
              final sec = m['sec'];
              info[n] = (ms, sec is List ? [for (final y in sec) (y as num).toInt()] : null);
            }
          } catch (_) {}
        }
      }

      void addLap(int n, int ms, List<int>? sec, bool est, List<int> idx, double Function(int) tOf) {
        if (idx.length < 5 || ms < 5000) return;
        final lap = LcLap(lf, n, ms, sec, est);
        for (final k in lf.names) {
          lap.v[k] = [];
        }
        // เก็บแถวตามลำดับเวลา (เวลาย้อน: ข้าม)
        final rows = <int>[], ts = <double>[];
        double prevT = -1;
        for (final i in idx) {
          final tt = tOf(i);
          if (tt < prevT) continue;
          prevT = tt;
          rows.add(i);
          ts.add(tt);
        }
        final (gla, glo) = cleanGps(ts, [for (final i in rows) LA[i]], [for (final i in rows) LO[i]]);
        GeoProj? pr;
        double? pa, po;
        var dist = 0.0;
        for (var r = 0; r < rows.length; r++) {
          final i = rows[r];
          final la = gla[r], lo = glo[r];
          if (la != null && lo != null) {
            final g = pr ??= GeoProj(la, lo);
            if (pa != null && po != null) {
              final step = (g.xy(la, lo) - g.xy(pa, po)).distance;
              if (step < 150) dist += step; // GPS กระโดด: ไม่นับ
            }
            pa = la;
            po = lo;
          }
          lap.t.add(ts[r]);
          lap.d.add(dist);
          lap.lat.add(la);
          lap.lon.add(lo);
          for (var k = 0; k < lf.names.length; k++) {
            lap.v[lf.names[k]]!.add(V[i][k]);
          }
        }
        // ตัดช่องที่ไม่มีค่าเลย
        lap.v.removeWhere((_, a) => a.every((x) => x == null));
        lap._derive();
        lf.laps.add(lap);
      }

      if (ses != null && ses.laps.isNotEmpty) {
        // log จากรถ + session: ใช้ช่วงเวลาของแต่ละรอบตรง ๆ
        for (final l in ses.laps) {
          final a = l.t0 / 1000, b = l.t1 / 1000;
          final idx = [for (var i = 0; i < T.length; i++) if (T[i] >= a - 0.05 && T[i] <= b + 0.05) i];
          addLap(l.n, l.ms, l.sectors(ses.nSplits), false, idx, (i) => (T[i] - a).clamp(0, 1e9).toDouble());
        }
      } else {
        // แยกรอบตามเลขรอบในคอลัมน์ lap
        final groups = <int, List<int>>{};
        for (var i = 0; i < T.length; i++) {
          if (L[i] >= 1) (groups[L[i]] ??= []).add(i);
        }
        final ns = groups.keys.toList()..sort();
        for (final n in ns) {
          final idx = groups[n]!;
          final nextFirst = groups[n + 1]?.first;
          final done = info.containsKey(n) || nextFirst != null;
          if (!done) continue; // รอบที่ยังวิ่งไม่จบ
          final t0 = T[idx.first];
          final ms0 = MS[idx.first];
          // เวลาในรอบ: ใช้ lap_ms จากรถถ้ามี (แม่นกว่าเวลารับที่พิท)
          double tOf(int i) => MS[i] != null ? MS[i]! / 1000 : T[i] - t0 + (ms0 ?? 0) / 1000;
          int ms;
          var est = false;
          if (info.containsKey(n)) {
            ms = info[n]!.$1;
          } else {
            est = true;
            ms = ((T[nextFirst!] - t0) * 1000).round() + (ms0 ?? 0);
          }
          addLap(n, ms, info[n]?.$2, est, idx, tOf);
        }
        if (lf.track.isEmpty && ses != null) lf.track = ses.trackName;
      }
      if (lf.laps.isEmpty) return (null, 'ไม่พบรอบที่วิ่งครบในไฟล์นี้ (ต้องกด START จับเวลาในรถ)');
      return (lf, '');
    } catch (e) {
      return (null, 'อ่านไฟล์ไม่ได้: $e');
    }
  }
}

/// ทำเส้น GPS ให้เรียบ + แม่นขึ้น (ใช้ตอนเปิด log เท่านั้น · ไฟล์ CSV เดิมไม่ถูกแก้)
///  1) GPS ส่งตำแหน่งช้ากว่า log (เช่น 1–10 ครั้ง/วิ) → แถวที่ตำแหน่งซ้ำเดิม = ยังไม่มีจุดใหม่
///     เติมระหว่างจุดจริงตามเวลา แทนการค้างแล้วกระโดด (ต้นเหตุเส้น "ยึกยือ" เป็นขั้นบันได)
///  2) จุดที่กระโดดเกินความเร็วที่รถทำได้ (> 400 กม./ชม.) = สัญญาณหลอก → ทิ้ง
///  3) เกลี่ยแบบถ่วงน้ำหนักตามเวลา ±0.5 วิ ลดอาการส่าย 1–3 เมตรของ GPS
(List<double?>, List<double?>) cleanGps(List<double> t, List<double?> lat, List<double?> lon) {
  final n = t.length;
  final outLa = List<double?>.filled(n, null), outLo = List<double?>.filled(n, null);
  var first = -1;
  for (var i = 0; i < n; i++) {
    if (lat[i] != null && lon[i] != null) {
      first = i;
      break;
    }
  }
  if (first < 0) return (outLa, outLo);
  final g = GeoProj(lat[first]!, lon[first]!);
  // 1+2) จุดจริง (ตำแหน่งเปลี่ยน) ที่ผ่านเช็กความเร็ว
  final kt = <double>[], kx = <double>[], ky = <double>[];
  double? la0, lo0;
  for (var i = 0; i < n; i++) {
    final a = lat[i], o = lon[i];
    if (a == null || o == null) continue;
    if (a == la0 && o == lo0) continue; // ซ้ำ = GPS ยังไม่ส่งจุดใหม่
    la0 = a;
    lo0 = o;
    final p = g.xy(a, o);
    if (kt.isNotEmpty) {
      final dt = t[i] - kt.last;
      final dd = (p - Offset(kx.last, ky.last)).distance;
      if (dt <= 0) continue;
      if (dd / dt > 111 && dd > 15) continue; // > 400 กม./ชม. = กระโดด
    }
    kt.add(t[i]);
    kx.add(p.dx);
    ky.add(p.dy);
  }
  if (kt.length < 2) {
    for (var i = 0; i < n; i++) {
      outLa[i] = lat[i];
      outLo[i] = lon[i];
    }
    return (outLa, outLo);
  }
  // เติมตามเวลา (เส้นตรงระหว่างจุดจริง · ช่องว่างเกิน 3 วิ = สัญญาณหาย ไม่เติม)
  final xs = List<double?>.filled(n, null), ys = List<double?>.filled(n, null);
  var j = 0;
  for (var i = 0; i < n; i++) {
    final tt = t[i];
    if (tt < kt.first - 0.05 || tt > kt.last + 0.05) continue;
    while (j + 1 < kt.length && kt[j + 1] < tt) {
      j++;
    }
    if (j + 1 >= kt.length) {
      xs[i] = kx.last;
      ys[i] = ky.last;
      continue;
    }
    final dt = kt[j + 1] - kt[j];
    if (dt > 3) continue;
    final f = dt <= 0 ? 0.0 : ((tt - kt[j]) / dt).clamp(0.0, 1.0);
    xs[i] = kx[j] + (kx[j + 1] - kx[j]) * f;
    ys[i] = ky[j] + (ky[j + 1] - ky[j]) * f;
  }
  // 3) เกลี่ย ±0.5 วิ (น้ำหนักสามเหลี่ยม: ใกล้ = หนัก)
  const w = 0.5;
  var a0 = 0, b0 = 0;
  for (var i = 0; i < n; i++) {
    if (xs[i] == null) continue;
    while (a0 < i && t[i] - t[a0] > w) {
      a0++;
    }
    if (b0 < i) b0 = i;
    while (b0 + 1 < n && t[b0 + 1] - t[i] <= w) {
      b0++;
    }
    var sx = 0.0, sy = 0.0, sw = 0.0;
    for (var k = a0; k <= b0; k++) {
      final x = xs[k], y = ys[k];
      if (x == null || y == null) continue;
      final q = 1 - (t[k] - t[i]).abs() / (w * 1.01);
      if (q <= 0) continue;
      sx += x * q;
      sy += y * q;
      sw += q;
    }
    if (sw <= 0) continue;
    outLa[i] = g.lat0 + sy / sw / GeoProj.ky;
    outLo[i] = g.lon0 + sx / sw / g.kx;
  }
  return (outLa, outLo);
}
