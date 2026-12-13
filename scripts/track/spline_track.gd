@tool
class_name SplineTrack
extends TrackSurfaceProvider
## Trať definovaná kontrolními body uzavřené smyčky, vyhlazená do Curve2D
## (Catmull-Rom -> Bézier). Povrch i zdi se počítají ANALYTICKY ze vzdálenosti
## od středové čáry – bez kolizních tvarů a fyzikálního enginu:
##
##   |d| <= half_width - curb_width   -> asfalt
##   |d| <= half_width                -> obrubník
##   |d| <= half_width + runoff_width -> tráva (výjezd)
##   dál                              -> zeď
##
## Fáze 3 (generátor ze seedu) jen vyrobí control_points – vše ostatní platí.
## Pozn.: uzel trati neotáčej ani neškáluj (počítá se jen s posunem).

const DEFAULT_POINTS := [
	Vector2(0, 0), Vector2(1400, 0), Vector2(2200, -60), Vector2(2650, 250),
	Vector2(2600, 800), Vector2(2150, 1050), Vector2(1700, 850), Vector2(1350, 1150),
	Vector2(1500, 1650), Vector2(1100, 2000), Vector2(400, 1950), Vector2(-150, 1600),
	Vector2(-250, 1000), Vector2(-700, 700), Vector2(-650, 150), Vector2(-350, 0),
]

@export_group("Půdorys z obrázku")
## Id půdorysu z TrackLayouts (např. "canyon", "undersea"). Prázdné = generátor.
## Má přednost před generátorem.
@export var layout_id := ""
## Cílová délka okruhu z půdorysu (px; 10 px = 1 m). Půdorys se na ni přeškáluje.
@export var layout_length := 16000.0
## Nejmenší poloměr zatáčky u půdorysu (px). Menší než min_corner_radius: ostré
## zatáčky z obrázku zůstanou ostré (je třeba brzdit); jen se nikdy nezúží pod šířku trati.
@export var layout_min_radius := 200.0

@export_group("Nadjezd (osmička)")
## Výška nadjezdu nad spodní větví v místě křížení (m).
@export var bridge_height := 12.0
## Poloviční délka nájezdu na nadjezd po trati (px).
@export var bridge_half_length := 2400.0
## Výška vlnění trati mimo nadjezd (m, 0..hodnota nad zemí) – „horská dráha“.
@export var undulation := 1.5

@export_group("Generátor (trať projedeš celou na plný plyn)")
## Při spuštění hry vygeneruje trať ze seedu (jiný seed = jiná trať).
@export var use_generator := true
@export var seed_value := 1
## Nejmenší poloměr zatáčky (px). 560 => i nejostřejší zatáčka jde na plný plyn.
@export var min_corner_radius := 560.0
## Nejmenší délka okruhu (px; 10 px = 1 m).
@export var min_track_length := 16000.0
@export_group("Trať")
## Otevřená trať: start na začátku křivky, cíl na konci (nespojuje se do smyčky).
## U půdorysů z TrackLayouts se nastaví sám podle layout_id.
@export var open_track := false
## Id tratě pro ukládání ducha (user://ghost_<id>.dat) – každá trať má vlastního ducha.
@export var track_id := "track"
## Kontrolní body ve směru jízdy (uzavřená smyčka, poslední se spojí s prvním).
@export var control_points := PackedVector2Array(DEFAULT_POINTS):
	set(v):
		control_points = v
		_queue_rebuild()
## Délka Bézierových úchytů (1/6 = klasický Catmull-Rom, víc = kulatější).
@export_range(0.05, 0.4) var handle_scale := 0.18:
	set(v):
		handle_scale = v
		_queue_rebuild()
@export var half_width := 90.0:
	set(v):
		half_width = v
		_queue_rebuild()
@export var curb_width := 16.0:
	set(v):
		curb_width = v
		_queue_rebuild()
@export var runoff_width := 90.0:
	set(v):
		runoff_width = v
		_queue_rebuild()
## Jak daleko za startovní čarou auto startuje (px).
@export var start_offset_back := 140.0

@export_group("Povrchy (prázdné = výchozí)")
@export var asphalt_surface: SurfaceParams
@export var curb_surface: SurfaceParams
@export var grass_surface: SurfaceParams

const ASPHALT_COLOR := Color(0.19, 0.19, 0.21)
const RUNOFF_COLOR := Color(0.25, 0.45, 0.22)

var curve := Curve2D.new()
## Ujetá vzdálenost, kde je nadjezd (střed vrcholu); -1 = trať se nekříží.
var bridge_offset := -1.0
## Offset spodní větve v místě křížení.
var under_offset := -1.0
## Ujeté vzdálenosti (px), kde jsou na trati neonové boost šipky.
## Polovina délky zrychlovače (px); 50 px = 10 m dlouhý pás.
const BOOST_HALF_PX := 50.0
var boost_offsets := PackedFloat32Array()
var _crossing := false
var _visual_root: Node2D
var _rebuild_queued := false


func _ready() -> void:
	if not Engine.is_editor_hint():
		if asphalt_surface == null:
			asphalt_surface = SurfaceParams.asphalt()
		if curb_surface == null:
			curb_surface = SurfaceParams.curb()
		if grass_surface == null:
			grass_surface = SurfaceParams.grass()
	var clearance := (half_width + runoff_width) * 2.0 + 100.0
	if layout_id != "" and not Engine.is_editor_hint():
		if TrackLayouts.has_layout(layout_id):
			_crossing = TrackLayouts.allows_crossing(layout_id)
			if _crossing:
				clearance = 0.0
			_rebuild_queued = true
			open_track = TrackLayouts.is_open(layout_id)
			var base := TrackLayouts.get_points(layout_id)
			var base_len := build_curve(base, handle_scale, 8.0, not open_track).get_baked_length()
			var scaled := PackedVector2Array()
			for p in base:
				scaled.append(p * (layout_length / base_len))
			control_points = TrackGenerator.fit(scaled, layout_min_radius, layout_length,
				clearance, handle_scale, not open_track)
		else:
			push_warning("Neznámý layout_id '%s' (máme: %s)" % [layout_id, ", ".join(TrackLayouts.ids())])
	elif use_generator and not Engine.is_editor_hint():
		# Bez dalšího odloženého přestavění: _rebuild() níže proběhne hned.
		_rebuild_queued = true
		control_points = TrackGenerator.generate(seed_value, min_corner_radius,
			min_track_length, clearance, handle_scale)
	_rebuild()


func sample(world_pos: Vector2, out: TrackSample) -> void:
	var local := world_pos - global_position
	var offset := _closest_offset(local, out.progress)
	var xf := curve.sample_baked_with_rotation(offset)
	var delta := local - xf.origin
	var d := delta.length()
	out.progress = offset
	out.tangent = xf.x.normalized()
	out.lateral_distance = d
	out.side = 1.0 if out.tangent.cross(delta) >= 0.0 else -1.0
	out.outward = delta / d if d > 0.001 else out.tangent.orthogonal() * -1.0
	out.half_width = half_width
	out.wall_distance = half_width + runoff_width
	if d <= half_width - curb_width:
		out.surface = asphalt_surface
	elif d <= half_width:
		out.surface = curb_surface
	else:
		out.surface = grass_surface


func get_start_transform() -> Transform2D:
	var length := get_length()
	if length <= 0.0:
		return Transform2D(0.0, global_position)
	# Otevřená trať startuje na začátku křivky (start = offset 0), smyčka se needituje.
	var o := 0.0 if open_track else fposmod(length - start_offset_back, length)
	var xf := curve.sample_baked_with_rotation(o)
	return Transform2D(xf.get_rotation(), xf.origin + global_position)


func get_length() -> float:
	return curve.get_baked_length()


## Výška středové čáry (m) v ujeté vzdálenosti `offset`. Nadjezd = hladký kopec,
## mimo něj lehké vlnění. U tratí bez křížení je 0.
func get_height(offset: float) -> float:
	if bridge_offset < 0.0:
		return 0.0
	var total := get_length()
	var d := absf(fposmod(offset - bridge_offset + total * 0.5, total) - total * 0.5)
	var h := 0.0
	if d < bridge_half_length:
		h = bridge_height * 0.5 * (1.0 + cos(PI * d / bridge_half_length))
	# Vlnění jen nad zem (0..undulation), aby trať nikdy nezajela pod rovinu písku.
	return h + undulation * 0.5 * (1.0 + sin(TAU * 3.0 * offset / total))


## Nejbližší bod středové čáry. U křížící se trati se hledá jen v okolí posledního
## známého úseku (`hint`), jinak by auto na nadjezdu „přeskočilo“ na spodní větev.
func _closest_offset(local: Vector2, hint: float) -> float:
	if not _crossing:
		return curve.get_closest_offset(local)
	var total := get_length()
	var best := hint
	var best_d := INF
	var o := hint - 640.0
	while o <= hint + 640.0:
		var q := fposmod(o, total)
		var d := curve.sample_baked(q).distance_squared_to(local)
		if d < best_d:
			best_d = d
			best = q
		o += 16.0
	var lo := best - 16.0
	while lo <= best + 16.0:
		var q2 := fposmod(lo, total)
		var d2 := curve.sample_baked(q2).distance_squared_to(local)
		if d2 < best_d:
			best_d = d2
			best = q2
		lo += 2.0
	var lim := half_width + runoff_width + 150.0
	if best_d > lim * lim:
		return curve.get_closest_offset(local)  # restart / teleport
	return best


## Boost šipky rovnoměrně po okruhu; nevyhovující místa (zatáčky) se nehlídají.
func _place_boosts(count := 8) -> void:
	boost_offsets.clear()
	var total := get_length()
	for i in count:
		boost_offsets.append(fposmod(total * (i + 0.5) / count + total * 0.04, total))


## Najde křížení smyčky a určí, která větev je nadjezd.
func _detect_crossing() -> void:
	bridge_offset = -1.0
	under_offset = -1.0
	if not _crossing:
		return
	var total := get_length()
	var step := 32.0
	var n := int(total / step)
	var pts := PackedVector2Array()
	for i in n:
		pts.append(curve.sample_baked(i * step))
	var best := INF
	var bi := -1
	var bj := -1
	var min_gap := int(n * 0.15)
	for i in n:
		for j in range(i + min_gap, n):
			if n - (j - i) < min_gap:
				continue
			var d := pts[i].distance_squared_to(pts[j])
			if d < best:
				best = d
				bi = i
				bj = j
	if bi >= 0 and sqrt(best) < half_width * 2.0:
		bridge_offset = bi * step
		under_offset = bj * step


# --- Stavba křivky a grafiky -----------------------------------------------

func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	curve = build_curve(control_points, handle_scale, 8.0, not open_track)
	if control_points.size() < 3:
		return
	_detect_crossing()
	_place_boosts()
	_build_visuals()


## Křivka (Catmull-Rom -> Bézier) z kontrolních bodů. Uzavřená: první bod se přidá
## i na konec. Otevřená: začátek = první bod, konec = poslední bod (tečny na koncích
## jsou jednostranné, zdvojené, aby odpovídaly síle úchytů uvnitř).
static func build_curve(points: PackedVector2Array, handle: float, bake_interval: float,
		closed := true) -> Curve2D:
	var c := Curve2D.new()
	c.bake_interval = bake_interval
	var n := points.size()
	if n < 3:
		return c
	var count := n + 1 if closed else n
	for i in count:
		var k := i % n
		var prev_i := (k - 1 + n) % n if closed else maxi(k - 1, 0)
		var next_i := (k + 1) % n if closed else mini(k + 1, n - 1)
		var h := (points[next_i] - points[prev_i]) * handle
		if not closed and (k == 0 or k == n - 1):
			h *= 2.0
		c.add_point(points[k], -h, h)
	return c


func _build_visuals() -> void:
	if _visual_root != null:
		_visual_root.queue_free()
	_visual_root = Node2D.new()
	_visual_root.name = "Visuals"
	_visual_root.z_index = -10
	add_child(_visual_root)  # záměrně bez owner => neukládá se do .tscn

	var pts := curve.get_baked_points()
	if not open_track and pts.size() > 2:
		pts.remove_at(pts.size() - 1)  # poslední = první

	_add_line(pts, (half_width + runoff_width) * 2.0, RUNOFF_COLOR)
	var curb := _add_line(pts, half_width * 2.0, Color.WHITE)
	curb.texture = _make_curb_texture()
	curb.texture_mode = Line2D.LINE_TEXTURE_TILE
	curb.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	curb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_add_line(pts, (half_width - curb_width) * 2.0, ASPHALT_COLOR)

	# Startovní čára (offset 0); u otevřené trati i cílová na konci křivky.
	_gate_line(0.0)
	if open_track:
		_gate_line(get_length())


func _gate_line(o: float) -> void:
	var xf := curve.sample_baked_with_rotation(o)
	var across := xf.y.normalized() * (half_width - curb_width)
	var gate := Line2D.new()
	gate.points = PackedVector2Array([xf.origin - across, xf.origin + across])
	gate.width = 10.0
	gate.default_color = Color(0.95, 0.95, 0.95)
	_visual_root.add_child(gate)


func _add_line(pts: PackedVector2Array, width: float, color: Color) -> Line2D:
	var line := Line2D.new()
	line.points = pts
	line.closed = not open_track
	line.width = width
	line.default_color = color
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	_visual_root.add_child(line)
	return line


## Pruhy červená/bílá: v režimu TILE je délka dlaždice = šířka_tex * šířka_čáry / výška_tex.
func _make_curb_texture() -> Texture2D:
	var w := 4
	var h := int(round(half_width * 2.0 * w / 48.0))  # dlaždice ~48 px => pruhy ~24 px
	var img := Image.create_empty(w, maxi(h, 1), false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	img.fill_rect(Rect2i(0, 0, w / 2, img.get_height()), Color(0.85, 0.1, 0.1))
	return ImageTexture.create_from_image(img)
