// j2534log.dll — ตัวบันทึก J2534 (32 บิต) สำหรับ Didislivelog_T
//  โปรแกรมวิเคราะห์ (เช่น Techstream) เลือก "Didis J2534 Logger" เป็นสาย → DLL นี้ส่งต่อทุกคำสั่งไปที่ไดรเวอร์สายจริงตามเดิม
//  แล้วจดข้อความที่ส่ง (TX) / ได้รับ (RX) ลงไฟล์ พร้อมเวลา — ไม่สร้าง ไม่แก้ ไม่บล็อกคำสั่งใด ๆ (ส่งผ่านอย่างเดียว)
//  ค่าตั้ง: j2534log.ini ข้าง DLL
//     dll=<path ไดรเวอร์สายจริง>     logdir=<โฟลเดอร์เก็บไฟล์บันทึก>
//  ไฟล์บันทึก: ts_YYYYMMDD_HHMMSS.j2l (ข้อความ) บรรทัดละ 1 ข้อความ:  ms<TAB>TX|RX<TAB>protocol<TAB>rxstatus<TAB>hex
//  สร้าง: cl /O2 /MT /LD j2534log.c j2534log.def advapi32.lib   (Visual Studio แบบ x86)
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <string.h>

typedef struct {
  unsigned long ProtocolID, RxStatus, TxFlags, Timestamp, DataSize, ExtraDataIndex;
  unsigned char Data[4128];
} PASSTHRU_MSG;

#define ERR_NOT_SUPPORTED 0x01
#define ERR_FAILED 0x07
#define ERR_DEVICE_NOT_CONNECTED 0x08

typedef long(WINAPI *T_OPEN)(void *, unsigned long *);
typedef long(WINAPI *T_CLOSE)(unsigned long);
typedef long(WINAPI *T_CONNECT)(unsigned long, unsigned long, unsigned long, unsigned long, unsigned long *);
typedef long(WINAPI *T_DISCONNECT)(unsigned long);
typedef long(WINAPI *T_RW)(unsigned long, PASSTHRU_MSG *, unsigned long *, unsigned long);
typedef long(WINAPI *T_STARTP)(unsigned long, PASSTHRU_MSG *, unsigned long *, unsigned long);
typedef long(WINAPI *T_STOPP)(unsigned long, unsigned long);
typedef long(WINAPI *T_STARTF)(unsigned long, unsigned long, PASSTHRU_MSG *, PASSTHRU_MSG *, PASSTHRU_MSG *, unsigned long *);
typedef long(WINAPI *T_STOPF)(unsigned long, unsigned long);
typedef long(WINAPI *T_VOLT)(unsigned long, unsigned long, unsigned long);
typedef long(WINAPI *T_VER)(unsigned long, char *, char *, char *);
typedef long(WINAPI *T_ERR)(char *);
typedef long(WINAPI *T_IOCTL)(unsigned long, unsigned long, void *, void *);

static HMODULE real;
static T_OPEN pOpen;
static T_CLOSE pClose;
static T_CONNECT pConnect;
static T_DISCONNECT pDisconnect;
static T_RW pRead, pWrite;
static T_STARTP pStartP;
static T_STOPP pStopP;
static T_STARTF pStartF;
static T_STOPF pStopF;
static T_VOLT pVolt;
static T_VER pVer;
static T_ERR pErr;
static T_IOCTL pIoctl;

static FILE *lf;
static CRITICAL_SECTION cs;
static LARGE_INTEGER qf, q0;
static char myErr[80] = "";

static void dirOf(char *p) {
  char *s = strrchr(p, '\\');
  if (s) s[1] = 0;
}

static void iniGet(const char *ini, const char *key, char *out, int cap) {
  out[0] = 0;
  FILE *f = fopen(ini, "r");
  if (!f) return;
  char line[600];
  size_t kl = strlen(key);
  while (fgets(line, sizeof line, f)) {
    if (strncmp(line, key, kl) == 0 && line[kl] == '=') {
      char *v = line + kl + 1;
      v[strcspn(v, "\r\n")] = 0;
      strncpy(out, v, cap - 1);
      out[cap - 1] = 0;
      break;
    }
  }
  fclose(f);
}

static int loadReal(void) {
  if (real) return 1;
  char me[MAX_PATH], ini[MAX_PATH], dll[MAX_PATH], dir[MAX_PATH];
  HMODULE self = NULL;
  GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCSTR)&loadReal, &self);
  GetModuleFileNameA(self, me, MAX_PATH);
  strcpy(ini, me);
  dirOf(ini);
  strcat(ini, "j2534log.ini");
  iniGet(ini, "dll", dll, MAX_PATH);
  iniGet(ini, "logdir", dir, MAX_PATH);
  if (!dll[0]) { strcpy(myErr, "j2534log: no real driver set (j2534log.ini)"); return 0; }
  real = LoadLibraryA(dll);
  if (!real) { strcpy(myErr, "j2534log: cannot load real driver"); return 0; }
#define G(v, t, n) v = (t)GetProcAddress(real, n)
  G(pOpen, T_OPEN, "PassThruOpen");
  G(pClose, T_CLOSE, "PassThruClose");
  G(pConnect, T_CONNECT, "PassThruConnect");
  G(pDisconnect, T_DISCONNECT, "PassThruDisconnect");
  G(pRead, T_RW, "PassThruReadMsgs");
  G(pWrite, T_RW, "PassThruWriteMsgs");
  G(pStartP, T_STARTP, "PassThruStartPeriodicMsg");
  G(pStopP, T_STOPP, "PassThruStopPeriodicMsg");
  G(pStartF, T_STARTF, "PassThruStartMsgFilter");
  G(pStopF, T_STOPF, "PassThruStopMsgFilter");
  G(pVolt, T_VOLT, "PassThruSetProgrammingVoltage");
  G(pVer, T_VER, "PassThruReadVersion");
  G(pErr, T_ERR, "PassThruGetLastError");
  G(pIoctl, T_IOCTL, "PassThruIoctl");
  if (dir[0]) {
    SYSTEMTIME t;
    GetLocalTime(&t);
    char fn[MAX_PATH + 40];
    CreateDirectoryA(dir, NULL);
    snprintf(fn, sizeof fn, "%s\\ts_%04d%02d%02d_%02d%02d%02d.j2l", dir, t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond);
    lf = fopen(fn, "w");
    if (lf) {
      fprintf(lf, "# Didis J2534 Logger · start %04d-%02d-%02dT%02d:%02d:%02d.%03d · driver %s\n", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute,
              t.wSecond, t.wMilliseconds, dll);
      fflush(lf);
    }
  }
  QueryPerformanceFrequency(&qf);
  QueryPerformanceCounter(&q0);
  return 1;
}

static void logMsg(const char *dirn, const PASSTHRU_MSG *m) {
  if (!lf || !m) return;
  LARGE_INTEGER q;
  QueryPerformanceCounter(&q);
  double ms = (double)(q.QuadPart - q0.QuadPart) * 1000.0 / (double)qf.QuadPart;
  unsigned long n = m->DataSize > 4128 ? 4128 : m->DataSize;
  EnterCriticalSection(&cs);
  fprintf(lf, "%.1f\t%s\t%lu\t%lX\t", ms, dirn, m->ProtocolID, m->RxStatus);
  for (unsigned long i = 0; i < n; i++) fprintf(lf, "%02X", m->Data[i]);
  fputc('\n', lf);
  LeaveCriticalSection(&cs);
}

static void logNote(const char *s) {
  if (!lf) return;
  EnterCriticalSection(&cs);
  fprintf(lf, "# %s\n", s);
  fflush(lf);
  LeaveCriticalSection(&cs);
}

BOOL WINAPI DllMain(HINSTANCE h, DWORD r, LPVOID x) {
  (void)h;
  (void)x;
  if (r == DLL_PROCESS_ATTACH) InitializeCriticalSection(&cs);
  if (r == DLL_PROCESS_DETACH) {
    if (lf) { fclose(lf); lf = NULL; }
    DeleteCriticalSection(&cs);
  }
  return TRUE;
}

long WINAPI PassThruOpen(void *name, unsigned long *dev) {
  if (!loadReal() || !pOpen) return ERR_DEVICE_NOT_CONNECTED;
  long r = pOpen(name, dev);
  logNote(r == 0 ? "open" : "open failed");
  return r;
}
long WINAPI PassThruClose(unsigned long dev) {
  if (!pClose) return ERR_NOT_SUPPORTED;
  logNote("close");
  if (lf) fflush(lf);
  return pClose(dev);
}
long WINAPI PassThruConnect(unsigned long dev, unsigned long proto, unsigned long flags, unsigned long baud, unsigned long *ch) {
  if (!loadReal() || !pConnect) return ERR_DEVICE_NOT_CONNECTED;
  long r = pConnect(dev, proto, flags, baud, ch);
  char b[96];
  snprintf(b, sizeof b, "connect proto %lu flags %lX baud %lu -> %ld ch %lu", proto, flags, baud, r, ch ? *ch : 0);
  logNote(b);
  return r;
}
long WINAPI PassThruDisconnect(unsigned long ch) {
  if (!pDisconnect) return ERR_NOT_SUPPORTED;
  logNote("disconnect");
  return pDisconnect(ch);
}
long WINAPI PassThruReadMsgs(unsigned long ch, PASSTHRU_MSG *m, unsigned long *n, unsigned long tmo) {
  if (!pRead) return ERR_NOT_SUPPORTED;
  long r = pRead(ch, m, n, tmo);
  if (n && m) for (unsigned long i = 0; i < *n; i++) logMsg("RX", &m[i]);
  if (lf && n && *n) fflush(lf);
  return r;
}
long WINAPI PassThruWriteMsgs(unsigned long ch, PASSTHRU_MSG *m, unsigned long *n, unsigned long tmo) {
  if (!pWrite) return ERR_NOT_SUPPORTED;
  if (n && m) for (unsigned long i = 0; i < *n; i++) logMsg("TX", &m[i]);
  return pWrite(ch, m, n, tmo);
}
long WINAPI PassThruStartPeriodicMsg(unsigned long ch, PASSTHRU_MSG *m, unsigned long *id, unsigned long ms) {
  if (!pStartP) return ERR_NOT_SUPPORTED;
  logMsg("PER", m);
  return pStartP(ch, m, id, ms);
}
long WINAPI PassThruStopPeriodicMsg(unsigned long ch, unsigned long id) { return pStopP ? pStopP(ch, id) : ERR_NOT_SUPPORTED; }
long WINAPI PassThruStartMsgFilter(unsigned long ch, unsigned long type, PASSTHRU_MSG *mask, PASSTHRU_MSG *pat, PASSTHRU_MSG *fc, unsigned long *id) {
  return pStartF ? pStartF(ch, type, mask, pat, fc, id) : ERR_NOT_SUPPORTED;
}
long WINAPI PassThruStopMsgFilter(unsigned long ch, unsigned long id) { return pStopF ? pStopF(ch, id) : ERR_NOT_SUPPORTED; }
long WINAPI PassThruSetProgrammingVoltage(unsigned long dev, unsigned long pin, unsigned long v) {
  return pVolt ? pVolt(dev, pin, v) : ERR_NOT_SUPPORTED;
}
long WINAPI PassThruReadVersion(unsigned long dev, char *fw, char *dll, char *api) {
  if (!loadReal() || !pVer) return ERR_NOT_SUPPORTED;
  return pVer(dev, fw, dll, api);
}
long WINAPI PassThruGetLastError(char *d) {
  if (!real) {
    if (d) strcpy(d, myErr[0] ? myErr : "j2534log: not loaded");
    return 0;
  }
  return pErr ? pErr(d) : ERR_NOT_SUPPORTED;
}
long WINAPI PassThruIoctl(unsigned long ch, unsigned long id, void *in, void *out) {
  if (!loadReal() || !pIoctl) return ERR_NOT_SUPPORTED;
  return pIoctl(ch, id, in, out);
}
