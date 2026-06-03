#!/usr/bin/env python3
import math
from PIL import Image, ImageDraw

S = 2048           # supersample canvas
c = S / 2
R = 560            # ring radius
RW = 150           # ring stroke width

def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

top = (252, 190, 92)     # honey
bot = (206, 74, 16)      # burnt orange

# --- gradient ---
grad = Image.new("RGB", (S, S), top)
gd = ImageDraw.Draw(grad)
for y in range(S):
    gd.line([(0, y), (S, y)], fill=lerp(top, bot, y / S))

# --- squircle mask ---
mask = Image.new("L", (S, S), 0)
md = ImageDraw.Draw(mask)
radius = int(0.2237 * S)
md.rounded_rectangle([0, 0, S - 1, S - 1], radius=radius, fill=255)

icon = Image.new("RGBA", (S, S), (0, 0, 0, 0))
icon.paste(grad, (0, 0), mask)

# subtle top sheen
sheen = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sd = ImageDraw.Draw(sheen)
for y in range(int(S * 0.5)):
    a = int(46 * (1 - y / (S * 0.5)))
    sd.line([(0, y), (S, y)], fill=(255, 255, 255, a))
icon = Image.alpha_composite(icon, Image.composite(sheen, Image.new("RGBA", (S, S), (0,0,0,0)), mask))

d = ImageDraw.Draw(icon)
white = (255, 255, 255, 255)

def cap(x, y, w):
    r = w / 2
    d.ellipse([x - r, y - r, x + r, y + r], fill=white)

# --- progress ring (gap at bottom) ---
start, end = 130, 410     # 280° arc, 80° gap centered at bottom
d.arc([c - R, c - R, c + R, c + R], start=start, end=end, fill=white, width=RW)

# --- checkmark ---
pts = [(742, 1028), (952, 1248), (1332, 720)]
d.line(pts, fill=white, width=RW, joint="curve")
for (x, y) in pts:
    cap(x, y, RW)

# downscale & export iconset
icon = icon.resize((1024, 1024), Image.LANCZOS)
icon.save("AppIcon_1024.png")

import os
os.makedirs("AppIcon.iconset", exist_ok=True)
specs = [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)]
for base, scale in specs:
    px = base * scale
    img = icon.resize((px, px), Image.LANCZOS)
    name = f"icon_{base}x{base}{'@2x' if scale==2 else ''}.png"
    img.save(os.path.join("AppIcon.iconset", name))
print("done")
