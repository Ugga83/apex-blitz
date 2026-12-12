extends Node
## Lokální databáze dojetých jízd (Hall of Fame): jméno pilota, čas, trať, datum a lakování.
## Ukládá se do user://race_db.json (na webu v úložišti prohlížeče, na mobilu v datech aplikace).
## Dřívější tabulky user://records_<trať>.cfg se při prvním použití jednorázově převedou.

const FILE := "user://race_db.json"
const VERSION := 1
## Kolik nejlepších záznamů se drží na jednu trať.
const KEEP_PER_TRACK := 50

## Záznam: {"track": String, "name": String, "time": float, "date": String, "ts": int, "color": String}
var _rows: Array = []
var _migrated: Dictionary = {}


func _ready() -> void:
	_load()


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
	_migrated = parsed.get("migrated", {})
	for r: Variant in parsed.get("rows", []):
		if r is Dictionary and r.has("time") and r.has("track"):
			_rows.append({
				"track": str(r["track"]), "name": str(r.get("name", "Pilot")),
				"time": float(r["time"]), "date": str(r.get("date", "")),
				"ts": int(r.get("ts", 0)), "color": str(r.get("color", "e10600")),
			})


func _save() -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		push_warning("RaceDb: nelze zapsat %s" % FILE)
		return
	f.store_string(JSON.stringify({"version": VERSION, "migrated": _migrated, "rows": _rows}))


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
func add(track_id: String, time: float, limit := 10) -> int:
	_migrate_legacy(track_id)
	var d := Time.get_date_dict_from_system()
	var row := {
		"track": track_id, "name": GameSettings.pilot_name, "time": time,
		"date": "%d. %d. %d" % [d["day"], d["month"], d["year"]],
		"ts": int(Time.get_unix_time_from_system()),
		"color": GameSettings.color_primary.to_html(false),
	}
	var rank := 0
	for r: Dictionary in _rows:
		if r["track"] == track_id and r["time"] <= time:
			rank += 1
	_rows.append(row)
	_trim(track_id)
	_save()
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
