#!/usr/bin/env python3
"""Generate 16x16 soft-glow particle sparkle textures for Milestone 35.

Four tinted sparkles used by core.add_particlespawner bursts:
  - fx_sparkle_gold.png   (level-up celebration)
  - fx_dust_orange.png    (Power Slam dust)
  - fx_burst_cyan.png     (EMP Pulse shockwave)
  - fx_burst_violet.png   (Arcane Nova / dimensional rift teleport)
"""
import math
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RPG_TEX = os.path.join(ROOT, "mods", "craftler_rpg", "textures")
DIM_TEX = os.path.join(ROOT, "mods", "craftler_dimensions", "textures")


def sparkle(rgb):
    """16x16 RGBA radial glow: bright core fading to transparent."""
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    px = im.load()
    cx = cy = 7.5
    for y in range(16):
        for x in range(16):
            d = math.hypot(x - cx, y - cy)
            if d > 7.5:
                continue
            # alpha falls off quadratically from the core
            a = max(0, int(255 * (1 - (d / 7.5) ** 1.6)))
            # hot white-ish center for sparkle glint
            boost = max(0, 1 - d / 3.0)
            r = min(255, int(rgb[0] + (255 - rgb[0]) * boost))
            g = min(255, int(rgb[1] + (255 - rgb[1]) * boost))
            b = min(255, int(rgb[2] + (255 - rgb[2]) * boost))
            px[x, y] = (r, g, b, a)
    return im


SPARKLES = {
    "fx_sparkle_gold.png": (255, 214, 64),
    "fx_dust_orange.png": (235, 140, 55),
    "fx_burst_cyan.png": (64, 224, 255),
    "fx_burst_violet.png": (190, 90, 255),
}

for name, rgb in SPARKLES.items():
    im = sparkle(rgb)
    for folder in (RPG_TEX, DIM_TEX):
        im.save(os.path.join(folder, name))
        print("wrote", os.path.relpath(os.path.join(folder, name), ROOT))