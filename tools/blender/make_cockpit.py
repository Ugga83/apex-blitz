# Vnitřek kokpitu a volant pro pohled z kokpitu. Spuštění (z kořene projektu):
#   blender --background --python tools/blender/make_cockpit.py
# Výstup: resources/models/cockpit.glb, uzly:
#   interior - vše, co jezdec vidí kromě volantu a kol: svatozář, boky kokpitu, zrcátka, nos a přední křídlo
#              (v souřadnicích formule, +X vpřed; karoserie se v kokpitu skrývá)
#   wheel    - volant s rukavicemi, střed v počátku, čelem k jezdci (-X), natáčí se kolem X
#   tyre     - přední kolo (rotuje), osa podél Z
#   hub      - brzdový buben a lamela nad předním kolem (jen se natáčí)
#   arm      - předloktí délky 1 m podél +X; hra ho natáhne od lokte k zápěstí
# Barvy dosazuje hra podle JMÉNA materiálu (car_model_3d.gd, COCKPIT_COLORS).
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from make_formula import COLORS, ROOT, Part, section

# Jen náhledové barvy (pro .glb), ve hře je určuje car_model_3d.gd.
for _name in ("tyre", "band", "rim", "mirror", "panel", "panel_light", "rubber", "glove", "suit", "screen", "white",
              "led_g", "led_y", "led_r", "btn_red", "btn_blue", "btn_yellow", "btn_green"):
    COLORS[_name] = (0.2, 0.2, 0.22, 0.1, 0.6)


def ring(x, cy, cz, hw, hh, n=4.0, seg=16):
    """Superelipsový řez v rovině Y-Z."""
    out = []
    for j in range(seg):
        a = math.tau * j / seg
        c, s = math.cos(a), math.sin(a)
        out.append((x, cy + hh * math.copysign(abs(s) ** (2.0 / n), s),
                    cz + hw * math.copysign(abs(c) ** (2.0 / n), c)))
    return out


def slab(p, rows, m, n=4.0):
    """Zaoblené těleso z řezů (x, střed y, střed z, pol. šířka, pol. výška)."""
    p.solid([ring(x, cy, cz, hw, hh, n) for x, cy, cz, hw, hh in rows], m)


def knob(p, x, y, z, r, m, depth=0.016, sides=10):
    """Tlačítko / otočný ovladač čelem k jezdci (-X)."""
    p.tube([(x, y, z), (x - depth, y, z)], r, m, sides, r * 0.82)


def dial(p, y, z, m):
    """Rýhovaný otočný volič s bílou ryskou."""
    knob(p, -0.016, y, z, 0.019, "metal", 0.012, 8)
    knob(p, -0.028, y, z, 0.014, m, 0.01, 12)
    p.box(-0.0395, y + 0.007, z, 0.002, 0.013, 0.004, "white")


def build_wheel():
    p = Part()
    # Střední deska: hranatá, s prohlubní pro displej.
    slab(p, [(0.018, 0.0, 0.0, 0.118, 0.07), (0.008, 0.0, 0.0, 0.136, 0.084),
             (-0.012, 0.0, 0.0, 0.136, 0.084), (-0.018, 0.0, 0.0, 0.126, 0.076)], "panel", 5.0)
    # Horní a spodní ramena k rukojetím.
    for sd in (-1.0, 1.0):
        p.tube([(0.0, 0.066, 0.06 * sd), (0.0, 0.085, 0.12 * sd), (0.0, 0.07, 0.158 * sd)], 0.015, "panel", 8)
        p.tube([(0.0, -0.068, 0.06 * sd), (0.0, -0.083, 0.12 * sd), (0.0, -0.07, 0.156 * sd)], 0.015, "panel", 8)
        # Rukojeť (protiskluzová guma) s barevnými koncovkami.
        p.tube([(0.0, 0.072, 0.155 * sd), (0.0, 0.04, 0.165 * sd), (0.0, -0.04, 0.165 * sd),
                (0.0, -0.072, 0.153 * sd)], 0.023, "rubber", 10)
        for y in (0.072, -0.072):
            p.tube([(0.0, y - 0.008, 0.154 * sd), (0.0, y + 0.008, 0.154 * sd)], 0.022, "accent", 10)
        # Pádla řazení za volantem.
        slab(p, [(0.038, 0.012, 0.095 * sd, 0.038, 0.03), (0.05, 0.012, 0.095 * sd, 0.038, 0.03)], "metal", 3.0)
        p.tube([(0.015, 0.012, 0.07 * sd), (0.042, 0.012, 0.085 * sd)], 0.008, "metal", 6)

    # Displej v rámečku (text na něj dává hra).
    slab(p, [(-0.016, 0.012, 0.0, 0.074, 0.046), (-0.024, 0.012, 0.0, 0.072, 0.044)], "rubber", 8.0)
    p.box(-0.025, 0.012, 0.0, 0.002, 0.078, 0.134, "screen")
    # Kontrolky otáček nad displejem.
    for i in range(11):
        m = "led_g" if i < 4 else ("led_y" if i < 8 else "led_r")
        p.box(-0.0195, 0.068, (i - 5) * 0.0125, 0.004, 0.009, 0.009, m)
    # Tlačítka po stranách displeje.
    for sd, colors in ((-1.0, ("btn_red", "btn_blue", "white")), (1.0, ("btn_green", "btn_yellow", "white"))):
        for (y, z), m in zip(((0.047, 0.1), (0.015, 0.108), (-0.017, 0.101)), colors):
            knob(p, -0.015, y, z * sd, 0.0125, "rubber", 0.008)
            knob(p, -0.022, y, z * sd, 0.0095, m, 0.009)
    # Spodní řada: tři voliče.
    dial(p, -0.055, -0.058, "btn_red")
    dial(p, -0.055, 0.0, "btn_blue")
    dial(p, -0.055, 0.058, "btn_yellow")

    # Rukavice: hřbet ruky vně rukojeti, prsty ji obtáčejí zepředu, palec leží na čele volantu.
    for sd in (-1.0, 1.0):
        slab(p, [(-0.042, -0.006, 0.183 * sd, 0.018, 0.03), (-0.026, -0.002, 0.191 * sd, 0.027, 0.048),
                 (0.004, 0.0, 0.193 * sd, 0.024, 0.048), (0.02, 0.0, 0.186 * sd, 0.016, 0.042)], "glove", 2.6)
        for k in range(4):
            y = 0.033 - k * 0.022
            p.tube([(0.006, y, 0.197 * sd), (0.03, y, 0.179 * sd), (0.03, y, 0.153 * sd), (0.014, y, 0.139 * sd)],
                   0.0105, "glove", 7, 0.009)
            p.tube([(0.012, y, 0.209 * sd), (-0.012, y, 0.211 * sd)], 0.006, "accent", 5)  # výztuhy kloubů
        p.tube([(-0.03, 0.012, 0.181 * sd), (-0.038, 0.036, 0.158 * sd), (-0.028, 0.05, 0.135 * sd),
                (-0.018, 0.056, 0.119 * sd)], 0.0135, "glove", 8, 0.01)
        # Manžeta směrem k předloktí.
        p.tube([(-0.035, -0.022, 0.189 * sd), (-0.06, -0.05, 0.203 * sd)], 0.031, "glove", 10, 0.034)
        p.tube([(-0.052, -0.04, 0.199 * sd), (-0.06, -0.049, 0.203 * sd)], 0.0355, "accent", 10)
    return p.finish("wheel")


def build_arm():
    p = Part()
    p.tube([(0.0, 0.0, 0.0), (0.35, 0.0, 0.0), (0.82, 0.0, 0.0), (1.0, 0.0, 0.0)], 0.058, "suit", 10, 0.032)
    p.tube([(0.9, 0.0, 0.0), (0.97, 0.0, 0.0)], 0.039, "accent", 10)
    return p.finish("arm")


def chassis(p):
    """Boky kokpitu do tvaru U s polstrovaným lemem, kapota, nos, přední křídlo a zavěšení."""
    rows = [(-0.1, 0.40, 0.77, 0.74, 0.56), (0.5, 0.39, 0.76, 0.70, 0.54), (0.85, 0.31, 0.735, 0.52, 0.52),
            (1.12, 0.21, 0.72, 0.32, 0.54)]  # x, vnitřní z, výška lemu, vnější z, výška okraje
    for sd in (-1.0, 1.0):
        # Vnitřní stěna: dole karbon, nad ním šikmá lakovaná plocha až k lemu.
        p.solid([[(x, 0.45, (zi - 0.1) * sd), (x, yt - 0.16, (zi - 0.09) * sd), (x, yt, zi * sd), (x, yt - 0.012, (zi + 0.11) * sd), (x, yo, zo * sd),
                  (x, 0.3, zo * sd)] for x, zi, yt, zo, yo in rows],
                lambda i, j: "carbon" if j == 0 else ("panel" if j == 5 else "paint"))
        p.tube([(x, yt + 0.004, (zi + 0.012) * sd) for x, zi, yt, zo, yo in rows], 0.022, "rubber", 8)
        p.tube([(x, yt - 0.004, (zi + 0.07) * sd) for x, zi, yt, zo, yo in rows], 0.012, "second", 6)
        p.tube([(x, yo, zo * sd) for x, zi, yt, zo, yo in rows], 0.012, "accent", 6)
        p.tube([(x, yt - 0.16, (zi - 0.088) * sd) for x, zi, yt, zo, yo in rows], 0.008, "accent", 5)

        # Zrcátko na nožce, sklem k jezdci.
        p.tube([(0.93, 0.74, 0.34 * sd), (1.02, 0.87, 0.49 * sd)], 0.014, "carbon", 6)
        slab(p, [(1.0, 0.885, 0.57 * sd, 0.085, 0.043), (1.06, 0.885, 0.57 * sd, 0.09, 0.048),
                 (1.12, 0.885, 0.57 * sd, 0.05, 0.025)], "paint", 3.0)
        slab(p, [(0.992, 0.885, 0.57 * sd, 0.074, 0.033), (1.001, 0.885, 0.57 * sd, 0.074, 0.033)], "mirror", 4.0)

        # Zavěšení předních kol.
        for x0, y0, x1, y1 in ((1.75, 0.3, 1.45, 0.25), (1.2, 0.3, 1.38, 0.25), (1.6, 0.55, 1.4, 0.46),
                               (1.2, 0.6, 1.38, 0.46)):
            p.tube([(x0, y0, 0.14 * sd), (x1, y1, 0.78 * sd)], 0.016, "carbon", 5)

        # Koncové desky předního křídla.
        p.plate([(2.95, 0.07), (2.4, 0.07), (2.4, 0.32), (2.65, 0.33), (2.92, 0.16)],
                0.95 * sd - 0.018, 0.95 * sd + 0.018, "accent")

    # Podlaha a zadní stěna, ať není vidět skrz na trať.
    slab(p, [(-0.1, 0.45, 0.0, 0.42, 0.02), (1.1, 0.45, 0.0, 0.22, 0.02)], "rubber", 8.0)
    # Kapota s deskou za volantem a plynulý nos.
    hull = [(1.06, 0.62, 0.215, 0.11), (1.18, 0.615, 0.21, 0.115), (1.6, 0.50, 0.17, 0.11),
            (2.15, 0.38, 0.12, 0.085), (2.65, 0.265, 0.075, 0.05), (2.82, 0.23, 0.03, 0.022)]
    p.solid([section(x, cy, hw, hh) for x, cy, hw, hh in hull],
            lambda i, j: "second" if j in (5, 6) else ("accent" if j in (4, 7) else "paint"), cap_mat="panel")
    p.tube([(1.055, 0.705, -0.19), (1.04, 0.735, -0.08), (1.04, 0.735, 0.08), (1.055, 0.705, 0.19)], 0.016,
           "carbon", 8)
    # Sloupek řízení.
    p.tube([(1.07, 0.6, 0.0), (0.8, 0.69, 0.0)], 0.03, "metal", 10)
    # Přední křídlo.
    p.wing(2.98, 0.09, 2.6, 0.12, 0.04, -0.95, 0.95, "carbon", 8, 0.0, 0.12)
    p.wing(2.74, 0.15, 2.48, 0.24, 0.035, -0.95, 0.95, "paint", 8, 0.0, 0.12)


TYRE_R, TYRE_H, SEGS = 0.34, 0.17, 48


def lathe(p, profile, m, a0=0.0, a1=math.tau, steps=SEGS):
    """Uzavřený profil [(poloměr, z)] otočený kolem osy Z (celý kruh, nebo výseč a0..a1)."""
    full = a1 - a0 >= math.tau - 1e-6
    rings = []
    for k in range(steps + (0 if full else 1)):
        a = a0 + (a1 - a0) * k / steps
        rings.append([(r * math.cos(a), r * math.sin(a), z) for r, z in profile])
    if full:
        rings.append(rings[0])
    p.solid(rings, m, caps=not full)


def build_tyre():
    """Přední kolo s nízkým bokem (18"): zaoblený běhoun, barevný pruh a nápisy na obou bocích, kryt disku."""
    p = Part()
    r, h = TYRE_R, TYRE_H
    lathe(p, [(r * 0.70, -h * 0.90), (r * 0.80, -h * 0.99), (r * 0.90, -h), (r * 0.955, -h * 0.95),
              (r * 0.988, -h * 0.84), (r, -h * 0.66), (r, h * 0.66), (r * 0.988, h * 0.84), (r * 0.955, h * 0.95),
              (r * 0.90, h), (r * 0.80, h * 0.99), (r * 0.70, h * 0.90), (r * 0.68, h * 0.6),
              (r * 0.68, -h * 0.6)], "tyre")
    for sd in (-1.0, 1.0):  # z obou stran: z kokpitu je vidět vnitřní bok
        z0, z1 = h * 0.985 * sd, (h + 0.004) * sd
        lathe(p, [(r * 0.855, z0), (r * 0.855, z1), (r * 0.828, z1), (r * 0.828, z0)], "band")
        for k in range(2):  # „nápisy“ na boku – je na nich vidět otáčení
            for j in range(7):
                a = k * math.pi + j * 0.13
                lathe(p, [(r * 0.915, z0), (r * 0.915, z1), (r * 0.875, z1), (r * 0.875, z0)], "white",
                      a, a + 0.08, 3)
        # Kryt disku, lem a středová matice.
        lathe(p, [(r * 0.03, h * 0.93 * sd), (r * 0.66, h * 0.86 * sd), (r * 0.69, h * 0.93 * sd),
                  (r * 0.66, h * 0.97 * sd), (r * 0.03, h * 1.0 * sd)], "rim")
        lathe(p, [(r * 0.60, h * 0.93 * sd), (r * 0.60, h * 1.01 * sd), (r * 0.64, h * 1.01 * sd),
                  (r * 0.64, h * 0.93 * sd)], "metal")
        p.tube([(0, 0, h * 0.9 * sd), (0, 0, h * 1.12 * sd)], r * 0.1, "accent", 8, r * 0.07)
    return p.finish("tyre")


def build_hub():
    """Nerotující část předního kola: brzdový buben a lamela nad vnitřní hranou (natáčí se s kolem)."""
    p = Part()
    r, h = TYRE_R, TYRE_H
    for sd in (-1.0, 1.0):
        p.tube([(0, 0, h * 0.5 * sd), (0, 0, h * 0.84 * sd)], r * 0.56, "carbon", 24, r * 0.5)
    # Oblouková lamela nad vnitřní půlkou pneumatiky (vnitřek kola je na -Z).
    lathe(p, [(r + 0.035, -h * 1.02), (r + 0.049, -h * 1.02), (r + 0.049, -h * 0.25), (r + 0.035, -h * 0.25)],
          "carbon", math.radians(55), math.radians(150), 16)
    lathe(p, [(r + 0.049, -h * 0.5), (r + 0.053, -h * 0.5), (r + 0.053, -h * 0.35), (r + 0.049, -h * 0.35)],
          "accent", math.radians(55), math.radians(150), 16)
    p.tube([(0.0, 0.0, -h * 0.9), (-0.08, r + 0.04, -h * 0.9)], 0.012, "carbon", 6)
    return p.finish("hub")


def build_interior():
    p = Part()
    chassis(p)
    return p.finish("interior")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for ob in (build_interior(), build_wheel(), build_arm(), build_tyre(), build_hub()):
        print("TRIS", ob.name, sum(len(f.vertices) - 2 for f in ob.data.polygons))
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "resources", "models", "cockpit.glb"),
                              export_format="GLB", export_yup=True, export_animations=False)


if __name__ == "__main__":
    main()
