import '../platform_info.dart' show kToyota;
import '../i18n.dart' show langEn;
/// ======================================================================
///  คำอธิบายรหัส DTC ภาษาไทย (รหัสมาตรฐาน SAE + รหัสที่พบบ่อยของ Honda / Toyota)
///  รหัสที่ไม่มีในตาราง → บอกระบบที่เกี่ยวจากหมวดของรหัส
/// ======================================================================

const Map<String, String> _fixed = {
  // ---- อากาศ / ส่วนผสม
  'P0100': 'วงจรเซนเซอร์วัดอากาศ (MAF) ผิดปกติ',
  'P0101': 'เซนเซอร์วัดอากาศ (MAF) ค่าไม่สมเหตุผล',
  'P0102': 'เซนเซอร์วัดอากาศ (MAF) สัญญาณต่ำ',
  'P0103': 'เซนเซอร์วัดอากาศ (MAF) สัญญาณสูง',
  'P0105': 'วงจรเซนเซอร์แรงดันท่อร่วมไอดี (MAP) ผิดปกติ',
  'P0106': 'เซนเซอร์ MAP ค่าไม่สมเหตุผล',
  'P0107': 'เซนเซอร์ MAP สัญญาณต่ำ',
  'P0108': 'เซนเซอร์ MAP สัญญาณสูง',
  'P0110': 'วงจรเซนเซอร์อุณหภูมิอากาศเข้า (IAT) ผิดปกติ',
  'P0111': 'เซนเซอร์ IAT ค่าไม่สมเหตุผล',
  'P0112': 'เซนเซอร์ IAT สัญญาณต่ำ',
  'P0113': 'เซนเซอร์ IAT สัญญาณสูง (มักเป็นปลั๊กหลุด/สายขาด)',
  'P0115': 'วงจรเซนเซอร์อุณหภูมิน้ำ (ECT) ผิดปกติ',
  'P0116': 'เซนเซอร์อุณหภูมิน้ำ ค่าไม่สมเหตุผล',
  'P0117': 'เซนเซอร์อุณหภูมิน้ำ สัญญาณต่ำ',
  'P0118': 'เซนเซอร์อุณหภูมิน้ำ สัญญาณสูง (มักเป็นปลั๊กหลุด/สายขาด)',
  'P0120': 'วงจรเซนเซอร์ลิ้นเร่ง (TPS) ผิดปกติ',
  'P0121': 'เซนเซอร์ลิ้นเร่ง (TPS) ค่าไม่สมเหตุผล',
  'P0122': 'เซนเซอร์ลิ้นเร่ง (TPS) สัญญาณต่ำ',
  'P0123': 'เซนเซอร์ลิ้นเร่ง (TPS) สัญญาณสูง',
  'P0125': 'เครื่องร้อนไม่ถึงอุณหภูมิที่ใช้คุมส่วนผสม',
  'P0128': 'เครื่องร้อนช้ากว่าปกติ (เทอร์โมสตัทค้างเปิด)',
  'P0170': 'ระบบปรับส่วนผสม (fuel trim) ผิดปกติ',
  'P0171': 'ส่วนผสมบางเกินไป (ไอดีรั่ว / ปั๊มติ๊กอ่อน / หัวฉีดตัน / MAF สกปรก)',
  'P0172': 'ส่วนผสมหนาเกินไป (หัวฉีดรั่ว / แรงดันน้ำมันสูง / ไส้กรองอากาศตัน)',
  'P0174': 'ส่วนผสมบางเกินไป ฝั่ง 2',
  'P0175': 'ส่วนผสมหนาเกินไป ฝั่ง 2',
  'P0190': 'วงจรเซนเซอร์แรงดันน้ำมันเชื้อเพลิง/รางหัวฉีด ผิดปกติ',
  'P0191': 'เซนเซอร์แรงดันรางหัวฉีด ค่าไม่สมเหตุผล',
  'P0193': 'เซนเซอร์แรงดันรางหัวฉีด สัญญาณสูง',
  'P0217': 'เครื่องร้อนเกิน',
  'P0219': 'รอบเครื่องเกินกำหนด',
  'P0230': 'วงจรปั๊มน้ำมันเชื้อเพลิง ผิดปกติ',
  'P0234': 'บูสต์เทอร์โบเกิน (overboost)',
  'P0299': 'บูสต์เทอร์โบต่ำ (underboost) — ท่อรั่ว / เวสต์เกตค้าง',
  // ---- จุดระเบิด / เซนเซอร์เพลา
  'P0300': 'จุดระเบิดผิดพลาด (misfire) หลายสูบ / ไม่ระบุสูบ',
  'P0325': 'วงจรเซนเซอร์น็อก ผิดปกติ',
  'P0327': 'เซนเซอร์น็อก สัญญาณต่ำ',
  'P0328': 'เซนเซอร์น็อก สัญญาณสูง',
  'P0335': 'เซนเซอร์ข้อเหวี่ยง (CKP) ผิดปกติ',
  'P0336': 'เซนเซอร์ข้อเหวี่ยง (CKP) สัญญาณไม่สมเหตุผล',
  'P0339': 'เซนเซอร์ข้อเหวี่ยง (CKP) สัญญาณขาดเป็นช่วง',
  'P0340': 'เซนเซอร์เพลาลูกเบี้ยว (CMP) ผิดปกติ',
  'P0341': 'เซนเซอร์เพลาลูกเบี้ยว (CMP) สัญญาณไม่สมเหตุผล',
  'P0344': 'เซนเซอร์เพลาลูกเบี้ยว (CMP) สัญญาณขาดเป็นช่วง',
  'P0010': 'วงจรวาล์วแปรผันเพลาลูกเบี้ยว (VVT) ผิดปกติ',
  'P0011': 'จังหวะเพลาลูกเบี้ยวไอดีล่วงหน้าเกิน (VVT / น้ำมันเครื่อง)',
  'P0012': 'จังหวะเพลาลูกเบี้ยวไอดีล่าช้าเกิน (VVT / น้ำมันเครื่อง)',
  'P0016': 'จังหวะเพลาข้อเหวี่ยงกับเพลาลูกเบี้ยวไม่ตรงกัน (โซ่ราวลิ้นยืด/ข้ามฟัน)',
  // ---- ไอเสีย / แคท / EVAP / EGR
  'P0400': 'ระบบ EGR ผิดปกติ',
  'P0401': 'EGR ไหลน้อยเกินไป (ท่อ EGR ตัน)',
  'P0402': 'EGR ไหลมากเกินไป',
  'P0420': 'ประสิทธิภาพแคทาลิติกต่ำ ฝั่ง 1 (แคทเสื่อม / O2 ตัวหลังเสีย)',
  'P0430': 'ประสิทธิภาพแคทาลิติกต่ำ ฝั่ง 2',
  'P0440': 'ระบบไอระเหยน้ำมัน (EVAP) ผิดปกติ',
  'P0441': 'ระบบ EVAP ดูดไอน้ำมันไม่ถูกต้อง (วาล์ว purge)',
  'P0442': 'ระบบ EVAP รั่วเล็กน้อย (ฝาถังน้ำมันปิดไม่สนิท)',
  'P0443': 'วงจรวาล์ว purge ระบบ EVAP ผิดปกติ',
  'P0446': 'วงจรวาล์วระบาย (vent) ระบบ EVAP ผิดปกติ',
  'P0455': 'ระบบ EVAP รั่วมาก (ฝาถังน้ำมันหลวม/ไม่ได้ปิด)',
  'P0456': 'ระบบ EVAP รั่วเล็กมาก',
  'P0457': 'ระบบ EVAP รั่ว (ฝาถังน้ำมันหลวม/หาย)',
  // ---- ความเร็ว / เดินเบา / ไฟ
  'P0500': 'เซนเซอร์ความเร็วรถ (VSS) ผิดปกติ',
  'P0501': 'เซนเซอร์ความเร็วรถ ค่าไม่สมเหตุผล',
  'P0505': 'ระบบควบคุมรอบเดินเบา (IAC) ผิดปกติ',
  'P0506': 'รอบเดินเบาต่ำกว่าที่ควร (ลิ้นปีกผีเสื้อสกปรก)',
  'P0507': 'รอบเดินเบาสูงกว่าที่ควร (ไอดีรั่ว / ลิ้นปีกผีเสื้อสกปรก)',
  'P0560': 'แรงดันไฟระบบผิดปกติ',
  'P0562': 'แรงดันไฟระบบต่ำ (แบต / ไดชาร์จ)',
  'P0563': 'แรงดันไฟระบบสูง (ตัวคุมไฟไดชาร์จ)',
  // ---- กล่อง / เกียร์
  'P0600': 'การสื่อสารภายในกล่อง ECU ผิดปกติ',
  'P0601': 'หน่วยความจำกล่อง ECU ผิดพลาด',
  'P0603': 'หน่วยความจำ KAM ของ ECU ผิดพลาด (มักเกิดหลังถอดแบต)',
  'P0700': 'ระบบเกียร์อัตโนมัติมีปัญหา (มีรหัสในกล่องเกียร์ — ต้องอ่านจากกล่องเกียร์)',
  'P0705': 'สวิตช์ตำแหน่งเกียร์ (PRNDL) ผิดปกติ',
  'P0715': 'เซนเซอร์ความเร็วเพลาเข้าเกียร์ ผิดปกติ',
  'P0720': 'เซนเซอร์ความเร็วเพลาออกเกียร์ ผิดปกติ',
  'P0730': 'อัตราทดเกียร์ไม่ถูกต้อง (เกียร์ลื่น)',
  'P0740': 'คลัตช์ทอร์คคอนเวอร์เตอร์ (lock-up) ผิดปกติ',
  'P0741': 'คลัตช์ทอร์คคอนเวอร์เตอร์ ทำงานไม่ได้/ลื่น',
  'P0746': 'โซลินอยด์คุมแรงดันน้ำมันเกียร์ ผิดปกติ',
  'P0841': 'สวิตช์แรงดันน้ำมันเกียร์ ค่าไม่สมเหตุผล',
  'P0868': 'แรงดันน้ำมันเกียร์ต่ำ',
  // ---- Honda เฉพาะยี่ห้อ
  'P1259': '(Honda) ระบบ VTEC ผิดปกติ (น้ำมันเครื่องน้อย / โซลินอยด์ VTEC / สวิตช์แรงดัน)',
  'P1297': '(Honda) ตัวตรวจโหลดไฟฟ้า (ELD) สัญญาณต่ำ',
  'P1298': '(Honda) ตัวตรวจโหลดไฟฟ้า (ELD) สัญญาณสูง',
  'P1361': '(Honda) เซนเซอร์ TDC สัญญาณขาดเป็นช่วง',
  'P1362': '(Honda) เซนเซอร์ TDC ไม่มีสัญญาณ',
  'P1381': '(Honda) เซนเซอร์ตำแหน่งสูบ (CYP) สัญญาณขาดเป็นช่วง',
  'P1382': '(Honda) เซนเซอร์ตำแหน่งสูบ (CYP) ไม่มีสัญญาณ',
  'P1456': '(Honda) ระบบ EVAP รั่ว ฝั่งถังน้ำมัน (ฝาถังน้ำมัน)',
  'P1457': '(Honda) ระบบ EVAP รั่ว ฝั่งกระป๋องถ่าน (canister)',
  'P1491': '(Honda) วาล์ว EGR ยกไม่พอ (ท่อ EGR ตัน)',
  'P1607': '(Honda) วงจรภายในกล่อง ECM ผิดปกติ',
  // ---- Toyota เฉพาะยี่ห้อ
  'P1349': '(Toyota) ระบบ VVT-i ผิดปกติ (น้ำมันเครื่อง / วาล์ว OCV)',
  'P1130': '(Toyota) เซนเซอร์ A/F ค่าไม่สมเหตุผล',
  'P1135': '(Toyota) ฮีตเตอร์เซนเซอร์ A/F ผิดปกติ',
  // ---- ระบบสื่อสาร
  'U0001': 'ระบบสื่อสาร CAN ความเร็วสูง ผิดปกติ',
  'U0073': 'บัส CAN ปิดการทำงาน (สายสื่อสารขัดข้อง)',
  'U0100': 'ขาดการสื่อสารกับกล่องเครื่องยนต์ (ECM)',
  'U0101': 'ขาดการสื่อสารกับกล่องเกียร์ (TCM)',
  'U0121': 'ขาดการสื่อสารกับกล่อง ABS',
  'U0155': 'ขาดการสื่อสารกับหน้าปัด',
};

/// คำอธิบายภาษาอังกฤษ (โหมด EN)
const Map<String, String> _fixedEn = {
  'P0100': 'MAF sensor circuit malfunction',
  'P0101': 'MAF sensor range/performance',
  'P0102': 'MAF sensor low input',
  'P0103': 'MAF sensor high input',
  'P0105': 'MAP sensor circuit malfunction',
  'P0106': 'MAP sensor range/performance',
  'P0107': 'MAP sensor low input',
  'P0108': 'MAP sensor high input',
  'P0110': 'IAT sensor circuit malfunction',
  'P0111': 'IAT sensor range/performance',
  'P0112': 'IAT sensor low input',
  'P0113': 'IAT sensor high input (often unplugged / broken wire)',
  'P0115': 'Coolant temp (ECT) sensor circuit malfunction',
  'P0116': 'Coolant temp sensor range/performance',
  'P0117': 'Coolant temp sensor low input',
  'P0118': 'Coolant temp sensor high input (often unplugged / broken wire)',
  'P0120': 'Throttle position (TPS) sensor circuit malfunction',
  'P0121': 'Throttle position sensor range/performance',
  'P0122': 'Throttle position sensor low input',
  'P0123': 'Throttle position sensor high input',
  'P0125': 'Engine not warm enough for closed-loop fuel control',
  'P0128': 'Engine warms up too slowly (thermostat stuck open)',
  'P0170': 'Fuel trim malfunction',
  'P0171': 'System too lean (vacuum leak / weak fuel pump / clogged injector / dirty MAF)',
  'P0172': 'System too rich (leaking injector / high fuel pressure / clogged air filter)',
  'P0174': 'System too lean, bank 2',
  'P0175': 'System too rich, bank 2',
  'P0190': 'Fuel rail pressure sensor circuit malfunction',
  'P0191': 'Fuel rail pressure sensor range/performance',
  'P0193': 'Fuel rail pressure sensor high input',
  'P0217': 'Engine overheating',
  'P0219': 'Engine overspeed',
  'P0230': 'Fuel pump circuit malfunction',
  'P0234': 'Turbo overboost',
  'P0299': 'Turbo underboost — leaking hose / wastegate stuck',
  'P0300': 'Random / multiple cylinder misfire',
  'P0325': 'Knock sensor circuit malfunction',
  'P0327': 'Knock sensor low input',
  'P0328': 'Knock sensor high input',
  'P0335': 'Crankshaft position (CKP) sensor malfunction',
  'P0336': 'Crankshaft position sensor range/performance',
  'P0339': 'Crankshaft position sensor intermittent',
  'P0340': 'Camshaft position (CMP) sensor malfunction',
  'P0341': 'Camshaft position sensor range/performance',
  'P0344': 'Camshaft position sensor intermittent',
  'P0010': 'Camshaft actuator (VVT) circuit malfunction',
  'P0011': 'Intake cam timing over-advanced (VVT / engine oil)',
  'P0012': 'Intake cam timing over-retarded (VVT / engine oil)',
  'P0016': 'Crank / cam position correlation (stretched timing chain / jumped tooth)',
  'P0400': 'EGR system malfunction',
  'P0401': 'EGR flow insufficient (clogged EGR passage)',
  'P0402': 'EGR flow excessive',
  'P0420': 'Catalyst efficiency below threshold, bank 1 (worn cat / bad rear O2)',
  'P0430': 'Catalyst efficiency below threshold, bank 2',
  'P0440': 'EVAP system malfunction',
  'P0441': 'EVAP incorrect purge flow (purge valve)',
  'P0442': 'EVAP small leak (fuel cap not tight)',
  'P0443': 'EVAP purge valve circuit malfunction',
  'P0446': 'EVAP vent valve circuit malfunction',
  'P0455': 'EVAP large leak (fuel cap loose / missing)',
  'P0456': 'EVAP very small leak',
  'P0457': 'EVAP leak (fuel cap loose / missing)',
  'P0500': 'Vehicle speed sensor (VSS) malfunction',
  'P0501': 'Vehicle speed sensor range/performance',
  'P0505': 'Idle air control (IAC) system malfunction',
  'P0506': 'Idle rpm lower than expected (dirty throttle body)',
  'P0507': 'Idle rpm higher than expected (vacuum leak / dirty throttle body)',
  'P0560': 'System voltage malfunction',
  'P0562': 'System voltage low (battery / alternator)',
  'P0563': 'System voltage high (alternator regulator)',
  'P0600': 'ECU internal communication fault',
  'P0601': 'ECU memory checksum error',
  'P0603': 'ECU keep-alive memory error (often after disconnecting the battery)',
  'P0700': 'Transmission control system fault (read codes from the TCM)',
  'P0705': 'Transmission range (PRNDL) switch malfunction',
  'P0715': 'Transmission input speed sensor malfunction',
  'P0720': 'Transmission output speed sensor malfunction',
  'P0730': 'Incorrect gear ratio (transmission slipping)',
  'P0740': 'Torque converter clutch (lock-up) malfunction',
  'P0741': 'Torque converter clutch stuck off / slipping',
  'P0746': 'Transmission pressure control solenoid malfunction',
  'P0841': 'Transmission fluid pressure switch range/performance',
  'P0868': 'Transmission fluid pressure low',
  'P1259': '(Honda) VTEC system malfunction (low oil / VTEC solenoid / pressure switch)',
  'P1297': '(Honda) Electrical load detector (ELD) low input',
  'P1298': '(Honda) Electrical load detector (ELD) high input',
  'P1361': '(Honda) TDC sensor intermittent',
  'P1362': '(Honda) TDC sensor no signal',
  'P1381': '(Honda) Cylinder position (CYP) sensor intermittent',
  'P1382': '(Honda) Cylinder position (CYP) sensor no signal',
  'P1456': '(Honda) EVAP leak, fuel tank side (fuel cap)',
  'P1457': '(Honda) EVAP leak, canister side',
  'P1491': '(Honda) EGR valve lift insufficient (clogged EGR passage)',
  'P1607': '(Honda) ECM internal circuit malfunction',
  'P1349': '(Toyota) VVT-i system malfunction (engine oil / OCV valve)',
  'P1130': '(Toyota) A/F sensor range/performance',
  'P1135': '(Toyota) A/F sensor heater malfunction',
  'U0001': 'High-speed CAN communication bus fault',
  'U0073': 'CAN bus off (communication line fault)',
  'U0100': 'Lost communication with engine ECU (ECM)',
  'U0101': 'Lost communication with transmission (TCM)',
  'U0121': 'Lost communication with ABS module',
  'U0155': 'Lost communication with instrument cluster',
};

const _ord = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12'];

String? _patternEn(String c) {
  if (c.length != 5 || c[0] != 'P') return null;
  final v = int.tryParse(c.substring(1)) ?? -1;
  if (v >= 301 && v <= 312) return 'Cylinder ${v - 300} misfire — spark plug / coil / injector of that cylinder';
  if (v >= 201 && v <= 212) return 'Cylinder ${v - 200} injector circuit malfunction';
  if (v >= 351 && v <= 362) return 'Ignition coil ${v - 350} circuit malfunction';
  if ((v >= 130 && v <= 147) || (v >= 150 && v <= 167)) {
    final bank = v < 150 ? 1 : 2;
    final i = v - (bank == 1 ? 130 : 150), sensor = i ~/ 6 + 1, k = i % 6;
    const what = ['circuit malfunction', 'low voltage', 'high voltage', 'slow response', 'no activity', 'heater circuit malfunction'];
    final pos = sensor == 1 ? 'front (before cat)' : (sensor == 2 ? 'rear (after cat)' : 'sensor 3');
    return 'O2 sensor bank $bank $pos — ${what[k]}';
  }
  return null;
}

String? _pattern(String c) {
  if (c.length != 5) return null;
  if (c[0] != 'P') return null;
  final v = int.tryParse(c.substring(1)) ?? -1;
  // จุดระเบิดผิดพลาดสูบ 1-12
  if (v >= 301 && v <= 312) return 'จุดระเบิดผิดพลาด (misfire) สูบ ${_ord[v - 301]} — หัวเทียน / คอยล์ / หัวฉีดสูบนั้น';
  // หัวฉีดสูบ 1-12
  if (v >= 201 && v <= 212) return 'วงจรหัวฉีดสูบ ${_ord[v - 201]} ผิดปกติ';
  // คอยล์จุดระเบิด สูบ 1-12 (P0351-P0362)
  if (v >= 351 && v <= 362) return 'วงจรคอยล์จุดระเบิดสูบ ${_ord[v - 351]} ผิดปกติ';
  // เซนเซอร์ O2: P0130-P0167 (ฝั่ง/ตัว)
  // ฝั่ง 1: P0130-P0147 · ฝั่ง 2: P0150-P0167 (ตัวละ 6 รหัส)
  if ((v >= 130 && v <= 147) || (v >= 150 && v <= 167)) {
    final bank = v < 150 ? 1 : 2;
    final i = v - (bank == 1 ? 130 : 150), sensor = i ~/ 6 + 1, k = i % 6;
    const what = ['วงจรผิดปกติ', 'สัญญาณต่ำ', 'สัญญาณสูง', 'ตอบสนองช้า', 'ไม่มีสัญญาณ', 'วงจรฮีตเตอร์ผิดปกติ'];
    final pos = sensor == 1 ? 'ตัวหน้า (ก่อนแคท)' : (sensor == 2 ? 'ตัวหลัง (หลังแคท)' : 'ตัวที่ 3');
    return 'เซนเซอร์ออกซิเจน ฝั่ง $bank $pos — ${what[k]}';
  }
  return null;
}

/// Didislivelog_T: ไม่ใช้คำอธิบายรหัสเฉพาะของ Honda (รหัส P1xxx ซ้ำกันคนละความหมายระหว่างยี่ห้อ)
String? _fx(Map<String, String> m, String c) {
  final v = m[c];
  return v != null && kToyota && v.startsWith('(Honda)') ? null : v;
}

/// คำอธิบายภาษาไทย (ไม่มีในตาราง = บอกหมวดของระบบ)
String dtcThai(String code) {
  final c = code.toUpperCase().trim();
  if (langEn.value) return _dtcEn(c);
  final f = _fx(_fixed, c) ?? _pattern(c);
  if (f != null) return f;
  if (c.length < 4) return '';
  final sys = switch (c[0]) {
    'P' => 'เครื่องยนต์/เกียร์',
    'C' => 'ช่วงล่าง/เบรก/ABS',
    'B' => 'ตัวถัง/ไฟฟ้า/แอร์บาก',
    _ => 'ระบบสื่อสารระหว่างกล่อง',
  };
  final std = c[1] == '0' || c[1] == '2';
  final sub = c[0] == 'P'
      ? switch (c[2]) {
          '0' || '1' || '2' => 'ส่วนผสมอากาศ/น้ำมัน',
          '3' => 'ระบบจุดระเบิด / misfire',
          '4' => 'ระบบควบคุมไอเสีย',
          '5' => 'ความเร็ว / รอบเดินเบา / สวิตช์',
          '6' => 'กล่อง ECU / วงจรภายใน',
          '7' || '8' || '9' => 'ระบบเกียร์',
          'A' || 'B' || 'C' => 'ระบบไฮบริด',
          _ => '',
        }
      : '';
  return '$sys${sub.isEmpty ? '' : ' · $sub'} · ${std ? 'รหัสมาตรฐาน' : 'รหัสเฉพาะยี่ห้อ (ค้นในเว็บพร้อมรุ่นรถ)'}';
}

String _dtcEn(String c) {
  final f = _fx(_fixedEn, c) ?? _patternEn(c);
  if (f != null) return f;
  if (c.length < 4) return '';
  final sys = switch (c[0]) {
    'P' => 'Engine/transmission',
    'C' => 'Chassis/brakes/ABS',
    'B' => 'Body/electrical/airbag',
    _ => 'Network between modules',
  };
  final std = c[1] == '0' || c[1] == '2';
  final sub = c[0] == 'P'
      ? switch (c[2]) {
          '0' || '1' || '2' => 'air/fuel mixture',
          '3' => 'ignition / misfire',
          '4' => 'emission control',
          '5' => 'speed / idle / switches',
          '6' => 'ECU / internal circuits',
          '7' || '8' || '9' => 'transmission',
          'A' || 'B' || 'C' => 'hybrid system',
          _ => '',
        }
      : '';
  return '$sys${sub.isEmpty ? '' : ' · $sub'} · ${std ? 'generic code' : 'manufacturer code (search the web with your model)'}';
}

/// ความรุนแรงคร่าว ๆ: 2 = ควรรีบตรวจ, 1 = ตรวจเมื่อสะดวก, 0 = ไม่ทราบ
int dtcSeverity(String code) {
  final c = code.toUpperCase();
  final v = int.tryParse(c.length == 5 ? c.substring(1) : '') ?? -1;
  if (c.startsWith('P03') || ['P0217', 'P0219', 'P0234', 'P0016', 'P0335', 'P0562', 'P0868', 'P1259', 'P0741'].contains(c)) return 2;
  if (v >= 0 && c.startsWith('P0')) return 1;
  return 0;
}
