class_name Vehicle3D
extends Node3D
## ZKUŠEBNÍ 3D fyzika auta na VehicleBody3D (jako druhá možnost vedle 2D CarPhysics).
##
## Zapíná se v Nastavení (GameSettings.physics_mode = 1). Auto jede na neviditelné nekonečné
## rovině (výšky mostu a sklon vozovky kreslí jen model), zeď tratě a sloupy brány zůstávají
## analytické: Car po každém tiku přepíše CarState z těla (read_into), vyřeší CarPhysics.resolve_wall
## a opravenou polohu / rychlost / natočení vrátí do těla (write_from).
## Náhrada ovládání dvěma palci: plyn automaticky, oba palce = brzda, brzda + zatáčení = drift
## (zadní kola ztratí grip, jako ruční brzda). Nic z této fyziky se neposílá na server.
##
## Jednotky: 3D svět v metrech (10 px = 1 m), vpřed je +Z těla (tak jede VehicleBody3D při kladné síle motoru).

const PX_TO_M := 0.1

# --- Karoserie a podvozek ---------------------------------------------------------------
const MASS := 650.0
const WHEEL_RADIUS := 0.34
const WHEELBASE := 2.85
## Moment setrvačnosti kolem svislé osy (kg·m²) pro asistenta driftu.
const YAW_INERTIA := 1150.0
const HALF_TRACK := 0.95
## Těžiště nízko => auto se při zatáčení nepřevrací.
const COM_Y := -0.25
const SUSP_REST := 0.12
const SUSP_TRAVEL := 0.2
const SUSP_STIFFNESS := 70.0
const SUSP_MAX_FORCE := 40000.0
const DAMP_COMPRESSION := 1.0
const DAMP_RELAXATION := 1.3
const ROLL_INFLUENCE := 0.02

# --- Grip ------------------------------------------------------------------------------------
const GRIP_FRONT := 10.0
const GRIP_REAR := 10.8
## Zadní kola při driftu (násobek gripu).
const DRIFT_REAR_GRIP := 0.6
## Přítlak: F = k·v² (N, v v m/s). Při 80 m/s ≈ 1,6× tíha auta.
const DOWNFORCE := 1.5
## Max. boční zrychlení, na které omezovač rejdu dovolí zatáčet (m/s²).
const LATERAL_LIMIT := 150.0
const DRIFT_LATERAL_BONUS := 1.3
## Brzdná síla (jednotky VehicleBody3D.brake).
## Cílový úhel smyku při driftu (rad) a síla asistenta, který smyk drží v mezích (rad/s² na rad).
const DRIFT_SLIP_TARGET := 0.3
const DRIFT_ASSIST := 90.0
const DRIFT_ASSIST_DAMP := 14.0
const BRAKE_FORCE := 80.0

var body: VehicleBody3D
var wheels: Array[VehicleWheel3D] = []
var tuning: CarTuning

var _steer_angle := 0.0
var _grip_drift := 1.0
## Násobek gripu kol a omezovače rejdu (modifikátor „Kluzký asfalt“ denní výzvy).
var grip_scale := 1.0
## Zpomalovače na trati (řídí physics_sandbox): násobek gripu a navíc odpor (1/s).
var hazard_grip := 1.0
var hazard_drag := 0.0
var _frozen := false
var _spawn_y := 0.5


func _init(p_tuning: CarTuning = null) -> void:
	tuning = p_tuning if p_tuning != null else CarTuning.new()


func _ready() -> void:
	_build()


func _build() -> void:
	# Nekonečná rovina jako zem (výšku mostu a sklony řeší jen vykreslení).
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(floor_shape)
	var pm := PhysicsMaterial.new()
	pm.friction = 1.0
	floor_body.physics_material_override = pm
	add_child(floor_body)

	body = VehicleBody3D.new()
	body.mass = MASS
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0.0, COM_Y, 0.0)
	body.can_sleep = false
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = 0.6
	body.continuous_cd = true
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 0.35, 4.2)
	shape.shape = box
	shape.position = Vector3(0.0, 0.05, 0.0)
	body.add_child(shape)
	add_child(body)

	for i in 4:
		var front := i < 2
		var left := i % 2 == 0
		var w := VehicleWheel3D.new()
		w.position = Vector3(-HALF_TRACK if left else HALF_TRACK, 0.0,
			WHEELBASE * 0.5 if front else -WHEELBASE * 0.5)
		w.wheel_radius = WHEEL_RADIUS
		w.wheel_rest_length = SUSP_REST
		w.suspension_travel = SUSP_TRAVEL
		w.suspension_stiffness = SUSP_STIFFNESS
		w.suspension_max_force = SUSP_MAX_FORCE
		w.damping_compression = DAMP_COMPRESSION
		w.damping_relaxation = DAMP_RELAXATION
		w.wheel_roll_influence = ROLL_INFLUENCE
		w.wheel_friction_slip = GRIP_FRONT if front else GRIP_REAR
		w.use_as_steering = front
		w.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		body.add_child(w)
		wheels.append(w)
	place(Vector2.ZERO, 0.0)


## Okamžité postavení auta (start, restart): poloha v px, natočení jako CarState.heading.
func place(pos_px: Vector2, heading: float) -> void:
	if body == null:
		return
	body.freeze = false
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.global_transform = Transform3D(_basis_for(heading), Vector3(pos_px.x * PX_TO_M, _spawn_y, pos_px.y * PX_TO_M))
	body.engine_force = 0.0
	body.brake = 0.0
	body.steering = 0.0
	_steer_angle = 0.0
	_steer_state = 0.0
	_grip_drift = 1.0
	if _frozen:
		body.freeze = true


func set_frozen(f: bool) -> void:
	if f == _frozen or body == null:
		return
	_frozen = f
	if f:
		body.engine_force = 0.0
		body.brake = BRAKE_FORCE
	body.freeze = f
	if not f:
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO


## Natočení těla pro 2D úhel (heading 0 = +X): přední směr -Z těla míří na (cos, sin) v rovině XZ.
static func _basis_for(heading: float) -> Basis:
	# Basis(UP, φ) otočí +Z na (sin φ, 0, cos φ); chceme (cos h, 0, sin h) => φ = PI/2 - h.
	return Basis(Vector3.UP, PI * 0.5 - heading)


## Zkopíruje stav těla do CarState (poloha, natočení, rychlosti, skluz).
func read_into(s: CarState) -> void:
	var p := body.global_position
	s.position = Vector2(p.x, p.z) / PX_TO_M
	var fwd3 := body.global_basis.z
	var fwd := Vector2(fwd3.x, fwd3.z)
	if fwd.length_squared() > 0.0001:
		s.heading = fwd.angle()
	var v := body.linear_velocity
	s.velocity = Vector2(v.x, v.z) / PX_TO_M
	s.yaw_rate = -body.angular_velocity.y
	s.steer = _steer_state
	s.speed = s.velocity.length()
	s.forward_speed = s.velocity.dot(s.forward())
	s.lateral_speed = s.velocity.dot(s.right())
	s.slip_angle = atan2(s.lateral_speed, absf(s.forward_speed)) if s.speed > 30.0 else 0.0
	s.is_sliding = s.is_drifting or absf(s.lateral_speed) > tuning.slide_threshold
	s.grip_factor = _grip_drift


## Vrátí opravy po kolizi (zeď, sloupy) z CarState zpět do těla.
func write_from(s: CarState) -> void:
	var p := body.global_position
	var old_h := body.global_basis.z
	var old_heading := Vector2(old_h.x, old_h.z).angle()
	var dh := angle_difference(old_heading, s.heading)
	var pos := Vector3(s.position.x * PX_TO_M, p.y, s.position.y * PX_TO_M)
	var b := body.global_basis
	if absf(dh) > 0.0001:
		b = Basis(Vector3.UP, -dh) * b
	body.global_transform = Transform3D(b, pos)
	var lv := body.linear_velocity
	body.linear_velocity = Vector3(s.velocity.x * PX_TO_M, lv.y, s.velocity.y * PX_TO_M)
	body.angular_velocity.y *= 0.3


func _wheels_on_ground() -> int:
	var n := 0
	for w in wheels:
		if w.is_in_contact():
			n += 1
	return n


## Přidá tah vpřed (nitro) v px/s².
func push(accel_px: float) -> void:
	if body == null or _frozen:
		return
	var f := body.global_basis.z
	f.y = 0.0
	body.apply_central_force(f.normalized() * MASS * accel_px * PX_TO_M)


## Vyhlazený volant -1..1 (pro model a HUD); plní se v drive().
var _steer_state := 0.0


## Nastaví ovládání těla pro další fyzikální krok podle vstupu a povrchu.
func drive(s: CarState, input: CarInputFrame, surface: SurfaceParams, dt: float) -> void:
	var t := tuning
	var v := s.speed * PX_TO_M  # m/s
	var vf := s.forward_speed * PX_TO_M
	var vmax := t.max_speed * PX_TO_M * surface.max_speed_mult

	# --- Volant (stejné vyhlazení jako ve 2D) ---
	var target := clampf(input.steer, -1.0, 1.0)
	var returning := is_zero_approx(target) or signf(target) != signf(_steer_state)
	var rate := t.steer_out_rate if (returning and not is_zero_approx(_steer_state)) else t.steer_in_rate
	rate *= lerpf(1.0, t.steer_high_speed_rate, clampf(v / (t.max_speed * PX_TO_M), 0.0, 1.0))
	_steer_state = move_toward(_steer_state, target, rate * dt)

	# --- Drift: brzda + natočený volant + rychlost (hystereze jako ve 2D) ---
	if s.is_drifting:
		s.is_drifting = input.brake and absf(_steer_state) >= t.drift_steer_threshold * 0.5 \
			and s.forward_speed >= t.drift_min_speed * 0.6
	else:
		s.is_drifting = input.brake and absf(_steer_state) >= t.drift_steer_threshold \
			and s.forward_speed >= t.drift_min_speed
	s.is_braking = input.brake and not s.is_drifting
	_grip_drift = move_toward(_grip_drift, DRIFT_REAR_GRIP if s.is_drifting else 1.0,
		(t.drift_grip_drop_rate if s.is_drifting else t.grip_recovery_rate) * dt)

	# --- Rejd: omezovač podle boční síly, aby auto nepodtáčelo do zdi ani se netočilo ---
	var max_ang := deg_to_rad(t.max_steer_angle_deg)
	var lat := LATERAL_LIMIT * surface.grip_mult * grip_scale * hazard_grip * (DRIFT_LATERAL_BONUS if s.is_drifting else 1.0)
	var lim := atan(WHEELBASE * lat / maxf(v * v, 1.0))
	_steer_angle = minf(max_ang, lim) * _steer_state
	body.steering = -_steer_angle  # + = doleva v Godotu, náš volant + = doprava

	# --- Grip kol podle povrchu a driftu ---
	for i in 4:
		var front := i < 2
		wheels[i].wheel_friction_slip = (GRIP_FRONT if front else GRIP_REAR * _grip_drift) * surface.grip_mult * grip_scale * hazard_grip

	# --- Motor a brzdy ---
	var ratio := clampf(vf / vmax, 0.0, 1.0) if vmax > 0.0 else 1.0
	var throttle := clampf(input.throttle, 0.0, 1.0)
	if s.is_drifting:
		throttle *= t.drift_throttle
	elif s.is_braking:
		throttle = 0.0
	var thrust := t.engine_accel * PX_TO_M * MASS * throttle * (1.0 - pow(ratio, t.power_curve))
	# Tah jako síla v těžišti: zrychlení a strop rychlosti jsou přesně dané CarTuning (jako ve 2D),
	# kola řeší jen boční grip. Přes engine_force by VehicleBody3D dodal nepředvídatelný zlomek síly.
	body.engine_force = 0.0
	if _wheels_on_ground() > 0:
		var f := body.global_basis.z
		f.y = 0.0
		body.apply_central_force(f.normalized() * thrust)
	if s.is_braking:
		body.brake = BRAKE_FORCE
	elif s.is_drifting:
		body.brake = 0.0  # tření smyku brzdí samo; drift má zůstat rychlý
	else:
		body.brake = 0.0

	# --- Asistent driftu: drží úhel smyku kolem cíle, aby se auto nezatočilo ---
	if s.is_drifting and v > 8.0:
		var want := -signf(_steer_state) * DRIFT_SLIP_TARGET
		var alpha := DRIFT_ASSIST * (s.slip_angle - want) - DRIFT_ASSIST_DAMP * s.yaw_rate
		# alpha je zrychlení natočení (nos vpravo = +); moment kolem Y má opačné znaménko.
		body.apply_torque(Vector3.UP * -alpha * YAW_INERTIA)

	# --- Odpor, strop rychlosti a přítlak ---
	var vel3 := Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z)
	var drag := (t.rolling_drag + surface.drag + hazard_drag) * MASS
	if v > vmax:
		drag += (v - vmax) / maxf(v, 0.1) * t.overspeed_drag * MASS
	body.apply_central_force(-vel3 * drag)
	body.apply_central_force(Vector3.DOWN * DOWNFORCE * v * v)
