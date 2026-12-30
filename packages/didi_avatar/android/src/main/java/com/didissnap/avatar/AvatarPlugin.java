package com.didissnap.avatar;

import android.content.Context;
import android.content.SharedPreferences;
import android.os.Handler;
import android.os.Looper;

import androidx.annotation.NonNull;

import java.io.File;
import java.util.HashMap;
import java.util.Map;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.view.TextureRegistry;

/**
 * didissnap/avatar: open / set / info / close · เปิดได้ทีละตัว
 *  กันแอปเด้งวน: จดไว้ก่อนเปิด ล้างเมื่อวาดได้ 5 วินาที — ถ้าเปิดรอบใหม่แล้วยังมีจดค้าง = รอบก่อนแอปเด้ง → ไม่เปิดเอง (ต้องแตะยืนยัน)
 */
public class AvatarPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private MethodChannel ch;
    private Context ctx;
    private TextureRegistry reg;
    private AvatarView cur;
    private PixelViews px;
    private TextureRegistry.SurfaceTextureEntry ent;
    private final Handler main = new Handler(Looper.getMainLooper());

    @Override public void onAttachedToEngine(@NonNull FlutterPluginBinding b) {
        ctx = b.getApplicationContext();
        reg = b.getTextureRegistry();
        ch = new MethodChannel(b.getBinaryMessenger(), "didissnap/avatar");
        ch.setMethodCallHandler(this);
        px = new PixelViews(b.getBinaryMessenger());
        b.getPlatformViewRegistry().registerViewFactory("didissnap/pixel", px);
    }

    @Override public void onDetachedFromEngine(@NonNull FlutterPluginBinding b) {
        ch.setMethodCallHandler(null);
        if (px != null) px.close();
        px = null;
        shut(true);
    }

    private SharedPreferences prefs() { return ctx.getSharedPreferences("didi_a3d", Context.MODE_PRIVATE); }

    private void mark(String p) { prefs().edit().putString("trying", p).commit(); }

    private void shut(final boolean clear) {
        final AvatarView v = cur;
        final TextureRegistry.SurfaceTextureEntry e = ent;
        cur = null;
        ent = null;
        if (v != null) v.close(() -> { if (clear) mark(""); main.post(() -> { if (e != null) e.release(); }); });
    }

    private static float f(MethodCall c, String k, float d) {
        Number n = c.argument(k);
        return n == null ? d : n.floatValue();
    }

    @Override public void onMethodCall(@NonNull MethodCall c, @NonNull MethodChannel.Result r) {
        switch (c.method) {
            case "open": {
                String path = c.argument("path");
                boolean force = Boolean.TRUE.equals(c.argument("force"));
                if (path == null || !new File(path).exists()) { r.success(-1L); return; }
                if (!force && !prefs().getString("trying", "").isEmpty() && cur == null) { r.success(-2L); return; }
                shut(false);
                mark(path);
                ent = reg.createSurfaceTexture();
                final AvatarView v = new AvatarView(ctx, () -> mark(""));
                cur = v;
                set(v, c);
                v.open(new File(path), ent.surfaceTexture(), (int) f(c, "w", 640), (int) f(c, "h", 300), (int) f(c, "tex", 1024), Boolean.TRUE.equals(c.argument("msaa")));
                r.success(ent.id());
                break;
            }
            case "set":
                if (cur != null) set(cur, c);
                r.success(null);
                break;
            case "info": {
                Map<String, Object> m = new HashMap<>();
                AvatarView v = cur;
                if (v != null) {
                    if (Boolean.TRUE.equals(c.argument("cover"))) v.wantCover = true;
                    m.put("state", v.state); m.put("msg", v.msg); m.put("fps", (double) v.realFps);
                    m.put("title", v.title); m.put("author", v.author); m.put("cover", v.cover); m.put("box", v.coverBox); m.put("motion", v.motionMsg);
                    m.put("morphs", v.nMorph); m.put("bones", v.nBone); m.put("chains", v.nChain);
                    if (v.state.equals("err")) mark("");
                }
                r.success(m);
                break;
            }
            case "close":
                shut(true);
                r.success(null);
                break;
            default:
                r.notImplemented();
        }
    }

    private static void set(AvatarView v, MethodCall c) {
        String m = c.argument("mood");
        if (m != null) v.mood = m;
        String a = c.argument("act"), bs = c.argument("base"), mo = c.argument("motion");
        if (a != null) v.act = a;
        if (bs != null) v.base = bs;
        if (mo != null) v.motionPath = mo;
        v.ax = f(c, "ax", v.ax);
        v.ay = f(c, "ay", v.ay);
        v.lean = f(c, "lean", v.lean);
        v.talk = f(c, "talk", v.talk);
        v.scale = f(c, "scale", v.scale);
        v.px = f(c, "x", v.px);
        v.py = f(c, "y", v.py);
        v.unitsH = f(c, "uh", v.unitsH);
        v.frame = (int) f(c, "frame", v.frame);
        v.fps = (int) f(c, "fps", v.fps);
        v.lastSet = android.os.SystemClock.uptimeMillis();
    }
}
