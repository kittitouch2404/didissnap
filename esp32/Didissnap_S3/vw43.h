// vw43.h — อุปกรณ์บนบอร์ด VIEWE UEDX80480043E-WB-A / WB-B (ESP32-S3 N16R8, จอ RGB 4.3" 480x272 หรือ 800x480)
//  ขาจาก BSP ของผู้ผลิต (viewesmart/bsp_uedx80480043_wb_a):
//  - ไฟจอ GPIO2 (PWM, HIGH = ติด) — คุมใน lcd.h
//  - ทัช GT911: SDA 19 · SCL 20 · RST 38 · INT ไม่ได้ต่อ (เลยเลือกที่อยู่ไม่ได้ → ลองทั้ง 0x5D / 0x14)
//    ขา 19/20 เป็นขา USB ของชิปด้วย → บอร์ดนี้ใช้ช่อง "UART" (CH340) สำหรับแฟลช/ดู Serial
#pragma once
#include <Arduino.h>
#include <Wire.h>
#include "board.h"
#include "soc/usb_serial_jtag_reg.h"

namespace vw43 {

static const int SDA = 19, SCL = 20, TP_RST = 38;
#if VW43_800
static const int SW = 800, SH = 480;  // พิกัดจอจริง
#else
static const int SW = 480, SH = 272;  // พิกัดจอจริง (จอ 480x272)
#endif
static uint8_t tpAddr = 0;
static int xMax = SW, yMax = SH;      // ความละเอียดที่ GT911 ตั้งไว้ (อ่านจากชิป)
static volatile bool down[2] = {false, false};   // ครึ่งขวา/ซ้ายที่กดอยู่ (ตอนเปิดเครื่อง: แตะเพื่อข้ามโลโก้)
static bool touching = false;
static int tx = 0, ty = 0;            // จุดแตะล่าสุด (พิกัดจอจริง 800x480)
static bool flip = false;             // จอกลับหัว → สลับซ้าย/ขวา

static bool gtWr(uint16_t reg, uint8_t v) {
  Wire.beginTransmission(tpAddr);
  Wire.write(reg >> 8); Wire.write(reg & 0xFF); Wire.write(v);
  return Wire.endTransmission() == 0;
}
static int gtRd(uint16_t reg, uint8_t* b, int n) {
  Wire.beginTransmission(tpAddr);
  Wire.write(reg >> 8); Wire.write(reg & 0xFF);
  if (Wire.endTransmission(false) != 0) return -1;
  int got = Wire.requestFrom((int)tpAddr, n);
  for (int i = 0; i < got; i++) b[i] = Wire.read();
  return got;
}

static void probe() {
  for (uint8_t a : {(uint8_t)0x5D, (uint8_t)0x14}) {
    Wire.beginTransmission(a);
    if (Wire.endTransmission() == 0) { tpAddr = a; break; }
  }
  if (!tpAddr) return;
  uint8_t c[4];
  if (gtRd(0x8048, c, 4) == 4) {                       // ความละเอียดที่ตั้งไว้ในชิป (ถ้าไม่ใช่ 800x480 จะย่อ/ขยายให้)
    int x = c[0] | (c[1] << 8), y = c[2] | (c[3] << 8);
    if (x >= 100 && x <= 4096 && y >= 100 && y <= 4096) { xMax = x; yMax = y; }
  }
}

// เรียกก่อนเปิดจอ
inline bool begin() {
  CLEAR_PERI_REG_MASK(USB_SERIAL_JTAG_CONF0_REG, USB_SERIAL_JTAG_USB_PAD_ENABLE);   // ขา 19/20 ใช้เป็น I2C ของทัช ไม่ใช่ USB
  pinMode(TP_RST, OUTPUT);
  digitalWrite(TP_RST, LOW);
  delay(10);
  digitalWrite(TP_RST, HIGH);
  delay(100);                                          // ผู้ผลิตบอก: 10 ms ไม่พอบนบอร์ดนี้
  Wire.begin(SDA, SCL, 400000);
  Wire.setTimeOut(20);
  probe();
  Serial.printf("[VW43] touch GT911 %s (0x%02X) %dx%d\n", tpAddr ? "ok" : "MISSING", tpAddr, xMax, yMax);
  return true;
}

// อ่านทัช (เรียกใน loop)
inline void loop() {
  static uint32_t last = 0, lastTouch = 0, lastProbe = 0;
  uint32_t now = millis();
  if (!tpAddr) {
    if (now - lastProbe > 2000) { lastProbe = now; probe(); if (tpAddr) Serial.printf("[VW43] touch found 0x%02X\n", tpAddr); }
    return;
  }
  if (now - last < 15) return;
  last = now;
  uint8_t st = 0;
  if (gtRd(0x814E, &st, 1) != 1) return;
  if (st & 0x80) {
    int n = st & 0x0F;
    if (n > 0) {
      uint8_t p[4];
      if (gtRd(0x8150, p, 4) == 4) {
        int x = p[0] | (p[1] << 8), y = p[2] | (p[3] << 8);
        tx = constrain(x * SW / xMax, 0, SW - 1);
        ty = constrain(y * SH / yMax, 0, SH - 1);
        touching = true;
        bool right = tx >= SW / 2;
        if (flip) right = !right;
        down[0] = right;
        down[1] = !right;
        lastTouch = now;
      }
    } else {
      down[0] = down[1] = false;
      touching = false;
    }
    gtWr(0x814E, 0);
  } else if (now - lastTouch > 150) {
    down[0] = down[1] = false;
    touching = false;
  }
}

inline bool any() { return down[0] || down[1]; }

}  // namespace vw43
