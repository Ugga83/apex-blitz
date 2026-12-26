class_name SettingsPanel
extends PanelContainer
## Panel nastavení: hlasitosti, vibrace a duch. Změny se ihned promítají a ukládají
## (GameSettings). Použité v hlavním menu i v pauze během jízdy.

signal back_pressed


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	box.add_child(UiKit.page_header("NASTAVENÍ", func() -> void: back_pressed.emit()))
	var cols := UiKit.two_columns(40)
	box.add_child(cols[0])
	var left: VBoxContainer = cols[1]
	var right: VBoxContainer = cols[2]
	left.custom_minimum_size = Vector2(420, 0)
	right.custom_minimum_size = Vector2(420, 0)

	left.add_child(UiKit.label("ZVUK", 20, UiKit.DIM))
	left.add_child(_slider("Celková hlasitost", GameSettings.master,
		func(v: float) -> void: GameSettings.master = v))
	left.add_child(_slider("Hudba", GameSettings.music,
		func(v: float) -> void: GameSettings.music = v))
	left.add_child(_slider("Zvuky formule", GameSettings.sfx,
		func(v: float) -> void: GameSettings.sfx = v, "wall_hit"))
	left.add_child(_check("Vibrace (mobil)", GameSettings.haptics,
		func(on: bool) -> void: GameSettings.haptics = on))

	left.add_child(UiKit.label("GRAFIKA", 20, UiKit.DIM))
	var q := OptionButton.new()
	for n: String in ["Nízká (nejplynulejší)", "Střední (stíny)", "Vysoká (stíny + záře)"]:
		q.add_item(n)
	q.selected = GameSettings.quality
	q.focus_mode = Control.FOCUS_NONE
	q.add_theme_font_size_override("font_size", 22)
	q.custom_minimum_size = Vector2(0, 46)
	q.item_selected.connect(func(i: int) -> void:
		AudioManager.click()
		GameSettings.quality = i
		GameSettings.apply())
	left.add_child(q)
	left.add_child(UiKit.label("Stíny se projeví od dalšího závodu.", 15, UiKit.DIM))
	right.add_child(UiKit.label("OVLÁDÁNÍ", 20, UiKit.DIM))
	if OS.has_feature("mobile"):
		var ctl := OptionButton.new()
		for n: String in ["Dotyk (palce)", "Náklon telefonu"]:
			ctl.add_item(n)
		ctl.selected = GameSettings.control_mode
		ctl.focus_mode = Control.FOCUS_NONE
		ctl.add_theme_font_size_override("font_size", 22)
		ctl.custom_minimum_size = Vector2(0, 46)
		var touch_box := VBoxContainer.new()
		touch_box.visible = GameSettings.control_mode == 0
		touch_box.add_child(_slider("Citlivost zatáčení", GameSettings.touch_sens,
			func(v: float) -> void: GameSettings.touch_sens = v))
		var tilt_box := VBoxContainer.new()
		tilt_box.add_theme_constant_override("separation", 8)
		tilt_box.visible = GameSettings.control_mode == 1
		ctl.item_selected.connect(func(i: int) -> void:
			AudioManager.click()
			GameSettings.control_mode = i
			tilt_box.visible = i == 1
			touch_box.visible = i == 0
			GameSettings.save())
		right.add_child(ctl)
		right.add_child(touch_box)
		tilt_box.add_child(_slider("Citlivost náklonu", GameSettings.tilt_range,
			func(v: float) -> void: GameSettings.tilt_range = v))
		tilt_box.add_child(_check("Obrátit směr náklonu", GameSettings.tilt_invert,
			func(on: bool) -> void: GameSettings.tilt_invert = on))
		var hint := UiKit.label("Drž telefon na šířku jako volant, dotek kamkoli brzdí.", 15, UiKit.DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tilt_box.add_child(hint)
		right.add_child(tilt_box)
	right.add_child(UiKit.label("HRA", 20, UiKit.DIM))
	right.add_child(_check("Zobrazit ducha nejlepší jízdy", GameSettings.ghost_on,
		func(on: bool) -> void: GameSettings.ghost_on = on))
	right.add_child(_check("Minimapa", GameSettings.minimap,
		func(on: bool) -> void: GameSettings.minimap = on))
	right.add_child(_check("Ukazovat přátelům, že jsem online", GameSettings.show_online,
		func(on: bool) -> void:
			GameSettings.show_online = on
			Friends.refresh()))
	if Engine.has_singleton("ApexPush"):
		right.add_child(_check("Upozornění (předjetí, přátelé, turnaje)", GameSettings.push_enabled,
			func(on: bool) -> void:
				GameSettings.push_enabled = on
				Account.setup_push()))
	right.add_child(UiKit.label("ÚČET", 20, UiKit.DIM))
	var acc_label := UiKit.label("", 18, UiKit.TEXT)
	acc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(acc_label)
	var acc_btn := UiKit.button("", 20, Vector2(0, 48))
	right.add_child(acc_btn)
	var refresh_acc := func() -> void:
		if Account.busy:
			acc_label.text = "Čekám na přihlášení v prohlížeči…"
			acc_btn.text = "Zrušit"
		elif Account.logged_in():
			acc_label.text = "Účet: %s  (%s)" % [Account.user_name, Account.email]
			acc_btn.text = "Odhlásit"
		else:
			acc_label.text = "Nepřihlášen. Časy se zapíšou jako anonymní."
			acc_btn.text = "Přihlásit přes Google / vytvořit účet"
	refresh_acc.call()
	Account.changed.connect(refresh_acc)
	acc_btn.pressed.connect(func() -> void:
		if Account.busy:
			Account.cancel()
		elif Account.logged_in():
			Account.logout()
		else:
			Account.login())
	tree_exiting.connect(func() -> void: Account.changed.disconnect(refresh_acc))


func _slider(title: String, value: float, on_change: Callable, sample := "") -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	var name_l := UiKit.label(title, 22)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pct := UiKit.label("%d %%" % roundi(value * 100.0), 22, UiKit.ORANGE, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(name_l)
	head.add_child(pct)
	row.add_child(head)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(0, 34)
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(v: float) -> void:
		pct.text = "%d %%" % roundi(v * 100.0)
		on_change.call(v)
		GameSettings.apply())
	if sample != "":
		s.drag_ended.connect(func(_c: bool) -> void: AudioManager.sfx(sample, -10.0))
	row.add_child(s)
	return row


func _check(title: String, on: bool, on_change: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = title
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", 22)
	c.custom_minimum_size = Vector2(0, 46)
	c.toggled.connect(func(v: bool) -> void:
		AudioManager.click()
		on_change.call(v)
		GameSettings.apply())
	return c
