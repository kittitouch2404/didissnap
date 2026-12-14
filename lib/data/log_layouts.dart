// log_layouts.dart — Logger Layout ของหน้า Timeplot: ชุดแถบกราฟ (แต่ละแถบมีหลายค่าซ้อนกันได้ แบบ MegaLogViewer)
//  ค่าอ้างอิงด้วยชื่อ (kGMetrics.name / kExtra key) จะได้ใช้ได้ทุกไฟล์
import '../platform_info.dart' show kToyota;
import 'dart:convert';

import '../settings.dart';

class LogLayout {
  const LogLayout(this.name, this.panels, {this.builtIn = false});
  final String name;
  final List<List<String>> panels;
  final bool builtIn;

  Map<String, dynamic> toJson() => {'name': name, 'panels': panels};
  static LogLayout? fromJson(dynamic j) {
    if (j is! Map) return null;
    final n = '${j['name'] ?? ''}'.trim();
    final p = j['panels'];
    if (n.isEmpty || p is! List) return null;
    return LogLayout(n, [
      for (final x in p)
        if (x is List) [for (final y in x) '$y'],
    ]);
  }
}

/// ชุดสำเร็จ
const kLogLayoutsBuiltIn = [
  LogLayout('Default (แยกทุกค่า)', [], builtIn: true), // ว่าง = แยกแถบละค่าตามที่มีในไฟล์
  LogLayout('Tuning', [
    ['RPM', 'SPEED', 'MAP'],
    ['AFR', 'F.TRIM'],
    ['TIMING', 'KNOCK'],
    ['TPS', 'DUTY'],
  ], builtIn: true),
  LogLayout('L-Series', [
    ['RPM', 'COOLANT', 'SPEED', 'IAT', 'MAP'],
    ['INJ', 'F.TRIM', 'AFR'],
    ['KNOCK', 'TIMING'],
    ['TPS', 'VOLT'],
  ], builtIn: true),
  LogLayout('K-Series', [
    ['RPM', 'SPEED', 'MAP'],
    ['AFR', 'F.TRIM', 'INJ'],
    ['TIMING', 'KNOCK'],
    ['TPS', 'COOLANT', 'IAT'],
  ], builtIn: true),
  LogLayout('L-Series Turbo', [
    ['RPM', 'MAP', 'BOOST'],
    ['AFR', 'INJ', 'DUTY'],
    ['TIMING', 'KNOCK'],
    ['TPS', 'IAT', 'COOLANT'],
  ], builtIn: true),
];

class LogLayouts {
  static List<LogLayout> user(AppSettings s) {
    try {
      final j = jsonDecode(s.logLayoutsJson);
      if (j is List) return [for (final x in j) LogLayout.fromJson(x)].whereType<LogLayout>().toList();
    } catch (_) {}
    return [];
  }

  static List<LogLayout> all(AppSettings s) => [
        // Didislivelog_T: ไม่มีชุดของเครื่อง Honda (L / K-Series)
        for (final l in kLogLayoutsBuiltIn)
          if (!kToyota || !l.name.contains('-Series')) l,
        ...user(s),
      ];

  static void save(AppSettings s, LogLayout l) {
    final u = user(s)..removeWhere((x) => x.name == l.name);
    u.add(l);
    s.logLayoutsJson = jsonEncode([for (final x in u) x.toJson()]);
    s.logLayout = l.name;
  }

  static void remove(AppSettings s, String name) {
    final u = user(s)..removeWhere((x) => x.name == name);
    s.logLayoutsJson = jsonEncode([for (final x in u) x.toJson()]);
    if (s.logLayout == name) s.logLayout = kLogLayoutsBuiltIn.first.name;
  }
}
