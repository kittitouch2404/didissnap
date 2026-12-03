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
    (Icons.download_for_offline_outlined, 'ติดตั้ง / เปิดครั้งแรก', [
      'ติดตั้งด้วย Didissnap_Setup.exe (ไม่ต้องใช้สิทธิ์ admin) หรือแตก zip แล้วเปิด Didissnap.exe',
      'ครั้งแรก Windows อาจขึ้น "Windows protected your PC" → More info → Run anyway',
      'ค่าตั้งและไฟล์บันทึกเก็บแยกจากตัวโปรแกรม อัปเดต/ติดตั้งใหม่แล้วไม่หาย',
    ]),
    (Icons.usb, 'ต่อ Superlink', [
      'MENU → การเชื่อมต่อ → เลือก "Superlink · สาย USB" (แนะนำ) / "Superlink · WiFi" / "จำลอง (Demo)"',
      'สาย USB: เสียบสายเส้นเดียวกับที่ใช้อัปโค้ด เข้าพอร์ต USB ของบอร์ด ESP32 · พอร์ต "หาเอง" จะลองทุกพอร์ต COM จนเจอ',
      'Superlink หา CAN ก่อน ไม่เจอค่อยหา K-Line เอง (Honda / Toyota / รถที่มี OBD2)',
      'ต้องใช้เฟิร์มแวร์ Superlink 2026.12.02 ขึ้นไป · ปิด Serial Monitor ของ Arduino ก่อน (ใช้พอร์ตเดียวกัน)',
      'ไม่เจอพอร์ต: ลงไดรเวอร์ CP210x หรือ CH340 · ใช้สายที่รับส่งข้อมูลได้ (ไม่ใช่สายชาร์จอย่างเดียว)',
      'หาเองจะข้ามพอร์ต Bluetooth · ถ้าใช้ Bluetooth ของตัว 30 ขา ให้จับคู่ใน Windows (PIN 1234) แล้วเลือกพอร์ตเอง',
      'Bluetooth BLE: ใช้ Bluetooth ในโน้ตบุ๊ก ไม่ต้องเสียบสาย · ครั้งแรกกด BOOT ที่ Superlink ค้าง 6 วิ (เปิดโหมดจับคู่ 3 นาที) · นับเป็น 1 ใน 3 จอ BLE',
      'WiFi: ตั้ง WiFi ให้ Superlink ผ่านสาย USB ก่อน แล้วให้คอมกับ Superlink ต่อฮอตสปอตเดียวกัน',
      'มุมซ้ายบนของหน้าปัด (จุดสี + ชื่อ) คลิก = ดูสถานะการเชื่อมต่อ',
    ]),
    (Icons.keyboard_outlined, 'แถบปุ่ม / คีย์ลัด', [
      'Prev / Next = เปลี่ยนหน้า (หรือ ← → / Page Up-Down / ลากเมาส์)',
      'REC (หรือกด R) = เริ่ม/หยุดบันทึก · หยุดแล้วใส่ทะเบียน/ชื่อรถ + หมายเหตุ → เก็บในโฟลเดอร์รถ ชื่อไฟล์ รถ_run1_วันที่_เวลา',
      'PEAK Hi/Lo (หรือกด P) = โชว์ค่าสูงสุด/ต่ำสุด · คลิกขวาหรือกดค้างที่ปุ่ม = ล้างค่า',
      'ปุ่มกราฟท้ายแถบ = เทียบรอบวิ่ง · ปุ่มสี่เหลี่ยม = เต็มจอ',
      'F11 = เต็มจอ / หน้าต่าง · Esc = ออกจากเต็มจอ',
      'ปุ่ม MENU มุมขวาบน = เมนูตั้งค่า',
    ]),
    (Icons.table_rows_outlined, 'หน้าตารางค่า OBD2', [
      'แสดงทุกค่าที่รถรองรับ อัปเดตต่อเนื่อง',
      'อยู่หน้านี้ โปรแกรมจะถามทุกค่าวนไป (แต่ละค่าช้าลง) · ถ้าต้องการรอบ/TPS เร็ว ๆ ให้ใช้หน้ากราฟ',
    ]),
    (Icons.show_chart, 'หน้ากราฟสด', [
      'คลิกชื่อค่า = เปลี่ยนค่า · + / − = จำนวนเส้น (1-6) · "30s" = ช่วงเวลา',
      '❚❚ หยุด = ค้างภาพไว้ดู',
      'เทียบไฟล์เก่า = เปิดรอบที่บันทึกไว้เป็นเส้นประทับกราฟสด',
      'ไดโน (แรงม้า) = คิดแรงม้า/แรงบิดจากความเร่ง (ค่าประมาณ ตั้งน้ำหนักรถก่อน)',
    ]),
    (Icons.fiber_manual_record, 'บันทึกรอบวิ่ง (CSV)', [
      'กด REC ตอนเริ่มลากรอบ กดอีกครั้งตอนจบ แล้วตั้งชื่อรอบ',
      'ไฟล์อยู่ที่ Documents\\logs (เปิดด้วย Excel ได้) · MENU → บันทึก CSV = ตั้งความถี่ / ลบไฟล์เก่า',
      'บันทึกเฉพาะตอนต่อรถอยู่ (Demo ไม่บันทึก)',
    ]),
    (Icons.stacked_line_chart, 'เทียบรอบวิ่ง', [
      'ติ๊กเลือกรอบทางซ้าย (สูงสุด 6 รอบ คนละสี) · เลือกค่าที่จะดูได้ไม่จำกัด',
      'แกน X = รอบเครื่อง (เฉลี่ยทุก 100 rpm ไว้เทียบก่อน/หลังจูน) หรือ เวลา',
      '"เฉพาะคันเร่ง ≥ 80%" = ใช้เฉพาะช่วงเหยียบสุด และให้ทุกรอบเริ่มนับเวลาพร้อมกัน',
      'เลื่อนเมาส์บนกราฟ = ดูค่าของทุกรอบตรงจุดนั้น · ตารางล่าง = สูงสุด/ต่ำสุดของแต่ละรอบ',
      'จอกว้างเรียง 2 คอลัมน์ · เลือกค่าเยอะเลื่อนลงด้วยลูกกลิ้งเมาส์',
    ]),
    (Icons.directions_car, 'ข้อมูลรถ · อัดอัตโนมัติ · แจ้งเตือน · รายงาน', [
      'ปุ่มรถซ้ายสุดของแถบล่าง = ใส่รุ่น / ทะเบียน / ลูกค้า / ของที่แต่ง ก่อนเริ่มงาน · รอบวิ่งเก็บในโฟลเดอร์ทะเบียน นับรอบที่ 1 2 3 ... เอง',
      'ปุ่มกระดิ่ง = อัด log อัตโนมัติ (เริ่มเมื่อรอบ/คันเร่ง/MAP ถึง · หยุดหลังถอนคันเร่ง) + แจ้งเตือนบนจอ (Knock · AFR บางตอนคันเร่งสุด · น้ำร้อน · IAT)',
      'บันทึกรอบแล้วกด "ดูรายงาน" หรือปุ่ม รายงาน ในหน้าดู log = สรุป 1 หน้า (ค่าสูงสุด · ช่วงคันเร่งสุด · ข้อสังเกต · กราฟ) เปิดในเบราว์เซอร์ พิมพ์ / บันทึก PDF ได้',
    ]),
    (Icons.table_chart_outlined, 'ตาราง Live data', [
      'หน้าที่ 3 = เก็บค่าจากรถสด ๆ ลงตาราง RPM × MAP หรือ RPM × TPS (เก็บตลอด แม้อยู่หน้าอื่น)',
      'หน้าที่ 4 Live data = ติ๊ก Pin โชว์ช่องตัวเลขใหญ่ · ติ๊ก ✓ โชว์ในตาราง Value / Min / Avg / Max · ติ๊ก กราฟ = เส้นในกราฟย่อ (10-120 วิ) · ปุ่มจานสี = ตัวเลขขาวล้วน / คืนค่าสีเริ่มต้น · กดจุดสี (หรือคลิกขวาที่ช่อง) = เลือกสีค่า',
      'ค่าในช่อง: Ignition timing (องศาไฟ) / AFR / Custom PID (เช่น VVT ที่ตั้งเองใน Custom PID)',
      'กดอัดเอง หรืออัดอัตโนมัติเมื่อ รอบ ≥ 3000 และ (คันเร่ง ≥ 95% หรือ MAP ≥ 95 kPa) — ปรับตัวเลขได้',
      'กรอบขาว = ตำแหน่งเครื่องตอนนี้ · Export CSV ได้',
      'AFR − เป้า = ช่องโชว์ AFR จริง ลบ เป้า (แถวเป้า AFR กดแก้ได้ทีละช่อง) · ฟ้า = หนากว่าเป้า · เขียว = ตรง (±0.3) · ส้ม/แดง = บาง',
    ]),
    (Icons.grid_on, 'ตารางน้ำมัน / ไฟ', [
      'ปุ่มตารางท้ายแถบ = เอารอบวิ่งที่บันทึกไว้มาเรียงเป็นตาราง รอบเครื่อง × MAP (หรือ LOAD / TPS)',
      'แต่ละช่อง = ค่าเฉลี่ยที่วัดได้จริง: AFR (น้ำมัน) / องศาไฟ / Fuel trim / Lambda · สีฟ้า = ต่ำ → แดง = สูง',
      'เลือกหลายไฟล์ได้ (รวมข้อมูล) · "ขั้นต่ำ" = ช่องที่มีจุดน้อยกว่านี้ไม่โชว์ค่า · เอาเมาส์ชี้ = เฉลี่ย/ต่ำสุด/สูงสุด/จำนวนจุด',
      '"ตัดช่วงถอนคันเร่ง" = ไม่นับตอน ECU ตัดน้ำมัน · ส่งออก CSV = ไปไว้ Downloads',
      'เปิดไฟล์ Hondata ได้ (ปุ่ม เปิดไฟล์อื่น) · มีค่า Knock retard / หัวฉีด % / AFR − เป้า / กรอง Fuel Status',
      'ดูอย่างเดียว ใช้หาช่องที่หนา/บาง/ถูกดึงไฟ แล้วไปแก้ในโปรแกรมจูนของกล่อง',
    ]),
    (Icons.timeline, 'ดู log (Time plot)', [
      'ปุ่มเส้นกราฟท้ายแถบ = ดูไฟล์ log ทีละไฟล์ แบบโปรแกรมจูน: แถบหลายค่าเรียงตามเวลา',
      'ชี้เมาส์ = ตาราง Parameter List ด้านขวาโชว์ค่าทุกตัว ณ เวลานั้น · คลิก = ปักเคอร์เซอร์ไว้ / ปลด',
      'ลูกกลิ้ง = ซูมเวลา · ลากซ้าย-ขวา = เลื่อน · Navigator ด้านล่าง = ภาพรวมทั้งไฟล์ คลิก/ลากเพื่อกระโดด',
      'คีย์บอร์ด: ← → = เลื่อนเส้นเหลือง กราฟอยู่นิ่ง (ตั้งก้าวได้ทีละแถว หรือ 5-1000 ms ที่มุมขวาบน · Shift = ×10) · Ctrl + ← → = เลื่อนกราฟ · ↑ ซูมเข้า · ↓ ซูมออก · Home = ดูทั้งไฟล์',
      'แถบ AFR ซ้อน AFR เป้าหมายให้ (ถ้าไฟล์มี เช่น Hondata) · เลือกแถบที่จะโชว์ได้ด้านบน',
      'แต่ละแถบ: ชื่อ + ค่าที่เส้นเหลือง (ซ้าย) · ▼ ต่ำสุด ▲ สูงสุด ⌀ เฉลี่ย ในช่วงที่เห็น (ขวา)',
      'เปลี่ยนสีเส้น: คลิกขวาที่ชื่อค่าด้านบน หรือคลิกจุดสีในตารางขวา · ไฟล์แยกโฟลเดอร์ตามทะเบียน/ชื่อรถ',
      'ไฟล์ที่เปิดเพิ่ม (Hondata ฯลฯ) ถูกคัดลอกเก็บในโปรแกรม (กลุ่ม "ไฟล์นำเข้า") ไม่หายตอนปิดเปิด/อัปเดต · ไฟล์ log อยู่ที่ Documents\\logs',
    ]),
    (Icons.scatter_plot_outlined, 'XY plot', [
      'ปุ่มจุดท้ายแถบ = แต่ละแถวใน log เป็น 1 จุด · เลือกแกน X / แกน Y / สีจุด เองได้ทุกค่า',
      'ชุดสำเร็จ: RPM × AFR สี MAP · MAP × ไฟ สี knock · RPM × หัวฉีด% สี MAP',
      'หลายไฟล์ = รูปจุดต่างกัน (● ■ ▲ ◆ ✚ ✖) · ตัวกรอง: คันเร่ง / รอบ / Fuel Status',
      'ลากกรอบ = ซูม · ดับเบิลคลิก = กลับ · ชี้จุด = ดูค่าทั้งแถวและเวลาในไฟล์',
      'เปิดไฟล์ Hondata ได้ (ปุ่ม เปิดไฟล์อื่น)',
    ]),
    (Icons.tune, 'Custom PID / CVT', [
      'MENU → Custom PID: ใส่ header / คำสั่ง / สูตร แบบ Torque แล้วกด "บันทึก + ทดสอบ" ดูคำตอบดิบ',
      'สูตร: A B C D = ไบต์ข้อมูล · ใช้ + - * / ( ) ได้ · {A:7} = บิต',
      'ค่า CUSTOM 1-4 ดูในกราฟสด บันทึกลง CSV และเลือกในหน้าเทียบรอบวิ่งได้',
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
      'MENU → อัปเดต / log → เช็ก → โหลด: โปรแกรมปิดเอง คัดลอกตัวใหม่ทับ แล้วเปิดใหม่เอง',
      'แตก zip ไว้ใน Program Files จะอัปเดตเองไม่ได้ → ใช้ตัวติดตั้ง หรือวางไว้ Desktop / D:\\',
      'อัปเดตเฟิร์มแวร์ Superlink: MENU → การเชื่อมต่อ (ต่อสาย USB อยู่)',
      'มีปัญหา: MENU → อัปเดต / log → ส่ง log ปัญหา (ไฟล์ไปอยู่ใน Downloads)',
      'สีเมนู: คลิก "สี" มุมขวาบนของ MENU · ภาษา: คลิก LANG',
    ]),
  ];

  static const List<(IconData, String, List<String>)> _winEn = [
    (Icons.download_for_offline_outlined, 'Install / first start', [
      'Install with Didissnap_Setup.exe (no admin needed) or unzip and run Didissnap.exe',
      'First start: Windows may show "Windows protected your PC" → More info → Run anyway',
      'Settings and logs are stored separately — updating/reinstalling keeps them',
    ]),
    (Icons.usb, 'Connect Superlink', [
      'MENU → Connection → "Superlink · USB cable" (recommended) / "Superlink · WiFi" / "Demo"',
      'USB: same cable you upload code with, into the ESP32 board · port "Auto" tries every COM port',
      'Superlink tries CAN first, then K-Line (Honda / Toyota / any OBD2 car)',
      'Needs Superlink firmware 2026.12.02 or newer · close the Arduino Serial Monitor first (same port)',
      'No port: install the CP210x or CH340 driver · use a data cable (not charge-only)',
      'Auto skips Bluetooth ports · for the 30-pin board over Bluetooth, pair in Windows (PIN 1234) and pick the port',
      'Bluetooth BLE: the laptop\'s own Bluetooth, no cable · first time hold BOOT on Superlink 6 s (pairing for 3 min) · counts as 1 of the 3 BLE screens',
      'WiFi: set Superlink WiFi over USB first, then put the PC and Superlink on the same hotspot',
      'Top-left of the dashboard (dot + name) click = connection status',
    ]),
    (Icons.keyboard_outlined, 'Button bar / shortcuts', [
      'Prev / Next = change page (or ← → / Page Up-Down / drag with the mouse)',
      'REC (or R) = start/stop logging · after stopping enter plate/car name + note → saved in the car folder as car_run1_date_time',
      'PEAK Hi/Lo (or P) = show max/min · right-click or long-press the button = reset',
      'Chart button at the end = compare runs · square button = full screen',
      'F11 = full screen / window · Esc = leave full screen',
      'MENU button top-right = settings',
    ]),
    (Icons.table_rows_outlined, 'OBD2 table page', [
      'Shows every value the car supports, continuously updated',
      'On this page all values are polled in turn (each one slower) · use the graph page for fast RPM/TPS',
    ]),
    (Icons.show_chart, 'Live graph page', [
      'Click a value name = change it · + / − = number of lines (1-6) · "30s" = time span',
      '❚❚ Pause = freeze the view',
      'Compare old file = overlay a logged run as dashed lines',
      'Dyno (HP) = power/torque from acceleration (estimate, set the car weight first)',
    ]),
    (Icons.fiber_manual_record, 'Logging runs (CSV)', [
      'Press REC when the pull starts, again when it ends, then name the run',
      'Files are in Documents\\logs (open with Excel) · MENU → CSV log = rate / delete old files',
      'Logs only while connected to a car (not in Demo)',
    ]),
    (Icons.stacked_line_chart, 'Compare runs', [
      'Tick runs on the left (up to 6, one color each) · pick any number of values',
      'X axis = RPM (averaged per 100 rpm, for before/after tuning) or time',
      '"Throttle ≥ 80% only" = wide-open sections only, all runs start at the same moment',
      'Hover over a chart = values of every run at that point · table below = max/min per run',
      'Wide screens use 2 columns · scroll with the mouse wheel when there are many',
    ]),
    (Icons.directions_car, 'Car info · auto record · alerts · report', [
      'Car button at the left of the bottom bar = model / plate / customer / mods before you start · runs go into the plate folder, numbered 1 2 3 ...',
      'Bell button = auto record (starts on RPM/TPS/MAP, stops after lift-off) + on-screen alerts (knock · lean AFR at WOT · coolant · IAT)',
      'After saving a run press "View report", or Report in the log viewer = one-page summary (peaks · WOT · notes · charts) in your browser, print / save PDF',
    ]),
    (Icons.table_chart_outlined, 'Live data table', [
      'Page 3 = collect live values into RPM × MAP or RPM × TPS (keeps collecting on other pages)',
      'Page 4 Live data = Pin = big number tile · ✓ = row in the Value / Min / Avg / Max table · Graph = line in the mini graph (10-120 s) · palette button = all-white numbers / reset colors · color dot (or right-click a tile) = value color',
      'Cell value: Ignition timing / AFR / Custom PID (e.g. VVT set up as a Custom PID)',
      'Record manually, or auto when RPM ≥ 3000 and (TPS ≥ 95% or MAP ≥ 95 kPa) — thresholds adjustable',
      'White frame = where the engine is now · Export CSV',
      'AFR − target = actual AFR minus target (edit the target row per column) · blue = richer · green = on target (±0.3) · orange/red = leaner',
    ]),
    (Icons.grid_on, 'Fuel / timing table', [
      'Table button in the bar = logged runs arranged as RPM × MAP (or LOAD / TPS)',
      'Each cell = measured average: AFR (fuel) / timing / fuel trim / lambda · blue = low → red = high',
      'Select several files (combined) · "Min" = cells with fewer points stay blank · hover = avg/min/max/points',
      '"Skip throttle-off" = ignore fuel-cut samples · Export CSV = into Downloads',
      'View only — find rich/lean/knock-retarded cells, then fix them in your ECU tuning software',
    ]),
    (Icons.timeline, 'Log viewer (time plot)', [
      'Line button in the bar = one log file like tuning software: stacked channels over time',
      'Hover = the Parameter List on the right shows every value at that moment · click = pin / unpin the cursor',
      'Mouse wheel = zoom time · drag left-right = pan · Navigator at the bottom = whole file, click/drag to jump',
      'Keyboard: ← → = step the yellow cursor, graph stays (step = 1 row or 5-1000 ms, top right · Shift = ×10) · Ctrl + ← → = pan graph · ↑ zoom in · ↓ zoom out · Home = whole file',
      'The AFR strip overlays target AFR when the file has it (e.g. Hondata) · pick strips at the top',
      'Line colors: right-click a channel name at the top, or click the color dot in the right table · files grouped by plate/car folder',
      'Opened files (Hondata etc.) are copied into the program ("ไฟล์นำเข้า" group) and stay after restart/update · logs live in Documents\\logs',
    ]),
    (Icons.scatter_plot_outlined, 'XY plot', [
      'Dot button in the bar = every log row is one dot · pick X / Y / colour from any value',
      'Presets: RPM × AFR coloured by MAP · MAP × timing by knock · RPM × injector % by MAP',
      'Several files = different dot shapes (● ■ ▲ ◆ ✚ ✖) · filters: throttle / RPM / Fuel Status',
      'Drag a box = zoom · double-click = reset · hover a dot = the whole row and its time',
      'Hondata logs open too (Open other file)',
    ]),
    (Icons.tune, 'Custom PID / CVT', [
      'MENU → Custom PID: header / command / formula like Torque, then "Save + test" for the raw reply',
      'Formula: A B C D = data bytes · + - * / ( ) allowed · {A:7} = bit',
      'CUSTOM 1-4 appear in the live graph, CSV logs and run comparison',
    ]),
    (Icons.build_outlined, 'Engine codes (DTC)', [
      'MENU → Engine codes = read / clear codes with descriptions',
    ]),
    (Icons.speed, 'Calibration', [
      'MENU → Dashboard → Calibrate = speed / sensor correction in Superlink',
      'AFR stoich (petrol 14.7 / E20 13.8 / E85 9.8) in MENU → Dashboard',
    ]),
    (Icons.directions_car, 'Multiple cars / backup', [
      'MENU → Car/Backup: each car keeps its own settings · click CAR on the top bar = switch',
      'Back up everything = .zip into the Downloads folder',
    ]),
    (Icons.system_update, 'Update / problems', [
      'MENU → Update / log → check → download: the program closes, copies the new version and reopens',
      'Unzipped into Program Files = cannot self-update → use the installer or put it on Desktop / D:\\',
      'Superlink firmware update: MENU → Connection (while connected over USB)',
      'Problems: MENU → Update / log → send problem log (file goes to Downloads)',
      'Menu color: click "Color" at the top-right of MENU · Language: click LANG',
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
