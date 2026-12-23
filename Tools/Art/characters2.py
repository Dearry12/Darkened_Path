"""Darkened Path — realistic character and weapon sprites (v0.9).

Every body part is drawn as a cairo mask, then *lit* rather than flat-filled:
  * a height map is grown from the mask (plus folds, ribs, plates, seams),
  * normals from the height map are lit by a key light from the upper left,
    a cool fill, specular highlights for metal and wet skin, and a cyan rim
    light from the lantern side,
  * material textures (woven cloth, brushed steel, bone, skin, wet flesh) are
    multiplied in,
  * each new part casts a soft contact shadow on what lies beneath it,
  * emissive details (eyes, curse cracks, crystals) bloom on top.
Run: python3 characters2.py <outdir>
"""
import math
import os
import sys

import cairocffi as cairo
import numpy as np
from scipy.ndimage import binary_dilation, gaussian_filter, zoom

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
S = 8  # pixels per point
rng = np.random.default_rng(31)


def hexc(h):
    return np.array([(h >> 16 & 255) / 255, (h >> 8 & 255) / 255, (h & 255) / 255])


LIGHT = np.array([-0.55, -0.65, 0.52])
LIGHT /= np.linalg.norm(LIGHT)
HALF = LIGHT + np.array([0, 0, 1.0])
HALF /= np.linalg.norm(HALF)
RIM = hexc(0x42D6CF)
FILL = hexc(0x6B6E9A)


# ---------------------------------------------------------------- textures
def fbm(h, w, scales=(2, 4, 8, 16, 32), seed=None):
    g = np.random.default_rng(seed) if seed is not None else rng
    out = np.zeros((h, w))
    amp = 1.0
    for s in scales:
        small = g.standard_normal((max(2, h // s), max(2, w // s)))
        out += amp * zoom(small, (h / small.shape[0], w / small.shape[1]), order=3)[:h, :w]
        amp *= 0.55
    out -= out.mean()
    return out / (np.abs(out).max() + 1e-9)


def texture(kind, h, w):
    if kind == "cloth":
        fibres = gaussian_filter(rng.standard_normal((h, w)), (5, 0.7))
        weave = np.sin(np.arange(w) * 1.9)[None, :] * np.sin(np.arange(h) * 1.9)[:, None]
        t = 0.10 * fibres / (np.abs(fibres).max() + 1e-9) + 0.03 * weave + 0.12 * fbm(h, w)
    elif kind == "metal":
        brush = gaussian_filter(rng.standard_normal((h, w)), (0.6, 7))
        t = 0.10 * brush / (np.abs(brush).max() + 1e-9) + 0.08 * fbm(h, w, (8, 16, 32))
        for _ in range(int(h * w / 9000) + 3):  # scratches
            y, x = rng.integers(0, h), rng.integers(0, w)
            length = rng.integers(8, 30)
            for k in range(length):
                yy, xx = y + int(k * 0.3), x + k
                if 0 <= yy < h and 0 <= xx < w:
                    t[yy, xx] += 0.18
    elif kind == "bone":
        pits = (rng.random((h, w)) > 0.995).astype(float)
        t = 0.16 * fbm(h, w) - 0.4 * gaussian_filter(pits, 1.2)
    elif kind == "skin":
        t = 0.12 * fbm(h, w) + 0.05 * fbm(h, w, (1, 2))
    elif kind == "wet":
        t = 0.18 * fbm(h, w, (3, 6, 12, 24))
    elif kind == "leather":
        t = 0.14 * fbm(h, w, (1, 2, 4)) + 0.08 * fbm(h, w)
    elif kind == "wood":
        grain = gaussian_filter(rng.standard_normal((h, w)), (0.5, 12))
        t = 0.18 * grain / (np.abs(grain).max() + 1e-9) + 0.05 * fbm(h, w)
    else:
        t = 0.06 * fbm(h, w)
    return 1 + t


MATERIALS = {
    #           ambient diffuse spec  shininess rim  texture
    "cloth":   (0.34, 0.80, 0.05, 8, 0.45, "cloth"),
    "leather": (0.30, 0.80, 0.20, 18, 0.40, "leather"),
    "metal":   (0.22, 0.70, 0.95, 40, 0.55, "metal"),
    "gold":    (0.28, 0.80, 1.10, 30, 0.40, "metal"),
    "bone":    (0.34, 0.82, 0.25, 14, 0.40, "bone"),
    "skin":    (0.32, 0.82, 0.18, 12, 0.45, "skin"),
    "wet":     (0.28, 0.78, 0.70, 30, 0.50, "wet"),
    "wood":    (0.30, 0.80, 0.12, 10, 0.35, "wood"),
    "glass":   (0.40, 0.60, 1.40, 60, 0.60, None),
    "void":    (0.05, 0.10, 0.00, 1, 0.10, None),
}


# ---------------------------------------------------------------- canvas
class Sprite:
    def __init__(self, wpt, hpt, origin=None):
        self.wpt, self.hpt = wpt, hpt
        self.W, self.H = int(wpt * S), int(hpt * S)
        self.origin = origin if origin is not None else (wpt / 2, hpt / 2)
        self.rgb = np.zeros((self.H, self.W, 3))
        self.a = np.zeros((self.H, self.W))
        self.glow = np.zeros((self.H, self.W, 3))
        ys, xs = np.mgrid[0:self.H, 0:self.W]
        self.ys, self.xs = ys / S - self.origin[1], xs / S - self.origin[0]

    def mask(self, draw, fill=True):
        surf = cairo.ImageSurface(cairo.FORMAT_A8, self.W, self.H)
        c = cairo.Context(surf)
        c.scale(S, S)
        c.translate(*self.origin)
        c.set_line_join(cairo.LINE_JOIN_ROUND)
        c.set_line_cap(cairo.LINE_CAP_ROUND)
        draw(c)
        if fill:
            c.fill()
        surf.flush()
        stride = surf.get_stride()
        buf = np.frombuffer(surf.get_data(), dtype=np.uint8).reshape(self.H, stride)[:, : self.W]
        return buf.astype(float) / 255.0

    def part(self, draw, color, material="cloth", bevel=2.5, bump=1.0, height=None, shadow=0.45,
             tint_bottom=0.55, emissive=None):
        """Draws a lit part over what is already there."""
        m = self.mask(draw)
        if m.max() <= 0:
            return m
        # Contact shadow on the layers beneath.
        if shadow > 0:
            sh = gaussian_filter(np.roll(np.roll(m, int(1.2 * S), 0), int(0.6 * S), 1), 1.4 * S) * shadow
            self.rgb *= (1 - sh * self.a)[:, :, None]
        amb, kd, ks, shin, rim, tex = MATERIALS[material]
        h = gaussian_filter(m, bevel * S) * bump * 12
        if height is not None:
            h = h + height * m * 6
        gy, gx = np.gradient(h)
        n = np.dstack([-gx, -gy, np.ones_like(h)])
        n /= np.linalg.norm(n, axis=2, keepdims=True)
        diff = np.clip(n @ LIGHT, 0, 1)
        fill = np.clip(n @ np.array([0.6, 0.3, 0.75]), 0, 1) * 0.25
        spec = np.clip(n @ HALF, 0, 1) ** shin * ks
        rim_term = np.clip(n[:, :, 0], 0, 1) ** 2.2 * rim * np.clip(1 - n[:, :, 2], 0, 1) * 2.2
        base = np.broadcast_to(np.asarray(color, dtype=float), (self.H, self.W, 3)).copy() \
            if np.ndim(color) == 1 else color
        # Darker toward the bottom of each part: ground bounce is weak in a crypt.
        ys = np.arange(self.H)[:, None]
        rows = np.where(m.max(axis=1) > 0.05)[0]
        top, bottom = rows.min(), rows.max() + 1
        vertical = np.clip((ys - top) / max(1, bottom - top), 0, 1)
        base = base * (1 - (1 - tint_bottom) * vertical[:, :, None] * 0.8)
        if tex:
            base = base * texture(tex, self.H, self.W)[:, :, None]
        lit = base * (amb + kd * diff[:, :, None]) + base * FILL * fill[:, :, None] \
            + spec[:, :, None] * np.array([1.0, 0.97, 0.92]) + RIM * rim_term[:, :, None] * 0.6
        if emissive is not None:
            lit = lit + np.asarray(emissive) * m[:, :, None]
        a = m[:, :, None]
        self.rgb = lit * a + self.rgb * (1 - a)
        self.a = m + self.a * (1 - m)
        return m

    def lines(self, draw, color, width=0.5, alpha=0.6, blur=0.3):
        """Painted creases, seams and cracks: darkens or tints along strokes."""
        def stroke(c):
            draw(c)
            c.set_line_width(width)
            c.stroke()
        m = gaussian_filter(self.mask(stroke, fill=False), blur * S) * alpha * self.a
        col = np.asarray(color)
        self.rgb = self.rgb * (1 - m[:, :, None]) + col * m[:, :, None]

    def emit(self, x, y, radius, color, strength=1.0, core=None):
        d2 = (self.xs - x) ** 2 + (self.ys - y) ** 2
        g = np.exp(-d2 / (2 * (radius * 0.5) ** 2)) * strength
        self.glow += g[:, :, None] * np.asarray(color)
        if core is not None:
            c2 = np.exp(-d2 / (2 * (radius * 0.12) ** 2))
            self.glow += c2[:, :, None] * np.asarray(core) * strength

    def emit_mask(self, draw, color, blur=0.8, strength=1.0, width=None):
        def shape(c):
            draw(c)
            if width:
                c.set_line_width(width)
                c.stroke()
            else:
                c.fill()
        m = self.mask(shape, fill=False)
        g = gaussian_filter(m, blur * S) * 1.6 + m
        self.glow += g[:, :, None] * np.asarray(color) * strength

    def save(self, name, outline=0.6, out_scale=0.5):
        a = np.clip(self.a, 0, 1)
        rgb = np.clip(self.rgb, 0, 1)
        # Dark outline so sprites read on any floor.
        ring = binary_dilation(a > 0.4, iterations=int(outline * S)) & ~(a > 0.4)
        ring = gaussian_filter(ring.astype(float), 0.6)
        out_a = np.clip(a + ring, 0, 1)
        out_rgb = (rgb * a[:, :, None] + np.array([0.02, 0.02, 0.035]) * ring[:, :, None]) / np.maximum(out_a, 1e-6)[:, :, None]
        # Bloom: emissive light spills slightly outside the silhouette.
        glow = self.glow
        bloom_a = np.clip(glow.max(axis=2) * 0.9, 0, 1)
        out_rgb = out_rgb * out_a[:, :, None] + glow
        out_a = np.clip(out_a + bloom_a * (1 - out_a), 0, 1)
        out_rgb = np.clip(out_rgb / np.maximum(out_a, 1e-6)[:, :, None], 0, 1)
        img = np.dstack([out_rgb, out_a])
        if out_scale != 1:
            img = zoom(img, (out_scale, out_scale, 1), order=1)
        img = np.clip(img, 0, 1)
        # Straight alpha -> PNG
        from PIL import Image
        Image.fromarray((img * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))
        print(name, img.shape[1], img.shape[0])


# ---------------------------------------------------------------- path helpers
def ellipse(c, x, y, rx, ry, rot=0):
    c.save()
    c.translate(x, y)
    c.rotate(rot)
    c.scale(rx, ry)
    c.arc(0, 0, 1, 0, 2 * math.pi)
    c.restore()


def blob(c, pts):
    """Closed Catmull-Rom spline through points."""
    n = len(pts)
    c.move_to(*pts[0])
    for i in range(n):
        p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        c.curve_to(c1[0], c1[1], c2[0], c2[1], p2[0], p2[1])
    c.close_path()


def folds(sprite, x0, x1, y0, y1, count, depth=0.6, sway=0.0):
    """Vertical cloth folds as a height field."""
    xs, ys = sprite.xs, sprite.ys
    phase = (xs - x0) / max(1e-6, (x1 - x0)) * count * 2 * math.pi + np.sin(ys * 0.25) * sway
    inside = ((ys > y0) & (ys < y1)).astype(float)
    ramp = np.clip((ys - y0) / max(1e-6, (y1 - y0)), 0, 1)
    return np.sin(phase) * depth * inside * (0.3 + 0.7 * ramp)


def ridges(sprite, y0, y1, count, depth=0.5, curve=0.0):
    ys = sprite.ys + curve * sprite.xs ** 2
    inside = ((sprite.ys > y0) & (sprite.ys < y1)).astype(float)
    return np.sin((ys - y0) / max(1e-6, (y1 - y0)) * count * 2 * math.pi) * depth * inside


# ================================================================ THE VESSEL
def vessel():
    sp = Sprite(36, 42, origin=(18, 21))
    CLOAK = hexc(0x2C3044)
    # Boots
    for sx in (-1, 1):
        sp.part(lambda c, sx=sx: blob(c, [(sx * 2.0, 12), (sx * 5.0, 12.5), (sx * 5.6, 17.6), (sx * 1.6, 18.2), (sx * 1.2, 15)]),
                hexc(0x2A1E18), "leather", bevel=1.0)
    # Cloak body with folds
    body = lambda c: blob(c, [(-6.5, -6), (6.5, -6), (9.5, 4), (12, 15.5), (7, 16.6), (2, 15.4), (-3, 16.8), (-8.5, 15.6), (-12, 15), (-9.5, 4)])
    sp.part(body, CLOAK, "cloth", bevel=3.5, height=folds(sp, -12, 12, -4, 17, 4.5, 0.9, sway=0.6))
    # Torn hem strips
    for x, l in ((-10, 2.5), (-6, 1.8), (-1, 2.8), (4, 2.2), (9, 2.6)):
        sp.part(lambda c, x=x, l=l: blob(c, [(x - 1.2, 14.8), (x + 1.2, 14.8), (x + 0.4, 15.2 + l), (x - 0.3, 15.5 + l)]),
                CLOAK * 0.85, "cloth", bevel=0.6, shadow=0.2)
    # Belt and pouch
    sp.part(lambda c: blob(c, [(-8.2, 2.2), (8.2, 2.2), (8.4, 4.0), (-8.4, 4.0)]), hexc(0x3A2A20), "leather", bevel=0.6)
    sp.part(lambda c: ellipse(c, 0, 3.1, 1.2, 1.0), hexc(0xB08A4A), "gold", bevel=0.5)
    sp.part(lambda c: blob(c, [(-7.5, 3.6), (-4.6, 3.6), (-4.4, 7.2), (-7.4, 7.4)]), hexc(0x4A3324), "leather", bevel=0.8)
    # Wrapped forearm (left) peeking out of the cloak
    sp.part(lambda c: blob(c, [(-10.2, -0.5), (-7.6, -1.0), (-7.2, 6.5), (-9.6, 7.2), (-10.8, 3)]),
            hexc(0x8D877A), "cloth", bevel=1.0, height=ridges(sp, -1, 7, 5, 0.6, curve=0.08))
    sp.part(lambda c: ellipse(c, -8.6, 8.2, 1.8, 1.5), hexc(0xB9A48C), "skin", bevel=0.8)
    # Shoulder mantle
    sp.part(lambda c: blob(c, [(-9.5, -3.5), (-4, -7.5), (4, -7.5), (9.5, -3.5), (8, -0.5), (0, 0.8), (-8, -0.5)]),
            hexc(0x353A52), "cloth", bevel=2.2, height=folds(sp, -9, 9, -6, 0, 3, 0.5))
    # Hood
    hood = lambda c: blob(c, [(-6.8, -5.5), (-7.6, -12), (-4.5, -18.8), (0, -20.2), (4.5, -18.8), (7.6, -12), (6.8, -5.5), (0, -4.2)])
    sp.part(hood, hexc(0x2E3248), "cloth", bevel=3.0, height=folds(sp, -7, 7, -19, -5, 2.5, 0.5))
    # Face opening (shadow)
    sp.part(lambda c: ellipse(c, 0, -10.6, 4.4, 5.3), hexc(0x050507), "void", bevel=1.5, shadow=0.0)
    # Porcelain mask
    mask_shape = lambda c: blob(c, [(-3.4, -12.6), (0, -14.8), (3.4, -12.6), (3.0, -8.6), (0, -6.4), (-3.0, -8.6)])
    sp.part(mask_shape, hexc(0xEDE7DA), "bone", bevel=1.6, bump=1.4, shadow=0.5)
    for sx in (-1, 1):
        sp.part(lambda c, sx=sx: blob(c, [(sx * 2.6, -11.0), (sx * 0.8, -10.7), (sx * 0.9, -10.1), (sx * 2.5, -10.3)]),
                hexc(0x09090C), "void", bevel=0.3, shadow=0)
        sp.emit(sx * 1.7, -10.5, 2.2, RIM * 0.9, 0.6)
    sp.lines(lambda c: (c.move_to(1.6, -14.0), c.line_to(1.0, -12.4), c.line_to(1.8, -11.6), c.line_to(1.3, -10.9)),
             hexc(0x7651A8), width=0.35, alpha=0.9)
    sp.emit(1.4, -12.5, 1.6, hexc(0xB78BF2), 0.35)
    # Curse cracks on the chest
    crack = lambda c: (c.move_to(-4, 5), c.line_to(-2.3, 7.4), c.line_to(-3, 9.6), c.line_to(-0.8, 11.6),
                       c.move_to(-2.3, 7.4), c.line_to(-0.5, 6.6))
    sp.lines(crack, hexc(0x2A1F40), width=0.7, alpha=0.9)
    sp.emit_mask(crack, hexc(0x8E62D0), blur=0.6, strength=0.55, width=0.35)
    # Lantern on the right hip
    sp.lines(lambda c: (c.move_to(7.6, 2.8), c.curve_to(8.6, 3.8, 9.6, 4.8, 10.6, 5.8)), hexc(0xC9A24E), width=0.45, alpha=1.0, blur=0.05)
    sp.part(lambda c: blob(c, [(9.0, 6.0), (12.2, 6.0), (12.6, 7.0), (12.2, 11.0), (9.0, 11.0), (8.6, 7.0)]),
            hexc(0x2A2B33), "metal", bevel=0.6)
    sp.part(lambda c: blob(c, [(9.6, 7.0), (11.6, 7.0), (11.6, 10.2), (9.6, 10.2)]), hexc(0x9FF3EE), "glass", bevel=0.6,
            shadow=0.0, emissive=hexc(0x2FB8B0) * 0.9)
    sp.part(lambda c: ellipse(c, 10.6, 5.9, 1.9, 0.7), hexc(0xC9A24E), "gold", bevel=0.4)
    sp.emit(10.6, 8.6, 4.5, RIM, 0.5, core=hexc(0xE8FFFE))
    sp.save("char_vessel")


# ================================================================ ENEMIES (catacombs)
def hollowling():
    sp = Sprite(32, 32, origin=(16, 16))
    SKIN = hexc(0x8C8A9E)
    for sx in (-1, 1):  # legs
        sp.part(lambda c, sx=sx: blob(c, [(sx * 2.2, 5), (sx * 4.6, 5.5), (sx * 5.4, 12.5), (sx * 2.6, 12.8)]), SKIN * 0.8, "skin", bevel=1.0)
    torso = lambda c: blob(c, [(-6.5, -4), (6.5, -4), (7.6, 2), (5.5, 7.5), (0, 8.5), (-5.5, 7.5), (-7.6, 2)])
    sp.part(torso, SKIN, "skin", bevel=2.6, height=ridges(sp, -2.5, 6.5, 4, 0.9, curve=0.05) * (np.abs(sp.xs) < 5.5))
    sp.lines(lambda c: (c.move_to(0, -3), c.line_to(0, 7)), hexc(0x3A3448), width=0.5, alpha=0.5)
    for sx in (-1, 1):  # long arms with claws
        arm = lambda c, sx=sx: blob(c, [(sx * 6.0, -3.5), (sx * 8.6, -2.6), (sx * 10.2, 5), (sx * 10.6, 10.5), (sx * 8.8, 10.8), (sx * 8.0, 5), (sx * 6.2, 0)])
        sp.part(arm, SKIN * 0.92, "skin", bevel=1.2)
        for k in range(3):
            sp.part(lambda c, sx=sx, k=k: blob(c, [(sx * (8.6 + k * 0.7), 10.4), (sx * (9.2 + k * 0.7), 10.4), (sx * (9.4 + k * 0.9), 13.2)]),
                    hexc(0xD8D2C2), "bone", bevel=0.25, shadow=0.15)
    head = lambda c: blob(c, [(-4.6, -8.5), (-3.8, -12.6), (0, -14.2), (3.8, -12.6), (4.6, -8.5), (2.6, -5.0), (-2.6, -5.0)])
    sp.part(head, SKIN * 1.08, "skin", bevel=2.2, bump=1.3)
    for sx in (-1, 1):
        sp.part(lambda c, sx=sx: ellipse(c, sx * 1.9, -9.6, 1.4, 1.8), hexc(0x050308), "void", bevel=0.5, shadow=0)
        sp.emit(sx * 1.9, -9.4, 2.4, hexc(0xA477F0), 0.75, core=hexc(0xF0E6FF))
    sp.part(lambda c: blob(c, [(-1.8, -6.6), (1.8, -6.6), (1.2, -5.6), (-1.2, -5.6)]), hexc(0x1A1420), "void", bevel=0.2, shadow=0)
    sp.lines(lambda c: (c.move_to(-3.2, -12.0), c.line_to(-1.8, -11.2), c.line_to(-2.2, -10.4)), hexc(0x2E2A3A), 0.35, 0.7)
    sp.save("char_hollowling")


def caster():
    sp = Sprite(34, 38, origin=(17, 19))
    ROBE = hexc(0x3E2D5E)
    robe = lambda c: blob(c, [(-4.5, -9), (4.5, -9), (8.0, 0), (11, 15), (6, 16.6), (0, 15.6), (-6, 16.8), (-11, 15), (-8, 0)])
    sp.part(robe, ROBE, "cloth", bevel=3.2, height=folds(sp, -11, 11, -6, 17, 5, 0.9))
    hem = lambda c: (c.move_to(-9.5, 13.4), c.curve_to(-3, 15.0, 3, 15.0, 9.5, 13.4))
    sp.emit_mask(hem, hexc(0x9C6CE8), blur=0.5, strength=0.5, width=0.35)
    for x in (-5, -1.5, 2, 5.5):
        sp.emit_mask(lambda c, x=x: (c.move_to(x, 11.5), c.line_to(x + 0.3, 13.3)), hexc(0x9C6CE8), 0.3, 0.45, width=0.3)
    sp.part(lambda c: blob(c, [(-6, -1.5), (6, -1.5), (6.2, 0.4), (-6.2, 0.4)]), hexc(0x6A5236), "leather", bevel=0.4)
    for k, x in enumerate((-3.5, -1, 1.8)):
        sp.part(lambda c, x=x, k=k: ellipse(c, x, 1.8 + k * 0.4, 0.7, 0.9), hexc(0xD8D0BE), "bone", bevel=0.3, shadow=0.2)
    for sx in (-1, 1):  # skeletal hands holding the orb
        sp.part(lambda c, sx=sx: blob(c, [(sx * 6.5, -3), (sx * 8.4, -1), (sx * 6.0, 4.6), (sx * 3.2, 5.4), (sx * 3.4, 3.6)]), ROBE * 0.9, "cloth", bevel=1.2)
        sp.part(lambda c, sx=sx: ellipse(c, sx * 2.6, 5.2, 1.5, 1.0), hexc(0xBEB5A6), "bone", bevel=0.4)
    sp.part(lambda c: ellipse(c, 0, 6.8, 2.4, 2.4), hexc(0x2A1840), "glass", bevel=1.0, shadow=0.3, emissive=hexc(0x6E3FB8) * 0.6)
    sp.emit(0, 6.8, 4.5, hexc(0xA477F0), 0.6, core=hexc(0xF3E8FF))
    hood = lambda c: blob(c, [(-7.0, -7), (-6.6, -13), (-2.5, -18.4), (0, -19.4), (2.5, -18.4), (6.6, -13), (7.0, -7), (0, -5.6)])
    sp.part(hood, ROBE * 1.05, "cloth", bevel=2.8, height=folds(sp, -7, 7, -18, -6, 2.5, 0.5))
    sp.part(lambda c: ellipse(c, 0, -10.8, 4.0, 4.6), hexc(0x030205), "void", bevel=1.2, shadow=0)
    sp.emit(0, -10.8, 5.0, hexc(0xA477F0), 1.0, core=hexc(0xFFFFFF))
    sp.save("char_caster")


def sentinel():
    sp = Sprite(46, 48, origin=(23, 24))
    STEEL = hexc(0x6E7590)
    for sx in (-1, 1):
        sp.part(lambda c, sx=sx: blob(c, [(sx * 3, 9), (sx * 8, 9), (sx * 8.6, 20.6), (sx * 2.4, 21)]), STEEL * 0.8, "metal", bevel=1.4,
                height=ridges(sp, 10, 21, 3, 0.6))
    tabard = lambda c: blob(c, [(-6, 2), (6, 2), (6.6, 19), (0, 20.2), (-6.6, 19)])
    body = lambda c: blob(c, [(-15, -4), (-10, -11), (10, -11), (15, -4), (14, 8), (9, 12), (-9, 12), (-14, 8)])
    sp.part(body, STEEL, "metal", bevel=3.5, height=ridges(sp, -9, 11, 4, 0.7, curve=0.01))
    sp.lines(lambda c: (c.move_to(0, -10), c.line_to(0, 11)), hexc(0x1A1C26), width=0.6, alpha=0.6)
    sp.part(tabard, hexc(0x3A2450), "cloth", bevel=1.5, height=folds(sp, -6, 6, 3, 20, 2.5, 0.6))
    sp.lines(lambda c: (c.move_to(-5.6, 3.2), c.line_to(5.6, 3.2)), hexc(0xC9A24E), width=0.6, alpha=0.9, blur=0.05)
    for sx in (-1, 1):  # pauldrons with gold trim
        sp.part(lambda c, sx=sx: ellipse(c, sx * 14.5, -6, 7.4, 6.2), STEEL * 1.1, "metal", bevel=3.0, bump=1.3)
        sp.lines(lambda c, sx=sx: (c.arc(sx * 14.5, -6, 5.8, math.pi * 1.05, math.pi * 1.95) if sx < 0 else c.arc(sx * 14.5, -6, 5.8, math.pi * 1.05, math.pi * 1.95)),
                 hexc(0xD4AE58), width=0.8, alpha=0.95, blur=0.05)
        sp.part(lambda c, sx=sx: blob(c, [(sx * 16, -1), (sx * 19, 0), (sx * 18.6, 9.5), (sx * 15.4, 10)]), STEEL * 0.85, "metal", bevel=1.4,
                height=ridges(sp, 0, 10, 3, 0.5))
    helm = lambda c: blob(c, [(-7.6, -9.5), (-8.2, -17), (-4, -22.6), (0, -23.4), (4, -22.6), (8.2, -17), (7.6, -9.5), (0, -8.0)])
    sp.part(helm, STEEL * 1.12, "metal", bevel=3.0, bump=1.3)
    sp.lines(lambda c: (c.move_to(0, -23), c.line_to(0, -9)), hexc(0xD4D8E8), width=0.4, alpha=0.5)
    sp.part(lambda c: blob(c, [(-6, -16.4), (6, -16.4), (5.6, -14.2), (-5.6, -14.2)]), hexc(0x050508), "void", bevel=0.3, shadow=0)
    sp.emit_mask(lambda c: blob(c, [(-5, -15.8), (5, -15.8), (4.8, -14.8), (-4.8, -14.8)]), hexc(0xA477F0), blur=0.9, strength=0.9)
    for k in range(4):
        sp.part(lambda c, k=k: ellipse(c, -4.5 + k * 3, -11.8, 0.5, 0.5), hexc(0xC9A24E), "gold", bevel=0.2, shadow=0.1)
    sp.save("char_sentinel")


def watcher():
    sp = Sprite(36, 40, origin=(18, 20))
    VEIL = hexc(0x3A2E52)
    veil = lambda c: blob(c, [(-13.5, -2), (-11, -12), (-5, -16.5), (5, -16.5), (11, -12), (13.5, -2), (12, 12), (8, 9.5), (5, 17), (1.5, 10.5), (-2, 17.5), (-5.5, 10.5), (-9.5, 16), (-12.5, 9)])
    sp.part(veil, VEIL, "cloth", bevel=3.2, height=folds(sp, -13, 13, -10, 18, 4, 1.0, sway=0.8))
    sp.part(lambda c: ellipse(c, 0, -3.5, 9.6, 6.6), hexc(0x0A0710), "void", bevel=1.5, shadow=0.0)
    eye = lambda c: ellipse(c, 0, -3.5, 8.4, 5.4)
    sp.part(eye, hexc(0xEDE6D8), "wet", bevel=2.2, bump=1.6, shadow=0.4)
    for a in (-0.7, -0.2, 0.4, 2.5, 2.9, 3.4, 3.9):
        sp.lines(lambda c, a=a: (c.move_to(math.cos(a) * 8.0, -3.5 + math.sin(a) * 5.0),
                                 c.curve_to(math.cos(a) * 6.5, -3.5 + math.sin(a + 0.2) * 4.2, math.cos(a) * 5.5, -3.5 + math.sin(a) * 3.4,
                                            math.cos(a) * 4.6, -3.5 + math.sin(a) * 2.8)),
                 hexc(0xA0303A), width=0.3, alpha=0.7)
    sp.save("char_watcher")  # the pupil is drawn by the game so it can follow you


def warden():
    sp = Sprite(84, 88, origin=(42, 44))
    CLOAK = hexc(0x34274A)
    cloak = lambda c: blob(c, [(-16, -14), (16, -14), (24, 2), (32, 38), (20, 42), (6, 39), (-8, 42), (-22, 40), (-33, 37), (-24, 2)])
    sp.part(cloak, CLOAK, "cloth", bevel=6, height=folds(sp, -32, 32, -6, 42, 6.5, 1.1, sway=0.5))
    sp.emit_mask(lambda c: (c.move_to(-29, 36), c.curve_to(-10, 40.5, 10, 40.5, 29, 36)), hexc(0x9C6CE8), blur=0.7, strength=0.55, width=0.6)
    # Rib cuirass
    chest = lambda c: blob(c, [(-11, -8), (11, -8), (12.5, 8), (7, 16), (-7, 16), (-12.5, 8)])
    sp.part(chest, hexc(0xCFC6B2), "bone", bevel=2.5, height=ridges(sp, -6, 15, 5, 1.0, curve=0.03) * (np.abs(sp.xs) > 1.2))
    sp.lines(lambda c: (c.move_to(0, -8), c.line_to(0, 15)), hexc(0x4A4236), width=0.9, alpha=0.6)
    # Skeletal arms with gold bracers
    for sx in (-1, 1):
        sp.part(lambda c, sx=sx: blob(c, [(sx * 13, -6), (sx * 17.5, -3), (sx * 19.5, 12), (sx * 17, 22), (sx * 14.5, 21.5), (sx * 15, 10), (sx * 12, 0)]),
                hexc(0xC5BBA6), "bone", bevel=1.6)
        sp.part(lambda c, sx=sx: blob(c, [(sx * 14.4, 12), (sx * 19.6, 12), (sx * 19.2, 16), (sx * 14.6, 16)]), hexc(0xC9A24E), "gold", bevel=0.8)
        for k in range(4):
            sp.part(lambda c, sx=sx, k=k: blob(c, [(sx * (14.8 + k * 1.2), 21.5), (sx * (15.6 + k * 1.2), 21.5), (sx * (15.6 + k * 1.3), 25.5)]),
                    hexc(0xD8CFBC), "bone", bevel=0.3, shadow=0.15)
    # Mantle
    mantle = lambda c: blob(c, [(-24, -2), (-15, -14), (15, -14), (24, -2), (14, 2), (0, 3.5), (-14, 2)])
    sp.part(mantle, hexc(0x4C3B64), "cloth", bevel=3, height=folds(sp, -24, 24, -13, 3, 5, 0.6))
    sp.lines(lambda c: (c.move_to(-23, -2.5), c.curve_to(-12, 2.4, 12, 2.4, 23, -2.5)), hexc(0xC9A24E), width=0.9, alpha=0.9, blur=0.05)
    # Skull
    skull = lambda c: blob(c, [(-8.6, -18), (-9.4, -26), (-5.5, -32.6), (0, -33.6), (5.5, -32.6), (9.4, -26), (8.6, -18), (5.0, -13.4), (-5.0, -13.4)])
    sp.part(skull, hexc(0xE8E0CE), "bone", bevel=3, bump=1.4)
    for sx in (-1, 1):
        sp.part(lambda c, sx=sx: ellipse(c, sx * 3.6, -22.4, 2.7, 3.2, rot=sx * 0.2), hexc(0x050308), "void", bevel=0.8, shadow=0)
        sp.emit(sx * 3.6, -22.2, 3.6, hexc(0xA477F0), 0.75, core=hexc(0xFFFFFF))
    sp.part(lambda c: blob(c, [(-1.2, -18.8), (1.2, -18.8), (0.6, -16.8), (-0.6, -16.8)]), hexc(0x0B0810), "void", bevel=0.3, shadow=0)
    for x in (-3.2, -1.1, 1.1, 3.2):
        sp.part(lambda c, x=x: blob(c, [(x - 0.8, -15.4), (x + 0.8, -15.4), (x + 0.7, -13.0), (x - 0.7, -13.0)]), hexc(0xDCD3BE), "bone", bevel=0.25, shadow=0.2)
    sp.lines(lambda c: (c.move_to(-6.5, -30.5), c.line_to(-4.5, -27.4), c.line_to(-5.3, -25.6)), hexc(0x3A3328), width=0.5, alpha=0.8)
    # Crown
    crown = lambda c: (c.move_to(-10, -29.5), c.line_to(-11.2, -38.6), c.line_to(-6.2, -33.4), c.line_to(-3.2, -41.6), c.line_to(0, -34.6),
                       c.line_to(3.2, -41.6), c.line_to(6.2, -33.4), c.line_to(11.2, -38.6), c.line_to(10, -29.5),
                       c.curve_to(4, -31.2, -4, -31.2, -10, -29.5), c.close_path())
    sp.part(crown, hexc(0xD8AE52), "gold", bevel=1.2, bump=1.3)
    for x, y in ((-3.2, -36), (3.2, -36), (0, -32.4)):
        sp.part(lambda c, x=x, y=y: ellipse(c, x, y, 1.1, 1.1), hexc(0x5A2E90), "glass", bevel=0.5, shadow=0.1, emissive=hexc(0x7A44C8) * 0.6)
        sp.emit(x, y, 3.0, hexc(0xB78BF2), 0.6)
    sp.save("char_warden")


# ================================================================ ENEMIES (drowned ossuary)
def husk():
    sp = Sprite(36, 38, origin=(18, 19))
    FLESH = hexc(0x7F9184)
    for sx in (-1, 1):
        sp.part(lambda c, sx=sx: blob(c, [(sx * 2.6, 7), (sx * 6.6, 7.5), (sx * 6.4, 16.6), (sx * 2.4, 17)]), FLESH * 0.8, "wet", bevel=1.4)
    belly = lambda c: blob(c, [(-8, -6), (8, -6), (11.4, 2), (10, 9.6), (0, 11.8), (-10, 9.6), (-11.4, 2)])
    sp.part(belly, FLESH, "wet", bevel=4.0, bump=1.4)
    # Rags and seaweed
    sp.part(lambda c: blob(c, [(-9, 4), (9, 4), (8, 11), (4, 13.5), (0, 11), (-5, 14), (-9, 10.5)]), hexc(0x3E3A2E), "cloth", bevel=1.5,
            height=folds(sp, -9, 9, 4, 14, 3, 0.6))
    for x in (-6, -1, 4.5, 8):
        sp.part(lambda c, x=x: blob(c, [(x - 0.6, 3), (x + 0.6, 3), (x + 1.4, 9), (x + 0.2, 14.5), (x - 0.8, 9)]), hexc(0x2E4A2C), "wet", bevel=0.4, shadow=0.2)
    for sx in (-1, 1):  # bloated arms
        sp.part(lambda c, sx=sx: blob(c, [(sx * 8, -5), (sx * 12, -3), (sx * 13.6, 6), (sx * 12.6, 11.5), (sx * 9.6, 11), (sx * 9.4, 3)]), FLESH * 0.95, "wet", bevel=2.0)
    for k in range(9):  # barnacles
        x, y = rng.uniform(-9, 9), rng.uniform(-5, 6)
        sp.part(lambda c, x=x, y=y: ellipse(c, x, y, 0.8, 0.7), hexc(0xC8C2B0), "bone", bevel=0.3, shadow=0.15)
    head = lambda c: blob(c, [(-5.2, -8), (-5.4, -13), (-2.6, -16.4), (2.6, -16.4), (5.4, -13), (5.2, -8), (0, -5.6)])
    sp.part(head, FLESH * 1.05, "wet", bevel=2.4, bump=1.5)
    for sx in (-1, 1):
        sp.part(lambda c, sx=sx: ellipse(c, sx * 2.0, -11.4, 1.3, 1.1), hexc(0xC9D8C0), "wet", bevel=0.4, shadow=0)
        sp.emit(sx * 2.0, -11.3, 2.4, hexc(0x5FD8B0), 0.45)
    sp.part(lambda c: blob(c, [(-2.4, -8.6), (2.4, -8.6), (1.6, -6.8), (-1.6, -6.8)]), hexc(0x0E1210), "void", bevel=0.3, shadow=0)
    # Dripping water
    for x in (-10, -3, 6, 11):
        sp.part(lambda c, x=x: ellipse(c, x, rng.uniform(10, 15), 0.45, 0.8), hexc(0x9FD8D0), "glass", bevel=0.3, shadow=0)
    sp.save("char_husk")


def lancer():
    sp = Sprite(34, 40, origin=(17, 20))
    BONE = hexc(0xCFC6B0)
    for sx in (-1, 1):  # bony legs
        sp.part(lambda c, sx=sx: blob(c, [(sx * 1.6, 6), (sx * 3.6, 6), (sx * 4.4, 17.2), (sx * 2.4, 17.6)]), BONE * 0.85, "bone", bevel=0.8)
    sp.part(lambda c: blob(c, [(-6.4, 2), (6.4, 2), (8.6, 12), (4, 13), (0, 11.4), (-4.4, 13.6), (-8.6, 12)]), hexc(0x2C3A3C), "cloth", bevel=1.6,
            height=folds(sp, -8, 8, 3, 14, 3.5, 0.8))
    rib = lambda c: blob(c, [(-5.4, -7), (5.4, -7), (6, 1), (3, 4.4), (-3, 4.4), (-6, 1)])
    sp.part(rib, BONE, "bone", bevel=1.8, height=ridges(sp, -6, 4, 4, 1.1, curve=0.06) * (np.abs(sp.xs) > 0.8))
    sp.lines(lambda c: (c.move_to(0, -7), c.line_to(0, 4)), hexc(0x4A4434), width=0.6, alpha=0.7)
    # Arms: one drawn back holding a bone javelin
    sp.part(lambda c: blob(c, [(-5.6, -6), (-8.4, -5), (-10, 2), (-8.6, 2.4), (-7.0, -2)]), BONE * 0.92, "bone", bevel=0.8)
    sp.part(lambda c: blob(c, [(5.6, -6), (8.4, -5.5), (10.6, -1), (9.4, 0), (7.0, -2.6)]), BONE * 0.92, "bone", bevel=0.8)
    sp.part(lambda c: (c.move_to(-12.5, 8), c.line_to(13.5, -14), c.line_to(14.4, -13.0), c.line_to(-11.6, 9.0), c.close_path()),
            hexc(0xE0D6BE), "bone", bevel=0.4, shadow=0.35)
    sp.part(lambda c: (c.move_to(13.0, -13.6), c.line_to(16.5, -17.4), c.line_to(14.6, -12.0), c.close_path()), hexc(0xEDE5D2), "bone", bevel=0.3)
    # Kelp scarf and skull with a fish-jaw
    sp.part(lambda c: blob(c, [(-5, -8), (5, -8), (4, -5), (0, -4.2), (-4, -5)]), hexc(0x2E4A2C), "wet", bevel=0.8)
    skull = lambda c: blob(c, [(-4, -10), (-4.6, -14.4), (-2.2, -17.6), (2.2, -17.6), (4.6, -14.4), (4, -10), (0, -8.0)])
    sp.part(skull, BONE * 1.05, "bone", bevel=1.8, bump=1.3)
    for sx in (-1, 1):
        sp.part(lambda c, sx=sx: ellipse(c, sx * 1.7, -13.2, 1.2, 1.4), hexc(0x050507), "void", bevel=0.4, shadow=0)
        sp.emit(sx * 1.7, -13.1, 2.6, hexc(0x5FD8B0), 0.75, core=hexc(0xE8FFF8))
    for x in (-1.8, -0.6, 0.6, 1.8):
        sp.part(lambda c, x=x: blob(c, [(x - 0.4, -10.0), (x + 0.4, -10.0), (x, -8.4)]), hexc(0xE8E0CC), "bone", bevel=0.2, shadow=0.1)
    sp.save("char_lancer")


def lamprey():
    sp = Sprite(40, 30, origin=(20, 15))
    BODY = hexc(0x3E4A52)
    # A curling eel body made of overlapping segments (tail -> head), facing right.
    pts = [(-16, 6), (-13, 9), (-9, 9.6), (-5, 8.2), (-1, 6.0), (3, 4.4), (7, 3.6)]
    for k, (x, y) in enumerate(pts):
        r = 2.0 + k * 0.55
        sp.part(lambda c, x=x, y=y, r=r: ellipse(c, x, y, r * 1.25, r), BODY * (0.85 + k * 0.03), "wet", bevel=r * 0.5, shadow=0.25)
    # Dorsal fin ridge
    sp.part(lambda c: (c.move_to(-14, 4.6), c.curve_to(-8, 4.4, -3, 2.0, 4, 0.8), c.line_to(5, 2.6), c.curve_to(-2, 4.4, -8, 6.8, -14, 6.4), c.close_path()),
            hexc(0x5A3E4A), "wet", bevel=0.5, shadow=0.15)
    # Head with a round, toothed mouth
    head = lambda c: ellipse(c, 11.0, 2.6, 6.0, 5.0, rot=-0.2)
    sp.part(head, BODY * 1.1, "wet", bevel=2.2, bump=1.4)
    sp.part(lambda c: ellipse(c, 14.6, 2.0, 3.0, 3.0), hexc(0x6A2A34), "wet", bevel=1.0, shadow=0)
    sp.part(lambda c: ellipse(c, 14.8, 2.0, 1.7, 1.7), hexc(0x120608), "void", bevel=0.5, shadow=0)
    for k in range(10):
        a = k / 10 * 2 * math.pi
        sp.part(lambda c, a=a: blob(c, [(14.8 + math.cos(a) * 2.8, 2.0 + math.sin(a) * 2.8),
                                        (14.8 + math.cos(a + 0.25) * 2.8, 2.0 + math.sin(a + 0.25) * 2.8),
                                        (14.8 + math.cos(a + 0.12) * 1.9, 2.0 + math.sin(a + 0.12) * 1.9)]),
                hexc(0xE6DCC6), "bone", bevel=0.15, shadow=0)
    for k in range(4):  # gill slits
        sp.lines(lambda c, k=k: (c.move_to(8.0 + k * 0.9, 4.2), c.line_to(8.3 + k * 0.9, 6.2)), hexc(0x101418), width=0.3, alpha=0.8)
    sp.part(lambda c: ellipse(c, 10.4, 0.0, 0.9, 0.8), hexc(0xC8F0E0), "glass", bevel=0.2, shadow=0)
    sp.emit(10.4, 0.0, 2.0, hexc(0x5FD8B0), 0.6)
    sp.save("char_lamprey")


def matriarch():
    sp = Sprite(92, 96, origin=(46, 48))
    FLESH = hexc(0x8FA29A)
    # A skirt of dark water and kelp
    skirt = lambda c: blob(c, [(-16, 4), (16, 4), (28, 22), (36, 42), (22, 45), (8, 41), (-6, 45.4), (-22, 42), (-37, 41), (-28, 22)])
    sp.part(skirt, hexc(0x1E3438), "wet", bevel=6, height=folds(sp, -36, 36, 6, 46, 7, 1.2, sway=1.2))
    for k in range(14):
        x = -30 + k * 4.6
        sp.part(lambda c, x=x: blob(c, [(x - 1.0, 18 + abs(x) * 0.1), (x + 1.0, 18 + abs(x) * 0.1), (x + 2.2, 32), (x + 0.4, 44), (x - 1.2, 32)]),
                hexc(0x2E5236), "wet", bevel=0.6, shadow=0.25)
    sp.emit_mask(lambda c: (c.move_to(-34, 40), c.curve_to(-12, 44.8, 12, 44.8, 34, 40)), hexc(0x4FC8B8), blur=0.9, strength=0.45, width=0.7)
    # Torso, pale and drowned
    torso = lambda c: blob(c, [(-10, -14), (10, -14), (13.5, -2), (12, 8), (0, 11), (-12, 8), (-13.5, -2)])
    sp.part(torso, FLESH, "wet", bevel=4, bump=1.3, height=ridges(sp, -10, 6, 3, 0.4, curve=0.02))
    for k in range(16):
        x, y = rng.uniform(-10, 10), rng.uniform(-11, 7)
        sp.part(lambda c, x=x, y=y: ellipse(c, x, y, 0.9, 0.8), hexc(0xD0C8B4), "bone", bevel=0.3, shadow=0.15)
    for sx in (-1, 1):  # long arms trailing water
        sp.part(lambda c, sx=sx: blob(c, [(sx * 11, -12), (sx * 16, -9), (sx * 21, 6), (sx * 24, 18), (sx * 21, 20), (sx * 16.5, 8), (sx * 11.5, -4)]),
                FLESH * 0.95, "wet", bevel=2)
        for k in range(4):
            sp.part(lambda c, sx=sx, k=k: blob(c, [(sx * (21 + k * 1.0), 19), (sx * (22 + k * 1.0), 19), (sx * (22.4 + k * 1.3), 24.5)]),
                    hexc(0x2A2E2A), "wet", bevel=0.3, shadow=0.15)
    # Kelp hair falling over the shoulders
    for k in range(11):
        x = -11 + k * 2.2
        sp.part(lambda c, x=x: blob(c, [(x - 1.4, -26), (x + 1.4, -26), (x + 2.6 * math.copysign(1, x), -6), (x + 1.2 * math.copysign(1, x), 10 - abs(x) * 0.3), (x - 0.6, -6)]),
                hexc(0x22402A) * (0.9 + 0.2 * (k % 2)), "wet", bevel=0.8, shadow=0.3)
    # Face
    face = lambda c: blob(c, [(-7, -22), (-7.6, -29), (-4, -34.6), (4, -34.6), (7.6, -29), (7, -22), (3.4, -16), (-3.4, -16)])
    sp.part(face, FLESH * 1.08, "wet", bevel=3, bump=1.5)
    for sx in (-1, 1):
        sp.part(lambda c, sx=sx: ellipse(c, sx * 3.0, -26.4, 1.9, 1.4, rot=sx * 0.25), hexc(0x050808), "void", bevel=0.6, shadow=0)
        sp.emit(sx * 3.0, -26.3, 3.2, hexc(0x5FD8C8), 0.8, core=hexc(0xF0FFFC))
    sp.part(lambda c: ellipse(c, 0, -19.6, 2.6, 2.0), hexc(0x0A0606), "void", bevel=0.6, shadow=0)  # mouth agape
    # Coral crown
    for k, (x, h) in enumerate(((-7, 6), (-4, 9), (-1, 11), (2, 9.5), (5, 7.5), (7.5, 5))):
        sp.part(lambda c, x=x, h=h: blob(c, [(x - 1.0, -33), (x + 1.0, -33), (x + 1.4, -33 - h * 0.5), (x + 0.4, -33 - h), (x - 0.6, -33 - h * 0.6)]),
                hexc(0xC84E5A) * (0.85 + 0.1 * (k % 2)), "bone", bevel=0.6, shadow=0.2)
    for x in (-4, -1, 2):
        sp.part(lambda c, x=x: ellipse(c, x, -34.4, 0.9, 0.9), hexc(0xEAF6F0), "glass", bevel=0.4, shadow=0, emissive=hexc(0x4FC8B8) * 0.4)
        sp.emit(x, -34.4, 2.4, hexc(0x8FF0E0), 0.5)
    sp.save("char_matriarch")


# ================================================================ WEAPONS (grip at the left, pointing +x)
def wsprite(wpt, hpt):
    return Sprite(wpt, hpt, origin=(0, hpt / 2))


def greatsword():
    sp = wsprite(46, 14)
    sp.part(lambda c: blob(c, [(0.4, -1.5), (8, -1.5), (8, 1.5), (0.4, 1.5)]), hexc(0x3A2A1E), "leather", bevel=0.5,
            height=ridges(sp, -2, 2, 0, 0) + np.sin(sp.xs * 4) * 0.4)
    sp.part(lambda c: ellipse(c, 0.8, 0, 1.9, 1.9), hexc(0xC9A24E), "gold", bevel=0.6)
    sp.part(lambda c: blob(c, [(7.6, -6), (10.6, -5), (10.6, 5), (7.6, 6), (8.6, 0)]), hexc(0xD0A850), "gold", bevel=0.8, bump=1.3)
    blade = lambda c: (c.move_to(10.6, -2.8), c.line_to(40, -2.3), c.line_to(45.4, 0), c.line_to(40, 2.3), c.line_to(10.6, 2.8), c.close_path())
    sp.part(blade, hexc(0xB8BED0), "metal", bevel=0.9, height=np.clip(1 - np.abs(sp.ys) / 2.8, 0, 1) * 1.2)
    sp.lines(lambda c: (c.move_to(12, 0), c.line_to(41, 0)), hexc(0x5A6070), width=0.35, alpha=0.6)
    for x in (16, 22, 28):
        sp.emit_mask(lambda c, x=x: (c.move_to(x, 1.2), c.line_to(x + 2.4, 1.2)), hexc(0x9C6CE8), 0.4, 0.5, width=0.4)
    sp.save("wpn_greatsword", outline=0.35)


def staff():
    sp = wsprite(44, 16)
    sp.part(lambda c: blob(c, [(0.4, -1.1), (33, -1.0), (33, 1.0), (0.4, 1.1)]), hexc(0x5A4232), "wood", bevel=0.6)
    for x in (8, 18):
        sp.part(lambda c, x=x: blob(c, [(x, -1.7), (x + 1.8, -1.7), (x + 1.8, 1.7), (x, 1.7)]), hexc(0xC9A24E), "gold", bevel=0.4)
    for sy in (-1, 1):
        sp.part(lambda c, sy=sy: (c.move_to(31.6, sy * 0.6), c.curve_to(33.5, sy * 6.6, 39.5, sy * 6.8, 41.4, sy * 2.2),
                                  c.line_to(40.4, sy * 2.0), c.curve_to(38.8, sy * 5.4, 34.2, sy * 5.2, 32.8, sy * 0.4), c.close_path()),
                hexc(0x7A5AA8), "metal", bevel=0.4)
    sp.part(lambda c: ellipse(c, 37.4, 0, 3.3, 3.3), hexc(0x9FF3EE), "glass", bevel=1.4, bump=1.5, emissive=hexc(0x2FB8B0) * 0.7)
    sp.emit(37.4, 0, 5, RIM, 0.6, core=hexc(0xFFFFFF))
    sp.save("wpn_staff", outline=0.35)


def scythe():
    sp = wsprite(48, 34)
    sp.part(lambda c: blob(c, [(0.4, -1.1), (42, -1.0), (42, 1.0), (0.4, 1.1)]), hexc(0x4A382A), "wood", bevel=0.6)
    sp.part(lambda c: blob(c, [(18, -1.7), (20.2, -1.7), (20.2, 1.7), (18, 1.7)]), hexc(0xD6CCB6), "bone", bevel=0.4)
    blade = lambda c: (c.move_to(40, -1), c.curve_to(46.4, -6, 44.4, -15.4, 34, -16.4), c.curve_to(26, -16.8, 18, -12, 13.6, -7),
                       c.curve_to(22, -10.2, 30, -11.2, 36, -8), c.curve_to(39, -6, 40, -3, 40, -1), c.close_path())
    sp.part(blade, hexc(0xB8BED0), "metal", bevel=1.0, bump=1.2)
    sp.emit_mask(lambda c: (c.move_to(17, -9.8), c.curve_to(24, -13.2, 32, -14.2, 38.6, -11.4)), hexc(0x9C6CE8), 0.5, 0.45, width=0.45)
    sp.part(lambda c: blob(c, [(38.6, -2.4), (42.4, -2.4), (42.4, 2.0), (38.6, 2.0)]), hexc(0xC9A24E), "gold", bevel=0.4)
    sp.save("wpn_scythe", outline=0.35)


def daggers():
    sp = wsprite(28, 16)
    for sy, ox in ((-3.5, 0), (3.5, -2)):
        sp.part(lambda c, sy=sy, ox=ox: blob(c, [(ox + 1, sy - 0.9), (ox + 6, sy - 0.9), (ox + 6, sy + 0.9), (ox + 1, sy + 0.9)]), hexc(0x1E1A26), "leather", bevel=0.3)
        sp.part(lambda c, sy=sy, ox=ox: blob(c, [(ox + 6, sy - 2.3), (ox + 7.6, sy - 1.6), (ox + 7.6, sy + 1.6), (ox + 6, sy + 2.3)]), hexc(0x8E62C8), "metal", bevel=0.3)
        sp.part(lambda c, sy=sy, ox=ox: (c.move_to(ox + 7.6, sy - 1.4), c.curve_to(ox + 15, sy - 2.0, ox + 22, sy - 1.2, ox + 26.4, sy),
                                         c.curve_to(ox + 22, sy + 1.2, ox + 15, sy + 1.4, ox + 7.6, sy + 1.4), c.close_path()),
                hexc(0xBCC2D4), "metal", bevel=0.5, height=np.clip(1 - np.abs(sp.ys - sy) / 1.4, 0, 1))
    sp.save("wpn_daggers", outline=0.3)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for fn in (vessel, hollowling, caster, sentinel, watcher, warden, husk, lancer, lamprey, matriarch,
               greatsword, staff, scythe, daggers):
        fn()
