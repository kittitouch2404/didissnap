import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../platform_info.dart';

/// โฟลเดอร์เก็บข้อมูลของโปรแกรม (log / รอบสนาม / บันทึกการทำงาน)
///  Windows: Documents ใช้ร่วมกันทุกโปรแกรม → Didislivelog_T แยกไว้ใน Documents\Didislivelog_T (ไม่ปนกับ Didissnap)
Future<Directory> appDocs() async {
  final d = await getApplicationDocumentsDirectory();
  if (kToyota && kDesktop) {
    final t = Directory('${d.path}${Platform.pathSeparator}Didislivelog_T');
    await t.create(recursive: true);
    return t;
  }
  return d;
}
