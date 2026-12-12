extends Control
## Ladicí HUD pro sandbox: telemetrie auta, zóny palců, tlačítko restartu.
## F1 = skrýt/zobrazit telemetrii.

signal restart_requested
signal ghost_toggled(on: bool)

var car: Car

var _label: Label
var _restart: Button
var _ghost_btn: CheckButton


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_label = Label.new()
	_label.position = Vector2(16, 130)
	_label.add_theme_font_size_override("font_size", 17)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 5)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.visible = false  # závodní HUD je výchozí, telemetrie na F1
	add_child(_label)

	_restart = Button.new()
	_restart.text = "↻  RESTART"
	_restart.focus_mode = Control.FOCUS_NONE
	_restart.add_theme_font_size_override("font_size", 22)
	_restart.anchor_left = 0.5
	_restart.anchor_right = 0.5
	_restart.offset_left = -110
	_restart.offset_right = 110
	_restart.offset_top = 10
	_restart.offset_bottom = 62
	_restart.pressed.connect(func() -> void: restart_requested.emit())
	add_child(_restart)

	_ghost_btn = CheckButton.new()
	_ghost_btn.text = "Duch"
	_ghost_btn.focus_mode = Control.FOCUS_NONE
	_ghost_btn.add_theme_font_size_override("font_size", 20)
	_ghost_btn.anchor_left = 0.5
	_ghost_btn.anchor_right = 0.5
	_ghost_btn.offset_left = -60
	_ghost_btn.offset_right = 60
	_ghost_btn.offset_top = 66
	_ghost_btn.offset_bottom = 104
	_ghost_btn.toggled.connect(func(on: bool) -> void: ghost_toggled.emit(on))
	add_child(_ghost_btn)


func set_ghost_state(on: bool) -> void:
	_ghost_btn.set_pressed_no_signal(on)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_toggle"):
		_label.visible = not _label.visible


func _process(_dt: float) -> void:
	if car == null or not _label.visible:
		return
	var s := car.state
	var surf := car.get_surface()
	var mode := "DRIFT" if s.is_drifting else ("BRZDA" if s.is_braking else ("smyk" if s.is_sliding else "grip"))
	_label.text = "%3d km/h   %s\nvolant %+.2f   grip %.2f   skluz %+5.1f°\npovrch: %s%s\nFPS %d   fyzika %d Hz\n\nA/D nebo palce = zatáčení, oba / S = brzda\nDrift: drž zatáčku + přidej druhý palec" % [
		roundi(car.get_speed_kmh()), mode,
		s.steer, s.grip_factor, rad_to_deg(s.slip_angle),
		surf.display_name, "  (MIMO TRAŤ)" if car.is_off_track else "",
		Engine.get_frames_per_second(), Engine.physics_ticks_per_second,
	]
