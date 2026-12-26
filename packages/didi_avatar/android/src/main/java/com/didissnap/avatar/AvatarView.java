package com.didissnap.avatar;

import android.content.Context;
import android.graphics.SurfaceTexture;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.SystemClock;
import android.util.Log;
import android.view.Surface;

import com.google.android.filament.Camera;
import com.google.android.filament.ColorGrading;
import com.google.android.filament.Engine;
import com.google.android.filament.EntityManager;
import com.google.android.filament.IndirectLight;
import com.google.android.filament.LightManager;
import com.google.android.filament.RenderableManager;
import com.google.android.filament.Renderer;
import com.google.android.filament.Scene;
import com.google.android.filament.SwapChain;
import com.google.android.filament.SwapChainFlags;
import com.google.android.filament.Texture;
import com.google.android.filament.ToneMapper;
import com.google.android.filament.TransformManager;
import com.google.android.filament.View;
import com.google.android.filament.Viewport;
import com.google.android.filament.gltfio.AssetLoader;
import com.google.android.filament.gltfio.FilamentAsset;
import com.google.android.filament.gltfio.Gltfio;
import com.google.android.filament.gltfio.ResourceLoader;
import com.google.android.filament.gltfio.UbershaderProvider;

import java.io.File;
import java.io.RandomAccessFile;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.channels.FileChannel;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** ตัวละคร 3D หนึ่งตัว วาดลง SurfaceTexture ของ Flutter ในเธรดของตัวเอง (ไม่กวนหน้าจอหลัก) */
final class AvatarView {
    private static final String TAG = "DidiAvatar";

    // ---- ค่าที่ Flutter ส่งมา
    volatile String mood = "ok", act = "", base = "", motionPath = "";
    volatile float ax = 0, ay = 0, lean = 0, scale = 1, px = 0, py = 0, talk = 0, unitsH = 460;
    volatile int frame = 0, fps = 24;
    volatile long lastSet = SystemClock.uptimeMillis();
    // ---- สถานะที่ Flutter ถาม
    volatile String state = "loading", msg = "";
    volatile float realFps = 0;
    volatile int cover = -1, nMorph = 0, nBone = 0, nChain = 0;
    volatile String coverBox = "", motionMsg = "";
    volatile String title = "", author = "";
    volatile boolean wantCover = false;

    private final Context ctx;
    private final HandlerThread th = new HandlerThread("didi3d");
    private Handler h;
    private volatile boolean closed = false;
    private final Runnable onGood;

    private Engine engine;
    private Renderer renderer;
    private Scene scene;
    private View view;
    private Camera camera;
    private int camEnt, sun;
    private IndirectLight ibl;
    private ColorGrading grading;
    private SwapChain chain;
    private Surface surface;
    private UbershaderProvider mats;
    private AssetLoader loader;
    private ResourceLoader res;
    private FilamentAsset asset;
    private ByteBuffer data;
    private Rig rig;
    private int w, hgt;

    AvatarView(Context c, Runnable good) { ctx = c.getApplicationContext(); onGood = good; }

    void open(final File src, final SurfaceTexture st, final int width, final int height, final int maxTex, final boolean msaa) {
        th.start();
        h = new Handler(th.getLooper());
        h.post(() -> {
            try {
                w = width; hgt = height;
                File glb = prep(src, maxTex);
                Glb g = Glb.read(glb);
                rig = Rig.from(g.json);
                g = null;
                title = rig.title; author = rig.author;
                if (closed) return;
                start(st, msaa);
                load(glb);
                state = "ok";
                last = System.nanoTime();
                h.post(loop);
            } catch (Glb.Bad e) {
                fail(e.getMessage());
            } catch (OutOfMemoryError e) {
                fail("แรมไม่พอสำหรับโมเดลนี้ ลองโมเดลที่เล็กลง");
            } catch (Throwable e) {
                Log.e(TAG, "open", e);
                fail("เปิดโมเดลไม่ได้: " + e.getClass().getSimpleName() + (e.getMessage() == null ? "" : " " + e.getMessage()));
            }
        });
    }

    private void fail(String m) { msg = m; state = "err"; Log.w(TAG, m); }

    /** แปลงไฟล์ให้เบา (จำผลไว้ใน cache ใช้ซ้ำได้) */
    private File prep(File src, int maxTex) throws Exception {
        File dir = new File(ctx.getCacheDir(), "avatar3d");
        dir.mkdirs();
        String key = "v" + Glb.VER + "_" + Integer.toHexString((src.getPath() + src.length() + src.lastModified()).hashCode()) + "_" + maxTex + ".glb";
        File out = new File(dir, key);
        if (out.exists()) return out;
        File[] old = dir.listFiles();
        if (old != null) for (File f : old) f.delete();
        Glb g = Glb.read(src);
        g.prepare(maxTex);
        g.write(out);
        return out;
    }

    private void start(SurfaceTexture st, boolean msaa) {
        Gltfio.init();
        engine = Engine.create(Engine.Backend.OPENGL);
        renderer = engine.createRenderer();
        scene = engine.createScene();
        view = engine.createView();
        camEnt = EntityManager.get().create();
        camera = engine.createCamera(camEnt);
        view.setScene(scene);
        view.setCamera(camera);
        view.setViewport(new Viewport(0, 0, w, hgt));
        view.setBlendMode(View.BlendMode.TRANSLUCENT);
        view.setShadowingEnabled(false);
        view.setAntiAliasing(View.AntiAliasing.NONE);
        view.setDithering(View.Dithering.NONE);
        if (msaa) {
            View.MultiSampleAntiAliasingOptions o = new View.MultiSampleAntiAliasingOptions();
            o.enabled = true;
            o.sampleCount = 4;
            view.setMultiSampleAntiAliasingOptions(o);
        }
        grading = new ColorGrading.Builder().toneMapper(new ToneMapper.Linear()).build(engine);
        view.setColorGrading(grading);
        Renderer.ClearOptions co = renderer.getClearOptions();
        co.clear = true;
        co.clearColor = new double[]{0, 0, 0, 0};
        renderer.setClearOptions(co);
        st.setDefaultBufferSize(w, hgt);
        surface = new Surface(st);
        chain = engine.createSwapChain(surface, SwapChainFlags.CONFIG_TRANSPARENT);
        mats = new UbershaderProvider(engine);
        loader = new AssetLoader(engine, mats, EntityManager.get());
        res = new ResourceLoader(engine, true);
        // ไฟ: ใช้กับโมเดลที่ไม่ใช่ VRM (VRM เป็นสีล้วน ไม่คิดแสง)
        sun = EntityManager.get().create();
        if (!rig.vrm) {
            new LightManager.Builder(LightManager.Type.DIRECTIONAL).color(1f, 0.98f, 0.95f).intensity(80000f)
                .direction(-0.3f, -0.6f, -0.8f).castShadows(false).build(engine, sun);
            scene.addEntity(sun);
            ibl = new IndirectLight.Builder().irradiance(1, new float[]{1f, 1f, 1f}).intensity(22000f).build(engine);
            scene.setIndirectLight(ibl);
        }
    }

    private void load(File glb) throws Exception {
        try (RandomAccessFile f = new RandomAccessFile(glb, "r")) {
            data = ByteBuffer.allocateDirect((int) f.length()).order(ByteOrder.nativeOrder());
            FileChannel c = f.getChannel();
            while (data.hasRemaining()) if (c.read(data) < 0) break;
            data.rewind();
        }
        asset = loader.createAsset(data);
        if (asset == null) throw new Glb.Bad("ตัวเรนเดอร์อ่านโมเดลนี้ไม่ได้");
        res.loadResources(asset);
        asset.releaseSourceData();
        data = null;
        scene.addEntities(asset.getEntities());

        TransformManager tm = engine.getTransformManager();
        RenderableManager rm = engine.getRenderableManager();
        ent = new int[rig.n];
        ti = new int[rig.n];
        for (int i = 0; i < rig.n; i++) {
            ent[i] = asset.getFirstEntityByName("n" + i);
            ti[i] = ent[i] == 0 ? 0 : tm.getInstance(ent[i]);
        }
        for (int e : asset.getRenderableEntities()) {
            int ri = rm.getInstance(e);
            if (ri != 0) rm.setCulling(ri, false);
        }
        // น้ำหนักสีหน้าต่อ node
        for (List<float[]> l : rig.expr.values()) for (float[] b : l) {
            int nd = (int) b[0];
            if (morph.containsKey(nd) || ent[nd] == 0) continue;
            int ri = rm.getInstance(ent[nd]);
            int c = ri == 0 ? 0 : rm.getMorphTargetCount(ri);
            if (c > 0) { morph.put(nd, new float[c]); nMorph += c; }
        }
        nBone = rig.bone.size();
        nChain = rig.chains.size();
        float[] c = asset.getBoundingBox().getCenter(), e = asset.getBoundingBox().getHalfExtent();
        top = c[1] + e[1];
        bot = c[1] - e[1];
        cx = c[0]; cz = c[2];
        half = Math.max(e[0], Math.max(e[1], e[2]));
        if (rig.bone.containsKey("head")) {
            float[] hp = rig.wp[rig.bone.get("head")];
            cx = hp[0]; cz = hp[2]; headY = hp[1];
            Integer hip = rig.bone.get("hips");
            hipY = hip == null ? bot + (top - bot) * 0.5f : rig.wp[hip][1];
        } else {
            headY = top; hipY = bot;
        }
        pose = new Pose(rig, top, bot);
    }

    // ------------------------------------------------------------------ ท่าทาง (คำนวณใน Pose)
    private int[] ent, ti;
    private Pose pose;
    private final Map<Integer, float[]> morph = new HashMap<>();
    private float top, bot, cx, cz, half, headY, hipY;
    private float t = 0;
    private long last;
    private int frames = 0;
    private float fpsT = 0, okT = 0;
    private boolean goodSent = false;
    private final float[] m4 = new float[16];
    private String motionOf = "";

    /** ไฟล์ท่าทางเปลี่ยน → อ่านใหม่ (ในเธรดวาด) */
    private void motionFile() {
        String p = motionPath;
        if (p.equals(motionOf)) return;
        motionOf = p;
        pose.motion = null;
        motionMsg = "";
        if (p.isEmpty()) return;
        try {
            Glb g = Glb.read(new File(p));
            Motion m = Motion.from(g.json, g.bin);
            pose.motion = m;
            motionMsg = String.format(java.util.Locale.US, "ok %.1f %d", m.dur, m.bones());
        } catch (Throwable e) {
            Log.w(TAG, "vrma", e);
            motionMsg = e.getMessage() == null ? "อ่านไฟล์ท่าทางไม่ได้" : e.getMessage();
        }
    }

    private void pose(float dt) {
        final Pose p = pose;
        motionFile();
        p.mood = mood; p.act = act; p.base = base; p.lean = lean; p.talk = talk; p.ax = ax; p.ay = ay;
        p.ceil = frame == 2 ? Float.MAX_VALUE : top + (top - bot) * 0.015f;
        p.step(dt);
        TransformManager tm = engine.getTransformManager();
        tm.openLocalTransformTransaction();
        Integer hb = rig.bone.get("hips");
        for (int i = 0; i < rig.n; i++) {
            boolean hip = hb != null && hb == i;
            float[] w = p.rot[i];
            if (w == null && !hip || ti[i] == 0) continue;
            float[] pr = rig.parent[i] < 0 ? Quat.id() : rig.wr[rig.parent[i]], q = rig.r[i], tr = rig.t[i];
            if (w != null) q = Quat.norm(Quat.mul(Quat.mul(Quat.inv(pr), Quat.mul(w, pr)), q));
            if (hip) {
                float[] d = Quat.rot(Quat.inv(pr), p.hip);
                tr = new float[]{tr[0] + d[0], tr[1] + d[1], tr[2] + d[2]};
            }
            Quat.mat(tr, q, rig.s[i], m4);
            tm.setTransform(ti[i], m4);
        }
        tm.commitLocalTransformTransaction();
        asset.getInstance().getAnimator().updateBoneMatrices();
        if (morph.isEmpty()) return;
        for (float[] a : morph.values()) java.util.Arrays.fill(a, 0);
        for (Map.Entry<String, Float> e : p.face.entrySet()) mix(e.getKey(), e.getValue());
        RenderableManager rm = engine.getRenderableManager();
        for (Map.Entry<Integer, float[]> e : morph.entrySet()) {
            int ri = rm.getInstance(ent[e.getKey()]);
            if (ri != 0) rm.setMorphWeights(ri, e.getValue(), 0);
        }
    }

    private void mix(String k, float v) {
        List<float[]> l = rig.expr.get(k);
        if (l == null) return;
        for (float[] b : l) {
            float[] a = morph.get((int) b[0]);
            int i = (int) b[1];
            if (a != null && i < a.length) a[i] = Math.min(1, a[i] + b[2] * v);
        }
    }

    private void cam() {
        float hi, lo;
        final float full = Math.max(1e-3f, top - bot);
        boolean human = rig.bone.containsKey("head");
        if (!human) { hi = top + full * 0.05f; lo = bot - full * 0.05f; }
        else if (frame == 1) { hi = top + full * 0.03f; lo = bot; }
        else if (frame == 2) { float k = top - headY; hi = top + k * 0.25f; lo = headY - k * 1.1f; }
        else { hi = top + full * 0.03f; lo = hipY - full * 0.02f; }
        float range = hi - lo;
        double fov = 18;
        float z = Math.max(0.2f, scale);
        double dist = range / 2 / Math.tan(Math.toRadians(fov / 2)) / z;
        float u = range / Math.max(100f, unitsH) / z;                                // หน่วยโมเดลต่อ 1 หน่วยของหน้าเกจ
        // ยืนบนขอบล่างจอเสมอเมื่อย่อ / ขยาย
        double yc = lo + range / 2 / z + py * u, xc = cx - rig.front * px * u;
        camera.setProjection(fov, (double) w / hgt, Math.max(0.01, dist * 0.05), dist + half * 6, Camera.Fov.VERTICAL);
        double side = human ? 0 : Math.sin(t * 0.5) * 0.5;         // โมเดลอื่น: มองวนซ้ายขวาช้า ๆ
        camera.lookAt(xc + dist * Math.sin(side), yc, cz + rig.front * dist * Math.cos(side), xc, yc, cz, 0, 1, 0);
    }

    // ------------------------------------------------------------------ ลูปวาด
    private final Runnable loop = new Runnable() {
        @Override public void run() {
            if (closed || engine == null) return;
            long t0 = SystemClock.uptimeMillis();
            // หน้าเกจไม่ได้อยู่บนจอ (Flutter เงียบไป 1.5 วิ) → พัก ไม่กินเครื่อง
            if (t0 - lastSet > 1500) { last = System.nanoTime(); h.postDelayed(this, 300); return; }
            try {
                step();
            } catch (Throwable e) {
                Log.e(TAG, "frame", e);
                fail("วาดโมเดลไม่ได้: " + e.getClass().getSimpleName());
                return;
            }
            long used = SystemClock.uptimeMillis() - t0;
            h.postDelayed(this, Math.max(4, 1000 / Math.max(5, fps) - used));
        }
    };

    private void step() {
        long now = System.nanoTime();
        float dt = Math.min(0.1f, Math.max(0, (now - last) / 1e9f));
        last = now;
        t += dt;
        if (rig.vrm) pose(dt);
        else if (asset.getInstance().getAnimator().getAnimationCount() > 0) {
            com.google.android.filament.gltfio.Animator a = asset.getInstance().getAnimator();
            float d = a.getAnimationDuration(0);
            a.applyAnimation(0, d > 0 ? t % d : 0);
            a.updateBoneMatrices();
        }
        cam();
        if (renderer.beginFrame(chain, now)) {
            renderer.render(view);
            if (wantCover) { wantCover = false; readCover(); }
            renderer.endFrame();
            frames++;
        }
        fpsT += dt;
        if (fpsT >= 2) { realFps = frames / fpsT; frames = 0; fpsT = 0; }
        okT += dt;
        if (!goodSent && okT > 5) { goodSent = true; onGood.run(); }
    }

    /** นับพิกเซลที่มีตัวละคร (ใช้ทดสอบว่าวาดออกจริง) → cover = % ของภาพ */
    private void readCover() {
        final ByteBuffer b = ByteBuffer.allocateDirect(w * hgt * 4);
        renderer.readPixels(0, 0, w, hgt, new Texture.PixelBufferDescriptor(b, Texture.Format.RGBA, Texture.Type.UBYTE, 1, 0, 0, 0, h, () -> {
            int c = 0, all = w * hgt, x0 = w, x1 = 0, y0 = hgt, y1 = 0;
            long r = 0, g = 0, bl = 0;
            for (int i = 0; i < all; i++) {
                if ((b.get(i * 4 + 3) & 255) <= 128) continue;
                c++;
                r += b.get(i * 4) & 255; g += b.get(i * 4 + 1) & 255; bl += b.get(i * 4 + 2) & 255;
                int x = i % w, y = i / w; // แถวแรกคือบนสุดของภาพ
                if (x < x0) x0 = x;
                if (x > x1) x1 = x;
                if (y < y0) y0 = y;
                if (y > y1) y1 = y;
            }
            if (c > 0) coverBox = (100 * x0 / w) + "," + (100 * y0 / hgt) + "," + (100 * x1 / w) + "," + (100 * y1 / hgt) + " rgb " + r / c + "," + g / c + "," + bl / c;
            cover = (int) (100L * c / all);
        }));
    }

    void close(final Runnable done) {
        closed = true;
        if (h == null) { done.run(); return; }
        h.post(() -> {
            try {
                if (engine != null) {
                    if (asset != null) {
                        scene.removeEntities(asset.getEntities());
                        loader.destroyAsset(asset);
                        asset = null;
                    }
                    if (loader != null) loader.destroy();
                    if (mats != null) { mats.destroyMaterials(); mats.destroy(); }
                    if (res != null) res.destroy();
                    if (ibl != null) engine.destroyIndirectLight(ibl);
                    if (sun != 0) { engine.destroyEntity(sun); EntityManager.get().destroy(sun); }
                    if (view != null) engine.destroyView(view);
                    if (grading != null) engine.destroyColorGrading(grading);
                    if (scene != null) engine.destroyScene(scene);
                    if (camEnt != 0) { engine.destroyCameraComponent(camEnt); EntityManager.get().destroy(camEnt); }
                    if (renderer != null) engine.destroyRenderer(renderer);
                    if (chain != null) engine.destroySwapChain(chain);
                    engine.flushAndWait();
                    engine.destroy();
                    engine = null;
                }
                if (surface != null) surface.release();
            } catch (Throwable e) {
                Log.e(TAG, "close", e);
            }
            done.run();
            th.quitSafely();
        });
    }
}
