#!/usr/bin/env python3
"""Колыбельная для главного меню: старая музыкальная шкатулка, чуть расстроенная. Мелодия своя.
python3 tools/gen_music.py  (нужны numpy, scipy, ffmpeg)"""
import os, subprocess, tempfile
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."); SR = 44100; rng = np.random.default_rng(13)
N = {n: i for i, n in enumerate(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"])}
f = lambda s: 440 * 2 ** ((N[s[:-1]] + 12 * int(s[-1]) - 57) / 12)
B = .74        # доля, секунд; размер 3/4
MEL = [("A5", 0, 2), ("E5", 2, 1), ("C6", 3, 2), ("B5", 5, 1), ("A5", 6, 2), ("G#5", 8, 1), ("E5", 9, 3),
       ("F5", 12, 2), ("A5", 14, 1), ("D6", 15, 2), ("C6", 17, 1), ("B5", 18, 1), ("C6", 19, 1), ("G#5", 20, 1), ("A5", 21, 3),
       ("C6", 24, 2), ("G5", 26, 1), ("E6", 27, 2), ("D6", 29, 1), ("C6", 30, 2), ("B5", 32, 1), ("G5", 33, 3),
       ("F5", 36, 2), ("E5", 38, 1), ("D5", 39, 1), ("F5", 40, 1), ("B5", 41, 1), ("G#5", 42, 3), ("A5", 45, 3)]
BAS = ["A3", "A3", "D4", "E3", "D3", "F3", "E3", "A3", "C4", "C4", "F3", "G3", "D3", "D3", "E3", "A3"]
MID = [("E4", "C5"), ("E4", "C5"), ("F4", "A4"), ("E4", "G#4"), ("F4", "A4"), ("F4", "A4"), ("E4", "G#4"), ("E4", "C5"), ("E4", "G4"), ("E4", "G4"), ("F4", "A4"), ("D4", "G4"), ("F4", "A4"), ("D4", "F4"), ("E4", "G#4"), ("E4", "C5")]
L = int((48 * B + 9.0) * SR); out = np.zeros(L + SR * 8)

def pluck(t0, fr, v):
    d = 4.2; t = np.arange(int(d * SR)) / SR; fr *= 2 ** (rng.normal(0, 7) / 1200); s = 0
    for k, a, dc in [(1, 1, 1.1), (2.0, .16, 2.2), (2.76, .22, 4.0), (5.40, .10, 9.0), (8.93, .04, 16.0)]:      # обертоны язычка
        if fr * k < 15000: s = s + a * np.sin(2 * np.pi * fr * k * t + rng.uniform(0, 6)) * np.exp(-t * dc)
    s *= 1 - np.exp(-t * 900)
    c = rng.normal(0, 1, 400) * np.exp(-np.arange(400) / 60) * .05; s[:400] += c      # щелчок механизма
    i = int(t0 * SR); out[i:i + len(s)] += s * v

slow = lambda b: .6 + b * B + .9 * max(0, (b - 41) / 7) ** 2       # к концу завод кончается
for n, b, _ in MEL: pluck(slow(b) + rng.normal(0, .012), f(n), .50 * rng.uniform(.85, 1.1))
for i, n in enumerate(BAS):
    pluck(slow(i * 3) + rng.normal(0, .01), f(n), .34)
    for k, m in enumerate(MID[i]): pluck(slow(i * 3 + k + 1) + rng.normal(0, .015), f(m), .15)
# тихий гул под мелодией
t = np.arange(len(out)) / SR; w = L / SR
dr = sum(np.sin(2 * np.pi * round(q * w) / w * t + p) * a for q, p, a in [(55, 0, .05), (82.4, 1, .03), (110.3, 2, .018)]) * (.7 + .3 * np.sin(2 * np.pi * t / w * 3))
rv = np.zeros((2, len(out)))                                       # эхо пустой комнаты
for c in range(2):
    n = int(2.6 * SR); ir = rng.normal(0, 1, n) * np.exp(-np.arange(n) / SR * 2.6); ir = sosfilt(butter(2, [250, 3200], "band", fs=SR, output="sos"), ir); ir /= np.sqrt((ir ** 2).sum())
    m = len(out) + n; rv[c] = np.fft.irfft(np.fft.rfft(out, m) * np.fft.rfft(ir, m), m)[:len(out)]
x = np.stack([out * .8 + rv[0] * .45 + dr, out * .8 + rv[1] * .45 + dr])
x = sosfilt(butter(2, 6500, fs=SR, output="sos"), x)
y = x[:, :L].copy(); y[:, :len(out) - L] += x[:, L:]                # хвост заходит на начало: петля без шва
y -= 0; y /= np.abs(y).max() / .7
with tempfile.TemporaryDirectory() as d:
    wavfile.write(d + "/a.wav", SR, (y.T * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", d + "/a.wav", "-c:a", "libvorbis", "-q:a", "4", R + "/sounds/lullaby.ogg"], check=True)
print("lullaby", round(L / SR, 1), "с, rms", np.sqrt((y ** 2).mean()).round(3))
