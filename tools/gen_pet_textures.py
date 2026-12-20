#!/usr/bin/env python3
"""Generate 32x32 pixel-art talking-pet textures for craftler_pets (Milestone 27)."""
import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "mods", "craftler_pets", "textures")
os.makedirs(TEX, exist_ok=True)

def new_img():
    return Image.new("RGBA", (32, 32), (0, 0, 0, 0))

def save(im, name):
    im.save(os.path.join(TEX, name + ".png"))
    print("wrote", "textures/" + name + ".png")

def px(d, x, y, c):
    d.point((x, y), fill=c)

def rect(d, x0, y0, x1, y1, c):
    d.rectangle((x0, y0, x1, y1), fill=c)

# ---------------------------------------------------------------- dog ---------
def dog():
    im = new_img(); d = ImageDraw.Draw(im)
    fur = (176, 120, 72); dark = (132, 86, 48); light = (216, 172, 122)
    black = (30, 24, 20); pink = (232, 130, 130)
    # body
    rect(d, 8, 16, 25, 26, fur)
    rect(d, 8, 22, 25, 26, dark)          # shadow belly line
    # legs
    for x in (9, 14, 20, 23):
        rect(d, x, 26, x + 1, 29, fur); px(d, x + 1, 29, dark)
    # tail (up wag)
    rect(d, 5, 14, 7, 15, fur); px(d, 4, 13, dark)
    # head
    rect(d, 16, 6, 28, 16, fur)
    rect(d, 17, 5, 27, 6, fur)
    # floppy ears
    rect(d, 15, 6, 17, 13, dark)
    rect(d, 27, 6, 29, 12, dark)
    # muzzle
    rect(d, 22, 12, 28, 16, light)
    px(d, 26, 12, black); px(d, 27, 12, black)   # nose
    # eyes + tongue
    px(d, 20, 9, black); px(d, 25, 9, black)
    px(d, 24, 15, pink); px(d, 24, 16, pink)
    save(im, "pet_dog")

# ---------------------------------------------------------------- cat ---------
def cat():
    im = new_img(); d = ImageDraw.Draw(im)
    fur = (90, 96, 110); dark = (60, 64, 78); light = (150, 156, 172)
    black = (22, 22, 26); green = (120, 220, 110); pink = (230, 140, 150)
    rect(d, 6, 18, 24, 27, fur)                       # body loaf
    for x in (8, 14, 20):
        rect(d, x, 27, x + 1, 29, fur)
    d.line((25, 20, 30, 16), fill=fur, width=2)       # curled tail
    px(d, 30, 15, dark); px(d, 30, 14, dark)
    rect(d, 14, 7, 27, 17, fur)                       # head
    for i in range(4):                                # pointy ears
        px(d, 14 + i, 6 - (3 - i), fur); px(d, 26 - i, 6 - (3 - i), fur)
    rect(d, 15, 4, 16, 5, pink); rect(d, 25, 4, 26, 5, pink)
    px(d, 18, 10, green); px(d, 19, 10, black)        # eyes
    px(d, 23, 10, green); px(d, 24, 10, black)
    px(d, 21, 13, pink)                               # tiny nose
    d.line((26, 13, 30, 12), fill=light, width=1)     # whiskers
    d.line((26, 14, 30, 15), fill=light, width=1)
    save(im, "pet_cat")

# ---------------------------------------------------------------- bird --------
def bird():
    im = new_img(); d = ImageDraw.Draw(im)
    body = (80, 150, 230); wing = (50, 105, 190)
    beak = (250, 190, 60); black = (20, 20, 24); belly = (200, 225, 250)
    rect(d, 10, 12, 22, 22, body)                     # round body
    rect(d, 12, 18, 20, 23, belly)
    rect(d, 12, 14, 17, 19, wing)                     # folded wing
    rect(d, 16, 6, 25, 13, body)                      # head
    px(d, 22, 9, black); px(d, 23, 9, black)          # eye
    px(d, 25, 10, beak); px(d, 26, 10, beak); px(d, 25, 11, beak)  # beak
    rect(d, 13, 23, 14, 25, beak); rect(d, 18, 23, 19, 25, beak)   # legs
    px(d, 9, 12, wing); px(d, 8, 10, wing)            # tail feathers up
    save(im, "pet_bird")

# ---------------------------------------------------------------- frog --------
def frog():
    im = new_img(); d = ImageDraw.Draw(im)
    green = (96, 190, 84); dark = (62, 150, 62); belly = (200, 235, 170)
    white = (240, 245, 240); black = (25, 30, 25); mouth = (50, 90, 50)
    rect(d, 8, 14, 23, 22, green)                     # squat body
    rect(d, 10, 20, 21, 22, belly)
    rect(d, 10, 9, 21, 14, green)                     # wide head
    rect(d, 11, 6, 14, 9, white); rect(d, 17, 6, 20, 9, white)     # eye bumps
    px(d, 12, 7, black); px(d, 13, 8, black)
    px(d, 18, 7, black); px(d, 19, 8, black)
    d.line((10, 13, 21, 13), fill=mouth, width=1)     # smile
    rect(d, 7, 22, 10, 24, dark); rect(d, 21, 22, 24, 24, dark)    # folded legs
    px(d, 8, 25, green); px(d, 23, 25, green)
    save(im, "pet_frog")

# ---------------------------------------------------------------- snake -------
def snake():
    im = new_img(); d = ImageDraw.Draw(im)
    green = (70, 170, 120); dark = (40, 130, 95)
    belly = (200, 230, 180); black = (20, 25, 22)
    tongue = (230, 90, 110)
    # coiled body: horizontal S
    d.line((4, 24, 26, 24), fill=green, width=3)
    d.line((26, 24, 26, 18), fill=green, width=3)
    d.line((26, 18, 10, 18), fill=green, width=3)
    d.line((10, 18, 10, 12), fill=green, width=3)
    d.line((10, 12, 20, 12), fill=green, width=3)     # raised neck
    for x in range(5, 26, 4):                         # belly scales
        px(d, x, 25, belly)
    rect(d, 19, 9, 25, 13, green)                     # head
    px(d, 23, 10, black)                              # eye
    px(d, 26, 11, tongue); px(d, 27, 11, tongue)      # flicking tongue
    save(im, "pet_snake")

# --------------------------------------------------------------- collar -------
def collar():
    im = new_img(); d = ImageDraw.Draw(im)
    red = (190, 50, 50); dark = (140, 32, 32); gold = (240, 200, 80)
    rect(d, 6, 10, 26, 17, red)                       # strap loop
    rect(d, 6, 15, 26, 17, dark)                      # shaded underside
    rect(d, 6, 10, 26, 11, (215, 80, 80))
    px(d, 8, 13, gold); px(d, 24, 13, gold)           # studs
    rect(d, 14, 17, 18, 21, gold)                     # tag ring + tag
    rect(d, 15, 19, 17, 22, gold)
    px(d, 16, 20, (190, 50, 50))                      # heart on tag
    save(im, "pet_collar")

for fn in (dog, cat, bird, frog, snake, collar):
    fn()
print("done")
