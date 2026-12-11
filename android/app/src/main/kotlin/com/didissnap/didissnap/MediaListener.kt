package com.didissnap.didissnap

import android.service.notification.NotificationListenerService

/**
 * Didi Launcher: ตัวรับสิทธิ์ "เข้าถึงการแจ้งเตือน" — Android ให้อ่านชื่อเพลงที่กำลังเล่น (MediaSession)
 * ได้เฉพาะแอปที่มีตัวนี้และผู้ใช้เปิดสิทธิ์ให้ · ไม่ได้อ่าน/เก็บข้อความแจ้งเตือนใด ๆ
 */
class MediaListener : NotificationListenerService()
