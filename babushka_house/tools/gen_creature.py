"""Существо: человеческое тело (human.py, MakeHuman CC0) -> истощение, вытягивание, поза -> baked/creature.bin
Формат: int32 вершин, int32 индексов, затем pos f32x3, normal f32x3, uv f32x2, вес f32x4 (голова, дыхание, качание, глазница), индексы i32"""
import numpy as np, human as H, os
from collections import defaultdict
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../baked/creature.bin")
V, vt, f, ft = H.shape("male", "old", "minweight", "minmuscle", race="caucasian", young=.35, details={
    "cheek/*-cheek-inner-decr": 1.6, "cheek/*-cheek-volume-decr": 1.4, "cheek/*-cheek-bones-incr": 1.2, "nose/nose-volume-decr": .8, "nose/nose-scale-depth-decr": 1., "eyes/*-eye-push1-in": .8, "eyes/*-eye-push2-in": .8,
    "ears/*-ear-scale-decr": 1., "mouth/mouth-scale-horiz-incr": .8, "mouth/mouth-upperlip-volume-decr": 1., "mouth/mouth-lowerlip-volume-decr": 1., "chin/chin-width-decr": .8, "forehead/forehead-temple-decr": 1.})
W = H.skeleton(V)[1]
def weight(names):
    w = np.zeros(len(V))
    for k in names:
        for i, a in W[k]: w[i] += a
    return np.clip(w, 0, 1)
heads = [k for k in W if k == "head" or k.startswith(("jaw", "eye", "orbic", "ori", "ocul", "levat", "rison", "risor", "special", "tongue", "temporal"))]
hw = weight(heads)
# истощение: стягиваем туловище, руки и ноги к оси костей
B = H.skeleton(V)[0]
def thin(bones, k):
    global V
    for b in bones:
        w = weight([b]); h, t = B[b]["head"], B[b]["tail"]; d = (t - h) / np.linalg.norm(t - h); r = V - h; a = np.outer(r @ d, d); V = V - (r - a) * (w * (1 - k))[:, None]
for s in "LR": thin([f"upperarm01.{s}", f"upperarm02.{s}"], .72); thin([f"lowerarm01.{s}", f"lowerarm02.{s}"], .74); thin([f"upperleg01.{s}", f"upperleg02.{s}"], .70); thin([f"lowerleg01.{s}", f"lowerleg02.{s}"], .72)
c = V[:, 0]; sp = weight(["spine01", "spine02", "spine03", "spine04", "spine05", "root", "pelvis.L", "pelvis.R", "breast.L", "breast.R"]); waist = weight(["spine04", "spine03", "spine05"])
V[:, 0] = c * (1 - .16 * sp - .10 * waist); V[:, 2] -= (V[:, 2] - .2) * (.14 * sp + .22 * waist)
pel = weight(["pelvis.L", "pelvis.R", "root", "spine05", "upperleg01.L", "upperleg01.R"]); V[:, 0] *= 1 - .20 * pel; V[:, 0] *= 1 - .10 * hw; y0 = V[hw > .5][:, 1].min(); V[:, 1] += hw * (V[:, 1] - y0) * .10                      # узкая вытянутая голова
# удлинение и поза
S = {}; P = {}
for s, q in (("L", 1), ("R", -1)):
    for k in ("upperarm01", "upperarm02"): S[f"{k}.{s}"] = 1.22
    for k in ("lowerarm01", "lowerarm02"): S[f"{k}.{s}"] = 1.62
    for k in ("upperleg01", "upperleg02"): S[f"{k}.{s}"] = 1.22
    for k in ("lowerleg01", "lowerleg02"): S[f"{k}.{s}"] = 1.30
    for a in range(1, 6):
        for b in range(1, 4): S[f"finger{a}-{b}.{s}"] = 1.0 + .38 * b * (.7 if a == 1 else 1); P[f"finger{a}-{b}.{s}"] = H.rot((0, 0, 1), -q * (4 + 5 * b + 2 * a))
    P[f"clavicle.{s}"] = H.rot((0, 0, 1), -q * 9); P[f"upperarm01.{s}"] = H.rot((1, 0, 0), 4) @ H.rot((0, 0, 1), -q * (31 if q > 0 else 34)); P[f"lowerarm01.{s}"] = H.rot((1, 0, 0), -16 if q > 0 else -9); P[f"wrist.{s}"] = H.rot((1, 0, 0), 10)
    P[f"upperleg01.{s}"] = H.rot((1, 0, 0), -4 if q > 0 else 2) @ H.rot((0, 0, 1), -q * 2.5); P[f"lowerleg01.{s}"] = H.rot((1, 0, 0), 7 if q > 0 else 3); P[f"foot.{s}"] = H.rot((1, 0, 0), -4)
S.update({"neck01": 1.35, "neck02": 1.35, "neck03": 1.3, "spine03": 1.12, "spine04": 1.15})
P.update({"spine02": H.rot((1, 0, 0), 9), "spine01": H.rot((1, 0, 0), 9), "neck01": H.rot((1, 0, 0), 8), "neck02": H.rot((1, 0, 0), -6), "head": H.rot((1, 0, 0), -12) @ H.rot((0, 0, 1), 9)})
V = H.pose(V, P, S)
# глазницы
J = H.skeleton(V)[0]; eyes = [J["eye.L"]["head"], J["eye.R"]["head"]]; up = J["head"]["tail"] - J["head"]["head"]
pit = np.zeros(len(V))
for e in eyes: pit = np.maximum(pit, np.exp(-(np.linalg.norm((V - e - np.array([0, 0, .12])) * [1, 1, .7], axis=1) / .30) ** 2.4))
F = [i for i in range(len(f))]
y0 = V[sorted({k for q in f for k in q})][:, 1].min(); H0 = V[sorted({k for q in f for k in q})][:, 1].max() - y0; K = 2.55 / H0
print("рост исходный, дм:", H0, "глаза:", [((e - [0, y0, 0]) * K).round(3).tolist() for e in eyes], "шея:", ((J["neck02"]["head"] - [0, y0, 0]) * K).round(3).tolist())
V = V - [0, y0, 0]; V *= K
N = np.zeros_like(V)
for q in f: a, b, c, d = V[q]; N[q] += np.cross(c - a, d - b)
N /= np.maximum(np.linalg.norm(N, axis=1), 1e-9)[:, None]
br = weight(["spine01", "spine02", "breast.L", "breast.R"]); sw = np.clip((V[:, 1] - .9) / 1.6, 0, 1)
key = {}; pos, nor, uv, col, idx = [], [], [], [], []
for q, t in zip(f, ft):
    k = []
    for a, b in zip(q, t):
        if (a, b) not in key: key[a, b] = len(pos); pos.append(V[a]); nor.append(N[a]); uv.append([vt[b][0], 1 - vt[b][1]]); col.append([hw[a], br[a], sw[a], pit[a]])
        k.append(key[a, b])
    idx += [k[0], k[2], k[1], k[0], k[3], k[2]]
with open(OUT, "wb") as o:
    np.array([len(pos), len(idx)], "<i4").tofile(o)
    for a in (pos, nor, uv, col): np.array(a, "<f4").tofile(o)
    np.array(idx, "<i4").tofile(o)
print(len(pos), "вершин", len(idx) // 3, "треугольников")
