class_name Scenery3D
extends RefCounted
## Pomocné stavěče 3D geometrie bez assetů: kvádry/komolé jehlany (skály, věžáky,
## pilíře, tribuny) a města/kaňonu v pozadí. Všechno jde do SurfaceTool
## s barvami vrcholů, takže celá scenerie jsou jen pár meshů.

const ROCK_DARK := Color(0.36, 0.15, 0.09)
const ROCK_MID := Color(0.72, 0.34, 0.16)
const ROCK_LIGHT := Color(0.95, 0.62, 0.32)
const CONCRETE := Color(0.62, 0.6, 0.58)
const CONCRETE_DARK := Color(0.38, 0.37, 0.38)


## Trojúhelník s plochou normálou; vinutí se opraví podle `normal`.
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3,
		ca: Color, cb: Color, cc: Color, ua := Vector2.ZERO, ub := Vector2.ZERO,
		uc := Vector2.ZERO) -> void:
	if (b - a).cross(c - a).dot(normal) > 0.0:
		var t := b
		b = c
		c = t
		var tc := cb
		cb = cc
		cc = tc
		var tu := ub
		ub = uc
		uc = tu
	st.set_color(ca)
	st.set_normal(normal)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_color(cb)
	st.set_normal(normal)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_color(cc)
	st.set_normal(normal)
	st.set_uv(uc)
	st.add_vertex(c)


## Čtyřúhelník: a-b je „spodní“ hrana, c-d protilehlá (a-b-d-c po obvodu).
## uv_size = rozměr v UV (u, v); (0,0) = bez UV.
static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		normal: Vector3, col_bottom: Color, col_top: Color, uv_size := Vector2.ZERO) -> void:
	var ua := Vector2(0.0, uv_size.y)
	var ub := Vector2(uv_size.x, uv_size.y)
	var uc := Vector2(0.0, 0.0)
	var ud := Vector2(uv_size.x, 0.0)
	tri(st, a, b, c, normal, col_bottom, col_bottom, col_top, ua, ub, uc)
	tri(st, b, d, c, normal, col_bottom, col_top, col_top, ub, ud, uc)


## Orientovaný kvádr / komolý jehlan. `base` = střed spodní podstavy, t = směr
## „délky“ (jednotkový), n = směr „šířky“ (jednotkový, kolmý), výška míří nahoru.
## `top` = poměr horní podstavy k dolní (1 = kvádr). `tex_m` = metrů na dlaždici
## textury (u, v); (0,0) = bez UV. Spodní strana se nekreslí.
static func obox(st: SurfaceTool, base: Vector3, t: Vector3, n: Vector3, sx: float,
		sy: float, sz: float, top: float, col_b: Color, col_t: Color,
		tex_m := Vector2.ZERO) -> void:
	var hx := sx * 0.5
	var hz := sz * 0.5
	var b: Array[Vector3] = [
		base + t * hx + n * hz, base + t * hx - n * hz,
		base - t * hx - n * hz, base - t * hx + n * hz]
	var top_c := base + Vector3.UP * sy
	var tp: Array[Vector3] = [
		top_c + (t * hx + n * hz) * top, top_c + (t * hx - n * hz) * top,
		top_c + (-t * hx - n * hz) * top, top_c + (-t * hx + n * hz) * top]
	var mid := base + Vector3.UP * sy * 0.5
	for i in 4:
		var j := (i + 1) % 4
		var nr := (b[j] - b[i]).cross(tp[i] - b[i]).normalized()
		if nr.dot((b[i] + b[j]) * 0.5 - mid) < 0.0:
			nr = -nr
		var uv := Vector2.ZERO
		if tex_m.x > 0.0:
			uv = Vector2(b[i].distance_to(b[j]) / tex_m.x, sy / tex_m.y)
		quad(st, b[i], b[j], tp[i], tp[j], nr, col_b, col_t, uv)
	var nt := Vector3.UP
	var c2 := col_t
	tri(st, tp[0], tp[1], tp[2], nt, c2, c2, c2)
	tri(st, tp[0], tp[2], tp[3], nt, c2, c2, c2)


## Skalní věž/mesa: několik naskládaných komolých jehlanů s přechodem barvy.
static func rock(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator,
		width: float, height: float) -> void:
	rock_c(st, base, rng, width, height, ROCK_DARK, ROCK_MID, ROCK_LIGHT)


## Totéž s vlastní paletou (spodek, střed, vrchol).
static func rock_c(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator,
		width: float, height: float, c_dark: Color, c_mid: Color, c_light: Color) -> void:
	var layers := rng.randi_range(3, 6)
	var y := 0.0
	var w := width
	var d := width * rng.randf_range(0.6, 1.2)
	var yaw := rng.randf() * TAU
	for i in layers:
		var h := height / layers * rng.randf_range(0.7, 1.3) * (1.4 if i == 0 else 1.0)
		var t := Vector3(cos(yaw), 0.0, sin(yaw))
		var n := Vector3(-sin(yaw), 0.0, cos(yaw))
		var f0 := float(i) / layers
		var f1 := float(i + 1) / layers
		var band := 0.82 if i % 2 == 0 else 1.1  # vrstvy skal = pruhy
		var cb := c_dark.lerp(c_mid, f0 + 0.15) * band
		var ct := c_mid.lerp(c_light, f1) * band
		var off := Vector3(rng.randf_range(-0.1, 0.1) * w, 0.0, rng.randf_range(-0.1, 0.1) * d)
		obox(st, base + Vector3.UP * y + off, t, n, w, h, d, rng.randf_range(0.6, 0.95), cb, ct)
		y += h
		w *= rng.randf_range(0.7, 0.9)
		d *= rng.randf_range(0.7, 0.9)
		yaw += rng.randf_range(-0.3, 0.3)


## Textura oken: tmavá plocha s náhodně svítícími okny (albedo i emise).
static func make_window_texture(seed_value: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var img := Image.create_empty(16, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.07, 0.08, 0.12))
	var lit: Array[Color] = [Color(1.0, 0.82, 0.45), Color(0.45, 0.9, 1.0),
			Color(1.0, 0.5, 0.85), Color(1.0, 0.95, 0.8)]
	for y in range(1, 32, 2):
		for x in range(1, 16, 2):
			if rng.randf() < 0.45:
				img.set_pixel(x, y, lit[rng.randi() % lit.size()])
	img.set_pixel(0, 0, Color(0.05, 0.05, 0.08))
	return ImageTexture.create_from_image(img)


## Textura šachovnice (cílové vlajky).
static func make_checker_texture() -> ImageTexture:
	var img := Image.create_empty(8, 4, false, Image.FORMAT_RGBA8)
	for y in 4:
		for x in 8:
			img.set_pixel(x, y, Color.WHITE if (x + y) % 2 == 0 else Color(0.05, 0.05, 0.05))
	return ImageTexture.create_from_image(img)


## Obecný hranol/komolý kužel mezi dvěma body (kruhový nebo eliptický průřez, `squash` = (svisle, vodorovně)).
## Barva vrcholu se mění od `cb` (spodek průřezu) po `ct` (vršek). r1 <= 0 = špička.
static func tube(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, sides: int,
		cb: Color, ct: Color, squash := Vector2.ONE, cap0 := false, cap1 := false) -> void:
	var dir := (p1 - p0).normalized()
	var s := dir.cross(Vector3.UP)
	if s.length() < 0.01:
		s = dir.cross(Vector3.RIGHT)
	s = s.normalized()
	var u := s.cross(dir).normalized()
	var a0: Array[Vector3] = []
	var a1: Array[Vector3] = []
	var cols: Array[Color] = []
	for i in sides:
		var a := TAU * i / sides
		var ca := cos(a)
		var sa := sin(a)
		a0.append(p0 + s * (ca * r0 * squash.y) + u * (sa * r0 * squash.x))
		a1.append(p1 + s * (ca * r1 * squash.y) + u * (sa * r1 * squash.x))
		cols.append(cb.lerp(ct, (sa + 1.0) * 0.5))
	for i in sides:
		var j := (i + 1) % sides
		var cen := (a0[i] + a0[j] + a1[i] + a1[j]) * 0.25
		var axis := p0 + dir * (cen - p0).dot(dir)
		if r1 <= 0.0005:
			var nr := (a0[j] - a0[i]).cross(p1 - a0[i]).normalized()
			if nr.dot((a0[i] + a0[j]) * 0.5 - axis) < 0.0:
				nr = -nr
			tri(st, a0[i], a0[j], p1, nr, cols[i], cols[j], ct)
		else:
			var n2 := (a0[j] - a0[i]).cross(a1[i] - a0[i]).normalized()
			if n2.dot(cen - axis) < 0.0:
				n2 = -n2
			tri(st, a0[i], a0[j], a1[i], n2, cols[i], cols[j], cols[i])
			tri(st, a0[j], a1[j], a1[i], n2, cols[j], cols[j], cols[i])
	if cap1 and r1 > 0.0005:
		for i in sides:
			tri(st, p1, a1[i], a1[(i + 1) % sides], dir, ct, cols[i], cols[(i + 1) % sides])
	if cap0:
		for i in sides:
			tri(st, p0, a0[i], a0[(i + 1) % sides], -dir, cb, cols[i], cols[(i + 1) % sides])


## Rovný kužel se špičkou nahoře; poloměr patní kružnice se lehce chvěje (organický tvar), strany mají mírně jiný odstín.
static func cone(st: SurfaceTool, base: Vector3, r: float, h: float, sides: int, cb: Color, ct: Color,
		rng: RandomNumberGenerator, jit := 0.1) -> void:
	var apex := base + Vector3.UP * h
	var rot := rng.randf() * TAU
	var ring: Array[Vector3] = []
	for i in sides:
		var a := rot + TAU * i / sides
		var rr := r * (1.0 + rng.randf_range(-jit, jit))
		ring.append(base + Vector3(cos(a) * rr, rng.randf_range(-jit, jit) * h * 0.25, sin(a) * rr))
	for i in sides:
		var j := (i + 1) % sides
		var nr := (ring[j] - ring[i]).cross(apex - ring[i]).normalized()
		var mid := (ring[i] + ring[j]) * 0.5
		if nr.dot(mid - base) < 0.0:
			nr = -nr
		var sh := rng.randf_range(0.92, 1.06)
		tri(st, ring[i], ring[j], apex, nr, cb * sh, cb * sh, ct)


## Nepravidelná „koule“ (koruna stromu): pól, tři kruhy a pól, každý vrchol lehce posunutý.
static func blob(st: SurfaceTool, c: Vector3, rx: float, ry: float, rz: float, cb: Color, ct: Color,
		rng: RandomNumberGenerator, sides := 6, jit := 0.14) -> void:
	var lats: Array[float] = [-0.55, 0.3, 1.0]  # sin(šířky) kruhů
	var rings: Array = []
	for k in lats.size():
		var y := lats[k]
		var rr := sqrt(maxf(1.0 - y * y, 0.0))
		var row: Array[Vector3] = []
		var rot := k * 0.5 + rng.randf() * 0.3
		for i in sides:
			var a := rot + TAU * i / sides
			var f := 1.0 + rng.randf_range(-jit, jit)
			row.append(c + Vector3(cos(a) * rx * rr * f, y * ry * f, sin(a) * rz * rr * f))
		rings.append(row)
	var bottom := c + Vector3(0.0, -ry * 0.9, 0.0)
	var top := c + Vector3(0.0, ry * 1.0, 0.0)
	var shade := func(p: Vector3) -> Color:
		return cb.lerp(ct, clampf((p.y - c.y) / (2.0 * ry) + 0.5, 0.0, 1.0)) * rng.randf_range(0.94, 1.06)
	for i in sides:
		var j := (i + 1) % sides
		var r0: Array = rings[0]
		var r1: Array = rings[1]
		var r2: Array = rings[2]
		_blob_tri(st, c, bottom, r0[i], r0[j], shade)
		_blob_tri(st, c, r0[i], r1[i], r0[j], shade)
		_blob_tri(st, c, r0[j], r1[i], r1[j], shade)
		_blob_tri(st, c, r1[i], r2[i], r1[j], shade)
		_blob_tri(st, c, r1[j], r2[i], r2[j], shade)
		_blob_tri(st, c, r2[i], top, r2[j], shade)


static func _blob_tri(st: SurfaceTool, c: Vector3, a: Vector3, b: Vector3, d: Vector3, shade: Callable) -> void:
	var nr := (b - a).cross(d - a).normalized()
	if nr.dot((a + b + d) / 3.0 - c) < 0.0:
		nr = -nr
	tri(st, a, b, d, nr, shade.call(a), shade.call(b), shade.call(d))


## Hora s hřebeny: prstence poloměrů se šumem po obvodu, strmý vrchol, skála dole a sníh nad `snow_line`
## (0–1 výšky; sníh se na příkrých stěnách ztrácí, takže vzniknou skalní žlaby). `c_light` = barva sněhu / temene.
static func peak(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator, width: float, height: float,
		c_dark: Color, c_mid: Color, c_light: Color, snow_line := 0.5, sides := 12) -> void:
	var rings := 7
	var radius := width * 0.58
	height = minf(height, width * 0.85)  # žádné jehly: strmost omezena poměrem k šířce
	var ph: Array[float] = [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
	var fr: Array[float] = [float(rng.randi_range(2, 3)), float(rng.randi_range(4, 6)), float(rng.randi_range(7, 10))]
	var lean := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * width * 0.08
	var grid: Array = []
	var hs: Array = []
	for j in rings + 1:
		var f := float(j) / rings
		var row: Array[Vector3] = []
		var hrow: Array[float] = []
		for i in sides:
			var a := TAU * i / sides
			var ridge := 0.5 * sin(a * fr[0] + ph[0]) + 0.3 * sin(a * fr[1] + ph[1]) + 0.2 * sin(a * fr[2] + ph[2])
			var rr := radius * pow(1.0 - pow(f, 1.5), 0.8) * (1.0 + ridge * 0.32 * (1.0 - f) + rng.randf_range(-0.07, 0.07))
			var yy := height * pow(f, 1.3) * (1.0 + ridge * 0.12 * f + rng.randf_range(-0.04, 0.04) * f)
			if j == 0:
				yy = -height * 0.04
			if j == rings:
				rr = 0.0
				yy = height * 1.0
			row.append(base + lean * f * f + Vector3(cos(a) * rr, yy, sin(a) * rr))
			hrow.append(f)
		grid.append(row)
		hs.append(hrow)
	for j in rings:
		for i in sides:
			var i2 := (i + 1) % sides
			var ra: Array = grid[j]
			var rb: Array = grid[j + 1]
			if j == rings - 1:
				_peak_tri(st, base, ra[i], ra[i2], rb[i], height, c_dark, c_mid, c_light, snow_line, rng)
			else:
				_peak_tri(st, base, ra[i], ra[i2], rb[i], height, c_dark, c_mid, c_light, snow_line, rng)
				_peak_tri(st, base, ra[i2], rb[i2], rb[i], height, c_dark, c_mid, c_light, snow_line, rng)


static func _peak_tri(st: SurfaceTool, base: Vector3, a: Vector3, b: Vector3, c: Vector3, height: float,
		c_dark: Color, c_mid: Color, c_light: Color, snow_line: float, rng: RandomNumberGenerator) -> void:
	var nr := (b - a).cross(c - a).normalized()
	if nr.y < 0.0:
		nr = -nr
	var steep := 1.0 - smoothstep(0.3, 0.8, nr.y)  # 1 = svislá stěna: sníh se neudrží
	var cols: Array[Color] = []
	for p: Vector3 in [a, b, c]:
		var h := clampf((p.y - base.y) / height, 0.0, 1.0)
		var rock := c_dark.lerp(c_mid, smoothstep(0.0, 0.55, h))
		var sn := smoothstep(snow_line - 0.08, snow_line + 0.12, h + rng.randf_range(-0.04, 0.04)) * (1.0 - steep * 0.85)
		cols.append(rock.lerp(c_light, sn))
	tri(st, a, b, c, nr, cols[0], cols[1], cols[2])


## Kaktus: svislý kmen se dvěma rameny.
static func cactus(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator) -> void:
	var g := Color(0.16, 0.38, 0.17)
	var h := rng.randf_range(2.0, 4.5)
	var t := Vector3.RIGHT
	var n := Vector3.BACK
	obox(st, base, t, n, 0.5, h, 0.5, 0.85, g * 0.7, g)
	for sd: float in [-1.0, 1.0]:
		var y := h * rng.randf_range(0.35, 0.6)
		obox(st, base + Vector3(sd * 0.5, y, 0), t, n, 0.6, 0.25, 0.25, 1.0, g, g)
		obox(st, base + Vector3(sd * 0.75, y, 0), t, n, 0.25, h * 0.3, 0.25, 0.85, g * 0.8, g)


## Jehličnan: kmen a 5–6 kuželových pater (nepravidelné, tmavší dole, sníh na špičkách).
static func pine(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var trunk := Color(0.24, 0.15, 0.1)
	tube(st, base, base + Vector3.UP * height * 0.3, height * 0.045, height * 0.03, 5, trunk * 0.7, trunk)
	var green := Color(0.07, 0.25, 0.17) * rng.randf_range(0.8, 1.25)
	var snow := Color(0.93, 0.96, 1.0)
	var tiers := rng.randi_range(5, 6)
	for i in tiers:
		var f := float(i) / (tiers - 1)
		var y := height * (0.1 + 0.62 * f)
		var th := height * (0.34 - 0.1 * f)
		var r := height * (0.3 - 0.22 * f) * rng.randf_range(0.92, 1.1)
		cone(st, base + Vector3.UP * y, r, th, 7, green * 0.78, green.lerp(snow, 0.4 + 0.08 * i), rng, 0.12)


## Textura sněhu s jemným šumem (dlaždicová).
static func make_snow_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.03
	noise.fractal_octaves = 3
	var img := noise.get_seamless_image(128, 128)
	# Jemné vlny (závěje) a třpytky navíc k základnímu šumu.
	var drift := FastNoiseLite.new()
	drift.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	drift.frequency = 0.012
	var dimg := drift.get_seamless_image(128, 128)
	var rng := RandomNumberGenerator.new()
	rng.seed = 424
	var out := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var a := Color(0.97, 0.985, 1.0)
	var b := Color(0.72, 0.81, 0.93)
	for y in 128:
		for x in 128:
			var k := img.get_pixel(x, y).r * 0.55 + dimg.get_pixel(x, y).r * 0.6
			var c := a.lerp(b, clampf(k - 0.1, 0.0, 1.0))
			if rng.randf() < 0.012:
				c = Color(1, 1, 1)  # jiskřičky
			out.set_pixel(x, y, c)
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


## Textura písku s jemným šumem (dlaždicová).
static func make_sand_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var img := noise.get_seamless_image(128, 128)
	var out := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var a := Color(0.66, 0.4, 0.22)
	var b := Color(0.5, 0.28, 0.17)
	for y in 128:
		for x in 128:
			out.set_pixel(x, y, a.lerp(b, img.get_pixel(x, y).r))
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


## Asfalt: [albedo, normal map]. Šířka textury = celá šířka asfaltu (u 0–1), výška = jedna
## dlaždice podél trati. Dvě tmavší stopy pneumatik v jízdních pruzích (u ≈ 0.275 / 0.725,
## shodně s fialovými čárami), jemné zrno a světlé kamínky. Albedo je ve světlech 0.55–0.9,
## aby se dalo použít i jako roughness (tmavší stopy = lesklejší).
static func make_asphalt_textures() -> Array:
	var w := 128
	var h := 256
	var grain := FastNoiseLite.new()
	grain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	grain.frequency = 0.18
	grain.fractal_octaves = 3
	var gi := grain.get_seamless_image(w, h)
	var streak := FastNoiseLite.new()
	streak.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	streak.frequency = 0.02
	var si := streak.get_seamless_image(w, h)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var albedo := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	var bump := Image.create_empty(w, h, false, Image.FORMAT_L8)
	for y in h:
		for x in w:
			var u := float(x) / float(w)
			var g := gi.get_pixel(x, y).r  # 0..1
			var v := 0.78 + (g - 0.5) * 0.05
			var tracks := 0.0
			for c: float in [0.275, 0.725]:
				var d := (u - c) / 0.07
				tracks += exp(-d * d)
			# Nesouvislé, „potrhané“ stopy: síla se mění podél trati.
			var sv := 0.55 + 0.45 * si.get_pixel(x, y).r
			v *= 1.0 - 0.36 * clampf(tracks, 0.0, 1.0) * sv
			if rng.randf() < 0.005:
				v = minf(v * 1.12, 0.95)
			v = clampf(v, 0.0, 1.0)
			albedo.set_pixel(x, y, Color(v, v, v * 1.02))
			bump.set_pixel(x, y, Color(g, g, g))
	albedo.generate_mipmaps()
	bump.bump_map_to_normal_map(3.0)
	bump.generate_mipmaps()
	return [ImageTexture.create_from_image(albedo), ImageTexture.create_from_image(bump)]


## Měkká záře (slunce, svítidla) – radiální přechod.
static func make_halo_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1.0, 0.95, 0.8, 1.0), Color(1.0, 0.6, 0.25, 0.35),
		Color(1.0, 0.45, 0.15, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	return t


# --- Podmořská scenérie (trať Undersea) ----------------------------------------

## Větvený korál: kmen a 2-4 zužující se větve; část špiček svítí (`glow` = unshaded mesh).
static func coral_branch(st: SurfaceTool, glow: SurfaceTool, base: Vector3,
		rng: RandomNumberGenerator, col: Color, tall: float) -> void:
	var yaw := rng.randf() * TAU
	var t := Vector3(cos(yaw), 0.0, sin(yaw))
	var n := Vector3(-sin(yaw), 0.0, cos(yaw))
	var w := tall * 0.16
	obox(st, base, t, n, w, tall * 0.45, w, 0.7, col * 0.5, col * 0.75)
	var arms := rng.randi_range(2, 4)
	for i in arms:
		var a := TAU * i / arms + rng.randf() * 0.8
		var off := Vector3(cos(a), 0.0, sin(a)) * tall * 0.13
		var h := tall * rng.randf_range(0.5, 0.95)
		var aw := tall * 0.1
		var b := base + off + Vector3.UP * tall * 0.3
		obox(st, b, t, n, aw, h, aw, 0.5, col * 0.8, col)
		if glow != null and rng.randf() < 0.45:
			var tip := col * 1.8
			obox(glow, b + Vector3.UP * h, t, n, aw * 0.55, aw * 0.9, aw * 0.55, 1.0, tip, tip)


## Stolový korál: tenký stonek a široký plochý klobouk.
static func coral_table(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator,
		col: Color, width: float) -> void:
	var yaw := rng.randf() * TAU
	var t := Vector3(cos(yaw), 0.0, sin(yaw))
	var n := Vector3(-sin(yaw), 0.0, cos(yaw))
	var h := width * rng.randf_range(0.25, 0.5)
	obox(st, base, t, n, width * 0.16, h, width * 0.16, 0.8, col * 0.45, col * 0.6)
	obox(st, base + Vector3.UP * h, t, n, width, width * 0.12, width * rng.randf_range(0.7, 1.0), 0.65,
		col * 0.7, col)


## Vějířový korál: tenká široká deska.
static func coral_fan(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator,
		col: Color, height: float) -> void:
	var yaw := rng.randf() * TAU
	var t := Vector3(cos(yaw), 0.0, sin(yaw))
	var n := Vector3(-sin(yaw), 0.0, cos(yaw))
	obox(st, base, t, n, height * 0.9, height, height * 0.07, 0.55, col * 0.6, col)
	obox(st, base + t * height * 0.05, t, n, height * 0.55, height * 0.8, height * 0.1, 0.5, col * 0.5, col * 0.9)


## Řasa (kelp): úzké články nad sebou, které se postupně vychylují => zvlněný pás.
static func kelp(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var g := Color(0.1, 0.45, 0.22).lerp(Color(0.35, 0.65, 0.2), rng.randf())
	var yaw := rng.randf() * TAU
	var t := Vector3(cos(yaw), 0.0, sin(yaw))
	var n := Vector3(-sin(yaw), 0.0, cos(yaw))
	var segs := 6
	var h := height / segs
	var p := base
	var drift := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized() * height * 0.05
	for i in segs:
		var f := float(i) / segs
		obox(st, p, t, n, height * 0.045 * (1.0 - f * 0.5), h * 1.05, height * 0.012, 0.9,
			g * (0.6 + 0.5 * f), g * (0.7 + 0.5 * f))
		p += Vector3.UP * h + drift * (0.4 + f)


## Textura mořského dna: světlý písek s vlnkami (dlaždicová).
static func make_seabed_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.03
	noise.fractal_octaves = 3
	var img := noise.get_seamless_image(128, 128)
	var out := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var a := Color(0.55, 0.72, 0.7)
	var b := Color(0.3, 0.5, 0.58)
	for y in 128:
		for x in 128:
			var r := img.get_pixel(x, y).r
			var ripple := 0.5 + 0.5 * sin((x * 0.5 + r * 16.0) * 0.8)
			out.set_pixel(x, y, a.lerp(b, clampf(r * 0.7 + ripple * 0.3, 0.0, 1.0)))
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


## Textura zrychlovače (nitro pad): tmavý šestiúhelníkový rastr, tři zářící šipky ve směru jízdy
## (nahoru v obrázku = vpřed) a rám s pruhy po stranách. Barvy dává styl trati (`WorldView3D.THEMES[..]["boost"]`):
## base, grid, chev (3 barvy šipek odzadu dopředu), frame, hazard (pruhy; null = plný rám).
static func make_boost_texture(p: Dictionary) -> ImageTexture:
	const W := 256
	const H := 176
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	var base: Color = p["base"]
	var grid: Color = p["grid"]
	var chev: Array = p["chev"]
	var frame: Color = p["frame"]
	var hazard: Variant = p.get("hazard", null)
	var cx := W * 0.5
	var slope := 0.62
	var cosa := 1.0 / sqrt(1.0 + slope * slope)
	var apex_y := [22.0, 64.0, 106.0]  # špičky šipek: přední nahoře
	var cell := 15.0  # poloměr šestiúhelníku (px)
	var apo := cell * 0.866
	for y in H:
		for x in W:
			var col := base
			# Šestiúhelníkový rastr: nejbližší střed buňky a vzdálenost k hraně.
			var qx := x / (cell * 1.5)
			var row_off := 0.0
			var col_i := roundi(qx)
			if col_i % 2 != 0:
				row_off = apo
			var cy := roundf((y - row_off) / (apo * 2.0)) * apo * 2.0 + row_off
			var dx := x - col_i * cell * 1.5
			var dy := y - cy
			var d := maxf(absf(dy), maxf(absf(dx * 0.866 + dy * 0.5), absf(dx * 0.866 - dy * 0.5)))
			var edge := clampf((d - (apo - 1.6)) / 1.6, 0.0, 1.0)
			col = col.lerp(grid * 0.75, edge * 0.8)
			# Šipky.
			var adx := absf(x - cx)
			if adx < 86.0:
				for k in 3:
					var dist: float = absf(y - (apex_y[k] + adx * slope)) * cosa
					var cc: Color = chev[k]
					var core := clampf(1.0 - (dist - 7.0) / 2.0, 0.0, 1.0)
					var glow := exp(-dist / 9.0) * 0.55
					col = col.lerp(cc * 0.3, clampf(glow, 0.0, 1.0))
					col = col.lerp(cc, core)
			# Rám a boční pruhy.
			var bx := minf(x, W - 1 - x)
			var by := minf(y, H - 1 - y)
			if bx < 14.0:
				if hazard != null:
					col = (hazard as Color) if (int((y + x) / 11.0) % 2 == 0) else Color(0.08, 0.08, 0.08)
				else:
					col = frame.darkened(0.5)
				if bx > 11.0:
					col = frame
			elif by < 4.0 or bx < 17.0:
				col = frame
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Vodopád: stupňovitá skála z kulatých balvanů a proud vody jako zakřivená stuha, která se po stupních
## rozlévá, láme přes hrany a dole se rozstřikuje do tůně s pěnou. `dir` míří k trati, `side` podél stěny.
## Skála jde do `rock`, voda a pěna do `water` (svítící materiál).
static func waterfall(rock: SurfaceTool, water: SurfaceTool, q: Vector3, dir: Vector3, side: Vector3,
		width: float, height: float, rng: RandomNumberGenerator) -> void:
	var rd := Color(0.17, 0.19, 0.15)
	var rl := Color(0.42, 0.5, 0.31)
	var tiers := 3
	var cw := width * 0.2
	var tops: Array[float] = [height, height * rng.randf_range(0.58, 0.68), height * rng.randf_range(0.25, 0.34), 0.0]
	var fronts: Array[float] = [-8.0, 6.0, 19.0]
	# Jádro: stupně jako kvádry a přes ně kulaté balvany, které hrany zaoblí.
	for i in tiers:
		var back := -32.0
		var len := fronts[i] - back
		Scenery3D.obox(rock, q + dir * (back + len * 0.5), side, dir, width * (1.0 - i * 0.12), tops[i], len, 0.88, rd, rl * 0.9)
		var nb := 5 + i * 2
		for k in nb:
			var sx := (float(k) / (nb - 1) - 0.5) * width * (1.05 - i * 0.1) + rng.randf_range(-2.0, 2.0)
			if absf(sx) < cw * (0.9 + 0.2 * i) + 4.0:
				continue  # střed zůstává volný pro proud vody
			var ry := maxf(tops[i], 6.0) * rng.randf_range(0.28, 0.4)
			var c := q + dir * (fronts[i] - rng.randf_range(0.0, 4.0)) + side * sx
			c.y += tops[i] - ry * rng.randf_range(0.3, 0.9)
			Scenery3D.blob(rock, c, rng.randf_range(7.0, 11.0), ry, rng.randf_range(7.0, 10.0), rd, rl.lerp(Color(0.5, 0.62, 0.34), rng.randf() * 0.6), rng, 9, 0.08)
	# Boční věnec balvanů u paty a keře na římsách.
	for sg: float in [-1.0, 1.0]:
		for k in 3:
			var c := q + dir * (fronts[2] - 4.0 + k * 3.0) + side * sg * (width * 0.5 + rng.randf_range(0.0, 6.0))
			Scenery3D.blob(rock, c + Vector3.UP * 2.0, rng.randf_range(6.0, 9.0), rng.randf_range(4.0, 7.0), rng.randf_range(6.0, 9.0), rd, rl, rng, 9, 0.1)
	for i in 2:
		for k in 3:
			var c := q + dir * (fronts[i] - 5.0) + side * rng.randf_range(-width * 0.4, width * 0.4) + Vector3.UP * (tops[i] + 1.5)
			Scenery3D.blob(rock, c, rng.randf_range(3.0, 5.0), rng.randf_range(2.0, 3.5), rng.randf_range(3.0, 5.0), Color(0.08, 0.3, 0.1), Color(0.3, 0.62, 0.22), rng, 6, 0.2)
	# Profil proudu (dopředu, výška): start na skále, přes hranu každého stupně, dopad na další.
	var prof: Array[Vector2] = [Vector2(fronts[0] - 14.0, tops[0] + 0.9)]
	for i in tiers:
		var d0: float = fronts[i]
		var y0: float = tops[i]
		var y1: float = tops[i + 1]
		var drop := y0 - y1
		prof.append(Vector2(d0 - 0.5, y0 + 0.8))
		prof.append(Vector2(d0 + 1.2, y0 + 0.1))
		prof.append(Vector2(d0 + 2.3, y0 - drop * 0.35))
		prof.append(Vector2(d0 + 2.9, y0 - drop * 0.7))
		prof.append(Vector2(d0 + 3.6, y1 + 1.0))
		if i < tiers - 1:
			prof.append(Vector2(fronts[i + 1] - 6.0, y1 + 0.9))
	prof.append(Vector2(fronts[tiers - 1] + 7.0, 0.5))
	var n := prof.size()
	var strips := 4
	var pts: Array = []   # [střed, šířka] podle bodu profilu
	for j in n:
		var s := float(j) / (n - 1)
		var wob := sin(s * 9.0 + rng.randf()) * cw * 0.1
		var wd := cw * (0.75 + 0.55 * s) * (1.0 + 0.0)
		pts.append([q + dir * prof[j].x + Vector3.UP * prof[j].y + side * wob, wd])
	for j in n - 1:
		var a: Array = pts[j]
		var b: Array = pts[j + 1]
		var steep := absf(prof[j + 1].y - prof[j].y) / maxf(absf(prof[j + 1].x - prof[j].x), 0.1)
		var nrm := (dir + Vector3.UP * clampf(1.0 / maxf(steep, 0.2), 0.0, 3.0)).normalized()
		for k in strips:
			var u0 := float(k) / strips * 2.0 - 1.0
			var u1 := float(k + 1) / strips * 2.0 - 1.0
			var foam := clampf(0.05 + (0.3 if k % 2 == 0 else 0.0) + (0.0 if steep > 0.8 else 0.35), 0.0, 1.0)
			var cl := Color(0.03, 0.38, 0.9).lerp(Color(0.8, 0.95, 1.0), foam)
			var cl2 := Color(0.03, 0.38, 0.9).lerp(Color(0.8, 0.95, 1.0), clampf(foam + 0.1, 0.0, 1.0))
			Scenery3D.quad(water, b[0] + side * b[1] * u0, b[0] + side * b[1] * u1, a[0] + side * a[1] * u0, a[0] + side * a[1] * u1,
				nrm, cl2, cl)
	# Pěna a tůně: u paty každého stupně rozstřik, dole široká tůň.
	for i in tiers:
		var land := q + dir * (fronts[i] + 3.8) + Vector3.UP * (tops[i + 1] + 0.7)
		Scenery3D.blob(water, land, cw * 1.1, 1.6, 3.5, Color(0.65, 0.82, 0.92), Color(0.9, 0.97, 1.0), rng, 7, 0.2)
	var pool := q + dir * (fronts[tiers - 1] + 12.0)
	Scenery3D.cone(water, pool + Vector3.UP * 0.3, cw * 2.2, 0.5, 14, Color(0.03, 0.28, 0.5), Color(0.08, 0.5, 0.72), rng, 0.12)
	Scenery3D.blob(water, pool + Vector3.UP * 2.0, cw * 1.3, 3.0, 5.0, Color(0.7, 0.85, 0.93), Color(0.92, 0.98, 1.0), rng, 8, 0.25)


## Strom deštného pralesa: štíhlý kmen, kořenové náběhy a husté koruny z několika kopců listí.
static func jungle_tree(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var trunk := Color(0.28, 0.2, 0.12)
	var top := base + Vector3.UP * height * 0.66
	tube(st, base, top, height * 0.06, height * 0.028, 5, trunk * 0.65, trunk)
	var leaf := Color(0.1, 0.38, 0.14) * rng.randf_range(0.8, 1.3)
	var lit := Color(0.5, 0.8, 0.3)
	for i in 4:
		var a := rng.randf() * TAU
		var d := height * (0.0 if i == 0 else rng.randf_range(0.12, 0.3))
		var c := top + Vector3(cos(a) * d, height * (0.12 if i == 0 else rng.randf_range(-0.05, 0.1)), sin(a) * d)
		var r := height * rng.randf_range(0.2, 0.3)
		blob(st, c, r * 1.15, r * 0.7, r * 1.15, leaf * 0.65, leaf.lerp(lit, 0.2 + 0.1 * i), rng, 6, 0.15)


## Textura mřížky (dlaždicová): tmavý podklad se svítícími čarami.
static func make_grid_texture() -> ImageTexture:
	var img := Image.create(128, 128, true, Image.FORMAT_RGB8)
	img.fill(Color(0.02, 0.02, 0.06))
	var line := Color(0.15, 0.6, 1.0)
	for k in 128:
		for g in 4:
			for w in 3:
				img.set_pixel(k, g * 32 + w, line)
				img.set_pixel(g * 32 + w, k, line)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Textura lávového pole (dlaždicová): černý čedič se žhavými prasklinami (hrany šumu = žhavá láva).
static func make_lava_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.03
	noise.fractal_octaves = 3
	var img := noise.get_seamless_image(128, 128)
	var out := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var rock_a := Color(0.12, 0.09, 0.09)
	var rock_b := Color(0.22, 0.15, 0.13)
	var lava := Color(1.0, 0.42, 0.08)
	for y in 128:
		for x in 128:
			var v := img.get_pixel(x, y).r
			var c := rock_a.lerp(rock_b, v)
			# Úzký pás kolem hodnoty 0.5 = prasklina se žhavou lávou.
			var glow := clampf(1.0 - absf(v - 0.5) * 22.0, 0.0, 1.0)
			out.set_pixel(x, y, c.lerp(lava, glow * 0.85))
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


## Textura trávníku se sakurovými lístky (dlaždicová): světlá tráva, růžové skvrny.
static func make_petal_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.04
	noise.fractal_octaves = 3
	var img := noise.get_seamless_image(128, 128)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var out := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var a := Color(0.62, 0.78, 0.5)
	var b := Color(0.45, 0.64, 0.4)
	for y in 128:
		for x in 128:
			out.set_pixel(x, y, a.lerp(b, img.get_pixel(x, y).r))
	for i in 160:
		var px := rng.randi_range(0, 126)
		var py := rng.randi_range(0, 126)
		var pc := Color(1.0, 0.72, 0.82).lerp(Color(1.0, 0.9, 0.93), rng.randf())
		out.set_pixel(px, py, pc)
		out.set_pixel(px + 1, py, pc)
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


## Strom sakury: tmavý kmen s větvemi a 4 kulaté růžové koruny.
static func sakura_tree(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var trunk := Color(0.25, 0.15, 0.13)
	var top := base + Vector3(rng.randf_range(-0.06, 0.06), 0.0, rng.randf_range(-0.06, 0.06)) * height + Vector3.UP * height * 0.55
	tube(st, base, top, height * 0.055, height * 0.03, 5, trunk * 0.7, trunk)
	var pink := Color(1.0, 0.62, 0.76) * rng.randf_range(0.88, 1.08)
	var light := Color(1.0, 0.9, 0.94)
	for i in 4:
		var a := rng.randf() * TAU
		var d := height * (0.0 if i == 0 else rng.randf_range(0.18, 0.34))
		var c := top + Vector3(cos(a) * d, height * (0.05 + 0.04 * i) * (1.0 if i > 0 else 1.8), sin(a) * d)
		if i > 0:
			tube(st, top - Vector3.UP * height * 0.08, c - Vector3.UP * height * 0.1, height * 0.02, height * 0.012, 4, trunk * 0.7, trunk)
		var r := height * rng.randf_range(0.26, 0.36)
		blob(st, c, r, r * 0.75, r, pink * 0.78, pink.lerp(light, 0.35), rng, 6, 0.16)


## Brána torii: dva sloupy, dva příčné trámy a zahnutá stříška. `t` = směr trámu, `n` kolmo na něj.
static func torii(st: SurfaceTool, base: Vector3, t: Vector3, n: Vector3, width: float, height: float) -> void:
	var red := Color(0.85, 0.12, 0.1)
	var dark := Color(0.12, 0.08, 0.08)
	var pw := height * 0.07
	for sd: float in [-1.0, 1.0]:
		obox(st, base + t * (sd * width * 0.5), t, n, pw, height, pw, 0.88, red * 0.8, red)
	# Spodní příčka (nuki) a horní trám (kasagi) s přesahem.
	obox(st, base + Vector3.UP * height * 0.72, t, n, width, pw * 0.7, pw * 0.7, 1.0, red, red)
	obox(st, base + Vector3.UP * height * 0.94, t, n, width * 1.3, pw * 0.8, pw * 1.3, 1.0, dark, dark * 1.5)


## Zuhelnatělý kmen: tenký špičatý sloup s několika krátkými suky.
static func charred_tree(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var yaw := rng.randf() * TAU
	var t := Vector3(cos(yaw), 0.0, sin(yaw))
	var n := Vector3(-sin(yaw), 0.0, cos(yaw))
	var c := Color(0.1, 0.08, 0.08)
	obox(st, base, t, n, height * 0.08, height, height * 0.08, 0.15, c * 0.7, c * 1.6)
	for i in 2:
		var y := height * rng.randf_range(0.35, 0.7)
		var sd := 1.0 if i == 0 else -1.0
		obox(st, base + Vector3.UP * y + t * (sd * height * 0.03), t, n, height * 0.3, height * 0.04, height * 0.04,
			0.4, c, c * 1.4)


## Sopka: široký kužel z několika pater, na vrcholu žhavý kráter (svítící `glow` stavěč).
static func volcano_cone(st: SurfaceTool, glow: SurfaceTool, base: Vector3, rng: RandomNumberGenerator,
		width: float, height: float) -> void:
	var yaw := rng.randf() * TAU
	var t := Vector3(cos(yaw), 0.0, sin(yaw))
	var n := Vector3(-sin(yaw), 0.0, cos(yaw))
	var layers := 4
	var y := 0.0
	var w := width
	for i in layers:
		var h := height / layers
		var shade := 0.7 + 0.12 * i
		var cb := Color(0.14, 0.1, 0.1) * shade
		var ct := Color(0.26, 0.18, 0.16) * shade
		obox(st, base + Vector3.UP * y, t, n, w, h * 1.05, w, 0.72, cb, ct)
		y += h
		w *= 0.72
	# Žhavý kráter na vrcholu a světlý sloupec výparů nad ním.
	var lava := Color(1.0, 0.45, 0.1)
	obox(glow, base + Vector3.UP * (y - height * 0.02), t, n, w * 0.9, height * 0.05, w * 0.9, 1.0, lava, lava * 1.2)
	obox(glow, base + Vector3.UP * (y + height * 0.03), t, n, w * 0.35, height * 0.25, w * 0.35, 0.3, lava * 0.9, lava * 0.5)


## Šum 0–1 z celočíselné mřížky (hladká interpolace), pro nepravidelné okraje skvrn.
static func _vnoise(x: float, y: float, seed_value: int) -> float:
	var xi := floori(x)
	var yi := floori(y)
	var fx := x - xi
	var fy := y - yi
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var c: Array[float] = []
	for j in 2:
		for i in 2:
			c.append(float(hash(Vector3i(xi + i, yi + j, seed_value)) & 0xFFFF) / 65535.0)
	return lerpf(lerpf(c[0], c[1], fx), lerpf(c[2], c[3], fx), fy)


## Textura zpomalovače (RGBA, barva se přidává přes albedo_color): u = napříč, v = podél trati.
## Kluzká skvrna (kaluž / led / olej) je hladká se světlými odlesky, drsná (písek / štěrk / bláto) je zrnitá.
static func make_slow_texture(kind: int, tint: Color = Color(1, 1, 1)) -> ImageTexture:
	const W := 64
	const H := 192
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777 + kind
	for y in H:
		for x in W:
			var u := (x + 0.5) / W * 2.0 - 1.0
			var v := (y + 0.5) / H * 2.0 - 1.0
			var edge := _vnoise(x * 0.09, y * 0.07, kind) * 0.5 + _vnoise(x * 0.23, y * 0.17, kind + 5) * 0.25
			var r := sqrt(u * u * 1.05 + v * v * 0.55) + (edge - 0.375) * 0.8
			var a := smoothstep(1.0, 0.62, r)
			var lum: float
			if kind == 0:
				var sheen := _vnoise(x * 0.12, y * 0.05, 9)
				lum = 0.55 + 0.45 * smoothstep(0.55, 0.9, sheen) - 0.25 * r
				a *= 0.88
			else:
				var grain := rng.randf()
				lum = 0.55 + 0.45 * grain
				a *= 0.7 + 0.3 * grain
				if r > 0.7 and grain < 0.35:
					a = 0.0  # kameny rozstříklé u okraje
			var col := Color(lum * tint.r, lum * tint.g, lum * tint.b, clampf(a, 0.0, 1.0))
			# Varovný přerušovaný okraj (oranžový / červený), aby se zpomalovač nepletl se zrychlovačem.
			var warn_dash := fposmod(float(y) / 12.0, 1.0) < 0.6
			var ring := smoothstep(0.66, 0.74, r) * smoothstep(0.98, 0.9, r)
			if warn_dash and ring > 0.0 and a > 0.02:
				var warn := Color(1.0, 0.45, 0.05) if kind == 0 else Color(0.95, 0.12, 0.08)
				col = col.lerp(Color(warn.r, warn.g, warn.b, 1.0), ring)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


## Postavička diváka (tělo + hlava, ve výšce 0–1,5 m). Barva přes vertex color = bílá, tělo se barví instancí;
## hlavu poznává shader podle výšky (viz spectator_material).
static func spectator_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Color(1, 1, 1)
	obox(st, Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 0.5, 1.15, 0.32, 0.82, w, w)
	obox(st, Vector3(0.0, 1.17, 0.0), Vector3.RIGHT, Vector3.BACK, 0.28, 0.3, 0.28, 0.9, w, w)
	# Ruce zdvižené po stranách (končí pod výškou hlavy 1,1, aby je shader nebarvil jako pleť).
	for sx in [-1.0, 1.0]:
		obox(st, Vector3(sx * 0.33, 0.6, 0.0), Vector3.RIGHT, Vector3.BACK, 0.13, 0.48, 0.13, 1.0, w, w)
	return st.commit()


## Materiál diváků: barva těla z instance, hlava podle odstínu pleti (INSTANCE_CUSTOM.z), poskakování (x = fáze,
## y = rychlost). Jednoduchý osvětlený shader, ať v noci tmavne s prostředím.
static func spectator_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
varying vec3 body;
varying float head;
varying float tone;
void vertex() {
	head = step(1.1, VERTEX.y);
	body = COLOR.rgb;
	float k = max(sin(TIME * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x), 0.0);
	VERTEX.y += k * 0.28;
	tone = INSTANCE_CUSTOM.z;
}
void fragment() {
	vec3 skin = mix(vec3(0.95, 0.76, 0.62), vec3(0.42, 0.28, 0.2), tone);
	ALBEDO = mix(body, skin, head);
	ROUGHNESS = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m
