"""Imports a generated character image into the game's sprite format.

    python3 import_art.py <source.png> <name> [--mirror] [--foot 0.07] [--height 288] [--lift 1.0]

* Removes a plain white/grey background if the image has no transparency.
* Crops to the figure, optionally mirrors it so it faces right.
* Places it on a canvas whose bottom margin matches the foot anchor that
  EntityNodes.swift uses for that character (feet land on the hit circle).
* Writes "Darkened Path/Art/<name>.png". The game sizes sprites from the
  image's own proportions, so no code change is needed.

Foot anchors: vessel 0.07, hollowling 0.10, caster 0.06, sentinel 0.065,
watcher 0.08, warden 0.03, husk 0.055, lancer 0.06, lamprey 0.12, matriarch 0.03.

`--lift` below 1 brightens the midtones of paintings that would vanish on the dark
floor. Region II was imported with: husk 0.86, lancer 0.78, lamprey 0.66 (--height 200),
matriarch 0.84 (--height 400).
"""
import argparse
import os

import numpy as np
from PIL import Image
from scipy import ndimage

parser = argparse.ArgumentParser()
parser.add_argument("source")
parser.add_argument("name")
parser.add_argument("--mirror", action="store_true")
parser.add_argument("--foot", type=float, default=0.07)
parser.add_argument("--height", type=int, default=288)
parser.add_argument("--lift", type=float, default=1.0)
args = parser.parse_args()

im = Image.open(args.source).convert("RGBA")
a = np.asarray(im).astype(float)
if (a[..., 3] < 10).mean() < 0.05:
    # No transparency: key out the flat background connected to the borders.
    rgb = a[..., :3]
    mn, mx = rgb.min(2), rgb.max(2)
    flat = (mn > 200) & ((mx - mn) < 25)
    lab, _ = ndimage.label(flat)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    bg = np.isin(lab, list(border))
    alpha = (~bg).astype(float)
    edge = ndimage.binary_dilation(bg, iterations=3) & ~bg
    alpha = np.where(edge, np.minimum(alpha, np.clip((255 - mn) / 70, 0, 1)), alpha)
    aa = np.maximum(alpha, 1e-3)[..., None]
    rgb = np.clip((rgb - (1 - aa) * 255) / aa, 0, 255)
    im = Image.fromarray(np.dstack([rgb, alpha * 255]).astype(np.uint8), "RGBA")
    a = np.asarray(im).astype(float)

# Generators leave faint specks far from the figure; keep only the figure itself.
lab, count = ndimage.label(a[..., 3] > 40)
if count > 1:
    sizes = ndimage.sum(np.ones(lab.shape), lab, range(1, count + 1))
    a[~ndimage.binary_dilation(np.isin(lab, 1 + np.flatnonzero(sizes > 0.01 * max(sizes))), iterations=2), 3] = 0
else:
    a[~ndimage.binary_dilation(lab > 0, iterations=2), 3] = 0
a[..., :3] = (a[..., :3] / 255) ** args.lift * 255
im = Image.fromarray(a.astype(np.uint8), "RGBA")
ys, xs = np.where(a[..., 3] > 12)
fig = im.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
if args.mirror:
    fig = fig.transpose(Image.FLIP_LEFT_RIGHT)
top = 0.02
h = int(round(args.height * (1 - args.foot - top)))
w = int(round(fig.width * h / fig.height))
fig = fig.resize((w, h), Image.LANCZOS)
pad = int(w * 0.04) + 2
canvas = Image.new("RGBA", (w + 2 * pad, args.height), (0, 0, 0, 0))
canvas.alpha_composite(fig, (pad, int(round(args.height * top))))
out = os.path.join(os.path.dirname(__file__), "..", "..", "Darkened Path", "Art", args.name + ".png")
canvas.save(out)
print("wrote", os.path.normpath(out), canvas.size)
