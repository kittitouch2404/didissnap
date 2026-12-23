// menu.h — เมนูบนจอ ใช้ปุ่ม 2 ปุ่ม (เหมือนในพรีวิว)
//  หน้าปกติ: ปุ่ม1 สั้น = หน้าถัดไป · ปุ่ม2 สั้น = หน้าก่อน · ปุ่ม1 ค้าง = เปิดเมนู · ปุ่ม2 ค้าง = ARM/STOP (หน้า Record)
//  หน้าแรกเมนู (ช่องไอคอน 6 หมวด): ปุ่ม1 = ช่องถัดไป · ปุ่ม2 = ช่องก่อน · ปุ่ม2 ค้าง = เข้าหมวด · ปุ่ม1 ค้าง = ออก
//  ในหมวด : ปุ่ม1 = ลง · ปุ่ม2 = ขึ้น · ปุ่ม2 ค้าง = เลือก/แก้ค่า · ปุ่ม1 ค้าง = กลับหน้าช่องไอคอน
//  แก้ค่า : ปุ่ม1 = เพิ่ม · ปุ่ม2 = ลด · ปุ่ม2 ค้าง = ตกลง
#pragma once
#include "gfx.h"
#include "pages.h"
#include "DidissnapConfig.h"

namespace menu {
using namespace gfx;

struct Item { const char* label; const char* key; int mn, mx, st; const char* desc; };
// ---- หมวดต่าง ๆ (หน้าแรกของเมนูเป็นช่องไอคอน 2x3) ----
static const Item L_DISP[] = {
    {"BRIGHTNESS", "bri", 10, 100, 10, "Screen brightness"},
    {"AUTO BRIGHT", "briAuto", 0, 1, 1, "Brightness follows the light sensor"},
    {"FLIP 180", "flip", 0, 1, 1, "Turn the picture upside down"},
#if !DIDI_7B && !VW_BIG
    {"COLOR BOOST", "gam", 0, 4, 1, "Deeper colors when the screen looks faded straight on"},
#endif
    {"GAUGE FX", "anim", 0, 1, 1, "Needle sweep, spring, peak hold, shift lights"},
    {"NEEDLE", "needle", 0, 5, 1, "Needle style (pages 5 and 8)"},
    {"REFRESH", "lcdMode", 0, 3, 1, "Screen refresh rate (board restarts)"},
    {"PERF INFO", "perf", 0, 1, 1, "Show fps / timing text at the bottom"},
    {"BACK", nullptr, 0, 0, 0, "Back to the menu"},
};
static const Item L_PAGES[] = {
    {"PAGE", "page", 0, pages::N - 1, 1, "Page shown now (also after restart)"},
    {"SHOW PAGES", nullptr, 0, 0, 0, "Turn pages on/off (off = buttons skip it)"},
    {"AUTO CYCLE", "autoCycle", 0, 120, 5, "Change page by itself every N seconds"},
    {"P16 SPEED", "p13spd", 0, 1, 1, "Page 16: show speed at the top right"},
    {"P16 SLOT 1", "p13a", 0, 0, 1, "Page 16 bottom row - value 1"},
    {"P16 SLOT 2", "p13b", 0, 0, 1, "Page 16 bottom row - value 2"},
    {"P16 SLOT 3", "p13c", 0, 0, 1, "Page 16 bottom row - value 3"},
    {"P16 SLOT 4", "p13d", 0, 0, 1, "Page 16 bottom row - value 4"},
    {"P17 STYLE", "lay14", 0, 1, 1, "Page 17: old top bar / same layout as page 16"},
    {"P18 STYLE", "lay15", 0, 1, 1, "Page 18: old top bar / same layout as page 16"},
    {"P19 STYLE", "lay16", 0, 1, 1, "Page 19: old top bar / same layout as page 16"},
    {"P18 GIF BOX", "an15", 0, 1, 1, "Page 18: full-screen photo / GIF box like page 20"},
    {"P19 GIF BOX", "an16", 0, 1, 1, "Page 19: pictures by rpm / GIF box like page 20"},
    {"BACK", nullptr, 0, 0, 0, "Back to the menu"},
};
static const Item L_OBD[] = {
    {"OBD SOURCE", "obdBle", 0, 3, 1, "OFF / ELM327 BLE adapter / Superlink (BLE) / Superlink demo (restarts)"},
    {"ECU TYPE", "ecuType", 0, 7, 1, "Car OBD or aftermarket ECU CAN stream (Link / MaxxECU / FuelTech...)"},
    {"READ DTC", nullptr, 0, 0, 0, "Read stored fault codes from the car"},
    {"CLEAR DTC", nullptr, 0, 0, 0, "Erase fault codes (engine OFF, key ON)"},
    {"FORGET ADAPTER", nullptr, 0, 0, 0, "Forget the saved adapter and search again"},
    {"PAIR NEW SCREEN", nullptr, 0, 0, 0, "Superlink lets a new screen / phone pair for 3 min"},
    {"FORGET SUPERLINK", nullptr, 0, 0, 0, "Unpair, then pair with the Superlink in pairing mode"},
    {"BACK", nullptr, 0, 0, 0, "Back to the menu"},
};
static const Item L_CAR[] = {
    {"REDLINE", "maxRpm", 2000, 12000, 250, "Shift light / red zone starts here"},
    {"TEMP ALERT", "tempAlert", 70, 130, 1, "Coolant warning temperature"},
    {"GEARS", "gearCount", 3, 6, 1, "Number of gears for the gear display"},
    {"CALIBRATE", nullptr, 0, 0, 0, "Fix values that read wrong (gain / offset / TPS)"},
    {"BACK", nullptr, 0, 0, 0, "Back to the menu"},
};
static const Item L_RESET[] = {
    {"PEAK RESET", nullptr, 0, 0, 0, "Clear max RPM / speed / temperatures"},
    {"TRIP RESET", nullptr, 0, 0, 0, "Set the trip distance back to 0"},
    {"BACK", nullptr, 0, 0, 0, "Back to the menu"},
};
static const Item L_ADV[] = {
    {"DRAW CORES", "cores", 1, 2, 1, "Draw the screen with 1 or 2 CPU cores"},
    {"COPY SPEED", "copySpd", 10, 80, 10, "PSRAM copy speed limit (screen stability)"},
    {"LCD BOUNCE", "bounce", 0, 1, 1, "LCD bounce buffers (board restarts)"},
    {"BAND SKIP", "bandSkip", 0, 1, 1, "Skip unchanged screen bands (test)"},
    {"GIF TEST", "gifTest", 0, 4, 1, "GIF decoder test modes"},
    {"BACK", nullptr, 0, 0, 0, "Back to the menu"},
};
// ปรับค่าให้ตรง (หมวดย่อยของ CAR)
static const Item L_CAL[] = {
    {"SPEED GAIN", "spdG", 80, 130, 1, "Speed x %  (OBD often reads 3-8% low)"},
    {"RPM GAIN", "rpmG", 80, 120, 1, "RPM x %"},
    {"AFR GAIN", "afrG", 80, 120, 1, "AFR x %  (E20: about 97%)"},
    {"COOLANT +/-", "ectO", -15, 15, 1, "Add / remove degrees"},
    {"IAT +/-", "iatO", -15, 15, 1, "Add / remove degrees"},
    {"BATTERY +/-", "vOfs", -20, 20, 1, "Add / remove volts (0.1 V steps)"},
    {"TPS 0% AT", "tps0", 0, 60, 1, "Raw TPS that means 0% (pedal up)"},
    {"TPS 100% AT", "tps1", 30, 100, 1, "Raw TPS that means 100% (pedal down)"},
    {"SET TPS 0% NOW", nullptr, 0, 0, 0, "Pedal up, key ON, then hold BTN2"},
    {"SET TPS 100% NOW", nullptr, 0, 0, 0, "Engine OFF, key ON, pedal down, hold BTN2"},
    {"RESET CALIBRATE", nullptr, 0, 0, 0, "Put every value back to normal (hold twice)"},
    {"BACK", nullptr, 0, 0, 0, "Back to CAR"},
};
// เปิด/ปิดแต่ละหน้า (หมวดย่อยของ PAGES — ไม่อยู่ในช่องไอคอน)
#define PGI(n) {"", "pg" #n, 0, 1, 1, "ON = page in use   OFF = skipped by buttons / auto cycle"}
static const Item L_PGON[] = {PGI(0), PGI(1), PGI(2), PGI(3), PGI(4), PGI(5), PGI(6), PGI(7),
                              PGI(8), PGI(9), PGI(10), PGI(11), PGI(12), PGI(13), PGI(14), PGI(15), PGI(16),
                              PGI(17), PGI(18), PGI(19), PGI(20),
                              {"BACK", nullptr, 0, 0, 0, "Back to PAGES"}};
enum { IC_SUN, IC_PAGES, IC_BT, IC_CAR, IC_RESET, IC_GEAR };
struct Cat { const char* name; const Item* it; int n; int icon; };
#define MCAT(nm, arr, ic) {nm, arr, (int)(sizeof(arr) / sizeof(arr[0])), ic}
static const Cat CATS[] = {MCAT("DISPLAY", L_DISP, IC_SUN), MCAT("PAGES", L_PAGES, IC_PAGES), MCAT("OBD", L_OBD, IC_BT),
                           MCAT("CAR", L_CAR, IC_CAR), MCAT("RESET", L_RESET, IC_RESET), MCAT("ADVANCED", L_ADV, IC_GEAR),
                           MCAT("SHOW PAGES", L_PGON, IC_PAGES), MCAT("CALIBRATE", L_CAL, IC_CAR)};
static const int NC = 6;      // ช่องไอคอน 6 ช่องแรก (ช่องที่ 7 = หมวดย่อย SHOW PAGES)
static const int CAT_PGON = 6, CAT_PAGES = 1, CAT_CAL = 7, CAT_CAR = 3;
static uint32_t calArm = 0;
static const int N = NC;
static int cat = -1;          // -1 = หน้าช่องไอคอน, 0.. = อยู่ในหมวด
static int gsel = 0;          // ช่องที่เลือกในหน้าช่องไอคอน
static bool open = false, edit = false;
static int sel = 0;
// หมวดย่อย → ย้อนกลับไปหมวดแม่ (ชี้ที่รายการที่เข้ามา)
inline void goBack() {
  if (cat == CAT_PGON) { cat = CAT_PAGES; sel = 1; }
  else if (cat == CAT_CAL) { cat = CAT_CAR; sel = 3; }
  else cat = -1;
}
static void (*onPeaks)() = nullptr;
static void (*onTrip)() = nullptr;
static void (*onHold2)() = nullptr;
#if DIDI_TOUCH
static const bool touchUI = true;          // จอสัมผัส: แตะ/ปัดแบบ CYD (touchui.h)
#define AGAIN_T "TAP AGAIN TO "
#else
static const bool touchUI = false;
#define AGAIN_T "HOLD AGAIN TO "
#endif
// อัตรารีเฟรชจอ: 0 = 44 Hz · 1 = 30 Hz · 2 = 60 Hz ล็อก 30 fps · 3 = 60 Hz
static int lcdMode = 0;
static const char* const LCD_MODE_NAME[] = {"44 Hz", "30 Hz (30 fps)", "60 Hz lock 30 fps", "60 Hz"};
static void (*onLcdMode)(int) = nullptr;
static int bounceMode = 1;                 // 1 = จอใช้ bounce buffer (ค่าเริ่มต้น — ทดสอบแล้วหายวูบ) มีผลหลังรีสตาร์ท
static void (*onBounce)(int) = nullptr;
static void (*onGamma)(int) = nullptr;
static void (*onEcu)(int) = nullptr;       // บันทึก ECU TYPE     // บันทึกระดับ COLOR BOOST
// ทดสอบความเร็ว: วาดกี่คอร์ / อ่านตัวอักษรจาก PSRAM หรือแฟลช
static int drawCores = 1, fontMem = 0, perfInfo = 0;
static int coresReal = 1;                        // วาดได้จริงกี่คอร์ (2 ไม่ได้ถ้า RAM ภายในไม่พอตอนเปิดเครื่อง)   // perfInfo = ตัวเลข fps มุมล่างซ้าย
static void (*onPerfOpt)() = nullptr;
// DTC บนจอ (ไม่บล็อกการวาด): เริ่ม 1 = อ่าน / 2 = ลบ · สถานะ 0 ว่าง, 1 กำลังทำ, 2 สำเร็จ, 3 ไม่สำเร็จ (buf = ข้อความผล)
static bool (*dtcStart)(int) = nullptr;
static int (*dtcPoll)(char*, size_t) = nullptr;
static bool obdLive = false;                    // ได้ค่าจากรถอยู่ (ตั้งจาก main ทุกเฟรม)
static uint32_t c3Arm = 0;
static uint32_t clearArm = 0;                   // กด CLEAR DTC ครั้งแรก = เตรียม, ครั้งที่สองใน 3 วิ = ลบจริง
static int obdMode = 1;                        // 1 = ต่อตัวอ่าน OBD แบบ BLE (มีผลหลังรีสตาร์ท)
static void (*onObd)(int) = nullptr;
static void (*onObdForget)() = nullptr;
static void (*onC3Pair)() = nullptr;
static void (*onC3Forget)() = nullptr;
static const char* (*obdStatus)() = nullptr;   // ปุ่ม 2 ค้างตอนอยู่หน้าปกติ (หน้า Record = ARM/STOP)

static char toastMsg[32] = "";
static uint32_t toastUntil = 0;
inline void toast(const char* m) { strlcpy(toastMsg, m, sizeof(toastMsg)); toastUntil = millis() + 1400; }

inline int value(const char* k) {
  const auto& c = didicfg::cfg;
  if (!strcmp(k, "page")) return c.page;
  if (!strcmp(k, "bri")) return c.bri;
  if (!strcmp(k, "briAuto")) return c.briAuto;
  if (!strcmp(k, "maxRpm")) return c.maxRpm;
  if (!strcmp(k, "tempAlert")) return c.tempAlert;
  if (!strcmp(k, "autoCycle")) return c.autoCycle;
  if (!strcmp(k, "flip")) return c.flip;
  if (!strcmp(k, "gearCount")) return c.gearCount;
  if (!strcmp(k, "p13a")) return c.p13a;
  if (!strcmp(k, "p13spd")) return c.p13spd;
  if (!strcmp(k, "anim")) return c.anim;
  if (!strcmp(k, "needle")) return c.needle;
  if (!strncmp(k, "lay1", 4)) return (c.picLay >> (k[4] - '4')) & 1;
  if (!strncmp(k, "pg", 2) && isdigit((unsigned char)k[2])) return (c.pgMask >> atoi(k + 2)) & 1;
  if (!strcmp(k, "p13b")) return c.p13b;
  if (!strcmp(k, "p13c")) return c.p13c;
  if (!strcmp(k, "p13d")) return c.p13d;
  for (int i = 0; i < didicfg::N_CALS; i++) if (!strcmp(k, didicfg::CALS[i].k)) return c.*(didicfg::CALS[i].f);
  if (!strcmp(k, "lcdMode")) return lcdMode;
  if (!strcmp(k, "cores")) return drawCores;
  if (!strcmp(k, "fontMem")) return fontMem;
  if (!strcmp(k, "perf")) return perfInfo;
  if (!strcmp(k, "gifTest")) return bg::gifTest;
  if (!strcmp(k, "copySpd")) return (int)lcd::copyMBps;
  if (!strcmp(k, "bounce")) return bounceMode;
  if (!strcmp(k, "gam")) return lcd::gamLvl;
  if (!strcmp(k, "an15")) return pages::aTh[3];
  if (!strcmp(k, "an16")) return pages::aTh[4];
  if (!strcmp(k, "bandSkip")) return lcd::bandSkip ? 1 : 0;
  if (!strcmp(k, "obdBle")) return obdMode;
  if (!strcmp(k, "ecuType")) return didinow::gwEcu;
  return 0;
}
inline void fmt(const Item& it, char* b, size_t n) {
  if (!it.key) { snprintf(b, n, !strcmp(it.label, "BACK") ? "<" : ">"); return; }
  int v = value(it.key);
  if (!strcmp(it.key, "page")) snprintf(b, n, "%d %s", v + 1, pages::NAMES[v]);
  else if (!strcmp(it.key, "bri")) snprintf(b, n, "%d%%", v);
  else if (!strcmp(it.key, "maxRpm")) snprintf(b, n, "%d rpm", v);
  else if (!strcmp(it.key, "tempAlert")) snprintf(b, n, "%d C", v);
  else if (!strcmp(it.key, "autoCycle")) { if (v) snprintf(b, n, "%d s", v); else snprintf(b, n, "OFF"); }
  else if (!strcmp(it.key, "p13spd") || (!strncmp(it.key, "pg", 2) && isdigit((unsigned char)it.key[2]))) snprintf(b, n, v ? "ON" : "OFF");
  else if (!strncmp(it.key, "p13", 3)) snprintf(b, n, "%s", didicfg::SLOT_NAMES[v % didicfg::N_SLOTS]);
  else if (!strcmp(it.key, "spdG") || !strcmp(it.key, "rpmG") || !strcmp(it.key, "afrG")) snprintf(b, n, "%d %%", v);
  else if (!strcmp(it.key, "ectO") || !strcmp(it.key, "iatO")) snprintf(b, n, "%+d C", v);
  else if (!strcmp(it.key, "vOfs")) snprintf(b, n, "%+.1f V", v / 10.f);
  else if (!strcmp(it.key, "tps0") || !strcmp(it.key, "tps1")) snprintf(b, n, "raw %d %%", v);
  else if (!strncmp(it.key, "lay1", 4)) snprintf(b, n, "%s", v ? "LIKE P16" : "TOP BAR");
  else if (!strcmp(it.key, "needle")) snprintf(b, n, "%s", pages::NEEDLE_NAMES[v % pages::N_NEEDLE]);
  else if (!strcmp(it.key, "ecuType")) snprintf(b, n, "%s", didinow::GW_ECU_NAME[v & 7]);
  else if (!strcmp(it.key, "obdBle")) { static const char* const OS[] = {"OFF", "ELM BLE", "SUPERLINK", "SL DEMO"}; snprintf(b, n, "%s", OS[v & 3]); }
  else if (!strcmp(it.key, "copySpd")) snprintf(b, n, "%d MB/s", v);
  else if (!strcmp(it.key, "an15") || !strcmp(it.key, "an16")) snprintf(b, n, "%s", v ? "GIF BOX" : "FULL SCREEN");
  else if (!strcmp(it.key, "gam")) { if (v) snprintf(b, n, "%d", v); else snprintf(b, n, "OFF"); }
  else if (!strcmp(it.key, "gifTest")) { static const char* const GT[] = {"NORMAL", "DECODE ONLY", "NO DECODE", "DECODE NO WRITE", "CPU LOAD ONLY"}; snprintf(b, n, "%s", GT[v % 5]); }
  else if (!strcmp(it.key, "fontMem")) snprintf(b, n, v ? "FLASH" : "PSRAM");
  else if (!strcmp(it.key, "lcdMode")) snprintf(b, n, "%s", LCD_MODE_NAME[v & 3]);
  else if (!strcmp(it.key, "briAuto") || !strcmp(it.key, "flip") || !strcmp(it.key, "perf") || !strcmp(it.key, "bounce") || !strcmp(it.key, "bandSkip") || !strcmp(it.key, "p13spd") || !strcmp(it.key, "anim")) snprintf(b, n, v ? "ON" : "OFF");
  else if (!strcmp(it.key, "cores") && v == 2 && coresReal < 2) snprintf(b, n, "2 (NO RAM: 1)");
  else snprintf(b, n, "%d", v);
}
inline void set(const char* k, int v) {
  if (!strcmp(k, "lcdMode")) { lcdMode = v & 3; if (onLcdMode) onLcdMode(lcdMode); return; }
  if (!strcmp(k, "cores")) { drawCores = v; if (onPerfOpt) onPerfOpt(); return; }
  if (!strcmp(k, "fontMem")) { fontMem = v; if (onPerfOpt) onPerfOpt(); return; }
  if (!strcmp(k, "gifTest")) { bg::gifTest = v; return; }
  if (!strcmp(k, "bandSkip")) { lcd::bandSkip = v != 0; return; }
  if (!strcmp(k, "obdBle")) { obdMode = v & 3; if (onObd) onObd(obdMode); return; }
  if (!strcmp(k, "ecuType")) { didinow::gwEcu = v & 7; didinow::gwModeT = 0; if (onEcu) onEcu(v & 7); return; }
  if (!strcmp(k, "bounce")) { bounceMode = v; if (onBounce) onBounce(v); return; }
  if (!strcmp(k, "an15") || !strcmp(k, "an16")) { pages::aTh[k[3] == '5' ? 3 : 4] = v ? 1 : 0; if (pages::onAnimeSave) pages::onAnimeSave(); return; }
  if (!strcmp(k, "gam")) { lcd::setGamma(v); if (onGamma) onGamma(lcd::gamLvl); return; }
  if (!strcmp(k, "copySpd")) { lcd::copyMBps = v; if (onPerfOpt) onPerfOpt(); return; }
  if (!strcmp(k, "perf")) { perfInfo = v; if (onPerfOpt) onPerfOpt(); return; }
  if (!strncmp(k, "pg", 2) && isdigit((unsigned char)k[2])) {        // เปิด/ปิดหน้า (ต้องเหลืออย่างน้อย 1 หน้า)
    int bit = 1 << atoi(k + 2), m = v ? (didicfg::cfg.pgMask | bit) : (didicfg::cfg.pgMask & ~bit);
    if (!m) { toast("KEEP 1 PAGE ON"); return; }
    int old = didicfg::cfg.page;
    didicfg::setKV(String("pgMask"), (float)m);
    didicfg::changed(old);
    return;
  }
  int old = didicfg::cfg.page;
  didicfg::setKV(String(k), (float)v);
  didicfg::changed(old);
}

// ---- ไอคอนเส้นหนา (วาดด้วยกราฟิก ไม่ใช้รูป) ----
inline void drawIcon(int k, float cx, float cy, uint16_t c, uint16_t bg) {
  switch (k) {
    case IC_SUN:
      circle(cx, cy, 10, bg, c, 3);
      for (int a = 0; a < 8; a++) { float t = a * (float)M_PI / 4; line(cx + 15 * cosf(t), cy + 15 * sinf(t), cx + 20 * cosf(t), cy + 20 * sinf(t), c, 3); }
      break;
    case IC_PAGES:
      rrect(cx - 8, cy - 22, 26, 22, 3, bg, c, 3);
      rrect(cx - 16, cy - 14, 26, 22, 3, bg, c, 3);
      break;
    case IC_BT: {
      const float x[] = {-8, 8, 0, 0, 8, -8}, y[] = {-8, 8, 16, -16, -8, 8};
      for (int i = 0; i < 5; i++) line(cx + x[i], cy + y[i], cx + x[i + 1], cy + y[i + 1], c, 3);
      break;
    }
    case IC_CAR:
      rrect(cx - 20, cy - 4, 40, 12, 4, bg, c, 3);
      line(cx - 12, cy - 4, cx - 6, cy - 13, c, 3); line(cx - 6, cy - 13, cx + 8, cy - 13, c, 3); line(cx + 8, cy - 13, cx + 14, cy - 4, c, 3);
      circle(cx - 11, cy + 10, 5, c); circle(cx + 11, cy + 10, 5, c);
      break;
    case IC_RESET: {
      arc(cx, cy, 15, 0.7f, 5.8f, c, 3);
      const float px[] = {cx + 16, cx + 16, cx + 6}, py[] = {cy - 15, cy - 2, cy - 6};
      poly(px, py, 3, c);
      break;
    }
    case IC_GEAR:
      for (int a = 0; a < 8; a++) { float t = a * (float)M_PI / 4; line(cx + 10 * cosf(t), cy + 10 * sinf(t), cx + 18 * cosf(t), cy + 18 * sinf(t), c, 6); }
      circle(cx, cy, 12, bg, c, 4);
      break;
  }
}
// สรุปค่าของหมวด (บรรทัดเล็กใต้ชื่อในช่อง)
inline void catSummary(int k, char* b, size_t n) {
  const auto& c = didicfg::cfg;
  switch (k) {
    case 0: snprintf(b, n, "%d%%  %s", c.bri, lcdMode == 1 ? "30 Hz" : (lcdMode >= 2 ? "60 Hz" : "44 Hz")); break;
    case 1: snprintf(b, n, "page %d  (%d on)", c.page + 1, __builtin_popcount(c.pgMask & ((1 << pages::N) - 1))); break;
    case 2: snprintf(b, n, "%s", obdMode ? (obdStatus ? obdStatus() : "on") : "off"); break;
    case 3: snprintf(b, n, "redline %d", c.maxRpm); break;
    case 4: snprintf(b, n, "peak / trip"); break;
    default: snprintf(b, n, "tuning"); break;
  }
}
inline bool isSlider(const char* k) {
  return k && (!strcmp(k, "bri") || !strcmp(k, "maxRpm") || !strcmp(k, "tempAlert") || !strcmp(k, "autoCycle") || !strcmp(k, "copySpd"));
}
inline void header(const char* t) {
  fill(0, 0, W, 28, rgb(0x1A1512));
  text(t, 12, 20, 16, pages::ORG, LEFT, 900);
  text("WiFi Didissnap  192.168.4.1", 468, 19, 11, rgb(0x999999), RIGHT, 600);
}
inline void footer(const char* t) {
  fill(0, H - 22, W, 22, rgb(0x1A1512));
  text(t, W / 2, H - 7, 11, rgb(0xBBBBBB), CENTER, 600);
}

inline void drawGrid() {
  using pages::ORG;
  header("MENU");
  for (int i = 0; i < NC; i++) {
    int x = 8 + (i % 3) * 156, y = 36 + (i / 3) * 106;
    bool s = i == gsel;
    uint16_t bg = s ? rgb(0x2A1E12) : rgb(0x18181A);
    rrect(x, y, 150, 98, 10, bg, s ? ORG : rgb(0x37373C), s ? 2.5f : 1);
    drawIcon(CATS[i].icon, x + 75, y + 34, s ? ORG : rgb(0xC8C8C8), bg);
    text(CATS[i].name, x + 75, y + 74, 16, s ? rgb(0xFFB37A) : rgb(0xF0F0F0), CENTER, 800);
    char v[32];
    catSummary(i, v, sizeof(v));
    text(v, x + 75, y + 90, 11, rgb(0x969696), CENTER, 600);
  }
  footer(touchUI ? "TAP = OPEN     TAP TITLE / SWIPE RIGHT = CLOSE" : "BTN1 = NEXT   BTN2 = PREV   HOLD BTN2 = OPEN   HOLD BTN1 = EXIT");
}

// กล่องสถานะด้านบนของหมวด OBD (+ ผล DTC)
inline void obdBox() {
  static char dtc[64] = "";
  int st = dtcPoll ? dtcPoll(dtc, sizeof(dtc)) : 0;
  const char* d = obdStatus ? obdStatus() : "";
  uint16_t c, fc;
  const char* big;
  if (!obdMode) { c = rgb(0x555555); fc = rgb(0x161616); big = "OBD OFF"; }
  else if (obdLive) { c = rgb(0x3CC86E); fc = rgb(0x10201A); big = "CONNECTED"; }
  else { c = rgb(0xFFC83C); fc = rgb(0x221C0C); big = "SEARCHING"; }
  rrect(8, 34, 464, 76, 10, fc, c, 2);
  drawIcon(IC_BT, 42, 72, c, fc);
  if (st == 1) { text("WORKING...", 80, 64, 20, rgb(0xFFC83C), LEFT, 900); text("talking to the car", 80, 92, 13, rgb(0xB4C8B4), LEFT, 600); }
  else if (st >= 2) {
    text(st == 2 ? "DTC" : "DTC FAILED", 80, 64, 20, st == 2 ? rgb(0xFFC83C) : rgb(0xFF5050), LEFT, 900);
    text(dtc, 80, 92, 13, rgb(0xF0F0F0), LEFT, 700);
  } else { text(big, 80, 64, 20, c, LEFT, 900); text(d, 80, 92, 13, rgb(0xB4C8B4), LEFT, 600); }
}

inline void drawList() {
  using pages::ORG;
  const Cat& C = CATS[cat];
  char t[32];
  snprintf(t, sizeof(t), cat == CAT_PGON ? "MENU > PAGES > %s" : cat == CAT_CAL ? "MENU > CAR > %s" : "MENU > %s", C.name);
  header(t);
  bool ob = C.it == L_OBD;
  if (ob) obdBox();
  const int y0 = ob ? 116 : 33, rh = ob ? 33 : 36, rows = ob ? 4 : 6;
  int top = max(0, min(sel - (rows - 1) / 2, C.n - rows));
  bool bl = (nowMs() / 250) % 2 == 0;
  for (int r = 0; r < rows; r++) {
    int j = top + r;
    if (j >= C.n) break;
    const Item& it = C.it[j];
    int y = y0 + r * rh;
    bool s = j == sel;
    if (s) rrect(6, y, 468, rh - 3, 5, edit ? rgb(0x5A2E00) : rgb(0x2A2320), edit ? ORG : rgb(0x8A4A10), 2);
    int cy = y + (rh - 3) / 2 + 6;
    char lb[32];
    const char* lab = it.label;
    if (it.key && !strncmp(it.key, "pg", 2) && isdigit((unsigned char)it.key[2])) { int pn = atoi(it.key + 2); snprintf(lb, sizeof(lb), "%d  %s", pn + 1, pages::NAMES[pn]); lab = lb; }
    text(lab, 18, cy, 16, s ? rgb(0xFFB37A) : rgb(0xF0F0F0), LEFT, 800);
    char v[40];
    fmt(it, v, sizeof(v));
    uint16_t vc = s && edit ? (bl ? 0xFFFF : ORG) : rgb(0xAAAAAA);
    if (isSlider(it.key)) {
      float f = (float)(value(it.key) - it.mn) / (it.mx - it.mn);
      int sx = 250, sw = 140, sy = y + (rh - 3) / 2 - 4;
      rrect(sx, sy, sw, 9, 4.5f, rgb(0x2D2D2D));
      rrect(sx, sy, fmaxf(9, sw * fminf(1, fmaxf(0, f))), 9, 4.5f, ORG);
      text(v, 464, cy, 14, vc, RIGHT, 700);
    } else text(v, 464, cy, 14, vc, RIGHT, 600);
  }
  static char live[64];
  const char* ft = edit ? "BTN1 = +     BTN2 = -     HOLD BTN2 = OK" : C.it[sel].desc;
  if (cat == CAT_CAL && C.it[sel].key) {            // ปรับค่า: โชว์ค่าดิบจากรถ → ค่าที่โชว์ ให้เทียบกับมาตรวัดจริง
    const char* k = C.it[sel].key;
    if (k[0] == 't') snprintf(live, sizeof(live), "%s   now raw %.0f%% = %.0f%%", edit ? "BTN1 + / BTN2 -" : "TPS", didicfg::rawTps ? didicfg::rawTps() : RAW.tps, D.tps);
    else if (k[0] == 's') snprintf(live, sizeof(live), "%s   car %.0f -> %.0f km/h", edit ? "BTN1 + / BTN2 -" : "SPEED", RAW.spd, D.spd);
    else if (k[0] == 'r') snprintf(live, sizeof(live), "%s   car %.0f -> %.0f rpm", edit ? "BTN1 + / BTN2 -" : "RPM", RAW.rpm, D.rpm);
    else if (k[0] == 'a') snprintf(live, sizeof(live), "%s   car %.1f -> %.1f", edit ? "BTN1 + / BTN2 -" : "AFR", RAW.afr, D.afr);
    else if (k[0] == 'e') snprintf(live, sizeof(live), "%s   car %.0f -> %.0f C", edit ? "BTN1 + / BTN2 -" : "COOLANT", RAW.ect, D.ect);
    else if (k[0] == 'i') snprintf(live, sizeof(live), "%s   car %.0f -> %.0f C", edit ? "BTN1 + / BTN2 -" : "IAT", RAW.iat, D.iat);
    else snprintf(live, sizeof(live), "%s   car %.1f -> %.1f V", edit ? "BTN1 + / BTN2 -" : "BATTERY", RAW.volt, D.volt);
    ft = live;
  }
  if (touchUI && edit) {                            // จอสัมผัส: ปุ่ม − / OK / + ที่แถบล่าง
    fill(0, H - 26, W, 26, rgb(0x1A1512));
    rrect(6, H - 24, 150, 22, 5, rgb(0x2A2320), ORG, 1.5f);
    rrect(165, H - 24, 150, 22, 5, rgb(0x5A2E00), ORG, 1.5f);
    rrect(324, H - 24, 150, 22, 5, rgb(0x2A2320), ORG, 1.5f);
    text("-", 81, H - 7, 16, rgb(0xFFFFFF), CENTER, 900);
    text("OK", 240, H - 7, 14, rgb(0xFFFFFF), CENTER, 900);
    text("+", 399, H - 7, 16, rgb(0xFFFFFF), CENTER, 900);
    return;
  }
  footer(ft);
}

inline void draw() {
  clear(rgb(0x0A0A0A));
  if (cat < 0) drawGrid();
  else drawList();
}

// ---------------------------------------------------------------- เลือกค่าใหม่ให้ช่องตัวเลข (กดค้างที่ช่องในหน้าปัด)
static bool picking = false;
static int pickIdx = -1;
static const int PK_C = 4, PK_X = 8, PK_Y = 40, PK_W = 116, PK_H = 44;   // ตาราง 4 คอลัมน์ · ช่องสุดท้าย = DEFAULT
static int pickPg = 0;                       // หน้าของรายการ (ค่าเยอะเกินจอ → ช่อง MORE)
inline int pickNow();
// รายการค่าที่เลือกได้: ค่าพื้นฐานทุกตัว + ค่าเพิ่ม (TIMING / OIL / กล่องแต่ง) เฉพาะที่ได้ค่ามาจริง หรือที่ช่องนี้ใช้อยู่
// ช่องล่างหน้า 13 (ค่าตั้ง p13a-d ใช้ร่วมกับแอป/เว็บ) เลือกได้แค่ค่าพื้นฐาน
inline int pickList(int* out) {
  int n = 0, now = pickNow();
  for (int i = 0; i < didicfg::N_SLOTS; i++) out[n++] = i;
  if (pickIdx < sp::CFG_SLOT)
    for (int i = sp::M_TIMING; i < sp::NM; i++) if (sp::have(i) || i == now) out[n++] = i;
  return n;
}
inline int pickCells() { int r = (H - PK_Y) / PK_H; return (r < 1 ? 1 : r) * PK_C; }
// ช่องต่อหน้า (ไม่รวม DEFAULT / MORE) · หน้าทั้งหมด
inline int pickPer(int n) { int c = pickCells(); return n + 1 <= c ? n : c - 2; }
inline int pickPages(int n) { int p = pickPer(n); return p > 0 ? (n + p - 1) / p : 1; }
inline int pickNow() {                       // ค่าที่ช่องโชว์อยู่ตอนนี้ (-1 = ค่าเดิมของหน้า)
  if (pickIdx >= sp::CFG_SLOT) {
    const auto& c = didicfg::cfg;
    const int sl[4] = {c.p13a, c.p13b, c.p13c, c.p13d};
    return sl[(pickIdx - sp::CFG_SLOT) & 3];
  }
  return sp::cur(pickIdx);
}
inline void pickStart(int idx) { picking = true; pickIdx = idx; pickPg = 0; }
inline void pickSet(int m) {                 // m = เลขค่า · -1 = DEFAULT
  if (pickIdx >= sp::CFG_SLOT) {             // ช่องล่างหน้า 13 = ค่าตั้ง p13a-p13d (บันทึกแบบเดิม ใช้ร่วมกับแอป/เว็บ)
    static const char* const kKeys[4] = {"p13a", "p13b", "p13c", "p13d"};
    static const int8_t kDef[4] = {0, 1, 2, 3};
    int i = (pickIdx - sp::CFG_SLOT) & 3;
    set(kKeys[i], m < 0 ? kDef[i] : m);
  } else sp::setOv(pickIdx, m);
  picking = false;
}
inline void drawColPick();
inline void drawPick() {
  drawColPick();
  if (!picking) return;
  using pages::ORG;
  fillA(0, 0, W, H, rgb(0x000000), 200);
  rrect(4, 4, W - 8, H - 8, 8, rgb(0x101114), ORG, 1.5f);
  text("CHANGE VALUE", 14, 26, 14, ORG, LEFT, 900);
  text("TAP = CHOOSE   TAP HERE = CANCEL", W - 14, 26, 10, rgb(0x9A9A9A), RIGHT, 600);
  int now = pickNow(), def = (pickIdx >= 0 && pickIdx < sp::MAXH) ? sp::hits[pickIdx].def : -1;
  int L[sp::NM], n = pickList(L), per = pickPer(n), pgs = pickPages(n);
  if (pickPg >= pgs) pickPg = 0;
  int cnt = min(per, n - pickPg * per), tot = cnt + 1 + (pgs > 1);
  for (int i = 0; i < tot; i++) {
    int x = PK_X + (i % PK_C) * PK_W, y = PK_Y + (i / PK_C) * PK_H;
    bool isDef = i == cnt, isMore = i == cnt + 1;
    if (isMore) {
      rrect(x + 2, y + 2, PK_W - 4, PK_H - 4, 6, rgb(0x1C1D22), rgb(0x2EC84A), 1.5f);
      text("MORE >", x + PK_W / 2, y + 22, 13, rgb(0x6CFF8A), CENTER, 800);
      char b[12]; snprintf(b, sizeof(b), "%d / %d", pickPg + 1, pgs);
      text(b, x + PK_W / 2, y + 36, 9, rgb(0x9A9A9A), CENTER, 600);
      continue;
    }
    int m = isDef ? -1 : L[pickPg * per + i];
    bool on = isDef ? now < 0 : now == m;
    rrect(x + 2, y + 2, PK_W - 4, PK_H - 4, 6, on ? rgb(0x5A2E00) : rgb(0x1C1D22), on ? ORG : rgb(0x3A3C44), on ? 2 : 1);
    if (isDef) {
      text("DEFAULT", x + PK_W / 2, y + 22, 13, ORG, CENTER, 800);
      text(def >= 0 ? sp::name(def) : "page", x + PK_W / 2, y + 36, 9, rgb(0x9A9A9A), CENTER, 600);
    } else {
      sp::SlotV v = sp::val(m);
      text(sp::name(m), x + 8, y + 19, 11, 0xFFFF, LEFT, 800);
      char b[24];
      snprintf(b, sizeof(b), "%s %s", v.v, v.unit);
      text(b, x + PK_W - 8, y + 36, 11, rgb(0x8FD3FF), RIGHT, 700);
    }
  }
}
// ---- เลือกสีหน้า 17 (กดค้างที่กรอบภาพ): แถวบน = กรอบ · แถวล่าง = แถบ + ตัวเลข · SYNC = เปลี่ยนพร้อมกัน
static bool colPick = false;
static const int CP_X = 18, CP_SW = 56, CP_Y0 = 62, CP_Y1 = 140, CP_H = 40, CP_BY = 212, CP_MX = 196, CP_MW = 138;
inline void colApply(int f, int a, int s) { pages::animeTheme(f, a, s); if (pages::onAnimeSave) pages::onAnimeSave(); }
inline void drawColPick() {
  if (!colPick) return;
  using pages::ORG;
  fillA(0, 0, W, H, rgb(0x000000), 200);
  rrect(4, 4, W - 8, H - 8, 8, rgb(0x101114), ORG, 1.5f);
  text("GIF BOX COLORS", 14, 26, 14, ORG, LEFT, 900);
  text("TAP HERE = DONE", W - 14, 26, 10, rgb(0x9A9A9A), RIGHT, 600);
  const char* rowName[2] = {"FRAME", "BARS + NUMBERS"};
  const int ry[2] = {CP_Y0, CP_Y1};
  for (int r = 0; r < 2; r++) {
    text(rowName[r], CP_X, ry[r] - 8, 11, 0xFFFF, LEFT, 800);
    for (int i = 0; i < pages::A_NTH; i++) {
      int x = CP_X + i * CP_SW;
      bool on = pages::aTh[r] == i;
      rrect(x, ry[r], CP_SW - 8, CP_H, 6, rgb(pages::A_THEMES[i].m), on ? 0xFFFF : rgb(pages::A_THEMES[i].v), on ? 3 : 2);
    }
    text(pages::A_THEMES[pages::aTh[r]].name, W - 18, ry[r] - 8, 10, rgb(0x9A9A9A), RIGHT, 700);
  }
  bool s = pages::aTh[2];
  rrect(CP_X, CP_BY, 170, 40, 8, s ? rgb(0x0E3A1E) : rgb(0x1C1D22), s ? rgb(0x2EC84A) : rgb(0x3A3C44), 2);
  text(s ? "SYNC: ON" : "SYNC: OFF", CP_X + 85, CP_BY + 19, 12, 0xFFFF, CENTER, 800);
  text(s ? "same color" : "separate", CP_X + 85, CP_BY + 33, 9, rgb(0x9A9A9A), CENTER, 600);
  bool lp = pages::aLoop(didicfg::cfg.page);           // หน้านี้: GIF เดินตามรอบ / เล่นวนเอง
  rrect(CP_MX, CP_BY, CP_MW, 40, 8, rgb(0x1C1D22), rgb(0x3A3C44), 2);
  text(lp ? "GIF: LOOP" : "GIF: BY RPM", CP_MX + CP_MW / 2, CP_BY + 19, 12, 0xFFFF, CENTER, 800);
  text(lp ? "plays by itself" : "follows rpm", CP_MX + CP_MW / 2, CP_BY + 33, 9, rgb(0x9A9A9A), CENTER, 600);
  rrect(W - 18 - 120, CP_BY, 120, 40, 8, rgb(0x5A2E00), ORG, 2);
  text("DONE", W - 18 - 60, CP_BY + 26, 14, 0xFFFF, CENTER, 900);
}
inline bool colTap(int x, int y) {
  if (!colPick) return false;
  int f = pages::aTh[0], a = pages::aTh[1], s = pages::aTh[2];
  int i = (x - CP_X) / CP_SW;
  bool inRow = x >= CP_X && i >= 0 && i < pages::A_NTH;
  if (y < 36) { colPick = false; return true; }
  if (inRow && y >= CP_Y0 - 4 && y < CP_Y0 + CP_H + 4) { colApply(i, s ? i : a, s); return true; }
  if (inRow && y >= CP_Y1 - 4 && y < CP_Y1 + CP_H + 4) { colApply(s ? i : f, i, s); return true; }
  if (y >= CP_BY - 4 && y < CP_BY + 44) {
    if (x < CP_X + 174) colApply(f, a, !s);                   // เปิดซิงก์ = กรอบใช้สีเดียวกับแถบ
    else if (x >= CP_MX && x < CP_MX + CP_MW) {               // GIF ของหน้านี้: เดินตามรอบ ↔ เล่นวนเอง
      int li = pages::aLoopIdx(didicfg::cfg.page);
      if (li >= 0) { pages::aTh[li] ^= 1; if (pages::onAnimeSave) pages::onAnimeSave(); }
    } else if (x >= W - 18 - 120) colPick = false;
    return true;
  }
  return true;
}
inline bool pickTap(int x, int y) {          // true = แตะโดนแล้วจัดการแล้ว
  if (colTap(x, y)) return true;
  if (!picking) return false;
  if (y < PK_Y) { picking = false; return true; }
  int c = (x - PK_X) / PK_W, r = (y - PK_Y) / PK_H, i = r * PK_C + c;
  int L[sp::NM], n = pickList(L), per = pickPer(n), pgs = pickPages(n);
  if (pickPg >= pgs) pickPg = 0;
  int cnt = min(per, n - pickPg * per), tot = cnt + 1 + (pgs > 1);
  if (x < PK_X || c >= PK_C || i < 0 || i >= tot) { picking = false; return true; }
  if (i == cnt + 1) { pickPg = (pickPg + 1) % pgs; return true; }     // MORE = หน้าถัดไป
  pickSet(i == cnt ? -1 : L[pickPg * per + i]);
  return true;
}

inline void drawToast() {
  if (nowMs() >= toastUntil) return;
  rrect(W / 2 - 90, H / 2 - 18, 180, 36, 8, rgb(0x101010), pages::ORG, 1.5f);
  text(toastMsg, W / 2, H / 2 + 6, 16, pages::ORG, CENTER, 800);
}

inline void choose();
// ปรับค่ารายการที่แก้อยู่ +1 / -1 ขั้น
inline void stepEdit(int d) {
  const Item& it = CATS[cat].it[sel];
  int v = value(it.key) + (d > 0 ? it.st : -it.st);
  if (!strcmp(it.key, "page")) v = didicfg::stepPage(value(it.key), d > 0 ? 1 : -1);
  else if (!strncmp(it.key, "p13", 3) && strcmp(it.key, "p13spd")) v = (v + didicfg::N_SLOTS) % didicfg::N_SLOTS;   // วนรอบ
  else v = constrain(v, it.mn, it.mx);
  set(it.key, v);
}

// ปุ่ม: b = 0 (ปุ่ม 1) / 1 (ปุ่ม 2)
inline void button(int b, bool lng) {
  if (!open) {
    if (b == 0 && lng) { open = true; cat = -1; gsel = 0; sel = 0; edit = false; return; }
    if (lng) { if (onHold2) onHold2(); return; }
    didicfg::setPage(didicfg::stepPage(didicfg::cfg.page, b == 0 ? 1 : -1));   // ข้ามหน้าที่ปิดไว้
    return;
  }
  if (cat < 0) {                              // หน้าช่องไอคอน
    if (b == 0 && lng) { open = false; return; }
    if (lng) { cat = gsel; sel = 0; edit = false; return; }
    gsel = (gsel + (b == 0 ? 1 : NC - 1)) % NC;
    return;
  }
  const Cat& C = CATS[cat];
  const Item& it = C.it[sel];
  if (edit) {
    if (b == 1 && lng) { edit = false; return; }
    if (lng) return;
    stepEdit(b == 0 ? 1 : -1);
    return;
  }
  if (b == 0 && lng) { goBack(); return; }   // ปุ่ม 1 ค้าง = ย้อนกลับ
  if (!lng) { sel = (sel + (b == 0 ? 1 : C.n - 1)) % C.n; return; }
  choose();   // ปุ่ม 2 ค้าง = เลือก
}

// เลือกรายการที่ sel (ปุ่ม 2 ค้าง / แตะ)
inline void choose() {
  const Cat& C = CATS[cat];
  const Item& it = C.it[sel];
  if (it.key) edit = true;
  else if (!strcmp(it.label, "BACK")) goBack();
  else if (!strcmp(it.label, "CALIBRATE")) { cat = CAT_CAL; sel = 0; }
  else if (!strncmp(it.label, "SET TPS", 7)) {
    bool full = strstr(it.label, "100") != nullptr;
    int old = didicfg::cfg.page;
    if (!didicfg::setKV(String("tpsSet"), full ? 1.f : 0.f)) { toast("NO TPS"); return; }
    didicfg::changed(old);
    char m[32]; snprintf(m, sizeof(m), "TPS %s = RAW %d", full ? "100%" : "0%", full ? didicfg::cfg.tps1 : didicfg::cfg.tps0);
    toast(m);
  }
  else if (!strcmp(it.label, "RESET CALIBRATE")) {
    if (!calArm || millis() - calArm > 3000) { calArm = millis(); toast(AGAIN_T "RESET"); }
    else { calArm = 0; int old = didicfg::cfg.page; didicfg::calReset(); didicfg::changed(old); toast("CALIBRATE RESET"); }
  }
  else if (!strcmp(it.label, "SHOW PAGES")) { cat = CAT_PGON; sel = 0; }
  else if (!strcmp(it.label, "PEAK RESET")) { if (onPeaks) onPeaks(); toast("PEAK RESET"); }
  else if (!strcmp(it.label, "TRIP RESET")) { if (onTrip) onTrip(); toast("TRIP RESET"); }
  else if (!strcmp(it.label, "FORGET ADAPTER")) { if (onObdForget) onObdForget(); }
  else if (!strcmp(it.label, "PAIR NEW SCREEN")) { if (onC3Pair) onC3Pair(); }
  else if (!strcmp(it.label, "FORGET SUPERLINK")) {
    if (!c3Arm || millis() - c3Arm > 3000) { c3Arm = millis(); toast(AGAIN_T "FORGET SUPERLINK"); }
    else { c3Arm = 0; if (onC3Forget) onC3Forget(); }
  }
  else if (!strcmp(it.label, "READ DTC")) { if (!dtcStart || !dtcStart(1)) toast("OBD NOT CONNECTED"); }
  else if (!strcmp(it.label, "CLEAR DTC")) {
    if (!clearArm || millis() - clearArm > 3000) { clearArm = millis(); toast(AGAIN_T "CLEAR"); }
    else { clearArm = 0; if (!dtcStart || !dtcStart(2)) toast("OBD NOT CONNECTED"); }
  }
}

// ---------------------------------------------------------------- จอสัมผัส (แบบ CYD) — พิกัดภาพ 480x272
inline void openMenu() { open = true; cat = -1; gsel = 0; sel = 0; edit = false; }
inline void listGeom(int& y0, int& rh, int& rows, int& top) {
  const Cat& C = CATS[cat];
  bool ob = C.it == L_OBD;
  y0 = ob ? 116 : 33; rh = ob ? 33 : 36; rows = ob ? 4 : 6;
  top = max(0, min(sel - (rows - 1) / 2, C.n - rows));
}
inline void tap(int x, int y) {
  if (pickTap(x, y)) return;
  if (!open) {
    if (didicfg::cfg.page == pages::PG_RECORD && x >= pages2::RB_X && x < pages2::RB_X + pages2::RB_W &&
        y >= pages2::RB_Y - 4 && y < pages2::RB_Y + pages2::RB_H + 4) { if (onHold2) onHold2(); return; }   // ปุ่ม ARM / STOP
    if (x >= 380 && y < 50) openMenu();   // มุมขวาบน = เมนู (สำรอง)
    return;
  }
  if (cat < 0) {
    if (y < 28) { open = false; return; }
    for (int i = 0; i < NC; i++) {
      int bx = 8 + (i % 3) * 156, by = 36 + (i / 3) * 106;
      if (x >= bx && x < bx + 150 && y >= by && y < by + 98) { gsel = i; cat = i; sel = 0; edit = false; return; }
    }
    return;
  }
  const Cat& C = CATS[cat];
  if (edit) {
    if (y >= H - 26) { int k = x * 3 / W; if (k == 0) stepEdit(-1); else if (k == 2) stepEdit(1); else edit = false; return; }
    const Item& it = C.it[sel];
    if (isSlider(it.key) && x >= 240 && x <= 400) {          // แตะบนแถบ = ตั้งค่าตามตำแหน่ง
      float f = fminf(1, fmaxf(0, (x - 250) / 140.f));
      int v = it.mn + (int)lroundf(f * (it.mx - it.mn) / it.st) * it.st;
      set(it.key, constrain(v, it.mn, it.mx));
      return;
    }
    edit = false;                                            // แตะที่อื่น = เสร็จ
    return;
  }
  if (y < 28) { goBack(); return; }
  int y0, rh, rows, top;
  listGeom(y0, rh, rows, top);
  if (y < y0) return;                                        // กล่องสถานะ OBD
  int r = (y - y0) / rh, j = top + r;
  if (r >= rows || j >= C.n) return;
  sel = j;
  const Item& it = C.it[j];
  if (it.key && it.mn == 0 && it.mx == 1) { set(it.key, value(it.key) ? 0 : 1); return; }   // ON/OFF = สลับทันที
  if (it.key && isSlider(it.key) && x >= 240 && x <= 400) {
    float f = fminf(1, fmaxf(0, (x - 250) / 140.f));
    int v = it.mn + (int)lroundf(f * (it.mx - it.mn) / it.st) * it.st;
    set(it.key, constrain(v, it.mn, it.mx));
    return;
  }
  choose();
}
// ปัดซ้าย/ขวา: d = -1 (ปัดซ้าย) / +1 (ปัดขวา)
inline void swipeX(int d) {
  if (picking || colPick) { picking = colPick = false; return; }
  if (!open) { didicfg::setPage(didicfg::stepPage(didicfg::cfg.page, d > 0 ? 1 : -1)); return; }   // ปัดขวา = หน้าถัดไป (ไปทางขวา) · ปัดซ้าย = หน้าก่อน
  if (d > 0) { if (edit) edit = false; else if (cat < 0) open = false; else goBack(); }
}
// ปัดขึ้น/ลง: d = -1 (ปัดขึ้น) / +1 (ปัดลง)
inline void swipeY(int d) {
  if (picking || colPick) { picking = colPick = false; return; }
  if (!open) { if (d < 0) openMenu(); return; }
  if (cat < 0) { if (d > 0) open = false; return; }
  if (edit) return;
  int y0, rh, rows, top;
  listGeom(y0, rh, rows, top);
  int n = CATS[cat].n;
  sel = d < 0 ? min(n - 1, sel + rows - 1) : max(0, sel - (rows - 1));
}
inline void longPress(int x, int y) {
  if (open || picking || colPick) return;
  int h = sp::find(x, y);                   // กดค้างที่ช่องตัวเลข → เลือกค่าใหม่
  if (h == sp::COLOR_SLOT && pages::isAnime(didicfg::cfg.page)) { colPick = true; return; }
  if (h >= 0) { pickStart(h); return; }
  if (onHold2) onHold2();                   // ที่อื่น: หน้า Record = ARM / STOP (แบบเดิม)
}

}  // namespace menu
