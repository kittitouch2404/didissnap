// avatar3d_acts.dart — ท่าทางของตัวละคร 3D: เลือกว่าเมื่อไหร่ทำท่าไหน (ActDirector) + หน้าสวิตช์ในโหมดเซอร์วิส
//  ตัวท่าจริง (ข้อต่อ / สีหน้า) อยู่ฝั่ง Android: packages/didi_avatar Pose.java
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:flutter/material.dart' hide Text;
import 'package:path_provider/path_provider.dart';

import '../data/app_log.dart';
import '../data/hub.dart';
import '../data/native.dart';
import '../i18n.dart';
import '../settings.dart';
import 'anime_pages.dart';
import 'avatar3d.dart';
import 'live.dart';
import 'ui_theme.dart';

// ลำดับบิตใน AppSettings.a3dActs (ห้ามสลับ)
const kActWheel = 1, kActPunch = 2, kActStop = 4, kActHot = 8, kActPoint = 16, kActWave = 32, kActIdle = 64, kActNap = 128, kActTouch = 256, kActTalk = 512, kActCheer = 1024, kActMotion = 2048;

/// (บิต, ชื่อ, ทำตอนไหน, ท่าที่ใช้ลอง)
const kA3dActs = [
  (kActWheel, 'จับพวงมาลัย', 'ตอนรถวิ่ง · จอดแล้วเอามือลง', ['wheel']),
  (kActPunch, 'ชูหมัด', 'ตอนกดคันเร่งหนัก', ['punch']),
  (kActStop, 'ยกมือห้าม ส่ายหน้า', 'ตอนรอบถึง redline', ['stop']),
  (kActHot, 'พัดตัวเอง ปาดเหงื่อ', 'ตอนน้ำร้อน / เกียร์ร้อน', ['fan', 'wipe']),
  (kActPoint, 'ชี้ช่องที่ผิดปกติ', 'น้ำร้อน · เกียร์ร้อน · ไฟแบตต่ำ (ช่องนั้นต้องอยู่บนหน้าเกจ)', ['point']),
  (kActWave, 'โบกมือทักทาย / โบกลา', 'ตอนติดเครื่อง และตอนดับเครื่อง', ['wave', 'bye']),
  (kActIdle, 'ท่าว่างตอนจอด', 'บิดขี้เกียจ · เท้าเอว · มองซ้ายขวา · เอียงคอคิด (สุ่ม)', ['stretch', 'hip', 'look', 'tilt']),
  (kActNap, 'ง่วงแล้วหลับ', 'จอดนิ่งเกิน 3 นาที · ออกรถแล้วสะดุ้งตื่น', ['nap', 'wake']),
  (kActTouch, 'แตะแล้วตอบสนอง', 'แตะหัว = หลับตายิ้ม · แตะตัว = โบกมือ', ['pat']),
  (kActTalk, 'พูดพร้อมขยับมือ', 'ตอนผู้ช่วยพูดเตือน', ['talk']),
  (kActCheer, 'ดีใจ กระโดดชูมือ', 'ตอนทำเวลาออกตัวได้ดีขึ้น', ['cheer']),
  (kActMotion, 'เต้น / ท่าจากไฟล์ .vrma', 'ไม่ใส่ไฟล์ = โยกตามจังหวะ', ['motion']),
];

class ActOut {
  const ActOut(this.act, {this.base = '', this.ax = 0, this.ay = 0});
  final String act, base;
  final double ax, ay;
}

/// ตัวกำกับท่า: รับค่ารถทุกเฟรม → บอกว่าตอนนี้ทำท่าอะไร (ไม่แตะจอ ทดสอบได้)
///  ลำดับ: แตะตัว > ร้อน > redline > ไฟต่ำ > สถิติใหม่ > ทักทาย > พูด > เต้น > เร่ง > หลับ > ท่าว่าง > จับพวงมาลัย
class ActDirector {
  ActDirector({int? seed}) : _rnd = math.Random(seed);
  final math.Random _rnd;

  /// ทักล่าสุด / สถิติที่ดีใจไปแล้ว: จำข้ามหน้า (ปัดไปหน้าอื่นแล้วกลับมาไม่ทักซ้ำ)
  static DateTime? greeted;
  static DateTime? cheered;

  double _now = 0, _onceEnd = -1, _hold = -1, _hotAt = -1, _lowAt = -1, _onAt = -1, _offAt = -1, _idleNext = -1, _pointBatt = -99, _stopAt = -1;
  String _once = '', _held = '', _lastIdle = '';
  bool? _eng;
  bool _asleep = false;

  void _play(String a, double sec) {
    _once = a;
    _onceEnd = _now + sec;
  }

  /// แตะตัวละคร
  void touch(bool head, AppSettings s) {
    if (s.a3dActs & kActTouch == 0) return;
    if (_asleep) {
      _asleep = false;
      _stopAt = _now;
      _play('wake', 1.1);
      return;
    }
    _play(head ? 'pat' : 'wave', head ? 2.4 : 2.6);
  }

  /// สถิติใหม่ของรอบล่าสุดไหม (ดีกว่าทุกรอบก่อนหน้า · รอบแรกนับด้วย)
  static bool isRecord(List<Map<String, double>> newestFirst) {
    if (newestFirst.isEmpty) return false;
    for (final k in const ['0-60', '0-100', '201m', '402m']) {
      final v = newestFirst.first[k];
      if (v == null) continue;
      var best = true;
      for (final o in newestFirst.skip(1)) {
        final p = o[k];
        if (p != null && p <= v) best = false;
      }
      if (best) return true;
    }
    return false;
  }

  ActOut next(Frame f, AnimeState st, {required bool on, bool talking = false, bool record = false, Rect? Function(String metric)? slot}) {
    final m = f.s.a3dActs;
    bool has(int b) => m & b != 0;
    final t = f.time;
    if (t < _now - 1) {
      // นาฬิกาเริ่มใหม่ (เปลี่ยนหน้า)
      _onceEnd = _hold = _hotAt = _lowAt = _onAt = _offAt = _idleNext = _stopAt = -1;
      _pointBatt = -99;
      _once = _held = '';
    }
    _now = t;
    final moving = f.speed > 3;
    if (moving) {
      _stopAt = -1;
    } else if (_stopAt < 0) {
      _stopAt = t;
    }
    final stopS = _stopAt < 0 ? 0.0 : t - _stopAt;

    // ---- ติด / ดับเครื่อง (นิ่ง 0.8 วิ กันค่ากระพริบ)
    if (on) {
      _offAt = -1;
      if (_onAt < 0) _onAt = t;
      if (_eng != true && t - _onAt > 0.8) {
        final wall = DateTime.now();
        final again = greeted != null && wall.difference(greeted!).inSeconds < (_eng == null ? 1800 : 60);
        _eng = true;
        if (has(kActWave) && !again) _play('wave', 3.2);
        greeted = wall;
      }
    } else {
      _onAt = -1;
      if (_offAt < 0) _offAt = t;
      if (_eng != false && t - _offAt > 0.8) {
        if (_eng == true && has(kActWave)) _play('bye', 3.4);
        _eng = false;
      }
    }
    if (record && has(kActCheer)) _play('cheer', 3.4);

    // ---- หลับ / ตื่น
    if (_asleep && (moving || f.rpm > 2500 || st.mood == 'hot' || talking)) {
      _asleep = false;
      _play('wake', 1.1);
    }

    final base = moving && has(kActWheel) ? 'wheel' : '';
    ActOut out(String a, {double ax = 0, double ay = 0}) => ActOut(a, base: base, ax: ax, ay: ay);
    ActOut? point(String metric) {
      if (!has(kActPoint) || slot == null) return null;
      final r = slot(metric);
      if (r == null) return null;
      return out('point', ax: ((r.center.dx - 500) / 480).clamp(-1.0, 1.0), ay: ((170 - r.center.dy) / 230).clamp(-1.0, 1.0));
    }

    if (_once == 'pat' || _once == 'wake') {
      if (t < _onceEnd) return out(_once);
      _once = '';
    }

    // ---- ร้อน: ชี้ช่องก่อน แล้วพัด / ปาดเหงื่อสลับกัน ชี้ซ้ำทุก ~40 วิ
    if (st.mood == 'hot') {
      if (_hotAt < 0) _hotAt = t;
      final x = (t - _hotAt) % 40;
      if (x < 3.4) {
        final p = point(f.ectHot ? 'COOLANT' : 'CVT TEMP');
        if (p != null) return p;
      }
      if (has(kActHot)) return out(x % 12 < 6.8 ? 'fan' : 'wipe');
    } else {
      _hotAt = -1;
    }

    // ---- redline / เร่ง: ค้างท่าไว้อย่างน้อย 1.3 วิ ไม่ให้ยกมือขึ้นลงรัว
    String? want;
    if (st.mood == 'red' && has(kActStop)) want = 'stop';
    if (want != null) {
      _held = want;
      _hold = t + 1.3;
    }
    if (_held == 'stop' && t < _hold) return out('stop');

    // ---- ไฟแบตต่ำตอนเครื่องติด (เกิน 3 วิ = ไม่ใช่ตอนสตาร์ต)
    if (on && f.volt != null && f.volt! < 11.8) {
      if (_lowAt < 0) _lowAt = t;
      if (t - _lowAt > 3) {
        if (t - _pointBatt > 45) _pointBatt = t;
        if (t - _pointBatt < 4) {
          final p = point('VOLT');
          if (p != null) return p;
        }
      }
    } else {
      _lowAt = -1;
    }

    if (_once.isNotEmpty) {
      if (t < _onceEnd) return out(_once);
      _once = '';
    }
    if (talking && has(kActTalk)) return out('talk');

    // ---- เต้น / ท่าจากไฟล์
    final always = f.s.a3dMotionWhen == 1;
    if (has(kActMotion) && (always || stopS > 4)) return out(f.s.a3dMotion.isEmpty ? 'dance' : 'motion');

    if (st.mood == 'go' && has(kActPunch)) {
      _held = 'punch';
      _hold = t + 1.3;
    }
    if (_held == 'punch' && t < _hold) return out('punch');

    // ---- จอด
    if (moving) {
      _idleNext = -1;
      return out('');
    }
    if (has(kActNap) && (_asleep || stopS > 180)) {
      _asleep = true;
      return out('nap');
    }
    if (has(kActIdle) && stopS > 5) {
      if (_idleNext < 0) _idleNext = t + 1.5;
      if (t >= _idleNext) {
        final l = [for (final a in const [('stretch', 4.0), ('hip', 5.0), ('look', 4.6), ('tilt', 5.0)]) if (a.$1 != _lastIdle) a];
        final a = l[_rnd.nextInt(l.length)];
        _lastIdle = a.$1;
        _play(a.$1, a.$2);
        _idleNext = t + a.$2 + 6 + _rnd.nextDouble() * 8;
        return out(a.$1);
      }
    }
    return out('');
  }
}

/// ช่องบนหน้า 3D ที่โชว์ค่านี้อยู่ (พิกัดหน้าเกจ 1000x460) · null = ไม่ได้โชว์
Rect? a3dSlotOf(AppSettings s, String metric) {
  const rects = [
    Rect.fromLTRB(20, 218, 270, 288), Rect.fromLTRB(20, 300, 270, 370), Rect.fromLTRB(730, 218, 980, 288), Rect.fromLTRB(730, 300, 980, 370),
    Rect.fromLTRB(20, 46, 270, 206), Rect.fromLTRB(730, 46, 980, 146), Rect.fromLTRB(730, 148, 980, 206), //
  ];
  const def = ['COOLANT', 'VOLT', 'IAT', 'TPS', 'SPEED', 'RPM', ''];
  for (var i = 0; i < rects.length; i++) {
    final v = s.pageSlot('a3d', i);
    if (v.isEmpty ? def[i] == metric : v == 'm:$metric') return rects[i];
  }
  return null;
}

/// เลือกไฟล์ท่า .vrma → ก๊อปเก็บในแอป · คืนข้อความผิดพลาด (null = สำเร็จ, '' = ยกเลิก)
Future<String?> pickMotion(AppSettings s) async {
  final src = await Native.pickFile();
  if (src == null) return (await Native.pickInfo()).contains('· ok') ? 'อ่านไฟล์ที่เลือกไม่ได้ ลองย้ายไฟล์มาไว้ในโฟลเดอร์ดาวน์โหลดของเครื่องก่อน' : '';
  final f = File(src);
  try {
    final len = await f.length();
    if (len > 40 << 20) return 'ไฟล์ท่าทางใหญ่เกินไป (ไม่เกิน 40 MB)';
    final b = await f.readAsBytes();
    final why = vrmaProblem(b);
    if (why != null) return why;
    final docs = await getApplicationDocumentsDirectory();
    final dst = '${docs.path}/motion_${DateTime.now().millisecondsSinceEpoch}.vrma';
    await f.copy(dst);
    final old = s.a3dMotion;
    s.a3dMotion = dst;
    if (old.isNotEmpty) {
      try {
        File(old).deleteSync();
      } catch (_) {}
    }
    AppLog.i('ท่าจากไฟล์: ใส่แล้ว ${len ~/ 1024} KB');
    return null;
  } catch (e) {
    AppLog.i('ท่าจากไฟล์: คัดลอกไม่ได้ $e');
    return 'คัดลอกไฟล์ไม่ได้ (พื้นที่เต็มหรือเปล่า)';
  } finally {
    try {
      f.deleteSync();
    } catch (_) {}
  }
}

/// ไฟล์นี้ใช้เป็นท่าทางไม่ได้เพราะอะไร · null = ใช้ได้
String? vrmaProblem(List<int> b) {
  if (b.length < 20 || String.fromCharCodes(b.sublist(0, 4)) != 'glTF') return 'ไฟล์นี้ไม่ใช่ท่าทาง ใช้ได้เฉพาะ .vrma';
  final n = b[12] | b[13] << 8 | b[14] << 16 | b[15] << 24;
  if (n <= 0 || 20 + n > b.length) return 'ไฟล์ท่าทางไม่สมบูรณ์';
  final j = utf8.decode(b.sublist(20, 20 + n), allowMalformed: true);
  if (j.contains('VRMC_vrm_animation')) return null;
  return j.contains('"VRMC_vrm"') || j.contains('"VRM"') ? 'ไฟล์นี้เป็นตัวละคร ไม่ใช่ท่าทาง ต้องใส่ที่ "ตัวละคร 3D"' : 'ไฟล์นี้ไม่มีท่าทางแบบ .vrma';
}

// ---------------------------------------------------------------------------
// หน้าสวิตช์ (โหมดเซอร์วิส)
// ---------------------------------------------------------------------------
class A3dActsPage extends StatefulWidget {
  const A3dActsPage({super.key, required this.hub});
  final DataHub hub;
  @override
  State<A3dActsPage> createState() => _A3dActsPageState();
}

class _A3dActsPageState extends State<A3dActsPage> {
  final _listKey = GlobalKey();
  final _step = <int, int>{};
  bool _busy = false;
  AppSettings get s => widget.hub.settings;

  void _try(int bit, List<String> l) {
    final i = _step[bit] ?? 0;
    _step[bit] = (i + 1) % l.length;
    Avatar3d.tryAct(l[i]);
  }

  Future<void> _pick() async {
    final msg = ScaffoldMessenger.maybeOf(context);
    setState(() => _busy = true);
    final r = await pickMotion(s);
    if (r == null) {
      s.a3dActs |= kActMotion;
      Avatar3d.tryAct('motion', sec: 12);
    } else if (r.isNotEmpty && msg != null && msg.mounted) {
      msg.showSnackBar(SnackBar(content: Text(r), duration: const Duration(seconds: 6)));
    }
    if (mounted) setState(() => _busy = false);
  }

  void _clear() {
    final old = s.a3dMotion;
    s.a3dMotion = '';
    try {
      if (old.isNotEmpty) File(old).deleteSync();
    } catch (_) {}
  }

  Widget _motion() => Padding(
        padding: const EdgeInsets.only(left: 56),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ValueListenableBuilder<Map<String, dynamic>>(
            valueListenable: Avatar3d.info,
            builder: (_, m, __) {
              final st = '${m['motion'] ?? ''}'.split(' ');
              final ok = st.length == 3 && st[0] == 'ok';
              return ListTile(
                dense: true,
                title: Text(s.a3dMotion.isEmpty ? 'เลือกไฟล์ท่า (.vrma)' : 'ใส่ไฟล์ท่าแล้ว · แตะเพื่อเปลี่ยน'),
                subtitle: Text(
                    s.a3dMotion.isEmpty
                        ? 'ใช้ไฟล์ที่เจ้าของอนุญาต · เก็บไว้ในเครื่องนี้เท่านั้น'
                        : ok
                            ? 'ยาว ${st[1]} วินาที · ขยับ ${st[2]} ข้อต่อ'
                            : '${m['motion'] ?? ''}',
                    style: TextStyle(color: Ui.text3, fontSize: 12)),
                trailing: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : s.a3dMotion.isEmpty
                        ? const Icon(Icons.file_open_outlined)
                        : IconButton(icon: const Icon(Icons.delete_outline), onPressed: _clear),
                onTap: _busy ? null : _pick,
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (v, n) in const [(0, 'เฉพาะตอนจอด'), (1, 'ตลอดเวลา')])
                ChoiceChip(label: Text(n), selected: s.a3dMotionWhen == v, onSelected: (_) => s.a3dMotionWhen = v),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Ui.bg,
        appBar: AppBar(backgroundColor: Ui.panel, title: const Text('ท่าทางตัวละคร 3D')),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: s,
            builder: (context, _) {
              final preview = Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                AspectRatio(aspectRatio: 1000 / 520, child: Anime3dPage(hub: widget.hub, preview: true, still: true)),
                const SizedBox(height: 8),
                Text('กด ▶ เพื่อลองดูท่า · ต้องเป็นโมเดล .vrm', style: TextStyle(color: Ui.text3, fontSize: 12.5)),
              ]);
              final list = ListView(key: const PageStorageKey('a3dacts'), padding: const EdgeInsets.only(bottom: 24), children: [
                if (s.a3dPath.isEmpty)
                  ListTile(
                    leading: Icon(Icons.view_in_ar_outlined, color: Ui.accent),
                    title: const Text('ยังไม่ได้เลือกโมเดล 3D'),
                    subtitle: Text('แตะเพื่อเลือกไฟล์ .vrm ก่อน', style: TextStyle(color: Ui.text3, fontSize: 12)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AnimeSetupPage(id: 'a3d', hub: widget.hub))),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Wrap(spacing: 8, children: [
                    OutlinedButton(onPressed: () => s.a3dActs = 0xFFF, child: const Text('เปิดทั้งหมด')),
                    OutlinedButton(onPressed: () => s.a3dActs = 0, child: const Text('ปิดทั้งหมด')),
                  ]),
                ),
                for (final (bit, name, info, l) in kA3dActs) ...[
                  ListTile(
                    leading: IconButton(icon: Icon(Icons.play_circle_outline, color: Ui.accent), tooltip: 'ลอง', onPressed: () => _try(bit, l)),
                    title: Text(name),
                    subtitle: Text(info, style: TextStyle(color: Ui.text3, fontSize: 12)),
                    trailing: Switch(value: s.a3dActs & bit != 0, onChanged: (v) => s.a3dActs = v ? s.a3dActs | bit : s.a3dActs & ~bit),
                  ),
                  if (bit == kActMotion) _motion(),
                ],
              ]);
              return LayoutBuilder(
                builder: (context, box) => box.maxWidth > box.maxHeight
                    ? Row(children: [
                        Expanded(child: Padding(padding: const EdgeInsets.all(12), child: preview)),
                        Expanded(child: KeyedSubtree(key: _listKey, child: list)),
                      ])
                    : Column(children: [preview, Expanded(child: KeyedSubtree(key: _listKey, child: list))]),
              );
            },
          ),
        ),
      );
}
