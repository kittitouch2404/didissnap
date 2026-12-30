import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../data/car_lamps.dart' show lampPreset;
import '../data/app_log.dart';
import '../data/hub.dart';
import '../data/native.dart';
import '../data/services.dart' show DataLogger;
import '../data/updater.dart' show kVersion, kBuild;
import '../i18n.dart';
import '../platform_info.dart';
import '../settings.dart';
import 'anime_pages.dart' show AnimeSetupPage;
import 'drive3d_page.dart' show DriveSetup;
import 'pixel_page.dart' show PixelSetupPage;
import 'avatar3d_acts.dart' show A3dActsPage;
import 'cvt_svc_card.dart';
import 'cyd_flash_page.dart' show CydFlashPage;
import 'lamps_page.dart';
import 'ui_theme.dart';
import 'obdb_preset_page.dart' show ObdbCreditView, ObdbPresetView;

// ======================================================================
//  โหมดเซอร์วิส (ต้องใส่รหัส) — สำหรับช่าง / คนดูแล
//  เข้า: คอม Ctrl+Shift+F12 · ทุกเครื่อง: แตะเลขเวอร์ชันใต้หัว SETTINGS 7 ครั้ง
//  ข้างใน: ประวัติอัพเดท · ข้อมูลเครื่อง · การเชื่อมต่อ · แจ้งปัญหา · ขั้นสูง · ซีเรียล
//  รหัสเก็บเป็น hash + salt ของเครื่องนี้ (กันคนทั่วไป — โค้ดเปิดดูได้ ไม่ใช่ที่เก็บความลับ)
// ======================================================================

String _hash(AppSettings s, String pin) => sha256.convert(utf8.encode('didi-svc|${s.svcSalt}|$pin')).toString();

/// ขอรหัส (ครั้งแรก = ตั้งรหัส) แล้วเปิดโหมดเซอร์วิส
Future<void> openServiceMode(BuildContext context, DataHub hub) async {
  final s = hub.settings;
  final first = s.svcPinHash.isEmpty;
  final a = TextEditingController(), b = TextEditingController();
  String err = '';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        void go() {
          if (first) {
            if (a.text.length < 4) return set(() => err = tr('รหัสอย่างน้อย 4 ตัว'));
            if (a.text != b.text) return set(() => err = tr('รหัสสองช่องไม่ตรงกัน'));
            s.setSvcPinHash(_hash(s, a.text));
            Navigator.pop(ctx, true);
          } else {
            if (_hash(s, a.text) == s.svcPinHash) {
              Navigator.pop(ctx, true);
            } else {
              set(() => err = tr('รหัสไม่ถูก'));
              a.clear();
            }
          }
        }

        return AlertDialog(
          title: Row(children: [
            const Icon(Icons.build_circle_outlined),
            const SizedBox(width: 8),
            Text(first ? 'ตั้งรหัสโหมดเซอร์วิส' : 'โหมดเซอร์วิส'),
          ]),
          content: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (first)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('ยังไม่ได้ตั้งรหัสในเครื่องนี้ — ตั้งครั้งเดียว ใช้เข้าครั้งต่อไป',
                      style: TextStyle(fontSize: 12.5, color: Ui.text3)),
                ),
              TextField(
                controller: a,
                autofocus: true,
                obscureText: true,
                keyboardType: TextInputType.visiblePassword,
                decoration: InputDecoration(labelText: tr(first ? 'รหัสใหม่' : 'รหัส')),
                onSubmitted: (_) {
                  if (!first) go();
                },
              ),
              if (first)
                TextField(
                  controller: b,
                  obscureText: true,
                  decoration: InputDecoration(labelText: tr('ใส่รหัสอีกครั้ง')),
                  onSubmitted: (_) => go(),
                ),
              if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: const TextStyle(color: Colors.redAccent))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: go, child: Text(first ? 'ตั้งรหัส' : 'เข้า')),
          ],
        );
      },
    ),
  );
  if (ok == true && context.mounted) {
    AppLog.i('เข้าโหมดเซอร์วิส');
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ServicePage(hub: hub)));
  }
}

/// ตัวนับแตะ 7 ครั้ง (ใช้กับเลขเวอร์ชัน)
class SvcTap {
  static int _n = 0;
  static DateTime _at = DateTime(2000);
  static void tap(BuildContext context, DataHub hub) {
    final now = DateTime.now();
    if (now.difference(_at).inMilliseconds > 1500) _n = 0;
    _at = now;
    if (++_n >= 7) {
      _n = 0;
      openServiceMode(context, hub);
    }
  }
}

class ServicePage extends StatefulWidget {
  const ServicePage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  DataHub get hub => widget.hub;
  AppSettings get s => hub.settings;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: kToyota ? 7 : 8,
      child: Scaffold(
        backgroundColor: Ui.bg,
        appBar: AppBar(
          backgroundColor: Ui.panel,
          title: Text('${tr('โหมดเซอร์วิส')} · $kVersion'),
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(text: tr('ประวัติอัพเดท')),
            Tab(text: tr('ข้อมูลเครื่อง')),
            Tab(text: tr('การเชื่อมต่อ')),
            Tab(text: tr('แจ้งปัญหา')),
            Tab(text: tr('ขั้นสูง')),
            Tab(text: tr('ซีเรียล')),
            if (!kToyota) Tab(text: tr('พรีเซ็ต Honda')),
            Tab(text: tr('เครดิตข้อมูล')),
          ]),
        ),
        body: TabBarView(children: [
          const _History(),
          _Info(hub: hub),
          _Link(hub: hub),
          _Support(hub: hub),
          _Advanced(hub: hub),
          _Serial(hub: hub),
          if (!kToyota) ListenableBuilder(listenable: s, builder: (_, __) => ObdbPresetView(settings: s, top: kLivelog ? null : CvtSvcCard(hub: widget.hub))),
          const ObdbCreditView(),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- ข้อมูลเครื่อง (ใช้ซ้ำในไฟล์แจ้งปัญหา)
Future<List<(String, String)>> deviceRows(DataHub hub) async {
  final s = hub.settings;
  String logDir = '-';
  try {
    logDir = (await DataLogger.dir()).path;
  } catch (_) {}
  String dev = '';
  if (!kDesktop) {
    try {
      dev = await Native.deviceInfo();
    } catch (_) {}
  }
  final up = DateTime.now().difference(hub.openedAt);
  return [
    ('โปรแกรม', kDesktop ? 'Didislivelog OBD2 (Windows)' : 'Didissnap (Android)'),
    ('เวอร์ชัน', '$kVersion · build $kBuild'),
    ('ระบบ', '${Platform.operatingSystem} ${Platform.operatingSystemVersion}'),
    if (dev.isNotEmpty) ('เครื่อง', dev),
    ('CPU', '${Platform.numberOfProcessors} คอร์'),
    ('ภาษา', langEn.value ? 'English' : 'ไทย'),
    ('เปิดโปรแกรมมาแล้ว', '${up.inHours} ชม. ${up.inMinutes % 60} นาที'),
    ('แหล่งข้อมูล', s.source.name),
    if (kDesktop) ('ไดรเวอร์ J2534', s.j2534Dll.isEmpty ? '(เลือกเอง: OpenPort)' : s.j2534Dll),
    ('รถ (โปรไฟล์)', s.profiles[s.profCur]),
    ('โฟลเดอร์ log', logDir),
    ('Telemetry', '${s.teleOn ? 'เปิด' : 'ปิด'} · ${s.teleHost} · รถ ${s.teleCar} · ${hub.tele.status}'),
    ('บันทึก CSV', '${s.logOn} · ${s.logHz} ครั้ง/วิ'),
    ('รหัสเครื่อง', s.deviceId),
  ];
}

Widget _rows(List<(String, String)> rows) => ListView(padding: const EdgeInsets.all(12), children: [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 190, child: Text(r.$1, style: TextStyle(color: Ui.text3))),
            Expanded(child: SelectableText(r.$2, style: TextStyle(color: Ui.text, fontWeight: FontWeight.w600))),
          ]),
        ),
    ]);

// ---------------------------------------------------------------- 1. ประวัติอัพเดท
class _History extends StatefulWidget {
  const _History();
  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  List<(String, List<String>, List<String>)> _all = const [];
  String _q = '';
  bool? _en; // null = ตามภาษาแอป

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    String md;
    try {
      md = await rootBundle.loadString(kDesktop ? 'assets/changes_win.md' : 'assets/changes_android.md');
    } catch (_) {
      md = '';
    }
    final out = <(String, List<String>, List<String>)>[];
    for (final part in md.replaceAll('\r', '').split(RegExp(r'^## ', multiLine: true))) {
      if (part.trim().isEmpty) continue;
      final l = part.split('\n');
      final two = l.skip(1).join('\n').split(RegExp(r'^### EN\s*$', multiLine: true));
      List<String> items(String t) => [for (final x in t.split('\n')) if (x.trim().startsWith('-')) x.trim().substring(1).trim()];
      out.add((l.first.trim(), items(two.first), two.length > 1 ? items(two[1]) : const <String>[]));
    }
    if (mounted) setState(() => _all = out);
  }

  @override
  Widget build(BuildContext context) {
    final en = _en ?? langEn.value;
    final q = _q.toLowerCase();
    final list = [
      for (final v in _all)
        (v.$1, [for (final x in (en && v.$3.isNotEmpty ? v.$3 : v.$2)) if (q.isEmpty || x.toLowerCase().contains(q) || v.$1.contains(q)) x]),
    ].where((v) => v.$2.isNotEmpty).toList();
    final total = _all.fold<int>(0, (a, v) => a + v.$2.length);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Row(children: [
          Expanded(
            child: TextField(
              decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search), hintText: tr('ค้นหา เช่น K-Line, PIT, แผนที่')),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          const SizedBox(width: 10),
          SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('ไทย')), ButtonSegment(value: true, label: Text('EN'))],
            selected: {en},
            onSelectionChanged: (v) => setState(() => _en = v.first),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('${_all.length} ${tr('เวอร์ชัน')} · $total ${tr('รายการ')}', style: TextStyle(fontSize: 12, color: Ui.text3)),
        ),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.all(12), children: [
          for (final v in list) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Text(v.$1, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Ui.accent)),
            ),
            for (final x in v.$2)
              Padding(
                padding: const EdgeInsets.only(left: 8, bottom: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('•  ', style: TextStyle(color: Ui.text3)),
                  Expanded(child: SelectableText(x, style: TextStyle(color: Ui.text, height: 1.4))),
                ]),
              ),
          ],
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- 2. ข้อมูลเครื่อง
class _Info extends StatelessWidget {
  const _Info({required this.hub});
  final DataHub hub;
  @override
  Widget build(BuildContext context) => FutureBuilder<List<(String, String)>>(
        future: deviceRows(hub),
        builder: (_, sn) => sn.hasData ? _rows([for (final r in sn.data!) (tr(r.$1), r.$2)]) : const Center(child: CircularProgressIndicator()),
      );
}

// ---------------------------------------------------------------- 3. การเชื่อมต่อ
class _Link extends StatelessWidget {
  const _Link({required this.hub});
  final DataHub hub;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: hub,
        builder: (_, __) {
          final log = AppLog.recent;
          final kr = log.where((l) => l.contains('K rate')).toList();
          final kg = log.where((l) => l.contains('K gap')).toList();
          final ev = log.where((l) => l.contains('การเชื่อมต่อ:') || l.contains('J2534:') || l.contains('ELM')).toList();
          final ca = hub.connectedAt;
          String dur(Duration d) => '${d.inHours} ชม. ${d.inMinutes % 60} นาที ${d.inSeconds % 60} วิ';
          return ListView(padding: const EdgeInsets.all(12), children: [
            _rowsInline([
              ('สถานะ', '${hub.state.name}${hub.userOff ? ' (ตัดเอง)' : ''}'),
              ('ข้อความ', hub.message.isEmpty ? '-' : hub.message),
              ('ต่อติดมาแล้ว', ca == null ? '-' : dur(DateTime.now().difference(ca))),
              ('ต่อติด (ครั้ง)', '${hub.linkConnects}'),
              ('หลุดเอง (ครั้ง)', '${hub.linkDrops}'),
              ('K-Line ล่าสุด', kr.isEmpty ? '- (ใช้ OpenPort + K-Line สักพักจะขึ้น)' : kr.last.split('J2534: ').last),
              ('ช่วงเว้น K-Line', kg.isEmpty ? (hub.settings.svcKGap > 0 ? 'ล็อก ${hub.settings.svcKGap} ms' : '-') : kg.last.split('J2534: ').last),
            ]),
            const Divider(),
            Text(tr('เหตุการณ์การเชื่อมต่อล่าสุด'), style: TextStyle(fontWeight: FontWeight.w800, color: Ui.accent)),
            const SizedBox(height: 6),
            for (final l in ev.reversed.take(60))
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: SelectableText(l, style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: l.contains(' E ') ? Colors.redAccent : Ui.text2)),
              ),
            if (ev.isEmpty) Text(tr('ยังไม่มี'), style: TextStyle(color: Ui.text3)),
          ]);
        },
      );
}

Widget _rowsInline(List<(String, String)> rows) => Column(children: [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 190, child: Text(r.$1, style: TextStyle(color: Ui.text3))),
            Expanded(child: SelectableText(r.$2, style: TextStyle(color: Ui.text, fontWeight: FontWeight.w600))),
          ]),
        ),
    ]);

// ---------------------------------------------------------------- 4. ไฟล์แจ้งปัญหา (.zip)
class _Support extends StatefulWidget {
  const _Support({required this.hub});
  final DataHub hub;
  @override
  State<_Support> createState() => _SupportState();
}

class _SupportState extends State<_Support> {
  String _msg = '';
  bool _busy = false;
  String _last = '';

  Future<void> _make() async {
    setState(() {
      _busy = true;
      _msg = '';
    });
    try {
      final hub = widget.hub;
      final info = await deviceRows(hub);
      final n = DateTime.now();
      String two(int x) => x.toString().padLeft(2, '0');
      final stamp = '${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}';
      final a = Archive();
      void add(String name, String text) {
        final b = utf8.encode(text);
        a.addFile(ArchiveFile(name, b.length, b));
      }

      add('info.txt', [
        for (final r in info) '${r.$1}: ${r.$2}',
        'สถานะ: ${hub.state.name} · ${hub.message}',
        'ต่อติด ${hub.linkConnects} ครั้ง · หลุดเอง ${hub.linkDrops} ครั้ง',
      ].join('\n'));
      add('settings.json', const JsonEncoder.withIndent('  ').convert(hub.settings.dumpSafe()));
      add('app_log.txt', AppLog.all());
      final zip = ZipEncoder().encode(a);
      final name = 'didi_support_$stamp.zip';
      if (kDesktop) {
        final dir = await DataLogger.dir();
        final f = File('${dir.path}${Platform.pathSeparator}$name');
        await f.writeAsBytes(zip);
        _last = f.path;
        _msg = '${tr('บันทึกแล้ว')}: ${f.path}';
      } else {
        final d = await getTemporaryDirectory();
        final f = File('${d.path}/$name');
        await f.writeAsBytes(zip);
        final ok = await Native.saveToDownloads(f.path, name, 'application/zip');
        _msg = ok ? '${tr('บันทึกไว้ที่')} Download/$kDlFolder/$name' : tr('บันทึกไม่สำเร็จ');
      }
      AppLog.i('สร้างไฟล์แจ้งปัญหา $name');
    } catch (e) {
      _msg = '${tr('สร้างไฟล์ไม่สำเร็จ')}: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Text(tr('รวมข้อมูลไว้ส่งให้ช่วยดูปัญหา เป็นไฟล์ .zip ไฟล์เดียว'), style: TextStyle(color: Ui.text, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
            tr('ข้างในมี: ข้อมูลเครื่อง/เวอร์ชัน · ค่าตั้งทั้งหมด (ตัดรหัสผ่าน / token ออกแล้ว) · log เหตุการณ์ของโปรแกรม'),
            style: TextStyle(color: Ui.text3)),
        const SizedBox(height: 14),
        Row(children: [
          FilledButton.icon(
            onPressed: _busy ? null : _make,
            icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.archive_outlined),
            label: const Text('สร้างไฟล์แจ้งปัญหา'),
          ),
          if (kDesktop && _last.isNotEmpty) ...[
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: () => Process.start('explorer.exe', ['/select,', _last]),
              icon: const Icon(Icons.folder_open),
              label: const Text('เปิดโฟลเดอร์'),
            ),
          ],
        ]),
        if (_msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: SelectableText(_msg, style: TextStyle(color: Ui.text2))),
      ]);
}

// ---------------------------------------------------------------- 5. ขั้นสูง
class _Advanced extends StatefulWidget {
  const _Advanced({required this.hub});
  final DataHub hub;
  @override
  State<_Advanced> createState() => _AdvancedState();
}

class _AdvancedState extends State<_Advanced> {
  AppSettings get s => widget.hub.settings;

  Future<void> _changePin() async {
    final a = TextEditingController(), b = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('เปลี่ยนรหัสโหมดเซอร์วิส'),
        content: SizedBox(
          width: 340,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: a, obscureText: true, autofocus: true, decoration: InputDecoration(labelText: tr('รหัสใหม่'))),
            TextField(controller: b, obscureText: true, decoration: InputDecoration(labelText: tr('ใส่รหัสอีกครั้ง'))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, a.text == b.text && a.text.length >= 4 ? a.text : ''), child: const Text('บันทึก')),
        ],
      ),
    );
    if (r == null || !mounted) return;
    if (r.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('รหัสสองช่องไม่ตรงกัน หรือสั้นกว่า 4 ตัว'))));
      return;
    }
    s.setSvcPinHash(_hash(s, r));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('เปลี่ยนรหัสแล้ว'))));
  }

  Future<void> _reset() async {
    Future<bool> ask(String t, String m) async =>
        await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(t),
            content: Text(m),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
              FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: const Text('ล้างค่า')),
            ],
          ),
        ) ??
        false;
    if (!await ask(tr('ล้างค่าทั้งหมด?'), tr('ค่าตั้ง รถ หน้าจอ รหัสเซอร์วิส จะกลับเป็นค่าโรงงาน (ไฟล์ log / รอบสนาม ไม่ถูกลบ) แล้วโปรแกรมจะปิดตัว'))) return;
    if (!await ask(tr('ยืนยันอีกครั้ง'), tr('ย้อนกลับไม่ได้ — ล้างจริงไหม?'))) return;
    AppLog.i('ล้างค่าโรงงาน (โหมดเซอร์วิส)');
    await widget.hub.disconnectUser();
    await s.factoryReset();
    exit(0);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (_, __) => ListView(padding: const EdgeInsets.all(12), children: [
          if (kDesktop) ...[
            Text('OpenPort / J2534', style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
            SwitchListTile(
              title: const Text('log J2534 ละเอียด (ทุกคำขอ)'),
              subtitle: const Text('ไว้ไล่ปัญหาอ่านค่าไม่ขึ้น · log จะยาวมาก ปิดเมื่อเสร็จ · มีผลตอนต่อใหม่'),
              value: s.svcJ2534Verbose,
              onChanged: (v) => s.svcJ2534Verbose = v,
            ),
            ListTile(
              title: const Text('ช่วงเว้นระหว่างคำขอ K-Line'),
              subtitle: const Text('อัตโนมัติ = เริ่ม 55 ms แล้วลดเองถ้ากล่องตอบทัน · ล็อกค่า = ใช้ค่านั้นตลอด (กล่องบางรุ่นหลุดถ้าเร็วเกิน)'),
              trailing: DropdownButton<int>(
                value: const [0, 12, 20, 30, 40, 55, 80].contains(s.svcKGap) ? s.svcKGap : 0,
                items: [
                  for (final g in const [0, 12, 20, 30, 40, 55, 80])
                    DropdownMenuItem(value: g, child: Text(g == 0 ? tr('อัตโนมัติ') : '$g ms')),
                ],
                onChanged: (v) => s.svcKGap = v ?? 0,
              ),
            ),
            const Divider(),
          ],
          if ((kLivelog || kLauncher) && !kDesktop) ...[
            Text(tr('หน้าจับเวลา'), style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
            SwitchListTile(
              title: const Text('จับเวลารอบสนาม (GPS)'),
              subtitle: const Text('เปิด = มีหน้าจอแข่ง (Lap Time / Predictive / Best) และโหมด "สนาม GPS" ในหน้าออกตัว · ปิด = เหลือแค่จับเวลาออกตัว'),
              value: s.svcLapOn,
              onChanged: (v) {
                s.svcLapOn = v;
                if (!v) widget.hub.lap.lapMode = false;
              },
            ),
            Text(tr('ฟีเจอร์เพิ่ม'), style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
            SwitchListTile(
              title: const Text('ผู้ช่วยเตือน (พูดภาษาไทย)'),
              subtitle: const Text('เปิด = มีเมนู "ผู้ช่วยเตือน" ในทริป / เตือน · ปิด = ซ่อนเมนูและหยุดพูดเตือน'),
              value: s.svcAssistOn,
              onChanged: (v) => s.svcAssistOn = v,
            ),
            const Divider(),
          ],
          if (!kToyota) ...[
            Text(tr('ไฟของรถ'), style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
            ListTile(
              leading: Icon(Icons.highlight_outlined, color: Ui.accent),
              title: const Text('ไฟเลี้ยว / ไฟหน้า ของรถ'),
              subtitle: Text(s.lampCar.isEmpty ? 'ปิดอยู่ · โชว์ไฟเลี้ยว ไฟหรี่ ต่ำ สูง เบรกมือ บนหน้าเกจและหน้าหลัก (รถ Honda ที่ใช้ CAN)' : '${tr('เปิดอยู่')}: ${lampPreset(s.lampCar)?.name ?? s.lampCar}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LampsPage(hub: widget.hub))),
            ),
            const Divider(),
          ],
          if (kLauncher && !kDesktop) ...[
            Text(tr('จอเสริม'), style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
            ListTile(
              leading: Icon(Icons.usb, color: Ui.accent),
              title: const Text('อัปโหลดเฟิร์มแวร์จอ CYD 2.8"'),
              subtitle: const Text('เสียบสาย USB จากจอ CYD เข้าเครื่องนี้ · โหลดตัวล่าสุดให้ หรือเลือกไฟล์ .bin เอง'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CydFlashPage(hub: widget.hub))),
            ),
            const Divider(),
          ],
          if (!kDesktop) ...[
            Text(tr('หน้าตาเพิ่ม (ทดลอง)'), style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
            SwitchListTile(
              title: const Text('หน้าเกจดำส้ม (Race sweep / HUD) + ลูกเล่น'),
              subtitle: const Text('เปิด = มี 2 หน้าเกจใหม่ในรายการหน้าปัด และเมนู "ลูกเล่นหน้าเกจดำส้ม" ใน หน้าปัด (เลือกลูกเล่นทีละอย่าง) · ปิด = ซ่อนทั้งหมด'),
              value: s.svcOrangeOn,
              onChanged: (v) => s.svcOrangeOn = v,
            ),
            SwitchListTile(
              title: const Text('หน้าเกจอนิเมะ (ตัวละคร / 3D / มังงะ)'),
              subtitle: const Text('เปิด = มีหน้าเกจอนิเมะในรายการหน้าปัด · กดค้างที่ตัวละครเพื่อใส่รูป / โมเดล และเลือกลูกเล่น · ปิด = ซ่อน (ของที่ใส่ไว้ไม่หาย)'),
              value: s.svcAnimeOn,
              onChanged: (v) => s.svcAnimeOn = v,
            ),
            // ตั้งค่าได้จากตรงนี้เลย ไม่ต้องออกไปหาในหน้าปัด
            if (s.svcAnimeOn && kLauncher)
              ListTile(
                contentPadding: const EdgeInsets.only(left: 32, right: 16),
                leading: Icon(Icons.checkroom_outlined, color: Ui.accent),
                title: const Text('แต่งตัวละครพิกเซล'),
                subtitle: const Text('ชุด · ผม · ของแต่ง · สี · ท่าเต้น'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PixelSetupPage(hub: widget.hub))),
              ),
            if (s.svcAnimeOn && kLauncher)
              ListTile(
                contentPadding: const EdgeInsets.only(left: 32, right: 16),
                leading: Icon(Icons.accessibility_new, color: Ui.accent),
                title: const Text('ท่าทางตัวละคร 3D'),
                subtitle: const Text('เปิด / ปิดทีละท่า · ลองดูท่า · ใส่ไฟล์ท่า .vrma'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => A3dActsPage(hub: widget.hub))),
              ),
            if (s.svcAnimeOn)
              for (final (id, name) in [if (kLauncher) ('a3d', 'ตัวละคร 3D (.vrm)'), ('avn', 'ตัวละคร + กล่องข้อความ'), ('amanga', 'หน้ามังงะ')])
                ListTile(
                  contentPadding: const EdgeInsets.only(left: 32, right: 16),
                  leading: Icon(id == 'a3d' ? Icons.view_in_ar_outlined : Icons.face_retouching_natural_outlined, color: Ui.accent),
                  title: Text(name),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AnimeSetupPage(id: id, hub: widget.hub))),
                ),
            if (kLauncher) ...[
              SwitchListTile(
                title: const Text('รถ 3D (ธีมหน้าหลัก + หน้าเกจ)'),
                subtitle: const Text('เปิด = นำเข้าไฟล์ Didi Monitor แล้วมีธีม "รถ 3D" ใน ธีมหน้าปัด และหน้าเกจเพิ่ม · ใช้แรงเครื่องมากกว่าหน้าปกติ · ปิด = ซ่อน (ไฟล์ที่ใส่ไว้ไม่หาย)'),
                value: s.svcDrive3dOn,
                onChanged: (v) => s.svcDrive3dOn = v,
              ),
              if (s.svcDrive3dOn) DriveSetup(s: s),
            ],
            SwitchListTile(
              title: const Text('เมนูแบบการ์ด (GAUGES / TOOLS)'),
              subtitle: const Text('เปิด = ปุ่ม MENU เปิดเมนูการ์ดเลื่อน (สลับกลับเป็นแบบรายการได้ที่มุมขวาบน) · ปิด = เมนูรายการเดิม'),
              value: s.svcCarouselOn,
              onChanged: (v) {
                s.svcCarouselOn = v;
                if (v) s.menuCarousel = true;
              },
            ),
            const Divider(),
          ],
          Text(tr('การเชื่อมต่อ'), style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
          ListTile(
            title: const Text('เชื่อมต่อใหม่ทันที'),
            subtitle: const Text('ปิดสาย/พอร์ตแล้วเปิดใหม่ (เหมือนถอดเสียบ)'),
            trailing: OutlinedButton(onPressed: widget.hub.connectUser, child: const Text('ต่อใหม่')),
          ),
          const Divider(),
          Text(tr('โหมดเซอร์วิส'), style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
          ListTile(
            title: const Text('เปลี่ยนรหัสโหมดเซอร์วิส'),
            trailing: OutlinedButton(onPressed: _changePin, child: const Text('เปลี่ยน')),
          ),
          const Divider(),
          ListTile(
            title: const Text('ล้างค่าทั้งหมด (ค่าโรงงาน)', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w800)),
            subtitle: const Text('ค่าตั้งทั้งหมดกลับเป็นค่าเริ่มต้น · ไฟล์ log / รอบสนามยังอยู่ · ต้องเปิดโปรแกรมใหม่'),
            trailing: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent, side: const BorderSide(color: Colors.redAccent)),
              onPressed: _reset,
              child: const Text('ล้างค่า'),
            ),
          ),
        ]),
      );
}

// ---------------------------------------------------------------- 6. ซีเรียล (เตรียมไว้)
class _Serial extends StatelessWidget {
  const _Serial({required this.hub});
  final DataHub hub;
  @override
  Widget build(BuildContext context) {
    final id = hub.settings.deviceId;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(tr('รหัสเครื่องนี้'), style: TextStyle(color: Ui.text3)),
      const SizedBox(height: 4),
      Row(children: [
        SelectableText(id, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontFamily: Ui.numFont, letterSpacing: 2, color: Ui.text)),
        const SizedBox(width: 10),
        IconButton(
          tooltip: tr('คัดลอก'),
          icon: const Icon(Icons.copy),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: id));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('คัดลอกแล้ว'))));
          },
        ),
      ]),
      const SizedBox(height: 16),
      _rowsInline([
        ('สถานะซีเรียล', 'ยังไม่เปิดใช้ระบบซีเรียล'),
        ('หมายเหตุ', 'รหัสเครื่องสุ่มครั้งแรกที่เปิดโปรแกรม · ล้างค่าโรงงานแล้วจะได้รหัสใหม่'),
      ]),
    ]);
  }
}
