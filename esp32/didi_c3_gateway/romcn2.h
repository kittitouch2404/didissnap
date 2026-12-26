// romcn2.h — Honda OBD1 กล่อง ROM (P28/P30/P72/P06 ฯลฯ ที่ชิปแล้ว) อ่านค่าทางช่อง CN2 (datalog) ด้วยสายตรง
//  ใช้เมื่อตั้ง ROM_CN2 1 ใน didi_c3_gateway.ino (บอร์ดไม่ต้องมีวงจร K-line / CAN)
//
//  สาย (C3 Super Mini):
//    CN2 ขา 1 GND          -> GND
//    CN2 ขา 4 TX (กล่องส่ง 5V) -> [10k] -> GPIO20 -> [20k] -> GND   (แบ่ง 5V เหลือ 3.3V)
//    CN2 ขา 2 RX (กล่องรับ)  <- GPIO21
//    CN2 ขา 3 +5V ห้ามใช้เลี้ยงบอร์ด (จ่ายกระแสได้น้อย) · ไฟเลี้ยง: IGP (YEL/BLK, ขา B1/A25) -> ฟิวส์ 1A -> buck 5V
//    38400 8N1 · ต้องตัดจัมเปอร์ J12 ในกล่อง (ไม่งั้นทุกไบต์สะท้อนกลับ)
//
//  หาโปรโตคอลเอง: ส่ง 40h แล้วดูคำตอบ  EEh = eCtune/BMTune/HTS (ISR) · 55h = Crome QD2 · 3Fh = Crome QD3 (Gold)
#pragma once
#include <Arduino.h>
#include <Preferences.h>

// ---- Crome Gold (QD3): ตำแหน่งไบต์ในเฟรม (0 = ไบต์แรกหลังหัว 46h,N) · -1 = หาเอง (O2 / VSS) · -2 = ไม่ใช้
//  ค่าเริ่มจากกล่อง P30 ที่ทดสอบ (เฟรม 38 ไบต์): ECT 13 · IAT 14 · แบต 19 · MAP 20 · TPS 21
#ifndef QD3_IX_ECT
#define QD3_IX_ECT  13
#define QD3_IX_IAT  14
#define QD3_IX_BATT 19
#define QD3_IX_MAP  20
#define QD3_IX_TPS  21
#define QD3_IX_VSS  -1
#define QD3_IX_O2   -1
#endif

namespace romcn2 {

enum : uint8_t { NONE = 0, ECTUNE, QD2A, QD2B, QD3 };
static const char* const NAME[5] = {"-", "eCtune/BMTune/HTS", "Crome QD2 (1.2)", "Crome QD2 (1.4)", "Crome QD3 Gold"};

struct Vals { int rpm = -1, spd = -1; float ect = NAN, iat = NAN, map = NAN, tps = NAN, batt = NAN, o2 = NAN, inj = NAN, ign = NAN; };

static HardwareSerial& S = Serial1;
static Preferences* P = nullptr;
static uint8_t proto = NONE;
static bool echo = false;               // ไบต์ที่ส่งสะท้อนกลับ = J12 ยังไม่ตัด / สาย RX-TX ผิด
static uint8_t raw[56]; static int rawN = 0;
static int o2Ix = QD3_IX_O2, vssIx = QD3_IX_VSS;

// ---------------------------------------------------------------- สาย
static int read1(uint32_t tmo) {
  uint32_t t0 = millis();
  while (!S.available()) { if (millis() - t0 > tmo) return -1; vTaskDelay(1); }
  return S.read();
}
static int readN(uint8_t* b, int n, uint32_t tmo) {
  int k = 0; uint32_t t0 = millis();
  while (k < n && millis() - t0 < tmo) { if (S.available()) b[k++] = S.read(); else vTaskDelay(1); }
  return k;
}
static int drain(uint32_t firstMs, uint32_t quietMs, int* first) {   // อ่านทิ้งจนสายเงียบ คืนจำนวนไบต์ + ไบต์แรก
  int n = 0; uint32_t wait = firstMs, t0 = millis();
  if (first) *first = -1;
  for (;;) {
    if (S.available()) { int c = S.read(); if (!n && first) *first = c; n++; t0 = millis(); wait = quietMs; continue; }
    if (millis() - t0 > wait) return n;
    vTaskDelay(1);
  }
}
static int ask1(uint8_t q) {                          // ส่ง 1 ไบต์ คืนคำตอบถ้ามา 1 ไบต์พอดี
  S.write(q); S.flush();
  int first, n = drain(200, 30, &first);
  if (q == 0x40 && n >= 1 && first == q) echo = true;
  return n == 1 ? first : -1;
}
static bool handshake(uint8_t q, uint8_t want, int tries) {
  drain(0, 30, nullptr);
  for (int i = 0; i < tries; i++) if (ask1(q) == want) return true;
  return false;
}
inline void lost() { drain(50, 30, nullptr); }

// ---------------------------------------------------------------- แปลงค่าดิบ (สูตรเดียวกับโปรแกรมจูน)
static float temp(uint8_t r) {                       // เทอร์มิสเตอร์ Honda -> °C
  float t = r / 51.0f;
  float f = 0.1423f * powf(t, 6) - 2.4938f * powf(t, 5) + 17.837f * powf(t, 4) - 68.698f * powf(t, 3) + 154.69f * t * t - 232.75f * t + 284.24f;
  return (f - 32.0f) * 5.0f / 9.0f;
}
static int rpmOf(uint16_t per) { if (per == 0 || per == 0xFFFF) return 0; long r = 1875000L / per; return r < 150 ? 0 : (int)min(r, 12000L); }
static float mapOf(uint8_t r) { return r * 0.716f - 5.0f; }                  // kPa
static float tpsOf(uint8_t r) { return constrain((r - 25.0f) / 2.04f, 0.0f, 100.0f); }
static float battOf(uint8_t r) { return r * 26.0f / 270.0f; }
static float o2Of(uint8_t r) { return r / 51.2f; }                           // V
static float injOf(uint16_t r) { return r * 3.2f / 1000.0f; }                // ms
static float ignOf(uint8_t r) { return r * 0.25f - 6.0f; }                   // องศา

// O2 แคบ -> AFR โดยประมาณ (แม่นช่วง 14.4-15.0 · ช่วงหนา/บางเป็นค่าคร่าว ๆ)
static float nbAfr(float v) {
  static const float V[] = {0.90f, 0.88f, 0.85f, 0.75f, 0.60f, 0.45f, 0.30f, 0.20f, 0.10f, 0.05f};
  static const float A[] = {12.5f, 13.0f, 14.0f, 14.5f, 14.6f, 14.7f, 14.8f, 14.9f, 15.5f, 17.0f};
  if (v >= V[0]) return A[0];
  for (int i = 1; i < 10; i++) if (v >= V[i]) return A[i] + (A[i - 1] - A[i]) * (v - V[i]) / (V[i - 1] - V[i]);
  return A[9];
}

// ---------------------------------------------------------------- QD3: หาไบต์ O2 / ความเร็วเอง
static uint8_t o2Prev[56], o2Max[56]; static uint16_t o2Cross[56], o2Frames = 0;
static void findO2(const uint8_t* b, int n, int rpm) {    // ไบต์ที่แกว่งข้าม 0.45V บ่อยสุด และไม่เกิน ~1.05V
  if (o2Ix != -1 || rpm < 500) return;
  const int skip[] = {0, 1, 2, 3, 4, 5, 6, 7, QD3_IX_ECT, QD3_IX_IAT, QD3_IX_BATT, QD3_IX_MAP, QD3_IX_TPS, vssIx};
  for (int i = 0; i < n && i < 56; i++) {
    if (o2Frames && ((o2Prev[i] > 23) != (b[i] > 23))) o2Cross[i]++;
    o2Prev[i] = b[i]; if (b[i] > o2Max[i]) o2Max[i] = b[i];
  }
  if (++o2Frames < 400) return;
  int best = -1, bc = 6;
  for (int i = 0; i < n && i < 56; i++) {
    bool sk = false; for (int k : skip) if (k == i) sk = true;
    if (!sk && o2Max[i] <= 54 && o2Max[i] >= 30 && o2Cross[i] > bc) { bc = o2Cross[i]; best = i; }
  }
  if (best >= 0) { o2Ix = best; Serial.printf("[rom] QD3 O2 byte = %d\n", best); }
  o2Frames = 0; memset(o2Cross, 0, sizeof(o2Cross)); memset(o2Max, 0, sizeof(o2Max));
}
static const uint8_t VSS_CAND[] = {8, 10, 18, 24, 27, 34, 35, 36, 37};
#define ROM_NVC (sizeof(VSS_CAND))
static uint16_t vsNz[ROM_NVC], vsJump[ROM_NVC], vsFrames = 0; static uint8_t vsPrev[ROM_NVC], vsMax[ROM_NVC];
static void findVss(const uint8_t* b, int n, int rpm) {   // 0 ตอนจอด · ขับแล้วมีค่าและเปลี่ยนทีละน้อย
  if (vssIx != -1 || rpm < 1200) return;
  for (int k = 0; k < (int)ROM_NVC; k++) {
    int i = VSS_CAND[k]; if (i >= n) continue;
    if (b[i]) vsNz[k]++;
    if (vsFrames && abs((int)b[i] - (int)vsPrev[k]) > 4) vsJump[k]++;
    vsPrev[k] = b[i]; if (b[i] > vsMax[k]) vsMax[k] = b[i];
  }
  if (++vsFrames < 200) return;
  int best = -1, bn = 150;
  for (int k = 0; k < (int)ROM_NVC; k++)
    if (vsNz[k] > bn && vsJump[k] < 5 && vsMax[k] >= 5 && vsMax[k] <= 240) { bn = vsNz[k]; best = VSS_CAND[k]; }
  if (best >= 0) { vssIx = best; if (P) P->putChar("romvss", best); Serial.printf("[rom] QD3 VSS byte = %d\n", best); }
  vsFrames = 0; memset(vsNz, 0, sizeof(vsNz)); memset(vsJump, 0, sizeof(vsJump)); memset(vsMax, 0, sizeof(vsMax));
}

// ---------------------------------------------------------------- อ่านเฟรม
static bool readEctune(Vals& v) {                       // 20h -> 51 ไบต์ + ผลรวม
  uint8_t b[52];
  while (S.available()) S.read();
  S.write((uint8_t)0x20); S.flush();
  int n = readN(b, 52, 150);
  uint8_t s = 0; for (int i = 0; i < 51; i++) s += b[i];
  if (n < 52 || s != b[51]) return false;
  memcpy(raw, b, 52); rawN = 52;
  v.ect = temp(b[0]); v.iat = temp(b[1]); v.o2 = o2Of(b[2]); v.map = mapOf(b[4]); v.tps = tpsOf(b[5]);
  v.rpm = rpmOf(b[6] | b[7] << 8); v.spd = b[16]; v.inj = injOf(b[17] | b[18] << 8); v.ign = ignOf(b[19]); v.batt = battOf(b[25]);
  return true;
}
static int q1(uint8_t q) { S.write(q); S.flush(); return read1(60); }
static bool q16(uint8_t q, uint16_t* out) {             // ไบต์ต่ำ แล้ว 08h = ไบต์สูงของจังหวะเดียวกัน
  int lo = q1(q); if (lo < 0) return false;
  int hi = q1(0x08); if (hi < 0) return false;
  *out = lo | hi << 8; return true;
}
static bool readQd2(Vals& v, bool listB) {
  uint16_t per = 0, inj = 0; int k = 0;
  auto g = [&](uint8_t q) { int x = q1(q); if (x >= 0) raw[k++ % 56] = x; return x; };
  if (listB) {                                           // Crome 1.4
    if (!q16(0x10, &per)) return false;
    int mp = g(0x14), tp = g(0x15); bool okInj = q16(0x17, &inj);
    int ig = g(0x19), ia = g(0x1B), vs = g(0x1C), ec = g(0x1D), bt = g(0x1F), o2 = g(0x20);
    if (mp < 0 || tp < 0 || !okInj || ig < 0 || ia < 0 || vs < 0 || ec < 0 || bt < 0 || o2 < 0) return false;
    v.rpm = rpmOf(per); v.map = mapOf(mp); v.tps = tpsOf(tp); v.inj = injOf(inj); v.ign = ignOf(ig);
    v.iat = temp(ia); v.spd = vs; v.ect = temp(ec); v.batt = battOf(bt); v.o2 = o2Of(o2);
  } else {                                               // Crome 1.2
    int ec = g(0x10), ia = g(0x11), o2 = g(0x12), mp = g(0x14), tp = g(0x15);
    if (!q16(0x16, &per)) return false;
    int vs = g(0x20), ig = g(0x23);
    if (ec < 0 || ia < 0 || o2 < 0 || mp < 0 || tp < 0 || vs < 0 || ig < 0) return false;
    v.ect = temp(ec); v.iat = temp(ia); v.o2 = o2Of(o2); v.map = mapOf(mp); v.tps = tpsOf(tp);
    v.rpm = rpmOf(per); v.spd = vs; v.ign = ignOf(ig);
  }
  rawN = min(k, 56);
  return true;
}
static bool readQd3(Vals& v) {                          // 46h -> 46h, N, ค่า..., ผลรวม
  uint8_t h[2], b[256];
  while (S.available()) S.read();
  S.write((uint8_t)0x46); S.flush();
  if (readN(h, 2, 100) < 2 || h[0] != 0x46 || h[1] < 9) return false;
  int n = h[1];
  if (readN(b, n + 1, 150) < n + 1) return false;
  uint8_t s = h[0] + h[1]; for (int i = 0; i < n; i++) s += b[i];
  if (s != b[n]) return false;
  memcpy(raw, b, min(n, 56)); rawN = min(n, 56);
  v.rpm = rpmOf(b[0] | b[1] << 8); v.inj = injOf(b[5] | b[6] << 8); v.ign = ignOf(b[7]);
  auto at = [&](int i) { return (i >= 0 && i < n) ? (int)b[i] : -1; };
  int x;
  if ((x = at(QD3_IX_ECT)) >= 0) v.ect = temp(x);
  if ((x = at(QD3_IX_IAT)) >= 0) v.iat = temp(x);
  if ((x = at(QD3_IX_MAP)) >= 0) v.map = mapOf(x);
  if ((x = at(QD3_IX_TPS)) >= 0) v.tps = tpsOf(x);
  if ((x = at(QD3_IX_BATT)) >= 0) v.batt = battOf(x);
  findVss(b, n, v.rpm);
  if ((x = at(vssIx)) >= 0) v.spd = x; else if (vssIx == -1) v.spd = 0;
  findO2(b, n, v.rpm);
  if ((x = at(o2Ix)) >= 0) v.o2 = o2Of(x);
  return true;
}
static int score(const Vals& v) {                       // ค่าสมเหตุสมผลแค่ไหน (เลือกรายการ QD2)
  int s = 0;
  auto in = [](float x, float a, float b) { return !isnan(x) && x >= a && x <= b; };
  if (in(v.ect, -30, 125)) s++;
  if (in(v.iat, -30, 80)) s++;
  if (in(v.map, 12, 115)) s++;
  if (in(v.tps, 0, 100)) s++;
  if (in(v.batt, 10.5f, 16.0f)) s += 3;
  if (v.rpm >= 0 && v.rpm <= 9500) s++;
  if (v.spd >= 0 && v.spd <= 250) s++;
  return s;
}

// ---------------------------------------------------------------- หาโปรโตคอล / ต่อ
static uint8_t detect() {
  echo = false;
  drain(0, 50, nullptr);
  for (int i = 0; i < 7; i++) {
    int r = ask1(0x40);
    if (r == 0xEE) return handshake(0x10, 0xCD, 2) ? ECTUNE : NONE;
    if (r == 0x3F) return handshake(0xAB, 0xBC, 2) ? QD3 : NONE;
    if (r == 0x55) {
      if (!handshake(0xAB, 0xCD, 2)) return NONE;
      int sa = 0, sb = 0;
      for (int k = 0; k < 3; k++) {
        Vals a, b;
        if (readQd2(a, false)) sa += score(a); else handshake(0xAB, 0xCD, 5);
        if (readQd2(b, true)) sb += score(b); else handshake(0xAB, 0xCD, 5);
      }
      Serial.printf("[rom] QD2 score 1.2=%d 1.4=%d\n", sa, sb);
      return sb >= sa ? QD2B : QD2A;
    }
    if (echo) return NONE;
  }
  if (handshake(0x10, 0xCD, 3)) { Vals v; if (readEctune(v)) return ECTUNE; }
  if (handshake(0xAB, 0xBC, 3)) return QD3;
  if (handshake(0xAB, 0xCD, 3)) return QD2B;
  return NONE;
}
static bool reconnect() {                               // ทักทายตามโปรโตคอลเดิม (กลับมาตรงจังหวะ)
  if (proto == ECTUNE) return handshake(0x10, 0xCD, 7);
  if (proto == QD3) return handshake(0xAB, 0xBC, 2);
  if (proto == QD2A || proto == QD2B) return handshake(0xAB, 0xCD, 5);
  return false;
}
// ต่อกล่อง: ลองแบบที่จำไว้ก่อน ไม่ได้ค่อยหาใหม่ · คืน true = ต่อได้
static bool link() {
  if (proto && reconnect()) return true;
  uint8_t p = detect();
  if (!p) return false;
  if (p != proto) { proto = p; if (P) P->putUChar("romp", p); }
  return true;
}
static bool read(Vals& v) {
  return proto == ECTUNE ? readEctune(v) : proto == QD3 ? readQd3(v) : (proto == QD2A || proto == QD2B) ? readQd2(v, proto == QD2B) : false;
}
// ลืมกล่องนี้ (RESCAN จากแอป): หาโปรโตคอล + ไบต์ความเร็ว/O2 ใหม่
static void forget() {
  proto = NONE; o2Ix = QD3_IX_O2; vssIx = QD3_IX_VSS;
  if (P) { P->putUChar("romp", NONE); P->putChar("romvss", -1); }
}
static void begin(int rx, int tx, Preferences* prefs) {
  P = prefs;
  S.setRxBufferSize(512);
  S.begin(38400, SERIAL_8N1, rx, tx);
  proto = P ? P->getUChar("romp", NONE) : NONE;
  if (proto > QD3) proto = NONE;
  if (QD3_IX_VSS == -1 && P) vssIx = P->getChar("romvss", -1);
}

}  // namespace romcn2
