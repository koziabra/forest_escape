#!/usr/bin/env python3
"""Для следов и луж: textures/sole.png (отпечаток подошвы) и baked/wet.bin (карта сырости для игры, те же узоры, что в ground.gdshader).
python3 tools/gen_steps.py   — перезапустить, если менялись textures/grime.png или dirt_n.png"""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as gf, zoom
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
# ---- карта сырости: 3 слоя 256x256
g = Image.open(R + "/textures/grime.png").convert("RGB").resize((256, 256), Image.BOX); n = Image.open(R + "/textures/dirt_n.png").convert("RGB").resize((256, 256), Image.BOX)
g, n = np.asarray(g, float), np.asarray(n, float)
with open(R + "/baked/wet.bin", "wb") as f:
    for a in (g[..., 0], g[..., 1], (n[..., 0] + n[..., 1]) / 2): f.write(np.clip(a.round(), 0, 255).astype(np.uint8).tobytes())
# ---- подошва: левый ботинок, носок внизу картинки (v = 1), поле 0,18 x 0,36 м
W, H = 256, 512; r = np.random.default_rng(3)
x = ((np.arange(W) + .5) / W - .5) * .18; z = ((np.arange(H) + .5) / H - .5) * .36; X, Z = np.meshgrid(x, z)
t = np.clip((Z + .142) / .284, 0, 1)                      # 0 — пятка, 1 — носок
wd = np.interp(t, [0, .04, .12, .25, .42, .55, .70, .82, .92, .97, 1], [0, .021, .033, .035, .030, .036, .047, .047, .037, .024, 0])
cx = np.interp(t, [0, .25, .45, .7, 1], [.002, .002, .004, 0, -.008])
d = np.where((Z > -.142) & (Z < .142), wd - np.abs(X - cx), -.02)                      # расстояние до края
d = gf(d, 2); ins = np.clip(d / .003 + .5, 0, 1); arch = np.exp(-((t - .42) / .075) ** 2)
lug = (np.sin((Z + np.abs(X - cx) * .55) / .019 * 2 * np.pi) > -.25).astype(float) * (np.abs(X - cx) > .0035)      # ёлочка протектора
lug = np.maximum(lug, (d < .0075)); lug = gf(lug * ins, 1.6) * (1 - .75 * arch)
no = lambda s, k: (lambda a: (a - a.mean()) / a.std())(gf(np.random.default_rng(k).standard_normal((H, W)), s, mode="wrap"))
rim = np.exp(-((d + .006) / .006) ** 2) * (1 + .5 * no(9, 1)).clip(.2, 2) * (d < 0)                 # выдавленная наружу грязь
h = -(.45 * ins * (1 - .5 * arch) + .55 * lug) + .55 * rim + .06 * no(2.5, 2) * (ins + rim)
h = gf(h, 1.3); gy, gx = np.gradient(h); k = 5.0
q = np.stack([-gx * k, -gy * k, np.ones_like(h)], -1); q /= np.linalg.norm(q, axis=-1, keepdims=True)
al = np.clip(ins + rim * .75, 0, 1); al = gf(al, 1.0)
o = np.stack([q[..., 0] * .5 + .5, q[..., 1] * .5 + .5, np.clip(lug * (1 + .22 * no(5, 4)), 0, 1), al], -1)
Image.merge("RGBA", [Image.fromarray((o[..., i] * 255).round().astype(np.uint8)).resize((128, 256), Image.BOX) for i in range(4)]).save(R + "/textures/sole.png")
