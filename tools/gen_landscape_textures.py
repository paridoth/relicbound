#!/usr/bin/env python3
"""Generate 32x32 landscape textures for Relicbound's craftler_core overhaul.

Plants use transparent backgrounds (RGBA); terrain/bark textures are opaque.
Run:  python3 tools/gen_landscape_textures.py
"""
import math
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE_TEX = os.path.join(ROOT, "mods", "craftler_core", "textures")


def new_img(rgba=True):
    return Image.new("RGBA" if rgba else "RGB", (32, 32), (0, 0, 0, 0))


def save(im, name):
    path = os.path.join(CORE_TEX, name + ".png")
    im.save(path)
    print("wrote", os.path.relpath(path, ROOT))


def noise_fill(d, rng, base, amount, x0=0, y0=0, x1=32, y1=32):
    """Fill a rect with base colour plus per-pixel brightness jitter."""
    for y in range(y0, y1):
        for x in range(x0, x1):
            j = rng.randint(-amount, amount)
            d.point((x, y), fill=tuple(
                max(0, min(255, c + j)) for c in base[:3]))


# ----------------------------------------------------------------- plants ----

def tall_grass():
    """Cluster of swaying grass blades, transparent above."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(7)
    greens = [(58, 122, 44), (76, 148, 52), (94, 168, 60), (46, 100, 38)]
    # Blade bases along the bottom; blades taper and lean.
    for i in range(26):
        bx = rng.randrange(1, 31)
        height = rng.randrange(12, 27)
        top_y = 31 - height
        lean = rng.choice([-2, -1, 0, 1, 2])
        color = rng.choice(greens)
        for k in range(height):
            y = 31 - k
            if y < top_y:
                break
            t = k / height
            x = bx + int(lean * (1 - t) * 0.5) + (1 if rng.random() < 0.2 else 0)
            w = 1 if t > 0.6 else 2
            shade = tuple(max(0, c - int(t * 18)) for c in color)
            d.line([(x, y), (min(x + w, 31), y)], fill=shade + (255,))
    save(im, "craftler_tall_grass")


def wildflower():
    """Slender stem with a bright blossom head."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(11)
    # Stem: slightly wavy green line.
    x = 16
    for y in range(31, 9, -1):
        d.point((x, y), fill=(52, 118, 46, 255))
        if rng.random() < 0.3:
            x += rng.choice([-1, 1])
            x = max(12, min(19, x))
        d.point((x, y), fill=(52, 118, 46, 255))
    # Two little leaves.
    d.line([(x, 20), (x - 3, 17)], fill=(70, 140, 56, 255))
    d.line([(x, 24), (x + 3, 21)], fill=(70, 140, 56, 255))
    # Blossom: petals around a golden center.
    petals = [(222, 84, 96), (236, 110, 120), (204, 70, 88)]
    for cx, cy in ((x - 3, 9), (x + 3, 9), (x - 2, 5), (x + 2, 5), (x, 12)):
        d.ellipse([cx - 2, cy - 2, cx + 2, cy + 2], fill=rng.choice(petals) + (255,))
    d.ellipse([x - 1, 7, x + 1, 9], fill=(250, 208, 72, 255))
    save(im, "craftler_wildflower")


def glow_mushroom():
    """Bioluminescent teal-cyan mushroom with a soft-glow cap."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(13)
    # Pale stalk.
    d.rectangle([15, 20, 17, 31], fill=(196, 224, 214, 255))
    d.line([(14, 31), (18, 31)], fill=(170, 200, 190, 255))
    # Glowing cap dome.
    d.pieslice([8, 8, 24, 24], 180, 360, fill=(64, 226, 208, 255))
    d.rectangle([9, 17, 23, 21], fill=(64, 226, 208, 255))
    # Bright rim + speckles.
    d.arc([8, 8, 24, 24], 180, 360, fill=(170, 255, 244, 255))
    for _ in range(6):
        sx, sy = rng.randrange(10, 22), rng.randrange(10, 16)
        d.point((sx, sy), fill=(210, 255, 250, 255))
    # Gills under the cap.
    d.line([(10, 21), (22, 21)], fill=(40, 160, 150, 255))
    save(im, "craftler_glow_mushroom")


def dry_shrub():
    """Tangled brittle brown twigs."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(17)
    browns = [(108, 78, 46), (134, 100, 58), (88, 62, 38)]

    def branch(x, y, dx, dy, steps, depth):
        color = rng.choice(browns) + (255,)
        for _ in range(steps):
            x += dx
            y += dy
            if not (0 <= x < 32 and 0 <= y < 32):
                break
            d.point((x, y), fill=color)
            if depth < 2 and rng.random() < 0.25:
                branch(x, y, rng.choice([-1, 0, 1]), -1, steps // 2, depth + 1)

    # Main stems fanning up from the base.
    for dx in (-1, 0, 1):
        branch(16, 31, dx, -1, rng.randrange(8, 14), 0)
    # A couple of stray brittle twigs.
    d.line([(8, 26), (5, 18)], fill=(96, 70, 42, 255))
    d.line([(24, 27), (27, 20)], fill=(96, 70, 42, 255))
    save(im, "craftler_dry_shrub")


# -------------------------------------------------------------- tree bark ----

def pine_tree():
    """Dark furrowed conifer bark (opaque)."""
    im = new_img(rgba=False)
    d = ImageDraw.Draw(im)
    rng = random.Random(19)
    noise_fill(d, rng, (74, 52, 36), 8)
    # Vertical bark furrows.
    for x in range(0, 32, 3):
        shade = rng.randint(-26, -12)
        for y in range(32):
            jitter = rng.randint(-1, 1)
            c = tuple(max(0, min(255, v + shade)) for v in (74, 52, 36))
            d.point(((x + jitter) % 32, y), fill=c)
    # A few lighter ridges.
    for _ in range(14):
        x = rng.randrange(32)
        y0 = rng.randrange(0, 26)
        d.line([(x, y0), (x + rng.choice([-1, 1]), min(y0 + 5, 31))],
               fill=(104, 78, 54))
    save(im, "craftler_pine_tree")


def pine_needles():
    """Dense dark-green needle spray (opaque foliage)."""
    im = new_img(rgba=False)
    d = ImageDraw.Draw(im)
    rng = random.Random(23)
    noise_fill(d, rng, (28, 62, 34), 10)
    # Short needle strokes in layered greens.
    needle_colors = [(20, 48, 26), (38, 82, 44), (52, 98, 54)]
    for _ in range(220):
        x, y = rng.randrange(32), rng.randrange(32)
        c = rng.choice(needle_colors)
        dx, dy = rng.choice([(1, 0), (0, 1), (1, 1), (-1, 1)])
        d.line([(x, y), ((x + dx * 2) % 32, (y + dy * 2) % 32)], fill=c)
    # A few bright tips catching light.
    for _ in range(40):
        d.point((rng.randrange(32), rng.randrange(32)), fill=(74, 128, 66))
    save(im, "craftler_pine_needles")


# ---------------------------------------------------------------- terrain ----

def red_sand():
    """Warm rust-red sand grain noise (opaque)."""
    im = new_img(rgba=False)
    d = ImageDraw.Draw(im)
    rng = random.Random(29)
    noise_fill(d, rng, (178, 92, 52), 14)
    for _ in range(60):
        x, y = rng.randrange(32), rng.randrange(32)
        d.point((x, y), fill=(200, 116, 66))
        d.point(((x + 1) % 32, y), fill=(150, 76, 42))
    # Faint wind ripples.
    for y0 in range(4, 32, 8):
        for x in range(32):
            d.point((x, (y0 + int(2 * math.sin(x / 5.0))) % 32),
                    fill=(162, 84, 46))
    save(im, "craftler_red_sand")


def red_sandstone():
    """Layered banded red sandstone blocks (opaque)."""
    im = new_img(rgba=False)
    d = ImageDraw.Draw(im)
    rng = random.Random(31)
    noise_fill(d, rng, (186, 104, 62), 8)
    bands = [(204, 126, 78), (168, 88, 50), (190, 108, 64)]
    y = 0
    i = 0
    while y < 32:
        h = rng.choice([3, 4, 5])
        c = bands[i % len(bands)]
        for yy in range(y, min(y + h, 32)):
            for x in range(32):
                j = rng.randint(-6, 6)
                d.point((x, yy), fill=tuple(max(0, min(255, v + j)) for v in c))
        # Dark seam between bands.
        if y + h < 32:
            d.line([(0, y + h), (31, y + h)], fill=(128, 64, 36))
        y += h
        i += 1
    # Pitted weathering spots.
    for _ in range(26):
        x, yy = rng.randrange(32), rng.randrange(32)
        d.point((x, yy), fill=(140, 72, 40))
    save(im, "craftler_red_sandstone")


def main():
    tall_grass()
    wildflower()
    glow_mushroom()
    dry_shrub()
    pine_tree()
    pine_needles()
    red_sand()
    red_sandstone()


if __name__ == "__main__":
    main()