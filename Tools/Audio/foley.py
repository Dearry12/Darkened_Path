"""Darkened Path — foley-style sound effects (v0.8).

Replaces the old beep-style synth.py. Every effect is built from physical
ingredients rather than plain oscillators:
  * modal synthesis (inharmonic partials of steel, bone, stone, glass, bells),
  * moving band-pass "whooshes" (air displaced by a blade),
  * granular crackle and clatter (bone, dust, embers, grit),
  * formant-filtered glottal pulses for the boss voice,
  * a convolution reverb with a synthetic stone-catacomb impulse response.
Frequently repeated sounds get several variants (name.wav, name_2.wav, ...);
the game also jitters their pitch at playback.

v0.11 adds a themed interface set (bone, iron, parchment, lantern glass),
weapon-specific swings, hits, specials and ultimates, loot reveals that grow
with rarity, enemy deaths by material (bone, spirit, drowned), a flooded-cavern
impulse response for Region II, and a low-health heartbeat. Every sound is
labelled in sound-library.json (category, tone, character, intensity,
feeling, best/avoid contexts, volume) so choosing one is a reasoned decision.

Run: python3 foley.py <output_dir>
"""
import os
import sys

import numpy as np
from scipy.signal import butter, fftconvolve, lfilter, sosfilt

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
rng = np.random.default_rng(2026)


# ---------------------------------------------------------------- basics
def n_of(d):
    return int(SR * d)


def t_of(d):
    return np.arange(n_of(d)) / SR


def noise(d):
    return rng.standard_normal(n_of(d))


def lp(x, f, order=2):
    return sosfilt(butter(order, min(f, SR * 0.45), "low", fs=SR, output="sos"), x)


def hp(x, f, order=2):
    return sosfilt(butter(order, f, "high", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, min(hi, SR * 0.45)], "band", fs=SR, output="sos"), x)


def taper(x, d=0.012):
    """Cosine fade over the last `d` seconds, so a cut-off tail never clicks."""
    f = min(n_of(d), len(x) // 3)
    if f > 1:
        x = np.array(x, dtype=np.float64)
        x[-f:] *= 0.5 * (1 + np.cos(np.linspace(0, np.pi, f)))
    return x


def expdecay(d, tau, attack=0.0005):
    t = t_of(d)
    e = np.exp(-t / tau)
    a = n_of(attack)
    if a > 1:
        e[:a] *= np.linspace(0, 1, a)
    return taper(e)


def place(dst, src, at):
    s = n_of(at)
    if s >= len(dst):
        return dst
    m = min(len(src), len(dst) - s)
    dst[s:s + m] += src[:m]
    return dst


def mix(*xs):
    n = max(len(x) for x in xs)
    return sum(np.pad(x, (0, n - len(x))) for x in xs)


def sat(x, drive=2.0):
    return np.tanh(drive * x) / np.tanh(drive)


# ---------------------------------------------------------------- ingredients
def modal(base, ratios, decays, amps, d, jitter=0.01, strike=0.0008):
    """Sum of exponentially decaying partials: struck metal, bone, glass, stone."""
    t = t_of(d)
    out = np.zeros_like(t)
    for r, tau, a in zip(ratios, decays, amps):
        f = base * r * (1 + rng.uniform(-jitter, jitter))
        if f >= SR * 0.45:
            continue
        out += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / tau)
    att = n_of(strike)
    if att > 1:
        out[:att] *= np.linspace(0, 1, att)
    return taper(out, 0.02)


STEEL = dict(ratios=(1, 2.76, 5.40, 8.93, 13.34), amps=(1, .6, .35, .2, .1))
GLASS = dict(ratios=(1, 2.32, 4.25, 6.63, 9.38), amps=(1, .5, .3, .18, .1))


def steel(base, d, decay=0.4, bright=1.0):
    taus = [decay / (r ** 0.55) for r in STEEL["ratios"]]
    amps = [a * (bright ** i) for i, a in enumerate(STEEL["amps"])]
    return modal(base, STEEL["ratios"], taus, amps, d)


def click(d=0.012, lo=1500, hi=6000, tau=0.002):
    """A tiny hard contact: heel, bone, pebble."""
    return bp(noise(d), lo, hi) * expdecay(d, tau)


def thump(f0=90, d=0.18, tau=0.05, drop=0.7):
    """Low body resonance with a slight pitch fall (flesh, wood, earth)."""
    t = t_of(d)
    f = f0 * (drop + (1 - drop) * np.exp(-t / (tau * 0.7)))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * expdecay(d, tau, 0.001)


def grains(d, count, make, density_curve=1.0, start=0.0):
    out = np.zeros(n_of(d))
    for _ in range(count):
        at = start + (d - start) * rng.random() ** density_curve
        place(out, make() * rng.uniform(0.3, 1.0), at * 0.92)
    return out


def bone_click():
    base = rng.uniform(1100, 3200)
    return mix(modal(base, (1, 2.1, 3.7), (0.012, 0.007, 0.004), (1, .5, .25), 0.04), 0.3 * click(0.01))


def grit():
    return click(0.008, 2500, 9000, 0.0012) * rng.uniform(0.2, 0.8)


def ember_pop():
    return bp(noise(0.006), 2000, 9000) * expdecay(0.006, 0.0008)


def svf_sweep(x, centers, q=1.6):
    """Time-varying band-pass (Chamberlin state-variable filter)."""
    low = band = 0.0
    out = np.empty_like(x)
    damp = 1.0 / q
    for i in range(len(x)):
        f = 2 * np.sin(np.pi * min(centers[i], SR * 0.2) / SR)
        high = x[i] - low - damp * band
        band += f * high
        low += f * band
        out[i] = band
    return out


def whoosh(d, f_lo, f_peak, f_end, peak_at=0.45, q=1.4, weight=1.0):
    """Air displaced by a moving blade: a band of noise that swells and sweeps."""
    n = n_of(d)
    x = np.linspace(0, 1, n)
    rise = np.clip(x / peak_at, 0, 1)
    fall = np.clip((x - peak_at) / (1 - peak_at), 0, 1)
    centers = np.where(x < peak_at, f_lo + (f_peak - f_lo) * rise ** 1.5, f_peak + (f_end - f_peak) * fall)
    amp = np.where(x < peak_at, rise ** 2, (1 - fall) ** 1.6)
    turbulence = 1 + 0.25 * lp(noise(d), 30) / 0.2
    sig = svf_sweep(noise(d), centers, q) * amp * np.clip(turbulence, 0.4, 1.6)
    if weight > 1:
        sig += 0.35 * weight * lp(noise(d), 260) * amp
    return sig


def glottal(f0, d, jitter=0.02, shimmer=0.1, harmonics=40, tilt=1.3):
    """Buzzy vocal source with natural pitch/amplitude wobble."""
    t = t_of(d)
    wobble = 1 + jitter * lp(noise(d), 8) / 0.05
    f = f0 * np.clip(wobble, 0.7, 1.3)
    phase = 2 * np.pi * np.cumsum(f) / SR
    src = sum((1 / k ** tilt) * np.sin(k * phase) for k in range(1, harmonics))
    return src * (1 + shimmer * lp(noise(d), 20) / 0.1)


def formants(src, bands):
    return sum(g * bp(src, f * 0.88, f * 1.12) for f, g in bands)


# ---------------------------------------------------------------- the room
def make_ir(rt_low=2.3, rt_mid=1.7, rt_high=0.6, d=2.6, pre=0.012):
    """Stone catacomb: sparse early reflections, then a damped diffuse tail."""
    ir = np.zeros(n_of(d))
    ir[0] = 1.0
    for _ in range(14):
        at = pre + rng.uniform(0.0, 0.07)
        place(ir, np.array([rng.uniform(0.15, 0.5) * rng.choice([-1, 1])]), at)
    t = t_of(d)
    tail = np.zeros_like(t)
    for (lo, hi), rt in (((40, 400), rt_low), ((400, 3000), rt_mid), ((3000, 14000), rt_high)):
        tail += bp(noise(d), lo, hi) * np.exp(-6.9 * t / rt)
    onset = np.clip((t - pre) / 0.03, 0, 1)
    ir += 0.32 * tail * onset
    return ir / np.max(np.abs(ir))


IR = make_ir()


def room(x, wet=0.18, tail=0.9, ir=None):
    """Places a dry sound in the catacomb (or another space: pass `ir`)."""
    x = np.array(x, dtype=np.float64)
    f = min(n_of(0.04), len(x) // 5)
    if f > 1:
        x[-f:] *= 0.5 * (1 + np.cos(np.linspace(0, np.pi, f)))
    dry = np.pad(x, (0, n_of(tail)))
    w = fftconvolve(x, IR if ir is None else ir)[: len(dry)]
    w = w / (np.max(np.abs(w)) + 1e-9) * np.max(np.abs(x))
    return dry + wet * w


def short_term_db(x, win=0.05):
    """Loudest 50 ms window, in dB RMS: how loud a sound feels at its peak."""
    n = n_of(win)
    if len(x) < n:
        return 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-9)
    c = np.cumsum(np.concatenate([[0], x ** 2]))
    rms = np.sqrt((c[n:] - c[:-n]) / n)
    return 20 * np.log10(np.max(rms) + 1e-9)


def save(name, x, peak=0.8, fade=0.015, loud=None):
    x = np.asarray(x, dtype=np.float64)
    x -= np.mean(x)
    x = hp(x, 28)
    # Trim inaudible tail.
    env = np.abs(x)
    thresh = np.max(env) * 10 ** (-60 / 20)
    idx = np.where(env > thresh)[0]
    if len(idx):
        x = x[: min(len(x), idx[-1] + n_of(0.02))]
    f = min(n_of(fade), len(x) // 4)
    if f > 1:
        x[-f:] *= np.linspace(1, 0, f)
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    if loud is not None:
        # Level by perceived peak loudness instead of sample peak, so a soft
        # chime and a sharp click of the same family sit at the same level.
        x = x * 10 ** ((loud - short_term_db(x)) / 20)
        if np.max(np.abs(x)) > 0.95:
            x = sat(x / 0.95, 1.2) * 0.95
    import wave
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)


def variants(name, count, build, **kw):
    kw = {k: v for k, v in kw.items() if v is not None}
    for k in range(count):
        save(name if k == 0 else f"{name}_{k + 1}", build(k), **kw)


# ================================================================ weapons
def slash(k):
    d = rng.uniform(0.24, 0.3)
    air = whoosh(d, 350, rng.uniform(1900, 2600), 500, peak_at=rng.uniform(0.38, 0.5), q=1.3, weight=1.6)
    cloth = bp(noise(0.06), 250, 1400) * expdecay(0.06, 0.018) * 0.35
    ring = steel(rng.uniform(2900, 3400), d, decay=0.12, bright=0.7) * 0.05
    return room(mix(air, cloth, np.pad(ring, (n_of(d * 0.35), 0))), wet=0.12, tail=0.6)


def cast(k):
    d = 0.32
    breath = svf_sweep(noise(d), np.linspace(700, rng.uniform(2800, 3600), n_of(d)), 1.8)
    breath *= np.sin(np.linspace(0, np.pi, n_of(d))) ** 1.5
    sparkle = grains(d, 18, lambda: modal(rng.uniform(3000, 7500), (1, 2.4), (0.02, 0.01), (1, .4), 0.04) * 0.5)
    release = thump(140, 0.12, 0.03) * 0.4
    return room(mix(0.8 * breath, 0.35 * sparkle, release), wet=0.22, tail=0.8)


def hit(k):
    d = 0.22
    body = thump(rng.uniform(80, 105), d, 0.045) * 0.9
    meat = lp(noise(0.05), 1400) * expdecay(0.05, 0.012) * 0.8
    crunch = grains(0.05, rng.integers(4, 8), lambda: click(0.01, 1400, 4500, 0.0018))
    contact = steel(rng.uniform(1700, 2100), 0.12, decay=0.035, bright=0.6) * 0.18
    return room(sat(mix(body, meat, 0.7 * crunch, contact), 1.6), wet=0.1, tail=0.5)


def crit(k):
    d = 0.6
    core = hit(k)
    clang = steel(rng.uniform(640, 820), d, decay=0.32, bright=0.85) * 0.55
    boom = thump(55, 0.4, 0.12, drop=0.6) * 0.7
    sparks = grains(0.25, 14, ember_pop) * 0.5
    return room(sat(mix(core, clang, boom, sparks), 1.4), wet=0.2, tail=1.0)


def kill(k):
    d = 0.7
    collapse = thump(70, 0.3, 0.07) * 0.6
    clatter = grains(0.5, 24, bone_click, density_curve=1.8, start=0.04)
    dust = lp(noise(d), 2200) * expdecay(d, 0.18, 0.02) * 0.25
    hiss = hp(noise(d), 5000) * expdecay(d, 0.1, 0.03) * 0.08
    return room(mix(collapse, 0.8 * clatter, dust, hiss), wet=0.16, tail=0.8)


def hurt(k):
    d = 0.4
    body = thump(rng.uniform(62, 75), 0.3, 0.08) * 1.0
    slap = bp(noise(0.05), 300, 2200) * expdecay(0.05, 0.012) * 0.6
    rattle = np.zeros(n_of(d))
    for i in range(4):
        tap = modal(rng.uniform(2200, 2600), (1, 1.63, 2.9), (0.05, 0.03, 0.015), (1, .6, .3), 0.12)
        place(rattle, tap * (0.5 / (i + 1)), 0.02 + i * rng.uniform(0.03, 0.05))
    return room(sat(mix(body, slap, 0.4 * rattle), 1.8), wet=0.12, tail=0.6)


def ward_block(k):
    d = 1.0
    bowl = modal(rng.uniform(860, 960), GLASS["ratios"], (0.6, 0.35, 0.2, 0.12, 0.08), GLASS["amps"], d)
    impact = click(0.015, 800, 6000, 0.003) * 0.6
    shimmer = hp(noise(d), 6000) * expdecay(d, 0.15) * 0.06
    return room(mix(0.6 * bowl, impact, shimmer), wet=0.3, tail=1.2)


def step(k):
    d = 0.12
    heel = click(0.01, 1800, 5500, 0.0016) * rng.uniform(0.6, 1.0)
    sole = lp(noise(0.05), 380) * expdecay(0.05, 0.012) * 0.9
    scuff = grains(0.08, rng.integers(3, 7), grit) * 0.6
    cloth = bp(noise(0.08), 400, 1600) * expdecay(0.08, 0.03) * 0.12
    return room(mix(sole, heel, scuff, cloth), wet=0.14, tail=0.4)


# ================================================================ lantern
def pulse(k):
    d = 1.6
    t = t_of(d)
    whoomp = lp(noise(d), 320) * (1 - np.exp(-t / 0.01)) * np.exp(-t / 0.28) * 1.2
    boom = thump(52, d, 0.35, drop=0.55) * 0.9
    roar_env = np.exp(-t / 0.45) * (1 + 0.4 * lp(noise(d), 18) / 0.15)
    roar = bp(noise(d), 380, 3200) * np.clip(roar_env, 0, 2) * 0.45
    crackle = grains(1.3, 50, ember_pop, density_curve=1.6) * 0.5
    return room(sat(mix(whoomp, boom, roar, crackle), 1.3), wet=0.32, tail=1.8)


def pulse_ready(k):
    d = 1.2
    t = t_of(d)
    ignite = svf_sweep(noise(0.35), np.linspace(300, 2400, n_of(0.35)), 1.2) * np.sin(np.linspace(0, np.pi, n_of(0.35))) * 0.6
    chime = modal(1396, (1, 2.76, 5.4), (0.7, 0.3, 0.12), (1, .3, .1), d) * 0.35
    return room(mix(ignite, np.pad(chime, (n_of(0.12), 0))), wet=0.35, tail=1.3)


def perfect(k):
    d = 0.5
    air = whoosh(0.22, 900, 4200, 1800, peak_at=0.4, q=1.6)
    glint = modal(2637, (1, 2.32, 4.25), (0.25, 0.12, 0.06), (1, .4, .2), d) * 0.3
    return room(mix(air, np.pad(glint, (n_of(0.1), 0))), wet=0.28, tail=1.0)


# ================================================================ enemies
def telegraph(k):
    d = 0.6
    t = t_of(d)
    grind = lp(noise(d), 700) * (0.6 + 0.4 * np.sin(2 * np.pi * rng.uniform(9, 13) * t)) * np.sin(np.linspace(0, np.pi, n_of(d))) ** 0.7
    cracks = grains(d, 8, lambda: click(0.02, 600, 3000, 0.004)) * 0.5
    rumble = thump(45, d, 0.4, drop=0.9) * 0.4
    return room(mix(grind, cracks, rumble), wet=0.25, tail=1.0)


def enemy_shot(k):
    d = 0.4
    t = t_of(d)
    hiss = bp(noise(d), 500, 1800) * (0.6 + 0.4 * np.sin(2 * np.pi * 33 * t)) * expdecay(d, 0.14, 0.01)
    whoof = lp(noise(d), 260) * expdecay(d, 0.06, 0.005) * 0.8
    void = svf_sweep(noise(d), np.linspace(1400, 380, n_of(d)), 3.0) * expdecay(d, 0.16) * 0.5
    return room(mix(hiss, whoof, void), wet=0.25, tail=0.9)


def spawn(k):
    d = 0.9
    t = t_of(d)
    swell = lp(noise(d), 900) * (t / d) ** 2.2 * 0.8
    crumble = grains(d, 28, lambda: click(0.025, 400, 2500, 0.006), density_curve=0.6) * 0.5
    breath = bp(noise(d), 200, 700) * np.sin(np.linspace(0, np.pi, n_of(d))) * 0.3
    return room(mix(swell, crumble, breath), wet=0.3, tail=1.0)


def boss_roar(k):
    d = 2.0
    t = t_of(d)
    contour = 68 + 18 * np.sin(np.pi * np.clip(t / 1.5, 0, 1)) - 12 * np.clip((t - 1.4) / 0.6, 0, 1)
    src = glottal(1.0, d, jitter=0.0, shimmer=0.25)
    # Re-pitch the source along the contour.
    phase = 2 * np.pi * np.cumsum(contour * (1 + 0.03 * lp(noise(d), 6) / 0.05)) / SR
    src = sum((1 / k_ ** 1.1) * np.sin(k_ * phase) for k_ in range(1, 60))
    growl = 1 + 0.6 * np.sin(2 * np.pi * 31 * t)
    voice = formants(src * growl, [(560, 1.0), (980, 0.8), (2300, 0.35), (3100, 0.2)])
    breath = bp(noise(d), 250, 2200) * 0.22
    env = np.clip(t / 0.18, 0, 1) * np.exp(-np.clip(t - 1.2, 0, None) / 0.35)
    sub = np.sin(2 * np.pi * np.cumsum(contour / 2) / SR) * 0.5
    return room(sat((voice + breath + sub) * env, 2.6), wet=0.42, tail=2.2)


def charge(k):
    d = 1.0
    clanks = np.zeros(n_of(d))
    for i in range(5):
        place(clanks, steel(rng.uniform(380, 520), 0.35, decay=0.12, bright=0.7) * (0.4 + 0.12 * i), 0.05 + i * 0.16)
    scrape = bp(noise(d), 300, 2600) * np.linspace(0.2, 1, n_of(d)) * 0.35
    stomp = np.zeros(n_of(d))
    for i in range(3):
        place(stomp, thump(60, 0.2, 0.06), 0.1 + i * 0.3)
    return room(mix(clanks, scrape, stomp), wet=0.25, tail=1.0)


# ================================================================ interface & stingers
def ui(k):
    d = 0.12
    tap = modal(rng.uniform(1050, 1150), (1, 2.62, 4.1), (0.03, 0.015, 0.008), (1, .45, .2), d)
    return room(mix(tap, 0.3 * click(0.008, 2000, 7000, 0.001)), wet=0.15, tail=0.4)


BELL = dict(ratios=(0.5, 1.0, 1.183, 1.506, 2.0, 2.514, 2.662, 3.011, 4.166),
            decays=(4.0, 2.6, 2.0, 1.6, 1.3, 0.9, 0.8, 0.6, 0.4),
            amps=(0.55, 1.0, 0.7, 0.45, 0.6, 0.3, 0.25, 0.2, 0.12))


def bell(f, d, gain=1.0):
    b = modal(f, BELL["ratios"], BELL["decays"], BELL["amps"], d, jitter=0.002)
    return gain * mix(b, 0.5 * click(0.01, 1500, 6000, 0.002))


def choir(freqs, d, attack=0.8, release=1.2, vowel=((700, 1.0), (1220, 0.6), (2600, 0.25)), voices=4):
    t = t_of(d)
    out = np.zeros_like(t)
    for f in freqs:
        for v in range(voices):
            det = f * (1 + rng.uniform(-0.006, 0.006))
            vib = 1 + 0.006 * np.sin(2 * np.pi * rng.uniform(4.6, 5.6) * t + rng.uniform(0, 6))
            phase = 2 * np.pi * np.cumsum(det * vib) / SR
            src = sum((1 / k ** 1.4) * np.sin(k * phase) for k in range(1, 28))
            out += formants(src, vowel) + 0.05 * bp(noise(d), 600, 3000)
    env = np.clip(t / attack, 0, 1) * np.clip((d - t) / release, 0, 1)
    return out * env


def bowed(f, d, attack=0.6, release=1.0, glide=1.0):
    t = t_of(d)
    vib = 1 + 0.005 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.4) / 0.6, 0, 1)
    freq = f * vib * (1 + (glide - 1) * t / d)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    saw = sum(((-1) ** (k + 1)) / k * np.sin(k * phase) for k in range(1, 30))
    bow = 1 + 0.08 * lp(noise(d), 40) / 0.1
    body = formants(saw * bow, [(280, 1.0), (460, 0.8), (1000, 0.5), (2600, 0.25)]) + 0.2 * saw
    env = np.clip(t / attack, 0, 1) * np.clip((d - t) / release, 0, 1)
    return body * env


def room_clear(k):
    d = 3.0
    return room(mix(bell(392.0, d), np.pad(bell(587.3, d - 0.35, 0.5), (n_of(0.35), 0))), wet=0.4, tail=2.0)


def fragment(k):
    d = 3.4
    pad = choir([293.66, 440.0, 587.33], d, attack=1.0, release=1.4)
    chime = np.pad(bell(1174.7, 2.6, 0.25), (n_of(0.5), 0))
    return room(mix(pad / np.max(np.abs(pad)) * 0.7, chime), wet=0.5, tail=2.4)


def defeat(k):
    d = 3.2
    cello = bowed(146.83, d, attack=0.3, release=1.6, glide=0.94) + 0.7 * bowed(110.0, d, attack=0.5, release=1.6, glide=0.94)
    wind = lp(noise(d), 500) * np.sin(np.linspace(0, np.pi, n_of(d))) * 0.25
    toll = bell(196.0, d, 0.4)
    return room(mix(cello / np.max(np.abs(cello)) * 0.8, wind, toll), wet=0.45, tail=2.4)


def victory(k):
    d = 3.6
    peal = np.zeros(n_of(d))
    for i, f in enumerate((587.33, 739.99, 880.0, 1174.66)):
        place(peal, bell(f, d - 0.2 * i, 0.5), 0.18 * i)
    pad = choir([293.66, 369.99, 440.0], d, attack=0.6, release=1.5, vowel=((600, 1.0), (1040, 0.6), (2250, 0.25)))
    return room(mix(peal, pad / np.max(np.abs(pad)) * 0.55), wet=0.45, tail=2.4)




# ================================================================ v0.11 — materials
# A flooded cavern for Region II: longer low tail, almost no air on top.
IR_WATER = make_ir(rt_low=3.2, rt_mid=2.1, rt_high=0.35, d=3.4, pre=0.022)


def wet(x, wet=0.3, tail=1.4):
    return room(x, wet=wet, tail=tail, ir=IR_WATER)


def drip(f0=None, d=0.09):
    """A drop landing in still water: a bubble whose pitch shoots upward."""
    f0 = f0 or rng.uniform(700, 1500)
    t = t_of(d)
    f = f0 * (1 + 0.9 * (1 - np.exp(-t / 0.018)))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * expdecay(d, 0.022, 0.0015)


def bubbles(d, count, lo=300, hi=900):
    return grains(d, count, lambda: drip(rng.uniform(lo, hi), 0.06) * 0.6)


def splash(d=0.5, weight=1.0):
    t = t_of(d)
    body = lp(noise(d), 2600) * expdecay(d, 0.09, 0.004) * weight
    spray = hp(noise(d), 3500) * expdecay(d, 0.05, 0.002) * 0.35
    droplets = grains(d, 16, lambda: drip(rng.uniform(900, 2200), 0.05), density_curve=1.4, start=0.03) * 0.35
    slap = thump(95, 0.12, 0.025) * 0.6 * weight
    return mix(body, spray, droplets, slap) * (0.6 + 0.4 * np.exp(-t / 0.2))


def wood(f, d=0.15, tau=0.03):
    return modal(f, (1, 2.57, 4.31, 6.1), (tau, tau * 0.5, tau * 0.3, tau * 0.2), (1, .5, .3, .12), d)


def latch(f=2400, gain=1.0):
    """Small iron catch: a hard click then the settle of the bolt."""
    a = mix(steel(f, 0.06, decay=0.012, bright=0.6) * 0.5, click(0.006, 2500, 9000, 0.0009))
    b = mix(steel(f * 0.71, 0.08, decay=0.02, bright=0.5) * 0.35, click(0.006, 1500, 6000, 0.0012) * 0.6)
    out = np.zeros(n_of(0.12))
    place(out, a, 0)
    place(out, b, 0.028)
    return out * gain


def paper(d=0.22):
    """Parchment turning: brittle crackle riding a soft swish."""
    x = np.linspace(0, 1, n_of(d))
    swish = svf_sweep(noise(d), 1400 + 2600 * np.sin(np.pi * x), 1.2) * np.sin(np.pi * x) ** 1.2 * 0.5
    crackle = grains(d, 26, lambda: click(0.004, 2500, 8000, 0.0007), density_curve=0.9) * 0.6
    return mix(swish, crackle)


def crackle(d, count, curve=1.0):
    """Embers: tiny pops with a few fatter snaps."""
    pops = grains(d, count, ember_pop, density_curve=curve)
    snaps = grains(d, max(1, count // 8), lambda: click(0.012, 800, 5000, 0.003) * 1.5, density_curve=curve)
    return mix(pops, snaps)


def ignite(d=0.5):
    """Flame catching: a low whoomp that blooms into a roar."""
    t = t_of(d)
    env = taper((1 - np.exp(-t / 0.05)) * np.exp(-t / (d * 0.45)), 0.05)
    return lp(noise(d), 450) * env * 1.2 + bp(noise(d), 500, 2500) * env * 0.35


def anvil(f, d=1.4, gain=1.0):
    return mix(steel(f, d, decay=0.7, bright=0.92) * gain, click(0.012, 1800, 9000, 0.0015) * 0.8 * gain,
               thump(110, 0.12, 0.02) * 0.4 * gain)


def glass(f, d=1.2, decay=0.6, gain=1.0):
    taus = [decay / (r ** 0.6) for r in GLASS["ratios"]]
    return modal(f, GLASS["ratios"], taus, GLASS["amps"], d, jitter=0.003) * gain


def chain(d=0.3, count=6):
    return grains(d, count, lambda: steel(rng.uniform(3200, 5200), 0.06, decay=0.015, bright=0.5) * 0.5)


def sigh(f0, f1, d, gain=1.0):
    """A breathy, voiceless falling vowel: spirits, wind through a skull."""
    x = np.linspace(0, 1, n_of(d))
    centers = f0 + (f1 - f0) * x
    air = svf_sweep(noise(d), centers, 4.0) + 0.5 * svf_sweep(noise(d), centers * 2.3, 5.0)
    return air * np.sin(np.pi * x) ** 1.3 * gain


def norm(x, g=1.0):
    return x / (np.max(np.abs(x)) + 1e-9) * g


# ================================================================ v0.11 — interface
# Bone, iron, wood and parchment instead of digital blips: every tap belongs
# to the world. High-frequency taps stay short and quiet; confirms carry a
# soft lantern-glass note; back and close fall where open and confirm rise.
def ui_tap(k):
    tick = modal(rng.uniform(1300, 1600), (1, 2.21, 3.93), (0.016, 0.009, 0.005), (1, .45, .2), 0.06)
    knock = wood(rng.uniform(520, 600), 0.08, 0.016) * 0.5
    return room(mix(tick, knock, click(0.005, 2500, 8000, 0.0008) * 0.3), wet=0.12, tail=0.35)


def ui_confirm(k):
    d = 1.1
    out = np.zeros(n_of(d))
    place(out, latch(2300), 0)
    place(out, glass(1318.5, 0.9, 0.45, 0.35), 0.03)
    place(out, glass(1975.5, 0.8, 0.35, 0.16), 0.05)
    place(out, thump(98, 0.15, 0.04) * 0.35, 0)
    return room(lp(out, 8000), wet=0.28, tail=1.0)


def ui_back(k):
    d = 0.3
    air = whoosh(0.14, 1600, 900, 300, peak_at=0.3, q=1.1) * 0.35
    knock = wood(rng.uniform(330, 370), 0.12, 0.025) * 0.8
    return room(mix(air, np.pad(knock, (n_of(0.06), 0))), wet=0.14, tail=0.4)


def ui_page(k):
    return room(lp(paper(rng.uniform(0.2, 0.26)), 8000), wet=0.1, tail=0.3)


def ui_deny(k):
    d = 0.3
    dull = steel(rng.uniform(230, 260), d, decay=0.07, bright=0.35) * 0.6
    body = thump(105, 0.18, 0.04) * 0.9
    rattle = chain(0.18, 3) * 0.3
    return room(lp(mix(dull, body, rattle), 1800), wet=0.1, tail=0.3)


def ui_open(k):
    d = 0.42
    x = np.linspace(0, 1, n_of(d))
    cloth = svf_sweep(noise(d), 300 + 1300 * x ** 1.5, 1.3) * np.sin(np.pi * x ** 0.8) * 0.55
    swell = lp(noise(d), 260) * x ** 2 * 0.3
    tink = np.pad(glass(1760, 0.7, 0.3, 0.12), (n_of(0.3), 0))
    return room(mix(cloth, swell, tink), wet=0.22, tail=0.8)


def ui_close(k):
    d = 0.4
    x = np.linspace(0, 1, n_of(d))
    cloth = svf_sweep(noise(d), 1600 - 1300 * x ** 0.7, 1.3) * np.sin(np.pi * x) ** 1.2 * 0.55
    settle = np.pad(thump(85, 0.14, 0.035) * 0.45, (n_of(0.26), 0))
    return room(mix(cloth, settle), wet=0.18, tail=0.6)


def ui_toggle_on(k):
    return room(mix(latch(2600, 0.9), np.pad(glass(2093, 0.4, 0.15, 0.08), (n_of(0.03), 0))), wet=0.12, tail=0.35)


def ui_toggle_off(k):
    return room(latch(1700, 0.8), wet=0.1, tail=0.3)


# ================================================================ v0.11 — progress & loot
def boon_pick(k):
    d = 1.6
    flare = ignite(0.6) * 0.7
    sparks = crackle(1.2, 40, 1.6) * 0.45
    chime = np.pad(mix(glass(1760, 1.3, 0.55, 0.3), glass(2637, 1.1, 0.4, 0.14)), (n_of(0.08), 0))
    return room(mix(flare, sparks, chime), wet=0.3, tail=1.3)


def enhance_pick(k):
    d = 1.8
    strike = anvil(rng.uniform(780, 820), d, 0.9)
    sparks = crackle(0.5, 30, 1.8) * 0.5
    hum = np.pad(glass(1568, 1.4, 0.7, 0.12), (n_of(0.15), 0))
    return room(mix(strike, sparks, hum), wet=0.3, tail=1.4)


def talent_buy(k):
    d = 2.2
    pour = crackle(0.8, 60, 0.7) * 0.5
    catch = np.pad(ignite(0.9), (n_of(0.25), 0))
    toll = np.pad(bell(392.0, 2.0, 0.42), (n_of(0.3), 0))
    return room(mix(pour, catch, toll), wet=0.35, tail=1.8)


def loot_common(k):
    d = 0.8
    drop = mix(thump(120, 0.2, 0.04) * 0.8, lp(noise(0.08), 1200) * expdecay(0.08, 0.02) * 0.6)
    clink = chain(0.35, 5) * 0.5
    note = np.pad(glass(1046.5, 0.6, 0.3, 0.12), (n_of(0.12), 0))
    return room(mix(drop, np.pad(clink, (n_of(0.02), 0)), note), wet=0.22, tail=0.8)


def loot_rare(k):
    d = 1.8
    out = np.zeros(n_of(d))
    place(out, glass(1318.5, 1.6, 0.7, 0.4), 0.0)
    place(out, glass(1975.5, 1.5, 0.6, 0.3), 0.12)
    shimmer = bp(noise(d), 5000, 9000) * np.sin(np.linspace(0, np.pi, n_of(d))) ** 2 * 0.012
    return room(lp(mix(out, shimmer, thump(110, 0.2, 0.05) * 0.4), 7500), wet=0.35, tail=1.6)


def loot_epic(k):
    d = 2.6
    peal = np.zeros(n_of(d))
    for i, f in enumerate((587.33, 880.0, 1174.66)):
        place(peal, bell(f, d - 0.15 * i, 0.45), 0.14 * i)
    pad = choir([293.66, 440.0], d, attack=0.4, release=1.4, voices=3)
    swell = svf_sweep(noise(0.6), np.linspace(400, 3000, n_of(0.6)), 1.4) * np.linspace(0, 1, n_of(0.6)) ** 2 * 0.3
    return room(mix(swell, np.pad(mix(peal, norm(pad, 0.45)), (n_of(0.5), 0))), wet=0.42, tail=2.0)


def loot_legendary(k):
    d = 3.8
    rise = svf_sweep(noise(0.9), np.linspace(200, 3600, n_of(0.9)), 1.3) * np.linspace(0, 1, n_of(0.9)) ** 2.5 * 0.45
    boom = thump(48, 1.2, 0.4, drop=0.55) * 1.1
    peal = np.zeros(n_of(d))
    for i, f in enumerate((587.33, 739.99, 880.0, 1174.66)):
        place(peal, bell(f, d - 0.2 * i, 0.5), 0.12 * i)
    pad = choir([293.66, 369.99, 440.0, 587.33], d, attack=0.3, release=1.6)
    embers = crackle(2.5, 70, 1.3) * 0.35
    hit = mix(boom, peal, norm(pad, 0.5), embers)
    return room(mix(rise, np.pad(hit, (n_of(0.85), 0))), wet=0.45, tail=2.4)


def equip(k):
    d = 0.7
    x = np.linspace(0, 1, n_of(0.4))
    scrape = svf_sweep(noise(0.4), 1800 + 4200 * x, 2.4) * np.sin(np.pi * x ** 0.7) * 0.45
    ring = np.pad(steel(rng.uniform(2900, 3200), 0.8, decay=0.45, bright=0.8) * 0.25, (n_of(0.32), 0))
    leather = bp(noise(0.12), 180, 700) * expdecay(0.12, 0.04) * 0.5
    return room(mix(leather, scrape, ring), wet=0.2, tail=0.8)


def temper(k):
    d = 2.4
    out = np.zeros(n_of(d))
    for i, f in enumerate((860, 820, 790)):
        place(out, anvil(f, 1.0, 0.85 - 0.12 * i), 0.3 * i)
        place(out, crackle(0.3, 14, 1.8) * 0.4, 0.3 * i)
    quench = mix(bp(noise(1.0), 1800, 7000) * expdecay(1.0, 0.3, 0.04) * 0.18, bubbles(0.8, 18, 400, 1200) * 0.3)
    place(out, quench, 1.05)
    return room(out, wet=0.25, tail=1.2)


def map_select(k):
    d = 0.8
    out = np.zeros(n_of(d))
    place(out, step(0) * 0.7, 0.0)
    place(out, step(1) * 0.6, 0.26)
    place(out, chain(0.4, 5) * 0.25, 0.04)
    return out


def rest(k):
    d = 3.2
    t = t_of(d)
    fire = (lp(noise(d), 900) * (0.35 + 0.15 * lp(noise(d), 3) / 0.05) + crackle(d, 90, 1.0) * 0.6)
    fire *= np.clip(t / 0.5, 0, 1) * np.clip((d - t) / 1.2, 0, 1)
    pad = choir([146.83, 220.0], d, attack=1.0, release=1.4, voices=3, vowel=((500, 1.0), (900, 0.5), (2400, 0.2)))
    return room(mix(fire * 0.8, norm(pad, 0.35)), wet=0.35, tail=1.6)


def descend(k):
    d = 3.6
    t = t_of(d)
    rumble = lp(noise(d), 120) * np.sin(np.pi * np.clip(t / 2.6, 0, 1)) * 1.2
    grind = bp(noise(d), 120, 900) * (0.5 + 0.5 * np.sin(2 * np.pi * 7 * t)) * np.sin(np.pi * np.clip(t / 2.2, 0, 1)) * 0.4
    fall = svf_sweep(noise(d), np.linspace(1800, 160, n_of(d)), 2.2) * np.exp(-t / 1.2) * 0.3
    drips = grains(d, 9, lambda: drip(), start=1.2) * 0.5
    toll = np.pad(bell(146.83, 2.6, 0.35), (n_of(0.9), 0))
    return wet(mix(rumble, grind, fall, drips, toll), wet=0.45, tail=2.2)


def embers(k):
    d = 1.3
    x = np.linspace(0, 1, n_of(d))
    rise = svf_sweep(noise(d), 900 + 3000 * x, 1.6) * np.sin(np.pi * x) * 0.25
    return room(mix(rise, crackle(d, 50, 0.8) * 0.6, np.pad(glass(2349, 0.7, 0.3, 0.12), (n_of(0.7), 0))), wet=0.28, tail=1.0)


def heartbeat(k):
    d = 0.6
    lub = mix(thump(58, 0.2, 0.05, drop=0.8), lp(noise(0.05), 140) * expdecay(0.05, 0.015) * 0.5)
    dub = thump(50, 0.2, 0.045, drop=0.8) * 0.7
    out = np.zeros(n_of(d))
    place(out, lub, 0)
    place(out, dub, 0.17)
    return lp(out, 220)


# ================================================================ v0.11 — weapons
def swing_heavy(k):
    d = rng.uniform(0.4, 0.46)
    air = whoosh(d, 160, rng.uniform(900, 1250), 220, peak_at=rng.uniform(0.45, 0.55), q=1.05, weight=2.6)
    cloth = bp(noise(0.12), 200, 1000) * expdecay(0.12, 0.04) * 0.4
    ring = steel(rng.uniform(1900, 2200), d, decay=0.18, bright=0.6) * 0.04
    return room(mix(cloth, air, np.pad(ring, (n_of(d * 0.45), 0))), wet=0.14, tail=0.7)


def swing_reap(k):
    d = rng.uniform(0.44, 0.5)
    air = whoosh(d, 380, rng.uniform(2300, 2800), 800, peak_at=0.55, q=1.7, weight=1.4)
    x = np.linspace(0, 1, n_of(d))
    sing = np.sin(2 * np.pi * np.cumsum(1400 + 900 * x) / SR) * np.sin(np.pi * x) ** 2 * 0.05
    pendant = np.pad(chain(0.25, 4) * 0.25, (n_of(d * 0.6), 0))
    return room(mix(air, sing, pendant), wet=0.18, tail=0.8)


def swing_quick(k):
    d = rng.uniform(0.13, 0.17)
    air = whoosh(d, 900, rng.uniform(3600, 4600), 1400, peak_at=0.4, q=1.9, weight=1.0)
    nick = steel(rng.uniform(4200, 4800), 0.1, decay=0.03, bright=0.5) * 0.04
    return room(mix(air, np.pad(nick, (n_of(d * 0.5), 0))), wet=0.08, tail=0.35)


def cast_v2(k):
    base = cast(k)
    thrum = thump(rng.uniform(150, 170), 0.2, 0.06) * 0.35
    crystal = glass(rng.uniform(1500, 1650), 0.5, 0.18, 0.12)
    return mix(base, thrum, crystal)


def hit_heavy(k):
    d = 0.4
    body = thump(rng.uniform(60, 74), 0.35, 0.07) * 1.1
    meat = lp(noise(0.07), 1100) * expdecay(0.07, 0.018) * 0.9
    crack = grains(0.07, rng.integers(6, 10), lambda: click(0.014, 900, 3800, 0.0025))
    sub = thump(42, 0.3, 0.09, drop=0.6) * 0.5
    return room(sat(mix(body, meat, crack, sub), 2.0), wet=0.12, tail=0.6)


def hit_arcane(k):
    d = 0.35
    zap = bp(noise(0.04), 1000, 7000) * expdecay(0.04, 0.008) * 0.8
    sparkle = grains(0.25, 12, lambda: glass(rng.uniform(2500, 5000), 0.08, 0.02, 0.5), density_curve=1.6)
    body = thump(120, 0.15, 0.035) * 0.6
    return room(mix(zap, sparkle * 0.5, body), wet=0.18, tail=0.6)


def special_verdict(k):
    d = 1.4
    boom = thump(46, 0.9, 0.3, drop=0.55) * 1.2
    clang = steel(560, 1.2, decay=0.5, bright=0.85) * 0.5
    debris = grains(1.0, 40, lambda: click(0.02, 500, 3000, 0.005), density_curve=1.5, start=0.05) * 0.6
    return room(sat(mix(boom, clang, debris), 1.5), wet=0.3, tail=1.4)


def special_resonance(k):
    d = 1.6
    bowl = glass(659.25, d, 0.9, 0.6) + glass(987.77, d, 0.7, 0.3)
    x = np.linspace(0, 1, n_of(0.35))
    swell = svf_sweep(noise(0.35), 600 + 2400 * x, 2.0) * x ** 2 * 0.4
    burst = np.pad(ignite(0.6) * 0.8, (n_of(0.3), 0))
    return room(mix(swell, np.pad(bowl, (n_of(0.3), 0)), burst), wet=0.35, tail=1.4)


def special_soul(k):
    d = 1.4
    wail = sigh(1400, 500, 1.0, 0.7)
    tone = choir([220.0, 329.63], 1.2, attack=0.15, release=0.8, voices=2, vowel=((400, 1.0), (800, 0.4), (2600, 0.1)))
    burst = whoosh(0.5, 300, 2400, 600, peak_at=0.3, q=1.3, weight=1.5) * 0.6
    return room(mix(burst, wail, norm(tone, 0.3)), wet=0.4, tail=1.6)


def special_crimson(k):
    d = 0.9
    out = np.zeros(n_of(d))
    for i in range(4):
        place(out, swing_quick(i) * 0.6, 0.05 * i)
    spatter = grains(0.5, 20, lambda: lp(noise(0.02), 1500) * expdecay(0.02, 0.005), density_curve=1.4, start=0.12) * 0.6
    place(out, spatter, 0.1)
    place(out, hit(k) * 0.6, 0.18)
    return out


def ult_greatsword(k):
    d = 1.6
    t = t_of(d)
    rise = svf_sweep(noise(1.1), np.geomspace(150, 2400, n_of(1.1)), 1.5) * np.linspace(0, 1, n_of(1.1)) ** 2 * 0.6
    drone = np.sin(2 * np.pi * np.cumsum(np.geomspace(55, 110, n_of(1.1))) / SR) * np.linspace(0, 1, n_of(1.1)) ** 1.5 * 0.4
    shing = np.pad(mix(steel(1180, 0.8, decay=0.5, bright=0.9) * 0.5, whoosh(0.25, 1500, 5500, 3000, q=2.0) * 0.6), (n_of(1.05), 0))
    return room(mix(rise, drone, shing), wet=0.32, tail=1.4)


def ult_staff(k):
    d = 2.2
    pad = choir([587.33, 880.0, 1174.66], d, attack=0.5, release=1.2, voices=3, vowel=((350, 0.6), (2000, 1.0), (2900, 0.5)))
    cascade = np.zeros(n_of(d))
    for i, f in enumerate((2637, 2349, 1976, 1760, 1568, 1319)):
        place(cascade, glass(f, 1.2, 0.5, 0.25), 0.1 + 0.11 * i)
    shimmer = bp(noise(d), 6000, 10000) * np.sin(np.linspace(0, np.pi, n_of(d))) * 0.015
    return room(lp(mix(norm(pad, 0.35), cascade, shimmer), 8000), wet=0.45, tail=2.0)


def ult_scythe(k):
    d = 2.4
    t = t_of(d)
    howl = sigh(900, 260, d, 0.6) + lp(noise(d), 400) * np.sin(np.pi * t / d) * 0.25
    voices = choir([110.0, 164.81], d, attack=0.4, release=1.2, voices=3, vowel=((450, 1.0), (750, 0.5), (2500, 0.15)))
    toll = bell(98.0, d, 0.5)
    return room(mix(howl, norm(voices, 0.4), toll), wet=0.45, tail=2.0)


def ult_daggers(k):
    d = 1.4
    out = np.zeros(n_of(d))
    at = 0.0
    for i in range(9):
        place(out, swing_quick(i) * (0.4 + 0.06 * i), at)
        at += 0.13 * (0.86 ** i)
    hiss = sigh(3000, 900, 1.0, 0.25)
    place(out, hiss, 0.1)
    return room(out, wet=0.2, tail=0.9)


def star_impact(k):
    d = 1.0
    x = np.linspace(0, 1, n_of(0.25))
    whistle = svf_sweep(noise(0.25), 4500 - 3000 * x, 6.0) * x * 0.4
    shatter = mix(glass(rng.uniform(2200, 2600), 0.6, 0.15, 0.6), grains(0.4, 25, lambda: glass(rng.uniform(3000, 7000), 0.05, 0.015, 0.4)))
    boom = thump(70, 0.4, 0.1) * 0.8
    return room(mix(whistle, np.pad(mix(shatter, boom), (n_of(0.22), 0))), wet=0.3, tail=1.0)


# ================================================================ v0.11 — enemies by material
def kill_spirit(k):
    d = 1.0
    breath = sigh(rng.uniform(1100, 1400), rng.uniform(350, 450), 0.8, 0.8)
    shimmer = grains(0.6, 14, lambda: glass(rng.uniform(2000, 4500), 0.15, 0.05, 0.3), density_curve=0.8) * 0.5
    pop = thump(150, 0.1, 0.02) * 0.4
    return room(mix(pop, breath, shimmer), wet=0.4, tail=1.2)


def kill_drowned(k):
    d = 0.9
    collapse = thump(rng.uniform(62, 72), 0.35, 0.08) * 0.8
    sploosh = np.pad(splash(0.6, 1.0), (n_of(0.06), 0))
    gurgle = np.pad(bubbles(0.6, 14), (n_of(0.15), 0)) * 0.6
    return wet(mix(collapse, sploosh, gurgle), wet=0.28, tail=1.2)


def boss_death(k):
    d = 4.0
    t = t_of(d)
    contour = 70 * np.exp(-t / 1.6) + 28
    phase = 2 * np.pi * np.cumsum(contour) / SR
    src = sum((1 / k_ ** 1.15) * np.sin(k_ * phase) for k_ in range(1, 50))
    voice = formants(src, [(520, 1.0), (900, 0.7), (2200, 0.25)]) * np.exp(-t / 1.4) * np.clip(t / 0.1, 0, 1)
    collapse = np.zeros(n_of(d))
    for i in range(4):
        place(collapse, thump(50 - 4 * i, 0.5, 0.15) * (0.9 - 0.15 * i), 0.6 + 0.32 * i)
    crumble = grains(3.0, 90, lambda: click(0.025, 400, 2800, 0.006), density_curve=1.3, start=0.5) * 0.5
    toll = np.pad(bell(110.0, 3.0, 0.45), (n_of(1.6), 0))
    return room(sat(mix(norm(voice, 0.8), collapse, crumble, toll), 1.6), wet=0.45, tail=2.4)


def matriarch_roar(k):
    d = 2.4
    t = t_of(d)
    contour = 52 + 14 * np.sin(np.pi * np.clip(t / 1.8, 0, 1)) - 10 * np.clip((t - 1.6) / 0.8, 0, 1)
    phase = 2 * np.pi * np.cumsum(contour * (1 + 0.04 * lp(noise(d), 5) / 0.05)) / SR
    src = sum((1 / k_ ** 1.05) * np.sin(k_ * phase) for k_ in range(1, 70))
    gurgle = 1 + 0.7 * np.clip(lp(noise(d), 40) / 0.08, -1, 1)
    voice = formants(src * gurgle, [(420, 1.0), (760, 0.8), (1900, 0.3), (2800, 0.15)])
    env = np.clip(t / 0.25, 0, 1) * np.exp(-np.clip(t - 1.5, 0, None) / 0.45)
    froth = bubbles(d, 40, 200, 700) * env * 0.5
    sub = np.sin(phase / 2) * 0.5 * env
    return wet(sat(mix(norm(voice * env, 0.9), froth, sub, bp(noise(d), 200, 1500) * env * 0.15), 2.2), wet=0.45, tail=2.4)


def telegraph_water(k):
    d = 0.8
    t = t_of(d)
    swell = lp(noise(d), 600) * np.sin(np.pi * t / d) ** 0.8 * 0.8
    churn = bubbles(d, 20, 180, 600) * 0.6
    rumble = thump(42, d, 0.45, drop=0.9) * 0.5
    return wet(mix(swell, churn, rumble), wet=0.35, tail=1.2)


def shot_brine(k):
    d = 0.45
    spit = bp(noise(0.12), 600, 3000) * expdecay(0.12, 0.04, 0.004) * 0.8
    gurgle = bubbles(0.3, 8, 300, 800) * 0.5
    whoof = lp(noise(d), 300) * expdecay(d, 0.07, 0.005) * 0.6
    return wet(mix(spit, gurgle, whoof), wet=0.25, tail=0.9)


def spawn_water(k):
    d = 1.0
    t = t_of(d)
    rise = bubbles(d, 30, 200, 900) * (t / d) ** 1.2
    swell = lp(noise(d), 700) * (t / d) ** 2.2 * 0.6
    breach = np.pad(splash(0.4, 0.7), (n_of(0.7), 0))
    return wet(mix(rise, swell, breach), wet=0.32, tail=1.1)


def charge_lamprey(k):
    d = 0.7
    t = t_of(d)
    f0 = 380 + 380 * np.clip(t / 0.4, 0, 1)
    src = glottal(1, d, jitter=0, shimmer=0.3)
    phase = 2 * np.pi * np.cumsum(f0 * (1 + 0.05 * lp(noise(d), 30) / 0.1)) / SR
    src = sum((1 / k_ ** 1.2) * np.sin(k_ * phase) for k_ in range(1, 18))
    voice = formants(src, [(900, 1.0), (1800, 0.7), (3200, 0.4)]) * np.sin(np.pi * np.clip(t / d, 0, 1)) ** 0.6
    hiss = hp(noise(d), 3000) * np.sin(np.pi * t / d) * 0.15
    return wet(lp(sat(mix(norm(voice, 0.7), hiss, bubbles(0.4, 6) * 0.3), 1.8), 7000), wet=0.3, tail=1.0)


# ================================================================ render
def render():
    os.makedirs(OUT, exist_ok=True)
    # (file, variants, recipe, sample peak, loudest-50ms target in dB RMS)
    jobs = [
        # combat core (v0.8)
        ("sfx_slash", 4, slash, 0.7, -19), ("sfx_hit", 4, hit, 0.8, -14), ("sfx_crit", 3, crit, 0.85, -11),
        ("sfx_kill", 3, kill, 0.7, -16), ("sfx_hurt", 3, hurt, 0.9, -11), ("sfx_ward_block", 2, ward_block, 0.6, -16),
        ("sfx_step", 5, step, 0.5, -27), ("sfx_pulse", 2, pulse, 0.95, -10), ("sfx_pulse_ready", 1, pulse_ready, 0.5, -17),
        ("sfx_perfect", 2, perfect, 0.55, -18), ("sfx_telegraph", 2, telegraph, 0.45, -18), ("sfx_enemy_shot", 3, enemy_shot, 0.5, -20),
        ("sfx_spawn", 2, spawn, 0.5, -22), ("sfx_boss_roar", 1, boss_roar, 0.9, -11), ("sfx_charge", 1, charge, 0.6, -17),
        ("sfx_room_clear", 1, room_clear, 0.55, -16), ("sfx_fragment", 1, fragment, 0.5, -17),
        ("sfx_defeat", 1, defeat, 0.65, -14), ("sfx_victory", 1, victory, 0.6, -15),
        # interface (v0.11)
        ("sfx_ui_tap", 3, ui_tap, 0.42, -27), ("sfx_ui_confirm", 1, ui_confirm, 0.5, -22), ("sfx_ui_back", 2, ui_back, 0.42, -27),
        ("sfx_ui_page", 3, ui_page, 0.35, -28), ("sfx_ui_deny", 2, ui_deny, 0.5, -23), ("sfx_ui_open", 1, ui_open, 0.42, -24),
        ("sfx_ui_close", 1, ui_close, 0.4, -25), ("sfx_ui_toggle_on", 1, ui_toggle_on, 0.45, -26),
        ("sfx_ui_toggle_off", 1, ui_toggle_off, 0.42, -27),
        # progress & loot
        ("sfx_boon_pick", 2, boon_pick, 0.6, -20), ("sfx_enhance_pick", 1, enhance_pick, 0.6, -19),
        ("sfx_talent_buy", 1, talent_buy, 0.6, -19), ("sfx_loot_common", 1, loot_common, 0.5, -22),
        ("sfx_loot_rare", 1, loot_rare, 0.55, -20), ("sfx_loot_epic", 1, loot_epic, 0.6, -18),
        ("sfx_loot_legendary", 1, loot_legendary, 0.7, -16), ("sfx_equip", 2, equip, 0.55, -22),
        ("sfx_temper", 1, temper, 0.6, -19), ("sfx_map_select", 2, map_select, 0.5, -27), ("sfx_rest", 1, rest, 0.55, -22),
        ("sfx_descend", 1, descend, 0.7, -18), ("sfx_embers", 1, embers, 0.5, -22), ("sfx_heartbeat", 1, heartbeat, 0.7, -18),
        # weapons
        ("sfx_swing_heavy", 3, swing_heavy, 0.75, -18), ("sfx_swing_reap", 3, swing_reap, 0.7, -19),
        ("sfx_swing_quick", 4, swing_quick, 0.6, -21), ("sfx_cast", 3, cast_v2, 0.6, -20),
        ("sfx_hit_heavy", 3, hit_heavy, 0.85, -13), ("sfx_hit_arcane", 3, hit_arcane, 0.7, -16),
        ("sfx_special_verdict", 1, special_verdict, 0.8, -12), ("sfx_special_resonance", 1, special_resonance, 0.7, -14),
        ("sfx_special_soul", 1, special_soul, 0.7, -14), ("sfx_special_crimson", 1, special_crimson, 0.75, -14),
        ("sfx_ult_greatsword", 1, ult_greatsword, 0.8, -13), ("sfx_ult_staff", 1, ult_staff, 0.7, -15),
        ("sfx_ult_scythe", 1, ult_scythe, 0.75, -13), ("sfx_ult_daggers", 1, ult_daggers, 0.75, -14),
        ("sfx_star_impact", 3, star_impact, 0.7, -15),
        # enemies by material and region
        ("sfx_kill_spirit", 2, kill_spirit, 0.6, -17), ("sfx_kill_drowned", 3, kill_drowned, 0.7, -16),
        ("sfx_boss_death", 1, boss_death, 0.9, -12), ("sfx_matriarch_roar", 1, matriarch_roar, 0.9, -12),
        ("sfx_telegraph_water", 2, telegraph_water, 0.5, -18), ("sfx_enemy_shot_brine", 3, shot_brine, 0.5, -20),
        ("sfx_spawn_water", 2, spawn_water, 0.5, -22), ("sfx_charge_lamprey", 2, charge_lamprey, 0.6, -17),
    ]
    only = set(sys.argv[2:])
    for name, count, build, peak, loud in jobs:
        if only and name not in only:
            continue
        variants(name, count, build, peak=peak, loud=loud)
        print(name)
    print("foley done")


if __name__ == "__main__":
    render()
