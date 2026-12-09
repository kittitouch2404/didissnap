// honda_ext.dart — ค่าเฉพาะ Honda ที่ OBD2 มาตรฐานไม่มี (Knock retard · หัวฉีด · VTEC · VTC)
//  ที่มา: ตารางข้อมูล HDS ที่ถอดไว้ในโปรเจกต์โอเพนซอร์ส HondaDiagnosticSuite (ระบบ CANFI)
//  วิธีถาม: UDS 22 + DID ไปที่กล่องเครื่อง 18DA<addr>F1 (CAN 29 บิต 500k) → ตอบจาก 18DAF1<addr>
//  ไบต์ A, B, C ... = ข้อมูลหลัง 62 xx xx (แบบ Torque)
//  ใช้ผ่าน Custom PID 4 ช่องที่มีอยู่ (Superlink ถามให้เอง) · ยังไม่ได้ยืนยันกับรถทุกรุ่น
import 'custom_pid.dart';

class HondaModel {
  const HondaModel(this.id, this.name, {this.addr = '10', this.can = true, this.note = ''});
  final String id, name;

  /// address กล่องเครื่องที่ลองก่อน (10 / 11 / 0E)
  final String addr;

  /// false = รุ่นเก่าที่คุยผ่าน K-line (ใช้คำสั่งชุดนี้ไม่ได้)
  final bool can;
  final String note;
}

const kHondaModels = [
  HondaModel('jazz_gk', 'Jazz / Fit GK (2014-2020) L15B'),
  HondaModel('jazz_ge', 'Jazz / Fit GE (2008-2013) L13 / L15'),
  HondaModel('jazz_gd', 'Jazz / Fit GD (2003-2007) L13 / L15', can: false, note: 'รุ่นนี้กล่องคุยผ่าน K-line — ค่าเฉพาะ Honda ชุดนี้ใช้ไม่ได้'),
  HondaModel('city_gm', 'City GM2 / GM6 (2008-2019)'),
  HondaModel('city_gn', 'City GN (2020+) 1.0 Turbo / e:HEV'),
  HondaModel('civic_fd', 'Civic FD (2006-2011) K/R-Series'),
  HondaModel('civic_fb', 'Civic FB (2012-2015) K/R-Series'),
  HondaModel('civic_fc', 'Civic FC / FK (2016-2021) L-Series / K20C'),
  HondaModel('civic_fe', 'Civic FE / FL (2022+)'),
  HondaModel('civic_fk8', 'Civic Type R FK8 (2017-2021) K20C1 Turbo'),
  HondaModel('civic_fl5', 'Civic Type R FL5 (2023+) K20C1 Turbo'),
  HondaModel('crv_06', 'CR-V (2006-2011)'),
  HondaModel('crv_12', 'CR-V (2012-2016)'),
  HondaModel('crv_17', 'CR-V (2017+)'),
  HondaModel('accord_k', 'Accord K-Series (2008+)'),
  HondaModel('accord_v6', 'Accord V6 (2008+)'),
  HondaModel('hrv', 'HR-V (2014+)'),
  HondaModel('brv', 'BR-V / Mobilio / Freed'),
  HondaModel('brio', 'Brio / Brio Amaze'),
  HondaModel('s2000', 'S2000 (2007-2009)'),
  HondaModel('other', 'Honda รุ่นอื่น (CAN ปี 2006 ขึ้นไป)'),
];

HondaModel hondaModel(String id) => kHondaModels.firstWhere((m) => m.id == id, orElse: () => kHondaModels.first);

class HondaParam {
  const HondaParam(this.id, this.name, this.desc, this.cmd, this.formula, this.unit, this.lo, this.hi, this.dec);
  final String id;

  /// ชื่อสั้น (ไม่เกิน 11 ตัว — ส่งให้ Superlink / จอ)
  final String name;
  final String desc, cmd, formula, unit;
  final double lo, hi;
  final int dec;

  CustomPid toCustom(String addr) => CustomPid({
        'on': true,
        'name': name,
        'unit': unit,
        'hdr': '18DA${addr}F1',
        'cmd': cmd,
        'f': formula,
        'lo': lo,
        'hi': hi,
        'dec': dec,
      });
}

/// DID 2610 = ค่าหลัก · 2612 = VTEC/VTC · 2662 = Knock/VTC cmd
const kHondaParams = [
  HondaParam('knrtd', 'KNOCK RTD', 'Knock Retard — องศาไฟที่ ECU ดึงออกเพราะน็อค', '222662', 'I*0.5', '°', 0, 10, 1),
  HondaParam('tout', 'INJ MS', 'หัวฉีด (Injector pulse width)', '222610', '(Y*256+Z)*0.004', 'ms', 0, 20, 2),
  HondaParam('duty', 'INJ DUTY', 'Injector Duty = หัวฉีด ms × รอบ ÷ 1200', '222610', '(Y*256+Z)*0.004*(G*256+H)*0.25/1200', '%', 0, 100, 2),
  HondaParam('vts', 'VTEC', 'VTEC solenoid (1 = VTEC ทำงาน)', '222612', '{V:0}', '', 0, 1, 0),
  HondaParam('vtc', 'VTC ANGLE', 'มุมแคม VTC จริง (CMP Ctrl)', '222612', 'Y*0.5-20', '°', 0, 50, 1),
  HondaParam('vtccmd', 'VTC CMD', 'มุมแคม VTC ที่ ECU สั่ง', '222662', 'AD*0.5-20', '°', 0, 50, 1),
  HondaParam('ig', 'IGN HDS', 'องศาไฟ (จากกล่องโดยตรง)', '222610', 'V*0.5-64', '°', -10, 50, 1),
  HondaParam('knctl', 'KNOCK CTRL', 'Knock control (ค่าอ้างอิงการคุมน็อค)', '222662', 'K*0.0078125', '', 0, 2, 2),
  HondaParam('afm', 'AFM V', 'แรงดันเซนเซอร์ MAF (AFM.v) 0-5 V', '222610', 'AH*5/255', 'V', 0, 5, 2),
  HondaParam('tcat', 'CAT TEMP', 'อุณหภูมิแคทฯ (ประมาณ)', '222662', '(M*256+N)*0.1-40', '°C', 0, 1000, 0),
];

const kHondaDefault = ['knrtd', 'tout', 'duty', 'vts'];
