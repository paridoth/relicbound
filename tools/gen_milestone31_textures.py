#!/usr/bin/env python3
"""Generate 32x32 textures for Milestone 31: architect table, frontier gate,
and adventurer gravestone."""
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STRUCT_TEX = os.path.join(ROOT, "mods", "craftler_structures", "textures")
CORE_TEX = os.path.join(ROOT, "mods", "craftler_core", "textures")


def new_img():
    return Image.new("RGBA", (32, 32))


def noise_fill(im, base, amount=8, seed=1):
    rng = random.Random(seed)
    d = ImageDraw.Draw(im)
    for y in range(32):
        for x in range(32):
            j = rng.randint(-amount, amount)
            d.point((x, y), fill=tuple(max(0, min(255, c + j)) for c in base[:3])
                    + (base[3],) if len(base) > 3 else tuple(
                        max(0, min(255, c + j)) for c in base))


def save(im, folder, name):
    im.save(os.path.join(folder, name + ".png"))
    print("wrote", os.path.relpath(os.path.join(folder, name + ".png"), ROOT))


def architect_table():
    """Oak drafting table seen from above: wood planks with a blue blueprint."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(3101)
    # Wood plank base.
    for y in range(32):
        shade = 8 + ((y // 6) % 2) * 10
        j = rng.randint(-4, 4)
        d.line([(0, y), (31, y)],
               fill=(118 + shade + j, 82 + shade + j, 48 + j, 255))
    # Plank seams.
    for y in range(6, 32, 6):
        d.line([(0, y), (31, y)], fill=(82, 56, 32, 255))
    # Table edge frame (darker border).
    d.rectangle([0, 0, 31, 1], fill=(92, 64, 36, 255))
    d.rectangle([0, 30, 31, 31], fill=(70, 48, 28, 255))
    d.rectangle([0, 0, 1, 31], fill=(92, 64, 36, 255))
    d.rectangle([30, 0, 31, 31], fill=(70, 48, 28, 255))
    # Unrolled blueprint (light blue sheet with white plan lines).
    d.rectangle([7, 8, 26, 24], fill=(38, 74, 132, 255))
    d.rectangle([7, 8, 26, 24], outline=(220, 228, 238, 255))
    # Tiny mansion plan lines on the blueprint.
    for pts in ([(10, 20), (10, 14), (15, 14), (15, 11), (22, 11), (22, 20)],
                [(13, 20), (13, 17), (19, 17), (19, 20)]):
        d.line(pts, fill=(180, 205, 240, 255), width=1)
    # Ruler and compass doodles.
    d.line([(9, 23), (16, 23)], fill=(240, 216, 120, 255))
    d.point((24, 22), fill=(240, 216, 120, 255))
    d.line([(23, 21), (25, 23)], fill=(240, 216, 120, 255))
    # Brass corner fittings.
    for cx, cy in ((2, 2), (29, 2), (2, 29), (29, 29)):
        d.rectangle([cx - 1, cy - 1, cx + 1, cy + 1], fill=(176, 142, 66, 255))
    save(im, STRUCT_TEX, "craftler_architect_table")


def frontier_gate():
    """Stone archway gateway with a swirling amber glow (the Frontier warp)."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(3102)

    def stone_block(x0, y0, x1, y1):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                j = rng.randint(-8, 8)
                d.point((x, y), fill=(104 + j, 100 + j, 106 + j, 255))

    # Side pillars.
    stone_block(2, 6, 7, 31)
    stone_block(24, 6, 29, 31)
    # Lintel / arch band.
    stone_block(2, 2, 29, 5)
    for x in range(8, 24):
        drop = 1 + abs(16 - x) // 5
        for y in range(6, 6 + drop):
            j = rng.randint(-8, 8)
            d.point((x, y), fill=(104 + j, 100 + j, 106 + j, 255))
    # Glowing frontier portal in the archway (amber gradient rings).
    for y in range(7, 32):
        for x in range(8, 24):
            dx, dy = (x - 15.5) / 8.0, (y - 19) / 13.0
            dist = (dx * dx + dy * dy) ** 0.5
            if dist < 1.0:
                t = 1.0 - dist
                r = int(250 * t + 60)
                g = int(180 * t + 30)
                b = int(60 * t)
                d.point((x, y), fill=(min(255, r), min(255, g), b, 255))
    # Bright swirl core.
    for _ in range(18):
        x = rng.randint(11, 20)
        y = rng.randint(14, 26)
        d.point((x, y), fill=(255, 235, 170, 255))
    # Iron studs on the pillars.
    for cx in (4, 26):
        for cy in (10, 18, 26):
            d.rectangle([cx, cy, cx + 1, cy + 1], fill=(60, 58, 64, 255))
    save(im, STRUCT_TEX, "craftler_frontier_gate")


def gravestone():
    """Weathered grey headstone with a RIP carving, on a dirt mound."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(3103)

    # Transparent background (node uses simple/alpha-friendly tile).
    im.putalpha(255)
    # Dirt/grass ground strip at the bottom.
    for x in range(32):
        d.line([(x, 27), (x, 31)], fill=(84 + rng.randint(-6, 6),
                                          58 + rng.randint(-4, 4), 36, 255))
    # Stone slab (rounded top).
    for y in range(6, 28):
        half = 9 if y >= 10 else int((1 + ((y - 6) / 4.0)) * 9)
        cx = 16
        for x in range(cx - half, cx + half + 1):
            j = rng.randint(-7, 7)
            d.point((x, y), fill=(128 + j, 130 + j, 136 + j, 255))
    # Darker outline for contrast.
    d.arc([7, 5, 25, 23], start=180, end=360, fill=(76, 78, 84, 255))
    d.line([(7, 14), (7, 27)], fill=(76, 78, 84, 255))
    d.line([(25, 14), (25, 27)], fill=(76, 78, 84, 255))
    # RIP carving.
    for x in range(11, 21):
        d.point((x, 13), fill=(60, 62, 68, 255))
    d.line([(12, 14), (12, 19)], fill=(60, 62, 68, 255))
    d.line([(13, 14), (15, 15), (13, 17), (15, 17)], fill=(60, 62, 68, 255))
    d.line([(17, 14), (17, 19)], fill=(60, 62, 68, 255))
    d.line([(18, 14), (20, 14)], fill=(60, 62, 68, 255))
    d.line([(18, 17), (20, 17)], fill=(60, 62, 68, 255))
    # Cracks + moss.
    d.line([(21, 9), (19, 13), (21, 16)], fill=(84, 86, 92, 255))
    for _ in range(10):
        x = rng.randint(7, 25)
        d.point((x, rng.randint(22, 26)), fill=(86, 112, 62, 255))
    save(im, CORE_TEX, "craftler_gravestone")


if __name__ == "__main__":
    architect_table()
    frontier_gate()
    gravestone()