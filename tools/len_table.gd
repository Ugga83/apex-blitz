extends SceneTree
## Vypíše délky (px) týdenních tratí sezón 1..400 do server/track_len.js (kontrola času jízdy na serveru).
## godot --headless -s tools/len_table.gd
func _initialize() -> void:
	var vals: PackedStringArray = []
	for n in range(1, 401):
		for i in Season.TRACKS:
			var g := SprintTrackGen.generate(Season.seed_of(n, i), Season.gen_opts(n, i))
			vals.append(str(int(floor(float(g["length"])))) if g["ok"] else "0")
	var f := FileAccess.open("res://server/track_len.js", FileAccess.WRITE)
	f.store_string("// Vygenerováno `godot --headless -s tools/len_table.gd`: délky (px) týdenních tratí sezón 1..400, index (sezóna-1)*7+trať. NEUPRAVOVAT ručně.\nexport const WEEKLY_LEN = [" + ",".join(vals) + "];\n")
	f.close()
	print("hotovo: ", vals.size())
	quit()
