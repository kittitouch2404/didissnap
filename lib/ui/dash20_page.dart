// dash20_page.dart — หน้าปัด Didi 1 แบบ เต็มหน้าเกจ (ตัววาดจากไฟล์ Didi Monitor ของผู้ใช้ · ค่าจาก Superlink ของแอป)
//  กดค้างที่ช่องค่า = เลือกค่าอื่นของแอปได้ทุกค่า
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/app_log.dart';
import '../data/dash20.dart' show kDashFixed;
import '../data/hub.dart';
import '../data/services.dart';
import '../data/skin.dart';
import '../i18n.dart';
import '../settings.dart';
import 'drive3d_page.dart' show driveValues;
import 'lap_dash.dart' show pickDashValue;
import 'live.dart';
import 'pixel_page.dart' show PixelLink;

/// ช่องที่ผู้ใช้เลือกค่าเอง → ตัวแปรใหม่ในตัววาด (u0, u1, …) · คืน (ช่อง → ตัวแปร, นิยามตัวแปร, ค่าที่ต้องส่งเพิ่ม)
({Map<String, String> slots, Map<String, String> fix, Map<String, List<Object>> vars, Map<String, GMetric> src}) dash20Slots(Map<String, dynamic> preset, AppSettings s, String page) {
  final slots = {for (final e in preset.entries) e.key: '${e.value}'};
  final vars = <String, List<Object>>{}, src = <String, GMetric>{}, fix = <String, String>{};
  for (var i = 0; i < 20 + kDashFixed.length; i++) {
    final id = s.pageSlot(page, i);
    if (!id.startsWith('m:')) continue;
    for (final m in kGMetrics) {
      if (m.name != id.substring(2) || !metricOn(m, s)) continue;
      final (l, u, lo, hi) = gInfo(m, s);
      vars['u$i'] = [l.toUpperCase(), u, lo, hi <= lo ? lo + 1 : hi, gDec(m, s), l];
      src['u$i'] = m;
      i >= 20 ? fix[kDashFixed[i - 20]] = 'u$i' : slots['$i'] = 'u$i';
    }
  }
  return (slots: slots, fix: fix, vars: vars, src: src);
}

class Dash20View extends StatefulWidget {
  const Dash20View({super.key, required this.data, required this.hub});
  final SkinData data;
  final DataHub hub;
  @override
  State<Dash20View> createState() => _Dash20ViewState();
}

class _Dash20ViewState extends State<Dash20View> {
  AppSettings get s => widget.hub.settings;
  int get _face => (widget.data.json['face'] as num?)?.toInt() ?? 1;
  String get _mode => 'd20x$_face';
  String get _page => 'skin:${widget.data.id}';
  String _err = '', _engine = '', _sig = '';
  bool _ready = false;
  int _try = 0;
  Timer? _slow;
  DateTime _sent = DateTime.fromMillisecondsSinceEpoch(0);
  List<(int, Rect)> _hits = const [];
  Map<String, GMetric> _src = const {};
  late final void Function(Map<String, dynamic>) _cb = _msg;

  @override
  void initState() {
    super.initState();
    PixelLink.listen(_mode, _cb);
    PixelLink.editing.addListener(_edit);
    SkinStore.dashEngineFile().then((f) {
      if (!mounted) return;
      setState(() => f == null ? _err = 'ไม่พบตัววาดหน้าปัดในเครื่องนี้\nนำเข้าไฟล์ Didi Monitor (.apk / .zip) ใหม่ที่ ตั้งค่า → หน้าปัด → นำเข้าสกิน' : _engine = f.path);
      _wait();
    });
  }

  @override
  void dispose() {
    _slow?.cancel();
    PixelLink.editing.removeListener(_edit);
    PixelLink.unlisten(_mode, _cb);
    super.dispose();
  }

  void _wait() {
    _slow?.cancel();
    if (!PixelLink.supported || _engine.isEmpty) return;
    _slow = Timer(const Duration(seconds: 20), () {
      if (mounted && !_ready && PixelLink.editing.value == 0) setState(() => _err = PixelLink.why(const {'t': 'nogl'}));
    });
  }

  void _edit() {
    if (!mounted) return;
    setState(() => _ready = false);
    if (PixelLink.editing.value == 0) _wait();
  }

  void _msg(Map<String, dynamic> m) {
    if (!mounted) return;
    switch (m['t']) {
      case 'ready':
        _slow?.cancel();
        _sig = '';
        setState(() => _ready = true);
      case 'hits':
        double n(Object? v) => (v as num).toDouble();
        _hits = [for (final h in (m['h'] as List).whereType<List>()) ((h[0] as num).toInt(), Rect.fromLTWH(n(h[1]), n(h[2]), n(h[3]), n(h[4])))];
      case 'err':
        AppLog.i('หน้าปัด Didi $_face: ${m['m']}');
      case 'nogl' || 'gone':
        _slow?.cancel();
        AppLog.i('หน้าปัด Didi $_face: ${m['t']} ${m['m'] ?? ''}');
        setState(() {
          _ready = false;
          _err = m['t'] == 'gone' ? 'จอนี้แรมไม่พอ หน้านี้ถูกปิดไป' : PixelLink.why(m);
        });
    }
  }

  void _push(Frame f) {
    if (!_ready) return;
    final c = dash20Slots((widget.data.json['face20'] as Map?)?.cast<String, dynamic>() ?? const {}, s, _page);
    final j = jsonEncode({'face': _face, 'slots': c.slots, 'fix': c.fix, 'vars': c.vars, 'red': s.redline});
    if (j != _sig) {
      _sig = j;
      _src = c.src;
      PixelLink.js(_mode, 'D20.set($j)');
    }
    final on = f.link == LinkState.connected;
    final v = on ? driveValues(widget.hub, f) : <String, num>{};
    if (on) {
      if (f.gear == 'N') v['gear'] = 0;
      if (f.gear == 'R') v['gear'] = -1;
      _src.forEach((k, m) {
        final x = gVal(m, widget.hub.data, s);
        if (x != null && x.isFinite) v[k] = x;
      });
    }
    PixelLink.js(_mode, 'D20.live($on,${jsonEncode(v)})');
  }

  Future<void> _pick(Offset p, Size z) async {
    final k = math.min(z.width / 1280, z.height / 600);
    final q = Offset((p.dx - (z.width - 1280 * k) / 2) / k, (p.dy - (z.height - 600 * k) / 2) / k);
    // กรอบซ้อนกัน = เอาอันเล็กสุด (ตรงกับที่กดมากกว่า)
    final l = [for (final e in _hits) if (e.$2.contains(q)) e]..sort((a, b) => (a.$2.width * a.$2.height).compareTo(b.$2.width * b.$2.height));
    if (l.isEmpty) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(duration: Duration(seconds: 2), content: Text('ตรงนี้เปลี่ยนค่าไม่ได้ — กดค้างที่ตัวเลขช่องอื่น (รอบเครื่อง / เข็มที่มีสเกลพิมพ์ไว้ เปลี่ยนไม่ได้)')));
      return;
    }
    final i = l.first.$1;
    unawaited(HapticFeedback.mediumImpact());
    final v = await pickDashValue(context, widget.hub, s.pageSlot(_page, i), reset: true, lap: false);
    if (v != null) s.setPageSlot(_page, i, v);
  }

  Widget _note(String t, {bool retry = false}) => Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xE6151210), borderRadius: BorderRadius.circular(8)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(t, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.4)),
            if (retry)
              TextButton(
                  onPressed: () {
                    setState(() {
                      _err = '';
                      _ready = false;
                      _try++;
                    });
                    _wait();
                  },
                  child: const Text('ลองอีกครั้ง')),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final show = PixelLink.supported && _engine.isNotEmpty && _err.isEmpty && PixelLink.editing.value == 0;
    final body = ColoredBox(
      color: const Color(0xFF060910),
      child: Stack(fit: StackFit.expand, children: [
        if (show)
          IgnorePointer(
              child: AndroidView(key: ValueKey('$_mode$_try'), viewType: 'didissnap/pixel', creationParams: '$_mode|$_engine', creationParamsCodec: const StandardMessageCodec())),
        if (show && !_ready) _note('กำลังโหลดหน้าปัด...'),
        if (_err.isNotEmpty) _note(_err, retry: _engine.isNotEmpty),
        if (!PixelLink.supported) _note('หน้านี้ใช้ได้บนจอแอนดรอยด์'),
      ]),
    );
    return LayoutBuilder(
      builder: (_, box) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: (d) => _pick(d.localPosition, box.biggest),
        child: LiveBuilder(
          hub: widget.hub,
          builder: (_, f) {
            final now = DateTime.now();
            if (now.difference(_sent).inMilliseconds.abs() >= 66) {
              _sent = now;
              _push(f);
            }
            return body;
          },
        ),
      ),
    );
  }
}
