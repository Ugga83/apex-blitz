class_name WorldView3D
extends Node3D
## 3D vykreslení světa pro chase kameru. Fyzika zůstává 2D (Car + SplineTrack),
## tohle jen staví 3D mesh trati (asfalt, neon, obrubníky, zdi, nadjezd s pilíři),
## kaňon a město v pozadí, západ slunce a model auta ze stejných dat.
## 2D grafika se skryje. 10 px = 1 m.

const PX_TO_M := 0.1
const WALL_HEIGHT := 1.2
const DECK_THICKNESS := 1.4
const STRIDE := 2  # každý 2. vzorek křivky => segmenty ~1,6 m
const ASPHALT_A := Color(0.17, 0.17, 0.2)
const ASPHALT_B := Color(0.2, 0.2, 0.235)
const RED := Color(0.85, 0.1, 0.1)
const WHITE := Color(0.95, 0.95, 0.95)
## Barvy vrcholů se ukládají jako 8bit (max 1.0), takže neon je v rozsahu 0–1
## a „přesvit“ nad 1.0 (glow, odlesk) dodává NEON_GAIN na materiálu.
const NEON_BLUE := Color(0.037, 0.637, 0.871)  # #36D1F0
const NEON_PURPLE := Color(0.694, 0.061, 0.863)  # #D946EF
const NEON_BOOST := Color(0.18, 1.0, 0.76)
const NEON_GAIN := 1.9
const START_LIGHT := Color(1.0, 0.08, 0.05)
const ASPHALT_BRIGHT := 1.2  # vyrovná ztmavení texturou (průměr ~0.8)
## Startovní brána stojí 30 m před startem, aby ji kamera za autem viděla celou (se semaforem).
const START_GATE_PX := 300.0
## Počet sektorů (shodný s physics_sandbox.SECTORS); mezi nimi stojí brány checkpointů.
const CHECKPOINTS := 3
const CHECKPOINT_COL := Color(0.25, 1.0, 0.55)
const RUNUP_STEPS := 20  # rozjezd před startem: 20 × 4 m
const RUNUP_STEP_PX := 40.0
const ASPHALT_TILE_M := 20.0  # délka jedné dlaždice textury asfaltu (m)
const SAND := Color(0.78, 0.5, 0.28)
const TUBE_R := 26.0  # poloměr skleněného tubusu na Undersea (m)
const TUBE_CY := 8.0  # výška středu tubusu nad vozovkou (m)
const TUBE_SEG := 20  # úseků po obvodu
const TUBE_STEP := 80.0  # vzdálenost prstenců (px) = 8 m

const Comic3D := preload("res://scripts/view3d/comic_3d.gd")

## Vzhled prostředí podle `theme` tratě (TrackLayouts.CATALOG).
const THEMES := {
	"sunset": {
		"sky_top": Color(0.16, 0.26, 0.55), "sky_horizon": Color(0.957, 0.604, 0.243),  # #F49A3E
		"ground_horizon": Color(0.95, 0.52, 0.26), "ground_bottom": Color(0.35, 0.2, 0.18),
		"ambient": Color(1.0, 0.7, 0.55), "ambient_energy": 0.4,
		"fog": Color(1.0, 0.62, 0.36), "fog_density": 0.0004,
		"sun": Color(1.0, 0.66, 0.38), "sun_energy": 1.35, "sun_rot": Vector3(-11.0, -38.0, 0.0),
		"ground_tint": Color(1, 1, 1), "halo": true, "lamp": Color(1.0, 0.66, 0.32),
		"runoff": Color(0.686, 0.56, 0.466), "wall": RED,
		# Tonemapper a měkké dlouhé stíny nízkého slunce (jen jedno okno stínu = levné na mobilu).
		"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
		"shadows": true, "shadow_dist": 120.0,
		# Zrychlovač: oranžová magnetická matice s výstražnými pruhy.
		"boost": {"base": Color(0.16, 0.08, 0.04), "grid": Color(1.0, 0.55, 0.16),
			"chev": [Color(1.0, 0.82, 0.32), Color(1.0, 0.66, 0.2), Color(1.0, 0.5, 0.14)],
			"frame": Color(0.95, 0.5, 0.12), "hazard": Color(1.0, 0.78, 0.1), "post": Color(1.0, 0.6, 0.15)},
	},
	"night": {
		"sky_top": Color(0.02, 0.02, 0.1), "sky_horizon": Color(0.28, 0.1, 0.42),
		"ground_horizon": Color(0.18, 0.07, 0.3), "ground_bottom": Color(0.03, 0.02, 0.08),
		"ambient": Color(0.55, 0.45, 0.95), "ambient_energy": 0.55,
		"fog": Color(0.2, 0.08, 0.34), "fog_density": 0.0006,
		"sun": Color(0.6, 0.55, 1.0), "sun_energy": 0.7, "sun_rot": Vector3(-25.0, 20.0, 0.0),
		"ground_tint": Color(0.45, 0.4, 0.6), "halo": false, "lamp": Color(0.85, 0.28, 0.94),
		"runoff": Color(0.22, 0.2, 0.32), "wall": Color(0.85, 0.28, 0.94),
		"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
		"shadows": false, "shadow_dist": 100.0,
		# Zrychlovač: neonová digitální matice, azurová -> fialová.
		"boost": {"base": Color(0.03, 0.02, 0.09), "grid": Color(0.55, 0.2, 0.85),
			"chev": [Color(0.2, 0.9, 1.0), Color(0.45, 0.55, 1.0), Color(0.85, 0.3, 0.95)],
			"frame": Color(0.21, 0.82, 0.94), "post": Color(0.85, 0.28, 0.94)},
	},
	"sea": {
		"sky_top": Color(0.0, 0.12, 0.3), "sky_horizon": Color(0.05, 0.55, 0.7),
		"ground_horizon": Color(0.04, 0.4, 0.55), "ground_bottom": Color(0.0, 0.1, 0.2),
		"ambient": Color(0.4, 0.8, 0.95), "ambient_energy": 0.6,
		"fog": Color(0.02, 0.33, 0.47), "fog_density": 0.0017,
		"sun": Color(0.7, 0.95, 1.0), "sun_energy": 1.1, "sun_rot": Vector3(-68.0, 30.0, 0.0),
		"ground_tint": Color(1, 1, 1), "halo": false, "lamp": Color(0.26, 1.0, 0.79),
		"runoff": Color(0.16, 0.38, 0.45), "wall": Color(0.05, 0.6, 0.75),
		"tonemap": Environment.TONE_MAPPER_FILMIC, "exposure": 0.9, "white": 6.0,
		"shadows": false, "shadow_dist": 100.0,
		# Zrychlovač: hlubinná digitální matice (tyrkysová).
		"boost": {"base": Color(0.0, 0.12, 0.17), "grid": Color(0.1, 0.75, 0.85),
			"chev": [Color(0.55, 1.0, 0.95), Color(0.3, 0.95, 0.9), Color(0.15, 0.8, 0.9)],
			"frame": Color(0.2, 0.85, 0.9), "post": Color(0.26, 1.0, 0.79)},
	},
}
@export var track: SplineTrack
@export var car: Car
@export var hide_2d := true

var car_model: CarModel3D
var _env: Environment
var _start_lamps: Array[StandardMaterial3D] = []
var _green_t := 0.0

var _pts := PackedVector2Array()
var _nrm := PackedVector2Array()
var _tan := PackedVector2Array()
var _pts_off := PackedFloat32Array()
var _off := PackedFloat32Array()  # ujetá vzdálenost (px) každého bodu
var _h := PackedFloat32Array()  # výška středové čáry (m)
var _origin := Vector2.ZERO
var _total := 1.0
var _radius := 500.0  # poloměr scény okolo středu (m)
var _center := Vector3.ZERO


func _ready() -> void:
	if hide_2d:
		track.visible = false
		car.visible = false
	_build_environment()
	apply_quality()
	GameSettings.changed.connect(apply_quality)
	_build_track()
	car_model = CarModel3D.new()
	add_child(car_model)
	# Lakování z garáže (GameSettings); výchozí hodnoty odpovídají původnímu vzhledu.
	car_model.setup(car, GameSettings.color_primary, GameSettings.color_secondary,
		GameSettings.color_helmet)
	car_model.snap()


func snap() -> void:
	car_model.snap()


## Glow (několik rozmazávacích průchodů) a korekce barev jsou jen na vysoké kvalitě;
## filmový post-process shader dělá kontrast a sytost sám.
func apply_quality() -> void:
	if _env == null:
		return
	var hi := GameSettings.quality >= 2
	_env.glow_enabled = hi  # na nízké kvalitě glow v Compatibility nebylo vidět (LDR), jen by stálo výkon
	_env.adjustment_enabled = hi


# --- Prostředí: západ slunce ------------------------------------------------

func _theme() -> Dictionary:
	return THEMES.get(TrackLayouts.info(track.track_id).get("theme", "sunset"), THEMES["sunset"])


func _build_environment() -> void:
	var th := _theme()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = th["sky_top"]
	sky_mat.sky_horizon_color = th["sky_horizon"]
	sky_mat.sky_curve = 0.18
	sky_mat.ground_horizon_color = th["ground_horizon"]
	sky_mat.ground_bottom_color = th["ground_bottom"]
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 32.0
	sky_mat.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = th["ambient"]
	env.ambient_light_energy = th["ambient_energy"]
	env.tonemap_mode = th["tonemap"]
	env.tonemap_exposure = th["exposure"]
	env.tonemap_white = th["white"]
	env.fog_enabled = true
	env.fog_light_color = th["fog"]
	env.fog_density = th["fog_density"]
	env.fog_sun_scatter = 0.35
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.18
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = th["sun_rot"]  # nízké slunce / měsíc
	sun.light_color = th["sun"]
	sun.light_energy = th["sun_energy"]
	if th["shadows"] and GameSettings.quality >= 1:  # stíny jsou na mobilu nejdražší; na nízké kvalitě pryč
		# Jediné okno stínu (ORTHOGONAL), menší atlas: nízké slunce dává dlouhé stíny
		# sloupů, bran a kaňonu; vyšší bias kvůli ostrému úhlu dopadu na vozovku.
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = th["shadow_dist"]
		sun.shadow_bias = 0.08
		sun.shadow_normal_bias = 2.0
		sun.shadow_blur = 2.0
	add_child(sun)
	# Záře slunce (náhrada lens flare): billboard ve směru slunce, bez mlhy.
	if not th.get("halo", true):
		return
	var halo := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(1500.0, 1500.0)
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = Scenery3D.make_halo_texture()
	hm.disable_fog = true
	hm.no_depth_test = false
	hq.material = hm
	halo.mesh = hq
	halo.position = sun.basis.z * 2900.0
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # jinak by zastínil celou scénu
	halo.top_level = false
	add_child(halo)


# --- Trať ------------------------------------------------------------------

func _build_track() -> void:
	_origin = track.global_position
	_total = track.get_length()
	var baked := track.curve.get_baked_points()
	if not track.open_track and baked.size() > 2:
		baked.remove_at(baked.size() - 1)  # poslední = první
	# Skutečná ujetá vzdálenost každého vzorku (výška se bere z get_height(offset);
	# dřív se offset počítal rovnoměrně a o pár metrů ujížděl => auto pod mostovkou).
	var cum := PackedFloat32Array()
	var acc := 0.0
	for k in baked.size():
		if k > 0:
			acc += baked[k].distance_to(baked[k - 1])
		cum.append(acc)
	_pts_off.clear()
	# Rozjezd před startem: rovný úsek se zdmi a obrubníky (jen vizuálně, záporné offsety),
	# aby za autem nekončila silnice uprostřed písku.
	if track.open_track and baked.size() > 2:
		var back := (baked[0] - baked[mini(2, baked.size() - 1)]).normalized()
		for k in range(RUNUP_STEPS, 0, -1):
			_pts.append(baked[0] + back * RUNUP_STEP_PX * float(k))
			_pts_off.append(-RUNUP_STEP_PX * float(k))
	for i in range(0, baked.size(), STRIDE):
		_pts.append(baked[i])
		_pts_off.append(cum[i])
	# Otevřená trať: koncový bod musí být v mesh vždy (jinak by končila o kus před cílem).
	var last := baked.size() - 1
	if track.open_track and last % STRIDE != 0:
		_pts.append(baked[last])
		_pts_off.append(cum[last])
	var n := _pts.size()
	if n < 3:
		return
	_nrm.resize(n)
	_tan.resize(n)
	_off.resize(n)
	_h.resize(n)
	var lo := _pts[0]
	var hi := _pts[0]
	for i in n:
		var prev_i := (i - 1 + n) % n
		var next_i := (i + 1) % n
		if track.open_track:
			prev_i = maxi(i - 1, 0)
			next_i = mini(i + 1, n - 1)
		var t := (_pts[next_i] - _pts[prev_i]).normalized()
		_tan[i] = t
		_nrm[i] = Vector2(-t.y, t.x)
		_off[i] = _pts_off[i]
		_h[i] = track.get_height(maxf(_off[i], 0.0))
		lo = lo.min(_pts[i])
		hi = hi.max(_pts[i])
	var c2 := (lo + hi) * 0.5 + _origin
	_center = Vector3(c2.x, 0.0, c2.y) * PX_TO_M
	_radius = maxf(hi.x - lo.x, hi.y - lo.y) * PX_TO_M * 0.5

	var hw := track.half_width
	var cw := track.curb_width
	var rw := track.runoff_width
	var a := hw - cw
	var up := Vector3.UP
	var road := SurfaceTool.new()  # osvětlená geometrie (vertex color)
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var neon := SurfaceTool.new()  # svítící (unshaded) pruhy a šipky
	neon.begin(Mesh.PRIMITIVE_TRIANGLES)
	var asph_st := SurfaceTool.new()  # asfalt s UV (textura se stopami pneumatik)
	asph_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Otevřená trať nemá spojku konec → začátek (segmenty jen mezi sousedy).
	var segs := n if not track.open_track else n - 1
	var th_runoff: Color = _theme()["runoff"]
	var th_wall: Color = _theme()["wall"]
	for i in segs:
		var j := (i + 1) % n
		var asph := (ASPHALT_A if (i / 6) % 2 == 0 else ASPHALT_B) * ASPHALT_BRIGHT
		# u = napříč (0–1 přes asfalt), v = ujetá vzdálenost / délka dlaždice textury.
		var v0 := _off[i] * PX_TO_M / ASPHALT_TILE_M
		var v1 := (_off[i] + _p(i, 0.0, 0.0).distance_to(_p(j, 0.0, 0.0)) / PX_TO_M) * PX_TO_M / ASPHALT_TILE_M
		var pa := _p(i, -a, 0.0)
		var pb := _p(i, a, 0.0)
		var pc := _p(j, -a, 0.0)
		var pd := _p(j, a, 0.0)
		Scenery3D.tri(asph_st, pa, pb, pc, up, asph, asph, asph, Vector2(0, v0), Vector2(1, v0), Vector2(0, v1))
		Scenery3D.tri(asph_st, pb, pd, pc, up, asph, asph, asph, Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
		# Neonové okraje (modré) a pruhy jízdních pruhů (fialové, čárkované).
		for s: float in [-1.0, 1.0]:
			_q(neon, _p(i, s * (a - 6.0), 0.05), _p(i, s * (a - 12.0), 0.05),
				_p(j, s * (a - 6.0), 0.05), _p(j, s * (a - 12.0), 0.05), up, NEON_BLUE)
			if (i / 5) % 3 != 2:
				_q(neon, _p(i, s * a * 0.45 - 2.5, 0.05), _p(i, s * a * 0.45 + 2.5, 0.05),
					_p(j, s * a * 0.45 - 2.5, 0.05), _p(j, s * a * 0.45 + 2.5, 0.05), up, NEON_PURPLE)
		if (i / 4) % 2 == 0:
			_q(road, _p(i, -1.5, 0.06), _p(i, 1.5, 0.06), _p(j, -1.5, 0.06), _p(j, 1.5, 0.06), up, WHITE)
		var stripe := RED if (i / 3) % 2 == 0 else WHITE
		var wall_col: Color = th_wall if (i / 4) % 2 == 0 else WHITE
		for s: float in [-1.0, 1.0]:
			_q(road, _p(i, s * a, 0.04), _p(i, s * hw, 0.04), _p(j, s * a, 0.04), _p(j, s * hw, 0.04), up, stripe)
			# Výjezd: betonový pás (u nadjezdu je to krajnice mostovky).
			_q(road, _p(i, s * hw, 0.0), _p(i, s * (hw + rw), 0.0), _p(j, s * hw, 0.0),
				_p(j, s * (hw + rw), 0.0), up, th_runoff)
			var off: float = s * (hw + rw)
			var inward: Vector3 = -s * Vector3(_nrm[i].x, 0.0, _nrm[i].y)
			_q(road, _p(i, off, 0.0), _p(i, off, WALL_HEIGHT), _p(j, off, 0.0), _p(j, off, WALL_HEIGHT), inward, wall_col)
			# Neonová linka na horní hraně zdi (fialová / modrá podle strany).
			var wn := NEON_PURPLE if s > 0.0 else NEON_BLUE
			_q(neon, _p(i, off, WALL_HEIGHT + 0.02), _p(i, off + s * 4.0, WALL_HEIGHT + 0.02),
				_p(j, off, WALL_HEIGHT + 0.02), _p(j, off + s * 4.0, WALL_HEIGHT + 0.02), up, wn)
			# Bok mostovky.
			var outward := -inward
			_q(road, _p(i, off, 0.0), _p(i, off, -DECK_THICKNESS), _p(j, off, 0.0),
				_p(j, off, -DECK_THICKNESS), outward, Scenery3D.CONCRETE_DARK)
		# Spodek mostovky (vidět zespodu, když pod ním projíždíš).
		if _h[i] > 1.5 or _h[j] > 1.5:
			_q(road, _p(i, -(hw + rw), -DECK_THICKNESS), _p(i, hw + rw, -DECK_THICKNESS),
				_p(j, -(hw + rw), -DECK_THICKNESS), _p(j, hw + rw, -DECK_THICKNESS), -up,
				Scenery3D.CONCRETE_DARK)

	# Zrychlovače (nitro pady) přes celou šířku asfaltu, vzhled podle stylu trati.
	_build_boost_pads(road, neon)

	# Startovní čára a brána s cílovými vlajkami (u otevřené trati i cílová brána na konci).
	_start_line(road, START_GATE_PX, true)
	if track.open_track:
		_start_line(road, _total, false)
	_build_pillars(road)
	if not _is_sea():
		_build_stands(road)
	_build_gantries(road, neon)
	_build_lamps(road, neon)

	var asph_tex := Scenery3D.make_asphalt_textures()
	var asph_mat := StandardMaterial3D.new()
	asph_mat.vertex_color_use_as_albedo = true
	asph_mat.albedo_texture = asph_tex[0]
	asph_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# Světlejší (hrubší) zrno, stopy pneumatik jsou tmavší = lesklejší (roughness z téhož kanálu).
	asph_mat.roughness = 1.0
	asph_mat.roughness_texture = asph_tex[0]
	asph_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	asph_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ai := MeshInstance3D.new()
	ai.mesh = asph_st.commit()
	ai.material_override = asph_mat
	add_child(ai)

	var road_mat := StandardMaterial3D.new()
	road_mat.vertex_color_use_as_albedo = true
	road_mat.roughness = 0.9
	road_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = road.commit()
	mi.material_override = road_mat
	add_child(mi)

	var neon_mat := _neon_material()
	neon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ni := MeshInstance3D.new()
	ni.mesh = neon.commit()
	ni.material_override = neon_mat
	add_child(ni)

	_build_ground()
	if _is_sea():
		_build_sea()
	else:
		_build_canyon_and_city()


func _build_ground() -> void:
	var size := (_radius + 3000.0) * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Scenery3D.make_seabed_texture() if _is_sea() else Scenery3D.make_sand_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.uv1_scale = Vector3(size / 160.0, size / 160.0, 1.0)
	mat.roughness = 1.0
	mat.albedo_color = _theme()["ground_tint"]
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = mat
	mi.position = Vector3(_center.x, -0.15, _center.z)
	add_child(mi)


# --- Kaňon a město --------------------------------------------------------

func _build_canyon_and_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var rocks := SurfaceTool.new()
	rocks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var towers := SurfaceTool.new()
	towers.begin(Mesh.PRIMITIVE_TRIANGLES)
	var neon := SurfaceTool.new()
	neon.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Skály: kruh okolo trati, hustší na „západní“ polovině (kaňon vlevo).
	var r0 := _radius + 160.0
	for i in 60:
		var ang := TAU * i / 60.0 + rng.randf_range(-0.03, 0.03)
		var west := 0.5 + 0.5 * cos(ang - PI)  # 1 = západ, 0 = východ
		var dist := r0 + rng.randf_range(0.0, 380.0) + (1.0 - west) * 500.0
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var w := rng.randf_range(60.0, 190.0)
		var hgt := rng.randf_range(50.0, 190.0) * (0.45 + 0.7 * west)
		Scenery3D.rock(rocks, pos, rng, w, hgt)

	# Město: východní polovina, za kaňonem a částečně mezi skalami.
	for i in 240:
		var ang := TAU + rng.randf_range(-1.9, 1.9)  # kolem východu
		var dist := r0 + 380.0 + rng.randf_range(0.0, 1000.0)
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var w := rng.randf_range(22.0, 60.0)
		var hgt := rng.randf_range(45.0, 170.0) + (dist - r0) * rng.randf_range(0.0, 0.2)
		var yaw := ang + rng.randf_range(-0.2, 0.2)
		var t := Vector3(cos(yaw), 0.0, sin(yaw))
		var nn := Vector3(-sin(yaw), 0.0, cos(yaw))
		var d := w * rng.randf_range(0.7, 1.2)
		var tint := Color(0.75, 0.7, 0.75).lerp(Color(1.0, 0.8, 0.6), rng.randf())
		var top := rng.randf_range(0.8, 1.0)
		Scenery3D.obox(towers, pos, t, nn, w, hgt, d, top, tint, tint, Vector2(48.0, 96.0))
		var roof := pos + Vector3.UP * hgt
		# Ustupující horní patro.
		if rng.randf() < 0.4:
			var h2 := hgt * rng.randf_range(0.25, 0.5)
			Scenery3D.obox(towers, roof, t, nn, w * top * 0.6, h2, d * top * 0.6, 0.85,
				tint, tint, Vector2(48.0, 96.0))
			roof += Vector3.UP * h2
		# Anténa s červeným světlem.
		if rng.randf() < 0.5:
			Scenery3D.obox(towers, roof, t, nn, 0.8, 18.0, 0.8, 0.3, tint * 0.5, tint * 0.5)
			Scenery3D.obox(neon, roof + Vector3.UP * 18.0, t, nn, 1.6, 1.6, 1.6, 1.0,
				Color(1.9, 0.15, 0.1), Color(1.9, 0.15, 0.1))
		# Svítící svislá hrana na každém pátém věžáku.
		if i % 5 == 0:
			var corner := pos + t * w * 0.5 + nn * d * 0.5
			var ec := Color(0.4, 1.4, 1.7) if i % 2 == 0 else Color(1.5, 0.4, 1.6)
			Scenery3D.obox(neon, corner, t, nn, 0.7, hgt * 0.92, 0.7, 1.0, ec, ec)
		if i % 3 == 0:
			var tip := pos + Vector3.UP * hgt
			Scenery3D.obox(neon, tip, t, nn, 3.0, 22.0, 3.0, 0.2,
				Color(0.4, 1.4, 1.6), Color(1.4, 0.5, 1.6))

	# Balvany a kaktusy u trati (nikdy na ní: hlídá se vzdálenost od středové čáry).
	var lo3 := _center - Vector3(_radius * 1.3, 0.0, _radius * 1.3)
	var span := _radius * 2.6
	var placed := 0
	var tries := 0
	while placed < 150 and tries < 4000:
		tries += 1
		var q := Vector3(lo3.x + rng.randf() * span, 0.0, lo3.z + rng.randf() * span)
		var p2 := Vector2(q.x, q.z) / PX_TO_M - _origin
		var best := INF
		for k in range(0, _pts.size(), 3):
			best = minf(best, _pts[k].distance_squared_to(p2))
		var lim := track.half_width + track.runoff_width + 120.0
		if best < lim * lim or best > 2200.0 * 2200.0:
			continue
		if placed % 3 == 0:
			Scenery3D.cactus(rocks, q, rng)
		else:
			Scenery3D.rock(rocks, q, rng, rng.randf_range(3.0, 11.0), rng.randf_range(2.0, 8.0))
		placed += 1

	# Vzdálené vícepatrové dálnice mezi věžáky.
	for k in 3:
		var ang := PI + rng.randf_range(-1.3, 1.3) + PI
		var dist := r0 + 600.0 + rng.randf_range(0.0, 500.0)
		var mid := _center + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var dir := Vector3(-sin(ang), 0.0, cos(ang))
		var perp := Vector3(cos(ang), 0.0, sin(ang))
		var lvl := 30.0 + k * 14.0
		Scenery3D.obox(towers, mid + Vector3.UP * lvl, dir, perp, 700.0, 3.0, 16.0, 1.0,
			Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE_DARK)
		for s: float in [-1.0, 1.0]:
			Scenery3D.obox(neon, mid + Vector3.UP * (lvl + 3.0) + perp * s * 7.0, dir, perp, 700.0,
				0.4, 0.6, 1.0, NEON_BLUE, NEON_BLUE)
		for q in range(-3, 4, 2):
			Scenery3D.obox(towers, mid + dir * (q * 100.0), dir, perp, 6.0, lvl, 6.0, 1.0,
				Scenery3D.CONCRETE, Scenery3D.CONCRETE)

	var rock_mat := StandardMaterial3D.new()
	rock_mat.vertex_color_use_as_albedo = true
	rock_mat.roughness = 1.0
	Comic3D.toon(rock_mat, false)
	var ri := MeshInstance3D.new()
	ri.mesh = rocks.commit()
	ri.material_override = rock_mat
	add_child(ri)

	var tower_mat := StandardMaterial3D.new()
	tower_mat.vertex_color_use_as_albedo = true
	var wtex := Scenery3D.make_window_texture(7)
	tower_mat.albedo_texture = wtex
	tower_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	tower_mat.emission_enabled = true
	tower_mat.emission_texture = wtex
	tower_mat.emission_energy_multiplier = 1.6
	tower_mat.roughness = 0.8
	var ti := MeshInstance3D.new()
	ti.mesh = towers.commit()
	ti.material_override = tower_mat
	add_child(ti)

	var neon_mat := _neon_material()
	var nm := MeshInstance3D.new()
	nm.mesh = neon.commit()
	nm.material_override = neon_mat
	add_child(nm)



# --- Podmoří (trať Undersea) -------------------------------------------------

const CORAL_COLORS := [
	Color(1.0, 0.35, 0.5), Color(1.0, 0.55, 0.2), Color(0.75, 0.35, 0.95),
	Color(0.75, 0.95, 0.3), Color(0.3, 0.85, 0.95), Color(1.0, 0.8, 0.3),
]
const SEA_ROCK_DARK := Color(0.08, 0.16, 0.26)
const SEA_ROCK_MID := Color(0.2, 0.38, 0.48)
const SEA_ROCK_LIGHT := Color(0.45, 0.7, 0.72)


func _is_sea() -> bool:
	return TrackLayouts.info(track.track_id).get("theme", "") == "sea"


func _build_sea() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711
	var reef := SurfaceTool.new()
	reef.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Vzdálené skalní věže a útesy dokola, na patě porostlé obřími korály.
	var r0 := _radius + 160.0
	for i in 48:
		var ang := TAU * i / 48.0 + rng.randf_range(-0.04, 0.04)
		var dist := r0 + rng.randf_range(0.0, 900.0)
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var w := rng.randf_range(50.0, 170.0)
		var hgt := rng.randf_range(40.0, 170.0)
		Scenery3D.rock_c(reef, pos, rng, w, hgt, SEA_ROCK_DARK, SEA_ROCK_MID, SEA_ROCK_LIGHT)
		for k in rng.randi_range(2, 5):
			var q := pos + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * w * 0.7
			Scenery3D.coral_branch(reef, glow, q, rng, CORAL_COLORS[rng.randi() % CORAL_COLORS.size()],
				rng.randf_range(10.0, 26.0))
	# Lesy řas v dálce.
	for i in 50:
		var ang2 := rng.randf() * TAU
		var dist2 := r0 + rng.randf_range(100.0, 1100.0)
		Scenery3D.kelp(reef, _center + Vector3(cos(ang2), 0.0, sin(ang2)) * dist2, rng, rng.randf_range(20.0, 45.0))

	# Útes u trati (nikdy na ní: hlídá se vzdálenost od středové čáry).
	var lo3 := _center - Vector3(_radius * 1.3, 0.0, _radius * 1.3)
	var span := _radius * 2.6
	var placed := 0
	var tries := 0
	var vents: Array = []
	while placed < 380 and tries < 9000:
		tries += 1
		var q2 := Vector3(lo3.x + rng.randf() * span, 0.0, lo3.z + rng.randf() * span)
		var p2 := Vector2(q2.x, q2.z) / PX_TO_M - _origin
		var best := INF
		for k in range(0, _pts.size(), 3):
			best = minf(best, _pts[k].distance_squared_to(p2))
		var lim := track.half_width + track.runoff_width + 120.0  # mimo skleněný tubus
		if best < lim * lim or best > 1500.0 * 1500.0:
			continue
		var col: Color = CORAL_COLORS[rng.randi() % CORAL_COLORS.size()]
		var kind := rng.randf()
		if kind < 0.36:
			for j in rng.randi_range(2, 5):
				Scenery3D.coral_branch(reef, glow, q2 + Vector3(rng.randf_range(-1.8, 1.8), 0.0, rng.randf_range(-1.8, 1.8)),
					rng, col.lerp(CORAL_COLORS[rng.randi() % CORAL_COLORS.size()], 0.3), rng.randf_range(2.5, 7.0))
		elif kind < 0.52:
			Scenery3D.coral_table(reef, q2, rng, col, rng.randf_range(4.0, 11.0))
		elif kind < 0.66:
			Scenery3D.coral_fan(reef, q2, rng, col, rng.randf_range(3.0, 7.0))
		elif kind < 0.86:
			for j in rng.randi_range(2, 4):
				Scenery3D.kelp(reef, q2 + Vector3(rng.randf_range(-1.5, 1.5), 0.0, rng.randf_range(-1.5, 1.5)),
					rng, rng.randf_range(6.0, 15.0))
		else:
			Scenery3D.rock_c(reef, q2, rng, rng.randf_range(3.0, 11.0), rng.randf_range(2.0, 8.0),
				SEA_ROCK_DARK, SEA_ROCK_MID, SEA_ROCK_LIGHT)
		if placed % 24 == 0:
			vents.append(q2)
		placed += 1

	_build_sea_tube(reef, glow)

	var reef_mat := StandardMaterial3D.new()
	reef_mat.vertex_color_use_as_albedo = true
	reef_mat.roughness = 1.0
	Comic3D.toon(reef_mat, false)
	var ri := MeshInstance3D.new()
	ri.mesh = reef.commit()
	ri.material_override = reef_mat
	add_child(ri)

	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.vertex_color_use_as_albedo = true
	var gi := MeshInstance3D.new()
	gi.mesh = glow.commit()
	gi.material_override = glow_mat
	add_child(gi)

	_build_light_shafts(rng)

	# Hejna rybek podél trati (střídavě po obou stranách) a bubliny z trhlin ve dně.
	var schools: Array = []
	var centerline := PackedVector2Array()
	var co := 0.0
	while co <= _total:
		var cp := _at(co, 0.0, 0.0)
		centerline.append(Vector2(cp.x, cp.z))
		co += 100.0
	for k in 16:
		var o := _total * (k + rng.randf_range(0.1, 0.9)) / 16.0
		var side := 1.0 if k % 2 == 0 else -1.0
		# Hejno smí plavat jen VENKU: celá jeho oběžná dráha musí být za tubusem
		# (i u jiných částí trati, kam se kroutí). Když se nevejde, hledá se dál od trati.
		var base_lat := track.half_width + track.runoff_width + rng.randf_range(120.0, 320.0)
		for attempt in 6:
			var cand := _at(o, side * (base_lat + attempt * 150.0), 0.0)
			if _orbit_clear(cand, centerline, 40.0):
				schools.append(cand)
				break
	var life := SeaLife3D.new()
	add_child(life)
	life.setup(schools, vents, _center, _radius, 4242, _tube_centers(), TUBE_R)


## Středy tubusu podél trati (každých ~8 m) – dráhy rybek u skla.
func _tube_centers() -> PackedVector3Array:
	var out := PackedVector3Array()
	var last := -1.0e9
	for i in _pts.size():
		if _off[i] - last >= TUBE_STEP:
			out.append(_p(i, 0.0, TUBE_CY))
			last = _off[i]
	return out


## Poškození tubusu při nárazu do zdi: prasklina ve skle na straně nárazu a bublinky
## prosakující ven. `world_pos` = poloha auta ve 3D. Jen na tratích s tubusem.
func tube_damage(world_pos: Vector3, impact: float) -> void:
	if not _is_sea() or _pts.size() < 3:
		return
	var best := 0
	var bd := INF
	var p2 := Vector2(world_pos.x, world_pos.z)
	for i in range(0, _pts.size(), 2):
		var q := _p(i, 0.0, 0.0)
		var d := Vector2(q.x, q.z).distance_squared_to(p2)
		if d < bd:
			bd = d
			best = i
	var nxt := mini(best + 1, _pts.size() - 1)
	var prv := maxi(best - 1, 0)
	var c := _p(best, 0.0, TUBE_CY)
	var lat := (p2 - Vector2(c.x, c.z)).dot(_nrm[best])
	var ang := 0.35 if lat >= 0.0 else PI - 0.35
	var at := _tube_pt(best, ang, TUBE_R - 0.1)
	var tg := (_p(nxt, 0.0, 0.0) - _p(prv, 0.0, 0.0)).normalized()
	var out := (at - c).normalized()
	var up := out.cross(tg).normalized()
	# Hvězdicovitá prasklina: paprsky s lomem, tenké dvojité proužky (z obou stran vidět).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var scale := clampf(impact / 400.0, 0.6, 1.4)
	var col := Color(0.85, 1.0, 1.0)
	for k in rng.randi_range(6, 9):
		var a := TAU * k / 7.0 + rng.randf_range(-0.3, 0.3)
		var dir := (tg * cos(a) + up * sin(a)).normalized()
		var perp := out.cross(dir).normalized()
		var pt := at
		var len_total := rng.randf_range(1.5, 4.5) * scale
		var segs := 3
		for sgi in segs:
			var nd := (dir + perp * rng.randf_range(-0.45, 0.45)).normalized()
			var nxt_pt := pt + nd * (len_total / segs)
			var w := 0.05 * (1.0 - float(sgi) / segs)
			Scenery3D.quad(st, pt + perp * w, pt - perp * w, nxt_pt + perp * w * 0.6, nxt_pt - perp * w * 0.6,
				out, col, col)
			pt = nxt_pt
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1, 1, 1, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.add_to_group("tube_crack")
	add_child(mi)
	# Nejvýš 12 prasklin najednou, nejstarší mizí.
	var cracks := get_tree().get_nodes_in_group("tube_crack")
	if cracks.size() > 12:
		cracks[0].queue_free()
	# Bublinky prosakující ven a stoupající vzhůru.
	var bub := CPUParticles3D.new()
	bub.position = at + out * 0.3
	bub.amount = 14
	bub.lifetime = 2.4
	bub.one_shot = true
	bub.explosiveness = 0.15
	bub.direction = Vector3.UP
	bub.spread = 35.0
	bub.initial_velocity_min = 1.0
	bub.initial_velocity_max = 3.0
	bub.gravity = Vector3(0, 2.5, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	sm.radial_segments = 6
	sm.rings = 3
	bub.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color = Color(0.75, 0.97, 1.0, 0.5)
	bub.material_override = bm
	add_child(bub)
	bub.emitting = true
	get_tree().create_timer(3.5).timeout.connect(bub.queue_free)


## Smaže praskliny (restart jízdy).
func clear_tube_damage() -> void:
	for n in get_tree().get_nodes_in_group("tube_crack"):
		n.queue_free()


## True, když oběžná dráha hejna kolem `c` (max. poloměr ~35 m) nikde nezasáhne
## do vzdálenosti `min_d` od osy trati (tubus má poloměr TUBE_R) .
func _orbit_clear(c: Vector3, centerline: PackedVector2Array, min_d: float) -> bool:
	var reach := 36.0
	var need := (min_d + reach) * (min_d + reach)
	var c2 := Vector2(c.x, c.z)
	for q in centerline:
		if q.distance_squared_to(c2) < need:
			# Blízko: ověř skutečné body dráhy.
			for s in 16:
				var a := TAU * s / 16.0
				for rr: float in [reach, 0.0]:
					var pt := c2 + Vector2(cos(a), sin(a)) * rr
					if pt.distance_squared_to(q) < min_d * min_d:
						return false
	return true


## Bod na obvodu tubusu: index bodu trati, úhel (0 = pravý bok, PI/2 = strop), poloměr (m).
func _tube_pt(i: int, ang: float, r: float) -> Vector3:
	return _p(i, cos(ang) * r / PX_TO_M, TUBE_CY + sin(ang) * r)


## Skleněný tubus kolem celé trati: průhledný plášť, ocelová žebra každých ~32 m
## a svítící pásy podél boků. Voda a útes jsou všude okolo; uvnitř je auto "na suchu".
## `solid` = osvětlená geometrie (žebra), `neon` = svítící (unshaded) pásy.
func _build_sea_tube(solid: SurfaceTool, neon: SurfaceTool) -> void:
	var idx: Array[int] = []
	var last := -1.0e9
	for i in _pts.size():
		if _off[i] - last >= TUBE_STEP:
			idx.append(i)
			last = _off[i]
	if idx.size() < 2:
		return
	if idx[idx.size() - 1] != _pts.size() - 1:
		idx.append(_pts.size() - 1)
	# Plášť začíná a končí v úrovni dna (kružnice protíná rovinu y = 0).
	var a_start := -asin(TUBE_CY / TUBE_R)
	var span := PI - 2.0 * a_start
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gcol := Color(0.45, 0.95, 1.0, 0.1)
	var steel := Color(0.1, 0.2, 0.28)
	var steel_lit := Color(0.22, 0.4, 0.5)
	var cyan := Color(0.3, 1.6, 1.5)
	var ice := Color(0.7, 1.4, 1.8)
	for k in idx.size() - 1:
		var i: int = idx[k]
		var j: int = idx[k + 1]
		for s in TUBE_SEG:
			var a0 := a_start + span * s / TUBE_SEG
			var a1 := a_start + span * (s + 1) / TUBE_SEG
			Scenery3D.quad(glass, _tube_pt(i, a0, TUBE_R), _tube_pt(i, a1, TUBE_R),
				_tube_pt(j, a0, TUBE_R), _tube_pt(j, a1, TUBE_R), Vector3.UP, gcol, gcol)
		# Svítící pásy podél tubusu (úhly 36°, 144° a strop).
		for pair: Array in [[PI * 0.2, cyan], [PI * 0.8, cyan], [PI * 0.5, ice]]:
			var am: float = pair[0]
			var c: Color = pair[1]
			var w := 0.025 if am == PI * 0.5 else 0.035
			Scenery3D.quad(neon, _tube_pt(i, am - w, TUBE_R - 0.15), _tube_pt(i, am + w, TUBE_R - 0.15),
				_tube_pt(j, am - w, TUBE_R - 0.15), _tube_pt(j, am + w, TUBE_R - 0.15), Vector3.UP, c, c)
		# Žebro (oblouk) každé 4. okénko.
		if k % 4 != 0:
			continue
		var f := Vector3(_tan[i].x, 0.0, _tan[i].y) * 0.6
		for s in TUBE_SEG:
			var a0 := a_start + span * s / TUBE_SEG
			var a1 := a_start + span * (s + 1) / TUBE_SEG
			var am := (a0 + a1) * 0.5
			var out := Vector3(_nrm[i].x * cos(am), sin(am), _nrm[i].y * cos(am)).normalized()
			var ro := TUBE_R + 0.6
			Scenery3D.quad(solid, _tube_pt(i, a0, ro) + f, _tube_pt(i, a1, ro) + f,
				_tube_pt(i, a0, ro) - f, _tube_pt(i, a1, ro) - f, out, steel, steel)
			Scenery3D.quad(solid, _tube_pt(i, a0, TUBE_R) + f, _tube_pt(i, a1, TUBE_R) + f,
				_tube_pt(i, a0, TUBE_R) - f, _tube_pt(i, a1, TUBE_R) - f, -out, steel_lit, steel_lit)
			for sg: float in [-1.0, 1.0]:
				Scenery3D.quad(solid, _tube_pt(i, a0, TUBE_R) + f * sg, _tube_pt(i, a1, TUBE_R) + f * sg,
					_tube_pt(i, a0, ro) + f * sg, _tube_pt(i, a1, ro) + f * sg,
					Vector3(_tan[i].x, 0.0, _tan[i].y) * sg, steel_lit, steel_lit)
			# Neonový proužek uprostřed vnitřní strany žebra.
			var g := f * 0.3
			Scenery3D.quad(neon, _tube_pt(i, a0, TUBE_R - 0.04) + g, _tube_pt(i, a1, TUBE_R - 0.04) + g,
				_tube_pt(i, a0, TUBE_R - 0.04) - g, _tube_pt(i, a1, TUBE_R - 0.04) - g, -out, cyan, cyan)
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.vertex_color_use_as_albedo = true
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gi := MeshInstance3D.new()
	gi.mesh = glass.commit()
	gi.material_override = gmat
	add_child(gi)


## Světelné paprsky shora (aditivní průhledné pruhy, dole slábnou).
func _build_light_shafts(rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var ang := rng.randf() * TAU
		var dist := rng.randf() * (_radius + 300.0)
		var base := _center + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var lean := Vector3(28.0, 0.0, 12.0)
		var w := rng.randf_range(8.0, 22.0)
		for yaw in [0.0, PI * 0.5]:
			var d := Vector3(cos(yaw), 0.0, sin(yaw)) * w
			var top := base + Vector3.UP * 110.0 + lean
			Scenery3D.quad(st, base - d, base + d, top - d * 1.8, top + d * 1.8, Vector3.UP,
				Color(0.5, 0.95, 1.0, 0.0), Color(0.5, 0.95, 1.0, 0.07))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)


# --- Detaily trati ----------------------------------------------------------

## Bod trati: offset po trati (px), boční odsun (px), podélný posun (px), výška (m).
## Zaregistruje kruhovou překážku (sloup) u ujeté vzdálenosti `o` a příčné polohy `lat` (px).
func _add_obstacle(o: float, lat: float, radius_px: float) -> void:
	if car == null:
		return
	var xf := track.curve.sample_baked_with_rotation(fposmod(o, _total))
	car.obstacle_pos.append(xf.origin + xf.y.normalized() * lat + track.global_position)
	car.obstacle_radius.append(radius_px)


func _at(offset: float, lat: float, y: float) -> Vector3:
	var o := clampf(offset, 0.0, _total) if track.open_track else fposmod(offset, _total)
	var xf := track.curve.sample_baked_with_rotation(o)
	var q := xf.origin + xf.y.normalized() * lat + _origin
	return Vector3(q.x * PX_TO_M, track.get_height(o) + y, q.y * PX_TO_M)


## Zrychlovače: texturovaný pás přes celou šířku asfaltu (délka 2 × SplineTrack.BOOST_HALF_PX) a po
## stranách nízké sloupky se svítícím pruhem. Textura i barvy jsou v `THEMES[..]["boost"]` (jeden vzor).
func _build_boost_pads(road: SurfaceTool, neon: SurfaceTool) -> void:
	if track.boost_offsets.is_empty():
		return
	var th: Dictionary = _theme()["boost"]
	var a := track.half_width - track.curb_width
	var half := SplineTrack.BOOST_HALF_PX
	var pad := SurfaceTool.new()
	pad.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 6
	var white := Color(1, 1, 1)
	var post_col: Color = th["post"]
	for o in track.boost_offsets:
		for k in SEGS:
			var o0 := o + half - 2.0 * half * k / SEGS  # vpředu v = 0
			var o1 := o + half - 2.0 * half * (k + 1) / SEGS
			var v0 := float(k) / SEGS
			var v1 := float(k + 1) / SEGS
			var a0 := _at(o0, -a, 0.075)
			var b0 := _at(o0, a, 0.075)
			var a1 := _at(o1, -a, 0.075)
			var b1 := _at(o1, a, 0.075)
			Scenery3D.tri(pad, a0, b0, a1, Vector3.UP, white, white, white, Vector2(0, v0), Vector2(1, v0), Vector2(0, v1))
			Scenery3D.tri(pad, b0, b1, a1, Vector3.UP, white, white, white, Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
		var f := _frame_at(o)
		var t: Vector3 = f[1]
		var n: Vector3 = f[2]
		for sd: float in [-1.0, 1.0]:
			var pb := _at(o, sd * (track.half_width + 2.0), 0.0)
			Scenery3D.obox(road, pb, t, n, half * 0.2, 1.1, 0.9, 0.85,
				Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE_DARK)
			Scenery3D.obox(neon, pb + Vector3.UP * 1.12, t, n, half * 0.18, 0.08, 0.5, 1.0, post_col, post_col)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = Scenery3D.make_boost_texture(th)
	mat.albedo_color = Color(1.25, 1.25, 1.25)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = pad.commit()
	mi.material_override = mat
	add_child(mi)


## Startovní/cílová brána v ujeté vzdálenosti `o` (px): bílý pruh na trati + brána s šachovnicí.
func _start_line(st: SurfaceTool, o: float, is_start: bool) -> void:
	var a := track.half_width - track.curb_width
	var f := _frame_at(o)
	var t0: Vector3 = f[1]
	var n0: Vector3 = f[2]
	var sgn := 1.0 if is_start else -1.0  # start: pruh dopředu; cíl: pruh dozadu (před cílem)
	Scenery3D.quad(st, _at(o, -a, 0.07), _at(o, a, 0.07), _at(o + 20.0 * sgn, -a, 0.07),
		_at(o + 20.0 * sgn, a, 0.07), Vector3.UP, WHITE, WHITE)
	# Brána: dva sloupy a nad nimi pruh s šachovnicí (samostatný mesh).
	var post_lat := track.half_width + track.runoff_width * 0.6
	var h := 7.0
	for s: float in [-1.0, 1.0]:
		var p := _at(o, s * post_lat, 0.0)
		_add_obstacle(o, s * post_lat, 9.0)
		Scenery3D.obox(st, p, t0, n0, 1.6, h, 1.6, 1.0, Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE)
	var left := _at(o, -post_lat, h)
	var right := _at(o, post_lat, h)
	var beam_n := (right - left).normalized()
	Scenery3D.obox(st, (left + right) * 0.5 - Vector3.UP * 1.2, t0, beam_n, 1.6, 1.8,
		left.distance_to(right), 1.0, RED, RED)
	# Startovní semafor: tmavé pouzdro na přední straně trámu a čtyři lampy (viz start_lights).
	if is_start:
		var ctr := _at(o, 0.0, h)
		Scenery3D.obox(st, ctr + Vector3.UP * -1.25 - t0 * 0.95, t0, n0, 0.35, 1.9, 8.6, 1.0,
			Color(0.03, 0.03, 0.05), Color(0.05, 0.05, 0.08))
		_start_lamps.clear()
		for k in 4:
			var lamp := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.72
			sm.height = 1.44
			sm.radial_segments = 8
			sm.rings = 4
			lamp.mesh = sm
			lamp.position = ctr + Vector3.UP * -0.3 - t0 * 1.15 + n0 * (float(k) - 1.5) * 2.0
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var lm := StandardMaterial3D.new()
			lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lm.disable_fog = true
			lamp.material_override = lm
			add_child(lamp)
			_start_lamps.append(lm)
		start_lights(0)
	# Cílová šachovnice jako samostatný trojúhelníkový pár s UV.
	var chk := SurfaceTool.new()
	chk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bl := left - Vector3.UP * 3.0 - t0 * 0.9
	var br := right - Vector3.UP * 3.0 - t0 * 0.9
	var tl := left - Vector3.UP * 1.2 - t0 * 0.9
	var tr := right - Vector3.UP * 1.2 - t0 * 0.9
	Scenery3D.quad(chk, bl, br, tl, tr, -t0, WHITE, WHITE, Vector2(8.0, 1.0))
	var cm := StandardMaterial3D.new()
	cm.albedo_texture = Scenery3D.make_checker_texture()
	cm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	cm.vertex_color_use_as_albedo = true
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.texture_repeat = true
	var cmi := MeshInstance3D.new()
	cmi.mesh = chk.commit()
	cmi.material_override = cm
	add_child(cmi)


## Betonové pilíře pod zvýšenými úseky.
func _build_pillars(st: SurfaceTool) -> void:
	var n := _pts.size()
	# Spodní větev trati, která nadjezdem prochází – tam pilíře stavět nelze.
	var under := PackedVector2Array()
	if track.under_offset >= 0.0:
		var o := track.under_offset - 2000.0
		while o <= track.under_offset + 2000.0:
			under.append(track.curve.sample_baked(fposmod(o, _total)))
			o += 32.0
	var deck_half := track.half_width + track.runoff_width  # px, okraj mostovky
	var clear := deck_half + 60.0
	for i in range(0, n, 14):
		var h := _h[i]
		if h < 2.5:
			continue
		var blocked := false
		for u in under:
			if u.distance_to(_pts[i]) < clear + deck_half:
				blocked = true
				break
		if blocked:
			continue
		var t3 := Vector3(_tan[i].x, 0.0, _tan[i].y)
		var n3 := Vector3(_nrm[i].x, 0.0, _nrm[i].y)
		var base := _p(i, 0.0, 0.0)
		base.y = -0.1
		var height := h - DECK_THICKNESS + 0.1
		# Dvojice pilířů + příčník (ocelová konstrukce pod mostovkou).
		for s: float in [-1.0, 1.0]:
			# Pilíře stojí pod krajnicemi mostovky, ne uprostřed vozovky.
			var pb := base + n3 * s * (deck_half * PX_TO_M - 1.5)
			Scenery3D.obox(st, pb, t3, n3, 2.6, height, 2.2, 0.8, Scenery3D.CONCRETE_DARK,
				Scenery3D.CONCRETE)


## Tribuny a barevné davy na vnější straně trati (jen u země).
func _build_stands(st: SurfaceTool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var count := 14
	for k in count:
		var o := _total * (k + 0.3) / count
		if track.get_height(o) > 1.0 or track.get_height(o - 300.0) > 1.0 \
				or track.get_height(o + 300.0) > 1.0:
			continue
		var side := 1.0 if k % 2 == 0 else -1.0
		var lat := side * (track.half_width + track.runoff_width + 160.0)
		var base := _at(o, lat, 0.0)
		var tan3 := (_at(o + 10.0, lat, 0.0) - _at(o - 10.0, lat, 0.0))
		tan3.y = 0.0
		tan3 = tan3.normalized()
		var nrm3 := Vector3(-tan3.z, 0.0, tan3.x)
		for row in 4:
			var col := Color.from_hsv(rng.randf(), 0.7, 0.9)
			Scenery3D.obox(st, base + nrm3 * side * float(row) * 2.2, tan3, nrm3, 36.0,
				1.4 + row * 1.4, 2.2, 1.0, col.darkened(0.3), col)
		# Střecha na čtyřech sloupcích.
		Scenery3D.obox(st, base + nrm3 * side * 3.5 + Vector3.UP * 7.0, tan3, nrm3, 38.0, 0.4,
			10.0, 1.0, Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE)
		# Vlajkové tyče s šachovnicovými prapory.
		for q in 4:
			var po := base - tan3 * 16.0 + tan3 * q * 10.5 - nrm3 * side * 3.0
			Scenery3D.obox(st, po, tan3, nrm3, 0.25, 6.5, 0.25, 1.0, Scenery3D.CONCRETE_DARK,
				Scenery3D.CONCRETE_DARK)
			var fcol := RED if q % 2 == 0 else Color(0.2, 0.45, 1.0)
			Scenery3D.obox(st, po + Vector3.UP * 4.6 + tan3 * 0.7, tan3, nrm3, 1.4, 1.6, 0.06,
				1.0, fcol, fcol)


## Orientace trati v ujeté vzdálenosti: [střed (m), tečna, kolmice] ve vodorovné rovině.
func _frame_at(o: float) -> Array:
	var c := _at(o, 0.0, 0.0)
	var t := _at(o + 10.0, 0.0, 0.0) - _at(o - 10.0, 0.0, 0.0)
	t.y = 0.0
	t = t.normalized()
	return [c, t, Vector3(-t.z, 0.0, t.x)]


## Brány checkpointů (hranice sektorů, CHECKPOINTS - 1 bran): zelený neonový portál.
## Jiné brány na trati nejsou.
func _build_gantries(st: SurfaceTool, neon: SurfaceTool) -> void:
	for k in range(1, CHECKPOINTS):
		var o := _total * k / CHECKPOINTS
		var f := _frame_at(o)
		var c: Vector3 = f[0]
		var t: Vector3 = f[1]
		var n: Vector3 = f[2]
		var reach := (track.half_width + track.runoff_width * 0.5) * PX_TO_M
		var h := 9.5
		for sd: float in [-1.0, 1.0]:
			_add_obstacle(o, sd * reach / PX_TO_M, 7.0)
			Scenery3D.obox(st, c + n * reach * sd, t, n, 1.2, h, 1.2, 0.8,
				Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE)
			Scenery3D.obox(neon, c + n * reach * sd - t * 0.65, t, n, 0.1, h, 0.5, 1.0,
				CHECKPOINT_COL, CHECKPOINT_COL)
		Scenery3D.obox(st, c + Vector3.UP * h, t, n, 1.4, 1.1, reach * 2.0 + 1.2, 1.0,
			Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE_DARK)
		Scenery3D.obox(neon, c + Vector3.UP * (h - 0.05) - t * 0.75, t, n, 0.16, 0.16,
			reach * 2.0, 1.0, CHECKPOINT_COL, CHECKPOINT_COL)
		Scenery3D.obox(neon, c + Vector3.UP * (h + 3.2) - t * 0.75, t, n, 0.16, 0.16,
			reach * 2.0, 1.0, CHECKPOINT_COL, CHECKPOINT_COL)
		Scenery3D.obox(neon, c + Vector3.UP * (h + 1.65) - t * 0.75, t, n, 0.1, 1.5,
			reach * 2.0 - 1.0, 1.0, CHECKPOINT_COL.darkened(0.55), CHECKPOINT_COL.darkened(0.55))


## Sloupy veřejného osvětlení se žlutým světlem, střídavě po obou stranách.
func _build_lamps(st: SurfaceTool, neon: SurfaceTool) -> void:
	var n := _pts.size()
	var warm: Color = _theme()["lamp"]
	for i in range(6, n, 26):
		var sd := 1.0 if (i / 26) % 2 == 0 else -1.0
		var t3 := Vector3(_tan[i].x, 0.0, _tan[i].y)
		var n3 := Vector3(_nrm[i].x, 0.0, _nrm[i].y)
		var base := _p(i, sd * (track.half_width + track.runoff_width + 6.0), 0.0)
		Scenery3D.obox(st, base, t3, n3, 0.22, 7.0, 0.22, 0.8, Scenery3D.CONCRETE_DARK,
			Scenery3D.CONCRETE_DARK)
		var arm := base + Vector3.UP * 7.0 - n3 * sd * 0.9
		Scenery3D.obox(st, base + Vector3.UP * 6.9, t3, n3, 0.15, 0.15, 1.8, 1.0,
			Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE_DARK)
		Scenery3D.obox(neon, arm - n3 * sd * 0.3 - Vector3.UP * 0.1, t3, n3, 0.6, 0.12, 0.5,
			1.0, warm, warm)


## Startovní semafor: `lit` rozsvítí tolik červených lamp zleva; `green` rozsvítí všechny zeleně
## a po ~1,2 s je zhasne (start závodu).
func start_lights(lit: int, green := false) -> void:
	for i in _start_lamps.size():
		var m := _start_lamps[i]
		if green:
			m.albedo_color = Color(0.3, 2.0, 0.55)
		elif i < lit:
			m.albedo_color = Color(1.0, 0.04, 0.02)
		else:
			m.albedo_color = Color(0.13, 0.03, 0.03)
	_green_t = 1.2 if green else 0.0


func _process(dt: float) -> void:
	if _green_t > 0.0:
		_green_t -= dt
		if _green_t <= 0.0:
			start_lights(0)


## Svítící (unshaded) materiál s HDR násobkem: hodnoty nad 1.0 rozsvítí glow, kde je zapnutý.
func _neon_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(NEON_GAIN, NEON_GAIN, NEON_GAIN)
	m.disable_fog = false
	return m


## Bod na kolmici k trati: i = index bodu, off = odsun v px, y = výška v m (nad středovou čárou).
func _p(i: int, off: float, y: float) -> Vector3:
	var q := _pts[i] + _nrm[i] * off + _origin
	return Vector3(q.x * PX_TO_M, y + _h[i], q.y * PX_TO_M)


## Čtyřúhelník a-b / c-d (a-b-d-c po obvodu), vždy správně otočený podle normály.
static func _q(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		normal: Vector3, color: Color) -> void:
	Scenery3D.quad(st, a, b, c, d, normal, color, color)
