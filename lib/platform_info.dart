import 'dart:io';

/// โปรแกรมบนคอม (Windows) · อัปเดตตัวเองจาก release win-N (ดู updater.dart · อัปเดตด้วย Setup แบบเงียบ · installer.iss) — ไม่มี Bluetooth/GPS/เปิดอัตโนมัติแบบแอนดรอยด์ · ต่อรถผ่านพอร์ต COM / WiFi
final bool kDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;

/// แอปแอนดรอยด์ตัวแยก "Didislivelog" (build ด้วย --dart-define=LIVELOG=true · ไฟล์ build-livelog.yml)
///  ใช้งานเหมือน Didissnap แต่ตัดหน้าปัดที่ไม่ใช้ออก · ลงคู่กับ Didissnap ได้ (คนละ package) · อัปเดตจาก release lla-N
const bool kLivelog = bool.fromEnvironment('LIVELOG');

/// แอปแอนดรอยด์ตัวแยก "Didi Launcher" (build ด้วย --dart-define=LAUNCHER=true · ไฟล์ build-launcher.yml)
///  เป็นหน้าหลัก (Home) ของจอแอนดรอยด์ในรถ: หน้าปัดย่อ + เพลง + แอปใช้ประจำ + ปุ่มลัด · เปิดหน้าปัดเต็มของ Didissnap ได้
///  คนละ package (com.didissnap.launcher) · อัปเดตจาก release dla-N
const bool kLauncher = bool.fromEnvironment('LAUNCHER');

/// โฟลเดอร์ใน Download ที่แอปเก็บไฟล์ (ตรงกับ MainActivity.dlFolder)
const String kDlFolder = kLivelog ? 'Didislivelog' : kLauncher ? 'DidiLauncher' : 'Didissnap';

/// หน้าที่ Didislivelog ไม่มี
/// หน้าปัดที่ Didi Launcher ไม่ใช้ (เกจกลมมีเข็ม · Sweep · Yellow box · Bar graph)
const kLauncherNoPages = {'round', 'sweep', 'yellow', 'bars'};

const kLivelogNoPages = {'race', 'round', 'sweep', 'arc', 'yellow', 'bars', 'redstripe', 'ecu', 'center', 'picture', 'graph'};
