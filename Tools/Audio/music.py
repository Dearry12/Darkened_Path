"""Darkened Path — organic music and ambience loops (v0.8).

Instruments are modelled, not beeped:
  * bowed strings: wavetable saw with bow noise, vibrato and body formants,
  * plucked harp/lute: Karplus-Strong,
  * choir: glottal wavetable through vowel formants, several detuned voices,
  * war drums: membrane modes with a pitch drop and a skin-noise attack,
  * bells and anvils: modal synthesis,
  * ambience: wind, distant rumble, water drips in a stone room.
Each loop is rendered with a tail that is folded back onto its start, so it
repeats without a seam. Output: stereo WAV (convert to ALAC .caf with ffmpeg).

Run: python3 music.py <output_dir>
"""
import os
import sys
import wave

import numpy as np
from scipy.signal import butter, fftconvolve, lfilter, sosfilt

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
rng = np.random.default_rng(808)


def n_of(d):
    return int(SR * d)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def lp(x, f, order=2):
    return sosfilt(butter(order, min(f, SR * 0.45), "low", fs=SR, output="sos"), x)


def hp(x, f, order=2):
    return sosfilt(butter(order, f, "high", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, min(hi, SR * 0.45)], "band", fs=SR, output="sos"), x)


def noise(n):
    return rng.standard_normal(n)


class Track:
    def __init__(self, length, tail=8.0):
        self.length = length
        self.n = n_of(length + tail)
        self.L = np.zeros(self.n)
        self.R = np.zeros(self.n)

    def add(self, sig, at, pan=0.0, gain=1.0):
        s = n_of(at)
        if s >= self.n:
            return
        m = min(len(sig), self.n - s)
        gl = gain * np.cos((pan + 1) * np.pi / 4)
        gr = gain * np.sin((pan + 1) * np.pi / 4)
        self.L[s:s + m] += sig[:m] * gl
        self.R[s:s + m] += sig[:m] * gr


# ---------------------------------------------------------------- wavetables
TABLE = 4096


def make_table(amps):
    ph = np.arange(TABLE) / TABLE * 2 * np.pi
    w = sum(a * np.sin((k + 1) * ph) for k, a in enumerate(amps))
    return w / np.max(np.abs(w))


SAW = make_table([((-1) ** k) / (k + 1) for k in range(40)])
GLOTTAL = make_table([1 / (k + 1) ** 1.4 for k in range(36)])


def osc(table, freq):
    """freq: per-sample frequency array."""
    phase = np.cumsum(freq) / SR + rng.random()
    idx = (phase * TABLE) % TABLE
    i0 = idx.astype(int)
    frac = idx - i0
    return table[i0] * (1 - frac) + table[(i0 + 1) % TABLE] * frac


def formants(src, bands):
    return sum(g * bp(src, f * 0.9, f * 1.1) for f, g in bands)


def envelope(n, attack, release):
    t = np.arange(n) / SR
    d = n / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    r = np.clip((d - t) / max(release, 1e-4), 0, 1)
    return np.sin(a * np.pi / 2) * np.sin(r * np.pi / 2)


# ---------------------------------------------------------------- instruments
def bowed(freq, dur, attack=0.8, release=1.2, vibrato=0.005, bright=1.0):
    n = n_of(dur)
    t = np.arange(n) / SR
    vib = 1 + vibrato * np.sin(2 * np.pi * rng.uniform(4.8, 5.6) * t) * np.clip(t / 1.2, 0, 1)
    sig = osc(SAW, freq * vib * (1 + rng.uniform(-0.002, 0.002)))
    bow = 1 + 0.12 * lp(noise(n), 60) / 0.12
    body = formants(sig * bow, [(250, 1.0), (450, 0.9), (1000, 0.5 * bright), (2600, 0.2 * bright)]) + 0.15 * sig
    return lp(body, 3500 * bright) * envelope(n, attack, release)


def pluck(freq, dur=3.0, bright=0.6, decay=0.996):
    n = n_of(dur)
    period = int(SR / freq)
    excite = np.zeros(n)
    excite[:period] = lp(noise(period), 1500 + 6000 * bright)
    # Karplus-Strong: y[n] = x[n] + decay * (y[n-P] + y[n-P-1]) / 2
    a = np.zeros(period + 2)
    a[0] = 1
    a[period] = -decay / 2
    a[period + 1] = -decay / 2
    y = lfilter([1.0], a, excite)
    body = y + 0.4 * bp(y, 180, 600)
    return body * envelope(n, 0.002, 0.3)


def choir(freqs, dur, attack=2.0, release=2.0, vowel=((420, 1.0), (850, 0.5), (2500, 0.15)), voices=4):
    n = n_of(dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f in freqs:
        for _ in range(voices):
            vib = 1 + 0.005 * np.sin(2 * np.pi * rng.uniform(4.5, 5.5) * t + rng.uniform(0, 6))
            drift = np.clip(1 + 0.003 * lp(noise(n), 2) / 0.02, 0.98, 1.02)
            out += osc(GLOTTAL, f * vib * drift * (1 + rng.uniform(-0.006, 0.006)))
    voiced = formants(out, vowel) + 0.03 * bp(noise(n), 500, 3000) * len(freqs)
    return voiced * envelope(n, attack, release)


def modal(base, ratios, decays, amps, dur):
    t = np.arange(n_of(dur)) / SR
    return sum(a * np.sin(2 * np.pi * base * r * t + rng.uniform(0, 6)) * np.exp(-t / d)
               for r, d, a in zip(ratios, decays, amps))


def bell(f, dur=6.0):
    return modal(f, (0.5, 1, 1.183, 1.506, 2, 2.514, 2.662, 3.011),
                 (5, 3.4, 2.6, 2, 1.6, 1.1, 1.0, 0.7), (0.6, 1, .7, .45, .6, .3, .25, .2), dur)


def anvil(f=420, dur=1.5):
    ring = modal(f, (1, 2.76, 5.40, 8.93), (0.6, 0.3, 0.15, 0.08), (1, .6, .35, .2), dur)
    strike = np.zeros_like(ring)
    k = n_of(0.02)
    strike[:k] = bp(noise(k), 1500, 8000) * np.exp(-np.arange(k) / (SR * 0.004))
    return ring + 0.6 * strike


def drum(f0=55, dur=1.2, hit=1.0, tightness=0.25):
    n = n_of(dur)
    t = np.arange(n) / SR
    bend = 1 + 0.6 * np.exp(-t / 0.03)
    body = sum(a * np.sin(2 * np.pi * np.cumsum(f0 * r * bend) / SR) * np.exp(-t / (tightness * d))
               for r, d, a in ((1, 1.0, 1.0), (1.59, 0.6, 0.5), (2.14, 0.4, 0.35), (2.65, 0.3, 0.2)))
    skin = lp(noise(n), 1800) * np.exp(-t / 0.012) * 0.8
    return np.tanh(1.6 * (body + skin) * hit)


def drip():
    n = n_of(0.12)
    t = np.arange(n) / SR
    f = rng.uniform(900, 1300) * (1 + 1.4 * (1 - np.exp(-t / 0.012)))
    blip = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.025)
    splash = bp(noise(n), 2000, 7000) * np.exp(-t / 0.006) * 0.3
    return blip + splash


# ---------------------------------------------------------------- space
def make_ir(rt=2.8, d=4.0, seed=0):
    g = np.random.default_rng(seed)
    n = n_of(d)
    t = np.arange(n) / SR
    ir = np.zeros(n)
    ir[0] = 1
    for _ in range(18):
        ir[n_of(g.uniform(0.01, 0.09))] += g.uniform(0.1, 0.45) * g.choice([-1, 1])
    tail = np.zeros(n)
    for (lo, hi), r in (((40, 400), rt * 1.3), ((400, 3000), rt), ((3000, 14000), rt * 0.35)):
        tail += bp(g.standard_normal(n), lo, hi) * np.exp(-6.9 * t / r)
    ir += 0.25 * tail * np.clip((t - 0.015) / 0.04, 0, 1)
    return ir / np.max(np.abs(ir))


IR_L, IR_R = make_ir(seed=1), make_ir(seed=2)


def finish(track, wet=0.35, name="loop", peak=0.8):
    L, R = track.L, track.R
    wl = fftconvolve(L, IR_L)[: len(L)]
    wr = fftconvolve(R, IR_R)[: len(R)]
    scale = (np.max(np.abs(L)) + 1e-9) / (np.max(np.abs(wl)) + 1e-9)
    L = L + wet * wl * scale
    R = R + wet * wr * scale
    # Fold the tail onto the start so the loop is seamless.
    n = n_of(track.length)
    outL, outR = L[:n].copy(), R[:n].copy()
    m = min(len(L) - n, n)
    outL[:m] += L[n:n + m]
    outR[:m] += R[n:n + m]
    outL, outR = hp(outL, 30), hp(outR, 30)
    stereo = np.stack([outL, outR], axis=1)
    stereo = np.tanh(1.2 * stereo / (np.max(np.abs(stereo)) + 1e-9)) / np.tanh(1.2) * peak
    data = (np.clip(stereo, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    print(name, round(n / SR, 1), "s")


# ================================================================ catacombs (exploration)
def catacombs():
    L = 64.0
    tr = Track(L)
    n = tr.n
    # Ambience: wind in two decorrelated channels, a low rumble, water drips.
    for side in (tr.L, tr.R):
        wind = lp(noise(n), 520) * (0.6 + 0.4 * np.clip(lp(noise(n), 0.4) / 0.01, -1.5, 1.5))
        side += np.clip(wind, -4, 4) * 0.03
    tr.add(lp(noise(n), 70) * 0.12, 0)
    t = 0.7
    while t < L:
        tr.add(drip(), t, rng.uniform(-0.9, 0.9), rng.uniform(0.04, 0.1))
        t += rng.uniform(1.6, 4.8)

    # Drone: D and A bowed, overlapping swells so the loop never thins out.
    D2, A2, F2 = hz(38), hz(45), hz(41)
    for start, freqs in ((0, (D2, A2)), (16, (D2, F2)), (32, (D2, A2)), (48, (hz(36), A2))):
        for f in freqs:
            tr.add(bowed(f, 20, attack=5, release=6, bright=0.7), start, rng.uniform(-0.3, 0.3), 0.22)

    # Sparse harp motif in D minor, answered across the stereo field.
    motif = [(0, 62), (0.75, 65), (1.5, 69), (2.25, 67), (3.5, 65), (4.25, 64), (5.0, 62)]
    answer = [(0, 69), (0.75, 72), (1.5, 70), (2.5, 69), (3.25, 65), (4.5, 62)]
    for bar, phrase, pan in ((4, motif, -0.4), (20, answer, 0.4), (36, motif, 0.35), (52, answer, -0.35)):
        for offset, note in phrase:
            tr.add(pluck(hz(note), 3.5, bright=0.45), bar + offset, pan, 0.16)
            if rng.random() < 0.3:
                tr.add(pluck(hz(note - 12), 3.5, bright=0.35), bar + offset, -pan, 0.08)

    # Distant choir in the middle of the loop, and two low bells.
    tr.add(choir([hz(50), hz(57), hz(62)], 14, attack=4, release=5), 26, 0, 0.05)
    tr.add(bell(hz(38) * 2, 8), 12, -0.6, 0.06)
    tr.add(bell(hz(45) * 2, 8), 44, 0.6, 0.05)
    finish(tr, wet=0.45, name="music_catacombs", peak=0.75)


# ================================================================ the Grave Warden
def boss():
    bpm = 120
    beat = 60 / bpm
    bars = 24
    L = bars * 4 * beat  # 48 s
    tr = Track(L, tail=6)

    # War drums: a driving pattern; small drums join in the second half.
    for b in range(bars):
        base = b * 4 * beat
        for x in (0, 1.5, 2, 3.5):
            tr.add(drum(50, 1.4, hit=1.2 if x == 0 else 1.0), base + x * beat, rng.uniform(-0.15, 0.15), 0.55)
        for x in (0.75, 2.75, 3.25):
            tr.add(drum(92, 0.7, hit=0.8, tightness=0.15), base + x * beat, rng.choice([-0.5, 0.5]), 0.28)
        if b >= 12:
            for x in (1, 3):
                tr.add(drum(140, 0.4, hit=0.7, tightness=0.08), base + x * beat, 0.3, 0.18)
        if b % 4 == 0:
            tr.add(anvil(rng.uniform(380, 430), 1.6), base, 0.2, 0.12)

    # Low string ostinato in eighth notes over D, D, C, Eb.
    pattern = [38, 38, 41, 38, 36, 36, 38, 38]
    for b in range(bars):
        shift = [0, 0, -2, 1][(b // 4) % 4]
        for i, m in enumerate(pattern):
            at = b * 4 * beat + i * beat / 2
            tr.add(bowed(hz(m + shift), beat * 0.48, attack=0.015, release=0.08, vibrato=0.0, bright=1.1), at, -0.25, 0.32)
            tr.add(bowed(hz(m + shift + 12), beat * 0.48, attack=0.015, release=0.08, vibrato=0.0), at, 0.25, 0.14)

    # Choir chords every four bars, swelling in the second half.
    chords = [(50, 57, 62, 65), (50, 57, 62, 65), (48, 55, 60, 63), (51, 58, 63, 67)]
    for b in range(0, bars, 4):
        notes = chords[(b // 4) % 4]
        tr.add(choir([hz(x) for x in notes], 16 * beat + 1.0, attack=1.5, release=1.8,
                     vowel=((700, 1.0), (1150, 0.55), (2600, 0.2))), b * 4 * beat, 0, 0.07 if b < 12 else 0.11)

    # A sustained low string pedal under it all.
    for b in range(0, bars, 8):
        tr.add(bowed(hz(26), 32 * beat + 1, attack=2, release=2, bright=0.6), b * 4 * beat, 0, 0.25)
    finish(tr, wet=0.3, name="music_boss", peak=0.8)


# ================================================================ the Drowned Ossuary
def ossuary():
    L = 64.0
    tr = Track(L)
    n = tr.n
    # Under water: everything darker, slower, the drips closer.
    for side in (tr.L, tr.R):
        current = lp(noise(n), 260) * (0.6 + 0.4 * np.clip(lp(noise(n), 0.3) / 0.01, -1.5, 1.5))
        side += np.clip(current, -4, 4) * 0.035
    tr.add(lp(noise(n), 55) * 0.16, 0)
    t = 0.3
    while t < L:
        tr.add(drip(), t, rng.uniform(-0.9, 0.9), rng.uniform(0.05, 0.12))
        t += rng.uniform(0.8, 2.6)
    E2, B1, F2 = hz(40), hz(35), hz(41)
    for start, freqs in ((0, (E2, B1)), (16, (E2, F2)), (32, (E2, B1)), (48, (hz(38), B1))):
        for f in freqs:
            tr.add(lp(bowed(f, 20, attack=6, release=6, bright=0.5), 900), start, rng.uniform(-0.3, 0.3), 0.24)
    # Phrygian harp motif (E F G A B C D), sunk under a low-pass.
    motif = [(0, 64), (0.9, 65), (1.8, 67), (2.7, 65), (4.0, 64), (5.0, 59)]
    answer = [(0, 71), (0.9, 72), (1.8, 71), (3.0, 67), (4.2, 65), (5.2, 64)]
    for bar, phrase, pan in ((6, motif, -0.4), (22, answer, 0.4), (38, motif, 0.3), (54, answer, -0.3)):
        for offset, note in phrase:
            tr.add(lp(pluck(hz(note), 4.0, bright=0.35), 2400), bar + offset, pan, 0.15)
    tr.add(choir([hz(52), hz(59), hz(64)], 18, attack=5, release=6, vowel=((300, 1.0), (870, 0.4), (2240, 0.1))), 20, 0, 0.06)
    tr.add(lp(bell(hz(40) * 2, 9), 700), 10, -0.6, 0.09)
    tr.add(lp(bell(hz(35) * 2, 9), 700), 42, 0.6, 0.08)
    finish(tr, wet=0.55, name="music_ossuary", peak=0.75)


def matriarch():
    bpm = 108
    beat = 60 / bpm
    bars = 20
    L = bars * 4 * beat
    tr = Track(L, tail=6)
    for b in range(bars):
        base = b * 4 * beat
        for x in (0, 1.5, 2.5):
            tr.add(lp(drum(44, 1.6, hit=1.2 if x == 0 else 0.95), 1200), base + x * beat, rng.uniform(-0.1, 0.1), 0.6)
        for x in (1, 3, 3.5):
            tr.add(drum(110, 0.6, hit=0.7, tightness=0.12), base + x * beat, rng.choice([-0.5, 0.5]), 0.24)
        if b % 2 == 0:
            tr.add(lp(anvil(rng.uniform(300, 340), 2.0), 2500), base, 0.25, 0.1)
    # String tremolo: fast repeated sixteenths, rising every four bars.
    roots = [40, 40, 41, 38, 40]
    for b in range(bars):
        root = roots[(b // 4) % len(roots)]
        for k in range(16):
            at = b * 4 * beat + k * beat / 4
            note = root + (12 if k % 8 in (6, 7) else 0)
            tr.add(bowed(hz(note), beat * 0.24, attack=0.01, release=0.05, vibrato=0, bright=1.0), at, -0.3, 0.18)
    chords = [(52, 59, 64, 67), (52, 59, 64, 67), (53, 60, 65, 68), (50, 57, 62, 65), (52, 59, 64, 68)]
    for b in range(0, bars, 4):
        notes = chords[(b // 4) % len(chords)]
        tr.add(choir([hz(x) for x in notes], 16 * beat + 1, attack=1.2, release=1.6,
                     vowel=((700, 1.0), (1150, 0.55), (2600, 0.2))), b * 4 * beat, 0, 0.09 if b < 8 else 0.12)
    for b in range(0, bars, 4):
        tr.add(bowed(hz(28), 16 * beat + 1, attack=2, release=2, bright=0.5), b * 4 * beat, 0, 0.26)
    finish(tr, wet=0.4, name="music_matriarch", peak=0.8)


os.makedirs(OUT, exist_ok=True)
which = sys.argv[2:] or ["catacombs", "boss", "ossuary", "matriarch"]
for name in which:
    globals()[name]()
