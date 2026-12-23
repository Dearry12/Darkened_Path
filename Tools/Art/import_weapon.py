"""Imports a painted weapon image as a weapon sprite.

    python3 import_weapon.py <source.png> <name> [--rotate DEG] [--region x0 y0 x1 y1]
                             [--pair] [--width 512]

* The source must already be transparent (key the background first if needed).
* --region crops a part of the source first (e.g. one dagger out of a pair).
* --rotate turns it counter-clockwise so the weapon lies horizontally, grip on the left.
* --pair stacks a second, slightly smaller copy behind it (twin daggers).
* Writes "Darkened Path/Art/<name>.png" and prints the grip row: the fraction
  of the height (from the bottom) where the hand holds it. EntityNodes.swift
  uses that number as the sprite's anchor.
"""
import argparse
import os

import numpy as np
from PIL import Image


def crop(im, th=12):
    a = np.asarray(im)
    ys, xs = np.where(a[..., 3] > th)
    return im.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))


def grip_row(im):
    """Row of the pommel: the centre of the opaque pixels in the leftmost 4%."""
    a = np.asarray(im)[..., 3] > 40
    cols = max(2, int(a.shape[1] * 0.04))
    ys = np.where(a[:, :cols].any(1))[0]
    return 1 - ((ys.min() + ys.max()) / 2) / a.shape[0]


parser = argparse.ArgumentParser()
parser.add_argument("source")
parser.add_argument("name")
parser.add_argument("--rotate", type=float, default=0)
parser.add_argument("--region", type=int, nargs=4)
parser.add_argument("--pair", action="store_true")
parser.add_argument("--width", type=int, default=512)
args = parser.parse_args()

im = Image.open(args.source).convert("RGBA")
if args.region:
    im = im.crop(tuple(args.region))
im = crop(im)
if args.rotate:
    im = crop(im.rotate(args.rotate, expand=True, resample=Image.BICUBIC))
if args.pair:
    back = im.resize((int(im.width * 0.9), int(im.height * 0.9)), Image.LANCZOS)
    dy = int(im.height * 0.42)
    canvas = Image.new("RGBA", (im.width, im.height + dy), (0, 0, 0, 0))
    shade = Image.new("RGBA", back.size, (0, 0, 0, 0))
    shade.alpha_composite(back)
    arr = np.asarray(shade).astype(float)
    arr[..., :3] *= 0.72  # the far blade sits in shadow
    canvas.alpha_composite(Image.fromarray(arr.astype(np.uint8), "RGBA"), (0, dy))
    canvas.alpha_composite(im, (0, 0))
    im = canvas
h = int(round(im.height * args.width / im.width))
im = im.resize((args.width, h), Image.LANCZOS)
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Darkened Path", "Art", args.name + ".png")
im.save(out)
print(f"{args.name}: {im.size[0]}x{im.size[1]}, aspect {im.size[1] / im.size[0]:.3f}, grip {grip_row(im):.3f}")
