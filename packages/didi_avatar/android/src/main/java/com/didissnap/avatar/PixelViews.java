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
import java.util.HashMap;
import java.util.Map;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;

/**
 * ตัวละครพิกเซล (WebView + WebGL2) · view type "didissnap/pixel" · channel didissnap/pixel
 *  ไฟล์หน้าเว็บอยู่ในแอป (assets/pxc) เสิร์ฟผ่านที่อยู่ปลอม https://didi.local/ — ไม่ต่อเน็ตเลย (ที่อยู่อื่นตอบ 403)
 *  2 โหมด: view = หน้าเกจ (เก็บตัวเดิมไว้ 90 วิ กลับมาหน้าเดิมไม่ต้องโหลดใหม่) · edit = หน้าแต่งตัว
 */
class PixelViews extends PlatformViewFactory implements MethodChannel.MethodCallHandler {
    private static final String HOST = "didi.local";
    private static final long KEEP_MS = 90_000;
    private final MethodChannel ch;
    private final Handler main = new Handler(Looper.getMainLooper());
    private Page view, edit;
    private volatile String model = "", motion = "";

    PixelViews(BinaryMessenger m) {
        super(StandardMessageCodec.INSTANCE);
        ch = new MethodChannel(m, "didissnap/pixel");
        ch.setMethodCallHandler(this);
    }

    void close() {
        ch.setMethodCallHandler(null);
        main.removeCallbacksAndMessages(null);
        drop(true);
        drop(false);
    }

    private void drop(boolean isView) {
        Page p = isView ? view : edit;
        if (isView) view = null; else edit = null;
        if (p != null) p.kill();
    }

    @Override public void onMethodCall(@NonNull MethodCall c, @NonNull MethodChannel.Result r) {
        switch (c.method) {
            case "js": {
                Page p = "edit".equals(c.argument("mode")) ? edit : view;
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
                drop(!"edit".equals(c.argument("mode")));
                r.success(null);
                break;
            default:
                r.notImplemented();
        }
    }

    @NonNull @Override public PlatformView create(Context context, int id, @Nullable Object args) {
        final boolean isView = !"edit".equals(args);
        if (!isView) { drop(true); drop(false); } // เปิด WebView ทีละตัว (แรมจอรถน้อย)
        Page p = isView ? view : null;
        if (p == null || p.web == null) {
            p = new Page(context, isView);
            if (isView) view = p; else edit = p;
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
            v = p.web != null ? p.web : new View(p.ctx);
        }

        @Override public View getView() { return v; }

        @Override public void dispose() {
            final Page q = p;
            p = null;
            if (q == null || q.turn != turn) return; // มีหน้าใหม่หยิบไปใช้แล้ว
            if (q.isView) q.rest();
            else { if (edit == q) edit = null; q.kill(); }
        }
    }

    private class Page {
        final boolean isView;
        final MutableContextWrapper ctx;
        WebView web;
        int turn = 0;
        private final Runnable end = () -> { if (view == Page.this) view = null; kill(); };

        @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
        Page(Context c, boolean isView) {
            this.isView = isView;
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
            web.setVerticalScrollBarEnabled(!isView);
            web.setOverScrollMode(View.OVER_SCROLL_NEVER);
            web.addJavascriptInterface(new Bridge(this), "DIDI");
            web.setWebViewClient(new Client(this));
            web.loadUrl("https://" + HOST + "/index.html?app=1" + (isView ? "&view=1" : ""));
        }

        void send(final String s) {
            main.post(() -> {
                Map<String, Object> m = new HashMap<>();
                m.put("mode", isView ? "view" : "edit");
                m.put("s", s);
                ch.invokeMethod("msg", m);
            });
        }

        void rest() {
            if (web == null) { if (view == this) view = null; return; }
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
                if (path.equals("own/model") || path.equals("own/motion")) {
                    File f = new File(path.equals("own/model") ? model : motion);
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
            if (view == p) view = null;
            if (edit == p) edit = null;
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
