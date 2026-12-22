import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/hub.dart';
import '../data/c3_source.dart';
import '../data/pids.dart';
import '../data/services.dart' show kGMetrics, metricOn, gInfo, gVal, gDec;
import '../settings.dart';
import 'paint_utils.dart';
import 'ui_theme.dart';

/// หน้าตาราง: แสดงทุกค่าที่รถรองรับผ่าน OBD2 (Mode 01)
class PidsPage extends StatefulWidget {
  const PidsPage({super.key, required this.hub});
  final DataHub hub;

  @override
  State<PidsPage> createState() => _PidsPageState();
}

class _PidsPageState extends State<PidsPage> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    widget.hub.pidPageViews++;
    _t = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.hub.pidPageViews--;
    _t?.cancel();
    super.dispose();
  }

  /// ค่าที่เป็น PID มาตรฐานอยู่แล้ว (โชว์ในหัวข้อ OBD2) ไม่ซ้ำในหัวข้อ "ค่าอื่น"
  static const _obdDup = {'RPM', 'SPEED', 'TPS', 'LOAD', 'AIRFLOW', 'COOLANT', 'IAT', 'TIMING', 'F.TRIM', 'OIL'};

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    final d = hub.data;
    final s = hub.settings;
    final c3 = hub.c3 != null;
    // ---- หัวข้อ 1: OBD2 มาตรฐาน — เฉพาะ PID ที่รถตอบค่ามาจริง
    final rows = <(String, String, String, String)>[];
    final ids = d.supportedPids.where((p) => !isBitmapPid(p)).toList()..sort();
    var waiting = 0;
    for (final p in ids) {
      final def = kPidDefs[p];
      final b = d.pidBytes[p];
      if (b == null) {
        waiting++;
        continue;
      }
      final v = def != null ? def.fmt(b) : b.map((e) => e.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ');
      rows.add((pidHex(p), def?.name ?? 'PID ${pidHex(p)} (ไม่รู้จัก)', v, def?.unit ?? 'hex'));
    }
    final on = hub.state == LinkState.connected;
    String note;
    if (ids.isEmpty) {
      // ยังไม่รู้รายการ PID → โชว์ค่าหลักที่แหล่งข้อมูลส่งมาอยู่แล้ว (เฉพาะที่มีค่า)
      note = d.pidNote.isNotEmpty
          ? d.pidNote
          : s.source == SourceType.esp32
              ? 'โหมด ESP32 ส่งมาเฉพาะค่าหลัก — ถ้าต้องการทุก PID ให้ต่อ ELM327 ตรงจากมือถือ'
              : (on ? 'กำลังอ่านรายการ PID ที่รถรองรับ...' : 'ยังไม่ได้เชื่อมต่อกับรถ');
      void add(String id, String name, double? v, int dec, String u) {
        if (v != null && v.isFinite) rows.add((id, name, fmt(v, dec), u));
      }

      if (on) {
        add('0C', 'รอบเครื่อง', d.rpm, 0, 'rpm');
        add('0D', 'ความเร็ว', d.speed, 0, 'km/h');
      }
      add('05', 'อุณหภูมิน้ำ (Coolant)', d.ect, 0, '°C');
      add('0F', 'อุณหภูมิอากาศเข้า (IAT)', d.iat, 0, '°C');
      add('04', 'Engine load', d.load, 1, '%');
      add('11', 'ลิ้นเร่ง (TPS)', d.tps, 1, '%');
      add('0B', 'MAP', d.map, 0, 'kPa');
      add('10', 'MAF', d.maf, 2, 'g/s');
      add('2F', 'ระดับน้ำมัน', d.fuel, 0, '%');
      add('0E', 'องศาจุดระเบิด', d.timing, 1, '°');
      add('5C', 'อุณหภูมิน้ำมันเครื่อง', d.oil, 0, '°C');
    } else {
      note = d.pidNote.isNotEmpty ? d.pidNote : 'รถตอบ ${rows.length} ค่า${waiting > 0 ? ' · รออ่านอีก $waiting' : ''}';
    }
    // ---- หัวข้อ 2: ค่าอื่นที่หาเจอ (แบต, AFR/Lambda, Honda, Custom PID, CVT, Wideband, กล่องแต่ง, ค่าคำนวณ)
    final other = <(String, String, String, String)>[];
    for (final m in kGMetrics) {
      if (_obdDup.contains(m.name) || !metricOn(m, s)) continue;
      final v = gVal(m, d, s);
      if (v == null || !v.isFinite) continue;
      final (lab, u, _, _) = gInfo(m, s);
      final tag = m.honda != null
          ? 'HD'
          : m.custom != null
              ? 'C${m.custom! + 1}'
              : m.name == 'VOLT'
                  ? 'RV'
                  : '•';
      other.add((tag, lab, v.toStringAsFixed(gDec(m, s)), u));
    }
    Widget grid(List<(String, String, String, String)> list) {
      final half = (list.length + 1) ~/ 2;
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(children: [for (final r in list.sublist(0, half)) _cell(r)])),
        const SizedBox(width: 12),
        Expanded(child: Column(children: [for (final r in list.sublist(half)) _cell(r)])),
      ]);
    }

    Widget head(String t, int n) => Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: Text('$t ($n)', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kAccent)),
        );
    return Container(
      color: Ui.bg,
      padding: const EdgeInsets.fromLTRB(12, 36, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('ค่าที่หาเจอทั้งหมด',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kAccent)),
          const SizedBox(width: 12),
          Expanded(
              child: Text(note,
                  style: TextStyle(fontSize: 11.5, color: Ui.text3),
                  overflow: TextOverflow.ellipsis)),
          if (c3 && on)
            TextButton(
              onPressed: () {
                C3Source.requestPidRescan();
                setState(() {});
              },
              style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 32), foregroundColor: kAccent),
              child: const Text('สแกนใหม่', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
        ]),
        Expanded(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              head('ค่า OBD2 มาตรฐาน', rows.length),
              if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('ยังไม่เจอค่า', style: TextStyle(fontSize: 12.5, color: Ui.text3)),
                )
              else
                grid(rows),
              if (other.isNotEmpty) ...[
                head('ค่าอื่นที่หาเจอ', other.length),
                grid(other),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _cell((String, String, String, String) r) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
      decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Ui.tile))),
      child: Row(children: [
        SizedBox(
          width: 30,
          child: Text(r.$1,
              style: const TextStyle(fontSize: 11, color: Color(0xFF6A8FB0), fontWeight: FontWeight.w700)),
        ),
        Expanded(
          child: Text(r.$2,
              style: TextStyle(fontSize: 13, color: Ui.text2),
              overflow: TextOverflow.ellipsis),
        ),
        Text(r.$3,
            style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()])),
        SizedBox(
          width: 44,
          child: Text(' ${r.$4}',
              style: const TextStyle(fontSize: 11, color: kGrey),
              overflow: TextOverflow.clip),
        ),
      ]),
    );
  }
}
