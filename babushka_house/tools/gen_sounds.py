"""Звуки игры из настоящих записей (все CC0, см. sounds/CREDITS.md). Нужны numpy, scipy, ffmpeg.
SND_ESC — папка audio набора ESC-50 (github.com/karolpiczak/ESC-50, только клипы с пометкой CC0),
SND_GSE — папка public/sounds npm-пакета game-sound-effects. python gen_sounds.py [имя ...]"""
import numpy as np, subprocess, os, sys, re
from scipy.signal import butter, sosfilt, sosfiltfilt, resample_poly, fftconvolve
SR = 32000; R = np.random.default_rng(7); OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../sounds"); E, G = os.environ["SND_ESC"], os.environ["SND_GSE"]; USED = set(); ONLY = sys.argv[1:]
def rd(n):
    USED.add(n); f = f"{G}/{n}.mp3" if "/" in n else f"{E}/{n}.wav"
    x = np.frombuffer(subprocess.run(["ffmpeg", "-v", "error", "-i", f, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout, "<f4").astype(float); nz = np.nonzero(np.abs(x) > 1e-4)[0]; x = x[nz[0]:nz[-1] + 1]; return x / np.abs(x).max()
def flt(x, f, kind, o=2): return sosfiltfilt(butter(o, f, kind, fs=SR, output="sos"), x)
def hp(x, f): return flt(x, f, "high")
def lp(x, f): return flt(x, f, "low")
def pit(x, k): q = int(round(1000 / k)); return resample_poly(x, q, 1000)          # k < 1 — ниже и медленнее
def cut(x, a, b, fi=.004, fo=.06): x = x[int(a * SR):int(b * SR)].copy(); n, m = max(int(fi * SR), 1), min(int(fo * SR), len(x)); x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m) ** 1.5; return x
def nrm(x, pk=1.): return x / np.abs(x).max() * pk
def gate(x, thr=-38, soft=14):       # убираем шум записи: приглушаем то, что тише порога, по полосам
    n = 1024; h = 256; w = np.hanning(n); P = np.pad(x, (n, n)); k = (len(P) - n) // h; F = np.array([np.fft.rfft(P[i * h:i * h + n] * w) for i in range(k)]); M = np.abs(F); fl = np.percentile(M, 12, 0) * 1.8 + M.max() * 10 ** (thr / 20) * .1; g = np.clip((M / fl - 1) / 1.6, .03, 1); g = (g + np.roll(g, 1, 0) + np.roll(g, -1, 0)) / 3
    y = np.zeros(len(P)); s = np.zeros(len(P))
    for i in range(k): y[i * h:i * h + n] += np.fft.irfft(F[i] * g[i], n) * w; s[i * h:i * h + n] += w * w
    return (y / np.maximum(s, .1))[n:n + len(x)]
def hits(x, gap=.22, lvl=.22):       # начала ударов
    n = 160; e = np.sqrt(np.convolve(x ** 2, np.ones(n) / n, "same"))[::n]; e /= e.max(); o = []; last = -9
    for i in range(2, len(e) - 1):
        if e[i] > lvl and e[i] > 1.9 * e[max(0, i - 6):i - 1].mean() and (i - last) * n / SR > gap: o.append(max(i - 3, 0) * n); last = i
    return o
def slices(x, ln, **k): return [cut(x, a / SR, min(a / SR + ln, len(x) / SR), .002, ln * .45) for a in hits(x, **k) if a / SR + ln * .6 < len(x) / SR]
def shelf(x, f, k): return hp(x, 70) + k * hp(x, f)       # чтобы низкий звук был слышен и в телефоне
def ir(s, f, seed): t = np.arange(int(s * SR)) / SR; return lp(np.random.default_rng(seed).standard_normal(len(t)), f) * np.exp(-t * 6.5 / s)
def room(x, wet=.22, s=.45, f=3200): r = ir(s, f, 5); r /= np.sqrt((r ** 2).sum()); y = np.concatenate([x, np.zeros(len(r) - 1)]); return y + fftconvolve(x, r)[:len(y)] * wet
def mix(s, L): y = np.zeros(int(s * SR)); [np.add.at(y, slice(int(a * SR), min(int(a * SR) + len(x), len(y))), x[:max(0, len(y) - int(a * SR))] * g) for a, g, x in L]; return y
def bed(src, s, seed, seg=3.6, pits=(1,)):        # длинный фон из коротких записей: куски в случайном порядке с плавными стыками, замкнуто в петлю
    r = np.random.default_rng(seed); n = int(s * SR); y = np.zeros((n, 2)); h = seg / 2; k = int(round(s / h)); h = s / k; m = int(h * 2 * SR); w = np.sin(np.pi * np.arange(m) / m); src = [pit(x, p) for x in src for p in pits]
    src = [x / np.sqrt((x ** 2).mean()) for x in src if len(x) > m + 100]
    for c in range(2):
        for i in range(k): x = src[r.integers(len(src))]; a = r.integers(len(x) - m); y[(int(i * h * SR) + np.arange(m)) % n, c] += x[a:a + m] * w * r.uniform(.75, 1.15)
    return y * [1, 1] + y[:, ::-1] * .35
def save(n, x, pk=.8):
    if ONLY and not any(re.fullmatch(o, n) for o in ONLY): return
    x = x / np.abs(x).max() * pk; ch = 1 if x.ndim == 1 else 2
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-", "-c:a", "libvorbis", "-q:a", "4", "-map_metadata", "-1", f"{OUT}/{n}.ogg"], input=x.astype("<f4").tobytes(), check=True); print(n, "%.2f с" % (len(x) / SR), flush=True)
def flat(y, a=.6): e = np.sqrt(np.convolve((y if y.ndim == 1 else y.mean(1)) ** 2, np.ones(SR) / SR, "same")) + 1e-3; g = (e / e.mean()) ** -a; return y * (g if y.ndim == 1 else g[:, None])
Q, C, I = "opengameart/", "rpg-audio/", "impact-sounds/"
# ---- шаги: старые половицы (со скрипом) и листва с гравием
w = [nrm(s) for n in ("4-198962-A-25", "4-198962-B-25") for s in slices(gate(hp(rd(n), 55)), .42, gap=.35)]; sq = [nrm(s) for s in slices(gate(hp(rd("5-51149-A-25"), 60)), .40, gap=.3)]; w = sorted(w, key=lambda s: -(s ** 2).sum())[:8]
print("срезов: дерево", len(w), "скрип", len(sq))
for i in range(8): x = w[i % len(w)]; q = sq[(i * 3) % len(sq)]; save(f"step_wood{i + 1}", nrm(shelf(mix(.46, [(0, 1, x), (.012, .55 if i % 3 else .95, q)]), 280, 1.6)), .75)
g = [nrm(s) for n in ("4-218304-A-25", "4-218304-B-25") for s in slices(hp(gate(rd(n)), 140), .40, gap=.35, lvl=.15)]; g = sorted(g, key=lambda s: (s[-len(s) // 3:] ** 2).sum() / (s ** 2).sum())[:8]
for i in range(8): x = g[i % len(g)]; save(f"step_grass{i + 1}", mix(.42, [(0, 1, x), (0, .35, lp(nrm(cut(rd(Q + "leaves-2"), i * .15, i * .15 + .35, .03, .2)), 6000))]), .6)
# ---- ветер, лес, дом
save("wind_out", flat(bed([hp(rd(n), 40) for n in ("3-117504-A-16", "3-117504-B-16")], 40, 1, 4.2, (1, .84)) + .6 * bed([hp(rd(Q + "wind-4"), 60)], 40, 11, 5, (1, .9)), .3), .75)
wi = bed([rd("5-179496-A-16"), rd("5-179496-B-16")], 40, 2, 4.4, (1, .8, .9)); ro = bed([rd("5-117773-A-16")], 40, 3, 4, (1, .7)); save("wind_in", np.stack([lp(wi[:, c], 900) * .8 + lp(ro[:, c], 300) * .8 for c in (0, 1)], 1), .7)
save("leaves", flat(bed([hp(rd("1-29532-A-16"), 700)], 24, 4, 3.8, (1, .9, 1.1)), .2), .5)
ro = bed([rd("5-117773-A-16")], 36, 6, 6, (.33, .42)); save("drone", np.stack([lp(ro[:, c], 170) for c in (0, 1)], 1), .7)
save("fire", flat(bed([hp(rd(n), 90) for n in ("3-158476-A-12", "4-182368-A-12")], 20, 8, 4).mean(1), .3), .75)
save("crickets", bed([hp(rd("4-181362-A-13"), 1500), hp(rd("4-202749-A-13"), 1500)], 24, 9, 4), .4)
b = bed([hp(rd(n), 900) for n in ("4-223127-A-14", "3-181132-A-14", "4-182795-A-14")], 30, 10, 4.4); b = b / np.abs(b).max()
cr = room(lp(hp(gate(rd("1-75162-A-9")), 400), 3500), 1.2, 2.2); th = room(hp(gate(rd("2-122616-A-14")), 1200), .7, 1.4)
for x, a, l, r in ((th, 3, .45, .18), (cr, 13, .10, .32), (th, 20, .12, .3)): b[(int(a * SR) + np.arange(len(x))) % len(b)] += nrm(x)[:, None] * [l, r]
save("birds", b, .55)
# ---- часы: тик-так из настоящего хода
x = hp(gate(rd("1-62849-A-38")), 120); k = slices(x, .22, gap=.3, lvl=.2); k = sorted(k, key=lambda s: -np.abs(s).max())[:2]; save("clock", mix(4, [(i, .95 if i % 2 else 1, lp(nrm(k[i % 2]) if i % 2 else pit(nrm(k[0]), .93), 7000)) for i in range(4)]), .7)
# ---- скрипы дома, кровати, досок
a, b2, k1, k2, pr, dr = (gate(hp(rd(n), 90)) for n in ("2-91912-A-33", "2-91912-B-33", "3-103401-A-33", "3-103401-D-33", "5-191497-A-33", "3-94355-A-33"))
save("creak1", room(cut(b2, 2.2, 3.7, .05, .3)), .7); save("creak2", room(nrm(cut(k1, .25, 1.05, .03, .2))), .7); save("creak3", room(pit(cut(dr, .15, 2.7, .08, .5), .86)), .7); save("creak4", room(cut(pr, 2.9, 4.1, .05, .2)), .7); save("creak5", room(cut(a, .1, 1.1, .05, .25)), .6); save("creak6", room(pit(cut(b2, .3, 1.15, .04, .2), .8)), .7)
# ---- глухой стук в стене; тяжёлый шаг по крыльцу
kn = slices(rd("3-144510-A-30"), .3, gap=.12); save("knock", room(lp(pit(nrm(kn[0]), .72), 1500), .5, .7), .7)
for i in range(3): save(f"thud{i + 1}", room(mix(1.1, [(0, 1, shelf(lp(pit(nrm(w[i]), .62), 1300), 220, 1.0)), (.0, .9, nrm(lp(rd(f"{Q}ground_slam-{(1, 4, 3)[i]}"), 260))), (.10, .5, pit(nrm(sq[(i * 2 + 1) % len(sq)]), .7))]), .35, .6, 1500), .85)
# ---- посуда
d1, d3, p3, p5, p2, m1, m2, m3 = (rd(n) for n in (Q + "dishes-1", Q + "dishes-3", "freesound/porcelain-3", "freesound/porcelain-5", "freesound/porcelain-2", C + "metalPot1", C + "metalPot2", C + "metalPot3"))
save("dish1", room(mix(2.6, [(0, .8, d1), (1.25, .7, p3), (1.62, .25, p5)]), .35, .7), .8)
save("dish2", room(mix(2.6, [(0, 1, m1), (.55, .5, p2), (1.05, .7, d3), (1.35, .35, m3)]), .35, .7), .85)
ro = [(1.15 + i * .085 + .0022 * i * i, .30 * (1 - i / 26) * (1 + .3 * np.sin(i * 1.7)), pit(cut(nrm(m1), .52, .60, .001, .05), 1 + .05 * np.sin(i))) for i in range(24)]
save("dish3", room(mix(4.2, [(0, 1, m2), (.02, .7, nrm(lp(rd(I + "impactMetal_heavy_000"), 5000))), (.16, .6, p2), (.36, .75, m3), (.62, .45, m1), (.98, .4, pit(m2, 1.12))] + ro + [(3.3, .25, pit(m3, .9))]), .35, .7), .9)
# ---- дверь, засов
op = gate(hp(rd("4-107117-A-33"), 80)); cl = gate(rd("4-132839-A-33")); la, uc, u2, u3, mc = (rd(n) for n in (C + "metalLatch", Q + "unlock-2", Q + "unlock-1", Q + "unlock-3", C + "metalClick")); do = rd("2-118624-A-30")
save("door_open", room(mix(2.7, [(0, .8, la), (.05, .5, nrm(cut(do, 0, .35))), (.16, .9, nrm(cut(op, .4, 2.3, .06, .5)))]), .25, .6), .75)
save("door_close", room(mix(1.9, [(.02, .45, nrm(cut(cl, .5, 1.25, .05, .12))), (.74, 1, nrm(lp(rd(C + "doorClose_4"), 4500))), (.75, .9, nrm(lp(pit(nrm(kn[1]), .55), 700))), (.77, .5, nrm(cut(do, .2, .8))), (.86, .25, la)]), .4, .8, 2500), .95)
save("lock", room(mix(1.4, [(0, .45, uc), (.22, .5, u3), (.33, 1, la), (.35, .7, nrm(lp(kn[0], 1800))), (.42, .4, mc)]), .3, .5), .85)
save("click", cut(nrm(rd("ui-audio/switch2")), 0, .12, .001, .04), .5)
for i in range(3): save(f"cloth{i + 1}", lp(rd(f"{C}cloth{i + 1}"), 5000), .5)
# ---- вторая ночь: удары в дверь, когти, лампа, бумага, крик, быстрые шлепки ладоней по земле, калитка
bang = nrm(lp(rd(C + "doorClose_4"), 3000)); gs = nrm(lp(rd(Q + "ground_slam-2"), 420))
save("bang", room(mix(1.5, [(0, 1, pit(bang, .8)), (0, .9, gs), (.0, .7, pit(nrm(kn[1]), .5)), (.05, .45, la), (.10, .3, nrm(cut(do, .2, .8)))]), .5, .9, 2200), .97)
sw1 = hp(gate(rd(Q + "sawing-1")), 500); save("scratch", room(lp(pit(cut(sw1, 0, min(1.6, len(sw1) / SR), .02, .3), .55), 5200), .4, .7), .7)
save("lamp_out", room(mix(1.6, [(0, .8, nrm(hp(rd("freesound/lighter-2"), 300))), (.12, .6, nrm(hp(cut(rd(Q + "hiss-1"), 0, .7, .01, .5), 1500)))]), .2, .4), .6)
save("paper", mix(1.2, [(0, 1, rd(Q + "paper-1"))]), .5); save("page", mix(1.0, [(0, 1, rd(Q + "page_turn-2"))]), .5)
sc = nrm(hp(rd(Q + "scream-1"), 200)); ro2 = nrm(lp(rd(Q + "roar-2"), 2500))
save("scream", room(np.tanh(1.6 * mix(3.0, [(0, 1, pit(sc, .62)), (0, .8, pit(sc, .81)), (.0, .9, pit(ro2, .7)), (0, .9, nrm(rd(Q + "sting-2")))])), .4, 1.6, 4000), .98)
z1, z2 = nrm(rd(Q + "zombie-1")), nrm(rd(Q + "zombie-3")); save("growl1", room(lp(pit(z1, .72), 3200), .4, .9), .8); save("growl2", room(lp(pit(z2, .66), 3000), .4, .9), .8)
for i in range(4): save(f"crawl{i + 1}", shelf(mix(.5, [(0, 1, pit(g[i], .8)), (0, .8, nrm(lp(pit(nrm(w[i]), .8), 900))), (.01, .25, nrm(hp(cut(rd(Q + "slap-1"), 0, .2, .002, .1), 400)))]), 260, 1.2), .8)
gt = hp(gate(rd("freesound/gate-2")), 120); save("gate", room(cut(gt, 0, min(2.4, len(gt) / SR), .02, .4), .15, .5), .7)
ga = rd("freesound/gasp-1"); save("gasp", lp(hp(ga, 200), 6000), .6); save("breath_run", lp(hp(rd("1-18631-A-23"), 250), 6000), .5)
# ---- дальние голоса
o = hp(gate(rd("freesound/owl-1")), 150); save("owl", room(o, .9, 2.4, 1500), .6); d = lp(hp(gate(rd("2-122104-A-0")), 200), 1800); save("dog", room(d, .9, 2.6, 1200), .6); save("howl", room(lp(rd("freesound/wolf_howl-1"), 1300), 1.2, 3.2, 1000), .55)
# ---- тело и страх
h = lp(rd(Q + "heartbeat-1"), 220); q = hits(h, .1, .2); print("удары сердца", [round(z / SR, 2) for z in q]); one = nrm(cut(h, q[0] / SR, q[0] / SR + .17, .004, .08)); q = mix(.82, [(.02, 1, one), (.27, .7, pit(one, 1.12))]); save("heart", lp(np.tanh(q * 3) + .5 * np.abs(q), 420) - np.mean(np.abs(q)) * .5, .85)
b = hp(gate(rd("3-166125-A-23"), -30), 260); save("breath", cut(b, 0, 4.8, .1, .3), .5)
sl = pit(gate(rd("4-132839-A-33")), .27); lo = lp(rd("5-117773-A-16"), 220); ev = lambda x, p: x * np.sin(np.pi * np.linspace(0, 1, len(x)) ** p) ** 1.5
save("dread", mix(7, [(0, .8, nrm(ev(cut(lp(sl, 700), 2, 9), 1.6))), (1, .7, nrm(ev(pit(lo, .8), 1.4)))]), .8)
sl2 = pit(gate(rd("2-91912-B-33")), .22)
save("sting", shelf(mix(7.5, [(0, 1, nrm(rd(Q + "sting-4"))), (0, .7, nrm(rd(Q + "sting-2"))), (0, .9, nrm(lp(pit(rd(Q + "ground_slam-2"), .4), 400))), (.1, .5, nrm(ev(cut(lp(sl2, 1600), 9.5, 16), .5))), (.2, .5, nrm(ev(pit(lo, .75), .6)))]), 260, 1.8), .95)
t = np.arange(8 * SR) / SR; b = sum(a * np.sin(2 * np.pi * f * t + p) for f, a, p in ((100, 1, 0), (200, .6, 1), (300, .4, 2), (400, .3, .5), (700, .2, 1.5), (1100, .1, 0))); save("buzz", b * (1 + .12 * np.sin(2 * np.pi * .5 * t)) + .1 * hp(R.standard_normal(len(t)), 2000), .5)       # гул лампочки — сеть 50 Гц
if not ONLY:
    L = dict(re.findall(r"\[(\S+?)\.ogg\]: clip derived from (.+?) \[CC0\]", open(E + "/../LICENSE").read()))
    with open(OUT + "/CREDITS.md", "w") as f:
        f.write("# Откуда звуки\n\nВсе записи — CC0 (общественное достояние): можно свободно использовать, указывать авторов не обязательно. Спасибо им!\n\n## Freesound, через набор ESC-50 (github.com/karolpiczak/ESC-50)\n")
        for n in sorted(u for u in USED if "/" not in u): f.write(f"- {L[n.rsplit('-', 1)[0]]}\n")
        f.write("\n## Kenney (kenney.nl), OpenGameArt и Freesound, через npm-пакет game-sound-effects\n" + "".join(f"- {n}\n" for n in sorted(u for u in USED if "/" in u)) + "\n## Голос\nvoice1–voice5 — синтез речи RHVoice (github.com/RHVoice/RHVoice, голос «elena», LGPL), обработан скриптом tools/gen_voice.py\n")
# ---- шаг в лужу и в грязь
sp, sq2 = [hp(rd(f"{Q}splash-{i}"), 120) for i in (1, 2, 5)], [hp(rd(f"{Q}squish-{i}"), 90) for i in (1, 3, 4, 5)]; dp = nrm(lp(rd(Q + "splash-4"), 1200))
for i in range(5): save(f"step_water{i + 1}", lp(mix(.75, [(0, .9, nrm(pit(sp[i % 3], (.78, .70, .84, .92, .62)[i]))), (.0, .5, pit(dp, .9 + .05 * i)), (.09, .3, nrm(pit(sp[(i + 1) % 3], 1.1)))]), 7000), .7)
for i in range(4): save(f"step_mud{i + 1}", lp(mix(.45, [(0, 1, nrm(pit(sq2[i], (.62, .7, .58, .66)[i]))), (0, .5, nrm(lp(g[i], 1500)))]), 3800), .6)
