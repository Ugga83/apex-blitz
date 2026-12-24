"""Hudba hry (vlastni skladby ve stylu arkadovych zavodu: zkreslene kytary, breakbeat, elektro basa).

Vola ji `gen_audio.py` na konci `main()`; samostatne: python tools/gen_music.py
Vystup: audio/music_race.wav (rock, e-moll, 140 BPM) a audio/music_menu.wav (e-moll, 96 BPM).
Obe smycky jsou bezesve (vsechno se pricita a filtruje kruhove).
"""
import numpy as np

import gen_audio as g

SR = g.SR
r = np.random.default_rng(61)

# hlasitosti (RMS): o neco niz nez drivejsi hudba, protoze ma vic stredu a prekryvala by efekty
RACE_RMS = 0.215
MENU_RMS = 0.16


def mf(m): return 440.0 * 2 ** ((m - 69) / 12.0)
def norm(x): return x / (np.std(x) or 1.0)
def filt(x, fn):   # kruhovy filtr => bezesva smycka
    return np.fft.irfft(np.fft.rfft(x) * fn(np.fft.rfftfreq(len(x), 1.0 / SR)), len(x))
def tt(n): return np.arange(n) / SR

# ---------------- bici
def kick():
    t = tt(int(0.32 * SR))
    y = np.sin(2 * np.pi * np.cumsum(48 + 140 * np.exp(-t * 34)) / SR) * np.exp(-t * 10)
    y[:200] += r.standard_normal(200) * np.exp(-tt(200) * 700) * 0.6
    return np.tanh(y * 1.8) * 0.9
def snare():
    t = tt(int(0.3 * SR))
    nz = r.standard_normal(len(t))
    nz = nz - np.concatenate([[0], nz[:-1]]) * 0.55
    y = nz * (0.55 * np.exp(-t * 20) + 0.12 * np.exp(-t * 7))
    y += np.sin(2 * np.pi * 195 * t) * np.exp(-t * 26) * 0.6 + np.sin(2 * np.pi * 330 * t) * np.exp(-t * 34) * 0.25
    return np.tanh(y * 1.6) * 0.75
def hat(d, a):
    t = tt(int(max(0.05, 4.0 / d) * SR))
    nz = r.standard_normal(len(t))
    nz = np.diff(np.concatenate([[0, 0], nz]), 2)
    return nz * np.exp(-t * d) * a * 0.4
def crash():
    t = tt(int(1.6 * SR))
    nz = np.diff(np.concatenate([[0], r.standard_normal(len(t))]))
    return nz * np.exp(-t * 2.6) * 0.22

# ---------------- kytara: Karplus-Strong struny (pocitano po blocich)
def string(f, dur, damp):
    n = int(dur * SR)
    N = max(int(round(SR / f - 0.5)), 8)
    y = np.zeros(n)
    exc = r.uniform(-1, 1, N); exc = 0.6 * exc + 0.4 * np.roll(exc, 1)
    y[:N] = exc[: min(N, n)]
    if N < n: y[N] = damp * y[0]
    i = N + 1
    while i < n:
        m = min(N - 1, n - i)
        y[i:i + m] = damp * 0.5 * (y[i - N:i - N + m] + y[i - N - 1:i - N - 1 + m])
        i += m
    return y
def chord(root, dur, muted):
    n = int(dur * SR)
    y = np.zeros(n)
    for k, semi in enumerate((0, 7, 12)):
        for det in (-0.06, 0.07):
            y += string(mf(root + semi + det), dur, 0.985 if muted else 0.9985) * (1.0 - 0.15 * k)
    if muted:
        y *= np.exp(-tt(n) * 17)
    y *= np.minimum((n / SR - tt(n)) / 0.012, 1.0)
    return y
def amp(x, drive):   # zesilovac + box
    x = filt(x, lambda f: g.band(f, 110, 5000, 2.0))
    x = np.tanh(norm(x) * drive)
    return filt(x, lambda f: g.band(f, 85, 3800, 3.0) * (1.0 + 0.9 * g.peak(f, 750, 2) + 0.7 * g.peak(f, 2300, 3)))

# ---------------- synteza
def reese(m, dur):
    t = tt(int(dur * SR))
    f = mf(m)
    y = g.saw(f * 0.992, t, 14) + g.saw(f * 1.008, t, 14) + 1.3 * np.sin(2 * np.pi * f * t)
    return np.tanh(y * 1.4) * np.minimum(t / 0.006, 1.0) * np.minimum((dur - t) / 0.02, 1.0)
def lead(m, dur):
    t = tt(int((dur + 0.08) * SR))
    f = mf(m)
    ph = 2 * np.pi * f * (t + np.cumsum(0.006 * np.sin(2 * np.pi * 5.6 * t) * np.minimum(t / 0.25, 1)) / SR)
    y = sum(np.sin(k * ph) / k for k in range(1, 9))
    y += sum(np.sin(k * ph * 1.007) / k for k in range(1, 9))
    return y * np.minimum(t / 0.012, 1.0) * np.minimum(np.maximum(dur + 0.08 - t, 0) / 0.09, 1.0)
def stab(notes, dur):
    t = tt(int(dur * SR))
    y = sum(g.saw(mf(m) * d, t, 10) for m in notes for d in (0.994, 1.006))
    return y * np.minimum(t / 0.004, 1.0) * np.exp(-t * 9)
def scratch(up):
    t = tt(int(0.16 * SR))
    f = 300 + 1500 * np.sin(np.pi * (t / t[-1]) * (1.0 if up else 0.5)) ** 2
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.6 * r.standard_normal(len(t))
    return y * np.sin(np.pi * t / t[-1]) * 0.5

def room(x, decay, wet):
    m = int(decay * 4 * SR)
    ir = np.zeros(len(x))
    ir[:m] = r.standard_normal(m) * np.exp(-tt(m) / decay)
    ir /= np.sqrt(np.sum(ir ** 2))
    y = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir), len(x))
    return x + wet * y

class Song:
    def __init__(s, bpm, bars):
        s.step = 60.0 / bpm / 4
        s.n = int(round(bars * 16 * s.step * SR))
        s.bars = bars
        s.bus = {k: np.zeros(s.n) for k in ("kick", "drums", "gtr", "gtr2", "bass", "synth", "lead")}
    def put(s, bus, bar, pos, sig, a=1.0):
        g.add_wrap(s.bus[bus], int(round((bar * 16 + pos) * s.step * SR)), sig * a)
    def beat(s, bar, k="", sn="", h="", ghost=""):
        for i in range(16):
            if k and k[i] == "x": s.put("kick", bar, i, kick())
            if sn and sn[i] == "x": s.put("drums", bar, i, snare())
            if sn and sn[i] == "g": s.put("drums", bar, i, snare(), 0.28)
            if h and h[i] == "x": s.put("drums", bar, i, hat(70, 0.55))
            if h and h[i] == "o": s.put("drums", bar, i, hat(16, 0.5))
            if h and h[i] == ".": s.put("drums", bar, i, hat(110, 0.28))
    def riff(s, bar, events):   # (pozice, delka v 16tinach, ton, tlumene)
        for pos, ln, m, muted in events:
            d = ln * s.step * (1.0 if muted else 1.05)
            s.put("gtr", bar, pos, chord(m, d, muted))
            s.put("gtr2", bar, pos + 0.06, chord(m, d, muted))
    def mix(s, level, gtr=0.9, bass=0.55, synth=0.22, leadv=0.2):
        b = s.bus
        t = tt(s.n)
        duck = np.ones(s.n)
        kk = np.convolve(np.abs(b["kick"]), np.ones(400) / 400, mode="same")
        duck -= 0.45 * np.clip(kk / (kk.max() or 1) * 2.0, 0, 1)
        gt = amp(b["gtr"] + 0.9 * b["gtr2"], 3.4) if np.any(b["gtr"]) else np.zeros(s.n)
        low = filt(b["bass"], lambda f: g.band(f, 30, 900, 2.0))
        sy = room(b["synth"], 0.18, 0.35)
        ld = room(b["lead"], 0.3, 0.45)
        y = (b["kick"] * 1.0 + room(b["drums"], 0.11, 0.22) * 0.8
             + (gt * 0.20 * gtr + low * 0.22 * bass + sy * 0.16 * synth * 4 + ld * 0.12 * leadv * 4) * duck)
        y = filt(y, lambda f: np.minimum((f / 28.0) ** 2, 1.0))
        y = np.tanh(norm(y) * 0.62)
        return y * (level / y.std())

# ================= zavod: tvrdy rock s breakbeatem (e-moll, 140)
def song_a(level):  # zavod
    s = Song(140, 32)
    E, G, A, B, C, D = 40, 43, 45, 47, 36 + 12, 38 + 12
    def chug(root, turn):
        ev = [(0, 3, root, False), (3, 1, root, True), (4, 1, root, True), (6, 2, turn, False),
              (8, 1, root, True), (9, 1, root, True), (10, 2, root + 3, False), (12, 1, root, True), (14, 2, root + 5, False)]
        return ev
    for bar in range(32):
        sec = "intro" if bar < 4 else "verse" if bar < 12 else "chorus" if bar < 20 else "break" if bar < 24 else "chorus"
        root = E if bar % 4 < 2 else (C - 12 if bar % 4 == 2 else D - 12)
        root = root if root >= 36 else root + 12
        if sec == "intro":
            s.riff(bar, chug(E, G))
            s.beat(bar, "x...............", "" if bar < 3 else "........ggxgxxxx", "x...x...x...x...")
        elif sec == "verse":
            s.riff(bar, chug(E, G if bar % 2 == 0 else A))
            s.beat(bar, "x.x.......xx....", "....x..g.g..x..g", "x.x.x.x.x.x.x.o.")
            for p, m in ((0, 28), (3, 28), (6, 31), (8, 28), (10, 31), (14, 33)):
                s.put("bass", bar, p, reese(m, s.step * 1.8))
            if bar % 4 == 3:
                s.put("synth", bar, 12, scratch(True), 2.0); s.put("synth", bar, 14, scratch(False), 2.0)
        elif sec == "chorus":
            roots = [40, 48, 43, 50]
            rt = roots[bar % 4]
            s.riff(bar, [(0, 6, rt, False), (6, 2, rt, True), (8, 4, rt, False), (12, 2, rt, True), (14, 2, rt, False)])
            s.beat(bar, "x.....x.x.x.....", "....x.......x...", "x.o.x.o.x.o.x.o.")
            for p in range(0, 16, 2):
                s.put("bass", bar, p, reese(rt - 12, s.step * 1.7))
            motif = [[(0, 6, 76), (6, 2, 74), (8, 4, 71), (12, 4, 74)], [(0, 6, 72), (6, 2, 71), (8, 8, 67)],
                     [(0, 6, 74), (6, 2, 71), (8, 4, 67), (12, 4, 71)], [(0, 4, 74), (4, 4, 76), (8, 8, 78)]]
            for p, ln, m in motif[bar % 4]:
                s.put("lead", bar, p, lead(m, ln * s.step * 0.95))
        else:
            s.riff(bar, [(0, 2, E, True), (3, 2, E, True), (6, 2, E, True), (10, 6, G, False)])
            s.beat(bar, "x.........x.....", "........x.......", "..x...x...x...x.")
            s.put("bass", bar, 0, reese(28, s.step * 15))
            for p, m in ((0, 64), (4, 67), (8, 71), (12, 67)):
                s.put("synth", bar, p, stab((m, m + 7), 0.3))
            if bar == 23:
                for p in range(8, 16):
                    s.put("drums", bar, p, snare(), 0.4 + 0.08 * (p - 8))
        if bar in (0, 4, 12, 24):
            s.put("drums", bar, 0, crash())
    return s.mix(level)

# ================= menu: pomalejsi elektro-rock (e-moll, 96)
def song_menu(level):
    s = Song(96, 16)
    roots = [40, 36, 43, 38]
    for bar in range(16):
        rt = roots[(bar // 2) % 4]
        third = 3 if rt == 40 else 4
        s.beat(bar, "x......x..x.....", "....x.......x..g", "x.x.x.x.x.x.x.x." if bar >= 4 else "x...x...x...x...")
        for p, ln in ((0, 6), (7, 2), (10, 5)):
            s.put("bass", bar, p, reese(rt - 12, ln * s.step * 0.9))
        if bar >= 4:
            s.riff(bar, [(0, 2, rt, True), (3, 2, rt, True), (6, 2, rt, True), (10, 6, rt, False)])
        for i, semi in enumerate((12, 19, 24, 19, 12 + third, 19, 24, 19)):
            s.put("synth", bar, i * 2, stab((rt + semi + 12,), 0.3), 1.4)
        if bar >= 8:
            motif = [[(0, 8, 71), (8, 8, 76)], [(0, 12, 74), (12, 4, 71)], [(0, 8, 72), (8, 8, 67)], [(0, 16, 71)]]
            for p, ln, m in motif[bar % 4]:
                s.put("lead", bar, p, lead(m, ln * s.step * 0.9))
    return s.mix(level, gtr=0.5, bass=0.6, synth=0.28, leadv=0.14)

def main():
    global r
    r = np.random.default_rng(61)
    g.save("music_race", song_a(RACE_RMS))
    g.save("music_menu", song_menu(MENU_RMS))


if __name__ == "__main__":
    main()
