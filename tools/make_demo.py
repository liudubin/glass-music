#!/usr/bin/env python3
"""Generate demo assets for the UI-test / screenshot mode.

Creates three short original audio clips (WAV, mono 22.05 kHz, 15 s) and three
600x600 cover images under GlassMusic/Demo/. Run from the repository root:

    python tools/make_demo.py
"""
from __future__ import annotations

import math
import os
import struct
import wave

from PIL import Image, ImageDraw, ImageFilter

from make_assets import draw_note, linear_gradient

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "GlassMusic", "Demo")

SAMPLE_RATE = 22050
DURATION = 15.0

# Each track: (name, chords as lists of midi notes, tempo bpm)
TRACKS = [
    ("demo-1", [[60, 64, 67, 72], [62, 65, 69, 74], [64, 67, 71, 76], [60, 64, 67, 72]], 96),   # C  G  Am C-ish
    ("demo-2", [[57, 60, 64, 69], [55, 59, 62, 67], [53, 57, 60, 65], [55, 59, 62, 67]], 84),   # A  G  F  G
    ("demo-3", [[50, 53, 57, 62], [52, 55, 59, 64], [55, 59, 62, 67], [48, 52, 55, 60]], 72),   # D  E  G  C
]

COVERS = [
    ("demo-cover-1", [(255, 170, 90), (255, 120, 140), (120, 90, 255)]),
    ("demo-cover-2", [(40, 120, 200), (80, 200, 220), (230, 240, 255)]),
    ("demo-cover-3", [(20, 20, 60), (90, 40, 140), (240, 90, 160)]),
]


def midi_hz(note: int) -> float:
    return 440.0 * (2.0 ** ((note - 69) / 12.0))


def render_track(chords, bpm: float) -> bytes:
    n = int(SAMPLE_RATE * DURATION)
    samples = [0.0] * n
    beat = 60.0 / bpm
    bar = beat * 4  # one chord per bar
    for bar_index, start in enumerate(fr for fr in (i * bar for i in range(int(DURATION / bar) + 1))):
        if start >= DURATION:
            break
        chord = chords[bar_index % len(chords)]
        end = min(start + bar, DURATION)
        i0, i1 = int(start * SAMPLE_RATE), int(end * SAMPLE_RATE)
        length = i1 - i0
        for k, i in enumerate(range(i0, i1)):
            t = i / SAMPLE_RATE
            pos = k / max(length - 1, 1)
            # slow swell across the bar
            env = math.sin(math.pi * pos) ** 0.7
            value = 0.0
            for idx, note in enumerate(chord):
                f = midi_hz(note)
                amp = 0.32 if idx == 0 else 0.18
                # fundamental + soft second harmonic
                value += amp * (math.sin(2 * math.pi * f * t) + 0.25 * math.sin(2 * math.pi * 2 * f * t))
            # gentle pulse on each beat (soft arpeggio shimmer)
            pulse_phase = ((t - start) % beat) / beat
            pulse = math.exp(-pulse_phase * 6.0) * 0.18
            value += pulse * math.sin(2 * math.pi * midi_hz(chord[2] + 12) * t)
            samples[i] += value * env
    # normalise to -3 dBFS with 0.4 s fades
    peak = max(abs(s) for s in samples) or 1.0
    fade = int(0.4 * SAMPLE_RATE)
    out = bytearray()
    for i, s in enumerate(samples):
        g = 0.7 * s / peak
        if i < fade:
            g *= i / fade
        if i > n - fade:
            g *= (n - i) / fade
        out += struct.pack("<h", int(max(-1.0, min(1.0, g)) * 32767))
    return bytes(out)


def make_cover(name: str, stops) -> None:
    size = 600
    img = linear_gradient((size, size), stops, angle=135).convert("RGBA")
    blobs = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bd = ImageDraw.Draw(blobs)
    bd.ellipse((-size * 0.2, size * 0.5, size * 0.6, size * 1.3), fill=(255, 255, 255, 80))
    bd.ellipse((size * 0.5, -size * 0.3, size * 1.2, size * 0.5), fill=(255, 255, 255, 70))
    blobs = blobs.filter(ImageFilter.GaussianBlur(size * 0.09))
    img = Image.alpha_composite(img, blobs)
    d = ImageDraw.Draw(img)
    d.ellipse((size * 0.25, size * 0.25, size * 0.75, size * 0.75), fill=(255, 255, 255, 60),
              outline=(255, 255, 255, 160), width=6)
    draw_note(d, size / 2, size / 2, size * 0.28, (255, 255, 255, 255))
    img.convert("RGB").save(os.path.join(OUT, f"{name}.png"), "PNG", optimize=True)


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for name, chords, bpm in TRACKS:
        pcm = render_track(chords, bpm)
        with wave.open(os.path.join(OUT, f"{name}.wav"), "wb") as wav:
            wav.setnchannels(1)
            wav.setsampwidth(2)
            wav.setframerate(SAMPLE_RATE)
            wav.writeframes(pcm)
        print("wrote", name, len(pcm) // 1024, "KB")
    for name, stops in COVERS:
        make_cover(name, stops)
        print("wrote", name)


if __name__ == "__main__":
    main()
