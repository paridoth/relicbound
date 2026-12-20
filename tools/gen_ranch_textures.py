#!/usr/bin/env python3
"""Generate 32x32 pixel-art textures for craftler_ranch (Milestone 30).

Writes into mods/craftler_ranch/textures/: ranch_shrine.png, ranch_core.png,
ranch_bot.png, ranch_construct.png, ranch_hound.png, ranch_wisp.png.
"""
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "mods", "craftler_ranch", "textures")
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
def shrine():
    """Stone rancher pedestal with a glowing hatch arch."""
    im = new_img("RGB")
    d = ImageDraw.Draw(im)
    rng = random.Random(3001)
    stone = (128, 124, 118)
    dark = (92, 88, 84)
    light = (168, 164, 156)
    glow = (110, 220, 200)
    # Sky backdrop.
    for y in range(32):
        d.line([(0, y), (31, y)], fill=(48 + y, 52 + y, 66 + y))
    # Stone pedestal base.
    rect(d, 4, 24, 27, 31, stone)
    rect(d, 3, 27, 28, 31, dark)
    for _ in range(24):
        x, y = rng.randrange(4, 28), rng.randrange(24, 32)
        px(d, x, y, light if (x + y) % 3 == 0 else dark)
    # Arch pillars.
    rect(d, 7, 10, 10, 24, stone)
    rect(d, 21, 10, 24, 24, stone)
    rect(d, 7, 8, 24, 10, light)
    for x in (8, 22):
        px(d, x, 14, dark)
        px(d, x, 19, dark)
    # Glowing hatch portal inside the arch.
    rect(d, 11, 12, 20, 23, glow)
    for y in range(12, 24):
        t = (y - 12) / 11.0
        c = (int(180 - 70 * t), int(250 - 30 * t), int(235 - 60 * t))
        d.line([(12, y), (19, y)], fill=c)
    # Egg silhouette inside the glow.
    rect(d, 14, 16, 17, 21, (70, 150, 140))
    px(d, 15, 15, (70, 150, 140))
    px(d, 16, 22, (70, 150, 140))
    save(im, "ranch_shrine")


def core():
    """Monster Core: rune-etched orb over a cradle ring."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Cradle ring.
    d.ellipse((5, 18, 26, 30), outline=(90, 84, 76), width=2)
    rect(d, 13, 24, 18, 29, (90, 84, 76))
    # Orb.
    d.ellipse((8, 4, 23, 22), fill=(58, 200, 180))
    d.ellipse((10, 6, 18, 12), fill=(150, 250, 235))
    # Rune etching.
    d.line((14, 9, 17, 13), fill=(20, 90, 80), width=1)
    d.line((17, 13, 14, 17), fill=(20, 90, 80), width=1)
    d.line((14, 17, 18, 18), fill=(20, 90, 80), width=1)
    # Sparkles.
    for x, y in ((6, 8), (25, 6), (26, 16)):
        px(d, x, y, (220, 255, 250))
    save(im, "ranch_core")


def bot():
    """Mini Vault-Bot: little brass box-bot face with goggle eyes."""
    im = new_img()
    d = ImageDraw.Draw(im)
    body = (178, 142, 84)
    dark = (120, 92, 50)
    light = (214, 180, 116)
    lens = (96, 200, 230)
    # Body.
    rect(d, 6, 10, 25, 28, body)
    rect(d, 6, 10, 25, 12, light)
    rect(d, 6, 26, 25, 28, dark)
    # Goggle eyes.
    d.ellipse((9, 14, 14, 19), fill=(60, 60, 66))
    d.ellipse((17, 14, 22, 19), fill=(60, 60, 66))
    d.ellipse((10, 15, 13, 18), fill=lens)
    d.ellipse((18, 15, 21, 18), fill=lens)
    px(d, 11, 16, (230, 250, 255))
    px(d, 19, 16, (230, 250, 255))
    # Mouth grille + antenna.
    for x in range(11, 21, 2):
        rect(d, x, 23, x + 1, 24, dark)
    rect(d, 15, 6, 16, 9, dark)
    px(d, 15, 5, (240, 90, 70))
    # Side bolts.
    px(d, 6, 18, light); px(d, 25, 18, light)
    save(im, "ranch_bot")


def construct():
    """Runed Construct: stone golem head with glowing rune seams."""
    im = new_img()
    d = ImageDraw.Draw(im)
    stone = (108, 110, 116)
    dark = (74, 76, 82)
    light = (146, 148, 154)
    rune = (150, 110, 240)
    # Blocky head.
    rect(d, 7, 8, 24, 26, stone)
    rect(d, 7, 8, 24, 10, light)
    rect(d, 7, 23, 24, 26, dark)
    # Jagged crown.
    for x in (9, 14, 19):
        rect(d, x, 5, x + 2, 7, stone)
    # Glowing eyes.
    rect(d, 10, 13, 13, 15, rune)
    rect(d, 18, 13, 21, 15, rune)
    px(d, 11, 14, (220, 200, 255))
    px(d, 19, 14, (220, 200, 255))
    # Rune seams.
    d.line((8, 20, 12, 20), fill=rune)
    d.line((20, 20, 24, 20), fill=rune)
    d.line((15, 18, 15, 22), fill=rune)
    # Mouth slot.
    rect(d, 12, 21, 19, 22, dark)
    save(im, "ranch_construct")


def hound():
    """Ash Hound: ember-snouted dog head."""
    im = new_img()
    d = ImageDraw.Draw(im)
    fur = (70, 60, 58)
    dark = (46, 38, 38)
    ember = (240, 130, 50)
    eye = (250, 200, 90)
    # Head.
    rect(d, 8, 10, 24, 22, fur)
    rect(d, 9, 8, 23, 10, dark)
    # Ears (pricked).
    d.polygon([(8, 10), (10, 3), (13, 10)], fill=fur)
    d.polygon([(19, 10), (22, 3), (24, 10)], fill=fur)
    px(d, 10, 5, dark); px(d, 22, 5, dark)
    # Eyes.
    px(d, 12, 14, eye); px(d, 20, 14, eye)
    px(d, 12, 13, (255, 240, 160)); px(d, 20, 13, (255, 240, 160))
    # Muzzle with ember glow.
    rect(d, 13, 18, 19, 22, dark)
    rect(d, 14, 19, 17, 20, ember)
    px(d, 15, 18, (255, 200, 120))
    # Ember jaw drips.
    px(d, 15, 23, ember); px(d, 17, 24, ember)
    # Ash speckle.
    for x, y in ((9, 16), (23, 18), (11, 21)):
        px(d, x, y, (120, 112, 110))
    save(im, "ranch_hound")


def wisp():
    """Aether Wisp: glowing spirit orb with a trailing tail."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Trailing tail (down-left).
    for i, (x, y) in enumerate(((13, 20), (11, 22), (9, 24), (8, 26))):
        r = max(1, 3 - i // 2)
        d.ellipse((x - r, y - r, x + r, y + r), fill=(120, 210, 240, 90))
    # Outer glow.
    d.ellipse((6, 4, 25, 23), fill=(140, 225, 250, 70))
    # Body.
    d.ellipse((10, 8, 21, 19), fill=(190, 240, 255, 230))
    d.ellipse((12, 10, 17, 15), fill=(240, 252, 255, 255))
    # Eyes.
    px(d, 13, 13, (60, 90, 130)); px(d, 18, 13, (60, 90, 130))
    # Sparkles.
    for x, y in ((5, 10), (26, 8), (24, 24)):
        px(d, x, y, (220, 250, 255))
    save(im, "ranch_wisp")


if __name__ == "__main__":
    shrine()
    core()
    bot()
    construct()
    hound()
    wisp()