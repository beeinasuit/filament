"""Renders the app icons: a rack of spools seen head-on (edge-on), rainbow filament
between solid flange plates, hanging on a rod.

usage: make_icon.py <white|black|cardboard> <out.png>
"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

style, out = sys.argv[1], sys.argv[2]
OUT, SS = 1024, 2
S = OUT * SS
k = lambda v: int(round(v * SS))

STYLES = {
    #            flange face       flange edge      hub               dots (rgba)          background gradient
    "white":     ((246, 247, 250), (176, 181, 194), (150, 156, 170), (130, 136, 150, 160), [(72, 52, 190), (150, 60, 200), (255, 110, 120)]),
    "black":     ((44, 46, 54),    (10, 11, 14),    (96, 100, 112),  (150, 156, 170, 120), [(255, 176, 60), (255, 106, 90), (236, 70, 140)]),
    "cardboard": ((208, 163, 111), (150, 108, 66),  (176, 134, 88),  None,                 [(30, 190, 170), (40, 150, 215), (70, 100, 225)]),
}
face, edge, hub, dots, bg = STYLES[style]
shade = lambda c, f: tuple(max(0, min(255, int(v * f))) for v in c)

# ---- background
yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
t = ((xx + yy) / (2 * S))[..., None]
c0, c1, c2 = (np.array(c, np.float32) for c in bg)
arr = np.where(t < 0.5, c0 + (c1 - c0) * (t / 0.5), c1 + (c2 - c1) * ((t - 0.5) / 0.5))
img = Image.fromarray(arr.astype(np.uint8), "RGB").convert("RGBA")

# ---- layout
colors = [(236, 64, 72), (255, 150, 40), (255, 208, 56), (64, 190, 100), (44, 164, 238)]
fills  = [1.00, 0.72, 0.90, 0.55, 0.85]
N = len(colors)
FL, BODY, GAP = 26, 92, 16            # flange thickness, filament width, gap between spools
W = BODY + 2 * FL
H = 620                                # flange height
CORE = 0.34
total = N * W + (N - 1) * GAP
x0 = (1024 - total) / 2
cy = 512 + 6
top, bot = cy - H / 2, cy + H / 2

layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)

def rrect(box, r, **kw):
    d.rounded_rectangle([k(box[0]), k(box[1]), k(box[2]), k(box[3])], k(r), **kw)

def vgrad_paste(box, r, stops, radius):
    """Paste a vertical gradient (list of (pos, rgb)) clipped to a rounded rect."""
    bx0, by0, bx1, by1 = [k(v) for v in box]
    w, h = bx1 - bx0, by1 - by0
    ys = np.linspace(0, 1, h, dtype=np.float32)
    pos = np.array([p for p, _ in stops], np.float32)
    cols = np.array([c for _, c in stops], np.float32)
    g = np.stack([np.interp(ys, pos, cols[:, i]) for i in range(3)], axis=1)
    tile = Image.fromarray(np.repeat(g[:, None, :], w, axis=1).astype(np.uint8), "RGB").convert("RGBA")
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), k(radius), fill=255)
    layer.paste(tile, (bx0, by0), m)

# ---- wall rod, behind the spools, with end brackets
rod_y = cy
rrect((x0 - 62, rod_y - 15, x0 + total + 62, rod_y + 15), 15, fill=(196, 201, 212, 255))
rrect((x0 - 62, rod_y - 15, x0 + total + 62, rod_y - 3), 12, fill=(240, 243, 250, 255))
for bx in (x0 - 62, x0 + total + 26):
    rrect((bx, rod_y - 46, bx + 36, rod_y + 46), 12, fill=(38, 40, 52, 255))

for i, (c, f) in enumerate(zip(colors, fills)):
    sx = x0 + i * (W + GAP)
    fx0, fx1 = sx, sx + W
    bx0, bx1 = sx + FL, sx + FL + BODY
    # translucent gap between flanges (empty part of the spool)
    rrect((bx0 - 2, top + 8, bx1 + 2, bot - 8), 8, fill=face + (46,))
    # hub tube
    hh = H * CORE
    vgrad_paste((bx0, cy - hh / 2, bx1, cy + hh / 2), 4, [(0, shade(hub, 1.2)), (0.5, hub), (1, shade(hub, 0.6))], 4)
    # wound filament: height = real wound diameter
    rad = (CORE ** 2 + f * (1 - CORE ** 2)) ** 0.5
    bh = H * rad
    vgrad_paste((bx0, cy - bh / 2, bx1, cy + bh / 2), 8,
                [(0, shade(c, 0.55)), (0.18, shade(c, 1.12)), (0.38, shade(c, 1.32)), (0.62, shade(c, 0.95)), (1, shade(c, 0.5))], 8)
    # filament strand lines
    sd = ImageDraw.Draw(layer, "RGBA")
    ty = cy - bh / 2 + 22
    while ty < cy + bh / 2 - 12:
        sd.line((k(bx0 + 6), k(ty), k(bx1 - 6), k(ty)), fill=(0, 0, 0, 16), width=k(2)); ty += 22
    # flange plates: rim, then face, with perforations and a highlight
    for fx in (fx0, bx1):
        rrect((fx, top, fx + FL, bot), 14, fill=edge + (255,))
        vgrad_paste((fx + 3, top + 3, fx + FL - 3, bot - 3), 11,
                    [(0, shade(face, 1.0)), (0.5, shade(face, 0.97)), (1, shade(face, 0.82))], 8)
        if dots:
            dd = ImageDraw.Draw(layer, "RGBA")
            ry = top + 40
            while ry < bot - 30:
                if abs(ry - cy) > hh / 2 + 14:
                    dd.ellipse((k(fx + FL / 2 + 2 - 3.2), k(ry - 3.6), k(fx + FL / 2 + 2 + 3.2), k(ry + 3.6)), fill=dots)
                ry += 20
        # glossy highlight strip
        rrect((fx + 5, top + 20, fx + 10, bot - 20), 2, fill=(255, 255, 255, 70 if style != "black" else 40))

# ---- soft shadow under everything, cast on the wall
alpha = layer.split()[3]
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
shadow.paste((0, 0, 0, 120), (0, 0), alpha.filter(ImageFilter.GaussianBlur(k(14))))
shadow = shadow.transform(shadow.size, Image.AFFINE, (1, 0, -k(10), 0, 1, -k(16)))
img = Image.alpha_composite(img, shadow)
img = Image.alpha_composite(img, layer)
img.convert("RGB").resize((OUT, OUT), Image.LANCZOS).save(out)
