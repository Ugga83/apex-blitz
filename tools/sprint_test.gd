extends SceneTree
## Ověří generátor sprintových tratí na mnoha seedech (godot --headless -s tools/sprint_test.gd).
func _initialize() -> void:
	var fails := 0
	var tmin := INF
	var tmax := 0.0
	var rmin_all := INF
	var gmax := 0.0
	var feats := {"bridge": 0, "tunnel": 0, "hill": 0}
	var sigs := {}
	var arch := {}
	var cross := 0
	var n := 200
	for s in n:
		var g := SprintTrackGen.generate(s)
		if not g["ok"]:
			fails += 1
			continue
		var c := SplineTrack.build_curve(g["points"], 0.18, 8.0, false)
		var t: float = g["time"]
		tmin = minf(tmin, t)
		tmax = maxf(tmax, t)
		rmin_all = minf(rmin_all, g["min_radius"])
		var h: PackedFloat32Array = g["heights"]
		for i in range(1, h.size()):
			gmax = maxf(gmax, absf(h[i] - h[i - 1]) / (SprintTrackGen.HSTEP / 10.0))
		for f in g["features"]:
			feats[f["type"]] += 1
		sigs[int(c.get_baked_length())] = true
		arch[g["archetype"]] = arch.get(g["archetype"], 0) + 1
		if not g["crossing"].is_empty():
			cross += 1
	print("seedů %d, selhalo %d, unikátních délek %d" % [n, fails, sigs.size()])
	print("čas %.1f–%.1f s, min R %.0f m, max sklon %.1f %%" % [tmin, tmax, rmin_all / 10.0, gmax * 100.0])
	print("prvky: ", feats, " archetypy: ", arch, " křížení: ", cross)
	quit()
