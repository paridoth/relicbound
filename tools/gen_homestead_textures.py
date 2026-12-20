#!/usr/bin/env python3
"""Generate 32x32 pixel-art textures for craftler_homestead (Milestone 29).

Writes into mods/craftler_homestead/textures/: hs_soil.png, hs_herb_1..3.png,
hs_berry.png, hs_trowel.png, hs_feed.png, hs_milk.png, hs_fertilizer.png.
"""
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "mods", "craftler_homestead", "textures")


def new_img(mode="RGBA"):
    return Image.new(mode, (32, 32), (0, 0, 0, 0))


def save(im, name):
    path = os.path.join(TEX, name + ".png")
    im.save(path)
    print("wrote", os.path.relpath(path, ROOT))


def noise_fill(d, rng, base, amount, alpha=255):
    for y in range(32):
        for x in range(32):
            j = rng.randint(-amount, amount)
            d.point((x, y), fill=tuple(
                max(0, min(255, c + j)) for c in base) + (alpha,))


# ---------------------------------------------------------------------------
def soil():
    """Tilled planter-bed soil: dark browns with furrow rows."""
    im = new_img("RGB")
    d = ImageDraw.Draw(im)
    rng = random.Random(2901)
    noise_fill(d, rng, (96, 66, 42), 10)
    for row in (5, 13, 21, 28):
        d.line([(0, row), (31, row)], fill=(64, 42, 26))
        d.line([(0, row + 1), (31, row + 1)], fill=(118, 84, 54))
    # Moisture specks (irrigated look).
    for _ in range(26):
        x, y = rng.randrange(32), rng.randrange(32)
        d.point((x, y), fill=(58, 40, 28))
    for _ in range(14):
        x, y = rng.randrange(32), rng.randrange(32)
        d.point((x, y), fill=(132, 96, 62))
    save(im, "hs_soil")


def _herb(stage):
    """Sprout (1), leafy bush (2), flowering herb (3)."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(2902 + stage)
    stem_top = {1: 24, 2: 16, 3: 10}[stage]
    # Main stem.
    d.line([(16, 31), (16, stem_top)], fill=(58, 122, 52))
    # Leaf pairs along the stem.
    leaf_rows = {1: (26,), 2: (24, 18), 3: (24, 17, 11)}[stage]
    for y in leaf_rows:
        spread = 8 if stage > 1 else 5
        d.line([(16, y), (16 - spread, y - 3)], fill=(70, 148, 62))
        d.line([(16, y), (16 + spread, y - 3)], fill=(70, 148, 62))
        d.point((16 - spread, y - 3), fill=(96, 172, 84))
        d.point((16 + spread, y - 3), fill=(96, 172, 84))
    if stage == 3:
        # Aether bloom: pale violet flower with glowing center.
        cx, cy = 16, 7
        for dx, dy in ((0, -3), (3, -1), (2, 2), (-2, 2), (-3, -1)):
            d.ellipse([cx + dx - 2, cy + dy - 2, cx + dx + 2, cy + dy + 2],
                      fill=(186, 156, 224))
        d.rectangle([cx - 1, cy - 1, cx + 1, cy + 1], fill=(250, 244, 170))
    else:
        # Top leaves.
        d.point((16, stem_top), fill=(96, 172, 84))
        d.point((15, stem_top + 1), fill=(96, 172, 84))
    # A few dew sparkles for the aether tinge.
    for _ in range(6):
        x, y = rng.randrange(8, 24), rng.randrange(8, 30)
        d.point((x, y), fill=(190, 230, 200, 160))
    save(im, "hs_herb_%d" % stage)


def berry():
    """Cluster of aether-berries on a leafy twig."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Twig + leaves.
    d.line([(6, 26), (24, 8)], fill=(70, 110, 52))
    d.ellipse([8, 12, 16, 20], fill=(64, 132, 60))
    d.ellipse([20, 4, 28, 12], fill=(78, 150, 70))
    # Berries.
    for cx, cy in ((12, 22), (19, 16), (25, 10), (16, 12)):
        d.ellipse([cx - 3, cy - 3, cx + 3, cy + 3], fill=(158, 64, 176))
        d.point((cx - 1, cy - 1), fill=(226, 180, 240))
    save(im, "hs_berry")


def trowel():
    """Steel hand trowel with a wooden grip."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Blade (diagonal).
    d.polygon([(14, 20), (26, 6), (29, 9), (17, 23)], fill=(168, 172, 180))
    d.line([(15, 21), (27, 7)], fill=(206, 210, 216))
    # Grip.
    d.line([(10, 24), (16, 21)], fill=(110, 74, 44), width=3)
    d.line([(8, 27), (11, 25)], fill=(88, 58, 34), width=3)
    # Rivet.
    d.point((16, 20), fill=(90, 92, 98))
    save(im, "hs_trowel")


def feed():
    """Burlap sack of animal feed with grain spill."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(2903)
    # Sack body.
    d.rectangle([8, 10, 24, 28], fill=(164, 132, 84))
    noise_fill(d, rng, (150, 120, 76), 0) if False else None
    for y in range(10, 29):
        for x in range(8, 25):
            j = rng.randint(-10, 10)
            d.point((x, y), fill=(164 + j, 132 + j, 84 + j))
    # Tied neck.
    d.rectangle([12, 6, 20, 10], fill=(120, 92, 56))
    d.line([(10, 10), (22, 10)], fill=(84, 62, 38))
    # Grain spill.
    for _ in range(12):
        x, y = rng.randrange(20, 31), rng.randrange(26, 31)
        d.point((x, y), fill=(224, 196, 108))
    save(im, "hs_feed")


def milk():
    """Glass bottle of fresh milk."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Bottle body.
    d.rectangle([11, 12, 20, 28], fill=(232, 236, 240))
    d.rectangle([13, 8, 18, 12], fill=(232, 236, 240))
    # Neck ring + cap.
    d.rectangle([12, 7, 19, 8], fill=(190, 196, 204))
    d.rectangle([13, 5, 18, 6], fill=(120, 140, 180))
    # Milk level + shine.
    d.rectangle([12, 15, 19, 27], fill=(250, 250, 252))
    d.line([(13, 14), (13, 26)], fill=(255, 255, 255))
    save(im, "hs_milk")


def fertilizer():
    """Bone-meal pouch with green specks."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(2904)
    # Pouch.
    for y in range(12, 29):
        for x in range(9, 23):
            j = rng.randint(-12, 12)
            edge = (x in (9, 22)) or (y in (12, 28))
            c = (70, 52, 36) if edge else (140 - j // 3, 108 + j, 66 + j)
            d.point((x, y), fill=c)
    # Tied top.
    d.line([(11, 12), (21, 12)], fill=(60, 44, 30))
    d.line([(13, 9), (19, 9)], fill=(60, 44, 30))
    # Nutrient specks.
    for _ in range(10):
        x, y = rng.randrange(11, 21), rng.randrange(15, 27)
        d.point((x, y), fill=(150, 210, 110))
    save(im, "hs_fertilizer")


if __name__ == "__main__":
    os.makedirs(TEX, exist_ok=True)
    soil()
    _herb(1)
    _herb(2)
    _herb(3)
    berry()
    trowel()
    feed()
    milk()
    fertilizer()