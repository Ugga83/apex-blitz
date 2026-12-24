extends Node
## Úspěchy: katalog, počítadla a stupně bronz / stříbro / zlato. Počítadla jsou lokální (user://achievements.cfg),
## úspěchy z turnajů spočítá server (`/api/tournament/achv`), ostatní vycházejí z `Progress` (odznaky stylu,
## medaile za umístění, sezóny). Dosažené stupně a zvolený titul se ukládají k účtu (`users.stats`) a vidí je přátelé.
## Ikony generuje `python tools/gen_achievements.py` (resources/achievements/<id>_<stupeň>.png).

signal changed

const FILE := "user://achievements.cfg"
const BASE := "https://apex-blitz.vladimir-madar.workers.dev/api/tournament/achv"
const XP_TIER := [0, 20, 60, 140]
const ROMAN := ["", "I", "II", "III"]

## id, skupina, název, popis, prahy [bronz, stříbro, zlato], `hidden` = popis až po získání.
const CATALOG := [
	{"id": "km", "group": "Závodění", "name": "Kilometrovník", "desc": "ujeď kilometrů v cíli", "steps": [100, 1000, 10000]},
	{"id": "records", "group": "Závodění", "name": "Rekordman", "desc": "osobní rekordy na týdenních tratích", "steps": [5, 25, 100]},
	{"id": "boost", "group": "Závodění", "name": "Nitro maniak", "desc": "sebraných zrychlovačů", "steps": [50, 500, 5000]},
	{"id": "clean", "group": "Závodění", "name": "Čistá jízda", "desc": "dojetí bez nárazu", "steps": [1, 10, 50]},
	{"id": "ghost", "group": "Závodění", "name": "Duch", "desc": "porazit vlastní rekord o víc než 2 s", "steps": [1, 5, 20]},
	{"id": "medals", "group": "Sezóna", "name": "Medailista", "desc": "týdenních medailí", "steps": [3, 20, 60]},
	{"id": "podium", "group": "Sezóna", "name": "Na bedně", "desc": "konečné TOP 3 na trati", "steps": [1, 5, 20]},
	{"id": "king", "group": "Sezóna", "name": "Král týdne", "desc": "TOP 3 celé sezóny", "steps": [1, 3, 8]},
	{"id": "full", "group": "Sezóna", "name": "Plná sezóna", "desc": "všech 7 tratí v jednom týdnu", "steps": [1, 3, 8]},
	{"id": "streak", "group": "Sezóna", "name": "Stálice", "desc": "týdnů v řadě s jízdou", "steps": [2, 4, 8]},
	{"id": "played", "group": "Turnaje", "name": "Účastník", "desc": "dohraných turnajů", "steps": [1, 5, 20]},
	{"id": "won", "group": "Turnaje", "name": "Šampion", "desc": "vyhraných turnajů", "steps": [1, 3, 10]},
	{"id": "unbeaten", "group": "Turnaje", "name": "Neporažený", "desc": "1. místo na všech tratích poháru", "steps": [1, 3, 5]},
	{"id": "founded", "group": "Turnaje", "name": "Zakladatel", "desc": "dohraný turnaj, který jsi založil (4+ hráči)", "steps": [1, 5, 15]},
	{"id": "comeback", "group": "Turnaje", "name": "Obrat", "desc": "vyhraný pohár bez vítězné trati", "steps": [1, 5, 20]},
]

var counts: Dictionary = {}   ## km_m, records, boost, medals, ghost
var tour: Dictionary = {}     ## played, won, unbeaten, founded, comeback (ze serveru)
var tiers_seen: Dictionary = {}  ## id -> nejvyšší už oznámený stupeň
var title := ""               ## id úspěchu zvolený jako titul
var _initialized := false     ## po prvním spuštění se jen dorovnal stav (bez hlášení a XP za dřívější výkony)
var _new: Array = []          ## texty o nově získaných stupních (zobrazí je cíl závodu)


func _ready() -> void:
	_load()
	Progress.changed.connect(_check)
	Account.changed.connect(func() -> void:
		if Account.logged_in():
			fetch_tournament())
	if Account.logged_in():
		fetch_tournament()
	_check(true)
	_initialized = true
	_save()


func by_id(id: String) -> Dictionary:
	for a: Dictionary in CATALOG:
		if a["id"] == id:
			return a
	return {}


func icon(id: String, tier: int) -> Texture2D:
	var p := "res://resources/achievements/%s_%d.png" % [id, clampi(tier, 0, 3)]
	return load(p) as Texture2D if ResourceLoader.exists(p) else null


func value(id: String) -> int:
	match id:
		"km": return int(float(counts.get("km_m", 0.0)) / 1000.0)
		"records", "boost", "medals", "ghost": return int(counts.get(id, 0))
		"clean", "full", "streak": return Progress.style_value(id)
		"podium":
			var pc := Progress.podium_counts()
			return int(pc[0]) + int(pc[1]) + int(pc[2])
		"king":
			var n := 0
			for b: Dictionary in Progress.badges:
				if int(b.get("tier", 0)) > 0:
					n += 1
			return n
		"played", "won", "unbeaten", "founded", "comeback": return int(tour.get(id, 0))
	return 0


func tier(id: String) -> int:
	var a := by_id(id)
	if a.is_empty():
		return 0
	var v := value(id)
	var t := 0
	for i in 3:
		if v >= int(a["steps"][i]):
			t = i + 1
	return t


## id -> stupeň pro všechny úspěchy s aspoň bronzem (to se ukládá k účtu a ukazuje přátelům).
func tiers() -> Dictionary:
	var out := {}
	for a: Dictionary in CATALOG:
		var t := tier(str(a["id"]))
		if t > 0:
			out[a["id"]] = t
	return out


func title_text(id := "", t := -1) -> String:
	var tid := title if id == "" else id
	var a := by_id(tid)
	if a.is_empty():
		return ""
	var tt := tier(tid) if t < 0 else t
	return "" if tt <= 0 else "%s %s" % [a["name"], ROMAN[tt]]


## Text s popisem a postupem úspěchu (po klepnutí na ikonu).
func detail(id: String) -> String:
	var a := by_id(id)
	if a.is_empty():
		return ""
	var t := tier(id)
	var v := value(id)
	var s := "%s%s  ·  %s" % [a["name"], " " + ROMAN[t] if t > 0 else "", a["desc"]]
	if t < 3:
		s += "  ·  %d / %d" % [v, int(a["steps"][t])]
	else:
		s += "  ·  %d (splněno)" % v
	return s


## Údaje pro server: dosažené stupně a titul.
func stats_json() -> String:
	return JSON.stringify({"ach": tiers(), "title": title_text()})


# ---------------------------------------------------------------- počítadla

func add_distance_m(m: float) -> void:
	counts["km_m"] = float(counts.get("km_m", 0.0)) + m
	_save_and_check()


func add_boost() -> void:
	counts["boost"] = int(counts.get("boost", 0)) + 1  # ukládá se při dalším zápisu (konec jízdy)


func add_count(id: String, n := 1) -> void:
	counts[id] = int(counts.get(id, 0)) + n
	_save_and_check()


## Nově získané stupně od posledního odebrání (pro hlášení v cíli).
func take_new() -> Array:
	var out := _new.duplicate()
	_new.clear()
	return out


func _save_and_check() -> void:
	_save()
	_check()


## Porovná stupně s uloženými; nový stupeň dá XP a hlášení. `silent` = první načtení (jen dorovná stav).
func _check(silent := false) -> void:
	var granted: Array = []
	var dirty := false
	for a: Dictionary in CATALOG:
		var id := str(a["id"])
		var t := tier(id)
		var seen := int(tiers_seen.get(id, 0))
		if t > seen:
			tiers_seen[id] = t
			dirty = true
			if _initialized and not silent:
				_new.append("%s %s" % [a["name"], ROMAN[t]])
				granted.append([str(a["name"]), int(XP_TIER[t]) - int(XP_TIER[seen])])
	if dirty:
		_save()
		changed.emit()
		Account.queue_push()
	if not granted.is_empty():
		# XP za stupeň se připíše bez nového kolečka kontroly (Progress.changed by ho spustilo znovu, což nevadí).
		Progress.grant_bonus(granted)


func set_title(id: String) -> void:
	title = id
	_save()
	changed.emit()
	Account.queue_push()


## Získané úspěchy (id), z nichž lze vybrat titul.
func earned_ids() -> Array:
	var out: Array = []
	for a: Dictionary in CATALOG:
		if tier(str(a["id"])) > 0:
			out.append(a["id"])
	return out


func cycle_title() -> void:
	var ids := earned_ids()
	if ids.is_empty():
		return
	var i := ids.find(title)
	set_title("" if i == ids.size() - 1 else str(ids[i + 1]))


# ---------------------------------------------------------------- server

func fetch_tournament() -> void:
	if not Account.logged_in():
		return
	var http := HTTPRequest.new()
	http.timeout = 20.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary:
			tour = data
			_save()
			_check())
	if http.request(BASE, Account.auth_headers()) != OK:
		http.queue_free()


# ---------------------------------------------------------------- ukládání

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) != OK:
		return
	counts = cfg.get_value("a", "counts", {})
	tour = cfg.get_value("a", "tour", {})
	tiers_seen = cfg.get_value("a", "seen", {})
	title = str(cfg.get_value("a", "title", ""))
	_initialized = bool(cfg.get_value("a", "init", false))


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("a", "counts", counts)
	cfg.set_value("a", "tour", tour)
	cfg.set_value("a", "seen", tiers_seen)
	cfg.set_value("a", "title", title)
	cfg.set_value("a", "init", _initialized)
	cfg.save(FILE)
