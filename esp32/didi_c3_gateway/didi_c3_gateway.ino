// didi_c3_gateway — ESP32-C3 Super Mini เสียบช่อง OBD2: อ่านค่าจากรถ (CAN หรือ K-line) แล้วส่งทาง Bluetooth (BLE)
//  ให้จอ ESP32-S3 4.3", จอ CYD 2.8" และแอปบนจอแอนดรอยด์ ต่อพร้อมกันได้ 3 จอ — ไม่ต้องใช้ ELM327 / WiFi
//  ต้องลงไลบรารี "NimBLE-Arduino" (by h2zero, 2.x) · ESP-NOW แบบเดิมยังเปิดได้ (USE_ESPNOW 1)
//
//  บอร์ด: "ESP32C3 Dev Module" · USB CDC On Boot: Enabled (ดูข้อความผ่าน USB ได้) · Partition: Default 4MB
//
//  วงจร (ดูรูปใน README):
//    CAN  : SN65HVD230  CTX → GPIO4 · CRX → GPIO5 · 3V3 · GND · CANH = OBD ขา 6 · CANL = OBD ขา 14 (ไม่ใส่ 120 Ω)
//    K-line: โมดูล K-line ขาออก (สัญญาณจากรถ) → GPIO20 · ขาเข้า (ส่งไปรถ) ← GPIO21 · K = OBD ขา 7
//            ⚠ ถ้าขาออกของโมดูลเป็น 5V ต้องแบ่งแรงดันก่อนเข้า GPIO20 (ขา C3 รับได้ 3.3V)
//    ไฟ   : OBD ขา 16 (12V) → ฟิวส์ → ตัวแปลง 5V → ขา 5V ของ Super Mini · GND = OBD ขา 4 + 5
//
//  ปุ่ม BOOT (GPIO9) กดค้าง 2 วิ = สลับโหมดจำลอง (DEMO) ↔ อ่านจากรถ (จำไว้ข้ามการปิดเปิด)
//  ไฟ LED บนบอร์ด (GPIO8): กระพริบเร็ว = กำลังหารถ · ติดค้าง กระพริบดับสั้น ๆ = ได้ค่าจากรถ · กระพริบช้า = DEMO
#include <Arduino.h>
#include <Preferences.h>
#include <Update.h>
// โค้ดชุดเดียวใช้ได้ 2 บอร์ด:
//  ESP32-C3 SuperMini (Board: ESP32C3 Dev Module) = BLE (+ WiFi)
//  ESP32 รุ่นแรก DevKit / NodeMCU 30 ขา (Board: ESP32 Dev Module · Partition: Minimal SPIFFS 1.9MB APP with OTA)
//    = Bluetooth ธรรมดา + BLE (+ WiFi เปิด/ปิดได้) สำหรับจอแอนดรอยด์จีนที่ไม่มี BLE ให้แอป
// ---- กล่อง ROM Honda OBD1 (CN2 datalog) แทน OBD2 ----
//  1 = บอร์ดนี้ต่อกล่อง ROM (P28/P30 ชิปแล้ว ฯลฯ) ทางช่อง CN2 อย่างเดียว ไม่ต้องมีวงจร K-line / CAN (ดู romcn2.h)
//  ⚠ อัปเดตเฟิร์มแวร์จากแอปด้วยไฟล์ c3-latest จะกลับเป็นโหมด OBD2 — ใช้ไฟล์ที่บิลด์เองจากชุดนี้
#define ROM_CN2 0
#define ROM_O2_ADC 0    // ROM: 1 = อ่าน O2 เดิม (แบบแคบ) จากสายตรง ขา D14 กล่อง -> [10k] -> GPIO0 (แทนค่าจากกล่อง · ปิดสาย Wideband)
#if ROM_CN2
#define FW_SUFFIX " rom"
#else
#define FW_SUFFIX ""
#endif
#if CONFIG_IDF_TARGET_ESP32
#define FW_VER "sl 2026.12.30" FW_SUFFIX   // เวอร์ชันเฟิร์มแวร์ (โชว์ในแอปตอนอัปเดต) · sl = ESP32-Superlink (Bluetooth ธรรมดา)
#else
#define FW_VER "c3 2026.12.30" FW_SUFFIX   // เวอร์ชันเฟิร์มแวร์ (โชว์ในแอปตอนอัปเดต)
#endif
#define USE_BLE 1       // ส่งทาง Bluetooth (BLE) ให้ S3 / CYD / แอป
#define USE_ESPNOW 0    // ส่งทาง ESP-NOW แบบเดิม (ต้องใช้ WiFi) — ปิดไว้
#if USE_ESPNOW
#include <WiFi.h>
#include <esp_now.h>
#include <esp_wifi.h>
#endif
#include "didinow.h"
#include "carprof.h"     // โปรไฟล์รถแต่ละคัน (แยกไฟล์: Arduino สร้าง prototype ไว้บนสุด ก่อน struct ใน .ino)
#if USE_BLE
#if CONFIG_IDF_TARGET_ESP32
#include "c3bt.h"       // Bluetooth ธรรมดา (SPP) + BLE (Bluedroid ในตัว core)
#else
#include "c3ble.h"      // BLE (NimBLE)
#endif
#include "c3wifi.h"
#include "usblink.h"    // สาย USB ต่อคอม (โปรแกรม Didissnap บน Windows)     // ส่งค่าทาง WiFi (ฮอตสปอตมือถือ) ให้จอแอนดรอยด์ที่ไม่มี BLE
#endif
#include "custeval.h"
#include "canhold.h"
#include "canobd.h"
#include "kline.h"
#if ROM_CN2
#include "romcn2.h"
#endif
#include "esp_sleep.h"
#include "driver/gpio.h"

// ---------------------------------------------------------------- ขา (แก้ตรงนี้ถ้าต่อต่างจากรูป)
#if CONFIG_IDF_TARGET_ESP32
// ESP32 DevKit / NodeMCU 30 ขา
#define PIN_CAN_TX 21   // → CTX ของโมดูล CAN (SN65HVD230)
#define PIN_CAN_RX 22   // ← CRX
#define PIN_K_RX 16     // สัญญาณจากรถ (ขาออกของโมดูล K-line)
#define PIN_K_TX 17     // ส่งไปรถ (ขาเข้าของโมดูล K-line)
#define PIN_LED 2       // LED บนบอร์ด (ติดเมื่อ HIGH)
#define LED_ON HIGH
#define PIN_BOOT 0
#else
#define PIN_CAN_TX 4
#define PIN_CAN_RX 5
#define PIN_K_RX 20     // สัญญาณจากรถ (ขาออกของโมดูล K-line)
#define PIN_K_TX 21     // ส่งไปรถ (ขาเข้าของโมดูล K-line)
#define PIN_LED 8       // LED บนบอร์ด (ติดเมื่อ LOW)
#define LED_ON LOW
#define PIN_BOOT 9
#endif
#define LED_OFF (LED_ON == LOW ? HIGH : LOW)
#if CONFIG_IDF_TARGET_ESP32
#define IS_ESP32 1
#else
#define IS_ESP32 0
#endif
#define USE_VBAT 0      // 1 = ต่อสายวัดแบตที่ GPIO3 แล้ว (ดู README) · 0 = ไม่ต่อ
#define PIN_VBAT 3      // วัดแบต: 12V ──[100k]──┬── GPIO3 ──[18k]── GND  (ไม่ต่อ = ใช้ค่าแบตจาก ECU ถ้ามี)
// ---- Wideband AFR แยก (กล่อง AEM X-Series / UEGO สายอนาล็อก 0-5V) ----
//  สายขาว (Analog +) ──[10k]──┬── PIN_WB ──[10k]── GND ── สายน้ำตาล (Analog −) ต่อ GND ของบอร์ดด้วย
//  แบ่งครึ่ง 5V → 2.5V (ADC รับได้) · ไม่ต่อสาย = อ่านได้ ~0V → ส่ง "ไม่มีค่า" (แอปไม่โชว์ WB AFR)
#if ROM_CN2 && ROM_O2_ADC
#define USE_WB 0        // ขา Wideband ใช้รับ O2 แคบแทน
#else
#define USE_WB 1
#endif
#if IS_ESP32
#define PIN_WB 34       // ESP32 30 ขา: GPIO34 (ขาอ่านอย่างเดียว ADC1)
#else
#define PIN_WB 0        // C3 Super Mini: GPIO0 (ADC1)
#endif
#define WB_DIV 2.0f     // ตัวแบ่งแรงดัน 10k / 10k
#define WB_A 2.375f     // AEM X-Series (เบนซิน): AFR = 2.375 × V + 7.3125 · 0.5V = 8.5 · 4.5V = 18.0
#define WB_B 7.3125f
#define VBAT_RATIO ((100.0f + 18.0f) / 18.0f)
// ประหยัดแบตตอนดับรถ
#define RUN_V 13.0f         // แบต ≥ นี้ = เครื่องติด (ไดชาร์จทำงาน) → ตื่นทำงาน
#define LOWBAT_V 12.0f      // แบต < นี้ ตอนดับรถ = หลับยาว (กันแบตหมด)
#define IDLE_SLEEP_S 180    // ไม่ได้ยินรถ + เครื่องไม่ติด นานเท่านี้ → หลับ
#define WAKE_S 20           // หลับแล้วตื่นมาเช็กแบตทุก ๆ (วินาที)
#define WAKE_LOWBAT_S 300   // แบตต่ำ: ตื่นเช็กห่างขึ้น
#define WAKE_NOVBAT_S 60    // ไม่ได้ต่อสายวัดแบต: ตื่นมาลองเรียกรถทุก ๆ (วินาที)
#if ROM_CN2
#define USE_CAN 0       // ROM: ไม่มีวงจร CAN / K-line
#define USE_KLINE 0
#else
#define USE_CAN 1
#define USE_KLINE 1
#endif

static Preferences prefs;
static bool demo = false;

// ---------------------------------------------------------------- แบต (ADC) + หลับ
static float vbat = 0;                 // แรงดันแบตที่วัดได้ (0 = ไม่ได้ต่อสายวัด)
static float wbAfr = -999;             // Wideband AFR (-999 = ไม่ได้ต่อ / เซนเซอร์ยังไม่พร้อม)
static void readWb() {
  if (!USE_WB) return;
  uint32_t mv = 0;
  for (int i = 0; i < 4; i++) mv += analogReadMilliVolts(PIN_WB);
  float v = mv / 4.f / 1000.f * WB_DIV;
  // AEM ส่ง 0.5-4.5V (8.5-18 AFR) · ต่ำ/สูงกว่านี้ = ไม่ได้ต่อสาย หรือเซนเซอร์กำลังอุ่น
  if (v < 0.3f || v > 4.8f) { wbAfr = -999; return; }
  float a = WB_A * v + WB_B;
  wbAfr = wbAfr < 0 ? a : wbAfr + (a - wbAfr) * .5f;
}
RTC_DATA_ATTR static uint8_t rtcProto = 0;   // โปรโตคอลที่ต่อรถได้ล่าสุด (จำข้ามการหลับ → ตื่นมาลองตัวนั้นตัวเดียว เร็วกว่า)
static float readVbat() {
  if (!USE_VBAT) return 0;
  uint32_t mv = 0;
  for (int i = 0; i < 8; i++) mv += analogReadMilliVolts(PIN_VBAT);
  float v = mv / 8.f / 1000.f * VBAT_RATIO;
  return v > 5.f ? v : 0;              // ต่ำกว่า 5V = ไม่ได้ต่อสาย
}
// เสียบสาย USB กับคอมอยู่ (มีโฮสต์ USB) → ห้ามหลับ: อัปโหลด/ดู Serial ได้ ไม่หลุดวนเสียงเด้ง
// ในรถใช้ไฟ 5V จาก step-down (ไม่มีโฮสต์ USB) → หลับประหยัดแบตตามปกติ
static bool usbHost() {
  if (c3ble::usbActive()) return true;   // โปรแกรมบนคอมต่ออยู่ (เช่น จูนบนไดโน่) → ห้ามหลับ
#if ARDUINO_USB_MODE && ARDUINO_USB_CDC_ON_BOOT
  return HWCDC::isPlugged();
#else
  return false;
#endif
}
static void deepSleep(uint32_t sec) {
  Serial.printf("[sleep] %u s (vbat %.2f)\n", (unsigned)sec, vbat);
  Serial.flush();
#if USE_ESPNOW
  esp_now_deinit();
  esp_wifi_stop();
#endif
#if USE_BLE && !IS_ESP32
  NimBLEDevice::deinit(true);
#elif USE_BLE
  btStop();
#endif
  kline::stop();
  canobd::stop();
  pinMode(PIN_K_TX, OUTPUT);
  kline::txLevel(true);                // สาย K ว่างไว้ระหว่างหลับ
  gpio_hold_en((gpio_num_t)PIN_K_TX);
  digitalWrite(PIN_LED, LED_OFF);      // ไฟ LED ดับ
  gpio_hold_en((gpio_num_t)PIN_LED);
  gpio_deep_sleep_hold_en();
  esp_sleep_enable_timer_wakeup((uint64_t)sec * 1000000ULL);
  esp_deep_sleep_start();
}
// ตื่นจากหลับ: เช็กแบตก่อน (ไม่เปิด WiFi) ถ้าเครื่องยังไม่ติด → หลับต่อเลย (กินไฟน้อยมาก)
static void wakeCheck() {
  gpio_hold_dis((gpio_num_t)PIN_K_TX);
  gpio_hold_dis((gpio_num_t)PIN_LED);
  if (esp_sleep_get_wakeup_cause() != ESP_SLEEP_WAKEUP_TIMER) return;
  vbat = readVbat();
  if (!vbat) return;                   // ไม่ได้ต่อสายวัดแบต → ตื่นมาลองเรียกรถ
  delay(250);                          // ให้ USB ต่อกับคอมทันก่อนเช็ก
  if (vbat < RUN_V && !usbHost()) {
    pinMode(PIN_LED, OUTPUT);
    digitalWrite(PIN_LED, LED_OFF);
    esp_sleep_enable_timer_wakeup((uint64_t)(vbat < LOWBAT_V ? WAKE_LOWBAT_S : WAKE_S) * 1000000ULL);
    gpio_hold_en((gpio_num_t)PIN_LED);
    gpio_deep_sleep_hold_en();
    esp_deep_sleep_start();
  }
}

// ---------------------------------------------------------------- ค่าจากรถ
struct Raw {
  float rpm = 0, spd = 0, ect = 0, iat = 0, volt = 0, load = 0, tps = 0, map = 0, maf = 0, fuel = 0, stft = 0, afr = 0;
  float timing = -999, oil = -999;
  float tb[DN_NTURBO] = {NAN, NAN, NAN, NAN, NAN, NAN, NAN, NAN, NAN, NAN};   // ค่าเทอร์โบ / DI (ดู DidiNowTurbo)
  uint32_t rpmT = 0;
  uint8_t afrMode = 0;
} R;
static uint8_t proto = DN_P_NONE;
// ---- Link ECU "Generic Dash" (ฟังอย่างเดียว · ไม่ส่งคำถามออกบัส)
// ---- กล่อง ECU แต่ง (ฟังสตรีมอย่างเดียว · ไม่ส่งคำถามออกบัส): 1 Link Generic Dash · 2 MaxxECU Default · 3 FuelTech FTCAN 2.0 · 5 Haltech · 6 MoTeC Set 3
static uint8_t ecuKind = 0;     // ที่ตั้งจากแอป · 4 = หาเอง (Link / MaxxECU / FuelTech แล้วค่อย OBD)
static uint32_t motecId = 0;    // MoTeC: CAN ID ที่เจอหัว 82 81 80 (0 = ยังไม่รู้ · หาเอง)
static uint8_t ecuRun = 0;      // กล่องที่ใช้อยู่จริง (1-3 · 5-6) · ตอนหาเอง = ที่เจอ
static bool autoObd = false;    // หาเองแล้วไม่เจอกล่องแต่ง → ใช้ OBD ปกติ (จนรถหลุด)
static int obdTries = 0;
#define linkMode (ecuKind != 0 && !(ecuKind == 4 && autoObd))
static volatile uint8_t linkWant = 0;   // 1-3 = เข้าโหมดกล่องนั้น · 255 = กลับ OBD
static uint32_t linkId = 1000;          // Link: CAN ID ของสตรีม · MaxxECU: ID แรก (ปกติ 0x520)
static float lx[DN_NLINKX];
static int linkBase = -1;          // เลขเฟรมของเฟรม RPM/MAP/MGP (หาเองจากข้อมูล)
static uint16_t linkFps = 0;
static uint32_t linkFrames = 0;
static uint8_t carLink = DN_LINK_WAIT;
static uint32_t lastOk = 0, answers = 0, rateT = 0;
static uint16_t rate = 0;
static int fails = 0;
static CanHold hold;                 // รถเงียบชั่วคราว: รอก่อน ไม่รีบตัด
static bool holdBusOff = false;      // รอบนี้ CAN หยุดเอง (bus-off)
static volatile bool infoNow = false;   // มีข้อความให้ loop() ส่งขึ้นแอป
static void holdOver();

// ---------------------------------------------------------------- ส่งคำถาม OBD ผ่านโปรโตคอลที่ต่อได้
static int ask(const uint8_t* req, int rl, uint8_t* resp, int maxLen, uint32_t tmo = 0, bool multi = false, int expect = 0) {
  // CAN: มาตรฐาน ISO 15765-4 ให้ ECU ตอบภายใน 50 ms → รอ 80 ms พอ (เดิม 120) · PID ที่ไม่ตอบจะเสียเวลาน้อยลง
  if (dnIsCan(proto)) return canobd::request(req, rl, resp, maxLen, tmo ? tmo : 80);
  if (dnIsK(proto)) return kline::request(req, rl, resp, maxLen, tmo ? tmo : 150, multi, expect);
  return -1;
}

// ---------------------------------------------------------------- PID ที่รถรองรับ + แหล่ง AFR
static uint32_t pidMask[4] = {0, 0, 0, 0};   // 01-20 · 21-40 · 41-60 · 61-80 (บูส 70 / เวสต์เกต 72 อยู่ชุดที่ 4)
static uint8_t afrPid = 0;
static const float STOICH = 14.7f;
static bool pidOn(uint8_t p) {
  if (p < 1 || p > 0x80) return false;
  return (pidMask[(p - 1) / 32] >> (31 - (p - 1) % 32)) & 1;
}
// ค่าหลัก (น้ำ อากาศเข้า แบต): ถามเองแม้รายการบอกว่าไม่มี (รถใหม่หลายกล่อง รายการอาจมาจากกล่องเกียร์)
//  ไม่ตอบ 3 ครั้งติด = เลิกถามจนกว่าจะต่อรถใหม่
//  Honda รุ่นใหม่ (CAN 29 บิต เช่น Civic 1.5T, City 1.0T): ไม่มี 05/0F แต่มี 67 (น้ำ) / 68 (อากาศเข้า) แบบมาตรฐานใหม่
//   → ถาม 67/68 เมื่อ 05/0F ไม่ตอบ (และถามแม้รายการบอกว่าไม่มี — บางคันตอบทั้งที่ไม่ได้ประกาศ)
static uint8_t coreMiss[5] = {0, 0, 0, 0, 0};
static uint8_t coreGood = 0;   // บิตตาม coreIdx: ตอบได้อย่างน้อย 1 ครั้ง (ใช้จำรถแต่ละคัน)
static int coreIdx(uint8_t p) { return p == 0x05 ? 0 : p == 0x0F ? 1 : p == 0x42 ? 2 : p == 0x67 ? 3 : p == 0x68 ? 4 : -1; }
static bool slowOn(uint8_t p) {
  if (p == 0x67 && pidOn(0x05) && coreMiss[0] == 0) return false;   // มีค่าน้ำแบบเดิมแล้ว
  if (p == 0x68 && pidOn(0x0F) && coreMiss[1] == 0) return false;
  if (p == 0x67 && !pidOn(0x67) && coreMiss[0] < 3) return false;   // รอให้ 05 ไม่ตอบก่อน
  if (p == 0x68 && !pidOn(0x68) && coreMiss[1] < 3) return false;
  if (pidOn(p)) return true;
  int i = coreIdx(p);
  return i >= 0 && coreMiss[i] < 3;
}
// ชุดเร็ว: ถ้าอ่านรายการ PID ไม่ได้ (mask ว่าง) ก็ถามไปเลย
static bool fastOn(uint8_t p) { return pidOn(p) || !pidMask[0]; }
static bool readMasks() {
  memset(pidMask, 0, sizeof(pidMask));
  memset(coreMiss, 0, sizeof(coreMiss));
  coreGood = 0;
  for (int g = 0; g < 4; g++) {
    if (g && !(pidMask[g - 1] & 1)) break;
    uint8_t q[2] = {0x01, (uint8_t)(g * 0x20)}, r[8];
    int n = ask(q, 2, r, sizeof(r), 400);
    if (n < 6) { if (g == 0) return false; break; }
    pidMask[g] = ((uint32_t)r[2] << 24) | ((uint32_t)r[3] << 16) | ((uint32_t)r[4] << 8) | r[5];
  }
  afrPid = 0;
  for (uint8_t p = 0x24; p <= 0x2B && !afrPid; p++) if (pidOn(p)) afrPid = p;
  for (uint8_t p = 0x34; p <= 0x3B && !afrPid; p++) if (pidOn(p)) afrPid = p;
  if (!afrPid && pidOn(0x44)) afrPid = 0x44;
  if (!afrPid && pidOn(0x14)) afrPid = 0x14;
  R.afrMode = !afrPid ? 0 : afrPid == 0x14 ? 2 : afrPid == 0x44 ? 3 : 1;
  Serial.printf("[obd] PIDs %08X %08X %08X  AFR PID %02X (mode %d)\n", (unsigned)pidMask[0], (unsigned)pidMask[1],
                (unsigned)pidMask[2], afrPid, R.afrMode);
  return true;
}

// จำนวนไบต์ข้อมูลของแต่ละ PID (ให้ K-line รู้ว่าคำตอบจบเมื่อไหร่)
static int pidBytes(uint8_t p) {
  if (p == 0x0C || p == 0x10 || p == 0x42 || p == 0x44 || p == 0x14) return 2;
  if (p == 0x67 || p == 0x6F) return 3;
  if (p == 0x70) return 9;
  if (p == 0x72) return 5;
  if (p == 0x23 || p == 0x59) return 2;
  if (p == 0x68) return 7;
  if ((p >= 0x24 && p <= 0x2B) || (p >= 0x34 && p <= 0x3B)) return 4;
  return 1;
}
static bool pid(uint8_t p) {
  uint8_t q[2] = {0x01, p}, r[16];
  int n = ask(q, 2, r, sizeof(r), 0, false, 2 + pidBytes(p));
  int ci = coreIdx(p);
  if (n < 3 || r[0] != 0x41 || r[1] != p) {
    fails++;
    if (ci >= 0 && !pidOn(p) && coreMiss[ci] < 255) coreMiss[ci]++;
    return false;
  }
  if (ci >= 0) { coreMiss[ci] = 0; coreGood |= 1 << ci; }
  const uint8_t* b = r + 2;
  int m = n - 2;
  switch (p) {
    case 0x0C: if (m >= 2) { R.rpm = ((b[0] << 8) | b[1]) / 4.f; R.rpmT = millis(); } break;
    case 0x0D: R.spd = b[0]; break;
    case 0x05: R.ect = b[0] - 40.f; break;
    case 0x0F: R.iat = b[0] - 40.f; break;
    case 0x04: R.load = b[0] * 100.f / 255; break;
    case 0x11: R.tps = b[0] * 100.f / 255; break;
    case 0x0B: R.map = b[0]; break;
    case 0x10: if (m >= 2) R.maf = ((b[0] << 8) | b[1]) / 100.f; break;
    case 0x2F: R.fuel = b[0] * 100.f / 255; break;
    case 0x06: R.stft = (b[0] - 128) * 100.f / 128; break;
    case 0x42: if (m >= 2 && !vbat) R.volt = ((b[0] << 8) | b[1]) / 1000.f; break;   // มีสายวัดแบตเอง = ใช้ค่านั้นแทน
    case 0x14: R.afr = b[0] / 200.f; break;
    case 0x0E: R.timing = b[0] / 2.f - 64; break;
    case 0x5C: R.oil = b[0] - 40.f; break;
    // เทอร์โบ / DI มาตรฐาน · 70: A = บิตที่มี · B,C = บูสสั่ง · D,E = บูสจริง (kPa abs ×0.03125)
    case 0x70:
      if (m >= 5 && (b[0] & 1)) R.tb[0] = (((b[1] << 8) | b[2]) * 0.03125f - 101.3f) / 100.f;
      if (m >= 5 && (b[0] & 2)) R.tb[1] = (((b[3] << 8) | b[4]) * 0.03125f - 101.3f) / 100.f;
      break;
    case 0x72:   // A = บิตที่มี · B = เวสต์เกตสั่ง · C = ตำแหน่งจริง
      if (m >= 3 && (b[0] & 1)) R.tb[2] = b[1] * 100.f / 255;
      if (m >= 3 && (b[0] & 2)) R.tb[3] = b[2] * 100.f / 255;
      break;
    case 0x23: if (m >= 2) R.tb[4] = ((b[0] << 8) | b[1]) / 100.f; break;
    case 0x59: if (m >= 2) R.tb[5] = ((b[0] << 8) | b[1]) / 100.f; break;
    case 0x6F: if (m >= 2 && (b[0] & 1)) R.tb[6] = b[1]; break;
    case 0x52: R.tb[7] = b[0] * 100.f / 255; break;
    case 0x61: R.tb[8] = b[0] - 125.f; break;
    case 0x62: R.tb[9] = b[0] - 125.f; break;
    // 67: A = บอกว่ามีเซ็นเซอร์ไหน (บิต0 = ตัวที่1) · B = น้ำตัวที่1 · C = ตัวที่2 (ค่า -40)
    case 0x67: if (m >= 2 && (b[0] & 1)) R.ect = b[1] - 40.f; else if (m >= 3 && (b[0] & 2)) R.ect = b[2] - 40.f; break;
    // 68: A = บิตเซ็นเซอร์ · B = อากาศเข้าแถว1 ตัวที่1 · C = ตัวที่2 (เทอร์โบ: ตัวที่2 = หลังอินเตอร์ = ค่าที่ใช้ดู)
    case 0x68: if (m >= 3 && (b[0] & 2)) R.iat = b[2] - 40.f; else if (m >= 2 && (b[0] & 1)) R.iat = b[1] - 40.f; break;
    default:
      if (((p >= 0x24 && p <= 0x2B) || (p >= 0x34 && p <= 0x3B) || p == 0x44) && m >= 2)
        R.afr = ((b[0] << 8) | b[1]) * 2.f / 65536.f * STOICH;
      break;
  }
  fails = 0;
  if (hold.gap) holdOver();
  lastOk = millis();
  answers++;
  return true;
}

// ---------------------------------------------------------------- DTC
static int dtcRead(char codes[16][6]) {
  uint8_t q[1] = {0x03}, r[96];
  int n = ask(q, 1, r, sizeof(r), 800, true);
  if (n < 1) return -1;
  int i = 1, k = 0;
  // CAN มีจำนวนรหัสนำหน้า (ไบต์หลัง 0x43) — K-line ไม่มี
  if (dnIsCan(proto)) i = 2;
  static const char T[] = {'P', 'C', 'B', 'U'};
  for (; i + 1 < n && k < 16; i += 2) {
    uint16_t v = (r[i] << 8) | r[i + 1];
    if (!v) continue;
    snprintf(codes[k++], 6, "%c%04X", T[v >> 14], v & 0x3FFF);
  }
  return k;
}
static bool dtcClear() {
  uint8_t q[1] = {0x04}, r[8];
  return ask(q, 1, r, sizeof(r), 1500) >= 1 && r[0] == 0x44;
}

// ---------------------------------------------------------------- จำรถแต่ละคัน
// ต่อรถได้ → อ่าน VIN (09 02) · รถเก่าไม่มี VIN = ใช้ลายนิ้วมือ (โปรโตคอล + รายการ PID + กล่อง)
// รู้จักแล้ว = ใช้ค่าที่เรียนรู้ไว้ทันที (เช่น รถที่ไม่มี 05/0F → ถาม 67/68 เลย ไม่ต้องรอพลาด 3 ครั้ง)
// คันใหม่ = เรียนรู้ 60 วิแรกแล้วจำ (สูงสุด 6 คัน · เต็ม = ทับคันที่ไม่ได้ใช้นานสุด) · ย้ายไปคันอื่น = เจอ VIN ใหม่ เรียนรู้ใหม่เอง
#define CAR_N 6
#define CAR_MAGIC 0xCA7F0001u
static CarProf carP = {};
static int carSlot = -1;
static uint8_t carState = 0;          // 0 = ยังไม่รู้ · 1 = คันใหม่ (กำลังเรียนรู้) · 2 = รู้จักแล้ว
static uint8_t carCountV = 0;
static uint32_t carLearnAt = 0, carAns0 = 0;
static char carVin[18] = "";
static volatile bool rescanWant = false;
static bool carGet(int i, CarProf& p) {
  char k[8];
  snprintf(k, sizeof(k), "car%d", i);
  return prefs.getBytes(k, &p, sizeof(p)) == sizeof(p) && p.magic == CAR_MAGIC;
}
static void carPut(int i, const CarProf& p) {
  char k[8];
  snprintf(k, sizeof(k), "car%d", i);
  prefs.putBytes(k, &p, sizeof(p));
}
static uint8_t carCount() {
  CarProf p;
  uint8_t n = 0;
  for (int i = 0; i < CAR_N; i++) if (carGet(i, p)) n++;
  return n;
}
static bool vinChar(uint8_t c) { return (c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z' && c != 'I' && c != 'O' && c != 'Q'); }
static void readVin() {
  carVin[0] = 0;
  uint8_t q[2] = {0x09, 0x02}, r[72];
  int n = ask(q, 2, r, sizeof(r), dnIsCan(proto) ? 300 : 800, true);
  if (n < 19 || r[0] != 0x49 || r[1] != 0x02) return;
  int k = 0;
  for (int i = 2; i < n && k < 17; i++) if (vinChar(r[i])) carVin[k++] = (char)r[i];   // ข้ามเลขลำดับ/ไบต์เติม
  carVin[k] = 0;
  if (k != 17) carVin[0] = 0;
}
static void carIdentify() {
  readVin();
  char key[20];
  if (carVin[0]) strlcpy(key, carVin, sizeof(key));
  else snprintf(key, sizeof(key), "F%X%08X%03X", (unsigned)proto, (unsigned)pidMask[0], dnIsCan(proto) ? (unsigned)(canobd::ecuRx & 0xFFF) : 0u);
  uint32_t seq = prefs.getUInt("carseq", 0) + 1;
  int freeI = -1, oldI = -1;
  uint32_t oldSeen = UINT32_MAX;
  CarProf p;
  carSlot = -1;
  for (int i = 0; i < CAR_N; i++) {
    if (!carGet(i, p)) { if (freeI < 0) freeI = i; continue; }
    if (!strcmp(p.key, key)) { carSlot = i; carP = p; break; }
    if (p.seen < oldSeen) { oldSeen = p.seen; oldI = i; }
  }
  if (carSlot >= 0) {
    carState = 2;
    // ใช้ที่เรียนรู้ไว้: ข้ามน้ำ/อากาศแบบเดิมเฉพาะเมื่อรู้ว่าแบบใหม่ (67/68) ตอบได้จริง
    if ((carP.bad & 1) && (carP.good & 8)) coreMiss[0] = 3;
    if ((carP.bad & 2) && (carP.good & 16)) coreMiss[1] = 3;
    if (carP.bad & 4) coreMiss[2] = 3;
    if (carP.bad & 8) coreMiss[3] = 3;
    if (carP.bad & 16) coreMiss[4] = 3;
  } else {
    carState = 1;
    carSlot = freeI >= 0 ? freeI : (oldI >= 0 ? oldI : 0);
    memset(&carP, 0, sizeof(carP));
    carP.magic = CAR_MAGIC;
    strlcpy(carP.key, key, sizeof(carP.key));
  }
  // เขียนแฟลชเฉพาะที่เปลี่ยน (ต่อใหม่บ่อย ๆ คันเดิมในรอบเปิดเครื่องเดียวกัน = ไม่ต้องเขียนซ้ำ)
  static int seenSlot = -1;
  if (carState == 1 || carSlot != seenSlot || carP.proto != proto) {
    seenSlot = carSlot;
    carP.proto = proto;
    carP.seen = seq;
    prefs.putUInt("carseq", seq);
    carPut(carSlot, carP);
  }
  if (prefs.getUChar("lastp", 0) != proto) prefs.putUChar("lastp", proto);
  carCountV = carCount();
  carLearnAt = millis() + 60000;
  carAns0 = answers;
  Serial.printf("[car] %s %s slot %d bad %02X good %02X\n", carState == 2 ? "known" : "new", key, carSlot, carP.bad, carP.good);
}
// 60 วิหลังต่อรถได้: จำว่าค่าหลักตัวไหนตอบ/ไม่ตอบ (ต้องได้คำตอบรวมพอสมควร = การเชื่อมต่อปกติ)
static void carLearn() {
  if (!carState || !carLearnAt || (int32_t)(millis() - carLearnAt) < 0) return;
  carLearnAt = 0;
  if (answers - carAns0 < 200) return;
  uint8_t bad = 0;
  for (int i = 0; i < 5; i++) if (coreMiss[i] >= 3 && !(coreGood & (1 << i))) bad |= 1 << i;
  carP.good |= coreGood;
  carP.bad = (carState == 2 ? (carP.bad | bad) : bad) & ~carP.good;
  carP.learned = 1;
  carPut(carSlot, carP);
  carState = 2;
  Serial.printf("[car] learned %s bad %02X good %02X\n", carP.key, carP.bad, carP.good);
}
static void carForget() {
  if (carSlot >= 0) {
    char k[8];
    snprintf(k, sizeof(k), "car%d", carSlot);
    prefs.remove(k);
  }
  prefs.remove("lastp");
  carSlot = -1;
  carState = 0;
  carLearnAt = 0;
  carCountV = carCount();
}
static uint8_t pidCount() {
  uint8_t n = 0;
  for (int p = 1; p <= 0x60; p++) if (p % 0x20 && pidOn(p)) n++;
  return n;
}

// ---------------------------------------------------------------- หารถ: CAN 500k → CAN 250k → K-line เร็ว → K-line ช้า
static char diag[59] = "starting";
static String canDiag;   // ผลลอง CAN ล่าสุด (โชว์ต่อท้ายตอนลอง K-line ด้วย)
static void setDiag(const char* s) { strlcpy(diag, s, sizeof(diag)); Serial.printf("[diag] %s\n", s); }
static bool canHeard = false;   // ได้ยินเฟรม CAN วิ่งในบัส = รถคันนี้ใช้ CAN (ไม่ต้องลอง K-line)
// ลอง ID 11 บิตก่อน (รถส่วนใหญ่) ไม่ตอบ → ลอง ID 29 บิตที่ความเร็วเดียวกัน
// ขา CRX ของโมดูล CAN: ปกติ GPIO5 · ถ้าไม่ได้ยินอะไรเลยลองฟังที่ GPIO3 ด้วย (ต่อสายไว้ขานั้น) แล้วจำขาที่ใช้ได้
static int canRx = PIN_CAN_RX;
static bool canSniff(uint32_t br) {
  if (!canobd::start(PIN_CAN_TX, canRx, br, true)) return false;
  bool t = canobd::sniff(300);
  canobd::stop();
  if (t || USE_VBAT || IS_ESP32) return t;   // GPIO3 ใช้วัดแบตอยู่ / บอร์ด ESP32 (ขาตายตัว) → ไม่ลอง
  int alt = canRx == PIN_CAN_RX ? 3 : PIN_CAN_RX;
  int r0 = canobd::sniffRx, e0 = canobd::sniffErr;
  if (!canobd::start(PIN_CAN_TX, alt, br, true)) return false;
  bool ta = canobd::sniff(300);
  canobd::stop();
  if (ta) {
    Serial.printf("[obd] CAN RX found on GPIO%d (was GPIO%d)\n", alt, canRx);
    canRx = alt;
    prefs.putInt("canrx", canRx);
    return true;
  }
  canobd::sniffRx = max(r0, canobd::sniffRx);
  canobd::sniffErr = max(e0, canobd::sniffErr);
  return false;
}
// รถใหม่ (D-Max / Navara / รถยุโรป ฯลฯ) มีหลายกล่องตอบ OBD — เลือกกล่องเครื่อง (รองรับรอบเครื่อง PID 0C · ID ต่ำสุด)
// แล้วลองถามตรงกล่องนั้น ไม่ตอบ = ถามทุกกล่อง (7DF) แทน
static void pickEcu() {
#if USE_CAN
  uint32_t ids[8], mk[8];
  int n = canobd::discover(ids, mk, 8);
  uint32_t best = 0, any = 0;
  for (int i = 0; i < n; i++) {
    if (!any || ids[i] < any) any = ids[i];
    if ((mk[i] & (1u << 20)) && (!best || ids[i] < best)) best = ids[i];   // bit 20 = PID 0C (รอบ)
  }
  if (!best) best = any;
  char m[59];
  snprintf(m, sizeof(m), "CAN: %d modules answer, engine 0x%X", n, (unsigned)best);
  setDiag(m);
  if (best) canobd::ecuRx = best;
  canobd::physical = true;
  uint8_t q[2] = {0x01, 0x0C}, r[8];
  if (ask(q, 2, r, sizeof(r), 250) < 4) {
    canobd::physical = false;
    Serial.println("[obd] direct ECU request no reply -> broadcast 7DF");
  }
  readMasks();   // PID ที่รองรับ: ของกล่องเครื่องจริง
  if (!canobd::physical) {
    // ถามทุกกล่อง (7DF): รายการที่ได้อาจเป็นของกล่องเกียร์ที่ตอบเร็วกว่า → รวมรายการของทุกกล่องที่เจอ
    for (int i = 0; i < n; i++) pidMask[0] |= mk[i];
    Serial.printf("[obd] broadcast: merged PIDs %08X from %d modules\n", (unsigned)pidMask[0], n);
  }
#endif
}
static bool tryCan(uint32_t br, uint8_t p, uint8_t pExt) {
#if USE_CAN
  bool traffic = canSniff(br);                          // ฟังก่อน ไม่ส่งอะไรออกบัส (กันรบกวนรถถ้าความเร็วไม่ตรง)
  char dm[59];
  snprintf(dm, sizeof(dm), "CAN %uk: heard %d frames, rx err %d", (unsigned)(br / 1000), canobd::sniffRx, canobd::sniffErr);
  setDiag(dm);
  // บัสเงียบ (บางรถช่อง OBD ผ่าน gateway) → ลองถามที่ 500k ครั้งเดียว
  if (traffic || canobd::sniffErr >= 32) canHeard = true;   // มีเฟรมวิ่ง หรือ error เยอะ (สายสลับ/ความเร็วผิด) = มีบัส CAN
  if (!traffic && br != 500000) return false;
  int txErr = 0, busOff = 0;
  for (int e = 0; e < 2; e++) {
    if (!canobd::start(PIN_CAN_TX, canRx, br, false, e == 1)) return false;
    proto = e ? pExt : p;
    bool okm = readMasks();
    if (!okm) {                                         // สำรอง: ปิดตัวกรองฮาร์ดแวร์แล้วถามอีกครั้ง
      if (!e) canobd::txStatus(&txErr, &busOff);
      if (canobd::start(PIN_CAN_TX, canRx, br, false, e == 1, false)) okm = readMasks();
      if (okm) Serial.println("[obd] reply only without hw filter");
    }
    if (okm) {
      pickEcu();
      Serial.printf("[obd] CAN %u %s ok, ECU 0x%X %s\n", (unsigned)br, e ? "29-bit" : "11-bit", (unsigned)canobd::ecuRx,
                    canobd::physical ? "(direct)" : "(broadcast)");
      return true;
    }
    canobd::stop();
  }
  proto = DN_P_NONE;
  // บอกสาเหตุ (ขึ้นในแอป/จอ S3): ไม่มีใครรับเฟรม = สาย CANH/CANL ขาด/สลับ หรือโมดูลไม่ได้ไฟ 3.3V
  if (busOff || txErr >= 96) {
    snprintf(dm, sizeof(dm), "CAN %uk no ACK (tx %d): check CANH/L, 3V3, CTX/CRX", (unsigned)(br / 1000), txErr);
  } else if (canobd::sniffRx == 0) {
    snprintf(dm, sizeof(dm), "CAN %uk: bus silent, ECU no reply - key ON? CANH/L?", (unsigned)(br / 1000));
  } else if (canobd::sniffErr >= 16) {
    snprintf(dm, sizeof(dm), "CAN %uk: rx errors %d - swap CANH/CANL / remove 120R", (unsigned)(br / 1000), canobd::sniffErr);
  } else {
    snprintf(dm, sizeof(dm), "CAN %uk: bus ok (%d frames) but no OBD reply", (unsigned)(br / 1000), canobd::sniffRx);
  }
  setDiag(dm);
  canDiag = dm;
#endif
  return false;
}
static bool tryK(bool fast, bool lineIdle = false) {
#if USE_KLINE
  if (fast || lineIdle) {                                           // ตรวจสายก่อนทุกรอบ (กลับขั้วอัตโนมัติ)
    bool pr = kline::probe();
    setDiag(kline::probeMsg);
    if (!pr) return false;
  }
  bool ok = fast ? kline::fastInit() : kline::slowInit(lineIdle);
  Serial.printf("[obd] K-line %s init: %s\n", fast ? "fast" : "slow", kline::info);
  char m[59];
  snprintf(m, sizeof(m), "%s | %s: %s", kline::probeMsg, fast ? "fast" : "slow", kline::info);
  setDiag(m);
  if (!ok) return false;
  proto = fast ? DN_P_KWPFAST : (kline::proto == kline::KWP ? DN_P_KWPSLOW : DN_P_ISO9141);
  if (readMasks()) return true;
  kline::stop();
  proto = DN_P_NONE;
#endif
  return false;
}
static void disconnect() {
  hold.reset();
  holdBusOff = false;
  for (int i = 0; i < DN_NTURBO; i++) R.tb[i] = NAN;
  canobd::stop();
  kline::stop();
  proto = DN_P_NONE;
  carLink = DN_LINK_WAIT;
  carState = 0;
  carLearnAt = 0;
}
static bool connect() {
  carLink = DN_LINK_WAIT;
  canDiag = "";
  canHeard = false;
  // คันล่าสุดใช้ K-Line / CAN 250k → ลองแบบนั้นก่อน (ไม่ต้องรอลอง CAN 500k ก่อนทุกครั้ง)
  uint8_t lp = prefs.getUChar("lastp", 0);
  if (dnIsK(lp)) {
    setDiag("trying last car: K-line");
    if (lp == DN_P_KWPFAST ? tryK(true) : tryK(false, true)) return true;
  } else if (lp == DN_P_CAN250 || lp == DN_P_CAN250X) {
    setDiag("trying last car: CAN 250k");
    if (tryCan(250000, DN_P_CAN250, DN_P_CAN250X)) return true;
  }
  setDiag("trying CAN 500k");
  if (tryCan(500000, DN_P_CAN500, DN_P_CAN500X)) return true;
  if (tryCan(250000, DN_P_CAN250, DN_P_CAN250X)) return true;
  // มีเฟรม CAN วิ่งแต่ ECU ไม่ตอบ → เป็นรถ CAN แน่ ๆ ไม่ลอง K-line (ข้อความสาเหตุฝั่ง CAN จะได้ค้างให้เห็น)
  if (canHeard) { setDiag(canDiag.c_str()); return false; }
  if (tryK(true)) return true;
  if (tryK(false)) return true;
  return false;
}

// ---------------------------------------------------------------- โหมดจำลอง (ไม่ต่อรถก็ทดสอบจอได้)
static void sim(float dt) {
  static float t = 0, rpm = 900, idle = 2;
  static int gear = 1;
  static bool acc = false;
  t += dt;
  const float kmh[6] = {0, 7.6f, 13.4f, 19.6f, 25.9f, 32.4f};   // km/h ต่อ 1000 rpm
  if (idle > 0) { idle -= dt; rpm = 850 + sinf(t * 7) * 20; R.tps = 12; if (idle <= 0) { acc = true; gear = 1; } }
  else if (acc) {
    R.tps = 85;
    rpm += (gear <= 2 ? 2600 : 1600) * dt;
    if (rpm > 7300) { if (gear < 5) { rpm = rpm * kmh[gear] / kmh[gear + 1]; gear++; } else acc = false; }
  } else {
    R.tps = 12;
    rpm -= 800 * dt;
    if (rpm < 1500) { if (gear > 1) { rpm = rpm * kmh[gear] / kmh[gear - 1]; gear--; } else idle = 2.5f; }
  }
  R.rpm = rpm; R.rpmT = millis();
  R.spd = idle > 0 ? 0 : rpm / 1000 * kmh[gear];
  R.ect = fminf(88, R.ect < 40 ? 40 : R.ect + dt * 2);
  R.iat = 36 + sinf(t / 7) * 2;
  R.volt = 14.1f + sinf(t * 1.3f) * .1f;
  R.load = R.tps > 20 ? 72 : 18;
  R.map = R.tps > 20 ? 95 : 32;
  R.maf = rpm / 1000 * (R.tps > 20 ? 9 : 2.2f);
  R.fuel = 67;
  R.stft = sinf(t / 1.7f) * 3.4f;
  R.afrMode = 1;
  R.afr = R.tps > 20 ? 12.6f + sinf(t * 2) * .3f : 14.7f + sinf(t * 3) * .4f;
}

// ---------------------------------------------------------------- ส่ง/รับ: BLE (+ ESP-NOW ถ้าเปิด)
static volatile uint8_t pendCmd = 0;
static volatile uint32_t rebootAt = 0;   // สั่งรีเซ็ตจากแอป: รีสตาร์ตเมื่อถึงเวลานี้
static volatile uint16_t pendId = 0;
static uint16_t seq = 0;
static DidiNowRaw pendRaw = {};
static volatile bool rawPending = false;
// ---- ก้อนข้อมูล UDS (Honda): รายการถามวน + สแกน (ตั้งจากแอป)
static portMUX_TYPE blkMux = portMUX_INITIALIZER_UNLOCKED;
static uint16_t blkDid[DN_NBLK], scDid[DN_NBLK];
static uint8_t blkN = 0, scN = 0, scI = 0;
static uint16_t blkHdr = 0, scHdr = 0, blkGap = 100;
static uint32_t blkSeen = 0;
static volatile bool scOn = false;
static volatile bool blkReset = false;   // รายการก้อนเปลี่ยน → ล้างตัวนับไม่ตอบ
static uint8_t blkBad[DN_NBLK];          // ก้อนนี้ไม่ได้คำตอบติดกันกี่ครั้ง
static uint32_t blkNext[DN_NBLK];        // ถามก้อนนี้ได้อีกเมื่อไหร่ (ไม่ตอบ = เว้นห่างขึ้นเรื่อย ๆ สูงสุด 10 วิ)
static uint8_t blkLen[DN_NBLK];          // ความยาวข้อมูลของก้อน (เรียนจากคำตอบทีละก้อน) · 0 = ยังไม่รู้
static bool blkMultiOff = false;         // กล่องไม่รับการถามหลายก้อนในคำสั่งเดียว → ถามทีละก้อน
// เวลารอคำตอบก้อน Honda (22 DID) — "รอสักครู่" (7F..78) ยังต่อเวลาได้เหมือนเดิม
#define BLK_TMO 100
// งานเสริม (ก้อน Honda / Custom PID / สแกน) 1 ครั้ง → ต้องถามค่าหลัก (รอบ/ความเร็ว/TPS) อย่างน้อยเท่านี้ก่อนทำงานเสริมครั้งต่อไป
//  กันจอหน่วงตอนสแกน: เดิมสแกนถามติดกันทั้งชุด ค่าหลักหยุดนิ่งจนสแกนเสร็จ
#define FAST_PER_EXTRA 2
// ---- Custom PID ที่ C3 ถามเอง (ตั้งจากแอป จำไว้ในตัว)
static DidiNowCustSet cust[DN_NCUST_ALL] = {};
static volatile float custV[DN_NCUST_ALL];
static volatile uint32_t custT[DN_NCUST_ALL];
static DidiNowCustRaw custRaw[DN_NCUST_ALL];
static uint32_t custNext[DN_NCUST_ALL];   // เวลาที่จะถามช่องนี้ครั้งถัดไป
static uint8_t custBad[DN_NCUST_ALL];     // ไม่ได้คำตอบติดกันกี่ครั้ง
static volatile uint16_t custDirty = 0, custRawNew = 0;   // บิต = ช่องที่ต้องบันทึก / มีคำตอบดิบใหม่
static portMUX_TYPE custMux = portMUX_INITIALIZER_UNLOCKED;
static void custLoad() {
  for (int i = 0; i < DN_NCUST_ALL; i++) {
    char k[8]; snprintf(k, sizeof(k), "cus%d", i);
    if (prefs.getBytes(k, &cust[i], sizeof(cust[i])) != sizeof(cust[i]) || cust[i].magic != DIDINOW_MAGIC) memset(&cust[i], 0, sizeof(cust[i]));
    cust[i].fml[sizeof(cust[i].fml) - 1] = 0; cust[i].name[11] = 0; cust[i].unit[5] = 0;
  }
}
static void custSave() {
  uint16_t d = custDirty;
  if (!d) return;
  custDirty = 0;
  for (int i = 0; i < DN_NCUST_ALL; i++) if (d & (1u << i)) {
    char k[8]; snprintf(k, sizeof(k), "cus%d", i);
    DidiNowCustSet c;
    portENTER_CRITICAL(&custMux); c = cust[i]; portEXIT_CRITICAL(&custMux);
    prefs.putBytes(k, &c, sizeof(c));
    Serial.printf("[cust] slot %d %s '%s' hdr %03X fml '%s'\n", i, c.on ? "ON" : "off", c.name, c.hdr, c.fml);
  }
}
// ---- ปรับค่า gain / offset (จำไว้ในตัว)
static DidiNowCal cal = {};
static volatile bool calDirty = false;
static void calLoad() {
  if (prefs.getBytes("cal", &cal, sizeof(cal)) != sizeof(cal) || cal.magic != DIDINOW_MAGIC) {
    memset(&cal, 0, sizeof(cal)); cal.magic = DIDINOW_MAGIC; dnCalDefault(cal);
  }
  for (int i = 0; i < DN_NCAL; i++) {   // กันค่าเพี้ยน
    if (!(cal.g[i] > 0.2f && cal.g[i] < 5.f)) cal.g[i] = 1;
    if (!(fabsf(cal.o[i]) < 500.f)) cal.o[i] = 0;
  }
  cal.type = DN_CAL; cal.set = 0;
}
static inline float calc(int i, float v) {
  if (v <= -998.f) return v;
  return v * cal.g[i] + cal.o[i];
}
// ---- โหมดวัดแรงม้า: ถามแค่รอบ/ความเร็ว/TPS ให้ถี่ที่สุด (แอปต่ออายุทุก 1 วิ)
static volatile uint32_t dynoUntil = 0;
static inline bool dynoOn() { return dynoUntil && (int32_t)(dynoUntil - millis()) > 0; }
// ---- อัปเดตเฟิร์มแวร์ทาง BLE (แอปส่งไฟล์ .bin มาทีละ 160 ไบต์ แบบรอตอบรับ)
static volatile bool otaOn = false, otaStNew = false, otaReboot = false;
static volatile uint32_t otaLast = 0, otaGot = 0;   // otaGot = ไบต์ที่รับแล้ว (Update.progress() นับเฉพาะที่เขียนลงแฟลชครบ 4 KB)
static DidiNowOtaSt otaSt = {};
static void otaStatus(uint8_t st, uint8_t err, const char* msg) {
  otaSt.magic = DIDINOW_MAGIC; otaSt.type = DN_OTAST; otaSt.state = st; otaSt.err = err;
  otaSt.off = Update.progress();
  otaSt.size = st == DN_OTAS_IDLE ? ESP.getFreeSketchSpace() : Update.size();
  strlcpy(otaSt.msg, msg, sizeof(otaSt.msg));
  otaStNew = true;   // ส่งจาก loop (ไม่ส่งจากใน callback ของ BLE)
}
static void otaFail(const char* why) {
  char m[40];
  snprintf(m, sizeof(m), "%s (%u)", why, (unsigned)Update.getError());
  uint8_t e = Update.getError();
  Update.abort();
  otaOn = false;
  otaStatus(DN_OTAS_ERR, e ? e : 99, m);
  Serial.printf("[ota] FAILED: %s\n", m);
}
static void otaCmd(const DidiNowOta* o, int n) {
  otaLast = millis();
  switch (o->op) {
    case DN_OTA_INFO:   // ระหว่างรับไฟล์: บอกว่ารับไปแล้วกี่ไบต์ (แอปส่งต่อจากตรงนั้นได้ ถ้าสัญญาณสะดุด)
      if (!otaOn) otaStatus(DN_OTAS_IDLE, 0, FW_VER);
      else { otaStatus(DN_OTAS_RECV, 0, "receiving"); otaSt.off = otaGot; }
      break;
    case DN_OTA_BEGIN: {
      if (otaOn) Update.abort();
      uint32_t size = o->off;
      if (!size || size > ESP.getFreeSketchSpace()) { otaOn = false; otaStatus(DN_OTAS_ERR, 98, "file too big"); break; }
      if (!Update.begin(size, U_FLASH)) { otaFail("begin"); break; }
      if (o->len == 32) { char md5[33]; memcpy(md5, o->data, 32); md5[32] = 0; Update.setMD5(md5); }
      otaOn = true;
      otaGot = 0;
      Serial.printf("[ota] begin %u bytes\n", (unsigned)size);
      otaStatus(DN_OTAS_RECV, 0, "receiving");
      break;
    }
    case DN_OTA_DATA: {
      if (!otaOn) break;
      // ตำแหน่งต้องต่อจากที่รับแล้ว (แอปรุ่นแรกส่งค่าแบบ Update.progress() — รับได้ทั้งสองแบบ)
      if (o->off != otaGot && o->off != Update.progress()) { otaFail("offset"); break; }
      if (o->len > DN_OTA_CHUNK || n < (int)offsetof(DidiNowOta, data) + o->len) { otaFail("short"); break; }
      if (Update.write((uint8_t*)o->data, o->len) != o->len) { otaFail("write"); break; }
      otaGot += o->len;
      if ((Update.progress() & 0x3FFF) < o->len) otaStatus(DN_OTAS_RECV, 0, "receiving");   // ทุก 16 KB
      break;
    }
    case DN_OTA_DATA2: {   // แอปรุ่นใหม่: ตำแหน่งเป็นไบต์จริง · ส่งซ้ำ (ตอบรับหาย) = รับไว้เฉย ๆ ไม่เขียนซ้ำ
      if (!otaOn) break;
      if (o->off + o->len <= otaGot) break;
      if (o->off != otaGot) { otaFail("offset"); break; }
      if (o->len > DN_OTA_CHUNK || n < (int)offsetof(DidiNowOta, data) + o->len) { otaFail("short"); break; }
      if (Update.write((uint8_t*)o->data, o->len) != o->len) { otaFail("write"); break; }
      otaGot += o->len;
      if ((otaGot & 0x3FFF) < o->len) { otaStatus(DN_OTAS_RECV, 0, "receiving"); otaSt.off = otaGot; }
      break;
    }
    case DN_OTA_END:
      if (!otaOn) break;
      if (!Update.end(false)) { otaFail(Update.getError() == UPDATE_ERROR_MD5 ? "MD5 mismatch" : "verify"); break; }
      otaOn = false;
      otaStatus(DN_OTAS_DONE, 0, "OK - rebooting");
      Serial.println("[ota] done -> reboot");
      otaReboot = true;
      break;
    case DN_OTA_ABORT:
      if (otaOn) { Update.abort(); otaOn = false; }
      otaStatus(DN_OTAS_IDLE, 0, FW_VER);
      break;
  }
}
// คำสั่งจากจอ/แอป (มาทาง BLE หรือ ESP-NOW)
// ---------------------------------------------------------------- ดักฟังบัส CAN (ฟังอย่างเดียว) → ส่งเฟรมให้แอป
static volatile uint8_t capMode = 0, capBaud = 0;   // capMode 0 = ไม่ดัก
static volatile uint32_t capUntil = 0;
static bool capOn = false;                          // obdTask เปิด TWAI แบบฟังอย่างเดียวแล้ว
static uint8_t capKbps10 = 0;
static portMUX_TYPE capMux = portMUX_INITIALIZER_UNLOCKED;
static DidiNowCapFrame capQ[64];
static volatile uint8_t capH = 0, capT = 0;          // คิววน (obdTask ใส่ · loop ส่ง)
static volatile uint16_t capDrop = 0;
static void capSet(uint16_t id) {
  uint8_t m = id & 0x0F;
  if (m == 0) { capUntil = 0; return; }
  capMode = m;
  capBaud = (id >> 4) & 0x0F;
  capUntil = millis() + 5000;
}
static inline bool capWant() { return capUntil && (int32_t)(capUntil - millis()) > 0; }
static bool capPush(const twai_message_t& fr) {   // คืน false = คิวเต็ม (เฟรมนี้ไม่ได้ส่ง)
  DidiNowCapFrame f;
  f.id = fr.identifier | (fr.extd ? 0x80000000u : 0);
  f.t = (uint16_t)millis();
  f.dlc = fr.data_length_code > 8 ? 8 : fr.data_length_code;
  memset(f.d, 0, 8);
  memcpy(f.d, fr.data, f.dlc);
  portENTER_CRITICAL(&capMux);
  uint8_t nh = (capH + 1) & 63;
  bool ok = nh != capT;
  if (!ok) { if (capDrop < 65535) capDrop++; }
  else { capQ[capH] = f; capH = nh; }
  portEXIT_CRITICAL(&capMux);
  return ok;
}
// ข้อความวินิจฉัย: ถามทุกกล่อง / ถามตรง / คำตอบ (11 บิต 7DF · 7E0-7EF · 29 บิต 18DA / 18DB)
static inline bool capDiag(const twai_message_t& fr) {
  if (fr.extd) return (fr.identifier >> 16) == 0x18DA || (fr.identifier >> 16) == 0x18DB;
  return fr.identifier == 0x7DF || (fr.identifier >= 0x7E0 && fr.identifier <= 0x7EF);
}
// ทุก ID: ส่งเฉพาะตอนข้อมูลเปลี่ยน (บัสรถใหม่ 1,000+ เฟรม/วิ ส่งหมดไม่ไหว)
//  คิวเต็ม = ยังไม่จำว่าส่งแล้ว → เฟรมถัดไปของ ID นั้นลองส่งใหม่ (ไม่งั้น ID ที่ค่านิ่งจะไม่มีวันไปถึงแอป)
static int capN = 0;      // เริ่มดักรอบใหม่ = 0 (ส่งค่าปัจจุบันของทุก ID ให้แอปก่อน 1 ครั้ง)
static void capAll(const twai_message_t& fr) {
  static uint32_t ids[96];
  static uint8_t last[96][9];
  uint32_t id = fr.identifier | (fr.extd ? 0x80000000u : 0);
  uint8_t dlc = fr.data_length_code > 8 ? 8 : fr.data_length_code;
  int i = 0;
  while (i < capN && ids[i] != id) i++;
  if (i < capN && last[i][0] == dlc && !memcmp(&last[i][1], fr.data, dlc)) return;
  if (!capPush(fr) || i >= 96) return;
  if (i == capN) capN++;
  ids[i] = id; last[i][0] = dlc; memcpy(&last[i][1], fr.data, dlc);
}
// obdTask: เปิด / ฟัง / ปิด
static void capLoop() {
  if (!capOn) {
    disconnect();
    static const uint32_t CAP_BR[4] = {0, 500000, 250000, 1000000};
    uint32_t tryBr[2] = {500000, 250000};
    int nb = 2;
    if (capBaud >= 1 && capBaud <= 3) { tryBr[0] = CAP_BR[capBaud]; nb = 1; }
    capKbps10 = 0;
    for (int i = 0; i < nb && !capKbps10; i++) {
      if (!canobd::start(PIN_CAN_TX, canRx, tryBr[i], true)) continue;   // ฟังอย่างเดียว · รับทุก ID
      if (nb == 1 || canobd::sniff(400)) capKbps10 = tryBr[i] / 10000;   // เห็นเฟรม + ไม่มี error = ความเร็วถูก
      else canobd::stop();
    }
    if (!capKbps10) { canobd::start(PIN_CAN_TX, canRx, tryBr[0], true); capKbps10 = 0; }
    capOn = true;
    capN = 0;
    carLink = DN_LINK_WAIT;
    Serial.printf("[cap] listen-only %uk mode %d\n", (unsigned)capKbps10 * 10, capMode);
  }
  twai_message_t fr;
  for (int k = 0; k < 32 && twai_receive(&fr, pdMS_TO_TICKS(k ? 0 : 20)) == ESP_OK; k++) {
    if (capMode != 1) capAll(fr);
    else if (capDiag(fr)) capPush(fr);
  }
}
static void capEnd() {
  if (!capOn) return;
  canobd::stop();
  capOn = false;
  carLink = DN_LINK_WAIT;
  Serial.println("[cap] stop -> OBD");
}
// loop: ส่งเฟรมในคิว (ทีละไม่เกิน 10 เฟรม · ทุก 20 ms หรือคิวเต็มพอ)
static void sendCap(uint32_t now) {
  static uint32_t last = 0;
  if (!capOn) return;
  uint8_t have = (capH - capT) & 63;
  if (!have && now - last < 500) return;   // ไม่มีเฟรม: ส่งแพ็กเก็ตว่างทุก 0.5 วิ (บอกว่ายังดักอยู่ + ความเร็วบัส)
  if (have && have < DN_NCAPFR && now - last < 20) return;
  last = now;
  DidiNowCapFr m = {};
  m.magic = DIDINOW_MAGIC; m.type = DN_CAPFR; m.kbps10 = capKbps10;
  portENTER_CRITICAL(&capMux);
  while (m.n < DN_NCAPFR && capT != capH) { m.f[m.n++] = capQ[capT]; capT = (capT + 1) & 63; }
  m.drop = capDrop > 255 ? 255 : capDrop;
  capDrop = 0;
  portEXIT_CRITICAL(&capMux);
  tx(&m, offsetof(DidiNowCapFr, f) + m.n * sizeof(DidiNowCapFrame));
}

// ---------------------------------------------------------------- ฟังไฟเลี้ยว / ไฟหน้า (เฟรมที่รถส่งเอง) พร้อมอ่าน OBD → ส่งให้แอปถอดค่า
static volatile bool cwNew = false;      // รายการเปลี่ยน → obdTask เช็กตัวกรอง
static volatile uint32_t cwSeen = 0;     // แอปส่งรายการมาล่าสุด
static void watchCmd(const uint8_t* d, int n) {
  const DidiNowWatch* w = (const DidiNowWatch*)d;
  int k = min<int>(w->n, min<int>(CanWatch::MAX, (n - (int)offsetof(DidiNowWatch, e)) / CanWatch::ENT));
  portENTER_CRITICAL(&canobd::cwMux);
  if (canobd::cw.set(w->e, k)) cwNew = true;
  portEXIT_CRITICAL(&canobd::cwMux);
  cwSeen = millis();
}
static void sendWatch(uint32_t now) {
  static uint32_t last = 0;
  if (!canobd::cw.n || demo || capOn || carLink != DN_LINK_OK) return;
  if ((int32_t)(now - cwSeen) > 40000) { canobd::cw.n = 0; return; }   // แอปปิดไปแล้ว
  if (now - last < (canobd::cw.dirty() ? 40 : 500)) return;
  last = now;
  DidiNowCapFr m = {};
  m.magic = DIDINOW_MAGIC; m.type = DN_WATCHFR; m.kbps10 = proto;
  portENTER_CRITICAL(&canobd::cwMux);
  for (int i = 0; i < canobd::cw.n; i++) {
    CanWatch::Ent& x = canobd::cw.e[i];
    x.dirty = false;
    if (!canobd::cw.fresh(i, now)) continue;
    DidiNowCapFrame& f = m.f[m.n++];
    f.id = x.id; f.t = (uint16_t)x.at; f.dlc = x.dlc;
    memcpy(f.d, x.d, 8);
  }
  portEXIT_CRITICAL(&canobd::cwMux);
  tx(&m, offsetof(DidiNowCapFr, f) + m.n * sizeof(DidiNowCapFrame));
}

static void gotCmd(const uint8_t* d, int n) {
  if (n < (int)sizeof(DidiNowCmd)) return;
  const DidiNowCmd* c = (const DidiNowCmd*)d;
  if (c->magic != DIDINOW_MAGIC) return;
  if (c->type == DN_WIFI) { c3wifi::command(d, n); return; }
  if (c->type == DN_WATCH) { watchCmd(d, n); return; }
  if (c->type == DN_GWCMD && c->cmd == DN_CMD_DYNO) { dynoUntil = millis() + 2500; return; }
  if (c->type == DN_GWCMD && c->cmd == DN_CMD_REBOOT) { rebootAt = millis() + 400; return; }   // แอป/พิทสั่งรีเซ็ต Superlink
  if (c->type == DN_GWCMD && c->cmd == DN_CMD_CAPTURE) { capSet(c->id); return; }   // ดักฟังบัส CAN (แอปส่งซ้ำเป็นระยะ)
  if (c->type == DN_GWCMD && c->cmd == DN_CMD_RESCAN) { rescanWant = true; return; }           // ลืมรถคันนี้ แล้วหา/เรียนรู้ใหม่   // แอป/พิทสั่งรีเซ็ต Superlink
  if (c->type == DN_GWCMD && (c->cmd == DN_CMD_MODE_LINK || c->cmd == DN_CMD_MODE_MAXX || c->cmd == DN_CMD_MODE_FT || c->cmd == DN_CMD_MODE_ECUAUTO ||
                                c->cmd == DN_CMD_MODE_HALTECH || c->cmd == DN_CMD_MODE_MOTEC)) {
    uint8_t k = c->cmd == DN_CMD_MODE_LINK ? 1 : c->cmd == DN_CMD_MODE_MAXX ? 2 : c->cmd == DN_CMD_MODE_FT ? 3
              : c->cmd == DN_CMD_MODE_HALTECH ? 5 : c->cmd == DN_CMD_MODE_MOTEC ? 6 : 4;
    uint32_t id = c->id ? c->id : (k == 2 ? 0x520 : k >= 5 ? linkId : 1000);
    if (ecuKind != k || id != linkId) { linkId = id; linkWant = k; }   // ทำใน obdTask (ไม่ยุ่ง TWAI จาก callback)
    return;
  }
  if (c->type == DN_GWCMD && c->cmd == DN_CMD_MODE_AUTO && linkMode) linkWant = 255;
  if (c->type == DN_GWCMD) { pendId = c->id; pendCmd = c->cmd; return; }
  if (c->type == DN_OTA && n >= (int)offsetof(DidiNowOta, data)) { otaCmd((const DidiNowOta*)d, n); return; }
  if (c->type == DN_RAWREQ && n >= (int)sizeof(DidiNowRaw) && !rawPending) {
    memcpy(&pendRaw, d, sizeof(pendRaw));
    rawPending = true;
  }
  if (c->type == DN_BLKSET && n >= (int)offsetof(DidiNowBlkSet, did)) {
    const DidiNowBlkSet* b = (const DidiNowBlkSet*)d;
    int k = min<int>(b->n, DN_NBLK);
    k = min<int>(k, (n - (int)offsetof(DidiNowBlkSet, did)) / 2);
    portENTER_CRITICAL(&blkMux);
    if (b->scan) {
      for (int i = 0; i < k; i++) scDid[i] = b->did[i];
      scN = k; scI = 0; scHdr = b->hdr; scOn = k > 0;
    } else {
      // แอปส่งรายการเดิมซ้ำเป็นระยะ (บอกว่ายังอยู่) → ล้างตัวนับ "ไม่ตอบ" เฉพาะตอนรายการเปลี่ยนจริง
      bool chg = k != blkN || b->hdr != blkHdr;
      for (int i = 0; i < k; i++) { chg |= blkDid[i] != b->did[i]; blkDid[i] = b->did[i]; }
      if (chg) blkReset = true;
      blkN = k; blkHdr = b->hdr; blkGap = b->gap10 * 10; blkSeen = millis();
    }
    portEXIT_CRITICAL(&blkMux);
    return;
  }
  if (c->type == DN_CAL && n >= (int)sizeof(DidiNowCal) && ((const DidiNowCal*)d)->set == 1) {
    const DidiNowCal* k = (const DidiNowCal*)d;
    bool ch = false;
    for (int i = 0; i < DN_NCAL; i++) {
      float g = (k->g[i] > 0.2f && k->g[i] < 5.f) ? k->g[i] : 1, o = fabsf(k->o[i]) < 500.f ? k->o[i] : 0;
      if (g != cal.g[i] || o != cal.o[i]) { cal.g[i] = g; cal.o[i] = o; ch = true; }
    }
    if (ch) { cal.ver++; calDirty = true; }
    return;
  }
  if (c->type == DN_CUSTSET && n >= (int)sizeof(DidiNowCustSet)) {
    const DidiNowCustSet* cs = (const DidiNowCustSet*)d;
    if (cs->slot >= DN_NCUST_ALL) return;
    portENTER_CRITICAL(&custMux);
    bool same = !memcmp(&cust[cs->slot], cs, sizeof(DidiNowCustSet));
    if (!same) {
      memcpy(&cust[cs->slot], cs, sizeof(DidiNowCustSet));
      cust[cs->slot].fml[sizeof(cs->fml) - 1] = 0; cust[cs->slot].name[11] = 0; cust[cs->slot].unit[5] = 0;
      custT[cs->slot] = 0;
      custBad[cs->slot] = 0;
      custNext[cs->slot] = 0;
      custDirty |= 1u << cs->slot;
    }
    portEXIT_CRITICAL(&custMux);
  }
}
static void tx(const void* p, size_t n) {
#if USE_BLE
  c3ble::send(p, n);
#endif
#if USE_ESPNOW
  static const uint8_t BCAST[6] = {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF};
  esp_now_send(BCAST, (const uint8_t*)p, n);
#endif
}
#if USE_ESPNOW
static void onRecv(const esp_now_recv_info_t*, const uint8_t* d, int n) { gotCmd(d, n); }
static bool nowBegin() {
  static const uint8_t BCAST[6] = {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF};
  WiFi.mode(WIFI_STA);
  WiFi.disconnect();
  esp_wifi_set_promiscuous(true);
  esp_wifi_set_channel(DIDINOW_CHANNEL, WIFI_SECOND_CHAN_NONE);   // ช่องเดียวกับจอ S3 (SoftAP ช่อง 1)
  esp_wifi_set_promiscuous(false);
  if (esp_now_init() != ESP_OK) return false;
  esp_now_peer_info_t p = {};
  memcpy(p.peer_addr, BCAST, 6);
  p.channel = DIDINOW_CHANNEL;
  p.ifidx = WIFI_IF_STA;
  if (esp_now_add_peer(&p) != ESP_OK) return false;
  esp_now_register_recv_cb(onRecv);
  return true;
}
#endif
static void sendData() {
  DidiNowGw m = {};
  m.magic = DIDINOW_MAGIC; m.type = DN_GW; m.seq = seq++;
  m.link = demo ? DN_LINK_DEMO : carLink;
  m.proto = demo ? DN_P_DEMO : proto;
  m.afrMode = R.afrMode; m.rate = rate; m.rpmT = R.rpmT;
  // ค่าที่ปรับแล้ว (gain / offset ตั้งจากแอปหรือจอ S3)
  m.rpm = fmaxf(0, calc(DC_RPM, R.rpm)); m.spd = fmaxf(0, calc(DC_SPD, R.spd));
  m.ect = calc(DC_ECT, R.ect); m.iat = calc(DC_IAT, R.iat); m.volt = calc(DC_VOLT, R.volt);
  m.load = calc(DC_LOAD, R.load); m.tps = fminf(100, fmaxf(0, calc(DC_TPS, R.tps)));
  m.map = calc(DC_MAP, R.map); m.maf = fmaxf(0, calc(DC_MAF, R.maf)); m.fuel = R.fuel; m.stft = R.stft;
  m.afr = R.afrMode == 2 ? R.afr : calc(DC_AFR, R.afr);
  m.timing = calc(DC_TIMING, R.timing); m.oil = calc(DC_OIL, R.oil);
  readWb();
  m.wb = demo ? (R.tps > 20 ? 12.4f : 14.6f) + sinf(millis() / 400.f) * .2f : wbAfr;
  tx(&m, sizeof(m));
}
// ค่า Custom ทุกช่อง (4 ครั้ง/วินาที) + ชื่อ/หน่วยทีละช่อง + คำตอบดิบที่ได้ใหม่
static void sendCust(uint32_t now) {
  static uint32_t tv = 0, ti = 0;
  static int si = 0;
  if (now - tv >= 250) {
    tv = now;
    DidiNowCust m = {};
    m.magic = DIDINOW_MAGIC; m.type = DN_CUST;
    for (int i = 0; i < DN_NCUST_ALL; i++) {
      if (!cust[i].on) continue;
      bool hi = i >= DN_NCUST;
      uint8_t b = 1 << (hi ? i - DN_NCUST : i);
      float v = NAN;
      if (demo) v = (i == 4 ? 72 : 40 + i * 9) + sinf(now / 2000.f + i) * 3;
      else if (custT[i] && now - custT[i] < 5000) v = i == 4 ? calc(DC_CVT, custV[i]) : custV[i];
      if (hi) { m.on2 |= b; if (!isnan(v)) { m.v2[i - DN_NCUST] = v; m.have2 |= b; } }
      else { m.on |= b; if (!isnan(v)) { m.v[i] = v; m.have |= b; } }
    }
    if (m.on || m.on2) tx(&m, sizeof(m));
  }
  if (now - ti >= 600) {
    ti = now;
    DidiNowCustInfo m = {};
    m.magic = DIDINOW_MAGIC; m.type = DN_CUSTINFO; m.slot = si;
    portENTER_CRITICAL(&custMux);
    m.on = cust[si].on; m.dec = cust[si].dec; m.lo = cust[si].lo; m.hi = cust[si].hi;
    memcpy(m.name, cust[si].name, sizeof(m.name)); memcpy(m.unit, cust[si].unit, sizeof(m.unit));
    portEXIT_CRITICAL(&custMux);
    tx(&m, sizeof(m));
    // ข้ามช่องเพิ่มที่ปิดอยู่ (ไม่ให้ชื่อช่องที่ใช้จริงมาช้า)
    do si = (si + 1) % DN_NCUST_ALL; while (si >= DN_NCUST && !cust[si].on);
  }
  static uint32_t tc = 0;
  if (now - tc >= 2000 || calDirty) {   // ค่าปรับปัจจุบัน → ทุกจอ (เมนูของจอ/แอปโชว์ค่าตรงกัน)
    tc = now;
    if (calDirty) { calDirty = false; prefs.putBytes("cal", &cal, sizeof(cal)); Serial.printf("[cal] saved v%u\n", cal.ver); }
    DidiNowCal m = cal;
    m.magic = DIDINOW_MAGIC; m.type = DN_CAL; m.set = 0;
    tx(&m, sizeof(m));
  }
  uint16_t nr = custRawNew;
  for (int i = 0; i < DN_NCUST_ALL && nr; i++) if (nr & (1u << i)) { custRawNew &= ~(1u << i); tx(&custRaw[i], sizeof(custRaw[i])); break; }
}
static void sendCar() {
  DidiNowCar m = {};
  m.magic = DIDINOW_MAGIC; m.type = DN_CAR;
  m.state = carState; m.proto = proto; m.nCars = carCountV;
  m.bad = carP.bad; m.good = carP.good | coreGood; m.nPids = pidCount();
  strlcpy(m.vin, carVin, sizeof(m.vin));
  tx(&m, sizeof(m));
}
static void sendInfo() {
  DidiNowInfo m = {};
  m.magic = DIDINOW_MAGIC; m.type = DN_GWINFO;
  strlcpy(m.text, diag, sizeof(m.text));
  tx(&m, sizeof(m));
}
static void sendDtc(uint8_t cmd, uint16_t id, bool ok, char codes[16][6], int n) {
  DidiNowDtc r = {};
  r.magic = DIDINOW_MAGIC; r.type = DN_DTC; r.ok = ok; r.cmd = cmd; r.id = id;
  for (int i = 0; i < n && i < 16; i++) { strlcpy(r.codes[i], codes[i], 6); r.n++; }
  for (int k = 0; k < 3; k++) { tx(&r, sizeof(r)); delay(20); }
}
// header จากแอป (16 บิต): 0x000-0x7FF = CAN 11 บิต · 0xF0xx = Honda/ISO 29 บิต 18DA xx F1 (xx = กล่อง เช่น 1E เกียร์, 10 เครื่อง)
static uint32_t hdrOf(uint16_t h) { return (h & 0xFF00) == 0xF000 ? (0x18DA00F1UL | ((uint32_t)(h & 0xFF) << 8)) : h; }
// ถาม Custom PID ช่องถัดไปที่ถึงคิว แล้วคิดสูตร
// ช่องที่ไม่มีใครตอบ / ตอบปฏิเสธ (7F) → เว้นระยะถามนานขึ้นเรื่อย ๆ (สูงสุด 10 วิ) ไม่ให้ค่าหลัก (รอบ/ความเร็ว) ช้าลง
static bool pollCust() {   // คืน true = รอบนี้ถามรถไปแล้ว
  static int ci = 0;
  uint32_t now = millis();
  for (int g = 0; g < DN_NCUST_ALL; g++) {
    int i = ci;
    ci = (ci + 1) % DN_NCUST_ALL;
    DidiNowCustSet c;
    portENTER_CRITICAL(&custMux); c = cust[i]; portEXIT_CRITICAL(&custMux);
    if (!c.on || c.len < 1 || c.len > 7) { custBad[i] = 0; custNext[i] = 0; continue; }
    if (custT[i] == 0 && custBad[i] == 0) custNext[i] = 0;          // เพิ่งตั้งค่าใหม่ → ถามทันที
    if ((int32_t)(now - custNext[i]) < 0) continue;
    DidiNowCustRaw r = {};
    r.magic = DIDINOW_MAGIC; r.type = DN_CUSTRAW; r.slot = i;
    // คำตอบยาวได้ถึง 64 ไบต์ (ค่าที่อยู่ท้ายก้อน เช่น AZ) · ส่งให้แอปดูแค่ 48 ไบต์แรก
    static uint8_t rb[64];
    int rn;
    if (dnIsCan(proto)) {
      uint32_t to = c.hdr ? hdrOf(c.hdr) : canobd::defTx();
      rn = canobd::requestTo(to, c.data, c.len, rb, sizeof(rb), 150);
    } else if (c.hdr && c.hdr != 0x7DF && c.hdr != 0x7E0) {
      rn = -2;
    } else {
      rn = ask(c.data, c.len, rb, sizeof(rb), 250, true);
    }
    if (rn < -2) rn = -1;
    r.n = rn > (int)sizeof(r.data) ? (int)sizeof(r.data) : rn;
    if (rn > 0) memcpy(r.data, rb, r.n);
    bool ok = false;
    // ข้อมูล = หลัง SID+0x40 และ echo ของคำสั่ง (เหมือน parseUds ในแอป)
    if (rn > c.len && rb[0] == (uint8_t)(c.data[0] + 0x40) && !memcmp(rb + 1, c.data + 1, c.len - 1)) {
      float v;
      if (custeval::eval(c.fml, rb + c.len, rn - c.len, &v)) { custV[i] = v; custT[i] = millis(); ok = true; }
    }
    if (ok) { custBad[i] = 0; custNext[i] = millis() + (i == 4 ? 900 : 400); }
    else {
      if (custBad[i] < 20) custBad[i]++;
      uint32_t wait = r.n == -2 ? 10000 : min<uint32_t>(10000, 600UL * custBad[i] * custBad[i]);
      custNext[i] = millis() + wait;
    }
    custRaw[i] = r;
    custRawNew |= 1u << i;
    return true;
  }
  return false;
}

// Custom PID: ถามรถด้วยคำสั่ง/ID ที่จอขอมา แล้วตอบคำตอบดิบกลับไป
// ถามก้อนข้อมูล 1 ก้อน (22 + DID) แล้วส่งคำตอบดิบให้แอป
// คืน true = ได้ข้อมูลจริง (62 ..) · false = ไม่ตอบ / ปฏิเสธ (7F) / รถ K-Line
static int blkLast = 0;   // ความยาวคำตอบล่าสุดของ askBlk (รวม 62 DID DID)
static bool askBlk(uint16_t hdr, uint16_t did, uint8_t scan) {
  DidiNowBlk m = {};
  m.magic = DIDINOW_MAGIC; m.type = DN_BLK; m.scan = scan; m.did = did;
  if (dnIsCan(proto)) {
    uint8_t q[3] = {0x22, (uint8_t)(did >> 8), (uint8_t)(did & 0xFF)};
    uint32_t to = hdr ? hdrOf(hdr) : canobd::defTx();
    int r = canobd::requestTo(to, q, 3, m.data, sizeof(m.data), BLK_TMO);
    m.n = r < 0 ? -1 : (int8_t)min<int>(r, sizeof(m.data));
  } else {
    m.n = -2;
  }
  tx(&m, sizeof(m));
  blkLast = m.n;
  return m.n > 0 && m.data[0] == 0x62;
}
// ถามหลายก้อนในคำสั่งเดียว (แบบ HDS: 22 D1 D2 D3) · คำถาม ≤ 7 ไบต์ = 3 ก้อน (เฟรมเดียว)
//  คำตอบ 62 D1 <ข้อมูล> D2 <ข้อมูล> ... แยกตามความยาวที่เรียนไว้ แล้วส่งให้แอปทีละก้อน (แพ็กเก็ตเดิม) · คืน false = ใช้ไม่ได้
static bool askBlkMulti(uint16_t hdr, const int* ix, int n) {
  uint8_t q[7] = {0x22};
  for (int k = 0; k < n; k++) { q[1 + k * 2] = blkDid[ix[k]] >> 8; q[2 + k * 2] = blkDid[ix[k]] & 0xFF; }
  static uint8_t rb[200];
  uint32_t to = hdr ? hdrOf(hdr) : canobd::defTx();
  int r = canobd::requestTo(to, q, 1 + 2 * n, rb, sizeof(rb), BLK_TMO);
  if (r < 3 || rb[0] != 0x62) return false;
  int p = 1;
  for (int k = 0; k < n; k++) {
    int L = blkLen[ix[k]];
    if (p + 2 + L > r || rb[p] != q[1 + k * 2] || rb[p + 1] != q[2 + k * 2]) return false;   // ความยาว / ลำดับไม่ตรง
    p += 2 + L;
  }
  p = 1;
  for (int k = 0; k < n; k++) {
    int L = blkLen[ix[k]];
    DidiNowBlk m = {};
    m.magic = DIDINOW_MAGIC; m.type = DN_BLK; m.scan = 0; m.did = blkDid[ix[k]];
    m.data[0] = 0x62;
    int c = min<int>(2 + L, sizeof(m.data) - 1);
    memcpy(m.data + 1, rb + p, c);
    m.n = (int8_t)(1 + c);
    tx(&m, sizeof(m));
    p += 2 + L;
  }
  return true;
}
// สแกนก่อน (ถามติดกันจนครบชุด) · ไม่งั้นถามวนตามรายการ เว้นระยะตามที่แอปตั้ง · คืน true = ใช้รอบนี้ถามไปแล้ว
static bool pollBlk() {
  if (scOn) {
    uint16_t d, h;
    bool last;
    portENTER_CRITICAL(&blkMux);
    d = scDid[scI]; h = scHdr; scI++;
    last = scI >= scN;
    if (last) scOn = false;
    portEXIT_CRITICAL(&blkMux);
    askBlk(h, d, 1);
    if (last) {
      DidiNowBlk e = {};
      e.magic = DIDINOW_MAGIC; e.type = DN_BLK; e.scan = 2; e.n = 0;
      tx(&e, sizeof(e));
    }
    return true;
  }
  static uint32_t lastAsk = 0;
  static uint8_t bi = 0;
  if (blkReset) { blkReset = false; memset(blkBad, 0, sizeof(blkBad)); memset(blkNext, 0, sizeof(blkNext)); memset(blkLen, 0, sizeof(blkLen)); blkMultiOff = false; }
  if (!blkN) return false;
  if ((int32_t)(millis() - blkSeen) > 45000) { blkN = 0; return false; }   // แอปไม่อยู่แล้ว → หยุด ค่าหลักกลับมาเร็วเท่าเดิม
  // ถี่สุด (gap 0): ถามได้ทุกครั้งที่ถึงคิวงานเสริม (สลับกับค่าหลักตาม FAST_PER_EXTRA ใน obdTask)
  if (blkGap && millis() - lastAsk < blkGap) return false;
  // หาก้อนถัดไปที่ถึงเวลาถาม (ก้อนที่ไม่ตอบ = เว้นห่างขึ้นเรื่อย ๆ ไม่ให้ทุกรอบเสียเวลารอจน timeout)
  uint32_t now = millis();
  int n, idx = -1;
  uint16_t d = 0, h;
  portENTER_CRITICAL(&blkMux);
  n = blkN; h = blkHdr;
  for (int g = 0; g < n; g++) {
    int i = (bi + g) % n;
    if ((int32_t)(now - blkNext[i]) >= 0) { idx = i; d = blkDid[i]; break; }
  }
  portEXIT_CRITICAL(&blkMux);
  if (idx < 0) return false;                           // ทุกก้อนยังพักอยู่ → ไปถามค่าหลักแทน
  bi = idx + 1;
  lastAsk = now;
  // ก้อนถัด ๆ ไปที่ถึงคิว + รู้ความยาวแล้ว → ถามรวมทีละ 3 ก้อน (เร็วกว่าถามทีละก้อน ~2-3 เท่า · ค่าหลักไม่ช้าลง)
  if (dnIsCan(proto) && !blkMultiOff && blkLen[idx] && blkLen[idx] <= 64) {
    int ix[3] = {idx, 0, 0}, gn = 1;
    for (int g = 1; g < n && gn < 3; g++) {
      int i = (idx + g) % n;
      if (blkLen[i] && blkLen[i] <= 64 && (int32_t)(now - blkNext[i]) >= 0) ix[gn++] = i;
    }
    if (gn >= 2) {
      if (askBlkMulti(h, ix, gn)) {
        for (int k = 0; k < gn; k++) { blkBad[ix[k]] = 0; blkNext[ix[k]] = 0; }
        bi = ix[gn - 1] + 1;
        return true;
      }
      blkMultiOff = true;   // กล่องนี้ไม่รับ → ถามทีละก้อนตามเดิม (จนกว่ารายการจะเปลี่ยน)
      Serial.println("[blk] multi-DID read not accepted -> single");
    }
  }
  if (askBlk(h, d, 0)) { blkBad[idx] = 0; blkNext[idx] = 0; if (blkLast > 3) blkLen[idx] = blkLast - 3; }
  else {
    if (blkBad[idx] < 20) blkBad[idx]++;
    blkNext[idx] = millis() + (blkBad[idx] < 2 ? 0 : min<uint32_t>(10000, 600UL * blkBad[idx] * blkBad[idx]));
  }
  return true;
}
static void handleRaw() {
  if (!rawPending) return;
  DidiNowRaw q = pendRaw;
  rawPending = false;
  DidiNowRawRes r = {};
  r.magic = DIDINOW_MAGIC; r.type = DN_RAWRES; r.id = q.id;
  int len = constrain(q.len, 1, 7);
  if (demo) {
    r.n = 3; r.data[0] = q.data[0] + 0x40; r.data[1] = len > 1 ? q.data[1] : 0; r.data[2] = 120;   // จำลอง: A = 120
  } else if (carLink != DN_LINK_OK) {
    r.n = -1;
  } else if (dnIsCan(proto)) {
    uint32_t to = q.hdr ? hdrOf(q.hdr) : canobd::defTx();
    r.n = canobd::requestTo(to, q.data, len, r.data, sizeof(r.data), 300);
  } else if (q.hdr && q.hdr != 0x7DF && q.hdr != 0x7E0) {
    r.n = -2;                                            // K-line: ถามกล่องอื่นไม่ได้
  } else {
    r.n = ask(q.data, len, r.data, sizeof(r.data), 400, true);
  }
  if (r.n < -2) r.n = -1;
  tx(&r, sizeof(r));
}
// ---------------------------------------------------------------- Honda K-Line (แอปสแกนตาราง Honda บนรถ K-Line)
static uint32_t hkUntil = 0;   // คุยแบบ Honda อยู่ถึงเวลานี้ (0 = ไม่ได้คุย)
static void hkEnd() {
  hkUntil = 0;
#if USE_KLINE
  kline::stop();
#endif
  disconnect();                 // ต่อ OBD ใหม่ตามปกติ
  Serial.println("[hk] end -> back to OBD");
}
static void handleHk() {
  DidiNowRaw q = pendRaw;
  rawPending = false;
  DidiNowRawRes r = {};
  r.magic = DIDINOW_MAGIC; r.type = DN_RAWRES; r.id = q.id;
#if USE_KLINE
  uint8_t op = q.data[0];
  if (dnIsCan(proto) && carLink == DN_LINK_OK) r.n = -2;            // รถ CAN ใช้หน้าสแกนเดิม
  else if (op == 1) {
    r.n = kline::hWake(q.data[1], r.data, sizeof(r.data));
    hkUntil = millis() + 5000;
    carLink = DN_LINK_WAIT;
    Serial.printf("[hk] wake kind %u -> %d bytes\n", q.data[1], r.n);
  } else if (op == 2) {
    if (!hkUntil) r.n = -3;
    else { r.n = kline::hTable(q.data[1], r.data, sizeof(r.data)); hkUntil = millis() + 5000; }
  } else if (op == 3) {
    if (hkUntil) hkEnd();
    r.n = 0;
  } else r.n = -2;
#else
  r.n = -2;
#endif
  tx(&r, sizeof(r));
}
static void handleCmd() {
  uint8_t c = pendCmd;
  if (!c) return;
  uint16_t id = pendId;
  pendCmd = 0;
  if (c == DN_CMD_MODE_DEMO || c == DN_CMD_MODE_AUTO) {
    bool d = c == DN_CMD_MODE_DEMO;
    if (d != demo) { demo = d; prefs.putBool("demo", demo); if (demo) disconnect(); Serial.printf("[mode] %s (from screen)\n", demo ? "DEMO" : "CAR"); }
    return;
  }
  char codes[16][6];
  bool run = !demo && carLink == DN_LINK_OK;
  if (c == DN_CMD_DTC_READ) {
    int n = run ? dtcRead(codes) : -1;
    if (demo) { strcpy(codes[0], "P0420"); n = 1; run = true; }   // โหมดจำลอง: ตัวอย่าง 1 รหัส
    sendDtc(c, id, n >= 0, codes, max(0, n));
    Serial.printf("[dtc] read -> %d\n", n);
  } else if (c == DN_CMD_DTC_CLEAR) {
    bool ok = demo || (run && dtcClear());
    sendDtc(c, id, ok, codes, 0);
    Serial.printf("[dtc] clear -> %d\n", ok);
  }
}

// ---------------------------------------------------------------- LED + ปุ่ม BOOT
static void led() {
  uint32_t t = millis();
  bool on;
  if (demo) on = (t / 600) % 2;
  else if (c3ble::pairOpen() && c3ble::pairCount() > 0) { uint32_t k = t % 1000; on = k < 80 || (k > 180 && k < 260); }   // กะพริบคู่ = โหมดจับคู่
  else if (carLink == DN_LINK_OK) on = (t % 1000) > 60;
  else on = (t / 120) % 2;
  digitalWrite(PIN_LED, on ? LED_ON : LED_OFF);
}
// ปุ่ม BOOT: กดค้าง 2-5 วิแล้วปล่อย = สลับโหมดจำลอง · ค้าง 6 วิ = เปิดโหมดจับคู่จอใหม่ 3 นาที
static void bootBtn() {
  static uint32_t down = 0;
  static bool done = false;
  if (digitalRead(PIN_BOOT) == LOW) {
    if (!down) down = millis();
    if (!done && millis() - down > 6000) {
      done = true;
      c3ble::openPairing(180);
      Serial.println("[pair] BOOT button -> pairing open 3 min");
    }
  } else {
    if (down && !done && millis() - down > 2000) {
      demo = !demo;
      prefs.putBool("demo", demo);
      if (demo) disconnect();
      Serial.printf("[mode] %s (BOOT button)\n", demo ? "DEMO" : "CAR");
    }
    down = 0; done = false;
  }
}

// ---------------------------------------------------------------- งานอ่านรถ (แยก task: ตอน init K-line บล็อกหลายวินาที ไม่ให้ ESP-NOW หยุดส่ง)
// ถามแล้วไม่ตอบติดกัน: CAN ที่ถามตรงกล่อง → เปลี่ยนเป็นถามทุกกล่องก่อน · ยังไม่ตอบ = หลุดจากรถ
// รถกลับมาตอบหลังเงียบไป: จดไว้ใน log ของแอป (เวลา + สาเหตุ) แล้วทำงานต่อ ไม่ต้องหารถใหม่
static void holdOver() {
  bool phys = false;
  if (!hold.onOk(&phys)) return;
  if (phys && dnIsCan(proto)) canobd::physical = true;
  char m[48];
  snprintf(m, sizeof(m), "CAN silent %ums ok #%u%s", (unsigned)(millis() - lastOk), (unsigned)hold.count, holdBusOff ? " bus-off" : "");
  holdBusOff = false;
  setDiag(m);
  infoNow = true;
}
static void lostCheck() {
#if USE_CAN
  if (dnIsCan(proto)) {
    CanHold::Act a = hold.onFails(millis() - lastOk, canobd::physical);
    if (a != CanHold::LOST) {
      if (canobd::heal()) holdBusOff = true;
      if (a == CanHold::BROADCAST) { canobd::physical = false; Serial.println("[obd] no reply from ECU -> broadcast"); }
      fails = 0;
      return;
    }
    char m[48];
    snprintf(m, sizeof(m), "CAN lost: silent %us%s", (unsigned)((millis() - lastOk) / 1000), holdBusOff ? " (bus-off)" : "");
    setDiag(m);
    infoNow = true;
  }
#endif
  Serial.println("[obd] lost car");
  disconnect();
}
// ---------------------------------------------------------------- Link ECU Generic Dash
static inline int16_t s16le(const uint8_t* d, int i) { return (int16_t)(d[i] | (d[i + 1] << 8)); }
static inline int16_t s16be(const uint8_t* d, int i) { return (int16_t)((d[i] << 8) | d[i + 1]); }
static inline void afrFromLambda(float l) { if (l > .4f && l < 2.5f) { lx[29] = l; R.afr = l * STOICH; R.afrMode = 1; } }
static void ecuHit() { uint32_t now = millis(); linkFrames++; answers++; lastOk = now; }
static inline uint16_t u16le(const uint8_t* d, int i) { return d[i] | (d[i + 1] << 8); }
static void linkParse(const twai_message_t& m) {
  if (m.data_length_code < 8 || m.data[1] != 0) return;
  const uint8_t* d = m.data;
  int idx = d[0];
  uint16_t a = u16le(d, 2), b = u16le(d, 4), c = u16le(d, 6);
  // หาเฟรมแรก (RPM · MAP · MGP+100): MAP ≈ MGP+100 ตอนบาโร ~100 kPa
  if (linkBase < 0) {
    if ((idx == 0 || idx == 1) && a < 16000 && b >= 10 && b <= 450 && abs((int)b - (int)c) <= 20) { linkBase = idx; Serial.printf("[link] frame base %d\n", idx); }
    else return;
  }
  int f = idx - linkBase + 1;   // 1-13 ตามตาราง Generic Dash
  uint32_t now = millis();
  ecuHit();
  switch (f) {
    case 1: R.rpm = a; R.rpmT = now; R.map = b; lx[0] = (float)c - 100; break;
    case 2: lx[1] = a * .1f; R.tps = b * .1f; lx[2] = c * .1f; break;
    case 3: lx[3] = a * .1f; lx[4] = b * .001f; R.ect = (float)c - 50; break;
    case 4: R.iat = (float)a - 50; R.volt = b * .01f; R.maf = c * .1f; break;
    case 5: lx[5] = a; lx[6] = (int16_t)b; R.timing = c * .1f - 100; break;
    case 6: lx[7] = (int16_t)a * .1f; lx[8] = (int16_t)b * .1f; lx[9] = (int16_t)c * -.1f; break;
    case 7:
      lx[10] = (int16_t)a * -.1f;
      if (b > 0 && b < 3000) afrFromLambda(b * .001f);
      lx[11] = c > 0 && c < 3000 ? c * .001f : -999;
      break;
    case 8: lx[12] = a; lx[13] = b; lx[14] = c; break;
    case 9: R.oil = (float)a - 50; lx[15] = b; lx[16] = c * .1f; break;
    case 10:
      lx[17] = a * .1f; lx[18] = b * .1f; lx[19] = c * .1f;
      { float fr = fmaxf(lx[16], lx[18]); if (fr >= 0) R.spd = fr; }   // ล้อหน้า (ไม่หมุนฟรี)
      break;
    case 11: lx[20] = a * 5.f; lx[21] = b * 5.f; lx[22] = c * 5.f; break;
    case 12: lx[23] = a * 5.f; lx[24] = b * 5.f; lx[25] = c * 5.f; break;
    case 13: lx[26] = a * 5.f; lx[27] = b * 5.f; lx[28] = c; break;
  }
}

// MaxxECU Default 1.2 / 1.3: ID 0x520-0x542 (เลื่อนได้) · 11 บิต · int16 ไบต์ต่ำก่อน
static void maxxParse(const twai_message_t& m) {
  if (m.extd || m.data_length_code < 8) return;
  int o = (int)m.identifier - (int)linkId + 0x520;
  if (o < 0x520 || o > 0x542) return;
  const uint8_t* d = m.data;
  int16_t a = s16le(d, 0), b = s16le(d, 2), c = s16le(d, 4), e = s16le(d, 6);
  uint16_t ua = d[0] | (d[1] << 8), ub = d[2] | (d[3] << 8), uc = d[4] | (d[5] << 8);
  ecuHit();
  switch (o) {
    case 0x520: R.rpm = a; R.rpmT = millis(); R.tps = b * .1f; R.map = c * .1f; if (lx[1] > 50) lx[0] = R.map - lx[1]; afrFromLambda(e * .001f); break;
    case 0x521: afrFromLambda(a * .001f); lx[11] = b > 0 ? b * .001f : -999; R.timing = c * .1f; lx[36] = e; break;
    case 0x522: lx[4] = ua * .001f; lx[2] = b * .1f; lx[37] = c; R.spd = e * .1f; break;
    case 0x523: lx[16] = a * .1f; lx[17] = b * .1f; lx[38] = c * .1f; break;
    case 0x527: lx[30] = e * .001f; break;
    case 0x528: lx[20] = ua; lx[21] = b * .1f; break;
    case 0x530: R.volt = a * .01f; lx[1] = b * .1f; R.iat = c * .1f; R.ect = e * .1f; break;
    case 0x531: lx[32] = a * .1f; lx[3] = ub * .1f; lx[33] = e; break;
    case 0x533: lx[33] = e; break;
    case 0x534: lx[13] = c; lx[12] = e; break;
    case 0x536: lx[5] = a; lx[15] = c * .1f; R.oil = e * .1f; break;
    case 0x537: lx[14] = ua * .1f; lx[34] = uc * .1f; lx[31] = e * .1f; break;
    case 0x540: lx[35] = c * .1f; break;
    case 0x541: lx[7] = a * .1f; lx[9] = b * .1f; lx[8] = c * .1f; lx[10] = e * .1f; break;
  }
}

// FuelTech FTCAN 2.0 · 1 Mbps · ID 29 บิต
//  แบบย่อ (100 Hz): ข้อความ 0x600-0x608 · int16 ไบต์สูงก่อน
//  แบบเต็ม (0x0FF/0x1FF/0x2FF/0x3FF · DataField 2): คู่ MeasureID + ค่า (ไว้เอาองศาไฟ / แบต / หัวฉีด ที่แบบย่อไม่มี)
static uint8_t ftBuf[256];
static int ftLen = 0, ftNeed = 0;
static uint32_t ftId = 0;
static void ftMeasure(uint16_t mid, int16_t v) {
  switch (mid) {
    case 0x0002: R.tps = v * .1f; break;
    case 0x0004: R.map = v; if (lx[1] < 50) lx[1] = 101.3f; lx[0] = R.map - lx[1]; break;   // bar ×0.001 → kPa
    case 0x0006: R.iat = v * .1f; break;
    case 0x0008: R.ect = v * .1f; break;
    case 0x000A: lx[15] = v; break;
    case 0x000C: lx[14] = v; break;
    case 0x0012: R.volt = v * .01f; break;
    case 0x0014: R.spd = v; break;
    case 0x0022: lx[5] = v; break;
    case 0x0026: afrFromLambda(v * .001f); break;
    case 0x0084: R.rpm = v < 0 ? (uint16_t)v : v; R.rpmT = millis(); break;
    case 0x0086: lx[4] = v * .01f; break;
    case 0x008A: lx[2] = v * .1f; break;
    case 0x008E: R.timing = v * .1f; break;
    case 0x02A0: lx[39] = v * .01f; break;
  }
}
static void ftParse(const twai_message_t& m) {
  if (!m.extd || m.data_length_code < 1) return;
  uint32_t id = m.identifier;
  uint16_t msg = id & 0x7FF;
  uint8_t dfid = (id >> 11) & 7;
  const uint8_t* d = m.data;
  if (dfid == 0 && msg >= 0x600 && msg <= 0x608 && m.data_length_code >= 8) {
    int16_t a = s16be(d, 0), b = s16be(d, 2), c = s16be(d, 4), e = s16be(d, 6);
    ecuHit();
    switch (msg) {
      case 0x600: R.tps = a * .1f; R.map = b; if (lx[1] < 50) lx[1] = 101.3f; lx[0] = R.map - lx[1]; R.iat = c * .1f; R.ect = e * .1f; break;
      case 0x601: lx[15] = a; lx[14] = b; lx[34] = c; lx[5] = e; break;
      case 0x602: afrFromLambda(a * .001f); R.rpm = (uint16_t)b; R.rpmT = millis(); R.oil = c * .1f; break;
      case 0x603: lx[18] = a; lx[16] = b; lx[19] = c; lx[17] = e; R.spd = fmaxf(a, b); break;
      case 0x607: lx[39] = b * .01f; lx[4] = c * .01f; break;
      case 0x608: R.oil = a * .1f; lx[35] = b * .1f; break;
    }
    return;
  }
  if (dfid != 2 || (msg & 0xFF) != 0xFF) return;   // แบบเต็ม: ข้อความ real-time 0x0FF / 0x1FF / 0x2FF / 0x3FF
  int n = m.data_length_code;
  if (d[0] == 0xFF) {                                // ก้อนเดียว: ไบต์ 1-7
    for (int i = 1; i + 4 <= n; i += 4) ftMeasure((d[i] << 8) | d[i + 1], s16be(d, i + 2));
    ecuHit();
    return;
  }
  if (d[0] == 0) {                                   // ก้อนแรกของชุด: ไบต์ 1-2 = ความยาว
    ftId = id; ftNeed = ((d[1] << 8) | d[2]) & 0x7FF; ftLen = 0;
    for (int i = 3; i < n && ftLen < (int)sizeof(ftBuf); i++) ftBuf[ftLen++] = d[i];
  } else if (id == ftId && ftNeed) {
    for (int i = 1; i < n && ftLen < (int)sizeof(ftBuf); i++) ftBuf[ftLen++] = d[i];
  } else return;
  if (ftNeed && (ftLen >= ftNeed || ftLen >= (int)sizeof(ftBuf))) {
    for (int i = 0; i + 4 <= ftLen && i + 4 <= ftNeed; i += 4) ftMeasure((ftBuf[i] << 8) | ftBuf[i + 1], s16be(ftBuf, i + 2));
    ftNeed = 0;
    ecuHit();
  }
}

// Haltech CAN Broadcast V2 · 1 Mbps · ID 11 บิต · ไบต์สูงก่อน (Elite / Nexus) · อุณหภูมิเป็น K ×0.1 · แรงดันเกจ = x/10 - 101.3
static inline uint16_t u16be(const uint8_t* d, int i) { return (d[i] << 8) | d[i + 1]; }
static inline float kelvin(uint16_t v) { return v ? v * .1f - 273.15f : -999; }
static void haltechParse(const twai_message_t& m) {
  if (m.extd || m.data_length_code < 8) return;
  const uint8_t* d = m.data;
  uint16_t a = u16be(d, 0), b = u16be(d, 2), c = u16be(d, 4), e = u16be(d, 6);
  ecuHit();
  switch (m.identifier) {
    case 0x360: R.rpm = a; R.rpmT = millis(); R.map = b * .1f; R.tps = c * .1f; if (e) lx[34] = e * .1f - 101.3f;
      lx[0] = R.map - (lx[1] > 50 ? lx[1] : 101.3f); break;
    case 0x361: if (a) lx[14] = a * .1f - 101.3f; if (b) lx[15] = b * .1f - 101.3f; break;
    case 0x362: lx[2] = a * .1f; R.timing = s16be(d, 4) * .1f; break;
    case 0x368: afrFromLambda(a * .001f); lx[11] = b > 300 && b < 3000 ? b * .001f : -999; break;
    case 0x369: lx[12] = a; break;
    case 0x36A: lx[20] = a * .01f; lx[21] = b * .01f; break;
    case 0x36C: lx[16] = a * .1f; lx[18] = b * .1f; lx[17] = c * .1f; lx[19] = e * .1f; break;
    case 0x36D: lx[9] = s16be(d, 4) * .1f; lx[10] = s16be(d, 6) * .1f; break;
    case 0x36E: lx[28] = a; break;
    case 0x370: R.spd = a * .1f; lx[7] = s16be(d, 4) * .1f; lx[8] = s16be(d, 6) * .1f; break;
    case 0x371: lx[39] = a * .001f; break;   // cc/min → L/min
    case 0x372: if (a) R.volt = a * .1f; lx[31] = c * .1f; if (e > 500) lx[1] = e * .1f; break;
    case 0x373: { float t = -999; for (int i = 0; i < 8; i += 2) t = fmaxf(t, kelvin(u16be(d, i))); lx[33] = t; } break;
    case 0x3E0: { float t;
      if ((t = kelvin(a)) > -100) R.ect = t;
      if ((t = kelvin(b)) > -100) R.iat = t;
      if ((t = kelvin(e)) > -100) R.oil = t; } break;
    case 0x3E1: lx[35] = kelvin(a); lx[3] = c * .1f; break;
    case 0x3E3: lx[32] = (s16be(d, 0) + s16be(d, 4)) * .1f; break;
    case 0x3E9: if (c) lx[30] = c * .001f; break;
    case 0x470: lx[5] = (int8_t)d[7]; break;
  }
}
// MoTeC M400 / M600 / M800 "Set 3" (PSAU0015) · สตรีมแบบ serial บน CAN ID เดียว (ปกติ 0x5F0)
//  หัว 82 81 80 · ไบต์ 3 = จำนวนค่า N · ค่าละ 2 ไบต์ ไบต์สูงก่อน · ท้ายสุด CRC32 4 ไบต์ · ตำแหน่งไบต์ตามเอกสาร (นับรวมหัว)
static uint8_t mtBuf[4 + 2 * 255 + 4];
static int mtLen = 0, mtNeed = 0, mtN = 0;
static void motecSet3(const uint8_t* p, int n) {
  int end = 4 + 2 * n;
  auto has = [&](int o) { return o + 1 < end; };
  auto s = [&](int o) { return (float)s16be(p, o); };
  if (!has(4) || u16be(p, 4) > 20000) return;
  ecuHit();
  R.rpm = u16be(p, 4); R.rpmT = millis();
  if (has(6)) R.tps = s(6) * .1f;
  if (has(8)) { R.map = s(8) * .1f; lx[0] = R.map - 101.3f; }
  if (has(10)) R.iat = s(10) * .1f;
  if (has(12)) R.ect = s(12) * .1f;
  if (has(14)) afrFromLambda(s(14) * .001f);
  if (has(16)) lx[11] = s(16) > 300 && s(16) < 3000 ? s(16) * .001f : -999;
  if (has(24)) lx[14] = s(24) * .1f;
  if (has(26)) R.oil = s(26) * .1f;
  if (has(28)) lx[15] = s(28) * .1f;
  if (has(38)) lx[33] = fmaxf(s(36), s(38));
  if (has(48)) R.volt = s(48) * .01f;
  if (has(62)) { float g = s(62) * .1f, dr = s(60) * .1f; R.spd = g > 0 ? g : dr; }
  if (has(70)) lx[32] = s(70) * .1f + (has(74) ? s(74) * .1f : 0);
  if (has(78)) lx[30] = s(78) > 0 ? s(78) * .001f : -999;
  if (has(86)) R.timing = s(86) * .1f;
  if (has(110)) lx[4] = u16be(p, 110) * .0005f;   // 0.5 µs → ms
  if (has(114)) lx[2] = s(114) * .1f;
  if (has(116)) lx[5] = s(116) / 10.f;
  if (has(154)) { int e = 0; for (int o = 124; o < 156; o++) e += __builtin_popcount(p[o]); lx[13] = e; }
}
static void motecParse(const twai_message_t& m) {
  const uint8_t* d = m.data;
  int n = m.data_length_code;
  if (n >= 4 && d[0] == 0x82 && d[1] == 0x81 && d[2] == 0x80) { mtLen = 0; mtN = d[3]; mtNeed = 4 + 2 * mtN + 4; }
  if (!mtNeed) return;
  for (int i = 0; i < n && mtLen < (int)sizeof(mtBuf); i++) mtBuf[mtLen++] = d[i];
  if (mtLen >= mtNeed) { motecSet3(mtBuf, mtN); mtNeed = 0; }
}
static inline bool motecHdr(const twai_message_t& m) { return !m.extd && m.data_length_code >= 4 && m.data[0] == 0x82 && m.data[1] == 0x81 && m.data[2] == 0x80; }

static bool ecuMatch(const twai_message_t& m) {
  if (m.rtr) return false;
  if (ecuRun == 1) return m.identifier == linkId;
  if (ecuRun == 2) return !m.extd && m.identifier >= linkId && m.identifier <= linkId + 0x22;
  if (ecuRun == 5) return !m.extd && ((m.identifier >= 0x360 && m.identifier <= 0x3EF) || (m.identifier >= 0x470 && m.identifier <= 0x472));
  if (ecuRun == 6) {
    if (m.extd) return false;
    if (!motecId && motecHdr(m)) motecId = m.identifier;   // จำ ID ที่เจอหัวชุด (ตั้งที่กล่องเป็นอะไรก็ได้)
    return motecId && m.identifier == motecId;
  }
  return m.extd && ((m.identifier >> 11) & 7) <= 2 && ((m.identifier & 0x7FF) >= 0x600 && (m.identifier & 0x7FF) <= 0x608 || (m.identifier & 0xFF) == 0xFF);
}
static void ecuParse(const twai_message_t& m) {
  if (ecuRun == 1) linkParse(m);
  else if (ecuRun == 2) maxxParse(m);
  else if (ecuRun == 5) haltechParse(m);
  else if (ecuRun == 6) motecParse(m);
  else ftParse(m);
}
// หาเอง: ฟัง 500k / 1M แล้วดูลายเซ็นของแต่ละยี่ห้อ (ไม่ส่งอะไรออกบัส) · คืน 1-3 / 5-6 = เจอ · 0 = ไม่เจอ
//  Haltech: ID 0x360 + 0x361 + 0x362 ครบ · MoTeC: เฟรมขึ้นต้น 82 81 80 (หัวชุด Set 3) ≥ 2 ครั้ง
//  Link: ID 1000 · ไบต์ 1 = 0 · เลขเฟรม (ไบต์ 0) ต่างกัน ≥ 3 · MaxxECU: ID 0x520 + 0x521 + 0x530 ครบ · FuelTech: ID 29 บิต 0x600-0x608 / real-time
static uint8_t ecuDetect() {
  static const uint32_t br[2] = {1000000, 500000};
  int pins[2] = {canRx, canRx == PIN_CAN_RX ? 3 : PIN_CAN_RX};
  int npin = (USE_VBAT || IS_ESP32) ? 1 : 2;
  for (int j = 0; j < 2 * npin; j++) {
    int rx = pins[j / 2];
    // รอบแรกฟังเงียบ (ความเร็วผิดจะไม่รบกวนบัส) · ได้ยินเฟรมไม่มี error = ความเร็วถูก → รอบสองตอบ ACK
    //  (ต่อกับกล่องแต่งตัวเดียว ไม่มีใครตอบ ACK กล่องจะส่งเฟรมเดิมซ้ำ ดูลายเซ็นไม่ออก)
    for (int pass = 0; pass < 2; pass++) {
      char m[59];
      snprintf(m, sizeof(m), "auto ECU: listening %uk (RX GPIO%d)", (unsigned)(br[j % 2] / 1000), rx);
      setDiag(m);
      if (!canobd::start(PIN_CAN_TX, rx, br[j % 2], pass == 0, false, false)) break;
      uint32_t t0 = millis();
      uint16_t linkIdx = 0;
      uint8_t maxx = 0, hal = 0;
      int ft = 0, any = 0, mot = 0;
      twai_message_t f;
      while (millis() - t0 < 700) {
        if (twai_receive(&f, pdMS_TO_TICKS(20)) != ESP_OK || f.rtr) continue;
        any++;
        if (f.identifier == linkId && f.data_length_code == 8 && f.data[1] == 0 && f.data[0] < 16) linkIdx |= 1 << f.data[0];
        if (!f.extd) {
          if (f.identifier == 0x520) maxx |= 1;
          if (f.identifier == 0x521) maxx |= 2;
          if (f.identifier == 0x530) maxx |= 4;
          if (f.identifier >= 0x360 && f.identifier <= 0x362) hal |= 1 << (f.identifier - 0x360);
          if (motecHdr(f)) { mot++; motecId = f.identifier; }
        } else {
          uint16_t msg = f.identifier & 0x7FF;
          uint8_t df = (f.identifier >> 11) & 7;
          if ((df == 0 && msg >= 0x600 && msg <= 0x608) || (df == 2 && (msg & 0xFF) == 0xFF)) ft++;
        }
      }
      twai_status_info_t st = {};
      twai_get_status_info(&st);
      canobd::stop();
      if (!any || st.rx_error_counter >= 16) break;   // เงียบ / ความเร็วผิด → ลองความเร็วถัดไป
      if (rx != canRx) { canRx = rx; prefs.putInt("canrx", canRx); }
      if (__builtin_popcount(linkIdx) >= 3) return 1;
      if (maxx == 7) return 2;
      if (ft >= 5) return 3;
      if (hal == 7) return 5;
      if (mot >= 2) return 6;
      if (pass == 1) return 0;   // บัสปกติแต่ไม่ใช่กล่องแต่ง → OBD
    }
  }
  return 0;
}

// หากล่อง: ลองความเร็วบัสที่กล่องนั้นใช้ · ต้องเห็นเฟรมของกล่องภายใน 0.6 วิ
static bool linkConnect() {
  static const uint32_t kLinkBr[2] = {1000000, 500000};
  static const uint32_t kMaxxBr[2] = {500000, 1000000};
  const uint32_t* br = ecuRun == 2 ? kMaxxBr : kLinkBr;
  int nbr = ecuRun == 3 || ecuRun == 5 ? 1 : 2;   // FuelTech / Haltech = 1 Mbps เสมอ
  const char* nm = ecuRun == 1 ? "Link ECU" : ecuRun == 2 ? "MaxxECU" : ecuRun == 3 ? "FuelTech" : ecuRun == 5 ? "Haltech" : "MoTeC";
  // ขา RX: ขาที่จำไว้ก่อน แล้วลองอีกขา (C3: GPIO5 / GPIO3) · เจอแล้วจำขานั้น
  int pins[2] = {canRx, canRx == PIN_CAN_RX ? 3 : PIN_CAN_RX};
  int heard = 0, bestErr = 0;      // บอกสาเหตุ: บัสเงียบ (สาย / ไฟโมดูล) หรือมีเฟรมแต่ไม่ใช่ของกล่อง (ตั้ง CAN ที่กล่อง)
  uint32_t ids[3] = {0, 0, 0};
  int nid = 0;
  int npin = (USE_VBAT || IS_ESP32) ? 1 : 2;
  for (int j = 0; j < nbr * npin; j++) {
    int i = j % nbr, rx = pins[j / nbr];
    char m[59];
    snprintf(m, sizeof(m), "%s: listening %uk (RX GPIO%d)", nm, (unsigned)(br[i] / 1000), rx);
    setDiag(m);
    // โหมดปกติ (ตอบ ACK ให้กล่อง) แต่ไม่ส่งข้อความใด ๆ ออกบัส · รับทุก ID
    if (!canobd::start(PIN_CAN_TX, rx, br[i], false, false, false)) continue;
    uint32_t t0 = millis();
    int n = 0;
    twai_message_t fr;
    while (millis() - t0 < 600) {
      if (twai_receive(&fr, pdMS_TO_TICKS(20)) != ESP_OK) continue;
      heard++;
      if (ecuMatch(fr)) { n++; ecuParse(fr); continue; }
      bool have = false;
      for (int q = 0; q < nid; q++) have |= ids[q] == fr.identifier;
      if (!have && nid < 3) ids[nid++] = fr.identifier;
    }
    { twai_status_info_t st = {}; twai_get_status_info(&st); bestErr = max(bestErr, (int)st.rx_error_counter); }
    if (n >= 3) {
      if (rx != canRx) { canRx = rx; prefs.putInt("canrx", canRx); Serial.printf("[ecu] CAN RX on GPIO%d\n", rx); }
      proto = ecuRun == 1 ? (br[i] == 1000000 ? DN_P_LINK1M : DN_P_LINK500)
            : ecuRun == 2 ? (br[i] == 1000000 ? DN_P_MAXX1M : DN_P_MAXX500)
            : ecuRun == 5 ? DN_P_HALTECH : ecuRun == 6 ? (br[i] == 1000000 ? DN_P_MOTEC1M : DN_P_MOTEC500) : DN_P_FTCAN;
      return true;
    }
    canobd::stop();
  }
  char m[59];
  if (!heard) snprintf(m, sizeof(m), "%s: bus silent rxErr %d (wires/H-L/5V/RX)", nm, bestErr);
  else if (ecuRun == 6) snprintf(m, sizeof(m), "MoTeC: %d frames, no Set 3 (82 81 80) - set CAN Data", heard);
  else if (ecuRun == 5) snprintf(m, sizeof(m), "Haltech: %d frames, no 0x360 (saw %X %X %X)", heard, (unsigned)ids[0], (unsigned)ids[1], (unsigned)ids[2]);
  else if (nid) snprintf(m, sizeof(m), "%s: %d frames, no id %u (saw %X %X %X)", nm, heard, (unsigned)linkId, (unsigned)ids[0], (unsigned)ids[1], (unsigned)ids[2]);
  else snprintf(m, sizeof(m), "%s: %d frames but not stream", nm, heard);
  setDiag(m);
  return false;
}
static void linkLoop() {
  if (carLink != DN_LINK_OK) {
    for (int i = 0; i < DN_NLINKX; i++) lx[i] = -999;
    linkBase = -1;
    ftNeed = 0;
    mtNeed = 0;
    motecId = 0;
    if (ecuKind == 4) {
      uint8_t k = ecuDetect();
      if (!k) {
        autoObd = true;   // ไม่ใช่กล่องแต่ง → ถาม OBD ตามปกติ (หลุดเมื่อไหร่ค่อยหาใหม่)
        Serial.println("[ecu] auto: no aftermarket stream -> OBD");
        return;
      }
      ecuRun = k;
      Serial.printf("[ecu] auto: found %s\n", k == 1 ? "Link" : k == 2 ? "MaxxECU" : k == 3 ? "FuelTech" : k == 5 ? "Haltech" : "MoTeC");
    } else ecuRun = ecuKind;
    if (linkConnect()) { carLink = DN_LINK_OK; lastOk = millis(); Serial.printf("[ecu] connected %s\n", DN_P_NAME[proto]); }
    else vTaskDelay(pdMS_TO_TICKS(1500));
    return;
  }
  twai_message_t fr;
  for (int k = 0; k < 16 && twai_receive(&fr, pdMS_TO_TICKS(k ? 0 : 50)) == ESP_OK; k++) if (ecuMatch(fr)) ecuParse(fr);
  if (millis() - lastOk > 2000) { Serial.println("[ecu] lost"); disconnect(); }
}
static void sendLinkX(uint32_t now) {
  static uint32_t last = 0, lastF = 0, f0 = 0;
  if (!linkMode || carLink != DN_LINK_OK) return;
  if (now - lastF >= 1000) { linkFps = linkFrames - f0; f0 = linkFrames; lastF = now; }
  if (now - last < 100) return;
  last = now;
  DidiNowLinkX m = {};
  m.magic = DIDINOW_MAGIC; m.type = DN_LINKX; m.base = ecuRun == 1 ? (linkBase < 0 ? 255 : linkBase) : ecuRun; m.frames = linkFps;
  for (int i = 0; i < DN_NLINKX; i++) m.v[i] = lx[i];
  tx(&m, sizeof(m));
}

// ค่าเทอร์โบชุดเร็ว: บูส (70) สลับกับ เวสต์เกต (72) / รางหัวฉีด (23) · เฉพาะที่รถบอกว่ามี · 0 = ไม่มี
static uint8_t turboNext() {
  static const uint8_t T[4] = {0x70, 0x72, 0x70, 0x23};
  static uint8_t i = 0;
  for (int g = 0; g < 4; g++) {
    uint8_t p = T[i++ & 3];
    if (pidOn(p)) return p;
  }
  return 0;
}
static void sendTurbo(uint32_t now) {
  static uint32_t last = 0;
  if (demo || linkMode || carLink != DN_LINK_OK || now - last < 100) return;
  bool any = false;
  for (int i = 0; i < DN_NTURBO; i++) if (!isnan(R.tb[i])) any = true;
  if (!any) return;
  last = now;
  DidiNowTurbo m = {};
  m.magic = DIDINOW_MAGIC; m.type = DN_TURBO; m.n = DN_NTURBO;
  for (int i = 0; i < DN_NTURBO; i++) m.v[i] = R.tb[i];
  tx(&m, sizeof(m));
}

#if ROM_CN2
// ---------------------------------------------------------------- กล่อง ROM (CN2): ต่อ / อ่านเฟรม / แปลงเป็นค่าเดียวกับ OBD2
static void romLoop() {
  static uint32_t lastTry = 0;
  static int fl = 0;
  static float afrF = 14.7f;
  if (rescanWant) { rescanWant = false; romcn2::forget(); carLink = DN_LINK_WAIT; proto = DN_P_NONE; lastTry = 0; Serial.println("[rom] rescan (from app)"); }
  if (pendCmd == DN_CMD_DTC_READ || pendCmd == DN_CMD_DTC_CLEAR) {   // OBD1 ไม่มีรหัส OBD2 (ดูไฟ CEL กะพริบแทน)
    uint8_t c = pendCmd; uint16_t id = pendId; pendCmd = 0;
    char codes[16][6];
    sendDtc(c, id, true, codes, 0);
  }
  if (rawPending) { rawPending = false; }
  if (carLink != DN_LINK_OK) {
    if (lastTry && millis() - lastTry < 1500) { vTaskDelay(pdMS_TO_TICKS(20)); return; }
    lastTry = millis();
    setDiag(romcn2::proto ? "ROM: connecting ECU (CN2)" : "ROM: scanning CN2 38400");
    if (!romcn2::link()) {
      setDiag(romcn2::echo ? "ROM: echo - cut J12 / check RX-TX" : "ROM: no answer - key ON? CN2 wiring?");
      return;
    }
    carLink = DN_LINK_OK; proto = DN_P_ROM; fails = 0; fl = 0; lastOk = millis(); rtcProto = proto;
    char m[59]; snprintf(m, sizeof(m), "ROM: %s", romcn2::NAME[romcn2::proto]); setDiag(m);
  }
  romcn2::Vals v;
  if (romcn2::read(v)) {
    uint32_t now = millis();
    R.rpm = v.rpm < 0 ? 0 : v.rpm; R.rpmT = now;
    if (v.spd >= 0) R.spd = v.spd;
    if (!isnan(v.ect)) R.ect = v.ect;
    if (!isnan(v.iat)) R.iat = v.iat;
    if (!isnan(v.batt) && !vbat) R.volt = v.batt;
    if (!isnan(v.map)) { R.map = v.map; R.load = constrain(v.map / 101.3f * 100.0f, 0.0f, 150.0f); }   // LOAD = MAP / บรรยากาศ
    if (!isnan(v.tps)) R.tps = v.tps;
    if (!isnan(v.ign)) R.timing = v.ign;
    float o2v = v.o2;
#if ROM_O2_ADC
    o2v = analogReadMilliVolts(PIN_WB) / 1000.0f;
#endif
    if (!isnan(o2v) && R.rpm > 300) {                // O2 แคบ -> AFR โดยประมาณ (กรองให้อ่านง่าย)
      afrF = afrF * 0.85f + romcn2::nbAfr(o2v) * 0.15f;
      R.afr = afrF; R.afrMode = 3;
    }
    answers++; lastOk = now; fl = 0;
  } else {
    romcn2::lost();
    if (++fl >= 4 || !romcn2::reconnect()) {
      fl = 0; carLink = DN_LINK_WAIT; proto = DN_P_NONE; R.rpm = 0; R.rpmT = millis();
      setDiag("ROM: ECU lost");
    }
  }
  vTaskDelay(pdMS_TO_TICKS(2));
}
#endif
static void obdTask(void*) {
  static const uint8_t SLOW[] = {0x05, 0x0F, 0x0B, 0x10, 0x2F, 0x06, 0x42, 0x0E, 0x5C, 0x67, 0x68, 0x59, 0x6F, 0x52, 0x61, 0x62};   // 59-62 = เทอร์โบ/DI (ถามเฉพาะรถที่รองรับ)   // ค่าช้า (ความเร็ว/โหลดย้ายไปชุดเร็วแล้ว)
  int slow = 0;
  uint32_t step = 0;
  for (;;) {
    if (otaOn) { vTaskDelay(pdMS_TO_TICKS(50)); continue; }   // อัปเดตเฟิร์มแวร์อยู่: หยุดถามรถ ให้ CPU/แฟลชว่าง
    if (capWant()) { capLoop(); continue; }   // ดักฟังบัส CAN (ฟังอย่างเดียว ไม่ถาม OBD)
    if (capOn) { capEnd(); continue; }
    if (linkWant) {
      uint8_t k = linkWant == 255 ? 0 : linkWant;
      linkWant = 0;
      ecuKind = k;
      ecuRun = k != 4 ? k : 0;
      autoObd = false;
      obdTries = 0;
      if (k) { demo = false; prefs.putBool("demo", false); prefs.putUInt("linkid", linkId); }
      prefs.putUChar("ecuk", k);
      disconnect();
      Serial.printf("[mode] %s\n", k == 1 ? "Link ECU Generic Dash" : k == 2 ? "MaxxECU" : k == 3 ? "FuelTech FTCAN" : k == 4 ? "auto ECU" : k == 5 ? "Haltech" : k == 6 ? "MoTeC Set 3" : "OBD (auto)");
      continue;
    }
    if (demo) { handleRaw(); vTaskDelay(pdMS_TO_TICKS(100)); continue; }
#if ROM_CN2
    romLoop(); continue;                         // กล่อง ROM: อ่านทาง CN2 อย่างเดียว
#endif
    if (linkMode) { linkLoop(); continue; }   // Link ECU: ฟังอย่างเดียว ไม่ถาม OBD
    if (rawPending && pendRaw.hdr == DN_HK_HDR) { handleHk(); continue; }   // Honda K-Line (สแกนตาราง)
    if (hkUntil) {                                                            // คุยแบบ Honda อยู่: หยุดถาม OBD
      if ((int32_t)(hkUntil - millis()) > 0) { vTaskDelay(pdMS_TO_TICKS(5)); continue; }
      hkEnd();
      continue;
    }
    if (carLink != DN_LINK_OK && ecuKind == 4 && autoObd && obdTries >= 1) { autoObd = false; obdTries = 0; continue; }   // หาเอง: ไม่เจอรถ OBD → กลับไปหากล่องแต่งอีกรอบ
    if (carLink != DN_LINK_OK) {
      if (ecuKind == 4) obdTries++;
      if (connect()) { carLink = DN_LINK_OK; fails = 0; obdTries = 0; lastOk = millis(); rtcProto = proto; Serial.printf("[obd] connected: %s\n", DN_P_NAME[proto]); carIdentify(); }
      else {
        // ไม่เจอรถ: โชว์ผลฝั่ง CAN ค้างไว้ 3 วิ (ข้อความ K-line วิ่งผ่านเร็ว ไม่บังสาเหตุฝั่ง CAN)
        if (canDiag.length()) setDiag(canDiag.c_str());
        Serial.println("[obd] no car — retry");
        vTaskDelay(pdMS_TO_TICKS(3000));
      }
      continue;
    }
    if (rescanWant) { rescanWant = false; carForget(); disconnect(); Serial.println("[car] rescan (from app)"); continue; }
    if (cwNew) { cwNew = false; if (dnIsCan(proto) && !canobd::rewatch()) { Serial.println("[watch] CAN restart failed"); disconnect(); continue; } }
    carLearn();
    if (pendCmd == DN_CMD_DTC_READ || pendCmd == DN_CMD_DTC_CLEAR) { handleCmd(); continue; }
    if (rawPending) { handleRaw(); continue; }
    if (dynoOn()) {                                     // วัดแรงม้า: รอบ → ความเร็ว → รอบ → ความเร็ว → TPS
      static uint8_t dk = 0;
      uint8_t p = (dk % 5 == 4) ? 0x11 : (dk % 2 ? 0x0D : 0x0C);
      dk++;
      pid(p);
      if (fails >= 8) lostCheck();
      continue;
    }
    // งานเสริม (Custom PID / ก้อน Honda / สแกน) ทำได้ทีละ 1 คำถาม แล้วต้องถามค่าหลักอีก FAST_PER_EXTRA ครั้งก่อน
    //  → รอบ/ความเร็ว/TPS ขยับต่อเนื่องเสมอ แม้กำลังสแกนหรือมีช่องที่รถไม่ตอบ
    static uint8_t owe = 0;
    if (!owe) {
      static uint32_t lastCust = 0;
      if (millis() - lastCust > 400) {                  // Custom PID ~2-3 ครั้ง/วินาที รวมทุกช่อง (ถึงคิวก่อนก้อน Honda)
        lastCust = millis();
        if (pollCust()) { owe = FAST_PER_EXTRA; continue; }
      }
      if (pollBlk()) { owe = FAST_PER_EXTRA; continue; }   // ก้อนข้อมูล Honda / สแกน (ตั้งจากแอป)
    } else {
      owe--;
    }
    // ชุดเร็ว 9 คำถาม: รอบ เร็ว รอบ TPS รอบ TPS โหลด รอบ เร็ว
    //  ครบ 2 ชุด แทรก 1 คำถาม: AFR สลับกับค่าช้า (น้ำ อากาศ แบต ฯลฯ วนทีละตัว) · รถไม่มี AFR = ค่าช้าทุกครั้ง
    static const uint8_t FAST[9] = {0x0C, 0x0D, 0x0C, 0x11, 0x0C, 0x11, 0x04, 0x0C, 0x0D};
    static uint8_t extra = 0;
    int k = step % 19;
    step++;
    if (k == 18) {
      if (afrPid && (extra++ & 1)) pid(afrPid);
      else {
        bool asked = false;
        for (int g = 0; g < (int)sizeof(SLOW); g++) {   // ข้าม PID ที่รถไม่รองรับ
          uint8_t p = SLOW[slow];
          slow = (slow + 1) % sizeof(SLOW);
          if (slowOn(p)) { pid(p); asked = true; break; }
        }
        if (!asked) pid(afrPid ? afrPid : 0x0C);
      }
    } else {
      uint8_t p = FAST[k % 9];
      uint8_t t = (k == 8 || k == 17) ? turboNext() : 0;   // รถเทอร์โบ: แทนช่องความเร็ว 2 ใน 4 ด้วยบูส / เวสต์เกต / รางหัวฉีด
      pid(t ? t : fastOn(p) ? p : 0x0C);
    }
    if (fails >= 8) lostCheck();
  }
}

void setup() {
  wakeCheck();
  Serial.setTxBufferSize(2048);   // สาย USB: ส่งค่ารถ ~30 ครั้ง/วิ ไม่ให้ loop ค้างรอ (C3 ค่าเดิม 256 ไบต์ = แค่ 2 แพ็กเก็ต)
#if ARDUINO_USB_MODE && ARDUINO_USB_CDC_ON_BOOT
  Serial.setTxTimeoutMs(5);       // log ก็ห้ามรอนาน (ห้ามใส่ 0: HWCDC::write วนไม่จบ)
#endif
  Serial.begin(115200);
  delay(300);
  pinMode(PIN_LED, OUTPUT);
  pinMode(PIN_BOOT, INPUT_PULLUP);
  prefs.begin("didic3", false);
  demo = prefs.getBool("demo", false);
  ecuKind = prefs.getUChar("ecuk", 0);
  if (ecuKind > 6) ecuKind = 0;
  ecuRun = ecuKind != 4 ? ecuKind : 0;
  linkId = prefs.getUInt("linkid", 1000);
  for (int i = 0; i < DN_NLINKX; i++) lx[i] = -999;
  custLoad();
  calLoad();
  canRx = prefs.getInt("canrx", PIN_CAN_RX);
  if (canRx != PIN_CAN_RX && (canRx != 3 || IS_ESP32)) canRx = PIN_CAN_RX;
#if ROM_CN2
  kline::begin(PIN_K_RX, PIN_K_TX);            // จำขาไว้ (ใช้ตอนหลับ: ดึงขา TX ค้างไว้ HIGH)
  romcn2::begin(PIN_K_RX, PIN_K_TX, &prefs);   // CN2: GPIO20 รับจากกล่อง · GPIO21 ส่งไปกล่อง
#else
  kline::begin(PIN_K_RX, PIN_K_TX);
#endif
#if ROM_CN2 && ROM_O2_ADC
  analogSetPinAttenuation(PIN_WB, ADC_11db);
#endif
  if (USE_VBAT) analogSetPinAttenuation(PIN_VBAT, ADC_11db);
  if (USE_WB) analogSetPinAttenuation(PIN_WB, ADC_11db);   // ไม่วัดแบต → GPIO3 ว่าง (ใช้เป็นขา CAN RX ได้)
  vbat = readVbat();
  // ตื่นจากหลับ (ไม่มีสายวัดแบต): ยังไม่เปิด WiFi — ลองเรียกรถรอบเดียวก่อน ไม่ตอบ = หลับต่อทันที
  if (esp_sleep_get_wakeup_cause() == ESP_SLEEP_WAKEUP_TIMER && !vbat && !demo) {
    bool ok = false;
    if (ROM_CN2) {
#if ROM_CN2
      ok = romcn2::link();
#endif
    } else if (linkMode && ecuKind != 4) ok = linkConnect();
    else if (rtcProto == DN_P_ISO9141 || rtcProto == DN_P_KWPSLOW) ok = tryK(false, true);
    else if (rtcProto == DN_P_KWPFAST) ok = tryK(true);
    else if (rtcProto == DN_P_CAN500 || rtcProto == DN_P_CAN500X) ok = tryCan(500000, DN_P_CAN500, DN_P_CAN500X);
    else if (rtcProto == DN_P_CAN250 || rtcProto == DN_P_CAN250X) ok = tryCan(250000, DN_P_CAN250, DN_P_CAN250X);
    else ok = connect();
    Serial.printf("[wake] car %s\n", ok ? "found" : "not found -> sleep");
    if (!ok && !usbHost()) deepSleep(WAKE_NOVBAT_S);
    if (ok && !linkMode && !ROM_CN2) carIdentify();
    if (ok) { carLink = DN_LINK_OK; fails = 0; lastOk = millis(); if (ROM_CN2) proto = DN_P_ROM; }
  }
#if USE_BLE
  c3ble::onCmd = gotCmd;
  c3ble::usbBegin();
  c3ble::fwVer = FW_VER;
  bool ok = c3ble::begin(esp_reset_reason() == ESP_RST_POWERON);
  c3wifi::begin();
  Serial.printf("\n[didi_c3] BLE %s · mode %s\n", ok ? "ready" : "FAILED", demo ? "DEMO" : "CAR");
#endif
#if USE_ESPNOW
  bool okn = nowBegin();
  Serial.printf("[didi_c3] ESP-NOW %s · MAC %s\n", okn ? "ready" : "FAILED", WiFi.macAddress().c_str());
#endif
  xTaskCreate(obdTask, "obd", 6144, nullptr, 2, nullptr);
}

void loop() {
  static uint32_t lastSend = 0, lastSim = 0;
  uint32_t now = millis();
  bootBtn();
  led();
  if (pendCmd == DN_CMD_MODE_DEMO || pendCmd == DN_CMD_MODE_AUTO || (demo && pendCmd)) handleCmd();
  if (demo) { float dt = lastSim ? (now - lastSim) / 1000.f : 0; lastSim = now; sim(fminf(dt, .1f)); }
  if (now - rateT >= 1000) {
    rate = demo ? 0 : (uint16_t)(answers * 1000UL / (now - rateT)); answers = 0; rateT = now;
    if (carLink == DN_LINK_OK && dnIsK(proto)) Serial.printf("[obd] %u/s  P3 %u ms\n", rate, kline::p3);
  }
  // แบต + หลับเมื่อดับรถ
  static uint32_t lastV = 0, lastCar = 0;
  if (now - lastV >= 250) {
    lastV = now;
    float v = readVbat();
    vbat = v ? (vbat ? vbat + (v - vbat) * .3f : v) : 0;
    if (vbat && !demo) R.volt = vbat;
  }
  if (!lastCar || carLink == DN_LINK_OK || demo) lastCar = now;
  bool engineOn = vbat >= RUN_V;
  {
    // เครื่องติด = ไฟชาร์จ ≥ RUN_V หรือ ECU ตอบรอบ ≥ 400 · ติด = บอกทันที · ดับ = รอ 10 วิ กันกระพริบ
    static uint32_t offT = 0;
    bool run = !demo && (engineOn || (carLink == DN_LINK_OK && R.rpm >= 400 && now - R.rpmT < 3000));
    if (run) { offT = 0; c3ble::setRun(true); }
    else if (c3ble::advRun) { if (!offT) offT = now; else if (now - offT > 10000) c3ble::setRun(false); }
  }
  bool wantSleep = !demo && !engineOn && now - lastCar > (vbat && vbat < LOWBAT_V ? 30000UL : IDLE_SLEEP_S * 1000UL);
  if (wantSleep && usbHost()) {          // ต่อคอมอยู่ → ไม่หลับ (บอกใน Serial ทุก 30 วิ)
    static uint32_t tn = 0;
    if (now - tn > 30000) { tn = now; Serial.println("[sleep] skipped: USB connected to computer"); }
    wantSleep = false;
  }
  if (wantSleep) {
    char m[59];
    if (vbat) snprintf(m, sizeof(m), "sleep: engine off, batt %.1fV", vbat);
    else snprintf(m, sizeof(m), "sleep: no car (check every %ds)", WAKE_NOVBAT_S);
    setDiag(m);
    for (int i = 0; i < 3; i++) { sendInfo(); delay(30); }
    deepSleep(!vbat ? WAKE_NOVBAT_S : vbat < LOWBAT_V ? WAKE_LOWBAT_S : WAKE_S);
  }
#if CONFIG_IDF_TARGET_ESP32
  c3ble::sppTick();   // Bluetooth ธรรมดา: รับคำสั่งจากจอ
#endif
  c3ble::usbTick();   // สาย USB: รับแพ็กเก็ตจากโปรแกรมบนคอม
  c3ble::tick();   // จับคู่จอ: ตอบผล / ตัดจอที่ไม่จับคู่ / โฆษณา
  c3wifi::pause = otaOn;   // อัปเดตเฟิร์มแวร์: ปิด WiFi ชั่วคราว (ให้ Bluetooth ใช้คลื่นเต็มที่ ส่งไฟล์ไม่สะดุด)
  c3wifi::tick();  // จอทาง WiFi: รับคำสั่ง / ประกาศตัว
  // อัปเดตเฟิร์มแวร์อยู่: หยุดส่งค่ารถ (ให้ BLE ว่างรับไฟล์) · ไม่หลับ · ไม่มีไฟล์มา 45 วิ = ยกเลิก
  if (otaStNew) { otaStNew = false; tx(&otaSt, sizeof(otaSt)); }
  if (otaReboot) { delay(400); tx(&otaSt, sizeof(otaSt)); delay(300); ESP.restart(); }
  if (rebootAt && (int32_t)(millis() - rebootAt) >= 0) { Serial.println("[cmd] reboot (from app)"); delay(50); ESP.restart(); }
  if (otaOn) {
    lastCar = now;
    // ใช้เวลาปัจจุบัน + ลบแบบมีเครื่องหมาย: แพ็กเก็ตไฟล์เข้ามาระหว่างรอบ loop (otaLast ใหม่กว่า now)
    //  เดิม now - otaLast ติดลบ → กลายเป็นเลขใหญ่มาก → ยกเลิกเอง "timeout" กลางทาง ทั้งที่ไฟล์ยังมาอยู่
    if ((int32_t)(millis() - otaLast) > 45000) otaFail("timeout");
    digitalWrite(PIN_LED, (now / 80) & 1);
    delay(2);
    return;
  }
  if (now - lastSend >= 33) { lastSend = now; sendData(); }   // ~30 ครั้ง/วินาที
  custSave();
  sendCust(now);
  sendLinkX(now);
  sendTurbo(now);
  sendCap(now);
  sendWatch(now);
  if (infoNow) { infoNow = false; sendInfo(); }
  static uint32_t lastInfo = 0;
  if (!demo && carLink != DN_LINK_OK && now - lastInfo >= 700) { lastInfo = now; sendInfo(); }   // ผลตรวจสายขึ้นจอ
  static uint32_t lastCarTx = 0;
  if (!demo && !linkMode && carLink == DN_LINK_OK && carState && now - lastCarTx >= 2000) { lastCarTx = now; sendCar(); }
  delay(2);
}
