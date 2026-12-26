#!/usr/bin/env python3
"""Генерация всех фактур игры. Запуск: python3 tools/gen_textures.py [имя ...]
Каждая фактура = NAME.png (цвет) + NAME_n.png (RG — нормаль, B — шероховатость). Всё бесшовное."""
import sys, os, zlib
import numpy as np
from multiprocessing import Pool
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter as gf, map_coordinates

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")

def noise(h, w, seed, beta=1.8, ax=1.0, ay=1.0, lo=0.0):
    """Бесшовный спектральный шум 0..1. ax/ay>1 — вытянуть вдоль x/y."""
    r = np.random.default_rng(seed)
    fy = np.fft.fftfreq(h)[:, None] * h * ay; fx = np.fft.rfftfreq(w)[None] * w * ax
    f = np.sqrt(fx * fx + fy * fy); f[0, 0] = 1e9
    a = f ** (-beta / 2 - .5) * (f > lo)
    n = np.fft.irfft2(np.fft.rfft2(r.standard_normal((h, w))) * a, s=(h, w))
    a, b = np.percentile(n, [1, 99]); return np.clip((n - a) / (b - a), 0, 1)

def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def mix(a, b, t):
    t = np.asarray(t)[..., None] if np.ndim(t) == 2 else t
    return np.asarray(a, float) * (1 - t) + np.asarray(b, float) * t
def grid(h, w):
    return np.meshgrid(np.arange(w) / w, np.arange(h) / h)
def save(name, col, height=None, rough=None, strength=4.0, alpha=None):
    c = np.clip(col, 0, 1) * 255
    if alpha is not None:
        c = np.dstack([c, np.clip(alpha, 0, 1) * 255])
    Image.fromarray(c.astype(np.uint8)).save(f"{OUT}/{name}.png")
    if height is None: return
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    l = np.sqrt(dx * dx + dy * dy + 1)
    n = np.dstack([-dx / l * .5 + .5, dy / l * .5 + .5, np.broadcast_to(rough, height.shape)])
    Image.fromarray((np.clip(n, 0, 1) * 255).astype(np.uint8)).save(f"{OUT}/{name}_n.png")

def wood(h, w, s, rings=9, knots=4):
    """Волокна вдоль x: (оттенок, трещины, мелкие волокна)."""
    X, Y = grid(h, w); r = np.random.default_rng(s)
    warp = noise(h, w, s, 2.4, 3.5, 1) * 1.6
    k = np.zeros((h, w))
    for _ in range(knots):
        cx, cy, sz = r.random(), r.random(), r.uniform(.010, .022)
        dx = (X - cx + .5) % 1 - .5; dy = (Y - cy + .5) % 1 - .5
        d = np.sqrt((dx * w / h / 2.2) ** 2 + dy ** 2)
        warp += np.exp(-(d / (sz * 4)) ** 2) * 1.0 * np.sign(r.random() - .5)
        k = np.maximum(k, ss(sz * 1.3, sz * .5, d))
    ring = .5 + .5 * np.sin(2 * np.pi * (Y * rings + warp * 2))
    ring = ring ** 1.6
    fib = noise(h, w, s + 1, .7, 26, 1)
    fib2 = noise(h, w, s + 2, 1.2, 10, 1)
    cr = 1 - np.abs(noise(h, w, s + 3, 1.6, 16, 1) * 2 - 1)
    cr = ss(.975, 1.0, cr) * ss(.45, .7, noise(h, w, s + 4, 1.8, 4, 1))
    return ring, fib, fib2, cr, k

def t_log():
    h, w = 512, 1024; ring, fib, f2, cr, k = wood(h, w, 11, 7, 5)
    big = noise(h, w, 15, 2.2, 1.5, 1)
    v = .28 * ring + .42 * fib + .3 * f2
    c = mix((.17, .145, .12), (.44, .39, .33), v)
    c = mix(c, (.30, .215, .145), ss(.45, .9, big) * .65)
    c = mix(c, (.20, .22, .16), ss(.62, .95, noise(h, w, 16, 1.6)) * .45)
    c = mix(c, (.10, .07, .05), k * .8); c = mix(c, (.035, .028, .022), cr)
    save("log", c, .22 * fib + .16 * f2 + .12 * ring - .9 * gf(cr, .8) - .15 * k, .93 - .1 * v, 5)

def planks(name, s, n, light, dark, tint, crack=1.0, strength=5, rough=.9, joints=True, stain=.5):
    h = w = 1024; X, Y = grid(h, w); r = np.random.default_rng(s)
    ring, fib, f2, cr, k = wood(h, w, s, n * 3, n)
    b = np.floor(Y * n).astype(int); fy = Y * n - b
    # у каждой доски свой сдвиг рисунка
    sh = r.integers(0, w, n)
    ix = (np.arange(w)[None] + sh[b]) % w; iy = np.arange(h)[:, None].repeat(w, 1)
    ring, fib, f2, cr, k = [a[iy, ix] for a in (ring, fib, f2, cr, k)]
    v = .3 * ring + .4 * fib + .3 * f2
    c = mix(dark, light, v)
    tone = r.uniform(-1, 1, n)[b]
    c = c * (1 + tone * .16)[..., None]
    c = mix(c, tint, ss(.5, .9, noise(h, w, s + 7, 2.1, 2, 1)) * stain)
    seam = np.minimum(fy, 1 - fy) / n
    gap = ss(.0042, .0012, seam)
    edge = ss(.012, .003, seam)
    if joints:
        jx = r.random(n)[b]; d = np.abs((X - jx + .5) % 1 - .5)
        gap = np.maximum(gap, ss(.0022, .0008, d)); edge = np.maximum(edge, ss(.008, .002, d))
        nail = np.sqrt((np.abs(((X - jx + .5) % 1 - .5)) - .018) ** 2 + ((np.abs(fy - .5) - .27) / n) ** 2)
        nl = ss(.0045, .003, nail); c = mix(c, (.10, .06, .04), nl); c = mix(c, (.12, .07, .04), ss(.02, .004, nail) * .4)
    c = mix(c, (.10, .07, .05), k * .7); c = mix(c, np.array(dark) * .25, cr * crack)
    c = c * (1 - .45 * edge)[..., None]; c = mix(c, (.012, .01, .008), gap)
    ht = .2 * fib + .14 * f2 + .1 * ring - .7 * gf(cr, .8) * crack - 1.6 * gf(gap, 1.2) - .3 * edge + tone * .02
    return c, ht, rough - .08 * v, dict(k=k, gap=gap, edge=edge, h=h, w=w, fib=fib, X=X, Y=Y, fy=fy, b=b)

def t_floor():
    # крашеные «советские» полы: охристо-коричневая краска, протёртая до дерева
    c, ht, ro, q = planks("floor", 31, 7, (.42, .33, .23), (.20, .14, .09), (.12, .085, .06), strength=5)
    h, w = q["h"], q["w"]
    wear = noise(h, w, 40, 1.5, 3, 1) * .55 + noise(h, w, 41, 2.6) * .45
    wear = ss(.56, .64, wear + .25 * q["edge"] + .08 * (q["fib"] - .5))
    paint = mix((.20, .105, .058), (.28, .155, .085), noise(h, w, 42, 1.8, 3, 1))
    paint = paint * (1 - .5 * q["edge"])[..., None]
    dirt = noise(h, w, 43, 1.4)
    c2 = mix(paint, c, wear); c2 = mix(c2, (.09, .07, .055), ss(.55, .95, dirt) * .55)
    c2 = mix(c2, (.012, .01, .008), q["gap"])
    save("floor", c2, ht * (.35 + .65 * wear) + .12 * (1 - gf(wear, 1)), .42 + .4 * wear + .2 * dirt, 5)

def t_plank():
    c, ht, ro, q = planks("plank", 51, 6, (.40, .375, .34), (.15, .135, .12), (.16, .17, .125), joints=False)
    save("plank", c, ht, ro + .03, 6)

def t_furn():
    c, ht, ro, q = planks("furn", 71, 2, (.27, .135, .062), (.10, .043, .02), (.07, .035, .02), .3, joints=False, stain=.6)
    h = w = 1024; scr = ss(.985, 1, 1 - np.abs(noise(h, w, 77, 1.1, 2, 9) * 2 - 1)) * ss(.55, .75, noise(h, w, 78, 2))
    c = mix(c, (.34, .22, .13), scr * .5)
    save("furn", c, ht * .3 - .1 * scr, .36 + .25 * noise(h, w, 79, 1.7) + .2 * scr, 4)

def t_plaster():
    h = w = 1024; a, b = noise(h, w, 91, 2.2), noise(h, w, 92, 1.0)
    c = mix((.52, .49, .43), (.72, .70, .64), a * .7 + b * .3)
    cr = 0
    for s in (93, 94):
        x = 1 - np.abs(noise(h, w, s, 2.3) * 2 - 1); cr = np.maximum(cr, ss(.988, .999, x) * ss(.4, .65, noise(h, w, s + 9, 2.2)))
    c = mix(c, (.33, .25, .17), ss(.6, .95, noise(h, w, 95, 2.0)) * .5)
    chip = ss(.80, .815, noise(h, w, 96, 1.5) * .75 + noise(h, w, 97, .8) * .25)
    c = mix(c, (.36, .25, .17), chip * .85); c = mix(c, (.10, .08, .06), cr)
    save("plaster", c, .3 * a + .22 * b - .7 * gf(cr, .7) - .5 * gf(chip, 1), .9 + 0 * a, 6)

def t_wallpaper():
    h = w = 1024; X, Y = grid(h, w)
    base = np.array((.47, .42, .30)); dark = np.array((.34, .33, .235)); c = np.ones((h, w, 3)) * base
    st = (X * 8) % 1; stripe = ss(.08, .11, st) * ss(.52, .49, st)
    c = mix(c, dark, stripe * .55)
    line = np.maximum(ss(.02, .008, np.abs(st - .04)), ss(.02, .008, np.abs(st - .56)))
    c = mix(c, (.42, .24, .14), line * .6)
    im = Image.new("RGB", (w, h), (0, 0, 0)); d = ImageDraw.Draw(im)
    def flower(cx, cy, R):
        for ox in (-w, 0, w):
            for oy in (-h, 0, h):
                x0, y0 = cx + ox, cy + oy
                for i in range(7):    # листья на стебле
                    t = i / 6; yy = y0 + R * (.6 + t * 1.9); xx = x0 + np.sin(t * 5) * R * .3; s = (-1) ** i
                    d.ellipse([xx - 2, yy - R * .2, xx + 2, yy + R * .2], fill=(0, 200, 0))
                    p = [(xx, yy), (xx + s * R * .35, yy - R * .3), (xx + s * R * .75, yy - R * .25), (xx + s * R * .4, yy)]
                    d.polygon(p, fill=(0, 200, 0))
                for ring, n in ((1, 9), (.72, 7), (.42, 5)):
                    for i in range(n):
                        a = i / n * 2 * np.pi + ring; px, py = x0 + np.cos(a) * R * ring * .62, y0 + np.sin(a) * R * ring * .62; q = R * ring * .42
                        d.ellipse([px - q, py - q, px + q, py + q], fill=(int(120 + 130 * (1 - ring)), 0, 0), outline=(70, 0, 0), width=2)
    for i in range(4):
        for j in range(3):
            flower(w * (i + .195 + .0) / 4 + w * .0, h * (j + (i % 2) * .5 + .2) / 3, 44)
    m = np.asarray(im.filter(ImageFilter.GaussianBlur(1.1)), float) / 255
    c = mix(c, (.45, .16, .12), np.clip(m[..., 0] * 1.5, 0, 1) * .75); c = mix(c, (.60, .36, .27), ss(.55, .95, m[..., 0]) * .55); c = mix(c, (.19, .25, .14), m[..., 1] * .8)
    a = noise(h, w, 111, 2.0); f = noise(h, w, 112, .5)
    c = c * (.82 + .25 * a + .10 * f)[..., None]
    c = mix(c, (.27, .18, .09), ss(.62, .95, noise(h, w, 113, 2.3)) * .5)
    e = noise(h, w, 114, 2.3); ringy = ss(.035, .0, np.abs(e - .68)); c = mix(c, (.22, .14, .07), ringy * .45)
    seam = ss(.0022, .0008, np.minimum(X, 1 - X)); c = mix(c, (.12, .09, .06), seam)
    bub = noise(h, w, 115, 1.8, 1, 3)
    save("wallpaper", c, .35 * bub + .08 * f - .5 * seam + .05 * m.sum(2), .8 - .12 * m[..., 0], 5)

def t_carpet():
    h, w = 640, 1024; X, Y = grid(h, w)
    x = np.abs(X - .5) * 2 * 1.6; y = np.abs(Y - .5) * 2       # четверть с зеркалом
    ed = np.minimum(1.6 - x, 1 - y)
    red, dk, cr, bl, gd = map(np.array, ((.30, .035, .03), (.07, .02, .025), (.56, .45, .28), (.05, .07, .15), (.42, .24, .07)))
    P = 150; qx, qy = np.round(x * P) / P, np.round(y * P) / P; q = np.minimum(1.6 - qx, 1 - qy)
    c = np.ones((h, w, 3)) * red
    r = np.sqrt((qx / 1.25) ** 2 + qy ** 2); a = np.arctan2(qy, qx / 1.25)
    lobes = r / (1 + .16 * np.cos(a * 8) + .05 * np.cos(a * 24))
    pat = np.sin(qx * 34) * np.sin(qy * 34) + .6 * np.sin((qx + qy) * 23) * np.sin((qx - qy) * 23)
    c = mix(c, dk, (pat > .72) * 1.0); c = mix(c, gd, (pat < -.95) * .9); c = mix(c, cr, (pat > 1.15) * .8)
    for R, col in ((.62, dk), (.59, cr), (.565, bl), (.44, gd), (.42, red), (.30, cr), (.28, dk), (.17, gd), (.14, red), (.07, cr)):
        c = np.where((lobes < R)[..., None], col, c)
    fl = np.cos(a * 16) * np.cos(lobes * 60); c = mix(c, cr, ((lobes > .46) & (lobes < .55) & (fl > .45)) * .85); c = mix(c, red, ((lobes > .19) & (lobes < .27) & (fl > .3)) * .9)
    cor = np.sqrt((1.6 - qx) ** 2 + (1 - qy) ** 2) ; c = np.where(((cor < .60) & (q > .2))[..., None], bl, c); c = np.where(((cor < .57) & (cor > .52) & (q > .2))[..., None], cr, c)
    b = q < .22; along = np.where(1 - qy < 1.6 - qx, qx, qy)
    bc = np.where((np.sin(along * 40) * np.cos((q - .11) * 45) > .35)[..., None], cr, bl); bc = np.where((np.sin(along * 40 + 3.14) * np.cos((q - .11) * 60) > .6)[..., None], red, bc)
    c = np.where(b[..., None], bc, c)
    for lo, hi, col in ((.20, .225, cr), (.225, .245, dk), (.0, .03, dk), (.03, .05, gd)):
        c = np.where(((q >= lo) & (q < hi))[..., None], col, c)
    f = noise(h, w, 121, .3); wv = .5 + .5 * np.sin(Y * h * np.pi / 2)
    c = c * (.62 + .32 * f + .12 * wv + .25 * noise(h, w, 122, 2.2))[..., None]
    c = mix(c, (.16, .13, .10), ss(.55, .95, noise(h, w, 123, 1.8)) * .35)
    save("carpet", c, .3 * f + .2 * wv, .97 + 0 * f, 4)

def t_slate():
    h = w = 1024; X, Y = grid(h, w); a = noise(h, w, 131, 1.5); b = noise(h, w, 132, .8)
    c = mix((.20, .205, .20), (.40, .40, .385), a * .6 + b * .4)
    moss = ss(.6, .85, noise(h, w, 133, 1.6) * .8 + .2 * b); c = mix(c, (.13, .155, .06), moss * .8)
    c = mix(c, (.08, .075, .065), ss(.5, .9, noise(h, w, 134, 1.8, 1, 6)) * .55)
    save("slate", c, .3 * b + .3 * moss * b + .15 * a, .95 + 0 * a, 5)

def t_brick():
    h = w = 1024; X, Y = grid(h, w); r = np.random.default_rng(141); nr, nc = 14, 4
    wob = (noise(h, w, 142, 1.6) - .5) * .008; Yw = Y + wob; Xw = X + (noise(h, w, 143, 1.6) - .5) * .008
    row = np.floor(Yw * nr).astype(int) % nr; xx = Xw * nc + (row % 2) * .5; col = np.floor(xx).astype(int) % nc
    fx, fy = xx % 1, (Yw * nr) % 1; d = np.minimum(np.minimum(fx, 1 - fx) / nc, np.minimum(fy, 1 - fy) / nr)
    br = ss(.003, .008, d); t = r.random((nr, nc))[row, col]; n1, n2 = noise(h, w, 144, 1.0), noise(h, w, 145, 1.9)
    c = mix((.21, .085, .05), (.42, .20, .125), t * .6 + n1 * .4); c = mix(c, (.07, .055, .05), ss(.5, .95, n2) * .65)
    c = mix(mix((.22, .20, .17), (.36, .33, .29), n1), c, br)
    save("brick", c, .8 * gf(br, 1.5) + .25 * n1 - .3 * ss(.7, .9, n1 * .5 + n2 * .5), .93 + 0 * d, 6)

def t_cloth():
    h = w = 512; X, Y = grid(h, w); N = 128
    a = .5 + .5 * np.sin(X * N * 2 * np.pi); b = .5 + .5 * np.sin(Y * N * 2 * np.pi); chk = (np.floor(X * N) + np.floor(Y * N)) % 2
    wv = np.where(chk > 0, a, b); n = noise(h, w, 151, 1.9); f = noise(h, w, 152, .4)
    v = .66 + .10 * wv + .16 * n + .08 * f
    save("cloth", np.dstack([v, v * .97, v * .92]), .15 * wv + .9 * noise(h, w, 153, 2.6), .96 + 0 * v, 6)

def t_oilcloth():
    h = w = 512; X, Y = grid(h, w); a = (np.floor(X * 8) % 2); b = (np.floor(Y * 8) % 2)
    c = mix((.58, .53, .42), (.40, .10, .07), (a + b) * .5); n = noise(h, w, 161, 1.7)
    c = mix(c, (.24, .17, .10), ss(.5, .95, n) * .6); fold = ss(.008, 0, np.abs(X - .25)) + ss(.008, 0, np.abs(Y - .6))
    save("oilcloth", c * (1 - .25 * fold)[..., None], .3 * noise(h, w, 162, 2.2) - .15 * fold, .38 + .35 * n, 5)

def t_ground():
    h = w = 1024; a, b, c3 = noise(h, w, 171, 1.9), noise(h, w, 172, .9), noise(h, w, 173, 1.3)
    c = mix((.075, .058, .038), (.19, .15, .10), a * .5 + b * .5)
    r = np.random.default_rng(174); S = 2; im = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    hm = Image.new("L", (w * S, h * S), 0); hd = ImageDraw.Draw(hm)
    cols = [(92, 84, 48), (62, 66, 32), (110, 92, 56), (48, 52, 26), (80, 60, 34)]
    for i in range(9000):       # жухлая трава, стебли, лист
        x, y = r.random(2) * w * S; L = r.uniform(14, 60) * S * .6; t = r.random() * 6.283; k = r.uniform(-.8, .8); g = r.uniform(.5, 1.05); col = cols[r.integers(5)]
        p = [(x + np.cos(t + k * u) * L * u, y + np.sin(t + k * u) * L * u) for u in (0, .33, .66, 1)]
        for ox in (-w * S, 0, w * S):
            for oy in (-h * S, 0, h * S):
                if -80 < p[0][0] + ox < w * S + 80 and -80 < p[0][1] + oy < h * S + 80:
                    q = [(u + ox, v + oy) for u, v in p]; wd = int(r.integers(2, 5)); d.line(q, fill=tuple(int(v * g) for v in col) + (255,), width=wd); hd.line(q, fill=int(120 + 130 * i / 9000), width=wd)
    im = np.asarray(im.resize((w, h), Image.LANCZOS), float) / 255; hm = np.asarray(hm.resize((w, h), Image.LANCZOS), float) / 255
    m = im[..., 3] * ss(.22, .5, a * .6 + c3 * .4 + .12); sh = np.roll(gf(im[..., 3], 2), (2, 2), (0, 1))
    c = c * (1 - .35 * sh)[..., None]; c = mix(c, im[..., :3], m)
    save("ground", c, .35 * b + .3 * a + .8 * hm * m, .96 - .1 * b, 4)

def t_dirt():
    h = w = 1024; a, b = noise(h, w, 181, 1.8), noise(h, w, 182, .9); c = mix((.07, .054, .037), (.21, .17, .12), a * .55 + b * .45)
    r = np.random.default_rng(183); X, Y = grid(h, w); st = np.zeros((h, w)); tone = np.zeros((h, w))
    for i in range(420):
        cx, cy, R = r.random(), r.random(), r.uniform(.003, .012); y0, x0, q = int(cy * h), int(cx * w), int(R * w * 1.6) + 1
        iy, ix = np.ogrid[-q:q + 1, -q:q + 1]; t = r.random() * 3.14; u = ix * np.cos(t) + iy * np.sin(t); v = (iy * np.cos(t) - ix * np.sin(t)) * r.uniform(1, 1.8)
        s = np.clip(1 - (u * u + v * v) / (R * w) ** 2, 0, 1); I = np.ix_((iy.ravel() + y0) % h, (ix.ravel() + x0) % w); tone[I] = np.where(s > 0, r.random(), tone[I]); st[I] = np.maximum(st[I], np.sqrt(s) * R * 60)
    c = mix(c, mix((.17, .16, .145), (.33, .31, .28), tone), ss(.02, .15, st) * .85)
    wet = ss(.55, .35, a); save("dirt", c * (1 - .35 * wet)[..., None], .4 * b + .5 * a + .9 * st, .95 - .5 * wet, 5)

def bark(name, s, l, d, vert):
    h = w = 512; n = noise(h, w, s, 1.5, 1, 5); r = 1 - np.abs(noise(h, w, s + 1, 1.5, 1.2, 6) * 2 - 1); f = noise(h, w, s + 2, .8)
    fur = ss(.72, 1, r); c = mix(d, l, n * .6 + f * .4); c = mix(c, (.12, .14, .085), ss(.6, .95, noise(h, w, s + 3, 1.7)) * .5); c = mix(c, np.array(d) * .3, fur * .8)
    save(name, c, .5 * n + .2 * f - .8 * gf(fur, 1), .95 + 0 * n, 7)
def t_bark(): bark("bark", 191, (.27, .22, .175), (.10, .08, .065), True)
def t_birch():
    h = w = 512; X, Y = grid(h, w); r = np.random.default_rng(201); f = noise(h, w, 202, 1.2, 4, 1); c = mix((.48, .46, .42), (.72, .70, .66), f); m = np.zeros((h, w))
    for i in range(150):
        cx, cy, L, T = r.random(), r.random(), r.uniform(.015, .13), r.uniform(.002, .009)
        dx, dy = (X - cx + .5) % 1 - .5, (Y - cy + .5) % 1 - .5; m = np.maximum(m, ss(1, .5, (dx / L) ** 2 + (dy / T) ** 2 + (f - .5) * .5))
    big = ss(.72, .8, noise(h, w, 203, 1.7, 1.5, 1)); m = np.maximum(m, big); save("birch", mix(c, (.06, .05, .045), m * .9), .2 * f - .4 * gf(m, 1), .85 + 0 * f, 5)

def t_metal():
    h = w = 512; a, b = noise(h, w, 211, 1.6), noise(h, w, 212, .9); ru = ss(.5, .62, a * .75 + b * .25)
    c = mix((.17, .17, .175), (.27, .27, .28), b); c = mix(c, mix((.13, .055, .025), (.31, .14, .06), b), ru)
    save("metal", c, .25 * b * ru + .12 * ru, .38 + .5 * ru + .1 * b, 5)

def t_enamel():
    h = w = 512; a, b = noise(h, w, 221, 1.7), noise(h, w, 222, .8); chip = ss(.79, .80, a * .8 + b * .2); hal = ss(.70, .80, a * .8 + b * .2)
    c = np.ones((h, w, 3)) * .66 * (.92 + .1 * b)[..., None]; c = mix(c, (.38, .25, .14), hal * .5); c = mix(c, (.06, .045, .04), chip); save("enamel", c, -.3 * chip, .22 + .5 * chip + .15 * a, 4)

def t_endgrain():
    h = w = 256; X, Y = grid(h, w); r = np.sqrt((X - .5) ** 2 + (Y - .5) ** 2) * 2; n = noise(h, w, 231, 2); a = np.arctan2(Y - .5, X - .5)
    ring = .5 + .5 * np.sin((r + .06 * n) * 75); c = mix((.33, .25, .16), (.50, .41, .29), ring * .5 + .5 * noise(h, w, 232, .8)); cr = ss(.06, .01, np.abs(((a / 6.283 * 5 + n * .5) % 1) - .5)) * ss(.1, .4, r)
    c = mix(c, (.08, .06, .04), cr * .8); c = mix(c, (.2, .15, .1), ss(.4, .9, n) * .4); save("endgrain", c, .15 * ring - .5 * cr, .95 + 0 * r, 4)

# ---- с прозрачностью ----
def bleed(im):
    a = np.asarray(im, float) / 255; al = a[..., 3]; rgb = a[..., :3] * al[..., None]; s = 1e-6 + gf(al, 6)
    fill = np.dstack([gf(rgb[..., i], 6) / s for i in range(3)]); return np.where(al[..., None] > .5, a[..., :3], fill), al
def t_grass():
    W, H, S = 512, 512, 3; r = np.random.default_rng(241); im = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    cols = [(120, 108, 62), (84, 86, 42), (142, 122, 76), (62, 66, 32), (100, 78, 44)]
    for i in range(130):
        x = r.normal(.5, .17) * W * S; L = r.uniform(.35, .97) * H * S; lean = r.normal(0, .30) + (x / W / S - .5) * .7; wd = r.uniform(2.5, 6) * S; g = r.uniform(.45, 1) ; col = cols[r.integers(5)]
        p = [(x + lean * L * t ** 1.9, H * S - L * (t - .18 * abs(lean) * t ** 3)) for t in np.linspace(0, 1, 10)]
        for j in range(9):
            t = j / 9; w0, w1 = wd * (1 - t) ** .7, wd * (1 - (j + 1) / 9) ** .7; k = g * (.35 + .75 * t)
            d.polygon([(p[j][0] - w0 / 2, p[j][1]), (p[j][0] + w0 / 2, p[j][1]), (p[j + 1][0] + w1 / 2, p[j + 1][1] - 1), (p[j + 1][0] - w1 / 2, p[j + 1][1] - 1)], fill=tuple(int(v * k) for v in col) + (255,))
        if i % 7 == 0:
            for q in range(16):
                t = .8 + q * .0125; px, py = x + lean * L * t ** 1.9, H * S - L * (t - .18 * abs(lean) * t ** 3); u = r.uniform(3, 6) * S; j = r.normal() * 5; d.ellipse([px - u * .5 + j, py - u, px + u * .5 + j, py + u], fill=(int(130 * g), int(108 * g), int(72 * g), 255))
    c, a = bleed(im.resize((W, H), Image.LANCZOS)); save("grass", c, alpha=a)
def t_spruce():
    W, H, S = 512, 512, 3; r = np.random.default_rng(251); im = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    def twig(x, y, ang, L, depth):
        n = int(L / (3.2 * S)); px, py = x, y
        for i in range(n):
            t = i / n; a = ang + .25 * t * (1 if depth else .4); nx, ny = px + np.cos(a) * L / n, py + np.sin(a) * L / n
            d.line([px, py, nx, ny], fill=(52, 38, 26, 255), width=int((4 if depth == 0 else 2) * S * (1 - .6 * t)))
            for s in (-1, 1):
                q = a + s * r.uniform(.6, 1.15); l = r.uniform(9, 17) * S * (1 - .35 * t); g = r.uniform(.45, 1.05)
                d.line([nx, ny, nx + np.cos(q) * l, ny + np.sin(q) * l], fill=(int(38 * g), int(56 * g), int(34 * g), 255), width=int(1.7 * S))
            if depth == 0 and i % 7 == 3 and t < .92:
                for s in (-1, 1): twig(nx, ny, ang + s * r.uniform(.65, .95) , L * (.46 * (1 - t) + .10) * r.uniform(.8, 1.1), 1)
            px, py = nx, ny
    twig(W * S * .5, 6 * S, np.pi / 2, H * S * .93, 0); c, a = bleed(im.resize((W, H), Image.LANCZOS)); save("spruce", c, alpha=a)
def t_lace():
    h = w = 512; X, Y = grid(h, w); u, v = X * 6, Y * 6; fx, fy = u % 1 - .5, (v + .5 * (np.floor(u) % 2)) % 1 - .5; r = np.hypot(fx, fy); a = np.arctan2(fy, fx)
    fl = ss(.03, -.02, r - .28 * (.65 + .35 * np.cos(a * 6))); mesh = ((np.minimum((X * 90) % 1, (Y * 90) % 1)) < .28) * .5; al = np.clip(.18 + mesh * .5 + fl * .6, 0, .92)
    hem = ss(.93, .95, Y); al = np.maximum(al, hem * .85); n = noise(h, w, 261, 1.8); c = mix((.62, .58, .48), (.40, .33, .22), n); save("lace", c, alpha=al)
def t_glass():
    h = w = 512; X, Y = grid(h, w); n = noise(h, w, 271, 1.7); ed = np.minimum(np.minimum(X, 1 - X), np.minimum(Y, 1 - Y)); st = noise(h, w, 272, 1.2, 1, 9)
    al = .10 + .55 * ss(.12, 0, ed + .08 * n) + .28 * ss(.5, 1, n) + .14 * ss(.6, 1, st); save("glass", mix((.12, .115, .10), (.25, .24, .21), n), alpha=np.clip(al, 0, .85))

def person(d, W, H, cx, top, sc, fem, r):
    f = int(150 + r.integers(-15, 25)); hw = 46 * sc
    d.polygon([(cx - 120 * sc, H), (cx - 95 * sc, top + 175 * sc), (cx - 25 * sc, top + 140 * sc), (cx + 25 * sc, top + 140 * sc), (cx + 95 * sc, top + 175 * sc), (cx + 120 * sc, H)], fill=38 if not fem else 58)
    d.rectangle([cx - 18 * sc, top + 100 * sc, cx + 18 * sc, top + 150 * sc], fill=f - 45)
    if fem: d.ellipse([cx - 62 * sc, top - 22 * sc, cx + 62 * sc, top + 135 * sc], fill=84)
    d.ellipse([cx - hw, top, cx + hw, top + 125 * sc], fill=f)
    if not fem: d.pieslice([cx - hw - 3, top - 14 * sc, cx + hw + 3, top + 75 * sc], 180, 360, fill=26); d.polygon([(cx - 14 * sc, top + 145 * sc), (cx + 14 * sc, top + 145 * sc), (cx, top + 215 * sc)], fill=170)
    for s in (-1, 1): d.ellipse([cx + s * 19 * sc - 10 * sc, top + 50 * sc, cx + s * 19 * sc + 10 * sc, top + 65 * sc], fill=14)
    d.polygon([(cx, top + 55 * sc), (cx - 8 * sc, top + 84 * sc), (cx + 8 * sc, top + 84 * sc)], fill=f - 40); d.line([cx - 15 * sc, top + 100 * sc, cx + 15 * sc, top + 100 * sc], fill=45, width=max(2, int(5 * sc)))
def t_photos():
    # атлас 2x2 старых выцветших портретов
    A = np.zeros((1024, 1024, 3)); W = H = 512; r = np.random.default_rng(281); sets = [[(256, 130, 1.5, 1)], [(256, 120, 1.6, 0)], [(160, 170, 1.15, 0), (350, 190, 1.1, 1)], [(110, 200, .8, 1), (256, 130, .95, 0), (400, 205, .8, 1), (185, 320, .6, 1), (330, 320, .6, 0)]]
    for i, g in enumerate(sets):
        im = Image.new("L", (W, H), 105); d = ImageDraw.Draw(im)
        for p in g: person(d, W, H, *p, r)
        a = np.asarray(im, float) / 255; a = gf(a, 5) * .75 + gf(a, 14) * .25; X, Y = grid(H, W); vig = ss(.72, .25, np.hypot(X - .5, Y - .5)); n = noise(H, W, 290 + i, .5); m = noise(H, W, 295 + i, 1.8)
        v = (a * .95 + .08 * n) * (.45 + .55 * vig); c = mix((.05, .035, .022), (.66, .56, .40), np.clip(v * 1.25, 0, 1)); c = mix(c, (.44, .36, .25), ss(.72, .9, m) * .7); cr = ss(.985, 1, 1 - np.abs(noise(H, W, 299 + i, 2.2) * 2 - 1)); c = mix(c, (.6, .53, .42), cr * .5)
        A[(i // 2) * 512:(i // 2) * 512 + 512, (i % 2) * 512:(i % 2) * 512 + 512] = c
    save("photos", A)
def t_icon():
    W, H = 512, 640; im = Image.new("RGB", (W, H), (120, 82, 30)); d = ImageDraw.Draw(im); d.rectangle([0, 0, W, H], outline=(60, 25, 14), width=34)
    d.polygon([(70, H - 34), (110, 330), (256, 250), (402, 330), (442, H - 34)], fill=(66, 18, 16)); d.ellipse([126, 90, 386, 350], fill=(168, 122, 44), outline=(90, 55, 20), width=5); d.ellipse([172, 120, 340, 350], fill=(58, 16, 15)); d.ellipse([200, 150, 312, 318], fill=(112, 72, 42))
    for s in (-1, 1): d.ellipse([256 + s * 26 - 14, 216, 256 + s * 26 + 14, 232], fill=(20, 12, 8))
    d.line([256, 222, 254, 268], fill=(60, 36, 20), width=5); d.line([242, 288, 270, 288], fill=(64, 24, 16), width=5); d.polygon([(215, 520), (238, 400), (262, 385), (278, 400), (290, 520)], fill=(108, 70, 40))
    a = np.asarray(im.filter(ImageFilter.GaussianBlur(2.2)), float) / 255; n = noise(H, W, 301, 1.7); f = noise(H, W, 302, .8); a = a * (.55 + .5 * n)[..., None]; cr = ss(.97, 1, 1 - np.abs(noise(H, W, 303, 1.5) * 2 - 1)); save("icon_holy", mix(a, (.04, .025, .015), cr * .7), .2 * f - .4 * cr, .45 + .3 * n, 4)
def t_grime():
    a, b = noise(512, 512, 311, 2.0), noise(512, 512, 312, 1.3); c = noise(512, 512, 313, 1.7, 1, 5); save("grime", np.dstack([a, b, c]))
def t_cookie():
    X, Y = grid(512, 512); r = np.hypot(X - .5, Y - .5) * 2; a = np.arctan2(Y - .5, X - .5); n = noise(512, 512, 321, 2)
    v = ss(1, .80, r) * (.22 + .10 * ss(.75, .62, r)) + .75 * np.exp(-(r / .34) ** 2) + .10 * np.exp(-((r - .5) / .035) ** 2) * (.6 + .4 * np.sin(a * 3)); v *= .8 + .3 * n; v[r > .99] = 0; save("cookie", np.dstack([v, v * .95, v * .86]))

if __name__ == "__main__":
    fs = {k[2:]: v for k, v in list(globals().items()) if k.startswith("t_")}
    names = sys.argv[1:] or list(fs); os.makedirs(OUT, exist_ok=True)
    with Pool(4) as p:
        rs = [(n, p.apply_async(fs[n])) for n in names]
        for n, q in rs: q.get()
