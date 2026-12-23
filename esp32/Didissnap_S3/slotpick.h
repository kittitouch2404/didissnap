// slotpick.h — ค่าที่เลือกโชว์ได้ (ชุดเดียวกับช่องล่างหน้า 13) + เปลี่ยนค่าในช่องตัวเลขของทุกหน้า
//  จอสัมผัส: กดค้างที่ช่องตัวเลข → เลือกค่าใหม่ (จำแยกต่อหน้า ต่อช่อง) · เลือก DEFAULT = กลับเป็นค่าเดิมของหน้านั้น
//  หน้าวาดช่องผ่าน sub(): ถ้าช่องนั้นถูกเปลี่ยน จะได้ชื่อ/ค่า/หน่วย/สี/สัดส่วนแถบของค่าใหม่มาวาดแทน
#pragma once
#include "gfx.h"
#include "data.h"
#include "DidissnapConfig.h"

namespace sp {
using namespace gfx;

// ---------------------------------------------------------------- ค่าแต่ละตัว (ลำดับ = didicfg::SLOT_NAMES)
static char tb[2][8][16];   // ข้อความชั่วคราว (แยกต่อคอร์)
static int tbi[2] = {0, 0};
inline const char* fm(const char* f, float v) { char* b = tb[core()][tbi[core()]++ & 7]; snprintf(b, 16, f, v); return b; }
inline const char* f0(float v) { char* b = tb[core()][tbi[core()]++ & 7]; snprintf(b, 16, "%d", (int)lroundf(v)); return b; }
inline const char* f1(float v) { return fm("%.1f", v); }
inline const char* f2(float v) { return fm("%.2f", v); }
constexpr uint16_t WH = 0xFFFF, RED = rgb(0xFF3030), CYAN = rgb(0x66B3FF), GRN = rgb(0x6CFF8A), GRY = rgb(0x888888);
inline bool blk() { return (nowMs() / 250) % 2 == 0; }

// v = ตัวเลข · unit = หน่วย · c = สี (พื้นมืด) · warn = ค่าเตือน (หน้าพื้นสว่างใช้สีเตือนแทนสีเดิมของหน้า)
struct SlotV { const char* v; const char* unit; uint16_t c; bool warn; };
inline const char* name(int i) {
  if (i >= 12 && i < 12 + N_CUST && CUST[i - 12].name[0]) return CUST[i - 12].name;
  return (i >= 0 && i < didicfg::N_SLOTS) ? didicfg::SLOT_NAMES[i] : "?";
}
inline SlotV val(int i) {
  if (i >= 12 && i < 12 + N_CUST) {                        // Custom PID / CVT TEMP จาก C3
    const CustVal& c = CUST[i - 12];
    if (!custHave(i - 12)) return {"--", c.unit, GRY, false};
    return {c.dec >= 2 ? f2(c.v) : c.dec == 1 ? f1(c.v) : f0(c.v), c.unit, WH, false};
  }
  switch (i) {
    case 0: { bool h = D.ect >= didicfg::cfg.tempAlert; return {f0(D.ect), "C", h ? (blk() ? RED : rgb(0x550000)) : WH, h}; }
    case 1: return {f0(D.iat), "C", WH, false};
    case 2: return {f1(D.volt), "V", D.volt < 12.f ? RED : WH, D.volt < 12.f};
    case 3: return {f1(D.boost), "bar", WH, false};
    case 4: return {f0(D.load), "%", WH, false};
    case 5: return {f0(D.tps), "%", WH, false};
    case 6: return {f1(D.maf), "g/s", WH, false};
    case 7: return {f0(D.fuel), "%", D.fuel < 12.f ? RED : WH, D.fuel < 12.f};
    case 8: return {f0(D.spd), "km/h", WH, false};
    case 9: return {f1(D.trip), "km", WH, false};
    case 10: return {f1(D.stft), "%", WH, false};
    case 17: { bool o = D.rpm >= didicfg::cfg.maxRpm; return {f0(D.rpm), "rpm", o ? RED : WH, o}; }
    case 18: return {f0(D.map), "kPa", WH, false};
    default:                                   // 11 AFR: สีตามโซน (บาง = แดง, หนา = ฟ้า)
      if (RAW.afrMode == 0) return {"--", "", GRY, false};
      if (RAW.afrMode == 2) return {f2(D.afr), "V", D.afr > .55f ? CYAN : (D.afr < .3f ? RED : WH), D.afr < .3f};
      return {f1(D.afr), "AFR", D.afr > 15.3f ? RED : (D.afr < 12.2f ? CYAN : GRN), D.afr > 15.3f};
  }
}
// สัดส่วนแถบ 0-1 · ช่วงค่าสำหรับป้ายต่ำสุด/สูงสุด
inline float cl(float v) { return v < 0 ? 0 : (v > 1 ? 1 : v); }
inline float frac(int i) {
  switch (i) {
    case 0: return cl((D.ect - 40) / 90);
    case 1: return cl(D.iat / 80);
    case 2: return cl((D.volt - 10) / 6);
    case 3: return cl((D.boost + 1) / 2.5f);
    case 4: return cl(D.load / 100);
    case 5: return cl(D.tps / 100);
    case 6: return cl(D.maf / 300);
    case 7: return cl(D.fuel / 100);
    case 8: return cl(D.spd / 240);
    case 9: return cl(fmodf(D.trip, 1000) / 1000);
    case 10: return cl((D.stft + 25) / 50);
    case 11: return RAW.afrMode == 2 ? cl(D.afr) : cl((D.afr - 10) / 10);
    case 17: return cl(D.rpm / fmaxf(1000.f, didicfg::cfg.maxRpm + 1000.f));
    case 18: return cl(D.map / 250);
    default: return 0;
  }
}
inline const char* lo(int i) {
  static const char* const L[] = {"40", "0", "10", "-1", "0", "0", "0", "0", "0", "0", "-25", "10"};
  if (i < 12) return L[i];
  if (i == 17 || i == 18) return "0";
  return "";
}
inline const char* hi(int i) {
  static const char* const Hh[] = {"130", "80", "16", "1.5", "100", "100", "300", "100", "240", "1000", "25", "20"};
  if (i < 12) return Hh[i];
  if (i == 17) return "9000";
  if (i == 18) return "250";
  return "";
}

// ---------------------------------------------------------------- ช่องที่เปลี่ยนได้ (จำแยกต่อหน้า)
static const int NPG = 21, MAXH = 24;      // ช่องต่อหน้า: 0-15 ช่องค่า · 16 กรอบสี · 20-23 ช่องล่างหน้า 13
static uint8_t ov[NPG][MAXH];              // 0xFF = ค่าเดิมของหน้า · อื่น ๆ = เลขค่า (SLOT_NAMES)
static void (*onSave)() = nullptr;
// ช่อง 8-11 ของหน้า 13 (และ 14-16 แบบหน้า 13) = ช่องล่าง 4 ช่อง → ใช้ค่าตั้ง p13a-p13d ร่วมกับแอป/เว็บ
static const int CFG_SLOT = 20;
static const int COLOR_SLOT = 16;          // หน้า 17: กดค้างที่กรอบภาพ = เลือกสี (ไม่ใช่ช่องค่า)
struct Hit { int16_t x, y, w, h; int8_t def; };
static Hit hits[MAXH];
static volatile int hitPg = -1;
inline void reset() { memset(ov, 0xFF, sizeof(ov)); }
inline int page() { return didicfg::cfg.page; }
// ลงทะเบียนพื้นที่กดค้างของช่อง idx (เรียกตอนวาด — ทุกแถบ/ทุกคอร์ให้ค่าเดิม)
inline void reg(int idx, int x, int y, int w, int h, int def) {
  if (idx < 0 || idx >= MAXH) return;
  int p = page();
  if (hitPg != p) { for (int i = 0; i < MAXH; i++) hits[i].w = 0; hitPg = p; }
  hits[idx] = {(int16_t)x, (int16_t)y, (int16_t)w, (int16_t)h, (int8_t)def};
}
// ค่าที่ผู้ใช้เลือกให้ช่องนี้ (-1 = ใช้ค่าเดิม)
inline int cur(int idx) {
  int p = page();
  if (p < 0 || p >= NPG || idx < 0 || idx >= MAXH) return -1;
  uint8_t v = ov[p][idx];
  return v < didicfg::N_SLOTS ? v : -1;
}
inline void setOv(int idx, int m) {
  int p = page();
  if (p < 0 || p >= NPG || idx < 0 || idx >= MAXH) return;
  ov[p][idx] = m < 0 ? 0xFF : (uint8_t)m;
  if (onSave) onSave();
}
// ช่องที่ตำแหน่ง (x, y) ในหน้าที่แสดงอยู่ · -1 = ไม่มี
inline int find(int x, int y) {
  if (hitPg != page()) return -1;
  int best = -1, area = 1 << 30;
  for (int i = 0; i < MAXH; i++) {
    const Hit& h = hits[i];
    if (h.w <= 0 || x < h.x || x >= h.x + h.w || y < h.y || y >= h.y + h.h) continue;
    if (h.w * h.h < area) { area = h.w * h.h; best = i; }        // ช่องซ้อนกัน → เอาช่องเล็กสุด
  }
  return best;
}

// ข้อมูลที่หน้าใช้วาดช่องที่ถูกเปลี่ยน
struct Cell { const char* lab; const char* v; const char* u; uint16_t c; bool warn; float f; int m; };
// ลงทะเบียนช่อง + ถ้าผู้ใช้เปลี่ยนค่าไว้ → เติม o แล้วคืน true (หน้าวาดด้วย o แทนของเดิม)
inline bool sub(int idx, int def, int x, int y, int w, int h, Cell& o) {
  reg(idx, x, y, w, h, def);
  int m = cur(idx);
  if (m < 0) return false;
  SlotV d = val(m);
  o = {name(m), d.v, d.unit, d.c, d.warn, frac(m), m};
  return true;
}

}  // namespace sp
