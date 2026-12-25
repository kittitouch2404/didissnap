// assistant.dart — ผู้ช่วยเตือน: ดูค่ารถทุก 1 วินาที → พูดภาษาไทย + กล่องข้อความมุมจอ
//  ทำงานในเครื่องทั้งหมด (ไม่ใช้เน็ต) · แต่ละเรื่องมีช่วงพักกันพูดซ้ำถี่
import 'package:flutter/foundation.dart';

import '../settings.dart';
import 'app_log.dart';
import 'car_data.dart';
import 'native.dart';

/// ข้อความที่โชว์: (ข้อความ, ระดับ 0 ข้อมูล / 1 เตือน / 2 อันตราย, ลำดับ)
typedef AssistMsg = (String, int, int);

class DriveAssistant {
  DriveAssistant(this.s);
  final AppSettings s;

  final msg = ValueNotifier<AssistMsg?>(null);
  int _seq = 0;

  /// เรื่องที่เปิด/ปิดได้: (key, ชื่อในเมนู)
  static const rules = <(String, String)>[
    ('hello', 'ทักทายตอนติดรถ'),
    ('speed', 'ขับเร็วเกิน'),
    ('ect', 'น้ำร้อน'),
    ('cvt', 'น้ำมันเกียร์ / CVT ร้อน'),
    ('charge', 'ไดชาร์จไม่ชาร์จ (ไฟต่ำตอนเครื่องติด)'),
    ('fuel', 'น้ำมันใกล้หมด'),
    ('rest', 'ขับนาน ให้แวะพัก'),
    ('idle', 'จอดติดเครื่องนาน'),
    ('brake', 'เบรกแรง'),
    ('bye', 'สรุปทริปตอนดับรถ'),
  ];

  // ---- สถานะ ----
  DateTime _lastT = DateTime.fromMillisecondsSinceEpoch(0);
  bool _conn = false;
  DateTime? _connAt, _discAt;
  bool _greeted = false;
  final _last = <String, DateTime>{};
  double _spdSaid = 0;
  bool _overSpd = false;
  int _lowVoltN = 0;
  bool _fuel1 = false, _fuel2 = false;
  double _driveS = 0, _stopS = 0, _idleS = 0;
  double _restNext = 0;
  bool _idleSaid = false;
  double _prevSpd = 0;
  // ทริปนี้
  double _tripKm0 = 0, _maxSpd = 0;

  String get _p => switch (s.asEnd) { 0 => 'ครับ', 1 => 'ค่ะ', _ => '' };
  /// ลงท้ายคำถาม / "นะ" ให้ถูก (ค่ะ → คะ)
  String get _q => switch (s.asEnd) { 0 => 'ครับ', 1 => 'คะ', _ => '' };
  String get _na => switch (s.asEnd) { 0 => 'นะครับ', 1 => 'นะคะ', _ => 'นะ' };
  /// คำเรียกผู้ใช้ (น้ำเสียงผู้ช่วยนักเรียน / รุ่นพี่สายชิล)
  String get _c => s.asCall;
  String _pick(List<String> byStyle) => byStyle[s.asStyle.clamp(0, byStyle.length - 1)];

  bool _ready(String k, int sec) {
    final t = _last[k];
    return t == null || DateTime.now().difference(t).inSeconds >= sec;
  }

  void say(String k, String text, {int level = 0}) {
    _last[k] = DateTime.now();
    msg.value = (text, level, ++_seq);
    AppLog.i('ผู้ช่วย: $text');
    if (s.asVoice) Native.ttsSpeak(text, rate: s.asRate, vol: s.asVol, pitch: s.asPitch);
  }

  /// ปุ่มทดสอบเสียงในหน้าตั้งค่า
  void test() => say('test', _pick([
        'สวัสดี$_p ผู้ช่วยเตือนพร้อมทำงานแล้ว$_p',
        'สวัสดี$_p พร้อมเดินทางแล้ว$_na',
        'หวัดดี$_p วันนี้ขับดีๆ ล่ะ$_p',
        'สวัสดี$_p$_c ผู้ช่วยพร้อมทำงานแล้ว$_p!',
        'หาว... ตื่นแล้ว$_p$_c ผู้ช่วยพร้อมแล้ว$_p',
      ]));

  /// เรียกทุก ~1 วินาที (จาก DataHub)
  void tick(CarData d, bool conn) {
    if (!s.asOn) {
      _conn = conn;
      return;
    }
    final now = DateTime.now();
    // DataHub เรียกทุก 0.1 วิ → ทำงานจริงวินาทีละครั้ง (ยกเว้นตอนต่อติด / หลุด)
    if (conn == _conn && now.difference(_lastT).inMilliseconds < 1000) return;
    _lastT = now;
    // ---- ต่อติด / หลุด ----
    if (conn && !_conn) {
      _connAt = now;
      _greeted = false;
      _fuel1 = _fuel2 = false;
      _tripKm0 = d.trip;
      _maxSpd = 0;
      _driveS = _stopS = _idleS = 0;
      _restNext = s.asRestMin * 60.0;
    } else if (!conn && _conn) {
      _bye(d, now);
      _discAt = now;
    }
    _conn = conn;
    if (!conn || _connAt == null) return;
    final up = now.difference(_connAt!).inSeconds;
    if (up < 8) return; // เพิ่งต่อติด: ค่ายังไม่นิ่ง

    final spd = d.speed;
    if (spd > _maxSpd) _maxSpd = spd;
    final prevSpd = _prevSpd;
    _prevSpd = spd;

    // ---- ทักทาย (ครั้งเดียวต่อการติดรถ · ไม่ทักซ้ำถ้าเพิ่งดับไปไม่ถึง 5 นาที) ----
    if (!_greeted) {
      _greeted = true;
      final recent = _discAt != null && now.difference(_discAt!).inMinutes < 5;
      if (s.asRule('hello') && !recent) {
        final e = d.ect;
        if (e != null && e < 55) {
          say('hello', _pick([
            'สวัสดี$_p เครื่องยังเย็น อุณหภูมิน้ำ ${e.round()} องศา ควรขับเบาๆ จนเครื่องอุ่น$_p',
            'สวัสดี$_p น้ำเพิ่ง ${e.round()} องศา ขับเบาๆ ก่อน$_na',
            'ตื่นแล้วเหรอ น้ำแค่ ${e.round()} องศาเอง อย่าเพิ่งกดแรง$_na',
            'อรุณสวัสดิ์$_p$_c! น้ำยังแค่ ${e.round()} องศาเอง ขับเบาๆ ให้เครื่องอุ่นก่อน$_na',
            '$_c มาแล้วเหรอ... เครื่องยังเย็นอยู่เลย ${e.round()} องศา ค่อยๆ ไป ไม่ต้องรีบ$_p',
          ]));
        } else {
          say('hello', _pick(['สวัสดี$_p พร้อมออกเดินทางแล้ว$_p', 'สวัสดี$_p ไปกันเลย$_p', 'มาแล้วเหรอ ไปกันเลย$_p', 'สวัสดี$_p$_c วันนี้ก็ขับปลอดภัย$_na!', 'หาว... ไปกันเถอะ$_c ไปช้าๆ ชิลๆ ก็พอ$_p']));
        }
        return;
      }
    }

    // ---- น้ำร้อน (อันตราย) ----
    final ect = d.ect;
    if (s.asRule('ect') && ect != null && ect >= s.ectWarn && _ready('ect', 120)) {
      final v = ect.round();
      say('ect', _pick([
        'อุณหภูมิน้ำ $v องศา สูงเกินไป ควรจอดพักเครื่อง$_p',
        'น้ำร้อน $v องศาแล้ว จอดพักก่อนดีกว่า$_p',
        'น้ำจะเดือดแล้ว $v องศา จอดก่อนเถอะ$_p',
        'น้ำร้อน $v องศาแล้ว$_p$_c จอดพักก่อน$_na!',
        '$_c... น้ำร้อน $v องศาแล้ว อันนี้ไม่ไหวจริงๆ จอดพักก่อนเถอะ$_p',
      ]), level: 2);
      return;
    }

    // ---- น้ำมันเกียร์ / CVT ร้อน ----
    final cvt = d.cvtTemp;
    if (s.asRule('cvt') && cvt != null && cvt >= s.asCvtHot && _ready('cvt', 180)) {
      final v = cvt.round();
      say('cvt', _pick([
        'อุณหภูมิน้ำมันเกียร์ $v องศา สูงเกินไป ควรลดความเร็วหรือจอดพัก$_p',
        'น้ำมันเกียร์ร้อน $v องศาแล้ว ขับเบาๆ หน่อย$_p',
        'เกียร์ร้อน $v องศาแล้ว ใจเย็นๆ หน่อย$_p',
        '$_c น้ำมันเกียร์ร้อน $v องศาแล้ว$_p ขับเบาๆ หน่อย$_na',
        'เกียร์ร้อน $v องศาแล้วล่ะ$_c ใจเย็นๆ ค่อยๆ ขับ$_na',
      ]), level: 2);
      return;
    }

    // ---- ขับเร็วเกิน ----
    final lim = s.asSpeedKmh;
    if (s.asRule('speed')) {
      if (spd > lim) {
        final first = !_overSpd;
        if (first || _ready('speed', 45) || spd >= _spdSaid + 15) {
          _overSpd = true;
          _spdSaid = spd;
          final v = spd.round();
          say('speed', _pick([
            'ความเร็ว $v กิโลเมตรต่อชั่วโมง เกินที่ตั้งไว้ โปรดลดความเร็ว$_p',
            '$v แล้วนะ ชะลอหน่อย$_p',
            '$v แล้ว จะรีบไปไหน ชะลอหน่อย$_p',
            '$_c $v แล้ว$_p! ชะลอหน่อย$_na',
            '$v แล้วเหรอ... เร็วไปหน่อยนะ$_c ช้าลงหน่อยก็ถึงเหมือนกัน$_p',
          ]), level: 1);
          return;
        }
      } else if (spd < lim - 5) {
        _overSpd = false;
        _spdSaid = 0;
      }
    }

    // ---- เบรกแรง: ความเร็วลด ≥ 15 km/h ใน 1 วินาที (ความเร็วจาก OBD เท่านั้น) ----
    if (s.asRule('brake') && !d.speedFromGps && prevSpd >= 30 && prevSpd - spd >= 15 && _ready('brake', 60)) {
      say('brake', _pick(['เบรกค่อนข้างแรง ควรเว้นระยะห่างจากรถคันหน้า$_p', 'เบรกแรงนะ เว้นระยะหน่อย$_p', 'โอ้ย เบรกแรงไป$_na', 'ว้าย! เบรกแรงเลย$_p$_c เว้นระยะห่างด้วย$_na', 'โอ๊ะ... ตกใจหมดเลย เว้นระยะหน่อยนะ$_c']), level: 1);
      return;
    }

    // ---- ไดชาร์จ: เครื่องติดนานกว่า 1 นาที แต่ไฟต่ำกว่า 12.8 V ติดกัน 30 วินาที ----
    final v = d.volt;
    if (s.asRule('charge') && v != null && d.rpm > 600 && up > 60 && v < 12.8) {
      if (++_lowVoltN >= 30 && _ready('charge', 600)) {
        final t = v.toStringAsFixed(1);
        say('charge', _pick([
          'แรงดันไฟ $t โวลต์ ขณะเครื่องติด ไดชาร์จอาจไม่ชาร์จ ควรตรวจสอบ$_p',
          'ไฟแค่ $t โวลต์ ทั้งที่เครื่องติด ไดชาร์จอาจมีปัญหา$_p',
          'ไฟแค่ $t โวลต์ ไดชาร์จขี้เกียจหรือเปล่า เช็กหน่อย$_p',
          '$_c ไฟแค่ $t โวลต์ทั้งที่เครื่องติด$_p ไดชาร์จอาจมีปัญหา เช็กหน่อย$_na',
          'ไฟเหลือ $t โวลต์เอง... ไดชาร์จคงเหนื่อยแล้วล่ะ$_c หาเวลาเช็กหน่อย$_na',
        ]), level: 1);
        return;
      }
    } else {
      _lowVoltN = 0;
    }

    // ---- น้ำมันใกล้หมด ----
    final f = d.fuel;
    if (s.asRule('fuel') && f != null && f > 0) {
      if ((f < 12 && !_fuel1) || (f < 6 && !_fuel2)) {
        _fuel1 = true;
        if (f < 6) _fuel2 = true;
        final t = f.round();
        say('fuel', _pick([
          'น้ำมันเหลือประมาณ $t เปอร์เซ็นต์ ควรเติมน้ำมัน$_p',
          'น้ำมันเหลือ $t เปอร์เซ็นต์ แวะเติมหน่อย$_p',
          'น้ำมันเหลือ $t เปอร์เซ็นต์ อย่าให้ไปเข็น$_na',
          '$_c น้ำมันเหลือ $t เปอร์เซ็นต์แล้ว$_p แวะเติมก่อน$_na',
          'น้ำมันเหลือ $t เปอร์เซ็นต์... หมดกลางทางเข็นไม่ไหวนะ แวะเติมเถอะ$_c',
        ]), level: 1);
        return;
      }
    }

    // ---- ขับนาน: จอดนิ่ง 10 นาที = พักแล้ว (เริ่มนับใหม่) ----
    if (spd > 3) {
      _driveS += 1;
      _stopS = 0;
    } else {
      _stopS += 1;
      if (_stopS >= 600) {
        _driveS = 0;
        _restNext = s.asRestMin * 60.0;
      }
    }
    if (s.asRule('rest') && s.asRestMin > 0 && _driveS >= _restNext && _restNext > 0) {
      _restNext = _driveS + 30 * 60; // ยังไม่พัก: เตือนซ้ำทุก 30 นาที
      final m = (_driveS / 60).round();
      final h = m >= 60 ? '${m ~/ 60} ชั่วโมง${m % 60 >= 5 ? ' ${m % 60} นาที' : ''}' : '$m นาที';
      say('rest', _pick([
        'ขับต่อเนื่องมา $h แล้ว ควรแวะพักสักครู่$_p',
        'ขับมา $h แล้วนะ แวะพักยืดเส้นหน่อย$_p',
        'ขับมา $h แล้ว ไม่เมื่อยเหรอ แวะพักหน่อย$_p',
        '$_c ขับมา $h แล้ว$_p พักกินขนมก่อนไหม$_q',
        'ขับมา $h แล้วนะ$_c... ง่วงแล้วอะ แวะพักงีบสักหน่อยดีกว่า$_p',
      ]));
      return;
    }

    // ---- จอดติดเครื่องนาน 10 นาที ----
    if (d.rpm > 400 && spd < 1) {
      _idleS += 1;
      if (s.asRule('idle') && _idleS >= 600 && !_idleSaid) {
        _idleSaid = true;
        say('idle', _pick([
          'จอดติดเครื่องมา 10 นาทีแล้ว ถ้าไม่ใช้งาน ควรดับเครื่องเพื่อประหยัดน้ำมัน$_p',
          'จอดติดเครื่องนานแล้วนะ ดับเครื่องประหยัดน้ำมันดีกว่า$_p',
          'จอดติดเครื่องนานแล้ว น้ำมันไม่ได้ฟรี$_na',
          '$_c จอดติดเครื่องนานแล้ว$_p ดับเครื่องประหยัดน้ำมัน$_na',
          'จอดนิ่งๆ มานานแล้ว... ดับเครื่องแล้วพักด้วยกันไหม$_c',
        ]));
      }
    } else {
      _idleS = 0;
      _idleSaid = false;
    }
  }

  void _bye(CarData d, DateTime now) {
    if (!s.asRule('bye') || _connAt == null) return;
    final mins = now.difference(_connAt!).inMinutes;
    final km = d.trip - _tripKm0;
    if (mins < 3 || km < 0.5) return;
    final kmT = km >= 10 ? km.round().toString() : km.toStringAsFixed(1);
    say('bye', _pick([
      'สรุปทริปนี้ ระยะทาง $kmT กิโลเมตร ใช้เวลา $mins นาที ความเร็วสูงสุด ${_maxSpd.round()} กิโลเมตรต่อชั่วโมง$_p',
      'ทริปนี้ $kmT กิโล $mins นาที เร็วสุด ${_maxSpd.round()} แล้วเจอกัน$_p',
      'จบทริป $kmT กิโล $mins นาที เร็วสุด ${_maxSpd.round()} ไว้เจอกันใหม่$_p',
      'เหนื่อยหน่อย$_na$_c ทริปนี้ $kmT กิโล $mins นาที เร็วสุด ${_maxSpd.round()} ไว้เจอกันใหม่$_na!',
      'ถึงแล้ว... ทริปนี้ $kmT กิโล $mins นาที เร็วสุด ${_maxSpd.round()} ไปพักผ่อนกัน$_na$_c',
    ]));
  }
}
