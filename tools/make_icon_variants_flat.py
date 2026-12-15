#!/usr/bin/env python3
"""Generate non-liquid (flat / gradient / neon) app icon candidates into work/icon-variants-flat/."""
from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageDraw, ImageFilter

import make_assets as A

OUT = os.path.join(A.ROOT, "work", "icon-variants-flat")


def _note_layer(s: int, cx: float, cy: float, scale: float, color) -> Image.Image:
    layer = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    A.draw_note(ImageDraw.Draw(layer), cx, cy, s * scale, color)
    return layer


def icon_minimal(s: int) -> Image.Image:
    img = A.gradient_image((s, s), [(74, 58, 255), (120, 78, 255), (206, 86, 226), (255, 106, 168)], angle=135).convert("RGBA")
    img = Image.alpha_composite(img, A.radial_layer((s, s), (s * 0.22, s * 0.18), s * 0.8, (255, 255, 255), 0.30, 2.0))
    # soft flat shadow
    shadow = _note_layer(s, s / 2 + s * 0.006, s / 2 + s * 0.022, 0.52, (20, 10, 70, 90)).filter(ImageFilter.GaussianBlur(s * 0.012))
    img = Image.alpha_composite(img, shadow)
    img = Image.alpha_composite(img, _note_layer(s, s / 2, s / 2, 0.52, (255, 255, 255, 255)))
    return img


def icon_dark_neon(s: int) -> Image.Image:
    img = A.gradient_image((s, s), [(8, 8, 24), (18, 14, 52), (42, 18, 90)], angle=160).convert("RGBA")
    img = Image.alpha_composite(img, A.radial_layer((s, s), (s * 0.20, s * 0.18), s * 0.85, (88, 120, 255), 0.42, 2.0))
    img = Image.alpha_composite(img, A.radial_layer((s, s), (s * 0.86, s * 0.86), s * 0.85, (255, 80, 180), 0.40, 2.0))
    # neon gradient note: draw mask on L, gradient as RGB, composite via mask
    mask = Image.new("L", (s, s), 0)
    A.draw_note(ImageDraw.Draw(mask), s / 2, s / 2, s * 0.50, 255)
    grad = A.gradient_image((s, s), [(110, 200, 255), (170, 120, 255), (255, 96, 190)], angle=130).convert("RGBA")
    note = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    note.paste(grad, (0, 0), mask)
    # glow
    glow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    glow.paste(Image.new("RGBA", (s, s), (255, 120, 220, 130)), (0, 0), mask)
    glow = glow.filter(ImageFilter.GaussianBlur(s * 0.045))
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, note)
    return img


def icon_pastel(s: int) -> Image.Image:
    img = A.gradient_image((s, s), [(255, 236, 246), (235, 232, 255), (210, 238, 255)], angle=150).convert("RGBA")
    img = Image.alpha_composite(img, A.radial_layer((s, s), (s * 0.78, s * 0.22), s * 0.75, (255, 190, 225), 0.55, 2.0))
    img = Image.alpha_composite(img, A.radial_layer((s, s), (s * 0.18, s * 0.82), s * 0.75, (170, 200, 255), 0.55, 2.0))
    shadow = _note_layer(s, s / 2 + s * 0.006, s / 2 + s * 0.020, 0.50, (90, 70, 170, 55)).filter(ImageFilter.GaussianBlur(s * 0.012))
    img = Image.alpha_composite(img, shadow)
    img = Image.alpha_composite(img, _note_layer(s, s / 2, s / 2, 0.50, (62, 48, 140, 255)))
    return img


def icon_solid_ring(s: int) -> Image.Image:
    img = A.gradient_image((s, s), [(30, 22, 78), (48, 32, 118), (70, 40, 150)], angle=150).convert("RGBA")
    # flat ring
    ring = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    r = s * 0.36
    cx = cy = s / 2
    ImageDraw.Draw(ring).ellipse((cx - r, cy - r, cx + r, cy + r), outline=(255, 255, 255, 235), width=int(s * 0.028))
    img = Image.alpha_composite(img, ring)
    img = Image.alpha_composite(img, _note_layer(s, s / 2, s / 2, 0.40, (255, 255, 255, 255)))
    return img


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    variants = [
        ("icon-1-minimal.png", icon_minimal),
        ("icon-2-neon.png", icon_dark_neon),
        ("icon-3-pastel.png", icon_pastel),
        ("icon-4-solid-ring.png", icon_solid_ring),
    ]
    for name, fn in variants:
        path = os.path.join(OUT, name)
        fn(1024).convert("RGB").save(path, "PNG", optimize=True)
        print("wrote", path)


if __name__ == "__main__":
    main()
