class_name RaceHud
extends Control
## Závodní HUD kreslený kódem: časomíra jízdy, duch (nejlepší čas tratě), minimapa
## otevřené trati, tachometr s nitro ukazatelem a výsledek v cíli s tlačítkem Znovu.

signal restart_requested
signal menu_requested
signal pause_requested

const FONT_COLOR := Color(0.96, 0.97, 1.0)
const ACCENT := Color(0.35, 0.75, 1.0)
const PURPLE := Color(0.8, 0.4, 1.0)
const ORANGE := Color(1.0, 0.55, 0.12)
const PANEL := Color(0.03, 0.03, 0.06, 0.62)
const GHOST_COLOR := Color(0.45, 0.9, 1.0)
const RIVAL_COLOR := Color(1.0, 0.82, 0.29)
const MAX_GAUGE_KMH := 450.0

var car: Car
var track: SplineTrack

var elapsed := 0.0
var finished := false
var countdown := 0.0
var nitro := 0.0  # 0..1
var track_name := "TRACK 02 (Canyon Run)"
var distance_m := 0.0
var track_length_m := 0.0
var finish_time := 0.0
var best_time := INF
## Zlatý duch soupeře (včerejší vítěz / rekordman): jméno a čas, prázdné jméno = žádný.
var rival_name := ""
var rival_time := 0.0
var new_record := false
## Tabulka TOP 10 této tratě a pořadí právě dojeté jízdy v ní (-1 = nevešla se).
var records: Records
var last_rank := -1

var _font: Font
var _again: Button
var _rec_btn: Button
var _menu_btn: Button
var _pause_btn: Button
var _show_table := false
var _map_pts := PackedVector2Array()
var _map_size := Vector2.ONE
var _map_min := Vector2.ZERO
var _map_scale := 1.0
var _speed_shown := 0.0
var _prev_countdown := 0.0
var _go_t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_again = Button.new()
	_again.text = "Znovu"
	_again.focus_mode = Control.FOCUS_NONE
	_again.add_theme_font_size_override("font_size", 26)
	_again.size = Vector2(220, 56)
	_again.visible = false
	_again.pressed.connect(func() -> void: restart_requested.emit())
	add_child(_again)
	_rec_btn = Button.new()
	_rec_btn.text = "Rekordy"
	_rec_btn.focus_mode = Control.FOCUS_NONE
	_rec_btn.add_theme_font_size_override("font_size", 18)
	_rec_btn.size = Vector2(120, 38)
	_rec_btn.pressed.connect(func() -> void: _show_table = not _show_table)
	add_child(_rec_btn)
	# Návrat do hlavního menu z výsledkové obrazovky.
	_menu_btn = Button.new()
	_menu_btn.text = "Menu"
	_menu_btn.focus_mode = Control.FOCUS_NONE
	_menu_btn.add_theme_font_size_override("font_size", 22)
	_menu_btn.size = Vector2(220, 48)
	_menu_btn.visible = false
	_menu_btn.pressed.connect(func() -> void: menu_requested.emit())
	add_child(_menu_btn)
	# Pauza (vlevo od středu, mimo zóny ovládání: horní pruh displeje se ignoruje).
	_pause_btn = Button.new()
	_pause_btn.text = "II"
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.add_theme_font_size_override("font_size", 22)
	_pause_btn.size = Vector2(56, 52)
	_pause_btn.pressed.connect(func() -> void: pause_requested.emit())
	add_child(_pause_btn)


func _process(dt: float) -> void:
	if car != null:
		_speed_shown = lerpf(_speed_shown, car.get_speed_kmh(), 1.0 - exp(-14.0 * dt))
	# Tlačítko Znovu je v cílovém výsledku (okamžitě po průjezdu cílem).
	_again.visible = finished
	_again.position = size * 0.5 + Vector2(-110, 168)
	_rec_btn.visible = not finished
	_pause_btn.visible = not finished
	_pause_btn.position = Vector2(size.x * 0.5 - 170, 10)
	_menu_btn.visible = finished
	_menu_btn.position = size * 0.5 + Vector2(-110, 232)
	# Pod tlačítky Restart (10–62) a Duch (66–104), aby se nepřekrývala.
	_rec_btn.position = Vector2(size.x * 0.5 - 60, 112)
	if _prev_countdown > 0.0 and countdown <= 0.0:
		_go_t = 0.9
	_prev_countdown = countdown
	_go_t = maxf(_go_t - dt, 0.0)
	queue_redraw()


## Minimapa = půdorys otevřené trati (od startu po cíl, bez uzavření smyčky).
func build_minimap() -> void:
	_map_pts.clear()
	if track == null:
		return
	var total := track.get_length()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var steps := int(ceil(total / 120.0))
	for i in range(steps + 1):
		var p := track.curve.sample_baked(minf(i * 120.0, total))
		_map_pts.append(p)
		lo = lo.min(p)
		hi = hi.max(p)
	_map_min = lo
	_map_size = hi - lo


func _draw() -> void:
	if car == null:
		return
	var vp := size
	_draw_speed_lines(vp)
	_draw_timer()
	_draw_run_panel()
	_draw_track_panel(vp)
	_draw_tacho(vp)
	if _show_table and not finished:
		_draw_table(Rect2(vp * 0.5 - Vector2(190, 160), Vector2(380, 340)), -1)
	if countdown > 0.0:
		_draw_countdown(vp)
	elif _go_t > 0.0:
		_draw_go(vp)
	if finished:
		_draw_result(vp)


func _text(pos: Vector2, text: String, font_size: int, color := FONT_COLOR,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	# Obrys pro čitelnost na jakémkoli pozadí.
	draw_string_outline(_font, pos, text, align, width, font_size, 5, Color(0, 0, 0, 0.85))
	draw_string(_font, pos, text, align, width, font_size, color)


func _draw_timer() -> void:
	draw_rect(Rect2(14, 14, 250, 100), PANEL)
	draw_rect(Rect2(14, 14, 4, 100), ACCENT)
	_text(Vector2(30, 70), _fmt(elapsed), 54, FONT_COLOR)
	_text(Vector2(32, 100), "ČAS JÍZDY", 20, ACCENT)


static func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


## Panel trati: délka a nejlepší čas (duch) této tratě.
func _draw_run_panel() -> void:
	var h := 126.0 if rival_name != "" else 96.0
	draw_rect(Rect2(14, 122, 250, h), PANEL)
	draw_rect(Rect2(14, 122, 4, h), PURPLE)
	_text(Vector2(30, 150), "DÉLKA TRATĚ", 16, Color(0.7, 0.75, 0.9))
	_text(Vector2(150, 150), "%.2f km" % (track_length_m / 1000.0), 18, FONT_COLOR,
		HORIZONTAL_ALIGNMENT_RIGHT, 100.0)
	var best_txt := "--:--.--" if best_time == INF else _fmt(best_time)
	_text(Vector2(30, 180), "DUCH", 16, GHOST_COLOR)
	_text(Vector2(150, 180), best_txt, 18, GHOST_COLOR, HORIZONTAL_ALIGNMENT_RIGHT, 100.0)
	if rival_name != "":
		_text(Vector2(30, 210), rival_name.to_upper().left(9), 16, RIVAL_COLOR)
		_text(Vector2(150, 210), _fmt(rival_time), 18, RIVAL_COLOR, HORIZONTAL_ALIGNMENT_RIGHT, 100.0)


## Startovní semafor (3 světla) + velká číslice v kruhu, který se během vteřiny smršťuje.
func _draw_countdown(vp: Vector2) -> void:
	var n := ceili(countdown)
	var frac := n - countdown  # 0..1 v rámci jedné číslice
	var c := Vector2(vp.x * 0.5, vp.y * 0.4)
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.22))
	# Semafor: svítí tolik červených, kolik zbývá do startu už uplynulo (1, 2, 3).
	var lit := 3 - n + 1
	var bar := Rect2(c + Vector2(-110, -150), Vector2(220, 56))
	draw_rect(bar, Color(0.02, 0.02, 0.05, 0.85))
	draw_rect(bar, Color(0.6, 0.65, 0.9, 0.6), false, 2.0)
	for i in 3:
		var p := bar.position + Vector2(40.0 + i * 70.0, 28.0)
		var on := i < lit
		draw_circle(p, 20.0, Color(0.12, 0.04, 0.04))
		if on:
			draw_circle(p, 27.0, Color(1.0, 0.1, 0.05, 0.25))
			draw_circle(p, 18.0, Color(1.0, 0.18, 0.1))
	# Číslice a kroužek odpočtu.
	var sz := int(130.0 * (1.12 - 0.2 * frac))
	draw_arc(c + Vector2(0, 20), 100.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - frac), 64,
		Color(ORANGE, 0.9), 7.0, true)
	draw_arc(c + Vector2(0, 20), 100.0, 0.0, TAU, 64, Color(1, 1, 1, 0.12), 3.0, true)
	_text(Vector2(c.x - vp.x * 0.5, c.y + 20.0 + sz * 0.35), str(n), sz,
		Color(ORANGE, 1.0 - frac * 0.4), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	_text(Vector2(0, c.y + 150.0), "PŘIPRAV SE", 22, Color(0.8, 0.85, 1.0, 0.85),
		HORIZONTAL_ALIGNMENT_CENTER, vp.x)


## Krátký zelený záblesk „JEĎ!“ po skončení odpočtu.
func _draw_go(vp: Vector2) -> void:
	var k := clampf(_go_t / 0.9, 0.0, 1.0)  # 1 -> 0
	var c := Vector2(vp.x * 0.5, vp.y * 0.4)
	var green := Color(0.25, 1.0, 0.45)
	var bar := Rect2(c + Vector2(-110, -150), Vector2(220, 56))
	draw_rect(bar, Color(0.02, 0.05, 0.03, 0.85 * k))
	for i in 3:
		var p := bar.position + Vector2(40.0 + i * 70.0, 28.0)
		draw_circle(p, 27.0, Color(green, 0.25 * k))
		draw_circle(p, 18.0, Color(green, k))
	var sz := int(150.0 * (1.0 + (1.0 - k) * 0.35))
	_text(Vector2(0, c.y + 20.0 + sz * 0.35), "JEĎ!", sz, Color(green, k),
		HORIZONTAL_ALIGNMENT_CENTER, vp.x)


func _draw_track_panel(vp: Vector2) -> void:
	var w := 270.0
	var plate := Rect2(vp.x - w - 14, 14, w, 196)
	draw_rect(plate, PANEL)
	draw_rect(Rect2(plate.position.x + plate.size.x - 4, plate.position.y, 4, plate.size.y), PURPLE)
	_text(plate.position + Vector2(14, 28), track_name, 18, FONT_COLOR)
	# Minimapa: drátový model otevřené trati (start = bílá tečka, cíl = fialová).
	var area := Rect2(plate.position + Vector2(14, 44), Vector2(w - 28, plate.size.y - 56))
	if _map_pts.size() < 3:
		return
	_map_scale = minf(area.size.x / maxf(_map_size.x, 1.0), area.size.y / maxf(_map_size.y, 1.0))
	var origin := area.position + (area.size - _map_size * _map_scale) * 0.5
	var poly := PackedVector2Array()
	for p in _map_pts:
		poly.append(origin + (p - _map_min) * _map_scale)
	draw_polyline(poly, Color(ACCENT, 0.35), 5.0, true)
	draw_polyline(poly, ACCENT, 1.6, true)
	draw_circle(poly[0], 4.0, Color.WHITE)
	draw_circle(poly[poly.size() - 1], 4.5, PURPLE)
	var me := Vector2(car.state.position.x, car.state.position.y)
	draw_circle(origin + (me - _map_min) * _map_scale, 4.5, ORANGE)


func _draw_tacho(vp: Vector2) -> void:
	var r := 92.0
	var c := Vector2(vp.x - r - 30, vp.y - r - 24)
	var a0 := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)
	draw_circle(c, r + 8.0, Color(0.02, 0.02, 0.05, 0.7))
	draw_arc(c, r, a0, a0 + sweep, 64, Color(0.2, 0.22, 0.3), 9.0, true)
	var ratio := clampf(_speed_shown / MAX_GAUGE_KMH, 0.0, 1.0)
	var col := ACCENT.lerp(ORANGE, smoothstep(0.55, 1.0, ratio))
	if ratio > 0.001:
		draw_arc(c, r, a0, a0 + sweep * ratio, 64, Color(col, 0.35), 15.0, true)
		draw_arc(c, r, a0, a0 + sweep * ratio, 64, col, 8.0, true)
	for i in 10:
		var f := i / 9.0
		var ang := a0 + sweep * f
		var d := Vector2.from_angle(ang)
		draw_line(c + d * (r - 18.0), c + d * (r - 8.0), Color(0.85, 0.88, 1.0, 0.8), 2.0)
		if i == 3 or i == 6:
			var lbl := str(int(MAX_GAUGE_KMH * f / 50.0) * 50)
			_text(c + d * (r - 34.0) + Vector2(-12, 5), lbl, 12, Color(0.8, 0.84, 0.95),
				HORIZONTAL_ALIGNMENT_CENTER, 24.0)
	var na := a0 + sweep * ratio
	draw_line(c, c + Vector2.from_angle(na) * (r - 22.0), ORANGE, 3.0, true)
	draw_circle(c, 7.0, ORANGE)
	_text(c + Vector2(-60, 46), str(roundi(_speed_shown)), 44, FONT_COLOR,
		HORIZONTAL_ALIGNMENT_CENTER, 120.0)
	_text(c + Vector2(-60, 68), "km/h", 16, Color(0.7, 0.75, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 120.0)
	# Nitro: svislý pruh vlevo od tachometru.
	var nx := c.x - r - 38.0
	var nh := 140.0
	var ny := c.y + r - nh
	draw_rect(Rect2(nx, ny, 16, nh), Color(0.02, 0.02, 0.05, 0.7))
	var fill := nh * clampf(nitro, 0.0, 1.0)
	var ncol := PURPLE.lerp(Color(0.4, 1.0, 1.0), clampf(nitro, 0.0, 1.0))
	draw_rect(Rect2(nx + 2, ny + nh - fill, 12, fill), ncol)
	draw_rect(Rect2(nx, ny, 16, nh), Color(0.6, 0.65, 0.9, 0.7), false, 1.5)
	_text(Vector2(nx - 20, ny - 8), "NITRO", 14, ncol, HORIZONTAL_ALIGNMENT_CENTER, 56.0)


## Rychlostní čáry v okrajích obrazu – náhrada motion blur (kmitají s časem).
func _draw_speed_lines(vp: Vector2) -> void:
	var ratio := clampf(car.state.speed / car.tuning.max_speed, 0.0, 1.4)
	var k := smoothstep(0.55, 1.2, ratio) + clampf(nitro, 0.0, 1.0) * 0.4
	if k <= 0.01:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_msec() / 45)
	var center := vp * 0.5
	for i in int(34.0 * k):
		var ang := rng.randf() * TAU
		var dir := Vector2.from_angle(ang)
		var reach := minf(vp.x * 0.5 / maxf(absf(dir.x), 0.001), vp.y * 0.5 / maxf(absf(dir.y), 0.001))
		var r1 := reach * rng.randf_range(0.62, 0.8)
		var r2 := reach * rng.randf_range(0.9, 1.05)
		draw_line(center + dir * r1, center + dir * r2, Color(1.0, 0.9, 0.8, 0.22 * k), 2.0)


## Výsledek v cíli: čas jízdy, rekord a tabulka TOP 10. Tlačítko Znovu je pod ním (viz _process).
func _draw_result(vp: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.45))
	var c := vp * 0.5
	var box := Rect2(c - Vector2(220, 250), Vector2(440, 400))
	draw_rect(box, Color(0.03, 0.03, 0.08, 0.92))
	draw_rect(box, ACCENT, false, 2.0)
	_text(c + Vector2(-200, -212), "CÍL!  %s" % _fmt(finish_time), 38, FONT_COLOR,
		HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	if new_record:
		_text(c + Vector2(-200, -180), "NOVÝ REKORD TRATĚ!", 20, ORANGE, HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	elif last_rank >= 0:
		_text(c + Vector2(-200, -180), "%d. místo v tabulce" % (last_rank + 1), 20, GHOST_COLOR,
			HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	elif best_time != INF:
		_text(c + Vector2(-200, -180), "Nejlepší čas  %s" % _fmt(best_time), 20, GHOST_COLOR,
			HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	_draw_table(Rect2(c - Vector2(190, 160), Vector2(380, 300)), last_rank)


## TOP 10 nejlepších časů; řádek `highlight` (0-based) je zvýrazněný.
func _draw_table(r: Rect2, highlight: int) -> void:
	if _show_table and not finished:
		draw_rect(r.grow(14), Color(0.03, 0.03, 0.08, 0.92))
		draw_rect(r.grow(14), ACCENT, false, 2.0)
	_text(r.position + Vector2(0, 18), "NEJLEPŠÍ ČASY", 18, ACCENT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var n := records.entries.size() if records != null else 0
	if n == 0:
		_text(r.position + Vector2(0, 80), "Zatím žádná dokončená jízda", 16, Color(0.7, 0.75, 0.9),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		return
	for i in n:
		var y := r.position.y + 52.0 + i * 27.0
		var col := ORANGE if i == highlight else (PURPLE if i == 0 else FONT_COLOR)
		if i == highlight:
			draw_rect(Rect2(r.position.x, y - 20, r.size.x, 25), Color(ORANGE, 0.18))
		_text(Vector2(r.position.x + 8, y), "%d." % (i + 1), 18, col)
		_text(Vector2(r.position.x + 50, y), _fmt(records.entries[i]["time"]), 18, col)
		_text(Vector2(r.position.x + 128, y), str(records.entries[i].get("name", "")).left(11), 16, col)
		_text(Vector2(r.position.x + 150, y), records.entries[i]["date"], 14,
			Color(col, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 158.0)
