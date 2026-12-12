class_name CarState
extends RefCounted
## Kompletní dynamický stav auta. Čistá data bez uzlů => jde snadno
## klonovat, serializovat (duchové, telemetrie) a simulovat i mimo scénu.

var position := Vector2.ZERO
## Natočení karoserie v radiánech (0 = auto míří na +X).
var heading := 0.0
## Rychlost ve světových souřadnicích (px/s).
var velocity := Vector2.ZERO
## Aktuální rychlost otáčení (rad/s).
var yaw_rate := 0.0
## Vyhlazený volant -1..1 (vstup je digitální, tohle je „fyzický“ rejd).
var steer := 0.0
## 1.0 = plný grip; v driftu klesá, po něm se postupně vrací.
var grip_factor := 1.0
var is_drifting := false
var is_sliding := false
var is_braking := false

# Odvozené hodnoty (počítá CarPhysics.step, čte HUD/kamera/zvuk).
var speed := 0.0
var forward_speed := 0.0
var lateral_speed := 0.0
## Úhel mezi směrem karoserie a směrem pohybu (rad).
var slip_angle := 0.0


func reset(pos: Vector2, heading_rad: float) -> void:
	position = pos
	heading = heading_rad
	velocity = Vector2.ZERO
	yaw_rate = 0.0
	steer = 0.0
	grip_factor = 1.0
	is_drifting = false
	is_sliding = false
	is_braking = false
	speed = 0.0
	forward_speed = 0.0
	lateral_speed = 0.0
	slip_angle = 0.0


func forward() -> Vector2:
	return Vector2.from_angle(heading)


## Pravá strana auta (v Godotu roste Y dolů => +90° je vpravo).
func right() -> Vector2:
	return Vector2.from_angle(heading + PI * 0.5)
