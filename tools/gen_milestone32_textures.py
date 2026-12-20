#!/usr/bin/env python3
"""Generate 32x32 textures for Milestone 32: the Sanctuary Auto-Stash Vault."""
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE_TEX = os.path.join(ROOT, "mods", "craftler_core", "textures")


def new_img():
    return Image.new("RGBA", (32, 32))


def save(im, name):
    im.save(os.path.join(CORE_TEX, name + ".png"))
    print("wrote", os.path.relpath(os.path.join(CORE_TEX, name + ".png"), ROOT))


def stash_vault():
    """A heavy rusted-iron safe/vault chest: riveted steel plate, brass dial."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(3201)
    # Steel body with subtle vertical brushed-metal noise.
    for y in range(32):
        for x in range(32):
            j = rng.randint(-5, 5)
            shade = -8 if (x < 2 or x > 29 or y < 2 or y > 29) else 0
            d.point((x, y), fill=(96 + j + shade, 100 + j + shade,
                                  108 + j + shade, 255))
    # Dark riveted frame.
    d.rectangle([0, 0, 31, 31], outline=(48, 50, 56, 255))
    d.rectangle([1, 1, 30, 30], outline=(70, 74, 82, 255))
    # Corner rivets.
    for rx, ry in ((3, 3), (28, 3), (3, 28), (28, 28)):
        d.rectangle([rx - 1, ry - 1, rx + 1, ry + 1], fill=(150, 152, 158, 255))
    # Recessed door panel.
    d.rectangle([5, 5, 26, 26], outline=(58, 62, 70, 255))
    d.rectangle([6, 6, 25, 25], outline=(126, 130, 138, 255))
    # Brass combination dial with pointer.
    d.ellipse([12, 11, 19, 18], fill=(176, 138, 62, 255),
              outline=(120, 92, 40, 255))
    d.line([(15, 14), (15, 12)], fill=(60, 44, 20, 255))
    # Handle bar across the door.
    d.rectangle([8, 21, 23, 23], fill=(84, 86, 92, 255))
    d.rectangle([8, 21, 23, 21], fill=(140, 142, 148, 255))
    # Faint glow slit under the lid seam.
    d.line([(6, 9), (25, 9)], fill=(220, 190, 110, 120))
    save(im, "craftler_stash_vault")


if __name__ == "__main__":
    stash_vault()