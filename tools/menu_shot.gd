extends Node
## Test rozložení menu: každá stránka se naplní vymyšlenými daty, vyfotí do shots/menu_<stránka>.png
## a zkontroluje, že se nikde neposouvá (ScrollContainer s přetékajícím obsahem) ani nepřetéká přes okno.
## Spuštění: godot --path . --resolution 1280x720 tools/menu_shot.tscn   (případně 1560x720, 2000x720, 1024x768)

var _menu: Control
var _bad := 0


func _ready() -> void:
	GameSettings.onboarded = true
	Account.token = "test"
	Account.user_name = "Pilot"
	Account.public_id = "AB12-CD34"
	_fake()
	_menu = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(_menu)
	await _frames(3)
	var vs := get_viewport().get_visible_rect().size
	print("Okno: %dx%d" % [vs.x, vs.y])
	await _page("main", "main")
	await _page("settings", "settings")
	await _page("garage", "garage")
	_menu._pages["garage"]._select_part(3)
	await _page("garage", "garage_style")
	await _page("hof", "hof")
	await _page("profile", "profile")
	_menu._pages["profile"]._tab = 1
	_menu._pages["profile"]._rebuild()
	await _page("profile", "profile_stats")
	_menu._pages["profile"]._tab = 0
	_menu._pages["profile"]._rebuild()
	await _page("friends", "friends")
	_menu._pages["friends"]._profile_pid = "AB12-0001"
	_menu._pages["friends"]._profile = {"name": "Kamarád", "color": "2f8cff", "xp": 5000, "pid": "AB12-0001",
		"medals": [{"place": 1, "n": 3}], "seasons": [{"season": "S1", "place": 1}, {"season": "S2", "place": 5}],
		"stats": {"ach": {}}}
	await _page("friends", "friends_profile")
	var tp: TournamentPanel = _menu._pages["tournament"]
	tp._mode = "list"
	await _page("tournament", "t_list")
	tp._mode = "create"
	await _page("tournament", "t_create")
	tp._mode = "detail"
	Tournament.current = _duel("open")
	await _page("tournament", "t_lobby")
	Tournament.current["invited"] = [{"id": "a", "name": "Pozvany1"}, {"id": "b", "name": "Pozvany2"}, {"id": "c", "name": "Pozvany3"}]
	tp._show_pending = true
	await _page("tournament", "t_lobby_pending")
	tp._show_pending = false
	tp._invite_open = true
	await _page("tournament", "t_lobby_invite")
	tp._invite_open = false
	Tournament.current = _duel("running")
	await _page("tournament", "t_running")
	Tournament.current = _duel("finished")
	await _page("tournament", "t_finished")
	Tournament.current = _cup(false)
	await _page("tournament", "t_cup")
	tp._invite_open = true
	await _page("tournament", "t_cup_invite")
	tp._invite_open = false
	Tournament.current = _cup(true)
	await _page("tournament", "t_cup_finished")
	await _page("intro", "intro1")
	_menu._pages["intro"]._go_style()
	await _page("intro", "intro2")
	print("PROBLÉMŮ: %d" % _bad)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _page(page: String, shot: String) -> void:
	Account.token = "test"  # server test odmítne a odhlásí, účet se tu jen předstírá
	_menu._show(page)
	if page == "tournament":
		_menu._pages[page]._rebuild()
	await _frames(4)
	Account.token = "test"
	if page == "tournament":
		_menu._pages[page]._rebuild()
		await _frames(4)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/menu_%s.png" % shot)
	var p: Control = _menu._pages[page]
	var vs := get_viewport().get_visible_rect().size
	var msgs: Array[String] = []
	if p.get_combined_minimum_size().y > p.size.y + 1.0:
		msgs.append("panel přetéká: obsah %d > výška %d" % [p.get_combined_minimum_size().y, p.size.y])
	# Hlavní menu se do výšky okna zmenšuje (`scale`), počítá se proto skutečná velikost na obrazovce.
	var bottom := p.position.y + p.size.y * p.scale.y
	if bottom > vs.y + 1.0:
		msgs.append("panel mimo okno (spodek %d)" % bottom)
	if p.scale.y < 0.999:
		print("  %s: obsah %d px, zmenšeno na %d %%" % [shot, p.size.y, roundi(p.scale.y * 100.0)])
		if shot == "main":
			for c in p.get_children():
				print("    %s %d" % [c.get_class(), (c as Control).size.y])
	for sc in _find(p, "ScrollContainer"):
		var s: ScrollContainer = sc
		var content := s.get_child(0) as Control
		if s.has_meta("allow_scroll"):
			continue
		if content != null and content.get_combined_minimum_size().y > s.size.y + 1.0:
			msgs.append("posuvník: obsah %d > %d" % [content.get_combined_minimum_size().y, s.size.y])
	print("%-16s %s" % [shot, "OK" if msgs.is_empty() else " | ".join(msgs)])
	_bad += msgs.size()


func _find(n: Node, cls: String, out: Array = []) -> Array:
	for c in n.get_children():
		if c.is_class(cls) and (c as Control).is_visible_in_tree():
			out.append(c)
		_find(c, cls, out)
	return out


func _fake() -> void:
	var friends: Array = []
	for i in 40:
		friends.append({"pid": "AB12-%04d" % i, "name": "Kamarad%d" % i, "color": "e10600", "xp": 100 * i, "act": "menu" if i % 3 == 0 else "", "seen": 0})
	Friends.friends = friends
	Friends.incoming = [{"pid": "X1", "name": "Zadatel1", "color": "2f8cff"}, {"pid": "X2", "name": "Zadatel2", "color": "2f8cff"}]
	Friends.outgoing = [{"pid": "Y1", "name": "Odeslano", "color": "2f8cff"}]
	Friends.invites = [{"tid": "ABC123", "tname": "Turnaj kamaradu", "from_name": "Kamarad1", "from_pid": "AB12-0001"}]
	var hall: Array = []
	for s in 12:
		var tracks: Array = []
		for k in 7:
			tracks.append({"index": k, "name": "Rychlik%d" % k, "time": 33.0 + k})
		hall.append({"season": 20 - s, "top": [{"place": 1, "name": "Vitez Prvni", "score": 91.2}, {"place": 2, "name": "Druhy", "score": 80.1}, {"place": 3, "name": "Treti", "score": 70.0}], "tracks": tracks})
	RaceDb.hall = hall
	RaceDb.hall_loaded = true
	var badges: Array = []
	for s in 14:
		badges.append({"season": 20 - s, "rank": 1 + s, "total": 30, "score": 80.0 - s, "tracks": 7, "tier": 1 if s == 0 else 0})
	Progress.badges = badges
	var mine: Array = []
	for i in 10:
		mine.append({"id": "T%05d" % i, "name": "Turnaj cislo %d" % i, "kind": "duel", "status": "running", "players": 6,
			"end_ts": int(Time.get_unix_time_from_system()) + (3600 * 30 if i < 4 else -86400), "finished": i >= 4, "rank": 1 + i % 4 if i >= 4 else null})
	Tournament.mine = mine
	Achievements.tour = {"played": 12, "won": 4, "unbeaten": 1, "founded": 2, "comeback": 3, "podiums": 7, "mw": 60, "ml": 25, "md": 5, "rw": 210, "rl": 140}
	Progress.plays = {"w2_1": 30, "w2_2": 12, "canyon_run": 5}


func _cup(finished: bool) -> Dictionary:
	var tracks := ["w2_0", "w5_3", "w9_6"]
	var rows: Array = []
	for i in 16:
		var times := {}
		var pts := {}
		for k: String in tracks:
			if i < 12:
				times[k] = 31.0 + i * 0.7
				pts[k] = [10, 7, 5, 3, 2][i] if i < 5 else 1
		rows.append({"id": "u%d" % i, "name": "Hrac %d" % i, "color": "2f8cff", "points": maxi(30 - i * 4, 3) if i < 12 else 0,
			"wins": 3 if i == 0 else 0, "times": times, "track_points": pts, "rank": i + 1})
	return {"id": "P3BU9Z", "name": "Pohár", "kind": "cup", "tracks": tracks, "rows": rows, "players": rows, "closed": finished,
		"finished": finished, "joined": true, "me": "u2", "owner_id": "u2", "max_players": 16, "my_tries": {"w2_0": 2, "w5_3": 5},
		"end_ts": int(Time.get_unix_time_from_system()) + (-10 if finished else 3600 * 50)}


func _duel(status: String) -> Dictionary:
	var rows: Array = []
	var players: Array = []
	for i in 16:
		rows.append({"id": "u%d" % i, "name": "Hrac %d" % i, "color": "e10600", "points": 40 - i, "mw": 9, "md": 1, "ml": 2, "rw": 30, "rl": 10})
		players.append({"id": "u%d" % i, "name": "Hrac %d" % i, "color": "e10600", "ready": i % 2 == 0})
	var mine: Array = []
	for r in 15:
		mine.append({"round": r, "opp": "u1", "opp_name": "Hrac %d" % (r + 1), "my": 3, "theirs": 2, "done": true, "result": "W",
			"races": [{"r": "W", "me": 35.2, "opp": 36.0}, {"r": "L", "me": 36.8, "opp": 35.3}, {"r": "W", "me": 35.1, "opp": 35.2},
			{"r": "W", "me": 35.18, "opp": 35.25}, {"r": "L", "me": 36.0, "opp": 35.0}],
			"next_k": null, "racing": false, "current": r == 14, "my_ridden": 5, "opp_ridden": 5, "match_track": "w5_1", "track": null})
	return {"id": "P3BU9Z", "name": "Testovaci turnaj", "kind": "duel", "status": "open" if status == "open" else "running",
		"max_players": 16, "round_days": 2, "rounds": 15, "round": 14, "closed": status == "finished", "finished": status == "finished",
		"joined": true, "me": "u0", "owner_id": "u0", "rows": rows if status != "open" else [], "players": players,
		"mine": mine if status != "open" else [], "round_end_ts": int(Time.get_unix_time_from_system()) + 3600 * 40, "end_ts": 0}
