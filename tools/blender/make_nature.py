# Objekty všech prostředí Apex Blitz. Spuštění (z kořene projektu):
#   blender --background --python tools/blender/make_nature.py -- [--render]
# Výstup: resources/models/nature.glb a s --render náhled shots/blender_nature.png.
# Stromy, krystaly, korály apod. mají výšku 1 m (hra je zvětší), ostatní skutečnou velikost.
# Osy jako v Godotu (+Y nahoru). Barvy dosazuje hra podle jména materiálu.
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh
import bpy
from make_formula import ARGS, COLORS, ROOT, V, Part

COLORS.update({
    "trunk": (0.06, 0.03, 0.015, 0.0, 0.9),
    "leaf_dark": (0.012, 0.09, 0.04, 0.0, 0.8),
    "leaf": (0.03, 0.18, 0.05, 0.0, 0.8),
    "leaf_light": (0.15, 0.4, 0.07, 0.0, 0.8),
    "snow": (0.8, 0.86, 0.95, 0.0, 0.7),
    "ice": (0.3, 0.55, 0.8, 0.2, 0.2),
    "stone": (0.18, 0.18, 0.2, 0.0, 0.9),
    "stone_light": (0.35, 0.35, 0.38, 0.0, 0.9),
    "red": (0.6, 0.02, 0.01, 0.0, 0.5),
    "dark": (0.015, 0.012, 0.015, 0.0, 0.7),
    "metal_light": (0.4, 0.43, 0.5, 0.6, 0.4),
    "glow_a": (0.1, 0.8, 1.0, 0.0, 0.5),
    "glow_b": (1.0, 0.1, 0.8, 0.0, 0.5),
    "rock_dark": (0.16, 0.03, 0.012, 0.0, 0.9),
    "rock_mid": (0.42, 0.09, 0.02, 0.0, 0.9),
    "rock_light": (0.75, 0.28, 0.05, 0.0, 0.9),
})


def ico(p, cx, cy, cz, rx, ry, rz, m, rnd, subdiv=1, jit=0.15, pick=None):
    """Nepravidelná ikosféra; pick(t) vybere materiál podle relativní výšky stěny (-1..1)."""
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
    verts = {}
    for v in tmp.verts:
        k = 1.0 + rnd.uniform(-jit, jit)
        verts[v.index] = p.bm.verts.new(V(cx + v.co.x * k * rx, cy + v.co.z * k * ry, cz + v.co.y * k * rz))
    faces = []
    for f in tmp.faces:
        face = p.bm.faces.new([verts[v.index] for v in f.verts])
        t = sum(v.co.z for v in f.verts) / len(f.verts)
        face.material_index = p.slot(pick(t) if pick else m)
        faces.append(face)
    tmp.free()
    bmesh.ops.recalc_face_normals(p.bm, faces=faces)


def ring(y, r, n, rot=0.0, cx=0.0, cz=0.0, star=1.0, droop=0.0):
    out = []
    for i in range(n):
        a = rot + math.tau * i / n
        k = 1.0 if i % 2 == 0 else star
        out.append((cx + math.cos(a) * r * k, y - (droop if i % 2 == 0 else 0.0), cz + math.sin(a) * r * k))
    return out


def pine(index):
    """Jehličnan: kmen a zubaté sukně, na horní straně špiček sníh."""
    rnd = random.Random(100 + index)
    p = Part()
    p.tube([(0, 0, 0), (0, 0.3, 0)], 0.045, "trunk", 5, 0.03)
    tiers = 5 if index == 0 else 4
    for i in range(tiers):
        f = i / (tiers - 1)
        y = 0.14 + 0.6 * f
        r = (0.3 - 0.2 * f) * rnd.uniform(0.92, 1.08) * (1.0 if index == 0 else 1.12)
        h = 0.29 - 0.07 * f
        n = 8
        rot = rnd.uniform(0, 1)
        low = ring(y, r, n, rot, star=0.62, droop=0.035)
        mid = ring(y + h * 0.42, r * 0.5, n, rot, star=0.82)
        tip = ring(y + h, 0.004, n, rot)
        p.solid([low, mid, tip], lambda a, j: "leaf_dark" if a == 0 else "snow", caps=False)
        if i == 0:
            p.solid([ring(y + 0.05, 0.02, n, rot), low], "leaf_dark", caps=False)
    return p.finish("pine_%d" % index, 28.0)


def crystal():
    """Shluk ledových krystalů, nejvyšší má 1 m."""
    rnd = random.Random(7)
    p = Part()
    spikes = [(0.0, 0.0, 1.0, 0.13, 0.0, 0.0), (0.2, 0.05, 0.62, 0.09, 0.22, 0.05), (-0.18, 0.1, 0.72, 0.1, -0.2, 0.08),
              (0.04, -0.2, 0.5, 0.08, 0.05, -0.22), (-0.1, -0.1, 0.36, 0.06, -0.15, -0.1), (0.14, -0.14, 0.42, 0.07, 0.2, -0.15)]
    for x, z, h, r, lx, lz in spikes:
        rot = rnd.uniform(0, 1)
        p.solid([ring(0.0, r * 0.8, 6, rot, x, z), ring(h * 0.72, r, 6, rot, x + lx * h * 0.7, z + lz * h * 0.7),
                 ring(h, 0.004, 6, rot, x + lx * h, z + lz * h)], lambda a, j: "snow" if a == 1 and j % 2 == 0 else "ice")
    p.solid([ring(0.0, 0.36, 8), ring(0.05, 0.26, 8)], "glow_a")
    return p.finish("crystal", 1.0)


def marker():
    """Zimní sněhová tyč 2,6 m s pruhy a oranžovým světlem."""
    p = Part()
    for i in range(5):
        p.tube([(0, i * 0.46, 0), (0, (i + 1) * 0.46, 0)], 0.075, "red" if i % 2 else "snow", 6)
    p.box(0, 2.42, 0, 0.22, 0.26, 0.22, "lamp")
    p.box(0, 2.62, 0, 0.32, 0.08, 0.32, "dark")
    ico(p, 0, 0.02, 0, 0.5, 0.2, 0.5, "snow", random.Random(2))
    return p.finish("marker", 35.0)


def charred(index):
    """Zuhelnatělý strom výšky 1 m: pokroucený kmen a holé větve."""
    rnd = random.Random(300 + index)
    p = Part()
    pts = [(0, 0, 0)]
    for i in range(1, 5):
        pts.append((rnd.uniform(-0.05, 0.05), i * 0.23, rnd.uniform(-0.05, 0.05)))
    pts.append((pts[-1][0] + 0.03, 1.0, pts[-1][2]))
    p.tube(pts, 0.06, "dark", 6, 0.006)
    for k in range(5):
        base = pts[1 + k % 3]
        a = k * 2.4 + rnd.uniform(-0.3, 0.3)
        ln = rnd.uniform(0.16, 0.3)
        mid = (base[0] + math.cos(a) * ln * 0.6, base[1] + ln * 0.35, base[2] + math.sin(a) * ln * 0.6)
        end = (base[0] + math.cos(a) * ln, base[1] + ln * 0.95, base[2] + math.sin(a) * ln)
        p.tube([base, mid, end], 0.022, "dark", 4, 0.003)
    return p.finish("charred_%d" % index, 40.0)


def sakura(index):
    """Rozkvetlá sakura výšky 1 m."""
    rnd = random.Random(500 + index)
    p = Part()
    fork = (rnd.uniform(-0.05, 0.05), 0.36, rnd.uniform(-0.05, 0.05))
    p.tube([(0, 0, 0), (fork[0] * 0.3, 0.18, fork[2] * 0.3), fork], 0.06, "trunk", 6, 0.04)
    crowns = [(0.0, 0.82, 0.0, 0.24)]
    for k in range(5):
        a = k * math.tau / 5 + rnd.uniform(-0.3, 0.3)
        d = rnd.uniform(0.24, 0.36)
        crowns.append((math.cos(a) * d, rnd.uniform(0.58, 0.74), math.sin(a) * d, rnd.uniform(0.16, 0.22)))
    for x, y, z, r in crowns:
        p.tube([fork, (x * 0.55, (fork[1] + y) * 0.5 + 0.04, z * 0.55), (x, y - 0.04, z)], 0.026, "trunk", 4, 0.008)
        ico(p, x, y, z, r, r * 0.68, r, "leaf", rnd, 1, 0.22, lambda t: "leaf_light" if t > 0.2 else "leaf")
    for k in range(3):  # drobné chomáče na okrajích koruny
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(0.3, 0.46)
        ico(p, math.cos(a) * d, rnd.uniform(0.55, 0.85), math.sin(a) * d, 0.07, 0.05, 0.07, "leaf_light", rnd)
    return p.finish("sakura_%d" % index, 20.0)


def lantern():
    """Kamenná lucerna 3 m."""
    p = Part()

    def block(y0, y1, r0, r1, m, n=6):
        p.solid([ring(y0, r0, n), ring(y1, r1, n)], m)

    block(0.0, 0.25, 0.62, 0.55, "stone")
    block(0.25, 0.45, 0.42, 0.3, "stone_light")
    block(0.45, 1.5, 0.19, 0.17, "stone")
    block(1.5, 1.75, 0.22, 0.52, "stone_light")
    block(1.75, 2.2, 0.27, 0.27, "lamp")
    for i in range(6):
        a = math.tau * i / 6
        p.tube([(math.cos(a) * 0.33, 1.75, math.sin(a) * 0.33), (math.cos(a) * 0.33, 2.2, math.sin(a) * 0.33)],
               0.06, "stone", 4)
    block(2.2, 2.32, 0.5, 0.78, "stone_light")
    block(2.32, 2.7, 0.78, 0.16, "stone")
    ico(p, 0, 2.85, 0, 0.15, 0.2, 0.15, "stone_light", random.Random(1), 1, 0.0)
    return p.finish("lantern", 35.0)


def torii():
    """Brána torii: rozpětí sloupů 20 m, výška 18 m (hra ji roztáhne na šířku trati)."""
    p = Part()
    for x in (-10.0, 10.0):
        p.solid([ring(0.0, 1.0, 10, cx=x), ring(1.3, 0.95, 10, cx=x)], "dark")
        p.tube([(x, 1.3, 0), (x * 0.985, 17.0, 0)], 0.68, "red", 10, 0.56)
    p.box(0, 13.1, 0, 23.0, 0.85, 0.6, "red")
    for x in (-10.0, 10.0):
        p.box(x * 1.085, 13.1, 0, 0.35, 1.25, 0.85, "dark")
    p.box(0, 14.9, 0, 0.9, 2.8, 0.55, "red")
    p.box(0, 14.9, 0.36, 1.9, 2.0, 0.18, "dark")
    p.box(0, 16.45, 0, 21.6, 0.7, 0.9, "red")
    # Zahnutý horní trám (kasagi) se zvednutými konci.
    xs = [-13.4, -10.5, -7.0, -3.5, 0.0, 3.5, 7.0, 10.5, 13.4]
    for y0, th, d, m in ((16.8, 0.75, 1.1, "red"), (17.55, 0.6, 1.45, "dark")):
        rings = []
        for x in xs:
            lift = (abs(x) / 13.4) ** 3 * 1.4
            rings.append([(x, y0 + lift, -d / 2), (x, y0 + lift, d / 2), (x, y0 + lift + th, d / 2),
                          (x, y0 + lift + th, -d / 2)])
        p.solid(rings, m)
    return p.finish("torii", 30.0)


def jungle_tree(index):
    """Deštný strom výšky 1 m: opěrné kořeny, vysoký kmen, patra plochých korun a liány."""
    rnd = random.Random(700 + index)
    p = Part()
    top = (rnd.uniform(-0.04, 0.04), 0.7, rnd.uniform(-0.04, 0.04))
    p.tube([(0, 0, 0), (top[0] * 0.4, 0.35, top[2] * 0.4), top], 0.05, "trunk", 6, 0.026)
    for k in range(4):
        a = k * math.tau / 4 + 0.4
        p.tube([(math.cos(a) * 0.14, 0.0, math.sin(a) * 0.14), (math.cos(a) * 0.035, 0.14, math.sin(a) * 0.035)],
               0.024, "trunk", 4, 0.008)
    crowns = [(top[0], 0.84, top[2], 0.3)]
    for k in range(4 if index == 0 else 3):
        a = k * math.tau / (4 if index == 0 else 3) + rnd.uniform(-0.4, 0.4)
        d = rnd.uniform(0.2, 0.32)
        crowns.append((math.cos(a) * d, rnd.uniform(0.62, 0.78), math.sin(a) * d, rnd.uniform(0.17, 0.23)))
    for i, (x, y, z, r) in enumerate(crowns):
        if i:
            p.tube([(top[0] * 0.8, 0.56, top[2] * 0.8), (x, y - 0.04, z)], 0.018, "trunk", 4, 0.008)
        ico(p, x, y, z, r, r * 0.5, r, "leaf", rnd, 1, 0.25,
            lambda t: "leaf_light" if t > 0.45 else ("leaf" if t > -0.2 else "leaf_dark"))
        if i:  # liána visící z koruny
            p.tube([(x * 1.2, y - 0.02, z * 1.2), (x * 1.22, y - rnd.uniform(0.2, 0.38), z * 1.22)], 0.006,
                   "leaf_dark", 3)
    return p.finish("jungle_%d" % index, 20.0)


def bush():
    """Keř s listy kapradiny, ~1 m vysoký, 2 m široký."""
    rnd = random.Random(9)
    p = Part()
    ico(p, 0, 0.3, 0, 0.55, 0.4, 0.55, "leaf_dark", rnd, 1, 0.25)
    for k in range(10):
        a = k * math.tau / 10 + rnd.uniform(-0.2, 0.2)
        ln = rnd.uniform(0.75, 1.1)
        h = rnd.uniform(0.65, 1.05)
        rings = []
        for u, w, y in ((0.1, 0.08, 0.35), (0.5, 0.22, h), (0.85, 0.14, h * 0.85), (1.1, 0.01, h * 0.45)):
            c, s = math.cos(a), math.sin(a)
            x, z = c * ln * u, s * ln * u
            rings.append([(x - s * w, y, z + c * w), (x, y + 0.07, z), (x + s * w, y, z - c * w), (x, y - 0.02, z)])
        p.solid(rings, "leaf" if k % 2 else "leaf_light")
    return p.finish("bush", 40.0)


def coral_branch(index):
    """Větvený korál výšky 1 m se svítícími špičkami."""
    rnd = random.Random(900 + index)
    p = Part()
    p.tube([(0, 0, 0), (rnd.uniform(-0.03, 0.03), 0.3, rnd.uniform(-0.03, 0.03))], 0.09, "leaf_dark", 6, 0.065)
    arms = 3 + index
    for k in range(arms):
        a = k * math.tau / arms + rnd.uniform(-0.3, 0.3)
        d = rnd.uniform(0.18, 0.32)
        h = rnd.uniform(0.66, 1.0)
        c, s = math.cos(a), math.sin(a)
        mid = (c * d * 0.8, 0.3 + (h - 0.3) * 0.5, s * d * 0.8)
        end = (c * d, h, s * d)
        p.tube([(0, 0.24, 0), mid, end], 0.052, "leaf", 4, 0.024)
        p.solid([ring(end[1] - 0.02, 0.04, 4, 0, end[0], end[2]), ring(end[1] + 0.06, 0.004, 4, 0, end[0], end[2])],
                "glow_tip" if k % 2 == 0 else "leaf_light")
        side = (c * d * 1.45 - s * 0.08, mid[1] + 0.2, s * d * 1.45 + c * 0.08)
        p.tube([mid, side], 0.03, "leaf_light", 3, 0.016)
    return p.finish("coral_%d" % index, 40.0)


def coral_table():
    """Stolový korál šířky 1 m."""
    rnd = random.Random(11)
    p = Part()
    p.tube([(0, 0, 0), (0.02, 0.3, 0)], 0.11, "leaf_dark", 7, 0.08)
    for y, r, cx, m in ((0.3, 0.5, 0.0, "leaf"), (0.42, 0.3, 0.14, "leaf_light")):
        n = 12
        rot = rnd.uniform(0, 1)
        p.solid([ring(y, 0.08, n, rot, cx), ring(y + 0.035, r, n, rot, cx, star=0.84),
                 ring(y + 0.085, r * 0.9, n, rot, cx, star=0.86), ring(y + 0.075, 0.05, n, rot, cx)],
                lambda a, j: "leaf_dark" if a == 0 else m)
    return p.finish("coral_table", 35.0)


def coral_fan():
    """Vějířový korál (gorgonie) výšky 1 m: síť paprsků a oblouků."""
    p = Part()
    p.tube([(0, 0, 0), (0, 0.18, 0)], 0.05, "leaf_dark", 6, 0.035)
    spokes = 9
    tips = []
    for k in range(spokes):
        a = math.radians(18 + 144 * k / (spokes - 1))
        r = 0.82 - 0.12 * abs(k - 4) / 4
        pts = [(0, 0.16, 0), (math.cos(a) * r * 0.5, 0.16 + math.sin(a) * r * 0.55, 0.015),
               (math.cos(a) * r * 0.78, 0.16 + math.sin(a) * r, 0)]
        p.tube(pts, 0.022, "leaf", 4, 0.009)
        tips.append(a)
    for r in (0.3, 0.5, 0.68):
        arc = [(math.cos(a) * r * 0.66, 0.16 + math.sin(a) * r, 0.008) for a in tips]
        p.tube(arc, 0.012, "leaf_light", 3)
    return p.finish("coral_fan", 40.0)


def kelp(index):
    """Chaluha výšky 1 m: zvlněný stonek a listy."""
    rnd = random.Random(40 + index)
    p = Part()
    stem = []
    for i in range(7):
        f = i / 6
        stem.append((math.sin(f * 5.0 + index) * 0.045 * f + f * f * 0.1, f, math.cos(f * 4.0) * 0.03 * f))
    p.tube(stem, 0.012, "leaf_dark", 4, 0.004)
    for i in range(1, 7):
        x, y, z = stem[i - 1]
        a = i * 2.3 + rnd.uniform(-0.4, 0.4)
        c, s = math.cos(a), math.sin(a)
        rings = []
        for u, w, dy in ((0.0, 0.006, 0.0), (0.07, 0.035, 0.07), (0.12, 0.028, 0.15), (0.14, 0.002, 0.22)):
            px, pz = x + c * u, z + s * u
            rings.append([(px - s * w, y + dy, pz + c * w), (px + s * w, y + dy, pz - c * w),
                          (px, y + dy + 0.006, pz)])
        p.solid(rings, "leaf" if i % 2 else "leaf_light")
    return p.finish("kelp_%d" % index, 50.0)


def jellyfish():
    """Medúza o poloměru 1 m (počátek ve středu zvonu)."""
    p = Part()
    n = 16
    p.solid([ring(-0.05, 0.98, n, star=0.9), ring(0.25, 1.0, n), ring(0.58, 0.68, n), ring(0.72, 0.2, n)],
            lambda a, j: "glow_a" if j % 4 < 2 else "glow_tip", caps=True, cap_mat="glow_tip")
    for k in range(8):
        a = math.tau * k / 8
        pts = []
        for i in range(6):
            f = i / 5
            r = 0.55 + math.sin(f * 7.0 + k) * 0.14
            pts.append((math.cos(a) * r, -f * (2.0 + (k % 3) * 0.45), math.sin(a) * r))
        p.tube(pts, 0.055, "glow_a", 3, 0.012)
    return p.finish("jellyfish", 40.0)


def billboard():
    """Reklamní plocha 6,4 × 3,6 m na dvou nohách, čelo přes osu X (plocha kolmá k X)."""
    p = Part()
    for z in (-1.7, 1.7):
        p.tube([(0, 0, z), (0, 8.0, z)], 0.22, "dark", 6, 0.16)
        p.tube([(0, 2.0, z), (0, 5.0, -z)], 0.07, "metal_light", 4)
    p.box(0, 9.8, 0, 0.3, 3.9, 6.8, "dark")
    for sx in (-0.19, 0.19):
        p.box(sx, 9.8, 0, 0.06, 3.3, 6.2, "screen")
        for i, (y, z, h, w) in enumerate(((10.5, -0.8, 0.45, 3.6), (9.75, 0.4, 0.25, 4.6), (9.15, -0.3, 0.25, 3.4))):
            p.box(sx * 1.2, y, z * (1 if sx < 0 else -1), 0.05, h, w, "screen_mark")
    p.box(0, 7.75, 0, 1.2, 0.12, 6.8, "metal_light")
    for z in (-2.4, 0.0, 2.4):
        for sx in (-1, 1):
            p.tube([(0, 11.75, z), (sx * 0.9, 12.15, z)], 0.05, "metal_light", 4)
            p.box(sx * 0.95, 12.1, z, 0.3, 0.14, 0.5, "lamp")
    return p.finish("billboard", 30.0)


def neon_post():
    """Neonový sloupek výšky 1 m s prstenci."""
    p = Part()
    p.solid([ring(0.0, 0.16, 6), ring(0.06, 0.09, 6)], "dark")
    p.tube([(0, 0.05, 0), (0, 0.92, 0)], 0.055, "glow_a", 6)
    for y in (0.22, 0.5, 0.78):
        p.solid([ring(y, 0.11, 8), ring(y + 0.035, 0.11, 8)], "dark")
    ico(p, 0, 0.95, 0, 0.085, 0.06, 0.085, "glow_a", random.Random(1), 1, 0.0)
    return p.finish("neon_post", 35.0)


def grid_cube():
    """Drátěná neonová krychle o hraně 1 m s jádrem (počátek na zemi)."""
    p = Part()
    c = 0.47
    corners = [(x, y, z) for x in (-c, c) for y in (0.03, 0.97) for z in (-c, c)]
    for i, a in enumerate(corners):
        for b in corners[i + 1:]:
            if sum(abs(u - v) > 0.1 for u, v in zip(a, b)) == 1:
                p.tube([a, b], 0.035, "glow_a", 4)
    p.box(0, 0.5, 0, 0.42, 0.42, 0.42, "glow_tip")
    return p.finish("grid_cube", 30.0)


def pylon():
    """Příhradový neonový pylon výšky 1 m."""
    p = Part()
    base, top = 0.05, 0.012
    c = ((1, 1), (1, -1), (-1, -1), (-1, 1))
    for x, z in c:
        p.tube([(x * base, 0, z * base), (x * top, 0.96, z * top)], 0.005, "glow_a", 4)
    for k in range(7):
        y0, y1 = k * 0.137, (k + 1) * 0.137
        r0, r1 = base + (top - base) * y0 / 0.96, base + (top - base) * y1 / 0.96
        for i in range(4):
            a, b = c[i], c[(i + 1) % 4]
            p.tube([(a[0] * r0, y0, a[1] * r0), (b[0] * r1, y1, b[1] * r1)], 0.0025, "glow_a", 3)
    ico(p, 0, 0.98, 0, 0.03, 0.02, 0.03, "glow_tip", random.Random(1), 1, 0.0)
    return p.finish("pylon", 30.0)


def asteroid(index):
    """Asteroid o poloměru ~1 m s krátery."""
    rnd = random.Random(60 + index)
    p = Part()
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=3 if index == 0 else 2, radius=1.0)
    craters = []
    for _ in range(6):
        v = V(rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)).normalized()
        craters.append((v, rnd.uniform(0.3, 0.6)))
    verts = {}
    depth = {}
    for v in tmp.verts:
        d = v.co.normalized()
        k = 1.0 + rnd.uniform(-0.13, 0.13)
        dent = 0.0
        for c, r in craters:
            q = (d - c).length / r
            if q < 1.0:
                dent = max(dent, (1.0 - q * q) * r * 0.45)
        k -= dent
        depth[v.index] = dent
        verts[v.index] = p.bm.verts.new((v.co.x * k * 1.25, v.co.y * k, v.co.z * k * 0.8))
    faces = []
    for f in tmp.faces:
        face = p.bm.faces.new([verts[v.index] for v in f.verts])
        dd = sum(depth[v.index] for v in f.verts) / 3
        face.material_index = p.slot("rock_dark" if dd > 0.06 else ("rock_light" if f.calc_center_median().z > 0.45 else "rock_mid"))
        faces.append(face)
    tmp.free()
    bmesh.ops.recalc_face_normals(p.bm, faces=faces)
    return p.finish("asteroid_%d" % index, 1.0)


def beacon():
    """Vesmírný maják 8 m: stožár, parabola a solární panely."""
    p = Part()
    p.solid([ring(0.0, 0.9, 6), ring(0.5, 0.5, 6)], "metal_light")
    p.tube([(0, 0.4, 0), (0, 7.6, 0)], 0.17, "metal_light", 6, 0.11)
    for y in (2.2, 4.4):
        p.box(0, y, 0, 0.45, 0.35, 0.45, "dark")
    for sd in (-1, 1):
        p.tube([(0, 4.4, 0), (0, 4.4, sd * 0.6)], 0.06, "metal_light", 4)
        p.box(0, 4.4, sd * 1.6, 0.08, 1.2, 2.0, "panel")
        for z in (0.9, 1.6, 2.3):
            p.box(0, 4.4, sd * z, 0.11, 1.24, 0.05, "metal_light")
    p.solid([ring(6.0, 0.1, 12, cx=0.5), ring(6.35, 0.95, 12, cx=0.5), ring(6.42, 0.9, 12, cx=0.5),
             ring(6.12, 0.08, 12, cx=0.5)], "snow")
    p.tube([(0.5, 6.1, 0), (0.5, 6.85, 0)], 0.035, "dark", 4)
    ico(p, 0, 8.0, 0, 0.42, 0.42, 0.42, "glow_a", random.Random(1), 1, 0.0)
    return p.finish("beacon", 35.0)


def station():
    """Orbitální stanice výšky 1 m: válcové moduly, prstenec a panely."""
    p = Part()
    p.tube([(0, 0, 0), (0, 0.9, 0)], 0.09, "metal_light", 10, 0.07)
    for y in (0.16, 0.42, 0.74):
        p.solid([ring(y, 0.15, 10), ring(y + 0.09, 0.15, 10)], "snow")
    pts = [(math.cos(math.tau * i / 20) * 0.46, 0.46, math.sin(math.tau * i / 20) * 0.46) for i in range(21)]
    p.tube(pts, 0.045, "snow", 6)
    for k in range(4):
        a = math.tau * k / 4
        p.tube([(0, 0.46, 0), (math.cos(a) * 0.46, 0.46, math.sin(a) * 0.46)], 0.018, "metal_light", 4)
    for sd in (-1, 1):
        p.tube([(0, 0.62, 0), (sd * 0.3, 0.62, 0)], 0.015, "metal_light", 4)
        for i in range(3):
            p.box(sd * (0.4 + i * 0.22), 0.62, 0, 0.19, 0.012, 0.42, "panel")
    p.tube([(0, 0.9, 0), (0, 1.0, 0)], 0.012, "metal_light", 4)
    ico(p, 0, 1.0, 0, 0.03, 0.04, 0.03, "glow_a", random.Random(1), 1, 0.0)
    return p.finish("station", 30.0)


def balloon():
    """Horkovzdušný balón: obálka o poloměru 3,6 m se střídavými pruhy, koš 5,6 m pod středem."""
    p = Part()
    n = 16
    prof = [(-2.6, 1.0), (-1.4, 2.5), (0.2, 3.5), (1.6, 3.6), (3.0, 3.0), (4.2, 1.8), (4.8, 0.5)]
    p.solid([ring(y, r, n) for y, r in prof], lambda a, j: "screen" if (j // 2) % 2 == 0 else "screen_mark",
            cap_mat="dark")
    p.solid([ring(-3.6, 0.7, n), ring(-2.6, 1.0, n)], "screen_mark", caps=False)
    p.box(0, -5.15, 0, 1.4, 0.9, 1.4, "trunk")
    p.box(0, -4.68, 0, 1.55, 0.12, 1.55, "dark")
    for x, z in ((1, 1), (1, -1), (-1, -1), (-1, 1)):
        p.tube([(x * 0.55, -3.55, z * 0.55), (x * 0.65, -4.7, z * 0.65)], 0.035, "dark", 3)
    p.box(0, -3.85, 0, 0.3, 0.35, 0.3, "lamp")
    return p.finish("balloon", 35.0)


def volcano():
    """Sopka šířky i výšky 1 m: zbrázděné svahy, žhavý kráter a lávové proudy (glow)."""
    rnd = random.Random(21)
    p = Part()
    n = 24
    levels = [(0.0, 0.62), (0.18, 0.46), (0.38, 0.33), (0.6, 0.23), (0.82, 0.16), (1.0, 0.13)]
    ridge = [rnd.uniform(-0.1, 0.1) + (0.09 if i % 2 == 0 else -0.09) for i in range(n)]
    rings = []
    for y, r in levels:
        rings.append([(math.cos(math.tau * i / n) * r * (1 + ridge[i]), y + (rnd.uniform(-0.03, 0.03) if 0 < y < 1 else 0),
                       math.sin(math.tau * i / n) * r * (1 + ridge[i])) for i in range(n)])
    rings.append([(math.cos(math.tau * i / n) * 0.085, 0.9, math.sin(math.tau * i / n) * 0.085) for i in range(n)])
    p.solid(rings, lambda a, j: "glow_a" if a == 5 else ("rock_dark" if j % 2 else "rock_mid") if a < 3 else
            ("rock_mid" if j % 2 else "rock_light"), caps=True, cap_mat="glow_a")
    for start in (2, 11, 17):
        pts = []
        for k in range(5, 0, -1):
            i = (start + (1 if k % 2 else 0)) % n
            v = rings[k][i]
            pts.append((v[0] * 1.03, v[1] + 0.008, v[2] * 1.03))
        p.tube(pts, 0.014, "glow_a", 4, 0.006)
    return p.finish("volcano", 25.0)


def mesa(index):
    """Stolová hora šířky i výšky 1 m: vrstvy s římsami a svislými žlaby."""
    rnd = random.Random(80 + index)
    p = Part()
    n = 18
    flute = [rnd.uniform(0.86, 1.1) for _ in range(n)]
    if index == 0:
        levels = [(0.0, 0.66), (0.2, 0.5), (0.24, 0.42), (0.58, 0.38), (0.62, 0.43), (0.92, 0.36), (1.0, 0.3)]
    elif index == 1:
        levels = [(0.0, 0.62), (0.16, 0.46), (0.45, 0.4), (0.48, 0.28), (0.8, 0.24), (0.84, 0.27), (1.0, 0.2)]
    else:
        levels = [(0.0, 0.6), (0.3, 0.44), (0.34, 0.5), (0.5, 0.46), (0.54, 0.34), (0.95, 0.3), (1.0, 0.22)]
    off = rnd.uniform(0, 6)
    rings = []
    for y, r in levels:
        rings.append([(math.cos(math.tau * i / n) * r * flute[i] * (1 + 0.08 * math.sin(i * 1.7 + y * 9 + off)), y,
                       math.sin(math.tau * i / n) * r * flute[i] * 0.85) for i in range(n)])
    p.solid(rings, lambda a, j: ("rock_dark", "rock_mid", "rock_light", "rock_mid", "rock_dark", "rock_light")[a % 6],
            cap_mat="rock_light")
    for k in range(5):  # suťové balvany u paty
        a = rnd.uniform(0, math.tau)
        r = rnd.uniform(0.07, 0.14)
        ico(p, math.cos(a) * 0.6, r * 0.4, math.sin(a) * 0.52, r, r, r, "rock_dark", rnd, 1, 0.3)
    return p.finish("mesa_%d" % index, 30.0)


def garage():
    """Box v depu 11 × 5,5 × 9 m, vrata k -Z."""
    p = Part()
    p.box(0, 2.75, 0.3, 11.0, 5.5, 8.4, "stone_light")
    p.box(0, 1.95, -3.93, 8.4, 3.9, 0.08, "dark")
    for i in range(6):
        p.box(0, 0.5 + i * 0.62, -3.99, 8.2, 0.09, 0.06, "metal_light")
    for x in (-4.8, 4.8):
        p.box(x, 2.75, -4.05, 0.8, 5.5, 0.5, "stone")
    p.box(0, 4.55, -4.1, 8.8, 0.9, 0.3, "screen")
    p.box(0, 4.55, -4.28, 3.0, 0.34, 0.08, "snow")
    p.solid([[(x, 5.45, -5.0), (x, 5.9, 4.7), (x, 6.2, 4.7), (x, 5.75, -5.0)] for x in (-5.7, 5.7)], "screen")
    p.box(0, 5.38, -4.75, 9.0, 0.1, 0.25, "lamp")
    for x in (-3.0, 0.0, 3.0):
        p.box(x, 6.35, 1.0, 1.4, 0.6, 1.6, "metal_light")
    for x in (-3.6, 3.6):  # stohy pneumatik
        for i in range(3):
            p.solid([ring(i * 0.36, 0.5, 10, cx=x, cz=-4.7), ring(i * 0.36 + 0.33, 0.5, 10, cx=x, cz=-4.7)], "dark")
    return p.finish("garage", 30.0)


def post():
    """Směrový sloupek 1,9 m; odrazka (glow_a) míří proti směru jízdy (+X zadní, -X přední)."""
    p = Part()
    p.solid([ring(0.0, 0.2, 4, math.pi / 4), ring(1.55, 0.16, 4, math.pi / 4)], "stone")
    p.solid([ring(1.55, 0.16, 4, math.pi / 4), ring(1.9, 0.09, 4, math.pi / 4)], "dark")
    p.box(-0.14, 1.3, 0, 0.05, 0.32, 0.2, "glow_a")
    return p.finish("post", 30.0)


def lamp_post():
    """Pouliční lampa 7 m, rameno míří k -Z (k trati)."""
    p = Part()
    p.solid([ring(0.0, 0.3, 8), ring(0.45, 0.2, 8)], "stone")
    p.tube([(0, 0.4, 0), (0, 5.8, 0), (0, 6.6, -0.25), (0, 6.95, -0.8), (0, 7.0, -1.4)], 0.13, "stone", 6, 0.07)
    p.solid([[(-0.28, 6.92, -1.3), (0.28, 6.92, -1.3), (0.2, 7.12, -1.3), (-0.2, 7.12, -1.3)],
             [(-0.34, 6.88, -2.0), (0.34, 6.88, -2.0), (0.14, 7.0, -2.0), (-0.14, 7.0, -2.0)]], "dark")
    p.box(0, 6.86, -1.65, 0.46, 0.08, 0.55, "lamp")
    return p.finish("lamp_post", 30.0)


def arch():
    """Příhradový oblouk přes trať: poloosy 30 m (X) a 14 m (Y); hra ho roztáhne v X na šířku."""
    p = Part()
    n = 16

    def pt(k, w, h, z):
        a = math.pi * k / n
        return (math.cos(a) * w, math.sin(a) * h, z)

    for z in (-0.7, 0.7):
        p.tube([pt(k, 30.0, 14.0, z) for k in range(n + 1)], 0.34, "arch_a", 5)
        p.tube([pt(k, 28.6, 12.6, z) for k in range(n + 1)], 0.26, "arch_b", 5)
        for k in range(n):
            p.tube([pt(k, 30.0, 14.0, z), pt(k + 1, 28.6, 12.6, z)], 0.12, "arch_b", 3)
    for k in range(0, n + 1, 2):
        p.tube([pt(k, 30.0, 14.0, -0.7), pt(k, 30.0, 14.0, 0.7)], 0.14, "arch_a", 3)
    p.tube([pt(k, 28.1, 12.1, 0.75) for k in range(n + 1)], 0.16, "glow_a", 4)
    for x in (-29.3, 29.3):
        p.box(x, 0.5, 0, 3.2, 1.0, 2.8, "stone")
        p.box(x, 1.1, 0, 2.4, 0.3, 2.2, "stone_light")
    return p.finish("arch", 30.0)


def sign_board(name, w, h, y):
    """Rám tabule na dvou nohách; plocha leží v rovině YZ (kolmo na jízdu, +X = směr jízdy)."""
    p = Part()
    for z in (-w * 0.36, w * 0.36):
        p.tube([(0, 0, z), (0, y - h / 2 + 0.05, z)], 0.11, "dark", 5)
    p.box(0.02, y, 0, 0.1, h, w, "dark")
    for dy in (-h / 2, h / 2):
        p.box(0, y + dy, 0, 0.18, 0.12, w + 0.12, "metal_light")
    for dz in (-w / 2, w / 2):
        p.box(0, y, dz, 0.18, h, 0.12, "metal_light")
    return p.finish(name, 30.0)


def fish():
    """Rybka délky ~1,3 m, hlava k -Z."""
    p = Part()

    def sec(z, w, h):
        return [(math.cos(math.tau * i / 8) * w, math.sin(math.tau * i / 8) * h, z) for i in range(8)]

    p.solid([sec(-0.62, 0.015, 0.02), sec(-0.42, 0.09, 0.17), sec(-0.1, 0.12, 0.25), sec(0.22, 0.08, 0.17),
             sec(0.5, 0.025, 0.05)], lambda a, j: "belly" if 4 <= j <= 7 else "body")
    for sign in (1, -1):  # rozeklaná ocasní ploutev
        p.solid([[(x, 0.0, 0.46), (x, sign * 0.34, 0.8), (x, 0.0, 0.62)] for x in (-0.012, 0.012)], "fin")
    p.solid([[(x, 0.2, -0.24), (x, 0.42, 0.06), (x, 0.19, 0.16)] for x in (-0.012, 0.012)], "fin")
    for sd in (-1, 1):
        p.solid([[(sd * 0.1, y, -0.22), (sd * 0.3, y - 0.1, 0.05), (sd * 0.09, y - 0.04, 0.0)]
                 for y in (-0.04, -0.02)], "fin")
        ico(p, sd * 0.075, 0.06, -0.44, 0.025, 0.03, 0.03, "fin", random.Random(1), 1, 0.0)
    return p.finish("fish", 45.0)


def manta():
    """Rejnok s rozpětím ~7 m, hlava k -Z."""
    p = Part()
    stations = [(-3.6, 0.55, 0.02, 0.18), (-2.4, -0.45, 0.06, 0.3), (-1.3, -1.15, 0.14, 0.2),
                (-0.55, -1.45, 0.34, 0.06), (0.0, -1.35, 0.42, 0.0), (0.55, -1.45, 0.34, 0.06),
                (1.3, -1.15, 0.14, 0.2), (2.4, -0.45, 0.06, 0.3), (3.6, 0.55, 0.02, 0.18)]
    rings = []
    for x, zf, th, y in stations:
        zb = 0.9 - 0.2 * abs(x) if abs(x) < 3 else zf + 0.15
        mid = (zf + zb) / 2
        rings.append([(x, y, zf), (x, y + th, mid), (x, y, zb), (x, y - th * 0.6, mid)])
    p.solid(rings, lambda a, j: "body" if j < 2 else "belly")
    for sd in (-1, 1):
        p.tube([(sd * 0.45, 0.0, -1.3), (sd * 0.6, 0.02, -1.95), (sd * 0.45, -0.05, -2.25)], 0.14, "body", 5, 0.03)
    p.tube([(0, 0.02, 0.8), (0, 0.05, 2.2), (0, 0.1, 3.8)], 0.11, "body", 4, 0.008)
    return p.finish("manta", 45.0)


def peak(index):
    """Horský štít šířky 1 a výšky 1 s hřebeny; materiály po výškových pásech (sníh nahoře)."""
    p = Part()
    rnd = random.Random(700 + index)
    rings, sides = 9, 18
    ph = [rnd.random() * math.tau for _ in range(3)]
    fr = [rnd.randint(2, 3), rnd.randint(4, 5), rnd.randint(7, 9)]
    lean = (rnd.uniform(-0.08, 0.08), rnd.uniform(-0.08, 0.08))
    grid = []
    for j in range(rings):
        f = j / rings
        row = []
        for i in range(sides):
            a = math.tau * i / sides
            ridge = 0.5 * math.sin(a * fr[0] + ph[0]) + 0.3 * math.sin(a * fr[1] + ph[1]) + 0.2 * math.sin(a * fr[2] + ph[2])
            r = 0.58 * (1 - f ** 1.4) ** 0.9 * (1 + ridge * 0.38 * (1 - f * 0.6) + rnd.uniform(-0.07, 0.07))
            y = -0.04 if j == 0 else f ** 1.25 * (1 + ridge * 0.14 + rnd.uniform(-0.05, 0.05))
            row.append((math.cos(a) * r + lean[0] * f * f, y, math.sin(a) * r + lean[1] * f * f))
        grid.append(row)
    grid.append([(lean[0], 1.0, lean[1])] * sides)
    jag = [rnd.uniform(-0.09, 0.09) for _ in range(sides)]

    def mat_of(j, i):
        f = (j + 0.5) / rings
        g = f + jag[i] + (0.05 if i % 3 == 0 else -0.03)
        if g > 0.66:
            return "snow"
        if g > 0.47:
            return "snow_low"
        return "rock_mid" if (i + j // 2) % 3 else "rock_dark"

    verts = [[p.bm.verts.new(V(*pt)) for pt in row] for row in grid[:-1]]
    top = p.bm.verts.new(V(*grid[-1][0]))
    faces = []
    for j in range(rings):
        for i in range(sides):
            k = (i + 1) % sides
            if j == rings - 1:
                tris = [(verts[j][i], verts[j][k], top)]
            else:
                tris = [(verts[j][i], verts[j][k], verts[j + 1][i]), (verts[j][k], verts[j + 1][k], verts[j + 1][i])]
            for t in tris:
                face = p.bm.faces.new(t)
                face.material_index = p.slot(mat_of(j, i))
                faces.append(face)
    bmesh.ops.recalc_face_normals(p.bm, faces=faces)
    return p.finish("peak_%d" % index, 1.0)


def square(y, hx, hz, cut=0.0, dx=0.0, dz=0.0):
    if cut <= 0:
        return [(dx + x * hx, y, dz + z * hz) for x, z in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
    c = 1 - cut
    return [(dx + x * hx, y, dz + z * hz) for x, z in
            ((1, c), (c, 1), (-c, 1), (-1, c), (-1, -c), (-c, -1), (c, -1), (1, -c))]


def tower(index):
    """Mrakodrap s půdorysem 1×1 a výškou 1 (hra roztáhne). "wall" = plochy s okny."""
    p = Part()

    def block(y0, y1, hx, hz, cut=0.0, top=1.0, dx=0.0, dz=0.0):
        p.solid([square(y0, hx, hz, cut, dx, dz), square(y1, hx * top, hz * top, cut, dx, dz)], "wall",
                cap_mat="trim")

    def ledge(y, hx, hz, cut=0.0, h=0.012):
        p.solid([square(y, hx, hz, cut), square(y + h, hx, hz, cut)], "trim")

    if index == 0:  # stupňovitý
        block(0.0, 0.62, 0.5, 0.5)
        ledge(0.62, 0.53, 0.53)
        block(0.632, 0.84, 0.38, 0.38)
        ledge(0.84, 0.41, 0.41)
        block(0.852, 1.0, 0.24, 0.24)
        ledge(1.0, 0.27, 0.27)
    elif index == 1:  # osmiboký s korunou
        block(0.0, 0.9, 0.5, 0.5, 0.32)
        ledge(0.9, 0.54, 0.54, 0.32, 0.02)
        block(0.92, 1.0, 0.36, 0.36, 0.32)
        p.solid([square(1.0, 0.38, 0.38, 0.32), square(1.1, 0.03, 0.03, 0.32)], "trim")
        p.solid([square(0.9, 0.55, 0.55, 0.32), square(0.906, 0.55, 0.55, 0.32)], "glow_a")
    elif index == 2:  # seříznutá střecha
        p.solid([square(0.0, 0.5, 0.42), [(0.46, 1.08, 0.39), (-0.46, 0.86, 0.39), (-0.46, 0.86, -0.39),
                                          (0.46, 1.08, -0.39)]], "wall", cap_mat="trim")
        for z in (-0.425, 0.425):
            p.tube([(0.51, 0.0, z), (0.47, 1.08, z * 0.93)], 0.012, "glow_a", 3)
    elif index == 3:  # dvojče se spojovacím mostem
        for dx in (-0.3, 0.3):
            h = 1.0 if dx < 0 else 0.88
            block(0.0, h, 0.19, 0.42, dx=dx)
            p.solid([square(h, 0.21, 0.44, 0, dx), square(h + 0.015, 0.21, 0.44, 0, dx)], "trim")
        p.box(0, 0.68, 0, 0.24, 0.045, 0.4, "trim")
    else:  # zužující se s prstenci
        block(0.0, 1.0, 0.5, 0.5, 0.2, 0.62)
        for y in (0.33, 0.66):
            s = 0.5 * (1 - 0.38 * y) + 0.02
            ledge(y, s, s, 0.2)
        ledge(1.0, 0.34, 0.34, 0.2, 0.02)
        p.box(0, 1.05, 0, 0.2, 0.06, 0.2, "trim")
    return p.finish("tower_%d" % index, 30.0)


def antenna():
    """Anténa 18 m s červeným světlem."""
    p = Part()
    p.solid([square(0.0, 0.7, 0.7), square(2.0, 0.4, 0.4)], "trim")
    p.tube([(0, 2.0, 0), (0, 17.0, 0)], 0.35, "trim", 4, 0.1)
    for y, w in ((8.0, 1.6), (12.0, 1.1)):
        p.box(0, y, 0, w * 2, 0.16, 0.16, "trim")
    p.box(0, 17.6, 0, 1.4, 1.4, 1.4, "glow_a")
    return p.finish("antenna", 30.0)


def oval(x, cy, ry, rz, n=12):
    return [(x, cy + math.sin(math.tau * i / n) * ry, math.cos(math.tau * i / n) * rz) for i in range(n)]


def blimp():
    """Vzducholoď délky ~30 m, příď +X."""
    p = Part()
    prof = [(-15, 0.3), (-12, 2.2), (-6, 4.0), (1, 4.5), (8, 3.8), (13, 2.2), (15.5, 0.2)]
    p.solid([oval(x, 0.0, r, r) for x, r in prof], lambda i, j: "screen_mark" if i == 3 else "screen")
    for sz in (-1, 1):  # svislé ploutve
        p.plate([(-10, 0.4 * sz), (-15, 0.4 * sz), (-15.5, 5.2 * sz), (-12.5, 5.0 * sz)], -0.12, 0.12, "screen_mark")
    p.box(-13.0, 0, 0, 3.6, 0.24, 10.0, "screen_mark")  # vodorovné plochy
    p.solid([oval(x, -5.0, r * 0.8, r) for x, r in ((-3.0, 0.4), (-1.5, 1.2), (2.5, 1.2), (4.0, 0.5))], "dark")
    p.box(0.5, -4.7, 0, 3.6, 0.3, 2.5, "lamp")
    return p.finish("blimp", 40.0)


def heli():
    """Vrtulník délky ~9 m, příď +X; hlavní rotor je zvlášť (heli_rotor)."""
    p = Part()
    p.solid([oval(x, y, ry, rz, 10) for x, y, ry, rz in
             ((3.0, -0.2, 0.2, 0.2), (2.3, 0.0, 0.85, 0.8), (0.8, 0.15, 1.15, 1.05), (-0.8, 0.2, 0.95, 0.85),
              (-1.8, 0.45, 0.35, 0.3), (-5.2, 0.65, 0.16, 0.14))],
            lambda i, j: "trim" if i < 2 and 0 <= j <= 5 else "screen")
    p.plate([(-4.7, 0.6), (-5.6, 2.0), (-5.9, 2.0), (-5.5, 0.55)], -0.06, 0.06, "screen_mark")
    p.tube([(-5.35, 1.2, 0.2), (-5.35, 1.2, 0.3)], 0.7, "dark", 10)
    p.tube([(0.0, 1.2, 0), (0.0, 1.75, 0)], 0.2, "dark", 6)
    for sd in (-1, 1):
        p.tube([(2.2, -1.55, 0.95 * sd), (-1.4, -1.55, 0.95 * sd)], 0.09, "dark", 6)
        for x in (1.1, -0.6):
            p.tube([(x, -1.5, 0.95 * sd), (x, -0.8, 0.6 * sd)], 0.07, "dark", 4)
    p.box(-1.4, -0.7, 0, 0.3, 0.2, 0.3, "lamp")
    return p.finish("heli", 40.0)


def heli_rotor():
    p = Part()
    p.box(0, 0, 0, 10.4, 0.07, 0.34, "dark")
    p.box(0, 0, 0, 0.34, 0.07, 10.4, "dark")
    p.box(0, 0.08, 0, 0.6, 0.2, 0.6, "screen_mark")
    return p.finish("heli_rotor", 30.0)


def submarine():
    """Ponorka délky ~22 m, příď +X."""
    p = Part()
    p.solid([oval(x, 0.0, r, r) for x, r in ((-11, 0.3), (-8, 1.6), (-3, 2.6), (5, 2.6), (9, 2.0), (11, 0.3))],
            lambda i, j: "screen_mark" if i == 2 and j in (11, 0) else "screen")
    p.solid([[(x, y, z) for x, z in ((4, 0), (3, 0.9), (0, 0.9), (-0.8, 0), (0, -0.9), (3, -0.9))]
             for y in (2.3, 4.7)], "screen")
    p.tube([(1.5, 4.7, 0), (1.5, 6.6, 0), (2.2, 6.6, 0)], 0.16, "dark", 6)
    for x in (6.5, 3.5, 0.5, -2.5):
        for sd in (-1, 1):
            p.tube([(x, 0.4, 2.3 * sd), (x, 0.4, 2.68 * sd)], 0.45, "lamp", 8)
    p.box(-9.6, 0, 0, 1.6, 4.8, 0.2, "screen_mark")
    p.box(-9.6, 0, 0, 1.6, 0.2, 4.8, "screen_mark")
    p.box(-11.3, 0, 0, 0.2, 2.6, 0.45, "dark")
    p.box(-11.3, 0, 0, 0.2, 0.45, 2.6, "dark")
    return p.finish("submarine", 40.0)


def mill_tower():
    """Větrná elektrárna 24 m; rotor patří do (0, 24, 1.8)."""
    p = Part()
    p.solid([ring(0.0, 1.1, 8), ring(23.5, 0.5, 8)], "snow")
    p.box(0, 24.0, 0, 1.3, 1.3, 2.8, "snow")
    p.box(0, 24.75, -0.6, 0.3, 0.25, 0.3, "lamp")
    return p.finish("mill_tower", 30.0)


def mill_blades():
    """Rotor v rovině XY se středem v počátku."""
    p = Part()
    for k in range(3):
        a = math.tau * k / 3 + math.pi / 2
        c, s = math.cos(a), math.sin(a)
        pts = [(0.6, -0.35), (3.0, -0.95), (11.5, -0.2), (11.5, 0.1), (2.5, 0.45), (0.6, 0.25)]
        p.plate([(x * c - y * s, x * s + y * c) for x, y in pts], -0.1, 0.1, "snow")
    p.tube([(0, 0, -0.3), (0, 0, 0.7)], 0.65, "stone", 8, 0.2)
    return p.finish("mill_blades", 30.0)


def podium():
    """Stupně vítězů s pohárem a transparentem; čelo k -Z."""
    p = Part()
    for x, h, m in ((0.0, 2.0, "stone_light"), (-3.0, 1.4, "stone"), (3.0, 1.0, "stone")):
        p.box(x, h / 2, 0, 2.9, h, 3.0, m)
        p.box(x, h + 0.06, 0, 3.0, 0.12, 3.1, "snow")
        p.box(x, h * 0.55, -1.52, 2.2, 0.22, 0.06, "lamp")
    p.box(0, 0.12, 0, 10.0, 0.24, 4.2, "dark")
    for x in (-5.2, 5.2):
        p.tube([(x, 0, 1.4), (x, 6.4, 1.4)], 0.14, "metal_light", 6)
    p.box(0, 6.0, 1.4, 10.4, 1.0, 0.16, "screen")
    p.box(0, 6.0, 1.3, 9.2, 0.18, 0.05, "screen_mark")
    base = 2.12  # pohár na prvním stupni
    for y0, y1, r0, r1 in ((0.0, 0.25, 0.6, 0.55), (0.25, 0.9, 0.18, 0.14), (0.9, 1.2, 0.25, 0.7),
                           (1.2, 2.2, 0.7, 0.95)):
        p.solid([ring(base + y0, r0, 10), ring(base + y1, r1, 10)], "gold")
    for sd in (-1, 1):
        p.tube([(0.85 * sd, base + 2.0, 0), (1.35 * sd, base + 1.75, 0), (1.2 * sd, base + 1.3, 0),
                (0.6 * sd, base + 1.05, 0)], 0.09, "gold", 5)
    return p.finish("podium", 35.0)


def build_all():
    return ([pine(0), pine(1), crystal(), marker(), charred(0), charred(1), sakura(0), sakura(1), lantern(), torii(),
             jungle_tree(0), jungle_tree(1), bush(), coral_branch(0), coral_branch(1), coral_table(), coral_fan(),
             kelp(0), kelp(1), jellyfish(), billboard(), neon_post(), grid_cube(), pylon(), asteroid(0), asteroid(1),
             beacon(), station(), balloon(), volcano(), mesa(0), mesa(1), mesa(2), garage(),
             post(), lamp_post(), arch(), sign_board("chevron_board", 2.6, 1.5, 2.05),
             sign_board("distance_board", 3.6, 1.5, 2.95), fish(), manta(), blimp(), heli(), heli_rotor(), submarine(), mill_tower(), mill_blades(), podium(),
             peak(0), peak(1), peak(2),
             tower(0), tower(1), tower(2), tower(3), tower(4), antenna()])


def render(objs):
    """Přehledový arch: každý objekt v buňce, zmenšený na stejnou velikost."""
    for name, col in (("glow_tip", (1.0, 0.6, 0.9)), ("screen", (0.1, 0.4, 0.9)), ("screen_mark", (1.0, 0.8, 0.2)),
                      ("panel", (0.02, 0.05, 0.3)), ("lamp", (1.0, 0.8, 0.4))):
        m = bpy.data.materials.get(name)
        if m:
            m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*col, 1.0)
    cols = 9
    for i, o in enumerate(objs):
        bpy.context.view_layer.update()
        dim = max(o.dimensions)
        k = 2.4 / dim
        zs = [v.co.z for v in o.data.vertices]
        o.scale = (k, k, k)
        o.location = V((i % cols) * 3.0, -min(zs) * k - (i // cols) * 3.2, 0)
        o.rotation_euler.z = math.radians(25)
    scene = bpy.context.scene
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.42, 0.55, 1)
    for rot, power in (((55, 0, 30), 3.0), ((60, 0, 220), 0.8)):
        light = bpy.data.lights.new("sun", "SUN")
        light.energy = power
        ob = bpy.data.objects.new("sun", light)
        ob.rotation_euler = [math.radians(v) for v in rot]
        scene.collection.objects.link(ob)
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = 27.5
    co = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(co)
    scene.camera = co
    target = V(12.0, -3.6, 0)
    co.location = V(12.0, 6.0, 40.0)
    co.rotation_euler = (target - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 2000, 1000
    scene.render.filepath = os.path.join(ROOT, "shots", "blender_nature.png")
    bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name in ("gold", "snow_low", "wall", "trim", "arch_a", "arch_b", "belly", "body", "fin", "glow_tip", "screen", "screen_mark", "panel", "lamp"):
        COLORS.setdefault(name, (0.6, 0.6, 0.6, 0.0, 0.5))
    objs = build_all()
    for ob in objs:
        print("TRIS", ob.name, sum(len(f.vertices) - 2 for f in ob.data.polygons))
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "resources", "models", "nature.glb"), export_format="GLB",
                              export_yup=True, export_animations=False)
    if "--render" in ARGS:
        render(objs)


if __name__ == "__main__":
    main()
