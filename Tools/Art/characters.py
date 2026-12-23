"""Shaded character and weapon sprites for Darkened Path (cairo). Run: python3 characters.py <outdir>"""
import math, sys, os
import cairocffi as cairo

OUT = sys.argv[1]
S = 4  # pixels per point (sprites are drawn @4x and shown with an explicit size)

def hexc(h, a=1.0): return ((h >> 16 & 255) / 255, (h >> 8 & 255) / 255, (h & 255) / 255, a)
OUTLINE = hexc(0x07070C, 0.95)

def canvas(wpt, hpt):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, int(wpt * S), int(hpt * S))
    c = cairo.Context(s); c.scale(S, S); c.translate(wpt / 2, hpt / 2)
    c.set_line_join(cairo.LINE_JOIN_ROUND); c.set_line_cap(cairo.LINE_CAP_ROUND)
    return s, c

def save(s, name):
    s.write_to_png(os.path.join(OUT, name + '.png')); print(name, s.get_width(), s.get_height())

def vgrad(y0, y1, top, bottom):
    g = cairo.LinearGradient(0, y0, 0, y1)
    g.add_color_stop_rgba(0, *top); g.add_color_stop_rgba(1, *bottom); return g

def rgrad(cx, cy, r, inner, outer):
    g = cairo.RadialGradient(cx - r * 0.35, cy - r * 0.4, r * 0.1, cx, cy, r)
    g.add_color_stop_rgba(0, *inner); g.add_color_stop_rgba(1, *outer); return g

def fill_outline(c, source, width=1.4):
    c.set_source(source) if isinstance(source, cairo.Pattern) else c.set_source_rgba(*source)
    c.fill_preserve(); c.set_source_rgba(*OUTLINE); c.set_line_width(width); c.stroke()

def glow(c, x, y, r, color, alpha=0.9):
    g = cairo.RadialGradient(x, y, 0, x, y, r)
    g.add_color_stop_rgba(0, color[0], color[1], color[2], alpha)
    g.add_color_stop_rgba(0.35, color[0], color[1], color[2], alpha * 0.45)
    g.add_color_stop_rgba(1, color[0], color[1], color[2], 0)
    c.set_source(g); c.arc(x, y, r, 0, 2 * math.pi); c.fill()

def rim(c, path_fn, color=(1, 1, 1, 0.22), width=1.0):
    c.save(); path_fn(); c.clip()
    path_fn(); c.translate(0.9, 0.9); c.set_source_rgba(*color); c.set_line_width(width); c.stroke(); c.restore()

VOIDB = hexc(0xB78BF2); VOID = hexc(0x7651A8); EMB = hexc(0x42D6CF); REL = hexc(0xE7A94B); BONE = hexc(0xE2DDD0)

# ------------------------------------------------------------------ Vessel
def vessel():
    s, c = canvas(36, 42)   # y down in cairo; feet at +18
    # cloak
    def cloak():
        c.new_path(); c.move_to(-13, 16); c.curve_to(-6, 19, 6, 19, 13, 16)
        c.curve_to(11, 6, 9, -2, 7, -6); c.line_to(-7, -6); c.curve_to(-9, -2, -11, 6, -13, 16); c.close_path()
    cloak(); fill_outline(c, vgrad(-6, 18, hexc(0x343850), hexc(0x16171F)))
    # cloak folds
    c.set_source_rgba(0, 0, 0, 0.35); c.set_line_width(0.8)
    for x0, x1 in ((-4, -6), (3, 5), (0, 0.5)):
        c.move_to(x0, -2); c.curve_to(x0, 6, x1, 10, x1, 16); c.stroke()
    rim(c, cloak, (0.7, 0.75, 1, 0.18), 1.4)
    # curse cracks glowing
    c.set_line_width(0.9)
    for pts in [[(-5, 2), (-2, 5), (-3, 8), (0, 11)], [(-2, 5), (1, 4)]]:
        c.move_to(*pts[0]); [c.line_to(*p) for p in pts[1:]]
        c.set_source_rgba(*VOIDB); c.stroke_preserve() if False else c.stroke()
    glow(c, -2, 6, 5, VOID[:3], 0.35)
    # hood
    def hood():
        c.new_path(); c.move_to(-9, -3); c.curve_to(-11, -13, -6, -19, 0, -19)
        c.curve_to(6, -19, 11, -13, 9, -3); c.curve_to(4, -1, -4, -1, -9, -3); c.close_path()
    hood(); fill_outline(c, rgrad(-2, -12, 10, hexc(0x2E3247), hexc(0x101118)))
    rim(c, hood, (0.75, 0.8, 1, 0.22), 1.2)
    # face shadow + mask
    c.new_path(); c.save(); c.translate(0, -9); c.scale(5.2, 5.8); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore()
    c.set_source_rgba(0.02, 0.02, 0.03, 0.95); c.fill()
    c.new_path(); c.save(); c.translate(0, -8.6); c.scale(4.0, 4.6); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore()
    fill_outline(c, rgrad(-1, -9.5, 4.5, hexc(0xF4EFE3), hexc(0xB7B1A2)), 0.7)
    # eye slits
    c.set_source_rgba(0.05, 0.05, 0.08, 1)
    for sx in (-1, 1):
        c.move_to(sx * 2.6, -9.2); c.line_to(sx * 0.9, -8.6); c.set_line_width(0.9); c.stroke()
    glow(c, -1.7, -8.9, 1.6, EMB[:3], 0.5); glow(c, 1.7, -8.9, 1.6, EMB[:3], 0.5)
    # mask crack
    c.set_source_rgba(*VOID); c.set_line_width(0.5); c.move_to(1.5, -12.5); c.line_to(0.8, -10.5); c.line_to(1.6, -9.6); c.stroke()
    save(s, 'char_vessel')

# ------------------------------------------------------------------ Enemies
def hollowling():
    s, c = canvas(32, 32)
    def body():
        c.new_path(); c.move_to(-12, 11); c.curve_to(-14, 2, -10, -8, 0, -8)
        c.curve_to(10, -8, 14, 2, 12, 11); c.curve_to(6, 14, -6, 14, -12, 11); c.close_path()
    body(); fill_outline(c, rgrad(-2, -2, 15, hexc(0xB4B1C9), hexc(0x55536B)))
    rim(c, body, (1, 1, 1, 0.25), 1.2)
    # ribs
    c.set_source_rgba(0.2, 0.19, 0.27, 0.6); c.set_line_width(0.8)
    for y in (2, 5, 8):
        c.move_to(-7, y); c.curve_to(-3, y + 1.5, 3, y + 1.5, 7, y); c.stroke()
    # head
    def head():
        c.new_path(); c.arc(0, -8, 6.5, 0, 2 * math.pi)
    head(); fill_outline(c, rgrad(-1, -9, 7, hexc(0xCFCBDD), hexc(0x6E6B86)), 1.2)
    # hollow eyes
    for sx in (-1, 1):
        c.new_path(); c.save(); c.translate(sx * 2.4, -8.4); c.scale(1.6, 2.0); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore()
        c.set_source_rgba(0.03, 0.02, 0.06, 1); c.fill()
        glow(c, sx * 2.4, -8.2, 2.6, VOIDB[:3], 0.95)
    c.set_source_rgba(0.1, 0.08, 0.14, 0.9); c.set_line_width(0.8); c.move_to(-2, -4.5); c.line_to(2, -4.5); c.stroke()
    save(s, 'char_hollowling')

def caster():
    s, c = canvas(34, 38)
    def robe():
        c.new_path(); c.move_to(-13, 16); c.curve_to(-10, 4, -7, -6, -4, -10); c.line_to(4, -10)
        c.curve_to(7, -6, 10, 4, 13, 16); c.curve_to(6, 18, -6, 18, -13, 16); c.close_path()
    robe(); fill_outline(c, vgrad(-10, 17, hexc(0x4C3A70), hexc(0x1C1428)))
    rim(c, robe, (0.85, 0.7, 1, 0.25), 1.3)
    c.set_source_rgba(*VOIDB[:3], 0.7); c.set_line_width(0.7)
    c.move_to(-9, 12); c.curve_to(-3, 14, 3, 14, 9, 12); c.stroke()
    for x in (-5, 0, 5):
        c.move_to(x, 15); c.line_to(x + 0.5, 17.5); c.stroke()
    def hood():
        c.new_path(); c.move_to(-8, -6); c.curve_to(-9, -14, -4, -18, 0, -18)
        c.curve_to(4, -18, 9, -14, 8, -6); c.curve_to(3, -4, -3, -4, -8, -6); c.close_path()
    hood(); fill_outline(c, rgrad(-1, -12, 9, hexc(0x3B2D57), hexc(0x140E1E)))
    rim(c, hood, (0.85, 0.7, 1, 0.3), 1.1)
    c.new_path(); c.save(); c.translate(0, -10); c.scale(4.4, 4.6); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore()
    c.set_source_rgba(0.02, 0.01, 0.04, 1); c.fill()
    glow(c, 0, -10, 4.5, VOIDB[:3], 0.9)
    c.set_source_rgba(1, 0.95, 1, 1); c.arc(0, -10, 0.9, 0, 2 * math.pi); c.fill()
    save(s, 'char_caster')

def sentinel():
    s, c = canvas(46, 48)
    # shoulders / body
    def armor():
        c.new_path(); c.move_to(-16, 19); c.line_to(-17, -2); c.curve_to(-17, -10, -10, -12, 0, -12)
        c.curve_to(10, -12, 17, -10, 17, -2); c.line_to(16, 19); c.curve_to(6, 22, -6, 22, -16, 19); c.close_path()
    armor(); fill_outline(c, vgrad(-12, 21, hexc(0x6C7190), hexc(0x262836)), 1.6)
    rim(c, armor, (1, 1, 1, 0.22), 1.6)
    # plates
    c.set_source_rgba(0.08, 0.08, 0.12, 0.7); c.set_line_width(1)
    for y in (2, 9, 15):
        c.move_to(-14, y); c.curve_to(-5, y + 2, 5, y + 2, 14, y); c.stroke()
    c.move_to(0, -6); c.line_to(0, 20); c.stroke()
    # pauldrons
    for sx in (-1, 1):
        c.new_path(); c.save(); c.translate(sx * 15, -5); c.scale(7, 6); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore()
        fill_outline(c, rgrad(sx * 15 - 2, -7, 7, hexc(0x8A8FAC), hexc(0x3A3D50)), 1.3)
        c.set_source_rgba(*REL[:3], 0.55); c.set_line_width(0.8)
        c.new_path(); c.save(); c.translate(sx * 15, -5); c.scale(5, 4); c.arc(0, 0, 1, math.pi * 1.1, math.pi * 1.9); c.restore(); c.stroke()
    # helm
    def helm():
        c.new_path(); c.move_to(-8, -8); c.curve_to(-9, -19, -4, -23, 0, -23)
        c.curve_to(4, -23, 9, -19, 8, -8); c.curve_to(3, -6, -3, -6, -8, -8); c.close_path()
    helm(); fill_outline(c, rgrad(-2, -17, 10, hexc(0x9DA2BD), hexc(0x30323F)), 1.4)
    rim(c, helm, (1, 1, 1, 0.3), 1.2)
    c.set_source_rgba(0.02, 0.02, 0.04, 1); c.rectangle(-6, -15, 12, 2.4); c.fill()
    glow(c, 0, -13.8, 6, VOIDB[:3], 0.8)
    c.set_source_rgba(*VOIDB); c.rectangle(-5, -14.6, 10, 1.4); c.fill()
    save(s, 'char_sentinel')

def watcher():
    s, c = canvas(36, 40)
    def veil():
        c.new_path(); c.move_to(-14, -2); c.curve_to(-13, -16, 13, -16, 14, -2)
        c.line_to(11, 16); c.line_to(6, 10); c.line_to(2, 18); c.line_to(-2, 10); c.line_to(-6, 17); c.line_to(-10, 10); c.line_to(-14, 14); c.close_path()
    veil(); fill_outline(c, vgrad(-14, 18, hexc(0x3A3152), hexc(0x120E1C)))
    rim(c, veil, (0.85, 0.75, 1, 0.25), 1.3)
    # eye
    c.new_path(); c.save(); c.translate(0, -3); c.scale(9, 5.6); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore()
    fill_outline(c, rgrad(-1, -4, 9, hexc(0xF3EEE2), hexc(0xA59F90)), 1.2)
    c.set_source_rgba(0.6, 0.2, 0.25, 0.5); c.set_line_width(0.5)
    for a in (-0.6, 0.3, 2.6, 3.4):
        c.move_to(math.cos(a) * 8, -3 + math.sin(a) * 4.8); c.line_to(math.cos(a) * 5, -3 + math.sin(a) * 3); c.stroke()
    save(s, 'char_watcher')

def warden():
    s, c = canvas(84, 88)
    def cloak():
        c.new_path(); c.move_to(-34, 40); c.curve_to(-30, 14, -26, -6, -16, -14); c.line_to(16, -14)
        c.curve_to(26, -6, 30, 14, 34, 40); c.curve_to(14, 44, -14, 44, -34, 40); c.close_path()
    cloak(); fill_outline(c, vgrad(-14, 42, hexc(0x3A2C4E), hexc(0x0E0A14)), 2)
    rim(c, cloak, (0.85, 0.7, 1, 0.22), 2.2)
    c.set_source_rgba(0, 0, 0, 0.4); c.set_line_width(1.2)
    for x0, x1 in ((-12, -18), (-4, -6), (6, 8), (14, 20)):
        c.move_to(x0, -6); c.curve_to(x0, 14, x1, 26, x1, 40); c.stroke()
    # tattered hem glow
    c.set_source_rgba(*VOIDB[:3], 0.55); c.set_line_width(1)
    c.move_to(-30, 36); c.curve_to(-10, 41, 10, 41, 30, 36); c.stroke()
    # shoulders mantle
    def mantle():
        c.new_path(); c.move_to(-26, -2); c.curve_to(-22, -16, 22, -16, 26, -2); c.curve_to(12, 4, -12, 4, -26, -2); c.close_path()
    mantle(); fill_outline(c, vgrad(-14, 4, hexc(0x5A4870), hexc(0x231A30)), 1.6)
    # skull
    def skull():
        c.new_path(); c.move_to(-9, -14); c.curve_to(-11, -26, -6, -32, 0, -32)
        c.curve_to(6, -32, 11, -26, 9, -14); c.curve_to(5, -10, -5, -10, -9, -14); c.close_path()
    skull(); fill_outline(c, rgrad(-2, -24, 12, hexc(0xF2EDE0), hexc(0x8E887A)), 1.4)
    for sx in (-1, 1):
        c.new_path(); c.save(); c.translate(sx * 3.6, -21); c.scale(2.6, 3.0); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore()
        c.set_source_rgba(0.03, 0.02, 0.05, 1); c.fill()
        glow(c, sx * 3.6, -21, 5, VOIDB[:3], 1)
        c.set_source_rgba(1, 0.95, 1, 1); c.arc(sx * 3.6, -21, 0.8, 0, 2 * math.pi); c.fill()
    c.set_source_rgba(0.1, 0.08, 0.1, 0.9); c.set_line_width(0.8)
    for x in (-3, -1, 1, 3):
        c.move_to(x, -14); c.line_to(x, -12); c.stroke()
    # crown
    def crown():
        c.new_path(); c.move_to(-10, -29); c.line_to(-11, -38); c.line_to(-6, -33); c.line_to(-3, -41); c.line_to(0, -34)
        c.line_to(3, -41); c.line_to(6, -33); c.line_to(11, -38); c.line_to(10, -29); c.curve_to(4, -31, -4, -31, -10, -29); c.close_path()
    crown(); fill_outline(c, vgrad(-41, -29, hexc(0xFFD58A), hexc(0x9A6A22)), 1.2)
    for x, y in ((-3, -36), (3, -36), (0, -32)):
        glow(c, x, y, 2.2, VOIDB[:3], 0.9)
    save(s, 'char_warden')

# ------------------------------------------------------------------ Weapons (pointing +x, grip at the left edge)
def wcanvas(wpt, hpt):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, int(wpt * S), int(hpt * S))
    c = cairo.Context(s); c.scale(S, S); c.translate(0, hpt / 2)
    c.set_line_join(cairo.LINE_JOIN_ROUND); c.set_line_cap(cairo.LINE_CAP_ROUND)
    return s, c

def steel(x0, x1):
    g = cairo.LinearGradient(0, -3, 0, 3)
    g.add_color_stop_rgb(0, 0.92, 0.94, 1); g.add_color_stop_rgb(0.5, 0.62, 0.65, 0.76); g.add_color_stop_rgb(1, 0.34, 0.36, 0.45); return g

def greatsword():
    s, c = wcanvas(46, 14)
    c.new_path(); c.rectangle(1, -1.4, 7, 2.8); fill_outline(c, hexc(0x4A3626), 0.9)
    c.new_path(); c.arc(1, 0, 1.8, 0, 2 * math.pi); fill_outline(c, hexc(0xE7A94B), 0.8)
    c.new_path(); c.move_to(8, -5.5); c.line_to(10.5, -5.5); c.line_to(10.5, 5.5); c.line_to(8, 5.5); c.close_path()
    fill_outline(c, vgrad(-5.5, 5.5, hexc(0xFFD58A), hexc(0x9A6A22)), 0.9)
    c.new_path(); c.move_to(10.5, -2.6); c.line_to(40, -2.2); c.line_to(45, 0); c.line_to(40, 2.2); c.line_to(10.5, 2.6); c.close_path()
    fill_outline(c, steel(10, 45), 0.9)
    c.set_source_rgba(1, 1, 1, 0.55); c.set_line_width(0.5); c.move_to(12, -0.2); c.line_to(41, -0.2); c.stroke()
    c.set_source_rgba(*VOIDB[:3], 0.8); c.set_line_width(0.6)
    for x in (16, 22, 28):
        c.move_to(x, 1.2); c.line_to(x + 2, 1.2); c.stroke()
    save(s, 'wpn_greatsword')

def staff():
    s, c = wcanvas(44, 16)
    c.new_path(); c.move_to(1, -1.1); c.line_to(33, -1.1); c.line_to(33, 1.1); c.line_to(1, 1.1); c.close_path()
    fill_outline(c, vgrad(-1.1, 1.1, hexc(0x8A6A50), hexc(0x3A2A1C)), 0.8)
    for x in (8, 18):
        c.new_path(); c.rectangle(x, -1.6, 1.6, 3.2); fill_outline(c, hexc(0xE7A94B), 0.5)
    # cradle claws
    c.set_source_rgba(*OUTLINE); c.set_line_width(2.2)
    for sy in (-1, 1):
        c.move_to(32, 0); c.curve_to(34, sy * 6, 40, sy * 6, 41, sy * 2); c.stroke()
    c.set_source_rgba(*VOIDB); c.set_line_width(1.1)
    for sy in (-1, 1):
        c.move_to(32, 0); c.curve_to(34, sy * 6, 40, sy * 6, 41, sy * 2); c.stroke()
    glow(c, 37.5, 0, 7, EMB[:3], 0.8)
    c.new_path(); c.arc(37.5, 0, 3.2, 0, 2 * math.pi); fill_outline(c, rgrad(37, -0.6, 3.2, hexc(0xE8FFFE), hexc(0x2FA59F)), 0.7)
    save(s, 'wpn_staff')

def scythe():
    s, c = wcanvas(48, 34)
    c.new_path(); c.move_to(1, -1.1); c.line_to(42, -1.1); c.line_to(42, 1.1); c.line_to(1, 1.1); c.close_path()
    fill_outline(c, vgrad(-1.1, 1.1, hexc(0x5A4636), hexc(0x221812)), 0.8)
    c.new_path(); c.rectangle(18, -1.6, 2, 3.2); fill_outline(c, hexc(0xB7B1A2), 0.5)
    # blade sweeping up and back (toward -y)
    c.new_path(); c.move_to(40, -1); c.curve_to(46, -6, 44, -15, 34, -16)
    c.curve_to(26, -16.5, 18, -12, 14, -7); c.curve_to(22, -10, 30, -11, 36, -8); c.curve_to(39, -6, 40, -3, 40, -1); c.close_path()
    fill_outline(c, steel(14, 46), 0.9)
    c.set_source_rgba(*VOIDB[:3], 0.7); c.set_line_width(0.7)
    c.move_to(18, -9.5); c.curve_to(24, -12.5, 32, -13.5, 38, -11); c.stroke()
    glow(c, 41, 0, 3, VOIDB[:3], 0.7)
    save(s, 'wpn_scythe')

def daggers():
    s, c = wcanvas(28, 16)
    for sy, ox in ((-3.5, 0), (3.5, -2)):
        c.save(); c.translate(ox, sy)
        c.new_path(); c.rectangle(1, -0.9, 5, 1.8); fill_outline(c, hexc(0x2A2236), 0.6)
        c.new_path(); c.move_to(6, -2.2); c.line_to(7.5, -2.2); c.line_to(7.5, 2.2); c.line_to(6, 2.2); c.close_path()
        fill_outline(c, hexc(0xB78BF2), 0.6)
        c.new_path(); c.move_to(7.5, -1.4); c.curve_to(15, -2, 22, -1.2, 26, 0); c.curve_to(22, 1.2, 15, 1.4, 7.5, 1.4); c.close_path()
        fill_outline(c, steel(7, 26), 0.7)
        c.set_source_rgba(1, 1, 1, 0.6); c.set_line_width(0.35); c.move_to(9, -0.3); c.line_to(23, -0.2); c.stroke()
        c.restore()
    save(s, 'wpn_daggers')

for fn in (vessel, hollowling, caster, sentinel, watcher, warden, greatsword, staff, scythe, daggers):
    fn()
