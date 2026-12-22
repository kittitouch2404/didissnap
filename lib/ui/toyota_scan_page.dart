import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart' hide Text;

import '../data/custom_pid.dart';
import 'dart:io';

import '../data/honda_db.dart';
import '../data/hub.dart';
import '../data/ts_logger.dart';
import '../platform_info.dart' show kDesktop;
import '../i18n.dart';
import '../settings.dart';
import 'paint_utils.dart';

// ======================================================================
//  สแกนกล่อง Toyota (Didislivelog_T) — อ่านอย่างเดียวทั้งหมด
//   1) หากล่อง: ถาม 0100 ที่ 7E0–7E7 · กล่องที่ตอบ = มีอยู่ในรถ · อ่าน VIN / Calibration ID / ชื่อกล่อง (Mode 09)
//   2) ค่ามาตรฐานของแต่ละกล่อง (Mode 01) → ใส่เป็น Custom PID ได้ (สูตรมาตรฐาน SAE J1979)
//   3) ค่าเฉพาะยี่ห้อ (Mode 21 / 22): ไล่ถาม → เก็บที่ตอบ → เฝ้าดูไบต์ที่ขยับ → แตะไบต์ = ตั้งเป็น Custom PID เอง
//   ไม่มีฐานข้อมูลความหมายของ Toyota → ไบต์ดิบ ผู้ใช้จับคู่เองจากรถจริง
// ======================================================================
const _mono = [FontFeature.tabularFigures()];

/// ค่ามาตรฐาน Mode 01 ที่รู้สูตร (SAE J1979): pid → (ชื่อ, หน่วย, สูตร, ต่ำ, สูง, ทศนิยม)
const Map<int, (String, String, String, double, double, int)> _kStd = {
  0x04: ('ENGINE LOAD', '%', 'A*100/255', 0, 100, 0),
  0x05: ('COOLANT', '°C', 'A-40', -40, 150, 0),
  0x06: ('STFT B1', '%', '(A-128)*100/128', -25, 25, 1),
  0x07: ('LTFT B1', '%', '(A-128)*100/128', -25, 25, 1),
  0x0A: ('FUEL PRESS', 'kPa', 'A*3', 0, 765, 0),
  0x0B: ('MAP', 'kPa', 'A', 0, 255, 0),
  0x0C: ('RPM', 'rpm', '(A*256+B)/4', 0, 8000, 0),
  0x0D: ('SPEED', 'km/h', 'A', 0, 255, 0),
  0x0E: ('TIMING ADV', '°', 'A/2-64', -20, 60, 1),
  0x0F: ('IAT', '°C', 'A-40', -40, 120, 0),
  0x10: ('MAF', 'g/s', '(A*256+B)/100', 0, 300, 1),
  0x11: ('TPS', '%', 'A*100/255', 0, 100, 0),
  0x1F: ('RUN TIME', 's', 'A*256+B', 0, 65535, 0),
  0x23: ('FUEL RAIL', 'kPa', '(A*256+B)*10', 0, 200000, 0),
  0x2F: ('FUEL LEVEL', '%', 'A*100/255', 0, 100, 0),
  0x33: ('BARO', 'kPa', 'A', 0, 255, 0),
  0x3C: ('CAT TEMP', '°C', '(A*256+B)/10-40', -40, 1000, 0),
  0x42: ('ECU VOLT', 'V', '(A*256+B)/1000', 0, 20, 2),
  0x45: ('REL TPS', '%', 'A*100/255', 0, 100, 0),
  0x46: ('AMBIENT', '°C', 'A-40', -40, 80, 0),
  0x49: ('PEDAL D', '%', 'A*100/255', 0, 100, 0),
  0x4C: ('CMD THROTTLE', '%', 'A*100/255', 0, 100, 0),
  0x5C: ('OIL TEMP', '°C', 'A-40', -40, 160, 0),
  0x5E: ('FUEL RATE', 'L/h', '(A*256+B)/20', 0, 50, 1),
};

/// ค่าตัวอย่างสำหรับ Toyota เบนซิน (VVT-i / น็อค) — จากฟอรัม / รายการ Torque ที่คนถอดเอง (FJ Cruiser, Auris, MR2, Prius)
///  ยังไม่ยืนยัน · ใช้ไม่ได้กับเครื่องดีเซล · ต้องเทียบกับ Techstream ก่อนใช้จริง
///  (ชื่อ, คำสั่ง, สูตร, หน่วย, ต่ำ, สูง, ทศนิยม)
const List<(String, String, String, String, double, double, int)> _kGasTry = [
  ('VVT AIM #1', '2144', '(A*256+B)*25/4096', '°CA', -10, 60, 1),
  ('VVT OCV DUTY #1', '2144', '(C*256+D)*399.9/65535', '%', 0, 100, 1),
  ('VVT ANGLE #1', '2144', '(E*256+F)*5/512', '°CA', -10, 60, 1),
  ('VVT EX OCV DUTY', '2144', '(I*256+J)*25/4096', '%', 0, 100, 1),
  ('VVT EX ANGLE', '2144', '(K*256+L)*5/512', '°CA', -10, 60, 1),
  ('KNOCK LEARN', '21B2', '(A*256+B)/32-64', '°CA', -20, 20, 1),
  ('KNOCK FB', '21B2', 'S16(C*256+D)/32', '°CA', -10, 5, 1),
];

class _Ecu {
  _Ecu(this.hdr);
  final int hdr;
  final pids = <int>[];
  String vin = '', calId = '', name = '';
  String get hex => hdr.toRadixString(16).toUpperCase();
  String get role => switch (hdr) {
        0x7E0 => 'กล่องเครื่องยนต์',
        0x7E1 => 'กล่องเกียร์',
        _ => 'กล่อง ${hdr - 0x7E0 + 1}',
      };
}

class _Hit {
  _Hit(this.cmd, this.bytes) : lo = List.of(bytes), hi = List.of(bytes);
  final String cmd;
  List<int> bytes;
  final List<int> lo, hi;
  void update(List<int> b) {
    bytes = b;
    for (var i = 0; i < b.length && i < lo.length; i++) {
      if (b[i] < lo[i]) lo[i] = b[i];
      if (b[i] > hi[i]) hi[i] = b[i];
    }
  }
}

class ToyotaScanPage extends StatefulWidget {
  const ToyotaScanPage({super.key, required this.hub, this.loggerOnly = false});
  final DataHub hub;

  /// Didislivelog (Honda) บน Windows: โชว์เฉพาะตัวบันทึก J2534 (ให้ HDS ใช้แทนสายจริง)
  final bool loggerOnly;
  @override
  State<ToyotaScanPage> createState() => _ToyotaScanPageState();
}

class _ToyotaScanPageState extends State<ToyotaScanPage> {
  static const _ranges22 = ['0000-00FF', '0100-01FF', '1000-10FF', '2000-20FF', 'F100-F1FF', 'F400-F4FF'];

  DataHub get hub => widget.hub;
  final _ecus = <_Ecu>[];
  bool _finding = false;
  String _findMsg = '';

  final _hdr = TextEditingController(text: '7E0');
  final _from = TextEditingController(text: '00');
  final _to = TextEditingController(text: 'FF');
  int _mode = 0x21;
  bool _run = false, _watch = false;
  int _done = 0, _total = 0, _neg = 0, _none = 0;
  String _msg = '';
  final _hits = <_Hit>[];

  // ---------------- ค่าตัวอย่าง Toyota เบนซิน ----------------
  bool _tryBusy = false;
  final _tryRes = <(int, String, List<int>?)>[]; // (ลำดับใน _kGasTry, ผล, ไบต์)

  Future<void> _tryGas() async {
    if (!hub.canRawHdr) {
      _toast(tr('ต่อรถผ่าน Superlink หรือสาย J2534 ก่อน'));
      return;
    }
    setState(() {
      _tryBusy = true;
      _tryRes.clear();
    });
    final got = <String, List<int>?>{};
    for (final cmd in {for (final p in _kGasTry) p.$2}) {
      List<int>? r;
      for (var k = 0; k < 2 && (r == null || r.isEmpty); k++) {
        r = await _ask(0x7E0, cmd);
      }
      got[cmd] = r;
      if (!mounted) return;
    }
    for (var i = 0; i < _kGasTry.length; i++) {
      final p = _kGasTry[i];
      final r = got[p.$2];
      String res;
      if (r == null) {
        res = tr('ไม่ตอบ');
      } else if (r.isEmpty) {
        res = tr('ปฏิเสธ (ไม่มีค่านี้)');
      } else {
        final v = evalFormula(p.$3, r);
        res = v == null ? tr('ไบต์ไม่พอ') : '${v.toStringAsFixed(p.$7)} ${p.$4}';
      }
      _tryRes.add((i, res, r != null && r.isNotEmpty ? r : null));
    }
    if (mounted) setState(() => _tryBusy = false);
  }

  Widget _tryCard() => _card(tr('ลองค่าตัวอย่าง Toyota เบนซิน (VVT-i / น็อค)'), [
        Text(
            tr('ค่าจากฟอรัม / รายการ Torque ที่คนถอดเอง (FJ Cruiser, Auris, MR2, Prius) · ยังไม่ยืนยัน · ใช้ไม่ได้กับเครื่องดีเซล · ถาม 7E0 คำสั่ง 2144 / 21B2 แล้วโชว์ค่าที่ได้ — ดูว่าสมเหตุสมผล (หรือตรงกับ Techstream) ก่อนแตะ ใช้'),
            style: const TextStyle(fontSize: 12, color: Colors.white60)),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonal(
            onPressed: _tryBusy || _run || _watch || _finding ? null : _tryGas,
            child: Text(_tryBusy ? tr('กำลังลอง…') : tr('ลองค่าตัวอย่าง')),
          ),
        ),
        for (final (i, res, b) in _tryRes)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(_kGasTry[i].$1),
            subtitle: Text('7E0 · ${_kGasTry[i].$2} · ${_kGasTry[i].$3}', style: const TextStyle(fontFeatures: _mono)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(res, style: TextStyle(color: b == null ? kGrey : kAccent, fontWeight: FontWeight.w800)),
              if (b != null)
                TextButton(
                  onPressed: () => _toCustom(
                    hdr: '',
                    cmd: _kGasTry[i].$2,
                    name: _kGasTry[i].$1,
                    unit: _kGasTry[i].$4,
                    formula: _kGasTry[i].$3,
                    lo: _kGasTry[i].$5,
                    hi: _kGasTry[i].$6,
                    dec: _kGasTry[i].$7,
                    sample: b,
                  ),
                  child: Text(tr('ใช้')),
                ),
            ]),
          ),
      ]);

  // ---------------- 3) ตัวบันทึก J2534 (Techstream) ----------------
  bool? _tsInst;
  List<(String, String)> _tsDevs = const [];
  String _tsReal = '';
  bool _tsBusy = false;
  List<File> _tsFiles = const [];
  File? _tsFile;
  final _tsHits = <(String, _Hit, int)>[]; // (header, ค่า, จำนวนครั้ง)

  @override
  void initState() {
    super.initState();
    _tsRefresh();
    if (widget.loggerOnly) HondaDb.load().then((_) => mounted ? setState(() {}) : null);
  }

  /// คำสั่ง 22 xxxx ที่ฐานข้อมูล Honda รู้จัก → ชื่อค่าในก้อนนั้น (ไว้ดูว่า HDS อ่านก้อนไหนที่แอปยังไม่มี)
  String _hondaKnown(String cmd) {
    if (!widget.loggerOnly || cmd.length != 6 || !cmd.startsWith('22')) return '';
    final did = int.tryParse(cmd.substring(2), radix: 16);
    if (did == null) return '';
    final l = HondaDb.ofDid(did);
    if (l.isEmpty) return ' · ${tr('ก้อนนี้แอปยังไม่รู้จัก')}';
    final syms = l.map((h) => h.sym).toSet().take(6).join(', ');
    return ' · ${tr('แอปรู้จัก')} ${l.length} ${tr('ค่า')} ($syms${l.length > 6 ? ' …' : ''})';
  }

  Future<void> _tsRefresh() async {
    try {
      // มือถือ: ไม่มีตัวบันทึก J2534 · ใช้เปิดไฟล์จากโหมดดักฟังบัส CAN (Superlink) อย่างเดียว
      final inst = kDesktop ? await TsLogger.installed() : false;
      final devs = kDesktop ? await TsLogger.realDevices() : const <(String, String)>[];
      final files = await TsLogger.files();
      if (!mounted) return;
      setState(() {
        _tsInst = inst;
        _tsDevs = devs;
        _tsReal = TsLogger.realDll;
        if (_tsReal.isEmpty && devs.isNotEmpty) _tsReal = devs.first.$2;
        _tsFiles = files;
      });
    } catch (e) {
      if (mounted) setState(() => _tsInst = false);
    }
  }

  Future<void> _tsInstall() async {
    if (!TsLogger.hasDll) {
      _toast(tr('ไม่พบ j2534log.dll ในโฟลเดอร์โปรแกรม — ติดตั้งโปรแกรมเวอร์ชันใหม่'));
      return;
    }
    if (_tsReal.isEmpty) {
      _toast(tr('เลือกสายจริงก่อน'));
      return;
    }
    setState(() => _tsBusy = true);
    await TsLogger.setReal(_tsReal);
    final ok = await TsLogger.install();
    if (!mounted) return;
    setState(() => _tsBusy = false);
    _toast(ok
        ? (widget.loggerOnly
            ? tr('ติดตั้งตัวบันทึกแล้ว — ใน HDS เลือกอุปกรณ์เป็น "Didis J2534 Logger (HDS)"')
            : tr('ติดตั้งตัวบันทึกแล้ว — ใน Techstream เลือก VIM เป็น "Didis J2534 Logger"'))
        : tr('ติดตั้งไม่สำเร็จ (ต้องกดอนุญาตสิทธิ์ admin)'));
    _tsRefresh();
  }

  Future<void> _tsUninstall() async {
    setState(() => _tsBusy = true);
    final ok = await TsLogger.uninstall();
    if (!mounted) return;
    setState(() => _tsBusy = false);
    _toast(ok ? tr('ถอนตัวบันทึกแล้ว') : tr('ถอนไม่สำเร็จ'));
    _tsRefresh();
  }

  Future<void> _tsOpen(File f) async {
    setState(() {
      _tsFile = f;
      _tsHits.clear();
    });
    final reqs = await TsLogger.parse(f);
    if (!mounted) return;
    setState(() {
      for (final r in reqs) {
        final h = _Hit(r.cmd, r.samples.first.$2);
        for (final s in r.samples.skip(1)) {
          h.update(s.$2);
        }
        _tsHits.add((r.hdr, h, r.samples.length));
      }
    });
    if (reqs.isEmpty) _toast(tr('ไฟล์นี้ไม่มีคำขออ่านค่าที่มีคำตอบ (CAN)'));
  }

  Future<void> _tsUseByte(String hdr, _Hit h, int i) async {
    final l = String.fromCharCode(0x41 + i);
    await _toCustom(hdr: hdr == '7E0' ? '' : hdr, cmd: h.cmd, name: '${h.cmd} $l', unit: '', formula: l, lo: 0, hi: 255, sample: h.bytes);
  }

  Widget _tsCard() {
    final inst = _tsInst;
    final hds = widget.loggerOnly;
    return _card(hds ? tr('บันทึกจาก HDS (J2534 Logger)') : '3) ${tr('บันทึกจาก Techstream (J2534 Logger)')}', [
      Text(
          hds
              ? tr('ให้ HDS ใช้ตัวบันทึกแทนสายจริง: ตัวบันทึกส่งต่อทุกคำสั่งไปที่สายจริงตามเดิม (ไม่สร้าง / ไม่แก้คำสั่ง) แล้วจดว่า HDS ถามอะไร กล่องตอบอะไร → มาเปิดที่นี่ ดูไบต์ที่ขยับ แตะ = ตั้งเป็น Custom PID · บอกด้วยว่าก้อนไหนแอปรู้จักแล้ว')
              : tr('ให้ Techstream ใช้ตัวบันทึกแทนสายจริง: ตัวบันทึกส่งต่อทุกคำสั่งไปที่สายจริงตามเดิม (ไม่สร้าง / ไม่แก้คำสั่ง) แล้วจดว่า Techstream ถามอะไร กล่องตอบอะไร → มาเปิดที่นี่ ดูไบต์ที่ขยับ แตะ = ตั้งเป็น Custom PID'),
          style: const TextStyle(fontSize: 12, color: Colors.white60)),
      const SizedBox(height: 6),
      Text(
          hds
              ? tr('ขั้นตอน: 1) เลือกสายจริง → ติดตั้งตัวบันทึก (กดอนุญาต admin)  2) HDS: เลือกอุปกรณ์สื่อสาร (J2534) เป็น "Didis J2534 Logger (HDS)"  3) เข้า Data List ปล่อยเดินเบา / เร่งเครื่อง สักพัก (ใช้ดูค่าอย่างเดียว ไม่ต้องสั่งทดสอบ / ไม่แฟลช)  4) ปิด HDS แล้วเปิดไฟล์ล่าสุดด้านล่าง · รถ CAN เท่านั้น')
              : tr('ขั้นตอน: 1) เลือกสายจริง → ติดตั้งตัวบันทึก (กดอนุญาต admin)  2) Techstream: Setup → VIM Select → "Didis J2534 Logger"  3) เปิด Data List ปล่อยเดินเบา / เร่งเครื่อง สักพัก  4) ปิด Techstream แล้วเปิดไฟล์ล่าสุดด้านล่าง'),
          style: const TextStyle(fontSize: 12, color: Colors.white70)),
      const SizedBox(height: 10),
      if (kDesktop) ...[
      Row(children: [
        Text('${tr('สถานะ')}: ', style: const TextStyle(fontWeight: FontWeight.w700)),
        Text(
            inst == null
                ? '…'
                : inst
                    ? tr('ติดตั้งแล้ว')
                    : tr('ยังไม่ได้ติดตั้ง'),
            style: TextStyle(color: inst == true ? kAccent : kAmber, fontWeight: FontWeight.w800)),
        const SizedBox(width: 16),
        Expanded(
          child: DropdownButton<String>(
            isExpanded: true,
            value: _tsDevs.any((d) => d.$2 == _tsReal) ? _tsReal : null,
            hint: Text(_tsDevs.isEmpty ? tr('ไม่พบไดรเวอร์สาย J2534 ในเครื่อง') : tr('เลือกสายจริง')),
            items: [for (final d in _tsDevs) DropdownMenuItem(value: d.$2, child: Text('${d.$1}  ·  ${d.$2.split(RegExp(r'[\\/]')).last}'))],
            onChanged: _tsBusy ? null : (v) => setState(() => _tsReal = v ?? ''),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
            onPressed: _tsBusy ? null : _tsInstall,
            icon: const Icon(Icons.download_done),
            label: Text(inst == true ? tr('ติดตั้งใหม่ / เปลี่ยนสาย') : tr('ติดตั้งตัวบันทึก'))),
        if (inst == true) OutlinedButton.icon(onPressed: _tsBusy ? null : _tsUninstall, icon: const Icon(Icons.delete_outline), label: Text(tr('ถอนตัวบันทึก'))),
        OutlinedButton.icon(
            onPressed: () async => Process.run('explorer', [(await TsLogger.logDir()).path]),
            icon: const Icon(Icons.folder_open),
            label: Text(tr('โฟลเดอร์ไฟล์บันทึก'))),
        TextButton.icon(onPressed: _tsRefresh, icon: const Icon(Icons.refresh), label: Text(tr('รีเฟรช'))),
      ]),
      ] else
        Row(children: [
          Expanded(child: Text(tr('มือถือ: เปิดไฟล์ที่บันทึกจากหน้า ดักฟังบัส CAN (Superlink)'), style: const TextStyle(fontSize: 12, color: kGrey))),
          TextButton.icon(onPressed: _tsRefresh, icon: const Icon(Icons.refresh), label: Text(tr('รีเฟรช'))),
        ]),
      const SizedBox(height: 10),
      if (_tsFiles.isEmpty)
        Text(tr('ยังไม่มีไฟล์บันทึก'), style: const TextStyle(color: kGrey))
      else
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final f in _tsFiles.take(8))
            ChoiceChip(
              label: Text('${f.path.split(RegExp(r'[\\/]')).last}  ${(f.lengthSync() / 1024).toStringAsFixed(0)}K'),
              selected: _tsFile?.path == f.path,
              onSelected: (_) => _tsOpen(f),
            ),
        ]),
      if (_tsHits.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('${tr('คำขออ่านค่า')} ${_tsHits.length} ${tr('รายการ')} · ${tr('สีส้ม = ไบต์ที่ขยับระหว่างบันทึก · แตะไบต์ = ตั้งเป็น Custom PID')}',
            style: const TextStyle(fontSize: 12, color: kGrey)),
        for (final (hdr, h, n) in _tsHits)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('$hdr · ${h.cmd} · ${tr('ตอบ')} $n ${tr('ครั้ง')}${_hondaKnown(h.cmd)}',
                  style: const TextStyle(fontSize: 12, color: kAccent, fontFeatures: _mono)),
            ),
            _hitRow(h, onTap: (i) => _tsUseByte(hdr, h, i)),
          ]),
      ],
    ]);
  }

  @override
  void dispose() {
    _run = false;
    _watch = false;
    _finding = false;
    super.dispose();
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  static List<int>? _bytes(String r) {
    if (r.isEmpty || r.length.isOdd || !RegExp(r'^[0-9A-F]+$').hasMatch(r)) return null;
    return [for (var i = 0; i < r.length; i += 2) int.parse(r.substring(i, i + 2), radix: 16)];
  }

  /// ถาม 1 คำสั่ง → ไบต์ข้อมูลหลัง echo · null = ไม่ตอบ · [] = ปฏิเสธ (7F)
  Future<List<int>?> _ask(int hdr, String cmd) async {
    final r = await hub.rawHdr(hdr, cmd);
    if (r == null) return null;
    final b = _bytes(r.toUpperCase().replaceAll(' ', ''));
    if (b == null) return null;
    if (b.isNotEmpty && b[0] == 0x7F) return const [];
    final q = _bytes(cmd)!;
    if (b.length <= q.length || b[0] != q[0] + 0x40) return const [];
    for (var i = 1; i < q.length; i++) {
      if (b[i] != q[i]) return const [];
    }
    return b.sublist(q.length);
  }

  static String _ascii(List<int>? b) {
    if (b == null || b.isEmpty) return '';
    final s = String.fromCharCodes(b.where((c) => c >= 0x20 && c < 0x7F)).trim();
    return s.length >= 4 ? s : '';
  }

  // ---------------- 1) หากล่อง ----------------
  Future<void> _find() async {
    if (!hub.canRawHdr) {
      _toast(tr('ต่อรถผ่าน Superlink หรือสาย J2534 ก่อน'));
      return;
    }
    setState(() {
      _finding = true;
      _ecus.clear();
      _findMsg = tr('กำลังหากล่อง 7E0–7E7…');
    });
    final maps = <String, int>{};
    for (var h = 0x7E0; h <= 0x7E7 && _finding && mounted; h++) {
      List<int>? r;
      for (var t = 0; t < 2 && (r == null || r.isEmpty); t++) {
        r = await _ask(h, '0100');
      }
      if (r == null || r.length < 4) continue;
      final e = _Ecu(h);
      // PID ที่รองรับ: 0100 / 0120 / 0140 … (บิตสุดท้ายของแต่ละชุด = มีชุดถัดไป)
      var base = 0, bm = r;
      while (true) {
        for (var i = 0; i < 32; i++) {
          if ((bm[i ~/ 8] >> (7 - i % 8)) & 1 == 1 && (i + 1) % 32 != 0) e.pids.add(base + i + 1);
        }
        if ((bm[3] & 1) == 0 || base >= 0xC0) break;
        base += 0x20;
        final n = await _ask(h, '01${base.toRadixString(16).padLeft(2, '0').toUpperCase()}');
        if (n == null || n.length < 4) break;
        bm = n;
      }
      e.vin = _ascii(await _ask(h, '0902'));
      e.calId = _ascii(await _ask(h, '0904'));
      e.name = _ascii(await _ask(h, '090A'));
      maps[e.pids.join(',') + e.vin] = (maps[e.pids.join(',') + e.vin] ?? 0) + 1;
      if (mounted) setState(() => _ecus.add(e));
    }
    // K-Line ไม่มี header: ทุกเลขตอบเหมือนกัน → นับเป็นกล่องเครื่องกล่องเดียว
    if (_ecus.length > 1 && maps.length == 1) {
      final first = _ecus.first;
      _ecus
        ..clear()
        ..add(first);
    }
    if (!mounted) return;
    setState(() {
      _finding = false;
      _findMsg = _ecus.isEmpty
          ? tr('ไม่มีกล่องตอบ — ติดเครื่อง / เปิดสวิตช์ ON แล้วลองใหม่')
          : '${tr('เจอ')} ${_ecus.length} ${tr('กล่อง')}';
      if (_ecus.isNotEmpty) _hdr.text = _ecus.first.hex;
    });
  }

  Future<void> _addStd(_Ecu e, int pid) async {
    final d = _kStd[pid]!;
    await _toCustom(
      hdr: e.hdr == 0x7E0 ? '' : e.hex,
      cmd: '01${pid.toRadixString(16).padLeft(2, '0').toUpperCase()}',
      name: e.hdr == 0x7E0 ? d.$1 : '${d.$1} ${e.hex}',
      unit: d.$2,
      formula: d.$3,
      lo: d.$4,
      hi: d.$5,
      dec: d.$6,
    );
  }

  /// ตั้งค่าเป็น Custom PID (ถามช่อง / ชื่อ / สูตร ก่อนบันทึก)
  Future<void> _toCustom(
      {required String hdr,
      required String cmd,
      required String name,
      required String unit,
      required String formula,
      double lo = 0,
      double hi = 255,
      int dec = 0,
      List<int>? sample}) async {
    final s = hub.settings;
    var slot = List.generate(AppSettings.nCustom, (i) => i).firstWhere((i) => !s.customPid(i).valid, orElse: () => 0);
    final nC = TextEditingController(text: name), uC = TextEditingController(text: unit), fC = TextEditingController(text: formula);
    final loC = TextEditingController(text: lo.toStringAsFixed(0)), hiC = TextEditingController(text: hi.toStringAsFixed(0));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final now = sample == null ? null : evalFormula(fC.text, sample);
          return AlertDialog(
            title: Text(tr('ตั้งเป็น Custom PID')),
            content: SizedBox(
              width: 420,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Header ${hdr.isEmpty ? '7DF/7E0' : hdr} · ${tr('คำสั่ง')} $cmd', style: const TextStyle(fontFeatures: _mono)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, children: [
                  for (var i = 0; i < AppSettings.nCustom; i++)
                    ChoiceChip(
                      label: Text('${tr('ช่อง')} ${i + 1}${s.customPid(i).valid ? ' (${s.customPid(i).name})' : ''}'),
                      selected: slot == i,
                      onSelected: (_) => set(() => slot = i),
                    ),
                ]),
                TextField(controller: nC, decoration: InputDecoration(labelText: tr('ชื่อ'))),
                Row(children: [
                  Expanded(child: TextField(controller: fC, decoration: InputDecoration(labelText: tr('สูตร (A = ไบต์แรก)')), onChanged: (_) => set(() {}))),
                  const SizedBox(width: 10),
                  SizedBox(width: 80, child: TextField(controller: uC, decoration: InputDecoration(labelText: tr('หน่วย')))),
                ]),
                Row(children: [
                  Expanded(child: TextField(controller: loC, decoration: InputDecoration(labelText: tr('ต่ำสุด')))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: hiC, decoration: InputDecoration(labelText: tr('สูงสุด')))),
                ]),
                if (sample != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('${tr('ตอนนี้')} = ${now == null ? tr('สูตรผิด') : now.toStringAsFixed(dec)} ${uC.text}',
                        style: const TextStyle(color: kAccent, fontWeight: FontWeight.w800)),
                  ),
                if (s.customPid(slot).valid)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(tr('ช่องนี้มีค่าอยู่แล้ว — จะถูกแทนที่'), style: const TextStyle(color: kAmber, fontSize: 12)),
                  ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('ยกเลิก'))),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('บันทึก'))),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    s.setCustomPid(
        slot,
        CustomPid({
          'on': true,
          'name': nC.text.trim().isEmpty ? cmd : nC.text.trim().toUpperCase(),
          'unit': uC.text.trim(),
          'hdr': hdr,
          'cmd': cmd,
          'f': fC.text.trim().isEmpty ? 'A' : fC.text.trim(),
          'lo': double.tryParse(loC.text) ?? lo,
          'hi': double.tryParse(hiC.text) ?? hi,
          'dec': dec,
        }));
    if (mounted) _toast(langEn.value ? 'Saved as Custom PID slot ${slot + 1}' : 'บันทึกเป็น Custom PID ช่อง ${slot + 1} แล้ว');
  }

  // ---------------- 3) ค่าเฉพาะยี่ห้อ (Mode 21 / 22) ----------------
  Future<void> _scan() async {
    final hdr = encodeHdr(_hdr.text);
    if (hdr == null || hdr == 0) {
      _toast(tr('เลือกกล่องก่อน (เช่น 7E0)'));
      return;
    }
    if (!hub.canRawHdr) {
      _toast(tr('ต่อรถผ่าน Superlink หรือสาย J2534 ก่อน'));
      return;
    }
    final a = int.tryParse(CustomPid.cleanHex(_from.text), radix: 16);
    final b = int.tryParse(CustomPid.cleanHex(_to.text), radix: 16);
    final max = _mode == 0x22 ? 0xFFFF : 0xFF;
    if (a == null || b == null || a > b || b > max) {
      _toast(tr('ช่วงไม่ถูกต้อง'));
      return;
    }
    setState(() {
      _run = true;
      _watch = false;
      _done = 0;
      _total = b - a + 1;
      _neg = 0;
      _none = 0;
      _msg = '';
    });
    var silent = 0;
    for (var id = a; id <= b && _run && mounted; id++) {
      final cmd = _mode == 0x22
          ? '22${id.toRadixString(16).padLeft(4, '0').toUpperCase()}'
          : '21${id.toRadixString(16).padLeft(2, '0').toUpperCase()}';
      final r = await _ask(hdr, cmd);
      if (!mounted) return;
      _done++;
      if (r == null) {
        _none++;
        if (++silent >= 8 && _hits.isEmpty && _neg == 0) {
          _msg = tr('กล่องนี้ไม่ตอบเลย — ลองกล่องอื่น / อีกโหมด (หรือรถยังไม่ติด)');
          break;
        }
      } else {
        silent = 0;
        if (r.isEmpty) {
          _neg++;
        } else {
          final i = _hits.indexWhere((h) => h.cmd == cmd);
          i >= 0 ? _hits[i].update(r) : _hits.add(_Hit(cmd, r));
        }
      }
      if (_done % 4 == 0 || r != null && r.isNotEmpty) setState(() {});
    }
    if (mounted) {
      setState(() {
        _run = false;
        if (_msg.isEmpty) _msg = '${tr('เสร็จ')}: ${tr('ตอบ')} ${_hits.length} · ${tr('ปฏิเสธ')} $_neg · ${tr('เงียบ')} $_none';
      });
    }
  }

  Future<void> _watchLoop() async {
    final hdr = encodeHdr(_hdr.text);
    if (hdr == null || _hits.isEmpty) return;
    setState(() => _watch = true);
    while (_watch && mounted) {
      for (final h in List.of(_hits)) {
        if (!_watch || !mounted) break;
        final r = await _ask(hdr, h.cmd);
        if (r != null && r.isNotEmpty) h.update(r);
      }
      if (mounted) setState(() {});
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  Future<void> _useByte(_Hit h, int i) async {
    final l = String.fromCharCode(0x41 + i); // ไบต์ที่ i = ตัวอักษร A, B, C …
    final h2 = CustomPid.cleanHex(_hdr.text);
    await _toCustom(
      hdr: h2 == '7E0' ? '' : h2,
      cmd: h.cmd,
      name: '${h.cmd} $l',
      unit: '',
      formula: l,
      lo: 0,
      hi: 255,
      sample: h.bytes,
    );
  }

  // ---------------- หน้าจอ ----------------
  Widget _card(String title, List<Widget> kids) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            ...kids,
          ]),
        ),
      );

  Widget _ecuTile(_Ecu e) {
    final std = e.pids.where(_kStd.containsKey).toList();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(border: Border.all(color: const Color(0xFF333333)), borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(e.hex, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: kAccent, fontFeatures: _mono)),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(e.role) + (e.name.isEmpty ? '' : ' · ${e.name}'), style: const TextStyle(fontWeight: FontWeight.w700))),
          TextButton(
            onPressed: _run || _watch ? null : () => setState(() => _hdr.text = e.hex),
            child: Text(tr('สแกนค่าเฉพาะของกล่องนี้')),
          ),
        ]),
        if (e.vin.isNotEmpty) Text('VIN ${e.vin}', style: const TextStyle(fontSize: 12, color: kGrey, fontFeatures: _mono)),
        if (e.calId.isNotEmpty) Text('Calibration ID ${e.calId}', style: const TextStyle(fontSize: 12, color: kGrey, fontFeatures: _mono)),
        const SizedBox(height: 4),
        Text('${tr('ค่ามาตรฐานที่ตอบ')} ${e.pids.length} PID'
            '${e.pids.isEmpty ? '' : ': ${e.pids.map((p) => p.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ')}'}',
            style: const TextStyle(fontSize: 12, color: kGrey, fontFeatures: _mono)),
        if (std.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(tr('แตะเพื่อตั้งเป็น Custom PID:'), style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in std)
              ActionChip(
                visualDensity: VisualDensity.compact,
                label: Text('${_kStd[p]!.$1} (${p.toRadixString(16).padLeft(2, '0').toUpperCase()})', style: const TextStyle(fontSize: 12)),
                onPressed: () => _addStd(e, p),
              ),
          ]),
        ],
      ]),
    );
  }

  Widget _hitRow(_Hit h, {void Function(int i)? onTap}) {
    final n = h.bytes.length.clamp(0, 40);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFF262626)))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 80, child: Text(h.cmd, style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: _mono))),
        Expanded(
          child: Wrap(spacing: 4, runSpacing: 4, children: [
            for (var i = 0; i < n; i++)
              Tooltip(
                message: '${tr('ไบต์')} ${String.fromCharCode(0x41 + i)} · ${tr('แตะ = ตั้งเป็น Custom PID')}',
                child: InkWell(
                  onTap: () => onTap == null ? _useByte(h, i) : onTap(i),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 54,
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    decoration: BoxDecoration(
                      border: Border.all(color: h.lo[i] != h.hi[i] ? kAccent : const Color(0xFF333333)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Column(children: [
                      Text(String.fromCharCode(0x41 + i), style: const TextStyle(fontSize: 9, color: kGrey)),
                      Text('${h.bytes[i]}',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w800, color: h.lo[i] != h.hi[i] ? kAccent : Colors.white, fontFeatures: _mono)),
                      if (h.lo[i] != h.hi[i]) Text('${h.lo[i]}–${h.hi[i]}', style: const TextStyle(fontSize: 9, color: kAccent)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loggerOnly) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('บันทึกจาก HDS / ไฟล์ดักฟัง'))),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
          Text(tr('ใช้กับรถของคุณเอง · ตัวบันทึกแค่จดข้อความที่ผ่านสาย ไม่สั่งงานกล่องเอง'),
              style: const TextStyle(fontSize: 13, color: Colors.white70)),
          const SizedBox(height: 10),
          _tsCard(),
        ]),
      );
    }
    final d = hub.data;
    return Scaffold(
      appBar: AppBar(title: Text(tr('สแกนกล่อง Toyota'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Text(
            tr('อ่านอย่างเดียว ไม่เขียน / ไม่แฟลชกล่อง · ใช้กับ Superlink หรือสาย J2534 · ติดเครื่อง (หรือสวิตช์ ON) ไว้ก่อนสแกน'),
            style: const TextStyle(fontSize: 13, color: Colors.white70)),
        const SizedBox(height: 10),
        _card('1) ${tr('หากล่องในรถ')}', [
          Text(tr('ถามกล่องเลข 7E0–7E7 (OBD2 มาตรฐาน) · กล่องที่ตอบ = มีในรถ · อ่าน VIN / Calibration ID / ชื่อกล่อง และค่ามาตรฐานที่กล่องนั้นมี'),
              style: const TextStyle(fontSize: 12, color: Colors.white60)),
          const SizedBox(height: 8),
          Row(children: [
            _finding
                ? FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: kRed),
                    onPressed: () => setState(() => _finding = false),
                    icon: const Icon(Icons.stop),
                    label: Text(tr('หยุด')))
                : FilledButton.icon(
                    onPressed: _run || _watch ? null : _find, icon: const Icon(Icons.radar), label: Text(tr('หากล่อง'))),
            const SizedBox(width: 12),
            if (_finding) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 8),
            Expanded(child: Text(_findMsg, style: const TextStyle(color: kAccent, fontWeight: FontWeight.w700))),
          ]),
          for (final e in _ecus) _ecuTile(e),
        ]),
        const SizedBox(height: 10),
        _tryCard(),
        const SizedBox(height: 10),
        _card('2) ${tr('ค่าเฉพาะยี่ห้อ (Mode 21 / 22)')}', [
          Text(
              tr('ไล่ถามทีละหมายเลข เก็บเฉพาะที่กล่องตอบ → กด เฝ้าดู แล้วเร่งเครื่อง / เปิดแอร์ / รอเครื่องร้อน → ไบต์ที่ขยับตาม (สีส้ม) = ค่านั้น → แตะไบต์ = ตั้งเป็น Custom PID (ตั้งชื่อ / สูตร / หน่วยเอง)'),
              style: const TextStyle(fontSize: 12, color: Colors.white60)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in (_ecus.isEmpty ? [_Ecu(0x7E0), _Ecu(0x7E1)] : _ecus))
              ChoiceChip(
                label: Text('${e.hex} · ${tr(e.role)}'),
                selected: CustomPid.cleanHex(_hdr.text) == e.hex,
                onSelected: _run || _watch ? null : (_) => setState(() => _hdr.text = e.hex),
              ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            SizedBox(
              width: 110,
              child: TextField(
                controller: _hdr,
                enabled: !_run && !_watch,
                decoration: const InputDecoration(labelText: 'Header', isDense: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 16),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0x21, label: Text('Mode 21')),
                ButtonSegment(value: 0x22, label: Text('Mode 22')),
              ],
              selected: {_mode},
              onSelectionChanged: _run || _watch
                  ? null
                  : (v) => setState(() {
                        _mode = v.first;
                        _from.text = _mode == 0x22 ? '0000' : '00';
                        _to.text = _mode == 0x22 ? '00FF' : 'FF';
                      }),
            ),
            const SizedBox(width: 16),
            SizedBox(
                width: 80,
                child: TextField(controller: _from, enabled: !_run, decoration: InputDecoration(labelText: tr('จาก'), isDense: true))),
            const SizedBox(width: 10),
            SizedBox(
                width: 80, child: TextField(controller: _to, enabled: !_run, decoration: InputDecoration(labelText: tr('ถึง'), isDense: true))),
          ]),
          if (_mode == 0x22) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 4, runSpacing: 4, children: [
              for (final r in _ranges22)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(r, style: const TextStyle(fontSize: 12)),
                  onPressed: _run
                      ? null
                      : () => setState(() {
                            _from.text = r.substring(0, 4);
                            _to.text = r.substring(5);
                          }),
                ),
            ]),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _run
                ? FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: kRed),
                    onPressed: () => setState(() => _run = false),
                    icon: const Icon(Icons.stop),
                    label: Text(tr('หยุด')))
                : FilledButton.icon(
                    onPressed: _watch || _finding ? null : _scan, icon: const Icon(Icons.search), label: Text(tr('สแกน'))),
            _watch
                ? FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: kRed),
                    onPressed: () => setState(() => _watch = false),
                    icon: const Icon(Icons.stop),
                    label: Text(tr('หยุดเฝ้าดู')))
                : OutlinedButton.icon(
                    onPressed: _run || _hits.isEmpty ? null : _watchLoop, icon: const Icon(Icons.visibility), label: Text(tr('เฝ้าดู'))),
            TextButton(onPressed: _run || _watch || _hits.isEmpty ? null : () => setState(_hits.clear), child: Text(tr('ล้างรายการ'))),
            Text(
                'RPM ${d.rpm.toStringAsFixed(0)} · ${tr('น้ำ')} ${d.ect == null ? '--' : d.ect!.toStringAsFixed(0)}°C · TPS ${d.tps == null ? '--' : d.tps!.toStringAsFixed(0)}%',
                style: const TextStyle(color: kAmber, fontWeight: FontWeight.w700)),
          ]),
          if (_run || _total > 0) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(value: _total == 0 ? 0 : _done / _total),
            const SizedBox(height: 4),
            Text('$_done / $_total · ${tr('ตอบ')} ${_hits.length} · ${tr('ปฏิเสธ')} $_neg · ${tr('เงียบ')} $_none',
                style: const TextStyle(fontSize: 12, color: kGrey)),
          ],
          if (_msg.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(_msg, style: const TextStyle(color: kAccent, fontWeight: FontWeight.w700))),
          const SizedBox(height: 6),
          for (final h in _hits) _hitRow(h),
          if (_hits.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  tr('ตัวเลข = ค่าไบต์ (0–255) · ตัวอักษรบน = ชื่อในสูตร (A, B, C …) · สีส้ม = ค่าเคยเปลี่ยน (ต่ำสุด–สูงสุด) · ระหว่างสแกน/เฝ้าดู ค่าบนหน้าปัดจะช้าลงชั่วคราว'),
                  style: const TextStyle(fontSize: 11, color: Colors.white38)),
            ),
        ]),
        const SizedBox(height: 10),
        _tsCard(),
      ]),
    );
  }
}
