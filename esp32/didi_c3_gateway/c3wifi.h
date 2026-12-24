// c3wifi.h — C3 ต่อฮอตสปอตมือถือ หรือปล่อย WiFi ของตัวเอง (AP) แล้วส่งค่ารถให้จอแอนดรอยด์/คอมทาง WiFi (UDP) พร้อมกับ BLE
//  ใช้กับจอรถที่ไม่มี Bluetooth BLE ให้แอป (จอจีนหลายรุ่น) · จอ S3 / CYD ยังใช้ BLE ตามเดิม
//  ตั้งชื่อ/รหัส WiFi จากแอปในมือถือ (ทาง BLE) — C3 จำไว้ในตัว
#pragma once
#include <Arduino.h>
#include <WiFi.h>
#include <WiFiUdp.h>
#include <Preferences.h>
#include "didinow.h"
#include "linkcore.h"

namespace c3wifi {

static Preferences wp;
static WiFiUDP udp;
static String ssid, pass;
static bool started = false, udpOn = false;
static bool apMode = false;   // true = ปล่อย WiFi เอง (จอ/คอมต่อ WiFi ของ Superlink ตรง ไม่ต้องมีฮอตสปอต)
static uint32_t lastBeacon = 0, lastSt = 0, lastTry = 0;
static uint8_t lastState = 255;
static char mac[18] = "";
static volatile bool pause = false;   // อัปเดตเฟิร์มแวร์อยู่ → ปิด WiFi ชั่วคราว
static bool paused = false;

static void sendUdp(uint32_t ip, uint16_t port, const uint8_t* d, int n) {
  if (!udpOn) return;
  udp.beginPacket(IPAddress(ip), port);
  udp.write(d, n);
  udp.endPacket();
}

// บอร์ด ESP32-C3 (SuperMini ฯลฯ): ส่งแรงเต็ม 19.5 dBm แล้วสายอากาศบนบอร์ด / ไฟเลี้ยงรับไม่ไหว
//  → ปล่อย WiFi แล้วเครื่องอื่นมองไม่เห็นชื่อ / ต่อไม่ติด · ลดเหลือ 8.5 dBm (พอสำหรับในรถ) · บอร์ด 30 ขาไม่ต้อง
static void lowTx() {
#if CONFIG_IDF_TARGET_ESP32C3
  WiFi.setTxPower(WIFI_POWER_8_5dBm);
#endif
}

static void connect() {
  if (!ssid.length()) return;
  if (apMode) {
    WiFi.mode(WIFI_AP);
    // ช่อง 6 · ไม่ซ่อนชื่อ · ต่อพร้อมกันได้ 4 เครื่อง · รหัส WPA2 (≥ 8 ตัว ตรวจตอนตั้ง)
    bool ok = WiFi.softAP(ssid.c_str(), pass.length() >= 8 ? pass.c_str() : nullptr, 6, 0, 4);
    lowTx();
    started = true;
    lastTry = millis();
    Serial.printf("[wifi] AP '%s' %s · %s\n", ssid.c_str(), ok ? "up" : "FAILED", WiFi.softAPIP().toString().c_str());
    return;
  }
  WiFi.mode(WIFI_STA);
  WiFi.setSleep(true);            // ต้องเปิด modem sleep เมื่อใช้คู่กับ BLE
  WiFi.setAutoReconnect(true);
  WiFi.begin(ssid.c_str(), pass.c_str());
  lowTx();
  started = true;
  lastTry = millis();
  Serial.printf("[wifi] connecting to '%s'\n", ssid.c_str());
}

inline void begin() {
  wp.begin("c3wifi", false);
  ssid = wp.getString("ssid", "");
  pass = wp.getString("pass", "");
  apMode = wp.getBool("ap", false);
  strlcpy(mac, c3ble::macStr, sizeof(mac));
  c3ble::udpSend = sendUdp;
  connect();
}

inline uint8_t state() {
  if (!started || !ssid.length()) return 0;
  if (apMode) return 3;
  return WiFi.status() == WL_CONNECTED ? 2 : 1;
}

static void sendStatus() {
  DidiNowWifiSt m = {};
  m.magic = DIDINOW_MAGIC; m.type = DN_WIFIST;
  m.state = state();
  m.rssi = m.state == 2 ? (int8_t)WiFi.RSSI() : m.state == 3 ? (int8_t)WiFi.softAPgetStationNum() : 0;
  m.clients = (uint8_t)c3ble::udpClients();
  if (m.state == 2) { IPAddress ip = WiFi.localIP(); for (int i = 0; i < 4; i++) m.ip[i] = ip[i]; }
  if (m.state == 3) { IPAddress ip = WiFi.softAPIP(); for (int i = 0; i < 4; i++) m.ip[i] = ip[i]; }
  strlcpy(m.ssid, ssid.c_str(), sizeof(m.ssid));
  c3ble::send(&m, sizeof(m));
}

// คำสั่งจากจอที่จับคู่แล้ว (เรียกจาก gotCmd — อาจมาจากงาน BLE: เก็บไว้ทำใน loop)
//  แพ็กเก็ตสั้น (8 ไบต์) = ping ของจอทาง WiFi ไม่ต้องทำอะไร
static DidiNowWifi pend;
static volatile bool pendOn = false;
inline void command(const uint8_t* d, int n) {
  if (n < (int)sizeof(DidiNowWifi) || pendOn) return;
  memcpy(&pend, d, sizeof(pend));
  pendOn = true;
}
static void doCommand() {
  DidiNowWifi w = pend;
  pendOn = false;
  w.ssid[32] = 0; w.pass[64] = 0;
  if (w.op == DN_WIFI_GET) { lastState = 255; return; }
  if (w.op == DN_WIFI_SET || w.op == DN_WIFI_AP) {
    if (w.op == DN_WIFI_AP && (strlen(w.pass) < 8 || !strlen(w.ssid))) return;   // AP ต้องมีชื่อ + รหัส ≥ 8 ตัว
    ssid = w.ssid; pass = w.pass;
    apMode = w.op == DN_WIFI_AP;
    wp.putString("ssid", ssid);
    wp.putString("pass", pass);
    wp.putBool("ap", apMode);
    udp.stop(); udpOn = false;
    WiFi.softAPdisconnect(true);
    WiFi.disconnect(true);
    connect();
  } else if (w.op == DN_WIFI_OFF) {
    ssid = ""; pass = "";
    apMode = false;
    wp.remove("ssid"); wp.remove("pass"); wp.remove("ap");
    WiFi.softAPdisconnect(true);
    WiFi.disconnect(true);
    WiFi.mode(WIFI_OFF);
    udp.stop(); udpOn = false; started = false;
    Serial.println("[wifi] off");
  }
  lastState = 255;   // ส่งสถานะใหม่ทันที
}

// เรียกใน loop()
inline void tick() {
  if (pendOn) doCommand();
  uint32_t now = millis();
  if (pause) {
    if (started && !paused) {
      paused = true; udp.stop(); udpOn = false;
      if (apMode) WiFi.softAPdisconnect(true); else WiFi.disconnect(false);
      Serial.println("[wifi] paused (OTA)");
    }
    return;
  }
  if (paused) { paused = false; connect(); }
  if (!started) {
    if (now - lastSt > 5000) { lastSt = now; sendStatus(); }
    return;
  }
  bool up = apMode || WiFi.status() == WL_CONNECTED;
  if (up && !udpOn) {
    udpOn = udp.begin(DN_UDP_C3);
    Serial.printf("[wifi] %s %s · UDP %s\n", apMode ? "AP" : "connected", (apMode ? WiFi.softAPIP() : WiFi.localIP()).toString().c_str(), udpOn ? "ok" : "FAILED");
  } else if (!up && udpOn) {
    udp.stop(); udpOn = false;
    Serial.println("[wifi] lost");
  }
  if (!apMode && !up && now - lastTry > 5000) { lastTry = now; WiFi.reconnect(); }
  uint8_t st = state();
  if (st != lastState || now - lastSt > 5000) { lastState = st; lastSt = now; sendStatus(); }
  if (!udpOn) return;
  // รับแพ็กเก็ตจากจอ
  static uint8_t buf[256];
  for (int g = 0; g < 8; g++) {
    int sz = udp.parsePacket();
    if (sz <= 0) break;
    int n = udp.read(buf, sizeof(buf));
    if (n < 5 || *(uint32_t*)buf != DIDINOW_MAGIC) continue;
    c3ble::udpIn((uint32_t)udp.remoteIP(), udp.remotePort(), buf, n);
  }
  // ประกาศตัวทุก 1 วิ (จอหา C3 เอง ไม่ต้องใส่ IP)
  if (now - lastBeacon >= 1000) {
    lastBeacon = now;
    DidiNowBeacon b = {};
    b.magic = DIDINOW_MAGIC; b.type = DN_BEACON;
    b.open = c3ble::pairOpen() ? 1 : 0;
    strlcpy(b.mac, mac, sizeof(b.mac));
    strlcpy(b.name, c3ble::devName, sizeof(b.name));
    sendUdp((uint32_t)IPAddress(255, 255, 255, 255), DN_UDP_APP, (const uint8_t*)&b, sizeof(b));
    IPAddress bc = apMode ? WiFi.softAPBroadcastIP() : WiFi.broadcastIP();
    if (bc != IPAddress(255, 255, 255, 255)) sendUdp((uint32_t)bc, DN_UDP_APP, (const uint8_t*)&b, sizeof(b));
  }
}

}  // namespace c3wifi
