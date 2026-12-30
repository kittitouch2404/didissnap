import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';
import '../data/updater.dart';

import '../data/native.dart';

import '../data/hub.dart';
import '../settings.dart';
import 'live.dart';
import 'gif_pages.dart';
import 'skin_page.dart';
import 'graph_page.dart';
import 'paint_utils.dart';
import 'picture_dash.dart';
import 'pro_pages.dart';
import 'pro_pages2.dart';
import 'pro_pages3.dart';
import 'pro_pages4.dart';
import 'pro_pages5.dart';
import 'anime_pages.dart';
import 'avatar3d.dart';
import 'drive3d_page.dart';
import 'pixel_page.dart';
import 'perf_page.dart';
import 'pids_page.dart';
import 'race_dash.dart';
import 'round_gauge.dart';
import 'settings_page.dart';
import 'shift_alert.dart';
import 'dart:io';
import 'package:flutter/services.dart' show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey, rootBundle;
import '../data/services.dart' show kGMetrics, gInfo, gDec, DataLogger, metricDec;
import '../data/winwindow.dart';
import '../platform_info.dart';
import 'map_table_page.dart';
import 'xy_plot_page.dart';
import 'log_viewer_page.dart';
import 'live_table_page.dart';
import 'live_data_page.dart';
import 'tune_page.dart';
import 'ui_theme.dart';
import 'honda_scan_page.dart';
import 'toyota_scan_page.dart';
import 'can_capture_page.dart';
import 'telemetry_ui.dart';
import 'lap_compose_page.dart';
import 'aim_dash.dart';
import 'lap_dash.dart';
import 'lamp_strip.dart';
import 'dash_slots.dart';
import '../data/pic_dash_cfg.dart';
import 'service_page.dart';
import 'desk_tools.dart';
import '../data/runs.dart';
import '../data/run_report.dart';
import '../data/log_run.dart' show LogRun;

/// หน้าหลัก: ปัดซ้าย/ขวาสลับหน้าปัด + ปุ่ม MENU มุมขวาบน
class DashShell extends StatefulWidget {
  const DashShell({super.key, required this.settings, required this.hub, this.initialId});
  final AppSettings settings;
  final DataHub hub;

  /// Didi Launcher: เปิดที่หน้านี้ (id ของหน้าปัด เช่น 'lapdash') แทนหน้าเริ่มที่ตั้งไว้
  final String? initialId;

  @override
  State<DashShell> createState() => _DashShellState();
}

class _DashShellState extends State<DashShell> {
  late final PageController _pc;
  int _page = 0;
  List<String> _ids = const [];

  @override
  void initState() {
    super.initState();
    _ids = widget.settings.pages;
    final want = widget.initialId == null ? -1 : _ids.indexOf(widget.initialId!);
    final p = want >= 0 ? want : widget.settings.startPage;
    _page = (p < 0 || p >= _ids.length) ? 0 : p;
    _pc = PageController(initialPage: _page);
    Native.setCurPage(_ids.isEmpty ? '' : _ids[_page]);
    widget.settings.addListener(_onSettings);
    _lapOn = widget.hub.lap.active;
    widget.hub.lap.addListener(_onLap);
    if (!kDesktop) widget.hub.lap.setAuto(widget.settings.lapAuto);
    // Didislivelog เปิดครั้งแรก → หน้าตั้งค่าครั้งแรก
    if (kLivelog && !widget.settings.llSetupDone) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LivelogSetupPage(hub: widget.hub)));
      });
    }
    _linkWas = widget.hub.state;
    _offWas = widget.hub.userOff;
    widget.hub.addListener(_onLink);
    _updateMode();
    _night();
    _nightT = Timer.periodic(const Duration(seconds: 30), (_) => _night());
    if (kDesktop) {
      HardwareKeyboard.instance.addHandler(_key);
      LiveTableStore.of(widget.hub);   // ตาราง Live data เก็บค่าตลอด (แม้ไม่ได้เปิดหน้านั้น)
      _autoT = Timer.periodic(const Duration(milliseconds: 100), (_) => _autoTick());
      _refreshNext();
      WidgetsBinding.instance.addPostFrameCallback((_) => _whatsNew());
    }
  }

  /// คอม: เปิดเวอร์ชันใหม่ครั้งแรก → โชว์ "มีอะไรใหม่" (จาก assets/changes_win.md) ครั้งเดียว
  Future<void> _whatsNew() async {
    final st = widget.settings;
    if (kBuild <= 0 || st.notesSeen >= kBuild) return;
    st.notesSeen = kBuild;
    String md;
    try {
      md = await rootBundle.loadString('assets/changes_win.md');
    } catch (_) {
      return;
    }
    final (_, items) = Updater.topNotes(md);
    if (items.isEmpty || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('มีอะไรใหม่ · $kVersion'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(child: Text(items, style: const TextStyle(height: 1.5))),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('ตกลง'))],
      ),
    );
  }

  /// แจ้งเตือนตอนตัด / ต่อ / หลุด การเชื่อมต่อ (การ์ดมุมขวาล่าง แบบเตือนน้ำร้อน)
  LinkState _linkWas = LinkState.idle;
  bool _offWas = false;
  void _onLink() {
    final h = widget.hub, st = h.state, off = h.userOff;
    if (st == _linkWas && off == _offWas) return;
    final wasOn = _linkWas == LinkState.connected;
    _linkWas = st;
    final offNow = off && !_offWas;
    _offWas = off;
    void note(String t, String m, IconData i, Color c) {
      if (kDesktop) {
        DeskInfo.show(t, m, icon: i, sec: 6);
      } else if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(backgroundColor: c, duration: const Duration(seconds: 3), content: Text('$t · $m')));
      }
    }
    if (offNow) {
      note(tr('ตัดการเชื่อมต่อแล้ว'), tr(kDesktop ? 'กด F3 เพื่อต่อใหม่' : 'กด เชื่อมต่อ ในเมนู การเชื่อมต่อ'), Icons.link_off, kRed);
    } else if (st == LinkState.connected && !wasOn) {
      note(tr('ต่อรถแล้ว'), h.message, Icons.link, const Color(0xFF1E7D3A));
    } else if (wasOn && !off && st != LinkState.connected) {
      note(tr('การเชื่อมต่อหลุด'), tr('กำลังต่อใหม่เอง…'), Icons.warning_amber_rounded, kAmber);
    }
  }

  /// กด START จับเวลา (ในรถ หรือสั่งจากพิท) → กลับมาหน้าหลักแล้วเปิดจอแข่ง
  bool _lapOn = false;
  void _onLap() {
    final on = widget.hub.lap.active;
    if (on == _lapOn) return;
    _lapOn = on;
    if (!on || kDesktop || !widget.settings.lapDashAuto || widget.settings.lapHidden || !mounted) return;
    var i = _ids.indexOf(widget.settings.lapDashTarget);
    if (i < 0) i = _ids.indexOf('lapdash');
    if (i < 0) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (_pc.hasClients) _pc.jumpToPage(i);
  }

  // ---- คอม: คีย์ลัด ← → เลื่อนหน้า · F11 เต็มจอ · Esc ออกจากเต็มจอ · R บันทึก · P peak ----
  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent) return false;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.f11) {
      WinWindow.toggle();
      return true;
    }
    if (k == LogicalKeyboardKey.f12 && HardwareKeyboard.instance.isControlPressed && HardwareKeyboard.instance.isShiftPressed) {
      if (mounted) openServiceMode(context, widget.hub);   // โหมดเซอร์วิส
      return true;
    }
    if (k == LogicalKeyboardKey.f3) {
      widget.hub.toggleLink();   // ตัด / ต่อ การเชื่อมต่อรถ
      return true;
    }
    if (k == LogicalKeyboardKey.escape && WinWindow.full.value) {
      WinWindow.set(false);
      return true;
    }
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return false;   // อยู่ในเมนู = ไม่แย่งคีย์
    if ((LiveGraphState.capturing || (LogViewerPage.embedPinned && _page < _ids.length && _ids[_page] == 'loglive')) &&
        (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight)) return false;   // กราฟปักเส้นเหลืองอยู่ = ใช้เลื่อนเส้น
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.pageUp) {
      _go(-1);
      return true;
    }
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.pageDown) {
      _go(1);
      return true;
    }
    if (k == LogicalKeyboardKey.keyR) {
      _rec();
      return true;
    }
    if (k == LogicalKeyboardKey.keyP) {
      setState(() => _peakOn = !_peakOn);
      return true;
    }
    return false;
  }

  void _go(int d) {
    if (_ids.isEmpty) return;
    final n = (_page + d) % _ids.length;
    _pc.animateToPage(n < 0 ? n + _ids.length : n, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  bool _peakOn = false;

  /// เริ่ม/หยุดบันทึก CSV · หยุดแล้วบันทึกเป็นรอบถัดไปของรถ (ใส่หมายเหตุได้)
  Future<void> _rec() async {
    final s = widget.settings;
    if (!s.logOn) {
      _autoRec = false;
      s.logOn = true;
      return;
    }
    _autoRec = false;
    final path = widget.hub.logger.file;
    s.logOn = false;
    await Future<void>.delayed(const Duration(milliseconds: 400));   // รอปิดไฟล์
    if (!mounted || path == null || !File(path).existsSync()) return;
    final hasCar = Runs.carFolder(s).isNotEmpty;
    final n = await Runs.nextRun(s);
    if (!mounted) return;
    final car = TextEditingController(text: s.runCar), note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(hasCar ? 'บันทึกรอบที่ $n · ${Runs.carFolder(s)}' : 'บันทึกรอบวิ่ง'),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!hasCar) ...[
              TextField(
                controller: car,
                autofocus: true,
                decoration: InputDecoration(labelText: tr('ชื่อรถ (รุ่น + ทะเบียน)'), hintText: tr('เช่น jazzgk_mt_6667 / civicfd_r18_ชธ0000')),
              ),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: note,
              autofocus: hasCar,
              decoration: InputDecoration(labelText: tr('หมายเหตุ (ไม่ใส่ก็ได้)'), hintText: tr('เช่น ก่อนจูน / หัวฉีด 440 / ไฟ +2°')),
              onSubmitted: (_) => Navigator.pop(ctx, true),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ไม่ตั้งชื่อ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('บันทึก')),
        ],
      ),
    );
    if (ok != true) return;
    if (!hasCar && car.text.trim().isNotEmpty) s.runCar = s.sessModel = car.text.trim().replaceAll(RegExp(r'\s+'), '_');
    await _saveRun(path, note.text, false);
  }

  Future<void> _saveRun(String path, String note, bool auto) async {
    final s = widget.settings;
    try {
      final f = await Runs.save(s, path, note: note, auto: auto);
      await _refreshNext();
      if (f == null || !mounted) return;
      // คอม: การ์ดมุมขวาล่าง (แบบเดียวกับแจ้งเตือน) · กดดูรายงานได้
      DeskInfo.show(auto ? 'อัดอัตโนมัติ' : 'บันทึกรอบวิ่ง', 'บันทึกแล้ว: ${LogRun.base(f.path)}',
          icon: Icons.save_alt, action: tr('ดูรายงาน'), sec: 10, onAction: () async {
        final r = await RunReport.build(f, s);
        if (r != null) await RunReport.open(r);
      });
    } catch (_) {}
  }

  // ---- คอม: อัด log อัตโนมัติ (เริ่มเมื่อเข้าเงื่อนไข · หยุดหลังถอนคันเร่ง) ----
  Timer? _autoT;
  bool _autoRec = false; // กำลังอัดเพราะอัตโนมัติ (กด REC เอง = ไม่หยุดให้)
  DateTime? _below;
  int _next = 1;

  Future<void> _refreshNext() async {
    final n = await Runs.nextRun(widget.settings);
    if (mounted && n != _next) setState(() => _next = n);
  }

  void _autoTick() {
    final h = widget.hub, s = h.settings, d = h.data;
    if (h.state != LinkState.connected) return;
    double? g(String n) {
      final i = kGMetrics.indexWhere((m) => m.name == n);
      return i < 0 ? null : kGMetrics[i].get(d, s);
    }

    final rpm = g('RPM') ?? 0, tps = g('TPS') ?? 0, map = d.map ?? 0;
    if (!s.logOn) {
      if (!s.autoRecOn) return;
      if (rpm >= s.autoRecRpm && (tps >= s.autoRecTps || (s.autoRecMap > 0 && map >= s.autoRecMap))) {
        _autoRec = true;
        _below = null;
        s.logOn = true;
      }
      return;
    }
    if (!_autoRec) return;
    if (tps < s.autoRecStopTps && (s.autoRecMap == 0 || map < s.autoRecMap)) {
      _below ??= DateTime.now();
      if (DateTime.now().difference(_below!).inMilliseconds >= s.autoRecHold * 1000) {
        _autoRec = false;
        _below = null;
        final path = h.logger.file;
        s.logOn = false;
        Future<void>.delayed(const Duration(milliseconds: 400), () {
          if (path != null && File(path).existsSync()) _saveRun(path, '', true);
        });
      }
    } else {
      _below = null;
    }
  }

  // ---- โหมดกลางคืน: หรี่จอตามเวลา ----
  Timer? _nightT;
  double? _bright;
  void _night() {
    final s = widget.settings;
    final h = DateTime.now().hour;
    final isNight = s.nightOn &&
        (s.nightFrom <= s.nightTo ? (h >= s.nightFrom && h < s.nightTo) : (h >= s.nightFrom || h < s.nightTo));
    final v = isNight ? s.nightLevel / 100.0 : (s.dayLevel > 0 ? s.dayLevel / 100.0 : -1.0);
    if (v != _bright) {
      _bright = v;
      Native.brightness(v);
    }
  }

  /// บอกฝั่งอ่านค่าว่าหน้าที่แสดงอยู่ต้องการข้อมูลแบบไหน
  void _updateMode() {
    final id = _page < _ids.length ? _ids[_page] : '';
    if (!id.startsWith('gif')) widget.hub.focusPids = const ['11', '04'];   // หน้า GIF ตั้งเองตามช่องที่เลือก
    widget.hub.pollMode = switch (id) {
      'perf' => PollMode.perf,
      'pids' => PollMode.allPids,
      _ => PollMode.normal,
    };
  }

  int _col = 0;
  String _carKey = '';
  void _onSettings() {
    _night();
    if (kDesktop && _carKey != Runs.carFolder(widget.settings)) {
      _carKey = Runs.carFolder(widget.settings);
      _refreshNext();
    }
    if (_col != widget.settings.menuColor) setState(() => _col = widget.settings.menuColor);
    final ids = widget.settings.pages;
    if (ids.join(',') == _ids.join(',')) return;
    setState(() {
      _ids = ids;
      if (_page >= ids.length) {
        _page = ids.length - 1;
        _pc.jumpToPage(_page);
      }
    });
    _updateMode();
  }

  @override
  void dispose() {
    Native.setCurPage(kLauncher ? 'home' : '');
    if (kDesktop) HardwareKeyboard.instance.removeHandler(_key);
    _autoT?.cancel();
    widget.settings.removeListener(_onSettings);
    widget.hub.lap.removeListener(_onLap);
    widget.hub.removeListener(_onLink);
    _nightT?.cancel();
    _pc.dispose();
    super.dispose();
  }

  void _openMenu() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => HudMenuPage(
        settings: widget.settings,
        hub: widget.hub,
        curPage: _page < _ids.length ? _ids[_page] : null,
        onGauge: (id) {
          final i = _ids.indexOf(id);
          if (i >= 0 && _pc.hasClients) _pc.jumpToPage(i);
        },
      ),
    ));
  }

  /// กดค้างที่ช่องค่าในหน้าปัด → เลือกค่าที่จะแสดง (จำแยกแต่ละหน้า)
  Widget _slotTap(String id, Widget child) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPressStart: (d) async {
          final i = DashSlots.hit(id, d.localPosition);
          if (i == null) return;
          final s = widget.hub.settings;
          if (id == 'picture') {
            await _pickPicSlot(i);
            return;
          }
          if ((id == 'avn' || id == 'amanga' || id == 'a3d') && i >= kAnimePicSlot) {
            await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AnimeSetupPage(id: id, hub: widget.hub)));
            return;
          }
          if (id == 'pixel' && i == kPixelCharSlot) {
            await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PixelSetupPage(hub: widget.hub)));
            return;
          }
          final p = await pickDashValue(context, widget.hub, s.pageSlot(id, i), reset: true);
          if (p != null) s.setPageSlot(id, i, p);
        },
        child: child,
      );

  /// หน้ารูปพื้นหลัง: ช่องมีระบบเลือกค่าของตัวเอง (ค่า + ข้อความ)
  Future<void> _pickPicSlot(int i) async {
    final s = widget.hub.settings;
    final k = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF15171A),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(children: [
            for (final e in PicDashCfg.keys.entries)
              Padding(
                padding: const EdgeInsets.all(4),
                child: ChoiceChip(
                  label: Text(e.value.$1),
                  selected: s.picDash.slots[i].key == e.key,
                  onSelected: (_) => Navigator.pop(ctx, e.key),
                ),
              ),
          ]),
        ),
      ),
    );
    if (k == null) return;
    final c = s.picDash;
    c.slots[i].key = k;
    c.slots[i].label = PicDashCfg.keys[k]!.$2;
    s.picDash = c;
  }

  Widget _pageFor(String id) {
    final hub = widget.hub;
    DashSlots.hub = hub;
    Widget paint(CustomPainter Function(Frame f) mk) => _slotTap(
        id,
        LiveBuilder(
          key: ValueKey(id),
          hub: hub,
          builder: (_, f) =>
              CustomPaint(painter: mk(f), child: const SizedBox.expand()),
        ));
    return switch (id) {
      'lapdash' => LapDashPage(key: ValueKey(id), hub: hub),
      'aimdark' => AimDarkPage(key: ValueKey(id), hub: hub),
      'aimlight' => AimLightPage(key: ValueKey(id), hub: hub),
      'race' => paint((f) => RaceDashPainter(f)),
      'round' => paint((f) => RoundGaugePainter(f)),
      'sweep' => paint((f) => SweepPainter(f)),
      'arc' => paint((f) => ArcPainter(f)),
      'yellow' => paint((f) => YellowPainter(f)),
      'bars' => paint((f) => BarsPainter(f)),
      'redstripe' => paint((f) => RedStripePainter(f)),
      'ecu' => paint((f) => EcuPainter(f)),
      'center' => paint((f) => CenterTachPainter(f)),
      'twin' => paint((f) => TwinDialPainter(f)),
      'six' => paint((f) => SixArcPainter(f)),
      'osweep' => paint((f) => OrangeSweepPainter(f)),
      'ohud' => paint((f) => OrangeHudPainter(f)),
      'drive3d' => Drive3dPage(key: ValueKey(id), hub: hub),
      'pixel' => _slotTap(id, PixelPage(key: ValueKey(id), hub: hub)),
      'a3d' => _slotTap(id, Anime3dPage(key: ValueKey(id), hub: hub)),
      'avn' || 'amanga' => _slotTap(id, AnimePage(key: ValueKey(id), id: id, hub: hub)),
      'laptach' => paint((f) => LapTachPainter(f, hub.lap)),
      'perf' => PerfPage(key: ValueKey(id), hub: hub),
      'pids' => PidsPage(key: ValueKey(id), hub: hub),
      'loglive' => LogViewerPage(key: ValueKey(id), hub: hub, live: true, embedded: true),
      'graph' => GraphPage(key: ValueKey(id), hub: hub),
      'ltable' => LiveTablePage(key: ValueKey(id), hub: hub, embedded: true),
      'tune' => TunePage(key: ValueKey(id), hub: hub),
      'live' => ListenableBuilder(listenable: hub.settings, builder: (_, __) => LiveDataPage(key: ValueKey(id), hub: hub)),
      _ when id.startsWith('skin:') => SkinPage(key: ValueKey(id), id: id.substring(5), hub: hub),
      _ when id.startsWith('gif') =>
        GifPage(key: ValueKey(id), index: int.parse(id.substring(3)) - 1, hub: hub),
      _ => _slotTap('picture', LiveBuilder(
          key: ValueKey(id), hub: hub, builder: (_, f) => PictureDash(f: f))),
    };
  }

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    final stack = Stack(
        children: [
          PageView(
            controller: _pc,
            onPageChanged: (i) {
              setState(() => _page = i);
              Native.setCurPage(_ids[i]);
              widget.settings.startPage = i;
              _updateMode();
            },
            children: [for (final id in _ids) _pageFor(id)],
          ),
          if (!kDesktop) Positioned(top: 6, left: 8, child: StatusChip(hub: hub)), // คอม: ไฟสถานะอยู่มุมซ้ายล่าง (แถบชื่อรถ)
          // มีแอปเวอร์ชันใหม่
          Positioned(
            bottom: 14,
            right: 10,
            child: ListenableBuilder(
              listenable: hub.updater,
              builder: (context, _) {
                final u = hub.updater;
                if (!u.hasNew || u.dismissed) return const SizedBox();
                return Material(
                  color: const Color(0xE6151515),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.system_update, color: kGreen, size: 20),
                      const SizedBox(width: 8),
                      Text('มีแอปใหม่ ${verName(u.latest)}', style: const TextStyle(fontSize: 14)),
                      TextButton(
                          onPressed: u.busy ? null : u.downloadAndInstall,
                          child: Text(u.progress >= 0 ? '${(u.progress * 100).round()}%' : 'อัปเดต')),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: u.dismiss,
                      ),
                    ]),
                  ),
                );
              },
            ),
          ),
          // แถบเตือน (น้ำร้อน / แบตต่ำ / เร็วเกิน / เปลี่ยนน้ำมันเครื่อง)
          if (!kDesktop)
          Positioned(
            top: 6,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListenableBuilder(listenable: hub.settings, builder: (_, __) => hub.settings.lampPos == 0 ? LampStrip(hub: hub) : const SizedBox.shrink()),
                _AlertBanner(hub: hub),
              ]),
            ),
          ),
          // ไฟเลี้ยว / ไฟหน้า ของรถ (คอม: อยู่ล่างเสมอ ไม่บังหัวตาราง)
          Positioned(
            bottom: 14,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: ListenableBuilder(listenable: hub.settings, builder: (_, __) => kDesktop || hub.settings.lampPos == 1 ? LampStrip(hub: hub) : const SizedBox.shrink()),
              ),
            ),
          ),
          Positioned.fill(child: LampBigArrows(hub: hub)),
          // หน้าเตือนเต็มจอ (แดงกะพริบ) แตะ = ปิด + เงียบ 2 นาที
          if (!kDesktop)
          Positioned.fill(child: _AlertFull(hub: hub)),
          // ข้อความจากพิท (Telemetry)
          if (!kDesktop) const Positioned.fill(child: PitMessageOverlay()),
          // คอม: ปุ่ม MENU อยู่ท้ายแถบปุ่มล่าง (ไม่บังหัวแผงมุมขวาบน)
          if (!kDesktop) Positioned(top: 6, right: 8, child: _MenuButton(onTap: _openMenu, color: Color(widget.settings.menuColor))),
          Positioned(
            bottom: 3,
            left: 0,
            right: 0,
            child: _Dots(count: _ids.length, index: _page, color: Color(widget.settings.menuColor)),
          ),
          if (kDesktop) Positioned(bottom: 18, right: 12, child: DeskAlert(hub: hub)),
          if (kDesktop && _peakOn)
            Positioned(top: 40, left: 0, right: 0, child: Center(child: _PeakPanel(hub: hub))),
          // หน้าเตือน SHIFT เต็มจอ (ถึงรอบที่ตั้ง) — ทับทุกอย่าง แต่ไม่กินการแตะ
          if (!kDesktop)
          Positioned.fill(child: ShiftAlert(hub: hub, settings: widget.settings)),
        ],
      );
    return Scaffold(
      backgroundColor: Ui.bg,
      body: !kDesktop
          ? stack
          : Column(children: [
              Expanded(child: stack),
              _DeskBar(
                hub: hub,
                peakOn: _peakOn,
                color: Color(widget.settings.menuColor),
                onPrev: () => _go(-1),
                onNext: () => _go(1),
                onRec: _rec,
                onPeak: () => setState(() => _peakOn = !_peakOn),
                onPeakReset: hub.peaks.reset,
                next: _next,
                autoOn: widget.settings.autoRecOn,
                onSession: () async {
                  await showSessionDialog(context, widget.settings);
                  await _refreshNext();
                },
                onDeskSettings: () => showAlertLog(context, widget.settings),
                onMenu: _openMenu,
              ),
            ]),
    );
  }
}

/// คอม: แถบปุ่มใต้หน้าปัด (แทนการปัดจอ)
class _DeskBar extends StatelessWidget {
  const _DeskBar({
    required this.hub,
    required this.peakOn,
    required this.color,
    required this.onPrev,
    required this.onNext,
    required this.onRec,
    required this.onPeak,
    required this.onPeakReset,
    required this.next,
    required this.autoOn,
    required this.onSession,
    required this.onDeskSettings,
    required this.onMenu,
  });
  final DataHub hub;
  final bool peakOn, autoOn;
  final Color color;
  final int next;
  final VoidCallback onPrev, onNext, onRec, onPeak, onPeakReset, onSession, onDeskSettings, onMenu;

  /// ปุ่มกลุ่ม (กดแล้วเมนูเด้ง) · แต่ละรายการ = (ไอคอน, ชื่อ, คำอธิบาย, หน้า)
  Widget _group(BuildContext context, String t, IconData ic, List<(IconData, String, String, Widget Function())> items) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: PopupMenuButton<int>(
        tooltip: tr(t),
        position: PopupMenuPosition.over,
        constraints: const BoxConstraints(minWidth: 300, maxWidth: 520),
        offset: Offset(0, -12.0 - 56 * items.length),
        onSelected: (i) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => items[i].$4())),
        itemBuilder: (_) => [
          for (var i = 0; i < items.length; i++)
            PopupMenuItem(
              value: i,
              height: 52,
              child: Row(children: [
                Icon(items[i].$1, size: 22, color: Ui.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(items[i].$2, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Ui.text)),
                    Text(items[i].$3, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Ui.text3)),
                  ]),
                ),
              ]),
            ),
        ],
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(border: Border.all(color: Ui.border), borderRadius: BorderRadius.circular(19)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(ic, size: 19, color: Ui.text2),
            const SizedBox(width: 6),
            Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Ui.text)),
            Icon(Icons.arrow_drop_up, size: 20, color: Ui.text2),
          ]),
        ),
      ),
    );
  }

  Widget _b(String t, IconData ic, VoidCallback on, {Color? c, bool active = false, VoidCallback? onLong, String? tip}) {
    final col = c ?? Ui.text;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Tooltip(
          message: tip ?? t,
          waitDuration: const Duration(milliseconds: 600),
          child: GestureDetector(
            onSecondaryTap: onLong,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: col,
                backgroundColor: active ? col.withValues(alpha: 0.18) : Colors.transparent,
                side: BorderSide(color: active ? col : Ui.border),
                minimumSize: const Size(0, 38),
              ),
              onPressed: on,
              onLongPress: onLong,
              icon: Icon(ic, size: 20),
              label: Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = hub.settings;
    return Container(
      color: Ui.panel,
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
      child: ListenableBuilder(
        listenable: Listenable.merge([s, WinWindow.full]),
        builder: (context, _) {
          final rec = s.logOn;
          final car = {s.sessModel.trim(), s.runCar.trim()}.where((x) => x.isNotEmpty).join(' · ');
          return Row(children: [
            _LinkBlock(hub: hub, car: car.isEmpty ? tr('ใส่ข้อมูลรถ') : '$car · ${tr('รอบ')} $next', onSession: onSession),
            const SizedBox(width: 4),
            _b('Prev', Icons.chevron_left, onPrev, tip: '← / Page Up'),
            _b(rec ? 'REC ●' : (autoOn ? 'REC (AUTO)' : 'REC'), rec ? Icons.stop_circle_outlined : Icons.fiber_manual_record, onRec,
                c: rec ? const Color(0xFFFF3B3B) : null, active: rec, tip: 'R · หยุดแล้วบันทึกเป็นรอบถัดไป · AUTO = อัดเองเมื่อเข้าเงื่อนไข'),
            _b('PEAK', Icons.unfold_more, onPeak,
                c: peakOn ? color : null, active: peakOn, onLong: onPeakReset, tip: 'P · คลิกขวา / กดค้าง = ล้างค่า'),
            _b('Next', Icons.chevron_right, onNext, tip: '→ / Page Down'),
            const SizedBox(width: 6),
            _group(context, 'ดู log', Icons.insights, [
              (Icons.timeline, 'Timeplot', 'กราฟ log ตามเวลา', () => LogViewerPage(hub: hub)),
              (Icons.stacked_line_chart, 'MultiLog', 'Quick Views + มาตรวัดทุกค่า + เล่นย้อน log', () => LogViewerPage(hub: hub, mega: true)),
              (Icons.scatter_plot_outlined, 'XY Scatter Plot', 'จุดค่าคู่กัน เช่น RPM × MAP', () => XyPlotPage(hub: hub)),
              (Icons.grid_on, 'ตารางน้ำมัน / ไฟ', 'ค่าเฉลี่ยตามช่องรอบ × โหลด', () => MapTablePage(hub: hub)),
              (Icons.compare_arrows, 'Lap log composition', 'เทียบรอบจาก log (ระยะทาง / Gap / sector / แผนที่)', () => LapComposePage(hub: hub)),
            ]),
            _group(context, 'รถ', Icons.directions_car_outlined, [
              (Icons.podcasts, 'PIT', 'ดูค่าสดจากรถในสนาม (Telemetry)', () => PitPage(hub: hub)),
              if (kToyota) (Icons.manage_search, 'สแกนกล่อง Toyota', 'หากล่อง · ค่ามาตรฐาน · ค่าเฉพาะยี่ห้อ (อ่านอย่างเดียว)', () => ToyotaScanPage(hub: hub)),
              if (!kToyota) (Icons.manage_search, 'สแกนค่า Honda', 'อ่านค่าจากกล่องเครื่องโดยตรง · เลือกได้ 24 ค่า', () => HondaScanPage(hub: hub)),
              if (!kToyota)
                (Icons.fiber_smart_record, 'บันทึกจาก HDS / ไฟล์ดักฟัง', 'เปิดไฟล์บันทึก → ดูว่าเครื่องมือถามก้อนไหน · ตั้งเป็น Custom PID', () => ToyotaScanPage(hub: hub, loggerOnly: true)),
              (Icons.hearing, 'ดักฟังบัส CAN', 'ผ่าน Superlink / สาย J2534 · ดูคำสั่ง HDS+MVCI / หา ID ไฟเลี้ยว ประตู', () => CanCapturePage(hub: hub)),
            ]),
            const SizedBox(width: 4),
            IconButton(
              tooltip: tr('หน้าตาโปรแกรม (ธีม · ฟอนต์ · ขนาดตัวหนังสือ · สี)'),
              icon: Icon(Icons.palette_outlined, color: Ui.text2),
              onPressed: () => showUiThemeDialog(context, hub.settings),
            ),
            IconButton(
              tooltip: tr('แจ้งเตือน (ตัวเลข = ยังไม่ได้ดู) · ตั้งค่าเตือน / อัดอัตโนมัติ'),
              icon: ValueListenableBuilder<int>(
                valueListenable: DeskAlertLog.unread,
                builder: (_, n, __) => Badge(
                  isLabelVisible: n > 0,
                  label: Text(n > 99 ? '99+' : '$n'),
                  child: Icon(Icons.notifications_active_outlined, color: n > 0 ? const Color(0xFFFF5A5A) : (autoOn ? color : Ui.text2)),
                ),
              ),
              onPressed: onDeskSettings,
            ),
            IconButton(
              tooltip: tr(WinWindow.full.value ? 'ออกจากเต็มจอ (F11 / Esc)' : 'เต็มจอ (F11)'),
              icon: Icon(WinWindow.full.value ? Icons.fullscreen_exit : Icons.fullscreen, color: Ui.text2),
              onPressed: WinWindow.toggle,
            ),
            const SizedBox(width: 6),
            _MenuButton(onTap: onMenu, color: color),
            const SizedBox(width: 4),
          ]);
        },
      ),
    );
  }
}

/// คอม: ค่าสูงสุด / ต่ำสุด ตั้งแต่ล้างล่าสุด
class _PeakPanel extends StatelessWidget {
  const _PeakPanel({required this.hub});
  final DataHub hub;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: hub.peaks,
      builder: (context, _) {
        final p = hub.peaks;
        final s = hub.settings;
        final rows = <Widget>[];
        for (var i = 0; i < kGMetrics.length; i++) {
          final hl = p.hl[i];
          if (hl == null) continue;
          final m = kGMetrics[i];
          final info = gInfo(m, s);
          String f(double v) => v.toStringAsFixed(gDec(m, s));
          rows.add(Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(info.$1, style: const TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.w700)),
              Text(f(hl.$2), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFFFF6B4A))),
              Text(f(hl.$1), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF4FC3F7))),
            ]),
          ));
        }
        final mins = DateTime.now().difference(p.since).inMinutes;
        return Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          decoration: BoxDecoration(
            color: const Color(0xE0101010),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white24),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(rows.isEmpty ? 'PEAK · ยังไม่มีค่า (ต่อรถก่อน)' : 'PEAK  สูงสุด / ต่ำสุด · ตั้งแต่ $mins นาทีที่แล้ว (คลิกขวาที่ปุ่ม = ล้าง)',
                style: const TextStyle(fontSize: 11, color: Colors.white60)),
            const SizedBox(height: 4),
            Wrap(alignment: WrapAlignment.center, children: rows),
          ]),
        );
      },
    );
  }
}

/// คอม: แถบสถานะการเชื่อมต่อ + ชื่อรถ (มุมซ้ายล่าง) · ทั้งแถบเปลี่ยนสี
///  เขียว = ต่อแล้ว · เหลืองส้ม = กำลังหา · แดง = ตัด / ไม่ได้ต่อ
///  คลิกส่วนสถานะ = ตัด / ต่อ (F3) · คลิกชื่อรถ = ข้อมูลรถ / เริ่มงาน
class _LinkBlock extends StatelessWidget {
  const _LinkBlock({required this.hub, required this.car, required this.onSession});
  final DataHub hub;
  final String car;
  final VoidCallback onSession;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: hub,
        builder: (context, _) {
          final off = hub.userOff;
          final (bg, st) = off
              ? (const Color(0xFFD63A3A), tr('ตัดการเชื่อมต่อแล้ว'))
              : switch (hub.state) {
                  LinkState.connected => (const Color(0xFF22B455), tr('ต่อแล้ว')),
                  LinkState.connecting => (const Color(0xFFF2A21B), tr('กำลังหา…')),
                  LinkState.error => (const Color(0xFFD63A3A), tr('ต่อไม่ได้')),
                  LinkState.idle => (const Color(0xFFD63A3A), tr('ไม่ได้ต่อ')),
                };
          final fg = hub.state == LinkState.connecting && !off ? Colors.black : Colors.white;
          final src = switch (hub.settings.source) {
            SourceType.demo => 'DEMO',
            SourceType.btElm => 'BT',
            SourceType.wifiElm => 'WiFi',
            SourceType.esp32 => 'ESP32',
            SourceType.c3 => 'Superlink',
            SourceType.comElm => 'USB',
            SourceType.j2534 => 'OpenPort',
          };
          final ts = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: fg);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            height: 36,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
            clipBehavior: Clip.antiAlias,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Tooltip(
                message: '${hub.message.isEmpty ? '-' : tr(hub.message)}\n${tr('คลิก / F3 = ตัด / ต่อ การเชื่อมต่อ')}',
                child: InkWell(
                  onTap: hub.toggleLink,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(children: [
                      Icon(off || hub.state != LinkState.connected ? Icons.link_off : Icons.link, size: 18, color: fg),
                      const SizedBox(width: 6),
                      Text('$src · $st', style: ts),
                    ]),
                  ),
                ),
              ),
              Container(width: 1, height: 22, color: fg.withValues(alpha: 0.35)),
              Tooltip(
                message: tr('ข้อมูลรถ / เริ่มงาน (รุ่น · ทะเบียน · ลูกค้า)'),
                child: InkWell(
                  onTap: onSession,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(children: [
                      Icon(Icons.directions_car, size: 18, color: fg),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Text(car, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts),
                      ),
                    ]),
                  ),
                ),
              ),
            ]),
          );
        },
      );
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.hub});
  final DataHub hub;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: hub,
      builder: (context, _) {
        final off = hub.userOff;
        final col = off ? kRed : switch (hub.state) {
          LinkState.connected => kGreen,
          LinkState.connecting => kAmber,
          LinkState.error => kRed,
          LinkState.idle => kGrey,
        };
        final label = switch (hub.settings.source) {
          SourceType.demo => 'DEMO',
          SourceType.btElm => 'BT',
          SourceType.wifiElm => 'WiFi',
          SourceType.esp32 => 'ESP32',
          SourceType.c3 => 'Superlink',
          SourceType.comElm => 'USB',
          SourceType.j2534 => 'OpenPort',
        };
        final chip = GestureDetector(
          // คอม: คลิกไฟสถานะ = ตัด / ต่อ (เหมือน F3) · มือถือ: แตะ = ดูข้อความสถานะ
          onTap: kDesktop
              ? hub.toggleLink
              : () => ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                    content: Text(hub.message.isEmpty ? '-' : tr(hub.message)))),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: col, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(off ? '$label · OFF' : label,
                  style: const TextStyle(fontSize: 11, color: Colors.white70)),
            ]),
          ),
        );
        return kDesktop
            ? Tooltip(message: '${hub.message.isEmpty ? '-' : tr(hub.message)}\n${tr('คลิก / F3 = ตัด / ต่อ การเชื่อมต่อ')}', child: chip)
            : chip;
      },
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.onTap, required this.color});
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black54,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: color),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text('MENU',
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w800, fontSize: 12)),
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index, required this.color});
  final int count, index;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            Container(
              width: i == index ? 14 : 5,
              height: 5,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: i == index ? color : Colors.white24,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}


class _AlertBanner extends StatefulWidget {
  const _AlertBanner({required this.hub});
  final DataHub hub;
  @override
  State<_AlertBanner> createState() => _AlertBannerState();
}

class _AlertBannerState extends State<_AlertBanner> {
  Timer? _blink;
  bool _on = true;
  @override
  void initState() {
    super.initState();
    _blink = Timer.periodic(const Duration(milliseconds: 450), (_) {
      if (mounted) setState(() => _on = !_on);
    });
  }

  @override
  void dispose() {
    _blink?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final al = widget.hub.alerts;
    return ListenableBuilder(
      listenable: al.changes,
      builder: (_, __) {
        var a = al.banner.value;
        if (a != null && _isFull(widget.hub, a) && !al.snoozed(a.$1)) a = null; // โชว์เต็มจออยู่แล้ว
        final rec = widget.hub.settings.logOn && widget.hub.state == LinkState.connected;
        return Row(mainAxisSize: MainAxisSize.min, children: [
          if (rec)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle)),
                const SizedBox(width: 5),
                const Text('REC', style: TextStyle(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w700)),
              ]),
            ),
          if (a != null)
            AnimatedOpacity(
              opacity: _on ? 1 : 0.55,
              duration: const Duration(milliseconds: 200),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                decoration: BoxDecoration(
                  color: a.$3 ? const Color(0xE6D0101E) : const Color(0xE6E07800),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 22),
                  const SizedBox(width: 8),
                  Text(a.$2, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}


/// เรื่องนี้ต้องขึ้นเต็มจอไหม
bool _isFull(DataHub hub, (String, String, bool) a) {
  final st = hub.settings.alertStyle;
  return st == 2 || (st == 1 && a.$3);
}

class _AlertFull extends StatefulWidget {
  const _AlertFull({required this.hub});
  final DataHub hub;
  @override
  State<_AlertFull> createState() => _AlertFullState();
}

class _AlertFullState extends State<_AlertFull> {
  String? get _af => widget.hub.settings.alertFont.isEmpty ? null : widget.hub.settings.alertFont;
  Timer? _t;
  bool _on = true;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 380), (_) {
      if (mounted && widget.hub.alerts.banner.value != null) setState(() => _on = !_on);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final al = widget.hub.alerts;
    return ListenableBuilder(
      listenable: al.changes,
      builder: (context, _) {
        final a = al.banner.value;
        if (a == null || !_isFull(widget.hub, a) || al.snoozed(a.$1)) return const SizedBox.shrink();
        final red = a.$3;
        final base = red ? const Color(0xFFD0101E) : const Color(0xFFE07800);
        final ic = switch (a.$1) {
          'ect' => Icons.thermostat,
          'volt' => Icons.battery_alert,
          'speed' => Icons.speed,
          'oil' => Icons.oil_barrel_outlined,
          _ => Icons.warning_amber_rounded,
        };
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => al.snooze(a.$1),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            color: _on ? base.withValues(alpha: 0.92) : Colors.black.withValues(alpha: 0.88),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(ic, size: 120, color: _on ? Colors.white : base),
                const SizedBox(height: 8),
                Text('เตือน!',
                    style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: _on ? Colors.white : base, letterSpacing: 4,
                        fontFamily: _af, fontFamilyFallback: const ['Kanit'])),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(a.$2,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 64, fontWeight: FontWeight.w900, color: _on ? Colors.white : base,
                          fontFamily: _af, fontFamilyFallback: const ['Kanit'])),
                ),
                const SizedBox(height: 18),
                Text('แตะจอเพื่อปิด (เงียบ 2 นาที)',
                    style: TextStyle(fontSize: 18, color: (_on ? Colors.white : base).withValues(alpha: 0.8))),
              ]),
            ),
          ),
        );
      },
    );
  }
}
