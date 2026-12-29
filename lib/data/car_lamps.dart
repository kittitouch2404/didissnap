import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../settings.dart';
import 'mono.dart';

// ======================================================================
//  ไฟของรถ (ไฟเลี้ยว / ไฟหน้า ฯลฯ) จากเฟรมที่รถส่งเองบน CAN — ฟังอย่างเดียว ผ่าน Superlink (fw 2026.12.30+)
//  ตำแหน่งบิต: opendbc (comma.ai, MIT) = Jazz/Fit 2018-20, HR-V 2019-22, Freed 2020, Civic 2016-21
//   Civic FD / FB = ผู้ทดลองอ่านจากรถอเมริกา 1 คัน/รุ่น → ยังต้องเทียบกับรถไทย
//  รถที่ไม่ตรง: "หาเอง" เทียบ ปิด-เปิด-ปิด-เปิด-ปิด แล้วเก็บบิตที่เจอไว้ (LampFinder)
// ======================================================================
enum Lamp { left, right, park, low, high, hand, reverse, door }

const kLampName = {
  Lamp.left: 'ไฟเลี้ยวซ้าย',
  Lamp.right: 'ไฟเลี้ยวขวา',
  Lamp.park: 'ไฟหรี่',
  Lamp.low: 'ไฟต่ำ',
  Lamp.high: 'ไฟสูง',
  Lamp.hand: 'เบรกมือ',
  Lamp.reverse: 'ไฟถอย',
  Lamp.door: 'ประตูคนขับ',
};

/// ติด = (ไบต์ [byte] & [mask]) == [val]
@immutable
class LampBit {
  const LampBit(this.id, this.byte, this.mask, this.val);
  final int id, byte, mask, val;

  bool? read(List<int> d) => byte >= d.length ? null : (d[byte] & mask) == val;

  static String _h(int v, int n) => v.toRadixString(16).toUpperCase().padLeft(n, '0');
  String get text => '0x${_h(id, 3)} · B$byte & ${_h(mask, 2)}${val == mask ? '' : ' = ${_h(val, 2)}'}';
  String encode() => '${_h(id, 3)}.$byte.${_h(mask, 2)}.${_h(val, 2)}';
  static LampBit? decode(String t) {
    final p = t.split('.');
    if (p.length != 4) return null;
    final id = int.tryParse(p[0], radix: 16), b = int.tryParse(p[1]), m = int.tryParse(p[2], radix: 16), v = int.tryParse(p[3], radix: 16);
    if (id == null || b == null || m == null || v == null || id < 0 || id > 0x7FF || b < 0 || b > 7 || m < 1 || m > 255 || v & ~m != 0) return null;
    return LampBit(id, b, m, v);
  }

  @override
  bool operator ==(Object o) => o is LampBit && o.id == id && o.byte == byte && o.mask == mask && o.val == val;
  @override
  int get hashCode => Object.hash(id, byte, mask, val);
}

/// แบบรถที่มีให้เลือก (key เก็บในค่าตั้ง)
class LampPreset {
  const LampPreset(this.key, this.name, this.note, this.bits);
  final String key, name, note;
  final Map<Lamp, LampBit> bits;
}

const kLampPresets = <LampPreset>[
  LampPreset('gk', 'Jazz GK · HR-V 19-22 · Freed 20 · Civic FB', 'อ้างอิง Fit 2018-20 / Civic Si 2015 · รุ่นที่ไม่มี Honda Sensing ต้องลองดูก่อน', {
    Lamp.left: LampBit(0x294, 0, 0x20, 0x20),
    Lamp.right: LampBit(0x294, 0, 0x40, 0x40),
    Lamp.park: LampBit(0x1A6, 0, 0x03, 1),
    Lamp.low: LampBit(0x1A6, 0, 0x03, 2),
    Lamp.high: LampBit(0x1A6, 0, 0x03, 3),
    Lamp.hand: LampBit(0x1A6, 0, 0x04, 0x04),
    Lamp.reverse: LampBit(0x1A6, 2, 0x04, 0x04),
    Lamp.door: LampBit(0x1A6, 7, 0x80, 0x80),
  }),
  LampPreset('fc', 'Civic FC / FK', 'อ้างอิง Civic 2016-21', {
    Lamp.left: LampBit(0x326, 3, 0x04, 0x04),
    Lamp.right: LampBit(0x326, 3, 0x08, 0x08),
    Lamp.park: LampBit(0x37B, 4, 0x10, 0x10),
    Lamp.low: LampBit(0x37B, 4, 0x08, 0x08),
    Lamp.high: LampBit(0x37B, 4, 0x04, 0x04),
    Lamp.hand: LampBit(0x326, 3, 0x20, 0x20),
    Lamp.reverse: LampBit(0x326, 2, 0x04, 0x04),
    Lamp.door: LampBit(0x326, 2, 0x02, 0x02),
  }),
  LampPreset('fd', 'Civic FD', 'อ้างอิงจากรถอเมริกาปี 2011 คันเดียว · ต้องเทียบกับรถจริง', {
    Lamp.left: LampBit(0x294, 0, 0x20, 0x20),
    Lamp.right: LampBit(0x294, 0, 0x40, 0x40),
    Lamp.park: LampBit(0x164, 0, 0x03, 1),
    Lamp.low: LampBit(0x164, 0, 0x03, 2),
    Lamp.high: LampBit(0x164, 0, 0x03, 3),
  }),
  LampPreset('own', 'หาเอง (Jazz GE / รุ่นอื่น)', 'ยังไม่มีข้อมูลให้ · กด "หา" ทีละดวง', {}),
];

LampPreset? lampPreset(String key) {
  for (final p in kLampPresets) {
    if (p.key == key) return p;
  }
  return null;
}

/// บิตที่ใช้จริง = แบบรถ + ที่หาเองทับ
Map<Lamp, LampBit> lampBits(String preset, Map<Lamp, LampBit> own) {
  final p = lampPreset(preset);
  return p == null ? const {} : {...p.bits, ...own};
}

String encodeLampOwn(Map<Lamp, LampBit> m) => [for (final e in m.entries) '${e.key.name}=${e.value.encode()}'].join(';');
Map<Lamp, LampBit> decodeLampOwn(String t) {
  final out = <Lamp, LampBit>{};
  for (final e in t.split(';')) {
    final i = e.indexOf('=');
    if (i < 1) continue;
    final l = Lamp.values.where((x) => x.name == e.substring(0, i)).firstOrNull;
    final b = LampBit.decode(e.substring(i + 1));
    if (l != null && b != null) out[l] = b;
  }
  return out;
}

/// รู้จักแบบรถจาก ID ที่เห็นบนบัส · null = ไม่ตรงแบบไหน
String? guessLampPreset(Set<int> ids) {
  if (ids.contains(0x326) && (ids.contains(0x37B) || ids.contains(0x374))) return 'fc';
  if (!ids.contains(0x294)) return null;
  if (ids.contains(0x1A6)) return 'gk';
  if (ids.contains(0x164)) return 'fd';
  return null;
}

/// สถานะไฟล่าสุด
class CarLamps {
  CarLamps(this.s);
  final AppSettings s;

  String _sig = '\u0000';
  Map<Lamp, LampBit> _bits = const {};

  /// บิตที่ใช้อยู่ (ว่าง = ปิด)
  Map<Lamp, LampBit> get bits {
    final sig = '${s.lampCar}|${s.lampOwn}';
    if (sig != _sig) {
      _sig = sig;
      _bits = lampBits(s.lampCar, decodeLampOwn(s.lampOwn));
      _onAt.clear();
    }
    return _bits;
  }

  bool get enabled => bits.isNotEmpty;

  /// เฟรมล่าสุดของแต่ละ ID (ไว้โชว์ในหน้าตั้งค่า)
  final Map<int, (List<int>, DateTime)> frames = {};
  DateTime? pktAt; // ได้แพ็กเก็ตจาก Superlink ล่าสุด (null = ยังไม่เคย → เฟิร์มแวร์เก่า / ไม่ใช่รถ CAN)
  final Map<Lamp, DateTime> _onAt = {};

  static const _stale = Duration(milliseconds: 2500);
  // ไฟเลี้ยว: บางรถสัญญาณติดค้างตามก้าน บางรถกะพริบตามหลอด (~85 ครั้ง/นาที) → ดับไม่ถึง 0.7 วิ ถือว่ายังเปิดอยู่
  static const _turnHold = Duration(milliseconds: 700);

  void onFrames(Map<int, List<int>> f) {
    final now = mono();
    pktAt = now;
    for (final e in f.entries) {
      frames[e.key] = (e.value, now);
    }
    for (final l in const [Lamp.left, Lamp.right]) {
      final b = bits[l];
      final d = b == null ? null : f[b.id];
      if (d != null && b!.read(d) == true) _onAt[l] = now;
    }
  }

  /// true/false = รู้สถานะ · null = ไม่มีข้อมูล (รถไม่ส่ง / ยังไม่ได้ต่อ)
  bool? on(Lamp l) {
    final b = bits[l];
    if (b == null) return null;
    final f = frames[b.id];
    if (f == null) return null;
    final now = mono();
    if (now.difference(f.$2) > _stale) return null;
    if (l == Lamp.left || l == Lamp.right) {
      final t = _onAt[l];
      return b.read(f.$1) == true || (t != null && now.difference(t) < _turnHold);
    }
    return b.read(f.$1);
  }

  Set<Lamp> get lit => {for (final l in bits.keys) if (on(l) == true) l};

  /// DN_WATCH: บอก Superlink ว่าให้ฟัง ID ไหน บิตไหน (สูงสุด 6 ID) · ว่าง = เลิกฟัง
  Uint8List packet() {
    final m = <int, List<int>>{};
    for (final b in bits.values) {
      if (m.length >= 6 && !m.containsKey(b.id)) continue;
      (m[b.id] ??= List<int>.filled(8, 0))[b.byte] |= b.mask;
    }
    final d = ByteData(8 + m.length * 10);
    d.setUint32(0, 0x31444944, Endian.little);
    d.setUint8(4, 27);
    d.setUint8(5, m.length);
    var o = 8;
    m.forEach((id, mask) {
      d.setUint16(o, id, Endian.little);
      for (var i = 0; i < 8; i++) {
        d.setUint8(o + 2 + i, mask[i]);
      }
      o += 10;
    });
    return d.buffer.asUint8List();
  }

  /// โหมดจำลอง: วนโชว์ทุกดวง
  void demo(double t) {
    final want = switch ((t / 4).floor() % 6) {
      0 => {Lamp.park},
      1 => {Lamp.low, Lamp.left},
      2 => {Lamp.low},
      3 => {Lamp.low, Lamp.right},
      4 => {Lamp.high},
      _ => {Lamp.low, Lamp.left, Lamp.right},
    };
    final f = <int, List<int>>{};
    bits.forEach((l, b) {
      final d = f[b.id] ??= List<int>.filled(8, 0);
      if (want.contains(l)) d[b.byte] = (d[b.byte] & ~b.mask) | b.val;
    });
    onFrames(f);
  }
}

// ---------------------------------------------------------------- หาบิตเอง
class LampCand {
  const LampCand(this.bit, this.blink);
  final LampBit bit;

  /// บิตกะพริบตามหลอด (ไฟเลี้ยว) ไม่ใช่ติดค้าง
  final bool blink;
}

class _Ph {
  _Ph(this.first) : chg = List<int>.filled(8, 0);
  List<int> first;
  final List<int> chg;
}

/// เทียบช่วง ปิด / เปิด สลับกัน (ช่วงแรก = ปิด) · บิตที่นิ่งทุกช่วง "ปิด" และต่างไปทุกช่วง "เปิด" = ตัวที่น่าจะใช่
///  Superlink ส่งเฉพาะเฟรมที่ข้อมูลเปลี่ยน → ID ที่เงียบในช่วงนั้น = ค่าเดิมจากช่วงก่อน
class LampFinder {
  final Map<int, List<int>> _last = {};
  final List<Map<int, _Ph>> _ph = [];
  bool _run = false;
  bool _settle = false;

  int get phases => _ph.length;
  bool get running => _run;
  int get idCount => _last.length;
  Set<int> get ids => _last.keys.toSet();

  /// เริ่มช่วงใหม่ (ผู้ใช้กดแล้วว่าเปลี่ยนสวิตช์เรียบร้อย) · ช่วงคี่ = ปิด, คู่ = เปิด
  ///  จนกว่าจะเรียก [settled] เฟรมที่มาใช้ตั้งต้นใหม่ (กันค่าเก่าที่ค้างส่ง)
  void begin() {
    _ph.add({for (final e in _last.entries) e.key: _Ph(e.value)});
    _run = true;
    _settle = true;
  }

  void settled() => _settle = false;
  void end() => _run = false;

  void add(int id, List<int> d) {
    if (id > 0x7FF || d.isEmpty) return;
    _last[id] = d;
    if (!_run) return;
    final p = _ph.last[id];
    if (p == null || p.first.length != d.length || _settle) {
      _ph.last[id] = _Ph(d);
      return;
    }
    for (var i = 0; i < d.length && i < 8; i++) {
      p.chg[i] |= p.first[i] ^ d[i];
    }
  }

  List<LampCand> result({LampBit? prefer}) {
    if (_ph.length < 3) return const [];
    final out = <LampCand>[];
    for (final id in _last.keys) {
      final p = [for (final m in _ph) m[id]];
      if (p.any((x) => x == null)) continue;
      final n = p.first!.first.length;
      if (p.any((x) => x!.first.length != n)) continue;
      for (var b = 0; b < n && b < 8; b++) {
        for (var k = 1; k <= 128; k <<= 1) {
          final v0 = p.first!.first[b] & k;
          var steady = true, blink = true;
          for (var i = 0; i < p.length; i++) {
            final chg = p[i]!.chg[b] & k != 0, v = p[i]!.first[b] & k;
            if (i.isEven) {
              if (chg || v != v0) steady = blink = false;
            } else {
              if (chg || v == v0) steady = false;
              if (!chg) blink = false;
            }
          }
          if (steady || blink) out.add(LampCand(LampBit(id, b, k, k ^ v0), blink));
        }
      }
    }
    int rank(LampCand c) => (prefer != null && c.bit.id == prefer.id && c.bit.byte == prefer.byte && c.bit.mask & prefer.mask != 0 ? 0 : 4) + (c.blink ? 1 : 0);
    out.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.bit.id != b.bit.id ? a.bit.id.compareTo(b.bit.id) : a.bit.byte.compareTo(b.bit.byte);
    });
    return out;
  }
}
