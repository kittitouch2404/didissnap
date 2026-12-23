// board.h — เลือกบอร์ดจอ
//   0 = Panlee ZX4D30NE01S 4.3" 480x272 (ปุ่มกด 2 ปุ่ม)
//   DIDI_7B   = Waveshare ESP32-S3-Touch-LCD-7B 7" 1024x600 (จอสัมผัส) — วาด 480x272 แล้วขยาย 2 เท่า (960x544 กลางจอ)
//   DIDI_VW43 = VIEWE UEDX80480043E-WB-A/B 4.3" (จอสัมผัส GT911) — บอร์ดเดียวกันใส่ได้ 2 จอ:
//               จอ 480x272 (UEDX48270043, ค่าเริ่มต้น) แสดงตรง ๆ · VW43_800=1 → จอ 800x480 ขยาย 5/3 เท่า (800x453 กลางจอ)
#pragma once
#ifndef DIDI_7B
#define DIDI_7B 0
#endif
#ifndef DIDI_VW43
#define DIDI_VW43 0
#endif
#ifndef VW43_800
#define VW43_800 0
#endif
#define VW_BIG (DIDI_VW43 && VW43_800)
#define DIDI_TOUCH (DIDI_7B || DIDI_VW43)
