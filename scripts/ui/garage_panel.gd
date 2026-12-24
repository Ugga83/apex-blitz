class_name GaragePanel
extends PanelContainer
## Garáž: jméno pilota a lakování formule (karoserie, doplňky, přilba / koncové desky).
## Každá část má paletu barev a posuvníky odstín / sytost / jas pro vlastní odstín.
## Změna se hned promítne do 3D náhledu a uloží do GameSettings.

signal back_pressed
signal colors_changed(primary: Color, secondary: Color, helmet: Color)

const PALETTE: Array[Color] = [
	Color("e10600"), Color("ff7a00"), Color("ffd400"), Color("37d65a"),
	Color("00c2b8"), Color("2f8cff"), Color("5b3cff"), Color("c040ff"),
	Color("ff4fa3"), Color("f2f2f2"), Color("8a8f9a"), Color("15161a"),
]
const PRESETS := [
	{"name": "Modrá", "p": "1e4fc4", "s": "eef1f6", "a": "ff6a13"},
	{"name": "Červená", "p": "e10600", "s": "f2f2f2", "a": "15161a"},
	{"name": "Zelená", "p": "0b7a4b", "s": "e8f5ee", "a": "ffd400"},
	{"name": "Černá", "p": "15161a", "s": "8a8f9a", "a": "e10600"},
	{"name": "Fialová", "p": "5b3cff", "s": "f2f2f2", "a": "00c2b8"},
]
const PARTS := [
	{"key": "primary", "name": "Karoserie"},
	{"key": "secondary", "name": "Doplňky"},
	{"key": "helmet", "name": "Akcenty"},
	{"key": "style", "name": "Styl"},
]

var _part := 0
var _swatches: Array[Button] = []
var _part_btns: Array[Button] = []
var _sliders: Array[HSlider] = []
var _updating := false
var _color_page: VBoxContainer
var _style_page: VBoxContainer
var _body_btns: Array[Button] = []
var _finish_btns: Array[Button] = []
var _flame_btns: Array[Button] = []
var _style_hint: Label
var _name_edit: LineEdit
var _name_err: Label
var _name_hint: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	box.add_child(UiKit.page_header("GARÁŽ", func() -> void: back_pressed.emit()))
	var cols := UiKit.two_columns(28)
	box.add_child(cols[0])
	var left: VBoxContainer = cols[1]
	var right: VBoxContainer = cols[2]
	left.custom_minimum_size = Vector2(320, 0)
	right.custom_minimum_size = Vector2(340, 0)

	# Vlevo: jméno pilota a hotová lakování.
	left.add_child(UiKit.label("Jméno pilota", 20, UiKit.DIM))
	_name_edit = LineEdit.new()
	_name_edit.text = GameSettings.pilot_name
	_name_edit.max_length = 14
	_name_edit.placeholder_text = "Pilot"
	_name_edit.custom_minimum_size = Vector2(0, 46)
	_name_edit.add_theme_font_size_override("font_size", 24)
	_name_edit.text_changed.connect(_on_name)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _commit_name())
	_name_edit.focus_exited.connect(_commit_name)
	left.add_child(_name_edit)
	_name_hint = UiKit.label("", 15, UiKit.DIM)
	_name_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_name_hint)
	_name_err = UiKit.label("", 17, UiKit.ORANGE)
	_name_err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_err.visible = false
	left.add_child(_name_err)
	Account.changed.connect(_refresh_name_error)
	tree_exiting.connect(func() -> void: Account.changed.disconnect(_refresh_name_error))
	_refresh_name_error()

	left.add_child(UiKit.label("Hotová lakování", 20, UiKit.DIM))
	var pre := GridContainer.new()
	pre.columns = 2
	pre.add_theme_constant_override("h_separation", 8)
	pre.add_theme_constant_override("v_separation", 8)
	for pr in PRESETS:
		var pb := UiKit.button(pr["name"], 18, Vector2(0, 44))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(_apply_preset.bind(pr))
		pre.add_child(pb)
	var reset := UiKit.button("Výchozí lakování", 18, Vector2(0, 44))
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.pressed.connect(_reset)
	pre.add_child(reset)
	left.add_child(pre)

	# Vpravo: výběr části auta a její barva.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	for i in PARTS.size():
		var b := UiKit.button(PARTS[i]["name"], 18, Vector2(0, 46))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_select_part.bind(i))
		tabs.add_child(b)
		_part_btns.append(b)
	right.add_child(tabs)

	_color_page = VBoxContainer.new()
	_color_page.add_theme_constant_override("separation", 12)
	right.add_child(_color_page)
	_style_page = VBoxContainer.new()
	_style_page.add_theme_constant_override("separation", 8)
	_style_page.visible = false
	right.add_child(_style_page)
	_build_style_page()

	# Paleta.
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for c in PALETTE:
		var sw := Button.new()
		sw.focus_mode = Control.FOCUS_NONE
		sw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sw.custom_minimum_size = Vector2(44, 44)
		sw.add_theme_stylebox_override("normal", _swatch_box(c, false))
		sw.add_theme_stylebox_override("hover", _swatch_box(c, true))
		sw.add_theme_stylebox_override("pressed", _swatch_box(c, true))
		sw.pressed.connect(_pick.bind(c))
		sw.pressed.connect(AudioManager.click)
		grid.add_child(sw)
		_swatches.append(sw)
	_color_page.add_child(grid)

	# Vlastní odstín: H / S / V.
	for n in ["Odstín", "Sytost", "Jas"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var l := UiKit.label(n, 18, UiKit.DIM)
		l.custom_minimum_size = Vector2(70, 0)
		row.add_child(l)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.005
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size = Vector2(0, 30)
		s.focus_mode = Control.FOCUS_NONE
		s.value_changed.connect(_on_slider)
		row.add_child(s)
		_color_page.add_child(row)
		_sliders.append(s)
	_select_part(0)


func _swatch_box(c: Color, hot: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(3 if hot else 1)
	sb.border_color = Color.WHITE if hot else Color(1, 1, 1, 0.25)
	return sb


func _get_color(i: int) -> Color:
	match i:
		0: return GameSettings.color_primary
		1: return GameSettings.color_secondary
		_: return GameSettings.color_helmet


func _set_color(i: int, c: Color) -> void:
	match i:
		0: GameSettings.color_primary = c
		1: GameSettings.color_secondary = c
		_: GameSettings.color_helmet = c


func _select_part(i: int) -> void:
	_part = i
	for k in _part_btns.size():
		_part_btns[k].set_pressed_no_signal(k == i)
	var style := i >= 3
	_color_page.visible = not style
	_style_page.visible = style
	if style:
		_refresh_style()
	else:
		_sync_sliders()


## Záložka Styl: povrch laku a barva plamene; zamčené položky ukazují potřebnou úroveň.
func _build_style_page() -> void:
	_style_page.add_child(UiKit.label("Karoserie", 18, UiKit.DIM))
	var bg := _style_grid(4)
	for i in Progress.BODIES.size():
		var b := _style_button()
		b.pressed.connect(_pick_body.bind(i))
		bg.add_child(b)
		_body_btns.append(b)
	_style_page.add_child(bg)
	_style_page.add_child(UiKit.label("Povrch laku", 18, UiKit.DIM))
	var fg := _style_grid()
	for i in Progress.FINISHES.size():
		var b := _style_button()
		b.pressed.connect(_pick_finish.bind(i))
		fg.add_child(b)
		_finish_btns.append(b)
	_style_page.add_child(fg)
	_style_page.add_child(UiKit.label("Plamen výfuku", 18, UiKit.DIM))
	var pg := _style_grid(4)
	for i in Progress.FLAMES.size():
		var b := _style_button()
		b.pressed.connect(_pick_flame.bind(i))
		pg.add_child(b)
		_flame_btns.append(b)
	_style_page.add_child(pg)
	_style_hint = UiKit.label("", 16, UiKit.DIM)
	_style_page.add_child(_style_hint)
	Progress.changed.connect(_refresh_style)
	tree_exiting.connect(func() -> void: Progress.changed.disconnect(_refresh_style))


func _style_grid(cols := 3) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	return g


func _style_button() -> Button:
	var b := UiKit.button("", 15, Vector2(0, 46))
	b.toggle_mode = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _refresh_style() -> void:
	if _style_hint == null:
		return
	for i in _body_btns.size():
		_set_style_btn(_body_btns[i], Progress.BODIES[i], Progress.body_unlocked(i), i == GameSettings.body)
	for i in _finish_btns.size():
		_set_style_btn(_finish_btns[i], Progress.FINISHES[i], Progress.finish_unlocked(i), i == GameSettings.finish)
	for i in _flame_btns.size():
		_set_style_btn(_flame_btns[i], Progress.FLAMES[i], Progress.flame_unlocked(i), i == GameSettings.flame)
	_style_hint.text = "Úroveň %d  ·  odemykáš jízdami, medailemi a výzvami" % Progress.level()


func _set_style_btn(b: Button, item: Dictionary, unlocked: bool, selected: bool) -> void:
	b.text = String(item["name"]) if unlocked else "%s\n%s" % [item["name"], Progress.lock_text(item)]
	b.disabled = not unlocked
	b.set_pressed_no_signal(selected and unlocked)


func _pick_body(i: int) -> void:
	if Progress.body_unlocked(i):
		GameSettings.body = i
		_refresh_style()
		_commit()


func _pick_finish(i: int) -> void:
	if Progress.finish_unlocked(i):
		GameSettings.finish = i
		_refresh_style()
		_commit()


func _pick_flame(i: int) -> void:
	if Progress.flame_unlocked(i):
		GameSettings.flame = i
		_refresh_style()
		_commit()


func _sync_sliders() -> void:
	var c := _get_color(_part)
	_updating = true
	_sliders[0].value = c.h
	_sliders[1].value = c.s
	_sliders[2].value = c.v
	_updating = false


func _pick(c: Color) -> void:
	_set_color(_part, c)
	_sync_sliders()
	_commit()


func _on_slider(_v: float) -> void:
	if _updating:
		return
	_set_color(_part, Color.from_hsv(_sliders[0].value, _sliders[1].value, _sliders[2].value))
	_commit()


## Hláška o obsazené přezdívce; po odmítnutí serverem se pole vrátí na platné jméno.
func _refresh_name_error() -> void:
	var locked := Account.logged_in() and not Account.can_rename()
	_name_edit.editable = not locked
	_name_hint.text = "Přezdívku jde měnit jednou za týden (další změna za %s)." % Account.cooldown_text() if locked else \
		("Přezdívku jde po změně měnit až za týden. Tvoje ID: %s" % Account.public_id if Account.logged_in() else "")
	_name_err.text = Account.name_error
	_name_err.visible = Account.name_error != ""
	if Account.name_error != "" and _name_edit.text != GameSettings.pilot_name:
		_name_edit.text = GameSettings.pilot_name


func _on_name(t: String) -> void:
	var n := t.strip_edges()
	GameSettings.pilot_name = n if not n.is_empty() else "Pilot"
	GameSettings.save()


## Jméno se na server odešle až po dopsání (Enter nebo opuštění pole), ne po každém znaku.
func _commit_name() -> void:
	if Account.logged_in() and Account.can_rename() and GameSettings.pilot_name != Account.user_name:
		Account.rename(GameSettings.pilot_name)


func _apply_preset(pr: Dictionary) -> void:
	GameSettings.color_primary = Color(pr["p"])
	GameSettings.color_secondary = Color(pr["s"])
	GameSettings.color_helmet = Color(pr["a"])
	_sync_sliders()
	_commit()


func _reset() -> void:
	GameSettings.reset_colors()
	_sync_sliders()
	_commit()


func _commit() -> void:
	GameSettings.save()
	Account.queue_push()
	colors_changed.emit(GameSettings.color_primary, GameSettings.color_secondary,
		GameSettings.color_helmet)
