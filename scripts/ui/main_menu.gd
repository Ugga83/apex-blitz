extends Control
## Hlavní menu: HRÁT, Garáž (barvy formule + jméno), Hall of Fame, Nastavení.
## Vpravo se otáčí 3D náhled formule v aktuálním lakování. Hraje menu hudba.

const MenuLogo := preload("res://scripts/ui/menu_logo.gd")
const RACE_SCENE := "res://scenes/sandbox/physics_sandbox.tscn"

var _preview: CarPreview
var _podium: PodiumView
var _pages: Dictionary = {}
var _current := "main"
var _t := 0.0
var _track_label: Label
var _track_desc: Label


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	AudioManager.attach_car(null)
	AudioManager.play_music("menu")
	get_tree().root.go_back_requested.connect(_on_back)

	_preview = CarPreview.new()
	_preview.set_anchors_preset(Control.PRESET_FULL_RECT)
	_preview.offset_left = 520
	add_child(_preview)

	_podium = PodiumView.new()
	_podium.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_podium.offset_left = -404
	_podium.offset_right = -24
	_podium.offset_top = 24
	_podium.offset_bottom = 274
	add_child(_podium)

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
	for k: String in _pages:
		var p: Control = _pages[k]
		p.position = Vector2(48, 0)
		add_child(p)
	_show("main")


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
	var tbox := VBoxContainer.new()
	tbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tbox.add_theme_constant_override("separation", 0)
	_track_label = UiKit.label("", 32, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	tbox.add_child(_track_label)
	_track_desc = UiKit.label("", 18, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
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
	var garage := UiKit.menu_button("Garáž", 26, Vector2(0, 56))
	garage.pressed.connect(_show.bind("garage"))
	box.add_child(garage)
	var hof := UiKit.menu_button("Hall of Fame", 26, Vector2(0, 56))
	hof.pressed.connect(func() -> void:
		(_pages["hof"] as HallOfFamePanel).select_current()
		(_pages["hof"] as HallOfFamePanel).refresh()
		_show("hof"))
	box.add_child(hof)
	var settings := UiKit.menu_button("Nastavení", 26, Vector2(0, 56))
	settings.pressed.connect(_show.bind("settings"))
	box.add_child(settings)
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		var quit := UiKit.menu_button("Konec", 22, Vector2(0, 48))
		quit.pressed.connect(func() -> void: get_tree().quit())
		box.add_child(quit)
	var ver := UiKit.label("v%s  ·  pilot: %s" % [ProjectSettings.get_setting("application/config/version", ""),
		GameSettings.pilot_name], 18, UiKit.DIM)
	box.add_child(ver)
	return box


func _show(page: String) -> void:
	_current = page
	queue_redraw()
	_podium.visible = page == "main"
	if page == "main":
		_podium.refresh()
	for k: String in _pages:
		(_pages[k] as Control).visible = k == page
	# Zarovnání do výšky okna (panely se roztáhnou na obsah, střed svisle).
	_layout.call_deferred()


func _layout() -> void:
	var p: Control = _pages[_current]
	p.size = Vector2(maxf(p.get_combined_minimum_size().x, 440.0 if _current == "main" else 600.0), 0)
	p.position = Vector2(48, maxf((size.y - p.size.y) * 0.5, 16.0))


func _process(dt: float) -> void:
	_t += dt
	_layout()


func _draw() -> void:
	# Pozadí: poušť při západu slunce (nebe, slunce, tři vrstvy mesas, písek); kreslí se jen
	# při změně velikosti/stránky, ne každý snímek.
	var steps := 28
	var hz := size.y * 0.6
	var top := Color(0.24, 0.3, 0.52)
	var mid := Color(0.9, 0.5, 0.4)
	var low := Color(1.0, 0.7, 0.4)
	for i in steps:
		var f := float(i) / (steps - 1)
		var c := top.lerp(mid, smoothstep(0.0, 0.75, f)).lerp(low, smoothstep(0.7, 1.0, f))
		draw_rect(Rect2(0, hz * i / steps, size.x, hz / steps + 1.0), c)
	var sun := Vector2(size.x * 0.62, hz - size.y * 0.09)
	for k in 6:
		draw_circle(sun, size.y * (0.34 - k * 0.05), Color(1.0, 0.8, 0.5, 0.1 + k * 0.05))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var layers := [
		[Color(0.86, 0.55, 0.4), 0.0, 0.05, 0.13, 0.0],
		[Color(0.78, 0.4, 0.24), 0.02, 0.08, 0.2, 0.0],
		[Color(0.55, 0.24, 0.15), 0.05, 0.16, 0.34, 0.62],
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
			x += w * rng.randf_range(0.6, 0.95)
	var sand_top := hz + size.y * 0.04
	for i in 12:
		var f := float(i) / 11.0
		draw_rect(Rect2(0, sand_top + (size.y - sand_top) * i / 12.0, size.x,
			(size.y - sand_top) / 12.0 + 1.0), Color(0.82, 0.52, 0.3).lerp(Color(0.3, 0.17, 0.16), f))
	if _current == "main":
		# Zkosený tmavý panel vlevo (seříznutý roh nahoře, fialový roh dole).
		var pw := 560.0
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
	_podium.refresh()


func _update_track_label() -> void:
	var info := TrackLayouts.info(GameSettings.selected_track)
	_track_label.text = str(info["name"])
	_track_desc.text = "%s  ·  %.1f km" % [info["desc"], float(info["length"]) / 10000.0]


func _play() -> void:
	get_tree().change_scene_to_file(RACE_SCENE)


func _on_back() -> void:
	if _current != "main":
		_show("main")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause") and _current != "main":
		_show("main")
		get_viewport().set_input_as_handled()
