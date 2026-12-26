class_name RaceCamera
extends Camera3D
## Chase kamera zpoza monopostu (3D). Drží se za autem, otáčí se s ním
## (v driftu se částečně stáčí do směru pohybu), s rychlostí se oddaluje
## a rozšiřuje zorné pole, při brzdění se přiblíží a „nahlíží“ do zatáčky.
## Kamera je čistě vizuální, simulaci nijak neovlivňuje.
## Svět: 2D px -> 3D metry (10 px = 1 m), 2D (x, y) -> 3D (x, 0, z).

const PX_TO_M := 0.1

@export var target: Car
## 3D model auta (pro pohled z kokpitu); nastaví physics_sandbox.
var model: CarModel3D

@export_group("Pozice")
@export var distance_slow := 8.0
@export var distance_fast := 11.0
@export var height_slow := 3.0
@export var height_fast := 3.6
## Kam se kamera dívá před autem (m).
@export var look_ahead := 7.0
@export var look_height := 0.8
## Posun pohledu do zatáčky podle rychlosti otáčení (m na rad/s).
@export var corner_lead := 2.0

@export_group("Zorné pole")
@export var fov_slow := 68.0
@export var fov_fast := 88.0
@export var brake_fov_in := 4.0
@export var nitro_fov_kick := 7.0

@export_group("Vyhlazení")
@export var yaw_sharpness := 4.0
@export var blend_sharpness := 6.0
@export var fov_sharpness := 3.0
## Kolik se kamera stáčí ze směru karoserie do směru pohybu (0..1) při driftu.
@export_range(0.0, 1.0) var velocity_follow := 0.45

## Náklon horizontu do zatáčky (rad na rad/s rychlosti otáčení).
@export var corner_roll := 0.012

@export_group("Kokpit")
## Oko jezdce v souřadnicích modelu (m, +X vpřed); musí sedět s tools/blender/make_cockpit.py.
@export var cockpit_eye := Vector3(0.2, 1.07, 0.0)
@export var cockpit_fov_slow := 66.0
@export var cockpit_fov_fast := 76.0
## Sklon pohledu dolů (rad), ať je vidět volant, nos a přední kola.
@export var cockpit_tilt := 0.14
## Kolik z náklonu karoserie přebírá horizont (0..1).
@export_range(0.0, 1.0) var cockpit_roll := 0.5
## Otřesy v kokpitu jsou slabší, jinak by se chvěl celý kokpit.
@export var cockpit_shake := 0.35

@export_group("Otřesy")
@export var max_shake := 0.18
@export var shake_decay := 6.0

var _yaw := 0.0
var _lead := 0.0
var _dist := 8.0
var _height := 3.0
var _shake := 0.0
var _nitro_k := 0.0
var _ground := 0.0  # vyhlazená výška vozovky pod autem (m)
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	near = 0.1
	far = 3500.0
	fov = fov_slow
	process_physics_priority = 100  # až po autě
	make_current()


## Přelet před startem řídí physics_sandbox; kamera se pak nepřepíná za auto.
var manual := false


func _physics_process(dt: float) -> void:
	if target == null or manual:
		return
	var s := target.state
	var ratio := target.get_speed_ratio()

	_yaw = lerp_angle(_yaw, _desired_yaw(), _k(yaw_sharpness, dt))
	var want_dist := lerpf(distance_slow, distance_fast, smoothstep(0.0, 1.0, ratio))
	var want_height := lerpf(height_slow, height_fast, smoothstep(0.0, 1.0, ratio))
	_dist = lerpf(_dist, want_dist, _k(blend_sharpness, dt))
	_height = lerpf(_height, want_height, _k(blend_sharpness, dt))

	var cockpit := _in_cockpit()
	var want_fov := lerpf(cockpit_fov_slow if cockpit else fov_slow, cockpit_fov_fast if cockpit else fov_fast,
		smoothstep(0.0, 1.0, ratio))
	if s.is_braking:
		want_fov -= brake_fov_in
	# Nitro: krátké rozšíření záběru (pocit zrychlení).
	_nitro_k = lerpf(_nitro_k, 1.0 if target.last_input.boost and not target.frozen else 0.0, _k(5.0, dt))
	want_fov += nitro_fov_kick * _nitro_k
	fov = lerpf(fov, want_fov, _k(fov_sharpness, dt))

	var trk := target.track as SplineTrack
	if trk != null:
		_ground = lerpf(_ground, trk.get_height(target.get_track_sample().progress) + trk.bank_lift(target.get_track_sample().progress), _k(8.0, dt))
	_lead = lerpf(_lead, clampf(s.yaw_rate, -3.0, 3.0), _k(4.0, dt))
	_place()

	_shake = move_toward(_shake, 0.0, shake_decay * dt * max_shake)
	# Jemné chvění při vysoké rychlosti a nitru (nikdy při stání).
	var rumble := pow(clampf(ratio, 0.0, 1.3), 3.0) * 0.012 + _nitro_k * 0.02
	var shake := (_shake + rumble) * (cockpit_shake if cockpit else 1.0)
	h_offset = _rng.randf_range(-1.0, 1.0) * shake
	v_offset = _rng.randf_range(-1.0, 1.0) * shake


## 0..1 – síla otřesu (náraz, obrubník).
func add_shake(amount: float) -> void:
	_shake = clampf(_shake + amount * max_shake, 0.0, max_shake)


## Okamžité přeskočení za auto (restart) bez dojezdu.
func snap_to_target() -> void:
	if target == null:
		return
	_yaw = target.state.heading
	_dist = distance_slow
	_height = height_slow
	var trk := target.track as SplineTrack
	_ground = (trk.get_height(target.get_track_sample().progress) + trk.bank_lift(target.get_track_sample().progress)) if trk != null else 0.0
	fov = cockpit_fov_slow if _in_cockpit() else fov_slow
	_shake = 0.0
	_nitro_k = 0.0
	h_offset = 0.0
	v_offset = 0.0
	_place()
	reset_physics_interpolation()


## Přepnutí mezi kamerou za autem a kokpitem (bez dojezdu).
func apply_view() -> void:
	if model != null:
		model.set_cockpit(_in_cockpit())
	if not manual:
		snap_to_target()


func _in_cockpit() -> bool:
	return GameSettings.cockpit and model != null


func _place_cockpit() -> void:
	var b := model.global_transform.basis.orthonormalized()
	var fwd := b.x
	var up := Vector3.UP.slerp(b.y, cockpit_roll).normalized()
	var eye := model.global_transform * cockpit_eye
	look_at_from_position(eye, eye + fwd * 10.0 - up * 10.0 * tan(cockpit_tilt), up)


func _desired_yaw() -> float:
	var s := target.state
	# V driftu sleduj částečně směr pohybu, ať je drift vidět z boku.
	# Jen když auto opravdu klouže (plynulý náběh podle skluzu), ne při běžném zatáčení.
	if s.speed > 150.0:
		var w := smoothstep(0.15, 0.5, absf(s.slip_angle))
		return lerp_angle(s.heading, s.velocity.angle(), velocity_follow * w)
	return s.heading


func _place() -> void:
	near = 0.04 if _in_cockpit() else 0.1
	if _in_cockpit():
		_place_cockpit()
		return
	var s := target.state
	var car_pos := Vector3(s.position.x * PX_TO_M, _ground, s.position.y * PX_TO_M)
	var fwd := Vector3(cos(_yaw), 0.0, sin(_yaw))
	var right := Vector3(-sin(_yaw), 0.0, cos(_yaw))
	var cam_pos := car_pos - fwd * _dist + Vector3.UP * _height
	var lead := right * _lead * corner_lead
	var look_at_pos := car_pos + fwd * look_ahead + Vector3.UP * look_height + lead
	look_at_from_position(cam_pos, look_at_pos, Vector3.UP)
	rotate_object_local(Vector3.BACK, -_lead * corner_roll * target.get_speed_ratio())


## Exponenciální vyhlazení nezávislé na dt.
static func _k(sharpness: float, dt: float) -> float:
	return 1.0 - exp(-sharpness * dt)
