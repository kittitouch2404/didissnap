/// จับว่า "ส่วนวาดภาพค้าง" ไหม: ฝั่ง Android ถามทุก 2 วิ (ping) · ทุกเฟรมที่วาดเสร็จเรียก frame()
///  แอปถูกบัง / อยู่เบื้องหลัง = ไม่มีเฟรมเป็นเรื่องปกติ → เริ่มนับใหม่ ไม่ใช่ค้าง
///  (เดิมนับรวม: ไปเปิดแอปอื่นนานเกิน 10 วิ แล้วกดโฮมกลับมา ถูกมองว่าจอค้าง → แอปเริ่มใหม่เอง)
class DrawWatch {
  bool _asked = false;
  int _askAt = 0, _frameAt = 0;

  /// คืน: กี่ ms แล้วที่ไม่มีเฟรมใหม่ (0 = ปกติ)
  int ping(int now, {required bool visible}) {
    if (!visible) {
      _asked = false;
      return 0;
    }
    if (!_asked) _frameAt = now;
    final stall = _asked && _frameAt < _askAt ? now - _frameAt : 0;
    _asked = true;
    _askAt = now;
    return stall;
  }

  void frame(int now) => _frameAt = now;
}
