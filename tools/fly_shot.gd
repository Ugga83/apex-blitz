extends Node
## Snímky přeletu tratí před startem: TRACK=<id> godot --path . tools/fly_shot.tscn -> shots/fly_N.png
func _ready() -> void:
	var id := OS.get_environment("TRACK") if OS.get_environment("TRACK") != "" else "w1_0"
	GameSettings.selected_track = id
	var sb: Node = load("res://scenes/sandbox/physics_sandbox.tscn").instantiate()
	add_child(sb)
	await get_tree().physics_frame
	sb._start_flyover()
	var marks := [0.1, 1.0, 2.5, 4.0, 5.5, 6.7]
	var n := 0
	while sb._fly_t >= 0.0 and n < marks.size():
		await get_tree().physics_frame
		await get_tree().process_frame
		if sb._fly_t >= marks[n]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://shots/fly_%d.png" % n)
			n += 1
	get_tree().quit()
