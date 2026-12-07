"""Renders the app icons: a stylized spool on its side (3/4 view), rainbow filament.

usage: make_icon.py <white|black|cardboard> <out.png>
"""
import sys, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

style, out = sys.argv[1], sys.argv[2]
OUT, SS = 1024, 2
S = OUT * SS

STYLES = {
    #            face            rim             hub hole       dots (rgba)         background gradient (top-left -> bottom-right)
    "white":     ((246, 247, 250), (190, 194, 204), (70, 74, 86),  (120, 126, 140, 150), [(72, 52, 190), (150, 60, 200), (255, 110, 120)]),
    "black":     ((34, 36, 42),    (14, 15, 18),    (8, 8, 10),    (150, 156, 170, 110), [(255, 176, 60), (255, 106, 90), (236, 70, 140)]),
    "cardboard": ((205, 160, 108), (160, 117, 72),  (92, 62, 36),  None,                 [(30, 190, 170), (40, 150, 215), (70, 100, 225)]),
}
face, rim, hole, dots, bg = STYLES[style]

# ---- background: diagonal 3-stop gradient
yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
t = ((xx + yy) / (2 * S))[..., None]
c0, c1, c2 = (np.array(c, np.float32) for c in bg)
arr = np.where(t < 0.5, c0 + (c1 - c0) * (t / 0.5), c1 + (c2 - c1) * ((t - 0.5) / 0.5))
img = Image.fromarray(arr.astype(np.uint8), "RGB").convert("RGBA")

def shade(c, k): return tuple(max(0, min(255, int(v * k))) for v in c)

# ---- geometry (in 1024 space, scaled by SS)
R, RX, L = 330, 118, 320            # flange radius, flange ellipse half-width, spool length
CX, CY = 512 + L // 2 + 10, 540     # front flange center
BX, BY = CX - L, CY - 56            # back flange center
THICK = 22                          # flange thickness
r = int(R * 0.80)                   # wound filament radius
k = lambda v: int(v * SS)

def ell(d, cx, cy, rx, ry, **kw):
    d.ellipse((k(cx - rx), k(cy - ry), k(cx + rx), k(cy + ry)), **kw)

def paste_masked(base, tile, mask):
    base.paste(tile, (0, 0), mask)

# ---- soft floor shadow
sh = Image.new("L", (S, S), 0)
ImageDraw.Draw(sh).ellipse((k(BX - RX), k(CY + R - 30), k(CX + RX + 40), k(CY + R + 60)), fill=120)
sh = sh.filter(ImageFilter.GaussianBlur(k(22)))
black_layer = Image.new("RGBA", (S, S), (0, 0, 0, 255)); black_layer.putalpha(sh)
img = Image.alpha_composite(img, black_layer)

layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)

# ---- back flange (we see its inner face as a rim around the filament)
ell(d, BX, BY, RX, R, fill=rim + (255,))
ell(d, BX + 6, BY, RX - 8, R - 8, fill=shade(face, 0.82) + (255,))

# ---- filament body: rainbow across the length, shaded like a cylinder
bx0, bx1 = BX + 14, CX - THICK
body_mask = Image.new("L", (S, S), 0)
bm = ImageDraw.Draw(body_mask)
bm.polygon([(k(bx0), k(BY - r)), (k(bx1), k(CY - r)), (k(bx1), k(CY + r)), (k(bx0), k(BY + r))], fill=255)
ratio = RX / R
ell(bm, bx0, BY, RX * 0.80, r, fill=255)           # rounded far end
rainbow = [(236, 64, 72), (255, 140, 40), (255, 208, 56), (72, 200, 104), (44, 164, 238), (110, 100, 236), (178, 92, 232)]
stops = np.array(rainbow, np.float32)
x_start, x_end = k(bx0 - RX * 0.8), k(bx1)
col = np.zeros((1, S, 3), np.float32)
for ix in range(S):
    p = min(1.0, max(0.0, (ix - x_start) / (x_end - x_start))) * (len(rainbow) - 1)
    a = min(int(p), len(rainbow) - 2); fr = p - a
    col[0, ix] = stops[a] * (1 - fr) + stops[a + 1] * fr
col = np.repeat(col, S, axis=0)
vy = (np.arange(S, dtype=np.float32) - k(BY - r)) / max(1, k(2 * r))
shadev = np.clip(0.55 + 0.80 * (1 - np.abs(vy - 0.30) / 0.72), 0.50, 1.30)[:, None, None]
body = Image.fromarray(np.clip(col * shadev, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
# strand rings
bd = ImageDraw.Draw(body, "RGBA")
x = bx0 + 18
while x < bx1 - 6:
    bd.line((k(x), 0, k(x), S), fill=(0, 0, 0, 22), width=k(2)); x += 15
layer.paste(body, (0, 0), body_mask)

# ---- front flange: thickness (rim) then face
ell(d, CX - THICK, CY, RX, R, fill=rim + (255,))
poly = [(k(CX - THICK), k(CY - R)), (k(CX), k(CY - R)), (k(CX), k(CY + R)), (k(CX - THICK), k(CY + R))]
d.polygon(poly, fill=rim + (255,))
ell(d, CX, CY, RX, R, fill=face + (255,))
ell(d, CX, CY, RX - 5, R - 5, outline=shade(face, 0.86) + (255,), width=k(4))
# raised ring + hub hole
ell(d, CX, CY, RX * 0.50, R * 0.46, fill=shade(face, 0.93) + (255,))
ell(d, CX, CY, RX * 0.34, R * 0.33, fill=hole + (255,))
ell(d, CX + 5, CY + 8, RX * 0.27, R * 0.27, fill=shade(hole, 0.55) + (255,))
# perforations
if dots:
    dd = ImageDraw.Draw(layer, "RGBA")
    rho = 0.56
    while rho < 0.93:
        n = int(2 * math.pi * rho * R / 26)
        for j in range(n):
            a = 2 * math.pi * j / n + rho * 3
            px, py = CX + RX * rho * math.cos(a), CY + R * rho * math.sin(a)
            ell(dd, px, py, 3.2, 8.5, fill=dots)
        rho += 0.065
# glossy highlight on the face
hl = Image.new("L", (S, S), 0)
ImageDraw.Draw(hl).ellipse((k(CX - RX * 0.9), k(CY - R * 0.95), k(CX + RX * 0.2), k(CY - R * 0.15)), fill=70)
hl = hl.filter(ImageFilter.GaussianBlur(k(18)))
face_mask = Image.new("L", (S, S), 0); ImageDraw.Draw(face_mask).ellipse((k(CX - RX), k(CY - R), k(CX + RX), k(CY + R)), fill=255)
hl_arr = (np.array(hl, np.float32) * (np.array(face_mask, np.float32) / 255)).astype(np.uint8)
white = Image.new("RGBA", (S, S), (255, 255, 255, 255)); white.putalpha(Image.fromarray(hl_arr))
layer = Image.alpha_composite(layer, white)

img = Image.alpha_composite(img, layer)
img.convert("RGB").resize((OUT, OUT), Image.LANCZOS).save(out)
