# Makes the awake, smiling hamster (HamsterHappy.png) from the sleeping one by opening its eyes.
# python3 tools/make_happy_hamster.py Spoolrack/Resources/Assets.xcassets/HamsterSleep.imageset/HamsterSleep.png out.png
import sys
from PIL import Image, ImageDraw
import numpy as np
src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGBA")
a = np.array(im).astype(float)
dark = (a[:,:,0] < 160) & (a[:,:,2] > 70) & (a[:,:,3] > 200)
def box(x0, x1, y0, y1):
    ys, xs = np.nonzero(dark[y0:y1, x0:x1]); return x0+xs.min(), x0+xs.max(), y0+ys.min(), y0+ys.max()
eyes = [box(235, 320, 180, 220), box(370, 436, 180, 215)]

# erase closed-eye arcs: interpolate each column between clean pixels above and below
for (x0, x1, y0, y1) in eyes:
    x0 -= 4; x1 += 4; y0 -= 5; y1 += 5
    for x in range(x0, x1+1):
        top, bot = a[y0, x].copy(), a[y1, x].copy()
        for y in range(y0, y1+1):
            t = (y - y0) / (y1 - y0); a[y, x] = top*(1-t) + bot*t
base = Image.fromarray(a.clip(0,255).astype(np.uint8), "RGBA")
S = 4
ov = Image.new("RGBA", (base.width*S, base.height*S), (0,0,0,0)); d = ImageDraw.Draw(ov)
ink = (94, 53, 111, 255)
for (x0, x1, y0, y1) in eyes:
    cx, cy = (x0+x1)/2, (y0+y1)/2 + 2
    rx, ry = 13, 16
    # blush below/outside the eye
    bx = cx + (-14 if cx < 340 else 12)
    d.ellipse([(bx-20)*S, (cy+22)*S, (bx+20)*S, (cy+36)*S], fill=(240, 120, 110, 110))
    d.ellipse([(cx-rx)*S, (cy-ry)*S, (cx+rx)*S, (cy+ry)*S], fill=ink)
    d.ellipse([(cx-7)*S, (cy-11)*S, (cx+1)*S, (cy-3)*S], fill=(255,255,255,255))
    d.ellipse([(cx+3)*S, (cy+3)*S, (cx+8)*S, (cy+8)*S], fill=(255,255,255,235))
ov = ov.resize(base.size, Image.LANCZOS)
Image.alpha_composite(base, ov).save(out, optimize=True)
