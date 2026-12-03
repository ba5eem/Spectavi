"""Draws the Spectavi app icon: the three AISHUD range rings behind a crosshair.

Run from the ios/ folder:  python3 scripts/make-icon.py
Writes Spectavi/Assets.xcassets/AppIcon.appiconset/AppIcon.png (1024 x 1024).
"""
from PIL import Image, ImageDraw

S = 1024
OUT = "Spectavi/Assets.xcassets/AppIcon.appiconset/AppIcon.png"

img = Image.new("RGB", (S, S))
d = ImageDraw.Draw(img)
for y in range(S):  # deep sea-blue gradient, lighter at the horizon
    t = y / S
    d.line([(0, y), (S, y)], fill=(int(8 + 14 * t), int(20 + 40 * t), int(44 + 60 * t)))

cx, cy = S // 2, int(S * 0.56)
rings = [(430, (52, 214, 74)), (300, (255, 214, 10)), (170, (255, 69, 58))]  # green 2-3 mi, yellow 1-2, red < 1
for r, color in rings:
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=color, width=34)

white = (245, 248, 250)
d.ellipse([cx - 38, cy - 38, cx + 38, cy + 38], fill=white)
for dx, dy in [(0, -1), (0, 1), (-1, 0), (1, 0)]:
    x0, y0 = cx + dx * 70, cy + dy * 70
    x1, y1 = cx + dx * 125, cy + dy * 125
    d.line([(x0, y0), (x1, y1)], fill=white, width=22)

img.save(OUT)
print("wrote", OUT)
