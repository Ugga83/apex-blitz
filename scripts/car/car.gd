class_name Car
extends Node2D
## Uzel monopostu – „lepidlo“ mezi vstupem, čistou fyzikou (CarPhysics),
## tratí (TrackSurfaceProvider) a zbytkem hry (signály pro haptiku, kameru,
## zvuk, skidmarks, časomíru). Sám nic nekreslí ani nevibruje.
##
## Pevný krok: veškerá simulace běží jen v _physics_process s konstantním dt
## (1 / physics_ticks_per_second = 60 Hz). Vykreslování na 90/120 Hz displeji
## vyhlazuje physics interpolation (zapnuto v project.godot).

signal surface_changed(previous: SurfaceParams, current: SurfaceParams)
## Periodicky při jízdě po obrubníku; intensity 0..1 podle rychlosti.
signal rumble(intensity: float)
signal wall_hit(impact_speed: float)
signal obstacle_hit(impact_speed: float)

## Pevné překážky (sloupy bran) v pixelech světa: středy a poloměry.
var obstacle_pos := PackedVector2Array()
var obstacle_radius := PackedFloat32Array()
signal drift_started
signal drift_ended(duration: float)
## Celé auto mimo trať (za obrubníkem) – podklad pro track limits a „čistou“ zatáčku (DRS).
signal track_limits_exceeded
signal track_limits_recovered

@export var tuning: CarTuning
@export var track: TrackSurfaceProvider:
	set(value):
		track = value
		if is_node_ready():
			_refresh_sample()

## Zmrazí simulaci (odpočet startu, pauza, cílová čára).
var frozen := false
var state := CarState.new()
## Vstup posledního tiku – pro telemetrii a záznam duchů (Fáze 2).
var last_input := CarInputFrame.new()
var is_off_track := false

@onready var input: CarInput = $CarInput
@onready var visual: CarVisual = $CarVisual

## Zkušební 3D fyzika (VehicleBody3D); null = běžná 2D fyzika. Volí se v Nastavení.
var vehicle3d: Vehicle3D
var _sample := TrackSample.new()
var _fallback_surface := SurfaceParams.asphalt()
var _drift_time := 0.0
var _rumble_timer := 0.0

const REAR_WHEEL_OFFSETS: Array[Vector2] = [Vector2(-16, -13), Vector2(-16, 13)]


func _ready() -> void:
	if tuning == null:
		tuning = CarTuning.new()
	if GameSettings.physics_mode == GameSettings.PHYSICS_VEHICLE3D:
		vehicle3d = Vehicle3D.new(tuning)
		add_child(vehicle3d)
	state.reset(global_position, global_rotation)
	if vehicle3d:
		vehicle3d.place(global_position, global_rotation)
	_refresh_sample()


func _physics_process(_delta: float) -> void:
	if vehicle3d:
		vehicle3d.set_frozen(frozen)
	if frozen:
		return
	# Konstantní dt nezávisle na time_scale/lagu => reprodukovatelné kolo.
	var dt := 1.0 / float(Engine.physics_ticks_per_second)

	var frame := input.sample()
	last_input.steer = frame.steer
	last_input.brake = frame.brake
	last_input.boost = frame.boost
	last_input.throttle = frame.throttle

	var prev_surface := _current_surface()
	var was_drifting := state.is_drifting

	if vehicle3d:
		vehicle3d.read_into(state)  # stav přepočítalo 3D těleso v minulém kroku
	else:
		CarPhysics.step(state, frame, prev_surface, tuning, dt)

	if track != null:
		var pos_before := state.position
		_refresh_sample()
		var impact := CarPhysics.resolve_wall(state, _sample, tuning)
		if impact >= tuning.wall_hit_min_speed:
			wall_hit.emit(impact)
		var hit := CarPhysics.resolve_obstacles(state, obstacle_pos, obstacle_radius, tuning)
		if hit >= tuning.wall_hit_min_speed:
			obstacle_hit.emit(hit)
		if vehicle3d and (impact > 0.0 or hit > 0.0 or state.position != pos_before):
			vehicle3d.write_from(state)  # zeď a sloupy zůstávají analytické i ve 3D
	var surface := _current_surface()
	if vehicle3d:
		vehicle3d.drive(state, frame, surface, dt)

	# --- Události pro zbytek hry -------------------------------------------
	if surface != prev_surface:
		surface_changed.emit(prev_surface, surface)
		_rumble_timer = 0.0

	if surface.rumble and state.speed > 80.0:
		_rumble_timer -= dt
		if _rumble_timer <= 0.0:
			var intensity := clampf(state.speed / tuning.max_speed, 0.0, 1.0)
			rumble.emit(intensity)
			_rumble_timer = lerpf(0.14, 0.06, intensity)

	if state.is_drifting:
		_drift_time += dt
		if not was_drifting:
			drift_started.emit()
	elif was_drifting:
		drift_ended.emit(_drift_time)
		_drift_time = 0.0

	if track != null:
		var off := _sample.lateral_distance - tuning.car_radius * 0.5 > _sample.half_width
		if off != is_off_track:
			is_off_track = off
			if off:
				track_limits_exceeded.emit()
			else:
				track_limits_recovered.emit()

	_apply_transform()


## Okamžitý restart (< 1 tik): žádné načítání scény, jen reset stavu.
func reset_to(xf: Transform2D) -> void:
	state.reset(xf.origin, xf.get_rotation())
	if vehicle3d:
		vehicle3d.place(xf.origin, xf.get_rotation())
		vehicle3d.set_frozen(frozen)
	_drift_time = 0.0
	_rumble_timer = 0.0
	is_off_track = false
	_apply_transform()
	# Bez tohohle by interpolace „proletěla“ autem přes celou mapu.
	reset_physics_interpolation()
	_refresh_sample()


## Přidá tah vpřed (nitro) v px/s² – ve 3D jako síla na těleso, ve 2D přímo do rychlosti.
func boost_push(accel_px: float, dt: float) -> void:
	if vehicle3d:
		vehicle3d.push(accel_px)
	else:
		state.velocity += state.forward() * accel_px * dt


func get_speed_kmh() -> float:
	return state.speed * 0.36  # 10 px = 1 m


func get_speed_ratio() -> float:
	return clampf(state.speed / tuning.max_speed, 0.0, 1.0)


func get_surface() -> SurfaceParams:
	return _current_surface()


func get_track_sample() -> TrackSample:
	return _sample


## Světové pozice zadních kol – pro skidmarks.
func get_rear_wheel_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var xf := Transform2D(state.heading, state.position)
	for o in REAR_WHEEL_OFFSETS:
		out.append(xf * o)
	return out


func _current_surface() -> SurfaceParams:
	if track != null and _sample.surface != null:
		return _sample.surface
	return _fallback_surface


func _refresh_sample() -> void:
	if track != null:
		track.sample(state.position, _sample)


func _apply_transform() -> void:
	global_position = state.position
	global_rotation = state.heading
	if visual:
		visual.set_steer(state.steer * deg_to_rad(tuning.max_steer_angle_deg))
