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
import java.util.concurrent.TimeoutException

/**
 * สาย USB → Superlink (จอแอนดรอยด์เป็น USB host) · ไดรเวอร์ในตัว ไม่ใช้ไลบรารีนอก
 *  - ESP32-C3 USB ในตัวชิป (Espressif 303A) / อุปกรณ์ CDC-ACM ทั่วไป
 *  - CP210x (Silicon Labs 10C4) · CH340/CH341 (WCH 1A86) — บอร์ด ESP32 30 ขา
 * 115200 8N1 · DTR/RTS = ปิด (แบบเดียวกับ Windows: ESP32 ไม่รีเซ็ต / ไม่เข้าโหมดแฟลชตอนเปิดพอร์ต)
 * ส่งขึ้น Flutter: ByteArray = ข้อมูลดิบ (แอปตัดบรรทัด "~base64") · String = สถานะ
 */
class UsbSerial(private val ctx: Context, private val onData: (ByteArray) -> Unit, private val onState: (String) -> Unit) {
    private enum class Kind { CDC, CP210X, CH34X }

    private val usb = ctx.getSystemService(Context.USB_SERVICE) as UsbManager
    private val main = Handler(Looper.getMainLooper())
    @Volatile private var run = false
    @Volatile private var conn: UsbDeviceConnection? = null
    private var dev: UsbDevice? = null
    private var epIn: UsbEndpoint? = null
    private var epOut: UsbEndpoint? = null
    private val claimed = ArrayList<UsbInterface>()
    private var loop: Thread? = null
    private var reader: Thread? = null
    private var askedAt = -20000L
    /** รอบการทำงาน: เธรดของรอบเก่า (หยุดไปแล้ว) ห้ามแตะพอร์ตของรอบใหม่ */
    @Volatile private var gen = 0

    companion object {
        /** ตัวที่ใช้สายอยู่ — ทั้งแอปมีได้ตัวเดียว: หน้าแอปถูกสร้างใหม่ (บิดกุญแจ / เสียบสาย) แล้วตัวเก่ายังวิ่ง = แย่งพอร์ตกันเอง หลุดสลับกันทุก ~3 วิ */
        private var owner: UsbSerial? = null
        @Synchronized private fun take(me: UsbSerial): UsbSerial? { val o = owner; owner = me; return if (o === me) null else o }
        @Synchronized private fun drop(me: UsbSerial) { if (owner === me) owner = null }
    }
    private var lastState = ""

    /** ชื่อ / ชนิดอุปกรณ์ที่ต่ออยู่ (โชว์ในแอป) */
    @Volatile var current = ""

    private fun state(s: String) {
        if (s == lastState) return
        lastState = s
        main.post { onState(s) }
    }

    private fun kindOf(d: UsbDevice): Kind? = when (d.vendorId) {
        0x10C4 -> Kind.CP210X
        0x1A86 -> Kind.CH34X
        0x303A -> Kind.CDC
        else -> if ((0 until d.interfaceCount).any { d.getInterface(it).interfaceClass == UsbConstants.USB_CLASS_CDC_DATA }) Kind.CDC else null
    }

    /** อุปกรณ์ที่รองรับ (Superlink ก่อน: C3 → CP210x → CH340 → CDC อื่น) */
    private fun pick(): UsbDevice? = usb.deviceList.values
        .filter { kindOf(it) != null }
        .sortedBy { when (it.vendorId) { 0x303A -> 0; 0x10C4 -> 1; 0x1A86 -> 2; else -> 3 } }
        .firstOrNull()

    fun start() {
        take(this)?.stop()
        if (run) return
        run = true
        lastState = ""
        val g = ++gen
        loop = Thread({ loopBody(g) }, "usb-serial").apply { isDaemon = true; start() }
    }

    fun stop() {
        run = false
        gen++
        loop?.interrupt()
        loop = null
        close()
        drop(this)
    }

    private fun loopBody(g: Int) {
        while (run && g == gen) {
            try {
                val c = conn
                if (c != null) {
                    // หลุด: อุปกรณ์หายจากรายการ หรือเธรดอ่านเลิกแล้ว
                    val d = dev
                    fun gone() = d == null || usb.deviceList.values.none { it.deviceName == d.deviceName }
                    var lost = gone()
                    if (lost || reader?.isAlive != true) {
                        if (!lost) { Thread.sleep(300); lost = gone() }   // ระบบแจ้งถอดช้ากว่าเธรดอ่านเล็กน้อย
                        val errs = readErrs
                        close()
                        state("disconnected")
                        // หาย = ระบบ USB มองไม่เห็นบอร์ดแล้ว (สาย / จุดต่อ / ไฟ) · อ่านไม่ได้ = บอร์ดยังอยู่ แต่อ่านผิดพลาด หรือแอปอื่นแย่งใช้
                        state(if (lost) "usb สายหลุด: หาย" else "usb สายหลุด: อ่านไม่ได้ ($errs)")
                    }
                } else {
                    tryOpen(g)
                }
                Thread.sleep(1000)
            } catch (e: InterruptedException) {
                break
            } catch (e: Exception) {
                if (g != gen) break
                close()
                state("usb ${e.javaClass.simpleName}")
                try { Thread.sleep(2000) } catch (e2: InterruptedException) { break }
            }
        }
    }

    private fun tryOpen(g: Int) {
        val d = pick()
        if (d == null) { state("usb no device"); return }
        if (!usb.hasPermission(d)) {
            val now = android.os.SystemClock.elapsedRealtime()
            if (now - askedAt > 15000) {      // ถามสิทธิ์ (หน้าต่างของระบบ) ไม่ถี่เกิน 15 วิ
                askedAt = now
                val flags = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                val pi = PendingIntent.getBroadcast(ctx, 7302,
                    Intent("com.didissnap.USB_PERMISSION").setPackage(ctx.packageName), flags)
                main.post { try { usb.requestPermission(d, pi) } catch (e: Exception) {} }
            }
            state("usb perm ${label(d)}")
            return
        }
        val k = kindOf(d) ?: return
        state("usb opening ${label(d)}")
        val c = usb.openDevice(d)
        if (c == null) { state("usb busy ${label(d)}"); return }
        if (g != gen) { c.close(); return }
        conn = c
        dev = d
        val ok = try {
            when (k) {
                Kind.CDC -> openCdc(c, d)
                Kind.CP210X -> openCp210x(c, d)
                Kind.CH34X -> openCh34x(c, d)
            }
        } catch (e: Exception) { false }
        if (g != gen) { try { c.close() } catch (e: Exception) {}; return }   // ถูกสั่งหยุดระหว่างเปิดพอร์ต
        if (!ok || epIn == null || epOut == null) {
            close()
            state("usb เปิด ${label(d)} ไม่ได้")
            return
        }
        current = label(d)
        val rd = Thread({ readBody(c) }, "usb-read").apply { isDaemon = true }
        reader = rd
        rd.start()
        lastState = ""
        state("connected")
    }

    private fun label(d: UsbDevice): String {
        val n = when (d.vendorId) {
            0x303A -> "ESP32-C3"
            0x10C4 -> "CP210x"
            0x1A86 -> "CH340"
            else -> "USB Serial"
        }
        return "$n (%04X:%04X)".format(d.vendorId, d.productId)
    }

    /** จำนวนครั้งที่ USB อ่านแล้วได้ว่าง (แพ็กเก็ตยาว 0 ตามปกติก็นับ — ดูประกอบใน log เท่านั้น) */
    @Volatile var readErrs = 0

    /**
     * อ่านแบบเข้าคิวรอไว้ตลอด (Android 8+): โฮสต์ถามอุปกรณ์ต่อเนื่อง ไม่มีช่วงว่าง
     * เดิม bulkTransfer + หมดเวลา 200 ms: ถ้าหมดเวลากลางก้อน ระบบทิ้งข้อมูลที่รับมาแล้วทั้งก้อน
     */
    private fun readBody(c: UsbDeviceConnection) {
        val ep = epIn ?: return
        readErrs = 0
        if (Build.VERSION.SDK_INT >= 26) readQueued(c, ep) else readBulk(c, ep)
    }

    @android.annotation.TargetApi(26)
    private fun readQueued(c: UsbDeviceConnection, ep: UsbEndpoint) {
        val reqs = ArrayList<UsbRequest>()
        try {
            for (i in 0 until 16) {
                val r = UsbRequest()
                if (!r.initialize(c, ep)) { r.close(); break }
                reqs.add(r)
                val bb = ByteBuffer.allocateDirect(maxOf(64, ep.maxPacketSize))   // 1 แพ็กเก็ตต่อคำขอ: ได้ข้อมูลทันที ไม่มีครึ่งก้อน
                r.clientData = bb
                if (!r.queue(bb)) return
            }
            if (reqs.isEmpty()) return
            var empty = 0
            while (run && conn === c) {
                val r = try { c.requestWait(200) } catch (e: TimeoutException) { continue } ?: return
                val bb = r.clientData as? ByteBuffer ?: continue
                val n = bb.position()
                if (n > 0) {
                    empty = 0
                    val b = ByteArray(n)
                    bb.flip()
                    bb.get(b)
                    main.post { onData(b) }
                } else {
                    readErrs++
                    if (++empty > 2000) return
                    if (empty > 16) Thread.sleep(2)
                }
                bb.clear()
                if (!r.queue(bb)) return
            }
        } catch (e: Exception) {
            // ปิดพอร์ต / ถอดสาย → loop เปิดใหม่เอง
        } finally {
            for (r in reqs) { try { r.cancel() } catch (e: Exception) {}; try { r.close() } catch (e: Exception) {} }
        }
    }

    private fun readBulk(c: UsbDeviceConnection, ep: UsbEndpoint) {
        val buf = ByteArray(maxOf(64, ep.maxPacketSize) * 4)
        var errs = 0
        while (run && conn === c) {
            val n = c.bulkTransfer(ep, buf, buf.size, 200)
            if (n > 0) {
                errs = 0
                val b = buf.copyOf(n)
                main.post { onData(b) }
            } else if (n < 0) {
                // หมดเวลา (ไม่มีข้อมูล) ก็ได้ -1 · ถ้าอุปกรณ์หายไป loop จะปิดให้เอง
                if (usb.deviceList.values.none { it.deviceName == dev?.deviceName }) break
                if (++errs > 3000) break
            }
        }
    }

    @Synchronized
    fun write(b: ByteArray): Boolean {
        val c = conn ?: return false
        val ep = epOut ?: return false
        var off = 0
        while (off < b.size) {
            val n = minOf(b.size - off, 4096)
            val chunk = if (off == 0 && n == b.size) b else b.copyOfRange(off, off + n)
            val r = c.bulkTransfer(ep, chunk, n, 500)
            if (r <= 0) return false
            off += r
        }
        return true
    }

    private fun close() {
        val c = conn
        conn = null
        try { reader?.join(400) } catch (e: Exception) {}
        reader = null
        if (c != null) {
            for (i in claimed) try { c.releaseInterface(i) } catch (e: Exception) {}
            try { c.close() } catch (e: Exception) {}
        }
        claimed.clear()
        epIn = null; epOut = null; dev = null
        current = ""
    }

    private fun bulkEps(i: UsbInterface) {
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

    // ---- CDC-ACM (ESP32-C3 USB Serial/JTAG ฯลฯ) ----
    private fun openCdc(c: UsbDeviceConnection, d: UsbDevice): Boolean {
        var comm: UsbInterface? = null
        var data: UsbInterface? = null
        for (k in 0 until d.interfaceCount) {
            val i = d.getInterface(k)
            if (i.interfaceClass == UsbConstants.USB_CLASS_COMM && comm == null) comm = i
            if (i.interfaceClass == UsbConstants.USB_CLASS_CDC_DATA && data == null) data = i
        }
        if (data == null) return false
        comm?.let { claim(c, it) }      // บางตัวไม่มี / claim ไม่ได้ ก็ยังส่งข้อมูลได้
        if (!claim(c, data)) return false
        bulkEps(data)
        val idx = comm?.id ?: 0
        val baud = 115200
        val lc = byteArrayOf(
            (baud and 0xff).toByte(), (baud shr 8 and 0xff).toByte(), (baud shr 16 and 0xff).toByte(), (baud shr 24 and 0xff).toByte(),
            0, 0, 8)                                                   // 1 stop · no parity · 8 bits
        c.controlTransfer(0x21, 0x20, 0, idx, lc, lc.size, 500)         // SET_LINE_CODING
        c.controlTransfer(0x21, 0x22, 0, idx, null, 0, 500)             // SET_CONTROL_LINE_STATE: DTR=0 RTS=0
        return true
    }

    // ---- CP210x ----
    private fun openCp210x(c: UsbDeviceConnection, d: UsbDevice): Boolean {
        val i = d.getInterface(0)
        if (!claim(c, i)) return false
        bulkEps(i)
        val idx = i.id
        val req = 0x41
        c.controlTransfer(req, 0x00, 1, idx, null, 0, 500)              // IFC_ENABLE
        val b = 115200
        val bb = byteArrayOf((b and 0xff).toByte(), (b shr 8 and 0xff).toByte(), (b shr 16 and 0xff).toByte(), (b shr 24 and 0xff).toByte())
        c.controlTransfer(req, 0x1E, 0, idx, bb, 4, 500)                // SET_BAUDRATE
        c.controlTransfer(req, 0x03, 0x0800, idx, null, 0, 500)         // SET_LINE_CTL: 8N1
        c.controlTransfer(req, 0x07, 0x0300, idx, null, 0, 500)         // SET_MHS: DTR=0 RTS=0
        return true
    }

    // ---- CH340 / CH341 (ลำดับเดียวกับ usb-serial-for-android) ----
    private fun openCh34x(c: UsbDeviceConnection, d: UsbDevice): Boolean {
        val i = d.getInterface(0)
        if (!claim(c, i)) return false
        bulkEps(i)
        val out = 0x40
        val inp = 0xC0
        val tmp = ByteArray(8)
        c.controlTransfer(inp, 0x5F, 0, 0, tmp, 2, 500)
        c.controlTransfer(out, 0xA1, 0, 0, null, 0, 500)
        ch34xBaud(c, 115200)
        c.controlTransfer(inp, 0x95, 0x2518, 0, tmp, 2, 500)
        c.controlTransfer(out, 0x9A, 0x2518, 0x0050, null, 0, 500)      // 8N1
        c.controlTransfer(inp, 0x95, 0x0706, 0, tmp, 2, 500)
        c.controlTransfer(out, 0xA1, 0x501F, 0xD90A, null, 0, 500)
        ch34xBaud(c, 115200)
        c.controlTransfer(out, 0xA4, 0xFF, 0, null, 0, 500)             // DTR=0 RTS=0 (บิตกลับด้าน)
        return true
    }

    private fun ch34xBaud(c: UsbDeviceConnection, baud: Int) {
        var factor = 1532620800L / baud
        var div = 3
        while (factor > 0xfff0 && div > 0) { factor = factor shr 3; div-- }
        factor = 0x10000 - factor
        div = div or 0x0080
        val v1 = (factor and 0xff00L).toInt() or div
        val v2 = (factor and 0xffL).toInt()
        c.controlTransfer(0x40, 0x9A, 0x1312, v1, null, 0, 500)
        c.controlTransfer(0x40, 0x9A, 0x0F2C, v2, null, 0, 500)
    }
}
