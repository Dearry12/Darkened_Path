"""Arena floor for Region II, The Drowned Ossuary. Run: python3 ossuary.py <outdir>

Wet flagstones with algae in the grout, standing water that mirrors a cold
light, scattered bones and a drain grate. Same size as arena_floor.png.
"""
import math
import os
import sys

import cairocffi as cairo
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
rng = np.random.default_rng(4242)
S = 2
AW, AH = 360, 600
W, H = AW * S, AH * S


def periodic_noise(h, w, scale, seed):
    r = np.random.default_rng(seed)
    n = r.standard_normal((h, w))
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    k = np.exp(-(fx ** 2 + fy ** 2) * (scale ** 2))
    out = np.real(np.fft.ifft2(np.fft.fft2(n) * k))
    out -= out.min()
    return out / (out.max() or 1)


def to_array(surface):
    surface.flush()
    buf = np.ndarray(shape=(H, surface.get_stride() // 4, 4), dtype=np.uint8, buffer=surface.get_data())[:, :W, :]
    bgra = buf.astype(np.float32) / 255
    return bgra[..., [2, 1, 0]], bgra[..., 3]


# Stones: drawn as a height/colour map with cairo.
surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
c = cairo.Context(surf)
c.set_source_rgb(0.05, 0.075, 0.075)
c.paint()
y = 0.0
row = 0
while y < AH:
    rh = rng.uniform(40, 56)
    x = -rng.uniform(0, 34) if row % 2 else 0
    while x < AW:
        sw = rng.uniform(46, 80)
        g = 2.6
        x0, y0, x1, y1 = (x + g) * S, (y + g) * S, (x + sw - g) * S, (y + rh - g) * S
        r = 6 * S
        tone = rng.uniform(-0.03, 0.03)
        base = np.array([0.13, 0.17, 0.18]) + tone
        c.new_path()
        c.move_to(x0 + r, y0)
        c.line_to(x1 - r, y0)
        c.arc(x1 - r, y0 + r, r, -math.pi / 2, 0)
        c.line_to(x1, y1 - r)
        c.arc(x1 - r, y1 - r, r, 0, math.pi / 2)
        c.line_to(x0 + r, y1)
        c.arc(x0 + r, y1 - r, r, math.pi / 2, math.pi)
        c.line_to(x0, y0 + r)
        c.arc(x0 + r, y0 + r, r, math.pi, 1.5 * math.pi)
        c.close_path()
        lg = cairo.LinearGradient(0, y0, 0, y1)
        lg.add_color_stop_rgb(0, *(base + 0.04))
        lg.add_color_stop_rgb(1, *(base - 0.035))
        c.set_source(lg)
        c.fill_preserve()
        c.set_source_rgba(0.7, 0.95, 0.9, 0.05)
        c.set_line_width(1.2 * S)
        c.stroke()
        if rng.random() < 0.3:
            c.set_source_rgba(0.02, 0.04, 0.04, 0.6)
            c.set_line_width(0.7 * S)
            px, py = rng.uniform(x0, x1), rng.uniform(y0, y1)
            c.move_to(px, py)
            for _ in range(rng.integers(3, 6)):
                px = min(max(px + rng.uniform(-10, 10) * S, x0), x1)
                py = min(max(py + rng.uniform(-8, 8) * S, y0), y1)
                c.line_to(px, py)
            c.stroke()
        x += sw
    y += rh
    row += 1

rgb, _ = to_array(surf)

# Algae creeping out of the grout.
grout = (rgb.mean(axis=2) < 0.09).astype(np.float32)
algae = gaussian_filter(grout, 3) * periodic_noise(H, W, 40, 7)
rgb = rgb * (1 - algae[..., None] * 0.6) + np.array([0.12, 0.26, 0.14]) * algae[..., None] * 0.6

# Standing water: smooth dark pools with a cold reflected sheen.
pools = periodic_noise(H, W, 150, 11)
yy, xx = np.mgrid[0:H, 0:W]
edge = np.clip(1 - np.maximum(np.abs(xx / W * 2 - 1), np.abs(yy / H * 2 - 1)) * 1.0, 0, 1)
water = np.clip((pools - 0.58) / 0.08, 0, 1) * (0.6 + 0.4 * edge)
sheen = periodic_noise(H, W, 8, 12)
reflection = np.array([0.08, 0.2, 0.22]) + np.array([0.2, 0.45, 0.45]) * (sheen[..., None] ** 6)
rgb = rgb * (1 - water[..., None] * 0.75) + reflection * water[..., None] * 0.75
rim = np.clip(gaussian_filter(water, 2) - gaussian_filter(water, 5), 0, 1)
rgb += np.array([0.25, 0.55, 0.55]) * rim[..., None] * 0.3

# Scattered bones and a drain grate (painted on top).
img = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGB").convert("RGBA")
surf2 = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
c2 = cairo.Context(surf2)
for _ in range(16):
    bx, by = rng.uniform(30, W - 30), rng.uniform(30, H - 30)
    ang = rng.uniform(0, math.pi)
    length = rng.uniform(10, 24) * S
    c2.save()
    c2.translate(bx, by)
    c2.rotate(ang)
    c2.set_source_rgba(0.72, 0.7, 0.62, 0.55)
    c2.set_line_width(2.2 * S)
    c2.set_line_cap(cairo.LINE_CAP_ROUND)
    c2.move_to(-length / 2, 0)
    c2.line_to(length / 2, 0)
    c2.stroke()
    for ex in (-length / 2, length / 2):
        c2.arc(ex, -1.2 * S, 1.6 * S, 0, 2 * math.pi)
        c2.arc(ex, 1.2 * S, 1.6 * S, 0, 2 * math.pi)
        c2.fill()
    c2.restore()
gx, gy = W * 0.5, H * 0.62
c2.set_source_rgba(0.02, 0.03, 0.03, 0.85)
c2.arc(gx, gy, 26 * S, 0, 2 * math.pi)
c2.fill()
c2.set_source_rgba(0.35, 0.4, 0.4, 0.8)
c2.set_line_width(2.4 * S)
c2.arc(gx, gy, 26 * S, 0, 2 * math.pi)
c2.stroke()
for k in range(-3, 4):
    c2.move_to(gx + k * 7 * S, gy - math.sqrt(max(0, (26 * S) ** 2 - (k * 7 * S) ** 2)))
    c2.line_to(gx + k * 7 * S, gy + math.sqrt(max(0, (26 * S) ** 2 - (k * 7 * S) ** 2)))
    c2.stroke()
surf2.flush()
over = np.ndarray(shape=(H, surf2.get_stride() // 4, 4), dtype=np.uint8, buffer=surf2.get_data())[:, :W, :][..., [2, 1, 0, 3]].copy()
overlay = Image.fromarray(over, "RGBA")
img = Image.alpha_composite(img, overlay)

# Grain, vignette-ish light falloff.
arr = np.asarray(img).astype(np.float32)
nx = xx / W * 2 - 1
ny = yy / H * 2 - 1
light = 1.1 - 0.3 * np.clip(np.sqrt(nx ** 2 + (ny * 0.75) ** 2), 0, 1.4)
arr[..., :3] = np.clip(arr[..., :3] * light[..., None] + rng.normal(0, 5, (H, W))[..., None], 0, 255)
Image.fromarray(arr.astype(np.uint8), "RGBA").save(os.path.join(OUT, "arena_floor_ossuary.png"))
print("arena_floor_ossuary.png", W, H)
