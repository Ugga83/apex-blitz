extends Node
## Snímky závodu v okně (volitelně AT=<offset px>: snímky jen kolem tohoto místa): TRACK=<id> godot --path . tools/shot_test.tscn  -> shots/<id>_N.png
func _ready() -> void:
	var id := OS.get_environment("TRACK")
	GameSettings.selected_track = id
	var sb: Node = load("res://scenes/sandbox/physics_sandbox.tscn").instantiate()
	add_child(sb)
	await get_tree().physics_frame
	var car: Car = sb.car
	var track: SplineTrack = sb.track
	sb._countdown = 0.0
	var gs := GDScript.new()
	gs.source_code = "extends CarInput\nvar fn: Callable\nfunc sample():\n\t_frame.clear()\n\tfn.call(_frame)\n\treturn _frame\n"
	gs.reload()
	car.input.set_script(gs)
	car.input.set("fn", func(f: CarInputFrame) -> void:
		var o := car.get_track_sample().progress
		var q := track.curve.sample_baked(fposmod(o + 350.0 + car.state.speed * 0.35, track.get_length())) + track.global_position
		f.steer = clampf(angle_difference(car.state.heading, (q - car.state.position).angle()) * 2.5, -1.0, 1.0))
	var at := float(OS.get_environment("AT")) if OS.get_environment("AT") != "" else -1.0
	var shots := 0
	var n := 0
	while shots < 8 and n < 60 * 60:
		car.frozen = false
		await get_tree().physics_frame
		n += 1
		var o2 := car.get_track_sample().progress
		var ok := n % 200 == 0 if at < 0.0 else (n % 20 == 0 and o2 > at - 700.0 and o2 < at + 1300.0)
		if ok:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://shots/%s_%d.png" % [id, shots])
			shots += 1
	get_tree().quit()
