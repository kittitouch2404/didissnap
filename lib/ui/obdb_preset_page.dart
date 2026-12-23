// obdb_preset_page.dart — พรีเซ็ตรถ Honda แยกรุ่น (ข้อมูลจาก OBDb · CC BY-SA 4.0)
//  แต่ละค่าบอก: ปีที่มีรถจริงยืนยัน · คำสั่ง · สูตร · ตัวอย่างคำตอบจริง → เลือกใส่ CVT TEMP / Custom PID 1-4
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

/// ตัวอย่างแบบอ่านง่าย: ไบต์รอบ ๆ ไบต์ที่ใช้ + วิธีคิด
String obdbExample(ObdbSig g) {
  if (g.exYear == 0 || g.exData.length < 2) return '';
  final b = <String>[for (var i = 0; i + 1 < g.exData.length; i += 2) g.exData.substring(i, i + 2)];
  final from = (g.byte - 2).clamp(0, b.length), to = (g.byte + 3).clamp(0, b.length);
  final win = [for (var i = from; i < to; i++) i == g.byte ? '[${b[i]}]' : b[i]].join(' ');
  final hex = g.exRaw.toRadixString(16).padLeft(2, '0').toUpperCase();
  final calc = g.add == 0 ? '${g.exRaw}' : '${g.exRaw} ${g.add < 0 ? '−' : '+'} ${g.add.abs()}';
  final u = g.unit == 'C' ? ' °C' : '';
  return 'รถปี ${g.exYear} ตอบ: 62 ${g.cmd.substring(2, 4)} ${g.cmd.substring(4, 6)} … $win …\n'
      'ไบต์ ${g.byte} = $hex ($calc) → ${g.exVal.toStringAsFixed(0)}$u';
}

class ObdbPresetPage extends StatefulWidget {
  const ObdbPresetPage({super.key, required this.settings});
  final AppSettings settings;
  @override
  State<ObdbPresetPage> createState() => _ObdbPresetPageState();
}

class _ObdbPresetPageState extends State<ObdbPresetPage> {
  AppSettings get s => widget.settings;
  bool get _cvtOk => !kLivelog;   // Didislivelog ไม่มีช่อง CVT TEMP → ใส่ Custom PID แทน

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  void _toCvt(ObdbCar car, ObdbSig g) {
    s.cvtHdr = g.hdr;
    s.cvtReq = g.cmd;
    s.cvtByte = g.byte;
    s.cvtFml = 0;            // A-40 (ทุกค่าอุณหภูมิน้ำมันเกียร์ในรายการเป็นสูตรนี้)
    s.cvtTempOn = true;
    gCvtExtGen++;
    setState(() {});
    _snack('ตั้ง CVT TEMP = ${car.title} · ${g.cmd} แล้ว');
  }

  void _toSlot(ObdbCar car, ObdbSig g, int k) {
    s.setCustomPid(k, CustomPid({
      'on': true, 'name': g.name, 'unit': g.unit, 'hdr': g.hdr, 'cmd': g.cmd,
      'f': g.formula, 'lo': g.lo, 'hi': g.hi, 'dec': 0,
    }));
    setState(() {});
    _snack('ใส่ "${g.name}" (${car.title}) ในช่อง ${k + 1} แล้ว');
  }

  Widget _sig(ObdbCar car, ObdbSig g) {
    final ex = obdbExample(g);
    return Card(
      color: Ui.panel,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${g.label}${g.gen.isEmpty ? '' : ' · ${g.gen}'}',
                  style: TextStyle(color: Ui.text, fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 2),
              Text('มีรถยืนยัน: ปี ${g.years}', style: const TextStyle(color: Color(0xFF6CD98A), fontSize: 12.5)),
              Text('${g.hdr} · ${g.cmd} · ไบต์ ${g.byte} · สูตร ${g.formula}',
                  style: TextStyle(color: Ui.text3, fontSize: 12.5)),
              if (ex.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(6)),
                  child: Text('ตัวอย่าง · $ex',
                      style: TextStyle(color: Ui.text2, fontSize: 12, fontFamily: 'monospace', height: 1.35)),
                ),
              ],
            ]),
          ),
          PopupMenuButton<int>(
            tooltip: tr('ใส่ช่อง'),
            icon: const Icon(Icons.add_circle_outline),
            itemBuilder: (_) => [
              if (g.isAtf && _cvtOk)
                PopupMenuItem(
                  value: -1,
                  child: Text('ใส่ CVT TEMP${s.cvtTempOn && s.cvtReq.length >= 4 ? ' (แทน ${s.cvtReq})' : ''}'),
                ),
              for (var k = 0; k < AppSettings.nCustom; k++)
                PopupMenuItem(
                  value: k,
                  child: Text('ใส่ช่อง ${k + 1}${s.customPid(k).valid ? ' (แทน ${s.customPid(k).label})' : ''}'),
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
    return Scaffold(
      backgroundColor: Ui.bg,
      appBar: AppBar(backgroundColor: Ui.panel, title: const Text('พรีเซ็ตรถ Honda (OBDb)')),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
              'เลือกรุ่น → กด + ที่ค่าที่ต้องการ เพื่อใส่ CVT TEMP หรือ Custom PID 1-4 (แล้วไปเลือกโชว์ในหน้าปัด / Launcher ได้)\n'
              'ใส่เฉพาะค่าที่มีรถจริงตอบในฐานข้อมูล OBDb · ปีที่ยืนยันส่วนใหญ่เป็นรถรุ่นขายอเมริกา — รถไทยรุ่นเดียวกันน่าจะเหมือนกัน แต่ต้องลองกับรถจริง\n'
              'ไม่มีรุ่นที่ต้องการ (เช่น City) = OBDb ยังไม่มีรถยืนยัน → ใช้ "ค้นหาค่า CVT อัตโนมัติ" แทน · ต้องเป็นรถ CAN (Jazz GD K-Line ใช้ไม่ได้)',
              style: TextStyle(color: Ui.text3, fontSize: 12.5)),
        ),
        for (final car in kObdbCars)
          ExpansionTile(
            title: Text(car.title, style: TextStyle(color: Ui.text, fontWeight: FontWeight.w800)),
            subtitle: Text('${car.sigs.length} ค่า · ${{for (final g in car.sigs) g.label}.join(' / ')}',
                style: TextStyle(color: Ui.text3, fontSize: 12)),
            children: [for (final g in car.sigs) _sig(car, g)],
          ),
        const ObdbCreditLine(),
      ]),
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
    return ListView(padding: const EdgeInsets.all(14), children: [
      Text('OBDb — Open Vehicle Database', style: st(16, b: true)),
      const SizedBox(height: 4),
      Text('พรีเซ็ตรถ Honda (อุณหภูมิน้ำมันเกียร์ / เกียร์ปัจจุบัน / อุณหภูมิน้ำมันเครื่อง) ดัดแปลงจากข้อมูลของ OBDb โดยผู้ร่วมพัฒนา\n'
          'สัญญาอนุญาต Creative Commons Attribution-ShareAlike 4.0 (CC BY-SA 4.0)\n'
          'การดัดแปลง: เลือกเฉพาะค่าที่มีรถจริงตอบในชุดทดสอบ แปลงเป็นสูตรแบบ Torque และเพิ่มตัวอย่างคำตอบ',
          style: st(13, c: Ui.text2)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, children: [
        OutlinedButton(onPressed: () => Native.openUrl(kObdbUrl), child: const Text('github.com/OBDb')),
        OutlinedButton(onPressed: () => Native.openUrl(kObdbLicenseUrl), child: const Text('CC BY-SA 4.0')),
      ]),
      const Divider(height: 24),
      for (final car in kObdbCars) ...[
        Text('${car.title}  (OBDb/${car.repo})', style: st(13.5, b: true)),
        for (final g in car.sigs)
          Padding(
            padding: const EdgeInsets.only(left: 10, top: 2),
            child: SelectableText('${g.id} · ${g.hdr} ${g.cmd} ไบต์ ${g.byte} ${g.formula} · ปี ${g.years}',
                style: TextStyle(color: Ui.text3, fontSize: 12, fontFamily: 'monospace')),
          ),
        const SizedBox(height: 8),
      ],
    ]);
  }
}
