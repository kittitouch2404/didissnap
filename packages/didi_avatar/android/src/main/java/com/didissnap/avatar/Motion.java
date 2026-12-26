package com.didissnap.avatar;

import org.json.JSONArray;
import org.json.JSONObject;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Map;

/** ไฟล์ท่าทาง .vrma (VRM Animation): อ่านแล้วใส่ให้ตัวละครตัวไหนก็ได้ (คิดเป็นการหมุนเทียบท่าตั้งต้น) */
final class Motion {
    private static final class Track {
        String bone;                    // ชื่อกระดูก (หมุน) · "hips" + pos = เลื่อนสะโพก · "@ชื่อ" = สีหน้า
        boolean pos;
        float[] at, v;
        int mode, w;                    // 0 เส้นตรง 1 ขั้นบันได 2 CUBICSPLINE · จำนวนค่าต่อคีย์
        float[] par, inv;               // หมุนโลกของพ่อ · กลับของค่าเดิม
        float[] rest;
    }

    float dur = 0;
    private float hipsH = 1;
    private final List<Track> tracks = new ArrayList<>();

    int bones() { int c = 0; for (Track t : tracks) if (!t.pos && !t.bone.startsWith("@")) c++; return c; }

    static Motion from(JSONObject j, byte[] bin) throws Exception {
        JSONObject e = j.optJSONObject("extensions");
        e = e == null ? null : e.optJSONObject("VRMC_vrm_animation");
        if (e == null) throw new Exception("ไม่ใช่ไฟล์ท่าทาง .vrma");
        JSONArray an = j.optJSONArray("animations");
        if (an == null || an.length() == 0) throw new Exception("ไฟล์นี้ไม่มีท่าทาง");
        Rig g = Rig.from(j);
        Motion m = new Motion();
        Map<Integer, String> name = new HashMap<>();
        JSONObject hb = e.optJSONObject("humanoid");
        hb = hb == null ? null : hb.optJSONObject("humanBones");
        if (hb != null) for (Iterator<String> it = hb.keys(); it.hasNext(); ) {
            String k = it.next();
            int x = hb.optJSONObject(k) == null ? -1 : hb.optJSONObject(k).optInt("node", -1);
            if (x >= 0 && x < g.n) { name.put(x, k); if (k.equals("hips")) m.hipsH = Math.max(1e-3f, Math.abs(g.wp[x][1])); }
        }
        JSONObject ex = e.optJSONObject("expressions");
        ex = ex == null ? null : ex.optJSONObject("preset");
        if (ex != null) for (Iterator<String> it = ex.keys(); it.hasNext(); ) {
            String k = it.next();
            int x = ex.optJSONObject(k) == null ? -1 : ex.optJSONObject(k).optInt("node", -1);
            if (x >= 0 && x < g.n) name.put(x, "@" + k);
        }
        JSONObject a = an.getJSONObject(0);
        JSONArray ch = a.getJSONArray("channels"), sm = a.getJSONArray("samplers");
        for (int i = 0; i < ch.length(); i++) {
            JSONObject c = ch.getJSONObject(i), tg = c.getJSONObject("target");
            int nd = tg.optInt("node", -1);
            String b = name.get(nd), path = tg.optString("path");
            if (b == null) continue;
            boolean face = b.startsWith("@"), rot = path.equals("rotation"), tr = path.equals("translation");
            if (!(rot && !face) && !(tr && (face || b.equals("hips")))) continue;
            JSONObject s = sm.getJSONObject(c.getInt("sampler"));
            Track t = new Track();
            t.bone = b; t.pos = tr;
            t.w = rot ? 4 : 3;
            t.at = read(j, bin, s.getInt("input"), 1);
            t.v = read(j, bin, s.getInt("output"), t.w);
            String ip = s.optString("interpolation", "LINEAR");
            t.mode = ip.equals("STEP") ? 1 : ip.equals("CUBICSPLINE") ? 2 : 0;
            if (t.at.length == 0 || t.v.length < t.at.length * t.w * (t.mode == 2 ? 3 : 1)) continue;
            t.par = g.parent[nd] < 0 ? Quat.id() : g.wr[g.parent[nd]];
            t.inv = Quat.inv(Quat.norm(g.r[nd]));
            t.rest = g.t[nd];
            m.dur = Math.max(m.dur, t.at[t.at.length - 1]);
            m.tracks.add(t);
        }
        if (m.tracks.isEmpty()) throw new Exception("ไฟล์นี้ไม่มีท่าทาง");
        return m;
    }

    private static float[] read(JSONObject j, byte[] bin, int acc, int w) throws Exception {
        JSONObject a = j.getJSONArray("accessors").getJSONObject(acc);
        int n = a.getInt("count"), ty = a.getInt("componentType"), sz = ty == 5126 ? 4 : ty == 5122 || ty == 5123 ? 2 : 1;
        if (n < 0 || n > 200000 || a.has("sparse") || !a.has("bufferView")) throw new Exception("ไฟล์ท่าทางแบบนี้ยังไม่รองรับ");
        JSONObject v = j.getJSONArray("bufferViews").getJSONObject(a.getInt("bufferView"));
        int at = v.optInt("byteOffset", 0) + a.optInt("byteOffset", 0), st = v.optInt("byteStride", 0);
        if (st == 0) st = sz * w;
        if (at < 0 || n > 0 && at + (long) st * (n - 1) + sz * w > bin.length) throw new Exception("ไฟล์ท่าทางไม่สมบูรณ์");
        ByteBuffer b = ByteBuffer.wrap(bin).order(ByteOrder.LITTLE_ENDIAN);
        float[] o = new float[n * w];
        for (int i = 0; i < n; i++) for (int k = 0; k < w; k++) {
            int p = at + i * st + k * sz;
            float x;
            switch (ty) {
                case 5126: x = b.getFloat(p); break;
                case 5122: x = Math.max(-1, b.getShort(p) / 32767f); break;
                case 5123: x = (b.getShort(p) & 0xFFFF) / 65535f; break;
                case 5120: x = Math.max(-1, b.get(p) / 127f); break;
                default: x = (b.get(p) & 255) / 255f;
            }
            o[i * w + k] = Float.isNaN(x) || Float.isInfinite(x) ? 0 : x;
        }
        return o;
    }

    private static float[] sample(Track t, float x) {
        int n = t.at.length, w = t.w;
        int lo = 0, hi = n - 1;
        if (x <= t.at[0]) hi = 0;
        else if (x >= t.at[n - 1]) lo = n - 1;
        else while (hi - lo > 1) { int m = (lo + hi) >>> 1; if (t.at[m] <= x) lo = m; else hi = m; }
        float[] a = new float[w], b = new float[w];
        int st = t.mode == 2 ? 3 * w : w, of = t.mode == 2 ? w : 0;
        System.arraycopy(t.v, lo * st + of, a, 0, w);
        if (hi <= lo || t.mode == 1) return a;
        System.arraycopy(t.v, hi * st + of, b, 0, w);
        float d = t.at[hi] - t.at[lo], u = d <= 0 ? 0 : (x - t.at[lo]) / d;
        if (t.mode == 2) {
            float u2 = u * u, u3 = u2 * u;
            for (int i = 0; i < w; i++) {
                float ta = t.v[lo * st + 2 * w + i] * d, tb = t.v[hi * st + i] * d;
                a[i] = (2 * u3 - 3 * u2 + 1) * a[i] + (u3 - 2 * u2 + u) * ta + (3 * u2 - 2 * u3) * b[i] + (u3 - u2) * tb;
            }
            return a;
        }
        if (w == 4) return Quat.mix(a, b, u);
        for (int i = 0; i < w; i++) a[i] += (b[i] - a[i]) * u;
        return a;
    }

    void apply(Rig rig, float time, float k, float[][] rot, float[] hip, float full, Map<String, Float> face) {
        float x = dur > 0 ? time % dur : 0;
        // ต้น / ท้ายไฟล์ไม่ต่อกัน → ผสมกลับช่วง 0.35 วิท้าย
        float tail = dur > 1.5f ? Math.max(0, (x - (dur - 0.35f)) / 0.35f) : 0;
        final float f = rig.front;
        for (Track t : tracks) {
            float[] v = sample(t, x);
            if (tail > 0) {
                float[] z = sample(t, 0);
                if (t.w == 4) v = Quat.mix(v, z, tail);
                else for (int i = 0; i < t.w; i++) v[i] += (z[i] - v[i]) * tail;
            }
            if (t.bone.startsWith("@")) {
                String e = t.bone.substring(1);
                float o = face.containsKey(e) ? face.get(e) : 0;
                face.put(e, Math.max(0, Math.min(1, o * (1 - k) + v[0] * k)));
                continue;
            }
            Integer b = rig.bone.get(t.bone);
            if (b == null) continue;
            if (t.pos) {
                float[] d = Quat.rot(t.par, new float[]{v[0] - t.rest[0], v[1] - t.rest[1], v[2] - t.rest[2]});
                float sc = Math.abs(rig.wp[b][1]) / hipsH, lim = full * 0.3f;
                hip[0] = hip[0] * (1 - k) + k * lim(f * d[0] * sc, lim);
                hip[1] = hip[1] * (1 - k) + k * lim(d[1] * sc, full * 0.6f);
                hip[2] = hip[2] * (1 - k) + k * lim(f * d[2] * sc, lim);
                continue;
            }
            float[] q = Quat.norm(Quat.mul(Quat.mul(t.par, Quat.mul(Quat.norm(v), t.inv)), Quat.inv(t.par)));
            q = new float[]{f * q[0], q[1], f * q[2], q[3]};
            rot[b] = rot[b] == null ? Quat.mix(Quat.id(), q, k) : Quat.mix(rot[b], q, k);
        }
    }

    private static float lim(float v, float m) { return Math.max(-m, Math.min(m, v)); }
}
