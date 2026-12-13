import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/log_run.dart';
import '../data/services.dart';
import 'ui_theme.dart';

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
  Set<String>? _open; // กลุ่มที่กางอยู่ (เข้าหน้า = หุบหมด ยกเว้นกลุ่มที่มีไฟล์ที่เลือกไว้)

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
    if (_root != null) {
      _open ??= {
        for (final k in keys)
          if (g[k]!.any((f) => widget.selected?.call(f) ?? false)) k,
      };
    }
    final open = _open ?? const <String>{};
    return ListView(padding: const EdgeInsets.symmetric(vertical: 4), children: [
      for (final k in keys) ...[
        InkWell(
          onTap: () => setState(() {
            final o = _open ??= {};
            o.contains(k) ? o.remove(k) : o.add(k);
          }),
          child: SizedBox(
            height: 28,
            child: Row(children: [
              const SizedBox(width: 4),
              Icon(open.contains(k) ? Icons.expand_more : Icons.chevron_right, size: 16, color: Ui.text3),
              const SizedBox(width: 2),
              Icon(k == LogRun.importDir ? Icons.file_open_outlined : (k.isEmpty ? Icons.folder_outlined : Icons.directions_car_outlined), size: 14, color: Ui.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(k.isEmpty ? 'ไม่ระบุรถ' : k,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
              if (g[k]!.any((f) => widget.selected?.call(f) ?? false))
                Padding(padding: const EdgeInsets.only(right: 6), child: Icon(Icons.circle, size: 7, color: Ui.accent)),
              Text('${g[k]!.length}', style: TextStyle(fontSize: 11, color: Ui.text3)),
              const SizedBox(width: 8),
            ]),
          ),
        ),
        if (open.contains(k))
          for (var i = 0; i < g[k]!.length; i++)
            Row(children: [
              SizedBox(width: 30, height: 30, child: CustomPaint(painter: LogTreeLine(i == g[k]!.length - 1, Ui.border))),
              Expanded(
                child: widget.item(
                  g[k]![i],
                  LogRun.base(g[k]![i].path)
                      .replaceFirst(RegExp(r'^log_'), '')
                      .replaceFirst(RegExp(r'\.csv$', caseSensitive: false), '')
                      .replaceFirst(k.isEmpty || k == LogRun.importDir ? '\u0000' : '${k}_', ''),
                ),
              ),
            ]),
      ],
    ]);
  }
}

/// แถวไฟล์แบบ tree (ช่องติ๊กเล็ก · ชื่อบรรทัดเดียว · ขนาด/รายละเอียดชิดขวา)
Widget logTreeRow({required String title, String sub = '', required bool checked, Color? color, required VoidCallback onTap}) => InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 30,
        child: Row(children: [
          SizedBox(
            width: 22,
            height: 22,
            child: Checkbox(
              value: checked,
              onChanged: (_) => onTap(),
              activeColor: color,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Tooltip(
              message: title,
              waitDuration: const Duration(milliseconds: 600),
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: checked ? (color ?? Ui.accent) : Ui.text, fontWeight: checked ? FontWeight.w700 : FontWeight.w400)),
            ),
          ),
          if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 6), child: Text(sub, style: TextStyle(fontSize: 11, color: Ui.text3))),
          const SizedBox(width: 8),
        ]),
      ),
    );

/// เส้นกิ่ง tree (├ / └)
class LogTreeLine extends CustomPainter {
  LogTreeLine(this.last, this.col);
  final bool last;
  final Color col;

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = col
      ..strokeWidth = 1;
    const x = 13.0;
    c.drawLine(const Offset(x, 0), Offset(x, last ? s.height / 2 : s.height), p);
    c.drawLine(Offset(x, s.height / 2), Offset(s.width - 2, s.height / 2), p);
  }

  @override
  bool shouldRepaint(LogTreeLine o) => o.last != last || o.col != col;
}
