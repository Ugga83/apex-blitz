# Vlastní model formule pro Apex Blitz. Spuštění (z kořene projektu):
#   blender --background --python tools/blender/make_formula.py -- [--render]
# Výstup: resources/models/formula.glb (uzly body, wheel_front, wheel_rear),
# tools/blender/formula.blend a s --render náhledy shots/blender_*.png.
# Všechny souřadnice jsou v osách Godotu: +X vpřed, Y nahoru, Z do strany (metry).
# Barvy dosazuje hra podle JMÉNA materiálu (car_model_3d.gd).
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

# Náhledové barvy (lineární); ve hře je přebíjí lakování z garáže.
COLORS = {
    "paint": (0.02, 0.22, 0.75, 0.3, 0.35),
    "paint_dark": (0.01, 0.10, 0.36, 0.3, 0.35),
    "second": (0.85, 0.87, 0.9, 0.2, 0.35),
    "accent": (1.0, 0.16, 0.005, 0.2, 0.35),
    "carbon": (0.008, 0.009, 0.012, 0.3, 0.5),
    "glass": (0.004, 0.008, 0.02, 0.6, 0.1),
    "metal": (0.12, 0.10, 0.09, 0.9, 0.3),
    "glow": (1.0, 0.01, 0.005, 0.0, 0.5),
    "helmet": (1.0, 0.3, 0.02, 0.2, 0.25),
    "tyre": (0.006, 0.006, 0.006, 0.0, 0.75),
    "band": (1.0, 0.16, 0.005, 0.0, 0.5),
    "rim": (0.05, 0.05, 0.065, 0.9, 0.3),
    "disc": (0.22, 0.22, 0.24, 0.9, 0.35),
}
MATS = {}


def V(x, y, z):
    """Osy Godotu -> Blender (Z nahoru); export do glTF je vrátí zpět."""
    return Vector((x, -z, y))


def mat(name):
    if name not in MATS:
        r, g, b, metal, rough = COLORS[name]
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        p = m.node_tree.nodes["Principled BSDF"]
        p.inputs["Base Color"].default_value = (r, g, b, 1.0)
        p.inputs["Metallic"].default_value = metal
        p.inputs["Roughness"].default_value = rough
        if name == "glow":
            p.inputs["Emission Color"].default_value = (r, g, b, 1.0)
            p.inputs["Emission Strength"].default_value = 3.0
        MATS[name] = m
    return MATS[name]


class Part:
    """Sběrač geometrie jednoho uzlu; každý díl je uzavřené těleso (kvůli normálám)."""

    def __init__(self):
        self.bm = bmesh.new()
        self.slots = []

    def slot(self, name):
        if name not in self.slots:
            self.slots.append(name)
        return self.slots.index(name)

    def solid(self, rings, mats, closed=True, caps=True, cap_mat=None):
        """Plášť z prstenců bodů. mats = jméno nebo funkce(prstenec, segment) -> jméno."""
        pick = mats if callable(mats) else (lambda i, j: mats)
        vr = [[self.bm.verts.new(V(*p)) for p in ring] for ring in rings]
        faces = []
        n = len(vr[0])
        for i in range(len(vr) - 1):
            for j in range(n if closed else n - 1):
                k = (j + 1) % n
                f = self.bm.faces.new((vr[i][j], vr[i][k], vr[i + 1][k], vr[i + 1][j]))
                f.material_index = self.slot(pick(i, j))
                faces.append(f)
        if caps:
            for ring, idx in ((vr[0], 0), (vr[-1], len(vr) - 2)):
                f = self.bm.faces.new(ring)
                f.material_index = self.slot(cap_mat or pick(idx, 0))
                faces.append(f)
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)

    def plate(self, outline, z0, z1, m):
        """Svislá deska: obrys [(x, y)] vytažený mezi z0 a z1."""
        self.solid([[(x, y, z0) for x, y in outline], [(x, y, z1) for x, y in outline]], m)

    def box(self, cx, cy, cz, sx, sy, sz, m):
        x0, x1, y0, y1 = cx - sx / 2, cx + sx / 2, cy - sy / 2, cy + sy / 2
        self.plate([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], cz - sz / 2, cz + sz / 2, m)

    def wing(self, x_front, y_front, x_back, y_back, thick, z0, z1, m, steps=1, droop=0.0, sweep=0.0):
        """Profil křídla od náběžné k odtokové hraně, vytažený po šířce z0..z1.
        droop/sweep posune konce dolů/dozadu (podle |z| / šířka)."""
        prof = [(0.0, 0.0), (0.06, 0.55), (0.25, 1.0), (0.6, 0.75), (1.0, 0.12),
                (1.0, -0.05), (0.6, -0.1), (0.25, -0.2), (0.06, -0.25)]
        half = max(abs(z0), abs(z1))
        rings = []
        for s in range(steps + 1):
            z = z0 + (z1 - z0) * s / steps
            t = (abs(z) / half) ** 2
            rings.append([(x_front + (x_back - x_front) * u - sweep * t,
                           y_front + (y_back - y_front) * u + thick * v - droop * t, z)
                          for u, v in prof])
        self.solid(rings, m)

    def tube(self, pts, radius, m, sides=6, radius_end=None):
        pts = [Vector(p) for p in pts]
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            up = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
            a = d.cross(up).normalized()
            b = d.cross(a).normalized()
            r = radius if radius_end is None else radius + (radius_end - radius) * i / (len(pts) - 1)
            rings.append([tuple(p + a * (r * math.cos(k * math.tau / sides)) + b * (r * math.sin(k * math.tau / sides)))
                          for k in range(sides)])
        self.solid(rings, m)

    def finish(self, name, sharp_deg=38.0):
        limit = math.radians(sharp_deg)
        for f in self.bm.faces:
            f.smooth = True
        for e in self.bm.edges:
            if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > limit:
                e.smooth = False
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        for s in self.slots:
            me.materials.append(mat(s))
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        return ob


SEG = 24  # segmentů v řezu; j = 0 bok (+Z), 6 vršek, 12 bok (-Z), 18 spodek


def section(x, cy, hw, hh, cz=0.0, n=2.6, nb=5.0):
    """Superelipsový řez: nahoře zaoblený (n), dole plošší (nb)."""
    ring = []
    for j in range(SEG):
        a = math.tau * j / SEG
        c, s = math.cos(a), math.sin(a)
        e = 2.0 / (n if s >= 0 else nb)
        ring.append((x, cy + hh * math.copysign(abs(s) ** e, s), cz + hw * math.copysign(abs(c) ** e, c)))
    return ring


def build_body(style=0, name="body"):
    p = Part()

    # --- Podlaha s náběhem a difuzor ---
    floor = [(2.0, 0.30), (1.15, 0.36), (0.85, 0.86), (-0.9, 0.98), (-1.05, 0.62), (-1.9, 0.56), (-2.25, 0.62)]
    outline = floor + [(x, -z) for x, z in reversed(floor)]
    p.solid([[(x, 0.07, z) for x, z in outline], [(x, 0.115, z) for x, z in outline]], "carbon")
    for z in (-0.45, -0.15, 0.15, 0.45):
        p.plate([(-1.75, 0.07), (-2.35, 0.07), (-2.35, 0.24), (-2.05, 0.19)], z - 0.012, z + 0.012, "carbon")

    # --- Monokok a nos: jeden plynulý trup ---
    hull = [  # x, střed y, poloviční šířka, poloviční výška
        (-0.55, 0.36, 0.37, 0.25), (0.0, 0.36, 0.39, 0.25), (0.6, 0.365, 0.38, 0.245),
        (1.15, 0.37, 0.31, 0.215), (1.65, 0.365, 0.23, 0.165), (2.15, 0.33, 0.165, 0.115),
        (2.55, 0.28, 0.12, 0.08), (2.78, 0.245, 0.085, 0.052), (2.86, 0.235, 0.035, 0.022),
    ]

    def hull_mat(i, j):
        if j in (5, 6) and i >= 2:
            return "second"
        if j in (4, 7) and i >= 2:
            return "accent"
        return "paint_dark" if 12 <= j < 24 and (j < 14 or j > 21) else "paint"

    p.solid([section(x, cy, hw, hh) for x, cy, hw, hh in hull], hull_mat)

    # --- Kokpit: otvor, lem a opěrka hlavy ---
    cockpit = [(0.95, 0.60, 0.05), (0.8, 0.605, 0.17), (0.35, 0.61, 0.21), (-0.05, 0.605, 0.2)]
    p.solid([section(x, y, w, 0.022, n=2.0, nb=2.0) for x, y, w in cockpit], "glass")
    for sd in (-1.0, 1.0):
        p.tube([(0.95, 0.605, 0.05 * sd), (0.75, 0.625, 0.2 * sd), (0.35, 0.63, 0.245 * sd), (-0.1, 0.64, 0.23 * sd)],
               0.032, "carbon")

    if style != 1:
        # --- Sidepody: nasávací otvor vpředu, dozadu se stahují ("coke bottle") ---
        pods = [  # x, střed y, poloviční šířka, poloviční výška, střed z
            (0.82, 0.385, 0.225, 0.145, 0.60), (0.55, 0.37, 0.26, 0.175, 0.63), (0.0, 0.345, 0.27, 0.19, 0.64),
            (-0.55, 0.32, 0.23, 0.175, 0.57), (-1.05, 0.29, 0.15, 0.14, 0.45), (-1.55, 0.26, 0.08, 0.09, 0.36),
        ]
        for sd in (-1.0, 1.0):
            def pod_mat(i, j, sd=sd):
                outer = j if sd > 0 else (12 - j - 1) % 24  # zrcadlení indexů segmentu
                if outer in (2, 3, 4):
                    return "second"
                if outer == 1:
                    return "accent"
                return "paint_dark" if outer in (20, 21, 22, 23) else "paint"

            p.solid([section(x, cy, hw, hh, cz * sd, n=3.2) for x, cy, hw, hh, cz in pods], pod_mat)
            p.solid([section(x, 0.385, w, h, 0.60 * sd, n=3.2, nb=3.2)
                     for x, w, h in ((0.815, 0.18, 0.105), (0.84, 0.18, 0.105))], "carbon")
            # Deflektory u podlahy.
            for k, x in enumerate((1.12, 0.98)):
                p.plate([(x, 0.12), (x - 0.34, 0.12), (x - 0.34, 0.36 - k * 0.05), (x - 0.12, 0.3 - k * 0.04)],
                        (0.52 + k * 0.17) * sd - 0.008, (0.52 + k * 0.17) * sd + 0.008, "carbon")
            # Zrcátka.
            p.tube([(0.88, 0.52, 0.36 * sd), (0.9, 0.66, 0.56 * sd)], 0.014, "carbon", 4)
            p.solid([section(x, 0.675, w, h, 0.62 * sd, n=3.0, nb=3.0)
                     for x, w, h in ((0.99, 0.05, 0.022), (0.93, 0.095, 0.048), (0.86, 0.095, 0.048))],
                    "paint", cap_mat="glass")

    # --- Airbox a kapota motoru ---
    cover = [  # x, střed y, poloviční šířka, poloviční výška
        (0.02, 0.83, 0.13, 0.135), (-0.3, 0.79, 0.165, 0.18), (-0.7, 0.66, 0.21, 0.205),
        (-1.2, 0.52, 0.245, 0.17), (-1.75, 0.43, 0.19, 0.125), (-2.2, 0.39, 0.085, 0.075),
    ]

    def cover_mat(i, j):
        if j in (5, 6):
            return "second"
        if j in (3, 8) and i >= 1:
            return "accent"
        return "paint"

    p.solid([section(x, cy, hw, hh, n=2.3) for x, cy, hw, hh in cover], cover_mat, cap_mat="paint")
    p.solid([section(x, 0.84, w, h, n=2.2, nb=2.2) for x, w, h in ((0.015, 0.09, 0.09), (0.04, 0.09, 0.09))],
            "carbon")
    p.plate([(-0.45, 0.9), (-1.35, 0.66), (-1.75, 0.55), (-1.7, 0.8), (-1.0, 0.92)], -0.009, 0.009, "paint_dark")
    p.box(-0.1, 1.0, 0.0, 0.14, 0.035, 0.3, "accent")  # T-kamera

    if style in (0, 2):
        # --- Halo ---
        for sd in (-1.0, 1.0):
            p.tube([(-0.12, 0.62, 0.3 * sd), (0.05, 0.84, 0.3 * sd), (0.45, 0.895, 0.27 * sd),
                    (0.82, 0.885, 0.17 * sd), (1.0, 0.875, 0.0)], 0.033, "carbon")
        p.tube([(1.15, 0.56, 0.0), (1.0, 0.875, 0.0)], 0.033, "carbon")

    # --- Přilba ---
    helmet = [(0.14, 0.06), (0.11, 0.115), (0.05, 0.14), (-0.03, 0.14), (-0.1, 0.11), (-0.14, 0.05)]
    p.solid([section(0.42 + dx, 0.715, r, r, n=2.0, nb=2.0) for dx, r in helmet],
            lambda i, j: "glass" if i <= 1 and 2 <= j <= 9 else ("accent" if j in (5, 6) else "helmet"),
            cap_mat="helmet")

    # --- Zavěšení kol, brzdové chladiče ---
    for sd in (-1.0, 1.0):
        for dy in (0.0, 0.17):
            p.tube([(1.68, 0.24 + dy, 0.19 * sd), (1.41, 0.25 + dy, 0.78 * sd)], 0.017, "carbon", 4)
            p.tube([(1.12, 0.24 + dy, 0.29 * sd), (1.38, 0.25 + dy, 0.78 * sd)], 0.017, "carbon", 4)
            p.tube([(-1.12, 0.24 + dy, 0.27 * sd), (-1.43, 0.27 + dy, 0.76 * sd)], 0.019, "carbon", 4)
            p.tube([(-1.78, 0.24 + dy, 0.2 * sd), (-1.48, 0.27 + dy, 0.76 * sd)], 0.019, "carbon", 4)
        p.tube([(1.45, 0.5, 0.22 * sd), (1.4, 0.24, 0.76 * sd)], 0.015, "carbon", 4)
        p.tube([(-1.4, 0.48, 0.2 * sd), (-1.45, 0.27, 0.76 * sd)], 0.017, "carbon", 4)
        p.box(1.4, 0.34, 0.73 * sd, 0.3, 0.24, 0.07, "carbon")
        p.box(-1.45, 0.36, 0.7 * sd, 0.34, 0.26, 0.08, "carbon")
        # Výfukové koncovky (z nich šlehá nitro).
        p.tube([(-1.75, 0.4, 0.45 * sd), (-2.33, 0.4, 0.45 * sd)], 0.065, "metal", 10, 0.085)
        p.tube([(-2.325, 0.4, 0.45 * sd), (-2.34, 0.4, 0.45 * sd)], 0.06, "carbon", 10)
        p.tube([(-1.35, 0.3, 0.34 * sd), (-1.8, 0.4, 0.45 * sd)], 0.07, "carbon", 8)

    if style in (0, 2):
        # --- Přední křídlo ---
        for sd in (-1.0, 1.0):
            p.plate([(2.74, 0.24), (2.56, 0.24), (2.52, 0.085), (2.7, 0.085)], 0.07 * sd - 0.012, 0.07 * sd + 0.012,
                    "carbon")
        p.wing(2.98, 0.075, 2.58, 0.09, 0.04, -1.0, 1.0, "carbon", 12, 0.0, 0.14)
        for sd in (-1.0, 1.0):
            p.wing(2.76, 0.12, 2.46, 0.19, 0.035, 0.14 * sd, 0.99 * sd, "paint", 5, 0.0, 0.13)
            p.wing(2.58, 0.19, 2.34, 0.29, 0.03, 0.3 * sd, 0.99 * sd, "second", 4, 0.0, 0.12)
            p.plate([(2.88, 0.06), (2.22, 0.06), (2.2, 0.36), (2.5, 0.37), (2.82, 0.17)],
                    1.005 * sd - 0.018, 1.005 * sd + 0.018, "carbon")
            p.plate([(2.52, 0.34), (2.22, 0.33), (2.2, 0.375), (2.5, 0.385)],
                    1.008 * sd - 0.026, 1.008 * sd + 0.026, "accent")

    if style == 0:
        # --- Zadní křídlo ---
        p.plate([(-2.2, 0.4), (-2.34, 0.4), (-2.46, 0.98), (-2.34, 0.98)], -0.035, 0.035, "carbon")
        p.wing(-2.2, 0.62, -2.48, 0.66, 0.03, -0.62, 0.62, "carbon")
        p.wing(-2.14, 0.93, -2.55, 1.0, 0.075, -0.87, 0.87, "paint", 6, 0.035)
        p.wing(-2.45, 1.05, -2.66, 1.15, 0.035, -0.87, 0.87, "second", 6, 0.035)
        for sd in (-1.0, 1.0):
            p.plate([(-2.08, 1.12), (-2.72, 1.18), (-2.7, 0.78), (-2.45, 0.52), (-2.28, 0.52), (-2.3, 0.8)],
                    0.89 * sd - 0.018, 0.89 * sd + 0.018, "paint")
            p.plate([(-2.12, 1.075), (-2.715, 1.135), (-2.714, 1.09), (-2.14, 1.035)],
                    0.89 * sd - 0.022, 0.89 * sd + 0.022, "accent")

    if style != 1:
        # --- Svítící prvky ---
        for sd in (-1.0, 1.0):
            p.box(-0.45, 0.093, 0.975 * sd, 0.9, 0.022, 0.028, "glow")
            p.box(-2.5, 0.68, 0.89 * sd, 0.03, 0.16, 0.042, "glow")

    p.box(-2.27, 0.27, 0.0, 0.05, 0.1, 0.16, "glow")
    if style == 1:
        body_retro(p)
    elif style == 2:
        body_arrow(p)
    elif style == 3:
        body_proto(p)
    return p.finish(name)


def body_retro(p):
    """Doutníková formule 60. let: otevřený kokpit, oblouk, chromované svody, jen malá křidélka."""
    for sd in (-1.0, 1.0):
        p.solid([section(x, 0.34, w, h, 0.43 * sd, n=2.0, nb=2.0)
                 for x, w, h in ((0.55, 0.04, 0.05), (0.2, 0.11, 0.13), (-0.8, 0.11, 0.13), (-1.2, 0.04, 0.05))],
                "paint")
        for k in range(4):  # svody z motoru do výfuku
            x = -0.75 - k * 0.22
            p.tube([(x, 0.55, 0.16 * sd), (x - 0.12, 0.52, 0.4 * sd), (-1.75, 0.4, 0.45 * sd)], 0.028, "metal", 6)
        p.wing(2.72, 0.2, 2.45, 0.24, 0.035, 0.12 * sd, 0.72 * sd, "second", 3)
        p.tube([(-0.15, 0.6, 0.2 * sd), (-0.2, 1.0, 0.13 * sd), (-0.22, 1.05, 0.0)], 0.03, "metal", 8)
        p.box(-2.36, 0.62, 0.3 * sd, 0.05, 0.09, 0.09, "glow")
    p.wing(-2.05, 0.62, -2.42, 0.74, 0.05, -0.42, 0.42, "paint", 4)
    p.solid([section(x, 0.62, r, r, n=2.0, nb=2.0) for x, r in ((-2.0, 0.1), (-2.2, 0.085), (-2.3, 0.02))],
            "metal")


def body_arrow(p):
    """Šíp: žraločí ploutev až k zadnímu křídlu, dvoupatrové křídlo a hroty před koly."""
    p.plate([(-0.35, 0.95), (-2.45, 0.55), (-2.62, 1.22), (-2.05, 1.3)], -0.012, 0.012, "paint")
    p.plate([(-1.9, 1.26), (-2.6, 1.19), (-2.62, 1.23), (-2.05, 1.31)], -0.02, 0.02, "accent")
    p.wing(-2.15, 0.82, -2.55, 0.9, 0.05, -0.87, 0.87, "second", 5, 0.02)
    p.wing(-2.35, 1.08, -2.82, 1.26, 0.06, -0.95, 0.95, "paint", 6, 0.04)
    for sd in (-1.0, 1.0):
        p.plate([(-2.05, 0.72), (-2.9, 1.34), (-2.75, 0.62), (-2.25, 0.52)],
                0.96 * sd - 0.016, 0.96 * sd + 0.016, "paint")
        p.tube([(1.05, 0.2, 0.45 * sd), (2.05, 0.12, 0.66 * sd), (2.75, 0.1, 0.96 * sd)], 0.06, "accent", 6, 0.01)


def body_proto(p):
    """Prototyp: uzavřená skleněná kabina, blatníky nad koly, široká příď a vysoké křídlo."""
    p.solid([section(x, y, w, h, n=2.0, nb=2.0) for x, y, w, h in
             ((1.3, 0.55, 0.03, 0.02), (0.9, 0.66, 0.22, 0.12), (0.35, 0.73, 0.3, 0.2),
              (-0.15, 0.76, 0.26, 0.18), (-0.55, 0.78, 0.12, 0.1))], "glass")
    p.tube([(1.3, 0.56, 0.0), (0.9, 0.79, 0.0), (0.35, 0.935, 0.0), (-0.15, 0.945, 0.0), (-0.55, 0.885, 0.0)],
           0.022, "accent", 6)
    for sd in (-1.0, 1.0):
        for cx, top, hw in ((1.4, 0.73, 0.21), (-1.45, 0.77, 0.24)):
            arc = [(cx + 0.55, 0.42), (cx + 0.36, top - 0.04), (cx, top + 0.07), (cx - 0.36, top - 0.02),
                   (cx - 0.56, 0.48)]
            rings = [[(x, y, (0.94 - hw) * sd), (x, y + 0.05, (0.94 - hw) * sd),
                      (x, y + 0.035, (0.94 + hw) * sd), (x, y - 0.015, (0.94 + hw) * sd)] for x, y in arc]
            p.solid(rings, lambda i, j: "second" if j == 1 else "paint")
            p.tube([(cx + 0.3, 0.3, 0.45 * sd), (cx, top + 0.05, (0.94 - hw) * sd)], 0.03, "carbon", 4)
        p.solid([section(x, y, 0.2, h, 0.66 * sd, n=4.0) for x, y, h in ((0.85, 0.28, 0.1), (-0.85, 0.28, 0.12))],
                "paint_dark")
        p.plate([(-2.2, 0.5), (-2.75, 1.2), (-2.45, 1.22), (-2.05, 0.55)], 0.5 * sd - 0.015, 0.5 * sd + 0.015,
                "carbon")
    p.wing(3.0, 0.1, 2.4, 0.18, 0.05, -0.98, 0.98, "paint", 8, 0.0, 0.3)
    p.wing(-2.35, 1.18, -2.8, 1.28, 0.06, -1.0, 1.0, "second", 6, 0.03)


def build_wheel(name, radius, width):
    """Kolo s osou podél Z, vnější strana +Z (hra ho na druhé straně otočí o 180°)."""
    p = Part()
    h = width / 2
    n = 32

    def lathe(profile, m, closed_loop=True):
        rings = [[(r * math.cos(k * math.tau / n), r * math.sin(k * math.tau / n), z) for r, z in profile]
                 for k in range(n)]
        rings.append(rings[0])
        # Uzavřený profil otočený kolem osy; víčka nejsou potřeba.
        p.solid(rings, m if not callable(m) else m, closed=closed_loop, caps=False)

    r = radius
    tyre = [(r * 0.68, -h * 0.9), (r * 0.82, -h), (r * 0.94, -h * 0.96), (r * 0.99, -h * 0.8), (r, -h * 0.55),
            (r, h * 0.55), (r * 0.99, h * 0.8), (r * 0.94, h * 0.96), (r * 0.82, h), (r * 0.68, h * 0.9),
            (r * 0.66, h * 0.5), (r * 0.66, -h * 0.5)]
    lathe(tyre, "tyre")
    lathe([(r * 0.855, h * 0.99), (r * 0.855, h + 0.006), (r * 0.775, h + 0.006), (r * 0.775, h * 0.99)], "band")
    lathe([(r * 0.69, -h * 0.85), (r * 0.69, h * 0.93), (r * 0.645, h * 0.93), (r * 0.62, h * 0.35),
           (r * 0.62, -h * 0.85)], "rim")
    # Brzdový kotouč a náboj.
    p.tube([(0, 0, -h * 0.25), (0, 0, -h * 0.1)], r * 0.5, "disc", 24)
    p.tube([(0, 0, -h * 0.1), (0, 0, h * 0.72)], r * 0.16, "rim", 16)
    p.tube([(0, 0, h * 0.72), (0, 0, h * 0.98)], r * 0.11, "accent", 6)
    # Pět zdvojených paprsků, od náboje k ráfku mírně ven.
    for k in range(5):
        a = k * math.tau / 5
        for split in (-0.2, 0.2):
            r0, r1 = r * 0.12, r * 0.645
            p0 = (r0 * math.cos(a + split * 0.5), r0 * math.sin(a + split * 0.5), h * 0.68)
            p1 = (r1 * math.cos(a + split), r1 * math.sin(a + split), h * 0.86)
            p.tube([p0, p1], r * 0.052, "rim", 4, r * 0.038)
    return p.finish(name)


def render(objs):
    body, front, rear = objs
    copies = []
    for src, x, y, z in ((front, 1.4, 0.34, 0.93), (rear, -1.45, 0.36, 0.95)):
        for side in (1.0, -1.0):
            c = src.copy()
            bpy.context.collection.objects.link(c)
            c.location = V(x, y, z * side)
            c.rotation_euler = (0.0, 0.0, 0.0 if side > 0 else math.pi)
            copies.append(c)
    front.hide_render = rear.hide_render = True
    scene = bpy.context.scene
    bpy.ops.mesh.primitive_plane_add(size=60)
    ground = bpy.context.object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.18, 0.18, 0.2, 1)
    ground.data.materials.append(gm)
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.35, 0.4, 0.5, 1)
    bg.inputs["Strength"].default_value = 0.9
    for rot, power in (((50, 10, 30), 3.0), ((60, 0, 210), 1.2)):
        light = bpy.data.lights.new("sun", "SUN")
        light.energy = power
        ob = bpy.data.objects.new("sun", light)
        ob.rotation_euler = [math.radians(v) for v in rot]
        scene.collection.objects.link(ob)
    cam = bpy.data.cameras.new("cam")
    cam.lens = 70
    co = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(co)
    scene.camera = co
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1200, 750
    target = V(0.1, 0.4, 0.0)
    views = {"front": (7.5, 3.2, 6.0), "rear": (-8.0, 3.4, 5.5), "side": (0.1, 0.9, 11.5), "top": (0.1, 12.5, 0.01)}
    os.makedirs(os.path.join(ROOT, "shots"), exist_ok=True)
    for name, pos in views.items():
        co.location = V(*pos)
        co.rotation_euler = (target - co.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(ROOT, "shots", "blender_%s.png" % name)
        bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = (build_body(), build_wheel("wheel_front", 0.34, 0.34), build_wheel("wheel_rear", 0.36, 0.4))
    extra = [build_body(i, "body_%d" % i) for i in (1, 2, 3)]
    for ob in list(objs) + extra:
        print("TRIS", ob.name, sum(len(f.vertices) - 2 for f in ob.data.polygons))
    out = os.path.join(ROOT, "resources", "models")
    os.makedirs(out, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, "formula.glb"), export_format="GLB", export_yup=True,
                              export_animations=False)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "tools", "blender", "formula.blend"), compress=True)
    if "--render" in ARGS:
        for ob in extra:
            ob.hide_render = True
        render(objs)
        for ob in extra:  # náhled ostatních karoserií
            objs[0].hide_render = True
            ob.hide_render = False
            bpy.context.scene.camera.location = V(7.5, 3.2, 6.0)
            bpy.context.scene.camera.rotation_euler = (V(0.1, 0.4, 0.0) - V(7.5, 3.2, 6.0)).to_track_quat(
                "-Z", "Y").to_euler()
            bpy.context.scene.render.filepath = os.path.join(ROOT, "shots", "blender_%s.png" % ob.name)
            bpy.ops.render.render(write_still=True)
            ob.hide_render = True


if __name__ == "__main__":
    main()
