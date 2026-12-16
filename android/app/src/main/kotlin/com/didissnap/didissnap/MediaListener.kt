package com.didissnap.didissnap

import android.app.Notification
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Didi Launcher: ตัวรับสิทธิ์ "เข้าถึงการแจ้งเตือน"
 *  · ชื่อเพลงที่กำลังเล่น (MediaSession) — Android ให้อ่านได้เฉพาะแอปที่มีตัวนี้
 *  · ทางเลี้ยวถัดไปจากการนำทางของ Google Maps (อ่านเฉพาะแจ้งเตือนของแอปแผนที่ เก็บไว้ในแรมเท่านั้น)
 *  แจ้งเตือนของแอปอื่นไม่อ่าน/ไม่เก็บ
 */
class MediaListener : NotificationListenerService() {
    companion object {
        private val NAV_PKGS = setOf("com.google.android.apps.maps")
        @Volatile var navTitle = ""
        @Volatile var navText = ""
        @Volatile var navSub = ""
        @Volatile var navPkg = ""
        @Volatile var navIcon: ByteArray? = null
        @Volatile var navAt = 0L
        @Volatile var navKey = ""

        fun clear() { navTitle = ""; navText = ""; navSub = ""; navIcon = null; navAt = 0L; navKey = "" }
    }

    override fun onListenerConnected() {
        // เปิดแอปมาตอนกำลังนำทางอยู่แล้ว
        try { activeNotifications?.forEach { onNotificationPosted(it) } } catch (e: Exception) {}
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val s = sbn ?: return
        if (s.packageName !in NAV_PKGS) return
        val n = s.notification ?: return
        // เฉพาะแจ้งเตือนนำทาง (ต่อเนื่อง/ปัดทิ้งไม่ได้)
        if (n.flags and Notification.FLAG_ONGOING_EVENT == 0) return
        val ex = n.extras ?: return
        navPkg = s.packageName
        navKey = s.key
        navTitle = ex.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        navText = (ex.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: ex.getCharSequence(Notification.EXTRA_TEXT))?.toString() ?: ""
        navSub = ex.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString() ?: ""
        navIcon = try {
            val d: Drawable? = n.getLargeIcon()?.loadDrawable(this)
            d?.let { png(it) }
        } catch (e: Exception) { null }
        navAt = System.currentTimeMillis()
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        if (sbn != null && sbn.key == navKey) clear()
    }

    private fun png(d: Drawable): ByteArray? {
        val w = d.intrinsicWidth.coerceIn(1, 256)
        val h = d.intrinsicHeight.coerceIn(1, 256)
        val bm = if (d is BitmapDrawable && d.bitmap != null) d.bitmap else {
            val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val c = Canvas(b); d.setBounds(0, 0, w, h); d.draw(c); b
        }
        val o = java.io.ByteArrayOutputStream()
        bm.compress(Bitmap.CompressFormat.PNG, 100, o)
        return o.toByteArray()
    }
}
