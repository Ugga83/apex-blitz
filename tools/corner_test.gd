extends SceneTree
## Zatáčky pro upozornění na všech tratích (godot --headless -s tools/corner_test.gd).
func _initialize() -> void:
	var infos: Array = TrackLayouts.weekly() + TrackLayouts.classic()
	for info: Dictionary in infos:
		var t := SplineTrack.new()
		t.layout_id = info["id"]
		t.layout_length = info["length"]
		root.add_child(t)
		await process_frame
		var parts := PackedStringArray()
		for c: Dictionary in t.corners:
			parts.append("%.0f%s%d" % [c["from"] / 10.0, "P" if c["dir"] > 0 else "L", c["level"]])
		print("%-14s %5.0f m, zatáček %d: %s" % [info["id"], t.get_length() / 10.0, t.corners.size(), " ".join(parts)])
		t.queue_free()
	quit()
