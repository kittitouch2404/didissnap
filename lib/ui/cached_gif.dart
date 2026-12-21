import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../data/app_log.dart';
import '../platform_info.dart';
import 'gfx.dart';

/// GIF ที่ถอดครั้งเดียวแล้วจำทุกเฟรมไว้ในแรม (ไม่ถอดซ้ำทุกรอบแบบ Image ปกติของ Flutter)
///  · แคชกลางทั้งแอป: สลับภาพไปมา/ออกหน้าแล้วกลับมา ไม่ต้องโหลดใหม่
///  · GIF ใหญ่: ย่อความละเอียดลงให้ไม่เกินงบต่อไฟล์ · ยาวเกิน = ข้ามเฟรมเท่า ๆ กัน
class GifFrames {
  GifFrames._(this.key);
  final String key;
  final List<ui.Image> frames = [];
  final List<int> ms = [];
  int bytes = 0;
  bool done = false;
  bool disposed = false;
  int users = 0;
  final _wait = <Completer<void>>[];

  void _notify() {
    for (final c in _wait) {
      if (!c.isCompleted) c.complete();
    }
    _wait.clear();
  }

  /// รอจนมีเฟรมแรก
  Future<void> get first {
    if (frames.isNotEmpty || done) return Future.value();
    final c = Completer<void>();
    _wait.add(c);
    return c.future;
  }

  void _dispose() {
    disposed = true;
    for (final f in frames) {
      f.dispose();
    }
    frames.clear();
  }
}

final Map<String, GifFrames> _cache = {};
const _kTotal = 56 << 20; // งบรวมทุกไฟล์ (จอรถแรมน้อย) — นับตัวที่โชว์อยู่ด้วย
const _kPerGif = 24 << 20; // งบต่อไฟล์ (การ์ดใหญ่)
const _kPerSmall = 5 << 20; // งบต่อไฟล์ของรูปเล็ก (ช่องค่า / ไอคอน ≤ 256 px) — ช่องเล็กข้ามเฟรม/ย่อแทบดูไม่ออก
const _kMinGif = 2 << 20; // งบขั้นต่ำเมื่องบรวมเต็มแล้ว (ยังขยับได้ แต่เฟรมน้อย/ภาพเล็กลง)
const _kMaxFrames = 180;
const _kMaxFramesSmall = 90;

/// แรมที่ GIF ทุกไฟล์ในแคชใช้อยู่ตอนนี้ (ไบต์)
int cachedGifBytes() {
  var t = 0;
  for (final g in _cache.values) {
    t += g.bytes;
  }
  return t;
}

void _trim() {
  var total = 0;
  for (final g in _cache.values) {
    total += g.bytes;
  }
  for (final k in _cache.keys.toList()) {
    if (total <= _kTotal) break;
    final g = _cache[k]!;
    if (g.users > 0) continue;
    total -= g.bytes;
    _cache.remove(k)!._dispose();
  }
}

/// ทิ้ง GIF ในแคช (คืนแรม) · all = ทิ้งตัวที่โชว์อยู่ด้วย (แอปไปอยู่เบื้องหลัง → กลับมาโหลดใหม่เอง)
/// true = หน้าหลักถูกบังอยู่ (เปิดหน้าปัดเต็ม) → GIF ที่ถูกคืนแรมไม่ต้องโหลดใหม่จนกว่าจะกลับมา
bool cachedGifHold = false;

void purgeCachedGifs({bool all = false}) {
  for (final k in _cache.keys.toList()) {
    if (!all && _cache[k]!.users > 0) continue;
    _cache.remove(k)!._dispose();
  }
}

/// โหลด (หรือหยิบจากแคช) GIF ขนาดกว้างไม่เกิน [maxW] px
GifFrames loadGifFrames(String path, int maxW) {
  final key = '$path|$maxW';
  final hit = _cache.remove(key);
  if (hit != null && !hit.disposed) {
    _cache[key] = hit; // ใช้ล่าสุด → ท้ายคิว
    return hit;
  }
  final g = GifFrames._(key);
  _cache[key] = g;
  () async {
    try {
      if (!await File(path).exists()) throw 'ไม่พบไฟล์';
      // อ่านฝั่ง native (ไม่ก๊อปทั้งไฟล์เข้าแรม Dart) · หัวไฟล์อ่านครั้งเดียว
      final buf = await ui.ImmutableBuffer.fromFilePath(path);
      final desc = await ui.ImageDescriptor.encoded(buf);
      final ui.Codec codec;
      final int per, keep, n, tw, th;
      try {
        final w = desc.width, h = desc.height;
        var sc = math.min(1.0, maxW / math.max(1, w));
        final probe = await desc.instantiateCodec(targetWidth: 8, targetHeight: 8);
        n = probe.frameCount;
        probe.dispose();
        final small = maxW <= 256;
        keep = math.min(n, small ? _kMaxFramesSmall : _kMaxFrames);
        // งบไฟล์นี้: ไม่เกินงบต่อไฟล์ และไม่เกินที่งบรวมเหลือ (นับ GIF ที่โชว์อยู่ทั้งหมด) — กันแรมเต็มจนระบบปิดแอป
        _trim();
        final used = cachedGifBytes() - g.bytes;
        final budget = math.max(_kMinGif, math.min(small ? _kPerSmall : _kPerGif, _kTotal - used));
        final need = keep * (w * sc) * (h * sc) * 4;
        if (need > budget) sc *= math.sqrt(budget / need);
        tw = math.max(16, (w * sc).round());
        th = math.max(16, (h * sc).round());
        per = tw * th * 4;
        codec = await desc.instantiateCodec(targetWidth: tw, targetHeight: th);
      } finally {
        desc.dispose();
        buf.dispose();
      }
      final step = n / math.max(1, keep);
      var pick = 0.0;
      var acc = 0;
      for (var i = 0; i < n && !g.disposed; i++) {
        final fr = await codec.getNextFrame();
        if (g.disposed) {
          fr.image.dispose();
          break;
        }
        final d = fr.duration.inMilliseconds;
        acc += d <= 10 ? 80 : d;
        if (i >= pick.floor() && g.frames.length < keep) {
          g.frames.add(fr.image);
          g.ms.add(acc);
          g.bytes += per;
          acc = 0;
          pick += step;
          if (g.frames.length == 1) g._notify();
        } else {
          fr.image.dispose();
          if (g.ms.isNotEmpty) g.ms[g.ms.length - 1] += acc;
          acc = 0;
        }
        if (i % 3 == 2) await Future<void>.delayed(Duration.zero); // ให้จอได้วาดระหว่างถอด
      }
      codec.dispose();
      if (!g.disposed) {
        AppLog.i('GIF ${path.split('/').last}: ${g.frames.length}/$n เฟรม ${tw}x$th ${(g.bytes / 1048576).toStringAsFixed(1)}MB '
            '· GIF รวม ${(cachedGifBytes() / 1048576).toStringAsFixed(0)}MB ใน ${_cache.length} ไฟล์');
      }
    } catch (e) {
      AppLog.e('GIF โหลดไม่ได้ ${path.split('/').last}', e);
    }
    g.done = true;
    g._notify();
    _trim();
  }();
  return g;
}

/// แสดง GIF จากแคช (ถอดครั้งเดียว เล่นวนจากแรม)
class CachedGif extends StatefulWidget {
  const CachedGif({super.key, required this.path, this.maxW = 800, this.fit = BoxFit.cover, this.filter = FilterQuality.low,
      this.holdable = true, this.minStepMs = kLauncher ? 66 : 0});
  final FilterQuality filter;
  /// false = ไม่หยุดตอนหน้าหลักถูกบัง (ใช้ในหน้าปัดที่เปิดทับหน้าหลัก)
  final bool holdable;
  /// เปลี่ยนเฟรมห่างกันอย่างน้อยเท่านี้ (ms) · 0 = ตามไฟล์ · จอรถ: ~15 ครั้ง/วิ
  final int minStepMs;
  final String path;
  final int maxW;
  final BoxFit fit;

  @override
  State<CachedGif> createState() => _CachedGifState();
}

class _CachedGifState extends State<CachedGif> with SingleTickerProviderStateMixin {
  GifFrames? _g;
  late final Ticker _t;
  Duration _last = Duration.zero;
  int _idx = 0;
  int _acc = 0;
  Duration _moveAt = Duration.zero;

  @override
  void initState() {
    super.initState();
    _t = createTicker(_onTick);
    _open();
  }

  void _open() {
    if (_g != null) _g!.users--;
    if (cachedGifHold && widget.holdable) {
      _g = null;
      return;
    }
    final g = loadGifFrames(widget.path, widget.maxW);
    g.users++;
    _g = g;
    _idx = 0;
    _acc = 0;
    g.first.then((_) {
      if (!mounted || !identical(_g, g)) return;
      setState(() {});
      if (!_t.isActive) {
        _last = Duration.zero;
        _moveAt = Duration.zero; // ตัวนับเวลาเริ่มนับ 0 ใหม่ทุกครั้งที่ start
        _t.start();
      }
    });
  }

  void _onTick(Duration now) {
    final g = _g;
    if (g != null && g.disposed) {
      if (mounted) setState(() {});
      return;
    }
    if (g == null || g.frames.length < 2) {
      _last = now;
      return;
    }
    if (gfxLite.value) {   // โหมดประหยัดกราฟิก: หยุดที่เฟรมปัจจุบัน
      _last = now;
      return;
    }
    // ตัวนับเวลาเริ่มใหม่ (หยุดแล้วเริ่มหลังกลับมาหน้าหลัก): เวลาที่จำไว้เก่ากว่า now
    //  เดิมไม่รีเซ็ต → (now - _moveAt) ติดลบ → GIF ค้างนิ่งนานเท่าที่เคยเล่นมาก่อน
    if (now < _moveAt) _moveAt = Duration.zero;
    if (now < _last) _last = Duration.zero;
    final dt = _last == Duration.zero ? 0 : (now - _last).inMilliseconds;
    _last = now;
    _acc += dt;
    if (widget.minStepMs > 0) {
      if ((now - _moveAt).inMilliseconds < widget.minStepMs) return;
    }
    final n = g.frames.length;
    var i = _idx.clamp(0, n - 1);
    var moved = false;
    var guard = 0;
    while (_acc >= g.ms[i] && guard < n) {
      _acc -= g.ms[i];
      i++;
      // ยังถอดไม่ครบ: วนเฉพาะเฟรมที่มีแล้ว
      if (i >= n) i = 0;
      moved = true;
      guard++;
    }
    if (guard >= n) _acc = 0;
    if (moved) {
      _moveAt = now;
      setState(() => _idx = i);
    }
  }

  @override
  void didUpdateWidget(CachedGif old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.maxW != widget.maxW) _open();
  }

  @override
  void dispose() {
    _t.dispose();
    _g?.users--;
    _trim();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_g != null && _g!.disposed) {
      // ถูกคืนแรมไปตอนแอปอยู่เบื้องหลัง → โหลดใหม่ (ระหว่างนั้นไม่วาดภาพเก่าที่ทิ้งแล้ว)
      _g = null;
      _t.stop();
    }
    if (_g == null) {
      // หน้าหลักถูกบังอยู่: ยังไม่โหลด (ไม่แย่งแรมกับหน้าปัด) · กลับมาแล้ว build ใหม่จะโหลดเอง
      final hold = cachedGifHold && widget.holdable;
      if (!hold) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _g == null && !(cachedGifHold && widget.holdable)) _open();
        });
      }
      return const SizedBox.expand();
    }
    final g = _g;
    final img = (g == null || g.frames.isEmpty) ? null : g.frames[_idx.clamp(0, g.frames.length - 1)];
    if (img == null) return const SizedBox.expand();
    return RepaintBoundary(
      child: RawImage(
        image: img,
        fit: widget.fit,
        width: double.infinity,
        height: double.infinity,
        filterQuality: widget.filter,
      ),
    );
  }
}
