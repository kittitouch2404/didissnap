package com.didissnap.didissnap

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.hardware.usb.UsbRequest
import android.os.Build
import android.os.Handler
import android.os.Looper
import java.nio.ByteBuffer

/**
 * พอร์ต USB สำหรับอัปโหลดเฟิร์มแวร์เข้าจอ CYD (แยกจาก UsbSerial ของ Superlink: ต้องสั่ง DTR / RTS และเปลี่ยนความเร็วได้)
 *  CH340 / CH341 · CP210x · CDC-ACM (CH9102 / CH343) · ไม่ยุ่งกับ ESP32-C3 USB ในตัว (303A = Superlink)
 */
class UsbFlashPort(private val ctx: Context, private val onData: (ByteArray) -> Unit, private val onGone: () -> Unit) {
    private enum class Kind { CDC, CP210X, CH34X }

    private val usb = ctx.getSystemService(Context.USB_SERVICE) as UsbManager
    private val main = Handler(Looper.getMainLooper())
    @Volatile private var conn: UsbDeviceConnection? = null
    private var kind = Kind.CH34X
    private var ctrlIdx = 0
    private var epIn: UsbEndpoint? = null
    private var epOut: UsbEndpoint? = null
    private val claimed = ArrayList<UsbInterface>()
    @Volatile private var req: UsbRequest? = null

    private fun kindOf(d: UsbDevice): Kind? = when {
        d.vendorId == 0x303A -> null
        (0 until d.interfaceCount).any { d.getInterface(it).interfaceClass == UsbConstants.USB_CLASS_CDC_DATA } -> Kind.CDC
        d.vendorId == 0x10C4 -> Kind.CP210X
        d.vendorId == 0x1A86 -> Kind.CH34X
        else -> null
    }

    /** บอร์ดที่เสียบอยู่: ชื่อระบบ / ชื่อที่โชว์ / ได้สิทธิ์แล้วหรือยัง */
    fun list(): List<Map<String, Any>> = usb.deviceList.values.filter { kindOf(it) != null }.map { d ->
        val n = when (d.vendorId) { 0x10C4 -> "CP210x"; 0x1A86 -> if (kindOf(d) == Kind.CDC) "CH9102" else "CH340"; else -> "USB Serial" }
        mapOf("id" to d.deviceName, "label" to "$n (%04X:%04X)".format(d.vendorId, d.productId), "perm" to usb.hasPermission(d))
    }

    private fun find(id: String): UsbDevice? = usb.deviceList.values.firstOrNull { it.deviceName == id && kindOf(it) != null }

    fun ask(id: String) {
        val d = find(id) ?: return
        if (usb.hasPermission(d)) return
        AutoStart.hold(60000)      // หน้าขอสิทธิ์ของระบบต้องไม่โดนแอปเด้งทับ
        val flags = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
        val pi = PendingIntent.getBroadcast(ctx, 7303, Intent("com.didissnap.USB_PERMISSION").setPackage(ctx.packageName), flags)
        try { usb.requestPermission(d, pi) } catch (e: Exception) {}
    }

    /** "" = เปิดได้ · อื่น ๆ = เหตุผล */
    @Synchronized
    fun open(id: String): String {
        close()
        val d = find(id) ?: return "ไม่พบบอร์ด"
        if (!usb.hasPermission(d)) return "ยังไม่ได้อนุญาตให้ใช้ USB"
        val c = usb.openDevice(d) ?: return "มีแอปอื่นใช้บอร์ดนี้อยู่"
        kind = kindOf(d) ?: return "ไม่รู้จักบอร์ดนี้"
        conn = c
        val ok = try { setup(c, d) } catch (e: Exception) { false }
        val ep = epIn
        if (!ok || ep == null || epOut == null) { close(); return "เปิดพอร์ต USB ไม่ได้" }
        // อ่านแบบ UsbRequest (ไม่ใช้ timeout): bulkTransfer ที่หมดเวลาพอดีตอนข้อมูลเข้า ทำข้อมูลหายได้
        val r = UsbRequest()
        if (!r.initialize(c, ep)) { close(); return "เปิดพอร์ต USB ไม่ได้" }
        req = r
        Thread({ readBody(c, r, maxOf(8, ep.maxPacketSize)) }, "usb-flash-read").apply { isDaemon = true; start() }
        return ""
    }

    private fun setup(c: UsbDeviceConnection, d: UsbDevice): Boolean {
        if (kind == Kind.CDC) {
            var comm: UsbInterface? = null
            var data: UsbInterface? = null
            for (k in 0 until d.interfaceCount) {
                val i = d.getInterface(k)
                if (i.interfaceClass == UsbConstants.USB_CLASS_COMM && comm == null) comm = i
                if (i.interfaceClass == UsbConstants.USB_CLASS_CDC_DATA && data == null) data = i
            }
            if (data == null) return false
            comm?.let { claim(c, it) }
            if (!claim(c, data)) return false
            eps(data)
            ctrlIdx = comm?.id ?: 0
        } else {
            val i = d.getInterface(0)
            if (!claim(c, i)) return false
            eps(i)
            ctrlIdx = i.id
            if (kind == Kind.CP210X) {
                c.controlTransfer(0x41, 0x00, 1, ctrlIdx, null, 0, 500)            // IFC_ENABLE
                c.controlTransfer(0x41, 0x03, 0x0800, ctrlIdx, null, 0, 500)       // 8N1
            } else {
                val t = ByteArray(8)
                c.controlTransfer(0xC0, 0x5F, 0, 0, t, 2, 500)
                c.controlTransfer(0x40, 0xA1, 0, 0, null, 0, 500)
                baud(115200)
                c.controlTransfer(0xC0, 0x95, 0x2518, 0, t, 2, 500)
                c.controlTransfer(0x40, 0x9A, 0x2518, 0x00C3, null, 0, 500)        // 8N1 + เปิด RX / TX
                c.controlTransfer(0xC0, 0x95, 0x0706, 0, t, 2, 500)
                c.controlTransfer(0x40, 0xA1, 0x501F, 0xD90A, null, 0, 500)
            }
        }
        val ok = baud(115200)
        lines(dtr = false, rts = false)
        return ok
    }

    fun baud(v: Int): Boolean {
        val c = conn ?: return false
        val b = byteArrayOf((v and 0xff).toByte(), (v shr 8 and 0xff).toByte(), (v shr 16 and 0xff).toByte(), (v shr 24 and 0xff).toByte())
        return when (kind) {
            Kind.CDC -> c.controlTransfer(0x21, 0x20, 0, ctrlIdx, b + byteArrayOf(0, 0, 8), 7, 500) >= 0
            Kind.CP210X -> c.controlTransfer(0x41, 0x1E, 0, ctrlIdx, b, 4, 500) >= 0
            Kind.CH34X -> {
                var f = 1532620800L / v
                var div = 3
                while (f > 0xfff0 && div > 0) { f = f shr 3; div-- }
                f = 0x10000 - f
                c.controlTransfer(0x40, 0x9A, 0x1312, (f and 0xff00L).toInt() or div or 0x80, null, 0, 500) >= 0 &&
                    c.controlTransfer(0x40, 0x9A, 0x0F2C, (f and 0xffL).toInt(), null, 0, 500) >= 0
            }
        }
    }

    /** true = ดึงสายลง (RTS → รีเซ็ต · DTR → BOOT) */
    fun lines(dtr: Boolean, rts: Boolean): Boolean {
        val c = conn ?: return false
        val v = (if (dtr) 1 else 0) or (if (rts) 2 else 0)
        return when (kind) {
            Kind.CDC -> c.controlTransfer(0x21, 0x22, v, ctrlIdx, null, 0, 500)
            Kind.CP210X -> c.controlTransfer(0x41, 0x07, 0x0300 or v, ctrlIdx, null, 0, 500)
            Kind.CH34X -> c.controlTransfer(0x40, 0xA4, ((if (dtr) 0x20 else 0) or (if (rts) 0x40 else 0)).inv() and 0xFF, 0, null, 0, 500)
        } >= 0
    }

    private fun readBody(c: UsbDeviceConnection, r: UsbRequest, size: Int) {
        val buf = ByteBuffer.allocate(size)
        try {
            while (conn === c) {
                buf.clear()
                @Suppress("DEPRECATION")
                if (!r.queue(buf, size)) break
                if (c.requestWait() == null) break
                val n = buf.position()
                if (n > 0) {
                    val b = buf.array().copyOf(n)
                    main.post { onData(b) }
                }
            }
        } catch (e: Exception) {
        }
        if (conn === c) main.post { onGone() }
    }

    fun write(b: ByteArray): Boolean {
        val c = conn ?: return false
        val ep = epOut ?: return false
        var off = 0
        while (off < b.size) {
            val chunk = if (off == 0) b else b.copyOfRange(off, b.size)
            val r = c.bulkTransfer(ep, chunk, chunk.size, 3000)
            if (r <= 0) return false
            off += r
        }
        return true
    }

    @Synchronized
    fun close() {
        val c = conn
        conn = null
        val r = req
        req = null
        if (r != null) { try { r.cancel() } catch (e: Exception) {} }
        if (c != null) {
            for (i in claimed) try { c.releaseInterface(i) } catch (e: Exception) {}
            try { c.close() } catch (e: Exception) {}
        }
        claimed.clear()
        epIn = null; epOut = null
    }

    private fun eps(i: UsbInterface) {
        for (e in 0 until i.endpointCount) {
            val ep = i.getEndpoint(e)
            if (ep.type != UsbConstants.USB_ENDPOINT_XFER_BULK) continue
            if (ep.direction == UsbConstants.USB_DIR_IN) epIn = ep else epOut = ep
        }
    }

    private fun claim(c: UsbDeviceConnection, i: UsbInterface): Boolean {
        if (!c.claimInterface(i, true)) return false
        claimed.add(i)
        return true
    }
}
