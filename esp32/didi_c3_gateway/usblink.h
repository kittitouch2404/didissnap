// usblink.h — ต่อคอม (โปรแกรม Didissnap บน Windows) ผ่านสาย USB
//  ใช้พอร์ต Serial เดียวกับ log: แพ็กเก็ตเป็นบรรทัด "~" + base64 + "\n" (แบบเดียวกับ Bluetooth ธรรมดา)
//  บรรทัดอื่น (log) โปรแกรมทิ้งเอง · เริ่มส่งค่าเมื่อคอมส่งแพ็กเก็ตมา (ping ทุก ~1.5 วิ) เงียบเกิน 6 วิ = เลิกส่ง
//  สาย USB = มีของอยู่ในมือ → ไม่ต้องจับคู่ (ดู doAuth ใน linkcore.h)
#pragma once
#include <Arduino.h>
#include "mbedtls/base64.h"
#include "linkcore.h"

namespace c3ble {

static void usbTx(const uint8_t* d, int n) {
  if (n <= 0 || n > 200) return;
  unsigned char b[300];
  size_t o = 0;
  b[0] = '~';
  if (mbedtls_base64_encode(b + 1, sizeof(b) - 3, &o, d, n) != 0) return;
  b[1 + o] = '\n';
  // จอ/คอมรับไม่ทัน (สายสัญญาณไม่ดี / โฮสต์ช้า) → ทิ้งทั้งบรรทัด ห้ามรอ: เดิมรอครั้งละ ~0.1 วิ ต่อแพ็กเก็ต loop ค้างรอบละหลายวินาที
  //  เต็มค้าง: ลองเขียนทุก 0.25 วิ (รอไม่เกิน ~10 ms) เพื่อปลุกตัวส่งของ USB หลังสายรีเซ็ต ไม่งั้นค้างถาวร
  static uint32_t kick = 0;
  if (Serial.availableForWrite() < (int)o + 2) {
    if (millis() - kick < 250) return;
    kick = millis();
  }
  Serial.write(b, o + 2);
}

inline void usbBegin() { usbSend = usbTx; }

// เรียกใน loop(): รับบรรทัดจากคอม → แพ็กเก็ต
inline void usbTick() {
  static char line[300];
  static int ln = 0;
  int budget = 600;
  while (budget-- > 0 && Serial.available()) {
    int c = Serial.read();
    if (c < 0) break;
    if (c == '\n' || c == '\r') {
      if (ln > 1 && line[0] == '~') {
        uint8_t d[220];
        size_t n = 0;
        if (mbedtls_base64_decode(d, sizeof(d), &n, (const unsigned char*)line + 1, ln - 1) == 0 && n >= 5) usbIn(d, (int)n);
      }
      ln = 0;
    } else if (ln < (int)sizeof(line) - 1) {
      line[ln++] = (char)c;
    } else {
      ln = 0;
    }
  }
}

}  // namespace c3ble
