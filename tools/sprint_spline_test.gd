extends SceneTree
func _initialize() -> void:
	var t := SplineTrack.new()
	t.layout_id = "sprint"
	t.sprint_seed = 5
	root.add_child(t)
	await process_frame
	print("nadjezd %.0f, podjezd %.0f, výška nadjezdu %.1f m" % [t.bridge_offset, t.under_offset, t.get_height(t.bridge_offset)])
	print("délka %.0f px, otevřená %s, výška v půlce %.2f m, klopení %.1f°, prvků %d" % [t.get_length(), t.open_track, t.get_height(t.get_length() * 0.5), rad_to_deg(t.get_bank(t.get_length() * 0.5)), t.sprint_features.size()])
	quit()
