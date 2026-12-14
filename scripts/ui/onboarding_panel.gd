class_name OnboardingPanel
extends PanelContainer
## Úvodní obrazovka při prvním startu: 1) přihlášení účtem Google (nebo pokračovat bez účtu),
## 2) přezdívka pilota a lakování formule (živý náhled v hlavním menu). Po dokončení se nastaví
## `GameSettings.onboarded` a menu přejde na hlavní stránku.

signal finished
signal colors_changed(primary: Color, secondary: Color, helmet: Color)

var _login_page: VBoxContainer
var _style_page: VBoxContainer
var _login_btn: Button
var _login_info: Label
var _name_edit: LineEdit
var _name_err: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	box.add_child(UiKit.label("VÍTEJ V APEX BLITZ", 34, UiKit.ACCENT))

	# Krok 1: přihlášení.
	_login_page = VBoxContainer.new()
	_login_page.add_theme_constant_override("separation", 14)
	box.add_child(_login_page)
	var intro := UiKit.label("Přihlas se účtem Google: časy, lakování i úroveň se ti uloží a přenesou na jiný telefon. Můžeš také hrát bez účtu a přihlásit se později v Nastavení.", 20, UiKit.DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(540, 0)
	_login_page.add_child(intro)
	_login_btn = UiKit.menu_button("Přihlásit přes Google", 24, Vector2(0, 58), true)
	_login_btn.pressed.connect(_on_login)
	_login_page.add_child(_login_btn)
	_login_info = UiKit.label("", 18, UiKit.ORANGE)
	_login_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_login_page.add_child(_login_info)
	var skip := UiKit.menu_button("Pokračovat bez účtu", 20, Vector2(0, 50))
	skip.pressed.connect(_go_style)
	_login_page.add_child(skip)

	# Krok 2: přezdívka a lakování.
	_style_page = VBoxContainer.new()
	_style_page.add_theme_constant_override("separation", 12)
	_style_page.visible = false
	box.add_child(_style_page)
	_style_page.add_child(UiKit.label("Přezdívka pilota", 20, UiKit.DIM))
	_name_edit = LineEdit.new()
	_name_edit.text = "" if GameSettings.pilot_name == "Pilot" else GameSettings.pilot_name
	_name_edit.max_length = 14
	_name_edit.placeholder_text = "Pilot"
	_name_edit.custom_minimum_size = Vector2(0, 50)
	_name_edit.add_theme_font_size_override("font_size", 26)
	_name_edit.text_changed.connect(_on_name)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _commit_name())
	_name_edit.focus_exited.connect(_commit_name)
	_style_page.add_child(_name_edit)
	_name_err = UiKit.label("", 17, UiKit.ORANGE)
	_name_err.visible = false
	_style_page.add_child(_name_err)

	_style_page.add_child(UiKit.label("Lakování formule", 20, UiKit.DIM))
	var pre := GridContainer.new()
	pre.columns = 3
	pre.add_theme_constant_override("h_separation", 8)
	pre.add_theme_constant_override("v_separation", 8)
	for pr in GaragePanel.PRESETS:
		var pb := UiKit.button(pr["name"], 20, Vector2(0, 48))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(_apply_preset.bind(pr))
		pre.add_child(pb)
	_style_page.add_child(pre)

	_style_page.add_child(UiKit.label("Barva karoserie", 18, UiKit.DIM))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for c in GaragePanel.PALETTE:
		var sw := Button.new()
		sw.focus_mode = Control.FOCUS_NONE
		sw.custom_minimum_size = Vector2(54, 44)
		sw.add_theme_stylebox_override("normal", _swatch_box(c, false))
		sw.add_theme_stylebox_override("hover", _swatch_box(c, true))
		sw.add_theme_stylebox_override("pressed", _swatch_box(c, true))
		sw.pressed.connect(_pick_body.bind(c))
		sw.pressed.connect(AudioManager.click)
		grid.add_child(sw)
	_style_page.add_child(grid)
	var hint := UiKit.label("Další barvy a styly najdeš později v Garáži.", 16, UiKit.DIM)
	_style_page.add_child(hint)
	var go := UiKit.menu_button("HOTOVO – ZÁVODIT", 26, Vector2(0, 60), true)
	go.pressed.connect(_finish)
	_style_page.add_child(go)

	Account.changed.connect(_refresh)
	tree_exiting.connect(func() -> void: Account.changed.disconnect(_refresh))
	_refresh()


func _swatch_box(c: Color, hot: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(3 if hot else 1)
	sb.border_color = Color.WHITE if hot else Color(1, 1, 1, 0.25)
	return sb


func _on_login() -> void:
	if Account.busy:
		Account.cancel()
	else:
		Account.login()


## Přihlášení dokončeno (nebo se čeká v prohlížeči): po přihlášení rovnou na krok 2.
func _refresh() -> void:
	if Account.logged_in() and _login_page.visible:
		_go_style()
		return
	if _login_page.visible:
		_login_btn.text = "Zrušit čekání" if Account.busy else "Přihlásit přes Google"
		_login_info.text = "Dokonči přihlášení v prohlížeči, pak se vrať do hry." if Account.busy else ""
	elif _name_edit != null:
		_name_err.text = Account.name_error
		_name_err.visible = Account.name_error != ""
		if Account.name_error != "" and _name_edit.text != GameSettings.pilot_name:
			_name_edit.text = GameSettings.pilot_name
		# Profil ze serveru mohl přepsat lakování: promítni ho do náhledu.
		colors_changed.emit(GameSettings.color_primary, GameSettings.color_secondary,
			GameSettings.color_helmet)


func _go_style() -> void:
	_login_page.visible = false
	_style_page.visible = true
	if Account.logged_in() and GameSettings.pilot_name != "Pilot":
		_name_edit.text = GameSettings.pilot_name
	colors_changed.emit(GameSettings.color_primary, GameSettings.color_secondary,
		GameSettings.color_helmet)


func _on_name(t: String) -> void:
	var n := t.strip_edges()
	GameSettings.pilot_name = n if not n.is_empty() else "Pilot"
	GameSettings.save()


## Jméno se na server odešle až po dopsání, ne po každém znaku (změna jde jednou za týden).
func _commit_name() -> void:
	if Account.logged_in() and Account.can_rename() and GameSettings.pilot_name != Account.user_name:
		Account.rename(GameSettings.pilot_name)


func _apply_preset(pr: Dictionary) -> void:
	GameSettings.color_primary = Color(pr["p"])
	GameSettings.color_secondary = Color(pr["s"])
	GameSettings.color_helmet = Color(pr["a"])
	_commit()


func _pick_body(c: Color) -> void:
	GameSettings.color_primary = c
	_commit()


func _commit() -> void:
	GameSettings.save()
	Account.queue_push()
	colors_changed.emit(GameSettings.color_primary, GameSettings.color_secondary,
		GameSettings.color_helmet)


func _finish() -> void:
	_commit_name()
	GameSettings.onboarded = true
	GameSettings.save()
	Account.queue_push()
	GameSettings.changed.emit()
	finished.emit()
