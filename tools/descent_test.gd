extends Node
## Autopilot po středové čáře Frost Run: hlásí náhlé ztráty rychlosti, nárazy do zdi a sloupů
## (godot --headless --path . tools/descent_test.tscn).
var _log_every := 0


func _ready() -> void:
	GameSettings.selected_track = OS.get_environment("TRACK") if OS.get_environment("TRACK") != "" else "frost_run"
	var sb: Node = load("res://scenes/sandbox/physics_sandbox.tscn").instantiate()
	add_child(sb)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var car: Car = sb.car
	var track: SplineTrack = sb.track
	sb._countdown = 0.0
	if OS.get_environment("NITRO") == "0":
		sb._mod = "no_nitro"
	var gs := GDScript.new()
	gs.source_code = "extends CarInput\nvar fn: Callable\nfunc sample():\n\t_frame.clear()\n\tfn.call(_frame)\n\treturn _frame\n"
	gs.reload()
	car.input.set_script(gs)
	var steer_fn := func(f: CarInputFrame) -> void:
		var o := car.get_track_sample().progress
		var look := 350.0 + car.state.speed * 0.35
		var lo := fposmod(o + look, track.get_length())
		var q := track.curve.sample_baked(lo) + track.global_position
		var bias := OS.get_environment("BIAS").to_float()
		if bias != 0.0:
			q += track.curve.sample_baked_with_rotation(lo).y.normalized() * bias
		var want := (q - car.state.position).angle()
		var err := angle_difference(car.state.heading, want)
		f.steer = clampf(err * 2.5, -1.0, 1.0)
	car.input.set("fn", steer_fn)
	car.wall_hit.connect(func(v: float) -> void: print("ZED  o=%.0f v=%.0f" % [car.get_track_sample().progress, v]))
	car.obstacle_hit.connect(func(v: float) -> void: print("SLOUP o=%.0f v=%.0f" % [car.get_track_sample().progress, v]))
	var cam: Camera3D = sb.camera
	print("kamera: ", cam)
	var prev_cam := Vector3.ZERO
	var prev_h := 0.0
	var prev_dh := 0.0
	var vh: Array[float] = []
	var worst := 0.0
	var worst_o := 0.0
	var prev_v := 0.0
	var prev_o := 0.0
	var n := 0
	while car.get_track_sample().progress < track.get_length() - 200.0 and n < 60 * 120:
		car.frozen = false
		await get_tree().physics_frame
		n += 1
		var o := car.get_track_sample().progress
		var v := car.state.speed
		if n > 120 and (prev_v - v > 25.0 or absf(o - prev_o) > 90.0):
			print("SKOK t=%.1f o=%.0f (%.0f %%) v %.0f -> %.0f, do %.0f px  vyska %.1f" % [n / 60.0, o, 100.0 * o / track.get_length(), prev_v, v, o - prev_o, track.get_height(o)])
		var h := track.get_height(o)
		if o > 3500.0 and o < 10500.0:
			var dh := h - prev_h
			if absf(dh - prev_dh) > 0.02:
				print("VYSKA o=%.0f h=%.2f dh=%.3f (pred %.3f)" % [o, h, dh, prev_dh])
			if cam != null and prev_cam != Vector3.ZERO:
				var cd := cam.global_position.distance_to(prev_cam)
				if cd > 3.0:
					print("KAMERA skok o=%.0f %.2f m" % [o, cd])
			if n % 10 == 0 and o > track.bridge_offset - 200.0 and o < track.bridge_offset + 2600.0:
				print("   o=%.0f h=%.2f v=%.0f lat=%.0f steer=%.2f slide=%s yaw=%.2f" % [o, h, v, car.get_track_sample().lateral_distance, car.last_input.steer, car.state.is_sliding, car.state.yaw_rate])
		prev_dh = h - prev_h
		prev_h = h
		if cam != null:
			prev_cam = cam.global_position
		vh.append(v)
		if vh.size() > 30:
			var drop := vh[vh.size() - 31] - v
			if drop > worst and n > 300:
				worst = drop
				worst_o = o
		prev_v = v
		prev_o = o
		if n % 300 == 0:
			print("  t=%.0f o=%.0f v=%.0f lat=%.0f" % [n / 60.0, o, v, car.get_track_sample().lateral_distance])
	print("NEJVETSI ZTRATA RYCHLOSTI za 0.5 s: %.0f px/s u %.0f px (%.0f %%)" % [worst, worst_o, 100.0 * worst_o / track.get_length()])
	print("hotovo t=%.1f o=%.0f / %.0f, most %.0f" % [n / 60.0, car.get_track_sample().progress, track.get_length(), track.bridge_offset])
	get_tree().quit()
