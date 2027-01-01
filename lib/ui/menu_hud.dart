part of 'settings_page.dart';

// ======================================================================
//  เมนูแบบ Racing HUD (แบบ 3) + เลือกสีหลักได้
// ======================================================================
const List<Color> kMenuColors = [
  Color(0xFFFF7A00), Color(0xFFFF3D8B), Color(0xFF20D4FF), Color(0xFF3DFF6E),
  Color(0xFFFFD200), Color(0xFFFF2A3A), Color(0xFFB05CFF), Color(0xFFF2F2F2),
];

ThemeData _menuTheme(Color a) => ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(seedColor: a, brightness: Brightness.dark, primary: a),
      scaffoldBackgroundColor: const Color(0xFF070707),
      appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF0E0E0E)),
    );

class HudMenuPage extends StatefulWidget {
  const HudMenuPage({super.key, required this.settings, required this.hub, this.onGauge, this.curPage});
  final AppSettings settings;
  final DataHub hub;
  /// เมนูแบบการ์ด: แตะหน้าปัดในแท็บ GAUGES → ปิดเมนูแล้วไปหน้านั้น
  final ValueChanged<String>? onGauge;
  final String? curPage;
  @override
  State<HudMenuPage> createState() => _HudMenuPageState();
}

class _HudMenuPageState extends State<HudMenuPage> {
  Timer? _t;
  int _csv = 0;

  @override
  void initState() {
    super.initState();
    _count();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _count() async {
    try {
      final n = (await DataLogger.logs()).length;
      if (mounted) setState(() => _csv = n);
    } catch (_) {}
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  AppSettings get s => widget.settings;
  DataHub get hub => widget.hub;

  void _open(String title, Widget Function() body) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AnimatedBuilder(
        animation: s,
        builder: (_, __) {
          final a = Color(s.menuColor);
          return Theme(
            data: _menuTheme(a),
            child: Scaffold(
              appBar: AppBar(
                toolbarHeight: 56,
                shape: Border(top: BorderSide(color: a, width: 4)),
                title: Text(title.toUpperCase(),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, letterSpacing: 1)),
              ),
              body: body(),
            ),
          );
        },
      ),
    ));
  }

  /// หน้าที่มีหลายแท็บ (เช่น หน้าปัด | รูปพื้นหลัง | เกียร์ | ปรับค่า)
  void _openTabs(String title, List<(String, Widget Function())> tabs) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AnimatedBuilder(
        animation: s,
        builder: (_, __) {
          final a = Color(s.menuColor);
          return Theme(
            data: _menuTheme(a),
            child: DefaultTabController(
              length: tabs.length,
              child: Scaffold(
                appBar: AppBar(
                  toolbarHeight: 56,
                  shape: Border(top: BorderSide(color: a, width: 4)),
                  title: Text(title.toUpperCase(),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, letterSpacing: 1)),
                  bottom: TabBar(
                    indicatorColor: a,
                    labelColor: a,
                    labelStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    tabs: [for (final t in tabs) Tab(text: tr(t.$1))],
                  ),
                ),
                body: TabBarView(children: [for (final t in tabs) t.$2()]),
              ),
            ),
          );
        },
      ),
    ));
  }

  void _openDisplay() => _openTabs('หน้าปัด', [
        ('หน้าปัด', () => DisplayTab(settings: s, hub: hub)),
        if (!kDesktop && !kLivelog) ('รูปพื้นหลัง', () => PicturesTab(settings: s, hub: hub)),
        if (!kDesktop) ('เกียร์', () => GearTab(settings: s, hub: hub)),
        ('ปรับค่า', () => CalTab(settings: s, hub: hub)),
      ]);

  /// เมนู 09: อัปเดตแอป + ส่ง log ปัญหา
  void _toolsDialog() {
    final u = hub.updater;
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final a = Color(s.menuColor);
        Widget big(IconData ic, String t, String sub, VoidCallback on) => Expanded(
              child: Material(
                color: const Color(0xFF161616),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(4)),
                  side: BorderSide(color: Color(0xFF2A2A2A)),
                ),
                child: InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    on();
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(ic, color: a, size: 34),
                      const SizedBox(height: 14),
                      Text(t, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
                      Text(sub, style: const TextStyle(fontSize: 13, color: Color(0xFF9A9A9A))),
                    ]),
                  ),
                ),
              ),
            );
        return Theme(
          data: _menuTheme(a),
          child: AlertDialog(
            title: const Text('อัปเดต / log'),
            content: SizedBox(
              width: s.source == SourceType.c3 ? 820 : 560,
              child: Row(children: [
                big(Icons.system_update_alt, u.hasNew ? 'อัปเดต! ${verName(u.latest)}' : 'อัปเดตแอป',
                    'ตอนนี้ $kVersion', _updateDialog),
                if (s.source == SourceType.c3) ...[
                  const SizedBox(width: 12),
                  big(Icons.memory, 'เฟิร์มแวร์ Superlink',
                      hub.c3ota.fwVer.isEmpty ? 'ต่อ Superlink ก่อน' : 'ตอนนี้ ${hub.c3ota.fwVer}',
                      () => _open('อัปเดตเฟิร์มแวร์ Superlink',
                          () => ListView(padding: const EdgeInsets.only(bottom: 24), children: [_C3OtaSection(hub: hub)]))),
                ],
                const SizedBox(width: 12),
                big(Icons.bug_report_outlined, 'ส่ง log ปัญหา', 'ดู / บันทึกไว้ส่งให้ช่วยดู', _logDialog),
              ]),
            ),
            actions: [
              if (kDesktop)
                TextButton(
                  onPressed: () => showUiThemeDialog(context, s),
                  child: const Text('หน้าตาโปรแกรม (ขั้นสูง)'),
                ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด')),
            ],
          ),
        );
      },
    );
  }

  void _pickColor() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AnimatedBuilder(
        animation: s,
        builder: (ctx, _) {
          final a = Color(s.menuColor);
          final hsv = HSVColor.fromColor(a);
          return Theme(
            data: _menuTheme(a),
            child: AlertDialog(
              title: const Text('สีเมนู'),
              content: SizedBox(
                width: 460,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    for (final c in kMenuColors)
                      InkWell(
                        onTap: () => s.menuColor = c.toARGB32(),
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.toARGB32() == s.menuColor ? Colors.white : Colors.transparent, width: 3),
                          ),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  const Text('เลือกเอง'),
                  Container(
                    height: 14,
                    margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(7),
                      gradient: LinearGradient(colors: [
                        for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h % 360.0, 0.9, 1).toColor(),
                      ]),
                    ),
                  ),
                  Slider(
                    min: 0,
                    max: 359,
                    value: hsv.hue.clamp(0, 359),
                    onChanged: (h) => s.menuColor = HSVColor.fromAHSV(1, h, hsv.saturation < 0.15 ? 0.85 : hsv.saturation, 1).toColor().toARGB32(),
                  ),
                  const Text('ความสด (ซ้าย = ขาว)'),
                  Slider(
                    min: 0,
                    max: 1,
                    value: hsv.saturation,
                    onChanged: (v) => s.menuColor = HSVColor.fromAHSV(1, hsv.hue, v, 1).toColor().toARGB32(),
                  ),
                ]),
              ),
              actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('เสร็จ'))],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([s, hub.c3pair, hub.updater]),
      builder: (context, _) {
        final a = Color(s.menuColor);
        final conn = hub.state == LinkState.connected;
        final src = switch (s.source) {
          SourceType.demo => 'DEMO',
          SourceType.btElm => 'BT',
          SourceType.wifiElm => 'WIFI',
          SourceType.esp32 => 'ESP32',
          SourceType.c3 => 'Superlink',
          SourceType.comElm => 'USB',
          SourceType.j2534 => 'OpenPort',
        };
        final fa = s.live('fuelA'), fk = s.live('fuelKmA');
        final avg = fa > 0.02 && fk > 0.2 ? ' · ${(fk / fa).toStringAsFixed(1)} km/L' : '';
        var nCust = 0;
        for (var k = 0; k < AppSettings.nCustom; k++) {
          if (s.customPid(k).valid) nCust++;
        }
        final rec = s.logOn && conn;
        final cards = <(String, String, IconData, VoidCallback)>[
          ('การเชื่อมต่อ', hub.fwWarnings.isNotEmpty ? '⚠ ${hub.fwWarnings.first}' : '$src · ${tr(conn ? 'ต่อแล้ว' : 'ยังไม่ต่อ')}${!kDesktop && s.cydLink ? ' · CYD' : ''}', Icons.wifi_tethering,
              () => _open('การเชื่อมต่อ', () => ConnectionTab(settings: s, hub: hub))),
          ('หน้าปัด', kDesktop ? '${s.pages.length} ${tr('หน้า')} · ${tr('หน่วย')} · ${tr('ปรับค่า')}' : 'redline ${s.redline} · ${s.pages.length} ${tr('หน้า')}${kLivelog ? '' : ' · ${tr('รูป')}'} · ${tr('เกียร์')}', Icons.speed, _openDisplay),
          if (!kDesktop) ('ทริป / เตือน', 'A ${s.live('tripA').toStringAsFixed(1)} km$avg', Icons.warning_amber_rounded,
              () => _open('ทริป / เตือน', () => TripAlertTab(settings: s, hub: hub))),
          ('บันทึก CSV', '$_csv ${tr('ไฟล์')} · ${s.logOn ? '${s.logHz} Hz' : tr('ปิด')}', Icons.table_chart_outlined,
              () => _open('บันทึก CSV', () => LogTab(settings: s, hub: hub))),
          if (!kDesktop) ('รถ / สำรอง', (langEn.value ? 'Cars: ${s.profiles.length} · using ${s.profiles[s.profCur]}' : '${s.profiles.length} คัน · ใช้ ${s.profiles[s.profCur]}'), Icons.directions_car_outlined,
              () => _open('รถ / สำรอง', () => ProfileTab(settings: s))),
          (kToyota ? 'Custom PID' : kLivelog ? 'Custom PID / Honda' : kDesktop ? 'Custom PID / Honda' : 'Custom PID',
              '${(kDesktop || kLivelog) && !kToyota ? 'Honda ${s.hondaSel.length} ${tr('ค่า')} · ' : ''}${nCust == 0 ? 'Custom ยังไม่ได้ตั้ง' : 'Custom $nCust ${tr('ช่อง')}'}${s.cvtTempOn ? ' · CVT' : ''}', Icons.tune,
              () => _open(kToyota ? 'Custom PID' : kLivelog ? 'Custom PID / Honda' : kDesktop ? 'Custom PID / Honda / CVT' : 'Custom PID / CVT', () => CustomPidTab(settings: s, hub: hub))),
          if (!kDesktop) ('เปิดอัตโนมัติ', s.autoWake ? 'จอรถตื่น · เปิด' : (s.autoBoot || s.autoPower || s.autoBt || s.autoBle ? 'เปิดอยู่' : 'ปิด'), Icons.power_settings_new,
              () => _open('เปิดอัตโนมัติ', () => AutoStartTab(settings: s))),
          if (!kLivelog) (kDesktop ? 'โลโก้' : 'โลโก้ / เสียง',
              kDesktop
                  ? 'Didislivelog · ${tr('โลโก้ของฉัน')} ${tr(s.myLogoOn && s.myLogoPath.isNotEmpty ? 'เปิด' : 'ปิด')}'
                  : '${switch (s.bootMode) { 3 => 'DIDIS', 4 => 'โลโก้ของฉัน', 2 => 'OYT สุ่ม', 1 => 'คลิป', _ => 'ไม่มีโลโก้' }} · ${KeySound.builtIn[s.keySound.clamp(0, KeySound.builtIn.length - 1)].$1}',
              Icons.auto_awesome, () => _open(kDesktop ? 'โลโก้' : 'โลโก้ / เสียง', () => DisplayTab(settings: s, hub: hub, logoFirst: true))),
          ('อัปเดต / log', hub.updater.hasNew ? 'มีเวอร์ชันใหม่ ${verName(hub.updater.latest)}' : '$kVersion · ส่ง log ปัญหา',
              hub.updater.hasNew ? Icons.new_releases_outlined : Icons.system_update_alt, _toolsDialog),
        ];
        final small = <(String, VoidCallback)>[
          if (!kDesktop && s.svcCarouselOn) ('เมนูแบบการ์ด', () => s.menuCarousel = true),
          if (kLivelog) ('ตั้งค่าครั้งแรก', () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LivelogSetupPage(hub: hub)))),
          if (!kDesktop) ('ส่ง log ไปคอม', () => showExportLogs(context)),
          if ((kLivelog || kLauncher) && !kToyota) ('สแกนค่า Honda', () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HondaScanPage(hub: hub)))),
          ('โค้ดเครื่องยนต์', () => _open('โค้ดเครื่องยนต์ (DTC)', () => DtcTab(hub: hub))),
          if (kLauncher) ('จอ ESP32', () => _open('จอ ESP32', () => Esp32Tab(settings: s, hub: hub))),
          if (kDesktop && kLicenseOn) ('สิทธิ์ใช้งาน / บัญชี', () => showLicenseManage(context, s)),
          ('คู่มือ', () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => Theme(data: _menuTheme(Color(s.menuColor)), child: const HelpPage())))),
        ];
        if (s.carouselOn) return _carousel(a, conn, src, cards, small.where((b) => b.$1 != 'เมนูแบบการ์ด').toList());
        return Theme(
          data: _menuTheme(a),
          child: Scaffold(
            backgroundColor: const Color(0xFF070707),
            body: Column(children: [
              Container(height: 6, color: a),
              SizedBox(
                height: 84,
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Material(
                    color: const Color(0xFF0E0E0E),
                    child: InkWell(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: const SizedBox(width: 84, child: Icon(Icons.chevron_left, size: 40)),
                    ),
                  ),
                  const VerticalDivider(width: 1, color: Color(0xFF1E1E1E)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('SETTINGS', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, letterSpacing: 2, height: 1)),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => SvcTap.tap(context, hub),   // แตะ 7 ครั้ง = โหมดเซอร์วิส
                        child: Text(kToyota ? 'DIDISLIVELOG_T OBD2 · $kVersion' : kDesktop || kLivelog ? 'DIDISLIVELOG OBD2 · $kVersion' : '${kAppName.toUpperCase()} · OBD2 GAUGE · $kVersion',
                            style: const TextStyle(fontSize: 13, color: Color(0xFF8A8A8A), letterSpacing: 1)),
                      ),
                    ]),
                  ),
                  const Spacer(),
                  if (!kDesktop) _hdr('CAR', s.profiles[s.profCur].toUpperCase(), a,
                      () => _open('รถ / สำรอง', () => ProfileTab(settings: s))),
                  _hdr('LINK', conn ? '$src · OK' : src, conn ? kGreen : kAmber, () {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text(hub.message.isEmpty ? '-' : hub.message)));
                  }),
                  if (!kDesktop) _hdr('SPEED', const ['OBD', 'GPS', 'AUTO'][s.speedSrc.clamp(0, 2)],
                      s.speedSrc == 0 ? Colors.white : kGreen, () async {
                    final n = (s.speedSrc + 1) % 3;
                    if (n != 0) await Native.gpsPermission();
                    s.speedSrc = n;
                    if (!mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(
                          content: Text(const ['ความเร็ว: OBD (ค่าจากรถ)', 'ความเร็ว: GPS (ไม่มีสัญญาณ → OBD)', 'ความเร็ว: AUTO (OBD + GPS ปรับให้ตรง / OBD หลุด → GPS)'][n])));
                  }),
                  _hdr('LOG', rec ? '● REC' : (s.logOn ? 'รอต่อรถ' : 'OFF'), rec ? const Color(0xFFFF4A55) : const Color(0xFF8A8A8A),
                      () => s.logOn = !s.logOn),
                  _hdr('ภาษา', langEn.value ? 'EN' : 'ไทย', Colors.white, () {
                    s.langEn = !s.langEn;
                    langEn.value = s.langEn;
                  }),
                  _hdr('สี', '', a, _pickColor, swatch: a),
                ]),
              ),
              const Divider(height: 1, color: Color(0xFF1E1E1E)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                  child: LayoutBuilder(builder: (context, box) {
                    final cols = box.maxWidth > 900 ? 4 : (box.maxWidth > 560 ? 3 : 2);
                    final rows = (cards.length / cols).ceil();
                    final h = ((box.maxHeight - (rows - 1) * 12) / rows).clamp(120.0, 260.0);
                    return GridView.count(
                      crossAxisCount: cols,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: (box.maxWidth - (cols - 1) * 12) / cols / h,
                      children: [
                        for (var i = 0; i < cards.length; i++) _card(i + 1, cards[i], a),
                      ],
                    );
                  }),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: Row(children: [
                  for (final b in small)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Material(
                          color: const Color(0xFF161616),
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(14), bottomLeft: Radius.circular(14), bottomRight: Radius.circular(4)),
                            side: BorderSide(color: Color(0xFF262626)),
                          ),
                          child: InkWell(
                            onTap: b.$2,
                            child: SizedBox(
                              height: 52,
                              child: Center(child: Text(b.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                            ),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }

  /// log ปัญหา: ดูล่าสุด + บันทึกลง Download ไว้ส่งให้ช่วยดู
  void _logDialog() {
    AppLog.i('เปิดหน้า log');
    showDialog<void>(
      context: context,
      builder: (ctx) => Theme(
        data: _menuTheme(Color(s.menuColor)),
        child: StatefulBuilder(
          builder: (ctx, set) {
            final lines = AppLog.recent.reversed.take(60).toList();
            return AlertDialog(
              title: const Text('log ปัญหา'),
              content: SizedBox(
                width: 900,
                height: 420,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Text('เจอปัญหาตอนไหน กด "บันทึกลง Download" แล้วส่งไฟล์ให้ช่วยดูได้เลย (ไม่มี token / รหัสในไฟล์)',
                      style: TextStyle(fontSize: 13, color: Colors.white60)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Container(
                      color: const Color(0xFF0E0E0E),
                      padding: const EdgeInsets.all(8),
                      child: ListView(children: [
                        for (final l in lines)
                          Text(l,
                              style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  color: l.contains(' E ') ? const Color(0xFFFF6B76) : Colors.white70)),
                      ]),
                    ),
                  ),
                ]),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    AppLog.clear();
                    set(() {});
                  },
                  child: const Text('ล้าง log'),
                ),
                FilledButton.icon(
                  icon: const Icon(Icons.download),
                  label: const Text('บันทึกลง Download'),
                  onPressed: () async {
                    final dev = await Native.deviceInfo();
                    final cps = [for (var k = 0; k < AppSettings.nCustom; k++) s.customPid(k)].where((c) => c.valid).map((c) => '${c.label}=${c.hdr}/${c.cmd}').join(', ');
                    final head = [
                      'Didissnap log',
                      'version: $kVersion (build $kBuild)',
                      'เครื่อง: $dev',
                      'แหล่งข้อมูล: ${s.source.name} · สถานะ: ${hub.state.name} · ${hub.message}',
                      'รถ: ${s.profiles[s.profCur]} (${s.profiles.length} คัน)',
                      'ส่งค่า CYD: ${s.cydLink} (${hub.cyd.status}) · บันทึก CSV: ${s.logOn} · GPS ชดเชย: ${s.speedCalMode} ${(s.speedCal * 100 - 100).toStringAsFixed(1)}%',
                      'เปิดอัตโนมัติ: boot=${s.autoBoot} wake=${s.autoWake} power=${s.autoPower} bt=${s.autoBt} ble=${s.autoBle}',
                      'Custom PID: ${cps.isEmpty ? '-' : cps}',
                      'หน้า: ${s.pages.join(',')}',
                      '-' * 40,
                    ].join('\n');
                    final d = await getTemporaryDirectory();
                    final n = DateTime.now();
                    String two(int x) => x.toString().padLeft(2, '0');
                    final name = 'didissnap_log_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}.txt';
                    final f = File('${d.path}/$name');
                    // บันทึกเหตุการณ์ฝั่ง Android (หน้าเปิดอัตโนมัติ: จอค้าง / แอปถูกปิด / เปิดซ้ำ) ใส่หัวไฟล์ด้วย
                    var ev = '';
                    if (!kDesktop) {
                      final st = await Native.bleAutoStatus();
                      ev = '${st['log'] ?? ''}';
                    }
                    await f.writeAsString('$head\n'
                        '${ev.isEmpty ? '' : '=== บันทึกเหตุการณ์ (ล่าสุดอยู่บน) ===\n$ev\n${'-' * 40}\n'}'
                        '${AppLog.all()}');
                    final ok = await Native.saveToDownloads(f.path, name, 'text/plain');
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(ok ? 'บันทึกไว้ที่ Download/$kDlFolder/$name' : 'บันทึกไม่สำเร็จ')));
                    }
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _updateDialog() {
    final u = hub.updater;
    if (!u.busy && u.status.isEmpty) u.check();
    final tok = TextEditingController(text: s.ghToken);
    showDialog<void>(
      context: context,
      builder: (ctx) => Theme(
        data: _menuTheme(Color(s.menuColor)),
        child: ListenableBuilder(
          listenable: Listenable.merge([u, s]),
          builder: (ctx, _) => AlertDialog(
            title: const Text('อัปเดตแอป'),
            content: SizedBox(
              width: 520,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('เวอร์ชันนี้: $kVersion'),
                Text(u.latest > 0 ? 'ล่าสุดบน GitHub: ${verName(u.latest)}' : 'ล่าสุดบน GitHub: -'),
                const SizedBox(height: 6),
                Text(u.status, style: TextStyle(color: u.hasNew ? kGreen : Colors.white70, fontWeight: FontWeight.w700)),
                if (u.progress >= 0) Padding(padding: const EdgeInsets.only(top: 8), child: LinearProgressIndicator(value: u.progress)),
                if (u.hasNew && u.notes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('มีอะไรใหม่ใน ${verName(u.latest)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: SingleChildScrollView(child: Text(u.notes, style: const TextStyle(fontSize: 13, height: 1.4))),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: tok,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: tr('GitHub token (สำหรับ repo ส่วนตัว)'),
                    hintText: 'github_pat_...',
                    isDense: true,
                  ),
                  onChanged: (v) => s.ghToken = v,
                ),
                const SizedBox(height: 4),
                const Text('token เก็บในเครื่องนี้เท่านั้น ไม่อยู่ในไฟล์ APK และไม่ถูกสำรองลงไฟล์ .zip',
                    style: TextStyle(fontSize: 12, color: Colors.white54)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('เช็กเองตอนเปิดแอป'),
                  value: s.updateAuto,
                  onChanged: (v) => s.updateAuto = v,
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: u.busy ? null : () => u.check(), child: const Text('เช็กอีกครั้ง')),
              FilledButton(
                onPressed: u.busy || u.assetApi.isEmpty ? null : u.downloadAndInstall,
                child: Text(u.hasNew ? 'โหลด + ติดตั้ง ${verName(u.latest)}' : 'โหลดตัวล่าสุด'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// เมนูแบบการ์ดเลื่อน (GAUGES = หน้าปัด · TOOLS = เมนูตั้งค่าเดิมทุกอัน)
  Widget _carousel(Color a, bool conn, String src, List<(String, String, IconData, VoidCallback)> cards, List<(String, VoidCallback)> small) {
    final rpm = conn ? '${hub.data.rpm.round()} rpm' : 'OFFLINE';
    final ids = s.pages;
    final gauges = [
      for (final id in ids)
        () {
          final (t, sub, ic) = gaugeCardInfo(id);
          return CarouselItem(t, sub, ic, () {
            Navigator.of(context).maybePop();
            widget.onGauge?.call(id);
          }, chip: rpm);
        }(),
    ];
    IconData icOf(String t) => switch (t) {
          'ตั้งค่าครั้งแรก' => Icons.flag_circle_outlined,
          'ส่ง log ไปคอม' => Icons.send_to_mobile,
          'สแกนค่า Honda' => Icons.manage_search,
          'โค้ดเครื่องยนต์' => Icons.car_repair,
          'จอ ESP32' => Icons.developer_board,
          'คู่มือ' => Icons.menu_book_outlined,
          _ => Icons.chevron_right,
        };
    final tools = [
      for (final c in cards) CarouselItem(c.$1, c.$2, c.$3, c.$4, thai: true),
      for (final b in small) CarouselItem(b.$1, '', icOf(b.$1), b.$2, thai: true),
      CarouselItem('ความเร็ว', const ['OBD (ค่าจากรถ)', 'GPS', 'AUTO (OBD + GPS)'][s.speedSrc.clamp(0, 2)], Icons.gps_fixed, () async {
        final n = (s.speedSrc + 1) % 3;
        if (n != 0) await Native.gpsPermission();
        s.speedSrc = n;
      }, thai: true),
      CarouselItem('ภาษา', langEn.value ? 'EN · แตะ = ไทย' : 'ไทย · แตะ = EN', Icons.translate, () {
        s.langEn = !s.langEn;
        langEn.value = s.langEn;
      }, thai: true),
      CarouselItem('สีเมนู', 'เปลี่ยนสีหลักของเมนู', Icons.palette_outlined, _pickColor, thai: true),
    ];
    final cur = widget.curPage == null ? 0 : ids.indexOf(widget.curPage!);
    return Theme(
      data: _menuTheme(a),
      child: CarouselMenu(
        accent: a,
        gauges: gauges,
        tools: tools,
        initialGauge: cur < 0 ? 0 : cur,
        onBack: () => Navigator.of(context).maybePop(),
        onTitleTap: () => SvcTap.tap(context, hub),   // แตะ 7 ครั้ง = โหมดเซอร์วิส
        subtitle: '$src ${conn ? '● ' : '○ '}· $kVersion',
        header: IconButton(
          tooltip: tr('เมนูแบบรายการ'),
          icon: const Icon(Icons.view_list, color: Color(0xFF8A7E72)),
          onPressed: () => s.menuCarousel = false,
        ),
      ),
    );
  }

  Widget _hdr(String k, String v, Color c, VoidCallback onTap, {Color? swatch}) => Row(children: [
        const VerticalDivider(width: 1, color: Color(0xFF1E1E1E)),
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(k, style: const TextStyle(fontSize: 12, color: Color(0xFF8A8A8A))),
              if (swatch != null)
                Container(
                  width: 38,
                  height: 26,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(color: swatch, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.white54)),
                )
              else
                Text(v, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: c)),
            ]),
          ),
        ),
      ]);

  Widget _card(int n, (String, String, IconData, VoidCallback) c, Color a) {
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(22), bottomLeft: Radius.circular(22), bottomRight: Radius.circular(4)),
      side: BorderSide(color: Color(0xFF242424)),
    );
    return Material(
      color: const Color(0xFF111111),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: c.$4,
        child: Stack(children: [
          Positioned(
            right: 14,
            top: 2,
            child: Text(n.toString().padLeft(2, '0'),
                style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, color: Color(0xFF262626))),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(c.$3, color: a, size: 34),
              const Spacer(),
              Text(c.$1, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
              Text(c.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Color(0xFF9A9A9A))),
              const SizedBox(height: 6),
              Container(width: 48, height: 4, decoration: BoxDecoration(color: a, borderRadius: BorderRadius.circular(2))),
            ]),
          ),
        ]),
      ),
    );
  }
}
