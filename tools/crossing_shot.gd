extends Node
## Snímky křížení (nadjezd/podjezd) pevnou kamerou zvenku: TRACK=<id> godot --path . tools/crossing_shot.tscn -> shots/cross_N.png
func _ready() -> void:
	var id := OS.get_environment("TRACK") if OS.get_environment("TRACK") != "" else "frost_run"
	GameSettings.selected_track = id
	var sb: Node = load("res://scenes/sandbox/physics_sandbox.tscn").instantiate()
	add_child(sb)
	await get_tree().physics_frame
	var view: WorldView3D = sb.view
	var track: SplineTrack = sb.track
	for n in sb.get_children():
		if n is CanvasLayer:
			n.visible = false
	var bo := track.bridge_offset
	var uo := track.under_offset
	var c: Vector3 = view._at(bo, 0.0, 0.0)
	print("most ", bo, " podjezd ", uo, " bod ", c)
	var cam := Camera3D.new()
	cam.far = 4000.0
	cam.fov = 60.0
	add_child(cam)
	var dir_b: Vector3 = (view._at(bo + 50.0, 0.0, 0.0) - view._at(bo - 50.0, 0.0, 0.0)).normalized()
	var dir_u: Vector3 = (view._at(uo + 50.0, 0.0, 0.0) - view._at(uo - 50.0, 0.0, 0.0)).normalized()
	var side_u := Vector3(-dir_u.z, 0.0, dir_u.x)
	var shots := [
		[c + Vector3(0, 160, 0) - dir_b * 60.0, c],                       # shora (šikmo)
		[c + side_u * 70.0 + Vector3(0, 12, 0), c + Vector3(0, 3, 0)],    # z boku, zblízka
		[c + side_u * 160.0 + Vector3(0, 30, 0), c + Vector3(0, 6, 0)],   # z boku, dál
		[view._at(bo - 260.0, 0.0, 4.5), view._at(bo, 0.0, 6.0)],         # jízda na mostě (výška očí)
		[view._at(uo - 200.0, 0.0, 3.0), view._at(uo, 0.0, 8.0)],         # jízda v podjezdu
		[c + dir_u * 140.0 + Vector3(0, 10, 0), c + Vector3(0, 6, 0)],    # podél osy podjezdu
	]
	var k := 0
	for s in shots:
		cam.global_position = s[0]
		cam.look_at(s[1], Vector3.UP)
		cam.make_current()
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://shots/cross_%d.png" % k)
		k += 1
	get_tree().quit()
