import 'package:flutter_test/flutter_test.dart';

import 'package:didissnap/data/draw_watch.dart';

void main() {
  test('วาดปกติ = 0 · วาดไม่ออกตอนอยู่หน้าจอ = นับ', () {
    final w = DrawWatch();
    var t = 1000;
    for (var i = 0; i < 5; i++, t += 2000) {
      expect(w.ping(t, visible: true), 0);
      w.frame(t + 16);
    }
    for (var i = 1; i <= 8; i++, t += 2000) {
      w.ping(t, visible: true); // ไม่มีเฟรมออกอีกเลย
    }
    expect(w.ping(t, visible: true), greaterThan(10000));
  });

  test('ถูกบัง 5 นาทีแล้วกลับมา = ไม่ใช่จอค้าง', () {
    final w = DrawWatch();
    var t = 0;
    w.ping(t, visible: true);
    w.frame(t + 16);
    for (var i = 0; i < 150; i++) {
      expect(w.ping(t += 2000, visible: false), 0);
    }
    expect(w.ping(t += 2000, visible: true), 0);
    expect(w.ping(t += 2000, visible: true), lessThan(3000)); // เฟรมแรกช้านิดหน่อยก็ยังไม่ถึงเกณฑ์ 6 วิ
  });
}
