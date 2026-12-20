#!/usr/bin/env python3
"""Generate 32x32 pixel-art textures for craftler_tycoon (Milestone 30).

Writes into mods/craftler_tycoon/textures/: tycoon_extractor.png,
obby_checkpoint.png, obby_jump.png, obby_speed.png, obby_finish.png.
"""
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "mods", "craftler_tycoon", "textures")
os.makedirs(TEX, exist_ok=True)


def new_img(mode="RGBA"):
    return Image.new(mode, (32, 32), (0, 0, 0, 0))


def save(im, name):
    im.save(os.path.join(TEX, name + ".png"))
    print("wrote", "textures/" + name + ".png")


def rect(d, x0, y0, x1, y1, c):
    d.rectangle((x0, y0, x1, y1), fill=c)


def px(d, x, y, c):
    d.point((x, y), fill=c)


# ---------------------------------------------------------------------------
def extractor():
    """Workshop Tycoon Extractor: riveted machine face with drill + gauge."""
    im = new_img("RGB")
    d = ImageDraw.Draw(im)
    rng = random.Random(3010)
    metal = (96, 104, 116)
    dark = (62, 68, 78)
    light = (140, 150, 162)
    amber = (250, 190, 60)
    # Machine body.
    rect(d, 2, 4, 29, 29, metal)
    rect(d, 2, 4, 29, 6, light)
    rect(d, 2, 26, 29, 29, dark)
    # Rivets.
    for x in (4, 27):
        for y in (8, 16, 24):
            px(d, x, y, light); px(d, x + 1, y + 1, dark)
    # Pressure gauge.
    d.ellipse((5, 9, 13, 17), fill=(30, 32, 38))
    d.ellipse((6, 10, 12, 16), fill=(200, 205, 210))
    d.line((9, 13, 11, 11), fill=(200, 60, 40))
    # Amber output lamp.
    rect(d, 17, 10, 22, 15, dark)
    rect(d, 18, 11, 21, 14, amber)
    px(d, 19, 12, (255, 235, 160))
    # Drill cone.
    for i in range(6):
        w = 8 - i
        rect(d, 12 + i // 2, 17 + i * 2, 19 - i // 2, 19 + i * 2, light if i % 2 else dark)
    # Grime speckle.
    for _ in range(18):
        x, y = rng.randrange(3, 29), rng.randrange(7, 26)
        px(d, x, y, (80, 86, 96))
    save(im, "tycoon_extractor")


def checkpoint():
    """Obby checkpoint: green flag pole on a plate."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Plate base.
    rect(d, 4, 26, 27, 30, (90, 94, 102))
    rect(d, 4, 26, 27, 27, (130, 134, 142))
    # Pole.
    rect(d, 8, 3, 9, 26, (170, 174, 182))
    px(d, 8, 2, (250, 250, 250)); px(d, 9, 2, (250, 250, 250))
    # Green pennant.
    d.polygon([(10, 4), (24, 8), (10, 12)], fill=(70, 210, 90))
    d.polygon([(10, 6), (18, 8), (10, 10)], fill=(140, 240, 150))
    # Glow dots along plate.
    for x in (6, 13, 20, 25):
        px(d, x, 28, (150, 255, 170))
    save(im, "obby_checkpoint")


def jump():
    """Bounce pad: spring coil with up arrow."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Base plate.
    rect(d, 3, 24, 28, 30, (70, 74, 84))
    rect(d, 3, 24, 28, 25, (110, 116, 126))
    # Spring coil.
    for y in range(16, 24, 3):
        rect(d, 9, y, 22, y + 1, (150, 158, 170))
        px(d, 9, y, (100, 106, 116)); px(d, 22, y, (100, 106, 116))
    # Top pad.
    rect(d, 6, 12, 25, 16, (240, 170, 60))
    rect(d, 6, 12, 25, 13, (255, 215, 120))
    # Up arrow.
    d.polygon([(15, 3), (21, 9), (17, 9), (17, 11), (14, 11), (14, 9), (10, 9)],
              fill=(120, 240, 250))
    save(im, "obby_jump")


def speed():
    """Speed boost pad: cyan chevrons racing right."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Dark track.
    rect(d, 0, 6, 31, 25, (40, 44, 56))
    rect(d, 0, 6, 31, 7, (70, 76, 92))
    rect(d, 0, 24, 31, 25, (70, 76, 92))
    # Chevrons.
    cyan = (80, 220, 250)
    bright = (170, 245, 255)
    for x0 in (2, 13, 24):
        d.polygon([(x0, 9), (x0 + 6, 15), (x0, 21)], fill=cyan)
        d.polygon([(x0 + 2, 12), (x0 + 5, 15), (x0 + 2, 18)], fill=bright)
    # Speed lines.
    for y in (10, 15, 20):
        d.line((0, y, 2, y), fill=(140, 240, 255))
    save(im, "obby_speed")


def finish():
    """Finish line: checkered banner over gold posts."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Posts.
    rect(d, 3, 6, 5, 30, (190, 160, 70))
    rect(d, 26, 6, 28, 30, (190, 160, 70))
    px(d, 4, 5, (240, 220, 120)); px(d, 27, 5, (240, 220, 120))
    # Checkered banner.
    for cy in range(8, 20, 3):
        for cx in range(6, 26, 3):
            c = (20, 20, 24) if ((cx + cy) // 3) % 2 == 0 else (235, 235, 240)
            rect(d, cx, cy, min(cx + 2, 25), min(cy + 2, 19), c)
    # FINISH ribbon.
    rect(d, 8, 21, 23, 25, (200, 60, 60))
    for x in range(9, 23, 3):
        px(d, x, 23, (255, 230, 230))
    save(im, "obby_finish")


if __name__ == "__main__":
    extractor()
    checkpoint()
    jump()
    speed()
    finish()