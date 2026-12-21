#!/usr/bin/env python3
"""Audit all .png, .b3d, and .ogg assets referenced by Relicbound's custom mods.

Fails with exit code 1 if any literal texture, model, or sound asset referenced
in mods/craftler_* or mods/default is missing from the repository.
"""

import glob
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODS = os.path.join(ROOT, "mods")

# Collect every shipped asset across all mods (including vendored base mods).
textures = set()
models = set()
sounds = set()

for path in glob.glob(os.path.join(MODS, "*", "textures", "**", "*.png"), recursive=True):
    textures.add(os.path.basename(path))
for path in glob.glob(os.path.join(MODS, "*", "models", "**", "*.b3d"), recursive=True):
    models.add(os.path.basename(path))
for path in glob.glob(os.path.join(MODS, "*", "sounds", "**", "*.ogg"), recursive=True):
    base = os.path.basename(path)
    sounds.add(base)
    # Luanti resolves "foo" to "foo.ogg", "foo.1.ogg", "foo.2.ogg", etc.
    stem = re.sub(r"(\.\d+)?\.ogg$", "", base)
    sounds.add(stem)

PNG_RE = re.compile(r'"([A-Za-z0-9_.-]+\.png)"')
B3D_RE = re.compile(r'"([A-Za-z0-9_.-]+\.b3d)"')
SOUND_RE = re.compile(r'sound_play\s*\(\s*"([A-Za-z0-9_.-]+)"')

missing = []
lua_files = sorted(
    glob.glob(os.path.join(MODS, "craftler_*", "*.lua"))
    + glob.glob(os.path.join(MODS, "default", "*.lua"))
)

for lf in lua_files:
    rel = os.path.relpath(lf, ROOT)
    with open(lf, "r", encoding="utf-8") as fh:
        for lineno, line in enumerate(fh, 1):
            stripped = line.lstrip()
            if stripped.startswith("--"):
                continue
            for tex in PNG_RE.findall(line):
                if tex not in textures:
                    missing.append(f"{rel}:{lineno}: missing texture {tex}")
            for mdl in B3D_RE.findall(line):
                if mdl not in models:
                    missing.append(f"{rel}:{lineno}: missing model {mdl}")
            for snd in SOUND_RE.findall(line):
                if snd not in sounds:
                    missing.append(f"{rel}:{lineno}: missing sound {snd}.ogg")

if missing:
    print("ASSET AUDIT FAILED:")
    for m in missing:
        print("  -", m)
    sys.exit(1)

print(
    f"ASSET AUDIT PASSED ({len(lua_files)} Lua files checked; "
    f"{len(textures)} textures, {len(models)} models, {len(sounds)} sound keys indexed)"
)
