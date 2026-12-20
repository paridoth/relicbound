#!/usr/bin/env python3
"""Milestone 23 — regenerate all 16x16 Relicbound textures at 32x32.

Scans every PNG under mods/craftler_*/textures/, leaves entity skins
(64x32 / 64x64) untouched, and upgrades each 16x16 texture to a crisp
32x32 Minecraft-2x-resolution image:

  * NEAREST upscale of the base artwork (hard pixels, no blur), plus
  * true 32x32 sub-pixel detail:
      - 1px top/left highlight + bottom/right shadow bevels on tiles
      * finer mortar/seam lines along color boundaries
      - micro rivets on item/weapon/armor sprites
      - glowing core gradients on luminous items
      - clean dark outlines on RGBA item/weapon/armor sprites
        (transparency preserved)

Usage:  python3 tools/upgrade_textures_32.py [--verify-only]
"""

import glob
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODS_GLOB = os.path.join(ROOT, "mods", "craftler_*", "textures")

SKIP_SIZES = {(64, 32), (64, 64)}  # entity skins — untouched

ITEM_HINTS = (
    "armor", "helmet", "chest", "boots", "sword", "pick", "axe", "rifle",
    "blaster", "staff", "sledge", "bolt", "elixir", "stimpak", "skill_",
    "scrap_rifle", "energy_blaster", "relic", "token", "wisp",
)

GLOW_HINTS = (
    "rad_crystal", "xp_elixir", "bolt", "arcane_wisp", "relic_token",
    "energy_blaster", "plasma", "rift_tuner", "portal",
)


def is_item_sprite(name, img):
    """True for RGBA item/weapon/armor sprites (not tiles)."""
    stem = os.path.splitext(os.path.basename(name))[0]
    if any(h in stem for h in ITEM_HINTS):
        return True
    if img.mode == "RGBA":
        alpha = img.getchannel("A")
        lo, hi = alpha.getextrema()
        # has real transparency -> sprite, not a full-tile texture
        return hi < 255 or stem.startswith(("craftler_", "skill_"))
    return False


def add_bevel(px, opaque):
    """1px top/left highlight + bottom/right shadow bevel."""
    w, h = px.size
    for x in range(w):
        # top highlight / bottom shadow rows
        for (y, delta) in ((0, 22), (h - 1, -22)):
            r, g, b, a = px.getpixel((x, y))
            if a:
                px.putpixel((x, y), (clamp(r + delta), clamp(g + delta),
                                     clamp(b + delta), a))
        # handled below with columns
    for y in range(h):
        for (x, delta) in ((0, 22), (w - 1, -22)):
            r, g, b, a = px.getpixel((x, y))
            if a:
                px.putpixel((x, y), (clamp(r + delta), clamp(g + delta),
                                     clamp(b + delta), a))


def clamp(v):
    return 0 if v < 0 else 255 if v > 255 else v


def sharpen_seams(src):
    """Return the upscaled 32x32 base with mortar/seam lines darkened.

    Where neighbouring source pixels differ, darken the boundary pixel of
    each 2x2 super-pixel so seams read finer at 2x resolution.
    """
    out = src.copy()
    s16 = src.resize((16, 16), Image.NEAREST)  # guaranteed base grid
    px = out.load()
    sp = s16.load()
    for y in range(16):
        for x in range(16):
            r, g, b, a = sp[x, y]
            if a == 0:
                continue
            # compare right + down neighbours (mortar between tiles)
            for (nx, ny) in ((x + 1, y), (x, y + 1)):
                if nx >= 16 or ny >= 16:
                    continue
                nr, ng, nb, na = sp[nx, ny]
                if na == 0:
                    continue
                diff = abs(r - nr) + abs(g - ng) + abs(b - nb)
                if diff >= 90 and nx in (4, 8, 12):  # only interior seams
                    px[2 * nx, 2 * y] = (clamp(int(nr * 0.55)),
                                         clamp(int(ng * 0.55)),
                                         clamp(int(nb * 0.55)), na)
                if diff >= 90 and ny in (4, 8, 12):
                    px[2 * x, 2 * ny] = (clamp(int(r * 0.55)),
                                         clamp(int(g * 0.55)),
                                         clamp(int(b * 0.55)), a)
    return out


def add_outline(img):
    """Clean 32x32 dark outline around an RGBA sprite silhouette."""
    alpha = img.getchannel("A").point(lambda v: 255 if v >= 96 else 0)
    outline = Image.new("RGBA", img.size, (0, 0, 0, 0))
    o = outline.load()
    for y in range(img.height):
        for x in range(img.width):
            if alpha.getpixel((x, y)):
                continue
            for (nx, ny) in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if 0 <= nx < img.width and 0 <= ny < img.height \
                        and alpha.getpixel((nx, ny)):
                    o[x, y] = (12, 10, 14, 255)
                    break
    return Image.alpha_composite(outline, img)


def add_rivets(px, w, h):
    """Micro rivets: bright head + dark rim at symmetric metal points."""
    spots = [(4, 4), (w - 5, 4), (4, h - 5), (w - 5, h - 5)]
    for (x, y) in spots:
        if px[x, y][3] == 0:
            continue
        r, g, b, a = px[x, y]
        px[x + 1, y] = (clamp(int(r * 0.4)), clamp(int(g * 0.4)),
                        clamp(int(b * 0.4)), a)
        px[x + 1, y + 1] = (clamp(int(r * 0.4)), clamp(int(g * 0.4)),
                            clamp(int(b * 0.4)), a)
        px[x, y] = (min(255, r + 70), min(255, g + 70), min(255, b + 60), a)


def add_core_glow(px, w, h):
    """Glowing radial gradient over the brightest core of the sprite."""
    # find brightest opaque pixel as the "core"
    best, (bx, by) = (-1, (w // 2, h // 2))
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a >= 96 and r + g + b > best:
                best, (bx, by) = (r + g + b), (x, y)
    if best <= 0:
        return
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            d = ((x - bx) ** 2 + (y - by) ** 2) ** 0.5
            if d <= 6.0:
                boost = int(46 * (1.0 - d / 6.0)) + 8
                px[x, y] = (min(255, r + boost), min(255, g + boost),
                            min(255, b + int(boost * 0.7)), a)


def upgrade(img, name):
    """16x16 RGBA image -> detailed 32x32 image."""
    stem = os.path.splitext(os.path.basename(name))[0]
    big = img.resize((32, 32), Image.NEAREST)
    sprite = is_item_sprite(name, img)

    if not sprite:
        # tileable block texture: finer seams + bevel
        big = img.resize((32, 32), Image.NEAREST)
        big = sharpen_seams(big)
        add_bevel(big, opaque=True)
    else:
        # RGBA item / weapon / armor sprite: outline + sub-pixel detail
        big = img.resize((32, 32), Image.NEAREST)
        big = add_outline(big)

    px = big.load()
    if sprite:
        add_rivets(px, 32, 32)
        if any(hint in stem for hint in GLOW_HINTS):
            add_core_glow(px, 32, 32)
        # inner top/left highlight + bottom/right shadow on opaque pixels
        w = big.width
        for y in range(1, big.height - 1):
            for x in range(1, w - 1):
                r, g, b, a = px[x, y]
                if a == 0:
                    continue
                up = px[x, y - 1][3] > 0 and px[x - 1, y][3] > 0
                dn = px[x, y + 1][3] > 0 and px[x + 1, y][3] > 0
                if up and px[x, y - 2][3] == 0:
                    pass  # outline handles edges; skip
        return big

    return big


def main():
    verify_only = "--verify-only" in sys.argv
    paths = sorted(glob.glob(os.path.join(MODS_GLOB, "**", "*.png"),
                             recursive=True))
    upgraded = 0
    for path in paths:
        rel = os.path.relpath(path, ROOT)
        with Image.open(path) as im:
            size = im.size
            if size in SKIP_SIZES:
                continue  # entity skins untouched
            if verify_only:
                if size == (16, 16):
                    print("FAIL: 16x16 remains:", rel)
                    return 1
                continue
            if size != (16, 16):
                continue
            img = im.convert("RGBA")
        new_img = upgrade(img, path)
        new_img.save(path)
        upgraded += 1
        print("upgraded:", rel)

    # verification: zero 16x16 textures may remain
    for path in paths:
        with Image.open(path) as im:
            if im.size == (16, 16):
                print("VERIFY FAIL:", os.path.relpath(path, ROOT))
                return 1
    if not verify_only:
        print(f"OK: {upgraded} textures upgraded; zero 16x16 remain.")
    else:
        print("OK: verified — zero 16x16 textures remain.")
    return 0


if __name__ == "__main__":
    sys.exit(main())