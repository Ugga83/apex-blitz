class_name Records
extends RefCounted
## Tabulka nejlepších časů jedné tratě (TOP 10). Tenká vrstva nad databází RaceDb
## (user://race_db.json), která drží i jméno pilota, barvu formule a datum.

const MAX_ENTRIES := 50

## SEZÓNNÍ tabulka (nejlepší časy aktuálního měsíce, společná ze serveru); bez internetu lokální
## časy tohoto měsíce. Celkové časy za celou dobu jsou v Hall of Fame.
## Každý záznam: {"time": float, "date": String, "name": String, "color": String}, od nejrychlejšího.
var entries: Array = []
var _track_id := ""
## Entries pochází ze serveru (pak je pořadí dané jen jeho tabulkou).
var from_server := false
## Tabulka denní výzvy (žebříček dne ze serveru místo sezóny) a výsledek posledního zápisu.
var challenge := false
var challenge_result := {}


func _init(track_id: String, p_challenge := false) -> void:
	_track_id = track_id
	challenge = p_challenge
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
	if challenge:
		from_server = Challenge.loaded
		entries = Challenge.rows.slice(0, MAX_ENTRIES) if Challenge.loaded else _challenge_local()
		return
	if RaceDb.online_season.has(_track_id):
		entries = (RaceDb.online_season[_track_id]["rows"] as Array).slice(0, MAX_ENTRIES)
		from_server = true
	else:
		from_server = false
		entries = _local_season()


## Bez serveru: jen vlastní dnešní čas výzvy.
func _challenge_local() -> Array:
	if Challenge.best_today == INF:
		return []
	return [{"time": Challenge.best_today, "name": GameSettings.pilot_name, "date": "",
		"color": GameSettings.color_primary.to_html(false)}]


func _local_season() -> Array:
	var d := Time.get_datetime_dict_from_system()
	var start := Time.get_unix_time_from_datetime_dict({"year": d["year"], "month": d["month"], "day": 1,
		"hour": 0, "minute": 0, "second": 0})
	return RaceDb.top(_track_id, 1000).filter(func(r: Dictionary) -> bool: return int(r["ts"]) >= start).slice(0, MAX_ENTRIES)


## Označení sezóny pro nadpis tabulky, např. "12/2026".
func season_label() -> String:
	if challenge:
		return "VÝZVA DNE"
	var s := ""
	if RaceDb.online_season.has(_track_id):
		s = str(RaceDb.online_season[_track_id].get("season", ""))
	var p := s.split("-")
	if p.size() == 2:
		return "%d/%s" % [p[1].to_int(), p[0]]
	var d := Time.get_date_dict_from_system()
	return "%d/%d" % [d["month"], d["year"]]


## Index (0-based) vlastní jízdy `time` v zobrazené tabulce, nebo -1.
func index_of(time: float) -> int:
	for i in entries.size():
		if str(entries[i].get("name", "")) == GameSettings.pilot_name and absf(float(entries[i]["time"]) - time) < 0.0005:
			return i
	return -1


## Uloží čas do databáze (volitelně s ghostem jízdy). Vrací pořadí (0 = první místo) nebo -1, pokud se nevešel do TOP 10.
func add(time: float, ghost := {}) -> int:
	if challenge:
		challenge_result = Challenge.submit(time)
		entries = _challenge_local()
		from_server = false
		return index_of(time)
	RaceDb.add(_track_id, time, MAX_ENTRIES, ghost)
	# Do příchodu čerstvé sezónní tabulky (RaceDb ji stáhne po odeslání) ukaž lokální časy měsíce.
	entries = _local_season()
	from_server = false
	return index_of(time)
