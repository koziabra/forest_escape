#!/usr/bin/env python3
"""Мелкие тени в углах и под предметами: воксели 6 см для дома и бани, плоская карта для земли.
1) godot --headless --path . -s tools/dump_solids.gd   2) python3 tools/bake_ao.py"""
import json, os, struct
import numpy as np
from numba import njit, prange
from scipy.ndimage import gaussian_filter, distance_transform_edt
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
S = json.load(open(R + "/build/solids.json")); T = np.fromfile(R + "/build/tris.bin", np.float32).reshape(-1, 3, 3); VX = .0625
VOL = {"house": ((-5.4, .30, -4.4), (174, 42, 186)), "banya": ((9.6, .10, -5.4), (94, 42, 72)), "nura": ((-.4, .2, 28.6), (125, 42, 110))}

HUTS = [(-24., 8.5, 3.8, 3.1), (29.5, 8., 4.2, 3.3), (-15., 31.5, 3.7, 3.), (19.5, 31., 3.6, 3.)]      # как в village.gd: центр x, z, полуширина, полуглубина
for i, (x, z, a, b) in enumerate(HUTS): VOL[f"hut{i}"] = ((x - a - .6, .2, z - b - .6), (int((2 * a + 1.2) / VX), 42, int((2 * b + 1.2) / VX)))

@njit
def raster(T, occ, mn, vx):
    for t in range(len(T)):
        a, b, c = T[t, 0], T[t, 1], T[t, 2]; u, v = b - a, c - a
        n = int(max(np.sqrt((u * u).sum()), np.sqrt((v * v).sum()), np.sqrt(((c - b) ** 2).sum())) / (vx * .5)) + 1
        if n > 4000: continue
        for i in range(n + 1):
            for j in range(n + 1 - i):
                x = int(np.floor((a[0] + u[0] * i / n + v[0] * j / n - mn[0]) / vx)); y = int(np.floor((a[1] + u[1] * i / n + v[1] * j / n - mn[1]) / vx)); z = int(np.floor((a[2] + u[2] * i / n + v[2] * j / n - mn[2]) / vx))
                if 0 <= x < occ.shape[0] and 0 <= y < occ.shape[1] and 0 <= z < occ.shape[2]: occ[x, y, z] = 1

@njit(parallel=True)
def ao(occ, D, steps):
    out = np.zeros(occ.shape, np.float32); nx, ny, nz = occ.shape
    for x in prange(nx):
        for y in range(ny):
            for z in range(nz):
                if occ[x, y, z]: continue
                s = 0.
                for k in range(len(D)):
                    v = 1.
                    for t in range(1, steps + 1):
                        i, j, l = int(np.floor(x + .5 + D[k, 0] * t)), int(np.floor(y + .5 + D[k, 1] * t)), int(np.floor(z + .5 + D[k, 2] * t))
                        if i < 0 or j < 0 or l < 0 or i >= nx or j >= ny or l >= nz: break
                        if occ[i, j, l]: v = (t / steps) ** 1.2; break
                    s += v
                out[x, y, z] = s / len(D)
    return out

n = 64; i = np.arange(n) + .5; ph = np.arccos(1 - 2 * i / n); th = np.pi * (1 + 5 ** .5) * i
D = np.stack([np.cos(th) * np.sin(ph), np.cos(ph), np.sin(th) * np.sin(ph)], 1)
for name, (mn, d) in VOL.items():
    occ = np.zeros(d, np.uint8); raster(T, occ, np.array(mn, np.float32), VX); a = ao(occ, D, 13)
    air = occ == 0; w = gaussian_filter(air.astype(np.float32), .6); q = gaussian_filter(a * air, .6) / np.maximum(w, 1e-3)
    q = np.where(air, q, 0); idx = distance_transform_edt(~air, return_distances=False, return_indices=True); q = q[tuple(idx)]
    flat = .56      # ровная стена — без затемнения
    v = np.clip((q - .14) / (flat - .14), 0, 1) ** 1.15
    print(name, np.percentile(q[air], [5, 25, 50, 75]).round(3), np.percentile(v[air], [5, 25, 50]).round(2))
    with open(f"{R}/baked/{name}_ao.bin", "wb") as f: f.write(struct.pack("<3i4f", *d, *mn, VX)); f.write((v * 255 + .5).astype(np.uint8).transpose(2, 1, 0).tobytes())

# земля
W, H, st, x0, z0 = 592, 440, .125, -34., -16.; g = np.array(S["ground"]).reshape(H, W)
occ = np.zeros((W, 24, H), np.uint8); P = T.copy(); c = P.mean(1); ix = ((c[:, 0] - x0) / st).astype(int).clip(0, W - 1); iz = ((c[:, 2] - z0) / st).astype(int).clip(0, H - 1); P[:, :, 1] -= g[iz, ix][:, None]
raster(P.astype(np.float32), occ, np.array([x0, .06, z0], np.float32), st)
o = (occ * np.exp(-np.arange(24) * st / .7)[None, :, None]).sum(1).T; o = np.minimum(o / 2.0, 1)
for x, z in S["trees"]:
    X, Z = np.meshgrid(x0 + (np.arange(W) + .5) * st, z0 + (np.arange(H) + .5) * st); o = np.maximum(o, np.exp(-((X - x) ** 2 + (Z - z) ** 2) / .06))
a = 1 - np.clip(gaussian_filter(o, 1.6) * .75 + gaussian_filter(o, 6) * .7, 0, .85); a[[0, -1]] = 1; a[:, [0, -1]] = 1
with open(f"{R}/baked/ground_ao.bin", "wb") as f: f.write(struct.pack("<2i4f", W, H, x0, z0, W * st, H * st)); f.write((a * 255 + .5).astype(np.uint8).tobytes())
print("земля", np.percentile(a, [1, 10, 50]).round(2))
