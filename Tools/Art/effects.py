"""Draws the combat effect textures used by Game/Effects.swift.

    python3 effects.py [output folder]

White textures are tinted in the game. The slash sheets carry their own colour.
Needs numpy, Pillow and scipy.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "Darkened Path", "Art")
rng = np.random.default_rng(7)


def noise(h, w, cell, octaves=4):
    """Smooth value noise, 0...1. `cell` is (vertical, horizontal) in pixels."""
    out = np.zeros((h, w), np.float32)
    total = 0.0
    for o in range(octaves):
        cy, cx = max(1, cell[0] / 2 ** o), max(1, cell[1] / 2 ** o)
        g = rng.random((int(h / cy) + 3, int(w / cx) + 3)).astype(np.float32)
        z = ndimage.zoom(g, (cy, cx), order=1)[:h, :w]
        out += z / 2 ** o
        total += 1 / 2 ** o
    out /= total
    return (out - out.min()) / (np.ptp(out) + 1e-6)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def white(name, alpha, shade=None):
    alpha = np.clip(alpha, 0, 1)
    v = np.full(alpha.shape, 255, np.uint8) if shade is None else (np.clip(shade, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(np.dstack([v, v, v, (alpha * 255).astype(np.uint8)]), "RGBA").save(os.path.join(OUT, name + ".png"))


def field(n, m=None):
    m = m or n
    y, x = np.mgrid[0:m, 0:n].astype(np.float32)
    x = (x + .5) / n * 2 - 1
    y = 1 - (y + .5) / m * 2
    return x, y, np.hypot(x, y), np.arctan2(y, x)


def smoke():
    x, y, r, a = field(128)
    n = noise(128, 128, (36, 36))
    body = smooth(1.0, 0.15, r + (n - .5) * .9)
    white("fx_smoke", body * (.55 + .45 * n) * smooth(1, .8, r), .75 + .25 * n)


def shard():
    big = 256
    im = Image.new("RGBA", (big, big), (255, 255, 255, 0))
    d = ImageDraw.Draw(im)
    p = [(30, 150), (96, 40), (226, 96), (190, 200), (92, 226)]
    c = (128, 130)
    for i, v in enumerate((235, 255, 170, 120, 185)):
        d.polygon([p[i], p[(i + 1) % 5], c], fill=(v, v, v, 255))
    im.resize((32, 32), Image.LANCZOS).save(os.path.join(OUT, "fx_shard.png"))


def drop():
    x, y, r, a = field(32, 48)
    yy = y * 1.05
    width = .72 * np.sqrt(np.clip(1 - ((yy + .32) / .62) ** 2, 0, 1))
    width = np.where(yy > -.32, .72 * np.clip(1 - (yy + .32) / 1.25, 0, 1) ** 1.3, width)
    body = smooth(0, .16, width - np.abs(x))
    shine = np.exp(-(((x + .22) / .16) ** 2 + ((yy + .3) / .24) ** 2))
    white("fx_drop", body * (.55 + .45 * smooth(.3, .75, np.abs(x) + .25 * np.abs(yy)) + .5 * shine), .82 + .4 * shine)


def streak():
    x, y, r, a = field(96, 24)
    u = (x + 1) / 2
    core = np.exp(-(y / (.08 + .30 * u)) ** 2)
    white("fx_streak", core * smooth(0, .8, u) * smooth(1, .9, u))


def star():
    x, y, r, a = field(160)
    arm = lambda p, q, w, l: np.exp(-np.abs(q) / (w * np.clip(1 - np.abs(p) / l, .001, 1))) * smooth(l, 0, np.abs(p))
    d = np.sqrt(.5)
    u, v = (x + y) * d, (x - y) * d
    k = arm(x, y, .035, 1) + arm(y, x, .035, 1) + .6 * arm(u, v, .025, .55) + .6 * arm(v, u, .025, .55)
    white("fx_star", k + np.exp(-(r / .16) ** 2) + .25 * np.exp(-(r / .4) ** 2))


def crack():
    n = 384
    s = 3
    im = Image.new("L", (n * s, n * s), 0)
    d = ImageDraw.Draw(im)
    c = n * s / 2

    def branch(px, py, ang, length, width, depth):
        steps = max(3, int(length / (13 * s)))
        for i in range(steps):
            ang += rng.normal(0, .30)
            q = (px + np.cos(ang) * length / steps, py + np.sin(ang) * length / steps)
            w = width * (1 - i / steps) + .8 * s
            d.line([(px, py), q], fill=255, width=int(w))
            d.ellipse([q[0] - w / 2, q[1] - w / 2, q[0] + w / 2, q[1] + w / 2], fill=255)
            px, py = q
            if depth < 2 and rng.random() < .42:
                branch(px, py, ang + rng.choice([-1, 1]) * rng.uniform(.5, 1.0), length * rng.uniform(.25, .45), w * .65, depth + 1)

    for k in range(9):
        branch(c, c, k / 9 * 2 * np.pi + rng.uniform(-.25, .25), c * rng.uniform(.62, .94), 5.5 * s, 0)
    m = np.asarray(im.resize((n, n), Image.LANCZOS)).astype(np.float32) / 255
    white("fx_crack", m)


def shockwave():
    x, y, r, a = field(320)
    th = ((a + np.pi) / (2 * np.pi) * 319).astype(int)
    rr = np.clip((r * 160).astype(int), 0, 159)
    ns = noise(160, 320, (30, 9))
    ns = ns * .5 + np.roll(ns[:, ::-1], 7, 1) * .5
    k = ns[rr, th]
    front = np.exp(-((r - .93) / .022) ** 2)
    wake = smooth(.45, .92, r) * smooth(.955, .93, r) * (k ** 1.6) * .85
    white("fx_shockwave", front + wake)


def rune():
    n, s = 320, 3
    im = Image.new("L", (n * s, n * s), 0)
    d = ImageDraw.Draw(im)
    c = n * s / 2
    ring = lambda q, w: d.ellipse([c - q * c, c - q * c, c + q * c, c + q * c], outline=255, width=int(w * s))
    ring(.97, 2.4)
    ring(.90, 1.1)
    ring(.66, 1.6)
    ring(.28, 1.3)
    pt = lambda q, t: (c + np.cos(t) * q * c, c + np.sin(t) * q * c)
    for k in range(3):
        for off in (0, np.pi / 3):
            d.line([pt(.66, k * 2 * np.pi / 3 + off), pt(.66, (k + 1) * 2 * np.pi / 3 + off)], fill=190, width=int(1.3 * s))
    for k in range(48):
        t = k / 48 * 2 * np.pi
        d.line([pt(.90, t), pt(.86 if k % 4 else .82, t)], fill=200, width=int(1 * s))
    for k in range(12):
        t0 = (k + .5) / 12 * 2 * np.pi
        # An invented angular script: a stem and two or three strokes.
        loc = lambda u, v: pt(.76 + v * .058, t0 + u * .085)
        d.line([loc(0, -1), loc(0, 1)], fill=255, width=int(1.6 * s))
        for _ in range(int(rng.integers(2, 4))):
            side, v = rng.choice([-1, 1]), rng.uniform(-.8, .8)
            d.line([loc(0, v), loc(side, np.clip(v + rng.choice([-.6, .6]), -1, 1))], fill=255, width=int(1.5 * s))
    m = np.asarray(im.resize((n, n), Image.LANCZOS)).astype(np.float32) / 255
    halo = ndimage.gaussian_filter(m, 5) * 1.1
    white("fx_rune", m + halo * .6)


def swirl():
    x, y, r, a = field(384)
    n = noise(384, 384, (40, 40))
    phase = a * 4 + 9.5 * np.log(r + .06) + (n - .5) * 2.2
    arms = (np.sin(phase) * .5 + .5) ** 2.4
    fine = (np.sin(phase * 3 + 1.4) * .5 + .5) ** 5 * .5
    foam = smooth(.62, .8, n) * .4
    edge = smooth(1.0, .86, r) * smooth(.03, .22, r)
    rim = np.exp(-((r - .92 - (n - .5) * .07) / .03) ** 2) * .9
    white("fx_swirl", (arms * .8 + fine + foam * arms) * edge + rim, .7 + .3 * arms)


def wave():
    """A breaking crest that travels to the right."""
    n, m = 192, 256
    y, x = np.mgrid[0:m, 0:n].astype(np.float32)
    u, v = x / n, y / m * 2 - 1
    ns = noise(m, n, (18, 40))
    ns2 = noise(m, n, (10, 14))
    front = .86 - .34 * v ** 2 + (ns2 - .5) * .10
    d = front - u
    lip = np.exp(-(np.clip(d, 0, 1) / .055) ** 1.2) * (d > 0)
    body = smooth(.75, 0, d) * (d > 0) * (.18 + .95 * smooth(.42, .85, ns))
    side = smooth(1, .72, np.abs(v))
    white("fx_wave", ndimage.gaussian_filter((lip + body) * side, .7), .72 + .28 * np.clip(lip + ns * .4, 0, 1))


def beam():
    x, y, r, a = field(96, 320)
    n = noise(320, 96, (150, 7))
    core = np.exp(-(x / .16) ** 2) + .55 * np.exp(-(x / .42) ** 2) * (.45 + .75 * n)
    up = smooth(1, -.1, y) * smooth(-1, -.93, y)
    white("fx_beam", core * up * smooth(1, .7, np.abs(x)))


def claw():
    x, y, r, a = field(192)
    out = np.zeros_like(x)
    for k in (-1, 0, 1):
        cx = x - k * .36 + .12 * k * y - .30 * (1 - y ** 2) + .2
        w = .105 * np.sqrt(np.clip(1 - (y / (.92 - .12 * abs(k))) ** 2, 0, 1)) * (.6 + .4 * smooth(-1, .6, y))
        out += smooth(0, .035, w - np.abs(cx)) + .35 * np.exp(-(cx / .10) ** 2) * smooth(.92 - .12 * abs(k), .5, np.abs(y))
    white("fx_claw", out)


def spear():
    """The Bone Lancer's thrown spear, tip to the right."""
    s = 4
    w, h = 192 * s, 36 * s
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cy = h / 2
    P = lambda pts: [(a * s, cy + b * s) for a, b in pts]
    ink = (10, 12, 16, 255)
    shaft = [(14, -2.2), (60, -3.2), (100, -2.4), (142, -3.2), (142, 3.2), (100, 2.6), (60, 3.0), (14, 2.4)]
    head = [(136, -4), (150, -11), (149, -6), (188, 0), (152, 7), (142, 13), (143, 6), (136, 4)]
    knob = [(4, -5), (12, -6), (18, -2.4), (18, 2.6), (12, 6), (4, 5), (8, 0)]
    for g in (shaft, head, knob):
        d.line(P(g + g[:1]), fill=ink, width=int(3.6 * s), joint="curve")
    for g, c in ((shaft, (196, 184, 156)), (head, (226, 217, 194)), (knob, (184, 172, 146))):
        d.polygon(P(g), fill=c + (255,))
    d.polygon(P([(14, .6), (142, .8), (142, 3.2), (14, 2.4)]), fill=(139, 126, 104, 255))
    d.polygon(P([(140, 1), (188, 0), (152, 7), (142, 12), (143, 5)]), fill=(156, 144, 122, 255))
    d.line(P([(146, -2.5), (178, -.6)]), fill=(255, 250, 232, 255), width=int(1.2 * s))
    for q in (64, 69, 74, 79):
        d.line(P([(q, -4.2), (q + 3, 4.2)]), fill=(38, 62, 54, 255), width=int(3 * s))
    d.polygon(P([(126, -5), (134, -5), (134, 5), (126, 5)]), fill=(151, 112, 58, 255), outline=ink)
    d.polygon(P([(130, -3), (133, 0), (130, 3), (127, 0)]), fill=(95, 216, 200, 255))
    im.resize((192, 36), Image.LANCZOS).save(os.path.join(OUT, "fx_bonespear.png"))


def sheet(name, frames, columns):
    h, w = frames[0].shape[:2]
    rows = -(-len(frames) // columns)
    im = Image.new("RGBA", (w * columns, h * rows))
    for i, f in enumerate(frames):
        im.paste(Image.fromarray((np.clip(f, 0, 1) * 255).astype(np.uint8), "RGBA"), (i % columns * w, i // columns * h))
    im.save(os.path.join(OUT, name + ".png"))


def slashes():
    """Eight frames each. The blade's origin is 0.15 reach from the left edge,
    centred vertically; one reach is 176 px. Matches SlashSheet in Effects.swift."""
    reach, x0, wide, tall = 176, .15, 1.30, 2.24
    w, h = int(round(reach * wide)), int(round(reach * tall))
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    x = x / reach - x0
    y = tall / 2 - y / reach
    r, a = np.hypot(x, y), np.arctan2(y, x)
    specs = {
        # half angle, inner radius at the widest point, core, middle, edge colour, number of cuts
        "greatsword": (70, .50, (1, .98, .92), (.98, .74, .36), (.55, .22, .08), 1),
        "scythe": (55, .62, (.97, 1, 1), (.36, .86, .88), (.36, .20, .62), 1),
        "curse": (60, .46, (1, .97, 1), (.72, .54, .96), (.28, .12, .50), 1),
        "daggers": (40, .56, (1, 1, 1), (.42, .92, .90), (.70, .16, .26), 2),
    }
    for name, (deg, inner, core, mid, edge, cuts) in specs.items():
        half = np.radians(deg)
        frames = []
        polar = [noise(200, 260, (7, 120), 3) for _ in range(cuts)]
        ragged = noise(200, 260, (60, 14), 3)
        eat = noise(h, w, (34, 34))
        for f in range(8):
            t = f / 7
            rgb = np.zeros((h, w, 3), np.float32)
            alpha = np.zeros((h, w), np.float32)
            for c in range(cuts):
                flipped = c == 1
                aa = -a if flipped else a
                tc = np.clip(t * 1.15 - .14 * c, 0, 1)
                if t * 1.15 - .14 * c < 0:
                    continue
                head = -half + 2 * half * min(1, .55 + tc * 2.6)
                tail = -half + 2 * half * max(0, (tc - .3) * .85)
                span = max(head - tail, .02)
                q = (aa - tail) / span
                inside = (q > 0) & (q < 1)
                taper = np.clip(np.sin(np.clip(q, 0, 1) ** 1.5 * np.pi), 0, 1) ** .6
                rad = 1.0 - (.05 * c)
                nx = np.clip(((aa + half) / (2 * half) * 259), 0, 259).astype(int)
                ny = np.clip(r * 180, 0, 199).astype(int)
                outer = rad - .05 * (1 - taper)
                ri = outer - (outer - inner * (.86 + .3 * ragged[ny, nx])) * taper * (1 - .35 * tc)
                k = (r - ri) / np.maximum(outer - ri, 1e-3)
                body = inside * (k > 0) * smooth(1.05, .985, r / np.maximum(outer, .01))
                fibre = polar[c][ny, nx]
                density = np.clip(k, 0, 1) ** 1.1 * (.08 + 1.5 * smooth(.25, .85, fibre))
                blade = smooth(.80, .97, k) * inside
                gone = smooth(tc * .95 - .22, tc * .95 + .02, eat * .6 + np.clip(k, 0, 1) * .42)
                al = np.clip(body * (density + blade * .9), 0, 1) * np.where(tc > .2, gone, 1)
                heat = np.clip(density * .95 + blade * .8 - tc * .35, 0, 1)[..., None]
                col = np.where(heat < .5, np.array(edge) + (np.array(mid) - np.array(edge)) * heat * 2,
                               np.array(mid) + (np.array(core) - np.array(mid)) * (heat * 2 - 1))
                rgb = rgb * (1 - al[..., None]) + col * al[..., None]
                alpha = alpha + al * (1 - alpha)
            rgb = rgb / np.maximum(alpha, 1e-3)[..., None]
            soft = np.dstack([ndimage.gaussian_filter(rgb[..., i], .5) for i in range(3)] + [ndimage.gaussian_filter(alpha, .6)])
            frames.append(soft)
        sheet("fx_slash_" + name, frames, 4)


def impact():
    """Six frames of a hit: a hot core that breaks into rays. White."""
    x, y, r, a = field(160)
    rays = 13
    ang = np.sort(rng.uniform(-np.pi, np.pi, rays))
    ln, wd = rng.uniform(.55, 1, rays), rng.uniform(.05, .11, rays)
    frames = []
    for f in range(6):
        t = f / 5
        out = np.exp(-(r / (.30 * (1 - t) ** 1.5 + .02)) ** 2) * (1 - t) * 1.3
        for q, l, w in zip(ang, ln, wd):
            u = x * np.cos(q) + y * np.sin(q)
            v = -x * np.sin(q) + y * np.cos(q)
            s0, s1 = l * (t ** .7) * .85, l * (.35 + .65 * min(1, t * 1.8))
            k = np.clip((u - s0) / max(s1 - s0, .01), 0, 1)
            ww = w * np.sin(np.pi * k ** .6) * (1 - t * .75)
            out += smooth(0, .02, ww - np.abs(v)) * (u > s0) * (u < s1)
        out = np.clip(out, 0, 1) * smooth(1, .9, r)
        frames.append(np.dstack([np.ones_like(out)] * 3 + [out]))
    sheet("fx_impact", frames, 6)


def splash():
    """Eight frames of a water crown seen from the side, base at the bottom. White."""
    n, m, s = 200, 160, 3
    k = 17
    pos = np.linspace(-1, 1, k) + rng.uniform(-.05, .05, k)
    top = rng.uniform(.55, 1, k) * (1 - .35 * np.abs(pos))
    mottled = noise(m, n, (30, 6))
    frames = []
    for f in range(8):
        t = f / 7
        im = Image.new("L", (n * s, m * s), 0)
        d = ImageDraw.Draw(im)
        rise = np.sin(np.pi * min(1, t * 1.05) ** .62)
        spread = .28 + .62 * t ** .6
        base = (m - 20) * s
        for p, q in zip(pos, top):
            bx = n * s / 2 + p * spread * n * s * .42
            hx = bx + p * n * s * .13 * (rise + t)
            hy = base - q * rise * m * s * .78
            w = (9 - 6.5 * t) * s
            if rise > .04:
                mx, my = (bx * .75 + hx * .25), base - q * rise * m * s * .5
                d.polygon([(bx - w * 1.5, base), (mx - w * .55, my), (hx - w * .15, hy), (hx + w * .15, hy), (mx + w * .55, my),
                           (bx + w * 1.5, base)], fill=int(235 * (1 - t * .5)))
            z = (4.6 - 3 * t) * s * (.6 + .6 * q)
            yy = hy - 7 * s * (1 - t) + 26 * s * t * t
            d.ellipse([hx - z, yy - z, hx + z, yy + z], fill=int(255 * (1 - t ** 3)))
        rw, rh = spread * n * s * .5, spread * 22 * s
        for g, wd in ((1, 4), (.72, 2.4)):
            d.ellipse([n * s / 2 - rw * g, base - rh * g * .8, n * s / 2 + rw * g, base + rh * g * .8],
                      outline=int(255 * (1 - t) ** .8), width=max(1, int(wd * s * (1 - t * .6))))
        a = np.asarray(im.resize((n, m), Image.LANCZOS)).astype(np.float32) / 255
        grad = np.linspace(1, .38, m)[:, None] ** 1.2
        a = np.clip(a * grad * (.45 + .8 * mottled) + ndimage.gaussian_filter(a, 5) * .35, 0, 1) * (1 - t ** 4)
        frames.append(np.dstack([np.ones_like(a)] * 3 + [a]))
    sheet("fx_splash", frames, 4)


for draw in (smoke, shard, drop, streak, star, crack, shockwave, rune, swirl, wave, beam, claw, spear, slashes, impact, splash):
    draw()
