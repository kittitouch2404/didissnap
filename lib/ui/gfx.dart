import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// โหมดประหยัดกราฟิก (ตั้งในหน้าตั้งค่า Launcher): หยุดภาพเคลื่อนไหว (GIF) ทุกที่ · พื้นหลังเป็นสีเรียบ
/// ใช้พิสูจน์ / เลี่ยงจอรถที่ชิปกราฟิกช้าแล้วส่วนวาดภาพค้าง
final ValueNotifier<bool> gfxLite = ValueNotifier<bool>(false);

/// แสงเรืองแบบเบลอบนหน้าปัด (ตั้งค่า Launcher · ค่าเริ่ม = ปิด)
///  เข็ม/แถบที่ขยับ + เบลอ = ชิปกราฟิกสร้างภาพเบลอใหม่เกือบทุกเฟรมแล้วเก็บสะสม → จอรถค้างหลังเปิด ~10 นาที
final ValueNotifier<bool> gfxGlow = ValueNotifier<bool>(true);

/// ไม่วาดแสงเรือง (โหมดประหยัดกราฟิก หรือปิดแสงเรืองไว้)
bool get glowOff => gfxLite.value || !gfxGlow.value;

// ---------------------------------------------------------------- รูปพื้นหลังเบลอ (เบลอครั้งเดียว เก็บไว้)
// เดิมใช้ ImageFiltered = เบลอรูปเต็มจอใหม่ทุกครั้งที่วาดหน้าจอ (หนักมากสำหรับจอรถ)
// ตอนนี้: ถอดรูปที่ความกว้าง w แล้วเบลอครั้งเดียวในหน่วยความจำ → แสดงเป็นภาพนิ่งธรรมดา
final Map<String, Future<ui.Image?>> _blurCache = {};

Future<ui.Image?> _blurLoad(String path, int w, double sigma) async {
  try {
    final buf = await ui.ImmutableBuffer.fromFilePath(path);
    final desc = await ui.ImageDescriptor.encoded(buf);
    final tw = desc.width > w ? w : desc.width;
    final codec = await desc.instantiateCodec(targetWidth: tw);
    final src = (await codec.getNextFrame()).image;
    codec.dispose();
    desc.dispose();
    buf.dispose();
    final rec = ui.PictureRecorder();
    Canvas(rec).drawImage(
      src,
      Offset.zero,
      Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp),
    );
    final pic = rec.endRecording();
    final out = await pic.toImage(src.width, src.height);
    pic.dispose();
    src.dispose();
    return out;
  } catch (_) {
    return null;
  }
}

Future<ui.Image?> _blurred(String path, int w, double sigma) {
  var mt = 0;
  try {
    mt = File(path).lastModifiedSync().millisecondsSinceEpoch;
  } catch (_) {}
  final k = '$path|$w|$sigma|$mt';
  final hit = _blurCache.remove(k);
  if (hit != null) {
    _blurCache[k] = hit; // ใช้ล่าสุด → ท้ายคิว
    return hit;
  }
  final f = _blurLoad(path, w, sigma);
  _blurCache[k] = f;
  while (_blurCache.length > 6) {
    final old = _blurCache.remove(_blurCache.keys.first);
    old?.then((i) => i?.dispose()); // ตัวที่แสดงอยู่ถือสำเนา (clone) ของตัวเอง ไม่หายตาม
  }
  return f;
}

/// รูปจากไฟล์ เบลอครั้งเดียว แล้วแสดงเป็นภาพนิ่ง (ไม่เบลอซ้ำทุกเฟรม)
class BlurredFileImage extends StatefulWidget {
  const BlurredFileImage({super.key, required this.path, required this.w, required this.sigma, this.fit = BoxFit.cover});
  final String path;
  final int w;
  final double sigma;
  final BoxFit fit;

  @override
  State<BlurredFileImage> createState() => _BlurredFileImageState();
}

class _BlurredFileImageState extends State<BlurredFileImage> {
  ui.Image? _img;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(BlurredFileImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.w != widget.w || old.sigma != widget.sigma) _load();
  }

  Future<void> _load() async {
    final g = ++_gen;
    final base = await _blurred(widget.path, widget.w, widget.sigma);
    if (!mounted || g != _gen || base == null) return;
    ui.Image c;
    try {
      c = base.clone();
    } catch (_) {
      return; // ถูกคืนแรมไปพอดี — ไม่เป็นไร รอบหน้าโหลดใหม่
    }
    setState(() {
      _img?.dispose();
      _img = c;
    });
  }

  @override
  void dispose() {
    _img?.dispose();
    _img = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = _img;
    if (i == null) return const SizedBox.expand();
    return RawImage(
      image: i,
      fit: widget.fit,
      width: double.infinity,
      height: double.infinity,
      filterQuality: FilterQuality.medium,
    );
  }
}
