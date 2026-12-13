extends SceneTree
## Plynulost klopení: největší skok klopení a výšky osy mezi sousedními vzorky (godot --headless -s tools/bank_test.gd).
func _initialize() -> void:
	for id in ["canyon_run", "undersea_run", "neon_run", "frost_run", "orbital_run"]:
		var t := SplineTrack.new()
		t.layout_id = id
		t.layout_length = 24000.0
		root.add_child(t)
		await process_frame
		var worst := 0.0
		var at := 0.0
		var o := 0.0
		var prev := t.get_bank(0.0)
		while o < t.get_length():
			var b := t.get_bank(o)
			if absf(b - prev) > worst:
				worst = absf(b - prev)
				at = o
			prev = b
			o += 8.0
		print("%s: max skok klopení %.2f° na %.0f px (z %.0f)" % [id, rad_to_deg(worst), at, t.get_length()])
	quit()
