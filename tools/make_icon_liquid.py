#!/usr/bin/env python3
"""Liquid + cute (液态软萌) app icon candidates → work/icon-liquid/design-demos/.

Three directions (see work/icon-liquid/directions.md):
  dir-1  软糖音符   gummy double-note, 3D tactile jelly on a saturated flat violet
  dir-2  水滴君     flat droplet character with headphones, cropped close-up, 3 colours
  dir-3  涟漪音符   eighth-note dropped into water, contour-line ripples fill the frame

All artwork is procedural (Pillow + numpy) so it can be regenerated at will.
Run from the repository root:  python tools/make_icon_liquid.py
"""
from __future__ import annotations

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

import make_assets as A

OUT = os.path.join(A.ROOT, "work", "icon-liquid", "design-demos")
SS = 2  # supersample factor (render at 2048, downsample to 1024)


# ----------------------------------------------------------------------------
# generic helpers
# ----------------------------------------------------------------------------

def solid_bg(s: int, rgb, glow=None) -> Image.Image:
    img = Image.new("RGBA", (s, s), tuple(rgb) + (255,))
    if glow:
        cx, cy, r, col, a, pw = glow
        img = Image.alpha_composite(img, A.radial_layer((s, s), (cx * s, cy * s), r * s, col, a, pw))
    return img


def mask_from(size, draw_fn, blur: float = 0.0) -> Image.Image:
    """L mask from vector shapes; blur+threshold gives smooth anti-aliased edges."""
    m = Image.new("L", size, 0)
    draw_fn(ImageDraw.Draw(m))
    if blur > 0:
        m = m.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: 255 if v > 128 else 0)
    return m


def fill_mask(size, mask, color) -> Image.Image:
    layer = Image.new("RGBA", size, tuple(color[:3]) + (0,))
    layer.putalpha(ImageChops.multiply(mask, Image.new("L", size, color[3])))
    return layer


def tinted(size, mask, rgb, alpha) -> Image.Image:
    return fill_mask(size, mask, tuple(rgb) + (alpha,))


def offset_mask(mask, dx, dy) -> Image.Image:
    return ImageChops.offset(mask, int(dx), int(dy))


def soft_shadow(base, mask, offset, color, blur) -> Image.Image:
    m = offset_mask(mask, *offset).filter(ImageFilter.GaussianBlur(blur))
    return Image.alpha_composite(base, fill_mask(base.size, m, color))


def hard_thickness(base, mask, offset, color, blur=0.0) -> Image.Image:
    """Candy / sticker thickness: the silhouette shifted down, filled with a darker tone."""
    m = offset_mask(mask, *offset)
    if blur > 0:
        m = m.filter(ImageFilter.GaussianBlur(blur))
    return Image.alpha_composite(base, fill_mask(base.size, m, color))


def gradient_in_mask(size, mask, stops, angle) -> Image.Image:
    grad = A.gradient_image(size, stops, angle).convert("RGBA")
    grad.putalpha(mask)
    return grad


def ellipse_in_mask(size, mask, box, rgb, alpha, blur=0.0, angle=0.0) -> Image.Image:
    """Soft ellipse of colour clipped to a shape (mask-based, so no dark fringes)."""
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).ellipse(box, fill=255)
    if angle:
        c = ((box[0] + box[2]) / 2, (box[1] + box[3]) / 2)
        m = m.rotate(angle, center=c, resample=Image.BICUBIC)
    if blur:
        m = m.filter(ImageFilter.GaussianBlur(blur))
    return tinted(size, ImageChops.multiply(m, mask), rgb, alpha)


def rim_light(size, mask, rgb, width, alpha, blur=0.0) -> Image.Image:
    k = int(width) * 2 + 1
    inner = mask.filter(ImageFilter.MinFilter(k))
    rim = ImageChops.subtract(mask, inner)
    if blur:
        rim = rim.filter(ImageFilter.GaussianBlur(blur))
    return tinted(size, rim, rgb, alpha)


def outline_mask(mask, width) -> Image.Image:
    return mask.filter(ImageFilter.MaxFilter(int(width) * 2 + 1))


def add_reflection(base, mask, rgb, alpha=70, height=120, gap=30, blur=8) -> Image.Image:
    """Glossy-surface reflection: a compressed, blurred, fading copy of the silhouette below it."""
    x0, y0, x1, y1 = mask.getbbox()
    crop = mask.crop((x0, y0, x1, y1))
    refl = crop.transpose(Image.FLIP_TOP_BOTTOM).resize((crop.width, int(height)), Image.LANCZOS)
    fade = Image.linear_gradient("L").resize(refl.size).point(lambda v: 255 - v)  # bright at top → 0 at bottom
    refl = ImageChops.multiply(refl, fade).filter(ImageFilter.GaussianBlur(blur))
    layer = Image.new("L", base.size, 0)
    layer.paste(refl, (x0, y1 + int(gap)))
    return Image.alpha_composite(base, tinted(base.size, layer, rgb, alpha))


def qbez(p0, p1, p2, t):
    return ((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
            (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1])


def wobbly_ring(draw, cx, cy, r, amp1, f1, ph1, amp2, f2, ph2, fill, width, n=720):
    pts = []
    for i in range(n + 1):
        th = 2 * math.pi * i / n
        rr = r * (1 + amp1 * math.sin(f1 * th + ph1) + amp2 * math.sin(f2 * th + ph2))
        pts.append((cx + math.cos(th) * rr, cy + math.sin(th) * rr))
    draw.line(pts, fill=fill, width=width, joint="curve")


def cute_face(d, cx, cy, s, *, eye_dx=0.32, eye_dy=-0.04, eye_rx=0.085, eye_ry=0.105,
              blush_dx=0.40, blush_dy=0.18, blush_rx=0.075, blush_ry=0.04,
              mouth_w=0.09, mouth_y=0.28, mouth=True,
              ink=(72, 36, 66, 255), blush=(255, 140, 170, 150)):
    """Big-eyed kawaii face. s = face scale (≈ head width)."""
    ex, ey = s * eye_dx, s * eye_dy
    rx, ry = s * eye_rx, s * eye_ry
    for sg in (-1, 1):
        x, y = cx + sg * ex, cy + ey
        d.ellipse((x - rx, y - ry, x + rx, y + ry), fill=ink)
        hr = rx * 0.36
        d.ellipse((x - rx * 0.35 - hr, y - ry * 0.45 - hr, x - rx * 0.35 + hr, y - ry * 0.45 + hr), fill=(255, 255, 255, 255))
        d.ellipse((x + rx * 0.25 - hr * 0.5, y + ry * 0.3 - hr * 0.5, x + rx * 0.25 + hr * 0.5, y + ry * 0.3 + hr * 0.5), fill=(255, 255, 255, 190))
        bx, by = cx + sg * s * blush_dx, cy + s * blush_dy
        d.ellipse((bx - s * blush_rx, by - s * blush_ry, bx + s * blush_rx, by + s * blush_ry), fill=blush)
    if mouth:
        mw = s * mouth_w
        my = cy + s * mouth_y
        d.arc((cx - mw, my - mw * 0.8, cx + mw, my + mw * 1.0), start=20, end=160, fill=ink, width=max(3, int(s * 0.028)))


# ----------------------------------------------------------------------------
# dir-1 · 软糖音符  (Andy Works / (Not Boring) tactile logic)
# ----------------------------------------------------------------------------
D1 = dict(
    BG=(108, 74, 255),        # Glass Music's own indigo, saturated to one flat colour
    JELLY_TOP=(255, 206, 140),
    JELLY_BOT=(255, 158, 92),  # peach = the "cute" half; ~140° hue gap to the violet
    JELLY_DARK=(222, 112, 52),
    INK=(72, 36, 66),          # warm plum ink, not black
)


def render_gummy(size_out: int = 1024, final: bool = False, bg=None) -> Image.Image:
    """final=True adds the glossy-surface reflection, two wet glints and slightly larger eyes.
    bg overrides the violet (used for the iOS 26 dark-appearance variant)."""
    s = 1024 * SS
    P = lambda v: v * (s / 1024)  # noqa: E731
    lh, rh = (378, 668), (664, 696)       # note heads (1024 space)
    hrx, hry = 122, 98
    stem_w, l_top, r_top = 46, 298, 286

    base = solid_bg(s, bg or D1["BG"], glow=(0.30, 0.22, 0.85, (255, 255, 255), 0.10, 2.0))

    def draw_note(d):
        for (hx, hy) in (lh, rh):
            d.ellipse((P(hx - hrx), P(hy - hry), P(hx + hrx), P(hy + hry)), fill=255)
        for (hx, hy), top in ((lh, l_top), (rh, r_top)):
            d.rounded_rectangle((P(hx + hrx - stem_w - 10), P(top), P(hx + hrx + 2), P(hy)), radius=P(stem_w / 2), fill=255)
        # sagging beam = circles along a shallow curve (the "melted" candy)
        p0 = (lh[0] + hrx - stem_w / 2, l_top)
        p1 = (rh[0] + hrx - stem_w / 2, r_top)
        for i in range(71):
            t = i / 70
            x = p0[0] + (p1[0] - p0[0]) * t
            y = p0[1] + (p1[1] - p0[1]) * t + 26 * math.sin(math.pi * t)
            d.ellipse((P(x - 34), P(y - 34), P(x + 34), P(y + 34)), fill=255)
        # drip hanging under the right head
        hx, hy = rh
        d.ellipse((P(hx - 36), P(hy + hry - 44), P(hx + 36), P(hy + hry + 22)), fill=255)
        d.polygon([(P(hx - 20), P(hy + hry)), (P(hx + 20), P(hy + hry)), (P(hx + 8), P(hy + hry + 58)), (P(hx - 8), P(hy + hry + 58))], fill=255)
        d.ellipse((P(hx - 30), P(hy + hry + 34), P(hx + 30), P(hy + hry + 90)), fill=255)

    mask = mask_from((s, s), draw_note, blur=P(7))

    shadow_rgb = (46, 20, 118, 150) if bg is None else (8, 5, 28, 180)  # dark appearance needs a darker shadow
    base = soft_shadow(base, mask, (0, P(46)), shadow_rgb, P(30))
    if final:
        base = add_reflection(base, mask, D1["JELLY_BOT"], alpha=72, height=P(120), gap=P(30), blur=P(8))
    base = hard_thickness(base, mask, (0, P(20)), D1["JELLY_DARK"] + (255,), blur=P(4))
    base = Image.alpha_composite(base, gradient_in_mask((s, s), mask, [D1["JELLY_TOP"], D1["JELLY_BOT"]], angle=100))
    # translucent jelly depth + bottom refraction (the "liquid" half)
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(lh[0] - hrx), P(lh[1] - 30), P(rh[0] + hrx), P(rh[1] + hry + 60)), (224, 110, 60), 120, blur=P(40)))
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(rh[0] - 150), P(rh[1] - 30), P(rh[0] + 160), P(rh[1] + hry + 50)), (255, 122, 184), 120, blur=P(36)))
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(lh[0] - 120), P(lh[1] - 20), P(lh[0] + 40), P(lh[1] + hry + 40)), (255, 160, 200), 70, blur=P(30)))
    base = Image.alpha_composite(base, rim_light((s, s), mask, (255, 255, 255), P(5), 150, blur=P(2)))
    # speculars
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(lh[0] - 96), P(lh[1] - 80), P(lh[0] + 6), P(lh[1] - 18)), (255, 255, 255), 225, blur=P(12), angle=-22))
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(436), P(284), P(690), P(330)), (255, 255, 255), 210, blur=P(9)))
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(rh[0] - 74), P(rh[1] - 78), P(rh[0] + 2), P(rh[1] - 36)), (255, 255, 255), 190, blur=P(9), angle=-18))
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(rh[0] - 18), P(rh[1] + hry + 46), P(rh[0] + 12), P(rh[1] + hry + 74)), (255, 255, 255), 200, blur=P(4)))
    if final:
        # two small round "wet" glints (not stars) — beam top-right, right head upper-right
        for gx, gy, gr in ((724, 302, 11), (744, 652, 9)):
            gm = mask_from((s, s), lambda d, gx=gx, gy=gy, gr=gr: d.ellipse((P(gx - gr), P(gy - gr), P(gx + gr), P(gy + gr)), fill=255), blur=P(2))
            base = Image.alpha_composite(base, tinted((s, s), ImageChops.multiply(gm, mask), (255, 255, 255), 235))
    d = ImageDraw.Draw(base)
    cute_face(d, P(lh[0] - 6), P(lh[1] + 6), P(226), eye_dx=0.32, eye_dy=-0.03, eye_rx=0.10 if final else 0.095, eye_ry=0.12 if final else 0.115,
              blush_dx=0.37, blush_dy=0.19, blush_rx=0.075, blush_ry=0.04, mouth_w=0.085, mouth_y=0.30, ink=D1["INK"] + (255,))

    # tiny satellite droplet, lower-left — same material, its own thickness
    def draw_drop(d):
        d.ellipse((P(226), P(780), P(310), P(864)), fill=255)
        d.polygon([(P(252), P(796)), (P(284), P(796)), (P(268), P(744))], fill=255)
    dm = mask_from((s, s), draw_drop, blur=P(5))
    base = soft_shadow(base, dm, (0, P(18)), shadow_rgb[:3] + (130,), P(12))
    base = hard_thickness(base, dm, (0, P(10)), D1["JELLY_DARK"] + (255,), blur=P(2))
    base = Image.alpha_composite(base, gradient_in_mask((s, s), dm, [D1["JELLY_TOP"], D1["JELLY_BOT"]], angle=100))
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), dm, (P(236), P(788), P(268), P(824)), (255, 255, 255), 220, blur=P(4)))
    return base.resize((size_out, size_out), Image.LANCZOS).convert("RGB")


# ----------------------------------------------------------------------------
# dir-2 · 水滴君  (Duolingo mechanism: one hue ≥90%, character fills the frame, 3 colours)
# ----------------------------------------------------------------------------
D2 = dict(
    BG=(26, 186, 172),        # water's cyan pulled to candy saturation (brand cyan-green family), darkened for contrast
    BG_DARK=(14, 146, 134),
    CREAM=(255, 248, 238),
    CREAM_SHADE=(238, 218, 200),
    INK=(43, 36, 80),         # ink navy, softer than black
    PINK=(255, 122, 162),
)


def render_droplet(size_out: int = 1024) -> Image.Image:
    s = 1024 * SS
    P = lambda v: v * (s / 1024)  # noqa: E731
    bcx, bcy, br = 512, 615, 310
    band_r = 332
    p0, p1, p2 = (590, 360), (680, 110), (790, 325)   # tail: up and curling right/down like a note flag

    base = solid_bg(s, D2["BG"])

    # headphone band sits behind the head
    band = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    rr = P(band_r)
    ImageDraw.Draw(band).arc((P(bcx) - rr, P(bcy) - rr, P(bcx) + rr, P(bcy) + rr), start=198, end=342, fill=D2["INK"] + (255,), width=int(P(46)))
    base = Image.alpha_composite(base, band)

    def draw_drop(d):
        d.ellipse((P(bcx - br), P(bcy - br), P(bcx + br), P(bcy + br)), fill=255)
        n = 96
        for i in range(n + 1):
            t = i / n
            x, y = qbez(p0, p1, p2, t)
            r = 130 * (1 - t) ** 0.85 + 8
            d.ellipse((P(x - r), P(y - r), P(x + r), P(y + r)), fill=255)

    mask = mask_from((s, s), draw_drop, blur=P(9))
    base = hard_thickness(base, mask, (0, P(22)), D2["BG_DARK"] + (255,), blur=P(3))
    base = Image.alpha_composite(base, fill_mask((s, s), mask, D2["CREAM"] + (255,)))
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(bcx - br), P(bcy + 90), P(bcx + br), P(bcy + br + 20)), D2["CREAM_SHADE"], 230, blur=P(26)))

    # the one liquid cue: a kawaii highlight crescent following the upper-left edge + a dot
    hl = Image.new("L", (s, s), 0)
    ImageDraw.Draw(hl).ellipse((P(282), P(320), P(382), P(550)), fill=255)
    hl = hl.rotate(-45, center=(P(332), P(435)), resample=Image.BICUBIC).filter(ImageFilter.GaussianBlur(P(7)))
    base = Image.alpha_composite(base, tinted((s, s), ImageChops.multiply(hl, mask), (255, 255, 255), 245))
    dot = mask_from((s, s), lambda d: d.ellipse((P(462), P(352), P(504), P(394)), fill=255), blur=P(4))
    base = Image.alpha_composite(base, tinted((s, s), ImageChops.multiply(dot, mask), (255, 255, 255), 235))

    # ear cups on the band ends
    d = ImageDraw.Draw(base)
    for ang in (198, 342):
        th = math.radians(ang)
        ex, ey = bcx + band_r * math.cos(th), bcy + band_r * math.sin(th)
        d.ellipse((P(ex - 92), P(ey - 108), P(ex + 92), P(ey + 108)), fill=D2["INK"] + (255,))
        d.ellipse((P(ex - 58), P(ey - 72), P(ex + 58), P(ey + 72)), fill=D2["PINK"] + (255,))
        d.ellipse((P(ex - 36), P(ey - 50), P(ex + 6), P(ey - 10)), fill=(255, 255, 255, 120))

    cute_face(d, P(bcx), P(bcy + 6), P(390), eye_dx=0.27, eye_dy=-0.02, eye_rx=0.075, eye_ry=0.098,
              blush_dx=0.40, blush_dy=0.17, blush_rx=0.072, blush_ry=0.038, mouth_w=0.08, mouth_y=0.24, ink=D2["INK"] + (255,))
    return base.resize((size_out, size_out), Image.LANCZOS).convert("RGB")


# ----------------------------------------------------------------------------
# dir-3 · 涟漪音符  (Topo Outdoor mechanism: irregular contour field, every 3rd thicker)
# ----------------------------------------------------------------------------
D3 = dict(
    BG_TOP=(232, 250, 255),
    BG_BOT=(208, 238, 250),
    LINE=(47, 111, 216),
    CORAL=(255, 110, 142),
    CORAL_LIGHT=(255, 150, 170),
    CORAL_DARK=(222, 72, 108),
    INK=(60, 40, 70),
)


def render_ripple(size_out: int = 1024) -> Image.Image:
    s = 1024 * SS
    P = lambda v: v * (s / 1024)  # noqa: E731
    hx, hy, hrx, hry = 500, 612, 140, 114

    base = A.gradient_image((s, s), [D3["BG_TOP"], D3["BG_BOT"]], angle=90).convert("RGBA")

    # ripple field — irregular rings, every 3rd thicker, fading outward
    rings = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rings)
    rnd = random.Random(6)
    for i in range(10):
        r = 160 + 64 * i
        a = int(220 - i * 17)
        w = 16 if i % 3 == 2 else 7
        wobbly_ring(rd, P(hx), P(hy), P(r), 0.035, 3, rnd.uniform(0, 6.28), 0.022, 5, rnd.uniform(0, 6.28), D3["LINE"] + (a,), int(P(w)))
    base = Image.alpha_composite(base, rings)

    sx = hx + hrx - 26

    def draw_note(d):
        d.ellipse((P(hx - hrx), P(hy - hry), P(hx + hrx), P(hy + hry)), fill=255)
        d.rounded_rectangle((P(sx - 36), P(230), P(sx + 8), P(hy)), radius=P(22), fill=255)
        pts = [(sx + 8, 230), (sx + 152, 246), (sx + 172, 338), (sx + 104, 444), (sx + 8, 426)]
        d.polygon([(P(x), P(y)) for x, y in pts], fill=255)
        d.ellipse((P(sx + 12), P(220), P(sx + 164), P(382)), fill=255)

    mask = mask_from((s, s), draw_note, blur=P(6))
    om = outline_mask(mask, P(13))
    sh = offset_mask(mask, 0, P(16)).filter(ImageFilter.GaussianBlur(P(14)))
    base = Image.alpha_composite(base, tinted((s, s), sh, (40, 90, 170), 110))
    base = Image.alpha_composite(base, tinted((s, s), om, (255, 255, 255), 255))
    base = Image.alpha_composite(base, gradient_in_mask((s, s), mask, [D3["CORAL_LIGHT"], D3["CORAL"]], angle=100))
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(hx - hrx), P(hy + hry - 84), P(hx + hrx), P(hy + hry + 14)), D3["CORAL_DARK"], 170, blur=P(20)))
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(hx - 104), P(hy - 96), P(hx - 10), P(hy - 36)), (255, 255, 255), 235, blur=P(8), angle=-20))
    base = Image.alpha_composite(base, ellipse_in_mask((s, s), mask, (P(sx - 32), P(256), P(sx + 2), P(430)), (255, 255, 255), 110, blur=P(6)))
    d = ImageDraw.Draw(base)
    cute_face(d, P(hx - 6), P(hy + 10), P(252), eye_dx=0.35, eye_dy=-0.02, eye_rx=0.085, eye_ry=0.105,
              blush_dx=0.40, blush_dy=0.22, blush_rx=0.072, blush_ry=0.038, mouth_w=0.085, mouth_y=0.30, ink=D3["INK"] + (255,))

    # splash droplets at the waterline, same white-outline treatment
    for dx, dy, r in ((318, 540, 16), (692, 528, 12), (300, 690, 10)):
        dm = mask_from((s, s), lambda d, dx=dx, dy=dy, r=r: d.ellipse((P(dx - r), P(dy - r), P(dx + r), P(dy + r)), fill=255), blur=0)
        base = Image.alpha_composite(base, tinted((s, s), outline_mask(dm, P(8)), (255, 255, 255), 255))
        base = Image.alpha_composite(base, tinted((s, s), dm, D3["CORAL"], 255))
    return base.resize((size_out, size_out), Image.LANCZOS).convert("RGB")


# ----------------------------------------------------------------------------
# presentation board + small-size strip + checks
# ----------------------------------------------------------------------------

def _font(size: int):
    for p in (r"C:\Windows\Fonts\msyhbd.ttc", r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\segoeuib.ttf"):
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                continue
    return ImageFont.load_default()


def board(items, out_path: str) -> None:
    """items: list of (title, subtitle, 1024 image). Light neutral board, 600px icons, small-size strips."""
    cell, pad, gap = 600, 60, 60
    W = pad * 2 + cell * len(items) + gap * (len(items) - 1)
    H = pad + cell + 28 + 44 + 16 + 24 + 190 + pad
    img = Image.new("RGB", (W, H), (243, 243, 247))
    d = ImageDraw.Draw(img)
    f_t, f_s, f_xs = _font(34), _font(22), _font(18)
    for i, (title, sub, icon) in enumerate(items):
        x0 = pad + i * (cell + gap)
        # rounded-corner preview (iOS-like squircle hint)
        prev = icon.resize((cell, cell), Image.LANCZOS)
        m = Image.new("L", (cell, cell), 0)
        ImageDraw.Draw(m).rounded_rectangle((0, 0, cell - 1, cell - 1), radius=int(cell * 0.225), fill=255)
        img.paste(prev, (x0, pad), m)
        d.text((x0, pad + cell + 26), title, font=f_t, fill=(28, 28, 36))
        d.text((x0, pad + cell + 28 + 44), sub, font=f_s, fill=(110, 110, 125))
        # small sizes
        y_strip = pad + cell + 28 + 44 + 16 + 24 + 190
        x = x0
        for sz in (180, 120, 87, 60):
            sm = icon.resize((sz, sz), Image.LANCZOS)
            ms = Image.new("L", (sz, sz), 0)
            ImageDraw.Draw(ms).rounded_rectangle((0, 0, sz - 1, sz - 1), radius=int(sz * 0.225), fill=255)
            img.paste(sm, (x, y_strip - sz), ms)
            d.text((x, y_strip + 6), f"{sz}", font=f_xs, fill=(140, 140, 150))
            x += sz + 26
    img.save(out_path, "PNG", optimize=True)


def ascii_preview(img, bg_rgb, cols=64, rows=32, thr=60) -> str:
    small = img.resize((cols, rows), Image.BOX)
    arr = np.asarray(small).astype(int)
    diff = np.abs(arr - np.array(bg_rgb)).sum(axis=2) > thr
    return "\n".join("".join("#" if v else "." for v in row) for row in diff)


def contrast(c1, c2) -> float:
    def lum(c):
        ch = [v / 255 for v in c[:3]]
        ch = [v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4 for v in ch]
        return 0.2126 * ch[0] + 0.7152 * ch[1] + 0.0722 * ch[2]
    l1, l2 = sorted((lum(c1), lum(c2)), reverse=True)
    return (l1 + 0.05) / (l2 + 0.05)


def checks(name, img, bg_rgb, face_rgb, ink_rgb, face_box, accent_rgb=None) -> dict:
    arr = np.asarray(img).astype(int)
    diff = np.abs(arr - np.array(bg_rgb)).sum(axis=2) > 60
    ys, xs = np.where(diff)
    bbox = (int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max()))
    cov_w = (bbox[2] - bbox[0]) / 1024
    cov_h = (bbox[3] - bbox[1]) / 1024
    center = ((bbox[0] + bbox[2]) / 2048, (bbox[1] + bbox[3]) / 2048)
    accent_share = None
    if accent_rgb is not None:
        accent_share = round(100 * float((np.abs(arr - np.array(accent_rgb)).sum(axis=2) < 90).mean()), 1)

    def dark_in_face(sz):
        """dark pixels + darkest luminance inside the face box at a given icon size."""
        a = np.asarray(img.resize((sz, sz), Image.LANCZOS)).astype(int)
        l = 0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]
        k = sz / 1024
        x0, y0, x1, y1 = (int(v * k) for v in face_box)
        sub = l[y0:y1, x0:x1]
        return int((sub < 100).sum()), int(sub.min())

    d60, m60 = dark_in_face(60)
    d120, m120 = dark_in_face(120)
    q = img.quantize(colors=6, method=Image.Quantize.MEDIANCUT)
    pal = q.getpalette()
    counts = sorted(q.getcolors(), reverse=True)
    palette = [(tuple(pal[i * 3:i * 3 + 3]), round(100 * n / (1024 * 1024))) for n, i in counts]
    res = dict(bbox=bbox, coverage=f"{cov_w:.0%}x{cov_h:.0%}", center=(round(center[0], 2), round(center[1], 2)),
               face_dark_px_60=d60, face_min_lum_60=m60, face_dark_px_120=d120, face_min_lum_120=m120,
               accent_share_pct=accent_share, palette=palette, contrast_face_ink=round(contrast(face_rgb, ink_rgb), 2),
               contrast_bg_face=round(contrast(bg_rgb, face_rgb), 2))
    print(f"\n[{name}] bbox={bbox} coverage={res['coverage']} center={res['center']}  accent={accent_share}%  "
          f"face dark px @60={d60} (min lum {m60}) @120={d120} (min lum {m120})  "
          f"contrast face/ink={res['contrast_face_ink']} bg/face={res['contrast_bg_face']}")
    print(f"   palette: {palette}")
    return res


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    report = []
    renders = [
        ("dir-1-gummy-note.png", render_gummy, "A · 软糖音符", "Andy Works / (Not Boring) 玩味 3D · 果冻光泽 + 挂滴",
         D1["BG"], (255, 182, 116), D1["INK"], (290, 600, 460, 760), (255, 158, 92)),
        ("dir-2-droplet-kun.png", render_droplet, "B · 水滴君", "Duolingo 机制 · 一个色相撑满 · 平涂 + 高光月牙",
         D2["BG"], D2["CREAM"], D2["INK"], (380, 560, 644, 740), D2["CREAM"]),
        ("dir-3-ripple-note.png", render_ripple, "C · 涟漪音符", "Topo Outdoor 等高线机制 · 涟漪线场铺满",
         ((232 + 208) // 2, (250 + 238) // 2, 255), (255, 130, 156), D3["INK"], (380, 570, 610, 710), D3["CORAL"]),
    ]
    items = []
    for fname, fn, title, sub, bg, face_rgb, ink, fbox, accent in renders:
        img = fn(1024)
        path = os.path.join(OUT, fname)
        img.save(path, "PNG", optimize=True)
        print("wrote", path)
        report.append((fname, checks(fname, img, bg, face_rgb, ink, fbox, accent)))
        print(ascii_preview(img, bg))
        items.append((title, sub, img))
    board(items, os.path.join(OUT, "board.png"))
    print("\nwrote", os.path.join(OUT, "board.png"))

    # ---- final version of the chosen direction (A · 软糖音符) ----
    final = render_gummy(1024, final=True)
    fpath = os.path.join(OUT, "dir-1-gummy-note-final.png")
    final.save(fpath, "PNG", optimize=True)
    print("wrote", fpath)
    report.append(("dir-1-gummy-note-final.png", checks("dir-1-gummy-note-final.png", final, D1["BG"], (255, 182, 116), D1["INK"], (290, 600, 460, 760), (255, 158, 92))))
    print(ascii_preview(final, D1["BG"]))
    # iOS 26 dark appearance (bonus, not installed)
    dark = render_gummy(1024, final=True, bg=(30, 20, 76))
    dark.save(os.path.join(OUT, "dir-1-gummy-note-dark.png"), "PNG", optimize=True)
    print("wrote", os.path.join(OUT, "dir-1-gummy-note-dark.png"))
    # before (draft) / after (final) side by side, first vs last polish round
    draft = items[0][2]
    ba = Image.new("RGB", (1024 * 2 + 60, 1024 + 90), (243, 243, 247))
    dba = ImageDraw.Draw(ba)
    dba.text((0, 22), "初稿（给你选的那版）", font=_font(36), fill=(28, 28, 36))
    dba.text((1024 + 60, 22), "正式版（两轮打磨后）", font=_font(36), fill=(28, 28, 36))
    ba.paste(draft, (0, 90))
    ba.paste(final, (1024 + 60, 90))
    ba.save(os.path.join(OUT, "before-after-A.png"), "PNG", optimize=True)
    print("wrote", os.path.join(OUT, "before-after-A.png"))

    with open(os.path.join(OUT, "checks.txt"), "w", encoding="utf-8") as f:
        for fname, r in report:
            f.write(f"{fname}\n{r}\n")


if __name__ == "__main__":
    main()
