class_name CarPhysics
extends RefCounted
## Čistá, deterministická simulace monopostu – model „car steering“
## (KidsCanCode / Godot Recipes): kinematický bicycle model + trakce.
##
## Princip:
##  1) volant se vyhlazuje (digitální palce -> plynulý rejd),
##  2) podélně: plyn s křivkou výkonu, brzda, lineární odpor povrchu,
##  3) geometrie řízení: přední kolo se posune ve směru rejdu, zadní ve
##     směru pohybu; spojnice kol určí nový směr karoserie,
##  4) trakce: rychlost se postupně „přitahuje“ ke směru karoserie.
##     Nízká trakce při vysoké rychlosti = auto kloužě, vysoká = jede jako po kolejích.
##     Drift (brzda + rejd) trakci dočasně sráží.
## Žádný RigidBody2D, stejné vstupy => stejný výsledek (duchové, telemetrie).


static func step(s: CarState, input: CarInputFrame, surface: SurfaceParams, t: CarTuning, dt: float) -> void:
	var fwd := s.forward()
	var v_long := s.velocity.dot(fwd)
	var old_heading := s.heading

	# --- 1) Volant ---------------------------------------------------------
	var target_steer := clampf(input.steer, -1.0, 1.0)
	var returning := is_zero_approx(target_steer) or signf(target_steer) != signf(s.steer)
	var steer_rate := t.steer_out_rate if (returning and not is_zero_approx(s.steer)) else t.steer_in_rate
	steer_rate *= lerpf(1.0, t.steer_high_speed_rate, clampf(s.velocity.length() / t.max_speed, 0.0, 1.0))
	s.steer = move_toward(s.steer, target_steer, steer_rate * dt)

	# --- 2) Drift: brzda + natočený volant + dost rychlosti (hystereze) -----
	if s.is_drifting:
		s.is_drifting = input.brake \
			and absf(s.steer) >= t.drift_steer_threshold * 0.5 \
			and v_long >= t.drift_min_speed * 0.6
	else:
		s.is_drifting = input.brake \
			and absf(s.steer) >= t.drift_steer_threshold \
			and v_long >= t.drift_min_speed
	s.is_braking = input.brake and not s.is_drifting

	if s.is_drifting:
		s.grip_factor = move_toward(s.grip_factor, t.drift_grip, t.drift_grip_drop_rate * dt)
	else:
		s.grip_factor = move_toward(s.grip_factor, 1.0, t.grip_recovery_rate * dt)

	# --- 3) Podélná dynamika -------------------------------------------------
	var vmax := t.max_speed * surface.max_speed_mult
	var throttle := clampf(input.throttle, 0.0, 1.0)
	if s.is_drifting:
		throttle *= t.drift_throttle
	elif s.is_braking:
		throttle = 0.0
	var ratio := clampf(v_long / vmax, 0.0, 1.0) if vmax > 0.0 else 1.0
	var accel := fwd * (t.engine_accel * throttle * (1.0 - pow(ratio, t.power_curve)))
	accel -= s.velocity * (t.rolling_drag + surface.drag)
	s.velocity += accel * dt

	var decel := 0.0
	if s.is_drifting:
		decel = t.drift_scrub
	elif s.is_braking:
		decel = t.brake_decel
	var speed := s.velocity.length()
	if speed > vmax:
		decel += (speed - vmax) * t.overspeed_drag
	# move_toward => brzda nikdy auto nerozjede opačným směrem.
	s.velocity = s.velocity.move_toward(Vector2.ZERO, decel * dt)
	speed = s.velocity.length()

	# --- 4) Geometrie řízení -------------------------------------------------
	var speed_ratio := clampf(speed / t.max_speed, 0.0, 1.0)
	var steer_angle := deg_to_rad(t.max_steer_angle_deg) \
		* lerpf(1.0, t.high_speed_steer_factor, speed_ratio) * s.steer
	var half_base := fwd * (t.wheelbase * 0.5)
	var rear := s.position - half_base
	var front := s.position + half_base
	rear += s.velocity * dt
	front += s.velocity.rotated(steer_angle) * dt
	var new_dir := (front - rear).normalized()

	# --- 5) Trakce: rychlost se přitahuje ke směru karoserie ----------------
	# Plynulý přechod pomalá -> rychlá trakce podle rychlosti.
	var blend := smoothstep(t.slip_speed * 0.7, t.slip_speed * 1.1, speed)
	var rate := lerpf(t.traction_slow, t.traction_fast, blend) * surface.grip_mult * s.grip_factor
	# Srovnání: po uvolnění zatáčky (nebo mimo drift) se směr rychle vrací ke karoserii.
	if not s.is_drifting:
		rate *= lerpf(2.2, 1.0, clampf(absf(s.steer) / 0.5, 0.0, 1.0))
	var k := 1.0 - exp(-rate * dt)
	if speed > 0.001:
		var d := new_dir.dot(s.velocity / speed)
		if d > 0.0:
			s.velocity = s.velocity.lerp(new_dir * speed, k)
		else:
			# Couvání: rovnou ve směru karoserie, s omezením rychlosti.
			s.velocity = -new_dir * minf(speed, t.max_reverse_speed)
	s.heading = new_dir.angle()
	# Vyhlazeno: heading se mění skokově s volantem, kamera/HUD čtou jen plynulou hodnotu.
	s.yaw_rate = lerpf(s.yaw_rate, angle_difference(old_heading, s.heading) / dt, 1.0 - exp(-10.0 * dt))

	# --- 6) Integrace a odvozené hodnoty -------------------------------------
	s.position += s.velocity * dt
	fwd = s.forward()
	s.speed = s.velocity.length()
	s.forward_speed = s.velocity.dot(fwd)
	s.lateral_speed = s.velocity.dot(s.right())
	s.slip_angle = atan2(s.lateral_speed, absf(s.forward_speed)) if s.speed > 30.0 else 0.0
	s.is_sliding = s.is_drifting or absf(s.lateral_speed) > t.slide_threshold


## Kruhové překážky (sloupy): vytlačí auto ven a odrazí rychlost. Vrací sílu nárazu.
static func resolve_obstacles(s: CarState, pos: PackedVector2Array, rad: PackedFloat32Array,
		t: CarTuning) -> float:
	var worst := 0.0
	for i in pos.size():
		var d := s.position - pos[i]
		var min_d := rad[i] + t.car_radius
		var dist := d.length()
		if dist >= min_d:
			continue
		var n := d / dist if dist > 0.001 else Vector2.RIGHT
		s.position = pos[i] + n * min_d
		var vn := s.velocity.dot(n)
		if vn >= 0.0:
			continue
		var tangential := s.velocity - n * vn
		s.velocity = tangential * t.wall_tangent_keep - n * vn * t.wall_restitution
		s.yaw_rate *= 0.3
		s.grip_factor = minf(s.grip_factor, 0.7)
		if s.velocity.length() > 50.0:
			s.heading = lerp_angle(s.heading, s.velocity.angle(), t.wall_align)
		s.speed = s.velocity.length()
		worst = maxf(worst, -vn)
	return worst


## Analytická kolize se zdí podél trati (bez fyzikálního enginu).
## Vrací normálovou rychlost nárazu (px/s), 0 = žádný náraz.
static func resolve_wall(s: CarState, sample: TrackSample, t: CarTuning) -> float:
	var penetration := sample.lateral_distance + t.car_radius - sample.wall_distance
	if penetration <= 0.0:
		return 0.0
	var n := sample.outward  # směr ven ze středu trati = do zdi
	s.position -= n * penetration
	var vn := s.velocity.dot(n)
	if vn <= 0.0:
		return 0.0  # už se od zdi vzdaluje
	var tangential := s.velocity - n * vn
	s.velocity = tangential * t.wall_tangent_keep - n * vn * t.wall_restitution
	s.yaw_rate *= 0.3
	s.grip_factor = minf(s.grip_factor, 0.7)
	# Srovnání podél zdi – auto se „neodrazí čumákem zpět do zdi“.
	if s.velocity.length() > 50.0:
		s.heading = lerp_angle(s.heading, s.velocity.angle(), t.wall_align)
	s.speed = s.velocity.length()
	return vn
