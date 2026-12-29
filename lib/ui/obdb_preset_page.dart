// obdb_preset_page.dart — พรีเซ็ตรถ Honda ทุกรุ่น ทุกค่า (ข้อมูลจาก OBDb · CC BY-SA 4.0) · อยู่ในโหมดเซอร์วิส
//  แต่ละค่าบอก: ปีที่มีรถจริงยืนยัน · กล่อง / คำสั่ง / สูตร · ตัวอย่างค่าจริง → ใส่ CVT TEMP / Custom PID 1-12
import 'package:flutter/material.dart' hide Text;

import '../data/custom_pid.dart';
import '../data/native.dart';
import '../data/obdb_presets.dart';
import '../i18n.dart';
import '../platform_info.dart';
import '../settings.dart';
import 'ui_theme.dart';

/// เพิ่มทุกครั้งที่ตั้ง CVT TEMP จากนอกหน้า CVT (ให้ช่อง header / คำสั่งโหลดค่าใหม่)
int gCvtExtGen = 0;

String _num(double v, int dec) => v == v.roundToDouble() && dec == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(dec.clamp(0, 3));

/// หน้าเต็ม (เปิดจากที่อื่น)
class ObdbPresetPage extends StatelessWidget {
  const ObdbPresetPage({super.key, required this.settings});
  final AppSettings settings;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Ui.bg,
        appBar: AppBar(backgroundColor: Ui.panel, title: const Text('พรีเซ็ตรถ Honda (OBDb)')),
        body: ObdbPresetView(settings: settings),
      );
}

/// ตัวเลือกพรีเซ็ต (ใช้ในแท็บโหมดเซอร์วิส)
class ObdbPresetView extends StatefulWidget {
  const ObdbPresetView({super.key, required this.settings, this.top});
  final AppSettings settings;
  /// การ์ดบนสุดของรายการ (โหมดเซอร์วิส: อุณหภูมิเกียร์ CVT)
  final Widget? top;
  @override
  State<ObdbPresetView> createState() => _ObdbPresetViewState();
}

class _ObdbPresetViewState extends State<ObdbPresetView> {
  AppSettings get s => widget.settings;
  bool get _cvtOk => !kLivelog; // Didislivelog ไม่มีช่อง CVT TEMP → ใส่ Custom PID แทน

  int _car = 0;
  String _cat = '';
  String _q = '';

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  void _toCvt(ObdbCar car, ObdbSig g) {
    s.cvtHdr = g.hdr;
    s.cvtReq = g.cmd;
    s.cvtByte = g.cvtByte;
    s.cvtFml = 0; // A-40
    s.cvtTempOn = true;
    gCvtExtGen++;
    setState(() {});
    _snack('ตั้ง CVT TEMP = ${car.title} · ${g.name} แล้ว');
  }

  void _toSlot(ObdbCar car, ObdbSig g, int k) {
    s.setCustomPid(k, CustomPid({
      'on': true, 'name': g.short, 'unit': g.unit, 'hdr': g.hdr, 'cmd': g.cmd,
      'f': g.formula, 'lo': g.lo, 'hi': g.hi, 'dec': g.dec.clamp(0, 2),
    }));
    setState(() {});
    _snack('ใส่ "${g.short}" (${car.title}) ในช่อง ${k + 1} แล้ว');
  }

  int get _free {
    for (var k = 0; k < AppSettings.nCustom; k++) {
      if (!s.customPid(k).valid) return k;
    }
    return -1;
  }

  List<ObdbSig> _list(ObdbCar car) {
    final q = _q.trim().toLowerCase();
    return [
      for (final g in car.sigs)
        if ((_cat.isEmpty || g.cat == _cat) &&
            (q.isEmpty ||
                g.name.toLowerCase().contains(q) ||
                g.short.toLowerCase().contains(q) ||
                g.cmd.toLowerCase().contains(q) ||
                g.gen.toLowerCase().contains(q) ||
                g.years.contains(q)))
          g,
    ];
  }

  Widget _sig(ObdbCar car, ObdbSig g) {
    final u = g.unit == 'C' ? '°C' : g.unit;
    final free = _free;
    return Card(
      color: Ui.panel,
      margin: const EdgeInsets.fromLTRB(12, 3, 12, 3),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 2, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              RichText(text: TextSpan(children: [
                TextSpan(text: g.short, style: TextStyle(color: Ui.text, fontWeight: FontWeight.w800, fontSize: 14.5)),
                TextSpan(text: '  ${g.name}', style: TextStyle(color: Ui.text2, fontSize: 12.5)),
              ])),
              const SizedBox(height: 2),
              Text('ปี ${g.years}${g.gen.isEmpty ? '' : ' · ${g.gen}'}',
                  style: const TextStyle(color: Color(0xFF6CD98A), fontSize: 12)),
              Text('${g.hdr} · ${g.cmd} · ${g.formula}${u.isEmpty ? '' : ' · $u'}',
                  style: TextStyle(color: Ui.text3, fontSize: 12, fontFamily: 'monospace')),
              if (g.nEx > 0)
                Text(
                    'ตัวอย่างรถปี ${g.exYear}: ${_num(g.exVal, g.dec)}${u.isEmpty ? '' : ' $u'}'
                    '${g.vary ? '' : ' · ค่าในตัวอย่างไม่เปลี่ยน'}',
                    style: TextStyle(color: Ui.text3, fontSize: 11.5)),
            ]),
          ),
          PopupMenuButton<int>(
            tooltip: tr('ใส่ช่อง'),
            icon: const Icon(Icons.add_circle_outline),
            itemBuilder: (_) => [
              if (free >= 0)
                PopupMenuItem(value: free, child: Text('ใส่ช่องว่างถัดไป (ช่อง ${free + 1})')),
              if (g.isAtf && _cvtOk)
                PopupMenuItem(
                  value: -1,
                  child: Text('ใส่ CVT TEMP${s.cvtTempOn && s.cvtReq.length >= 4 ? ' (แทน ${s.cvtReq})' : ''}'),
                ),
              for (var k = 0; k < AppSettings.nCustom; k++)
                PopupMenuItem(
                  value: k,
                  child: Text('ช่อง ${k + 1}${s.customPid(k).valid ? ' (แทน ${s.customPid(k).label})' : ' (ว่าง)'}'),
                ),
            ],
            onSelected: (k) => k < 0 ? _toCvt(car, g) : _toSlot(car, g, k),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final car = kObdbCars[_car.clamp(0, kObdbCars.length - 1)];
    final cats = <String, int>{};
    for (final g in car.sigs) {
      cats[g.cat] = (cats[g.cat] ?? 0) + 1;
    }
    if (_cat.isNotEmpty && !cats.containsKey(_cat)) _cat = '';
    final list = _list(car);
    final used = [for (var k = 0; k < AppSettings.nCustom; k++) if (s.customPid(k).valid) k].length;
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: list.length + 2,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (widget.top != null) widget.top!,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                  'ค่าเฉพาะ Honda ทุกรุ่นที่มีรถจริงตอบในฐานข้อมูล OBDb (สูตรตรวจกับคำตอบจริงแล้ว) · กด + เพื่อใส่ Custom PID 1-${AppSettings.nCustom} '
                  'แล้วไปเลือกโชว์ในหน้าปัด / Launcher / Live data · ใช้แล้ว $used/${AppSettings.nCustom} ช่อง\n'
                  'ปีที่ยืนยันส่วนใหญ่เป็นรถขายอเมริกา รถไทยรุ่นเดียวกันน่าจะเหมือนกันแต่ต้องลองกับรถจริง · ต้องเป็นรถ CAN (Jazz GD K-Line ใช้ไม่ได้)\n'
                  'Superlink: ช่อง 5-${AppSettings.nCustom} ต้องอัปเดตเฟิร์มแวร์ 2026.12.25 ขึ้นไป',
                  style: TextStyle(color: Ui.text3, fontSize: 12.5)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Row(children: [
                DropdownButton<int>(
                  value: _car,
                  items: [
                    for (var k = 0; k < kObdbCars.length; k++)
                      DropdownMenuItem(value: k, child: Text('${kObdbCars[k].title} (${kObdbCars[k].sigs.length})')),
                  ],
                  onChanged: (v) => setState(() {
                    _car = v ?? 0;
                    _cat = '';
                  }),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                        isDense: true, prefixIcon: const Icon(Icons.search, size: 20), hintText: tr('ค้นหา เช่น misfire / 2201 / FD')),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ),
              ]),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
              child: Row(children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                      label: Text('ทั้งหมด ${car.sigs.length}'), selected: _cat.isEmpty, onSelected: (_) => setState(() => _cat = '')),
                ),
                for (final c in kObdbCats)
                  if (cats.containsKey(c))
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                          label: Text('$c ${cats[c]}'), selected: _cat == c, onSelected: (_) => setState(() => _cat = _cat == c ? '' : c)),
                    ),
              ]),
            ),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('ไม่พบค่าที่ค้นหา', style: TextStyle(color: Ui.text3)),
              ),
          ]);
        }
        if (i == list.length + 1) return const ObdbCreditLine();
        return _sig(car, list[i - 1]);
      },
    );
  }
}

/// บรรทัดเครดิต OBDb (แตะ = เปิดเว็บ)
class ObdbCreditLine extends StatelessWidget {
  const ObdbCreditLine({super.key});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => Native.openUrl(kObdbUrl),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: [
            Icon(Icons.info_outline, size: 16, color: Ui.text3),
            const SizedBox(width: 8),
            Expanded(child: Text(kObdbCredit, style: TextStyle(color: Ui.text3, fontSize: 11.5))),
          ]),
        ),
      );
}

/// หน้าเครดิตเต็ม (โหมดเซอร์วิส): แหล่งข้อมูล + สัญญาอนุญาต + ค่าที่นำมาใช้ทั้งหมด
class ObdbCreditView extends StatelessWidget {
  const ObdbCreditView({super.key});
  @override
  Widget build(BuildContext context) {
    TextStyle st(double sz, {bool b = false, Color? c}) =>
        TextStyle(color: c ?? Ui.text, fontSize: sz, fontWeight: b ? FontWeight.w700 : FontWeight.w400);
    final rows = <Object>[for (final car in kObdbCars) ...[car, ...car.sigs]];
    final total = kObdbCars.fold<int>(0, (a, c) => a + c.sigs.length);
    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: rows.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('OBDb — Open Vehicle Database', style: st(16, b: true)),
            const SizedBox(height: 4),
            Text(
                'พรีเซ็ตรถ Honda ($total ค่า ${kObdbCars.length} รุ่น) ดัดแปลงจากข้อมูลของ OBDb โดยผู้ร่วมพัฒนา\n'
                'สัญญาอนุญาต Creative Commons Attribution-ShareAlike 4.0 (CC BY-SA 4.0)\n'
                'การดัดแปลง: เลือกเฉพาะค่าที่มีรถจริงตอบในชุดทดสอบ แปลงเป็นสูตรแบบ Torque ตรวจสูตรกับคำตอบจริง ย่อชื่อและจัดหมวดเป็นภาษาไทย',
                style: st(13, c: Ui.text2)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              OutlinedButton(onPressed: () => Native.openUrl(kObdbUrl), child: const Text('github.com/OBDb')),
              OutlinedButton(onPressed: () => Native.openUrl(kObdbLicenseUrl), child: const Text('CC BY-SA 4.0')),
            ]),
            const SizedBox(height: 14),
            Text('opendbc — comma.ai', style: st(16, b: true)),
            const SizedBox(height: 4),
            Text('ตำแหน่งบิตไฟเลี้ยว / ไฟหน้า ของ Honda บน CAN · Copyright (c) 2020, Comma.ai, Inc. · MIT License', style: st(13, c: Ui.text2)),
            const SizedBox(height: 6),
            OutlinedButton(onPressed: () => Native.openUrl('https://github.com/commaai/opendbc/blob/master/LICENSE'), child: const Text('github.com/commaai/opendbc')),
            const Divider(height: 24),
          ]);
        }
        final r = rows[i - 1];
        if (r is ObdbCar) {
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('${r.title}  (OBDb/${r.repo})', style: st(13.5, b: true)),
          );
        }
        final g = r as ObdbSig;
        return Padding(
          padding: const EdgeInsets.only(left: 10, top: 2),
          child: SelectableText('${g.id} · ${g.hdr} ${g.cmd} ${g.formula} · ปี ${g.years}',
              style: TextStyle(color: Ui.text3, fontSize: 12, fontFamily: 'monospace')),
        );
      },
    );
  }
}
