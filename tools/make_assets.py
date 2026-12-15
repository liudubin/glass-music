#!/usr/bin/env python3
"""Generate Glass Music image assets (app icon, launch backgrounds, onboarding logo).

Run from the repository root:  python tools/make_assets.py
Requires Pillow + numpy. All artwork is drawn procedurally so it can be regenerated at will.
"""
from __future__ import annotations

import math
import os

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "GlassMusic", "Assets.xcassets")

# Glass Music palette
ICON_BG = [(33, 17, 102), (75, 49, 204), (150, 72, 226), (255, 102, 170)]
LIGHT_BG = [(242, 245, 255), (228, 236, 255), (246, 232, 250)]
DARK_BG = [(14, 16, 30), (22, 24, 52), (44, 24, 60)]


def gradient_image(size: tuple[int, int], stops: list[tuple[int, int, int]], angle: float = 135.0) -> Image.Image:
    """Smooth multi-stop diagonal gradient (numpy-accelerated)."""
    w, h = size
    x = np.linspace(0.0, 1.0, w, dtype=np.float32)
    y = np.linspace(0.0, 1.0, h, dtype=np.float32)
    gx, gy = np.meshgrid(x, y)
    rad = math.radians(angle)
    dx, dy = math.cos(rad), math.sin(rad)
    t = gx * dx + gy * dy
    t = (t - t.min()) / (t.max() - t.min())
    n = len(stops) - 1
    tt = t * n
    out = np.zeros((h, w, 3), dtype=np.float32)
    for i in range(n):
        c0 = np.array(stops[i], dtype=np.float32)
        c1 = np.array(stops[i + 1], dtype=np.float32)
        f = np.clip(tt - i, 0.0, 1.0)[..., None]
        seg = c0 + (c1 - c0) * f
        mask = ((tt >= i) & (tt <= i + 1))[..., None]
        out = np.where(mask, seg, out)
    out = np.where((tt >= n)[..., None], np.array(stops[-1], dtype=np.float32), out)
    return Image.fromarray(out.clip(0, 255).astype(np.uint8), "RGB")


def radial_layer(size: tuple[int, int], center: tuple[float, float], radius: float,
                 rgb: tuple[int, int, int], max_alpha: float, power: float = 2.0) -> Image.Image:
    """Soft radial glow overlay (RGBA)."""
    w, h = size
    x = np.arange(w, dtype=np.float32)[None, :]
    y = np.arange(h, dtype=np.float32)[:, None]
    cx, cy = center
    d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / max(radius, 1e-3)
    a = (np.clip(1.0 - d, 0.0, 1.0) ** power * max_alpha * 255.0).clip(0, 255).astype(np.uint8)
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[..., 0] = rgb[0]
    rgba[..., 1] = rgb[1]
    rgba[..., 2] = rgb[2]
    rgba[..., 3] = a
    return Image.fromarray(rgba, "RGBA")


def ellipse_mask(size: tuple[int, int], box: tuple[float, float, float, float]) -> Image.Image:
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).ellipse(box, fill=255)
    return m


def rounded_mask(size: tuple[int, int], box: tuple[float, float, float, float], radius: float) -> Image.Image:
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle(box, radius=radius, fill=255)
    return m


def masked(layer: Image.Image, mask: Image.Image) -> Image.Image:
    layer = layer.copy()
    layer.putalpha(ImageChops.multiply(layer.getchannel("A"), mask))
    return layer


def draw_note(draw: ImageDraw.ImageDraw, cx: float, cy: float, s: float, color) -> None:
    """Draw a double eighth-note (beamed pair) centred at (cx, cy). s = overall height."""
    head_w, head_h = 0.34 * s, 0.24 * s
    left_cx, right_cx = cx - 0.30 * s, cx + 0.30 * s
    head_cy = cy + 0.36 * s
    draw.ellipse((left_cx - head_w / 2, head_cy - head_h / 2, left_cx + head_w / 2, head_cy + head_h / 2), fill=color)
    draw.ellipse((right_cx - head_w / 2, head_cy - head_h / 2, right_cx + head_w / 2, head_cy + head_h / 2), fill=color)
    stem_w = 0.08 * s
    top = cy - 0.46 * s
    draw.rectangle((left_cx + head_w / 2 - stem_w, top, left_cx + head_w / 2, head_cy), fill=color)
    draw.rectangle((right_cx + head_w / 2 - stem_w, top, right_cx + head_w / 2, head_cy), fill=color)
    draw.rectangle((left_cx + head_w / 2 - stem_w, top, right_cx + head_w / 2, top + 0.16 * s), fill=color)


def glass_lens(img: Image.Image, center: tuple[float, float], radius: float,
               dark: bool = False) -> Image.Image:
    """Composite a translucent 'liquid glass' circular lens with rim/sheen/refraction."""
    size = img.size
    s = size[0]
    cx, cy = center
    r = radius

    # soft drop shadow below the lens
    shadow = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse(
        (cx - r * 1.02, cy - r * 0.88 + s * 0.035, cx + r * 1.02, cy + r * 1.10 + s * 0.035),
        fill=(10, 6, 40, 150 if not dark else 190),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(s * 0.045))
    img = Image.alpha_composite(img, shadow)

    mask = ellipse_mask(size, (cx - r, cy - r, cx + r, cy + r))
    body = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(body).ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 255, 255, 30 if dark else 40))

    # top sheen
    sheen = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(sheen).ellipse(
        (cx - r * 0.95, cy - r * 1.06, cx + r * 0.95, cy - r * 0.02),
        fill=(255, 255, 255, 120 if not dark else 90),
    )
    sheen = sheen.filter(ImageFilter.GaussianBlur(s * 0.03))
    body = Image.alpha_composite(body, masked(sheen, mask))

    # bottom colored refraction
    refract = Image.new("RGBA", size, (0, 0, 0, 0))
    rd = ImageDraw.Draw(refract)
    rd.ellipse((cx - r * 0.9, cy + r * 0.2, cx + r * 0.95, cy + r * 1.12), fill=(255, 130, 200, 100))
    rd.ellipse((cx - r * 1.05, cy + r * 0.05, cx + r * 0.15, cy + r * 0.85), fill=(110, 180, 255, 85))
    refract = refract.filter(ImageFilter.GaussianBlur(s * 0.055))
    body = Image.alpha_composite(body, masked(refract, mask))

    # outer rim + inner rim
    rim = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(rim).ellipse((cx - r, cy - r, cx + r, cy + r), outline=(255, 255, 255, 215), width=max(2, int(s * 0.011)))
    body = Image.alpha_composite(body, masked(rim, mask))
    inner = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(inner).ellipse((cx - r * 0.92, cy - r * 0.92, cx + r * 0.92, cy + r * 0.92),
                                  outline=(255, 255, 255, 70), width=max(1, int(s * 0.004)))
    body = Image.alpha_composite(body, inner)

    # elongated specular highlight
    spec = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(spec).ellipse(
        (cx - r * 0.72, cy - r * 0.86, cx - r * 0.02, cy - r * 0.48),
        fill=(255, 255, 255, 175),
    )
    spec = spec.filter(ImageFilter.GaussianBlur(s * 0.012)).rotate(-18, center=(cx, cy), resample=Image.BICUBIC)
    body = Image.alpha_composite(body, masked(spec, mask))

    # small glint
    glint = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(glint).ellipse((cx + r * 0.42, cy + r * 0.08, cx + r * 0.57, cy + r * 0.23),
                                  fill=(255, 255, 255, 155))
    glint = glint.filter(ImageFilter.GaussianBlur(s * 0.008))
    body = Image.alpha_composite(body, masked(glint, mask))

    return Image.alpha_composite(img, body)


def app_icon(path: str, size: int = 1024) -> None:
    s = size
    img = gradient_image((s, s), ICON_BG, angle=140).convert("RGBA")
    img = Image.alpha_composite(img, radial_layer((s, s), (s * 0.20, s * 0.16), s * 0.62, (170, 190, 255), 0.55, 2.2))
    img = Image.alpha_composite(img, radial_layer((s, s), (s * 0.86, s * 0.88), s * 0.58, (255, 150, 210), 0.60, 2.0))
    img = Image.alpha_composite(img, radial_layer((s, s), (s * 0.80, s * 0.14), s * 0.42, (120, 205, 255), 0.40, 2.0))

    cx = cy = s / 2
    r = s * 0.335
    img = glass_lens(img, (cx, cy), r, dark=True)

    # glassy music note (shadow + white)
    nshadow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    draw_note(ImageDraw.Draw(nshadow), cx + s * 0.006, cy + s * 0.032, s * 0.38, (10, 6, 40, 120))
    nshadow = nshadow.filter(ImageFilter.GaussianBlur(s * 0.012))
    img = Image.alpha_composite(img, nshadow)
    note = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    draw_note(ImageDraw.Draw(note), cx, cy + s * 0.012, s * 0.38, (255, 255, 255, 248))
    img = Image.alpha_composite(img, note)

    # floating droplets
    drops = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    dd = ImageDraw.Draw(drops)
    for dx, dy, dr in [(0.155, 0.735, 0.042), (0.835, 0.245, 0.030), (0.785, 0.80, 0.024), (0.20, 0.225, 0.022)]:
        bx, by, br = dx * s, dy * s, dr * s
        dd.ellipse((bx - br, by - br, bx + br, by + br), fill=(255, 255, 255, 58))
        dd.arc((bx - br, by - br, bx + br, by + br), start=200, end=340, fill=(255, 255, 255, 225),
               width=max(2, int(s * 0.004)))
    drops = drops.filter(ImageFilter.GaussianBlur(s * 0.0012))
    img = Image.alpha_composite(img, drops)

    img.convert("RGB").save(path, "PNG", optimize=True)


def _load_font(size: int):
    candidates = [
        r"C:\Windows\Fonts\segoeuib.ttf",
        r"C:\Windows\Fonts\arialbd.ttf",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except Exception:
                continue
    return None


def launch_background(path: str, stops: list[tuple[int, int, int]], dark: bool = False,
                      size: tuple[int, int] = (1290, 2796)) -> None:
    w, h = size
    img = gradient_image(size, stops, angle=165).convert("RGBA")
    if dark:
        img = Image.alpha_composite(img, radial_layer(size, (w * 0.20, h * 0.20), w * 1.05, (120, 110, 255), 0.55, 2.2))
        img = Image.alpha_composite(img, radial_layer(size, (w * 0.88, h * 0.82), w * 1.05, (255, 120, 190), 0.45, 2.2))
        img = Image.alpha_composite(img, radial_layer(size, (w * 0.78, h * 0.12), w * 0.65, (90, 190, 255), 0.38, 2.0))
    else:
        img = Image.alpha_composite(img, radial_layer(size, (w * 0.18, h * 0.18), w * 1.05, (255, 255, 255), 0.65, 2.0))
        img = Image.alpha_composite(img, radial_layer(size, (w * 0.88, h * 0.82), w * 1.05, (255, 160, 225), 0.50, 2.0))
        img = Image.alpha_composite(img, radial_layer(size, (w * 0.78, h * 0.14), w * 0.6, (150, 200, 255), 0.45, 2.0))

    # glass squircle logo
    side = w * 0.52
    cx, cy = w / 2, h * 0.40
    box = (cx - side / 2, cy - side / 2, cx + side / 2, cy + side / 2)
    radius = side * 0.27

    shadow = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (box[0], box[1] + side * 0.06, box[2], box[3] + side * 0.06), radius=radius, fill=(20, 15, 60, 130)
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(side * 0.06))
    img = Image.alpha_composite(img, shadow)

    mask = rounded_mask(size, box, radius)
    body = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(body).rounded_rectangle(box, radius=radius, fill=(255, 255, 255, 34 if dark else 48))

    sheen = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(sheen).ellipse(
        (box[0] - side * 0.1, box[1] - side * 0.38, box[2] + side * 0.1, box[1] + side * 0.55),
        fill=(255, 255, 255, 120 if not dark else 94),
    )
    sheen = sheen.filter(ImageFilter.GaussianBlur(side * 0.06))
    body = Image.alpha_composite(body, masked(sheen, mask))

    refract = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(refract).ellipse(
        (box[0] - side * 0.05, box[3] - side * 0.5, box[2] + side * 0.05, box[3] + side * 0.35),
        fill=(255, 140, 205, 96 if not dark else 80),
    )
    refract = refract.filter(ImageFilter.GaussianBlur(side * 0.08))
    body = Image.alpha_composite(body, masked(refract, mask))

    rim = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(rim).rounded_rectangle(box, radius=radius, outline=(255, 255, 255, 210), width=max(2, int(side * 0.014)))
    body = Image.alpha_composite(body, rim)
    img = Image.alpha_composite(img, body)

    # note with shadow
    nshadow = Image.new("RGBA", size, (0, 0, 0, 0))
    draw_note(ImageDraw.Draw(nshadow), cx + side * 0.008, cy + side * 0.022, side * 0.50, (10, 6, 40, 100))
    nshadow = nshadow.filter(ImageFilter.GaussianBlur(side * 0.016))
    img = Image.alpha_composite(img, nshadow)
    note = Image.new("RGBA", size, (0, 0, 0, 0))
    draw_note(ImageDraw.Draw(note), cx, cy + side * 0.012, side * 0.50, (255, 255, 255, 245))
    img = Image.alpha_composite(img, note)

    # wordmark
    font = _load_font(int(w * 0.062))
    if font is not None:
        text = "Glass Music"
        probe = ImageDraw.Draw(img)
        bbox = probe.textbbox((0, 0), text, font=font)
        tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
        tx = (w - tw) / 2 - bbox[0]
        ty = cy + side / 2 + w * 0.12
        shadow_text = Image.new("RGBA", size, (0, 0, 0, 0))
        ImageDraw.Draw(shadow_text).text((tx, ty + 6), text, font=font, fill=(10, 6, 40, 90))
        shadow_text = shadow_text.filter(ImageFilter.GaussianBlur(8))
        img = Image.alpha_composite(img, shadow_text)
        ImageDraw.Draw(img).text((tx, ty), text, font=font, fill=(255, 255, 255, 240) if dark else (60, 48, 130, 235))

    img.convert("RGB").save(path, "PNG", optimize=True)


def onboarding_logo(path: str, size: int = 320) -> None:
    img = gradient_image((size, size), ICON_BG, angle=140).convert("RGBA")
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size - 1, size - 1), radius=int(size * 0.24), fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    out = glass_lens(out, (size / 2, size / 2), size * 0.34, dark=True)
    note = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw_note(ImageDraw.Draw(note), size / 2, size / 2, size * 0.40, (255, 255, 255, 248))
    out = Image.alpha_composite(out, note)
    out.save(path, "PNG", optimize=True)


def main() -> None:
    os.makedirs(ASSETS, exist_ok=True)
    app_icon(os.path.join(ASSETS, "AppIcon.appiconset", "AppIcon.png"))
    launch_background(os.path.join(ASSETS, "LaunchBackground.imageset", "launch-light.png"), LIGHT_BG, dark=False)
    launch_background(os.path.join(ASSETS, "LaunchBackground.imageset", "launch-dark.png"), DARK_BG, dark=True)
    onboarding_logo(os.path.join(ASSETS, "OnboardingLogo.imageset", "icon.png"))
    print("assets written to", ASSETS)


if __name__ == "__main__":
    main()
