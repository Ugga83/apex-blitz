class_name CarPhysics
extends RefCounted
## Analytické kolize auta se zdí tratě a pevnými překážkami (pohyb samotný řeší Vehicle3D).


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
