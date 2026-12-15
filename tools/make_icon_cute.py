#!/usr/bin/env python3
"""Generate soft & cute (软萌可爱) app icon candidates into work/icon-variants-cute/."""
from __future__ import annotations

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageChops, ImageDraw, ImageFilter

import make_assets as A

OUT = os.path.join(A.ROOT, "work", "icon-variants-cute")
SS = 2  # supersample factor


def canvas(stops, angle, glow=((0.25, 0.20, 0.80, (255, 255, 255), 0.38),)):
    s = 1024
    img = A.gradient_image((s, s), stops, angle=angle).convert("RGBA")
    for gx, gy, gr, color, alpha in glow:
        img = Image.alpha_composite(img, A.radial_layer((s, s), (gx * s, gy * s), gr * s, color, alpha, 2.0))
    return img


def shadow_layer(size, draw_fn, blur, alpha=110, offset=(0, 18)):
    s = size[0]
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    draw_fn(draw, (40, 30, 70, alpha), offset)
    return layer.filter(ImageFilter.GaussianBlur(blur))


def soft_shape_layer(size, draw_fn, fill=(255, 255, 255, 255), blur=14):
    """Draw white-ish filled shapes from an alpha mask (blur+threshold gives smooth edges)."""
    s = size[0]
    mask = Image.new("L", size, 0)
    draw_fn(ImageDraw.Draw(mask))
    mask = mask.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: 255 if v > 128 else 0)
    layer = Image.new("RGBA", size, fill)
    layer.putalpha(mask)
    return layer, mask


def sparkle(draw, cx, cy, r, color=(255, 255, 255, 225)):
    pts = []
    for i in range(8):
        ang = math.radians(i * 45)
        rad = r if i % 2 == 0 else r * 0.30
        pts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad))
    draw.polygon(pts, fill=color)


def face(draw, cx: float, cy: float, s: float, eye_dx: float = 0.20, eye_y: float = -0.02,
         blush_y: float = 0.10, blush_dx: float = 0.34, mouth_y: float = 0.14,
         ink=(72, 56, 110, 255)):
    ex = cx + s * eye_dx
    ey = cy + s * eye_y
    erx, ery = s * 0.062, s * 0.080
    for sign in (-1, 1):
        x = cx + sign * ex if False else cx + sign * s * eye_dx
        draw.ellipse((x - erx, ey - ery, x + erx, ey + ery), fill=ink)
        # eye highlights
        hr = s * 0.024
        draw.ellipse((x - erx * 0.42 - hr, ey - ery * 0.52 - hr, x - erx * 0.42 + hr, ey - ery * 0.52 + hr), fill=(255, 255, 255, 255))
        draw.ellipse((x + erx * 0.30 - hr * 0.5, ey + ery * 0.25 - hr * 0.5, x + erx * 0.30 + hr * 0.5, ey + ery * 0.25 + hr * 0.5), fill=(255, 255, 255, 200))
        # blush
        bx = cx + sign * s * blush_dx
        by = cy + s * blush_y
        draw.ellipse((bx - s * 0.075, by - s * 0.042, bx + s * 0.075, by + s * 0.042), fill=(255, 150, 185, 150))
    # mouth (small smile)
    my = cy + s * mouth_y
    draw.arc((cx - s * 0.055, my - s * 0.045, cx + s * 0.055, my + s * 0.055), start=15, end=165, fill=ink, width=max(3, int(s * 0.016)))


def add_note(img, cx, cy, s, scale=0.16, color=(150, 110, 255, 255)):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    A.draw_note(ImageDraw.Draw(sh), cx + s * 0.008, cy + s * 0.022, s * scale, (60, 40, 110, 80))
    sh = sh.filter(ImageFilter.GaussianBlur(s * 0.012))
    img = Image.alpha_composite(img, sh)
    A.draw_note(ImageDraw.Draw(layer), cx, cy, s * scale, color)
    return Image.alpha_composite(img, layer)


def render(kind: str, size_out: int = 1024) -> Image.Image:
    s = 1024 * SS
    base = canvas(
        {
            "bunny": [(255, 240, 247), (255, 214, 232), (226, 214, 255)],
            "cloud": [(200, 233, 255), (222, 216, 255), (255, 225, 240)],
            "star": [(224, 212, 255), (250, 216, 255), (196, 242, 236)],
            "cat": [(255, 229, 220), (255, 206, 226), (233, 206, 255)],
        }[kind],
        angle=140,
    )
    # work at supersampled resolution: scale existing 1024 canvas up
    base = base.resize((s, s), Image.LANCZOS)
    u = s / 1024  # coordinate unit (design coords were in 1024 space)

    def P(v: float) -> float:
        return v * u

    if kind == "bunny":
        # ears
        for sign, rot in [(-1, 13), (1, -13)]:
            ear = Image.new("RGBA", (s, s), (0, 0, 0, 0))
            ed = ImageDraw.Draw(ear)
            cx, cy = P(512 + sign * 96), P(300)
            ed.ellipse((cx - P(58), cy - P(190), cx + P(58), cy + P(190)), fill=(255, 255, 255, 255))
            ear = ear.rotate(rot, center=(P(512 + sign * 96), P(512)), resample=Image.BICUBIC)
            inner = Image.new("RGBA", (s, s), (0, 0, 0, 0))
            A.draw_note  # keep import used
            ImageDraw.Draw(inner).ellipse((cx - P(32), cy - P(130), cx + P(32), cy + P(130)), fill=(255, 196, 216, 255))
            inner = inner.rotate(rot, center=(P(512 + sign * 96), P(512)), resample=Image.BICUBIC)
            base = Image.alpha_composite(base, ear)
            base = Image.alpha_composite(base, inner)
        # head
        shadow = shadow_layer((s, s), lambda d, col, off: d.ellipse(
            (P(512 - 220) + off[0] * u, P(590 - 180) + off[1] * u, P(512 + 220) + off[0] * u, P(590 + 180) + off[1] * u), fill=col),
            P(34), 100)
        base = Image.alpha_composite(base, shadow)
        head = soft_shape_layer((s, s), lambda d: d.ellipse(
            (P(512 - 220), P(590 - 180), P(512 + 220), P(590 + 180)), fill=255), (255, 255, 255, 255), P(6))[0]
        base = Image.alpha_composite(base, head)
        d = ImageDraw.Draw(base)
        face(d, P(512), P(588), P(1024) * 0.0 + P(220) * 1.0, eye_dx=0.44, eye_y=-0.02, blush_dx=0.74, blush_y=0.22, mouth_y=0.36)
        base = add_note(base, P(790), P(300), s, 0.17, (150, 110, 255, 255))
        d = ImageDraw.Draw(base)
        sparkle(d, P(220), P(270), P(26), (255, 255, 255, 230))
        sparkle(d, P(850), P(180), P(18), (255, 255, 255, 210))

    elif kind == "cloud":
        # small corner clouds
        for cx, cy, rr, alpha in [(150, 810, 100, 130), (880, 790, 120, 120), (180, 200, 70, 90)]:
            cl = soft_shape_layer((s, s), lambda dd, cx=cx, cy=cy, rr=rr: [
                dd.ellipse((P(cx - rr), P(cy - rr * 0.6), P(cx + rr), P(cy + rr * 0.6)), fill=255),
                dd.ellipse((P(cx - rr * 1.5), P(cy - rr * 0.2), P(cx + rr * 1.5), P(cy + rr * 0.7)), fill=255),
            ] and None, (255, 255, 255, alpha), P(18))[0]
            base = Image.alpha_composite(base, cl)
        shadow = shadow_layer((s, s), lambda d, col, off: [
            d.ellipse((P(330) + off[0] * u, P(500) + off[1] * u, P(650) + off[0] * u, P(780) + off[1] * u), fill=col),
            d.ellipse((P(470) + off[0] * u, P(420) + off[1] * u, P(800) + off[0] * u, P(740) + off[1] * u), fill=col),
            d.ellipse((P(240) + off[0] * u, P(600) + off[1] * u, P(800) + off[0] * u, P(800) + off[1] * u), fill=col),
        ] and None, P(36), 100)
        base = Image.alpha_composite(base, shadow)
        cloud = soft_shape_layer((s, s), lambda dd: [
            dd.ellipse((P(330), P(500), P(650), P(780)), fill=255),
            dd.ellipse((P(470), P(420), P(800), P(740)), fill=255),
            dd.ellipse((P(240), P(600), P(800), P(800)), fill=255),
        ] and None, (255, 255, 255, 255), P(10))[0]
        base = Image.alpha_composite(base, cloud)
        d = ImageDraw.Draw(base)
        face(d, P(520), P(640), P(220), eye_dx=0.42, eye_y=-0.04, blush_dx=0.72, blush_y=0.20, mouth_y=0.30)
        base = add_note(base, P(770), P(300), s, 0.18, (255, 122, 168, 255))
        d = ImageDraw.Draw(base)
        sparkle(d, P(200), P(330), P(26))
        sparkle(d, P(860), P(480), P(18), (255, 255, 255, 210))

    elif kind == "star":
        cx, cy, ro, ri = P(512), P(560), P(290), P(160)
        pts = []
        for i in range(10):
            ang = math.radians(-90 + i * 36)
            rr = ro if i % 2 == 0 else ri
            pts.append((cx + math.cos(ang) * rr, cy + math.sin(ang) * rr))
        # rounded star mask
        mask = Image.new("L", (s, s), 0)
        ImageDraw.Draw(mask).polygon(pts, fill=255)
        mask = mask.filter(ImageFilter.GaussianBlur(P(26))).point(lambda v: 255 if v > 128 else 0)
        shadow = Image.new("RGBA", (s, s), (60, 40, 100, 100))
        shadow.putalpha(mask.filter(ImageFilter.GaussianBlur(P(30))))
        base = Image.alpha_composite(base, ImageChops.offset(shadow, 0, int(P(20))))
        grad = A.gradient_image((s, s), [(255, 240, 170), (255, 212, 120), (255, 186, 140)], angle=140).convert("RGBA")
        star = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        star.paste(grad, (0, 0), mask)
        base = Image.alpha_composite(base, star)
        # highlight
        hl = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        ImageDraw.Draw(hl).ellipse((P(400), P(380), P(540), P(470)), fill=(255, 255, 255, 110))
        hl = hl.filter(ImageFilter.GaussianBlur(P(18)))
        base = Image.alpha_composite(base, A.masked(hl, mask))
        d = ImageDraw.Draw(base)
        face(d, P(512), P(580), P(220), eye_dx=0.40, eye_y=-0.06, blush_dx=0.66, blush_y=0.18, mouth_y=0.28)
        base = add_note(base, P(790), P(290), s, 0.17, (140, 110, 255, 255))
        d = ImageDraw.Draw(base)
        sparkle(d, P(210), P(320), P(28))
        sparkle(d, P(830), P(760), P(20), (255, 255, 255, 220))

    elif kind == "cat":
        # ears
        for sign in (-1, 1):
            cx = P(512 + sign * 175)
            tri = [(cx - P(120), P(340)), (cx + P(120), P(340)), (cx + sign * P(30), P(120))]
            mask = Image.new("L", (s, s), 0)
            ImageDraw.Draw(mask).polygon(tri, fill=255)
            mask = mask.filter(ImageFilter.GaussianBlur(P(20))).point(lambda v: 255 if v > 128 else 0)
            ear = Image.new("RGBA", (s, s), (255, 255, 255, 255))
            ear.putalpha(mask)
            base = Image.alpha_composite(base, ear)
            inner = Image.new("L", (s, s), 0)
            inner_tri = [(cx - P(62), P(310)), (cx + P(62), P(310)), (cx + sign * P(18), P(190))]
            ImageDraw.Draw(inner).polygon(inner_tri, fill=255)
            inner = inner.filter(ImageFilter.GaussianBlur(P(12))).point(lambda v: 255 if v > 128 else 0)
            il = Image.new("RGBA", (s, s), (255, 188, 210, 255))
            il.putalpha(inner)
            base = Image.alpha_composite(base, il)
        shadow = shadow_layer((s, s), lambda d, col, off: d.ellipse(
            (P(512 - 240) + off[0] * u, P(560 - 200) + off[1] * u, P(512 + 240) + off[0] * u, P(560 + 200) + off[1] * u), fill=col),
            P(34), 100)
        base = Image.alpha_composite(base, shadow)
        head = soft_shape_layer((s, s), lambda dd: dd.ellipse(
            (P(512 - 240), P(560 - 200), P(512 + 240), P(560 + 200)), fill=255), (255, 255, 255, 255), P(6))[0]
        base = Image.alpha_composite(base, head)
        d = ImageDraw.Draw(base)
        # headphones band
        band = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        bd = ImageDraw.Draw(band)
        rr = P(300)
        bd.arc((P(512) - rr, P(560) - rr, P(512) + rr, P(560) + rr), start=205, end=335, fill=(112, 96, 200, 255), width=int(P(40)))
        base = Image.alpha_composite(base, band)
        # earcups
        for sign in (-1, 1):
            ex = P(512 + sign * 292)
            ey = P(560)
            d = ImageDraw.Draw(base)
            d.ellipse((ex - P(86), ey - P(100), ex + P(86), ey + P(100)), fill=(112, 96, 200, 255))
            d.ellipse((ex - P(58), ey - P(70), ex + P(58), ey + P(70)), fill=(160, 144, 236, 255))
            d.ellipse((ex - P(38), ey - P(52), ex + P(18), ey + P(2)), fill=(255, 255, 255, 90))
        face(d, P(512), P(568), P(220), eye_dx=0.38, eye_y=-0.02, blush_dx=0.64, blush_y=0.20, mouth_y=0.32)
        # nose
        ImageDraw.Draw(base).polygon([(P(500), P(610)), (P(524), P(610)), (P(512), P(624))], fill=(255, 150, 178, 255))
        base = add_note(base, P(512), P(250), s, 0.15, (255, 122, 168, 255))
        d = ImageDraw.Draw(base)
        sparkle(d, P(210), P(300), P(24))
        sparkle(d, P(830), P(240), P(20), (255, 255, 255, 215))

    return base.resize((size_out, size_out), Image.LANCZOS).convert("RGB")


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for name, kind in [
        ("cute-1-bunny.png", "bunny"),
        ("cute-2-cloud.png", "cloud"),
        ("cute-3-star.png", "star"),
        ("cute-4-cat.png", "cat"),
    ]:
        path = os.path.join(OUT, name)
        render(kind).save(path, "PNG", optimize=True)
        print("wrote", path)


if __name__ == "__main__":
    main()
