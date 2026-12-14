"""Generuje ikony úspěchů: resources/achievements/<id>_<stupeň>.png (stupeň 0 = zamčeno, 1 bronz, 2 stříbro, 3 zlato).
Použití: python tools/gen_achievements.py   (pillow)
Nový úspěch = přidat id do GLYPHS (kreslicí funkce) a do katalogu v scripts/autoload/achievements.gd."""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

S = 512          # kreslí se ve velkém, výstup 128 px
OUT = 128
DIR = os.path.join(os.path.dirname(__file__), "..", "resources", "achievements")

TIERS = {
    0: ("#1a1f2e", "#3b4259", "#566079"),   # zamčeno: výplň, okraj, symbol
    1: ("#1d1410", "#cd7f32", "#f0b070"),
    2: ("#151a22", "#c9d2dc", "#f2f6fa"),
    3: ("#211a08", "#ffd24a", "#fff0a8"),
}


def hexagon(cx, cy, r, rot=math.pi / 6):
    return [(cx + r * math.cos(rot + i * math.pi / 3), cy + r * math.sin(rot + i * math.pi / 3)) for i in range(6)]


# ---- symboly (kreslí se do středu 512x512, rozsah ~ ±150 px, barva c, šířka w)

def g_km(d, c, w):
    d.polygon([(190, 360), (322, 360), (280, 150), (232, 150)], outline=c, width=w)
    for y0, y1 in ((330, 300), (270, 240), (210, 185)):
        d.line([(256, y0), (256, y1)], fill=c, width=w)


def g_records(d, c, w):
    d.ellipse([160, 190, 352, 382], outline=c, width=w)
    d.line([(256, 286), (256, 224)], fill=c, width=w)
    d.line([(256, 286), (300, 312)], fill=c, width=w)
    d.rectangle([236, 150, 276, 176], fill=c)
    d.line([(256, 176), (256, 190)], fill=c, width=w)


def g_boost(d, c, w):
    d.polygon([(290, 140), (200, 290), (255, 290), (225, 380), (320, 230), (262, 230)], fill=c)


def g_clean(d, c, w):
    d.polygon([(256, 140), (350, 175), (340, 290), (256, 375), (172, 290), (162, 175)], outline=c, width=w)
    d.line([(212, 265), (246, 300), (306, 220)], fill=c, width=w + 2)


def g_full(d, c, w):
    d.rounded_rectangle([160, 175, 352, 360], radius=18, outline=c, width=w)
    d.line([(160, 220), (352, 220)], fill=c, width=w)
    for i in range(7):
        x = 190 + (i % 4) * 44
        y = 255 + (i // 4) * 50
        d.ellipse([x - 12, y - 12, x + 12, y + 12], fill=c)
    d.line([(200, 150), (200, 190)], fill=c, width=w)
    d.line([(312, 150), (312, 190)], fill=c, width=w)


def g_streak(d, c, w):
    d.polygon([(256, 130), (330, 240), (342, 300), (310, 360), (256, 380), (202, 360), (170, 300), (186, 240), (222, 270)], fill=c)
    d.ellipse([226, 290, 286, 360], fill="#0c0f18")


def g_medals(d, c, w):
    d.polygon([(205, 140), (245, 140), (270, 230), (225, 230)], fill=c)
    d.polygon([(307, 140), (267, 140), (242, 230), (287, 230)], fill=c)
    d.ellipse([186, 225, 326, 365], outline=c, width=w)
    d.ellipse([220, 259, 292, 331], fill=c)


def g_podium(d, c, w):
    d.rectangle([160, 270, 224, 370], fill=c)
    d.rectangle([224, 210, 288, 370], fill=c)
    d.rectangle([288, 300, 352, 370], fill=c)
    d.polygon([(256, 150), (264, 175), (290, 175), (270, 190), (278, 215), (256, 200), (234, 215), (242, 190), (222, 175), (248, 175)], fill=c)


def g_king(d, c, w):
    d.polygon([(165, 350), (150, 195), (210, 260), (256, 170), (302, 260), (362, 195), (347, 350)], fill=c)
    d.rectangle([165, 360, 347, 385], fill=c)


def g_played(d, c, w):
    d.line([(190, 140), (190, 390)], fill=c, width=w + 4)
    for r in range(4):
        for q in range(4):
            if (r + q) % 2 == 0:
                x0 = 200 + q * 38
                y0 = 150 + r * 38
                d.rectangle([x0, y0, x0 + 38, y0 + 38], fill=c)


def g_won(d, c, w):
    d.polygon([(190, 150), (322, 150), (312, 250), (256, 300), (200, 250)], fill=c)
    d.arc([140, 160, 210, 240], 90, 270, fill=c, width=w)
    d.arc([302, 160, 372, 240], 270, 90, fill=c, width=w)
    d.rectangle([242, 295, 270, 340], fill=c)
    d.rectangle([200, 340, 312, 370], fill=c)


def g_unbeaten(d, c, w):
    d.polygon([(256, 140), (350, 175), (340, 290), (256, 375), (172, 290), (162, 175)], outline=c, width=w)
    pts = []
    for i in range(10):
        r = 62 if i % 2 == 0 else 26
        a = -math.pi / 2 + i * math.pi / 5
        pts.append((256 + r * math.cos(a), 258 + r * math.sin(a)))
    d.polygon(pts, fill=c)


def g_founded(d, c, w):
    d.ellipse([170, 170, 342, 342], outline=c, width=w)
    d.rectangle([240, 205, 272, 307], fill=c)
    d.rectangle([205, 240, 307, 272], fill=c)


def g_comeback(d, c, w):
    d.arc([170, 200, 342, 372], 180, 360, fill=c, width=w + 4)
    d.line([(170, 286), (170, 190)], fill=c, width=w + 4)
    d.polygon([(130, 200), (210, 200), (170, 140)], fill=c)
    d.line([(342, 286), (342, 360)], fill=c, width=w + 4)


def g_ghost(d, c, w):
    d.pieslice([170, 150, 342, 322], 180, 360, fill=c)
    d.rectangle([170, 236, 342, 360], fill=c)
    for i in range(3):
        d.polygon([(170 + i * 57.3, 360), (170 + (i + 1) * 57.3, 360), (170 + i * 57.3 + 28.6, 325)], fill="#0c0f18")
    d.ellipse([208, 220, 240, 262], fill="#0c0f18")
    d.ellipse([272, 220, 304, 262], fill="#0c0f18")


GLYPHS = {
    "km": g_km, "records": g_records, "boost": g_boost, "clean": g_clean, "full": g_full, "streak": g_streak,
    "medals": g_medals, "podium": g_podium, "king": g_king, "played": g_played, "won": g_won,
    "unbeaten": g_unbeaten, "founded": g_founded, "comeback": g_comeback, "ghost": g_ghost,
}


def make(id_, tier):
    fill, edge, glyph = TIERS[tier]
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    if tier > 0:  # záře za odznakem
        glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ImageDraw.Draw(glow).polygon(hexagon(256, 256, 236), fill=edge + "70")
        img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(18)))
    d = ImageDraw.Draw(img)
    d.polygon(hexagon(256, 256, 232), fill=edge)
    d.polygon(hexagon(256, 256, 212), fill=fill)
    d.polygon(hexagon(256, 256, 190), outline=edge + "55", width=3)
    sym = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    GLYPHS[id_](ImageDraw.Draw(sym), glyph, 16)
    img.alpha_composite(sym)
    d = ImageDraw.Draw(img)
    for i in range(tier):  # tečky stupně dole
        x = 256 + (i - (tier - 1) / 2) * 34
        d.ellipse([x - 11, 418 - 11, x + 11, 418 + 11], fill=glyph)
    return img.resize((OUT, OUT), Image.LANCZOS)


def main():
    os.makedirs(DIR, exist_ok=True)
    for id_ in GLYPHS:
        for tier in range(4):
            make(id_, tier).save(os.path.join(DIR, f"{id_}_{tier}.png"))
    print("hotovo:", len(GLYPHS) * 4, "ikon v", os.path.normpath(DIR))


if __name__ == "__main__":
    main()
