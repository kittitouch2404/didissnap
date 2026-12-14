// desk_tools.dart — เครื่องมือบนคอม: ข้อมูลรถก่อนเริ่มงาน · ตั้งค่าอัดอัตโนมัติ / แจ้งเตือน · แถบเตือนบนจอ
import '../platform_info.dart' show kToyota;
import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart' show SystemSound, SystemSoundType;
import '../i18n.dart';

import '../data/hub.dart';
import '../data/honda_db.dart';
import '../data/runs.dart';
import '../data/services.dart';
import '../settings.dart';
import 'ui_theme.dart';

/// ข้อมูลรถ / งานจูน: รุ่น · ทะเบียน · ลูกค้า · ของที่แต่ง → ใช้ตั้งชื่อโฟลเดอร์ ไฟล์ และหัวรายงาน
Future<void> showSessionDialog(BuildContext context, AppSettings s) async {
  // ชื่อรถ = รุ่น + ทะเบียน ช่องเดียว (ใช้ตั้งชื่อโฟลเดอร์ / ไฟล์ เช่น jazzgk_mt_6667_run3_….csv)
  final m0 = s.sessModel.trim(), p0 = s.runCar.trim();
  final name0 = p0.isEmpty
      ? m0
      : (m0.isEmpty || p0.toLowerCase().contains(m0.toLowerCase().replaceAll(' ', '_')) || p0.toLowerCase().contains(m0.toLowerCase()) ? p0 : '${m0}_$p0');
  final carName = TextEditingController(text: name0.replaceAll(RegExp(r'\s+'), '_'));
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
          TextField(
            controller: carName,
            autofocus: true,
            decoration: InputDecoration(
              labelText: tr('ชื่อรถ (รุ่น + ทะเบียน)'),
              hintText: tr('เช่น jazzgk_mt_6667 / civicfd_r18_ชธ0000'),
              helperText: tr('ใช้เป็นชื่อโฟลเดอร์และชื่อไฟล์ · เว้นวรรคจะเป็น _ ให้เอง'),
            ),
          ),
          const SizedBox(height: 8),
          TextField(controller: cust, decoration: InputDecoration(labelText: tr('ลูกค้า / เจ้าของ (ไม่ใส่ก็ได้)'))),
          const SizedBox(height: 8),
          TextField(
            controller: note,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(labelText: tr('ของที่แต่ง / หมายเหตุรถ (ไม่ใส่ก็ได้)'), hintText: tr(kToyota ? 'เช่น หัวฉีด 440cc · ท่อ 2 นิ้ว · กล่องแต่ง' : 'เช่น หัวฉีด 440cc · ท่อ 2 นิ้ว · กล่อง Hondata')),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'รอบวิ่งจะเก็บในโฟลเดอร์ชื่อรถ ชื่อไฟล์ขึ้นต้นด้วยชื่อรถ และนับรอบต่อเอง (ถัดไป = รอบที่ $next)',
              style: TextStyle(fontSize: 12, color: Ui.text3),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () {
            carName.clear();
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
  final nm = carName.text.trim().replaceAll(RegExp(r'\s+'), '_');
  s.sessModel = nm; // รุ่น + ทะเบียน เป็นชื่อเดียวกัน (หัวรายงาน / ชื่อโฟลเดอร์ / ชื่อไฟล์)
  s.runCar = nm;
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
                subtitle: const Text('แถบข้อความมุมขวาล่าง · หายเองหลังพ้นเงื่อนไข 10 วินาที'),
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
              row('Water temp ≥ (°C)', s.dAlertEct, const [0, 80, 85, 90, 95, 98, 100, 102, 105, 108, 110, 115, 120, 125, 130, 135, 140, 145, 150], (v) => s.dAlertEct = v, fmt: (v) => off(v, (x) => '$x')),
              row('แบตต่ำกว่า (V)', s.dAlertVolt10, const [0, 115, 118, 120, 123, 125, 128], (v) => s.dAlertVolt10 = v,
                  fmt: (v) => off(v, (x) => (x / 10).toStringAsFixed(1))),
              row('Injector Duty ≥ (%)', s.dAlertDuty, const [0, 70, 75, 80, 85, 90, 95], (v) => s.dAlertDuty = v, fmt: (v) => off(v, (x) => '$x')),
              row('Injector PW ≥ (ms)', s.dAlertInjMs10, const [0, 80, 100, 120, 150, 180, 200], (v) => s.dAlertInjMs10 = v,
                  fmt: (v) => off(v, (x) => (x / 10).toStringAsFixed(1))),
              row('IAT ≥ (°C)', s.dAlertIat, const [0, 45, 50, 55, 60, 70], (v) => s.dAlertIat = v, fmt: (v) => off(v, (x) => '$x')),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(kToyota ? 'Knock / Injector Duty / Injector PW ใช้ Custom PID ชื่อ KNOCK RTD / INJ DUTY / INJ MS' : 'Knock / Injector Duty / Injector PW ใช้ค่าจากหน้าสแกนค่า Honda (Knock Retard · Injector Duty · หัวฉีด ms) หรือ Custom PID ชื่อ KNOCK RTD / INJ DUTY / INJ MS',
                    style: TextStyle(fontSize: 12, color: Ui.text3)),
              ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('สไตล์ช่องตัวเลขแบบใหม่ (A–F)'),
                subtitle: const Text('ใช้กับหน้า Live data · แดชบอร์ดจูน · MultiLog — คลิกขวาที่ช่อง = เลือกแบบ / เกณฑ์สี / สี'),
                value: s.tileStyleOn,
                onChanged: (v) => s.tileStyleOn = v,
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
  // ค่าเดียวกันที่เลือกในหน้าสแกนค่า Honda (ใช้ก่อน — ไวกว่า Custom PID)
  final hk = const {'KNOCK': '2662:KNRTD', 'INJ DUTY': 'CALC:DUTY', 'INJ MS': '2610:TOUT'}[key];
  if (hk != null && s.hondaSel.contains(hk)) {
    final v = HondaLive.value(hk);
    if (v != null) return v;
  }
  for (var i = 0; i < kGMetrics.length; i++) {
    final m = kGMetrics[i];
    if (m.custom != null && gInfo(m, s).$1.toUpperCase().contains(key)) {
      final v = m.get(h.data, s);
      if (v != null && !v.isNaN) return v;
    }
  }
  return null;
}

/// รายการแจ้งเตือนที่เกิดขึ้น (ไว้ดูย้อนหลัง + ตัวเลขบนปุ่มกระดิ่ง)
class DeskAlertLog {
  static final ValueNotifier<List<(DateTime, String)>> items = ValueNotifier(const []);
  static final ValueNotifier<int> unread = ValueNotifier(0);
  static void add(String m) {
    final l = [(DateTime.now(), m), ...items.value];
    items.value = l.length > 200 ? l.sublist(0, 200) : l;
    unread.value++;
  }

  static void clear() {
    items.value = const [];
    unread.value = 0;
  }
}

class _Toast {
  _Toast(this.key, this.msg, this.at);
  final String key;
  String msg;
  DateTime at; // ครั้งล่าสุดที่ยังเข้าเงื่อนไข
  final DateTime born = DateTime.now();
}

/// แจ้งเตือนบนจอคอม: เด้งเป็นการ์ดมุมขวาล่าง (แบบแจ้งเตือนของ Windows) ซ้อนกันได้
///  ยังเข้าเงื่อนไขอยู่ = ค้างไว้ · พ้นแล้ว 10 วิ = หายไปเอง · เงื่อนไขจาก showDeskSettings
class DeskAlert extends StatefulWidget {
  const DeskAlert({super.key, required this.hub});
  final DataHub hub;
  @override
  State<DeskAlert> createState() => _DeskAlertState();
}

/// การ์ดข้อความทั่วไป (เช่น บันทึกรอบวิ่งแล้ว) มุมขวาล่าง แบบเดียวกับแจ้งเตือน
class DeskInfo {
  DeskInfo(this.title, this.msg, this.icon, this.action, this.onAction, this.sec) : born = DateTime.now();
  final String title, msg;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;
  final int sec;
  final DateTime born;

  static final ValueNotifier<List<DeskInfo>> items = ValueNotifier(const []);

  /// โชว์การ์ดข้อความ · sec = วินาทีก่อนหายเอง
  static void show(String title, String msg,
      {IconData icon = Icons.check_circle_outline, String? action, VoidCallback? onAction, int sec = 8}) {
    final l = [...items.value, DeskInfo(title, msg, icon, action, onAction, sec)];
    items.value = l.length > 4 ? l.sublist(l.length - 4) : l;
  }

  static void remove(DeskInfo i) => items.value = [for (final x in items.value) if (!identical(x, i)) x];
}

class _DeskAlertState extends State<DeskAlert> {
  Timer? _t;
  final List<_Toast> _toasts = [];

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
    final hits = <String, String>{}; // ประเภท → ข้อความ
    if (s.dAlertOn && h.state == LinkState.connected) {
      double? g(String n) {
        final i = kGMetrics.indexWhere((m) => m.name == n);
        return i < 0 ? null : kGMetrics[i].get(d, s);
      }

      final tps = g('TPS'), map = d.map, afr = g('AFR'), rpm = g('RPM');
      final wot = (rpm ?? 0) >= 2500 && ((tps ?? 0) >= 90 || (map ?? 0) >= 95);
      final kn = knockNow(h);
      if (s.dAlertRpm > 0 && (rpm ?? 0) >= s.dAlertRpm) hits['rpm'] = 'รอบสูง ${rpm!.toStringAsFixed(0)} rpm';
      if (s.dAlertKnock10 > 0 && kn != null && kn >= s.dAlertKnock10 / 10) hits['knock'] = 'KNOCK ${kn.toStringAsFixed(1)}°';
      if (s.dAlertLean10 > 0 && wot && afr != null && afr >= s.dAlertLean10 / 10 && afr < 22) hits['lean'] = 'AFR บาง ${afr.toStringAsFixed(2)} (คันเร่งสุด)';
      final volt = d.volt, duty = customNamed(h, 'INJ DUTY'), pw = customNamed(h, 'INJ MS');
      if (s.dAlertVolt10 > 0 && volt != null && volt > 5 && volt < s.dAlertVolt10 / 10) hits['volt'] = 'แบตต่ำ ${volt.toStringAsFixed(1)} V';
      if (s.dAlertDuty > 0 && duty != null && duty >= s.dAlertDuty) hits['duty'] = 'Injector Duty ${duty.toStringAsFixed(2)}%';
      if (s.dAlertInjMs10 > 0 && pw != null && pw >= s.dAlertInjMs10 / 10) hits['pw'] = 'Injector PW ${pw.toStringAsFixed(2)} ms';
      if (s.dAlertEct > 0 && (d.ect ?? 0) >= s.dAlertEct) hits['ect'] = 'Water temp ${d.ect!.toStringAsFixed(0)}°C';
      if (s.dAlertIat > 0 && (d.iat ?? 0) >= s.dAlertIat) hits['iat'] = 'IAT สูง ${d.iat!.toStringAsFixed(0)}°C';
    }
    var fresh = false;
    for (final e in hits.entries) {
      final i = _toasts.indexWhere((t) => t.key == e.key);
      if (i >= 0) {
        _toasts[i]
          ..msg = e.value
          ..at = now;
      } else {
        _toasts.add(_Toast(e.key, e.value, now));
        DeskAlertLog.add(e.value);
        fresh = true;
      }
    }
    final before = _toasts.length;
    _toasts.removeWhere((t) => now.difference(t.at).inMilliseconds > 10000);
    final info = DeskInfo.items.value;
    if (info.any((i) => now.difference(i.born).inSeconds >= i.sec)) {
      DeskInfo.items.value = [for (final i in info) if (now.difference(i.born).inSeconds < i.sec) i];
    }
    if (info.isNotEmpty && mounted) setState(() {});
    if (fresh && s.dAlertSound) SystemSound.play(SystemSoundType.alert);
    if (mounted && (hits.isNotEmpty || before != _toasts.length || fresh)) setState(() {});
  }

  IconData _icon(String k) => switch (k) {
        'ect' || 'iat' => Icons.thermostat,
        'volt' => Icons.battery_alert,
        'knock' => Icons.flash_on,
        'rpm' => Icons.speed,
        _ => Icons.warning_amber_rounded,
      };

  Widget _infoCard(DeskInfo i, DateTime now) {
    final left = (i.sec - now.difference(i.born).inMilliseconds / 1000).clamp(0.0, 99.0);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: const Color(0xF21E1E22),
        elevation: 10,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 340,
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: const Border(left: BorderSide(color: Color(0xFF34C759), width: 5)),
          ),
          child: Row(children: [
            Icon(i.icon, color: const Color(0xFF34C759), size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('Didislivelog · ${i.title}', style: TextStyle(fontSize: 11, color: Ui.text3)),
                Text(i.msg, maxLines: 3, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Ui.text)),
                Row(children: [
                  Text('หายใน ${left.toStringAsFixed(0)} วิ', style: TextStyle(fontSize: 11, color: Ui.text3)),
                  const Spacer(),
                  if (i.action != null)
                    TextButton(
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8)),
                      onPressed: () {
                        DeskInfo.remove(i);
                        i.onAction?.call();
                      },
                      child: Text(i.action!),
                    ),
                ]),
              ]),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close, size: 18, color: Ui.text3),
              onPressed: () => setState(() => DeskInfo.remove(i)),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = DeskInfo.items.value;
    if (_toasts.isEmpty && info.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final i in info) _infoCard(i, now),
      for (final t in _toasts)
        Builder(builder: (_) {
          final active = now.difference(t.at).inMilliseconds < 600;
          final left = (10 - now.difference(t.at).inMilliseconds / 1000).clamp(0.0, 10.0);
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Material(
              color: const Color(0xF21E1E22),
              elevation: 10,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 340,
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border(left: BorderSide(color: active ? const Color(0xFFE5383B) : const Color(0xFF8A6A00), width: 5)),
                ),
                child: Row(children: [
                  Icon(_icon(t.key), color: active ? const Color(0xFFFF5A5A) : const Color(0xFFFFB000), size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text('Didislivelog · แจ้งเตือน', style: TextStyle(fontSize: 11, color: Ui.text3)),
                      Text(t.msg, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Ui.text)),
                      Text(active ? 'กำลังเกิดอยู่' : 'หายใน ${left.toStringAsFixed(0)} วิ',
                          style: TextStyle(fontSize: 11, color: active ? const Color(0xFFFF8A8A) : Ui.text3)),
                    ]),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close, size: 18, color: Ui.text3),
                    onPressed: () => setState(() => _toasts.remove(t)),
                  ),
                ]),
              ),
            ),
          );
        }),
    ]);
  }
}

/// ปุ่มกระดิ่ง: ตัวเลข = แจ้งเตือนที่ยังไม่ได้ดู · คลิก = รายการย้อนหลัง + ตั้งค่า
Future<void> showAlertLog(BuildContext context, AppSettings s) async {
  DeskAlertLog.unread.value = 0;
  String two(int x) => x.toString().padLeft(2, '0');
  await showDialog<void>(
    context: context,
    builder: (ctx) => ValueListenableBuilder<List<(DateTime, String)>>(
      valueListenable: DeskAlertLog.items,
      builder: (ctx, l, _) => AlertDialog(
        title: Text('แจ้งเตือน (${l.length})'),
        content: SizedBox(
          width: 420,
          height: 380,
          child: l.isEmpty
              ? Center(child: Text('ยังไม่มีแจ้งเตือน', style: TextStyle(color: Ui.text3)))
              : ListView(children: [
                  for (final (t, m) in l)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFB000)),
                      title: Text(m),
                      trailing: Text('${two(t.hour)}:${two(t.minute)}:${two(t.second)}', style: TextStyle(color: Ui.text3)),
                    ),
                ]),
        ),
        actions: [
          TextButton(onPressed: DeskAlertLog.clear, child: const Text('ล้าง')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              showDeskSettings(context, s);
            },
            child: const Text('ตั้งค่าเตือน / อัดอัตโนมัติ'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด')),
        ],
      ),
    ),
  );
}
