package com.didissnap.didissnap

import android.content.Context
import java.io.File

/**
 * จับ "แอปหายไปเอง" (เด้งออก) — ปกติแอปตายแล้วไม่มีโอกาสเขียน log
 *  1) ระหว่างทำงาน จด "ยังอยู่" ลงไฟล์ทุก ~10 วิ (เวลา + หน้า + แรม)
 *  2) ปิดตามปกติ → จดว่าปิดปกติ
 *  3) เปิดรอบใหม่ ถ้ารอบก่อนไม่ได้ปิดปกติ → ลง log ว่าหายไปตอนไหน อยู่หน้าไหน + ดึง error ของรอบก่อนจาก logcat ของแอปเอง
 *  4) error ฝั่ง Java/Kotlin ที่ทำให้แอปตาย → จดทันทีก่อนตาย
 */
object CrashNote {
    @Volatile private var started = false

    private fun f(ctx: Context) = File(ctx.applicationContext.filesDir, "alive.txt")
    private fun now() = java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.US).format(java.util.Date())

    /** เรียกตอนเปิดหน้าแอป (ครั้งแรกของ process) */
    fun onStart(ctx: Context) {
        if (started) return
        started = true
        val app = ctx.applicationContext
        // error ฝั่ง Java/Kotlin ที่ไม่มีใครจับ → จดแบบเขียนทันที แล้วปล่อยให้ระบบจัดการต่อ
        val prev = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            try {
                val st = e.stackTrace.take(6).joinToString(" < ") { "${it.className.substringAfterLast('.')}.${it.methodName}:${it.lineNumber}" }
                val cause = e.cause?.let { " · สาเหตุ ${it.javaClass.simpleName}: ${it.message?.take(120)}" } ?: ""
                BleAutoStart.logNow(app, "⚠ แอปพัง (error ${t.name}) ${e.javaClass.simpleName}: ${e.message?.take(160)}$cause · $st")
                f(app).writeText("dead|${now()}|crash")
            } catch (_: Throwable) {}
            prev?.uncaughtException(t, e)
        }
        // รอบก่อนจบแบบไหน
        val last = try { f(app).takeIf { it.exists() }?.readText() ?: "" } catch (_: Exception) { "" }
        val p = last.split('|')
        if (p.size >= 3 && p[0] == "alive") {
            BleAutoStart.log(app, "⚠ รอบก่อนแอปหายไปเอง (ไม่ได้ปิดตามปกติ · เพิ่งดับกุญแจ = จอสั่งปิดเอง ไม่ใช่แอปพัง) · ยังทำงานอยู่ล่าสุด ${p[1]} · หน้า ${p[2]}" + (p.getOrNull(3)?.let { " · $it" } ?: ""))
            Thread {
                try {
                    // อ่าน logcat ได้เฉพาะของแอปเราเอง — หาข้อความ error ช่วงก่อนแอปหาย
                    val pr = Runtime.getRuntime().exec(arrayOf("logcat", "-d", "-v", "time", "-t", "3000", "*:W"))
                    val lines = pr.inputStream.bufferedReader().readLines()
                    pr.destroy()
                    val me = Regex("\\(\\s*${android.os.Process.myPid()}\\)")
                    val hit = lines.filter { l ->
                        !me.containsMatchIn(l) &&
                            (l.contains("FATAL") || l.contains("Fatal signal") || l.contains("AndroidRuntime") ||
                                l.contains("OutOfMemory") || l.contains("SIGSEGV") || l.contains("SIGABRT") ||
                                l.contains("Abort message") || l.contains("libc") || l.contains("E/flutter") ||
                                l.contains("GL error") || l.contains("Adreno") || l.contains("Mali") || l.contains("PowerVR") ||
                                l.contains("lowmemorykiller") || l.contains("ANR"))
                    }.takeLast(12)
                    if (hit.isEmpty()) BleAutoStart.log(app, "logcat รอบก่อน: ไม่พบ error (น่าจะถูกระบบปิด เช่น แรมไม่พอ/ระบบสั่งปิด หรือไลบรารีกราฟิกล่ม)")
                    else hit.reversed().forEach { BleAutoStart.log(app, "logcat รอบก่อน: ${it.take(220)}") }
                } catch (e: Exception) {
                    BleAutoStart.log(app, "อ่าน logcat ไม่ได้: ${e.javaClass.simpleName}")
                }
            }.apply { isDaemon = true; start() }
        }
        beat(app, "home", "")
    }

    /** เรียกจากตัวจับจอค้างทุก ~10 วิ */
    fun beat(ctx: Context, page: String, mem: String) {
        try { f(ctx).writeText("alive|${now()}|${page.ifEmpty { "-" }}|$mem") } catch (_: Exception) {}
    }

    /** ปิดตามปกติ */
    fun clean(ctx: Context, why: String) {
        try { f(ctx).writeText("clean|${now()}|$why") } catch (_: Exception) {}
    }
}
