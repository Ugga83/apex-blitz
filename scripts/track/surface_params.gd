class_name SurfaceParams
extends Resource
## Vlastnosti povrchu. Patří TRATI (ne autu) => víkendový mutátor „Déšť“
## jen podstrčí jinou sadu povrchů, fyzika auta se nemění.

enum Kind { ASPHALT, CURB, GRASS }

@export var kind: Kind = Kind.ASPHALT
@export var display_name := "Asfalt"
## Násobek bočního gripu.
@export_range(0.0, 1.5) var grip_mult := 1.0
## Přídavný lineární odpor (1/s).
@export var drag := 0.0
## Násobek max. rychlosti.
@export_range(0.0, 1.2) var max_speed_mult := 1.0
## Drnčení (haptika, kamera, zvuk).
@export var rumble := false
## Mimo trať (track limits).
@export var off_track := false


static func make(p_kind: Kind, p_name: String, p_grip: float, p_drag: float,
		p_vmax: float, p_rumble: bool, p_off: bool) -> SurfaceParams:
	var s := SurfaceParams.new()
	s.kind = p_kind
	s.display_name = p_name
	s.grip_mult = p_grip
	s.drag = p_drag
	s.max_speed_mult = p_vmax
	s.rumble = p_rumble
	s.off_track = p_off
	return s


static func asphalt() -> SurfaceParams:
	return make(Kind.ASPHALT, "Asfalt", 1.0, 0.0, 1.0, false, false)


static func curb() -> SurfaceParams:
	return make(Kind.CURB, "Obrubník", 0.88, 0.05, 1.0, true, false)


static func grass() -> SurfaceParams:
	return make(Kind.GRASS, "Tráva", 0.55, 0.6, 0.6, false, true)
