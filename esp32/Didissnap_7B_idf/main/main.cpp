// main.cpp — Didissnap 7B: จอ 7" 1024x600 (Waveshare ESP32-S3-Touch-LCD-7B) รับค่ารถจาก ESP32-Superlink ทาง BLE
#include <stdio.h>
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

extern "C" {
LV_FONT_DECLARE(f_t40)
LV_FONT_DECLARE(f_t20)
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
  board_init(rmode);
  // หน้าเปิดเครื่อง: ขึ้นทันทีที่จอพร้อม (ไม่ต้องรอสร้างหน้าปัด/อ่านการ์ด) แล้วเปิดไฟจอเลย — ไม่เห็นจอดำนาน ๆ
  int bri = 85;
  if (nvs_open("ui", NVS_READONLY, &h) == ESP_OK) {
    int32_t v;
    if (nvs_get_i32(h, "bri", &v) == ESP_OK) bri = v;
    nvs_close(h);
  }
  lv_obj_t* splash = nullptr;
  if (lvgl_port_lock(0)) {
    splash = lv_obj_create(lv_layer_top());
    lv_obj_remove_style_all(splash);
    lv_obj_set_size(splash, 1024, 600);
    lv_obj_set_style_bg_color(splash, lv_color_hex(0x000000), 0);
    lv_obj_set_style_bg_opa(splash, LV_OPA_COVER, 0);
    lv_obj_t* t = lv_label_create(splash);
    lv_obj_set_style_text_font(t, &f_t40, 0);
    lv_obj_set_style_text_color(t, lv_color_hex(0xFFFFFF), 0);
    lv_obj_set_style_text_letter_space(t, 8, 0);
    lv_label_set_text(t, "DIDISSNAP");
    lv_obj_align(t, LV_ALIGN_CENTER, 0, -20);
    lv_obj_t* bar = lv_obj_create(splash);
    lv_obj_remove_style_all(bar);
    lv_obj_set_size(bar, 220, 4);
    lv_obj_set_style_bg_color(bar, lv_color_hex(0xFF7A00), 0);
    lv_obj_set_style_bg_opa(bar, LV_OPA_COVER, 0);
    lv_obj_align(bar, LV_ALIGN_CENTER, 0, 24);
    lv_obj_t* s2 = lv_label_create(splash);
    lv_obj_set_style_text_font(s2, &f_t20, 0);
    lv_obj_set_style_text_color(s2, lv_color_hex(0x8A8A90), 0);
    lv_label_set_text(s2, "starting...");
    lv_obj_align(s2, LV_ALIGN_CENTER, 0, 56);
    lvgl_port_unlock();
  }
  vTaskDelay(pdMS_TO_TICKS(60));
  board_backlight(bri);
  if (board_sd_mount()) {
    mkdir("/sdcard/skins", 0777);
    struct stat st;
    if (stat("/sdcard/skins/default.json", &st) != 0) {   // ใส่สกินตัวอย่างไว้ให้แก้ในคอม
      FILE* f = fopen("/sdcard/skins/default.json", "wb");
      if (f) { fputs(skin::BUILTIN, f); fclose(f); }
    }
  }
  if (lvgl_port_lock(0)) {
    ui::build();
    if (splash) lv_obj_delete(splash);
    lvgl_port_unlock();
  }
  board_backlight(ui::bri());
  slink::begin();
  ESP_LOGI("main", "ready · free internal %u · psram %u", (unsigned)heap_caps_get_free_size(MALLOC_CAP_INTERNAL),
           (unsigned)heap_caps_get_free_size(MALLOC_CAP_SPIRAM));
}
