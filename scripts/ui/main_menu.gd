extends Control
## Hlavní menu: HRÁT, Garáž (barvy formule + jméno), Hall of Fame, Nastavení.
## Vpravo se otáčí 3D náhled formule v aktuálním lakování. Hraje menu hudba.

const MenuLogo := preload("res://scripts/ui/menu_logo.gd")
const RACE_SCENE := "res://scenes/sandbox/physics_sandbox.tscn"
## Pevná šířka buňky s názvem tratě mezi šipkami.
const TRACK_CELL_W := 256.0

var _preview: CarPreview
var _season: SeasonView
var _pages: Dictionary = {}
var _current := "main"
var _t := 0.0
var _track_label: Label
var _track_desc: Label
var _challenge_btn: Button
var _beaten_btn: Button
var _friends_btn: Button
var _tourn_btn: Button
var _toast: Label
var _inbox: PanelContainer
var _inbox_box: VBoxContainer
var _main_pw := 560.0
var _level_bar: LevelBar
var _ver_label: Label


## Pruh úrovně hráče (XP) v dolní části hlavního panelu.
class LevelBar extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(0, 30)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		Progress.changed.connect(queue_redraw)

	func _draw() -> void:
		var f := UiKit.number_font()
		var lw := 112.0
		draw_string(f, Vector2(0, 22), "ÚROVEŇ %d" % Progress.level(), HORIZONTAL_ALIGNMENT_LEFT, lw, 22, UiKit.NEON_CYAN)
		var xt := Progress.level_text()
		var rw := 150.0
		var bx := lw + 6.0
		var bw := maxf(size.x - bx - rw - 6.0, 40.0)
		draw_rect(Rect2(bx, 8, bw, 12), Color(0.02, 0.03, 0.07, 0.9))
		draw_rect(Rect2(bx, 8, bw * Progress.level_fraction(), 12), UiKit.NEON_CYAN)
		draw_rect(Rect2(bx, 8, bw, 12), Color(UiKit.NEON_MAGENTA, 0.8), false, 1.5)
		draw_string(f, Vector2(bx + bw + 8.0, 22), xt, HORIZONTAL_ALIGNMENT_LEFT, rw, 18, UiKit.DIM)


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Přes noc rozjetá hra: trať z minulé sezóny se vymění za tutéž trať té nové.
	GameSettings.selected_track = TrackLayouts.sanitize(GameSettings.selected_track)
	AudioManager.attach_car(null)
	AudioManager.play_music("menu")
	get_tree().root.go_back_requested.connect(_on_back)

	_preview = CarPreview.new()
	_preview.set_anchors_preset(Control.PRESET_FULL_RECT)
	_preview.offset_left = 520
	add_child(_preview)

	_season = SeasonView.new()
	_season.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_season.offset_left = -404
	_season.offset_right = -24
	_season.offset_top = 24
	_season.offset_bottom = 274
	add_child(_season)

	_beaten_btn = Button.new()
	UiKit.hud_button(_beaten_btn, 16)
	_beaten_btn.add_theme_color_override("font_color", UiKit.ORANGE)
	_beaten_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_beaten_btn.offset_left = -404
	_beaten_btn.offset_right = -24
	_beaten_btn.offset_top = 284
	_beaten_btn.offset_bottom = 364
	_beaten_btn.pressed.connect(_on_beaten_pressed)
	_beaten_btn.visible = false
	add_child(_beaten_btn)
	Progress.beaten_updated.connect(_update_beaten)
	# Žádosti o přátelství a pozvánky do turnaje přímo v menu (vpravo pod kartami).
	_inbox = PanelContainer.new()
	_inbox.add_theme_stylebox_override("panel", UiKit.hud_box(UiKit.NEON_MAGENTA, Color(0.08, 0.1, 0.16, 0.94), 12,
		UiKit.CUT_TL | UiKit.CUT_BR, 0.3))
	_inbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_inbox.offset_left = -404
	_inbox.offset_right = -24
	_inbox.visible = false
	_inbox_box = VBoxContainer.new()
	_inbox_box.add_theme_constant_override("separation", 8)
	_inbox.add_child(_inbox_box)
	add_child(_inbox)
	Friends.updated.connect(_update_inbox)
	Progress.changed.connect(_update_track_label)
	Challenge.updated.connect(_update_challenge)
	_pages["main"] = _build_main()
	var settings := SettingsPanel.new()
	settings.back_pressed.connect(_show.bind("main"))
	_pages["settings"] = settings
	var garage := GaragePanel.new()
	garage.back_pressed.connect(_show.bind("main"))
	garage.colors_changed.connect(_preview.set_colors)
	_pages["garage"] = garage
	var hof := HallOfFamePanel.new()
	hof.back_pressed.connect(_show.bind("main"))
	_pages["hof"] = hof
	var tp := TournamentPanel.new()
	tp.back_pressed.connect(func() -> void:
		GameSettings.tournament_id = ""
		_show("main"))
	_pages["tournament"] = tp
	var profile := ProfilePanel.new()
	profile.back_pressed.connect(_show.bind("main"))
	_pages["profile"] = profile
	var fp := FriendsPanel.new()
	fp.back_pressed.connect(_show.bind("main"))
	_pages["friends"] = fp
	var intro := OnboardingPanel.new()
	intro.colors_changed.connect(_preview.set_colors)
	intro.finished.connect(func() -> void:
		_update_version()
		_show("main"))
	_pages["intro"] = intro
	for k: String in _pages:
		var p: Control = _pages[k]
		p.position = Vector2(48, 0)
		add_child(p)
	_update_beaten()
	_update_inbox()
	Progress.check_beaten()
	_show("main" if GameSettings.onboarded else "intro")
	# Návrat ze závodu v turnaji: rovnou otevři jeho tabulku.
	if GameSettings.tournament_id != "":
		(_pages["tournament"] as TournamentPanel).open(GameSettings.tournament_id)
		_show("tournament")


func _build_main() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(400, 0)
	box.add_child(MenuLogo.new())
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	box.add_child(gap)
	var pick := HBoxContainer.new()
	pick.add_theme_constant_override("separation", 8)
	var prev := UiKit.menu_button("‹", 30, Vector2(64, 58))
	prev.pressed.connect(_change_track.bind(-1))
	pick.add_child(prev)
	# Pevná šířka (šipky se nehýbou podle délky názvu), dlouhý text se ořízne.
	var tbox := VBoxContainer.new()
	tbox.custom_minimum_size = Vector2(TRACK_CELL_W, 0)
	tbox.size_flags_horizontal = Control.SIZE_FILL
	tbox.add_theme_constant_override("separation", 0)
	_track_label = UiKit.label("", 30, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_track_label.clip_text = true
	_track_label.custom_minimum_size = Vector2(TRACK_CELL_W, 0)
	tbox.add_child(_track_label)
	_track_desc = UiKit.label("", 18, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_track_desc.clip_text = true
	_track_desc.custom_minimum_size = Vector2(TRACK_CELL_W, 0)
	tbox.add_child(_track_desc)
	pick.add_child(tbox)
	var next := UiKit.menu_button("›", 30, Vector2(64, 58))
	next.pressed.connect(_change_track.bind(1))
	pick.add_child(next)
	box.add_child(pick)
	_update_track_label()
	var play := UiKit.menu_button("▶   HRÁT", 34, Vector2(0, 72), true)
	play.pressed.connect(_play)
	box.add_child(play)
	_challenge_btn = UiKit.menu_button("", 20, Vector2(0, 66))
	_challenge_btn.add_theme_color_override("font_color", UiKit.ORANGE)
	_challenge_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.8, 0.5))
	_challenge_btn.pressed.connect(func() -> void: Challenge.start(get_tree()))
	box.add_child(_challenge_btn)
	_update_challenge()
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 8)
	var tourn := UiKit.menu_button("TURNAJ", 20, Vector2(0, 54))
	tourn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tourn_btn = tourn
	tourn.pressed.connect(func() -> void:
		(_pages["tournament"] as TournamentPanel).open(Tournament.last_id if GameSettings.tournament_id != "" else "")
		_show("tournament"))
	trow.add_child(tourn)
	var prof := UiKit.menu_button("PROFIL", 20, Vector2(0, 54))
	prof.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prof.pressed.connect(func() -> void:
		(_pages["profile"] as ProfilePanel).open()
		_show("profile"))
	trow.add_child(prof)
	box.add_child(trow)
	_friends_btn = UiKit.menu_button("PŘÁTELÉ", 20, Vector2(0, 54))
	_friends_btn.pressed.connect(func() -> void:
		(_pages["friends"] as FriendsPanel).open()
		_show("friends"))
	box.add_child(_friends_btn)
	Friends.updated.connect(_update_friends_btn)
	Friends.notice.connect(_show_toast)
	_update_friends_btn()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var garage := UiKit.menu_button("Garáž", 20, Vector2(0, 54))
	garage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	garage.pressed.connect(_show.bind("garage"))
	row.add_child(garage)
	var hof := UiKit.menu_button("Síň slávy", 20, Vector2(0, 54))
	hof.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hof.pressed.connect(func() -> void:
		(_pages["hof"] as HallOfFamePanel).select_current()
		(_pages["hof"] as HallOfFamePanel).refresh()
		_show("hof"))
	row.add_child(hof)
	var settings := UiKit.menu_button("Nastavení", 20, Vector2(0, 54))
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings.pressed.connect(_show.bind("settings"))
	row.add_child(settings)
	box.add_child(row)
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		var quit := UiKit.menu_button("Konec", 22, Vector2(0, 48))
		quit.pressed.connect(func() -> void: get_tree().quit())
		box.add_child(quit)
	_level_bar = LevelBar.new()
	box.add_child(_level_bar)
	_ver_label = UiKit.label("", 18, UiKit.DIM)
	box.add_child(_ver_label)
	Progress.changed.connect(_update_version)
	_update_version()
	return box


func _update_version() -> void:
	var s := "v%s  ·  pilot: %s" % [ProjectSettings.get_setting("application/config/version", ""), GameSettings.pilot_name]
	var bt := Progress.badge_tier()
	if bt > 0:
		s += "  ·  sezóna: %s" % Progress.TIER_NAMES[bt]
	_ver_label.text = s


## Karta denní výzvy: trať dne, modifikátor, splněno / zbývající čas.
func _update_challenge() -> void:
	if _challenge_btn == null:
		return
	var mi := Challenge.mod_info(Challenge.mod)
	var tn := String(TrackLayouts.info(Challenge.track)["name"])
	var line2 := "%s  ·  zbývá %s" % [tn, Challenge.left_text()]
	if Challenge.done_today():
		line2 = "%s  ·  tvůj čas %s" % [tn, "%d:%05.2f" % [int(Challenge.best_today / 60.0), fmod(Challenge.best_today, 60.0)]]
	_challenge_btn.text = "DENNÍ VÝZVA  ·  %s\n%s" % [String(mi["name"]).to_upper(), line2]
	_challenge_btn.tooltip_text = String(mi["desc"])


## Upozornění „někdo tě předjel“ (jen na hlavní straně).
func _update_beaten() -> void:
	if Progress.beaten.is_empty():
		_beaten_btn.visible = false
		return
	var b: Dictionary = Progress.beaten[0]
	var tn := String(TrackLayouts.info(str(b.get("track", "")))["name"])
	var t := float(b.get("time", 0.0))
	var gap := float(b.get("my_time", 0.0)) - t
	_beaten_btn.text = "%s tě předjel!\n%s  %d:%05.2f  (o %.2f s)" % [str(b.get("name", "Pilot")), tn,
		int(t / 60.0), fmod(t, 60.0), gap]
	_beaten_btn.visible = _current == "main"
	_update_inbox()


## Karta s čekajícími žádostmi o přátelství a pozvánkami do turnaje (max. 3 řádky, zbytek v panelech).
func _update_inbox() -> void:
	if _inbox == null:
		return
	for c in _inbox_box.get_children():
		c.queue_free()
	var items: Array = []
	for f: Dictionary in Friends.incoming:
		items.append({"kind": "friend", "d": f})
	for inv: Dictionary in Friends.invites:
		items.append({"kind": "invite", "d": inv})
	_inbox.visible = _current == "main" and not items.is_empty()
	if items.is_empty():
		return
	_inbox.offset_top = 374.0 if _beaten_btn != null and _beaten_btn.visible else 284.0
	_inbox_box.add_child(UiKit.label("ČEKÁ NA TEBE", 16, UiKit.NEON_MAGENTA))
	for i in mini(items.size(), 3):
		var it: Dictionary = items[i]
		var d: Dictionary = it["d"]
		var txt := UiKit.label(("%s  ·  žádost o přátelství" % str(d["name"])) if it["kind"] == "friend"
			else ("%s  ·  pozvánka od %s" % [str(d["tname"]), str(d["from_name"])]), 18, UiKit.TEXT)
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inbox_box.add_child(txt)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var yes := UiKit.menu_button("PŘIJMOUT" if it["kind"] == "friend" else "PŘIPOJIT SE", 15, Vector2(0, 38), true)
		yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var no := UiKit.menu_button("ODMÍTNOUT", 15, Vector2(0, 38))
		no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if it["kind"] == "friend":
			yes.pressed.connect(func() -> void: Friends.respond(str(d["pid"]), true))
			no.pressed.connect(func() -> void: Friends.respond(str(d["pid"]), false))
		else:
			yes.pressed.connect(func() -> void:
				Friends.respond_invite(str(d["tid"]), true, func(tid: String) -> void:
					if tid != "":
						(_pages["tournament"] as TournamentPanel).open(tid)
						_show("tournament")))
			no.pressed.connect(func() -> void: Friends.respond_invite(str(d["tid"]), false, func(_t: String) -> void: pass))
		row.add_child(yes)
		row.add_child(no)
		_inbox_box.add_child(row)
	if items.size() > 3:
		_inbox_box.add_child(UiKit.label("+ %d dalších (PŘÁTELÉ / TURNAJ)" % (items.size() - 3), 15, UiKit.DIM))


func _on_beaten_pressed() -> void:
	var b: Dictionary = Progress.beaten[0] if not Progress.beaten.is_empty() else {}
	if b.has("track") and TrackLayouts.has_layout(str(b["track"])):
		GameSettings.selected_track = TrackLayouts.sanitize(str(b["track"]))
		GameSettings.save()
		_update_track_label()
	Progress.dismiss_beaten()


## Počet čekajících žádostí na tlačítku Přátelé a pozvánek na tlačítku Turnaj.
func _update_friends_btn() -> void:
	if _friends_btn == null:
		return
	var n := Friends.pending_count()
	_friends_btn.text = "PŘÁTELÉ  (%d)" % n if n > 0 else "PŘÁTELÉ"
	if _tourn_btn != null:
		var t := Friends.invites.size()
		_tourn_btn.text = "TURNAJ  (%d)" % t if t > 0 else "TURNAJ"


## Krátké hlášení nahoře v menu (push se při otevřené hře nezobrazí, proto ho ukazuje hra sama).
func _show_toast(text: String) -> void:
	if _toast == null:
		_toast = UiKit.label("", 24, UiKit.ORANGE, HORIZONTAL_ALIGNMENT_CENTER)
		_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_toast.position.y = 14.0
		_toast.z_index = 50
		add_child(_toast)
	_toast.text = text
	_toast.modulate.a = 1.0
	_toast.position.x = (size.x - _toast.size.x) * 0.5
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.6)


func _show(page: String) -> void:
	_current = page
	queue_redraw()
	_season.visible = page == "main"
	_update_inbox()
	if _beaten_btn != null:
		_beaten_btn.visible = page == "main" and not Progress.beaten.is_empty()
	if page == "main":
		_season.refresh()
	for k: String in _pages:
		(_pages[k] as Control).visible = k == page
	# Zarovnání do výšky okna (panely se roztáhnou na obsah, střed svisle).
	_layout.call_deferred()


const FULL_PAGES := ["settings", "garage", "hof", "tournament", "profile", "friends"]


func _layout() -> void:
	var p: Control = _pages[_current]
	# 3D náhled formule: v garáži vpravo od panelu, jinak na výchozím místě.
	_preview.offset_left = (48.0 + clampf(size.x * 0.6, 760.0, 1000.0) - 40.0) if _current == "garage" else 520.0
	var w := maxf(p.get_combined_minimum_size().x, 400.0 if _current == "main" else 600.0)
	p.size = Vector2(w, 0)
	if _current in FULL_PAGES:
		# Stránky přes celou obrazovku (výška vždy ≥ 720 px základního okna), obsah je v sloupcích bez posouvání.
		# Garáž nechává vpravo místo pro 3D náhled formule.
		var fw := size.x - 96.0
		if _current == "garage":
			fw = clampf(size.x * 0.6, 760.0, 1000.0)
		p.size = Vector2(maxf(fw, 600.0), maxf(size.y - 32.0, 200.0))
		p.scale = Vector2.ONE
		p.position = Vector2(48, 16.0)
		return
	# Příliš vysoká stránka (menu na malém displeji) se zmenší, aby se vešla celá.
	var avail := maxf(size.y - 24.0, 200.0)
	var s := minf(1.0, avail / maxf(p.size.y, 1.0))
	p.pivot_offset = Vector2.ZERO
	p.scale = Vector2(s, s)
	p.position = Vector2(48, maxf((size.y - p.size.y * s) * 0.5, 12.0))
	# Tmavý panel hlavního menu obepíná obsah se stejným okrajem vlevo i vpravo.
	var pw := 48.0 * 2.0 + p.size.x * s if _current == "main" else 0.0
	if absf(pw - _main_pw) > 0.5:
		_main_pw = pw
		queue_redraw()


func _process(dt: float) -> void:
	_t += dt
	_layout()


func _sky_col(f: float) -> Color:
	# f 0 = zenit, 1 = obzor: indigo -> fialová -> růžová -> oranžová.
	var c0 := Color(0.03, 0.04, 0.13)
	var c1 := Color(0.27, 0.1, 0.4)
	var c2 := Color(0.85, 0.28, 0.42)
	var c3 := Color(1.0, 0.62, 0.3)
	if f < 0.45:
		return c0.lerp(c1, f / 0.45)
	if f < 0.8:
		return c1.lerp(c2, (f - 0.45) / 0.35)
	return c2.lerp(c3, (f - 0.8) / 0.2)


func _draw() -> void:
	# Pozadí: večerní poušť v neonovém stylu (hvězdy, pruhované slunce, siluety hor, mřížka
	# k obzoru); kreslí se jen při změně velikosti/stránky, ne každý snímek.
	var hz := size.y * 0.6
	var steps := 48
	for i in steps:
		draw_rect(Rect2(0, hz * i / steps, size.x, hz / steps + 1.0), _sky_col(float(i) / (steps - 1)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 130:
		var sp := Vector2(rng.randf() * size.x, rng.randf() * hz * 0.62)
		var a := rng.randf_range(0.25, 0.9) * (1.0 - sp.y / (hz * 0.7))
		draw_circle(sp, rng.randf_range(0.6, 1.6), Color(0.85, 0.9, 1.0, a))
	# Slunce se zářivým okolím a vodorovnými pruhy u spodku.
	var sc := Vector2(size.x * 0.66, hz - size.y * 0.1)
	var sr := size.y * 0.2
	for k in 9:
		draw_circle(sc, sr * (2.1 - k * 0.12), Color(1.0, 0.45, 0.5, 0.025 + k * 0.012))
	var sun_n := 64
	for i in sun_n:
		var f0 := float(i) / sun_n
		var f1 := float(i + 1) / sun_n
		var y0 := sc.y - sr + 2.0 * sr * f0
		var y1 := sc.y - sr + 2.0 * sr * f1
		if y0 > hz:
			break
		var h0 := sqrt(maxf(sr * sr - (y0 - sc.y) * (y0 - sc.y), 0.0))
		var h1 := sqrt(maxf(sr * sr - (y1 - sc.y) * (y1 - sc.y), 0.0))
		draw_colored_polygon(PackedVector2Array([Vector2(sc.x - h0, y0), Vector2(sc.x + h0, y0),
			Vector2(sc.x + h1, y1), Vector2(sc.x - h1, y1)]),
			Color(1.0, 0.92, 0.45).lerp(Color(1.0, 0.25, 0.55), smoothstep(0.1, 0.95, f0)))
	var bar_y := sc.y + sr * 0.05
	var bi := 0
	while bar_y < hz and bi < 7:
		var bh := 2.0 + bi * 1.6
		draw_rect(Rect2(sc.x - sr - 4.0, bar_y, sr * 2.0 + 8.0, bh), _sky_col(bar_y / hz))
		bar_y += sr * 0.14 + bh
		bi += 1
	# Tři vrstvy hor: vzdálené do mlhy, nejbližší téměř černé.
	var layers := [
		[Color(0.52, 0.17, 0.38), 0.0, 0.05, 0.13, 0.0],
		[Color(0.33, 0.11, 0.3), 0.015, 0.08, 0.2, 0.0],
		[Color(0.16, 0.07, 0.19), 0.04, 0.14, 0.32, 0.62],
	]
	for L: Array in layers:
		var x := -80.0
		var base := hz + size.y * float(L[1])
		while x < size.x + 80.0:
			var w := rng.randf_range(160.0, 360.0)
			var h := size.y * rng.randf_range(float(L[2]), float(L[3]))
			if x / size.x >= float(L[4]):
				draw_colored_polygon(PackedVector2Array([
					Vector2(x, base), Vector2(x + w * 0.1, base - h * 0.62), Vector2(x + w * 0.16, base - h * 0.64),
					Vector2(x + w * 0.22, base - h), Vector2(x + w * 0.78, base - h),
					Vector2(x + w * 0.84, base - h * 0.7), Vector2(x + w * 0.94, base - h * 0.68),
					Vector2(x + w, base)]), L[0])
				# Tenká zářivá hrana na straně ke slunci.
				draw_line(Vector2(x + w * 0.22, base - h), Vector2(x + w * 0.78, base - h), Color(1.0, 0.5, 0.5, 0.35), 1.5)
			x += w * rng.randf_range(0.6, 0.95)
	# Země: tmavá s neonovou mřížkou sbíhající se v obzoru.
	var gy := hz + size.y * 0.04
	for i in 16:
		var f := float(i) / 15.0
		draw_rect(Rect2(0, gy + (size.y - gy) * i / 16.0, size.x, (size.y - gy) / 16.0 + 1.0),
			Color(0.16, 0.06, 0.2).lerp(Color(0.025, 0.02, 0.06), pow(f, 0.6)))
	draw_line(Vector2(0, gy), Vector2(size.x, gy), Color(1.0, 0.45, 0.7, 0.8), 2.0)
	var vp := Vector2(size.x * 0.66, gy)
	var grid := Color(0.9, 0.25, 0.85, 0.34)
	for i in range(-22, 23):
		draw_line(vp, Vector2(vp.x + i * size.x * 0.16, size.y), grid, 1.2)
	var yy := gy
	var gap := 6.0
	while yy < size.y:
		yy += gap
		gap *= 1.28
		draw_line(Vector2(0, yy), Vector2(size.x, yy), Color(0.3, 0.8, 1.0, 0.28), 1.2)
	# Vinětace.
	for i in 14:
		var a := 0.5 * pow(1.0 - float(i) / 14.0, 2.0)
		draw_rect(Rect2(0, size.y - 70.0 + i * 5.0, size.x, 5.0), Color(0, 0, 0, a * 0.7))
		draw_rect(Rect2(size.x - 120.0 + i * 8.0, 0, 8.0, size.y), Color(0, 0, 0, a * 0.5))
	if _current == "main":
		# Zkosený tmavý panel vlevo (seříznutý roh nahoře, fialový roh dole).
		var pw := _main_pw
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(pw - 50.0, 0), Vector2(pw, 50.0),
			Vector2(pw, size.y - 56.0), Vector2(pw - 42.0, size.y), Vector2(0, size.y)])
		draw_colored_polygon(pts, Color(0.1, 0.11, 0.16, 0.93))
		draw_polyline(PackedVector2Array([pts[1], pts[2], pts[3]]), Color(0.45, 0.5, 0.62, 0.7), 2.0)
		draw_line(pts[3], pts[4], UiKit.NEON_MAGENTA, 3.0)
	else:
		draw_rect(Rect2(0, 0, 520, size.y), Color(0, 0, 0, 0.3))


func _change_track(dir: int) -> void:
	var cat := TrackLayouts.catalog()
	var i := cat.find_custom(func(t: Dictionary) -> bool: return t["id"] == GameSettings.selected_track)
	GameSettings.selected_track = cat[posmod(i + dir, cat.size())]["id"]
	GameSettings.save()
	_update_track_label()


func _update_track_label() -> void:
	var info := TrackLayouts.info(GameSettings.selected_track)
	_track_label.text = str(info["name"])
	# Pod názvem jen pořadí v sezóně (3 / 7) a získaná medaile (bez popisu a délky).
	_track_desc.text = "%d / %d" % [int(info.get("index", 0)) + 1, Season.TRACKS]
	var m := Progress.best_medal(str(info["id"]))
	if m > 0:
		_track_desc.text += "  ·  %s" % Progress.MEDAL_NAMES[m]


func _play() -> void:
	GameSettings.challenge_mod = ""
	GameSettings.tournament_id = ""
	get_tree().change_scene_to_file(RACE_SCENE)


func _on_back() -> void:
	if _current != "main" and _current != "intro":
		_show("main")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause") and _current != "main" and _current != "intro":
		_show("main")
		get_viewport().set_input_as_handled()
