// honda_db.dart — ค่า Honda แบบก้อน (UDS 22 + DID) : สแกนรถครั้งเดียว → รู้ว่าอ่านอะไรได้บ้าง → เลือกค่า
//  1 คำถาม (เช่น 22 2610) ได้คืนมาหลายสิบค่า (รอบ MAP องศาไฟ หัวฉีด น้ำ อากาศ แบต ...)
//  ตารางค่า: ส่วนกล่องเครื่อง (CANFI) จากตาราง HDS ที่ถอดไว้ในโปรเจกต์ HondaDiagnosticSuite
//  อ่านอย่างเดียว (service 22) — ไม่เขียนอะไรลงกล่อง
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'custom_pid.dart' show stdSlotOf;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../i18n.dart' show langEn;
import '../settings.dart';
import 'car_data.dart';
import 'honda_ext.dart' show hondaModel;

String hex4(int v) => v.toRadixString(16).padLeft(4, '0').toUpperCase();

class HConv {
  HConv(this.eq, this.co, this.pts, this.st);
  final int eq;
  final List<double> co;
  final List<(double, double)> pts;
  final List<(double, double, String)> st;

  double? conv(double x) {
    final c = co;
    switch (eq) {
      case 0:
        return c.length == 2 ? c[0] * x + c[1] : 0;
      case 1:
        if (c.length != 3) return 0;
        final t = c[0] * x + c[1];
        return t == 0 ? null : c[2] / t;
      case -1:
        final p = pts;
        if (p.length < 2 || x < p.first.$1 || x > p.last.$1) return 0;
        final i = p.indexWhere((q) => q.$1 > x);
        if (i < 0) return p.last.$2;
        final (x0, y0) = p[i - 1];
        final (x1, y1) = p[i];
        return y0 + (y1 - y0) / (x1 - x0) * (x - x0);
    }
    return null;
  }

  String? text(double x) {
    for (final (lo, hi, t) in st) {
      if (lo <= x && x <= hi) return t;
    }
    return null;
  }
}

class HSig {
  HSig(this.did, this.sym, this.desc, this.unit, this.parts, this.conv);
  final int did;
  final String sym, desc, unit;
  final List<(int, int)> parts; // (ตำแหน่งไบต์หลัง 62 xx xx, mask)
  final HConv? conv;
  String get key => '${hex4(did)}:$sym';
  bool get isState => conv != null && conv!.st.isNotEmpty;

  /// ชื่อที่โชว์: ไทย (ถ้ามี) ไม่งั้นคำอธิบาย HDS
  String get ckey => parts.isEmpty ? 'CALC:$sym' : key;

  /// ชื่อที่ผู้ใช้ตั้งเอง (ถ้ามี) → ชื่ออ่านง่าย → คำอธิบาย HDS
  String get label {
    final c = HondaLive.s?.hondaName(ckey);
    if (c != null && c.isNotEmpty) return c;
    return baseLabel;
  }

  String get baseLabel {
    if (langEn.value) {
      final e = kHondaEn[sym];
      if (e != null) return '$e ($sym)';
      return desc.isEmpty ? sym : (desc.toUpperCase() == sym ? desc : '$desc ($sym)');
    }
    final t = kHondaThai[sym];
    if (t != null) return t.contains(sym) || parts.isEmpty ? t : '$t ($sym)';
    return desc.isEmpty ? sym : desc;
  }

  int get dec {
    if (isState) return 0;
    return switch (unit.toLowerCase()) {
      'rpm' || 'km/h' || 'kpa' || 'degc' || 'pa' || 'mmhg' || 's' || 'km' || 'm' || 'cc' || 'hz' => 0,
      '%' || 'deg' || 'ma' || 'g/s' || 'l/min' || 'kpag' || 'n_m' || 'kw' || 'w' || 'a' => 1,
      _ => 2,
    };
  }

  (double, double) get range => kHondaRange[sym] ??
      switch (unit.toLowerCase()) {
        'rpm' => (0.0, 8000.0),
        'kpa' => (0.0, 250.0),
        'degc' => (-20.0, 130.0),
        '%' => (0.0, 100.0),
        'deg' => (-20.0, 60.0),
        'v' => (0.0, 5.0),
        'ms' => (0.0, 20.0),
        'g/s' => (0.0, 150.0),
        'km/h' => (0.0, 200.0),
        _ => isState ? (0.0, 1.0) : (0.0, 100.0),
      };

  /// แยกค่าจากคำตอบ (เริ่มที่ 62 DID DID) · null = ข้อมูลสั้นไป
  (double?, String?)? decode(Uint8List r) {
    if (r.length < 3 || r[0] != 0x62) return null;
    var raw = 0;
    for (final (off, mask) in parts) {
      final i = 3 + off;
      if (i >= r.length) return null;
      final m = mask == 0 ? 0xFF : mask;
      var sh = 0;
      while ((m >> sh) & 1 == 0 && sh < 8) {
        sh++;
      }
      var bits = 0;
      for (var k = 0; k < 8; k++) {
        if ((m >> k) & 1 == 1) bits++;
      }
      raw = (raw << bits) | ((r[i] & m) >> sh);
    }
    final x = raw.toDouble();
    final c = conv;
    if (c == null) return (x, null);
    if (c.st.isNotEmpty) return (x, c.text(x));
    return (c.conv(x), null);
  }
}

/// ชื่อไทยของค่าที่ใช้บ่อย (ที่เหลือใช้คำอธิบายภาษาอังกฤษจาก HDS)
const kHondaThai = <String, String>{
  'NE': 'รอบเครื่อง (NE)',
  'ABSTH': 'คันเร่ง TP (ABSTH)',
  'RELTH': 'ลิ้นปีกผีเสื้อ (RELTH)',
  'APP': 'แป้นคันเร่ง (APP)',
  'ECT': 'น้ำ ECT',
  'IAT': 'อากาศเข้า IAT',
  'MAP': 'MAP',
  'BARO': 'BARO',
  'VSP': 'ความเร็ว (VSP)',
  'CLV': 'โหลด (CLV)',
  'IG': 'องศาไฟ (IG)',
  'IGENAN': 'องศาไฟละเอียด (IG Hi Res)',
  'VB': 'แบตเตอรี่ (VB)',
  'TOUT': 'หัวฉีด ms (TOUT)',
  'TOUTA': 'หัวฉีด ms จริง (TOUTA)',
  'AFM': 'แรงดัน MAF (AFM)',
  'GAIR': 'อากาศเข้า MAF g/s (GAIR)',
  'ACGF': 'ไดชาร์จ (ACGF)',
  'ICMD': 'IAC สั่ง (ICMD)',
  'LAMBDA': 'Lambda',
  'LAMBDA_AFR': 'AFR (ECU)',
  'CMDEQRAT': 'Lambda เป้า (ECU)',
  'KLAF': 'Fuel Trim สั้น (KLAF)',
  'KLAFAVE': 'Fuel Trim ยาว (KLAFAVE)',
  'XILAF': 'กระแส A/F Sensor',
  'SVO2': 'O2 ตัวหลัง (S2)',
  'VTS': 'VTEC (VTS)',
  'VTM': 'สวิตช์แรงดัน VTEC',
  'VTCANGL': 'มุมแคม VTC จริง',
  'VTCCMD': 'มุมแคม VTC สั่ง',
  'DVTCSOL': 'VTC Solenoid Duty',
  'KNRTD': 'Knock Retard',
  'KNADV': 'Knock Advance',
  'KIGKREF': 'Knock Control',
  'NLSMPL': 'Knock Sensor (V)',
  'TCAT': 'อุณหภูมิแคทฯ',
  'NGP': 'เกียร์',
  'ACTLGEAR': 'เกียร์จริง',
  'EOP': 'แรงดันน้ำมันเครื่อง',
  'EOPSPHY': 'แรงดันน้ำมันเครื่อง (EOP)',
  'FC': 'ตัดน้ำมัน (Fuel Cut)',
  'FCDEC': 'ตัดน้ำมันตอนถอนคันเร่ง',
  'FLI': 'ระดับน้ำมัน',
  'ROLF': 'อายุน้ำมันเครื่อง',
  'DSTODO': 'เลขไมล์',
  'ERUNTM': 'เวลาเครื่องติด',
  'CMFIRE': 'Misfire',
  'MFCYL': 'สูบที่ Misfire',
  'DUTY': 'Injector Duty (คำนวณ)',
  'DIFP1': 'แรงดันน้ำมัน DI ค่า 1 (ยังไม่ยืนยันว่าเป้าหมาย/จริง)',
  'DIFP2': 'แรงดันน้ำมัน DI ค่า 2 (ยังไม่ยืนยันว่าเป้าหมาย/จริง)',
  'NM': 'ความเร็วเพลาเกียร์ (NM)',
  'BOOST': 'บูส (MAP − BARO · คำนวณ)',
  'ECT2A': 'น้ำ ECT ตัวที่ 2',
  'SIAT': 'อากาศเข้า IAT ตัวที่ 2',
  'IGSP': 'องศาไฟฝั่งไอเสีย',
  'VBENAN': 'แบตเตอรี่ละเอียด',
  'PBAENAN': 'MAP ละเอียด (mmHg)',
  'PB': 'MAP แรงดันไฟเซนเซอร์ (V)',
  'PA': 'BARO แรงดันไฟเซนเซอร์ (V)',
  'TA': 'IAT แรงดันไฟเซนเซอร์ (V)',
  'TW': 'น้ำ ECT แรงดันไฟเซนเซอร์ (V)',
  'LACT': 'EGR ยกจริง',
  'LCMD': 'EGR ยกสั่ง',
  'ICMD_QIDL': 'IAC สั่ง (เดินเบา)',
  'WARN': 'ไฟเช็คเอนจิ้น (MIL)',
  'ACC': 'คลัตช์แอร์',
  'ACS': 'สวิตช์แอร์',
  'IMBLIZ': 'กันขโมย (Immobilizer)',
  'KLAF-B1': 'Fuel Trim สั้น B1',
  'KLAF-B2': 'Fuel Trim สั้น B2',
  'KLAFAVE-B1': 'Fuel Trim ยาว B1',
  'KLAFAVE-B2': 'Fuel Trim ยาว B2',
  'LAMBDA-B1': 'Lambda B1',
  'LAMBDA-B2': 'Lambda B2',
  'FSS': 'สถานะ Fuel System',
  'ETACONPHY': 'แอลกอฮอล์ในน้ำมัน (E%)',
  'APPS1': 'แป้นคันเร่ง A (V)',
  'APPS2': 'แป้นคันเร่ง B (V)',
  'TH-1': 'ลิ้นเร่ง A (V)',
  'TH-2': 'ลิ้นเร่ง B (V)',
  'THO': 'ลิ้นเร่งเป้า',
  'RELTHW': 'ลิ้นเร่งจริง (องศา)',
  'THICMD': 'ลิ้นเร่งเป้าเดินเบา',
  'NM': 'รอบเพลาหลัก (เกียร์)',
  'VNC': 'ความเร็วเพลา C',
  'SVSCMD': 'วาล์วท่อร่วมไอดี (IMRC) สั่ง',
  'SVM': 'วาล์วท่อร่วมไอดี (IMRC) สวิตช์',
  'IVTCSOL': 'กระแสโซลินอยด์ VTC',
  'KIGKNENAN': 'ตัวคูณถอยไฟ Knock',
  'VTECIND': 'ไฟ i-VTEC',
  'VTS-B1': 'VTEC โซลินอยด์ A B1',
  'VTS1': 'VTEC โซลินอยด์ 1',
  'VTS2': 'VTEC โซลินอยด์ 2',
  'KIGKREFE': 'Knock Control (EGR)',
  'MBKSAD': 'Knock Sensor วงจร (V)',
  'TCAT-B1': 'อุณหภูมิแคทฯ B1',
  'TCAT-B2': 'อุณหภูมิแคทฯ B2',
  'TW86INI': 'น้ำตอนสตาร์ท',
  'TA86INI': 'อากาศตอนสตาร์ท',
  'CTW1': 'น้ำ ECT ประมาณ',
  'FLR': 'รีเลย์ปั๊มติ๊ก',
  'FPCRLY': 'รีเลย์คุมปั๊มติ๊ก',
  'VTCZP': 'มุมแคม VTC ตำแหน่งศูนย์',
  'EXDVTCSOL': 'VTC ไอเสีย Solenoid Duty',
  'EXVTCZP': 'มุมแคมไอเสีย ตำแหน่งศูนย์',
  'PF0PHY': 'แรงดันถังน้ำมัน (FTP)',
  'FLEVELF': 'ระดับน้ำมัน (เฉลี่ย)',
  'FLSVLV': 'ระดับน้ำมัน (V)',
  'ACRP': 'แรงดันน้ำยาแอร์',
  'NTURB': 'รอบเทอร์ไบน์ทอร์คคอนเวอร์เตอร์',
  'VTCABSA': 'มุมแคม VTC จริง (VTCABSA)',
  'VTCABSAENAN': 'มุมแคม VTC จริงละเอียด',
  'VTCCMDENAN': 'มุมแคม VTC สั่งละเอียด',
  'EXVTCABSAEA': 'มุมแคมไอเสีย VTC จริง',
  'EXVTCCMDEA': 'มุมแคมไอเสีย VTC สั่ง',
  'PF2PHY': 'แรงดันน้ำมันเชื้อเพลิง (FP Sensor)',
  'PF2G': 'แรงดันน้ำมันเชื้อเพลิง เกจ (Fuel Press.)',
  'PF2': 'แรงดันน้ำมันเชื้อเพลิง V (FP Sensor)',
  'DFPC': 'ปั๊มติ๊ก Duty',
};

/// ชื่ออังกฤษที่อ่านง่าย (โหมดอังกฤษ) · รหัส HDS อยู่ในวงเล็บ
const kHondaEn = <String, String>{
  'NE': 'Engine RPM',
  'ABSTH': 'Throttle Position',
  'RELTH': 'Throttle Plate',
  'APP': 'Accelerator Pedal',
  'ECT': 'Coolant Temp',
  'ECT2A': 'Coolant Temp 2',
  'IAT': 'Intake Air Temp',
  'SIAT': 'Intake Air Temp 2',
  'MAP': 'MAP',
  'BARO': 'Baro',
  'VSP': 'Vehicle Speed',
  'CLV': 'Engine Load',
  'IG': 'Ignition Timing',
  'IGENAN': 'Ignition Timing (Hi Res)',
  'IGSP': 'Ignition Timing Exhaust Side',
  'VB': 'Battery Voltage',
  'VBENAN': 'Battery Voltage (Hi Res)',
  'TOUT': 'Injector Pulse',
  'TOUTA': 'Injector Pulse Actual',
  'AFM': 'MAF Voltage',
  'GAIR': 'MAF Airflow',
  'ACGF': 'Alternator Load',
  'ICMD': 'Idle Air Command',
  'LAMBDA': 'Lambda',
  'LAMBDA_AFR': 'AFR (ECU)',
  'CMDEQRAT': 'Target Lambda',
  'KLAF': 'Short Term Fuel Trim',
  'KLAFAVE': 'Long Term Fuel Trim',
  'XILAF': 'A/F Sensor Current',
  'SVO2': 'Rear O2 Sensor',
  'VTS': 'VTEC Solenoid',
  'VTM': 'VTEC Pressure Switch',
  'VTCANGL': 'VTC Cam Angle',
  'VTCCMD': 'VTC Cam Angle Target',
  'VTCABSA': 'VTC Cam Angle',
  'VTCABSAENAN': 'VTC Cam Angle (Hi Res)',
  'VTCCMDENAN': 'VTC Cam Angle Target (Hi Res)',
  'DVTCSOL': 'VTC Solenoid Duty',
  'EXVTCABSAEA': 'Exhaust VTC Cam Angle',
  'EXVTCCMDEA': 'Exhaust VTC Cam Angle Target',
  'KNRTD': 'Knock Retard',
  'KNADV': 'Knock Advance',
  'KIGKREF': 'Knock Control',
  'NLSMPL': 'Knock Sensor',
  'TCAT': 'Catalyst Temp',
  'NGP': 'Gear',
  'ACTLGEAR': 'Actual Gear',
  'EOP': 'Oil Pressure',
  'EOPSPHY': 'Oil Pressure',
  'PF2PHY': 'Fuel Pressure',
  'PF2G': 'Fuel Pressure (gauge)',
  'PF2': 'Fuel Pressure Sensor Voltage',
  'DFPC': 'Fuel Pump Duty',
  'FC': 'Fuel Cut',
  'FCDEC': 'Decel Fuel Cut',
  'FLI': 'Fuel Level',
  'ETACONPHY': 'Ethanol Content',
  'BOOST': 'Boost',
  'DUTY': 'Injector Duty',
  'THO': 'Target Throttle',
  'RELTHW': 'Throttle Valve Angle',
  'SVSCMD': 'Intake Runner Valve Cmd',
  'IVTCSOL': 'VTC Solenoid Current',
};

/// คำค้นเพิ่ม (ไทย / อังกฤษ) · ชื่อใน HDS ไม่มีคำว่า cam / boost ตรง ๆ เช่น "CMP Ctrl"
const kHondaAlias = <String, String>{
  'VTCANGL': 'cam แคม องศาแคม มุมแคม cam angle vtc',
  'VTCCMD': 'cam แคม องศาแคม มุมแคม cam angle target vtc',
  'VTCABSA': 'cam แคม องศาแคม มุมแคม cam angle vtc',
  'VTCABSAENAN': 'cam แคม องศาแคม มุมแคม cam angle vtc',
  'VTCCMDENAN': 'cam แคม องศาแคม มุมแคม cam angle target vtc',
  'DVTCSOL': 'cam แคม vtc solenoid',
  'EXVTCABSAEA': 'cam แคม องศาแคม มุมแคม ไอเสีย exhaust cam angle vtc',
  'EXVTCCMDEA': 'cam แคม องศาแคม มุมแคม ไอเสีย exhaust cam angle target vtc',
  'MAP': 'boost บูส บูสต์ turbo เทอร์โบ',
  'PB': 'boost บูส บูสต์ turbo เทอร์โบ',
  'PBAENAN': 'boost บูส บูสต์ turbo เทอร์โบ',
  'BOOST': 'boost บูส บูสต์ turbo เทอร์โบ map baro',
  'DUTY': 'duty หัวฉีด injector',
  'PF2PHY': 'fuel pressure แรงดันน้ำมัน แรงดันเชื้อเพลิง เบนซิน fp rail',
  'PF2G': 'fuel pressure แรงดันน้ำมัน แรงดันเชื้อเพลิง เบนซิน fp rail',
  'PF2': 'fuel pressure แรงดันน้ำมัน แรงดันเชื้อเพลิง เบนซิน fp rail',
  'P2SW': 'fuel pressure แรงดันน้ำมัน rail',
  'DFPC': 'fuel pump ปั๊มติ๊ก ปั๊มน้ำมัน',
  'EOPSPHY': 'oil pressure แรงดันน้ำมันเครื่อง',
  'EOP': 'oil pressure แรงดันน้ำมันเครื่อง',
};

/// ค้นแบบหลายคำ: ทุกคำต้องเจอ (ขึ้นต้นคำ หรือคำย่อ เช่น "pressure" ↔ "Press.")
bool hondaMatch(HSig h, String q) {
  final text = '${h.sym} ${h.desc} ${h.label} ${kHondaThai[h.sym] ?? ''} ${kHondaEn[h.sym] ?? ''} ${kHondaAlias[h.sym] ?? ''}'.toLowerCase();
  if (text.contains(q)) return true;
  final toks = text.split(RegExp(r'[^a-z0-9ก-๙]+')).where((t) => t.isNotEmpty).toList();
  for (final w in q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
    final ok = toks.any((t) => t.startsWith(w) || (t.length >= 4 && w.startsWith(t))) || text.contains(w);
    if (!ok) return false;
  }
  return true;
}

const kHondaRange = <String, (double, double)>{
  'VB': (10, 16),
  'IG': (-10, 50),
  'KNRTD': (0, 10),
  'LAMBDA': (0.6, 1.4),
  'LAMBDA_AFR': (10, 20),
  'CMDEQRAT': (0.6, 1.4),
  'KLAF': (0.7, 1.3),
  'KLAFAVE': (0.7, 1.3),
  'VTCANGL': (0, 50),
  'VTCCMD': (0, 50),
  'BOOST': (-1, 2),
  'DIFP1': (0, 25),
  'DIFP2': (0, 25),
  'EOPSPHY': (0, 700),
};

/// ชุดแนะนำสำหรับจูน (ถ้ารถไม่มีค่านั้นจะข้ามเอง)
const kHondaPreset = [
  '2610:NE', '2610:MAP', '2610:ABSTH', '2610:IG', '2610:TOUT', 'CALC:DUTY', '2610:ECT', '2610:IAT', '2610:VB',
  '2610:GAIR', '2610:AFM', '2611:LAMBDA_AFR', '2611:KLAF', '2611:KLAFAVE', '2612:VTS', '2612:VTCANGL', '2662:VTCCMD',
  '2662:KNRTD', '2662:KIGKREF', '2610:CLV',
];

/// พรีเซ็ตตามรุ่นรถ (id ตาม kHondaModels) · รายชื่อรหัสค่า (sym) หรือ CALC:xxx · ใส่ตามลำดับ ไม่เกินช่อง HONDA
/// ค่าที่ฐานข้อมูลไม่มี / รถไม่ตอบ (หลังสแกน) ข้ามเอง
const _kK = ['NE', 'MAP', 'IG', 'TOUT', 'CALC:DUTY', 'KNRTD', 'VTCANGL', 'VTCCMD', 'VTCABSA', 'DVTCSOL', 'VTS', 'LAMBDA_AFR', 'LAMBDA', 'CMDEQRAT',
  'KLAF', 'KLAFAVE', 'ECT', 'ECT2A', 'IAT', 'ABSTH', 'APP', 'VSP', 'NGP', 'VB'];
const _kL = ['NE', 'MAP', 'IG', 'TOUT', 'CALC:DUTY', 'KNRTD', 'VTCANGL', 'VTCCMD', 'DVTCSOL', 'VTS', 'LAMBDA_AFR', 'LAMBDA', 'CMDEQRAT', 'KLAF',
  'KLAFAVE', 'ECT', 'IAT', 'ABSTH', 'APP', 'VSP', 'NGP', 'VB', 'GAIR', 'AFM'];
const _kTurbo = ['NE', 'MAP', 'CALC:BOOST', 'BARO', 'IG', 'TOUT', 'CALC:DUTY', 'KNRTD', 'KIGKREF', 'VTCANGL', 'VTCCMD', 'EXVTCABSAEA', 'EXVTCCMDEA',
  'LAMBDA_AFR', 'LAMBDA', 'CMDEQRAT', 'KLAF', 'KLAFAVE', 'ECT', 'IAT', 'SIAT', 'ABSTH', 'APP', 'VSP', 'VB'];
// Civic FE 1.5T (log HDS จริง): VTC ไอดีแบบเดิมเป็น 0 → ใช้ VTCABSAENAN · ไม่ใส่ช่อง B1/B2 / แอลกอฮอล์ (ไม่ใช่ของรุ่นนี้)
const _kFE = ['NE', 'MAP', 'CALC:BOOST', 'BARO', 'IG', 'KNRTD', 'LAMBDA_AFR', 'KLAF', 'KLAFAVE', 'TOUT', 'CALC:DUTY', 'GAIR', 'SIAT', 'IAT',
  'ECT', 'EOPSPHY', 'DIFP1', 'DIFP2', 'VTCABSAENAN', 'EXVTCABSAEA', 'ABSTH', 'APP', 'IPBAT', 'VB'];
// Civic FL5 2.0T (log HDS จริง): MAP ช่องปกติใช้ได้ · VTC / VTEC ใช้ได้ · NM = ความเร็วเพลาเกียร์ (ใช้คิดเกียร์ตอนเหยียบคลัตช์)
const _kFL5 = ['NE', 'MAP', 'CALC:BOOST', 'BARO', 'IG', 'KNRTD', 'LAMBDA_AFR', 'KLAF', 'TOUT', 'CALC:DUTY', 'GAIR', 'SIAT', 'ECT',
  'EOPSPHY', 'DIFP1', 'DIFP2', 'VTCANGL', 'VTCCMD', 'EXVTCABSAEA', 'VTS', 'NM', 'ABSTH', 'APP', 'VB'];
const kHondaModelPreset = <String, List<String>>{
  'jazz_gk': _kL,
  'jazz_ge': _kL,
  'city_gm': _kL,
  'city_gn': _kTurbo,
  'civic_fd': _kK,
  'civic_fb': _kK,
  'civic_fc': _kTurbo,
  'civic_fe': _kFE,
  'civic_fk8': _kTurbo,
  'civic_fl5': _kFL5,
  'crv_06': _kK,
  'crv_12': _kK,
  'crv_17': _kTurbo,
  'accord_k': _kK,
  'accord_v6': _kK,
  'hrv': _kL,
  'brv': _kL,
  'brio': _kL,
  's2000': ['NE', 'MAP', 'IG', 'TOUT', 'CALC:DUTY', 'KNRTD', 'VTS', 'LAMBDA_AFR', 'LAMBDA', 'CMDEQRAT', 'KLAF', 'KLAFAVE', 'ECT', 'IAT', 'ABSTH',
    'APP', 'VSP', 'NGP', 'VB'],
  'other': _kK,
};

class HondaDb {
  static final List<HSig> sigs = [];
  static final Map<String, HSig> byKey = {};
  static final Map<int, int> dids = {}; // DID → ขนาดข้อมูล
  static bool get loaded => sigs.isNotEmpty;
  static Future<void>? _ld;
  static Future<void> load() => _ld ??= _load();

  static Future<void> _load() async {
    try {
      final j = jsonDecode(await rootBundle.loadString('assets/honda/honda_canfi.json')) as Map<String, dynamic>;
      final conv = <String, HConv>{};
      (j['conv'] as Map<String, dynamic>).forEach((k, v) {
        final l = v as List;
        conv[k] = HConv(
          (l[0] as num).toInt(),
          [for (final x in l[1] as List) (x as num).toDouble()],
          [for (final p in l[2] as List) ((p[0] as num).toDouble(), (p[1] as num).toDouble())],
          [for (final p in l[3] as List) ((p[0] as num).toDouble(), (p[1] as num).toDouble(), p[2] as String)],
        );
      });
      (j['dids'] as Map<String, dynamic>).forEach((k, v) => dids[int.parse(k, radix: 16)] = (v as num).toInt());
      for (final s in j['sig'] as List) {
        final h = HSig(int.parse(s[0] as String, radix: 16), s[1] as String, s[2] as String, s[3] as String,
            [for (final p in s[4] as List) ((p[0] as num).toInt(), (p[1] as num).toInt())], s[5] == null ? null : conv['${s[5]}']);
        sigs.add(h);
        byKey.putIfAbsent(h.key, () => h);
      }
      // แรงดันน้ำมันไดเร็กอินเจ็กชัน (ก้อน 268E · ไม่มีในฐานข้อมูล HDS ชุดนี้) — ถอดจาก log HDS ของ Civic FE / FL5 จริง
      //  ไบต์ 6-7 / 8-9 × 0.01 MPa (FE เดินเบา 3.6-5.8 · FL5 9.3-13.3) · ตำแหน่งตรงกับ OBDb · ค่าไหนคือเป้าหมาย/จริง ยังไม่ยืนยัน
      final mpa = HConv(0, [0.01, 0], const [], const []);
      for (final (sym, desc, o) in [('DIFP1', 'DI Fuel Pressure 1 (268E)', 6), ('DIFP2', 'DI Fuel Pressure 2 (268E)', 8)]) {
        final h = HSig(0x268E, sym, desc, 'MPa', [(o, 255), (o + 1, 255)], mpa);
        sigs.add(h);
        byKey.putIfAbsent(h.key, () => h);
      }
      dids.putIfAbsent(0x268E, () => 54);
      // ค่าคำนวณ: Injector Duty = หัวฉีด ms × รอบ ÷ 1200
      final d = HSig(0x2610, 'DUTY', 'Injector Duty (TOUT × NE ÷ 1200)', '%', const [], null);
      byKey['CALC:DUTY'] = d;
      // บูส = MAP − BARO (bar) · เครื่องเทอร์โบ (เช่น L15 Turbo) ไม่มีค่า "boost" แยกในกล่อง
      byKey['CALC:BOOST'] = HSig(0x2610, 'BOOST', 'Boost (MAP − BARO)', 'bar', const [], null);
    } catch (e) {
      debugPrint('HondaDb load: $e');
    }
  }

  static String labelOf(String key) {
    final s = byKey[key];
    return s == null ? key : s.label;
  }

  static List<HSig> ofDid(int did) => [for (final s in sigs) if (s.did == did) s];

  /// รหัสค่า (sym) → key · หลังสแกน: เอาก้อนที่รถตอบก่อน · ไม่มี / รถไม่ตอบ = null
  static String? keyOfSym(String sym, Map<int, (int, Uint8List?)> scan) {
    if (sym.startsWith('CALC:')) {
      if (!byKey.containsKey(sym)) return null;
      return scan.isEmpty || (scan[0x2610]?.$1 ?? -1) > 0 ? sym : null;
    }
    if (sym.contains(':')) return byKey.containsKey(sym) && (scan.isEmpty || (scan[byKey[sym]!.did]?.$1 ?? -1) > 0) ? sym : null;
    HSig? first;
    for (final h in sigs) {
      if (h.sym != sym) continue;
      first ??= h;
      if (scan.isEmpty || (scan[h.did]?.$1 ?? -1) > 0) return h.key;
    }
    return scan.isEmpty ? first?.key : null;
  }

  /// พรีเซ็ต → รายการ key ที่ใช้ได้ (ไม่ซ้ำ · ไม่เกินช่อง)
  static List<String> resolve(List<String> syms, Map<int, (int, Uint8List?)> scan, int max) {
    final out = <String>[];
    for (final x in syms) {
      if (out.length >= max) break;
      final k = keyOfSym(x, scan);
      if (k != null && !out.contains(k)) out.add(k);
    }
    return out;
  }
}

/// ตัวกลาง: ส่งรายการก้อนให้ Superlink · รับคำตอบ · สแกน · ค่าปลอมตอน Demo
class HondaLive {
  static AppSettings? s;
  static CarData? d;

  /// ส่งแพ็กเก็ตให้ Superlink (ตั้งโดย C3Source ตอนต่อสำเร็จ) · null = ยังไม่ได้ต่อ Superlink
  static Future<bool> Function(Uint8List)? sender;
  static bool demo = false;

  /// ผลสแกน: DID → (จำนวนไบต์ หรือ -1 ไม่ตอบ / -3 ปฏิเสธ, คำตอบ)
  static final ValueNotifier<Map<int, (int, Uint8List?)>> scan = ValueNotifier(const {});
  static final ValueNotifier<bool> scanning = ValueNotifier(false);
  static Completer<void>? _chunk;
  static bool _cancel = false;
  static bool get cancelled => _cancel;

  /// หยุดสแกนกลางทาง: Superlink เลิกไล่ก้อน กลับไปถามเฉพาะค่าที่เลือก · ผลสแกนเดิมกลับมา
  static Future<void> cancelScan() async {
    if (!scanning.value) return;
    _cancel = true;
    _chunk?.complete();
    _chunk = null;
    final st = s, send = sender;
    if (st != null && send != null) {
      try {
        await send(packet(neededDids(st), gapMs: st.hondaGap));
      } catch (_) {}
    }
  }

  static int get hdr16 {
    final st = s;
    if (st == null) return 0xF010;
    final a = st.hondaAddr.isNotEmpty ? st.hondaAddr : hondaModel(st.hondaModel).addr;
    return 0xF000 | (int.tryParse(a, radix: 16) ?? 0x10);
  }

  /// address กล่องเครื่องที่ลอง (Honda): 10 = ส่วนมาก / เกียร์ธรรมดา · 11 = บางรุ่นเกียร์ออโต้ · 0E = บางรุ่น CVT
  static const ecuAddrs = ['10', '11', '0E'];
  static const ecuNote = {'10': 'MT', '11': 'AT', '0E': 'CVT'};

  /// หากล่องเครื่องอัตโนมัติ: ถาม 22 2600 (แบบ HDS) แล้ว 22 2610 ทีละ address · คืน address ที่ตอบ หรือ null
  static Future<String?> detectEcu(Future<String?> Function(int hdr, String hex) raw) async {
    if (demo) return '10';
    for (final did in const ['2600', '2610']) {
      for (final a in ecuAddrs) {
        final r = await raw(0xF000 | int.parse(a, radix: 16), '22$did');
        if (r != null && r.startsWith('62$did')) {
          s?.hondaAddr = a;
          return a;
        }
      }
    }
    return null;
  }

  /// DID ที่ต้องถามวน (จากค่าที่เลือก)
  static List<int> neededDids(AppSettings st) {
    final out = <int>{};
    for (final k in st.hondaSel) {
      if (k.startsWith('CALC:')) {
        out.add(0x2610);
        continue;
      }
      final h = HondaDb.byKey[k];
      if (h != null) out.add(h.did);
    }
    return out.take(12).toList();
  }

  static Uint8List packet(List<int> list, {bool scanOnce = false, int gapMs = 100}) {
    final b = ByteData(10 + 12 * 2);
    b.setUint32(0, 0x31444944, Endian.little); // "DID1"
    b.setUint8(4, 21); // DN_BLKSET
    b.setUint8(5, math.min(list.length, 12));
    b.setUint8(6, (gapMs ~/ 10).clamp(0, 255));
    b.setUint8(7, scanOnce ? 1 : 0);
    b.setUint16(8, hdr16, Endian.little);
    for (var i = 0; i < list.length && i < 12; i++) {
      b.setUint16(10 + i * 2, list[i], Endian.little);
    }
    return b.buffer.asUint8List();
  }

  /// คำตอบก้อนจาก Superlink (DN_BLK)
  static bool _gotBlk = false; // ระหว่างสแกนได้ยิน Superlink ตอบคำสั่งก้อนบ้างไหม (เฟิร์มแวร์เก่า = เงียบ)
  static void onBlk(Uint8List e) {
    if (e.length < 10) return;
    _gotBlk = true;
    final b = ByteData.sublistView(e);
    final kind = e[5];
    final n = b.getInt8(6);
    final did = b.getUint16(8, Endian.little);
    if (kind == 2) {
      _chunk?.complete();
      _chunk = null;
      return;
    }
    Uint8List? r;
    if (n > 0 && 10 + n <= e.length) r = Uint8List.fromList(e.sublist(10, 10 + n));
    if (kind == 1) {
      final ok = r != null && r[0] == 0x62 && r.length >= 3 && (r[1] << 8 | r[2]) == did;
      scan.value = {...scan.value, did: (ok ? r.length - 3 : (r != null && r[0] == 0x7F ? -3 : -1), ok ? r : null)};
    }
    if (r != null && r[0] == 0x62 && r.length >= 3) d?.hblk[did] = (r, DateTime.now());
  }

  /// สแกนทุกก้อนของกล่องเครื่อง (อ่านอย่างเดียว) — ส่งทีละชุด 12 ก้อน รอจนจบ
  static Future<void> runScan() async {
    await HondaDb.load();
    if (scanning.value) return;
    scanning.value = true;
    _cancel = false;
    final prev = scan.value;
    scan.value = const {};
    try {
      final all = HondaDb.dids.keys.toList()..sort();
      if (demo) {
        for (final did in all) {
          if (_cancel) break;
          await Future<void>.delayed(const Duration(milliseconds: 35));
          final r = _demoBlk(did);
          scan.value = {...scan.value, did: (r == null ? -1 : r.length - 3, r)};
        }
      } else {
        final send = sender;
        if (send == null) throw Exception(langEn.value ? 'Superlink is not connected' : 'ยังไม่ได้ต่อ Superlink');
        _gotBlk = false;
        for (var i = 0; i < all.length; i += 12) {
          if (_cancel) break;
          final part = all.sublist(i, math.min(all.length, i + 12));
          _chunk = Completer<void>();
          await send(packet(part, scanOnce: true));
          await _chunk!.future.timeout(Duration(milliseconds: 600 + part.length * 400), onTimeout: () {});
          _chunk = null;
          if (_cancel) break;
          if (!_gotBlk) {
            // ชุดแรกเงียบหมด = เฟิร์มแวร์ Superlink ยังไม่รองรับคำสั่งสแกน (ไม่ใช่รถไม่ตอบ)
            scan.value = const {};
            throw Exception(langEn.value
                ? 'Superlink did not answer the scan command — update Superlink firmware to 2026.12.04a or newer (MENU → Update / log → Superlink firmware) and scan again'
                : 'Superlink ไม่ตอบคำสั่งสแกน — อัปเดตเฟิร์มแวร์ Superlink เป็น 2026.12.04a ขึ้นไป (MENU → อัปเดต / log → เฟิร์มแวร์ Superlink) แล้วสแกนใหม่');
          }
          for (final did in part) {
            if (!scan.value.containsKey(did)) scan.value = {...scan.value, did: (-1, null)};
          }
        }
      }
      if (_cancel) {
        scan.value = prev; // ยกเลิก = ไม่บันทึกผลครึ่ง ๆ กลาง ๆ ใช้ผลสแกนเดิม
        return;
      }
      s?.hondaScan = jsonEncode({for (final e in scan.value.entries) hex4(e.key): e.value.$1});
      final ss = s;
      if (ss != null && scan.value.values.any((v) => v.$1 > 0)) ss.markHondaScan(ss.hondaAddr.isEmpty ? '10' : ss.hondaAddr);
    } finally {
      scanning.value = false;
    }
  }

  /// ค่าจากกล่อง Honda แทนค่า OBD มาตรฐานที่รถไม่ตอบ (AFR / Lambda / Trim / องศาไฟ) · ต้องติ๊กค่านั้นไว้ในหน้าสแกน
  static double? std(String metric) {
    double? sym(String x) {
      final ss = s;
      if (ss == null) return null;
      for (final k in ss.hondaSel) {
        final h = HondaDb.byKey[k];
        if (h != null && h.sym == x) {
          final v = value(k);
          if (v != null) return v;
        }
      }
      return null;
    }

    switch (metric) {
      case 'AFR':
        final a = sym('LAMBDA_AFR');
        if (a != null && a > 5 && a < 30) return a;
        final l = sym('LAMBDA');
        return l != null && l > 0.4 && l < 2 ? l * 14.7 : null;
      case 'LAMBDA':
        final l = sym('LAMBDA');
        if (l != null && l > 0.4 && l < 2) return l;
        final a = sym('LAMBDA_AFR');
        return a != null && a > 5 && a < 30 ? a / 14.7 : null;
      case 'F.TRIM':
        final k = sym('KLAF');
        return k == null ? null : (k - 1) * 100;
      case 'TIMING':
        return sym('IG') ?? sym('IGENAN');
      case 'MAINSHAFT':
        return sym('NM');
    }
    return null;
  }

  /// MAP (kPa) จากก้อน 2610 · กล่องเทอร์โบรุ่นใหม่ (Civic FE/FL 1.5T ฯลฯ) ไม่ใส่ค่าในช่อง MAP แบบ 1 ไบต์ (เป็น 0 ตลอด)
  ///  แต่มี MAP ละเอียด (PBAENAN, mmHg) ที่ใช้ได้ทุกรุ่น — เช็กกับคำตอบจริงของ City 2023: 38 kPa = 285.4 mmHg ตรงกัน
  static double? _mapKpa() {
    double? raw(String k) {
      final h = HondaDb.byKey[k];
      final b = d?.hblk[h?.did ?? -1];
      if (h == null || b == null || DateTime.now().difference(b.$2).inMilliseconds > 3000) return null;
      final v = h.decode(b.$1)?.$1;
      return v == null || !v.isFinite ? null : v;
    }

    final hi = raw('2610:PBAENAN');
    if (hi != null && hi > 50) return hi * 0.133322; // mmHg → kPa
    final m = raw('2610:MAP');
    return m != null && m > 0 ? m : null;
  }

  /// รอบที่ใช้คิดเกียร์: ความเร็วเพลาเกียร์ (NM · เกียร์ธรรมดา Honda เช่น FL5) ถ้าเลือกไว้ ไม่งั้นรอบเครื่อง
  ///  เหยียบคลัตช์ / ไหลรถ รอบเครื่องตกแต่เพลาเกียร์ยังหมุนตามล้อ → โชว์เกียร์ถูกตลอด
  static double gearRpm(CarData cd) {
    final nm = std('MAINSHAFT');
    return nm != null && nm > 300 ? nm : cd.rpm;
  }

  /// ค่าล่าสุดของ key (ค่าที่ได้ภายใน 3 วิ)
  static double? value(String key) {
    final cd = d;
    if (cd == null) return null;
    if (key == 'CALC:DUTY') {
      final t = value('2610:TOUT'), ne = value('2610:NE');
      return t == null || ne == null ? null : t * ne / 1200;
    }
    if (key == 'CALC:BOOST') {
      // รถรองรับ PID 70 (เซนเซอร์บูสจริง) → ใช้ค่านั้นก่อน (แม่นกว่า MAP − BARO บนเทอร์โบ) · อ่านเป็นค่าปกติแล้ว / หรือช่อง CUSTOM
      final ba = cd.tv('BOOST ACT');
      if (ba != null && ba > -1.2 && ba < 4) return ba;
      final ss = s;
      if (ss != null) {
        final k = stdSlotOf([for (var i = 0; i < 4; i++) ss.customPid(i)], 1);
        final v = k >= 0 ? cd.custNow(k) : null;
        if (v != null && v > -1.2 && v < 4) return v;
      }
      final m = _mapKpa(), b = value('2610:BARO');
      return m == null ? null : (m - (b != null && b > 50 && b < 120 ? b : 101.3)) / 100;
    }
    if (key == '2610:MAP' && !demo) return _mapKpa();
    final h = HondaDb.byKey[key];
    if (h == null) return null;
    if (demo) {
      final r = _demoBlk(h.did);
      return r == null ? null : h.decode(r)?.$1;
    }
    final b = cd.hblk[h.did];
    if (b == null || DateTime.now().difference(b.$2).inMilliseconds > 3000) return null;
    final v = h.decode(b.$1)?.$1;
    return v == null || v.isNaN || v.isInfinite ? null : v;
  }

  static String? text(String key) {
    final h = HondaDb.byKey[key];
    final cd = d;
    if (h == null || cd == null || !h.isState) return null;
    final b = demo ? _demoBlk(h.did) : cd.hblk[h.did]?.$1;
    return b == null ? null : h.decode(b)?.$2;
  }

  // ---------- Demo: สร้างคำตอบปลอมจากค่าจำลอง (ไว้ลองหน้าจอโดยไม่ต้องต่อรถ)
  static Uint8List? _demoBlk(int did) {
    final cd = d;
    if (cd == null || !const [0x2610, 0x2611, 0x2612, 0x2662].contains(did)) return null;
    final size = HondaDb.dids[did] ?? 54;
    final r = Uint8List(3 + size);
    r[0] = 0x62;
    r[1] = did >> 8;
    r[2] = did & 0xFF;
    void put(String sym, double v) {
      final h = HondaDb.byKey['${hex4(did)}:$sym'];
      if (h == null || h.parts.isEmpty) return;
      // หา raw ที่แปลงแล้วได้ค่าใกล้ v (ไล่ทีละช่วง)
      final nb = h.parts.length;
      final maxRaw = nb == 1 ? 255 : 65535;
      var best = 0;
      var bd = double.infinity;
      var lo = 0, hi = maxRaw;
      for (var it = 0; it < 24; it++) {
        final mid = (lo + hi) ~/ 2;
        final out = _rawConv(h, mid) ?? 0;
        final dd = (out - v).abs();
        if (dd < bd) {
          bd = dd;
          best = mid;
        }
        final up = (_rawConv(h, math.min(maxRaw, mid + 1)) ?? 0) >= out;
        if ((out < v) == up) {
          lo = mid + 1;
        } else {
          hi = mid - 1;
        }
        if (lo > hi) break;
      }
      for (var k = 0; k < nb; k++) {
        final (off, mask) = h.parts[k];
        if (3 + off >= r.length) return;
        final byte = nb == 1 ? best : (k == 0 ? best >> 8 : best & 0xFF);
        if (mask == 255 || mask == 0) {
          r[3 + off] = byte & 0xFF;
        } else {
          var sh = 0;
          while ((mask >> sh) & 1 == 0) {
            sh++;
          }
          r[3 + off] = (r[3 + off] & ~mask) | ((byte << sh) & mask);
        }
      }
    }

    final rpm = cd.rpm, load = (cd.load ?? 30) / 100;
    if (did == 0x2610) {
      put('NE', rpm);
      put('MAP', cd.map ?? 40);
      put('ABSTH', cd.tps ?? 0);
      put('IG', cd.timing ?? 15);
      put('ECT', cd.ect ?? 90);
      put('IAT', cd.iat ?? 35);
      put('VB', cd.volt ?? 14);
      put('VSP', cd.speed);
      put('TOUT', 1.8 + load * 9);
      put('GAIR', cd.maf ?? 5);
      put('AFM', 0.8 + (cd.maf ?? 5) / 40);
      put('CLV', load * 100);
      put('BARO', 101);
    } else if (did == 0x2611) {
      final afr = cd.lambda == null ? 14.7 : cd.lambda! * 14.7;
      put('LAMBDA_AFR', afr);
      put('LAMBDA', afr / 14.7);
      put('KLAF', 1.0 + (DateTime.now().millisecond % 100 - 50) / 1500);
      put('KLAFAVE', 1.02);
    } else if (did == 0x2612) {
      put('VTS', rpm > 5200 ? 1 : 0);
      put('VTCANGL', math.min(45, 5 + rpm / 200));
      put('APP', cd.tps ?? 0);
    } else if (did == 0x2662) {
      put('VTCCMD', math.min(45, 6 + rpm / 200));
      put('KNRTD', load > 0.9 && rpm > 4500 ? (DateTime.now().second % 7 == 0 ? 2.5 : 0) : 0);
      put('KIGKREF', 1.0);
    }
    return r;
  }

  static double? _rawConv(HSig h, int raw) {
    final c = h.conv;
    if (c == null) return raw.toDouble();
    if (c.st.isNotEmpty) return raw.toDouble();
    return c.conv(raw.toDouble());
  }
}
