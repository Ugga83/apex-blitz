class_name CarVisual
extends Node2D
## Placeholder grafika monopostu kreslená kódem (žádné assety).
## Auto míří na +X, délka ~54 px (≈ 5,4 m). Barvy = lakování (Fáze 4).

@export var primary := Color("e10600"):
	set(v):
		primary = v
		queue_redraw()
@export var secondary := Color(0.08, 0.08, 0.1):
	set(v):
		secondary = v
		queue_redraw()
@export var helmet := Color("ffd400"):
	set(v):
		helmet = v
		queue_redraw()

const TYRE := Color(0.06, 0.06, 0.06)
const BODY := [
	Vector2(27, -2), Vector2(27, 2), Vector2(12, 4), Vector2(6, 8),
	Vector2(-12, 9), Vector2(-20, 6), Vector2(-23, 4), Vector2(-23, -4),
	Vector2(-20, -6), Vector2(-12, -9), Vector2(6, -8), Vector2(12, -4),
]

var _steer := 0.0
var _body_pts := PackedVector2Array(BODY)


func set_steer(angle: float) -> void:
	if absf(angle - _steer) > 0.002:
		_steer = angle
		queue_redraw()


func _draw() -> void:
	# Kola (zadní širší).
	_wheel(Vector2(-16, -13), 0.0, Vector2(13, 8))
	_wheel(Vector2(-16, 13), 0.0, Vector2(13, 8))
	_wheel(Vector2(15, -12), _steer, Vector2(11, 6))
	_wheel(Vector2(15, 12), _steer, Vector2(11, 6))
	# Podlaha + karoserie.
	draw_colored_polygon(PackedVector2Array([
		Vector2(14, -5), Vector2(14, 5), Vector2(-20, 8), Vector2(-20, -8)]), secondary)
	draw_colored_polygon(_body_pts, primary)
	# Přední a zadní křídlo.
	draw_rect(Rect2(22, -13, 6, 26), secondary)
	draw_rect(Rect2(-29, -11, 6, 22), secondary)
	draw_rect(Rect2(-28, -10, 2, 20), primary.lightened(0.2))
	# Kokpit s helmou.
	draw_circle(Vector2(-3, 0), 4.5, secondary)
	draw_circle(Vector2(-3, 0), 3.2, helmet)


func _wheel(pos: Vector2, angle: float, size: Vector2) -> void:
	draw_set_transform(pos, angle, Vector2.ONE)
	draw_rect(Rect2(-size * 0.5, size), TYRE)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
