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
## Posuvník (control_mode 2): dole na displeji je pruh; palec v něm se posouvá doleva/doprava
## a auto zatáčí úměrně (uprostřed rovně, puštěný palec = zpět do středu). Dotyk mimo pruh = brzda.
## Náklon (GameSettings.control_mode 1): telefon na šířku držený jako volant; řízení
## je analogové podle náklonu, jakýkoli dotyk = brzda (brzda + náklon = drift).

## Pruh posuvníku: oblast dotyku (podíl výšky odshora) a vykreslený pruh.
const SLIDER_TOUCH_TOP := 0.70
const SLIDER_X := 0.1  ## okraj pruhu zleva i zprava (podíl šířky)


## Vykreslený pruh posuvníku (HUD).
static func slider_rect(size: Vector2) -> Rect2:
	return Rect2(size.x * SLIDER_X, size.y * 0.82, size.x * (1.0 - 2.0 * SLIDER_X), size.y * 0.12)


## Náklon (°), do kterého se nezatáčí.
const TILT_DEADZONE_DEG := 3.0
## Náklon (°) pro plné zatočení při citlivosti 0 a 1.
const TILT_FULL_DEG_MAX := 40.0
const TILT_FULL_DEG_MIN := 14.0

## Horní pruh displeje (podíl výšky), kde se dotyky ignorují – HUD tlačítka.
@export_range(0.0, 0.4) var ignore_top_fraction := 0.16
## Okno pro „současný“ stisk obou palců (tiky po 1/60 s).
@export var simultaneous_window_ticks := 5
@export var enabled := true

enum Side { LEFT, RIGHT }

var left_held := false
var right_held := false

## Poloha posuvníku -1..1 a zda ho drží prst (pro HUD).
var slider_value := 0.0
var slider_active := false

var _slider_idx := -1
var _touches := {}  # index dotyku -> Side
var _left_since := -1  # fyzikální tik, od kdy je palec dole; -1 = není
var _right_since := -1
var _frame := CarInputFrame.new()


func _slider_from_x(x: float, size: Vector2) -> float:
	var r := slider_rect(size)
	return clampf((x - r.get_center().x) / (r.size.x * 0.5), -1.0, 1.0)


func _input(event: InputEvent) -> void:
	if GameSettings.control_mode == 2:
		var size2 := get_viewport().get_visible_rect().size
		if event is InputEventScreenDrag:
			var drag := event as InputEventScreenDrag
			if drag.index == _slider_idx:
				slider_value = _slider_from_x(drag.position.x, size2)
			return
		if event is InputEventScreenTouch:
			var t2 := event as InputEventScreenTouch
			if t2.pressed:
				if t2.position.y < size2.y * ignore_top_fraction:
					return
				if _slider_idx < 0 and t2.position.y > size2.y * SLIDER_TOUCH_TOP:
					_slider_idx = t2.index
					slider_active = true
					slider_value = _slider_from_x(t2.position.x, size2)
				else:
					_touches[t2.index] = Side.LEFT  # mimo posuvník = brzda
			elif t2.index == _slider_idx:
				_slider_idx = -1
				slider_active = false
				slider_value = 0.0
			else:
				_touches.erase(t2.index)
		return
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
		_slider_idx = -1
		slider_active = false
		slider_value = 0.0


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
	var tilt_mode := GameSettings.control_mode != 0
	if tilt_mode:
		# Dotyk jen brzdí, o směru rozhoduje náklon / posuvník (klávesy ho přebijí).
		var t := _tilt_steer() if GameSettings.control_mode == 1 else _slider_steer()
		_frame.steer = t
		_frame.brake = not _touches.is_empty() or Input.is_action_pressed(&"brake")
		if not left and not right:
			_frame.boost = Input.is_action_pressed(&"boost")
			left_held = t < -0.05
			right_held = t > 0.05
			_left_since = -1
			_right_since = -1
			return _frame
	else:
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
		_frame.steer = -1.0 if (not _touches.is_empty() or tilt_mode) else -1.0
	elif right:
		_frame.steer = 1.0 if (not _touches.is_empty() or tilt_mode) else 1.0

	if Input.is_action_pressed(&"brake"):
		_frame.brake = true
	_frame.boost = Input.is_action_pressed(&"boost")
	return _frame


## Řízení z posuvníku s malou mrtvou zónou uprostřed.
func _slider_steer() -> float:
	var a := absf(slider_value)
	if a < 0.06:
		return 0.0
	return signf(slider_value) * clampf((a - 0.06) / 0.94, 0.0, 1.0)


## Řízení z náklonu telefonu -1..1 (0 bez senzoru). Gravitace v souřadnicích obrazovky
## na šířku: složka x = náklon doprava/doleva (jako otáčení volantu).
func _tilt_steer() -> float:
	var g := Input.get_gravity()
	var mag := g.length()
	if mag < 1.0:
		return 0.0  # PC nebo zařízení bez senzoru
	var roll := rad_to_deg(asin(clampf(g.x / mag, -1.0, 1.0)))
	if not GameSettings.tilt_invert:
		roll = -roll  # Android hlásí gravitaci „nahoru“, takže náklon doprava = záporné x
	var full := lerpf(TILT_FULL_DEG_MAX, TILT_FULL_DEG_MIN, GameSettings.tilt_range)
	var a := absf(roll)
	if a <= TILT_DEADZONE_DEG:
		return 0.0
	return signf(roll) * clampf((a - TILT_DEADZONE_DEG) / (full - TILT_DEADZONE_DEG), 0.0, 1.0)
