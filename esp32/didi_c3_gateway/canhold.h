// canhold.h — รถ (CAN) เงียบชั่วคราว: ตัดสินว่ารอ / กู้ตัวรับส่ง / ถือว่าหลุดจริง
//  เดิม: ไม่ตอบ 8 คำถามติดกัน (~0.6 วิ) = หลุด → ไล่หารถใหม่หมด จอขึ้น "กำลังเชื่อมต่อ" หลายวินาที
//  ใหม่: ต้องเงียบต่อเนื่องเกิน HOLD_MS ถึงถือว่าหลุด · ระหว่างนั้นถามต่อ + กู้ CAN ที่หยุดทำงานเอง (bus-off)
//  ไม่มีโค้ดของบอร์ดในไฟล์นี้ → ทดสอบบนคอมได้ (test/native/canhold_test.cpp)
#pragma once
#include <stdint.h>

struct CanHold {
  static const uint32_t HOLD_MS = 4000;
  enum Act { WAIT, BROADCAST, LOST };
  bool gap = false;         // กำลังเงียบอยู่
  bool wasPhys = false;     // ก่อนเงียบถามตรงกล่องอยู่ → หายเงียบแล้วกลับไปถามตรง (เร็วกว่า)
  uint8_t physTries = 0;    // กลับไปถามตรงแล้วเงียบอีก กี่ครั้ง (เกิน 3 = ถามทุกกล่องไปเลย)
  uint16_t count = 0;       // เงียบไปแล้วกี่ครั้งตั้งแต่เปิดกล่อง

  void reset() { gap = false; wasPhys = false; physTries = 0; }

  // ไม่ตอบครบชุด (8 คำถามติดกัน) · silentMs = เงียบมานานเท่าไหร่
  Act onFails(uint32_t silentMs, bool physical) {
    if (silentMs >= HOLD_MS) return LOST;
    gap = true;
    if (physical) { wasPhys = true; return BROADCAST; }
    return WAIT;
  }
  // ได้คำตอบแล้ว · คืน true = เพิ่งหายเงียบ (*phys = ให้กลับไปถามตรงกล่อง)
  bool onOk(bool* phys) {
    if (!gap) return false;
    gap = false;
    count++;
    *phys = wasPhys && physTries < 3;
    if (*phys) physTries++;
    wasPhys = false;
    return true;
  }
};
