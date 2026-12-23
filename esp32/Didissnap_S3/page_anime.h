// page_anime.h — หน้า 17: GIF ในกรอบ (เฟรมตามรอบ) + ตัวเลขแบบไตเติลอนิเมะ (ย้ายมาจากหน้า 9 ของจอ CYD)
//  ซ้าย: กรอบภาพ / แถบรอบช่องเฉียง / ความเร็ว / รอบ    ขวา: COOLANT / IAT / TPS + แถบเฉียง + ขีดค่าสูงสุด
//  ส่วนที่หนัก (ถอด JPEG, ทำตัวเลขขอบ/เงา) ทำใน animePrep() ครั้งเดียวต่อเฟรมก่อนวาด — ตอนวาดทีละแถบแค่คัดลอก
//  (ไฟล์นี้ include จากใน namespace pages ของ pages.h)
#if __has_include("animebox.h")
#include "animebox.h"          // สร้างเองด้วย tools/make_animebox.py จากไฟล์ GIF ของคุณ
#define HAS_ABOX 1
#else
#define HAS_ABOX 0              // ยังไม่มีไฟล์ = กรอบว่าง + ข้อความบอกวิธีใส่ GIF
#define ABOX_W 282
#define ABOX_H 150
#define ABOX_N 1
#endif

#define ANIME_RPM_LO 0       // ต่ำกว่านี้ = เฟรมแรก
#define ANIME_RPM_HI 5500    // ถึงนี้ = เฟรมสุดท้าย (เหยียบ = ภาพเดินหน้า ปล่อย = ถอยกลับ)

constexpr uint16_t Q_PK = rgb(0xFF5CC4), Q_WH = rgb(0xFFF4FC), Q_OUT = rgb(0x4A1670), Q_SHD = rgb(0x1C062C),
                   Q_OFF = rgb(0x221630), Q_LAB = rgb(0xC4B0DC), Q_RD = rgb(0xFF3246), Q_RDOFF = rgb(0x3C0E16),
                   Q_VIO = rgb(0x8C46E6);
// ---- สีของหน้า (กดค้างที่กรอบภาพ → เลือกสี): กรอบ / แถบ+ตัวเลข · ซิงก์ = เปลี่ยนพร้อมกัน
struct AThemeC { const char* name; uint32_t m, v; };   // m = สีหลัก · v = สีเข้ม
static const AThemeC A_THEMES[] = {{"PINK", 0xFF5CC4, 0x8C46E6}, {"BLUE", 0x3AA0FF, 0x1E3CC8}, {"CYAN", 0x30E6E6, 0x1478A0},
                                   {"GREEN", 0x3AF06A, 0x168040}, {"YELLOW", 0xFFD21E, 0xC06A00}, {"ORANGE", 0xFF8A1E, 0xB02A10},
                                   {"RED", 0xFF3A3A, 0x8A1020}, {"WHITE", 0xE8E8F0, 0x606878}};
static const int A_NTH = sizeof(A_THEMES) / sizeof(A_THEMES[0]);
// [0] สีกรอบ · [1] สีแถบ+ตัวเลข · [2] 1 = ซิงก์ · [3] หน้า 15 แบบกรอบ GIF · [4] หน้า 16 แบบกรอบ GIF
// [5..7] หน้า 15/16/17: GIF ในกรอบ 0 = เดินตามรอบ · 1 = เล่นวนเอง
static const int A_NSET = 9;                   // [8] หน้า 21 (Anime GIF 2): เดินตามรอบ / เล่นวนเอง
static uint8_t aTh[A_NSET] = {0, 0, 1, 0, 0, 0, 0, 0, 0};
// หน้านี้เป็นแบบกรอบ GIF ไหม: หน้า 17 เสมอ · หน้า 15 / 16 ตามเมนู PAGES > P15 / P16 ANIME
inline bool isAnime(int page) { return page == PG_ANIME || page == PG_ANIME2 || (page == PG_PHOTO && aTh[3]) || (page == PG_RPM && aTh[4]); }
inline int aLoopIdx(int page) { return page >= PG_PHOTO && page <= PG_ANIME ? 5 + page - PG_PHOTO : page == PG_ANIME2 ? 8 : -1; }
inline bool aLoop(int page) { int i = aLoopIdx(page); return i >= 0 && aTh[i]; }
static void (*onAnimeSave)() = nullptr;
static uint16_t qM = Q_PK, qV = Q_VIO, qOUT = Q_OUT, qSHD = Q_SHD, qOFF = Q_OFF, qLAB = Q_LAB, fM = Q_PK, fV = Q_VIO;
inline void animeTheme(int frameT, int accT, int sync) {
  aTh[0] = constrain(frameT, 0, A_NTH - 1); aTh[1] = constrain(accT, 0, A_NTH - 1); aTh[2] = sync ? 1 : 0;
  if (aTh[2]) aTh[0] = aTh[1];
  const AThemeC &f = A_THEMES[aTh[0]], &a = A_THEMES[aTh[1]];
  fM = rgb(f.m); fV = rgb(f.v);
  qM = rgb(a.m); qV = rgb(a.v);
  if (aTh[1] == 0) { qOUT = Q_OUT; qSHD = Q_SHD; qOFF = Q_OFF; qLAB = Q_LAB; }   // ชุดเดิม
  else {
    qOUT = gfx::lerp565(qV, 0, .45f); qSHD = gfx::lerp565(qV, 0, .8f);
    qOFF = gfx::lerp565(qV, 0, .78f); qLAB = gfx::lerp565(qV, 0xFFFF, .62f);
  }
}
static const int A_FX = 6, A_FY = 10, A_FW = 294, A_FH = 162;   // กรอบ (ภาพข้างใน 282x150)
static const int A_IX = 12, A_IY = 16;
static const int A_RX = 312;                                      // คอลัมน์ขวา

// ---- เฟรม GIF: ถอดเมื่อต้องใช้ เก็บไว้ใน PSRAM (ออกจากหน้านี้ = คืน)
static uint16_t* aFrames[ABOX_N] = {};
static const uint16_t* aCur = nullptr;
#ifdef BG_HOST
static uint16_t* hostAnime = nullptr;             // พรีวิวบนคอม: เฟรมดิบ RGB565 ทั้งชุด
#else
struct AJ { const uint8_t* src; uint32_t len, pos; uint16_t* dst; };
static uint8_t aJwork[4096];
static UINT aJin(JDEC* jd, BYTE* b, UINT n) {
  AJ* c = (AJ*)jd->device;
  if (c->pos + n > c->len) n = c->len - c->pos;
  if (b) memcpy(b, c->src + c->pos, n);
  c->pos += n;
  return n;
}
static UINT aJout(JDEC* jd, void* bmp, JRECT* r) {
  AJ* c = (AJ*)jd->device;
  const uint8_t* p = (const uint8_t*)bmp;
  for (int y = r->top; y <= r->bottom; y++)
    for (int x = r->left; x <= r->right; x++, p += 3)
      if (x < ABOX_W && y < ABOX_H) c->dst[y * ABOX_W + x] = ((p[0] & 0xF8) << 8) | ((p[1] & 0xFC) << 3) | (p[2] >> 3);
  return 1;
}
#endif
static const uint16_t* aFrame(int i) {
  i = constrain(i, 0, ABOX_N - 1);
#ifdef BG_HOST
  return hostAnime ? hostAnime + (size_t)i * ABOX_W * ABOX_H : nullptr;
#else
#if !HAS_ABOX
  return nullptr;
#else
  if (aFrames[i]) return aFrames[i];
  uint16_t* b = (uint16_t*)heap_caps_malloc(ABOX_W * ABOX_H * 2, MALLOC_CAP_SPIRAM);
  if (!b) return aCur;                            // PSRAM เต็ม → ค้างภาพเดิม
  AJ c{ABOX_JPG[i], ABOX_LEN[i], 0, b};
  JDEC jd;
  if (jd_prepare(&jd, aJin, aJwork, sizeof(aJwork), &c) != JDR_OK || jd_decomp(&jd, aJout, 0) != JDR_OK) { free(b); return aCur; }
  aFrames[i] = b;
  return b;
#endif
#endif
}
inline void animeRelease() {
  for (int i = 0; i < ABOX_N; i++) if (aFrames[i]) { free(aFrames[i]); aFrames[i] = nullptr; }
  aCur = nullptr;
}
// ---- รูปที่อัปเอง (เว็บ 192.168.4.1 → ช่อง "หน้า 17") — GIF / JPG
//  เข้าหน้านี้ = ถอดทุกเฟรม ย่อ/ครอปให้เต็มกรอบ 282x150 เก็บใน PSRAM (ทีละนิดต่อเฟรมจอ ภาพไม่ค้าง) · ออกจากหน้า = คืน
//  GIF ยาวกว่า AU_MAX เฟรม → เลือกเฟรมกระจายเท่า ๆ กัน · เฟรมยังเดินตามรอบเหมือนเดิม
#ifndef BG_HOST
static const int AU_MAX = 36;                 // 36 x 84.6 KB ≈ 3 MB
// didipics slot ของแต่ละหน้า: หน้า 15 = slot 2 (รูปเดียวกับแบบเต็มจอ) · หน้า 16 = slot 4 · หน้า 17 = slot 3
inline int auSlot(int page) { return page == PG_PHOTO ? 2 : page == PG_RPM ? 4 : page == PG_ANIME2 ? 5 : 3; }
struct AuLoad {
  int st = 0;                                 // 0 ว่าง · 1 นับเฟรม · 2 ถอด · 3 เสร็จ · 4 ผิดพลาด
  String path;
  uint32_t ver = 0;
  uint8_t* buf = nullptr; size_t len = 0;
  AnimatedGIF* g = nullptr;
  uint16_t* cv = nullptr; int cw = 0, ch = 0;
  bool skip = false;
  int total = 0, idx = 0, keep = 0, next = 0;
  uint32_t durMs = 0;                         // ความยาว GIF ทั้งเรื่อง (เล่นวนเอง)
  int pd = 0, px = 0, py = 0, pw = 0, ph = 0;   // เฟรมก่อน (คืนพื้นหลังแบบ disposal 2)
  const char* err = "";
};
static AuLoad au;
static uint16_t* auF[AU_MAX] = {};
static int auN = 0;
static int16_t auXs[ABOX_W], auYs[ABOX_H];
static void auMap(int cw, int ch) {           // ย่อ/ขยายแบบเต็มกรอบ (ครอปส่วนเกินตรงกลาง)
  float s = fmaxf((float)ABOX_W / cw, (float)ABOX_H / ch);
  float ox = (cw - ABOX_W / s) / 2, oy = (ch - ABOX_H / s) / 2;
  for (int x = 0; x < ABOX_W; x++) auXs[x] = (int16_t)constrain((int)(ox + (x + .5f) / s), 0, cw - 1);
  for (int y = 0; y < ABOX_H; y++) auYs[y] = (int16_t)constrain((int)(oy + (y + .5f) / s), 0, ch - 1);
}
static bool auStore(const uint16_t* src, int cw) {   // ภาพเต็ม (กว้าง cw) → เฟรมใหม่ขนาดกรอบ
  if (auN >= AU_MAX) return false;
  uint16_t* f = (uint16_t*)heap_caps_malloc(ABOX_W * ABOX_H * 2, MALLOC_CAP_SPIRAM);
  if (!f) return false;
  static uint16_t line[ABOX_W];
  for (int y = 0; y < ABOX_H; y++) {
    const uint16_t* r = src + (size_t)auYs[y] * cw;
    lcd::psramGate(ABOX_W * 4);
    for (int x = 0; x < ABOX_W; x++) line[x] = r[auXs[x]];
    memcpy(f + y * ABOX_W, line, ABOX_W * 2);
  }
  auF[auN++] = f;
  return true;
}
static void auDraw(GIFDRAW* d) {
  AuLoad* a = (AuLoad*)d->pUser;
  if (a->skip) return;
  if (d->y == 0) { a->pd = d->ucDisposalMethod; a->px = d->iX; a->py = d->iY; a->pw = d->iWidth; a->ph = d->iHeight; }
  int y = d->iY + d->y;
  if ((unsigned)y >= (unsigned)a->ch) return;
  int x0 = d->iX, x1 = min(a->cw, d->iX + d->iWidth);
  if (x1 <= x0) return;
  uint16_t* row = a->cv + (size_t)y * a->cw;
  const uint8_t* s = d->pPixels;
  const uint16_t* pal = d->pPalette;
  lcd::psramGate((size_t)(x1 - x0) * 4);
  if (d->ucHasTransparency) { uint8_t t = d->ucTransparent; for (int x = x0; x < x1; x++, s++) if (*s != t) row[x] = pal[*s]; }
  else for (int x = x0; x < x1; x++, s++) row[x] = pal[*s];
}
static void auFree(bool frames) {
  if (au.g) { au.g->close(); au.g->~AnimatedGIF(); heap_caps_free(au.g); au.g = nullptr; }
  if (au.buf) { free(au.buf); au.buf = nullptr; }
  if (au.cv) { free(au.cv); au.cv = nullptr; }
  if (frames) { for (int i = 0; i < auN; i++) { free(auF[i]); auF[i] = nullptr; } auN = 0; }
}
static void auFail(const char* e) { auFree(false); au.st = auN ? 3 : 4; au.err = e; Serial.printf("[anime] %s\n", e); }
static void auStart(const String& p, uint32_t ver) {
  auFree(true);
  au = AuLoad();
  au.path = p; au.ver = ver;
  if (!p.length() || p == "-") return;
  File f = LittleFS.open(p, "r");
  if (!f) return auFail("open failed");
  au.len = f.size();
  au.buf = (uint8_t*)ps_malloc(au.len + 1);
  if (!au.buf) { f.close(); return auFail("no psram (file)"); }
  size_t got = f.read(au.buf, au.len);
  f.close();
  if (got != au.len) return auFail("read failed");
  if (!didipics::isGif(p)) {                            // JPG = ภาพเดียว
    uint16_t* tmp = (uint16_t*)ps_malloc(480 * 272 * 2);
    if (!tmp) return auFail("no psram (jpg)");
    if (bg::decodeJpeg(au.buf, au.len, tmp)) { auMap(480, 272); auStore(tmp, 480); }
    free(tmp);
    auFree(false);
    au.st = auN ? 3 : 4; au.err = auN ? "" : "bad jpg";
    return;
  }
  void* m = heap_caps_malloc(sizeof(AnimatedGIF), MALLOC_CAP_SPIRAM);
  if (!m) return auFail("no psram (gif)");
  au.g = new (m) AnimatedGIF();
  au.g->begin(GIF_PALETTE_RGB565_LE);
  if (au.len < 10 || memcmp(au.buf, "GIF", 3)) return auFail("not a GIF file");
  if (!au.g->open(au.buf, au.len, auDraw)) {
    static char e[40];
    int w = au.buf[6] | (au.buf[7] << 8), h = au.buf[8] | (au.buf[9] << 8);
    if (au.g->getLastError() == GIF_TOO_WIDE || w > 480) snprintf(e, sizeof(e), "GIF %dx%d: max width 480", w, h);
    else snprintf(e, sizeof(e), "bad gif (error %d)", au.g->getLastError());
    return auFail(e);
  }
  au.cw = au.g->getCanvasWidth(); au.ch = au.g->getCanvasHeight();
  if (au.cw < 8 || au.ch < 8 || au.cw > 1024 || au.ch > 1024) return auFail("gif size");
  au.cv = (uint16_t*)ps_malloc((size_t)au.cw * au.ch * 2);
  if (!au.cv) return auFail("no psram (canvas)");
  memset(au.cv, 0, (size_t)au.cw * au.ch * 2);
  auMap(au.cw, au.ch);
  au.skip = true; au.st = 1;                            // รอบแรก: นับเฟรมก่อน
}
// ทำงานทีละนิด (~12 ms ต่อเฟรมจอ)
static void auStep() {
  if (au.st != 1 && au.st != 2) return;
  uint32_t t0 = millis();
  while (millis() - t0 < 12) {
    if (au.st == 2 && au.pd == 2)                       // คืนพื้นหลังตรงเฟรมก่อน
      for (int y = max(0, au.py); y < min(au.ch, au.py + au.ph); y++)
        for (int x = max(0, au.px); x < min(au.cw, au.px + au.pw); x++) au.cv[(size_t)y * au.cw + x] = 0;
    int dl = 100;
    int r = au.g->playFrame(false, &dl, &au);
    if (r < 0) { if (au.st == 1 && au.total) r = 0; else return auFail("gif decode"); }
    if (au.st == 1) {
      if (r >= 0) { au.total++; au.durMs += constrain(dl, 20, 2000); }
      if (r == 0 || au.total >= 2000) {
        au.keep = min(au.total, AU_MAX);
        au.g->reset();
        au.skip = false; au.st = 2; au.idx = 0; au.next = 0; au.pd = 0;
        Serial.printf("[anime] %s %dx%d %d frames -> keep %d\n", au.path.c_str(), au.cw, au.ch, au.total, au.keep);
      }
      continue;
    }
    // เก็บเฟรมที่ idx == next * total / keep (กระจายเท่า ๆ กัน)
    if (au.next < au.keep && au.idx == (int)((long)au.next * au.total / au.keep)) {
      if (!auStore(au.cv, au.cw)) { auFree(false); au.st = 3; return; }   // PSRAM เต็ม → ใช้เท่าที่ได้
      au.next++;
    }
    au.idx++;
    if (r == 0 || au.next >= au.keep) { auFree(false); au.st = 3; return; }
  }
}
#endif


// ---- ตัวเลขแบบไตเติลอนิเมะ: ไล่สีชมพู→ขาว ขอบขาว + ขอบม่วง + เงาเยื้อง (สร้างเมื่อข้อความเปลี่ยน)
struct AText { char s[16] = ""; int w = 0, h = 0; bool hot = false; uint16_t* c = nullptr; uint8_t* a = nullptr; float size = 0; int th = -1; };
static uint16_t* aScratch = nullptr;              // 480 x 90 ไว้วาดตัวอักษรดิบ
static uint8_t* aDist = nullptr;
static const int A_SH = 90;
static inline uint16_t aMix(uint16_t a, uint16_t b, float t) { return gfx::lerp565(a, b, t); }
static void atMake(AText& t, const char* s, float size, bool hot) {
  if (t.c && t.size == size && t.hot == hot && t.th == aTh[1] && !strcmp(t.s, s)) return;
#ifdef BG_HOST
  if (!aScratch) { aScratch = (uint16_t*)malloc(W * A_SH * 2); aDist = (uint8_t*)malloc(W * A_SH); }
#else
  if (!aScratch) { aScratch = (uint16_t*)heap_caps_malloc(W * A_SH * 2, MALLOC_CAP_SPIRAM); aDist = (uint8_t*)heap_caps_malloc(W * A_SH, MALLOC_CAP_SPIRAM); }
#endif
  if (!aScratch || !aDist) return;
  strlcpy(t.s, s, sizeof(t.s)); t.size = size; t.hot = hot; t.th = aTh[1];
  const int pad = 12;
  int tw = textWidth(s, size, 900, true);
  int w = min(W, tw + pad * 2 + 6), h = min(A_SH, (int)(size * 1.05f) + pad * 2);
  int base = pad + (int)(size * .78f);
  gfx::Ctx save = gfx::C();
  gfx::C().g = aScratch; gfx::C().y0 = 0; gfx::C().y1 = h;
  memset(aScratch, 0, W * h * 2);
  text(s, pad, base, size, 0xFFFF, LEFT, 900, true);
  gfx::C() = save;
  int top = h, bot = 0;
  for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) {
    bool ink = (aScratch[j * W + i] >> 11) >= 16;
    aDist[j * w + i] = ink ? 0 : 250;
    if (ink) { top = min(top, j); bot = max(bot, j); }
  }
  for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) {        // ระยะห่างแบบ chamfer สองรอบ (ตรง 2 ทแยง 3)
    int v = aDist[j * w + i];
    if (i) v = min(v, aDist[j * w + i - 1] + 2);
    if (j) { v = min(v, aDist[(j - 1) * w + i] + 2); if (i) v = min(v, aDist[(j - 1) * w + i - 1] + 3); if (i < w - 1) v = min(v, aDist[(j - 1) * w + i + 1] + 3); }
    aDist[j * w + i] = v;
  }
  for (int j = h - 1; j >= 0; j--) for (int i = w - 1; i >= 0; i--) {
    int v = aDist[j * w + i];
    if (i < w - 1) v = min(v, aDist[j * w + i + 1] + 2);
    if (j < h - 1) { v = min(v, aDist[(j + 1) * w + i] + 2); if (i < w - 1) v = min(v, aDist[(j + 1) * w + i + 1] + 3); if (i) v = min(v, aDist[(j + 1) * w + i - 1] + 3); }
    aDist[j * w + i] = v;
  }
  if (!t.c || t.w * t.h < w * h) {
    free(t.c); free(t.a);
#ifdef BG_HOST
    t.c = (uint16_t*)malloc(w * h * 2); t.a = (uint8_t*)malloc(w * h);
#else
    t.c = (uint16_t*)heap_caps_malloc(w * h * 2, MALLOC_CAP_SPIRAM); t.a = (uint8_t*)heap_caps_malloc(w * h, MALLOC_CAP_SPIRAM);
#endif
  }
  t.w = w; t.h = h;
  uint16_t c0 = hot ? Q_RD : qM, c1 = hot ? rgb(0xFFDCC8) : Q_WH;
  float span = bot > top ? (float)(bot - top) : 1.f;
  const int W1 = 4, W2 = 10, SO = 4;                                // ขอบขาว / ขอบม่วง / เงาเยื้อง (px x2)
  for (int j = 0; j < h; j++) {
    uint16_t fill = aMix(c0, c1, (j - top) / span * 1.15f - .05f);
    for (int i = 0; i < w; i++) {
      int k = j * w + i, d = aDist[k];
      float cov = (aScratch[j * W + i] >> 11) / 31.f;
      uint16_t c = 0; uint8_t a = 255;
      if (cov > .05f) c = aMix(Q_WH, fill, cov);
      else if (d <= W1) c = Q_WH;
      else if (d <= W2) c = qOUT;
      else if (i >= SO && j >= SO && aDist[(j - SO) * w + i - SO] <= W2) c = qSHD;
      else a = 0;
      t.c[k] = c; t.a[k] = a;
    }
  }
}
// วาด: align 0 ซ้าย 2 ขวา (x = ขอบ) · y = ขอบบนของกล่อง
static void atDraw(const AText& t, int x, int y, int align = 0) {
  if (!t.c) return;
  if (align == 2) x -= t.w;
  for (int j = max(0, GY0 - y); j < t.h && y + j < GY1; j++) {
    uint16_t* row = GBUF + (y + j) * W;
    for (int i = 0; i < t.w; i++) {
      int X = x + i;
      if ((unsigned)X >= (unsigned)W || !t.a[j * t.w + i]) continue;
      row[X] = t.c[j * t.w + i];
    }
  }
}

// ---- แถบช่องเฉียง
static void aSeg(int x, int y, int w, int h, uint16_t c) {
  for (int k = 0; k < h; k++) fill(x + (h - 1 - k) * 4 / max(h - 1, 1), y + k, w, 1, c);
}
static uint16_t aSegCol(float t) { return t < .55f ? aMix(qV, qM, t / .55f) : aMix(qM, Q_WH, (t - .55f) / .45f); }

// ---- ค่าทางขวา
struct ASlot { const char* lab; const char* unit; int dec; float lo, hi; };
static const ASlot A_SL[3] = {{"COOLANT", "C", 0, 40, 130}, {"IAT", "C", 0, -10, 80}, {"TPS", "%", 0, 0, 100}};
static AText aSpd, aRpm, aVal[3];
static float aVal1(int i) { return i == 0 ? D.ect : i == 1 ? D.iat : D.tps; }
static float aTpsMax = 0;
static float aPk1(int i) { return i == 0 ? D.pEct : i == 1 ? D.pIat : (aTpsMax = fmaxf(aTpsMax, D.tps)); }
static bool aHot(int i) { return i == 0 ? hot() : false; }

// เรียกจาก loop ก่อนวาดเฟรม (คอร์เดียว)
inline void animePrep(int page) {
  stPrep(page);                                       // หน้า 5 Center (VIEWE) / 18-20: ภาพนิ่งเก็บใน PSRAM
#ifndef BG_HOST
  if (!isAnime(page)) {
    // เก็บเฟรมที่ถอดแล้วไว้ใน PSRAM (กลับมาหน้านี้ = ขึ้นทันที ไม่ต้องโหลดใหม่)
    //  คืนเฉพาะตอนไปหน้ารูปเต็มจอ 14-16 (ใช้ PSRAM เยอะ: รถวิ่ง 3.4 MB / GIF เต็มจอ)
    if (page >= PG_RUN && page <= PG_RPM) {
      if (aFrames[0] || aCur) animeRelease();
      if (au.st || auN) { auFree(true); au = AuLoad(); }
    }
    return;
  }
  {
    String p = didipics::slotPath(auSlot(page));       // รูปที่อัปเองสำหรับหน้านี้ (ไม่มี = GIF ที่ฝังในโค้ด ถ้ามี)
    if (page != PG_ANIME && !p.length()) p = "-";      // หน้า 15/16 ไม่มีรูป: ไม่ใช้ GIF ที่ฝังของหน้า 17
    if (p != au.path || (p.length() && au.ver != didipics::version)) { aCur = nullptr; auStart(p, didipics::version); }
    auStep();
  }
#else
  if (page != PG_ANIME) { if (aFrames[0] || aCur) animeRelease(); return; }
#endif
  float rpm = D.rpm;                              // เฟรมตามรอบจริง (ไม่กวาดตามอนิเมชันเกจตอนเปิดเครื่อง)
  float rf = clamp01((rpm - ANIME_RPM_LO) / (float)(ANIME_RPM_HI - ANIME_RPM_LO));
#ifndef BG_HOST
  if (au.path == "-") aCur = nullptr;
  else if (au.path.length()) {
    int fi = 0;
    if (au.st == 3 && auN > 1) {
      if (aLoop(page)) {                         // เล่นวนเอง: ความเร็วเท่า GIF ต้นฉบับ
        uint32_t ft = max<uint32_t>(30, (au.durMs ? au.durMs : 100 * au.total) / auN);
        fi = (millis() / ft) % auN;
      } else fi = (int)lroundf(rf * (auN - 1));   // เดินตามรอบ
    }
    aCur = auN ? auF[fi] : nullptr;
  } else
#endif
  aCur = aFrame((int)lroundf(rf * (ABOX_N - 1)));
  // ตัวเลข: ช่อง 0-2 = คอลัมน์ขวา · 3 = ความเร็ว · 4 = รอบ (กดค้างเปลี่ยนค่าได้ — slotpick.h)
  int m = sp::cur(3);
  if (m >= 0) { sp::SlotV v = sp::val(m); atMake(aSpd, v.v, 50, v.warn); } else atMake(aSpd, f0(D.spd), 50, false);
  m = sp::cur(4);
  if (m >= 0) { sp::SlotV v = sp::val(m); atMake(aRpm, v.v, 34, v.warn); } else atMake(aRpm, f0(D.rpm), 34, over());
  for (int i = 0; i < 3; i++) {
    m = sp::cur(i);
    if (m >= 0) { sp::SlotV v = sp::val(m); atMake(aVal[i], v.v, 34, v.warn); continue; }
    char b[12];
    snprintf(b, sizeof(b), A_SL[i].dec ? "%.1f" : "%.0f", aVal1(i));
    atMake(aVal[i], b, 34, aHot(i));
  }
}

inline void pAnime() {
  clear(BK);
  // กรอบภาพ: ชมพูนอก ม่วงใน + มุมขาว
  sp::reg(sp::COLOR_SLOT, A_FX, A_FY, A_FW, A_FH, -1);   // กดค้างที่กรอบ = เลือกสี
  frame(A_FX, A_FY, A_FW, A_FH, fM, 2);
  frame(A_FX + 3, A_FY + 3, A_FW - 6, A_FH - 6, fV, 1);
  const int L = 16;
  fill(A_FX - 2, A_FY - 2, L, 3, Q_WH); fill(A_FX - 2, A_FY - 2, 3, L, Q_WH);
  fill(A_FX + A_FW - L + 2, A_FY + A_FH - 1, L, 3, Q_WH); fill(A_FX + A_FW - 1, A_FY + A_FH - L + 2, 3, L, Q_WH);
  if (!aCur) {
#ifndef BG_HOST
    if (au.st == 1 || au.st == 2) {
      char b[32];
      snprintf(b, sizeof(b), au.st == 1 ? "LOADING GIF..." : "LOADING %d%%", au.keep ? au.next * 100 / au.keep : 0);
      pxText(b, A_IX + ABOX_W / 2, A_IY + 70, 2, qLAB, CENTER, 1);
    } else if (au.st == 4) {
      pxText("CANNOT OPEN PICTURE", A_IX + ABOX_W / 2, A_IY + 60, 2, qLAB, CENTER, 1);
      pxText(au.err, A_IX + ABOX_W / 2, A_IY + 86, 1, qLAB, CENTER, 1);
    } else
#endif
    {
      pxText("PUT YOUR GIF HERE", A_IX + ABOX_W / 2, A_IY + 52, 2, qLAB, CENTER, 1);
      pxText("WiFi Didissnap  192.168.4.1", A_IX + ABOX_W / 2, A_IY + 80, 1, qLAB, CENTER, 1);
      char b[32];
      snprintf(b, sizeof(b), "upload GIF > choose page %d", didicfg::cfg.page + 1);
      pxText(b, A_IX + ABOX_W / 2, A_IY + 96, 1, qLAB, CENTER, 1);
    }
  } else
    for (int y = max(GY0, A_IY); y < min(GY1, A_IY + ABOX_H); y++) memcpy(GBUF + y * W + A_IX, aCur + (y - A_IY) * ABOX_W, ABOX_W * 2);
  // แถบรอบ 32 ช่องเฉียง (เกิน redline = แดง, ถึง redline กะพริบทั้งแถบ)
  const int N = 32, bx = 6, by = 182, bw = 294, bh = 14;
  float fr = rpmF(), red = redF(), pitch = (bw - 4) / (float)N;
  bool flash = over() && blink();
  for (int s = 0; s < N; s++) {
    float t = (float)s / N;
    bool lit = t < fr, rz = t >= red;
    uint16_t c = flash ? Q_RD : lit ? (rz ? Q_RD : aSegCol(t / max(red, .01f))) : (rz ? Q_RDOFF : qOFF);
    aSeg(bx + (int)(s * pitch), by, (int)pitch - 2, bh, c);
  }
  // ความเร็ว + รอบ
  {
    int ms = sp::cur(3), mr = sp::cur(4);
    sp::reg(3, 4, 198, 162, 72, 8);
    sp::reg(4, 168, 198, 138, 72, 17);
    text(ms >= 0 ? sp::name(ms) : "km/h", 12, 214, 13, qLAB, LEFT, 600);
    atDraw(aSpd, 160, 204, 2);
    text(mr >= 0 ? sp::name(mr) : "RPM", 172, 214, 13, qLAB, LEFT, 600);
    atDraw(aRpm, 306, 214, 2);
  }
  // คอลัมน์ขวา 3 ช่อง
  for (int i = 0; i < 3; i++) {
    int y0 = 8 + i * 86;
    static const int8_t DEFM[3] = {0, 1, 5};
    sp::reg(i, A_RX, y0, W - A_RX, 84, DEFM[i]);
    int m = sp::cur(i);
    const char *lb = A_SL[i].lab, *un = A_SL[i].unit;
    bool ht = aHot(i);
    float span = A_SL[i].hi - A_SL[i].lo, f = clamp01((aVal1(i) - A_SL[i].lo) / span), pk = clamp01((aPk1(i) - A_SL[i].lo) / span);
    int pkSeg = -1;
    const int MB = 17, mx = A_RX + 2, mw = 160;
    if (m >= 0) { sp::SlotV v = sp::val(m); lb = sp::name(m); un = v.unit; ht = v.warn; f = sp::frac(m); }
    else pkSeg = min(MB - 1, (int)(pk * MB));
    text(lb, A_RX + 4, y0 + 14, 13, qLAB, LEFT, 700);
    text(un, 472, y0 + 14, 13, qLAB, RIGHT, 700);
    atDraw(aVal[i], 476, y0 + 8, 2);
    float p = (mw - 4) / (float)MB;
    for (int s = 0; s < MB; s++) {
      float t = (float)s / MB;
      uint16_t c = s == pkSeg ? Q_WH : t < f ? (ht ? Q_RD : aSegCol(t)) : qOFF;
      aSeg(mx + (int)(s * p), y0 + 66, (int)p - 2, 10, c);
    }
  }
  if (D.link != 2) obd(10, 266);
  dots();
}
