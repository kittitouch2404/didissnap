import 'dart:io';

/// โปรแกรมบนคอม (Windows) · อัปเดตตัวเองจาก release win-N (ดู updater.dart · ติดตั้งด้วย installer.iss) — ไม่มี Bluetooth/GPS/เปิดอัตโนมัติแบบแอนดรอยด์ · ต่อรถผ่านพอร์ต COM / WiFi
final bool kDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
