class_name CarModel3D
extends Node3D
## 3D model monopostu poskládaný z primitiv (žádné assety). Sleduje stav
## 2D simulace: 2D (x, y) px -> 3D (x/10, 0, y/10) m, auto míří na +X.

const PX_TO_M := 0.1
const Comic3D := preload("res://scripts/view3d/comic_3d.gd")
const TYRE := Color(0.06, 0.06, 0.06)

var car: Car
var _front_pivots: Array[Node3D] = []
var _spins: Array[Node3D] = []
var _spin_radius: Array[float] = []
var _max_steer := 0.0
var _track: SplineTrack
var _flames: Array[CPUParticles3D] = []
var _smokes: Array[CPUParticles3D] = []
var _sparks: CPUParticles3D
var _shadow: MeshInstance3D
## 0..1 – síla boostu (zvětší plameny z výfuků); nastavuje sandbox.
var boost := 0.0
var _rim_color := Color(0.12, 0.12, 0.14)
var _accent_color := Color(1.0, 0.42, 0.05)
var _roll := 0.0
var _pitch_dyn := 0.0
var _prev_fs := 0.0


func setup(p_car: Car, primary: Color, secondary: Color, accent: Color) -> void:
	car = p_car
	_track = p_car.track as SplineTrack
	_max_steer = deg_to_rad(car.tuning.max_steer_angle_deg) if car.tuning else 0.5
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fin: Dictionary = Progress.FINISHES[clampi(GameSettings.finish, 0, Progress.FINISHES.size() - 1)]
	var mono := float(fin.get("mono", 0.0))  # 0..1: povrch přebije barvu karoserie (Chrom = stříbro)
	var P := primary.lerp(Color(0.74, 0.77, 0.82), mono)  # karoserie
	var P_lo := P.darkened(0.35)
	var S := secondary.lerp(Color(0.9, 0.92, 0.96), mono)  # bílé / doplňkové plochy
	var A := accent                       # oranžové akcenty
	var carbon := Color(0.045, 0.047, 0.055)
	var glass := Color(0.03, 0.05, 0.09)
	var red_glow := Color(2.2, 0.12, 0.08)
	# --- Podlaha, difuzor a spodní část (karbon) ---
	_b(body, Vector3(-0.1, 0.05, 0), 3.9, 0.06, 1.95, 1.0, carbon, carbon)
	# Zadní část podlahy a difuzor v barvě vozu (dřív černé bloky za koly působily jako stíny).
	var diff := Color(0.2, 0.2, 0.22)
	_b(body, Vector3(-2.15, 0.1, 0), 0.7, 0.05, 1.2, 1.0, diff, diff)
	_b(body, Vector3(-1.95, 0.15, 0), 0.8, 0.3, 0.9, 0.8, diff, diff)
	# --- Monokok a nos (klínovitý, bílý pruh nahoře) ---
	_b(body, Vector3(0.55, 0.14, 0), 2.1, 0.46, 0.78, 0.85, P_lo, P)
	# Zaoblený nos: eliptický průřez se zužuje k přednímu křídlu.
	Scenery3D.tube(body, Vector3(1.5, 0.36, 0), Vector3(2.75, 0.29, 0), 0.3, 0.1, 12, P_lo, P, Vector2(0.5, 1.0), false, true)
	for sd: float in [-1.0, 1.0]:
		_b(body, Vector3(2.5, 0.1, 0.13 * sd), 0.16, 0.2, 0.05, 0.8, carbon, carbon)  # pylony nosu
	_b(body, Vector3(1.7, 0.485, 0), 1.9, 0.015, 0.26, 0.9, S, S)
	_b(body, Vector3(2.3, 0.405, 0), 0.5, 0.012, 0.2, 0.8, S, S)
	for sd: float in [-1.0, 1.0]:
		_b(body, Vector3(1.65, 0.49, 0.17 * sd), 1.9, 0.012, 0.025, 1.0, A, A)
	# --- Kokpit a halo ---
	_b(body, Vector3(0.3, 0.6, 0), 0.9, 0.03, 0.46, 1.0, glass, glass)
	_b(body, Vector3(-0.15, 0.55, 0), 0.5, 0.06, 0.52, 1.0, P, P)
	for sd: float in [-1.0, 1.0]:
		_b(body, Vector3(0.5, 0.84, 0.27 * sd), 1.15, 0.045, 0.05, 1.0, carbon, carbon)
		_b(body, Vector3(-0.05, 0.62, 0.27 * sd), 0.07, 0.24, 0.05, 1.0, carbon, carbon)
	_b(body, Vector3(1.0, 0.6, 0), 0.07, 0.26, 0.06, 1.0, carbon, carbon)
	_b(body, Vector3(1.05, 0.84, 0), 0.1, 0.04, 0.55, 1.0, carbon, carbon)
	# --- Boky (sidepody) s podříznutím, bílý panel a oranžová linka ---
	for sd: float in [-1.0, 1.0]:
		_b(body, Vector3(-0.15, 0.13, 0.7 * sd), 2.0, 0.42, 0.5, 0.65, P_lo, P)
		_b(body, Vector3(0.9, 0.16, 0.66 * sd), 0.2, 0.3, 0.42, 1.0, carbon, carbon)
		_b(body, Vector3(-0.35, 0.558, 0.72 * sd), 1.4, 0.014, 0.28, 1.0, S, S)
		_b(body, Vector3(-0.35, 0.565, 0.55 * sd), 1.5, 0.012, 0.03, 1.0, A, A)
		_b(body, Vector3(-0.6, 0.4, 0.97 * sd), 1.0, 0.03, 0.02, 1.0, A, A)
		# Zrcátka.
		_b(body, Vector3(0.95, 0.62, 0.52 * sd), 0.16, 0.07, 0.22, 1.0, carbon, carbon)
		_b(body, Vector3(0.95, 0.66, 0.66 * sd), 0.14, 0.1, 0.06, 1.0, P, P)
	# --- Airbox a krycí kapota motoru ---
	_b(body, Vector3(-0.1, 0.55, 0), 0.8, 0.38, 0.4, 0.7, P, P)
	_b(body, Vector3(0.3, 0.72, 0), 0.05, 0.2, 0.3, 1.0, A, A)
	_b(body, Vector3(0.33, 0.74, 0), 0.04, 0.16, 0.24, 1.0, carbon, carbon)
	_b(body, Vector3(-1.05, 0.38, 0), 1.7, 0.42, 0.6, 0.45, P_lo, P)
	_b(body, Vector3(-0.85, 0.805, 0), 1.2, 0.015, 0.16, 1.0, S, S)
	_b(body, Vector3(-0.7, 0.55, 0.28), 0.5, 0.03, 0.12, 1.0, S, S)
	# --- Přilba pilota s hledím ---
	Scenery3D.blob(body, Vector3(0.52, 0.7, 0), 0.15, 0.14, 0.14, A.darkened(0.25), A.lightened(0.15), _helmet_rng(), 8, 0.03)
	_b(body, Vector3(0.64, 0.72, 0), 0.05, 0.07, 0.17, 1.0, glass, glass)
	# --- Zavěšení kol (příčná ramena a tlačné tyče) ---
	for sd: float in [-1.0, 1.0]:
		for dy: float in [0.0, 0.1]:
			Scenery3D.tube(body, Vector3(1.6, 0.17 + dy, 0.32 * sd), Vector3(1.43, 0.3 + dy * 0.6, 0.82 * sd), 0.016, 0.016, 4, carbon, carbon)
			Scenery3D.tube(body, Vector3(1.2, 0.17 + dy, 0.32 * sd), Vector3(1.37, 0.3 + dy * 0.6, 0.82 * sd), 0.016, 0.016, 4, carbon, carbon)
			Scenery3D.tube(body, Vector3(-1.2, 0.2 + dy, 0.36 * sd), Vector3(-1.4, 0.33 + dy * 0.6, 0.84 * sd), 0.018, 0.018, 4, carbon, carbon)
			Scenery3D.tube(body, Vector3(-1.7, 0.2 + dy, 0.36 * sd), Vector3(-1.5, 0.33 + dy * 0.6, 0.84 * sd), 0.018, 0.018, 4, carbon, carbon)
		Scenery3D.tube(body, Vector3(1.4, 0.45, 0.3 * sd), Vector3(1.41, 0.26, 0.8 * sd), 0.014, 0.014, 4, carbon, carbon)
		# Výfukové koncovky (kov) pod zadním křídlem.
		var pipe := Color(0.34, 0.3, 0.28)
		Scenery3D.tube(body, Vector3(-1.75, 0.4, 0.45 * sd), Vector3(-2.33, 0.4, 0.45 * sd), 0.065, 0.085, 8, pipe * 0.5, pipe, Vector2.ONE, true, true)
	# --- Přední křídlo (karbon, modré klapky, oranžové koncovky) ---
	_b(body, Vector3(2.6, 0.08, 0), 0.5, 0.035, 2.0, 1.0, carbon, carbon)
	_b(body, Vector3(2.5, 0.15, 0), 0.36, 0.03, 1.8, 1.0, P, P)
	_b(body, Vector3(2.42, 0.22, 0), 0.28, 0.03, 1.5, 1.0, P, P)
	for sd: float in [-1.0, 1.0]:
		_b(body, Vector3(2.55, 0.17, 1.0 * sd), 0.8, 0.3, 0.04, 1.0, carbon, carbon)
		_b(body, Vector3(2.75, 0.3, 1.0 * sd), 0.3, 0.05, 0.045, 1.0, A, A)
		# Přední závěsy.
		_b(body, Vector3(1.4, 0.3, 0.62 * sd), 0.1, 0.05, 0.6, 1.0, carbon, carbon)
		_b(body, Vector3(1.3, 0.42, 0.62 * sd), 0.1, 0.04, 0.6, 1.0, carbon, carbon)
	# --- Zadní křídlo: nosník, hlavní profil, klapka, koncové desky, DRS ---
	_b(body, Vector3(-2.3, 0.5, 0), 0.12, 0.5, 0.16, 1.0, carbon, carbon)
	_b(body, Vector3(-2.3, 0.58, 0), 0.4, 0.03, 1.0, 1.0, carbon, carbon)
	_b(body, Vector3(-2.38, 0.98, 0), 0.5, 0.05, 1.75, 1.0, P, P)
	_b(body, Vector3(-2.34, 1.1, 0), 0.34, 0.04, 1.75, 1.0, S, S)
	_b(body, Vector3(-2.38, 1.05, 0), 0.06, 0.01, 1.75, 1.0, A, A)
	for sd: float in [-1.0, 1.0]:
		_b(body, Vector3(-2.38, 0.82, 0.9 * sd), 0.8, 0.4, 0.04, 1.0, P, P)
		_b(body, Vector3(-2.38, 1.0, 0.925 * sd), 0.5, 0.05, 0.012, 1.0, A, A)
	# --- Svítící prvky: červené podsvícení podlahy, zadní světlo, akcentní linky ---
	for sd: float in [-1.0, 1.0]:
		_b(glow, Vector3(-0.75, 0.055, 0.99 * sd), 0.9, 0.03, 0.03, 1.0, red_glow, red_glow)
		_b(glow, Vector3(-2.35, 0.62, 0.84 * sd), 0.04, 0.14, 0.02, 1.0, red_glow, red_glow)
	_b(glow, Vector3(-2.15, 0.43, 0), 0.04, 0.12, 0.2, 1.0, red_glow, red_glow)
	_b(glow, Vector3(1.0, 0.82, 0), 0.04, 0.03, 0.04, 1.0, red_glow, red_glow)

	var body_mat := StandardMaterial3D.new()
	body_mat.vertex_color_use_as_albedo = true
	body_mat.metallic = float(fin["metal"])
	body_mat.metallic_specular = 0.8
	body_mat.roughness = float(fin["rough"])
	body_mat.clearcoat_enabled = float(fin["coat"]) > 0.0
	body_mat.clearcoat = float(fin["coat"])
	body_mat.clearcoat_roughness = 0.08
	Comic3D.toon(body_mat)
	body_mat.albedo_color = fin.get("tint", Color.WHITE)
	body_mat.rim_enabled = true
	body_mat.rim = float(fin.get("rim", 0.5))
	# Vlastní jas: formule je čitelná i v protisvětle (stín toonu ji jinak zčerná).
	body_mat.emission_enabled = true
	body_mat.emission = fin.get("glow", Color(0.15, 0.15, 0.17))
	body_mat.rim_tint = float(fin.get("rim_tint", 0.6))
	var mi := MeshInstance3D.new()
	mi.mesh = body.commit()
	mi.material_override = body_mat
	add_child(mi)
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.vertex_color_use_as_albedo = true
	var gi := MeshInstance3D.new()
	gi.mesh = glow.commit()
	gi.material_override = glow_mat
	add_child(gi)
	# Startovní číslo na nosu.
	var num := Label3D.new()
	num.text = "07"
	num.font_size = 96
	num.pixel_size = 0.0018
	num.modulate = carbon
	num.outline_size = 0
	num.shaded = true
	num.double_sided = false
	num.position = Vector3(1.55, 0.5, 0)
	num.rotation_degrees = Vector3(-90, -90, 0)
	add_child(num)
	_rim_color = Color(0.12, 0.12, 0.14)
	_accent_color = accent
	_build_effects()
	_build_blob_shadow()
	# Kola: zadní širší, přední se natáčejí.
	for side: float in [-1.0, 1.0]:
		_wheel(Vector3(-1.45, 0.36, 0.95 * side), 0.36, 0.4, false)
		_wheel(Vector3(1.4, 0.34, 0.93 * side), 0.34, 0.34, true)


static func _helmet_rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	return r


## Kvádr/jehlan karoserie v lokálních osách auta (+X vpřed).
static func _b(st: SurfaceTool, base: Vector3, sx: float, sy: float, sz: float,
		top: float, col_b: Color, col_t: Color) -> void:
	Scenery3D.obox(st, base, Vector3.RIGHT, Vector3.BACK, sx, sy, sz, top, col_b, col_t)


## Přesune model na stav simulace (volat z _physics_process => interpolace).
func sync_to_car(dt: float) -> void:
	var s := car.state
	var y := 0.0
	var pitch := 0.0
	var bank := 0.0
	if _track != null:
		var o := car.get_track_sample().progress
		y = _track.get_height(o) + _track.bank_dy_at(o, s.position)
		bank = _track.get_bank(o)
		# Sklon vozovky z výškového rozdílu 6 m před/za autem.
		var dh := _track.get_height(o + 30.0) - _track.get_height(o - 30.0)
		pitch = atan2(dh, 6.0)
	position = Vector3(s.position.x * PX_TO_M, y, s.position.y * PX_TO_M)
	# Pohyb karoserie: náklon do vnějšku zatáčky, klonění při brzdění, dřep při akceleraci.
	if dt > 0.0:
		var k := 1.0 - exp(-9.0 * dt)
		var ratio := car.get_speed_ratio()
		_roll = lerpf(_roll, clampf(-s.yaw_rate * 0.035 * ratio, -0.1, 0.1), k)
		var acc := (s.forward_speed - _prev_fs) / dt
		_pitch_dyn = lerpf(_pitch_dyn, clampf(acc * 0.0001, -0.07, 0.05), k)
	_prev_fs = s.forward_speed
	basis = Basis(Vector3.UP, -s.heading) * Basis(Vector3(0, 0, 1), pitch + _pitch_dyn) \
		* Basis(Vector3(1, 0, 0), _roll + bank)
	var steer := -s.steer * _max_steer
	for p in _front_pivots:
		p.rotation.y = steer
	var spin := s.forward_speed * PX_TO_M * dt
	for i in _spins.size():
		_spins[i].rotation.z -= spin / _spin_radius[i]
	# Plameny z výfuků rostou s plynem/boostem, kouř z kol při smyku.
	var fl := clampf(0.35 + s.speed / 900.0 + boost * 0.9, 0.0, 1.6)
	for f in _flames:
		f.emitting = boost > 0.05 and not car.frozen  # plameny jen při nitru
		f.scale_amount_min = 0.6 * fl
		f.scale_amount_max = 1.2 * fl
		f.initial_velocity_min = 4.0 + 6.0 * fl
		f.initial_velocity_max = 7.0 + 8.0 * fl
	for sm in _smokes:
		sm.emitting = s.is_sliding and s.speed > 120.0 and not car.frozen


## Statický náhled v garáži: kouř a jiskry pryč, plameny z výfuků hoří trvale (vidět barvu).
func preview_flames() -> void:
	for n in _smokes:
		n.queue_free()
	_smokes.clear()
	if _sparks != null:
		_sparks.queue_free()
		_sparks = null
	for f in _flames:
		f.local_coords = true
		f.emitting = true
		f.scale_amount_min = 1.0
		f.scale_amount_max = 1.7
		f.initial_velocity_min = 5.0
		f.initial_velocity_max = 9.0


## Pro statický náhled (garáž/menu): odstraní částice plamenů a kouře.
func strip_effects() -> void:
	if _shadow != null:
		_shadow.queue_free()
		_shadow = null
	for n in _flames + _smokes:
		n.queue_free()
	if _sparks != null:
		_sparks.queue_free()
		_sparks = null
	_flames.clear()
	_smokes.clear()


func snap() -> void:
	_roll = 0.0
	_pitch_dyn = 0.0
	_prev_fs = 0.0
	sync_to_car(0.0)
	reset_physics_interpolation()


## Měkký stín pod autem (levný „blob“ – funguje na všech tématech i bez stínů slunce).
func _build_blob_shadow() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.62))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	grad.add_point(0.55, Color(0, 0, 0, 0.35))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	mat.disable_fog = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(5.4, 3.0)  # x = délka vozu, y -> příčně
	_shadow = MeshInstance3D.new()
	_shadow.mesh = quad
	_shadow.material_override = mat
	_shadow.rotation_degrees = Vector3(-90, 0, 0)
	_shadow.position = Vector3(0.0, 0.05, 0.0)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)


func _physics_process(dt: float) -> void:
	if car != null:
		sync_to_car(dt)


func _wheel(pos: Vector3, radius: float, width: float, steered: bool) -> void:
	var pivot := Node3D.new()
	pivot.position = pos
	add_child(pivot)
	if steered:
		_front_pivots.append(pivot)
	var spin := Node3D.new()
	pivot.add_child(spin)
	var out := 1.0 if pos.z > 0.0 else -1.0  # vnější strana kola
	# Pneumatika: široký slick se zaoblenými rameny (užší boční válce).
	_cyl(spin, radius, width * 0.78, 0.0, _mat(TYRE), 32)
	for e: float in [-1.0, 1.0]:
		_cyl(spin, radius * 0.955, width * 0.14, e * width * 0.43, _mat(TYRE), 32)
	# Barevný pruh směsi na boku pneumatiky (vnější strana).
	_cyl(spin, radius * 0.9, 0.012, out * (width * 0.5 + 0.003), _mat(_accent_color), 32)
	# Tmavý bok pod ráfkem a malý ráfek s hlubokým dnem.
	_cyl(spin, radius * 0.7, width * 0.7, 0.0, _metal(Color(0.07, 0.07, 0.08)), 28)
	_cyl(spin, radius * 0.66, 0.02, out * (width * 0.5 + 0.012), _metal(_rim_color), 28)
	# Vnitřní brzdový kotouč (vidět mezi paprsky).
	_cyl(spin, radius * 0.5, 0.03, -out * width * 0.2, _metal(Color(0.5, 0.5, 0.55)), 24)
	# Kryt kola s pěti plochými paprsky a matící uprostřed.
	var face := out * (width * 0.5 + 0.03)
	_cyl(spin, radius * 0.48, 0.03, face, _metal(Color(0.1, 0.1, 0.12)), 28)
	for k in 5:
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(radius * 1.2, radius * 0.16, 0.03)
		sp.mesh = bm
		sp.material_override = Comic3D.toon(_metal(Color(0.36, 0.37, 0.42)), false)
		sp.rotation.z = k * TAU / 5.0
		sp.position.z = face + out * 0.02
		spin.add_child(sp)
	_cyl(spin, radius * 0.17, 0.05, face + out * 0.03, _mat(_accent_color), 6)
	_spins.append(spin)
	_spin_radius.append(radius)


## Válec s osou podél Z kola, posunutý o z.
func _cyl(parent: Node3D, radius: float, height: float, z: float, mat: StandardMaterial3D,
		segments: int) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = segments
	m.mesh = c
	m.material_override = Comic3D.toon(mat, false)
	m.rotation_degrees.x = 90.0
	m.position.z = z
	parent.add_child(m)
	return m


func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = pos
	add_child(m)


static func _metal(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = 0.9
	m.roughness = 0.25
	return m


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m


## Výfukové plameny (2×) a kouř z pneumatik (zadní kola); částice zůstávají ve světě.
func _build_effects() -> void:
	for z: float in [-0.28, 0.28]:
		var f := _particles(Vector3(-2.3, 0.4, z * 1.6), Vector3(-1, 0.05, 0), 0.4, 28, 14.0)
		var flame_mat := StandardMaterial3D.new()
		flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		flame_mat.vertex_color_use_as_albedo = true
		flame_mat.albedo_texture = _soft_dot()
		flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var q := QuadMesh.new()
		q.size = Vector2(0.7, 0.7)
		q.material = flame_mat
		f.mesh = q
		var g := Gradient.new()
		var fl: Dictionary = Progress.FLAMES[clampi(GameSettings.flame, 0, Progress.FLAMES.size() - 1)]
		g.colors = PackedColorArray([fl["a"], fl["b"], fl["c"]])
		g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
		f.color_ramp = g
		f.scale_amount_curve = _shrink_curve()
		_flames.append(f)
	for z: float in [-1.3, 1.3]:
		var sm := _particles(Vector3(-1.6, 0.25, z), Vector3(-0.4, 1.0, 0), 0.9, 22, 40.0)
		sm.gravity = Vector3(0, 1.0, 0)
		var smoke_mat := StandardMaterial3D.new()
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		smoke_mat.vertex_color_use_as_albedo = true
		smoke_mat.albedo_texture = _soft_dot()
		smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD  # aditivní: nikdy nezčerná
		var q2 := QuadMesh.new()
		q2.size = Vector2(1.0, 1.0)
		q2.material = smoke_mat
		sm.mesh = q2
		var g2 := Gradient.new()
		g2.colors = PackedColorArray([Color(0.9, 0.85, 0.8, 0.55), Color(0.7, 0.68, 0.66, 0.0)])
		sm.color_ramp = g2
		sm.scale_amount_min = 1.2
		sm.scale_amount_max = 2.6
		sm.initial_velocity_min = 0.5
		sm.initial_velocity_max = 1.6
		sm.emitting = false
		_smokes.append(sm)
	# Jiskry (jednorázový výboj ze středu auta, padají k zemi).
	_sparks = _particles(Vector3(0, 0.5, 0), Vector3(0, 1, 0), 0.5, 24, 75.0)
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.emitting = false
	_sparks.gravity = Vector3(0, -22.0, 0)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sp_mat.vertex_color_use_as_albedo = true
	sp_mat.albedo_texture = _soft_dot()
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var q3 := QuadMesh.new()
	q3.size = Vector2(0.12, 0.12)
	q3.material = sp_mat
	_sparks.mesh = q3
	var g3 := Gradient.new()
	g3.colors = PackedColorArray([Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.55, 0.15, 0.8), Color(1.0, 0.3, 0.05, 0.0)])
	g3.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	_sparks.color_ramp = g3
	_sparks.scale_amount_min = 0.7
	_sparks.scale_amount_max = 1.6


## Jiskry při nárazu do zdi; síla podle rychlosti nárazu (px/s).
func spark_burst(impact_speed: float) -> void:
	if _sparks == null:
		return
	_sparks.amount = clampi(int(impact_speed / 12.0), 8, 40)
	_sparks.initial_velocity_min = 4.0 + impact_speed / 80.0
	_sparks.initial_velocity_max = 9.0 + impact_speed / 40.0
	_sparks.restart()
	_sparks.emitting = true


func _particles(pos: Vector3, dir: Vector3, life: float, amount: int, spread: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = life
	p.local_coords = false  # částice zůstanou ve světě => stopa za autem
	p.direction = dir
	p.spread = spread
	p.gravity = Vector3.ZERO
	p.draw_order = CPUParticles3D.DRAW_ORDER_LIFETIME
	add_child(p)
	return p


static func _shrink_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.6))
	c.add_point(Vector2(0.25, 1.0))
	c.add_point(Vector2(1.0, 0.1))
	return c


static var _dot_tex: GradientTexture2D

static func _soft_dot() -> GradientTexture2D:
	if _dot_tex == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
		g.offsets = PackedFloat32Array([0.0, 1.0])
		_dot_tex = GradientTexture2D.new()
		_dot_tex.gradient = g
		_dot_tex.fill = GradientTexture2D.FILL_RADIAL
		_dot_tex.fill_from = Vector2(0.5, 0.5)
		_dot_tex.fill_to = Vector2(1.0, 0.5)
		_dot_tex.width = 64
		_dot_tex.height = 64
	return _dot_tex
