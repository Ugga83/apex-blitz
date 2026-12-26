extends Node
## Snímky z kokpitu (bez uložení nastavení): TRACK=<id> godot --path . tools/cockpit_shot.tscn -> shots/cockpit_<id>_N.png
func _ready() -> void:
	var id := OS.get_environment("TRACK")
	GameSettings.selected_track = id
	GameSettings.cockpit = true
	var sb: Node = load("res://scenes/sandbox/physics_sandbox.tscn").instantiate()
	add_child(sb)
	await get_tree().physics_frame
	var car: Car = sb.car
	var track: SplineTrack = sb.track
	sb._countdown = 0.0
	if OS.get_environment("EYE") != "":
		var v := OS.get_environment("EYE").split_floats(",")
		sb.camera.cockpit_eye = Vector3(v[0], v[1], 0.0)
		sb.camera.cockpit_tilt = v[2]
	var gs := GDScript.new()
	gs.source_code = "extends CarInput\nvar fn: Callable\nfunc sample():\n\t_frame.clear()\n\tfn.call(_frame)\n\treturn _frame\n"
	gs.reload()
	car.input.set_script(gs)
	car.input.set("fn", func(f: CarInputFrame) -> void:
		var o := car.get_track_sample().progress
		var q := track.curve.sample_baked(fposmod(o + 350.0 + car.state.speed * 0.35, track.get_length())) + track.global_position
		f.steer = clampf(angle_difference(car.state.heading, (q - car.state.position).angle()) * 2.5, -1.0, 1.0))
	if OS.get_environment("WHEEL") != "":
		var w := OS.get_environment("WHEEL").split_floats(",")
		var mount: Node3D = sb.view.car_model._steering_wheel.get_parent()
		mount.position = Vector3(w[0], w[1], 0.0)
	var shots := 0
	var n := 0
	while shots < 5 and n < 60 * 60:
		car.frozen = false
		await get_tree().physics_frame
		n += 1
		if n % 150 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://shots/cockpit_%s%s_%d.png" % [id, OS.get_environment("TAG"), shots])
			shots += 1
	get_tree().quit()
