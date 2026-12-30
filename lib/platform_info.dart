import 'dart:io';

/// โปรแกรมบนคอม (Windows) · อัปเดตตัวเองจาก release win-N (ดู updater.dart · อัปเดตด้วย Setup แบบเงียบ · installer.iss) — ไม่มี Bluetooth/GPS/เปิดอัตโนมัติแบบแอนดรอยด์ · ต่อรถผ่านพอร์ต COM / WiFi
final bool kDesktop = !_testAndroid && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

/// เฉพาะตอนเทสบนคอม (--dart-define=TEST_ANDROID=true): ให้โค้ดทำตัวเป็นแอนดรอยด์ (ดู test/usb_link_test.dart)
const bool _testAndroid = bool.fromEnvironment('TEST_ANDROID');

/// แอปแอนดรอยด์ตัวแยก "Didislivelog" (build ด้วย --dart-define=LIVELOG=true · ไฟล์ build-livelog.yml)
///  ใช้งานเหมือน Didissnap แต่ตัดหน้าปัดที่ไม่ใช้ออก · ลงคู่กับ Didissnap ได้ (คนละ package) · อัปเดตจาก release lla-N
const bool kLivelog = bool.fromEnvironment('LIVELOG');

/// แอปแอนดรอยด์ตัวแยก "Didi Launcher" (build ด้วย --dart-define=LAUNCHER=true · ไฟล์ build-launcher.yml)
///  เป็นหน้าหลัก (Home) ของจอแอนดรอยด์ในรถ: หน้าปัดย่อ + เพลง + แอปใช้ประจำ + ปุ่มลัด · เปิดหน้าปัดเต็มของ Didissnap ได้
///  คนละ package (com.didissnap.launcher) · อัปเดตจาก release dla-N
const bool kLauncher = bool.fromEnvironment('LAUNCHER');

/// โฟลเดอร์ใน Download ที่แอปเก็บไฟล์ (ตรงกับ MainActivity.dlFolder)
/// Didislivelog_T: Didislivelog สำหรับรถ Toyota (build ด้วย LIVELOG=true + TOYOTA=true · build-livelog-t.yml · release llt-N)
///  ใช้งานเหมือน Didislivelog ทุกอย่าง (OBD2 มาตรฐาน CAN / K-Line ผ่าน Superlink) · ไม่มีเมนู/ค่าเฉพาะ Honda
const bool kToyota = bool.fromEnvironment('TOYOTA');

/// ชื่อแอป (แสดงในแอป)
/// Didisdashboard: แอปแอนดรอยด์หลัก (เดิม Didissnap · package เดิม อัปเดตต่อได้) สำหรับโทรศัพท์ —
///  ตัดจับเวลารอบสนาม / จอแข่ง และเมนูจอ ESP32 (ของพวกนั้นอยู่ Didislivelog / Didi Launcher / Windows)
final bool kPhone = !kDesktop && !kLivelog && !kLauncher;

const String kAppName = kToyota ? 'Didislivelog_T' : kLivelog ? 'Didislivelog' : kLauncher ? 'Didi Launcher' : 'Didisdashboard';

const String kDlFolder = kToyota ? 'Didislivelog_T' : kLivelog ? 'Didislivelog' : kLauncher ? 'DidiLauncher' : 'Didissnap';

/// หน้าที่ Didislivelog ไม่มี
/// หน้าปัดที่ Didi Launcher ไม่ใช้ (เกจกลมมีเข็ม · Sweep · Yellow box · Bar graph)
const kLauncherNoPages = {'round', 'sweep', 'yellow', 'bars'};

const kLivelogNoPages = {'race', 'round', 'sweep', 'arc', 'yellow', 'bars', 'redstripe', 'ecu', 'center', 'twin', 'six', 'osweep', 'ohud', 'avn', 'a3d', 'pixel', 'drive3d', 'amanga', 'laptach', 'picture', 'graph'};
