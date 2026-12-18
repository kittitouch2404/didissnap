import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';
import '../platform_info.dart';

/// คู่มือสั้น ๆ: ของที่ซ่อนอยู่ / กดตรงไหนทำอะไร
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  static const List<(IconData, String, List<String>)> _sec = [
    (Icons.touch_app, 'หน้าปัด (ทุกหน้า)', [
      'ปัดซ้าย/ขวา = เปลี่ยนหน้าปัด · จุดด้านล่างบอกว่าอยู่หน้าไหน',
      'มุมซ้ายบน (จุดสี + BT/WiFi) แตะ = ดูสถานะการเชื่อมต่อ',
      'ปุ่ม MENU มุมขวาบน = เมนูตั้งค่า',
      'เปิด/ปิด/เพิ่มหน้า: MENU → หน้าปัด → หน้าที่แสดง',
    ]),
    (Icons.gif_box_outlined, 'หน้า GIF', [
      'กดค้างที่ตัวเลข (ครึ่งล่างจอ) = ตั้งค่าหน้านี้: เลือก GIF / แบบ A-B / 3 หรือ 6 ค่า / การเล่นภาพ / สี 2 โทน / ซูม-เลื่อนภาพ',
      'แตะช่องค่าด้านขวา = เปลี่ยนเป็นค่าถัดไป (โหมด 6 ค่า: แตะคอลัมน์ซ้าย/ขวาแยกกัน)',
      'การเล่นภาพ: ค้างตามรอบ / วนเร็วตามความเร็วรถ / วนเร็วตามรอบ / ความเร็วปกติ',
      'สุ่มสี: เปิด "สุ่มสี 2 โทนทุกครั้งที่เปิดแอป" หรือกด "สุ่มเลย"',
      'เพิ่มหน้า GIF ได้ถึง 20 หน้า: MENU → หน้าปัด → เพิ่มหน้า GIF',
      'เปลี่ยนค่าในหน้าปัด: กดค้างที่ช่องค่าไหนก็ได้ (ทุกหน้า รวมตัวเลขใหญ่) → เลือกค่า · "ค่าเดิมของหน้า" = คืนค่าเดิม · แต่ละหน้าจำแยกกัน',
      'ขนาดรูปที่พอดี (จอ 1280×720): แบบ A (กรอบซ้าย) ≈ 750×415 px (16:9) · แบบ B (กรอบกว้างเต็ม) ≈ 1224×458 px (8:3) · ภาพถูกครอปให้เต็มกรอบ ซูม/เลื่อนได้',
      'GIF ลื่นสุด: ไม่เกินประมาณ 240 เฟรม · ยาวกว่านี้แอปข้ามเฟรมเท่า ๆ กัน · แบ่งจอกับแผนที่ = จัดหน้าแนวตั้งและย่อภาพให้เอง',
    ]),
    (Icons.show_chart, 'หน้ากราฟ', [
      'แตะชื่อค่า = เปลี่ยนค่า · + / − = จำนวนเส้น (1-6) · "30s" = ช่วงเวลา',
      '❚❚ หยุด = ค้างภาพไว้ดู',
      'เทียบไฟล์เก่า = เปิด CSV ที่บันทึกไว้ เป็นเส้นประจาง ๆ · แถบเลื่อนเลือกช่วง · "เลื่อนตาม" ให้เล่นไปพร้อมเวลาจริง',
    ]),
    (Icons.warning_amber_rounded, 'เตือน', [
      'ตั้งที่ MENU → ทริป / เตือน: น้ำร้อน / แบตต่ำ / รอบเปลี่ยนเกียร์ / เร็วเกิน / เปลี่ยนน้ำมันเครื่อง',
      'เลือกเสียงแยกแต่ละเรื่อง + ปุ่ม ▶ ลองฟัง',
      'หน้าเตือนเต็มจอแดงกะพริบ: แตะจอ = ปิด และเงียบเรื่องนั้น 2 นาที',
    ]),
    (Icons.route, 'ทริป / น้ำมัน / ความเร็ว', [
      'ทริป A = ค่าที่โชว์ในหน้าปัด · ทริป B = นับระยะยาว · รีเซ็ตแยกกันได้',
      'km/L คำนวณจาก MAF + ค่า stoich (AFR SCALE) เป็นค่าประมาณ',
      'ความเร็วให้ตรง: ตั้งเอง หรือ "อัตโนมัติด้วย GPS" (ขับนิ่ง ๆ 40+ km/h สักพัก)',
      'เตือนเปลี่ยนน้ำมันเครื่อง: กด "เพิ่งเปลี่ยน" ทุกครั้งที่เปลี่ยน',
    ]),
    (Icons.table_chart_outlined, 'บันทึก CSV', [
      'แตะ LOG ที่แถบบนของ MENU = เปิด/ปิดบันทึกเร็ว ๆ · บนหน้าปัดจะมี ● REC',
      'MENU → บันทึก CSV → ปุ่มดาวน์โหลด = เอาไฟล์ไปไว้ Download/Didissnap (เปิดด้วย Excel / Google Sheets)',
      'ลบไฟล์เก่า: กดเองเมื่ออยากล้าง (เลือกเก็บกี่ไฟล์)',
    ]),
    (Icons.tune, 'Custom PID / CVT', [
      'MENU → Custom PID: ใส่ header / คำสั่ง / สูตร แบบ Torque แล้วกด "บันทึก + ทดสอบ" ดูคำตอบดิบ · มี 4 ช่อง',
      'สูตร: A B C D = ไบต์ข้อมูล · ใช้ + - * / ( ) ได้ · {A:7} = บิต · SIGNED(A) / S16(A*256+B) = ค่าติดลบ',
      'โชว์ในช่องขวาหน้า GIF ได้ (CUSTOM 1-4) และส่งให้จอ CYD ด้วย',
    ]),
    (Icons.directions_car, 'รถหลายคัน / สำรอง', [
      'MENU → รถ / สำรอง: แต่ละคันจำค่าตั้งของตัวเอง · แตะ CAR ที่แถบบน = สลับคัน',
      'สำรองทั้งหมด = ไฟล์ .zip (ค่าตั้ง + รูป GIF + โลโก้ + เสียง) ใน Download/Didissnap',
      'ลงแอปใหม่ -> คืนค่าจากไฟล์สำรอง แล้วตั้งสิทธิ์ (แสดงทับแอปอื่น / แบต / GPS) ใหม่',
    ]),
    (Icons.power_settings_new, 'เปิดเอง / โลโก้ / เสียง', [
      'MENU → เปิดอัตโนมัติ: เปิด "จอรถตื่น / ติดเครื่อง" + อนุญาต "แสดงทับแอปอื่น" + ปิดประหยัดแบต',
      'ถ้าไม่เด้ง: ใช้เมนูของจอรถเอง "Auto start app / แอปเริ่มต้นเมื่อ ACC ON"',
      'โลโก้สุ่ม OYT + โลโก้ของฉัน + เสียงบิดกุญแจ: MENU → โลโก้ / เสียง',
      'เสียงบิดกุญแจ / คลิปเปิดเครื่อง เล่นทับเพลงได้ ไม่ตัดเพลงที่เปิดอยู่',
    ]),
    (Icons.sports_score, 'จอแข่ง (แบบ AiM) / ส่งสดถึงพิท', [
      'กด START จับเวลา → แอปสลับมาหน้าจอแข่งเอง: ไฟเปลี่ยนเกียร์ด้านบน · ไฟซ้าย = เร็ว/ช้ากว่ารอบดีสุด · ไฟขวา = เตือน',
      'แตะช่องไหนก็ได้ = เลือกค่าที่จะดู (เวลารอบ · คาดการณ์ · ดีสุด · Delta · เกียร์ · ค่ารถ)',
      'ส่งสดถึงพิท (Telemetry): ตั้ง EMQX ชื่อผู้ใช้/รหัส/รหัสรถ ให้ตรงกับโน้ตบุ๊กที่พิท · ส่ง 10–20 ครั้ง/วิ ผ่านเน็ตมือถือ',
      'พิทส่งข้อความ (BOX / PUSH …) ขึ้นเต็มจอ 8 วิ · พิทสั่ง START / STOP / ตั้งเส้นสตาร์ตได้ · log เต็มยังบันทึกในรถครบ แม้สัญญาณหลุด',
      'หน่วยแสดงผล (°C/°F · kPa/psi/bar · km/h/mph …): MENU → หน้าปัด → หน่วย (แสดงผล)',
    ]),
    (Icons.system_update, 'อัปเดต / ปัญหา', [
      'MENU → อัปเดต / log → อัปเดตแอป: เช็ก / โหลด + ติดตั้งในแอป (ติดตั้งทับได้ ค่าตั้งไม่หาย)',
      'โหลดค้าง / เน็ตหลุดกลางทาง: กดอีกครั้ง = โหลดต่อจากเดิม ไม่ต้องเริ่ม 0%',
      'repo ส่วนตัว: ใส่ GitHub token (อ่านอย่างเดียว) ในหน้าอัปเดต',
      'เจอปัญหา: MENU → อัปเดต / log → ส่ง log ปัญหา → บันทึกลง Download แล้วส่งไฟล์ให้ช่วยดู',
      'สี MENU: แตะ "สี" มุมขวาบนของ MENU',
    ]),
  ];

  static const List<(IconData, String, List<String>)> _secEn = [
    (Icons.touch_app, 'Dashboard (all pages)', [
      'Swipe left/right = change dashboard · dots at the bottom show the page',
      'Top-left (colored dot + BT/WiFi): tap = connection status',
      'MENU button top-right = settings',
      'Show/hide/add pages: MENU → Dashboard → Pages shown',
    ]),
    (Icons.gif_box_outlined, 'GIF pages', [
      'Long-press the numbers (lower half) = page settings: GIF / style A-B / 3 or 6 values / playback / two-tone colors / zoom & move',
      'Tap a right-side value slot = next value (6-value mode: left/right columns separately)',
      'Playback: hold by RPM / loop with car speed / loop with RPM / normal speed',
      'Random colors: turn on "random two-tone colors every launch" or press "Randomize"',
      'Up to 20 GIF pages: MENU → Dashboard → Add GIF page',
      'Change dashboard values: long-press any value box (every page, big numbers too) → pick a value · "Page default" = restore · each page remembers its own',
      'Image size that fits (1280×720 screen): style A (left frame) ≈ 750×415 px (16:9) · style B (wide frame) ≈ 1224×458 px (8:3) · cropped to fill, zoom/move allowed',
      'Smoothest GIF: up to ~240 frames · longer GIFs skip frames evenly · split screen with a map = portrait layout, image scaled automatically',
    ]),
    (Icons.show_chart, 'Graph page', [
      'Tap a value name = change it · + / − = number of lines (1-6) · "30s" = time span',
      '❚❚ Pause = freeze the graph',
      'Compare old file = open a saved CSV as faint dashed lines · slider picks the range · "Follow" plays it along in real time',
    ]),
    (Icons.warning_amber_rounded, 'Alerts', [
      'Set in MENU → Trip / Alerts: coolant hot / low battery / shift RPM / overspeed / oil change',
      'Choose a sound for each alert + ▶ to preview',
      'Full-screen flashing red alert: tap = close and silence that alert for 2 minutes',
    ]),
    (Icons.route, 'Trip / fuel / speed', [
      'Trip A = shown on the dashboard · Trip B = long-term · reset separately',
      'km/L is estimated from MAF + stoich (AFR SCALE)',
      'Speed correction: manual, or "Auto with GPS" (drive steadily 40+ km/h for a while)',
      'Oil change reminder: press "Just changed" every oil change',
    ]),
    (Icons.table_chart_outlined, 'CSV logging', [
      'Tap LOG on the MENU top bar = quick logging on/off · the dashboard shows ● REC',
      'MENU → CSV log → download button = copy to Download/Didissnap (open with Excel / Google Sheets)',
      'Delete old files: press it when you want (choose how many to keep)',
    ]),
    (Icons.tune, 'Custom PID / CVT', [
      'MENU → Custom PID: header / command / formula like Torque, then "Save + test" to see the raw reply · 4 slots',
      'Formula: A B C D = data bytes · + - * / ( ) allowed · {A:7} = bit · SIGNED(A) / S16(A*256+B) = negative values',
      'Show in GIF right slots (CUSTOM 1-4), also sent to the CYD screen',
    ]),
    (Icons.directions_car, 'Multiple cars / backup', [
      'MENU → Car/Backup: each car keeps its own settings · tap CAR on the top bar = switch car',
      'Back up everything = .zip (settings + GIFs + logo + sounds) in Download/Didissnap',
      'After reinstalling: restore from the backup, then set permissions again (overlay / battery / GPS)',
    ]),
    (Icons.power_settings_new, 'Auto start / logo / sound', [
      'MENU → Auto start: enable "Car screen wakes" + allow "Display over other apps" + disable battery saver',
      'If it does not pop up: use the head unit\'s own "Auto start app / start app on ACC ON" menu',
      'Random OYT logo + my logo + key-on sound: MENU → Logo / sound',
      'Key-on sound / boot clip play over your music, they do not stop it',
    ]),
    (Icons.sports_score, 'Race dash (AiM style) / live to the pit', [
      'Press START lap timing → the app switches to the race dash: shift lights on top · left lights = faster/slower than best · right lights = alerts',
      'Tap any box = choose what it shows (lap time · predictive · best · delta · gear · car values)',
      'Live to the pit (telemetry): set the same EMQX user / password / car ID as the pit laptop · 10–20 updates/s over mobile data',
      'Pit messages (BOX / PUSH …) show full screen for 8 s · the pit can START / STOP / set the start line · the full log is still saved in the car if the signal drops',
      'Display units (°C/°F · kPa/psi/bar · km/h/mph …): MENU → Dashboard → Units (display)',
    ]),
    (Icons.system_update, 'Update / problems', [
      'MENU → Update / log → Update app: check / download + install in the app (installs over, settings kept)',
      'Download stuck / connection lost: tap again = resume where it stopped',
      'Private repo: enter a read-only GitHub token on the update page',
      'Problem: MENU → Update / log → Send problem log → Save to Download, then send the file',
      'Menu color: tap "Color" at the top-right of MENU · Language: tap LANG',
    ]),
  ];


  /// คู่มือโปรแกรมบนคอม (Windows)
  static const List<(IconData, String, List<String>)> _win = [
    (Icons.info_outline, 'Didislivelog OBD2 ทำอะไรได้บ้าง', [
      'โปรแกรมดูค่ารถ + บันทึก + วิเคราะห์ log สำหรับโน้ตบุ๊ก Windows 10/11 ใช้คู่กับ Superlink (ESP32 อ่าน OBD2 CAN / K-Line) หรือสาย Tactrix OpenPort 2.0 (J2534)',
      'ดูค่าสด 5 หน้า: ตารางค่า OBD2 · Live data (กราฟแยกค่า ย้อนดู 10 นาที) · ตาราง Live data (RPM × MAP/TPS) · Live data ช่องใหญ่ (แบบ HTS) · แดชบอร์ดจูน',
      'ค่าเฉพาะ Honda ที่ OBD ทั่วไปไม่มี: Knock retard · หัวฉีด ms · Injector Duty · VTEC · VTC · AFM Volt และอีกหลายร้อยค่า (สแกนค่า Honda เลือกได้ 24 ค่า)',
      'บันทึกรอบวิ่ง: กดเอง หรืออัดอัตโนมัติ · แยกโฟลเดอร์ตามชื่อรถ (รุ่น + ทะเบียน) นับรอบที่ 1 2 3 เอง · เก็บข้อมูลรถ/ลูกค้าไว้กับรอบ',
      'วิเคราะห์ log: Timeplot / MultiLog (Logger Layout · Smooth · เส้นเหลืองเลื่อนทีละ ms) · XY Scatter Plot · ตารางน้ำมัน/ไฟ · เทียบรอบวิ่ง · Lap log composition (เทียบรอบสนาม)',
      'ส่งสดถึงพิท (PIT / Telemetry): ดูค่ารถในสนามแบบเรียลไทม์ · แผนที่ · ส่งข้อความถึงคนขับ · สั่ง START/STOP จับเวลาในรถ · บันทึก log ที่พิท',
      'เลือกหน่วยได้: เมตริก / อิมพีเรียล / กำหนดเอง (°C/°F · kPa/psi/bar/hPa · km/h/mph · V/mV · AFR/λ)',
      'เปิดไฟล์ Hondata FlashPro / KManager / HDS-HTS (csv) ได้ · ไฟล์ที่เปิดเก็บไว้ในโปรแกรมถาวร',
      'แจ้งเตือนบนจอ: รอบ · Knock · AFR บาง · แบตต่ำ · Injector Duty · Injector PW · น้ำร้อน · IAT · ตัด/ต่อ/หลุดการเชื่อมต่อ',
      'รายงานรอบวิ่ง 1 หน้า (ข้อสังเกต · ค่าสูงสุด · ช่วงคันเร่งสุด · กราฟ) พิมพ์ / บันทึก PDF ส่งลูกค้าได้',
      'อ่าน/ลบโค้ดเครื่องยนต์ (DTC) ภาษาไทย · อัปเดตโปรแกรมเองในตัว · ภาษาไทย / อังกฤษ',
      'ดูอย่างเดียว — ไม่ได้เขียนหรือแก้ค่าในกล่อง ECU',
    ]),
    (Icons.flag_outlined, 'เริ่มงานจูน / ไดโน ทีละขั้น', [
      '1) ต่อ Superlink (หรือสาย OpenPort) กับรถ + คอม → MENU → การเชื่อมต่อ → เลือกแหล่งข้อมูล · แถบซ้ายล่างเป็นสีเขียว = ต่อแล้ว',
      '2) คลิกชื่อรถในแถบซ้ายล่าง → ใส่ "ชื่อรถ (รุ่น + ทะเบียน)" เช่น jazzgk_mt_6667 / ลูกค้า / ของที่แต่ง → เริ่มงาน',
      '3) Honda: ไอคอนแว่นขยาย (สแกนค่า Honda) → สแกนรถ → "ใส่ชุดแนะนำ (จูน)" หรือติ๊กค่าที่อยากดู',
      '4) ปุ่มกระดิ่ง → ตั้งค่าเตือน / อัดอัตโนมัติ → เปิดอัดอัตโนมัติ + ตั้งเกณฑ์แจ้งเตือน',
      '5) วิ่ง / ลากรอบบนไดโน → โปรแกรมอัดเองเป็นรอบที่ 1 2 3 … · ดูหน้า 3 / 5 ว่าช่องไหนหนา/บาง',
      '6) จบรอบกด "ดูรายงาน" หรือเปิดหน้า Timeplot เทียบรอบ · แก้ตารางในโปรแกรมจูนของกล่อง แล้ววิ่งรอบถัดไป',
    ]),
    (Icons.download_for_offline_outlined, 'ติดตั้ง / เปิดครั้งแรก', [
      'ติดตั้งด้วย Didissnap_Setup.exe (ไม่ต้องใช้สิทธิ์ admin) หรือแตก zip แล้วเปิด Didissnap.exe',
      'ครั้งแรก Windows อาจขึ้น "Windows protected your PC" → More info → Run anyway',
      'ค่าตั้งและไฟล์บันทึกเก็บแยกจากตัวโปรแกรม อัปเดต/ติดตั้งใหม่แล้วไม่หาย',
    ]),
    (Icons.usb, 'ต่อ Superlink', [
      'MENU → การเชื่อมต่อ → "Superlink · สาย USB" (แนะนำ) / "Superlink · Bluetooth BLE" / "Superlink · WiFi" / "จำลอง (Demo)"',
      'สาย USB: เสียบสายเส้นเดียวกับที่ใช้อัปโค้ด เข้าพอร์ต USB ของบอร์ด ESP32 · พอร์ต "หาเอง" จะลองทุกพอร์ต COM จนเจอ',
      'Superlink หา CAN ก่อน ไม่เจอค่อยหา K-Line เอง (Honda / Toyota / รถที่มี OBD2)',
      'ปิด Serial Monitor ของ Arduino ก่อน (ใช้พอร์ตเดียวกัน) · ต่อคอมอยู่ Superlink จะไม่หลับ',
      'ไม่เจอพอร์ต: ลงไดรเวอร์ CP210x หรือ CH340 · ใช้สายที่รับส่งข้อมูลได้ (ไม่ใช่สายชาร์จอย่างเดียว)',
      'หาเองจะข้ามพอร์ต Bluetooth · ถ้าใช้ Bluetooth ของตัว 30 ขา ให้จับคู่ใน Windows (PIN 1234) แล้วเลือกพอร์ตเอง',
      'Bluetooth BLE: ใช้ Bluetooth ในโน้ตบุ๊ก ไม่ต้องเสียบสาย · ครั้งแรกกด BOOT ที่ Superlink ค้าง 6 วิ (เปิดโหมดจับคู่ 3 นาที) · นับเป็น 1 ใน 3 จอ BLE',
      'WiFi: ตั้ง WiFi ให้ Superlink ผ่านสาย USB ก่อน แล้วให้คอมกับ Superlink ต่อฮอตสปอตเดียวกัน',
      'มุมซ้ายบนของหน้าปัด (จุดสี + ชื่อ) คลิก = ดูสถานะการเชื่อมต่อ',
    ]),
    (Icons.cable, 'ต่อสาย Tactrix OpenPort 2.0 (J2534)', [
      'ลงไดรเวอร์ Tactrix ก่อน (มากับ EcuFlash) → เสียบสายเข้าคอมและเข้ารถ → เปิดสวิตช์กุญแจ',
      'MENU → การเชื่อมต่อ → "Tactrix OpenPort 2.0 · สาย J2534" · ไม่ต้องมี Superlink',
      'หา CAN ก่อน ไม่เจอค่อยหา K-Line เอง · ใช้ได้ทุกหน้า: หน้าปัด กราฟ ตาราง บันทึก MultiLog Custom PID อ่าน/ลบโค้ด',
      'รถ Honda CAN: หน้าสแกนค่า Honda ใช้ได้เหมือน Superlink (อ่านก้อนข้อมูลของกล่องเครื่องตรงจากสาย)',
      'อ่านอย่างเดียว ไม่มีคำสั่งแฟลชกล่อง · ปิด EcuFlash / RomRaider ก่อน (ใช้สายพร้อมกันไม่ได้)',
      'สาย J2534 ยี่ห้ออื่นที่ลงไดรเวอร์ไว้ก็เลือกได้ในหน้าการเชื่อมต่อ',
      'K-Line ปรับความเร็วเอง (เริ่ม 55 ms แล้วลดลงถ้ากล่องตอบทัน) · ดูความเร็วจริงใน log เหตุการณ์ (K rate … req/s)',
    ]),
    (Icons.keyboard_outlined, 'แถบปุ่มล่าง / คีย์ลัด', [
      'ซ้ายสุด = แถบสถานะ + ชื่อรถ · ทั้งแถบเปลี่ยนสี: เขียว = ต่อแล้ว · เหลืองส้ม = กำลังหา · แดง = ตัด / ไม่ได้ต่อ',
      'คลิกส่วนสถานะ (เช่น "OpenPort · ต่อแล้ว") = ตัด / ต่อ การเชื่อมต่อ · คลิกชื่อรถ = ข้อมูลรถ / เริ่มงาน (โชว์ ชื่อรถ · รอบถัดไป)',
      'Prev / Next = เปลี่ยนหน้า (หรือ ← → / Page Up-Down / ลากเมาส์)',
      'REC (หรือกด R) = เริ่ม/หยุดบันทึก · "REC (AUTO)" = เปิดอัดอัตโนมัติอยู่',
      'PEAK (หรือกด P) = โชว์ค่าสูงสุด/ต่ำสุด · คลิกขวาหรือกดค้างที่ปุ่ม = ล้างค่า',
      'ไอคอนท้ายแถบ: Timeplot · MultiLog · XY Scatter Plot · ตารางน้ำมัน/ไฟ · PIT (ส่งสดถึงพิท) · Lap log composition · แว่นขยาย (สแกนค่า Honda) · กระดิ่ง (อัดอัตโนมัติ / แจ้งเตือน) · เต็มจอ',
      'F3 = ตัด / ต่อ การเชื่อมต่อ · F11 = เต็มจอ / หน้าต่าง · Esc = ออกจากเต็มจอ · Ctrl + Shift + F12 = โหมดเซอร์วิส · ปุ่ม MENU ขวาสุด = เมนูตั้งค่า',
    ]),
    (Icons.table_rows_outlined, 'หน้า 1 — ตารางค่า OBD2', [
      'แสดงทุก PID ที่รถรองรับ · ค่าที่ Superlink อ่านอยู่แล้ว (รอบ ความเร็ว น้ำ IAT MAP TPS LOAD MAF องศาไฟ แบต) อัปเดตไวทันที',
      'PID ที่เหลือวนถามต่อเนื่อง (ยิ่งรถรองรับเยอะยิ่งวนนาน)',
    ]),
    (Icons.show_chart, 'หน้า 2 — Live data (กราฟแยกค่า)', [
      'หน้าตาเหมือนหน้า Timeplot แต่เป็นค่าสดจากรถ: แถบแยกค่าละเส้น · ▼ ต่ำสุด ▲ สูงสุด ⌀ เฉลี่ย · Parameter List ด้านขวา',
      'ขอบขวา = ตอนนี้ กราฟเลื่อนตามเอง · ช่วงที่โชว์ 10 วิ – 10 นาที (หรือลูกกลิ้งเมาส์ซูม)',
      'ลากกราฟไปทางซ้าย / "หยุดดู" = ย้อนดู (เก็บ 10 นาทีล่าสุด) · "กลับไปดูสด" = กลับมาตามค่าปัจจุบัน',
      'ชิปด้านบน = เลือกค่า · Logger Layout ใช้ชุดเดียวกับหน้า Timeplot · ปุ่ม ไดโน (แรงม้า) = คิดแรงม้า/แรงบิดจากความเร่ง',
      'ในหน้านี้ ← → ใช้เปลี่ยนหน้า (ดูค่าด้วยเมาส์ชี้ / คลิกปักเส้นเหลือง)',
    ]),
    (Icons.table_chart_outlined, 'หน้า 3 — ตาราง Live data', [
      'เก็บค่าจากรถสด ๆ ลงตาราง RPM × MAP หรือ RPM × TPS (เก็บตลอด แม้อยู่หน้าอื่น)',
      'ค่าในช่อง: Ignition timing / AFR / AFR − เป้า / Custom PID (เช่น VTC, Knock)',
      'กดอัดเอง หรืออัดอัตโนมัติเมื่อ รอบ ≥ 3000 และ (คันเร่ง ≥ 95% หรือ MAP ≥ 95 kPa) — ปรับได้',
      'AFR − เป้า: แถว "เป้า AFR" กดแก้ทีละคอลัมน์ · ฟ้า = หนากว่าเป้า · เขียว = ตรง (±0.3) · ส้ม/แดง = บาง',
      'กรอบขาว = ตำแหน่งเครื่องตอนนี้ · ชี้ช่อง = เฉลี่ย/ต่ำสุด/สูงสุด/จำนวนจุด · Export CSV ไป Downloads · ล้างตาราง',
    ]),
    (Icons.dashboard_outlined, 'หน้า 4 — Live data ช่องใหญ่ (แบบ HTS)', [
      'พับได้ 3 ส่วน: แถบเลือกค่าซ้าย (‹) · ตาราง Min / Avg / Max ขวา (›) · กราฟล่างสุด (˅) — คลิกแถบแคบเพื่อเปิด · จำไว้ให้ครั้งหน้า',
      'รายการซ้าย: ติ๊ก Pin = ช่องตัวเลขใหญ่ · ✓ = ตาราง Value / Min / Avg / Max · กราฟ = เส้นในกราฟ',
      'ตัวเลขเริ่มต้นสีขาว · คลิกขวาที่ช่อง/จุดสี = เลือกสีเอง · ปุ่มจานสี = คืนเป็นสีขาวทั้งหมด',
      'รีเซ็ต Min / Max = เริ่มนับค่าต่ำสุด/สูงสุดใหม่',
      'ไอคอนจานสี → ขนาดช่อง: ใหญ่ (เดิม) · กลาง (เห็น min/max) · เล็กมีชื่อกำกับ · แถวรายการ ชื่อซ้าย ค่าขวา — จอโทรศัพท์เห็นได้หลายค่าในจอเดียว',
      'สไตล์ช่องแบบใหม่ (ปุ่มจานสี → ใช้สไตล์ช่องแบบใหม่): คลิกขวาที่ช่อง = เลือกแบบ A–F · ตั้งเกณฑ์สี ฟ้า/เหลือง/แดง ต่อค่า · ใช้กับหน้า 5 และ MultiLog ด้วย',
      'กราฟ: ⏸ หยุด · ลากซ้ายแล้วปล่อย = ซูม · ดับเบิลคลิก = ซูมออก · คลิกขวาลาก / Ctrl + ลาก = เลื่อนย้อนดู (สูงสุด 10 นาที) · ลูกกลิ้ง/ปุ่มแว่น = ซูม · คลิก = ปักเส้นเหลือง · ▶ = กลับไปดูสด',
      'ปุ่มปรับ (⚙ เส้น) = Smooth/Filter · ความหนาเส้นกราฟ · ความหนาเส้นเหลือง',
    ]),
    (Icons.speed_outlined, 'หน้า 5 — แดชบอร์ดจูน', [
      'พับได้ทีละส่วน: แผงช่องปัจจุบันขวา (›) · แผงล่าง Tuning / Protection / TPS / กราฟ (˅ ที่หัว Tuning) · แถบตัวเลขล่างสุด (˅) → ตาราง AFR ขยายเต็มที่',
      'ตาราง AFR สด (แถว MAP · คอลัมน์ รอบ) ใช้ข้อมูลเดียวกับหน้า 3 · สีเทียบเป้า · ปุ่มสลับ AFR / AFR − เป้า',
      'ช่องปัจจุบัน: MAP · รอบ · AFR ตอนนี้ · ค่าช่อง/เป้า/Δ · AFR บาง/หนาสุดตอนโหลด · % ตารางที่วิ่งครบ · กดอัดเอง / ล้าง',
      'Tuning = รายการค่า · Engine Protection = Knock / Lean @ Load / Fuel Trim / Water temp / IAT / Over Rev / แบต / Injector Duty / PW (Active = แดง)',
      'TPS แนวตั้ง · Live Time Plot (เหมือนกราฟหน้า 4 · ค่าในกราฟเลือกจากช่อง "กราฟ" หน้า 4) · ค่าตัวใหญ่ด้านล่าง (AFR เปลี่ยนสีพื้นตามเป้า)',
    ]),
    (Icons.fiber_manual_record, 'บันทึกรอบวิ่ง (log)', [
      'กด REC ตอนเริ่ม กดอีกครั้งตอนจบ → ใส่หมายเหตุ (ไม่ใส่ก็ได้) → บันทึกเป็นรอบถัดไปของรถ',
      'ชื่อไฟล์: ชื่อรถ_runN_วันที่_เวลา(_หมายเหตุ).csv ในโฟลเดอร์ชื่อรถ (เช่น jazzgk_mt_6667) · ข้อมูลรถ/ลูกค้าเก็บไฟล์ .json คู่กัน',
      'อัดอัตโนมัติ (ปุ่มกระดิ่ง): เริ่มเมื่อ รอบ ≥ X และ (คันเร่ง ≥ Y หรือ MAP ≥ Z) · หยุดเมื่อคันเร่ง < ค่าที่ตั้ง นานตามวินาทีที่ตั้ง',
      'ไฟล์อยู่ที่ Documents\\logs (เปิดด้วย Excel ได้) · MENU → บันทึก CSV = ตั้งความถี่ (สูงสุด 25 ครั้ง/วิ) / ลบไฟล์เก่า · Demo ไม่บันทึก',
      'ไฟล์ log เก็บหน่วยเดิมเสมอ (°C · kPa/bar · km/h) ไม่ว่าจะตั้งหน่วยแสดงผลเป็นอะไร',
    ]),
    (Icons.notifications_active_outlined, 'แจ้งเตือนบนจอ (ปุ่มกระดิ่ง)', [
      'เด้งเป็นการ์ดมุมขวาล่าง (แบบแจ้งเตือน Windows) ซ้อนกันได้หลายข้อ + เสียง · ยังเกิดอยู่ = ค้างไว้ · พ้นแล้ว 10 วิ หายเอง · กด ✕ ปิดได้',
      'ปุ่มกระดิ่ง: ตัวเลขแดง = จำนวนแจ้งเตือนที่ยังไม่ได้ดู · คลิก = รายการย้อนหลังพร้อมเวลา · ล้าง · ตั้งค่าเตือน / อัดอัตโนมัติ',
      'รอบเครื่อง ≥ · Knock retard ≥ · AFR บาง ≥ (ตอนคันเร่งสุด) · แบตต่ำกว่า · Injector Duty ≥ · Injector PW ≥ · Water temp ≥ · IAT ≥',
      'แต่ละข้อเลือก "ปิด" ได้ · Knock / Injector Duty / PW ต้องมี Custom PID ชื่อ KNOCK RTD / INJ DUTY / INJ MS (จากส่วน Honda) — หรือค่าเดียวกันที่เลือกในหน้าสแกนค่า Honda',
    ]),
    (Icons.link_off, 'ตัด / ต่อ การเชื่อมต่อ (F3)', [
      'กด F3 (ได้ทุกหน้า) · คลิกส่วนสถานะในแถบซ้ายล่าง · หรือ MENU → การเชื่อมต่อ → ปุ่ม "ตัดการเชื่อมต่อ"',
      'ตัดแล้ว = แถบแดง "· ตัดการเชื่อมต่อแล้ว" โปรแกรมไม่ต่อเองจนกว่าจะกดต่อ · สาย/พอร์ตว่างให้โปรแกรมอื่นใช้ได้',
      'การ์ดแจ้งมุมขวาล่าง: ตัดการเชื่อมต่อแล้ว · ต่อรถแล้ว · การเชื่อมต่อหลุด (กำลังต่อใหม่เอง)',
    ]),
    (Icons.straighten, 'หน่วย (เมตริก / อิมพีเรียล / กำหนดเอง)', [
      'MENU → หน้าปัด → หน่วย (แสดงผล): กดชุด เมตริก หรือ อิมพีเรียล (°F · psi · mph)',
      'ตั้งทีละหมวด: อุณหภูมิ °C/°F · แรงดัน kPa/psi/bar/hPa · ความเร็ว km/h/mph · ไฟ V/mV · ส่วนผสม AFR/λ',
      'แยกรายค่า: ค่าไหนอยากใช้หน่วยต่างจากหมวด ตั้งได้ (เช่น BOOST psi แต่ MAP kPa)',
      'ทศนิยม (แยกรายค่า): ค่าที่มีจุดทศนิยม เลือกโชว์ 1 / 2 / 3 ตำแหน่ง หรือไม่มีทศนิยม',
      'มีผลกับ Live data · กราฟ · Peak · MultiLog / Timeplot / เทียบรอบ / XY · ไฟล์ log / ตารางน้ำมัน-ไฟ / ค่าเตือน ยังใช้หน่วยเดิม',
    ]),
    (Icons.timeline, 'Timeplot (แบบ MegaLogViewer)', [
      'ไฟล์ทางซ้ายแยกโฟลเดอร์ตามชื่อรถ · "ไม่ระบุรถ" · "ไฟล์นำเข้า" · ปุ่ม เปิดไฟล์อื่น = Hondata / HDS ฯลฯ · ‹ = พับแถบไฟล์ (› เปิดกลับ)',
      'Logger Layout: เลือกชุดแถบกราฟ (Default · Tuning · L-Series · K-Series · L-Series Turbo) หรือปุ่มแก้ = จัดแถบเองแล้วตั้งชื่อบันทึก',
      'แต่ละแถบ: ซ้าย = ชื่อ + ค่าตรงเส้นเหลือง · ขวา = ▼ ต่ำสุด ▲ สูงสุด ⌀ เฉลี่ย ในช่วงที่เห็น',
      'ติ๊กชื่อค่าด้านบน = เพิ่ม/เอาออก · คลิกขวาที่ชื่อ = เปลี่ยนสีเส้น · ปุ่มปรับ (⚙) = Smooth · ความหนาเส้น',
      'เมาส์: คลิก = วางเส้นเหลือง (ชี้เฉย ๆ ไม่ขยับ) · ลากซ้ายแล้วปล่อย = ซูมเข้าช่วงนั้น (ระหว่างลากเห็นแถบเหลือง + ความยาวช่วง) · ดับเบิลคลิก = ซูมออกทั้งไฟล์ · คลิกขวา = Graph Properties (จัด Graph · เพิ่ม/เอาค่าออก · สเกลอัตโนมัติ/กำหนดเอง · ขนาด · สี) · คลิกขวาลาก / Ctrl + ลาก = เลื่อน · ลูกกลิ้ง = ซูม · Navigator ล่าง = กระโดดไปช่วงนั้น',
      'คีย์บอร์ด: ← → = เลื่อนเส้นเหลือง (ก้าวละ 1 แถว หรือ 5-1000 ms · Shift = ×10) · Ctrl + ← → = เลื่อนกราฟ · ↑ ↓ = ซูม · Home = ทั้งไฟล์',
      'Parameter List ด้านขวา = ทุกค่า ณ เวลาเส้นเหลือง · ปุ่ม รายงาน = สรุปรอบนี้ 1 หน้า · ค่าโชว์ตามหน่วยที่ตั้ง',
    ]),
    (Icons.manage_search, 'สแกนค่า Honda (ไอคอนแว่นขยาย)', [
      'ใช้กับ Honda ที่เป็น CAN (GE · GK · FC · FK · City · CR-V ฯลฯ) ผ่าน Superlink หรือ OpenPort · อ่านอย่างเดียว ไม่เขียนลงกล่อง',
      'เครื่องติด → กด "สแกนรถ" (หากล่องเครื่องเอง 18DA10F1 MT / 11 AT / 0E CVT) → ซ้าย = ก้อนที่กล่องตอบ · ขวา = ทุกค่าที่อ่านได้ + ค่าตอนนี้ · ‹ = พับแถบซ้าย',
      'ติ๊กค่าที่อยากดู (สูงสุด 24) หรือกด "ใส่ชุดแนะนำ (จูน)" · ค่าที่เลือก = ช่อง HONDA 1-24 ใช้ได้ทุกหน้า + บันทึก log',
      '1 ก้อน (เช่น 2610) = หลายสิบค่าในคำถามเดียว · "ถามก้อนทุก" 100 ms แนะนำ',
      'รถ K-Line (เช่น Jazz GD): ปุ่ม "รถ K-Line" มุมขวาบน (ทดลอง · Superlink เฟิร์มแวร์ 2026.12.06b ขึ้นไป) → สแกนตาราง → เฝ้าดูไบต์ที่เปลี่ยน → บันทึก/คัดลอกผลส่งมาช่วยจับคู่ค่า',
    ]),
    (Icons.palette_outlined, 'หน้าตาโปรแกรม (ปุ่มจานสีแถบล่าง · หรือ MENU → อัปเดต / log → หน้าตาโปรแกรม (ขั้นสูง))', [
      'ค่าเริ่มต้น: Didislivelog — ดำคาร์บอน หัวข้อ/ปุ่มส้ม ตัวเลขขาว ฟอนต์ Kanit · สีในตารางแบบเดิม (ไม่ต้องตั้งอะไร)',
      'ธีมอื่นให้เลือก: Classic (เดิม) · Carbon (ตัวเลข monospace) · Racing Blue · Racing Red · กลางแดด (ตัวใหญ่ ขอบชัด อ่านง่ายตอนแดดสะท้อน) · Light (พื้นขาว)',
      'ตัวหนังสือ: ฟอนต์ ปกติ / Kanit / Prompt / Sarabun · ตัวเลขตามธีม / ปกติ / Monospace · ขนาดทั้งโปรแกรม 80–140 %',
      'หัวข้อแผง: เต็มแถบ หรือ เส้นใต้ · เลือกสีหัวข้อ · พื้นหลัง · พื้นแผง · สีเน้น · สีตัวหนังสือ ทับธีมได้ (กด "ตามธีม" = กลับ)',
      'สีในตาราง Live data / ตารางน้ำมัน-ไฟ / XY: ฟ้า-เขียว-เหลือง-แดง · น้ำเงิน-ขาว-แดง · เขียว-เหลือง-แดง · สีเดียวไล่เข้ม (ตาราง AFR − เป้า ใช้สีตามความหมายเสมอ)',
      'คืนค่าเริ่มต้น = ล้างที่ปรับย่อยทั้งหมด (ธีมที่เลือกยังอยู่) · มีผลกับโปรแกรมบนคอมเท่านั้น',
    ]),
    (Icons.stacked_line_chart, 'MultiLog (หน้าตาแบบ MegaLogViewer HD)', [
      'เปิดจากปุ่ม "ดู log ▴" ที่แถบล่าง → MultiLog · ใช้ไฟล์ชุดเดียวกับหน้า Timeplot',
      'แท็บด้านบน = Logger Layout กดสลับได้ทันที · ปุ่มแก้ = จัดแล้วตั้งชื่อบันทึก · ถังขยะ = ลบ Layout ของเรา',
      'แถบซ้ายสลับ "ไฟล์" / "Quick Views" · ‹ = พับแถบซ้าย',
      'Quick Views: "ค่าต่อ Graph" ด้านบนตั้งที่เดียว (2–6) ทุก Graph ใช้เท่ากัน · ช่องว่าง = "ช่อง n — เลือกค่า" ไม่วาดในกราฟ · ค่าที่เกินจำนวนซ่อนไว้',
      'กดชื่อ = เปลี่ยนค่า · ช่องสี = เปลี่ยนสีเส้น · ✕ = เอาออก · ⋯ = ย้ายขึ้น/ลง/ลบกราฟ · + เพิ่ม Graph (ได้กราฟเปล่า)',
      'แถบสถานะ: Record · Zoom · เวลา · |◀ ▶ ⏸ ▶| (Space = เล่น/หยุด) · Play speed 10–800 %',
      'ช่องเกจด้านล่าง: ลากแถบขีดเหนือช่องขึ้น-ลง = ปรับความสูง (ดับเบิลคลิก = ขนาดเดิม) · มีแถบเลื่อน · ปุ่มจานสี = สีพื้นหลัง / สีช่องค่า · คลิกขวาที่ช่อง = เปลี่ยนสี',
      'เมาส์ คีย์บอร์ด Smooth รายงาน ใช้เหมือนหน้า Timeplot',
    ]),
    (Icons.scatter_plot_outlined, 'XY Scatter Plot', [
      'แต่ละแถวใน log เป็น 1 จุด · เลือกแกน X / แกน Y / สีจุด เองได้ทุกค่า',
      'ชุดสำเร็จ: RPM × AFR สี MAP · MAP × องศาไฟ สี knock · RPM × หัวฉีด% สี MAP · RPM × ไฟ สี knock',
      'หลายไฟล์ = รูปจุดต่างกัน · ตัวกรอง: คันเร่ง / รอบ / Fuel Status · ‹ = พับแถบไฟล์',
      'ลากกรอบ = ซูม · ดับเบิลคลิก = กลับ · ชี้จุด = ดูค่าทั้งแถว',
    ]),
    (Icons.grid_on, 'ตารางน้ำมัน / ไฟ (จาก log)', [
      'เอารอบวิ่งที่บันทึกไว้มาเรียงเป็นตาราง รอบเครื่อง × MAP (หรือ LOAD / TPS)',
      'แต่ละช่อง = ค่าเฉลี่ยจริง: AFR / องศาไฟ / Knock retard / AFR − เป้า / หัวฉีด % / ms / Fuel trim / Lambda',
      'เลือกหลายไฟล์ได้ (รวมข้อมูล) · "ขั้นต่ำ" = ช่องที่มีจุดน้อยกว่านี้ไม่โชว์ · "ตัดช่วงถอนคันเร่ง" · ‹ = พับแถบรอบวิ่ง',
      'ส่งออก CSV ไป Downloads · ตารางนี้ใช้หน่วยเดิมเสมอ (kPa) ให้ตรงกับโปรแกรมจูน',
    ]),
    (Icons.description_outlined, 'รายงานรอบวิ่ง', [
      'บันทึกรอบแล้วกด "ดูรายงาน" หรือปุ่ม รายงาน ในหน้า Timeplot → เปิดในเบราว์เซอร์',
      'หัวรายงาน: รุ่น · ทะเบียน · รอบที่ · ลูกค้า · ของที่แต่ง · วันเวลา · ความยาว',
      'ข้อสังเกตอัตโนมัติ: AFR บาง/หนาช่วงคันเร่งสุด · Knock · หัวฉีดเกิน 85% · น้ำร้อน · IAT สูง',
      'ตารางต่ำสุด/เฉลี่ย/สูงสุด ทั้งรอบ + เฉพาะช่วงคันเร่งสุด · กราฟรอบ/AFR/MAP/องศาไฟ/Knock · AFR ตามรอบ',
      'ปุ่ม "พิมพ์ / บันทึก PDF" ในหน้ารายงาน',
    ]),
    (Icons.podcasts, 'PIT — ส่งสดถึงพิท (Telemetry)', [
      'รถ (แอปแอนดรอยด์) ส่งค่าผ่านเน็ตมือถือ → EMQX Cloud → โน้ตบุ๊กที่พิท · ตั้งชื่อผู้ใช้/รหัส/รหัสรถ ทั้งสองฝั่งให้ตรงกัน (ปุ่ม ⚙ ในหน้า PIT)',
      'หน้า PIT: เวลารอบ (เดินต่อเนื่อง) · ค่ารถ · กราฟ 60 วิ · แผนที่ดาวเทียม + ลูกศรรถ · แถบบนบอก ● LIVE + ดีเลย์',
      'ส่งข้อความถึงคนขับ: BOX / PUSH / SLOW … ขึ้นเต็มจอในรถ 8 วิ · คลิกขวาที่ปุ่ม = แก้คำ · พิมพ์ข้อความเองได้',
      'สั่งจับเวลาในรถ: START / STOP · ตั้งเส้นสตาร์ต / จุดแบ่ง sector ที่ตำแหน่งรถ หรือคลิกบนเส้นทางในแผนที่ · รถตอบกลับทุกคำสั่ง',
      'บันทึก log ที่พิท: ● REC · ไฟล์ใหม่ · เปิดโฟลเดอร์ (pit_รหัสรถ_….csv + รายการรอบ) · เปิดดูใน Lap log composition ได้',
    ]),
    (Icons.compare_arrows, 'Lap log composition (เทียบรอบสนาม)', [
      'เปิดไฟล์ pit_….csv หรือไฟล์จากรถ lap_…_data.csv (+ .json) · ติ๊กรอบที่จะเทียบ · รอบดีสุดสีเขียว · REF = รอบอ้างอิง',
      'แกน X ระยะทาง (ทุกรอบยาวเท่ารอบอ้างอิง) หรือเวลา · กราฟ Time compared (ช้า/เร็วกว่ารอบอ้างอิง) · เลือกค่าได้ 4 ค่า + GPS Speed · ล้อเมาส์ซูม',
      'ตาราง เวลารอบ / Gap / S1–S3 / ระยะ / V max / V min / RPM max / TPS ≥95% · แถบ คันเร่งสุด / เบรกหนัก / เข้าโค้ง',
      'แผนที่ด้านขวา: เส้นทางทุกรอบ + จุดรถตามเคอร์เซอร์ · ต้องกด START จับเวลาในรถก่อน ถึงจะแยกเป็นรอบได้',
      'log จากจอรถ: ในจอรถ MENU → ส่ง log ไปคอม (.zip) → ส่งไฟล์มาคอม → ปุ่ม "นำเข้าจากจอรถ (.zip)" (หน้านี้ / Timeplot)',
      'Split report (ปุ่มด้านบน): ตัดเวลาตามโค้งอัตโนมัติ · ตารางทุก lap × ทุกช่วง · เขียว = ช่วงดีสุด · แดง = ช้าสุด · ดีสุดตามทฤษฎี / เฉลี่ย / มัธยฐาน · เลือกแบ่งตาม โค้ง / 10 ช่วง / Sector',
      'รายการไฟล์บอกจำนวน lap · คีย์บอร์ด: ← → เลื่อนเคอร์เซอร์ (Shift ×10) · ↑ ↓ ซูม · Ctrl + ← → เลื่อนกราฟ · Home = ทั้งรอบ',
      'พับได้ทุกหัวข้อ: ˅ ที่มุมของกราฟ (ซ้ายบน) / ตาราง / สรุปการขับ (ขวาบน) · › ที่หัวแผนที่ · คลิกแถบชื่อ = เปิดกลับ',
    ]),
    (Icons.build_circle_outlined, 'โหมดเซอร์วิส (ต้องใส่รหัส)', [
      'เข้า: Ctrl + Shift + F12 หรือคลิกเลขเวอร์ชันใต้หัว SETTINGS ใน MENU 7 ครั้ง · ครั้งแรกให้ตั้งรหัส (ลืมรหัส = ต้องล้างค่า/ลงใหม่)',
      'ประวัติอัพเดททั้งหมด (ไทย/EN ค้นหาได้) · ข้อมูลเครื่อง · สุขภาพการเชื่อมต่อ (K rate / หลุดกี่ครั้ง)',
      'แจ้งปัญหา = ไฟล์ .zip (ข้อมูลเครื่อง + ค่าตั้งที่ตัดรหัสผ่านแล้ว + log) · ขั้นสูง: log J2534 ละเอียด / ล็อกช่วงเว้น K-Line / ล้างค่าโรงงาน',
    ]),
    (Icons.tune, 'Custom PID / Honda', [
      'MENU → Custom PID / Honda: Auto scan หากล่องเครื่อง · ECU 18DA10F1 (MT) / 18DA11F1 (AT) / 18DA0EF1 (CVT) · ติ๊กค่าได้ 4 ค่า → ใส่ลง Custom PID 1-4 (แบบเดิม — แนะนำใช้หน้าสแกนค่า Honda แทน ไวกว่า)',
      'ค่าที่มี: KNOCK RTD · INJ MS · INJ DUTY (ทศนิยม 2 ตำแหน่ง) · VTEC · VTC ANGLE · VTC CMD · IGN HDS · KNOCK CTRL · AFM V (แรงดัน MAF) · CAT TEMP',
      'ขึ้น -- ตลอด = กล่องไม่ตอบ: กด Auto scan หรือเปลี่ยน ECU เป็น 11 / 0E · รุ่น K-Line (เช่น Jazz GD) ใช้ชุดนี้ไม่ได้',
      'ตั้งเองแบบ Torque: header / คำสั่ง / สูตร (A B C D = ไบต์ · AA AB … = ไบต์ที่ 27+ · {A:7} = บิต) → "บันทึก + ทดสอบ" ดูคำตอบดิบ',
      'ค่า CUSTOM 1-4 ใช้ได้ทุกหน้า: กราฟ · Live data · ตาราง Live data · แดชบอร์ดจูน · บันทึกลง log · แจ้งเตือน',
    ]),
    (Icons.build_outlined, 'โค้ดเครื่องยนต์ (DTC)', [
      'MENU → โค้ดเครื่องยนต์ = อ่าน / ลบโค้ด พร้อมคำอธิบายภาษาไทย',
    ]),
    (Icons.speed, 'ปรับค่าให้ตรง', [
      'MENU → หน้าปัด → ปรับค่า = ชดเชยความเร็ว / ค่าเซนเซอร์ ของ Superlink',
    ]),
    (Icons.system_update, 'อัปเดต / ปัญหา', [
      'MENU → อัปเดต / log → เช็ก → โหลด: ติดตั้งตัวใหม่ให้เองแล้วเปิดใหม่ · ดูว่ามีอะไรใหม่ได้ก่อนกดอัปเดต',
      'เลขเวอร์ชัน Win 1.2.x · ครบ 50 ครั้งขึ้นเลขกลาง (1.2.49 → 1.3.0)',
      'แตก zip ไว้ใน Program Files จะอัปเดตเองไม่ได้ → ใช้ตัวติดตั้ง หรือวางไว้ Desktop / D:\\',
      'อัปเดตเฟิร์มแวร์ Superlink: MENU → อัปเดต / log → เฟิร์มแวร์ Superlink → อัปเดตจาก GitHub',
      'มีปัญหา: MENU → อัปเดต / log → ส่ง log ปัญหา หรือโหมดเซอร์วิส → แจ้งปัญหา (ไฟล์ .zip)',
      'สีเมนู: คลิก "สี" มุมขวาบนของ MENU · ภาษา: คลิก "LANG"',
    ]),
  ];

  static const List<(IconData, String, List<String>)> _winEn = [
    (Icons.info_outline, 'What Didislivelog OBD2 can do', [
      'Live data + logging + log analysis for Windows 10/11 laptops, with Superlink (ESP32 reading OBD2 CAN / K-Line) or a Tactrix OpenPort 2.0 (J2534) cable',
      'Five live pages: OBD2 table · Live data (strip per value, 10 min back) · live data table (RPM × MAP/TPS) · big-tile Live data (HTS style) · tuning dashboard',
      'Honda-only values standard OBD lacks: knock retard · injector ms · injector duty · VTEC · VTC · AFM volt and hundreds more (Honda scan, pick up to 24)',
      'Run logging: manual or automatic · folders per car name (model + plate), runs numbered 1 2 3 · car/customer info stored with each run',
      'Log analysis: Timeplot / MultiLog (Logger Layouts · smooth · cursor in ms) · XY Scatter Plot · fuel/ignition table · run compare · Lap log composition',
      'Live to the pit (PIT / telemetry): car values in real time · map · messages to the driver · START/STOP lap timing remotely · pit-side logging',
      'Units: metric / imperial / custom (°C/°F · kPa/psi/bar/hPa · km/h/mph · V/mV · AFR/λ)',
      'Opens Hondata FlashPro / KManager / HDS-HTS csv files · opened files are kept inside the program',
      'On-screen alerts: RPM · knock · lean AFR · low battery · injector duty / PW · coolant · IAT · link off / on / lost',
      'One-page run report to print / save as PDF for customers',
      'Read/clear engine codes (DTC) · built-in self update · Thai / English',
      'Read-only — never writes to the ECU',
    ]),
    (Icons.flag_outlined, 'Tuning / dyno day step by step', [
      '1) Connect Superlink (or OpenPort) to the car + laptop → MENU → Connection → pick the source · the bottom-left block turns green = connected',
      '2) Click the car name in the bottom-left block → "Car name (model + plate)" e.g. jazzgk_mt_6667 / customer / mods → Start',
      '3) Honda: magnifier icon (Honda scan) → Scan car → "Add tuning preset" or tick the values you want',
      '4) Bell button → turn on auto record + set alert thresholds',
      '5) Drive / pull on the dyno → runs are recorded as run 1 2 3 … · watch pages 3 / 5 for rich/lean cells',
      '6) After a run press "View report" or open Timeplot · fix the map in your ECU software, then the next run',
    ]),
    (Icons.download_for_offline_outlined, 'Install / first start', [
      'Install with Didissnap_Setup.exe (no admin needed) or unzip and run Didissnap.exe',
      'Windows may show "Windows protected your PC" → More info → Run anyway',
      'Settings and logs are stored separately, they survive updates and reinstalls',
    ]),
    (Icons.usb, 'Connect Superlink', [
      'MENU → Connection → "Superlink · USB" (recommended) / "Superlink · Bluetooth BLE" / "Superlink · WiFi" / "Demo"',
      'USB: same cable you flash with, into the ESP32 board · port "auto" tries every COM port',
      'Superlink tries CAN first, then K-Line (Honda / Toyota / any OBD2 car)',
      'Close the Arduino Serial Monitor first · Superlink stays awake while a PC is connected',
      'No port: install the CP210x or CH340 driver · use a data cable, not a charge-only one',
      'Auto skips Bluetooth ports · for the 30-pin board over Bluetooth pair it in Windows (PIN 1234) and pick the port',
      'BLE: laptop Bluetooth, no cable · first time hold BOOT on Superlink 6 s (pairing 3 min) · counts as 1 of 3 BLE screens',
      'WiFi: set Superlink WiFi over USB first, then put the PC and Superlink on the same hotspot',
      'Top-left of the dashboard (dot + name) click = connection status',
    ]),
    (Icons.cable, 'Connect a Tactrix OpenPort 2.0 (J2534) cable', [
      'Install the Tactrix driver first (comes with EcuFlash) → plug the cable into the PC and the car → ignition ON',
      'MENU → Connection → "Tactrix OpenPort 2.0 · J2534 cable" · no Superlink needed · pick the official Tactrix driver (not OPTA)',
      'Tries CAN first, then K-Line (KWP / ISO9141, incl. 5-baud for Jazz GD) · works on every page: dashboards, graphs, tables, logging, MultiLog, Custom PID, read/clear codes',
      'Honda CAN cars: the Honda scan page works the same as with Superlink (reads ECU blocks straight through the cable)',
      'Read-only, no ECU flashing · close EcuFlash / RomRaider first (only one program can use the cable)',
      'Other J2534 cables with an installed driver can be picked on the Connection page',
    ]),
    (Icons.keyboard_outlined, 'Bottom bar / shortcuts', [
      'Far left = status + car name block · the whole block changes color: green = connected · amber = searching · red = off / not connected',
      'Click the status part (e.g. "OpenPort · Connected") = disconnect / connect · click the car name = car info / start job (shows car name · next run)',
      'Prev / Next = change page (or ← → / Page Up-Down / mouse drag)',
      'REC (or R) = start/stop logging · "REC (AUTO)" = auto record is on',
      'PEAK (or P) = show max/min · right-click or long-press = reset',
      'Icons: Timeplot · MultiLog · XY Scatter Plot · fuel/ignition table · PIT (live to the pit) · Lap log composition · magnifier (Honda scan) · bell (auto record / alerts) · full screen',
      'F3 = disconnect / connect · F11 = full screen / window · Esc = leave full screen · Ctrl + Shift + F12 = service mode · MENU at the far right = settings',
    ]),
    (Icons.table_rows_outlined, 'Page 1 — OBD2 table', [
      'Every PID the car supports · values Superlink already streams (RPM, speed, coolant, IAT, MAP, TPS, load, MAF, timing, battery) update instantly',
      'Other PIDs are polled in a loop (more PIDs = longer loop)',
    ]),
    (Icons.show_chart, 'Page 2 — Live data (strip per value)', [
      'Looks like Timeplot but live from the car: one strip per value · ▼ min ▲ max ⌀ avg · Parameter List on the right',
      'Right edge = now, follows by itself · window 10 s – 10 min (or mouse-wheel zoom)',
      'Drag left / "Pause" = look back (last 10 minutes kept) · "Back to live" = follow again',
      'Chips at the top = choose values · same Logger Layouts as Timeplot · Dyno (horsepower) button = power/torque from acceleration',
      'On this page ← → change pages (read values with the mouse / click to pin the cursor)',
    ]),
    (Icons.table_chart_outlined, 'Page 3 — live data table', [
      'Collects live values into RPM × MAP or RPM × TPS (keeps collecting on other pages)',
      'Cell value: ignition timing / AFR / AFR − target / Custom PID (e.g. VTC, knock)',
      'Record manually, or auto when RPM ≥ 3000 and (TPS ≥ 95% or MAP ≥ 95 kPa) — adjustable',
      'AFR − target: edit the "target AFR" row per column · blue = richer · green = on target (±0.3) · orange/red = leaner',
      'White frame = where the engine is now · hover = avg/min/max/count · Export CSV to Downloads · clear',
    ]),
    (Icons.dashboard_outlined, 'Page 4 — big-tile Live data (HTS style)', [
      'Three foldable parts: left value list (‹) · Min / Avg / Max table (›) · bottom graph (˅) — click the slim bar to open · remembered',
      'Left list: Pin = big tile · ✓ = Value / Min / Avg / Max table · graph = line in the graph',
      'Numbers are white by default · right-click a tile/dot = pick a color · palette button = all white again',
      'Reset Min / Max = start counting again',
      'Palette icon → Tile size: large (original) · medium (with min/max) · small with label · list rows, name left value right — fits many values on a phone screen',
      'New tile style (palette → use new tile style): right-click a tile = style A–F · color thresholds per value · also used on page 5 and MultiLog',
      'Graph: ⏸ pause · left-drag and release = zoom · double-click = zoom out · right-drag / Ctrl + drag = look back (up to 10 min) · wheel/magnifier = zoom · click = pin cursor · ▶ = back to live',
      'Adjust button (⚙) = smooth/filter · line width · cursor width',
    ]),
    (Icons.speed_outlined, 'Page 5 — tuning dashboard', [
      'Fold parts one by one: current-cell panel on the right (›) · bottom panels Tuning / Protection / TPS / graph (˅ on the Tuning header) · number strip at the bottom (˅) → the AFR table fills the page',
      'Live AFR table (rows MAP · columns RPM), same data as page 3 · colored vs target · toggle AFR / AFR − target',
      'Current cell: MAP · RPM · AFR now · cell/target/Δ · leanest/richest at load · % of table covered · record / clear',
      'Tuning = value list · Engine Protection = knock / lean @ load / fuel trim / water temp / IAT / over rev / battery / injector duty / PW (Active = red)',
      'TPS bar · live time plot (same as page 4, lines chosen with "Graph" on page 4) · big runtime values (AFR tile colored vs target)',
    ]),
    (Icons.fiber_manual_record, 'Logging runs', [
      'Press REC to start, again to stop → optional note → saved as the next run of the car',
      'File name: carname_runN_date_time(_note).csv in the car-name folder (e.g. jazzgk_mt_6667) · car/customer info in a .json next to it',
      'Auto record (bell): starts at RPM ≥ X and (throttle ≥ Y or MAP ≥ Z) · stops when throttle stays below the set value',
      'Files are in Documents\\logs (open with Excel) · MENU → CSV log = rate (up to 25/s) / delete old files · Demo does not log',
      'Log files always keep original units (°C · kPa/bar · km/h) whatever display units you choose',
    ]),
    (Icons.notifications_active_outlined, 'On-screen alerts (bell)', [
      'Pops up as cards at the bottom right (like Windows notifications), stacked + sound · stays while active · disappears 10 s after · ✕ to close',
      'Bell button: red number = unread alerts · click = history with times · clear · alert / auto record settings',
      'RPM ≥ · knock retard ≥ · lean AFR ≥ (at WOT) · battery below · injector duty ≥ · injector PW ≥ · water temp ≥ · IAT ≥',
      'Each can be "off" · knock / injector duty / PW need Custom PIDs named KNOCK RTD / INJ DUTY / INJ MS (from the Honda section) — or the same values picked in Honda scan',
    ]),
    (Icons.link_off, 'Disconnect / connect (F3)', [
      'Press F3 (any page) · click the status part of the bottom-left block · or MENU → Connection → "Disconnect"',
      'Off = red block "· Disconnected", the program does not reconnect until you connect · the cable/port is free for other programs',
      'Bottom-right notices: Disconnected · Connected to car · Connection lost (reconnecting by itself)',
    ]),
    (Icons.straighten, 'Units (metric / imperial / custom)', [
      'MENU → Dashboard → Units (display): press Metric or Imperial (°F · psi · mph)',
      'Per category: temperature °C/°F · pressure kPa/psi/bar/hPa · speed km/h/mph · voltage V/mV · mixture AFR/λ',
      'Per value: give any single value a different unit (e.g. BOOST in psi but MAP in kPa)',
      'Decimals (per value): values with decimals can show 1 / 2 / 3 places or none',
      'Applies to Live data · graphs · peaks · MultiLog / Timeplot / compare / XY · log files / fuel-ignition table / alert thresholds keep original units',
    ]),
    (Icons.timeline, 'Timeplot (MegaLogViewer style)', [
      'Files on the left grouped by car name · "No car" · "Imported files" · Open other file = Hondata / HDS etc. · ‹ = collapse the file list (› to open)',
      'Logger Layout: pick a set (Default · Tuning · L-Series · K-Series · L-Series Turbo) or the edit button = arrange and save under a name',
      'Each strip: left = name + value at the cursor · right = ▼ min ▲ max ⌀ avg in view',
      'Tick value chips at the top = add/remove · right-click a chip = line color · adjust (⚙) = smooth · line width',
      'Mouse: click = place the yellow cursor (hovering does not move it) · left-drag and release = zoom into that range (yellow band + length while dragging) · double-click = zoom out to the whole file · right-click = Graph Properties (arrange graphs · add/remove values · auto/manual scale · size · color) · right-drag / Ctrl + drag = pan · wheel = zoom · Navigator at the bottom = jump',
      'Keys: ← → = move cursor (1 row or 5-1000 ms · Shift = ×10) · Ctrl + ← → = pan · ↑ ↓ = zoom · Home = whole file',
      'Parameter List on the right = every value at the cursor · Report button = one-page summary · values follow your display units',
    ]),
    (Icons.manage_search, 'Honda scan (magnifier icon)', [
      'For CAN Hondas (GE · GK · FC · FK · City · CR-V …) through Superlink or OpenPort · read-only',
      'Engine running → "Scan car" (finds the ECU: 18DA10F1 MT / 11 AT / 0E CVT) → left = blocks that answered · right = every value + current reading · ‹ = collapse the left panel',
      'Tick values (up to 24) or "Add tuning preset" · picked values = HONDA 1-24 slots on every page + logging',
      'One block (e.g. 2610) = dozens of values in one request · "Ask blocks every" 100 ms recommended',
      'K-Line cars (e.g. Jazz GD): "K-Line car" button top-right (experimental · Superlink firmware 2026.12.06b+) → scan tables → watch changing bytes → save/copy the results to map values',
    ]),
    (Icons.palette_outlined, 'Appearance (palette button on the bottom bar · or MENU → Update / log → Appearance (advanced))', [
      'Default: Didislivelog — carbon black, orange headers/buttons, white numbers, Kanit font · original table colors (nothing to set)',
      'Other themes: Classic (original) · Carbon (monospace numbers) · Racing Blue · Racing Red · Sunlight (bigger text, strong borders) · Light (white background)',
      'Text: font Normal / Kanit / Prompt / Sarabun · numbers by theme / normal / monospace · overall size 80–140 %',
      'Panel headers: full bar or underline · header color · background · panel · accent · text color can override the theme ("Theme default" = back)',
      'Table colors for Live data / fuel-ignition table / XY: blue-green-yellow-red · blue-white-red · green-yellow-red · single color ramp (AFR − target always keeps its meaning colors)',
      'Reset clears all fine-tuning (the chosen theme stays) · applies to the PC program only',
    ]),
    (Icons.stacked_line_chart, 'MultiLog (MegaLogViewer HD style)', [
      'Open from the "Logs ▴" button on the bottom bar → MultiLog · uses the same files as Timeplot',
      'Tabs at the top = Logger Layouts · edit = arrange and save · bin = delete your layout',
      'Left panel switches "Files" / "Quick Views" · ‹ = collapse it',
      'Quick Views: "Values per graph" at the top is one setting (2–6) for every graph · empty slots show "Slot n — choose" and are not drawn · extra values are hidden',
      'Click a name = change value · color box = line color · ✕ = remove · ⋯ = move up/down/delete graph · + Add Graph (empty graph)',
      'Status bar: Record · Zoom · time · |◀ ▶ ⏸ ▶| (Space = play/pause) · play speed 10–800 %',
      'Gauge panel at the bottom: drag the grip above it = resize (double-click = default) · scrollbar · palette = background / tile color · right-click a gauge = color',
      'Mouse, keys, smooth, report work like Timeplot',
    ]),
    (Icons.scatter_plot_outlined, 'XY Scatter Plot', [
      'Each log row is one point · choose X / Y / color from any value',
      'Presets: RPM × AFR color MAP · MAP × ignition color knock · RPM × injector% color MAP · RPM × ignition color knock',
      'Several files = different point shapes · filters: throttle / RPM / fuel status · ‹ = collapse the file list',
      'Drag a box = zoom · double-click = back · hover a point = the whole row',
    ]),
    (Icons.grid_on, 'Fuel / ignition table (from logs)', [
      'Builds an RPM × MAP (or LOAD / TPS) table from saved runs',
      'Each cell = real average: AFR / ignition / knock retard / AFR − target / injector % / ms / fuel trim / lambda',
      'Several files can be combined · "Minimum" hides cells with fewer points · "Cut throttle lift-off" · ‹ = collapse the run list',
      'Export CSV to Downloads · this table always uses original units (kPa) to match your tuning software',
    ]),
    (Icons.description_outlined, 'Run report', [
      'After saving a run press "View report", or Report in Timeplot → opens in your browser',
      'Header: model · plate · run · customer · mods · date · length',
      'Automatic notes: lean/rich at WOT · knock · injector over 85% · coolant · IAT',
      'Min/avg/max for the whole run + WOT only · charts RPM/AFR/MAP/timing/knock · AFR vs RPM',
      '"Print / save PDF" button on the report',
    ]),
    (Icons.podcasts, 'PIT — live to the pit (telemetry)', [
      'The car (Android app) sends over mobile data → EMQX Cloud → the pit laptop · set the same user / password / car ID on both sides (⚙ on the PIT page)',
      'PIT page: lap time (runs continuously) · car values · 60 s graph · satellite map + car arrow · top bar ● LIVE + delay',
      'Messages to the driver: BOX / PUSH / SLOW … full screen in the car for 8 s · right-click a button = edit the text · type your own',
      'Remote lap timing: START / STOP · set the start line / sector splits at the car or by clicking the path on the map · the car confirms each command',
      'Pit logging: ● REC · new file · open folder (pit_carID_….csv + lap list) · open it in Lap log composition',
    ]),
    (Icons.compare_arrows, 'Lap log composition (compare laps)', [
      'Open pit_….csv or the car\'s lap_…_data.csv (+ .json) · tick laps to compare · best lap in green · REF = reference lap',
      'X axis by distance (laps scaled to the reference) or time · Time compared graph (gap to reference) · up to 4 values + GPS speed · mouse wheel zoom',
      'Table: lap time / gap / S1–S3 / distance / V max / V min / RPM max / TPS ≥95% · full throttle / heavy braking / cornering bars',
      'Map on the right: every lap + car dot at the cursor · press START lap timing in the car first so laps can be split',
      'Logs from the head unit: MENU → Send logs to PC (.zip) on the head unit → copy to the PC → "Import from head unit (.zip)" (this page / Timeplot)',
      'Split report (button at the top): auto split by corners · table of every lap × segment · green = best segment · red = slowest · best theoretical / average / median · split by corners / 10 parts / sectors',
      'The file list shows the lap count · keys: ← → move cursor (Shift ×10) · ↑ ↓ zoom · Ctrl + ← → pan · Home = whole lap',
      'Every section collapses: ˅ in the corner of a graph (top-left) / table / driving summary (top-right) · › on the map header · click the title bar to reopen',
    ]),
    (Icons.build_circle_outlined, 'Service mode (PIN)', [
      'Open: Ctrl + Shift + F12, or click the version under SETTINGS in MENU 7 times · set a PIN the first time (forgot it = reset / reinstall)',
      'Full update history (Thai/EN, searchable) · device info · link health (K rate / drop count)',
      'Support = one .zip (device info + settings without passwords + log) · Advanced: verbose J2534 log / lock K-Line gap / factory reset',
    ]),
    (Icons.tune, 'Custom PID / Honda', [
      'MENU → Custom PID / Honda: Auto scan finds the engine ECU · ECU 18DA10F1 (MT) / 18DA11F1 (AT) / 18DA0EF1 (CVT) · tick up to 4 values → Custom PID 1-4 (old way — Honda scan is faster)',
      'Values: KNOCK RTD · INJ MS · INJ DUTY (2 decimals) · VTEC · VTC ANGLE · VTC CMD · IGN HDS · KNOCK CTRL · AFM V (MAF voltage) · CAT TEMP',
      'Always -- = no reply: press Auto scan or try ECU 11 / 0E · K-Line cars (e.g. Jazz GD) cannot use this set',
      'Torque style: header / command / formula (A B C D = bytes · AA AB … = byte 27+ · {A:7} = bit) → "save + test" shows the raw reply',
      'CUSTOM 1-4 work everywhere: graph · Live data · live table · tuning dashboard · logs · alerts',
    ]),
    (Icons.build_outlined, 'Engine codes (DTC)', [
      'MENU → Engine codes = read / clear with descriptions',
    ]),
    (Icons.speed, 'Calibration', [
      'MENU → Gauges → Calibrate = speed / sensor correction in Superlink',
    ]),
    (Icons.system_update, 'Update / problems', [
      'MENU → Update / log → check → download: installs and restarts by itself · see what is new before updating',
      'Version Win 1.2.x · every 50 builds the middle number goes up (1.2.49 → 1.3.0)',
      'An unzipped copy in Program Files cannot update itself → use the installer, or put it on the Desktop / D:\\',
      'Superlink firmware: MENU → Update / log → Superlink firmware → update from GitHub',
      'Problems: MENU → Update / log → send problem log, or service mode → Support (.zip)',
      'Menu color: click "Color" top-right of MENU · language: click "LANG"',
    ]),
  ];

  /// Didislivelog_T: ตัดเรื่อง Honda ออกจากคู่มือ (สแกนค่า Honda / ไฟล์ Hondata / ชุดกราฟเครื่อง Honda)
  static List<(IconData, String, List<String>)> _noHonda(List<(IconData, String, List<String>)> secs) {
    String fix(String x) => x
        .replaceAll(' (Honda / Toyota / รถที่มี OBD2)', ' (Toyota / รถที่มี OBD2)')
        .replaceAll(' (Honda / Toyota / any OBD2 car)', ' (Toyota / any OBD2 car)')
        .replaceAll(' · แว่นขยาย (สแกนค่า Honda)', '')
        .replaceAll(' · magnifier (Honda scan)', '')
        .replaceAll(' (จากส่วน Honda) — หรือค่าเดียวกันที่เลือกในหน้าสแกนค่า Honda', '')
        .replaceAll(' (from the Honda section) — or the same values picked in Honda scan', '')
        .replaceAll('เปิดไฟล์อื่น = Hondata / HDS ฯลฯ', 'เปิดไฟล์อื่น = ไฟล์ CSV')
        .replaceAll('Open other file = Hondata / HDS etc.', 'Open other file = CSV files')
        .replaceAll(' · L-Series · K-Series · L-Series Turbo', '')
        .replaceAll('Custom PID / Honda', 'Custom PID');
    bool honda(String x) => RegExp(r'Honda|HDS|VTEC|18DA').hasMatch(x);
    return [
      for (final (ic, t, lines) in secs)
        if (!t.contains('Honda') || t.contains('Custom PID'))
          (
            ic,
            fix(t),
            t.contains('Custom PID')
                ? [
                    langEn.value
                        ? 'MENU → Custom PID: set your own values like Torque (mode / PID / formula) · shows on every page and in logs'
                        : 'MENU → Custom PID: ตั้งค่าเองแบบ Torque (โหมด / PID / สูตร) · โชว์ได้ทุกหน้าและบันทึกลง log',
                  ]
                : [for (final l in lines.map(fix)) if (!honda(l)) l],
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    LangScope.watch(context);
    final a = Theme.of(context).colorScheme.primary;
    final secs0 = kDesktop ? (langEn.value ? _winEn : _win) : (langEn.value ? _secEn : _sec);
    final en = langEn.value;
    // ---- ทุกแอปแอนดรอยด์: การเชื่อมต่อ / เครื่องมือ / จับเวลา
    final common = <(IconData, String, List<String>)>[
      (
        Icons.bluetooth_connected,
        en ? 'Connection' : 'การเชื่อมต่อ',
        en
            ? [
                'MENU → Connection: choose Superlink / WiFi / ESP32 / USB / DEMO (sample values, no car needed)',
                'Status: top-left of the dashboard (colored dot) · Didi Launcher: green pill at the top-right',
                'Superlink firmware: MENU → Update / log → Update Superlink firmware (connect Superlink first)',
              ]
            : [
                'MENU → การเชื่อมต่อ: เลือก Superlink / WiFi / ESP32 / USB / DEMO (ค่าตัวอย่าง ไม่ต้องต่อรถ)',
                'สถานะ: มุมซ้ายบนหน้าปัด (จุดสี) · Didi Launcher: ป้ายสีเขียวมุมขวาบน',
                'เฟิร์มแวร์ Superlink: MENU → อัปเดต / log → อัปเดตเฟิร์มแวร์ Superlink (ต่อ Superlink ก่อน)',
              ],
      ),
      (
        Icons.timer_outlined,
        en ? (kPhone ? 'Record page: launch timing' : 'Record page: launch timing / GPS lap timer') : (kPhone ? 'หน้า Record: จับเวลาออกตัว' : 'หน้า Record: จับเวลาออกตัว / จับเวลารอบสนาม'),
        en
            ? [
                kPhone ? 'Launch timing: 0-100 km/h, 1/4 mile (GPS lap timing is in Didislivelog / Didi Launcher)' : 'Switch at the top: Launch (0-100 km/h, 1/4 mile) | GPS track (lap timing)',
                'Turn the Record page on: MENU → Dashboard → Pages shown · needs GPS permission',
                'Didi Launcher: the Lap button on the left bar opens the GPS lap timer directly',
              ]
            : [
                kPhone ? 'จับเวลาออกตัว 0-100 km/h, 1/4 ไมล์ (จับเวลารอบสนาม GPS อยู่ใน Didislivelog / Didi Launcher)' : 'สลับด้านบน: ออกตัว (0-100 km/h, 1/4 ไมล์) | สนาม GPS (จับเวลารอบ)',
                'เปิดหน้า Record: MENU → หน้าปัด → หน้าที่แสดง · ต้องอนุญาต GPS',
                'Didi Launcher: ปุ่ม Lap ที่แถบซ้าย = เปิดหน้าจับเวลารอบ (สนาม GPS) ทันที',
              ],
      ),
      (
        Icons.build_outlined,
        en ? 'Tools (MENU → Update / log)' : 'เครื่องมือ (MENU → อัปเดต / log)',
        [
          if (en) 'Engine codes (DTC): read codes with descriptions · clear codes = engine off, key ON (write the codes down first)'
          else 'โค้ดเครื่องยนต์ (DTC): อ่านโค้ด + คำอธิบาย · ลบโค้ด = ดับเครื่อง เปิดสวิตช์ ON ค้าง (จดโค้ดไว้ก่อน)',
          if ((kLivelog || kLauncher) && !kToyota)
            en
                ? 'Honda scan: reads Honda-only values (knock, injector ms, VTEC …) · red "Stop scan" button while scanning'
                : 'สแกนค่า Honda: อ่านค่าเฉพาะ Honda (knock, หัวฉีด ms, VTEC …) · ระหว่างสแกนมีปุ่มแดง "หยุดสแกน"',
          if (kLauncher) en ? 'ESP32 screen: send values / pictures to the CYD screen' : 'จอ ESP32: ส่งค่า / รูปให้จอ CYD',
          en ? 'Send log to PC: share the logs for help' : 'ส่ง log ไปคอม: ส่งไฟล์ log ให้ช่วยดู',
        ],
      ),
    ];
    // ---- Didi Launcher
    final launcher = <(IconData, String, List<String>)>[
      (
        Icons.home_outlined,
        en ? 'Didi Launcher: home screen' : 'Didi Launcher: หน้าหลัก',
        en
            ? [
                'Picture icon (top-right) = home settings: theme · background · DESIGN BY font · needle gauge · value icons · frame backgrounds',
                'Left bar: tap = open · long-press = change / move up-down / remove · + = add (up to 7 buttons)',
                'Gauge card: tap = full-screen dashboard · long-press = gauge style / gauge value / big number',
                'Value tiles: long-press = choose a value · add / remove (up to 6)',
                'Split screen button: dashboard beside another app',
                'Effects (picture icon → Gauge effects / Value tile effects): shift-light ring · needle sweep · needle glow trail · 10 s peak marker · red pulsing frame at redline · gear number · warning colors · 30 s sparkline · rolling digits · color band + WARM UP · min/max · tap a tile to flip to a big chart',
                'Boot logo / key-on sound play only when the car starts · if Android closes the home screen and reopens it, it goes straight to the home screen',
                'Android keeps asking "which app as home"? Tap the orange "Set as permanent home" chip at the top (shows only when not set) → confirm · on the system chooser always pick "Always"',
              ]
            : [
                'ไอคอนรูปภาพ (มุมขวาบน) = ตั้งค่าหน้าหลัก: ธีม · พื้นหลัง · ฟอนต์ DESIGN BY · เกจเข็ม · สัญลักษณ์ค่า · พื้นหลังในกรอบ',
                'แถบแอปซ้าย: แตะ = เปิด · กดค้าง = เปลี่ยน / เลื่อนขึ้น-ลง / เอาออก · + = เพิ่ม (สูงสุด 7 ปุ่ม)',
                'ช่องเกจ: แตะ = หน้าปัดเต็มจอ · กดค้าง = แบบเกจ / ค่าในเกจ / ตัวเลขใหญ่',
                'ช่องค่า: กดค้าง = เลือกค่า · เพิ่ม / ลบ (สูงสุด 6 ช่อง)',
                'ปุ่ม แบ่งจอ: หน้าปัดคู่กับแอปอื่น',
                'ลูกเล่น (ไอคอนรูปภาพ → ลูกเล่นเกจ / ลูกเล่นช่องค่า): ไฟเปลี่ยนเกียร์รอบวง · เข็มกวาด · หางเข็มเรืองแสง · ขีดค่าสูงสุดค้าง 10 วิ · ขอบเต้นแดงตอนชนเรดไลน์ · เลขเกียร์ · เตือนด้วยสี · กราฟจาง ๆ 30 วิ · ตัวเลขหมุน · แถบสี + WARM UP · ต่ำสุด/สูงสุด · แตะช่องพลิกเป็นกราฟใหญ่',
                'โลโก้ / เสียงบิดกุญแจ เล่นเฉพาะตอนสตาร์ทรถ · ถ้า Android ปิดหน้าหลักแล้วเปิดใหม่ = เข้าหน้าหลักทันที',
                'ระบบถาม "ใช้แอปไหนเป็นหน้าหลัก" บ่อย: แตะป้ายส้ม "ตั้งเป็นหน้าหลักถาวร" ด้านบน (ขึ้นเฉพาะตอนยังไม่ได้ตั้ง) → ยืนยัน · ถ้าเจอหน้าเลือกของระบบ ให้กด "ทุกครั้ง / Always" ไม่ใช่ "ครั้งเดียว"',
              ],
      ),
      (
        Icons.music_note_outlined,
        en ? 'Didi Launcher: music / map' : 'Didi Launcher: เพลง / แผนที่',
        en
            ? [
                'Music: tap ♪ Music on the apps card → app icon on the left = pick the music app · play / next / previous control that app even if it is not open',
                'Song name and Google Maps turns need "Notification access": tap the orange text once',
                'Map (Showcase big or small image card): long-press the image card → "Switch this card to a map" · + / − zoom · long-press = map style / app / back to GIF',
                'While navigating in Google Maps: green bar on the map = next turn · instruction · arrival time · tap = back to Google Maps',
              ]
            : [
                'เพลง: แตะ ♪ เพลง ที่ช่องแอปใช้ประจำ → ไอคอนซ้าย = เลือกแอปเพลง · ปุ่มเล่น / ถัดไป / ก่อนหน้า สั่งแอปนั้นตรง ๆ แม้ยังไม่ได้เปิด',
                'ชื่อเพลง และทางเลี้ยวจาก Google Maps ต้องเปิดสิทธิ์ "เข้าถึงการแจ้งเตือน": แตะข้อความสีส้มครั้งเดียว',
                'แผนที่ (Showcase ช่องรูปใหญ่หรือช่องเล็ก): กดค้างช่องภาพ → "สลับช่องนี้เป็นแผนที่" · + / − ซูม · กดค้าง = แบบแผนที่ / แอปที่เปิด / กลับเป็น GIF',
                'ระหว่างนำทางใน Google Maps: แถบเขียวบนแผนที่ = ทางเลี้ยวถัดไป · คำสั่ง · เวลาถึง · แตะ = กลับไปหน้า Google Maps',
              ],
      ),
      (
        Icons.photo_size_select_large_outlined,
        en ? 'Didi Launcher: image / GIF sizes' : 'Didi Launcher: ขนาดรูป / GIF แต่ละช่อง',
        en
            ? [
                'Showcase · big image card: 724×396 px (about 11:6)',
                'Showcase · small card (bottom left): 300×200 px (3:2)',
                'Other themes · music card in GIF mode: 440×296 px (3:2)',
                'Home background: 1280×720 px (blurred + dimmed)',
                'Frame backgrounds · Showcase: gauge 400×396 · apps/music card 408×200 px',
                'Frame backgrounds · other themes: dashboard 776×462 · music 440×296 · apps 440×150 px',
                'Images are cropped to fill (overflowing edges are cut) · keep the subject in the middle · bigger files are shrunk automatically',
                'GIF: up to ~180 frames and ~5 MB plays smoothest · longer GIFs skip frames evenly',
                'Add images: long-press the card → Add images (pick several) · random / change every 10 s – 5 min',
                'Pictures in value tiles: picture icon → Pictures in value tiles → Import a picture set (pick all files at once) → auto-assigned one per tile · long-press a tile → Tile picture to change · Change pose by state = pose for danger / caution / WARM UP · square images fit best (shown at the tile height, right side)',
              ]
            : [
                'Showcase · ช่องรูปใหญ่: 724×396 px (ประมาณ 11:6)',
                'Showcase · ช่องเล็กล่างซ้าย: 300×200 px (3:2)',
                'ธีมอื่น · ช่องเพลงตอนตั้งเป็นภาพ GIF: 440×296 px (3:2)',
                'พื้นหลังหน้าหลัก: 1280×720 px (เบลอ + หรี่ให้เอง)',
                'พื้นหลังในกรอบ · Showcase: เกจ 400×396 · ช่องแอป/เพลง 408×200 px',
                'พื้นหลังในกรอบ · ธีมอื่น: หน้าปัด 776×462 · เพลง 440×296 · แอปใช้ประจำ 440×150 px',
                'ภาพถูกครอปให้เต็มช่อง (ขอบที่เกินถูกตัด) · วางจุดสำคัญไว้ตรงกลาง · ไฟล์ใหญ่กว่านี้แอปย่อให้เอง',
                'GIF: ไม่เกินประมาณ 180 เฟรม และ 5 MB ลื่นที่สุด · ยาวกว่านี้แอปข้ามเฟรมเท่า ๆ กัน',
                'เพิ่มภาพ: กดค้างที่ช่อง → เพิ่มภาพ (เลือกหลายไฟล์ได้) · เล่นสุ่ม / เปลี่ยนทุก 10 วิ – 5 นาที',
                'รูปในช่องค่า: ไอคอนรูปภาพ → รูปในช่องค่า → นำเข้าชุดรูป (เลือกทุกไฟล์ทีเดียว) → แจกให้ช่องละท่าอัตโนมัติ · กดค้างช่อง → รูปในช่อง = เปลี่ยนทีละช่อง · เปลี่ยนท่าตามสถานะ = ท่าตอนอันตราย / ระวัง / WARM UP · รูปสี่เหลี่ยมจัตุรัสพอดีสุด (โชว์สูงเท่าช่อง ชิดขวา)',
              ],
      ),
    ];
    // หน้ารูปพื้นหลัง (หน้าปัดรูป) ไม่มีใน Didislivelog
    final picSec = (
      Icons.image_outlined,
      en ? 'Picture page (MENU → Dashboard → Background pictures)' : 'หน้ารูปพื้นหลัง (MENU → หน้าปัด → รูปพื้นหลัง)',
      en
          ? [
              'Full screen: 1280×720 px (16:9) · cropped to fill · still images or GIF',
              'Several pictures = change by RPM (auto split up to redline, or set the RPM per picture) · one picture on = always shown',
              'Long-press and drag to reorder · adjust numbers / text / color / font on this page',
            ]
          : [
              'เต็มจอ: 1280×720 px (16:9) · ครอปให้เต็มจอ · ภาพนิ่งหรือ GIF ก็ได้',
              'หลายรูป = เปลี่ยนตามรอบ (แบ่งเท่า ๆ กันถึง redline หรือตั้งรอบเองแต่ละรูป) · เปิดไว้รูปเดียว = แสดงตลอด',
              'กดค้างแล้วลาก = เรียงลำดับ · ปรับตัวเลข / ข้อความ / สี / ฟอนต์บนหน้านี้ได้',
            ],
    );
    final all0 = kDesktop
        ? secs0
        : [
            // Didislivelog ไม่มีเมนูโลโก้ → ตัดบรรทัดเรื่องโลโก้ออก · Didisdashboard (โทรศัพท์) ไม่มีจอแข่ง/จับเวลารอบ/จอ ESP32
            for (final (ic, ti, ls) in secs0)
              if (!(kPhone && ic == Icons.sports_score))
              kLivelog && ic == Icons.power_settings_new
                  ? (ic, en ? 'Auto start' : 'เปิดเอง', [for (final l in ls) if (!RegExp('โลโก้|logo|คลิป|clip').hasMatch(l)) l])
                  : (ic, ti, ls),
            if (!kLivelog) picSec,
            ...common,
          ];
    final secs = kLauncher
        ? [...launcher, ...all0]
        : kToyota
        ? [
            ..._noHonda(all0),
            (
              Icons.manage_search,
              langEn.value ? 'Toyota scan (magnifier icon)' : 'สแกนกล่อง Toyota (ไอคอนแว่นขยาย)',
              langEn.value
                  ? [
                      'Read-only · Superlink or J2534 · engine running or ignition ON',
                      'Find ECUs: asks 7E0–7E7 · shows VIN / calibration ID / ECU name and the standard values each ECU has · tap a value = Custom PID',
                      'Brand values (Mode 21 / 22): scan → Watch → rev / A/C / warm up → bytes that move (orange) = that value → tap the byte = Custom PID (name / formula / unit)',
                    ]
                  : [
                      'อ่านอย่างเดียว · ใช้กับ Superlink หรือสาย J2534 · ติดเครื่องหรือสวิตช์ ON',
                      'หากล่อง: ถาม 7E0–7E7 · โชว์ VIN / Calibration ID / ชื่อกล่อง และค่ามาตรฐานที่แต่ละกล่องมี · แตะค่า = ตั้งเป็น Custom PID',
                      'ค่าเฉพาะยี่ห้อ (Mode 21 / 22): สแกน → เฝ้าดู → เร่งเครื่อง / เปิดแอร์ / รอเครื่องร้อน → ไบต์ที่ขยับ (สีส้ม) = ค่านั้น → แตะไบต์ = ตั้งเป็น Custom PID (ชื่อ / สูตร / หน่วย)',
                    ],
            ),
          ]
        : all0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('คู่มือ', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final (ic, t, lines) in secs)
            Card(
              color: const Color(0xFF121212),
              child: ExpansionTile(
                leading: Icon(ic, color: a, size: 30),
                title: Text(t, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final l in lines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 8, right: 10),
                          child: Container(width: 6, height: 6, decoration: BoxDecoration(color: a, shape: BoxShape.circle)),
                        ),
                        Expanded(child: Text(l, style: const TextStyle(fontSize: 16, height: 1.4))),
                      ]),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
