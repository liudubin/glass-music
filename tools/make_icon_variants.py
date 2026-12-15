#!/usr/bin/env python3
"""Generate several liquid-glass app icon candidates into work/icon-variants/."""
from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageChops, ImageDraw, ImageFilter

import make_assets as A

OUT = os.path.join(A.ROOT, "work", "icon-variants")


def base_canvas(s: int) -> Image.Image:
    img = A.gradient_image((s, s), A.ICON_BG, angle=140).convert("RGBA")
    img = Image.alpha_composite(img, A.radial_layer((s, s), (s * 0.20, s * 0.16), s * 0.62, (170, 190, 255), 0.55, 2.2))
    img = Image.alpha_composite(img, A.radial_layer((s, s), (s * 0.86, s * 0.88), s * 0.58, (255, 150, 210), 0.60, 2.0))
    img = Image.alpha_composite(img, A.radial_layer((s, s), (s * 0.80, s * 0.14), s * 0.42, (120, 205, 255), 0.40, 2.0))
    return img


def add_note(img: Image.Image, cx: float, cy: float, s: int, scale: float = 0.38) -> Image.Image:
    nshadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    A.draw_note(ImageDraw.Draw(nshadow), cx + s * 0.006, cy + s * 0.032, s * scale, (10, 6, 40, 120))
    nshadow = nshadow.filter(ImageFilter.GaussianBlur(s * 0.012))
    img = Image.alpha_composite(img, nshadow)
    note = Image.new("RGBA", img.size, (0, 0, 0, 0))
    A.draw_note(ImageDraw.Draw(note), cx, cy + s * 0.012, s * scale, (255, 255, 255, 248))
    return Image.alpha_composite(img, note)


def add_drops(img: Image.Image, s: int) -> Image.Image:
    drops = Image.new("RGBA", img.size, (0, 0, 0, 0))
    dd = ImageDraw.Draw(drops)
    for dx, dy, dr in [(0.155, 0.735, 0.042), (0.835, 0.245, 0.030), (0.785, 0.80, 0.024), (0.20, 0.225, 0.022)]:
        bx, by, br = dx * s, dy * s, dr * s
        dd.ellipse((bx - br, by - br, bx + br, by + br), fill=(255, 255, 255, 58))
        dd.arc((bx - br, by - br, bx + br, by + br), start=200, end=340, fill=(255, 255, 255, 225), width=max(2, int(s * 0.004)))
    drops = drops.filter(ImageFilter.GaussianBlur(s * 0.0012))
    return Image.alpha_composite(img, drops)


def glass_shape(img: Image.Image, shape: str, dark: bool = True) -> Image.Image:
    """Apply a liquid-glass treatment to a shape mask built over the canvas."""
    s = img.size[0]
    cx = cy = s / 2
    size_mask = (s, s)
    if shape == "squircle":
        side = s * 0.66
        box = (cx - side / 2, cy - side / 2, cx + side / 2, cy + side / 2)
        radius = side * 0.28
        mask = A.rounded_mask(size_mask, box, radius)
        bounds = box
    elif shape == "blob":
        # organic liquid blob = union of overlapping circles, smoothed
        raw = Image.new("L", size_mask, 0)
        rd = ImageDraw.Draw(raw)
        rd.ellipse((cx - s * 0.34, cy - s * 0.36, cx + s * 0.30, cy + s * 0.26), fill=255)
        rd.ellipse((cx - s * 0.30, cy - s * 0.10, cx + s * 0.36, cy + s * 0.36), fill=255)
        rd.ellipse((cx - s * 0.20, cy - s * 0.42, cx + s * 0.22, cy + s * 0.22), fill=255)
        raw = raw.filter(ImageFilter.GaussianBlur(s * 0.045))
        mask = raw.point(lambda v: 255 if v > 128 else 0)
        bounds = (cx - s * 0.36, cy - s * 0.44, cx + s * 0.37, cy + s * 0.38)
    else:  # disc
        r = s * 0.335
        box = (cx - r, cy - r, cx + r, cy + r)
        mask = A.ellipse_mask(size_mask, box)
        bounds = box

    # shadow
    shadow = Image.new("RGBA", size_mask, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse(
        (bounds[0], bounds[1] + s * 0.05, bounds[2], bounds[3] + s * 0.07), fill=(10, 6, 40, 150)
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(s * 0.05))
    img = Image.alpha_composite(img, shadow)

    body = Image.new("RGBA", size_mask, (0, 0, 0, 0))
    ImageDraw.Draw(body).bitmap((0, 0), mask, fill=(255, 255, 255, 36))

    sheen = Image.new("RGBA", size_mask, (0, 0, 0, 0))
    ImageDraw.Draw(sheen).ellipse(
        (bounds[0] - s * 0.05, bounds[1] - s * 0.18, bounds[2] + s * 0.05, bounds[1] + (bounds[3] - bounds[1]) * 0.52),
        fill=(255, 255, 255, 118),
    )
    sheen = sheen.filter(ImageFilter.GaussianBlur(s * 0.035))
    body = Image.alpha_composite(body, A.masked(sheen, mask))

    refract = Image.new("RGBA", size_mask, (0, 0, 0, 0))
    ImageDraw.Draw(refract).ellipse(
        (bounds[0] - s * 0.03, bounds[3] - (bounds[3] - bounds[1]) * 0.45, bounds[2] + s * 0.03, bounds[3] + s * 0.05),
        fill=(255, 130, 200, 96),
    )
    refract = refract.filter(ImageFilter.GaussianBlur(s * 0.055))
    body = Image.alpha_composite(body, A.masked(refract, mask))

    rim = Image.new("RGBA", size_mask, (0, 0, 0, 0))
    if shape == "squircle":
        ImageDraw.Draw(rim).rounded_rectangle(bounds, radius=(bounds[3] - bounds[1]) * 0.28, outline=(255, 255, 255, 215), width=max(2, int(s * 0.012)))
    elif shape == "blob":
        rim = Image.new("RGBA", size_mask, (0, 0, 0, 0))
        # outline = dilate(mask) - mask
        blur = mask.filter(ImageFilter.GaussianBlur(s * 0.008))
        rim = Image.new("RGBA", size_mask, (0, 0, 0, 0))
        outline = ImageChops.subtract(mask.filter(ImageFilter.MaxFilter(9)), mask)
        rim.paste((255, 255, 255, 215), (0, 0), outline)
    else:
        ImageDraw.Draw(rim).ellipse(bounds, outline=(255, 255, 255, 215), width=max(2, int(s * 0.011)))
    body = Image.alpha_composite(body, rim)
    inner = Image.new("RGBA", size_mask, (0, 0, 0, 0))
    if shape == "squircle":
        inset = (bounds[0] + s * 0.022, bounds[1] + s * 0.022, bounds[2] - s * 0.022, bounds[3] - s * 0.022)
        ImageDraw.Draw(inner).rounded_rectangle(inset, radius=(inset[3] - inset[1]) * 0.27, outline=(255, 255, 255, 62), width=max(1, int(s * 0.004)))
    elif shape == "disc":
        ImageDraw.Draw(inner).ellipse((bounds[0] + s * 0.03, bounds[1] + s * 0.03, bounds[2] - s * 0.03, bounds[3] - s * 0.03), outline=(255, 255, 255, 70), width=max(1, int(s * 0.004)))
    body = Image.alpha_composite(body, inner)

    # specular highlight (generic)
    spec = Image.new("RGBA", size_mask, (0, 0, 0, 0))
    ImageDraw.Draw(spec).ellipse(
        (cx - s * 0.25, bounds[1] + (bounds[3] - bounds[1]) * 0.10, cx - s * 0.01, bounds[1] + (bounds[3] - bounds[1]) * 0.34),
        fill=(255, 255, 255, 175),
    )
    spec = spec.filter(ImageFilter.GaussianBlur(s * 0.012)).rotate(-18, center=(cx, cy), resample=Image.BICUBIC)
    body = Image.alpha_composite(body, A.masked(spec, mask))

    return Image.alpha_composite(img, body)


def variant_a(s: int) -> Image.Image:
    img = base_canvas(s)
    img = A.glass_lens(img, (s / 2, s / 2), s * 0.335, dark=True)
    img = add_note(img, s / 2, s / 2, s, 0.38)
    return add_drops(img, s)


def variant_b(s: int) -> Image.Image:
    img = base_canvas(s)
    img = glass_shape(img, "squircle", dark=True)
    img = add_note(img, s / 2, s / 2, s, 0.40)
    return add_drops(img, s)


def variant_c(s: int) -> Image.Image:
    img = base_canvas(s)
    img = A.glass_lens(img, (s / 2, s / 2), s * 0.345, dark=True)
    # vinyl-like glass rings
    rings = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rings)
    cx = cy = s / 2
    for frac, alpha in [(0.78, 90), (0.62, 70), (0.46, 60)]:
        rr = s * 0.345 * frac
        rd.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), outline=(255, 255, 255, alpha), width=max(2, int(s * 0.005)))
    mask = A.ellipse_mask((s, s), (cx - s * 0.335, cy - s * 0.335, cx + s * 0.335, cy + s * 0.335))
    img = Image.alpha_composite(img, A.masked(rings, mask))
    img = add_note(img, s / 2, s / 2, s, 0.30)
    return add_drops(img, s)


def variant_d(s: int) -> Image.Image:
    img = base_canvas(s)
    img = glass_shape(img, "blob", dark=True)
    img = add_note(img, s / 2, s / 2, s, 0.38)
    return add_drops(img, s)


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for name, fn in [("icon-a-lens.png", variant_a), ("icon-b-tile.png", variant_b), ("icon-c-vinyl.png", variant_c), ("icon-d-blob.png", variant_d)]:
        img = fn(1024)
        path = os.path.join(OUT, name)
        img.convert("RGB").save(path, "PNG", optimize=True)
        print("wrote", path)


if __name__ == "__main__":
    main()
