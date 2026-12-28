// cvt_svc_card.dart — การ์ดอุณหภูมิน้ำมันเกียร์ CVT (CVTF) ในโหมดเซอร์วิส: แตะเลือกค่าของรถ แล้วเห็นผลสดตรงนั้น
import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../data/mono.dart';
import '../data/hub.dart';
import '../i18n.dart';
import '../settings.dart';
import 'cvt_scan_page.dart';
import 'obdb_preset_page.dart' show gCvtExtGen;
import 'ui_theme.dart';

/// (ชื่อ, คำอธิบาย, header, คำสั่ง, ไบต์)
const kCvtSvc = [
  ('Jazz / Fit GK · CVT', 'กล่องเครื่อง 0E · ลองตัวนี้ก่อน', '18DA0EF1', '222301', 26),
  ('Jazz / Fit GK · สำรอง', 'เกตเวย์ EF · ใช้เมื่อตัวแรกไม่ตอบ', '18DAEFF1', '22A220', 26),
];

/// ข้อความสถานะ (แยกไว้ทดสอบ)
String cvtSvcStatus({required bool on, required double? temp, required int ageS, required String raw, required bool connected}) {
  if (!on) return 'ยังไม่ได้เปิดอ่าน แตะเลือกค่าของรถด้านล่าง';
  if (!connected) return 'ตั้งค่าแล้ว รอต่อ OBD';
  if (temp != null && ageS < 5) return '${temp.toStringAsFixed(0)} °C';
  if (raw.replaceAll(' ', '').toUpperCase().startsWith('7F')) return 'กล่องตอบแต่ไม่รองรับคำสั่งนี้ ลองอีกตัว';
  return 'ยังไม่ได้ค่า ถ้าเกิน 10 วินาที ลองอีกตัว';
}

class CvtSvcCard extends StatefulWidget {
  const CvtSvcCard({super.key, required this.hub});
  final DataHub hub;
  @override
  State<CvtSvcCard> createState() => _CvtSvcCardState();
}

class _CvtSvcCardState extends State<CvtSvcCard> {
  Timer? _t;
  AppSettings get s => widget.hub.settings;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 700), (_) {
      if (mounted && s.cvtTempOn) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _use(String hdr, String req, int byte) {
    s.cvtHdr = hdr;
    s.cvtReq = req;
    s.cvtByte = byte;
    s.cvtFml = 0; // A-40
    s.cvtTempOn = true;
    gCvtExtGen++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.hub.data;
    final raw = d.cvtRaw;
    final fresh = s.cvtTempOn && d.cvtTemp != null && mono().difference(d.cvtAt).inSeconds < 5;
    return Card(
      color: Ui.panel,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SwitchListTile(
          secondary: Icon(Icons.thermostat, color: Ui.accent),
          title: const Text('อุณหภูมิน้ำมันเกียร์ CVT (CVTF)'),
          subtitle: Text(
              cvtSvcStatus(
                  on: s.cvtTempOn,
                  temp: d.cvtTemp,
                  ageS: mono().difference(d.cvtAt).inSeconds,
                  raw: raw,
                  connected: widget.hub.state == LinkState.connected),
              style: TextStyle(color: fresh ? Ui.accent : Ui.text3, fontSize: fresh ? 18 : 12.5)),
          value: s.cvtTempOn,
          onChanged: (v) {
            if (v && s.cvtReq.length < 4) {
              _use(kCvtSvc.first.$3, kCvtSvc.first.$4, kCvtSvc.first.$5);
            } else {
              setState(() => s.cvtTempOn = v);
            }
          },
        ),
        for (final (name, info, hdr, req, byte) in kCvtSvc)
          ListTile(
            dense: true,
            leading: Icon(
                s.cvtTempOn && s.cvtHdr == hdr && s.cvtReq == req && s.cvtByte == byte ? Icons.radio_button_checked : Icons.radio_button_off,
                color: Ui.accent),
            title: Text(name),
            subtitle: Text(info, style: TextStyle(color: Ui.text3, fontSize: 12)),
            onTap: () => _use(hdr, req, byte),
          ),
        if (s.cvtTempOn && raw.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
            child: SelectableText('${tr('คำตอบดิบ')}: $raw', maxLines: 3, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.search),
            label: const Text('ไม่ขึ้นทั้งสองตัว: ค้นหาจากกล่องอื่น'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CvtScanPage(hub: widget.hub))).then((_) {
              if (mounted) setState(() => gCvtExtGen++);
            }),
          ),
        ),
      ]),
    );
  }
}
