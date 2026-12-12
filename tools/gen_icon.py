"""Generuje ikonu aplikace a úvodní obrazovku: python tools/gen_icon.py (vyžaduje pillow)."""
from PIL import Image, ImageDraw, ImageFilter, ImageFont
import os

OUT = os.path.join(os.path.dirname(__file__), "..")
ORANGE = (255, 140, 31)
NAVY = (8, 8, 20)
S = 4  # supersampling


def bg(size, rounded=False):
	im = Image.new("RGB", (size, size), NAVY)
	px = im.load()
	for y in range(size):
		for x in range(size):
			t = (x + y) / (2 * size)
			px[x, y] = (int(10 + 40 * (1 - t)), int(8 + 14 * (1 - t)), int(24 + 50 * (1 - t)))
	return im


def mark(size, scale=1.0):
	"""Průhledná vrstva se znakem: písmeno A z rychlostních pruhů a vrchol (apex)."""
	n = size * S
	im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
	d = ImageDraw.Draw(im)
	c = n / 2

	def P(x, y):  # souřadnice -1..1 -> px
		return (c + x * c * scale, c + y * c * scale)

	w = 0.20
	# pravá a levá noha „A“ (zešikmené, rychlé)
	d.polygon([P(-0.62, 0.62), P(-0.62 + w * 1.5, 0.62), P(0.08 + w * 0.7, -0.62), P(0.08 - w * 0.7, -0.62)], fill=(240, 244, 255))
	d.polygon([P(0.16, -0.62), P(0.16 + w * 1.4, -0.62), P(0.70, 0.62), P(0.70 - w * 1.5, 0.62)], fill=(240, 244, 255))
	# oranžový příčný „apex“ pruh
	d.polygon([P(-0.46, 0.22), P(0.62, 0.02), P(0.66, 0.20), P(-0.40, 0.42)], fill=ORANGE)
	# rychlostní čáry vlevo
	for i, (yy, l) in enumerate([(-0.30, 0.45), (-0.12, 0.62), (0.06, 0.38)]):
		d.polygon([P(-0.95 + 0.0, yy), P(-0.95 + l, yy), P(-0.95 + l + 0.04, yy + 0.05), P(-0.95 + 0.04, yy + 0.05)], fill=ORANGE + (255,))
	return im.resize((size, size), Image.LANCZOS)


def save(im, name):
	im.save(os.path.join(OUT, name))
	print("OK", name, im.size)


def main():
	# hlavní ikona 512 (zaoblená)
	base = bg(512).convert("RGBA")
	base.alpha_composite(mark(512))
	m = Image.new("L", (512 * S, 512 * S), 0)
	ImageDraw.Draw(m).rounded_rectangle([0, 0, 512 * S - 1, 512 * S - 1], radius=96 * S, fill=255)
	base.putalpha(m.resize((512, 512), Image.LANCZOS))
	save(base, "icon.png")
	# adaptivní ikona Androidu (432, bezpečná zóna ~66 %)
	save(bg(432), "icon_adaptive_bg.png")
	save(mark(432, 0.66), "icon_adaptive_fg.png")
	save(base.resize((192, 192), Image.LANCZOS), "icon_192.png")
	# úvodní obrazovka 1280x720
	W, H = 1280, 720
	sp = Image.new("RGB", (W, H), NAVY)
	px = sp.load()
	for y in range(H):
		for x in range(W):
			t = x / W
			px[x, y] = (int(8 + 22 * (1 - t)), int(8 + 10 * (1 - t)), int(20 + 36 * (1 - t)))
	sp = sp.convert("RGBA")
	sp.alpha_composite(mark(420), (W // 2 - 210, 70))
	d = ImageDraw.Draw(sp)
	try:
		f1 = ImageFont.truetype("C:/Windows/Fonts/impact.ttf", 96)
		f2 = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 30)
	except OSError:
		f1 = f2 = ImageFont.load_default()
	d.text((W // 2, 540), "APEX BLITZ", font=f1, fill=(240, 244, 255), anchor="mm")
	d.rectangle([W // 2 - 220, 600, W // 2 + 220, 606], fill=ORANGE)
	d.text((W // 2, 640), "ARKÁDOVÉ FORMULE", font=f2, fill=ORANGE, anchor="mm")
	save(sp.convert("RGB"), "splash.png")


main()
