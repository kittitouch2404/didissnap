import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'live.dart' show Smooth;

import 'launcher_home.dart' show lnGauge;

// Didi Launcher: หน้าปัดย่อสำหรับแบ่งจอ (หน้าต่างแยก MiniDashActivity · entrypoint miniMain)
//  ไม่ต่อรถเอง — อ่านค่าที่หน้าหลักส่งมา (MiniBus) 10 ครั้ง/วินาที แล้ววาดให้พอดีช่องแบ่งจอ

const _bg = Color(0xFF0D0F12);
const _cell = Color(0xFF171A1F);
const _ink = Color(0xFFF2F2F2);
const _mute = Color(0xFF9AA3AD);
const _font = 'KanitUI';
const _ch = MethodChannel('didissnap/mini');

TextStyle _t(double size, {Color c = _ink, FontWeight w = FontWeight.w400}) =>
    TextStyle(fontFamily: _font, fontSize: size, color: c, fontWeight: w, height: 1.1);

class MiniDashApp extends StatelessWidget {
  const MiniDashApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Didi หน้าปัดย่อ',
        theme: ThemeData.dark(useMaterial3: true).copyWith(scaffoldBackgroundColor: _bg),
        home: const _MiniDash(),
      );
}

class _MiniDash extends StatefulWidget {
  const _MiniDash();
  @override
  State<_MiniDash> createState() => _MiniDashState();
}

class _MiniDashState extends State<_MiniDash> with SingleTickerProviderStateMixin {
  Timer? _timer;
  late final Ticker _frame;
  final _needle = Smooth();
  Duration _lastT = Duration.zero;
  Map<String, dynamic> _d = const {};
  bool _old = false; // หน้าหลักหยุดส่งค่า: ห้ามโชว์ค่าเก่าเหมือนเป็นค่าสด

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) => _poll());
    // เข็มวิ่งลื่นทุกเฟรมจอ (ค่าเข้ามา 10 ครั้ง/วินาที)
    _frame = createTicker((e) {
      final dt = ((e - _lastT).inMicroseconds / 1e6).clamp(0.0, 0.1);
      _lastT = e;
      final g = (_d['g'] as Map?) ?? const {};
      _needle.step(_n(g['f']), dt, 20);
      if (mounted) setState(() {});
    })..start();
  }

  Future<void> _poll() async {
    try {
      var s = await _ch.invokeMethod<String>('get') ?? '';
      if (s.isEmpty || !mounted) return;
      _old = s.startsWith('!');
      if (_old) s = s.substring(1);
      final m = jsonDecode(s);
      if (m is Map<String, dynamic>) _d = m;
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    _frame.dispose();
    super.dispose();
  }

  double _n(Object? v) => v is num ? v.toDouble() : 0;

  @override
  Widget build(BuildContext context) {
    final g = (_d['g'] as Map?) ?? const {};
    final b = (_d['b'] as Map?) ?? const {};
    final tiles = (_d['tl'] as List?) ?? const [];
    final conn = _old ? 0 : _d['c'] ?? 0;
    final gauge = FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: 400,
        height: 400,
        child: lnGauge((_d['st'] as num?)?.toInt() ?? 0, '${g['t'] ?? '—'}', '${g['u'] ?? ''}', _needle.x.clamp(0.0, 1.0), _n(g['rf']), _n(g['lo']),
            _n(g['hi']), _n(g['red']), center: '${b['t'] ?? ''}', centerUnit: '${b['u'] ?? ''}'),
      ),
    );
    Widget big() => FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('${b['t'] ?? '—'}', style: _t(84, w: FontWeight.w500)),
            const SizedBox(width: 8),
            Text('${b['u'] ?? ''}', style: _t(22, c: _mute)),
          ]),
        );
    Widget tile(int i) {
      final m = i < tiles.length && tiles[i] is Map ? tiles[i] as Map : const {};
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
        decoration: BoxDecoration(color: _cell, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${m['l'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(13, c: _mute)),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '${m['t'] ?? '—'}', style: _t(28, w: FontWeight.w500)),
              if ('${m['u'] ?? ''}'.isNotEmpty) TextSpan(text: ' ${m['u']}', style: _t(14, c: _mute)),
            ])),
          ),
        ]),
      );
    }

    Widget grid() => Column(children: [
          for (var r = 0; r < 2; r++) ...[
            if (r == 1) const SizedBox(height: 8),
            Expanded(
              child: Row(children: [
                Expanded(child: tile(r * 2)),
                const SizedBox(width: 8),
                Expanded(child: tile(r * 2 + 1)),
              ]),
            ),
          ],
        ]);
    final top = Row(children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: conn == 2 ? const Color(0xFF3DDC84) : conn == 1 ? const Color(0xFFFFB300) : const Color(0xFF5B636D)),
      ),
      const SizedBox(width: 8),
      Text(_old ? 'ค่าหยุดอัปเดต' : conn == 2 ? 'Superlink' : conn == 1 ? 'กำลังเชื่อมต่อ…' : 'ยังไม่เชื่อมต่อ', style: _t(13, c: _mute)),
      const Spacer(),
      IconButton(
        tooltip: 'หน้าหลัก',
        icon: const Icon(Icons.home_outlined, color: _mute),
        onPressed: () => _ch.invokeMethod<bool>('home').then((_) {}, onError: (_) {}),
      ),
    ]);
    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          Opacity(opacity: _old ? 0.25 : 1, child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: _d.isEmpty
              ? Column(children: [
                  top,
                  Expanded(child: Center(child: Text('เปิด Didi Launcher ไว้เพื่อรับค่ารถ', style: _t(16, c: _mute)))),
                ])
              : LayoutBuilder(builder: (_, box) {
                  final tall = box.maxWidth < box.maxHeight * 1.15;
                  if (tall) {
                    // ช่องแบ่งจอแนวตั้ง / ครึ่งจอ: เกจบน · ตัวเลขใหญ่ · 4 ช่องล่าง
                    return Column(children: [
                      top,
                      Expanded(flex: 5, child: gauge),
                      SizedBox(height: 70, child: big()),
                      const SizedBox(height: 8),
                      Expanded(flex: 3, child: grid()),
                    ]);
                  }
                  // ช่องกว้าง: เกจซ้าย · ขวาเป็นตัวเลขใหญ่ + 4 ช่อง
                  return Column(children: [
                    top,
                    Expanded(
                      child: Row(children: [
                        Expanded(child: gauge),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(children: [
                            SizedBox(height: 90, child: big()),
                            const SizedBox(height: 8),
                            Expanded(child: grid()),
                          ]),
                        ),
                      ]),
                    ),
                  ]);
                }),
          )),
          if (_old)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _ch.invokeMethod<bool>('main').then((_) {}, onError: (_) {}),
                child: Center(
                  child: Container(
                    margin: const EdgeInsets.all(16),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    decoration: BoxDecoration(color: const Color(0xFF3A2206), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFFF9A4D))),
                    child: Text('ค่าหยุดอัปเดต\nแตะเพื่อเปิด Didi Launcher ใหม่', textAlign: TextAlign.center, style: _t(17, c: const Color(0xFFFFB27A))),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
