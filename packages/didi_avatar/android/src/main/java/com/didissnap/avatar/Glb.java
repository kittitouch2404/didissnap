package com.didissnap.avatar;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.RandomAccessFile;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.HashSet;
import java.util.Set;

/**
 * เตรียมไฟล์ .vrm / .glb ให้เบาพอสำหรับจอรถ (ทำครั้งเดียว เก็บไว้ใน cache)
 *  - ตั้งชื่อ node ใหม่เป็น n0, n1, ... (ชื่อเดิมเก็บใน extras.o) → หา entity ได้ไม่ซ้ำ
 *  - VRM: ใช้ภาพสีล้วนแบบไม่คิดแสง (หน้าตาอนิเมะ + เบา) · ตัดภาพ normal / metallic ฯลฯ ทิ้ง
 *  - ย่อภาพพื้นผิวไม่เกิน maxTex
 *  - ตรวจของที่ตัวเรนเดอร์รับไม่ได้ก่อน (กันแอปเด้ง)
 */
final class Glb {
    static final class Bad extends Exception { Bad(String m) { super(m); } }

    static final int VER = 3;
    JSONObject json;
    byte[] bin = new byte[0];

    static Glb read(File f) throws Exception {
        long len = f.length();
        if (len > 160L << 20) throw new Bad("ไฟล์ใหญ่เกินไป (" + (len >> 20) + " MB) ใช้ได้ไม่เกิน 160 MB");
        if (len < 20) throw new Bad("ไฟล์ไม่ใช่โมเดล .vrm / .glb");
        Glb g = new Glb();
        try (RandomAccessFile r = new RandomAccessFile(f, "r")) {
            byte[] h = new byte[12];
            r.readFully(h);
            ByteBuffer b = ByteBuffer.wrap(h).order(ByteOrder.LITTLE_ENDIAN);
            if (b.getInt() != 0x46546C67) throw new Bad("ไฟล์ไม่ใช่โมเดล .vrm / .glb");
            if (b.getInt() != 2) throw new Bad("รุ่นไฟล์ glTF ไม่รองรับ");
            while (r.getFilePointer() + 8 <= len) {
                byte[] c = new byte[8];
                r.readFully(c);
                ByteBuffer cb = ByteBuffer.wrap(c).order(ByteOrder.LITTLE_ENDIAN);
                int n = cb.getInt(), type = cb.getInt();
                if (n < 0 || r.getFilePointer() + n > len) throw new Bad("ไฟล์โมเดลไม่สมบูรณ์");
                byte[] d = new byte[n];
                r.readFully(d);
                if (type == 0x4E4F534A) g.json = new JSONObject(new String(d, "UTF-8"));
                else if (type == 0x004E4942 && g.bin.length == 0) g.bin = d;
            }
        }
        if (g.json == null) throw new Bad("ไฟล์โมเดลไม่สมบูรณ์");
        return g;
    }

    boolean isVrm() {
        JSONObject e = json.optJSONObject("extensions");
        return e != null && (e.has("VRM") || e.has("VRMC_vrm"));
    }

    private static boolean has(JSONArray a, String s) {
        if (a != null) for (int i = 0; i < a.length(); i++) if (s.equals(a.optString(i))) return true;
        return false;
    }

    void prepare(int maxTex) throws Exception {
        JSONArray req = json.optJSONArray("extensionsRequired"), used = json.optJSONArray("extensionsUsed");
        if (has(req, "KHR_texture_basisu")) throw new Bad("โมเดลใช้ภาพแบบ KTX2 ยังไม่รองรับ");
        JSONArray bufs = json.optJSONArray("buffers");
        if (bufs != null) for (int i = 0; i < bufs.length(); i++)
            if (bufs.getJSONObject(i).has("uri") && !bufs.getJSONObject(i).getString("uri").startsWith("data:"))
                throw new Bad("ต้องเป็นไฟล์ .vrm / .glb แบบรวมไฟล์เดียว");
        JSONArray skins = json.optJSONArray("skins");
        if (skins != null) for (int i = 0; i < skins.length(); i++) {
            int n = skins.getJSONObject(i).getJSONArray("joints").length();
            if (n > 256) throw new Bad("กระดูกเยอะเกินไป (" + n + " ชิ้น รองรับไม่เกิน 256) · ใน VRoid ลด Bone ของผมก่อนส่งออก");
        }
        JSONArray meshes = json.optJSONArray("meshes");
        if (meshes == null || meshes.length() == 0) throw new Bad("ไฟล์นี้ไม่มีตัวโมเดล");
        for (int i = 0; i < meshes.length(); i++) {
            JSONArray pr = meshes.getJSONObject(i).getJSONArray("primitives");
            for (int k = 0; k < pr.length(); k++) {
                JSONArray t = pr.getJSONObject(k).optJSONArray("targets");
                if (t != null && t.length() > 256) throw new Bad("ท่าทางใบหน้าเยอะเกินไป (" + t.length() + " รองรับไม่เกิน 256)");
            }
        }
        JSONArray nodes = json.optJSONArray("nodes");
        if (nodes != null) for (int i = 0; i < nodes.length(); i++) {
            JSONObject n = nodes.getJSONObject(i);
            JSONObject ex = n.optJSONObject("extras");
            if (ex == null) ex = new JSONObject();
            if (!ex.has("o")) ex.put("o", n.optString("name", ""));
            n.put("extras", ex);
            n.put("name", "n" + i);
        }
        final boolean vrm = isVrm();
        if (vrm) unlit();
        // บีบอัดแบบ meshopt อ้างตำแหน่งในไฟล์เอง → ไม่ย้ายข้อมูล
        if (!has(used, "EXT_meshopt_compression")) shrinkImages(maxTex);
    }

    private void unlit() throws Exception {
        JSONArray m = json.optJSONArray("materials");
        if (m == null) return;
        for (int i = 0; i < m.length(); i++) {
            JSONObject a = m.getJSONObject(i);
            JSONObject old = a.optJSONObject("extensions");
            JSONObject ex = new JSONObject();
            ex.put("KHR_materials_unlit", new JSONObject());
            // การเลื่อน / ย่อภาพของสีหลักอยู่ใน baseColorTexture.extensions (ไม่ถูกตัด)
            a.put("extensions", ex);
            a.remove("normalTexture"); a.remove("occlusionTexture"); a.remove("emissiveTexture"); a.remove("emissiveFactor");
            JSONObject p = a.optJSONObject("pbrMetallicRoughness");
            if (p != null) p.remove("metallicRoughnessTexture");
            // VRM 0: บางตัวไม่ได้ใส่ภาพสีใน pbr → เอาจาก MToon (_MainTex)
            if (p == null || !p.has("baseColorTexture")) {
                JSONObject v = json.getJSONObject("extensions").optJSONObject("VRM");
                JSONArray mp = v == null ? null : v.optJSONArray("materialProperties");
                JSONObject q = mp == null ? null : mp.optJSONObject(i);
                JSONObject tx = q == null ? null : q.optJSONObject("textureProperties");
                if (tx != null && tx.has("_MainTex")) {
                    if (p == null) { p = new JSONObject(); a.put("pbrMetallicRoughness", p); }
                    p.put("baseColorTexture", new JSONObject().put("index", tx.getInt("_MainTex")));
                }
            }
        }
        JSONArray used = json.optJSONArray("extensionsUsed");
        if (used == null) { used = new JSONArray(); json.put("extensionsUsed", used); }
        if (!has(used, "KHR_materials_unlit")) used.put("KHR_materials_unlit");
    }

    /** เก็บเลขภาพที่วัสดุใช้จริง */
    private void texUse(Object o, Set<Integer> out) {
        if (o instanceof JSONObject) {
            JSONObject j = (JSONObject) o;
            java.util.Iterator<String> it = j.keys();
            while (it.hasNext()) {
                String k = it.next();
                Object v = j.opt(k);
                if (k.endsWith("Texture") && v instanceof JSONObject && ((JSONObject) v).has("index")) {
                    JSONArray tx = json.optJSONArray("textures");
                    JSONObject t = tx == null ? null : tx.optJSONObject(((JSONObject) v).optInt("index", -1));
                    if (t != null) {
                        int src = t.optInt("source", -1);
                        JSONObject te = t.optJSONObject("extensions");
                        JSONObject w = te == null ? null : te.optJSONObject("EXT_texture_webp");
                        if (w != null) src = w.optInt("source", src);
                        if (src >= 0) out.add(src);
                    }
                } else texUse(v, out);
            }
        } else if (o instanceof JSONArray) {
            JSONArray a = (JSONArray) o;
            for (int i = 0; i < a.length(); i++) texUse(a.opt(i), out);
        }
    }

    private void shrinkImages(int maxTex) throws Exception {
        JSONArray im = json.optJSONArray("images"), bv = json.optJSONArray("bufferViews");
        if (im == null || bv == null) return;
        Set<Integer> use = new HashSet<>();
        texUse(json.optJSONArray("materials"), use);
        byte[][] rep = new byte[bv.length()][];
        for (int i = 0; i < im.length(); i++) {
            JSONObject g = im.getJSONObject(i);
            int v = g.optInt("bufferView", -1);
            if (v < 0) continue;
            JSONObject b = bv.getJSONObject(v);
            int off = b.optInt("byteOffset", 0), len = b.getInt("byteLength");
            if (b.optInt("buffer", 0) != 0 || off < 0 || len < 0 || off + len > bin.length) throw new Bad("ไฟล์โมเดลไม่สมบูรณ์");
            if (!use.contains(i)) { rep[v] = ONE; g.put("mimeType", "image/png"); continue; }
            BitmapFactory.Options o = new BitmapFactory.Options();
            o.inJustDecodeBounds = true;
            BitmapFactory.decodeByteArray(bin, off, len, o);
            if (o.outWidth <= 0) continue; // อ่านไม่ได้: ปล่อยให้ตัวเรนเดอร์ลองเอง
            String mt = g.optString("mimeType", "");
            boolean ok = mt.equals("image/png") || mt.equals("image/jpeg");
            int sm = 1;
            while (Math.max(o.outWidth, o.outHeight) / sm > maxTex) sm *= 2;
            if (sm == 1 && ok) continue;
            BitmapFactory.Options d = new BitmapFactory.Options();
            d.inSampleSize = sm;
            d.inPremultiplied = false;
            Bitmap bm = BitmapFactory.decodeByteArray(bin, off, len, d);
            if (bm == null) continue;
            ByteArrayOutputStream os = new ByteArrayOutputStream();
            boolean alpha = bm.hasAlpha();
            bm.compress(alpha ? Bitmap.CompressFormat.PNG : Bitmap.CompressFormat.JPEG, 92, os);
            bm.recycle();
            rep[v] = os.toByteArray();
            g.put("mimeType", alpha ? "image/png" : "image/jpeg");
        }
        // ภาพ webp ที่แปลงแล้ว: ชี้ source ปกติ
        JSONArray tx = json.optJSONArray("textures");
        if (tx != null) for (int i = 0; i < tx.length(); i++) {
            JSONObject t = tx.getJSONObject(i), te = t.optJSONObject("extensions");
            JSONObject w = te == null ? null : te.optJSONObject("EXT_texture_webp");
            if (w != null) { t.put("source", w.getInt("source")); te.remove("EXT_texture_webp"); }
        }
        drop("extensionsRequired", "EXT_texture_webp");
        drop("extensionsUsed", "EXT_texture_webp");
        // เรียง bin ใหม่
        ByteArrayOutputStream out = new ByteArrayOutputStream(bin.length);
        for (int i = 0; i < bv.length(); i++) {
            JSONObject b = bv.getJSONObject(i);
            if (b.optInt("buffer", 0) != 0) continue;
            while (out.size() % 8 != 0) out.write(0);
            int at = out.size();
            if (rep[i] != null) {
                out.write(rep[i]);
                b.put("byteLength", rep[i].length);
            } else {
                int off = b.optInt("byteOffset", 0), len = b.getInt("byteLength");
                if (off < 0 || len < 0 || off + len > bin.length) throw new Bad("ไฟล์โมเดลไม่สมบูรณ์");
                out.write(bin, off, len);
            }
            b.put("byteOffset", at);
        }
        while (out.size() % 4 != 0) out.write(0);
        bin = out.toByteArray();
        json.getJSONArray("buffers").getJSONObject(0).put("byteLength", bin.length);
    }

    private void drop(String key, String v) throws Exception {
        JSONArray a = json.optJSONArray(key);
        if (a == null) return;
        JSONArray b = new JSONArray();
        for (int i = 0; i < a.length(); i++) if (!v.equals(a.optString(i))) b.put(a.get(i));
        json.put(key, b);
    }

    void write(File f) throws IOException {
        byte[] j = plain(json.toString()).getBytes("UTF-8");
        int jp = (4 - j.length % 4) % 4, bp = (4 - bin.length % 4) % 4;
        File t = new File(f.getPath() + ".tmp");
        try (FileOutputStream o = new FileOutputStream(t)) {
            ByteBuffer h = ByteBuffer.allocate(20).order(ByteOrder.LITTLE_ENDIAN);
            h.putInt(0x46546C67).putInt(2).putInt(12 + 8 + j.length + jp + 8 + bin.length + bp).putInt(j.length + jp).putInt(0x4E4F534A);
            o.write(h.array());
            o.write(j);
            for (int i = 0; i < jp; i++) o.write(' ');
            ByteBuffer b = ByteBuffer.allocate(8).order(ByteOrder.LITTLE_ENDIAN);
            b.putInt(bin.length + bp).putInt(0x004E4942);
            o.write(b.array());
            o.write(bin);
            for (int i = 0; i < bp; i++) o.write(0);
        }
        if (!t.renameTo(f)) throw new IOException("rename");
    }

    /** PNG 1x1 (แทนภาพที่ไม่ได้ใช้) */
    private static final byte[] ONE = android.util.Base64.decode(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==", android.util.Base64.DEFAULT);

    /** JSONObject ของ Android เขียน "/" เป็น "\\/" — ตัวโหลด glTF ไม่แปลงกลับ (image/png กลายเป็นชนิดที่ไม่รู้จัก) */
    private static String plain(String s) {
        StringBuilder b = new StringBuilder(s.length());
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c == '\\' && i + 1 < s.length()) {
                char n = s.charAt(++i);
                if (n != '/') b.append(c);
                b.append(n);
            } else b.append(c);
        }
        return b.toString();
    }
}
