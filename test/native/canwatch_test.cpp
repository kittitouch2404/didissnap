// g++ -Wall -o /tmp/t test/native/canwatch_test.cpp && /tmp/t
#include <cassert>
#include <cstdio>
#include <vector>
#include "../../esp32/didi_c3_gateway/canwatch.h"
// ตัวกรอง 2 ชุดของ TWAI (SJA1000 dual filter) · บิตมาสก์ 1 = ไม่สนใจ
static bool passStd(uint32_t c, uint32_t m, uint16_t id, uint8_t d0) {
  uint32_t f1 = ((uint32_t)id << 21) | ((uint32_t)(d0 >> 4) << 16) | (d0 & 15);   // ID · RTR=0 · ไบต์แรก
  uint32_t f2 = (uint32_t)id << 5;
  return !((f1 ^ c) & ~m & 0xFFFF000F) || !((f2 ^ c) & ~m & 0xFFF0);
}
static bool passExt(uint32_t c, uint32_t m, uint32_t id) {
  uint32_t t = id >> 13;
  return !(((t << 16) ^ c) & ~m & 0xFFFF0000) || !((t ^ c) & ~m & 0xFFFF);
}
static std::vector<uint8_t> pkt(std::vector<uint16_t> ids, uint8_t mk = 0xFF) {
  std::vector<uint8_t> p;
  for (auto id : ids) { p.push_back(id & 255); p.push_back(id >> 8); for (int i = 0; i < 8; i++) p.push_back(i == 0 ? mk : 0); }
  return p;
}
int main() {
  struct { const char* n; std::vector<uint16_t> ids; } sets[] = {
    {"none", {}}, {"FD", {0x164, 0x294}}, {"GK/FB", {0x1A6, 0x294}}, {"FC/FK", {0x326, 0x37B, 0x374}}};
  for (auto& s : sets) {
    CanWatch w;
    auto p = pkt(s.ids);
    w.set(p.data(), (int)s.ids.size());
    uint32_t c, m;
    w.filter(&c, &m);
    if (s.ids.empty()) { assert(c == ((0xE000u << 16) | 0xC6D7)); assert(m == ((0x1FFFu << 16) | 0x000F)); }   // เหมือนเฟิร์มแวร์เดิมทุกบิต
    int n = 0;
    for (int id = 0; id < 2048; id++) {
      bool all = true, any = false;
      for (int d = 0; d < 256; d++) { bool q = passStd(c, m, id, d); all &= q; any |= q; }
      if (id >= 0x700) assert(all);                       // คำตอบ OBD ผ่านเสมอ ไม่ว่าไบต์แรกเป็นอะไร
      for (auto x : s.ids) if (x == id) assert(all);      // ID ของไฟผ่านเสมอ
      n += any && id < 0x700;
    }
    for (int a = 0; a < 256; a++) assert(passExt(c, m, 0x18DAF100u | a));   // คำตอบ 29 บิต
    assert(w.covered(c, m));
    printf("%-6s std IDs passed below 0x700: %d / 1792\n", s.n, n);
  }
  // เปลี่ยนรายการ: ตัวกรองเดิม (ไม่ได้ฟัง) ไม่ครอบคลุม → ต้องเปิดใหม่ · รายการเดิม = ไม่ต้อง
  { CanWatch w; uint32_t c, m; w.filter(&c, &m); auto p = pkt({0x1A6, 0x294}); assert(w.set(p.data(), 2)); assert(!w.covered(c, m)); assert(!w.set(p.data(), 2)); }
  // แจ้งเฉพาะบิตที่สนใจเปลี่ยน (ตัวนับ/checksum ท้ายเฟรมเปลี่ยนทุกเฟรม = ไม่แจ้ง)
  { CanWatch w; auto p = pkt({0x294}, 0x60); w.set(p.data(), 1);
    uint8_t d[8] = {0x04, 0, 0, 0, 0, 0, 0, 0x1F};
    w.tap(0x294, 8, d, 100); assert(w.dirty()); w.e[0].dirty = false;
    d[7] = 0x20; w.tap(0x294, 8, d, 140); assert(!w.dirty());
    d[0] = 0x24; w.tap(0x294, 8, d, 180); assert(w.dirty());
    w.tap(0x295, 8, d, 9999); assert(w.fresh(0, 1000) && !w.fresh(0, 2000) && w.fresh(0, 170)); }
  // แพ็กเก็ตเกิน 6 รายการ = ตัดเหลือ 6
  { CanWatch w; auto p = pkt({1, 2, 3, 4, 5, 6, 7}); w.set(p.data(), 7); assert(w.n == 6); }
  puts("canwatch ok");
}
