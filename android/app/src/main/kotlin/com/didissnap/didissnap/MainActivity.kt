package com.didissnap.didissnap

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.content.BroadcastReceiver
import android.content.IntentFilter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.Executors

/**
 * ส่วน native ของแอป:
 *  - Bluetooth Classic (SPP) สำหรับ ELM327 / Vgate iCar Pro
 *  - ผูกการเชื่อมต่อเข้ากับ WiFi (สำหรับ ESP32 / ELM327 WiFi ที่ไม่มีเน็ต)
 */
class MainActivity : FlutterActivity() {
    // โหมดวาดภาพสำรอง: ส่งภาพผ่าน TextureView แทน SurfaceView (จอรถบางรุ่น ส่วนแสดงผลค้างกับแบบปกติ)
    override fun getRenderMode(): RenderMode =
        if (getSharedPreferences("didi_wd", Context.MODE_PRIVATE).getBoolean("texture", false)) RenderMode.texture else RenderMode.surface

    private val sppUuid: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private val mainHandler = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private val audioIo = Executors.newSingleThreadExecutor()   // เสียงเตือน: แยกเธรด ไม่ให้ไปหน่วง Bluetooth
    private val appIo = Executors.newSingleThreadExecutor()     // Didi Launcher: รายชื่อแอป / ไอคอน (ไม่ไปหน่วง Bluetooth)

    @Volatile private var socket: BluetoothSocket? = null
    @Volatile private var out: OutputStream? = null
    @Volatile private var generation = 0
    private var sink: EventChannel.EventSink? = null
    private var pendingPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        val ch = MethodChannel(messenger, "didissnap/native")
        chan = ch
        AutoStart.onWake = { r -> mainHandler.post { chan?.invokeMethod("carWake", r) } }
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "launchReason" -> result.success(intent?.getStringExtra("autoStartReason"))
                // ---- Didi Launcher: รายชื่อแอป / ไอคอน / เปิดแอป / ปุ่มเพลง / เลือกหน้าหลัก
                "apps" -> appIo.execute {
                    val r = try { launcherApps() } catch (e: Exception) { emptyList<Map<String, String>>() }
                    mainHandler.post { result.success(r) }
                }
                "appIcon" -> {
                    val pkg = call.argument<String>("pkg") ?: ""
                    val px = call.argument<Int>("px") ?: 96
                    appIo.execute {
                        val b = try { appIconPng(pkg, px) } catch (e: Exception) { null }
                        mainHandler.post { result.success(b) }
                    }
                }
                "uptime" -> result.success(android.os.SystemClock.elapsedRealtime())
                "pickInfo" -> result.success(PickerActivity.lastInfo)
                // ---- แกลเลอรีในแอป: สิทธิ์อ่านรูป · รายการรูป (MediaStore) · ภาพย่อ · ก๊อปไฟล์ที่เลือก
                "reqImages" -> {
                    val perm = if (Build.VERSION.SDK_INT >= 33) "android.permission.READ_MEDIA_IMAGES" else Manifest.permission.READ_EXTERNAL_STORAGE
                    if (checkSelfPermission(perm) == PackageManager.PERMISSION_GRANTED) result.success(true)
                    else { pendingImg?.success(false); pendingImg = result; requestPermissions(arrayOf(perm), REQ_IMG) }
                }
                "listImages" -> io.execute {
                    val out = ArrayList<Map<String, Any>>()
                    try {
                        val col = android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                        val proj = arrayOf(android.provider.MediaStore.Images.Media._ID, android.provider.MediaStore.Images.Media.DISPLAY_NAME,
                            android.provider.MediaStore.Images.Media.BUCKET_DISPLAY_NAME, android.provider.MediaStore.Images.Media.MIME_TYPE)
                        contentResolver.query(col, proj, null, null, android.provider.MediaStore.Images.Media.DATE_MODIFIED + " DESC")?.use { c ->
                            while (c.moveToNext() && out.size < 3000) {
                                val id = c.getLong(0)
                                out.add(mapOf("uri" to android.content.ContentUris.withAppendedId(col, id).toString(),
                                    "name" to (c.getString(1) ?: ""), "bucket" to (c.getString(2) ?: ""), "mime" to (c.getString(3) ?: "")))
                            }
                        }
                    } catch (e: Exception) {}
                    mainHandler.post { result.success(out) }
                }
                "imgThumb" -> {
                    val u = android.net.Uri.parse(call.argument<String>("uri") ?: "")
                    io.execute {
                        val bytes = try {
                            val bm = if (Build.VERSION.SDK_INT >= 29) contentResolver.loadThumbnail(u, android.util.Size(200, 200), null)
                            else contentResolver.openInputStream(u)!!.use { s ->
                                android.graphics.BitmapFactory.decodeStream(s, null, android.graphics.BitmapFactory.Options().apply { inSampleSize = 4 })
                            }
                            val o = java.io.ByteArrayOutputStream()
                            bm?.compress(android.graphics.Bitmap.CompressFormat.JPEG, 80, o)
                            o.toByteArray()
                        } catch (e: Exception) { null }
                        mainHandler.post { result.success(bytes) }
                    }
                }
                "copyUris" -> {
                    val uris = call.argument<List<String>>("uris") ?: emptyList()
                    io.execute {
                        val paths = uris.mapIndexedNotNull { i, s ->
                            try {
                                val f = java.io.File(cacheDir, "picked_${System.currentTimeMillis()}_$i")
                                contentResolver.openInputStream(android.net.Uri.parse(s))!!.use { inp -> f.outputStream().use { inp.copyTo(it) } }
                                f.absolutePath
                            } catch (e: Exception) { null }
                        }
                        mainHandler.post { result.success(paths) }
                    }
                }
                // ทางเลี้ยวถัดไปจาก Google Maps (อ่านจากแจ้งเตือนนำทาง · ต้องเปิดสิทธิ์เข้าถึงการแจ้งเตือน)
                "curPage" -> { curPage = call.arguments as? String ?: ""; result.success(null) }
                "texMode" -> {   // โหมดวาดภาพสำรอง (TextureView) · ใส่ true/false = ตั้ง · ไม่ใส่ = อ่าน · มีผลตอนเปิดแอปใหม่
                    val p = getSharedPreferences("didi_wd", Context.MODE_PRIVATE)
                    val v = call.arguments as? Boolean
                    if (v != null) p.edit().putBoolean("texture", v).apply()
                    result.success(p.getBoolean("texture", false))
                }
                "navInfo" -> {
                    val cn = android.content.ComponentName(this, MediaListener::class.java)
                    val on = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")?.contains(cn.flattenToString()) == true
                    result.success(mapOf("ok" to on, "active" to (MediaListener.navAt > 0), "title" to MediaListener.navTitle,
                        "text" to MediaListener.navText, "sub" to MediaListener.navSub, "icon" to MediaListener.navIcon,
                        "at" to MediaListener.navAt, "pkg" to MediaListener.navPkg))
                }
                // แรมของเครื่อง + สาเหตุที่แอปถูกปิดครั้งก่อน (Android 11+) ไว้ลง log
                "memInfo" -> {
                    val am = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
                    val mi = android.app.ActivityManager.MemoryInfo(); am.getMemoryInfo(mi)
                    var exit = ""
                    if (Build.VERSION.SDK_INT >= 30) try {
                        am.getHistoricalProcessExitReasons(packageName, 0, 3).forEach { e ->
                            val r = when (e.reason) {
                                android.app.ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY"
                                android.app.ApplicationExitInfo.REASON_CRASH -> "CRASH"
                                android.app.ApplicationExitInfo.REASON_CRASH_NATIVE -> "CRASH_NATIVE"
                                android.app.ApplicationExitInfo.REASON_ANR -> "ANR"
                                android.app.ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED"
                                android.app.ApplicationExitInfo.REASON_OTHER -> "OTHER"
                                android.app.ApplicationExitInfo.REASON_USER_REQUESTED -> "USER"
                                android.app.ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "EXCESSIVE"
                                else -> "R${e.reason}"
                            }
                            exit += "$r imp=${e.importance} pss=${e.pss / 1024}MB rss=${e.rss / 1024}MB ${java.text.SimpleDateFormat("HH:mm:ss").format(java.util.Date(e.timestamp))} ${e.description ?: ""}; "
                        }
                    } catch (e: Exception) {}
                    // แรมที่แอปเราใช้จริง (PSS รวม Flutter / รูป / native) + ส่วน Java heap
                    var appMb = -1L; var javaMb = -1L; var gfxMb = -1L; var natMb = -1L; var othMb = -1L
                    try {
                        val d = android.os.Debug.MemoryInfo(); android.os.Debug.getMemoryInfo(d)
                        appMb = d.totalPss / 1024L
                        // แยกส่วน: กราฟิก (ภาพในชิปกราฟิก/บัฟเฟอร์จอ) · native (Flutter/Dart/ถอดรูป)
                        gfxMb = (d.getMemoryStat("summary.graphics")?.toLongOrNull() ?: -1024L) / 1024L
                        natMb = (d.getMemoryStat("summary.native-heap")?.toLongOrNull() ?: -1024L) / 1024L
                        // จอรถ MTK: หน่วยความจำชิปกราฟิกไม่แยกให้ (กราฟิก = 0) → ไปโผล่ใน "อื่น ๆ" + "ระบบ"
                        othMb = ((d.getMemoryStat("summary.private-other")?.toLongOrNull() ?: 0L) + (d.getMemoryStat("summary.system")?.toLongOrNull() ?: 0L)) / 1024L
                        val rt = Runtime.getRuntime(); javaMb = (rt.totalMemory() - rt.freeMemory()) / 1048576
                    } catch (_: Exception) {}
                    result.success(mapOf("total" to mi.totalMem / 1048576, "avail" to mi.availMem / 1048576, "low" to mi.lowMemory,
                        "limit" to am.memoryClass, "large" to am.largeMemoryClass, "exit" to exit, "sdk" to Build.VERSION.SDK_INT,
                        "app" to appMb, "java" to javaMb, "gfx" to gfxMb, "nat" to natMb, "oth" to othMb, "proc" to procDiag(true)))
                }
                "launchApp" -> {
                    val pkg = call.argument<String>("pkg") ?: ""
                    val li = packageManager.getLaunchIntentForPackage(pkg)
                    if (li == null) result.success(false) else {
                        li.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
                        try { startActivity(li); result.success(true) } catch (e: Exception) { result.success(false) }
                    }
                }
                "mediaKey" -> {
                    val code = when (call.argument<String>("key")) {
                        "next" -> android.view.KeyEvent.KEYCODE_MEDIA_NEXT
                        "prev" -> android.view.KeyEvent.KEYCODE_MEDIA_PREVIOUS
                        else -> android.view.KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
                    }
                    val pkg = call.argument<String>("pkg") ?: ""
                    // 1) แอปที่เลือกมี media session อยู่ → สั่งตรงที่แอปนั้น
                    if (pkg.isNotEmpty()) {
                        try {
                            val cn = android.content.ComponentName(this, MediaListener::class.java)
                            val msm = getSystemService(Context.MEDIA_SESSION_SERVICE) as android.media.session.MediaSessionManager
                            val c = msm.getActiveSessions(cn).firstOrNull { it.packageName == pkg }
                            if (c != null) {
                                val tc = c.transportControls
                                when (code) {
                                    android.view.KeyEvent.KEYCODE_MEDIA_NEXT -> tc.skipToNext()
                                    android.view.KeyEvent.KEYCODE_MEDIA_PREVIOUS -> tc.skipToPrevious()
                                    else -> if (c.playbackState?.state == android.media.session.PlaybackState.STATE_PLAYING) tc.pause() else tc.play()
                                }
                                result.success("session"); return@setMethodCallHandler
                            }
                        } catch (e: Exception) {}
                        // 2) ยังไม่มี session (แอปยังไม่เคยเล่น) → ส่งปุ่มสื่อไปที่แอปนั้นโดยตรง
                        try {
                            val k = if (code == android.view.KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE) android.view.KeyEvent.KEYCODE_MEDIA_PLAY else code
                            for (a in listOf(android.view.KeyEvent.ACTION_DOWN, android.view.KeyEvent.ACTION_UP)) {
                                sendBroadcast(Intent(Intent.ACTION_MEDIA_BUTTON).setPackage(pkg).putExtra(Intent.EXTRA_KEY_EVENT, android.view.KeyEvent(a, k)))
                            }
                            result.success("bcast"); return@setMethodCallHandler
                        } catch (e: Exception) {}
                    }
                    // 3) ไม่ได้เลือกแอป → ปุ่มสื่อของระบบ (แอปที่เล่นล่าสุด)
                    val am = getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
                    am.dispatchMediaKeyEvent(android.view.KeyEvent(android.view.KeyEvent.ACTION_DOWN, code))
                    am.dispatchMediaKeyEvent(android.view.KeyEvent(android.view.KeyEvent.ACTION_UP, code))
                    result.success("sys")
                }
                // Didi Launcher: ชื่อเพลงที่กำลังเล่น (ต้องเปิดสิทธิ์เข้าถึงการแจ้งเตือนให้ MediaListener)
                "nowPlaying" -> {
                    val cn = android.content.ComponentName(this, MediaListener::class.java)
                    val on = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")?.contains(cn.flattenToString()) == true
                    if (!on) { result.success(mapOf("ok" to false)); return@setMethodCallHandler }
                    try {
                        val msm = getSystemService(Context.MEDIA_SESSION_SERVICE) as android.media.session.MediaSessionManager
                        val list = msm.getActiveSessions(cn)
                        val c = list.firstOrNull { it.playbackState?.state == android.media.session.PlaybackState.STATE_PLAYING } ?: list.firstOrNull()
                        if (c == null) { result.success(mapOf("ok" to true)); return@setMethodCallHandler }
                        val md = c.metadata
                        result.success(mapOf(
                            "ok" to true,
                            "title" to (md?.getString(android.media.MediaMetadata.METADATA_KEY_TITLE) ?: ""),
                            "artist" to (md?.getString(android.media.MediaMetadata.METADATA_KEY_ARTIST) ?: md?.getString(android.media.MediaMetadata.METADATA_KEY_ALBUM_ARTIST) ?: ""),
                            "pkg" to c.packageName,
                            "playing" to (c.playbackState?.state == android.media.session.PlaybackState.STATE_PLAYING)
                        ))
                    } catch (e: Exception) {
                        result.success(mapOf("ok" to false))
                    }
                }
                // รายการแอปของเครื่อง (ปลด "การตั้งค่าที่จำกัด": จุด ⋮ ไม่ขึ้นถ้าเปิดหน้าข้อมูลแอปตรง ๆ จากในแอป → ให้เข้าผ่านรายการ)
                "appList" -> {
                    var ok = false
                    for (a in listOf("android.settings.MANAGE_ALL_APPLICATIONS_SETTINGS", "android.settings.APPLICATION_SETTINGS", "android.settings.SETTINGS")) {
                        try { startActivity(Intent(a).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); ok = true; break } catch (e: Exception) {}
                    }
                    result.success(ok)
                }
                "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                "mediaAccess" -> {
                    try {
                        startActivity(Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    } catch (e: Exception) { result.success(false) }
                }
                // หน้าหลักตอนนี้คือแอปไหน (ไม่มีค่าเริ่มต้น = ระบบจะถามทุกครั้งที่กด Home / บิดกุญแจ)
                "homeState" -> {
                    var holder = ""
                    try {
                        val ri = packageManager.resolveActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), PackageManager.MATCH_DEFAULT_ONLY)
                        holder = ri?.activityInfo?.packageName ?: ""
                    } catch (e: Exception) {}
                    var role = false
                    if (Build.VERSION.SDK_INT >= 29) try {
                        val rm = getSystemService(android.app.role.RoleManager::class.java)
                        role = rm.isRoleAvailable(android.app.role.RoleManager.ROLE_HOME) && rm.isRoleHeld(android.app.role.RoleManager.ROLE_HOME)
                    } catch (e: Exception) {}
                    result.success(mapOf("default" to (holder == packageName || role), "holder" to holder, "role" to role, "sdk" to Build.VERSION.SDK_INT))
                }
                // ขอเป็นหน้าหลักถาวร: Android 10+ = กล่องยืนยันของระบบ (จำถาวร) · เก่ากว่า = หน้าตั้งค่าแอปหน้าหลัก
                "requestHome" -> {
                    var ok = false
                    if (Build.VERSION.SDK_INT >= 29) try {
                        val rm = getSystemService(android.app.role.RoleManager::class.java)
                        if (rm.isRoleAvailable(android.app.role.RoleManager.ROLE_HOME) && !rm.isRoleHeld(android.app.role.RoleManager.ROLE_HOME)) {
                            startActivityForResult(rm.createRequestRoleIntent(android.app.role.RoleManager.ROLE_HOME), 4242); ok = true
                        }
                    } catch (e: Exception) {}
                    if (!ok) try { startActivity(Intent(Settings.ACTION_HOME_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); ok = true } catch (e: Exception) {}
                    result.success(ok)
                }
                "homeSettings" -> {
                    val i = Intent(Settings.ACTION_HOME_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    try { startActivity(i); result.success(true) } catch (e: Exception) {
                        try { startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); result.success(true) } catch (e2: Exception) { result.success(false) }
                    }
                }
                "c3Start" -> {
                    if (linksOff) { result.success(false); return@setMethodCallHandler }
                    if (c3 == null) c3 = C3Ble(this, { b -> c3Sink?.success(b) }, { st -> c3Sink?.success(st) })
                    c3?.pairAddr = call.argument<String>("addr")?.takeIf { it.isNotEmpty() }
                    c3?.start()
                    result.success(true)
                }
                "c3Reject" -> { c3?.reject(); result.success(true) }
                "wifiLock" -> {   // C3 ทาง WiFi: ให้รับ UDP broadcast ได้ (บางเครื่องกรองทิ้งถ้าไม่ล็อก)
                    try {
                        val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as android.net.wifi.WifiManager
                        if (call.argument<Boolean>("on") == true) {
                            if (mcLock == null) mcLock = wm.createMulticastLock("didissnap-c3").apply { setReferenceCounted(false) }
                            mcLock?.acquire()
                        } else mcLock?.release()
                    } catch (e: Exception) {}
                    result.success(true)
                }
                "c3SetPair" -> { c3?.setPair(call.argument<String>("addr")?.takeIf { it.isNotEmpty() }); result.success(true) }
                "c3Stop" -> {
                    c3?.stop()
                    result.success(true)
                }
                "c3Write" -> result.success(c3?.write(call.argument<ByteArray>("b") ?: ByteArray(0)) ?: false)
                "usbStart" -> {
                    if (linksOff) { result.success(false); return@setMethodCallHandler }
                    if (usbSer == null) usbSer = UsbSerial(this, { b -> usbSink?.success(b) }, { st ->
                        if (st.startsWith("usb สายหลุด")) BleAutoStart.log(this, st)   // ดูคู่กับเวลาที่จอดับ / แอปเริ่มใหม่ได้ในหน้าเดียว
                        usbSink?.success(st)
                    })
                    usbSer?.start()
                    result.success(true)
                }
                "usbStop" -> { usbSer?.stop(); result.success(true) }
                "usbWrite" -> {
                    val u = usbSer
                    val b = call.argument<ByteArray>("b") ?: ByteArray(0)
                    if (u == null) result.success(false)
                    else Thread { val ok = u.write(b); runOnUiThread { result.success(ok) } }.start()
                }
                "usbErrs" -> result.success(usbSer?.readErrs ?: 0)
                "usbCurrent" -> result.success(usbSer?.current ?: "")
                // อัปโหลดเฟิร์มแวร์จอ CYD ผ่านสาย USB
                "flashList" -> result.success(flashPort().list())
                "flashAsk" -> { flashPort().ask(call.argument<String>("id") ?: ""); result.success(true) }
                "flashOpen", "flashWrite", "flashLines", "flashBaud", "flashClose" -> {
                    val p = flashPort()
                    flashExec.execute {
                        val r: Any = try {
                            when (call.method) {
                                "flashOpen" -> p.open(call.argument<String>("id") ?: "")
                                "flashWrite" -> p.write(call.argument<ByteArray>("b") ?: ByteArray(0))
                                "flashLines" -> p.lines(call.argument<Boolean>("dtr") == true, call.argument<Boolean>("rts") == true)
                                "flashBaud" -> p.baud(call.argument<Int>("v") ?: 115200)
                                else -> { p.close(); true }
                            }
                        } catch (e: Exception) { if (call.method == "flashOpen") "${e.message}" else false }
                        runOnUiThread { result.success(r) }
                    }
                }
                "ttsSpeak" -> {
                    speaker.speak(call.argument<String>("text") ?: "",
                        ((call.argument<Int>("rate") ?: 100) / 100f).coerceIn(0.5f, 2f),
                        ((call.argument<Int>("vol") ?: 90) / 100f).coerceIn(0f, 1f),
                        ((call.argument<Int>("pitch") ?: 100) / 100f).coerceIn(0.5f, 2f))
                    result.success(true)
                }
                "ttsStop" -> { speaker.stop(); result.success(true) }
                "ttsStatus" -> result.success(speaker.check())
                "ttsSettings" -> result.success(speaker.openSettings())
                "c3WriteWait" -> {   // เขียนแล้วรอ C3 ตอบรับ (ใช้ส่งไฟล์เฟิร์มแวร์)
                    val c = c3
                    if (c == null) result.success(false)
                    else c.write(call.argument<ByteArray>("b") ?: ByteArray(0)) { ok -> runOnUiThread { result.success(ok) } }
                }
                "c3Mtu" -> result.success(c3?.mtuNow ?: 0)
                "screenSend" -> {   // ส่งรูป/GIF เข้าจอ 7B ทาง BLE (ต่อจอตรง ครั้งเดียว) → "ok" หรือข้อความผิดพลาด
                    val sf = screenFile ?: ScreenFile(this) { p -> mainHandler.post { chan?.invokeMethod("screenProgress", p) } }.also { screenFile = it }
                    sf.send(call.argument<String>("name") ?: "", call.argument<ByteArray>("b") ?: ByteArray(0)) { err ->
                        runOnUiThread { result.success(err ?: "ok") }
                    }
                }
                "mapSplit" -> mapSplit(call.argument<Boolean>("exit") == true, result)
                // Didi Launcher: หน้าปัดย่อสำหรับแบ่งจอ
                "miniPut" -> {
                    MiniBus.put(call.arguments as? String ?: "")
                    result.success(null)
                }
                "openMini" -> {
                    try {
                        startActivity(Intent(this, MiniDashActivity::class.java).addFlags(
                            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT))
                        // ตัวช่วยแบ่งจอเปิดอยู่: สั่งแบ่งจอให้เลย (อีกฝั่งเลือกแอปจากรายการล่าสุด)
                        if (SplitService.inst != null) {
                            mainHandler.postDelayed({ SplitService.toggle() }, 700)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "inSplit" -> result.success(inMulti())
                "splitHelperOn" -> result.success(SplitService.inst != null)
                "openAccessibility" -> {
                    try { startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (e: Exception) {}
                    result.success(true)
                }
                "deviceInfo" -> result.success(
                    "${Build.MANUFACTURER} ${Build.MODEL} · Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT}) · ${resources.displayMetrics.widthPixels}x${resources.displayMetrics.heightPixels}"
                )
                "installApk" -> {
                    // เปิดหน้าติดตั้ง APK ที่แอปโหลดมาเอง (Android 8+ ต้องอนุญาต "ติดตั้งแอปที่ไม่รู้จัก")
                    try {
                        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                            result.success(false)
                        } else {
                            val f = java.io.File(call.argument<String>("path") ?: "")
                            val uri = androidx.core.content.FileProvider.getUriForFile(this, "$packageName.files", f)
                            AutoStart.hold(180000)   // 3 นาที: ห้ามเด้งเข้าแอปเอง (BLE / ACC) ทับหน้าติดตั้ง
                            startActivity(Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                            })
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                // Bluetooth ของแอนดรอยด์ (ไม่ใช่โมดูลโทรศัพท์ของจอ): มีไหม / เปิดอยู่ไหม / มี BLE ไหม
                "btSysInfo" -> {
                    val pm = packageManager
                    val ad = try { (getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter } catch (e: Exception) { null }
                    val on = try { ad?.isEnabled == true } catch (e: Exception) { false }
                    result.success(mapOf(
                        "feature" to pm.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH),
                        "le" to pm.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE),
                        "adapter" to (ad != null),
                        "on" to on,
                        "sdk" to Build.VERSION.SDK_INT,
                    ))
                }
                // เรียกหน้าต่าง "เปิด Bluetooth" ของระบบ → ไม่ได้ = หน้าตั้งค่า Bluetooth → ไม่ได้ = ตั้งค่าเครื่อง
                "btSysEnable" -> {
                    var how = "none"
                    val needPerm = Build.VERSION.SDK_INT >= 31 &&
                        checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
                    if (needPerm) {
                        try {
                            requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN), 7301)
                            how = "perm"
                        } catch (e: Exception) {}
                    }
                    val ad = try { (getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter } catch (e: Exception) { null }
                    if (how == "none" && ad != null) {
                        try {
                            startActivity(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE))
                            how = "request"
                        } catch (e: Exception) {}
                    }
                    if (how == "none") {
                        try {
                            startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            how = "settings"
                        } catch (e: Exception) {}
                    }
                    if (how == "none") {
                        try {
                            startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            how = "all"
                        } catch (e: Exception) {}
                    }
                    result.success(how)
                }
                "openUrl" -> {
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url") ?: "")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "gpsPermission" -> {
                    if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
                        result.success(true)
                    } else {
                        requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION), REQ_GPS)
                        result.success(false)
                    }
                }
                "pickFile" -> {
                    pendingFile?.success(null)
                    pendingFile = result
                    try {
                        openPicker(REQ_FILE, call.argument<String>("mime") ?: "*/*", call.argument<Boolean>("multi") == true)
                    } catch (e: Exception) {
                        pendingFile = null
                        result.success(null)
                    }
                }
                "tone" -> {
                    // เสียงเตือน: ToneGenerator ออกลำโพงเพลง (ลำโพงรถ) ไม่มีดีเลย์
                    val kind = call.argument<Int>("kind") ?: 0
                    val ms = call.argument<Int>("ms") ?: 200
                    val vol = (call.argument<Int>("vol") ?: 80).coerceIn(0, 100)
                    audioIo.execute {
                        try {
                            val tg = android.media.ToneGenerator(android.media.AudioManager.STREAM_MUSIC, vol)
                            val t = when (kind) {
                                1 -> android.media.ToneGenerator.TONE_CDMA_HIGH_L        // เตือนแรง (น้ำร้อน)
                                2 -> android.media.ToneGenerator.TONE_PROP_BEEP2         // shift
                                3 -> android.media.ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD
                                else -> android.media.ToneGenerator.TONE_PROP_BEEP
                            }
                            tg.startTone(t, ms)
                            Thread.sleep((ms + 80).toLong())
                            tg.release()
                        } catch (e: Exception) {
                        }
                    }
                    result.success(true)
                }
                "alertSound" -> {
                    playAlert(call.argument<Int>("id") ?: 0, (call.argument<Int>("vol") ?: 80).coerceIn(0, 100), call.argument<String>("text") ?: "")
                    result.success(true)
                }
                "brightness" -> {
                    // ความสว่างของหน้าจอแอป (0..1, ติดลบ = ตามระบบ)
                    val v = call.argument<Double>("v") ?: -1.0
                    val lp = window.attributes
                    lp.screenBrightness = if (v < 0) android.view.WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE else v.toFloat().coerceIn(0.01f, 1f)
                    window.attributes = lp
                    result.success(true)
                }
                "saveToDownloads" -> {
                    val src = call.argument<String>("path") ?: ""
                    val name = call.argument<String>("name") ?: java.io.File(src).name
                    val mime = call.argument<String>("mime") ?: "text/plain"
                    io.execute {
                        val ok = saveToDownloads(java.io.File(src), name, mime)
                        mainHandler.post { result.success(ok) }
                    }
                }
                "pickText" -> {
                    pendingText?.success(null)
                    pendingText = result
                    try {
                        openPicker(REQ_TEXT, "*/*")
                    } catch (e: Exception) {
                        pendingText = null
                        result.success(null)
                    }
                }
                "pickAudio" -> {
                    pendingAudio?.success(null)
                    pendingAudio = result
                    try {
                        openPicker(REQ_AUDIO, "audio/*")
                    } catch (e: Exception) {
                        pendingAudio = null
                        result.success(null)
                    }
                }
                "ensurePermission" -> ensurePermission(result)
                "bonded" -> result.success(bondedDevices())
                "scanBt" -> scanBt(result)
                "bondBt" -> bondBt(call.argument<String>("address") ?: "", call.argument<String>("pin") ?: "1234", result)
                "connect" -> {
                    val address = call.argument<String>("address")
                    if (address.isNullOrEmpty()) {
                        result.error("ARG", "missing address", null)
                    } else {
                        io.execute {
                            val err = connect(address)
                            val gen = generation
                            mainHandler.post {
                                if (err == null) result.success(gen)
                                else result.error("CONNECT", err, null)
                            }
                        }
                    }
                }
                "write" -> {
                    val data = call.argument<String>("data") ?: ""
                    io.execute {
                        try {
                            val o = out ?: throw IllegalStateException("not connected")
                            o.write(data.toByteArray(Charsets.ISO_8859_1))
                            o.flush()
                            mainHandler.post { result.success(true) }
                        } catch (e: Exception) {
                            mainHandler.post { result.error("WRITE", e.message ?: e.toString(), null) }
                        }
                    }
                }
                "disconnect" -> {
                    closeSocket()
                    result.success(true)
                }
                "bindWifi" -> result.success(bindWifi(call.argument<Boolean>("on") ?: true))
                "canOverlay" -> result.success(AutoStart.canLaunchFromBackground(this))
                "requestOverlay" -> {
                    if (Build.VERSION.SDK_INT >= 23) {
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                    Uri.parse("package:$packageName")
                                )
                            )
                        } catch (e: Exception) {
                        }
                    }
                    result.success(true)
                }
                "batterySettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                    } catch (e: Exception) {
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.parse("package:$packageName")
                                )
                            )
                        } catch (e2: Exception) {
                        }
                    }
                    result.success(true)
                }
                "requestNotif" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIF)
                    }
                    result.success(true)
                }
                "bleAutoPerm" -> {
                    // ขอสิทธิ์สแกน BLE เบื้องหลัง (Android 10-11: ต้องขอตำแหน่งปกติก่อน แล้วค่อยขอ "ตลอดเวลา")
                    val miss = BleAutoStart.missing(this)
                    if (miss.isNotEmpty()) requestPermissions(miss.toTypedArray(), REQ_BLEAUTO)
                    result.success(miss.isEmpty())
                }
                "bleAutoStatus" -> {
                    result.success(mapOf(
                        "supported" to BleAutoStart.supported(this),
                        "missing" to BleAutoStart.missing(this).joinToString(",") { it.substringAfterLast('.') },
                        "armed" to BleAutoStart.armed,
                        "err" to BleAutoStart.lastErr,
                        "seen" to BleAutoStart.lastSeenAgoS(this),
                        "run" to BleAutoStart.runFlag(this),
                        "svc" to BleAutoStart.svcAlive,
                        "fgOn" to BleAutoStart.fgOn,
                        "fgErr" to BleAutoStart.fgErr,
                        "fgHits" to BleAutoStart.fgHits,
                        "log" to BleAutoStart.logText(this),
                        "why" to BleAutoStart.why(this).first,
                        "whyAgo" to BleAutoStart.why(this).second,
                        "btOn" to ((adapter()?.isEnabled) == true)
                    ))
                }
                "syncAutoStart" -> {
                    AutoStart.syncService(this)
                    applyLockScreen()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // สาย USB: ข้อมูลดิบ (ByteArray) + สถานะ (String)
        EventChannel(messenger, "didissnap/usb").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { usbSink = events }
            override fun onCancel(arguments: Any?) { usbSink = null }
        })

        EventChannel(messenger, "didissnap/usbflash").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { flashSink = events }
            override fun onCancel(arguments: Any?) { flashSink = null }
        })

        // C3 (BLE): แพ็กเก็ต (ByteArray) + สถานะ (String)
        EventChannel(messenger, "didissnap/c3").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { c3Sink = events }
            override fun onCancel(arguments: Any?) { c3Sink = null }
        })

        // GPS: ความเร็ว (m/s) + ความแม่นยำ ส่งให้ Flutter ทุก ~1 วินาที
        EventChannel(messenger, "didissnap/gps").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                gpsSink = events
                startGps()
            }

            override fun onCancel(arguments: Any?) {
                stopGps()
                gpsSink = null
            }
        })

        // GPS เร็ว (จับเวลาสนาม): lat/lon/ทิศ/ความเร็ว ถี่ที่สุดที่เครื่องให้ได้
        EventChannel(messenger, "didissnap/gpsfast").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                gpsFastSink = events
                startGpsFast()
            }

            override fun onCancel(arguments: Any?) {
                stopGpsFast()
                gpsFastSink = null
            }
        })

        EventChannel(messenger, "didissnap/bt/stream").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                sink = events
            }

            override fun onCancel(arguments: Any?) {
                sink = null
            }
        })
    }

    private var chan: MethodChannel? = null
    private var screenFile: ScreenFile? = null
    private var pendingAudio: MethodChannel.Result? = null
    private var pendingText: MethodChannel.Result? = null
    private var pendingFile: MethodChannel.Result? = null
    private var c3: C3Ble? = null
    private var mcLock: android.net.wifi.WifiManager.MulticastLock? = null
    private var c3Sink: EventChannel.EventSink? = null
    // สาย USB → Superlink (CDC / CP210x / CH340)
    private var usbSer: UsbSerial? = null
    /** หน้านี้เลิกใช้แล้ว (มีหน้าใหม่แทน / กำลังปิด) → ห้ามต่อ Superlink อีก */
    @Volatile private var linksOff = false

    /** ปล่อยสาย USB / BLE ของหน้านี้ — ไม่ปล่อย = เธรดเก่าวิ่งต่อหลังหน้าถูกสร้างใหม่ แล้วแย่งกับหน้าใหม่ */
    private fun releaseLinks() {
        if (linksOff) return
        linksOff = true
        usbSink = null; c3Sink = null; flashSink = null
        try { usbSer?.stop() } catch (_: Exception) {}
        try { c3?.stop() } catch (_: Exception) {}
        try { flashP?.close() } catch (_: Exception) {}
        BleAutoStart.log(this, "ปล่อยสาย USB / BLE ของหน้าเก่า")
    }
    private var flashSink: EventChannel.EventSink? = null
    private var flashP: UsbFlashPort? = null
    private val flashExec by lazy { Executors.newSingleThreadExecutor() }
    private fun flashPort(): UsbFlashPort =
        flashP ?: UsbFlashPort(this, { b -> flashSink?.success(b) }, { flashSink?.success("gone") }).also { flashP = it }
    // ผู้ช่วยเตือน: เสียงอ่านภาษาไทย
    private val speaker by lazy { Speaker(this) }
    private var usbSink: EventChannel.EventSink? = null

    // ---------------- เสียงเตือน ----------------
    private var player: android.media.MediaPlayer? = null

    /** เล่นเสียงจาก assets ของ Flutter (ก๊อปไว้ใน cache ครั้งแรก) */
    private fun assetFile(name: String): java.io.File? = try {
        val f = java.io.File(cacheDir, name.substringAfterLast('/'))
        if (!f.exists()) {
            val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(name)
            assets.open(key).use { inp -> f.outputStream().use { inp.copyTo(it) } }
        }
        f
    } catch (e: Exception) { null }

    /**
     * id: 0 บี๊บสั้น, 1 บี๊บคู่, 2 ไซเรนแหลม, 3 เตือนภัยยาว, 4 ติ๊ดเร็ว, 5 เสียงผิดพลาด, 6 ติ๊ง-ต่อง,
     *     7 ระฆัง, 8 ไซเรนรถแข่ง, 9 8-bit alarm, 11 ปิด
     */
    private fun playAlert(id: Int, vol: Int, text: String) {
        when (id) {
            in 0..6 -> audioIo.execute {
                try {
                    val tg = android.media.ToneGenerator(android.media.AudioManager.STREAM_MUSIC, vol)
                    fun tone(t: Int, ms: Int, gap: Int = 60) { tg.startTone(t, ms); Thread.sleep((ms + gap).toLong()) }
                    when (id) {
                        0 -> tone(android.media.ToneGenerator.TONE_PROP_BEEP, 180)
                        1 -> tone(android.media.ToneGenerator.TONE_PROP_BEEP2, 300)
                        2 -> tone(android.media.ToneGenerator.TONE_CDMA_HIGH_L, 700)
                        3 -> tone(android.media.ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 900)
                        4 -> repeat(5) { tone(android.media.ToneGenerator.TONE_CDMA_PIP, 70, 50) }
                        5 -> tone(android.media.ToneGenerator.TONE_SUP_ERROR, 700)
                        6 -> tone(android.media.ToneGenerator.TONE_CDMA_CONFIRM, 500)
                    }
                    tg.release()
                } catch (e: Exception) {
                }
            }
            7, 8, 9 -> {
                val f = assetFile(when (id) { 7 -> "assets/alert_bell.m4a"; 8 -> "assets/alert_siren.m4a"; else -> "assets/alert_8bit.m4a" }) ?: return
                try {
                    player?.release()
                    val mp = android.media.MediaPlayer()
                    mp.setAudioStreamType(android.media.AudioManager.STREAM_MUSIC)
                    mp.setDataSource(f.absolutePath)
                    mp.setVolume(vol / 100f, vol / 100f)
                    mp.setOnCompletionListener { it.release(); if (player === it) player = null }
                    mp.prepare()
                    mp.start()
                    player = mp
                } catch (e: Exception) {
                }
            }
        }
    }
    private var gpsSink: EventChannel.EventSink? = null
    private var gpsListener: android.location.LocationListener? = null

    /**
     * Android 9 (จอรถ): onProviderEnabled/Disabled/onStatusChanged ยังไม่มีค่าเริ่มต้น
     * ถ้าเขียนแบบ lambda สั้น ๆ พอ GPS ปิด/เปิด (เช่น ตอนสตาร์ทรถ) ระบบเรียกเมธอดที่ไม่มี → แอปพังทันที (AbstractMethodError)
     * → เขียนครบทุกเมธอด
     */
    private fun locListener(cb: (android.location.Location) -> Unit) = object : android.location.LocationListener {
        override fun onLocationChanged(location: android.location.Location) { cb(location) }
        override fun onProviderEnabled(provider: String) {}
        override fun onProviderDisabled(provider: String) {}
        @Deprecated("Android 9 ยังเรียกเมธอดนี้")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
    }

    @SuppressLint("MissingPermission")
    private fun startGps() {
        if (gpsListener != null) return
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            gpsSink?.success(mapOf("err" to "perm"))
            return
        }
        val lm = getSystemService(Context.LOCATION_SERVICE) as android.location.LocationManager
        val l = locListener { loc ->
            val acc = if (Build.VERSION.SDK_INT >= 26 && loc.hasSpeedAccuracy()) loc.speedAccuracyMetersPerSecond.toDouble() else -1.0
            gpsSink?.success(mapOf(
                "spd" to (if (loc.hasSpeed()) loc.speed.toDouble() else -1.0),
                "sacc" to acc,
                "hacc" to (if (loc.hasAccuracy()) loc.accuracy.toDouble() else -1.0),
                "t" to loc.time
            ))
        }
        try {
            lm.requestLocationUpdates(android.location.LocationManager.GPS_PROVIDER, 0L, 0f, l, Looper.getMainLooper())   // ถี่สุดที่ GPS ให้ได้ (โหมดความเร็ว GPS)
            gpsListener = l
        } catch (e: Exception) {
            gpsSink?.success(mapOf("err" to (e.message ?: "gps")))
        }
    }

    private var gpsFastSink: EventChannel.EventSink? = null
    private var gpsFastListener: android.location.LocationListener? = null

    @SuppressLint("MissingPermission")
    private fun startGpsFast() {
        if (gpsFastListener != null) return
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            gpsFastSink?.success(mapOf("err" to "perm"))
            return
        }
        val lm = getSystemService(Context.LOCATION_SERVICE) as android.location.LocationManager
        val l = locListener { loc ->
            gpsFastSink?.success(mapOf(
                "lat" to loc.latitude,
                "lon" to loc.longitude,
                "spd" to (if (loc.hasSpeed()) loc.speed.toDouble() else -1.0),
                "brg" to (if (loc.hasBearing()) loc.bearing.toDouble() else -1.0),
                "alt" to (if (loc.hasAltitude()) loc.altitude else 0.0),
                "hacc" to (if (loc.hasAccuracy()) loc.accuracy.toDouble() else -1.0),
                "t" to loc.time
            ))
        }
        try {
            lm.requestLocationUpdates(android.location.LocationManager.GPS_PROVIDER, 0L, 0f, l, Looper.getMainLooper())
            gpsFastListener = l
        } catch (e: Exception) {
            gpsFastSink?.success(mapOf("err" to (e.message ?: "gps")))
        }
    }

    private fun stopGpsFast() {
        val l = gpsFastListener ?: return
        gpsFastListener = null
        try {
            (getSystemService(Context.LOCATION_SERVICE) as android.location.LocationManager).removeUpdates(l)
        } catch (e: Exception) {
        }
    }

    private fun stopGps() {
        val l = gpsListener ?: return
        gpsListener = null
        try {
            (getSystemService(Context.LOCATION_SERVICE) as android.location.LocationManager).removeUpdates(l)
        } catch (e: Exception) {
        }
    }

    /** ก๊อปไฟล์ไปไว้ในโฟลเดอร์ Download ของเครื่อง (เปิดด้วยแอปไฟล์ได้) */
    private val dlFolder: String get() = if (packageName.endsWith(".livelogt")) "Didislivelog_T" else if (packageName.endsWith(".livelog")) "Didislivelog" else if (packageName.endsWith(".launcher")) "DidiLauncher" else "Didissnap"
    private fun saveToDownloads(src: java.io.File, name: String, mime: String): Boolean = try {
        if (Build.VERSION.SDK_INT >= 29) {
            val v = android.content.ContentValues().apply {
                put(android.provider.MediaStore.Downloads.DISPLAY_NAME, name)
                put(android.provider.MediaStore.Downloads.MIME_TYPE, mime)
                put(android.provider.MediaStore.Downloads.RELATIVE_PATH, android.os.Environment.DIRECTORY_DOWNLOADS + "/" + dlFolder)
            }
            val uri = contentResolver.insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI, v)!!
            contentResolver.openOutputStream(uri)!!.use { out -> src.inputStream().use { it.copyTo(out) } }
            true
        } else {
            @Suppress("DEPRECATION")
            val dir = java.io.File(android.os.Environment.getExternalStoragePublicDirectory(android.os.Environment.DIRECTORY_DOWNLOADS), dlFolder)
            dir.mkdirs()
            src.copyTo(java.io.File(dir, name), overwrite = true)
            true
        }
    } catch (e: Exception) {
        false
    }

    /** เลือกไฟล์เสียงเอง: ก๊อปไว้ในโฟลเดอร์แอป (ไฟล์ต้นฉบับย้าย/ลบได้) */
    @Deprecated("Deprecated in Java")
    /** เปิดตัวเลือกไฟล์ผ่าน PickerActivity (ดูเหตุผลในไฟล์นั้น) */
    private var pendingImg: MethodChannel.Result? = null

    private fun openPicker(req: Int, mime: String, multi: Boolean = false) {
        pickHost = java.lang.ref.WeakReference(this)
        startActivity(Intent(this, PickerActivity::class.java).putExtra("req", req).putExtra("mime", mime).putExtra("multi", multi))
    }

    /** ผลจาก PickerActivity: path ไฟล์ที่ก๊อปไว้ใน cache (null = ยกเลิก) */
    private fun onPicked(req: Int, path: String?, type: String?) {
        when (req) {
            REQ_FILE -> { val r = pendingFile; pendingFile = null; r?.success(path) }
            REQ_TEXT -> {
                val r = pendingText; pendingText = null
                if (r == null) return
                io.execute {
                    val txt = try { path?.let { java.io.File(it).readText(Charsets.UTF_8) } } catch (e: Exception) { null }
                    mainHandler.post { r.success(txt) }
                }
            }
            REQ_AUDIO -> {
                val r = pendingAudio; pendingAudio = null
                if (r == null) return
                io.execute {
                    val out = try {
                        if (path == null) null else {
                            val name = type?.substringAfter('/')?.take(5) ?: "mp3"
                            val f = java.io.File(filesDir, "key_sound.$name")
                            java.io.File(path).copyTo(f, overwrite = true)
                            f.absolutePath
                        }
                    } catch (e: Exception) { null }
                    mainHandler.post { r.success(out) }
                }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_FILE) {
            val r = pendingFile ?: return
            pendingFile = null
            val u = data?.data
            if (resultCode != RESULT_OK || u == null) { r.success(null); return }
            io.execute {
                val p = try {
                    val f = java.io.File(cacheDir, "picked_${System.currentTimeMillis()}")
                    contentResolver.openInputStream(u)!!.use { inp -> f.outputStream().use { inp.copyTo(it) } }
                    f.absolutePath
                } catch (e: Exception) { null }
                mainHandler.post { r.success(p) }
            }
            return
        }
        if (requestCode == REQ_TEXT) {
            val r = pendingText ?: return
            pendingText = null
            val u = data?.data
            if (resultCode != RESULT_OK || u == null) { r.success(null); return }
            io.execute {
                val txt = try { contentResolver.openInputStream(u)!!.use { it.readBytes().toString(Charsets.UTF_8) } } catch (e: Exception) { null }
                mainHandler.post { r.success(txt) }
            }
            return
        }
        if (requestCode != REQ_AUDIO) return
        val res = pendingAudio ?: return
        pendingAudio = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) { res.success(null); return }
        io.execute {
            val path = try {
                val name = contentResolver.getType(uri)?.substringAfter('/')?.take(5) ?: "mp3"
                val f = java.io.File(filesDir, "key_sound.$name")
                contentResolver.openInputStream(uri)!!.use { inp -> f.outputStream().use { inp.copyTo(it) } }
                f.absolutePath
            } catch (e: Exception) { null }
            mainHandler.post { res.success(path) }
        }
    }

    /** แอปเปิดอยู่แล้ว แล้วถูกเรียกขึ้นมาใหม่ตอนรถติด */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        BleAutoStart.log(this, "ถูกเรียกเปิดซ้ำ → ใช้หน้าเดิม (ไม่เริ่มใหม่)" + (if (inMulti()) " · อยู่ในแบ่งจอ" else ""))
        val reason = intent.getStringExtra("autoStartReason")
        reason?.let { chan?.invokeMethod("carWake", it) }
        // กดปุ่มโฮมของจอ (ระบบส่ง HOME มาที่แอปเรา) → ปิดหน้าเกจ/หน้าที่เปิดซ้อนอยู่ กลับหน้าหลัก
        //  (เปิดเองอัตโนมัติตอนรถติด/เจอ Superlink ไม่นับ — ให้อยู่หน้าเดิม)
        //  ปุ่มโฮมจริงเข้ามาทาง HomeActivity (ตัวกลาง) ซึ่งส่งต่อมาพร้อม fromHomeKey — ไม่มี CATEGORY_HOME ติดมา
        val homeKey = intent.getBooleanExtra("fromHomeKey", false) || intent.hasCategory(Intent.CATEGORY_HOME)
        if (reason == null && homeKey) {
            BleAutoStart.log(this, "กดปุ่มโฮม → กลับหน้าหลัก")
            chan?.invokeMethod("homeKey", null)
        }
    }

    // ---------------- เปิดอัตโนมัติ / หน้าล็อก ----------------
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        CrashNote.onStart(this)
        if (renderMode == RenderMode.texture) BleAutoStart.log(this, "โหมดวาดภาพสำรอง (TextureView)")
        live++
        BleAutoStart.log(this, "เปิดแอป (${intent?.getStringExtra("autoStartReason") ?: "กดเปิดเอง / ระบบเปิด"})" + (if (BleAutoStart.svcAlive) "" else " · แอปเพิ่งเริ่มใหม่ทั้งหมด (โดนปิดไปก่อน)") + (if (inMulti()) " · อยู่ในแบ่งจอ" else "") + (if (live > 1) " · ⚠ ซ้อน $live หน้า" else ""))
        // ซ้อน 2 หน้า = มีแอป (Flutter) 2 ชุดในแรมพร้อมกัน → แรมเต็ม · ปิดหน้าเก่าทิ้ง ใช้หน้าใหม่หน้าเดียว
        val old = current?.get()
        if (old != null && old !== this && !old.isFinishing && !old.isDestroyed) {
            // จดว่าใครเปิดซ้ำ + เปิดแบบไหน (ไว้หาทางให้ใช้หน้าเดิมแทนการสร้างใหม่)
            val ref = try { referrer?.host ?: "" } catch (_: Exception) { "" }
            BleAutoStart.log(this, "ปิดหน้าเก่าที่ซ้อนอยู่ (คืนแรม) · ผู้เรียก=$ref · ${intent?.action ?: ""} ${intent?.categories?.joinToString(",") ?: ""} flags=0x${Integer.toHexString(intent?.flags ?: 0)} · task เก่า=${old.taskId} ใหม่=$taskId")
            old.releaseLinks()
            try { old.finish() } catch (_: Exception) {}
        }
        current = java.lang.ref.WeakReference(this)
        startWatchdog()
        resumeMusicAfterRestart()
        applyLockScreen()
        AutoStart.syncService(this)
    }

    // ---------------- แบ่งจอ: จดลง log ว่าเข้า/ออกตอนไหน (ปลดล็อกแนวจอแล้วแอปเริ่มใหม่บนจอวิทยุ → เลิกใช้)
    override fun onMultiWindowModeChanged(isInMultiWindowMode: Boolean, newConfig: android.content.res.Configuration) {
        super.onMultiWindowModeChanged(isInMultiWindowMode, newConfig)
        BleAutoStart.log(this, if (isInMultiWindowMode) "เข้าแบ่งจอ" else "ออกจากแบ่งจอ")
        chan?.invokeMethod("split", isInMultiWindowMode)   // แบ่งจอ = ไม่ซ่อนแถบ (กันจอวิทยุยกเลิกแบ่งจอ)
    }

    override fun onResume() {
        super.onResume()
        if (!AutoStart.inFront) BleAutoStart.log(this, "แอปขึ้นหน้าจอ")
        drawStall = 0L   // ค่าที่วัดไว้ตอนถูกบังใช้ไม่ได้ (ไม่มีเฟรมเป็นเรื่องปกติ)
        AutoStart.inFront = true
        applyLockScreen()
        MiniKeep.sync(this, !MiniKeep.miniVisible)   // กลับหน้าหลัก: ซ่อนจากรายการล่าสุดตามเดิม (ยกเว้นกำลังแบ่งจออยู่)
    }

    override fun onPause() {
        BleAutoStart.log(this, "แอปออกจากหน้าจอ")
        AutoStart.inFront = false
        super.onPause()
    }

    /** แสดงแอปทับหน้าล็อกได้เลย (ไม่ต้องปลดล็อก) ถ้าเปิดค่าตั้งไว้ */
    private fun applyLockScreen() {
        if (Build.VERSION.SDK_INT >= 27) {
            val on = AutoStart.prefBool(this, "showOnLock")
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        }
    }

    // ---------------- สิทธิ์ ----------------
    private fun hasConnectPermission(): Boolean {
        if (Build.VERSION.SDK_INT < 31) return true
        return checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) ==
            PackageManager.PERMISSION_GRANTED &&
            checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED
    }

    private fun ensurePermission(result: MethodChannel.Result) {
        if (hasConnectPermission()) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT >= 31) {
            pendingPermission?.success(false)
            pendingPermission = result
            requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN), REQ_BT)
        } else if (Build.VERSION.SDK_INT >= 23 &&
            checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            // Android 6-11 (จอรถส่วนใหญ่): สแกน Bluetooth BLE ต้องมีสิทธิ์ตำแหน่ง ไม่งั้นหา C3 ไม่เจอ (ไม่มี error บอก)
            pendingPermission?.success(true)
            pendingPermission = result
            pendingLenient = true
            requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION), REQ_BT)
        } else {
            result.success(true)
        }
    }
    private var pendingLenient = false

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_BLEAUTO) AutoStart.syncService(this)
        if (requestCode == REQ_IMG) {
            pendingImg?.success(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
            pendingImg = null
        }
        if (requestCode == REQ_BT) {
            val ok = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermission?.success(ok || pendingLenient)   // Bluetooth แบบเดิม (Vgate) ไม่ต้องใช้ตำแหน่ง
            pendingPermission = null
            pendingLenient = false
        }
    }

    // ---------------- Bluetooth ----------------
    private fun adapter(): BluetoothAdapter? =
        (getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

    // ค้นหาอุปกรณ์ Bluetooth ธรรมดาใกล้ ๆ (ยังไม่จับคู่ก็เห็น) ~12 วิ
    @SuppressLint("MissingPermission")
    private fun scanBt(result: MethodChannel.Result) {
        if (!hasConnectPermission()) { result.success(emptyList<Map<String, String>>()); return }
        val ad = adapter() ?: run { result.success(emptyList<Map<String, String>>()); return }
        val found = LinkedHashMap<String, Map<String, String>>()
        var done = false
        val rx = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, i: Intent?) {
                if (i?.action != BluetoothDevice.ACTION_FOUND) return
                val d: BluetoothDevice = (if (Build.VERSION.SDK_INT >= 33)
                    i.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                else @Suppress("DEPRECATION") i.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)) ?: return
                val name = try { d.name } catch (e: SecurityException) { null } ?: i.getStringExtra(BluetoothDevice.EXTRA_NAME)
                found[d.address] = mapOf("name" to (name ?: d.address), "address" to d.address,
                    "bonded" to (if (d.bondState == BluetoothDevice.BOND_BONDED) "1" else "0"))
            }
        }
        fun finish() {
            if (done) return
            done = true
            try { unregisterReceiver(rx) } catch (e: Exception) {}
            try { ad.cancelDiscovery() } catch (e: Exception) {}
            result.success(found.values.toList())
        }
        try {
            registerReceiver(rx, IntentFilter(BluetoothDevice.ACTION_FOUND))
            try { ad.cancelDiscovery() } catch (e: Exception) {}
            if (!ad.startDiscovery()) { finish(); return }
        } catch (e: Exception) { finish(); return }
        mainHandler.postDelayed({ finish() }, 12000)
    }

    // จับคู่จากในแอป: ใส่รหัส PIN ให้เอง (วิทยุจีนบางรุ่นจับคู่ได้แค่มือถือในหน้า Bluetooth ของมัน)
    @SuppressLint("MissingPermission")
    private fun bondBt(address: String, pin: String, result: MethodChannel.Result) {
        val ad = adapter()
        if (ad == null || !hasConnectPermission() || address.isEmpty()) { result.success("no bluetooth"); return }
        val dev = try { ad.getRemoteDevice(address) } catch (e: Exception) { result.success("bad address"); return }
        if (dev.bondState == BluetoothDevice.BOND_BONDED) { result.success("ok"); return }
        var done = false
        var started = false
        val rx = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, i: Intent?) {
                val d: BluetoothDevice? = if (Build.VERSION.SDK_INT >= 33)
                    i?.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                else @Suppress("DEPRECATION") i?.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                if (d?.address != address) return
                when (i?.action) {
                    BluetoothDevice.ACTION_PAIRING_REQUEST -> {
                        try { d.setPin(pin.toByteArray()) } catch (e: Exception) {}
                        try { abortBroadcast() } catch (e: Exception) {}
                    }
                    BluetoothDevice.ACTION_BOND_STATE_CHANGED -> {
                        val st = i.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, BluetoothDevice.BOND_NONE)
                        if (st == BluetoothDevice.BOND_BONDING) started = true
                        if (st == BluetoothDevice.BOND_BONDED) end("ok")
                        else if (st == BluetoothDevice.BOND_NONE && started) end("failed")
                    }
                }
            }
            fun end(r: String) {
                if (done) return
                done = true
                try { unregisterReceiver(this) } catch (e: Exception) {}
                result.success(r)
            }
        }
        val f = IntentFilter(BluetoothDevice.ACTION_PAIRING_REQUEST).apply {
            addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
            priority = IntentFilter.SYSTEM_HIGH_PRIORITY - 1
        }
        try {
            registerReceiver(rx, f)
            try { ad.cancelDiscovery() } catch (e: Exception) {}
            if (!dev.createBond()) rx.end("refused")
        } catch (e: Exception) { rx.end("error: ${e.message}") }
        mainHandler.postDelayed({ rx.end("timeout") }, 30000)
    }

    @SuppressLint("MissingPermission")
    private fun bondedDevices(): List<Map<String, String>> {
        if (!hasConnectPermission()) return emptyList()
        val ad = adapter() ?: return emptyList()
        return try {
            ad.bondedDevices?.map { d ->
                mapOf("name" to (d.name ?: d.address), "address" to d.address)
            } ?: emptyList()
        } catch (e: SecurityException) {
            emptyList()
        }
    }

    @SuppressLint("MissingPermission")
    private fun connect(address: String): String? {
        closeSocket()
        if (!hasConnectPermission()) return "ไม่ได้รับสิทธิ์ Bluetooth"
        val ad = adapter() ?: return "มือถือไม่มี Bluetooth"
        if (!ad.isEnabled) return "Bluetooth ปิดอยู่"
        val device = try {
            ad.getRemoteDevice(address)
        } catch (e: IllegalArgumentException) {
            return "MAC address ไม่ถูกต้อง"
        }
        try {
            ad.cancelDiscovery()
        } catch (e: Exception) {
            // ต้องใช้สิทธิ์ SCAN บน Android 12+ ไม่จำเป็น ข้ามได้
        }

        val bonded = try { device.bondState == BluetoothDevice.BOND_BONDED } catch (e: Exception) { false }
        val secure: () -> BluetoothSocket = { device.createRfcommSocketToServiceRecord(sppUuid) }
        val insecure: () -> BluetoothSocket = { device.createInsecureRfcommSocketToServiceRecord(sppUuid) }
        // ยังไม่จับคู่ → ลองแบบไม่ต้องจับคู่ก่อน (Superlink ยอมรับได้)
        val makers: List<() -> BluetoothSocket> = listOf(
            if (bonded) secure else insecure,
            if (bonded) insecure else secure,
            {
                device.javaClass
                    .getMethod("createRfcommSocket", Int::class.javaPrimitiveType)
                    .invoke(device, 1) as BluetoothSocket
            }
        )
        var lastError = "unknown"
        for (make in makers) {
            var s: BluetoothSocket? = null
            try {
                val created = make()
                s = created
                created.connect()
                generation += 1
                val gen = generation
                socket = created
                out = created.outputStream
                startReader(created, gen)
                return null
            } catch (e: Exception) {
                lastError = e.message ?: e.toString()
                try {
                    s?.close()
                } catch (e2: Exception) {
                }
            }
        }
        return "ต่อไม่ได้: $lastError"
    }

    private fun startReader(s: BluetoothSocket, gen: Int) {
        val input = s.inputStream
        val t = Thread {
            val buf = ByteArray(1024)
            try {
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    if (n == 0) continue
                    val text = String(buf, 0, n, Charsets.ISO_8859_1)
                    mainHandler.post {
                        sink?.success(mapOf("t" to "data", "d" to text, "g" to gen))
                    }
                }
            } catch (e: Exception) {
                // socket ถูกปิด
            }
            mainHandler.post { sink?.success(mapOf("t" to "closed", "g" to gen)) }
        }
        t.isDaemon = true
        t.start()
    }

    private fun closeSocket() {
        val s = socket
        socket = null
        out = null
        try {
            s?.close()
        } catch (e: Exception) {
        }
    }

    // ---------------- WiFi ----------------
    @Suppress("DEPRECATION")
    private fun bindWifi(on: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < 23) return false
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return false
        if (!on) {
            cm.bindProcessToNetwork(null)
            return true
        }
        for (n in cm.allNetworks) {
            val caps = cm.getNetworkCapabilities(n) ?: continue
            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                return cm.bindProcessToNetwork(n)
            }
        }
        return false
    }

    // ---- บันทึกเหตุการณ์หน้าจอ (ไว้ดูว่าแอปโดนปิด / แบ่งจอหลุดตอนไหน)
    override fun onStart() {
        super.onStart()
        BleAutoStart.pauseFor(this, true)    // แอปอยู่บนจอ: พักสแกนเด้งเข้าแอป ให้ช่องสแกน BLE กับการหา Superlink
    }

    override fun onStop() {
        BleAutoStart.log(this, "แอปถูกซ่อน (onStop)" + (if (inMulti()) " · แบ่งจอ" else ""))
        BleAutoStart.pauseFor(this, false)   // ออกจากจอ: กลับมาสแกนเด้งเข้าแอปตามค่าตั้ง
        super.onStop()
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        // 20 (UI_HIDDEN) = แค่แอปถูกซ่อน ไม่ใช่แรมหมด · แรมน้อยจริง = 15 (ตอนอยู่หน้าจอ) และ 40 ขึ้นไป (ตอนอยู่เบื้องหลัง)
        if (level == 15 || level >= 40) BleAutoStart.log(this, "ระบบเตือนแรมใกล้หมด (ระดับ $level)")
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (inMulti()) BleAutoStart.log(this, if (hasFocus) "แบ่งจอ: แตะฝั่งแอปนี้" else "แบ่งจอ: แตะอีกฝั่ง")
    }

    // ---------------- ตัวจับจอค้าง ----------------
    //  เธรดแยก เช็กทุก 2 วิ: ระบบแอป (Android) ยังตอบไหม · หน้าจอแอป (Flutter) ยังตอบไหม
    //  ค้างเกิน 6-8 วิ = จดลงบันทึกเหตุการณ์ (เก็บข้ามการเปิดแอปใหม่ ดูได้ในหน้า "เปิดอัตโนมัติ")
    @Volatile private var mainBeat = 0L
    @Volatile private var dartBeat = 0L
    @Volatile private var drawStall = 0L
    @Volatile private var curPage = "home" // ms ที่ส่วนวาดภาพไม่ออกเฟรม (Flutter ตอบมา)
    private var wd: Thread? = null

    private fun memNote(): String = try {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
        val mi = android.app.ActivityManager.MemoryInfo(); am.getMemoryInfo(mi)
        val d = android.os.Debug.MemoryInfo(); android.os.Debug.getMemoryInfo(d)
        "หน้า ${if (curPage.isEmpty()) "-" else curPage} · แรมว่าง ${mi.availMem / 1048576}MB · แอปใช้ ${d.totalPss / 1024}MB"
    } catch (_: Exception) { "" }

    /**
     * จอรถค้างตรงเวลาทุกครั้ง (~10 นาที 20 วิ หลังเปิดแอป) ไม่ว่าแรมเท่าไร → สงสัยของบางอย่างนับสะสมจนชนเพดาน
     * จดจำนวนไฟล์ที่เปิดค้าง (fd) / เธรด / ช่วงหน่วยความจำ (maps) + ชนิด fd ที่มากที่สุด ไว้ดูว่าอะไรโตจนชน
     */
    private fun procDiag(kinds: Boolean): String = try {
        val fds = java.io.File("/proc/self/fd").listFiles()
        val lim = try { java.io.File("/proc/self/limits").readLines().firstOrNull { it.startsWith("Max open files") }?.trim()?.split(Regex("\\s+"))?.getOrNull(3) ?: "?" } catch (_: Exception) { "?" }
        val thr = java.io.File("/proc/self/task").list()?.size ?: -1
        val maps = try { java.io.File("/proc/self/maps").bufferedReader().use { r -> r.lineSequence().count() } } catch (_: Exception) { -1 }
        var s = "fd ${fds?.size ?: -1}/$lim · เธรด $thr · maps $maps"
        if (kinds && fds != null) {
            val k = HashMap<String, Int>()
            for (f in fds) {
                val l = try { android.system.Os.readlink(f.path) } catch (_: Exception) { "?" }
                val key = when {
                    l.startsWith("socket:") -> "socket"
                    l.startsWith("pipe:") -> "pipe"
                    l.startsWith("anon_inode:") -> l.removePrefix("anon_inode:").trim('[', ']')
                    l.startsWith("/dev/") -> l.substringBefore(' ')
                    l.startsWith("/data/") || l.startsWith("/storage/") -> "file"
                    l.startsWith("/system/") || l.startsWith("/vendor/") || l.startsWith("/apex/") -> "sys"
                    else -> l.substringBefore(':').take(24)
                }
                k[key] = (k[key] ?: 0) + 1
            }
            s += " (" + k.entries.sortedByDescending { it.value }.take(6).joinToString(" ") { "${it.key}=${it.value}" } + ")"
        }
        s
    } catch (_: Exception) { "" }

    /** ตอนค้าง: เธรดหลัก / เธรดวาดภาพของ Flutter (1.ui 1.raster 1.io) รออะไรอยู่ (สถานะ + จุดที่รอในระบบ) */
    private fun taskDump(): String = try {
        val me = android.os.Process.myPid().toString()
        val out = ArrayList<String>()
        java.io.File("/proc/self/task").listFiles()?.forEach { t ->
            val comm = try { java.io.File(t, "comm").readText().trim() } catch (_: Exception) { "?" }
            val st = try { java.io.File(t, "stat").readText().substringAfterLast(") ").substringBefore(' ') } catch (_: Exception) { "?" }
            val wc = try { java.io.File(t, "wchan").readText().trim() } catch (_: Exception) { "" }
            if (t.name == me || comm.startsWith("1.") || st == "D" || st == "R" || comm.contains("RenderThread") || comm.contains("hwui"))
                out.add("$comm:$st${if (wc.isNotEmpty() && wc != "0") ":$wc" else ""}")
        }
        out.take(16).joinToString(" | ")
    } catch (_: Exception) { "" }

    /** เริ่มแอปใหม่ทั้งตัว (ปิด process แล้วให้ระบบเปิดหน้าแอปใหม่ใน ~1 วิ) · ไม่เกิน 1 ครั้งต่อ 2 นาที กันวนซ้ำ */
    private fun selfRestart(app: Context, stuckMs: Long) {
        val p = app.getSharedPreferences("didi_wd", Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        if (now - p.getLong("restartAt", 0L) < 120_000L) return
        p.edit().putLong("restartAt", now).commit()
        // เพลงที่เล่นอยู่ก่อนเริ่มใหม่ → เปิดแอปกลับมาแล้วสั่งเล่นต่อ (ผู้ใช้เจอเพลงหยุดหลังแอปเริ่มใหม่)
        val playing = try {
            val msm = app.getSystemService(Context.MEDIA_SESSION_SERVICE) as android.media.session.MediaSessionManager
            msm.getActiveSessions(android.content.ComponentName(app, MediaListener::class.java))
                .firstOrNull { it.playbackState?.state == android.media.session.PlaybackState.STATE_PLAYING }?.packageName ?: ""
        } catch (_: Exception) { "" }
        p.edit().putString("resumePkg", playing).putLong("resumeAt", now).commit()
        BleAutoStart.logNow(app, "⚠ ค้างนาน ${stuckMs / 1000} วิ · ${memNote()} · ${procDiag(true)} → เริ่มแอปใหม่อัตโนมัติ" + (if (playing.isNotEmpty()) " · เพลงเล่นอยู่ ($playing)" else " · ไม่มีเพลงเล่นอยู่"))
        CrashNote.clean(app, "เริ่มใหม่อัตโนมัติหลังค้าง")
        try {
            val i = Intent(app, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
                .putExtra("autoStartReason", "เริ่มใหม่อัตโนมัติหลังจอค้าง")
            val fl = android.app.PendingIntent.FLAG_CANCEL_CURRENT or (if (Build.VERSION.SDK_INT >= 23) android.app.PendingIntent.FLAG_IMMUTABLE else 0)
            val pi = android.app.PendingIntent.getActivity(app, 7311, i, fl)
            val am = app.getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager
            am.set(android.app.AlarmManager.RTC, now + 800L, pi)
        } catch (_: Exception) {}
        android.os.Process.killProcess(android.os.Process.myPid())
    }

    /** หลังเริ่มใหม่อัตโนมัติ: ถ้าก่อนค้างมีเพลงเล่นอยู่ แล้วตอนนี้หยุด → สั่งแอปนั้นเล่นต่อ (ลอง 3 วิ และ 7 วิ) */
    private fun resumeMusicAfterRestart() {
        val app = applicationContext
        val p = app.getSharedPreferences("didi_wd", Context.MODE_PRIVATE)
        val pkg = p.getString("resumePkg", "") ?: ""
        val at = p.getLong("resumeAt", 0L)
        if (at == 0L) return
        p.edit().remove("resumePkg").remove("resumeAt").apply()
        if (pkg.isEmpty() || System.currentTimeMillis() - at > 60_000L) return
        for ((i, delay) in listOf(3000L, 7000L).withIndex()) mainHandler.postDelayed({
            try {
                val msm = app.getSystemService(Context.MEDIA_SESSION_SERVICE) as android.media.session.MediaSessionManager
                val c = msm.getActiveSessions(android.content.ComponentName(app, MediaListener::class.java)).firstOrNull { it.packageName == pkg }
                val st = c?.playbackState?.state
                if (st == android.media.session.PlaybackState.STATE_PLAYING) {
                    if (i == 0) BleAutoStart.log(app, "เพลงยังเล่นอยู่หลังเริ่มใหม่ ($pkg)")
                    return@postDelayed
                }
                if (c != null) c.transportControls.play()
                else for (a in listOf(android.view.KeyEvent.ACTION_DOWN, android.view.KeyEvent.ACTION_UP))
                    app.sendBroadcast(Intent(Intent.ACTION_MEDIA_BUTTON).setPackage(pkg).putExtra(Intent.EXTRA_KEY_EVENT, android.view.KeyEvent(a, android.view.KeyEvent.KEYCODE_MEDIA_PLAY)))
                BleAutoStart.log(app, "เพลงหยุดหลังเริ่มใหม่ (สถานะ ${st ?: "ไม่มี session"}) → สั่งเล่นต่อ ($pkg)")
            } catch (e: Exception) { BleAutoStart.log(app, "สั่งเพลงเล่นต่อไม่ได้: ${e.javaClass.simpleName}") }
        }, delay)
    }

    private fun startWatchdog() {
        if (wd != null) return
        val app = applicationContext
        mainBeat = android.os.SystemClock.uptimeMillis(); dartBeat = mainBeat
        wd = Thread {
            var mainHung = false
            var dartHung = false
            var drawHung = false
            var hungAt = 0L
            var tick = 0
            var loopAt = android.os.SystemClock.elapsedRealtime()
            val pm = app.getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
            while (!Thread.currentThread().isInterrupted) {
                try { Thread.sleep(2000) } catch (_: InterruptedException) { break }
                // เครื่องหลับ / จอดับ (ดับรถจอดไว้): ไม่นับเป็นค้าง — เดิมจอดทิ้งไว้หลายชั่วโมงแล้วนับว่า "ค้าง 6501 วิ" แล้วรีสตาร์ทแอป
                val er = android.os.SystemClock.elapsedRealtime()
                val slept = er - loopAt > 10000
                loopAt = er
                if (slept || !pm.isInteractive) {
                    mainBeat = android.os.SystemClock.uptimeMillis(); dartBeat = mainBeat
                    drawStall = 0L
                    if (drawHung || dartHung || mainHung) BleAutoStart.log(app, "จอดับ/เครื่องหลับ → ไม่นับเป็นค้าง")
                    drawHung = false; dartHung = false; mainHung = false
                    continue
                }
                // จด "ยังอยู่" ทุก ~10 วิ (ถ้าแอปหายไปเอง รอบหน้าจะรู้ว่าหายตอนไหน หน้าไหน)
                if (++tick % 5 == 0) {
                    val fm = try {
                        val am = app.getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
                        val mi = android.app.ActivityManager.MemoryInfo(); am.getMemoryInfo(mi)
                        "แรมว่าง ${mi.availMem / 1048576}MB · ${if (AutoStart.inFront) "อยู่หน้าจอ" else "อยู่เบื้องหลัง"}"
                    } catch (_: Exception) { "" }
                    CrashNote.beat(app, curPage, fm)
                }
                mainHandler.post {
                    mainBeat = android.os.SystemClock.uptimeMillis()
                    try {
                        chan?.invokeMethod("wdPing", null, object : MethodChannel.Result {
                            override fun success(result: Any?) {
                                dartBeat = android.os.SystemClock.uptimeMillis()
                                drawStall = (result as? Number)?.toLong() ?: 0L
                            }
                            override fun error(code: String, msg: String?, details: Any?) { dartBeat = android.os.SystemClock.uptimeMillis() }
                            override fun notImplemented() { dartBeat = android.os.SystemClock.uptimeMillis() }
                        })
                    } catch (_: Exception) { dartBeat = android.os.SystemClock.uptimeMillis() }
                }
                val n = android.os.SystemClock.uptimeMillis()
                val m = n - mainBeat
                val d = n - dartBeat
                if (m > 6000 && !mainHung) {
                    mainHung = true; hungAt = n - m
                    val st = try { Looper.getMainLooper().thread.stackTrace.take(5).joinToString(" < ") { "${it.className.substringAfterLast('.')}.${it.methodName}" } } catch (_: Exception) { "" }
                    BleAutoStart.log(app, "⚠ ระบบแอปค้าง ${m / 1000} วิ · ${memNote()} · $st · ${procDiag(false)} · ${taskDump()}")
                } else if (m < 3000 && mainHung) {
                    mainHung = false
                    BleAutoStart.log(app, "ระบบแอปหายค้าง (ค้างไป ${(n - hungAt) / 1000} วิ)")
                }
                if (!mainHung && d > 8000 && !dartHung) {
                    dartHung = true; hungAt = n - d
                    BleAutoStart.log(app, "⚠ หน้าจอแอปค้าง (ไม่ตอบ ${d / 1000} วิ) · ${if (AutoStart.inFront) "อยู่หน้าจอ" else "อยู่เบื้องหลัง"} · ${memNote()} · ${procDiag(false)} · ${taskDump()}")
                } else if (d < 4000 && dartHung) {
                    dartHung = false
                    BleAutoStart.log(app, "หน้าจอแอปหายค้าง (ค้างไป ${(n - hungAt) / 1000} วิ)")
                }
                // โค้ดยังตอบ แต่วาดภาพไม่ออก (จอนิ่ง กดไม่ติด)
                val ds = drawStall
                if (!mainHung && !dartHung && AutoStart.inFront && ds > 6000 && !drawHung) {
                    drawHung = true
                    BleAutoStart.log(app, "⚠ จอไม่วาดภาพใหม่ ${ds / 1000} วิ (โค้ดยังทำงาน · ส่วนวาดภาพค้าง) · ${memNote()} · ${procDiag(false)} · ${taskDump()}")
                } else if (drawHung && ds < 3000) {
                    drawHung = false
                    BleAutoStart.log(app, "จอกลับมาวาดภาพแล้ว")
                }
                // ค้างนานเกิน 15 วิ (เดิมต้องปัดแอปทิ้งเองถึงจะกลับมา) → เริ่มแอปใหม่อัตโนมัติ · เฉพาะ Didi Launcher
                val stuck = when {
                    mainHung -> m
                    dartHung -> d
                    drawHung -> ds
                    else -> 0L
                }
                if (stuck > 10000 && AutoStart.inFront && app.packageName.endsWith(".launcher")) selfRestart(app, stuck)
            }
        }.apply { isDaemon = true; name = "didi-watchdog"; start() }
    }

    override fun onDestroy() {
        wd?.interrupt(); wd = null
        live--
        BleAutoStart.log(this, "แอปถูกปิด (onDestroy)" + (if (isFinishing) " · ปิดเอง" else " · ระบบปิด/สร้างใหม่"))
        if (live <= 0) CrashNote.clean(this, if (isFinishing) "ปิดเอง" else "ระบบปิด")
        closeSocket()
        releaseLinks()
        io.shutdownNow()
        super.onDestroy()
    }

    companion object {
        /** หน้าแอปล่าสุด (ไว้ปิดหน้าเก่าที่ซ้อน) */
        private var current: java.lang.ref.WeakReference<MainActivity>? = null
        private var pickHost: java.lang.ref.WeakReference<MainActivity>? = null
        /** PickerActivity ส่งผลกลับ (เรียกบน UI thread) */
        @JvmStatic fun deliverPick(req: Int, path: String?, type: String?) {
            pickHost?.get()?.onPicked(req, path, type)
        }
        /** จำนวนหน้าแอปที่เปิดอยู่ในโปรเซสนี้ (ควรเป็น 1 เสมอ) */
        @JvmStatic var live = 0
        private const val REQ_BT = 4711
        private const val REQ_NOTIF = 4712
        private const val REQ_AUDIO = 4713
        private const val REQ_TEXT = 4714
        private const val REQ_FILE = 4715
        private const val REQ_GPS = 4716
        private const val REQ_BLEAUTO = 4717
        private const val REQ_IMG = 4718
    }

    // ---------------- แผนที่แบ่งจอ
    private fun inMulti(): Boolean = Build.VERSION.SDK_INT >= 24 && isInMultiWindowMode

    private fun mapsIntent(): Intent? {
        val g = packageManager.getLaunchIntentForPackage("com.google.android.apps.maps")
        if (g != null) return g
        val v = Intent(Intent.ACTION_VIEW, Uri.parse("geo:0,0?q="))
        return if (v.resolveActivity(packageManager) != null) v else null
    }

    private fun launchAdjacent(i: Intent) {
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= 24) i.addFlags(Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT)
        startActivity(i)
    }

    /** เข้าแบ่งจอ (แอปนี้ + Google Maps) หรือออก (exit) */
    private fun mapSplit(exit: Boolean, result: MethodChannel.Result) {
        if (exit) {
            if (!inMulti()) { result.success("exit"); return }
            result.success(if (SplitService.toggle()) "exit" else "noexit")
            return
        }
        val maps = mapsIntent()
        if (maps == null) { result.success("nomaps"); return }
        try {
            when {
                inMulti() -> { launchAdjacent(maps); result.success("adjacent") }
                SplitService.inst != null -> {
                    // ให้ระบบแบ่งจอก่อน (แอปนี้อยู่ฝั่งหลัก) แล้วเปิดแผนที่ในอีกฝั่ง
                    SplitService.toggle()
                    mainHandler.postDelayed({
                        try { launchAdjacent(maps) } catch (e: Exception) {}
                        mainHandler.postDelayed({ result.success(if (inMulti()) "split" else "full") }, 900)
                    }, 700)
                }
                else -> {
                    // ไม่มีตัวช่วย: บางจอ (Android 12L+ จอใหญ่) แบ่งให้เองจาก LAUNCH_ADJACENT ไม่งั้นเปิดเต็มจอ
                    launchAdjacent(maps)
                    mainHandler.postDelayed({ result.success(if (inMulti()) "split" else "full") }, 1200)
                }
            }
        } catch (e: Exception) {
            result.success("nomaps")
        }
    }

    /** Didi Launcher: แอปทั้งหมดที่เปิดได้ (ไม่รวมตัวเอง) เรียงตามชื่อ */
    private fun launcherApps(): List<Map<String, String>> {
        val q = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val seen = HashSet<String>()
        return packageManager.queryIntentActivities(q, 0)
            .filter { it.activityInfo.packageName != packageName && seen.add(it.activityInfo.packageName) }
            .map { mapOf("pkg" to it.activityInfo.packageName, "label" to it.loadLabel(packageManager).toString()) }
            .sortedBy { it["label"]!!.lowercase() }
    }

    /** ไอคอนแอปเป็น PNG ขนาด px */
    private fun appIconPng(pkg: String, px: Int): ByteArray? {
        val d = packageManager.getApplicationIcon(pkg)
        val bmp = android.graphics.Bitmap.createBitmap(px, px, android.graphics.Bitmap.Config.ARGB_8888)
        val c = android.graphics.Canvas(bmp)
        d.setBounds(0, 0, px, px)
        d.draw(c)
        val o = java.io.ByteArrayOutputStream()
        bmp.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, o)
        return o.toByteArray()
    }
}
