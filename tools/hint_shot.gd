extends Node
## Snímky před zatáčkami (minimapa a tabule): TRACK=<id> [COCKPIT=1] godot --path . tools/hint_shot.tscn -> shots/hint_<id>_N.png
func _ready() -> void:
	var id := OS.get_environment("TRACK")
	GameSettings.selected_track = id
	GameSettings.cockpit = OS.get_environment("COCKPIT") != ""
	GameSettings.minimap = true
	var sb: Node = load("res://scenes/sandbox/physics_sandbox.tscn").instantiate()
	add_child(sb)
	await get_tree().physics_frame
	var car: Car = sb.car
	var track: SplineTrack = sb.track
	sb._countdown = 0.0
	sb.race_hud.countdown = 0.0
	car.input.enabled = false
	var shots := 0
	for c: Dictionary in track.corners:
		var back := float(OS.get_environment("DIST")) if OS.get_environment("DIST") != "" else 130.0
		var o := float(c["from"]) - back * 10.0  # DIST m před zatáčkou
		if o < 600.0:
			continue
		var xf := track.curve.sample_baked_with_rotation(o)
		car.reset_to(Transform2D(xf.get_rotation(), xf.origin + track.global_position))
		sb.view.snap()
		sb.camera.snap_to_target()
		for i in 20:
			car.frozen = true
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://shots/hint_%s_%d.png" % [id, shots])
		shots += 1
		if shots == 4:
			break
	get_tree().quit()
