extends Node
## Denní výzva: každý den (podle půlnoci v Praze) jedna trať s jedním modifikátorem jízdy.
## Trať i modifikátor se počítají z čísla dne (stejný vzorec má Worker), takže fungují i offline;
## žebříček dne je na serveru (`/api/challenge`) a hráč má jen jeden nejlepší čas za den.
## Místní stav (splněno dnes, série dní) je v user://challenge.cfg.

signal updated

const FILE := "user://challenge.cfg"
const URL := "https://apex-blitz.vladimir-madar.workers.dev/api/challenge"
const TRACKS := ["canyon_run", "undersea_run", "neon_run"]
const MODS := [
	{"id": "turbo", "name": "Turbo", "desc": "Nitro táhne dvakrát silněji"},
	{"id": "no_nitro", "name": "Bez nitra", "desc": "Zrychlovače ani drift nitro nedají"},
	{"id": "slippery", "name": "Kluzký asfalt", "desc": "Auto má skoro o polovinu menší grip"},
	{"id": "clean", "name": "Čistá jízda", "desc": "Tvrdší náraz = +1 s k času"},
]

var day := ""
var track := ""
var mod := ""
var rows: Array = []
var total := 0
## Žebříček dne je ze serveru (jinak jen místní stav).
var loaded := false
## Sekund do konce dne při posledním načtení (a kdy se načetlo).
var _remaining := 0
var _fetched_at := 0.0

# Místní stav.
var done_day := ""
var best_today := INF
## Nejlepší čas dne ještě nepotvrzený serverem (odeslání selhalo) – posílá se znovu.
var unsent := false
var streak := 0
var last_done_num := 0


func _ready() -> void:
	_load()
	_compute_local()
	get_tree().create_timer(1.5).timeout.connect(fetch)


# ---------------------------------------------------------------- výpočet dne

static func _last_sunday_unix(year: int, month: int) -> int:
	# Poslední neděle měsíce v 01:00 UTC (okamžik přechodu času v EU).
	for d in range(31, 24, -1):
		var ts := Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": d, "hour": 1, "minute": 0, "second": 0})
		if int(Time.get_datetime_dict_from_unix_time(ts)["weekday"]) == 0 and int(Time.get_datetime_dict_from_unix_time(ts)["month"]) == month:
			return ts
	return 0


## Posun českého času proti UTC v sekundách (letní/zimní čas).
static func prague_offset(unix: int) -> int:
	var y := int(Time.get_datetime_dict_from_unix_time(unix)["year"])
	return 7200 if unix >= _last_sunday_unix(y, 3) and unix < _last_sunday_unix(y, 10) else 3600


## Číslo dne (dny od 1. 1. 1970 podle kalendáře v Praze).
static func day_number(unix := -1) -> int:
	var u := int(Time.get_unix_time_from_system()) if unix < 0 else unix
	return floori((u + prague_offset(u)) / 86400.0)


static func track_of(n: int) -> String:
	return TRACKS[posmod(n, TRACKS.size())]


static func mod_of(n: int) -> String:
	return String(MODS[posmod(floori(n / float(TRACKS.size())), MODS.size())]["id"])


static func mod_info(id: String) -> Dictionary:
	for m: Dictionary in MODS:
		if m["id"] == id:
			return m
	return {"id": "", "name": "", "desc": ""}


## Výzva podle místních hodin (než odpoví server).
func _compute_local() -> void:
	var n := day_number()
	day = Time.get_date_string_from_unix_time(n * 86400)
	track = track_of(n)
	mod = mod_of(n)
	if done_day != day:
		best_today = INF


## Zbývá do půlnoci v Praze (s), podle posledního načtení ze serveru, jinak podle hodin telefonu.
func seconds_left() -> int:
	if _remaining > 0:
		return maxi(_remaining - int(Time.get_ticks_msec() / 1000.0 - _fetched_at), 0)
	var u := int(Time.get_unix_time_from_system())
	return (day_number(u) + 1) * 86400 - (u + prague_offset(u))


func left_text() -> String:
	var s := seconds_left()
	return "%d h %02d min" % [s / 3600, (s % 3600) / 60]


func done_today() -> bool:
	return done_day == day and best_today < INF


# ---------------------------------------------------------------- server

func fetch() -> void:
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if not (data is Dictionary) or not (data.get("rows") is Array):
			return
		day = str(data.get("day", day))
		track = str(data.get("track", track))
		mod = str(data.get("mod", mod))
		rows = data["rows"]
		total = int(data.get("total", 0))
		_remaining = int(data.get("remaining", 0))
		_fetched_at = Time.get_ticks_msec() / 1000.0
		loaded = true
		if done_day != day:
			best_today = INF
			unsent = false
		elif unsent and best_today < INF:
			_post(best_today)
		updated.emit())
	if http.request(URL) != OK:
		http.queue_free()


## Odešle nejlepší čas dne; 2xx nebo trvalé odmítnutí (4xx) ho vyřídí, jinak se zkusí znovu.
func _post(time: float) -> void:
	var payload := {"day": day, "track": track, "mod": mod, "time": time,
		"name": GameSettings.pilot_name, "color": GameSettings.color_primary.to_html(false)}
	var http := HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
		http.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and ((code >= 200 and code < 300) or (code >= 400 and code < 500 and code != 401 and code != 429)):
			unsent = false
			_save()
			if code >= 400:
				push_warning("Výzva dne: server čas odmítl (%d)" % code)
		fetch())
	var headers := Account.auth_headers()
	headers.append("Content-Type: application/json")
	if http.request(URL, headers, HTTPClient.METHOD_POST, JSON.stringify(payload)) != OK:
		http.queue_free()


## Zapíše dojetý čas: místní stav (splněno, série) a odeslání na server.
## Vrací {"first_today","improved","streak"} pro výpočet odměny.
func submit(time: float) -> Dictionary:
	var first := done_day != day or best_today == INF
	var improved := not first and time < best_today
	if first:
		var n := day_number()
		streak = streak + 1 if last_done_num == n - 1 else 1
		last_done_num = n
		done_day = day
		best_today = time
	elif improved:
		best_today = time
	_save()
	if first or improved:
		unsent = true
		_save()
		_post(time)
	return {"first_today": first, "improved": improved, "streak": streak}


## Spustí výzvu dne (trať a modifikátor si převezme závodní scéna).
func start(tree: SceneTree) -> void:
	if not loaded:
		_compute_local()
	GameSettings.challenge_track = track
	GameSettings.challenge_mod = mod
	GameSettings.tournament_id = ""
	GameSettings.tournament_k = -1
	tree.change_scene_to_file("res://scenes/sandbox/physics_sandbox.tscn")


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) != OK:
		return
	done_day = str(cfg.get_value("c", "done_day", ""))
	best_today = float(cfg.get_value("c", "best", INF))
	streak = int(cfg.get_value("c", "streak", 0))
	last_done_num = int(cfg.get_value("c", "last_num", 0))
	unsent = bool(cfg.get_value("c", "unsent", false))


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("c", "done_day", done_day)
	cfg.set_value("c", "best", best_today)
	cfg.set_value("c", "streak", streak)
	cfg.set_value("c", "unsent", unsent)
	cfg.set_value("c", "last_num", last_done_num)
	cfg.save(FILE)
