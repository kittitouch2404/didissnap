// หน้ารถวิ่ง: ส่วนที่เคลื่อนไหว (ใต้พื้นมืด ลงไปถึงขอบล่าง) 24 เฟรม จาก GIF สร้างโดย tools/make_gif_page.py
#pragma once
#include <Arduino.h>
#define DRIVE_WHEELS_IN_BAND 1   // ล้ออยู่ในเฟรมแล้ว
#define BAND_FPS 20.0f           // เล่นเท่าความเร็วของ GIF (แก้ได้ที่ CAR_FPS ใน .ino)
const uint8_t road_f0[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f1[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f2[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f3[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f4[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f5[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f6[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f7[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f8[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f9[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f10[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f11[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f12[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f13[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f14[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f15[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f16[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f17[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f18[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f19[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f20[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f21[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f22[] PROGMEM = {0xFF, 0xD8};
const uint8_t road_f23[] PROGMEM = {0xFF, 0xD8};
const int ROAD_Y = 66;
const int N_ROAD_FRAMES = 24;
const int ROAD_STEP = 4;
const uint8_t *const ROAD_JPG[24] = {road_f0, road_f1, road_f2, road_f3, road_f4, road_f5, road_f6, road_f7, road_f8, road_f9, road_f10, road_f11, road_f12, road_f13, road_f14, road_f15, road_f16, road_f17, road_f18, road_f19, road_f20, road_f21, road_f22, road_f23};
const unsigned int ROAD_LEN[24] = {sizeof(road_f0), sizeof(road_f1), sizeof(road_f2), sizeof(road_f3), sizeof(road_f4), sizeof(road_f5), sizeof(road_f6), sizeof(road_f7), sizeof(road_f8), sizeof(road_f9), sizeof(road_f10), sizeof(road_f11), sizeof(road_f12), sizeof(road_f13), sizeof(road_f14), sizeof(road_f15), sizeof(road_f16), sizeof(road_f17), sizeof(road_f18), sizeof(road_f19), sizeof(road_f20), sizeof(road_f21), sizeof(road_f22), sizeof(road_f23)};
