package com.didissnap.didissnap

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.os.Bundle
import android.speech.tts.TextToSpeech
import java.util.Locale

/**
 * ผู้ช่วยเตือน: พูดภาษาไทยด้วยเสียงอ่านของเครื่อง (TTS)
 *  ใช้เสียงแบบ "นำทาง" — แอปเพลงที่รองรับจะหรี่เสียงลงตอนพูด แล้วดังกลับเอง
 *  status: "init" กำลังเริ่ม · "ok" มีเสียงไทย · "no-thai" ไม่มีเสียงไทย · "none" ไม่มีระบบเสียงอ่าน
 */
class Speaker(private val ctx: Context) {
    private var tts: TextToSpeech? = null
    @Volatile var status = "init"
        private set
    private var pending: Pair<String, FloatArray>? = null

    private fun ensure() {
        if (tts != null) return
        status = "init"
        tts = TextToSpeech(ctx.applicationContext) { st ->
            if (st != TextToSpeech.SUCCESS) { status = "none"; return@TextToSpeech }
            val t = tts ?: return@TextToSpeech
            val r = try { t.setLanguage(Locale("th", "TH")) } catch (e: Exception) { TextToSpeech.LANG_NOT_SUPPORTED }
            status = if (r == TextToSpeech.LANG_MISSING_DATA || r == TextToSpeech.LANG_NOT_SUPPORTED) "no-thai" else "ok"
            try {
                t.setAudioAttributes(AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
            } catch (e: Exception) {}
            pending?.let { (s, a) -> pending = null; speak(s, a[0], a[1], a[2]) }
        }
    }

    fun check(): String { ensure(); return status }

    fun speak(text: String, rate: Float, vol: Float, pitch: Float = 1f) {
        ensure()
        val t = tts
        if (t == null || status == "init") { pending = Pair(text, floatArrayOf(rate, vol, pitch)); return }
        if (status == "none") return
        try {
            t.setSpeechRate(rate)
            t.setPitch(pitch)
            val b = Bundle()
            b.putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, vol)
            t.speak(text, TextToSpeech.QUEUE_FLUSH, b, "as")
        } catch (e: Exception) {}
    }

    fun stop() { try { tts?.stop() } catch (e: Exception) {} }

    /** หน้าตั้งค่าเสียงอ่านของเครื่อง (เลือกเครื่องมือ / ลงเสียงภาษาไทย) */
    fun openSettings(): Boolean = try {
        ctx.startActivity(Intent("com.android.settings.TTS_SETTINGS").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
    } catch (e: Exception) {
        try { ctx.startActivity(Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true } catch (e2: Exception) { false }
    }

    fun shutdown() { try { tts?.shutdown() } catch (e: Exception) {}; tts = null }
}
