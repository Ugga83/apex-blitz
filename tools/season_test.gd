extends SceneTree
## Ověří týdenní tratě (godot --headless -s tools/season_test.gd): všechny seedy sezón 1..N dají platnou trať,
## témata v týdnu jsou různá a existují ve WorldView3D.THEMES, poměr typů tratí sedí (od Season.MIX_FROM
## 2× flow, 2× technical, 2× sweep, 1× loop, od Season.TECH_FROM
## 4× technical a 3× loop; a generátor opravdu vrátil požadovaný typ), id se parsují.
## Vypíše rozsah délek (pro server: WEEKLY_MIN_LEN).
func _initialize() -> void:
	var bad := 0
	var lmin := INF
	var lmax := 0.0
	var tmin := INF
	var tmax := 0.0
	var seasons := int(OS.get_environment("SEASONS")) if OS.get_environment("SEASONS") != "" else 150
	var fallbacks := 0
	# WorldView3D se v režimu -s nezkompiluje (autoloady), proto klíče témat čteme z textu skriptu.
	var wv := FileAccess.get_file_as_string("res://scripts/view3d/world_view_3d.gd")
	for t: Dictionary in Season.THEMES:
		if not wv.contains("\"%s\": {\n" % t["id"]):
			bad += 1
			print("TÉMA BEZ VZHLEDU ", t["id"])
	for n in range(1, seasons + 1):
		var themes := {}
		var types := {}
		if Season.themes_for(n).size() < Season.TRACKS:
			bad += 1
			print("MÁLO TÉMAT ", n)
		for i in Season.TRACKS:
			var id := Season.track_id(n, i)
			var w := Season.parse(id)
			if w.is_empty() or int(w["season"]) != n or int(w["index"]) != i:
				bad += 1
				print("PARSE ", id)
			themes[Season.theme_of(n, i)] = true
			var g := SprintTrackGen.generate(Season.seed_of(n, i), Season.gen_opts(n, i))
			if not g["ok"]:
				bad += 1
				print("SEED SELHAL ", id)
				continue
			var want := Season.archetype_of(n, i)
			if want != "" and g["archetype"] != want:
				fallbacks += 1
				print("TYP ", id, " chtěl ", want, " dostal ", g["archetype"])
			types[g["archetype"]] = int(types.get(g["archetype"], 0)) + 1
			lmin = minf(lmin, g["length"])
			lmax = maxf(lmax, g["length"])
			tmin = minf(tmin, g["time"])
			tmax = maxf(tmax, g["time"])
		if themes.size() != Season.TRACKS:
			bad += 1
			print("TEMATA ", n)
		var mix: Dictionary = {"technical": 4, "loop": 3} if n >= Season.TECH_FROM else {"flow": 2, "technical": 2, "sweep": 2, "loop": 1}
		if n >= Season.MIX_FROM and types.keys().any(func(k: String) -> bool: return types[k] != mix.get(k, 0)):
			bad += 1
			print("POMĚR TYPŮ ", n, " ", types)
	print("sezón %d, chyb %d, typ nahrazen %d, délka %.0f–%.0f px, čas %.1f–%.1f s" % [seasons, bad, fallbacks, lmin, lmax, tmin, tmax])
	print("sezóna dnes: ", Season.number(), " klíč ", Season.key(Season.number()), " zbývá ", Season.left_text())
	quit(1 if bad > 0 or fallbacks > 0 else 0)
