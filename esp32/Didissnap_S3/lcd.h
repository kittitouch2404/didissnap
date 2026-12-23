// lcd.h — จอ RGB 480x272 ของ Panlee ZX4D30NE01S / Waveshare 7B / VIEWE 4.3" (480x272 หรือ 800x480) (ใช้ esp_lcd ที่มากับ ESP32 core 3.x)
//
// โหมดส่งภาพต่อเนื่อง (stream) + บัฟเฟอร์จอชุดเดียว + บัฟเฟอร์หลังของเราเอง คัดลอกขึ้นจอตอน vsync
//  - แบบนี้ภาพนิ่งสุด (โหมด refresh_on_demand เริ่มเฟรมใหม่ทุกครั้งแล้วภาพเลื่อนไปมา → สั่น/ซ้อน)
//  - ปัญหาเดิมของโหมดนี้: ตอนชิปอ่าน/เขียนแฟลช (LittleFS, Preferences, WiFi) cache/PSRAM ปิดชั่วคราว
//    แต่ DMA ของจอยังดึงภาพจาก PSRAM และ interrupt ของจอยังสั่งเริ่ม DMA ใหม่ → ค้าง → INT WDT รีเซ็ต
//  - แก้: ดักทุกครั้งที่ชิปจะใช้แฟลช (hook start/end ของไดรเวอร์แฟลช) → หยุดจอ+DMA ก่อน
//    ใช้แฟลชเสร็จ → เริ่มส่งภาพใหม่จากบรรทัดบนสุดทันที (จอแค่ค้างภาพเดิมไม่กี่ ms)
#pragma once
#include <Arduino.h>
#include "esp_lcd_panel_rgb.h"
#include "esp_lcd_panel_ops.h"
#include "esp_cache.h"
#include "esp_flash.h"
#include "esp_timer.h"
#include "freertos/semphr.h"
#include "rom/ets_sys.h"
#include "soc/gdma_channel.h"
#include "hal/gdma_ll.h"
#include "hal/lcd_ll.h"
#include "esp32s3/rom/cache.h"
#include "esp_memory_utils.h"
#include "board.h"
#if DIDI_TOUCH
#include "touchhw.h"
#endif

#define LCD_W 480            // ขนาดภาพที่วาด (ทุกบอร์ด)
#define LCD_H 272
#if DIDI_7B
// Waveshare 7B: จอจริง 1024x600 — ขยายภาพ 2 เท่า (960x544) วางกลางจอ
#define PW 1024
#define PH 600
#define LCD_OX ((PW - LCD_W * 2) / 2)
#define LCD_OY ((PH - LCD_H * 2) / 2)
#define LCD_SW (LCD_W * 2)
#define LCD_SH (LCD_H * 2)
#define BB_LINES 10
#ifndef LCD_PCLK_HZ
#define LCD_PCLK_HZ 30000000   // ค่าเดียวกับตัวอย่างของ Waveshare (~33 Hz)
#endif
#elif VW_BIG
// VIEWE 4.3" 800x480: ขยาย 5/3 เท่า (480→800 เต็มกว้าง · 272→453 แถว) วางกลางจอแนวตั้ง (ขอบดำบน/ล่าง 13/14 แถว)
//  ทุก 3 จุดต้นฉบับ = 5 จุดบนจอ (a a b b c) → สัดส่วนภาพเท่าเดิม
#define PW 800
#define PH 480
#define LCD_SW 800
#define LCD_SH 453
#define LCD_OX 0
#define LCD_OY ((PH - LCD_SH) / 2)
#define BB_LINES 8
#define PIN_BL 2
#ifndef LCD_PCLK_HZ
#define LCD_PCLK_HZ 16000000   // ค่าเดียวกับ BSP ของผู้ผลิต (~36 Hz)
#endif
#elif DIDI_VW43
// VIEWE 4.3" จอ 480x272 (UEDX48270043): ขนาดเท่าภาพที่วาด แสดงตรง ๆ ไม่ต้องขยาย
#define PW LCD_W
#define PH LCD_H
#define LCD_SW LCD_W
#define LCD_SH LCD_H
#define LCD_OX 0
#define LCD_OY 0
#define BB_LINES 8
#define PIN_BL 2
#ifndef LCD_PCLK_HZ
#define LCD_PCLK_HZ 9000000    // ~57 Hz (BSP ใช้ 12 MHz ~76 Hz — ลดลงเผื่อ PSRAM แบบจอ Panlee)
#endif
#else
#define PW LCD_W
#define PH LCD_H
#define BB_LINES 8
#define PIN_BL 45
#endif
// ความเร็วส่งภาพ: ผู้ผลิตใช้ 14 MHz แต่ตอนวาดทั้งจอ PSRAM ไม่พอ → ภาพเลื่อน/ซ้อน
// 10 MHz = จอรีเฟรช ~44 ครั้ง/วินาที
#ifndef LCD_PCLK_HZ
#define LCD_PCLK_HZ 10000000
#endif

namespace lcd {

static const size_t FB_BYTES = (size_t)PW * PH * 2;      // บัฟเฟอร์ที่จออ่าน (ขนาดจอจริง)
static const size_t BBUF_BYTES = (size_t)LCD_W * LCD_H * 2;   // บัฟเฟอร์หลังของเรา (ขนาดภาพที่วาด)
#if DIDI_7B
static const uint32_t DOTS_PER_FRAME = (162 + 152 + PW + 48) * (45 + 13 + PH + 3);
#elif VW_BIG
static const uint32_t DOTS_PER_FRAME = (4 + 40 + PW + 20) * (4 + 16 + PH + 16);
#elif DIDI_VW43
static const uint32_t DOTS_PER_FRAME = (4 + 43 + PW + 8) * (4 + 12 + PH + 8);
#else
static const uint32_t DOTS_PER_FRAME = (10 + 80 + LCD_W + 60) * (10 + 20 + LCD_H + 60);   // รวมช่วงว่าง
#endif
static esp_lcd_panel_handle_t panel = nullptr;
static uint16_t* fb = nullptr;               // บัฟเฟอร์ที่จออ่าน (PSRAM)
static uint16_t* bb[3] = {nullptr, nullptr, nullptr}; // บัฟเฟอร์หลัง (โหมดปกติใช้ 2 ชุด, โหมด bounce ใช้ 3 ชุดแทน fb)
static int wIdx = 0;
static volatile int pending = -1;
static volatile uint32_t handed = 0, copied = 0;
static SemaphoreHandle_t vsyncSem = nullptr, pendSem = nullptr, doneSem = nullptr;
static volatile uint32_t frames = 0;         // จอส่งภาพไปกี่เฟรมแล้ว (นับ vsync)
static volatile uint32_t flashPauses = 0;    // นับว่าหยุดจอเพราะใช้แฟลชกี่ครั้ง (ดูใน Serial)
static volatile int minVsyncs = 1;           // ขึ้นภาพใหม่ได้ทุกกี่ vsync (2 = ล็อกครึ่งหนึ่งของรีเฟรช)
static int curHz = 0;

// ---------- โหมด bounce แบบไม่มี fb (จอดึงภาพจากบัฟเฟอร์ของเราตรง ๆ) ----------
// เดิม: วาดลงบัฟเฟอร์หลัง → คัดลอก PSRAM→PSRAM ลง fb ทันทีที่จอเริ่มเฟรมใหม่ = ช่วงที่จอกำลังเติม bounce แถวบน ๆ
//   → PSRAM แน่น เติม bounce ไม่ทัน → จอแสดงข้อมูลเก่าจาก 16 แถวก่อน = เส้นขีดแนวนอนสั้น ๆ
// ใหม่: บัฟเฟอร์ 3 ชุด (จอแสดง / รอขึ้นจอ / กำลังวาด) สลับชุดที่จอแสดงตอนเริ่มเฟรม (ภาพไม่ฉีก) ไม่ต้องคัดลอกอีกเลย
#ifndef LCD_NOFB
#define LCD_NOFB 0   // ปิดไว้: ลองแล้วเส้นไม่หาย + เครื่องดับ 1 ครั้ง (pc เพี้ยน) → กลับไปใช้ fb ของไดรเวอร์
#endif
static bool noFb = false;
static volatile int front = 0, ready = -1;
static volatile uint32_t lastSwap = 0;
static portMUX_TYPE swapMux = portMUX_INITIALIZER_UNLOCKED;
static bool IRAM_ATTR onBounce(esp_lcd_panel_handle_t, void* buf, int pos, int len, void*) {
  BaseType_t hp = pdFALSE;
  if (pos == 0) {                      // เริ่มเฟรมใหม่ = จุดสลับภาพที่ปลอดภัย
    frames++;
    portENTER_CRITICAL_ISR(&swapMux);
    if (ready >= 0 && (int)(frames - lastSwap) >= minVsyncs) { front = ready; ready = -1; lastSwap = frames; }
    portEXIT_CRITICAL_ISR(&swapMux);
    xSemaphoreGiveFromISR(vsyncSem, &hp);
  }
  const uint32_t* s = (const uint32_t*)((const uint8_t*)bb[front] + (size_t)pos * 2);
  uint32_t* d = (uint32_t*)buf;
  for (int i = len >> 2; i > 0; i--) *d++ = *s++;
  return hp == pdTRUE;
}

#if DIDI_7B
// 7B: จอดึงภาพจากบัฟเฟอร์ 480x272 ของเราตรง ๆ แล้วขยาย 2 เท่าตอนเติม bounce (ใน RAM ภายใน)
//  → ไม่ต้องมีภาพ 1024x600 ใน PSRAM เลย: จออ่าน PSRAM น้อยลง 4 เท่า และไม่ต้องเขียนภาพขยายลง PSRAM ทุกเฟรม
static bool IRAM_ATTR onBounce7b(esp_lcd_panel_handle_t, void* buf, int pos, int len, void*) {
  BaseType_t hp = pdFALSE;
  if (pos == 0) {
    frames++;
    portENTER_CRITICAL_ISR(&swapMux);
    if (ready >= 0 && (int)(frames - lastSwap) >= minVsyncs) { front = ready; ready = -1; lastSwap = frames; }
    portEXIT_CRITICAL_ISR(&swapMux);
    xSemaphoreGiveFromISR(vsyncSem, &hp);
  }
  const uint16_t* img = bb[front];
  int y = pos / PW, rows = len / (PW * 2);
  uint32_t* d = (uint32_t*)buf;
  for (int r = 0; r < rows; r++, y++, d += PW / 2) {
    int ly = y - LCD_OY;
    if (ly < 0 || ly >= LCD_H * 2) { for (int i = 0; i < PW / 2; i++) d[i] = 0; continue; }
    if ((ly & 1) && r > 0) { memcpy(d, d - PW / 2, PW * 2); continue; }   // แถวคี่ = ซ้ำแถวบน
    const uint16_t* s = img + (ly >> 1) * LCD_W;
    int i = 0;
    for (; i < LCD_OX / 2; i++) d[i] = 0;
    uint32_t* m = d + LCD_OX / 2;
    for (int x = 0; x < LCD_W; x++) { uint32_t v = s[x]; m[x] = v | (v << 16); }
    for (i = LCD_OX / 2 + LCD_W; i < PW / 2; i++) d[i] = 0;
  }
  return hp == pdTRUE;
}
#endif

#if VW_BIG
// ขยาย 1 แถว 480 → 800 จุด: ทีละ 6 จุดต้นฉบับ → 10 จุด (a a b b c d d e e f) = เขียน 5 คำ 32 บิต
static void IRAM_ATTR vwRow(const uint16_t* s, uint32_t* d) {
  for (int i = 0; i < LCD_W / 6; i++, s += 6, d += 5) {
    uint32_t a = s[0], b = s[1], c = s[2], e = s[3], f = s[4], g = s[5];
    d[0] = a | (a << 16);
    d[1] = b | (b << 16);
    d[2] = c | (e << 16);
    d[3] = e | (f << 16);
    d[4] = f | (g << 16);
  }
}
// แถวจอ ly (0..LCD_SH-1) ใช้แถวต้นฉบับ ly*3/5
static bool IRAM_ATTR onBounceVw(esp_lcd_panel_handle_t, void* buf, int pos, int len, void*) {
  BaseType_t hp = pdFALSE;
  if (pos == 0) {
    frames++;
    portENTER_CRITICAL_ISR(&swapMux);
    if (ready >= 0 && (int)(frames - lastSwap) >= minVsyncs) { front = ready; ready = -1; lastSwap = frames; }
    portEXIT_CRITICAL_ISR(&swapMux);
    xSemaphoreGiveFromISR(vsyncSem, &hp);
  }
  const uint16_t* img = bb[front];
  int y = pos / PW, rows = len / (PW * 2), prev = -1;
  uint32_t* d = (uint32_t*)buf;
  for (int r = 0; r < rows; r++, y++, d += PW / 2) {
    int ly = y - LCD_OY;
    if (ly < 0 || ly >= LCD_SH) { for (int i = 0; i < PW / 2; i++) d[i] = 0; prev = -1; continue; }
    int sy = ly * 3 / 5;
    if (sy == prev) { memcpy(d, d - PW / 2, PW * 2); continue; }   // แถวซ้ำ = คัดลอกแถวบน (อยู่ใน bounce เดียวกัน)
    vwRow(img + sy * LCD_W, d);
    prev = sy;
  }
  return hp == pdTRUE;
}
#endif

static bool IRAM_ATTR onVsync(esp_lcd_panel_handle_t, const esp_lcd_rgb_panel_event_data_t*, void*) {
  frames++;
  BaseType_t hp = pdFALSE;
  xSemaphoreGiveFromISR(vsyncSem, &hp);
  return hp == pdTRUE;
}

// ---------- หยุด/เริ่มจอรอบการใช้แฟลช ----------
static int dmaCh = -1;              // ช่อง GDMA ที่ต่อกับจอ
static uint32_t dmaHead = 0;        // ที่อยู่ descriptor แรกของเฟรม
static volatile int flashDepth = 0;
static bool useBounce = false;              // ใช้ bounce buffer ใน RAM ภายใน (จอไม่ต้องรอ PSRAM ตรง ๆ)
static volatile uint32_t recovers = 0;      // นับครั้งที่ปลุกจอที่ค้าง
static esp_flash_os_functions_t myOs;
static const esp_flash_os_functions_t* origOs = nullptr;

static uint8_t* bbuf[2] = {nullptr, nullptr};
static volatile int* bPos = nullptr;          // ตำแหน่งเติม bounce ในไดรเวอร์ (หาเองตอนเริ่ม)
static volatile size_t* bEof = nullptr;       // ตัวนับ EOF ในไดรเวอร์ (ใช้ % 2 เลือกชุด bounce)
static const size_t BB_BYTES = (size_t)PW * BB_LINES * 2;
static volatile uint32_t resyncs = 0;
static volatile bool needSync = false;

static void IRAM_ATTR hwPause() {
  if (dmaCh < 0) return;
  lcd_ll_enable_interrupt(&LCD_CAM, LCD_LL_EVENT_VSYNC_END, false);   // ไม่ให้ไดรเวอร์สั่ง DMA ใหม่
  if (useBounce) gdma_ll_tx_enable_interrupt(&GDMA, dmaCh, GDMA_LL_EVENT_TX_EOF, false);   // ไม่ให้ ISR เติม bounce (อ่าน PSRAM) ตอน cache ปิด
  esp_rom_delay_us(8);                                                 // เผื่อ ISR อีกคอร์กำลังทำงานอยู่
  lcd_ll_stop(&LCD_CAM);
  gdma_ll_tx_stop(&GDMA, dmaCh);
  flashPauses++;
}

// โหมด bounce: ไม่เริ่ม DMA เอง (เริ่มกลางเฟรม = ภาพขยับ/เติมผิดชุด) — แค่เปิดจอ แล้วให้ vsync ถัดไป
// ตั้งตัวนับ/ตำแหน่งใหม่ (onVsyncB) จากนั้นไดรเวอร์เติม bounce + เริ่ม DMA ที่ต้นเฟรมเอง
static void IRAM_ATTR hwResumeBounce() {
  lcd_ll_stop(&LCD_CAM);
  lcd_ll_fifo_reset(&LCD_CAM);
  needSync = true;
  lcd_ll_clear_interrupt_status(&LCD_CAM, LCD_LL_EVENT_VSYNC_END);
  lcd_ll_enable_interrupt(&LCD_CAM, LCD_LL_EVENT_VSYNC_END, true);
  lcd_ll_start(&LCD_CAM);
  resyncs++;
}
static bool IRAM_ATTR onVsyncB(esp_lcd_panel_handle_t, const esp_lcd_rgb_panel_event_data_t*, void*) {
  if (!bEof) return false;
  *bEof = 0;                                   // ทุก vsync: DMA จะเริ่มที่ชุด 0 → EOF ถัดไปต้องเป็นชุด 0 เสมอ
  if (needSync) {
    *bPos = 1 << 30;                           // บังคับไดรเวอร์เริ่มเติมใหม่จากต้นเฟรม
    needSync = false;
    gdma_ll_tx_clear_interrupt_status(&GDMA, dmaCh, GDMA_LL_EVENT_TX_EOF);
    gdma_ll_tx_enable_interrupt(&GDMA, dmaCh, GDMA_LL_EVENT_TX_EOF, true);
  }
  return false;
}

static void IRAM_ATTR hwResume() {
  if (dmaCh < 0) return;
  if (useBounce && bEof) { hwResumeBounce(); return; }
  // เหมือนที่ไดรเวอร์ทำตอนเริ่มส่งเฟรม: ล้าง FIFO แล้วเริ่มจากบรรทัดแรก
  gdma_ll_tx_reset_channel(&GDMA, dmaCh);
  lcd_ll_stop(&LCD_CAM);
  lcd_ll_fifo_reset(&LCD_CAM);
  gdma_ll_tx_set_desc_addr(&GDMA, dmaCh, dmaHead);
  gdma_ll_tx_start(&GDMA, dmaCh);
  esp_rom_delay_us(1);
  lcd_ll_start(&LCD_CAM);
  lcd_ll_clear_interrupt_status(&LCD_CAM, LCD_LL_EVENT_VSYNC_END);
  lcd_ll_enable_interrupt(&LCD_CAM, LCD_LL_EVENT_VSYNC_END, true);
  if (useBounce) {
    gdma_ll_tx_clear_interrupt_status(&GDMA, dmaCh, GDMA_LL_EVENT_TX_EOF);
    gdma_ll_tx_enable_interrupt(&GDMA, dmaCh, GDMA_LL_EVENT_TX_EOF, true);
  }
}

static esp_err_t IRAM_ATTR osStart(void* arg) {
  if (__atomic_fetch_add(&flashDepth, 1, __ATOMIC_SEQ_CST) == 0) hwPause();
  return origOs->start(arg);
}

// ---------- ซิงก์ bounce buffer ใหม่หลังหยุดจอ ----------
// ไดรเวอร์เลือกว่าจะเติม bounce ชุดไหนจาก "นับ EOF % 2" และ (โหมด restart ทุก vsync) ไม่เคยรีเซ็ตตัวนับนี้
// พอหยุดจอกลางเฟรมเพราะใช้แฟลช (เช่น บันทึกค่าหลังเปลี่ยนหน้า) ตัวนับอาจเหลือเลขคี่ → ต่อจากนั้นเติมผิดชุดตลอด
// = ภาพขยับ + เส้นจากแถวด้านบน ค้างจนกว่าจะใช้แฟลชอีกรอบ → แก้: ตั้งตำแหน่ง/ตัวนับ/ข้อมูลใน bounce ใหม่ให้ตรงต้นเฟรมเอง
static void locateBounce(uint32_t cbAddr) {
  const uint32_t* w = (const uint32_t*)panel;
  for (int i = 2; i < 160; i++) {
    if (!bbuf[0] && w[i] == FB_BYTES && w[i + 1] == BB_BYTES && esp_ptr_internal((void*)w[i - 2]) && esp_ptr_internal((void*)w[i - 1])) {
      bbuf[0] = (uint8_t*)w[i - 2]; bbuf[1] = (uint8_t*)w[i - 1];
    }
    if (!bEof && i >= 4 && w[i] == cbAddr && w[i - 1] == 0 && w[i - 2] == FB_BYTES / BB_BYTES) {
      bEof = (volatile size_t*)&w[i - 3]; bPos = (volatile int*)&w[i - 4];
    }
  }
  if (!(bbuf[0] && bEof)) { bbuf[0] = nullptr; bEof = nullptr; }
  Serial.printf("bounce resync %s\n", bEof ? "ready" : "NOT FOUND (ใช้แบบเดิม)");
}

static esp_err_t IRAM_ATTR osEnd(void* arg) {
  esp_err_t r = origOs->end(arg);      // เปิด cache คืนก่อน
  if (__atomic_sub_fetch(&flashDepth, 1, __ATOMIC_SEQ_CST) == 0) {
    if (useBounce && bEof) hwResume();   // เปิดจอ แล้วให้ vsync ถัดไปเริ่มเฟรมใหม่ให้ถูกจังหวะ
    else {
      hwResume();
      if (useBounce && panel) esp_lcd_rgb_panel_restart(panel);   // ให้ไดรเวอร์เติม bounce ใหม่ตั้งแต่ต้นเฟรมที่ vsync ถัดไป
    }
  }
  return r;
}

static void hookFlash() {
  if (origOs || !esp_flash_default_chip || !esp_flash_default_chip->os_func) return;
  origOs = esp_flash_default_chip->os_func;
  myOs = *origOs;
  myOs.start = osStart;
  myOs.end = osEnd;
  esp_flash_default_chip->os_func = &myOs;
}

static void findDma() {
  for (int i = 0; i < SOC_GDMA_PAIRS_PER_GROUP; i++) {
    if (GDMA.channel[i].out.peri_sel.sel == SOC_GDMA_TRIG_PERIPH_LCD0) {
      dmaHead = GDMA.channel[i].out.link.addr;
      dmaCh = i;
      return;
    }
  }
}

inline void paceCopy(uint16_t* dst, const uint16_t* src, size_t bytes);

// ---------- คุมความเร็วการคัดลอกก้อนใหญ่ใน PSRAM (รวมทุกคอร์/ทุกงาน) ----------
// จอต้องดึงภาพจาก PSRAM ตลอดเวลา ถ้า 2 คอร์ + งานรูป คัดลอกพร้อมกันเร็วเกิน จอดึงไม่ทัน → วูบมืด/ภาพเลื่อน/ซ้อน
// ทุกการคัดลอกก้อนใหญ่ต้อง "จองช่วงเวลา" ก่อน → รวมกันไม่เกิน PSRAM_COPY_MBPS
#ifndef PSRAM_COPY_MBPS
#define PSRAM_COPY_MBPS 20   // ทดสอบบนบอร์ดจริง: 20 ไม่วูบที่ 44 Hz (40 วูบหน้า GIF, 10 ก็วูบ)
#endif
static volatile uint32_t copyMBps = PSRAM_COPY_MBPS;   // ปรับได้จากเมนู COPY SPEED
static portMUX_TYPE gateMux = portMUX_INITIALIZER_UNLOCKED;
static uint32_t gateNext = 0;
// first = ไม่ต้องรอคิว (งานขึ้นจอ ต้องคัดลอกให้ทันจอไล่แสดง) แต่กันเวลาไว้ ให้คนอื่นรอแทน
inline void psramGate(size_t bytes, bool first = false) {
  uint32_t slot = (uint32_t)(bytes / (copyMBps ? copyMBps : 1)) + 1;   // ไมโครวินาที
  portENTER_CRITICAL(&gateMux);
  uint32_t now = (uint32_t)esp_timer_get_time();
  uint32_t start = (!first && (int32_t)(gateNext - now) > 0) ? gateNext : now;
  gateNext = ((int32_t)(gateNext - now) > 0 ? gateNext : now) + slot;
  portEXIT_CRITICAL(&gateMux);
  while ((int32_t)(start - (uint32_t)esp_timer_get_time()) > 0) {}
}

// ---------- คัดลอกเฉพาะส่วนที่เปลี่ยน ----------
// แบ่งจอเป็นแถบเล็กละ 4 แถว (68 แถบ) จำ "ลายนิ้วมือ" (hash) ของแต่ละแถบในบัฟเฟอร์หลังแต่ละชุดและบนจอ
// แถบที่เหมือนเดิมไม่ต้องคัดลอก → ลดงาน PSRAM ซึ่งเป็นคอขวดหลัก (ภาพนิ่ง/ตัวหนังสือที่ไม่เปลี่ยน ไม่ต้องย้ายทุกเฟรม)
static const int BAND_H = 4, NB = LCD_H / BAND_H;
static const size_t BAND_BYTES = (size_t)BAND_H * LCD_W * 2;
static const uint32_t NOHASH = 0x80000000u;          // "ไม่รู้" (hash จริงไม่มีบิตบนสุด)
static uint32_t bbHash[3][NB], fbHash[NB];
static bool bbFull[3] = {false, false, false};
static volatile uint32_t bandsCopied = 0;            // นับแถบที่คัดลอกขึ้นจอจริง (ดูใน Serial)
static volatile bool bandSkip = true;                // ทดสอบ: OFF = เขียนทุกแถบทุกเฟรม (ไม่ข้ามแถบที่ hash เหมือนเดิม)
static void resetHashes() {
  for (int b = 0; b < NB; b++) { bbHash[0][b] = bbHash[1][b] = bbHash[2][b] = fbHash[b] = NOHASH; }
}
static inline uint32_t hashRows(const uint16_t* p, size_t words32, uint32_t seed) {
  const uint32_t* q = (const uint32_t*)p;
  uint32_t h = 2166136261u ^ seed;
  for (size_t i = 0; i < words32; i++) h = (h ^ q[i]) * 16777619u;
  return (h ^ (h >> 15)) & 0x7FFFFFFFu;
}
inline int backIndex() { return wIdx; }
// ใส่แถบ dBand (แถวจริงบนจอ) ลงบัฟเฟอร์หลัง จากแถว 4 แถวในบัฟเฟอร์แถบ (ข้ามถ้าเหมือนของเดิมในบัฟเฟอร์นี้)
inline void putBand(int dBand, const uint16_t* src, bool flip) {
  int w = wIdx;
  uint32_t h = hashRows(src, BAND_BYTES / 4, flip ? 0x5bd1e995u : 0);
  if (bandSkip && bbHash[w][dBand] == h) return;
  uint16_t* d = bb[w] + (size_t)dBand * BAND_H * LCD_W;
  psramGate(BAND_BYTES);
  if (!flip) memcpy(d, src, BAND_BYTES);
  else
    for (int r = 0; r < BAND_H; r++) {      // กลับจอ 180°: แถวกลับหัว + กลับซ้ายขวา
      const uint16_t* s = src + r * LCD_W;
      uint16_t* o = d + (BAND_H - 1 - r) * LCD_W + LCD_W - 1;
      for (int x = 0; x < LCD_W; x++) *o-- = s[x];
    }
  if (!noFb) esp_cache_msync(d, BAND_BYTES, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_UNALIGNED);
  bbHash[w][dBand] = h;
}
// ปรับสีตอนขึ้นจอ (จอ TN มองตรง ๆ แล้วซีด): ระดับ 0 = ปิด · 1-4 = มืดช่วงกลางลง (แกมม่า) ให้สีดูเข้มขึ้น
//  ใช้ตาราง 3 ชุด (แดง 5 บิต / เขียว 6 บิต / น้ำเงิน 5 บิต) — มีผลเฉพาะจอที่ไม่ขยายภาพ (Panlee / VIEWE 480x272)
static uint16_t gLR[32], gLG[64], gLB[32];
static volatile bool gamOn = false;
static int gamLvl = 0;
inline void setGamma(int lvl) {
  lvl = constrain(lvl, 0, 4);
  gamLvl = lvl;
  if (lvl) {
    float g = 1.0f + 0.15f * lvl;      // 1.15 / 1.30 / 1.45 / 1.60
    for (int i = 0; i < 32; i++) {
      int v = (int)(powf(i / 31.f, g) * 31.f + 0.5f);
      gLR[i] = v << 11;
      gLB[i] = v;
    }
    for (int i = 0; i < 64; i++) gLG[i] = (int)(powf(i / 63.f, g) * 63.f + 0.5f) << 5;
  }
  gamOn = lvl != 0;
  for (int b = 0; b < NB; b++) fbHash[b] = NOHASH;   // ขึ้นใหม่ทั้งจอด้วยสีใหม่
}
static inline uint16_t gamPx(uint16_t p) { return gLR[p >> 11] | gLG[(p >> 5) & 63] | gLB[p & 31]; }

// เขียนแถบ b จากบัฟเฟอร์หลังลงจอ (7B: ขยาย 2 เท่า = 8 แถวจริง)
static inline void bandToFb(int b, const uint16_t* src) {
#if DIDI_7B
  uint16_t* d0 = fb + (size_t)(LCD_OY + b * BAND_H * 2) * PW;
  for (int r = 0; r < BAND_H; r++) {
    const uint16_t* s = src + r * LCD_W;
    uint32_t* d = (uint32_t*)(d0 + (size_t)(r * 2) * PW + LCD_OX);
    for (int x = 0; x < LCD_W; x++) { uint32_t v = s[x]; d[x] = v | (v << 16); }
    memcpy(d + PW / 2, d, LCD_W * 4);
  }
  esp_cache_msync(d0, (size_t)PW * BAND_H * 2 * 2, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_UNALIGNED);
#elif VW_BIG
  int y0 = (b * BAND_H * 5 + 2) / 3, y1 = ((b + 1) * BAND_H * 5 + 2) / 3;   // แถวจอที่มาจากแถบนี้
  if (y1 > LCD_SH) y1 = LCD_SH;
  int prev = -1;
  for (int ly = y0; ly < y1; ly++) {
    uint32_t* d = (uint32_t*)(fb + (size_t)(LCD_OY + ly) * PW);
    int sy = ly * 3 / 5 - b * BAND_H;
    if (sy == prev) memcpy(d, d - PW / 2, PW * 2);
    else { vwRow(src + sy * LCD_W, d); prev = sy; }
  }
  esp_cache_msync(fb + (size_t)(LCD_OY + y0) * PW, (size_t)(y1 - y0) * PW * 2, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_UNALIGNED);
#else
  size_t o = (size_t)b * BAND_H * LCD_W;
  if (gamOn) {
    const uint32_t* s = (const uint32_t*)src;
    uint32_t* d = (uint32_t*)(fb + o);
    for (int i = 0; i < BAND_H * LCD_W / 2; i++) {
      uint32_t v = s[i];
      d[i] = gamPx(v & 0xFFFF) | ((uint32_t)gamPx(v >> 16) << 16);
    }
  } else memcpy(fb + o, src, BAND_BYTES);
  esp_cache_msync(fb + o, BAND_BYTES, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_UNALIGNED);
#endif
}
#if DIDI_7B
static const size_t BAND_COST = BAND_BYTES * 5;   // อ่าน 1 + เขียน 4 (ขยาย 2x2)
#elif VW_BIG
static const size_t BAND_COST = BAND_BYTES * 4;   // อ่าน 1 + เขียน ~2.8 (ขยาย 5/3 x 5/3)
#else
static const size_t BAND_COST = BAND_BYTES * 2;
#endif

// คัดลอกบัฟเฟอร์หลัง p ขึ้นจอ เฉพาะแถบที่ต่างจากบนจอ
static void copyChanged(int p) {
  if (bbFull[p]) {
#if DIDI_7B || VW_BIG
    for (int b = 0; b < NB; b++) { psramGate(BAND_COST); bandToFb(b, bb[p] + (size_t)b * BAND_H * LCD_W); }
#else
    if (gamOn) for (int b = 0; b < NB; b++) { psramGate(BAND_COST); bandToFb(b, bb[p] + (size_t)b * BAND_H * LCD_W); }
    else paceCopy(fb, bb[p], FB_BYTES);
#endif
    for (int b = 0; b < NB; b++) fbHash[b] = NOHASH;
    bandsCopied += NB;
    return;
  }
  int n = 0;
  // คุมความเร็วคัดลอกเอง (ตอนเปลี่ยนหน้า ทุกแถบเปลี่ยน → คัดลอกรวดเดียวทั้งจอ PSRAM แน่น
  //  ไดรเวอร์เติม bounce ไม่ทัน → ขอบซ้ายมีเส้นจากแถวด้านบน) — ทั้งจอที่ 40 MB/s ≈ 13 ms ยังเร็วกว่าจอไล่แสดง
  uint32_t slot = (uint32_t)(BAND_COST / (copyMBps ? copyMBps : 1)) + 1;
  uint32_t due = (uint32_t)esp_timer_get_time();
  for (int b = 0; b < NB; b++) {
    if (bbHash[p][b] == fbHash[b]) continue;
    size_t o = (size_t)b * BAND_H * LCD_W;
    psramGate(BAND_COST, true);               // อ่าน+เขียน PSRAM (งานขึ้นจอมาก่อน)
    if (useBounce) while ((int32_t)(due - (uint32_t)esp_timer_get_time()) > 0) {}
    bandToFb(b, bb[p] + o);
    fbHash[b] = bbHash[p][b];
    due += slot;
    if (!useBounce && ++n % 2 == 0) esp_rom_delay_us(60);   // จังหวะเดิมที่ทดสอบแล้วภาพนิ่ง (โหมดไม่ใช้ bounce)
    else if (useBounce) ++n;
  }
  bandsCopied += n;
}

// งานคัดลอกภาพขึ้นจอ (คอร์ 1): รอ vsync แล้วคัดลอกทั้งจอ ระหว่างนั้นโปรแกรมหลักวาดเฟรมถัดไปลงอีกบัฟเฟอร์ได้เลย
static void presenter(void*) {
  uint32_t lastF = 0;
  for (;;) {
    xSemaphoreTake(pendSem, portMAX_DELAY);
    int p = pending;
    if (p < 0) continue;
    int miss = 0;
    do {
      xSemaphoreTake(vsyncSem, 0);
      bool got = xSemaphoreTake(vsyncSem, pdMS_TO_TICKS(60)) == pdTRUE;
      if (got || flashDepth) miss = 0;          // นับเฉพาะที่ไม่มี vsync ติดกัน
      else if ((!useBounce || bEof) && ++miss >= 3) {
        // ไม่มี vsync มา 180 ms → จอค้าง (DMA หยุด) → ปลุกใหม่
        miss = 0;
        recovers++;
        hwResume();   // (โหมด bounce: เปิดจอแล้วให้ vsync เริ่มเฟรมใหม่เอง)
      }
    } while ((int)(frames - lastF) < minVsyncs);
    copyChanged(p);
    lastF = frames;
    pending = -1;
    copied++;
    xSemaphoreGive(doneSem);
  }
}

static bool usePresenter = false;

// hz = อัตรารีเฟรช (ตั้งตอนเริ่มเท่านั้น — เปลี่ยนระหว่างทำงานแล้วเสี่ยงดับ), every = ขึ้นภาพทุกกี่ vsync
// presenter = false → คัดลอกขึ้นจอเองในโปรแกรมหลักแบบเดิม (โหมดปลอดภัย)
inline bool begin(int hz = 44, int every = 1, bool presenter = true, bool bounce = false) {
  esp_lcd_rgb_panel_config_t c;
  memset(&c, 0, sizeof(c));
  c.clk_src = LCD_CLK_SRC_DEFAULT;
  c.timings.pclk_hz = hz == 44 ? LCD_PCLK_HZ : (uint32_t)hz * DOTS_PER_FRAME;   // 44 Hz = 10 MHz พอดี (แบบที่ใช้ได้)
  minVsyncs = every < 1 ? 1 : every;
  c.timings.h_res = PW;
  c.timings.v_res = PH;
#if DIDI_7B
  if (c.timings.pclk_hz > LCD_PCLK_HZ) c.timings.pclk_hz = LCD_PCLK_HZ;
  bool isr7 = bounce;                          // เมนู BOUNCE ON = ขยายภาพตอนเติม bounce (ลื่นสุด) · OFF = ภาพ 1024x600 ใน PSRAM แบบเดิม
  bounce = true;                               // 1024x600 ต้องใช้ bounce buffer เสมอ (PSRAM ไม่ทัน)
  ws7b::begin();                               // เปิด VCOM / รีเซ็ตทัช (ไฟจอยังปิด)
  c.timings.hsync_pulse_width = 162;
  c.timings.hsync_back_porch = 152;
  c.timings.hsync_front_porch = 48;
  c.timings.vsync_pulse_width = 45;
  c.timings.vsync_back_porch = 13;
  c.timings.vsync_front_porch = 3;
  c.timings.flags.pclk_active_neg = 1;
  c.data_width = 16;
  c.num_fbs = 1;
  c.dma_burst_size = 64;
  c.hsync_gpio_num = 46;
  c.vsync_gpio_num = 3;
  c.de_gpio_num = 5;
  c.pclk_gpio_num = 7;
  c.disp_gpio_num = -1;
  // B3-B7, G2-G7, R3-R7
  const int data[16] = {14, 38, 18, 17, 10, 39, 0, 45, 48, 47, 21, 1, 2, 42, 41, 40};
#elif DIDI_VW43
  if (c.timings.pclk_hz > LCD_PCLK_HZ) c.timings.pclk_hz = LCD_PCLK_HZ;
#if VW_BIG
  bool isr7 = bounce;                          // เมนู BOUNCE ON = ขยายภาพตอนเติม bounce · OFF = ภาพ 800x480 ใน PSRAM
  bounce = true;                               // 800x480 ใช้ bounce buffer เสมอ
  c.timings.hsync_pulse_width = 4;
  c.timings.hsync_back_porch = 40;
  c.timings.hsync_front_porch = 20;
  c.timings.vsync_pulse_width = 4;
  c.timings.vsync_back_porch = 16;
  c.timings.vsync_front_porch = 16;
#else
  c.timings.hsync_pulse_width = 4;             // จอ 480x272 (ค่าจาก BSP ของ VIEWE)
  c.timings.hsync_back_porch = 43;
  c.timings.hsync_front_porch = 8;
  c.timings.vsync_pulse_width = 4;
  c.timings.vsync_back_porch = 12;
  c.timings.vsync_front_porch = 8;
#endif
  pinMode(PIN_BL, OUTPUT);
  digitalWrite(PIN_BL, LOW);                   // ไฟจอปิดไว้ก่อน (ไม่เห็นภาพขาว/ขยะตอนเริ่ม)
  vw43::begin();                               // รีเซ็ต + หาทัช GT911
  c.timings.flags.pclk_active_neg = 1;
  c.data_width = 16;
  c.num_fbs = 1;
  c.dma_burst_size = 64;
  c.hsync_gpio_num = 39;
  c.vsync_gpio_num = 41;
  c.de_gpio_num = 40;
  c.pclk_gpio_num = 42;
  c.disp_gpio_num = -1;
  // B0-B4, G0-G5, R0-R4 (ตาม BSP ของ VIEWE)
  const int data[16] = {8, 3, 46, 9, 1, 5, 6, 7, 15, 16, 4, 45, 48, 47, 21, 14};
#else
  c.timings.hsync_pulse_width = 10;
  c.timings.hsync_back_porch = 80;
  c.timings.hsync_front_porch = 60;
  c.timings.vsync_pulse_width = 10;
  c.timings.vsync_back_porch = 20;
  c.timings.vsync_front_porch = 60;
  c.timings.flags.pclk_active_neg = 1;
  c.data_width = 16;
  c.num_fbs = 1;
  c.dma_burst_size = 64;
  c.hsync_gpio_num = 47;
  c.vsync_gpio_num = 48;
  c.de_gpio_num = 40;
  c.pclk_gpio_num = 14;
  c.disp_gpio_num = -1;
  const int data[16] = {9, 10, 11, 12, 13, 16, 17, 18, 8, 3, 46, 4, 5, 6, 7, 15};
#endif
  for (int i = 0; i < 16; i++) c.data_gpio_nums[i] = data[i];
  c.flags.fb_in_psram = 1;
  if (bounce) c.bounce_buffer_size_px = PW * BB_LINES;
#if DIDI_7B || VW_BIG
  // โหมดขยายใน ISR: bounce 4 แถว (RAM ภายในน้อยลง) → เหลือ RAM ให้วาด 2 คอร์ได้
  if (isr7) c.bounce_buffer_size_px = PW * 4;
#endif
#if DIDI_7B || VW_BIG
  if (isr7) { c.flags.no_fb = 1; c.num_fbs = 0; }
#else
  if (bounce && LCD_NOFB) { c.flags.no_fb = 1; c.num_fbs = 0; }
#endif   // no_fb ห้ามตั้ง num_fbs   // 2 × 8 แถวใน RAM ภายใน (ทดสอบแล้ว: 16 แถว RAM ไม่พอวาด 2 คอร์ + ภาพเลื่อน)
  useBounce = bounce;
#if DIDI_7B || VW_BIG
  noFb = isr7;
#else
  noFb = bounce && LCD_NOFB;
#endif
  // บัฟเฟอร์ของเราต้องพร้อมก่อนเริ่มจอ (โหมด bounce จอดึงภาพจากบัฟเฟอร์นี้ทันที)
  for (int i = 0; i < (noFb ? 3 : 2); i++) {
    bb[i] = (uint16_t*)heap_caps_aligned_alloc(64, BBUF_BYTES, MALLOC_CAP_SPIRAM);
    if (!bb[i]) return false;
    memset(bb[i], 0, BBUF_BYTES);
  }
  front = 0; ready = -1; wIdx = 1;
  resetHashes();
  vsyncSem = xSemaphoreCreateBinary();
  if (esp_lcd_new_rgb_panel(&c, &panel) != ESP_OK) {
    if (!bounce) return false;
    // เริ่มโหมด bounce ไม่ได้ → ถอยไปโหมดเดิม (ไม่ให้จอดำ)
    Serial.println("LCD bounce/no_fb init failed -> fallback normal mode");
    c.bounce_buffer_size_px = 0; c.flags.no_fb = 0; c.num_fbs = 1;
    bounce = false; useBounce = false; noFb = false;
    heap_caps_free(bb[2]); bb[2] = nullptr;
    if (esp_lcd_new_rgb_panel(&c, &panel) != ESP_OK) return false;
  }
  esp_lcd_rgb_panel_event_callbacks_t cb;
  memset(&cb, 0, sizeof(cb));
  // โหมด bounce: จอดึงภาพจาก fb ล่วงหน้าเป็นช่วง ๆ — รอบสุดท้ายของเฟรมดึงเสร็จ = ปลอดภัยที่จะคัดลอกภาพใหม่ลง fb
  // (ถ้ารอ vsync ไดรเวอร์จะเติม bounce ช่วงบนของเฟรมถัดไปไปก่อนแล้ว → แถวบน ๆ เป็นภาพเก่า เห็นเป็นเส้นรอยต่อ)
#if DIDI_7B
  if (noFb) cb.on_bounce_empty = onBounce7b;
#elif VW_BIG
  if (noFb) cb.on_bounce_empty = onBounceVw;
#else
  if (noFb) cb.on_bounce_empty = onBounce;
#endif
  else if (bounce) { cb.on_frame_buf_complete = onVsync; cb.on_vsync = onVsyncB; }
  else cb.on_vsync = onVsync;
  esp_lcd_rgb_panel_register_event_callbacks(panel, &cb, nullptr);
  esp_lcd_panel_reset(panel);
  esp_lcd_panel_init(panel);
  if (!noFb) {
    void* a = nullptr;
    if (esp_lcd_rgb_panel_get_frame_buffer(panel, 1, &a) != ESP_OK || !a) return false;
    fb = (uint16_t*)a;
    memset(fb, 0, FB_BYTES);
    esp_cache_msync(fb, FB_BYTES, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_UNALIGNED);
  }
#if !DIDI_7B
  ledcAttach(PIN_BL, 5000, 8);
  ledcWrite(PIN_BL, 0);
#endif
  delay(30);                 // ให้จอส่งภาพไปสักเฟรมก่อน ค่อยจำตำแหน่ง DMA
  findDma();
  if (useBounce && !noFb) locateBounce((uint32_t)(void*)onVsync);
  hookFlash();
  curHz = hz;
  Serial.printf("LCD stream %d Hz (every %d), DMA ch %d head 0x%05x, flash hook %s, presenter %s, bounce %s\n", hz, minVsyncs, dmaCh,
                (unsigned)dmaHead, origOs ? "on" : "OFF", presenter ? "on" : "off", bounce ? "on" : "off");
  if (presenter && !noFb) {
    pendSem = xSemaphoreCreateBinary();
    doneSem = xSemaphoreCreateBinary();
    usePresenter = xTaskCreatePinnedToCore(lcd::presenter, "lcd", 4096, nullptr, 6, nullptr, 1) == pdPASS;
  }
  
  return true;
}

inline bool ok() { return noFb ? (bb[0] && bb[1] && bb[2]) : (fb && bb[0] && bb[1]); }

// คัดลอกลง PSRAM ทีละช่วงเล็ก ๆ เว้นจังหวะให้จออ่าน PSRAM ได้ (คัดลอกรวดเดียว → บรรทัดเลื่อน ภาพซ้อน)
inline void paceCopy(uint16_t* dst, const uint16_t* src, size_t bytes) {
  const size_t CH = LCD_W * 2 * 8;   // (คัดลอกลงบัฟเฟอร์หลังขนาดภาพวาดเท่านั้น)
  uint8_t* d = (uint8_t*)dst;
  const uint8_t* s = (const uint8_t*)src;
  for (size_t o = 0; o < bytes; o += CH) {
    size_t n = bytes - o < CH ? bytes - o : CH;
    psramGate(n * 2);
    memcpy(d + o, s + o, n);
    esp_cache_msync(d + o, n, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_UNALIGNED);
  }
}
static uint16_t* dummy = nullptr;   // ถ้าจอเริ่มไม่ได้ วาดลงที่นี่แทน (ไม่ค้าง)
inline uint16_t* back() {
  if (!ok()) { if (!dummy) dummy = (uint16_t*)heap_caps_malloc(BBUF_BYTES, MALLOC_CAP_SPIRAM); return dummy; }
  return bb[wIdx];
}

// ส่งเฟรมที่วาดเสร็จให้งาน lcd ขึ้นจอที่ vsync ถัดไป แล้วสลับไปวาดอีกบัฟเฟอร์
// (ถ้าเฟรมก่อนยังไม่ได้ขึ้นจอ รอก่อน — บัฟเฟอร์ที่จะวาดต่อต้องคัดลอกเสร็จแล้ว)
inline void present() {
  if (!ok()) { delay(16); return; }
  if (noFb) {
    // รอให้เฟรมที่ส่งไปก่อนหน้าขึ้นจอก่อน (ไม่วาดเร็วกว่าจอ) แล้วส่งเฟรมนี้ ไปวาดชุดที่ว่าง
    uint32_t t0 = millis();
    while (ready >= 0 && millis() - t0 < 120) xSemaphoreTake(vsyncSem, pdMS_TO_TICKS(30));
    portENTER_CRITICAL(&swapMux);
    ready = wIdx;
    int nx = 3 - front - wIdx;
    portEXIT_CRITICAL(&swapMux);
    wIdx = nx;
    handed++; copied++;
    bandsCopied += NB;
    return;
  }
  if (!usePresenter) {                       // แบบเดิม: รอ vsync แล้วคัดลอกเอง
    xSemaphoreTake(vsyncSem, 0);
    xSemaphoreTake(vsyncSem, pdMS_TO_TICKS(60));
    copyChanged(wIdx);
    bbFull[wIdx] = false;
    return;
  }
  while (copied != handed) xSemaphoreTake(doneSem, pdMS_TO_TICKS(50));
  pending = wIdx;
  handed++;
  xSemaphoreGive(pendSem);
  wIdx ^= 1;
  bbFull[wIdx] = false;                      // ชุดที่จะวาดต่อ: คัดลอกเสร็จแล้ว ใช้ hash ตามปกติ
}
// ส่งขึ้นจอทั้งภาพ (ใช้เมื่อวาดลง back() ตรง ๆ ไม่ผ่าน putBand เช่น โลโก้/หน้าจอแจ้งปัญหา)
inline void presentFull() {
  if (!ok()) return;
  int w = wIdx;
  bbFull[w] = true;
  for (int b = 0; b < NB; b++) bbHash[w][b] = NOHASH;
  present();
}
// รอจนเฟรมล่าสุดขึ้นจอจริง (ใช้ตอนเปิดเครื่อง/หน้าจอแจ้งปัญหา)
inline void flush() {
  if (!ok()) return;
  if (noFb) { uint32_t t0 = millis(); while (ready >= 0 && millis() - t0 < 200) xSemaphoreTake(vsyncSem, pdMS_TO_TICKS(30)); return; }
  if (!usePresenter) return;
  while (copied != handed) xSemaphoreTake(doneSem, pdMS_TO_TICKS(50));
}

#if DIDI_7B
inline void brightness(int pct) { ws7b::brightness(pct); }
#else
inline void brightness(int pct) { ledcWrite(PIN_BL, constrain(pct, 0, 100) * 255 / 100); }
#endif

}  // namespace lcd
