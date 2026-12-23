// board.h — เลือกบอร์ดจอ
//   0 = Panlee ZX4D30NE01S 4.3" 480x272 (ปุ่มกด 2 ปุ่ม)
//   DIDI_7B   = Waveshare ESP32-S3-Touch-LCD-7B 7" 1024x600 (จอสัมผัส) — วาด 480x272 แล้วขยาย 2 เท่า (960x544 กลางจอ)
//   DIDI_VW43 = VIEWE UEDX80480043E-WB-A/B 4.3" 800x480 (จอสัมผัส GT911) — วาด 480x272 แล้วขยาย 5/3 เท่า (800x453 กลางจอ)
#pragma once
#ifndef DIDI_7B
#define DIDI_7B 0
#endif
#ifndef DIDI_VW43
#define DIDI_VW43 0
#endif
#define DIDI_TOUCH (DIDI_7B || DIDI_VW43)
