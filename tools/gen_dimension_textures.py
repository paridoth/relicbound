#!/usr/bin/env python3
"""Generate 16x16 pixel-art textures for craftler_dimensions (Milestone 21).

Crisp liminal-space / dimensional-realm tiles: backrooms wallpaper and
carpet, fluorescent panels, void stone, crystal lattice, bismuth, TV
static glass, plasma, a portal rift, and the Rift Tuner device.
"""
import math
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "mods", "craftler_dimensions", "textures")


def new_img(mode="RGB"):
    return Image.new(mode, (16, 16))


def save(im, name):
    os.makedirs(TEX, exist_ok=True)
    path = os.path.join(TEX, name + ".png")
    im.save(path)
    print("wrote", os.path.relpath(path, ROOT))


def jitter(d, rng, base, amount=5, x0=0, y0=0, x1=16, y1=16):
    for y in range(y0, y1):
        for x in range(x0, x1):
            j = rng.randint(-amount, amount)
            d.point((x, y), fill=tuple(max(0, min(255, c + j)) for c in base))


def clamp(c):
    return tuple(max(0, min(255, v)) for v in c)


# --------------------------------------------------------------------------

def liminal_wall():
    """Uncanny pale-yellow vertical striped wallpaper, slightly grimy."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(11)
    # Base wallpaper tone.
    d.rectangle([0, 0, 15, 15], fill=(214, 200, 138))
    # Vertical stripes in two alternating tones.
    for x in range(16):
        if x % 4 == 0:
            d.line([(x, 0), (x, 15)], fill=(198, 182, 118))
        elif x % 4 == 1:
            d.line([(x, 0), (x, 15)], fill=(226, 213, 152))
    # Faint damask-ish diamond motif in the middle of each stripe pair.
    for cx in (2, 10):
        for y in (4, 5, 6):
            w = 1 if y == 5 else 0
            d.point((cx - w, y), fill=(205, 190, 126))
            d.point((cx + w, y), fill=(205, 190, 126))
        d.point((cx, 3), fill=(205, 190, 126))
        d.point((cx, 7), fill=(205, 190, 126))
    # Subtle grime speckle.
    for _ in range(14):
        x, y = rng.randrange(16), rng.randrange(16)
        d.point((x, y), fill=(188, 173, 110))
    save(im, "dim_liminal_wall")


def liminal_carpet():
    """Damp mustard/beige office carpet: dense speckle + dark damp patches."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(23)
    jitter(d, rng, (168, 142, 74), 9)
    # Speckled fibre noise in beige/olive tones.
    fibre = [(150, 126, 62), (184, 158, 88), (132, 110, 54), (198, 176, 108)]
    for _ in range(140):
        d.point((rng.randrange(16), rng.randrange(16)), fill=rng.choice(fibre))
    # Two damp patches (slightly darker, cool tint).
    for cx, cy in ((4, 11), (12, 4)):
        for y in range(cy - 2, cy + 3):
            for x in range(cx - 2, cx + 3):
                if (x - cx) ** 2 + (y - cy) ** 2 <= 5 and rng.random() < 0.7:
                    d.point((x % 16, y % 16), fill=(118, 104, 58))
    save(im, "dim_liminal_carpet")


def fluorescent():
    """Bright white ceiling light panel with pale frame."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(31)
    # Ceiling grid frame.
    jitter(d, rng, (200, 202, 196), 4)
    # Bright diffuser with hot core.
    d.rectangle([1, 1, 14, 14], fill=(238, 240, 235))
    d.rectangle([3, 3, 12, 12], fill=(250, 252, 248))
    # Faint cool falloff at panel corners.
    for x in range(16):
        d.point((x, 1), fill=(222, 224, 218))
        d.point((x, 14), fill=(222, 224, 218))
        d.point((1, x), fill=(222, 224, 218))
        d.point((14, x), fill=(222, 224, 218))
    save(im, "dim_fluorescent")


def void_obsidian():
    """Deep purple-black glassy void stone with faint sheen veins."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(47)
    jitter(d, rng, (26, 18, 34), 6)
    # Glassy darker blotches.
    for _ in range(5):
        cx, cy = rng.randrange(16), rng.randrange(16)
        for y in range(cy - 1, cy + 2):
            for x in range(cx - 1, cx + 2):
                d.point((x % 16, y % 16), fill=(16, 10, 24))
    # Faint violet sheen veins.
    veins = [((2, 0), (5, 6)), ((5, 6), (3, 11)), ((11, 4), (14, 9)),
             ((9, 13), (13, 15))]
    for a, b in veins:
        d.line([a, b], fill=(70, 42, 96))
        d.point(b, fill=(96, 62, 128))
    save(im, "dim_void_obsidian")


def crystal_lattice():
    """Glowing magenta/cyan geometric crystal: diagonal lattice over dark."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(53)
    jitter(d, rng, (30, 16, 44), 5)
    # Magenta diagonals.
    for off in range(-16, 32, 6):
        d.line([(off, 0), (off + 16, 16)], fill=(226, 60, 200))
    # Cyan counter-diagonals.
    for off in range(-16, 32, 6):
        d.line([(off + 16, 0), (off, 16)], fill=(70, 224, 230))
    # Bright nodes where lines cross.
    for y in range(16):
        for x in range(16):
            if (x + y) % 6 == 0 or (x - y) % 6 == 0:
                d.point((x, y), fill=(245, 230, 250))
    save(im, "dim_crystal_lattice")


def bismuth():
    """Iridescent stepped rainbow metallic bismuth: staircase terraces."""
    im = new_img()
    d = ImageDraw.Draw(im)
    palette = [(214, 122, 60), (206, 168, 70), (96, 178, 108),
               (70, 150, 190), (110, 100, 200), (180, 90, 170)]
    rng = random.Random(61)
    # Stepped terraces: each row shifts the banding sideways.
    for y in range(16):
        shift = (y // 4) * 2
        for x in range(16):
            band = ((x + shift) // 3) % len(palette)
            col = palette[band]
            j = rng.randint(-8, 8) if (x + y) % 5 == 0 else 0
            d.point((x, y), fill=clamp(tuple(c + j for c in col)))
    # Dark stepped seam lines for the hopper-crystal look.
    for y in range(16):
        if y % 4 == 3:
            for x in range(16):
                d.point((x, y), fill=(48, 36, 52))
    save(im, "dim_bismuth")


def static_glass():
    """Glitchy TV-static translucent glass (RGBA): grey noise + alpha banding."""
    im = new_img("RGBA")
    d = ImageDraw.Draw(im)
    rng = random.Random(71)
    for y in range(16):
        # Horizontal glitch bands shift brightness.
        glitch = 1.25 if y % 7 in (2, 3) else 1.0
        for x in range(16):
            v = rng.randint(90, 230)
            alpha = rng.choice([140, 170, 200, 235])
            if y % 8 == 5:
                alpha = min(alpha + 30, 255)
            d.point((x, y), fill=clamp((int(v * glitch),) * 3) + (alpha,))
    # A couple of bright tear lines.
    for y in (4, 12):
        for x in range(16):
            d.point((x, y), fill=(250, 250, 250, 250))
    save(im, "dim_static_glass")


def plasma():
    """Swirling neon lime/orange plasma cube."""
    im = new_img()
    d = ImageDraw.Draw(im)
    for y in range(16):
        for x in range(16):
            # Swirl: angle-based field around centre.
            dx, dy = x - 7.5, y - 7.5
            r = math.hypot(dx, dy)
            a = math.atan2(dy, dx)
            v = math.sin(r * 0.9 + a * 2.0) * 0.5 + 0.5
            lime = (150, 255, 60)
            orange = (255, 140, 30)
            col = clamp(tuple(int(lime[i] * v + orange[i] * (1 - v))
                              for i in range(3)))
            d.point((x, y), fill=col)
    # White-hot core.
    for y in range(6, 10):
        for x in range(6, 10):
            if math.hypot(x - 7.5, y - 7.5) < 1.8:
                d.point((x, y), fill=(255, 250, 220))
    save(im, "dim_plasma")


def portal():
    """Swirling violet/cyan rift texture (RGBA): spiral with soft edges."""
    im = new_img("RGBA")
    d = ImageDraw.Draw(im)
    cx, cy = 7.5, 7.5
    for y in range(16):
        for x in range(16):
            dx, dy = x - cx, y - cy
            r = math.hypot(dx, dy)
            if r > 8.2:
                continue  # transparent corners
            a = math.atan2(dy, dx)
            s = math.sin(a * 3 + r * 1.4) * 0.5 + 0.5  # swirl bands
            violet = (150, 60, 220)
            cyan = (80, 220, 235)
            col = tuple(int(violet[i] * s + cyan[i] * (1 - s)) for i in range(3))
            alpha = 255 if r < 6.5 else max(120, int(255 - (r - 6.5) * 90))
            d.point((x, y), fill=clamp(col) + (alpha,))
    # Bright rift core slit.
    for y in range(3, 13):
        wob = int(round(math.sin(y * 0.8) * 1.2))
        for w in (-1, 0, 1):
            d.point((7 + wob + (w if abs(wob) < 1 else 0), y),
                    fill=(240, 235, 255, 255))
    save(im, "dim_portal")


def rift_tuner():
    """Handheld dimensional tuning device: brass box + crystal antenna (RGBA)."""
    im = new_img("RGBA")
    d = ImageDraw.Draw(im)
    # Antenna rod + crystal tip.
    d.line([(10, 5), (12, 1)], fill=(120, 110, 100))
    for p in ((12, 0), (13, 1)):
        d.point(p, fill=(120, 240, 255, 255))
    d.line([(12, 1), (13, 1)], fill=(200, 255, 255))
    # Body: brass/wood box with screen and dial.
    d.rectangle([3, 6, 12, 14], fill=(96, 74, 52, 255))
    d.rectangle([3, 6, 12, 6], fill=(140, 110, 78, 255))
    d.rectangle([4, 7, 11, 10], fill=(20, 30, 40, 255))
    # Screen shows a tiny violet rift glyph.
    d.point((7, 8), fill=(190, 120, 255, 255))
    d.point((8, 9), fill=(90, 230, 240, 255))
    # Dial + handle.
    d.ellipse([13, 8, 15, 10], fill=(200, 170, 60, 255))
    d.rectangle([5, 12, 10, 13], fill=(60, 46, 34, 255))
    # Grip.
    d.rectangle([4, 14, 7, 15], fill=(70, 54, 40, 255))
    save(im, "dim_rift_tuner")


for fn in (liminal_wall, liminal_carpet, fluorescent, void_obsidian,
           crystal_lattice, bismuth, static_glass, plasma, portal,
           rift_tuner):
    fn()
print("done:", len(os.listdir(TEX)), "textures in", TEX)