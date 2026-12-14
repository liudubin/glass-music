#!/usr/bin/env python3
"""Generate Glass Music image assets (app icon, launch backgrounds, onboarding logo).

Run from the repository root:  python tools/make_assets.py
Requires Pillow. All artwork is drawn procedurally so it can be regenerated at will.
"""
from __future__ import annotations

import math
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "GlassMusic", "Assets.xcassets")

# Glass Music palette
GRADIENT = [(58, 123, 255), (128, 86, 255), (236, 92, 168)]  # blue -> violet -> pink
LIGHT_BG = [(242, 245, 255), (228, 236, 255), (246, 232, 250)]
DARK_BG = [(14, 16, 30), (22, 24, 52), (44, 24, 60)]


def linear_gradient(size: tuple[int, int], stops: list[tuple[int, int, int]], angle: float = 135.0) -> Image.Image:
    """Diagonal multi-stop gradient."""
    w, h = size
    base = Image.new("RGB", (w, h))
    px = base.load()
    rad = math.radians(angle)
    dx, dy = math.cos(rad), math.sin(rad)
    # projection range of corners onto the gradient axis
    projections = [x * dx + y * dy for x in (0, w) for y in (0, h)]
    lo, hi = min(projections), max(projections)
    n = len(stops) - 1
    for y in range(h):
        for x in range(w):
            t = (x * dx + y * dy - lo) / (hi - lo)
            t = min(max(t, 0.0), 1.0) * n
            i = min(int(t), n - 1)
            f = t - i
            c0, c1 = stops[i], stops[i + 1]
            px[x, y] = tuple(int(c0[k] + (c1[k] - c0[k]) * f) for k in range(3))
    return base


def draw_note(draw: ImageDraw.ImageDraw, cx: float, cy: float, s: float, color) -> None:
    """Draw a double eighth-note (beamed pair) centred at (cx, cy). s = overall height."""
    # Heads (ellipses, slightly tilted by drawing wider than tall)
    head_w, head_h = 0.34 * s, 0.24 * s
    left_cx, right_cx = cx - 0.30 * s, cx + 0.30 * s
    head_cy = cy + 0.36 * s
    draw.ellipse((left_cx - head_w / 2, head_cy - head_h / 2, left_cx + head_w / 2, head_cy + head_h / 2), fill=color)
    draw.ellipse((right_cx - head_w / 2, head_cy - head_h / 2, right_cx + head_w / 2, head_cy + head_h / 2), fill=color)
    # Stems
    stem_w = 0.08 * s
    top = cy - 0.46 * s
    draw.rectangle((left_cx + head_w / 2 - stem_w, top, left_cx + head_w / 2, head_cy), fill=color)
    draw.rectangle((right_cx + head_w / 2 - stem_w, top, right_cx + head_w / 2, head_cy), fill=color)
    # Beam
    draw.rectangle((left_cx + head_w / 2 - stem_w, top, right_cx + head_w / 2, top + 0.16 * s), fill=color)


def app_icon(path: str, size: int = 1024) -> None:
    img = linear_gradient((size, size), GRADIENT, angle=120).convert("RGBA")
    # Soft ambient blobs for the "liquid" feel
    blobs = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bd = ImageDraw.Draw(blobs)
    bd.ellipse((-size * 0.25, -size * 0.35, size * 0.55, size * 0.45), fill=(255, 255, 255, 90))
    bd.ellipse((size * 0.45, size * 0.55, size * 1.25, size * 1.35), fill=(255, 160, 220, 110))
    blobs = blobs.filter(ImageFilter.GaussianBlur(size * 0.08))
    img = Image.alpha_composite(img, blobs)

    # Glass disc
    disc = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    dd = ImageDraw.Draw(disc)
    r = size * 0.36
    cx = cy = size / 2
    dd.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 255, 255, 70))
    dd.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(255, 255, 255, 170), width=int(size * 0.012))
    # Specular highlight arc
    dd.arc((cx - r * 0.98, cy - r * 0.98, cx + r * 0.98, cy + r * 0.98), start=200, end=320,
           fill=(255, 255, 255, 230), width=int(size * 0.03))
    img = Image.alpha_composite(img, disc)

    d = ImageDraw.Draw(img)
    draw_note(d, cx, cy - size * 0.01, size * 0.40, (255, 255, 255, 255))
    # Subtle shadow under the note for depth
    img.save(path, "PNG", optimize=True)


def launch_background(path: str, stops: list[tuple[int, int, int]], size: tuple[int, int] = (1290, 2796)) -> None:
    img = linear_gradient(size, stops, angle=160).convert("RGBA")
    w, h = size
    blobs = Image.new("RGBA", size, (0, 0, 0, 0))
    bd = ImageDraw.Draw(blobs)
    alpha = 70 if stops is LIGHT_BG else 90
    bd.ellipse((-w * 0.3, -h * 0.1, w * 0.7, h * 0.35), fill=(120, 150, 255, alpha))
    bd.ellipse((w * 0.4, h * 0.6, w * 1.3, h * 1.05), fill=(240, 120, 200, alpha))
    blobs = blobs.filter(ImageFilter.GaussianBlur(w * 0.12))
    img = Image.alpha_composite(img, blobs)
    d = ImageDraw.Draw(img)
    note_color = (255, 255, 255, 235) if stops is DARK_BG else (60, 70, 120, 230)
    draw_note(d, w / 2, h / 2, w * 0.22, note_color)
    img.save(path, "PNG", optimize=True)


def onboarding_logo(path: str, size: int = 320) -> None:
    grad = linear_gradient((size, size), GRADIENT, angle=120).convert("RGBA")
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size - 1, size - 1), radius=int(size * 0.24), fill=255)
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    img.paste(grad, (0, 0), mask)
    d = ImageDraw.Draw(img)
    draw_note(d, size / 2, size / 2 - size * 0.01, size * 0.42, (255, 255, 255, 255))
    img.save(path, "PNG", optimize=True)


def main() -> None:
    os.makedirs(ASSETS, exist_ok=True)
    app_icon(os.path.join(ASSETS, "AppIcon.appiconset", "AppIcon.png"))
    launch_background(os.path.join(ASSETS, "LaunchBackground.imageset", "launch-light.png"), LIGHT_BG)
    launch_background(os.path.join(ASSETS, "LaunchBackground.imageset", "launch-dark.png"), DARK_BG)
    onboarding_logo(os.path.join(ASSETS, "OnboardingLogo.imageset", "icon.png"))
    print("assets written to", ASSETS)


if __name__ == "__main__":
    main()
