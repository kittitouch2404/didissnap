## 1.2.48
- ใหม่: ต้องล็อกอินด้วย ID และรหัสผ่านจากผู้ขาย (1 บัญชี ต่อ 1 เครื่อง) · เครื่องที่ใช้โปรแกรมอยู่ก่อนแล้ว ใช้ต่อได้ 7 วันก่อนต้องล็อกอิน · ล็อกอินครั้งเดียว ใช้แบบไม่ต่อเน็ตได้ 7 วัน
- เครื่องที่ลงโปรแกรมใหม่ เริ่มต่อรถให้เองตั้งแต่เปิดครั้งแรก
- ตัวติดตั้งลบไฟล์ตัวเองหลังติดตั้งสำเร็จ
- ใหม่: โชว์ไฟเลี้ยว / ไฟหน้า ของรถ Honda ที่ใช้ CAN (ต่อผ่าน Superlink 2026.12.30) · เปิดที่ โหมดเซอร์วิส → ขั้นสูง
- อุณหภูมิน้ำมันเกียร์ CVT ของ Jazz / Fit GK (กล่อง 0E · 222301) ในค่าสำเร็จรูปและปุ่ม "ลองค่าที่รู้จัก"
- ตั้งชื่อที่โชว์ของค่าเองได้ (หน่วย (แสดงผล) → ชื่อที่โชว์ (ตั้งเอง)) — เช่น CVT TEMP → ATF TEMP · มีผลทุกหน้า: หน้าปัด · Launcher · Live data · กราฟ · ดู log · ปล่อยว่าง = กลับเป็นชื่อเดิม · ชื่อที่เคยตั้งในหน้า Live data ก็ใช้ทุกหน้าด้วย · ไฟล์ log / ค่าที่ส่งพิทยังใช้ชื่อเดิม
- พรีเซ็ต Honda: อุณหภูมิน้ำมันเกียร์ทุกตัว (13 ค่า 7 รุ่น) ใส่ CVT TEMP ได้หมด (เดิม 7 ค่าใส่ได้แค่ช่อง Custom)
- พรีเซ็ตรถ Honda (OBDb) ครบทุกค่า ทุกรุ่น: 763 ค่า 12 รุ่น (Civic · City · Jazz/Fit · HR-V · Accord · CR-V · ZR-V · CR-Z · Insight · Odyssey · Pilot) — misfire แยกสูบ · VTEC · VTC · knock · แคตร้อน · น้ำมันเกียร์ · เกียร์ปัจจุบัน · ความเร็วเพลาเกียร์ · ระดับน้ำมัน / วิ่งได้อีก · เลขไมล์ · Maintenance Minder · แรงดันเบรก · แอร์ · แบตไฮบริด ฯลฯ · ใช้เฉพาะค่าที่มีรถจริงตอบ และสูตรตรวจกับคำตอบจริงทุกตัวอย่างแล้ว · ย้ายไปอยู่ในโหมดเซอร์วิส → แท็บ "พรีเซ็ต Honda" (เลือกรุ่น · ค้นหา · กรองตามหมวด · กด + ใส่ช่องว่างถัดไป)
- Custom PID เพิ่มเป็น 12 ช่อง (เดิม 4) — ช่อง 5-12 เลือกโชว์ในหน้าปัด / Launcher / Live data / กราฟ / บันทึก log ได้ · ผ่าน Superlink ต้องอัปเดตเฟิร์มแวร์ 2026.12.25 ขึ้นไป (ตัวเก่าถามแค่ช่อง 1-4) · สูตรรองรับบิตของไบต์ท้าย ๆ เช่น {AG:1}
- ใหม่: พรีเซ็ตรถ Honda แยกรุ่นจากฐานข้อมูล OBDb (เมนู Custom PID → "พรีเซ็ตรถ Honda (OBDb)") — อุณหภูมิน้ำมันเกียร์ / เกียร์ปัจจุบัน / อุณหภูมิน้ำมันเครื่อง · บอกปีที่มีรถจริงยืนยัน + ตัวอย่างคำตอบจริงและวิธีคิด · กด + ใส่ CVT TEMP หรือช่อง Custom 1-4 แล้วเลือกเป็นค่าหลักในหน้าปัด / Launcher ได้ · ค่า CVT TEMP สำเร็จรูปเดิมบอกด้วยว่า OBDb ยืนยันรุ่นไหน · เครดิต OBDb (CC BY-SA 4.0) อยู่ท้ายเมนู Custom PID และแท็บ "เครดิตข้อมูล" ในโหมดเซอร์วิส
- พรีเซ็ตหน้า Live data: บันทึก / ใช้ค่า Honda ที่เลือก (ช่อง HONDA 1-24 · รุ่น · ผลสแกน · ชื่อที่ตั้งเอง) + Custom PID + อัตราทดเกียร์ ไปด้วย → เปลี่ยนพรีเซ็ตแล้วช่องเปลี่ยนตามรถ (พรีเซ็ตเก่าต้อง "บันทึกทับ" 1 ครั้ง)
- ค่า Honda: เพิ่มแรงดันน้ำมันไดเร็กอินเจ็กชัน (ก้อน 268E · DIFP1/DIFP2 MPa) · ชุดค่าแนะนำ Civic FE / FL5 ใหม่จาก log HDS จริง (ใช้เฉพาะค่าที่ถอดได้ถูก) · เกียร์ธรรมดา Honda (เช่น FL5): ถ้าเลือกค่า NM (ความเร็วเพลาเกียร์) ไว้ จะใช้คิดเกียร์แทนรอบเครื่อง → เหยียบคลัตช์ก็ยังโชว์เกียร์ถูก
- ค่า Honda (รถ CAN) อ่านเร็วขึ้น 2-3 เท่า: ถามหลายก้อนในคำสั่งเดียวแบบ HDS (สาย J2534 ทีละ 5 ก้อน · Superlink ทีละ 3 ก้อน เฟิร์มแวร์ 2026.12.23c) · กล่องไม่รับก็ถอยกลับไปถามทีละก้อนเอง
- ดักฟังบัส CAN ผ่านสาย J2534 ได้ด้วย (SM2 Pro / Tactrix ฯลฯ) — เลือก "ฟังผ่าน: สาย J2534" ในหน้า ดักฟังบัส CAN · ไม่ส่งข้อความออกบัส · ใช้คู่กับ HDS + MVCI ที่เสียบพร้อมกันผ่านสายแยก OBD
- ใหม่: ดักฟังบัส CAN ผ่าน Superlink (เมนู รถ → ดักฟังบัส CAN · เฟิร์มแวร์ 2026.12.23) — ฟังอย่างเดียว ไม่ส่งอะไรออกบัส · โหมดข้อความวินิจฉัย: ใช้คู่กับ HDS + MVCI ที่เสียบพร้อมกัน แล้วบันทึกเป็นไฟล์ เปิดวิเคราะห์ / ตั้งเป็น Custom PID ได้ (มือถือก็ได้) · โหมดทุก ID: หาไฟเลี้ยว / ประตู (ไบต์ที่เพิ่งเปลี่ยนเป็นสีส้ม)
- Superlink (เฟิร์มแวร์ 2026.12.23 ขึ้นไป): ค่าเทอร์โบ / DI (บูส เวสต์เกต รางหัวฉีด ฯลฯ) Superlink ถามเองในรอบปกติ ไม่ต้องตั้ง Custom PID
- ค่าเทอร์โบ / ไดเร็กอินเจ็กชัน (BOOST CMD / BOOST ACT / WG CMD / WG POS / RAIL PRESS / RAIL ABS / TURBO IN / ETHANOL / TQ) อ่านเป็นค่าปกติแล้ว (ELM327 / สาย J2534) เร็วกว่า Custom PID · บูสอ่านรอบเว้นรอบ · ช่อง Custom ที่ตั้งค่าเหล่านี้ไว้เดิมจะได้ค่าเร็วขึ้นเองโดยไม่ต้องตั้งใหม่ · เลือกใส่ช่องหน้าปัดได้ (ขึ้นเมื่อรถตอบจริง)
- ใหม่: บันทึกจาก HDS (J2534 Logger) — ให้ HDS คุยผ่านตัวบันทึก แล้วดูว่าถามก้อนไหน กล่องตอบอะไร · บอกว่าก้อนไหนแอปรู้จักแล้ว · แตะไบต์ = ตั้งเป็น Custom PID (เมนู รถ → บันทึกจาก HDS)
- ค่า Honda: MAP / บูส บนเครื่องเทอร์โบรุ่นใหม่ (Civic FE/FL 1.5T ฯลฯ) เดิมเป็น 0 / −1 bar ตลอด → ใช้ MAP ละเอียดจากกล่องแทน
- Superlink (เฟิร์มแวร์ 2026.12.22): จำรถแต่ละคันด้วย VIN — คันที่รู้จักแล้วใช้ค่าที่เรียนรู้ไว้ทันที · ย้ายคัน = เรียนรู้ใหม่เอง · มีปุ่มสแกนใหม่
- ELM327: ค่าที่อ่านพลาดช่วงแรกไม่ถูกทิ้งถาวรแล้ว ลองใหม่เองทุก 10 วิ (ไม่ต้องเข้าหน้ารวม OBD2 ก่อน)
- ค่าน้ำ / อากาศเข้า: รองรับ PID 67/68 แบบมาตรฐานใหม่ (Honda ไม่ใช่ไฮบริดตั้งแต่ราวปี 2018 เช่น City 1.0 Turbo, Civic 1.5T, HR-V — ไม่มี PID 05/0F) · Superlink ต้องอัปเดตเฟิร์มแวร์ 2026.12.20b
- อัปเดตเฟิร์มแวร์ Superlink: แก้ timeout กลางทาง (พักจังหวะตอน Superlink ส่งสถานะ + ลองใหม่เองสูงสุด 3 รอบ)
- Superlink หลุดแล้วต่อกลับเอง ค่าเพี้ยน/ค้าง — ต่อใหม่แบบเริ่มจากศูนย์อัตโนมัติ · ค่ารถหยุดเกิน 8 วิทั้งที่ยังต่ออยู่ = ต่อใหม่เอง
- Live data ลื่นขึ้น: ตัวเลขอัปเดต 25 ครั้ง/วิ (เดิม 15) · กราฟ 20 จุด/วิ (เดิม 10) · มุมขวาล่างโชว์ว่าได้ค่าจากรถกี่ครั้ง/วิ
- Didislivelog_T: สแกนกล่อง Toyota → ปุ่ม "ลองค่าตัวอย่าง" สำหรับ Toyota เบนซิน (VVT-i 2144 / น็อค 21B2 · ค่าจากฟอรัม ยังไม่ยืนยัน) ได้ค่า → กด ใช้ = Custom PID
- Didislivelog_T: สแกนกล่อง Toyota → ข้อ 3 "บันทึกจาก Techstream (J2534 Logger)" — ให้ Techstream ใช้ตัวบันทึกแทนสายจริง แล้วเปิดไฟล์บันทึก ดูไบต์ที่ขยับ แตะ = ตั้งเป็น Custom PID (ส่งผ่านอย่างเดียว)
- Didislivelog_T: หน้าใหม่ "สแกนกล่อง Toyota" (ไอคอนแว่นขยาย) — หากล่อง 7E0–7E7 · VIN / Calibration ID · ค่ามาตรฐานของแต่ละกล่อง → Custom PID · สแกนค่าเฉพาะยี่ห้อ Mode 21 / 22 + เฝ้าดูไบต์ → ตั้งเป็น Custom PID (อ่านอย่างเดียว)
- Didislivelog_T: ตัดคำ/เมนูของ Honda ออกทั้งหมด (แว่นขยายสแกนค่า Honda · ชุดกราฟ L/K-Series · ปุ่มเปิดไฟล์ = CSV · CVT TEMP · รุ่นรถ Honda ในไดโน่ · คำอธิบาย DTC ของ Honda · คู่มือ)
- รายการไฟล์ log (Timeplot / XY / ตารางน้ำมัน-ไฟ): คลิกขวาที่ไฟล์ → เปลี่ยนชื่อไฟล์ · ย้ายไปโฟลเดอร์รถอื่น (หรือสร้างโฟลเดอร์ใหม่)
- Superlink ปล่อย WiFi เองได้ (คอมต่อ WiFi ของ Superlink ตรง ไม่ต้องมีฮอตสปอต) · ต้องอัปเดตเฟิร์มแวร์ Superlink
### EN
- New: log in with the ID and password from your seller (1 account per PC) · PCs already using the program can continue for 7 days before login is required · after logging in it works offline for 7 days
- Fresh installs now connect to the car by themselves on first start
- The installer removes its own file after a successful install
- Coolant / intake air: support new-standard PID 67/68 (non-hybrid Hondas from ~2018 such as City 1.0 Turbo, Civic 1.5T, HR-V have no PID 05/0F) · needs Superlink firmware 2026.12.20b
- Superlink firmware update: fixed mid-way timeout (pause while Superlink sends status + auto-retry up to 3 times)
- Superlink dropped and auto-reconnected with wrong/frozen values — now reconnects from scratch · values stalled 8 s while connected = auto reconnect
- Superlink can run its own WiFi (PC joins Superlink's WiFi directly, no hotspot) · needs Superlink firmware update
- Smoother Live data: numbers 25×/s (was 15) · graph 20 points/s (was 10) · bottom-right shows how many readings/s come from the car
- Didislivelog_T: Toyota scan → "Try sample values" for Toyota petrol engines (VVT-i 2144 / knock 21B2 · community values, unverified) → Use = Custom PID
- Didislivelog_T: Toyota scan → part 3 "Record from Techstream (J2534 Logger)" — Techstream uses the logger instead of the real cable; open the log, see moving bytes, tap = Custom PID (pass-through only)
- Didislivelog_T: new "Toyota ECU scan" page (magnifier) — find ECUs 7E0–7E7 · VIN / calibration ID · each ECU's standard values → Custom PID · scan brand values Mode 21 / 22 + watch bytes → Custom PID (read-only)
- Didislivelog_T: all Honda wording/menus removed (Honda scan icon · L/K-Series layouts · open-file = CSV · CVT TEMP · Honda dyno presets · Honda DTC texts · help)
- Log file lists (Timeplot / XY / Fuel-Ignition table): right-click a file → rename · move to another car folder (or a new one)

## 1.2.47
- รวมรอบ (Lap compose): เพิ่มปุ่ม XY Scatter และ ตารางน้ำมัน / ไฟ — ใช้ข้อมูลจากรอบที่ติ๊กไว้ได้เลย (ไฟล์ pit_… / …_data.csv ที่หน้า XY / ตารางข้างนอกไม่มีให้เลือก)
### EN
- Lap compose: new XY Scatter and Fuel / Ignition table views using the ticked laps (lap logs that aren't listed on the standalone XY / table pages)

## 1.2.46
- Live Data: คลิกขวาที่ช่อง → "เปลี่ยนค่า (Parameter)" เลือกค่าใหม่จากรายการที่โชว์ค่าสดทุกตัว ช่องเปลี่ยนทันที (ค่าที่ปักอยู่แล้ว = สลับตำแหน่งกัน) · ใช้ได้ทั้งช่องสไตล์ใหม่และแบบเดิม
- Live Data: เปลี่ยนชื่อที่แสดงของแต่ละค่าได้ (คลิกขวา → เปลี่ยนชื่อที่แสดง · ว่าง = ชื่อเดิม)
- หน้าพิท: แถบสถานะสนาม — ยังไม่เจอ = "Track Search…" กะพริบ · เจอแล้ว = ชื่อสนาม · เพิ่ม Total time (เวลารวมตั้งแต่กด START)
- XY Scatter Plot / ตาราง Fuel-Ignition: รายการไฟล์เป็นแบบ tree ตัวเล็ก ช่องติ๊กเล็ก · เข้าหน้าหุบหมด (กลุ่มที่มีไฟล์ที่เลือกจะกางไว้)
- เส้นความเร็วบนแผนที่สนาม: แดง = ช้า · ฟ้า = เร็ว
### EN
- Track map speed line: red = slow · blue = fast
- Live Data: rename how each value is shown (right-click → Rename · empty = original)
- Pit page: track status — "Track Search…" blinking until found, then the track name · added Total time since START
- XY Scatter Plot / Fuel-Ignition table: compact tree file list with small checkboxes, collapsed on entry
- Live Data: right-click a tile → "Change value (parameter)" and pick from a list showing every live value; the tile switches instantly (already-pinned values swap places)

## 1.2.45
- Timeplot / MultiLog: รายการไฟล์ด้านซ้ายเป็นแบบ tree ตัวเล็ก (ไอคอนเล็ก · แถวเตี้ย · ชื่อยาวชี้ค้างดูเต็ม) · เข้าหน้านี้ทุกกลุ่มหุบก่อน กดชื่อรถเพื่อกาง
### EN
- Timeplot / MultiLog: compact tree file list (small icons, short rows, hover for full name) · all groups start collapsed, click a car to expand

## 1.2.44
- ช่องไลฟ์หน้าพิท: เปลี่ยนเป็นตัวเล่น YouTube แบบฝัง (ผ่านหน้าเว็บในเครื่อง) — ไม่มีเมนูหน้าเว็บมากวน · หยุดเองแล้วเล่นต่ออัตโนมัติ · ถ้าคลิปปิดการฝังจะสลับไปหน้า YouTube มือถือเอง
### EN
- Pit live view: switched to the embedded YouTube player (served from a local page) — no page UI · auto-resume when it pauses by itself · falls back to the mobile page if embedding is disabled

## 1.2.43
- ช่องไลฟ์หน้าพิท: แก้วิดีโอหยุด ๆ เล่น ๆ — กันเว็บเข้าใจว่าหน้าถูกซ่อน · หยุดเองแล้วเล่นต่ออัตโนมัติ · ลดความละเอียดเหลือ medium (เน็ตสนาม) · วิดีโอเต็มช่อง
### EN
- Pit live view: fixed stop-and-go playback — page always reported visible · auto-resume when it pauses by itself · quality capped at medium · video fills the panel

## 1.2.42
- ช่องไลฟ์หน้าพิท: แก้จอดำ — เปิด YouTube แบบหน้ามือถือ (ตัวเล่นอยู่บนสุดพอดีช่อง) · เพิ่มปุ่มเปิดในเบราว์เซอร์
### EN
- Pit live view: fixed black screen — opens YouTube's mobile page (player on top, fits the panel) · added open-in-browser button

## 1.2.41
- หน้าพิท: ช่องดูไลฟ์สดจากสนาม ข้างกราฟ — วางลิงก์ YouTube แล้วกด Enter · พับเก็บ/เปิดได้ · จำลิงก์ไว้ (ใช้ WebView2 ที่มากับ Windows 10/11)
### EN
- Pit page: track live-stream view next to the graph — paste a YouTube link and press Enter · collapsible · link remembered (uses WebView2 built into Windows 10/11)

## 1.2.39
- หน้าพิท: ลูกศรรถบนแผนที่ไม่กระตุกแล้ว — เดินต่อเองตามความเร็ว + ทิศระหว่างจุด GPS (GPS จอรถอัพเดท ~1 ครั้ง/วิ) แล้วค่อย ๆ ไหลเข้าตำแหน่งจริง · ทิศหมุนนุ่ม
### EN
- Pit page: car arrow on the map no longer jumps — moves on with speed + heading between GPS fixes (head-unit GPS updates ~1/s) and glides into the real position · smooth heading

## 1.2.38
- ตั้งค่า Telemetry: ช่องชื่อผู้ใช้กลับมาโชว์ตัวอักษร · ช่องรหัสมีปุ่มรูปตาดูรหัสที่พิมพ์ · เตือนเมื่อพิมพ์ตอนแป้นเป็นภาษาไทย · แยกข้อความ "รหัสผ่านไม่ถูก" กับ "เซิร์ฟเวอร์ไม่อนุญาต"
### EN
- Telemetry settings: username shown again · eye button to reveal the password · warns when typed with a Thai keyboard · separates "wrong password" from "server refused"

## 1.2.37
- Timeplot / MultiLog: เลื่อนเส้นเหลือง (เมาส์ / ← →) ลื่นขึ้นมาก — เก็บภาพเส้นกราฟไว้ ไม่วาดเส้นทั้งหมดใหม่ทุกครั้งที่ขยับ
- หน้าพิท: เลือกความหนาเส้นกราฟแยกทีละค่า (ไอคอนเส้นข้างชื่อค่าทางขวา · บาง / ปกติ / หนา / หนามาก · จำไว้)
- ตั้งค่า Telemetry: ปุ่มลัด EMQX (เติมที่อยู่ + พอร์ต 8883 ให้)
- Timeplot / MultiLog: ปุ่มไปจุดสูงสุด ▲ / ต่ำสุด ▼ ของแต่ละค่า (เช่น ECT) ใน Quick Views → เส้นเหลืองกระโดดไปจุดนั้นทันที
- Lap log composition: ปุ่ม MAX ▲ / MIN ▼ มุมขวาบนของแต่ละกราฟ → เคอร์เซอร์ + แผนที่ชี้ตำแหน่งที่ค่าสูง/ต่ำสุด (ทุกรอบที่ติ๊ก)
- Lap log composition: เส้น GPS เรียบและแม่นขึ้น — เติมจุดระหว่างตำแหน่ง GPS ตามเวลา (ไม่ค้างแล้วกระโดดเป็นขั้นบันได) · ทิ้งจุดกระโดดหลอก · เกลี่ยการส่าย · ระยะทาง/แผนที่/G คำนวณจากเส้นใหม่ (ไฟล์ log เดิมไม่ถูกแก้)
### EN
- Timeplot / MultiLog: moving the yellow cursor is much smoother (graph lines cached, not redrawn on every move)
- Pit page: per-value graph line thickness (line icon next to the value name · thin / normal / thick / extra thick · remembered)
- Telemetry settings: EMQX quick button (fills address + port 8883)
- Timeplot / MultiLog: jump to max ▲ / min ▼ of each value (e.g. ECT) in Quick Views
- Lap log composition: MAX ▲ / MIN ▼ buttons on each chart move the cursor and map marker to that point (all ticked laps)
- Lap log composition: smoother, more accurate GPS line — interpolates between GPS fixes over time, drops false jumps, smooths jitter; distance/map/G use the cleaned line (log files unchanged)

## 1.2.36
- หน้าพิท: เพิ่มเซิร์ฟเวอร์ flespi (ฟรี · ไม่จำกัดความถี่แบบ EMQX) และ NETPIE (เซิร์ฟเวอร์ในไทย · ช่อง Client ID) · ปุ่มลัดเลือกเซิร์ฟเวอร์ + วิธีตั้งค่าเฉพาะแต่ละเจ้า
### EN
- Pit page: added flespi (free, no EMQX-style rate cap) and NETPIE (servers in Thailand, Client ID field) · quick server buttons with per-server setup help

## 1.2.35
- หน้าพิท: ใช้เซิร์ฟเวอร์ HiveMQ Cloud ได้ (MQTT 3.1.1)
### EN
- Pit page: works with HiveMQ Cloud (MQTT 3.1.1)

## 1.2.34
- หน้าพิท: รถเริ่มจับเวลา (กด START ที่พิทหรือในรถ) = REC บันทึก log เองพร้อมขึ้นไฟล์ใหม่ · หยุดจับเวลา = หยุด REC (ถ้า REC เปิดเพราะ START)
### EN
- Pit page: when the car starts lap timing (START from pit or car) the pit log starts recording a new file; stopping timing stops it (if START turned it on)

## 1.2.33
- หน้าตั้งค่า: หัวข้อสีส้มกดพับ/กางได้ (จำไว้ข้ามการปิดแอป) ไม่ต้องเลื่อนไกล
- ธีม HTS Blue เปลี่ยนชื่อเป็น Racing Blue
- ตาราง AFR (MAP × รอบ) / Live table: ช่องรอบละเอียดขึ้นทุก 250 rpm และโชว์ถึง 9000 rpm
### EN
- Settings: orange section headers can be tapped to fold/unfold (remembered) — less scrolling
- Theme "HTS Blue" renamed to "Racing Blue"
- AFR table (MAP × RPM) / Live table: finer RPM columns every 250 rpm, up to 9000 rpm

## 1.2.32
- หน้าพิท: รู้ตัวเร็วขึ้นเมื่อเน็ตหลุด แล้วต่อใหม่ภายในประมาณ 5–8 วินาที (เดิม 20–40 วินาที)
- หน้าพิท: ปุ่ม "รีเซ็ต Superlink" สั่ง Superlink ในรถรีสตาร์ต + ต่อใหม่จากระยะไกล (ตอนรถหลุด OBD)
- Lap log composition: เปิดหน้าแล้วไม่โหลดไฟล์เองอีกต่อไป — เลือกไฟล์เองจากรายการไฟล์ หรือปุ่ม เปิดไฟล์…
### EN
- Pit page: detects a dropped connection faster and reconnects within about 5–8 s (was 20–40 s)
- Pit page: "Reset Superlink" button restarts the car's Superlink and reconnects remotely
- Lap log composition: no longer opens a file by itself — pick the file yourself from the file list or Open file…

## 1.2.30
- Live Data: แถว "ทั้งหมด" ใต้หัวแถบเลือกค่า — ติ๊กเพื่อเลือกทั้งหมด / ไม่เลือกเลย แยกคอลัมน์ Pin / ✓ / กราฟ (มีผลกับค่าที่เห็นในรายการ)
- Live Data: คลิกขวาที่ช่อง → "เอาช่องนี้ออก" · ค่าที่ปักไว้แต่ยังไม่มีค่า (เช่น HONDA 21) โชว์ในแถบเลือกค่าด้วย จะได้ติ๊กออกได้
- Live Data: กดเมาส์ค้างที่ช่องแล้วลากไปวางบนช่องอื่น = ย้ายตำแหน่งช่อง (มีกรอบเหลืองบอกจุดวาง · จำลำดับไว้ · เก็บลงพรีเซ็ตด้วย)
### EN
- Live Data: "All" row under the value list header — tick to select all / deselect all per column Pin / ✓ / Graph (applies to the values shown)
- Live Data: right-click a tile → "Remove this tile" · pinned values with no data yet (e.g. HONDA 21) now show in the value list so they can be unticked
- Live Data: drag a tile with the mouse onto another tile to move it (yellow frame shows the drop spot · order is saved · included in presets)

## 1.2.29
- สแกนค่า Honda: เพิ่มรุ่น Civic Type R FL5 (2023+) และ FK8 (2017-2021) K20C1 Turbo — เลือกแล้วได้ชุดค่าเทอร์โบ + ค่า OBD มาตรฐานของเทอร์โบ (บูส · แรงดันรางหัวฉีด · เวสต์เกต ฯลฯ ถ้ากล่องรองรับ)
### EN
- Honda scan: added Civic Type R FL5 (2023+) and FK8 (2017-2021) K20C1 Turbo — picks the turbo value set + standard turbo OBD values (boost · rail pressure · wastegate etc. if the ECU supports them)

## 1.2.27
- Live Data: พรีเซ็ต (เปลี่ยนรถตอนจูน) — ปุ่ม "พรีเซ็ต" บนหัวหน้า บันทึก / เลือก / เปลี่ยนชื่อ / ลบ · เก็บค่าที่ปัก · ตาราง · กราฟ · สี · สไตล์ช่อง · ช่วงกราฟ (+ กล่อง ECU ถ้าติ๊ก) · คัดลอก / วางไปเครื่องอื่นได้
- Live Data: กลุ่ม "ค่า OBD II ทั่วไป" ในแถบเลือกค่าพับเก็บได้ — พับแล้วเหลือแค่ค่าที่เลือกใช้อยู่ · ค่า Honda / Custom / ECU แยกกลุ่มไว้ข้างล่าง
### EN
- Live Data: presets (switch car while tuning) — "Presets" button in the header to save / pick / rename / delete · keeps pinned values · table · graph · colors · tile styles · graph span (+ ECU type if ticked) · copy / paste to another PC
- Live Data: the "Generic OBD II values" group in the value list can be folded — folded shows only values in use · Honda / Custom / ECU values are grouped below

## 1.2.26
- Superlink + กล่องแต่ง: เพิ่ม Haltech (Elite / Nexus · CAN Broadcast V2 · 1 Mbps) และ MoTeC M400 / M600 / M800 (Set 3 · หา CAN ID / 1M / 500k เอง) · ได้ค่าหลักเข้าเกจ + ค่า ECU … (บูส · Lambda · หัวฉีด · เกียร์ · แคม · แรงดันน้ำมัน / เชื้อเพลิง · EGT · ความเร็ว 4 ล้อ ฯลฯ ตามที่กล่องส่ง)
- "หาเองอัตโนมัติ" หา Haltech / MoTeC ให้ด้วย · ต้องเฟิร์มแวร์ 2026.12.10b
### EN
- Superlink + aftermarket ECUs: added Haltech (Elite / Nexus · CAN Broadcast V2 · 1 Mbps) and MoTeC M400 / M600 / M800 (Set 3 · finds the CAN ID / 1M / 500k itself) · main values to the gauges + ECU … values (boost · lambda · injectors · gear · cams · oil / fuel pressure · EGT · 4 wheel speeds etc., as the ECU sends)
- "Auto-detect" now also finds Haltech / MoTeC · needs firmware 2026.12.10b

## 1.2.25
- Superlink: "กล่อง ECU" มีตัวเลือก "หาเองอัตโนมัติ" — ฟังหา Link / MaxxECU / FuelTech เอง (ฟังเงียบก่อน ไม่รบกวนบัส) ไม่เจอค่อยถาม OBD ปกติ · รถหลุดแล้วหาใหม่เอง · ต้องเฟิร์มแวร์ 2026.12.10a
- กล่องแต่ง: สแกนค่าที่กล่องส่งมาจริงเอง — หน้าการเชื่อมต่อโชว์ "ค่าที่เจอจากกล่อง" พร้อมค่าสด · รายการเลือกค่า (เกจ / กราฟ / log) ขึ้นเฉพาะค่า ECU … ที่กล่องมีจริง
### EN
- Superlink: "ECU" now has "Auto-detect" — listens for Link / MaxxECU / FuelTech by itself (silent listen first, does not disturb the bus), otherwise asks OBD as usual · re-detects after the car drops · needs firmware 2026.12.10a
- Aftermarket ECUs: values the ECU really sends are found automatically — the Connection page shows "Values found from the ECU" with live values · value pickers (gauges / graphs / logs) list only the ECU … values the ECU actually has

## 1.2.24
- Superlink กล่องแต่ง: ต่อไม่ติดจะบอกสาเหตุ — "bus silent" (สาย / ไฟ / ขา RX) · "no id 1000 (saw …)" (ID ไม่ตรง) · "not stream" (โหมดในกล่องไม่ใช่) · ลองขา RX GPIO3 ให้เองด้วย (เฟิร์มแวร์ 2026.12.09c) · หัวข้อ "กล่อง ECU" มีภาษาอังกฤษแล้ว
### EN
- Superlink aftermarket ECUs: when it cannot connect it now says why — "bus silent" (wires / power / RX pin) · "no id 1000 (saw …)" (ID mismatch) · "not stream" (wrong mode on the ECU) · also tries RX on GPIO3 (firmware 2026.12.09c) · the "ECU" section is translated to English

## 1.2.23
- Superlink + กล่องแต่ง: ตั้งค่า → การเชื่อมต่อ → "กล่อง ECU" เลือกได้ Link ECU (Generic Dash) · MaxxECU (Default CAN 1.2 / 1.3) · FuelTech (FTCAN 2.0) → Superlink ฟังสตรีมจากกล่องอย่างเดียว (ไม่ส่งอะไรออกบัส · หาความเร็วบัสเอง) · ได้ค่าหลักเข้าเกจครบ + ค่าใหม่ "ECU …" ~40 ค่า (บูส / เป้าบูส · Lambda 1-2 / เป้า · Ethanol · หัวฉีด · เกียร์ · มุมแคม · แรงดันน้ำมัน / เชื้อเพลิง / น้ำ · EGT · ความเร็ว 4 ล้อ · Knock · Cut ฯลฯ ตามที่กล่องส่ง) · ต้องเฟิร์มแวร์ Superlink 2026.12.09a
### EN
- Superlink + aftermarket ECUs: Settings → Connection → "ECU" lets you pick Link ECU (Generic Dash) · MaxxECU (Default CAN 1.2 / 1.3) · FuelTech (FTCAN 2.0) → Superlink just listens to the ECU stream (sends nothing on the bus · finds the bus speed itself) · main values go to the gauges + ~40 new "ECU …" values (boost / boost target · lambda 1-2 / target · ethanol · injectors · gear · cam angles · oil / fuel / water pressure · EGT · 4 wheel speeds · knock · cuts, as the ECU sends) · needs Superlink firmware 2026.12.09a

## 1.2.22
- สแกนค่า Honda: มีแถบ "OBD มาตรฐาน · เทอร์โบ / ไดเร็กอินเจ็กชัน" — Boost CMD / Boost จริง / แรงดันรางหัวฉีด / เวสต์เกต / แรงดันก่อนเทอร์โบ กดติ๊กได้ในหน้าเดียวกัน (บอกว่ารถรองรับไหม · ค่าสดขึ้นบนปุ่ม · ใช้ช่อง CUSTOM 1-4)
- Custom PID: ปุ่ม "เทอร์โบ / ไดเร็กอินเจ็กชัน (OBD มาตรฐาน)" — ใส่ Boost CMD / Boost จริง (PID 70) · แรงดันรางหัวฉีด DI (PID 23 / 59) · เวสต์เกต สั่ง / จริง (PID 72) · แรงดันก่อนเทอร์โบ (PID 6F) ลงช่อง 1-4 ได้กดเดียว (สำหรับ Civic FC / FE 1.5T ที่ค่าเหล่านี้ไม่มีในสแกนค่า Honda) · หน้า PID ที่รถรองรับ แสดง 6F / 70 / 72 แล้ว
- สแกนค่า Honda: เลือกพรีเซ็ต Civic FC / FE · City Turbo · CR-V 2017+ แล้วใส่ Boost CMD / Boost จริง / แรงดันราง / เวสต์เกต (OBD มาตรฐาน) ลงช่อง CUSTOM ที่ว่างให้เอง (ไม่ทับช่องที่ตั้งไว้) · แถบ OBD มาตรฐานเพิ่ม น้ำมันเครื่อง (5C) · เอทานอล (52) · แรงบิดสั่ง / จริง (61 / 62)
- ค่า "บูส" ใช้เซนเซอร์บูสจริง (PID 70) ก่อน ถ้าติ๊กไว้ · ไม่มีค่อยใช้ MAP − BARO
- ชื่อที่ตั้งเองในหน้าสแกน เปลี่ยนในหน้ากราฟ log ทันที ไม่ต้องเปิดโปรแกรมใหม่
- Lap log composition: ลากซ้ายแล้วปล่อย = ซูม · คลิกขวา = Graph Properties (สเกล อัตโนมัติ / กำหนดเอง Min-Max จำไว้ · ลำดับ · เอาค่าออก) · คลิกขวาลาก / Ctrl + ลาก = เลื่อน
- XY Scatter Plot: คลิกขวา = Graph Properties (กำหนดช่วงแกน X / Y เอง · ปุ่ม "อัตโนมัติ")
- หน้าจูน: แถว Engine Protection คลิกขวา (กดค้าง) เปลี่ยนเป็นค่าอื่น + ตั้งเกณฑ์ ≥ / ≤ เองได้ · มี "คืนค่าเดิม"
### EN
- Honda scan: new "Standard OBD · turbo / direct injection" strip — tick Boost CMD / actual boost / fuel rail pressure / wastegate / turbo inlet right on the same page (shows whether the car supports each · live value on the chip · uses CUSTOM slots 1-4)
- Custom PID: "Turbo / direct injection (standard OBD)" button — one tap puts Boost CMD / actual boost (PID 70) · DI fuel rail pressure (PID 23 / 59) · wastegate command / position (PID 72) · turbo inlet pressure (PID 6F) into slots 1-4 (for Civic FC / FE 1.5T, where these are not in the Honda scan) · the supported-PID page now shows 6F / 70 / 72
- Honda scan: picking the Civic FC / FE · City Turbo · CR-V 2017+ preset also puts Boost CMD / actual boost / rail pressure / wastegate (standard OBD) into free CUSTOM slots (never over slots you set) · the standard-OBD strip adds oil temp (5C) · ethanol (52) · torque demand / actual (61 / 62)
- "Boost" uses the real boost sensor (PID 70) first when ticked · otherwise MAP − BARO
- Names you set on the scan page change in the log graphs right away, no restart
- Lap log composition: left-drag & release = zoom · right-click = Graph Properties (auto / manual Min-Max scale, remembered · order · remove) · right-drag / Ctrl + drag = pan
- XY Scatter Plot: right-click = Graph Properties (set X / Y ranges yourself · "Auto" button)
- Tune page: right-click (long-press) an Engine Protection row to show another value with your own ≥ / ≤ threshold · "Restore default" available

## 1.2.21
- Live data (กราฟสด): กด F3 ตัดการเชื่อมต่อ / สายหลุด → เส้นหยุดนิ่งตรงนั้นทันที ไม่เลื่อนต่อ (ขึ้นปุ่ม "กลับไปดูสด") · ต่อใหม่แล้ววิ่งสดต่อเอง และเส้นไม่ลากเชื่อมข้ามช่วงที่ตัดไป
- หน้าจูน (AFR table · Tuning): รถที่ไม่ตอบ PID มาตรฐาน (AFR / Lambda / STFT / องศาไฟ ขึ้น "–") → ใช้ WB AFR จาก Superlink หรือค่าจากกล่อง Honda ที่ติ๊กไว้ในหน้าสแกน (Air Fuel Ratio · AF Lambda · ST Fuel Trim · Spark Advance) แทนให้เอง
- หน้าจูน: แถวในช่อง Tuning คลิกขวา (หรือกดค้าง) แล้วเลือกค่าอื่นมาแสดงได้ทุกแถว รวมค่า Honda / WB AFR · จำไว้ · มี "คืนค่าเดิม"
### EN
- Live data (live graph): pressing F3 to disconnect / a dropped link → the lines freeze right there instead of scrolling on ("back to live" shows) · reconnecting resumes live by itself, and lines are not joined across the disconnected gap
- Tune page (AFR table · Tuning): cars that do not answer the standard PIDs (AFR / Lambda / STFT / ignition showing "–") → falls back to the Superlink WB AFR or the Honda values ticked on the scan page (Air Fuel Ratio · AF Lambda · ST Fuel Trim · Spark Advance)
- Tune page: right-click (or long-press) any row in the Tuning box to choose another value for it, Honda / WB AFR values included · remembered · "Restore default" available

## 1.2.20
- แก้: เมนูเด้ง (พรีเซ็ต · ดู log ▴ · รถ ▴ ฯลฯ) ตัวหนังสือทะลุกรอบเมื่อขยายขนาดตัวหนังสือ — เมนูกว้างขึ้นตามตัวหนังสือ (สูงสุด 520) และขึ้นบรรทัดใหม่แทนการล้น
### EN
- Fixed: popup menus (Presets · Logs ▴ · Car ▴ etc.) text spilling outside the frame with larger text size — menus now widen (up to 520) and wrap instead of overflowing

## 1.2.19
- สแกนค่า Honda: ปุ่ม "พรีเซ็ต ▾" — เลือกรุ่นรถ (Civic FD / FB / FC Turbo · Jazz · City · CR-V · Accord · S2000 ฯลฯ) แล้วติ๊กค่าชุดที่ใช้บ่อยของรุ่นนั้นให้เลย (หลังสแกน: ข้ามค่าที่รถไม่ตอบ) · บันทึกที่ติ๊กไว้เป็นพรีเซ็ตของตัวเอง ตั้งชื่อได้ · ลบ / ส่งออก / นำเข้า ผ่านคลิปบอร์ด
### EN
- Honda scan: "Presets ▾" button — pick the car (Civic FD / FB / FC Turbo · Jazz · City · CR-V · Accord · S2000 etc.) to tick that model's common values (after a scan, values the car does not answer are skipped) · save your own ticked set as a named preset · delete / export / import via clipboard

## 1.2.18
- สแกนค่า Honda: ชื่อค่าอ่านง่ายขึ้น (ไทย / อังกฤษ เช่น VTC Cam Angle · Fuel Pressure · Knock Retard · รหัส HDS ในวงเล็บ) · ตั้งชื่อเองได้ (ปุ่มดินสอ) ขึ้นทุกหน้า ค้นด้วยชื่อนี้ได้ · ค้น "แคม" / "บูส" / "แรงดันน้ำมัน" เจอ · ค่าใหม่ "บูส" (MAP − BARO · bar) สำหรับเครื่องเทอร์โบ · ค้นหลายคำ / คำย่อได้
### EN
- Honda scan: clearer value names (Thai / English, e.g. VTC Cam Angle · Fuel Pressure · Knock Retard · HDS code in brackets) · rename any value yourself (pencil button), shown on every page and searchable · "cam" / "boost" / "fuel pressure" now found · new "Boost" value (MAP − BARO · bar) for turbo engines · multi-word / abbreviation search

## 1.2.17
- Lap log composition: เปิดหน้าแล้วโหลดไฟล์ล่าสุดที่มีรอบให้เอง (เดิมโหลดไฟล์ล่าสุดแม้ไม่มีรอบ → ขึ้น "ไม่มี lap ที่วิ่งครบ" ทั้งที่มีไฟล์ 4 lap อยู่) · ไฟล์ที่ไม่มีรอบเป็นสีจาง กดไม่ได้ · ไฟล์ที่เปิดแล้วยังอยู่ในรายการ "+ เพิ่มไฟล์" พร้อม ✓ และป้ายจำนวน lap (เดิมหายไปจากรายการ ทำให้ดูเหมือน 4 lap กลายเป็น no laps)
### EN
- Lap log composition: opening the page loads the newest file that has laps (it used to load the newest file even without laps → "no completed laps" although a 4-lap file exists) · files without laps are greyed out · loaded files stay in the "+ add file" list with a ✓ and their lap count (they used to vanish, so a 4-lap file looked like it turned into no laps)

## 1.2.16
- Lap log composition: กด "+ เพิ่มไฟล์" แล้วรายการไฟล์เด้งออกไปทางขวา ไม่ทับรายการรอบแล้ว (รอบที่ติ๊กไว้ยังเห็นอยู่)
- Timeplot / MultiLog / Live data: คลิกขวาที่กราฟ = Graph Properties (แบบ MoTeC i2) · จัด Graph (ย้ายขึ้น / ลง · ลบ · เพิ่ม) · เพิ่ม / เอาค่าออก · สเกลแกนตั้ง อัตโนมัติ / กำหนดเอง Min-Max (จำไว้) · ขนาดความสูงแต่ละ Graph · เปลี่ยนสีเส้น
- Timeplot: แถบปุ่มเลือกค่าด้านบนพับเก็บได้ (ปุ่ม "พับแถบเลือกค่า" ข้าง Logger Layout · จำไว้ครั้งต่อไป) → กราฟสูงขึ้น · ยังเลือกค่าจาก Parameter List ขวามือได้
- แถบล่างกระชับขึ้น: ปุ่มไอคอน 7 ปุ่มรวมเป็น 2 กลุ่ม — "ดู log ▴" (Timeplot · MultiLog · XY Scatter Plot · ตารางน้ำมัน / ไฟ · Lap log composition) และ "รถ ▴" (PIT · สแกนค่า Honda) · กดแล้วเมนูเด้งพร้อมคำอธิบาย
- Timeplot / MultiLog / Live data: คลิกซ้ายลากแล้วปล่อย = ซูมเข้าช่วงนั้นทันที (ไม่ต้องดับเบิลคลิก) · ดับเบิลคลิก = ซูมออกทั้งไฟล์
- MultiLog / Timeplot: มีปุ่มจานสี (ธีม) มุมขวาบนแล้ว · ปุ่มสีของช่องเกจด้านล่างมี "ธีมทั้งโปรแกรม..." · หน้าต่าง / เมนูเด้งทุกอันใช้สีของธีม (เดิมเป็นสีน้ำตาล)
- ช่องเกจด้านล่าง (MultiLog / Timeplot): ตั้งสีช่องเป็นสีอ่อน (เช่น ขาว) แล้วตัวหนังสือเปลี่ยนเป็นสีเข้มให้เอง (เดิมขาวบนขาวมองไม่เห็น) · หน้าต่างเลือกสีไม่เป็นสีน้ำตาลแล้ว · เพิ่มสีอ่อนให้เลือก
### EN
- Lap log composition: "+ add file" opens its list to the right, so it no longer covers the lap list (ticked laps stay visible)
- Timeplot / MultiLog / Live data: right-click a graph = Graph Properties (MoTeC i2 style) · arrange graphs (move up / down · delete · add) · add / remove values · axis scale auto / manual Min-Max (remembered) · height of each graph · line color
- Timeplot: the value chips at the top can be folded away ("Hide value chips" next to Logger Layout · remembered) → taller graphs · values can still be picked from the Parameter List on the right
- Tidier bottom bar: 7 icon buttons grouped into 2 — "Logs ▴" (Timeplot · MultiLog · XY Scatter Plot · fuel / ignition table · Lap log composition) and "Car ▴" (PIT · Honda scan) · click for a menu with descriptions
- Timeplot / MultiLog / Live data: left-drag and release = zoom into that range right away (no double-click needed) · double-click = zoom out to the whole file
- MultiLog / Timeplot: palette (theme) button at the top right · the gauge panel's color button has "Theme for the whole program..." · all dialogs / popup menus use the theme colors (were brown)
- Gauge panel at the bottom (MultiLog / Timeplot): with a light tile color (e.g. white) the text turns dark automatically (was white on white) · color picker no longer brown · more light colors to choose

## 1.2.15
- Timeplot / MultiLog / Live data: คลิกซ้ายลาก = เลือกช่วง (แถบเหลือง บอกความยาวช่วง) → ดับเบิลคลิก = ซูมเข้าช่วงนั้น · ดับเบิลคลิกตอนไม่มีช่วง = ซูมออกทั้งไฟล์ · Esc = ยกเลิกช่วง · เลื่อนกราฟ = คลิกขวาลาก / Ctrl + ลาก (หรือ Ctrl + ← →)
### EN
- Timeplot / MultiLog / Live data: left-drag = select a range (yellow band showing its length) → double-click = zoom into it · double-click with no range = zoom out to the whole file · Esc = clear the range · pan = right-drag / Ctrl + drag (or Ctrl + ← →)

## 1.2.14
- ปุ่มจานสี (หน้าตาโปรแกรม: ธีม · ฟอนต์ · ขนาดตัวหนังสือ · สี) กลับมาที่แถบล่างแล้ว
### EN
- The palette button (Appearance: theme · font · text size · colors) is back on the bottom bar

## 1.2.13
- ค่าใหม่ WB AFR: Wideband AFR ที่ต่อสายเข้า Superlink เอง (AEM X-Series / UEGO 0-5V) · ต้องใช้เฟิร์มแวร์ Superlink 2026.12.08a ขึ้นไป
- Tactrix OpenPort (J2534): รถที่กล่องเครื่องไม่ตอบที่ 7E0 (เช่น Civic FD เกียร์ออโต้บางคัน) → ถามทุกกล่อง (7DF) หา ID ที่ตอบจริงแล้วใช้ตัวนั้นเอง
### EN
- New value WB AFR: wideband AFR wired into Superlink (AEM X-Series / UEGO 0-5V) · needs Superlink firmware 2026.12.08a or newer
- Tactrix OpenPort (J2534): cars whose engine ECU does not answer at 7E0 (e.g. some Civic FD automatics) → asks all ECUs (7DF) and uses the ID that answers
- English text fixed: "Cannot reach the ECU — is the ignition ON?"

## 1.2.12
- Live data (หน้า 2): คลิกวางเส้นเหลืองแล้ว ← → เลื่อนเส้นเหลือง (Shift = ก้าวใหญ่ · Ctrl + ← → เลื่อนกราฟ) ไม่เปลี่ยนหน้าแล้ว · Esc = เอาเส้นออก แล้ว ← → กลับมาเปลี่ยนหน้า
### EN
- Live data (page 2): after clicking to place the yellow cursor, ← → move the cursor (Shift = big step · Ctrl + ← → pan) instead of changing pages · Esc = remove the cursor, then ← → change pages again

## 1.2.11
- นำเข้า log จากจอรถ: Lap log composition / Timeplot / MultiLog → ปุ่ม "นำเข้าจากจอรถ (.zip)" → เลือกไฟล์ didislivelog_logs_….zip (จาก MENU → ส่ง log ไปคอม ในจอรถ) · ไฟล์เข้าโฟลเดอร์ชื่อรถ / รอบสนาม เปิดดูได้ทันที · ไฟล์ซ้ำข้ามให้เอง
### EN
- Import logs from the head unit: Lap log composition / Timeplot / MultiLog → "Import from head unit (.zip)" → pick didislivelog_logs_….zip (MENU → Send logs to PC on the head unit) · files land in the car / lap folders, ready to open · duplicates skipped

## 1.2.10
- เปลี่ยนชื่อหน้า: ดู log → Timeplot · MegaLog → MultiLog · XY plot → XY Scatter Plot (หัวหน้า · ปุ่มแถบล่าง · คู่มือ)
- เส้นเหลือง (เคอร์เซอร์) ขึ้นเมื่อคลิกเท่านั้น ชี้เมาส์เฉย ๆ ไม่ขยับแล้ว · คลิกที่อื่น = ย้ายไปตรงนั้น · ใช้กับ Live data / Timeplot / MultiLog / Live data ช่องใหญ่ / Lap log composition
### EN
- Page names: log viewer → Timeplot · MegaLog → MultiLog · XY plot → XY Scatter Plot (titles · bottom-bar buttons · manual)
- Yellow cursor appears only on click, hovering no longer moves it · click elsewhere = move it there · Live data / Timeplot / MultiLog / big-tile Live data / Lap log composition

## 1.2.9
- Split report: ช่องชื่อแถวกว้างขึ้น เลข "ดีสุดตามทฤษฎี" / เฉลี่ย / มัธยฐาน ไม่โดนตัด
- Split report: โชว์เฉพาะรอบที่ติ๊กทางซ้าย (ค่าเริ่มต้น) · ชิป "ทุกรอบในไฟล์" = โชว์ทุกรอบ · สถิติคิดจากรอบที่โชว์
### EN
- Split report: wider row-name column so best theoretical / average / median times are not cut off
- Split report: shows only the laps ticked on the left (default) · "All laps in files" chip shows every lap · stats use the shown laps

## 1.2.8
- Split report: แก้เวลาแต่ละช่วงที่โชว์ผิด (ใหญ่เกินจริง 1000 เท่า เช่น 120:23.28 → 7.223) · แถวสรุป เฉลี่ย / มัธยฐาน / ดีสุดตามทฤษฎี / ช้าสุด / ส่วนเบี่ยงเบน ถูกต้องแล้ว
### EN
- Split report: fixed segment times shown 1000× too large (e.g. 120:23.28 → 7.223) · average / median / best theoretical / slowest / std deviation rows are correct now

## 1.2.7
- Lap log composition: รายการไฟล์บอกจำนวน lap ของแต่ละไฟล์ (ป้ายเขียว "N lap" · เทา = ไม่มี lap)
- Lap log composition: กราฟ Gap เปลี่ยนชื่อเป็น "Time compared" และเรียบขึ้น ไม่ยึกยัก (เดิม GPS อัปเดตช้ากว่าค่ารถ ทำให้ระยะเป็นขั้นบันได)
- Lap log composition: หน้าใหม่ "Split report" (ปุ่มด้านบน กราฟ / Split report) — ตัดเวลาตามโค้งอัตโนมัติจาก GPS ของรอบอ้างอิง · ตารางทุก lap × ทุกช่วง · ช่วงดีสุดสีเขียว ช้าสุดสีแดง · รอบดีสุดพื้นเหลือง · แถวสรุป เฉลี่ย / มัธยฐาน / ดีสุดตามทฤษฎี / ช้าสุด / ส่วนเบี่ยงเบน · แผนที่ย่อมีเลขช่วง คลิกเลขช่วง = ไฮไลต์ · เลือกแบ่งตาม โค้ง / 10 ช่วงเท่ากัน / Sector · ปรับความไวหาโค้งได้
- Lap log composition: ใช้ลูกศรได้แบบหน้าดู log — ← → เลื่อนเคอร์เซอร์ (Shift ×10) · ↑ ↓ ซูม · Ctrl + ← → เลื่อนกราฟ · Home = ทั้งรอบ · คลิกกราฟ = วางเคอร์เซอร์
### EN
- Lap log composition: the file list shows how many laps each file has (green "N lap" · grey = no laps)
- Lap log composition: Gap graph renamed "Time compared" and now smooth (GPS updates slower than car data made the distance step-like)
- Lap log composition: new "Split report" view (Graph / Split report at the top) — auto-splits by corners from the reference lap GPS · table of every lap × every segment · best segment green, slowest red · best lap yellow · average / median / best theoretical / slowest / std deviation rows · mini map with segment numbers, click a number = highlight · split by corners / 10 equal parts / sectors · corner sensitivity slider
- Lap log composition: arrow keys like the log viewer — ← → move cursor (Shift ×10) · ↑ ↓ zoom · Ctrl + ← → pan · Home = whole lap · click a graph = place cursor

## 1.2.6
- ปุ่ม PEAK Hi/Lo ที่แถบล่าง เหลือแค่ PEAK (ใช้งานเหมือนเดิม: คลิก = โชว์ค่าสูงสุด/ต่ำสุด · คลิกขวา = ล้าง)
- เอาการ์ด "รถ / สำรอง" และช่อง CAR บนแถบ MENU ออก (ไม่ได้ใช้แล้ว · ข้อมูลรถใช้ช่องชื่อรถที่แถบซ้ายล่างแทน)
- MENU → หน้าปัด: เอาหัวข้อ "รอบเครื่อง" และ "อื่น ๆ" ออก (ไม่ได้ใช้ในโปรแกรมบนคอม)
- ทศนิยมปรับได้แยกรายค่า: MENU → หน้าปัด → หน่วย (แสดงผล) → ทศนิยม (แยกรายค่า) · ค่าที่มีจุดทศนิยม เลือก 1 / 2 / 3 ตำแหน่ง หรือไม่มีทศนิยม · มีผลกับ Live data, กราฟ, ตาราง, แดชบอร์ดจูน, MegaLog / ดู log (ไฟล์ที่เปิดหลังเปลี่ยน) · ไฟล์ log ยังเก็บค่าละเอียดเท่าเดิม
### EN
- Bottom-bar PEAK Hi/Lo button is now just PEAK (same use: click = show max/min · right-click = reset)
- Removed the "Car / Backup" card and the CAR tile from MENU (no longer used · use the car name in the bottom-left block instead)
- Decimals per value: MENU → Dashboard → Units (display) → Decimals (per value) · values with decimals can show 1 / 2 / 3 places or none · applies to Live data, graphs, tables, tuning dashboard, MegaLog / log viewer (files opened after the change) · log files keep full precision
- MENU → Dashboard: removed the "Engine RPM" and "Other" sections (not used on the PC)

## 1.2.5
- ไฟสถานะการเชื่อมต่อย้ายไปมุมซ้ายล่าง รวมกับชื่อรถ · ทั้งแถบเปลี่ยนสี: เขียว = ต่อแล้ว · เหลืองส้ม = กำลังหา · แดง = ตัด/ไม่ได้ต่อ · คลิกส่วนสถานะ = ตัด/ต่อ (F3) · คลิกชื่อรถ = ข้อมูลรถ
- หน้าที่ 2 เปลี่ยนชื่อเป็น "Live data" (กราฟแยกค่า · ย้อนดู 10 นาที) · เอาหน้ากราฟสดแบบเดิมออก · เอาปุ่มดูค่าสดที่แถบล่างออก (ใช้หน้าที่ 2 แทน)
- โหมดภาษาอังกฤษ: แปลคำไทยที่ค้าง (การ์ดเมนู รถ/สำรอง · โลโก้ · บันทึก CSV · ปุ่มเต็มจอ · ข้อความสถานะ · คำอธิบายค่า Honda · ตั้งค่า PIT ฯลฯ) · แก้คำผิด "1 cars"
- คู่มือการใช้ (MENU → คู่มือ) อัปเดตเป็นเวอร์ชันล่าสุด: PIT / Telemetry · Lap log composition · Live data หน้า 2 · หน่วย · F3 / แถบสถานะ · โหมดเซอร์วิส · MegaLog ค่าต่อ Graph / ช่องเกจ · ชื่อรถ · Honda K-Line
- Lap log composition: พับได้ทุกหัวข้อ — กราฟ Gap / กราฟแต่ละค่า (ปุ่ม ˅ มุมซ้ายบน) · ตารางเทียบรอบ · สรุปการขับ (˅ มุมขวาบน) · แผนที่ (› ที่หัวแผนที่) · พับแล้วเหลือแถบชื่อ คลิกเปิดกลับ · จำไว้ให้ครั้งหน้า
### EN
- Connection status moved to the bottom-left, joined with the car name · the whole block changes color: green = connected · amber = searching · red = off / not connected · click the status = disconnect/connect (F3) · click the car name = car info
- Page 2 renamed to "Live data" (strip per value · 10 min back) · old live graph page removed · live view button removed from the bottom bar (use page 2)
- Lap log composition: every section collapses — Gap graph / each value graph (˅ button top-left) · lap table · driving summary (˅ top-right) · map (› on the map header) · collapsed = a title bar, click to reopen · remembered
- English mode: leftover Thai text translated (Car/Backup, logo and CSV menu cards · full-screen button · status texts · Honda value descriptions · PIT setup etc.) · fixed "1 cars" wording
- User manual (MENU → Help) updated to the latest version: PIT / telemetry · Lap log composition · Live data page 2 · units · F3 / status block · service mode · MegaLog values per graph / gauge panel · car name · Honda K-Line

## 1.2.4
- ข้อมูลรถ / เริ่มงาน: รวม รุ่นรถ + ทะเบียน เป็นช่องเดียว "ชื่อรถ" (เช่น jazzgk_mt_6667) ใช้ตั้งชื่อโฟลเดอร์และไฟล์รอบวิ่ง · เว้นวรรคเป็น _ ให้เอง
- "กราฟสด แบบหน้าดู log" เป็นหน้าที่ 2 ของหน้าหลัก (Prev / Next) · ปิด/เปิดได้ในรายการหน้าที่แสดง
### EN
- Car info / start job: model + plate merged into one "Car name" field (e.g. jazzgk_mt_6667) used for the run folder and file names · spaces become _
- "Live graph in log view style" is now page 2 of the main pages (Prev / Next) · can be turned off in the pages list

## 1.2.3
- หน้าใหม่ "ดูค่าสด แบบหน้าดู log": แถบแยกค่าเหมือนหน้าดู log แต่เป็นค่าสดจากรถ · ขอบขวา = ตอนนี้ · ลากซ้ายย้อนดูได้ 10 นาที · ปุ่มหยุดดู / กลับไปดูสด · เปิดจากไอคอนแถบล่าง หรือปุ่ม "แบบหน้าดู log" ในหน้ากราฟ
- แถบซ้ายพับเก็บได้ (จำไว้แยกหน้า): ดู log · MegaLog · XY plot · ตารางน้ำมัน/ไฟ · เทียบรอบ · Lap log composition · สแกนค่า Honda
- เลือกหน่วยที่โชว์ได้ (ตั้งค่า → หน่วย): ชุดเมตริก / อิมพีเรียล หรือกำหนดเองทีละหมวด — อุณหภูมิ °C/°F · แรงดัน kPa/psi/bar/hPa · ความเร็ว km/h/mph · ไฟ V/mV · ส่วนผสม AFR/λ · ตั้งแยกรายค่าได้ · มีผลกับ Live data, กราฟ, Peak, จอแข่ง, MegaLog (ไฟล์ log ยังเก็บหน่วยเดิม)
### EN
- New "Live values in log view style": one strip per value like the log viewer, but live from the car · right edge = now · drag left to look back 10 min · pause / back to live · open from the bottom bar icon or "Log view style" on the graph page
- Left side panels collapse (remembered per page): log viewer · MegaLog · XY plot · fuel/ignition table · run compare · Lap log composition · Honda scan
- Choose display units (Settings → Units): Metric / Imperial presets or custom per category — temperature °C/°F · pressure kPa/psi/bar/hPa · speed km/h/mph · voltage V/mV · mixture AFR/λ · per-value overrides · applies to Live data, graphs, peaks, race dash, MegaLog (log files keep original units)

## 1.2.2
- MegaLog: จำนวนค่าต่อ Graph ตั้งที่เดียวด้านบน Quick Views ใช้กับทุก Graph เท่ากัน (2–6 · เริ่มต้น 2) · ค่าที่เกินซ่อนไว้ เพิ่มจำนวนแล้วกลับมา
### EN
- MegaLog: values per graph is now one setting at the top of Quick Views, applied to every graph (2–6 · default 2) · extra values are hidden and come back when you raise it

## 1.2.1
- MegaLog: แต่ละ Graph ตั้งจำนวนค่าได้ 2–6 ค่า (ปุ่มตัวเลขข้าง Graph) · ช่องที่ยังไม่เลือกขึ้นเป็น "ช่อง n — เลือกค่า" ไม่วาดในกราฟ · "เพิ่ม Graph" ได้กราฟเปล่า 2 ช่อง · ลบค่าแล้วกราฟยังอยู่ (ลบกราฟที่ ⋯)
- MegaLog: ช่องเกจด้านล่างลากขึ้น-ลงปรับความสูงได้ (จำไว้) · มีแถบเลื่อน · ปุ่มสีเลือกสีพื้นหลัง / สีช่องค่าได้
- สแกน Honda K-Line (ทดลอง · ผ่าน Superlink เฟิร์มแวร์ 2026.12.06b): หน้าสแกนค่า Honda → ปุ่ม "รถ K-Line" · สแกนตาราง / เฝ้าดูไบต์ที่เปลี่ยน / บันทึกผล
### EN
- MegaLog: each graph holds 2–6 values (number button next to the graph) · unpicked slots show "Slot n — choose" and are not drawn · "Add Graph" adds an empty 2-slot graph · removing a value keeps the graph (delete it under ⋯)
- MegaLog: the gauge panel at the bottom can be dragged taller/shorter (remembered) · has a scrollbar · palette button sets background / tile color
- Honda K-Line scan (experimental · via Superlink firmware 2026.12.06b): Honda scan page → "K-Line car" · scan tables / watch changing bytes / save results

## 1.2.0
- เวอร์ชัน 1.2 · ต่อจากนี้นับ 1.2.0 → 1.2.49 แล้วขึ้น 1.3.0
- โหมดเซอร์วิส (ต้องใส่รหัส · Ctrl+Shift+F12 หรือคลิกเลขเวอร์ชันหัวหน้า SETTINGS 7 ครั้ง): ประวัติอัพเดททั้งหมด · ข้อมูลเครื่อง · สุขภาพการเชื่อมต่อ (K rate / หลุดกี่ครั้ง) · ไฟล์แจ้งปัญหา (.zip) · ตั้งค่าขั้นสูง (log J2534 ละเอียด / ล็อกช่วงเว้น K-Line / ล้างค่าโรงงาน) · รหัสเครื่อง
- ปุ่ม "ตัดการเชื่อมต่อ" ในหน้าการเชื่อมต่อ · กด F3 = ตัด / ต่อ ได้ทุกหน้า · คลิกไฟสถานะมุมซ้ายบนก็ได้ (ตัดอยู่ = ไฟแดง "· OFF")
- แจ้งเตือนมุมขวาล่างตอน ตัดแล้ว / ต่อรถแล้ว / การเชื่อมต่อหลุด
### EN
- Version 1.2 · from now on 1.2.0 → 1.2.49, then 1.3.0
- Service mode (PIN · Ctrl+Shift+F12 or click the version under SETTINGS 7 times): full update history · device info · link health (K rate / drop count) · support file (.zip) · advanced (verbose J2534 log / lock K-Line gap / factory reset) · device ID
- "Disconnect" button on the Connection page · F3 = disconnect / connect from any page · or click the status light top-left (off = red "· OFF")
- Bottom-right notice when disconnected / connected / connection lost

## 1.1.41
- หน้า PIT: ปุ่มข้อความถึงคนขับ (BOX / PUSH / SLOW …) คลิกขวาหรือกดค้างเพื่อแก้คำเองได้ · ปล่อยว่าง = ซ่อนปุ่ม · มีปุ่มคืนค่าเดิม
### EN
- PIT page: driver message buttons (BOX / PUSH / SLOW …) — right-click or long-press to edit the text · empty = hide the button · reset to default available

## 1.1.40
- แก้: กด START/STOP ที่พิทแล้วรถไม่ทำ (นาฬิกาจอรถไม่ตรงกับคอมพิวเตอร์ เลยถูกมองว่าเป็นคำสั่งเก่า) — ตอนนี้ไม่เทียบเวลาแล้ว · กันคำสั่งซ้ำด้วยรหัสคำสั่งแทน
- หน้า PIT: รถไม่ตอบภายใน 6 วิ จะขึ้นแจ้งสาเหตุ · บอกถ้าแอปในรถเป็นรุ่นเก่า
### EN
- Fix: START/STOP from the pit did nothing (the head unit clock differs from the PC, so commands looked old) — no clock check any more · duplicate commands are filtered by command id instead
- PIT page: tells you why if the car does not answer within 6 s · warns when the car app is too old

## 1.1.39
- OpenPort K-Line อ่านค่าไวขึ้น: ช่วงเว้นระหว่างคำขอปรับเอง (เริ่ม 55 ms แล้วลดลงเรื่อย ๆ ถ้ากล่องยังตอบครบ · กล่องตอบไม่ทันจะถอยกลับเอง) · ส่งคำขอไม่ต้องเว้นระหว่างไบต์ (KWP) · จับเวลาละเอียด 1 ms
- log เหตุการณ์บอกความเร็วจริงทุก 15 วิ (J2534: K rate … req/s · gap … ms)
### EN
- OpenPort K-Line reads faster: the gap between requests tunes itself (starts at 55 ms and keeps shrinking while the ECU answers every request · backs off by itself if the ECU misses one) · no inter-byte delay when sending (KWP) · 1 ms timing
- The event log shows the real speed every 15 s (J2534: K rate … req/s · gap … ms)

## 1.1.38
- ใหม่: Lap log composition (ปุ่มลูกศรสองทาง แถบล่าง · หรือปุ่ม "เทียบรอบ" ในหน้า PIT) — เปิด log จากพิท (pit_….csv) หรือ log ในรถ (lap_…_data.csv) แล้วติ๊กรอบมาเทียบกัน
- แกน X ตามระยะทาง (ปรับทุกรอบให้ยาวเท่ารอบอ้างอิง) หรือเวลา · กราฟ Gap ช้า/เร็วกว่ารอบอ้างอิงตลอดรอบ · เลือกได้สูงสุด 4 ค่า + ความเร็ว GPS · ล้อเมาส์ซูม
- ตารางเวลารอบ, Gap, S1–S3, ระยะ, V max/min, RPM max, คันเร่งสุด % · แถบ คันเร่งสุด / เบรกหนัก / เข้าโค้ง · แผนที่ดาวเทียม จุดรถทุกรอบตามเคอร์เซอร์
- หน้า PIT เก็บรายการรอบจากรถคู่กับไฟล์ log (เวลารอบ / sector แม่นยำ)
- หน้า PIT สดขึ้น: วาดใหม่ 30 ครั้ง/วิ (เดิม 4) · เวลารอบเดินต่อเนื่อง · ลูกศรรถเลื่อนนุ่มระหว่างจุด GPS · แถบบนบอกดีเลย์ รถ → พิท
- ฝั่งรถ (แอนดรอยด์): ส่งค่าได้ถึง 20 ครั้ง/วิ (ค่าเริ่มต้นเป็น 10)
- หน้า PIT สั่งจับเวลาในรถได้เลย: START / STOP · ตั้งเส้นสตาร์ต / เพิ่มจุดแบ่ง sector ที่ตำแหน่งรถ หรือคลิกบนเส้นทางในแผนที่ · ล้างจุดแบ่ง · รถตอบกลับว่าทำแล้ว
- ฝั่งรถเปิด GPS ไว้ตลอดที่ส่งสด (พิทเห็นตำแหน่งก่อนเริ่มจับเวลา) · แผนที่พิทโชว์จุดแบ่ง sector
### EN
- New: Lap log composition (double-arrow button in the bottom bar · or "Compare laps" on the PIT page) — open a pit log (pit_….csv) or an in-car log (lap_…_data.csv) and tick laps to compare
- X axis by distance (every lap scaled to the reference lap) or time · gap-to-reference graph across the lap · up to 4 values + GPS speed · mouse wheel zoom
- Table of lap time, gap, S1–S3, distance, V max/min, RPM max, full throttle % · full throttle / heavy braking / cornering bars · satellite map with each lap's car at the cursor
- The PIT page saves the car's lap list next to the log file (exact lap / sector times)
- PIT page is more live: redraws 30 times/s (was 4) · lap time runs continuously · car arrow glides between GPS fixes · top bar shows car → pit delay
- Car side (Android): sends up to 20 times/s (default 10)
- The PIT page can control the car's lap timer: START / STOP · set the start line / add sector splits at the car's position or by clicking on the path in the map · clear splits · the car confirms each command
- Car side keeps GPS on while sending live (the pit sees the position before timing starts) · pit map shows sector splits

## 1.1.37
- หน้า PIT: แถบบันทึก log ด้านบน — ไฟ ● REC, ชื่อไฟล์, จำนวนแถว, ปุ่มเริ่ม/หยุดบันทึก (จำไว้), ปุ่ม "ไฟล์ใหม่" และ "เปิดโฟลเดอร์"
- หน้า PIT: ขึ้นไฟล์ใหม่เองเมื่อรถเงียบเกิน 30 วินาที (เซสชันใหม่) หรือเมื่อชุดค่าที่รถส่งมาเปลี่ยน — ค่าที่เพิ่มมาไม่หาย · ไฟล์ว่างไม่เก็บ
- หน้า PIT: แผนที่จริงใต้เส้นทาง (ดาวเทียม / ถนน / มืด / ไม่มี · ปุ่มมุมขวาบน) ลูกศรรถตามทิศพร้อมความเร็ว เส้นสตาร์ท
### EN
- PIT page: log bar at the top — ● REC light, file name, row count, start/stop recording (remembered), "New file" and "Open folder" buttons
- PIT page: a new file starts by itself when the car goes quiet for over 30 s (new session) or the set of values it sends changes — added values are not lost · empty files are not kept
- PIT page: a real map under the track path (satellite / road / dark / none · button top right), car arrow with heading and speed, start line

## 1.1.33
- ใหม่: หน้า PIT (ไอคอนคลื่นสัญญาณ แถบด้านบน) — ดูค่าสดจากรถที่วิ่งในสนามผ่านอินเทอร์เน็ต (Telemetry · MQTT): เวลารอบสด ต่าง/เร็วกว่ารอบดีสุด รายการรอบ แผนที่เส้นทาง ค่ารถทุกตัว กราฟ 60 วินาที · บันทึก log ฝั่งพิท
- ส่งข้อความถึงคนขับ (BOX / PUSH / SLOW / พิมพ์เอง) ขึ้นตัวใหญ่บนจอในรถ · ต้องใช้แอปแอนดรอยด์เวอร์ชันใหม่ฝั่งรถ
### EN
- New: PIT page (signal icon in the top bar) — live data from the car on track over the internet (Telemetry · MQTT): live lap time, delta to best, lap list, track path, every car value, 60 s graph · pit-side log
- Send messages to the driver (BOX / PUSH / SLOW / custom) shown big on the car screen · needs the new Android app in the car

## 1.1.31
- โหมด EN: แปลข้อความที่ยังเป็นไทยปนอยู่ทั้งโปรแกรม (~580 ข้อความ) — ปุ่ม คำอธิบาย ช่องกรอก tooltip ข้อความเตือน/สถานะ หน้าตั้งค่า ไดโน สนาม ตารางน้ำมัน/ไฟ อัปเดตเฟิร์มแวร์ ฯลฯ
- โหมด EN: คำอธิบายโค้ดเครื่องยนต์ (DTC) เป็นภาษาอังกฤษ · คู่มือมีหัวข้อ OpenPort และวิธีพับแผง (ไทย + อังกฤษ)
### EN
- EN mode: translated the Thai text still mixed in across the program (~580 strings) — buttons, descriptions, input boxes, tooltips, warnings/status, settings, dyno, lap timer, fuel/ignition table, firmware update and more
- EN mode: engine code (DTC) descriptions in English · the manual has the OpenPort section and how to fold panels (Thai + English)

## 1.1.30
- ค่า Honda (สแกนค่า) ไวขึ้น: ค่าเริ่มต้น "ถามก้อนทุก" = ถี่สุด · เฟิร์มแวร์ Superlink 2026.12.06a สลับถามก้อน Honda กับ OBD 1:1 (เดิมถามก้อนละ 100 ms → ค่ามาช้า/ไม่พร้อมกัน) — อัปเดตเฟิร์มแวร์ Superlink ด้วย
- บันทึก CSV / log รอบวิ่ง ถี่ได้ถึง 25 ครั้ง/วินาที (เรียลไทม์ · เดิมสูงสุด 10) ค่าเริ่มต้นบนคอม = 25 · ปรับได้ที่ตั้งค่า → บันทึก
- ตัวเลขหน้า Live Data / หน้าจูน รีเฟรช ~15 ครั้ง/วินาที (เดิม 5–7) ไม่หน่วง
- ปุ่ม MENU ย้ายไปอยู่ขวาสุดของแถบปุ่มล่าง ไม่บังหัวแผง / ปุ่มพับมุมขวาบนอีก
### EN
- Faster Honda scan values: "Ask blocks every" now defaults to fastest · Superlink firmware 2026.12.06a alternates Honda blocks with OBD 1:1 (before: one block per 100 ms → values late / out of step) — update the Superlink firmware too
- CSV / run logs up to 25 rows a second (real time · was max 10), PC default = 25 · change it under Settings → Logging
- Live Data / tune page numbers refresh ~15 times a second (was 5–7), no lag
- The MENU button moved to the right end of the bottom bar, so it no longer covers panel headers / fold buttons in the top-right corner

## 1.1.29
- หน้า Live Data: ย้ายตาราง Parameter / Min / Avg / Max ไปด้านขวา พับเก็บได้ (ปุ่ม › ที่หัวตาราง · คลิกแถบแคบเพื่อเปิด)
- หน้า Live Data: กราฟย้ายไปล่างสุด พับเก็บได้ (ปุ่ม ˅ ที่หัวกราฟ) · จำไว้ให้ครั้งหน้า
- รายการ "มีอะไรใหม่" มีทั้งภาษาไทยและอังกฤษ ขึ้นตามภาษาที่ตั้ง
### EN
- Live Data page: the Parameter / Min / Avg / Max table moved to the right and folds away (› button on its header · click the thin bar to open)
- Live Data page: the graph moved to the bottom and folds away (˅ button on its header) · remembered next time
- "What's new" list now comes in Thai and English, shown in the language you picked

## 1.1.28
- หน้าตาใหม่เป็นค่าเริ่มต้นทุกหน้า: ดำคาร์บอน + หัวข้อ/ปุ่มส้ม ตัวเลขขาว ฟอนต์ Kanit · สีในตารางคงแบบเดิม
- เอาปุ่มจานสีออกจากแถบล่าง (ยังปรับเองได้ที่ MENU → อัปเดต / log → หน้าตาโปรแกรม (ขั้นสูง))
- หน้า Live Data: แถบเลือกค่าด้านซ้ายพับเก็บได้ (ปุ่ม ‹ ที่หัวแถบ · คลิกแถบแคบเพื่อเปิด) จำไว้ให้ครั้งหน้า
- หน้าจูน AFR: พับแผงขวา (ช่องปัจจุบัน) · แผงล่าง (Tuning / Engine Protection / TPS / กราฟ) · แถบตัวเลขล่างสุด ได้ทีละส่วน → ตาราง AFR ขยายเต็มที่
### EN
- New default look on every page: carbon black + orange headers/buttons, white numbers, Kanit font · table colors unchanged
- Palette button removed from the bottom bar (still under MENU → Update / log → Appearance (advanced))
- Live Data page: the parameter list on the left folds away (‹ button on its header · click the thin bar to open) and is remembered
- AFR tune page: fold the right panel (current cell), the bottom panels (Tuning / Engine Protection / TPS / graph) and the number strip one by one → the AFR table grows to fill the page

## 1.1.27
- สาย OpenPort + K-Line (Jazz GD): แก้ค่าไม่ขึ้น / ขึ้นสลับช่อง — ไม่ init ใหม่เพราะค่าที่กล่องไม่รองรับ (init ใหม่เฉพาะตอนไม่ได้คุยเกิน 4.5 วิ) · รอคำตอบนานขึ้น
- ISO9141: ดูจากคำตอบแรกว่าไดรเวอร์ส่ง checksum มาไหม แทนการเดาทีละข้อความ
### EN
- OpenPort + K-Line (Jazz GD): fixed values not showing / landing in the wrong row — no re-init when the ECU skips an unsupported value (re-init only after 4.5 s idle) · longer reply wait
- ISO9141: learns from the first reply whether the driver includes the checksum instead of guessing per message

## 1.1.26
- สาย OpenPort / J2534: ถ้า CAN ไม่ตอบ ลองเปิดสายอีกแบบ (ID 11 บิตอย่างเดียว) ก่อนไปหา K-Line · รอคำตอบนานขึ้นตอนหาโปรโตคอล
- สาย OpenPort กับรถ K-Line (เช่น Jazz GD): รองรับ KWP แบบ 5 baud (ดู keybyte แล้วเลือกช่อง ISO9141 / ISO14230 ให้ถูก) · รอสายว่างก่อน init ใหม่ · ถามซ้ำอีกครั้งถ้าครั้งแรกเงียบ
- สาย OpenPort + K-Line: เว้นจังหวะ ≥ 60 ms ระหว่างคำถาม (ตามมาตรฐาน ISO9141) · เขียนไม่ผ่านครั้งเดียวไม่ตัดสายแล้วหาโปรโตคอลใหม่ทั้งรอบ · log 40 คำขอแรกหลังต่อติด
- แก้สายค้าง "Tactrix not found": ปิดตัวกลางรอบก่อนที่ค้างให้เอง · ปิดโปรแกรม/เชื่อมต่อใหม่ระหว่างหาโปรโตคอล ปล่อยสายเรียบร้อย
- บันทึกขั้นตอนการหาโปรโตคอลละเอียดใน log เหตุการณ์ (บรรทัด J2534:) + ฟังบัส CAN ว่ามีข้อมูลวิ่งไหม ช่วยหาสาเหตุต่อไม่ติด
### EN
- OpenPort / J2534: if CAN doesn't answer, retries with an 11-bit-only channel before trying K-Line · longer wait while detecting
- OpenPort on K-Line cars (e.g. Jazz GD): KWP 5-baud init (keybytes pick ISO9141 / ISO14230) · waits for an idle line before re-init · asks again if the first request is silent
- OpenPort + K-Line: ≥ 60 ms gap between requests (ISO9141) · a single failed write no longer drops the link and re-detects · logs the first 40 requests after connecting
- Fixed a stuck cable ("Tactrix not found"): closes a leftover bridge from the last run · closing / reconnecting during detection releases the cable cleanly
- Detailed detection steps in the event log (J2534: lines) + listens to the CAN bus to show whether data is flowing

## 1.1.25
- ใหม่: ต่อสาย Tactrix OpenPort 2.0 (J2534) ตรงเข้าคอมได้ ไม่ต้องมี Superlink — MENU → การเชื่อมต่อ → "Tactrix OpenPort 2.0 · สาย J2534"
- หาโปรโตคอลเอง: CAN 500k / 250k (11 และ 29 บิต) ไม่เจอค่อยหา K-Line (KWP / ISO9141)
- ใช้ได้ทุกหน้า: หน้าปัด กราฟ ตาราง บันทึก MegaLog Custom PID อ่าน/ลบโค้ด แรงดันแบต
- หน้าสแกนค่า Honda ใช้กับสาย OpenPort ได้ (รถ Honda CAN) · Custom PID ใส่ header 18DAxxF1 ได้
- อ่านอย่างเดียว ไม่มีคำสั่งแฟลชกล่อง · เลือกไดรเวอร์ J2534 ยี่ห้ออื่นที่ลงไว้ได้
- หน้าต่าง "มีอะไรใหม่" หลังอัปเดต + รายการของใหม่ในหน้าอัปเดต
### EN
- New: Tactrix OpenPort 2.0 (J2534) straight to the PC, no Superlink needed — MENU → Connection → "Tactrix OpenPort 2.0 · J2534 cable"
- Finds the protocol itself: CAN 500k / 250k (11 and 29-bit), then K-Line (KWP / ISO9141)
- Works on every page: dashboards, graphs, tables, logging, MegaLog, Custom PID, read/clear codes, battery voltage
- Honda scan page works with OpenPort (Honda CAN cars) · Custom PID accepts 18DAxxF1 headers
- Read-only, no ECU flashing · other installed J2534 drivers can be picked
- "What's new" window after updating + new-items list on the update page

## 1.1.15 – 1.1.24
- หน้า MegaLog · สไตล์ช่อง A–F · ธีมหน้าตา (สี / ฟอนต์ / ขนาดตัวอักษร)
- สแกนค่า Honda ครั้งเดียวเห็นทุกค่าที่อ่านได้ (Auto scan หากล่องเครื่อง MT / AT / CVT)
- โลโก้เปิดโปรแกรม Didislivelog OBD2 · ชื่อหน้าต่าง + ไอคอนใหม่
- แจ้งบันทึกรอบวิ่งเป็นการ์ดมุมขวาล่าง · แก้คำและหน้าสแกน Honda
### EN
- MegaLog page · tile styles A–F · appearance themes (colors / fonts / text size)
- Honda scan: one scan shows every readable value (auto-finds the engine ECU, MT / AT / CVT)
- Didislivelog OBD2 startup logo · new window title + icon
- Run-saved message as a bottom-right card · wording and Honda scan page fixes
