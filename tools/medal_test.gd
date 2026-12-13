extends Node
## Test průběžných medailí a odznaků stylu (godot --headless --path . tools/medal_test.tscn). Mění progress.cfg – zálohuj!
func _ready() -> void:
	var id := Season.track_id(Season.number(), 2)
	RaceDb.rank_info[id] = {"total": 20, "rank": 9, "time": 40.0, "cut": [41.0, 38.0, 36.0], "medal": 1}
	var ok := true
	for c: Array in [[35.0, 3], [36.0, 3], [37.0, 2], [40.0, 1], [41.0, 1], [42.0, 0]]:
		var m := Progress.medal_for(id, float(c[0]))
		if m != int(c[1]):
			ok = false
			print("CHYBA medal_for ", c, " -> ", m)
	var r := Progress.award_race(id, 37.0, true, true)
	print("award medal=%d up=%s badges=%s xp=%d" % [r["medal"], r["medal_up"], r["badges"], r["xp"]])
	ok = ok and int(r["medal"]) == 2 and r["badges"].size() == 1
	print("style clean=%d full=%d streak=%d" % [Progress.style_value("clean"), Progress.style_value("full"), Progress.style_value("streak")])
	RaceDb.rank_info[id]["medal"] = 3
	Progress._on_rank(id)
	print("po serveru medaile=%d" % Progress.best_medal(id))
	ok = ok and Progress.best_medal(id) == 3
	print("VYSLEDEK ", "OK" if ok else "SELHAL")
	get_tree().quit()
