class_name TrackGenerator
extends RefCounted
## Generátor tratí ze seedu, které jdou projet CELÉ NA PLNÝ PLYN.
##
## Tvar: hladká uzavřená křivka r(θ) = 1 + součet nízkých harmonických,
## natažená do délky => nikdy se nepřekříží sama se sebou.
## Záruka „bez brzdění“: změří se nejmenší poloměr zatáčky a trať se
## zvětší tak, aby nikde nebyl menší než min_radius. Při max. rychlosti
## má auto boční grip ~1600 px/s² (odhad z modelu trakce), takže poloměr
## R unese rychlost sqrt(1600 * R): R = 560 px => ~946 px/s, tj. víc než max_speed.
## Zbývá rezerva, takže o času rozhoduje přesnost jízdy, ne brzdění.

const CTRL_COUNT := 28
const UNIT := 1000.0
const BAKE := 24.0


static func generate(seed_value: int, min_radius: float, min_length: float,
		clearance: float, handle_scale: float) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var aspect := rng.randf_range(1.25, 1.75)
	var amps: Array[float] = []
	var phases: Array[float] = []
	for k in range(2, 6):
		amps.append(rng.randf_range(0.06, 0.16) * 2.0 / k)
		phases.append(rng.randf_range(0.0, TAU))

	var pts := PackedVector2Array()
	for i in CTRL_COUNT:
		var th := TAU * i / CTRL_COUNT
		var r := 1.0
		for j in amps.size():
			r += amps[j] * cos((j + 2) * th + phases[j])
		pts.append(Vector2(r * cos(th) * aspect, r * sin(th)) * UNIT)

	return fit(pts, min_radius, min_length, clearance, handle_scale)


## Zvětšuje půdorys, dokud: poloměr >= min, délka >= min, zdi se nedotýkají.
## Používá se i pro hotové půdorysy (TrackLayouts) – jen se zvětšují, nikdy zmenšují.
static func fit(pts: PackedVector2Array, min_radius: float, min_length: float,
		clearance: float, handle_scale: float, closed := true) -> PackedVector2Array:
	pts = pts.duplicate()
	for attempt in 12:
		var curve := SplineTrack.build_curve(pts, handle_scale, BAKE, closed)
		var radius := _min_radius(curve, closed)
		var length := curve.get_baked_length()
		var sep := _min_separation(curve, closed)
		var k := 1.0
		if radius < min_radius:
			k = maxf(k, min_radius / radius)
		if length < min_length:
			k = maxf(k, min_length / length)
		if sep < clearance:
			k = maxf(k, 1.1)
		if k <= 1.0001:
			break
		for i in pts.size():
			pts[i] *= k * 1.01  # drobná rezerva proti zaokrouhlení vzorkování
	return pts


## Nejmenší poloměr zatáčky (px) z kružnice přes tři body křivky.
static func _min_radius(curve: Curve2D, closed := true) -> float:
	var pts := _loop_points(curve, closed)
	var n := pts.size()
	var best := INF
	# Otevřená trať: krajní body nemají sousedy na druhé straně (bez zalomení přes start/cíl).
	for i in range(0 if closed else 2, n if closed else n - 2):
		var a := pts[(i - 2 + n) % n]
		var b := pts[i]
		var c := pts[(i + 2) % n]
		var area2 := absf((b - a).cross(c - a))  # 2 × plocha trojúhelníku
		if area2 < 0.001:
			continue
		best = minf(best, a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (2.0 * area2))
	return best


## Nejmenší vzdálenost mezi místy trati, která jsou po trati daleko od sebe.
static func _min_separation(curve: Curve2D, closed := true) -> float:
	var pts := _loop_points(curve, closed)
	var n := pts.size()
	var min_gap := int(1500.0 / BAKE)
	var best := INF
	for i in n:
		for j in range(i + 1, n):
			var gap := mini(j - i, n - (j - i)) if closed else j - i
			if gap < min_gap:
				continue
			best = minf(best, pts[i].distance_squared_to(pts[j]))
	return sqrt(best)


static func _loop_points(curve: Curve2D, closed := true) -> PackedVector2Array:
	var pts := curve.get_baked_points()
	if closed and pts.size() > 2:
		pts.remove_at(pts.size() - 1)  # poslední = první
	return pts
