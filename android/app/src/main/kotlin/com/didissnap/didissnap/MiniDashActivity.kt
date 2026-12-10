package com.didissnap.didissnap

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** ค่ารถล่าสุดสำหรับหน้าปัดย่อ (หน้าหลัก Didi Launcher เขียน 10 ครั้ง/วินาที · หน้าปัดย่ออ่าน) */
object MiniBus {
    @Volatile var json: String = ""
}

/**
 * Didi Launcher: หน้าปัดย่อสำหรับแบ่งจอ
 *  หน้าหลัก (Home) ถูก Android ย่อลงช่องแบ่งจอไม่ได้ จึงแยกเป็นหน้าต่างนี้ (ย่อได้)
 *  ใช้ Flutter อีกตัว (entrypoint miniMain) แค่วาดค่าที่หน้าหลักส่งมาทาง MiniBus — ไม่ต่อ Superlink ซ้ำ
 */
class MiniDashActivity : FlutterActivity() {
    override fun getDartEntrypointFunctionName(): String = "miniMain"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "didissnap/mini").setMethodCallHandler { call, result ->
            when (call.method) {
                "get" -> result.success(MiniBus.json)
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
