#!/usr/bin/env python3
"""Generate crisp retro-RPG .ogg sound effects for Relicbound.

Synthesizes 16-bit mono PCM with the Python stdlib (wave, struct, math,
random), writes temporary WAVs, then muxes them into Ogg/Vorbis via ffmpeg.
If no ffmpeg binary is available, falls back to PyAV (which bundles a
libvorbis encoder).

Usage: python3 tools/gen_sounds.py
Output: mods/craftler_core/sounds/*.ogg
"""

import math
import os
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import wave

SR = 44100  # sample rate
HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "..", "mods", "craftler_core", "sounds")

random.seed(2026)


# ---------------------------------------------------------------------------
# Synthesis helpers (all return lists of float samples in [-1, 1])
# ---------------------------------------------------------------------------

def samples(duration):
    """Number of samples for duration seconds."""
    return int(SR * duration)


def sine(freq, dur, phase=0.0):
    t = 2.0 * math.pi / SR
    return [math.sin(t * freq * i + phase) for i in range(samples(dur))]


def square(freq, dur, duty=0.5):
    out = []
    t = 2.0 * math.pi / SR
    for i in range(samples(dur)):
        out.append(1.0 if (t * freq * i) % (2.0 * math.pi) < 2.0 * math.pi * duty else -1.0)
    return out


def triangle(freq, dur):
    out = []
    t = 2.0 * math.pi / SR
    for i in range(samples(dur)):
        ph = (t * freq * i) % (2.0 * math.pi) / (2.0 * math.pi)
        out.append(4.0 * abs(ph - 0.5) - 1.0)
    return out


def noise(dur):
    return [random.uniform(-1.0, 1.0) for _ in range(samples(dur))]


def env_ad(seq, attack=0.005, decay=None):
    """Linear attack + exponential-ish decay envelope (decay in seconds, None=hold)."""
    n = len(seq)
    a = max(1, int(SR * attack))
    d = samples(decay) if decay else 0
    out = list(seq)
    for i in range(min(a, n)):
        out[i] *= i / a
    if d > 0:
        end = n
        start = max(0, n - d)
        for i in range(start, n):
            # exponential fade to zero avoids clicks at the tail
            frac = (i - start) / max(1, n - start)
            out[i] *= (1.0 - frac) ** 2
    return out


def pitch_sweep(freq_a, freq_b, dur, kind="square"):
    """Constant-power glide between two pitches."""
    wave_fn = {"square": square, "sine": sine, "triangle": triangle}[kind]
    n = samples(dur)
    # approximate a sweep by concatenating short wave_fn grains
    grains = max(8, int(dur * 90))
    grain_len = n // grains
    out = []
    for g in range(grains):
        f = freq_a * (freq_b / freq_a) ** (g / max(1, grains - 1))
        seg = wave_fn(f, grain_len / SR)
        # tiny crossfade-free join is fine at these lengths with envelope on top
        out.extend(seg[:grain_len])
    return out


def mix(layers):
    """Sum layers (padded/aligned at index 0), clip to [-1, 1]."""
    n = max(len(layer) for layer in layers)
    out = [0.0] * n
    for layer in layers:
        for i, s in enumerate(layer):
            out[i] += s
    return [max(-1.0, min(1.0, v)) for v in out]


def silence(dur):
    return [0.0] * samples(dur)


# ---------------------------------------------------------------------------
# One-shot definitions: name -> sample list
# ---------------------------------------------------------------------------

def lowpass(seq, alpha=0.25):
    """Simple one-pole low-pass (alpha small = darker)."""
    out = []
    y = 0.0
    for x in seq:
        y += alpha * (x - y)
        out.append(y)
    return out


def build_sounds():
    sfx = {}

    # Digging stone/cracked surface: gritty short noise crackle.
    crack = env_ad(noise(0.14), 0.002, 0.14)
    grit = [c * (1 if random.random() < 0.6 else 0.3) for c in crack]
    sfx["default_dig_cracky"] = lowpass(grit, 0.5)

    # Node mined: satisfying "pop + thunk" (triangle blip drop + soft noise).
    pop = pitch_sweep(520, 180, 0.10, "triangle")
    sfx["default_dug_node"] = mix([env_ad(pop, 0.002, 0.10),
                                   env_ad(lowpass(noise(0.06), 0.2), 0.001, 0.06)])

    # Node placed: duller "tok".
    tok = square(150, 0.07)
    sfx["default_place_node"] = mix([env_ad(tok, 0.003, 0.07),
                                     env_ad(lowpass(noise(0.05), 0.15), 0.001, 0.05)])

    # Grass footstep: soft muffled rustle (dark filtered noise).
    sfx["default_grass_footstep"] = lowpass(env_ad(noise(0.09), 0.008, 0.09), 0.12)

    # Wood footstep: hollow knock (fast-decaying low sine + click).
    knock = env_ad(sine(140, 0.09), 0.001, 0.09)
    click = env_ad(noise(0.02), 0.001, 0.02)
    sfx["default_wood_footstep"] = mix([knock] + [click] * 4)

    # Stone footstep: brighter scuff (short mid-band noise burst).
    scuff = env_ad(lowpass(noise(0.07), 0.45), 0.003, 0.07)
    sfx["default_stone_footstep"] = scuff

    # Tool breaks: descending retro buzz (three falling square notes).
    notes = [square(f, 0.09, 0.35) for f in (620, 460, 300)]
    seq = []
    for i, nseq in enumerate(notes):
        if i:
            seq += silence(0.02)
        seq += env_ad(nseq, 0.002, 0.09)
    sfx["default_tool_breaks"] = seq

    # Bolt fire: quick rising square zap.
    zap = pitch_sweep(300, 1400, 0.16, "square")
    sfx["craftler_bolt"] = env_ad(zap, 0.002, 0.16)

    # Skill cast: airy chime whoosh (two soft sines + filtered swell).
    whoosh = lowpass(env_ad(noise(0.35), 0.18, 0.35), 0.3)
    chime = env_ad(mix([sine(880, 0.3), sine(1320, 0.3)]), 0.004, 0.3)
    sfx["craftler_skill"] = mix([whoosh, [c * 0.5 for c in chime]])

    # Level up: bright rising arpeggio (C5 E5 G5 C6) with echo tail.
    arp = []
    for f in (523.25, 659.25, 783.99, 1046.5):
        tone = env_ad(square(f, 0.12, 0.4), 0.002, 0.12)
        arp += tone + silence(0.015)
    tail = [c * 0.3 for c in arp[::-1]]  # echo flourish
    sfx["craftler_levelup"] = mix([arp, tail])

    # Portal: deep shimmering sweep with vibrato.
    base = pitch_sweep(80, 240, 0.9, "sine")
    vib = [v * (1.0 + 0.3 * math.sin(2.0 * math.pi * 6.0 * i / SR)) for i, v in enumerate(base)]
    shimmer = lowpass(env_ad(noise(0.9), 0.5, 0.9), 0.5)
    sfx["craftler_portal"] = mix([env_ad(vib, 0.25, 0.9), [c * 0.2 for c in shimmer]])

    return sfx


# ---------------------------------------------------------------------------
# WAV writing + OGG muxing
# ---------------------------------------------------------------------------

def write_wav(path, samples_list):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32767))
                          for s in samples_list)
        w.writeframes(frames)


def convert_with_ffmpeg(wav_path, ogg_path):
    subprocess.run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-i", wav_path,
        "-c:a", "vorbis", "-q:a", "4",
        ogg_path,
    ], check=True)


def convert_with_pyav(wav_path, ogg_path):
    """Fallback muxer when ffmpeg isn't installed (uses bundled libvorbis)."""
    import av

    inp = av.open(wav_path)
    # The native vorbis encoder is flagged experimental; strict=-2 unlocks it.
    out = av.open(ogg_path, "w", options={"strict": "-2"})
    resampler = av.AudioResampler(format="s16", layout="mono", rate=SR)
    stream = out.add_stream("vorbis", rate=SR)
    for frame in inp.decode(audio=0):
        for af in resampler.resample(frame):
            for packet in stream.encode(af):
                out.mux(packet)
    for packet in stream.encode(None):
        out.mux(packet)
    out.close()
    inp.close()


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    sfx = build_sounds()

    ffmpeg = shutil.which("ffmpeg")
    tmpdir = tempfile.mkdtemp(prefix="gen_sounds_")
    failures = []
    for name, data in sorted(sfx.items()):
        wav_path = os.path.join(tmpdir, name + ".wav")
        ogg_path = os.path.join(OUT_DIR, name + ".ogg")
        write_wav(wav_path, data)
        if ffmpeg:
            convert_with_ffmpeg(wav_path, ogg_path)
        else:
            convert_with_pyav(wav_path, ogg_path)
        kb = os.path.getsize(ogg_path) / 1024.0
        print("wrote %s (%.1f KiB)" % (os.path.relpath(ogg_path, HERE), kb))

    if not ffmpeg:
        try:
            shutil.rmtree(tmpdir)
        except OSError:
            pass
    else:
        for f in os.listdir(tmpdir):
            os.remove(os.path.join(tmpdir, f))
        os.rmdir(tmpdir)

    if failures:
        sys.exit(1)
    print("done: %d sounds" % len(sfx))


if __name__ == "__main__":
    main()