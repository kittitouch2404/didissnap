// pages.h — หน้าปัด 12 หน้า (แปลงมาจากพรีวิว board.js ให้หน้าตาเหมือนกัน)
#pragma once
#include "gfx.h"
#include "data.h"
#include "bg.h"
#include "pages2.h"
#include "rpmface.h"
#include "slotpick.h"
#ifndef DIDI_PASS
#define DIDI_PASS "12345678"   // รหัส WiFi ของบอร์ด (ค่าจริงอยู่ที่ DidissnapLink.h)
#endif

namespace pages {
using namespace gfx;

static const int N = 21;
static const char* const NAMES[N] = {"Bar graph", "Yellow box", "Race bar", "Half gauge",
#if DIDI_VW43
                                     "Center",       // จอ VIEWE: หน้า 5 = Center (แทน Round gauge)
#else
                                     "Round gauge",
#endif
                                     "Strip",
                                     "Race dash", "Gear big", "Red stripe", "ECU", "Record", "OBD2 table",
                                     "Green sweep", "Tile grid", "Night bar",
                                     "Character", "Car run", "Photo", "Pic by rpm", "Anime GIF", "Anime GIF 2"};
// หน้ารูป (ใช้ slot 0-2 ของรูปที่ส่งจากแอป) และหน้ารูปตามรอบ
static const int PG_ANIME = 19, PG_ANIME2 = 20;   // หน้า 20 / 21: GIF ในกรอบ
static const int PG_SWEEP = 12, PG_TILES = 13, PG_NIGHT = 14;   // หน้า 13-15 (ย้ายมาต่อหน้า 12)
static const int PG_PIC = 15, PG_RUN = 16, PG_PHOTO = 17, PG_RPM = 18, PG_RECORD = 10;

constexpr uint16_t ORG = rgb(0xFF7A00), YEL = rgb(0xFFC400), RD = rgb(0xFF2A2A), GR = rgb(0x00E05A),
                   BL = rgb(0x2E7BFF), WH = 0xFFFF, BK = 0x0000;

// ---------------------------------------------------------------- ตัวช่วย
static char tbs[2][8][16];   // ข้อความชั่วคราว (แยกต่อคอร์)
static int tbis[2] = {0, 0};
inline const char* f0(float v) { char* b = tbs[gfx::core()][tbis[gfx::core()]++ & 7]; snprintf(b, 16, "%d", (int)lroundf(v)); return b; }
inline const char* f1(float v) { char* b = tbs[gfx::core()][tbis[gfx::core()]++ & 7]; snprintf(b, 16, "%.1f", v); return b; }
inline const char* f2(float v) { char* b = tbs[gfx::core()][tbis[gfx::core()]++ & 7]; snprintf(b, 16, "%.2f", v); return b; }
inline int maxRpm() { return didicfg::cfg.maxRpm; }
inline int kMax() { return max(6, (int)ceilf(maxRpm() / 1000.f) + 1); }
inline float rpmRawF() { return fminf(1.f, D.rpm / (kMax() * 1000.f)); }
// ---- อนิเมชันเกจ (เมนู DISPLAY > GAUGE FX) — คำนวณครั้งเดียวต่อเฟรม (animTick) ทุกแถบ/ทุกคอร์ใช้ค่าเดียวกัน
//  1 กวาดเข็มตอนเปิดเครื่อง · 2 เข็มสปริงเลยค่านิดแล้วเด้งกลับ · 3 ค้างค่าสูงสุดแล้วค่อยลง
static float aF = 0, aV = 0, pkF = 0;      // ตำแหน่งเข็ม (0-1) ความเร็วเข็ม ค่าสูงสุดที่ค้าง
static uint32_t aT = 0, pkT = 0, sweepT0 = 0;
static bool sweepDone = false;
inline bool fx() { return didicfg::cfg.anim != 0; }
inline float sweepF(uint32_t t) {           // 0 → 1 → 0 ใน 1.5 วิ (ขึ้นเร็ว ค้างนิด ลงนุ่ม)
  float s = t / 1000.f;
  if (s < .6f) { float u = s / .6f; return 1 - (1 - u) * (1 - u); }
  if (s < .8f) return 1;
  float u = fminf(1.f, (s - .8f) / .7f); return 1 - u * u * (3 - 2 * u);
}
inline void animTick() {
  uint32_t now = gfx::nowMs();
  float dt = aT ? fminf(.1f, (now - aT) / 1000.f) : 0;
  aT = now;
  float tgt = rpmRawF();
  if (!fx()) { aF = tgt; aV = 0; pkF = tgt; sweepDone = true; return; }
  if (!sweepDone) {
    if (!sweepT0) sweepT0 = now;
    uint32_t e = now - sweepT0;
    if (e < 1500) { aF = sweepF(e); aV = 0; pkF = 0; pkT = now; return; }
    sweepDone = true; aF = 0;
  }
  // สปริง-แดมป์ (เลยค่าราว 6%) — แบ่งก้าวย่อยให้นิ่งที่ fps ต่ำ
  const float k = 260, c = 2 * sqrtf(k) * .62f;
  for (int i = 0; i < 4; i++) { float h = dt / 4; aV += (k * (tgt - aF) - c * aV) * h; aF += aV * h; }
  aF = fminf(1.04f, fmaxf(0.f, aF));
  if (aF >= pkF) { pkF = aF; pkT = now; }
  else if (now - pkT > 2500) pkF = fmaxf(aF, pkF - .3f * dt);          // ค้าง 2.5 วิ แล้วไหลลง
}
inline void sweepAgain() { sweepDone = false; sweepT0 = 0; }
inline float rpmF() { return fx() ? fminf(1.f, aF) : rpmRawF(); }
inline float peakF() { return fminf(1.f, pkF); }
inline bool showPeak() { return fx() && sweepDone && pkF > rpmF() + .015f; }
inline float redF() { return maxRpm() / (kMax() * 1000.f); }
inline bool over() { return D.rpm >= maxRpm(); }
inline bool hot() { return D.ect >= didicfg::cfg.tempAlert; }
inline bool blink() { return (gfx::nowMs() / 250) % 2 == 0; }
inline uint16_t ectC(uint16_t c = WH) { return hot() ? (blink() ? RD : rgb(0x550000)) : c; }
inline float clamp01(float v) { return v < 0 ? 0 : (v > 1 ? 1 : v); }
inline void obd(int x, int y, Align al = LEFT) {
  if (D.link == 2) text("OBD OK", x, y, 11, GR, al, 700);
  else if (D.link == 1) text(blink() ? "OBD ..." : "OBD", x, y, 11, YEL, al, 700);
  else text("DEMO", x, y, 11, rgb(0x888888), al, 700);
}
inline void dots() {                 // จุดบอกหน้า: เฉพาะหน้าที่เปิดใช้
  int n = 0, p = didicfg::cfg.page, s = 11;
  for (int i = 0; i < N; i++) n += didicfg::pageOn(i) || i == p;
  int x0 = W / 2 - (n - 1) * s / 2, k = 0;
  for (int i = 0; i < N; i++) {
    if (!didicfg::pageOn(i) && i != p) continue;
    circle(x0 + k++ * s, H - 5, i == p ? 3 : 2.2f, i == p ? WH : rgb(0xAAB4C8));
  }
}
inline void shiftFlash() {
  if (over() && blink()) frame(3, 3, W - 6, H - 6, RD, 6);
}
// 4 สีตามค่า: เขียว → เหลือง → ส้ม → แดง (ถึง redline) · เกิน redline = แดงกะพริบ
inline uint16_t heatC(float f, uint16_t base) {
  if (!fx()) return base;
  float r = redF(), t = clamp01(f / r);
  if (f >= r) return blink() ? RD : rgb(0xFF8080);
  if (t < .6f) return gfx::lerp565(rgb(0x20D060), rgb(0xFFD21E), t / .6f);
  return gfx::lerp565(rgb(0xFFD21E), rgb(0xFF3A1A), (t - .6f) / .4f);
}
// ---- เข็ม: เลือกแบบได้ (เมนู DISPLAY > NEEDLE) ----
static const int N_NEEDLE = 6;
static const char* const NEEDLE_NAMES[N_NEEDLE] = {"CLASSIC", "TAPER", "GLOW", "SPORT", "ARROW", "BLADE 3D"};
// cx,cy = แกน · a = มุม · r0 = เริ่มที่รัศมี (0 = จากแกน มีหาง + ฝาครอบ) · r1 = ปลาย
inline void needle(float cx, float cy, float a, float r0, float r1, int st = -1) {
  if (st < 0) st = didicfg::cfg.needle;
  float ca = cosf(a), sa = sinf(a), px = -sa, py = ca;
  bool hub = r0 <= 0;
  float tail = hub ? r1 * .2f : 0, b0 = hub ? -tail : r0;
  auto P = [&](float r, float o, float& x, float& y) { x = cx + ca * r + px * o; y = cy + sa * r + py * o; };
  switch (st) {
    default:
    case 0:                                       // CLASSIC: เส้นแดงตรง
      line(cx + ca * (hub ? -14 : r0), cy + sa * (hub ? -14 : r0), cx + ca * r1, cy + sa * r1, RD, 4);
      if (hub) circle(cx, cy, 9, rgb(0x777777));
      break;
    case 1: {                                     // TAPER: เรียวแหลม มีเงา ฝาครอบดำขอบเงิน
      taper(cx + ca * b0 + 2, cy + sa * b0 + 3, cx + ca * r1 + 2, cy + sa * r1 + 3, 10, 1.4f, BK, 110);
      taper(cx + ca * b0, cy + sa * b0, cx + ca * r1, cy + sa * r1, 10, 1.4f, rgb(0xFF2A1A));
      taper(cx + ca * b0, cy + sa * b0, cx + ca * r1 * .92f, cy + sa * r1 * .92f, 2.6f, .6f, rgb(0xFF9A80));
      if (hub) { circle(cx, cy, 11, rgb(0x9A9EA6)); circle(cx, cy, 9.5f, rgb(0x16171A)); circle(cx, cy, 3, rgb(0x5A5E66)); }
      break;
    }
    case 2: {                                     // GLOW: แสงฟุ้งแบบไฟ LED
      float s0 = hub ? 0 : r0;
      taper(cx + ca * s0, cy + sa * s0, cx + ca * (r1 + 6), cy + sa * (r1 + 6), 20, 12, rgb(0xFF5A00), 60);
      taper(cx + ca * s0, cy + sa * s0, cx + ca * (r1 + 3), cy + sa * (r1 + 3), 10, 6, rgb(0xFF7A10), 120);
      taper(cx + ca * s0, cy + sa * s0, cx + ca * r1, cy + sa * r1, 4, 2.4f, rgb(0xFFF0C0));
      if (hub) { circle(cx, cy, 12, rgb(0x3A1A00)); circle(cx, cy, 8, rgb(0x101010), rgb(0xFF7A10), 1.5f); }
      break;
    }
    case 3: {                                     // SPORT: ตัวขาว ปลายแดง ขอบดำ
      float xs = b0, xm = r1 * .62f;
      taper(cx + ca * xs, cy + sa * xs, cx + ca * (r1 + 1), cy + sa * (r1 + 1), 11, 3.4f, BK);
      taper(cx + ca * xs, cy + sa * xs, cx + ca * xm, cy + sa * xm, 8.5f, 5, rgb(0xF4F4F4));
      taper(cx + ca * xm, cy + sa * xm, cx + ca * r1, cy + sa * r1, 5, 1.6f, rgb(0xFF2020));
      if (hub) { circle(cx, cy, 12, rgb(0xE02020)); circle(cx, cy, 8.5f, rgb(0x111111)); circle(cx, cy, 2.5f, rgb(0x888888)); }
      break;
    }
    case 4: {                                     // ARROW: ก้านเล็ก หัวลูกศรที่ปลาย
      float s0 = hub ? -8 : r0, h = fminf(18.f, r1 * .2f);
      taper(cx + ca * s0, cy + sa * s0, cx + ca * (r1 - h), cy + sa * (r1 - h), 3, 3, rgb(0xFF3A2A));
      float xs[3], ys[3];
      P(r1, 0, xs[0], ys[0]); P(r1 - h, 6, xs[1], ys[1]); P(r1 - h, -6, xs[2], ys[2]);
      polyAA(xs, ys, 3, rgb(0xFF3A2A));
      if (hub) { circle(cx, cy, 7, rgb(0xFF3A2A)); circle(cx, cy, 4, rgb(0x111111)); }
      break;
    }
    case 5: {                                     // BLADE 3D: สองซีกสว่าง/มืด + ฝาครอบเงา
      float xs[3], ys[3], w = 6;
      P(b0, w, xs[0], ys[0]); P(r1, 0, xs[1], ys[1]); P(b0, 0, xs[2], ys[2]);
      polyAA(xs, ys, 3, rgb(0xFF5A48));
      P(b0, -w, xs[0], ys[0]); P(r1, 0, xs[1], ys[1]); P(b0, 0, xs[2], ys[2]);
      polyAA(xs, ys, 3, rgb(0xA81010));
      if (hub) { radial(cx, cy, 11, rgb(0xF0F2F6), rgb(0x8A8E96), rgb(0x34363C), .55f, -4); circle(cx, cy, 3.5f, rgb(0x1A1A1E)); }
      break;
    }
  }
}
// 5 ไฟ shift เรียงแถว: ติดทีละดวงช่วง 1,500 rpm ก่อน redline · ถึง redline กะพริบทุกดวง
inline void shiftLeds(int x, int y, int w, int n = 10) {
  if (!fx()) return;
  float from = maxRpm() - 1500.f, rpm = rpmF() * kMax() * 1000.f;
  float lit = (rpm - from) / 1500.f * n;
  int s = w / n, d = s - 4;
  for (int i = 0; i < n; i++) {
    uint16_t c = i < n * .4f ? rgb(0x20E060) : (i < n * .7f ? rgb(0xFFC81E) : rgb(0xFF2A2A));
    bool on = over() ? blink() : lit > i;
    float cx = x + i * s + s / 2.f, cy = y + d / 2.f;
    if (on) { circle(cx, cy, d / 2.f + 2, gfx::lerp565(BK, c, .35f)); circle(cx, cy, d / 2.f, c); }
    else circle(cx, cy, d / 2.f, rgb(0x262628), rgb(0x3A3A3E), 1);
  }
}
inline void vbox(int x, int y, int w, int h, const char* lab, const char* val, const char* mn, const char* mx, bool yel = false, uint16_t vc = BK) {
  text(mn, x + 2, y + 9, 9, rgb(0xBBBBBB), LEFT, 500);
  text(mx, x + w - 2, y + 9, 9, rgb(0xBBBBBB), RIGHT, 500);
  fill(x, y + 11, w, h - 24, yel ? rgb(0xFFB000) : WH);
  text(val, x + w - 4, y + h - 15, h * .5f, vc, RIGHT, 800);
  fill(x, y + h - 12, w, 12, yel ? rgb(0x9A6A00) : rgb(0x1A50C8));
  text(lab, x + w / 2, y + h - 3, 9.5f, WH, CENTER, 700);
}
// ---- ช่องที่กดค้างเปลี่ยนค่าได้ (slotpick.h) — idx = เลขช่องในหน้านั้น · def = ค่าเดิมของช่อง (เลข SLOT_NAMES)
inline void vboxS(int idx, int def, int x, int y, int w, int h, const char* lab, const char* val, const char* mn, const char* mx,
                  bool yel = false, uint16_t vc = BK) {
  sp::Cell o;
  if (sp::sub(idx, def, x, y, w, h, o)) { lab = o.lab; val = o.v; mn = sp::lo(o.m); mx = sp::hi(o.m); vc = o.warn ? RD : BK; }
  vbox(x, y, w, h, lab, val, mn, mx, yel, vc);
}
inline void gearBox(int x, int y, int w, int h, uint16_t bgc, uint16_t fg) {
  rrect(x, y, w, h, 8, bgc);
  text(D.gear, x + w / 2, y + (int)(h * .83f), h * .78f, fg, CENTER, 900);
}
// หน้ารูป 13-16: ตัวอักษรพิกเซลแบบเกม 16-bit (Press Start 2P + ขอบดำ) + แถบรอบแบบหลอดพลัง
// ขนาด (k = พิกเซลต่อจุด, สูง 8k) — ตั้งจากตัวปรับในพรีวิว
static const int PX_LAB = 2, PX_RPM = 4, PX_SPD = 3, PX_SM = 3, PX_BAR_W = 226, PX_BAR_H = 19, PX_OL = 1;   // หน้า 13
static const int PXT_LAB = 1, PXT_RPM = 2;                                                                // หน้า 14-16
constexpr uint16_t PXG = rgb(0x39E05A), PXY = rgb(0xFFD21E), PXR = rgb(0xFF3030);
inline void rpmHp(int x, int y, int w, int h) {
  float rf = redF();
  hpBar(x, y, w, h, rpmF(), rf - .2f, rf, PXG, PXY, PXR);
}
inline void pt(const char* s, int x, int y, int k, uint16_t c = WH, Align al = LEFT) { pxText(s, x, y, k, c, al, PX_OL); }
inline int lh() { return 8 * PX_LAB; }
// ค่าตัวเลข + หน่วย "C" ต่อท้าย (ชิดล่างของตัวเลข)
inline void valC(const char* v, int x, int y, int k, uint16_t c, int lab = PX_LAB) {
  pt(v, x, y, k, c);
  pt("C", x + pxWidth(v, k) + 2 + 2 * lab, y + 8 * k - 8 * lab, lab);
}
// ช่องค่าที่เลือกได้ (หน้า 13 ช่องล่าง) — ลำดับตรงกับ didicfg::SLOT_NAMES
using sp::SlotV;
// ชื่อช่อง: ช่อง Custom ใช้ชื่อที่ตั้งในแอป (ตัวค่าอยู่ใน slotpick.h ใช้ร่วมกับช่องที่เปลี่ยนได้ทุกหน้า)
inline const char* slotName(int i) { return sp::name(i); }
inline SlotV slotVal(int i) {
  SlotV v = sp::val(i);
  if (i == 11 && RAW.afrMode == 1) v.unit = "";   // หน้า 13 เดิม: AFR ไม่มีหน่วย
  return v;
}
// ความกว้างมากสุดที่ช่องนั้นน่าจะใช้ (จัดช่องขวาไม่ให้ทับ)
inline const char* slotWidest(int i) {
  static const char* const Wd[] = {"110", "60", "14.8", "-0.9", "100", "100", "99.9", "100", "300", "999.9", "-10.0", "18.8",
                                   "999.9", "999.9", "999.9", "999.9", "120", "8888", "250"};
  return (i >= 0 && i < (int)(sizeof(Wd) / sizeof(Wd[0]))) ? Wd[i] : "999";
}
inline void valU(const char* v, const char* u, int x, int y, int k, uint16_t c, int lab = PX_LAB) {
  pt(v, x, y, k, c);
  pt(u, x + pxWidth(v, k) + 2 + 2 * lab, y + 8 * k - 8 * lab, lab);
}
inline int slotWidth(int i) {
  SlotV d = slotVal(i);
  return max(pxWidth(slotName(i), PX_LAB), pxWidth(slotWidest(i), PX_SM) + 2 + 2 * PX_LAB + pxWidth(d.unit, PX_LAB));
}

inline void topBar() {               // หน้า 14-16
  int vy = 8 + 8 * PXT_LAB + 4;
  int rr = 10 + pxWidth("8888", PXT_RPM);
  int by = vy + 8 * PXT_RPM + 6;
  fillA(0, 0, W, by + PX_BAR_H + 4, BK, 40);
  pt("RPM", 10, 8, PXT_LAB);
  pt(f0(D.rpm), rr, vy, PXT_RPM, over() ? PXR : WH, RIGHT);
  int cx = max(rr + 24, 10 + pxWidth("RPM", PXT_LAB) + 24);
  sp::Cell o;
  if (sp::sub(0, 0, cx - 4, 2, 170, vy + 8 * PXT_RPM + 4, o)) {
    pt(o.lab, cx, 8, PXT_LAB);
    valU(o.v, o.u, cx, vy, PXT_RPM, o.c, PXT_LAB);
  } else {
    pt("COOLANT", cx, 8, PXT_LAB);
    valC(f0(D.ect), cx, vy, PXT_RPM, ectC(), PXT_LAB);
  }
  obd(474, 14, RIGHT);
  rpmHp(8, by, PX_BAR_W, PX_BAR_H);
}
// หน้า 14-16 ตอนยังไม่มีรูป: พื้นดำ + ข้อความ 4 แถว (ตัวพิกเซลแบบหน้า 13)
inline void noPics(bool compact = false) {   // compact = เว้นที่บน/ล่างให้แบบหน้า 13
  clear(BK);
  const int y[4] = {compact ? 82 : 100, compact ? 120 : 152, compact ? 148 : 186, compact ? 164 : 204};
  pxText("DIDISSNAP.", W / 2, y[0], compact ? 3 : 4, rgb(0xFFD23C), CENTER, compact ? 2 : 3);
  pxText("Change Photo", W / 2, y[1], 2, WH, CENTER, 2);
  pxText("WIFI Didissnap 192.168.4.1", W / 2, y[2], 1, rgb(0xAAAAAA), CENTER, 1);
  pxText("Password " DIDI_PASS, W / 2, y[3], 1, rgb(0xAAAAAA), CENTER, 1);
}

// ---------------------------------------------------------------- 1 Bar graph
inline void p1() {
  clear(BK);
  text(f0(D.spd), 8, 58, 58, WH, LEFT, 900, true);
  text("Km/h", 10, 76, 13, WH, LEFT, 500);
  const int x0 = 110, x1 = 470, yb = 96, NB = 44, K = kMax();
  float red = redF(), fr = rpmF();
  for (int i = 0; i < NB; i++) {
    float f = (float)i / NB, bx = x0 + i * (float)(x1 - x0) / NB, bw = (float)(x1 - x0) / NB - 1.5f, bh = 16 + f * 62;
    uint16_t c = f < fr ? (f >= red ? RD : heatC(f, rgb(0xFF9A1A))) : (f >= red ? rgb(0x5A2020) : rgb(0xC9C9D4));
    if (showPeak() && fabsf(f - peakF()) < .5f / NB) c = WH;
    fill((int)bx, (int)(yb - bh), (int)ceilf(bw), (int)bh, c);
  }
  for (int k = 1; k <= K; k++) {
    float f = (float)k / K, bx = x0 + f * (x1 - x0) - 6, bh = 16 + f * 62;
    text(f0(k), (int)fminf(bx, x1 - 4), (int)(yb - bh - 4), 16, k * 1000 >= maxRpm() ? RD : WH, CENTER, 700);
  }
  text(f0(D.rpm), 360, 138, 40, over() ? RD : WH, RIGHT, 900, true);
  text("RPM", 368, 128, 13, RD, LEFT, 700);
  obd(8, 126);
  const int r1 = 140, r2 = 202, bw = 86, bh = 60;
  vboxS(0, 0, 4, r1, bw, bh, "WATER", f0(D.ect), "40", "120", false, hot() ? RD : BK);
  vboxS(1, 1, 94, r1, bw, bh, "AIR.T", f0(D.iat), "10", "60", true);
  vboxS(2, 4, 4, r2, bw, bh, "CALC.LOAD", f1(D.load), "0", "100");
  vboxS(3, 5, 94, r2, bw, bh, "THRO.P", f1(D.tps), "0", "100", true);
  gearBox(186, r1 + 11, 108, bh * 2 - 12, rgb(0x7FB6F5), WH);
  vboxS(4, 3, 300, r1, bw, bh, "BOOST.P", f1(D.boost), "0.0", "2.5", true);
  vboxS(5, 6, 390, r1, bw, bh, "AIR.FLOW", f0(D.maf), "0", "655");
  vboxS(6, 7, 300, r2, bw, bh, "FUEL.L", f0(D.fuel), "0", "100");
  vboxS(7, 2, 390, r2, bw, bh, "BAT", f1(D.volt), "10.0", "16.0", true);
  dots();
  shiftFlash();
}

// ---------------------------------------------------------------- 2 Yellow box
inline void yb(int x, int y, int w, int h, const char* l, const char* v, uint16_t c = BK, int idx = -1, int def = -1) {
  sp::Cell o;
  if (idx >= 0 && sp::sub(idx, def, x, y, w, h, o)) { l = o.lab; v = o.v; c = o.warn ? RD : BK; }
  rrect(x, y, w, h, 4, YEL);
  text(l, x + 5, y + 14, 11.5f, BK, LEFT, 800);
  text(v, x + w - 5, y + h - 6, h * .55f, c, RIGHT, 900);
}
inline void p2() {
  clear(BK);
  const int K = kMax(), x0 = 8, x1 = 472;
  float fr = rpmF(), red = redF();
  for (int k = 1; k <= K; k++) text(f0(k), (int)(x0 + (k - .5f) / K * (x1 - x0)), 17, 17, k * 1000 > maxRpm() ? RD : WH, CENTER, 800);
  fill(x0, 22, x1 - x0, 14, rgb(0x10235A));
  fill((int)(x0 + red * (x1 - x0)), 22, (int)((1 - red) * (x1 - x0)) + 1, 14, rgb(0x4A0D0D));
  fill(x0, 22, (int)(fminf(fr, red) * (x1 - x0)), 14, heatC(fr, BL));
  if (showPeak()) fill((int)(x0 + peakF() * (x1 - x0)) - 1, 20, 3, 18, WH);
  if (fr > red) fill((int)(x0 + red * (x1 - x0)), 22, (int)((fr - red) * (x1 - x0)), 14, RD);
  rrect(160, 42, 150, 38, 4, YEL);
  text(f0(D.spd), 235, 76, 36, BK, CENTER, 900, true);
  text("Km/h", 318, 72, 14, WH, LEFT, 500);
  yb(6, 86, 74, 56, "WATER T", f0(D.ect), hot() ? RD : BK, 0, 0);
  yb(84, 86, 74, 56, "AIR T", f0(D.iat), BK, 1, 1);
  yb(6, 146, 74, 56, "ENG LOAD", f0(D.load), BK, 2, 4);
  yb(84, 146, 74, 56, "AIRFLOW", f1(D.maf), BK, 3, 6);
  yb(6, 206, 152, 44, "FUEL %", f0(D.fuel), BK, 4, 7);
  text("GEAR", 237, 92, 11, WH, CENTER, 600);
  rrect(166, 96, 142, 148, 10, BL, rgb(0x9CC3FF), 2);
  text(D.gear, 237, 222, 130, WH, CENTER, 900);
  yb(314, 86, 160, 56, "r/min", f0(D.rpm), over() ? RD : BK, 5, 17);
  yb(314, 146, 78, 56, "BATT V", f1(D.volt), BK, 6, 2);
  yb(396, 146, 78, 56, "BOOST", f1(D.boost), BK, 7, 3);
  yb(314, 206, 160, 44, "TRIP km", f1(fmodf(D.trip, 1000)), BK, 8, 9);
  obd(166, 258);
  dots();
  shiftFlash();
}

// ---------------------------------------------------------------- 3 Race bar (โค้ง)
inline void cell3(int x, int y, const char* l, const char* u, const char* v, uint16_t c = WH, int idx = -1, int def = -1) {
  sp::Cell o;
  if (idx >= 0 && sp::sub(idx, def, x - 3, y - 13, 70, 50, o)) { l = o.lab; u = o.u; v = o.v; c = o.c; }
  text(l, x, y, 10.5f, WH, LEFT, 600);
  text(u, x + 64, y, 10.5f, WH, RIGHT, 600);
  seg7(v, x + 64, y + 5, 24, c);
  fill(x, y + 34, 64, 2, rgb(0x2050C0));
}
inline void p3() {
  clear(BK);
  const int K = kMax();
  float fr = rpmF(), red = redF();
  const float cx = 330, cy = 272, rx = 318, ry = 258, split = .62f;
  const int NB = 64;
  for (int i = 0; i < NB; i++) {
    float f = (float)i / NB;
    bool lit = f < fr;
    if (f < split) {
      float a = M_PI + f / split * M_PI / 2, ca = cosf(a), sa = sinf(a), len = .16f + f * .12f;
      bool pk = showPeak() && fabsf(f - peakF()) < .5f / NB;
      line(cx + rx * ca, cy + ry * sa, cx + rx * (1 - len) * ca, cy + ry * (1 - len) * sa, pk ? YEL : lit ? WH : rgb(0x3A3A3A), 3);
    } else {
      float g = (f - split) / (1 - split);
      int x = (int)(cx + 4 + g * 140);
      bool pk = showPeak() && fabsf(f - peakF()) < .5f / NB;
      fill(x, 6, 2, 76, pk ? WH : lit ? (f >= red ? RD : heatC(f, YEL)) : (f >= red ? rgb(0x4A1010) : rgb(0x4A4300)));
    }
  }
  for (int k = 0; k <= K; k++) {
    float f = (float)k / K, x, y;
    if (f <= split) { float a = M_PI + f / split * M_PI / 2; x = cx + rx * .66f * cosf(a); y = cy + ry * .66f * sinf(a) + 8; }
    else { x = cx + 4 + (f - split) / (1 - split) * 140; y = 100; }
    text(f0(k), (int)x, (int)y, k >= K - 2 ? 24 : 22, k * 1000 >= maxRpm() ? RD : WH, CENTER, 900, true);
  }
  text(f0(D.spd), 328, 192, 76, WH, RIGHT, 900, true);
  text("KM/H", 300, 210, 13, WH, CENTER, 700);
  text(D.gear, 300, 252, 36, rgb(0x3A8BFF), CENTER, 900);
  text("GEAR", 300, 266, 10, rgb(0x3A8BFF), CENTER, 700);
  cell3(340, 120, "WATER", "C", f0(D.ect), ectC(), 0, 0);
  cell3(410, 120, "RPM", "", f0(D.rpm), over() ? RD : WH, 1, 17);
  cell3(340, 168, "BATT", "V", f1(D.volt), WH, 2, 2);
  cell3(410, 168, "TPS", "%", f0(D.tps), WH, 3, 5);
  cell3(340, 216, "BOOST", "bar", f1(D.boost), WH, 4, 3);
  cell3(410, 216, "TRIP", "km", f1(fmodf(D.trip, 100)), WH, 5, 9);
  obd(6, 262);
  dots();
  shiftFlash();
}

// ---------------------------------------------------------------- 4 Half gauge
inline void p4() {
  clear(BK);
  const int K = kMax();
  float fr = rpmF(), red = redF();
  const float cx = 150, cy = 150, R = 112, a0 = M_PI * .42f, a1 = M_PI * 1.82f;
  auto A = [&](float f) { return a0 + (a1 - a0) * f; };
  arc(cx, cy, R - 22, a0, a1, rgb(0x1C2C50), 44);
  arc(cx, cy, R - 22, a0, A(fr), heatC(fr, YEL), 44);
  if (showPeak()) { float pa = A(peakF()); line(cx + (R - 44) * cosf(pa), cy + (R - 44) * sinf(pa), cx + R * cosf(pa), cy + R * sinf(pa), WH, 3); }
  arc(cx, cy, R + 3, A(red), a1, over() && blink() ? rgb(0xFF6060) : RD, 9);
  arc(cx, cy, R + 3, a0, A(red), rgb(0x555555), 9);
  for (int k = 1; k <= K; k++) {
    float a = A((float)k / K);
    bool r = k * 1000 >= maxRpm();
    text(f0(k), (int)(cx + (R - 62) * cosf(a)), (int)(cy + (R - 62) * sinf(a) + 9), r ? 24 : 26, r ? RD : WH, CENTER, 900);
  }
  text(D.gear, (int)cx + 8, (int)cy + 26, 74, WH, CENTER, 900);
  text("GEAR", (int)cx + 8, (int)cy + 42, 10, WH, CENTER, 600);
  text("x1000 RPM", 8, 264, 10, rgb(0xAAAAAA), LEFT, 600);
  obd(8, 14);
  shiftLeds(76, 3, 200);
  {
    const char *l = "BOOST", *u = "bar", *v = f1(D.boost);
    uint16_t c = WH;
    sp::Cell o;
    if (sp::sub(0, 3, 292, 4, 182, 62, o)) { l = o.lab; u = o.u; v = o.v; c = o.c; }
    text(l, 300, 20, 12, WH, LEFT, 500);
    text(u, 474, 20, 12, WH, RIGHT, 500);
    text(v, 390, 58, 36, c, CENTER, 900);
  }
  rrect(292, 68, 182, 116, 10, rgb(0x05070C), rgb(0x4A6A90), 2);
  {
    const char *u = "KM/H", *v = f0(D.spd);
    uint16_t c = WH;
    sp::Cell o;
    if (sp::sub(1, 8, 292, 68, 182, 116, o)) { u = o.u; v = o.v; c = o.c; }
    text(v, 383, 160, 92, c, CENTER, 900);
    text(u, 466, 176, 14, WH, RIGHT, 800);
  }
  {
    const char *l = "BATT", *u = "V", *v = f1(D.volt);
    uint16_t c = WH;
    sp::Cell o;
    if (sp::sub(2, 2, 294, 188, 92, 72, o)) { l = o.lab; u = o.u; v = o.v; c = o.c; }
    text(l, 300, 204, 12, WH, LEFT, 500);
    text(u, 372, 204, 12, WH, RIGHT, 500);
    text(v, 300, 252, 44, c, LEFT, 900);
  }
  {
    sp::Cell o;
    if (sp::sub(3, 0, 388, 188, 90, 52, o)) {
      text(o.lab, 392, 204, 12, WH, LEFT, 500);
      text(o.v, 474, 204, 16, o.c, RIGHT, 900);
      fill(392, 214, 82, 6, rgb(0x333333));
      fill(392, 214, (int)(82 * o.f), 6, o.warn ? RD : rgb(0x3AA0FF));
      text(sp::lo(o.m), 392, 232, 9, rgb(0xAAAAAA));
      text(sp::hi(o.m), 474, 232, 9, rgb(0xAAAAAA), RIGHT);
    } else {
      text("WATER", 392, 204, 12, WH, LEFT, 500);
      text(f0(D.ect), 474, 204, 16, ectC(), RIGHT, 900);
      float bf = clamp01((D.ect - 40) / 90.f);
      fill(392, 214, 82, 6, rgb(0x333333));
      fill(392, 214, (int)(82 * bf), 6, hot() ? RD : rgb(0x3AA0FF));
      text("0", 392, 232, 9, rgb(0xAAAAAA));
      text("60", 415, 232, 9, rgb(0xAAAAAA));
      text(f0(didicfg::cfg.tempAlert), 474, 232, 9, RD, RIGHT);
    }
  }
  dots();
  shiftFlash();
}

// ---------------------------------------------------------------- 5 Round gauge
inline void side5(int x, int y, const char* l, const char* v, float f, uint16_t vc = WH, int idx = -1, int def = -1) {
  sp::Cell o;
  char lb[24];
  if (idx >= 0 && sp::sub(idx, def, x, y, 92, 68, o)) {
    snprintf(lb, sizeof(lb), "%s %s", o.lab, o.u);
    l = lb; v = o.v; f = o.f; vc = o.c;
  }
  rrect(x, y, 92, 68, 6, rgb(0x111111), rgb(0x333333));
  for (int i = 0; i < 8; i++) fill(x + 5, y + 58 - i * 7, 8, 5, (float)i / 8 < f ? YEL : rgb(0x333333));
  text(v, x + 86, y + 44, 32, vc, RIGHT, 900);
  text(l, x + 86, y + 62, 10, rgb(0xBBBBBB), RIGHT, 600);
}
inline void p5() {
  clear(BK);
  const int K = kMax();
  float red = redF();
  const float cx = 240, cy = 146, R = 112, a0 = M_PI * .72f, a1 = M_PI * 2.28f;
  auto A = [&](float f) { return a0 + (a1 - a0) * f; };
  circle(cx, cy, R, rgb(0x3A3A3A));
  arc(cx, cy, R - 12, a0, A(red), YEL, 22);
  arc(cx, cy, R - 12, A(red), a1, RD, 22);
  circle(cx, cy, R - 23, rgb(0x0A0A0A));
  for (int i = 0; i <= K * 4; i++) {
    float a = A((float)i / (K * 4)), l = i % 4 ? 6 : 12;
    line(cx + (R - 24) * cosf(a), cy + (R - 24) * sinf(a), cx + (R - 24 - l) * cosf(a), cy + (R - 24 - l) * sinf(a), BK, 2);
  }
  for (int k = 0; k <= K; k++) {
    float a = A((float)k / K);
    text(f0(k), (int)(cx + (R - 12) * cosf(a)), (int)(cy + (R - 12) * sinf(a) + 8), 22, k * 1000 >= maxRpm() ? WH : BK, CENTER, 900);
  }
  text("x1000 RPM", (int)cx, (int)cy - 36, 10, rgb(0xBBBBBB), CENTER, 600);
  if (fx()) arc(cx, cy, R - 2.5f, a0, A(rpmF()), heatC(rpmF(), YEL), 5);
  if (showPeak()) { float pa = A(peakF()); line(cx, cy, cx + (R - 30) * cosf(pa), cy + (R - 30) * sinf(pa), rgb(0x7A5A10), 2); }
  needle(cx, cy, A(rpmF()), 0, R - 30);
  rrect(cx + 12, cy + 38, 30, 34, 4, rgb(0x0B2A12), GR, 1.5f);
  text(D.gear, (int)cx + 27, (int)cy + 67, 30, WH, CENTER, 900);
  rrect(cx + 46, cy + 38, 60, 34, 4, BK, rgb(0x888888), 1.5f);
  text(f0(D.spd), (int)cx + 102, (int)cy + 67, 30, WH, RIGHT, 900);
  rrect(cx + 12, cy + 76, 94, 30, 4, BK, rgb(0x888888), 1.5f);
  text(f0(D.rpm), (int)cx + 102, (int)cy + 101, 28, over() ? RD : YEL, RIGHT, 900);
  side5(4, 30, "BOOST", f1(D.boost), (D.boost + 1) / 2.5f, WH, 0, 3);
  side5(4, 104, "TPS %", f0(D.tps), D.tps / 100, WH, 1, 5);
  side5(4, 178, "LOAD %", f0(D.load), D.load / 100, WH, 2, 4);
  side5(384, 30, "WATER C", f0(D.ect), (D.ect - 40) / 90, ectC(), 3, 0);
  side5(384, 104, "AIR C", f0(D.iat), D.iat / 80, WH, 4, 1);
  side5(384, 178, "BATT V", f1(D.volt), (D.volt - 10) / 6, WH, 5, 2);
  obd(6, 18);
  shiftLeds(128, 4, 224);
  dots();
  shiftFlash();
}

// ---- ภาพนิ่งของหน้า (ส่วนที่ไม่ขยับ) เก็บใน PSRAM ทีละหน้า — stPrep() สร้าง · หน้าวาดแค่คัดลอกแถบที่วาดอยู่
static uint16_t* stBg = nullptr;
static int stKey = -1, stPage = -1;
inline bool stCopy(int page) {
  if (!stBg || stPage != page) return false;
  for (int y = GY0; y < GY1; y++) memcpy(GBUF + y * W, stBg + y * W, W * 2);
  return true;
}

#if DIDI_VW43
// ---------------------------------------------------------------- 5 (จอ VIEWE 4.3") Center: เกจกลมสีเหลืองกลางจอ + ช่องค่าซ้าย 4 ขวา 4
//  แบบเดียวกับหน้า Center ในแอป · กดค้างที่ช่องค่า = เปลี่ยนค่า (slotpick.h) · เข็มตามเมนู DISPLAY > NEEDLE
//  ส่วนที่ไม่ขยับ (พื้น ช่อง หน้าปัด ขีด ตัวเลข จานกลาง) วาดครั้งเดียวเก็บใน PSRAM (stPrep) — ทุกเฟรมแค่คัดลอก + วาดเข็ม/ตัวเลข
constexpr uint16_t CT_YL = rgb(0xF2E04A);
static const float CT_CX = 240, CT_CY = 134, CT_R = 110, CT_A0 = M_PI / 2, CT_SW = M_PI * 1.5f;
static const int CT_W = 122, CT_H = 60;
inline float ctA(float f) { return CT_A0 + CT_SW * clamp01(f); }
inline int ctX(int i) { return i < 4 ? 6 : 352; }
inline int ctY(int i) { return 8 + (i & 3) * 66; }
inline int ctGx(int i) { return i < 4 ? ctX(i) + 3 : ctX(i) + CT_W - 15; }
inline void ctBox(int x, int y, int w, int h) {
  rrect(x, y + 2, w, h, 4, rgb(0x050505));
  rrect(x, y, w, h, 4, rgb(0xBDBDBD));
  rrect(x + 2, y + 2, w - 4, h - 4, 3, rgb(0x0E0E0E));
}
// ส่วนนิ่งทั้งหมด
inline void ctStatic() {
  const float cx = CT_CX, cy = CT_CY, R = CT_R;
  const int K = kMax();
  clear(rgb(0x171717));
  for (int i = 0; i < 8; i++) {
    int x = ctX(i), y = ctY(i);
    rrect(x, y + 3, CT_W, CT_H, 5, rgb(0x050505));                  // เงาใต้ช่อง
    rrect(x, y, CT_W, CT_H, 5, rgb(0x2C2C2C), rgb(0x0A0A0A), 1);
    fill(x + 5, y + 2, CT_W - 10, CT_H / 2 - 2, rgb(0x343434));
    fill(x + 5, y + 1, CT_W - 10, 1, rgb(0x5A5A5A));                // ขอบบนสะท้อนแสง
    rrect(ctGx(i), y + 4, 12, CT_H - 8, 2, rgb(0x0E0E0E));           // ร่องแถบขีด
  }
  circle(cx, cy + 5, R + 8, rgb(0x050505));
  circle(cx, cy, R + 7, rgb(0x9A9A9A));
  arc(cx, cy, R + 5, M_PI * 1.1f, M_PI * 1.6f, rgb(0xD8D8D8), 3);  // แสงบนขอบโลหะ
  circle(cx, cy, R + 2, rgb(0x111111));
  float aRed = ctA(redF());
  arc(cx, cy, R * .8f, CT_A0, aRed, rgb(0xE8DC5A), R * .4f + 1);
  arc(cx, cy, R * .8f, aRed, CT_A0 + CT_SW, rgb(0xD41818), R * .4f + 1);
  arc(cx, cy, R * .8f, 0, M_PI / 2, rgb(0x4A4A4A), R * .4f + 1);
  for (int v = 0; v <= K * 1000; v += 250) {
    float a = ctA(v / (K * 1000.f));
    bool maj = v % 1000 == 0;
    float r0 = R * (maj ? .85f : .92f);
    line(cx + cosf(a) * r0, cy + sinf(a) * r0, cx + cosf(a) * (R - 1), cy + sinf(a) * (R - 1), rgb(0x1E1E1E), maj ? 2.5f : 1.2f);
  }
  for (int k = 0; k <= K; k++) {
    float a = ctA((float)k / K);
    bool h = k * 1000 >= maxRpm();
    text(f0(k), (int)(cx + cosf(a) * R * .74f), (int)(cy + sinf(a) * R * .74f + 7), 19, h ? WH : rgb(0x222222), CENTER, 900);
  }
  circle(cx, cy + 3, R * .61f, rgb(0x000000));
  radial(cx, cy, R * .6f, rgb(0x2A2A2A), rgb(0x161616), rgb(0x060606), .55f, -R * .25f);
  arc(cx, cy, R * .56f, 0, 6.2832f, CT_YL, 2.5f);
  text("DIDISSNAP", (int)cx, (int)cy - 24, 11, CT_YL, CENTER, 900);
}
inline void ctCell(int idx, int def, const char* lab, const char* v, float f, bool warn) {
  int x = ctX(idx), y = ctY(idx);
  bool right = idx >= 4;
  sp::Cell o;
  char lb[24];
  if (sp::sub(idx, def, x, y, CT_W, CT_H, o)) {
    snprintf(lb, sizeof(lb), "%s %s", o.lab, o.u);
    lab = lb; v = o.v; f = o.f; warn = o.warn;
  }
  int gx = ctGx(idx);
  const int n = 10;
  int on = (int)lroundf(clamp01(f) * n);
  float sh = (CT_H - 12) / (float)n;
  for (int i = 0; i < n; i++) fill(gx + 2, (int)(y + CT_H - 6 - (i + 1) * sh), 8, max(1, (int)sh - 1), i < on ? CT_YL : rgb(0x34342A));
  int tx = right ? x + CT_W - 20 : x + 20;
  Align al = right ? RIGHT : LEFT;
  text(v, tx, y + 38, 30, warn && blink() ? RD : CT_YL, al, 900);
  text(lab, tx, y + 53, 9, rgb(0xBBBBBB), al, 700);
}
inline void pCenter() {
  const float cx = CT_CX, cy = CT_CY, R = CT_R;
  if (!stCopy(4)) ctStatic();
  ctCell(0, 18, "MANIFOLD PRESSURE", f0(D.map), D.map / 250, false);
  ctCell(1, 3, "BOOST", f1(D.boost), (D.boost + 1) / 3, false);
  ctCell(2, 5, "THROTTLE POSITION", f0(D.tps), D.tps / 100, false);
  ctCell(3, 7, "FUEL LEVEL", f0(D.fuel), D.fuel / 100, false);
  ctCell(4, 0, "COOLANT TEMP", f0(D.ect), (D.ect - 40) / 80, hot());
  ctCell(5, 1, "INTAKE AIR TEMP", f0(D.iat), D.iat / 80, false);
  ctCell(6, 2, "BATTERY", f1(D.volt), (D.volt - 10) / 6, D.volt > 1 && D.volt < 12);
  ctCell(7, 4, "ENGINE LOAD", f0(D.load), D.load / 100, false);
  if (over() && blink()) {                                           // ถึงรอบตัด: โซนแดงกะพริบ
    float aRed = ctA(redF());
    arc(cx, cy, R * .8f, aRed, CT_A0 + CT_SW, rgb(0xFF6A6A), R * .4f + 1);
  }
  if (showPeak()) { float pa = ctA(peakF()); line(cx + cosf(pa) * R * .8f, cy + sinf(pa) * R * .8f, cx + cosf(pa) * R, cy + sinf(pa) * R, WH, 3); }
  needle(cx, cy, ctA(rpmF()), 0, R * .97f);
  // ช่องเกียร์ / ความเร็ว / รอบ (ทับขอบล่างขวาของจาน เหมือนในแอป)
  ctBox((int)cx + 7, (int)cy + 10, 30, 40);
  text(D.gear, (int)cx + 22, (int)cy + 37, 22, WH, CENTER, 900);
  text("GEAR", (int)cx + 22, (int)cy + 46, 7, rgb(0xBBBBBB), CENTER, 700);
  ctBox((int)cx + 40, (int)cy + 10, 58, 40);
  text(f0(D.spd), (int)cx + 69, (int)cy + 36, 21, WH, CENTER, 900);
  text("SPEED KPH", (int)cx + 69, (int)cy + 46, 7, rgb(0xBBBBBB), CENTER, 700);
  ctBox((int)cx + 7, (int)cy + 53, 91, 30);
  text(f0(D.rpm), (int)cx + 52, (int)cy + 73, 16, over() ? RD : WH, CENTER, 900);
  text("RPM", (int)cx + 52, (int)cy + 80, 7, rgb(0xBBBBBB), CENTER, 700);
  dots();
  shiftFlash();
}
#endif

// ---------------------------------------------------------------- 6 Strip
inline void box6(int x, int y, int w, int h) { rrect(x, y, w, h, 6, rgb(0x1B1B1D), rgb(0x333333)); }
inline void sm6(int i, const char* l, const char* v, float f, uint16_t vc = WH, int def = -1) {
  int x = 6 + i * 94;
  sp::Cell o;
  char lb[24];
  if (sp::sub(3 + i, def, x, 196, 88, 60, o)) {
    snprintf(lb, sizeof(lb), "%s %s", o.lab, o.u);
    l = lb; v = o.v; f = o.f; vc = o.c;
  }
  box6(x, 196, 88, 60);
  text(l, x + 6, 211, 11, rgb(0xBBBBBB), LEFT, 500);
  text(v, x + 82, 240, 24, vc, RIGHT, 900);
  for (int j = 0; j < 6; j++) fill(x + 6 + j * 8, 246, 6, 4, (float)j / 6 < f ? GR : rgb(0x333333));
}
inline void p6() {
  clear(BK);
  const int K = kMax();
  float fr = rpmF(), red = redF();
  text(f0(D.rpm), 8, 50, 50, over() ? RD : WH, LEFT, 900, true);
  text("RPM", 8, 64, 11, rgb(0xBBBBBB), LEFT, 600);
  const int x0 = 150, x1 = 470, NB = 60;
  for (int i = 0; i < NB; i++) {
    float f = (float)i / NB;
    int x = (int)(x0 + f * (x1 - x0));
    bool pk = showPeak() && fabsf(f - peakF()) < .5f / NB;
    fill(x, 10, 4, i % 5 ? 22 : 30, pk ? WH : f < fr ? (f >= red ? RD : heatC(f, ORG)) : rgb(0x3A2A10));
  }
  for (int k = 1; k <= K; k++) text(f0(k), (int)(x0 + (float)k / K * (x1 - x0) - 3), 54, 13, k * 1000 >= maxRpm() ? RD : WH, CENTER, 600);
  circle(x0 + fr * (x1 - x0), 46, 3.5f, WH);
  obd(474, 14, RIGHT);
  {
    char lb[24];
    const char *l = "TRIP km", *v = f1(fmodf(D.trip, 1000));
    uint16_t c = WH;
    sp::Cell o;
    if (sp::sub(0, 9, 6, 68, 140, 60, o)) { snprintf(lb, sizeof(lb), "%s %s", o.lab, o.u); l = lb; v = o.v; c = o.c; }
    box6(6, 68, 140, 60);
    text(l, 12, 84, 12, rgb(0xBBBBBB), LEFT, 500);
    text(v, 140, 120, 30, c, RIGHT, 900);
  }
  {
    char lb[24];
    const char *l = "FUEL %", *v = f0(D.fuel);
    uint16_t c = WH;
    float f = D.fuel / 100;
    sp::Cell o;
    if (sp::sub(1, 7, 6, 132, 140, 58, o)) { snprintf(lb, sizeof(lb), "%s %s", o.lab, o.u); l = lb; v = o.v; c = o.c; f = o.f; }
    box6(6, 132, 140, 58);
    text(l, 12, 148, 12, rgb(0xBBBBBB), LEFT, 500);
    text(v, 140, 178, 30, c, RIGHT, 900);
    for (int i = 0; i < 10; i++) fill(12 + i * 9, 180, 7, 5, (float)i / 10 < f ? GR : rgb(0x333333));
  }
  box6(152, 68, 82, 122);
  text("GEAR", 160, 84, 12, rgb(0xBBBBBB), LEFT, 500);
  text(D.gear, 193, 176, 84, YEL, CENTER, 900);
  {
    const char *l = "SPEED", *u = "km/h", *v = f0(D.spd);
    uint16_t c = WH;
    sp::Cell o;
    if (sp::sub(2, 8, 240, 68, 234, 122, o)) { l = o.lab; u = o.u; v = o.v; c = o.c; }
    box6(240, 68, 234, 122);
    text(l, 248, 84, 12, rgb(0xBBBBBB), LEFT, 500);
    text(v, 440, 170, 92, c, RIGHT, 900);
    text(u, 466, 182, 12, rgb(0xBBBBBB), RIGHT, 500);
  }
  sm6(0, "COOLANT", f0(D.ect), (D.ect - 40) / 90, ectC(), 0);
  sm6(1, "IAT C", f0(D.iat), D.iat / 80, WH, 1);
  sm6(2, "BATT V", f1(D.volt), (D.volt - 10) / 6, WH, 2);
  sm6(3, "TPS %", f0(D.tps), D.tps / 100, WH, 5);
  sm6(4, "LOAD %", f0(D.load), D.load / 100, WH, 4);
  dots();
  shiftFlash();
}

// ---------------------------------------------------------------- 7 Race dash สีส้ม
inline void p7() {
  clear(BK);
  float fr = rpmF(), sl = fmaxf(0.f, (D.rpm - maxRpm() * .55f) / (maxRpm() * .45f));
  for (int i = 0; i < 12; i++) {
    bool on = (float)i / 12 < sl;
    uint16_t c = i < 4 ? GR : (i < 8 ? YEL : RD);
    rrect(8 + i * 39, 6, 33, 16, 2, on ? (over() ? (blink() ? c : rgb(0x222222)) : c) : rgb(0x2A2A2A), rgb(0x555555));
  }
  fill(8, 28, 464, 6, rgb(0x3A1D00));
  fill(8, 28, (int)(464 * fr), 6, ORG);
  if (showPeak()) fill(8 + (int)(464 * peakF()) - 1, 26, 3, 10, WH);
  const char* L[4][2] = {{"Water TMP", f0(D.ect)}, {"Air TMP", f0(D.iat)}, {"Air Press", f1(D.map / 100)}, {"AIR FLOW", f1(D.maf)}};
  const char* R[4][2] = {{"Km/h", f0(D.spd)}, {"ENGINE L", f1(D.load)}, {"Short FT", f1(D.stft)}, {"Batt Vol", f1(D.volt)}};
  static const int8_t kLD[4] = {0, 1, 18, 6}, kRD[4] = {8, 4, 10, 2};
  for (int i = 0; i < 4; i++) {
    int y = 58 + i * 52;
    sp::Cell o;
    const char *ll = L[i][0], *lv = L[i][1], *rl = R[i][0], *rv = R[i][1];
    uint16_t lc = i == 0 ? ectC(ORG) : ORG, rc = ORG;
    if (sp::sub(i, kLD[i], 0, y - 18, 122, 50, o)) { ll = o.lab; lv = o.v; lc = o.warn ? RD : ORG; }
    if (sp::sub(4 + i, kRD[i], 358, y - 18, 122, 50, o)) { rl = o.lab; rv = o.v; rc = o.warn ? RD : ORG; }
    text(ll, 8, y, 17, ORG, LEFT, 700, true);
    text(lv, 60, y + 26, 26, lc, CENTER, 900, true);
    text(rl, 472, y, 17, ORG, RIGHT, 700, true);
    text(rv, 420, y + 26, 26, rc, CENTER, 900, true);
  }
  text(f0(D.rpm), 236, 66, 30, over() ? RD : ORG, RIGHT, 900, true);
  text("r/min", 242, 64, 16, ORG, LEFT, 700, true);
  text("Race", 240, 100, 22, ORG, CENTER, 900);
  text(D.gear, 240, 250, 150, ORG, CENTER, 900, true);
  obd(8, 264);
  dots();
}

// ---------------------------------------------------------------- 8 Gear arc + MAX/MIN
inline void row8(int y, const char* l, const char* v, const char* tag, float f, float mk, uint16_t vc = WH, int idx = -1, int def = -1) {
  sp::Cell o;
  if (idx >= 0 && sp::sub(idx, def, 294, y - 16, 184, 70, o)) { l = o.lab; v = o.v; tag = o.u; f = o.f; mk = -1; vc = o.c; }
  text(l, 300, y, 14, rgb(0xDDDDDD), LEFT, 600);
  text(tag, 474, y, 10, YEL, RIGHT, 700);
  text(v, 300, y + 32, 30, vc, LEFT, 900);
  fill(300, y + 40, 174, 6, rgb(0x333333));
  fill(300, y + 40, (int)(174 * clamp01(f)), 6, rgb(0x3AA0FF));
  if (mk >= 0) fill(300 + (int)(174 * clamp01(mk)) - 1, y + 36, 3, 14, YEL);
}
inline void p8() {
  clear(BK);
  const int K = kMax();
  float fr = rpmF(), red = redF();
  const float cx = 150, cy = 148, R = 106, a0 = M_PI * .75f, a1 = M_PI * 2.25f;
  auto A = [&](float f) { return a0 + (a1 - a0) * f; };
  arc(cx, cy, R, a0, a1, rgb(0x2C2C30), 16);
  arc(cx, cy, R, a0, A(fminf(fr, red)), heatC(fr, rgb(0x3AA0FF)), 16);
  if (showPeak()) { float pa = A(peakF()); line(cx + (R - 9) * cosf(pa), cy + (R - 9) * sinf(pa), cx + (R + 9) * cosf(pa), cy + (R + 9) * sinf(pa), WH, 3); }
  if (fr > red) arc(cx, cy, R, A(red), A(fr), RD, 16);
  arc(cx, cy, R + 11, A(red), a1, RD, 4);
  for (int k = 0; k <= K; k++) {
    float a = A((float)k / K);
    text(f0(k), (int)(cx + (R - 28) * cosf(a)), (int)(cy + (R - 28) * sinf(a) + 7), 19, k * 1000 >= maxRpm() ? RD : rgb(0xDDDDDD), CENTER, 600);
  }
  float an = A(fr);
  if (didicfg::cfg.needle == 0) line(cx + 30 * cosf(an), cy + 30 * sinf(an), cx + (R + 6) * cosf(an), cy + (R + 6) * sinf(an), ORG, 4);
  else needle(cx, cy, an, 30, R + 6);
  circle(cx, cy, 28, rgb(0x111111), ORG, 2);
  text("GEAR", (int)cx, (int)cy - 10, 9, ORG, CENTER, 600);
  text(D.gear, (int)cx, (int)cy + 20, 30, WH, CENTER, 900);
  text(f0(D.spd), (int)cx, (int)cy + 82, 40, WH, CENTER, 900);
  text("km/h - x1000 RPM", (int)cx, (int)cy + 100, 11, rgb(0xAAAAAA), CENTER, 500);
  obd(6, 16);
  shiftLeds(84, 2, 150);
  char v[16], t[24];
  snprintf(v, 16, "%d\xC2\xB0", (int)lroundf(D.ect));
  snprintf(t, 24, "MAX %d", (int)lroundf(D.pEct));
  row8(36, "COOLANT", v, t, (D.ect - 40) / 90, (D.pEct - 40) / 90, ectC(), 0, 0);
  snprintf(v, 16, "%d\xC2\xB0", (int)lroundf(D.iat));
  snprintf(t, 24, "MAX %d", (int)lroundf(D.pIat));
  row8(110, "IAT", v, t, D.iat / 80, D.pIat / 80, WH, 1, 1);
  if (D.pVmin < 90) snprintf(t, 24, "MIN %.1f", D.pVmin); else snprintf(t, 24, "MIN --");
  row8(184, "VOLT", f1(D.volt), t, (D.volt - 10) / 6, (D.pVmin - 10) / 6, WH, 2, 2);
  char pk[48];
  snprintf(pk, 48, "PEAK %d rpm   %d km/h", (int)lroundf(D.pRpm), (int)lroundf(D.pSpd));
  text(pk, 240, 256, 13, YEL, CENTER, 700);
  dots();
  shiftFlash();
}

// ---------------------------------------------------------------- 9-12 หน้ารูป
// ช่องค่าในแถวล่าง: ป้าย + ตัวเลข + หน่วยเล็ก
inline void slotBox(int i, int x, int y, int k) {
  SlotV d = slotVal(i);
  pt(slotName(i), x, y, PX_LAB);
  int vy = y + lh() + 6;
  pt(d.v, x, vy, k, d.c);
  pt(d.unit, x + pxWidth(d.v, k) + 3, vy + 8 * k - 8, 1);
}
// ความกว้างที่ช่องต้องใช้ (คิดจากค่าที่กว้างสุดของช่องนั้น ช่องจะไม่ขยับไปมาตอนตัวเลขเปลี่ยน)
inline int slotNeed(int i, int k) {
  return max(pxWidth(slotName(i), PX_LAB), pxWidth(slotWidest(i), k) + 3 + pxWidth(slotVal(i).unit, 1));
}
// ---- หน้า 13: ตัวละครเปลี่ยนหน้าตามรอบ (จาก RpmFacePage) ----
#define RF_REDLINE 7500        // รอบ redline ของหน้านี้
#define RF_REDLINE_FACE 13     // หน้าตอนถึง/เกิน redline
#define RF_HYST 80             // กันหน้ากะพริบตรงรอยต่อ (รอบ)
struct RfRange { uint16_t from; uint8_t face; };
static const RfRange RF_RANGES[] = {
  {0, 19},     // 0-599     : หลับตาอมยิ้ม
  {600, 18},   // 600-1199  : หาว
  {1200, 5},   // 1200-1999 : นิ่ง
  {2000, 1},   // 2000-3499 : ยิ้ม
  {3500, 2},   // 3500-4299 : หัวเราะตาปิด
  {4300, 14},  // 4300-4999 : ตื่นเต้นอ้าปาก
  {5000, 8},   // 5000-5799 : ยิ้มกว้างเหงื่อตก
  {5800, 7},   // 5800-6499 : หัวเราะเหงื่อตก
  {6500, 11},  // 6500-7199 : เกร็งเหงื่อตก
  {7200, 4},   // 7200-7499 : ตกใจเหงื่อตก
};
static const int RF_N = sizeof(RF_RANGES) / sizeof(RF_RANGES[0]);
static int rfRange = 0;                 // ช่วงปัจจุบัน (-2 = redline)
static volatile int rfFace = 19;        // ใบหน้าที่แสดง (1-19) — ตั้งก่อนวาดแต่ละเฟรม (ทุกแถบใช้ค่าเดียวกัน)
// เรียกครั้งเดียวต่อเฟรม ก่อนวาด
inline void rfTick(int rpm) {
  int r;
  if (rfRange == -2 ? rpm >= RF_REDLINE - RF_HYST : rpm >= RF_REDLINE) r = -2;
  else {
    r = 0;
    for (int i = 0; i < RF_N; i++) if (rpm >= RF_RANGES[i].from) r = i;
    // ขาลง: ต้องต่ำกว่าขอบช่วงปัจจุบันเกิน RF_HYST ถึงจะเปลี่ยน (ขาขึ้นเปลี่ยนทันที)
    if (rfRange >= 0 && r < rfRange && rpm >= RF_RANGES[rfRange].from - RF_HYST) r = rfRange;
  }
  rfRange = r;
  rfFace = r == -2 ? RF_REDLINE_FACE : RF_RANGES[r].face;
}
inline void rfDrawFace() {
  const uint16_t* f = RF_FACES[(rfFace - 1) % RF_FACE_COUNT];
  for (int y = max(GY0, RF_FACE_Y); y < min(GY1, RF_FACE_Y + RF_FACE_H); y++)
    memcpy(GBUF + y * W + RF_FACE_X, f + (y - RF_FACE_Y) * RF_FACE_W, RF_FACE_W * 2);
}

inline void p13Overlay();
inline void p9() {                   // หน้า 13
  bg::draw();
  rfDrawFace();
  p13Overlay();
}
// ตัวเลข/แถบแบบหน้า 13 (ใช้กับหน้า 14-16 ได้ด้วย เมนู PAGES > P14-P16 STYLE)
inline void p13Overlay() {
  pt("RPM", 10, 10, PX_LAB);
  int rr = 10 + pxWidth("RPM", PX_LAB) + 12 + pxWidth("8888", PX_RPM);
  pt(f0(D.rpm), rr, 10, PX_RPM, over() ? PXR : WH, RIGHT);
  int y = 10 + max(8 * PX_RPM, lh()) + 8;
  rpmHp(8, y, PX_BAR_W, PX_BAR_H);
  // ความเร็ว: มุมขวาบน (ปิดได้ในเมนู PAGES > P13 SPEED)
  if (didicfg::cfg.p13spd) {
    int sx = 8 + PX_BAR_W + 22;
    pt("SPEED", sx, 10, PX_LAB);
    int sr = sx + pxWidth("888", PX_SPD);
    pt(f0(D.spd), sr, 10 + lh() + 6, PX_SPD, WH, RIGHT);
    pt("km/h", sr + 8, 10 + lh() + 6 + 8 * PX_SPD - lh(), PX_LAB);
  }
  // แถวล่าง 4 ช่อง (เลือกค่าได้จากเมนู/แอป/เว็บ)
  const auto& c = didicfg::cfg;
  const int sl[4] = {c.p13a, c.p13b, c.p13c, c.p13d};
  int id[4], need[4], k = PX_SM, gap = 0;
  for (int i = 0; i < 4; i++) id[i] = constrain(sl[i], 0, didicfg::N_SLOTS - 1);
  for (;; k--) {                     // กระจายช่องให้เต็มความกว้าง ถ้าไม่พอใช้ตัวเลขเล็กลง
    int sum = 0;
    for (int i = 0; i < 4; i++) sum += need[i] = slotNeed(id[i], k);
    gap = (W - 20 - sum) / 3;
    if (gap >= 10 || k == 1) break;
  }
  int by = 250 - (lh() + 6 + 8 * PX_SM);
  int x = 10;
  for (int i = 0; i < 4; i++) {
    sp::reg(sp::CFG_SLOT + i, x - 4, by - 6, need[i] + 8, 250 - by + 14, id[i]);   // กดค้าง = เปลี่ยนค่าช่องล่าง (ค่าตั้ง p13a-p13d)
    slotBox(id[i], x, by + 8 * (PX_SM - k), k);
    x += need[i] + gap;
  }
  obd(474, 14, RIGHT);
  dots();
  shiftFlash();
}
// หน้า 14-16: แบบ 0 = แถบบนแบบเดิม · แบบ 1 = แบบหน้า 13 (ใช้ช่องค่า 4 ช่อง + SPEED ชุดเดียวกับหน้า 13)
inline bool p13Style(int page) { return (didicfg::cfg.picLay >> (page - PG_RUN)) & 1; }
inline void pTop() {          // 14, 15, 16
  bool p13s = p13Style(didicfg::cfg.page);
  if (!bg::draw()) noPics(p13s);
  if (p13s) { p13Overlay(); return; }
  topBar();
  dots();
  shiftFlash();
}
inline void p12() { pTop(); }

// ================================================================ หน้า 18-20 (ได้แรงบันดาลใจจากจอแต่งรถ — ออกแบบเอง ไม่มีโลโก้/ชื่อยี่ห้อ)
//  ทุกช่องตัวเลข: กดค้าง = เปลี่ยนค่า (slotpick.h) · ส่วนที่ไม่ขยับวาดครั้งเดียวเก็บใน PSRAM (stPrep)
// ช่อง idx ของหน้านี้: ลงทะเบียนพื้นที่กดค้าง แล้วคืนเลขค่าที่ใช้ (ผู้ใช้เลือก หรือค่าเริ่มต้น def)
inline int slotM(int idx, int def, int x, int y, int w, int h) {
  sp::reg(idx, x, y, w, h, def);
  int m = sp::cur(idx);
  return m >= 0 ? m : def;
}

// ---------------------------------------------------------------- 18 Green sweep: แถบรอบโค้งจากล่างซ้ายขึ้นไปตามขอบบน + ช่องเขียว
constexpr uint16_t SW_G = rgb(0x3CE63C), SW_GD = rgb(0x169C1E), SW_GL = rgb(0x2EDB2E);
// จุดบนขอบแถบที่ t (0 = ล่างซ้าย · 1 = ขวาบน) · outer = ขอบนอก / ใน
inline void swPt(float t, bool outer, float& x, float& y) {
  const float tc = .45f;
  if (t < tc) {
    float a = M_PI + t / tc * (M_PI / 2);
    x = 150 + cosf(a) * (outer ? 136 : 94);
    y = 262 + sinf(a) * (outer ? 236 : 174);
  } else {
    x = 150 + (t - tc) / (1 - tc) * 312;
    y = outer ? 26 : 88;
  }
}
inline void swBand(float t0, float t1, uint16_t c) {
  const int N = 160;
  int i0 = (int)(t0 * N), i1 = (int)ceilf(t1 * N);
  for (int i = i0; i < i1; i++) {
    float a = fmaxf(t0, (float)i / N), b = fminf(t1, (float)(i + 1) / N);
    if (b <= a) continue;
    float xs[4], ys[4];
    swPt(a, true, xs[0], ys[0]); swPt(b, true, xs[1], ys[1]); swPt(b, false, xs[2], ys[2]); swPt(a, false, xs[3], ys[3]);
    // ขยายขอบเล็กน้อยกันรอยต่อระหว่างชิ้น
    poly(xs, ys, 4, c);
  }
}
static const int SW_BX[3] = {98, 232, 348}, SW_BW[3] = {114, 92, 118};
static const int SW_SX[4] = {82, 176, 276, 372}, SW_SW = 70;
inline void swBoxRect(int x, int y, int w, int h) {
  rrect(x, y, w, h, 3, SW_GD, SW_G, 2);
}
inline void swStatic() {
  clear(rgb(0x070B07));
  for (int r = 0; r < 12; r++)                                       // ลายรังผึ้งจาง ๆ
    for (int c = 0; c < 18; c++) {
      float cx = c * 28 + (r & 1 ? 14 : 0), cy = r * 24;
      float xs[7], ys[7];
      for (int k = 0; k < 7; k++) { float a = k * M_PI / 3 + M_PI / 6; xs[k] = cx + cosf(a) * 15; ys[k] = cy + sinf(a) * 15; }
      for (int k = 0; k < 6; k++) line(xs[k], ys[k], xs[k + 1], ys[k + 1], rgb(0x122016), 1);
    }
  swBand(0, 1, rgb(0x4A4A4A));
  float px = 0, py = 0, qx = 0, qy = 0;
  for (int i = 0; i <= 120; i++) {                                    // ขอบเขียว
    float t = i / 120.f, ox, oy, ix, iy;
    swPt(t, true, ox, oy); swPt(t, false, ix, iy);
    if (i) { line(px, py, ox, oy, SW_G, 2); line(qx, qy, ix, iy, SW_G, 2); }
    px = ox; py = oy; qx = ix; qy = iy;
  }
  line(px, py, qx, qy, SW_G, 2);
  { float ox, oy, ix, iy; swPt(0, true, ox, oy); swPt(0, false, ix, iy); line(ox, oy, ix, iy, SW_G, 2); }
  const int K = kMax();
  for (int k = 1; k <= K; k++) {                                      // ตัวเลขรอบนอกแถบ
    float t = (float)k / K, ox, oy;
    swPt(t, true, ox, oy);
    float nx = 0, ny = -1;
    if (t < .45f) { float a = M_PI + t / .45f * (M_PI / 2); nx = cosf(a); ny = sinf(a); }
    bool red = k * 1000 >= maxRpm();
    int tx = (int)(ox + nx * 13), ty = (int)(oy + ny * 13 + 8);
    if (t >= .45f) { tx = (int)ox - (k == K ? 8 : 0); ty = 20; }
    text(f0(k), tx, ty, 20, red ? RD : WH, CENTER, 900, true);
  }
  for (int i = 0; i < 3; i++) swBoxRect(SW_BX[i], 122, SW_BW[i], 38);
  for (int r = 0; r < 2; r++)
    for (int i = 0; i < 4; i++) swBoxRect(SW_SX[i], 180 + r * 46, SW_SW, 28);
}
inline void swCell(int idx, int def, int x, int y, int w, int h, float vs) {
  int m = slotM(idx, def, x, y - 16, w, h + 16);
  sp::SlotV v = sp::val(m);
  text(sp::name(m), x + w / 2, y - 4, vs > 24 ? 14 : 12, SW_GL, CENTER, 800, true);
  text(v.v, x + w - 6, y + h - (h - vs * .72f) / 2, vs, v.warn && blink() ? RD : WH, RIGHT, 800, true);
}
inline void pSweep() {
  if (!stCopy(PG_SWEEP)) swStatic();
  float f = rpmF(), red = redF();
  if (f > 0) {
    swBand(0, fminf(f, red), rgb(0xD4D4D4));
    if (f > red) swBand(red, f, over() && blink() ? rgb(0xFF7070) : rgb(0xFF3030));
  }
  text(D.gear, 34, 56, 50, WH, CENTER, 900, true);
  text("GEAR", 34, 72, 12, SW_GL, CENTER, 800, true);
  swCell(0, 17, SW_BX[0], 122, SW_BW[0], 38, 30);
  swCell(1, 8, SW_BX[1], 122, SW_BW[1], 38, 30);
  swCell(2, 11, SW_BX[2], 122, SW_BW[2], 38, 30);
  static const int8_t kD2[8] = {0, 3, 4, 10, 18, 2, 5, 1};
  for (int r = 0; r < 2; r++)
    for (int i = 0; i < 4; i++) swCell(3 + r * 4 + i, kD2[r * 4 + i], SW_SX[i], 180 + r * 46, SW_SW, 28, 21);
  dots();
  shiftFlash();
}

// ---------------------------------------------------------------- 19 Tile grid: แถบรอบแดง + ช่องสีเทา 10 ช่อง ป้ายฟ้าใต้ช่อง
constexpr uint16_t TL_BL = rgb(0x2A78F0), TL_TILE = rgb(0x8E949C);
static const int TL_X[3] = {18, 170, 322}, TL_Y[3] = {70, 134, 198}, TL_W = 140, TL_H = 40;
inline void tlStatic() {
  clear(rgb(0x081322));
  for (int i = 0; i < 9; i++) line(-40 + i * 70, 272, 120 + i * 60, 0, rgb(0x14263C), 1);   // เส้นเฉียงจาง ๆ
  for (int i = 0; i < 6; i++) line(0, 40 + i * 50, 480, 120 + i * 30, rgb(0x102036), 1);
  frame(24, 10, 272, 30, WH, 1);
  fill(25, 11, 270, 28, BK);
  rrect(322, 8, TL_W, 32, 2, TL_TILE);
  for (int r = 0; r < 3; r++)
    for (int c = 0; c < 3; c++) rrect(TL_X[c], TL_Y[r], TL_W, TL_H, 2, TL_TILE);
}
inline void tlTile(int idx, int def, int x, int y, int w, int h, float vs) {
  int m = slotM(idx, def, x, y, w, h + 18);
  sp::SlotV v = sp::val(m);
  int uw = textWidth(v.unit, 12, 700);
  int vx = x + w - 6 - uw - 3;
  uint16_t c = v.warn && blink() ? RD : WH;
  text(v.v, vx + 1, y + h - 7 + 1, vs, rgb(0x303438), RIGHT, 800);   // เงา
  text(v.v, vx, y + h - 7, vs, c, RIGHT, 800);
  text(v.unit, x + w - 6, y + h - 7, 12, WH, RIGHT, 700);
  text(sp::name(m), x + w - 2, y + h + 14, 12, TL_BL, RIGHT, 900, true);
}
inline void pTiles() {
  if (!stCopy(PG_TILES)) tlStatic();
  float f = rpmF(), red = redF();
  int bw = (int)(270 * clamp01(f));
  fill(25, 11, bw, 28, over() && blink() ? rgb(0xFF7070) : (f >= red ? rgb(0xFF2020) : rgb(0xE01010)));
  text("RPM", 236, 62, 13, TL_BL, RIGHT, 900, true);
  text(f0(D.rpm), 298, 64, 24, over() ? RD : WH, RIGHT, 800);
  tlTile(0, 0, 322, 8, TL_W, 32, 22);
  static const int8_t kDG[9] = {3, 1, 18, 5, 4, 6, 7, 2, 11};
  for (int r = 0; r < 3; r++)
    for (int c = 0; c < 3; c++) tlTile(1 + r * 3 + c, kDG[r * 3 + c], TL_X[c], TL_Y[r], TL_W, TL_H, 26);
  dots();
  shiftFlash();
}

// ---------------------------------------------------------------- 20 Night bar: แถบรอบลายเส้นสีม่วงอ่อน + ค่า 9 ช่อง ป้ายเหลือง พื้นดำ
constexpr uint16_t NT_BAR = rgb(0x9696EC), NT_OFF = rgb(0x1A1A2C), NT_YL = rgb(0xF2C23C);
static const int NT_X0 = 14, NT_W = 452, NT_Y = 20, NT_H = 70;
static const int NT_CX[3] = {14, 170, 326}, NT_RY[3] = {128, 176, 224};
inline void ntStatic() {
  clear(BK);
  for (int x = 0; x < NT_W; x += 3) fill(NT_X0 + x, NT_Y, 2, NT_H, NT_OFF);
  const int K = kMax();
  for (int k = 0; k <= K; k++) {                                       // ตัวเลขรอบไล่ขึ้นทางขวา
    float t = (float)k / K;
    int x = NT_X0 + (int)(t * (NT_W - 8)), y = NT_Y + NT_H + 30 - (int)(t * 24);
    text(f0(k), x + 4, y, 14, k * 1000 >= maxRpm() ? RD : WH, CENTER, 800);
  }
  for (int r = 0; r < 3; r++) line(6, NT_RY[r] + 46, 474, NT_RY[r] - 4, rgb(0x34343C), 1);   // เส้นเฉียงคั่นแถว
}
inline void ntCell(int idx, int def, int x, int y) {
  int m = slotM(idx, def, x, y, 150, 46);
  sp::SlotV v = sp::val(m);
  text(sp::name(m), x + 2, y + 13, 14, NT_YL, LEFT, 800, true);
  text(v.v, x + 112, y + 41, 26, v.warn && blink() ? RD : WH, RIGHT, 800);
  text(v.unit, x + 116, y + 41, 11, rgb(0xBBBBBB), LEFT, 700);
}
inline void pNight() {
  if (!stCopy(PG_NIGHT)) ntStatic();
  float f = clamp01(rpmF()), red = redF();
  int lit = (int)(f * NT_W);
  for (int x = 0; x < lit; x += 3) fill(NT_X0 + x, NT_Y, 2, NT_H, (float)x / NT_W >= red ? (over() && blink() ? rgb(0xFF8080) : rgb(0xFF4040)) : NT_BAR);
  static const int8_t kDN[9] = {17, 8, 0, 5, 3, 1, 4, 18, 2};
  for (int r = 0; r < 3; r++)
    for (int c = 0; c < 3; c++) ntCell(r * 3 + c, kDN[r * 3 + c], NT_CX[c], NT_RY[r]);
  dots();
  shiftFlash();
}

// ---------------------------------------------------------------- ภาพนิ่งของหน้า (เก็บใน PSRAM ทีละหน้า)
typedef void (*StFn)();
inline StFn stFnFor(int page) {
  switch (page) {
#if DIDI_VW43
    case 4: return ctStatic;
#endif
    case PG_SWEEP: return swStatic;
    case PG_TILES: return tlStatic;
    case PG_NIGHT: return ntStatic;
    default: return nullptr;
  }
}
// เรียกจาก loop ก่อนวาด (คอร์เดียว): สร้างใหม่เมื่อเข้าหน้า / เปลี่ยนรอบตัด · หน้าที่ไม่ใช้ = คืน PSRAM
inline void stPrep(int page) {
  StFn fn = stFnFor(page);
  if (!fn) { if (stBg) { free(stBg); stBg = nullptr; stPage = -1; } return; }
  int key = kMax() * 100000 + maxRpm();
  if (stBg && stPage == page && key == stKey) return;
  if (!stBg) stBg = (uint16_t*)heap_caps_malloc(W * H * 2, MALLOC_CAP_SPIRAM);
  if (!stBg) return;
  stPage = -1;
  gfx::target(stBg);
  fn();
  stKey = key;
  stPage = page;
}

#include "page_anime.h"

inline void draw(int p) {
  switch (p) {
    case 0: p1(); break;
    case 1: p2(); break;
    case 2: p3(); break;
    case 3: p4(); break;
#if DIDI_VW43
    case 4: pCenter(); break;
#else
    case 4: p5(); break;
#endif
    case 5: p6(); break;
    case 6: p7(); break;
    case 7: p8(); break;
    case 8: pages2::redstripe(); dots(); break;
    case 9: pages2::ecu(); dots(); shiftFlash(); break;
    case 10: pages2::record(); dots(); break;
    case 11: pages2::pids(); dots(); break;
    case PG_SWEEP: pSweep(); break;
    case PG_TILES: pTiles(); break;
    case PG_NIGHT: pNight(); break;
    case PG_PIC: p9(); break;
    case PG_RUN: pTop(); break;
    case PG_PHOTO: case PG_RPM: if (isAnime(p)) pAnime(); else pTop(); break;   // หน้า 18 / 19: เต็มจอ หรือแบบกรอบ GIF (เมนู)
    case PG_ANIME: case PG_ANIME2: pAnime(); break;
    default: p12(); break;
  }
}

}  // namespace pages
