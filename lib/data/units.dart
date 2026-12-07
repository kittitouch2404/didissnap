// units.dart — แปลงหน่วยตอนแสดงผล (เมตริก / อิมพีเรียล / กำหนดเอง · แยกรายค่าได้)
//  ข้อมูลในแอป / ไฟล์ log / CSV / ส่งพิท เก็บหน่วยเดิม (°C, kPa/bar, km/h, V, AFR/λ) เสมอ
//  แปลงเฉพาะตอนโชว์: หน้า Live data, ตาราง, กราฟ, จอแข่ง, MultiLog (ตอนเปิดไฟล์)
//  ทุกการแปลงเป็นเส้นตรง: ค่าใหม่ = ค่าเดิม × k + b

import '../settings.dart';

enum UCat { temp, press, speed, volt, afr }

/// ตัวเลือกของแต่ละหมวด ('' = หน่วยเดิม)
const kUnitOpts = <UCat, List<(String, String)>>{
  UCat.temp: [('', '°C'), ('F', '°F')],
  UCat.press: [('', 'เดิม (bar / kPa)'), ('kPa', 'kPa'), ('bar', 'bar'), ('psi', 'psi'), ('hPa', 'hPa')],
  UCat.speed: [('', 'km/h'), ('mph', 'mph')],
  UCat.volt: [('', 'V'), ('mV', 'mV')],
  UCat.afr: [('', 'เดิม (AFR / λ ตามชื่อค่า)'), ('AFR', 'AFR'), ('LAMBDA', 'λ (Lambda)')],
};

const kUnitCatName = <UCat, String>{
  UCat.temp: 'อุณหภูมิ',
  UCat.press: 'แรงดัน (Boost / MAP)',
  UCat.speed: 'ความเร็ว',
  UCat.volt: 'แรงดันไฟ',
  UCat.afr: 'ส่วนผสม (AFR / Lambda)',
};

/// ค่านี้อยู่หมวดไหน (ดูจากหน่วยเดิม / ชื่อ) · null = ไม่แปลง
UCat? unitCat(String name, String unit) {
  final n = name.toUpperCase();
  if (n == 'LAMBDA' || n.startsWith('AFR') || n == 'AFRT' || n == 'AFRERR') return UCat.afr;
  switch (unit.trim()) {
    case '°C':
      return UCat.temp;
    case 'kPa':
    case 'bar':
    case 'psi':
    case 'hPa':
      return UCat.press;
    case 'km/h':
      return UCat.speed;
    case 'V':
      return UCat.volt;
  }
  return null;
}

class UConv {
  const UConv(this.unit, this.k, this.b, this.dec);
  final String unit;
  final double k, b;
  final int dec;
  double? call(double? v) => v == null ? null : v * k + b;
  double raw(double v) => v * k + b;
}

const _kpa = {'kPa': 1.0, 'bar': 100.0, 'psi': 6.894757, 'hPa': 0.1};

/// การแปลงของค่า name (หน่วยเดิม unit, ทศนิยมเดิม dec) · null = แสดงตามเดิม
///  ตั้งทศนิยมแยกรายค่าไว้ (หน้าหน่วย → ทศนิยม) = ใช้จำนวนนั้นแทน (แม้ไม่ได้เปลี่ยนหน่วย)
UConv? unitConv(String name, String unit, int dec, AppSettings s) {
  final c = _unitConv(name, unit, dec, s);
  final d = s.decOverrides[name];
  if (d == null) return c;
  return UConv(c?.unit ?? unit, c?.k ?? 1, c?.b ?? 0, d);
}

/// ทศนิยมที่โชว์ของค่าที่ไม่แปลงหน่วย (หน้าจูน / ตาราง Live data)
int decOf(String name, int def, AppSettings s) => s.decOverrides[name] ?? def;

UConv? _unitConv(String name, String unit, int dec, AppSettings s) {
  final c = unitCat(name, unit);
  if (c == null) return null;
  final to = s.unitOf(name, c);
  if (to.isEmpty) return null;
  switch (c) {
    case UCat.temp:
      return to == 'F' ? const UConv('°F', 1.8, 32, 0) : null;
    case UCat.speed:
      return to == 'mph' ? UConv('mph', 0.621371, 0, dec) : null;
    case UCat.volt:
      return to == 'mV' ? const UConv('mV', 1000, 0, 0) : null;
    case UCat.press:
      final from = _kpa[unit.trim()];
      final t = _kpa[to];
      if (from == null || t == null || unit.trim() == to) return null;
      final dd = switch (to) { 'bar' => 2, 'psi' => 1, _ => 0 };
      return UConv(to, from / t, 0, dd);
    case UCat.afr:
      final st = s.afrStoich10 / 10;
      final n = name.toUpperCase();
      final isLam = n == 'LAMBDA';
      if (to == 'LAMBDA' && !isLam) return UConv('λ', 1 / st, 0, n == 'AFRERR' ? 3 : 2);
      if (to == 'AFR' && isLam) return UConv('AFR', st, 0, 1);
      return null;
  }
}
