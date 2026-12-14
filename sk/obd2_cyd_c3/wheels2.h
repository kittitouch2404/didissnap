// หน้ารถวิ่ง: ส่วนที่เคลื่อนไหว (ใต้พื้นมืด ลงไปถึงขอบล่าง) 7 เฟรม จาก GIF สร้างโดย tools/make_gif_page.py
#pragma once
#include <Arduino.h>
#define DRIVE_WHEELS_IN_BAND 1   // ล้ออยู่ในเฟรมแล้ว
#define BAND2_FPS 10.0f           // เล่นเท่าความเร็วของ GIF (แก้ได้ที่ CAR_FPS ใน .ino)
const uint8_t road2_f0[] PROGMEM = {0xFF, 0xD8};
const uint8_t road2_f1[] PROGMEM = {0xFF, 0xD8};
const uint8_t road2_f2[] PROGMEM = {0xFF, 0xD8};
const uint8_t road2_f3[] PROGMEM = {0xFF, 0xD8};
const uint8_t road2_f4[] PROGMEM = {0xFF, 0xD8};
const uint8_t road2_f5[] PROGMEM = {0xFF, 0xD8};
const uint8_t road2_f6[] PROGMEM = {0xFF, 0xD8};
const int ROAD2_Y = 72;
const int N_ROAD2_FRAMES = 7;
const uint8_t *const ROAD2_JPG[7] = {road2_f0, road2_f1, road2_f2, road2_f3, road2_f4, road2_f5, road2_f6};
const unsigned int ROAD2_LEN[7] = {sizeof(road2_f0), sizeof(road2_f1), sizeof(road2_f2), sizeof(road2_f3), sizeof(road2_f4), sizeof(road2_f5), sizeof(road2_f6)};
