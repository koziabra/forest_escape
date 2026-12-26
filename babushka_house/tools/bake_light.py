#!/usr/bin/env python3
"""Запекает рассеянный свет в воксельный объём (3 отскока).
1) godot --headless --path . -s tools/dump_solids.gd   2) python3 tools/bake_light.py"""
import json, os, struct, sys
import numpy as np
from numba import njit, prange
from scipy.ndimage import distance_transform_edt, gaussian_filter
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
S = json.load(open(R + "/build/solids.json")); VX = 0.125; ALB = 0.38
os.makedirs(R + "/baked", exist_ok=True)
VOL = {"house": ((-7, -.25, -6), (112, 52, 108), ("lamp", "porch", "icon_l")), "banya": ((8.5, -.25, -6.5), (64, 34, 56), (None, None, "ember")), "nura": ((-1.5, -.25, 27.5), (80, 34, 72), ("nlamp", None, None))}
HUTS = [(-24., 8.5, 3.8, 3.1), (29.5, 8., 4.2, 3.3), (-15., 31.5, 3.7, 3.), (19.5, 31., 3.6, 3.)]      # как в village.gd: центр x, z, полуширина, полуглубина
for i, (x, z, a, b) in enumerate(HUTS): VOL[f"hut{i}"] = ((x - a - 1.6, -.25, z - b - 1.6), (int((2 * a + 3.2) / .125), 34, int((2 * b + 3.2) / .125)), ("hcandle" if i == 1 else None, None, None))
if len(sys.argv) > 1: VOL = {k: VOL[k] for k in sys.argv[1:]}

def occupancy(mn, d):
    occ = np.zeros(d, bool); mn = np.array(mn)
    for b in S["boxes"]:
        B = np.array(b[:9]).reshape(3, 3); o = np.array(b[9:12]); h = np.array(b[12:]) / 2
        ext = np.abs(B * h[:, None]).sum(0); lo = np.floor((o - ext - mn) / VX - 1).astype(int).clip(0, d); hi = np.ceil((o + ext - mn) / VX + 1).astype(int).clip(0, d)
        if (hi <= lo).any(): continue
        g = np.stack(np.meshgrid(*[np.arange(lo[i], hi[i]) for i in range(3)], indexing="ij"), -1); p = (g + .5) * VX + mn - o
        # тонкие стены не должны «проваливаться» между вокселями
        q = np.abs(np.stack([(p * B[i]).sum(-1) for i in range(3)], -1)); m = (q <= np.maximum(h, VX * .5)).all(-1) if np.sort(h)[1] > .12 else (q <= h).all(-1)
        occ[tuple(slice(lo[i], hi[i]) for i in range(3))] |= m
    occ[:, : int(.25 / VX), :] = True     # земля
    return occ

@njit
def march(occ, x, y, z, dx, dy, dz, tmax):
    """возвращает (попал, последний свободный воксель)"""
    nx, ny, nz = occ.shape; lx, ly, lz = int(x), int(y), int(z); t = 0.
    while t < tmax:
        t += .7; ix, iy, iz = int(np.floor(x + dx * t)), int(np.floor(y + dy * t)), int(np.floor(z + dz * t))
        if ix < 0 or iy < 0 or iz < 0 or ix >= nx or iy >= ny or iz >= nz: return 0, lx, ly, lz
        if occ[ix, iy, iz]: return 1, lx, ly, lz
        lx, ly, lz = ix, iy, iz
    return 0, lx, ly, lz

@njit(parallel=True)
def direct(occ, L):
    out = np.zeros(occ.shape, np.float32)
    for x in prange(occ.shape[0]):
        for y in range(occ.shape[1]):
            for z in range(occ.shape[2]):
                if occ[x, y, z]: continue
                dx, dy, dz = L[0] - x - .5, L[1] - y - .5, L[2] - z - .5; r = np.sqrt(dx * dx + dy * dy + dz * dz) + 1e-3
                if r * .125 > 9: continue
                h, _, _, _ = march(occ, x + .5, y + .5, z + .5, dx / r, dy / r, dz / r, max(0., r - 1.6))
                if not h: out[x, y, z] = 1. / (.12 + (r * .125) ** 2)
    return out

@njit(parallel=True)
def sun(occ, d):
    out = np.zeros(occ.shape, np.float32)
    for x in prange(occ.shape[0]):
        for y in range(occ.shape[1]):
            for z in range(occ.shape[2]):
                if not occ[x, y, z]: out[x, y, z] = 1 - march(occ, x + .5, y + .5, z + .5, d[0], d[1], d[2], 300.)[0]
    return out

@njit(parallel=True)
def gather(occ, src, D, sky, alb):
    out = np.zeros(occ.shape, np.float32); n = len(D)
    for x in prange(occ.shape[0]):
        for y in range(occ.shape[1]):
            for z in range(occ.shape[2]):
                if occ[x, y, z]: continue
                a = 0.
                for k in range(n):
                    h, i, j, l = march(occ, x + .5, y + .5, z + .5, D[k, 0], D[k, 1], D[k, 2], 220.)
                    if h: a += src[i, j, l] * alb
                    elif sky > 0: a += sky * max(0., .25 + .75 * D[k, 1]) if D[k, 1] > -.05 else .08 * sky
                out[x, y, z] = a / n
    return out

n = 72; i = np.arange(n) + .5; ph = np.arccos(1 - 2 * i / n); th = np.pi * (1 + 5 ** .5) * i
D = np.stack([np.cos(th) * np.sin(ph), np.cos(ph), np.sin(th) * np.sin(ph)], 1)
for name, (mn, d, ls) in VOL.items():
    occ = occupancy(mn, d); ch = []
    m = np.array(S["moon"]); m /= np.linalg.norm(m)
    src = sun(occ, m) * 1.6; e = gather(occ, src, D, 1.75, ALB); tot = e
    for _ in range(3): e = gather(occ, e, D, 0., ALB * 1.25); tot = tot + e
    ch.append(tot)
    for l in ls:
        if l is None: ch.append(np.zeros(d, np.float32)); continue
        L = (np.array(S["lights"][l]) - mn) / VX; c = [int(v) for v in L]
        o2 = occ.copy(); o2[c[0] - 1:c[0] + 2, c[1] - 1:c[1] + 3, c[2] - 1:c[2] + 2] = False
        e = direct(o2, L); tot = 0
        for _ in range(4): e = gather(o2, e, D, 0., ALB * 1.25); tot = tot + e
        ch.append(tot * .55)
    V = np.stack(ch, -1); air = ~occ
    w = gaussian_filter(air.astype(np.float32), .7); w[w < 1e-3] = 1
    for c in range(4):
        q = gaussian_filter(V[..., c] * air, .7) / w; V[..., c] = np.where(air, q, 0)
    idx = distance_transform_edt(occ, return_distances=False, return_indices=True); V = V[tuple(idx)]
    print(name, "занято", round(occ.mean(), 3), "перцентили", [np.percentile(V[..., c][air], [50, 95, 99.5]).round(3).tolist() for c in range(4)], flush=True)
    b = (np.sqrt(np.clip(V, 0, 1)) * 255 + .5).astype(np.uint8).transpose(2, 1, 0, 3)
    with open(f"{R}/baked/{name}.bin", "wb") as f: f.write(struct.pack("<3i4f", *d, *mn, VX)); f.write(b.tobytes())
