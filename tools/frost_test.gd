extends SceneTree
## Kontrola půdorysu Frost Run: délka, křížení a plynulost `progress` při jízdě po středové čáře
## (godot --headless -s tools/frost_test.gd).
func _initialize() -> void:
	var t := SplineTrack.new()
	t.layout_id = "frost_run"
	t.layout_length = 24000.0
	root.add_child(t)
	await process_frame
	var len := t.get_length()
	print("délka %.0f px, most %.0f (%.0f %%), spodek %.0f (%.0f %%), otevřená: %s" % [len, t.bridge_offset,
		100.0 * t.bridge_offset / len, t.under_offset, 100.0 * t.under_offset / len, t.open_track])
	var s := TrackSample.new()
	var bad := 0
	var o := 0.0
	var max_off := 0.0
	while o < len - 5.0:
		var p := t.curve.sample_baked(o)
		var prev := s.progress
		t.sample(p + t.global_position, s)
		if o > 0.0 and absf(s.progress - o) > 40.0:
			bad += 1
			if bad < 6:
				print("  skok: čekáno %.0f, dostal %.0f" % [o, s.progress])
		max_off = maxf(max_off, absf(s.progress - o))
		o += 20.0
	print("špatných vzorků: %d, největší odchylka %.0f px" % [bad, max_off])
	print("výška na mostě %.1f m, pod mostem %.1f m" % [t.get_height(t.bridge_offset), t.get_height(t.under_offset)])
	quit()
