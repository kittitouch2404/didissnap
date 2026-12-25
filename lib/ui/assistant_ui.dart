// assistant_ui.dart — ผู้ช่วยเตือน: กล่องข้อความมุมจอ + หน้าตั้งค่า
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import 'package:path_provider/path_provider.dart';

import '../data/assistant.dart';
import '../data/native.dart';
import '../i18n.dart';
import '../settings.dart';
import 'cached_gif.dart';

/// ตัวละคร (รูป / GIF ที่ใส่เอง · ไม่มี = ไอคอน)
class AssistantAvatar extends StatelessWidget {
  const AssistantAvatar({super.key, required this.path, this.size = 64, this.light = false});
  final String path;
  final double size;
  /// ธีมฟ้า-ขาว: กรอบขาว + วงแสงลอยเหนือหัว
  final bool light;
  @override
  Widget build(BuildContext context) {
    final f = File(path);
    Widget child;
    if (path.isEmpty || !f.existsSync()) {
      child = Icon(Icons.support_agent, size: size * 0.6, color: Colors.white);
    } else if (path.toLowerCase().endsWith('.gif')) {
      child = CachedGif(key: ValueKey(path), path: path, maxW: (size * 2).round(), holdable: false);
    } else {
      child = Image.file(f, fit: BoxFit.cover, cacheWidth: (size * 2).round(), gaplessPlayback: true);
    }
    final pic = ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Container(width: size, height: size, color: light ? const Color(0xFFDDEFFF) : const Color(0xFF2A2D34), alignment: Alignment.center, child: child),
    );
    if (!light) return pic;
    return SizedBox(
      width: size + 6,
      height: size + 6 + size * 0.22,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * 0.26),
              border: Border.all(color: const Color(0xFF8FD3FF), width: 1.5)),
          child: pic,
        ),
        Positioned(top: 0, child: CustomPaint(size: Size(size * 0.7, size * 0.2), painter: _HaloPainter())),
      ]),
    );
  }
}

/// วงแสงรูปวงรีลอยเหนือตัวละคร (วาดเอง)
class _HaloPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromLTWH(0, 0, s.width, s.height);
    c.drawOval(r.inflate(2), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = const Color(0x558FD3FF));
    c.drawOval(r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = const Color(0xFF6EC6FF));
    c.drawOval(r.deflate(3), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFFFB3D9));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// กล่องข้อความผู้ช่วย (วางมุมซ้ายล่างเหนือทุกหน้า) · หายเองใน 8 วิ · แตะเพื่อปิด
class AssistantBubble extends StatefulWidget {
  const AssistantBubble({super.key, required this.as, required this.settings});
  final DriveAssistant as;
  final AppSettings settings;
  @override
  State<AssistantBubble> createState() => _AssistantBubbleState();
}

class _AssistantBubbleState extends State<AssistantBubble> {
  AssistMsg? _m;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    widget.as.msg.addListener(_on);
  }

  @override
  void dispose() {
    widget.as.msg.removeListener(_on);
    _hide?.cancel();
    super.dispose();
  }

  void _on() {
    final m = widget.as.msg.value;
    if (m == null || !mounted) return;
    setState(() => _m = m);
    _hide?.cancel();
    _hide = Timer(Duration(seconds: m.$2 >= 2 ? 12 : 8), () {
      if (mounted) setState(() => _m = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    final light = widget.settings.asTheme == 1;
    final col = m == null
        ? Colors.transparent
        : (light
            ? [const Color(0xFF6EC6FF), const Color(0xFFFFA94D), const Color(0xFFFF5C7A)]
            : [const Color(0xFF3A7BD5), const Color(0xFFE8A33A), const Color(0xFFE5484D)])[m.$2.clamp(0, 2)];
    return IgnorePointer(
      ignoring: m == null,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: m == null
            ? const SizedBox.shrink()
            : GestureDetector(
                key: ValueKey(m.$3),
                onTap: () {
                  _hide?.cancel();
                  Native.ttsStop();
                  setState(() => _m = null);
                },
                child: Material(
                  type: MaterialType.transparency,
                  child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    AssistantAvatar(path: widget.settings.asPic, size: 64, light: light),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        decoration: BoxDecoration(
                          color: light ? const Color(0xF7F7FBFF) : const Color(0xEE16181D),
                          borderRadius: light
                              ? const BorderRadius.only(
                                  topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomRight: Radius.circular(20), bottomLeft: Radius.circular(6))
                              : const BorderRadius.only(
                                  topLeft: Radius.circular(14), topRight: Radius.circular(14), bottomRight: Radius.circular(14), bottomLeft: Radius.circular(4)),
                          border: Border.all(color: col, width: light ? 2.5 : 2),
                          boxShadow: light ? const [BoxShadow(color: Color(0x332E6FB0), blurRadius: 10, offset: Offset(0, 3))] : null,
                        ),
                        child: Text(m.$1,
                            style: TextStyle(color: light ? const Color(0xFF1D3557) : Colors.white, fontSize: 17, height: 1.35, fontWeight: light ? FontWeight.w600 : FontWeight.w400)),
                      ),
                    ),
                  ]),
                ),
              ),
      ),
    );
  }
}

/// หน้าตั้งค่าผู้ช่วยเตือน
class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key, required this.settings, required this.as});
  final AppSettings settings;
  final DriveAssistant as;
  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  AppSettings get s => widget.settings;
  String _tts = '';

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    var st = await Native.ttsStatus();
    for (var i = 0; i < 6 && st == 'init'; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      st = await Native.ttsStatus();
    }
    if (mounted) setState(() => _tts = st);
  }

  Future<void> _pickPic() async {
    final src = await Native.pickImageFile();
    if (src == null) return;
    try {
      final f = File(src);
      final head = await f.openRead(0, 12).fold<List<int>>([], (a, b) => a..addAll(b));
      String? ext;
      if (head.length >= 3 && head[0] == 0xFF && head[1] == 0xD8) {
        ext = '.jpg';
      } else if (head.length >= 4 && head[0] == 0x89 && head[1] == 0x50) {
        ext = '.png';
      } else if (head.length >= 4 && String.fromCharCodes(head.sublist(0, 4)) == 'GIF8') {
        ext = '.gif';
      } else if (head.length >= 12 && String.fromCharCodes(head.sublist(8, 12)) == 'WEBP') {
        ext = '.webp';
      }
      if (ext == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ใช้ได้เฉพาะรูป JPG / PNG / WEBP / GIF')));
        return;
      }
      final docs = await getApplicationDocumentsDirectory();
      final dst = '${docs.path}/assistant_${DateTime.now().millisecondsSinceEpoch}$ext';
      await f.copy(dst);
      final old = s.asPic;
      s.asPic = dst;
      if (old.isNotEmpty && old != dst) {
        try {
          File(old).deleteSync();
        } catch (_) {}
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Widget _step(String title, int v, int lo, int hi, int step, void Function(int) set, String Function(int) fmt) => ListTile(
        dense: true,
        title: Text(title),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(onPressed: v > lo ? () => setState(() => set((v - step).clamp(lo, hi))) : null, icon: const Icon(Icons.remove)),
          SizedBox(width: 90, child: Text(fmt(v), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
          IconButton(onPressed: v < hi ? () => setState(() => set((v + step).clamp(lo, hi))) : null, icon: const Icon(Icons.add)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final ttsMsg = switch (_tts) {
      'ok' => ('มีเสียงอ่านภาษาไทยแล้ว', Colors.greenAccent),
      'no-thai' => ('เครื่องนี้ยังไม่มีเสียงอ่านภาษาไทย — กด "ตั้งค่าเสียงอ่าน" แล้วเลือก Google / ลงข้อมูลเสียงภาษาไทย', Colors.amber),
      'none' => ('เครื่องนี้ไม่มีระบบเสียงอ่าน — ลงแอป "Google Speech Services" จาก Play Store แล้วเลือกภาษาไทย', Colors.redAccent),
      'init' => ('กำลังเช็กเสียงอ่าน...', Colors.grey),
      _ => ('เช็กเสียงอ่านไม่ได้', Colors.grey),
    };
    return Scaffold(
      appBar: AppBar(title: const Text('ผู้ช่วยเตือน')),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) => ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          SwitchListTile(
            title: const Text('เปิดผู้ช่วยเตือน'),
            subtitle: const Text('พูดเตือน + กล่องข้อความมุมจอ · ทำงานในเครื่อง ไม่ใช้เน็ต'),
            value: s.asOn,
            onChanged: (v) => s.asOn = v,
          ),
          SwitchListTile(
            title: const Text('พูดออกเสียง (ภาษาไทย)'),
            subtitle: const Text('ปิด = โชว์แค่กล่องข้อความ'),
            value: s.asVoice,
            onChanged: (v) => s.asVoice = v,
          ),
          ListTile(
            dense: true,
            leading: Icon(Icons.record_voice_over, color: ttsMsg.$2),
            title: Text(ttsMsg.$1, style: TextStyle(color: ttsMsg.$2)),
            trailing: Wrap(spacing: 6, children: [
              OutlinedButton(onPressed: () => widget.as.test(), child: const Text('ทดสอบเสียง')),
              OutlinedButton(
                onPressed: () async {
                  await Native.ttsSettings();
                  Future.delayed(const Duration(seconds: 1), _check);
                },
                child: const Text('ตั้งค่าเสียงอ่าน'),
              ),
            ]),
          ),
          const Divider(),
          ListTile(
            leading: AssistantAvatar(path: s.asPic, size: 52, light: s.asTheme == 1),
            title: const Text('ตัวละคร'),
            subtitle: const Text('รูป / GIF ที่โชว์ข้างกล่องข้อความ (สี่เหลี่ยมจัตุรัสสวยสุด)'),
            trailing: Wrap(spacing: 6, children: [
              OutlinedButton(onPressed: _pickPic, child: const Text('เลือกรูป')),
              if (s.asPic.isNotEmpty) TextButton(onPressed: () => s.asPic = '', child: const Text('ใช้ไอคอน')),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              const Text('น้ำเสียง'),
              for (final st in const [(0, 'สุภาพ'), (1, 'เป็นกันเอง'), (2, 'กวน ๆ'), (3, 'ผู้ช่วยนักเรียน (ร่าเริง)'), (4, 'รุ่นพี่สายชิล (ง่วง ๆ)')])
                ChoiceChip(
                  label: Text(st.$2),
                  selected: s.asStyle == st.$1,
                  onSelected: (_) {
                    s.asStyle = st.$1;
                    // ผู้ช่วยนักเรียน / รุ่นพี่สายชิล: ลงท้าย "ค่ะ" · เสียงสูงขึ้นนิด · กล่องฟ้า-ขาว (เปลี่ยนเองทีหลังได้)
                    if (st.$1 >= 3) {
                      s.asEnd = 1;
                      if (s.asPitch == 100) s.asPitch = st.$1 == 3 ? 115 : 105;
                      s.asTheme = 1;
                    }
                    widget.as.test();
                  },
                ),
            ]),
          ),
          if (s.asStyle >= 3)
            ListTile(
              dense: true,
              title: const Text('ผู้ช่วยเรียกเราว่า'),
              trailing: SizedBox(
                width: 180,
                child: TextFormField(
                  initialValue: s.asCall,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(isDense: true, hintText: 'เซนเซย์'),
                  onChanged: (v) => s.asCall = v.trim(),
                ),
              ),
            ),
          ListTile(
            dense: true,
            title: const Text('หน้าตากล่องข้อความ'),
            trailing: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('มืด')),
                ButtonSegment(value: 1, label: Text('ฟ้า-ขาว')),
              ],
              selected: {s.asTheme},
              onSelectionChanged: (v) {
                s.asTheme = v.first;
                widget.as.test();
              },
            ),
          ),
          ListTile(
            dense: true,
            title: const Text('ลงท้าย'),
            trailing: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('ครับ')),
                ButtonSegment(value: 1, label: Text('ค่ะ')),
                ButtonSegment(value: 2, label: Text('ไม่มี')),
              ],
              selected: {s.asEnd},
              onSelectionChanged: (v) => s.asEnd = v.first,
            ),
          ),
          _step('ความเร็วเสียงพูด', s.asRate, 50, 200, 10, (v) => s.asRate = v, (v) => '$v%'),
          _step('ความดังเสียงพูด', s.asVol, 10, 100, 10, (v) => s.asVol = v, (v) => '$v%'),
          _step('เสียงสูง / ต่ำ', s.asPitch, 50, 200, 5, (v) => s.asPitch = v, (v) => '$v%'),
          const Divider(),
          for (final r in DriveAssistant.rules) ...[
            SwitchListTile(dense: true, title: Text(r.$2), value: s.asRule(r.$1), onChanged: (v) => s.setAsRule(r.$1, v)),
            if (r.$1 == 'speed' && s.asRule('speed'))
              _step('   เตือนเมื่อเกิน', s.asSpeedKmh, 40, 220, 5, (v) => s.asSpeedKmh = v, (v) => '$v km/h'),
            if (r.$1 == 'cvt' && s.asRule('cvt'))
              _step('   เตือนเมื่อถึง', s.asCvtHot, 80, 140, 5, (v) => s.asCvtHot = v, (v) => '$v °C'),
            if (r.$1 == 'rest' && s.asRule('rest'))
              _step('   ขับต่อเนื่อง', s.asRestMin, 30, 240, 15, (v) => s.asRestMin = v, (v) => '$v นาที'),
          ],
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'น้ำร้อนใช้องศาเดียวกับ "เตือนความร้อนน้ำที่" ในหน้าปัด · น้ำมันเกียร์ต้องตั้ง CVT TEMP ก่อน · น้ำมันใกล้หมดต้องเป็นรถที่ส่งระดับน้ำมัน\n'
              'แต่ละเรื่องมีช่วงพัก ไม่พูดซ้ำถี่ · แตะกล่องข้อความเพื่อปิด / หยุดพูด',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
        ]),
      ),
    );
  }
}
