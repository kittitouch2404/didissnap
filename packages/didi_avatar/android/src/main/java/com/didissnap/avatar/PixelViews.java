package com.didissnap.avatar;

import android.annotation.SuppressLint;
import android.content.Context;
import android.content.MutableContextWrapper;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.JavascriptInterface;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import java.io.ByteArrayInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;

/**
 * ตัวละครพิกเซล (WebView + WebGL2) · view type "didissnap/pixel" · channel didissnap/pixel
 *  ไฟล์หน้าเว็บอยู่ในแอป (assets/pxc) เสิร์ฟผ่านที่อยู่ปลอม https://didi.local/ — ไม่ต่อเน็ตเลย (ที่อยู่อื่นตอบ 403)
 *  โหมด: view = หน้าเกจพิกเซล · drive = หน้ารถ 3D ที่ผู้ใช้นำเข้าเอง (ไฟล์ html ในเครื่อง) — เก็บตัวเดิมไว้ 90 วิ กลับมาไม่ต้องโหลดใหม่
 *        edit = หน้าแต่งตัว (ปิดแล้วทิ้งเลย)
 */
class PixelViews extends PlatformViewFactory implements MethodChannel.MethodCallHandler {
    private static final String HOST = "didi.local";
    private static final long KEEP_MS = 90_000;
    private final MethodChannel ch;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Map<String, Page> pages = new HashMap<>();
    private volatile String model = "", motion = "";
    /** โหมด → ไฟล์ html ของผู้ใช้ (drive = หน้ารถ 3D · d20x<เลข> = หน้าปัด Didi ทีละแบบ) */
    private final Map<String, String> packs = new ConcurrentHashMap<>();

    PixelViews(BinaryMessenger m) {
        super(StandardMessageCodec.INSTANCE);
        ch = new MethodChannel(m, "didissnap/pixel");
        ch.setMethodCallHandler(this);
    }

    void close() {
        ch.setMethodCallHandler(null);
        main.removeCallbacksAndMessages(null);
        for (Page p : pages.values()) p.kill();
        pages.clear();
    }

    private void forget(Page p) { if (pages.get(p.mode) == p) pages.remove(p.mode); }

    private void drop(String mode) {
        Page p = pages.remove(mode);
        if (p != null) p.kill();
    }

    @Override public void onMethodCall(@NonNull MethodCall c, @NonNull MethodChannel.Result r) {
        switch (c.method) {
            case "js": {
                Page p = pages.get(String.valueOf((Object) c.argument("mode")));
                String code = c.argument("code");
                if (p != null && p.web != null && code != null) p.web.evaluateJavascript(code, null);
                r.success(p != null && p.web != null);
                break;
            }
            case "files": {
                String a = c.argument("model"), b = c.argument("motion");
                model = a == null ? "" : a;
                motion = b == null ? "" : b;
                r.success(null);
                break;
            }
            case "drop":
                drop(String.valueOf((Object) c.argument("mode")));
                r.success(null);
                break;
            default:
                r.notImplemented();
        }
    }

    @NonNull @Override public PlatformView create(Context context, int id, @Nullable Object args) {
        // args = "view" | "edit" | "drive|<ไฟล์ html>" | "d20x<เลข>|<ไฟล์ html>"
        final String[] a = String.valueOf(args).split("\\|", 2);
        final String mode = a[0];
        if (a.length > 1 && !a[1].equals(packs.get(mode))) { drop(mode); packs.put(mode, a[1]); }
        // WebView กินแรม: หน้าอื่นที่พักไว้ทิ้งเลย · เปิดหน้าแต่งตัว = ปิดทุกหน้า
        for (String m : new ArrayList<>(pages.keySet())) {
            Page o = pages.get(m);
            if (mode.equals("edit") || (!m.equals(mode) && o != null && !o.held)) drop(m);
        }
        Page p = pages.get(mode);
        if (p == null || p.web == null) {
            p = new Page(context, mode);
            pages.put(mode, p);
        } else {
            p.resume(context);
        }
        return new Holder(p);
    }

    /** ตัวที่ Flutter ถือ: หน้าเกจถูกถอด (เลื่อนไปหน้าอื่น) แล้ว WebView ยังพักไว้ใช้ต่อได้ */
    private class Holder implements PlatformView {
        private Page p;
        private final View v;
        private final int turn;

        Holder(Page p) {
            this.p = p;
            turn = ++p.turn;
            p.held = true;
            v = p.web != null ? p.web : new View(p.ctx);
        }

        @Override public View getView() { return v; }

        @Override public void dispose() {
            final Page q = p;
            p = null;
            if (q == null || q.turn != turn) return; // มีหน้าใหม่หยิบไปใช้แล้ว
            q.held = false;
            if (q.mode.equals("edit")) { forget(q); q.kill(); } else q.rest();
        }
    }

    private class Page {
        final String mode;
        boolean held;
        final MutableContextWrapper ctx;
        WebView web;
        int turn = 0;
        private final Runnable end = () -> { forget(Page.this); kill(); };

        @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
        Page(Context c, String mode) {
            this.mode = mode;
            ctx = new MutableContextWrapper(c);
            try {
                web = new WebView(ctx);
            } catch (Throwable t) { // จอบางรุ่นไม่มี / ปิด Android System WebView
                web = null;
                send("{\"t\":\"nogl\",\"m\":\"no webview\"}");
                return;
            }
            WebSettings s = web.getSettings();
            s.setJavaScriptEnabled(true);
            s.setDomStorageEnabled(true);
            s.setAllowFileAccess(false);
            s.setAllowContentAccess(false);
            s.setTextZoom(100);
            s.setSupportZoom(false);
            s.setCacheMode(WebSettings.LOAD_NO_CACHE);
            web.setBackgroundColor(Color.rgb(6, 5, 6));
            web.setVerticalScrollBarEnabled(mode.equals("edit"));
            web.setOverScrollMode(View.OVER_SCROLL_NEVER);
            web.addJavascriptInterface(new Bridge(this), "DIDI");
            web.setWebViewClient(new Client(this));
            web.loadUrl("https://" + HOST + (packs.containsKey(mode) ? "/pack/index.html" : "/index.html?app=1" + (mode.equals("view") ? "&view=1" : "")));
        }

        void send(final String s) {
            main.post(() -> {
                Map<String, Object> m = new HashMap<>();
                m.put("mode", mode);
                m.put("s", s);
                ch.invokeMethod("msg", m);
            });
        }

        void rest() {
            if (web == null) { forget(this); return; }
            web.evaluateJavascript("window.PXA&&PXA.on(false)", null);
            web.onPause();
            main.removeCallbacks(end);
            main.postDelayed(end, KEEP_MS);
        }

        void resume(Context c) {
            main.removeCallbacks(end);
            ctx.setBaseContext(c);
            ViewGroup g = (ViewGroup) web.getParent();
            if (g != null) g.removeView(web);
            web.onResume();
            web.evaluateJavascript("window.PXA&&PXA.again()", null);
        }

        void kill() {
            main.removeCallbacks(end);
            final WebView w = web;
            web = null;
            if (w == null) return;
            ViewGroup g = (ViewGroup) w.getParent();
            if (g != null) g.removeView(w);
            w.stopLoading();
            w.destroy();
        }
    }

    private static class Bridge {
        private final Page p;
        Bridge(Page p) { this.p = p; }
        @JavascriptInterface public void post(String s) { p.send(s); }
    }

    private class Client extends WebViewClient {
        private final Page p;
        Client(Page p) { this.p = p; }

        @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return true; }

        @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            String s = u.getScheme();
            if ("data".equals(s) || "blob".equals(s)) return null;
            if (!HOST.equals(u.getHost())) return empty(403);
            String path = u.getPath() == null ? "" : u.getPath().replaceFirst("^/+", "");
            try {
                InputStream in;
                if (path.equals("own/model") || path.equals("own/motion") || path.equals("pack/index.html")) {
                    File f = new File(path.equals("own/model") ? model : path.equals("own/motion") ? motion : String.valueOf(packs.get(p.mode)));
                    if (!f.isFile()) return empty(404);
                    in = new FileInputStream(f);
                } else {
                    if (path.contains("..")) return empty(404);
                    in = p.ctx.getAssets().open("pxc/" + path);
                }
                return new WebResourceResponse(mime(path), path.endsWith(".html") || path.endsWith(".js") || path.endsWith(".json") ? "utf-8" : null, in);
            } catch (Exception e) {
                return empty(404);
            }
        }

        @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) {
            boolean crash = Build.VERSION.SDK_INT >= 26 && d.didCrash();
            forget(p);
            p.kill();
            p.send("{\"t\":\"gone\",\"m\":\"" + (crash ? "crash" : "low memory") + "\"}");
            return true; // ไม่ให้ทั้งแอปปิดตาม
        }
    }

    private static WebResourceResponse empty(int code) {
        return new WebResourceResponse("text/plain", "utf-8", code, code == 404 ? "Not Found" : "Forbidden", new HashMap<>(), new ByteArrayInputStream(new byte[0]));
    }

    private static String mime(String p) {
        if (p.endsWith(".html")) return "text/html";
        if (p.endsWith(".js")) return "text/javascript";
        if (p.endsWith(".json")) return "application/json";
        if (p.endsWith(".png")) return "image/png";
        if (p.endsWith(".ttf")) return "font/ttf";
        return "application/octet-stream";
    }
}
