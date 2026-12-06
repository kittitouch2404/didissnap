import 'package:flutter/material.dart' hide Text;

import '../i18n.dart';
import '../settings.dart';
import 'ui_theme.dart';

/// แถบด้านซ้ายที่พับเก็บได้ (จำสถานะแยกตามหน้า ด้วย id)
///  เปิด: เนื้อหา + แถบเล็ก ‹ ด้านขวา · พับ: แถบแคบ › ชื่อแนวตั้ง
class FoldSide extends StatelessWidget {
  const FoldSide({super.key, required this.s, required this.id, required this.width, required this.child, this.label = 'รายการ'});
  final AppSettings s;
  final String id;
  final double width;
  final Widget child;
  final String label;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (_, __) {
          final open = s.sideOpen(id);
          if (!open) {
            return InkWell(
              onTap: () => s.setSideOpen(id, true),
              child: Tooltip(
                message: tr('เปิดแถบซ้าย'),
                child: Container(
                  width: 30,
                  color: Ui.panel,
                  child: Column(children: [
                    const SizedBox(height: 10),
                    Icon(Icons.chevron_right, color: Ui.text2),
                    const SizedBox(height: 8),
                    RotatedBox(quarterTurns: 1, child: Text(tr(label), style: TextStyle(color: Ui.text3, fontWeight: FontWeight.w800))),
                  ]),
                ),
              ),
            );
          }
          return SizedBox(
            width: width + 18,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: child),
              InkWell(
                onTap: () => s.setSideOpen(id, false),
                child: Tooltip(
                  message: tr('พับแถบซ้าย'),
                  child: Container(
                    width: 18,
                    color: Ui.panel,
                    alignment: Alignment.topCenter,
                    padding: const EdgeInsets.only(top: 10),
                    child: Icon(Icons.chevron_left, size: 18, color: Ui.text3),
                  ),
                ),
              ),
            ]),
          );
        },
      );
}
