class_name SeaLife3D
extends Node3D
## Živé podmoří: hejna rybek kroužící u trati, bublinky stoupající z trhlin dna
## a velcí rejnoci plynoucí v dálce. Vše se pohybuje v _process (MultiMesh, pár stovek instancí).

const Comic3D := preload("res://scripts/view3d/comic_3d.gd")
const FISH_PER_SCHOOL := 9
const FISH_COLORS := [
	Color(1.0, 0.55, 0.15), Color(0.3, 0.65, 1.0), Color(1.0, 0.85, 0.2),
	Color(0.85, 0.9, 1.0), Color(1.0, 0.35, 0.5), Color(0.4, 0.95, 0.7),
]

var _t := 0.0
var _fish_mm: MultiMesh
var _schools: Array = []
var _bub_mm: MultiMesh
var _bubbles: Array = []
var _rays: Array = []
## Rybky těsně u vnější strany skla tubusu (plují podél trati sem a tam).
var _glass_mm: MultiMesh
var _glass_fish: Array = []
var _tube_c := PackedVector3Array()  # středy tubusu podél trati
var _tube_r := 26.0


## school_pts = středy hejn (m), vent_pts = místa, odkud stoupají bubliny (m),
## center/radius = střed a poloměr scény (m) pro dráhy rejnoků.
func setup(school_pts: Array, vent_pts: Array, center: Vector3, radius: float, rng_seed: int,
		tube_centers := PackedVector3Array(), tube_radius := 26.0) -> void:
	# Pohyb řeší _process (ne fyzikální tik), interpolace by jen hlásila varování.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	_build_fish(school_pts, rng)
	_build_bubbles(vent_pts, rng)
	_build_rays(center, radius, rng)
	_tube_c = tube_centers
	_tube_r = tube_radius
	if tube_centers.size() > 4:
		_build_glass_fish(rng)


static func _fish_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := Vector3(0, 0, 1)
	var x := Vector3(1, 0, 0)
	var body := Color(1, 1, 1)
	var belly := Color(0.8, 0.85, 0.9)
	var fin := Color(0.72, 0.72, 0.72)
	# Hlava míří k -Z, ocas k +Z.
	Scenery3D.obox(st, Vector3(0, -0.22, 0), z, x, 1.0, 0.44, 0.2, 0.75, belly, body)
	Scenery3D.obox(st, Vector3(0, -0.17, -0.6), z, x, 0.25, 0.34, 0.14, 0.5, body, body)
	Scenery3D.obox(st, Vector3(0, -0.3, 0.62), z, x, 0.35, 0.6, 0.04, 1.0, fin, fin)
	Scenery3D.obox(st, Vector3(0, 0.2, -0.05), z, x, 0.4, 0.25, 0.04, 0.4, fin, fin)
	return st.commit()


static func _ray_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := Vector3(0, 0, 1)
	var x := Vector3(1, 0, 0)
	var belly := Color(0.8, 0.88, 0.95)
	var back := Color(0.1, 0.16, 0.28)
	Scenery3D.obox(st, Vector3(0, -0.15, 0), z, x, 3.0, 0.5, 1.4, 0.6, belly, back)
	for sd: float in [-1.0, 1.0]:
		Scenery3D.obox(st, Vector3(sd * 1.6, -0.08, 0.15), z, x, 2.0, 0.14, 2.6, 0.5, belly, back)
		Scenery3D.obox(st, Vector3(sd * 0.55, -0.1, -1.7), z, x, 0.7, 0.2, 0.5, 0.5, belly, back)
	Scenery3D.obox(st, Vector3(0, -0.05, 1.5), z, x, 4.5, 0.08, 0.1, 0.3, back, back)
	return st.commit()


func _build_fish(pts: Array, rng: RandomNumberGenerator) -> void:
	var n := pts.size() * FISH_PER_SCHOOL
	_fish_mm = MultiMesh.new()
	_fish_mm.transform_format = MultiMesh.TRANSFORM_3D
	_fish_mm.use_colors = true
	_fish_mm.mesh = _fish_mesh()
	_fish_mm.instance_count = n
	var idx := 0
	for k in pts.size():
		var col: Color = FISH_COLORS[k % FISH_COLORS.size()]
		var s := {
			"c": pts[k], "r": rng.randf_range(12.0, 26.0), "w": rng.randf_range(0.35, 0.7),
			"y": rng.randf_range(2.5, 10.0), "dir": 1.0 if rng.randf() < 0.5 else -1.0,
			"a0": rng.randf() * TAU, "fish": [], "base": idx,
		}
		for j in FISH_PER_SCHOOL:
			s["fish"].append({"ph": rng.randf_range(-0.35, 0.35), "dr": rng.randf_range(-3.5, 3.5),
				"dy": rng.randf_range(-1.8, 1.8), "sc": rng.randf_range(1.6, 3.0)})
			_fish_mm.set_instance_color(idx, col.lerp(Color.WHITE, rng.randf_range(0.0, 0.25)))
			idx += 1
		_schools.append(s)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.3, 0.35)
	Comic3D.toon(mat, false)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _fish_mm
	mi.material_override = mat
	mi.extra_cull_margin = 400.0
	add_child(mi)


## Malá hejna těsně za sklem (vně tubusu): každá rybka má svůj úhel kolem tubusu,
## poloměr nad sklem a rychlost podél trati.
func _build_glass_fish(rng: RandomNumberGenerator) -> void:
	var groups := 12
	var per := 6
	_glass_mm = MultiMesh.new()
	_glass_mm.transform_format = MultiMesh.TRANSFORM_3D
	_glass_mm.use_colors = true
	_glass_mm.mesh = _fish_mesh()
	_glass_mm.instance_count = groups * per
	var n := _tube_c.size()
	var idx := 0
	for g in groups:
		var s0 := rng.randf() * (n - 1)
		var spd := rng.randf_range(0.35, 0.8) * (1.0 if rng.randf() < 0.5 else -1.0)
		var ang := rng.randf_range(-0.1, PI + 0.1)
		var col: Color = FISH_COLORS[g % FISH_COLORS.size()]
		for j in per:
			_glass_fish.append({"s": s0 + rng.randf_range(-1.2, 1.2), "v": spd * rng.randf_range(0.9, 1.1),
				"a": ang + rng.randf_range(-0.25, 0.25), "r": _tube_r + rng.randf_range(3.0, 6.5),
				"sc": rng.randf_range(0.9, 1.5), "ph": rng.randf() * TAU})
			_glass_mm.set_instance_color(idx, col.lerp(Color.WHITE, rng.randf_range(0.0, 0.3)))
			idx += 1
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.35, 0.4)
	Comic3D.toon(mat, false)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _glass_mm
	mi.material_override = mat
	mi.extra_cull_margin = 400.0
	add_child(mi)


## Bod na ose tubusu v „indexovém“ parametru s (lineární interpolace).
func _tube_at(s: float) -> Vector3:
	var i := clampi(int(floor(s)), 0, _tube_c.size() - 2)
	return _tube_c[i].lerp(_tube_c[i + 1], clampf(s - i, 0.0, 1.0))


func _update_glass_fish() -> void:
	var n := _tube_c.size()
	var last := float(n - 1)
	for k in _glass_fish.size():
		var f: Dictionary = _glass_fish[k]
		var x: float = float(f["s"]) + _t * float(f["v"])
		var s := pingpong(x, last)
		# Směr: vpřed, dokud je x v první polovině periody 2·last (a naopak).
		var fwd_sign := 1.0 if fposmod(x, 2.0 * last) < last else -1.0
		fwd_sign *= signf(float(f["v"]))
		var c := _tube_at(s)
		var tg := (_tube_at(minf(s + 0.5, last)) - _tube_at(maxf(s - 0.5, 0.0)))
		tg.y = 0.0
		tg = tg.normalized() if tg.length() > 0.001 else Vector3(0, 0, 1)
		var side := Vector3(-tg.z, 0.0, tg.x)
		var a: float = float(f["a"]) + sin(_t * 0.5 + float(f["ph"])) * 0.06
		var r: float = float(f["r"]) + sin(_t * 0.9 + float(f["ph"]) * 2.0) * 0.5
		var pos := c + side * cos(a) * r + Vector3.UP * (sin(a) * r)
		var dir := tg * fwd_sign
		var b := Basis.looking_at(dir, Vector3.UP)
		b = b * Basis(Vector3.UP, sin(_t * 9.0 + float(f["ph"]) * 20.0) * 0.18)
		b = b.scaled(Vector3.ONE * float(f["sc"]))
		_glass_mm.set_instance_transform(k, Transform3D(b, pos))


func _build_bubbles(pts: Array, rng: RandomNumberGenerator) -> void:
	var per := 7
	_bub_mm = MultiMesh.new()
	_bub_mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	sm.radial_segments = 6
	sm.rings = 3
	_bub_mm.mesh = sm
	_bub_mm.instance_count = pts.size() * per
	for p: Vector3 in pts:
		for j in per:
			_bubbles.append({"p": p + Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(-1.2, 1.2)),
				"s": rng.randf_range(1.2, 2.4), "o": rng.randf() * 30.0, "ph": rng.randf() * TAU})
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.75, 0.97, 1.0, 0.45)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _bub_mm
	mi.material_override = mat
	mi.extra_cull_margin = 400.0
	add_child(mi)


func _build_rays(center: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	var mesh := _ray_mesh()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	Comic3D.toon(mat, false)
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.scale = Vector3.ONE * rng.randf_range(3.0, 5.0)
		mi.extra_cull_margin = 400.0
		add_child(mi)
		_rays.append({"n": mi, "c": center, "r": radius * rng.randf_range(0.7, 1.4) + 120.0,
			"w": rng.randf_range(0.03, 0.05) * (1.0 if i % 2 == 0 else -1.0), "a0": rng.randf() * TAU,
			"y": rng.randf_range(46.0, 62.0)})  # nad tubusem (vrchol ~34 m)


func _process(dt: float) -> void:
	_t += dt
	for s: Dictionary in _schools:
		var c: Vector3 = s["c"]
		var dir: float = s["dir"]
		var idx: int = s["base"]
		for f: Dictionary in s["fish"]:
			var wob := _t * 1.3 + float(f["ph"]) * 9.0
			var a: float = float(s["a0"]) + _t * float(s["w"]) * dir + float(f["ph"])
			var rr: float = float(s["r"]) + float(f["dr"]) + sin(_t * 0.7 + float(f["ph"]) * 5.0) * 1.5
			var pos := c + Vector3(cos(a) * rr, float(s["y"]) + float(f["dy"]) + sin(wob) * 0.8, sin(a) * rr)
			var fwd := Vector3(-sin(a) * dir, cos(wob) * 0.08, cos(a) * dir).normalized()
			var b := Basis.looking_at(fwd, Vector3.UP)
			b = b * Basis(Vector3.UP, sin(_t * 9.0 + float(f["ph"]) * 20.0) * 0.18)
			b = b.scaled(Vector3.ONE * float(f["sc"]))
			_fish_mm.set_instance_transform(idx, Transform3D(b, pos))
			idx += 1
	for i in _bubbles.size():
		var bu: Dictionary = _bubbles[i]
		var h := fposmod(_t * float(bu["s"]) + float(bu["o"]), 30.0)
		var p: Vector3 = bu["p"]
		var sc := 0.5 + h * 0.04
		var tr := Transform3D(Basis.from_scale(Vector3.ONE * sc),
			p + Vector3(sin(_t * 2.0 + float(bu["ph"])) * 0.4, h, cos(_t * 1.7 + float(bu["ph"])) * 0.4))
		_bub_mm.set_instance_transform(i, tr)
	if _glass_mm != null:
		_update_glass_fish()
	for r: Dictionary in _rays:
		var a2: float = float(r["a0"]) + _t * float(r["w"])
		var cc: Vector3 = r["c"]
		var pos2 := cc + Vector3(cos(a2) * float(r["r"]), float(r["y"]) + sin(_t * 0.4 + a2) * 2.0, sin(a2) * float(r["r"]))
		var sgn := signf(float(r["w"]))
		var fw := Vector3(-sin(a2) * sgn, 0.0, cos(a2) * sgn)
		var node: MeshInstance3D = r["n"]
		node.position = pos2
		var bs := Basis.looking_at(fw, Vector3.UP) * Basis(Vector3(0, 0, 1), sin(_t * 0.8 + a2) * 0.12)
		node.basis = bs.scaled(node.scale)
