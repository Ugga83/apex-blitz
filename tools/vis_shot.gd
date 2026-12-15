extends Node
## SnĂ­mky scenerie pevnou kamerou (start, brĂˇna, checkpoint, tribuna, vodopĂˇd): TRACK=<id> godot --path . tools/vis_shot.tscn -> shots/vis_N.png
func _ready() -> void:
	var id := OS.get_environment("TRACK") if OS.get_environment("TRACK") != "" else "jungle_run"
	GameSettings.selected_track = id
	var sb: Node = load("res://scenes/sandbox/physics_sandbox.tscn").instantiate()
	add_child(sb)
	await get_tree().physics_frame
	var view: WorldView3D = sb.view
	var track: SplineTrack = sb.track
	for n in sb.get_children():
		if n is CanvasLayer:
			n.visible = false
	var cam := Camera3D.new()
	cam.far = 4000.0
	cam.fov = 65.0
	add_child(cam)
	var g := WorldView3D.START_GATE_PX
	var total := track.get_length()
	var shots: Array = [
		[view._p(8, 40.0, 7.0), view._p(20, 0.0, 0.0)],                       # roĹˇt zboku a shora
		[view._p(20, 0.0, 3.5) - Vector3(0, 0, 0), view._at(g, 0.0, 5.0)],   # pohled z roĹˇtu na brĂˇnu
		[view._at(g - 90.0, 60.0, 4.0), view._at(g, 0.0, 5.0)],                # brĂˇna zblĂ­zka
		[view._at(total * 1.0 / 3.0 - 150.0, 40.0, 3.0), view._at(total / 3.0, 0.0, 5.0)],   # checkpoint
		[view._at(total - 120.0, 50.0, 3.0), view._at(total, 0.0, 4.0)],      # cĂ­l
	]
	shots.append([view._at(total - 40.0, 0.0, 2.5), view._at(total + 1200.0, 0.0, 0.0)])  # dojezd za cílem
	for si in mini(2, track.slow_offsets.size()):
		var so: float = track.slow_offsets[si]
		shots.append([view._at(so - 160.0, 0.0, 4.0), view._at(so, 0.0, 0.0)])
	if track.boost_offsets.size() > 0:
		var bo: float = track.boost_offsets[0]
		shots.append([view._at(bo - 160.0, 0.0, 4.0), view._at(bo, 0.0, 0.0)])
	if not view._stand_slots.is_empty():
		var sl: Array = view._stand_slots[0]
		var b: Vector3 = sl[0]
		var nrm: Vector3 = sl[2]
		var sd: float = sl[3]
		shots.append([b - nrm * sd * 24.0 + Vector3(0, 6, 0) + (sl[1] as Vector3) * 14.0, b + Vector3(0, 5, 0)])
	for w: Array in view.waterfall_spots.slice(0, 2):
		var q: Vector3 = w[0]
		var d: Vector3 = w[1]
		shots.append([q + d * 150.0 + Vector3(0, 40, 0), q + Vector3(0, 25, 0)])
		shots.append([q + d * 70.0 + Vector3(0, 10, 0), q + Vector3(0, 30, 0)])
	var k := 0
	for s in shots:
		cam.global_position = s[0]
		cam.look_at(s[1], Vector3.UP)
		cam.make_current()
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://shots/vis_%d.png" % k)
		k += 1
	get_tree().quit()
