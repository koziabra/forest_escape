"""Генерирует все текстуры и звуки игры (numpy). Запуск: python3 tools/gen_assets.py"""
import numpy as np, os
from PIL import Image
from scipy.io import wavfile
from scipy.signal import butter, sosfilt
from scipy.ndimage import gaussian_filter
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets')
rng = np.random.default_rng(7)

def fbm(n, beta, seed, lo=1):
    """Бесшовный шум со спектром 1/f^beta, 0..1"""
    r = np.random.default_rng(seed)
    f = np.hypot(np.fft.fftfreq(n)[:, None], np.fft.fftfreq(n)[None]) * n
    f[0, 0] = 1
    a = f ** (-beta / 2); a[f < lo] = 0
    x = np.fft.ifft2(np.fft.fft2(r.standard_normal((n, n))) * a).real
    x = (x - x.mean()) / x.std()
    return np.clip(x / 5 + .5, 0, 1)

def save(name, a):
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(f'{OUT}/{name}.png')

def normal(name, h, k):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    n = np.dstack([-dx, dy, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
    save(name, n * .5 + .5)

def mix(a, b, t): return np.array(a) * (1 - t[..., None]) + np.array(b) * t[..., None]
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

N = 512
# трава: штрихи
h = np.zeros((N, N))
yy, xx = np.mgrid[0:N, 0:N]
for i in range(9000):
    x, y = rng.integers(0, N, 2); L = rng.integers(8, 26); an = rng.uniform(0, 2 * np.pi)
    t = np.arange(L); v = rng.uniform(.35, 1)
    px = (x + np.cos(an) * t + .03 * t * t * rng.uniform(-1, 1)).astype(int) % N; py = (y + np.sin(an) * t).astype(int) % N
    h[py, px] = v * (.5 + .5 * t / L); h[py, (px + 1) % N] = v * .8 * (.5 + .5 * t / L)
m = fbm(N, 2.2, 1)
g = mix([.075, .095, .03], [.30, .34, .13], h) ; dry = ss(.5, .75, m)
g = g * (1 - dry[..., None] * .5) + mix([.12, .10, .05], [.42, .37, .2], h) * dry[..., None] * .5
save('grass', g ** .8); normal('grass_n', gaussian_filter(h, .7, mode='wrap'), 1.6)
# грунт
h = fbm(N, 1.7, 2) * .6 + fbm(N, .9, 3, 20) * .4
st = ss(.66, .72, fbm(N, 1.6, 4, 14)); h2 = h + st * .25
save('dirt', mix([.20, .145, .095], [.50, .40, .29], ss(.25, .75, h2)) + st[..., None] * .07); normal('dirt_n', h2, 9)
# бетон
h = fbm(N, 1.9, 5); f = fbm(N, .7, 6, 30)
c = .47 + .22 * (h - .5) + .12 * (f - .5); pits = ss(.70, .76, f); c -= pits * .15
crack = np.exp(-np.abs(fbm(N, 2.4, 8) - .5) * 260) * ss(.45, .6, fbm(N, 2.4, 9)); c -= crack * .22
save('concrete', np.dstack([c * 1.02, c, c * .95])); normal('concrete_n', h * .5 - pits * .15 - crack * .15 + f * .1, 5)
# крашеный потёртый металл (модуляция) и карбон
h = fbm(N, 1.8, 10); scr = np.zeros((N, N))
for i in range(260):
    x, y = rng.integers(0, N, 2); L = rng.integers(10, 90); an = rng.normal(0, .5); t = np.arange(L)
    scr[(y + np.sin(an) * t).astype(int) % N, (x + np.cos(an) * t).astype(int) % N] = rng.uniform(.3, 1)
rust = ss(.62, .72, fbm(N, 1.9, 11))
c = np.repeat((.86 + .22 * (h - .5) + scr * .1)[..., None], 3, 2)
save('metal', c * (1 - rust[..., None] * .75) + np.array([.38, .2, .1]) * rust[..., None] * .75); normal('metal_n', h * .3 - rust * .06 + scr * .02, 3)
n = 128; y, x = np.mgrid[0:n, 0:n]; cell = 16
tw = ((x // cell + y // cell) % 4) < 2
u = (x % cell) / cell; v = (y % cell) / cell
w = np.where(tw, np.sin(u * np.pi) * .5 + .5, np.sin(v * np.pi) * .5 + .5)
fib = np.where(tw, np.sin(y * np.pi / 2) , np.sin(x * np.pi / 2)) * .04
c = np.where(tw, .30, .16) * (.55 + .45 * w) + fib
save('carbon', np.repeat(c[..., None], 3, 2)); normal('carbon_n', w * .3, 2)
# кирпич
H = np.zeros((N, N)); col = np.zeros((N, N, 3)); bh, bw = 32, 64
for r in range(N // bh):
    for q in range(N // bw):
        ox = (q * bw + (r % 2) * bw // 2); t = rng.uniform(0, 1); cc = np.array([.46, .2, .13]) * (.65 + .6 * t) + rng.uniform(0, .03)
        ys = slice(r * bh + 2, r * bh + bh - 2); xs = np.arange(ox + 2, ox + bw - 2) % N
        col[ys, xs] = cc; H[ys, xs] = 1
f = fbm(N, 1.2, 12)
col = np.where(H[..., None] > 0, col, [.5, .48, .44]) * (.7 + .6 * f[..., None])
save('brick', col); normal('brick_n', gaussian_filter(H, 1.2, mode='wrap') * .5 + f * .4, 3)
# атлас клубов 4x4: R плотность, G свет сверху, B жар
A = 1024; k = A // 4; at = np.zeros((A, A, 4))
yy, xx = np.mgrid[-1:1:k * 1j, -1:1:k * 1j]
for i in range(16):
    r = np.random.default_rng(100 + i); d = np.zeros((k, k))
    hgt = np.zeros((k, k)) - 1.
    for j in range(46):
        a = r.uniform(0, 2 * np.pi); q = .52 * np.sqrt(r.uniform()); s = r.uniform(.13, .34) * (1.15 - q)
        cx, cy = q * np.cos(a), q * np.sin(a); z2 = s * s - (xx - cx) ** 2 - (yy - cy) ** 2
        z = np.where(z2 > 0, np.sqrt(np.maximum(z2, 0)) + (.55 - q) * r.uniform(.3, 1), -1); hgt = np.maximum(hgt, z)
        d = np.maximum(d, np.clip(z2 / (s * s), 0, 1))
    n1 = np.pad(fbm(256, 1.9, 200 + i, 3), 0)[:k, :k]; n2 = fbm(256, 1.9, 300 + i, 6)[:k, :k]
    hh = gaussian_filter(np.maximum(hgt, -.1), 2.5) + (n1 - .5) * .35 + (n2 - .5) * .13
    gy, gx = np.gradient(hh * k / 2); nz = 1 / np.sqrt(1 + gx ** 2 + gy ** 2)
    light = np.clip(.45 + .55 * (gy * .75 - gx * .35) * nz + .1 * nz, 0, 1)
    rad = np.hypot(xx, yy); edge = ss(1.0, .25, rad + (n1 - .5) * .9 + (n2 - .5) * .35)
    den = np.clip(gaussian_filter(d, 9) * 1.4, 0, 1) * edge * (.6 + .8 * n1) * ss(1, .7, rad)
    heat = np.clip((1 - rad * 1.0) * .7 + (n1 - .5) * 1.6 + (n2 - .5) * .7, 0, 1)
    X, Y = (i % 4) * k, (i // 4) * k
    at[Y:Y + k, X:X + k] = np.dstack([den, gaussian_filter(light, 2.2), heat, np.ones((k, k))])
save('puff', at[..., :3])
# ветка хвои и листва
def rgba(name, a): Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), 'RGBA').save(f'{OUT}/{name}.png')
from PIL import ImageDraw
im = Image.new('RGBA', (512, 512), (24, 38, 20, 0)); dr = ImageDraw.Draw(im)
def needles(x0, y0, x1, y1, L, n):
    for t in np.linspace(0, 1, n):
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t; b = np.arctan2(y1 - y0, x1 - x0)
        for s in (-1, 1):
            a = b + s * rng.uniform(.5, 1.1); l = L * rng.uniform(.6, 1.1) * (1 - .45 * t); v = rng.uniform(.6, 1.3)
            dr.line([x, y, x + np.cos(a) * l, y + np.sin(a) * l], fill=(int(44 * v), int(66 * v), int(34 * v), 255), width=4)
    dr.line([x0, y0, x1, y1], fill=(66, 48, 32, 255), width=5)
needles(256, 510, 256, 20, 34, 80)
for t in np.linspace(.04, .9, 15):
    for s in (-1, 1): 
        l = 235 * (1 - t) ** .8 + 18; y = 505 - 485 * t; needles(256, y, 256 + s * l, y - l * .62, 32, int(l / 5) + 6)
im.save(f'{OUT}/pine.png')
im = Image.new('RGBA', (512, 512), (50, 70, 26, 0)); dr = ImageDraw.Draw(im)
for i in range(1500):
    a = rng.uniform(0, 2 * np.pi); q = 225 * np.sqrt(rng.uniform()) * (.95 + .05 * np.sin(a * 7)); x, y = 256 + q * np.cos(a), 256 + q * np.sin(a)
    s = rng.uniform(8, 16); b = rng.uniform(0, np.pi); v = rng.uniform(.55, 1.25) * (1.1 - .35 * y / 512)
    c, sn = np.cos(b), np.sin(b); pts = [(x + c * s, y + sn * s), (x - sn * s * .5, y + c * s * .5), (x - c * s, y - sn * s), (x + sn * s * .5, y - c * s * .5)]
    dr.polygon(pts, fill=(int(74 * v), int(98 * v), int(36 * v), 255))
im.save(f'{OUT}/leaf.png')
im = Image.new('RGBA', (256, 256), (70, 84, 36, 0)); dr = ImageDraw.Draw(im)
for i in range(46):
    x = rng.uniform(40, 216); L = rng.uniform(90, 245); b = rng.normal(0, 38); v = rng.uniform(.6, 1.35); w = rng.uniform(2.5, 5)
    pts = [(x + b * t * t, 255 - L * t) for t in np.linspace(0, 1, 9)]
    c = (int(84 * v), int(94 * v), int(42 * v), 255) if rng.uniform() > .3 else (int(140 * v), int(122 * v), int(70 * v), 255)
    dr.polygon([(p[0] - w * (1 - i / 9), p[1]) for i, p in enumerate(pts)] + [(p[0] + w * (1 - i / 9), p[1]) for i, p in list(enumerate(pts))[::-1]], fill=c)
im.save(f'{OUT}/blades.png')
# воронка
k = 512; y, x = np.mgrid[-1:1:k * 1j, -1:1:k * 1j]; r = np.hypot(x, y); a = np.arctan2(y, x); f = fbm(512, 1.6, 40)
ray = sum(np.cos(a * q + p) for q, p in ((7, 1), (13, 2.2), (23, .4), (31, 4))) / 4
al = ss(1, .35, r + ray * .16 + (f - .5) * .5); c = .035 + .07 * f + .08 * ss(.35, .1, r) * f
rgba('scorch', np.dstack([c * 1.15, c, c * .85, al * .93]))

# ---------- ЗВУК ----------
R = 32000
def wav(name, x, g=.95): x = x / np.abs(x).max() * g; wavfile.write(f'{OUT}/{name}.wav', R, (x * 32767).astype(np.int16))
def filt(x, lo=None, hi=None, o=2):
    if lo: x = sosfilt(butter(o, lo, 'high', fs=R, output='sos'), x)
    if hi: x = sosfilt(butter(o, hi, 'low', fs=R, output='sos'), x)
    return x
def loop(n, lo, hi, seed):
    r = np.random.default_rng(seed); f = np.fft.rfftfreq(n, 1 / R); s = np.fft.rfft(r.standard_normal(n))
    return np.fft.irfft(s * ((f > lo) & (f < hi)) / np.sqrt(np.maximum(f, 20)), n)
T = np.arange(R * 2) / R
def tone(fr, parts): return sum(a * np.sin(2 * np.pi * fr * k * T + k * k) for k, a in parts)
# пропеллер, основная частота прохода лопастей 200 Гц
n1 = loop(R * 2, 300, 7000, 1); n1 /= n1.std()
am = 1 + .5 * np.sin(2 * np.pi * 200 * T)
x = tone(200, [(1, 1), (2, .7), (3, .5), (4, .34), (5, .26), (6, .2), (7, .15), (9, .1), (12, .06)]) + tone(100, [(1, .22), (3, .15), (5, .1)]) + n1 * am * .28
wav('prop', x * (1 + .06 * np.sin(2 * np.pi * 7 * T) + .05 * np.sin(2 * np.pi * 11 * T)), .7)
wav('whine', tone(1400, [(1, 1), (2, .4), (3, .15)]) * (1 + .1 * np.sin(2 * np.pi * 50 * T)) + tone(1000, [(1, .25)]), .5)
# ДВС: импульсы 100 Гц
ph = (T * 100) % 1; e = np.exp(-ph * 9) * np.sin(ph * 2 * np.pi * 3.3) + .3 * np.exp(-ph * 20) * n1
wav('engine', np.tanh(e * 2.2) + .15 * n1, .8)
j = loop(R * 2, 90, 9000, 5); j /= j.std(); wav('jet', j + tone(2600, [(1, .35), (2, .12)]) + .5 * loop(R * 2, 40, 300, 6) / .01 * .01, .8)
w = loop(R * 4, 60, 1400, 7); tt = np.arange(R * 4) / R; wav('wind', w * (1 + .35 * np.sin(2 * np.pi * .25 * tt) + .2 * np.sin(2 * np.pi * .75 * tt)), .7)
c = loop(R * 2, 300, 9000, 8); cr = np.zeros(R * 2)
for i in range(140): p = rng.integers(0, R * 2 - 900); cr[p:p + 900] += rng.uniform(.2, 1) ** 3 * np.exp(-np.arange(900) / rng.uniform(20, 160)) * rng.standard_normal(900)
wav('fire', c / c.std() * .1 + cr * .9 + loop(R * 2, 40, 400, 9) / .004 * .0012, .8)
def boom(L, hi0, hi1, crack, seed):
    r = np.random.default_rng(seed); n = int(R * L); t = np.arange(n) / R; z = r.standard_normal(n)
    out = np.zeros(n)
    for q, (f, g, d) in enumerate([(55, 5, .55), (130, 3.2, .42), (420, 1.9, .24), (1500, 1.1, .10), (6000, crack, .035)]):
        if f > hi0: continue
        b = filt(z, f * .45, f * 1.4); out += b / b.std() * g * (np.exp(-t / d) + .13 * np.exp(-t / (d * 3.4)))
    out += 7 * np.exp(-t / .16) * np.sin(2 * np.pi * (34 * t + 22 * .05 * (1 - np.exp(-t / .05))))
    for q in range(7): # эхо
        dl = int(R * r.uniform(.22, 1.4)); e = filt(out, None, 500 / (1 + q * .3)); out[dl:] += e[:-dl] * .13
    return np.tanh(out * .33) * np.minimum(1, t * 900) * ss(L, L * .6, t)
wav('boom_near', boom(4.2, 9999, 0, 2.4, 1)); wav('boom_far', filt(boom(5.5, 500, 0, 0, 2), None, 260), .9)
t = np.arange(int(R * .5)) / R; z = rng.standard_normal(len(t))
wav('hit', sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) * a for f, d, a in ((310, 18, 1), (820, 24, .7), (1730, 32, .5), (2900, 45, .4))) + filt(z, 400, 6000) * np.exp(-t * 40) * 1.5, .8)
t = np.arange(int(R * .06)) / R; wav('click', np.sin(2 * np.pi * 1900 * t) * np.exp(-t * 90), .35)
