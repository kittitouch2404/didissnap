// board.h — ฮาร์ดแวร์ของ Waveshare ESP32-S3-Touch-LCD-7B (จอ 1024x600, ทัช GT911, ชิปขยายขา CH32V003, ช่อง SD)
#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include "esp_lcd_panel_ops.h"
#include "esp_lcd_touch.h"
#include "lvgl.h"

#ifdef __cplusplus
extern "C" {
#endif

#define LCD_W 1024
#define LCD_H 600

// เปิดจอ + ทัช + LVGL (คืนจอที่สร้างแล้ว) · ต้องเรียกก่อนอย่างอื่น
// mode 1 = วาดใน RAM ภายใน (เร็ว · อาจเห็นรอยต่อจาง ๆ ตอนเข็มวิ่ง) · 0 = วาดตรงลงเฟรมบัฟเฟอร์ PSRAM 2 ชุด (ไม่ฉีก แต่ช้า)
lv_display_t* board_init(int mode, int pclkMHz);   // pclkMHz: ความถี่สัญญาณจอ (30 = ค่าโรงงาน)
int board_pclk(void);
int board_render_mode(void);   // โหมดที่ใช้จริง (ถ้า RAM ไม่พอจะถอยไปโหมด 0)
// ความสว่าง 0-100 %
void board_backlight(int pct);
// SD card (โหมด 1 บิต) ที่ /sdcard · true = ใช้ได้
bool board_sd_mount(void);
bool board_sd_ok(void);
int board_sd_err(void);        // ESP_FAIL (-1) = อ่านการ์ดได้แต่ไม่ใช่ FAT32 · อื่น ๆ = ไม่เจอการ์ด/หน้าสัมผัส
uint32_t board_sd_mb(void);
bool board_touch_ok(void);
int board_framebuffers(void** fb0, void** fb1);   // เฟรมบัฟเฟอร์ของจอ (1 หรือ 2 ชุด)
bool board_touched(void);
void board_draw_full(const void* rgb565);       // ส่งภาพเต็มจอ 1024x600 ขึ้นจอตรง (ใช้ตอนโลโก้ ก่อน LVGL)                         // มีนิ้วแตะจออยู่ (อ่านตรงจากชิปทัช)   // เจอชิปทัช GT911 ไหม
// โลโก้: เฟรมบัฟเฟอร์ของจอ (โหมด 1 เท่านั้น · NULL = ใช้ board_draw_full) · รอ vsync · เขียนแคชลง PSRAM
uint16_t* board_logo_fb(void);
bool board_wait_vsync(int ms);
void board_fb_sync(void* p, size_t n);
// เรียกทุก ~2 วิ: ย้ำค่าให้ชิปขยายขา (ถ้ามันรีสตาร์ท ไฟจอกลับมาเอง)
void board_keepalive(void);

#ifdef __cplusplus
}
#endif
