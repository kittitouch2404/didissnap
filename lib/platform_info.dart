import 'dart:io';

/// โปรแกรมบนคอม (Windows) — ไม่มี Bluetooth/GPS/เปิดอัตโนมัติแบบแอนดรอยด์ · ต่อรถผ่านพอร์ต COM / WiFi
final bool kDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
