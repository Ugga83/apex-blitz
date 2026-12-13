extends Control
## Hlavní menu: HRÁT, Garáž (barvy formule + jméno), Hall of Fame, Nastavení.
## Vpravo se otáčí 3D náhled formule v aktuálním lakování. Hraje menu hudba.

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
	var logo := VBoxContainer.new()
	logo.add_theme_constant_override("separation", -26)
	logo.add_child(UiKit.label("APEX", 84, UiKit.TEXT))
	logo.add_child(UiKit.label("BLITZ", 84, UiKit.ORANGE))
	box.add_child(logo)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	box.add_child(gap)
	var pick := HBoxContainer.new()
	pick.add_theme_constant_override("separation", 8)
	var prev := UiKit.button("‹", 28, Vector2(64, 58))
	prev.pressed.connect(_change_track.bind(-1))
	pick.add_child(prev)
	var tbox := VBoxContainer.new()
	tbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tbox.add_theme_constant_override("separation", 0)
	_track_label = UiKit.label("", 26, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	tbox.add_child(_track_label)
	_track_desc = UiKit.label("", 15, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	tbox.add_child(_track_desc)
	pick.add_child(tbox)
	var next := UiKit.button("›", 28, Vector2(64, 58))
	next.pressed.connect(_change_track.bind(1))
	pick.add_child(next)
	box.add_child(pick)
	_update_track_label()
	var play := UiKit.button("▶   HRÁT", 32, Vector2(0, 70))
	play.pressed.connect(_play)
	box.add_child(play)
	var garage := UiKit.button("Garáž", 26, Vector2(0, 58))
	garage.pressed.connect(_show.bind("garage"))
	box.add_child(garage)
	var hof := UiKit.button("Hall of Fame", 26, Vector2(0, 58))
	hof.pressed.connect(func() -> void:
		(_pages["hof"] as HallOfFamePanel).select_current()
		(_pages["hof"] as HallOfFamePanel).refresh()
		_show("hof"))
	box.add_child(hof)
	var settings := UiKit.button("Nastavení", 26, Vector2(0, 58))
	settings.pressed.connect(_show.bind("settings"))
	box.add_child(settings)
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		var quit := UiKit.button("Konec", 22, Vector2(0, 50))
		quit.pressed.connect(func() -> void: get_tree().quit())
		box.add_child(quit)
	var ver := UiKit.label("v%s  ·  pilot: %s" % [ProjectSettings.get_setting("application/config/version", ""),
		GameSettings.pilot_name], 16, UiKit.DIM)
	box.add_child(ver)
	return box


func _show(page: String) -> void:
	_current = page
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
	queue_redraw()


func _draw() -> void:
	# Pozadí: západ slunce (stejná paleta jako trať) + jemné horizontální čáry.
	var steps := 24
	var top := Color(0.08, 0.1, 0.25)
	var mid := Color(0.55, 0.22, 0.4)
	var low := Color(1.0, 0.5, 0.25)
	for i in steps:
		var f := float(i) / (steps - 1)
		var c := top.lerp(mid, smoothstep(0.0, 0.7, f)).lerp(low, smoothstep(0.65, 1.0, f))
		draw_rect(Rect2(0, size.y * i / steps, size.x, size.y / steps + 1.0), c)
	var horizon := size.y * 0.74
	draw_circle(Vector2(size.x * 0.8, horizon - 150), 120.0, Color(1.0, 0.82, 0.45, 0.85))
	draw_rect(Rect2(0, horizon, size.x, size.y - horizon), Color(0.05, 0.03, 0.09))
	for k in 9:
		var y := horizon + pow(float(k + (_t * 0.8 - floorf(_t * 0.8))) / 9.0, 2.0) * (size.y - horizon)
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.9, 0.3, 0.7, 0.35), 2.0)
	for k in 13:
		var x := lerpf(-size.x * 0.6, size.x * 1.6, k / 12.0)
		draw_line(Vector2(size.x * 0.5, horizon), Vector2(x, size.y), Color(0.9, 0.3, 0.7, 0.3), 2.0)
	# Přední tmavý závoj pod panely, aby byl text čitelný.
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
