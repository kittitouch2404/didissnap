// canwatch.h — ฟังเฟรมที่รถส่งเอง (ไฟเลี้ยว / ไฟหน้า ฯลฯ) ไปพร้อมกับถาม OBD ตามปกติ
//  แอปบอก ID (11 บิต) + บิตที่สนใจ สูงสุด 6 ID · กล่องเก็บเฟรมล่าสุดไว้ แล้วส่งให้แอปเมื่อบิตนั้นเปลี่ยน / ทุก 0.5 วิ
//  ฟังอย่างเดียว ไม่มีการส่งอะไรออกบัสเพิ่ม · ไม่มีโค้ดของบอร์ดในไฟล์นี้ → ทดสอบบนคอมได้ (test/native/canwatch_test.cpp)
#pragma once
#include <stdint.h>
#include <string.h>

struct CanWatch {
  static const int MAX = 6;
  static const int ENT = 10;           // ไบต์ต่อ 1 รายการในแพ็กเก็ต: id (2 ไบต์ ต่ำก่อน) + มาสก์ 8 ไบต์
  static const uint32_t FRESH = 1500;  // เฟรมเก่ากว่านี้ = รถเลิกส่งแล้ว ไม่ส่งต่อให้แอป
  struct Ent {
    uint16_t id;
    uint8_t mask[8], dlc, d[8];
    bool seen, dirty;
    uint32_t at;
  };
  Ent e[MAX] = {};
  volatile uint8_t n = 0;

  // ตั้งรายการจากแอป · คืน true = รายการเปลี่ยน
  bool set(const uint8_t* p, int k) {
    if (k > MAX) k = MAX;
    bool ch = k != n;
    for (int i = 0; i < k && !ch; i++) ch = e[i].id != idAt(p, i) || memcmp(e[i].mask, p + i * ENT + 2, 8);
    if (!ch) return false;
    n = 0;
    for (int i = 0; i < k; i++) {
      e[i] = Ent();
      e[i].id = idAt(p, i);
      memcpy(e[i].mask, p + i * ENT + 2, 8);
    }
    n = k;
    return true;
  }
  // เฟรม 11 บิตที่รับได้ทุกเฟรมผ่านตรงนี้
  void tap(uint32_t id, uint8_t dlc, const uint8_t* d, uint32_t now) {
    for (int i = 0; i < n; i++) {
      Ent& x = e[i];
      if (x.id != id) continue;
      if (dlc > 8) dlc = 8;
      uint8_t df = !x.seen || x.dlc != dlc;
      for (int k = 0; k < dlc; k++) df |= (x.d[k] ^ d[k]) & x.mask[k];
      if (df) x.dirty = true;
      memset(x.d, 0, 8);
      memcpy(x.d, d, dlc);
      x.dlc = dlc; x.seen = true; x.at = now;
      return;
    }
  }
  bool dirty() const {
    for (int i = 0; i < n; i++) if (e[i].dirty) return true;
    return false;
  }
  bool fresh(int i, uint32_t now) const { return e[i].seen && (int32_t)(now - e[i].at) < (int32_t)FRESH; }   // มีเครื่องหมาย: เฟรมอาจใหม่กว่า now (อีก task เขียน)

  // ---- ตัวกรองฮาร์ดแวร์ (TWAI แบบ 2 ตัวกรอง)
  //  ตัวกรอง 1 (16 บิตบน): ID 11 บิต 0x700-0x7FF เหมือนเดิม
  //  ตัวกรอง 2 (16 บิตล่าง): คำตอบ 29 บิต 18DAF1xx + ID ที่ฟัง (ปล่อยบิตที่ต่างกันให้ผ่าน) — ค่าเฉพาะยี่ห้อที่ถามแบบ 29 บิตยังใช้ได้
  void filter(uint32_t* code, uint32_t* mask) const {
    const uint16_t c2 = (uint16_t)(0x18DAF100u >> 13);
    // ไบต์ข้อมูลแรกของเฟรม 11 บิตใช้บิต 19:16 + 3:0 ของตัวกรอง 1 (แบบ SJA1000) → ต้องไม่สนใจทั้งสองส่วน
    uint16_t m2 = 0x000F;
    for (int i = 0; i < n; i++) m2 |= (uint16_t)((c2 ^ (e[i].id << 5)) & 0xFFE0) | 0x1F;
    *code = ((uint32_t)(0x700 << 5) << 16) | c2;
    *mask = ((uint32_t)((0xFF << 5) | 0x1F) << 16) | m2;
  }
  // ตัวกรองที่เปิดอยู่ให้ ID ที่ฟังผ่านครบไหม (ครบ = ไม่ต้องเปิดตัวรับใหม่)
  bool covered(uint32_t code, uint32_t mask) const {
    for (int i = 0; i < n; i++) if (((uint16_t)code ^ (uint16_t)(e[i].id << 5)) & ~(uint16_t)mask & 0xFFF0) return false;
    return true;
  }

 private:
  static uint16_t idAt(const uint8_t* p, int i) { return (uint16_t)(p[i * ENT] | (p[i * ENT + 1] << 8)) & 0x7FF; }
};
