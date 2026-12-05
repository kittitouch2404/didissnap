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
    ]),
    (Icons.show_chart, 'หน้ากราฟ', [
      'แตะชื่อค่า = เปลี่ยนค่า · + / − = จำนวนเส้น (1-6) · "30s" = ช่วงเวลา',
      '❚❚ หยุด = ค้างภาพไว้ดู',
      'เทียบไฟล์เก่า = เปิด CSV ที่บันทึกไว้ เป็นเส้นประจาง ๆ · แถบเลื่อนเลือกช่วง · "เลื่อนตาม" ให้เล่นไปพร้อมเวลาจริง',
    ]),
    (Icons.warning_amber_rounded, 'เตือน', [
      'ตั้งที่ MENU → ทริป/เตือน: น้ำร้อน / แบตต่ำ / รอบเปลี่ยนเกียร์ / เร็วเกิน / เปลี่ยนน้ำมันเครื่อง',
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
      'MENU → การเชื่อมต่อ → Custom PID: ใส่ header / คำสั่ง / สูตร แบบ Torque แล้วกด "บันทึก + ทดสอบ" ดูคำตอบดิบ',
      'สูตร: A B C D = ไบต์ข้อมูล · ใช้ + - * / ( ) ได้ · {A:7} = บิต',
      'โชว์ในช่องขวาหน้า GIF ได้ (CUSTOM 1-4) และส่งให้จอ CYD ด้วย',
    ]),
    (Icons.directions_car, 'รถหลายคัน / สำรอง', [
      'MENU → รถ/สำรอง: แต่ละคันจำค่าตั้งของตัวเอง · แตะ CAR ที่แถบบน = สลับคัน',
      'สำรองทั้งหมด = ไฟล์ .zip (ค่าตั้ง + รูป GIF + โลโก้ + เสียง) ใน Download/Didissnap',
      'ลงแอปใหม่ -> คืนค่าจากไฟล์สำรอง แล้วตั้งสิทธิ์ (แสดงทับแอปอื่น / แบต / GPS) ใหม่',
    ]),
    (Icons.power_settings_new, 'เปิดเอง / โลโก้ / เสียง', [
      'MENU → เปิดอัตโนมัติ: เปิด "จอรถตื่น / ติดเครื่อง" + อนุญาต "แสดงทับแอปอื่น" + ปิดประหยัดแบต',
      'ถ้าไม่เด้ง: ใช้เมนูของจอรถเอง "Auto start app / แอปเริ่มต้นเมื่อ ACC ON"',
      'โลโก้สุ่ม OYT + โลโก้ของฉัน + เสียงบิดกุญแจ: MENU → หน้าปัด → ตอนเปิดแอป',
    ]),
    (Icons.system_update, 'อัปเดต / ปัญหา', [
      'MENU → อัปเดตแอป: เช็ก / โหลด + ติดตั้งในแอป (ติดตั้งทับได้ ค่าตั้งไม่หาย)',
      'repo ส่วนตัว: ใส่ GitHub token (อ่านอย่างเดียว) ในหน้าอัปเดต',
      'เจอปัญหา: MENU → ส่ง log ปัญหา → บันทึกลง Download แล้วส่งไฟล์ให้ช่วยดู',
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
    ]),
    (Icons.show_chart, 'Graph page', [
      'Tap a value name = change it · + / − = number of lines (1-6) · "30s" = time span',
      '❚❚ Pause = freeze the graph',
      'Compare old file = open a saved CSV as faint dashed lines · slider picks the range · "Follow" plays it along in real time',
    ]),
    (Icons.warning_amber_rounded, 'Alerts', [
      'Set in MENU → Trip/Alerts: coolant hot / low battery / shift RPM / overspeed / oil change',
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
      'MENU → Connection → Custom PID: header / command / formula like Torque, then "Save + test" to see the raw reply',
      'Formula: A B C D = data bytes · + - * / ( ) allowed · {A:7} = bit',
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
      'Random OYT logo + my logo + key-on sound: MENU → Dashboard → On app start',
    ]),
    (Icons.system_update, 'Update / problems', [
      'MENU → Update app: check / download + install in the app (installs over, settings kept)',
      'Private repo: enter a read-only GitHub token on the update page',
      'Problem: MENU → Send problem log → Save to Download, then send the file',
      'Menu color: tap "Color" at the top-right of MENU · Language: tap LANG',
    ]),
  ];


  /// คู่มือโปรแกรมบนคอม (Windows)
  static const List<(IconData, String, List<String>)> _win = [
    (Icons.info_outline, 'Didislivelog OBD2 ทำอะไรได้บ้าง', [
      'โปรแกรมดูค่ารถ + บันทึก + วิเคราะห์ log สำหรับโน้ตบุ๊ก Windows 10/11 ใช้คู่กับ Superlink (ESP32 อ่าน OBD2 CAN / K-Line)',
      'ดูค่าสด: ตาราง OBD2 ทุก PID · กราฟสด · ตาราง Live data (RPM × MAP/TPS) · หน้า Live data แบบ HTS · แดชบอร์ดจูน',
      'ค่าเฉพาะ Honda ที่ OBD ทั่วไปไม่มี: Knock retard · หัวฉีด ms · Injector Duty · VTEC · VTC · AFM Volt และอีกหลายร้อยค่า (สแกนค่า Honda เลือกได้ 24 ค่า)',
      'บันทึกรอบวิ่ง: กดเอง หรืออัดอัตโนมัติ · แยกโฟลเดอร์ตามทะเบียน นับรอบที่ 1 2 3 เอง · เก็บข้อมูลรถ/ลูกค้าไว้กับรอบ',
      'วิเคราะห์ log: Time plot แบบ MegaLogViewer (Logger Layout ตั้งชื่อเองได้ · Smooth · เส้นเหลืองเลื่อนทีละ ms) · XY plot · ตารางน้ำมัน/ไฟ',
      'เปิดไฟล์ Hondata FlashPro / KManager / HDS-HTS (csv) ได้ · ไฟล์ที่เปิดเก็บไว้ในโปรแกรมถาวร',
      'แจ้งเตือนบนจอ: รอบ · Knock · AFR บาง · แบตต่ำ · Injector Duty · Injector PW · น้ำร้อน · IAT',
      'รายงานรอบวิ่ง 1 หน้า (ข้อสังเกต · ค่าสูงสุด · ช่วงคันเร่งสุด · กราฟ) พิมพ์ / บันทึก PDF ส่งลูกค้าได้',
      'อ่าน/ลบโค้ดเครื่องยนต์ (DTC) ภาษาไทย · อัปเดตโปรแกรมเองในตัว',
      'ดูอย่างเดียว — ไม่ได้เขียนหรือแก้ค่าในกล่อง ECU',
    ]),
    (Icons.flag_outlined, 'เริ่มงานจูน / ไดโน ทีละขั้น', [
      '1) ต่อ Superlink กับรถ + สาย USB เข้าโน้ตบุ๊ก → MENU → การเชื่อมต่อ → "Superlink · สาย USB" · มุมซ้ายบนขึ้นจุดเขียว = ต่อแล้ว',
      '2) กดปุ่มรถซ้ายสุดของแถบล่าง → ใส่รุ่น (เช่น Jazz GK) / ทะเบียน (เช่น ชธ 6666) / ลูกค้า / ของที่แต่ง → เริ่มงาน',
      '3) Honda: ไอคอนแว่นขยาย (สแกนค่า Honda) → สแกนรถ → "ใส่ชุดแนะนำ (จูน)" หรือติ๊กค่าที่อยากดู',
      '4) ปุ่มกระดิ่ง → ตั้งค่าเตือน / อัดอัตโนมัติ → เปิดอัดอัตโนมัติ + ตั้งเกณฑ์แจ้งเตือน',
      '5) วิ่ง / ลากรอบบนไดโน → โปรแกรมอัดเองเป็นรอบที่ 1 2 3 … · ดูหน้า 3 / 5 ว่าช่องไหนหนา/บาง',
      '6) จบรอบกด "ดูรายงาน" หรือเปิดหน้าดู log เทียบรอบ · แก้ตารางในโปรแกรมจูนของกล่อง แล้ววิ่งรอบถัดไป',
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
      'หา CAN ก่อน ไม่เจอค่อยหา K-Line เอง · ใช้ได้ทุกหน้า: หน้าปัด กราฟ ตาราง บันทึก MegaLog Custom PID อ่าน/ลบโค้ด',
      'รถ Honda CAN: หน้าสแกนค่า Honda ใช้ได้เหมือน Superlink (อ่านก้อนข้อมูลของกล่องเครื่องตรงจากสาย)',
      'อ่านอย่างเดียว ไม่มีคำสั่งแฟลชกล่อง · ปิด EcuFlash / RomRaider ก่อน (ใช้สายพร้อมกันไม่ได้)',
      'สาย J2534 ยี่ห้ออื่นที่ลงไดรเวอร์ไว้ก็เลือกได้ในหน้าการเชื่อมต่อ',
    ]),
    (Icons.keyboard_outlined, 'แถบปุ่มล่าง / คีย์ลัด', [
      'ปุ่มรถ (ซ้ายสุด) = ข้อมูลรถ / เริ่มงาน · โชว์ "รุ่น · ทะเบียน · รอบถัดไป"',
      'Prev / Next = เปลี่ยนหน้า (หรือ ← → / Page Up-Down / ลากเมาส์)',
      'REC (หรือกด R) = เริ่ม/หยุดบันทึก · "REC (AUTO)" = เปิดอัดอัตโนมัติอยู่',
      'PEAK Hi/Lo (หรือกด P) = โชว์ค่าสูงสุด/ต่ำสุด · คลิกขวาหรือกดค้างที่ปุ่ม = ล้างค่า',
      'ไอคอนท้ายแถบ: ดู log · MegaLog · XY plot · ตารางน้ำมัน/ไฟ · แว่นขยาย (สแกนค่า Honda) · จานสี (ธีม) · กระดิ่ง (อัดอัตโนมัติ / แจ้งเตือน) · เต็มจอ',
      'F11 = เต็มจอ / หน้าต่าง · Esc = ออกจากเต็มจอ · ปุ่ม MENU ขวาสุดของแถบล่าง = เมนูตั้งค่า',
    ]),
    (Icons.table_rows_outlined, 'หน้า 1 — ตารางค่า OBD2', [
      'แสดงทุก PID ที่รถรองรับ · ค่าที่ Superlink อ่านอยู่แล้ว (รอบ ความเร็ว น้ำ IAT MAP TPS LOAD MAF องศาไฟ แบต) อัปเดตไวทันที',
      'PID ที่เหลือวนถามต่อเนื่อง (ยิ่งรถรองรับเยอะยิ่งวนนาน)',
    ]),
    (Icons.show_chart, 'หน้า 2 — กราฟสด', [
      'คลิกชื่อค่า = เปลี่ยนค่า · + / − = จำนวนเส้น (1-6) · "30s" = ช่วงเวลา · ❚❚ = หยุดภาพ',
      'เทียบไฟล์เก่า = เปิดรอบที่บันทึกไว้เป็นเส้นประทับกราฟสด',
      'ไดโน (แรงม้า) = คิดแรงม้า/แรงบิดจากความเร่ง (ค่าประมาณ ตั้งน้ำหนักรถก่อน)',
    ]),
    (Icons.table_chart_outlined, 'หน้า 3 — ตาราง Live data', [
      'เก็บค่าจากรถสด ๆ ลงตาราง RPM × MAP หรือ RPM × TPS (เก็บตลอด แม้อยู่หน้าอื่น)',
      'ค่าในช่อง: Ignition timing / AFR / AFR − เป้า / Custom PID (เช่น VTC, Knock)',
      'กดอัดเอง หรืออัดอัตโนมัติเมื่อ รอบ ≥ 3000 และ (คันเร่ง ≥ 95% หรือ MAP ≥ 95 kPa) — ปรับได้',
      'AFR − เป้า: แถว "เป้า AFR" กดแก้ทีละคอลัมน์ · ฟ้า = หนากว่าเป้า · เขียว = ตรง (±0.3) · ส้ม/แดง = บาง',
      'กรอบขาว = ตำแหน่งเครื่องตอนนี้ · ชี้ช่อง = เฉลี่ย/ต่ำสุด/สูงสุด/จำนวนจุด · Export CSV ไป Downloads · ล้างตาราง',
    ]),
    (Icons.dashboard_outlined, 'หน้า 4 — Live data (แบบ HTS)', [
      'พับได้ 3 ส่วน: แถบเลือกค่าซ้าย (‹) · ตาราง Min / Avg / Max ขวา (›) · กราฟล่างสุด (˅) — คลิกแถบแคบเพื่อเปิด · จำไว้ให้ครั้งหน้า',
      'รายการซ้าย: ติ๊ก Pin = ช่องตัวเลขใหญ่ · ✓ = ตาราง Value / Min / Avg / Max · กราฟ = เส้นในกราฟ',
      'ตัวเลขเริ่มต้นสีขาว · คลิกขวาที่ช่อง/จุดสี = เลือกสีเอง · ปุ่มจานสี = คืนเป็นสีขาวทั้งหมด',
      'รีเซ็ต Min / Max = เริ่มนับค่าต่ำสุด/สูงสุดใหม่',
      'สไตล์ช่องแบบใหม่ (ปุ่มจานสี → ใช้สไตล์ช่องแบบใหม่ · ปิดได้): คลิกขวาที่ช่อง = เลือกแบบ A เรียบ · B มินิกราฟ · C แถบระดับ · D สีพื้นตามเกณฑ์ · E แถบโซนสี · F แถบ LED · ตั้งเกณฑ์สี ฟ้า/เหลือง/แดง ต่อค่า · ขนาด/ฟอนต์ตัวเลขเลือกในปุ่มจานสี · เปิด/ปิดได้ที่ปุ่มกระดิ่งด้วย · ใช้กับหน้า 5 (ค่าตัวใหญ่ด้านล่าง) และ MegaLog (มาตรวัดด้านล่าง) ด้วย',
      'กราฟ: ⏸ หยุด · ลากซ้าย-ขวา = เลื่อนย้อนดู (สูงสุด 10 นาที) · ลูกกลิ้ง/ปุ่มแว่น = ซูม · คลิก = ปักเส้นเหลือง',
      'ปักเส้นเหลืองแล้ว ← → = เลื่อนเส้นทีละจุด (Shift = 10 จุด) กราฟอยู่นิ่ง · ▶ = กลับไปดูสด',
      'ปุ่มปรับ (⚙ เส้น) = Smooth/Filter (ปิด · เบา · กลาง · มาก) · ความหนาเส้นกราฟ · ความหนาเส้นเหลือง',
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
      'ชื่อไฟล์: ทะเบียน_runN_วันที่_เวลา(_หมายเหตุ).csv ในโฟลเดอร์ทะเบียน · ข้อมูลรถ/ลูกค้าเก็บไฟล์ .json คู่กัน',
      'อัดอัตโนมัติ (ปุ่มกระดิ่ง): เริ่มเมื่อ รอบ ≥ X และ (คันเร่ง ≥ Y หรือ MAP ≥ Z) · หยุดเมื่อคันเร่ง < ค่าที่ตั้ง นานตามวินาทีที่ตั้ง · บันทึกเองไม่ต้องกด',
      'ไฟล์อยู่ที่ Documents\\logs (เปิดด้วย Excel ได้) · MENU → บันทึก CSV = ตั้งความถี่ / ลบไฟล์เก่า · Demo ไม่บันทึก',
    ]),
    (Icons.notifications_active_outlined, 'แจ้งเตือนบนจอ (ปุ่มกระดิ่ง)', [
      'เด้งเป็นการ์ดมุมขวาล่าง (แบบแจ้งเตือน Windows) ซ้อนกันได้หลายข้อ + เสียง · ยังเกิดอยู่ = ค้างไว้ · พ้นแล้ว 10 วิ หายเอง · กด ✕ ปิดได้',
      'ปุ่มกระดิ่ง: ตัวเลขแดง = จำนวนแจ้งเตือนที่ยังไม่ได้ดู · คลิก = รายการย้อนหลังพร้อมเวลา · ล้าง · ตั้งค่าเตือน / อัดอัตโนมัติ',
      'รอบเครื่อง ≥ · Knock retard ≥ · AFR บาง ≥ (ตอนคันเร่งสุด) · แบตต่ำกว่า · Injector Duty ≥ · Injector PW ≥ · Water temp ≥ · IAT ≥',
      'แต่ละข้อเลือก "ปิด" ได้ · Knock / Injector Duty / PW ต้องมี Custom PID ชื่อ KNOCK RTD / INJ DUTY / INJ MS (จากส่วน Honda) — หรือค่าเดียวกันที่เลือกในหน้าสแกนค่า Honda',
    ]),
    (Icons.timeline, 'ดู log (Time plot แบบ MegaLogViewer)', [
      'ไฟล์ทางซ้ายแยกโฟลเดอร์ตามทะเบียน · "ไม่ระบุรถ" · "ไฟล์นำเข้า" · ปุ่ม เปิดไฟล์อื่น = Hondata / HDS ฯลฯ (คัดลอกเก็บในโปรแกรม)',
      'Logger Layout: เลือกชุดแถบกราฟ (Default · Tuning · L-Series · K-Series · L-Series Turbo) หรือกดปุ่มแก้ = จัดแถบเอง (Graph 1, 2, 3 … ใส่หลายค่าต่อแถบ เรียงลำดับ ลบ) แล้วตั้งชื่อบันทึกไว้',
      'แต่ละแถบ: ซ้าย = ชื่อ + ค่าตรงเส้นเหลือง (เรียงทีละค่า) · ขวา = ▼ ต่ำสุด ▲ สูงสุด ⌀ เฉลี่ย ในช่วงที่เห็น · + สีเหลือง = จุดตัดเส้น',
      'ติ๊กชื่อค่าด้านบน = เพิ่ม/เอาออก (เพิ่มเป็นแถบใหม่) · คลิกขวาที่ชื่อ = เปลี่ยนสีเส้น',
      'ปุ่มปรับ (⚙) = Smooth/Filter ให้เส้นไม่ยึกยัก · ความหนาเส้น · ความหนาเส้นเหลือง',
      'เมาส์: ชี้ = ดูค่า · คลิก = ปักเส้นเหลือง · ลูกกลิ้ง = ซูม · ลาก = เลื่อน · Navigator ล่าง = กระโดดไปช่วงนั้น',
      'คีย์บอร์ด: ← → = เลื่อนเส้นเหลือง กราฟนิ่ง (ก้าวละ 1 แถว หรือ 5-1000 ms ตั้งที่มุมขวาบน · Shift = ×10) · Ctrl + ← → = เลื่อนกราฟ · ↑ ↓ = ซูม · Home = ทั้งไฟล์',
      'Parameter List ด้านขวา = ทุกค่า ณ เวลาเส้นเหลือง (ละเอียดถึง ms) · ปุ่ม รายงาน = สรุปรอบนี้ 1 หน้า',
    ]),
    (Icons.manage_search, 'สแกนค่า Honda (ไอคอนแว่นขยาย แถบด้านบน)', [
      'ใช้กับ Honda ที่เป็น CAN (GE · GK · FC · FK · City · CR-V ฯลฯ) ต่อผ่าน Superlink · Jazz GD (K-Line) ใช้ไม่ได้ · อ่านอย่างเดียว ไม่เขียนลงกล่อง',
      'เครื่องติด → กด "สแกนรถ" (หากล่องเครื่องเองอัตโนมัติ 18DA10F1 MT / 11 AT / 0E CVT · ไม่กี่วินาที) → ทางซ้ายบอกว่ากล่องตอบก้อนไหนบ้าง · ทางขวา = ทุกค่าที่อ่านได้ + ค่าตอนนี้',
      'ติ๊กค่าที่อยากดู (สูงสุด 24) หรือกด "ใส่ชุดแนะนำ (จูน)" = รอบ MAP คันเร่ง องศาไฟ หัวฉีด Duty น้ำ อากาศ แบต MAF AFR Trim VTEC VTC Knock',
      'ค่าที่เลือก = ช่อง HONDA 1-24 ใช้ได้ทุกหน้า: Live data · กราฟ · ตาราง · แดชบอร์ดจูน · บันทึก log (คอลัมน์ H.xxxx) · MegaLog',
      '1 ก้อน (เช่น 2610) = หลายสิบค่าในคำถามเดียว · Superlink ถามวนเฉพาะก้อนที่มีค่าถูกเลือก · "ถามก้อนทุก" 100 ms แนะนำ (ถี่กว่า = ค่า Honda ไวขึ้น ค่า OBD หลักช้าลงนิดหน่อย)',
      'ชื่อซ้ำกันหลายตัว (เช่น ICMD / ICMD_QIDL) = รุ่นต่างกันใช้คนละแบบ ดูตัวที่ค่าสมเหตุสมผล · ต้องอัปเดตเฟิร์มแวร์ Superlink 2026.12.04a ขึ้นไป · โหมด DEMO มีค่าจำลองให้ลอง',
    ]),
    (Icons.palette_outlined, 'หน้าตาโปรแกรม (MENU → อัปเดต / log → หน้าตาโปรแกรม (ขั้นสูง))', [
      'ค่าเริ่มต้น: Didislivelog — ดำคาร์บอน หัวข้อ/ปุ่มส้ม ตัวเลขขาว ฟอนต์ Kanit · สีในตารางแบบเดิม (ไม่ต้องตั้งอะไร)',
      'ธีมอื่นให้เลือก: Classic (เดิม) · Carbon (ตัวเลข monospace) · HTS Blue · Racing Red · กลางแดด (ตัวใหญ่ ขอบชัด อ่านง่ายตอนแดดสะท้อน) · Light (พื้นขาว)',
      'ตัวหนังสือ: ฟอนต์ ปกติ / Kanit / Prompt / Sarabun · ตัวเลขตามธีม / ปกติ / Monospace · ขนาดทั้งโปรแกรม 80–140 %',
      'หัวข้อแผง: เต็มแถบ หรือ เส้นใต้ · เลือกสีหัวข้อ · พื้นหลัง · พื้นแผง · สีเน้น · สีตัวหนังสือ ทับธีมได้ (กด "ตามธีม" = กลับ)',
      'สีในตาราง Live data / ตารางน้ำมัน-ไฟ / XY: ฟ้า-เขียว-เหลือง-แดง · น้ำเงิน-ขาว-แดง · เขียว-เหลือง-แดง · สีเดียวไล่เข้ม (ตาราง AFR − เป้า ใช้สีตามความหมายเสมอ)',
      'คืนค่าเริ่มต้น = ล้างที่ปรับย่อยทั้งหมด (ธีมที่เลือกยังอยู่) · มีผลกับโปรแกรมบนคอมเท่านั้น',
    ]),
    (Icons.stacked_line_chart, 'MegaLog (หน้าตาแบบ MegaLogViewer HD)', [
      'เปิดจากไอคอนกราฟซ้อน ท้ายแถบด้านบน (ข้างปุ่มดู log) · ใช้ไฟล์ชุดเดียวกับหน้าดู log',
      'แท็บด้านบน = Logger Layout (Default · Tuning · L-Series · K-Series · L-Series Turbo · ที่ตั้งชื่อเอง) กดสลับได้ทันที · ปุ่มแก้ = จัดแล้วตั้งชื่อบันทึก · ถังขยะ = ลบ Layout ของเรา',
      'แถบซ้ายสลับ "ไฟล์" / "Quick Views" · เปิดไฟล์แล้วจะเด้งไป Quick Views เอง',
      'Quick Views: Graph 1, 2, 3 … แต่ละ Graph ซ้อนได้หลายค่า · กดชื่อ = เปลี่ยนเป็นค่าอื่น · ช่องสี = เปลี่ยนสีเส้น · ✕ = เอาออก · + เพิ่มค่าในกราฟนี้ · ⋯ = ย้ายขึ้น/ลง/ลบกราฟ · + เพิ่ม Graph',
      'ในกราฟ: ซ้ายบน Max = / ซ้ายล่าง Min = (ในช่วงที่เห็น สีตามเส้น) · ขวาบน = ค่าตรงเส้นเหลือง + ชื่อ (NaN = ไม่มีค่า)',
      'แถบสถานะ: Record ที่ / ทั้งหมด · Zoom · เวลา · |◀ ต้นไฟล์ · ▶ เล่น / ⏸ หยุด (Space) · ▶| ท้ายไฟล์ · Play speed 10–800 % · ซูมเข้า / ออก / ทั้งไฟล์',
      'เล่น = เส้นเหลืองวิ่งตามเวลาจริงของ log กราฟเลื่อนตามเมื่อถึงขอบ · ใช้ดูย้อนเหมือนวิดีโอ',
      'ด้านล่าง = มาตรวัดทุกค่าในไฟล์ (ชื่อ: ค่า ณ เส้นเหลือง) เข็มเทียบช่วงต่ำสุด-สูงสุดของไฟล์ · สีตัวหนังสือ = ค่าที่อยู่ในกราฟ · คลิกขวา = เปลี่ยนสี',
      'เปิดสไตล์ช่องแบบใหม่ (A–F) = มาตรวัดด้านล่างเปลี่ยนเป็นช่องแบบใหม่ · คลิกขวา = เลือกแบบ / เกณฑ์สี / สี',
      'เมาส์ คีย์บอร์ด Smooth ความหนาเส้น รายงาน ก้าว ms ใช้เหมือนหน้าดู log ทุกอย่าง (← → เส้นเหลือง · Ctrl + ← → เลื่อน · ↑ ↓ ซูม · Home ทั้งไฟล์)',
    ]),
    (Icons.scatter_plot_outlined, 'XY plot', [
      'แต่ละแถวใน log เป็น 1 จุด · เลือกแกน X / แกน Y / สีจุด เองได้ทุกค่า',
      'ชุดสำเร็จ: RPM × AFR สี MAP · MAP × องศาไฟ สี knock · RPM × หัวฉีด% สี MAP',
      'หลายไฟล์ = รูปจุดต่างกัน (● ■ ▲ ◆ ✚ ✖) · ตัวกรอง: คันเร่ง / รอบ / Fuel Status',
      'ลากกรอบ = ซูม · ดับเบิลคลิก = กลับ · ชี้จุด = ดูค่าทั้งแถวและเวลาในไฟล์ · ไฟล์แยกโฟลเดอร์ตามทะเบียน',
    ]),
    (Icons.grid_on, 'ตารางน้ำมัน / ไฟ (จาก log)', [
      'เอารอบวิ่งที่บันทึกไว้มาเรียงเป็นตาราง รอบเครื่อง × MAP (หรือ LOAD / TPS)',
      'แต่ละช่อง = ค่าเฉลี่ยจริง: AFR / องศาไฟ / Knock retard / AFR − เป้า / หัวฉีด % / ms / Fuel trim / Lambda',
      'เลือกหลายไฟล์ได้ (รวมข้อมูล) · "ขั้นต่ำ" = ช่องที่มีจุดน้อยกว่านี้ไม่โชว์ · "ตัดช่วงถอนคันเร่ง" · กรอง Fuel Status',
      'ส่งออก CSV ไป Downloads · ดูอย่างเดียว ใช้หาช่องที่หนา/บาง/ถูกดึงไฟ แล้วไปแก้ในโปรแกรมจูนของกล่อง',
    ]),
    (Icons.description_outlined, 'รายงานรอบวิ่ง', [
      'บันทึกรอบแล้วกด "ดูรายงาน" หรือปุ่ม รายงาน ในหน้าดู log → เปิดในเบราว์เซอร์',
      'หัวรายงาน: รุ่น · ทะเบียน · รอบที่ · ลูกค้า · ของที่แต่ง · วันเวลา · ความยาว',
      'ข้อสังเกตอัตโนมัติ: AFR บาง/หนาช่วงคันเร่งสุด · Knock · หัวฉีดเกิน 85% · น้ำร้อน · IAT สูง',
      'ตารางต่ำสุด/เฉลี่ย/สูงสุด ทั้งรอบ + เฉพาะช่วงคันเร่งสุด · กราฟรอบ/AFR/MAP/องศาไฟ/Knock · AFR ตามรอบ',
      'ปุ่ม "พิมพ์ / บันทึก PDF" ในหน้ารายงาน',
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
      'AFR stoich (เบนซิน 14.7 / E20 13.8 / E85 9.8) ตั้งที่ MENU → หน้าปัด',
    ]),
    (Icons.directions_car, 'รถหลายคัน / สำรอง', [
      'MENU → รถ/สำรอง: แต่ละคันจำค่าตั้งของตัวเอง · คลิก CAR ที่แถบบน = สลับคัน',
      'สำรองทั้งหมด = ไฟล์ .zip ไปไว้ในโฟลเดอร์ Downloads',
    ]),
    (Icons.system_update, 'อัปเดต / ปัญหา', [
      'MENU → อัปเดต / log → เช็ก → โหลด: ติดตั้งตัวใหม่ให้เองแล้วเปิดใหม่ · เวอร์ชันชื่อ Win 1.1.x',
      'แตก zip ไว้ใน Program Files จะอัปเดตเองไม่ได้ → ใช้ตัวติดตั้ง หรือวางไว้ Desktop / D:\\',
      'อัปเดตเฟิร์มแวร์ Superlink: MENU → อัปเดต / log → เฟิร์มแวร์ Superlink → อัปเดตจาก GitHub (ต่อสาย USB หรือ Bluetooth อยู่)',
      'มีปัญหา: MENU → อัปเดต / log → ส่ง log ปัญหา (ไฟล์ไปอยู่ใน Downloads)',
      'สีเมนู: คลิก "สี" มุมขวาบนของ MENU · ภาษา: คลิก "ภาษา"',
    ]),
  ];

  static const List<(IconData, String, List<String>)> _winEn = [
    (Icons.info_outline, 'What Didislivelog OBD2 can do', [
      'Live data + logging + log analysis for Windows 10/11 laptops, used with Superlink (ESP32 reading OBD2 CAN / K-Line)',
      'Live views: every OBD2 PID · live graph · live data table (RPM × MAP/TPS) · HTS-style Live data page · tuning dashboard',
      'Honda-only values standard OBD lacks: knock retard · injector ms · injector duty · VTEC · VTC · AFM volt and hundreds more (Honda scan, pick up to 24)',
      'Run logging: manual or automatic · folders per plate, runs numbered 1 2 3 · car/customer info stored with each run',
      'Log analysis: MegaLogViewer-style time plot (named Logger Layouts · smooth · cursor steps in ms) · XY plot · fuel/ignition table',
      'Opens Hondata FlashPro / KManager / HDS-HTS csv files · opened files are kept inside the program',
      'On-screen alerts: RPM · knock · lean AFR · low battery · injector duty · injector PW · coolant · IAT',
      'One-page run report (notes · peaks · WOT section · charts) to print / save as PDF for customers',
      'Read/clear engine codes (DTC) · built-in self update',
      'Read-only — never writes to the ECU',
    ]),
    (Icons.flag_outlined, 'Tuning / dyno day step by step', [
      '1) Connect Superlink to the car + USB to the laptop → MENU → Connection → "Superlink · USB" · green dot top-left = connected',
      '2) Car button at the left of the bottom bar → model (e.g. Jazz GK) / plate / customer / mods → Start',
      '3) Honda: magnifier icon (Honda scan) → Scan car → "Add tuning preset" or tick the values you want',
      '4) Bell button → turn on auto record + set alert thresholds',
      '5) Drive / pull on the dyno → runs are recorded as run 1 2 3 … · watch pages 3 / 5 for rich/lean cells',
      '6) After a run press "View report" or open the log viewer · fix the map in your ECU software, then the next run',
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
      'Tries CAN first, then K-Line (KWP / ISO9141, incl. 5-baud for Jazz GD) · works on every page: dashboards, graphs, tables, logging, MegaLog, Custom PID, read/clear codes',
      'Honda CAN cars: the Honda scan page works the same as with Superlink (reads ECU blocks straight through the cable)',
      'Read-only, no ECU flashing · close EcuFlash / RomRaider first (only one program can use the cable)',
      'Other J2534 cables with an installed driver can be picked on the Connection page',
    ]),
    (Icons.keyboard_outlined, 'Bottom bar / shortcuts', [
      'Car button (far left) = car info / start job · shows "model · plate · next run"',
      'Prev / Next = change page (or ← → / Page Up-Down / drag)',
      'REC (or R) = start/stop logging · "REC (AUTO)" = auto record on',
      'PEAK Hi/Lo (or P) = peaks · right-click / long-press = reset',
      'Icons at the end: log viewer · MegaLog · XY plot · fuel/ignition table · magnifier (Honda scan) · palette (theme) · bell (auto record / alerts) · full screen',
      'F11 = full screen / window · Esc = leave full screen · MENU button at the right end of the bottom bar = settings menu',
    ]),
    (Icons.table_rows_outlined, 'Page 1 — OBD2 table', [
      'Every PID the car supports · values Superlink already streams (RPM, speed, coolant, IAT, MAP, TPS, load, MAF, timing, battery) update instantly',
      'Other PIDs are polled in a loop (more PIDs = longer loop)',
    ]),
    (Icons.show_chart, 'Page 2 — live graph', [
      'Click a name = change value · + / − = number of lines (1-6) · "30s" = span · ❚❚ = freeze',
      'Compare old file = overlay a logged run as dashed lines',
      'Dyno (HP) = power/torque from acceleration (estimate, set vehicle weight first)',
    ]),
    (Icons.table_chart_outlined, 'Page 3 — live data table', [
      'Collects live values into RPM × MAP or RPM × TPS (keeps collecting on other pages)',
      'Cell value: ignition timing / AFR / AFR − target / Custom PID (e.g. VTC, knock)',
      'Record manually, or auto when RPM ≥ 3000 and (TPS ≥ 95% or MAP ≥ 95 kPa) — adjustable',
      'AFR − target: edit the "target AFR" row per column · blue = richer · green = on target (±0.3) · orange/red = leaner',
      'White frame = where the engine is now · hover = avg/min/max/count · Export CSV to Downloads · clear',
    ]),
    (Icons.dashboard_outlined, 'Page 4 — Live data (HTS style)', [
      'Three parts fold away: parameter list on the left (‹) · Min / Avg / Max table on the right (›) · graph at the bottom (˅) — click the thin bar to open · remembered',
      'Left list: Pin = big number tile · ✓ = Value / Min / Avg / Max table · Graph = line in the graph',
      'Numbers start white · right-click a tile/dot = pick a color · palette button = back to all white',
      'Reset Min / Max = start min/max again',
      'New tile styles (palette button → use new tile styles · can turn off): right-click a tile = style A plain · B sparkline · C level bar · D color by threshold · E zone bar · F LED bar · set blue/yellow/red thresholds per value · number size/font in the palette button · also on/off in the bell settings · applies to page 5 (big values at the bottom) and MegaLog (bottom gauges) too',
      'Graph: ⏸ pause · drag = scroll back (up to 10 min) · wheel/zoom buttons = zoom · click = pin the yellow cursor',
      'With the cursor pinned ← → = step it (Shift = 10 points), graph stays still · ▶ = back to live',
      'Tune button = smooth/filter (off · light · medium · heavy) · line thickness · cursor thickness',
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
      'File name: plate_runN_date_time(_note).csv in the plate folder · car/customer info in a matching .json',
      'Auto record (bell): starts at RPM ≥ X and (TPS ≥ Y or MAP ≥ Z) · stops when TPS < set value for set seconds · saved automatically',
      'Files live in Documents\\logs (open with Excel) · MENU → CSV log = rate / delete old files · Demo is not logged',
    ]),
    (Icons.notifications_active_outlined, 'On-screen alerts (bell)', [
      'Pops up as cards at the bottom right (like Windows notifications), stacked + sound · stays while active · disappears 10 s after · ✕ to close',
      'Bell button: red number = unread alerts · click = history with times · clear · alert / auto record settings',
      'RPM ≥ · knock retard ≥ · lean AFR ≥ (at WOT) · battery below · injector duty ≥ · injector PW ≥ · water temp ≥ · IAT ≥',
      'Each can be "off" · knock / injector duty / PW need Custom PIDs named KNOCK RTD / INJ DUTY / INJ MS (from the Honda section) — or the same values picked in Honda scan',
    ]),
    (Icons.timeline, 'Log viewer (MegaLogViewer style)', [
      'Files on the left grouped by plate · "no car" · "imported" · Open other file = Hondata / HDS etc. (copied into the program)',
      'Logger Layout: pick a set of graphs (Default · Tuning · L-Series · K-Series · L-Series Turbo) or press edit = arrange your own (Graph 1, 2, 3 … several values each, reorder, delete) and save it with a name',
      'Each graph: left = name + value at the cursor (one per line) · right = ▼ min ▲ max ⌀ avg of the visible range · yellow + = crossing point',
      'Tick names at the top = add/remove (added as a new graph) · right-click a name = line color',
      'Tune button = smooth/filter so lines are not jumpy · line thickness · cursor thickness',
      'Mouse: hover = values · click = pin cursor · wheel = zoom · drag = pan · navigator at the bottom = jump',
      'Keyboard: ← → = move the cursor, graph still (step 1 row or 5-1000 ms, top right · Shift = ×10) · Ctrl + ← → = pan · ↑ ↓ = zoom · Home = whole file',
      'Parameter list on the right = every value at the cursor (ms resolution) · Report button = one-page summary of this run',
    ]),
    (Icons.manage_search, 'Honda scan (magnifier icon in the top bar)', [
      'For CAN Hondas (GE · GK · FC · FK · City · CR-V etc.) through Superlink · Jazz GD (K-Line) is not supported · read-only, nothing is written to the ECU',
      'Engine running → "Scan car" (finds the engine ECU automatically: 18DA10F1 MT / 11 AT / 0E CVT · a few seconds) → left: which blocks the ECU answers · right: every readable value + its current value',
      'Tick the values you want (up to 24) or "Add tuning preset" = RPM, MAP, throttle, timing, injector, duty, ECT, IAT, battery, MAF, AFR, trims, VTEC, VTC, knock',
      'Chosen values = HONDA 1-24 slots usable on every page: Live data · graphs · tables · tuning dashboard · logging (H.xxxx columns) · MegaLog',
      'One block (e.g. 2610) = dozens of values in one request · Superlink only polls blocks with chosen values · "Ask a block every" 100 ms recommended',
      'Duplicate names (e.g. ICMD / ICMD_QIDL) = different models use different ones, pick the one that looks right · needs Superlink firmware 2026.12.04a or newer · DEMO has simulated values',
    ]),
    (Icons.palette_outlined, 'Appearance (MENU → Update / log → Appearance (advanced))', [
      'Default: Didislivelog — carbon black, orange headers/buttons, white numbers, Kanit font · original table colors (nothing to set)',
      'Other themes: Classic (original) · Carbon (monospace numbers) · HTS Blue · Racing Red · Sunlight (bigger text, strong borders) · Light (white background)',
      'Text: font Normal / Kanit / Prompt / Sarabun · numbers by theme / normal / monospace · overall size 80–140 %',
      'Panel headers: full bar or underline · header color · background · panel · accent · text color can override the theme ("Theme default" = back)',
      'Table colors for Live data / fuel-ignition table / XY: blue-green-yellow-red · blue-white-red · green-yellow-red · single color ramp (AFR − target always keeps its meaning colors)',
      'Reset clears all fine-tuning (the chosen theme stays) · applies to the PC program only',
    ]),
    (Icons.stacked_line_chart, 'MegaLog (MegaLogViewer HD style)', [
      'Open it with the stacked-graph icon at the end of the top bar (next to the log viewer) · uses the same files as the log viewer',
      'Tabs at the top = Logger Layouts (Default · Tuning · L-Series · K-Series · L-Series Turbo · your own) switch instantly · edit button = arrange and save with a name · bin = delete your layout',
      'Left panel switches "Files" / "Quick Views" · opening a file jumps to Quick Views',
      'Quick Views: Graph 1, 2, 3 … each graph can stack several values · click a name = change it · color box = line color · ✕ = remove · + add value to this graph · ⋯ = move up/down/delete graph · + add Graph',
      'In each graph: top left Max = / bottom left Min = (visible range, line color) · top right = value at the cursor + name (NaN = no value)',
      'Status bar: record no. / total · zoom · time · |◀ start · ▶ play / ⏸ pause (Space) · ▶| end · play speed 10–800 % · zoom in / out / whole file',
      'Play = the cursor runs in real log time and the graph follows at the edge · replay a run like a video',
      'Bottom = a gauge for every value in the file (name: value at the cursor), needle against the file min-max · text color = values in the graphs · right-click = color',
      'With new tile styles (A–F) on, the bottom gauges become the new tiles · right-click = style / thresholds / color',
      'Mouse, keyboard, smooth, line thickness, report and ms steps work exactly like the log viewer (← → cursor · Ctrl + ← → pan · ↑ ↓ zoom · Home whole file)',
    ]),
    (Icons.scatter_plot_outlined, 'XY plot', [
      'Each log row is one point · pick X / Y / color from any value',
      'Presets: RPM × AFR color MAP · MAP × timing color knock · RPM × injector% color MAP',
      'Several files = different shapes (● ■ ▲ ◆ ✚ ✖) · filters: throttle / RPM / fuel status',
      'Drag a box = zoom · double-click = reset · hover = whole row + time · files grouped by plate',
    ]),
    (Icons.grid_on, 'Fuel / ignition table (from logs)', [
      'Turns logged runs into an RPM × MAP (or LOAD / TPS) table',
      'Cell = real average: AFR / timing / knock retard / AFR − target / injector % / ms / fuel trim / lambda',
      'Several files can be combined · "min" hides thin cells · "skip decel" · fuel status filter',
      'Export CSV to Downloads · view only: find rich/lean/pulled cells and fix them in your ECU software',
    ]),
    (Icons.description_outlined, 'Run report', [
      'After saving a run press "View report", or Report in the log viewer → opens in your browser',
      'Header: model · plate · run · customer · mods · date · length',
      'Automatic notes: lean/rich at WOT · knock · injector over 85% · coolant · IAT',
      'Min/avg/max for the whole run + WOT only · charts RPM/AFR/MAP/timing/knock · AFR vs RPM',
      '"Print / save PDF" button on the report',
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
      'AFR stoich (petrol 14.7 / E20 13.8 / E85 9.8) in MENU → Gauges',
    ]),
    (Icons.directions_car, 'Multiple cars / backup', [
      'MENU → Cars/backup: each car keeps its own settings · click CAR on the top bar = switch',
      'Backup all = .zip into Downloads',
    ]),
    (Icons.system_update, 'Update / problems', [
      'MENU → Update / log → check → download: installs and restarts by itself · versions are named Win 1.1.x',
      'Unzipped inside Program Files cannot self-update → use the installer, or keep it on Desktop / D:\\',
      'Superlink firmware update: MENU → Update / log → Superlink firmware → Update from GitHub (USB or Bluetooth connected)',
      'Problems: MENU → Update / log → send problem log (file goes to Downloads)',
      'Menu color: "color" top right of MENU · language: "ภาษา / Language"',
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    LangScope.watch(context);
    final a = Theme.of(context).colorScheme.primary;
    final secs = kDesktop ? (langEn.value ? _winEn : _win) : (langEn.value ? _secEn : _sec);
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
