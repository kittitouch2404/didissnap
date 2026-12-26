package com.didissnap.didissnap

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.bluetooth.BluetoothDevice
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings

/**
 * เปิดแอปอัตโนมัติ:
 *  - autoBoot   : มือถือเปิดเครื่องเสร็จ
 *  - autoPower  : เริ่มชาร์จไฟ (ที่ชาร์จในรถจ่ายไฟตอนบิดกุญแจ) — ต้องมี service เฝ้าไว้
 *  - autoBt     : มือถือต่อ Bluetooth กับอุปกรณ์ที่เลือก (เช่น เครื่องเสียงรถ)
 *  - autoBle    : เจอ Superlink ทาง BLE (ดู BleAutoStart.kt)
 * ค่าตั้งอ่านจาก SharedPreferences ของ Flutter (คีย์ขึ้นต้นด้วย "flutter.")
 */
object AutoStart {
    private const val PREFS = "FlutterSharedPreferences"

    /** หน้าจอแอปอยู่ด้านหน้าอยู่แล้วหรือยัง (MainActivity onResume/onPause) */
    @Volatile var inFront = false
    /** แอปเปิดอยู่ด้านหน้าแล้วตอนรถติด: บอกฝั่ง Flutter (เล่นเสียงบิดกุญแจ) */
    @Volatile var onWake: ((String) -> Unit)? = null
    private var lastAuto = 0L
    private val h = Handler(Looper.getMainLooper())

    /** ห้ามเปิดแอปเองจนถึงเวลานี้ (กำลังติดตั้งอัปเดต: หน้าติดตั้งต้องไม่โดนแอปเด้งทับ) */
    @Volatile var holdUntil = 0L
    fun hold(ms: Long) { holdUntil = SystemClock.elapsedRealtime() + ms }
    val holding: Boolean get() = SystemClock.elapsedRealtime() < holdUntil

    /**
     * จอรถยนต์ (ACC on / ตื่นจากโหมดหลับ): ระบบจอมักเปิดแอปเดิม/หน้า Home ทับตามหลัง
     * จึงเปิดแอปหลังรอ 2.5 วินาที และถ้ายังไม่ขึ้นมาข้างหน้า ลองซ้ำอีกครั้งที่ 8 วินาที
     */
    fun launchCar(ctx: Context, reason: String) {
        val now = SystemClock.elapsedRealtime()
        if (now - lastAuto < 20000) return                 // กันเด้งซ้ำ ๆ (เช่น ACC + จอติดมาพร้อมกัน)
        lastAuto = now
        val app = ctx.applicationContext
        h.postDelayed({ if (!inFront) launch(app, reason) else onWake?.invoke(reason) }, 2500)
        h.postDelayed({ if (!inFront) launch(app, "$reason-retry") }, 8000)
    }

    fun prefBool(ctx: Context, key: String): Boolean = try {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean("flutter.$key", false)
    } catch (e: Exception) {
        false
    }

    fun prefString(ctx: Context, key: String): String = try {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("flutter.$key", "") ?: ""
    } catch (e: Exception) {
        ""
    }

    /** Android 10+ ต้องได้สิทธิ์ "แสดงทับแอปอื่น" ถึงจะเปิดหน้าจอแอปเองจากเบื้องหลังได้ */
    fun canLaunchFromBackground(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < 29) return true
        return Settings.canDrawOverlays(ctx)
    }

    fun launch(ctx: Context, reason: String): Boolean {
        if (holding) return false
        val i = Intent(ctx, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            putExtra("autoStartReason", reason)
        }
        return try {
            ctx.startActivity(i)
            true
        } catch (e: Exception) {
            false // ถูกระบบบล็อก (ยังไม่ได้ให้สิทธิ์แสดงทับแอปอื่น)
        }
    }

    /** ส่งค่าให้จอ CYD (ค่าเริ่มต้นเปิด) -> ต้องมี service ค้างไว้ ให้ Android ไม่ปิดแอปตอนอยู่เบื้องหลัง */
    fun cydLink(ctx: Context): Boolean = try {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean("flutter.cydLink", true)
    } catch (e: Exception) {
        true
    }

    fun needService(ctx: Context): Boolean =
        prefBool(ctx, "autoPower") || prefBool(ctx, "autoWake") || prefBool(ctx, "autoBle") || cydLink(ctx)

    /** เริ่ม/หยุด service เฝ้าการชาร์จ / ทำงานเบื้องหลัง ตามค่าตั้ง */
    fun syncService(ctx: Context) {
        BleAutoStart.sync(ctx)   // สแกนหา Superlink (BLE) ตามค่าตั้ง
        BleAutoStart.fgStart(ctx) // สแกนแบบ callback ด้วย (หยุดเองถ้าปิดสวิตช์)
        val i = Intent(ctx, PowerWatchService::class.java)
        if (needService(ctx)) {
            try {
                if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
            } catch (e: Exception) {
            }
        } else {
            try {
                ctx.stopService(i)
            } catch (e: Exception) {
            }
        }
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        BleAutoStart.log(ctx, "ระบบส่ง ${intent.action?.substringAfterLast('.')}")
        AutoStart.syncService(ctx)
        val a = intent.action ?: return
        if (a == Intent.ACTION_MY_PACKAGE_REPLACED) return
        if (AutoStart.prefBool(ctx, "autoBoot")) AutoStart.launchCar(ctx, "boot")
    }
}

/**
 * สัญญาณ ACC ON ของจอแอนดรอยด์ติดรถยี่ห้อต่าง ๆ (จอรถส่วนใหญ่ไม่ได้ปิดเครื่องจริง แค่หลับ จึงไม่มี BOOT_COMPLETED)
 * ชื่อสัญญาณต่างกันตามผู้ผลิต ใส่ไว้หลายแบบ ถ้าจอไม่ส่งก็ไม่มีผลอะไร
 */
class AccReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        BleAutoStart.log(ctx, "ระบบส่ง ACC: ${intent.action}")
        AutoStart.syncService(ctx)
        if (AutoStart.prefBool(ctx, "autoBoot") || AutoStart.prefBool(ctx, "autoWake")) {
            AutoStart.launchCar(ctx, "acc")
        }
    }
}

class BtReceiver : BroadcastReceiver() {
    companion object {
        @JvmStatic var lastKick = 0L
        @JvmStatic var skipped = 0
    }

    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action != BluetoothDevice.ACTION_ACL_CONNECTED) return
        if (AutoStart.prefBool(ctx, "autoBle")) {
            // อุปกรณ์ Bluetooth ใดก็ได้ต่อกับจอ (เช่น มือถือ) = ปลุกแอปกลับมาสแกนหา Superlink ต่อ
            val n = try { @Suppress("DEPRECATION") (intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE))?.name } catch (e: SecurityException) { null }
            // มือถือบางเครื่องต่อ-หลุดกับจอซ้ำทุก ~30 วิ → ไม่ต้องปลุกซ้ำถ้า service สแกนอยู่แล้ว
            //  (เดิมปลุก + จด log ทุกครั้ง = งานเปล่า ๆ ทุก 30 วิ)
            val now = System.currentTimeMillis()
            if (!BleAutoStart.svcAlive || now - lastKick > 10 * 60_000L) {
                lastKick = now
                BleAutoStart.log(ctx, "Bluetooth ต่อกับ ${n ?: "อุปกรณ์"} → เริ่มสแกนต่อ" + (if (BleAutoStart.svcAlive) "" else " (service ไม่ทำงาน → ปลุก)"))
                AutoStart.syncService(ctx)
            } else {
                skipped++
            }
        }
        if (!AutoStart.prefBool(ctx, "autoBt")) return
        val want = AutoStart.prefString(ctx, "autoBtAddress")
        if (want.isEmpty()) return
        @Suppress("DEPRECATION")
        val dev: BluetoothDevice? = intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        val addr = try {
            dev?.address
        } catch (e: SecurityException) {
            null
        }
        if (addr != null && addr.equals(want, ignoreCase = true)) {
            AutoStart.launch(ctx, "bluetooth")
        }
    }
}

/** service เบา ๆ ที่รอสัญญาณ "เริ่มชาร์จ" (Android ไม่ส่งสัญญาณนี้ให้แอปที่ไม่ได้รันอยู่) */
class PowerWatchService : Service() {
    private var receiver: BroadcastReceiver? = null

    override fun onBind(intent: Intent?): IBinder? = null

    private val hh = android.os.Handler(android.os.Looper.getMainLooper())
    private val rescan = object : Runnable {
        override fun run() {
            // เริ่มสแกนใหม่ทุก 5 นาที (Android ลดระดับสแกนที่ค้างนาน ๆ)
            val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
            if (pm.isInteractive) BleAutoStart.fgStart(this@PowerWatchService)
            hh.postDelayed(this, 300_000)
        }
    }

    override fun onCreate() {
        super.onCreate()
        startInForeground()
        BleAutoStart.svcAlive = true
        BleAutoStart.log(this, "service เริ่มทำงาน")
        hh.post(rescan)
        val r = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context, intent: Intent) {
                when (intent.action) {
                    Intent.ACTION_POWER_CONNECTED ->
                        if (AutoStart.prefBool(ctx, "autoPower")) AutoStart.launchCar(ctx, "power")
                    // จอรถตื่นจากโหมดหลับ (บิดกุญแจ) = จอติด
                    Intent.ACTION_SCREEN_ON, Intent.ACTION_USER_PRESENT -> {
                        if (intent.action == Intent.ACTION_SCREEN_ON) BleAutoStart.log(ctx, "จอติด")
                        if (AutoStart.prefBool(ctx, "autoWake")) AutoStart.launchCar(ctx, "wake")
                        BleAutoStart.sync(ctx)   // จอตื่น: สแกน BLE อาจถูกระบบหยุดไปตอนหลับ
                        BleAutoStart.fgStart(ctx)
                    }
                    Intent.ACTION_SCREEN_OFF -> {
                        BleAutoStart.log(ctx, "จอดับ")
                        BleAutoStart.fgStop(ctx)
                    }
                    android.bluetooth.BluetoothAdapter.ACTION_STATE_CHANGED ->
                        if (intent.getIntExtra(android.bluetooth.BluetoothAdapter.EXTRA_STATE, 0) == android.bluetooth.BluetoothAdapter.STATE_ON) {
                            BleAutoStart.log(ctx, "Bluetooth เปิด")
                            BleAutoStart.sync(ctx)
                            BleAutoStart.fgStart(ctx)
                        }
                }
            }
        }
        receiver = r
        registerReceiver(r, IntentFilter().apply {
            addAction(Intent.ACTION_POWER_CONNECTED)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_USER_PRESENT)
            addAction(android.bluetooth.BluetoothAdapter.ACTION_STATE_CHANGED)
        })
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!AutoStart.needService(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    @Suppress("DEPRECATION")
    private fun startInForeground() {
        val chId = "autostart"
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(chId, "เปิดแอปอัตโนมัติ", NotificationManager.IMPORTANCE_MIN)
            )
        }
        val pi = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, chId) else Notification.Builder(this)
        val n = b.setContentTitle("Didissnap")
            .setContentText(if (AutoStart.cydLink(this)) "กำลังทำงาน · ส่งค่าให้จอ CYD" else "รอไฟจากรถ (บิดกุญแจ) เพื่อเปิดหน้าปัด")
            .setSmallIcon(applicationInfo.icon)
            .setContentIntent(pi)
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(7, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(7, n)
        }
    }

    override fun onDestroy() {
        hh.removeCallbacks(rescan)
        BleAutoStart.fgStop(this)
        BleAutoStart.svcAlive = false
        BleAutoStart.log(this, "service หยุด")
        receiver?.let {
            try {
                unregisterReceiver(it)
            } catch (e: Exception) {
            }
        }
        super.onDestroy()
    }
}
