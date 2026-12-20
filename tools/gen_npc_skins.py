#!/usr/bin/env python3
"""Generate 6 distinct NPC skin variants for Relicbound (Milestone 17).

Reads mods/craftler_npc/textures/character.png (base 64x32 UV layout) and
paints clothing overlays onto copies of it, producing:

  - npc_skin_scavenger.png  (leather coat + goggles accent)
  - npc_skin_vault.png      (blue/gold vault jumpsuit)
  - npc_skin_acolyte.png    (dark hooded robe + cyan rune trim)
  - npc_skin_knight.png     (steel plate + crimson tabard)
  - npc_skin_tinker.png     (apron + brass visor)
  - npc_skin_wanderer.png   (weathered poncho + scarf)

Run from the project root:  python3 tools/gen_npc_skins.py
"""
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX_DIR = os.path.join(ROOT, "mods", "craftler_npc", "textures")
BASE_TEX = os.path.join(TEX_DIR, "character.png")

# Key regions of the 64x32 character layout (x0, y0, x1, y1 inclusive-ish).
HEAD = (16, 2, 23, 7)          # head/face block
NECK = (18, 14, 44, 15)        # neck/shoulder line
TORSO = (18, 16, 44, 30)       # main torso band
LEGS = (18, 27, 44, 31)        # lower body
ARMS = ((9, 18, 13, 30), (45, 18, 49, 30))


def jitter(color, rng, amount=8):
    """Slightly vary an RGB tuple for a fabric/plate texture feel."""
    r, g, b = color[:3]
    j = lambda: max(0, min(255, rng.randint(-amount, amount)))  # noqa: E731
    return (r + j(), g + j(), b + j(), 255)


def fill_box(im, box, rng, color, shade=None):
    """Fill a rectangle with `color` (+ optional darker bottom shade row)."""
    x0, y0, x1, y1 = box
    d = ImageDraw.Draw(im)
    for y in range(y0, y1 + 1):
        c = shade if (shade and y == y1) else color
        for x in range(x0, x1 + 1):
            d.point((x, y), fill=jitter(c, rng, 6))


def outline(im, box, color):
    """Draw a 1px border around a box (trim/belts/edges)."""
    x0, y0, x1, y1 = box
    d = ImageDraw.Draw(im)
    for x in range(x0, x1 + 1):
        d.point((x, y0), fill=color)
        d.point((x, y1), fill=color)
    for y in range(y0, y1 + 1):
        d.point((x0, y), fill=color)
        d.point((x1, y), fill=color)


def speckle(im, box, rng, color, density=6):
    """Scatter accent pixels (runes, buckles, rivets)."""
    x0, y0, x1, y1 = box
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if rng.randint(1, density) == 1:
                im.putpixel((x, y), color)


def make_skin(base, name, painter, seed):
    im = base.copy()
    rng = random.Random(seed)
    painter(im, rng)
    path = os.path.join(TEX_DIR, name)
    im.save(path)
    print("wrote", os.path.relpath(path, ROOT))


# ------------------------------------------------------------- skin painters --

def scavenger(im, rng):
    # Weathered brown leather coat over the torso.
    fill_box(im, TORSO, rng, (96, 62, 34), shade=(70, 44, 24))
    for a in ARMS:
        fill_box(im, a, rng, (84, 54, 30))
    # Coat lapel V + belt.
    d = ImageDraw.Draw(im)
    cx = (TORSO[0] + TORSO[2]) // 2
    for i in range(4):
        d.point((cx - i, TORSO[1] + i), fill=(58, 36, 20))
        d.point((cx + i, TORSO[1] + i), fill=(58, 36, 20))
    d.line([(TORSO[0], TORSO[3]), (TORSO[2], TORSO[3])], fill=(40, 26, 15))
    d.point(((TORSO[0] + TORSO[2]) // 2, TORSO[3]), fill=(190, 170, 90))
    # Amber goggle accent across the eyes.
    gx0, gy0, gx1, _ = HEAD
    d.line([(gx0, gy0 + 2), (gx1, gy0 + 2)], fill=(60, 45, 25))
    for x in (gx0 + 2, gx0 + 5):
        d.point((x, gy0 + 2), fill=(235, 180, 60))
        d.point((x, gy0 + 1), fill=(150, 110, 40))


def vault(im, rng):
    # Blue jumpsuit with gold trim.
    blue = (38, 58, 132)
    gold = (214, 176, 66)
    fill_box(im, TORSO, rng, blue, shade=(28, 42, 100))
    fill_box(im, LEGS, rng, (32, 48, 110))
    for a in ARMS:
        fill_box(im, a, rng, (34, 52, 118))
    outline(im, NECK, gold)
    cx = (TORSO[0] + TORSO[2]) // 2
    # Gold zipper stripe and belt buckle.
    d = ImageDraw.Draw(im)
    d.line([(cx, TORSO[1]), (cx, TORSO[3])], fill=gold)
    d.line([(TORSO[0], TORSO[3]), (TORSO[2], TORSO[3])], fill=gold)
    speckle(im, (cx - 2, TORSO[1] + 4, cx + 2, TORSO[1] + 6), rng, gold, density=2)


def acolyte(im, rng):
    # Dark hooded robe with cyan rune trim.
    dark = (34, 30, 44)
    cyan = (70, 220, 220)
    fill_box(im, HEAD, rng, (26, 22, 34))          # hood shadow over head
    fill_box(im, TORSO, rng, dark, shade=(22, 19, 30))
    fill_box(im, LEGS, rng, (28, 24, 36))
    for a in ARMS:
        fill_box(im, a, rng, (30, 26, 40))
    d = ImageDraw.Draw(im)
    # Hood rim + robe hem rune trim.
    outline(im, NECK, (44, 40, 58))
    d.line([(TORSO[0], LEGS[1]), (TORSO[2], LEGS[1])], fill=(44, 60, 90))
    speckle(im, (TORSO[0] + 2, LEGS[3] - 1, TORSO[2] - 2, LEGS[3]), rng, cyan, density=7)
    d.point(((TORSO[0] + TORSO[2]) // 2, TORSO[1] + 5), fill=cyan)
    d.point(((TORSO[0] + TORSO[2]) // 2 + 1, TORSO[1] + 6), fill=cyan)


def knight(im, rng):
    # Steel plate + crimson tabard.
    steel = (150, 154, 162)
    steel_dark = (108, 112, 120)
    crimson = (158, 30, 34)
    fill_box(im, TORSO, rng, steel, shade=steel_dark)
    for a in ARMS:
        fill_box(im, a, rng, (132, 136, 144))       # pauldrons/bracers
    fill_box(im, LEGS, rng, steel_dark)
    # Crimson tabard hanging down the front.
    cx = (TORSO[0] + TORSO[2]) // 2
    fill_box(im, (cx - 4, TORSO[1] + 1, cx + 4, 31), rng, crimson)
    d = ImageDraw.Draw(im)
    d.line([(TORSO[0], TORSO[3]), (TORSO[2], TORSO[3])], fill=(90, 92, 98))
    # Helmet visor slit.
    gx0, gy0, gx1, _ = HEAD
    d.line([(gx0 + 1, gy0 + 2), (gx1 - 1, gy0 + 2)], fill=(40, 42, 48))
    speckle(im, (TORSO[0] + 1, TORSO[1], TORSO[2] - 1, TORSO[3]), rng,
            (200, 204, 212), density=10)            # rivets


def tinker(im, rng):
    # Leather apron + brass visor.
    fill_box(im, TORSO, rng, (72, 76, 88), shade=(56, 60, 70))   # shirt
    for a in ARMS:
        fill_box(im, a, rng, (66, 70, 82))
    apron = (140, 106, 66)
    cx = (TORSO[0] + TORSO[2]) // 2
    fill_box(im, (cx - 5, NECK[1] + 1, cx + 5, 31), rng, apron)  # apron bib+skirt
    d = ImageDraw.Draw(im)
    d.line([(cx - 5, TORSO[1]), (cx + 5, TORSO[1])], fill=(104, 78, 48))
    speckle(im, (cx - 3, TORSO[2], cx + 3, TORSO[3]), rng, (96, 70, 42), density=5)
    # Brass visor goggles on the head.
    gx0, gy0, gx1, _ = HEAD
    d.line([(gx0, gy0 + 2), (gx1, gy0 + 2)], fill=(186, 144, 60))
    for x in (gx0 + 2, gx0 + 5):
        d.point((x, gy0 + 2), fill=(240, 200, 90))


def wanderer(im, rng):
    # Weathered poncho + scarf.
    olive = (94, 88, 60)
    fill_box(im, TORSO, rng, olive, shade=(74, 68, 46))
    # Poncho shoulders drape wider than the torso.
    fill_box(im, (TORSO[0] - 5, NECK[1], TORSO[2] + 5, NECK[1] + 3), rng, olive)
    for a in ARMS:
        fill_box(im, a, rng, (80, 74, 52))
    fill_box(im, LEGS, rng, (60, 52, 40))
    # Red scarf around the neck.
    d = ImageDraw.Draw(im)
    scarf = (150, 52, 44)
    d.line([(NECK[0], NECK[1] + 1), (NECK[2], NECK[1] + 1)], fill=scarf)
    d.point((NECK[0] + 6, NECK[1] + 2), fill=(130, 44, 38))
    # Weathering speckles.
    speckle(im, TORSO, rng, (70, 64, 44), density=9)


def main():
    base = Image.open(BASE_TEX).convert("RGBA")
    if base.size != (64, 32):
        raise SystemExit(f"unexpected character.png size: {base.size}")

    make_skin(base, "npc_skin_scavenger.png", scavenger, seed=1701)
    make_skin(base, "npc_skin_vault.png", vault, seed=1702)
    make_skin(base, "npc_skin_acolyte.png", acolyte, seed=1703)
    make_skin(base, "npc_skin_knight.png", knight, seed=1704)
    make_skin(base, "npc_skin_tinker.png", tinker, seed=1705)
    make_skin(base, "npc_skin_wanderer.png", wanderer, seed=1706)


if __name__ == "__main__":
    main()