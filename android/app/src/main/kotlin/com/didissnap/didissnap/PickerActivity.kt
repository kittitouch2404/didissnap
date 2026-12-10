package com.didissnap.didissnap

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * ตัวช่วยเปิดตัวเลือกไฟล์ของระบบ
 * MainActivity เป็น singleInstance — ถ้าเรียก startActivityForResult ตรง ๆ ระบบจะเปิดตัวเลือกในงานใหม่
 * แล้วคืนผล "ยกเลิก" ทันที (กดเลือก GIF / ไฟล์แล้วไม่มีอะไรขึ้น) → ให้หน้าใสตัวนี้ (โหมดปกติ) เปิดแทน
 * แล้วก๊อปไฟล์ที่เลือกไว้ใน cache ก่อนปิด ส่ง path กลับไปที่ MainActivity
 */
class PickerActivity : Activity() {
    private var req = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        req = intent.getIntExtra("req", 0)
        if (savedInstanceState != null) return
        try {
            startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = intent.getStringExtra("mime") ?: "*/*"
                if (intent.getBooleanExtra("multi", false)) putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            }, 1)
        } catch (e: Exception) {
            MainActivity.deliverPick(req, null, null)
            finish()
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        // เลือกหลายไฟล์: ก๊อปทุกไฟล์ ส่ง path กลับเป็นบรรทัดละไฟล์
        val clip = data?.clipData
        if (resultCode == RESULT_OK && intent.getBooleanExtra("multi", false) && (clip != null || data?.data != null)) {
            val uris = if (clip != null) (0 until clip.itemCount).map { clip.getItemAt(it).uri } else listOf(data!!.data!!)
            Thread {
                val paths = uris.mapIndexedNotNull { i, uri ->
                    try {
                        val f = java.io.File(cacheDir, "picked_${System.currentTimeMillis()}_$i")
                        contentResolver.openInputStream(uri)!!.use { inp -> f.outputStream().use { inp.copyTo(it) } }
                        f.absolutePath
                    } catch (e: Exception) { null }
                }
                runOnUiThread {
                    MainActivity.deliverPick(req, if (paths.isEmpty()) null else paths.joinToString("\n"), null)
                    finish()
                }
            }.start()
            return
        }
        val u = data?.data
        if (resultCode != RESULT_OK || u == null) {
            MainActivity.deliverPick(req, null, null)
            finish()
            return
        }
        val type = try { contentResolver.getType(u) } catch (e: Exception) { null }
        Thread {
            val p = try {
                val f = java.io.File(cacheDir, "picked_${System.currentTimeMillis()}")
                contentResolver.openInputStream(u)!!.use { inp -> f.outputStream().use { inp.copyTo(it) } }
                f.absolutePath
            } catch (e: Exception) { null }
            runOnUiThread {
                MainActivity.deliverPick(req, p, type)
                finish()
            }
        }.start()
    }
}
