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
import java.util.Random;

/** ตัวละคร 3D หนึ่งตัว วาดลง SurfaceTexture ของ Flutter ในเธรดของตัวเอง (ไม่กวนหน้าจอหลัก) */
final class AvatarView {
    private static final String TAG = "DidiAvatar";

    // ---- ค่าที่ Flutter ส่งมา
    volatile String mood = "ok";
    volatile float lean = 0, scale = 1, px = 0, py = 0, talk = 0, unitsH = 460;
    volatile int frame = 0, fps = 24;
    volatile long lastSet = SystemClock.uptimeMillis();
    // ---- สถานะที่ Flutter ถาม
    volatile String state = "loading", msg = "";
    volatile float realFps = 0;
    volatile int cover = -1, nMorph = 0, nBone = 0, nChain = 0;
    volatile String coverBox = "";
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
        rot = new float[rig.n][];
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
        chA = new float[nChain][4];
        chP = new float[nChain];
        for (int i = 0; i < nChain; i++) chP[i] = rnd.nextFloat() * 6.28f;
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
        armPose();
    }

    // ------------------------------------------------------------------ ท่าทาง
    private int[] ent, ti;
    private float[][] rot;              // หมุนเพิ่ม (แกนโลก) ของ node ที่ขยับรอบนี้
    private final Map<Integer, float[]> morph = new HashMap<>();
    private final Map<Integer, float[]> fixed = new HashMap<>();
    private final Map<String, Float> ex = new HashMap<>();
    private float[][] chA; private float[] chP;
    private float top, bot, cx, cz, half, headY, hipY;
    private final Random rnd = new Random(5);
    private float t = 0, blinkAt = 2.5f, leanS = 0, leanV = 0, prevYaw = 0, prevLean = 0;
    private long last;
    private int frames = 0;
    private float fpsT = 0, okT = 0;
    private boolean goodSent = false;
    private final float[] m4 = new float[16];

    /** แขนจากท่ากางแขน → ห้อยข้างตัว */
    private void armPose() {
        for (String side : new String[]{"left", "right"}) {
            Integer u = rig.bone.get(side + "UpperArm"), l = rig.bone.get(side + "LowerArm"), hd = rig.bone.get(side + "Hand");
            if (u == null || l == null) continue;
            float[] a = rig.wp[u], b = rig.wp[l];
            float[] d = {b[0] - a[0], b[1] - a[1], b[2] - a[2]};
            float sx = d[0] >= 0 ? 1 : -1;
            fixed.put(u, Quat.fromTo(d, new float[]{sx * 0.27f, -0.96f, rig.front * 0.03f}));
            if (hd != null) {
                float[] q = rig.wp[hd];
                float[] f = Quat.vnorm(new float[]{q[0] - b[0], q[1] - b[1], q[2] - b[2]});
                fixed.put(l, Quat.fromTo(f, new float[]{f[0], f[1], f[2] + rig.front * 0.28f}));
            }
        }
    }

    private void add(String bone, float x, float y, float z) {
        Integer i = rig.bone.get(bone);
        if (i != null) turn(i, x, y, z);
    }

    private void turn(int i, float x, float y, float z) {
        float[] q = Quat.euler(x, y, z);
        rot[i] = rot[i] == null ? q : Quat.mul(q, rot[i]);
    }

    private float ease(String k, float to, float dt, float speed) {
        Float v = ex.get(k);
        float a = v == null ? 0 : v;
        a += (to - a) * Math.min(1, dt * speed);
        ex.put(k, a);
        return a;
    }

    private static float sin(double x) { return (float) Math.sin(x); }

    private void pose(float dt) {
        java.util.Arrays.fill(rot, null);
        final float f = rig.front, d2r = 0.0174533f;
        for (Map.Entry<Integer, float[]> e : fixed.entrySet()) rot[e.getKey()] = e.getValue();
        // เอนตัวตามแรงเร่ง (สปริง: เด้งกลับนิดหน่อย)
        leanV += ((lean - leanS) * 40 - leanV * 7) * dt;
        leanS += leanV * dt;
        final String md = mood;
        float breath = sin(t * 1.75);
        float pitch = -f * leanS * 11 * d2r;                       // + = เอนหลัง
        float yaw = (6 * sin(t * 0.37) + 3 * sin(t * 0.83 + 1)) * d2r;
        float nod = 2.2f * sin(t * 0.53) * d2r, roll = 2.4f * sin(t * 0.41 + 2) * d2r;
        float shy = 0;
        if (md.equals("red")) { yaw += sin(t * 31) * 1.6f * d2r; nod += sin(t * 27) * 1.2f * d2r; }
        if (md.equals("hot")) { shy = 9 * d2r; roll += 3 * d2r * sin(t * 1.3); }
        if (md.equals("idle")) { yaw *= 1.5f; roll *= 1.6f; }
        add("spine", pitch * 0.5f + f * 0.5f * breath * d2r, 0, 0.6f * d2r * sin(t * 0.6));
        add("chest", pitch * 0.5f - f * 1.2f * breath * d2r, yaw * 0.15f, 0);
        add("neck", -pitch * 0.4f + f * (nod + shy) * 0.4f, yaw * 0.35f, roll * 0.4f);
        add("head", -pitch * 0.3f + f * (nod + shy) * 0.6f, yaw * 0.65f, roll * 0.6f);
        add("leftUpperArm", 0, 0, 0.8f * breath * d2r * f);
        add("rightUpperArm", 0, 0, -0.8f * breath * d2r * f);
        // ผม / ผ้า: แกว่งเบา ๆ + เหวี่ยงตามการหันหัวและการเอน
        float vy = dt > 0 ? (yaw - prevYaw) / dt : 0, vl = dt > 0 ? (leanS - prevLean) / dt : 0;
        prevYaw = yaw; prevLean = leanS;
        for (int i = 0; i < nChain; i++) {
            float[] a = chA[i];                                    // มุมหน้าหลัง, ความเร็ว, มุมซ้ายขวา, ความเร็ว
            float tx = -f * (vl * 0.10f + leanS * 0.12f), tz = -vy * 0.35f;
            a[1] += ((tx - a[0]) * 55 - a[1] * 5) * dt; a[0] += a[1] * dt;
            a[3] += ((tz - a[2]) * 55 - a[3] * 5) * dt; a[2] += a[3] * dt;
            a[0] = Math.max(-0.5f, Math.min(0.5f, a[0])); a[2] = Math.max(-0.5f, Math.min(0.5f, a[2]));
            int[] c = rig.chains.get(i);
            for (int k = 0; k < c.length; k++) {
                float g = k == 0 ? 0.35f : 0.7f;
                turn(c[k], g * a[0] + 0.012f * sin(t * 1.9 + chP[i] - k * 0.7), 0, g * a[2] + 0.014f * sin(t * 1.4 + chP[i] * 1.7 - k * 0.7));
            }
        }
        TransformManager tm = engine.getTransformManager();
        tm.openLocalTransformTransaction();
        for (int i = 0; i < rig.n; i++) {
            if (rot[i] == null || ti[i] == 0) continue;
            float[] q = rig.r[i];
            float[] p = rig.parent[i] < 0 ? Quat.id() : rig.wr[rig.parent[i]];
            q = Quat.norm(Quat.mul(Quat.mul(Quat.inv(p), Quat.mul(rot[i], p)), q));
            Quat.mat(rig.t[i], q, rig.s[i], m4);
            tm.setTransform(ti[i], m4);
        }
        tm.commitLocalTransformTransaction();
        asset.getInstance().getAnimator().updateBoneMatrices();
        face(dt, md);
    }

    private void face(float dt, String md) {
        if (morph.isEmpty()) return;
        float bl = 0;
        if (t > blinkAt) {
            float x = (t - blinkAt) / 0.18f;
            if (x >= 1) blinkAt = t + 1.8f + rnd.nextFloat() * 3.4f;
            else bl = 1 - Math.abs(2 * x - 1);
        }
        boolean red = md.equals("red"), hot = md.equals("hot"), go = md.equals("go"), idle = md.equals("idle");
        float happy = ease("happy", go ? 0.75f : 0, dt, 6);
        float relax = ease("relaxed", idle ? 0.6f : (!red && !hot && !go ? 0.18f : 0), dt, 3);
        boolean hasSur = rig.expr.containsKey("surprised");
        float sur = ease("surprised", red ? 1 : 0, dt, 10);
        float ang = ease("angry", red && !hasSur ? 0.7f : 0, dt, 10);
        float sad = ease("sad", hot ? 0.85f : 0, dt, 4);
        float aa = talk > 0 ? (0.25f + 0.55f * Math.abs(sin(t * 10.5) * sin(t * 6.1 + 1))) : 0;
        float mouth = ease("aa", aa, dt, 22);
        for (float[] a : morph.values()) java.util.Arrays.fill(a, 0);
        mix("happy", happy); mix("relaxed", relax); mix("surprised", sur); mix("angry", ang); mix("sad", sad);
        mix("aa", mouth * (1 - 0.5f * happy));
        mix("blink", bl * (1 - 0.8f * happy));
        RenderableManager rm = engine.getRenderableManager();
        for (Map.Entry<Integer, float[]> e : morph.entrySet()) {
            int ri = rm.getInstance(ent[e.getKey()]);
            if (ri != 0) rm.setMorphWeights(ri, e.getValue(), 0);
        }
    }

    private void mix(String k, float v) {
        if (v < 0.002f) return;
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
                int x = i % w, y = hgt - 1 - i / w; // แถวแรกคือล่างสุดของภาพ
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
