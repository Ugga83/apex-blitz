#!/usr/bin/env python3
"""menu.mp3 / race.mp3 (Suno) -> audio/music_menu.ogg, music_race.ogg se smyčkou.

Najde dvojici míst (začátek a konec smyčky), která si zvukově nejvíc odpovídají,
konec prolne do místa před začátkem smyčky a vypíše loop_offset pro AudioManager.
"""
import subprocess
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
OUT = HERE.parent.parent / "audio"
RATE = 44100
# jméno: (rozsah začátku smyčky s, rozsah konce s, cílové RMS dB jako u dřívější hudby)
TRACKS = {"menu": ((35, 70), (140, 180), -16.3), "race": ((5, 40), (115, 152), -13.8)}
XF = int(0.4 * RATE)


def run(args, data=None):
    return subprocess.run(["ffmpeg", "-v", "error", *args], input=data, capture_output=True, check=True).stdout


def features(mono, hop=1024, n=4096):
    win = np.hanning(n)
    f = np.array([np.log1p(np.abs(np.fft.rfft(mono[i:i + n] * win))[:600]) for i in range(0, len(mono) - n, hop)])
    return f, hop


for name, (starts, ends, target) in TRACKS.items():
    raw = run(["-i", str(HERE / f"{name}.mp3"), "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-"])
    x = np.frombuffer(raw, "<f4").reshape(-1, 2).astype(np.float64).copy()
    f, hop = features(x.mean(axis=1))
    flux = np.maximum(np.diff(f, axis=0), 0).sum(axis=1)
    ctx = int(3 * RATE / hop)  # porovnávaný úsek před i po spoji (~3 s na každou stranu)

    def beats(a, b):
        lo, hi = int(a * RATE / hop), min(int(b * RATE / hop), len(flux) - ctx - 1)
        return [i for i in range(max(lo, ctx), hi)
                if flux[i] == flux[i - 4:i + 5].max() and flux[i] > np.percentile(flux, 80)]

    def vec(i):
        v = f[i - ctx:i + ctx].ravel()
        return v / np.linalg.norm(v)

    a, b = beats(*starts), beats(*ends)
    score = np.array([vec(i) for i in a]) @ np.array([vec(j) for j in b]).T
    i, j = np.unravel_index(score.argmax(), score.shape)
    start, end = (a[i] + 1) * hop, (b[j] + 1) * hop
    t = np.linspace(0, np.pi / 2, XF)[:, None]
    x = x[:end]
    x[end - XF:] = x[end - XF:] * np.cos(t) + x[start - XF:start] * np.sin(t)
    x *= 10 ** (target / 20) / np.sqrt((x ** 2).mean())
    over = np.abs(x) > 0.8
    x[over] = np.sign(x[over]) * (0.8 + 0.18 * np.tanh((np.abs(x[over]) - 0.8) / 0.18))
    run(["-y", "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-i", "-", "-c:a", "libvorbis", "-q:a", "4",
         str(OUT / f"music_{name}.ogg")], x.astype("<f4").tobytes())
    print(f"{name}: smyčka {start / RATE:.3f}–{end / RATE:.3f} s, shoda {score[i, j]:.3f}, "
          f"špičky omezené u {over.mean() * 100:.2f} % vzorků")
