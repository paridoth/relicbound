#!/usr/bin/env python3
"""Generate 16x16 placeholder textures for the craftler_rpg mod with PIL.

Weapons, projectile bolt, loot crate tiles are drawn as simple pixel art.
Mob textures are tinted copies of the humanoid character.png UV map.
"""
import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "mods", "craftler_rpg", "textures")
CHAR_PNG = os.path.join(ROOT, "mods", "player_api", "models", "character.png")
os.makedirs(TEX, exist_ok=True)

S = 16


def blank():
    return Image.new("RGBA", (S, S), (0, 0, 0, 0))


def px(d, x, y, color):
    d.point((x, y), fill=color)


# ---------------------------------------------------------------- weapons --

def rune_blade():
    """Cyan-glowing rune sword, tip up."""
    img = blank()
    d = ImageDraw.Draw(img)
    # blade
    for y in range(2, 10):
        px(d, 8, y, (140, 230, 255, 255))
        if y < 9:
            px(d, 7, y, (220, 250, 255, 255))
            px(d, 9, y, (60, 160, 220, 255))
    # tip
    px(d, 8, 1, (230, 255, 255, 255))
    # guard
    for x in range(5, 11):
        px(d, x, 10, (200, 170, 60, 255))
    # rune glow on blade
    px(d, 8, 4, (30, 90, 200, 255))
    px(d, 8, 6, (30, 90, 200, 255))
    # grip + pommel
    for y in range(11, 14):
        px(d, 8, y, (110, 70, 40, 255))
    px(d, 8, 14, (220, 190, 90, 255))
    return img


def power_sledge():
    """Heavy sledgehammer head with wrapped handle."""
    img = blank()
    d = ImageDraw.Draw(img)
    # head block
    d.rectangle([4, 2, 12, 6], fill=(90, 95, 105, 255))
    d.rectangle([4, 2, 12, 3], fill=(150, 155, 165, 255))
    px(d, 4, 6, (60, 62, 70, 255))
    px(d, 12, 6, (60, 62, 70, 255))
    # energy seam glow
    for x in range(5, 12):
        px(d, x, 4, (255, 120, 40, 255))
    # handle
    for y in range(7, 15):
        px(d, 8, y, (120, 80, 45, 255))
        if y % 2:
            px(d, 9, y, (90, 60, 35, 255))
    return img


def scrap_rifle():
    """Rusty scrap-built rifle, pointing right."""
    img = blank()
    d = ImageDraw.Draw(img)
    # barrel
    d.rectangle([2, 7, 14, 8], fill=(105, 90, 75, 255))
    px(d, 14, 7, (160, 150, 130, 255))
    # receiver + scope blob
    d.rectangle([4, 8, 9, 10], fill=(80, 70, 60, 255))
    px(d, 6, 5, (50, 50, 55, 255))
    px(d, 7, 5, (50, 50, 55, 255))
    px(d, 6, 6, (90, 180, 220, 255))  # glowing sight dot
    # stock
    d.rectangle([2, 9, 4, 11], fill=(110, 75, 45, 255))
    px(d, 3, 11, (90, 60, 38, 255))
    # rust speckles
    for x, y in [(10, 7), (12, 8), (5, 9)]:
        px(d, x, y, (140, 80, 40, 255))
    return img


def energy_blaster():
    """Sleek futuristic blaster with violet energy cell."""
    img = blank()
    d = ImageDraw.Draw(img)
    # body
    d.rectangle([3, 6, 12, 9], fill=(60, 62, 80, 255))
    d.rectangle([3, 6, 12, 7], fill=(85, 88, 110, 255))
    # muzzle
    d.rectangle([12, 7, 14, 8], fill=(40, 42, 55, 255))
    px(d, 13, 7, (180, 90, 255, 255))
    # energy cell glow
    d.rectangle([6, 8, 9, 9], fill=(150, 70, 240, 255))
    px(d, 7, 8, (230, 180, 255, 255))
    # grip
    d.rectangle([5, 10, 7, 13], fill=(45, 46, 60, 255))
    return img


def arcane_staff():
    """Wooden staff topped with a glowing gem."""
    img = blank()
    d = ImageDraw.Draw(img)
    # shaft (diagonal-ish vertical)
    for y in range(5, 15):
        px(d, 8, y, (105, 72, 42, 255))
        px(d, 9, y, (80, 55, 32, 255))
    # prongs
    px(d, 7, 4, (105, 72, 42, 255))
    px(d, 9, 4, (105, 72, 42, 255))
    # gem + glow
    d.rectangle([7, 1, 8, 3], fill=(120, 220, 255, 255))
    px(d, 7, 1, (220, 250, 255, 255))
    px(d, 8, 3, (60, 140, 220, 255))
    return img


# ------------------------------------------------------------------ misc --

def bolt():
    """Bright yellow-white energy dot with soft halo."""
    img = blank()
    d = ImageDraw.Draw(img)
    d.ellipse([4, 4, 11, 11], fill=(255, 220, 80, 90))
    d.ellipse([6, 6, 9, 9], fill=(255, 245, 180, 220))
    px(d, 7, 7, (255, 255, 255, 255))
    px(d, 8, 8, (255, 255, 240, 255))
    return img


def loot_crate():
    """Metal-banded wooden crate tile."""
    img = blank()
    d = ImageDraw.Draw(img)
    d.rectangle([1, 1, 14, 14], fill=(128, 92, 52, 255))
    d.rectangle([1, 1, 14, 2], fill=(160, 122, 74, 255))
    # plank seams
    for y in (5, 9, 13):
        for x in range(1, 15):
            px(d, x, y, (96, 66, 38, 255))
    # metal bands + corner rivets
    for x in (3, 12):
        for y in range(1, 15):
            px(d, x, y, (70, 72, 78, 255))
    for x, y in [(2, 2), (13, 2), (2, 13), (13, 13)]:
        px(d, x, y, (180, 182, 190, 255))
    # glowing loot seal in the middle
    d.rectangle([7, 7, 8, 8], fill=(255, 200, 60, 255))
    return img


def tinted_character(color):
    """Multiply-tint a copy of the humanoid character.png UV map."""
    base = Image.open(CHAR_PNG).convert("RGBA")
    tint = Image.new("RGBA", base.size, color + (255,))
    out = Image.new("RGBA", base.size)
    # multiply blend to keep texture detail while shifting hue
    for y in range(base.height):
        for x in range(base.width):
            r0, g0, b0, a0 = base.getpixel((x, y))
            r1, g1, b1, _ = tint.getpixel((x, y))
            out.putpixel((x, y), (r0 * r1 // 255, g0 * g1 // 255,
                                  b0 * b1 // 255, a0))
    return out


TEXTURES = {
    "craftler_rune_blade.png": rune_blade(),
    "craftler_power_sledge.png": power_sledge(),
    "craftler_scrap_rifle.png": scrap_rifle(),
    "craftler_energy_blaster.png": energy_blaster(),
    "craftler_arcane_staff.png": arcane_staff(),
    "craftler_bolt.png": bolt(),
    "craftler_loot_crate.png": loot_crate(),
    # Mob skins (character.b3d UV map, distinct hues)
    "craftler_vault_bot.png": tinted_character((120, 190, 255)),   # blue vault-tech
    "craftler_stone_guardian.png": tinted_character((150, 148, 140)),  # stone grey
    "craftler_wasteland_raider.png": tinted_character((230, 120, 70)),  # rust orange
}

for fname, img in TEXTURES.items():
    img.save(os.path.join(TEX, fname))
    print("wrote", fname)

print("done")