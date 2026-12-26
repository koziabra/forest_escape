"""Голос за дверью: синтез речи RHVoice (голос elena, LGPL) -> шёпот старухи и низкий хрип под ним.
Нужны: apt install rhvoice rhvoice-russian, pip install pyworld numpy scipy, ffmpeg.   python gen_voice.py"""
import numpy as np, subprocess, os, pyworld as pw
from scipy.io import wavfile
from scipy.signal import butter, sosfiltfilt, resample_poly, fftconvolve
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../sounds"); R = np.random.default_rng(3); SR = 24000
def flt(x, f, k): return sosfiltfilt(butter(2, f, k, fs=SR, output="sos"), x)
def tts(t, rate):
    w = "/tmp/_v.wav"; subprocess.run(["RHVoice-test", "-p", "elena", "-r", str(rate), "-R", "24000", "-o", w], input=t.encode(), check=True, stderr=subprocess.DEVNULL); sr, x = wavfile.read(w); os.remove(w); assert sr == SR; return x.astype(float) / 32768
def warp(sp, k):        # k < 1 — «больше» горло
    n = sp.shape[1]; g = np.clip(np.arange(n) / k, 0, n - 1); return np.stack([np.interp(g, np.arange(n), r) for r in sp])
def voc(x, pitch, form, slow, breath, trem):
    f0, t = pw.harvest(x, SR, f0_floor=90, f0_ceil=420, frame_period=5.); sp = pw.cheaptrick(x, f0, t, SR); ap = pw.d4c(x, f0, t, SR)
    n = len(f0); q = np.arange(n) * .005; j = np.convolve(R.standard_normal(n), np.ones(9) / 9, "same"); med = np.median(f0[f0 > 0])
    f = np.where(f0 > 0, (med + (f0 - med) * .55) * pitch * (1 + trem * np.sin(2 * np.pi * 5.3 * q + np.sin(q * 2)) + trem * 1.2 * j), 0); f[(R.random(n) < breath * .25)] = 0     # голос срывается в шёпот
    ap = np.clip(ap + breath, 0, 1); y = pw.synthesize(f, np.ascontiguousarray(warp(sp, form)), np.ascontiguousarray(ap), SR, 5. * slow); return y / np.abs(y).max()
def whisper(x, form, slow):
    f0, t = pw.harvest(x, SR, frame_period=5.); sp = pw.cheaptrick(x, f0, t, SR); tilt = np.linspace(0, 1, sp.shape[1]) ** .4; sp = warp(sp, form) * (.03 + tilt * 4) ; y = pw.synthesize(np.zeros_like(f0), np.ascontiguousarray(sp), np.ones_like(sp), SR, 5. * slow); return y / np.abs(y).max()
def room(x, wet, s, f):
    t = np.arange(int(s * SR)) / SR; r = flt(np.random.default_rng(5).standard_normal(len(t)), f, "low") * np.exp(-t * 6.5 / s); r /= np.sqrt((r ** 2).sum()); return np.concatenate([x, np.zeros(len(r) - 1)]) + fftconvolve(x, r) * wet
def line(parts, gap, growl, slow=1.22):
    o = []
    for p in parts:
        x = np.pad(tts(p, 75), 1200); a = voc(x, .80, .93, slow, .30, .035); b = whisper(x, .96, slow); g = voc(x, .36, .74, slow, .18, .05); n = min(len(a), len(b), len(g)); y = .62 * a[:n] + .50 * b[:n] + growl * flt(g[:n], 1800, "low"); o += [y, np.zeros(int(gap * SR))]
    return np.concatenate(o)
def save(n, x, pk):
    x = flt(x, 90, "high"); x = np.tanh(x / np.abs(x).max() * 1.6); x *= pk / np.abs(x).max()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "4", "-map_metadata", "-1", f"{OUT}/{n}.ogg"], input=x.astype("<f4").tobytes(), check=True); print(n, round(len(x) / SR, 2), "с")
door = lambda x: room(flt(x, 1500, "low") + .22 * x, .5, .6, 1400)      # через толстую дверь
save("voice1", door(line(["Внучек.", "Открой.", "Холодно мне."], .55, .10)), .8)
save("voice2", door(line(["Открой, внучек.", "Я же вижу тебя."], .5, .30)), .85)
save("voice3", room(line(["Внучек.", "Я уже в доме."], .8, .45, 1.3), .55, 1.1, 2600), .85)
save("voice4", room(line(["Дверь запер, внучек?"], .2, .22, 1.3), .35, .6, 3000), .75)
save("voice5", room(line(["Вот и умница.", "Теперь мы вдвоём."], .7, .75, 1.42), .3, .7, 3200), .95)
