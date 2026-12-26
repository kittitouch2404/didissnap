// ทดสอบตัวแฟลช ESP32: ตรวจไฟล์ (ทำทุกครั้ง) + อัปโหลดจริงเข้า ESP32 จำลอง (QEMU · ตั้ง QEMU_PORT, CYD_APP, CYD_FULL)
import 'dart:io';
import 'dart:typed_data';

import 'package:didissnap/data/esp_flasher.dart';
import 'package:flutter_test/flutter_test.dart';

class TcpPort implements EspPort {
  TcpPort(this.s) : input = s.asBroadcastStream();
  final Socket s;
  @override
  final Stream<List<int>> input;
  @override
  Future<bool> write(Uint8List b) async {
    s.add(b);
    await s.flush();
    return true;
  }

  @override
  Future<void> lines({required bool dtr, required bool rts}) async {}
  @override
  Future<void> baud(int v) async {}
}

void main() {
  String err(List<int> b) {
    try {
      EspImage.parse(Uint8List.fromList(b));
      return '';
    } on EspFail catch (e) {
      return '$e';
    }
  }

  Uint8List app({int chip = 0, bool desc = true}) {
    final b = Uint8List(0x2000);
    b[0] = 0xE9;
    b[12] = chip;
    if (desc) b.setAll(32, const [0x32, 0x54, 0xCD, 0xAB]);
    return b;
  }

  test('ตรวจไฟล์', () {
    expect(EspImage.parse(app()).kind, EspKind.app);
    expect(err(app(chip: 9)), contains('ESP32-S3'));
    expect(err(app(chip: 5)), contains('ESP32-C3'));
    expect(err(app(desc: false)), contains('bootloader'));
    expect(err([0x50, 0x4B, ...List.filled(0x2000, 0)]), contains('zip'));
    expect(err(List.filled(0x2000, 7)), contains('ไม่ใช่เฟิร์มแวร์'));
    final full = Uint8List(4 << 20)..fillRange(0, 4 << 20, 0xFF);
    full.setAll(0x1000, app(desc: false).sublist(0, 64));
    full.setAll(0x8000, const [0xAA, 0x50]);
    full.setAll(0x10000, app());
    final f = EspImage.parse(full);
    expect((f.kind, f.data.length), (EspKind.full, 0x12000));
  });

  test('ช่องโปรแกรมที่บูต', () {
    const o0 = EspPart(0, 0x10, 0x10000, 0x140000, 'app0'), o1 = EspPart(0, 0x11, 0x150000, 0x140000, 'app1');
    expect(EspPart.boot(const [o0, o1], const [1, 0xFFFFFFFF]), o0);
    expect(EspPart.boot(const [o0, o1], const [1, 2]), o1);
    expect(EspPart.boot(const [o0, o1], const [3, 2]), o0);
    expect(EspPart.boot(const [o0], const [0xFFFFFFFF, 0xFFFFFFFF]), o0);
    expect(EspPart.boot(const [], const []), null);
  });

  final port = int.tryParse(Platform.environment['QEMU_PORT'] ?? '');
  test('อัปโหลดเข้า ESP32 จำลอง', () async {
    final app = EspImage.parse(await File(Platform.environment['CYD_APP']!).readAsBytes());
    final full = EspImage.parse(await File(Platform.environment['CYD_FULL']!).readAsBytes());
    final s = await Socket.connect('127.0.0.1', port!);
    s.setOption(SocketOption.tcpNoDelay, true);
    final p = TcpPort(s);
    final steps = <EspStep>[];
    Future<void> go(EspImage i) async {
      final sw = Stopwatch()..start();
      await EspFlasher(p, fast: int.parse(Platform.environment['QEMU_BAUD'] ?? '115200'), onStep: (a, _) => steps.isEmpty || steps.last != a ? steps.add(a) : null, log: (l) => stdout.writeln('FLASH $l')).run(i);
      stdout.writeln('FLASH ${i.kind.name} ok ${sw.elapsedMilliseconds}ms');
    }

    // จอเปล่า: ไฟล์โปรแกรมอย่างเดียวต้องบอกให้ลงแบบเต็ม
    await expectLater(go(app), throwsA(isA<EspFail>().having((e) => e.msg, 'msg', contains('ลงใหม่ทั้งหมด'))));
    await go(full);
    await go(app);
    expect(steps.last, EspStep.done);
    s.destroy();
  }, skip: port == null ? 'ไม่มี QEMU' : false, timeout: const Timeout(Duration(minutes: 8)));
}
