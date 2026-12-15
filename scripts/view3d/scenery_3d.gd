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


## Jehličnan: kmen a čtyři ustupující patra „větví“ (komolé jehlany) s bílým sněhem na špičkách.
static func pine(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var yaw := rng.randf() * TAU
	var t := Vector3(cos(yaw), 0.0, sin(yaw))
	var n := Vector3(-sin(yaw), 0.0, cos(yaw))
	var trunk := Color(0.22, 0.14, 0.1)
	obox(st, base, t, n, height * 0.07, height * 0.22, height * 0.07, 0.9, trunk * 0.8, trunk)
	var green := Color(0.07, 0.24, 0.17) * rng.randf_range(0.8, 1.25)
	var snow := Color(0.93, 0.96, 1.0)
	var y := height * 0.14
	var w := height * 0.5
	for i in 4:
		var h := height * 0.26
		var yy := yaw + i * 0.5
		obox(st, base + Vector3.UP * y, Vector3(cos(yy), 0.0, sin(yy)), Vector3(-sin(yy), 0.0, cos(yy)),
			w, h, w, 0.12, green, green.lerp(snow, 0.55 + 0.1 * i))
		y += h * 0.7
		w *= 0.72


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


## Strom deštného pralesa: kmen a tři široké ustupující koruny.
static func jungle_tree(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var yaw := rng.randf() * TAU
	var t := Vector3(cos(yaw), 0.0, sin(yaw))
	var n := Vector3(-sin(yaw), 0.0, cos(yaw))
	var trunk := Color(0.28, 0.2, 0.12)
	obox(st, base, t, n, height * 0.09, height * 0.7, height * 0.09, 0.7, trunk * 0.7, trunk)
	var leaf := Color(0.1, 0.38, 0.14) * rng.randf_range(0.8, 1.3)
	var y := height * 0.5
	var w := height * 0.7
	for i in 3:
		var h := height * 0.22
		obox(st, base + Vector3.UP * y, t, n, w, h, w, 0.55, leaf * 0.7, leaf.lerp(Color(0.5, 0.8, 0.3), 0.3 + 0.15 * i))
		y += h * 0.8
		w *= 0.7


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


## Strom sakury: tmavý křivý kmen a tři široké růžové koruny.
static func sakura_tree(st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var yaw := rng.randf() * TAU
	var t := Vector3(cos(yaw), 0.0, sin(yaw))
	var n := Vector3(-sin(yaw), 0.0, cos(yaw))
	var trunk := Color(0.25, 0.15, 0.13)
	obox(st, base, t, n, height * 0.1, height * 0.55, height * 0.1, 0.65, trunk * 0.7, trunk)
	var pink := Color(1.0, 0.62, 0.76) * rng.randf_range(0.88, 1.08)
	var y := height * 0.4
	var w := height * 0.95
	for i in 3:
		var h := height * 0.24
		var yy := yaw + i * 0.7
		var off := Vector3(rng.randf_range(-0.1, 0.1) * w, 0.0, rng.randf_range(-0.1, 0.1) * w)
		obox(st, base + Vector3.UP * y + off, Vector3(cos(yy), 0.0, sin(yy)), Vector3(-sin(yy), 0.0, cos(yy)),
			w, h, w, 0.5, pink * 0.82, pink.lerp(Color(1.0, 0.9, 0.94), 0.25 + 0.15 * i))
		y += h * 0.75
		w *= 0.68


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
static func make_slow_texture(kind: int) -> ImageTexture:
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
			img.set_pixel(x, y, Color(lum, lum, lum, clampf(a, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## Postavička diváka (tělo + hlava, ve výšce 0–1,5 m). Barva přes vertex color = bílá, tělo se barví instancí;
## hlavu poznává shader podle výšky (viz spectator_material).
static func spectator_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Color(1, 1, 1)
	obox(st, Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 0.5, 1.15, 0.32, 0.82, w, w)
	obox(st, Vector3(0.0, 1.17, 0.0), Vector3.RIGHT, Vector3.BACK, 0.28, 0.3, 0.28, 0.9, w, w)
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
