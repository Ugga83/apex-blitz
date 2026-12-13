extends SceneTree
## Rozmístění zrychlovačů a klopení na všech tratích (godot --headless -s tools/boost_test.gd).
func _initialize() -> void:
	for info: Dictionary in TrackLayouts.catalog():
		var t := SplineTrack.new()
		t.layout_id = info["id"]
		t.layout_length = info["length"]
		root.add_child(t)
		await process_frame
		var total := t.get_length()
		var mb := 0.0
		var o := 0.0
		while o < total:
			mb = maxf(mb, absf(t.get_bank(o)))
			o += 40.0
		var parts := PackedStringArray()
		for i in t.boost_offsets.size():
			parts.append("%.0f%%%s" % [100.0 * t.boost_offsets[i] / total,
				"" if t.boost_half_w[i] >= t.half_width - t.curb_width - 1.0 else ("L" if t.boost_lat[i] > 0.0 else "R")])
		print("%-14s %5.0f m, zrychlovačů %d: %s | max klopení %.1f°" % [info["id"], total / 10.0,
			t.boost_offsets.size(), " ".join(parts), rad_to_deg(mb)])
		t.queue_free()
	quit()
