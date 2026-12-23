import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt
import os, sys

SR = 44100
OUT = sys.argv[1]
rng = np.random.default_rng(7)

def t(d): return np.arange(int(SR*d))/SR
def env(n, a=0.005, d=None, curve=4.0):
    x = np.linspace(0, 1, n)
    att = int(SR*a)
    e = np.exp(-curve*x)
    if att > 0: e[:att] *= np.linspace(0, 1, att)
    return e
def noise(d): return rng.standard_normal(int(SR*d))
def lp(x, f, order=2): return sosfilt(butter(order, f, 'low', fs=SR, output='sos'), x)
def hp(x, f, order=2): return sosfilt(butter(order, f, 'high', fs=SR, output='sos'), x)
def bp(x, lo, hi, order=2): return sosfilt(butter(order, [lo, hi], 'band', fs=SR, output='sos'), x)
def sweep(f0, f1, d, shape='exp'):
    tt = t(d)
    f = f0*(f1/f0)**(tt/d) if shape=='exp' else np.linspace(f0, f1, len(tt))
    return np.sin(2*np.pi*np.cumsum(f)/SR)
def tone(f, d, harm=(1,), amps=(1,)):
    tt = t(d); return sum(a*np.sin(2*np.pi*f*h*tt) for h, a in zip(harm, amps))
def pad(x, d):
    n = int(SR*d); return np.pad(x, (0, max(0, n-len(x))))[:n]
def mix(*xs):
    n = max(len(x) for x in xs); return sum(np.pad(x, (0, n-len(x))) for x in xs)
def delay(x, ms, fb=0.35, mixv=0.35, taps=4):
    out = np.copy(x); dly = int(SR*ms/1000)
    out = np.pad(out, (0, dly*taps))
    for k in range(1, taps+1):
        out[dly*k:dly*k+len(x)] += x*(fb**k)*mixv/0.35
    return out
def save(name, x, peak=0.8, fade=0.01):
    x = np.asarray(x, dtype=np.float64)
    f = int(SR*fade)
    if f and len(x) > f: x[-f:] *= np.linspace(1, 0, f)
    m = np.max(np.abs(x)) or 1
    x = x/m*peak
    wavfile.write(os.path.join(OUT, name+'.wav'), SR, (x*32767).astype(np.int16))

# --- weapon & combat ---
d=0.2; n=int(SR*d)
whoosh = bp(noise(d), 600, 4000)*env(n, 0.02, curve=6)
save('sfx_slash', mix(whoosh, 0.4*sweep(900, 180, d)*env(n, 0.003, curve=10)), 0.7)

d=0.18; n=int(SR*d)
save('sfx_cast', mix(0.6*sweep(500, 1600, d)*env(n, 0.002, curve=9),
                     0.3*hp(noise(d), 4000)*env(n, 0.002, curve=14),
                     0.3*tone(1320, d)*env(n, 0.002, curve=12)), 0.55)

d=0.09; n=int(SR*d)
save('sfx_hit', mix(sweep(180, 60, d)*env(n, 0.001, curve=12), 0.5*lp(noise(d), 2500)*env(n, 0.0005, curve=30)), 0.75)

d=0.35; n=int(SR*d)
save('sfx_crit', mix(sweep(220, 60, d)*env(n, 0.001, curve=14),
                     0.5*tone(1760, d, (1, 2.76), (1, .4))*env(n, 0.001, curve=9),
                     0.4*hp(noise(d), 3000)*env(n, 0.001, curve=25)), 0.75)

d=0.4; n=int(SR*d)
crumble = lp(noise(d), 1800)*env(n, 0.002, curve=7)
grains = np.zeros(n)
for k in range(14):
    p = int(rng.uniform(0, 0.3)*SR); g = lp(noise(0.03), 3000)*env(int(SR*0.03), 0.001, curve=10)
    grains[p:p+len(g)] += g*rng.uniform(0.3, 1)
save('sfx_kill', mix(crumble, 0.6*grains, 0.4*sweep(140, 50, d)*env(n, 0.001, curve=8)), 0.6)

d=0.3; n=int(SR*d)
thud = sweep(120, 45, d)*env(n, 0.001, curve=9)
crack = np.tanh(3*bp(noise(d), 300, 1500))*env(n, 0.001, curve=16)
save('sfx_hurt', mix(thud, 0.5*crack), 0.85)

d=0.25; n=int(SR*d)
save('sfx_ward_block', mix(tone(660, d, (1, 1.5, 2), (1, .5, .3))*env(n, 0.001, curve=10), 0.3*hp(noise(d), 5000)*env(n, 0.001, curve=30)), 0.55)

# --- lantern ---
d=1.1; n=int(SR*d)
boom = sweep(90, 32, d)*env(n, 0.002, curve=5)
body = lp(noise(d), 400)*env(n, 0.01, curve=4)
shimmer = sum(tone(f, d)*env(n, 0.05, curve=3.5)*0.15 for f in (880, 1318.5, 1760, 2637))
air = hp(noise(d), 6000)*env(n, 0.002, curve=6)*0.3
save('sfx_pulse', mix(boom, 0.6*body, shimmer, air), 0.9)

d=0.7; n=int(SR*d)
c1 = tone(1046.5, 0.35, (1, 2.01), (1, .25))*env(int(SR*0.35), 0.003, curve=6)
c2 = tone(1568, 0.5, (1, 2.01), (1, .25))*env(int(SR*0.5), 0.003, curve=5)
save('sfx_pulse_ready', delay(mix(c1, np.pad(c2, (int(SR*0.12), 0))), 140, 0.3), 0.45)

d=0.4; n=int(SR*d)
save('sfx_perfect', mix(0.5*bp(noise(d), 1500, 7000)*np.sin(np.linspace(0, np.pi, n))**2,
                        0.5*tone(2093, d, (1, 3), (1, .2))*np.pad(env(int(SR*0.3), 0.002, curve=8), (int(SR*0.1), 0))[:n]), 0.5)

# --- enemies ---
d=0.3; n=int(SR*d)
save('sfx_telegraph', mix(sweep(110, 220, d)*np.sin(np.linspace(0, np.pi, n)), 0.4*bp(noise(d), 200, 800)*np.sin(np.linspace(0, np.pi, n))), 0.35)

d=0.2; n=int(SR*d)
save('sfx_enemy_shot', mix(sweep(700, 250, d)*env(n, 0.002, curve=9), 0.3*bp(noise(d), 800, 3000)*env(n, 0.002, curve=14)), 0.45)

d=0.6; n=int(SR*d)
rev = (lp(noise(d), 1500)*np.linspace(0, 1, n)**3)
save('sfx_spawn', mix(rev, 0.4*sweep(80, 160, d)*np.linspace(0, 1, n)**2), 0.4, fade=0.05)

d=1.4; n=int(SR*d)
growl_f = 55 + 8*np.sin(2*np.pi*7*t(d))
growl = np.tanh(2.5*np.sin(2*np.pi*np.cumsum(growl_f)/SR))*env(n, 0.08, curve=2.5)
save('sfx_boss_roar', mix(growl, 0.6*lp(noise(d), 600)*env(n, 0.05, curve=2.5)), 0.85)

d=0.9; n=int(SR*d)
save('sfx_charge', mix(0.7*lp(noise(d), 900)*np.linspace(0.2, 1, n)*env(n, 0.01, curve=2), 0.5*sweep(60, 120, d)*env(n, 0.01, curve=2)), 0.55)

# --- UI / flow ---
d=0.06; n=int(SR*d)
save('sfx_ui', mix(tone(1800, d)*env(n, 0.0005, curve=25), 0.3*hp(noise(d), 4000)*env(n, 0.0005, curve=40)), 0.4)

notes = [293.66, 349.23, 440.0, 587.33]  # D minor arpeggio
seq = []
for i, f in enumerate(notes):
    dd = 0.9 if i == len(notes)-1 else 0.5
    seq.append(np.pad(tone(f, dd, (1, 2, 3), (1, .3, .1))*env(int(SR*dd), 0.004, curve=4.5), (int(SR*0.13*i), 0)))
save('sfx_room_clear', delay(mix(*seq), 180, 0.3), 0.5)

d=2.2; n=int(SR*d)
bells = mix(*[np.pad(tone(f, 1.8, (1, 2.76, 5.4), (1, .35, .12))*env(int(SR*1.8), 0.002, curve=3), (int(SR*o), 0))
              for f, o in ((587.33, 0), (698.46, 0.25), (880, 0.5), (1174.66, 0.75))])
save('sfx_fragment', delay(mix(bells, 0.15*hp(noise(d), 5000)*np.sin(np.linspace(0, np.pi, n))**4), 260, 0.4), 0.45, fade=0.3)

d=2.0; n=int(SR*d)
save('sfx_defeat', mix(*(0.4*sweep(f, f*0.5, d)*env(n, 0.05, curve=2) for f in (220, 261.6, 329.6)), 0.4*lp(noise(d), 300)*env(n, 0.05, curve=2)), 0.6, fade=0.3)

d=1.6; n=int(SR*d)
save('sfx_victory', delay(mix(*[np.pad(tone(f, 1.2, (1, 2, 3), (1, .3, .1))*env(int(SR*1.2), 0.004, curve=3), (int(SR*o), 0))
                         for f, o in ((293.66, 0), (369.99, 0.15), (440, 0.3), (587.33, 0.45))]), 220, 0.35), 0.55, fade=0.3)
print("sfx done")
