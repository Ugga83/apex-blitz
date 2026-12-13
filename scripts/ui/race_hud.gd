class_name RaceHud
extends Control
## Závodní HUD kreslený kódem: časomíra jízdy, duch (nejlepší čas tratě),
## rychlost s nitro ukazatelem a barevné efekty zrychlení/brzdění/mimo trať a výsledek v cíli s tlačítkem Znovu.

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
var track_name := ""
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
var _speed_shown := 0.0
var _prev_speed := 0.0
## Vyhlazené zrychlení (px/s²): + zrychluje, − zpomaluje.
var _accel := 0.0
var _t := 0.0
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
		if dt > 0.0:
			_accel = lerpf(_accel, (car.state.speed - _prev_speed) / dt, 1.0 - exp(-8.0 * dt))
		_prev_speed = car.state.speed
		_t += dt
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


func _draw() -> void:
	if car == null:
		return
	var vp := size
	_draw_speed_lines(vp)
	_draw_state_fx(vp)
	_draw_timer()
	_draw_run_panel()
	_draw_speed_panel(vp)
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


## Stav jízdy: 1 = zrychluje, -1 = zpomaluje/brzdí/mimo trať, 0 = udržuje.
func _trend() -> int:
	if car.is_off_track or car.state.is_braking:
		return -1
	if _accel > 70.0:
		return 1
	if _accel < -70.0:
		return -1
	return 0


## Rychlost vpravo nahoře (mimo dosah palce) s barvou a šipkou podle zrychlování + nitro pruh.
func _draw_speed_panel(vp: Vector2) -> void:
	var p := Rect2(vp.x - 254, 14, 240, 130)
	var tr := _trend()
	var col := FONT_COLOR
	if tr > 0:
		col = Color(0.4, 1.0, 0.55)
	elif tr < 0:
		col = Color(1.0, 0.38, 0.3)
	draw_rect(p, PANEL)
	draw_rect(Rect2(p.end.x - 4, p.position.y, 4, p.size.y), col)
	_text(p.position + Vector2(14, 68), str(roundi(_speed_shown)), 64, col)
	_text(p.position + Vector2(16, 92), "km/h", 18, Color(0.7, 0.75, 0.9))
	# Šipka trendu.
	var c := p.position + Vector2(196, 50)
	var pulse := 0.75 + 0.25 * sin(_t * 10.0)
	if tr > 0:
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -22), c + Vector2(22, 8), c + Vector2(-22, 8)]), Color(col, pulse))
	elif tr < 0:
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, 22), c + Vector2(22, -8), c + Vector2(-22, -8)]), Color(col, pulse))
	else:
		draw_rect(Rect2(c + Vector2(-18, -4), Vector2(36, 8)), Color(0.7, 0.75, 0.9, 0.6))
	# Nitro: vodorovný pruh.
	var nx := p.position.x + 14.0
	var ny := p.position.y + 104.0
	var nw := p.size.x - 28.0
	var k := clampf(nitro, 0.0, 1.0)
	var ncol := PURPLE.lerp(Color(0.4, 1.0, 1.0), k)
	draw_rect(Rect2(nx, ny, nw, 14), Color(0.02, 0.02, 0.05, 0.7))
	draw_rect(Rect2(nx + 2, ny + 2, (nw - 4) * k, 10), ncol)
	draw_rect(Rect2(nx, ny, nw, 14), Color(0.6, 0.65, 0.9, 0.7), false, 1.5)
	_text(Vector2(nx + 4, ny - 4), "NITRO", 13, ncol)


## Barevný lem obrazovky: zelený = zrychluje, červený = brzdí, oranžový blikající = mimo trať,
## fialový = nitro. Plus nápis MIMO TRAŤ.
func _draw_state_fx(vp: Vector2) -> void:
	if finished or countdown > 0.0:
		return
	if car.is_off_track:
		var a := 0.38 + 0.14 * sin(_t * 14.0)
		_edge_glow(vp, Color(1.0, 0.3, 0.1, a), 150.0)
		_text(Vector2(0, vp.y * 0.3), "MIMO TRAŤ", 40, Color(1.0, 0.4, 0.2, 0.7 + 0.3 * sin(_t * 14.0)),
			HORIZONTAL_ALIGNMENT_CENTER, vp.x)
		return
	if car.state.is_braking and car.state.speed > 60.0:
		_edge_glow(vp, Color(1.0, 0.1, 0.1, 0.34), 120.0)
	elif car.last_input.boost and nitro > 0.0:
		_edge_glow(vp, Color(0.7, 0.35, 1.0, 0.36), 130.0)
	elif _accel > 70.0:
		_edge_glow(vp, Color(0.3, 1.0, 0.5, 0.26 * clampf(_accel / 500.0, 0.3, 1.0)), 100.0)


func _edge_glow(vp: Vector2, c: Color, d: float) -> void:
	var c0 := Color(c, 0.0)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(d, 0), Vector2(d, vp.y), Vector2(0, vp.y)]),
		PackedColorArray([c, c0, c0, c]))
	draw_polygon(PackedVector2Array([Vector2(vp.x, 0), Vector2(vp.x - d, 0), Vector2(vp.x - d, vp.y), Vector2(vp.x, vp.y)]),
		PackedColorArray([c, c0, c0, c]))
	draw_polygon(PackedVector2Array([Vector2(0, vp.y), Vector2(0, vp.y - d), Vector2(vp.x, vp.y - d), Vector2(vp.x, vp.y)]),
		PackedColorArray([c, c0, c0, c]))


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
	elif _my_rank() >= 0:
		_text(c + Vector2(-200, -180), "%d. místo v tabulce" % (_my_rank() + 1), 20, GHOST_COLOR,
			HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	elif best_time != INF:
		_text(c + Vector2(-200, -180), "Nejlepší čas  %s" % _fmt(best_time), 20, GHOST_COLOR,
			HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	_draw_table(Rect2(c - Vector2(190, 160), Vector2(380, 300)), _my_rank())


## Pořadí vlastní jízdy v zobrazené (online i lokální) tabulce; -1 = mimo TOP 10.
func _my_rank() -> int:
	if records != null and finished:
		var i := records.index_of(finish_time)
		if i >= 0 or records.from_server:
			return i
	return last_rank


## TOP 10 nejlepších časů; řádek `highlight` (0-based) je zvýrazněný.
func _draw_table(r: Rect2, highlight: int) -> void:
	if _show_table and not finished:
		draw_rect(r.grow(14), Color(0.03, 0.03, 0.08, 0.92))
		draw_rect(r.grow(14), ACCENT, false, 2.0)
	_text(r.position + Vector2(0, 18), ("SEZÓNA %s" % records.season_label()) if records != null else "NEJLEPŠÍ ČASY", 18, ACCENT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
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
