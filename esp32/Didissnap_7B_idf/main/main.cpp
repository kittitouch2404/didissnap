// main.cpp — Didissnap 7B: จอ 7" 1024x600 (Waveshare ESP32-S3-Touch-LCD-7B) รับค่ารถจาก ESP32-Superlink ทาง BLE
#include <stdio.h>
#include <string.h>
#include "esp_timer.h"
#include <sys/stat.h>
#include "board.h"
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "esp_lvgl_port.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "nvs.h"
#include "nvs_flash.h"
#include "skin.h"
#include "slink.h"
#include "ui.h"
#include "vdata.h"
#include "bootanim.h"

extern "C" {
LV_FONT_DECLARE(f_t40)
LV_FONT_DECLARE(f_t20)
}

static uint16_t* s_big = nullptr;              // 1024x600 สำหรับส่งขึ้นจอ (ขอบดำ)
static bool s_touchHeld = false;
static volatile bool s_animDone = false;
// 480x272 → 960x544 กลางจอ 1024x600 (ขยายพิกเซลละ 2x2 = ตัวหนังสือแบบพิกเซลคมเหมือนบนจอ 4.3)
// ส่งผ่าน esp_lcd_panel_draw_bitmap (ไดรเวอร์จัดการแคช PSRAM ให้ · เขียนเฟรมบัฟเฟอร์เองตรง ๆ แล้วภาพไม่ขึ้น)
static uint16_t* s_fb = nullptr;               // โหมด 1: เฟรมบัฟเฟอร์ของจอ (เขียนตรง)
static uint16_t* s_prev = nullptr;             // ภาพโลโก้เฟรมก่อน (480x272) → เขียนเฉพาะแถวที่เปลี่ยน
static void bootFlush(const uint16_t* src) {
  if (s_fb) {
    // รอจอเริ่มเฟรมใหม่ แล้วเขียนจากบนลงล่าง (เร็วกว่าจอสแกน → ทั้งเฟรมเป็นภาพใหม่ ไม่ฉีก)
    board_wait_vsync(60);
    for (int y = 0; y < 272; y++) {
      const uint16_t* s = src + y * 480;
      if (s_prev) {
        if (!memcmp(s, s_prev + y * 480, 960)) continue;
        memcpy(s_prev + y * 480, s, 960);
      }
      uint16_t* row = s_fb + (28 + y * 2) * 1024;
      uint32_t* d0 = (uint32_t*)(row + 32);
      uint32_t* d1 = (uint32_t*)(row + 1024 + 32);
      for (int x = 0; x < 480; x++) {
        uint32_t p = s[x] | ((uint32_t)s[x] << 16);
        d0[x] = p;
        d1[x] = p;
      }
      board_fb_sync(row, 1024 * 2 * 2);
    }
    return;
  }
  for (int y = 0; y < 272; y++) {
    const uint16_t* s = src + y * 480;
    uint32_t* d0 = (uint32_t*)(s_big + (28 + y * 2) * 1024 + 32);
    uint32_t* d1 = (uint32_t*)(s_big + (28 + y * 2 + 1) * 1024 + 32);
    for (int x = 0; x < 480; x++) {
      uint32_t p = s[x] | ((uint32_t)s[x] << 16);
      d0[x] = p;
      d1[x] = p;
    }
  }
  board_draw_full(s_big);
  vTaskDelay(pdMS_TO_TICKS(6));
}
static bool bootSkip() {
  static int64_t last = 0;
  int64_t now = esp_timer_get_time();
  if (now - last < 50000) return false;          // อ่านทัชทุก 50 ms พอ
  last = now;
  bool t = board_touched();
  if (s_touchHeld) { if (!t) s_touchHeld = false; return false; }
  return t;
}
// โลโก้เล่นในงานแยก (คอร์ 1) — งานหลักสร้างหน้าปัด + อบทุกหน้าไปพร้อมกัน
static void animTask(void*) {
  bootanim::play(bootFlush, bootSkip);
  s_animDone = true;
  vTaskDelete(nullptr);
}

extern "C" void app_main(void) {
  esp_err_t e = nvs_flash_init();
  if (e == ESP_ERR_NVS_NO_FREE_PAGES || e == ESP_ERR_NVS_NEW_VERSION_FOUND) {
    nvs_flash_erase();
    nvs_flash_init();
  }
  vd::begin();
  int rmode = 1;                      // โหมดวาด (เมนู → ระบบ) · ค่าเริ่มต้น = เร็ว
  nvs_handle_t h;
  if (nvs_open("ui", NVS_READONLY, &h) == ESP_OK) {
    int32_t v;
    if (nvs_get_i32(h, "rmode", &v) == ESP_OK) rmode = v;
    nvs_close(h);
  }
  // ความถี่สัญญาณจอ: "pclk" = ค่าที่ยืนยันแล้ว · "pclk_try" = ค่าที่เพิ่งเลือก (ลบทิ้งทันที → ถ้าภาพเพี้ยน/ค้าง แค่ถอดเสียบก็กลับค่าเดิม)
  int pclk = 30, pclkTry = 0;
  if (nvs_open("ui", NVS_READWRITE, &h) == ESP_OK) {
    int32_t v;
    if (nvs_get_i32(h, "pclk", &v) == ESP_OK) pclk = v;
    if (nvs_get_i32(h, "pclk_try", &v) == ESP_OK) { pclkTry = v; nvs_erase_key(h, "pclk_try"); nvs_commit(h); }
    nvs_close(h);
  }
  board_init(rmode, pclkTry ? pclkTry : pclk);
  // หน้าเปิดเครื่อง: ขึ้นทันทีที่จอพร้อม (ไม่ต้องรอสร้างหน้าปัด/อ่านการ์ด) แล้วเปิดไฟจอเลย — ไม่เห็นจอดำนาน ๆ
  int bri = 85;
  if (nvs_open("ui", NVS_READONLY, &h) == ESP_OK) {
    int32_t v;
    if (nvs_get_i32(h, "bri", &v) == ESP_OK) bri = v;
    nvs_close(h);
  }
  // โลโก้สุ่มแบบจอ 4.3 (OYT · สี/ฟอนต์สุ่มทุกครั้ง · ~6 วิ · แตะจอ = ข้าม)
  //  ระหว่างโลโก้: อ่านการ์ด → สร้างหน้าปัด → อบส่วนนิ่งทุกหน้าเก็บไว้ (เปลี่ยนหน้าทีหลังไม่ต้องวาดใหม่ทั้งหน้า)
  lvgl_port_lock(0);                               // LVGL ห้ามวาดขึ้นจอระหว่างโลโก้
  s_fb = board_logo_fb();
  if (s_fb) {
    memset(s_fb, 0, 1024 * 600 * 2);
    board_fb_sync(s_fb, 1024 * 600 * 2);
    s_prev = (uint16_t*)heap_caps_malloc(480 * 272 * 2, MALLOC_CAP_SPIRAM);
    if (s_prev) memset(s_prev, 0, 480 * 272 * 2);
  } else {
    s_big = (uint16_t*)heap_caps_calloc(1024 * 600, 2, MALLOC_CAP_SPIRAM);
    if (s_big) board_draw_full(s_big);
  }
  if (s_fb || s_big) {
    board_backlight(bri);
    s_touchHeld = board_touched();               // นิ้ววางค้างตั้งแต่เปิดเครื่อง → ไม่นับเป็นข้าม
    xTaskCreatePinnedToCore(animTask, "logo", 6144, nullptr, 5, nullptr, 1);
  } else {
    s_animDone = true;
    board_backlight(bri);
  }
  if (board_sd_mount()) {
    mkdir("/sdcard/skins", 0777);
    struct stat st;
    if (stat("/sdcard/skins/default.json", &st) != 0) {   // ใส่สกินตัวอย่างไว้ให้แก้ในคอม
      FILE* f = fopen("/sdcard/skins/default.json", "wb");
      if (f) { fputs(skin::BUILTIN, f); fclose(f); }
    }
  }
  ui::build();
  skin::prebakeAll();
  ui::activateCurrent();                           // หน้าแรกใช้รูปที่อบไว้
  while (!s_animDone) vTaskDelay(pdMS_TO_TICKS(20));
  if (s_big) { heap_caps_free(s_big); s_big = nullptr; }
  if (s_prev) { heap_caps_free(s_prev); s_prev = nullptr; }
  s_fb = nullptr;
  lv_obj_invalidate(lv_screen_active());
  lv_obj_invalidate(lv_layer_top());
  lvgl_port_unlock();
  ui::setPclkTrial(pclkTry);                       // เพิ่งเปลี่ยนความถี่จอ → ถามยืนยัน (15 วิ)
  board_backlight(ui::bri());
  slink::begin();
  ESP_LOGI("main", "ready · free internal %u · psram %u", (unsigned)heap_caps_get_free_size(MALLOC_CAP_INTERNAL),
           (unsigned)heap_caps_get_free_size(MALLOC_CAP_SPIRAM));
}
