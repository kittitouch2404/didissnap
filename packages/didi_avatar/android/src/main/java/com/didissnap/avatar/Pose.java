package com.didissnap.avatar;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Random;

/**
 * ท่าทางของตัวละคร VRM: คำนวณล้วน ๆ (ไม่แตะตัวเรนเดอร์ → ทดสอบ / เรนเดอร์ดูท่าบนคอมได้)
 *
 *  พิกัดที่ใช้คิดท่า ("ตัวละครหันหน้าหาเรา"): +X = ซ้ายของตัวละคร (ขวาของจอ) · +Y = บน · +Z = ด้านหน้า
 *  โมเดล VRM 0.x หันไป -Z → แปลงด้วย rig.front ตอนใส่กระดูก
 *  แขน: บอกแค่ตำแหน่งข้อมือ ทิศศอก ทิศนิ้ว ทิศฝ่ามือ แล้วคำนวณข้อต่อเอง (แขนสั้น / ยาวแค่ไหนก็ถึงจุดเดียวกัน)
 */
final class Pose {
    // ---- ค่าที่ป้อนเข้า
    String mood = "ok", act = "", base = "";
    float lean = 0, talk = 0, ax = 0, ay = 0;
    /** เพดานมือ (ไม่ให้หลุดขอบบนของภาพ) */
    float ceil = Float.MAX_VALUE;
    Motion motion;
    float motionW = 0;          // ใช้ท่าจากไฟล์แค่ไหน 0..1

    // ---- ผลลัพธ์
    /** หมุนเพิ่ม (แกนโลก ในท่าตั้งต้น) ของแต่ละ node · null = ไม่ขยับ */
    final float[][] rot;
    /** เลื่อนสะโพก (แกนโลก) */
    final float[] hip = new float[3];
    /** น้ำหนักสีหน้า */
    final Map<String, Float> face = new HashMap<>();

    private final Rig rig;
    private final float f, full, headH;
    private final float[] head = new float[3];
    private final Arm[] arms = new Arm[2];             // 0 = ซ้าย (+X) · 1 = ขวา (-X)
    private final Random rnd = new Random(5);
    private final float[][] chA;
    private final float[] chP;
    float t = 0;
    private float actT = 0, blinkAt = 2.5f, leanS = 0, leanV = 0, prevYaw = 0, prevLean = 0, motionT = 0;
    private String prevAct = "";

    // ลำตัว / หัว / หน้า (องศา หรือ 0..1)
    private static final int PIT = 0, YAW = 1, ROL = 2, HP = 3, HY = 4, HR = 5, EYE = 6, HAPPY = 7, SAD = 8, SUR = 9, RELAX = 10, HOP = 11, SHUFFLE = 12, NB = 13;
    private final float[] b = new float[NB], bv = new float[NB], bt = new float[NB];
    /** ลูกเล่นสั่นของหัว / ตัว (ไวกว่า ไม่ผ่านสปริง) */
    private final float[] q = new float[NB], qt = new float[NB];

    Pose(Rig r, float top, float bot) {
        rig = r;
        f = r.front;
        full = Math.max(1e-3f, top - bot);
        rot = new float[r.n][];
        Integer hb = r.bone.get("head");
        float[] hp = hb == null ? new float[]{0, top - full * 0.15f, 0} : r.wp[hb];
        head[0] = f * hp[0]; head[1] = hp[1]; head[2] = f * hp[2];
        headH = Math.min(Math.max(top - hp[1], full * 0.1f), full * 0.2f);
        for (int i = 0; i < 2; i++) arms[i] = Arm.of(this, i);
        chA = new float[r.chains.size()][4];
        chP = new float[r.chains.size()];
        for (int i = 0; i < chP.length; i++) chP[i] = rnd.nextFloat() * 6.28f;
    }

    boolean hasArms() { return arms[0] != null && arms[1] != null; }

    /** โลก ↔ พิกัดที่ใช้คิดท่า (หมุน 180° รอบแกนตั้ง ทำซ้ำ = กลับที่เดิม) */
    private float[] cv(float[] v) { return new float[]{f * v[0], v[1], f * v[2]}; }
    private float[] cq(float[] v) { return new float[]{f * v[0], v[1], f * v[2], v[3]}; }

    // ------------------------------------------------------------------ แขน
    static final class Arm {
        // เป้า: ข้อมือ (หน่วย = ความยาวแขน นับจากไหล่ · x + = ออกข้างตัว) · ทิศศอก · ทิศนิ้ว · ทิศฝ่ามือ · กำมือ · ชี้นิ้ว
        static final int T = 0, P = 3, H = 6, N = 9, C = 12, I = 13, LEN = 14;
        final float[] cur = new float[LEN], vel = new float[LEN], tg = new float[LEN], osc = new float[LEN], oscT = new float[LEN];
        int up, lo, hand = -1;
        float sg, a, bb, reach, handLen;
        float[] ru, rl, rh, sh;                       // ทิศเดิมของต้นแขน / ปลายแขน / มือ · ตำแหน่งไหล่
        int th0 = -1, th1 = -1;
        float[] rt;                                   // นิ้วโป้ง: โคน / ข้อกลาง / ทิศเดิม
        /** ข้อนิ้ว: [node, น้ำหนักการงอ, เป็นนิ้วชี้] */
        final List<float[]> fing = new ArrayList<>();

        static Arm of(Pose p, int side) {
            String s = side == 0 ? "left" : "right";
            Rig r = p.rig;
            Integer u = r.bone.get(s + "UpperArm"), l = r.bone.get(s + "LowerArm"), h = r.bone.get(s + "Hand");
            if (u == null || l == null || h == null) return null;
            Arm m = new Arm();
            m.up = u; m.lo = l; m.hand = h;
            m.sg = side == 0 ? 1 : -1;
            float[] A = p.cv(r.wp[u]), B = p.cv(r.wp[l]), C = p.cv(r.wp[h]);
            m.sh = A;
            float[] d1 = Quat.sub(B, A), d2 = Quat.sub(C, B);
            m.a = Quat.len(d1); m.bb = Quat.len(d2);
            if (m.a < 1e-5f || m.bb < 1e-5f) return null;
            m.reach = m.a + m.bb;
            m.ru = Quat.vnorm(d1); m.rl = Quat.vnorm(d2);
            Integer mid = r.bone.get(s + "MiddleDistal"), mp = r.bone.get(s + "MiddleProximal");
            Integer tip = mid != null ? mid : mp;
            float[] fd = tip == null ? null : Quat.sub(p.cv(r.wp[tip]), C);
            m.rh = fd == null || Quat.len(fd) < 1e-5f ? m.rl : Quat.vnorm(fd);
            m.handLen = fd == null ? m.bb * 0.7f : Quat.len(fd) * (mid != null ? 1.25f : 2.2f);
            String[] nm = {"Index", "Middle", "Ring", "Little"}, sg = {"Proximal", "Intermediate", "Distal"};
            for (int i = 0; i < 4; i++) for (int k = 0; k < 3; k++) {
                Integer x = r.bone.get(s + nm[i] + sg[k]);
                if (x != null) m.fing.add(new float[]{x, k == 0 ? 1.35f : k == 1 ? 1.6f : 1.0f, i == 0 ? 1 : 0});
            }
            Integer t0 = r.bone.get(s + "ThumbMetacarpal"), t1 = r.bone.get(s + "ThumbProximal");
            if (t0 != null && t1 != null) {
                float[] td = Quat.sub(p.cv(r.wp[t1]), p.cv(r.wp[t0]));
                if (Quat.len(td) > 1e-6f) { m.th0 = t0; m.th1 = t1; m.rt = Quat.vnorm(td); }
            }
            m.rest();
            System.arraycopy(m.tg, 0, m.cur, 0, LEN);
            return m;
        }

        void set(float tx, float ty, float tz, float px, float py, float pz, float hx, float hy, float hz, float nx, float ny, float nz, float curl) {
            float[] v = {tx, ty, tz, px, py, pz, hx, hy, hz, nx, ny, nz, curl, 0};
            System.arraycopy(v, 0, tg, 0, LEN);
        }

        void rest() { set(.23f, -.945f, .10f, .25f, 0, -1, .03f, -1, .10f, -1, 0, .15f, .22f); }

        /** ข้อมือ = จุดในพิกัดคิดท่า (เช่น ใกล้หน้า) แทนการนับจากไหล่ */
        void at(float x, float y, float z) {
            tg[0] = sg * (x - sh[0]) / reach; tg[1] = (y - sh[1]) / reach; tg[2] = (z - sh[2]) / reach;
        }
    }

    // ------------------------------------------------------------------ เลือกเป้าตามท่า
    private static float s(double x) { return (float) Math.sin(x); }

    private void wheel(Arm m) {
        if (m == null) return;
        // หมุนพวงมาลัยซ้ายขวาเบา ๆ
        float w = 0.16f * s(t * 0.55) + 0.09f * s(t * 1.27 + 1);
        m.set(.04f, -.20f + m.sg * w * 0.55f, .66f, .55f, -1, 0, -.35f, .75f, .50f, -.55f, -.20f, .80f, .85f);
    }

    private void targets() {
        final Arm L = arms[0], R = arms[1];
        final boolean arm = hasArms();
        Arrays.fill(bt, 0);
        Arrays.fill(qt, 0);
        final float x = actT;
        if (arm) {
            Arrays.fill(L.oscT, 0); Arrays.fill(R.oscT, 0);
            if (base.equals("wheel")) { wheel(L); wheel(R); } else { L.rest(); R.rest(); }
        }
        final float hh = headH, hx = head[0], hy = head[1], hz = head[2];
        switch (act) {
            case "punch":            // ชูหมัด ลุย!
                if (arm) {
                    R.set(.24f, .12f, .32f, .55f, -1, .1f, -.05f, 1, .12f, -.6f, 0, .8f, 1);
                    R.oscT[1] = 0.10f * s(x * 13);
                    if (!base.equals("wheel")) L.set(.05f, -.42f, .45f, .6f, -1, -.2f, -.3f, .5f, .8f, -1, 0, .1f, 1);
                }
                bt[HAPPY] = .8f; bt[PIT] = -3; qt[HP] = 2.5f * s(x * 13);
                break;
            case "stop":             // ยกมือห้าม + ส่ายหน้า
                if (arm) {
                    R.set(.12f, .08f, .72f, .7f, -1, 0, 0, 1, .10f, 0, .05f, 1, .04f);
                    R.oscT[0] = 0.07f * s(x * 15);
                    if (!base.equals("wheel")) L.set(-.02f, .02f, .70f, .7f, -1, 0, 0, 1, .10f, 0, .05f, 1, .04f);
                }
                bt[SUR] = .75f; bt[HP] = 2; qt[HY] = 15 * s(x * 13);
                break;
            case "fan":              // ร้อน! เอามือพัด
                if (arm) {
                    R.set(0, 0, 0, .9f, -1, .1f, -.55f, .80f, .15f, -.15f, .1f, -1, .06f);
                    R.at(hx - hh * 0.66f, hy - hh * 0.22f, hz + hh * 0.85f);
                    R.oscT[8] = 0.75f * s(x * 19); R.oscT[2] = 0.07f * s(x * 19);
                    if (!base.equals("wheel")) L.set(.05f, -.66f, .42f, .8f, -.4f, -.6f, -.8f, -.2f, .6f, -1, 0, -.1f, .3f);
                }
                bt[SAD] = .7f; bt[HP] = -5; bt[HR] = 4; qt[HR] = 2 * s(x * 3);
                break;
            case "wipe": {           // ปาดเหงื่อที่หน้าผาก
                float u = (x % 2.6f) / 2.6f, sw = u < .25f ? 0 : u < .7f ? (u - .25f) / .45f : 1;
                sw = sw * sw * (3 - 2 * sw);
                if (arm) {
                    R.set(0, 0, 0, 1, -.7f, .5f, .95f, .12f, .05f, -.1f, 0, -1, .12f);
                    R.tg[6] = -.95f;
                    // มือลากจากกลางหน้าผากออกข้างขมับ
                    R.at(hx - hh * (0.52f + 0.42f * sw), hy + hh * 0.27f, hz + hh * (0.72f - 0.22f * sw));
                }
                bt[SAD] = .6f; bt[HP] = 5; bt[HR] = -5; bt[EYE] = u > .2f && u < .75f ? .75f : .15f;
                break;
            }
            case "point": {          // ชี้ไปที่ช่องที่ผิดปกติ
                Arm m = ax >= 0 ? L : R, o = ax >= 0 ? R : L;
                if (arm) {
                    float[] d = Quat.vnorm(new float[]{Math.abs(ax) + .12f, ay * .8f, .38f});
                    float k = .90f + .04f * s(x * 7);
                    m.set(d[0] * k, d[1] * k, d[2] * k, .1f, -1, -.4f, d[0], d[1], d[2], -.15f, -1, 0, .95f);
                    m.tg[Arm.I] = 1;
                    if (!base.equals("wheel")) o.set(.20f, -.60f, .10f, 1, 0, -.5f, -.75f, -.45f, .45f, -1, 0, -.1f, .35f);
                }
                // มองช่องนั้นก่อน แล้วหันกลับมามองเรา
                bt[HY] = (x % 3.2f) < 1.7f ? ax * 30 : ax * 5; bt[HP] = -ay * 8; bt[YAW] = ax * 7; bt[SUR] = .3f;
                break;
            }
            case "wave":             // โบกมือ
            case "bye":
                if (arm) {
                    R.set(.34f, .16f, .30f, .7f, -1, 0, .12f, 1, .10f, 0, 0, 1, .04f);
                    float w = s(x * (act.equals("bye") ? 9 : 12));
                    R.oscT[0] = 0.10f * w; R.oscT[6] = 0.42f * w;
                }
                bt[HAPPY] = act.equals("bye") ? .6f : .85f; bt[HR] = 6; bt[ROL] = 2; qt[HR] = 2.5f * s(x * 6);
                if (act.equals("bye") && x > 1.8f) { bt[PIT] = 9; bt[HP] = 10; }
                break;
            case "stretch": {        // บิดขี้เกียจ: ประสานมือหลังหัว
                if (arm) for (Arm m : arms) {
                    m.set(0, 0, 0, 1, .25f, .1f, -.75f, .45f, -.35f, -.3f, 0, .9f, .25f);
                    m.at(hx + m.sg * hh * .66f, hy + hh * .20f, hz - hh * .42f);
                }
                bt[PIT] = -6; bt[HP] = -7; bt[ROL] = 8 * s(x * 1.7); bt[EYE] = x < 2.6f ? .95f : 0; bt[RELAX] = .6f;
                break;
            }
            case "hip":              // เท้าเอว
                if (arm) for (Arm m : arms) m.set(.20f, -.60f, .06f, 1, 0, -.45f, -.70f, -.45f, .50f, -1, 0, -.15f, .35f);
                bt[HR] = 5; bt[ROL] = 2.5f; bt[HAPPY] = .35f; bt[YAW] = 5;
                break;
            case "look": {           // มองซ้ายขวา
                float u = x % 5;
                bt[HY] = u < 2 ? 32 : u < 4 ? -32 : 0; bt[YAW] = bt[HY] * .22f; bt[HP] = -3;
                break;
            }
            case "tilt":             // เอียงคอคิด เอานิ้วแตะคาง
                if (arm) {
                    R.set(0, 0, 0, .5f, -1, .2f, -.25f, .95f, .10f, -.35f, 0, -1, .85f);
                    R.tg[Arm.I] = 1;
                    R.at(hx - hh * .34f, hy - hh * .42f, hz + hh * .62f);
                    L.set(-.42f, -.52f, .40f, .8f, -.8f, .1f, -.95f, .15f, .15f, 0, .4f, -1, .25f);
                }
                bt[HR] = 9; bt[HP] = -4; bt[HY] = 8; bt[RELAX] = .3f;
                break;
            case "nap":              // ง่วง → หลับ หัวค่อย ๆ ตก
            {
                float k = Math.min(1, x / 5), n = x % 7;
                bt[EYE] = x < 2 ? .55f + .3f * s(x * 3) : 1;
                bt[HP] = 6 + 15 * k + (n > 5.4f && n < 5.9f ? -9 : 0); bt[HR] = 8 * k; bt[PIT] = 5 * k; bt[RELAX] = .4f;
                break;
            }
            case "wake":             // สะดุ้งตื่น
                if (arm) for (Arm m : arms) m.set(.30f, -.40f, .50f, .9f, -.6f, -.4f, .1f, .55f, .8f, -.1f, -.4f, 1, .05f);
                bt[SUR] = 1; bt[HP] = -8; bt[PIT] = -7; bt[HOP] = x < .22f ? .035f : 0; qt[HY] = x < .7f ? 6 * s(x * 30) : 0;
                break;
            case "pat":              // แตะหัว: หลับตายิ้ม
                if (arm) for (Arm m : arms) m.set(-.08f, -.20f, .46f, .9f, -.7f, -.2f, -.45f, .85f, .10f, -.5f, 0, -1, .45f);
                bt[HAPPY] = 1; bt[HP] = 7; bt[HR] = 5; qt[HR] = 5 * s(x * 6); qt[ROL] = 1.6f * s(x * 6);
                break;
            case "talk":             // พูดพร้อมผายมือสลับข้าง
                if (arm) {
                    float w = s(x * 1.25);
                    Arm m = w >= 0 || base.equals("wheel") ? R : L;
                    m.set(.30f, -.38f, .42f, .7f, -1, -.4f, .75f, .30f, .7f, -.15f, .95f, -.25f, .12f);
                    m.oscT[1] = .06f * s(x * 5.2); m.oscT[0] = .05f * s(x * 3.1);
                }
                bt[HAPPY] = .25f; bt[HY] = 4 * s(x * .9); qt[HP] = 3 * s(x * 5.2);
                break;
            case "cheer": {          // ดีใจ กระโดดชูมือ
                if (arm) for (Arm m : arms) {
                    m.set(.42f, .45f, .22f, .9f, -.7f, .1f, .12f, 1, .05f, -.2f, 0, 1, 1);
                    m.oscT[1] = .06f * s(x * 14);
                }
                bt[HAPPY] = 1; bt[PIT] = -3; qt[HOP] = .034f * Math.abs(s(x * 7)); qt[HR] = 3 * s(x * 7);
                break;
            }
            case "dance":            // โยกตามจังหวะ (ท่าติดเครื่อง ใช้ตอนยังไม่ใส่ไฟล์ท่า)
                if (arm) for (Arm m : arms) {
                    float w = s(x * 6.3) * m.sg;
                    m.set(.10f, -.42f, .46f, .8f, -1, -.2f, -.15f, .8f, .5f, -.7f, 0, .4f, .9f);
                    m.oscT[1] = .16f * w; m.oscT[2] = .06f * w;
                }
                bt[HAPPY] = .7f; qt[ROL] = 5 * s(x * 3.15); qt[HR] = -5 * s(x * 3.15); qt[HOP] = .014f * Math.abs(s(x * 6.3)); qt[SHUFFLE] = .02f * s(x * 3.15); qt[HP] = 3 * s(x * 6.3);
                break;
            default:
                break;
        }
        if (arm) for (Arm m : arms) {
            // มือไม่หลุดขอบบนของภาพ
            float hiY = m.tg[1] * m.reach + m.sh[1] + Math.max(0, m.tg[7]) * m.handLen;
            if (hiY > ceil) m.tg[1] -= (hiY - ceil) / m.reach;
        }
    }

    // ------------------------------------------------------------------ เดินเวลา
    /** สปริงหน่วงพอดี: เริ่มนุ่ม จบนุ่ม ไม่กระตุกตอนเปลี่ยนท่า */
    private static void spring(float[] c, float[] v, float[] to, float w, float dt) {
        // แบ่งก้าวย่อย: จอที่วาดได้ช้า (dt ใหญ่) ก็ไม่แกว่ง
        int n = Math.max(1, (int) Math.ceil(dt / 0.02f));
        float h = dt / n;
        for (int k = 0; k < n; k++) for (int i = 0; i < c.length; i++) {
            v[i] += ((to[i] - c[i]) * w * w - 2 * w * v[i]) * h;
            c[i] += v[i] * h;
        }
    }

    private static void ease(float[] c, float[] to, float k, float dt) {
        float a = 1 - (float) Math.exp(-dt * k);
        for (int i = 0; i < c.length; i++) c[i] += (to[i] - c[i]) * a;
    }

    void step(float dt) {
        t += dt;
        if (!act.equals(prevAct)) { prevAct = act; actT = 0; } else actT += dt;
        targets();
        spring(b, bv, bt, 7.5f, dt);
        ease(q, qt, 26, dt);
        if (hasArms()) for (Arm m : arms) { spring(m.cur, m.vel, m.tg, 8.5f, dt); ease(m.osc, m.oscT, 26, dt); }

        Arrays.fill(rot, null);
        final float d2r = 0.0174533f;
        if (hasArms()) for (Arm m : arms) arm(m);
        // ---- ลำตัว + หัว
        int sub = Math.max(1, (int) Math.ceil(dt / 0.03f));
        for (int i = 0; i < sub; i++) { float h = dt / sub; leanV += ((lean - leanS) * 40 - leanV * 7) * h; leanS += leanV * h; }
        final float nap = b[EYE] > .5f && act.equals("nap") ? 1 : 0;
        float breath = s(t * (nap > 0 ? 1.15 : 1.75)) * (nap > 0 ? 1.6f : 1);
        float leanDeg = -leanS * (act.equals("punch") ? 15 : 11);
        boolean calm = act.isEmpty() || act.equals("talk");
        float free = calm ? 1 : 0.35f;                             // ขยับหัวเล่นเอง: เบาลงระหว่างทำท่า
        float yaw = (6 * s(t * 0.37) + 3 * s(t * 0.83 + 1)) * free, nod = 2.2f * s(t * 0.53) * free, roll = 2.4f * s(t * 0.41 + 2) * free, shy = 0;
        if (mood.equals("red")) { yaw += s(t * 31) * 1.6f; nod += s(t * 27) * 1.2f; }
        if (mood.equals("hot")) { shy = 9; roll += 3 * s(t * 1.3); }
        if (mood.equals("idle") && calm) { yaw *= 1.5f; roll *= 1.6f; }
        float pit = leanDeg + b[PIT] + q[PIT], tw = b[YAW] + q[YAW], ro = b[ROL] + q[ROL];
        float hp = nod + shy + b[HP] + q[HP], hya = yaw + b[HY] + q[HY], hro = roll + b[HR] + q[HR];
        add("spine", pit * 0.5f + 0.5f * breath, tw * 0.5f, ro * 0.5f + 0.6f * s(t * 0.6));
        add("chest", pit * 0.5f - 1.2f * breath, tw * 0.5f + yaw * 0.12f, ro * 0.5f);
        add("neck", -leanDeg * 0.4f + hp * 0.4f, hya * 0.35f, hro * 0.4f);
        add("head", -leanDeg * 0.3f + hp * 0.6f, hya * 0.65f, hro * 0.6f);
        hip[0] = f * (b[SHUFFLE] + q[SHUFFLE]) * full; hip[1] = Math.max(0, b[HOP] + q[HOP]) * full; hip[2] = 0;

        // ---- ท่าจากไฟล์ (.vrma) ทับ
        motionW = Math.max(0, Math.min(1, motionW + ((motion != null && act.equals("motion") ? 1 : 0) - motionW) * Math.min(1, dt * 4)));
        face(dt);
        if (motion != null && motionW > 0.004f) {
            motionT = act.equals("motion") ? motionT + dt : motionT;
            motion.apply(rig, motionT, motionW, rot, hip, full, face);
        } else motionT = 0;
        hair(dt, (hya + tw) * d2r);
    }

    private void add(String bone, float x, float y, float z) {
        Integer i = rig.bone.get(bone);
        if (i != null) turn(i, cq(Quat.euler(x * 0.0174533f, y * 0.0174533f, z * 0.0174533f)));
    }

    private void turn(int i, float[] w) { rot[i] = rot[i] == null ? w : Quat.mul(w, rot[i]); }

    private void arm(Arm m) {
        float[] c = new float[Arm.LEN];
        for (int i = 0; i < c.length; i++) c[i] = m.cur[i] + m.osc[i];
        final float g = m.sg, a = m.a, bb = m.bb;
        float[] T = {g * c[0] * m.reach, c[1] * m.reach, c[2] * m.reach}, dir = Quat.vnorm(T);
        float d = Math.max(Math.abs(a - bb) + 0.12f * m.reach, Math.min(0.992f * m.reach, Quat.len(T)));
        float[] pole = {g * c[3], c[4], c[5]};
        float k = Quat.dot(pole, dir);
        float[] pp = Quat.vnorm(new float[]{pole[0] - k * dir[0], pole[1] - k * dir[1], pole[2] - k * dir[2]});
        float ca = Math.max(-1, Math.min(1, (a * a + d * d - bb * bb) / (2 * a * d))), sa = (float) Math.sqrt(1 - ca * ca);
        float[] U = {dir[0] * ca + pp[0] * sa, dir[1] * ca + pp[1] * sa, dir[2] * ca + pp[2] * sa};
        float[] Lo = Quat.vnorm(new float[]{dir[0] * d - U[0] * a, dir[1] * d - U[1] * a, dir[2] * d - U[2] * a});
        float[] uq = Quat.fromTo(m.ru, U), ui = Quat.inv(uq);
        float[] w = Quat.mul(uq, Quat.fromTo(m.rl, Quat.rot(ui, Lo)));       // ปลายแขน (ยังไม่บิด)
        // มือ: ทิศนิ้ว (งอข้อมือไม่เกินธรรมชาติ) + ทิศฝ่ามือ
        float[] H = Quat.vnorm(new float[]{g * c[6], c[7], c[8]});
        H = Quat.vnorm(new float[]{H[0] * .62f + Lo[0] * .38f, H[1] * .62f + Lo[1] * .38f, H[2] * .62f + Lo[2] * .38f});
        float[] N = {g * c[9], c[10], c[11]};
        float[] hq = Quat.mul(Quat.frame(H, N), Quat.inv(Quat.frame(m.rh, new float[]{0, -1, 0})));
        // บิดปลายแขนครึ่งหนึ่งของที่มือต้องบิด (ข้อมือไม่ขอด)
        float[] rel = Quat.mul(hq, Quat.inv(Quat.mul(Quat.fromTo(Quat.rot(w, m.rh), H), w)));
        if (rel[3] < 0) for (int i = 0; i < 4; i++) rel[i] = -rel[i];
        float tw = 2 * (float) Math.atan2(Quat.dot(rel, H), rel[3]);
        w = Quat.mul(Quat.axis(Lo[0], Lo[1], Lo[2], tw * 0.55f), w);
        rot[m.up] = cq(uq);
        rot[m.lo] = cq(Quat.mul(ui, w));
        rot[m.hand] = cq(Quat.norm(Quat.mul(Quat.inv(w), hq)));
        // นิ้ว: งอรอบแกนที่ตั้งฉากกับนิ้วและฝ่ามือในท่าตั้งต้น
        float curl = Math.max(0, Math.min(1, c[Arm.C])), idx = curl * (1 - Math.max(0, Math.min(1, c[Arm.I])));
        float[] ax = Quat.vnorm(Quat.cross(m.rh, new float[]{0, -1, 0}));
        // นิ้วโป้ง: พับทับนิ้วอื่นตอนกำมือ
        if (m.th0 >= 0) {
            float[] r0 = Quat.fromTo(m.rt, new float[]{g * .62f, -.62f, .48f});
            rot[m.th0] = cq(Quat.mix(Quat.id(), r0, curl));
            float[] tx = Quat.vnorm(Quat.cross(m.rt, new float[]{0, -.45f, -1}));
            rot[m.th1] = cq(Quat.axis(tx[0], tx[1], tx[2], .95f * curl));
        }
        for (float[] n : m.fing) {
            float an = (n[2] > 0 ? idx : curl) * n[1];
            rot[(int) n[0]] = cq(Quat.axis(ax[0], ax[1], ax[2], an));
        }
    }

    /** ผม / ผ้า: แกว่งเบา ๆ + เหวี่ยงตามการหันหัว การเอน และการกระโดด */
    private void hair(float dt, float yaw) {
        float vy = dt > 0 ? (yaw - prevYaw) / dt : 0, vl = dt > 0 ? (leanS - prevLean) / dt : 0;
        vy = Math.max(-6, Math.min(6, vy));
        prevYaw = yaw; prevLean = leanS;
        int sub = Math.max(1, (int) Math.ceil(dt / 0.025f));
        float h = dt / sub, hop = hip[1] / full;
        for (int i = 0; i < chA.length; i++) {
            float[] a = chA[i];                                    // มุมหน้าหลัง, ความเร็ว, มุมซ้ายขวา, ความเร็ว
            float tx = -f * (vl * 0.10f + leanS * 0.12f + hop * 3), tz = -vy * 0.10f;
            for (int k = 0; k < sub; k++) {
                a[1] += ((tx - a[0]) * 55 - a[1] * 5) * h; a[0] += a[1] * h;
                a[3] += ((tz - a[2]) * 55 - a[3] * 5) * h; a[2] += a[3] * h;
            }
            a[0] = Math.max(-0.5f, Math.min(0.5f, a[0])); a[2] = Math.max(-0.5f, Math.min(0.5f, a[2]));
            int[] c = rig.chains.get(i);
            for (int k = 0; k < c.length; k++) {
                float g = k == 0 ? 0.35f : 0.7f;
                turn(c[k], Quat.euler(g * a[0] + 0.012f * s(t * 1.9 + chP[i] - k * 0.7), 0, g * a[2] + 0.014f * s(t * 1.4 + chP[i] * 1.7 - k * 0.7)));
            }
        }
    }

    // ------------------------------------------------------------------ สีหน้า
    private final Map<String, Float> ex = new HashMap<>();

    private float to(String k, float v, float dt, float speed) {
        Float o = ex.get(k);
        float a = o == null ? 0 : o;
        a += (v - a) * Math.min(1, dt * speed);
        ex.put(k, a);
        return a;
    }

    private void put(String k, float v) { if (v > 0.002f) face.put(k, Math.min(1, v)); }

    private void face(float dt) {
        face.clear();
        float bl = 0;
        if (t > blinkAt) {
            float x = (t - blinkAt) / 0.18f;
            if (x >= 1) blinkAt = t + 1.8f + rnd.nextFloat() * 3.4f;
            else bl = 1 - Math.abs(2 * x - 1);
        }
        boolean red = mood.equals("red"), hot = mood.equals("hot"), go = mood.equals("go"), idle = mood.equals("idle"), asleep = act.equals("nap");
        float eyes = Math.max(0, Math.min(1, b[EYE]));
        float happy = to("happy", Math.max(go ? 0.75f : 0, bt[HAPPY]), dt, 6);
        float relax = to("relaxed", Math.max(bt[RELAX], bt[HAPPY] > .3f ? 0 : idle ? 0.6f : (!red && !hot && !go ? 0.18f : 0)), dt, 3);
        boolean hasSur = rig.expr.containsKey("surprised");
        float sur = to("surprised", Math.max(red ? 1 : 0, bt[SUR]), dt, 10);
        float ang = to("angry", red && !hasSur ? 0.7f : 0, dt, 10);
        float sad = to("sad", Math.max(hot ? 0.85f : 0, bt[SAD]), dt, 4);
        float aa = talk > 0 ? (0.25f + 0.55f * Math.abs(s(t * 10.5) * s(t * 6.1 + 1))) : act.equals("stretch") && actT < 2.4f ? 0.45f : 0;
        float mouth = to("aa", aa, dt, 22);
        // สีหน้าที่ปิดตาอยู่แล้ว (ยิ้มตาหยี) ห้ามซ้อนกับหลับตา → เปลือกตาทะลุ
        float shut = Math.max(bl * (1 - eyes), eyes);
        if (asleep) relax *= 1 - eyes;
        put("happy", happy * (1 - 0.7f * eyes)); put("relaxed", relax * (1 - 0.7f * eyes)); put("surprised", sur * (1 - eyes)); put("angry", ang); put("sad", sad * (1 - .5f * eyes));
        put("aa", mouth * (1 - 0.5f * happy));
        put("blink", shut * (1 - 0.8f * happy) * (1 - 0.5f * relax));
    }
}
