class_name PauseMenu
extends CanvasLayer
## Pauza během jízdy: Pokračovat, Restart, Nastavení a návrat do hlavního menu.
## Zastaví strom (get_tree().paused); samo běží vždy.

signal restart_requested
## Zápas v turnaji: restart neexistuje a opuštění jízdy se počítá jako prohra.
var duel := false
var cup := false
signal menu_requested

var _root: Control
var _main: Control
var _settings: SettingsPanel
var _center: CenterContainer


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_center = CenterContainer.new()
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel_style())
	panel.custom_minimum_size = Vector2(420, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(UiKit.label("PAUZA", 40, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	var resume := UiKit.button("▶  Pokračovat", 26, Vector2(0, 60))
	resume.pressed.connect(close)
	box.add_child(resume)
	if not duel:
		var restart := UiKit.button("↻  Restart", 24)
		restart.pressed.connect(func() -> void:
			close()
			restart_requested.emit())
		box.add_child(restart)
	var settings := UiKit.button("Nastavení", 24)
	settings.pressed.connect(_show_settings.bind(true))
	box.add_child(settings)
	if duel:
		box.add_child(UiKit.label("Rozjetý pokus se i tak počítá." if cup else "Opuštěním jízdy ji prohraješ.", 18, UiKit.ORANGE, HORIZONTAL_ALIGNMENT_CENTER))
	var menu := UiKit.button("Hlavní menu", 24)
	menu.pressed.connect(func() -> void:
		get_tree().paused = false
		menu_requested.emit())
	box.add_child(menu)
	_main = panel
	_center.add_child(panel)

	_settings = SettingsPanel.new()
	_settings.custom_minimum_size = Vector2(500, 0)
	_settings.visible = false
	_settings.back_pressed.connect(_show_settings.bind(false))
	_center.add_child(_settings)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"pause"):
		toggle()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return visible


func open() -> void:
	_show_settings(false)
	visible = true
	get_tree().paused = true


func close() -> void:
	visible = false
	get_tree().paused = false


func toggle() -> void:
	if visible:
		if _settings.visible:
			_show_settings(false)
		else:
			close()
	else:
		open()


func _show_settings(on: bool) -> void:
	_settings.visible = on
	_main.visible = not on
