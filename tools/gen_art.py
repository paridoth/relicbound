#!/usr/bin/env python3
"""Generate Relicbound main-menu art and starter item textures with PIL."""
import os, math, random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MENU = os.path.join(ROOT, "menu")
TEX = os.path.join(ROOT, "mods", "craftler_core", "textures")
os.makedirs(MENU, exist_ok=True)
os.makedirs(TEX, exist_ok=True)

FONT_BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


def radial_glow(size, center, radius, color, intensity=1.0):
    """Return an RGBA layer with a soft radial glow."""
    w, h = size
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy = center
    steps = 60
    for i in range(steps, 0, -1):
        r = radius * i / steps
        a = int(intensity * 255 * (1 - i / steps) ** 2 * 0.35)
        d.ellipse([cx - r, cy - r * 0.6, cx + r, cy + r * 0.6],
                  fill=color + (a,))
    return img.filter(ImageFilter.GaussianBlur(radius / 6))


# ---------------------------------------------------------------- background --
def make_background():
    w, h = 1280, 720
    horizon = int(h * 0.72)
    img = Image.new("RGB", (w, h))
    px = img.load()
    # Twilight gradient: deep indigo top -> dusty amber near horizon.
    top = (14, 16, 38)
    mid = (48, 32, 62)
    low = (140, 78, 52)
    for y in range(h):
        if y < horizon:
            t = y / horizon
            if t < 0.6:
                k = t / 0.6
                c = tuple(int(top[i] + (mid[i] - top[i]) * k) for i in range(3))
            else:
                k = (t - 0.6) / 0.4
                c = tuple(int(mid[i] + (low[i] - mid[i]) * k ** 1.5) for i in range(3))
        else:
            c = (28, 20, 26)
        for x in range(w):
            px[x, y] = c

    img = img.convert("RGBA")
    d = ImageDraw.Draw(img)

    # Faint stars in the upper sky.
    rnd = random.Random(42)
    for _ in range(140):
        x, y = rnd.randint(0, w), rnd.randint(0, horizon - 60)
        b = rnd.randint(80, 200)
        d.point((x, y), fill=(b, b, min(255, b + 30)))

    # Ruined skyline silhouette (broken towers / slabs) along the horizon.
    silo = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(silo)
    rnd2 = random.Random(7)
    x = -40
    while x < w + 40:
        bw = rnd2.randint(50, 160)
        bh = rnd2.randint(60, 260)
        top_y = horizon - bh
        # Jagged broken top edge.
        poly = [(x, horizon), (x, top_y + rnd2.randint(0, 40))]
        step = max(10, bw // 8)
        xx = x
        while xx < x + bw:
            xx += step
            poly.append((min(xx, x + bw), top_y + rnd2.randint(0, 55)))
        poly.append((x + bw, horizon))
        sd.polygon(poly, fill=(16, 13, 22, 255))
        # A few lit windows.
        for _ in range(rnd2.randint(0, 4)):
            wx = x + rnd2.randint(8, max(9, bw - 12))
            wy = top_y + rnd2.randint(60, bh)
            if wy < horizon - 8:
                warm = rnd2.random() < 0.5
                col = (210, 150, 70, 200) if warm else (90, 200, 210, 180)
                sd.rectangle([wx, wy, wx + 4, wy + 6], fill=col)
        x += bw - rnd2.randint(5, 30)
    img = Image.alpha_composite(img, silo)

    # Vault glow accents: amber ground haze + cyan door glints.
    glow = radial_glow((w, h), (w // 2, horizon + 40), 420, (255, 176, 80), 0.9)
    glow2 = radial_glow((w, h), (w // 2 - 340, horizon - 10), 130, (80, 220, 230), 0.7)
    glow3 = radial_glow((w, h), (w // 2 + 300, horizon + 10), 160, (90, 225, 235), 0.6)
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, glow2)
    img = Image.alpha_composite(img, glow3)



    img.convert("RGB").save(os.path.join(MENU, "background.png"))


# -------------------------------------------------------------------- header --
def make_header():
    w, h = 600, 120
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    font_big = ImageFont.truetype(FONT_BOLD, 54)
    font_small = ImageFont.truetype(FONT_BOLD, 16)

    title = "RELICBOUND"
    subtitle = "SANCTUARY  \u2022  RELICS  \u2022  FACTIONS  \u2022  DIMENSIONS"

    bb = d.textbbox((0, 0), title, font=font_big)
    tw = bb[2] - bb[0]
    tx = (w - tw) // 2 - bb[0]
    ty = 8

    # Cyan glow behind title.
    glow_layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow_layer)
    gd.text((tx, ty), title, font=font_big, fill=(70, 210, 225, 160))
    glow_layer = glow_layer.filter(ImageFilter.GaussianBlur(4))
    img = Image.alpha_composite(img, glow_layer)
    d = ImageDraw.Draw(img)  # alpha_composite returned a new image

    d.text((tx + 2, ty + 2), title, font=font_big, fill=(30, 34, 52, 220))  # drop shadow
    d.text((tx, ty), title, font=font_big, fill=(228, 232, 240, 255))

    sb = d.textbbox((0, 0), subtitle, font=font_small)
    swd = sb[2] - sb[0]
    sx = (w - swd) // 2 - sb[0]
    d.text((sx, 78), subtitle, font=font_small, fill=(214, 158, 76, 235))

    img.save(os.path.join(MENU, "header.png"))


# ---------------------------------------------------------------------- icon --
def make_icon():
    s = 64
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Monolith body: rounded dark slab.
    d.rounded_rectangle([14, 6, 50, 58], radius=6, fill=(38, 42, 56, 255),
                        outline=(90, 100, 120, 255), width=2)
    # Top highlight edge.
    d.line([20, 10, 44, 10], fill=(130, 145, 165, 255), width=2)

    # Vault door: cyan ring + dial spokes.
    cx, cy = 32, 34
    r = 13
    glow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([cx - r - 3, cy - r - 3, cx + r + 3, cy + r + 3],
                                 outline=(80, 220, 235, 180), width=4)
    img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(2)))
    d = ImageDraw.Draw(img)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(24, 28, 40, 255),
              outline=(96, 224, 235, 255), width=2)
    # Dial spokes.
    for ang in range(0, 180, 45):
        a = math.radians(ang)
        x1, y1 = cx - r * 0.75 * math.cos(a), cy - r * 0.75 * math.sin(a)
        x2, y2 = cx + r * 0.75 * math.cos(a), cy + r * 0.75 * math.sin(a)
        d.line([x1, y1, x2, y2], fill=(196, 158, 84, 255), width=2)
    d.ellipse([cx - 3, cy - 3, cx + 3, cy + 3], fill=(210, 170, 92, 255))

    # Amber base glow strip (vault light under the door).
    d.rectangle([18, 54, 46, 57], fill=(230, 168, 80, 200))

    img.save(os.path.join(MENU, "icon.png"))


# ------------------------------------------------------------------ textures --
def noisy_tile(base, variance=18, seed=0, planks=False):
    t = 16
    img = Image.new("RGBA", (t, t), base + (255,))
    d = ImageDraw.Draw(img)
    rnd = random.Random(seed)
    if planks:
        for y in range(0, t, 4):
            shade = rnd.randint(-14, 14)
            col = tuple(max(0, min(255, c + shade)) for c in base)
            d.rectangle([0, y, t - 1, y + 3], fill=col + (255,))
        # plank seams
        for y in range(3, t, 4):
            d.line([0, y, t - 1, y], fill=(base[0] // 2, base[1] // 2, base[2] // 2, 255))
        # grain speckles
        for _ in range(24):
            x, y = rnd.randint(0, t - 1), rnd.randint(0, t - 1)
            shade = rnd.randint(-variance, variance)
            col = tuple(max(0, min(255, c + shade)) for c in base)
            d.point((x, y), fill=col + (255,))
    else:
        for x in range(t):
            for y in range(t):
                n = rnd.randint(-variance, variance)
                d.point((x, y), fill=tuple(max(0, min(255, c + n)) for c in base) + (255,))
    return img


def tool_image(kind):
    """16x16 transparent item icon."""
    t = 16
    img = Image.new("RGBA", (t, t), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    wood = (128, 94, 52)
    if kind == "pick":
        head = (130, 130, 134)   # stone
        d.line([3, 13, 11, 5], fill=wood + (255,), width=2)      # handle
        d.arc([4, 1, 15, 9], start=160, end=340, fill=head + (255,), width=2)
    elif kind == "scrap_pick":
        head = (168, 172, 178)
        d.line([3, 13, 11, 5], fill=(96, 84, 60, 255), width=2)
        d.arc([4, 1, 15, 9], start=160, end=340, fill=head + (255,), width=2)
        d.point((13, 4), fill=(220, 180, 90, 255))
    elif kind == "sword":
        d.line([4, 12, 6, 10], fill=(96, 84, 60, 255), width=2)  # grip
        d.line([7, 9, 13, 3], fill=(190, 196, 204, 255), width=2)  # blade
        d.line([4, 10, 8, 12], fill=(150, 120, 70, 255), width=1)  # guard-ish
    elif kind == "scrap":
        rnd = random.Random(3)
        for _ in range(14):
            x, y = rnd.randint(2, 13), rnd.randint(2, 13)
            c = rnd.choice([(150, 150, 156), (120, 116, 110), (180, 160, 120)])
            d.rectangle([x, y, x + rnd.randint(0, 2), y + rnd.randint(0, 2)],
                        fill=c + (255,))
    return img


def make_textures():
    tiles = {
        "craftler_wood.png": noisy_tile((152, 114, 66), planks=True, seed=1),
        "craftler_scrap.png": tool_image("scrap"),
        "craftler_pick_stone.png": tool_image("pick"),
        "craftler_pick_scrap.png": tool_image("scrap_pick"),
        "craftler_sword_scrap.png": tool_image("sword"),
    }
    for name, img in tiles.items():
        img.save(os.path.join(TEX, name))


if __name__ == "__main__":
    make_background()
    make_header()
    make_icon()
    make_textures()
    print("done")