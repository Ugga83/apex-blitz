class_name RaceHud
extends Control
## Závodní HUD kreslený kódem: časomíra jízdy, duch (nejlepší čas tratě),
## rychlost s nitro ukazatelem a barevné efekty zrychlení/brzdění/mimo trať a výsledek v cíli s tlačítkem Znovu.

signal restart_requested
signal menu_requested
signal pause_requested
signal next_requested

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
## Denní výzva: název modifikátoru ("" = běžná jízda). Cíl další medaile (0 = žádný) a jeho čas.
var mod_name := ""
## Štítek řádku s modifikátorem: VÝZVA nebo TURNAJ.
var mod_label := "VÝZVA"
## Zápas v turnaji: žádný restart, po jízdě se ukazuje stav zápasu (`duel_info`: viz Tournament.my_match,
## plus "wait" = čekám na server, "can_next" = je další jízda).
var duel := false
var duel_info: Dictionary = {}
## Jízda v Poháru: místo „ZNOVU“ je další pokus (spotřebuje se na serveru); `cup_error` = proč se čas nezapsal.
var cup := false
var cup_error := ""
var target_medal := 0
## Časy medailí na trati [bronz, stříbro, zlato] (0 = rekord tratě zatím neznáme).
var medal_times: Array = [0.0, 0.0, 0.0]
var target_time := 0.0
## Odměna za dojetou jízdu (viz Progress.award_race): XP, medaile, úroveň.
var reward: Dictionary = {}
## Penalizace „Čistá jízda“: zobrazí se u časomíry.
var penalty_t := 0.0
var penalty_sum := 0.0
## Zlatý duch soupeře (včerejší vítěz / rekordman): jméno a čas, prázdné jméno = žádný.
var rival_name := ""
var rival_time := 0.0
var new_record := false
## Tabulka TOP 10 této tratě a pořadí právě dojeté jízdy v ní (-1 = nevešla se).
var records: Records
var last_rank := -1

var _font: Font
var _sb_cyan: StyleBoxFlat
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
## Banner mezičasu sektoru (viz show_sector).
var sector_t := 0.0
var _sector_title := ""
var _sector_delta := ""
var _sector_col := Color.WHITE
## Záblesk obrazovky po checkpointu (zelená = rychleji, červená = pomaleji).
var _flash_t := 0.0
var _flash_k := 0.0
var _flash_col := Color.WHITE
var _sb_result: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiKit.number_font()
	_sb_cyan = UiKit.hud_box(UiKit.NEON_CYAN)
	_sb_result = UiKit.hud_box(Color(UiKit.NEON_CYAN, 0.85), Color(0.08, 0.1, 0.16, 0.94), 20, UiKit.CUT_TL | UiKit.CUT_BR, 0.4)
	_again = UiKit.menu_button("ZNOVU", 26, Vector2(240, 60), true)
	_again.size = Vector2(240, 60)
	_again.visible = false
	_again.pressed.connect(func() -> void:
		if duel or cup:
			next_requested.emit()
		else:
			restart_requested.emit())
	add_child(_again)
	_rec_btn = Button.new()
	_rec_btn.text = "REKORDY"
	UiKit.hud_button(_rec_btn)
	_rec_btn.size = Vector2(UiKit.TOP_ROW_W[1], UiKit.TOP_ROW_H)
	_rec_btn.pressed.connect(func() -> void: _show_table = not _show_table)
	add_child(_rec_btn)
	# Návrat do hlavního menu z výsledkové obrazovky.
	_menu_btn = UiKit.menu_button("MENU", 22, Vector2(240, 52))
	_menu_btn.size = Vector2(240, 52)
	_menu_btn.visible = false
	_menu_btn.pressed.connect(func() -> void: menu_requested.emit())
	add_child(_menu_btn)
	# Pauza (vlevo od středu, mimo zóny ovládání: horní pruh displeje se ignoruje).
	_pause_btn = Button.new()
	_pause_btn.text = "II  PAUZA"
	UiKit.hud_button(_pause_btn, 22)
	_pause_btn.size = Vector2(UiKit.SIDE_BTN_W[0], UiKit.SIDE_BTN_H)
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
	_again.visible = finished and (not duel or bool(duel_info.get("can_next", false)))
	_again.text = "DALŠÍ JÍZDA" if duel else "ZNOVU"
	if cup:
		var left := Tournament.cup_left(GameSettings.tournament_track)
		_again.visible = finished and left > 0
		_again.text = "DALŠÍ POKUS (%d)" % left
	_again.position = size * 0.5 + Vector2(-120, 168)
	_rec_btn.visible = not finished and not duel
	_pause_btn.visible = not finished
	_pause_btn.position = Vector2(size.x + UiKit.side_btn_x(0), 12)
	_menu_btn.visible = finished
	_menu_btn.position = size * 0.5 + Vector2(-120, 240)
	# Horní řada uprostřed: Duch (v DebugHud), Rekordy; Pauza a Restart jsou vpravo u panelu rychlosti.
	_rec_btn.position = Vector2(size.x + UiKit.top_row_x(1), 10)
	if _prev_countdown > 0.0 and countdown <= 0.0:
		_go_t = 0.9
	_prev_countdown = countdown
	_go_t = maxf(_go_t - dt, 0.0)
	sector_t = maxf(sector_t - dt, 0.0)
	penalty_t = maxf(penalty_t - dt, 0.0)
	_flash_t = maxf(_flash_t - dt / 1.1, 0.0)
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
	if GameSettings.minimap and not finished and not _show_table:
		_draw_minimap(vp)
	if _show_table and not finished:
		_draw_table(_table_rect(vp * 0.5, vp), -1)
	if _flash_t > 0.0 and not finished:
		_draw_flash(vp)
	if sector_t > 0.0 and not finished:
		_draw_sector(vp)
	if countdown > 0.0:
		_draw_countdown(vp)
	elif _go_t > 0.0:
		_draw_go(vp)
	if finished:
		_draw_result(vp)


const MAP_SIZE := 210.0
const MAP_AHEAD_M := 330.0
const MAP_BEHIND_M := 70.0
## Barvy zatáček podle ostrosti (minimapa i tabule u trati).
const HINT_COLORS := [Color(0.3, 0.95, 0.45), Color(1.0, 0.7, 0.1), Color(1.0, 0.25, 0.2)]


## Otáčecí minimapa pod panelem rychlosti: auto dole uprostřed míří vždy nahoru, trať se otáčí pod ním.
## Zatáčky jsou obarvené podle ostrosti, cíl je bílá příčka.
func _draw_minimap(vp: Vector2) -> void:
	if track == null:
		return
	var r := Rect2(vp.x - MAP_SIZE - 14.0, 156.0, MAP_SIZE, MAP_SIZE)
	draw_style_box(_sb_cyan, r)
	var inner := r.grow(-8.0)
	var clip := PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), inner.end,
		Vector2(inner.position.x, inner.end.y)])
	var me := Vector2(r.get_center().x, r.end.y - 44.0)
	var k := (me.y - inner.position.y) / (MAP_AHEAD_M * 10.0)  # px mapy na px trati
	var rot := -car.state.heading - PI * 0.5
	var progress := car.get_track_sample().progress
	var total := track.get_length()
	var from := maxf(progress - MAP_BEHIND_M * 10.0, 0.0)
	var to := minf(progress + MAP_AHEAD_M * 13.0, total)  # s rezervou pro zatáčky, které se vracejí
	var at := func(o: float) -> Vector2:
		return me + (track.curve.sample_baked(o) + track.global_position - car.state.position).rotated(rot) * k
	var line := func(a: float, b: float, width: float, color: Color) -> void:
		if b - a < 1.0:
			return
		var pts := PackedVector2Array()
		var o := a
		while o < b:
			pts.append(at.call(o))
			o += 80.0
		pts.append(at.call(b))
		for part in Geometry2D.intersect_polyline_with_polygon(pts, clip):
			draw_polyline(part, color, width, true)
	line.call(from, to, 15.0, Color(0, 0, 0, 0.6))
	line.call(from, to, 9.0, Color(0.85, 0.9, 1.0))
	for c: Dictionary in track.corners:
		line.call(maxf(float(c["from"]), from), minf(float(c["to"]), to), 9.0, HINT_COLORS[int(c["level"]) - 1])
	if to >= total:
		var fin: Vector2 = at.call(total)
		if inner.has_point(fin):
			var side := (at.call(total - 80.0) as Vector2 - fin).normalized().orthogonal()
			draw_line(fin - side * 13.0, fin + side * 13.0, Color.WHITE, 5.0, true)
	var arrow := PackedVector2Array([me + Vector2(0, -13), me + Vector2(9, 10), me + Vector2(0, 5), me + Vector2(-9, 10)])
	draw_colored_polygon(arrow, UiKit.NEON_MAGENTA)
	draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color.WHITE, 2.0, true)


## Penalizace za náraz (modifikátor „Čistá jízda“).
func add_penalty(s: float) -> void:
	penalty_sum = s + (penalty_sum if penalty_t > 0.0 else 0.0)
	penalty_t = 1.6


## Text se zářivým obrysem barvy `glow` (neonový nádech) pod čistým textem.
## Banner po průjezdu sektorem: mezičas a rozdíl (zelená = rychlejší než nejlepší jízda).
func show_sector(idx: int, split: float, delta: float) -> void:
	_sector_title = "SEKTOR %d  ·  %s" % [idx, _fmt(split)]
	if is_nan(delta):
		_sector_delta = ""
		_sector_col = ACCENT
	else:
		_sector_delta = "%s%.2f" % ["+" if delta >= 0.0 else "-", absf(delta)]
		_sector_col = Color(1.0, 0.35, 0.3) if delta > 0.0 else Color(0.35, 1.0, 0.5)
	sector_t = 2.6
	_flash_t = 1.0
	# Síla záblesku roste s rozdílem (1,5 s = plná).
	_flash_k = 0.45 if is_nan(delta) else clampf(0.5 + absf(delta) / 1.5, 0.5, 1.0)
	_flash_col = Color(UiKit.NEON_CYAN) if is_nan(delta) else _sector_col


## Barevný záblesk přes celou obrazovku: závoj + zářivé okraje, rychle doznívá.
func _draw_flash(vp: Vector2) -> void:
	var k := _flash_k * _flash_t * _flash_t
	draw_rect(Rect2(Vector2.ZERO, vp), Color(_flash_col, 0.30 * k))
	var steps := 8
	var band := minf(vp.x, vp.y) * 0.28 / steps
	for i in steps:
		var al := 0.55 * k * (1.0 - float(i) / steps)
		var d := band * i
		draw_rect(Rect2(0, d, vp.x, band), Color(_flash_col, al))
		draw_rect(Rect2(0, vp.y - d - band, vp.x, band), Color(_flash_col, al))
		draw_rect(Rect2(d, 0, band, vp.y), Color(_flash_col, al))
		draw_rect(Rect2(vp.x - d - band, 0, band, vp.y), Color(_flash_col, al))


func _draw_sector(vp: Vector2) -> void:
	var a := clampf(sector_t / 0.5, 0.0, 1.0)
	var cx := vp.x * 0.5
	var r := Rect2(cx - 190, 74, 380, 130 if _sector_delta != "" else 44)
	draw_style_box(_sb_cyan, r)
	_text(Vector2(cx - 180, 102), _sector_title, 24, Color(UiKit.NEON_CYAN, a), HORIZONTAL_ALIGNMENT_CENTER, 360.0)
	if _sector_delta != "":
		_glow_text(Vector2(cx - 180, 184), _sector_delta, 78, Color(_sector_col, a), Color(_sector_col, a),
			HORIZONTAL_ALIGNMENT_CENTER, 360.0, UiKit.number_font())


func _glow_text(pos: Vector2, text: String, font_size: int, color: Color, glow: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, font: Font = null) -> void:
	var f := font if font != null else _font
	draw_string_outline(f, pos, text, align, width, font_size, 14, Color(glow, 0.16))
	draw_string_outline(f, pos, text, align, width, font_size, 7, Color(glow, 0.35))
	draw_string(f, pos, text, align, width, font_size, color)


func _text(pos: Vector2, text: String, font_size: int, color := FONT_COLOR,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	# Obrys pro čitelnost na jakémkoli pozadí.
	draw_string_outline(_font, pos, text, align, width, font_size, 5, Color(0, 0, 0, 0.85))
	draw_string(_font, pos, text, align, width, font_size, color)


## Panel s časem jízdy vlevo nahoře: skosený tmavý panel, neonový okraj, zářící čas.
func _draw_timer() -> void:
	var r := Rect2(14, 12, 276, 90)
	draw_style_box(_sb_cyan, r)
	_glow_text(Vector2(30, 66), _fmt(elapsed), 56, Color(0.92, 0.98, 1.0), UiKit.NEON_CYAN,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, UiKit.number_font())
	_text(Vector2(34, 92), "ČAS JÍZDY", 19, UiKit.NEON_CYAN)
	if penalty_t > 0.0:
		var a := clampf(penalty_t / 0.5, 0.0, 1.0)
		_glow_text(Vector2(176, 92), "+%.1f s" % penalty_sum, 26, Color(1.0, 0.35, 0.3, a), Color(1.0, 0.2, 0.2, a),
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, UiKit.number_font())


static func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


## Panel trati: můj nejlepší čas, soupeř (rekordman) a časy medailí (nebo modifikátor výzvy).
func _draw_run_panel() -> void:
	var show_medals := mod_name == "" and medal_times.size() == 3 and float(medal_times[0]) > 0.0
	var rows := 1 + (1 if rival_name != "" else 0) + (3 if show_medals else 0) + (1 if mod_name != "" else 0)
	var r := Rect2(14, 112, 276, 20.0 + 34.0 * rows)
	draw_style_box(_sb_cyan, r)
	var dim := Color(0.7, 0.78, 0.95)
	var y := r.position.y + 34.0
	# Můj nejlepší čas (z mého ducha).
	_icon_stopwatch(Vector2(r.position.x + 28.0, y - 7.0), GHOST_COLOR)
	_text(Vector2(r.position.x + 50.0, y), "MŮJ ČAS", 17, dim)
	_text(Vector2(r.position.x + 120.0, y), "--:--.--" if best_time == INF else _fmt(best_time), 20, GHOST_COLOR,
		HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 136.0)
	if rival_name != "":
		y += 34.0
		_icon_stopwatch(Vector2(r.position.x + 28.0, y - 7.0), RIVAL_COLOR)
		_text(Vector2(r.position.x + 50.0, y), rival_name.to_upper().left(9), 17, RIVAL_COLOR)
		_text(Vector2(r.position.x + 120.0, y), _fmt(rival_time), 20, RIVAL_COLOR,
			HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 136.0)
	if mod_name != "":
		y += 34.0
		_icon_medal(Vector2(r.position.x + 28.0, y - 7.0), 7.0, ORANGE)
		_text(Vector2(r.position.x + 50.0, y), mod_label, 17, dim)
		_text(Vector2(r.position.x + 110.0, y), mod_name.to_upper(), 20, ORANGE,
			HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 126.0)
	elif show_medals:
		# Zlato, stříbro, bronz: čas medaile; získaná má fajfku, další cíl svítí naplno.
		for m in [3, 2, 1]:
			y += 34.0
			var mt := float(medal_times[m - 1])
			var have := best_time != INF and best_time <= mt
			var mc: Color = Progress.MEDAL_COLORS[m]
			var a := 1.0 if (m == target_medal or have) else 0.55
			_icon_medal(Vector2(r.position.x + 28.0, y - 7.0), 7.0, Color(mc, a))
			_text(Vector2(r.position.x + 50.0, y), String(Progress.MEDAL_NAMES[m]).to_upper(), 17, Color(dim, a))
			_text(Vector2(r.position.x + 120.0, y), _fmt(mt), 20, Color(mc, a),
				HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 136.0 - (22.0 if have else 0.0))
			if have:
				var c := Vector2(r.end.x - 24.0, y - 7.0)
				draw_polyline(PackedVector2Array([c + Vector2(-6, 0), c + Vector2(-2, 5), c + Vector2(7, -6)]),
					Color(0.4, 1.0, 0.55), 2.5, true)


## Ikona medaile: kotouč se stuhou.
func _icon_medal(c: Vector2, r: float, col: Color) -> void:
	draw_line(c + Vector2(-r * 0.5, -r * 1.9), c + Vector2(-r * 0.15, -r * 0.4), Color(col, 0.7), maxf(r * 0.28, 2.0), true)
	draw_line(c + Vector2(r * 0.5, -r * 1.9), c + Vector2(r * 0.15, -r * 0.4), Color(col, 0.7), maxf(r * 0.28, 2.0), true)
	draw_circle(c + Vector2(0, r * 0.2), r, col)
	draw_arc(c + Vector2(0, r * 0.2), r, 0.0, TAU, 20, Color(0, 0, 0, 0.55), maxf(r * 0.16, 1.5), true)
	draw_arc(c + Vector2(0, r * 0.2), r * 0.55, 0.0, TAU, 16, Color(1, 1, 1, 0.45), maxf(r * 0.12, 1.0), true)


## Ikona „cesta“: dva body spojené křivkou.
func _icon_route(c: Vector2, col: Color) -> void:
	draw_polyline(PackedVector2Array([c + Vector2(-8, 8), c + Vector2(-2, -2), c + Vector2(4, 6), c + Vector2(9, -7)]),
		col, 2.0, true)
	draw_circle(c + Vector2(-8, 8), 3.0, col)
	draw_arc(c + Vector2(9, -7), 3.5, 0.0, TAU, 12, col, 2.0, true)


## Ikona stopek.
func _icon_stopwatch(c: Vector2, col: Color) -> void:
	draw_arc(c + Vector2(0, 2), 8.0, 0.0, TAU, 20, col, 2.0, true)
	draw_line(c + Vector2(0, 2), c + Vector2(3.5, -2.5), col, 2.0, true)
	draw_line(c + Vector2(-2.5, -8), c + Vector2(2.5, -8), col, 2.0, true)


## Odpočet: velké zářící číslo v prstenci tachometru (270°, otevřeném dole, ubývá během
## vteřiny) s ryskami a nápisem PŘIPRAV SE. Semafor s lampami je ve 3D na startovní bráně.
func _draw_countdown(vp: Vector2) -> void:
	var n := ceili(countdown)
	var frac := n - countdown  # 0..1 v rámci jedné číslice
	var c := Vector2(vp.x * 0.5, vp.y * 0.4)
	var pop := 1.0 + 0.16 * pow(1.0 - frac, 3.0)  # číslice se na začátku vteřiny „nafoukne“
	var sz := int(135.0 * pop)
	var a0 := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)
	var ring_c := c + Vector2(0, 14)
	# Rysky na prstenci (ubývající část svítí).
	for i in 28:
		var k := float(i) / 27.0
		var ang := a0 + sweep * k
		var lit := k <= 1.0 - frac
		var d := Vector2.from_angle(ang)
		draw_line(ring_c + d * 112.0, ring_c + d * (122.0 if i % 3 == 0 else 118.0),
			Color(ORANGE, 0.95 if lit else 0.18), 2.5 if i % 3 == 0 else 1.5, true)
	draw_arc(ring_c, 100.0, a0, a0 + sweep, 64, Color(1, 1, 1, 0.1), 4.0, true)
	draw_arc(ring_c, 100.0, a0, a0 + sweep * (1.0 - frac), 64, Color(ORANGE, 0.28), 14.0, true)
	draw_arc(ring_c, 100.0, a0, a0 + sweep * (1.0 - frac), 64, Color(1.0, 0.7, 0.3, 0.95), 5.0, true)
	_glow_text(Vector2(c.x - vp.x * 0.5, ring_c.y + sz * 0.34), str(n), sz,
		Color(1.0, 0.62, 0.2, 1.0 - frac * 0.35), ORANGE, HORIZONTAL_ALIGNMENT_CENTER, vp.x,
		UiKit.number_font())
	_glow_text(Vector2(0, ring_c.y + 104.0), "«  PŘIPRAV SE  »", 26, Color(1.0, 0.72, 0.32, 0.95), ORANGE,
		HORIZONTAL_ALIGNMENT_CENTER, vp.x)


## Krátký zelený záblesk „JEĎ!“ po skončení odpočtu (zelené lampy svítí ve 3D).
func _draw_go(vp: Vector2) -> void:
	var k := clampf(_go_t / 0.9, 0.0, 1.0)  # 1 -> 0
	var c := Vector2(vp.x * 0.5, vp.y * 0.4)
	var green := Color(0.25, 1.0, 0.45)
	var sz := int(150.0 * (1.0 + (1.0 - k) * 0.35))
	_glow_text(Vector2(0, c.y + 20.0 + sz * 0.35), "JEĎ!", sz, Color(green, k), green,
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


## Rychlost vpravo nahoře (mimo dosah palce): číslo s barvou podle zrychlování, kruhový
## tachometr s ručkou a nitro pruh.
func _draw_speed_panel(vp: Vector2) -> void:
	var p := Rect2(vp.x - 310, 12, 296, 134)
	var tr := _trend()
	var col := FONT_COLOR
	if tr > 0:
		col = Color(0.4, 1.0, 0.55)
	elif tr < 0:
		col = Color(1.0, 0.38, 0.3)
	draw_style_box(_sb_cyan, p)
	_glow_text(p.position + Vector2(20, 72), str(roundi(_speed_shown)), 66, col, Color(col, 0.9),
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, UiKit.number_font())
	_text(p.position + Vector2(22, 98), "km/h", 20, Color(0.7, 0.78, 0.95))
	# Šipka trendu vedle „km/h“.
	var c := p.position + Vector2(96, 90)
	var pulse := 0.75 + 0.25 * sin(_t * 10.0)
	if tr > 0:
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(9, 5), c + Vector2(-9, 5)]), Color(col, pulse))
	elif tr < 0:
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, 9), c + Vector2(9, -5), c + Vector2(-9, -5)]), Color(col, pulse))
	# Tachometr (270°, otevřený dole): rysky, oblouk podle rychlosti a ručka.
	var g := p.position + Vector2(224, 62)
	var a0 := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)
	var k_spd := clampf(_speed_shown / MAX_GAUGE_KMH, 0.0, 1.0)
	draw_arc(g, 42.0, a0, a0 + sweep, 48, Color(1, 1, 1, 0.12), 4.0, true)
	draw_arc(g, 42.0, a0, a0 + sweep * k_spd, 48, Color(UiKit.NEON_CYAN, 0.95), 4.0, true)
	for i in 10:
		var d := Vector2.from_angle(a0 + sweep * float(i) / 9.0)
		draw_line(g + d * 46.0, g + d * 53.0, Color(0.75, 0.85, 1.0, 0.6), 2.0, true)
	var nd := Vector2.from_angle(a0 + sweep * k_spd)
	draw_line(g - nd * 6.0, g + nd * 36.0, Color(1.0, 0.45, 0.2), 3.0, true)
	draw_circle(g, 5.0, Color(0.9, 0.95, 1.0))
	# Nitro: zkosený pruh s přechodem fialová → tyrkysová.
	var nx := p.position.x + 80.0
	var ny := p.position.y + 108.0
	var nw := p.size.x - 80.0 - 22.0
	var nh := 14.0
	var k := clampf(nitro, 0.0, 1.0)
	var ncol := PURPLE.lerp(Color(0.4, 1.0, 1.0), k)
	_text(Vector2(p.position.x + 20.0, ny + 12.0), "NITRO", 15, ncol)
	var sl := 6.0  # sklon konců
	draw_colored_polygon(PackedVector2Array([Vector2(nx, ny + nh), Vector2(nx + sl, ny),
		Vector2(nx + nw + sl, ny), Vector2(nx + nw, ny + nh)]), Color(0.02, 0.03, 0.07, 0.8))
	if k > 0.01:
		var fw := nw * k
		draw_polygon(PackedVector2Array([Vector2(nx + 1.0, ny + nh - 1.0), Vector2(nx + sl + 1.0, ny + 1.0),
			Vector2(nx + fw + sl - 1.0, ny + 1.0), Vector2(nx + fw - 1.0, ny + nh - 1.0)]),
			PackedColorArray([PURPLE, PURPLE, ncol, ncol]))
	draw_polyline(PackedVector2Array([Vector2(nx, ny + nh), Vector2(nx + sl, ny), Vector2(nx + nw + sl, ny),
		Vector2(nx + nw, ny + nh), Vector2(nx, ny + nh)]), Color(UiKit.NEON_MAGENTA, 0.85), 1.5, true)


## Barevný lem obrazovky: zelený = zrychluje, červený = brzdí, oranžový blikající = mimo trať
## (bez nápisu), fialový = nitro.
func _draw_state_fx(vp: Vector2) -> void:
	if finished or countdown > 0.0:
		return
	if car.is_off_track:
		var a := 0.38 + 0.14 * sin(_t * 14.0)
		_edge_glow(vp, Color(1.0, 0.3, 0.1, a), 150.0)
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
	var box := Rect2(c - Vector2(220, 300), Vector2(440, 450))
	draw_style_box(_sb_result, box)
	_text(c + Vector2(-200, -262), "CÍL!  %s" % _fmt(finish_time), 38, FONT_COLOR,
		HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	if reward.get("world_record", false):
		_text(c + Vector2(-200, -232), "SVĚTOVÝ REKORD!", 20, Progress.MEDAL_COLORS[3], HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	elif new_record:
		_text(c + Vector2(-200, -232), "NOVÝ OSOBNÍ REKORD!", 20, ORANGE, HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	elif _my_rank() >= 0:
		_text(c + Vector2(-200, -232), "%d. místo v tabulce" % (_my_rank() + 1), 20, GHOST_COLOR,
			HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	elif best_time != INF:
		_text(c + Vector2(-200, -232), "Nejlepší čas  %s" % _fmt(best_time), 20, GHOST_COLOR,
			HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	_draw_reward(c)
	if duel:
		_draw_duel_result(c)
	else:
		_draw_table(Rect2(c - Vector2(190, 92), Vector2(380, 215 if cup_error != "" else 240)), _my_rank())
		if cup and cup_error != "":
			_text(Vector2(c.x - 220.0, c.y + 152.0), cup_error, 18, ORANGE, HORIZONTAL_ALIGNMENT_CENTER, 440.0)


## Stav zápasu po jízdě: soupeř, skóre, výsledek právě dojeté jízdy a co dál.
func _draw_duel_result(c: Vector2) -> void:
	var i := duel_info
	var y := c.y - 60.0
	if i.is_empty() or i.get("wait", false):
		_text(Vector2(c.x - 200.0, y + 40.0), "Odesílám čas…", 24, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER, 400.0)
		return
	_text(Vector2(c.x - 200.0, y), "ZÁPAS  vs  %s" % str(i.get("opp_name", "?")).to_upper(), 22, ACCENT,
		HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	var done := bool(i.get("done", false))
	if done:
		_draw_duel_compare(c, y, i)
		return
	var ridden := int(i.get("ridden", 0))
	_glow_text(Vector2(c.x - 200.0, y + 64.0),
		"%d : %d" % [int(i.get("my", 0)), int(i.get("theirs", 0))] if done else "%d / 5" % ridden, 60, FONT_COLOR,
		ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 400.0, UiKit.number_font())
	_text(Vector2(c.x - 200.0, y + 96.0), "vyhrané jízdy" if done else "odjeté jízdy", 17, UiKit.DIM,
		HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	var msg := "Výsledek se ukáže, až oba odjedete všech 5 jízd."
	var col := UiKit.DIM
	if done:
		var res := str(i.get("result", ""))
		msg = "ZÁPAS VYHRÁN!" if res == "W" else "ZÁPAS PROHRÁN" if res == "L" else "ZÁPAS REMÍZA"
		col = Color(0.4, 1.0, 0.55) if res == "W" else Color(1.0, 0.4, 0.35) if res == "L" else ORANGE
	_text(Vector2(c.x - 200.0, y + 136.0), msg, 20, col, HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	if not bool(i.get("can_next", false)) and not bool(i.get("done", false)):
		_text(Vector2(c.x - 200.0, y + 164.0), "Tvůj blok jízd v tomto zápase je odjetý.", 17, UiKit.DIM,
			HORIZONTAL_ALIGNMENT_CENTER, 400.0)


## Dohraný zápas: skóre, výsledek a porovnání časů všech jízd (tvůj / soupeřův, rychlejší zeleně).
func _draw_duel_compare(c: Vector2, y: float, i: Dictionary) -> void:
	var res := str(i.get("result", ""))
	var col := Color(0.4, 1.0, 0.55) if res == "W" else Color(1.0, 0.4, 0.35) if res == "L" else ORANGE
	var msg := "VYHRÁNO" if res == "W" else "PROHRÁNO" if res == "L" else "REMÍZA"
	_glow_text(Vector2(c.x - 200.0, y + 18.0), "%d : %d   %s" % [int(i.get("my", 0)), int(i.get("theirs", 0)), msg], 34,
		col, ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 400.0, UiKit.number_font())
	var ly := y + 70.0
	_text(Vector2(c.x - 190.0, ly), "JÍZDA", 14, UiKit.DIM)
	_text(Vector2(c.x - 100.0, ly), "TY", 14, UiKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT, 100.0)
	_text(Vector2(c.x + 20.0, ly), "SOUPEŘ", 14, UiKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT, 100.0)
	var races: Array = i.get("races", [])
	for k in races.size():
		var r: Dictionary = races[k]
		var ry := ly + 20.0 + k * 20.0
		var mine: Variant = r.get("me")
		var opp: Variant = r.get("opp")
		var won := str(r.get("r", "")) == "W"
		var lost := str(r.get("r", "")) == "L"
		_text(Vector2(c.x - 190.0, ry), "%d." % (k + 1), 16, UiKit.TEXT)
		_text(Vector2(c.x - 100.0, ry), _fmt(float(mine)) if mine != null else "–", 16,
			Color(0.4, 1.0, 0.55) if won else UiKit.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 100.0)
		_text(Vector2(c.x + 20.0, ry), _fmt(float(opp)) if opp != null else "–", 16,
			Color(0.4, 1.0, 0.55) if lost else UiKit.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 100.0)
		_text(Vector2(c.x + 140.0, ry), "VÝHRA" if won else "PROHRA" if lost else "–", 14,
			Color(0.4, 1.0, 0.55) if won else Color(1.0, 0.4, 0.35) if lost else UiKit.DIM)


## Odměna v cíli: medaile (nebo kolik chybí k další), XP, pruh úrovně, co se odemklo.
func _draw_reward(c: Vector2) -> void:
	if reward.is_empty():
		return
	var medal := int(reward.get("medal", 0))
	var left := c.x - 190.0
	if medal > 0:
		var mc: Color = Progress.MEDAL_COLORS[medal]
		_icon_medal(Vector2(left + 20.0, c.y - 196.0), 15.0, mc)
		_text(Vector2(left + 48.0, c.y - 190.0), String(Progress.MEDAL_NAMES[medal]).to_upper()
			+ ("!" if reward.get("medal_up", false) else ""), 26, mc)
	elif reward.get("challenge", false):
		_icon_medal(Vector2(left + 20.0, c.y - 196.0), 15.0, ORANGE)
		_text(Vector2(left + 48.0, c.y - 190.0), "VÝZVA  " + mod_name.to_upper(), 22, ORANGE)
	elif reward.has("next_medal"):
		var nm := int(reward["next_medal"])
		_icon_medal(Vector2(left + 20.0, c.y - 196.0), 12.0, Progress.MEDAL_COLORS[nm])
		_text(Vector2(left + 44.0, c.y - 190.0), "do medaile %s chybí %.2f s" % [
			String(Progress.MEDAL_NAMES[nm]).to_lower(), float(reward["next_gap"])], 18, FONT_COLOR)
	_glow_text(Vector2(left, c.y - 188.0), "+%d XP" % int(reward.get("xp", 0)), 30, Color(0.9, 0.98, 1.0), UiKit.NEON_CYAN,
		HORIZONTAL_ALIGNMENT_RIGHT, 380.0, UiKit.number_font())
	# Pruh úrovně.
	_text(Vector2(left, c.y - 158.0), "ÚROVEŇ %d" % int(reward.get("level", Progress.level())), 17, UiKit.NEON_CYAN)
	var bx := left + 100.0
	var bw := 210.0
	draw_rect(Rect2(bx, c.y - 172.0, bw, 12.0), Color(0.02, 0.03, 0.07, 0.9))
	draw_rect(Rect2(bx, c.y - 172.0, bw * Progress.level_fraction(), 12.0), UiKit.NEON_CYAN)
	draw_rect(Rect2(bx, c.y - 172.0, bw, 12.0), Color(UiKit.NEON_MAGENTA, 0.8), false, 1.5)
	_text(Vector2(bx + bw + 8.0, c.y - 158.0), Progress.level_text().get_slice(" ", 0), 14, UiKit.DIM)
	# Rozpis XP a odemčené.
	var bits: PackedStringArray = []
	for p: Array in reward.get("parts", []):
		bits.append("%s +%d" % [str(p[0]), int(p[1])])
	_text(Vector2(left, c.y - 134.0), "  ·  ".join(bits), 14, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER, 380.0)
	if reward.get("level_up", false):
		var un: Array = reward.get("unlocks", [])
		var s := "NOVÁ ÚROVEŇ %d!" % int(reward["level"])
		if not un.is_empty():
			s += "  Odemčeno: " + ", ".join(PackedStringArray(un))
		_text(Vector2(left, c.y - 112.0), s, 16, ORANGE, HORIZONTAL_ALIGNMENT_CENTER, 380.0)
	var nb: Array = reward.get("badges", [])
	if not nb.is_empty():
		_text(Vector2(left, c.y - 96.0), "ODZNAK: " + ", ".join(PackedStringArray(nb)), 15, Progress.MEDAL_COLORS[3],
			HORIZONTAL_ALIGNMENT_CENTER, 380.0)


## Pořadí vlastní jízdy v zobrazené (online i lokální) tabulce; -1 = mimo TOP 10.
func _my_rank() -> int:
	if records != null and finished:
		var i := records.index_of(finish_time)
		if i >= 0 or records.from_server:
			return i
	return last_rank


const TABLE_STEP := 24.0


## Obdélník tabulky se středem `c`: výška podle počtu časů sezóny, nejvýš do výšky obrazovky.
func _table_rect(c: Vector2, vp: Vector2) -> Rect2:
	var n := records.entries.size() if records != null else 0
	var h := clampf(70.0 + n * TABLE_STEP, 200.0, maxf(vp.y - 70.0, 200.0))
	return Rect2(Vector2(c.x - 190.0, c.y - h * 0.5), Vector2(380, h))


## Všechny nejlepší časy sezóny (co se vejde); řádek `highlight` (0-based) je zvýrazněný a vždy vidět.
func _draw_table(r: Rect2, highlight: int) -> void:
	if _show_table and not finished:
		draw_rect(r.grow(14), Color(0.03, 0.03, 0.08, 0.92))
		draw_rect(r.grow(14), ACCENT, false, 2.0)
	_text(r.position + Vector2(0, 18), records.season_label() if records != null else "NEJLEPŠÍ ČASY", 18, ACCENT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var n := records.entries.size() if records != null else 0
	if n == 0:
		_text(r.position + Vector2(0, 80), "Zatím žádná dokončená jízda", 16, Color(0.7, 0.75, 0.9),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		return
	var fit := maxi(int((r.size.y - 60.0) / TABLE_STEP), 1)
	for row in mini(n, fit):
		var i := row
		if row == fit - 1 and highlight >= fit:
			i = highlight
		var y := r.position.y + 52.0 + row * TABLE_STEP
		var col := ORANGE if i == highlight else (PURPLE if i == 0 else FONT_COLOR)
		if i == highlight:
			draw_rect(Rect2(r.position.x, y - 20, r.size.x, 25), Color(ORANGE, 0.18))
		_text(Vector2(r.position.x + 8, y), "%d." % (i + 1), 18, col)
		_text(Vector2(r.position.x + 50, y), _fmt(records.entries[i]["time"]), 18, col)
		_text(Vector2(r.position.x + 128, y), str(records.entries[i].get("name", "")).left(11), 16, col)
		_text(Vector2(r.position.x + 150, y), records.entries[i]["date"], 14,
			Color(col, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 158.0)
