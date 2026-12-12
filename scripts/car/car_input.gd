class_name CarInput
extends Node
## Převádí dotyky / klávesnici na CarInputFrame jednou za fyzikální tik.
##
## Ovládání dvěma palci (na šířku):
##   levá polovina displeje  = zatáčej vlevo
##   pravá polovina displeje = zatáčej vpravo
##   oba palce               = brzda
## Řízený drift: drž palec zatáčky a PŘIDEJ druhý palec. Směr řízení zůstává
## podle palce, který byl na displeji PRVNÍ -> brzda + natočený volant = drift.
## Stisknou-li se oba téměř současně (simultaneous_window_ticks), jde o čisté
## brzdění rovně.
##
## Klávesnice: A/← a D/→ = palce, S/↓/Mezerník = brzda se zachováním směru.

## Horní pruh displeje (podíl výšky), kde se dotyky ignorují – HUD tlačítka.
@export_range(0.0, 0.4) var ignore_top_fraction := 0.16
## Okno pro „současný“ stisk obou palců (tiky po 1/60 s).
@export var simultaneous_window_ticks := 5
@export var enabled := true

enum Side { LEFT, RIGHT }

var left_held := false
var right_held := false

var _touches := {}  # index dotyku -> Side
var _left_since := -1  # fyzikální tik, od kdy je palec dole; -1 = není
var _right_since := -1
var _frame := CarInputFrame.new()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			var size := get_viewport().get_visible_rect().size
			if touch.position.y < size.y * ignore_top_fraction:
				return
			_touches[touch.index] = Side.LEFT if touch.position.x < size.x * 0.5 else Side.RIGHT
		else:
			_touches.erase(touch.index)
	# Tažení prstem stranu NEmění – palec, který sklouzne přes střed, zůstává svůj.


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_touches.clear()


## Volá Car v _physics_process. Vrací sdílený objekt (žádné alokace za tik).
func sample() -> CarInputFrame:
	_frame.clear()
	if not enabled:
		left_held = false
		right_held = false
		_left_since = -1
		_right_since = -1
		return _frame

	var tick := Engine.get_physics_frames()
	var left := Input.is_action_pressed(&"steer_left")
	var right := Input.is_action_pressed(&"steer_right")
	for side: Side in _touches.values():
		if side == Side.LEFT:
			left = true
		else:
			right = true
	left_held = left
	right_held = right

	if left:
		if _left_since < 0:
			_left_since = tick
	else:
		_left_since = -1
	if right:
		if _right_since < 0:
			_right_since = tick
	else:
		_right_since = -1

	if left and right:
		_frame.brake = true
		if absi(_left_since - _right_since) > simultaneous_window_ticks:
			# Směr drží palec, který byl dole dřív => drift do té strany.
			_frame.steer = -1.0 if _left_since < _right_since else 1.0
	elif left:
		_frame.steer = -1.0
	elif right:
		_frame.steer = 1.0

	if Input.is_action_pressed(&"brake"):
		_frame.brake = true
	_frame.boost = Input.is_action_pressed(&"boost")
	return _frame
