import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../settings.dart';
import '../platform_info.dart' show kLauncher;
import 'app_log.dart';
import 'dash20.dart';
import 'skin_build.dart';

/// ======================================================================
///  สกินหน้าปัด (ออกแบบเองในเว็บ Didissnap Skin Designer → ไฟล์ .zip → นำเข้าในแอป)
///  ไฟล์ zip: skin.json + รูป / ฟอนต์ที่อ้างถึง (พาธสัมพัทธ์ในไฟล์ zip)
///  พิกัดทั้งหมดเป็นพิกเซลบนจอ 1280 x 720 (แอปย่อ/ขยายให้พอดีจอจริง)
///  มุม: องศา, 0 = 12 นาฬิกา, ตามเข็ม = บวก
/// ======================================================================

/// ค่าที่ผูกกับตัวเลข / แถบ / เข็ม / ไฟได้: key -> (ชื่อ, หน่วย, ทศนิยม, ต่ำสุด, สูงสุด)
const Map<String, (String, String, int, double, double)> kSkinMetrics = {
  'rpm': ('RPM', 'rpm', 0, 0, 8000),
  'speed': ('SPEED', 'km/h', 0, 0, 200),
  'gear': ('GEAR', '', 0, 0, 6),
  'ect': ('COOLANT', '°C', 0, 40, 130),
  'iat': ('IAT', '°C', 0, -10, 80),
  'volt': ('BATT', 'V', 1, 11, 15),
  'load': ('LOAD', '%', 0, 0, 100),
  'tps': ('TPS', '%', 0, 0, 100),
  'map': ('MAP', 'kPa', 0, 20, 250),
  'boost': ('BOOST', 'bar', 2, -1, 1.5),
  'maf': ('MAF', 'g/s', 1, 0, 120),
  'fuel': ('FUEL', '%', 0, 0, 100),
  'afr': ('AFR', '', 1, 10, 20),
  'cvt': ('CVT TEMP', '°C', 0, 30, 120),
  'cvtratio': ('CVT RATIO', '', 2, 0.4, 2.6),
  'oil': ('OIL TEMP', '°C', 0, 40, 140),
  'timing': ('TIMING', '°', 0, -10, 50),
  'fuelnow': ('FUEL NOW', 'km/L', 1, 0, 40),
  'fuelavg': ('FUEL AVG', 'km/L', 1, 0, 30),
  'fuellph': ('FUEL L/H', 'L/h', 1, 0, 20),
  'trip': ('TRIP', 'km', 1, 0, 999),
  'cust1': ('CUSTOM 1', '', 1, 0, 100),
  'cust2': ('CUSTOM 2', '', 1, 0, 100),
  'cust3': ('CUSTOM 3', '', 1, 0, 100),
  'cust4': ('CUSTOM 4', '', 1, 0, 100),
};

/// ฟอนต์ที่มีในแอปอยู่แล้ว (ชื่อ family ในไฟล์สกิน)
const List<String> kSkinBuiltinFonts = [
  'RussoOne', 'Orbitron', 'Audiowide', 'BebasNeue', 'Teko', 'BlackOpsOne', 'Bungee', 'Michroma', 'DSEG7',
  'ShareTechMono', 'Rajdhani', 'Kanit',
];

/// ฟอนต์ปรับน้ำหนักได้ (variable) → ใส่ wght ให้หนา
const Set<String> kSkinVarFonts = {'Orbitron', 'Teko'};

class SkinData {
  SkinData(this.id, this.dir, this.json, this.fonts);
  final String id, dir;
  final Map<String, dynamic> json;

  /// ชื่อฟอนต์ในไฟล์ -> family ที่ลงทะเบียนในแอป
  final Map<String, String> fonts;

  String get name => (json['name'] as String?) ?? id;
  double get w => (json['w'] as num?)?.toDouble() ?? 1280;
  double get h => (json['h'] as num?)?.toDouble() ?? 720;
  List<Map<String, dynamic>> get items =>
      ((json['items'] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();

  /// ช่องที่กดค้างเปลี่ยนค่าได้ (ไม่มี = สกินแบบเดิม ค่าตายตัว)
  List<Map<String, dynamic>> get slots =>
      ((json['slots'] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();

  /// พาธไฟล์ในสกิน (กันพาธหลุดออกนอกโฟลเดอร์)
  String? file(String? rel) {
    if (rel == null || rel.isEmpty || rel.contains('..')) return null;
    final f = File('$dir/$rel');
    return f.existsSync() ? f.path : null;
  }

  String? family(String? f) {
    if (f == null || f.isEmpty) return null;
    return fonts[f] ?? (kSkinBuiltinFonts.contains(f) ? f : null);
  }
}

/// ผลการนำเข้า
class SkinImport {
  const SkinImport({this.id = '', this.name = '', this.torque = false, this.pics = const [], this.faces = const [], this.names = const []});
  final String id, name;
  final bool torque;
  final List<(String, Uint8List)> pics;

  /// หน้าปัดชุด Didi ในไฟล์ · [names] = แบบที่ตัววาดในเครื่องมี (ว่าง = ยังไม่มีตัววาด)
  final List<DashFace> faces;
  final List<String> names;
}

class SkinStore {
  static final Map<String, Future<SkinData>> _cache = {};
  static int _serial = 0;

  static Future<Directory> root() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/skins');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  /// รหัสโฟลเดอร์ที่ยังไม่มีใครใช้ (รูปชื่อซ้ำกันต้องไม่ทับสกินเดิม)
  static Future<String> _freeId(String name) async {
    final base = _slug(name), r = (await root()).path;
    var id = base;
    for (var i = 2; Directory('$r/$id').existsSync(); i++) {
      id = '$base-$i';
    }
    return id;
  }

  static String _slug(String s) {
    final t = s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    return t.isEmpty ? 'skin${DateTime.now().millisecondsSinceEpoch % 100000}' : (t.length > 24 ? t.substring(0, 24) : t);
  }

  /// นำเข้าไฟล์อะไรก็ได้: สกินของแอป (.zip มี skin.json) · ธีม Torque Pro (แปลงให้) · รูปภาพ / zip รูปภาพ · หน้าปัดชุด Didi
  ///  ลงให้เลย = มี id · เป็นรูป / หน้าปัดหลายแบบ = คืนรายการให้ผู้ใช้เลือก แล้วเรียก [fromPicture] / [addFace]
  static Future<SkinImport> importAny(String path, AppSettings s) async {
    final p = await _probe(await File(path).readAsBytes(), path.split(RegExp(r'[/\\]')).last);
    switch (p.kind) {
      case SkinFile.pictures:
        return SkinImport(pics: p.pics);
      case SkinFile.dash:
        if (!kLauncher) throw 'หน้าปัดชุดนี้ใช้ได้ในแอป Didi Launcher เท่านั้น';
        if (p.engine != null) await _putEngine(p.engine!);
        var names = await dashFaces();
        // เคยนำเข้าหน้ารถ 3D รุ่นที่มีหน้าปัดชุดนี้ไว้แล้ว → ใช้ตัววาดจากไฟล์นั้น
        if (names.isEmpty && s.drivePack.isNotEmpty && File(s.drivePack).existsSync()) {
          final e = await _engineOf(s.drivePack);
          if (e != null) await _putEngine(e);
          names = await dashFaces();
        }
        return SkinImport(faces: p.faces, names: names);
      case SkinFile.own:
        final (id, name) = await _extract(p.zip!);
        _cache.remove(id);
        s.addSkin(id, name);
        return SkinImport(id: id, name: name);
      case SkinFile.torque:
        final name = '${p.json!['name']}';
        // นำเข้าซ้ำ = ทับของเดิม · แต่ห้ามทับสกินอื่นที่ชื่อบังเอิญเหมือนกัน (เช่น หน้าเกจที่มากับแอป)
        final id = s.skinEditable(_slug(name)) ? _slug(name) : await _freeId(name);
        await _write(id, p.json!, p.files);
        _clearPicks(s, id);
        s.addSkin(id, name, edit: true);
        AppLog.i('นำเข้าธีม Torque "$name"');
        return SkinImport(id: id, name: name, torque: true);
    }
  }

  // ---------- หน้าปัดชุด Didi (ตัววาดอยู่ในไฟล์ของผู้ใช้) ----------
  static Future<File> _engineFile() async => File('${(await getApplicationDocumentsDirectory()).path}/dash20.html');

  static bool _engineOk = false;
  static void forgetEngine() => _engineOk = false;

  /// ไฟล์ตัววาด · null = ยังไม่มีในเครื่องนี้
  static Future<File?> dashEngineFile() async {
    final f = await _engineFile();
    if (!f.existsSync()) return null;
    if (!_engineOk) {
      final h = await f.readAsString(), n = dashFix(h);
      if (n != h) {
        final t = File('${f.path}.tmp');
        await t.writeAsString(n, flush: true);
        await t.rename(f.path);
      }
      _engineOk = true;
    }
    return f;
  }

  /// ชื่อหน้าปัดที่ตัววาดในเครื่องมี (ดัชนี = เลขแบบ)
  static Future<List<String>> dashFaces() async {
    final f = await dashEngineFile();
    if (f == null) return const [];
    final h = await f.openRead(0, 4096).expand((b) => b).toList();
    return dashEngineNames(utf8.decode(h, allowMalformed: true).split('\n').first);
  }

  static Future<void> _putEngine(String html) async {
    // มีรุ่นที่แบบเยอะกว่าอยู่แล้ว = ไม่ถอยกลับ
    if (dashEngineNames(html.split('\n').first).length < (await dashFaces()).length) return;
    final f = await _engineFile(), t = File('${f.path}.tmp');
    await t.writeAsString(html, flush: true);
    await t.rename(f.path);
  }

  static Future<String?> _engineOf(String path) => Isolate.run(() => dashEngine(File(path).readAsBytesSync()));

  /// เพิ่มหน้าปัด Didi 1 แบบเป็นหน้าเกจ
  static Future<String> addFace(DashFace f, AppSettings s) async {
    await _write(f.id, {'format': 'didissnap-skin', 'version': 1, 'name': f.title, 'kind': 'dash20', 'face': f.no, 'face20': f.slots}, const {});
    s.addSkin(f.id, f.title);
    return f.id;
  }

  // แยกเป็นฟังก์ชันของตัวเอง: closure ที่ส่งเข้า Isolate ต้องไม่พก AppSettings ไปด้วย
  static Future<SkinProbe> _probe(Uint8List b, String name) => Isolate.run(() => probeSkin(b, name));

  static Future<void> _write(String id, Map<String, dynamic> json, Map<String, Uint8List> files) async {
    final dir = Directory('${(await root()).path}/$id');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    files.forEach((k, v) => File('${dir.path}/$k').writeAsBytesSync(v));
    File('${dir.path}/skin.json').writeAsStringSync(jsonEncode(json));
    _cache.remove(id);
  }

  /// ลืมค่าที่เคยกดค้างเปลี่ยนไว้ (ลำดับช่องเปลี่ยนไปแล้ว)
  static void _clearPicks(AppSettings s, String id) {
    for (var i = 0; i < 40; i++) {
      if (s.pageSlot('skin:$id', i).isNotEmpty) s.setPageSlot('skin:$id', i, '');
    }
  }

  /// รูปภาพ → สกินเปล่าที่มีรูปเป็นพื้นหลัง (วางเกจเองในหน้าจัดวาง) · คืน id
  static Future<String> fromPicture(String name, Uint8List bytes, AppSettings s) async {
    final ext = pictureExt(bytes);
    if (ext == null) throw 'ไฟล์นี้ไม่ใช่รูปภาพ';
    int w, h;
    try {
      // อ่านผ่านตัวถอดรูปจริง (รูปถ่ายที่หมุนด้วย EXIF ได้สัดส่วนถูก)
      final c = await ui.instantiateImageCodec(bytes, targetWidth: 640);
      final f = await c.getNextFrame();
      w = f.image.width;
      h = f.image.height;
      f.image.dispose();
      c.dispose();
    } catch (_) {
      throw 'เปิดรูปนี้ไม่ได้';
    }
    final n = name.trim().isEmpty ? 'รูปของฉัน' : name.trim();
    final id = await _freeId(n);
    final j = buildSkin(name: n, w: 1280, h: (1280 * h / math.max(1, w)).clamp(300, 2600).roundToDouble(), bg: 'bg.$ext', edit: const []);
    if (ext != 'gif') j['bgW'] = 1920;
    await _write(id, j, {'bg.$ext': bytes});
    s.addSkin(id, n, edit: true);
    AppLog.i('สร้างสกินจากรูป "$n" ${w}x$h');
    return id;
  }

  /// บันทึกจากหน้าจัดวาง
  static Future<void> saveEdit(String id, Map<String, dynamic> json, AppSettings s) async {
    final f = File('${(await root()).path}/$id/skin.json'), t = File('${f.path}.tmp');
    await t.writeAsString(jsonEncode(json), flush: true);
    await t.rename(f.path);
    _cache.remove(id);
    _clearPicks(s, id);
    s.addSkin(id, '${json['name']}', edit: true);
  }

  // ---------- หน้าเกจที่มากับแอป (Didi Launcher) ----------
  /// id ต้องตรงกับชื่อใน skin.json (ดู _slug) และชื่อไฟล์ assets/skins/<id>.zip
  static const builtin = ['didislivedata', 'didislivedata-white'];

  /// เพิ่มเลขนี้เมื่อแก้ไฟล์ใน assets/skins (แอปจะลงทับให้เอง)
  static const builtinRev = 1;

  static Future<(String, String)> _extractBuiltin(String id) async {
    final b = await rootBundle.load('assets/skins/$id.zip');
    return _extract(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
  }

  /// ลงหน้าเกจที่มากับแอป: ครั้งแรก = ลงทุกตัว · แอปรุ่นใหม่แก้ไฟล์ = ทับเฉพาะตัวที่ยังใช้อยู่ (ลบไปแล้วไม่ใส่กลับ)
  ///  [restore] = ผู้ใช้กดขอคืน → ลงทุกตัว · คืนจำนวนที่ลง
  static Future<int> installBuiltin(AppSettings s, {bool restore = false}) async {
    final was = s.builtinSkinRev;
    if (!restore && was >= builtinRev) return 0;
    var n = 0;
    for (final id in builtin) {
      final have = s.skins.any((e) => e.$1 == id);
      if (!restore && was > 0 && !have) continue;
      try {
        final (_, name) = await _extractBuiltin(id);
        _cache.remove(id);
        // มีอยู่แล้ว: เปลี่ยนแค่ไฟล์ — ไม่ยุ่งกับหน้าที่ผู้ใช้ซ่อนไว้
        have && !restore ? s.skinChanged() : s.addSkin(id, name);
        n++;
      } catch (e, st) {
        AppLog.e('หน้าเกจที่มากับแอป $id', e, st);
        return n; // ลองใหม่ตอนเปิดแอปครั้งหน้า
      }
    }
    s.builtinSkinRev = builtinRev;
    return n;
  }

  /// แตกไฟล์สกินลงเครื่อง → (id, ชื่อ) · ผู้เรียกล้าง _cache เอง (ห้ามล้างในนี้: _load เรียกอยู่ระหว่างโหลด)
  static Future<(String, String)> _extract(Uint8List bytes) async {
    final Archive a;
    try {
      a = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw 'ไม่ใช่ไฟล์ .zip';
    }
    ArchiveFile? sj;
    for (final f in a.files) {
      if (f.isFile && (f.name == 'skin.json' || f.name.endsWith('/skin.json'))) {
        sj = f;
        break;
      }
    }
    if (sj == null) throw 'ไม่มี skin.json ในไฟล์';
    final prefix = sj.name.substring(0, sj.name.length - 'skin.json'.length);
    final Map<String, dynamic> j;
    try {
      j = (jsonDecode(utf8.decode(sj.content as List<int>)) as Map).cast<String, dynamic>();
    } catch (_) {
      throw 'skin.json อ่านไม่ได้';
    }
    if (j['format'] != 'didissnap-skin') throw 'ไฟล์นี้ไม่ใช่สกินของ Didissnap';
    final name = ((j['name'] as String?) ?? '').trim().isEmpty ? 'My skin' : (j['name'] as String).trim();
    final id = _slug(name);
    final dir = Directory('${(await root()).path}/$id');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    var n = 0;
    for (final f in a.files) {
      if (!f.isFile || !f.name.startsWith(prefix)) continue;
      final rel = f.name.substring(prefix.length);
      if (rel.isEmpty || rel.contains('..') || rel.startsWith('/')) continue;
      final out = File('${dir.path}/$rel');
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(f.content as List<int>);
      n++;
    }
    AppLog.i('นำเข้าสกิน "$name" ($n ไฟล์)');
    return (id, name);
  }

  static Future<void> delete(String id, AppSettings s) async {
    final dir = Directory('${(await root()).path}/$id');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    _cache.remove(id);
    s.removeSkin(id);
  }

  /// ลืมที่โหลดไว้ (ไฟล์เปลี่ยน / ทดสอบ)
  static void forget(String id) => _cache.remove(id);

  static Future<SkinData> load(String id) => _cache.putIfAbsent(id, () => _load(id));

  static Future<SkinData> _load(String id) async {
    final dir = '${(await root()).path}/$id';
    final f = File('$dir/skin.json');
    // กู้คืนการตั้งค่าในเครื่องใหม่: รายการสกินมา แต่ไฟล์ไม่มา → ตัวที่มากับแอปแตกไฟล์ให้ใหม่ได้เลย
    if (!f.existsSync() && builtin.contains(id)) await _extractBuiltin(id);
    if (!f.existsSync()) throw 'ไม่พบไฟล์สกิน (ลองนำเข้าใหม่)';
    final j = (jsonDecode(await f.readAsString()) as Map).cast<String, dynamic>();
    // ฟอนต์ของสกินเอง: ลงทะเบียนชื่อใหม่ทุกครั้ง (นำเข้าทับแล้วได้ฟอนต์ใหม่)
    final fonts = <String, String>{};
    final fl = j['fonts'];
    if (fl is List) {
      final serial = ++_serial;
      for (final e in fl.whereType<Map>()) {
        final fam = e['family'] as String?, file = e['file'] as String?;
        if (fam == null || file == null || file.contains('..')) continue;
        final ff = File('$dir/$file');
        if (!ff.existsSync()) continue;
        final reg = 'sk${serial}_${id}_$fam';
        try {
          final b = await ff.readAsBytes();
          final loader = FontLoader(reg)..addFont(Future.value(ByteData.view(Uint8List.fromList(b).buffer)));
          await loader.load();
          fonts[fam] = reg;
        } catch (e) {
          AppLog.e('โหลดฟอนต์สกิน $fam ไม่ได้', e);
        }
      }
    }
    return SkinData(id, dir, j, fonts);
  }
}
