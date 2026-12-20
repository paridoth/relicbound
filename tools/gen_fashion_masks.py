#!/usr/bin/env python3
"""Generate fashion textures for Relicbound (Milestone 28).

Produces, under mods/craftler_fashion/textures/:

  - fashion_wall.png    32x32 node texture (wardrobe/mannequin design wall)
  - fashion_shirt.png   64x32 RGBA UV overlay mask: torso + sleeves
  - fashion_pants.png   64x32 RGBA UV overlay mask: legs
  - fashion_visor.png   64x32 RGBA UV overlay mask: hat/headband/visor band

Masks are white where the character.b3d UV region maps, transparent elsewhere,
so init.lua can layer them with ^[multiply:<hex>] for player recoloring.

Run from the project root:  python3 tools/gen_fashion_masks.py
"""
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX_DIR = os.path.join(ROOT, "mods", "craftler_fashion", "textures")

# Key regions of the 64x32 character layout (shared with gen_npc_skins.py).
HEAD = (16, 2, 23, 7)          # head/face block
TORSO = (18, 16, 44, 30)       # main torso band
LEGS = (18, 27, 44, 31)        # lower body
ARMS = ((9, 18, 13, 30), (45, 18, 49, 30))


def save(im, name):
    path = os.path.join(TEX_DIR, name)
    im.save(path)
    print("wrote", os.path.relpath(path, ROOT))


# ------------------------------------------------------------- node texture --

def make_wall():
    """32x32 stylish wardrobe wall: wood frame, rails, two mannequins."""
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Wood backdrop panel.
    d.rectangle([0, 0, 31, 31], fill=(96, 64, 38))
    for y in range(32):
        if y % 8 == 0:
            d.line([(0, y), (31, y)], fill=(78, 50, 28))
    # Frame border.
    d.rectangle([0, 0, 31, 31], outline=(56, 36, 20))
    d.rectangle([1, 1, 30, 30], outline=(120, 84, 52))

    # Hanging rail.
    d.line([(3, 5), (28, 5)], fill=(176, 180, 188))
    d.point((3, 5), fill=(120, 124, 132))
    d.point((28, 5), fill=(120, 124, 132))

    def mannequin(cx, shirt, pants, accent):
        # Hanger hook + bar.
        d.line([(cx, 5), (cx, 7)], fill=(150, 154, 162))
        d.line([(cx - 3, 8), (cx + 3, 8)], fill=(150, 154, 162))
        # Head.
        d.rectangle([cx - 1, 9, cx + 1, 11], fill=(214, 196, 172))
        # Shirt/torso.
        d.rectangle([cx - 3, 12, cx + 3, 18], fill=shirt)
        d.point((cx - 3, 18), fill=tuple(max(0, c - 40) for c in shirt[:3]))
        # Sleeves.
        d.point((cx - 4, 12), fill=shirt)
        d.point((cx + 4, 12), fill=shirt)
        # Belt line.
        d.line([(cx - 3, 19), (cx + 3, 19)], fill=(60, 52, 44))
        # Pants.
        d.rectangle([cx - 2, 20, cx + 2, 26], fill=pants)
        d.line([(cx, 21), (cx, 26)], fill=tuple(max(0, c - 30) for c in pants[:3]))
        # Legs gap + feet.
        d.point((cx, 27), fill=(96, 64, 38))
        d.rectangle([cx - 2, 28, cx - 1, 28], fill=(50, 44, 40))
        d.rectangle([cx + 1, 28, cx + 2, 28], fill=(50, 44, 40))
        # Accent stitch.
        d.point((cx, 13), fill=accent)

    mannequin(9, (192, 57, 43), (41, 128, 185), (241, 196, 15))
    mannequin(22, (39, 174, 96), (44, 62, 80), (236, 240, 241))

    # Small swatch rack on the right wall edge.
    for i, c in enumerate([(241, 196, 15), (142, 68, 173), (236, 240, 241)]):
        d.rectangle([27 + 0, 12 + i * 3, 29, 13 + i * 3], fill=c)

    save(im, "fashion_wall.png")


# ------------------------------------------------------------------- masks --

def make_mask(name, boxes=(), lines=()):
    """64x32 RGBA mask: opaque white inside boxes/lines, transparent elsewhere."""
    im = Image.new("RGBA", (64, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for box in boxes:
        x0, y0, x1, y1 = box
        d.rectangle([x0, y0, x1, y1], fill=(255, 255, 255, 255))
    for pts in lines:
        d.line(pts, fill=(255, 255, 255, 255))
    save(im, name)


def main():
    os.makedirs(TEX_DIR, exist_ok=True)

    make_wall()

    # Shirt: torso + both arm/sleeve UV strips.
    make_mask("fashion_shirt.png", boxes=[TORSO] + list(ARMS))
    # Pants: legs UV region only.
    make_mask("fashion_pants.png", boxes=[LEGS])
    # Visor/headband: hat crown (top head rows) + eye-band visor line.
    gx0, gy0, gx1, _ = HEAD
    make_mask("fashion_visor.png",
              boxes=[(gx0, gy0, gx1, gy0 + 1)],   # hat/headband band
              lines=[[(gx0, gy0 + 2), (gx1, gy0 + 2)]])  # visor across the eyes


if __name__ == "__main__":
    main()