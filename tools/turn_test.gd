extends SceneTree
## Test zatáčky bez brzdění: 2D CarPhysics vs. 3D Vehicle3D (godot --headless -s tools/turn_test.gd).
func _initialize() -> void:
	Engine.physics_ticks_per_second = 60
	var dt := 1.0 / 60.0
	for steer in [1.0]:
		for v0 in [30.0, 50.0, 70.0]:
			_run2d(v0, steer, dt)
			await _run3d(v0, steer, dt)
	quit()

func _frame(steer: float) -> CarInputFrame:
	var f := CarInputFrame.new(); f.steer = steer; return f

func _run2d(v0: float, steer: float, dt: float) -> void:
	var t := CarTuning.new(); var s := CarState.new(); s.reset(Vector2.ZERO, 0.0)
	s.velocity = Vector2(v0 * 10.0, 0.0)
	var surf := SurfaceParams.asphalt()
	var out := ""
	for i in 240:
		CarPhysics.step(s, _frame(steer), surf, t, dt)
		if i % 60 == 59:
			var r := (s.speed / 10.0) / maxf(absf(s.yaw_rate), 0.001)
			out += "  t=%.0f v=%.1f yaw=%.2f R=%.0fm slip=%.2f" % [(i + 1) / 60.0, s.speed / 10.0, s.yaw_rate, r, s.slip_angle]
	print("2D v0=%.0f: %s" % [v0, out])

func _run3d(v0: float, steer: float, dt: float) -> void:
	var veh := Vehicle3D.new(CarTuning.new())
	root.add_child(veh)
	await physics_frame
	var s := CarState.new(); s.reset(Vector2.ZERO, 0.0)
	veh.place(Vector2.ZERO, 0.0)
	veh.body.linear_velocity = veh.body.global_basis.z * v0
	var surf := SurfaceParams.asphalt()
	var out := ""
	for i in 240:
		veh.read_into(s)
		veh.drive(s, _frame(steer), surf, dt)
		await physics_frame
		if i % 60 == 59:
			veh.read_into(s)
			print("   tilt=%.1f deg" % rad_to_deg(veh.body.global_basis.y.angle_to(Vector3.UP)))
			var r := (s.speed / 10.0) / maxf(absf(s.yaw_rate), 0.001)
			out += "  t=%.0f v=%.1f yaw=%.2f R=%.0fm slip=%.2f" % [(i + 1) / 60.0, s.speed / 10.0, s.yaw_rate, r, s.slip_angle]
	print("3D v0=%.0f: %s" % [v0, out])
	veh.queue_free()
