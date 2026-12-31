// skin_edit.dart — หน้าจัดวางเกจบนรูป (สกินที่มาจากรูปภาพ / ธีม Torque) + ตัวเลือกรูปตอนนำเข้า
//  แก้รายการ "edit" ใน skin.json แล้ววาดด้วยหน้าสกินตัวจริง → เห็นยังไงใช้ได้อย่างนั้น
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;

import '../data/dash20.dart';
import '../data/hub.dart';
import '../data/native.dart';
import '../data/services.dart';
import '../data/skin.dart';
import '../data/skin_build.dart';
import '../i18n.dart';
import '../settings.dart';
import 'skin_page.dart';
import 'ui_theme.dart';

/// นำเข้าสกิน: เลือกไฟล์ → ลงให้ / เลือกรูป → เปิดหน้าจัดวาง · คืนข้อความผลลัพธ์ (null = ยกเลิก)
Future<String?> importSkinFlow(BuildContext context, DataHub hub, {bool gallery = false}) async {
  final s = hub.settings, nav = Navigator.of(context);
  final path = gallery ? await Native.pickImageFile() : await Native.pickFile();
  if (path == null) return null;
  try {
    final r = await SkinStore.importAny(path, s);
    if (r.faces.isNotEmpty) return await _faces(nav, s, r);
    if (r.pics.isEmpty) {
      return r.torque ? 'แปลงธีม Torque "${r.name}" แล้ว — ปัดไปหน้าสุดท้ายเพื่อดู · แก้การจัดวางได้จากปุ่มดินสอ' : 'นำเข้า "${r.name}" แล้ว — ปัดไปหน้าสุดท้ายเพื่อดู';
    }
    if (!nav.mounted) return null;
    var pick = [0];
    if (r.pics.length > 1) {
      final x = await nav.push<List<int>>(MaterialPageRoute(builder: (_) => SkinPicturePicker(pics: r.pics)));
      if (x == null || x.isEmpty) return null;
      pick = x;
    }
    final ids = <String>[];
    for (final i in pick) {
      ids.add(await SkinStore.fromPicture(r.pics[i].$1, r.pics[i].$2, s));
    }
    if (nav.mounted) await nav.push<void>(MaterialPageRoute(builder: (_) => SkinEditPage(id: ids.first, hub: hub)));
    return ids.length > 1 ? 'เพิ่มแล้ว ${ids.length} หน้า — หน้าที่เหลือกดปุ่มดินสอเพื่อวางเกจ' : null;
  } catch (e) {
    return e is String ? e : 'นำเข้าไม่ได้: $e';
  }
}

/// หน้าปัดชุด Didi: ยังไม่มีตัววาด = ขอไฟล์ Didi Monitor ก่อน → เลือกแบบ → เพิ่มเป็นหน้าเกจ
Future<String?> _faces(NavigatorState nav, AppSettings s, SkinImport r) async {
  var names = r.names;
  if (names.isEmpty) {
    if (!nav.mounted) return null;
    final ok = await showDialog<bool>(
      context: nav.context,
      builder: (ctx) => AlertDialog(
        title: const Text('ต้องใช้ตัววาดหน้าปัดด้วย'),
        content: const Text('ไฟล์ .json นี้บอกแค่ว่าใช้แบบไหน ช่องไหนเป็นค่าอะไร\nเลือกไฟล์ Didi Monitor รุ่น 1.12 ขึ้นไป (.apk หรือ .zip) อีก 1 ไฟล์ — ทำครั้งเดียว ครั้งหน้าไม่ต้องเลือกแล้ว'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('เลือกไฟล์')),
        ],
      ),
    );
    if (ok != true) return null;
    final p = await Native.pickFile();
    if (p == null) return null;
    names = (await SkinStore.importAny(p, s)).names;
    if (names.isEmpty) return 'ไฟล์นี้ไม่มีตัววาดหน้าปัด — ใช้ Didi Monitor รุ่น 1.12 ขึ้นไป';
  }
  final can = [for (final f in r.faces) if (f.no < names.length) f], no = [for (final f in r.faces) if (f.no >= names.length) f];
  final miss = no.isEmpty ? '' : 'แบบที่ ${no.map((f) => f.no).join(', ')} ยังใช้ไม่ได้ ต้องนำเข้า Didi Monitor รุ่นใหม่กว่านี้';
  if (can.isEmpty) return miss;
  var pick = can;
  if (can.length > 1) {
    if (!nav.mounted) return null;
    final x = await nav.push<List<DashFace>>(MaterialPageRoute(builder: (_) => DashFacePicker(faces: can, have: {for (final e in s.skins) e.$1}, note: miss)));
    if (x == null || x.isEmpty) return null;
    pick = x;
  }
  for (final f in pick) {
    await SkinStore.addFace(f, s);
  }
  return 'เพิ่มแล้ว ${pick.length} หน้า — ปัดไปหน้าท้าย ๆ เพื่อดู';
}

/// เลือกหน้าปัดชุด Didi ที่จะใช้
class DashFacePicker extends StatefulWidget {
  const DashFacePicker({super.key, required this.faces, required this.have, this.note = ''});
  final List<DashFace> faces;
  final Set<String> have;
  final String note;
  @override
  State<DashFacePicker> createState() => _DashFacePickerState();
}

class _DashFacePickerState extends State<DashFacePicker> {
  final _on = <int>{};
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('เลือกหน้าปัด (${widget.faces.length})'), actions: [
          TextButton(
              onPressed: () => setState(() => _on.length == widget.faces.length ? _on.clear() : _on.addAll([for (final f in widget.faces) f.no])),
              child: Text(_on.length == widget.faces.length ? 'ไม่เลือก' : 'เลือกทั้งหมด')),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 8),
            child: FilledButton(
                onPressed: _on.isEmpty ? null : () => Navigator.pop(context, [for (final f in widget.faces) if (_on.contains(f.no)) f]), child: Text('ใช้ ${_on.length} แบบ')),
          ),
        ]),
        body: ListView(padding: const EdgeInsets.all(14), children: [
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final f in widget.faces)
              FilterChip(
                label: Text(widget.have.contains(f.id) ? '${f.title} · มีแล้ว' : f.title, style: const TextStyle(fontSize: 16)),
                selected: _on.contains(f.no),
                onSelected: (v) => setState(() => v ? _on.add(f.no) : _on.remove(f.no)),
              ),
          ]),
          if (widget.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: Text(widget.note, style: const TextStyle(color: Color(0xFFFFB347)))),
          const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text('แต่ละแบบกลายเป็นหน้าเกจ 1 หน้า ปัดไปมาได้ · กดค้างที่ช่องค่าเพื่อเปลี่ยนค่า · เลือกเฉพาะที่ใช้จริงจะปัดหาง่ายกว่า', style: TextStyle(color: Colors.white70, height: 1.4))),
        ]),
      );
}

/// zip มีหลายรูป → เลือกรูปที่จะทำเป็นหน้าเกจ
class SkinPicturePicker extends StatefulWidget {
  const SkinPicturePicker({super.key, required this.pics});
  final List<(String, Uint8List)> pics;
  @override
  State<SkinPicturePicker> createState() => _SkinPicturePickerState();
}

class _SkinPicturePickerState extends State<SkinPicturePicker> {
  final _on = <int>{};
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('เลือกรูปที่จะทำเป็นหน้าเกจ (${widget.pics.length})'), actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _on.isEmpty ? null : () => Navigator.pop(context, _on.toList()..sort()), child: Text('ใช้ ${_on.length} รูป')),
          ),
        ]),
        body: GridView.builder(
          padding: const EdgeInsets.all(12),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 280, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 1.5),
          itemCount: widget.pics.length,
          itemBuilder: (_, i) {
            final on = _on.contains(i);
            return InkWell(
              onTap: () => setState(() => on ? _on.remove(i) : _on.add(i)),
              child: Container(
                decoration: BoxDecoration(border: Border.all(color: on ? Ui.accent : Colors.white24, width: on ? 3 : 1), color: Colors.black),
                child: Column(children: [
                  Expanded(child: Image.memory(widget.pics[i].$2, cacheWidth: 360, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))),
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: Text(widget.pics[i].$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: on ? Ui.accent : Colors.white70)),
                  ),
                ]),
              ),
            );
          },
        ),
      );
}

const _colors = ['#FFFFFF', '#FFD21E', '#FF7A00', '#FF3246', '#3DDC84', '#22C8FF', '#B07CFF', '#FF5CC4', '#9AA3AD', '#000000'];
const _fonts = ['Rajdhani', 'Teko', 'BebasNeue', 'Orbitron', 'RussoOne', 'Audiowide', 'DSEG7', 'Kanit'];

class SkinEditPage extends StatefulWidget {
  const SkinEditPage({super.key, required this.id, required this.hub});
  final String id;
  final DataHub hub;
  @override
  State<SkinEditPage> createState() => _SkinEditPageState();
}

class _SkinEditPageState extends State<SkinEditPage> {
  AppSettings get s => widget.hub.settings;
  SkinData? _src, _view;
  String _err = '', _name = '';
  final List<SkinEl> _el = [];
  int _sel = -1;
  final List<String> _undo = [];
  String _saved = '';
  double _raw0x = 0, _raw0y = 0; // ตำแหน่งดิบระหว่างลาก (ก่อนดูดเข้าเส้น)
  double? _gx, _gy; // เส้นช่วยจัด
  ByteData? _px;
  int _pw = 0, _ph = 0;

  double get w => _src!.w;
  double get h => _src!.h;
  SkinEl? get _cur => _sel >= 0 && _sel < _el.length ? _el[_sel] : null;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      SkinStore.forget(widget.id);
      final d = await SkinStore.load(widget.id);
      if (!mounted) return;
      var slot = 0;
      for (final e in ((d.json['edit'] as List?) ?? const []).whereType<Map>()) {
        final x = (jsonDecode(jsonEncode(e)) as Map).cast<String, dynamic>();
        // เคยกดค้างเปลี่ยนค่าในหน้าเกจ → เอาค่านั้นมาใช้ต่อ
        if (skinElHasValue(x)) {
          final p = s.pageSlot('skin:${widget.id}', slot++);
          if (p.startsWith('m:') && p != x['m']) _setMetric(x, p);
        }
        _el.add(x);
      }
      _src = d;
      _name = d.name;
      _saved = jsonEncode([_name, _el]);
      _rebuild();
      await _sampler(d.file(d.json['bg'] as String?));
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    }
  }

  /// ย่อรูปพื้นหลังไว้ดูดสี (แผ่นปิดเลขเดิมในรูปให้กลืนกับพื้น)
  Future<void> _sampler(String? p) async {
    if (p == null) return;
    try {
      final c = await ui.instantiateImageCodec(await File(p).readAsBytes(), targetWidth: 320);
      final f = await c.getNextFrame();
      _pw = f.image.width;
      _ph = f.image.height;
      _px = await f.image.toByteData();
      f.image.dispose();
      c.dispose();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  /// สีรอบ ๆ กรอบ (ค่ากลางของ 12 จุด ทนต่อเส้น / ตัวหนังสือที่พาดผ่าน)
  String? _around(SkinEl e) {
    final px = _px;
    if (px == null || _pw == 0) return null;
    final x = _n(e, 'x'), y = _n(e, 'y'), ww = _n(e, 'w'), hh = _n(e, 'h');
    final c = [<int>[], <int>[], <int>[]];
    for (final (a, b) in const [(0.0, 0.0), (.25, 0.0), (.5, 0.0), (.75, 0.0), (1.0, 0.0), (0.0, .5), (1.0, .5), (0.0, 1.0), (.25, 1.0), (.5, 1.0), (.75, 1.0), (1.0, 1.0)]) {
      final i = ((x + ww * a) / w * _pw).round().clamp(0, _pw - 1), j = ((y + hh * b) / h * _ph).round().clamp(0, _ph - 1);
      for (var k = 0; k < 3; k++) {
        c[k].add(px.getUint8((j * _pw + i) * 4 + k));
      }
    }
    return '#${c.map((l) => (l..sort())[6].toRadixString(16).padLeft(2, '0')).join().toUpperCase()}';
  }

  static double _n(SkinEl e, String k, [double d = 0]) => (e[k] as num?)?.toDouble() ?? d;

  Map<String, dynamic> _json() => {
        ...buildSkin(
            name: _name, w: w, h: h, bg: _src!.json['bg'] as String?, bgColor: '${_src!.json['bgColor'] ?? '#000000'}',
            fonts: [for (final f in (_src!.json['fonts'] as List?) ?? const []) (f as Map).cast<String, dynamic>()], edit: _el),
        if (_src!.json['bgW'] != null) 'bgW': _src!.json['bgW'],
      };

  void _rebuild() => setState(() => _view = SkinData(widget.id, _src!.dir, _json(), _src!.fonts));

  void _mark() {
    final j = jsonEncode(_el);
    if (_undo.isEmpty || _undo.last != j) _undo.add(j);
    if (_undo.length > 60) _undo.removeAt(0);
  }

  void _change(void Function(SkinEl e) f) {
    final e = _cur;
    if (e == null) return;
    _mark();
    f(e);
    _rebuild();
  }

  void _back() {
    if (_undo.isEmpty) return;
    final l = jsonDecode(_undo.removeLast()) as List;
    _el
      ..clear()
      ..addAll(l.map((e) => (e as Map).cast<String, dynamic>()));
    if (_sel >= _el.length) _sel = -1;
    _rebuild();
  }

  void _add(String k) {
    final (_, _, ww, hh) = kSkinKinds.firstWhere((e) => e.$1 == k);
    _mark();
    // วางเยื้องกันทีละนิด ไม่ซ้อนทับชิ้นก่อน
    final off = (_el.length % 6) * 24.0;
    final used = {for (final e in _el) e['m']};
    final m = const ['rpm', 'speed', 'ect', 'volt', 'gear', 'map', 'tps', 'iat', 'afr', 'fuel'].firstWhere((x) => !used.contains(x), orElse: () => 'rpm');
    _el.add({
      'k': k, 'x': ((w - ww) / 2 + off).roundToDouble(), 'y': ((h - hh) / 2 + off).roundToDouble(), 'w': ww, 'h': math.min(hh, h),
      'c': '#FFFFFF',
      if (k == 'box') 'cover': '#000000' else if (k == 'text') ...{'txt': 'DIDIS', 'font': 'Kanit'} else 'm': k == 'num' ? m : (m == 'gear' ? 'rpm' : m),
    });
    _sel = _el.length - 1;
    _rebuild();
  }

  // ---------- ลาก / ย่อขยาย ----------
  void _dragStart(int i) {
    _sel = i;
    _mark();
    _raw0x = _n(_el[i], 'x');
    _raw0y = _n(_el[i], 'y');
  }

  void _drag(Offset d) {
    final e = _cur;
    if (e == null) return;
    _raw0x += d.dx;
    _raw0y += d.dy;
    final ww = _n(e, 'w'), hh = _n(e, 'h');
    (double, double?) snap(double v, double len, double full, String p, String q) {
      final t = <double>[0, full / 2, full];
      for (var i = 0; i < _el.length; i++) {
        if (i == _sel) continue;
        final a = _n(_el[i], p), b = _n(_el[i], q);
        t.addAll([a, a + b / 2, a + b]);
      }
      var best = 9.0, r = v.roundToDouble();
      double? g;
      for (final x in t) {
        for (final o in [0.0, len / 2, len]) {
          final dd = (v + o - x).abs();
          if (dd < best) {
            best = dd;
            r = x - o;
            g = x;
          }
        }
      }
      return (r, g);
    }

    final (x, gx) = snap(_raw0x, ww, w, 'x', 'w');
    final (y, gy) = snap(_raw0y, hh, h, 'y', 'h');
    // เหลือให้จับได้อย่างน้อย 30 px ในจอเสมอ
    e['x'] = x.clamp(30 - ww, w - 30);
    e['y'] = y.clamp(30 - hh, h - 30);
    _gx = gx;
    _gy = gy;
    _rebuild();
  }

  void _resize(Offset d) {
    final e = _cur;
    if (e == null) return;
    var ww = (_n(e, 'w') + d.dx).clamp(24.0, w * 1.5), hh = (_n(e, 'h') + d.dy).clamp(16.0, h * 1.5);
    if (_round(e)) ww = hh = math.max(60, (ww + hh) / 2);
    e['w'] = ww;
    e['h'] = hh;
    _rebuild();
  }

  static bool _round(SkinEl e) => const {'arc', 'dial', 'needle', 'tq'}.contains(e['k']);

  void _dragEnd() => setState(() => _gx = _gy = null);

  // ---------- ค่า ----------
  String _mName(String m) {
    if (!m.startsWith('m:')) return kSkinMetrics[m]?.$1 ?? m;
    for (final g in kGMetrics) {
      if (g.name == m.substring(2)) return gInfo(g, s).$1;
    }
    return m.substring(2);
  }

  static void _setMetric(SkinEl e, String m) {
    e['m'] = m;
    for (final k in const ['name', 'unitTxt', 'lo', 'hi', 'red', 'dec']) {
      e.remove(k);
    }
  }

  Future<void> _pickMetric() async {
    final e = _cur;
    if (e == null) return;
    final num = e['k'] == 'num', cur = '${e['m']}';
    final own = [for (final k in kSkinMetrics.keys) if (!k.startsWith('cust') && (num || k != 'gear')) k];
    // ค่าที่ซ้ำกับรายการหลัก (คนละชื่อ) ไม่ต้องโชว์อีก
    const dup = {'RPM', 'SPEED', 'ECT', 'IAT', 'VOLT', 'LOAD', 'TPS', 'MAP', 'BOOST', 'MAF', 'AFR', 'OIL', 'TIMING', 'CVT TEMP', 'CVT RATIO', 'FUEL L/h'};
    final more = [for (final g in kGMetrics) if (metricOn(g, s) && !dup.contains(g.name)) g];
    final r = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF15171A),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .85),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('ช่องนี้แสดง…', style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final k in own) ChoiceChip(label: Text(kSkinMetrics[k]!.$1), selected: cur == k, onSelected: (_) => Navigator.pop(ctx, k)),
                for (final g in more) ChoiceChip(label: Text(gInfo(g, s).$1), selected: cur == 'm:${g.name}', onSelected: (_) => Navigator.pop(ctx, 'm:${g.name}')),
              ]),
            ]),
          ),
        ),
      ),
    );
    if (r != null) _change((e) => _setMetric(e, r));
  }

  Future<String?> _ask(String title, String init, {bool number = false}) {
    final c = TextEditingController(text: init);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: number ? const TextInputType.numberWithOptions(signed: true, decimal: true) : null,
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('ตกลง')),
        ],
      ),
    );
  }

  /// ช่วงที่ใช้อยู่ (ยังไม่ได้ตั้งเอง = ช่วงของค่านั้น)
  (double, double) _range(SkinEl e) {
    final m = '${e['m']}', own = kSkinMetrics[m];
    var lo = own?.$4 ?? 0, hi = own?.$5 ?? 100;
    if (m.startsWith('m:')) {
      for (final g in kGMetrics) {
        if (g.name == m.substring(2)) (_, _, lo, hi) = gInfo(g, s);
      }
    }
    return (_n(e, 'lo', lo), _n(e, 'hi', hi));
  }

  Future<void> _setRange(bool low) async {
    final e = _cur;
    if (e == null) return;
    final (a, b) = _range(e);
    final t = await _ask(low ? 'ค่าต่ำสุด' : 'ค่าสูงสุด', _f(low ? a : b), number: true);
    final v = double.tryParse((t ?? '').trim().replaceAll(',', ''));
    if (v == null) return;
    if (low ? v >= b : v <= a) {
      _say('ค่าต่ำสุดต้องน้อยกว่าค่าสูงสุด');
      return;
    }
    _change((e) {
      e['lo'] = low ? v : a;
      e['hi'] = low ? b : v;
    });
  }

  static String _f(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  // ---------- บันทึก / ออก ----------
  bool get _dirty => _src != null && jsonEncode([_name, _el]) != _saved;

  Future<bool> _save() async {
    try {
      await SkinStore.saveEdit(widget.id, _json(), s);
      _saved = jsonEncode([_name, _el]);
      return true;
    } catch (e) {
      if (mounted) _say('บันทึกไม่ได้: $e');
      return false;
    }
  }

  Future<void> _leave() async {
    if (_dirty) {
      final r = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('บันทึกก่อนออกไหม?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ไม่บันทึก')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('บันทึก')),
          ],
        ),
      );
      if (r == null || (r && !await _save())) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  // ---------- หน้าจอ ----------
  Widget _canvas() => LayoutBuilder(builder: (_, box) {
        final k = math.min(box.maxWidth / w, box.maxHeight / h);
        Widget frame(int i) {
          final e = _el[i], on = i == _sel;
          // ชิ้นเล็กมาก: ขยายพื้นที่แตะให้จับติด
          final ww = _n(e, 'w') * k, hh = _n(e, 'h') * k, px = math.max(0.0, (34 - ww) / 2), py = math.max(0.0, (34 - hh) / 2);
          return Positioned(
            key: ValueKey('el$i'),
            left: _n(e, 'x') * k - px,
            top: _n(e, 'y') * k - py,
            width: ww + px * 2,
            height: hh + py * 2,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _sel = i),
              onPanStart: (_) => _dragStart(i),
              onPanUpdate: (d) => _drag(d.delta / k),
              onPanEnd: (_) => _dragEnd(),
              child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: on ? Ui.accent : Colors.white38, width: on ? 2 : 1))),
            ),
          );
        }

        final c = _cur;
        return Center(
          child: SizedBox(
            width: w * k,
            height: h * k,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: IgnorePointer(child: SkinPage(id: widget.id, hub: widget.hub, data: _view))),
              Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => setState(() => _sel = -1))),
              for (var i = 0; i < _el.length; i++)
                if (i != _sel) frame(i),
              if (c != null) frame(_sel), // ชิ้นที่เลือกอยู่บนสุด ลากได้แม้ถูกทับ
              if (_gx != null) Positioned(left: _gx! * k, top: 0, bottom: 0, width: 1, child: const ColoredBox(color: Color(0xFF22C8FF))),
              if (_gy != null) Positioned(top: _gy! * k, left: 0, right: 0, height: 1, child: const ColoredBox(color: Color(0xFF22C8FF))),
              if (c != null)
                Positioned(
                  left: ((_n(c, 'x') + _n(c, 'w')) * k - 18).clamp(0.0, w * k - 36),
                  top: ((_n(c, 'y') + _n(c, 'h')) * k - 18).clamp(0.0, h * k - 36),
                  width: 36,
                  height: 36,
                  child: GestureDetector(
                    key: const ValueKey('resize'),
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (_) => _mark(),
                    onPanUpdate: (d) => _resize(d.delta / k),
                    child: Center(child: Container(width: 20, height: 20, decoration: BoxDecoration(color: Ui.accent, shape: BoxShape.circle), child: const Icon(Icons.open_in_full, size: 12, color: Colors.black))),
                  ),
                ),
            ]),
          ),
        );
      });

  Widget _head(String t) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 6), child: Text(t, style: const TextStyle(fontSize: 13, color: Colors.white60)));

  Widget _swatches(String? cur, List<(String, String?)> l, void Function(String) f) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (c, t) in l)
          InkWell(
            onTap: () => f(c),
            child: Container(
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              alignment: t == null ? null : Alignment.center,
              width: t == null ? 34 : null,
              padding: t == null ? null : const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                  color: c.isEmpty ? Colors.transparent : skinColor(c), borderRadius: BorderRadius.circular(6), border: Border.all(color: cur == c ? Ui.accent : Colors.white38, width: cur == c ? 3 : 1)),
              child: t == null
                  ? null
                  : FittedBox(child: Text(t, style: TextStyle(fontSize: 13, color: c.isNotEmpty && skinColor(c).computeLuminance() > .4 ? Colors.black : Colors.white))),
            ),
          ),
      ]);

  Widget _step(String t, String v, VoidCallback a, VoidCallback b, {VoidCallback? tap}) => Row(children: [
        Expanded(child: Text(t, style: const TextStyle(fontSize: 14))),
        IconButton(onPressed: a, icon: const Icon(Icons.remove, size: 20)),
        InkWell(onTap: tap, child: SizedBox(width: 52, child: Text(v, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)))),
        IconButton(onPressed: b, icon: const Icon(Icons.add, size: 20)),
      ]);

  List<Widget> _panel() {
    final e = _cur;
    if (e == null) {
      return [
        _head('แตะเพื่อวางบนรูป'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (k, t, _, _) in kSkinKinds) ActionChip(avatar: Icon(_icon(k), size: 18), label: Text(t), onPressed: () => _add(k)),
        ]),
        const SizedBox(height: 14),
        const Text(
            'แตะที่เกจเพื่อเลือก · ลากเพื่อย้าย · ลากจุดมุมขวาล่างเพื่อย่อ / ขยาย\n\n'
            'รูปมีเลขติดมาแล้ว: เลือกเกจ แล้วเปิด "แผ่นปิดด้านหลัง" เป็นสีของรูป เพื่อกลบเลขเดิม\n\n'
            'รูปมีหน้าปัดเข็มอยู่แล้ว: วาง "เข็มอย่างเดียว" ทับตรงกลาง แล้วตั้งมุมกับช่วงค่าให้ตรงกับเลขในรูป',
            style: TextStyle(fontSize: 13, height: 1.45, color: Colors.white70)),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: Text('ชื่อหน้า: $_name', maxLines: 1, overflow: TextOverflow.ellipsis),
          onPressed: () async {
            final t = await _ask('ชื่อหน้า', _name);
            if (t != null && t.trim().isNotEmpty) {
              _name = t.trim();
              _rebuild();
            }
          },
        ),
      ];
    }
    final k = '${e['k']}', val = skinElHasValue(e);
    final (lo, hi) = _range(e);
    final auto = _around(e);
    return [
      Row(children: [
        Expanded(child: Text(k == 'tq' ? 'หน้าปัดจากธีม' : kSkinKinds.firstWhere((x) => x.$1 == k, orElse: () => kSkinKinds.first).$2, style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent))),
        IconButton(
            tooltip: tr('ทำซ้ำ'),
            icon: const Icon(Icons.copy, size: 20),
            onPressed: () {
              _mark();
              _el.add({...e, 'x': _n(e, 'x') + 30, 'y': _n(e, 'y') + 30});
              _sel = _el.length - 1;
              _rebuild();
            }),
        IconButton(
            tooltip: tr('ลบ'),
            icon: const Icon(Icons.delete_outline, size: 20),
            onPressed: () {
              _mark();
              _el.removeAt(_sel);
              _sel = -1;
              _rebuild();
            }),
        IconButton(tooltip: tr('ปิด'), icon: const Icon(Icons.check, size: 20), onPressed: () => setState(() => _sel = -1)),
      ]),
      if (val) ...[
        FilledButton.icon(icon: const Icon(Icons.speed, size: 18), label: Text('ค่า: ${_mName('${e['m']}')}', maxLines: 1, overflow: TextOverflow.ellipsis), onPressed: _pickMetric),
        if (k != 'num') ...[
          _head('ช่วงค่า (แตะเพื่อแก้)'),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => _setRange(true), child: Text('ต่ำสุด ${_f(lo)}', maxLines: 1))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: () => _setRange(false), child: Text('สูงสุด ${_f(hi)}', maxLines: 1))),
          ]),
        ],
        if (_round(e)) ...[
          _head('มุม (0 = บนสุด · ตามเข็ม = บวก)'),
          for (final (key, t, d) in const [('a0', 'เริ่ม', -135.0), ('a1', 'จบ', 135.0)])
            _step(t, '${_f(_n(e, key, d))}°', () => _change((e) => e[key] = (_n(e, key, d) - 5).clamp(-270.0, 270.0)), () => _change((e) => e[key] = (_n(e, key, d) + 5).clamp(-270.0, 270.0)),
                tap: () async {
                  final v = double.tryParse(await _ask(t, _f(_n(e, key, d)), number: true) ?? '');
                  if (v != null) _change((e) => e[key] = v.clamp(-360.0, 360.0));
                }),
        ],
        if (k == 'bar' || k == 'arc')
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('ปลายแถบเป็นสีแดง'),
            value: e['red'] != null,
            onChanged: (v) => _change((e) => v ? e['red'] = lo + (hi - lo) * .85 : e.remove('red')),
          ),
        if (k != 'needle' && k != 'tq') ...[
          SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('โชว์ชื่อค่า'), value: e['lab'] != false, onChanged: (v) => _change((e) => e['lab'] = v)),
          SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(k == 'bar' ? 'โชว์ตัวเลข' : 'โชว์หน่วย'), value: e['unit'] != false, onChanged: (v) => _change((e) => e['unit'] = v)),
        ],
      ],
      if (k == 'text')
        OutlinedButton(
            onPressed: () async {
              final t = await _ask('ข้อความ', '${e['txt'] ?? ''}');
              if (t != null) _change((e) => e['txt'] = t);
            },
            child: Text('แก้ข้อความ: ${e['txt'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis)),
      if (k != 'box' && k != 'tq') ...[
        _head(k == 'needle' ? 'สีเข็ม' : 'สี'),
        _swatches('${e[k == 'needle' ? 'nc' : 'c'] ?? (k == 'needle' ? '#FF3246' : '#FFFFFF')}', [for (final c in _colors) (c, null)], (c) => _change((e) => e[k == 'needle' ? 'nc' : 'c'] = c)),
      ],
      if (k == 'dial') ...[
        _head('สีเข็ม'),
        _swatches('${e['nc'] ?? '#FF3246'}', [for (final c in _colors) (c, null)], (c) => _change((e) => e['nc'] = c)),
      ],
      if (k != 'tq' && k != 'needle') ...[
        _head(k == 'box' ? 'สีแผ่น' : 'แผ่นปิดด้านหลัง (กลบเลขเดิมในรูป)'),
        _swatches('${e['cover'] ?? ''}', [
          if (k != 'box') ('', 'ไม่มี'),
          if (auto != null) (auto, 'สีของรูป'),
          for (final c in const ['#000000', '#15171A', '#FFFFFF', '#1A2A44', '#3A0E12']) (c, null),
        ], (c) => _change((e) => e['cover'] = c)),
      ],
      if (k != 'box' && k != 'needle' && k != 'tq') ...[
        _head('ตัวเลข / ตัวอักษร'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final f in _fonts)
            ChoiceChip(
                label: Text(k == 'text' ? 'Abc' : '123', style: TextStyle(fontFamily: f, fontSize: 16)),
                selected: (e['font'] ?? 'Rajdhani') == f,
                showCheckmark: false,
                onSelected: (_) => _change((e) => e['font'] = f)),
        ]),
      ],
      _head('เลื่อนทีละนิด'),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (final (i, dx, dy) in const [(Icons.arrow_back, -1.0, 0.0), (Icons.arrow_upward, 0.0, -1.0), (Icons.arrow_downward, 0.0, 1.0), (Icons.arrow_forward, 1.0, 0.0)])
          IconButton.outlined(
              icon: Icon(i, size: 20),
              onPressed: () => _change((e) {
                    e['x'] = _n(e, 'x') + dx * 2;
                    e['y'] = _n(e, 'y') + dy * 2;
                  })),
      ]),
    ];
  }

  static IconData _icon(String k) => switch (k) {
        'num' => Icons.pin_outlined,
        'bar' => Icons.linear_scale,
        'arc' => Icons.data_usage,
        'dial' => Icons.speed,
        'needle' => Icons.navigation_outlined,
        'text' => Icons.title,
        _ => Icons.rectangle_outlined,
      };

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) {
          if (!did) _leave();
        },
        child: Scaffold(
          backgroundColor: const Color(0xFF0E0F11),
          appBar: AppBar(
            toolbarHeight: 48,
            leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: _leave),
            title: const Text('จัดวางเกจ'),
            actions: [
              IconButton(tooltip: tr('ย้อนกลับ'), icon: const Icon(Icons.undo), onPressed: _undo.isEmpty ? null : _back),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: FilledButton.icon(
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('บันทึก'),
                    onPressed: _src == null
                        ? null
                        : () async {
                            if (await _save() && mounted) Navigator.of(this.context).pop();
                          }),
              ),
            ],
          ),
          body: _err.isNotEmpty
              ? Center(child: Text(_err))
              : _view == null
                  ? const Center(child: CircularProgressIndicator())
                  : LayoutBuilder(builder: (_, b) {
                      final side = b.maxWidth > b.maxHeight;
                      final panel = Material(
                        color: const Color(0xFF17191C),
                        child: ListView(key: ValueKey('p$_sel'), padding: const EdgeInsets.fromLTRB(14, 8, 14, 24), children: _panel()),
                      );
                      final canvas = Padding(padding: const EdgeInsets.all(14), child: _canvas());
                      return side
                          ? Row(children: [Expanded(child: canvas), SizedBox(width: math.min(310, b.maxWidth * .36), child: panel)])
                          : Column(children: [Expanded(child: canvas), SizedBox(height: b.maxHeight * .45, child: panel)]);
                    }),
        ),
      );
}
