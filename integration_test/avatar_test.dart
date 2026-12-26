// ทดสอบตัวเรนเดอร์ 3D บนเครื่องจำลอง (CI): เปิดโมเดล → ต้องวาดออกมาจริง ปิดแล้วเปิดใหม่ได้
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const ch = MethodChannel('didissnap/avatar');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<Map<String, dynamic>> run(WidgetTester t, String asset, int frame) async {
    final b = await rootBundle.load(asset);
    final f = File('${Directory.systemTemp.path}/${asset.split('/').last}');
    await f.writeAsBytes(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes), flush: true);
    final sw = Stopwatch()..start();
    final id = await ch.invokeMethod<int>('open', {'path': f.path, 'force': true, 'w': 640, 'h': 360, 'tex': 1024, 'msaa': false, 'uh': 562.0, 'frame': frame});
    expect(id! >= 0, true);
    await t.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: Texture(textureId: id)));
    var m = <String, dynamic>{};
    var okAt = 0;
    for (var i = 0; i < 600; i++) {
      await ch.invokeMethod<void>('set', {'mood': ['ok', 'go', 'red', 'hot', 'idle'][(i ~/ 20) % 5], 'lean': (i % 40) / 20 - 1, 'talk': 1.0});
      await t.pump(const Duration(milliseconds: 16));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      m = await ch.invokeMapMethod<String, dynamic>('info', {'cover': i % 10 == 0}) ?? {};
      if (m['state'] == 'err') break;
      if (m['state'] == 'ok' && okAt == 0) okAt = sw.elapsedMilliseconds;
      if (okAt > 0 && sw.elapsedMilliseconds - okAt > 9000) break;
    }
    // ignore: avoid_print
    print('AVATAR $asset frame=$frame load=${okAt}ms $m');
    await ch.invokeMethod<void>('close');
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    return m;
  }

  for (final (a, fr) in const [('assets/t1.vrm', 0), ('assets/t1.vrm', 2), ('assets/t0.vrm', 0), ('assets/t0.vrm', 1), ('assets/t2.vrm', 0), ('assets/t2.vrm', 1), ('assets/t2.vrm', 2), ('assets/fox.glb', 0)]) {
    testWidgets('$a $fr', (t) async {
      final m = await run(t, a, fr);
      expect(m['state'], 'ok', reason: '${m['msg']}');
      expect((m['cover'] as int) > 2, true, reason: 'cover ${m['cover']}');
    });
  }
}
