// avatar3d.dart — หน้าเกจอนิเมะ 3D: โมเดล .vrm / .glb ที่ผู้ใช้เลือกเอง ยืนอยู่ในหน้าเกจ
//  ตัววาด 3D อยู่ฝั่ง Android (packages/didi_avatar · Google Filament) → ส่งภาพมาทาง Texture
//  ชั้น: ฉาก (Flutter) → โมเดล (Texture พื้นใส) → ช่องค่า / แถบ / กล่องข้อความ (Flutter)
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../data/app_log.dart';
import '../data/hub.dart';
import '../data/native.dart';
import '../i18n.dart';
import '../settings.dart';
import 'anime_pages.dart';
import 'assistant_ui.dart' show AssistantBubble;
import 'avatar3d_acts.dart';
import 'live.dart';
import 'paint_utils.dart';
import 'ui_theme.dart';

class Avatar3d {
  static const ch = MethodChannel('didissnap/avatar');

  /// หน้าที่ใช้ตัวเรนเดอร์อยู่ (เปิดได้ทีละตัว: หน้าเกจ กับตัวอย่างในหน้าตั้งค่า)
  static Object? owner;

  /// ข้อมูลโมเดลล่าสุด (โชว์ในหน้าตั้งค่า)
  static final info = ValueNotifier<Map<String, dynamic>>(const {});

  /// ปุ่ม "ลอง" ในหน้าท่าทาง: ทำท่านี้ในตัวอย่างสักพัก
  static String trying = '';
  static DateTime tryUntil = DateTime.fromMillisecondsSinceEpoch(0);
  static void tryAct(String a, {int sec = 0}) {
    trying = a;
    tryUntil = DateTime.now().add(Duration(seconds: sec > 0 ? sec : a == 'nap' || a == 'motion' ? 8 : 4));
  }

  static Future<Map<String, dynamic>> query({bool cover = false}) async {
    try {
      final m = await ch.invokeMapMethod<String, dynamic>('info', {'cover': cover}) ?? const <String, dynamic>{};
      info.value = m;
      return m;
    } catch (_) {
      return const {};
    }
  }
}

class Anime3dPage extends StatefulWidget {
  const Anime3dPage({super.key, required this.hub, this.preview = false, this.still = false});
  final DataHub hub;
  final bool preview;
  /// ตัวอย่างแบบอยู่นิ่ง (หน้าท่าทาง): ทำเฉพาะท่าที่กดลอง
  final bool still;
  @override
  State<Anime3dPage> createState() => _Anime3dPageState();
}

class _Anime3dPageState extends State<Anime3dPage> {
  final st = AnimeState();
  final _dir = ActDirector();
  ActOut _act = const ActOut('');
  AppSettings get s => widget.hub.settings;

  int? _tex;
  String _key = ''; // ค่าที่เปิดโมเดลไว้ (ไฟล์ · ขนาด · คุณภาพ)
  String _err = '';
  bool _guard = false, _loading = false, _cur = true;
  Size _size = Size.zero;
  DateTime _sent = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    if (!widget.preview) widget.hub.assistant.msg.addListener(_onMsg);
  }

  void _onMsg() {
    st.msg = widget.hub.assistant.msg.value;
    st.msgAt = DateTime.now();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cur = ModalRoute.of(context)?.isCurrent ?? true;
    if (!widget.preview) AssistantBubble.hidden = _cur;
  }

  @override
  void dispose() {
    _poll?.cancel();
    if (!widget.preview) {
      widget.hub.assistant.msg.removeListener(_onMsg);
      AssistantBubble.hidden = false;
    }
    if (identical(Avatar3d.owner, this)) {
      Avatar3d.owner = null;
      Avatar3d.ch.invokeMethod<void>('close').catchError((_) {});
    }
    st.pics.dispose();
    super.dispose();
  }

  Future<void> _open(String key, Size sz, {bool force = false}) async {
    _key = key;
    _err = '';
    _guard = false;
    _loading = true;
    _tex = null;
    Avatar3d.owner = this;
    final q = [0.6, 0.85, 1.15][s.a3dQ];
    try {
      final id = await Avatar3d.ch.invokeMethod<int>('open', {
            'path': s.a3dPath,
            'force': force,
            'w': (sz.width * q).round().clamp(64, 1920),
            'h': (sz.height * q).round().clamp(64, 1080),
            'tex': [512, 1024, 2048][s.a3dQ],
            'msaa': s.a3dQ >= 1,
            ..._args(null),
          }) ??
          -1;
      if (!mounted || !identical(Avatar3d.owner, this)) return;
      setState(() {
        if (id == -2) {
          _guard = true;
          _loading = false;
        } else if (id < 0) {
          _err = 'ไม่พบไฟล์โมเดล ลองเลือกใหม่';
          _loading = false;
        } else {
          _tex = id;
        }
      });
      if (id >= 0) _watch();
    } catch (e) {
      AppLog.e('โมเดล 3D เปิดไม่ได้', e);
      if (mounted) {
        setState(() {
          _err = 'แอปตัวนี้ไม่มีตัวเรนเดอร์ 3D';
          _loading = false;
        });
      }
    }
  }

  void _watch() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 700), (_) async {
      if (!identical(Avatar3d.owner, this)) return;
      final m = await Avatar3d.query();
      if (!mounted || !identical(Avatar3d.owner, this)) return;
      final state = m['state'];
      if (state == 'ok' && _loading) {
        AppLog.i('โมเดล 3D: ${m['title']} · กระดูก ${m['bones']} · สีหน้า ${m['morphs']} · ผม ${m['chains']}');
        setState(() => _loading = false);
      } else if (state == 'err' && _err.isEmpty) {
        AppLog.i('โมเดล 3D ผิดพลาด: ${m['msg']}');
        setState(() {
          _err = '${m['msg']}';
          _loading = false;
          _tex = null;
        });
        _poll?.cancel();
      }
    });
  }

  double get _scale => s.anScale('a3d') / 100 * (s.anBar == 4 && s.a3dFrame != 1 ? 0.84 : 1.0);

  bool get _talking => DateTime.now().isBefore(Native.ttsUntil) || (st.msg != null && DateTime.now().difference(st.msgAt).inMilliseconds < 2500);

  /// ท่าที่ต้องทำตอนนี้ · true = เปลี่ยนท่า (ส่งทันที ไม่รอรอบ)
  bool _direct(Frame f) {
    final old = _act;
    if (widget.preview && DateTime.now().isBefore(Avatar3d.tryUntil)) {
      final a = Avatar3d.trying;
      final slot = a == 'point' ? a3dSlotOf(s, 'COOLANT') ?? const Rect.fromLTRB(20, 218, 270, 288) : Rect.zero;
      _act = switch (a) {
        'wheel' => const ActOut('', base: 'wheel'),
        'motion' => ActOut(s.a3dMotion.isEmpty ? 'dance' : 'motion'),
        'point' => ActOut('point', ax: (slot.center.dx - 500) / 480, ay: (170 - slot.center.dy) / 230),
        _ => ActOut(a),
      };
    } else if (widget.still) {
      _act = const ActOut('');
    } else {
      final h = widget.hub.perf.history;
      var rec = false;
      if (!widget.preview && h.isNotEmpty && h.first.at != ActDirector.cheered && DateTime.now().difference(h.first.at).inSeconds < 25) {
        ActDirector.cheered = h.first.at;
        rec = ActDirector.isRecord([for (final r in h) r.times]);
      }
      _act = _dir.next(f, st, on: !widget.preview && f.link == LinkState.connected && f.rpm > 350, talking: _talking, record: rec, slot: (m) => a3dSlotOf(s, m));
    }
    return old.act != _act.act || old.base != _act.base;
  }

  /// แตะตัวละคร: หัว = ลูบหัว · ตัว = โบกมือ
  void _touch(Offset p) {
    if (_tex == null || widget.preview) return;
    final k = math.min(_size.width / kVW, _size.height / kVH);
    if (k <= 0) return;
    final x = (p.dx - _size.width / 2) / k - s.anX('a3d'), z = _scale;
    // เท้า / เอวยืนบนขอบล่างจอ → วัดจากล่างขึ้นบน (0 = ล่าง 1 = หัว)
    final up = ((_size.height - p.dy) / k + s.anY('a3d')) / (_size.height / k) / z;
    if (x.abs() > 170 * z || up > 1.02 || up < 0) return;
    _dir.touch(up > const [0.55, 0.80, 0.0][s.a3dFrame], s);
  }

  Map<String, Object> _args(Frame? f) {
    final w = _size.width <= 0 ? 1000.0 : _size.width, h = _size.height <= 0 ? 460.0 : _size.height;
    final k = math.min(w / kVW, h / kVH);
    return {
      'mood': widget.still ? 'ok' : st.mood,
      'act': _act.act,
      'base': _act.base,
      'ax': _act.ax,
      'ay': _act.ay,
      'motion': s.a3dMotion,
      // เอนตามแรงเร่ง / เบรก: ±12 km/h ต่อวินาที = สุด
      'lean': f == null ? 0.0 : clampD(st.accel / 12, -1, 1),
      'talk': _talking || (widget.still && _act.act == 'talk') ? 1.0 : 0.0,
      'scale': _scale,
      'x': s.anX('a3d').toDouble(),
      'y': s.anY('a3d').toDouble(),
      'uh': h / k,
      'frame': s.a3dFrame,
      'fps': s.a3dFps,
    };
  }

  void _sync(Frame f, Size sz) {
    _size = sz;
    final path = s.a3dPath;
    final key = '$path|${s.a3dQ}|${sz.width.round()}x${sz.height.round()}';
    if (path.isEmpty || !_cur) {
      if (_tex != null || _key.isNotEmpty) {
        // ออกไปเมนูอื่น: ปล่อยตัวเรนเดอร์ (ตัวอย่างในหน้าตั้งค่าจะใช้ต่อ)
        if (path.isEmpty || !identical(Avatar3d.owner, this)) {
          _tex = null;
          _key = '';
        }
      }
      if (path.isEmpty && identical(Avatar3d.owner, this)) {
        Avatar3d.owner = null;
        Avatar3d.ch.invokeMethod<void>('close').catchError((_) {});
      }
      return;
    }
    if (key != _key || !identical(Avatar3d.owner, this)) {
      if (sz.width < 50 || sz.height < 50) return;
      _key = key;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _key == key) _open(key, sz);
      });
      return;
    }
    if (_tex == null) return;
    final now = DateTime.now();
    if (!_direct(f) && now.difference(_sent).inMilliseconds < 90) return;
    _sent = now;
    Avatar3d.ch.invokeMethod<void>('set', _args(f)).catchError((_) {});
  }

  Widget _note(String t, {String? btn, VoidCallback? on}) => Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xE6151210), borderRadius: BorderRadius.circular(12)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(t, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.4)),
            if (btn != null) TextButton(onPressed: on, child: Text(btn)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: widget.preview
            ? null
            : (d) {
                if (st.box > 0.5) {
                  st.closeMsg();
                  Native.ttsStop();
                } else {
                  _touch(d.localPosition);
                }
              },
        child: LayoutBuilder(
          builder: (_, box) => LiveBuilder(
            hub: widget.hub,
            builder: (_, f0) {
              final f = widget.still
                  ? Frame(s: f0.s, link: f0.link, time: f0.time, rpm: 850, speed: 0, gear: 'N', ect: 88, iat: 34, volt: 14.2, tps: 0, afr: 14.7)
                  : widget.preview && f0.link != LinkState.connected
                      ? animeDemoFrame(f0)
                      : f0;
              _sync(f, box.biggest);
              final back = AnimeVnPainter(f, st, page: 'a3d', layer: 1), front = AnimeVnPainter(f, st, page: 'a3d', layer: 2);
              final k = math.min(box.maxWidth / kVW, box.maxHeight / kVH);
              return Stack(fit: StackFit.expand, children: [
                CustomPaint(painter: back, child: const SizedBox.expand()),
                if (_tex != null && !_loading)
                  Transform.translate(offset: back.shake * k, child: Texture(textureId: _tex!, filterQuality: FilterQuality.medium)),
                CustomPaint(painter: front, child: const SizedBox.expand()),
                if (_loading) _note('กำลังโหลดโมเดล… ครั้งแรกอาจนานเป็นนาที'),
                if (_guard)
                  _note('ครั้งก่อนแอปปิดไปตอนกำลังโหลดโมเดลนี้\nโมเดลอาจหนักเกินไปสำหรับจอนี้', btn: 'ลองโหลดอีกครั้ง', on: () => _open(_key, _size, force: true)),
                if (_err.isNotEmpty) _note(_err),
              ]);
            },
          ),
        ),
      );
}

/// ตัวเลือกของโมเดล (ในหน้าตั้งค่าอนิเมะ 3D)
class Avatar3dOptions extends StatefulWidget {
  const Avatar3dOptions({super.key, required this.hub});
  final DataHub hub;
  @override
  State<Avatar3dOptions> createState() => _Avatar3dOptionsState();
}

class _Avatar3dOptionsState extends State<Avatar3dOptions> {
  AppSettings get s => widget.hub.settings;
  bool _busy = false;

  /// ตัวเลือกไฟล์ของมือถือเปิดแนวตั้ง → หน้านี้อาจถูกสร้างใหม่ระหว่างเลือก (mounted = false)
  ///  ห้ามทิ้งไฟล์ที่เลือกเพราะเหตุนั้น: บันทึกลงค่าตั้งเสมอ และแจ้งผลผ่าน messenger ที่จำไว้ก่อนเปิด
  Future<void> _pick() async {
    final msg = ScaffoldMessenger.maybeOf(context);
    void say(String t) {
      if (msg != null && msg.mounted) msg.showSnackBar(SnackBar(content: Text(t), duration: const Duration(seconds: 6)));
    }

    final src = await Native.pickFile();
    if (src == null) {
      final info = await Native.pickInfo();
      if (info.contains('· ok')) say('อ่านไฟล์ที่เลือกไม่ได้ ลองย้ายไฟล์มาไว้ในโฟลเดอร์ดาวน์โหลดของเครื่องก่อน');
      return;
    }
    if (mounted) setState(() => _busy = true);
    try {
      final f = File(src);
      final head = await f.openRead(0, 20).fold<List<int>>([], (a, b) => a..addAll(b));
      final h = String.fromCharCodes(head);
      if (!h.startsWith('glTF')) {
        AppLog.i('โมเดล 3D: ไฟล์ไม่ใช่ glTF (${await f.length()} ไบต์)');
        say(h.toLowerCase().startsWith('pmx') || h.startsWith('Pmd') || h.startsWith('Kaydara')
            ? 'ข้างในเป็นไฟล์ ${h.startsWith('Kaydara') ? 'FBX' : 'MMD (.pmx)'} เปลี่ยนนามสกุลอย่างเดียวใช้ไม่ได้ ต้องเป็น .vrm หรือ .glb จริง'
            : h.startsWith('PK')
                ? 'เป็นไฟล์ zip ต้องแตกไฟล์ก่อน แล้วเลือก .vrm หรือ .glb'
                : 'ไฟล์นี้ไม่ใช่โมเดล ใช้ได้เฉพาะ .vrm หรือ .glb');
        return;
      }
      final docs = await getApplicationDocumentsDirectory();
      final dst = '${docs.path}/avatar_${DateTime.now().millisecondsSinceEpoch}.glb';
      await f.copy(dst);
      final old = s.a3dPath;
      s.a3dPath = dst;
      AppLog.i('โมเดล 3D: ใส่ไฟล์แล้ว ${(await f.length()) ~/ 1024} KB');
      for (final x in [src, old]) {
        if (x.isEmpty) continue;
        try {
          File(x).deleteSync();
        } catch (_) {}
      }
    } catch (e) {
      AppLog.i('โมเดล 3D: คัดลอกไม่ได้ $e');
      say('คัดลอกไฟล์โมเดลไม่ได้ (พื้นที่เต็มหรือเปล่า)');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clear() {
    final old = s.a3dPath;
    s.a3dPath = '';
    try {
      if (old.isNotEmpty) File(old).deleteSync();
    } catch (_) {}
    setState(() {});
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Text(t, style: TextStyle(color: Ui.accent, fontWeight: FontWeight.w800, fontSize: 15)),
      );

  Widget _chips(List<(int, String)> l, int cur, ValueChanged<int> on) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (v, n) in l) ChoiceChip(label: Text(n), selected: cur == v, onSelected: (_) => setState(() => on(v))),
        ]),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _head('โมเดล 3D'),
        ValueListenableBuilder<Map<String, dynamic>>(
          valueListenable: Avatar3d.info,
          builder: (_, m, __) => ListTile(
            leading: const Icon(Icons.view_in_ar_outlined),
            title: Text(s.a3dPath.isEmpty ? 'เลือกไฟล์ .vrm / .glb' : ('${m['title'] ?? ''}'.isEmpty ? 'โมเดลที่เลือกไว้' : '${m['title']}')),
            subtitle: s.a3dPath.isEmpty
                ? Text('ทำเองฟรีได้ด้วย VRoid Studio · เก็บไว้ในเครื่องนี้เท่านั้น', style: TextStyle(color: Ui.text3, fontSize: 12))
                : Text('${'${m['author'] ?? ''}'.isEmpty ? '' : 'โดย ${m['author']} · '}วาดได้ ${((m['fps'] as num?) ?? 0).toStringAsFixed(0)} ภาพ/วินาที',
                    style: TextStyle(color: Ui.text3, fontSize: 12)),
            trailing: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : s.a3dPath.isEmpty
                    ? null
                    : IconButton(icon: const Icon(Icons.delete_outline), onPressed: _clear),
            onTap: _busy ? null : _pick,
          ),
        ),
        _head('มุมกล้อง'),
        _chips(const [(0, 'ครึ่งตัว'), (1, 'เต็มตัว'), (2, 'ใบหน้า')], s.a3dFrame, (v) => s.a3dFrame = v),
        _head('ความละเอียด (ภาพสวยขึ้น = หนักขึ้น)'),
        _chips(const [(0, 'เบา'), (1, 'กลาง'), (2, 'สวย')], s.a3dQ, (v) => s.a3dQ = v),
        _head('ความลื่น'),
        _chips(const [(15, '15 ภาพ/วินาที'), (24, '24'), (30, '30'), (60, '60')], s.a3dFps, (v) => s.a3dFps = v),
      ]);
}
