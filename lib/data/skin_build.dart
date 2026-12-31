// skin_build.dart — สร้างสกินโดยไม่ต้องมี skin.json มาก่อน
//  1) แยกว่าไฟล์ที่เลือกเป็นอะไร: สกินของแอป · ธีม Torque Pro · รูปภาพ (probeSkin — ทำในเธรดแยก)
//  2) รายการของที่วาง ("edit" ใน skin.json) → slots / items ที่หน้าสกินวาดได้ (buildSkin)
//  หน้าจัดวางในแอป (ui/skin_edit.dart) แก้ที่ "edit" แล้วเรียก buildSkin ใหม่
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as im;

import 'dash20.dart';
import 'skin.dart' show kSkinMetrics;

typedef SkinEl = Map<String, dynamic>;

double _d(SkinEl e, String k, double def) => (e[k] as num?)?.toDouble() ?? def;
double _r(double v) => (v * 10).roundToDouble() / 10;

/// แบ่งสเกลให้ลงตัว: (ต่ำ, สูง, ห่างช่องละ) — ขยายช่วงออกให้พอดีขีด ไม่เกิน 10 ช่อง
(double, double, double) niceScale(double lo, double hi) {
  if (!lo.isFinite || !hi.isFinite || hi - lo < 1e-6) return (0, 100, 10);
  final span = hi - lo;
  final p = math.pow(10, (math.log(span / 10) / math.ln10).floor()).toDouble();
  for (final k in const [1.0, 2.0, 5.0, 10.0, 20.0]) {
    final st = p * k;
    final a = (lo / st + 1e-6).floor(), b = (hi / st - 1e-6).ceil();
    if (b - a <= 10) return (a * st, b * st, st);
  }
  return (lo, hi, span / 10);
}

/// ชนิดของที่วางได้ (คีย์, ชื่อ, กว้าง, สูง)
const kSkinKinds = [
  ('num', 'ตัวเลข', 220.0, 130.0),
  ('bar', 'แถบ', 360.0, 90.0),
  ('arc', 'วงโค้ง', 260.0, 260.0),
  ('dial', 'หน้าปัดเข็ม', 300.0, 300.0),
  ('needle', 'เข็มอย่างเดียว', 300.0, 300.0),
  ('text', 'ข้อความ', 240.0, 60.0),
  ('box', 'แผ่นปิด', 200.0, 90.0),
];

/// ชนิดที่ผูกกับค่ารถ
bool skinElHasValue(SkinEl e) => e['k'] != 'text' && e['k'] != 'box';

/// ช่องของของชิ้นนี้ (ชื่อ / หน่วย / ช่วง) · m = คีย์ใน kSkinMetrics หรือ 'm:<ชื่อใน kGMetrics>'
Map<String, dynamic> _slot(SkinEl e) {
  final m = '${e['m'] ?? 'rpm'}', own = kSkinMetrics[m];
  final lo = e['lo'] as num?, hi = e['hi'] as num?;
  final name = '${e['name'] ?? ''}';
  final j = <String, dynamic>{for (final k in const ['x', 'y', 'w', 'h']) k: _d(e, k, 0)};
  if (m.startsWith('m:')) j['pick'] = m;
  j['metric'] = own == null ? 'rpm' : m;
  if (name.isNotEmpty) j['label'] = name;
  if (e['unitTxt'] is String) j['unit'] = e['unitTxt'];
  if (own != null || (lo != null && hi != null)) {
    final a = lo?.toDouble() ?? own?.$4 ?? 0, b = hi?.toDouble() ?? own?.$5 ?? 100;
    // หน้าปัดที่วาดขีดเอง = ขยายช่วงให้ลงขีดพอดี · เข็มทับหน้าปัดในรูป / แถบ = ใช้ช่วงที่ตั้งเป๊ะ ๆ
    final ticks = e['k'] == 'dial' || e['k'] == 'tq';
    final (x, y, st) = !ticks && (lo != null || hi != null) ? (a, b, niceScale(a, b).$3) : niceScale(a, b);
    j.addAll({'min': x, 'max': y, 'major': st, 'sub': 5, 'div': y.abs() >= 3000 ? 1000 : 1, 'fix': lo != null && hi != null});
  }
  if (e['dec'] is num) j['dec'] = e['dec'];
  return j;
}

/// ของ 1 ชิ้น → ของที่หน้าสกินวาด
List<Map<String, dynamic>> _items(SkinEl e, int slot) {
  final x = _d(e, 'x', 0), y = _d(e, 'y', 0), w = _d(e, 'w', 100), h = _d(e, 'h', 60);
  final c = '${e['c'] ?? '#FFFFFF'}', cover = '${e['cover'] ?? ''}', font = '${e['font'] ?? 'Rajdhani'}';
  final lab = e['lab'] != false, unit = e['unit'] != false;
  final out = <Map<String, dynamic>>[];
  Map<String, dynamic> at(String t, double l, double tp, double ww, double hh, [Map<String, dynamic> more = const {}]) =>
      {'type': t, if (slot >= 0) 'slot': slot, 'x': _r(x + l), 'y': _r(y + tp), 'w': _r(ww), 'h': _r(hh), ...more};
  Map<String, dynamic> value(double l, double tp, double ww, double hh, {String align = 'center', String? f, String? col}) =>
      at('value', l, tp, ww, hh, {'font': f ?? font, 'size': _r(math.min(hh * 0.98, ww / 1.9)), 'weight': 700, 'align': align, 'color': col ?? c, 'unit': false, 'fitw': true});
  Map<String, dynamic> small(String t, double l, double tp, double ww, double hh, {String align = 'center', String? f, String? col}) =>
      at(t, l, tp, ww, hh, {'font': f ?? font, 'size': _r(hh * 0.95), 'align': align, 'color': col ?? c});
  final sq = math.min(w, h), ox = (w - sq) / 2, oy = (h - sq) / 2;
  final a0 = _d(e, 'a0', -135), a1 = _d(e, 'a1', 135);
  final red = e['red'] is num ? {'redFrom': e['red']} : const <String, dynamic>{};
  final round = e['k'] == 'arc' || e['k'] == 'dial' || e['k'] == 'needle';
  if (cover.isNotEmpty && e['k'] != 'tq') {
    out.add(round ? at('box', ox, oy, sq, sq, {'color': cover, 'r': _r(sq / 2)}) : at('box', 0, 0, w, h, {'color': cover, 'r': _r(_d(e, 'r', math.min(12, h * 0.12)))}));
  }
  switch (e['k']) {
    case 'num':
      final lh = lab ? h * 0.24 : 0.0, uh = unit ? h * 0.2 : 0.0;
      if (lab) out.add(small('label', w * .04, h * .02, w * .92, lh * .92));
      if (unit) out.add(small('unit', w * .04, h - uh, w * .92, uh * .92));
      out.add(value(w * .03, lh, w * .94, h - lh - uh));
    case 'bar':
      final top = lab || unit ? h * 0.46 : 0.0;
      if (lab) out.add(small('label', 0, top * .12, w * .55, top * .72, align: 'left'));
      if (unit) out.add(value(w * .55, 0, w * .45, top, align: 'right'));
      out.add(at('bar', 0, top, w, h - top, {'segments': 24, 'gap': .22, 'style': 'rect', 'color': c, 'color2': c, 'offColor': '#40808080', 'redColor': '#FF3246', ...red}));
    case 'arc':
      out.add(at('arc', ox, oy, sq, sq, {'a0': a0, 'a1': a1, 'thick': _r(sq * .085), 'segments': 0, 'color': c, 'color2': c, 'offColor': '#40808080', 'redColor': '#FF3246', ...red}));
      out.add(value(ox + sq * .18, oy + sq * .34, sq * .64, sq * .3));
      if (lab) out.add(small('label', ox + sq * .24, oy + sq * .22, sq * .52, sq * .09));
      if (unit) out.add(small('unit', ox + sq * .3, oy + sq * .66, sq * .4, sq * .08));
    case 'dial':
      out.add(at('scale', ox, oy, sq, sq, {'a0': a0, 'a1': a1, 'font': font, 'color': c, 'size': .125, 'rOut': .97, 'rNum': .74, 'rLim': .83}));
      if (lab) out.add(small('label', ox + sq * .3, oy + sq * .29, sq * .4, sq * .075));
      if (unit) out.add(small('unit', ox + sq * .36, oy + sq * .84, sq * .28, sq * .065));
      out.add(value(ox + sq * .32, oy + sq * .66, sq * .36, sq * .17));
      out.add(at('needle', ox, oy, sq, sq, {'a0': a0, 'a1': a1, 'len': .84, 'thick': _r(sq * .03), 'cap': _r(sq * .045), 'capColor': '#222222', 'color': '${e['nc'] ?? '#FF3246'}'}));
    case 'needle':
      out.add(at('needle', ox, oy, sq, sq, {
        'a0': a0, 'a1': a1, 'len': .95, 'thick': _r(math.max(4, sq * .028)), 'cap': _r(sq * .045), 'capColor': '#222222', 'color': '${e['nc'] ?? '#FF3246'}'}));
    case 'text':
      out.add({...at('text', 0, 0, w, h, {'text': '${e['txt'] ?? ''}', 'font': font, 'size': _r(h * .8), 'weight': 700, 'align': 'center', 'color': c, 'fitw': true})}..remove('slot'));
    case 'tq':
      // หน้าปัดจากธีม Torque Pro
      final f = '${e['font'] ?? 'Rajdhani'}', vf = '${e['vfont'] ?? f}', vc = '${e['vc'] ?? c}';
      if (e['face'] is String) out.add(at('image', ox, oy, sq, sq, {'img': e['face'], 'fit': 'fill'})..remove('slot'));
      final arc = e['style'] == 'arc';
      if (e['ticks'] == true) out.add(at('scale', ox, oy, sq, sq, {'a0': a0, 'a1': a1, 'font': f, 'color': '${e['tc'] ?? c}', 'size': .1035}));
      if (arc) {
        out.add(small('label', ox + sq * .226, oy + sq * .336, sq * .547, sq * .059, f: f));
        out.add(small('unit', ox + sq * .353, oy + sq * .64, sq * .293, sq * .056, f: f));
        out.add(at('arc', ox + sq * .053, oy + sq * .053, sq * .894, sq * .894,
            {'a0': a0, 'a1': a1, 'thick': _r(sq * .041), 'segments': 36, 'gap': .3, 'color': vc, 'color2': vc, 'offColor': '#00000000'}));
        out.add(value(ox + sq * .158, oy + sq * .408, sq * .684, sq * .215, f: vf, col: vc)..['weight'] = 400);
      } else {
        out.add(small('label', ox + sq * .3, oy + sq * .35, sq * .4, sq * .06, f: f));
        out.add(small('unit', ox + sq * .4, oy + sq * .69, sq * .2, sq * .045, f: f));
        out.add(value(ox + sq * .37, oy + sq * .6, sq * .26, sq * .075, f: vf, col: vc)..['weight'] = 400);
        out.add(at('needle', ox, oy, sq, sq, {
          'a0': a0, 'a1': a1, 'color': '${e['nc'] ?? '#FF3246'}',
          if (e['img'] is String) ...{'img': e['img'], 'px': .5, 'py': .5, 'len': 1.0} else ...{'len': .8, 'thick': _r(sq * .025), 'cap': _r(sq * .04)},
        }));
      }
  }
  return out;
}

/// ประกอบ skin.json จากรายการของที่วาง
Map<String, dynamic> buildSkin({required String name, required double w, required double h, String? bg, String bgColor = '#000000', List<Map<String, dynamic>> fonts = const [], required List<SkinEl> edit}) {
  final slots = <Map<String, dynamic>>[], items = <Map<String, dynamic>>[];
  for (final e in edit) {
    var i = -1;
    if (skinElHasValue(e)) {
      i = slots.length;
      slots.add(_slot(e));
    }
    items.addAll(_items(e, i));
  }
  return {
    'format': 'didissnap-skin', 'version': 1, 'name': name, 'w': w, 'h': h,
    if (bg != null) 'bg': bg, 'bgColor': bgColor, if (fonts.isNotEmpty) 'fonts': fonts,
    'slots': slots, 'items': items, 'edit': edit,
  };
}

// ====================================================================== แยกชนิดไฟล์
enum SkinFile { own, torque, pictures, dash }

class SkinProbe {
  SkinProbe(this.kind, {this.zip, this.json, this.files = const {}, this.pics = const [], this.faces = const [], this.engine});
  final SkinFile kind;

  /// own: ไบต์ zip ที่มี skin.json
  final Uint8List? zip;

  /// torque: skin.json ที่แปลงแล้ว + ไฟล์ที่ต้องเขียน
  final Map<String, dynamic>? json;
  final Map<String, Uint8List> files;

  /// dash: หน้าปัดชุด Didi (จาก .json หรือทุกแบบในตัววาด) + ตัววาด (null = ไฟล์นี้ไม่มี)
  final List<DashFace> faces;
  final String? engine;

  /// pictures: (ชื่อ, ไบต์)
  final List<(String, Uint8List)> pics;
}

/// นามสกุลจริงของรูปจากไบต์ · null = ไม่ใช่รูป
String? pictureExt(Uint8List b) {
  if (b.length < 12) return null;
  if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return 'gif';
  if (b[0] == 0xFF && b[1] == 0xD8) return 'jpg';
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'png';
  if (b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) return 'webp';
  return null;
}

String _base(String p) {
  final n = p.split(RegExp(r'[/\\]')).last, i = n.lastIndexOf('.');
  return i > 0 ? n.substring(0, i) : n;
}

const _maxFile = 60 << 20, _maxPics = 60, _maxAll = 150 << 20;

Uint8List? _bytes(ArchiveFile f) {
  try {
    final Object? c = f.content;
    return c is Uint8List ? c : Uint8List.fromList(c as List<int>);
  } catch (_) {
    return null;
  }
}

/// ไฟล์ที่ผู้ใช้เลือก → เป็นสกินแบบไหน · โยนข้อความอธิบายถ้าใช้ไม่ได้
SkinProbe probeSkin(Uint8List raw, String fileName) {
  if (raw.isNotEmpty && raw[0] != 0x50 && (raw[0] == 0x7B || raw[0] == 0xEF || raw[0] == 0x3C || raw[0] == 0x0A || raw[0] == 0x0D || raw[0] == 0x20)) {
    final f = dashPresets(raw);
    if (f != null && f.isNotEmpty) return SkinProbe(SkinFile.dash, faces: f);
    final e = dashEngine(raw);
    if (e != null) return _dash(const [], e);
    if (raw[0] == 0x7B) throw 'ไฟล์ .json นี้ไม่ใช่ของแอปนี้หรือ Didi Monitor';
  }
  final ext = pictureExt(raw);
  if (ext != null) return SkinProbe(SkinFile.pictures, pics: [(_base(fileName), raw)]);
  if (raw.length > 4 && raw[0] == 0x52 && raw[1] == 0x61 && raw[2] == 0x72) throw 'ไฟล์ .rar เปิดไม่ได้ — แตกไฟล์แล้วบีบใหม่เป็น .zip หรือเลือกรูปข้างในโดยตรง';
  if (raw.length > 4 && raw[0] == 0x37 && raw[1] == 0x7A) throw 'ไฟล์ .7z เปิดไม่ได้ — แตกไฟล์แล้วบีบใหม่เป็น .zip หรือเลือกรูปข้างในโดยตรง';
  if (raw.length < 4 || raw[0] != 0x50 || raw[1] != 0x4B) throw 'ใช้ได้เฉพาะไฟล์ .zip หรือรูปภาพ (png · jpg · webp · gif)';
  final Archive a;
  try {
    a = ZipDecoder().decodeBytes(raw);
  } catch (_) {
    throw 'เปิดไฟล์ .zip ไม่ได้ ไฟล์อาจไม่ครบ ลองดาวน์โหลดใหม่';
  }
  final fs = [for (final f in a.files) if (f.isFile && f.size <= _maxFile && !f.name.contains('__MACOSX')) f];
  String low(ArchiveFile f) => f.name.toLowerCase();
  final dash = {for (final f in fs) if (low(f).endsWith('.dash') && f.size < 200000) f.name: _bytes(f)};
  final got = _ownOrTorque(raw, fs, dash);
  if (got != null) return got;
  // ชุดแจก: ธีม / สกินเป็น .zip ซ้อนอยู่ข้างใน
  final inner = [for (final f in fs) if (low(f).endsWith('.zip')) f]..sort((x, y) => y.size.compareTo(x.size));
  for (final f in inner.take(8)) {
    final b = _bytes(f);
    if (b == null) continue;
    try {
      final q = [for (final g in ZipDecoder().decodeBytes(b).files) if (g.isFile && g.size <= _maxFile) g];
      final r = _ownOrTorque(b, q, {...dash, for (final g in q) if (g.name.toLowerCase().endsWith('.dash') && g.size < 200000) g.name: _bytes(g)}, name: _base(f.name));
      if (r != null) return r;
    } catch (_) {}
  }
  // Didi Monitor: รายการหน้าปัด .json และ / หรือตัววาดใน .apk / .html
  final faces = <int, DashFace>{};
  for (final f in fs) {
    if (!low(f).endsWith('.json') || f.size > 4 << 20) continue;
    final b = _bytes(f);
    for (final x in b == null ? const <DashFace>[] : dashPresets(b) ?? const <DashFace>[]) {
      faces[x.no] = x;
    }
  }
  final eng = _engineIn(a);
  if (faces.isNotEmpty || eng != null) return _dash([for (final k in faces.keys.toList()..sort()) faces[k]!], eng);
  if (fs.any((f) => low(f).endsWith('.apk'))) throw 'ไฟล์นี้เป็นแอป ไม่ใช่สกิน — ถ้าเป็น Didi Monitor ให้นำเข้าที่ โหมดเซอร์วิส → รถ 3D';
  final pics = <(String, Uint8List)>[];
  var all = 0;
  for (final f in fs) {
    if (!RegExp(r'\.(png|jpe?g|webp|gif)$').hasMatch(low(f)) || pics.length >= _maxPics) continue;
    if (all + f.size > _maxAll) break;
    final b = _bytes(f);
    if (b == null || pictureExt(b) == null) continue;
    all += b.length;
    pics.add((_base(f.name), b));
  }
  if (pics.isNotEmpty) {
    pics.sort((x, y) => x.$1.toLowerCase().compareTo(y.$1.toLowerCase()));
    return SkinProbe(SkinFile.pictures, pics: pics);
  }
  if (fs.any((f) => low(f).endsWith('.html') || low(f).endsWith('.htm'))) throw 'ในไฟล์มีแต่หน้าเว็บ (.html) ใส่ค่ารถเข้าไปไม่ได้ — แคปหน้าจอเป็นรูป แล้วนำเข้ารูปแทน';
  throw 'ในไฟล์นี้ไม่มีสกินหรือรูปภาพ';
}

SkinProbe _dash(List<DashFace> l, String? engine) {
  if (l.isNotEmpty || engine == null) return SkinProbe(SkinFile.dash, faces: l, engine: engine);
  final n = dashEngineNames(engine);
  return SkinProbe(SkinFile.dash, faces: [for (var i = 1; i < n.length; i++) DashFace(i, n[i])], engine: engine);
}

/// ตัววาดหน้าปัด Didi ใน .html หรือ .apk ที่ซ้อนอยู่ (เลือกไฟล์เล็กก่อน เร็วกว่า)
String? _engineIn(Archive a, [int depth = 0]) {
  final l = [
    for (final f in a.files)
      if (f.isFile && f.size <= 200 << 20 && RegExp(depth == 0 ? r'\.(html?|apk)$' : r'\.html?$').hasMatch(f.name.toLowerCase())) f
  ]..sort((x, y) => x.size.compareTo(y.size));
  for (final f in l) {
    final b = _bytes(f);
    if (b == null) continue;
    try {
      final e = f.name.toLowerCase().endsWith('.apk') ? _engineIn(ZipDecoder().decodeBytes(b), depth + 1) : dashEngine(b);
      if (e != null) return e;
    } catch (_) {}
  }
  return null;
}

SkinProbe? _ownOrTorque(Uint8List raw, List<ArchiveFile> fs, Map<String, Uint8List?> dash, {String name = ''}) {
  for (final f in fs) {
    if (f.name != 'skin.json' && !f.name.endsWith('/skin.json')) continue;
    try {
      final j = jsonDecode(utf8.decode(_bytes(f)!));
      if (j is Map && j['format'] == 'didissnap-skin') return SkinProbe(SkinFile.own, zip: raw);
    } catch (_) {}
  }
  // ธีม Torque Pro: ต้องมีรูปหน้าปัด
  for (final f in fs) {
    if (f.name.split('/').last != 'dial_background.png') continue;
    final pre = f.name.substring(0, f.name.length - 'dial_background.png'.length);
    final m = {for (final g in fs) if (g.name.startsWith(pre) && !g.name.substring(pre.length).contains('/')) g.name.substring(pre.length): g};
    final r = _torque(m, dash, name);
    if (r != null) return r;
  }
  return null;
}

// ====================================================================== ธีม Torque Pro
Map<String, String> javaProps(String t) {
  final m = <String, String>{};
  for (final l in t.split(RegExp(r'\r?\n'))) {
    final s = l.trimLeft();
    final i = s.indexOf('=');
    if (s.isEmpty || s.startsWith('#') || s.startsWith('!') || i <= 0) continue;
    m[s.substring(0, i).trim()] = s.substring(i + 1).trim().replaceAllMapped(RegExp(r'\\u([0-9a-fA-F]{4})'), (x) => String.fromCharCode(int.parse(x[1]!, radix: 16)));
  }
  return m;
}

const _torquePid = {4: 'load', 5: 'ect', 11: 'map', 12: 'rpm', 13: 'speed', 14: 'timing', 15: 'iat', 16: 'maf', 17: 'tps', 47: 'fuel', 66: 'volt', 92: 'oil'};
const _dialDefault = ['map', 'ect', 'iat', 'rpm', 'tps', 'volt'];

/// ค่าในไฟล์จัดหน้า .dash (ถ้ามี) → ช่อง (ค่า, ชื่อ, หน่วย, ต่ำ, สูง)
List<SkinEl> _dashDials(Map<String, Uint8List?> dash) {
  if (dash.isEmpty) return const [];
  int score(String n) {
    final l = n.toLowerCase();
    return (l.contains('needle') ? 4 : 0) + (l.contains('1280x720') ? 0 : 2) + (l.contains('obd') ? 0 : 1);
  }

  final names = dash.keys.toList()..sort((a, b) => score(a) != score(b) ? score(a) - score(b) : a.compareTo(b));
  for (final n in names) {
    final b = dash[n];
    if (b == null) continue;
    final p = javaProps(utf8.decode(b, allowMalformed: true));
    final l = <(double, double, SkinEl)>[];
    for (var i = 0; i < 24 && p.containsKey('class$i'); i++) {
      final m = _torquePid[int.tryParse(p['pid$i'] ?? '') ?? -1];
      if (m == null) continue;
      final k = double.tryParse(p['scale$i'] ?? '') ?? 1, lo = double.tryParse(p['min$i'] ?? ''), hi = double.tryParse(p['max$i'] ?? '');
      l.add((double.tryParse(p['x$i'] ?? '') ?? 0, double.tryParse(p['y$i'] ?? '') ?? 0, {
        'm': m,
        if ((p['label$i'] ?? '').isNotEmpty) 'name': p['label$i'],
        if (lo != null && hi != null && hi > lo) ...{'lo': lo * k, 'hi': hi * k},
      }));
    }
    if (l.length < 2) continue;
    // บน → ล่าง · ซ้าย → ขวา (แถวเดียวกันถ้าห่างไม่เกิน 60)
    l.sort((a, b) => (a.$2 - b.$2).abs() > 60 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1));
    return [for (final e in l.take(8)) e.$3];
  }
  return const [];
}

String? _hex(String? s) => s != null && RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(s) ? s : null;

SkinProbe? _torque(Map<String, ArchiveFile> m, Map<String, Uint8List?> dash, String name) {
  final face = _bytes(m['dial_background.png']!);
  if (face == null || pictureExt(face) == null) return null;
  final raw = m['properties.txt'] == null ? '' : utf8.decode(_bytes(m['properties.txt']!) ?? Uint8List(0), allowMalformed: true);
  final p = javaProps(raw);
  // ชื่อธีม = บรรทัดหมายเหตุแรก (ก่อน |) ถ้าสั้นพอ
  final c0 = RegExp(r'^#\s*([^|\r\n]{2,40}?)\s*(\||$)', multiLine: true).firstMatch(raw)?.group(1);
  final title = c0 != null && !c0.contains('=') && !RegExp(r'\d{4}').hasMatch(c0) ? c0 : (name.isEmpty ? 'Torque theme' : name);
  final files = <String, Uint8List>{'dial.${pictureExt(face)}': face};
  String? put(String src, String dst) {
    final f = m[src];
    final b = f == null ? null : _bytes(f);
    if (b == null) return null;
    final e = pictureExt(b);
    if (!src.endsWith('.ttf') && e == null) return null;
    final n = src.endsWith('.ttf') ? dst : '$dst.$e';
    files[n] = b;
    return n;
  }

  final bg = put('background.jpg', 'bg') ?? put('background.png', 'bg');
  final needle = put('needle.png', 'needle');
  // needle.png บางธีมเป็นแค่หัวชี้ที่ขอบ (ใช้คู่กับแถบโค้ง) → วาดเป็นแถบโค้งแทนเข็ม
  var arc = false;
  if (needle != null) {
    try {
      final i = im.decodeImage(files[needle]!)!;
      var a = i.height, b = -1;
      for (var y = 0; y < i.height; y++) {
        for (var x = 0; x < i.width; x += math.max(1, i.width ~/ 24)) {
          if (i.getPixel(x, y).a > 40) {
            a = math.min(a, y);
            b = y;
            break;
          }
        }
      }
      arc = b - a < i.height * .3;
    } catch (_) {}
  }
  final fonts = <Map<String, dynamic>>[
    if (put('font.ttf', 'font.ttf') != null) {'family': 'TqFont', 'file': 'font.ttf'},
    if (put('valueFont.ttf', 'value.ttf') != null) {'family': 'TqValue', 'file': 'value.ttf'},
  ];
  final f = files.containsKey('font.ttf') ? 'TqFont' : 'Rajdhani', vf = files.containsKey('value.ttf') ? 'TqValue' : f;
  final col = _hex(p['displayTextTitleColour']) ?? '#FFFFFF';
  // Torque นับมุมจากล่างสุด: เริ่ม 45 = −135° · จบ 45 = +135° (0 = 12 นาฬิกา)
  final a0 = -180 + (double.tryParse(p['globalDialStartAngle'] ?? '') ?? 45).clamp(0.0, 170.0);
  final a1 = 180 - (double.tryParse(p['globalDialStopAngle'] ?? '') ?? 45).clamp(0.0, 170.0);
  var dials = _dashDials(dash);
  if (dials.isEmpty) dials = [for (final k in _dialDefault) {'m': k}];
  final n = dials.length, cols = n <= 3 ? n : (n + 1) ~/ 2, rows = n <= 3 ? 1 : 2;
  final cw = 1280 / cols, ch = 720 / rows, sz = math.min(cw, ch) * .965;
  final edit = <SkinEl>[
    for (var i = 0; i < n; i++)
      {
        'k': 'tq', ...dials[i],
        'x': _r(cw * (i % cols) + (cw - sz) / 2), 'y': _r(ch * (i ~/ cols) + (ch - sz) / 2), 'w': _r(sz), 'h': _r(sz),
        'face': files.keys.first, 'style': arc ? 'arc' : 'needle', if (needle != null && !arc) 'img': needle,
        'ticks': p['globalHideTicks'] != 'true', 'a0': a0, 'a1': a1, 'font': f, 'vfont': vf,
        'c': col, 'vc': _hex(p['displayTextValueColour']) ?? col, 'tc': _hex(p['displayTickColour']) ?? col, 'nc': _hex(p['dialNeedleColour']) ?? '#FF3246',
      },
  ];
  return SkinProbe(SkinFile.torque, files: files, json: buildSkin(name: title, w: 1280, h: 720, bg: bg, fonts: fonts, edit: edit));
}
