/// Custom PID แบบ Torque: ผู้ใช้ตั้งคำสั่ง + สูตรเอง (ใช้ได้กับ Mode 01 / 21 / 22 และ header ของกล่องอื่น)
class CustomPid {
  CustomPid(Map<String, dynamic> m)
      : on = m['on'] == true,
        name = (m['name'] as String?) ?? '',
        unit = (m['unit'] as String?) ?? '',
        hdr = (m['hdr'] as String?) ?? '',
        cmd = (m['cmd'] as String?) ?? '',
        formula = (m['f'] as String?) ?? 'A',
        lo = (m['lo'] as num?)?.toDouble() ?? 0,
        hi = (m['hi'] as num?)?.toDouble() ?? 100,
        dec = (m['dec'] as num?)?.toInt() ?? 1;

  bool on;
  String name, unit;

  /// header (CAN 11 บิต) เช่น 7E1 = กล่องเกียร์  ว่าง = 7DF (ถามทุกกล่อง/เครื่องยนต์)
  String hdr;

  /// คำสั่งเต็ม hex เช่น 015C, 221234, 2101
  String cmd;

  /// สูตร: A B C D ... = ไบต์ข้อมูลหลัง echo ของคำสั่ง, ใช้ + - * / ( ) ได้, {A:7} = บิตที่ 7 ของ A
  String formula;
  double lo, hi;
  int dec;

  bool get valid => on && name.trim().isNotEmpty && cleanHex(cmd).length >= 4;
  String get label => name.trim().isEmpty ? 'CUSTOM' : name.trim().toUpperCase();

  Map<String, dynamic> toJson() => {
        'on': on, 'name': name, 'unit': unit, 'hdr': hdr, 'cmd': cmd,
        'f': formula, 'lo': lo, 'hi': hi, 'dec': dec,
      };

  static String cleanHex(String s) => s.toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), '');
}

/// header ที่พิมพ์ → ค่า 16 บิตที่ส่งให้ C3
/// '' / 7DF = 0 (ถามเครื่องยนต์ปกติ) · 3 หลัก = CAN 11 บิต เช่น 7E1
/// 8 หลัก 18DAxxF1 = CAN 29 บิต (Honda HDS / ISO) → 0xF0xx · อื่น ๆ = null (ใช้ไม่ได้)
int? encodeHdr(String h) {
  h = CustomPid.cleanHex(h);
  if (h.isEmpty || h == '7DF') return 0;
  if (h.length == 3) return int.parse(h, radix: 16);
  if (h.length == 8 && h.startsWith('18DA') && h.endsWith('F1')) return 0xF000 | int.parse(h.substring(4, 6), radix: 16);
  return null;
}

/// คิดสูตรแบบ Torque  คืน null ถ้าสูตรผิดหรือไบต์ไม่พอ
double? evalFormula(String f, List<int> b) {
  try {
    final p = _Parser(f.toUpperCase().replaceAll(' ', ''), b);
    final v = p.expr();
    if (p.i != p.s.length || v.isNaN || v.isInfinite) return null;
    return v;
  } catch (_) {
    return null;
  }
}

class _Parser {
  _Parser(this.s, this.b);
  final String s;
  final List<int> b;
  int i = 0;

  String? get _c => i < s.length ? s[i] : null;

  double expr() {
    var v = term();
    while (_c == '+' || _c == '-') {
      final op = s[i++];
      final r = term();
      v = op == '+' ? v + r : v - r;
    }
    return v;
  }

  double term() {
    var v = unary();
    while (_c == '*' || _c == '/') {
      final op = s[i++];
      final r = unary();
      v = op == '*' ? v * r : v / r;
    }
    return v;
  }

  double unary() {
    if (_c == '-') {
      i++;
      return -unary();
    }
    if (_c == '+') {
      i++;
      return unary();
    }
    return atom();
  }

  int _byte(String ch) {
    // A..Z = ไบต์ 0-25 · AA..AZ = 26-51 (แบบ Torque)
    final k = ch.length == 2 && ch[0] == 'A' ? 26 + ch.codeUnitAt(1) - 65 : (ch.length == 1 ? ch.codeUnitAt(0) - 65 : -1);
    if (k < 0 || k >= b.length) throw const FormatException('byte');
    return b[k];
  }

  double atom() {
    final c = _c;
    if (c == null) throw const FormatException('end');
    if (c == '(') {
      i++;
      final v = expr();
      if (_c != ')') throw const FormatException(')');
      i++;
      return v;
    }
    if (c == '{') {
      // {A:7} = บิต
      final e = s.indexOf('}', i);
      if (e < 0) throw const FormatException('}');
      final inner = s.substring(i + 1, e).split(':');
      i = e + 1;
      final bit = int.parse(inner[1].trim());
      return ((_byte(inner[0].trim().toUpperCase()) >> bit) & 1).toDouble();
    }
    // ฟังก์ชัน: SIGNED(x) = มีเครื่องหมาย 8 บิต · S16(x) = 16 บิต (แปลงมาจาก Torque)
    final fn = RegExp(r'([A-Z][A-Z0-9]+)\(').matchAsPrefix(s, i);
    if (fn != null) {
      i = fn.end;
      final v = expr();
      if (_c != ')') throw const FormatException(')');
      i++;
      return switch (fn.group(1)) {
        'SIGNED' => v >= 128 ? v - 256 : v,
        'S16' => v >= 32768 ? v - 65536 : v,
        _ => throw const FormatException('fn'),
      };
    }
    // ไบต์ที่ 27 ขึ้นไปแบบ Torque: AA = ไบต์ 26 ... AZ = 51
    final aa = RegExp(r'A([A-Z])(?![A-Z0-9(])').matchAsPrefix(s, i);
    if (aa != null) {
      i = aa.end;
      final k = 26 + aa.group(1)!.codeUnitAt(0) - 65;
      if (k >= b.length) throw const FormatException('byte');
      return b[k].toDouble();
    }
    if (RegExp(r'[A-Z]').hasMatch(c)) {
      i++;
      return _byte(c).toDouble();
    }
    final m = RegExp(r'\d+(\.\d+)?').matchAsPrefix(s, i);
    if (m == null) throw const FormatException('num');
    i = m.end;
    return double.parse(m.group(0)!);
  }
}

/// PID มาตรฐาน SAE J1979 สำหรับเครื่องเทอร์โบ / ไดเร็กอินเจ็กชัน (เช่น Civic FC / FE 1.5T)
/// (ชื่อ, คำอธิบาย, PID, คำสั่ง, สูตร, หน่วย, lo, hi, ทศนิยม)
const kStdTurbo = [
  ('BOOST CMD', 'บูสที่กล่องสั่ง', 0x70, '0170', '((B*256+C)*0.03125-101.3)/100', 'bar', -1.0, 2.0, 2),
  ('BOOST ACT', 'บูสจริง (เซนเซอร์บูส)', 0x70, '0170', '((D*256+E)*0.03125-101.3)/100', 'bar', -1.0, 2.0, 2),
  ('RAIL PRESS', 'แรงดันรางหัวฉีด (DI)', 0x23, '0123', '(A*256+B)/100', 'MPa', 0.0, 25.0, 1),
  ('RAIL ABS', 'แรงดันรางหัวฉีด absolute', 0x59, '0159', '(A*256+B)/100', 'MPa', 0.0, 25.0, 1),
  ('WG CMD', 'เวสต์เกตที่สั่ง', 0x72, '0172', 'B*100/255', '%', 0.0, 100.0, 0),
  ('WG POS', 'เวสต์เกตจริง', 0x72, '0172', 'C*100/255', '%', 0.0, 100.0, 0),
  ('TURBO IN', 'แรงดันก่อนเทอร์โบ', 0x6F, '016F', 'B', 'kPa', 0.0, 255.0, 0),
  ('OIL TEMP', 'อุณหภูมิน้ำมันเครื่อง', 0x5C, '015C', 'A-40', '°C', 40.0, 140.0, 0),
  ('ETHANOL', 'เปอร์เซ็นต์เอทานอลในน้ำมัน', 0x52, '0152', 'A*100/255', '%', 0.0, 100.0, 0),
  ('TQ DEMAND', 'แรงบิดที่คนขับต้องการ', 0x61, '0161', 'A-125', '%', 0.0, 100.0, 0),
  ('TQ ACTUAL', 'แรงบิดจริง', 0x62, '0162', 'A-125', '%', 0.0, 100.0, 0),
];

/// ช่อง Custom ที่ตั้งเป็นค่ามาตรฐานตัวที่ i ไว้ (-1 = ไม่มี)
int stdSlotOf(List<CustomPid> cs, int i) {
  final t = kStdTurbo[i];
  for (var k = 0; k < cs.length; k++) {
    final c = cs[k];
    if (c.on && CustomPid.cleanHex(c.cmd) == t.$4 && c.formula == t.$5) return k;
  }
  return -1;
}

CustomPid stdTurboPid(int i) {
  final t = kStdTurbo[i];
  return CustomPid({'on': true, 'name': t.$1, 'unit': t.$6, 'hdr': '', 'cmd': t.$4, 'f': t.$5, 'lo': t.$7, 'hi': t.$8, 'dec': t.$9});
}
