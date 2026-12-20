#!/usr/bin/env python3
"""Generate 16x16 pixel-art block textures for Relicbound (Milestone 12).

Upgrades the existing flat-noise block textures in craftler_core and
craftler_structures to recognizable patterns, and adds a set of new
decorative/structure textures for craftler_structures.
"""
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE_TEX = os.path.join(ROOT, "mods", "craftler_core", "textures")
STRUCT_TEX = os.path.join(ROOT, "mods", "craftler_structures", "textures")


def new_img(mode="RGB"):
    return Image.new(mode, (16, 16))


def save(im, folder, name):
    path = os.path.join(folder, name + ".png")
    im.save(path)
    print("wrote", os.path.relpath(path, ROOT))


def noise_fill(d, rng, base, amount=6, x0=0, y0=0, x1=16, y1=16):
    """Fill a rect with `base` colour plus per-pixel brightness jitter."""
    for y in range(y0, y1):
        for x in range(x0, x1):
            j = rng.randint(-amount, amount)
            d.point((x, y), fill=tuple(max(0, min(255, c + j)) for c in base))


# ------------------------------------------------------------- core textures --

def stone():
    """Layered stone: horizontal strata with offset joints."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(101)
    noise_fill(d, rng, (118, 116, 122), 9)
    # Dark bedding planes between stone layers.
    for y in (5, 11):
        d.line([(0, y), (15, y)], fill=(70, 68, 74))
        d.line([(0, y + 1), (15, y + 1)], fill=(132, 130, 138))
    # Vertical joints, offset between courses.
    for xs in (4, 12):
        d.line([(xs, 0), (xs, 5)], fill=(74, 72, 78))
    for xs in (2, 8, 14):
        d.line([(xs, 6), (xs, 11)], fill=(74, 72, 78))
    for xs in (5, 11):
        d.line([(xs, 12), (xs, 15)], fill=(74, 72, 78))
    # A few lighter worn specks.
    for _ in range(6):
        d.point((rng.randrange(16), rng.randrange(16)), fill=(150, 148, 155))
    save(im, CORE_TEX, "craftler_stone")


def cobble():
    """Rounded cobbles: jittered Voronoi cells with dark seams."""
    im = new_img()
    px = im.load()
    rng = random.Random(102)
    seeds = [(rng.uniform(0, 16), rng.uniform(0, 16)) for _ in range(9)]
    shades = [rng.randint(-16, 14) for _ in seeds]
    for y in range(16):
        for x in range(16):
            best, second = 1e9, 1e9
            bi = 0
            for i, (sx, sy) in enumerate(seeds):
                dist = ((x + 0.5 - sx) ** 2 + (y + 0.5 - sy) ** 2) ** 0.5
                if dist < best:
                    second = best
                    best, bi = dist, i
                elif dist < second:
                    second = dist
            seam = (second - best) < 1.1
            j = shades[bi] + rng.randint(-4, 4)
            base = (120 + j, 118 + j, 116 + j) if not seam else \
                   (78 + j // 3, 76 + j // 3, 76 + j // 3)
            px[x, y] = tuple(max(0, min(255, c)) for c in base)
    save(im, CORE_TEX, "craftler_cobble")


def wood():
    """Planks: horizontal plank lines with grain streaks and nail dots."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(103)
    noise_fill(d, rng, (146, 108, 62), 7)
    # Plank seams every 5 px + grain streaks.
    for y in (4, 9, 14):
        d.line([(0, y), (15, y)], fill=(96, 68, 38))
        d.line([(0, y + 1), (15, y + 1)], fill=(168, 128, 78))
    for _ in range(10):
        y = rng.randrange(16)
        if y % 5 == 4:
            continue
        x = rng.randrange(13)
        d.line([(x, y), (x + rng.randint(2, 4), y)], fill=(124, 90, 50))
    # Nails at plank ends.
    for x, y in ((2, 2), (13, 7), (2, 12)):
        d.point((x, y), fill=(70, 66, 60))
        d.point((x + 1, y), fill=(190, 186, 180))
    save(im, CORE_TEX, "craftler_wood")


def tree():
    """Tree trunk: vertical bark ridges with grooves and a knot."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(104)
    noise_fill(d, rng, (96, 70, 46), 8)
    # Vertical ridges: alternating light/dark columns.
    for x in range(16):
        shade = rng.randint(-12, 12)
        d.line([(x, 0), (x, 15)], fill=(96 + shade, 70 + shade, 46 + shade))
    # Deep grooves.
    for x in (2, 7, 12):
        for y in range(16):
            d.point((x, y), fill=(58, 40, 26))
            if rng.random() < 0.5:
                d.point((x + 1, y), fill=(70, 50, 32))
    # Knot.
    d.ellipse([9, 6, 11, 8], fill=(52, 36, 24))
    d.ellipse([9, 6, 10, 7], fill=(80, 58, 36))
    save(im, CORE_TEX, "craftler_tree")


def grass_top():
    """Varied grass blades over a dark green base."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(105)
    noise_fill(d, rng, (74, 124, 52), 10)
    # Short blade strokes in a few green shades.
    for _ in range(48):
        x, y = rng.randrange(16), rng.randrange(16)
        c = rng.choice([(96, 152, 62), (60, 104, 44), (118, 170, 72),
                        (84, 138, 56)])
        d.line([(x, y), (x + rng.choice((-1, 0, 1)), y - 1)], fill=c)
    save(im, CORE_TEX, "craftler_grass_top")


def dirt():
    """Brown soil with pebble speckles."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(106)
    noise_fill(d, rng, (108, 78, 52), 10)
    # Pebbles: small dark/light clusters.
    for _ in range(9):
        x, y = rng.randrange(15), rng.randrange(15)
        c = rng.choice([(84, 60, 40), (132, 98, 66), (150, 140, 128)])
        d.rectangle([x, y, x + 1, y], fill=c)
        if rng.random() < 0.4:
            d.point((x, y - 1), fill=(84, 60, 40))
    save(im, CORE_TEX, "craftler_dirt")


# ----------------------------------------------------- structure textures ----

def concrete():
    """Cast concrete: formwork grid seams + hairline cracks."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(201)
    noise_fill(d, rng, (158, 158, 156), 6)
    # Formwork panel seams.
    for p in ((7, 0, 7, 15), (0, 7, 15, 7)):
        d.line(p, fill=(128, 128, 126))
    # Hairline cracks: short random walks.
    for _ in range(3):
        x, y = rng.randrange(16), rng.randrange(16)
        for _ in range(rng.randint(4, 7)):
            d.point((x, y), fill=(108, 108, 106))
            x += rng.choice((-1, 0, 1))
            y += rng.choice((0, 0, 1))
            x %= 16
            y = min(max(y, 0), 15)
    # A few darker stain patches.
    for _ in range(4):
        x, y = rng.randrange(14), rng.randrange(14)
        d.rectangle([x, y, x + 1, y + 1], fill=(142, 142, 140))
    save(im, STRUCT_TEX, "craftler_concrete")


def rusted_metal():
    """Riveted steel plates with rust patches."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(202)
    noise_fill(d, rng, (112, 114, 120), 7)
    # Plate seams.
    d.line([(0, 8), (15, 8)], fill=(70, 72, 78))
    d.line([(8, 0), (8, 8)], fill=(70, 72, 78))
    # Rust patches: clustered orange/brown blobs.
    for cx, cy in ((3, 11), (12, 4)):
        for _ in range(16):
            x = cx + rng.randint(-3, 3)
            y = cy + rng.randint(-2, 2)
            if 0 <= x < 16 and 0 <= y < 16:
                d.point((x, y), fill=rng.choice(
                    [(140, 78, 40), (112, 58, 32), (158, 96, 50)]))
    # Rivets at plate corners: dark dot + light highlight.
    for x, y in ((1, 1), (14, 1), (1, 7), (6, 7), (9, 7), (14, 7),
                 (1, 14), (14, 14)):
        d.point((x, y), fill=(58, 60, 66))
        d.point((min(x + 1, 15), y), fill=(170, 172, 178))
    save(im, STRUCT_TEX, "craftler_rusted_metal")


def ruin_stone():
    """Carved ancient masonry with moss in the joints."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(203)
    noise_fill(d, rng, (128, 124, 112), 8)
    # Fitted blocks: running bond with beveled edges.
    joints_h = (5, 11)
    for y in joints_h:
        d.line([(0, y), (15, y)], fill=(86, 82, 74))
    for xs in (5, 13):
        d.line([(xs, 0), (xs, 5)], fill=(86, 82, 74))
    for xs in (3, 9, 15):
        d.line([(xs, 6), (xs, 11)], fill=(86, 82, 74))
    for xs in (6, 12):
        d.line([(xs, 12), (xs, 15)], fill=(86, 82, 74))
    # Carved highlight on block tops.
    for y in joints_h:
        for x in range(16):
            d.point((x, y + 1), fill=(150, 146, 132))
    # Moss creeping along the joints.
    for _ in range(22):
        x = rng.randrange(16)
        y = rng.choice(joints_h) + rng.choice((-1, 0, 0, 1))
        d.point((x, max(0, min(15, y))), fill=rng.choice(
            [(78, 110, 52), (96, 128, 62)]))
    save(im, STRUCT_TEX, "craftler_ruin_stone")


def glow_core():
    """Reactor core: dark metal frame around a glowing cyan/amber centre."""
    im = new_img("RGBA")
    d = ImageDraw.Draw(im)
    # Dark chassis frame.
    d.rectangle([0, 0, 15, 15], fill=(46, 50, 58))
    d.rectangle([2, 2, 13, 13], fill=(24, 28, 34))
    # Cyan glow ring.
    d.rectangle([3, 3, 12, 12], outline=(60, 200, 220))
    d.rectangle([4, 4, 11, 11], fill=(38, 130, 150))
    d.rectangle([5, 5, 10, 10], fill=(90, 226, 240))
    # Amber hot centre.
    d.rectangle([7, 6, 8, 9], fill=(250, 200, 90))
    d.rectangle([7, 7, 8, 8], fill=(255, 240, 170))
    # Corner rivets.
    for x, y in ((1, 1), (14, 1), (1, 14), (14, 14)):
        d.point((x, y), fill=(96, 102, 112))
    save(im, STRUCT_TEX, "craftler_glow_core")


def grate():
    """Industrial crosshatch floor grate."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(205)
    noise_fill(d, rng, (92, 96, 104), 6)
    # Crosshatch bars every 4 px: dark openings with lit top edges.
    for p in range(-4, 20, 8):
        d.line([(p, 0), (p + 15, 15)], fill=(70, 74, 82))
        d.line([(p + 16 - 1, 0), (p + 1, 15)], fill=(70, 74, 82))
    for g in range(3):
        c = g * 5
        d.line([(c, 0), (c, 15)], fill=(128, 132, 140))
        d.line([(0, c), (15, c)], fill=(128, 132, 140))
    # Shadowed openings between bars.
    for y in range(16):
        for x in range(16):
            if (x - (x // 5) * 5) == 4 and y % 5 != 0:
                d.point((x, y), fill=(58, 62, 70))
    save(im, STRUCT_TEX, "craftler_grate")


def console():
    """Dark console chassis with a glowing green/cyan screen."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(206)
    noise_fill(d, rng, (52, 54, 62), 5)
    # Screen bezel and lit screen.
    d.rectangle([1, 1, 9, 8], fill=(30, 32, 38))
    d.rectangle([2, 2, 8, 7], fill=(40, 160, 110))
    # Scanlines.
    for y in (3, 5):
        d.line([(2, y), (8, y)], fill=(70, 200, 150))
    d.point((4, 4), fill=(160, 255, 220))
    # Buttons / indicator lights.
    d.rectangle([11, 2, 12, 3], fill=(220, 90, 60))
    d.rectangle([13, 2, 14, 3], fill=(200, 210, 80))
    d.rectangle([11, 5, 14, 5], fill=(70, 220, 230))
    # Lower vent slots.
    for y in (11, 13):
        d.line([(2, y), (13, y)], fill=(36, 38, 44))
    save(im, STRUCT_TEX, "craftler_console")


def crate():
    """Diagonally braced wooden crate with metal corner brackets."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(207)
    noise_fill(d, rng, (150, 112, 66), 8)
    # Plank tone variation.
    for y in range(16):
        if y % 4 == 3:
            d.line([(0, y), (15, y)], fill=(110, 80, 46))
    # Diagonal braces (lighter boards across an X).
    d.line([(2, 2), (13, 13)], fill=(172, 132, 82))
    d.line([(13, 2), (2, 13)], fill=(164, 126, 78))
    # Metal frame border + corner brackets.
    d.rectangle([0, 0, 15, 15], outline=(96, 100, 108))
    for x, y in ((0, 0), (13, 0), (0, 13), (13, 13)):
        d.rectangle([x, y, x + 2, y + 2], outline=(140, 144, 152))
    save(im, STRUCT_TEX, "craftler_crate")


def stone_brick():
    """Skyrim-style fitted stone bricks in a running bond."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(301)
    noise_fill(d, rng, (122, 118, 110), 7)
    # Mortar lines: horizontal every 4 px, vertical staggered.
    for y in (3, 7, 11, 15):
        d.line([(0, y), (15, y)], fill=(66, 62, 58))
    for x in (5, 13):
        d.line([(x, 0), (x, 3)], fill=(66, 62, 58))
    for x in (3, 9, 15):
        d.line([(x, 4), (x, 7)], fill=(66, 62, 58))
    for x in (6, 12):
        d.line([(x, 8), (x, 11)], fill=(66, 62, 58))
    # Per-brick tonal variation + top highlight under each mortar line.
    for row in range(4):
        y0 = row * 4 + 1
        d.line([(0, y0), (15, y0)], fill=(142, 138, 128))
    save(im, STRUCT_TEX, "craftler_stone_brick")


def metal_trim():
    """Beveled dark vault steel trim."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(302)
    noise_fill(d, rng, (74, 80, 92), 5)
    # Bevel: light top-left edge, dark bottom-right edge.
    d.line([(0, 0), (15, 0)], fill=(116, 124, 138))
    d.line([(0, 0), (0, 15)], fill=(110, 118, 132))
    d.line([(15, 0), (15, 15)], fill=(46, 50, 60))
    d.line([(0, 15), (15, 15)], fill=(46, 50, 60))
    # Brushed horizontal streaks.
    for y in range(2, 14, 3):
        d.line([(1, y), (14, y)], fill=(84, 90, 104))
    # Hex bolt heads.
    for x, y in ((3, 3), (12, 3), (3, 12), (12, 12)):
        d.rectangle([x - 1, y - 1, x + 1, y + 1], fill=(58, 62, 74))
        d.point((x, y), fill=(128, 136, 150))
    save(im, STRUCT_TEX, "craftler_metal_trim")


def vault_glass():
    """Reinforced blue-tinted glass (RGBA, clipped frame)."""
    im = new_img("RGBA")
    d = ImageDraw.Draw(im)
    # Transparent-tinted pane.
    d.rectangle([0, 0, 15, 15], fill=(150, 200, 240, 96))
    # Opaque reinforcement frame + cross bracing.
    d.rectangle([0, 0, 15, 15], outline=(84, 96, 116, 255))
    d.line([(0, 7), (15, 7)], fill=(100, 112, 132, 230))
    d.line([(7, 0), (7, 15)], fill=(100, 112, 132, 230))
    # Corner mounting plates.
    for x, y in ((0, 0), (12, 0), (0, 12), (12, 12)):
        d.rectangle([x, y, x + 3, y + 3], outline=(120, 132, 152, 255))
    # Glass sheen highlight.
    d.line([(2, 4), (4, 2)], fill=(220, 240, 255, 180))
    save(im, STRUCT_TEX, "craftler_vault_glass")


def neon_sign():
    """Glowing cyan/magenta wasteland neon sign on a dark backing."""
    im = new_img()
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 15, 15], fill=(34, 30, 38))
    # Dim tube glow halo.
    d.rectangle([2, 2, 13, 13], outline=(20, 70, 80))
    # Cyan neon frame + magenta bolt glyph.
    d.rectangle([2, 2, 13, 13], outline=(80, 240, 250))
    d.line([(5, 11), (7, 4)], fill=(240, 80, 200))
    d.line([(7, 4), (9, 9)], fill=(240, 80, 200))
    d.line([(9, 9), (11, 4)], fill=(255, 130, 220))
    # Bright core highlights.
    d.point((2, 8), fill=(200, 255, 255))
    d.point((13, 8), fill=(200, 255, 255))
    save(im, STRUCT_TEX, "craftler_neon_sign")


def lantern():
    """Warm amber lantern glow inside a wrought-iron cage."""
    im = new_img()
    d = ImageDraw.Draw(im)
    # Iron backing.
    d.rectangle([0, 0, 15, 15], fill=(38, 34, 32))
    # Amber glass panes with a hot centre.
    d.rectangle([4, 3, 11, 12], fill=(200, 120, 40))
    d.rectangle([5, 4, 10, 11], fill=(246, 180, 80))
    d.rectangle([7, 6, 8, 9], fill=(255, 232, 160))
    # Iron cage bars and top/bottom caps.
    d.line([(4, 2), (11, 2)], fill=(24, 22, 20))
    d.line([(4, 13), (11, 13)], fill=(24, 22, 20))
    for x in (5, 10):
        d.line([(x, 3), (x, 12)], fill=(52, 46, 42))
    d.point((7, 1), fill=(60, 54, 50))
    d.point((8, 14), fill=(60, 54, 50))
    save(im, STRUCT_TEX, "craftler_lantern")


def bookshelf():
    """Wooden shelves packed with colourful books."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(306)
    noise_fill(d, rng, (128, 94, 56), 6)
    # Shelf boards.
    for y in (7, 8, 15):
        d.line([(0, y), (15, y)], fill=(86, 62, 38))
    # Book spines: 1-3 px wide columns in random hues, two rows.
    palette = [(170, 60, 60), (60, 90, 170), (70, 140, 80),
               (190, 160, 70), (130, 70, 150), (200, 110, 50)]
    for y0 in (1, 9):
        x = 1
        while x < 14:
            w = rng.randint(1, 3)
            c = rng.choice(palette)
            d.rectangle([x, y0, min(x + w - 1, 14), y0 + 5], fill=c)
            # Top page highlight.
            d.line([(x, y0), (min(x + w - 1, 14), y0)],
                   fill=tuple(min(255, v + 40) for v in c))
            x += w + (1 if rng.random() < 0.25 else 0)
    save(im, STRUCT_TEX, "craftler_bookshelf")


def forge():
    """Stone hearth with a bed of glowing coals."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(307)
    noise_fill(d, rng, (92, 86, 82), 8)
    # Hearth opening.
    d.rectangle([3, 4, 12, 13], fill=(30, 24, 22))
    # Coal bed: orange/red embers with dark gaps.
    for y in range(9, 13):
        for x in range(4, 12):
            r = rng.random()
            if r < 0.35:
                continue
            c = (250, 180, 60) if r > 0.75 else \
                ((220, 90, 30) if r > 0.45 else (150, 50, 24))
            d.point((x, y), fill=c)
    # Glow rising into the hood + soot above.
    d.line([(5, 7), (10, 7)], fill=(90, 60, 40))
    d.rectangle([3, 4, 12, 5], fill=(26, 22, 20))
    save(im, STRUCT_TEX, "craftler_forge")


def carpet():
    """Crimson woven rug with a gold border and diamond motif."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(308)
    noise_fill(d, rng, (140, 36, 42), 7)
    # Weave texture: alternating slightly darker rows.
    for y in range(0, 16, 2):
        d.line([(0, y), (15, y)], fill=(126, 32, 38))
    # Gold border.
    d.rectangle([1, 1, 14, 14], outline=(206, 170, 74))
    d.rectangle([2, 2, 13, 13], outline=(96, 24, 30))
    # Central diamond motif.
    d.polygon([(8, 4), (12, 8), (8, 12), (4, 8)], outline=(206, 170, 74))
    d.point((8, 8), fill=(230, 200, 110))
    save(im, STRUCT_TEX, "craftler_carpet")


def vent():
    """Slotted industrial air vent."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(309)
    noise_fill(d, rng, (104, 108, 114), 6)
    # Frame.
    d.rectangle([0, 0, 15, 15], outline=(72, 76, 82))
    # Louvre slots: dark slit + lit lower lip.
    for y in (3, 6, 9, 12):
        d.line([(3, y), (12, y)], fill=(40, 42, 48))
        d.line([(3, y + 1), (12, y + 1)], fill=(140, 144, 150))
    # Mounting screws.
    for x, y in ((1, 1), (14, 1), (1, 14), (14, 14)):
        d.point((x, y), fill=(60, 62, 68))
    save(im, STRUCT_TEX, "craftler_vent")


def rune_pillar():
    """Stone pillar carved with glowing cyan runes."""
    im = new_img()
    d = ImageDraw.Draw(im)
    rng = random.Random(310)
    noise_fill(d, rng, (96, 94, 98), 7)
    # Pillar shading: darker flanks, lighter core.
    for x in (1, 2, 13, 14):
        d.line([(x, 0), (x, 15)], fill=(74, 72, 76))
    for x in (4, 11):
        d.line([(x, 0), (x, 15)], fill=(112, 110, 116))
    # Carved rune glyphs (angular strokes) glowing cyan.
    glyphs = [
        [(7, 1), (8, 3), (7, 4)],
        [(9, 5), (7, 7), (9, 8)],
        [(7, 9), (9, 11), (7, 12)],
        [(8, 13), (8, 15)],
    ]
    for g in glyphs:
        d.line(g, fill=(70, 210, 226))
    # Bright rune cores.
    for x, y in ((7, 3), (8, 7), (8, 11), (8, 14)):
        d.point((x, y), fill=(170, 250, 255))
    save(im, STRUCT_TEX, "craftler_rune_pillar")


def main():
    for fn in (stone, cobble, wood, tree, grass_top, dirt):
        fn()
    for fn in (concrete, rusted_metal, ruin_stone, glow_core, grate,
               console, crate, stone_brick, metal_trim, vault_glass,
               neon_sign, lantern, bookshelf, forge, carpet, vent,
               rune_pillar):
        fn()


if __name__ == "__main__":
    main()