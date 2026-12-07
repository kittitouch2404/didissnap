// car_import.dart — คอม: ปุ่ม "นำเข้าจากจอรถ (.zip)" (ไฟล์จาก MENU → ส่ง log ไปคอม ในจอรถ)
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart' hide Text;

import '../data/log_transfer.dart';
import '../i18n.dart';

Future<void> importFromCar(BuildContext context, VoidCallback after) async {
  final f = await openFile(acceptedTypeGroups: const [
    XTypeGroup(label: 'Didislivelog logs (.zip)', extensions: ['zip']),
  ]);
  if (f == null || !context.mounted) return;
  String msg;
  try {
    final (added, same) = await importCarLogs(f.path);
    msg = langEn.value
        ? 'Imported $added files from the head unit${same > 0 ? ' ($same already here)' : ''}'
        : 'นำเข้าจากจอรถ $added ไฟล์${same > 0 ? ' (มีอยู่แล้ว $same ไฟล์)' : ''}';
    after();
  } catch (e) {
    msg = '$e'.replaceFirst('Exception: ', '');
  }
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

/// ปุ่มบนแถบหัวหน้า (คอม)
Widget carImportButton(BuildContext context, VoidCallback after) => TextButton.icon(
      onPressed: () => importFromCar(context, after),
      icon: const Icon(Icons.phone_android),
      label: Text(tr('นำเข้าจากจอรถ (.zip)')),
    );
