# Startovní brána a tribuna pro Apex Blitz. Spuštění (z kořene projektu):
#   blender --background --python tools/blender/make_track.py -- [--render]
# Výstup: resources/models/track.glb (uzly gate_pillar, gate_beam, gate_sign, gate_lights, stand)
# a s --render náhled shots/blender_track.png. Osy jako v Godotu (+Y nahoru).
# Hra přebarví plochy podle jména materiálu a slije je do meshe trati (WorldView3D._add_model).
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from make_formula import ARGS, COLORS, ROOT, V, Part

# Náhledové barvy; ve hře je určuje world_view_3d.gd.
COLORS.update({
    "steel": (0.12, 0.13, 0.16, 0.4, 0.5),
    "steel_dark": (0.02, 0.022, 0.03, 0.3, 0.6),
    "concrete": (0.42, 0.4, 0.38, 0.0, 0.85),
    "concrete_dark": (0.16, 0.15, 0.15, 0.0, 0.85),
    "trim": (0.6, 0.02, 0.02, 0.1, 0.4),
    "seat_a": (0.7, 0.08, 0.06, 0.0, 0.6),
    "seat_b": (0.8, 0.4, 0.05, 0.0, 0.6),
    "ad_a": (0.02, 0.15, 0.6, 0.0, 0.5),
    "ad_b": (0.7, 0.45, 0.01, 0.0, 0.5),
    "concrete_light": (0.62, 0.6, 0.56, 0.0, 0.85),
    "white": (0.85, 0.85, 0.85, 0.0, 0.5),
    "lamp": (1.0, 0.85, 0.5, 0.0, 0.5),
})

# Musí souhlasit s konstantami STAND_* ve world_view_3d.gd.
ROWS, DEPTH, RISE, WIDTH = 6, 1.9, 1.25, 36.0
GATE_H = 7.0  # výška spodku trámu = GATE_H - 1.2


def beam(p, a, b, r, m, sides=4):
    p.tube([a, b], r, m, sides)


def pillar():
    """Příhradová věž brány na betonové patce; čelo (+Z) má desku pro neonový pruh."""
    p = Part()
    top = GATE_H + 0.6
    p.solid([[(x * s, y, z * s) for x, z in ((1, 1), (1, -1), (-1, -1), (-1, 1))]
             for y, s in ((0.0, 1.35), (0.55, 1.3), (1.0, 1.0))], "concrete_dark")
    c = 0.68
    corners = ((c, c), (c, -c), (-c, -c), (-c, c))
    for x, z in corners:
        p.box(x, (1.0 + top) / 2, z, 0.24, top - 1.0, 0.24, "steel")
    bays = 5
    step = (top - 1.0) / bays
    for k in range(bays):
        y0, y1 = 1.0 + k * step, 1.0 + (k + 1) * step
        for i in range(4):
            (x0, z0), (x1, z1) = corners[i], corners[(i + 1) % 4]
            a = (x0, z0, x1, z1) if k % 2 == 0 else (x1, z1, x0, z0)  # cik-cak
            beam(p, (a[0], y0, a[1]), (a[2], y1, a[3]), 0.065, "steel")
            beam(p, (x0, y1, z0), (x1, y1, z1), 0.07, "steel")
    p.box(0.0, GATE_H / 2 + 0.5, 0.74, 0.7, GATE_H - 1.0, 0.1, "steel_dark")
    p.box(0.0, top + 0.12, 0.0, 1.85, 0.24, 1.85, "trim")
    p.tube([(0, top + 0.24, 0), (0, top + 0.7, 0)], 0.09, "steel_dark", 6)
    p.box(0.0, top + 0.82, 0.0, 0.4, 0.28, 0.4, "lamp")
    return p.finish("gate_pillar", 30.0)


def beam_segment(rail=True, name="gate_beam"):
    """2 m trámu kolem počátku; y je relativně k GATE_H. Hra segmenty skládá a roztáhne na šířku."""
    p = Part()
    lo, hi, d = -1.2, 0.6, 0.72
    for y in (lo + 0.11, hi - 0.11):
        for z in (-d, d):
            p.box(0.0, y, z, 2.0, 0.22, 0.2, "trim")
    for z in (-d, d):
        beam(p, (-1.0, lo + 0.2, z), (-1.0, hi - 0.2, z), 0.07, "steel")
        beam(p, (-1.0, lo + 0.2, z), (0.0, hi - 0.2, z), 0.06, "steel")
        beam(p, (0.0, hi - 0.2, z), (1.0, lo + 0.2, z), 0.06, "steel")
    for y in (lo + 0.11, hi - 0.11):
        beam(p, (-1.0, y, -d), (-1.0, y, d), 0.06, "steel")
    if rail:  # spodní lišta šachovnicového praporu a její závěs
        p.box(0.0, -3.08, 0.9, 2.0, 0.14, 0.14, "steel_dark")
        beam(p, (-1.0, -3.05, 0.86), (-1.0, lo, 0.82), 0.035, "steel_dark")
    return p.finish(name, 30.0)


def sign():
    """Rám nápisu START/CÍL (střed panelu v počátku), stojí na trámu."""
    p = Part()
    w, h = 8.0, 1.6
    cut = 0.7
    face = [(-w + cut, -h), (w - cut, -h), (w, -h + cut), (w, h - cut), (w - cut, h), (-w + cut, h),
            (-w, h - cut), (-w, -h + cut)]
    p.plate(face, -0.25, 0.22, "steel_dark")
    for i in range(len(face)):
        a, b = face[i], face[(i + 1) % len(face)]
        beam(p, (a[0], a[1], 0.22), (b[0], b[1], 0.22), 0.11, "trim", 6)
    for x in (-5.5, 5.5):
        p.box(x, -h - 0.3, 0.0, 0.35, 0.7, 0.35, "steel")
        beam(p, (x - 0.9, -h - 0.6, 0.0), (x, -h + 0.05, 0.0), 0.08, "steel")
        beam(p, (x + 0.9, -h - 0.6, 0.0), (x, -h + 0.05, 0.0), 0.08, "steel")
    return p.finish("gate_sign", 30.0)


def lights():
    """Pouzdro semaforu se stříškami; lampy (koule r 0,72 v z = 1,15) kreslí hra."""
    p = Part()
    face = [(-4.4, -1.0), (-4.15, -1.28), (4.15, -1.28), (4.4, -1.0), (4.4, 0.45), (4.15, 0.68),
            (-4.15, 0.68), (-4.4, 0.45)]
    p.plate(face, 0.75, 1.12, "steel_dark")
    for k in range(4):
        cx = (k - 1.5) * 2.0
        rings = []
        for j in range(9):
            a = math.radians(15 + j * 18.75)
            c, s = math.cos(a), math.sin(a)
            rings.append([(cx + c * r, -0.3 + s * r, z) for r, z in ((0.82, 1.1), (0.95, 1.1), (0.95, 1.6),
                                                                     (0.82, 1.6))])
        p.solid(rings, "steel")
    return p.finish("gate_lights", 30.0)


def stand():
    """Tribuna: počátek uprostřed přední řady na zemi, -Z míří k trati."""
    p = Part()
    half = WIDTH / 2
    sect = 4
    sw = WIDTH / sect
    aisle = 1.5

    def side_slab(x0, x1, pts, m):
        p.solid([[(x0, y, z) for z, y in pts], [(x1, y, z) for z, y in pts]], m)

    # Stupně (betonové schody po celé šířce) z bočního profilu.
    prof = [(-DEPTH / 2, 0.0)]
    for r in range(ROWS):
        prof += [((r - 0.5) * DEPTH, RISE * (r + 1)), ((r + 0.5) * DEPTH, RISE * (r + 1))]
    prof.append(((ROWS - 0.5) * DEPTH, 0.0))
    side_slab(-half, half, prof, "concrete")
    # Sedačky po sekcích: lavice s opěradlem, barvy se střídají; mezi sekcemi schody.
    for r in range(ROWS):
        y = RISE * (r + 1)
        z = r * DEPTH
        for q in range(sect):
            x0 = -half + q * sw + aisle / 2
            x1 = x0 + sw - aisle
            m = "seat_a" if (q + r) % 2 == 0 else "seat_b"
            p.box((x0 + x1) / 2, y + 0.16, z + 0.42, x1 - x0, 0.14, 0.5, m)
            p.box((x0 + x1) / 2, y + 0.48, z + 0.74, x1 - x0, 0.5, 0.1, m)
    for q in range(sect + 1):
        x = -half + q * sw
        w = aisle if 0 < q < sect else aisle / 2
        xc = max(-half + w / 2, min(half - w / 2, x))
        for r in range(ROWS):
            p.box(xc, RISE * (r + 0.5) + 0.02, (r - 0.5) * DEPTH - 0.3, w - 0.3, RISE, 0.6, "concrete_dark")
    # Boční štíty kopírují sklon.
    back = (ROWS - 0.5) * DEPTH
    wall = [(-1.05, 0.0), (-1.05, RISE + 0.9), (back, RISE * ROWS + 1.6), (back, 0.0)]
    for x in (-half - 0.3, half):
        side_slab(x, x + 0.3, wall, "concrete_dark")
    # Zadní stěna s žebry a barevným pásem.
    top = RISE * ROWS + 3.4
    p.box(0.0, top / 2, back + 0.25, WIDTH + 0.6, top, 0.5, "concrete_dark")
    p.box(0.0, top - 0.5, back + 0.52, WIDTH + 0.7, 0.7, 0.08, "trim")
    for q in range(9):
        x = -half + q * WIDTH / 8
        side_slab(x - 0.2, x + 0.2, [(back + 0.45, 0.0), (back + 1.9, 0.0), (back + 0.45, top - 1.2)], "concrete")
    # Konzolová střecha: stoupá k trati, nesou ji sloupy a příhradové nosníky.
    y_back, y_front = RISE * ROWS + 4.3, RISE * ROWS + 5.4
    z_back, z_front = back + 1.2, -0.9
    side_slab(-half - 1.2, half + 1.2,
              [(z_back, y_back), (z_front, y_front), (z_front, y_front + 0.22), (z_back, y_back + 0.35)], "steel")
    side_slab(-half - 1.25, half + 1.25,
              [(z_front, y_front - 0.45), (z_front - 0.22, y_front - 0.45), (z_front - 0.22, y_front + 0.4),
               (z_front, y_front + 0.4)], "trim")
    p.box(0.0, y_front - 0.55, z_front + 0.3, WIDTH - 2.0, 0.2, 0.3, "lamp")

    def under(z):
        return y_back + (y_front - y_back) * (z_back - z) / (z_back - z_front)

    for q in range(5):
        x = -half + 0.2 + q * (WIDTH - 0.4) / 4
        p.box(x, y_back / 2, back + 0.75, 0.42, y_back, 0.42, "steel_dark")
        zs = [back + 0.75, back * 0.66, back * 0.33, 0.3]
        lo = [under(zs[0]) - 2.0, under(zs[1]) - 1.2, under(zs[2]) - 0.7, under(zs[3]) - 0.25]
        for i in range(3):
            beam(p, (x, lo[i], zs[i]), (x, lo[i + 1], zs[i + 1]), 0.11, "steel_dark")
            beam(p, (x, lo[i], zs[i]), (x, under(zs[i + 1]) - 0.05, zs[i + 1]), 0.07, "steel_dark")
    # Reklamní panely a zábradlí před první řadou.
    for q in range(sect * 2):
        w = WIDTH / (sect * 2)
        p.box(-half + (q + 0.5) * w, 0.6, -1.2, w - 0.12, 1.1, 0.14, ("ad_a", "white", "ad_b")[q % 3])
    for q in range(13):
        x = -half + q * WIDTH / 12
        beam(p, (x, 0.0, -1.0), (x, RISE + 1.0, -1.0), 0.05, "steel")
    beam(p, (-half, RISE + 1.0, -1.0), (half, RISE + 1.0, -1.0), 0.06, "steel", 6)
    # Vlajky na zadní hraně střechy.
    for q in range(5):
        x = -half + 1.0 + q * (WIDTH - 2.0) / 4
        beam(p, (x, y_back + 0.2, z_back - 0.3), (x, y_back + 2.8, z_back - 0.3), 0.07, "steel_dark")
        p.plate([(x, y_back + 2.8), (x + 1.9, y_back + 2.45), (x, y_back + 1.8)], z_back - 0.33, z_back - 0.27,
                "seat_a" if q % 2 == 0 else "ad_a")
    return p.finish("stand", 30.0)


def render(objs):
    """Náhled: brána poskládaná jako ve hře a vedle ní tribuna."""
    pil, seg, sgn, lgt, std = objs[:5]
    span, n = 26.0, 13

    def put(src, x, y, z):
        c = src.copy()
        bpy.context.collection.objects.link(c)
        c.location = V(x, y, z)

    for s in (-1, 1):
        put(pil, s * span / 2, 0, 0)
    for i in range(n):
        put(seg, -span / 2 + (i + 0.5) * span / n, GATE_H, 0)
    put(sgn, 0, GATE_H + 2.6, 0)
    put(lgt, 0, GATE_H, 0)
    put(std, 36, 0, 0)
    for o in objs:
        o.hide_render = True
    std2 = bpy.context.scene
    # Tribuna je čelem k -Z, pro náhled ji otočíme k přední kameře.
    for o in bpy.context.collection.objects:
        if o.name.startswith("stand."):
            o.rotation_euler.z = math.pi
    world = bpy.data.worlds.new("w")
    std2.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.35, 0.45, 0.62, 1)
    for rot, power in (((48, 0, 35), 3.2), ((60, 0, 210), 1.0)):
        light = bpy.data.lights.new("sun", "SUN")
        light.energy = power
        ob = bpy.data.objects.new("sun", light)
        ob.rotation_euler = [math.radians(v) for v in rot]
        std2.collection.objects.link(ob)
    cam = bpy.data.cameras.new("cam")
    cam.lens = 45
    co = bpy.data.objects.new("cam", cam)
    std2.collection.objects.link(co)
    std2.camera = co
    co.location = V(30, 14, 56)
    co.rotation_euler = (V(17, 4, 0) - co.location).to_track_quat("-Z", "Y").to_euler()
    std2.render.engine = "BLENDER_EEVEE"
    std2.render.resolution_x, std2.render.resolution_y = 1600, 800
    std2.render.filepath = os.path.join(ROOT, "shots", "blender_track.png")
    bpy.ops.render.render(write_still=True)


def tunnel_portal():
    """Čelo tunelu: klenáky, klíč, opěrné pilíře a atika. Vnitřní poloosa 10 m, výška 8,5 m
    (hra roztáhne X na šířku trati), +Z míří ven z tunelu."""
    p = Part()
    n = 15
    for k in range(n):
        a0, a1 = math.pi * k / n, math.pi * (k + 1) / n
        front = 0.9 if k % 2 == 0 else 0.65

        def quad(a):
            c, s = math.cos(a), math.sin(a)
            return [(c * 10.0, s * 8.5, front), (c * 11.7, s * 10.3, front),
                    (c * 11.7, s * 10.3, -0.3), (c * 10.0, s * 8.5, -0.3)]

        p.solid([quad(a0 + 0.008), quad(a1 - 0.008)], "concrete_light" if k % 2 == 0 else "concrete")
    p.plate([(-0.7, 8.4), (0.7, 8.4), (1.0, 10.9), (-1.0, 10.9)], -0.3, 1.15, "trim")
    p.box(0, 9.6, 1.2, 0.5, 0.5, 0.12, "lamp")
    for sd in (-1, 1):
        x = sd * 12.3
        p.box(x, 0.5, 0.45, 2.5, 1.0, 2.1, "concrete_dark")
        p.plate([(x - 1.0, 1.0), (x + 1.0, 1.0), (x + 0.75, 9.6), (x - 0.75, 9.6)], -0.4, 1.1, "concrete")
        p.box(x, 9.85, 0.35, 2.1, 0.5, 1.9, "concrete_light")
        p.box(x, 10.3, 0.35, 1.4, 0.4, 1.3, "concrete_dark")
        p.box(x, 10.68, 0.35, 0.55, 0.36, 0.55, "lamp")
        for i in range(6):  # výstražné pruhy
            p.box(x, 1.45 + i * 0.5, 1.12, 1.5, 0.5, 0.08, "trim" if i % 2 == 0 else "white")
        p.box(x, 6.3, 1.1, 0.26, 3.4, 0.1, "lamp")
    p.box(0, 11.05, 0.2, 23.0, 0.45, 1.2, "concrete_dark")
    p.box(0, 11.4, 0.2, 23.4, 0.28, 1.5, "concrete_light")
    for i in range(-5, 6):
        p.box(i * 2.0, 10.66, 0.55, 0.5, 0.36, 0.5, "concrete")
    return p.finish("tunnel_portal", 30.0)


def octagon(y, hx, hz, cut=0.3):
    cx, cz = hx * (1 - cut), hz * (1 - cut)
    return [(x, y, z) for x, z in ((hx, -cz), (hx, cz), (cx, hz), (-cx, hz),
                                    (-hx, cz), (-hx, -cz), (-cx, -hz), (cx, -hz))]


def pier_shaft():
    """Dřík pilíře výšky 1 m (hra roztáhne v Y); X = podél trati."""
    p = Part()
    p.solid([octagon(0.0, 1.25, 1.05), octagon(1.0, 1.0, 0.85)], "concrete")
    for sd in (-1, 1):  # svislé drážky
        p.solid([[(x, 0.0, sd * z) for x, z in ((-0.3, 0.9), (0.3, 0.9), (0.3, 1.09), (-0.3, 1.09))],
                 [(x, 1.0, sd * z) for x, z in ((-0.24, 0.72), (0.24, 0.72), (0.24, 0.89), (-0.24, 0.89))]],
                "concrete_dark")
    return p.finish("pier_shaft", 30.0)


def pier_cap():
    """Hlavice pod mostovkou; horní plocha v y = 0."""
    p = Part()
    p.solid([octagon(-1.1, 1.05, 0.9), octagon(-0.4, 1.55, 1.38), octagon(0.0, 1.55, 1.38)],
            lambda i, j: "concrete_light" if i == 1 else "concrete")
    p.box(0, -1.16, 0, 2.3, 0.14, 2.0, "concrete_dark")
    return p.finish("pier_cap", 30.0)


def pier_base():
    """Patka pilíře; spodní plocha v y = 0."""
    p = Part()
    p.solid([octagon(0.0, 1.9, 1.65), octagon(0.45, 1.85, 1.6), octagon(0.95, 1.3, 1.1)], "concrete_dark")
    return p.finish("pier_base", 30.0)


def pier_beam():
    """Příčník mezi pilíři: délka 1 m podél Z (hra roztáhne), horní plocha v y = 0."""
    p = Part()
    p.box(0, -0.45, 0, 1.3, 0.9, 1.0, "concrete")
    p.box(0, -0.98, 0, 0.9, 0.16, 1.0, "concrete_dark")
    return p.finish("pier_beam", 30.0)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = (pillar(), beam_segment(), sign(), lights(), stand(), beam_segment(False, "truss"),
            tunnel_portal(), pier_shaft(), pier_cap(), pier_base(), pier_beam())
    for ob in objs:
        print("TRIS", ob.name, sum(len(f.vertices) - 2 for f in ob.data.polygons))
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "resources", "models", "track.glb"), export_format="GLB",
                              export_yup=True, export_animations=False)
    if "--render" in ARGS:
        render(objs)


if __name__ == "__main__":
    main()
