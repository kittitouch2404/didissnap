// run_report.dart — รายงานรอบวิ่ง 1 หน้า (HTML เปิดในเบราว์เซอร์ → พิมพ์ / บันทึกเป็น PDF ได้)
//  ข้อมูลรถ · สรุปค่าทั้งรอบ · ช่วงคันเร่งสุด (WOT) · ข้อสังเกต · กราฟตามเวลา · AFR ตามรอบ (WOT)
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../settings.dart';
import 'log_run.dart';
import 'runs.dart';
import 'services.dart';

class RunReport {
  static String _esc(String s) => const HtmlEscape().convert(s);

  /// ดัชนีค่า knock: จากไฟล์ (Hondata) หรือ Custom PID ที่ชื่อมีคำว่า KNOCK
  static int? _knockIx(LogRun r, AppSettings s) {
    final k = extraIx('KNOCK');
    if (r.cols.containsKey(k)) return k;
    for (final e in r.cols.keys) {
      if (e >= 0 && kGMetrics[e].custom != null && mLabel(e, s).toUpperCase().contains('KNOCK')) return e;
    }
    return null;
  }

  static ({double lo, double avg, double hi, int n}) _stat(List<double> v, bool Function(int i)? use) {
    var lo = double.infinity, hi = -double.infinity, sum = 0.0;
    var n = 0;
    for (var i = 0; i < v.length; i++) {
      final x = v[i];
      if (x.isNaN || (use != null && !use(i))) continue;
      lo = math.min(lo, x);
      hi = math.max(hi, x);
      sum += x;
      n++;
    }
    return (lo: lo, avg: n == 0 ? double.nan : sum / n, hi: hi, n: n);
  }

  /// กราฟเส้นตามเวลา (SVG) · หลายเส้นในกรอบเดียว
  static String _chart(String title, List<double> t, List<(String, List<double>, String)> lines, {double w = 1000, double h = 170}) {
    const l = 46.0, r = 10.0, top = 22.0, bot = 22.0;
    final pw = w - l - r, ph = h - top - bot;
    var t0 = double.infinity, t1 = -double.infinity, lo = double.infinity, hi = -double.infinity;
    for (final x in t) {
      if (x.isNaN) continue;
      t0 = math.min(t0, x);
      t1 = math.max(t1, x);
    }
    for (final (_, v, _) in lines) {
      for (final x in v) {
        if (x.isNaN) continue;
        lo = math.min(lo, x);
        hi = math.max(hi, x);
      }
    }
    if (!t0.isFinite || !lo.isFinite || t1 <= t0) return '';
    if (hi - lo < 1e-6) {
      hi += 1;
      lo -= 1;
    }
    final pad = (hi - lo) * 0.08;
    lo -= pad;
    hi += pad;
    double px(double x) => l + (x - t0) / (t1 - t0) * pw;
    double py(double y) => top + (1 - (y - lo) / (hi - lo)) * ph;
    final b = StringBuffer('<svg viewBox="0 0 $w $h" width="100%" xmlns="http://www.w3.org/2000/svg">');
    b.write('<text x="$l" y="14" font-size="12" font-weight="700">${_esc(title)}</text>');
    for (var k = 0; k <= 4; k++) {
      final y = lo + (hi - lo) * k / 4;
      b.write('<line x1="$l" x2="${w - r}" y1="${py(y).toStringAsFixed(1)}" y2="${py(y).toStringAsFixed(1)}" stroke="#e3e3e3"/>');
      b.write('<text x="${l - 4}" y="${(py(y) + 4).toStringAsFixed(1)}" font-size="10" text-anchor="end" fill="#666">${y.toStringAsFixed(hi - lo < 10 ? 1 : 0)}</text>');
    }
    for (var k = 0; k <= 5; k++) {
      final x = t0 + (t1 - t0) * k / 5;
      b.write('<text x="${px(x).toStringAsFixed(1)}" y="${h - 6}" font-size="10" text-anchor="middle" fill="#666">${(x - t0).toStringAsFixed(1)} s</text>');
    }
    var lx = l + 160.0;
    for (final (name, v, col) in lines) {
      // ลดจุดให้เหลือไม่เกิน ~1200 จุดต่อเส้น
      final step = math.max(1, (v.length / 1200).ceil());
      final p = StringBuffer();
      var pen = false;
      for (var i = 0; i < v.length && i < t.length; i += step) {
        if (v[i].isNaN || t[i].isNaN) {
          pen = false;
          continue;
        }
        p.write('${pen ? 'L' : 'M'}${px(t[i]).toStringAsFixed(1)} ${py(v[i]).toStringAsFixed(1)} ');
        pen = true;
      }
      b.write('<path d="$p" fill="none" stroke="$col" stroke-width="1.3"/>');
      b.write('<rect x="$lx" y="6" width="10" height="10" fill="$col"/><text x="${lx + 14}" y="15" font-size="11">${_esc(name)}</text>');
      lx += 20 + name.length * 7.0;
    }
    b.write('</svg>');
    return b.toString();
  }

  /// AFR ตามรอบ (เฉพาะช่วงคันเร่งสุด)
  static String _scatter(List<double> rpm, List<double> afr, bool Function(int) use, {double w = 1000, double h = 220}) {
    const l = 46.0, r = 10.0, top = 22.0, bot = 22.0;
    final pw = w - l - r, ph = h - top - bot;
    final pts = <(double, double)>[];
    for (var i = 0; i < rpm.length && i < afr.length; i++) {
      if (!use(i) || rpm[i].isNaN || afr[i].isNaN || afr[i] > 22) continue;
      pts.add((rpm[i], afr[i]));
    }
    if (pts.length < 5) return '';
    final x0 = (pts.map((p) => p.$1).reduce(math.min) / 500).floor() * 500.0;
    final x1 = (pts.map((p) => p.$1).reduce(math.max) / 500).ceil() * 500.0;
    var lo = pts.map((p) => p.$2).reduce(math.min), hi = pts.map((p) => p.$2).reduce(math.max);
    lo = math.min(lo, 11.0);
    hi = math.max(hi, 14.0);
    double px(double x) => l + (x - x0) / math.max(1, x1 - x0) * pw;
    double py(double y) => top + (1 - (y - lo) / (hi - lo)) * ph;
    final b = StringBuffer('<svg viewBox="0 0 $w $h" width="100%" xmlns="http://www.w3.org/2000/svg">');
    b.write('<text x="$l" y="14" font-size="12" font-weight="700">AFR ตามรอบ (ช่วงคันเร่งสุด)</text>');
    for (final y in [11.0, 11.5, 12.0, 12.5, 13.0, 13.5, 14.0, 14.5]) {
      if (y < lo || y > hi) continue;
      b.write('<line x1="$l" x2="${w - r}" y1="${py(y).toStringAsFixed(1)}" y2="${py(y).toStringAsFixed(1)}" stroke="#e3e3e3"/>');
      b.write('<text x="${l - 4}" y="${(py(y) + 4).toStringAsFixed(1)}" font-size="10" text-anchor="end" fill="#666">$y</text>');
    }
    for (var x = x0; x <= x1; x += 1000) {
      b.write('<text x="${px(x).toStringAsFixed(1)}" y="${h - 6}" font-size="10" text-anchor="middle" fill="#666">${x.toInt()}</text>');
    }
    final step = math.max(1, (pts.length / 3000).ceil());
    for (var i = 0; i < pts.length; i += step) {
      final (x, y) = pts[i];
      final c = y > 13.2 ? '#d62828' : (y < 11.5 ? '#1d6fd6' : '#2a9d55');
      b.write('<circle cx="${px(x).toStringAsFixed(1)}" cy="${py(y).toStringAsFixed(1)}" r="1.8" fill="$c"/>');
    }
    b.write('</svg>');
    return b.toString();
  }

  /// สร้างรายงาน → คืนไฟล์ .html (อยู่ข้างไฟล์ log)
  static Future<File?> build(File csv, AppSettings s) async {
    final r = await LogRun.load(csv);
    if (r == null) return null;
    final meta = RunMeta.of(csv);
    List<double>? c(String name) => r.cols[metricIx(name)];
    final rpm = c('RPM'), tps = c('TPS'), afr = c('AFR'), map = r.cols[extraIx('MAP')];
    final kn = _knockIx(r, s);
    // ช่วงคันเร่งสุด: รอบ ≥ 2500 และ (คันเร่ง ≥ 90% หรือ MAP ≥ 95 kPa)
    bool wot(int i) {
      final rp = rpm != null && i < rpm.length ? rpm[i] : double.nan;
      final tp = tps != null && i < tps.length ? tps[i] : double.nan;
      final mp = map != null && i < map.length ? map[i] : double.nan;
      return !rp.isNaN && rp >= 2500 && ((!tp.isNaN && tp >= 90) || (!mp.isNaN && mp >= 95));
    }

    String f(double v, int d) => v.isFinite ? v.toStringAsFixed(d) : '-';
    final rows = StringBuffer();
    final keys = r.cols.keys.toList()..sort((a, b) => (a < 0 ? 1000 - a : a).compareTo(b < 0 ? 1000 - b : b));
    for (final k in keys) {
      final st = _stat(r.cols[k]!, null);
      if (st.n == 0) continue;
      final u = mUnitRaw(k, s);
      rows.write('<tr><td>${_esc(mLabel(k, s))}${u.isEmpty ? '' : ' <span class="u">(${_esc(u)})</span>'}</td>'
          '<td>${f(st.lo, mDecRaw(k))}</td><td>${f(st.avg, mDecRaw(k))}</td><td><b>${f(st.hi, mDecRaw(k))}</b></td></tr>');
    }
    // ช่วงคันเร่งสุด
    final wotN = rpm == null ? 0 : List.generate(rpm.length, (i) => i).where(wot).length;
    final wots = StringBuffer();
    final notes = <String>[];
    if (wotN > 0) {
      for (final k in [metricIx('AFR'), metricIx('TIMING'), extraIx('MAP'), metricIx('BOOST'), extraIx('DUTY'), extraIx('AFRERR'), if (kn != null) kn]) {
        final v = r.cols[k];
        if (v == null) continue;
        final st = _stat(v, wot);
        if (st.n == 0) continue;
        wots.write('<tr><td>${_esc(mLabel(k, s))}</td><td>${f(st.lo, mDecRaw(k))}</td><td>${f(st.avg, mDecRaw(k))}</td><td><b>${f(st.hi, mDecRaw(k))}</b></td></tr>');
      }
      if (afr != null) {
        final a = _stat(afr, (i) => wot(i) && afr[i] < 22);
        if (a.n > 0 && a.hi > 13.2) notes.add('AFR ช่วงคันเร่งสุด บางสุด ${f(a.hi, 1)} (เกิน 13.2) — เช็กน้ำมันช่วงนั้น');
        if (a.n > 0 && a.lo < 11.0) notes.add('AFR ช่วงคันเร่งสุด หนาสุด ${f(a.lo, 1)} (ต่ำกว่า 11.0)');
      }
      final dt = r.cols[extraIx('DUTY')];
      if (dt != null) {
        final d = _stat(dt, wot);
        if (d.n > 0 && d.hi > 85) notes.add('หัวฉีดเปิดถึง ${f(d.hi, 0)}% — ใกล้เต็มหัว');
      }
    } else {
      notes.add('ไม่มีช่วงคันเร่งสุดในรอบนี้ (รอบ ≥ 2500 และ คันเร่ง ≥ 90% หรือ MAP ≥ 95 kPa)');
    }
    if (kn != null) {
      final k = _stat(r.cols[kn]!, null);
      if (k.n > 0 && k.hi > 0) {
        final cnt = r.cols[kn]!.where((x) => !x.isNaN && x > 0).length;
        notes.add('มี Knock retard สูงสุด ${f(k.hi, 1)}° (${(cnt / k.n * 100).toStringAsFixed(1)}% ของรอบ)');
      } else if (k.n > 0) {
        notes.add('ไม่พบ Knock retard');
      }
    }
    final ect = c('COOLANT');
    if (ect != null) {
      final e = _stat(ect, null);
      if (e.hi >= 105) notes.add('น้ำร้อนสูงสุด ${f(e.hi, 0)}°C');
    }
    final iat = c('IAT');
    if (iat != null) {
      final e = _stat(iat, null);
      if (e.hi >= 60) notes.add('IAT สูงสุด ${f(e.hi, 0)}°C (อากาศร้อน กำลังตก)');
    }
    // กราฟ
    final t = r.t;
    final charts = StringBuffer();
    if (rpm != null) charts.write(_chart('รอบเครื่อง (rpm)', t, [('RPM', rpm, '#ff7a00')]));
    if (afr != null) {
      charts.write(_chart('AFR', t, [
        ('AFR', [for (final x in afr) x > 22 ? double.nan : x], '#d6336c'),
        if (r.cols[extraIx('AFRT')] != null) ('เป้า', r.cols[extraIx('AFRT')]!, '#1d6fd6'),
      ]));
    }
    if (map != null) {
      charts.write(_chart('MAP (kPa)', t, [('MAP', map, '#7b4bd6')]));
    } else if (c('BOOST') != null) {
      charts.write(_chart('BOOST (bar)', t, [('BOOST', c('BOOST')!, '#7b4bd6')]));
    }
    if (c('TIMING') != null) charts.write(_chart('องศาไฟ (°)', t, [('Ignition timing', c('TIMING')!, '#d62828')]));
    if (kn != null) charts.write(_chart('Knock retard (°)', t, [('Knock', r.cols[kn]!, '#111111')]));
    if (rpm != null && afr != null) charts.write(_scatter(rpm, afr, wot));
    var ta = double.infinity, tb = -double.infinity;
    for (final x in t) {
      if (x.isNaN) continue;
      ta = math.min(ta, x);
      tb = math.max(tb, x);
    }
    final dur = tb > ta ? tb - ta : 0.0;
    final title = [
      if (meta.model.isNotEmpty) meta.model,
      if (meta.plate.isNotEmpty) meta.plate,
      if (meta.run > 0) 'รอบที่ ${meta.run}',
    ].join(' · ');
    final html = '''<!DOCTYPE html><html lang="th"><head><meta charset="utf-8"><title>${_esc(title.isEmpty ? r.name : title)}</title>
<style>
body{font-family:'Segoe UI','Leelawadee UI',Tahoma,sans-serif;margin:24px;color:#111;max-width:1050px}
h1{font-size:22px;margin:0 0 4px} .sub{color:#555;font-size:13px;margin-bottom:14px}
table{border-collapse:collapse;width:100%;font-size:13px;margin:6px 0 16px} td,th{border-bottom:1px solid #e6e6e6;padding:4px 8px;text-align:right}
td:first-child,th:first-child{text-align:left} th{background:#f4f4f4} .u{color:#888;font-size:11px}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:18px} h2{font-size:15px;margin:14px 0 4px}
.notes li{margin:3px 0} .card{border:1px solid #e3e3e3;border-radius:8px;padding:10px 14px;margin-bottom:12px}
@media print{body{margin:8mm} .noprint{display:none}}
</style></head><body>
<div class="noprint" style="float:right"><button onclick="window.print()">พิมพ์ / บันทึก PDF</button></div>
<h1>${_esc(title.isEmpty ? 'รายงานรอบวิ่ง' : title)}</h1>
<div class="sub">${_esc([
      if (meta.date.isNotEmpty) meta.date,
      'ยาว ${dur.toStringAsFixed(1)} วินาที',
      if (meta.customer.isNotEmpty) 'ลูกค้า: ${meta.customer}',
      if (meta.note.isNotEmpty) 'หมายเหตุรอบ: ${meta.note}',
      if (meta.auto) 'อัดอัตโนมัติ',
    ].join(' · '))}</div>
${meta.carNote.isEmpty ? '' : '<div class="card"><b>ข้อมูลรถ / ของที่แต่ง:</b> ${_esc(meta.carNote)}</div>'}
<div class="card"><b>ข้อสังเกต</b><ul class="notes">${notes.isEmpty ? '<li>ไม่มีจุดผิดปกติ</li>' : notes.map((n) => '<li>${_esc(n)}</li>').join()}</ul></div>
<div class="grid">
<div><h2>ทั้งรอบ</h2><table><tr><th>ค่า</th><th>ต่ำสุด</th><th>เฉลี่ย</th><th>สูงสุด</th></tr>$rows</table></div>
<div><h2>ช่วงคันเร่งสุด ($wotN จุด)</h2>${wots.isEmpty ? '<p>-</p>' : '<table><tr><th>ค่า</th><th>ต่ำสุด</th><th>เฉลี่ย</th><th>สูงสุด</th></tr>$wots</table>'}</div>
</div>
<h2>กราฟ</h2>$charts
<div class="sub" style="margin-top:16px">ไฟล์: ${_esc(LogRun.base(csv.path))} · สร้างโดย Didissnap</div>
</body></html>''';
    final out = File(csv.path.replaceFirst(RegExp(r'\.[A-Za-z]+$'), '_report.html'));
    await out.writeAsString(html);
    return out;
  }

  /// เปิดรายงานในเบราว์เซอร์ (Windows)
  static Future<void> open(File f) async {
    try {
      await Process.run('explorer', [f.path.replaceAll('/', '\\')]);
    } catch (_) {}
  }
}
