package com.didissnap.didissnap

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** ค่ารถล่าสุดสำหรับหน้าปัดย่อ (หน้าหลัก Didi Launcher เขียน 10 ครั้ง/วินาที · หน้าปัดย่ออ่าน) */
object MiniBus {
    @Volatile var json: String = ""
    /** เวลาที่หน้าหลักส่งค่าล่าสุด (นาฬิกานับขึ้นอย่างเดียว ไม่กระโดดตามการตั้งเวลา) */
    @Volatile var at = 0L
    fun put(s: String) { json = s; at = SystemClock.elapsedRealtime() }
    /** ปกติส่งทุก 0.1 วิ — เงียบเกิน 2.5 วิ = หน้าหลักไม่ทำงานแล้ว */
    val stale: Boolean get() = json.isNotEmpty() && SystemClock.elapsedRealtime() - at > 2500
}

/**
 * กันระบบปิดหน้าหลักทิ้งระหว่างแบ่งจอ
 *  หน้าหลักตั้ง excludeFromRecents ไว้ (กด "ล้างทั้งหมด" แล้วไม่โดนปิด) แต่ Android ถือว่า task แบบนี้
 *  ที่อยู่หลังหน้าโฮมของระบบ = ของทิ้งได้ → พอเปิดแอปใหม่ในอีกฝั่ง หน้าหลักโดนปิด หน้าปัดย่อเลยไม่มีใครส่งค่าให้
 *  แก้: ระหว่างใช้หน้าปัดย่อ ให้หน้าหลักเป็น task ปกติ · กลับมาหน้าหลักแล้วค่อยซ่อนจากรายการล่าสุดตามเดิม
 */
object MiniKeep {
    @Volatile var miniVisible = false
    fun sync(ctx: Context, exclude: Boolean) {
        if (!ctx.packageName.endsWith(".launcher")) return
        val main = MainActivity::class.java.name
        try {
            val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            for (t in am.appTasks) {
                val c = try { t.taskInfo?.baseIntent?.component?.className } catch (_: Exception) { null }
                if (c == main) t.setExcludeFromRecents(exclude)
            }
        } catch (_: Exception) {}
    }
}

/**
 * Didi Launcher: หน้าปัดย่อสำหรับแบ่งจอ
 *  หน้าหลัก (Home) ถูก Android ย่อลงช่องแบ่งจอไม่ได้ จึงแยกเป็นหน้าต่างนี้ (ย่อได้)
 *  ใช้ Flutter อีกตัว (entrypoint miniMain) แค่วาดค่าที่หน้าหลักส่งมาทาง MiniBus — ไม่ต่อ Superlink ซ้ำ
 */
class MiniDashActivity : FlutterActivity() {
    private var staleLogged = false

    override fun onStart() {
        super.onStart()
        MiniKeep.miniVisible = true
        MiniKeep.sync(this, false)
    }

    override fun onStop() {
        MiniKeep.miniVisible = false   // ยังไม่ซ่อนหน้าหลักคืน: อาจแค่ถูกแอปเต็มจอบัง เดี๋ยวกลับมาแบ่งจอต่อ
        super.onStop()
    }

    override fun onDestroy() {
        MiniKeep.miniVisible = false
        MiniKeep.sync(this, true)
        super.onDestroy()
    }

    override fun getDartEntrypointFunctionName(): String = "miniMain"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "didissnap/mini").setMethodCallHandler { call, result ->
            when (call.method) {
                "get" -> {
                    val old = MiniBus.stale
                    if (old && !staleLogged) BleAutoStart.log(this, "หน้าปัดย่อ: หน้าหลักหยุดส่งค่า")
                    staleLogged = old
                    result.success(if (old) "!" + MiniBus.json else MiniBus.json)   // ขึ้นต้น ! = ค่าเก่า
                }
                "main" -> {   // ค่าหยุด: เปิดหน้าหลักขึ้นมาใหม่
                    try { startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (e: Exception) {}
                    result.success(true)
                }
                "home" -> {
                    try {
                        startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    } catch (e: Exception) {}
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
