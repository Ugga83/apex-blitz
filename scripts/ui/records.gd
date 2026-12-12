class_name Records
extends RefCounted
## Tabulka nejlepších časů jedné tratě (TOP 10), ukládá se do user://records_<track>.cfg.
## Na webu je user:// uložiště prohlížeče => rekordy zůstanou na daném zařízení.

const MAX_ENTRIES := 10

## Každý záznam: {"time": float, "date": String}, seřazeno od nejrychlejšího.
var entries: Array = []
var _file := ""


func _init(track_id: String) -> void:
	_file = "user://records_%s.cfg" % track_id
	var cfg := ConfigFile.new()
	if cfg.load(_file) != OK:
		return
	for e: Variant in cfg.get_value("records", "entries", []):
		if e is Dictionary and e.has("time"):
			entries.append({"time": float(e["time"]), "date": str(e.get("date", ""))})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] < b["time"])


## Přidá čas a uloží. Vrací pořadí (0 = první místo) nebo -1, pokud se nevešel do TOP 10.
func add(time: float) -> int:
	var d := Time.get_date_dict_from_system()
	var stamp := "%d. %d. %d" % [d["day"], d["month"], d["year"]]
	var rank := 0
	while rank < entries.size() and entries[rank]["time"] <= time:
		rank += 1
	if rank >= MAX_ENTRIES:
		return -1
	entries.insert(rank, {"time": time, "date": stamp})
	if entries.size() > MAX_ENTRIES:
		entries.resize(MAX_ENTRIES)
	var cfg := ConfigFile.new()
	cfg.set_value("records", "entries", entries)
	cfg.save(_file)
	return rank
