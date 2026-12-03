// desk_tools.dart — เครื่องมือบนคอม: ข้อมูลรถก่อนเริ่มงาน · ตั้งค่าอัดอัตโนมัติ / แจ้งเตือน · แถบเตือนบนจอ
import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart' show SystemSound, SystemSoundType;
import '../i18n.dart';

import '../data/hub.dart';
import '../data/runs.dart';
import '../data/services.dart';
import '../settings.dart';

/// ข้อมูลรถ / งานจูน: รุ่น · ทะเบียน · ลูกค้า · ของที่แต่ง → ใช้ตั้งชื่อโฟลเดอร์ ไฟล์ และหัวรายงาน
Future<void> showSessionDialog(BuildContext context, AppSettings s) async {
  final model = TextEditingController(text: s.sessModel), plate = TextEditingController(text: s.runCar);
  final cust = TextEditingController(text: s.sessCustomer), note = TextEditingController(text: s.sessNote);
  final next = await Runs.nextRun(s);
  if (!context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('ข้อมูลรถ / เริ่มงาน'),
      content: SizedBox(
        width: 460,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: model, autofocus: true, decoration: const InputDecoration(labelText: 'รุ่นรถ', hintText: 'เช่น Jazz GK / Civic FD 2.0')),
          const SizedBox(height: 8),
          TextField(controller: plate, decoration: const InputDecoration(labelText: 'ทะเบียน', hintText: 'เช่น ชธ 6666')),
          const SizedBox(height: 8),
          TextField(controller: cust, decoration: const InputDecoration(labelText: 'ลูกค้า / เจ้าของ (ไม่ใส่ก็ได้)')),
          const SizedBox(height: 8),
          TextField(
            controller: note,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'ของที่แต่ง / หมายเหตุรถ (ไม่ใส่ก็ได้)', hintText: 'เช่น หัวฉีด 440cc · ท่อ 2 นิ้ว · กล่อง Hondata'),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'รอบวิ่งจะเก็บในโฟลเดอร์ทะเบียน และนับรอบต่อเอง (ถัดไป = รอบที่ $next)',
              style: const TextStyle(fontSize: 12, color: Colors.white54),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () {
            model.clear();
            plate.clear();
            cust.clear();
            note.clear();
          },
          child: const Text('ล้าง (รถคันใหม่)'),
        ),
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('เริ่มงาน')),
      ],
    ),
  );
  if (ok != true) return;
  s.sessModel = model.text.trim();
  s.runCar = plate.text.trim();
  s.sessCustomer = cust.text.trim();
  s.sessNote = note.text.trim();
}

/// ตั้งค่าอัดอัตโนมัติ + แจ้งเตือนบนจอ
Future<void> showDeskSettings(BuildContext context, AppSettings s) async {
  Widget row(String label, int v, List<int> opts, ValueChanged<int> on, {String Function(int)? fmt}) => Row(children: [
        Expanded(child: Text(label)),
        DropdownButton<int>(
          value: opts.contains(v) ? v : opts.first,
          items: [for (final o in opts) DropdownMenuItem(value: o, child: Text(fmt == null ? '$o' : fmt(o)))],
          onChanged: (x) => on(x ?? v),
        ),
      ]);
  String off(int v, String Function(int) f) => v == 0 ? 'ปิด' : f(v);
  await showDialog<void>(
    context: context,
    builder: (ctx) => ListenableBuilder(
      listenable: s,
      builder: (ctx, _) => AlertDialog(
        title: const Text('อัดอัตโนมัติ / แจ้งเตือน'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('อัด log อัตโนมัติ'),
                subtitle: const Text('เริ่มเองเมื่อเข้าเงื่อนไข · หยุดเองหลังถอนคันเร่ง · บันทึกเป็นรอบถัดไปของรถ'),
                value: s.autoRecOn,
                onChanged: (v) => s.autoRecOn = v,
              ),
              row('เริ่มเมื่อ รอบ ≥', s.autoRecRpm, const [1500, 2000, 2500, 3000, 3500, 4000], (v) => s.autoRecRpm = v),
              row('และ คันเร่ง ≥ (%)', s.autoRecTps, const [50, 70, 80, 90, 95], (v) => s.autoRecTps = v),
              row('หรือ MAP ≥ (kPa)', s.autoRecMap, const [0, 80, 90, 95, 100, 120], (v) => s.autoRecMap = v, fmt: (v) => off(v, (x) => '$x')),
              row('หยุดเมื่อ คันเร่ง < (%)', s.autoRecStopTps, const [5, 10, 20, 30, 50], (v) => s.autoRecStopTps = v),
              row('นาน (วินาที)', s.autoRecHold, const [1, 2, 3, 5], (v) => s.autoRecHold = v),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('แจ้งเตือนบนจอ'),
                subtitle: const Text('แถบแดงกะพริบด้านบน'),
                value: s.dAlertOn,
                onChanged: (v) => s.dAlertOn = v,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('มีเสียงเตือน'),
                value: s.dAlertSound,
                onChanged: (v) => s.dAlertSound = v,
              ),
              row('รอบเครื่อง ≥ (rpm)', s.dAlertRpm, const [0, 5000, 5500, 6000, 6500, 7000, 7500, 8000, 8500, 9000], (v) => s.dAlertRpm = v,
                  fmt: (v) => off(v, (x) => '$x')),
              row('Knock retard ≥ (°)', s.dAlertKnock10, const [0, 5, 10, 20, 30], (v) => s.dAlertKnock10 = v,
                  fmt: (v) => off(v, (x) => (x / 10).toStringAsFixed(1))),
              row('AFR บาง ≥ (ตอนคันเร่งสุด)', s.dAlertLean10, const [0, 125, 128, 130, 132, 135, 140], (v) => s.dAlertLean10 = v,
                  fmt: (v) => off(v, (x) => (x / 10).toStringAsFixed(1))),
              row('น้ำร้อน ≥ (°C)', s.dAlertEct, const [0, 80, 85, 90, 95, 98, 100, 102, 105, 108, 110, 115, 120, 125, 130, 135, 140, 145, 150], (v) => s.dAlertEct = v, fmt: (v) => off(v, (x) => '$x')),
              row('แบตต่ำกว่า (V)', s.dAlertVolt10, const [0, 115, 118, 120, 123, 125, 128], (v) => s.dAlertVolt10 = v,
                  fmt: (v) => off(v, (x) => (x / 10).toStringAsFixed(1))),
              row('Injector Duty ≥ (%)', s.dAlertDuty, const [0, 70, 75, 80, 85, 90, 95], (v) => s.dAlertDuty = v, fmt: (v) => off(v, (x) => '$x')),
              row('Injector PW ≥ (ms)', s.dAlertInjMs10, const [0, 80, 100, 120, 150, 180, 200], (v) => s.dAlertInjMs10 = v,
                  fmt: (v) => off(v, (x) => (x / 10).toStringAsFixed(1))),
              row('IAT ≥ (°C)', s.dAlertIat, const [0, 45, 50, 55, 60, 70], (v) => s.dAlertIat = v, fmt: (v) => off(v, (x) => '$x')),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Knock / Injector Duty / Injector PW ใช้ค่าจาก Custom PID ชื่อ KNOCK RTD / INJ DUTY / INJ MS (ช่องเลือกรุ่น Honda)',
                    style: TextStyle(fontSize: 12, color: Colors.white54)),
              ),
            ]),
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('เสร็จ'))],
      ),
    ),
  );
}

/// ค่าล่าสุดของ Custom PID ที่ชื่อมีคำว่า KNOCK (null = ไม่มี)
double? knockNow(DataHub h) => customNamed(h, 'KNOCK');

/// ค่าล่าสุดของ Custom PID ที่ชื่อมีคำนี้ (เช่น 'INJ DUTY', 'INJ MS') · null = ไม่มี
double? customNamed(DataHub h, String key) {
  final s = h.settings;
  for (var i = 0; i < kGMetrics.length; i++) {
    final m = kGMetrics[i];
    if (m.custom != null && gInfo(m, s).$1.toUpperCase().contains(key)) {
      final v = m.get(h.data, s);
      if (v != null && !v.isNaN) return v;
    }
  }
  return null;
}

/// แถบเตือนบนจอคอม (แดงกะพริบ) · เงื่อนไขจาก showDeskSettings
class DeskAlert extends StatefulWidget {
  const DeskAlert({super.key, required this.hub});
  final DataHub hub;
  @override
  State<DeskAlert> createState() => _DeskAlertState();
}

class _DeskAlertState extends State<DeskAlert> {
  Timer? _t;
  List<String> _msg = const [];
  bool _blink = false;
  int _n = 0;
  final Map<String, DateTime> _hold = {}; // ข้อความค้างไว้อย่างน้อย 2 วิ (knock สั้น ๆ จะได้ทันเห็น)

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _tick() {
    final h = widget.hub, s = h.settings, d = h.data;
    final now = DateTime.now();
    if (s.dAlertOn && h.state == LinkState.connected) {
      double? g(String n) {
        final i = kGMetrics.indexWhere((m) => m.name == n);
        return i < 0 ? null : kGMetrics[i].get(d, s);
      }

      final tps = g('TPS'), map = d.map, afr = g('AFR'), rpm = g('RPM');
      final wot = (rpm ?? 0) >= 2500 && ((tps ?? 0) >= 90 || (map ?? 0) >= 95);
      final kn = knockNow(h);
      void hit(String m) => _hold[m] = now.add(const Duration(seconds: 2));
      if (s.dAlertRpm > 0 && (rpm ?? 0) >= s.dAlertRpm) hit('รอบ ${rpm!.toStringAsFixed(0)}');
      if (s.dAlertKnock10 > 0 && kn != null && kn >= s.dAlertKnock10 / 10) hit('KNOCK ${kn.toStringAsFixed(1)}°');
      if (s.dAlertLean10 > 0 && wot && afr != null && afr >= s.dAlertLean10 / 10 && afr < 22) hit('AFR บาง ${afr.toStringAsFixed(1)}');
      final volt = d.volt, duty = customNamed(h, 'INJ DUTY'), pw = customNamed(h, 'INJ MS');
      if (s.dAlertVolt10 > 0 && volt != null && volt > 5 && volt < s.dAlertVolt10 / 10) hit('แบตต่ำ ${volt.toStringAsFixed(1)} V');
      if (s.dAlertDuty > 0 && duty != null && duty >= s.dAlertDuty) hit('Injector Duty ${duty.toStringAsFixed(2)}%');
      if (s.dAlertInjMs10 > 0 && pw != null && pw >= s.dAlertInjMs10 / 10) hit('Injector PW ${pw.toStringAsFixed(2)} ms');
      if (s.dAlertEct > 0 && (d.ect ?? 0) >= s.dAlertEct) hit('น้ำร้อน ${d.ect!.toStringAsFixed(0)}°C');
      if (s.dAlertIat > 0 && (d.iat ?? 0) >= s.dAlertIat) hit('IAT ${d.iat!.toStringAsFixed(0)}°C');
    }
    _hold.removeWhere((_, until) => until.isBefore(now));
    final msg = _hold.keys.toList();
    final changed = msg.join() != _msg.join();
    _n++;
    if (msg.isNotEmpty && s.dAlertSound && _n % 5 == 0) SystemSound.play(SystemSoundType.alert);
    if (changed || msg.isNotEmpty) {
      if (mounted) {
        setState(() {
          _msg = msg;
          _blink = !_blink;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_msg.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(top: 44),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
        decoration: BoxDecoration(
          color: _blink ? const Color(0xEEE5383B) : const Color(0xEE8A1010),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 28),
          const SizedBox(width: 10),
          Text(_msg.join('   ·   '), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white)),
        ]),
      ),
    );
  }
}
