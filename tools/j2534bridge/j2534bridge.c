// j2534bridge.exe — ตัวกลาง 32 บิต ระหว่างโปรแกรม Didissnap (64 บิต) กับสาย J2534 (Tactrix OpenPort 2.0 ฯลฯ)
//  ไดรเวอร์ J2534 เกือบทุกยี่ห้อเป็น DLL 32 บิต โปรแกรม 64 บิตโหลดตรงไม่ได้ → แอปเปิดตัวนี้แล้วคุยผ่าน stdin/stdout
//  พูดภาษาเดียวกับ ELM327 (คำสั่ง AT + คำสั่ง OBD เป็น hex ปิดท้ายด้วย '>') ให้แอปใช้โค้ดอ่านค่าเดิมได้ทั้งหมด
//  อ่านอย่างเดียว: ไม่มีคำสั่งแฟลช / เขียนกล่อง (ส่งเฉพาะคำขอที่แอปสร้าง: OBD mode 01/03/07/09, 22 อ่าน DID)
//
//  j2534bridge.exe --list            รายชื่อไดรเวอร์ J2534 ที่ลงไว้ (ชื่อ<TAB>บริษัท<TAB>DLL)
//  j2534bridge.exe [--dll path]      เปิดสาย แล้วรอคำสั่งทาง stdin (ไม่ระบุ = เลือก OpenPort/Tactrix ก่อน)
//
//  สร้าง: cl /O2 /MT j2534bridge.c advapi32.lib   (Visual Studio แบบ x86)
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mmsystem.h>
#pragma comment(lib, "winmm.lib")
#include <stdio.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <io.h>
#include <fcntl.h>

// ---------------------------------------------------------------- J2534 04.04
typedef struct {
  unsigned long ProtocolID, RxStatus, TxFlags, Timestamp, DataSize, ExtraDataIndex;
  unsigned char Data[4128];
} PASSTHRU_MSG;
typedef struct { unsigned long NumOfBytes; unsigned char *BytePtr; } SBYTE_ARRAY;

#define P_ISO9141 3
#define P_ISO14230 4
#define P_ISO15765 6
#define F_CAN_29BIT 0x100
#define F_CAN_BOTH 0x800
#define F_PAD 0x40
#define PASS_FILTER 1
#define FLOW_CONTROL_FILTER 3
#define IO_READ_VBATT 3
#define IO_FIVE_BAUD 4
#define IO_FAST_INIT 5
#define IO_CLEAR_RX 8
#define IO_SET_CONFIG 2
#define CFG_P1_MAX 0x07
#define CFG_P3_MIN 0x0A
#define CFG_P4_MIN 0x0C
#define RX_TX_MSG 0x01
#define RX_START 0x02
#define RX_TX_DONE 0x08

typedef long(WINAPI *T_OPEN)(void *, unsigned long *);
typedef long(WINAPI *T_CLOSE)(unsigned long);
typedef long(WINAPI *T_CONNECT)(unsigned long, unsigned long, unsigned long, unsigned long, unsigned long *);
typedef long(WINAPI *T_DISCONNECT)(unsigned long);
typedef long(WINAPI *T_RW)(unsigned long, PASSTHRU_MSG *, unsigned long *, unsigned long);
typedef long(WINAPI *T_STARTF)(unsigned long, unsigned long, PASSTHRU_MSG *, PASSTHRU_MSG *, PASSTHRU_MSG *, unsigned long *);
typedef long(WINAPI *T_STOPF)(unsigned long, unsigned long);
typedef long(WINAPI *T_IOCTL)(unsigned long, unsigned long, void *, void *);
typedef long(WINAPI *T_VER)(unsigned long, char *, char *, char *);
typedef long(WINAPI *T_ERR)(char *);

static T_OPEN pOpen;
static T_CLOSE pClose;
static T_CONNECT pConnect;
static T_DISCONNECT pDisconnect;
static T_RW pRead, pWrite;
static T_STARTF pStartF;
static T_STOPF pStopF;
static T_IOCTL pIoctl;
static T_VER pVer;
static T_ERR pErr;

static void logf_(const char *fmt, ...) {
  va_list a;
  va_start(a, fmt);
  vfprintf(stderr, fmt, a);
  va_end(a);
  fputc('\n', stderr);
  fflush(stderr);
}

static const char *lastErr(void) {
  static char b[96];
  b[0] = 0;
  if (pErr) pErr(b);
  b[sizeof(b) - 1] = 0;
  return b;
}

// ---------------------------------------------------------------- รายชื่อไดรเวอร์ในเครื่อง (registry)
typedef struct { char name[128], vendor[128], dll[MAX_PATH]; } Dev;

static int listDevs(Dev *out, int max) {
  HKEY root;
  int n = 0;
  if (RegOpenKeyExA(HKEY_LOCAL_MACHINE, "SOFTWARE\\PassThruSupport.04.04", 0, KEY_READ | KEY_WOW64_32KEY, &root) != ERROR_SUCCESS) return 0;
  for (DWORD i = 0; n < max; i++) {
    char sub[256];
    DWORD sl = sizeof(sub);
    if (RegEnumKeyExA(root, i, sub, &sl, NULL, NULL, NULL, NULL) != ERROR_SUCCESS) break;
    HKEY k;
    if (RegOpenKeyExA(root, sub, 0, KEY_READ | KEY_WOW64_32KEY, &k) != ERROR_SUCCESS) continue;
    Dev *d = &out[n];
    memset(d, 0, sizeof(*d));
    DWORD l = sizeof(d->name);
    if (RegQueryValueExA(k, "Name", NULL, NULL, (BYTE *)d->name, &l) != ERROR_SUCCESS) strncpy(d->name, sub, sizeof(d->name) - 1);
    l = sizeof(d->vendor);
    RegQueryValueExA(k, "Vendor", NULL, NULL, (BYTE *)d->vendor, &l);
    l = sizeof(d->dll);
    if (RegQueryValueExA(k, "FunctionLibrary", NULL, NULL, (BYTE *)d->dll, &l) == ERROR_SUCCESS && d->dll[0]) n++;
    RegCloseKey(k);
  }
  RegCloseKey(root);
  return n;
}

static int hasWord(const char *s, const char *w) {
  char a[512];
  size_t i;
  for (i = 0; s[i] && i < sizeof(a) - 1; i++) a[i] = (char)tolower((unsigned char)s[i]);
  a[i] = 0;
  return strstr(a, w) != NULL;
}

// ---------------------------------------------------------------- สถานะการเชื่อมต่อ
static unsigned long dev, ch;
static int chOpen = 0;
static unsigned long chProto = 0, chFlags = 0, chBaud = 0;
static int dpn = 0;          // แบบ ELM: 3 = ISO9141 · 5 = KWP fast · 6 = CAN 11/500 · 7 = CAN 29/500 · 8 = CAN 11/250 · 9 = CAN 29/250
static unsigned long hdrTx = 0;   // 0 = ค่าเริ่มต้น (กล่องเครื่อง)
static int hdr29 = 0;
static unsigned cp = 0x18;
static int kFails = 0;
static int vlogLeft = 0;   // หลังต่อติด log อีก 40 คำขอแรก (ดูว่าอ่านค่าได้ไหม)
static DWORD kLast = 0;    // เวลาได้ยินกล่องตอบครั้งล่าสุด (K-Line ต้องเว้น P3 ≥ 55 ms ก่อนถามใหม่)
// K-Line เร็วขึ้น: ช่วงเว้นระหว่างคำขอ (P3) ปรับเอง — เริ่ม 55 ms (มาตรฐาน) แล้วค่อย ๆ ลด ถ้ากล่องยังตอบครบ
//  คำขอที่เคยตอบได้ (บริการ+PID) แล้วเงียบ = ถามเร็วเกิน → ถอยกลับ และไม่ลดต่ำกว่านั้นอีก
static int kGap = 55, kGapFloor = 12, kOkRun = 0;
static int kLock = 0;   // --kgap N (โหมดเซอร์วิส): ล็อกช่วงเว้นไว้ ไม่ปรับเอง
static int vAll = 0;    // --verbose (โหมดเซอร์วิส): log ทุกคำขอ
static unsigned char kKnown[8192];   // บิต: คำขอ (2 ไบต์แรก) ที่กล่องเคยตอบ
static DWORD kStatT = 0;
static int kStatN = 0;
static int vlog = 0;   // ช่วงหาโปรโตคอล: log ทุกขั้น (ดูใน log เหตุการณ์ของแอป บรรทัด J2534:)

typedef struct { unsigned long id, rx; int is29; } Flt;
static Flt flt[10];
static int nFlt = 0;

static DWORD now(void) { return timeGetTime(); }   // ละเอียด 1 ms (คู่กับ timeBeginPeriod)

static void chClose(void) {
  if (chOpen) pDisconnect(ch);
  chOpen = 0;
  nFlt = 0;
}

static int canOpen(unsigned long baud, unsigned long flags) {
  chClose();
  long r = pConnect(dev, P_ISO15765, flags, baud, &ch);
  if (vlog) logf_("connect ISO15765 %lu flags %lX -> %ld %s", baud, flags, r, r ? lastErr() : "");
  if (r != 0) return 0;
  chOpen = 1;
  chProto = P_ISO15765;
  chFlags = flags;
  chBaud = baud;
  return 1;
}

// เปิด CAN: ขอแบบ 11+29 บิตพร้อมกันก่อน (ไม่ต้องสลับไปมาตอนอ่านก้อน Honda) ไม่ได้ค่อยเปิดแบบเดียว
static int canOpenBest(unsigned long baud, int want29) {
  if (canOpen(baud, F_CAN_BOTH)) return 1;
  return canOpen(baud, want29 ? F_CAN_29BIT : 0);
}

static int canHas(int is29) {
  if (chFlags & F_CAN_BOTH) return 1;
  return is29 ? (chFlags & F_CAN_29BIT) != 0 : (chFlags & F_CAN_29BIT) == 0;
}

static void putId(unsigned char *p, unsigned long id) {
  p[0] = (unsigned char)(id >> 24);
  p[1] = (unsigned char)(id >> 16);
  p[2] = (unsigned char)(id >> 8);
  p[3] = (unsigned char)id;
}

static unsigned long rxOf(unsigned long tx, int is29) {
  if (!is29) return tx + 8;
  return (tx & 0xFFFF0000UL) | ((tx & 0xFF) << 8) | ((tx >> 8) & 0xFF);   // 18DA10F1 → 18DAF110
}

static int ensureFc(unsigned long tx, unsigned long rx, int is29) {
  for (int i = 0; i < nFlt; i++)
    if (flt[i].rx == rx && flt[i].is29 == is29) return 1;
  if (nFlt >= 10) {
    pStopF(ch, flt[0].id);
    memmove(&flt[0], &flt[1], sizeof(Flt) * 9);
    nFlt = 9;
  }
  PASSTHRU_MSG m, p, f;
  memset(&m, 0, sizeof(m));
  m.ProtocolID = P_ISO15765;
  m.TxFlags = (is29 ? F_CAN_29BIT : 0) | F_PAD;
  m.DataSize = 4;
  p = m;
  f = m;
  putId(m.Data, 0xFFFFFFFFUL);
  putId(p.Data, rx);
  putId(f.Data, tx);
  unsigned long id = 0;
  long r = pStartF(ch, FLOW_CONTROL_FILTER, &m, &p, &f, &id);
  if (r != 0) {
    // บางไดรเวอร์อยากได้ mask ตามขนาด ID
    putId(m.Data, is29 ? 0x1FFFFFFFUL : 0x7FFUL);
    r = pStartF(ch, FLOW_CONTROL_FILTER, &m, &p, &f, &id);
  }
  if (r != 0) {
    logf_("filter %08lX/%08lX failed: %ld %s", tx, rx, r, lastErr());
    return 0;
  }
  flt[nFlt].id = id;
  flt[nFlt].rx = rx;
  flt[nFlt].is29 = is29;
  nFlt++;
  return 1;
}

// ---------------------------------------------------------------- ผลลัพธ์ (บรรทัด hex แบบ ELM)
static char out[16384];
static int outN = 0;

static void outLine(const unsigned char *b, int n) {
  for (int i = 0; i < n && outN < (int)sizeof(out) - 8; i++) outN += sprintf(out + outN, "%02X", b[i]);
  if (outN < (int)sizeof(out) - 2) out[outN++] = '\r';
  out[outN] = 0;
}

static void outStr(const char *s) {
  int l = (int)strlen(s);
  if (outN + l + 2 >= (int)sizeof(out)) return;
  memcpy(out + outN, s, l);
  outN += l;
  out[outN++] = '\r';
  out[outN] = 0;
}

// ---------------------------------------------------------------- CAN (ISO15765 · J2534 ต่อเฟรมยาวให้เอง)
static int canReq(unsigned long tx, int is29, const unsigned char *d, int n, int maxResp, DWORD wait) {
  if (!canHas(is29)) {
    // ไดรเวอร์เปิดแบบ 11+29 พร้อมกันไม่ได้ → เปิดใหม่ตามชนิด ID ที่ต้องใช้
    if (!canOpen(chBaud, is29 ? F_CAN_29BIT : 0)) return -1;
  }
  unsigned long rx = rxOf(tx, is29);
  if (!ensureFc(tx, rx, is29)) return -1;
  pIoctl(ch, IO_CLEAR_RX, NULL, NULL);
  PASSTHRU_MSG m;
  memset(&m, 0, sizeof(m));
  m.ProtocolID = P_ISO15765;
  m.TxFlags = (is29 ? F_CAN_29BIT : 0) | F_PAD;
  putId(m.Data, tx);
  memcpy(m.Data + 4, d, n);
  m.DataSize = 4 + n;
  unsigned long c = 1;
  long r = pWrite(ch, &m, &c, 200);
  if (r != 0) {
    logf_("write %08lX failed: %ld %s", tx, r, lastErr());
    return -1;
  }
  if (vlog) logf_("sent %08lX (%d bytes) wait %08lX", tx, n, rx);
  int got = 0, seen = 0;
  DWORD end = now() + wait;
  while ((long)(end - now()) > 0) {
    PASSTHRU_MSG in;
    unsigned long k = 1;
    r = pRead(ch, &in, &k, 20);
    if (r == 0x0E) {   // ERR_DEVICE_NOT_CONNECTED
      logf_("read failed: device not connected");
      return -1;
    }
    if (k == 0 || (r != 0 && r != 0x10 && r != 0x09)) continue;
    if (vlog && seen++ < 8)
      logf_("  rx status %lX size %lu id %02X%02X%02X%02X data %02X %02X %02X", in.RxStatus, in.DataSize, in.Data[0], in.Data[1], in.Data[2], in.Data[3],
            in.Data[4], in.Data[5], in.Data[6]);
    if (in.RxStatus & (RX_TX_MSG | RX_START | RX_TX_DONE)) continue;
    if (in.DataSize < 5) continue;
    unsigned long id = ((unsigned long)in.Data[0] << 24) | ((unsigned long)in.Data[1] << 16) | ((unsigned long)in.Data[2] << 8) | in.Data[3];
    if (id != rx) continue;
    const unsigned char *pl = in.Data + 4;
    int pn = (int)in.DataSize - 4;
    if (pn >= 3 && pl[0] == 0x7F && pl[2] == 0x78) {   // ECU ขอเวลาเพิ่ม
      end = now() + 5000;
      continue;
    }
    outLine(pl, pn);
    got++;
    if (got >= maxResp) break;
    end = now() + 30;
  }
  return got;
}

// ---------------------------------------------------------------- K-Line (ISO9141 / ISO14230)
static int kb1 = -1, kb2 = -1;
static int kCks = -1;   // ISO9141: คำตอบมี checksum ติดมาไหม (-1 = ยังไม่รู้)

// K-Line: proto = ISO9141 / ISO14230 · slow = 5 baud (ที่อยู่ 0x33) · ไม่ใช่ = fast init (KWP เท่านั้น)
static int kOpen(int proto, int slow) {
  chClose();
  kCks = -1;
  Sleep(350);   // สาย K ต้องว่าง ≥ 300 ms ก่อนเริ่มคุยใหม่ (W5)
  long r = pConnect(dev, proto, 0, 10400, &ch);
  if (r != 0) {
    logf_("connect K %d failed: %ld %s", proto, r, lastErr());
    return 0;
  }
  chOpen = 1;
  chProto = proto;
  chFlags = 0;
  chBaud = 10400;
  PASSTHRU_MSG m, p;
  memset(&m, 0, sizeof(m));
  m.ProtocolID = proto;
  m.DataSize = 1;
  p = m;
  unsigned long id;
  if (pStartF(ch, PASS_FILTER, &m, &p, NULL, &id) != 0) logf_("K filter failed: %s", lastErr());
  if (!slow) {
    PASSTHRU_MSG i, o;
    memset(&i, 0, sizeof(i));
    memset(&o, 0, sizeof(o));
    i.ProtocolID = P_ISO14230;
    i.Data[0] = 0xC1;
    i.Data[1] = 0x33;
    i.Data[2] = 0xF1;
    i.Data[3] = 0x81;
    i.DataSize = 4;
    r = pIoctl(ch, IO_FAST_INIT, &i, &o);
  } else {
    unsigned char a = 0x33, kb[8] = {0};
    SBYTE_ARRAY in = {1, &a}, ob = {2, kb};
    r = pIoctl(ch, IO_FIVE_BAUD, &in, &ob);
    kb1 = kb[0];
    kb2 = kb[1];
    if (r == 0) logf_("K 5-baud ok on %s: keybytes %02X %02X", proto == P_ISO14230 ? "ISO14230" : "ISO9141", kb[0], kb[1]);
  }
  if (vlog && !slow && r == 0) logf_("K fast init ok");
  if (r == 0) {
    // ไม่ต้องเว้นระหว่างไบต์ตอนส่ง (P4) และให้แอปคุมช่วงเว้นระหว่างคำขอเอง (P3) → ถามได้ถี่ขึ้น
    typedef struct { unsigned long p, v; } SCFG;
    typedef struct { unsigned long n; SCFG *c; } SCFGL;
    SCFG cf[3] = {{CFG_P4_MIN, proto == P_ISO14230 ? 0 : 10}, {CFG_P3_MIN, 0}, {CFG_P1_MAX, 40}};
    SCFGL cl = {3, cf};
    long e = pIoctl(ch, IO_SET_CONFIG, &cl, NULL);
    if (e != 0) logf_("K set timing failed: %ld %s (ใช้ค่าเดิมของไดรเวอร์)", e, lastErr());
    kOkRun = 0;
  }
  if (r != 0) {
    logf_("K %s init on %s failed: %ld %s", slow ? "5-baud" : "fast", proto == P_ISO14230 ? "ISO14230" : "ISO9141", r, lastErr());
    chClose();
    return 0;
  }
  return 1;
}

static void kTune(const unsigned char *d, int n, int got) {
  unsigned key = n >= 2 ? ((unsigned)d[0] << 8 | d[1]) : (n == 1 ? (unsigned)d[0] << 8 : 0);
  int known = (kKnown[key >> 3] >> (key & 7)) & 1;
  if (got > 0) {
    kKnown[key >> 3] |= (unsigned char)(1 << (key & 7));
    kStatN++;
    if (!kLock && ++kOkRun >= 40 && kGap > kGapFloor) {   // ตอบครบ 40 ครั้งติด → ลองเร็วขึ้น
      kGap = kGap - 8 < kGapFloor ? kGapFloor : kGap - 8;
      kOkRun = 0;
      logf_("K gap -> %d ms", kGap);
    }
  } else if (known) {
    kOkRun = 0;
    if (!kLock && kGap < 55) {
      kGapFloor = kGap + 8 > 55 ? 55 : kGap + 8;   // เร็วเกินที่กล่องรับไหว → ล็อกไว้เหนือค่านี้
      kGap = kGapFloor;
      logf_("K gap back to %d ms (ECU missed a reply)", kGap);
    }
  }
  if (now() - kStatT >= 15000) {
    if (kStatT) logf_("K rate %.1f req/s · gap %d ms", kStatN * 1000.0 / (double)(now() - kStatT), kGap);
    kStatT = now();
    kStatN = 0;
  }
}

static int kReq(const unsigned char *d, int n, int maxResp) {
  PASSTHRU_MSG m;
  memset(&m, 0, sizeof(m));
  m.ProtocolID = chProto;
  if (chProto == P_ISO14230) {
    m.Data[0] = (unsigned char)(0xC0 | n);
    m.Data[1] = 0x33;
  } else {
    m.Data[0] = 0x68;
    m.Data[1] = 0x6A;
  }
  m.Data[2] = 0xF1;
  memcpy(m.Data + 3, d, n);
  m.DataSize = 3 + n;
  DWORD gap = now() - kLast;
  if (gap < (DWORD)kGap) Sleep(kGap - gap);
  pIoctl(ch, IO_CLEAR_RX, NULL, NULL);
  unsigned long c = 1;
  long r = pWrite(ch, &m, &c, 300);
  if (r != 0) {
    logf_("K write failed: %ld %s", r, lastErr());
    Sleep(80);
    c = 1;
    r = pWrite(ch, &m, &c, 300);
    if (r != 0) return r == 0x0E ? -1 : 0;   // เขียนไม่ผ่านชั่วคราว = ถือว่าไม่ตอบ (ไม่ต้องปิดสายแล้วหาโปรโตคอลใหม่)
  }
  if (vlog) logf_("K sent %d bytes", n);
  int got = 0, kSeen = 0;
  DWORD end = now() + 400;
  while ((long)(end - now()) > 0) {
    PASSTHRU_MSG in;
    unsigned long k = 1;
    r = pRead(ch, &in, &k, 20);
    if (r == 0x0E) return -1;
    if (k == 0 || (r != 0 && r != 0x10 && r != 0x09)) continue;
    if (vlog && kSeen++ < 8)
      logf_("  K rx status %lX size %lu: %02X %02X %02X %02X %02X %02X", in.RxStatus, in.DataSize, in.Data[0], in.Data[1], in.Data[2], in.Data[3], in.Data[4],
            in.Data[5]);
    if (in.RxStatus & (RX_TX_MSG | RX_START | RX_TX_DONE)) continue;
    const unsigned char *b = in.Data;
    int bn = (int)in.DataSize, hl, ln;
    if (bn < 4) continue;
    if (chProto == P_ISO14230) {
      hl = 1 + ((b[0] & 0x80) ? 2 : 0);
      ln = b[0] & 0x3F;
      if (ln == 0) ln = b[hl++];
      if (hl + ln > bn) ln = bn - hl;
    } else {
      hl = 3;
      ln = bn - 3;
      // ไดรเวอร์บางยี่ห้อส่ง checksum ติดมา บางยี่ห้อตัดให้ (Tactrix ตัดให้) → ดูจากคำตอบ 41 00 (ยาวตายตัว 6 ไบต์) ครั้งแรก
      if (kCks < 0 && bn >= 9 && b[3] == 0x41 && b[4] == 0x00) kCks = (bn == 3 + 6 + 1);
      if (kCks > 0) ln--;
    }
    if (ln <= 0) continue;
    const unsigned char *pl = b + hl;
    if (ln == n && memcmp(pl, d, n) == 0) continue;   // เสียงสะท้อนของคำขอเอง
    if (ln >= 3 && pl[0] == 0x7F && pl[2] == 0x78) {
      end = now() + 5000;
      continue;
    }
    kLast = now();
    outLine(pl, ln);
    got++;
    if (maxResp > 0 && got >= maxResp) break;
    end = now() + 80;   // K-Line: กล่องอาจตอบหลายข้อความ (เช่น DTC) รอเว้นช่วงสั้น ๆ
  }
  return got;
}

// ---------------------------------------------------------------- หาโปรโตคอล (แบบ ATSP0)
static const unsigned char kTest[] = {0x01, 0x00};

// ฟังบัส CAN ดิบ ๆ ครู่หนึ่ง (ไม่ส่งอะไร) → log ว่ามีเฟรมวิ่งไหม = สาย/ความเร็วถูกหรือเปล่า
// แอปปิด/สั่งเลิกแล้ว (stdin ถูกปิด) → เลิกหาโปรโตคอลกลางคัน แล้วปิดสายให้เรียบร้อย (ไม่ให้สายค้าง)
static int gone(void) {
  DWORD av = 0;
  if (!PeekNamedPipe(GetStdHandle(STD_INPUT_HANDLE), NULL, 0, NULL, &av, NULL)) return GetLastError() == ERROR_BROKEN_PIPE;
  return 0;
}

static void sniff(unsigned long baud) {
  chClose();
  unsigned long c2;
  long r = pConnect(dev, 5 /* CAN */, F_CAN_BOTH, baud, &c2);
  if (r != 0) r = pConnect(dev, 5, 0, baud, &c2);
  if (r != 0) {
    logf_("sniff: connect CAN %lu failed: %ld %s", baud, r, lastErr());
    return;
  }
  PASSTHRU_MSG m, p;
  memset(&m, 0, sizeof(m));
  m.ProtocolID = 5;
  m.DataSize = 4;
  p = m;
  unsigned long id;
  r = pStartF(c2, PASS_FILTER, &m, &p, NULL, &id);
  if (r != 0) logf_("sniff: filter failed: %ld %s", r, lastErr());
  int cnt = 0;
  char ids[160] = {0};
  DWORD end = now() + 600;
  while ((long)(end - now()) > 0) {
    PASSTHRU_MSG in;
    unsigned long k = 1;
    pRead(c2, &in, &k, 20);
    if (k == 0 || in.DataSize < 4) continue;
    if (cnt++ < 8) {
      size_t l = strlen(ids);
      if (l < sizeof(ids) - 12) sprintf(ids + l, " %lX", ((unsigned long)in.Data[0] << 24) | ((unsigned long)in.Data[1] << 16) | ((unsigned long)in.Data[2] << 8) | in.Data[3]);
    }
  }
  pDisconnect(c2);
  logf_("sniff CAN %lu: %d frames in 0.6s%s%s", baud, cnt, cnt ? " ids" : " (bus silent / wrong speed / ignition off?)", ids);
}

// ID กล่องเครื่องที่ถามตรง (ค่าเริ่มต้น 7E0 / 18DA10F1) · บางรถ (เช่น Honda เกียร์ออโต้บางรุ่น)
//  กล่องไม่ตอบที่ 7E0 แต่ตอบเมื่อถามแบบ "ทุกกล่อง" (7DF / 18DB33F1) → หา ID ที่ตอบจริงแล้วใช้ตัวนั้น
static unsigned long eng11 = 0x7E0, eng29 = 0x18DA10F1UL;

// ถามแบบทุกกล่องผ่านช่อง CAN ดิบ (ไม่ต้องมีตัวกรอง flow control) · คืน 11 / 29 = เจอ (ตั้ง eng11 / eng29 แล้ว) · 0 = ไม่มีใครตอบ
static int discover(unsigned long baud) {
  chClose();
  unsigned long c2;
  long r = pConnect(dev, 5 /* CAN */, F_CAN_BOTH, baud, &c2);
  int both = r == 0;
  if (r != 0) r = pConnect(dev, 5, 0, baud, &c2);
  if (r != 0) {
    logf_("discover: connect CAN %lu failed: %ld %s", baud, r, lastErr());
    return 0;
  }
  PASSTHRU_MSG m, p;
  memset(&m, 0, sizeof(m));
  m.ProtocolID = 5;
  m.DataSize = 4;
  p = m;
  unsigned long fid;
  pStartF(c2, PASS_FILTER, &m, &p, NULL, &fid);
  int found = 0;
  for (int pass = 0; pass < 2 && !found; pass++) {
    int is29 = pass == 1;
    if (is29 && !both) break;
    PASSTHRU_MSG t;
    memset(&t, 0, sizeof(t));
    t.ProtocolID = 5;
    t.TxFlags = is29 ? F_CAN_29BIT : 0;
    putId(t.Data, is29 ? 0x18DB33F1UL : 0x7DF);
    const unsigned char q[8] = {0x02, 0x01, 0x00, 0x55, 0x55, 0x55, 0x55, 0x55};
    memcpy(t.Data + 4, q, 8);
    t.DataSize = 12;
    unsigned long c = 1;
    pIoctl(c2, IO_CLEAR_RX, NULL, NULL);
    r = pWrite(c2, &t, &c, 200);
    logf_("discover: ask all %s -> %ld", is29 ? "18DB33F1" : "7DF", r);
    // รถ Honda 29 บิตรุ่นใหม่: หลายกล่องตอบ 01 พร้อมกัน (EF / 01 / 02 / 06 / 07 / 10 / 1E) และกล่องอื่นมักตอบก่อน
    //  → รอฟังให้ครบ แล้วเลือกกล่องเครื่อง (7E8 / 18DAF110) ก่อน · ไม่มีค่อยใช้กล่องแรกที่ตอบ
    unsigned long first = 0, best = 0;
    DWORD end = now() + 400;
    while ((long)(end - now()) > 0) {
      PASSTHRU_MSG in;
      unsigned long k = 1;
      pRead(c2, &in, &k, 20);
      if (k == 0 || in.DataSize < 6 || (in.RxStatus & RX_TX_MSG)) continue;
      unsigned long id = ((unsigned long)in.Data[0] << 24) | ((unsigned long)in.Data[1] << 16) | ((unsigned long)in.Data[2] << 8) | in.Data[3];
      if (in.Data[5] != 0x41) continue;   // ต้องเป็นคำตอบ 41 00
      int ok = is29 ? (id & 0x1FFFFF00UL) == 0x18DAF100UL : (id >= 0x7E8 && id <= 0x7EF);
      if (!ok) continue;
      logf_("discover: reply from %08lX", id);
      if (!first) first = id;
      if (id == (is29 ? 0x18DAF110UL : 0x7E8UL)) {
        best = id;
        break;
      }
    }
    if (!best) best = first;
    if (best && !is29) {
      eng11 = best - 8;
      logf_("discover: engine answers at %lX (ask %lX)", best, eng11);
      found = 11;
    } else if (best) {
      eng29 = 0x18DA00F1UL | ((best & 0xFF) << 8);
      logf_("discover: engine answers at %08lX (ask %08lX)", best, eng29);
      found = 29;
    }
  }
  pDisconnect(c2);
  return found;
}

static int detect2(int sp);
static int detect(int sp) {
  vlog = 1;
  int ok = detect2(sp);
  vlog = 0;
  if (ok) {
    vlogLeft = 40;
    kLast = now();
  }
  return ok;
}

static int detect2(int sp) {
  // ลองตามลำดับ: CAN 500k 11 บิต → 29 บิต → CAN 250k → KWP fast → ISO9141
  struct { int dpn; unsigned long baud; int is29; } can[] = {{6, 500000, 0}, {7, 500000, 1}, {8, 250000, 0}, {9, 250000, 1}};
  for (int i = 0; i < 4; i++) {
    if (gone()) return 0;
    if (sp && sp != can[i].dpn) continue;
    if (!chOpen || chProto != P_ISO15765 || chBaud != can[i].baud) {
      if (!canOpenBest(can[i].baud, can[i].is29)) {
        logf_("connect CAN %lu failed: %s", can[i].baud, lastErr());
        continue;
      }
    }
    unsigned long tx = can[i].is29 ? eng29 : eng11;
    outN = 0;
    int r = canReq(tx, can[i].is29, kTest, 2, 1, 500);
    if (r <= 0 && (chFlags & F_CAN_BOTH)) {
      // บางไดรเวอร์รับ CAN_ID_BOTH แต่ส่ง/รับไม่ได้จริง → เปิดแบบ ID เดียวแล้วลองซ้ำ
      if (canOpen(can[i].baud, can[i].is29 ? F_CAN_29BIT : 0)) r = canReq(tx, can[i].is29, kTest, 2, 1, 500);
    }
    outN = 0;
    out[0] = 0;
    if (r > 0) {
      dpn = can[i].dpn;
      logf_("found CAN dpn %d", dpn);
      return 1;
    }
  }
  // กล่องเครื่องไม่ตอบที่ ID มาตรฐาน → ถามทุกกล่องหา ID ที่ตอบจริง แล้วลองอีกครั้ง
  for (int b = 0; b < 2; b++) {
    if (gone()) return 0;
    unsigned long baud = b ? 250000 : 500000;
    if (sp && sp != (b ? 8 : 6) && sp != (b ? 9 : 7)) continue;
    int f = discover(baud);
    if (!f) continue;
    int is29 = f == 29;
    if (!canOpenBest(baud, is29)) continue;
    outN = 0;
    int r = canReq(is29 ? eng29 : eng11, is29, kTest, 2, 1, 500);
    outN = 0;
    out[0] = 0;
    if (r > 0) {
      dpn = b ? (is29 ? 9 : 8) : (is29 ? 7 : 6);
      logf_("found CAN dpn %d (engine %08lX)", dpn, is29 ? eng29 : eng11);
      return 1;
    }
  }
  sniff(500000);
  // K-Line: KWP fast init → 5 baud (ดู keybyte: 8F = KWP ต้องใช้ช่อง ISO14230 · อื่น ๆ = ISO9141)
  for (int i = 0; i < 2; i++) {
    if (gone()) return 0;
    int k;
    if (i == 0) {
      if (sp && sp != 5) continue;
      if (!kOpen(P_ISO14230, 0)) continue;
      k = 5;
    } else {
      if (sp && sp != 3 && sp != 4) continue;
      if (!kOpen(P_ISO9141, 1)) continue;
      k = 3;
      if (kb2 == 0x8F && !gone()) {   // กล่องบอกว่าเป็น KWP2000 → เปิดช่อง ISO14230 แล้ว init ใหม่
        if (!kOpen(P_ISO14230, 1)) continue;
        k = 4;
      }
    }
    outN = 0;
    int r = kReq(kTest, 2, 1);
    if (r <= 0) {
      Sleep(60);
      r = kReq(kTest, 2, 1);
    }
    outN = 0;
    out[0] = 0;
    if (r > 0) {
      dpn = k;
      logf_("found K dpn %d", dpn);
      return 1;
    }
    logf_("K dpn %d: init ok but no answer to 0100", k);
  }
  chClose();
  dpn = 0;
  return 0;
}

static int isCan(void) { return dpn >= 6; }

static int spWant = 0;

// ---------------------------------------------------------------- คำสั่ง
static int hexv(char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}

static void doObd2(const char *s);
static void doObd(const char *s) {
  int was = vlog;
  if ((vlogLeft > 0 || vAll) && chOpen) {
    if (vlogLeft > 0) vlogLeft--;
    vlog = 1;
    logf_("req %s", s);
  }
  doObd2(s);
  if (vlog && !was) {
    if (outN > 0) logf_("  -> %.*s", outN > 60 ? 60 : outN, out);
    vlog = 0;
  }
}

static void doObd2(const char *s) {
  int L = (int)strlen(s), maxResp = 0;
  if (L % 2) {   // ตัวเลขท้ายคี่ = จำนวนคำตอบที่รอ (แบบ ELM)
    maxResp = hexv(s[L - 1]);
    L--;
  }
  unsigned char d[64];
  int n = 0;
  for (int i = 0; i + 1 < L && n < (int)sizeof(d); i += 2) {
    int a = hexv(s[i]), b = hexv(s[i + 1]);
    if (a < 0 || b < 0) {
      outStr("?");
      return;
    }
    d[n++] = (unsigned char)(a * 16 + b);
  }
  if (n == 0) {
    outStr("?");
    return;
  }
  // กันคำสั่งเขียน/แฟลช: ให้ผ่านเฉพาะบริการอ่าน
  //  01-0A = OBD · 21/22 = อ่านค่า (Toyota/Honda) · 19 = อ่าน DTC (UDS) · 1A = อ่าน ID · 3E = tester present
  unsigned char sid = d[0];
  if (!((sid >= 0x01 && sid <= 0x0A) || sid == 0x21 || sid == 0x22 || sid == 0x19 || sid == 0x1A || sid == 0x3E)) {
    logf_("blocked service %02X (read-only)", sid);
    outStr("?");
    return;
  }
  if (!chOpen || dpn == 0) {
    if (!detect(spWant)) {
      outStr("UNABLE TO CONNECT");
      return;
    }
  }
  int r;
  if (isCan()) {
    unsigned long tx = hdrTx;
    int is29 = hdr29;
    if (tx == 0) {
      int d29 = (dpn == 7 || dpn == 9);
      tx = d29 ? eng29 : eng11;
      is29 = d29;
    }
    r = canReq(tx, is29, d, n, maxResp > 0 ? maxResp : 1, 300);
  } else {
    // กล่องปิดการคุยเองถ้าไม่มีใครถามเกิน 5 วิ (P3max) → init ใหม่ก่อนถาม
    //  ค่าที่กล่องไม่รองรับ (เงียบ) ไม่ใช่เหตุให้ init ใหม่ — init แบบ 5 baud ใช้ ~3 วิ ถ้าทำบ่อยแอปจะรอจนหมดเวลา
    if (now() - kLast > 4500) {
      logf_("K re-init (idle %lu ms)", (unsigned long)(now() - kLast));
      if (!kOpen(dpn == 3 ? P_ISO9141 : P_ISO14230, dpn != 5)) {
        outStr("NO DATA");
        return;
      }
      kLast = now();
    }
    r = kReq(d, n, maxResp);
    if (r >= 0) kTune(d, n, r);
    if (r == 0 && ++kFails >= 6) {
      // เงียบติดกันหลายค่า = กล่องเลิกคุยแล้ว → ครั้งหน้า init ใหม่
      kFails = 0;
      kLast = 0;
    } else if (r > 0) {
      kFails = 0;
    }
  }
  if (r < 0) {
    outStr("CAN ERROR");
    chClose();
    dpn = 0;
  } else if (r == 0) {
    outStr("NO DATA");
  }
}

static void doAt(const char *s) {
  const char *a = s + 2;
  if (!strcmp(a, "Z") || !strcmp(a, "WS") || !strcmp(a, "D")) {
    chClose();
    dpn = 0;
    hdrTx = 0;
    hdr29 = 0;
    cp = 0x18;
    outStr("");
    outStr("ELM327 v1.5 (J2534)");
    return;
  }
  if (!strcmp(a, "I")) {
    outStr("ELM327 v1.5 (J2534)");
    return;
  }
  if (!strcmp(a, "RV")) {
    unsigned long mv = 0;
    if (pIoctl(dev, IO_READ_VBATT, NULL, &mv) == 0 && mv > 0) {
      char b[32];
      sprintf(b, "%.1fV", mv / 1000.0);
      outStr(b);
    } else {
      outStr("?");
    }
    return;
  }
  if (!strcmp(a, "DPN")) {
    char b[8];
    sprintf(b, "A%X", dpn);
    outStr(b);
    return;
  }
  if (!strcmp(a, "DP")) {
    const char *n = "AUTO";
    switch (dpn) {
      case 3: n = "AUTO, ISO 9141-2"; break;
      case 4: n = "AUTO, ISO 14230-4 (KWP 5BAUD)"; break;
      case 5: n = "AUTO, ISO 14230-4 (KWP FAST)"; break;
      case 6: n = "AUTO, ISO 15765-4 (CAN 11/500)"; break;
      case 7: n = "AUTO, ISO 15765-4 (CAN 29/500)"; break;
      case 8: n = "AUTO, ISO 15765-4 (CAN 11/250)"; break;
      case 9: n = "AUTO, ISO 15765-4 (CAN 29/250)"; break;
    }
    outStr(n);
    return;
  }
  if (!strncmp(a, "SH", 2)) {
    const char *h = a + 2;
    int l = (int)strlen(h);
    unsigned long v = strtoul(h, NULL, 16);
    if (l == 3) {
      hdrTx = (v == 0x7DF) ? 0 : v;   // 7DF (ถามทุกกล่อง) → ถามกล่องเครื่องตรง ๆ
      hdr29 = 0;
    } else if (l == 6) {
      hdrTx = ((unsigned long)cp << 24) | v;
      hdr29 = 1;
    } else if (l == 8) {
      hdrTx = v;
      hdr29 = 1;
    } else {
      outStr("?");
      return;
    }
    outStr("OK");
    return;
  }
  if (!strncmp(a, "CP", 2)) {
    cp = (unsigned)strtoul(a + 2, NULL, 16) & 0x1F;
    if (hdr29) hdrTx = ((unsigned long)cp << 24) | (hdrTx & 0xFFFFFF);
    outStr("OK");
    return;
  }
  if (!strncmp(a, "SP", 2) || !strncmp(a, "TP", 2)) {
    const char *p = a + 2;
    if (*p == 'A') p++;
    int w = hexv(*p);
    if (w < 0) w = 0;
    if (w != spWant) {
      spWant = w;
      chClose();
      dpn = 0;
    }
    outStr("OK");
    return;
  }
  outStr("OK");   // ATE0 / ATL0 / ATS0 / ATH0 / ATAT1 ...
}

static void handle(char *line) {
  char s[256];
  int n = 0;
  for (char *p = line; *p && n < (int)sizeof(s) - 1; p++)
    if (!isspace((unsigned char)*p)) s[n++] = (char)toupper((unsigned char)*p);
  s[n] = 0;
  outN = 0;
  out[0] = 0;
  if (n == 0) {
    // ว่าง = ไม่ทำอะไร
  } else if (n >= 2 && s[0] == 'A' && s[1] == 'T') {
    doAt(s);
  } else {
    doObd(s);
  }
  fwrite(out, 1, outN, stdout);
  fputs("\r>", stdout);
  fflush(stdout);
}

// ---------------------------------------------------------------- ดักฟังบัส CAN (--capture <baud>)
//  ไม่ส่งข้อความใด ๆ ออกบัส: เปิดช่อง CAN ดิบ + ตัวกรองรับทุก ID แล้วพิมพ์ทุกเฟรมทาง stdout จนแอปปิด stdin
//  (สาย J2534 ตามมาตรฐานไม่มีโหมดฟังอย่างเดียว → ตัวสายตอบ ACK เหมือนกล่องอื่นในรถ · ต้องตั้งความเร็วให้ถูก)
//  บรรทัด: ms<SP>ID(hex)<SP>29บิต(0/1)<SP>ข้อมูล(hex)
static int capture(unsigned long baud) {
  unsigned long c2;
  long r = pConnect(dev, 5 /* CAN */, F_CAN_BOTH, baud, &c2);
  int both = r == 0;
  if (r != 0) r = pConnect(dev, 5, 0, baud, &c2);
  if (r != 0) {
    logf_("ERR: capture: connect CAN %lu failed: %ld %s", baud, r, lastErr());
    return 4;
  }
  for (int t = 0; t < 2; t++) {   // รับทุก ID ทั้ง 11 บิต และ 29 บิต
    if (t == 1 && !both) break;
    PASSTHRU_MSG m, p;
    memset(&m, 0, sizeof(m));
    m.ProtocolID = 5;
    m.TxFlags = t ? F_CAN_29BIT : 0;
    m.DataSize = 4;
    p = m;
    unsigned long fid;
    r = pStartF(c2, PASS_FILTER, &m, &p, NULL, &fid);
    if (r != 0) logf_("capture: filter %d failed: %ld %s", t, r, lastErr());
  }
  logf_("capture: CAN %lu%s · listening (no transmit)", baud, both ? " 11+29 bit" : " 11 bit only");
  printf("BAUD %lu\n", baud);
  fflush(stdout);
  DWORD t0 = now(), lastFlush = now();
  static PASSTHRU_MSG in[32];
  unsigned long total = 0;
  while (!gone()) {
    unsigned long k = 32;
    r = pRead(c2, in, &k, 20);
    if (r == 0x0E) {   // ERR_DEVICE_NOT_CONNECTED
      logf_("ERR: capture: device not connected");
      break;
    }
    for (unsigned long i = 0; i < k; i++) {
      PASSTHRU_MSG *f = &in[i];
      if (f->DataSize < 4 || (f->RxStatus & (RX_TX_MSG | RX_START | RX_TX_DONE))) continue;
      unsigned long id = ((unsigned long)f->Data[0] << 24) | ((unsigned long)f->Data[1] << 16) | ((unsigned long)f->Data[2] << 8) | f->Data[3];
      int ext = (f->RxStatus & F_CAN_29BIT) != 0 || id > 0x7FF;
      char hx[17];
      int n = (int)f->DataSize - 4;
      if (n > 8) n = 8;
      for (int j = 0; j < n; j++) sprintf(hx + j * 2, "%02X", f->Data[4 + j]);
      hx[n * 2] = 0;
      printf("%lu %lX %d %s\n", (unsigned long)(now() - t0), id, ext, hx);
      total++;
    }
    if (now() - lastFlush > 30) {
      fflush(stdout);
      lastFlush = now();
    }
  }
  fflush(stdout);
  pDisconnect(c2);
  logf_("capture: stop (%lu frames)", total);
  return 0;
}

// ---------------------------------------------------------------- main
static unsigned long capBaud = 0;   // --capture <baud>: โหมดดักฟังบัส

int main(int argc, char **argv) {
  timeBeginPeriod(1);   // Sleep/จับเวลาละเอียด 1 ms (ค่าปกติของ Windows ~15 ms → ช่วงเว้น K-Line คลาดมาก)
  _setmode(_fileno(stdin), _O_BINARY);
  _setmode(_fileno(stdout), _O_BINARY);
  Dev devs[16];
  int nd = listDevs(devs, 16);
  const char *dll = NULL;
  for (int i = 1; i < argc; i++) {
    if (!strcmp(argv[i], "--list")) {
      for (int k = 0; k < nd; k++) printf("%s\t%s\t%s\n", devs[k].name, devs[k].vendor, devs[k].dll);
      return 0;
    }
    if (!strcmp(argv[i], "--dll") && i + 1 < argc) dll = argv[++i];
    else if (!strcmp(argv[i], "--capture") && i + 1 < argc) capBaud = strtoul(argv[++i], NULL, 10);
    else if (!strcmp(argv[i], "--verbose")) vAll = 1;
    else if (!strcmp(argv[i], "--kgap") && i + 1 < argc) {
      int g = atoi(argv[++i]);
      if (g >= 5 && g <= 200) {
        kGap = kGapFloor = g;
        kLock = 1;
      }
    }
  }
  if (!dll || !*dll) {
    for (int k = 0; k < nd && !dll; k++)
      if (hasWord(devs[k].name, "openport") || hasWord(devs[k].name, "tactrix") || hasWord(devs[k].dll, "op20")) dll = devs[k].dll;
    if (!dll && nd > 0) dll = devs[0].dll;
  }
  if (!dll) {
    logf_("ERR: no J2534 driver installed (install the Tactrix OpenPort 2.0 driver)");
    return 2;
  }
  HMODULE h = LoadLibraryA(dll);
  if (!h) {
    logf_("ERR: cannot load %s (error %lu)", dll, GetLastError());
    return 2;
  }
  pOpen = (T_OPEN)GetProcAddress(h, "PassThruOpen");
  pClose = (T_CLOSE)GetProcAddress(h, "PassThruClose");
  pConnect = (T_CONNECT)GetProcAddress(h, "PassThruConnect");
  pDisconnect = (T_DISCONNECT)GetProcAddress(h, "PassThruDisconnect");
  pRead = (T_RW)GetProcAddress(h, "PassThruReadMsgs");
  pWrite = (T_RW)GetProcAddress(h, "PassThruWriteMsgs");
  pStartF = (T_STARTF)GetProcAddress(h, "PassThruStartMsgFilter");
  pStopF = (T_STOPF)GetProcAddress(h, "PassThruStopMsgFilter");
  pIoctl = (T_IOCTL)GetProcAddress(h, "PassThruIoctl");
  pVer = (T_VER)GetProcAddress(h, "PassThruReadVersion");
  pErr = (T_ERR)GetProcAddress(h, "PassThruGetLastError");
  if (!pOpen || !pClose || !pConnect || !pDisconnect || !pRead || !pWrite || !pStartF || !pStopF || !pIoctl) {
    logf_("ERR: %s is not a J2534 04.04 driver", dll);
    return 2;
  }
  long r = pOpen(NULL, &dev);
  if (r != 0) {
    logf_("ERR: cannot open the J2534 device (plugged in?): %ld %s", r, lastErr());
    return 3;
  }
  if (pVer) {
    char fw[96] = {0}, dl[96] = {0}, api[96] = {0};
    if (pVer(dev, fw, dl, api) == 0) logf_("device fw %s · dll %s · api %s", fw, dl, api);
  }
  logf_("ready: %s", dll);
  if (capBaud) {
    int rc = capture(capBaud);
    pClose(dev);
    return rc;
  }

  char line[512];
  int n = 0;
  for (;;) {
    int c = getchar();
    if (c == EOF) break;
    if (c == '\r' || c == '\n') {
      if (n == 0) continue;
      line[n] = 0;
      handle(line);
      n = 0;
    } else if (n < (int)sizeof(line) - 1) {
      line[n++] = (char)c;
    }
  }
  chClose();
  pClose(dev);
  return 0;
}
