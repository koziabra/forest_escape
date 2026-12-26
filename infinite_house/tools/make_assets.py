"""Генерирует все текстуры и звуки игры. Запуск: python3 tools/make_assets.py (из папки infinite_house)."""
import numpy as np, wave
from PIL import Image, ImageDraw, ImageFilter
N = 512
rng = np.random.default_rng(7)
Y, X = np.mgrid[0:N, 0:N] / N

def noise(beta=1.6, sx=1.0, sy=1.0, n=N):
    """бесшовный фрактальный шум 0..1"""
    fy = np.fft.fftfreq(n)[:, None] * n * sy; fx = np.fft.fftfreq(n)[None] * n * sx
    f = np.sqrt(fx * fx + fy * fy); f[0, 0] = 1
    s = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) / f ** beta).real
    s = (s - s.mean()) / s.std()
    return np.clip(0.5 + s * 0.2, 0, 1)

def save(name, lum, height, strength=2.0, color=None):
    img = np.clip(lum, 0, 1)
    rgb = np.repeat(img[..., None], 3, 2) if color is None else np.clip(color, 0, 1)
    Image.fromarray((rgb * 255).astype(np.uint8)).save(f"tex/{name}.png")
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength * 4
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength * 4
    n = np.stack([-dx, dy, np.ones_like(dx)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(f"tex/{name}_n.png")

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def groove(u, count, w):
    d = np.abs((u * count) % 1 - 0.5) * 2          # 1 на шве
    return smooth(1, 1 - w, d)

grime = 0.82 + 0.3 * noise(1.8)
fine = noise(0.6)

# --- стены ---
save("w_stripes", (0.78 + 0.2 * (np.sin(X * 2 * np.pi * 6) > 0) - 0.12 * (np.abs(np.sin(X * 2 * np.pi * 6)) < .12)) * grime + fine * .06, fine, .4)
def damask():
    u = (X * 3) % 1 - .5; v = (Y * 3) % 1 - .5
    row = (np.floor(Y * 3) % 2)
    def motif(u, v):
        r = np.hypot(u, v * .75); a = np.arctan2(v, u)
        return smooth(.03, -.03, r - (.2 + .13 * np.cos(4 * a) + .04 * np.cos(12 * a))) * smooth(-.02, .02, np.abs(r - .13) - .018)
    return np.maximum(motif(u, v), motif((u + 1) % 1 - .5, (v + 1) % 1 - .5) * .8)
d = damask(); save("w_damask", (0.66 + .3 * d) * grime + fine * .05, d * .5 + fine * .3, .6)
im = Image.new("L", (N, N), 170); dr = ImageDraw.Draw(im)
for i in range(4):
    for j in range(4):
        cx = i * 128 + 64 * (j % 2) + 32; cy = j * 128 + 64
        for ox in (0, -N):
            for k in range(5):
                a = k * 2 * np.pi / 5 + i + j; px = cx + ox + 17 * np.cos(a); py = cy + 17 * np.sin(a)
                dr.ellipse([px - 13, py - 13, px + 13, py + 13], fill=240)
            dr.ellipse([cx + ox - 8, cy - 8, cx + ox + 8, cy + 8], fill=110)
            for s in (-1, 1): dr.ellipse([cx + ox + s * 38 - 14, cy + 28, cx + ox + s * 38 + 14, cy + 40], fill=120)
f = np.asarray(im.filter(ImageFilter.GaussianBlur(1))) / 255
save("w_floral", f * grime + fine * .05, f * .3 + fine * .3, .5)
u = np.abs(((X + Y) * 4) % 1 - .5) ; v = np.abs(((X - Y) * 4) % 1 - .5)
d = np.maximum(smooth(.44, .48, u), smooth(.44, .48, v)); save("w_diamond", (.72 + .24 * d) * grime, d * .4 + fine * .2, .5)
pl = noise(1.7); save("plaster", .8 + .18 * pl + .05 * fine, pl + .12 * fine, .3)
co = noise(1.3); save("concrete", (.55 + .4 * co) * (.8 + .4 * noise(2.2)), co + fine * .4, .9)
cr = np.zeros((N, N)); hb = np.zeros((N, N))                # кирпич
rows = 8; r = np.floor(Y * rows); xx = X * 4 + .5 * (r % 2)
g = np.minimum(groove(xx / 4, 4, .09), groove(Y, rows, .2))
bid = ((np.floor(xx) % 4) * 7 + r * 13).astype(int) % 32; tone = rng.uniform(.62, 1, 32)[bid]
save("w_brick", (tone * g + .45 * (1 - g)) * (.75 + .4 * noise(1.2)), g * .8 + .35 * noise(1.2), 1.6)

def planks(count, long_noise, vertical=True):
    A, B = (X, Y) if vertical else (Y, X)
    idx = np.floor(A * count).astype(int); off = rng.uniform(0, 1, count)[idx]; tone = rng.uniform(.68, 1, count)[idx]
    g = groove(A, count, .06)
    j = np.abs((B + off) % 1 - .5); g = np.minimum(g, smooth(.0, .005, j))
    gr = noise(1.1, .12, 1.6) if vertical else noise(1.1, 1.6, .12)
    gr = gr if vertical else gr
    return tone * (.62 + .6 * gr) * (.3 + .7 * g), g * .8 + gr * .25
# волокно вдоль досок
def grain(vertical): return noise(1.15, .9, 9.) if vertical else noise(1.15, 9., .9)
def boards(count, vertical):
    A, B = (X, Y) if vertical else (Y, X)
    idx = np.floor(A * count).astype(int); off = rng.uniform(0, 1, count)[idx]; tone = rng.uniform(.7, 1, count)[idx]
    g = np.minimum(groove(A, count, .06), smooth(0, .006, np.abs((B + off) % 1 - .5)))
    gr = grain(vertical); return tone * (.55 + .7 * gr) * (.3 + .7 * g), g * .8 + gr * .3
l, h = boards(8, True); save("w_panel", l, h, 1.2)
l, h = boards(6, True); save("f_boards", l, h, 1.1)
gv, gh = grain(True), grain(False)                             # паркет
bx, by = np.floor(X * 4).astype(int), np.floor(Y * 4).astype(int); ck = (bx + by) % 2 == 0
idx = np.where(ck, np.floor(X * 16), np.floor(Y * 16)).astype(int) + 16 * np.where(ck, by, bx)
tone = rng.uniform(.68, 1, 80)[idx % 80]
g = np.minimum(np.where(ck, groove(X, 16, .1), groove(Y, 16, .1)), np.minimum(groove(X, 4, .025), groove(Y, 4, .025)))
save("f_parquet", tone * (.6 + .6 * np.where(ck, gv, gh)) * (.35 + .65 * g), g * .6 + .15 * fine, .9)
def tiles(n, w, checker, lo=.12):
    g = np.minimum(groove(X, n, w), groove(Y, n, w))
    i = (np.floor(X * n) + np.floor(Y * n) * 31).astype(int); t = rng.uniform(.88, 1, 1024)[i % 1024]
    if checker: t = t * np.where((np.floor(X * n) + np.floor(Y * n)) % 2 == 0, 1, lo)
    return t * (g * .8 + .2 * (1 - g) * 1.6) * (.86 + .22 * noise(1.8)), g
l, h = tiles(4, .03, True); save("f_checker", l, h, 1.0)
l, h = tiles(8, .07, False); save("tile", l, h, 1.3)
l, h = tiles(16, .12, False); save("mosaic", l * rng.uniform(.8, 1, 256)[(np.floor(X * 16) * 16 + np.floor(Y * 16)).astype(int)], h, 1.)
fi = rng.uniform(0, 1, (N, N)); fi = (fi + np.roll(fi, 1, 0) + np.roll(fi, 1, 1)) / 3
save("carpet", (.55 + .5 * fi) * (.85 + .3 * noise(1.8)), fi, .8)
pts = rng.uniform(0, 1, (26, 2)); D = []                       # камень
for p in pts:
    dx = np.abs(X - p[0]); dy = np.abs(Y - p[1]); D.append(np.hypot(np.minimum(dx, 1 - dx), np.minimum(dy, 1 - dy)))
D = np.stack(D); o = np.argsort(D, 0); S = np.sort(D, 0); g = smooth(.004, .022, S[1] - S[0])
save("f_stone", rng.uniform(.6, .95, 26)[o[0]] * (.35 + .65 * g) * (.7 + .5 * noise(1.3)), g + .4 * noise(1.3), 1.4)
g = np.minimum(groove(X + .25, 2, .05), groove(Y + .25, 2, .05)); save("c_panels", (.75 + .2 * g) * (.88 + .2 * noise(1.9)), g, 1.5)
# --- мебель ---
wd = noise(1.2, .8, 10.) ; save("wood", .55 + .6 * wd, wd, .4)
wv = .5 + .25 * np.sin(X * 2 * np.pi * 64) * np.sign(np.sin(Y * 2 * np.pi * 32)) + .25 * fi; save("fabric", .68 + .35 * wv * (.8 + .4 * noise(1.8)), wv, .5)

# --- картины: атлас 4x4 ---
A = Image.new("RGB", (1024, 1024)); C = 256
for k in range(16):
    im = Image.new("RGB", (C, C)); dr = ImageDraw.Draw(im); r = np.random.default_rng(k + 100); ri = lambda a, b: int(r.integers(a, b))
    kind = k % 4
    if kind == 0:   # пейзаж
        top = r.uniform(30, 120, 3); bot = r.uniform(100, 220, 3)
        for y in range(C): dr.line([0, y, C, y], fill=tuple(int(v) for v in top + (bot - top) * y / C))
        sx, sy = ri(50, 200), ri(40, 110); dr.ellipse([sx - 18, sy - 18, sx + 18, sy + 18], fill=(235, 215, 170))
        for l in range(4):
            b = 120 + l * 32; c = tuple(int(v * (1 - l * .22)) for v in (80, 95, 85)); ph = r.uniform(0, 6)
            dr.polygon([(0, C)] + [(x, b + 18 * np.sin(x / 40 + ph) + 8 * np.sin(x / 13 + ph * 2)) for x in range(0, C + 4, 4)] + [(C, C)], fill=c)
        if k > 7: dr.rectangle([110, 150, 150, 185], fill=(25, 20, 20)); dr.polygon([(104, 150), (130, 128), (156, 150)], fill=(15, 12, 12)); dr.rectangle([125, 160, 134, 170], fill=(250, 210, 90))
    elif kind == 1: # портрет без лица
        dr.rectangle([0, 0, C, C], fill=(ri(30, 60), ri(25, 45), ri(20, 35)))
        c = (ri(20, 90), ri(15, 50), ri(20, 70)); dr.ellipse([48, 165, 208, 340], fill=c)
        dr.rectangle([113, 135, 143, 180], fill=(176, 140, 115)); dr.ellipse([88, 52, 168, 160], fill=(198, 162, 134))
        dr.pieslice([82, 40, 174, 150], 180, 360, fill=(ri(20, 80), ri(15, 40), 15))
        if k == 13:
            for ex in (110, 146): dr.ellipse([ex - 7, 98, ex + 7, 112], fill=(0, 0, 0))
    elif kind == 2: # абстракция
        dr.rectangle([0, 0, C, C], fill=tuple(int(v) for v in r.uniform(140, 220, 3)))
        for _ in range(9):
            x, y, w, h = ri(0, 220), ri(0, 220), ri(20, 120), ri(20, 120); c = tuple(int(v) for v in r.uniform(20, 220, 3))
            (dr.ellipse if r.random() < .5 else dr.rectangle)([x, y, x + w, y + h], fill=c)
    else:           # дверь в коридоре
        dr.rectangle([0, 0, C, C], fill=(70, 55, 45))
        for i in range(7):
            m = i * 16; s = 1 - i * .13; dr.rectangle([m, m, C - m, C - m], fill=(int(110 * s), int(86 * s), int(64 * s)), outline=(30, 22, 18))
        dr.rectangle([112, 106, 144, 144], fill=(12, 8, 8) if k != 7 else (230, 40, 30))
    a = np.asarray(im.filter(ImageFilter.GaussianBlur(1.2))).astype(float) * (.8 + .4 * noise(1.0, n=C))[..., None]
    A.paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)), ((k % 4) * C, (k // 4) * C))
A.save("tex/paintings.png")

# --- иконка ---
I = Image.new("RGB", (432, 432), (16, 12, 14)); dr = ImageDraw.Draw(I)
for i in range(9):
    m = i * 21; s = 1 - i * .085; dr.rectangle([m, m, 432 - m, 432 - m], fill=(int(150 * s), int(96 * s), int(52 * s)), outline=(24, 15, 12), width=5)
dr.rectangle([180, 170, 252, 262], fill=(255, 214, 120)); dr.ellipse([206, 184, 226, 204], fill=(10, 8, 10)); dr.rectangle([209, 200, 223, 262], fill=(10, 8, 10))
I.save("icon.png"); I.save("icon_bg.png")
F = Image.new("RGBA", (432, 432), (0, 0, 0, 0)); F.save("icon_fg.png")

# --- звук ---
R = 22050
def wav(name, s, peak=.8):
    s = s / (np.abs(s).max() + 1e-9) * peak
    with wave.open(f"snd/{name}.wav", "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((s * 32767).astype("<i2").tobytes())
T = lambda d: np.arange(int(R * d)) / R
def band(n, lo, hi):
    f = np.fft.rfftfreq(n, 1 / R); s = np.fft.rfft(rng.standard_normal(n)); s[(f < lo) | (f > hi)] = 0
    s = np.fft.irfft(s, n); return s / s.std()
t = T(12.); n = len(t)                                         # гул (целое число периодов -> петля)
q = lambda f: np.round(f * 12) / 12
am = lambda c, p: .6 + .4 * np.sin(2 * np.pi * t * c / 12 + p)
wav("ambient", sum(np.sin(2 * np.pi * q(f) * t) * am(c, c) / (1 + i * .5) for i, (f, c) in enumerate([(43.6, 1), (51.9, 2), (65.4, 3), (77.8, 1), (110.3, 2)])) + .35 * band(n, 60, 380) * am(1, 2) + .05 * band(n, 900, 2400) * am(2, 0), .6)
def step(lo, hi, dec, thump):
    t = T(.28); return band(len(t), lo, hi) * np.exp(-t * dec) + thump * np.sin(2 * np.pi * 85 * t) * np.exp(-t * 28)
for i in range(3):
    wav(f"step_wood{i}", step(150, 1100, 38 + i * 4, 2.4)); wav(f"step_tile{i}", step(700, 4200, 60 + i * 5, 1.2), .6); wav(f"step_soft{i}", step(80, 480, 30 + i * 3, 1.), .5)
t = T(1.1); fr = 190 + 130 * np.sin(t * 3.1) + 40 * np.sin(t * 17); ph = np.cumsum(fr) / R
cre = np.sign(np.sin(2 * np.pi * ph)) * (np.sin(2 * np.pi * ph * 2.9) + .6 * np.sin(2 * np.pi * ph * 5.3)) * (.4 + .6 * np.abs(np.sin(t * 23)))
wav("door_open", np.convolve(cre, np.ones(6) / 6, "same") * np.sin(np.pi * np.clip(t / 1.1, 0, 1)) ** .7, .4)
t = T(.6); wav("door_close", band(len(t), 60, 700) * np.exp(-t * 16) + 3 * np.sin(2 * np.pi * 62 * t) * np.exp(-t * 13), .7)
t = T(2.); s = np.zeros(len(t))
for o, fq in ((0, 2100), (1., 1700)):
    k = int(o * R); m = T(.06); s[k:k + len(m)] += np.sin(2 * np.pi * fq * m) * np.exp(-m * 90) + .5 * band(len(m), 900, 5000) * np.exp(-m * 130)
wav("clock", s, .5)
t = T(1.); wav("heart", sum(np.sin(2 * np.pi * 52 * (t - o)) * np.exp(-(t - o) * 15) * (t > o) * a for o, a in ((0, 1), (.27, .7))), .95)
t = T(1.8); wav("scare", (sum(np.sign(np.sin(2 * np.pi * f * t * (1 + .015 * np.sin(t * 33)))) for f in (311, 330, 466, 494, 740)) + 2 * band(len(t), 300, 5000)) * np.exp(-t * 1.7) * smooth(0, .02, t), .9)
t = T(.7); wav("paper", band(len(t), 1500, 7000) * (np.abs(np.sin(t * 21)) ** 3) * np.exp(-t * 3), .4)
t = T(.05); wav("click", band(len(t), 800, 6000) * np.exp(-t * 160), .5)
t = T(3.); wav("whisper", band(len(t), 1200, 4500) * (np.abs(np.sin(t * 7) * np.sin(t * 11.3 + 1)) ** 1.5) * np.sin(np.pi * t / 3) ** 2, .35)
