import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../data/esp32_pics.dart';
import '../data/hub.dart';
import '../data/screen_send.dart';
import '../data/native.dart';
import 'paint_utils.dart';

const int kBoardW = 480, kBoardH = 272;
const int kMaxUpload = 6 * 1024 * 1024; // บอร์ด S3 รับได้ 6 MB (บอร์ดบอกค่าจริงมาใน maxFile)
// ช่องรูปในบอร์ด: 0 = หน้า 13 (ตอนนี้เป็นหน้าตัวละครที่ฝังในบอร์ด ไม่ใช้รูปที่อัป), 1 = หน้า 14, 2 = หน้า 15
const _slotNames = ['หน้า 13 · Character', 'หน้า 14 · Car run', 'หน้า 15 · Photo'];
const _slotShown = [1, 2]; // ช่องที่เลือกรูปได้

String fmtBytes(int b) =>
    b >= 1048576 ? '${(b / 1048576).toStringAsFixed(1)} MB' : '${(b / 1024).round()} KB';

bool _isGif(Uint8List b) => b.length > 3 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46;

// ============================================================ แปลงรูป (ทำใน isolate แยก ไม่ให้แอปค้าง)
class PicJob {
  PicJob(this.src, this.x, this.y, this.w, this.h,
      [this.maxBytes = kMaxUpload, this.tw = kBoardW, this.th = kBoardH, this.asGif = false, this.jpgQ = 85]);
  final Uint8List src;
  final double x, y, w, h; // ส่วนที่ครอป (0..1 ของภาพ)
  final int maxBytes; // ขนาดไฟล์สูงสุดที่บอร์ดรับ (GIF จะถูกย่อให้ไม่เกินนี้)
  final int tw, th; // ขนาดบนจอ (S3 480×272 · 7B 1024×600 / กรอบ ANIME 602×306)
  final bool asGif; // ต้องเป็น GIF เสมอ (รูปนิ่งก็ทำเป็น GIF 1 เฟรม)
  final int jpgQ;
}

class PicOut {
  PicOut(this.bytes, [this.note]);
  final Uint8List bytes;
  final String? note; // บอกว่าย่ออะไรไปบ้าง (null = ไม่ได้ย่อเพิ่ม)
}

// เก็บเฟรมทุก ๆ step เฟรม (เวลาของเฟรมที่ตัดทิ้งรวมเข้าเฟรมที่เหลือ → ความยาว GIF เท่าเดิม)
img.Image _dropFrames(img.Image im, int step) {
  if (step <= 1) return im;
  final fr = im.frames;
  img.Image? out;
  for (var i = 0; i < fr.length; i += step) {
    final f = img.Image.from(fr[i], noAnimation: true);
    var d = 0;
    for (var k = i; k < i + step && k < fr.length; k++) {
      d += fr[k].frameDuration;
    }
    f.frameDuration = d;
    if (out == null) {
      out = f;
    } else {
      out.addFrame(f);
    }
  }
  return out ?? im;
}

// ย่อ GIF ให้ไม่เกิน limit: ปิด dither → ลดสี → ลดเฟรม (ไล่จากแบบที่ภาพเสียน้อยสุด)
// เทียบเฟรมแรกของ GIF ที่เข้ารหัสแล้วกับต้นฉบับ (สุ่มจุดเป็นตาราง) — กันไฟล์สีเพี้ยนหลุดไปถึงบอร์ด
bool _gifLooksRight(Uint8List gif, img.Image src) {
  final d = img.decodeGif(gif);
  if (d == null || d.width != src.width || d.height != src.height) return false;
  var sum = 0.0, n = 0;
  for (var y = 4; y < src.height; y += 17) {
    for (var x = 4; x < src.width; x += 17) {
      final a = src.getPixel(x, y), b = d.getPixel(x, y);
      sum += (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs();
      n++;
    }
  }
  return n > 0 && sum / n < 60; // ต่างเฉลี่ยไม่เกิน ~20 ต่อสี
}

// ย่อ GIF ให้ไม่เกิน limit: ปิด dither → ลดเฟรม (ใช้ 256 สีเสมอ — การลดจำนวนสีทำให้สีเพี้ยนทั้งภาพ)
PicOut _fitGif(img.Image im, int limit) {
  final first = img.encodeGif(im, samplingFactor: 10);
  if (first.length <= limit) return PicOut(first);
  const levels = [
    (1, 'ปิด dither'),
    (2, 'ลดเฟรมครึ่งหนึ่ง'),
    (3, 'เหลือ 1 ใน 3 เฟรม'),
    (4, 'เหลือ 1 ใน 4 เฟรม'),
  ];
  Uint8List best = first;
  for (final (step, note) in levels) {
    final src = _dropFrames(im, step);
    final out = img.encodeGif(src, samplingFactor: 10, dither: img.DitherKernel.none);
    if (!_gifLooksRight(out, src)) continue;  // เข้ารหัสแล้วสีเพี้ยน → ข้ามขั้นนี้
    best = out;
    if (out.length <= limit) {
      return PicOut(out, 'ย่อ GIF ${(first.length / 1048576).toStringAsFixed(1)} → ${(out.length / 1048576).toStringAsFixed(1)} MB ($note)');
    }
  }
  return PicOut(best, 'ย่อสุดแล้วยังเกิน');
}

PicOut processPic(PicJob j) {
  final limit = j.maxBytes - 64 * 1024; // เผื่อพื้นที่นิดหน่อย
  final gif = _isGif(j.src);
  img.Image? im;
  if (gif) {
    final info = img.GifDecoder().startDecode(j.src);
    if (info == null) throw Exception('อ่านไฟล์ GIF ไม่ได้');
    // GIF ที่ขนาด 480×272 อยู่แล้วและไม่ได้ครอป → ส่งไฟล์เดิมเลย (เข้ารหัสใหม่ทุกเฟรมจะใหญ่ขึ้นหลายเท่า)
    final full = j.x < 0.002 && j.y < 0.002 && j.w > 0.996 && j.h > 0.996;
    if (full && info.width == j.tw && info.height == j.th && j.src.length <= limit) return PicOut(j.src);
    if (info.numFrames * info.width * info.height > 40000000) {
      throw Exception('GIF ใหญ่/ยาวเกินไป (${info.numFrames} เฟรม ${info.width}×${info.height}) '
          '— ลองตัดให้สั้นลงหรือย่อก่อน');
    }
    im = img.decodeGif(j.src);
  } else {
    im = img.decodeImage(j.src);
    if (im != null) im = img.bakeOrientation(im);
  }
  if (im == null) throw Exception('อ่านรูปนี้ไม่ได้ (รองรับ JPG, PNG, WebP, GIF)');
  final x = (j.x * im.width).round().clamp(0, im.width - 1);
  final y = (j.y * im.height).round().clamp(0, im.height - 1);
  final w = (j.w * im.width).round().clamp(1, im.width - x);
  final h = (j.h * im.height).round().clamp(1, im.height - y);
  im = img.copyCrop(im, x: x, y: y, width: w, height: h);
  im = img.copyResize(im, width: j.tw, height: j.th, interpolation: img.Interpolation.average);
  if (gif && im.numFrames > 1) return _fitGif(im, limit);
  if (j.asGif) return PicOut(img.encodeGif(im, samplingFactor: 10));
  return PicOut(img.encodeJpg(im, quality: j.jpgQ));
}

// ============================================================ หน้าครอป 480×272
class PicCropPage extends StatefulWidget {
  const PicCropPage(
      {super.key, required this.bytes, required this.iw, required this.ih, this.tw = kBoardW, this.th = kBoardH, this.label = 'จอบอร์ด'});
  final Uint8List bytes;
  final int iw, ih;
  final int tw, th; // สัดส่วนกรอบ = ขนาดบนจอ
  final String label;
  @override
  State<PicCropPage> createState() => _PicCropPageState();
}

class _PicCropPageState extends State<PicCropPage> {
  final _tc = TransformationController();
  double _cw = 0, _ch = 0, _vw = 0, _vh = 0;
  bool _init = false;

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  Rect _crop() {
    final m = _tc.value;
    final sc = m.getMaxScaleOnAxis();
    final tx = m.storage[12], ty = m.storage[13];
    final x = (-tx / sc) / _cw, y = (-ty / sc) / _ch;
    final w = (_vw / sc) / _cw, h = (_vh / sc) / _ch;
    return Rect.fromLTWH(x.clamp(0.0, 1.0), y.clamp(0.0, 1.0), w.clamp(0.01, 1.0), h.clamp(0.01, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        toolbarHeight: 44,
        title: const Text('เลือกส่วนที่จะโชว์บนจอ', style: TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _crop()),
            child: const Text('ใช้ส่วนนี้', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final maxW = math.min(box.maxWidth - 24, (box.maxHeight - 90) * widget.tw / widget.th);
          if (!_init) {
            _vw = maxW;
            _vh = maxW * widget.th / widget.tw;
            final s0 = math.max(_vw / widget.iw, _vh / widget.ih);
            _cw = widget.iw * s0;
            _ch = widget.ih * s0;
            _tc.value = Matrix4.translationValues((_vw - _cw) / 2, (_vh - _ch) / 2, 0);
            _init = true;
          }
          return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              decoration: BoxDecoration(border: Border.all(color: kAccent, width: 2)),
              child: SizedBox(
                width: _vw,
                height: _vh,
                child: ClipRect(
                  child: InteractiveViewer(
                    transformationController: _tc,
                    constrained: false,
                    minScale: 1,
                    maxScale: 6,
                    boundaryMargin: EdgeInsets.zero,
                    child: SizedBox(
                      width: _cw,
                      height: _ch,
                      child: Image.memory(widget.bytes, fit: BoxFit.fill, gaplessPlayback: true),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text('ลากเพื่อเลื่อน · ถ่างสองนิ้วเพื่อซูม\nกรอบนี้ = ${widget.label} ${widget.tw}×${widget.th} พอดี',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, fontSize: 13)),
          ]);
        }),
      ),
    );
  }
}

// ============================================================ ส่วน "รูปบนจอ ESP32" ในแท็บจอ ESP32
class Esp32PicsSection extends StatefulWidget {
  const Esp32PicsSection({super.key, required this.host, required this.redline});
  final String host;
  final int redline;
  @override
  State<Esp32PicsSection> createState() => _Esp32PicsSectionState();
}

class _Esp32PicsSectionState extends State<Esp32PicsSection> {
  late Esp32Pics _api = Esp32Pics(widget.host);
  BoardPics? _p;
  bool _busy = false;
  String? _err, _step;
  double? _prog;
  int _bust = 0; // ให้รูปย่อโหลดใหม่หลังอัปไฟล์ชื่อเดิม

  @override
  void initState() {
    super.initState();
    _run(_api.list);
  }

  @override
  void didUpdateWidget(covariant Esp32PicsSection old) {
    super.didUpdateWidget(old);
    if (old.host != widget.host) {
      _api = Esp32Pics(widget.host);
      _run(_api.list);
    }
  }

  void _snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _run(Future<BoardPics> Function() f, [String? ok]) async {
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final p = await f();
      if (!mounted) return;
      setState(() => _p = p);
      if (ok != null) _snack(ok);
    } catch (e) {
      if (mounted) setState(() => _err = errText(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _step = null;
          _prog = null;
        });
      }
    }
  }

  Future<void> _add() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
    if (x == null || !mounted) return;
    final src = await x.readAsBytes();
    int iw, ih;
    try {
      final codec = await ui.instantiateImageCodec(src);
      final fr = await codec.getNextFrame();
      iw = fr.image.width;
      ih = fr.image.height;
      fr.image.dispose();
      codec.dispose();
    } catch (_) {
      _snack('เปิดรูปนี้ไม่ได้');
      return;
    }
    if (!mounted) return;
    final crop = await Navigator.push<Rect>(
        context, MaterialPageRoute(builder: (_) => PicCropPage(bytes: src, iw: iw, ih: ih)));
    if (crop == null || !mounted) return;

    setState(() {
      _busy = true;
      _err = null;
      _step = _isGif(src) ? 'กำลังย่อ GIF ทุกเฟรมเป็น 480×272 (ถ้าไฟล์ใหญ่จะย่อเพิ่มให้พอดี อาจใช้เวลาสักพัก) ...' : 'กำลังย่อรูปเป็น 480×272 ...';
    });
    Uint8List out;
    String? note;
    final maxFile = _p?.maxFile ?? kMaxUpload;
    try {
      final r = await compute(processPic, PicJob(src, crop.left, crop.top, crop.width, crop.height, maxFile));
      out = r.bytes;
      note = r.note;
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _step = null;
          _err = errText(e);
        });
      }
      return;
    }
    if (!mounted) return;
    final gif = _isGif(out);
    final p = _p;
    if (out.length > maxFile) {
      setState(() {
        _busy = false;
        _step = null;
        _err = 'ไฟล์หลังย่อยังใหญ่ ${fmtBytes(out.length)} (เกิน ${fmtBytes(maxFile)}) — ใช้ GIF ที่สั้นลง';
      });
      return;
    }
    if (p != null && p.total > 0 && out.length + 24 * 1024 > p.free) {
      setState(() {
        _busy = false;
        _step = null;
        _err = 'พื้นที่ในบอร์ดเหลือ ${fmtBytes(p.free)} ไม่พอสำหรับไฟล์ ${fmtBytes(out.length)} — ลบรูปเก่าก่อน';
      });
      return;
    }
    final name = 'p${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${gif ? '.gif' : '.jpg'}';
    setState(() {
      _step = '${note != null ? '$note\n' : ''}กำลังส่ง ${fmtBytes(out.length)} เข้าบอร์ด ...';
      _prog = 0;
    });
    await _run(
        () => _api.upload(name, out, progress: (v) {
              if (mounted) setState(() => _prog = v);
            }));
    if (!mounted || _err != null) return;
    _bust++;
    // ถามว่าจะใช้รูปนี้ที่ไหน
    final where = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('ส่งรูปแล้ว ✓ ใช้รูปนี้ที่ไหน?'),
        children: [
          for (final i in _slotShown)
            SimpleDialogOption(onPressed: () => Navigator.pop(c, i), child: Text(_slotNames[i])),
          SimpleDialogOption(
              onPressed: () => Navigator.pop(c, -1),
              child: const Text('หน้า 16 · รูปตามรอบ อย่างเดียว')),
        ],
      ),
    );
    if (where != null && where >= 0) await _run(() => _api.setSlot(where, name), 'ตั้งเป็น${_slotNames[where]}แล้ว');
  }

  Future<void> _delete(BoardPic p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ลบรูปนี้ออกจากบอร์ด?'),
        content: Text(p.name),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ลบ')),
        ],
      ),
    );
    if (ok == true) await _run(() => _api.delete(p.name), 'ลบแล้ว');
  }

  // ช่วงรอบของแต่ละรูป (แสดงให้ดู)
  Map<String, String> _ranges(BoardPics p) {
    final on = p.pics.where((e) => e.on).toList();
    final r = <String, String>{};
    if (on.isEmpty) return r;
    if (on.length == 1) {
      r[on.first.name] = 'แสดงตลอด';
      return r;
    }
    final List<(String, int)> st = p.auto
        ? [for (var i = 0; i < on.length; i++) (on[i].name, (widget.redline * i / on.length).round())]
        : ([for (final e in on) (e.name, e.rpm)]..sort((a, b) => a.$2.compareTo(b.$2)));
    for (var i = 0; i < st.length; i++) {
      r[st[i].$1] = i == st.length - 1 ? '${st[i].$2} rpm ขึ้นไป' : '${st[i].$2}–${st[i + 1].$2} rpm';
    }
    return r;
  }

  Widget _thumb(String n) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Image.network('${_api.imageUrl(n)}?v=$_bust',
            width: 84,
            height: 48,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) =>
                Container(width: 84, height: 48, color: Colors.white10, child: const Icon(Icons.image, size: 18))),
      );

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final hdr = (String t) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Text(t, style: const TextStyle(fontSize: 13, color: kAccent, fontWeight: FontWeight.w700)),
        );
    final rng = p == null ? const <String, String>{} : _ranges(p);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      hdr('รูปบนจอ ESP32'),
      if (p != null && p.total > 0)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ใช้ไป ${fmtBytes(p.used)} / ${fmtBytes(p.total)} · ${p.pics.length} รูป (สูงสุด ${p.maxPics})',
                style: const TextStyle(fontSize: 12, color: Colors.white60)),
            const SizedBox(height: 4),
            LinearProgressIndicator(value: p.total == 0 ? 0 : p.used / p.total, color: kAccent),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
        child: Row(children: [
          FilledButton.icon(
              onPressed: _busy ? null : _add, icon: const Icon(Icons.add_photo_alternate), label: const Text('เพิ่มรูป')),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: _busy ? null : () => _run(_api.list), child: const Text('โหลดใหม่')),
        ]),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 2, 16, 6),
        child: Text('JPG/PNG/GIF จากแกลเลอรี · แอปครอปและย่อเป็น 480×272 ให้ แล้วส่งผ่าน WiFi "Didissnap"',
            style: TextStyle(fontSize: 12, color: Colors.white54)),
      ),
      if (_busy) ...[
        if (_step != null)
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_step!, style: const TextStyle(fontSize: 13))),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: LinearProgressIndicator(value: _prog)),
      ],
      if (_err != null)
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(_err!, style: const TextStyle(color: kRed))),
      if (p != null) ...[
        for (final i in _slotShown)
          ListTile(
            dense: true,
            leading: p.slots[i].isEmpty ? const SizedBox(width: 84, child: Icon(Icons.photo_outlined)) : _thumb(p.slots[i]),
            title: Text(_slotNames[i]),
            trailing: DropdownButton<String>(
              value: p.pics.any((e) => e.name == p.slots[i]) ? p.slots[i] : '',
              items: [
                const DropdownMenuItem(value: '', child: Text('รูปเดิมในบอร์ด')),
                for (final e in p.pics) DropdownMenuItem(value: e.name, child: Text(e.name)),
              ],
              onChanged: _busy ? null : (v) => _run(() => _api.setSlot(i, v ?? '')),
            ),
          ),
        hdr('หน้า 16 · รูปตามรอบ'),
        SwitchListTile(
          dense: true,
          title: const Text('แบ่งช่วงรอบอัตโนมัติ (เท่า ๆ กันถึง Redline)'),
          subtitle: Text(p.auto ? 'ปิดเพื่อกำหนดรอบเริ่มของแต่ละรูปเอง' : 'กำหนดรอบเริ่มเองทีละรูป'),
          value: p.auto,
          onChanged: _busy ? null : (v) => _run(() => _api.setAuto(v)),
        ),
        if (p.pics.isEmpty)
          const Padding(
              padding: EdgeInsets.all(16),
              child: Text('ยังไม่มีรูปในบอร์ด — กด "เพิ่มรูป"', style: TextStyle(color: Colors.white54))),
        for (var i = 0; i < p.pics.length; i++)
          Builder(builder: (_) {
            final e = p.pics[i];
            return ListTile(
              dense: true,
              leading: Opacity(opacity: e.on ? 1 : .35, child: _thumb(e.name)),
              title: Text('${e.isGif ? 'GIF' : 'รูป'} ${i + 1} · ${fmtBytes(e.size)}'),
              subtitle: !e.on
                  ? const Text('ไม่ใช้ในหน้ารูปตามรอบ')
                  : p.auto
                      ? Text(rng[e.name] ?? '')
                      : Row(children: [
                          const Text('เริ่มที่ '),
                          InkWell(
                              onTap: _busy ? null : () => _run(() => _api.setRpm(e.name, rpm: math.max(0, e.rpm - 250))),
                              child: const Icon(Icons.remove, size: 18)),
                          Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Text('${e.rpm}', style: const TextStyle(fontWeight: FontWeight.w700))),
                          InkWell(
                              onTap: _busy ? null : () => _run(() => _api.setRpm(e.name, rpm: e.rpm + 250)),
                              child: const Icon(Icons.add, size: 18)),
                          const Text(' rpm'),
                        ]),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Switch(value: e.on, onChanged: _busy ? null : (v) => _run(() => _api.setRpm(e.name, on: v))),
                PopupMenuButton<String>(
                  enabled: !_busy,
                  onSelected: (a) {
                    if (a == 'up') _run(() => _api.move(e.name, -1));
                    if (a == 'down') _run(() => _api.move(e.name, 1));
                    if (a == 'del') _delete(e);
                  },
                  itemBuilder: (_) => [
                    if (i > 0) const PopupMenuItem(value: 'up', child: Text('เลื่อนขึ้น')),
                    if (i < p.pics.length - 1) const PopupMenuItem(value: 'down', child: Text('เลื่อนลง')),
                    const PopupMenuItem(value: 'del', child: Text('ลบออกจากบอร์ด')),
                  ],
                ),
              ]),
            );
          }),
      ],
    ]);
  }
}

// ============================================================ ส่งรูปเข้าจอ 7B ทาง Bluetooth (ต่อจอตรง ไม่ต้องใช้ WiFi)
class Screen7bPicsSection extends StatefulWidget {
  const Screen7bPicsSection({super.key});
  @override
  State<Screen7bPicsSection> createState() => _Screen7bPicsSectionState();
}

class _Screen7bTarget {
  const _Screen7bTarget(this.title, this.file, this.w, this.h, this.gif, this.maxBytes, this.label);
  final String title, file;
  final int w, h;
  final bool gif;
  final int maxBytes;
  final String label;
}

const _targets7b = [
  _Screen7bTarget('รูปหน้า PHOTO (เต็มจอ)', 'photo.jpg', 1024, 600, false, 600 * 1024, 'จอ 7B'),
  _Screen7bTarget('GIF หน้า ANIME (กรอบซ้ายบน · ภาพเดินตามรอบ)', 'anime.gif', 602, 306, true, 1536 * 1024, 'กรอบ ANIME'),
];

// รูปทั่วไปลงโฟลเดอร์ skins ของจอ 7B: GIF ส่งไฟล์เดิม · รูปอื่นย่อให้ไม่เกิน 1024×600 (คงสัดส่วน)
// มีพื้นใส (PNG) → PNG · ที่เหลือ → JPG แบบ baseline (ตัวถอด JPG ในจอไม่รองรับแบบ progressive)
class FreePicOut {
  FreePicOut(this.bytes, this.ext);
  final Uint8List bytes;
  final String ext;
}

FreePicOut processFreePic(Uint8List src) {
  if (_isGif(src)) return FreePicOut(src, 'gif');
  var im = img.decodeImage(src);
  if (im == null) throw Exception('อ่านรูปนี้ไม่ได้ (รองรับ JPG, PNG, WebP, GIF)');
  im = img.bakeOrientation(im);
  if (im.width > 1024 || im.height > 600) {
    final k = math.min(1024 / im.width, 600 / im.height);
    im = img.copyResize(im,
        width: (im.width * k).round(), height: (im.height * k).round(), interpolation: img.Interpolation.average);
  }
  if (im.hasAlpha) return FreePicOut(img.encodePng(im, level: 6), 'png');
  return FreePicOut(img.encodeJpg(im, quality: 85), 'jpg');
}

class _Screen7bPicsSectionState extends State<Screen7bPicsSection> {
  bool _busy = false;
  String? _step, _err;

  void _snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pick(_Screen7bTarget t) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
    if (x == null || !mounted) return;
    final src = await x.readAsBytes();
    int iw, ih;
    try {
      final codec = await ui.instantiateImageCodec(src);
      final fr = await codec.getNextFrame();
      iw = fr.image.width;
      ih = fr.image.height;
      fr.image.dispose();
      codec.dispose();
    } catch (_) {
      _snack('เปิดรูปนี้ไม่ได้');
      return;
    }
    if (!mounted) return;
    final crop = await Navigator.push<Rect>(context,
        MaterialPageRoute(builder: (_) => PicCropPage(bytes: src, iw: iw, ih: ih, tw: t.w, th: t.h, label: t.label)));
    if (crop == null || !mounted) return;
    setState(() {
      _busy = true;
      _err = null;
      _step = _isGif(src) ? 'กำลังย่อ GIF ทุกเฟรมเป็น ${t.w}×${t.h} (อาจใช้เวลาสักพัก) ...' : 'กำลังย่อรูปเป็น ${t.w}×${t.h} ...';
    });
    Uint8List out;
    try {
      final r = await compute(processPic,
          PicJob(src, crop.left, crop.top, crop.width, crop.height, t.maxBytes + 64 * 1024, t.w, t.h, t.gif, 82));
      out = r.bytes;
    } catch (e) {
      if (mounted) setState(() { _busy = false; _step = null; _err = '$e'; });
      return;
    }
    if (out.length > t.maxBytes) {
      if (mounted) {
        setState(() {
          _busy = false;
          _step = null;
          _err = 'ไฟล์หลังย่อยังใหญ่ ${fmtBytes(out.length)} (เกิน ${fmtBytes(t.maxBytes)}) — ใช้ GIF ที่สั้นลง';
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _step = 'กำลังส่ง ${fmtBytes(out.length)} เข้าจอ 7B ทาง Bluetooth ...');
    final err = await ScreenSend.send(t.file, out);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _step = null;
      _err = err;
    });
    if (err == null) _snack('ส่ง ${t.file} เข้าจอ 7B แล้ว');
  }

  // ชื่อไฟล์บนจอ: a-z 0-9 _ - เท่านั้น (จอรับชื่อยาวรวมนามสกุลไม่เกิน 32)
  Future<String?> _askName(String def, String ext, String hint) async {
    final c = TextEditingController(text: def);
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('ตั้งชื่อไฟล์ (.$ext)'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: c, autofocus: true, decoration: InputDecoration(suffixText: '.$ext')),
          const SizedBox(height: 8),
          Text(hint, style: const TextStyle(fontSize: 12, color: Colors.white54)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('ส่ง')),
        ],
      ),
    );
    if (r == null) return null;
    var n = r.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
    if (n.isEmpty) n = def;
    if (n.length > 24) n = n.substring(0, 24);
    return '$n.$ext';
  }

  Future<void> _sendNamed(String name, Uint8List out) async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _err = null;
      _step = 'กำลังส่ง $name (${fmtBytes(out.length)}) เข้าจอ 7B ทาง Bluetooth ...';
    });
    final err = await ScreenSend.send(name, out);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _step = null;
      _err = err;
    });
    if (err == null) _snack('ส่ง $name เข้าจอ 7B แล้ว (โฟลเดอร์ skins)');
  }

  Future<void> _pickFree() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
    if (x == null || !mounted) return;
    final src = await x.readAsBytes();
    setState(() {
      _busy = true;
      _err = null;
      _step = 'กำลังเตรียมรูป ...';
    });
    FreePicOut o;
    try {
      o = await compute(processFreePic, src);
    } catch (e) {
      if (mounted) setState(() { _busy = false; _step = null; _err = '$e'; });
      return;
    }
    if (!mounted) return;
    setState(() { _busy = false; _step = null; });
    if (o.bytes.length > 2 * 1024 * 1024) {
      setState(() => _err = 'ไฟล์ใหญ่ ${fmtBytes(o.bytes.length)} (เกิน 2 MB) — GIF ให้ใช้ช่อง ANIME ด้านบน (แอปย่อให้) หรือทำให้สั้นลง');
      return;
    }
    final name = await _askName('pic1', o.ext,
        'ในสกินอ้างเป็น "S:skins/ชื่อนี้.${o.ext}" · ชื่อซ้ำ = แทนไฟล์เดิม');
    if (name == null) return;
    await _sendNamed(name, o.bytes);
  }

  Future<void> _pickSkin() async {
    final path = await Native.pickFile();
    if (path == null || !mounted) return;
    Uint8List b;
    try {
      b = await File(path).readAsBytes();
    } catch (_) {
      _snack('อ่านไฟล์ไม่ได้');
      return;
    }
    String? why;
    try {
      final j = jsonDecode(utf8.decode(b));
      if (j is! Map || j['pages'] is! List || (j['pages'] as List).isEmpty) why = 'ไม่ใช่ไฟล์สกิน (ต้องมี "pages")';
    } catch (e) {
      why = 'ไฟล์ JSON ผิดรูปแบบ: $e';
    }
    if (why != null) {
      setState(() => _err = why);
      return;
    }
    if (b.length > 1024 * 1024) {
      setState(() => _err = 'ไฟล์สกินใหญ่เกิน 1 MB');
      return;
    }
    final name = await _askName('myskin', 'json', 'ที่จอ: แตะค้าง → หน้าปัด → สกินหน้าจอ → เลือกชื่อนี้');
    if (name == null) return;
    await _sendNamed(name, b);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text('ส่งรูปเข้าจอ 7B (Bluetooth)',
            style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Text('ที่จอ 7B: แตะค้าง → SD CARD → กด "เปิด/ปิดรับ" (เปิด 3 นาที) แล้วเลือกรูปด้านล่าง · ต้องมี SD card ในจอ',
            style: TextStyle(fontSize: 12, color: Colors.white54)),
      ),
      for (final t in _targets7b)
        ListTile(
          dense: true,
          leading: Icon(t.gif ? Icons.gif_box_outlined : Icons.image_outlined),
          title: Text(t.title),
          subtitle: Text('${t.w}×${t.h} · ${t.file}', style: const TextStyle(fontSize: 11)),
          trailing: const Icon(Icons.upload),
          enabled: !_busy,
          onTap: () => _pick(t),
        ),
      ListTile(
        dense: true,
        leading: const Icon(Icons.add_photo_alternate_outlined),
        title: const Text('รูป/GIF อื่น ๆ (ตั้งชื่อเอง · ใช้ในสกิน)'),
        subtitle: const Text('ย่อไม่เกิน 1024×600 · เก็บใน skins/ชื่อ.jpg / .png / .gif', style: TextStyle(fontSize: 11)),
        trailing: const Icon(Icons.upload),
        enabled: !_busy,
        onTap: _pickFree,
      ),
      ListTile(
        dense: true,
        leading: const Icon(Icons.dashboard_customize_outlined),
        title: const Text('ไฟล์สกิน (.json)'),
        subtitle: const Text('เลือกไฟล์จากมือถือ · ตรวจรูปแบบก่อนส่ง · เก็บใน skins/ชื่อ.json', style: TextStyle(fontSize: 11)),
        trailing: const Icon(Icons.upload),
        enabled: !_busy,
        onTap: _pickSkin,
      ),
      if (_busy)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: ValueListenableBuilder<int>(
            valueListenable: ScreenSend.progress,
            builder: (_, p, __) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p >= 0 ? '${_step ?? ''}  $p%' : (_step ?? ''), style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: p >= 0 ? p / 100 : null),
            ]),
          ),
        ),
      if (_err != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(_err!, style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
        ),
    ]);
  }
}
