"""Сборка человека из открытых данных MakeHuman (CC0). Пути задаются переменными MH_DATA и MH_ASSETS."""
import os, json, gzip, struct
import numpy as np
D = os.environ.get("MH_DATA", "/home/user/makehumancommunity/makehuman/makehuman/data")      # клон makehumancommunity/makehuman
A = os.environ.get("MH_ASSETS", "")                                                         # npm-пакет ara3d-data, папка assets

def load_base():
    v, vt, f, ft, g = [], [], [], [], ""
    for l in open(D + "/3dobjs/base.obj"):
        s = l.split()
        if not s: continue
        if s[0] == "v": v.append([float(x) for x in s[1:4]])
        elif s[0] == "vt": vt.append([float(x) for x in s[1:3]])
        elif s[0] == "g": g = s[1]
        elif s[0] == "f" and g == "body":
            q = [p.split("/") for p in s[1:]]; f.append([int(p[0]) - 1 for p in q]); ft.append([int(p[1]) - 1 for p in q])
    return np.array(v), np.array(vt), f, ft

def target(v, name, w):
    for l in open(f"{D}/targets/{name}.target"):
        if l[0] == "#" or not l.strip(): continue
        i, x, y, z = l.split(); v[int(i)] += w * np.array([float(x), float(y), float(z)])

def shape(sex, age, weight="averageweight", muscle="averagemuscle", details={}, race="caucasian", young=0.0):
    """young — доля «молодого» облика, подмешанная к возрасту age"""
    V, vt, f, ft = load_base(); v = V.copy()
    for a, w in ((age, 1 - young), ("young", young)):
        if w <= 0: continue
        target(v, f"macrodetails/{race}-{sex}-{a}", w); target(v, f"macrodetails/universal-{sex}-{a}-{muscle}-{weight}", w)
    for k, w in details.items():
        for n in ((k.replace("*", "l"), k.replace("*", "r")) if "*" in k else (k.replace("@", "left"), k.replace("@", "right")) if "@" in k else (k,)): target(v, n, w)
    return v, vt, f, ft

def pack(name):
    d = gzip.open(f"{A}/proxies/{name}.pack").read(); n = struct.unpack("<I", d[4:8])[0]; h = json.loads(d[8:8 + n]); o = 8 + n; o += (4 - o % 4) % 4; r = {}
    T = {"Uint32Array": "<u4", "Float32Array": "<f4", "Uint8Array": "u1", "Uint16Array": "<u2"}
    for a in h["arrays"]: r[a["name"]] = np.frombuffer(d, T[a["type"]], a["length"], o + a["offset"])
    return h["meta"], r

def fit(name, V):
    """Надевает деталь (волосы, одежда, глаза) на вершины тела V"""
    m, r = pack(name); ref = r["refs"].reshape(-1, 3); w = r["weights"].reshape(-1, 3); off = r["offsets"].reshape(-1, 3).astype(float).copy()
    for i, (a, b, den) in enumerate(m["scale"]): off[:, i] *= abs(V[int(a), i] - V[int(b), i]) / den
    p = (V[ref] * w[..., None]).sum(1) + off; f, ft, k = [], [], 0
    for n in r["faceSizes"].tolist(): f.append(r["faceVerts"][k:k + n].tolist()); ft.append(r["faceUVs"][k:k + n].tolist()); k += n
    return m, p, r["uvs"].reshape(-1, 2), f, ft, r["deleteVerts"]

def skeleton(V):
    s = json.load(open(D + "/rigs/default.mhskel")); w = json.load(open(D + "/rigs/default_weights.mhw"))["weights"]
    J = {k: V[i].mean(0) for k, i in s["joints"].items()}
    return {k: dict(head=J[b["head"]], tail=J[b["tail"]], parent=b["parent"]) for k, b in s["bones"].items()}, w

def rot(axis, deg):
    a = np.array(axis, float); a /= np.linalg.norm(a); t = np.radians(deg); K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + np.sin(t) * K + (1 - np.cos(t)) * K @ K

def pose(V, P, scale={}):
    """P: кость -> матрица поворота (в мировых осях), scale: кость -> во сколько раз удлинить. Возвращает вершины."""
    b, w = skeleton(V); M = {}
    def mt(k):
        if k in M: return M[k]
        p = b[k]["parent"]; Rp, tp, ex = mt(p) if p else (np.eye(3), np.zeros(3), np.zeros(3)); h = b[k]["head"]; R = Rp @ P.get(k, np.eye(3))
        nh = Rp @ h + tp; q = scale.get(p, 1.) if p else 1.
        if q != 1: hp = b[p]["head"]; d = b[p]["tail"] - hp; nh = nh + Rp @ (d * (q - 1) * np.clip(np.dot(h - hp, d) / np.dot(d, d), 0, 1.0))
        M[k] = (R, nh - R @ h, None); return M[k]
    o = np.zeros_like(V); s = np.zeros(len(V))
    for k, l in w.items():
        R, t, _ = mt(k); i = np.array([a for a, _ in l], int); c = np.array([a for _, a in l]); X = V[i]; Y = X @ R.T + t; q = scale.get(k, 1.)
        if q != 1: h = b[k]["head"]; d = b[k]["tail"] - h; Y = Y + (np.clip((X - h) @ d / (d @ d), 0, 1)[:, None] * d * (q - 1)) @ R.T
        o[i] += Y * c[:, None]; s[i] += c
    m = s > 1e-6; o[m] /= s[m][:, None]; o[~m] = V[~m]; return o
