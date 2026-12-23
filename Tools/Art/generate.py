"""Procedural art for Darkened Path. Run: python3 generate.py <outdir>"""
import math, sys, os
import numpy as np
import cairocffi as cairo

OUT = sys.argv[1]
rng = np.random.default_rng(1337)

def hexc(h, a=1.0):
    return ((h >> 16 & 255) / 255, (h >> 8 & 255) / 255, (h & 255) / 255, a)

def surface(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    return s, cairo.Context(s)

def from_rgba(arr):
    """float RGBA (h,w,4) in 0..1, straight alpha -> cairo surface."""
    h, w, _ = arr.shape
    a = np.clip(arr[..., 3:4], 0, 1)
    rgb = np.clip(arr[..., :3], 0, 1) * a
    bgra = np.concatenate([rgb[..., 2:3], rgb[..., 1:2], rgb[..., 0:1], a], axis=2)
    data = (bgra * 255 + 0.5).astype(np.uint8)
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    stride = s.get_stride()
    buf = np.ndarray(shape=(h, stride), dtype=np.uint8, buffer=s.get_data())
    buf[:, :w * 4] = data.reshape(h, w * 4)
    s.mark_dirty()
    return s

def save(s, name):
    s.write_to_png(os.path.join(OUT, name)); print(name, s.get_width(), s.get_height())

def periodic_noise(h, w, scale, seed):
    """Tileable smooth noise via FFT low-pass of white noise."""
    r = np.random.default_rng(seed)
    n = r.standard_normal((h, w))
    fy = np.fft.fftfreq(h)[:, None]; fx = np.fft.fftfreq(w)[None, :]
    k = np.exp(-(fx ** 2 + fy ** 2) * (scale ** 2))
    out = np.real(np.fft.ifft2(np.fft.fft2(n) * k))
    out -= out.min(); out /= out.max() or 1
    return out

# ---------------------------------------------------------------- FX
def glow(size=256):
    y, x = np.mgrid[0:size, 0:size] / (size - 1) * 2 - 1
    r = np.sqrt(x * x + y * y)
    a = np.exp(-(r ** 2) * 4.5) * np.clip(1 - r, 0, 1) ** 0.5
    arr = np.ones((size, size, 4)); arr[..., 3] = a
    save(from_rgba(arr), 'fx_glow.png')

def spark(size=48):
    y, x = np.mgrid[0:size, 0:size] / (size - 1) * 2 - 1
    r = np.sqrt(x * x + y * y)
    a = np.clip(np.exp(-(r ** 2) * 9) * 1.2, 0, 1) * (r < 1)
    arr = np.ones((size, size, 4)); arr[..., 3] = a
    save(from_rgba(arr), 'fx_spark.png')

def ring(size=256):
    y, x = np.mgrid[0:size, 0:size] / (size - 1) * 2 - 1
    r = np.sqrt(x * x + y * y)
    a = np.exp(-((r - 0.86) ** 2) / 0.004) + 0.25 * np.exp(-((r - 0.86) ** 2) / 0.03)
    a *= (r < 1)
    arr = np.ones((size, size, 4)); arr[..., 3] = np.clip(a, 0, 1)
    save(from_rgba(arr), 'fx_ring.png')

def vignette(w=512, h=1024):
    y, x = np.mgrid[0:h, 0:w]
    nx = (x / (w - 1)) * 2 - 1; ny = (y / (h - 1)) * 2 - 1
    r = np.sqrt((nx * 1.0) ** 2 + (ny * 0.92) ** 2)
    a = np.clip((r - 0.55) / 0.75, 0, 1) ** 1.6 * 0.85
    arr = np.zeros((h, w, 4)); arr[..., 0:3] = hexc(0x07070C)[:3]; arr[..., 3] = a
    save(from_rgba(arr), 'fx_vignette.png')

def fog(size=512):
    n1 = periodic_noise(size, size, 60, 1); n2 = periodic_noise(size, size, 18, 2)
    n = n1 * 0.75 + n2 * 0.25
    a = np.clip((n - 0.38) / 0.5, 0, 1) ** 1.8 * 0.55
    arr = np.ones((size, size, 4)); arr[..., 3] = a
    save(from_rgba(arr), 'fx_fog.png')

# ---------------------------------------------------------------- Arena
S = 2  # floor/frame pixels per world unit
AW, AH = 360, 600

def floor():
    w, h = AW * S, AH * S
    s, c = surface(w, h)
    c.set_source_rgba(*hexc(0x1A1B25)); c.paint()  # grout
    y = 0.0
    row = 0
    stones = []
    while y < AH:
        rh = rng.uniform(38, 52)
        x = -rng.uniform(0, 30) if row % 2 else 0
        while x < AW:
            sw = rng.uniform(42, 74)
            stones.append((x, y, sw, rh))
            x += sw
        y += rh; row += 1
    for (x, y, sw, rh) in stones:
        g = 2.2
        x0, y0, x1, y1 = (x + g) * S, (y + g) * S, (x + sw - g) * S, (y + rh - g) * S
        r = 5 * S
        tone = rng.uniform(-0.035, 0.035)
        base = np.array(hexc(0x2C2E3D)[:3]) + tone + np.array([0.0, 0.0, rng.uniform(0, 0.015)])
        c.new_path()
        c.move_to(x0 + r, y0); c.line_to(x1 - r, y0); c.arc(x1 - r, y0 + r, r, -math.pi / 2, 0)
        c.line_to(x1, y1 - r); c.arc(x1 - r, y1 - r, r, 0, math.pi / 2)
        c.line_to(x0 + r, y1); c.arc(x0 + r, y1 - r, r, math.pi / 2, math.pi)
        c.line_to(x0, y0 + r); c.arc(x0 + r, y0 + r, r, math.pi, 1.5 * math.pi); c.close_path()
        # In screen coords y grows down; top edge lighter (light from above)
        lg = cairo.LinearGradient(0, y0, 0, y1)
        lg.add_color_stop_rgb(0, *(base + 0.035)); lg.add_color_stop_rgb(1, *(base - 0.03))
        c.set_source(lg); c.fill_preserve()
        c.set_source_rgba(1, 1, 1, 0.045); c.set_line_width(1.2 * S); c.stroke()
        # cracks
        if rng.random() < 0.28:
            c.set_source_rgba(0.05, 0.05, 0.08, 0.55); c.set_line_width(0.7 * S)
            px, py = rng.uniform(x0, x1), rng.uniform(y0, y1)
            c.move_to(px, py)
            for _ in range(rng.integers(3, 6)):
                px += rng.uniform(-10, 10) * S; py += rng.uniform(-8, 8) * S
                px = min(max(px, x0), x1); py = min(max(py, y0), y1)
                c.line_to(px, py)
            c.stroke()
    # Curse veins: faint violet, a few.
    for _ in range(5):
        c.set_source_rgba(*hexc(0x7651A8, 0.22)); c.set_line_width(1.4 * S)
        px, py = rng.uniform(0, w), rng.uniform(0, h)
        c.move_to(px, py)
        for _ in range(8):
            px += rng.uniform(-18, 18) * S; py += rng.uniform(-18, 18) * S
            c.line_to(px, py)
        c.stroke()
    s.flush()
    # Grain + worn, lit centre, darker edges.
    buf = np.ndarray(shape=(h, s.get_stride() // 4, 4), dtype=np.uint8, buffer=s.get_data())[:, :w, :].astype(np.float32)
    grain = rng.normal(0, 6, (h, w))[..., None]
    yy, xx = np.mgrid[0:h, 0:w]
    nx = xx / w * 2 - 1; ny = yy / h * 2 - 1
    light = 1.08 - 0.28 * np.clip(np.sqrt(nx ** 2 + (ny * 0.75) ** 2), 0, 1.4)
    blotch = periodic_noise(h, w, 90, 5)[..., None] * 0.18 + 0.91
    buf[..., :3] = np.clip(buf[..., :3] * light[..., None] * blotch + grain, 0, 255)
    out = np.ndarray(shape=(h, s.get_stride() // 4, 4), dtype=np.uint8, buffer=s.get_data())
    out[:, :w, :] = buf.astype(np.uint8)
    s.mark_dirty()
    save(s, 'arena_floor.png')

WALL = 28
def frame():
    W, H = (AW + 2 * WALL) * S, (AH + 2 * WALL) * S
    s, c = surface(W, H)
    wpx = WALL * S
    # Wall blocks
    def blocks(x0, y0, x1, y1, horizontal):
        length = (x1 - x0) if horizontal else (y1 - y0)
        pos = 0
        while pos < length:
            bl = rng.uniform(34, 56) * S
            tone = rng.uniform(-0.03, 0.03)
            col = np.array(hexc(0x1E1F2A)[:3]) + tone
            c.set_source_rgb(*col)
            if horizontal:
                c.rectangle(x0 + pos + 1.5 * S, y0 + 1.5 * S, min(bl, length - pos) - 3 * S, (y1 - y0) - 3 * S)
            else:
                c.rectangle(x0 + 1.5 * S, y0 + pos + 1.5 * S, (x1 - x0) - 3 * S, min(bl, length - pos) - 3 * S)
            c.fill_preserve(); c.set_source_rgba(1, 1, 1, 0.05); c.set_line_width(1 * S); c.stroke()
            pos += bl
    c.set_source_rgb(*hexc(0x0D0E14)[:3]); c.rectangle(0, 0, W, wpx); c.rectangle(0, H - wpx, W, wpx)
    c.rectangle(0, 0, wpx, H); c.rectangle(W - wpx, 0, wpx, H); c.fill()
    blocks(0, 0, W, wpx, True); blocks(0, H - wpx, W, H, True)
    blocks(0, wpx, wpx, H - wpx, False); blocks(W - wpx, wpx, W, H - wpx, False)
    # Inner lip
    c.set_source_rgba(*hexc(0x4A4E66, 0.9)); c.set_line_width(2 * S)
    c.rectangle(wpx, wpx, W - 2 * wpx, H - 2 * wpx); c.stroke()
    # Shadow cast onto the floor edge
    for i in range(14):
        a = 0.32 * (1 - i / 14) ** 2
        c.set_source_rgba(0, 0, 0, a); c.set_line_width(2 * S)
        c.rectangle(wpx + (i + 1) * 2 * S, wpx + (i + 1) * 2 * S, W - 2 * wpx - 2 * (i + 1) * 2 * S, H - 2 * wpx - 2 * (i + 1) * 2 * S)
        c.stroke()
    # Pillars: corners and mid-sides
    def pillar(cx, cy):
        r = 17 * S
        g = cairo.RadialGradient(cx - 5 * S, cy - 5 * S, 2 * S, cx, cy, r)
        g.add_color_stop_rgb(0, *hexc(0x4A4E66)[:3]); g.add_color_stop_rgb(1, *hexc(0x1A1B25)[:3])
        c.set_source(g); c.arc(cx, cy, r, 0, 2 * math.pi); c.fill()
        c.set_source_rgba(*hexc(0xE7A94B, 0.35)); c.set_line_width(1.2 * S); c.arc(cx, cy, r - 2 * S, 0, 2 * math.pi); c.stroke()
        c.set_source_rgba(0, 0, 0, 0.5); c.arc(cx, cy, 6 * S, 0, 2 * math.pi); c.fill()
    for (cx, cy) in [(wpx, wpx), (W - wpx, wpx), (wpx, H - wpx), (W - wpx, H - wpx), (wpx, H / 2), (W - wpx, H / 2)]:
        pillar(cx, cy)
    # Sealed door (top centre): the way down
    dw = 70 * S
    c.set_source_rgb(*hexc(0x120F0A)[:3]); c.rectangle(W / 2 - dw / 2, 2 * S, dw, wpx - 4 * S); c.fill()
    c.set_source_rgba(*hexc(0xE7A94B, 0.8)); c.set_line_width(1.5 * S)
    c.rectangle(W / 2 - dw / 2, 2 * S, dw, wpx - 4 * S); c.stroke()
    c.move_to(W / 2, 4 * S); c.line_to(W / 2, wpx - 4 * S); c.stroke()
    for side in (-1, 1):
        c.arc(W / 2 + side * 8 * S, wpx / 2, 2 * S, 0, 2 * math.pi); c.fill()
    save(s, 'arena_frame.png')

# ---------------------------------------------------------------- UI
def ui_panel(pt=40, scale=3):
    px = pt * scale
    s, c = surface(px, px)
    m = 2 * scale
    # fill
    c.set_source_rgba(0.075, 0.078, 0.11, 0.94)
    c.rectangle(m, m, px - 2 * m, px - 2 * m); c.fill()
    # double border (white -> tinted in code)
    c.set_source_rgba(1, 1, 1, 0.9); c.set_line_width(1.2 * scale)
    c.rectangle(m, m, px - 2 * m, px - 2 * m); c.stroke()
    c.set_source_rgba(1, 1, 1, 0.3); c.set_line_width(0.8 * scale)
    i = 5 * scale
    c.rectangle(i, i, px - 2 * i, px - 2 * i); c.stroke()
    # corner ornaments
    for (cx, cy, sx, sy) in [(m, m, 1, 1), (px - m, m, -1, 1), (m, px - m, 1, -1), (px - m, px - m, -1, -1)]:
        c.set_source_rgba(1, 1, 1, 0.95)
        d = 4.5 * scale
        c.move_to(cx, cy - d * sy * 0); c.save(); c.translate(cx, cy)
        c.move_to(0, -d); c.line_to(d, 0); c.line_to(0, d); c.line_to(-d, 0); c.close_path(); c.fill()
        c.restore()
        c.set_line_width(1.0 * scale)
        c.move_to(cx + sx * 7 * scale, cy + sy * 11 * scale); c.line_to(cx + sx * 7 * scale, cy + sy * 7 * scale)
        c.line_to(cx + sx * 11 * scale, cy + sy * 7 * scale); c.stroke()
    save(s, 'ui_panel@3x.png')

def ui_button(pt=36, scale=3):
    px = pt * scale
    s, c = surface(px, px)
    m = 1.5 * scale; cut = 6 * scale
    def shape(inset):
        c.new_path()
        c.move_to(m + cut + inset, m + inset); c.line_to(px - m - cut - inset, m + inset)
        c.line_to(px - m - inset, m + cut + inset); c.line_to(px - m - inset, px - m - cut - inset)
        c.line_to(px - m - cut - inset, px - m - inset); c.line_to(m + cut + inset, px - m - inset)
        c.line_to(m + inset, px - m - cut - inset); c.line_to(m + inset, m + cut + inset); c.close_path()
    shape(0)
    g = cairo.LinearGradient(0, 0, 0, px)
    g.add_color_stop_rgba(0, 0.11, 0.115, 0.16, 0.95); g.add_color_stop_rgba(1, 0.06, 0.062, 0.09, 0.95)
    c.set_source(g); c.fill_preserve()
    c.set_source_rgba(1, 1, 1, 0.95); c.set_line_width(1.3 * scale); c.stroke()
    shape(3.5 * scale); c.set_source_rgba(1, 1, 1, 0.18); c.set_line_width(0.8 * scale); c.stroke()
    save(s, 'ui_button@3x.png')

def ui_divider(wpt=160, hpt=14, scale=3):
    w, h = wpt * scale, hpt * scale
    s, c = surface(w, h)
    cy = h / 2
    g = cairo.LinearGradient(0, 0, w, 0)
    g.add_color_stop_rgba(0, 1, 1, 1, 0); g.add_color_stop_rgba(0.38, 1, 1, 1, 0.9)
    g.add_color_stop_rgba(0.62, 1, 1, 1, 0.9); g.add_color_stop_rgba(1, 1, 1, 1, 0)
    c.set_source(g); c.set_line_width(1 * scale)
    c.move_to(0, cy); c.line_to(w / 2 - 9 * scale, cy); c.move_to(w / 2 + 9 * scale, cy); c.line_to(w, cy); c.stroke()
    c.set_source_rgba(1, 1, 1, 1)
    d = 5 * scale
    c.move_to(w / 2, cy - d); c.line_to(w / 2 + d, cy); c.line_to(w / 2, cy + d); c.line_to(w / 2 - d, cy); c.close_path(); c.fill()
    c.set_source_rgba(0, 0, 0, 1)
    d2 = 2 * scale
    c.move_to(w / 2, cy - d2); c.line_to(w / 2 + d2, cy); c.line_to(w / 2, cy + d2); c.line_to(w / 2 - d2, cy); c.close_path(); c.fill()
    c.set_source_rgba(1, 1, 1, 0.9)
    for side in (-1, 1):
        c.arc(w / 2 + side * 13 * scale, cy, 1.3 * scale, 0, 2 * math.pi); c.fill()
    save(s, 'ui_divider@3x.png')

def ui_dial(pt=84, scale=3):
    px = pt * scale
    s, c = surface(px, px)
    cx = cy = px / 2
    R = px / 2 - 2 * scale
    c.set_source_rgba(1, 1, 1, 0.85); c.set_line_width(1.5 * scale)
    c.arc(cx, cy, R, 0, 2 * math.pi); c.stroke()
    c.set_source_rgba(1, 1, 1, 0.35); c.set_line_width(0.8 * scale)
    c.arc(cx, cy, R - 5 * scale, 0, 2 * math.pi); c.stroke()
    for k in range(36):
        a = k / 36 * 2 * math.pi
        long = k % 3 == 0
        r0 = R - (4.5 if long else 2.5) * scale
        c.set_line_width((1.4 if long else 0.8) * scale)
        c.set_source_rgba(1, 1, 1, 0.9 if long else 0.5)
        c.move_to(cx + math.cos(a) * r0, cy + math.sin(a) * r0); c.line_to(cx + math.cos(a) * R, cy + math.sin(a) * R); c.stroke()
    for k in range(4):
        a = k / 4 * 2 * math.pi + math.pi / 4
        x, y = cx + math.cos(a) * R, cy + math.sin(a) * R
        d = 3.5 * scale
        c.set_source_rgba(1, 1, 1, 1)
        c.move_to(x, y - d); c.line_to(x + d, y); c.line_to(x, y + d); c.line_to(x - d, y); c.close_path(); c.fill()
    save(s, 'ui_dial@3x.png')

def medallion(pt=60, scale=3):
    px = pt * scale
    s, c = surface(px, px)
    cx = cy = px / 2
    R = px / 2 - 3 * scale
    g = cairo.RadialGradient(cx, cy - 6 * scale, 2 * scale, cx, cy, R)
    g.add_color_stop_rgba(0, 0.14, 0.145, 0.19, 0.98); g.add_color_stop_rgba(1, 0.06, 0.062, 0.085, 0.98)
    c.set_source(g); c.arc(cx, cy, R, 0, 2 * math.pi); c.fill()
    c.set_source_rgba(1, 1, 1, 0.95); c.set_line_width(1.8 * scale); c.arc(cx, cy, R, 0, 2 * math.pi); c.stroke()
    c.set_source_rgba(1, 1, 1, 0.3); c.set_line_width(0.8 * scale); c.arc(cx, cy, R - 4 * scale, 0, 2 * math.pi); c.stroke()
    for k in range(8):
        a = k / 8 * 2 * math.pi
        c.set_source_rgba(1, 1, 1, 0.9)
        c.arc(cx + math.cos(a) * R, cy + math.sin(a) * R, 1.6 * scale, 0, 2 * math.pi); c.fill()
    save(s, 'ui_medallion@3x.png')

# ---------------------------------------------------------------- Backdrop
def backdrop(w=780, h=1690):
    s, c = surface(w, h)
    g = cairo.LinearGradient(0, 0, 0, h)
    g.add_color_stop_rgb(0, *hexc(0x0B0B12)[:3]); g.add_color_stop_rgb(0.55, *hexc(0x15151F)[:3]); g.add_color_stop_rgb(1, *hexc(0x0A0A10)[:3])
    c.set_source(g); c.paint()
    vx, vy = w / 2, h * 0.46
    # Receding arches (catacomb nave)
    for i in range(9, 0, -1):
        t = i / 9
        aw = w * (0.18 + 0.95 * t); ah = h * (0.16 + 0.62 * t)
        x0 = vx - aw / 2; base = vy + ah * 0.42
        shade = 0.05 + 0.07 * (1 - t)
        c.new_path()
        c.move_to(x0, base); c.line_to(x0, base - ah * 0.55)
        c.curve_to(x0, base - ah * 0.95, vx - aw * 0.15, base - ah * 1.05, vx, base - ah * 1.08)
        c.curve_to(vx + aw * 0.15, base - ah * 1.05, x0 + aw, base - ah * 0.95, x0 + aw, base - ah * 0.55)
        c.line_to(x0 + aw, base)
        c.set_source_rgba(0.6, 0.62, 0.8, 0.05 + 0.05 * (1 - t)); c.set_line_width(2 + 10 * t); c.stroke_preserve()
        c.set_source_rgba(shade * 0.8, shade * 0.8, shade * 1.1, 0.35); c.fill()
        # pillars
        pw = 6 + 28 * t
        for px_ in (x0, x0 + aw):
            pg = cairo.LinearGradient(px_ - pw / 2, 0, px_ + pw / 2, 0)
            pg.add_color_stop_rgba(0, 0.03, 0.03, 0.045, 0.9)
            pg.add_color_stop_rgba(0.5, 0.09, 0.095, 0.13, 0.9)
            pg.add_color_stop_rgba(1, 0.02, 0.02, 0.03, 0.9)
            c.rectangle(px_ - pw / 2, base - ah * 0.55, pw, ah * 0.55)
            c.set_source(pg); c.fill()
    # Floor perspective lines
    c.set_source_rgba(0.5, 0.52, 0.7, 0.06); c.set_line_width(1.5)
    for k in range(-8, 9):
        c.move_to(vx + k * 8, vy + 60); c.line_to(vx + k * 160, h); c.stroke()
    for k in range(10):
        y = vy + 60 + (h - vy - 60) * (k / 10) ** 1.8
        c.move_to(0, y); c.line_to(w, y); c.stroke()
    s.flush()
    # Light shaft and haze (numpy)
    hh, ww = h, w
    buf = np.ndarray(shape=(hh, s.get_stride() // 4, 4), dtype=np.uint8, buffer=s.get_data())[:, :ww, :].astype(np.float32)
    yy, xx = np.mgrid[0:hh, 0:ww]
    shaft = np.exp(-((xx - vx - (yy - 0) * 0.08) / (60 + yy * 0.18)) ** 2) * np.clip(1 - yy / (h * 0.9), 0, 1) * 0.10
    haze = np.exp(-(((xx - vx) / (w * 0.32)) ** 2 + ((yy - vy) / (h * 0.16)) ** 2)) * 0.55
    teal = np.array([0x42, 0xD6, 0xCF], dtype=np.float32)[::-1]  # BGR order
    violet = np.array([0x76, 0x51, 0xA8], dtype=np.float32)[::-1]
    buf[..., :3] += shaft[..., None] * 255 * 0.6 + haze[..., None] * teal * 0.35 + haze[..., None] * violet * 0.15
    buf[..., :3] += rng.normal(0, 3, (hh, ww))[..., None]
    out = np.ndarray(shape=(hh, s.get_stride() // 4, 4), dtype=np.uint8, buffer=s.get_data())
    out[:, :ww, :3] = np.clip(buf[..., :3], 0, 255).astype(np.uint8)
    s.mark_dirty()
    save(s, 'bg_catacomb.png')

for f in (glow, spark, ring, vignette, fog, floor, frame, ui_panel, ui_button, ui_divider, ui_dial, medallion, backdrop):
    f()
