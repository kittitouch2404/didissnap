package com.didissnap.didissnap

import android.Manifest
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.bluetooth.BluetoothManager
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.os.SystemClock

/**
 * เปิดแอปเมื่อเจอ Superlink ทาง BLE (รถติด → Superlink ตื่นแล้วปล่อยสัญญาณ)
 *  - ใช้การสแกนแบบ PendingIntent ของ Android 8+: ระบบสแกนให้แม้แอปปิดอยู่ แล้วปลุก BleScanReceiver
 *  - กรองด้วย service UUID ของ Superlink · ถ้าจับคู่ไว้แล้ว ต้องเป็นตัวเดิม (ที่อยู่ / ชื่อ)
 *  - เปิดแอปเมื่อ (1) "เพิ่งเจอ" หลังหายไป ≥ 90 วิ หรือ (2) Superlink บอกว่าเครื่องเพิ่งติด (flags bit1 0 → 1)
 *    ข้อ 2 ใช้กรณี Superlink ยังไม่หลับ (ดับรถแล้วสตาร์ตใหม่ภายใน 3 นาที / จอรถสแกนต่อตอนดับเครื่อง)
 *  - ปิดแอปตอนรถยังติด แอปจะไม่เด้งกลับมาเอง (จนกว่าจะดับ-สตาร์ตใหม่)
 *  - เปิดแอปทันที แล้วลองซ้ำที่ 2.5 / 8 วิ (จอรถมักเปิดหน้า Home ทับตามหลังตอนตื่น)
 */
object BleAutoStart {
    const val SVC = "d1d15500-6f0b-4e8b-9c4e-0b5d1d150000"
    private const val GAP_MS = 90_000L
    private const val P = "didissnap_ble_auto"

    private fun pi(ctx: Context): PendingIntent {
        val i = Intent(ctx, BleScanReceiver::class.java).setAction("com.didissnap.BLE_SEEN")
        val fl = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
        return PendingIntent.getBroadcast(ctx, 77, i, fl)
    }

    fun supported(ctx: Context): Boolean =
        Build.VERSION.SDK_INT >= 26 && ctx.packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE)

    private fun has(ctx: Context, p: String) = ctx.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    /** สิทธิ์ที่ต้องมี: Android 12+ = สแกน Bluetooth · 10-11 = ตำแหน่ง "ตลอดเวลา" · 8-9 = ตำแหน่ง */
    fun missing(ctx: Context): List<String> = when {
        Build.VERSION.SDK_INT >= 31 -> listOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT).filter { !has(ctx, it) }
        Build.VERSION.SDK_INT >= 29 -> if (!has(ctx, Manifest.permission.ACCESS_FINE_LOCATION)) listOf(Manifest.permission.ACCESS_FINE_LOCATION)
            else if (!has(ctx, Manifest.permission.ACCESS_BACKGROUND_LOCATION)) listOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION) else emptyList()
        else -> if (!has(ctx, Manifest.permission.ACCESS_FINE_LOCATION)) listOf(Manifest.permission.ACCESS_FINE_LOCATION) else emptyList()
    }

    private fun scanner(ctx: Context): BluetoothLeScanner? = try {
        (ctx.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter?.let { if (it.isEnabled) it.bluetoothLeScanner else null }
    } catch (e: Exception) { null }

    @Volatile var lastErr = 0
    @Volatile var armed = false
    /** แอปเปิดอยู่บนจอ = พักสแกนเด้งเข้าแอป (ไม่ต้องใช้ แอปหา Superlink เองอยู่แล้ว)
     *  จอจีนบางรุ่นมีช่องสแกน BLE น้อย: สแกนซ้อน 3 ตัว → ระบบปฏิเสธ (รหัส 2) จนแอปหา Superlink ไม่เจอ */
    @Volatile var paused = false

    fun pauseFor(ctx: Context, p: Boolean) {
        if (paused == p) return
        paused = p
        val app = ctx.applicationContext
        if (p) {
            try { scanner(app)?.stopScan(pi(app)) } catch (e: Exception) {}
            armed = false
            fgStop(app)
        } else {
            // ช่วงที่แอปอยู่หน้าจอ เราไม่ได้สแกน แต่แอปต่อ Superlink อยู่ = ถือว่าเห็นต่อเนื่อง
            //  (ไม่งั้นพอสลับไปแอปอื่น / หน้าติดตั้งอัปเดต → นึกว่า "เจอ Superlink ใหม่" แล้วเด้งแอปกลับมาทับทันที)
            try {
                app.getSharedPreferences(P, Context.MODE_PRIVATE).edit()
                    .putLong("seen", SystemClock.elapsedRealtime()).putInt("run", -2).apply()
            } catch (e: Exception) {}
            sync(app)
            fgStart(app)
        }
    }

    /** เริ่ม/หยุดสแกนตามค่าตั้ง (เรียกซ้ำได้ · เรียกตอนเปิดแอป / บูต / ACC / Bluetooth เปิด) */
    @SuppressLint("MissingPermission")
    fun sync(ctx: Context) {
        if (!supported(ctx)) return
        val app = ctx.applicationContext
        val sc = scanner(app)
        if (sc == null) { armed = false; return }
        try { sc.stopScan(pi(app)) } catch (e: Exception) {}
        armed = false
        if (paused) return
        val p0 = Build.VERSION.SDK_INT >= 31 && !has(app, Manifest.permission.BLUETOOTH_SCAN)
        val p1 = Build.VERSION.SDK_INT < 31 && !has(app, Manifest.permission.ACCESS_FINE_LOCATION)
        if (!AutoStart.prefBool(app, "autoBle") || p0 || p1) return
        val f = ScanFilter.Builder().setServiceUuid(ParcelUuid.fromString(SVC)).build()
        val st = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_POWER).build()
        try {
            val r = sc.startScan(listOf(f), st, pi(app))
            lastErr = r
            armed = r == 0
        } catch (e: Exception) {
            lastErr = -1
        }
    }

    fun lastSeenAgoS(ctx: Context): Long {
        val t = ctx.getSharedPreferences(P, Context.MODE_PRIVATE).getLong("seen", 0)
        val now = SystemClock.elapsedRealtime()
        return if (t == 0L || t > now) -1 else (now - t) / 1000
    }

    private fun mine(ctx: Context, r: ScanResult): Boolean {
        val addr = AutoStart.prefString(ctx, "c3PairAddr")
        val name = AutoStart.prefString(ctx, "c3PairName")
        if (addr.isEmpty() && name.isEmpty()) return true            // ยังไม่จับคู่ = Superlink ตัวไหนก็ได้
        val a = try { r.device.address } catch (e: Exception) { "" }
        val n = r.scanRecord?.deviceName ?: ""
        return (addr.isNotEmpty() && a.equals(addr, true)) || (name.isNotEmpty() && n == name)
    }

    // ---- สแกนเองจาก service เบื้องหลัง (callback) — จอรถบางรุ่นไม่ส่งผลสแกนแบบ PendingIntent ตอนแอปอยู่เบื้องหลัง ----
    private var cb: ScanCallback? = null
    @Volatile var fgHits = 0
    @Volatile var fgErr = 0
    @Volatile var fgOn = false
    @Volatile var svcAlive = false

    @SuppressLint("MissingPermission")
    fun fgStart(ctx: Context) {
        val app = ctx.applicationContext
        fgStop(app)
        if (paused) return
        if (!supported(app) || !AutoStart.prefBool(app, "autoBle") || missing(app).any { !it.contains("BACKGROUND") }) return
        val sc = scanner(app) ?: return
        val c = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                fgHits++
                onResults(app, listOf(result))
            }
            override fun onBatchScanResults(results: MutableList<ScanResult>) {
                fgHits += results.size
                onResults(app, results)
            }
            override fun onScanFailed(errorCode: Int) {
                fgErr = errorCode
                fgOn = false
                log(app, "สแกนเบื้องหลังล้มเหลว รหัส $errorCode")
            }
        }
        try {
            val f = ScanFilter.Builder().setServiceUuid(ParcelUuid.fromString(SVC)).build()
            val st = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_BALANCED).build()
            sc.startScan(listOf(f), st, c)
            cb = c
            fgOn = true
            fgErr = 0
        } catch (e: Exception) {
            fgErr = -1
            log(app, "เริ่มสแกนเบื้องหลังไม่ได้: ${e.message}")
        }
    }

    @SuppressLint("MissingPermission")
    fun fgStop(ctx: Context) {
        val c = cb ?: return
        cb = null
        fgOn = false
        try { scanner(ctx.applicationContext)?.stopScan(c) } catch (e: Exception) {}
    }

    private var memSeen = 0L
    private var memRun = -2

    /** flags ในโฆษณา: bit0 โหมดจับคู่ · bit1 เครื่องติด · -1 = เฟิร์มแวร์เก่า */
    private fun flags(r: ScanResult): Int {
        val m = try { r.scanRecord?.getManufacturerSpecificData(0xFFFF) } catch (e: Exception) { null } ?: return -1
        return if (m.size >= 3 && m[0] == 'D'.code.toByte() && m[1] == 'N'.code.toByte()) m[2].toInt() and 0xFF else -1
    }

    private val h = Handler(Looper.getMainLooper())

    /** บันทึกเหตุการณ์ล่าสุด 15 บรรทัด (เวลาจริง) — โชว์ในหน้าเปิดอัตโนมัติ ไว้ไล่ว่าทำไมไม่เด้ง */
    @Synchronized
    fun log(ctx: Context, msg: String) {
        try {
            val p = ctx.applicationContext.getSharedPreferences(P, Context.MODE_PRIVATE)
            val t = java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.US).format(java.util.Date())
            val old = (p.getString("log", "") ?: "").split('\n').filter { it.isNotEmpty() }
            val l = (listOf("$t $msg") + old).take(150)
            p.edit().putString("log", l.joinToString("\n")).apply()
        } catch (e: Exception) {}
    }

    /** เขียนลงเครื่องทันที (ใช้ตอนแอปกำลังจะตาย — apply() อาจเขียนไม่ทัน) */
    @Synchronized
    fun logNow(ctx: Context, msg: String) {
        try {
            val p = ctx.applicationContext.getSharedPreferences(P, Context.MODE_PRIVATE)
            val t = java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.US).format(java.util.Date())
            val old = (p.getString("log", "") ?: "").split('\n').filter { it.isNotEmpty() }
            p.edit().putString("log", (listOf("$t $msg") + old).take(150).joinToString("\n")).commit()
        } catch (e: Exception) {}
    }

    fun logText(ctx: Context): String = ctx.getSharedPreferences(P, Context.MODE_PRIVATE).getString("log", "") ?: ""

    private fun note(ctx: Context, why: String) {
        ctx.getSharedPreferences(P, Context.MODE_PRIVATE).edit()
            .putString("why", why).putLong("whyAt", SystemClock.elapsedRealtime()).apply()
    }

    /** เหตุผลล่าสุดที่เปิด/ไม่เปิดแอป (โชว์ใต้สวิตช์) */
    fun why(ctx: Context): Pair<String, Long> {
        val p = ctx.getSharedPreferences(P, Context.MODE_PRIVATE)
        val t = p.getLong("whyAt", 0)
        val now = SystemClock.elapsedRealtime()
        return Pair(p.getString("why", "") ?: "", if (t == 0L || t > now) -1 else (now - t) / 1000)
    }

    fun runFlag(ctx: Context): Int = ctx.getSharedPreferences(P, Context.MODE_PRIVATE).getInt("run", -1)

    private fun open(ctx: Context, reason: String) {
        val app = ctx.applicationContext
        if (AutoStart.inFront) { note(app, "$reason · แอปอยู่หน้าจออยู่แล้ว"); log(app, "$reason: แอปอยู่หน้าจออยู่แล้ว"); return }
        val ok = AutoStart.launch(app, "ble-$reason")
        note(app, if (ok) "$reason → สั่งเปิดแอปแล้ว" else "$reason → ระบบบล็อกการเปิดแอป (เช็กสิทธิ์แสดงทับแอปอื่น)")
        log(app, "$reason: สั่งเปิดแอป ${if (ok) "ok" else "ถูกบล็อก"} (overlay ${AutoStart.canLaunchFromBackground(app)})")
        h.postDelayed({
            if (!AutoStart.inFront) log(app, "2.5 วิ: แอปยังไม่ขึ้น → เปิดซ้ำ ${if (AutoStart.launch(app, "ble-$reason-retry")) "ok" else "ถูกบล็อก"}")
            else log(app, "2.5 วิ: แอปขึ้นหน้าจอแล้ว")
        }, 2500)
        h.postDelayed({
            if (!AutoStart.inFront) {
                log(app, "8 วิ: แอปยังไม่ขึ้น → เปิดซ้ำ ${if (AutoStart.launch(app, "ble-$reason-retry2")) "ok" else "ถูกบล็อก"}")
                h.postDelayed({
                    if (!AutoStart.inFront) { note(app, "$reason → สั่งเปิด 3 ครั้งแล้ว แต่แอปไม่ขึ้นหน้าจอ"); log(app, "10 วิ: สั่งเปิด 3 ครั้ง แอปไม่ขึ้น") }
                }, 2000)
            }
        }, 8000)
    }

    fun onResults(ctx: Context, list: List<ScanResult>) {
        val mineL = list.filter { mine(ctx, it) }
        if (mineL.isEmpty()) return
        val fl = mineL.map { flags(it) }.maxOrNull() ?: -1
        val run = if (fl < 0) -1 else if ((fl and 2) != 0) 1 else 0
        val now = SystemClock.elapsedRealtime()
        // สแกนถี่ → ไม่ต้องเขียนค่าทุกครั้ง (เว้นแต่สถานะเครื่องเปลี่ยน)
        if (memSeen in 1..now && now - memSeen < 1500 && run == memRun) return
        memSeen = now
        memRun = run
        val p = ctx.getSharedPreferences(P, Context.MODE_PRIVATE)
        val last = p.getLong("seen", 0)
        val gap = last == 0L || last > now || now - last > GAP_MS
        val wasRun = if (gap) 0 else p.getInt("run", -1)
        val rs = when (run) { 1 -> "ติด"; 0 -> "ดับ"; else -> "?" }
        if (gap) log(ctx, "เจอ Superlink ${if (last == 0L || last > now) "ครั้งแรก" else "หลังหายไป ${(now - last) / 1000} วิ"} · เครื่อง$rs · แอป${if (AutoStart.inFront) "เปิดอยู่" else "ไม่ได้อยู่หน้าจอ"}")
        else if (run != wasRun && wasRun != -2) log(ctx, "เครื่อง: ${when (wasRun) { 1 -> "ติด"; 0 -> "ดับ"; else -> "?" }} → $rs · แอป${if (AutoStart.inFront) "เปิดอยู่" else "ไม่ได้อยู่หน้าจอ"}")
        p.edit().putLong("seen", now).putInt("run", run).apply()
        if (!AutoStart.prefBool(ctx, "autoBle")) return
        when {
            gap -> open(ctx, if (run == 1) "เจอ Superlink (เครื่องติด)" else "เจอ Superlink")
            run == 1 && wasRun == 0 -> open(ctx, "สตาร์ตรถ")
            !AutoStart.inFront && why(ctx).second !in 0L..20L ->
                note(ctx, "ไม่เปิด: เห็น Superlink ต่อเนื่อง (ต้องหายไป 90 วิ หรือสตาร์ตรถใหม่)" +
                    if (run < 0) " · เฟิร์มแวร์ Superlink ยังไม่บอกสถานะเครื่อง" else "")
        }
    }
}

class BleScanReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.getIntExtra(BluetoothLeScanner.EXTRA_ERROR_CODE, 0) != 0) return
        val list: List<ScanResult> = (if (Build.VERSION.SDK_INT >= 33)
            intent.getParcelableArrayListExtra(BluetoothLeScanner.EXTRA_LIST_SCAN_RESULT, ScanResult::class.java)
        else @Suppress("DEPRECATION") intent.getParcelableArrayListExtra(BluetoothLeScanner.EXTRA_LIST_SCAN_RESULT)) ?: return
        BleAutoStart.onResults(ctx, list)
    }
}
