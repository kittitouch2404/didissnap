import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import '../data/mono.dart';
import '../i18n.dart';
import 'package:archive/archive.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/c3_source.dart';
import '../data/c3_cal.dart';
import '../data/car_data.dart';
import '../data/custom_pid.dart';
import '../data/honda_ext.dart';
import '../data/honda_db.dart';
import '../data/skin.dart';
import '../data/torque_import.dart';
import '../data/dtc_th.dart';
import '../data/freeze.dart';
import '../data/dyno.dart';
import '../data/elm_source.dart';
import '../data/key_sound.dart';
import 'boot_video.dart';
import 'custom_logo.dart';
import '../data/hub.dart';
import '../data/native.dart';
import '../data/services.dart';
import '../data/updater.dart';
import '../data/units.dart';
import '../data/app_log.dart';
import 'help_page.dart';
import 'license_page.dart';
import '../data/license.dart';
import '../settings.dart';
import 'esp32_pics_ui.dart';
import 'cvt_scan_page.dart';
import 'obdb_preset_page.dart';
import 'assistant_ui.dart';
import 'paint_utils.dart';
import '../data/pic_dash_cfg.dart';
import 'shift_alert.dart';
import '../data/winserial.dart';
import '../data/c3_link.dart' show C3AndroidUsbLink, C3SerialLink;
import '../platform_info.dart';
import 'service_page.dart';
import 'honda_scan_page.dart';
import 'telemetry_ui.dart' show showTeleSettings;
import '../data/log_transfer.dart';
import 'ui_theme.dart';
import 'menu_carousel.dart';
import 'anime_pages.dart' show AnimeSetupPage;
import 'pixel_page.dart' show PixelSetupPage;
import 'pro_pages5.dart' show kFxList, kFxAll;
import 'skin_edit.dart';

part 'settings_more.dart';
part 'menu_hud.dart';

void _snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

// ======================================================================
class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
        child: Text(text,
            style: const TextStyle(fontSize: 12, color: Colors.white54)),
      );
}

/// รายการตั้งค่าแบบพับได้: ทุกหัวข้อ (_Header) กดเพื่อพับ/กาง ส่วนที่อยู่ใต้หัวข้อนั้น (จำไว้ข้ามการปิดแอป)
class _FoldList extends StatefulWidget {
  const _FoldList({this.padding, this.cacheExtent, required this.children, this.scroll = true, this.crossAxisAlignment});
  /// false = ใช้แทน Column (ส่วนย่อยในหน้า) ไม่เลื่อนเอง
  final bool scroll;
  final CrossAxisAlignment? crossAxisAlignment;
  final EdgeInsetsGeometry? padding;
  final double? cacheExtent;
  final List<Widget> children;
  @override
  State<_FoldList> createState() => _FoldListState();
}

class _FoldListState extends State<_FoldList> {
  static Set<String>? _closed;
  static const _k = 'foldClosed';

  @override
  void initState() {
    super.initState();
    if (_closed == null) {
      _closed = {};
      SharedPreferences.getInstance().then((p) {
        _closed!.addAll(p.getStringList(_k) ?? const []);
        if (mounted) setState(() {});
      });
    }
  }

  void _toggle(String t) {
    final c = _closed!;
    setState(() => c.contains(t) ? c.remove(t) : c.add(t));
    SharedPreferences.getInstance().then((p) => p.setStringList(_k, c.toList()));
  }

  static _Header? _hdr(Widget w) => w is _Header ? w : (w is KeyedSubtree && w.child is _Header ? w.child as _Header : null);

  @override
  Widget build(BuildContext context) {
    final out = <Widget>[];
    Widget? hw;
    _Header? h;
    var buf = <Widget>[];
    void flush() {
      if (h == null) return;
      final t = h!.text, shut = _closed?.contains(t) ?? false, head = hw!;
      out.add(InkWell(
        onTap: () => _toggle(t),
        child: Row(children: [
          Expanded(child: head),
          Padding(
            padding: const EdgeInsets.only(right: 14, top: 8),
            child: AnimatedRotation(
              turns: shut ? -0.25 : 0,
              duration: const Duration(milliseconds: 180),
              child: Icon(Icons.expand_more, size: 22, color: Theme.of(context).colorScheme.primary),
            ),
          ),
        ]),
      ));
      final items = buf;
      out.add(AnimatedSize(
        duration: const Duration(milliseconds: 180),
        alignment: Alignment.topCenter,
        child: shut ? const SizedBox(width: double.infinity) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items),
      ));
    }

    for (final c in widget.children) {
      final x = _hdr(c);
      if (x != null) {
        flush();
        h = x;
        hw = c;
        buf = <Widget>[];
      } else if (h == null) {
        out.add(c);
      } else {
        buf.add(c);
      }
    }
    flush();
    if (!widget.scroll) return Column(crossAxisAlignment: widget.crossAxisAlignment ?? CrossAxisAlignment.stretch, children: out);
    return ListView(padding: widget.padding, cacheExtent: widget.cacheExtent, children: out);
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(text,
            style: TextStyle(
                fontSize: 13, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)),
      );
}

// ======================================================================
//  การเชื่อมต่อ
// ======================================================================
class ConnectionTab extends StatefulWidget {
  const ConnectionTab({super.key, required this.settings, required this.hub});
  final AppSettings settings;
  final DataHub hub;
  @override
  State<ConnectionTab> createState() => _ConnectionTabState();
}

class _ConnectionTabState extends State<ConnectionTab> {
  late final _elmH = TextEditingController(text: widget.settings.elmHost);
  late final _elmP =
      TextEditingController(text: '${widget.settings.elmPort}');
  late final _espH = TextEditingController(text: widget.settings.espHost);
  late final _espP =
      TextEditingController(text: '${widget.settings.espPort}');

  @override
  void dispose() {
    _elmH.dispose();
    _elmP.dispose();
    _espH.dispose();
    _espP.dispose();
    super.dispose();
  }

  static String _title(SourceType t) => switch (t) {
        SourceType.demo => 'จำลอง (Demo)',
        SourceType.btElm => 'OBD2 ELM327 Bluetooth',
        SourceType.wifiElm => 'OBD2 ELM327 WiFi',
        SourceType.esp32 => 'Superlink WiFi รุ่นเก่า (บอร์ดจอ ESP32)',
        SourceType.c3 => kDesktop ? 'Superlink (สาย USB / Bluetooth / WiFi)  ★' : 'Superlink (Bluetooth / WiFi)  ★',
        SourceType.comElm => 'OBD2 ELM327 สาย USB / พอร์ต COM',
        SourceType.j2534 => 'Tactrix OpenPort 2.0 / สาย J2534',
      };

  static String _sub(SourceType t) => switch (t) {
        SourceType.demo => 'ทดสอบหน้าจอโดยไม่ต้องต่อรถ',
        SourceType.btElm => 'ต่อตรงจากมือถือ ไม่ต้องมีกล่องเสริม (รองรับ Vgate และ ELM327 ทั่วไป)',
        SourceType.wifiElm => 'ตัวเสียบ OBD2 ที่ปล่อย WiFi เอง — ต่อ WiFi ของตัวนั้นแล้วเปิดแอป',
        SourceType.esp32 => 'ระบบเดิมที่บอร์ดจอปล่อย WiFi — ใช้เมื่อยังไม่มีตัวเสียบ Superlink',
        SourceType.c3 => kDesktop
            ? 'ตัวเสียบ Superlink ต่อคอมทางสาย USB หรือ Bluetooth — หา CAN ก่อน ไม่เจอค่อยหา K-Line เอง (' + (kToyota ? 'Toyota / รถที่มี OBD2' : 'Honda / Toyota / ฯลฯ') + ')'
            : 'ตัวเสียบ Superlink (C3 หรือบอร์ด 30 ขา) อ่าน CAN / K-line เอง ส่งให้แอป + จอ 2.8" / 4.3" / 7" พร้อมกัน',
        SourceType.comElm => 'ตัว ELM327 / vLinker / OBDLink แบบสาย USB หรือ Bluetooth ที่จับคู่ใน Windows (ขึ้นเป็น COM) — เลือกโปรโตคอลอัตโนมัติ CAN → K-Line',
        SourceType.j2534 => kToyota ? 'สาย J2534 ต่อคอมตรง ไม่ต้องมี Superlink — หา CAN ก่อน ไม่เจอค่อยหา K-Line' : 'สาย J2534 ต่อคอมตรง ไม่ต้องมี Superlink — หา CAN ก่อน ไม่เจอค่อยหา K-Line · สแกนค่า Honda ได้',
      };

  Future<void> _pickBt() async {
    try {
      final list = await BtTransport.bonded();
      if (!mounted) return;
      final picked = await showDialog<BtDevice>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('เลือกอุปกรณ์ OBD2'),
          children: [
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('ไม่พบอุปกรณ์ที่จับคู่ไว้ — ไปจับคู่ในตั้งค่า Bluetooth ของมือถือก่อน'),
              ),
            for (final d in list)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, d),
                child: Text('${d.name}\n${d.address}'),
              ),
          ],
        ),
      );
      if (picked != null) {
        widget.settings.setBtDevice(picked.name, picked.address);
      }
    } catch (e) {
      if (mounted) _snack(context, errText(e));
    }
  }

  Widget _hostPort(TextEditingController h, TextEditingController p,
      void Function(String, int) save) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: h,
            decoration: const InputDecoration(labelText: 'IP', isDense: true),
            keyboardType: TextInputType.url,
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 90,
          child: TextField(
            controller: p,
            decoration: const InputDecoration(labelText: 'Port', isDense: true),
            keyboardType: TextInputType.number,
          ),
        ),
        const SizedBox(width: 12),
        FilledButton(
          onPressed: () {
            final port = int.tryParse(p.text.trim());
            if (port == null || h.text.trim().isEmpty) {
              _snack(context, 'IP หรือ Port ไม่ถูกต้อง');
              return;
            }
            FocusScope.of(context).unfocus();
            save(h.text.trim(), port);
            _snack(context, 'บันทึกแล้ว กำลังเชื่อมต่อ...');
          },
          child: const Text('บันทึก'),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final hub = widget.hub;
    return AnimatedBuilder(
      animation: Listenable.merge([s, hub, hub.c3pair, hub.updater, hub.c3ota]),
      builder: (context, _) {
        final warns = hub.fwWarnings;
        final stCol = switch (hub.state) {
          LinkState.connected => kGreen,
          LinkState.connecting => kAmber,
          LinkState.error => kRed,
          LinkState.idle => kGrey,
        };
        return _FoldList(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            ListTile(
              leading: Icon(Icons.circle, color: stCol, size: 14),
              title: Text(hub.message.isEmpty ? '-' : hub.message),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (!hub.userOff)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: kRed, side: const BorderSide(color: kRed)),
                    onPressed: hub.disconnectUser,
                    icon: const Icon(Icons.link_off, size: 18),
                    label: Text(kDesktop ? 'ตัดการเชื่อมต่อ (F3)' : 'ตัดการเชื่อมต่อ'),
                  ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: hub.connectUser,
                  child: Text(hub.userOff ? (kDesktop ? 'เชื่อมต่อ (F3)' : 'เชื่อมต่อ') : 'เชื่อมต่อใหม่'),
                ),
              ]),
            ),
            for (final w in warns)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 2, 16, 2),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: kAmber.withAlpha(30),
                  border: Border.all(color: kAmber),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(children: [
                  const Icon(Icons.warning_amber_rounded, color: kAmber),
                  const SizedBox(width: 10),
                  Expanded(child: Text(w, style: const TextStyle(fontWeight: FontWeight.w600))),
                ]),
              ),
            const _Header('แหล่งข้อมูล'),
            if (kDesktop || kLivelog)
              for (final o in kLivelog
                  ? const [
                      (-1, 'จำลอง (Demo)', 'ทดสอบหน้าจอโดยไม่ต้องต่อรถ'),
                      (2, 'Superlink · Bluetooth', 'Bluetooth แบบธรรมดา (Classic)'),
                      (0, 'Superlink · Bluetooth BLE  ★', 'Bluetooth BLE · ครั้งแรกกด BOOT ที่ Superlink ค้าง 6 วิ (เปิดโหมดจับคู่)'),
                      (1, 'Superlink · WiFi', 'จอรถกับ Superlink ต่อฮอตสปอต / WiFi เดียวกัน'),
                    ]
                  : const [
                (-1, 'จำลอง (Demo)', 'ทดสอบหน้าจอโดยไม่ต้องต่อรถ'),
                (3, 'Superlink · สาย USB  ★', 'เสียบสาย USB จาก Superlink เข้าคอม — หา CAN ก่อน ไม่เจอค่อยหา K-Line เอง (' + (kToyota ? 'Toyota / รถที่มี OBD2' : 'Honda / Toyota / ฯลฯ') + ')'),
                (0, 'Superlink · Bluetooth BLE', 'ใช้ Bluetooth ในโน้ตบุ๊ก ไม่ต้องเสียบสาย · ครั้งแรกกด BOOT ที่ Superlink ค้าง 6 วิ (เปิดโหมดจับคู่) · นับเป็น 1 ใน 3 จอ BLE'),
                (1, 'Superlink · WiFi', 'Superlink กับคอมต่อฮอตสปอต/WiFi เดียวกัน (ตั้ง WiFi ให้ Superlink ผ่านสาย USB ก่อนครั้งแรก)'),
                (9, 'Tactrix OpenPort 2.0 · สาย J2534', kToyota ? 'สาย J2534 ต่อคอมตรง ไม่ต้องมี Superlink — หา CAN ก่อน ไม่เจอค่อยหา K-Line' : 'สาย J2534 ต่อคอมตรง ไม่ต้องมี Superlink — หา CAN ก่อน ไม่เจอค่อยหา K-Line · สแกนค่า Honda ได้'),
              ])
                RadioListTile<int>(
                  dense: true,
                  value: o.$1,
                  groupValue: s.source == SourceType.demo ? -1 : s.source == SourceType.j2534 ? 9 : s.c3Link,   // -1 = Demo (0 = BLE ห้ามชนกัน) · 9 = J2534
                  onChanged: (v) {
                    if (v == null) return;
                    if (v < 0) {
                      s.source = SourceType.demo;
                      return;
                    }
                    if (v == 9) {
                      s.source = SourceType.j2534;
                      return;
                    }
                    final was = s.source == SourceType.c3;
                    s.c3Link = v;
                    s.source = SourceType.c3;
                    if (was) hub.restart();
                  },
                  title: Text(o.$2),
                  subtitle: Text(o.$3),
                )
            else
            for (final t in SourceType.values)
              if (t != SourceType.comElm && t != SourceType.j2534)
              RadioListTile<SourceType>(
                dense: true,
                value: t,
                groupValue: s.source,
                onChanged: (v) {
                  if (v != null) s.source = v;
                },
                title: Text(_title(t)),
                subtitle: Text(_sub(t)),
              ),
            if (s.source == SourceType.c3) ...[
              _CarProfileTile(hub: hub),
              const _Header('กล่อง ECU'),
              for (final (k, t, sub) in const [
                (4, 'หาเองอัตโนมัติ (Link / MaxxECU / FuelTech / Haltech / MoTeC / OBD)', 'ฟังหากล่องแต่งก่อน (Link → MaxxECU → FuelTech → Haltech → MoTeC) ไม่เจอค่อยถาม OBD ปกติ · Haltech / MoTeC ต้องเฟิร์มแวร์ 2026.12.10b ขึ้นไป'),
                (0, kToyota ? 'กล่องเดิมรถ (OBD)' : 'กล่องเดิมรถ (OBD / Honda)', kToyota ? 'ถามค่าผ่าน OBD2' : 'ถามค่าผ่าน OBD2 · สแกนค่า Honda ได้'),
                (1, 'Link ECU (G4X / G4+) · Generic Dash', 'ฟังสตรีม Generic Dash · หา 1 Mbps / 500k เอง'),
                (2, 'MaxxECU · Default CAN 1.2 / 1.3', 'ฟังสตรีม MaxxECU Default (ID 0x520-0x542) · หา 500k / 1 Mbps เอง'),
                (3, 'FuelTech (FT450 / 550 / 600 / 500) · FTCAN 2.0', 'ฟังสตรีม FTCAN 2.0 · 1 Mbps'),
                (5, 'Haltech (Elite / Nexus) · CAN Broadcast', 'ฟังสตรีม Haltech Broadcast V2 (ID 0x360-0x3EF) · 1 Mbps'),
                (6, 'MoTeC M400 / M600 / M800 · Set 3', 'ฟังสตรีม MoTeC Set 3 (หัว 82 81 80 · หา CAN ID เอง) · หา 1 Mbps / 500k เอง'),
              ])
                RadioListTile<int>(
                  dense: true,
                  value: k,
                  groupValue: s.ecuKind,
                  onChanged: (v) => setState(() => s.ecuKind = v ?? 0),
                  title: Text(t),
                  subtitle: Text(k == 0 || k == 4
                      ? tr(sub)
                      : '${tr(sub)} · ${tr(k >= 5 ? 'Superlink ฟังอย่างเดียว ไม่ส่งอะไรออกบัส · ต้องเฟิร์มแวร์ 2026.12.10b ขึ้นไป' : 'Superlink ฟังอย่างเดียว ไม่ส่งอะไรออกบัส · ต้องเฟิร์มแวร์ 2026.12.09a ขึ้นไป')}'),
                ),
              if (s.ecuKind != 0) _EcuFound(hub: hub),
              if (s.ecuKind == 2)
                const _Hint('ตั้งที่กล่อง (MTune → CAN Bus → CAN settings): Default CAN output protocol = MaxxECU Default 1.3 (หรือ 1.2) · CAN ID offset = 0 · '
                    'ต่อ CAN H / L ของกล่อง (CAN 1) เข้า Superlink · ได้ RPM · MAP · TPS · น้ำ · อากาศ · แบต · AFR · องศาไฟ · น้ำมันเครื่อง · ความเร็ว '
                    '+ ค่า ECU ... (บูส · เป้าบูส · Lambda 1-2 · เป้า Lambda · Ethanol · หัวฉีด · เกียร์ · มุมแคม · แรงดันน้ำมัน / เชื้อเพลิง / น้ำ · EGT · Knock ฯลฯ)'),
              if (s.ecuKind == 3)
                const _Hint('ตั้งที่กล่อง FuelTech: เปิด CAN / FTCAN 2.0 (FT450 ขึ้นไปเปิดอยู่แล้ว) · ต่อสาย CAN H / L ของกล่อง (ดูสีสายในคู่มือรุ่นนั้น) เข้า Superlink · '
                    'ได้ RPM · MAP · TPS · น้ำ · อากาศ · AFR · น้ำมันเครื่อง · ความเร็ว · องศาไฟ / แบต (ถ้ากล่องส่งแบบเต็ม) + ค่า ECU ... (แรงดันน้ำมัน / เชื้อเพลิง / น้ำ · เกียร์ · ความเร็ว 4 ล้อ · หัวฉีด ฯลฯ)'),
              if (s.ecuKind == 5)
                const _Hint('ตั้งที่กล่อง Haltech (NSP → Setup → CAN): เปิด Haltech CAN Broadcast (กล่อง Elite / Nexus ส่งอยู่แล้วตามค่าเริ่มต้น) · 1 Mbps · '
                    'ต่อ CAN H / L ของกล่องเข้า Superlink · ได้ RPM · MAP · TPS · น้ำ · อากาศ · น้ำมันเครื่อง · แบต · Lambda · องศาไฟ · ความเร็ว '
                    '+ ค่า ECU ... (บูส · บาโร · เป้าบูส · Lambda 2 · เป้า Lambda · Ethanol · หัวฉีด · เกียร์ · มุมแคม · แรงดันน้ำมัน / เชื้อเพลิง / น้ำ · EGT · ความเร็ว 4 ล้อ · Knock ฯลฯ)'),
              if (s.ecuKind == 6)
                const _Hint('ตั้งที่กล่อง MoTeC (ECU Manager → Adjust → General Setup → Communications → CAN Setup): CAN Data = แบบ Set 3 (CRC32) · '
                    'CAN Address 1520 (0x5F0) หรือค่าอื่นก็ได้ Superlink หาเอง · ต่อ CAN H / L เข้า Superlink · ได้ RPM · MAP · TPS · น้ำ · อากาศ · น้ำมันเครื่อง · แบต · Lambda · องศาไฟ · ความเร็ว '
                    '+ ค่า ECU ... (Lambda 2 · เป้า Lambda · แรงดันน้ำมัน / เชื้อเพลิง · EGT · หัวฉีด · เกียร์ · Fuel trim · จำนวน error)\n'
                    'แบบ Custom Data Set / M1 ยังไม่รองรับ'),
              if (s.ecuKind == 1 || s.ecuKind == 4) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Row(children: [
                    const Text('CAN ID ของสตรีม'),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 90,
                      child: TextFormField(
                        initialValue: '${s.linkId}',
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                        onChanged: (v) {
                          final n = int.tryParse(v.trim());
                          if (n != null && n > 0 && n < 0x1FFFFFFF) s.linkId = n;
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('(เลขฐานสิบ · ค่าปกติ 1000)', style: TextStyle(color: Ui.text3, fontSize: 12)),
                  ]),
                ),
                const _Hint('ตั้งที่กล่อง (PCLink → ECU Controls → CAN Setup): เลือก CAN module ที่ต่อกับ Superlink → ช่องว่าง → Mode = Transmit Generic Dash · '
                    'CAN ID = 1000 · Bit rate 1 Mbps หรือ 500 Kbps · Transmit rate 20-50 Hz\n'
                    'ต่อสาย CAN H / L ของกล่อง Link เข้า Superlink (ปลั๊ก OBD ขา 6 / 14 ถ้าเดินสายไว้) · ได้ RPM · MAP · MGP · TPS · น้ำ · อากาศ · แบต · Lambda 1-2 · '
                    'องศาไฟ · มุมแคม · แรงดันน้ำมัน / เชื้อเพลิง · ความเร็ว 4 ล้อ · Knock 1-8 (ค่า ECU ...)'),
              ],
            ],
            if (s.source == SourceType.c3) _C3WifiSection(hub: hub),
            if (s.source == SourceType.c3 && s.c3Link != 3) _C3PairSection(hub: hub),
            if (s.source == SourceType.c3) _C3OtaSection(hub: hub),
            if (s.source == SourceType.j2534) _J2534Section(settings: s),
            if (s.source == SourceType.comElm) ...[
              const _Header('ELM327 (พอร์ต COM)'),
              ComPortPicker(
                value: s.elmComPort,
                auto: false,
                onChanged: (v) => s.elmComPort = v,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(children: [
                  const Text('ความเร็วพอร์ต (baud)'),
                  const SizedBox(width: 12),
                  DropdownButton<int>(
                    value: const [9600, 38400, 115200, 230400, 500000].contains(s.elmBaud) ? s.elmBaud : 38400,
                    items: [
                      for (final b in const [9600, 38400, 115200, 230400, 500000]) DropdownMenuItem(value: b, child: Text('$b')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => s.elmBaud = v);
                    },
                  ),
                ]),
              ),
              const _Hint('ELM327 สาย USB ส่วนใหญ่ใช้ 38400 · vLinker / OBDLink / ตัวแท้บางรุ่นใช้ 115200 — ถ้าขึ้น "ไม่ตอบ" ลองเปลี่ยน\n'
                  'Bluetooth ELM327: จับคู่ใน Windows ก่อน (PIN 1234) แล้วเลือกพอร์ต COM ขาออกที่ Windows สร้างให้'),
            ],
            if (s.source == SourceType.btElm) ...[
              const _Header('อุปกรณ์ Bluetooth'),
              ListTile(
                leading: const Icon(Icons.bluetooth),
                title: Text(s.btName.isEmpty ? 'ยังไม่ได้เลือกอุปกรณ์' : s.btName),
                subtitle: Text(s.btAddress.isEmpty
                    ? 'เลือกจากอุปกรณ์ที่จับคู่ไว้'
                    : s.btAddress),
                trailing: FilledButton(
                    onPressed: _pickBt, child: const Text('เลือก')),
              ),
              const _Hint(
                  'จับคู่ (Pair) Vgate iCar Pro ในหน้าตั้งค่า Bluetooth ของมือถือก่อน — PIN มักเป็น 1234 หรือ 0000\n'
                  'Vgate ต่อได้ทีละเครื่อง: ถ้า บอร์ด ESP32 ต่ออยู่ มือถือจะต่อไม่ได้ (ใช้โหมด ESP32 แทน)'),
            ],
            if (s.source == SourceType.wifiElm) ...[
              const _Header('OBD2 ELM327 WiFi'),
              _hostPort(_elmH, _elmP, s.setElm),
              const _Hint('ต่อ WiFi ของตัว OBD2 ก่อน (ค่าทั่วไป 192.168.0.10 : 35000)'),
            ],
            if (s.source == SourceType.esp32) ...[
              const _Header('ESP32 (บอร์ดจอ)'),
              _hostPort(_espH, _espP, s.setEsp),
              const _Hint(
                  'ให้มือถือต่อ WiFi "Didissnap" (รหัส 12345678) ที่ ESP32 ปล่อยออกมา\n'
                  'ถ้ามือถือถามว่า "WiFi นี้ไม่มีอินเทอร์เน็ต" ให้กด "ใช้ต่อ/คงการเชื่อมต่อ"'),
            ],
            if (!kDesktop && !kLivelog && (s.source == SourceType.btElm || s.source == SourceType.wifiElm || s.cydLink)) ...[
              const _Header('ส่งค่าให้จอ ESP32 CYD (WiFi)'),
              SwitchListTile(
                dense: true,
                title: const Text('ส่งค่าให้จอ CYD'),
                subtitle: ListenableBuilder(
                  listenable: hub.cyd,
                  builder: (_, __) => Text(hub.cyd.status),
                ),
                value: s.cydLink,
                onChanged: (v) async {
                  s.cydLink = v;
                  await Native.syncAutoStart();
                },
              ),
              const _Hint(
                  'ให้จอแอนดรอยด์กับจอ CYD ต่อฮอตสปอตมือถือตัวเดียวกัน — แอปต่อ Vgate แล้วส่งค่าให้จอ CYD ราว 20 ครั้ง/วินาที\n'
                  'แอปทำงานเบื้องหลังต่อได้ (เปิดยูทูป/แผนที่ทับได้) — ปิด "ประหยัดแบตเตอรี่" ให้แอปนี้ในเมนู เปิดแอปอัตโนมัติ'),
            ],
          ],
        );
      },
    );
  }
}

// ======================================================================
//  หน้าปัด
// ======================================================================
/// หน่วยที่โชว์: ชุดสำเร็จ เมตริก / อิมพีเรียล · ตั้งทีละหมวด · แยกรายค่า
class _UnitsSection extends StatelessWidget {
  const _UnitsSection({required this.s});
  final AppSettings s;

  Widget _dd(String cur, List<(String, String)> opts, ValueChanged<String> on, {bool follow = false}) => DropdownButton<String>(
        value: follow ? (cur.isEmpty ? '*' : cur) : cur,
        isDense: true,
        items: [
          if (follow) DropdownMenuItem(value: '*', child: Text(tr('ตามหมวด'))),
          for (final o in opts) DropdownMenuItem(value: o.$1.isEmpty && follow ? '=' : o.$1, child: Text(tr(o.$2))),
        ],
        onChanged: (v) => on(v ?? ''),
      );

  int get _nRen => kGMetrics.where((m) => s.liveLabel(m.name).isNotEmpty).length;

  /// ตั้งชื่อที่โชว์ของค่านี้ (ว่าง = กลับเป็นชื่อเดิม) · ใช้ร่วมกับ "เปลี่ยนชื่อที่แสดง" ในหน้า Live data
  Future<void> _rename(BuildContext context, GMetric m) async {
    final c = TextEditingController(text: s.liveLabel(m.name));
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${tr('ชื่อที่โชว์')} · ${gInfoBase(m, s).$1}'),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: c,
            autofocus: true,
            maxLength: 24,
            decoration: InputDecoration(hintText: gInfoBase(m, s).$1, helperText: tr('ปล่อยว่าง = ใช้ชื่อเดิม')),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(tr('ใช้ชื่อเดิม'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('บันทึก')),
        ],
      ),
    );
    if (r != null) s.setLiveLabel(m.name, r.trim());
  }

  @override
  Widget build(BuildContext context) {
    final metric = UCat.values.every((c) => s.unitCatOf(c).isEmpty) && s.unitOverrides.isEmpty;
    final imp = s.unitCatOf(UCat.temp) == 'F' &&
        s.unitCatOf(UCat.press) == 'psi' &&
        s.unitCatOf(UCat.speed) == 'mph' &&
        s.unitCatOf(UCat.volt).isEmpty &&
        s.unitCatOf(UCat.afr).isEmpty &&
        s.unitOverrides.isEmpty;
    // ค่าที่แปลงหน่วยได้ (ค่ารถ + MAP ในไฟล์ log)
    final items = <(String, String, UCat)>[
      for (final m in kGMetrics)
        if (metricOn(m, s))
          if (unitCat(m.name, gInfoRaw(m, s).$2) case final c?) (m.name, gInfoRaw(m, s).$1, c),
      ('MAP', 'MAP (log)', UCat.press),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ChoiceChip(label: const Text('เมตริก (°C · bar/kPa · km/h)'), selected: metric, onSelected: (_) => s.unitPreset(false)),
          ChoiceChip(label: const Text('อิมพีเรียล (°F · psi · mph)'), selected: imp, onSelected: (_) => s.unitPreset(true)),
          if (!metric && !imp) Chip(label: Text(tr('กำหนดเอง'))),
        ]),
        const SizedBox(height: 6),
        for (final c in UCat.values)
          Row(children: [
            Expanded(child: Text(kUnitCatName[c]!)),
            _dd(s.unitCatOf(c), kUnitOpts[c]!, (v) => s.setUnitCat(c, v)),
          ]),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('${tr('แยกรายค่า')}${s.unitOverrides.isEmpty ? '' : ' (${s.unitOverrides.length})'}'),
          subtitle: Text(tr('ค่าไหนอยากใช้หน่วยต่างจากหมวด ตั้งตรงนี้'), style: const TextStyle(fontSize: 12)),
          children: [
            for (final it in items)
              Row(children: [
                Expanded(child: Text(it.$2, maxLines: 1, overflow: TextOverflow.ellipsis)),
                _dd(s.unitOverrides[it.$1] == null ? '' : (s.unitOverrides[it.$1]!.isEmpty ? '=' : s.unitOverrides[it.$1]!), kUnitOpts[it.$3]!,
                    (v) => s.setUnitOverride(it.$1, v == '*' ? null : (v == '=' ? '' : v)),
                    follow: true),
              ]),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('${tr('ทศนิยม (แยกรายค่า)')}${s.decOverrides.isEmpty ? '' : ' (${s.decOverrides.length})'}'),
          subtitle: Text(tr('ค่าที่มีจุดทศนิยม เลือกให้โชว์ 1 / 2 / 3 ตำแหน่ง (หรือไม่มีทศนิยม)'), style: const TextStyle(fontSize: 12)),
          children: [
            if (s.decOverrides.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                    onPressed: () {
                      for (final k in s.decOverrides.keys.toList()) {
                        s.setDecOverride(k, null);
                      }
                    },
                    child: Text(tr('คืนทศนิยมเดิมทั้งหมด'))),
              ),
            for (final m in kGMetrics)
              if (metricOn(m, s) && (metricDec(m) > 0 || (unitConv(m.name, gInfoRaw(m, s).$2, metricDec(m), s)?.dec ?? 0) > 0 || s.decOverrides.containsKey(m.name)))
                Row(children: [
                  Expanded(child: Text('${gInfoRaw(m, s).$1}${gInfoRaw(m, s).$2.isEmpty ? '' : ' (${gInfo(m, s).$2})'}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                  DropdownButton<int>(
                    value: s.decOverrides[m.name] ?? -1,
                    isDense: true,
                    items: [
                      DropdownMenuItem(value: -1, child: Text('${tr('เดิม')} (${metricDec(m)})')),
                      DropdownMenuItem(value: 0, child: Text(tr('ไม่มีทศนิยม'))),
                      for (final d in [1, 2, 3]) DropdownMenuItem(value: d, child: Text('$d ${tr('ตำแหน่ง')}  (${(12.3456).toStringAsFixed(d)})')),
                    ],
                    onChanged: (v) => s.setDecOverride(m.name, v == null || v < 0 ? null : v),
                  ),
                ]),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('${tr('ชื่อที่โชว์ (ตั้งเอง)')}${_nRen == 0 ? '' : ' ($_nRen)'}'),
          subtitle: Text(tr('เปลี่ยนชื่อค่าที่โชว์บนหน้าปัด / Launcher / Live data / กราฟ เช่น CVT TEMP → ATF TEMP · ปล่อยว่าง = ชื่อเดิม'),
              style: const TextStyle(fontSize: 12)),
          children: [
            for (final m in kGMetrics)
              if (metricOn(m, s) || s.liveLabel(m.name).isNotEmpty)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(gInfo(m, s).$1, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: s.liveLabel(m.name).isEmpty ? null : Text('${tr('ชื่อเดิม')}: ${gInfoBase(m, s).$1}', style: const TextStyle(fontSize: 11.5)),
                  trailing: const Icon(Icons.edit_outlined, size: 18),
                  onTap: () => _rename(context, m),
                ),
          ],
        ),
        Text(tr('ไฟล์ log / CSV / ค่าที่ส่งพิท ยังเก็บหน่วยเดิม · หน้าปัดแบบเข็ม / หน้าจูน ยังใช้หน่วยเดิม · MultiLog มีผลกับไฟล์ที่เปิดหลังเปลี่ยน'),
            style: const TextStyle(fontSize: 11.5, color: Colors.white54)),
      ]),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow(this.label, this.value, this.min, this.max, this.step,
      this.onChanged,
      {this.unit = '', this.fmt});
  final String label, unit;
  final String Function(int)? fmt;
  final int value, min, max, step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      title: Text(label, style: const TextStyle(fontSize: 14)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value - step >= min ? () => onChanged(value - step) : null,
        ),
        SizedBox(
          width: 90,
          child: Text(fmt != null ? fmt!(value) : '$value$unit',
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          onPressed: value + step <= max ? () => onChanged(value + step) : null,
        ),
      ]),
    );
  }
}

class DisplayTab extends StatefulWidget {
  const DisplayTab({super.key, required this.settings, required this.hub, this.logoFirst = false});
  final AppSettings settings;
  final DataHub hub;
  /// เปิดจากการ์ด "โลโก้ / เสียง" → เลื่อนไปที่ส่วนโลโก้ให้เลย
  final bool logoFirst;
  @override
  State<DisplayTab> createState() => _DisplayTabState();
}

class _DisplayTabState extends State<DisplayTab> {
  final _logoKey = GlobalKey();
  AppSettings get settings => widget.settings;
  DataHub get hub => widget.hub;

  @override
  void initState() {
    super.initState();
    if (widget.logoFirst) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _logoKey.currentContext;
        if (c != null) Scrollable.ensureVisible(c);
      });
    }
  }

  /// คอม: หัวข้อแต่ละกลุ่มเป็นแถบกดเปิด/ปิด (ExpansionTile) · มือถือ: เรียงยาวตามเดิม
  final Set<String> _open = {};
  List<Widget> _groups(BuildContext context, List<Widget> l) {
    if (!kDesktop) return l;
    final a = Theme.of(context).colorScheme.primary;
    final out = <Widget>[];
    String? title;
    var kids = <Widget>[];
    void flush() {
      if (title == null) {
        out.addAll(kids);
      } else if (kids.isNotEmpty) {
        final t = title!;
        final open = _open.contains(t) || (widget.logoFirst && t == 'ตอนเปิดแอป');
        out.add(Card(
          color: const Color(0xFF141414),
          margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: ExpansionTile(
            key: PageStorageKey('disp_$t'),
            initiallyExpanded: open,
            onExpansionChanged: (v) => v ? _open.add(t) : _open.remove(t),
            iconColor: a,
            collapsedIconColor: Colors.white54,
            title: Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: open ? a : null)),
            childrenPadding: const EdgeInsets.only(bottom: 8),
            children: kids,
          ),
        ));
      }
      kids = <Widget>[];
    }

    for (final w in l) {
      final h = w is _Header ? w : (w is KeyedSubtree && w.child is _Header ? w.child as _Header : null);
      if (h != null) {
        flush();
        title = h.text.replaceAll(' (ปัดซ้าย/ขวา)', '');
      } else {
        kids.add(w);
      }
    }
    flush();
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = settings;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) => _FoldList(
        cacheExtent: 4000,
        padding: const EdgeInsets.only(bottom: 24),
        children: _groups(context, [
          if (!kDesktop) ...[
          const _Header('รอบเครื่อง'),
          _StepRow('รอบสูงสุดของหน้าปัด', s.maxRpm, 3000, 12000, 500, (v) {
            s.maxRpm = v;
            if (s.redline > v) s.redline = v;
            if (s.shiftStart >= s.redline) s.shiftStart = s.redline - 500;
          }),
          _StepRow('Redline (กะพริบเตือน)', s.redline, s.shiftStart + 100,
              s.maxRpm, 100, (v) => s.redline = v),
          if (!kDesktop)
          _StepRow('รอบเปลี่ยนเกียร์ (ไฟ Shift / บี๊บ / หน้า SHIFT)', s.shiftStart, 1000, s.redline - 100,
              100, (v) => s.shiftStart = v),
          const _Header('อื่น ๆ'),
          _StepRow('ความเร็วสูงสุด', s.maxSpeed, 120, 360, 20,
              (v) => s.maxSpeed = v,
              unit: ' km/h'),
          if (!kDesktop)
          _StepRow('เตือนความร้อนน้ำที่', s.ectWarn, 85, 125, 1,
              (v) => s.ectWarn = v,
              unit: ' °C'),
          _StepRow('AFR stoich (เบนซิน 14.7 / E20 13.8 / E85 9.8)', s.afrStoich10, 50, 200, 1,
              (v) => s.afrStoich10 = v,
              fmt: (v) => (v / 10).toStringAsFixed(1)),
          ],
          if (s.svcOrangeOn) ...[
          const _Header('ลูกเล่นหน้าเกจดำส้ม (Race sweep / HUD)'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (bit, name) in kFxList)
                FilterChip(
                  label: Text(name),
                  selected: s.fxFlags & bit != 0,
                  onSelected: (v) => s.fxFlags = v ? s.fxFlags | bit : s.fxFlags & ~bit,
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              TextButton(onPressed: () => s.fxFlags = kFxAll, child: const Text('เปิดทั้งหมด')),
              TextButton(onPressed: () => s.fxFlags = 0, child: const Text('ปิดทั้งหมด (ประหยัดเครื่อง)')),
            ]),
          ),
          const _Hint('จอรถหน่วงหรือกระตุก ลองปิด "เส้นความเร็วตอนเร่ง" กับ "นีออนเรืองแสง" ก่อน'),
          ],
          if (s.svcAnimeOn) ...[
          const _Header('หน้าเกจอนิเมะ'),
          if (kLauncher)
            ListTile(
              dense: true,
              leading: const Icon(Icons.accessibility_new),
              title: const Text('ตัวละครพิกเซล (เต้นตามรอบ)'),
              subtitle: const Text('ชุด · ผม · ของแต่ง · สี · ท่าเต้น'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PixelSetupPage(hub: widget.hub))),
            ),
          for (final (id, t) in const [('avn', 'ตัวละคร + กล่องข้อความ'), if (kLauncher) ('a3d', 'ตัวละคร 3D (.vrm)'), ('amanga', 'หน้ามังงะ')])
            ListTile(
              dense: true,
              leading: const Icon(Icons.add_photo_alternate_outlined),
              title: Text(t),
              subtitle: Text(id == 'a3d' ? 'เลือกโมเดล · มุมกล้อง · ลูกเล่น · สี' : 'ใส่รูป · ตำแหน่ง · ลูกเล่น · สี'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AnimeSetupPage(id: id, hub: widget.hub))),
            ),
          ],
          const _Header('หน่วย (แสดงผล)'),
          _UnitsSection(s: s),
          SwitchListTile(
            dense: true,
            title: Text(kDesktop ? 'ไม่ให้จอคอมดับ / พักเครื่อง ระหว่างเปิดโปรแกรม' : 'เปิดหน้าจอค้างไว้ตลอด'),
            value: s.keepScreenOn,
            onChanged: (v) => s.keepScreenOn = v,
          ),
          if (!kDesktop)
          SwitchListTile(
            dense: true,
            title: const Text('กลับจอ 180° (FLIP)'),
            subtitle: const Text('ใช้เมื่อติดมือถือกลับหัวกับขาจับ'),
            value: s.flip,
            onChanged: (v) => s.flip = v,
          ),
          if (!kLivelog) ...[ // Didislivelog: ไม่มีโลโก้ / เสียง
          KeyedSubtree(key: _logoKey, child: const _Header('ตอนเปิดแอป')),
          for (final (v, t, sub) in const [
            (3, 'โลโก้ DIDIS (ไฟหน้า)', '~3 วินาที (แตะจอเพื่อข้าม)'),
            (4, 'โลโก้ของฉันอย่างเดียว', 'รูป / GIF / วิดีโอ ที่เลือกเอง แล้วเข้าหน้าหลัก'),
            (2, 'โลโก้สุ่ม OYT (แบบจอ ESP32-S3 4.3")', 'สุ่มสี 8 สี + ฟอนต์ 8/16/32-bit ทุกครั้ง ~6 วินาที (แตะจอเพื่อข้าม)'),
            (1, 'คลิปวิดีโอ', 'เล่นจนจบ → จอดำ → เข้าหน้าปัด (แตะจอเพื่อข้าม)'),
            (0, 'ไม่มี (เข้าหน้าปัดทันที)', ''),
          ])
            if (!kDesktop) // คอม: มีหน้าเปิด Didislivelog เสมอ → เหลือแค่โลโก้ของฉัน
            RadioListTile<int>(
              dense: true,
              title: Text(t),
              subtitle: sub.isEmpty ? null : Text(sub),
              value: v,
              groupValue: s.bootMode,
              onChanged: (x) async {
                // โลโก้ของฉัน: ยังไม่มีไฟล์ → ให้เลือกก่อน (ยกเลิก = ไม่เปลี่ยน)
                if (x == 4) {
                  if (s.myLogoPath.isEmpty && !await CustomLogoPage.pick(s)) return;
                  s.myLogoOn = true;
                }
                s.bootMode = x ?? 2;
              },
            ),
          if (s.bootMode == 3 && !kDesktop)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (ctx) => BootVideoPage(settings: s, logo: true, next: () => const _PreviewDone()))),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('ดูตัวอย่าง'),
                ),
              ),
            ),
          if (kDesktop || s.bootMode == 2 || s.bootMode == 4) ...[
            if (kDesktop || s.bootMode == 2)
            SwitchListTile(
              dense: true,
              title: Text(kDesktop ? 'โลโก้ของฉัน (เล่นต่อจากหน้าเปิด Didislivelog)' : 'โลโก้ของฉัน (เล่นต่อจากโลโก้สุ่ม)'),
              subtitle: Text(s.myLogoPath.isEmpty
                  ? 'ยังไม่ได้เลือก — รูป / GIF / วิดีโอ'
                  : '${CustomLogoPage.isVideo(s.myLogoPath) ? 'วิดีโอ' : 'รูป/GIF'}: ${s.myLogoPath.split('/').last}'),
              value: s.myLogoOn && s.myLogoPath.isNotEmpty,
              onChanged: (v) async {
                if (v && s.myLogoPath.isEmpty) {
                  await CustomLogoPage.pick(s);
                } else {
                  s.myLogoOn = v;
                }
              },
            ),
            if (s.myLogoOn && s.myLogoPath.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(spacing: 12, children: [
                  OutlinedButton.icon(
                    onPressed: () => CustomLogoPage.pick(s),
                    icon: const Icon(Icons.image),
                    label: const Text('เปลี่ยนโลโก้'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (ctx) => CustomLogoPage(
                            settings: s, next: () => const _PreviewDone()))),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('ดูตัวอย่าง'),
                  ),
                ]),
              ),
              if (!CustomLogoPage.isVideo(s.myLogoPath))
                _StepRow('แสดงนาน', s.myLogoSec, 1, 15, 1, (v) => s.myLogoSec = v, unit: ' วินาที'),
              SwitchListTile(
                dense: true,
                title: const Text('เต็มจอ (ครอปขอบ)'),
                subtitle: const Text('ปิด = พอดีจอ มีขอบดำ'),
                value: s.myLogoFill,
                onChanged: (v) => s.myLogoFill = v,
              ),
              if (CustomLogoPage.isVideo(s.myLogoPath))
                SwitchListTile(
                  dense: true,
                  title: const Text('เปิดเสียงวิดีโอ'),
                  value: s.myLogoSound,
                  onChanged: (v) => s.myLogoSound = v,
                ),
            ],
          ],
          if (!kDesktop) ...[
          const _Header('เสียงตอนบิดกุญแจ'),
          ListTile(
            dense: true,
            title: const Text('เสียง'),
            subtitle: Text(s.keySound == 4
                ? (s.keySoundPath.isEmpty ? 'ยังไม่ได้เลือกไฟล์' : s.keySoundPath.split('/').last)
                : 'เล่นตอนแอปเปิดเองเพราะรถติด/จอรถตื่น'),
            trailing: DropdownButton<int>(
              value: s.keySound.clamp(0, KeySound.builtIn.length - 1),
              items: [
                for (var i = 0; i < KeySound.builtIn.length; i++)
                  DropdownMenuItem(value: i, child: Text(KeySound.builtIn[i].$1)),
              ],
              onChanged: (v) async {
                if (v == 4) {
                  final p = await Native.pickAudio();
                  if (p == null) return;
                  s.keySoundPath = p;
                }
                s.keySound = v ?? 0;
                if ((v ?? 0) > 0) KeySound.play(s, force: true);
              },
            ),
          ),
          if (s.keySound > 0) ...[
            _StepRow('ความดัง', s.keySoundVol, 0, 100, 10, (v) => s.keySoundVol = v, unit: '%'),
            SwitchListTile(
              dense: true,
              title: const Text('เล่นทุกครั้งที่เปิดแอป'),
              subtitle: const Text('ปิด = เล่นเฉพาะตอนรถติด (แอปเด้งขึ้นเอง หรือแอปเปิดค้างไว้แล้วจอรถตื่น)'),
              value: s.keySoundAlways,
              onChanged: (v) => s.keySoundAlways = v,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                OutlinedButton.icon(
                  onPressed: () => KeySound.play(s, force: true),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('ลองฟัง'),
                ),
                const SizedBox(width: 12),
                if (s.keySound == 4)
                  OutlinedButton.icon(
                    onPressed: () async {
                      final p = await Native.pickAudio();
                      if (p != null) s.keySoundPath = p;
                    },
                    icon: const Icon(Icons.audio_file),
                    label: const Text('เปลี่ยนไฟล์'),
                  ),
              ]),
            ),
          ],
          SwitchListTile(
            dense: true,
            title: const Text('เปิดเสียงคลิป'),
            value: s.bootSound,
            onChanged: s.bootMode == 1 ? (v) => s.bootSound = v : null,
          ),
          ],
          ],
          if (!kDesktop)
          ListTile(
            dense: true,
            title: const Text('TRIP (ระยะทางที่คำนวณจากความเร็ว)'),
            subtitle: Text('ทริป A ${s.live('tripA').toStringAsFixed(1)} km (รีเซ็ต/ทริป B ดูที่แท็บ ทริป/เตือน)'),
            trailing: FilledButton.tonal(
              onPressed: () {
                hub.data.trip = 0;
                s.resetTrip('A');
                _snack(context, 'รีเซ็ต TRIP แล้ว');
              },
              child: const Text('รีเซ็ต'),
            ),
          ),
          _Header(kDesktop ? 'หน้าที่แสดง (Prev / Next)' : 'หน้าที่แสดง (ปัดซ้าย/ขวา)'),
          for (final p in s.allPages)
            SwitchListTile(
              dense: true,
              secondary: p.$1.startsWith('skin:')
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      if (s.skinEditable(p.$1.substring(5)))
                        IconButton(
                          tooltip: tr('จัดวางเกจ'),
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SkinEditPage(id: p.$1.substring(5), hub: hub))),
                        ),
                      IconButton(
                      tooltip: tr('ลบสกินนี้'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text('${tr('ลบ')} ${p.$2}?'),
                            content: const Text('ลบไฟล์สกินออกจากแอป (ไฟล์ .zip ต้นฉบับไม่หาย นำเข้าใหม่ได้)'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
                              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ลบ')),
                            ],
                          ),
                        );
                        if (ok == true) await SkinStore.delete(p.$1.substring(5), s);
                      },
                    ),
                    ])
                  : p.$1.startsWith('gif') && s.gifPageCount > 1
                  ? IconButton(
                      tooltip: tr('ลบหน้านี้'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text('${tr('ลบหน้า')} ${p.$2.split(' (').first}?'),
                            content: const Text('ค่าตั้งของหน้านี้ (GIF / สี / ช่องค่า) จะหายไป'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
                              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ลบ')),
                            ],
                          ),
                        );
                        if (ok == true) s.deleteGifPage(int.parse(p.$1.substring(3)) - 1);
                      },
                    )
                  : null,
              title: Text(p.$2),
              value: s.pages.contains(p.$1),
              onChanged: (on) {
                final cur = s.pages;
                if (!on && cur.length <= 1) {
                  _snack(context, 'ต้องเปิดไว้อย่างน้อย 1 หน้า');
                  return;
                }
                s.pages = s.allPages
                    .map((e) => e.$1)
                    .where((id) => id == p.$1 ? on : cur.contains(id))
                    .toList();
              },
            ),
          if (!kDesktop && !kLivelog)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                icon: const Icon(Icons.add),
                label: Text('เพิ่มหน้า GIF (มี ${s.gifPageCount}/20)'),
                onPressed: s.gifPageCount >= 20
                    ? null
                    : () {
                        final i = s.addGifPage();
                        if (i >= 0) _snack(context, 'เพิ่มหน้า GIF ${i + 1} แล้ว — ปัดไปหน้านั้น แล้วกดค้างที่ตัวเลขเพื่อเลือก GIF');
                      },
              ),
            ),
          ),
          if (!kDesktop) ...[
          const _Header('สกินหน้าปัด (นำเข้า / ทำเอง)'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Wrap(spacing: 10, runSpacing: 8, children: [
              FilledButton.icon(
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('นำเข้าสกิน (.zip / รูป)'),
                onPressed: () async {
                  final m = await importSkinFlow(context, hub);
                  if (m != null && context.mounted) _snack(context, m);
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('ทำหน้าเกจจากรูป'),
                onPressed: () async {
                  final m = await importSkinFlow(context, hub, gallery: true);
                  if (m != null && context.mounted) _snack(context, m);
                },
              ),
            ]),
          ),
          if (kLauncher && SkinStore.builtin.any((id) => !s.skins.any((e) => e.$1 == id)))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.restore),
                  label: const Text('ใส่หน้าเกจที่มากับแอปคืน'),
                  onPressed: () async {
                    final n = await SkinStore.installBuiltin(s, restore: true);
                    if (context.mounted) _snack(context, 'ใส่คืนแล้ว $n หน้า — ปัดไปหน้าท้าย ๆ เพื่อดู');
                  },
                ),
              ),
            ),
          _Hint('ใช้ได้: สกินของแอป · ธีม Torque Pro (แปลงให้เอง) · รูปหน้าปัดจากที่ไหนก็ได้ (png / jpg / webp / gif) หรือ zip รูป — เลือกรูปแล้ววางเกจเองในแอป${kLauncher ? ' · หน้าปัดชุด Didi 20 แบบ (.json / Didi Monitor .apk)' : ''}\n'
              'แก้การจัดวาง = ปุ่มดินสอในรายการหน้าด้านบน · ลบ = ปุ่มถังขยะ · ในหน้าเกจ กดค้างที่เกจเพื่อเปลี่ยนค่า'),
          ],
        ]),
      ),
    );
  }
}

// ======================================================================
//  เกียร์
// ======================================================================
class GearTab extends StatefulWidget {
  const GearTab({super.key, required this.settings, required this.hub});
  final AppSettings settings;
  final DataHub hub;
  @override
  State<GearTab> createState() => _GearTabState();
}

class _GearTabState extends State<GearTab> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _presets(BuildContext context) async {
    final p = await showDialog<GearPreset>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('พรีเซ็ตเกียร์ (ยางเดิมโรงงาน)'),
        children: [
          for (final p in kGearPresets)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, p),
              child: ListTile(
                dense: true,
                title: Text(p.name),
                subtitle: Text(p.type == 2
                    ? 'ไม่มีเกียร์ตายตัว → โชว์ D'
                    : '${p.tire} · ${p.kmh.map((e) => e.toStringAsFixed(1)).join(' / ')} km/h ต่อ 1000 rpm'),
              ),
            ),
        ],
      ),
    );
    if (p == null) return;
    final s = widget.settings;
    s.gearType = p.type;
    if (p.gears.isNotEmpty) s.gearRatios = p.kmh;
    setState(() {});
    if (context.mounted) {
      _snack(context, 'ใช้พรีเซ็ต ${p.name} แล้ว — ถ้าเปลี่ยนขนาดยาง ให้ขับแล้วกด "จำค่า" ทีละเกียร์');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final d = widget.hub.data;
    final ratio = (d.rpm > 400 && d.speed > 2) ? d.speed / (d.rpm / 1000) : null;
    final gears = s.gearRatios;
    void save(List<double> g) {
      s.gearRatios = g;
      setState(() {});
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('ธรรมดา')),
                ButtonSegment(value: 1, label: Text('ออโต้')),
                ButtonSegment(value: 2, label: Text('CVT')),
              ],
              selected: {s.gearType},
              onSelectionChanged: (v) => setState(() => s.gearType = v.first),
            ),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.list_alt),
              label: const Text('เลือกพรีเซ็ต'),
              onPressed: () => _presets(context),
            ),
          ]),
        ),
        _Hint(switch (s.gearType) {
          2 => 'CVT ไม่มีเกียร์ตายตัว (อัตราทดเปลี่ยนตลอด) — หน้าปัดจะโชว์ D ตอนรถวิ่ง\n'
              'แอปรู้แค่รอบกับความเร็ว ไม่รู้ว่าคันเกียร์อยู่ P / R / N / D',
          1 => 'ออโต้: แอปเดาเกียร์จาก "ความเร็ว ÷ รอบ" เหมือนกัน แต่ทอร์คคอนเวอร์เตอร์ลื่นได้ (ออกตัว / เร่งแรง)\n'
              'ช่วงที่เดาไม่ได้จะโชว์ D — ขับคงที่ในแต่ละเกียร์ (เกียร์ล็อกแล้ว) แล้วกด "จำค่า" จะแม่นขึ้น',
          _ => 'แอปเดาเกียร์จาก "ความเร็ว ÷ รอบ" — ขับคงที่ในแต่ละเกียร์ (ไม่เหยียบคลัตช์) แล้วกด "จำค่า" ของเกียร์นั้น',
        }),
        ListTile(
          dense: true,
          leading: const Icon(Icons.speed),
          title: Text(
              'ตอนนี้: ${fmt(d.rpm)} rpm · ${fmt(d.speed)} km/h · '
              'อัตรา ${ratio == null ? '--' : ratio.toStringAsFixed(2)} · '
              'เกียร์ ${estimateGear(HondaLive.gearRpm(d), d.speed, gears, type: s.gearType)}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ),
        if (s.gearType != 2)
        for (var i = 0; i < gears.length; i++)
          ListTile(
            dense: true,
            title: Text('เกียร์ ${i + 1}'),
            subtitle: Text('${gears[i].toStringAsFixed(2)} km/h ต่อ 1000 rpm'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                icon: const Icon(Icons.remove),
                onPressed: () {
                  final g = List<double>.of(gears);
                  g[i] = g[i] - 0.1;
                  save(g);
                },
              ),
              IconButton(
                icon: const Icon(Icons.add),
                onPressed: () {
                  final g = List<double>.of(gears);
                  g[i] = g[i] + 0.1;
                  save(g);
                },
              ),
              FilledButton.tonal(
                onPressed: ratio == null
                    ? null
                    : () {
                        final g = List<double>.of(gears);
                        g[i] = ratio;
                        save(g);
                      },
                child: const Text('จำค่า'),
              ),
            ]),
          ),
        if (s.gearType != 2)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(spacing: 8, children: [
            TextButton(
              onPressed: gears.length >= 7
                  ? null
                  : () => save([...gears, gears.last + 6]),
              child: const Text('เพิ่มเกียร์'),
            ),
            TextButton(
              onPressed: gears.length <= 3
                  ? null
                  : () => save(gears.sublist(0, gears.length - 1)),
              child: const Text('ลบเกียร์สุดท้าย'),
            ),
            TextButton(
              onPressed: () {
                s.resetGears();
                setState(() {});
              },
              child: const Text('คืนค่าเริ่มต้น'),
            ),
          ]),
        ),
      ],
    );
  }
}

// ======================================================================
//  รูปพื้นหลัง
// ======================================================================
class PicturesTab extends StatefulWidget {
  const PicturesTab({super.key, required this.settings, required this.hub});
  final AppSettings settings;
  final DataHub hub;
  @override
  State<PicturesTab> createState() => _PicturesTabState();
}

class _PicturesTabState extends State<PicturesTab> {
  bool _busy = false;
  Timer? _t;
  String? _showing;

  @override
  void initState() {
    super.initState();
    // อัปเดตป้าย "กำลังแสดง" ตามรอบปัจจุบัน
    _t = Timer.periodic(const Duration(milliseconds: 300), (_) {
      final now = widget.settings.pictureFor(widget.hub.data.rpm);
      if (now != _showing && mounted) setState(() => _showing = now);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _add() async {
    setState(() => _busy = true);
    try {
      final files = await ImagePicker().pickMultiImage();
      if (files.isEmpty) return;
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/backgrounds');
      await dir.create(recursive: true);
      final list = List<String>.of(widget.settings.pictures);
      var n = 0;
      for (final f in files) {
        final dot = f.name.lastIndexOf('.');
        final ext = dot >= 0 ? f.name.substring(dot).toLowerCase() : '.jpg';
        final dst =
            '${dir.path}/bg_${DateTime.now().microsecondsSinceEpoch}_$n$ext';
        n++;
        await File(f.path).copy(dst);
        list.add(dst);
      }
      widget.settings.pictures = list;
    } catch (e) {
      if (mounted) _snack(context, 'เพิ่มรูปไม่ได้: ${errText(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _remove(String p) {
    widget.settings.pictures =
        widget.settings.pictures.where((e) => e != p).toList();
    try {
      File(p).deleteSync();
    } catch (_) {}
  }

  void _clear() {
    final list = widget.settings.pictures;
    widget.settings.pictures = const [];
    for (final p in list) {
      try {
        File(p).deleteSync();
      } catch (_) {}
    }
  }

  Future<void> _typeRpm(String path) async {
    final ctl =
        TextEditingController(text: '${widget.settings.picRpm(path)}');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('รูปนี้เริ่มแสดงที่รอบ'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'rpm'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ยกเลิก')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, int.tryParse(ctl.text.trim())),
              child: const Text('ตกลง')),
        ],
      ),
    );
    ctl.dispose();
    if (v != null) widget.settings.setPic(path, rpm: v);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        final pics = s.pictures;
        final active = s.activePictures();
        // ข้อความช่วงรอบของแต่ละรูปที่เปิดอยู่
        final ranges = <String, String>{};
        for (var i = 0; i < active.length; i++) {
          final from = i == 0 ? 0 : active[i].$2;
          ranges[active[i].$1] = active.length == 1
              ? 'แสดงตลอด (ภาพนิ่ง/GIF)'
              : (i == active.length - 1
                  ? '$from rpm ขึ้นไป'
                  : '$from – ${active[i + 1].$2 - 1} rpm');
        }
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(children: [
              FilledButton.icon(
                onPressed: _busy ? null : _add,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('เพิ่มรูป'),
              ),
              const SizedBox(width: 8),
              if (pics.isNotEmpty)
                TextButton(onPressed: _clear, child: const Text('ลบทั้งหมด')),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'เปิด/ปิดสวิตช์ = เลือกรูปที่จะแสดง · เปิดไว้รูปเดียว = แสดงตลอด · กดค้างแล้วลากเพื่อเรียงลำดับ · รองรับ GIF',
                  style: TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ),
            ]),
          ),
          ListTile(
            dense: true,
            leading: const Icon(Icons.text_fields),
            title: const Text('ปรับตัวเลข / ข้อความ / สี / ฟอนต์ บนหน้านี้'),
            subtitle: Text('ฟอนต์: ${PicDashCfg.fonts[s.picDash.font] ?? s.picDash.font}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _picDashEditor(context, s),
          ),
          SwitchListTile(
            dense: true,
            title: const Text('แบ่งช่วงรอบอัตโนมัติ (เท่า ๆ กันถึง redline)'),
            subtitle: Text(s.picAuto
                ? 'ปิดเพื่อกำหนดเองว่าแต่ละรูปเริ่มแสดงที่กี่รอบ'
                : 'กำหนดเอง: แตะตัวเลขเพื่อพิมพ์รอบ หรือกด − / + (ทีละ 100)'),
            value: s.picAuto,
            onChanged: (v) => s.picAuto = v,
          ),
          if (_busy) const LinearProgressIndicator(),
          Expanded(
            child: ReorderableListView.builder(
              itemCount: pics.length,
              onReorder: (from, to) {
                final l = List<String>.of(pics);
                var t = to;
                if (t > from) t--;
                final it = l.removeAt(from);
                l.insert(t, it);
                s.pictures = l;
              },
              itemBuilder: (context, i) {
                final p = pics[i];
                final on = s.picOn(p);
                final showing = p == _showing;
                return ListTile(
                  key: ValueKey(p),
                  dense: true,
                  leading: Opacity(
                    opacity: on ? 1 : 0.35,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                            color: showing ? kAccent : Colors.transparent,
                            width: 2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.file(File(p),
                            width: 80,
                            height: 44,
                            fit: BoxFit.cover,
                            cacheWidth: 160,
                            errorBuilder: (_, __, ___) =>
                                const SizedBox(width: 80, height: 44)),
                      ),
                    ),
                  ),
                  title: Text(
                      'รูป ${i + 1}${showing ? '  · กำลังแสดง' : ''}',
                      style: TextStyle(color: showing ? kAccent : null)),
                  subtitle: Text(on ? (ranges[p] ?? '') : 'ไม่แสดง'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (!s.picAuto && on) ...[
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () =>
                            s.setPic(p, rpm: s.picRpm(p) - 100),
                      ),
                      InkWell(
                        onTap: () => _typeRpm(p),
                        child: Container(
                          width: 92,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white24),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text('${s.picRpm(p)}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () =>
                            s.setPic(p, rpm: s.picRpm(p) + 100),
                      ),
                    ],
                    Switch(value: on, onChanged: (v) => s.setPic(p, on: v)),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _remove(p),
                    ),
                  ]),
                );
              },
            ),
          ),
        ]);
      },
    );
  }
}

// ======================================================================
//  DTC
// ======================================================================
class DtcTab extends StatefulWidget {
  const DtcTab({super.key, required this.hub});
  final DataHub hub;
  @override
  State<DtcTab> createState() => _DtcTabState();
}

class _DtcTabState extends State<DtcTab> {
  List<String>? _codes, _pending;
  FreezeFrame? _ff;
  bool _ffTried = false;
  String? _err;
  bool _busy = false;
  String _step = '';

  Future<void> _read() async {
    setState(() {
      _busy = true;
      _err = null;
      _ff = null;
      _ffTried = false;
      _step = 'อ่านรหัสที่ทำให้ไฟโชว์...';
    });
    try {
      final c = await widget.hub.readDtc();
      if (!mounted) return;
      setState(() {
        _codes = c;
        _step = 'อ่านรหัสรอยืนยัน...';
      });
      final p = await widget.hub.readPending();
      if (!mounted) return;
      setState(() {
        _pending = p.where((e) => !c.contains(e)).toList();
        _step = 'อ่าน freeze frame (ค่าตอนไฟโชว์ติด)...';
      });
      final ff = await readFreezeFrame(widget.hub);
      if (mounted) setState(() {
        _ff = ff;
        _ffTried = true;
      });
    } catch (e) {
      if (mounted) setState(() => _err = errText(e));
    } finally {
      if (mounted) setState(() {
        _busy = false;
        _step = '';
      });
    }
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบรหัส DTC?'),
        content: const Text(
            'จะล้างรหัส + freeze frame และดับไฟ Check Engine (ข้อมูล Readiness จะถูกรีเซ็ตด้วย)\n'
            'แนะนำให้จดรหัส/ถ่ายรูปหน้านี้ไว้ก่อน · ดับเครื่อง แต่เปิดสวิตช์กุญแจค้างไว้ที่ ON'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ลบ')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final done = await widget.hub.clearDtc();
      if (!mounted) return;
      _snack(context, done ? 'ลบรหัส DTC แล้ว' : 'ECU ไม่ยืนยันการลบ');
      if (done) {
        setState(() {
          _codes = [];
          _pending = [];
          _ff = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _err = errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _codeTile(String c, {bool pending = false}) {
    final sev = dtcSeverity(c);
    final col = pending ? Colors.white54 : (sev == 2 ? kRed : kAmber);
    // ค้นพร้อมรุ่นรถ (ถ้าเคยเลือกรถในหน้าไดโน)
    final car = widget.hub.settings.dynoCfg.isEmpty ? 'OBD2' : DynoCfg.of(widget.hub.settings).title;
    return ListTile(
      leading: Icon(pending ? Icons.schedule : Icons.warning_amber_rounded, color: col),
      title: Row(children: [
        Text(c, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        if (sev == 2 && !pending) ...[
          const SizedBox(width: 8),
          const Text('ควรรีบตรวจ', style: TextStyle(fontSize: 12, color: kRed)),
        ],
      ]),
      subtitle: Text(dtcThai(c)),
      trailing: IconButton(
        tooltip: tr('ค้นในเว็บ'),
        icon: const Icon(Icons.travel_explore),
        onPressed: () => Native.openUrl('https://www.google.com/search?q=${Uri.encodeComponent('$c $car')}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final codes = _codes, pend = _pending, ff = _ff;
    return _FoldList(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            FilledButton.icon(
              onPressed: _busy ? null : _read,
              icon: const Icon(Icons.search),
              label: const Text('อ่าน DTC'),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _clear,
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('ลบ DTC'),
            ),
            const SizedBox(width: 16),
            if (_step.isNotEmpty) Expanded(child: Text(_step, style: const TextStyle(color: Colors.white60))),
          ]),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_err != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(_err!, style: const TextStyle(color: kRed)),
          ),
        if (codes != null && codes.isEmpty && (pend == null || pend.isEmpty))
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('ไม่พบรหัส DTC ✓', style: TextStyle(fontSize: 18, color: kGreen)),
          ),
        if (codes != null && codes.isNotEmpty) ...[
          const _Header('รหัสที่ทำให้ไฟโชว์ติด'),
          for (final c in codes) _codeTile(c),
        ],
        if (pend != null && pend.isNotEmpty) ...[
          const _Header('รหัสรอยืนยัน (เกิดแล้ว แต่ยังไม่ติดไฟโชว์)'),
          for (final c in pend) _codeTile(c, pending: true),
          const _Hint('ถ้าเกิดซ้ำในการขับรอบถัดไป กล่องจะยืนยันแล้วไฟโชว์ติด · ถ้าไม่เกิดอีก จะหายไปเอง'),
        ],
        if (ff != null) ...[
          _Header('Freeze frame — ค่าตอนไฟโชว์ติด${ff.code.isEmpty ? '' : ' (จาก ${ff.code})'}'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 10, runSpacing: 10, children: [
              for (final r in ff.rows)
                Container(
                  width: 230,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0xFF15171C), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF262A31))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.name, style: const TextStyle(fontSize: 12, color: Colors.white60), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('${r.value} ${r.unit}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ]),
                ),
            ]),
          ),
          const _Hint('ดูว่าไฟขึ้นตอนขับแบบไหน เช่น รอบสูง/ต่ำ เครื่องร้อน/เย็น ส่วนผสมหนา/บาง (fuel trim บวก = กล่องเติมน้ำมันเพิ่มเพราะบาง)'),
        ] else if (_ffTried && codes != null && codes.isNotEmpty)
          const _Hint('รถคันนี้ไม่มี freeze frame ให้อ่าน (หรือถูกลบไปแล้ว)'),
        const _Hint('คำอธิบายเป็นสาเหตุที่พบบ่อย ไม่ใช่คำวินิจฉัย — ควรตรวจซ้ำก่อนเปลี่ยนอะไหล่ · ปุ่มแว่นขยาย = ค้นรหัสนี้พร้อมรุ่นรถในเว็บ'),
      ],
    );
  }
}

// ======================================================================
//  เปิดแอปอัตโนมัติ
// ======================================================================
Future<BtDevice?> pickBondedDevice(BuildContext context, String title) async {
  final list = await BtTransport.bonded();
  if (!context.mounted) return null;
  final r = await showDialog<Object>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(title),
      children: [
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('ไม่พบอุปกรณ์ที่จับคู่ไว้'),
          ),
        for (final d in list)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, d),
            child: Text('${d.name}\n${d.address}'),
          ),
        const Divider(),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, 'scan'),
          child: const Row(children: [
            Icon(Icons.bluetooth_searching, size: 20),
            SizedBox(width: 10),
            Expanded(child: Text('ค้นหาอุปกรณ์ใกล้ ๆ (ยังไม่ได้จับคู่ก็เลือกได้)')),
          ]),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, 'mac'),
          child: const Row(children: [
            Icon(Icons.keyboard, size: 20),
            SizedBox(width: 10),
            Expanded(child: Text('ใส่ที่อยู่ (MAC) เอง — ดูได้จากหน้า Bluetooth ของวิทยุ')),
          ]),
        ),
      ],
    ),
  );
  if (r is BtDevice) return r;
  if (!context.mounted) return null;
  if (r == 'mac') return _enterMac(context);
  if (r != 'scan') return null;
  return _scanAndPick(context, title);
}

/// พิมพ์ MAC เอง (เช่น 78421C651B56 หรือ 78:42:1C:65:1B:56) → ต่อแบบไม่ต้องจับคู่
Future<BtDevice?> _enterMac(BuildContext context) async {
  final c = TextEditingController();
  final v = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('ที่อยู่ Bluetooth ของ Superlink'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('ตัวเลข 12 หลักต่อท้ายชื่อ DIDI-SL-... ในหน้า Bluetooth ของวิทยุ', style: TextStyle(fontSize: 13)),
        TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: '78421C651B56'),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('ตกลง')),
      ],
    ),
  );
  if (v == null) return null;
  final hex = v.toUpperCase().replaceAll(RegExp('[^0-9A-F]'), '');
  if (hex.length != 12) {
    if (context.mounted) _snack(context, 'ที่อยู่ต้องมี 12 หลัก (0-9, A-F)');
    return null;
  }
  final mac = [for (int i = 0; i < 12; i += 2) hex.substring(i, i + 2)].join(':');
  return BtDevice('DIDI-SL-${hex.substring(8)}', mac);
}

/// ค้นหา → เลือก → แอปจับคู่ให้เอง (PIN 1234) · จับคู่ไม่ผ่านก็ยังเลือกได้ (Superlink ต่อแบบไม่จับคู่ได้)
Future<BtDevice?> _scanAndPick(BuildContext context, String title) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => const AlertDialog(
      content: Row(children: [
        SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)),
        SizedBox(width: 16),
        Expanded(child: Text('กำลังค้นหา Bluetooth ใกล้ ๆ (~12 วิ)...')),
      ]),
    ),
  );
  List<BtDevice> found = const [];
  try {
    found = await BtTransport.scan();
  } catch (_) {}
  if (!context.mounted) return null;
  Navigator.of(context).pop();
  // ชื่อ DIDI-SL ขึ้นก่อน
  found = [...found]..sort((a, b) => (b.name.startsWith('DIDI') ? 1 : 0) - (a.name.startsWith('DIDI') ? 1 : 0));
  final d = await showDialog<BtDevice>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(title),
      children: [
        if (found.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('ไม่เจออุปกรณ์ — เช็กว่า Superlink เสียบไฟอยู่ แล้วลองใหม่'),
          ),
        for (final x in found)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, x),
            child: Text('${x.name}\n${x.address}'),
          ),
      ],
    ),
  );
  if (d == null || !context.mounted) return d;
  final res = await BtTransport.bond(d.address);
  if (context.mounted) {
    _snack(context, res == 'ok' ? 'จับคู่ ${d.name} แล้ว' : 'จับคู่ไม่ผ่าน ($res) — แอปจะลองต่อแบบไม่จับคู่');
  }
  return d;
}

class AutoStartTab extends StatefulWidget {
  const AutoStartTab({super.key, required this.settings});
  final AppSettings settings;
  @override
  State<AutoStartTab> createState() => _AutoStartTabState();
}

class _AutoStartTabState extends State<AutoStartTab>
    with WidgetsBindingObserver {
  bool? _overlay;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
    _bleCheck();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // กลับมาจากหน้าตั้งค่าของ Android → เช็กสิทธิ์ใหม่
    if (state == AppLifecycleState.resumed) {
      _check();
      Native.syncAutoStart().then((_) => _bleCheck());   // เพิ่งอนุญาตสิทธิ์ในหน้าตั้งค่า Android → เริ่มสแกนใหม่
    }
  }

  Map<String, dynamic> _ble = const {};
  Future<void> _bleCheck() async {
    final r = await Native.bleAutoStatus();
    if (mounted) setState(() => _ble = r);
  }

  String _bleText(AppSettings s) {
    final b = _ble;
    if (b.isEmpty) return 'รถติด → Superlink ตื่น → แอปเด้งขึ้นเอง (ใช้ได้ทั้งตัว C3 และ 30 ขา)';
    if (b['supported'] == false) return 'จอนี้ไม่รองรับสแกน BLE เบื้องหลัง (ต้อง Android 8+ ที่มี BLE)';
    final miss = '${b['missing'] ?? ''}';
    if (s.autoBle && miss.isNotEmpty) {
      return miss.contains('BACKGROUND')
          ? 'ต้องอนุญาตตำแหน่งแบบ "ตลอดเวลา" (Android 10-11 สแกน BLE ตอนแอปปิดอยู่) — กดสวิตช์อีกครั้ง'
          : 'ยังไม่ได้อนุญาตสิทธิ์สแกน Bluetooth — กดสวิตช์อีกครั้ง';
    }
    if (s.autoBle && b['btOn'] == false) return 'Bluetooth ปิดอยู่ — เปิด Bluetooth แล้วจะเริ่มสแกนเอง';
    if (s.autoBle && b['armed'] != true) return 'เริ่มสแกนไม่สำเร็จ (รหัส ${b['err']}) — ลองปิด-เปิดสวิตช์';
    final seen = (b['seen'] as num?)?.toInt() ?? -1;
    final who = s.c3PairName.isNotEmpty ? s.c3PairName : 'Superlink ตัวไหนก็ได้ (ยังไม่จับคู่)';
    final last = seen < 0 ? 'ยังไม่เคยเจอ' : (seen < 120 ? 'เจอล่าสุด $seen วิที่แล้ว' : 'เจอล่าสุด ${seen ~/ 60} นาทีที่แล้ว');
    final run = (b['run'] as num?)?.toInt() ?? -1;
    final eng = run == 1 ? ' · เครื่องติด' : run == 0 ? ' · เครื่องดับ' : '';
    final why = '${b['why'] ?? ''}';
    final wa = (b['whyAgo'] as num?)?.toInt() ?? -1;
    final whyT = why.isEmpty || wa < 0 ? '' : '\nล่าสุด (${wa < 120 ? '$wa วิ' : wa < 7200 ? '${wa ~/ 60} นาที' : '${wa ~/ 3600} ชม.'}ที่แล้ว): $why';
    final svc = b['svc'] == true
        ? (b['fgOn'] == true ? '\nสแกนเบื้องหลัง: ทำงาน (เจอ ${b['fgHits']} ครั้ง)' : '\nสแกนเบื้องหลัง: ไม่ทำงาน (รหัส ${b['fgErr']})')
        : '\nสแกนเบื้องหลัง: service ไม่ทำงาน';
    return s.autoBle ? 'สแกนอยู่ · $who · $last$eng$whyT$svc' : 'รถติด → Superlink ตื่น → แอปเด้งขึ้นเอง (ใช้ได้ทั้งตัว C3 และ 30 ขา)';
  }

  Future<void> _check() async {
    final ok = await Native.canOverlay();
    if (mounted) setState(() => _overlay = ok);
  }

  bool get _anyOn =>
      widget.settings.autoBoot ||
      widget.settings.autoWake ||
      widget.settings.autoPower ||
      widget.settings.autoBle ||
      widget.settings.autoBt;

  Future<void> _toggle(void Function() apply, bool turningOn) async {
    apply();
    await Native.syncAutoStart();
    if (turningOn && _overlay == false && mounted) {
      _snack(context, 'อย่าลืมกด "อนุญาต" สิทธิ์แสดงทับแอปอื่น ด้านบน');
    }
  }

  Future<void> _pickCarBt() async {
    try {
      final d = await pickBondedDevice(context, 'เลือก Bluetooth ของรถ');
      if (d != null) widget.settings.setAutoBtDevice(d.name, d.address);
    } catch (e) {
      if (mounted) _snack(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) => _FoldList(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            leading: Icon(
              _overlay == true ? Icons.check_circle : Icons.error_outline,
              color: _overlay == true ? kGreen : kAmber,
            ),
            title: const Text('สิทธิ์ "แสดงทับแอปอื่น"'),
            subtitle: Text(_overlay == true
                ? 'อนุญาตแล้ว — แอปเปิดตัวเองได้'
                : 'จำเป็น: Android ไม่ยอมให้แอปเปิดตัวเองจากเบื้องหลังถ้าไม่มีสิทธิ์นี้'),
            trailing: _overlay == true
                ? null
                : FilledButton(
                    onPressed: Native.requestOverlay,
                    child: const Text('อนุญาต')),
          ),
          const _Header('เปิดแอปเองเมื่อ'),
          SwitchListTile(
            dense: true,
            title: const Text('เปิดมือถือ (บูตเครื่องเสร็จ)'),
            subtitle: const Text('เหมาะกับมือถือ/แท็บเล็ตที่ติดในรถถาวร และติดเครื่องพร้อมรถ'),
            value: s.autoBoot,
            onChanged: (v) => _toggle(() => s.autoBoot = v, v),
          ),
          SwitchListTile(
            dense: true,
            title: const Text('จอรถตื่น / ติดเครื่อง (จอแอนดรอยด์ติดรถ)  ★ แนะนำ'),
            subtitle: const Text('จอติดรถส่วนใหญ่ไม่ได้ปิดเครื่องจริง แค่หลับ — แอปจะเด้งขึ้นเมื่อจอตื่น/ได้สัญญาณ ACC ON (รอ 2-8 วินาที)'),
            value: s.autoWake,
            onChanged: (v) async {
              if (v) await Native.requestNotif();
              await _toggle(() => s.autoWake = v, v);
            },
          ),
          SwitchListTile(
            dense: true,
            title: const Text('เริ่มชาร์จไฟ (บิดกุญแจแล้วที่ชาร์จในรถจ่ายไฟ)'),
            subtitle: const Text('จะมีแจ้งเตือนเล็ก ๆ ค้างไว้ เพราะ Android ต้องให้แอปเฝ้ารอสัญญาณชาร์จ'),
            value: s.autoPower,
            onChanged: (v) async {
              if (v) await Native.requestNotif();
              await _toggle(() => s.autoPower = v, v);
            },
          ),
          SwitchListTile(
            dense: true,
            title: const Text('เจอ Superlink (BLE) — รถติดแล้วเด้งเข้าแอป'),
            subtitle: Text(_bleText(s)),
            value: s.autoBle,
            onChanged: (v) async {
              if (v) {
                await Native.requestNotif();
                await Native.bleAutoPerm();
              }
              await _toggle(() => s.autoBle = v, v);
              await Future<void>.delayed(const Duration(milliseconds: 600));
              await _bleCheck();
            },
          ),
          if (s.autoBle && '${_ble['log'] ?? ''}'.isNotEmpty)
            ExpansionTile(
              dense: true,
              initiallyExpanded: true,
              tilePadding: const EdgeInsets.symmetric(horizontal: 16),
              title: const Text('บันทึกเหตุการณ์ Superlink / หน้าจอ (ล่าสุดอยู่บน · แตะเพื่อพับ)', style: TextStyle(fontSize: 13)),
              trailing: IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _bleCheck),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('${_ble['log']}', style: const TextStyle(fontSize: 12, height: 1.35, color: Colors.white70)),
                  ),
                ),
              ],
            ),
          SwitchListTile(
            dense: true,
            title: const Text('มือถือต่อ Bluetooth กับรถ'),
            subtitle: Text(s.autoBtAddress.isEmpty
                ? 'เลือกเครื่องเสียง/ระบบ Bluetooth ของรถก่อน (ไม่ใช่ Vgate)'
                : 'อุปกรณ์: ${s.autoBtName}'),
            value: s.autoBt && s.autoBtAddress.isNotEmpty,
            onChanged: s.autoBtAddress.isEmpty
                ? null
                : (v) => _toggle(() => s.autoBt = v, v),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _pickCarBt,
                icon: const Icon(Icons.bluetooth),
                label: Text(s.autoBtAddress.isEmpty
                    ? 'เลือก Bluetooth ของรถ'
                    : 'เปลี่ยนอุปกรณ์'),
              ),
            ),
          ),
          const _Header('ตอนแอปเปิดขึ้นมา'),
          SwitchListTile(
            dense: true,
            title: const Text('แสดงบนหน้าล็อกได้เลย ไม่ต้องปลดล็อก'),
            subtitle: const Text('ปิดแอป/กดย้อนกลับแล้วจะกลับไปที่หน้าล็อกตามปกติ'),
            value: s.showOnLock,
            onChanged: (v) => _toggle(() => s.showOnLock = v, false),
          ),
          if (_anyOn) ...[
            const _Header('ถ้าแอปไม่เด้งขึ้นมาเอง'),
            ListTile(
              dense: true,
              leading: const Icon(Icons.battery_saver),
              title: const Text('ปิดการประหยัดแบตเตอรี่ให้แอปนี้'),
              subtitle: const Text(
                  'Xiaomi/Oppo/Vivo/Realme: เปิด "เริ่มอัตโนมัติ (Autostart)" ให้ Didissnap ในตั้งค่ามือถือด้วย'),
              trailing: OutlinedButton(
                  onPressed: Native.batterySettings,
                  child: const Text('เปิดตั้งค่า')),
            ),
          ],
        ],
      ),
    );
  }
}

// ======================================================================
//  ตั้งค่าจอ ESP32 (DidissnapConfig.h) ผ่าน WiFi
// ======================================================================
class Esp32Tab extends StatefulWidget {
  const Esp32Tab({super.key, required this.settings, required this.hub});
  final AppSettings settings;
  final DataHub hub;
  @override
  State<Esp32Tab> createState() => _Esp32TabState();
}

class _Esp32TabState extends State<Esp32Tab> {
  Map<String, dynamic>? _cfg;
  List<String> _pages = const [];
  List<String> _slots = const []; // ค่าที่เลือกโชว์ในช่องล่างหน้า 13 ได้ (บอร์ดรุ่นใหม่เท่านั้น)
  bool _busy = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    widget.hub.addListener(_onHub);
    _load();
  }

  @override
  void dispose() {
    widget.hub.removeListener(_onHub);
    super.dispose();
  }

  void _onHub() {
    // เพิ่งต่อ ESP32 ติด → โหลดค่าตั้ง
    if (_cfg == null && !_busy && widget.hub.state == LinkState.connected) _load();
    if (mounted) setState(() {});
  }

  void _take(Map<String, dynamic> j) {
    final c = j['cfg'];
    if (c is Map) _cfg = Map<String, dynamic>.from(c);
    final p = j['pages'];
    if (p is List) _pages = p.map((e) => e.toString()).toList();
    final sl = j['slots'];
    if (sl is List) _slots = sl.map((e) => e.toString()).toList();
  }

  Widget _slotRow(String title, String key, int def) {
    final v = _i(key, def).clamp(0, _slots.length - 1);
    return ListTile(
      dense: true,
      title: Text(title),
      trailing: DropdownButton<int>(
        value: v,
        items: [for (var i = 0; i < _slots.length; i++) DropdownMenuItem(value: i, child: Text(_slots[i]))],
        onChanged: (n) {
          if (n == null) return;
          _set(key, n);
        },
      ),
    );
  }

  Future<void> _run(Future<Map<String, dynamic>?> Function() f, [String? ok]) async {
    final esp = widget.hub.esp32;
    if (esp == null) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final j = await f();
      if (j != null) _take(j);
      if (ok != null && mounted) _snack(context, ok);
    } catch (e) {
      _err = errText(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    final esp = widget.hub.esp32;
    if (esp == null || widget.hub.state != LinkState.connected) return;
    await _run(() => esp.getConfig());
  }

  Future<void> _set(String key, num v) async {
    final esp = widget.hub.esp32;
    if (esp == null) return;
    setState(() => _cfg?[key] = v); // แสดงทันที แล้วค่อยรอบอร์ดยืนยัน
    await _run(() => esp.setConfig({key: v}));
  }

  int _i(String k, int d) => (_cfg?[k] as num?)?.toInt() ?? d;
  double _d(String k, double d) => (_cfg?[k] as num?)?.toDouble() ?? d;

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final hub = widget.hub;
    if (s.source != SourceType.esp32) {
      return _FoldList(padding: const EdgeInsets.all(16), children: [
        const Text('ตั้งค่าจอ ESP32 และส่งรูปเข้าจอได้เมื่อใช้แหล่งข้อมูล "ESP32-Superlink WiFi"',
            style: TextStyle(fontSize: 15)),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => s.source = SourceType.esp32,
          child: const Text('เปลี่ยนเป็นโหมด ESP32'),
        ),
        const SizedBox(height: 12),
        const _Hint('ให้มือถือต่อ WiFi "Didissnap" (รหัส 12345678) ของบอร์ดก่อน'),
      ]);
    }
    final connected = hub.state == LinkState.connected;
    final cfg = _cfg;
    final page = _i('page', 0);
    return _FoldList(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        ListTile(
          leading: Icon(Icons.circle, size: 14, color: connected ? kGreen : kAmber),
          title: Text(connected ? 'ต่อบอร์ด ESP32 แล้ว' : 'ยังไม่ได้ต่อบอร์ด ESP32'),
          subtitle: Text('ตั้งในเบราว์เซอร์ก็ได้: http://${s.espHost}'),
          trailing: FilledButton.tonal(
              onPressed: _busy || !connected ? null : _load, child: const Text('โหลดค่า')),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_err != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(_err!, style: const TextStyle(color: kRed)),
          ),
        if (cfg == null && connected && !_busy)
          const _Hint('บอร์ดยังไม่ตอบค่าตั้ง — บอร์ดต้องใช้โค้ดที่มี DidissnapConfig.h'),
        if (cfg != null) ...[
          const _Header('หน้าจอ'),
          ListTile(
            dense: true,
            title: const Text('หน้าที่แสดงบนจอ ESP32'),
            trailing: DropdownButton<int>(
              value: page.clamp(0, _pages.isEmpty ? 0 : _pages.length - 1),
              items: [
                for (var i = 0; i < (_pages.isEmpty ? 1 : _pages.length); i++)
                  DropdownMenuItem(
                      value: i,
                      child: Text('${i + 1}. ${_pages.isEmpty ? '' : _pages[i]}')),
              ],
              onChanged: (v) {
                final esp = hub.esp32;
                if (v == null || esp == null) return;
                setState(() => _cfg?['page'] = v);
                _run(() => esp.setPage(v));
              },
            ),
          ),
          if ((_cfg?.containsKey('pgMask') ?? false) && _pages.isNotEmpty)
            ExpansionTile(
              title: const Text('เปิด/ปิดหน้า (ปิด = กดปุ่มข้ามไป)'),
              subtitle: Text('ใช้อยู่ ${[for (var i = 0; i < _pages.length; i++) if ((_i('pgMask', 0xFFFF) >> i) & 1 == 1) i].length} จาก ${_pages.length} หน้า'),
              children: [
                for (var i = 0; i < _pages.length; i++)
                  CheckboxListTile(
                    dense: true,
                    title: Text('${i + 1}. ${_pages[i]}'),
                    value: (_i('pgMask', 0xFFFF) >> i) & 1 == 1,
                    onChanged: (v) {
                      final m0 = _i('pgMask', 0xFFFF);
                      final m = v == true ? (m0 | (1 << i)) : (m0 & ~(1 << i));
                      if (m == 0) return; // ต้องเหลืออย่างน้อย 1 หน้า
                      _set('pgMask', m);
                    },
                  ),
              ],
            ),
          _StepRow('สลับหน้าเองทุก (0 = ปิด)', _i('autoCycle', 0), 0, 120, 5,
              (v) => _set('autoCycle', v),
              unit: ' วิ'),
          ListTile(
            dense: true,
            title: Text('ความสว่าง ${_i('bri', 80)}%'),
            subtitle: Slider(
              value: _i('bri', 80).toDouble(),
              min: 10,
              max: 100,
              divisions: 9,
              onChanged: (v) => setState(() => _cfg?['bri'] = v.round()),
              onChangeEnd: (v) => _set('bri', v.round()),
            ),
          ),
          SwitchListTile(
            dense: true,
            title: const Text('ปรับความสว่างตามแสงอัตโนมัติ'),
            value: _i('briAuto', 0) != 0,
            onChanged: (v) => _set('briAuto', v ? 1 : 0),
          ),
          SwitchListTile(
            dense: true,
            title: const Text('กลับจอ 180°'),
            value: _i('flip', 0) != 0,
            onChanged: (v) => _set('flip', v ? 1 : 0),
          ),
          if (_cfg?.containsKey('needle') ?? false)
            ListTile(
              dense: true,
              title: const Text('แบบเข็ม (หน้า 5 และ 8)'),
              trailing: DropdownButton<int>(
                value: _i('needle', 0).clamp(0, 5),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('1 CLASSIC')),
                  DropdownMenuItem(value: 1, child: Text('2 TAPER')),
                  DropdownMenuItem(value: 2, child: Text('3 GLOW')),
                  DropdownMenuItem(value: 3, child: Text('4 SPORT')),
                  DropdownMenuItem(value: 4, child: Text('5 ARROW')),
                  DropdownMenuItem(value: 5, child: Text('6 BLADE 3D')),
                ],
                onChanged: (n) {
                  if (n != null) _set('needle', n);
                },
              ),
            ),
          if (_cfg?.containsKey('anim') ?? false)
            SwitchListTile(
              dense: true,
              title: const Text('อนิเมชันเกจ'),
              subtitle: const Text('กวาดเข็มตอนเปิด · เข็มสปริง · ค้างค่าสูงสุด · สีตามรอบ · ไฟ shift'),
              value: _i('anim', 1) != 0,
              onChanged: (v) => _set('anim', v ? 1 : 0),
            ),
          if (_cfg?.containsKey('p13spd') ?? false)
            SwitchListTile(
              dense: true,
              title: const Text('หน้า 13 โชว์ความเร็ว (มุมขวาบน)'),
              value: _i('p13spd', 1) != 0,
              onChanged: (v) => _set('p13spd', v ? 1 : 0),
            ),
          if (_slots.isNotEmpty) ...[
            _slotRow('หน้า 13 แถวล่าง ช่อง 1', 'p13a', 0),
            _slotRow('หน้า 13 แถวล่าง ช่อง 2', 'p13b', 1),
            _slotRow('หน้า 13 แถวล่าง ช่อง 3', 'p13c', 2),
            _slotRow('หน้า 13 แถวล่าง ช่อง 4', 'p13d', 3),
          ],
          if (_cfg?.containsKey('picLay') ?? false)
            for (final n in [14, 15, 16])
              ListTile(
                dense: true,
                title: Text('หน้า $n แบบ'),
                trailing: DropdownButton<int>(
                  value: (_i('picLay', 0) >> (n - 14)) & 1,
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('แบบเดิม (แถบบน)')),
                    DropdownMenuItem(value: 1, child: Text('แบบหน้า 13')),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    final b = 1 << (n - 14), m = _i('picLay', 0);
                    _set('picLay', v == 1 ? (m | b) : (m & ~b));
                  },
                ),
              ),
          const _Header('รอบ / ความร้อน'),
          _StepRow('Redline', _i('maxRpm', 7500), 2000, 12000, 250,
              (v) => _set('maxRpm', v),
              unit: ' rpm'),
          _StepRow('เตือนน้ำที่', _i('tempAlert', 100), 70, 130, 1,
              (v) => _set('tempAlert', v),
              unit: ' °C'),
          if (_cfg?.containsKey('spdG') ?? false) ...[
            const _Header('ปรับค่าให้ตรง (Superlink WiFi)'),
            const _Hint('ค่าที่โชว์ = ค่าจากรถ × เกน% + บวก/ลบ · ปรับแล้วจอ CYD ตรงตามด้วย'),
            _StepRow('ความเร็ว เกน', _i('spdG', 100), 80, 130, 1, (v) => _set('spdG', v), unit: ' %'),
            _StepRow('รอบ เกน', _i('rpmG', 100), 80, 120, 1, (v) => _set('rpmG', v), unit: ' %'),
            _StepRow('AFR เกน', _i('afrG', 100), 80, 120, 1, (v) => _set('afrG', v), unit: ' %'),
            _StepRow('น้ำ บวก/ลบ', _i('ectO', 0), -15, 15, 1, (v) => _set('ectO', v),
                fmt: (v) => '${v > 0 ? '+' : ''}$v °C'),
            _StepRow('อากาศเข้า บวก/ลบ', _i('iatO', 0), -15, 15, 1, (v) => _set('iatO', v),
                fmt: (v) => '${v > 0 ? '+' : ''}$v °C'),
            _StepRow('แบต บวก/ลบ', _i('vOfs', 0), -20, 20, 1, (v) => _set('vOfs', v),
                fmt: (v) => '${v > 0 ? '+' : ''}${(v / 10).toStringAsFixed(1)} V'),
            _StepRow('TPS จุด 0% (ค่าดิบ)', _i('tps0', 0), 0, 60, 1, (v) => _set('tps0', v), unit: ' %'),
            _StepRow('TPS จุด 100% (ค่าดิบ)', _i('tps1', 100), 30, 100, 1, (v) => _set('tps1', v), unit: ' %'),
            if (_cfg?.containsKey('tpsRaw') ?? false)
              _Hint('TPS ดิบตอนกดอ่าน: ${_d('tpsRaw', 0).toStringAsFixed(1)} % (กด "โหลดค่า" เพื่ออ่านใหม่)'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton(onPressed: () => _set('tpsSet', 0), child: const Text('ตั้ง TPS ตอนนี้ = 0%')),
                OutlinedButton(onPressed: () => _set('tpsSet', 1), child: const Text('ตั้ง TPS ตอนนี้ = 100%')),
                TextButton(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('คืนค่าปรับทั้งหมด?'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
                          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('คืนค่า')),
                        ],
                      ),
                    );
                    if (ok == true) _set('calReset', 1);
                  },
                  child: const Text('คืนค่าเดิม'),
                ),
              ]),
            ),
            const _Hint('ตั้ง TPS 0%: ปล่อยคันเร่ง บิดกุญแจ ON · ตั้ง 100%: ดับเครื่อง บิดกุญแจ ON แล้วกดคันเร่งสุด'),
          ],
          const _Header('เกียร์ (rpm ต่อ 1 km/h)'),
          _StepRow('จำนวนเกียร์', _i('gearCount', 6), 3, 6, 1, (v) => _set('gearCount', v)),
          for (var g = 0; g < _i('gearCount', 6); g++)
            ListTile(
              dense: true,
              title: Text('เกียร์ ${g + 1}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: () => _set('g$g', double.parse((_d('g$g', 50) - 0.5).toStringAsFixed(1)))),
                SizedBox(
                    width: 64,
                    child: Text(_d('g$g', 50).toStringAsFixed(1),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () => _set('g$g', double.parse((_d('g$g', 50) + 0.5).toStringAsFixed(1)))),
              ]),
            ),
          Esp32PicsSection(host: s.espHost, redline: _i('maxRpm', 7500)),
          const Screen7bPicsSection(),
          const _Header('รีเซ็ต'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, children: [
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          await hub.esp32?.resetPeaks();
                          return null;
                        }, 'ล้างค่าสูงสุดบนจอ ESP32 แล้ว'),
                child: const Text('ล้างค่าสูงสุด'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          await hub.esp32?.resetTrip();
                          return null;
                        }, 'รีเซ็ตทริปบนจอ ESP32 แล้ว'),
                child: const Text('รีเซ็ตทริป'),
              ),
            ]),
          ),
          const _Hint('อ่าน/ลบ DTC ของรถผ่านบอร์ดได้ที่แท็บ DTC'),
        ],
      ],
    );
  }
}


/// อุณหภูมิน้ำมันเกียร์ CVT (ทดลอง): PID เฉพาะยี่ห้อ ตั้ง header/คำสั่ง/ไบต์/สูตรเองได้ + ดูคำตอบดิบสด ๆ
/// ค่า CVT TEMP สำเร็จรูป (ใส่เฉพาะที่ยืนยันกับรถจริงแล้ว)
class CvtPreset {
  const CvtPreset(this.name, this.hdr, this.req, this.byte, this.fml);
  final String name, hdr, req;
  final int byte, fml;
  Map<String, dynamic> toJson() => {'n': name, 'h': hdr, 'r': req, 'b': byte, 'f': fml};
  static CvtPreset? fromJson(Object? j) {
    if (j is! Map) return null;
    final r = CustomPid.cleanHex('${j['r'] ?? ''}');
    if (r.length < 4) return null;
    return CvtPreset('${j['n'] ?? 'CVT'}', CustomPid.cleanHex('${j['h'] ?? '7E1'}'), r,
        ((j['b'] as num?) ?? 0).toInt(), ((j['f'] as num?) ?? 0).toInt());
  }

  /// รหัสแชร์ (ส่งให้เพื่อนรุ่นเดียวกันวางได้เลย)
  String get code => 'DCVT1:${base64Url.encode(utf8.encode(jsonEncode(toJson())))}';
  static CvtPreset? fromCode(String c) {
    final m = RegExp(r'DCVT1:([A-Za-z0-9_=-]+)').firstMatch(c.trim());
    if (m == null) return null;
    try {
      return fromJson(jsonDecode(utf8.decode(base64Url.decode(m[1]!))));
    } catch (_) {
      return null;
    }
  }
}

/// ค่า Honda จากฐานข้อมูล OBDb (github.com/OBDb) + Torque — กล่องเกียร์ 0x1D / 0x1E (GK CVT รวมอยู่ในกล่องเครื่อง 0x0E) โหมด 22
/// ยังไม่ได้ยืนยันกับรถทุกรุ่น: ใช้ปุ่ม "ลองค่าที่รู้จัก" ในหน้าค้นหาเพื่อดูว่าคันนี้ตอบตัวไหน
const List<CvtPreset> kCvtPresets = [
  // ปีในวงเล็บ = มีรถจริงตอบในชุดทดสอบของ OBDb (ดูรายละเอียด + ตัวอย่างใน "พรีเซ็ตรถ Honda (OBDb)")
  CvtPreset('Honda CVT · 0E 2301 (Jazz / Fit GK CVT 2018–2019 · มีคำตอบจากรถจริง)', '18DA0EF1', '222301', 26, 0),
  CvtPreset('Honda CVT · 1E 2301 (Civic 2016–2026 FC/FK/FE · OBDb ยืนยัน)', '18DA1EF1', '222301', 26, 0),
  CvtPreset('Honda · 1D 2201 (Civic FD 08–11, Accord, CR-V, Jazz GE 2013 · OBDb ยืนยัน)', '18DA1DF1', '222201', 26, 0),
  CvtPreset('Honda · 1E 2201 (Accord 2018 · OBDb ยืนยัน)', '18DA1EF1', '222201', 26, 0),
  CvtPreset('Honda · 1E 3083 (Odyssey / Pilot · OBDb ยืนยัน)', '18DA1EF1', '223083', 14, 0),
  // จากรายการ X-Gauge ของ ScanGauge (หมวด Honda-Acura CANLF)
  CvtPreset('Honda CVT · EF A220 (ScanGauge)', '18DAEFF1', '22A220', 26, 0),
  CvtPreset('Honda เกียร์ออโต้ · EF 8220 (ScanGauge)', '18DAEFF1', '228220', 26, 0),
  CvtPreset('Honda เกียร์ออโต้ · EF 9023 (ScanGauge)', '18DAEFF1', '229023', 14, 0),
];

const List<String> kCvtFormulas = [
  'A - 40',
  'A',
  '(A*256+B)/10 - 40',
  '((A*256+B) - 2731)/10',
  'A - 50',
  'A*9/5-58 (°F) -> °C',
];

/// หน้า Custom PID + CVT TEMP (เมนู Custom PID)
class CustomPidTab extends StatelessWidget {
  const CustomPidTab({super.key, required this.settings, required this.hub});
  final AppSettings settings;
  final DataHub hub;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _CustomPidSection(s: settings, hub: hub),
            if (!kLivelog && !kToyota) _CvtTempSection(s: settings, hub: hub), // Didislivelog: ไม่มี CVT TEMP
            if (!kToyota) const ObdbCreditLine(),   // เครดิตข้อมูลพรีเซ็ตรถ Honda (CC BY-SA 4.0)
          ],
        ),
      );
}

class _CvtTempSection extends StatefulWidget {
  const _CvtTempSection({required this.s, required this.hub});
  final AppSettings s;
  final DataHub hub;
  @override
  State<_CvtTempSection> createState() => _CvtTempSectionState();
}

class _CvtTempSectionState extends State<_CvtTempSection> {
  Timer? _t;
  int _gen = 0;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 700), (_) {
      if (mounted && widget.s.cvtTempOn) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  List<CvtPreset> get _mine {
    try {
      return [for (final j in jsonDecode(widget.s.cvtMine) as List) CvtPreset.fromJson(j)].whereType<CvtPreset>().toList();
    } catch (_) {
      return [];
    }
  }

  void _setMine(List<CvtPreset> l) => widget.s.cvtMine = jsonEncode([for (final p in l) p.toJson()]);

  CvtPreset _current(String name) {
    final s = widget.s;
    return CvtPreset(name, s.cvtHdr, s.cvtReq, s.cvtByte, s.cvtFml);
  }

  void _apply(CvtPreset p) {
    final s = widget.s;
    s.cvtHdr = p.hdr;
    s.cvtReq = p.req;
    s.cvtByte = p.byte;
    s.cvtFml = p.fml.clamp(0, kCvtFormulas.length - 1);
    s.cvtTempOn = true;
    setState(() => _gen++);
    _snack(context, 'ใช้ค่า "${p.name}" แล้ว');
  }

  Future<void> _pickPreset() async {
    final mine = _mine;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final m = _mine;
        return SimpleDialog(title: const Text('ค่า CVT TEMP สำเร็จรูป'), children: [
          if (kCvtPresets.isEmpty && mine.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text('ยังไม่มี — ใช้ปุ่ม "ค้นหาค่า CVT อัตโนมัติ" หาค่าของรถคันนี้ แล้วกด "บันทึกค่านี้"\n'
                  'หรือ "วางรหัส" ที่เพื่อนรุ่นเดียวกันแชร์มา\n'
                  '(ค่าที่ยืนยันกับรถจริงแล้ว ส่งมาให้ใส่เป็นค่าสำเร็จรูปในแอปได้)'),
            ),
          if (kCvtPresets.isNotEmpty) const Padding(padding: EdgeInsets.fromLTRB(24, 4, 24, 0), child: Text('ในแอป')),
          for (final p in kCvtPresets)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(c);
                _apply(p);
              },
              child: ListTile(dense: true, title: Text(p.name), subtitle: Text('${p.hdr} · ${p.req} · ไบต์ ${p.byte}')),
            ),
          if (m.isNotEmpty) const Padding(padding: EdgeInsets.fromLTRB(24, 4, 24, 0), child: Text('ที่บันทึกไว้เอง')),
          for (var i = 0; i < m.length; i++)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(c);
                _apply(m[i]);
              },
              child: ListTile(
                dense: true,
                title: Text(m[i].name),
                subtitle: Text('${m[i].hdr} · ${m[i].req} · ไบต์ ${m[i].byte}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    _setMine([...m]..removeAt(i));
                    set(() {});
                  },
                ),
              ),
            ),
        ]);
      }),
    );
  }

  Future<void> _saveMine() async {
    final s = widget.s;
    final c = TextEditingController(text: s.profiles[s.profCur]);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ตั้งชื่อ (รุ่นรถ)'),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: tr('เช่น Jazz GK 2017'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('บันทึก')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    _setMine([..._mine.where((p) => p.name != name), _current(name)]);
    if (mounted) _snack(context, 'บันทึก "$name" แล้ว');
  }

  Future<void> _share() async {
    final code = _current(widget.s.profiles[widget.s.profCur]).code;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('รหัสแชร์ค่า CVT (คัดลอกแล้ว)'),
        content: SelectableText(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('ปิด'))],
      ),
    );
  }

  Future<void> _paste() async {
    final clip = (await Clipboard.getData('text/plain'))?.text ?? '';
    final c = TextEditingController(text: clip.contains('DCVT1:') ? clip.trim() : '');
    if (!mounted) return;
    final txt = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('วางรหัสแชร์ค่า CVT'),
        content: TextField(controller: c, maxLines: 3, decoration: const InputDecoration(hintText: 'DCVT1:...')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('ใช้ค่านี้')),
        ],
      ),
    );
    if (txt == null) return;
    final p = CvtPreset.fromCode(txt);
    if (p == null) {
      if (mounted) _snack(context, 'รหัสไม่ถูกต้อง');
      return;
    }
    _setMine([..._mine.where((x) => x.name != p.name), p]);
    _apply(p);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, d = widget.hub.data;
    final fresh = d.cvtTemp != null && mono().difference(d.cvtAt).inSeconds < 5;
    return _FoldList(scroll: false, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _Header('อุณหภูมิน้ำมันเกียร์ CVT (ทดลอง)'),
      SwitchListTile(
        dense: true,
        title: const Text('อ่าน CVT TEMP จากกล่องเกียร์'),
        subtitle: Text(!s.cvtTempOn
            ? 'ปิดอยู่'
            : fresh
                ? 'ตอนนี้ ${d.cvtTemp!.toStringAsFixed(0)} °C'
                : 'ยังไม่ได้ค่า'),
        value: s.cvtTempOn,
        onChanged: (v) => s.cvtTempOn = v,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            icon: const Icon(Icons.search),
            label: const Text('ค้นหาค่า CVT อัตโนมัติ (สแกนกล่องเกียร์)'),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => CvtScanPage(hub: widget.hub)))
                .then((_) {
              if (mounted) setState(() => _gen++); // โหลดช่อง header/คำสั่งใหม่ (ถ้าเลือกจากหน้าสแกน)
            }),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Wrap(spacing: 8, runSpacing: 6, children: [
          OutlinedButton.icon(icon: const Icon(Icons.list_alt), label: const Text('ค่าสำเร็จรูป'), onPressed: _pickPreset),
          OutlinedButton.icon(
              icon: const Icon(Icons.save_outlined),
              label: const Text('บันทึกค่านี้'),
              onPressed: s.cvtReq.length >= 4 ? _saveMine : null),
          OutlinedButton.icon(
              icon: const Icon(Icons.share),
              label: const Text('แชร์รหัส'),
              onPressed: s.cvtReq.length >= 4 ? _share : null),
          OutlinedButton.icon(icon: const Icon(Icons.content_paste), label: const Text('วางรหัส'), onPressed: _paste),
        ]),
      ),
      if (s.cvtTempOn) ...[
        Padding(
          key: ValueKey('cvt-$_gen-$gCvtExtGen'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(children: [
            SizedBox(
              width: 150,
              child: TextFormField(
                initialValue: s.cvtHdr,
                decoration: InputDecoration(
                    labelText: 'Header',
                    hintText: '7E1 / 18DA1EF1',
                    errorText: encodeHdr(s.cvtHdr) == null ? tr('ใช้ 3 หลัก หรือ 18DAxxF1') : null),
                textCapitalization: TextCapitalization.characters,
                onChanged: (v) => s.cvtHdr = v,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: TextFormField(
                initialValue: s.cvtReq,
                decoration: InputDecoration(labelText: tr('คำสั่ง (Mode 22 / 21)'), hintText: tr('เช่น 22xxxx หรือ 21xx')),
                textCapitalization: TextCapitalization.characters,
                onChanged: (v) => s.cvtReq = v,
              ),
            ),
          ]),
        ),
        _StepRow('ไบต์ A = ไบต์ที่ (หลัง echo คำสั่ง)', s.cvtByte, 0, 50, 1, (v) => s.cvtByte = v),
        ListTile(
          dense: true,
          title: const Text('สูตร'),
          trailing: DropdownButton<int>(
            value: s.cvtFml.clamp(0, kCvtFormulas.length - 1),
            items: [
              for (var i = 0; i < kCvtFormulas.length; i++)
                DropdownMenuItem(value: i, child: Text(kCvtFormulas[i])),
            ],
            onChanged: (v) => s.cvtFml = v ?? 0,
          ),
        ),
        ListTile(
          dense: true,
          title: const Text('คำตอบดิบล่าสุด'),
          subtitle: SelectableText(d.cvtRaw.isEmpty ? tr('(ยังไม่มี — ต่อ OBD ติดก่อน)') : d.cvtRaw,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
        ),
        const _Hint('ทดลอง: ใช้ได้เฉพาะรถ CAN (GE / GK / FC / FK ฯลฯ) — Honda รุ่นใหม่ กล่องเกียร์มักอยู่ที่ 18DA1EF1 (29 บิต ใช้ได้กับ Superlink)\n'
            'Honda ไม่เปิดเผย PID นี้ ต้องลองเอง: ถ้าคำตอบขึ้น 7F ... = กล่องไม่รองรับคำสั่งนั้น, NO DATA = ไม่มีใครตอบ\n'
            'ค่าที่ได้ส่งต่อให้จอ CYD ด้วย (เลือก CVT TEMP ในช่องขวาของหน้า GIF)'),
      ],
    ]);
  }
}


/// Custom PID 4 ช่อง (แบบ Torque): ตั้งชื่อ/คำสั่ง/สูตรเอง แล้วเลือกโชว์ในช่องขวาของหน้า GIF (ส่งให้จอ CYD ด้วย)
class _CustomPidSection extends StatefulWidget {
  const _CustomPidSection({required this.s, required this.hub});
  final AppSettings s;
  final DataHub hub;
  @override
  State<_CustomPidSection> createState() => _CustomPidSectionState();
}

class _CustomPidSectionState extends State<_CustomPidSection> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 700), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  String _now(int k) {
    final v = widget.hub.data.custNow(k);
    final c = widget.s.customPid(k);
    return v == null ? '--' : '${v.toStringAsFixed(c.dec.clamp(0, 2))} ${c.unit}';
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if ((kDesktop || kLivelog) && !kToyota) _hondaCard(s),   // คอม + Didislivelog (Didissnap มือถือยังไม่เปิด)
      _FoldList(scroll: false, children: [
      const _Header('Custom PID (ตั้งค่าเอง แบบ Torque)'),
      for (var k = 0; k < AppSettings.nCustom; k++)
        Builder(builder: (_) {
          final c = s.customPid(k);
          return ListTile(
            dense: true,
            leading: Icon(c.valid ? Icons.tune : Icons.add_circle_outline),
            title: Text(c.name.trim().isEmpty ? 'ช่อง ${k + 1}: ยังไม่ได้ตั้ง' : 'ช่อง ${k + 1}: ${c.label}'),
            subtitle: Text(c.cmd.isEmpty
                ? 'แตะเพื่อตั้งค่า'
                : '${c.hdr.isEmpty ? '7DF' : c.hdr} · ${c.cmd} · ${c.formula}${c.on ? '' : ' (ปิด)'}'),
            trailing: Text(c.valid ? _now(k) : '',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            onTap: () => _edit(k),
          );
        }),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.file_open_outlined),
            label: const Text('นำเข้าจากไฟล์ Torque (.csv)'),
            onPressed: _importTorque,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.air),
            label: const Text('เทอร์โบ / ไดเร็กอินเจ็กชัน (OBD มาตรฐาน)'),
            onPressed: _turboPids,
          ),
        ),
      ),
      const _Hint('ช่อง 1-4 โชว์ได้ในช่องขวาของหน้า GIF และส่งต่อให้จอ CYD ด้วย · ช่อง 5-12 ใช้ในหน้าปัด / Live data / กราฟ / log (Superlink ต้องอัปเดตเฟิร์มแวร์ 2026.12.25 ขึ้นไป)\n'
          'ตัวอย่าง: น้ำมันเครื่อง 015C สูตร A-40 · องศาไฟ 010E สูตร A/2-64 · แรงดันเซนเซอร์ A/F 0134 สูตร (C*256+D)/256-128\n'
          'ไฟล์ Torque: หาได้จากเว็บ/กลุ่มรถรุ่นนั้น (ค้น "torque pid csv" + รุ่นรถ) → เลือกค่าที่อยากได้ใส่ช่อง 1-12'),
      ]),
    ]);
  }

  // ---- PID มาตรฐาน SAE J1979 สำหรับเครื่องเทอร์โบ / ไดเร็กอินเจ็กชัน (เช่น Civic FC / FE 1.5T) ----

  Future<void> _turboPids() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return AlertDialog(
          title: const Text('เทอร์โบ / ไดเร็กอินเจ็กชัน'),
          content: SizedBox(
            width: 520,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('ค่า OBD มาตรฐาน (SAE J1979) ที่รถเทอร์โบรุ่นใหม่มักรองรับ เช่น Civic FC / FE 1.5T · ถ้ารถไม่รองรับจะขึ้น --\n'
                  'เช็คก่อนได้ที่ "PID ที่รถรองรับ" (หา 23 / 59 / 6F / 70 / 72)', style: TextStyle(fontSize: 12.5)),
              const SizedBox(height: 8),
              for (final (ti, t) in kStdTurbo.indexed)
                ListTile(
                  dense: true,
                  title: Text('${t.$1} — ${t.$2}'),
                  subtitle: Text('${t.$4} · ${t.$5} (${t.$6})'),
                  trailing: PopupMenuButton<int>(
                    constraints: const BoxConstraints(maxWidth: 520),
                    tooltip: tr('ใส่ช่อง'),
                    icon: const Icon(Icons.add_circle_outline),
                    itemBuilder: (_) => [
                      for (var k = 0; k < AppSettings.nCustom; k++)
                        PopupMenuItem(
                          value: k,
                          child: Text('ใส่ช่อง ${k + 1}${widget.s.customPid(k).valid ? ' (แทน ${widget.s.customPid(k).label})' : ''}'),
                        ),
                    ],
                    onSelected: (k) {
                      widget.s.setCustomPid(k, stdTurboPid(ti));
                      set(() {});
                      if (mounted) setState(() {});
                      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('ใส่ "${t.$1}" ในช่อง ${k + 1} แล้ว')));
                    },
                  ),
                ),
            ]),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด'))],
        );
      }),
    );
  }

  // ---- รุ่นรถ Honda: เลือกรุ่น + ค่าเฉพาะ Honda (สูงสุด 4) → ใส่ลง Custom PID 1-4 ----
  String _ecuMsg = '';
  bool _ecuBusy = false;

  /// หากล่องเครื่องเอง (ลอง 18DA10F1 / 11 / 0E)
  Future<void> _autoEcu(AppSettings s) async {
    setState(() {
      _ecuBusy = true;
      _ecuMsg = 'กำลังหากล่องเครื่อง...';
    });
    final a = await HondaLive.detectEcu(widget.hub.rawHdr);
    if (!mounted) return;
    setState(() {
      _ecuBusy = false;
      _ecuMsg = a == null
          ? (widget.hub.canRawHdr
              ? 'ไม่เจอ — เช็กว่าเครื่องติด / เป็นรถ CAN (Jazz GD เป็น K-Line ใช้ไม่ได้)'
              : 'ต้องต่อ Superlink ก่อน')
          : 'เจอกล่องเครื่องที่ 18DA${a}F1';
    });
  }

  Widget _hondaCard(AppSettings s) {
    final m = hondaModel(s.hondaModel);
    final addr = s.hondaAddr.isEmpty ? m.addr : s.hondaAddr;
    final sel = s.hondaParams;
    return _FoldList(scroll: false, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _Header('รถ Honda (ค่าที่ OBD ทั่วไปไม่มี)'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton.icon(
            icon: _ecuBusy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.radar),
            label: const Text('Auto scan หากล่องเครื่อง'),
            onPressed: _ecuBusy ? null : () => _autoEcu(s),
          ),
          Text('ECU', style: TextStyle(color: Ui.text3)),
          DropdownButton<String>(
            value: s.hondaAddr,
            items: [
              for (final a in HondaLive.ecuAddrs)
                DropdownMenuItem(value: a, child: Text('18DA${a}F1 (${HondaLive.ecuNote[a]})')),
              DropdownMenuItem(value: '', child: Text('Auto scan (${m.addr})')),
            ],
            onChanged: (v) => s.hondaAddr = v ?? '',
          ),
          if (_ecuMsg.isNotEmpty) Text(_ecuMsg, style: TextStyle(fontSize: 12.5, color: Ui.text2)),
        ]),
      ),
      if (kLivelog && !kToyota)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              icon: const Icon(Icons.manage_search),
              label: const Text('สแกนค่า Honda (แบบ Windows · เลือกได้ 24 ค่า)'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HondaScanPage(hub: widget.hub))),
            ),
          ),
        ),
      if (kDesktop)
        const _Hint('แนะนำ: ใช้ "สแกนค่า Honda" (ไอคอนแว่นขยาย แถบด้านบน) แทนช่อง Custom PID — สแกนรถครั้งเดียวรู้ว่าอ่านอะไรได้บ้าง '
            'เลือกได้ 24 ค่า และถาม 1 ครั้งได้หลายค่า ไวกว่ามาก'),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Wrap(spacing: 6, runSpacing: 4, children: [
          for (final p in kHondaParams)
            FilterChip(
              label: Text(p.name),
              tooltip: tr(p.desc),
              selected: sel.contains(p.id),
              onSelected: (!sel.contains(p.id) && sel.length >= AppSettings.nCustom)
                  ? null
                  : (v) => s.hondaParams = v ? [...sel, p.id] : sel.where((x) => x != p.id).toList(),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Row(children: [
          FilledButton.icon(
            icon: const Icon(Icons.download_done),
            label: Text(sel.length <= 1 ? 'ใส่ลง Custom PID 1' : 'ใส่ลง Custom PID 1-${sel.length}'),
            onPressed: sel.isEmpty ? null : () => _applyHonda(s, m, addr, sel),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('เลือกได้สูงสุด ${AppSettings.nCustom} ค่า (${sel.length}/${AppSettings.nCustom}) · ECU 18DA${addr}F1',
                style: TextStyle(fontSize: 12, color: Ui.text3)),
          ),
        ]),
      ),
      const _Hint('Knock retard / หัวฉีด / Injector duty / VTEC / VTC อ่านด้วยคำสั่งเฉพาะ Honda (UDS 22) ผ่าน Superlink\n'
          'ใช้ได้กับรุ่นที่กล่องคุยผ่าน CAN (ปี 2006 ขึ้นไป) · ถ้าขึ้น -- ตลอด กด Auto scan หรือลองเปลี่ยน ECU เป็น 11 / 0E\n'
          'ค่าจะไปอยู่ใน Custom PID 1-12 ด้านล่าง → เลือกโชว์ในหน้า Live data / ตาราง Live data / กราฟได้'),
    ]);
  }

  Future<void> _applyHonda(AppSettings s, HondaModel m, String addr, List<String> sel) async {
    final ps = [for (final id in sel) kHondaParams.firstWhere((p) => p.id == id)];
    final used = [
      for (var k = 0; k < ps.length; k++)
        if (s.customPid(k).valid && !kHondaParams.any((p) => p.name == s.customPid(k).label)) 'ช่อง ${k + 1} (${s.customPid(k).label})',
    ];
    if (used.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('แทนที่ Custom PID เดิม?'),
          content: Text('จะเขียนทับ: ${used.join(', ')}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('แทนที่')),
          ],
        ),
      );
      if (ok != true) return;
    }
    for (var k = 0; k < ps.length; k++) {
      s.setCustomPid(k, ps[k].toCustom(addr));
    }
    if (mounted) _snack(context, 'ใส่ค่า Honda (${m.name}) ลง Custom PID 1-${ps.length} แล้ว');
  }

  /// นำเข้า PID จากไฟล์ .csv ของแอป Torque แล้วเลือกใส่ช่อง 1-4
  Future<void> _importTorque() async {
    final path = await Native.pickFile(mime: '*/*');
    if (path == null || !mounted) return;
    List<TorquePid> list;
    try {
      final bytes = await File(path).readAsBytes();
      list = parseTorqueCsv(utf8.decode(bytes, allowMalformed: true));
    } catch (e) {
      if (mounted) _snack(context, 'อ่านไฟล์ไม่ได้: $e');
      return;
    }
    if (!mounted) return;
    if (list.isEmpty) {
      _snack(context, 'ไม่พบรายการ PID ในไฟล์นี้ (ต้องเป็นไฟล์ .csv ของ Torque)');
      return;
    }
    final q = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final f = q.text.trim().toLowerCase();
        final shown = list.where((p) => f.isEmpty || '${p.name} ${p.short} ${p.cmd}'.toLowerCase().contains(f)).toList();
        final okN = list.where((p) => p.problem == null).length;
        return AlertDialog(
          title: Text('PID จากไฟล์ (${list.length} รายการ · ใช้ได้ $okN)'),
          content: SizedBox(
            width: 720,
            height: 460,
            child: Column(children: [
              TextField(
                controller: q,
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('ค้นชื่อ / คำสั่ง'), isDense: true),
                onChanged: (_) => set(() {}),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (_, i) {
                    final p = shown[i];
                    return ListTile(
                      dense: true,
                      title: Text(p.name),
                      subtitle: Text(
                          '${p.hdr.isEmpty ? '7DF' : p.hdr} · ${p.cmd} · ${p.formula}${p.unit.isEmpty ? '' : ' (${p.unit})'}'
                          '${p.problem == null ? '' : '\n⚠ ${p.problem}'}',
                          style: TextStyle(color: p.problem == null ? null : Colors.orangeAccent)),
                      trailing: p.problem != null
                          ? null
                          : PopupMenuButton<int>(
                              constraints: const BoxConstraints(maxWidth: 520),
                              tooltip: tr('ใส่ช่อง'),
                              icon: const Icon(Icons.add_circle_outline),
                              itemBuilder: (_) => [
                                for (var k = 0; k < AppSettings.nCustom; k++)
                                  PopupMenuItem(
                                    value: k,
                                    child: Text('ใส่ช่อง ${k + 1}'
                                        '${widget.s.customPid(k).valid ? ' (แทน ${widget.s.customPid(k).label})' : ''}'),
                                  ),
                              ],
                              onSelected: (k) {
                                widget.s.setCustomPid(k, p.toCustom());
                                set(() {});
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text('ใส่ "${p.label}" ในช่อง ${k + 1} แล้ว')));
                              },
                            ),
                    );
                  },
                ),
              ),
            ]),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('เสร็จ'))],
        );
      }),
    );
    if (mounted) setState(() {});
  }

  Future<void> _edit(int k) async {
    final s = widget.s;
    final o = s.customPid(k);
    final c = CustomPid(o.toJson());
    final name = TextEditingController(text: c.name);
    final unit = TextEditingController(text: c.unit);
    final hdr = TextEditingController(text: c.hdr);
    final cmd = TextEditingController(text: c.cmd);
    final fml = TextEditingController(text: c.formula);
    final lo = TextEditingController(text: _num(c.lo));
    final hi = TextEditingController(text: _num(c.hi));
    var on = c.on || c.cmd.isEmpty;
    var dec = c.dec.clamp(0, 2);
    Timer? live;
    void save() {
      c
        ..on = on
        ..name = name.text.trim()
        ..unit = unit.text.trim()
        ..hdr = CustomPid.cleanHex(hdr.text)
        ..cmd = CustomPid.cleanHex(cmd.text)
        ..formula = fml.text.trim().isEmpty ? 'A' : fml.text.trim()
        ..lo = double.tryParse(lo.text) ?? 0
        ..hi = double.tryParse(hi.text) ?? 100
        ..dec = dec;
      if (c.hi <= c.lo) c.hi = c.lo + 1;
      s.setCustomPid(k, CustomPid(c.toJson()));
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        live ??= Timer.periodic(const Duration(milliseconds: 600), (_) {
          if (ctx.mounted) set(() {});
        });
        final d = widget.hub.data;
        final raw = d.custRaw[k];
        String test = '';
        final b = ElmSource.parseUds(raw, CustomPid.cleanHex(cmd.text));
        if (b != null) {
          final v = evalFormula(fml.text.trim().isEmpty ? 'A' : fml.text, b);
          final abc = [for (var i = 0; i < b.length && i < 8; i++) '${String.fromCharCode(65 + i)}=${b[i]}'].join(' ');
          test = '$abc\n= ${v == null ? 'สูตรผิด / ไบต์ไม่พอ' : v.toStringAsFixed(dec)}';
        }
        Widget tf(TextEditingController t, String label, {String? hint, bool caps = false, double? w}) {
          final f = TextField(
            controller: t,
            decoration: InputDecoration(labelText: label, hintText: hint, isDense: true),
            textCapitalization: caps ? TextCapitalization.characters : TextCapitalization.none,
          );
          return w == null ? f : SizedBox(width: w, child: f);
        }

        return AlertDialog(
          title: Text('Custom PID ช่อง ${k + 1}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('เปิดใช้'),
                value: on,
                onChanged: (v) => set(() => on = v),
              ),
              Row(children: [
                Expanded(child: tf(name, 'ชื่อ', hint: 'OIL TEMP')),
                const SizedBox(width: 12),
                tf(unit, 'หน่วย', hint: '°C', w: 70),
              ]),
              Row(children: [
                tf(hdr, 'Header', hint: '7DF', caps: true, w: 120),
                const SizedBox(width: 12),
                Expanded(child: tf(cmd, 'คำสั่ง (hex)', hint: '015C / 221234 / 2101', caps: true)),
              ]),
              tf(fml, 'สูตร', hint: 'A-40   (A*256+B)/4   {A:7}', caps: true),
              Row(children: [
                Expanded(child: tf(lo, 'แถบต่ำสุด')),
                const SizedBox(width: 12),
                Expanded(child: tf(hi, 'แถบสูงสุด')),
                const SizedBox(width: 12),
                DropdownButton<int>(
                  value: dec,
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('0')),
                    DropdownMenuItem(value: 1, child: Text('0.0')),
                    DropdownMenuItem(value: 2, child: Text('0.00')),
                  ],
                  onChanged: (v) => set(() => dec = v ?? 1),
                ),
              ]),
              const SizedBox(height: 12),
              const Text('คำตอบดิบล่าสุด (กดบันทึกก่อน แล้วรอสักครู่)', style: TextStyle(fontSize: 12)),
              SelectableText(raw.isEmpty ? tr('(ยังไม่มี)') : raw,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              if (test.isNotEmpty)
                Text(test, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text(
                  'A B C D = ไบต์ข้อมูลหลังหัวคำตอบ (เช่น คำสั่ง 015C ตอบ 41 5C 7B -> A = 0x7B)\n'
                  'Header อื่นที่ไม่ใช่ 7DF (เช่น 7E1 กล่องเกียร์) ใช้ได้เฉพาะรถ CAN\n'
                  '7F ... = กล่องไม่รองรับคำสั่ง · NO DATA = ไม่มีใครตอบ',
                  style: TextStyle(fontSize: 11)),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () {
                s.setCustomPid(k, CustomPid(<String, dynamic>{}));
                Navigator.pop(ctx);
              },
              child: const Text('ลบ'),
            ),
            TextButton(onPressed: () => save(), child: const Text('บันทึก + ทดสอบ')),
            FilledButton(
              onPressed: () {
                save();
                Navigator.pop(ctx);
              },
              child: const Text('เสร็จ'),
            ),
          ],
        );
      }),
    );
    live?.cancel();
  }

  static String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
}


/// หน้าเปล่าหลังดูตัวอย่างโลโก้ -> กลับไปหน้าตั้งค่า
class _PreviewDone extends StatelessWidget {
  const _PreviewDone();
  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    });
    return const ColoredBox(color: Colors.black);
  }
}



/// แท็บ "ปรับค่า" ในเมนูหน้าปัด — gain / offset ที่ C3
class CalTab extends StatelessWidget {
  const CalTab({super.key, required this.settings, required this.hub});
  final AppSettings settings;
  final DataHub hub;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: settings,
        builder: (context, _) => _FoldList(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const _Header('ความเร็วให้ตรงจริง'),
            _SpeedCalSection(s: settings, hub: hub),
            if (settings.source == SourceType.c3)
              _C3CalSection(hub: hub)
            else ...[
              const _Header('ปรับค่าให้ตรง (Superlink BLE)'),
              const _Hint('ใช้ได้เมื่อแหล่งข้อมูลเป็น Superlink (Bluetooth / WiFi) — เลือกได้ที่เมนู การเชื่อมต่อ'),
            ],
          ],
        ),
      );
}

// ======================================================================
//  ปรับค่า (gain / offset) ที่ C3 — มีผลกับทุกจอ (S3 / CYD / แอป)
// ======================================================================
class _C3CalSection extends StatelessWidget {
  const _C3CalSection({required this.hub});
  final DataHub hub;

  static String _pct(int v) => 'x${(v / 1000).toStringAsFixed(3)}';

  @override
  Widget build(BuildContext context) {
    final cal = hub.c3cal;
    return ListenableBuilder(
      listenable: cal,
      builder: (context, _) {
        final rows = <Widget>[
          const _Header('ปรับค่าให้ตรง (Superlink BLE)'),
        ];
        if (!cal.have) {
          rows.add(const _Hint('ยังไม่ได้รับค่าจาก Superlink — ต่อ Superlink ให้ได้ก่อน (Superlink ต้องเป็นเฟิร์มแวร์รุ่นใหม่)'));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
        }
        for (var i = 0; i < C3Cal.n; i++) {
          if (i == C3Cal.iSpd) continue; // ความเร็ว: อยู่ด้านบนของหน้านี้ (ความเร็วให้ตรงจริง)
          final div = C3Cal.ofsDiv(i), st = C3Cal.ofsStep(i), mx = C3Cal.ofsMax(i);
          final gi = (cal.g[i] * 1000).round(), oi = (cal.o[i] * div).round();
          final u = C3Cal.units[i];
          final changed = gi != 1000 || oi != 0;
          final undo = changed
              ? IconButton(
                  tooltip: tr('คืนค่าเดิม'),
                  icon: const Icon(Icons.undo, size: 20),
                  onPressed: () {
                    cal.g[i] = 1;
                    cal.setOfs(i, 0);
                  },
                )
              : const SizedBox(width: 40);
          final name = Text(C3Cal.names[i],
              style: TextStyle(fontSize: 15, color: changed ? kGreen : null, fontWeight: changed ? FontWeight.w700 : FontWeight.w600));
          final gain = Row(mainAxisSize: MainAxisSize.min, children: [
            const Text('gain', style: TextStyle(fontSize: 12, color: Colors.white54)),
            _mini(gi, 500, 2000, 5, (v) => cal.setGain(i, v / 1000), _pct),
          ]);
          final ofs = Row(mainAxisSize: MainAxisSize.min, children: [
            const Text('offset', style: TextStyle(fontSize: 12, color: Colors.white54)),
            _mini(oi, -mx, mx, st, (v) => cal.setOfs(i, v / div),
                (v) => '${v >= 0 ? '+' : ''}${div == 1 ? v : (v / div).toStringAsFixed(1)} $u'),
          ]);
          rows.add(LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 760;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: wide
                  ? Row(children: [
                      SizedBox(width: 190, child: name),
                      gain,
                      const SizedBox(width: 16),
                      ofs,
                      undo,
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(padding: const EdgeInsets.only(top: 6), child: name),
                      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [gain, ofs, undo]),
                      const Divider(height: 8),
                    ]),
            );
          }));
        }
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Wrap(spacing: 8, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.restart_alt),
              label: const Text('คืนค่าเดิมทั้งหมด'),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('คืนค่าปรับทั้งหมด?'),
                    content: const Text('ทุกค่ากลับเป็น gain x1.000 / offset 0 (มีผลกับทุกจอ)'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('คืนค่า')),
                    ],
                  ),
                );
                if (ok == true) {
                  if (hub.settings.speedCalMode == 0) hub.settings.speedCal1000 = 1000;
                  cal.reset();
                }
              },
            ),
          ]),
        ));
        rows.add(_Hint('ค่าที่โชว์ = ค่าจากรถ x gain + offset · Superlink จำไว้ในตัว ทุกจอ (S3 / CYD / แอป) ได้ค่าที่ปรับแล้วเหมือนกัน\n'
            'ความเร็ว: ตั้งที่หัวข้อ ความเร็วให้ตรงจริง ด้านบน (ตั้งเอง หรือเรียนรู้จาก GPS) — ส่งเข้า Superlink ให้ทุกจออัตโนมัติ\n'
            'AFR แบบ narrowband (โวลต์) Superlink ไม่ปรับ · ${cal.connected ? 'ต่อ Superlink อยู่ (ชุดค่าที่ ${cal.ver})' : 'ยังไม่ได้ต่อ Superlink — แก้ค่าแล้วจะส่งไม่ได้'}'));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
      },
    );
  }

  static Widget _mini(int v, int mn, int mx, int st, ValueChanged<int> on, String Function(int) fmt) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.remove_circle_outline, size: 22),
          onPressed: v - st >= mn ? () => on(v - st) : null,
        ),
        SizedBox(
          width: 92,
          child: Text(fmt(v), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.add_circle_outline, size: 22),
          onPressed: v + st <= mx ? () => on(v + st) : null,
        ),
      ]);
}


// ======================================================================
//  C3 ทาง WiFi (จอรถที่ไม่มี Bluetooth BLE): C3 กับจอต่อฮอตสปอตมือถือเดียวกัน
// ======================================================================
class _C3WifiSection extends StatefulWidget {
  const _C3WifiSection({required this.hub});
  final DataHub hub;
  @override
  State<_C3WifiSection> createState() => _C3WifiSectionState();
}

class _C3WifiSectionState extends State<_C3WifiSection> {
  late final _ssid = TextEditingController(text: widget.hub.settings.c3WifiSsid);
  final _pass = TextEditingController();
  bool _show = false;

  @override
  void dispose() {
    _ssid.dispose();
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub, s = hub.settings, w = hub.c3wifi;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        final st = !w.have
            ? (w.connected ? 'Superlink ไม่ตอบเรื่อง WiFi (เฟิร์มแวร์เก่า — อัปเดต Superlink)' : 'ยังไม่ได้ต่อ Superlink')
            : switch (w.state) {
                3 => 'Superlink ปล่อย WiFi "${w.ssid}" อยู่ · ${w.ip} · เครื่องที่ต่อ WiFi ${w.rssi} · จอทาง WiFi ${w.clients} จอ',
                2 => 'Superlink ต่อ WiFi "${w.ssid}" แล้ว · ${w.ip} · สัญญาณ ${w.rssi} dBm · จอทาง WiFi ${w.clients} จอ',
                1 => 'Superlink กำลังต่อ WiFi "${w.ssid}"... (เปิดฮอตสปอตมือถือหรือยัง?)',
                _ => 'Superlink ยังไม่ได้ตั้ง WiFi',
              };
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!kDesktop && !kLivelog) const _Header('ช่องทางต่อ Superlink'),
          if (!kDesktop && !kLivelog) Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<int>(
                segments: kDesktop
                    ? const [
                        ButtonSegment(value: 3, icon: Icon(Icons.usb), label: Text('สาย USB / COM')),
                        ButtonSegment(value: 1, icon: Icon(Icons.wifi), label: Text('WiFi (ฮอตสปอต)')),
                      ]
                    : const [
                        ButtonSegment(value: 0, icon: Icon(Icons.bluetooth), label: Text('Bluetooth BLE')),
                        ButtonSegment(value: 2, icon: Icon(Icons.bluetooth_connected), label: Text('Bluetooth ธรรมดา')),
                        ButtonSegment(value: 1, icon: Icon(Icons.wifi), label: Text('WiFi (ฮอตสปอต)')),
                        ButtonSegment(value: 3, icon: Icon(Icons.usb), label: Text('สาย USB')),
                      ],
                selected: {s.c3Link},
                onSelectionChanged: (v) {
                  setState(() => s.c3Link = v.first);
                  hub.restart();
                },
              ),
            ),
          ),
          if (!kDesktop && s.c3Link != 3) const _SysBtRow(),   // เช็ก / เปิด Bluetooth ของแอนดรอยด์ (จอจีนบางรุ่นไม่มีให้แอป)
          if (s.c3Link == 3 && !kDesktop)
            ListenableBuilder(
              listenable: hub,
              builder: (_, __) => C3AndroidUsbLink.dropNote.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: Text(C3AndroidUsbLink.dropNote, style: const TextStyle(color: kAmber, fontSize: 13)),
                    ),
            ),
          if (s.c3Link == 3 && !kDesktop)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                'เสียบสาย USB จาก Superlink เข้าช่อง USB ของจอ (ช่องที่เสียบแฟลชไดรฟ์ได้) · ไม่ต้องจับคู่ ไม่ใช้ Bluetooth / WiFi\n'
                'รองรับ ESP32-C3 (USB ในตัว) และบอร์ด 30 ขา (CP210x / CH340) · เสียบครั้งแรกจอจะถามสิทธิ์ → ติ๊ก "ใช้เป็นค่าเริ่มต้น" แล้วกดตกลง\n'
                'ต้องใช้เฟิร์มแวร์ Superlink 2026.12.02 ขึ้นไป',
                style: TextStyle(color: kGrey, fontSize: 12),
              ),
            ),
          if (s.c3Link == 3 && kDesktop) ...[
            ComPortPicker(
              value: s.c3ComPort,
              auto: true,
              onChanged: (v) {
                s.c3ComPort = v;
                hub.restart();
              },
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                'เสียบสาย USB จาก Superlink เข้าโน้ตบุ๊ก (ไม่ต้องจับคู่) · "หาเอง" = ลองทุกพอร์ตจนเจอ\n'
                'ต้องใช้เฟิร์มแวร์ Superlink 2026.12.02 ขึ้นไป · ปิด Serial Monitor ของ Arduino ก่อน (ใช้พอร์ตเดียวกัน)\n'
                'Bluetooth ธรรมดา (บอร์ด 30 ขา): จับคู่ DIDI-SL-... ใน Windows (PIN 1234) แล้วเลือกพอร์ต COM ขาออกได้เหมือนกัน',
                style: TextStyle(color: kGrey, fontSize: 12),
              ),
            ),
          ],
          if (s.c3Link == 2) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                'ใช้ได้กับ Superlink บอร์ด 30 ขา (ESP32) เท่านั้น — รุ่น ESP32-C3 ไม่มี Bluetooth ธรรมดา\n'
                'กด เลือก → ค้นหาอุปกรณ์ใกล้ ๆ → แตะ "DIDI-SL-..." (แอปจับคู่ให้เอง รหัส 1234)\n'
                'ไม่ต้องจับคู่ในหน้า Bluetooth ของวิทยุ · อย่าเลือก ESP32-OBD (นั่นคือจอ CYD)',
                style: TextStyle(color: kGrey, fontSize: 12),
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.bluetooth_searching),
              title: Text(s.c3SppAddr.isEmpty ? 'ยังไม่ได้เลือกตัว Superlink' : '${s.c3SppName} (${s.c3SppAddr})'),
              trailing: OutlinedButton(
                onPressed: () async {
                  final d = await pickBondedDevice(context, 'เลือก Superlink (DIDI-SL-...)');
                  if (d == null) return;
                  setState(() => s.setC3Spp(d.name, d.address));
                  hub.restart();
                },
                child: const Text('เลือกอุปกรณ์'),
              ),
            ),
          ],
          ListTile(
            dense: true,
            leading: Icon(w.state == 3 ? Icons.wifi_tethering : Icons.wifi, color: w.state >= 2 ? kGreen : (w.state == 1 ? kAmber : kGrey)),
            title: Text(st),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, icon: Icon(Icons.wifi), label: Text('ต่อฮอตสปอตมือถือ')),
                  ButtonSegment(value: true, icon: Icon(Icons.wifi_tethering), label: Text('Superlink ปล่อย WiFi เอง')),
                ],
                selected: {s.c3WifiAp},
                onSelectionChanged: (v) => setState(() {
                  s.c3WifiAp = v.first;
                  if (s.c3WifiAp && _ssid.text.trim().isEmpty) _ssid.text = 'Superlink';
                }),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _ssid,
                  decoration: InputDecoration(labelText: tr(s.c3WifiAp ? 'ชื่อ WiFi ของ Superlink' : 'ชื่อฮอตสปอต (WiFi)'), isDense: true),
                ),
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _pass,
                  obscureText: !_show,
                  decoration: InputDecoration(
                    labelText: tr(s.c3WifiAp ? 'ตั้งรหัส WiFi (อย่างน้อย 8 ตัว)' : 'รหัส WiFi'),
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _show = !_show),
                    ),
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.send),
                label: const Text('ส่งให้ Superlink'),
                onPressed: !w.connected
                    ? null
                    : () async {
                        final ssid = _ssid.text.trim();
                        if (ssid.isEmpty) {
                          _snack(context, 'ใส่ชื่อฮอตสปอตก่อน');
                          return;
                        }
                        if (s.c3WifiAp && _pass.text.length < 8) {
                          _snack(context, 'รหัส WiFi ต้องมีอย่างน้อย 8 ตัว');
                          return;
                        }
                        s.c3WifiSsid = ssid;
                        final ok = s.c3WifiAp ? await w.setAp(ssid, _pass.text) : await w.set(ssid, _pass.text);
                        if (context.mounted) {
                          _snack(
                              context,
                              !ok
                                  ? 'ส่งไม่ได้ (ยังไม่ได้ต่อ Superlink)'
                                  : s.c3WifiAp
                                      ? 'ส่งแล้ว — Superlink ปล่อย WiFi "$ssid" (ให้จอ/คอมต่อ WiFi นี้)'
                                      : 'ส่งแล้ว — Superlink กำลังต่อ "$ssid"');
                        }
                      },
              ),
              if (w.have && w.state != 0)
                TextButton(
                  onPressed: !w.connected || w.viaWifi ? null : () => w.off(),
                  child: const Text('ปิด WiFi ของ Superlink'),
                ),
            ]),
          ),
          if (s.c3WifiAp)
            const _Hint('Superlink ปล่อย WiFi เอง (ไม่ต้องใช้ฮอตสปอตมือถือ):\n'
                '1) ต่อ Superlink ทาง Bluetooth (มือถือหรือจอ) → ตั้งชื่อ + รหัส WiFi (อย่างน้อย 8 ตัว) → ส่งให้ Superlink\n'
                '2) จอรถ / คอม: ต่อ WiFi ชื่อนั้น · ระบบอาจถาม "WiFi นี้ไม่มีเน็ต" → เลือกใช้ต่อ / เชื่อมต่อค้างไว้\n'
                '3) แหล่งข้อมูล ESP32-Superlink BLE → ช่องทาง WiFi · ครั้งแรกถอดเสียบ Superlink ให้รอจับคู่ (2 นาที)\n'
                'ข้อเสีย: ระหว่างต่อ WiFi ของ Superlink จอ/คอมจะไม่มีเน็ตจาก WiFi (แผนที่/เพลงออนไลน์ใช้ไม่ได้ ถ้าไม่มีซิม)\n'
                'Superlink อยู่ที่ 192.168.4.1 · ต่อพร้อมกันได้ 4 เครื่อง · อัปเดตเฟิร์มแวร์ต้องใช้ทาง Bluetooth')
          else
          const _Hint('สำหรับจอรถที่หา Superlink ทาง Bluetooth ไม่เจอ (จอจีนหลายรุ่นไม่มี BLE ให้แอป):\n'
              '1) มือถือ: เปิดแอปนี้ ต่อ Superlink ทาง Bluetooth → ใส่ชื่อ/รหัสฮอตสปอตของมือถือ → ส่งให้ Superlink\n'
              '2) เปิดฮอตสปอตมือถือ · ให้จอรถต่อฮอตสปอตนั้น (จอได้เน็ตจากมือถือด้วย)\n'
              '3) จอรถ: แหล่งข้อมูล ESP32-Superlink BLE → ช่องทาง WiFi · ครั้งแรกถอดเสียบ Superlink ให้รอจับคู่ (2 นาที)\n'
              'จอ S3 / CYD ยังต่อ Superlink ทาง Bluetooth ได้พร้อมกัน · อัปเดตเฟิร์มแวร์ Superlink ต้องใช้ทาง Bluetooth'),
        ]);
      },
    );
  }
}

// ======================================================================
//  จับคู่ C3 (กันต่อผิดคันตอนจอดรวมกัน)
// ======================================================================
class _C3PairSection extends StatefulWidget {
  const _C3PairSection({required this.hub});
  final DataHub hub;
  @override
  State<_C3PairSection> createState() => _C3PairSectionState();
}

class _C3PairSectionState extends State<_C3PairSection> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ตกลง')),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final p = widget.hub.c3pair;
    final s = widget.hub.settings;
    final left = p.openLeft;
    final String line1 = !p.paired
        ? 'ยังไม่จับคู่ — แอปจะเลือก Superlink ที่รอจับคู่ สัญญาณแรงสุด (ในรถเรา)'
        : 'จับคู่กับ ${s.c3PairName.isEmpty ? s.c3PairAddr : s.c3PairName}${p.connected ? ' · ต่ออยู่' : ''}';
    final String line2 = p.legacy
        ? 'Superlink เฟิร์มแวร์เก่า ยังไม่มีระบบจับคู่ — อัปเดต Superlink ด้านล่าง'
        : p.connected
            ? 'จอที่จับคู่ ${p.screens.length} จอ: ${p.screens.join(', ')}'
                '${left < 0 ? ' · รอจับคู่ตลอด (ยังไม่มีจอจับคู่)' : left > 0 ? ' · เปิดรับจอใหม่อีก $left วิ' : ''}'
            : '';
    return _FoldList(scroll: false, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _Header('จับคู่ Superlink (หลายคันจอดรวมกันไม่ต่อผิดคัน)'),
      ListTile(
        dense: true,
        leading: Icon(p.paired ? Icons.link : Icons.link_off, color: p.paired ? kGreen : kAmber),
        title: Text(line1),
        subtitle: line2.isEmpty ? null : Text(line2),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Wrap(spacing: 8, runSpacing: 6, children: [
          FilledButton.tonalIcon(
            icon: const Icon(Icons.add_link),
            label: const Text('เพิ่มจอใหม่ (เปิดรับ 3 นาที)'),
            onPressed: !p.connected || p.legacy
                ? null
                : () async {
                    final ok = await p.openPairing();
                    if (context.mounted) {
                      _snack(context, ok ? 'Superlink เปิดรับจอใหม่ 3 นาที — เปิดจอ S3 / CYD / มือถืออีกเครื่องได้เลย' : 'ส่งคำสั่งไม่ได้');
                    }
                  },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.link_off),
            label: const Text('ลืม Superlink นี้'),
            onPressed: !p.paired
                ? null
                : () async {
                    if (!await _confirm('ลืม Superlink นี้?',
                        'แอปจะหา Superlink ตัวใหม่ที่รอจับคู่\n(ถอดเสียบ Superlink ใหม่ = รอจับคู่ 2 นาที)')) return;
                    await p.forget();
                  },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.phonelink_erase),
            label: const Text('ล้างจออื่นทั้งหมด'),
            onPressed: !p.connected || p.legacy
                ? null
                : () async {
                    if (!await _confirm('ล้างจออื่นที่จับคู่กับ Superlink?',
                        'จอ S3 / CYD / มือถืออื่นต้องจับคู่ใหม่ (เหลือแอปนี้เครื่องเดียว)\nใช้ตอนขาย/ย้ายจอ หรือมีจอแปลกปลอม')) return;
                    final ok = await p.clearOthers();
                    if (context.mounted) _snack(context, ok ? 'ล้างแล้ว' : 'ส่งคำสั่งไม่ได้');
                  },
          ),
        ]),
      ),
      const _Hint('Superlink จะส่งค่า/รับคำสั่งเฉพาะจอที่จับคู่แล้ว · จับคู่จอใหม่ได้เมื่อ: ยังไม่เคยจับคู่ใคร / 2 นาทีแรกหลังเสียบ Superlink / '
          'กด "เพิ่มจอใหม่" / กดปุ่ม BOOT ที่ Superlink ค้าง 6 วิ (ไฟกะพริบคู่ = รอจับคู่)'),
    ]);
  }
}

// ======================================================================
//  อัปเดตเฟิร์มแวร์ C3 ทาง Bluetooth
// ======================================================================
class _C3OtaSection extends StatelessWidget {
  const _C3OtaSection({required this.hub});
  final DataHub hub;

  Future<void> _start(BuildContext context) async {
    final path = await Native.pickFile(mime: 'application/octet-stream');
    if (path == null || !context.mounted) return;
    Uint8List f;
    try {
      f = await File(path).readAsBytes();
    } catch (e) {
      if (context.mounted) _snack(context, 'อ่านไฟล์ไม่ได้: $e');
      return;
    }
    if (!context.mounted) return;
    await _go(context, f, path.split('/').last);
  }

  /// โหลดเฟิร์มแวร์ล่าสุดจาก GitHub แล้วอัปเดต (ไม่ต้องใช้คอม)
  Future<void> _fromGithub(BuildContext context) async {
    _snack(context, 'กำลังโหลดเฟิร์มแวร์ Superlink ล่าสุด...');
    final f = await hub.updater.downloadC3();
    if (!context.mounted) return;
    if (f == null) {
      _snack(context, hub.settings.ghToken.trim().isEmpty
          ? 'โหลดไม่ได้ — repo เป็นส่วนตัว: ใส่ GitHub token ในเมนู อัปเดต / log ก่อน'
          : 'โหลดไม่ได้ (ไม่มีเน็ต / token หมดอายุ?)');
      return;
    }
    await _go(context, f, 'GitHub ${hub.updater.c3Latest}');
  }

  Future<void> _go(BuildContext context, Uint8List f, String name) async {
    final ota = hub.c3ota;
    final err = ota.check(f);
    if (!context.mounted) return;
    if (err != null) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('ใช้ไฟล์นี้ไม่ได้'),
          content: Text(err),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('ตกลง'))],
        ),
      );
      return;
    }
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('อัปเดตเฟิร์มแวร์ Superlink?'),
        content: Text('ไฟล์: $name\nขนาด: ${(f.length / 1024).toStringAsFixed(0)} KB\n'
            'เฟิร์มแวร์ตอนนี้: ${ota.fwVer.isEmpty ? '-' : ota.fwVer}\n\n'
            'ใช้เวลาราว 1-3 นาที · ระหว่างนี้จอทุกจอจะไม่มีค่า\n'
            'ห้ามดับเครื่อง/ถอด Superlink · ถ้าหลุดกลางทาง เฟิร์มแวร์เดิมยังอยู่ ลองใหม่ได้'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('เริ่มอัปเดต')),
        ],
      ),
    );
    if (go != true) return;
    // timeout กลางทาง (เฟิร์มแวร์เก่าใน Superlink นับเวลาผิด) → ลองใหม่เองสูงสุด 3 รอบ
    for (var t = 1; t <= 3; t++) {
      await ota.run(f);
      if (ota.ok || ota.cancelled || !ota.msg.contains('timeout') || t == 3) break;
      AppLog.i('Superlink OTA: timeout กลางทาง → ลองใหม่ (${t + 1}/3)');
      await Future<void>.delayed(const Duration(seconds: 3));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ota = hub.c3ota;
    return ListenableBuilder(
      listenable: ota,
      builder: (context, _) {
        final ver = ota.fwVer.isEmpty
            ? (ota.linked ? 'ไม่ทราบ (เฟิร์มแวร์เก่า ยังไม่รองรับ — แฟลชผ่าน USB ครั้งแรกก่อน)' : 'ยังไม่ได้ต่อ Superlink')
            : '${ota.fwVer}  ·  ลงได้สูงสุด ${(ota.freeSpace / 1024).round()} KB';
        return _FoldList(scroll: false, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Header(kDesktop ? 'อัปเดตเฟิร์มแวร์ Superlink (สาย USB / Bluetooth)' : 'อัปเดตเฟิร์มแวร์ Superlink (ทาง Bluetooth)'),
          ListTile(
            dense: true,
            leading: const Icon(Icons.memory),
            title: Text('${ota.fwVer.startsWith('sl ') ? 'เฟิร์มแวร์ใน Superlink' : 'เฟิร์มแวร์ใน Superlink C3'}: $ver'),
            trailing: ota.running
                ? OutlinedButton(onPressed: ota.cancel, child: const Text('ยกเลิก'))
                : FilledButton.icon(
                    icon: const Icon(Icons.system_update_alt),
                    label: const Text('เลือกไฟล์ .bin'),
                    onPressed: ota.linked && ota.fwVer.isNotEmpty ? () => _start(context) : null,
                  ),
          ),
          ListenableBuilder(
            listenable: hub.updater,
            builder: (context, _) {
              final latest = hub.updater.c3Latest;
              final newer = latest.isNotEmpty && ota.fwVer.isNotEmpty && ota.fwVer.compareTo(latest) < 0;
              return ListTile(
                dense: true,
                leading: Icon(newer ? Icons.new_releases_outlined : Icons.cloud_done_outlined, color: newer ? kAmber : null),
                title: Text(latest.isEmpty
                    ? 'ล่าสุดบน GitHub: ยังไม่ได้เช็ก'
                    : newer
                        ? 'มีเวอร์ชันใหม่: $latest'
                        : 'ล่าสุดบน GitHub: $latest${ota.fwVer == latest ? ' (ตรงกับใน Superlink แล้ว)' : ''}'),
                trailing: ota.running
                    ? null
                    : Wrap(spacing: 6, children: [
                        if (latest.isEmpty)
                          OutlinedButton(onPressed: () => hub.updater.checkC3(force: true), child: const Text('เช็ก')),
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.cloud_download_outlined),
                          label: const Text('อัปเดตจาก GitHub'),
                          onPressed: ota.linked && ota.fwVer.isNotEmpty ? () => _fromGithub(context) : null,
                        ),
                      ]),
              );
            },
          ),
          if (ota.running || ota.msg.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (ota.running) LinearProgressIndicator(value: ota.progress, minHeight: 8),
                const SizedBox(height: 4),
                Text(
                  ota.running && ota.kbs > 0
                      ? '${ota.msg}  ·  ${ota.kbs.toStringAsFixed(1)} KB/s  ·  เหลือ ~${ota.etaS} วิ'
                      : ota.msg,
                  style: TextStyle(
                      fontSize: 13,
                      color: ota.running ? null : (ota.ok ? kGreen : Colors.orangeAccent)),
                ),
              ]),
            ),
          const _Hint('ง่ายสุด: กด "อัปเดตจาก GitHub" (ต้องมีเน็ต) · หรือ "เลือกไฟล์ .bin":\n'
              '  Superlink บอร์ด 30 ขา = didi_sl_esp32.bin · ESP32-C3 = didi_c3_gateway.bin (ไม่ใช่ไฟล์ _full_usb / .merged)\n'
              'แอปตรวจไฟล์ให้ก่อน · ตัวรับตรวจ MD5 ก่อนเปลี่ยน ไฟล์เสีย/หลุดกลางทาง = ใช้เฟิร์มแวร์เดิมต่อ'),
        ]);
      },
    );
  }
}


/// แก้หน้า "รูปพื้นหลัง": 4 ช่อง (ค่าไหน / ข้อความ / สีข้อความ / สีตัวเลข) + เกียร์ + แถบรอบ + ฟอนต์
Future<void> _picDashEditor(BuildContext context, AppSettings s) {
  final cfg = PicDashCfg.decode(s.picDash.encode(), s.pixelFont);
  final ctrls = [for (final sl in cfg.slots) TextEditingController(text: sl.label)];
  void save() => s.picDash = cfg;

  Widget colors(int sel, ValueChanged<int> pick) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final c in PicDashCfg.colors)
          GestureDetector(
            onTap: () => pick(c),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Color(c),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: c == sel ? Colors.white : const Color(0xFF555555), width: c == sel ? 3 : 1),
              ),
            ),
          ),
      ]);

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF14101C),
    builder: (ctx) => StatefulBuilder(builder: (ctx, setSt) {
      void upd(VoidCallback f) {
        f();
        save();
        setSt(() {});
      }

      return SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.9,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
            const Text('หน้ารูปพื้นหลัง — ปรับตัวเลข / ข้อความ / สี / ฟอนต์',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Row(children: [
              const Text('ฟอนต์'),
              const SizedBox(width: 16),
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: PicDashCfg.fonts.containsKey(cfg.font) ? cfg.font : 'default',
                  items: [
                    for (final e in PicDashCfg.fonts.entries)
                      DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value,
                            style: TextStyle(
                                fontFamily: e.key == 'pixel' || e.key == 'default' ? null : e.key, fontSize: 18)),
                      ),
                  ],
                  onChanged: (v) => upd(() => cfg.font = v ?? 'default'),
                ),
              ),
            ]),
            for (int i = 0; i < 4; i++) ...[
              const Divider(height: 28),
              Row(children: [
                Text('ช่องที่ ${i + 1}${i == 0 ? ' (ใหญ่สุด)' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                Switch(value: cfg.slots[i].on, onChanged: (v) => upd(() => cfg.slots[i].on = v)),
              ]),
              if (cfg.slots[i].on) ...[
                Row(children: [
                  const SizedBox(width: 90, child: Text('ค่า')),
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: PicDashCfg.keys.containsKey(cfg.slots[i].key) ? cfg.slots[i].key : 'rpm',
                      items: [
                        for (final e in PicDashCfg.keys.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value.$1)),
                      ],
                      onChanged: (v) => upd(() {
                        final k = v ?? 'rpm';
                        final oldDef = PicDashCfg.keys[cfg.slots[i].key]?.$2;
                        cfg.slots[i].key = k;
                        // ข้อความยังเป็นค่าเดิมของค่าเก่า → เปลี่ยนตามให้
                        if (cfg.slots[i].label == oldDef || cfg.slots[i].label.isEmpty) {
                          cfg.slots[i].label = PicDashCfg.keys[k]!.$2;
                          ctrls[i].text = cfg.slots[i].label;
                        }
                      }),
                    ),
                  ),
                ]),
                Row(children: [
                  const SizedBox(width: 90, child: Text('ข้อความ')),
                  Expanded(
                    child: TextField(
                      controller: ctrls[i],
                      decoration: InputDecoration(isDense: true, hintText: tr('ว่าง = ไม่แสดงข้อความ')),
                      onChanged: (v) {
                        cfg.slots[i].label = v;
                        save();
                      },
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                const Text('สีข้อความ', style: TextStyle(fontSize: 13, color: Colors.white70)),
                const SizedBox(height: 4),
                colors(cfg.slots[i].labelColor, (c) => upd(() => cfg.slots[i].labelColor = c)),
                const SizedBox(height: 8),
                const Text('สีตัวเลข', style: TextStyle(fontSize: 13, color: Colors.white70)),
                const SizedBox(height: 4),
                colors(cfg.slots[i].valueColor, (c) => upd(() => cfg.slots[i].valueColor = c)),
              ],
            ],
            const Divider(height: 28),
            Row(children: [
              const Text('เกียร์มุมขวาล่าง', style: TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              Switch(value: cfg.gear, onChanged: (v) => upd(() => cfg.gear = v)),
            ]),
            if (cfg.gear) colors(cfg.gearColor, (c) => upd(() => cfg.gearColor = c)),
            const Divider(height: 28),
            Row(children: [
              const Text('แถบรอบด้านล่าง', style: TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              Switch(value: cfg.bar, onChanged: (v) => upd(() => cfg.bar = v)),
            ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.restart_alt),
              label: const Text('กลับค่าเริ่มต้น'),
              onPressed: () => upd(() {
                final d = PicDashCfg.def(true);
                cfg.font = d.font;
                cfg.slots = d.slots;
                cfg.gear = true;
                cfg.gearColor = d.gearColor;
                cfg.bar = true;
                for (int i = 0; i < 4; i++) {
                  ctrls[i].text = cfg.slots[i].label;
                }
              }),
            ),
          ]),
        ),
      );
    }),
  );
}


/// Windows: เลือกพอร์ต COM (auto = มีตัวเลือก "หาเอง")
class ComPortPicker extends StatefulWidget {
  const ComPortPicker({super.key, required this.value, required this.onChanged, this.auto = false});
  final String value;
  final bool auto;
  final ValueChanged<String> onChanged;

  @override
  State<ComPortPicker> createState() => _ComPortPickerState();
}

class _ComPortPickerState extends State<ComPortPicker> {
  List<ComPort> _ports = const [];
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _scan();
    _t = Timer.periodic(const Duration(seconds: 2), (_) => _scan());   // เสียบ/ถอดสาย → รายการอัปเดตเอง
  }

  void _scan() {
    final p = WinSerial.list();
    if (!mounted) return;
    if (p.map((e) => e.name).join(',') != _ports.map((e) => e.name).join(',')) setState(() => _ports = p);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final items = <DropdownMenuItem<String>>[
      if (widget.auto) const DropdownMenuItem(value: '', child: Text('หาเอง (ลองทุกพอร์ต)')),
      if (!widget.auto && v.isEmpty) const DropdownMenuItem(value: '', child: Text('— เลือกพอร์ต —')),
      for (final p in _ports) DropdownMenuItem(value: p.name, child: Text('${p.name} · ${p.kind}')),
      if (v.isNotEmpty && !_ports.any((p) => p.name == v)) DropdownMenuItem(value: v, child: Text('$v (ไม่ได้เสียบอยู่)')),
    ];
    final cur = C3SerialLink.current;
    return ListTile(
      dense: true,
      leading: const Icon(Icons.usb),
      title: DropdownButton<String>(
        isExpanded: true,
        value: v,
        items: items,
        onChanged: (x) {
          if (x != null) widget.onChanged(x);
        },
      ),
      subtitle: Text(_ports.isEmpty
          ? 'ไม่เจอพอร์ต COM — เสียบสาย / ติดตั้งไดรเวอร์ (CP210x / CH340)'
          : (widget.auto && cur.isNotEmpty ? 'ต่ออยู่ที่ $cur' : 'เจอ ${_ports.length} พอร์ต')),
      trailing: IconButton(icon: const Icon(Icons.refresh), tooltip: tr('ค้นหาใหม่'), onPressed: _scan),
    );
  }
}

// ======================================================================
//  สาย J2534 (Tactrix OpenPort 2.0 ฯลฯ) — เลือกไดรเวอร์ที่ลงไว้ใน Windows
// ======================================================================
class _J2534Section extends StatefulWidget {
  const _J2534Section({required this.settings});
  final AppSettings settings;
  @override
  State<_J2534Section> createState() => _J2534SectionState();
}

class _J2534SectionState extends State<_J2534Section> {
  List<J2534Device>? _devs;
  String _err = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await J2534Transport.devices();
      if (mounted) setState(() {
        _devs = d;
        _err = '';
      });
    } catch (e) {
      if (mounted) setState(() {
        _devs = const [];
        _err = errText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final d = _devs;
    final cur = d == null || !d.any((x) => x.dll == s.j2534Dll) ? '' : s.j2534Dll;
    return _FoldList(scroll: false, crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Header('สาย J2534'),
      ListTile(
        dense: true,
        leading: const Icon(Icons.cable),
        title: d == null
            ? const Text('กำลังหาไดรเวอร์...')
            : d.isEmpty
                ? Text(_err.isNotEmpty ? _err : 'ไม่พบไดรเวอร์ J2534 ในเครื่อง — ลงไดรเวอร์ Tactrix (tactrix.com) ก่อน')
                : DropdownButton<String>(
                    isExpanded: true,
                    value: cur,
                    items: [
                      const DropdownMenuItem(value: '', child: Text('อัตโนมัติ (เลือก OpenPort / Tactrix ก่อน)')),
                      for (final x in d) DropdownMenuItem(value: x.dll, child: Text(x.vendor.isEmpty ? x.name : '${x.name} · ${x.vendor}', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => s.j2534Dll = v);
                    },
                  ),
        trailing: IconButton(tooltip: tr('หาใหม่'), icon: const Icon(Icons.refresh), onPressed: () {
          setState(() => _devs = null);
          _load();
        }),
      ),
      const _Hint('ลงไดรเวอร์ Tactrix (EcuFlash / OpenPort driver) → เสียบสายเข้าคอมและเข้ารถ → เปิดสวิตช์กุญแจ\n'
          'อ่านอย่างเดียว ไม่มีคำสั่งแฟลชกล่อง · ใช้กับสาย J2534 ยี่ห้ออื่นที่ลงไดรเวอร์ไว้ได้ด้วย\n' + (kToyota ? '' : '\n' 'รถ Honda CAN: ใช้หน้าสแกนค่า Honda ได้เหมือนตอนใช้ Superlink')),
    ]);
  }
}


/// ค่าที่กล่องแต่งส่งมาจริง (สแกนเองจากสตรีม) · ค่าเหล่านี้ขึ้นในรายการเลือกค่าของหน้าเกจ / กราฟ / log
class _EcuFound extends StatefulWidget {
  const _EcuFound({required this.hub});
  final DataHub hub;
  @override
  State<_EcuFound> createState() => _EcuFoundState();
}

class _EcuFoundState extends State<_EcuFound> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.hub.data;
    final found = [for (final e in kEcuX) if (CarData.linkxSeen[e.$1]) e];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            CarData.linkSeen
                ? '${tr('ค่าที่เจอจากกล่อง')} (${found.length}) · ${tr('ขึ้นในรายการเลือกค่าของหน้าเกจ / กราฟ / log เอง')}'
                : tr('ยังไม่ได้รับสตรีมจากกล่อง — ต่อแล้วค่าที่กล่องส่งมาจะขึ้นตรงนี้เอง'),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Ui.text2)),
        const SizedBox(height: 4),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final e in found)
            Chip(
              visualDensity: VisualDensity.compact,
              label: Text('${e.$2.substring(4)}  ${d.lx(e.$1)?.toStringAsFixed(e.$6) ?? '--'} ${e.$3}', style: const TextStyle(fontSize: 12)),
            ),
        ]),
      ]),
    );
  }
}

/// รถที่ Superlink จำไว้ (VIN / ลายนิ้วมือ) + ปุ่มสแกนใหม่ · เฟิร์มแวร์ 2026.12.22 ขึ้นไป
class _CarProfileTile extends StatelessWidget {
  const _CarProfileTile({required this.hub});
  final DataHub hub;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<C3Car?>(
      valueListenable: C3Source.car,
      builder: (context, c, _) {
        const names = ['น้ำ (05)', 'อากาศเข้า (0F)', 'แบต (42)', 'น้ำแบบใหม่ (67)', 'อากาศแบบใหม่ (68)'];
        final skip = [for (var i = 0; i < 5; i++) if (c != null && (c.bad >> i) & 1 == 1) names[i]];
        final vin = c == null || c.vin.isEmpty ? '' : c.vin.substring(c.vin.length - 6);
        return ListTile(
          dense: true,
          leading: Icon(c == null ? Icons.directions_car_outlined : c.state == 2 ? Icons.verified_outlined : Icons.manage_search,
              color: c?.state == 2 ? kGreen : null),
          title: Text(c == null
              ? 'รถที่ Superlink จำไว้: ยังไม่ได้ต่อรถ (ต้องเฟิร์มแวร์ 2026.12.22 ขึ้นไป)'
              : '${c.state == 2 ? 'รู้จักรถคันนี้แล้ว' : 'รถคันใหม่ · กำลังเรียนรู้ (1 นาที)'} · ${c.protoName}'),
          subtitle: c == null
              ? null
              : Text('${vin.isEmpty ? 'ไม่มี VIN (รถเก่า · จำจากชนิดการเชื่อมต่อ)' : 'VIN ...$vin'} · '
                  'รองรับ ${c.nPids} ค่า · จำไว้ ${c.nCars} คัน'
                  '${skip.isEmpty ? '' : '\nไม่ถาม (รถไม่ตอบ): ${skip.join(', ')}'}'),
          trailing: c == null
              ? null
              : OutlinedButton(
                  onPressed: () {
                    final ok = hub.c3?.rescanCar() ?? false;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(ok ? 'ให้ Superlink ลืมคันนี้แล้วหารถใหม่' : 'ยังไม่ได้ต่อ Superlink')));
                  },
                  child: const Text('สแกนใหม่'),
                ),
        );
      },
    );
  }
}

/// Bluetooth ของแอนดรอยด์: บอกว่ามี / เปิดอยู่ / มี BLE ไหม + ปุ่มเรียกหน้าต่างเปิดของระบบ
/// (ไอคอน Bluetooth บนแถบจอรถ = โมดูลโทรศัพท์ของจอ อาจไม่ใช่ตัวเดียวกับที่แอปใช้)
class _SysBtRow extends StatefulWidget {
  const _SysBtRow();
  @override
  State<_SysBtRow> createState() => _SysBtRowState();
}

class _SysBtRowState extends State<_SysBtRow> with WidgetsBindingObserver {
  Map<String, dynamic>? _i;
  String _last = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st == AppLifecycleState.resumed) {
      _load();
      Future.delayed(const Duration(seconds: 2), _load);
    }
  }

  Future<void> _load() async {
    final i = await Native.btSysInfo();
    if (mounted) setState(() => _i = i);
  }

  Future<void> _enable() async {
    final how = await Native.btSysEnable();
    if (!mounted) return;
    setState(() => _last = switch (how) {
          'perm' => 'อนุญาต "อุปกรณ์ใกล้เคียง / Bluetooth" ให้แอปก่อน แล้วกดปุ่มนี้อีกครั้ง',
          'request' => '',
          'settings' => 'เปิดหน้าตั้งค่า Bluetooth ของระบบแล้ว — ถ้ามีสวิตช์ Bluetooth ให้เปิด แล้วกดย้อนกลับ',
          'all' => 'เปิดหน้าตั้งค่าเครื่องแล้ว — หาหัวข้อ Bluetooth ของแอนดรอยด์ ถ้าไม่มีแปลว่าจอนี้ไม่มีให้แอปใช้',
          _ => 'จอนี้ไม่มีหน้าตั้งค่า Bluetooth ของระบบให้เปิด',
        });
    Future.delayed(const Duration(seconds: 2), _load);
  }

  @override
  Widget build(BuildContext context) {
    final i = _i;
    if (i == null) return const SizedBox.shrink();
    final has = i['feature'] == true && i['adapter'] == true;
    final on = i['on'] == true, le = i['le'] == true;
    final (Color c, String msg) = !has
        ? (Colors.redAccent, 'จอนี้ไม่มี Bluetooth ของแอนดรอยด์ให้แอปใช้ (Bluetooth บนแถบจอเป็นของโมดูลโทรศัพท์) → ใช้ช่องทาง WiFi')
        : !on
            ? (Colors.amber, 'Bluetooth ของแอนดรอยด์มี แต่ปิดอยู่ → กด "เปิด Bluetooth ของระบบ"')
            : le
                ? (Colors.greenAccent, 'Bluetooth ของแอนดรอยด์เปิดอยู่ · มี BLE — ใช้ช่องทาง Bluetooth BLE ได้')
                : (Colors.amber, 'Bluetooth ของแอนดรอยด์เปิดอยู่ แต่ไม่มี BLE → ใช้ Bluetooth ธรรมดา (บอร์ด 30 ขา) หรือ WiFi');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.bluetooth, color: c, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(msg, style: TextStyle(color: c, fontSize: 13))),
          if (!on)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: OutlinedButton(onPressed: _enable, child: const Text('เปิด Bluetooth ของระบบ')),
            ),
          IconButton(tooltip: tr('เช็กใหม่'), onPressed: _load, icon: const Icon(Icons.refresh, size: 20)),
        ]),
        if (_last.isNotEmpty) Text(_last, style: const TextStyle(color: kGrey, fontSize: 12)),
      ]),
    );
  }
}
