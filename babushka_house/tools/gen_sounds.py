#!/usr/bin/env python3
"""Синтез всех звуков. Запуск: python3 tools/gen_sounds.py"""
import numpy as np, os, subprocess, wave
from scipy.signal import butter, sosfilt, fftconvolve
SR = 32000; OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds"); os.makedirs(OUT, exist_ok=True)
R = np.random.default_rng(7)
def bp(x, lo, hi, o=2): return sosfilt(butter(o, [lo, hi], "band", fs=SR, output="sos"), x, axis=0)
def lp(x, f, o=2): return sosfilt(butter(o, f, fs=SR, output="sos"), x, axis=0)
def T(s): return np.arange(int(s * SR)) / SR
def slow(n, per, seed):
    r = np.random.default_rng(seed); k = max(4, int(n / SR / per)); p = r.random(k); p = np.append(p, p[0]); x = np.linspace(0, k, n, endpoint=False); i = x.astype(int); t = x - i; t = t * t * (3 - 2 * t); return p[i] * (1 - t) + p[i + 1] * t
def loop(x, f=2.0):
    n = int(f * SR); a = x[:n]; b = x[-n:]; t = np.linspace(0, 1, n); t = t[:, None] if x.ndim > 1 else t; y = x[:-n].copy(); y[:n] = a * np.sqrt(t) + b * np.sqrt(1 - t); return y
def rev(x, s=1.6, wet=.3, f=3500):
    n = int(s * SR); ir = np.stack([lp(R.standard_normal(n), f) * np.exp(-np.arange(n) / SR * 6.9 / s) for _ in range(2)], 1); ir /= np.sqrt((ir ** 2).sum(0)); x2 = x if x.ndim > 1 else np.stack([x, x], 1)
    w = np.stack([fftconvolve(x2[:, i], ir[:, i]) for i in range(2)], 1); w[:len(x2)] *= wet; w[len(x2):] *= wet; w[:len(x2)] += x2; return w
def save(n, x, pk=.8):
    x = x / (np.abs(x).max() + 1e-9) * pk; ch = 1 if x.ndim == 1 else x.shape[1]; p = f"{OUT}/{n}.wav"
    with wave.open(p, "wb") as f: f.setnchannels(ch); f.setsampwidth(2); f.setframerate(SR); f.writeframes((x * 32767).astype("<i2").tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", p, "-c:a", "libvorbis", "-q:a", "4", p[:-3] + "ogg"], check=True); os.remove(p)
def wind(s, lo, hi, seed):
    n = int(s * SR); out = []
    for c in range(2):
        x = R.standard_normal(n); g = slow(n, 3.5, seed) * .7 + .3 * slow(n, 1.1, seed + 1 + c); y = lp(bp(x, lo, hi), hi) * (.25 + g ** 2)
        for k, f in enumerate((310, 460, 690)): y += bp(x, f * .97, f * 1.03, 1) * np.clip(slow(n, 4, seed + 5 + k) - .55, 0, 1) ** 1.5 * 2.2
        out.append(y)
    return np.stack(out, 1)
save("wind_out", loop(wind(42, 70, 520, 1)), .75)
n = int(42 * SR); w = lp(wind(42, 50, 190, 30), 260); save("wind_in", loop(w), .7)
# низкий давящий гул дома
t = T(42); d = sum(np.sin(2 * np.pi * f * t + 2 * np.sin(2 * np.pi * .04 * t + i)) * (.4 + .6 * slow(len(t), 7, 50 + i)) * a for i, (f, a) in enumerate(((36.7, 1), (38.9, .8), (55, .5), (73.6, .35), (77.8, .25), (110.4, .1))))
d = np.stack([d, np.roll(d, 900)], 1) + lp(np.random.default_rng(3).standard_normal((len(t), 2)), 90) * 1.2; save("drone", loop(d, 3), .7)
# часы-ходики
def tick(f, a):
    t = T(.09); return a * (np.exp(-t * 130) * (np.sin(2 * np.pi * f * t) + .6 * np.sin(2 * np.pi * f * 2.7 * t)) + .35 * np.exp(-t * 45) * np.sin(2 * np.pi * 420 * t) + .5 * np.exp(-t * 900) * R.standard_normal(len(t)))
x = np.zeros(4 * SR)
for i in range(4):
    for q, f, a in ((0, 2100, 1), (.5, 1700, .75)): k = int((i + q) * SR); y = tick(f * (1 + .01 * R.normal()), a); x[k:k + len(y)] += y
save("clock", x, .7)
# скрипы: импульсная последовательность (stick-slip) через резонансы дерева
def creak(s, f0, f1, seed):
    r = np.random.default_rng(seed); n = int(s * SR); x = np.zeros(n + 9000); ph = 0; i = 0; w = slow(n, .16, seed)
    while i < n:
        u = i / n; f = (f0 + (f1 - f0) * u) * (.6 + .9 * w[i]); x[i] += r.uniform(.5, 1) * np.sin(np.pi * u) ** .6; i += max(20, int(SR / f * r.uniform(.93, 1.07)))
    y = sum(bp(x, f * .95, f * 1.05, 1) * a for f, a in ((340, 1), (610, .9), (980, .7), (1530, .5), (2350, .3))); return y
for i, a in enumerate(((1.6, 30, 85, 1), (.9, 60, 25, 2), (2.4, 18, 60, 3), (.5, 90, 140, 4))): save(f"creak{i + 1}", rev(creak(*a), 1.0, .35), .7)
# стук в глубине дома / доска осела
t = T(.5); k = np.exp(-t * 17) * np.sin(2 * np.pi * (75 + 40 * np.exp(-t * 30)) * t) + .3 * np.exp(-t * 60) * lp(R.standard_normal(len(t)), 900); save("knock", rev(k, 1.8, .5, 1500), .8)
# шаги
def step(kind, seed):
    r = np.random.default_rng(seed); t = T(.38); nz = r.standard_normal(len(t)); y = 0
    if kind == "wood":
        for dl, a in ((0, 1), (.10 + r.uniform(-.015, .015), .55)):
            u = np.clip(t - dl, 0, 9); g = t >= dl; f = r.uniform(80, 105); y = y + a * g * (np.exp(-u * 26) * np.sin(2 * np.pi * f * u) + .55 * np.exp(-u * 48) * np.sin(2 * np.pi * f * 2.6 * u) + .22 * np.exp(-u * 75) * bp(nz, 300, 1900))
        if seed % 3 == 0: c = creak(.25, 60, 110, seed)[:len(t)]; y = y + .25 * np.pad(c, (0, len(t) - len(c)))
    else:
        e = np.exp(-((t - .07) / .045) ** 2) + .7 * np.exp(-((t - .19) / .05) ** 2); gr = (r.random(len(t)) > .985) * r.standard_normal(len(t)); y = e * (bp(nz, 900, 5200) * .5 + bp(gr, 700, 6000) * 3.0) + np.exp(-t * 28) * np.sin(2 * np.pi * 62 * t) * .55
    return y * np.minimum(1, (T(.38)[-1] - t) * 40)
for i in range(5): save(f"step_wood{i + 1}", step("wood", 10 + i), .7); save(f"step_grass{i + 1}", step("grass", 30 + i), .55)
# огонь в печи
n = 16 * SR; nz = R.standard_normal(n); x = lp(nz, 180) * (.6 + .8 * slow(n, .4, 71)) * 1.0
for i in range(150):
    k = R.integers(0, n - 4000); L = R.integers(60, 900); a = R.random() ** 4 * 3 + .1; x[k:k + L] += a * np.exp(-np.arange(L) / L * 6) * R.standard_normal(L)
save("fire", loop(bp(x, 50, 7000, 1), 1), .7)
# далёкий вой собаки, филин
def howl(s, f0, f1, seed):
    t = T(s); u = t / s; f = f0 + (f1 - f0) * np.clip(u * 5, 0, 1) - 60 * np.clip(u - .7, 0, 1) * 3 + 5 * np.sin(2 * np.pi * 5 * t) * np.clip(u * 3 - .6, 0, 1); ph = 2 * np.pi * np.cumsum(f) / SR; return (np.sin(ph) + .35 * np.sin(2 * ph) + .12 * np.sin(3 * ph)) * np.sin(np.pi * u) ** .5
x = np.concatenate([howl(2.6, 330, 520, 1), np.zeros(SR // 2), howl(3.3, 350, 560, 2)]); save("dog", lp(rev(x, 4, 1.3, 1400), 1300), .6)
def hoot(f, s): t = T(s); return np.sin(2 * np.pi * f * t * (1 - .02 * t / s)) * np.sin(np.pi * t / s) ** .8
g = np.zeros; x = np.concatenate([hoot(345, .55), g(int(.55 * SR)), hoot(340, .22), g(int(.08 * SR)), hoot(350, .22), g(int(.07 * SR)), hoot(335, 1.0)]); save("owl", lp(rev(x, 3, .8, 1500), 1500), .55)
# листва/трава, лампа, дверь на ветру
n = 22 * SR; a = np.stack([bp(R.standard_normal(n), 1800, 7000) * (.12 + slow(n, 2.2, 81) ** 3) for _ in range(2)], 1); save("leaves", loop(a), .5)
t = T(8); b = (np.sin(2 * np.pi * 100 * t) + .6 * np.sin(2 * np.pi * 200 * t) + .4 * np.sin(2 * np.pi * 300 * t) + .25 * np.sin(2 * np.pi * 700 * t)) * (1 + .1 * R.standard_normal(len(t))); save("buzz", b, .5)
t = T(.05); save("click", np.exp(-t * 260) * R.standard_normal(len(t)) + np.exp(-t * 160) * np.sin(2 * np.pi * 1900 * t), .5)
# ---- звуки сюжета ----
R = np.random.default_rng(77)
def modal(fs, s, seed, br=.4, dec=9):      # звон предмета: набор затухающих частот
    r = np.random.default_rng(seed); t = T(s); return sum(a * np.exp(-t * dec * (1 + .5 * i)) * np.sin(2 * np.pi * f * t + r.uniform(0, 6)) for i, (f, a) in enumerate(fs)) + br * np.exp(-t * 300) * r.standard_normal(len(t))
def pot(f, s, seed, dec=9): return modal([(f, 1), (f * 2.32, .7), (f * 3.87, .55), (f * 5.21, .35), (f * 7.9, .2)], s, seed, .5, dec)
def mix(L, evs):
    x = np.zeros(int(L * SR))
    for at, a, y in evs: k = int(at * SR); y = y[:len(x) - k]; x[k:k + len(y)] += a * y
    return x
room = lambda x: rev(x, .9, .35, 3800)
save("dish1", room(mix(2.2, [(0, 1, pot(520, .8, 1)), (.13, .5, pot(905, .6, 2)), (.42, .7, pot(610, .8, 3)), (.55, .25, pot(1420, .4, 4))])), .8)
save("dish2", room(mix(2.6, [(0, .5, bp(R.standard_normal(SR), 300, 2400) * np.sin(np.pi * T(1)) ** 2 * .3), (.9, 1, pot(330, 1.1, 5, 6)), (1.02, .35, pot(780, .5, 6)), (1.5, .3, pot(1180, .5, 7))])), .75)
b = []; at = .0
for i in range(11): b.append((at, .9 * .78 ** i, pot(690 + 12 * (i % 3), .5, 20 + i, 12))); at += .34 * .80 ** i
n = int(1.6 * SR); roll = bp(R.standard_normal(n), 500, 3200) * (.5 + .5 * np.sin(2 * np.pi * np.cumsum(np.linspace(7, 3, n)) / SR)) * np.linspace(1, 0, n) ** 1.3 * .22
save("dish3", room(mix(4.4, [(0, 1, pot(410, 1.0, 8, 7)), (.05, .8, pot(1250, .7, 9)), (.18, .7, pot(760, .8, 10))] + [(q + .3, a * .7, y) for q, a, y in b] + [(2.0, 1, roll)])), .85)
t = T(1.0); sl = np.exp(-t * 13) * np.sin(2 * np.pi * (62 + 50 * np.exp(-t * 35)) * t) * 1.3 + np.exp(-t * 45) * lp(R.standard_normal(len(t)), 2200) + .4 * np.exp(-t * 22) * np.sin(2 * np.pi * 187 * t)
save("door_close", room(mix(2.4, [(0, .35, creak(.7, 40, 120, 41)), (.75, 1.6, sl), (.83, .4, pot(300, .4, 42, 20))])), .9)
save("door_open", room(mix(2.6, [(0, .5, pot(420, .2, 43, 40)), (.12, 1, creak(1.9, 24, 70, 44))])), .7)
rat = bp(R.standard_normal(int(.35 * SR)), 900, 4200) * (.4 + .6 * (np.sin(2 * np.pi * 38 * T(.35)) > 0)) * .35
save("lock", room(mix(1.5, [(0, 1, rat), (.33, 1.2, pot(240, .5, 45, 24)), (.36, .8, pot(610, .4, 46, 22)), (.62, .5, pot(500, .3, 47, 30))])), .85)
t = T(1.0); lub = lambda f, d: np.exp(-T(.3) * d) * np.sin(2 * np.pi * f * T(.3) * (1 - .4 * T(.3))); save("heart", lp(mix(1.0, [(.02, 1, lub(58, 17)), (.30, .7, lub(70, 22))]), 220), .85)
# «удар» при виде существа: гулкий низ, нестройные струны, свист дыхания
t = T(7); e = np.minimum(t * 14, 1) * np.exp(-t * .55); y = np.zeros((len(t), 2))
for i, f in enumerate((92.5, 98, 185, 196.7, 311, 329, 349, 622, 661, 698, 740, 1244, 1318)):
    for c in range(2): v = f * (1 + .006 * np.sin(2 * np.pi * (4.7 + .3 * i) * t + c * 2 + i) + .02 * np.exp(-t * 5)); ph = 2 * np.pi * np.cumsum(v) / SR; y[:, c] += (np.sin(ph) + .5 * np.sin(2 * ph) + .33 * np.sin(3 * ph)) / (1 + i * .16) * (.7 + .3 * R.random())
y = y * e[:, None] * .5 + (np.exp(-t * 2.2) * np.sin(2 * np.pi * (38 + 45 * np.exp(-t * 9)) * t) * 5)[:, None] + (bp(R.standard_normal(len(t)), 600, 2600) * e)[:, None] * .5; save("sting", lp(rev(y, 3, .5, 2500), 6000), .95)
t = T(4.5); y = sum(np.sin(2 * np.pi * f * t + 2 * np.sin(2 * np.pi * .8 * t)) for f in (61, 64.8, 122.6)) * np.sin(np.pi * t / 4.5) ** 2; save("dread", rev(y + lp(R.standard_normal(len(t)), 160) * np.sin(np.pi * t / 4.5) ** 2 * 3, 2, .4, 900), .8)
def br(s, lo, hi, a): t = T(s); return bp(R.standard_normal(len(t)), lo, hi) * np.sin(np.pi * t / s) ** 1.4 * a
save("breath", mix(3.4, [(.1, 1, br(1.1, 700, 2600, 1)), (1.55, .8, br(1.5, 350, 1500, 1))]), .4)
# утро: птицы
n = 30 * SR; y = np.zeros((n, 2)); r = np.random.default_rng(5)
for b in range(26):
    f0 = r.uniform(2400, 5200); k = r.uniform(.5, 28); pn = r.uniform(.15, .85); g = 10 ** r.uniform(-1.4, 0); m = r.integers(3, 9); dl = r.uniform(.07, .2); sw = r.uniform(-900, 900); du = r.uniform(.04, .11)
    for i in range(m): t = T(du); c = np.sin(2 * np.pi * np.cumsum(f0 + sw * t / du + 260 * np.sin(2 * np.pi * r.uniform(18, 40) * t)) / SR) * np.sin(np.pi * t / du) ** 1.5 * g; a = int((k + i * dl) * SR); c = c[:max(0, n - a)]; y[a:a + len(c), 0] += c * (1 - pn); y[a:a + len(c), 1] += c * pn
y = rev(y, 1.8, .6, 5000)[:n]; save("birds", loop(y, 1.5), .5)
