// g++ -o /tmp/t test/native/canhold_test.cpp && /tmp/t
#include <cassert>
#include <cstdio>
#include <initializer_list>
#include "../../esp32/didi_c3_gateway/canhold.h"
// จำลองลูปถามรถ: ถามละ 80 ms ถ้าเงียบ / 8 ms ถ้าตอบ · รถเงียบช่วง [a,b) ms · คืนจำนวนครั้งที่ตัดแล้วหาใหม่
static int run(uint32_t a, uint32_t b, bool old, bool directDead = false) {
  CanHold h; bool phys = true; uint32_t t = 0, lastOk = 0; int fails = 0, lost = 0;
  while (t < 60000) {
    bool dead = (t >= a && t < b) || (directDead && phys && t > a);
    if (dead) { t += 80; fails++; }
    else {
      t += 8; fails = 0; bool p = false;
      if (!old && h.onOk(&p) && p) phys = true;
      lastOk = t;
    }
    if (fails >= 8) {
      if (old) { if (phys) { phys = false; fails = 0; } else { lost++; t += 2500; phys = true; fails = 0; lastOk = t; } }
      else switch (h.onFails(t - lastOk, phys)) {
        case CanHold::BROADCAST: phys = false; fails = 0; break;
        case CanHold::WAIT: fails = 0; break;
        case CanHold::LOST: lost++; h.reset(); t += 2500; phys = true; fails = 0; lastOk = t; break;
      }
    }
  }
  return lost;
}
int main() {
  for (uint32_t g : {300u, 1000u, 1500u, 2500u, 3500u, 8000u}) printf("silent %4u ms: old lost %d, new lost %d\n", g, run(10000, 10000 + g, true), run(10000, 10000 + g, false));
  assert(run(10000, 11500, true) >= 1);
  for (uint32_t g : {300u, 1500u, 2500u, 3500u}) assert(run(10000, 10000 + g, false) == 0);
  assert(run(10000, 18000, false) >= 1);         // ดับรถจริงยังรู้ว่าหลุด
  assert(run(10000, 10000, false, true) == 0);   // กล่องเลิกตอบแบบถามตรง → ใช้ถามทุกกล่องต่อ ไม่วนหลุด
  puts("OK");
}
