// esp_flasher.dart — อัปโหลดเฟิร์มแวร์เข้า ESP32 ผ่านสาย (คุยกับ ROM bootloader ในชิปตรง ๆ แบบเดียวกับ esptool --no-stub)
//  ไม่ผูกกับ Flutter / Android: ช่องส่งข้อมูลเป็น EspPort → ทดสอบกับ ESP32 จำลอง (QEMU) ได้
//  ROM อยู่ในชิป ลบไม่ได้: แฟลชหลุดกลางทาง เสียบแล้วทำใหม่ได้เสมอ
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// ช่องต่อกับบอร์ด
abstract class EspPort {
  /// ข้อมูลที่บอร์ดส่งมา · stream จบ / error = สายหลุด
  Stream<List<int>> get input;
  Future<bool> write(Uint8List b);
  /// สายควบคุม (true = ดึงลง): RTS → ขารีเซ็ต · DTR → ขา BOOT
  Future<void> lines({required bool dtr, required bool rts});
  Future<void> baud(int v);
}

class EspFail implements Exception {
  EspFail(this.msg);
  final String msg;
  @override
  String toString() => msg;
}

// ---------------------------------------------------------------- ตรวจไฟล์
enum EspKind { app, full }

class EspImage {
  EspImage(this.kind, this.data);
  final EspKind kind;
  final Uint8List data;

  static int _u16(List<int> b, int i) => b[i] | b[i + 1] << 8;

  static String _chip(int id) => switch (id) { 0 => 'ESP32', 2 => 'ESP32-S2', 5 => 'ESP32-C3', 9 => 'ESP32-S3', 13 => 'ESP32-C6', _ => 'ชิปอื่น ($id)' };

  /// ตรวจว่าเป็นไฟล์ของ ESP32 รุ่นแรก (ชิปบน CYD 2.8") · ไม่ใช่ = โยน EspFail พร้อมบอกว่าเป็นไฟล์อะไร
  static EspImage parse(Uint8List b, {int flashSize = 4 << 20}) {
    if (b.length < 0x1000) throw EspFail('ไฟล์เล็กเกินไป ไม่ใช่เฟิร์มแวร์ .bin');
    if (b[0] == 0x50 && b[1] == 0x4B) throw EspFail('เป็นไฟล์ zip ต้องแตกไฟล์ก่อน แล้วเลือก .bin');
    if (b.length > flashSize) throw EspFail('ไฟล์ใหญ่กว่าความจำของจอ CYD (${(b.length / 1048576).toStringAsFixed(1)} MB) น่าจะเป็นไฟล์ของจอรุ่นอื่น');
    // ไฟล์เต็มชิป (merged): ESP32 รุ่นแรกมี bootloader ที่ 0x1000 ตารางพาร์ทิชันที่ 0x8000
    final hasTable = b.length > 0x8020 && b[0x8000] == 0xAA && b[0x8001] == 0x50;
    if (hasTable && b[0x1000] == 0xE9 && b[0] != 0xE9) {
      final id = _u16(b, 0x100C);
      if (id != 0) throw EspFail('ไฟล์นี้เป็นของ ${_chip(id)} ไม่ใช่จอ CYD 2.8"');
      // ตัดส่วนว่าง (0xFF) ท้ายไฟล์ทิ้ง: ไม่ต้องส่ง
      var n = b.length;
      while (n > 0x9000 && b[n - 1] == 0xFF) {
        n--;
      }
      n = (n + 0xFFF) & ~0xFFF;
      return EspImage(EspKind.full, n >= b.length ? b : Uint8List.sublistView(b, 0, n));
    }
    if (b[0] != 0xE9) throw EspFail('ไฟล์นี้ไม่ใช่เฟิร์มแวร์ ESP32 (.bin)');
    final id = _u16(b, 12);
    if (id != 0) throw EspFail('ไฟล์นี้เป็นของ ${_chip(id)} ไม่ใช่จอ CYD 2.8"');
    // โปรแกรม (.ino.bin) มีป้าย esp_app_desc ที่ 0x20 · ไม่มี = น่าจะเป็น bootloader
    if (!(b[32] == 0x32 && b[33] == 0x54 && b[34] == 0xCD && b[35] == 0xAB)) {
      throw EspFail('ไฟล์นี้เป็นแค่ bootloader ให้เลือกไฟล์โปรแกรม (.ino.bin) หรือไฟล์เต็ม (_full.bin)');
    }
    return EspImage(EspKind.app, b);
  }
}

class EspPart {
  const EspPart(this.type, this.sub, this.offset, this.size, this.label);
  final int type, sub, offset, size;
  final String label;
  bool get isOta => type == 0 && sub >= 0x10 && sub < 0x20;

  static List<EspPart> parse(List<int> b) {
    final l = <EspPart>[];
    for (var i = 0; i + 32 <= b.length; i += 32) {
      if (b[i] != 0xAA || b[i + 1] != 0x50) break;
      int u(int k) => b[i + k] | b[i + k + 1] << 8 | b[i + k + 2] << 16 | b[i + k + 3] << 24;
      final nm = b.sublist(i + 12, i + 28).takeWhile((c) => c != 0).toList();
      l.add(EspPart(b[i + 2], b[i + 3], u(4), u(8), latin1.decode(nm)));
    }
    return l;
  }

  /// ช่องโปรแกรมที่บอร์ดจะบูต · [otaSeq] = เลขลำดับจาก otadata 2 ชุด (0xFFFFFFFF = ว่าง)
  static EspPart? boot(List<EspPart> t, List<int> otaSeq) {
    final ota = t.where((p) => p.isOta).toList()..sort((a, b) => a.sub - b.sub);
    final fac = t.where((p) => p.type == 0 && p.sub == 0).toList();
    var m = -1;
    for (final s in otaSeq) {
      if (s != 0 && s != 0xFFFFFFFF && s > m) m = s;
    }
    if (ota.isNotEmpty && m > 0) return ota[(m - 1) % ota.length];
    if (fac.isNotEmpty) return fac.first;
    return ota.isEmpty ? null : ota.first;
  }
}

// ---------------------------------------------------------------- แฟลช
enum EspStep { connect, needBoot, check, erase, write, verify, done }

class EspFlasher {
  EspFlasher(this.port, {this.onStep, this.log, this.confirm, this.fast = 460800});
  final EspPort port;
  final void Function(EspStep step, double progress)? onStep;
  final void Function(String)? log;
  /// ถามผู้ใช้ก่อนทำต่อ (เช่น บอร์ดดูไม่เหมือน CYD) · null = ทำต่อเลย
  final Future<bool> Function(String)? confirm;
  final int fast;

  static const _blk = 0x400;
  StreamSubscription<List<int>>? _sub;
  final _q = <Uint8List>[];
  Completer<void>? _wake;
  bool _gone = false, cancelled = false;
  final _rx = BytesBuilder();
  bool _in = false, _esc = false;

  void _open() {
    _sub = port.input.listen(_feed, onError: (_) => _lost(), onDone: _lost);
  }

  void _lost() {
    _gone = true;
    _ping();
  }

  void _ping() {
    final w = _wake;
    _wake = null;
    if (w != null && !w.isCompleted) w.complete();
  }

  void _feed(List<int> d) {
    for (final c in d) {
      if (c == 0xC0) {
        if (_in && _rx.length > 0) {
          _q.add(_rx.takeBytes());
          _in = false;
          _ping();
        } else {
          _rx.clear();
          _in = true;
        }
        _esc = false;
      } else if (!_in) {
        continue; // ข้อความบูตของบอร์ด
      } else if (_esc) {
        _esc = false;
        _rx.addByte(c == 0xDC ? 0xC0 : c == 0xDD ? 0xDB : c);
      } else if (c == 0xDB) {
        _esc = true;
      } else {
        _rx.addByte(c);
        if (_rx.length > 8192) {
          _rx.clear();
          _in = false;
        }
      }
    }
  }

  static Uint8List slip(List<int> d) {
    final o = BytesBuilder()..addByte(0xC0);
    for (final c in d) {
      if (c == 0xC0) {
        o.add(const [0xDB, 0xDC]);
      } else if (c == 0xDB) {
        o.add(const [0xDB, 0xDD]);
      } else {
        o.addByte(c);
      }
    }
    o.addByte(0xC0);
    return o.takeBytes();
  }

  static Uint8List _le(List<int> v) {
    final b = ByteData(v.length * 4);
    for (var i = 0; i < v.length; i++) {
      b.setUint32(i * 4, v[i], Endian.little);
    }
    return b.buffer.asUint8List();
  }

  void _alive() {
    if (_gone) throw EspFail('สาย USB หลุด เสียบใหม่แล้วลองอีกครั้ง');
    if (cancelled) throw EspFail('ยกเลิกแล้ว');
  }

  Future<void> _send(int op, Uint8List data, [int chk = 0]) async {
    final h = ByteData(8)
      ..setUint8(1, op)
      ..setUint16(2, data.length, Endian.little)
      ..setUint32(4, chk, Endian.little);
    if (!await port.write(slip([...h.buffer.asUint8List(), ...data]))) {
      _alive();
      throw EspFail('ส่งข้อมูลเข้าบอร์ดไม่ได้');
    }
  }

  /// รอคำตอบของคำสั่ง op · null = หมดเวลา · (value, data ไม่รวมสถานะ 4 ไบต์ท้าย)
  Future<(int, Uint8List)?> _reply(int op, Duration timeout) async {
    final end = DateTime.now().add(timeout);
    while (true) {
      _alive();
      while (_q.isNotEmpty) {
        final r = _q.removeAt(0);
        if (r.length < 8 || r[0] != 1 || r[1] != op) continue;
        final n = r[2] | r[3] << 8;
        if (r.length < 8 + n || n < 4) continue;
        final v = r[4] | r[5] << 8 | r[6] << 16 | r[7] << 24;
        final st = 8 + n - 4;
        if (r[st] != 0) throw EspFail('บอร์ดปฏิเสธคำสั่ง ${op.toRadixString(16)} (รหัส ${r[st + 1].toRadixString(16)})');
        return (v, Uint8List.sublistView(r, 8, st));
      }
      final left = end.difference(DateTime.now());
      if (left <= Duration.zero) return null;
      final w = _wake = Completer<void>();
      await w.future.timeout(left, onTimeout: () {});
    }
  }

  Future<(int, Uint8List)> _cmd(int op, Uint8List data, {int chk = 0, int ms = 3000}) async {
    _alive();
    await _send(op, data, chk);
    final r = await _reply(op, Duration(milliseconds: ms));
    if (r == null) throw EspFail('บอร์ดไม่ตอบ (คำสั่ง ${op.toRadixString(16)})');
    return r;
  }

  static Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  /// รีเซ็ตเข้าโหมดอัปโหลด (วงจร auto-reset บนบอร์ด: RTS = รีเซ็ต · DTR = BOOT)
  Future<void> _toBoot(int hold) async {
    await port.lines(dtr: false, rts: false);
    await port.lines(dtr: false, rts: true);
    await _wait(100);
    await port.lines(dtr: true, rts: false);
    await _wait(hold);
    await port.lines(dtr: false, rts: false);
  }

  Future<void> reset() async {
    await port.lines(dtr: false, rts: true);
    await _wait(120);
    await port.lines(dtr: false, rts: false);
  }

  Future<bool> _sync() async {
    final d = Uint8List.fromList([0x07, 0x07, 0x12, 0x20, ...List.filled(32, 0x55)]);
    for (var i = 0; i < 5; i++) {
      _q.clear();
      await _send(0x08, d);
      try {
        if (await _reply(0x08, const Duration(milliseconds: 160)) != null) {
          // ROM ตอบ sync ซ้ำหลายครั้ง: รอให้หมดก่อน
          await _wait(120);
          _q.clear();
          return true;
        }
      } on EspFail {
        _alive();
      }
    }
    return false;
  }

  Future<void> _connect() async {
    onStep?.call(EspStep.connect, 0);
    await port.baud(115200);
    for (var i = 0; i < 24; i++) {
      _alive();
      if (i == 4) {
        log?.call('บอร์ดยังไม่เข้าโหมดอัปโหลด: ให้กดปุ่ม BOOT ค้าง');
        onStep?.call(EspStep.needBoot, 0);
      }
      await _toBoot(i.isEven ? 60 : 550);
      if (await _sync()) return;
    }
    throw EspFail('บอร์ดไม่เข้าโหมดอัปโหลด ลองกดปุ่ม BOOT ค้างไว้ แตะปุ่ม RST แล้วกดเริ่มใหม่ (ถ้าไม่ได้ ลองเปลี่ยนสาย USB)');
  }

  /// อ่านแฟลช (ROM อ่านได้ครั้งละ 64 ไบต์) — ใช้กับก้อนเล็ก ๆ เท่านั้น
  Future<Uint8List> _read(int at, int n) async {
    final o = BytesBuilder();
    for (var i = 0; i < n; i += 64) {
      final r = (await _cmd(0x0E, _le([at + i, 64]))).$2;
      if (r.length < 64) throw EspFail('อ่านแฟลชไม่ได้');
      o.add(r.sublist(0, 64));
    }
    return o.takeBytes();
  }

  Future<void> _write(int at, Uint8List d) async {
    final n = (d.length + _blk - 1) ~/ _blk;
    onStep?.call(EspStep.erase, 0);
    // ลบแฟลชทั้งช่วงก่อน: ~10-30 วิต่อ MB
    await _cmd(0x02, _le([n * _blk, n, _blk, at]), ms: 20000 + 45000 * d.length ~/ (1 << 20));
    onStep?.call(EspStep.write, 0);
    for (var i = 0; i < n; i++) {
      final b = Uint8List(_blk)..fillRange(0, _blk, 0xFF);
      final from = i * _blk, to = from + _blk > d.length ? d.length : from + _blk;
      b.setRange(0, to - from, d, from);
      var ck = 0xEF;
      for (final c in b) {
        ck ^= c;
      }
      await _cmd(0x03, Uint8List.fromList([..._le([_blk, i, 0, 0]), ...b]), chk: ck, ms: 8000);
      if (i % 8 == 0 || i == n - 1) onStep?.call(EspStep.write, (i + 1) / n);
    }
    onStep?.call(EspStep.verify, 0);
    final r = (await _cmd(0x13, _le([at, d.length, 0, 0]), ms: 10000 + 10000 * d.length ~/ (1 << 20))).$2;
    final got = r.length >= 32 ? latin1.decode(r.sublist(0, 32)).toLowerCase() : [for (final x in r.take(16)) x.toRadixString(16).padLeft(2, '0')].join();
    final want = md5.convert(d).toString();
    log?.call('MD5 ${got == want ? 'ตรง' : 'ไม่ตรง'} ($want)');
    if (got != want) throw EspFail('ตรวจแล้วข้อมูลในจอไม่ตรงกับไฟล์ ลองใหม่อีกครั้ง');
  }

  /// อัปโหลดทั้งขั้นตอน · ผิดพลาด = โยน EspFail
  Future<void> run(EspImage img) async {
    _open();
    try {
      try {
        await _session(img, fast);
      } on EspFail catch (e) {
        // ความเร็วสูงไม่ไหว (สายยาว / สายไม่ดี) → ทำใหม่ที่ 115200
        if (_gone || cancelled || fast <= 115200 || !_linkErr) rethrow;
        log?.call('$e · ลองใหม่ที่ความเร็วต่ำ');
        _q.clear();
        await _session(img, 115200);
      }
      onStep?.call(EspStep.done, 1);
    } finally {
      if (!_gone) {
        try {
          await reset();
        } catch (_) {}
      }
      await _sub?.cancel();
    }
  }

  /// ผิดพลาดหลังคุยกับชิปได้แล้ว (น่าจะเพราะสาย ไม่ใช่เพราะไฟล์)
  bool _linkErr = false;

  Future<void> _session(EspImage img, int rate) async {
    _linkErr = false;
    await _connect();
    onStep?.call(EspStep.check, 0);
    final magic = (await _cmd(0x0A, _le([0x40001000]))).$1;
    log?.call('ชิป 0x${magic.toRadixString(16)}');
    if (magic != 0x00F01D83) throw EspFail('บอร์ดที่เสียบไม่ใช่ ESP32 รุ่นที่จอ CYD 2.8" ใช้ (รหัสชิป ${magic.toRadixString(16)})');
    await _cmd(0x0D, _le([0, 0]));
    await _cmd(0x0B, _le([0, 4 << 20, 0x10000, 0x1000, 0x100, 0xFFFF]));

    var at = 0;
    final table = EspPart.parse(await _read(0x8000, 320));
    log?.call(table.isEmpty ? 'ในจอไม่มีตารางพาร์ทิชัน' : 'พาร์ทิชัน: ${table.map((p) => p.label).join(', ')}');
    if (table.where((p) => p.isOta).length > 1 && confirm != null) {
      if (!await confirm!('บอร์ดนี้แบ่งพื้นที่แบบเดียวกับ Superlink ไม่เหมือนจอ CYD แน่ใจว่าเสียบจอ CYD อยู่?')) {
        cancelled = true;
        throw EspFail('ยกเลิกแล้ว');
      }
    }
    if (img.kind == EspKind.app) {
      final od = table.where((p) => p.type == 1 && p.sub == 0).firstOrNull;
      final seq = <int>[];
      if (od != null) {
        for (final o in [0, 0x1000]) {
          final b = await _read(od.offset + o, 64);
          seq.add(b[0] | b[1] << 8 | b[2] << 16 | b[3] << 24);
        }
      }
      final p = EspPart.boot(table, seq);
      if (p == null) throw EspFail('จอนี้ยังไม่เคยลงโปรแกรม ให้เลือก "ลงใหม่ทั้งหมด" (ไฟล์ _full.bin)');
      if (img.data.length > p.size) throw EspFail('พื้นที่โปรแกรมในจอเล็กกว่าไฟล์ ให้เลือก "ลงใหม่ทั้งหมด" (ไฟล์ _full.bin)');
      at = p.offset;
    }
    _linkErr = true;
    if (rate != 115200) {
      await _cmd(0x0F, _le([rate, 0]));
      await port.baud(rate);
      await _wait(60);
      _q.clear();
      await _cmd(0x0A, _le([0x40001000]), ms: 1000);
    }
    log?.call('เขียน ${img.data.length ~/ 1024} KB ที่ 0x${at.toRadixString(16)} · $rate');
    await _write(at, img.data);
  }
}
