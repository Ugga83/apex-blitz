extends SceneTree
## Rozmístění zpomalovačů na týdenních tratích (godot --headless -s tools/slow_test.gd; env SEASONS = počet sezón, výchozí 12).
func _initialize() -> void:
	var seasons := int(OS.get_environment("SEASONS")) if OS.get_environment("SEASONS") != "" else 12
	var bad := 0
	var hist := {}
	for n in range(1, seasons + 1):
		for i in Season.TRACKS:
			var info := TrackLayouts.info(Season.track_id(n, i))
			var t := SplineTrack.new()
			t.layout_id = info["id"]
			t.layout_length = info["length"]
			root.add_child(t)
			await process_frame
			var cnt := t.slow_offsets.size()
			hist[cnt] = int(hist.get(cnt, 0)) + 1
			var total := t.get_length()
			var parts := PackedStringArray()
			for k in cnt:
				var o := t.slow_offsets[k]
				parts.append("%.0f%%%s" % [100.0 * o / total, "K" if t.slow_kind[k] == 0 else "D"])
				if t.slow_half_w[k] > t.half_width - t.curb_width - 1.0 and t.slow_kind[k] < 0:
					bad += 1
				for b in t.boost_offsets:
					if absf(b - o) < t.slow_half_len[k] + SplineTrack.BOOST_HALF_PX + 100.0:
						bad += 1
						print("  PŘEKRYV se zrychlovačem: ", info["id"])
				if o < 1800.0 or o > total - 2000.0:
					bad += 1
					print("  u startu/cíle: ", info["id"])
			if n <= 2 or OS.get_environment("VERBOSE") != "":
				var px := PackedStringArray()
				for k in cnt:
					px.append("%.0f" % t.slow_offsets[k])
				print("%-8s %2d skvrn: %s | px %s" % [info["id"], cnt, " ".join(parts), " ".join(px)])
			t.queue_free()
	print("Počty skvrn na trať: ", hist, " | chyb: ", bad)
	quit(1 if bad > 0 else 0)
