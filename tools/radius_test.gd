extends SceneTree
## Nejmenší poloměr zatáčky a jeho místo na každé trati (godot --headless -s tools/radius_test.gd).
func _initialize() -> void:
	for e in TrackLayouts.CATALOG:
		var t := SplineTrack.new()
		t.layout_id = e["id"]
		t.layout_length = e["length"]
		root.add_child(t)
		await process_frame
		var len := t.get_length()
		var step := 20.0
		var rmin := INF
		var at := 0.0
		var o := step
		var cnt := 0
		var in_c := false
		while o < len - step:
			var a := t.curve.sample_baked(o - step)
			var b := t.curve.sample_baked(o)
			var c := t.curve.sample_baked(o + step)
			var ab := b - a
			var bc := c - b
			var cr := absf(ab.cross(bc))
			var r := INF
			if cr > 0.0001:
				r = (ab.length() * bc.length() * (c - a).length()) / (2.0 * cr)
			if r < rmin:
				rmin = r
				at = o
			# zatáčky: úseky s R < 600 px
			if r < 600.0 and not in_c:
				cnt += 1
				in_c = true
			elif r > 800.0:
				in_c = false
			o += step
		print("%s: délka %.0f, min R %.0f px (%.0f m) v %.0f %%, těsných zatáček (R<60 m): %d" % [e["id"], len, rmin, rmin / 10.0, 100.0 * at / len, cnt])
		t.queue_free()
	quit()
