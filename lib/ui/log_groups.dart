import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/log_run.dart';
import '../data/services.dart';

/// รายการไฟล์ log แบ่งโฟลเดอร์ตามทะเบียน/ชื่อรถ (แบบหน้า Timeplot) · ไม่ระบุรถ · ไฟล์นำเข้า
class LogGroups extends StatefulWidget {
  const LogGroups({super.key, required this.files, required this.item, this.selected});
  final List<File> files;

  /// วาดแต่ละไฟล์ (ชื่อที่ตัดทะเบียนออกแล้วส่งมาให้)
  final Widget Function(File f, String shortName) item;

  /// ไฟล์ที่เลือกอยู่ (กลุ่มที่มีไฟล์เหล่านี้จะกางไว้)
  final bool Function(File f)? selected;

  @override
  State<LogGroups> createState() => _LogGroupsState();
}

class _LogGroupsState extends State<LogGroups> {
  Directory? _root;

  @override
  void initState() {
    super.initState();
    DataLogger.dir().then((d) {
      if (mounted) setState(() => _root = d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = <String, List<File>>{};
    for (final f in widget.files) {
      final car = _root == null ? '' : DataLogger.carOf(f, _root!);
      (g[car] ??= []).add(f);
    }
    int rank(String k) => k == LogRun.importDir ? 2 : (k.isEmpty ? 1 : 0);
    final keys = g.keys.toList()
      ..sort((a, b) {
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.toLowerCase().compareTo(b.toLowerCase());
      });
    return ListView(children: [
      for (final k in keys)
        ExpansionTile(
          key: PageStorageKey('lg_$k'),
          dense: true,
          initiallyExpanded:
              (k.isNotEmpty && k != LogRun.importDir) || keys.length == 1 || g[k]!.any((f) => widget.selected?.call(f) ?? false),
          leading: Icon(k == LogRun.importDir ? Icons.file_open_outlined : (k.isEmpty ? Icons.folder_outlined : Icons.directions_car), size: 20),
          title: Text(k.isEmpty ? 'ไม่ระบุรถ' : k, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
          subtitle: Text('${g[k]!.length} ไฟล์', style: const TextStyle(fontSize: 11)),
          tilePadding: const EdgeInsets.symmetric(horizontal: 8),
          childrenPadding: EdgeInsets.zero,
          children: [
            for (final f in g[k]!)
              widget.item(
                f,
                LogRun.base(f.path)
                    .replaceFirst(RegExp(r'^log_'), '')
                    .replaceFirst(RegExp(r'\.csv$', caseSensitive: false), '')
                    .replaceFirst(k.isEmpty || k == LogRun.importDir ? '\u0000' : '${k}_', ''),
              ),
          ],
        ),
    ]);
  }
}
