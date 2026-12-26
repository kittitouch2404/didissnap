package com.didissnap.avatar;

/** ควอเทอร์เนียน [x,y,z,w] / เวกเตอร์ แบบสั้น ๆ */
final class Quat {
    static float[] id() { return new float[]{0, 0, 0, 1}; }

    static float[] mul(float[] a, float[] b) {
        return new float[]{
            a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
            a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
            a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
            a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2]};
    }

    static float[] inv(float[] q) { return new float[]{-q[0], -q[1], -q[2], q[3]}; }

    static float[] norm(float[] q) {
        float l = (float) Math.sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]);
        if (l < 1e-8f) return id();
        return new float[]{q[0] / l, q[1] / l, q[2] / l, q[3] / l};
    }

    static float[] axis(float x, float y, float z, float rad) {
        float s = (float) Math.sin(rad / 2);
        return new float[]{x * s, y * s, z * s, (float) Math.cos(rad / 2)};
    }

    /** หมุนรอบแกน X (ก้ม/เงย) → Y (หัน) → Z (เอียง) */
    static float[] euler(float x, float y, float z) {
        return mul(axis(0, 1, 0, y), mul(axis(1, 0, 0, x), axis(0, 0, 1, z)));
    }

    static float[] rot(float[] q, float[] v) {
        float tx = 2 * (q[1] * v[2] - q[2] * v[1]);
        float ty = 2 * (q[2] * v[0] - q[0] * v[2]);
        float tz = 2 * (q[0] * v[1] - q[1] * v[0]);
        return new float[]{
            v[0] + q[3] * tx + q[1] * tz - q[2] * ty,
            v[1] + q[3] * ty + q[2] * tx - q[0] * tz,
            v[2] + q[3] * tz + q[0] * ty - q[1] * tx};
    }

    static float[] vnorm(float[] v) {
        float l = (float) Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
        return l < 1e-8f ? new float[]{0, 1, 0} : new float[]{v[0] / l, v[1] / l, v[2] / l};
    }

    /** การหมุนที่พาทิศ a ไปทิศ b */
    static float[] fromTo(float[] a, float[] b) {
        a = vnorm(a); b = vnorm(b);
        float d = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
        if (d < -0.9999f) return axis(0, 0, 1, (float) Math.PI);
        return norm(new float[]{a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0], 1 + d});
    }

    /** TRS → เมทริกซ์ 4x4 แบบเรียงตามคอลัมน์ */
    static void mat(float[] t, float[] q, float[] s, float[] o) {
        float x = q[0], y = q[1], z = q[2], w = q[3];
        o[0] = (1 - 2 * (y * y + z * z)) * s[0]; o[1] = 2 * (x * y + z * w) * s[0]; o[2] = 2 * (x * z - y * w) * s[0]; o[3] = 0;
        o[4] = 2 * (x * y - z * w) * s[1]; o[5] = (1 - 2 * (x * x + z * z)) * s[1]; o[6] = 2 * (y * z + x * w) * s[1]; o[7] = 0;
        o[8] = 2 * (x * z + y * w) * s[2]; o[9] = 2 * (y * z - x * w) * s[2]; o[10] = (1 - 2 * (x * x + y * y)) * s[2]; o[11] = 0;
        o[12] = t[0]; o[13] = t[1]; o[14] = t[2]; o[15] = 1;
    }
}
