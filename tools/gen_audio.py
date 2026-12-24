"""Generátor hudby a zvuků pro Apex Blitz (žádné externí vzorky, jen numpy).

Spuštění:  python tools/gen_audio.py
Výstup:    audio/*.wav  (hudba se pak může převést na .ogg pomocí ffmpeg, viz konec)

Hudba je synthwave/techno smyčka (a-moll), zvuky jsou syntetizované. Všechny
smyčky jsou bezešvé: ocasy not se v hudbě "obtáčejí" přes konec bufferu a
smyčky motoru/smyku jsou periodické.
"""
import os
import subprocess
import sys
import wave

import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
os.makedirs(OUT, exist_ok=True)
SR = 32000
rng = np.random.default_rng(7)


def save(name, data, sr=SR):
    data = np.asarray(data, dtype=np.float64)
    peak = np.max(np.abs(data)) or 1.0
    if peak > 0.98:
        data = data / peak * 0.98
    pcm = (np.clip(data, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


def tt(n):
    return np.arange(n) / SR


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12.0)


def saw(f, t, maxh=14):
    """Bandlimitovaná pila (aditivně)."""
    n = max(1, min(maxh, int(0.45 * SR / f)))
    out = np.zeros_like(t)
    for k in range(1, n + 1):
        out += np.sin(2 * np.pi * f * k * t) / k
    return out * (2 / np.pi)


def square(f, t, maxh=11):
    n = max(1, min(maxh, int(0.45 * SR / f)))
    out = np.zeros_like(t)
    for k in range(1, n + 1, 2):
        out += np.sin(2 * np.pi * f * k * t) / k
    return out * (4 / np.pi) * 0.5


def lowpass(x, cutoff):
    """Jednopólový dolní filtr (vektorizovaně přes exponenciální vážení blokem)."""
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    # smyčka je rychlá dost pro krátké zvuky; hudba filtry nepoužívá
    for i in range(len(x)):
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y


def add_wrap(buf, start, sig):
    """Přičte signál do bufferu od `start` s obtočením přes konec (bezešvá smyčka)."""
    n = len(buf)
    idx = (start + np.arange(len(sig))) % n
    np.add.at(buf, idx, sig)


def env_ad(n, a, d):
    t = np.arange(n) / SR
    return np.minimum(t / max(a, 1e-4), 1.0) * np.exp(-t / d)


# --------------------------------------------------------------------------- hudba
def music_race():
    bpm = 138
    beat = 60.0 / bpm
    bars = 16
    n = int(round(bars * 4 * beat * SR))
    step = beat / 4  # šestnáctina
    chords = [  # a-moll: Am F C G (kořen basy, tóny akordu pro arpeggio)
        (33, [57, 60, 64, 67]),
        (29, [53, 57, 60, 65]),
        (36, [55, 60, 64, 67]),
        (31, [55, 59, 62, 67]),
    ]
    drums = np.zeros(n)
    bass = np.zeros(n)
    arp = np.zeros(n)
    pad = np.zeros(n)
    lead = np.zeros(n)

    bar_len = int(round(4 * beat * SR))
    for bar in range(bars):
        b0 = int(round(bar * 4 * beat * SR))
        root, tones = chords[bar % 4]
        for q in range(4):  # čtvrťové doby
            s = b0 + int(round(q * beat * SR))
            # kick
            kn = int(0.28 * SR)
            t = np.arange(kn) / SR
            f = 45 + 110 * np.exp(-t * 28)
            ph = 2 * np.pi * np.cumsum(f) / SR
            kick = np.sin(ph) * np.exp(-t * 9) + 0.35 * np.exp(-t * 400) * rng.standard_normal(kn)
            add_wrap(drums, s, kick * 0.95)
            # clap/snare na 2 a 4
            if q in (1, 3):
                sn = int(0.2 * SR)
                t = np.arange(sn) / SR
                noise = rng.standard_normal(sn)
                noise = noise - np.concatenate([[0], noise[:-1]]) * 0.6  # zesvětlení
                add_wrap(drums, s, noise * np.exp(-t * 22) * 0.38 +
                         np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30) * 0.25)
            # otevřený hi-hat mezi dobami
            hn = int(0.14 * SR)
            t = np.arange(hn) / SR
            hh = rng.standard_normal(hn)
            hh = hh - np.concatenate([[0], hh[:-1]])
            add_wrap(drums, s + int(round(beat / 2 * SR)), hh * np.exp(-t * 28) * 0.20)
            # zavřený hi-hat na šestnáctinách
            for k in (0, 1, 3):
                cn = int(0.04 * SR)
                t = np.arange(cn) / SR
                ch = rng.standard_normal(cn)
                ch = ch - np.concatenate([[0], ch[:-1]])
                add_wrap(drums, s + int(round(k * step * SR)), ch * np.exp(-t * 90) * (0.10 if k else 0.06))
        # basa: osminová pulsace, oktávové skoky
        for k in range(8):
            s = b0 + int(round(k * step * 2 * SR))
            ln = int(step * 2 * SR * 0.95)
            t = np.arange(ln) / SR
            f = midi(root + (12 if k in (3, 6) else 0))
            sig = saw(f, t, 6) * 0.7 + np.sin(2 * np.pi * f * t) * 0.6
            add_wrap(bass, s, sig * env_ad(ln, 0.004, 0.16) * 0.5)
        # arpeggio: šestnáctiny, vzor nahoru-dolů
        pattern = [0, 1, 2, 3, 2, 1, 2, 3, 0, 1, 2, 3, 2, 1, 3, 2]
        for k in range(16):
            s = b0 + int(round(k * step * SR))
            ln = int(step * SR * 2.2)
            t = np.arange(ln) / SR
            f = midi(tones[pattern[k]] + 12)
            sig = saw(f, t, 9) + 0.5 * saw(f * 1.006, t, 9)
            amp = 0.5 + 0.5 * (bar >= 4)
            add_wrap(arp, s, sig * env_ad(ln, 0.003, 0.11) * 0.13 * amp)
        # pad: dlouhý akord
        ln = bar_len
        t = np.arange(ln) / SR
        padseg = np.zeros(ln)
        for tn in tones:
            f = midi(tn)
            padseg += saw(f * 0.997, t, 5) + saw(f * 1.003, t, 5)
        fade = np.minimum(t / 0.4, 1.0) * np.minimum((ln / SR - t) / 0.3, 1.0)
        add_wrap(pad, b0, padseg * fade * 0.028)
    # melodie ve druhé polovině (motiv po taktech): výšky MIDI, délky v šestnáctinách
    motif = [
        [(76, 3), (74, 1), (72, 2), (69, 2), (72, 4), (0, 4)],
        [(77, 3), (76, 1), (72, 2), (69, 2), (76, 4), (0, 4)],
        [(79, 3), (76, 1), (72, 2), (67, 2), (72, 4), (0, 4)],
        [(74, 3), (71, 1), (67, 2), (71, 2), (74, 2), (79, 2), (0, 4)],
    ]
    for bar in range(8, bars):
        pos = 0
        for pitch, length in motif[bar % 4]:
            if pitch:
                s = int(round((bar * 16 + pos) * step * SR))
                ln = int(length * step * SR * 1.3)
                t = np.arange(ln) / SR
                vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t) * np.minimum(t / 0.2, 1)
                f = midi(pitch)
                ph = 2 * np.pi * f * np.cumsum(vib) / SR
                sig = np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.33 * np.sin(3 * ph) + 0.2 * np.sin(5 * ph)
                a = np.minimum(t / 0.01, 1.0) * np.exp(-t / (length * step * 0.9 + 0.12))
                add_wrap(lead, s, sig * a * 0.12)
            pos += length
    # sidechain (pumpování na kick) pro basu, pad a arp
    tb = (np.arange(n) / SR) % beat
    duck = 1 - 0.7 * np.exp(-tb * 9)
    mix = drums + (bass + pad) * duck + arp * (0.45 + 0.55 * duck) + lead
    mix = np.tanh(mix * 1.15)
    return mix * 0.9


def music_menu():
    bpm = 96
    beat = 60.0 / bpm
    bars = 8
    n = int(round(bars * 4 * beat * SR))
    step = beat / 2
    chords = [(45, [57, 60, 64]), (41, [53, 57, 60]), (48, [55, 60, 64]), (43, [55, 59, 62])]
    mix = np.zeros(n)
    for bar in range(bars):
        b0 = int(round(bar * 4 * beat * SR))
        root, tones = chords[(bar // 2) % 4]
        ln = int(4 * beat * SR)
        t = np.arange(ln) / SR
        seg = np.zeros(ln)
        for tn in tones:
            seg += saw(midi(tn) * 0.998, t, 6) + saw(midi(tn) * 1.002, t, 6)
        fade = np.minimum(t / 0.8, 1.0) * np.minimum((ln / SR - t) / 0.6, 1.0)
        add_wrap(mix, b0, seg * fade * 0.03)
        # basa
        for q in range(2):
            s = b0 + int(round(q * 2 * beat * SR))
            l2 = int(1.9 * beat * SR)
            t2 = np.arange(l2) / SR
            sig = np.sin(2 * np.pi * midi(root - 12) * t2) + 0.3 * np.sin(4 * np.pi * midi(root - 12) * t2)
            add_wrap(mix, s, sig * env_ad(l2, 0.01, 0.8) * 0.35)
        # pomalé arpeggio v osminách
        for k in range(8):
            s = b0 + int(round(k * step * SR))
            l3 = int(step * SR * 3)
            t3 = np.arange(l3) / SR
            f = midi(tones[[0, 1, 2, 1, 2, 1, 0, 1][k]] + 12)
            sig = np.sin(2 * np.pi * f * t3) + 0.4 * np.sin(4 * np.pi * f * t3) + 0.15 * np.sin(6 * np.pi * f * t3)
            add_wrap(mix, s, sig * env_ad(l3, 0.004, 0.35) * 0.11)
        # jemný lehký beat
        for q in range(4):
            s = b0 + int(round(q * beat * SR))
            kn = int(0.22 * SR)
            t4 = np.arange(kn) / SR
            f = 42 + 80 * np.exp(-t4 * 30)
            kick = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t4 * 11)
            add_wrap(mix, s, kick * (0.5 if q % 2 == 0 else 0.0))
            hn = int(0.05 * SR)
            hh = rng.standard_normal(hn)
            hh = hh - np.concatenate([[0], hh[:-1]])
            add_wrap(mix, s + int(round(beat / 2 * SR)), hh * np.exp(-np.arange(hn) / SR * 70) * 0.07)
    return np.tanh(mix * 1.3) * 0.9


# --------------------------------------------------------------------------- zvuky
def fft_filter(x, gain):
    """Kruhový filtr pøes FFT (smyèky zùstávají bezešvé). gain(f_hz) -> zesílení."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    return np.fft.irfft(X * gain(f), len(x))


def band(f, lo, hi, slope=4.0):
    """Hladké pásmové zesílení (lo..hi Hz)."""
    return 1.0 / (1.0 + (lo / np.maximum(f, 1.0)) ** slope) / (1.0 + (f / hi) ** slope)


def peak(f, f0, q):
    """Úzká rezonance okolo f0."""
    return 1.0 / (1.0 + ((f - f0) / (f0 / q)) ** 2)


def engine():
    """1 s smyèka motoru formule (V6): 240 zážehù/s, každý = tlumený puls výfuku
    (rezonance) + záblesk šumu. Nepatrnì nestejné válce, nasávání, hluboký základ.
    Šest válcù se opakuje => perioda smyèky sedí pøesnì."""
    n = SR
    firings = 240
    cyl = 1.0 + 0.22 * np.array([0.0, 0.7, -0.5, 0.35, -0.8, 0.45])
    jit = np.array([0.0, 0.6, -0.4, 0.3, -0.7, 0.2])  # nepravidelnost zapalování (vzorky)
    L = int(0.035 * SR)
    t = np.arange(L) / SR
    pulse = np.zeros(L)
    for f, a, d in [(210, 0.9, 110), (470, 1.0, 150), (910, 0.8, 190),
                    (1700, 0.55, 240), (3300, 0.3, 330), (5600, 0.14, 420)]:
        pulse += a * np.sin(2 * np.pi * f * t + 0.6) * np.exp(-t * d)
    pulse *= np.minimum(t / 0.0004, 1.0)
    sig = np.zeros(n)
    for i in range(firings):
        c = i % 6
        start = int(round(i * n / firings + jit[c]))
        burst = rng.standard_normal(L) * np.exp(-t * 700) * 0.45
        add_wrap(sig, start, (pulse + burst) * cyl[c])
    t_all = tt(n)
    # hluboký základ (pùl øádu) a druhá harmonická, mírnì rozkolísané
    sig += 0.35 * np.sin(2 * np.pi * 120 * t_all) * (1 + 0.3 * np.sin(2 * np.pi * 6 * t_all))
    sig += 0.15 * np.sin(2 * np.pi * 240 * t_all)
    # nasávání a turbo/MGU: tichý syèivý šum + vysoký hvizd v øádu motoru
    hiss = fft_filter(rng.standard_normal(n), lambda f: band(f, 1800, 7000))
    sig += hiss / np.std(hiss) * 0.07
    sig += 0.05 * np.sin(2 * np.pi * 2400 * t_all)
    sig /= np.max(np.abs(sig))
    return np.tanh(sig * 1.7) * 0.85


def engine_layers():
    """Motor formule po vrstvach: 4 smycky pri ruznych otackach (V6, 3 zazehy na otacku).
    Drsny turbo V6: tlakove razy nestejnych valcu (kazdy zazeh trochu jiny) + turbulence,
    vyfukove potrubi s odrazy, formanty a zkresleni, k tomu sani, turbo a prevodovka.
    Rezonance jsou pevne v Hz, takze se s otackami meni i barva zvuku. Hra mezi vrstvami
    plynule prolina a doladuje vysku (pitch_scale = skutecne otacky / otacky vrstvy).
    Vsechno se pocita kruhove => 2 s smycka je bezesva."""
    sec = 2
    n = SR * sec
    cyl_a = np.array([1.00, 0.86, 1.10, 0.92, 1.05, 0.80])
    cyl_t = np.array([0.0, 0.055, -0.035, 0.030, -0.060, 0.020])
    f = np.fft.rfftfreq(n, 1.0 / SR)
    t = tt(n)

    def norm(x):
        return x / (np.std(x) or 1.0)

    out = []
    # hlasitosti vrstev (std) jako u drivejsiho motoru, at se nemeni pomer k ostatnim zvukum
    for i, (firings, level) in enumerate(zip((228, 348, 498, 678), (0.28, 0.30, 0.32, 0.33))):
        r = np.random.default_rng(20 + i)  # vlastni generator: ostatni zvuky se nezmeni
        hi = (firings - 228) / 450.0
        total = firings * sec
        period = n / total
        length = int(period * 2.5) + 8
        ph = np.arange(length) / period
        pulse = (ph / 0.12) * np.exp(1 - ph / 0.12) - 0.35 * (ph / 0.5) * np.exp(1 - ph / 0.5)
        exc = np.zeros(n)
        noise_env = np.zeros(n)
        for k in range(total):
            c = k % 6
            start = (k + cyl_t[c] + 0.028 * r.standard_normal()) * period
            s0 = int(np.floor(start))
            frac = start - s0
            amp = cyl_a[c] * (1.0 + 0.16 * r.standard_normal())
            idx = (s0 + np.arange(length)) % n
            np.add.at(exc, idx, amp * (1 - frac) * pulse)
            np.add.at(exc, (idx + 1) % n, amp * frac * pulse)
            np.add.at(noise_env, idx, amp * np.exp(-ph / 0.22))
        src = norm(exc) + 0.55 * norm(r.standard_normal(n) * noise_env)
        # potrubi (odraz na konci) a formanty
        h = np.ones(len(f), dtype=complex)
        for tau, refl, cut in ((0.00290, 0.62, 4500), (0.00110, 0.35, 6000)):
            h *= 1.0 / (1.0 + refl * np.exp(-2j * np.pi * f * tau) / (1.0 + 1j * f / cut))
        form = np.full(len(f), 0.16)
        for fc, q, g in ((220, 1.8, 0.7), (520, 2.5, 1.0), (1150, 3.0, 0.8), (2500, 3.0, 0.5)):
            form += g / np.sqrt(1.0 + (q * (f / fc - fc / np.maximum(f, 1.0))) ** 2)
        hp = (f / 110.0) ** 2 / (1.0 + (f / 110.0) ** 2)
        lp = 1.0 / np.sqrt(1.0 + (f / (6000.0 * (0.8 + 0.3 * hi))) ** 6)
        body = norm(np.fft.irfft(np.fft.rfft(src) * h * form * hp * lp, n))
        body = norm(np.tanh(2.4 * (body + 0.25)) - np.tanh(2.4 * 0.25))
        # sani, hvizd turba, prevodovka (cele cisla period => bez lupnuti na spoji)
        air = np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * ((f > 1800) & (f < 7000)), n)
        air = norm(air) * (1.0 + 0.6 * np.sin(2 * np.pi * firings * t))
        turbo_f = round((2600 + 2600 * hi) * sec) / sec
        turbo = np.sin(2 * np.pi * turbo_f * t) + 0.4 * np.sin(2 * np.pi * turbo_f * 1.5 * t)
        gear = np.sin(2 * np.pi * round(firings * 7 / 3.0 * sec) / sec * t)
        x = body + 0.09 * air + 0.045 * (0.5 + hi) * turbo + 0.020 * gear
        x = np.tanh(norm(x - x.mean()) * 0.35) * 0.95   # mekke omezeni spicek
        out.append(x * (level / np.std(x)))
    return out


def loop_noise(seconds, cutoff_lo=None, bright=1.0):
    """Bezešvý šum: crossfade konce na začátek."""
    n = int(seconds * SR)
    pad = int(0.12 * SR)
    x = rng.standard_normal(n + pad)
    if cutoff_lo:
        a = np.exp(-2 * np.pi * cutoff_lo / SR)
        y = np.empty_like(x)
        acc = 0.0
        for i in range(len(x)):
            acc = (1 - a) * x[i] + a * acc
            y[i] = x[i] * bright - acc
        x = y
    head = x[:n].copy()
    tail = x[n:]
    w = np.linspace(0, 1, pad)
    head[:pad] = head[:pad] * w + tail * (1 - w)
    return head


def skid():
    """Pískání pneumatik: pásmový šum + úzké rezonance, pomalé kolísání (smyèka 1 s)."""
    n = SR
    t = tt(n)
    nz = rng.standard_normal(n)
    body = fft_filter(nz, lambda f: band(f, 700, 4500, 3.0))
    sq = fft_filter(rng.standard_normal(n),
                    lambda f: peak(f, 1650, 14) + 0.7 * peak(f, 2350, 18) + 0.4 * peak(f, 980, 12))
    body = body / np.std(body)
    sq = sq / np.std(sq)
    wob = 0.75 + 0.25 * np.sin(2 * np.pi * 5 * t) * np.sin(2 * np.pi * 2 * t + 1.0)
    x = (0.55 * body + 0.9 * sq) * wob
    return x / np.max(np.abs(x)) * 0.6


def wall_hit():
    """Náraz karoserie do bariéry: tupá rána + praskot karbonu + létající úlomky."""
    n = int(0.8 * SR)
    t = tt(n)
    thud = np.sin(2 * np.pi * (55 + 90 * np.exp(-t * 25)) * t) * np.exp(-t * 12)
    crunch = fft_filter(rng.standard_normal(n), lambda f: band(f, 250, 5000, 2.0))
    crunch = crunch / np.std(crunch) * np.exp(-t * 16) * (0.6 + 0.4 * rng.random(n))
    snap = fft_filter(rng.standard_normal(n), lambda f: band(f, 1500, 9000, 3.0))
    snap = snap / np.std(snap) * np.exp(-t * 90)
    debris = np.zeros(n)
    for _ in range(14):
        s = int(rng.uniform(0.03, 0.55) * SR)
        ln = int(0.012 * SR)
        k = np.arange(ln) / SR
        tick = rng.standard_normal(ln) * np.exp(-k * 350) * rng.uniform(0.15, 0.5)
        debris[s:s + ln] += tick[:n - s]
    return np.tanh(thud * 1.4 + crunch * 0.55 + snap * 0.5 + debris) * 0.9


def norm(x):
    return x / (np.std(x) or 1.0)


def skid_v2():
    """Kvileni gumy: chvejive tony (stick-slip) s harmonickymi + drsny sum ; 2 s, bezesve."""
    r = np.random.default_rng(31)
    n = 2 * SR
    t = np.arange(n) / SR
    f = np.fft.rfftfreq(n, 1.0 / SR)
    def slow(cut):   # pomaly nahodny prubeh, periodicky
        return norm(np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * (f < cut), n))
    tones = np.zeros(n)
    for f0, a in ((780, 1.0), (930, 0.7), (1170, 0.45)):
        dev = slow(14.0) * 0.028 + slow(70.0) * 0.012
        dev -= dev.mean()
        ph = 2 * np.pi * (f0 * t + f0 * np.cumsum(dev) / SR)
        ph -= (ph[-1] + 2 * np.pi * f0 / SR - 2 * np.pi * f0 * 2) * t / 2   # spoj smycky
        am = np.clip(1.0 + 0.35 * slow(25.0), 0.1, 2.0)
        for h, hg in ((1, 1.0), (2, 0.55), (3, 0.25), (4, 0.12)):
            tones += a * hg * np.sin(h * ph) * am
    rough = np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * band(f, 500, 5000, 3.0), n)
    rumble = np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * band(f, 90, 450, 3.0), n)
    x = 0.75 * norm(tones) + 0.55 * norm(rough) * (1.0 + 0.4 * slow(30.0)) + 0.3 * norm(rumble)
    y = np.tanh(norm(x) * 0.55) * 0.55
    return y * min(0.1118 / np.std(y), 0.97 / np.max(np.abs(y)))  # hlasitost jako puvodni zvuk


def wall_hit_v2():
    """Naraz: hluboka rana, drceni karbonu v nekolika vlnach, skripani o zed a dopad ulomku."""
    r = np.random.default_rng(32)
    n = int(1.2 * SR)
    t = np.arange(n) / SR
    f = np.fft.rfftfreq(n, 1.0 / SR)
    def nz(lo, hi):
        return norm(np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * band(f, lo, hi, 3.0), n))
    def after(t0, d):
        return np.exp(-np.maximum(t - t0, 0) * d) * (t >= t0)
    thud = np.sin(2 * np.pi * np.cumsum(48 + 130 * np.exp(-t * 30)) / SR) * np.exp(-t * 11)
    boom = nz(60, 300) * np.exp(-t * 18)
    crunch = nz(300, 4500) * (after(0, 28) + 0.6 * after(0.045, 35) + 0.4 * after(0.11, 30))
    snap = nz(2000, 9000) * (after(0, 120) + 0.7 * after(0.03, 150))
    scrape = nz(1200, 3800) * after(0.06, 6) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 63 * t)))
    debris = np.zeros(n)
    for _ in range(26):
        s = int((0.05 + r.beta(1.3, 3.0) * 0.95) * SR)
        ln = int(0.03 * SR)
        k = np.arange(ln) / SR
        fr = r.uniform(900, 4200)
        ping = np.sin(2 * np.pi * fr * k) * np.exp(-k * r.uniform(150, 400)) * r.uniform(0.1, 0.5) * (1.0 - s / n)
        debris[s:s + ln] += ping[:n - s]
    x = 1.5 * thud + 0.7 * boom + 0.55 * crunch + 0.4 * snap + 0.12 * scrape + debris
    y = np.tanh(x * 1.1) * 0.92
    return y * min(0.1783 / np.std(y), 0.97 / np.max(np.abs(y)))  # hlasitost jako puvodni zvuk


# ---------------------------------------------------------------- druha verze efektu
# Kazdy ma vlastni RNG (ostatni zvuky se nemeni) a hlasitost jako puvodni (`fit`).

def fit(x, rms, peak=0.97):
    return x * min(rms / (np.std(x) or 1.0), peak / (np.max(np.abs(x)) or 1.0))


def noise_band(r, n, lo, hi, slope=3.0):
    f = np.fft.rfftfreq(n, 1.0 / SR)
    return norm(np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * band(f, lo, hi, slope), n))


def reverb(x, r, decay=0.25, wet=0.22):
    """Kratky dozvuk (konvoluce se slabnoucim sumem); delka zustava."""
    m = int(decay * 3 * SR)
    ir = r.standard_normal(m) * np.exp(-tt(m) / decay)
    ir /= np.sqrt(np.sum(ir ** 2))
    size = len(x) + m
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[:len(x)]
    out = x + wet * y
    fade = min(len(x), int(0.01 * SR))
    out[-fade:] *= np.linspace(1, 0, fade)
    return out


def after(t, t0, d):
    return np.exp(-np.maximum(t - t0, 0) * d) * (t >= t0)


def bell(t, freq, t0, d, partials=((1.0, 1.0), (2.01, 0.45), (3.02, 0.22), (4.2, 0.1))):
    ts = np.maximum(t - t0, 0)
    y = sum(a * np.sin(2 * np.pi * freq * k * ts) * np.exp(-ts * d * k ** 0.7) for k, a in partials)
    return y * (t >= t0) * np.minimum(ts / 0.003, 1.0)


def beep_v2(freq, dur, rms, chord=(1.0,)):
    """Signal semaforu: plny ton s lehkym 'klaksonem' a dozvukem; start je akord."""
    r = np.random.default_rng(41)
    n = int(dur * SR)
    t = tt(n)
    env = np.minimum(t / 0.004, 1.0) * np.minimum((dur - t) / (dur * 0.35), 1.0)
    y = np.zeros(n)
    for c in chord:
        for det in (0.997, 1.003):
            f = freq * c * det
            y += saw(f, t, 6) * 0.5 + np.sin(2 * np.pi * f * t)
    return fit(np.tanh(1.3 * norm(reverb(y * env, r, 0.08, 0.3))), rms)  # tanh: hlasite i bez spicek


def boost_v2(rms):
    """Nitro: rana, stoupajici svist turba, hukot plamene s praskanim."""
    r = np.random.default_rng(42)
    n = int(1.1 * SR)
    t = tt(n)
    punch = np.sin(2 * np.pi * np.cumsum(50 + 110 * np.exp(-t * 18)) / SR) * np.exp(-t * 9)
    pos = (t / t[-1]) ** 0.6
    air = np.zeros(n)
    centers = (400, 800, 1600, 3200, 5600)
    for i, fc in enumerate(centers):
        air += noise_band(r, n, fc * 0.7, fc * 1.4, 6.0) * np.exp(-((pos * (len(centers) - 1) - i) ** 2) / 0.7)
    whistle = np.sin(2 * np.pi * np.cumsum(700 + 2600 * pos) / SR) * 0.35
    roar = noise_band(r, n, 80, 700) * (0.75 + 0.25 * np.sign(np.sin(2 * np.pi * 47 * t)))
    crackle = np.zeros(n)
    for _ in range(45):
        s = int(r.uniform(0.02, 0.9) * SR)
        ln = int(0.006 * SR)
        crackle[s:s + ln] += r.standard_normal(ln) * np.exp(-tt(ln) * 500) * r.uniform(0.5, 1.6)
    env = np.minimum(t / 0.02, 1.0) * np.clip((t[-1] - t) / 0.45, 0, 1)
    y = punch * 1.6 + (0.45 * air + whistle + 0.5 * roar + crackle) * env
    return fit(np.tanh(y * 0.8), rms)


def brass(t, freq, t0, dur):
    ts = np.maximum(t - t0, 0)
    env = np.minimum(ts / 0.015, 1.0) * np.clip((dur - ts) / 0.12, 0, 1) * (t >= t0)
    y = sum(saw(freq * d, ts, 9) for d in (0.995, 1.0, 1.006))
    return y * env / 3.0


def finish_v2(rms):
    """Cil: zestove trylky a zaverecny akord."""
    r = np.random.default_rng(43)
    n = int(1.6 * SR)
    t = tt(n)
    y = brass(t, midi(67), 0.0, 0.15) + brass(t, midi(72), 0.14, 0.15) + brass(t, midi(76), 0.28, 0.15)
    for m in (72, 76, 79, 84):
        y += brass(t, midi(m), 0.44, 1.1) * 0.6
    y += 0.35 * noise_band(r, n, 4000, 10000) * after(t, 0.44, 5.0)     # cinel
    y += 0.9 * np.sin(2 * np.pi * 65 * t) * after(t, 0.44, 9.0)         # tympan
    return fit(reverb(y, r, 0.22, 0.3), rms)


def record_v2(rms):
    """Novy rekord: rychle vzestupne zvonky a trpyt."""
    r = np.random.default_rng(44)
    n = int(1.3 * SR)
    t = tt(n)
    y = np.zeros(n)
    for i, m in enumerate((72, 76, 79, 84, 88)):
        y += bell(t, midi(m), i * 0.075, 3.0)
    for m in (84, 88, 91):
        y += 0.6 * bell(t, midi(m), 0.45, 2.6)
    for _ in range(22):
        y += bell(t, r.uniform(2600, 6200), r.uniform(0.4, 1.05), 22.0, ((1.0, 0.18),))
    return fit(reverb(y, r, 0.2, 0.25), rms)


def cheer_v2(rms):
    """Dav: stovky hlasu (kazdy s vlastnim vyskou a nabehem), potlesk a piskot."""
    r = np.random.default_rng(45)
    n = int(2.4 * SR)
    t = tt(n)
    voices = np.zeros(n)
    for _ in range(90):
        f0 = r.uniform(170, 520)
        vib = 1.0 + 0.03 * np.sin(2 * np.pi * r.uniform(4, 7) * t + r.uniform(0, 6))
        glide = 1.0 + r.uniform(-0.08, 0.2) * np.clip(t / 1.2, 0, 1)
        ph = 2 * np.pi * np.cumsum(f0 * vib * glide) / SR
        fm = r.uniform(600, 1300)
        v = sum(np.sin(k * ph) * np.exp(-((k * f0 - fm) / 500.0) ** 2) for k in range(1, 9))
        t0 = r.uniform(0, 0.5)
        voices += v * np.minimum(np.maximum(t - t0, 0) / 0.2, 1.0) * np.exp(-np.maximum(t - t0 - r.uniform(0.4, 1.1), 0) * 3.0)
    claps = np.zeros(n)
    for _ in range(420):
        s = int(r.uniform(0.05, 2.2) * SR)
        ln = int(0.012 * SR)
        claps[s:s + ln] += r.standard_normal(ln) * np.exp(-tt(ln) * 420) * r.uniform(0.3, 1.0)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    claps = norm(np.fft.irfft(np.fft.rfft(claps) * band(f, 900, 6000, 3.0), n))
    roar = noise_band(r, n, 350, 2200)
    whistle = np.zeros(n)
    for t0 in (0.35, 0.9, 1.3):
        fw = 2300 + 500 * np.sin(2 * np.pi * 5 * t)
        whistle += np.sin(2 * np.pi * np.cumsum(fw) / SR) * np.exp(-((t - t0 - 0.15) / 0.12) ** 2)
    env = np.minimum(t / 0.2, 1.0) * np.exp(-np.maximum(t - 1.0, 0) / 0.7) * np.clip((t[-1] - t) / 0.2, 0, 1)
    y = (norm(voices) + 0.55 * roar + 0.5 * claps + 0.25 * whistle) * env
    return fit(reverb(y, r, 0.2, 0.25), rms)


def click_v2(rms):
    """Klik v menu: kratke mekke tuknuti."""
    r = np.random.default_rng(46)
    n = int(0.06 * SR)
    t = tt(n)
    y = np.sin(2 * np.pi * np.cumsum(900 + 900 * np.exp(-t * 300)) / SR) * np.exp(-t * 110)
    y += 0.25 * noise_band(r, n, 3000, 9000) * np.exp(-t * 500)
    return fit(y, rms, 0.8)


def metal_hit_v2(rms):
    """Naraz do sloupu: rana a dlouho znejici ocel (nesoumerne rezonance se zazneji)."""
    r = np.random.default_rng(47)
    n = int(0.9 * SR)
    t = tt(n)
    y = np.zeros(n)
    for f0, a, d in ((212, 0.8, 6), (347, 1.0, 7), (351, 0.7, 7), (619, 0.7, 9), (924, 0.55, 11),
                     (931, 0.4, 11), (1493, 0.35, 15), (2217, 0.22, 20), (3380, 0.14, 28)):
        y += a * np.sin(2 * np.pi * f0 * t + r.uniform(0, 6)) * np.exp(-t * d)
    thud = np.sin(2 * np.pi * np.cumsum(55 + 120 * np.exp(-t * 28)) / SR) * np.exp(-t * 13)
    crack = noise_band(r, n, 1200, 9000) * (np.exp(-t * 110) + 0.4 * after(t, 0.035, 90))
    y = np.tanh(0.55 * y + 1.5 * thud + 0.6 * crack)
    return fit(reverb(y, r, 0.12, 0.2), rms)


def shift_v2(rms):
    """Razeni: mechanicke cvaknuti a vystrel z vyfuku."""
    r = np.random.default_rng(48)
    n = int(0.18 * SR)
    t = tt(n)
    clunk = noise_band(r, n, 700, 4500) * (np.exp(-t * 160) + 0.5 * after(t, 0.018, 180))
    bang = noise_band(r, n, 100, 1400) * after(t, 0.035, 38)
    thump = np.sin(2 * np.pi * np.cumsum(70 + 90 * np.exp(-t * 40)) / SR) * after(t, 0.03, 30)
    return fit(np.tanh(0.45 * clunk + 0.6 * bang + 0.9 * thump), rms)


def curb_v2(rms):
    """Obrubnik: tri rychle rany od zeber."""
    r = np.random.default_rng(49)
    n = int(0.11 * SR)
    t = tt(n)
    y = np.zeros(n)
    for t0, a in ((0.0, 1.0), (0.032, 0.8), (0.064, 0.65)):
        y += a * (np.sin(2 * np.pi * 78 * np.maximum(t - t0, 0)) * after(t, t0, 75)
                  + 0.35 * noise_band(r, n, 150, 1600) * after(t, t0, 130))
    y *= np.minimum((t[-1] - t) / 0.01, 1.0)
    return fit(np.tanh(y * 1.3), rms)


def wind_v2(rms):
    """Vitr: hluboky proud, syceni a poryvy (3 s, kruhove => bezesve)."""
    r = np.random.default_rng(50)
    n = 3 * SR
    t = tt(n)
    gust = 1.0 + 0.3 * np.sin(2 * np.pi * t / 1.5) + 0.2 * np.sin(2 * np.pi * t * 4 / 3 + 1.0)
    low = noise_band(r, n, 70, 450)
    mid = noise_band(r, n, 450, 1600) * gust
    hiss = noise_band(r, n, 2500, 7000) * gust ** 2
    return fit(low + 0.6 * mid + 0.18 * hiss, rms)


def sea_hum_v2(rms):
    """Podmori: hluboky hukot, pomale vlneni a ojedinele bublinky (3 s smycka)."""
    r = np.random.default_rng(51)
    n = 3 * SR
    t = tt(n)
    swell = 0.8 + 0.2 * np.sin(2 * np.pi * t / 3.0)
    y = noise_band(r, n, 30, 180) * swell + 0.35 * noise_band(r, n, 250, 700) * (1.0 - 0.6 * swell)
    y += 0.45 * np.sin(2 * np.pi * 54 * t) + 0.2 * np.sin(2 * np.pi * 81 * t)
    for _ in range(26):
        ln = int(r.uniform(0.03, 0.09) * SR)
        k = tt(ln)
        f0 = r.uniform(250, 900)
        drop = np.sin(2 * np.pi * np.cumsum(f0 * (1.0 + 8.0 * k)) / SR)
        drop *= np.sin(np.pi * k / k[-1]) ** 2 * r.uniform(0.25, 0.8)
        add_wrap(y, int(r.uniform(0, n)), drop)
    return fit(y, rms)


def glass_creak_v2(rms):
    """Sklo tubusu: ostre lupnuti, sireni praskliny, vrzani a cinkani strepu."""
    r = np.random.default_rng(52)
    n = int(0.9 * SR)
    t = tt(n)
    y = noise_band(r, n, 1800, 12000) * np.exp(-t * 130)
    t0 = 0.02
    for i in range(14):                                     # prasklina se siri po kouskach
        y += 0.5 * noise_band(r, n, 2500, 11000) * after(t, t0, 420) * r.uniform(0.3, 1.0)
        t0 += r.uniform(0.008, 0.03) * (1.0 + i * 0.12)
    ph = 2 * np.pi * np.cumsum(620 + 260 * np.sin(2 * np.pi * 5 * t) - 180 * t) / SR
    creak = np.sin(ph) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 55 * t))) * after(t, 0.08, 6.0)
    y += 0.22 * creak
    for _ in range(30):
        y += bell(t, r.uniform(2800, 9000), r.uniform(0.03, 0.6) ** 1.3, 45.0, ((1.0, r.uniform(0.04, 0.16)),))
    return fit(reverb(np.tanh(y * 0.7), r, 0.1, 0.25), rms)


def sector_v2(rms):
    """Prujezd sektorem: dvoutonovy zvonek."""
    r = np.random.default_rng(53)
    n = int(0.32 * SR)
    t = tt(n)
    y = bell(t, 988.0, 0.0, 14.0) + bell(t, 1481.0, 0.075, 11.0)
    return fit(reverb(y, r, 0.07, 0.25), rms, 0.8)


def curb():
    """Pøejezd pøes obrubník: dvì tupá drnèení."""
    n = int(0.11 * SR)
    t = tt(n)
    nz = fft_filter(rng.standard_normal(n), lambda f: band(f, 60, 700, 3.0))
    nz = nz / np.std(nz)
    env = np.exp(-t * 55) + 0.7 * np.exp(-np.maximum(t - 0.04, 0) * 60) * (t > 0.04)
    thump = np.sin(2 * np.pi * 85 * t) * np.exp(-t * 40)
    return np.tanh(nz * env * 0.5 + thump * 0.8) * 0.8


def beep(freq, dur, vol=0.7):
    n = int(dur * SR)
    t = tt(n)
    a = np.minimum(t / 0.004, 1.0) * np.minimum((dur - t) / 0.02, 1.0)
    sig = np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(4 * np.pi * freq * t) + 0.15 * np.sin(6 * np.pi * freq * t)
    return sig * a * vol


def boost():
    n = int(1.1 * SR)
    t = tt(n)
    f = 200 + 1400 * (t / 1.1) ** 1.6
    sweep = np.sin(2 * np.pi * np.cumsum(f) / SR)
    nz = rng.standard_normal(n)
    nz = nz - np.concatenate([[0], nz[:-1]]) * 0.9
    env = np.minimum(t / 0.05, 1.0) * np.exp(-((t - 0.35) / 0.55) ** 2)
    return (sweep * 0.5 + nz * 0.25) * env


def finish():
    notes = [(72, 0.14), (76, 0.14), (79, 0.14), (84, 0.5)]
    out = []
    for m, d in notes:
        t = tt(int(d * SR * 1.6))
        sig = saw(midi(m), t, 8) * 0.5 + np.sin(2 * np.pi * midi(m) * t) * 0.4
        out.append(sig * np.minimum(t / 0.005, 1.0) * np.exp(-t / (d * 1.2)) * 0.5)
    total = np.zeros(int(1.6 * SR))
    pos = 0
    for (m, d), sig in zip(notes, out):
        total[pos:pos + len(sig)] += sig[:len(total) - pos]
        pos += int(d * SR)
    return total


def click():
    n = int(0.06 * SR)
    t = tt(n)
    return (np.sin(2 * np.pi * 880 * t) + 0.4 * np.sin(2 * np.pi * 1320 * t)) * np.exp(-t * 55) * 0.6


def metal_hit():
    """Kovový řinkot nárazu do sloupu/brány."""
    n = int(0.9 * SR)
    t = tt(n)
    sig = np.zeros(n)
    for f, a, d in [(310, 1.0, 9), (487, 0.8, 11), (733, 0.6, 14), (1190, 0.4, 18), (1810, 0.25, 24)]:
        sig += a * np.sin(2 * np.pi * f * t * (1 + 0.01 * np.exp(-t * 30))) * np.exp(-t * d)
    thud = np.sin(2 * np.pi * (60 + 90 * np.exp(-t * 20)) * t) * np.exp(-t * 14)
    crack = rng.standard_normal(n) * np.exp(-t * 55)
    return np.tanh(sig * 0.6 + thud * 1.2 + crack * 0.5) * 0.85


def shift():
    """Øazení sekvenèní pøevodovky: mechanické cvaknutí + krátké pøerušení zapalování."""
    n = int(0.18 * SR)
    t = tt(n)
    clunk = fft_filter(rng.standard_normal(n), lambda f: band(f, 300, 3500, 3.0))
    clunk = clunk / np.std(clunk) * np.exp(-t * 60)
    thump = np.sin(2 * np.pi * 95 * t) * np.exp(-t * 35)
    pop = fft_filter(rng.standard_normal(n), lambda f: band(f, 120, 900, 3.0))
    pop = pop / np.std(pop) * np.exp(-np.maximum(t - 0.03, 0) * 30) * (t > 0.03)
    return np.tanh(clunk * 0.5 + thump * 0.7 + pop * 0.35) * 0.8


def wind():
    """Smyèka vìtru: šum se sklonem k nízkým kmitoètùm (kruhový filtr => bezešvé)."""
    n = int(1.5 * SR)
    x = fft_filter(rng.standard_normal(n), lambda f: 1.0 / (1.0 + (f / 350.0) ** 2) * band(f, 60, 6000, 2.0))
    t = tt(n)
    x = x * (0.8 + 0.2 * np.sin(2 * np.pi * (2 / 1.5) * t))
    return x / np.max(np.abs(x)) * 0.5


def cheer():
    """Dav: šum s modulovanými formanty + potlesk."""
    n = int(2.4 * SR)
    t = tt(n)
    nz = rng.standard_normal(n)
    voice = lowpass(nz, 1800) - lowpass(nz, 400)
    voice *= 0.5 + 0.5 * np.sin(2 * np.pi * 2.3 * t + 1.0) ** 2
    clap = (rng.random(n) > 0.9985).astype(float)
    clap = np.convolve(clap, np.exp(-np.arange(400) / 40.0), mode="same") * rng.standard_normal(n)
    env = np.minimum(t / 0.3, 1.0) * np.exp(-np.maximum(t - 0.8, 0) / 0.9)
    return (voice * 1.5 + clap * 0.8) * env * 0.5


def sea_hum():
    """Podmořský hukot: hluboký šum + pomalu kolísající tón (smyčka 3 s, bezešvá)."""
    n = int(3.0 * SR)
    t = tt(n)
    x = fft_filter(rng.standard_normal(n), lambda f: 1.0 / (1.0 + (f / 160.0) ** 2) * band(f, 25, 2500, 2.0))
    x = x / np.max(np.abs(x))
    swell = 0.75 + 0.25 * np.sin(2 * np.pi * (1 / 3.0) * t)
    tone = np.sin(2 * np.pi * 54 * t) * 0.25 + np.sin(2 * np.pi * 81 * t) * 0.12
    return (x * 0.55 * swell + tone) * 0.6


def glass_creak():
    """Praskání skla tubusu: ostré lupnutí + krátké vrzání a tříšť."""
    n = int(0.9 * SR)
    t = tt(n)
    snap = rng.standard_normal(n) * np.exp(-t * 90)
    creak = np.sin(2 * np.pi * (900 + 500 * np.sin(2 * np.pi * 7 * t)) * t) * np.exp(-t * 9) * 0.25
    shards = (rng.random(n) > 0.997).astype(float)
    shards = np.convolve(shards, np.exp(-np.arange(300) / 18.0), mode="same") * rng.standard_normal(n)
    shards *= np.exp(-t * 3.5)
    ping = fft_filter(rng.standard_normal(n), lambda f: band(f, 2500, 9000, 2.0))
    ping = ping / np.std(ping) * np.exp(-t * 40) * 0.4
    return np.tanh(snap * 0.9 + creak + shards * 0.5 + ping) * 0.8


def sector():
    """Průjezd sektorem: krátký dvojitý cinkot."""
    n = int(0.32 * SR)
    t = tt(n)
    a = np.sin(2 * np.pi * 988 * t) * np.exp(-t * 14)
    b = np.sin(2 * np.pi * 1318 * np.maximum(t - 0.07, 0)) * np.exp(-np.maximum(t - 0.07, 0) * 12) * (t > 0.07)
    return (a * 0.5 + b * 0.5) * 0.7


def record():
    """Nový nejlepší čas: vzestupná fanfára (dur arpeggio + třpyt)."""
    n = int(1.3 * SR)
    t = tt(n)
    out = np.zeros(n)
    for i, m in enumerate([72, 76, 79, 84]):
        ts = np.maximum(t - i * 0.11, 0)
        e = np.exp(-ts * 3.2) * (t >= i * 0.11)
        f = midi(m)
        out += (np.sin(2 * np.pi * f * ts) + 0.35 * np.sin(2 * np.pi * 2 * f * ts)) * e * 0.35
    return out * 0.8


def main():
    save("music_race", music_race())
    save("music_menu", music_menu())
    save("engine", engine())
    save("skid", skid())
    save("wall_hit", wall_hit())
    save("curb", curb())
    save("beep", beep(660, 0.18))
    save("go", beep(1320, 0.55))
    save("boost", boost())
    save("finish", finish())
    save("click", click())
    save("metal_hit", metal_hit())
    save("shift", shift())
    save("wind", wind())
    save("cheer", cheer())
    save("sea_hum", sea_hum())
    save("glass_creak", glass_creak())
    save("sector", sector())
    save("record", record())
    for i, layer in enumerate(engine_layers()):
        save("engine_%d" % i, layer)
    # novejsi smyk a naraz (vlastni rng) prepisou puvodni; puvodni se nechavaji kvuli sdilenemu rng
    save("skid", skid_v2())
    save("wall_hit", wall_hit_v2())
    save("beep", beep_v2(660, 0.18, 0.498))
    save("go", beep_v2(880, 0.55, 0.514, (1.0, 1.25, 1.5)))
    save("boost", boost_v2(0.219))
    save("finish", finish_v2(0.149))
    save("cheer", cheer_v2(0.081))
    save("click", click_v2(0.178))
    save("metal_hit", metal_hit_v2(0.15))
    save("shift", shift_v2(0.153))
    save("curb", curb_v2(0.181))
    save("wind", wind_v2(0.102))
    save("sea_hum", sea_hum_v2(0.135))
    save("glass_creak", glass_creak_v2(0.068))
    save("sector", sector_v2(0.122))
    save("record", record_v2(0.143))
    import gen_music  # nova hudba prepise puvodni music_race() / music_menu()
    gen_music.main()
    print("OK ->", os.path.abspath(OUT))


if __name__ == "__main__":
    main()
