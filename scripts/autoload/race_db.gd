extends Node
## Lokální databáze dojetých jízd (Hall of Fame): jméno pilota, čas, trať, datum a lakování.
## Ukládá se do user://race_db.json (na webu v úložišti prohlížeče, na mobilu v datech aplikace).
## Dřívější tabulky user://records_<trať>.cfg se při prvním použití jednorázově převedou.

const FILE := "user://race_db.json"
const VERSION := 2
## Kolik nejlepších záznamů se drží na jednu trať.
const KEEP_PER_TRACK := 50
## Společná online tabulka (Cloudflare Worker + D1).
const API_URL := "https://apex-blitz.vladimir-madar.workers.dev/api/times"
const API_BASE := "https://apex-blitz.vladimir-madar.workers.dev/api"
## Přípona klíče trati pro zkušební 3D fyziku: časy jsou jen lokální, na server se neposílají ani nestahují.
const LOCAL_SUFFIX := "@vb3d"

## Vyvolá se po načtení společné tabulky trati.
signal online_updated(track_id: String)
## Vyvolá se po načtení stupňů vítězů předchozího dne.
signal podium_updated(track_id: String)
## Vyvolá se po načtení sezónní tabulky tratě (aktuální týden).
signal season_updated(track_id: String)
## Server poslal stav hráče na týdenní trati (pořadí, hranice medailí) – viz `rank_info`.
signal rank_updated(track_id: String)
## Síň slávy (vítězové uplynulých týdnů) se načetla – viz `hall`.
signal hall_updated
## Vyvolá se po načtení průběžného pořadí sezóny (průměr bodů ze všech tratí).
signal board_updated

## Poslední načtená společná tabulka: track_id -> {"rows": Array, "total": int}
var online: Dictionary = {}
## Sezónní tabulka tratě: track_id -> {"rows": Array, "total": int, "season": String ("W0012")}
var online_season: Dictionary = {}
## Průběžné pořadí sezóny: {"season": int, "rows": [{"rank","name","score","tracks","me"}], "me": {} nebo řádek hráče,
## "players": int}; prázdné, dokud ho server nevrátí.
var board: Dictionary = {}
## Stupně vítězů předchozího dne: track_id -> {"day": String, "rows": Array (max 3), "players": int}
var podium: Dictionary = {}

## Záznam: {"track": String, "name": String, "time": float, "date": String, "ts": int, "color": String}
var _rows: Array = []
var _migrated: Dictionary = {}
## Jednorázové vynulování týdenních časů a duchů (sezóny se přečíslovaly od 1.5.5).
const WEEKLY_EPOCH := 1
var _weekly_epoch := WEEKLY_EPOCH  # nový soubor = už vynulováno


func _ready() -> void:
	_load()
	_prune_old_weekly()
	# Jízdy, které se kvůli výpadku sítě nedostaly na server (typicky mobil), se pošlou dodatečně.
	get_tree().create_timer(3.0).timeout.connect(_flush_unsent)


## Odešle na server všechny jízdy, které ještě nepotvrdil (bez ducha, ten by už nebyl rekordní).
func _flush_unsent() -> void:
	for r: Dictionary in _rows:
		if not r.get("sent", true):
			_push_online(r)


## Načte společnou TOP 10 trati ze serveru; při chybě zůstane lokální tabulka.
func fetch_online(track_id: String) -> void:
	if is_local_only(track_id):
		return
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.get("rows") is Array:
			online[track_id] = {"rows": data["rows"], "total": int(data.get("total", 0))}
			online_updated.emit(track_id))
	if http.request("%s?track=%s&limit=50" % [API_URL, track_id]) != OK:
		http.queue_free()


## Smaže duchy tratí z dávných sezón (týdenní tratě se pořád mění, soubory by jinak rostly).
func _prune_old_weekly() -> void:
	var d := DirAccess.open("user://")
	if d == null:
		return
	var cur := Season.number()
	for fn in d.get_files():
		if fn.begins_with("ghost_w") and fn.ends_with(".dat"):
			var p := fn.trim_prefix("ghost_w").split("_")
			if p.size() > 1 and p[0].is_valid_int() and p[0].to_int() < cur - 1:
				d.remove(fn)


## Průběžné pořadí sezóny (průměr bodů ze všech 7 tratí). S účtem pozná server hráče podle tokenu,
## jinak podle jména pilota.
func fetch_board() -> void:
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.get("rows") is Array:
			board = data
			board_updated.emit())
	if http.request("%s/season/board?name=%s" % [API_BASE, GameSettings.pilot_name.uri_encode()], Account.auth_headers()) != OK:
		http.queue_free()


## Zapíše na server, že se trať rozjela (počítadlo her; z toho půjde sestavit např. turnaj o nejhranější tratě).
func log_play(track_id: String) -> void:
	if is_local_only(track_id):
		return
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
		http.queue_free())
	var headers := PackedStringArray(["Content-Type: application/json"])
	if http.request(API_BASE + "/play", headers, HTTPClient.METHOD_POST, JSON.stringify({"track": track_id})) != OK:
		http.queue_free()


## Stav hráče na týdenní trati: track_id -> {total, rank, time, cut [bronz, stříbro, zlato], medal}.
var rank_info: Dictionary = {}
## Síň slávy: [{season, top: [{place, name, score}], tracks: [{index, name, time, total}]}], nejnovější sezóna první.
var hall: Array = []
var hall_loaded := false


func fetch_hall() -> void:
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.get("seasons") is Array:
			hall = data["seasons"]
			hall_loaded = true
			hall_updated.emit())
	if http.request(API_BASE + "/hall") != OK:
		http.queue_free()


## Stáhne pořadí hráče na týdenní trati a hranice průběžných medailí (zlato 10 %, stříbro 25 %, bronz 50 % hráčů).
func fetch_rank(track_id: String) -> void:
	if not TrackLayouts.is_weekly(track_id):
		return
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.get("cut") is Array and (data["cut"] as Array).size() == 3:
			rank_info[track_id] = data
			rank_updated.emit(track_id))
	if http.request("%s/season/track?track=%s&name=%s" % [API_BASE, track_id, GameSettings.pilot_name.uri_encode()],
			Account.auth_headers()) != OK:
		http.queue_free()


## Načte sezónní TOP 10 (nejlepší časy aktuálního týdne).
func fetch_season(track_id: String) -> void:
	if is_local_only(track_id):
		return
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.get("rows") is Array:
			online_season[track_id] = {"rows": data["rows"], "total": int(data.get("total", 0)),
				"season": str(data.get("season", ""))}
			season_updated.emit(track_id))
	if http.request("%s?track=%s&limit=50&season=1" % [API_URL, track_id]) != OK:
		http.queue_free()


## Stupně vítězů: tři nejlepší piloti předchozího závodního dne (počítá se podle času v Praze).
func fetch_podium(track_id: String) -> void:
	if is_local_only(track_id):
		return
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			# Offline nebo server trať nezná: ať se nezobrazuje věčné „Načítám“.
			if not podium.has(track_id):
				podium[track_id] = {"day": "", "rows": [], "players": 0, "failed": true}
				podium_updated.emit(track_id)
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.get("rows") is Array:
			podium[track_id] = {"day": str(data.get("day", "")), "rows": data["rows"], "players": int(data.get("players", 0))}
			podium_updated.emit(track_id))
	if http.request("%s/podium?track=%s" % [API_BASE, track_id]) != OK:
		http.queue_free()


## Stáhne ducha soupeře: kind "yesterday" = nejrychlejší duch včerejška, "record" = nejrychlejší duch vůbec.
## `done` dostane {"name","time","color","pos","head","prog","stride"} nebo prázdný slovník (není duch / offline).
func fetch_ghost(track_id: String, kind: String, done: Callable) -> void:
	if is_local_only(track_id):
		done.call({})
		return
	var http := HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			done.call({})
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if not (data is Dictionary) or not (data.get("ghost") is String):
			done.call({})
			return
		var g := GhostCar3D.decode(data["ghost"])
		if g.is_empty():
			done.call({})
			return
		g["name"] = str(data.get("name", "Pilot"))
		g["time"] = float(data.get("time", 0.0))
		g["color"] = str(data.get("color", "ffd24a"))
		done.call(g))
	if http.request("%s/ghost?track=%s&kind=%s" % [API_BASE, track_id, kind]) != OK:
		http.queue_free()
		done.call({})


static func is_local_only(track_id: String) -> bool:
	return track_id.ends_with(LOCAL_SUFFIX)


func _push_online(row: Dictionary, ghost := "") -> void:
	if is_local_only(str(row.get("track", ""))):
		row["sent"] = true
		return
	if row.get("pushing", false):
		return
	row["pushing"] = true
	var http := HTTPRequest.new()
	http.timeout = 20.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
		http.queue_free()
		row["pushing"] = false
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
			row["sent"] = true
			_save()
		elif result == HTTPRequest.RESULT_SUCCESS and code >= 400 and code < 500 and code != 401:
			if code == 409:
				Account.report_name_taken(str(row["name"]))  # čas zůstává jen lokálně
			row["sent"] = true  # server jízdu odmítl natrvalo, nemá smysl opakovat
			_save()
		fetch_online(row["track"])
		fetch_season(row["track"])
		fetch_rank(row["track"])
		fetch_board())
	var payload := {"track": row["track"], "name": row["name"], "time": row["time"],
		"color": row["color"], "date": row["date"]}
	if ghost != "":
		payload["ghost"] = ghost
	var body := JSON.stringify(payload)
	var headers := Account.auth_headers()
	headers.append("Content-Type: application/json")
	if http.request(API_URL, headers, HTTPClient.METHOD_POST, body) != OK:
		row["pushing"] = false
		http.queue_free()


func _load() -> void:
	_rows.clear()
	if not FileAccess.file_exists(FILE):
		return
	var f := FileAccess.open(FILE, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return
	if int(parsed.get("version", 0)) < VERSION:
		_wipe_legacy_times()  # časy ze staré 2D fyziky se jednorázově zahodí
		return
	_migrated = parsed.get("migrated", {})
	_weekly_epoch = int(parsed.get("weekly_epoch", 0))
	var wipe_weekly := _weekly_epoch < WEEKLY_EPOCH
	var cur := Season.number()
	for r: Variant in parsed.get("rows", []):
		if r is Dictionary and r.has("time") and r.has("track"):
			var w := Season.parse(str(r["track"]))
			if not w.is_empty() and (wipe_weekly or int(w["season"]) < cur - 8):
				continue  # časy z dávných (nebo vynulovaných) týdenních tratí se nedrží
			_rows.append({
				"track": str(r["track"]), "name": str(r.get("name", "Pilot")),
				"time": float(r["time"]), "date": str(r.get("date", "")),
				"ts": int(r.get("ts", 0)), "color": str(r.get("color", "e10600")),
				"sent": bool(r.get("sent", true)),
			})
	if wipe_weekly:
		_weekly_epoch = WEEKLY_EPOCH
		var d := DirAccess.open("user://")
		if d != null:
			for fn in d.get_files():
				if fn.begins_with("ghost_w") and fn.ends_with(".dat"):
					d.remove(fn)
		_save()


## Smaže lokální časy a duchy ze staré fyziky (server se vyčistil zvlášť).
func _wipe_legacy_times() -> void:
	_rows.clear()
	for t: Dictionary in TrackLayouts.catalog():
		_migrated[str(t["id"])] = true  # ať se nevrátí ani starý records_<id>.cfg
	var d := DirAccess.open("user://")
	if d != null:
		for fn in d.get_files():
			if fn.begins_with("ghost_") and fn.ends_with(".dat"):
				d.remove(fn)
	_save()


func _save() -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		push_warning("RaceDb: nelze zapsat %s" % FILE)
		return
	f.store_string(JSON.stringify({"version": VERSION, "weekly_epoch": _weekly_epoch, "migrated": _migrated, "rows": _rows.map(func(r: Dictionary) -> Dictionary:
		var c := r.duplicate()
		c.erase("pushing")
		return c)}))


## Převede starou tabulku trati (records_<id>.cfg), pokud se to ještě nestalo.
func _migrate_legacy(track_id: String) -> void:
	if _migrated.has(track_id):
		return
	_migrated[track_id] = true
	var cfg := ConfigFile.new()
	if cfg.load("user://records_%s.cfg" % track_id) == OK:
		for e: Variant in cfg.get_value("records", "entries", []):
			if e is Dictionary and e.has("time"):
				_rows.append({"track": track_id, "name": "Pilot", "time": float(e["time"]),
					"date": str(e.get("date", "")), "ts": 0, "color": "e10600"})
	_save()


## Nejlepší časy trati od nejrychlejšího (nejvýš `limit`).
func top(track_id: String, limit := 10) -> Array:
	_migrate_legacy(track_id)
	var out: Array = _rows.filter(func(r: Dictionary) -> bool: return r["track"] == track_id)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] < b["time"])
	return out.slice(0, limit)


## Uloží jízdu. Vrací pořadí v tabulce trati (0 = první), -1 pokud je mimo `limit`.
## `ghost` = záznam jízdy {"pos","head","prog"}; na server se pošle jen když je jízda rychlejší než
## vše, co hráč na trati dojel za posledních 24 h (server drží jen nejlepší čas dne, ať se neposílá zbytečně).
func add(track_id: String, time: float, limit := 10, ghost := {}) -> int:
	_migrate_legacy(track_id)
	var d := Time.get_date_dict_from_system()
	var row := {
		"track": track_id, "name": GameSettings.pilot_name, "time": time,
		"date": "%d. %d. %d" % [d["day"], d["month"], d["year"]],
		"ts": int(Time.get_unix_time_from_system()),
		"color": GameSettings.color_primary.to_html(false),
		"sent": false,
	}
	var rank := 0
	var best_recent := INF
	for r: Dictionary in _rows:
		if r["track"] != track_id:
			continue
		if r["time"] <= time:
			rank += 1
		if int(r["ts"]) > int(row["ts"]) - 86400:
			best_recent = minf(best_recent, float(r["time"]))
	_rows.append(row)
	_trim(track_id)
	_save()
	var g := ""
	if not ghost.is_empty() and time < best_recent:
		g = GhostCar3D.encode(ghost["pos"], ghost["head"], ghost["prog"])
	_push_online(row, g)
	return rank if rank < limit else -1


func _trim(track_id: String) -> void:
	var mine := top(track_id, KEEP_PER_TRACK)
	_rows = _rows.filter(func(r: Dictionary) -> bool: return r["track"] != track_id)
	_rows.append_array(mine)


func count(track_id: String) -> int:
	_migrate_legacy(track_id)
	return _rows.filter(func(r: Dictionary) -> bool: return r["track"] == track_id).size()


func clear_track(track_id: String) -> void:
	_rows = _rows.filter(func(r: Dictionary) -> bool: return r["track"] != track_id)
	_migrated[track_id] = true
	_save()
