"""Тело героя для вида от первого лица: одежда, обувь и кисти рук (human.py, MakeHuman CC0) -> baked/body.bin, textures/body_*.png
Голое тело не выгружается: из кожи берутся только кисти и (для тени) голова.
Формат: int32 костей; на кость: int32 родитель, f32x3 сустав. Затем на руку (левая, правая): f32x3 вперёд, f32x3 ладонь, 5 осей сгиба пальцев f32x3.
Затем int32 частей; на часть: int32 вершин, int32 индексов, pos f32x3, normal f32x3, uv f32x2, кости i32x4, веса f32x4, индексы i32."""
import os, numpy as np, human as H
from PIL import Image, ImageFilter
R = os.path.dirname(os.path.abspath(__file__)) + "/.."; T = H.A + "/textures/"; EYE = 1.60
OUTFIT, SHOE, SKIN = "outfit_male_casualsuit05", "shoes_shoes01", "skin_middleage_caucasian_male_bare.jpg"
V, vt, f, ft = H.shape("male", "young", "averageweight", "averagemuscle", {})
B, W = H.skeleton(V); G = [("hips", None, ["root", "spine05", "pelvis.L", "pelvis.R"], "root"), ("spine", 0, ["spine04", "spine03"], "spine04"), ("chest", 1, ["spine02", "spine01", "breast.L", "breast.R", "neck01", "neck02", "neck03"], "spine02")]
for s in "LR":
    n = len(G); G += [("clav", 2, [f"clavicle.{s}", f"shoulder01.{s}"], f"clavicle.{s}"), ("arm", n, [f"upperarm01.{s}", f"upperarm02.{s}"], f"upperarm01.{s}"), ("fore", n + 1, [f"lowerarm01.{s}"], f"lowerarm01.{s}"), ("fore2", n + 2, [f"lowerarm02.{s}"], f"lowerarm02.{s}"),
        ("hand", n + 3, [f"wrist.{s}"] + [f"metacarpal{i}.{s}" for i in range(1, 5)], f"wrist.{s}")]
    for a in range(1, 6):
        for b in range(1, 4): G.append((f"f{a}{b}", n + 4 if b == 1 else len(G) - 1, [f"finger{a}-{b}.{s}"], f"finger{a}-{b}.{s}"))
    G += [("thigh", 0, [f"upperleg01.{s}", f"upperleg02.{s}"], f"upperleg01.{s}"), ("shin", len(G), [f"lowerleg01.{s}", f"lowerleg02.{s}"], f"lowerleg01.{s}"), ("foot", len(G) + 1, [f"foot.{s}"], f"foot.{s}"), ("toes", len(G) + 2, [k for k in W if k.startswith("toe") and k.endswith("." + s)], f"toe2-1.{s}")]
own = {k: i for i, g in enumerate(G) for k in g[2]}; M = np.zeros((len(V), len(G)))
for k, l in W.items():      # неизвестные кости (лицо) — к груди
    q = k
    while q and q not in own: q = B[q]["parent"]
    j = own.get(q, 2)
    for i, a in l: M[i, j] += a
M /= np.maximum(M.sum(1), 1e-9)[:, None]
def nrm(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)
def part(name, p, uv, fc, fuv, m):
    N = np.zeros_like(p)
    for q in fc: a, b, c, d = p[[q[0], q[1], q[2], q[3 % len(q)]]]; N[q] += np.cross(c - a, d - b) if len(q) == 4 else np.cross(b - a, c - a)
    N = nrm(N); key = {}; o = [[], [], [], [], []]; idx = []
    for q, t in zip(fc, fuv):
        k = []
        for a, b in zip(q, t):
            if (a, b) not in key:
                key[a, b] = len(o[0]); j = np.argsort(-m[a])[:4]; w = m[a][j]; o[0].append(p[a]); o[1].append(N[a]); o[2].append([uv[b][0], 1 - uv[b][1]]); o[3].append(j); o[4].append(w / w.sum())
            k.append(key[a, b])
        for i in range(1, len(k) - 1): idx += [k[0], k[i + 1], k[i]]
    print(name, len(o[0]), "вершин", len(idx) // 3, "треуг."); return o, idx
def worn(n):
    _, p, uv, fc, fuv, dl = H.fit(n, V); r = H.pack(n)[1]; ref = r["refs"].reshape(-1, 3); w = np.clip(r["weights"].reshape(-1, 3), 0, None); m = (M[ref] * w[..., None]).sum(1); return p, uv, fc, fuv, m / np.maximum(m.sum(1), 1e-9)[:, None], dl
c, s = worn(OUTFIT), worn(SHOE); hid = set(c[5].tolist()) | set(s[5].tolist()); hand = np.zeros(len(V))
for i, g in enumerate(G):
    if g[0] in ("hand", "fore2") or g[0][0] == "f" and g[0][1].isdigit(): hand += M[:, i]
near = np.zeros(len(V), bool)
for sd in "LR": near |= np.linalg.norm(V - B[f"wrist.{sd}"]["head"], axis=1) < 2.6
hf = [i for i, q in enumerate(f) if (hand[q] > .5).all() and near[q].all() and not all(k in hid for k in q)]
# из кожи — только острова кистей на развёртке, ничего больше
ha = np.array([[vt[k] for k in ft[i]] for i in hf]); c0 = ha.mean(1); core = np.array([(M[f[i]][:, [j for j, g in enumerate(G) if g[0][0] == "f" and g[0][1].isdigit()]].sum(1) > .9).all() for i in hf]); lo, hi = c0[core].min(0) - .004, c0[core].max(0) + .004; hi[1] += .035
hf = [i for i, q in zip(hf, ha) if (q >= lo).all() and (q <= hi).all()]
hd = [i for i, q in enumerate(f) if (V[q][:, 1] > B["neck01"]["head"][1]).all() and (np.abs(V[q][:, 0]) < 1.2).all()]      # голова: только тень
y0 = min(s[0][:, 1].min(), 1e9); eye = (B["eye.L"]["head"] + B["eye.R"]["head"]) / 2; K = EYE / (eye[1] - y0); C = np.array([0, y0, eye[2]])
print("масштаб", K, "рост", (V[:, 1].max() - y0) * K, "глаза z", eye[2]); tr = lambda p: (np.asarray(p) - C) * K        # ноль — на полу под глазами
P = [part("одежда", tr(c[0]), *c[1:5]), part("обувь", tr(s[0]), *s[1:5]), part("кисти", tr(V), vt, [f[i] for i in hf], [ft[i] for i in hf], M), part("голова", tr(V), vt, [f[i] for i in hd], [ft[i] for i in hd], M)]
# кисти: текстура — только их участок кожи
U = np.array(P[2][0][2]); assert (U.max(0) - U.min(0)).max() < .45, "в вырез попала не только кисть"; lo, hi = U.min(0) - .004, U.max(0) + .004; P[2][0][2] = ((U - lo) / (hi - lo)).tolist(); print("участок кожи", lo.round(3), hi.round(3))
with open(R + "/baked/body.bin", "wb") as o:
    w = lambda a, t: np.asarray(a, t).tofile(o); w([len(G)], "<i4")
    for g in G: w([-1 if g[1] is None else g[1]], "<i4"); w(tr(B[g[3]]["head"]), "<f4")
    for q, sd in enumerate("LR"):
        J = lambda a, b, e="head": B[f"finger{a}-{b}.{sd}"][e]; F = nrm(J(3, 1) - B[f"wrist.{sd}"]["head"]); n = nrm(np.cross(J(5, 1) - J(2, 1), F)) * (1 if sd == "L" else -1)
        n = n if np.dot(J(3, 3, "tail") - J(3, 1), n) > 0 or True else -n; w(F, "<f4"); w(n, "<f4"); print(sd, "вперёд", F.round(2), "ладонь", n.round(2))
        for a in range(1, 6):
            d = nrm(J(a, 3, "tail") - J(a, 1)); t = n if a > 1 else nrm(n * .75 + nrm(J(5, 1) - J(2, 1)) * .65); w(nrm(np.cross(d, t)), "<f4")
    w([len(P)], "<i4")
    for q, idx in P: w([len(q[0]), len(idx)], "<i4"); [w(a, t) for a, t in zip(q, ("<f4", "<f4", "<f4", "<i4", "<f4"))]; w(idx, "<i4")
# ---- текстуры: выцветшая куртка, тёмная рубаха, поношенные джинсы, грязные ботинки
r = np.random.default_rng(5); from scipy.ndimage import gaussian_filter as gf
def ns(n, s): a = gf(r.standard_normal((n, n)), s, mode="wrap"); return a / a.std()
a = np.asarray(Image.open(T + OUTFIT + ".jpg").convert("RGB").resize((1024, 1024), Image.LANCZOS), float) / 255; g = a.mean(-1, keepdims=True)
red = np.clip((a[..., :1] - a[..., 1:2]) * 4, 0, 1); a = a * (1 - red) + red * (g * .8 + .02) * np.array([.75, .8, .95]); blue = np.clip((a[..., 2:] - a[..., :1]) * 5, 0, 1); a = a * (1 - blue) + blue * (g * .62 + a * .16)
d = np.clip(ns(1024, 22) * .5 + ns(1024, 5) * .35 - .4, 0, 1)[..., None]; a = a * (1 - .35 * d) + np.array([.16, .12, .08]) * .35 * d; a *= 1 + ns(1024, .8)[..., None] * .03; blank = np.asarray(Image.open(T + OUTFIT + ".jpg").convert("L").resize((1024, 1024)), float)[..., None] < 6; a = np.where(blank, .10, a)
Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(R + "/textures/body_cloth.png"); Image.open(T + OUTFIT + "_normal.jpg").convert("RGB").resize((1024, 1024), Image.LANCZOS).save(R + "/textures/body_cloth_n.png")
a = np.asarray(Image.open(T + "outfit_" + SHOE[6:] + ".jpg").convert("RGB").resize((512, 512), Image.LANCZOS), float) / 255; d = np.clip(ns(512, 14) * .5 + ns(512, 3) * .4 + .1, 0, 1)[..., None]; a = (a * .55 + a.mean(-1, keepdims=True) * .30) * (1 - .55 * d) + np.array([.20, .155, .11]) * .55 * d; Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(R + "/textures/body_shoe.png")
im = Image.open(T + SKIN).convert("RGB"); n = im.size[0]; im = im.crop((int(lo[0] * n), int(lo[1] * n), int(hi[0] * n), int(hi[1] * n))); print("кожа кистей", im.size)
from PIL import ImageDraw
sz = im.size; mk = Image.new("L", sz); dr = ImageDraw.Draw(mk); uu = P[2][0][2]      # всё вне кистей закрашиваем ровным тоном
for i in range(0, len(P[2][1]), 3): dr.polygon([(uu[k][0] * sz[0], uu[k][1] * sz[1]) for k in P[2][1][i:i + 3]], fill=255)
mk = mk.filter(ImageFilter.MaxFilter(9)); im = Image.composite(im, Image.new("RGB", sz, (190, 140, 115)), mk); a = np.asarray(im.resize((512, 512), Image.LANCZOS), float) / 255; g = a.mean(-1); hf_ = g - gf(g, 6); a = np.clip(a * .76 + (g - gf(g, 40))[..., None] * .45 + hf_[..., None] * .7, .03, 1) * np.array([.98, .93, .90])
d = np.clip(ns(512, 9) * .4 + ns(512, 2) * .3 - .3, 0, 1)[..., None]; a = a * (1 - .14 * d); Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(R + "/textures/body_hand.png")
q = gf(g, .8) * 1.0 + ns(512, 1.2) * .006; gy, gx = np.gradient(q); nn = np.stack([-gx * 16, gy * 16, np.ones_like(q)], -1); nn /= np.linalg.norm(nn, axis=-1, keepdims=True); Image.fromarray(((nn * .5 + .5) * 255).astype(np.uint8)).save(R + "/textures/body_hand_n.png")
