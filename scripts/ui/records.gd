class_name Records
extends RefCounted
## Tabulka nejlepších časů jedné tratě (TOP 10). Tenká vrstva nad databází RaceDb
## (user://race_db.json), která drží i jméno pilota, barvu formule a datum.

const MAX_ENTRIES := 10

## Každý záznam: {"time": float, "date": String, "name": String, "color": String}, od nejrychlejšího.
var entries: Array = []
var _track_id := ""


func _init(track_id: String) -> void:
	_track_id = track_id
	entries = RaceDb.top(track_id, MAX_ENTRIES)


## Uloží čas do databáze (volitelně s ghostem jízdy). Vrací pořadí (0 = první místo) nebo -1, pokud se nevešel do TOP 10.
func add(time: float, ghost := {}) -> int:
	var rank := RaceDb.add(_track_id, time, MAX_ENTRIES, ghost)
	entries = RaceDb.top(_track_id, MAX_ENTRIES)
	return rank
