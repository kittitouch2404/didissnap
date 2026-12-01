import 'dart:convert';

/// ตั้งค่าหน้า "รูปพื้นหลัง": 4 ช่องค่า (ค่าไหน / ข้อความ / สี) + เกียร์ + แถบรอบ + ฟอนต์
class PicSlot {
  PicSlot(this.key, this.label, {this.on = true, this.labelColor = 0xFFFFE08A, this.valueColor = 0xFFFFFFFF});
  String key, label;
  bool on;
  int labelColor, valueColor;

  Map<String, dynamic> toJson() => {'k': key, 'l': label, 'on': on, 'lc': labelColor, 'vc': valueColor};
  static PicSlot fromJson(Map<String, dynamic> j, PicSlot d) => PicSlot(
        '${j['k'] ?? d.key}',
        '${j['l'] ?? d.label}',
        on: j['on'] is bool ? j['on'] as bool : d.on,
        labelColor: j['lc'] is int ? j['lc'] as int : d.labelColor,
        valueColor: j['vc'] is int ? j['vc'] as int : d.valueColor,
      );
}

class PicDashCfg {
  PicDashCfg({required this.font, required this.slots, this.gear = true, this.gearColor = 0xFFFF7A00, this.bar = true});
  /// 'pixel' = ฟอนต์พิกเซล 16-bit · 'default' = ฟอนต์ปกติ · อื่น ๆ = ชื่อฟอนต์ในแอป (RussoOne, Orbitron ...)
  String font;
  List<PicSlot> slots;
  bool gear, bar;
  int gearColor;

  static List<PicSlot> defSlots() => [
        PicSlot('rpm', 'RPM'),
        PicSlot('speed', 'KM/H'),
        PicSlot('ect', 'COOLANT °C'),
        PicSlot('iat', 'IAT °C'),
      ];

  static PicDashCfg def(bool pixel) => PicDashCfg(font: pixel ? 'pixel' : 'default', slots: defSlots());

  String encode() => jsonEncode({
        'f': font,
        's': [for (final s in slots) s.toJson()],
        'g': gear,
        'gc': gearColor,
        'b': bar,
      });

  static PicDashCfg decode(String? txt, bool pixel) {
    final d = def(pixel);
    if (txt == null || txt.isEmpty) return d;
    try {
      final j = jsonDecode(txt) as Map<String, dynamic>;
      final ss = (j['s'] as List?) ?? const [];
      return PicDashCfg(
        font: '${j['f'] ?? d.font}',
        slots: [
          for (int i = 0; i < 4; i++)
            i < ss.length && ss[i] is Map ? PicSlot.fromJson((ss[i] as Map).cast<String, dynamic>(), d.slots[i]) : d.slots[i]
        ],
        gear: j['g'] is bool ? j['g'] as bool : true,
        gearColor: j['gc'] is int ? j['gc'] as int : d.gearColor,
        bar: j['b'] is bool ? j['b'] as bool : true,
      );
    } catch (_) {
      return d;
    }
  }

  /// ค่าที่เลือกได้: key → (ชื่อในเมนู, ข้อความเริ่มต้น, ทศนิยม)
  static const keys = <String, (String, String, int)>{
    'rpm': ('รอบเครื่อง', 'RPM', 0),
    'speed': ('ความเร็ว', 'KM/H', 0),
    'ect': ('น้ำ', 'COOLANT °C', 0),
    'iat': ('อากาศเข้า', 'IAT °C', 0),
    'volt': ('แบตเตอรี่', 'BATT V', 1),
    'load': ('โหลดเครื่อง', 'LOAD %', 0),
    'tps': ('คันเร่ง (TPS)', 'TPS %', 0),
    'map': ('MAP', 'MAP kPa', 0),
    'boost': ('บูสต์', 'BOOST bar', 2),
    'maf': ('MAF', 'MAF g/s', 1),
    'afr': ('AFR', 'AFR', 1),
    'fuel': ('น้ำมัน', 'FUEL %', 0),
    'oil': ('น้ำมันเครื่อง', 'OIL °C', 0),
    'cvt': ('เกียร์ CVT', 'CVT °C', 0),
    'timing': ('จุดระเบิด', 'TIMING °', 1),
  };

  static const fonts = <String, String>{
    'pixel': 'พิกเซล 16-bit',
    'default': 'ปกติ (หนา)',
    'RussoOne': 'Russo One',
    'Orbitron': 'Orbitron',
    'Audiowide': 'Audiowide',
    'BlackOpsOne': 'Black Ops One',
    'Bungee': 'Bungee',
    'Teko': 'Teko',
    'BebasNeue': 'Bebas Neue',
    'Rajdhani': 'Rajdhani',
    'Michroma': 'Michroma',
    'ShareTechMono': 'Share Tech Mono',
    'DSEG7': 'DSEG7 (เลข 7 ส่วน)',
    'Kanit': 'Kanit (ไทย)',
  };

  static const colors = <int>[
    0xFFFFFFFF, 0xFFFFE08A, 0xFFFF7A00, 0xFFFF2D2D, 0xFFFFD23F, 0xFF3CE05A,
    0xFF00E0C0, 0xFF3AA0FF, 0xFFB060FF, 0xFFFF5CC4, 0xFF9A9AA0, 0xFF000000,
  ];
}
