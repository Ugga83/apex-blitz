"""Logo do menu: JPG s tmavým pozadím -> oříznuté průhledné PNG (resources/logo.png).

Použití: python tools/gen_logo.py <vstup.jpg>
Pozadí se odstraní zaplavením od okrajů (tmavé pixely spojené s krajem), takže tmavé
části uvnitř loga (pneumatiky, obrysy) zůstanou. Spodní stuha s nápisem se odřízne.
"""
import sys
import numpy as np
from PIL import Image, ImageFilter

src = sys.argv[1]
im = Image.open(src).convert("RGB")
a = np.asarray(im).astype(np.float32)

# Oříznutí: bez stuhy s nápisem (spodek) a bez prázdných okrajů.
CROP = (100, 280, 1920, 1500)  # x0, y0, x1, y1 v původním 2000x2000
a = a[CROP[1]:CROP[3], CROP[0]:CROP[2]]

mx = a.max(axis=2)
dark = mx < 64
H, W = dark.shape
bg = np.zeros_like(dark)
stack = [(x, 0) for x in range(W)] + [(0, y) for y in range(H)] + [(W - 1, y) for y in range(H)]
while stack:
    x, y = stack.pop()
    if 0 <= x < W and 0 <= y < H and dark[y, x] and not bg[y, x]:
        bg[y, x] = True
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
print("bg", bg.mean())

alpha = np.where(bg, 0.0, 255.0)
# Měkký okraj: rozmazání masky + mírné zúžení, ať nezůstane tmavý lem.
m = Image.fromarray(alpha.astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.2))
alpha = np.asarray(m).astype(np.float32)

# Spodek vyblednout (ořez prochází dráhou).
h = alpha.shape[0]
fade = 110
alpha[h - fade:] *= np.linspace(1, 0, fade)[:, None]

out = np.dstack([a, alpha]).astype(np.uint8)
img = Image.fromarray(out, "RGBA")
bbox = img.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
img = img.crop(bbox)
img.thumbnail((1024, 1024), Image.LANCZOS)
img.save("resources/logo.png", optimize=True)
print("logo.png", img.size)
