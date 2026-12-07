// tracks_th.dart — สนามสำเร็จรูป (ไม่ต้องตั้งเส้นสตาร์ตเอง)
//  แอปเจอสนามในรายการนี้ภายใน 2 กม. → เลือกให้เอง · ถ้าเปิด "เจอสนามแล้วเริ่มจับเวลาเอง" จะเริ่มตอนวิ่งผ่านเส้นสตาร์ต
//  ใส่เฉพาะเส้นที่ได้จากการวิ่งจริง (ตำแหน่ง + ทิศ แม่นระดับเมตร) — ไม่เดาพิกัด
//  สนามที่ผู้ใช้ตั้งเองในเครื่อง (tracks.json) ใช้ก่อนเสมอ ถ้าอยู่ใกล้กัน
import 'laptimer.dart' show LapLine;

/// (ชื่อ, lat, lon, ทิศที่วิ่งผ่าน °, ความกว้างเส้น m, จุดแบ่ง [(lat, lon, ทิศ)])
const List<(String, double, double, double, double, List<(double, double, double)>)> kTracksTh = [
  // เพิ่มสนามที่นี่ เช่น ('Bira Circuit', 12.9xxxxx, 101.0xxxxx, 123.4, 30, []),
];

List<LapLine> builtinTracks() => [
      for (final t in kTracksTh)
        LapLine(t.$2, t.$3, t.$4, w: t.$5, name: t.$1, splits: [for (final s in t.$6) LapLine(s.$1, s.$2, s.$3)]),
    ];
