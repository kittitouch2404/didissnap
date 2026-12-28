package com.didissnap.didissnap

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import java.util.UUID

/**
 * ต่อ ESP32-C3 (ตัวอ่าน OBD ที่ช่อง OBD2) ทาง Bluetooth BLE
 *  - หา C3 จาก service UUID -> ต่อ -> ขอ MTU 185 -> เปิดแจ้งเตือน DATA
 *  - แพ็กเก็ต (DidiNowGw / Dtc / Info / RawRes) ส่งให้ Flutter ทาง [onPacket]
 *  - หลุดแล้วหาใหม่เองจนกว่าจะ stop()
 */
@SuppressLint("MissingPermission")
class C3Ble(private val ctx: Context, private val onPacket: (ByteArray) -> Unit, private val onState: (String) -> Unit) {
    companion object {
        val SVC: UUID = UUID.fromString("d1d15500-6f0b-4e8b-9c4e-0b5d1d150000")
        val DATA: UUID = UUID.fromString("d1d15501-6f0b-4e8b-9c4e-0b5d1d150000")
        val CMD: UUID = UUID.fromString("d1d15502-6f0b-4e8b-9c4e-0b5d1d150000")
        val CCCD: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    }

    private val main = Handler(Looper.getMainLooper())
    private var running = false
    private var scanning = false
    /** สแกนไม่เจอติดกันกี่รอบ → ผ่อนลง (จอรถชิป WiFi+BT ร่วมกัน: สแกนถี่ทั้งวันทำให้ WiFi / ทั้งเครื่องหน่วง) */
    private var misses = 0
    /** สแกนแบบไม่กรอง (คัดเองในแอป) สลับกับแบบกรอง: ชิป Bluetooth จอจีนบางรุ่นกรองตาม UUID แล้วไม่ส่งอะไรมาเลย */
    private var raw = false
    private var anyN = 0                       // รอบนี้เห็นอุปกรณ์ BLE กี่ตัว (ทุกยี่ห้อ) — ไว้บอกว่าชิปสแกนได้จริงไหม
    private val anySeen = HashSet<String>()
    private var gatt: BluetoothGatt? = null
    private var cmdC: BluetoothGattCharacteristic? = null
    var mtuNow = 23
    /** C3 ที่จับคู่ไว้ (null = ยังไม่จับคู่ → เลือกตัวที่เปิดโหมดจับคู่ สัญญาณแรงสุด) */
    var pairAddr: String? = null
    private val rejected = HashMap<String, Long>()   // C3 ที่ปฏิเสธเรา (ของคันอื่น) → ข้าม 60 วิ
    private val seen = HashMap<String, Pair<Int, Int>>()   // ที่อยู่ -> (RSSI, โหมดจับคู่ 1/0/-1)
    private var curAddr: String? = null
    private val adapter: BluetoothAdapter? get() = (ctx.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter

    fun start() {
        if (running) return
        running = true
        misses = 0
        scan()
    }

    fun stop() {
        running = false
        stopScan()
        try { gatt?.disconnect(); gatt?.close() } catch (e: Exception) {}
        gatt = null
        cmdC = null
        onState("off")
    }

    // คิวเขียน: Android เขียน BLE ได้ทีละครั้ง ต้องรอตอบรับก่อนเขียนอันถัดไป
    private val queue = ArrayDeque<Pair<ByteArray, ((Boolean) -> Unit)?>>()
    private var busy: ((Boolean) -> Unit)? = null
    private var busyOn = false
    private var busySeq = 0
    private var failN = 0

    /** ส่งคำสั่งให้ C3 (เข้าคิว) — [done] = เขียนสำเร็จ/ไม่สำเร็จ (C3 ตอบรับแล้ว) */
    fun write(b: ByteArray, done: ((Boolean) -> Unit)? = null): Boolean {
        if (gatt == null || cmdC == null) { done?.invoke(false); return false }
        main.post {
            if (queue.size > 64) { done?.invoke(false); return@post }
            queue.addLast(b to done)
            pump()
        }
        return true
    }

    @Suppress("DEPRECATION")
    private fun pump() {
        if (busyOn) return
        val g = gatt
        val c = cmdC
        if (g == null || c == null) { flush(); return }
        val (b, done) = queue.removeFirstOrNull() ?: return
        val ok = try {
            if (Build.VERSION.SDK_INT >= 33) {
                g.writeCharacteristic(c, b, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT) == 0
            } else {
                c.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                c.value = b
                g.writeCharacteristic(c)
            }
        } catch (e: Exception) { false }
        if (!ok) {   // Android ยังไม่ว่าง (เช่นกำลังเขียน descriptor) → ลองใหม่สูงสุด 10 ครั้ง
            if (++failN <= 10) queue.addFirst(b to done) else { failN = 0; done?.invoke(false) }
            main.postDelayed({ pump() }, 20)
            return
        }
        failN = 0
        busyOn = true
        busy = done
        val seq = ++busySeq
        main.postDelayed({ if (busyOn && busySeq == seq) finish(false) }, 3000)   // ไม่ตอบรับ 3 วิ
    }

    private fun finish(ok: Boolean) {
        val d = busy
        busy = null
        busyOn = false
        d?.invoke(ok)
        pump()
    }

    private fun flush() {
        busy?.invoke(false); busy = null; busyOn = false
        while (queue.isNotEmpty()) queue.removeFirst().second?.invoke(false)
    }

    /** ตัวนี้ไม่ใช่ C3 ของเรา (C3 ปฏิเสธ) → ตัดแล้วหาตัวอื่น */
    fun reject() {
        val a = curAddr ?: return
        rejected[a] = android.os.SystemClock.elapsedRealtime()
        try { gatt?.disconnect() } catch (e: Exception) {}
    }

    /** เปลี่ยน C3 ที่จับคู่ (null = ลืม) แล้วต่อใหม่ */
    fun setPair(a: String?) {
        pairAddr = a
        if (a != null && curAddr != null && !curAddr.equals(a, true)) try { gatt?.disconnect() } catch (e: Exception) {}
        if (a == null) try { gatt?.disconnect() } catch (e: Exception) {}
    }

    // manufacturer data FF FF 'D' 'N' flags → 1 เปิดโหมดจับคู่ · 0 ปิด · -1 เฟิร์มแวร์เก่า
    private fun openFlag(r: ScanResult): Int {
        val m = r.scanRecord?.getManufacturerSpecificData(0xFFFF) ?: return -1
        return if (m.size >= 3 && m[0] == 'D'.code.toByte() && m[1] == 'N'.code.toByte()) (m[2].toInt() and 1) else -1
    }

    /** แบบไม่กรอง: เป็น Superlink ไหม (UUID บริการ / ข้อมูลผู้ผลิต "DN" / ชื่อ DIDI-...) */
    private fun isOurs(r: ScanResult): Boolean {
        val rec = r.scanRecord ?: return false
        if (rec.serviceUuids?.any { it.uuid == SVC } == true) return true
        if (openFlag(r) >= 0) return true
        val n = rec.deviceName ?: try { r.device.name } catch (e: Exception) { null }
        return n != null && n.startsWith("DIDI")
    }

    private fun pickBest(): String? {
        val now = android.os.SystemClock.elapsedRealtime()
        var best: String? = null
        var bestR = -999
        var legacy: String? = null
        for ((a, v) in seen) {
            if ((rejected[a] ?: 0L) > now - 60000) continue
            if (v.second == 1 && v.first > bestR) { best = a; bestR = v.first }
            if (v.second < 0 && legacy == null) legacy = a
        }
        return best ?: legacy
    }

    private val scanCb = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            if (!scanning) return
            val a = result.device.address
            if (raw) {
                if (anySeen.add(a)) anyN++
                if (!isOurs(result)) return
            }
            val p = pairAddr
            if (p != null) {
                if (!a.equals(p, true)) return          // จับคู่แล้ว: ต่อเฉพาะ C3 ตัวเดิม
                stopScan(); connect(result.device); return
            }
            seen[a] = result.rssi to openFlag(result)
        }
        override fun onScanFailed(errorCode: Int) {
            scanning = false
            misses++                                  // ระบบปฏิเสธ (เช่นรหัส 2 = ช่องสแกนเต็ม) → พักนานขึ้น
            onState("scan failed $errorCode")
            retry()
        }
    }

    private fun scan() {
        if (!running) return
        if (!ctx.packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_BLUETOOTH_LE)) {
            onState("no BLE"); return          // จอนี้ไม่มี Bluetooth BLE ให้แอปใช้
        }
        val ad = adapter
        if (ad == null || !ad.isEnabled) { onState("Bluetooth off"); retry(); return }
        // Android 6-11: สแกน BLE ต้องมีสิทธิ์ตำแหน่ง + เปิด "ตำแหน่ง" ในเครื่อง (ไม่งั้นสแกนได้ 0 ตัวเงียบ ๆ)
        if (Build.VERSION.SDK_INT in 23..30) {
            if (ctx.checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                onState("no location permission"); retry(); return
            }
            val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as android.location.LocationManager
            val locOn = if (Build.VERSION.SDK_INT >= 28) lm.isLocationEnabled
                else lm.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER) || lm.isProviderEnabled(android.location.LocationManager.NETWORK_PROVIDER)
            if (!locOn) { onState("location off"); retry(); return }
        }
        val sc = ad.bluetoothLeScanner
        if (sc == null) { onState("Bluetooth off"); retry(); return }
        onState("searching C3")
        val f = ScanFilter.Builder().setServiceUuid(ParcelUuid(SVC)).build()
        // 3 รอบแรกสแกนเร็ว (หาเจอไว) · หลังจากนั้นโหมดประหยัด กันเครื่องหน่วงตอนไม่มี Superlink อยู่ใกล้ ๆ
        val st = ScanSettings.Builder()
            .setScanMode(if (misses < 3) ScanSettings.SCAN_MODE_LOW_LATENCY else ScanSettings.SCAN_MODE_BALANCED).build()
        try {
            seen.clear()
            anySeen.clear()
            anyN = 0
            sc.startScan(if (raw) emptyList() else listOf(f), st, scanCb)
            scanning = true
            onState(if (pairAddr == null) "searching C3 (pairing)" else "searching C3")
            // ยังไม่จับคู่: ฟัง 3 วิ แล้วเลือก C3 ที่เปิดโหมดจับคู่ สัญญาณแรงสุด (= อยู่ในรถเรา)
            if (pairAddr == null) main.postDelayed({
                if (scanning && pairAddr == null) {
                    val b = pickBest()
                    if (b != null) { stopScan(); adapter?.getRemoteDevice(b)?.let { connect(it) } ?: retry() }
                }
            }, 3000)
            // ไม่เจอใน 8 วิ -> หยุดแล้วลองใหม่ (Android ไม่ชอบสแกนค้างนาน)
            main.postDelayed({
                if (scanning) {
                    stopScan(); misses++
                    if (pairAddr == null) onState(if (raw) "no C3 in pairing mode|$anyN" else "no C3 in pairing mode")
                    raw = !raw                       // รอบหน้าสลับแบบ (กรอง ↔ ไม่กรอง)
                    retry()
                }
            }, 8000)
        } catch (e: Exception) {
            onState("scan error: ${e.message}")
            retry()
        }
    }

    private fun stopScan() {
        if (!scanning) return
        scanning = false
        try { adapter?.bluetoothLeScanner?.stopScan(scanCb) } catch (e: Exception) {}
    }

    private fun retry() {
        // ไม่เจอหลายรอบ → พักนานขึ้น (2 วิ → 10 วิ → 20 วิ) · ต่อติดแล้วกลับมาเร็วเหมือนเดิม
        val wait = when { misses < 3 -> 2000L; misses < 10 -> 10000L; else -> 20000L }
        if (running) main.postDelayed({ if (running && gatt == null && !scanning) scan() }, wait)
    }

    private fun connect(d: BluetoothDevice) {
        curAddr = d.address
        onState("connecting ${d.address}")
        gatt = if (Build.VERSION.SDK_INT >= 23) d.connectGatt(ctx, false, cb, BluetoothDevice.TRANSPORT_LE)
        else d.connectGatt(ctx, false, cb)
    }

    private val cb = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt, status: Int, newState: Int) {
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                g.requestConnectionPriority(BluetoothGatt.CONNECTION_PRIORITY_HIGH)
                if (!g.requestMtu(185)) g.discoverServices()
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                try { g.close() } catch (e: Exception) {}
                main.post {
                    if (gatt === g) { gatt = null; cmdC = null; flush() }
                    onState("disconnected")
                    retry()
                }
            }
        }

        override fun onCharacteristicWrite(g: BluetoothGatt, c: BluetoothGattCharacteristic, status: Int) {
            main.post { if (gatt === g) finish(status == BluetoothGatt.GATT_SUCCESS) }
        }

        override fun onMtuChanged(g: BluetoothGatt, mtu: Int, status: Int) {
            mtuNow = mtu
            g.discoverServices()
        }

        @Suppress("DEPRECATION")
        override fun onServicesDiscovered(g: BluetoothGatt, status: Int) {
            val s = g.getService(SVC)
            val dc = s?.getCharacteristic(DATA)
            cmdC = s?.getCharacteristic(CMD)
            if (dc == null || cmdC == null) { g.disconnect(); return }
            g.setCharacteristicNotification(dc, true)
            val d = dc.getDescriptor(CCCD)
            if (d != null) {
                if (Build.VERSION.SDK_INT >= 33) {
                    g.writeDescriptor(d, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
                } else {
                    d.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                    g.writeDescriptor(d)
                }
            }
            main.post { misses = 0; onState("addr:${g.device.address}"); onState("connected") }
        }

        override fun onCharacteristicChanged(g: BluetoothGatt, c: BluetoothGattCharacteristic, value: ByteArray) {
            if (c.uuid == DATA) { val v = value.copyOf(); main.post { onPacket(v) } }
        }

        @Deprecated("Deprecated in Java")
        @Suppress("DEPRECATION")
        override fun onCharacteristicChanged(g: BluetoothGatt, c: BluetoothGattCharacteristic) {
            if (Build.VERSION.SDK_INT >= 33) return   // API 33+ ใช้ตัวบน
            if (c.uuid == DATA) { val v = c.value?.copyOf() ?: return; main.post { onPacket(v) } }
        }
    }
}
