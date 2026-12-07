import 'dart:io';

/// โปรแกรมบนคอม (Windows) · อัปเดตตัวเองจาก release win-N (ดู updater.dart · อัปเดตด้วย Setup แบบเงียบ · installer.iss) — ไม่มี Bluetooth/GPS/เปิดอัตโนมัติแบบแอนดรอยด์ · ต่อรถผ่านพอร์ต COM / WiFi
final bool kDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;

/// แอปแอนดรอยด์ตัวแยก "Didislivelog" (build ด้วย --dart-define=LIVELOG=true · ไฟล์ build-livelog.yml)
///  ใช้งานเหมือน Didissnap แต่ตัดหน้าปัดที่ไม่ใช้ออก · ลงคู่กับ Didissnap ได้ (คนละ package) · อัปเดตจาก release lla-N
const bool kLivelog = bool.fromEnvironment('LIVELOG');

/// โฟลเดอร์ใน Download ที่แอปเก็บไฟล์ (ตรงกับ MainActivity.dlFolder)
const String kDlFolder = kLivelog ? 'Didislivelog' : 'Didissnap';

/// หน้าที่ Didislivelog ไม่มี
const kLivelogNoPages = {'race', 'round', 'sweep', 'arc', 'yellow', 'bars', 'redstripe', 'ecu', 'center', 'picture', 'graph'};
