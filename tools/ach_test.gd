extends Node
## Test úspěchů a panelů přátel: `godot --headless --path . tools/ach_test.tscn` (nic nezapisuje na server).

func _ready() -> void:
	var fails := 0
	# Stupně z hodnot počítadel.
	Achievements.counts = {"km_m": 150000.0, "records": 30, "boost": 10}
	for p: Array in [["km", 1], ["records", 2], ["boost", 0]]:
		var t := Achievements.tier(p[0])
		if t != p[1]:
			print("CHYBA tier ", p[0], " = ", t, " čekáno ", p[1])
			fails += 1
	Achievements.tour = {"played": 5, "won": 1}
	if Achievements.tier("played") != 2 or Achievements.tier("won") != 1:
		print("CHYBA turnajové úspěchy")
		fails += 1
	# Ikony a mřížka.
	for a: Dictionary in Achievements.CATALOG:
		for t in 4:
			if Achievements.icon(str(a["id"]), t) == null:
				print("CHYBA chybí ikona ", a["id"], "_", t)
				fails += 1
	var grid := AchievementGrid.build(Achievements.tiers(), 5)
	add_child(grid)
	if grid.get_child_count() != Achievements.CATALOG.size():
		print("CHYBA mřížka")
		fails += 1
	# Panel přátel s ukázkovými daty.
	Friends.friends = [{"pid": "AAAA-1111", "name": "Test", "color": "ff0000", "xp": 500}]
	Friends.incoming = [{"pid": "BBBB-2222", "name": "Zadatel", "color": "00ff00", "xp": 0}]
	Friends.invites = [{"tid": "ABC234", "tname": "Turnaj", "from_name": "Test", "from_pid": "AAAA-1111"}]
	var fp := FriendsPanel.new()
	add_child(fp)
	fp._profile_pid = "AAAA-1111"
	fp._profile = {"pid": "AAAA-1111", "name": "Test", "color": "ff0000", "xp": 500,
		"stats": {"ach": {"km": 3, "won": 1}, "title": "Šampion I"}, "medals": [{"place": 1, "n": 2}], "seasons": [{"season": "W0002", "place": 1}]}
	fp._rebuild()
	print("title=", Achievements.title_text("km"), " detail=", Achievements.detail("km"))
	print("TEST ", "OK" if fails == 0 else "SELHAL (%d)" % fails)
	get_tree().quit()
