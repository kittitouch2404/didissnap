#!/usr/bin/env python3
"""
หน้า 9 แบบเคลื่อนไหวเฉพาะฝั่งขวา: จาก GIF -> anime.h (ภาพเต็มจอนิ่ง) + animbg.h (เฉพาะกรอบขวาที่ขยับ ทุกเฟรม)
ฝั่งซ้ายใต้ตัวเลขเป็นภาพนิ่ง (ตัวเลขไม่กะพริบ) กรอบขวา x 172-315, y 4-225 เล่นตาม GIF
คอลัมน์ซ้ายของกรอบค่อย ๆ กลืนเข้าภาพนิ่ง (--fade) รอยต่อจึงไม่เห็นเป็นเส้น
ถ้า GIF เฟรมสุดท้ายไม่ต่อกับเฟรมแรก ใช้ --loop K ผสม K เฟรมท้ายเข้าเฟรมต้น ให้วนลูปเนียน (จำนวนเฟรมลดลง K)

ใช้:
    pip install pillow numpy
    python make_anim_bg.py ภาพ.gif . --cx 0 --cy 0.62 --zoom 1.65 --left-dim 0.45 --loop 6 --preview ดู.gif

ตัวเลือก:
    --cx --cy --zoom   ครอป 4:3 แบบ make_pixel_bg.py (cx 0 = ชิดซ้ายของรูป ตัวละครไปอยู่ขวาจอ)
    --sat --contrast   แต่งสี   |  --left-dim  ฝั่งซ้ายมืดลงให้ตัวเลขอ่านง่าย
    --pad-left 80      เติมขอบซ้าย (สะท้อนภาพ) เมื่อดันตัวละครไปขวาจนสุดรูปแล้วยังไม่พอ
    --fade 22          คอลัมน์ที่กลืนจากภาพนิ่งเข้าภาพเคลื่อนไหว
    --q 85             คุณภาพ JPEG ของกรอบที่ขยับ (ลดลงเพื่อประหยัดแฟลช)
    --frames N         ลดเหลือ N เฟรม (ความยาววนเท่าเดิม fps ลดลงตามสัดส่วน)
"""
import argparse, io, os
import numpy as np
from PIL import Image, ImageEnhance, ImageFilter, ImageSequence

AX, AY, AW, AH = 172, 4, 144, 222          # กรอบที่ขยับ: ขวาของตัวเลข, เหนือจุดบอกหน้า, ไม่ทับขอบจอแดงตอน redline (โค้ดอ่านค่าจาก animbg.h)

ap = argparse.ArgumentParser()
ap.add_argument("gif"); ap.add_argument("outdir", nargs="?", default=".")
ap.add_argument("--cx", type=float, default=0.5); ap.add_argument("--cy", type=float, default=0.5)
ap.add_argument("--zoom", type=float, default=1.0)
ap.add_argument("--sat", type=float, default=1.15); ap.add_argument("--contrast", type=float, default=1.08)
ap.add_argument("--left-dim", type=float, default=0.45)
ap.add_argument("--fade", type=int, default=22)
ap.add_argument("--pad-left", type=int, default=0, help="เติมขอบซ้ายของรูป N px (สะท้อนภาพ) ให้ดันตัวละครไปขวาได้มากขึ้น")
ap.add_argument("--loop", type=int, default=0)
ap.add_argument("--frames", type=int, default=0)
ap.add_argument("--q", type=int, default=85)
ap.add_argument("--still", type=int, default=0, help="ภาพนิ่งฝั่งซ้ายใช้เฟรมที่เท่าไร (หลังผสมลูป)")
ap.add_argument("--preview", default=None)
a = ap.parse_args()
W, H = 320, 240

def proc(im):
    im = im.convert("RGB")
    if a.pad_left > 0:
        P = a.pad_left; src = np.asarray(im); pad = src[:, 1:P + 1][:, ::-1]
        im = Image.fromarray(np.concatenate([pad, src], 1))
    iw, ih = im.size
    cw = min(iw, ih * 4 / 3) / a.zoom; ch = cw * 3 / 4
    l = min(max(a.cx * iw - cw / 2, 0), iw - cw); t = min(max(a.cy * ih - ch / 2, 0), ih - ch)
    im = im.crop((round(l), round(t), round(l + cw), round(t + ch)))
    im = im.filter(ImageFilter.UnsharpMask(radius=2, percent=80, threshold=2)).resize((W, H), Image.LANCZOS)
    im = ImageEnhance.Contrast(ImageEnhance.Color(im).enhance(a.sat)).enhance(a.contrast)
    f = np.asarray(im).astype(np.float32)
    if a.left_dim > 0:
        span = W * 0.55; x = np.arange(W, dtype=np.float32)
        k = 1 - a.left_dim * np.clip(1 - x / span, 0, 1)
        f = f * k[None, :, None]
    return f

g = Image.open(a.gif)
F, durs = [], []
for fr in ImageSequence.Iterator(g):
    durs.append(fr.info.get("duration", 100) or 100); F.append(proc(fr))
fps = 1000.0 / (sum(durs) / len(durs))
K = a.loop
if K > 0:                                                    # ผสม K เฟรมท้ายเข้า K เฟรมต้น: วนลูปต่อกันเนียน
    N = len(F); out = []
    for j in range(N - K):
        if j < K: w = j / K; out.append(F[j] * w + F[N - K + j] * (1 - w))
        else: out.append(F[j])
    F = out
if a.frames and a.frames < len(F):
    n0 = len(F); res = []
    for i in range(a.frames):
        t = i * n0 / a.frames; k = int(t); w = t - k
        res.append(F[k] if w < 1e-6 else F[k] * (1 - w) + F[(k + 1) % n0] * w)
    F = res; fps = fps * a.frames / n0

still = F[a.still % len(F)]
x = np.arange(AW, dtype=np.float32); t = np.clip(x / max(a.fade, 1), 0, 1); wmov = t * t * (3 - 2 * t)   # 0 = ภาพนิ่ง
def band(f):
    s = still[AY:AY + AH, AX:AX + AW]; m = f[AY:AY + AH, AX:AX + AW]
    return np.clip(s * (1 - wmov[None, :, None]) + m * wmov[None, :, None] + 0.5, 0, 255).astype(np.uint8)

def jpeg(arr, q, sub):
    b = io.BytesIO(); Image.fromarray(arr).save(b, "JPEG", quality=q, subsampling=sub, progressive=False, optimize=True); return b.getvalue()
carr = lambda n, d: "const uint8_t %s[] PROGMEM = {%s};\n" % (n, ", ".join("0x%02X" % v for v in d))
sarr = np.clip(still + 0.5, 0, 255).astype(np.uint8)
d0 = jpeg(sarr, 93, 0)
src = os.path.basename(a.gif)
open(os.path.join(a.outdir, "anime.h"), "w", encoding="utf-8").write(
    "// หน้า 9: ภาพเต็มจอ 320x240 (ภาพนิ่งฝั่งซ้าย/ใต้ตัวเลข) สร้างโดย tools/make_anim_bg.py จาก %s\n#pragma once\n#include <Arduino.h>\n" % src
    + carr("anime_jpg", d0) + "const unsigned int anime_jpg_len = %d;\n" % len(d0))
o = ["// หน้า 9: กรอบขวาที่เคลื่อนไหว %dx%d ที่ (%d,%d) %d เฟรม %.1f fps สร้างโดย tools/make_anim_bg.py จาก %s\n#pragma once\n#include <Arduino.h>\n" % (AW, AH, AX, AY, len(F), fps, src),
     "#define ANIM_X %d\n#define ANIM_Y %d\n#define ANIM_W %d\n#define ANIM_H %d\n#define ANIM_FPS %.1ff\n" % (AX, AY, AW, AH, fps)]
names, total, full = [], 0, []
for i, f in enumerate(F):
    bd = band(f); d = jpeg(bd, a.q, 2); total += len(d); names.append("animbg_f%d" % i); o.append(carr(names[-1], d))
    fr = sarr.copy(); fr[AY:AY + AH, AX:AX + AW] = np.asarray(Image.open(io.BytesIO(d)).convert("RGB")); full.append(fr)
o.append("const int N_ANIM_FRAMES = %d;\n" % len(F))
o.append("const uint8_t *const ANIM_JPG[%d] = {%s};\n" % (len(F), ", ".join(names)))
o.append("const unsigned int ANIM_LEN[%d] = {%s};\n" % (len(F), ", ".join("sizeof(%s)" % n for n in names)))
open(os.path.join(a.outdir, "animbg.h"), "w", encoding="utf-8").write("".join(o))
if a.preview:
    pv = [Image.fromarray(f) for f in full]
    pv[0].save(a.preview, save_all=True, append_images=pv[1:], duration=int(round(1000 / fps)), loop=0)
print("frames %d, fps %.1f, anime.h %d B, animbg %d B (avg %d)" % (len(F), fps, len(d0), total, total // len(F)))
