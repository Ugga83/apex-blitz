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
## layout_id = "sprint": procedurální sprint start -> cíl ze seedu (SprintTrackGen).
@export var sprint_seed := 1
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
## Profil výšky (m) a klopení (rad) po sprint_hstep px; prázdné = použije se nadjezd/vlnění.
var height_profile := PackedFloat32Array()
## Kopce ručních tratí (jen vzhled, přičítají se k nadjezdu); viz SprintTrackGen.hill_profile.
var hill_profile := PackedFloat32Array()
var bank_profile := PackedFloat32Array()
var sprint_hstep := 16.0
## Úseky "bridge"/"tunnel"/"hill" vygenerované trati (offsety v px), viz SprintTrackGen.
var sprint_features: Array = []
## Offset spodní větve v místě křížení.
var under_offset := -1.0
## Ujeté vzdálenosti (px), kde jsou na trati neonové boost šipky.
## Polovina délky zrychlovače (px); 50 px = 10 m dlouhý pás.
const BOOST_HALF_PX := 50.0
var boost_offsets := PackedFloat32Array()
## Zatáčky (viz _find_corners) a parametry jejich hledání.
var corners: Array = []
const CORNER_STEP := 40.0
const CORNER_THR := 1.0 / 3300.0
## Příčná poloha středu (px, + = strana normály) a poloviční šířka (px) každého zrychlovače.
## Celá šířka = lat 0 / half_w = polovina asfaltu; užší pásy leží na „ideální stopě“ nebo v jednom pruhu.
var boost_lat := PackedFloat32Array()
var boost_half_w := PackedFloat32Array()
## Zpomalovače (jen týdenní tratě): skvrny na vozovce, které sníží přilnavost (SLOW_SLICK: kaluž, led, olej)
## nebo zvýší odpor (SLOW_ROUGH: písek, štěrk, bláto). Střed (px podél trati), příčná poloha, poloviční
## šířka (px) a druh; vzhled podle tématu dává WorldView3D. Rozmístění je deterministické z id tratě.
const SLOW_SLICK := 0
const SLOW_ROUGH := 1
const SLOW_EDGE_PX := 10.0
var slow_offsets := PackedFloat32Array()
var slow_half_len := PackedFloat32Array()
var slow_lat := PackedFloat32Array()
var slow_half_w := PackedFloat32Array()
var slow_kind := PackedInt32Array()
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
	if (layout_id == "sprint" or TrackLayouts.sprint_seed(layout_id) >= 0) and not Engine.is_editor_hint():
		if layout_id != "sprint":
			sprint_seed = TrackLayouts.sprint_seed(layout_id)
		var g := SprintTrackGen.generate(sprint_seed, TrackLayouts.gen_opts(layout_id))
		if g["ok"]:
			open_track = true
			_rebuild_queued = true
			half_width = g["half_width"]
			control_points = g["points"]
			height_profile = g["heights"]
			bank_profile = g["bank"]
			sprint_hstep = g["hstep"]
			sprint_features = g["features"]
			_crossing = not g["crossing"].is_empty()
		else:
			push_warning("Sprint seed %d selhal" % sprint_seed)
	elif layout_id != "" and not Engine.is_editor_hint():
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
	if layout_id != "" and not Engine.is_editor_hint() and sprint_seed_for_layout() < 0 \
			and TrackLayouts.is_open(layout_id) and layout_id != "sprint":
		var blocked: Array = []
		if bridge_offset >= 0.0:
			blocked.append([bridge_offset - 4200.0, bridge_offset + 4200.0])
			blocked.append([under_offset - 2600.0, under_offset + 2600.0])
		hill_profile = SprintTrackGen.hill_profile(get_length(), hash(layout_id), blocked)
		bank_profile = _auto_bank(blocked)


func sprint_seed_for_layout() -> int:
	return TrackLayouts.sprint_seed(layout_id)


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
	if not height_profile.is_empty():
		return SprintTrackGen.sample_profile(height_profile, sprint_hstep, offset)
	var hills := 0.0
	if not hill_profile.is_empty():
		hills = SprintTrackGen.sample_profile(hill_profile, sprint_hstep, offset)
	if bridge_offset < 0.0:
		return hills
	var total := get_length()
	var d := absf(fposmod(offset - bridge_offset + total * 0.5, total) - total * 0.5)
	var h := 0.0
	if d < bridge_half_length:
		h = bridge_height * 0.5 * (1.0 + cos(PI * d / bridge_half_length))
	# Vlnění jen nad zem (0..undulation), aby trať nikdy nezajela pod rovinu písku.
	return hills + h + undulation * 0.5 * (1.0 + sin(TAU * 3.0 * offset / total))


## Klopení (rad) v `offset`; 0 u tratí bez profilu. Zatím jen data (vozidlo/mesh je nepoužívá).
func get_bank(offset: float) -> float:
	return SprintTrackGen.sample_profile(bank_profile, sprint_hstep, offset)


## Svislý posun povrchu (m) kvůli klopení v místě `world_pos` (px) u ujeté vzdálenosti `o`:
## vozovka se naklání kolem středové čáry, vnitřní strana zatáčky je níž. Mimo asfalt se posun
## zastaví na okraji (odjezd zůstává vodorovný). Jen vzhled.
func bank_dy_at(o: float, world_pos: Vector2) -> float:
	if bank_profile.is_empty():
		return 0.0
	var b := get_bank(o)
	if absf(b) < 0.0005:
		return 0.0
	var xf := curve.sample_baked_with_rotation(clampf(o, 0.0, get_length()))
	var lat := (world_pos - global_position - xf.origin).dot(xf.y.normalized())
	return bank_lift(o) - clampf(lat, -half_width, half_width) * 0.1 * sin(b)


## Zvednutí osy (m) při klopení, aby nejnižší (vnitřní) okraj vozovky ležel na úrovni get_height, ne pod zemí.
func bank_lift(o: float) -> float:
	if bank_profile.is_empty():
		return 0.0
	return half_width * 0.1 * absf(sin(get_bank(o)))


## Klopení pro ruční tratě (jen vzhled): úměrné křivosti jako u generátoru sprintů (5–15 °,
## zde 4–12 °), vyhlazené; na nadjezdu a podjezdu (`blocked`) žádné.
func _auto_bank(blocked: Array) -> PackedFloat32Array:
	var total := get_length()
	var hs := sprint_hstep
	var n := int(total / hs) + 2
	var head := PackedFloat32Array()
	head.resize(n)
	var acc := 0.0
	var prev := curve.sample_baked_with_rotation(0.0).get_rotation()
	for i in n:
		var h := curve.sample_baked_with_rotation(minf(i * hs, total)).get_rotation()
		acc += wrapf(h - prev, -PI, PI)
		prev = h
		head[i] = acc
	var raw := PackedFloat32Array()
	raw.resize(n)
	for i in n:
		var i0 := maxi(i - 6, 0)
		var i1 := mini(i + 6, n - 1)
		var k := (head[i1] - head[i0]) / (float(i1 - i0) * hs)
		var share := clampf(absf(k) * 1100.0, 0.0, 1.0)
		raw[i] = signf(k) * deg_to_rad(lerpf(4.0, 12.0, share)) * minf(share * 3.0, 1.0)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var s := 0.0
		var cnt := 0
		for q in range(maxi(i - 40, 0), mini(i + 40, n - 1) + 1):
			s += raw[q]
			cnt += 1
		out[i] = s / float(cnt)
		var o := i * hs
		for w: Array in blocked:
			# Plynulé doznění klopení u nadjezdu/podjezdu (dřív skok na 0 uprostřed zatáčky).
			out[i] *= smoothstep(0.0, 640.0, maxf(float(w[0]) - o, o - float(w[1])))
	return out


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


## Zrychlovače podle tvaru trati (deterministicky z id/seedu): na výjezdu ze zatáček celá šířka,
## u některých zatáček úzký pás na vnitřní stopě (odměna za řezání), na dlouhých rovinkách úzký
## pás v jednom pruhu (nutí k manévru). Mezi nimi min. 360 m, max. 10 kusů; zbytek trati je bez nitra.
func _place_boosts() -> void:
	boost_offsets.clear()
	boost_lat.clear()
	boost_half_w.clear()
	var total := get_length()
	if total < 4000.0:
		_place_boosts_uniform()
		return
	var a := half_width - curb_width
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%d|%d" % [layout_id, sprint_seed, seed_value])
	var step := CORNER_STEP
	var n := int(total / step)
	var curv := _curvature()
	var kap: PackedFloat32Array = curv[1]
	var thr := CORNER_THR
	var runs := _corner_runs(curv[0], kap)
	var lo := 1500.0
	var hi := total - 1800.0 if open_track else total
	var cands: Array = []  # [offset, lat, half_w]
	for c: Array in runs:
		var r := rng.randf()
		if r < 0.45:
			cands.append([float(c[1]) + 360.0, 0.0, a])
		elif r < 0.75:
			cands.append([lerpf(c[0], c[1], 0.7), float(c[2]) * a * 0.5, a * 0.36])
	cands.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var kept: Array = []
	var last := lo - 1800.0
	for c: Array in cands:
		var o: float = c[0]
		if o < lo or o > hi or o - last < 1800.0:
			continue
		kept.append(c)
		last = o
	# Dlouhé rovinky bez zrychlovače: úzký pás v jednom pruhu uprostřed.
	var filled: Array = []
	var from := lo
	for idx in kept.size() + 1:
		var to: float = kept[idx][0] if idx < kept.size() else hi
		var gap_len := to - from
		var parts := 0
		if gap_len > 9000.0:
			parts = 2
		elif gap_len > 5200.0:
			parts = 1
		for p in parts:
			var o := from + gap_len * float(p + 1) / float(parts + 1)
			var in_corner := absf(kap[clampi(int(o / step), 0, n)]) > thr
			if in_corner:
				filled.append([o, 0.0, a])
			else:
				filled.append([o, (1.0 if rng.randf() < 0.5 else -1.0) * a * 0.5, a * 0.36])
		if idx < kept.size():
			filled.append(kept[idx])
		from = to
	for c: Array in filled:
		if boost_offsets.size() >= 10:
			break
		boost_offsets.append(c[0])
		boost_lat.append(c[1])
		boost_half_w.append(c[2])
	if boost_offsets.is_empty():
		_place_boosts_uniform()


## [směr (rad, rozvinutý), křivost (rad/px, + = doprava)] po CORNER_STEP px; křivost vyhlazená přes ±240 px.
func _curvature() -> Array:
	var total := get_length()
	var step := CORNER_STEP
	var n := int(total / step)
	var head := PackedFloat32Array()
	var prev := curve.sample_baked_with_rotation(0.0).get_rotation()
	var acc := 0.0
	for ci in n + 1:
		var h := curve.sample_baked_with_rotation(minf(ci * step, total)).get_rotation()
		acc += wrapf(h - prev, -PI, PI)
		prev = h
		head.append(acc)
	var kap := PackedFloat32Array()
	kap.resize(n + 1)
	for ci in n + 1:
		var i0 := maxi(ci - 6, 0)
		var i1 := mini(ci + 6, n)
		kap[ci] = (head[i1] - head[i0]) / (float(i1 - i0) * step)
	return [head, kap]


## Zatáčky = souvislé úseky s křivostí nad prahem (R < ~330 m), spojené přes mezery do 600 px.
## Vrací [začátek px, konec px, strana (+1 = doprava)].
func _corner_runs(head: PackedFloat32Array, kap: PackedFloat32Array) -> Array:
	var step := CORNER_STEP
	var n := kap.size() - 1
	var corners: Array = []
	var i := 0
	while i <= n:
		if absf(kap[i]) <= CORNER_THR:
			i += 1
			continue
		var sd := signf(kap[i])
		var j := i
		var gap := 0
		var k := i
		while k <= n and gap < 15:
			if absf(kap[k]) > CORNER_THR:
				if signf(kap[k]) != sd:
					break
				j = k
				gap = 0
			else:
				gap += 1
			k += 1
		if absf(head[j] - head[i]) > 0.35:
			corners.append([i * step, j * step, sd])
		i = j + 1
	return corners


## Zatáčky pro upozornění v HUD a tabule u trati: {from, to (px), dir (+1 doprava), level 1–3}.
## Úroveň: 3 = ostrá (poloměr pod 60 m), 2 = střední (pod 140 m nebo dlouhá přes 100°), 1 = mírná.
func _find_corners() -> void:
	corners.clear()
	var curv := _curvature()
	var kap: PackedFloat32Array = curv[1]
	for c: Array in _corner_runs(curv[0], kap):
		var peak := 0.0
		var angle := 0.0
		for i in range(int(c[0] / CORNER_STEP), int(c[1] / CORNER_STEP) + 1):
			peak = maxf(peak, absf(kap[i]))
			angle += absf(kap[i]) * CORNER_STEP
		var radius_m := 0.1 / maxf(peak, 1e-6)
		var level := 3 if radius_m < 60.0 else 2 if radius_m < 140.0 or angle > 1.75 else 1
		corners.append({"from": float(c[0]), "to": float(c[1]), "dir": int(c[2]), "level": level})


## Zpomalovače týdenních tratí (deterministicky z id): 3–6 skvrn, střídavě kluzké a drsné, vždy objízdné
## (nikdy přes celou šířku asfaltu). Drží se stranou startu a cíle, zrychlovačů, tunelů a křížení.
func _place_slows() -> void:
	slow_offsets.clear()
	slow_half_len.clear()
	slow_lat.clear()
	slow_half_w.clear()
	slow_kind.clear()
	if not TrackLayouts.is_weekly(layout_id):
		return
	var total := get_length()
	if total < 8000.0:
		return
	var a := half_width - curb_width
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("slow|%s|%d" % [layout_id, sprint_seed])
	var lo := 2600.0
	var hi := total - 2800.0 if open_track else total
	var want := clampi(int(round((hi - lo) / 5200.0)), 3, 6)
	var slot := (hi - lo) / want
	var kind := rng.randi() % 2
	for k in want:
		var half_len := 100.0 if kind == SLOW_SLICK else 140.0
		# Několik pokusů o místo v úseku; kandidát nesmí kolidovat se zrychlovačem, tunelem ani křížením.
		var o := -1.0
		for attempt in 10:
			var c := lo + slot * (k + 0.1 + 0.8 * rng.randf())
			var ok := true
			for b in boost_offsets:
				if absf(b - c) < half_len + BOOST_HALF_PX + 350.0:
					ok = false
			for f: Dictionary in sprint_features:
				if f.get("type", "") == "tunnel" and c > float(f["from"]) - 600.0 and c < float(f["to"]) + 600.0:
					ok = false
			for x in [bridge_offset, under_offset]:
				if x >= 0.0 and absf(x - c) < 900.0:
					ok = false
			if ok:
				o = c
				break
		if o < 0.0:
			continue
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var center := rng.randf() < 0.35  # pás uprostřed, kolem něj se dá projet; jinak půlka vozovky
		slow_offsets.append(o)
		slow_half_len.append(half_len)
		slow_lat.append(0.0 if center else side * a * 0.5)
		slow_half_w.append(a * (0.24 if center else 0.5))
		slow_kind.append(kind)
		kind = 1 - kind


## Druh zpomalovače v místě (ujetá vzdálenost, příčná poloha px), -1 = čistý asfalt.
func slow_at(progress: float, lat: float) -> int:
	for i in slow_offsets.size():
		if absf(progress - slow_offsets[i]) < slow_half_len[i] + SLOW_EDGE_PX \
				and absf(lat - slow_lat[i]) < slow_half_w[i] + SLOW_EDGE_PX * 0.5:
			return slow_kind[i]
	return -1


## Rezerva pro velmi krátké/rovné tratě: rovnoměrně po okruhu, celá šířka.
func _place_boosts_uniform(count := 8) -> void:
	boost_offsets.clear()
	var total := get_length()
	for i in count:
		boost_offsets.append(fposmod(total * (i + 0.5) / count + total * 0.04, total))
		boost_lat.append(0.0)
		boost_half_w.append(half_width - curb_width)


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
	_place_slows()
	_find_corners()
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
