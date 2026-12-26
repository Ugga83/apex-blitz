class_name SprintTrackGen
extends RefCounted
## Procedurální generátor sprintových tratí (start -> cíl, bez křížení), řízený seedem.
##
## Architektura (vše v px, 10 px = 1 m):
##  1. PŮDORYS – integrace křivosti. Trať je posloupnost "stavebních bloků" (rovinka, táhlý
##     oblouk, esíčko = dva protisměrné oblouky). Každý blok má hladký profil křivosti
##     (smoothstep nájezd/výjezd, na koncích 0), takže se tečna i zakřivení mění spojitě
##     a poloměr nikdy nepadne pod MIN_RADIUS (peak křivosti = 1/R, R >= MIN_RADIUS).
##     Směr se integruje po kroku DS; body se vzorkují po CP_STEP pro Catmull-Rom spline.
##  2. VALIDACE – nejmenší poloměr z hotových bodů, nejmenší odstup úseků vzdálených po
##     trati (žádné křížení ani dotyk zdí). Při neúspěchu se zkouší další podseed.
##  3. VÝŠKA – profil výšky po HSTEP: kopce a mosty jako smoothstep "bumps" s mírou
##     stoupání omezenou na MAX_GRADE (rampa = 1,5 h / grade), tunely jsou značka úseku
##     pod kopcem s rezervou LIGHT (světlá výška). Výška je spojitá a hladká (C1).
##  4. KLOPENÍ – v delších obloucích 5–15° (znaménko = směr zatáčky), jinak 0, hladce.
##
## Použití: SprintTrackGen.generate(seed) -> Dictionary (viz generate()).

const MIN_RADIUS := 1100.0       ## 110 m – projetelné bez brzdění (Frost Run má ~103 m)
const MAX_RADIUS := 3200.0
const MAX_ARC_DEG := 75.0        ## největší úhel jednoho oblouku
const MAX_TOTAL_HEADING := 1.9   ## rad; směr se nikdy neodchýlí víc než ~110° od startu
const DS := 20.0                 ## krok integrace
const CP_STEP := 240.0           ## rozestup kontrolních bodů splinu
const START_STRAIGHT := 1800.0   ## startovní rovinka (180 m)
const FINISH_STRAIGHT := 2400.0  ## cílová rovinka + výběh (240 m)
const HSTEP := 16.0              ## krok profilu výšky / klopení
const MAX_GRADE := 0.07          ## max sklon 7 %
const LIGHT := 7.0               ## světlá výška tunelu v m (formule ~1 m, kamera ~3 m)
const SPEED_MPS := 80.0          ## průměrná rychlost na plný plyn pro odhad času
const HALF_WIDTH := 75.0         ## polovina vozovky (15 m celkem)


## Archetypy ("povaha" tratě, volí se ze seedu): flow = střední oblouky, technical = samá esíčka,
## sweep = málo velkých oblouků a dlouhé rovinky, loop = smyčka s křížením.
## loop = smyčka, která trať zkříží sama se sebou: první průjezd je nadjezd (12 m), druhý podjezd.
const ARCHETYPES := {
	"flow": {"w": 0.18, "p_straight": 0.22, "p_arc": 0.40, "st": [500.0, 1800.0], "arc": [20.0, 75.0],
		"r": [1.08, 2.9], "ess": [15.0, 40.0], "limit": 1.9},
	"technical": {"w": 0.20, "p_straight": 0.08, "p_arc": 0.30, "st": [300.0, 900.0], "arc": [20.0, 55.0],
		"r": [1.08, 1.7], "ess": [18.0, 45.0], "limit": 2.6},
	"sweep": {"w": 0.26, "p_straight": 0.30, "p_arc": 0.60, "st": [1200.0, 2800.0], "arc": [50.0, 140.0],
		"r": [1.5, 3.0], "ess": [15.0, 30.0], "limit": 2.6},
	"loop": {"w": 0.36, "p_straight": 0.22, "p_arc": 0.40, "st": [500.0, 1800.0], "arc": [20.0, 75.0],
		"r": [1.08, 2.9], "ess": [15.0, 40.0], "limit": 1.9},
}
## Technický styl (opts "tech"; týdenní tratě od Season.TECH_FROM): jen "technical" a "loop" (nadjezd + podjezd),
## krátké oblouky, samá esíčka a skoro žádné rovinky. MIN_RADIUS zůstává, takže vše jde projet na plný plyn.
## ARCHETYPES se NESMÍ měnit (vydané tratě).
const ARCHETYPES_TECH := {
	"technical": {"p_straight": 0.04, "p_arc": 0.30, "st": [200.0, 400.0], "arc": [25.0, 65.0],
		"r": [1.14, 1.45], "ess": [25.0, 50.0], "limit": 2.6},
	"loop": {"p_straight": 0.04, "p_arc": 0.30, "st": [200.0, 400.0], "arc": [25.0, 60.0],
		"r": [1.14, 1.55], "ess": [22.0, 45.0], "limit": 2.2},
}
const FINISH_STRAIGHT_TECH := 1600.0   ## kratší cílová rovinka technického stylu
## Počáteční poloměr smyčky (násobek MIN_RADIUS) a poměr křivosti na konci k začátku; menší = kratší smyčka.
const LOOP_SHAPE := {"r": [1.25, 1.45], "k_end": [0.38, 0.6]}
## Technický styl smyčku rozdělí na `parts` oblouků s krátkými rovinkami `gap` (px), ať to není jedna nekonečná zatáčka.
const LOOP_SHAPE_TECH := {"r": [1.15, 1.25], "k_end": [0.55, 0.7], "parts": 3, "gap": [350.0, 800.0]}
const BRIDGE_H := 12.0           ## výška nadjezdu (m) – shodná s SplineTrack.bridge_height
const MIN_CROSS_ANGLE := 0.6     ## rad (~35°), ostřejší křížení se zahodí


## opts: time_min/time_max (s, výchozí 30/40), speed (m/s), bridges/tunnels/crossing (bool, výchozí true),
## archetype ("flow"|"technical"|"sweep"|"loop", výchozí podle seedu), tech (bool, techničtější styl zatáček).
## Vrací: {ok, seed, archetype, points, length, time, heights, bank, features, crossing, hstep, half_width}.
##  features = [{type: "bridge"|"tunnel"|"hill", from, to, height}] (offsety v px).
##  crossing = {bridge: offset nadjezdu, under: offset podjezdu} nebo {}.
static func generate(seed_value: int, opts := {}) -> Dictionary:
	var pick := RandomNumberGenerator.new()
	pick.seed = seed_value * 7919 + 13
	var arch: String = opts.get("archetype", "")
	if arch == "":
		var roll := pick.randf()
		arch = "loop"
		var acc := 0.0
		for k: String in ARCHETYPES:
			acc += ARCHETYPES[k]["w"]
			if roll < acc:
				arch = k
				break
		if arch == "loop" and not opts.get("crossing", true):
			arch = "sweep"
	for attempt in 160:
		# po 100 neúspěších zkusíme prostý flow / technical (aby seed vždy něco dal)
		var use: String = arch if attempt < 100 else ("technical" if opts.get("tech", false) else "flow")
		var r := _try(seed_value * 1009 + attempt, opts, use)
		if r["ok"]:
			r["seed"] = seed_value
			r["attempt"] = attempt
			return r
	push_warning("SprintTrackGen: seed %d nevytvořil platnou trať" % seed_value)
	return {"ok": false}


## Jeden blok podle parametrů archetypu; st = {heading, sign} se průběžně aktualizuje.
static func _flow_block(kappa: PackedFloat32Array, kind: PackedByteArray, rng: RandomNumberGenerator,
		a: Dictionary, st: Dictionary) -> void:
	var roll := rng.randf()
	var arcr: Array = a["arc"]
	var rr: Array = a["r"]
	if roll < a["p_straight"]:
		_straight(kappa, kind, rng.randf_range(a["st"][0], a["st"][1]))
	elif roll < a["p_straight"] + a["p_arc"]:
		var sg: float = -st["sign"] if rng.randf() < 0.7 else st["sign"]
		st["heading"] = _arc(kappa, kind, rng, sg, st["heading"], rng.randf_range(arcr[0], arcr[1]),
			rr[0], rr[1], a["limit"])
		st["sign"] = sg
	else:
		var sg2: float = -st["sign"] if rng.randf() < 0.5 else st["sign"]
		var e: Array = a["ess"]
		st["heading"] = _arc(kappa, kind, rng, sg2, st["heading"], rng.randf_range(e[0], e[1]),
			rr[0], minf(rr[1], 2.2), a["limit"])
		st["heading"] = _arc(kappa, kind, rng, -sg2, st["heading"], rng.randf_range(e[0], e[1]),
			rr[0], minf(rr[1], 2.2), a["limit"])
		st["sign"] = -sg2


static var why := {}


static func _no(r: String) -> Dictionary:
	why[r] = why.get(r, 0) + 1
	return {"ok": false}


static func _try(sub_seed: int, opts: Dictionary, arch: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = sub_seed
	var tech: bool = opts.get("tech", false)
	var par: Dictionary = (ARCHETYPES_TECH if tech else ARCHETYPES)[arch]
	var speed: float = opts.get("speed", SPEED_MPS)
	var t := rng.randf_range(opts.get("time_min", 30.0), opts.get("time_max", 40.0))
	var target := t * speed * 10.0   # px

	# --- 1) křivost po krocích DS
	var kappa := PackedFloat32Array()   # signed křivost (1/px) každého kroku
	var kind := PackedByteArray()       # 0 rovinka, 1 oblouk (pro klopení)
	_straight(kappa, kind, START_STRAIGHT)
	var st := {"heading": 0.0, "sign": 1.0 if rng.randf() < 0.5 else -1.0}
	var finish := FINISH_STRAIGHT_TECH if tech else FINISH_STRAIGHT
	var body_end := target - finish
	if arch == "loop":
		# nájezd (aspoň 420 m od startu kvůli rampě nadjezdu), smyčka 340–440°, pokračování
		var lead := rng.randf_range(4400.0, 6500.0)
		while kappa.size() * DS < lead:
			_flow_block(kappa, kind, rng, par, st)
		var sg: float = 1.0 if rng.randf() < 0.5 else -1.0
		var ang := rng.randf_range(390.0, 450.0)
		if not _loop(kappa, kind, rng, sg, ang, LOOP_SHAPE_TECH if tech else LOOP_SHAPE):
			return _no("loop_radius")
		st["heading"] = sg * deg_to_rad(ang - 360.0)   # směr vůči ose nájezdu
		st["sign"] = -sg
		_straight(kappa, kind, rng.randf_range(200.0, 500.0) if tech else rng.randf_range(600.0, 1400.0))
	while kappa.size() * DS < body_end:
		_flow_block(kappa, kind, rng, par, st)
	_straight(kappa, kind, finish)

	# --- integrace směru -> polyline
	var poly := PackedVector2Array()
	var p := Vector2.ZERO
	var h := 0.0
	poly.append(p)
	for k in kappa:
		h += k * DS
		p += Vector2.from_angle(h) * DS
		poly.append(p)
	var length := (poly.size() - 1) * DS
	var tm: float = length / 10.0 / speed
	if tm < opts.get("time_min", 30.0) or tm > opts.get("time_max", 40.0):
		return _no("time")   # blok přesáhl cílový čas, zkusí se další podseed

	# --- kontrolní body
	var step := int(CP_STEP / DS)
	var pts := PackedVector2Array()
	var i := 0
	while i < poly.size():
		pts.append(poly[i])
		i += step
	if i - step != poly.size() - 1:
		pts.append(poly[poly.size() - 1])

	# --- 2) validace: poloměr, odstupy, křížení
	var curve := SplineTrack.build_curve(pts, 0.18, 8.0, false)
	var clearance := (HALF_WIDTH + 90.0) * 2.0 + 100.0
	var rmin := _min_radius(curve)
	if rmin < MIN_RADIUS * 0.93:
		return _no("radius")
	var an := _analyse(curve, clearance)
	if not an["ok"]:
		return _no("analyse")
	var crossing: Dictionary = an["crossing"]
	if arch == "loop" and crossing.is_empty():
		return _no("loop_nocross")
	if arch != "loop" and not crossing.is_empty():
		return _no("nonloop_cross")   # nechtěné křížení u ostatních archetypů se neřeší

	# --- 3) výška, 4) klopení (profil po HSTEP podél polyline)
	var feats: Array = []
	var blocked: Array = []
	if not crossing.is_empty():
		var c1: float = crossing["bridge"]
		var c2: float = crossing["under"]
		var plateau := maxf(1000.0, clearance / sin(an["angle"]) * 1.3)
		var ramp := BRIDGE_H * 10.0 * 1.5 / MAX_GRADE
		var a0 := c1 - plateau * 0.5 - ramp
		if a0 < 600.0 or c2 - c1 < maxf(ramp + plateau + 1200.0, length * 0.16):
			return _no("bridge_fit")
		feats.append({"type": "bridge", "from": c1 - plateau * 0.5, "to": c1 + plateau * 0.5,
			"h": BRIDGE_H, "ramp": ramp, "start": a0})
		blocked.append([a0 - 300.0, c1 + plateau * 0.5 + ramp + 300.0])
		blocked.append([c2 - 1600.0, c2 + 1600.0])
	feats.append_array(_plan_features(rng, length, opts, blocked))
	var n := int(length / HSTEP) + 1
	var heights := PackedFloat32Array()
	heights.resize(n)
	for j in n:
		var o := j * HSTEP
		var hh := 0.0
		for f: Dictionary in feats:
			hh += _bump(o, f)
		heights[j] = hh
	var bank := _bank_profile(kappa, kind, n)

	var out_pts := PackedVector2Array()
	var sum := Vector2.ZERO
	for q in pts:
		sum += q
	var c := sum / pts.size()
	for q in pts:
		out_pts.append(q - c)
	var plain: Array = []
	for f: Dictionary in feats:
		plain.append({"type": f["type"], "from": f["from"], "to": f["to"], "height": f["h"]})
	return {"ok": true, "points": out_pts, "length": curve.get_baked_length(), "time": tm,
		"heights": heights, "bank": bank, "features": plain, "hstep": HSTEP, "archetype": arch,
		"crossing": crossing, "half_width": HALF_WIDTH, "min_radius": rmin}


static func _straight(kappa: PackedFloat32Array, kind: PackedByteArray, len: float) -> void:
	for i in int(len / DS):
		kappa.append(0.0)
		kind.append(0)


## Smyčka s rostoucím poloměrem (křivost klesá z k0 na k1): po 360° vyjede ven z vlastního
## nájezdu, takže trať zkříží sama sebe pod strmým úhlem. Vrací false, když by poloměr klesl pod limit.
static func _loop(kappa: PackedFloat32Array, kind: PackedByteArray, rng: RandomNumberGenerator,
		sign_: float, angle_deg: float, shape: Dictionary) -> bool:
	var total := deg_to_rad(angle_deg)
	var k0 := 1.0 / (MIN_RADIUS * rng.randf_range(shape["r"][0], shape["r"][1]))
	var k1 := k0 * rng.randf_range(shape["k_end"][0], shape["k_end"][1])
	var cnt := int(total / (0.5 * (k0 + k1) * 0.92) / DS)
	var prof := PackedFloat32Array()
	var acc := 0.0
	for i in cnt:
		var u := (i + 0.5) / cnt
		var env := clampf(minf(u, 1.0 - u) / 0.07, 0.0, 1.0)
		env = env * env * (3.0 - 2.0 * env)
		var k := lerpf(k0, k1, u) * env
		prof.append(k)
		acc += k * DS
	var f := total / acc
	if k0 * f > 1.0 / (MIN_RADIUS * (1.02 if shape == LOOP_SHAPE_TECH else 1.1)):
		return false
	var parts: int = shape.get("parts", 1)
	if parts <= 1:
		for k in prof:
			kappa.append(sign_ * k * f)
			kind.append(1)
		return true
	# díly: stejný úhel jako celá smyčka, každý s vlastním nájezdem/výjezdem, mezi nimi rovinka
	for part in parts:
		if part > 0:
			_straight(kappa, kind, rng.randf_range(shape["gap"][0], shape["gap"][1]))
		var from := cnt * part / parts
		var num := cnt * (part + 1) / parts - from
		var seg := PackedFloat32Array()
		var turn := 0.0
		var want := 0.0
		for i in num:
			var u := (i + 0.5) / num
			var env := clampf(minf(u, 1.0 - u) / 0.15, 0.0, 1.0)
			env = env * env * (3.0 - 2.0 * env)
			var base := lerpf(k0, k1, float(from + i) / cnt) * f
			seg.append(base * env)
			turn += base * env * DS
			want += base * DS
		# náběhy uberou kus úhlu -> díl se prodlouží o stejný úhel s poloměrem svého středu (křivost se nezvyšuje)
		var mid := lerpf(k0, k1, (from + num * 0.5) / cnt) * f
		var extra := int((want - turn) / (mid * DS))
		for i in num:
			kappa.append(sign_ * seg[i])
			kind.append(1)
			if i == num / 2:
				for e in extra:
					kappa.append(sign_ * seg[i])
					kind.append(1)
	return true


## Oblouk s hladkým profilem křivosti; vrací nový odhad směru. Poloměr = násobek MIN_RADIUS
## z rozsahu [rmin_mul, rmax_mul]; `limit` omezuje celkové stočení (INF = bez omezení);
## `ramp_f` = podíl délky na každém náběhu křivosti (velké oblouky mají kratší náběh).
static func _arc(kappa: PackedFloat32Array, kind: PackedByteArray, rng: RandomNumberGenerator,
		sign_: float, heading: float, angle_deg: float, rmin_mul := 1.08, rmax_mul := 2.9,
		limit := MAX_TOTAL_HEADING, ramp_f := 0.3) -> float:
	var ang := deg_to_rad(angle_deg)
	if absf(heading + sign_ * ang) > limit:
		sign_ = -sign_ if heading * sign_ > 0.0 else sign_
	var radius := MIN_RADIUS * rng.randf_range(rmin_mul, rmax_mul)
	var k_peak := 1.0 / radius
	# průměr profilu = 1 - ramp_f (náběhy průměrně 0,5) -> L = ang / (k_peak * (1 - ramp_f))
	var len := ang / (k_peak * (1.0 - ramp_f))
	var cnt := maxi(int(len / DS), 6)
	var done := 0.0
	for i in cnt:
		var u := (i + 0.5) / cnt
		var ramp := minf(minf(u / ramp_f, (1.0 - u) / ramp_f), 1.0)
		ramp = ramp * ramp * (3.0 - 2.0 * ramp)
		var k := sign_ * k_peak * ramp
		kappa.append(k)
		kind.append(1 if ang > deg_to_rad(30.0) else 0)
		done += k * DS
	return heading + done


static func _min_radius(curve: Curve2D) -> float:
	var pts := curve.get_baked_points()
	var best := INF
	for i in range(2, pts.size() - 2):
		var a := pts[i - 2]
		var b := pts[i]
		var c := pts[i + 2]
		var area2 := absf((b - a).cross(c - a))
		if area2 < 0.001:
			continue
		best = minf(best, a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (2.0 * area2))
	return best


## Odstupy a křížení (vzorky po 16 px). Trať je platná, když se úseky vzdálené po trati
## (> 250 m) nepřiblíží na `clearance`, kromě JEDNOHO skutečného křížení pod úhlem >= MIN_CROSS_ANGLE.
## Vrací {ok, crossing: {bridge, under} nebo {}, angle}; bridge < under (offsety v px).
static func _analyse(curve: Curve2D, clearance: float) -> Dictionary:
	var raw := curve.get_baked_points()
	var q := PackedVector2Array()
	for i in range(0, raw.size(), 2):
		q.append(raw[i])
	var n := q.size()
	var gap := int(2500.0 / 16.0)
	var c2 := clearance * clearance
	var close: Array = []
	var hit := Vector2i(-1, -1)
	var hit_angle := 0.0
	for i in n - gap:
		var qi := q[i]
		for j in range(i + gap, n):
			var d2 := qi.distance_squared_to(q[j])
			if d2 >= c2:
				continue
			close.append(Vector2i(i, j))
			if d2 < 3600.0 and i + 1 < n and j + 1 < n and Geometry2D.segment_intersects_segment(qi, q[i + 1], q[j], q[j + 1]) != null:
				if hit.x >= 0 and (absi(hit.x - i) > 30 or absi(hit.y - j) > 30):
					return _no("a_second_cross")   # druhé křížení
				if hit.x < 0:
					hit = Vector2i(i, j)
					var t1 := (q[i + 1] - qi).normalized()
					var t2 := (q[j + 1] - q[j]).normalized()
					hit_angle = acos(clampf(absf(t1.dot(t2)), 0.0, 1.0))
	if close.is_empty():
		return {"ok": true, "crossing": {}, "angle": 0.0}
	if hit.x < 0 or hit_angle < MIN_CROSS_ANGLE:
		return _no("a_no_hit_or_angle")
	var zone := int(1800.0 / 16.0)
	for pr: Vector2i in close:
		if absi(pr.x - hit.x) > zone or absi(pr.y - hit.y) > zone:
			return _no("a_far_close")   # těsný odstup mimo křížení
	return {"ok": true, "crossing": {"bridge": hit.x * 16.0, "under": hit.y * 16.0}, "angle": hit_angle}


# --- výška -------------------------------------------------------------------

## Náhodně 0–3 prvky mimo start, cíl a `blocked` (rozsahy offsetů [od, do]). Každý: type, from, to, h (m), ramp (px).
static func _plan_features(rng: RandomNumberGenerator, length: float, opts: Dictionary, blocked: Array) -> Array:
	var feats: Array = []
	var lo := START_STRAIGHT + 1500.0
	var hi := length - (FINISH_STRAIGHT_TECH if opts.get("tech", false) else FINISH_STRAIGHT) - 800.0
	var tech: bool = opts.get("tech", false)
	var want := rng.randi_range(3, 5) if tech else rng.randi_range(0, 3)
	for i in want:
		var types: Array = ["hill"]
		if opts.get("bridges", true):
			types.append("bridge")
		if opts.get("tunnels", true):
			types.append("tunnel")
		if tech and types.size() > 1:
			types.append_array(types.slice(1))   # mosty a tunely dvakrát častěji než prostý kopec
		var type: String = types[rng.randi() % types.size()]
		var hgt := rng.randf_range(5.0, 12.0)
		if type == "tunnel":
			hgt = rng.randf_range(2.0, 4.0)   # trať jen mírně stoupá, kopec nad ní řeší scéna
		var ramp := maxf(hgt * 10.0 * 1.5 / MAX_GRADE, 900.0)
		var plateau := rng.randf_range(600.0, 1400.0)
		var total := ramp * 2.0 + plateau
		if lo + total > hi:
			continue
		for tr in 8:
			var start := rng.randf_range(lo, hi - total)
			var ok := true
			for b: Array in blocked:
				if start < b[1] + 300.0 and start + total > b[0] - 300.0:
					ok = false
					break
			if ok:
				feats.append({"type": type, "from": start + ramp, "to": start + ramp + plateau,
					"h": hgt, "ramp": ramp, "start": start})
				blocked.append([start, start + total])
				break
	return feats


## Hladký lichoběžník: smoothstep nahoru, plató, smoothstep dolů.
static func _bump(o: float, f: Dictionary) -> float:
	var ramp: float = f["ramp"]
	var a: float = f["start"]
	var b: float = f["from"]
	var c: float = f["to"]
	var d: float = c + ramp
	if o <= a or o >= d:
		return 0.0
	var u := 1.0
	if o < b:
		u = (o - a) / ramp
	elif o > c:
		u = (d - o) / ramp
	return float(f["h"]) * u * u * (3.0 - 2.0 * u)


## Profil kopců a mostů pro tratě, které nejsou ze sprintového generátoru (Canyon, Undersea, Neon, Frost).
## Jen vzhled (fyzika je rovinná), proto délka ani časy se nemění. `blocked` = rozsahy [od, do] offsetů,
## kde musí zůstat rovina (nadjezd/podjezd). Vrací PackedFloat32Array po HSTEP.
static func hill_profile(length: float, seed_value: int, blocked: Array) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var feats: Array = []
	var lo := START_STRAIGHT + 1500.0
	var hi := length - FINISH_STRAIGHT - 800.0
	for i in 7:
		var hgt := rng.randf_range(5.0, 13.0)
		var ramp := maxf(hgt * 10.0 * 1.5 / MAX_GRADE, 900.0)
		var plateau := rng.randf_range(300.0, 1200.0)
		var total := ramp * 2.0 + plateau
		if lo + total > hi:
			continue
		for tr in 12:
			var start := rng.randf_range(lo, hi - total)
			var ok := true
			for b: Array in blocked:
				if start < b[1] + 300.0 and start + total > b[0] - 300.0:
					ok = false
					break
			if ok:
				feats.append({"type": "hill", "from": start + ramp, "to": start + ramp + plateau,
					"h": hgt, "ramp": ramp, "start": start})
				blocked.append([start, start + total])
				break
	var n := int(length / HSTEP) + 1
	var heights := PackedFloat32Array()
	heights.resize(n)
	for j in n:
		var hh := 0.0
		for f: Dictionary in feats:
			hh += _bump(j * HSTEP, f)
		heights[j] = hh
	return heights


# --- klopení -------------------------------------------------------------------

## Klopení (rad) po HSTEP: jen v delších obloucích 5–15°, úměrné křivosti a vyhlazené.
static func _bank_profile(kappa: PackedFloat32Array, kind: PackedByteArray, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var raw := PackedFloat32Array()
	raw.resize(n)
	for j in n:
		var ki := mini(int(j * HSTEP / DS), kappa.size() - 1)
		if kind[ki] == 1:
			var share := clampf(absf(kappa[ki]) * MIN_RADIUS, 0.0, 1.0)
			var deg := lerpf(5.0, 15.0, share)
			raw[j] = signf(kappa[ki]) * deg_to_rad(deg) * minf(share * 3.0, 1.0)
	# vyhlazení klouzavým průměrem (~160 m okno), ať banking nikde neskáče
	var w := 40
	for j in n:
		var s := 0.0
		var cnt := 0
		for q in range(maxi(j - w, 0), mini(j + w, n - 1) + 1):
			s += raw[q]
			cnt += 1
		out[j] = s / cnt
	return out


## Pomocné čtení profilů (offset v px; lineární interpolace).
static func sample_profile(profile: PackedFloat32Array, hstep: float, offset: float) -> float:
	if profile.is_empty():
		return 0.0
	var f := clampf(offset / hstep, 0.0, profile.size() - 1.0)
	var i := int(f)
	var j := mini(i + 1, profile.size() - 1)
	return lerpf(profile[i], profile[j], f - i)
