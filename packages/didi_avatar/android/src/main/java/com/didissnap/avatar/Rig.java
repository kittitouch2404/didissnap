package com.didissnap.avatar;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

/** โครงกระดูก + สีหน้า + เส้นผม อ่านจากส่วนขยาย VRM 0.x / 1.0 */
final class Rig {
    int n;
    int[] parent;
    float[][] t, r, s;       // ค่าเดิมของแต่ละ node
    float[][] wr, wp;        // หมุน / ตำแหน่งในโลก (ท่าตั้งต้น)
    final Map<String, Integer> bone = new HashMap<>();
    /** ชื่อสีหน้า → [node, ลำดับ morph, น้ำหนัก] */
    final Map<String, List<float[]>> expr = new HashMap<>();
    /** สายผม / ผ้า: node ไล่จากโคนไปปลาย */
    final List<int[]> chains = new ArrayList<>();
    boolean vrm;
    /** ทิศหน้าของตัวละคร: +1 = หันไป +Z · -1 = หันไป -Z */
    float front = 1;
    String title = "", author = "";

    static Rig from(JSONObject j) {
        Rig g = new Rig();
        JSONArray nodes = j.optJSONArray("nodes");
        g.n = nodes == null ? 0 : nodes.length();
        g.parent = new int[g.n];
        g.t = new float[g.n][]; g.r = new float[g.n][]; g.s = new float[g.n][];
        g.wr = new float[g.n][]; g.wp = new float[g.n][];
        java.util.Arrays.fill(g.parent, -1);
        List<List<Integer>> kids = new ArrayList<>();
        for (int i = 0; i < g.n; i++) {
            JSONObject o = nodes.optJSONObject(i);
            g.t[i] = vec(o.optJSONArray("translation"), 0, 0, 0);
            g.r[i] = quat(o.optJSONArray("rotation"));
            g.s[i] = vec(o.optJSONArray("scale"), 1, 1, 1);
            JSONArray c = o.optJSONArray("children");
            List<Integer> l = new ArrayList<>();
            if (c != null) for (int k = 0; k < c.length(); k++) {
                int x = c.optInt(k, -1);
                if (x >= 0 && x < g.n) { g.parent[x] = i; l.add(x); }
            }
            kids.add(l);
        }
        for (int i = 0; i < g.n; i++) g.world(i, 0);

        JSONObject ex = j.optJSONObject("extensions");
        JSONObject v0 = ex == null ? null : ex.optJSONObject("VRM"), v1 = ex == null ? null : ex.optJSONObject("VRMC_vrm");
        g.vrm = v0 != null || v1 != null;
        if (v1 != null) g.vrm1(j, v1, ex.optJSONObject("VRMC_springBone"));
        else if (v0 != null) g.vrm0(j, v0, kids, nodes);
        // แขนซ้ายอยู่ฝั่ง +X = หันหน้าไป +Z
        Integer l = g.bone.get("leftUpperArm"), r = g.bone.get("rightUpperArm");
        if (l != null && r != null && g.wp[l][0] < g.wp[r][0]) g.front = -1;
        return g;
    }

    private void world(int i, int depth) {
        if (wr[i] != null) return;
        int p = parent[i];
        if (p < 0 || depth > 200) { wr[i] = Quat.norm(r[i]); wp[i] = t[i].clone(); return; }
        world(p, depth + 1);
        wr[i] = Quat.norm(Quat.mul(wr[p], r[i]));
        float[] d = Quat.rot(wr[p], new float[]{t[i][0] * s[p][0], t[i][1] * s[p][1], t[i][2] * s[p][2]});
        wp[i] = new float[]{wp[p][0] + d[0], wp[p][1] + d[1], wp[p][2] + d[2]};
    }

    private void put(String name, int node, int morph, float w) {
        if (node < 0 || node >= n || morph < 0) return;
        List<float[]> l = expr.get(name);
        if (l == null) expr.put(name, l = new ArrayList<>());
        l.add(new float[]{node, morph, w});
    }

    private void vrm1(JSONObject j, JSONObject v, JSONObject spring) {
        JSONObject meta = v.optJSONObject("meta");
        if (meta != null) {
            title = meta.optString("name", "");
            JSONArray a = meta.optJSONArray("authors");
            author = a == null ? "" : a.optString(0, "");
        }
        JSONObject hb = v.optJSONObject("humanoid");
        hb = hb == null ? null : hb.optJSONObject("humanBones");
        if (hb != null) {
            java.util.Iterator<String> it = hb.keys();
            while (it.hasNext()) {
                String k = it.next();
                JSONObject o = hb.optJSONObject(k);
                int x = o == null ? -1 : o.optInt("node", -1);
                if (x >= 0 && x < n) bone.put(k, x);
            }
        }
        JSONObject e = v.optJSONObject("expressions");
        e = e == null ? null : e.optJSONObject("preset");
        if (e != null) {
            java.util.Iterator<String> it = e.keys();
            while (it.hasNext()) {
                String k = it.next();
                JSONObject o = e.optJSONObject(k);
                JSONArray b = o == null ? null : o.optJSONArray("morphTargetBinds");
                if (b != null) for (int i = 0; i < b.length(); i++) {
                    JSONObject x = b.optJSONObject(i);
                    put(k, x.optInt("node", -1), x.optInt("index", -1), (float) x.optDouble("weight", 1));
                }
            }
        }
        JSONArray sp = spring == null ? null : spring.optJSONArray("springs");
        if (sp != null) for (int i = 0; i < sp.length(); i++) {
            JSONArray jt = sp.optJSONObject(i).optJSONArray("joints");
            if (jt == null) continue;
            List<Integer> c = new ArrayList<>();
            for (int k = 0; k < jt.length(); k++) {
                int x = jt.optJSONObject(k).optInt("node", -1);
                if (x >= 0 && x < n) c.add(x);
            }
            chain(c, j.optJSONArray("nodes"));
        }
    }

    private void vrm0(JSONObject j, JSONObject v, List<List<Integer>> kids, JSONArray nodes) {
        JSONObject meta = v.optJSONObject("meta");
        if (meta != null) { title = meta.optString("title", ""); author = meta.optString("author", ""); }
        JSONObject h = v.optJSONObject("humanoid");
        JSONArray hb = h == null ? null : h.optJSONArray("humanBones");
        if (hb != null) for (int i = 0; i < hb.length(); i++) {
            JSONObject o = hb.optJSONObject(i);
            int x = o.optInt("node", -1);
            // ข้อนิ้วโป้ง VRM 0 เรียกคนละชื่อกับ VRM 1
            String nm = o.optString("bone").replace("ThumbProximal", "ThumbMetacarpal").replace("ThumbIntermediate", "ThumbProximal");
            if (x >= 0 && x < n) bone.put(nm, x);
        }
        JSONObject bm = v.optJSONObject("blendShapeMaster");
        JSONArray gr = bm == null ? null : bm.optJSONArray("blendShapeGroups");
        if (gr != null) for (int i = 0; i < gr.length(); i++) {
            JSONObject o = gr.optJSONObject(i);
            String k = o.optString("presetName", "").toLowerCase(Locale.US);
            if (k.isEmpty() || k.equals("unknown")) k = o.optString("name", "").toLowerCase(Locale.US);
            switch (k) {
                case "joy": k = "happy"; break;
                case "sorrow": k = "sad"; break;
                case "fun": k = "relaxed"; break;
                case "a": k = "aa"; break;
                case "i": k = "ih"; break;
                case "u": k = "ou"; break;
                case "e": k = "ee"; break;
                case "o": k = "oh"; break;
                default: break;
            }
            JSONArray b = o.optJSONArray("binds");
            if (b != null) for (int q = 0; q < b.length(); q++) {
                JSONObject x = b.optJSONObject(q);
                int mesh = x.optInt("mesh", -1);
                for (int nd = 0; nd < n; nd++)
                    if (mesh >= 0 && nodes.optJSONObject(nd).optInt("mesh", -1) == mesh)
                        put(k, nd, x.optInt("index", -1), (float) x.optDouble("weight", 100) / 100f);
            }
        }
        JSONObject sa = v.optJSONObject("secondaryAnimation");
        JSONArray bg = sa == null ? null : sa.optJSONArray("boneGroups");
        if (bg != null) for (int i = 0; i < bg.length(); i++) {
            JSONArray b = bg.optJSONObject(i).optJSONArray("bones");
            if (b != null) for (int k = 0; k < b.length(); k++) {
                int x = b.optInt(k, -1);
                List<Integer> c = new ArrayList<>();
                while (x >= 0 && x < n && c.size() < 12) {
                    c.add(x);
                    x = kids.get(x).isEmpty() ? -1 : kids.get(x).get(0);
                }
                chain(c, nodes);
            }
        }
    }

    private final Set<Integer> inChain = new HashSet<>();

    private void chain(List<Integer> c, JSONArray nodes) {
        if (c.isEmpty() || chains.size() >= 60) return;
        JSONObject ex = nodes.optJSONObject(c.get(0)).optJSONObject("extras");
        String nm = ex == null ? "" : ex.optString("o", "").toLowerCase(Locale.US);
        if (nm.contains("bust") || nm.contains("breast")) return; // ขยับเฉพาะผม / ผ้า / หู / หาง
        List<Integer> k = new ArrayList<>();
        for (int x : c) if (!bone.containsValue(x) && inChain.add(x)) k.add(x);
        if (k.isEmpty()) return;
        int[] a = new int[k.size()];
        for (int i = 0; i < a.length; i++) a[i] = k.get(i);
        chains.add(a);
    }

    private static float[] vec(JSONArray a, float x, float y, float z) {
        return a == null || a.length() < 3 ? new float[]{x, y, z}
            : new float[]{(float) a.optDouble(0), (float) a.optDouble(1), (float) a.optDouble(2)};
    }

    private static float[] quat(JSONArray a) {
        return a == null || a.length() < 4 ? Quat.id()
            : new float[]{(float) a.optDouble(0), (float) a.optDouble(1), (float) a.optDouble(2), (float) a.optDouble(3)};
    }
}
