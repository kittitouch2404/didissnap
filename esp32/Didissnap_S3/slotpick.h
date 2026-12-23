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
// ค่าเพิ่ม (ต่อท้าย SLOT_NAMES): TIMING / OIL TEMP + ค่าจากกล่องแต่ง — โชว์ในรายการเฉพาะตัวที่หาเจอ (have)
struct XDef { int8_t k; const char* n; const char* u; float lo, hi; uint8_t dec; };   // k = ช่องใน ECUX
static const XDef XD[] = {
    {0, "ECU BOOST", "kPa", -100, 250, 0}, {1, "BARO", "kPa", 80, 110, 1}, {2, "INJ DUTY", "%", 0, 100, 1},
    {3, "ETHANOL", "%", 0, 100, 0}, {4, "INJ PW", "ms", 0, 20, 2}, {5, "ECU GEAR", "", 0, 6, 0},
    {6, "INJ TIMING", "deg", 0, 720, 0}, {7, "CAM IN 1", "deg", -50, 50, 1}, {8, "CAM IN 2", "deg", -50, 50, 1},
    {9, "CAM EX 1", "deg", -50, 50, 1}, {10, "CAM EX 2", "deg", -50, 50, 1}, {29, "LAMBDA 1", "", .6f, 1.4f, 3},
    {11, "LAMBDA 2", "", .6f, 1.4f, 3}, {30, "LAMBDA TGT", "", .6f, 1.4f, 3}, {31, "BOOST TGT", "kPa", 0, 300, 0},
    {32, "FUEL TRIM", "%", -25, 25, 1}, {14, "FUEL PRESS", "kPa", 0, 600, 0}, {15, "OIL PRESS", "kPa", 0, 800, 0},
    {34, "WATER PRESS", "kPa", 0, 300, 0}, {33, "EGT MAX", "C", 0, 1100, 0}, {35, "TRANS TEMP", "C", 20, 150, 0},
    {16, "WHEEL LF", "km/h", 0, 300, 1}, {17, "WHEEL LR", "km/h", 0, 300, 1}, {18, "WHEEL RF", "km/h", 0, 300, 1},
    {19, "WHEEL RR", "km/h", 0, 300, 1}, {38, "SLIP", "%", 0, 100, 1}, {36, "IGN CUT", "%", 0, 100, 0},
    {37, "FUEL CUT", "%", 0, 100, 0}, {39, "FUEL FLOW", "L/min", 0, 10, 2},
    {20, "KNOCK 1", "", 0, 1000, 0}, {21, "KNOCK 2", "", 0, 1000, 0}, {22, "KNOCK 3", "", 0, 1000, 0}, {23, "KNOCK 4", "", 0, 1000, 0},
    {24, "KNOCK 5", "", 0, 1000, 0}, {25, "KNOCK 6", "", 0, 1000, 0}, {26, "KNOCK 7", "", 0, 1000, 0}, {27, "KNOCK 8", "", 0, 1000, 0},
    {13, "ECU FAULT", "", 0, 1000, 0}, {12, "TRIG ERR", "", 0, 1000, 0}};
static const int NXD = sizeof(XD) / sizeof(XD[0]);
// ค่าอื่น (ต่อท้ายค่ากล่องแต่ง เลขเดิมไม่เลื่อน): k 0 = WB AFR · 1-4 = คำนวณจากค่ารถ (สูตรเดียวกับแอป) · 10-19 = เทอร์โบ/DI
static const XDef XE[] = {
    {0, "WB AFR", "", 10, 20, 2}, {1, "FUEL L/h", "L/h", 0, 20, 1}, {2, "FUEL km/L", "km/L", 0, 30, 1},
    {3, "CVT RATIO", "", .4f, 2.6f, 2}, {4, "HP (EST)", "PS", 0, 200, 0},
    {10, "BOOST CMD", "bar", -1, 2, 2}, {11, "BOOST ACT", "bar", -1, 2, 2}, {12, "WG CMD", "%", 0, 100, 0},
    {13, "WG POS", "%", 0, 100, 0}, {14, "RAIL PRESS", "MPa", 0, 25, 1}, {15, "RAIL ABS", "MPa", 0, 25, 1},
    {16, "TURBO IN", "kPa", 0, 255, 0}, {17, "ETHANOL OBD", "%", 0, 100, 0}, {18, "TQ DEMAND", "%", 0, 100, 0},
    {19, "TQ ACTUAL", "%", 0, 100, 0}};
static const int NXE = sizeof(XE) / sizeof(XE[0]);
static const int M_TIMING = didicfg::N_SLOTS, M_OIL = didicfg::N_SLOTS + 1, M_X0 = didicfg::N_SLOTS + 2;
static const int M_E0 = M_X0 + NXD;
static const int NM = M_E0 + NXE;                       // ค่าทั้งหมดที่เลือกได้
inline bool fresh(uint32_t t, uint32_t ms = 3000) { return t && millis() - t < ms; }
// ตารางของค่าเพิ่ม (nullptr = TIMING / OIL / ค่าพื้นฐาน)
inline const XDef* xdef(int i) {
  if (i >= M_X0 && i < M_E0) return &XD[i - M_X0];
  if (i >= M_E0 && i < NM) return &XE[i - M_E0];
  return nullptr;
}
// ค่าที่คิดจากค่ารถ: ใช้เฉพาะตอนได้ค่าจากรถจริง (ไม่ใช่ DEMO) · MAF > 0 = รถมี MAF
inline float fuelLph() { return (D.link == 2 && D.maf > .05f) ? D.maf * 3600 / (14.7f * 745) : NAN; }   // เบนซิน
inline float calcVal(int k) {
  if (D.link != 2) return NAN;
  switch (k) {
    case 1: return fuelLph();
    case 2: { float l = fuelLph(); if (isnan(l) || D.spd < 3) return NAN; float v = D.spd / (l < .2f ? .2f : l); return v > 99.9f ? 99.9f : v; }
    case 3: {                                        // สูตรเดียวกับแอป (ยาง 1.91 ม./รอบ · เฟืองท้าย 4.989)
      if (D.spd < 8 || D.rpm < 500) return NAN;
      float v = D.rpm / (D.spd * 1000 / 60 / 1.91f * 4.989f);
      return (v < .3f || v > 3.2f) ? NAN : v;
    }
    case 4: return D.maf > .05f ? D.maf * .93f * 1000 / 735.5f : NAN;   // แรงม้าโดยประมาณจาก MAF (เบนซิน)
  }
  return NAN;
}
// ค่าเพิ่มตอนนี้ (NAN = ไม่มี/ไม่ได้ค่ามา)
inline float xval(int i) {
  float v = NAN;
  if (i == M_TIMING) v = fresh(gwxT) ? GWX_TIMING : NAN;
  else if (i == M_OIL) v = fresh(gwxT) ? GWX_OIL : NAN;
  else if (i >= M_X0 && i < M_E0) v = fresh(ecuxT) ? ECUX[XD[i - M_X0].k] : NAN;
  else if (i >= M_E0 && i < NM) {
    int k = XE[i - M_E0].k;
    if (k == 0) v = fresh(gwWbT) ? GWX_WB : NAN;
    else if (k >= 10) v = fresh(turboT) ? TURBO[k - 10] : NAN;
    else v = calcVal(k);
  }
  return (isfinite(v) && v > -900) ? v : NAN;
}
// ค่านี้มีให้อ่านไหม (ค่าพื้นฐานถือว่ามีเสมอ · Custom = ตั้งในแอปแล้ว · ค่าเพิ่ม = ได้ค่ามาใน 3 วิ)
inline bool have(int i) {
  if (i < 0 || i >= NM) return false;
  if (i >= 12 && i < 12 + N_CUST) return custHave(i - 12);
  if (i == 11) return RAW.afrMode != 0;
  if (i >= M_TIMING) return !isnan(xval(i));
  return true;
}
inline const char* name(int i) {
  if (i >= 12 && i < 12 + N_CUST && CUST[i - 12].name[0]) return CUST[i - 12].name;
  if (i == M_TIMING) return "TIMING";
  if (i == M_OIL) return "OIL TEMP";
  if (const XDef* x = xdef(i)) return x->n;
  return (i >= 0 && i < didicfg::N_SLOTS) ? didicfg::SLOT_NAMES[i] : "?";
}
inline SlotV val(int i) {
  if (i >= M_TIMING) {                                     // ค่าเพิ่ม
    const XDef* x = xdef(i);
    const char* u = i == M_TIMING ? "deg" : i == M_OIL ? "C" : (x ? x->u : "");
    float v = xval(i);
    if (isnan(v)) return {"--", u, GRY, false};
    int dec = x ? x->dec : 0;
    if (i == M_OIL && v >= 130) return {f0(v), u, RED, true};
    return {dec >= 3 ? fm("%.3f", v) : dec == 2 ? f2(v) : dec == 1 ? f1(v) : f0(v), u, WH, false};
  }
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
  if (i >= M_TIMING) {
    float v = xval(i);
    if (isnan(v)) return 0;
    if (i == M_TIMING) return cl((v + 10) / 60);
    if (i == M_OIL) return cl((v - 40) / 100);
    const XDef* x = xdef(i);
    return x ? cl((v - x->lo) / (x->hi - x->lo)) : 0;
  }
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
  if (i == M_TIMING) return "-10";
  if (i == M_OIL) return "40";
  if (const XDef* x = xdef(i)) return x->dec ? f1(x->lo) : f0(x->lo);
  static const char* const L[] = {"40", "0", "10", "-1", "0", "0", "0", "0", "0", "0", "-25", "10"};
  if (i < 12) return L[i];
  if (i == 17 || i == 18) return "0";
  return "";
}
inline const char* hi(int i) {
  if (i == M_TIMING) return "50";
  if (i == M_OIL) return "140";
  if (const XDef* x = xdef(i)) return x->dec ? f1(x->hi) : f0(x->hi);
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
  return v < NM ? v : -1;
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
