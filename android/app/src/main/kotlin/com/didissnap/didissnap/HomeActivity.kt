package com.didissnap.didissnap

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * ทางเข้าปุ่ม Home (Didi Launcher) — หน้าใส ไม่มี Flutter ในตัว
 *  จอรถบางรุ่นกด Home แล้วสร้างหน้าแอปใหม่ทั้งชุด (Flutter 2 ชุดในแรม → แรมหมด / แอปเริ่มใหม่ทุกครั้ง)
 *  ตัวนี้รับปุ่ม Home แทน แล้วเรียกหน้าหลักเดิมขึ้นมา (ไม่สร้างใหม่) แล้วปิดตัวเองทันที
 */
class HomeActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            startActivity(Intent(this, MainActivity::class.java).apply {
                action = Intent.ACTION_MAIN
                putExtra("fromHomeKey", true)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            })
        } catch (_: Exception) {}
        finish()
        @Suppress("DEPRECATION") overridePendingTransition(0, 0)
    }
}
