extends RefCounted
## Údolí džungle: souvislé skalní stěny podél celé trati, z nich padající vodopády s tůněmi
## a řeka na dně. Terén je síť bodů, jejichž výška roste se vzdáleností od trati, takže stěna
## nikdy nezasahuje do jiného úseku. Jen vzhled.

const CELL := 16.0        # m, rozteč sítě
const MARGIN := 450.0     # m kolem trati
const REACH := 140.0      # m, dál od trati už je plná výška
const FLOOR := 60.0       # m od osy: odsud stěna stoupá
const RIM := 108.0        # m od osy: hrana stěny
const FALL_STEP := 170.0  # m podél trati mezi vodopády
const RIVER_LAT := 48.0   # m od osy

const GRASS := Color(0.09, 0.27, 0.11)
const GRASS_HI := Color(0.18, 0.42, 0.15)
const ROCK := Color(0.13, 0.17, 0.15)
const ROCK_HI := Color(0.26, 0.28, 0.21)
const WATER := Color(0.02, 0.42, 0.95)
const FOAM := Color(0.85, 0.96, 1.0)

var spots: Array = []  # [pata vodopádu, směr k trati]

var _path := PackedVector2Array()  # osa trati v metrech (rovina XZ)
var _lo := Vector2.ZERO
var _nx := 0
var _nz := 0
var _v := PackedVector3Array()


func _init(path: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	_path = path
	var lo := path[0]
	var hi := path[0]
	for p in path:
		lo = lo.min(p)
		hi = hi.max(p)
	_lo = lo - Vector2.ONE * MARGIN
	_nx = int((hi.x - lo.x + MARGIN * 2.0) / CELL) + 2
	_nz = int((hi.y - lo.y + MARGIN * 2.0) / CELL) + 2
	var dist := PackedFloat32Array()
	dist.resize(_nx * _nz)
	dist.fill(REACH)
	var r := int(REACH / CELL) + 1
	for p in path:
		var cx := int((p.x - _lo.x) / CELL)
		var cz := int((p.y - _lo.y) / CELL)
		for z in range(maxi(cz - r, 0), mini(cz + r + 1, _nz)):
			for x in range(maxi(cx - r, 0), mini(cx + r + 1, _nx)):
				var d := p.distance_to(_lo + Vector2(x, z) * CELL)
				if d < dist[z * _nx + x]:
					dist[z * _nx + x] = d
	var noise := FastNoiseLite.new()
	noise.seed = 1919
	noise.frequency = 1.0
	_v.resize(_nx * _nz)
	for z in _nz:
		for x in _nx:
			var q := _lo + Vector2(x, z) * CELL + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
			var d: float = dist[z * _nx + x]
			var t := smoothstep(FLOOR, RIM, d + noise.get_noise_2d(q.x / 70.0, q.y / 70.0) * 14.0)
			var h := t * (50.0 + noise.get_noise_2d(q.x / 260.0, q.y / 260.0) * 32.0)
			h += t * noise.get_noise_2d(q.x / 45.0 + 9.0, q.y / 45.0) * 11.0
			# Lehké terasy, ať stěna vypadá jako skála, ne jako hladký val.
			h = lerpf(h, roundf(h / 16.0) * 16.0, 0.45)
			_v[z * _nx + x] = Vector3(q.x, maxf(h, 0.0), q.y)


## Vzdálenost bodu od trati (m).
func road_dist(q: Vector2) -> float:
	var best := INF
	for p in _path:
		best = minf(best, p.distance_squared_to(q))
	return sqrt(best)


## Výška terénu přesně podle trojúhelníků sítě.
func height_at(q: Vector2) -> float:
	var cx := int((q.x - _lo.x) / CELL)
	var cz := int((q.y - _lo.y) / CELL)
	for z in range(maxi(cz - 1, 0), mini(cz + 2, _nz - 1)):
		for x in range(maxi(cx - 1, 0), mini(cx + 2, _nx - 1)):
			for tri: Array in _cell(x, z):
				var a: Vector3 = tri[0]
				var b: Vector3 = tri[1]
				var c: Vector3 = tri[2]
				var w := Geometry3D.get_triangle_barycentric_coords(Vector3(q.x, 0.0, q.y),
					Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z), Vector3(c.x, 0.0, c.z))
				if w.x >= -0.001 and w.y >= -0.001 and w.z >= -0.001:
					return a.y * w.x + b.y * w.y + c.y * w.z
	return 0.0


func _cell(x: int, z: int) -> Array:
	var i := z * _nx + x
	var a := _v[i]
	var b := _v[i + 1]
	var c := _v[i + _nx]
	var d := _v[i + _nx + 1]
	if (x + z) % 2 == 0:
		return [[a, b, c], [b, d, c]]
	return [[a, b, d], [a, d, c]]


func build_terrain(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	for z in _nz - 1:
		for x in _nx - 1:
			for tri: Array in _cell(x, z):
				var a: Vector3 = tri[0]
				var b: Vector3 = tri[1]
				var c: Vector3 = tri[2]
				if maxf(a.y, maxf(b.y, c.y)) < 0.3:
					continue  # rovina je už zem trati
				var n := (c - a).cross(b - a).normalized()
				if n.y < 0.0:
					n = -n
				var col: Color
				if n.y > 0.78:
					col = GRASS.lerp(GRASS_HI, rng.randf())
				else:
					# Vrstvy skály po výšce, v nižších místech porostlé.
					col = ROCK.lerp(ROCK_HI, 0.5 + 0.5 * sin((a.y + b.y + c.y) / 3.0 * 0.28))
					if rng.randf() < 0.45:
						col = col.lerp(GRASS, 0.7)
				col *= rng.randf_range(0.9, 1.1)
				col.a = 1.0
				for v: Vector3 in [a, b, c]:
					st.set_color(col)
					st.set_normal(n)
					st.add_vertex(v)


## Řeka na jedné straně údolí; přeruší se tam, kde by zasáhla k jinému úseku.
func build_river(water: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var prev: Array = []
	for i in range(1, _path.size() - 1):
		var t := (_path[i + 1] - _path[i - 1]).normalized()
		var n := Vector2(-t.y, t.x)
		var c := _path[i] + n * (RIVER_LAT + sin(i * 0.35) * 4.0)
		if road_dist(c) < RIVER_LAT - 9.0 or height_at(c) > 1.0:
			prev = []
			continue
		var w := 5.5 + sin(i * 0.21) * 1.5
		var cur := [_at(c - n * w, 0.25), _at(c, 0.3), _at(c + n * w, 0.25)]
		if not prev.is_empty():
			var col := WATER.lerp(FOAM, rng.randf() * 0.22)
			for k in 2:
				Scenery3D.quad(water, prev[k], prev[k + 1], cur[k], cur[k + 1], Vector3.UP, col, col)
		prev = cur


static func _at(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## Vodopády střídavě po obou stranách: stékají po stěně z hrany až do tůně u řeky.
func build_falls(water: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var run := FALL_STEP * 0.5
	var side := 1.0
	for i in range(1, _path.size() - 1):
		run += _path[i].distance_to(_path[i - 1])
		if run < FALL_STEP:
			continue
		var t := (_path[i + 1] - _path[i - 1]).normalized()
		var n := Vector2(-t.y, t.x) * side
		var mid := _path[i] + n * (FLOOR + RIM) * 0.5
		# Na straně k jinému úseku stěna není; zkusí se další bod.
		if road_dist(mid) < (FLOOR + RIM) * 0.5 - 12.0 or height_at(_path[i] + n * RIM) < 26.0:
			side = -side
			continue
		run = 0.0
		side = -side
		_fall(water, rng, _path[i], n, t, rng.randf_range(7.0, 12.0))


func _fall(water: SurfaceTool, rng: RandomNumberGenerator, from: Vector2, n: Vector2, t: Vector2,
		half: float) -> void:
	var strips := 5
	var prev: Array = []
	var prev_y := 0.0
	var s := RIM + 12.0
	while s >= RIVER_LAT:
		var c := from + n * s + t * sin(s * 0.11) * 2.0
		# Dole se proud rozšiřuje.
		var w := half * lerpf(1.7, 0.7, clampf((s - FLOOR) / (RIM - FLOOR), 0.0, 1.0))
		var cur: Array[Vector3] = []
		for k in strips + 1:
			var p := c + t * w * (float(k) / strips * 2.0 - 1.0)
			cur.append(_at(p, maxf(height_at(p), 0.0) + 1.3))
		var y := cur[strips / 2].y
		if not prev.is_empty():
			var steep := clampf((prev_y - y) / 6.0, 0.0, 1.0)
			for k in strips:
				var foam := (0.85 if k % 2 == 1 else 0.2) * maxf(steep, 0.55) + rng.randf() * 0.2
				if s < FLOOR:
					foam *= 0.4
				var col := WATER.lerp(FOAM, clampf(foam, 0.0, 1.0))
				Scenery3D.quad(water, prev[k], prev[k + 1], cur[k], cur[k + 1], _at(-n, 0.6).normalized(), col, col)
		prev = cur
		prev_y = y
		s -= 3.0
	var foot := from + n * (FLOOR - 1.0)
	for k in 5:
		var p := foot + t * rng.randf_range(-half, half) * 1.4 + n * rng.randf_range(-2.0, 2.0)
		Scenery3D.blob(water, _at(p, height_at(p) + 1.0), rng.randf_range(2.0, 4.0), rng.randf_range(1.2, 2.6),
			rng.randf_range(2.0, 4.0), FOAM.darkened(0.12), FOAM, rng, 7, 0.25)
	var pool := from + n * RIVER_LAT
	Scenery3D.cone(water, _at(pool, 0.1), half * 2.0, 0.35, 14, WATER.darkened(0.25), WATER, rng, 0.15)
	spots.append([_at(foot, 0.0), _at(-n, 0.0)])
