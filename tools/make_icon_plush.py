#!/usr/bin/env python3
"""Generate plush / fluffy (毛绒软萌) app icon candidates into work/icon-variants-cute/."""
from __future__ import annotations

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageChops, ImageDraw, ImageFilter

import make_icon_cute as C
import make_assets as A

OUT = os.path.join(A.ROOT, "work", "icon-variants-cute")
SS = C.SS


def rot_pt(px, py, cx, cy, angle_deg):
    a = math.radians(angle_deg)
    x, y = px - cx, py - cy
    return cx + x * math.cos(a) + y * math.sin(a), cy - x * math.sin(a) + y * math.cos(a)


def fur_strokes(base, mask, center, color=(255, 255, 255, 235), count=460, length=58,
                width=8, spread=0.55, seed=1, inset=12):
    w, h = mask.size
    inner = mask.filter(ImageFilter.MinFilter(5))
    edge = ImageChops.subtract(mask, inner).filter(ImageFilter.GaussianBlur(3))
    px = edge.load()
    pts = []
    for y in range(0, h, 6):
        for x in range(0, w, 6):
            if px[x, y] > 40:
                pts.append((x, y))
    if not pts:
        return base
    rnd = random.Random(seed)
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center
    for _ in range(count):
        x, y = rnd.choice(pts)
        vx, vy = x - cx, y - cy
        ang = math.atan2(vy, vx) + rnd.uniform(-spread, spread)
        ln = rnd.uniform(length * 0.5, length)
        sx, sy = x - math.cos(ang) * ln * 0.35, y - math.sin(ang) * ln * 0.35
        ex, ey = x + math.cos(ang) * ln, y + math.sin(ang) * ln
        wd = max(2, int(rnd.uniform(width * 0.6, width * 1.25)))
        alpha = int(rnd.uniform(color[3] * 0.88, color[3]))
        c = (color[0], color[1], color[2], alpha)
        d.line((sx, sy, ex, ey), fill=c, width=wd)
        r = wd / 2
        d.ellipse((ex - r, ey - r, ex + r, ey + r), fill=c)
    layer = layer.filter(ImageFilter.GaussianBlur(max(1.0, width * 0.12)))
    return Image.alpha_composite(base, layer)


def plush_grain(base, mask, seed=7, strength=30):
    """Add soft fabric-like speckle and plush shading inside the shape."""
    size = mask.size
    noise = Image.effect_noise(size, strength)
    hi = noise.point(lambda v: max(0, min(255, int((v - 150) * 2.4))))
    lo = noise.point(lambda v: max(0, min(255, int((108 - v) * 2.4))))
    hi = ImageChops.multiply(hi, mask)
    lo = ImageChops.multiply(lo, mask)
    # soft white fuzz and cool shadow speckles
    white = Image.new("RGBA", size, (255, 255, 255, 255))
    white.putalpha(hi.point(lambda v: int(v * 0.55)))
    dark = Image.new("RGBA", size, (120, 92, 150, 255))
    dark.putalpha(lo.point(lambda v: int(v * 0.30)))
    base = Image.alpha_composite(base, white)
    base = Image.alpha_composite(base, dark)
    # plush top-left light, bottom-right shade (inside the body)
    light = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(light).ellipse(
        (size[0] * 0.22, size[1] * 0.16, size[0] * 0.66, size[1] * 0.55),
        fill=(255, 255, 255, 60),
    )
    light = light.filter(ImageFilter.GaussianBlur(size[0] * 0.06))
    base = Image.alpha_composite(base, A.masked(light, mask))
    return base


def fur_color_for(kind: str):
    return {
        "bunny": (255, 255, 255, 238),
        "cloud": (255, 255, 255, 238),
        "star": (255, 232, 176, 238),
        "cat": (255, 255, 255, 238),
    }[kind]


def render(kind: str, size_out: int = 1024) -> Image.Image:
    s = 1024 * SS
    base = C.canvas(
        {
            "bunny": [(255, 240, 247), (255, 214, 232), (226, 214, 255)],
            "cloud": [(200, 233, 255), (222, 216, 255), (255, 225, 240)],
            "star": [(224, 212, 255), (250, 216, 255), (196, 242, 236)],
            "cat": [(255, 229, 220), (255, 206, 226), (233, 206, 255)],
        }[kind],
        angle=140,
    ).resize((s, s), Image.LANCZOS)
    u = s / 1024

    def P(v: float) -> float:
        return v * u

    fur = fur_color_for(kind)

    if kind == "bunny":
        # fluffy ears (fur strokes around each ear)
        for sign, rot in [(-1, 13), (1, -13)]:
            ear = Image.new("RGBA", (s, s), (0, 0, 0, 0))
            ed = ImageDraw.Draw(ear)
            ecx, ecy = P(512 + sign * 96), P(300)
            ed.ellipse((ecx - P(58), ecy - P(190), ecx + P(58), ecy + P(190)), fill=(255, 255, 255, 255))
            ear = ear.rotate(rot, center=(P(512 + sign * 96), P(512)), resample=Image.BICUBIC)
            mask = ear.split()[3]
            base = Image.alpha_composite(base, ear)
            rcx, rcy = rot_pt(ecx, ecy, P(512 + sign * 96), P(512), rot)
            base = fur_strokes(base, mask, (rcx, rcy), fur, count=190, length=P(34), width=P(9), seed=int(eccx if False else (31 + sign * 7)), spread=0.6, inset=8)
            inner = Image.new("RGBA", (s, s), (0, 0, 0, 0))
            ImageDraw.Draw(inner).ellipse((ecx - P(32), ecy - P(130), ecx + P(32), ecy + P(130)), fill=(255, 196, 216, 255))
            inner = inner.rotate(rot, center=(P(512 + sign * 96), P(512)), resample=Image.BICUBIC)
            base = Image.alpha_composite(base, inner)
        # head with fur
        shadow = C.shadow_layer((s, s), lambda d, col, off: d.ellipse(
            (P(512 - 220) + off[0] * u, P(590 - 180) + off[1] * u, P(512 + 220) + off[0] * u, P(590 + 180) + off[1] * u), fill=col),
            P(36), 100)
        base = Image.alpha_composite(base, shadow)
        head, mask = C.soft_shape_layer((s, s), lambda d: d.ellipse(
            (P(512 - 220), P(590 - 180), P(512 + 220), P(590 + 180)), fill=255), (255, 255, 255, 255), P(6))
        base = Image.alpha_composite(base, head)
        base = fur_strokes(base, mask, (P(512), P(590)), fur, count=520, length=P(52), width=P(10), seed=11, spread=0.5, inset=14)
        base = plush_grain(base, mask, seed=3)
        # pom-pom tail at lower-left of head
        tail = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        tcx, tcy = P(300), P(740)
        ImageDraw.Draw(tail).ellipse((tcx - P(46), tcy - P(46), tcx + P(46), tcy + P(46)), fill=(255, 255, 255, 255))
        tmask = tail.split()[3]
        base = Image.alpha_composite(base, tail)
        base = fur_strokes(base, tmask, (tcx, tcy), fur, count=150, length=P(26), width=P(8), seed=17, spread=1.2, inset=6)
        d = ImageDraw.Draw(base)
        C.face(d, P(512), P(588), P(220), eye_dx=0.44, eye_y=-0.02, blush_dx=0.74, blush_y=0.22, mouth_y=0.36)
        # stitched heart patch on cheek-side
        hx, hy = P(650), P(700)
        d.polygon([(hx, hy + P(20)), (hx - P(22), hy - P(2)), (hx - P(13), hy - P(16)), (hx, hy - P(5)),
                   (hx + P(13), hy - P(16)), (hx + P(22), hy - P(2))], fill=(255, 176, 206, 230))
        d.arc((hx - P(24), hy - P(22), hx + P(0), hy + P(2)), start=210, end=330, fill=(255, 255, 255, 220), width=max(2, int(P(2.4))))
        base = C.add_note(base, P(790), P(300), s, 0.17, (150, 110, 255, 255))
        d = ImageDraw.Draw(base)
        C.sparkle(d, P(220), P(270), P(26), (255, 255, 255, 230))
        C.sparkle(d, P(850), P(180), P(18), (255, 255, 255, 210))

    elif kind == "cloud":
        for cx, cy, rr, alpha in [(150, 810, 100, 130), (880, 790, 120, 120), (180, 200, 70, 90)]:
            cl, cmask = C.soft_shape_layer((s, s), lambda dd, cx=cx, cy=cy, rr=rr: [
                dd.ellipse((P(cx - rr), P(cy - rr * 0.6), P(cx + rr), P(cy + rr * 0.6)), fill=255),
                dd.ellipse((P(cx - rr * 1.5), P(cy - rr * 0.2), P(cx + rr * 1.5), P(cy + rr * 0.7)), fill=255),
            ] and None, (255, 255, 255, alpha), P(18))
            base = Image.alpha_composite(base, cl)
            base = fur_strokes(base, cmask, (P(cx), P(cy)), (255, 255, 255, 200), count=150, length=P(30), width=P(8), seed=int(cx + cy), spread=0.9, inset=10)
        shadow = C.shadow_layer((s, s), lambda d, col, off: [
            d.ellipse((P(330) + off[0] * u, P(500) + off[1] * u, P(650) + off[0] * u, P(780) + off[1] * u), fill=col),
            d.ellipse((P(470) + off[0] * u, P(420) + off[1] * u, P(800) + off[0] * u, P(740) + off[1] * u), fill=col),
            d.ellipse((P(240) + off[0] * u, P(600) + off[1] * u, P(800) + off[0] * u, P(800) + off[1] * u), fill=col),
        ] and None, P(36), 100)
        base = Image.alpha_composite(base, shadow)
        cloud, cmask = C.soft_shape_layer((s, s), lambda dd: [
            dd.ellipse((P(330), P(500), P(650), P(780)), fill=255),
            dd.ellipse((P(470), P(420), P(800), P(740)), fill=255),
            dd.ellipse((P(240), P(600), P(800), P(800)), fill=255),
        ] and None, (255, 255, 255, 255), P(10))
        base = Image.alpha_composite(base, cloud)
        base = fur_strokes(base, cmask, (P(520), P(620)), fur, count=700, length=P(56), width=P(11), seed=23, spread=0.9, inset=16)
        base = plush_grain(base, cmask, seed=5)
        d = ImageDraw.Draw(base)
        C.face(d, P(520), P(640), P(220), eye_dx=0.42, eye_y=-0.04, blush_dx=0.72, blush_y=0.20, mouth_y=0.30)
        base = C.add_note(base, P(770), P(300), s, 0.18, (255, 122, 168, 255))
        d = ImageDraw.Draw(base)
        C.sparkle(d, P(200), P(330), P(26))
        C.sparkle(d, P(860), P(480), P(18), (255, 255, 255, 210))

    elif kind == "star":
        cx, cy, ro, ri = P(512), P(560), P(290), P(160)
        pts = []
        for i in range(10):
            ang = math.radians(-90 + i * 36)
            rr = ro if i % 2 == 0 else ri
            pts.append((cx + math.cos(ang) * rr, cy + math.sin(ang) * rr))
        mask = Image.new("L", (s, s), 0)
        ImageDraw.Draw(mask).polygon(pts, fill=255)
        mask = mask.filter(ImageFilter.GaussianBlur(P(26))).point(lambda v: 255 if v > 128 else 0)
        shadow = Image.new("RGBA", (s, s), (60, 40, 100, 100))
        shadow.putalpha(mask.filter(ImageFilter.GaussianBlur(P(30))))
        base = Image.alpha_composite(base, ImageChops.offset(shadow, 0, int(P(20))))
        grad = A.gradient_image((s, s), [(255, 242, 186), (255, 214, 132), (255, 188, 148)], angle=140).convert("RGBA")
        star = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        star.paste(grad, (0, 0), mask)
        base = Image.alpha_composite(base, star)
        base = fur_strokes(base, mask, (cx, cy), fur, count=560, length=P(56), width=P(11), seed=29, spread=0.55, inset=14)
        base = plush_grain(base, mask, seed=9)
        hl = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        ImageDraw.Draw(hl).ellipse((P(400), P(380), P(540), P(470)), fill=(255, 255, 255, 90))
        hl = hl.filter(ImageFilter.GaussianBlur(P(18)))
        base = Image.alpha_composite(base, A.masked(hl, mask))
        d = ImageDraw.Draw(base)
        C.face(d, P(512), P(580), P(220), eye_dx=0.40, eye_y=-0.06, blush_dx=0.66, blush_y=0.18, mouth_y=0.28)
        base = C.add_note(base, P(790), P(290), s, 0.17, (140, 110, 255, 255))
        d = ImageDraw.Draw(base)
        C.sparkle(d, P(210), P(320), P(28))
        C.sparkle(d, P(830), P(760), P(20), (255, 255, 255, 220))

    elif kind == "cat":
        for sign in (-1, 1):
            ecx = P(512 + sign * 175)
            tri = [(ecx - P(120), P(340)), (ecx + P(120), P(340)), (ecx + sign * P(30), P(120))]
            mask = Image.new("L", (s, s), 0)
            ImageDraw.Draw(mask).polygon(tri, fill=255)
            mask = mask.filter(ImageFilter.GaussianBlur(P(20))).point(lambda v: 255 if v > 128 else 0)
            emask = mask
            ear = Image.new("RGBA", (s, s), (255, 255, 255, 255))
            ear.putalpha(emask)
            base = Image.alpha_composite(base, ear)
            base = fur_strokes(base, emask, (ecx, P(230)), fur, count=180, length=P(34), width=P(9), seed=int(ecx), spread=0.8, inset=10)
            inner = Image.new("L", (s, s), 0)
            inner_tri = [(ecx - P(62), P(310)), (ecx + P(62), P(310)), (ecx + sign * P(18), P(190))]
            ImageDraw.Draw(inner).polygon(inner_tri, fill=255)
            inner = inner.filter(ImageFilter.GaussianBlur(P(12))).point(lambda v: 255 if v > 128 else 0)
            il = Image.new("RGBA", (s, s), (255, 188, 210, 255))
            il.putalpha(inner)
            base = Image.alpha_composite(base, il)
        shadow = C.shadow_layer((s, s), lambda d, col, off: d.ellipse(
            (P(512 - 240) + off[0] * u, P(560 - 200) + off[1] * u, P(512 + 240) + off[0] * u, P(560 + 200) + off[1] * u), fill=col),
            P(36), 100)
        base = Image.alpha_composite(base, shadow)
        head, mask = C.soft_shape_layer((s, s), lambda dd: dd.ellipse(
            (P(512 - 240), P(560 - 200), P(512 + 240), P(560 + 200)), fill=255), (255, 255, 255, 255), P(6))
        base = Image.alpha_composite(base, head)
        base = fur_strokes(base, mask, (P(512), P(560)), fur, count=560, length=P(52), width=P(10), seed=37, spread=0.55, inset=14)
        base = plush_grain(base, mask, seed=13)
        # fluffy cheek tufts
        for sign in (-1, 1):
            tx, ty = P(512 + sign * 222), P(640)
            tuft = Image.new("RGBA", (s, s), (0, 0, 0, 0))
            ImageDraw.Draw(tuft).ellipse((tx - P(42), ty - P(34), tx + P(42), ty + P(34)), fill=(255, 255, 255, 255))
            tmask = tuft.split()[3]
            base = Image.alpha_composite(base, tuft)
            base = fur_strokes(base, tmask, (tx, ty), fur, count=120, length=P(28), width=P(8), seed=41 + sign, spread=1.1, inset=6)
        d = ImageDraw.Draw(base)
        # headphones band
        band = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        bd = ImageDraw.Draw(band)
        rr = P(300)
        bd.arc((P(512) - rr, P(560) - rr, P(512) + rr, P(560) + rr), start=205, end=335, fill=(112, 96, 200, 255), width=int(P(40)))
        base = Image.alpha_composite(base, band)
        for sign in (-1, 1):
            ex = P(512 + sign * 292)
            ey = P(560)
            d = ImageDraw.Draw(base)
            d.ellipse((ex - P(86), ey - P(100), ex + P(86), ey + P(100)), fill=(112, 96, 200, 255))
            d.ellipse((ex - P(58), ey - P(70), ex + P(58), ey + P(70)), fill=(160, 144, 236, 255))
            d.ellipse((ex - P(38), ey - P(52), ex + P(18), ey + P(2)), fill=(255, 255, 255, 90))
        C.face(d, P(512), P(568), P(220), eye_dx=0.38, eye_y=-0.02, blush_dx=0.64, blush_y=0.20, mouth_y=0.32)
        ImageDraw.Draw(base).polygon([(P(500), P(610)), (P(524), P(610)), (P(512), P(624))], fill=(255, 150, 178, 255))
        base = C.add_note(base, P(512), P(250), s, 0.15, (255, 122, 168, 255))
        d = ImageDraw.Draw(base)
        C.sparkle(d, P(210), P(300), P(24))
        C.sparkle(d, P(830), P(240), P(20), (255, 255, 255, 215))

    return base.resize((size_out, size_out), Image.LANCZOS).convert("RGB")


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for name, kind in [
        ("plush-1-bunny.png", "bunny"),
        ("plush-2-cloud.png", "cloud"),
        ("plush-3-star.png", "star"),
        ("plush-4-cat.png", "cat"),
    ]:
        path = os.path.join(OUT, name)
        render(kind).save(path, "PNG", optimize=True)
        print("wrote", path)


if __name__ == "__main__":
    main()
