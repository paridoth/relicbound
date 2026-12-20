#!/usr/bin/env python3
"""Generate 32x32 textures for Milestone 33: Rune socketing + Vault keycard."""
import math
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RPG_TEX = os.path.join(ROOT, "mods", "craftler_rpg", "textures")
STRUCT_TEX = os.path.join(ROOT, "mods", "craftler_structures", "textures")


def new_img():
    return Image.new("RGBA", (32, 32), (0, 0, 0, 0))


def save(im, folder, name):
    im.save(os.path.join(folder, name + ".png"))
    print("wrote", os.path.relpath(os.path.join(folder, name + ".png"), ROOT))


def rune(base, glow, glyph, name):
    """Rune stone tablet: dark slate slab with a glowing carved glyph."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Slate tablet with chipped corners.
    d.polygon([(4, 2), (28, 1), (30, 6), (30, 27), (27, 30), (5, 31),
               (2, 26), (1, 7)], fill=(52, 50, 58, 255))
    d.polygon([(5, 4), (27, 3), (28, 7), (28, 26), (26, 28), (6, 29),
               (4, 25), (3, 8)], fill=(70, 68, 78, 255))
    # Inner rune glow halo.
    d.ellipse([7, 7, 24, 24], fill=glow + (60,))
    glyph(d)
    # Faint outer shine.
    d.arc([1, 1, 30, 30], 200, 280, fill=(200, 205, 215, 90))
    save(im, RPG_TEX, name)


def vampiric_glyph(d):
    # Blood-drop sigil: teardrop with two fang drips.
    red = (200, 30, 40, 255)
    d.polygon([(16, 8), (22, 17), (21, 22), (16, 24), (11, 22), (10, 17)],
              fill=red)
    d.polygon([(13, 21), (14, 26), (15, 21)], fill=(160, 20, 30, 255))
    d.polygon([(18, 21), (19, 25), (20, 21)], fill=(160, 20, 30, 255))
    d.point((14, 15), fill=(255, 150, 150, 255))


def shock_glyph(d):
    # Lightning bolt zig-zag.
    yellow = (255, 230, 80, 255)
    d.polygon([(17, 6), (11, 17), (15, 17), (13, 26), (21, 14), (16, 14),
               (19, 6)], fill=yellow)


def frost_glyph(d):
    # Six-spoke snowflake.
    ice = (160, 225, 255, 255)
    cx, cy = 16, 16
    for a in range(0, 360, 60):
        rad = math.radians(a)
        x2 = cx + math.cos(rad) * 8
        y2 = cy + math.sin(rad) * 8
        d.line([(cx, cy), (x2, y2)], fill=ice, width=2)
        # Small barb on each arm.
        bx = cx + math.cos(rad) * 5
        by = cy + math.sin(rad) * 5
        for da in (-40, 40):
            r2 = math.radians(a + da)
            d.line([(bx, by), (bx + math.cos(r2) * 2.5,
                                by + math.sin(r2) * 2.5)], fill=ice, width=1)
    d.ellipse([cx - 2, cy - 2, cx + 2, cy + 2], fill=(230, 248, 255, 255))


def arcane_glyph(d):
    # Aether eye/portal: ring with vertical pupil and orbiting sparkles.
    purple = (190, 110, 255, 255)
    d.ellipse([8, 10, 24, 22], outline=purple, width=2)
    d.ellipse([14, 12, 18, 20], fill=(240, 200, 255, 255))
    d.point((6, 7), fill=(255, 255, 255, 255))
    d.point((26, 24), fill=(255, 255, 255, 255))


def keycard():
    """Gold-trimmed vault access card with mag stripe and chip."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Card body.
    d.rounded_rectangle([3, 7, 28, 25], radius=3, fill=(38, 44, 56, 255),
                        outline=(212, 175, 55, 255))
    # Magnetic stripe.
    d.rectangle([4, 10, 27, 13], fill=(16, 18, 22, 255))
    # Gold chip.
    d.rounded_rectangle([7, 16, 14, 22], radius=1, fill=(212, 175, 55, 255))
    d.line([(7, 19), (14, 19)], fill=(140, 110, 30, 255))
    # Key glyph.
    d.ellipse([18, 16, 23, 21], outline=(230, 235, 240, 255), width=1)
    d.line([(23, 19), (27, 19)], fill=(230, 235, 240, 255))
    # Corner shine.
    d.line([(5, 8), (12, 8)], fill=(255, 255, 255, 70))
    save(im, RPG_TEX, "craftler_keycard")


def sealed_door():
    """Heavy blast-door tile: riveted steel with glowing seal band."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Steel plating gradient bands.
    for y in range(32):
        shade = 8 * math.sin(y / 5.0)
        d.line([(0, y), (31, y)], fill=(int(88 + shade), int(92 + shade),
                                        int(100 + shade), 255))
    # Frame + center seam.
    d.rectangle([0, 0, 31, 31], outline=(44, 46, 52, 255))
    d.line([(15, 0), (15, 31)], fill=(52, 54, 60, 255))
    # Rivets along edges.
    for rx, ry in ((2, 2), (29, 2), (2, 29), (29, 29), (2, 16), (29, 16)):
        d.rectangle([rx - 1, ry - 1, rx + 1, ry + 1], fill=(150, 152, 158))
    # Glowing amber seal band across the middle.
    d.rectangle([3, 14, 28, 17], fill=(196, 148, 60, 255))
    d.line([(3, 15), (28, 15)], fill=(255, 220, 130, 255))
    # Keycard reader slot.
    d.rectangle([21, 6, 27, 11], outline=(30, 32, 38, 255))
    d.line([(22, 9), (26, 9)], fill=(120, 220, 120, 255))
    save(im, STRUCT_TEX, "craftler_sealed_door")


if __name__ == "__main__":
    rune(None, (255, 80, 80), vampiric_glyph, "rune_vampiric")
    rune(None, (255, 230, 120), shock_glyph, "rune_shock")
    rune(None, (120, 200, 255), frost_glyph, "rune_frost")
    rune(None, (190, 120, 255), arcane_glyph, "rune_arcane")
    keycard()
    sealed_door()