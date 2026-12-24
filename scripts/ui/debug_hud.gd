extends Control
## Tlačítka závodního HUD: Restart a přepínač ducha (ladicí telemetrie na F1 byla odstraněna).

signal restart_requested
signal ghost_toggled(on: bool)

var _restart: Button
var _ghost_btn: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_restart = Button.new()
	_restart.text = "↻  RESTART"
	UiKit.hud_button(_restart)
	UiKit.hud_button(_restart, 22)
	_restart.anchor_left = 1.0
	_restart.anchor_right = 1.0
	_restart.offset_left = UiKit.side_btn_x(1)
	_restart.offset_right = UiKit.side_btn_x(1) + UiKit.SIDE_BTN_W[1]
	_restart.offset_top = 12
	_restart.offset_bottom = 12 + UiKit.SIDE_BTN_H
	_restart.pressed.connect(func() -> void: restart_requested.emit())
	add_child(_restart)

	_ghost_btn = Button.new()
	_ghost_btn.toggle_mode = true
	_ghost_btn.text = "DUCH: VYP"
	UiKit.hud_button(_ghost_btn)
	# Zapnutý duch = tlačítko ve stavu „pressed“ (fialový okraj), text říká ZAP/VYP.
	_ghost_btn.anchor_left = 1.0
	_ghost_btn.anchor_right = 1.0
	_ghost_btn.offset_left = UiKit.top_row_x(0)
	_ghost_btn.offset_right = UiKit.top_row_x(0) + UiKit.TOP_ROW_W[0]
	_ghost_btn.offset_top = 10
	_ghost_btn.offset_bottom = 10 + UiKit.TOP_ROW_H
	_ghost_btn.toggled.connect(func(on: bool) -> void:
		_ghost_btn.text = "DUCH: ZAP" if on else "DUCH: VYP"
		ghost_toggled.emit(on))
	add_child(_ghost_btn)


## Zápas v turnaji: bez Restartu a bez ducha.
func set_duel_mode(on: bool, keep_ghost := false) -> void:
	_restart.visible = not on
	_ghost_btn.visible = not on or keep_ghost


func set_ghost_state(on: bool) -> void:
	_ghost_btn.set_pressed_no_signal(on)
	_ghost_btn.text = "DUCH: ZAP" if on else "DUCH: VYP"

