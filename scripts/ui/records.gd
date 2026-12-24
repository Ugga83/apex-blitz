class_name Records
extends RefCounted
## Tabulka nejlepších časů jedné tratě (TOP 10). Tenká vrstva nad databází RaceDb
## (user://race_db.json), která drží i jméno pilota, barvu formule a datum.

const MAX_ENTRIES := 50

## SEZÓNNÍ tabulka (nejlepší časy aktuálního týdne, společná ze serveru); bez internetu lokální
## časy tohoto týdne. Celkové časy za celou dobu jsou v Hall of Fame.
## Každý záznam: {"time": float, "date": String, "name": String, "color": String}, od nejrychlejšího.
var entries: Array = []
var _track_id := ""
## Entries pochází ze serveru (pak je pořadí dané jen jeho tabulkou).
var from_server := false
## Tabulka denní výzvy (žebříček dne ze serveru místo sezóny) a výsledek posledního zápisu.
var challenge := false
var challenge_result := {}
## Tabulka tratě v turnaji (z autoloadu Tournament).
var tournament := false


func _init(track_id: String, p_challenge := false, p_tournament := false) -> void:
	_track_id = track_id
	challenge = p_challenge
	tournament = p_tournament
	if tournament:
		Tournament.updated.connect(func() -> void: _reload())
		_reload()
		return
	if challenge:
		Challenge.updated.connect(func() -> void: _reload())
		_reload()
		Challenge.fetch()
		return
	_reload()
	RaceDb.season_updated.connect(func(id: String) -> void:
		if id == _track_id:
			_reload())
	RaceDb.fetch_season(track_id)


## Sezónní TOP 10 ze serveru, když ji máme; jinak lokální časy tohoto měsíce.
func _reload() -> void:
	if tournament:
		from_server = true
		entries = Tournament.track_rows(_track_id).slice(0, MAX_ENTRIES)
		return
	if challenge:
		from_server = Challenge.loaded
		entries = _challenge_merged() if Challenge.loaded else _challenge_local()
		return
	# Server s prázdnou sezónou (nová trať, odmítnuté jízdy) nesmí přepsat lokální časy prázdnou tabulkou.
	if RaceDb.online_season.has(_track_id) and not (RaceDb.online_season[_track_id]["rows"] as Array).is_empty():
		entries = _merge_unsent((RaceDb.online_season[_track_id]["rows"] as Array).duplicate()).slice(0, MAX_ENTRIES)
		from_server = true
	else:
		from_server = false
		entries = _local_season()


## Vlastní jízdy tohoto měsíce, které server (zatím) nemá – neodeslané, odmítnuté nebo bez spojení – se
## ukážou v tabulce dál, ať čas po dojetí „nezmizí“ při příchodu serverové tabulky.
func _merge_unsent(rows: Array) -> Array:
	for r: Dictionary in _local_season():
		if str(r["name"]) != GameSettings.pilot_name:
			continue
		var found := false
		for s: Dictionary in rows:
			if str(s.get("name", "")) == str(r["name"]) and absf(float(s["time"]) - float(r["time"])) < 0.0005:
				found = true
				break
		if not found:
			rows.append({"time": r["time"], "name": r["name"], "date": r["date"], "color": r["color"], "ts": r["ts"]})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time"]) < float(b["time"]))
	return rows


## Žebříček ze serveru + vlastní dnešní čas, který tam zatím není (odeslání probíhá nebo selhalo).
func _challenge_merged() -> Array:
	var rows: Array = Challenge.rows.duplicate()
	if Challenge.best_today < INF:
		var have := false
		for i in rows.size():
			if str(rows[i].get("name", "")) == GameSettings.pilot_name:
				have = true
				if float(rows[i]["time"]) > Challenge.best_today + 0.0005:
					rows[i] = rows[i].duplicate()
					rows[i]["time"] = Challenge.best_today
				break
		if not have:
			rows.append(_challenge_local()[0])
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time"]) < float(b["time"]))
	return rows.slice(0, MAX_ENTRIES)


## Bez serveru: jen vlastní dnešní čas výzvy.
func _challenge_local() -> Array:
	if Challenge.best_today == INF:
		return []
	return [{"time": Challenge.best_today, "name": GameSettings.pilot_name, "date": "",
		"color": GameSettings.color_primary.to_html(false)}]


func _local_season() -> Array:
	# Týdenní trať: jen jízdy tohoto týdne (sezóny); klasická trať nemá sezónu, ukáže všechny časy.
	var w := Season.parse(_track_id)
	var start := Season.start_unix(int(w["season"])) if not w.is_empty() else 0
	return RaceDb.top(_track_id, 1000).filter(func(r: Dictionary) -> bool: return int(r["ts"]) >= start).slice(0, MAX_ENTRIES)


## Nadpis tabulky: „SEZÓNA 12“ u týdenní tratě, jinak „NEJLEPŠÍ ČASY“.
func season_label() -> String:
	if tournament:
		return "POHÁR" if GameSettings.tournament_cup else "TURNAJ"
	if challenge:
		return "VÝZVA DNE"
	var w := Season.parse(_track_id)
	return "SEZÓNA %d" % int(w["season"]) if not w.is_empty() else "NEJLEPŠÍ ČASY"


## Index (0-based) vlastní jízdy `time` v zobrazené tabulce, nebo -1.
func index_of(time: float) -> int:
	for i in entries.size():
		if str(entries[i].get("name", "")) == GameSettings.pilot_name and absf(float(entries[i]["time"]) - time) < 0.0005:
			return i
	return -1


## Uloží čas do databáze (volitelně s ghostem jízdy). Vrací pořadí (0 = první místo) nebo -1, pokud se nevešel do TOP 10.
func add(time: float, ghost := {}) -> int:
	if tournament:
		var enc := ""
		if not ghost.is_empty():
			enc = GhostCar3D.encode(ghost["pos"], ghost["head"], ghost["prog"])
		if GameSettings.tournament_cup:
			Tournament.cup_submit(_track_id, time, enc)
		else:
			Tournament.submit_run(_track_id, time, enc)
		return -1  # pořadí přijde se serverovou tabulkou (signál Tournament.updated)
	if challenge:
		challenge_result = Challenge.submit(time)
		entries = _challenge_merged() if Challenge.loaded else _challenge_local()
		from_server = Challenge.loaded
		return index_of(time)
	RaceDb.add(_track_id, time, MAX_ENTRIES, ghost)
	# Do příchodu čerstvé sezónní tabulky (RaceDb ji stáhne po odeslání) nech časy ostatních ze serveru
	# a přidej k nim právě dojetý čas; bez serverových dat ukaž lokální časy měsíce.
	_reload()
	# _reload už právě dojetou jízdu (neodeslanou, ale uloženou v RaceDb) přidal přes _merge_unsent;
	# druhé přidání dělalo duplicitní řádek, který zmizel až s příchodem serverové tabulky.
	if from_server and index_of(time) < 0:
		var dd := Time.get_date_dict_from_system()
		entries = entries.duplicate()
		entries.append({"time": time, "name": GameSettings.pilot_name, "date": "%d. %d. %d" % [dd["day"], dd["month"], dd["year"]],
			"color": GameSettings.color_primary.to_html(false), "ts": Time.get_unix_time_from_system()})
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time"]) < float(b["time"]))
		entries = entries.slice(0, MAX_ENTRIES)
	elif not from_server:
		entries = _local_season()
	return index_of(time)
