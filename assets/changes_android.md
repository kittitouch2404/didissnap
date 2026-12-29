## 1.0.80
- Didi Launcher: หน้าเกจ Didislivedata 2 แบบ (เหลือง / ขาว) มากับแอปแล้ว ไม่ต้องนำเข้าเอง · กดค้างที่เกจเพื่อเปลี่ยนค่า · ลบได้ และใส่คืนได้ในเมนูหน้าปัด
- Superlink 2026.12.29: รถเงียบชั่วครู่ (ไม่เกิน 4 วิ) ไม่ตัดแล้วไล่หาใหม่อีก · CAN หยุดเองจากสัญญาณรบกวน กู้คืนให้เอง · จดเวลา + สาเหตุไว้ใน log ปัญหา
- แก้: ไปเปิดแอปอื่นสักพักแล้วกดโฮมกลับมา แอปเริ่มใหม่เอง — ตัวจับจอค้างนับช่วงที่แอปถูกบังเป็น "จอค้าง"
- แก้: แบ่งจอแล้วหน้าปัดย่อค้าง เข็มไม่ขยับ — Android ปิดหน้าหลักทิ้งตอนเปิดแอปใหม่ในอีกฝั่ง ตอนนี้กันไว้แล้ว · ถ้าค่าหยุดจริงจะขึ้น "ค่าหยุดอัปเดต" แทนการโชว์ค่าเก่าเหมือนเป็นค่าสด แตะเพื่อเปิดใหม่ได้
- พรีเซ็ตเกียร์: เพิ่ม Civic FD 1.8 (R18) 5MT และ Civic EK / EG (B16) 5MT
- หน้าสกิน: กดค้างที่เกจ → เลือกค่าที่จะแสดงได้เอง ชื่อ / หน่วย / สเกลเปลี่ยนตาม จำแยกแต่ละช่อง (สกินที่มีช่องเลือกค่า) · นำเข้าไฟล์ธีม Torque Pro ผิด จะบอกชัดว่าคนละแบบ
- แก้: ใช้ไปสักพักแล้ว Superlink หลุดแล้วต่อเอง — จอรถตั้งนาฬิกาใหม่ (GPS / เน็ต) แล้วเวลาถอยหลัง แอปเลยหยุดบอกกล่องว่ายังอยู่ กล่องจึงหยุดส่ง · ตอนนี้จับเวลาโดยไม่ขึ้นกับนาฬิกาเครื่อง (รวมจับเวลารอบสนาม / CSV / เตือน)
- ช่องเพลง: แตะ "เปิดสิทธิ์โชว์ชื่อเพลง" แล้วมีขั้นตอนปลด "การตั้งค่าที่จำกัด" (Android 13 ขึ้นไป) พร้อมปุ่มพาไปหน้าที่ต้องกด
- บันทึกเหตุการณ์ในหน้า "เปิดอัตโนมัติ": ไม่ขึ้นว่าแรมใกล้หมดตอนแค่ถูกซ่อน · บอกเวลาที่สาย USB หลุดพร้อมสาเหตุ
- แก้: สาย USB ใช้ได้ตอนแรก แต่บิดกุญแจ / หน้าแอปถูกเปิดใหม่แล้วติด ๆ หลุด ๆ ทุก ~3 วิ — ตัวอ่านสายของหน้าเก่ายังทำงานค้างอยู่ แย่งพอร์ตกับหน้าใหม่ · ตอนนี้ปล่อยสาย (และ BLE) ของหน้าเก่าทุกครั้ง และทั้งแอปใช้สายได้ทีละตัว
- แก้: ต่อ Superlink ด้วยสาย USB แล้วติด ๆ หลุด ๆ — อ่านสายแบบเข้าคิวต่อเนื่อง (เดิมข้อมูลหายตอนหมดเวลากลางก้อน) · ไม่ขึ้น "เฟิร์มแวร์เก่า" ผิด ๆ ตอนสายส่งไม่ครบ · บอกบนจอถ้าสายส่งข้อมูลหาย / เสีย (กี่ %) และบอกว่าสายหลุดเพราะจอมองไม่เห็นบอร์ดหรืออ่านไม่ได้ พร้อมจำนวนครั้งใน 1 นาที · ไม่เปิดพอร์ตซ้ำสองรอบหลังหลุด · ควรใช้คู่กับเฟิร์มแวร์ Superlink 2026.12.27
- แก้: เลือกช่องทาง "สาย USB" แล้วแอปเด้งกลับไปหา Bluetooth BLE เอง (ค่าที่เลือกถูกอ่านกลับเป็น BLE) · ตอนใช้สาย USB หน้าการเชื่อมต่อไม่โชว์เรื่อง Bluetooth / จับคู่แล้ว และข้อความบอกสาเหตุ (ไม่เจอสาย / รอสิทธิ์ / พอร์ตไม่ตอบ) ค้างให้อ่านทัน
- โหมดเซอร์วิส → ขั้นสูง → "อัปโหลดเฟิร์มแวร์จอ CYD 2.8": เสียบสาย USB จากจอ CYD เข้าเครื่องแล้วลงโปรแกรมได้เลย (โหลดตัวล่าสุดให้ หรือเลือก .bin เอง) · ตรวจว่าไฟล์ / บอร์ดถูกรุ่น และตรวจความถูกต้องหลังเขียน
- โหมดเซอร์วิส → พรีเซ็ต Honda: การ์ดอุณหภูมิน้ำมันเกียร์ CVT (CVTF) บนสุด แตะเลือกค่าของ Jazz / Fit GK แล้วเห็นผลสดตรงนั้น
- อุณหภูมิน้ำมันเกียร์ CVT (CVTF) ของ Jazz / Fit GK: เพิ่มค่าสำเร็จรูป (กล่อง 0E · 222301) + อัตราทดจริงกับรอบพูลเลย์ในพรีเซ็ต Honda · ปุ่ม "ลองค่าที่รู้จัก" ถามกล่อง 0E และ EF ด้วย (เดิมไม่เคยถาม จึงหาไม่เจอใน GK)
- ตัวละคร 3D มีท่าทาง 12 แบบ เปิดปิดทีละท่าในโหมดเซอร์วิส → ขั้นสูง → "ท่าทางตัวละคร 3D" (มีปุ่มลองดูท่า): จับพวงมาลัย · ชูหมัดตอนเร่ง · ยกมือห้ามตอน redline · พัด/ปาดเหงื่อตอนร้อน · ชี้ช่องที่ผิดปกติ · โบกมือทัก/ลา · ท่าว่างตอนจอด · หลับ · แตะแล้วตอบสนอง · พูดพร้อมขยับมือ · ดีใจตอนทำเวลาดีขึ้น · เต้น/ใส่ไฟล์ท่า .vrma เอง
- โหมดเซอร์วิส → ขั้นสูง: ใต้สวิตช์หน้าเกจอนิเมะ มีทางลัดเลือกโมเดล 3D และตั้งค่าแต่ละหน้าได้เลย
- แก้: หน้าอนิเมะ 3D เลือกไฟล์โมเดลแล้วไม่มีอะไรเกิดขึ้น (มือถือที่ตัวเลือกไฟล์เปิดแนวตั้ง) · ไฟล์ผิดชนิดจะบอกว่าเป็นไฟล์อะไร
- หน้าเกจอนิเมะ 3D (ปกติปิด · อยู่ในสวิตช์ "หน้าเกจอนิเมะ" ในโหมดเซอร์วิส): เลือกโมเดล .vrm / .glb เอง · หายใจ กะพริบตา ผมไหว เอนตามแรงเร่ง/เบรก สีหน้าเปลี่ยนตามรถ ขยับปากตอนผู้ช่วยพูด · มุมกล้อง ครึ่งตัว/เต็มตัว/ใบหน้า · ปรับความละเอียดกับความลื่นได้ · ตัวเรนเดอร์: Google Filament (Apache-2.0)
- หน้าเกจอนิเมะ 2 แบบ (ปกติปิด · เปิดที่ โหมดเซอร์วิส → ขั้นสูง → หน้าตาเพิ่ม): ตัวละครเปลี่ยนสีหน้าตามรถ + กล่องข้อความ และหน้ามังงะ · ใส่รูปตัวละคร / ฉากหลังเองได้หมด (กดค้างที่ตัวละคร) · ลูกเล่นเลือกเปิดปิดได้: เส้นสปีด · ฉากเลื่อน · จอสั่น · กลางวัน/เย็น/กลางคืน · ตัวละครหายใจ · แถบรอบเลือกได้ 5 แบบ: วงโค้งหลังตัวละคร · หลอดพลังแบบเกม · ไฟไล่เข้ากลาง · ตัวจิ๋ววิ่ง (ใส่รูปเองได้) · ช่องสี่เหลี่ยม · ปรับสีได้ (กรอบ / แถบ / โซนแดง / ตัวเลข / พื้นช่อง) และเปลี่ยนค่าได้ทุกช่องรวมแถบ (กดค้างที่ช่อง)
- แก้: กดอัปเดตแอปแล้วหน้าติดตั้งเด้งหาย แอปเด้งกลับมาทับ (ตอนเปิด "เจอ Superlink (BLE) เปิดแอป") · สาเหตุ: ตอนแอปอยู่หน้าจอพักสแกน BLE ไว้ พอออกไปหน้าอื่นนึกว่าเพิ่งเจอ Superlink ใหม่ เลยสั่งเปิดแอปทับ · ตอนนี้ถือว่าเห็นต่อเนื่อง + ระหว่างติดตั้งอัปเดต 3 นาทีจะไม่เด้งเข้าแอปเอง (แก้อาการสลับไปแอปอื่นแล้วโดนดึงกลับด้วย)
- หน้าเกจดำส้ม + ลูกเล่น และเมนูแบบการ์ด ปกติปิดไว้ · เปิดได้ในโหมดเซอร์วิส → ขั้นสูง → หน้าตาเพิ่ม (ทดลอง)
- หน้าเกจดำส้ม (Race sweep / HUD) เพิ่มลูกเล่น เลือกเปิด/ปิดได้ทีละอย่าง (หน้าปัด → ลูกเล่นหน้าเกจดำส้ม): พื้นสนามเลื่อนตามความเร็ว · สีพื้นแดงขึ้นตามรอบ · นีออนเรืองแสง · ช่องค่ามีมิติ · ประกายที่ปลายแถบรอบ · กวาดแถบรอบตอนเปิดหน้า · ขอบจอแดงตอนถึงรอบ · เส้นความเร็วตอนเร่ง · ช่องเตือนเรืองแดงเป็นจังหวะ · มีปุ่มปิดทั้งหมดถ้าเครื่องหน่วง
- หน้าเกจใหม่ 2 แบบ โทนดำ-ส้ม: "Race sweep" (แถบรอบโค้งเป็นช่อง ๆ + ความเร็วกลาง + RPM + 6 ช่องซ้ายขวา + PEAK / TOP) และ "HUD" (แถบรอบยาวด้านบน + ความเร็วตัวใหญ่ + สเกลเลื่อนความเร็ว / รอบ + 4 ช่องล่าง) · ทุกช่องกดค้าง = เลือกค่าเอง
- เมนูแบบการ์ดเลื่อน (GAUGES / TOOLS): GAUGES = หน้าปัดทั้งหมด แตะ = ไปหน้านั้น · TOOLS = เมนูตั้งค่าเดิมทุกอัน · ปัดหรือกด « » · ปุ่มมุมขวาบนสลับกลับเป็นเมนูแบบรายการได้
- ตั้งชื่อที่โชว์ของค่าเองได้ (หน่วย (แสดงผล) → ชื่อที่โชว์ (ตั้งเอง)) — เช่น CVT TEMP → ATF TEMP · มีผลทุกหน้า: หน้าปัด · Launcher · Live data · กราฟ · ดู log · ปล่อยว่าง = กลับเป็นชื่อเดิม · ชื่อที่เคยตั้งในหน้า Live data ก็ใช้ทุกหน้าด้วย · ไฟล์ log / ค่าที่ส่งพิทยังใช้ชื่อเดิม
- พรีเซ็ต Honda: อุณหภูมิน้ำมันเกียร์ทุกตัว (13 ค่า 7 รุ่น) ใส่ CVT TEMP ได้หมด (เดิม 7 ค่าใส่ได้แค่ช่อง Custom)
- พรีเซ็ตรถ Honda (OBDb) ครบทุกค่า ทุกรุ่น: 763 ค่า 12 รุ่น (Civic · City · Jazz/Fit · HR-V · Accord · CR-V · ZR-V · CR-Z · Insight · Odyssey · Pilot) — misfire แยกสูบ · VTEC · VTC · knock · แคตร้อน · น้ำมันเกียร์ · เกียร์ปัจจุบัน · ความเร็วเพลาเกียร์ · ระดับน้ำมัน / วิ่งได้อีก · เลขไมล์ · Maintenance Minder · แรงดันเบรก · แอร์ · แบตไฮบริด ฯลฯ · ใช้เฉพาะค่าที่มีรถจริงตอบ และสูตรตรวจกับคำตอบจริงทุกตัวอย่างแล้ว · ย้ายไปอยู่ในโหมดเซอร์วิส → แท็บ "พรีเซ็ต Honda" (เลือกรุ่น · ค้นหา · กรองตามหมวด · กด + ใส่ช่องว่างถัดไป)
- Custom PID เพิ่มเป็น 12 ช่อง (เดิม 4) — ช่อง 5-12 เลือกโชว์ในหน้าปัด / Launcher / Live data / กราฟ / บันทึก log ได้ · ผ่าน Superlink ต้องอัปเดตเฟิร์มแวร์ 2026.12.25 ขึ้นไป (ตัวเก่าถามแค่ช่อง 1-4) · สูตรรองรับบิตของไบต์ท้าย ๆ เช่น {AG:1}
- Didi Launcher / Didislivelog (แอนดรอย): ย้าย "ผู้ช่วยเตือน" ไปซ่อนในโหมดเซอร์วิส (ขั้นสูง → ฟีเจอร์เพิ่ม) — ค่าเริ่ม ซ่อน ติ๊กเปิดเมื่อจะใช้
- ผู้ช่วยเตือน: รูปตัวละครใหญ่ขึ้น (เริ่ม 120 px จากเดิม 64) และปรับขนาดเองได้ 60-220 px
- ผู้ช่วยเตือน: เอาคำว่า "ผู้ช่วย" ออกจากคำพูด · เอาวงแสงเหนือรูปตัวละครออก (เหลือกรอบขาว)
- ผู้ช่วยเตือน: น้ำเสียงใหม่ "ผู้ช่วยนักเรียน (ร่าเริง)" และ "รุ่นพี่สายชิล (ง่วง ๆ)" ลงท้าย ค่ะ เรียกเราว่า "เซนเซย์" (เปลี่ยนคำเรียกได้) · กล่องข้อความธีมฟ้า-ขาว มีวงแสงเหนือตัวละคร · ปรับเสียงสูง / ต่ำได้ · แก้คำลงท้าย "นะคะ / คะ" ให้ถูก
- ใหม่: ผู้ช่วยเตือน (ทริป / เตือน → ผู้ช่วยเตือน) — พูดภาษาไทย + กล่องข้อความมุมจอ: ขับเร็วเกิน, น้ำร้อน, น้ำมันเกียร์ร้อน, ไดชาร์จไม่ชาร์จ, น้ำมันใกล้หมด, ขับนานให้พัก, จอดติดเครื่องนาน, เบรกแรง, ทักทายตอนติดรถ, สรุปทริปตอนดับรถ · เลือกน้ำเสียง (สุภาพ / เป็นกันเอง / กวน ๆ), ลงท้าย ครับ / ค่ะ, ใส่รูป / GIF ตัวละครเองได้ · ทำงานในเครื่อง ไม่ใช้เน็ต
- ใหม่: ต่อ Superlink ด้วยสาย USB เข้าจอแอนดรอยด์ (การเชื่อมต่อ → ช่องทางต่อ Superlink → สาย USB) — ไม่ต้องใช้ Bluetooth / WiFi ไม่ต้องจับคู่ · รองรับ ESP32-C3 (USB ในตัว) และบอร์ด 30 ขา (CP210x / CH340) · เสียบครั้งแรกจอถามสิทธิ์ ติ๊ก "ใช้เป็นค่าเริ่มต้น" แล้วไม่ถามอีก
- แก้หา Superlink ทาง BLE ไม่เจอบนจอจีนบางรุ่น: ตอนแอปเปิดอยู่บนจอ พักสแกน "เด้งเข้าแอปเมื่อเจอ Superlink" ไว้ก่อน (สแกนซ้อนกันทำให้ระบบปฏิเสธ รหัส 2) · บอกบนจอถ้าระบบไม่ให้สแกน
- หา Superlink ทาง BLE: สลับสแกนแบบไม่กรอง (คัดเองในแอป) สำหรับจอจีนที่ชิป Bluetooth กรองแล้วไม่เจออะไร · บอกจำนวนอุปกรณ์ Bluetooth ที่จอเห็น ให้รู้ว่าชิปสแกนได้จริงไหม
- แก้เครื่องหน่วงตอนเปิด Bluetooth แล้วหา Superlink ไม่เจอ: สแกน BLE เร็วแค่ 3 รอบแรก แล้วผ่อนเป็นโหมดประหยัด พักนานขึ้น (10 → 20 วิ) · ต่อติดแล้วกลับมาเร็วเหมือนเดิม
- การเชื่อมต่อ: บอกว่าจอมี Bluetooth ของแอนดรอยด์ / BLE ให้แอปใช้ไหม (ไอคอน Bluetooth บนแถบจอรถอาจเป็นของโมดูลโทรศัพท์คนละตัว) + ปุ่ม "เปิด Bluetooth ของระบบ" เรียกหน้าต่างเปิดของแอนดรอยด์ / หน้าตั้งค่า Bluetooth
- Didi Launcher: ช่องเพลง (หน้า Showcase) ใส่รูปหรือ GIF เป็นพื้นหลังได้ — แตะไอคอนรูปที่หัวช่องเพลง · ปรับความมืด / เปลี่ยน / เอาออกได้ · ชื่อเพลงและปุ่มเล่นยังใช้ได้ปกติ · พื้นหลังในกรอบทุกกรอบใส่ GIF ได้แล้ว (เล่นวน ไม่เบลอ หยุดเองตอนเปิดหน้าอื่นทับ)
- Didi Launcher / Didislivelog (แอนดรอย): ซ่อนจับเวลารอบสนามไว้ในโหมดเซอร์วิส (ขั้นสูง → หน้าจับเวลา → จับเวลารอบสนาม (GPS)) — ค่าเริ่ม ปิด: ไม่มีหน้าจอแข่ง (Lap Time / Predictive / Best) และหน้าจับเวลาเหลือแค่ออกตัว · ปุ่ม Lap ของ Launcher เปิดหน้าออกตัวแทน · เปิดสวิตช์แล้วกลับมาเหมือนเดิม
- ใหม่: พรีเซ็ตรถ Honda แยกรุ่นจากฐานข้อมูล OBDb (เมนู Custom PID → "พรีเซ็ตรถ Honda (OBDb)") — อุณหภูมิน้ำมันเกียร์ / เกียร์ปัจจุบัน / อุณหภูมิน้ำมันเครื่อง · บอกปีที่มีรถจริงยืนยัน + ตัวอย่างคำตอบจริงและวิธีคิด · กด + ใส่ CVT TEMP หรือช่อง Custom 1-4 แล้วเลือกเป็นค่าหลักในหน้าปัด / Launcher ได้ · ค่า CVT TEMP สำเร็จรูปเดิมบอกด้วยว่า OBDb ยืนยันรุ่นไหน · เครดิต OBDb (CC BY-SA 4.0) อยู่ท้ายเมนู Custom PID และแท็บ "เครดิตข้อมูล" ในโหมดเซอร์วิส
- Didi Launcher: เข้าโหมดเซอร์วิส (ใส่รหัส) ได้จากหน้าหลักเลย — กดค้างปุ่มตั้งค่า Launcher (ไอคอนรูปภาพ มุมบน) หรือแตะบรรทัด "DIDI LAUNCHER · เวอร์ชัน" ท้ายหน้าตั้งค่า Launcher 7 ครั้ง (เดิมต้องเข้าหน้าปัด → SETTINGS ก่อน)
- Didi Launcher: ช่องค่าที่มีรูป / GIF — ตัวเลข ชื่อ และหน่วยมีขอบดำจริงรอบตัวอักษร (เดิมเป็นเงาบาง ๆ และโดนตัดขอบตอนเปิดตัวเลขหมุน) อ่านออกบนรูปสีสด
- พรีเซ็ตหน้า Live data: บันทึก / ใช้ค่า Honda ที่เลือก (ช่อง HONDA 1-24 · รุ่น · ผลสแกน · ชื่อที่ตั้งเอง) + Custom PID + อัตราทดเกียร์ ไปด้วย → เปลี่ยนพรีเซ็ตแล้วช่องเปลี่ยนตามรถ (พรีเซ็ตเก่าต้อง "บันทึกทับ" 1 ครั้ง)
- ค่า Honda: เพิ่มแรงดันน้ำมันไดเร็กอินเจ็กชัน (ก้อน 268E · DIFP1/DIFP2 MPa) · ชุดค่าแนะนำ Civic FE / FL5 ใหม่จาก log HDS จริง (ใช้เฉพาะค่าที่ถอดได้ถูก) · เกียร์ธรรมดา Honda (เช่น FL5): ถ้าเลือกค่า NM (ความเร็วเพลาเกียร์) ไว้ จะใช้คิดเกียร์แทนรอบเครื่อง → เหยียบคลัตช์ก็ยังโชว์เกียร์ถูก
- ค่า Honda (รถ CAN) อ่านเร็วขึ้น 2-3 เท่า: ถามหลายก้อนในคำสั่งเดียวแบบ HDS (สาย J2534 ทีละ 5 ก้อน · Superlink ทีละ 3 ก้อน เฟิร์มแวร์ 2026.12.23c) · กล่องไม่รับก็ถอยกลับไปถามทีละก้อนเอง
- ใหม่: ดักฟังบัส CAN ผ่าน Superlink (เมนู รถ → ดักฟังบัส CAN · เฟิร์มแวร์ 2026.12.23) — ฟังอย่างเดียว ไม่ส่งอะไรออกบัส · โหมดข้อความวินิจฉัย: ใช้คู่กับ HDS + MVCI ที่เสียบพร้อมกัน แล้วบันทึกเป็นไฟล์ เปิดวิเคราะห์ / ตั้งเป็น Custom PID ได้ (มือถือก็ได้) · โหมดทุก ID: หาไฟเลี้ยว / ประตู (ไบต์ที่เพิ่งเปลี่ยนเป็นสีส้ม)
- Superlink (เฟิร์มแวร์ 2026.12.23 ขึ้นไป): ค่าเทอร์โบ / DI (บูส เวสต์เกต รางหัวฉีด ฯลฯ) Superlink ถามเองในรอบปกติ ไม่ต้องตั้ง Custom PID
- ค่าเทอร์โบ / ไดเร็กอินเจ็กชัน (BOOST CMD / BOOST ACT / WG CMD / WG POS / RAIL PRESS / RAIL ABS / TURBO IN / ETHANOL / TQ) อ่านเป็นค่าปกติแล้ว (ELM327 / สาย J2534) เร็วกว่า Custom PID · บูสอ่านรอบเว้นรอบ · ช่อง Custom ที่ตั้งค่าเหล่านี้ไว้เดิมจะได้ค่าเร็วขึ้นเองโดยไม่ต้องตั้งใหม่ · เลือกใส่ช่องหน้าปัดได้ (ขึ้นเมื่อรถตอบจริง)
- ค่า Honda: MAP / บูส บนเครื่องเทอร์โบรุ่นใหม่ (Civic FE/FL 1.5T ฯลฯ) เดิมเป็น 0 / −1 bar ตลอด → ใช้ MAP ละเอียดจากกล่องแทน (เทียบกับคำตอบจริงของ Civic 2022–2024 / City 2023 แล้ว)
- หน้า "ค่าที่หาเจอทั้งหมด" (เดิม ค่า OBD2 ทั้งหมด): โชว์เฉพาะค่าที่รถตอบจริง แยก 2 หัวข้อ — ค่า OBD2 มาตรฐาน / ค่าอื่นที่หาเจอ (แบต, AFR, Honda, Custom PID, CVT, Wideband, กล่องแต่ง) · Superlink: ถ้ารถไม่ตอบรายการ PID จะสแกนหาเองทีละตัว แล้วจำไว้ตามรถแต่ละคัน · มีปุ่มสแกนใหม่
- Didi Launcher: กดปุ่มโฮมของจอแล้วกลับหน้าหลักได้จริง (เดิมสัญญาณปุ่มโฮมส่งต่อมาไม่ครบ เลยไม่ทำงาน)
- Lap tach: เข็มแบบใบมีดนูนมีเงา + หางเข็มตอนเร่ง · ขีดสลักติดไฟตามรอบ · ตัวเลขใกล้เข็มขยาย · แถบรอบเป็นหลอดไล่สี · ขีดค้างรอบสูงสุดเป็นสามเหลี่ยมนูน
- หน้าเกจใหม่ Lap tach (เกจสนาม): เกียร์ตัวใหญ่ · แถบรอบเปลี่ยนสี/กะพริบใกล้รอบตัด · เวลารอบปัจจุบัน / เร็วสุด / คาดการณ์ · แถบ delta · ทำรอบใหม่ขึ้นป้ายเวลา (ทำลายสถิติ = BEST LAP สีทอง)
- Superlink (เฟิร์มแวร์ 2026.12.22): จำรถแต่ละคันด้วย VIN (รถเก่าไม่มี VIN = จำจากชนิดการเชื่อมต่อ) — คันที่รู้จักแล้วใช้ค่าที่เรียนรู้ไว้ทันที ต่อเร็วขึ้น · ย้ายไปคันใหม่ = เรียนรู้ใหม่เอง 1 นาที · ดู/สแกนใหม่ได้ที่ ตั้งค่า → แหล่งข้อมูล
- ELM327: ค่าที่อ่านพลาดช่วงแรก (เช่น น้ำ/แบต ตอนเพิ่งต่อ) ไม่ถูกทิ้งถาวรแล้ว จะลองใหม่เองทุก 10 วิ — ไม่ต้องเข้าหน้ารวม OBD2 ก่อนค่าถึงจะขึ้น
- หน้า Center tach และ Twin dial: ใส่ชื่อ Didislivedata (ฟอนต์ Orbitron)
- หน้าเกจใหม่ 2 หน้า: Twin dial (เกจรอบ + เกจความเร็วคู่ ขอบโลหะ + 8 ช่อง) และ Six arc (6 เกจครึ่งวง) · เปิดได้ที่ตั้งค่า → หน้าปัด · กดค้างที่ช่องเลือกค่าเองได้
- หน้าเกจกลาง (center): แสงเงาใหม่ ช่องค่านูน ขอบโลหะ เงาเข็ม กระจกสะท้อน · เปิดหน้าแล้วเข็มกวาด · ขีดค้างรอบสูงสุด 3 วิ · โซนแดงสว่างขึ้นเมื่อใกล้รอบเปลี่ยนเกียร์
- Didi Launcher: กดปุ่มโฮมของจอแล้วกลับหน้าหลักได้เลย (เดิมต้องกดย้อนกลับ)
- Didi Launcher: ชื่อเพลงยาวเกินช่องจะเลื่อนให้อ่านได้ครบ · ช่องเพลงเล็กย้ายปุ่มลงแถวล่าง ชื่อเพลงได้เต็มแถว
- Didi Launcher: เลขเวอร์ชันครบ 50 ขึ้นเลขกลาง (build 50 = 1.1.0, 53 = 1.1.3)
- Didi Launcher: แก้ GIF หน้าแรกเดี๋ยวเล่นเดี๋ยวค้าง (หลังกลับจากหน้าเกจ GIF ค้างนิ่งนานจนกว่าจะกดที่รูป)
- Didi Launcher: แก้จอค้างตอนนาทีที่ 10 — ต้นเหตุคือที่เก็บกราฟย้อนหลัง 10 นาที พอเต็มแล้วเครื่องต้องเลื่อนข้อมูลทั้งก้อน 20 ครั้งต่อวินาที (จอรถทำไม่ทัน) ตอนนี้ตัดทีเดียวทุก 1 นาทีแทน
- Didi Launcher: ค้างแล้วเริ่มแอปใหม่เร็วขึ้น (10 วิ จากเดิม 15 วิ) และถ้ามีเพลงเล่นอยู่ก่อนค้าง จะสั่งให้เล่นต่อเองหลังเปิดกลับมา
- Didi Launcher: log จดละเอียดขึ้นทุก 1 นาที (ไฟล์/เธรดที่เปิดค้าง) เพื่อหาต้นเหตุจอค้างตอน ~10 นาที
- Didi Launcher: ปิดแสงเรืองแบบเบลอบนหน้าปัดเป็นค่าเริ่ม (ตั้งค่า → จอค้าง / กราฟิก → "แสงเรืองบนหน้าปัด") — ภาพเบลอที่สร้างใหม่ทุกเฟรมสะสมในชิปกราฟิกจนจอค้าง ~10 นาที · แคชชิปกราฟิกเหลือ 32 MB
- Didi Launcher: หน้าปัดหน้าโฮมวาดไม่เกิน 30 ภาพ/วิ (เดิม 60 ตลอดเวลา) · โหมดประหยัดกราฟิก 15 ภาพ/วิ + ปิดแสงเรือง
- Didi Launcher: ดับรถ/จอดับ ไม่นับเป็นจอค้างแล้ว (เดิมจอดทิ้งไว้ แล้วรีสตาร์ทแอปเองตอนกลับมา) · log แรมแยกส่วนกราฟิก / native
- Didi Launcher ลดงานวาดภาพ (จอค้าง): รูปพื้นหลังเบลอครั้งเดียวแล้วเก็บไว้ (เดิมเบลอใหม่ทุกเฟรม) · พื้นหลังวาดแยกชั้นไม่วาดซ้ำ · GIF หน้าโฮมเปลี่ยนภาพไม่เกิน ~15 ครั้ง/วิ
- Didi Launcher ตั้งค่า → "จอค้าง / กราฟิก": โหมดประหยัดกราฟิก (หยุด GIF ทุกหน้า + พื้นหลังสีเรียบ) · โหมดวาดภาพสำรอง (TextureView มีผลหลังเปิดแอปใหม่)
- ELM327: อ่านค่าน้ำ/อากาศเข้าแบบ PID 67/68 (Honda รุ่นใหม่ CAN 29 บิต เช่น City 1.0 Turbo / Civic 1.5T ที่ไม่มี PID 05/0F)
- อัปเดตเฟิร์มแวร์ Superlink: แก้ขึ้น timeout กลางทาง (พักจังหวะตอน Superlink ส่งสถานะ + ลองใหม่เองสูงสุด 3 รอบ)
- Didi Launcher: ถ้าจอค้างกดไม่ได้นานเกิน 15 วิ แอปจะเริ่มใหม่เองอัตโนมัติ (ไม่ต้องปัดแอปทิ้งเอง) และจดลง log
- แก้แอปพังเองตอน GPS ของเครื่องปิด/เปิด บน Android 9 (จอรถ)
- Didi Launcher: หน้ารูปพื้นหลังที่เป็น GIF ถอดภาพครั้งเดียวที่ 640 px แล้ววนเล่น ไม่ถอดใหม่ทุกรอบ
- Didi Launcher: ถ้าแอปเด้งออกไปเอง เปิดรอบหน้าจะลง log ว่าหายไปตอนกี่โมง อยู่หน้าไหน แรมเหลือเท่าไร + error ที่เจอก่อนแอปหาย
- Didi Launcher จอค้างตอนเปิดหน้า GIF พื้นหลังเต็มจอ: ถอดภาพแค่ 640 px · เปลี่ยนเฟรมไม่เกิน ~15 ครั้ง/วิ · แคชภาพในชิปกราฟิกใหญ่ขึ้น · ตัวจับจอค้างจดชื่อหน้าที่เปิดอยู่ด้วย
- Didi Launcher: ใช้ตัววาดภาพแบบเก่า (Skia) แทน Impeller — กันจอนิ่ง/กดไม่ติดบนจอติดรถชิปกราฟิกรุ่นเก่า
- ตัวจับจอค้าง: จับ "จอไม่วาดภาพใหม่" ได้ด้วย (โค้ดยังทำงานแต่ภาพนิ่ง กดไม่ติด) · บันทึกลง Download รวมบันทึกเหตุการณ์ไว้หัวไฟล์ · บันทึกเหตุการณ์เก็บ 150 บรรทัด
- Telemetry (ส่งค่าสดไปพิท) ปิดเองทุกครั้งที่เปิดแอปใหม่ — จะใช้ค่อยกดเปิดในเมนู Telemetry
- Didi Launcher ค้าง/กดไม่ติด: หน้าหลักไม่วาดใหม่ตอนถูกหน้าอื่นบัง (เมนู / หน้าปัด) หรืออยู่เบื้องหลัง · แปลงไอคอนนำทาง Google Maps ในเธรดแยก (เดิมทำบนเธรดหลักทุกครั้งที่ Maps อัปเดต)
- log ไม่จดสถานะการเชื่อมต่อซ้ำทุกวินาทีตอนแค่อัตรา x/s เปลี่ยน (ไฟล์ log เล็กลงมาก อ่านปัญหาง่ายขึ้น)
- ตัวจับจอค้าง: ระบบแอป / หน้าจอแอปไม่ตอบเกิน 6-8 วิ → จดลงบันทึกเหตุการณ์ (หน้าเปิดอัตโนมัติ) พร้อมแรมว่าง / แรมที่แอปใช้ · ปิดแอปเปิดใหม่ก็ยังอยู่ · error เขียนลงไฟล์ log ทันที
- Didi Launcher: ไม่อยู่ในรายการแอปล่าสุดแล้ว — กด "ล้างทั้งหมด" (CLEAR ALL) แอปจะไม่ถูกปิดไปด้วย
- Didi Launcher: กดปุ่ม Home ข้างจอแล้วแอปเริ่มใหม่ทั้งชุด (กินแรมซ้ำ) — ปุ่ม Home ผ่านทางเข้าตัวกลาง แล้วเรียกหน้าเดิมขึ้นมา ไม่สร้างใหม่ · ครั้งแรกหลังอัปเดต ถ้าจอถามว่าใช้แอปไหนเป็นหน้าหลัก ให้เลือก Didi Launcher → ทุกครั้ง
- มือถือต่อ-หลุด Bluetooth กับจอทุก ~30 วิ → แอปไม่ปลุกตัวเอง / จด log ซ้ำแล้ว (ปลุกเฉพาะตอน service ไม่ทำงาน)
- Didi Launcher: แก้แอปซ้อน 2 หน้า (มีแอป 2 ชุดในแรมพร้อมกัน → แรมหมด) — เปิดหน้าใหม่แล้วปิดหน้าเก่าที่ซ้อนอยู่ทิ้งทันที
- Didi Launcher: สลับกันใช้แรม — เปิดหน้าเต็มจออื่น (หน้าปัด / เมนู / จับเวลา / แกลเลอรี) = คืนแรมรูป / GIF / แผนที่ของหน้าหลัก กลับมาค่อยโหลดใหม่ · ทุก 2 นาทีคืนแรมรูปที่ไม่ได้โชว์ · แคชรูปไม่เกิน 40 MB
- Superlink หลุดกลางทางแล้วต่อกลับเอง ค่าเพี้ยน/ค้าง — ตอนนี้หลุดแล้วต่อใหม่แบบเริ่มจากศูนย์ (เหมือนกดยกเลิกแล้วเชื่อมต่อใหม่) · ต่ออยู่แต่ค่ารถหยุดเกิน 8 วิ = ต่อใหม่เอง · บันทึกลง log
- Didi Launcher: เปิดค้างไว้สักพักแล้วแอปเด้ง (GIF หลายไฟล์ในหน้าหลักกินแรม) — งบแรม GIF นับรวมตัวที่โชว์อยู่ด้วย · รูปในช่องค่าไฟล์ละไม่เกิน ~5MB · แรมใกล้เต็ม = คืนแรมทันที · บันทึกแรมว่าง/แรม GIF ลง log ทุก 5 นาที
- หน้า Live Data: เลือกขนาดช่องได้ (ไอคอนจานสี → ขนาดช่อง) ใหญ่ / กลาง / เล็กมีชื่อกำกับ / แถวรายการ — โทรศัพท์เห็นได้หลายค่าในจอเดียว · กดค้างที่ช่องยังเปลี่ยนค่า/ชื่อ/สีได้เหมือนเดิม
- Didi Launcher: ใส่ GIF ใหญ่ในหน้าปัด GIF แล้วจอค้างทั้งจอ — อ่านไฟล์ฝั่ง native ไม่ก๊อปทั้งไฟล์เข้าแรม · จอรถถอดภาพไม่เกิน 960 px งบแรม GIF เล็กลง · เปิดหน้าปัดเต็มแล้วคืนแรมรูป/GIF ของหน้าหลักก่อน · บันทึกขนาด/จำนวนเฟรม GIF ลง log
- เปลี่ยนชื่อแอปเป็น Didisdashboard (สำหรับโทรศัพท์) · อัปเดตทับได้ ค่าตั้งไม่หาย · ตัดจอแข่งจับเวลารอบ / จับเวลารอบสนาม GPS / เมนูจอ ESP32 (ใช้ใน Didislivelog / Didi Launcher / Windows)
- หน้าปัดทุกหน้า: กดค้างที่ช่องค่า = เลือกค่าที่จะแสดง (RACE · ROUND · SWEEP · ARC · YELLOW · BARS · RED STRIPE · ECU · CENTER · รูปพื้นหลัง) รวมตัวเลขใหญ่ (ความเร็ว/รอบ) · จำแยกแต่ละหน้า · มีปุ่ม "ค่าเดิมของหน้า" · หน้าจอแข่ง/AiM กดค้างได้ด้วย
- เลือกรูปทุกที่ใช้แกลเลอรีในแอป: หน้า GIF (เลือก GIF), รูปพื้นหลังหน้าปัด, รูปจอ ESP32, พื้นหลังหน้าหลัก/ในกรอบ — แตะรูปเดียว = เลือกเลย
- เพิ่มรูป (ช่องรูป / รูปในช่องค่า): แกลเลอรีในแอป — ขอสิทธิ์รูปภาพครั้งเดียว แล้วเลือกรูป/GIF ในเครื่องได้เลย แยกตามโฟลเดอร์ แตะเลือกหลายรูปตามลำดับ (ไม่ต้องพึ่งตัวเลือกไฟล์ของจอ)
- แก้กดเพิ่มรูป/เลือกไฟล์แล้วไม่ขึ้นบนจอบางรุ่น: ตัวเลือกไฟล์ของระบบใช้ไม่ได้ → เปิดแบบแกลเลอรี/ตัวจัดการไฟล์แทนให้เอง · บันทึกผลลง log
- Superlink: เลือกได้ว่าจะต่อฮอตสปอตมือถือ หรือให้ Superlink ปล่อย WiFi เอง (จอ/คอมต่อ WiFi ของ Superlink ตรง 192.168.4.1 · ต่อได้ 4 เครื่อง) · ต้องอัปเดตเฟิร์มแวร์ Superlink
- Didi Launcher: รูป / GIF ในช่องค่า — นำเข้าชุดรูปครั้งเดียว · แจกท่าให้ทุกช่องอัตโนมัติ · ตั้งทีละช่อง (กดค้าง → รูปในช่อง) · เปลี่ยนท่าตามสถานะ (อันตราย / ระวัง / WARM UP) · เลือกเปิด/ปิดแต่ละอย่างได้ · GIF เล่นตามจังหวะไฟล์ ภาพพิกเซลคมไม่เบลอ
- Didi Launcher: ลูกเล่นเกจ 6 อย่าง (ไฟเปลี่ยนเกียร์รอบวง · เข็มกวาด · หางเข็มเรืองแสง · ขีดค่าสูงสุดค้าง · ขอบเต้นแดง · เลขเกียร์) + ลูกเล่นช่องค่า 6 อย่าง (เตือนด้วยสี · กราฟจาง ๆ · ตัวเลขหมุน · แถบสี + WARM UP · ต่ำสุด/สูงสุด · แตะพลิกเป็นกราฟ) ใช้ได้กับเกจทุกแบบ · เปิด/ปิดแยกที่ตั้งค่าหน้าหลัก
- Didi Launcher: แถบแอปซ้ายไม่มีชื่อใต้ไอคอน · ทุกปุ่มรวมปุ่ม + เป็นกรอบ 76×76 เท่ากัน ไอคอนใหญ่ขึ้น
- Didi Launcher: เช็กว่าเป็นหน้าหลักถาวรหรือยัง · ถ้ายัง ขึ้นป้าย "ตั้งเป็นหน้าหลักถาวร" (Android 10+ ใช้กล่องยืนยันของระบบ จำถาวร) แก้ระบบถามเลือกหน้าหลักทุกครั้งที่บิดกุญแจ · บันทึกสถานะลง log
- Didi Launcher (Showcase): ช่องรูปใหญ่สลับเป็นแผนที่ได้ด้วย (กดค้าง → สลับช่องนี้เป็นแผนที่)
- Didi Launcher: แก้โลโก้/เสียงบิดกุญแจไม่ขึ้นตอนสตาร์ทรถ (จอที่หลับตอนดับรถ) · ข้ามเฉพาะตอนระบบเปิดหน้าหลักใหม่ระหว่างใช้งาน
- คู่มือ: แก้ทางเข้าเมนูที่เปลี่ยนไปแล้ว (Custom PID · โลโก้ / เสียง · อัปเดต / log) · เพิ่มการเชื่อมต่อ · หน้า Record · เครื่องมือ (DTC / สแกน Honda / จอ ESP32) · หน้ารูปพื้นหลัง · ขนาดรูป GIF หน้าปัด · Didi Launcher (หน้าหลัก / เพลง / แผนที่ / ขนาดรูปทุกช่อง)
- Didi Launcher: ปุ่มแอปแถบซ้ายขนาดเท่ากันทุกปุ่ม (กรอบ 76×76 · ไอคอนเท่ากัน)
- Didi Launcher: บอกขนาดรูปที่พอดีแต่ละช่องในหน้าจัดการภาพ + คู่มือ · ช่องใหญ่ถอดภาพตามขนาดจริง (คมขึ้น)
- Didi Launcher: ช่องแผนที่โชว์ทางเลี้ยวถัดไปจาก Google Maps ตอนนำทาง (ลูกศร · คำสั่ง · เวลาถึง) · แตะ = กลับไปหน้า Google Maps
- เสียงบิดกุญแจ/คลิปเปิดเครื่อง เล่นทับเพลงได้ ไม่แย่งเสียงจนแอปเพลง (Spotify ฯลฯ) หยุด · Didi Launcher ถูกเปิดใหม่ระหว่างใช้งาน = ไม่เล่นเสียงบิดกุญแจซ้ำ
- Didi Launcher: ใช้แรมน้อยลงอีก (GIF/ภาพ/แผนที่) กันระบบปิดแอปเพลงที่เล่นอยู่ · บันทึกแรมเครื่อง + สาเหตุที่แอปถูกปิดครั้งก่อนลง log
- Didi Launcher: ไปแอปอื่นแล้วคืนแรม (GIF/ภาพ/แผนที่) ระบบไม่ปิดหน้าหลักทิ้ง · ถ้าถูกปิดแล้วเปิดใหม่ เข้าหน้าหลักทันที ไม่เล่นโลโก้เปิดเครื่องซ้ำ
- Didi Launcher (Showcase): ช่องเล็กล่างซ้ายสลับเป็นแผนที่ได้ (ตำแหน่งรถจาก GPS · ซูม +/− · แตะ = เปิดแอปแผนที่ · กดค้าง = เลือกแบบแผนที่/กลับเป็น GIF)
- Didi Launcher: ช่องเพลงเลือกแอปเพลงได้ ปุ่มเล่น/ถัดไป/ก่อนหน้าสั่งแอปนั้นตรง ๆ แม้ยังไม่ได้เปิด (ไม่ติดก็เปิดแอปให้)
- อัปเดตในแอป: โหลดไฟล์ไม่กินแรม (เขียนลงเครื่องทันที) ไม่เด้งตอนใกล้เสร็จ · ถ้าหลุดกลางทาง กดอีกครั้งโหลดต่อจากเดิม ไม่ต้องเริ่ม 0% · คืนแรมแคชภาพก่อนโหลด
- Didi Launcher: ช่องภาพ GIF ถอดครั้งเดียวแล้วจำทุกเฟรมไว้ (เดิมถอดใหม่ทุกรอบที่วน) ลื่นขึ้น กินเครื่องน้อยลง · สลับภาพไปมาไม่ต้องโหลดใหม่
- Didi Launcher: ปุ่ม Lap ไปหน้าจับเวลารอบ (สนาม GPS) ทันที
- หน้า GIF ลื่นขึ้น: GIF ยาว (สูงสุด 240 เฟรม) เก็บทุกเฟรมในแรม (ย่อความละเอียดลงได้ถึง 55% ให้พอดี) ไม่ต้องถอดระหว่างเล่น · GIF ที่ใหญ่เกินจริง ๆ ถอดล่วงหน้า 3 เฟรม ไม่ค้างเป็นช่วง ๆ
- สแกนค่า Honda: ปุ่ม "หยุดสแกน" ระหว่างสแกน — Superlink เลิกไล่ก้อนทันที ค่าบนจอกลับมาไวเหมือนเดิม (ใช้ผลสแกนเดิม)
- แอปใหม่ Didislivelog_T (รถ Toyota): ใช้งานเหมือน Didislivelog ทุกอย่าง (จับเวลารอบ GPS · พิท/Live · Live Data · จอแข่ง · OBD2 มาตรฐานผ่าน Superlink CAN / K-Line) · ไม่มีเมนูสแกนค่า Honda · ลงคู่กับ Didislivelog ได้ (ไอคอนมีป้าย T)
- Didi Launcher: ธีม Showcase — แถบแอปซ้าย · กรอบรูป/GIF ใหญ่ · เกจเข็มที่เลือกไว้ · เพลง/แอปใช้ประจำ · ค่ารถ 6 ช่องพร้อมสัญลักษณ์ · แถบแอปซ้ายเพิ่ม/ลบ/เรียงเองได้ (ค่าเริ่มต้น หน้าปัด · แผนที่ · ตั้งค่า) · ค่ารถเพิ่ม/ลบได้ 1–6 ช่อง · คำแนะนำโชว์ 30 วิแล้วจาง · กรอบรูปเล็กข้างเพลง (ชุดภาพแยก) · ลายเซ็นใต้เกจ เลือกฟอนต์ได้
- Didi Launcher: เปิดเมนู "สแกนค่า Honda" (รวมสแกน Honda K-Line ทดลอง) ผ่าน Superlink เหมือน Didislivelog
- จับเวลารอบ: สีเส้นบนแผนที่สนามกลับด้าน แดง = ช้า · ฟ้า = เร็ว
- Telemetry: ส่งชื่อสนามและเวลาเริ่ม session ให้หน้าพิท (โชว์ชื่อสนาม + Total time)
- Didi Launcher: ธีมหน้าปัดใหม่ 3 แบบ (Cockpit · Arc band · Night minimal) · สัญลักษณ์ค่าแบบไฟหน้าปัด สีเปลี่ยนตามค่า · พื้นหลังแยกทีละกรอบ (คาร์บอน · อะลูมิเนียม · รังผึ้ง · รูปของฉัน)
- จับเวลารอบ: เพิ่มสนามสำเร็จรูป 4 สนาม (ช้าง บุรีรัมย์ · แก่งกระจาน · Thailand Circuit · พีระ) — ไม่ต้องตั้งเส้นสตาร์ตเอง · ทิศเส้นเรียนจากรอบแรก
- เจอสนามแล้วเริ่มเอง: วิ่งผ่านเส้นสตาร์ตที่ ≥ 40 กม./ชม. = เริ่มจับเวลารอบทันที (ช้ากว่านั้น เช่น ขับในพิท/ลานจอด ไม่เริ่ม)
- ตั้งค่า Telemetry: ปุ่มรูปตาดูรหัส · เตือนเมื่อพิมพ์ตอนแป้นเป็นภาษาไทย
- ตั้งค่า Telemetry: ปุ่มลัด EMQX (เติมที่อยู่ + พอร์ต 8883 ให้)
- Telemetry: เพิ่มเซิร์ฟเวอร์ flespi (ฟรี) และ NETPIE (เซิร์ฟเวอร์ในไทย · ช่อง Client ID) · ปุ่มลัดเลือกเซิร์ฟเวอร์ + วิธีตั้งค่าเฉพาะแต่ละเจ้า
- Telemetry: ใช้เซิร์ฟเวอร์ HiveMQ Cloud ได้ (MQTT 3.1.1) · ใช้ HiveMQ/เซิร์ฟเวอร์เอง ส่งได้ถึง 10 ครั้ง/วินาที (EMQX Serverless จำกัด 6)
- Telemetry ในรถ: ส่งค่าสดไม่เกิน 6 ครั้ง/วินาที — EMQX Cloud Serverless จำกัดรถ 1 คันส่งได้ 10 ข้อความ/วินาที เกินแล้ว broker ชะลอ ทำให้ดีเลย์ที่พิทสะสม
- Telemetry ในรถ: วัดความช้าของเน็ตเองทุก 1 วินาที → เน็ตช้าลดความถี่ส่งอัตโนมัติ (ดีเลย์ที่พิทไม่สะสมเป็น 10+ วินาที) · เน็ตกลับมาเร็วก็ส่งถี่ตามเดิม
- กด START จับเวลา (ในรถ หรือพิทสั่ง) = เปิด REC บันทึก CSV ไปด้วย · STOP = ปิด REC (ถ้าเปิดเพราะ START)
- หน้าตั้งค่า: หัวข้อสีส้มกดพับ/กางได้ (จำไว้ข้ามการปิดแอป) ไม่ต้องเลื่อนไกล
- ธีม HTS Blue เปลี่ยนชื่อเป็น Racing Blue
- Telemetry ในรถ: เน็ต 4G หลุดแล้วต่อใหม่ภายในประมาณ 5–8 วินาที (เดิม 20–40 วินาที) · โหลดเฟิร์มแวร์ Superlink ทนเน็ตช้า (รอนานขึ้น + ลองใหม่เอง 3 รอบ)
- Didi Launcher: เกจเข็มใหม่ 4 แบบ A Crimson Fill · B Night Blue · C Carbon Sport · D Halo Ring (ความเร็วกลางเกจ · แสงเรือง · เงาเข็ม) · ทุกเกจกวาดเข็มตอนเปิด/กลับหน้าหลัก
- Didi Launcher: คำอธิบายวิธีใช้โชว์ 30 วินาทีแล้วจางหาย · "DESIGN BY DIDISSNAP." (ฟอนต์ Orbitron) · ช่องแอปใช้ประจำสลับเป็นช่องเพลงเล็ก (กลับ · เล่น · ถัดไป) · โชว์ชื่อเพลงที่กำลังเล่น (เปิดสิทธิ์เข้าถึงการแจ้งเตือนครั้งแรก)
- Didi Launcher: โลโก้ใหม่ (แบบ Didislivelog เส้นกราฟสีแดง) · "Design by didis" ในแผงหน้าปัด · สวิตช์ภาษาอังกฤษในตั้งค่า Launcher (แปลครบทุกข้อความ + วันที่)
- รับคำสั่ง "รีเซ็ต Superlink" จากหน้าพิท (Superlink รีสตาร์ต + แอปต่อใหม่เอง · เฟิร์มแวร์ 2026.12.11)
- Didi Launcher: แก้หน้าปัดหน้าหลักไม่วาดทุกเฟรม (ตัวนับเฟรมไม่เคยเริ่ม → เดิมวาดแค่ 10 ครั้ง/วิ) ตอนนี้วาดเต็มเฟรมจอ
- Didi Launcher: เกจเข็มวาดหน้าปัดครั้งเดียวแล้วเก็บไว้ (ทุกเฟรมวาดแค่เข็ม เบาลงมาก) · เข็มตอบสนองไวขึ้น · ตัววัด FPS ในตั้งค่า Launcher
- Didi Launcher: สไตล์แผง 4 แบบ (เรียบ · กระจกฝ้า · นูน-จม · ขอบไฟนีออนเรืองตามรอบ กะพริบที่เรดไลน์) เลือกที่ปุ่มรูปภาพมุมขวาบน · ปุ่มแถวล่างยุบเวลากด
- Didi Launcher: เข็มลื่นแบบหน้าเกจ Didissnap (สปริงก้าวตามเฟรมจอจริง ไม่เดาล่วงหน้า เข็มไม่สั่น) · หน้าปัดย่อ (แบ่งจอ) วาดเข็มทุกเฟรม
- Didi Launcher: เกจเข็มใหม่ 4 แบบ (คลาสสิก · ส้มกลางคืน · สปอร์ต · แถบขาว) ขีดละเอียด โซนแดงตามเรดไลน์ เลือกได้ที่กดค้างเกจ
- Didi Launcher: หน้าปัดย่อเดาค่าระหว่างรอบอ่านแบบหน้าปัด Didissnap (K-Line ไม่หน่วง เข็ม/ตัวเลขวิ่งลื่นทุกเฟรม)
- Didi Launcher: การ์ด GIF ลื่นขึ้น (พื้นหลังไม่วาดใหม่ทุกเฟรม · ถอดรหัสภาพขนาดพอดีการ์ด) · เปลี่ยนภาพแบบค่อย ๆ จาง ไม่กะพริบ
- Didi Launcher: การ์ดเพลงเปลี่ยนเป็นการ์ดภาพ GIF ได้ (ปุ่ม "ภาพ GIF") ใส่ได้หลายภาพ เลือกหลายไฟล์ทีเดียว เล่นสุ่ม/เรียง เปลี่ยนภาพทุก 10 วิ–5 นาที แตะ = ภาพถัดไป กดค้าง = จัดการภาพ · ไฟล์เก็บในแอป
- Didi Launcher: เลือกพื้นหลังได้ 5 แบบ (ดำสนิท · ไล่สีเข้ม · คาร์บอน · กริดเทคนิค · รูปของฉันแบบเบลอ ปรับความมืดได้) ที่ปุ่มรูปภาพมุมขวาบน
- Didi Launcher: ปุ่ม "แบ่งจอ" เปิดหน้าปัดย่อ (หน้าต่างแยก ย่อลงช่องแบ่งจอได้ ใช้คู่กับ YouTube/แผนที่) · มีไอคอน "Didi หน้าปัดย่อ" ให้เลือกในจอแบ่ง
- Didi Launcher: มีหน้าเปิดตอนเปิดเครื่องแล้ว (โลโก้สุ่ม / คลิปเปิด / โลโก้ของฉัน ตามที่ตั้งใน "หน้าเปิด") แล้วค่อยเข้าหน้าหลัก · กดปุ่ม Home ทีหลังไม่เล่นซ้ำ
- Didi Launcher: เอาหน้าปัด เกจกลมมีเข็ม · Sweep · Yellow box · Bar graph ออก
### EN
- Didi Launcher: 3 new dash themes (Cockpit · Arc band · Night minimal) · dash-light value symbols that change color with the value · per-panel backgrounds (carbon · aluminium · honeycomb · my photo)
- Lap timer: 4 built-in tracks (Chang Buriram · Kaeng Krachan · Thailand Circuit · Bira) — no need to set the start line; direction learned on the first lap
- Auto start: crossing the start line at ≥ 40 km/h starts lap timing right away (slower, e.g. pit/paddock, doesn't)
- Telemetry settings: eye button to reveal password · warns about Thai-keyboard input
- Telemetry settings: EMQX quick button (fills address + port 8883)
- Telemetry: added flespi (free) and NETPIE (servers in Thailand, Client ID field) · quick server buttons with per-server setup help
- Telemetry: works with HiveMQ Cloud (MQTT 3.1.1) · with HiveMQ/self-hosted brokers up to 10 sends/s (EMQX Serverless capped at 6)
- In-car telemetry: live data capped at 6 messages/s — EMQX Cloud Serverless allows 10 messages/s per client; exceeding it throttles the car and builds up pit delay
- In-car telemetry: measures network lag every second and lowers the send rate on slow 4G so pit delay doesn't build up to 10+ s; returns to full rate when the network recovers
- Pressing START for lap timing (in car or from pit) also turns on CSV REC; STOP turns it off (if START turned it on)
- Settings: orange section headers can be tapped to fold/unfold (remembered) — less scrolling
- Theme "HTS Blue" renamed to "Racing Blue"
- In-car telemetry: reconnects within about 5–8 s after a 4G drop (was 20–40 s) · Superlink firmware download tolerates slow networks (longer wait + 3 automatic retries)
- Didi Launcher: 4 new needle gauges A Crimson Fill · B Night Blue · C Carbon Sport · D Halo Ring (speed in the center, glow, needle shadow) · needle sweep on open/return home
- Didi Launcher: usage hints fade out after 30 s · "DESIGN BY DIDISSNAP." (Orbitron) · favorites card can switch to a mini music card (prev · play · next) · shows the playing song title (grant notification access once)
- Didi Launcher: new red-graph logo · "Design by didis" on the dash panel · English switch in Launcher settings (all text + date)
- Accepts "Reset Superlink" from the pit page (Superlink restarts, app reconnects; firmware 2026.12.11)
- Didi Launcher: fixed the home dash only redrawing 10 times/s (frame ticker never started); now redraws every display frame
- Didi Launcher: needle gauge faces are cached (only the needle is drawn per frame) · snappier needle · FPS meter in Launcher settings
- Didi Launcher: 4 panel styles (flat, frosted glass, bevel, neon edge that glows with RPM and flashes at redline); bottom buttons press down
- Didi Launcher: needle motion now matches Didissnap gauges (vsync-timed spring, no prediction jitter); mini dash animates every frame
- Didi Launcher: 4 new detailed needle gauges (classic, amber night, sport, white band) with redline zone; long-press the gauge to pick
- Didi Launcher: dash panel now smooths values between reads like Didissnap (K-Line no longer steppy)
- Didi Launcher: smoother GIF card (background no longer redrawn every frame, images decoded at card size); images cross-fade without flicker
- Didi Launcher: the music card can become a GIF card (multiple images, multi-select, shuffle or in order, auto-change interval; tap = next, long-press = manage); files are kept inside the app
- Didi Launcher: 5 background styles (black, dark gradient, carbon, tech grid, your own blurred photo with dim control) from the top-right button
- Didi Launcher: "Split" button opens a mini dash window that fits a split-screen pane (pair it with YouTube/Maps)
- Didi Launcher: now shows the boot screen at power-on (random logo / boot video / my logo, as set in "Boot screen"), then the home screen · pressing Home later doesn't replay it
- Didi Launcher: removed the Round gauge · Sweep · Yellow box · Bar graph dash pages

## 1.0.79
- แอปใหม่ "Didi Launcher": หน้าหลัก (Home) ของจอแอนดรอยด์ในรถ — หน้าปัดย่อ (เกจ 4 แบบ: โค้ง · เข็ม · แท่ง LED · ตัวเลข + ไฟเปลี่ยนเกียร์) + ตัวเลขใหญ่ + 4 ช่องค่า (กดค้างเลือกค่า) · การ์ดเพลง (ปุ่ม ก่อนหน้า / เล่น / ถัดไป) · แอปใช้ประจำ 4 ช่อง · แถบปุ่มลัด · หน้าแอปทั้งหมด (ค้นหา · กดค้างปักแอป) · แตะหน้าปัดย่อ = เปิดหน้าปัดเต็ม
### EN
- New app "Didi Launcher": a home screen for the car's Android unit — mini dash (4 gauge styles: arc · needle · LED bar · digits + shift lights) + big number + 4 value tiles (long-press to pick) · music card (previous / play / next) · 4 pinned apps · shortcut bar · all-apps page (search · long-press to pin) · tap the mini dash = full dash

## 1.0.78
- สแกนค่า Honda: เพิ่มรุ่น Civic Type R FL5 (2023+) และ FK8 (2017-2021) K20C1 Turbo — เลือกแล้วได้ชุดค่าเทอร์โบ + ค่า OBD มาตรฐานของเทอร์โบ (บูส · แรงดันรางหัวฉีด · เวสต์เกต ฯลฯ ถ้ากล่องรองรับ)
### EN
- Honda scan: added Civic Type R FL5 (2023+) and FK8 (2017-2021) K20C1 Turbo — picks the turbo value set + standard turbo OBD values (boost · rail pressure · wastegate etc. if the ECU supports them)

## 1.0.77
- Didislivelog: เพิ่มหน้า "Live data" แบบบนคอม — ช่องตัวเลขใหญ่ + ตาราง Min / Avg / Max + กราฟสด (ลากย้อนดู · แตะปักเส้น) · ติ๊กเลือกค่าทางซ้าย · พรีเซ็ตเปลี่ยนรถ · พับกลุ่มค่า OBD II ได้ · กดค้างที่ช่อง = เลือกค่า / สไตล์ช่อง
### EN
- Didislivelog: added the PC-style "Live data" page — big number tiles + Min / Avg / Max table + live graph (drag back · tap for cursor) · pick values on the left · car presets · fold the OBD II group · long-press a tile = pick value / tile style

## 1.0.76
- Live Data: พรีเซ็ต (เปลี่ยนรถตอนจูน) — ปุ่ม "พรีเซ็ต" บนหัวหน้า บันทึก / เลือก / เปลี่ยนชื่อ / ลบ · เก็บค่าที่ปัก · ตาราง · กราฟ · สี · สไตล์ช่อง · ช่วงกราฟ (+ กล่อง ECU ถ้าติ๊ก) · คัดลอก / วางไปเครื่องอื่นได้
- Live Data: กลุ่ม "ค่า OBD II ทั่วไป" ในแถบเลือกค่าพับเก็บได้ — พับแล้วเหลือแค่ค่าที่เลือกใช้อยู่ · ค่า Honda / Custom / ECU แยกกลุ่มไว้ข้างล่าง
### EN
- Live Data: presets (switch car while tuning) — "Presets" button in the header to save / pick / rename / delete · keeps pinned values · table · graph · colors · tile styles · graph span (+ ECU type if ticked) · copy / paste to another PC
- Live Data: the "Generic OBD II values" group in the value list can be folded — folded shows only values in use · Honda / Custom / ECU values are grouped below

## 1.0.75
- Superlink + กล่องแต่ง: เพิ่ม Haltech (Elite / Nexus · CAN Broadcast V2 · 1 Mbps) และ MoTeC M400 / M600 / M800 (Set 3 · หา CAN ID / 1M / 500k เอง) · ได้ค่าหลักเข้าเกจ + ค่า ECU … (บูส · Lambda · หัวฉีด · เกียร์ · แคม · แรงดันน้ำมัน / เชื้อเพลิง · EGT · ความเร็ว 4 ล้อ ฯลฯ ตามที่กล่องส่ง)
- "หาเองอัตโนมัติ" หา Haltech / MoTeC ให้ด้วย · ต้องเฟิร์มแวร์ 2026.12.10b
### EN
- Superlink + aftermarket ECUs: added Haltech (Elite / Nexus · CAN Broadcast V2 · 1 Mbps) and MoTeC M400 / M600 / M800 (Set 3 · finds the CAN ID / 1M / 500k itself) · main values to the gauges + ECU … values (boost · lambda · injectors · gear · cams · oil / fuel pressure · EGT · 4 wheel speeds etc., as the ECU sends)
- "Auto-detect" now also finds Haltech / MoTeC · needs firmware 2026.12.10b

## 1.0.74
- Superlink: "กล่อง ECU" มีตัวเลือก "หาเองอัตโนมัติ" — ฟังหา Link / MaxxECU / FuelTech เอง (ฟังเงียบก่อน ไม่รบกวนบัส) ไม่เจอค่อยถาม OBD ปกติ · รถหลุดแล้วหาใหม่เอง · ต้องเฟิร์มแวร์ 2026.12.10a
- กล่องแต่ง: สแกนค่าที่กล่องส่งมาจริงเอง — หน้าการเชื่อมต่อโชว์ "ค่าที่เจอจากกล่อง" พร้อมค่าสด · รายการเลือกค่า (เกจ / กราฟ / log) ขึ้นเฉพาะค่า ECU … ที่กล่องมีจริง
### EN
- Superlink: "ECU" now has "Auto-detect" — listens for Link / MaxxECU / FuelTech by itself (silent listen first, does not disturb the bus), otherwise asks OBD as usual · re-detects after the car drops · needs firmware 2026.12.10a
- Aftermarket ECUs: values the ECU really sends are found automatically — the Connection page shows "Values found from the ECU" with live values · value pickers (gauges / graphs / logs) list only the ECU … values the ECU actually has

## 1.0.73
- Superlink + กล่องแต่ง: ตั้งค่า → การเชื่อมต่อ → "กล่อง ECU" เลือกได้ Link ECU (Generic Dash) · MaxxECU (Default CAN 1.2 / 1.3) · FuelTech (FTCAN 2.0) → Superlink ฟังสตรีมจากกล่องอย่างเดียว (ไม่ส่งอะไรออกบัส · หาความเร็วบัสเอง) · ได้ค่าหลักเข้าเกจครบ + ค่าใหม่ "ECU …" ~40 ค่า (บูส / เป้าบูส · Lambda 1-2 / เป้า · Ethanol · หัวฉีด · เกียร์ · มุมแคม · แรงดันน้ำมัน / เชื้อเพลิง / น้ำ · EGT · ความเร็ว 4 ล้อ · Knock · Cut ฯลฯ ตามที่กล่องส่ง) · ต้องเฟิร์มแวร์ Superlink 2026.12.09a
### EN
- Superlink + aftermarket ECUs: Settings → Connection → "ECU" lets you pick Link ECU (Generic Dash) · MaxxECU (Default CAN 1.2 / 1.3) · FuelTech (FTCAN 2.0) → Superlink just listens to the ECU stream (sends nothing on the bus · finds the bus speed itself) · main values go to the gauges + ~40 new "ECU …" values (boost / boost target · lambda 1-2 / target · ethanol · injectors · gear · cam angles · oil / fuel / water pressure · EGT · 4 wheel speeds · knock · cuts, as the ECU sends) · needs Superlink firmware 2026.12.09a

## 1.0.72
- สแกนค่า Honda: มีแถบ "OBD มาตรฐาน · เทอร์โบ / ไดเร็กอินเจ็กชัน" — Boost CMD / Boost จริง / แรงดันรางหัวฉีด / เวสต์เกต / แรงดันก่อนเทอร์โบ กดติ๊กได้ในหน้าเดียวกัน (บอกว่ารถรองรับไหม · ค่าสดขึ้นบนปุ่ม · ใช้ช่อง CUSTOM 1-4)
- Custom PID: ปุ่ม "เทอร์โบ / ไดเร็กอินเจ็กชัน (OBD มาตรฐาน)" — ใส่ Boost CMD / Boost จริง (PID 70) · แรงดันรางหัวฉีด DI (PID 23 / 59) · เวสต์เกต สั่ง / จริง (PID 72) · แรงดันก่อนเทอร์โบ (PID 6F) ลงช่อง 1-4 ได้กดเดียว (สำหรับ Civic FC / FE 1.5T ที่ค่าเหล่านี้ไม่มีในสแกนค่า Honda) · หน้า PID ที่รถรองรับ แสดง 6F / 70 / 72 แล้ว
- สแกนค่า Honda: เลือกพรีเซ็ต Civic FC / FE · City Turbo · CR-V 2017+ แล้วใส่ Boost CMD / Boost จริง / แรงดันราง / เวสต์เกต (OBD มาตรฐาน) ลงช่อง CUSTOM ที่ว่างให้เอง (ไม่ทับช่องที่ตั้งไว้) · แถบ OBD มาตรฐานเพิ่ม น้ำมันเครื่อง (5C) · เอทานอล (52) · แรงบิดสั่ง / จริง (61 / 62)
- ค่า "บูส" ใช้เซนเซอร์บูสจริง (PID 70) ก่อน ถ้าติ๊กไว้ · ไม่มีค่อยใช้ MAP − BARO
### EN
- Honda scan: new "Standard OBD · turbo / direct injection" strip — tick Boost CMD / actual boost / fuel rail pressure / wastegate / turbo inlet right on the same page (shows whether the car supports each · live value on the chip · uses CUSTOM slots 1-4)
- Custom PID: "Turbo / direct injection (standard OBD)" button — one tap puts Boost CMD / actual boost (PID 70) · DI fuel rail pressure (PID 23 / 59) · wastegate command / position (PID 72) · turbo inlet pressure (PID 6F) into slots 1-4 (for Civic FC / FE 1.5T, where these are not in the Honda scan) · the supported-PID page now shows 6F / 70 / 72
- Honda scan: picking the Civic FC / FE · City Turbo · CR-V 2017+ preset also puts Boost CMD / actual boost / rail pressure / wastegate (standard OBD) into free CUSTOM slots (never over slots you set) · the standard-OBD strip adds oil temp (5C) · ethanol (52) · torque demand / actual (61 / 62)
- "Boost" uses the real boost sensor (PID 70) first when ticked · otherwise MAP − BARO

## 1.0.71
- แก้: เมนูเด้ง (พรีเซ็ต · ดู log ▴ · รถ ▴ ฯลฯ) ตัวหนังสือทะลุกรอบเมื่อขยายขนาดตัวหนังสือ — เมนูกว้างขึ้นตามตัวหนังสือ (สูงสุด 520) และขึ้นบรรทัดใหม่แทนการล้น
### EN
- Fixed: popup menus (Presets · Logs ▴ · Car ▴ etc.) text spilling outside the frame with larger text size — menus now widen (up to 520) and wrap instead of overflowing

## 1.0.70
- สแกนค่า Honda: ปุ่ม "พรีเซ็ต ▾" — เลือกรุ่นรถ (Civic FD / FB / FC Turbo · Jazz · City · CR-V · Accord · S2000 ฯลฯ) แล้วติ๊กค่าชุดที่ใช้บ่อยของรุ่นนั้นให้เลย (หลังสแกน: ข้ามค่าที่รถไม่ตอบ) · บันทึกที่ติ๊กไว้เป็นพรีเซ็ตของตัวเอง ตั้งชื่อได้ · ลบ / ส่งออก / นำเข้า ผ่านคลิปบอร์ด
### EN
- Honda scan: "Presets ▾" button — pick the car (Civic FD / FB / FC Turbo · Jazz · City · CR-V · Accord · S2000 etc.) to tick that model's common values (after a scan, values the car does not answer are skipped) · save your own ticked set as a named preset · delete / export / import via clipboard

## 1.0.69
- สแกนค่า Honda: ชื่อค่าอ่านง่ายขึ้น (ไทย / อังกฤษ เช่น VTC Cam Angle · Fuel Pressure · Knock Retard · รหัส HDS ในวงเล็บ) · ตั้งชื่อเองได้ (ปุ่มดินสอ) ขึ้นทุกหน้า ค้นด้วยชื่อนี้ได้ · ค้น "แคม" / "บูส" / "แรงดันน้ำมัน" เจอ · ค่าใหม่ "บูส" (MAP − BARO · bar) สำหรับเครื่องเทอร์โบ · ค้นหลายคำ / คำย่อได้
### EN
- Honda scan: clearer value names (Thai / English, e.g. VTC Cam Angle · Fuel Pressure · Knock Retard · HDS code in brackets) · rename any value yourself (pencil button), shown on every page and searchable · "cam" / "boost" / "fuel pressure" now found · new "Boost" value (MAP − BARO · bar) for turbo engines · multi-word / abbreviation search

## 1.0.68
- ค่าใหม่ WB AFR: Wideband AFR ที่ต่อสายเข้า Superlink เอง (AEM X-Series / UEGO 0-5V) · ขึ้นในรายการค่าเมื่อเจอสัญญาณ · ใช้ได้ทุกหน้า / บันทึก log / ส่งพิท · ต้องใช้เฟิร์มแวร์ Superlink 2026.12.08a ขึ้นไป
### EN
- New value WB AFR: wideband AFR wired into Superlink (AEM X-Series / UEGO 0-5V) · appears in value lists once the signal is seen · works on every page / logging / pit · needs Superlink firmware 2026.12.08a or newer

## 1.0.67
- แก้: กดเลือก GIF / เลือกไฟล์ (คืนค่าสำรอง · เสียงบิดกุญแจ · โหลด CSV ฯลฯ) แล้วไม่มีอะไรขึ้น — ตัวเลือกไฟล์ของระบบเปิดได้แล้ว
### EN
- Fixed: picking a GIF / file (restore backup · key sound · load CSV etc.) did nothing — the system file picker opens again

## 1.0.66
- Didislivelog: จอแข่ง จอดำ / จอฟ้า — แถบล่าง 2 ช่อง (ข้อมูลรอบ · นาฬิกา) แตะเลือกค่าได้เหมือนช่องอื่น · ตัวเลือกเพิ่ม Info (สนาม / รอบที่ / รอบล่าสุด / sector) และ Clock
- Didislivelog: หน้าจับเวลา → "START แล้วเปิดจอแข่ง" เลือกได้ว่าจะเด้งไปหน้าไหน (จอแข่ง 5 ช่องสี / จอดำ / จอฟ้า)
### EN
- Didislivelog: dark / light race dash — the 2 bottom-bar slots (lap info · clock) can be tapped to choose a value like other boxes · new choices Info (track / lap / last lap / sector) and Clock
- Didislivelog: lap timer → "Open race dash on START" can pick which page to jump to (5-box dash / dark / light blue)

## 1.0.65
- Didislivelog: หน้าจอแข่งใหม่ 2 แบบ (ปัดหน้า / ตั้งที่ หน้าปัด → หน้าที่แสดง):
  · จอดำ — เกียร์ตัวใหญ่ซ้าย · ความเร็ว + รอบมุมขวาบน · แถบรอบโค้งสีขาว (เกินรอบตัด = แดง) · ช่องรอบที่ / เวลารอบ / 3 ค่าด้านล่าง
  · จอฟ้า — แถบรอบโค้งเต็มความกว้าง · กล่องเกียร์ขาวขวา · ความเร็ว / รอบ / รอบที่ / เวลารอบ / 3 ค่าด้านล่าง
  · ไฟเปลี่ยนเกียร์ด้านบน · ไฟเตือนด้านข้าง · แตะช่องไหนก็ได้ = เลือกค่า (เวลารอบ / ค่ารถ)
### EN
- Didislivelog: two new race dash pages (swipe / Dashboard → pages shown):
  · Dark — big gear on the left · speed + RPM top right · white curved RPM bar (red past redline) · lap / lap time / 3 values below
  · Light blue — full-width curved RPM bar · white gear box on the right · speed / RPM / lap / lap time / 3 values below
  · shift lights on top · warning lights on the sides · tap any box to choose its value (lap time / car values)

## 1.0.64
- ส่ง log ไปคอม (MENU → ส่ง log ไปคอม): รวม log หน้าปัด + รอบสนาม (วันนี้ / 7 วัน / ทั้งหมด) เป็นไฟล์ .zip ใน Download → ส่งไปคอม แล้วในโปรแกรม Windows กด "นำเข้าจากจอรถ (.zip)"
- Didislivelog: หน้าตั้งค่าครั้งแรก (เปิดเองตอนเปิดแอปครั้งแรก · MENU → ตั้งค่าครั้งแรก): นำเข้าค่าตั้งจากไฟล์สำรองของ Didissnap · การเชื่อมต่อ Superlink · ส่งพิท · สแกน Honda · เส้นสตาร์ต
- Didislivelog: ไฟล์ที่บันทึกอยู่ใน Download/Didislivelog
- Didislivelog: เอาปุ่มจอ ESP32 ออกจาก MENU
- เลือกฟอนต์หน้าเตือนเต็มจอได้ (MENU → ทริป / เตือน → หน้าเตือน SHIFT → ฟอนต์หน้าเตือน) · ค่าเริ่มต้น Russo One · ใช้กับ SHIFT และหน้าเตือนน้ำร้อน / แบตต่ำ ฯลฯ
### EN
- Send logs to PC (MENU → Send logs to PC): packs dashboard logs + track laps (today / 7 days / all) into a .zip in Download → send it to the PC, then press "Import from head unit (.zip)" in the Windows program
- Didislivelog: first-time setup page (opens on first launch · MENU → First-time setup): import settings from a Didissnap backup · Superlink connection · pit telemetry · Honda scan · start line
- Didislivelog: saved files go to Download/Didislivelog
- Didislivelog: ESP32 screen button removed from MENU
- Choose the full-screen alert font (MENU → Trip / alerts → SHIFT alert → alert font) · default Russo One · used for SHIFT and coolant / battery alerts

## 1.0.63
- แอปแยก Didislivelog (แอนดรอยด์): ใช้งานเหมือน Didissnap แต่ไม่มีหน้าปัดที่ไม่ใช้ (จอดิจิทัลรถแข่ง · เกจกลม · Sweep · Arc · Yellow box · Bar graph · Red stripe · ECU · Center tach · รูปพื้นหลัง · กราฟสด · GIF 1–5) · ไม่มีแท็บรูปพื้นหลัง / การ์ดโลโก้ / เสียง · หน้าเปิดแอปเป็นโลโก้ Didislivelog OBD2 แบบเดียวกับโปรแกรม Windows · ลงคู่กับ Didissnap ได้ · อัปเดตในตัวแยกกัน
- Didislivelog: เรียงหน้า จอแข่ง (สนาม GPS) → Record ออกตัว → ตาราง OBD2 (เอาหน้า Live data ออก)
- Didislivelog: การเชื่อมต่อเหลือ 4 แบบ: Demo · Superlink Bluetooth · Superlink BLE · Superlink WiFi · เอา ELM327 / Superlink รุ่นเก่า และส่งค่าให้จอ ESP32 CYD ออก
- Didislivelog: เอาส่วนอุณหภูมิน้ำมันเกียร์ CVT ออก
- Didislivelog: สแกนค่า Honda แบบ Windows (MENU → สแกนค่า Honda หรือ Custom PID / Honda) · สแกนรถ → เลือกได้ 24 ค่า (Knock / หัวฉีด / VTEC / VTC …) ใช้ได้ทุกหน้า + บันทึก log · ผ่าน Superlink · สแกนเสร็จบันทึกผลไว้ในเครื่อง (บอกวันที่ + กล่อง) เปิดครั้งต่อไปไม่ต้องสแกนใหม่
- Didislivelog: ไอคอนแอปเปลี่ยนเป็นโลโก้แบบโปรแกรม Windows
### EN
- Separate Didislivelog app (Android): works like Didissnap without the unused gauge pages (race digital · round gauge · Sweep · Arc · Yellow box · Bar graph · Red stripe · ECU · Center tach · background picture · live graph · GIF 1–5) · no background-picture tab / logo / sound card · startup intro is the same Didislivelog OBD2 logo as the Windows program · installs alongside Didissnap · updates separately
- Didislivelog: pages are race dash (GPS track) → Record launch → OBD2 table (Live data page removed)
- Didislivelog: connection has 4 choices: Demo · Superlink Bluetooth · Superlink BLE · Superlink WiFi · ELM327 / old Superlink and the ESP32 CYD output removed
- Didislivelog: CVT oil temperature section removed
- Didislivelog: Honda scan like Windows (MENU → Honda scan or Custom PID / Honda) · scan the car → pick up to 24 values (knock / injector / VTEC / VTC …) on every page + logging · via Superlink · scan results are saved on the device (date + ECU shown), no need to scan again next time
- Didislivelog: app icon now uses the Windows program logo

## 1.0.62
- เจอสนามแล้วเริ่มจับเวลาเอง (หน้าจับเวลา → ชิป "เจอสนามแล้วเริ่มจับเวลาเอง" เปิดไว้เป็นค่าเริ่มต้น): ไปถึงสนามที่เคยตั้งเส้นไว้ / สนามสำเร็จรูป (≤ 2 กม.) แล้ววิ่งผ่านเส้นสตาร์ต = เริ่มรอบ 1 ทันที ไม่ต้องกด START · ออกห่างสนามเกิน 2.5 กม. นาน 1 นาที = หยุด + บันทึกเอง
- รองรับสนามสำเร็จรูป (ไม่ต้องตั้งเส้นเอง) · หน้าสนาม → "คัดลอกข้อมูลสนาม" ส่งมาเพื่อใส่เป็นสนามสำเร็จรูปให้ทุกเครื่อง
- ตั้งทศนิยมแยกรายค่าได้ (หน่วย → ทศนิยม): ไม่มี / 1 / 2 / 3 ตำแหน่ง
### EN
- Auto start at known tracks (lap timer → "Auto start at known tracks", on by default): at a saved / built-in track (≤ 2 km), crossing the start line starts lap 1 right away, no START needed · more than 2.5 km away for 1 minute = stop + save automatically
- Built-in tracks supported (no need to set the line) · track list → "Copy track data" to send it in as a built-in track for everyone
- Decimal places per value (Units → Decimals): none / 1 / 2 / 3

## 1.0.60
- สแกน Honda K-Line (ทดลอง · ผ่าน Superlink เฟิร์มแวร์ 2026.12.06b): หน้าสแกนค่า Honda → ปุ่ม "รถ K-Line" · สแกนตาราง / เฝ้าดูไบต์ที่เปลี่ยน / บันทึกผล
- MegaLog: แต่ละ Graph ตั้งได้ 2–6 ค่า · ช่องเกจด้านล่างปรับความสูง / สีได้
- เลือกหน่วยที่โชว์ได้ (ตั้งค่า → หน่วย): ชุดเมตริก / อิมพีเรียล หรือกำหนดเองทีละหมวด — อุณหภูมิ °C/°F · แรงดัน kPa/psi/bar/hPa · ความเร็ว km/h/mph · ไฟ V/mV · ส่วนผสม AFR/λ · ตั้งแยกรายค่าได้ · มีผลกับ Live data, กราฟ, Peak, จอแข่ง, MegaLog (ไฟล์ log ยังเก็บหน่วยเดิม)
### EN
- Honda K-Line scan (experimental · via Superlink firmware 2026.12.06b): Honda scan page → "K-Line car" · scan tables / watch changing bytes / save results
- MegaLog: 2–6 values per graph · bottom gauge panel height / colors adjustable
- Choose display units (Settings → Units): Metric / Imperial presets or custom per category — temperature °C/°F · pressure kPa/psi/bar/hPa · speed km/h/mph · voltage V/mV · mixture AFR/λ · per-value overrides · applies to Live data, graphs, peaks, race dash, MegaLog (log files keep original units)

## 1.0.59
- โหมดเซอร์วิส (ต้องใส่รหัส): ประวัติอัพเดท · ข้อมูลเครื่อง · สุขภาพการเชื่อมต่อ · ไฟล์แจ้งปัญหา · ตั้งค่าขั้นสูง · รหัสเครื่อง — เข้าโดยแตะเลขเวอร์ชันหัวหน้า SETTINGS 7 ครั้ง
- ปุ่ม "ตัดการเชื่อมต่อ" ในหน้าการเชื่อมต่อ (ตัดแล้วไม่ต่อเองจนกว่าจะกดเชื่อมต่อ) · แจ้งเตือนตอนตัด / ต่อ / หลุด
### EN
- Service mode (PIN protected): update history · device info · link health · support file · advanced settings · device ID — tap the version under SETTINGS 7 times
- "Disconnect" button on the Connection page (stays off until you press Connect) · notices when disconnected / connected / lost

## 1.0.58
- จอแข่งแบบ AiM เป็นหน้า 1: ไฟเปลี่ยนเกียร์ · ช่องความเร็ว / RPM / Lap Time / Predictive / Best · แตะช่องเลือกค่าเองได้
- ไฟข้างซ้าย = เร็ว/ช้ากว่ารอบดีสุด · ไฟข้างขวา = น้ำร้อน / แบตต่ำ / ถึงรอบตัด
- กด START จับเวลา (ในรถหรือจากพิท) → สลับมาจอแข่งเอง (ปิดได้ในหน้าจับเวลา)
### EN
- AiM-style race dash as page 1: shift lights · speed / RPM / lap time / predictive / best boxes · tap a box to choose its value
- Left LEDs = ahead/behind best lap · right LEDs = coolant hot / low battery / redline
- Pressing START (in the car or from the pit) switches to the race dash (can be turned off on the lap timer page)

## 1.0.57
- แก้: คำสั่งจากพิท (START / STOP / ตั้งเส้น) ไม่ทำงาน เพราะนาฬิกาจอรถไม่ตรงกับคอมพิวเตอร์
### EN
- Fix: pit commands (START / STOP / set line) were ignored because the head unit clock differed from the PC

## 1.0.56
- รับคำสั่งจากพิท: START / STOP จับเวลา · ตั้งเส้นสตาร์ต / จุดแบ่ง sector · ล้างจุดแบ่ง · ตอบกลับพิททุกครั้ง
- ส่งค่าสดถึงพิทได้ 20 ครั้ง/วิ (ค่าเริ่มต้น 10) · เปิด GPS ไว้ตลอดที่ส่งสด
### EN
- Takes pit commands: START / STOP timing · set start line / sector splits · clear splits · confirms every command
- Live data to the pit up to 20 times/s (default 10) · GPS stays on while sending live

## 1.0.55
- ข้อความจากพิทขึ้นเต็มจอ 8 วินาที (แตะเพื่อปิด)
- Telemetry ส่งค่าสด / รอบ ไปพิทผ่าน EMQX · บันทึกค่ารถระหว่างจับเวลารอบ + หน้ากราฟเทียบรอบ
### EN
- Pit messages show full screen for 8 s (tap to close)
- Telemetry sends live values / laps to the pit via EMQX · car values logged during lap timing + per-lap graph page

## ก่อนหน้า
- ดูรายการเวอร์ชันเก่าได้ที่หน้า Releases ของ GitHub
### EN
- Older versions: see the GitHub Releases page
