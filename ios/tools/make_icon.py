"""Renders the 1024px app icon: a rainbow rack of spools seen edge-on, on a rod."""
from PIL import Image, ImageDraw, ImageFilter
import sys

S = 1024
out = sys.argv[1]
img = Image.new("RGB", (S, S))
px = img.load()
top, bot = (34, 38, 58), (14, 16, 26)
for y in range(S):
    t = y / (S - 1)
    c = tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3))
    for x in range(S):
        px[x, y] = c

colors = [(238, 64, 64), (255, 140, 40), (255, 205, 50), (70, 200, 100), (40, 160, 235), (90, 100, 235), (170, 90, 230)]
fills = [1.0, 0.8, 0.9, 0.55, 1.0, 0.7, 0.4]
n = len(colors)
sw, gap = 96, 22           # spool width, gap
total = n * sw + (n - 1) * gap
x0 = (S - total) // 2
cy = 520
H = 560                    # flange height
core = 0.36

def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c)

layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)

# rod (behind spools)
d.rounded_rectangle((60, cy - 22, S - 60, cy + 22), 22, fill=(190, 195, 205, 255))
d.rounded_rectangle((60, cy - 22, S - 60, cy - 4), 18, fill=(235, 238, 245, 255))

for i, (c, f) in enumerate(zip(colors, fills)):
    x = x0 + i * (sw + gap)
    # flange silhouette
    d.rounded_rectangle((x, cy - H // 2, x + sw, cy + H // 2), 22, fill=(255, 255, 255, 30), outline=(255, 255, 255, 90), width=3)
    hub = int(H * core)
    d.rounded_rectangle((x + 14, cy - hub // 2, x + sw - 14, cy + hub // 2), 10, fill=(150, 154, 165, 255))
    r = (core ** 2 + f * (1 - core ** 2)) ** 0.5
    bh = int(H * r)
    bx0, bx1, by0, by1 = x + 14, x + sw - 14, cy - bh // 2, cy + bh // 2
    # vertical shading for a cylinder look
    body = Image.new("RGBA", (bx1 - bx0, by1 - by0))
    bd = ImageDraw.Draw(body)
    for yy in range(by1 - by0):
        t = yy / max(1, by1 - by0 - 1)
        k = max(0.55, min(1.28, 0.55 + 0.75 * (1 - abs(t - 0.3) / 0.7)))
        bd.line((0, yy, bx1 - bx0, yy), fill=shade(c, k) + (255,))
    mask = Image.new("L", body.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, body.size[0] - 1, body.size[1] - 1), 10, fill=255)
    layer.paste(body, (bx0, by0), mask)
    # dark flange edges
    d.rounded_rectangle((x, cy - H // 2, x + 9, cy + H // 2), 5, fill=(20, 22, 32, 230))
    d.rounded_rectangle((x + sw - 9, cy - H // 2, x + sw, cy + H // 2), 5, fill=(20, 22, 32, 230))

shadow = layer.filter(ImageFilter.GaussianBlur(14))
sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sh.paste((0, 0, 0, 110), (0, 0), shadow.split()[3])
img = Image.alpha_composite(img.convert("RGBA"), sh.transform(sh.size, Image.AFFINE, (1, 0, 0, 0, 1, -14)))
img = Image.alpha_composite(img, layer)
img.convert("RGB").save(out)
