# Objekty u trati pro Canyon (balvany, kaktusy, sloup vedení). Spuštění (z kořene projektu):
#   blender --background --python tools/blender/make_canyon.py -- [--render]
# Výstup: resources/models/canyon.glb a s --render náhled shots/blender_canyon.png.
# Balvany mají šířku i výšku 1 m (hra je roztáhne), kaktusy výšku 4 m. Osy jako v Godotu.
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh
import bpy
from make_formula import ARGS, COLORS, ROOT, V, Part

COLORS.update({
    "rock_dark": (0.16, 0.03, 0.012, 0.0, 0.9),
    "rock_mid": (0.42, 0.09, 0.02, 0.0, 0.9),
    "rock_light": (0.75, 0.28, 0.05, 0.0, 0.9),
    "cactus": (0.02, 0.12, 0.022, 0.0, 0.8),
    "cactus_light": (0.05, 0.23, 0.04, 0.0, 0.8),
    "flower": (0.8, 0.05, 0.18, 0.0, 0.6),
    "wood": (0.075, 0.035, 0.018, 0.0, 0.9),
    "insulator": (0.3, 0.45, 0.5, 0.2, 0.3),
})


def stone(p, rnd, cx, cy, cz, rx, ry, rz, subdiv):
    """Hranatý kámen: zdeformovaná ikosféra s uříznutým spodkem; barva podle výšky (vrstvy)."""
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
    # Několik náhodných rovin "odštípne" ploché stěny.
    cuts = []
    for _ in range(7):
        a, b = rnd.uniform(0, math.tau), rnd.uniform(-0.2, 1.2)
        cuts.append(((math.cos(a) * math.cos(b), math.sin(b), math.sin(a) * math.cos(b)), rnd.uniform(0.62, 0.85)))
    verts = {}
    for v in tmp.verts:
        x, y, z = v.co.x, v.co.z, v.co.y
        k = rnd.uniform(0.85, 1.15)
        x, y, z = x * k, y * k, z * k
        for n, d in cuts:
            over = x * n[0] + y * n[1] + z * n[2] - d
            if over > 0:
                x, y, z = x - n[0] * over, y - n[1] * over, z - n[2] * over
        y = max(y, -0.45)
        verts[v.index] = p.bm.verts.new(V(cx + x * rx, cy + y * ry, cz + z * rz))
    faces = []
    for f in tmp.faces:
        face = p.bm.faces.new([verts[v.index] for v in f.verts])
        h = sum(v.co.z for v in face.verts) / len(face.verts)  # Blender Z = výška
        t = (h - cy) / ry + rnd.uniform(-0.12, 0.12)
        face.material_index = p.slot("rock_dark" if t < -0.1 else "rock_mid" if t < 0.45 else "rock_light")
        faces.append(face)
    tmp.free()
    bmesh.ops.recalc_face_normals(p.bm, faces=faces)


def boulder(index):
    """Balvan 1 x 1 x 1 m (počátek na zemi) s menšími úlomky kolem paty."""
    rnd = random.Random(31 + index)
    p = Part()
    stone(p, rnd, 0.0, 0.32, 0.0, 0.5, 0.72, 0.46, 2)
    if index == 1:
        stone(p, rnd, 0.22, 0.16, 0.2, 0.32, 0.4, 0.3, 2)
    if index == 2:
        stone(p, rnd, -0.04, 0.78, 0.02, 0.32, 0.26, 0.3, 1)
    for _ in range(3):
        a = rnd.uniform(0, math.tau)
        r = rnd.uniform(0.09, 0.16)
        stone(p, rnd, math.cos(a) * 0.55, r * 0.35, math.sin(a) * 0.52, r, r * 0.9, r, 1)
    return p.finish("boulder_%d" % index, 1.0)


def column(p, pts, radii, m_dark, m_light, sides=8):
    """Žebrovaný stonek se zaoblenou špičkou."""
    rings = []
    for i, (pt, r) in enumerate(zip(pts, radii)):
        px, py, pz = pt
        nx, ny, nz = pts[min(i + 1, len(pts) - 1)]
        qx, qy, qz = pts[max(i - 1, 0)]
        d = V(nx - qx, ny - qy, nz - qz).normalized()
        side = d.cross(V(0, 0, 1) if abs(d.dot(V(0, 0, 1))) < 0.9 else V(1, 0, 0)).normalized()
        up = d.cross(side)
        ring = []
        for k in range(sides * 2):
            a = math.tau * k / (sides * 2)
            rr = r * (1.0 if k % 2 == 0 else 0.78)
            off = (side * math.cos(a) + up * math.sin(a)) * rr
            ring.append((px + off.x, py + off.z, pz - off.y))
        rings.append(ring)
    p.solid(rings, lambda i, j: m_light if j % 2 == 0 else m_dark)


def cactus(index):
    """Saguaro vysoké 4 m, různý počet ramen."""
    p = Part()
    column(p, [(0, 0, 0), (0, 1.2, 0), (0, 2.6, 0), (0, 3.5, 0), (0, 3.86, 0), (0, 4.0, 0)],
           [0.27, 0.31, 0.3, 0.27, 0.17, 0.04], "cactus", "cactus_light", 6)
    arms = [[(1, 1.5, 3.1), (-1, 2.0, 3.3)], [(1, 2.1, 3.6)], [(-1, 1.3, 2.5), (1, 2.3, 3.2)]][index]
    for sd, y0, top in arms:
        column(p, [(0.1 * sd, y0, 0), (0.55 * sd, y0 + 0.02, 0), (0.8 * sd, y0 + 0.25, 0), (0.85 * sd, y0 + 0.65, 0),
                   (0.85 * sd, top - 0.18, 0), (0.85 * sd, top, 0)],
               [0.17, 0.19, 0.2, 0.19, 0.14, 0.03], "cactus", "cactus_light", 4)
    if index != 1:
        p.tube([(0, 3.98, 0), (0, 4.12, 0)], 0.09, "flower", 6, 0.14)
    return p.finish("cactus_%d" % index, 25.0)


def pole():
    """Dřevěný sloup vedení 11 m s dvěma příčníky (přes Z) a izolátory."""
    p = Part()
    p.tube([(0, 0, 0), (0, 11.0, 0)], 0.2, "wood", 7, 0.13)
    for y, half in ((10.4, 1.7), (9.5, 1.3)):
        p.box(0.0, y, 0.0, 0.14, 0.18, half * 2, "wood")
        for z in (-half + 0.15, -half * 0.5, half * 0.5, half - 0.15):
            p.tube([(0, y + 0.09, z), (0, y + 0.34, z)], 0.07, "insulator", 6, 0.045)
        for sd in (-1, 1):
            p.tube([(0, y - 0.8, 0), (0, y - 0.08, half * 0.6 * sd)], 0.045, "wood", 4)
    p.tube([(0, 8.0, 0.3), (0, 8.8, 0.3)], 0.22, "insulator", 8)  # transformátor
    return p.finish("pole", 35.0)


def render(objs):
    for i, o in enumerate(objs[:3]):
        o.location = V(-7 + i * 3.6, 0, 2.5)
        o.scale = (3.0, 3.0, 2.6)
    for i, o in enumerate(objs[3:6]):
        o.location = V(-4 + i * 3.2, 0, -1.5)
    objs[6].location = V(8.0, 0, -1.5)
    scene = bpy.context.scene
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.5, 0.55, 0.65, 1)
    light = bpy.data.lights.new("sun", "SUN")
    light.energy = 3.0
    ob = bpy.data.objects.new("sun", light)
    ob.rotation_euler = (math.radians(50), 0, math.radians(40))
    scene.collection.objects.link(ob)
    cam = bpy.data.cameras.new("cam")
    cam.lens = 50
    co = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(co)
    scene.camera = co
    co.location = V(2, 8, 24)
    co.rotation_euler = (V(0.5, 3.5, 0) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1500, 800
    scene.render.filepath = os.path.join(ROOT, "shots", "blender_canyon.png")
    bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = [boulder(i) for i in range(3)] + [cactus(i) for i in range(3)] + [pole()]
    for ob in objs:
        print("TRIS", ob.name, sum(len(f.vertices) - 2 for f in ob.data.polygons))
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "resources", "models", "canyon.glb"), export_format="GLB",
                              export_yup=True, export_animations=False)
    if "--render" in ARGS:
        render(objs)


if __name__ == "__main__":
    main()
