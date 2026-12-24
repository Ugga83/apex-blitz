extends Node
## Postup hráče: XP a úroveň, medaile za tratě (podle rekordu z Hall of Fame), odemykání kosmetiky
## (povrch laku, barva plamene), sezónní odznaky a upozornění „někdo tě předjel“.
## Ukládá se do user://progress.cfg; XP se synchronizuje s účtem (Account.queue_push).

signal changed
## Server vrátil nová upozornění na předjetí (viz `beaten`).
signal beaten_updated
## Server poslal pořadí a hranice medailí tratě (viz RaceDb.rank_info).
signal rank_changed(track_id: String)

const FILE := "user://progress.cfg"
const BASE := "https://apex-blitz.vladimir-madar.workers.dev/api"
const MAX_LEVEL := 30

const MEDAL_NAMES := ["", "Bronz", "Stříbro", "Zlato"]
const MEDAL_COLORS := [Color(1, 1, 1), Color("cd7f32"), Color("c9d2dc"), Color("ffd24a")]
## Průběžné medaile týdenní tratě dává server podle pořadí (RaceDb.rank_info): zlato nejlepších 10 % hráčů na trati,
## stříbro 25 %, bronz 50 %, jen při aspoň 4 hráčích. Po skončení týdne k nim přibydou konečné medaile TOP 3 (`podium`).
## Kolik XP stojí medaile (kumulativně: zlato dá celých 140, i když bronz byl dřív).
const MEDAL_XP := [0, 20, 60, 140]

const XP_RUN := 40
const XP_PERSONAL_BEST := 50
const XP_WORLD_RECORD := 200

## Povrchy laku (materiál karoserie). `level` = potřebná úroveň.
const FINISHES := [
	{"name": "Lesklý", "level": 1, "metal": 0.35, "rough": 0.3, "coat": 1.0},
	{"name": "Matný", "level": 3, "metal": 0.0, "rough": 1.0, "coat": 0.0, "tint": Color(0.72, 0.72, 0.72), "glow": Color(0.02, 0.02, 0.02), "rim": 0.0},
	{"name": "Metalický", "level": 5, "metal": 1.0, "rough": 0.3, "coat": 1.0, "tint": Color(1.25, 1.25, 1.25), "glow": Color(0.0, 0.0, 0.0), "rim": 1.0},
	{"name": "Perleťový", "level": 8, "metal": 0.6, "rough": 0.12, "coat": 1.0, "tint": Color(1.3, 1.3, 1.35), "glow": Color(0.30, 0.22, 0.38), "rim": 1.0, "rim_tint": 0.0},
	{"name": "Chrom", "level": 12, "metal": 1.0, "rough": 0.05, "coat": 1.0, "mono": 0.9, "tint": Color(0.78, 0.83, 0.9), "glow": Color(0.05, 0.06, 0.08), "rim": 1.0, "rim_tint": 0.0},
	{"name": "Zlatý lesk", "level": 18, "metal": 1.0, "rough": 0.18, "coat": 1.0, "tint": Color(1.5, 1.15, 0.45), "glow": Color(0.55, 0.38, 0.05), "rim": 1.0, "rim_tint": 0.2},
]
## Karoserie formule (uzel ve formula.glb). `level` = potřebná úroveň.
const BODIES := [
	{"name": "Klasik", "level": 1, "node": "body"},
	{"name": "Retro", "level": 7, "node": "body_1"},
	{"name": "Šíp", "level": 10, "node": "body_2"},
	{"name": "Prototyp", "level": 15, "node": "body_3"},
]
## Barvy plamene z výfuků (nitro). `level` = úroveň; `tier` = sezónní odznak (1 zlato, 2 stříbro, 3 bronz).
const FLAMES := [
	{"name": "Oheň", "level": 1, "a": Color(1.0, 0.85, 0.5, 0.9), "b": Color(1.0, 0.4, 0.06, 0.7), "c": Color(0.5, 0.1, 0.05, 0.0)},
	{"name": "Modrý", "level": 2, "a": Color(0.45, 0.85, 1.0, 1.0), "b": Color(0.1, 0.4, 1.0, 0.95), "c": Color(0.05, 0.1, 0.5, 0.0)},
	{"name": "Zelený", "level": 4, "a": Color(0.5, 1.0, 0.5, 1.0), "b": Color(0.1, 1.0, 0.2, 0.95), "c": Color(0.04, 0.4, 0.1, 0.0)},
	{"name": "Fialový", "level": 6, "a": Color(0.9, 0.5, 1.0, 1.0), "b": Color(0.65, 0.1, 1.0, 0.95), "c": Color(0.25, 0.05, 0.5, 0.0)},
	{"name": "Růžový", "level": 9, "a": Color(1.0, 0.55, 0.8, 1.0), "b": Color(1.0, 0.1, 0.5, 0.95), "c": Color(0.5, 0.05, 0.25, 0.0)},
	{"name": "Bronzová sezóna", "tier": 3, "a": Color(1.0, 0.85, 0.65, 0.9), "b": Color(0.8, 0.45, 0.15, 0.75), "c": Color(0.35, 0.15, 0.03, 0.0)},
	{"name": "Stříbrná sezóna", "tier": 2, "a": Color(1.0, 1.0, 1.0, 0.95), "b": Color(0.7, 0.78, 0.88, 0.8), "c": Color(0.3, 0.35, 0.45, 0.0)},
	{"name": "Zlatá sezóna", "tier": 1, "a": Color(1.0, 0.98, 0.7, 0.95), "b": Color(1.0, 0.8, 0.15, 0.8), "c": Color(0.5, 0.35, 0.02, 0.0)},
]
const TIER_NAMES := ["", "zlato", "stříbro", "bronz"]

var xp := 0
## Už vyplacené odměny za turnaje (klíče "m:<kód>:<kolo>" zápas, "t:<kód>" umístění).
var t_claimed: Array = []
## Nejlepší medaile na trati: track_id -> 0..3.
var medals: Dictionary = {}
## Rekord tratě (z Hall of Fame; poslední známý): track_id -> čas.
var ref_time: Dictionary = {}
## Čas (unix), do kterého hráč upozornění na předjetí už viděl.
var seen_ts := 0
## Upozornění: [{"track","name","time","my_time","ts"}], nejnovější první, max. jedno na trať.
var beaten: Array = []
## Výsledky uplynulých sezón: [{"season","rank","total","score","tracks","tier"}], nejnovější první
## (tier 1 zlato, 2 stříbro, 3 bronz, 0 = bez odznaku; odznak chce aspoň 4 odjeté tratě ze 7).
var badges: Array = []
## Kolikrát se která trať rozjela (lokální počítadlo; stejné počty drží server, tabulka track_plays).
var plays: Dictionary = {}
## Konečné medaile TOP 3 za uzavřené týdny: [{season, track, place, total, time}] (ze serveru, `GET /api/badges`).
var podium: Array = []
## Počítadla odznaků stylu: {"clean": počet čistých jízd, "weeks": {sezóna: maska odjetých tratí}}.
var style: Dictionary = {}


func _ready() -> void:
	_load()
	RaceDb.online_updated.connect(_on_online)
	RaceDb.rank_updated.connect(_on_rank)
	Account.changed.connect(_on_account)
	_clamp_cosmetics()
	# Rekordy tratí (pro medaile) a upozornění si hra stáhne krátce po startu.
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		for t: Dictionary in TrackLayouts.weekly():
			if not ref_time.has(str(t["id"])) or str(t["id"]) == GameSettings.selected_track:
				RaceDb.fetch_online(str(t["id"]))
		fetch_badges())


# ---------------------------------------------------------------- úroveň

static func xp_for_level(level: int) -> int:
	return 60 * (level - 1) * level


func level(x := -1) -> int:
	var v := xp if x < 0 else x
	var l := 1
	while l < MAX_LEVEL and v >= xp_for_level(l + 1):
		l += 1
	return l


## Podíl postupu na další úroveň (0..1) a text „aktuální / potřebné“.
func level_fraction() -> float:
	var l := level()
	if l >= MAX_LEVEL:
		return 1.0
	var a := xp_for_level(l)
	return float(xp - a) / float(xp_for_level(l + 1) - a)


func level_text() -> String:
	var l := level()
	if l >= MAX_LEVEL:
		return "%d XP" % xp
	return "%d / %d XP" % [xp, xp_for_level(l + 1)]


# ---------------------------------------------------------------- medaile

## Čas potřebný pro medaili (0 = trať neznáme).
func medal_time(track_id: String, medal: int) -> float:
	var cut: Array = RaceDb.rank_info.get(track_id, {}).get("cut", [])
	return float(cut[medal - 1]) if cut.size() == 3 and medal >= 1 and medal <= 3 else 0.0


func medal_for(track_id: String, t: float) -> int:
	for m in [3, 2, 1]:
		var mt := medal_time(track_id, m)
		if mt > 0.0 and t <= mt:
			return m
	return 0


## Nejbližší medaile, kterou hráč se svým nejlepším časem `best` ještě nemá (0 = má všechny / nic neznáme).
func next_medal(track_id: String, best: float) -> int:
	for m in [1, 2, 3]:
		var mt := medal_time(track_id, m)
		if mt > 0.0 and best > mt:
			return m
	return 0


func best_medal(track_id: String) -> int:
	return int(medals.get(track_id, 0))


## Server poslal pořadí na týdenní trati: vyšší průběžná medaile se zapíše (a dostane XP rozdíl).
func _on_rank(track_id: String) -> void:
	var m := int(RaceDb.rank_info.get(track_id, {}).get("medal", 0))
	var old := best_medal(track_id)
	if m > old:
		medals[track_id] = m
		if old == 0:
			Achievements.add_count("medals")
		_grant([[String(MEDAL_NAMES[m]).to_lower(), MEDAL_XP[m] - MEDAL_XP[old]]])
	rank_changed.emit(track_id)


## Konečné medaile TOP 3 [zlato, stříbro, bronz] za všechny uzavřené týdny.
func podium_counts() -> Array:
	var c := [0, 0, 0]
	for m: Dictionary in podium:
		var p := int(m.get("place", 0))
		if p >= 1 and p <= 3:
			c[p - 1] += 1
	return c


# ---------------------------------------------------------------- odznaky stylu (lokální)

## Odznaky za styl jízdy: id, název, popis, prahy [bronz, stříbro, zlato].
const STYLE_BADGES := [
	{"id": "clean", "name": "Čistá jízda", "desc": "dojeď bez nárazu", "steps": [1, 10, 50]},
	{"id": "full", "name": "Plná sezóna", "desc": "odjeď všech 7 tratí v jednom týdnu", "steps": [1, 3, 8]},
	{"id": "streak", "name": "Stálice", "desc": "týdnů v řadě s odjetou jízdou", "steps": [2, 4, 8]},
]


## Hodnota počítadla odznaku (čisté jízdy / plné týdny / nejdelší série týdnů).
func style_value(id: String) -> int:
	match id:
		"clean":
			return int(style.get("clean", 0))
		"full":
			var n := 0
			for k: Variant in style.get("weeks", {}):
				if int(style["weeks"][k]) == 127:
					n += 1
			return n
		"streak":
			return _longest_streak()
	return 0


## 0 = žádný, 1 bronz, 2 stříbro, 3 zlato.
func style_tier(id: String) -> int:
	var v := style_value(id)
	var tier := 0
	for b: Dictionary in STYLE_BADGES:
		if b["id"] == id:
			for i in 3:
				if v >= int(b["steps"][i]):
					tier = i + 1
	return tier


func _longest_streak() -> int:
	var seasons: Array = []
	for k: Variant in style.get("weeks", {}):
		seasons.append(int(k))
	seasons.sort()
	var best := 0
	var run := 0
	var prev := -10
	for sn: int in seasons:
		run = run + 1 if sn == prev + 1 else 1
		best = maxi(best, run)
		prev = sn
	return best


## Po dojetí jízdy zapíše styl a vrátí texty nově získaných odznaků.
func _note_finish(track_id: String, clean: bool) -> Array:
	var before := {}
	for b: Dictionary in STYLE_BADGES:
		before[b["id"]] = style_tier(b["id"])
	if clean:
		style["clean"] = int(style.get("clean", 0)) + 1
	var w := Season.parse(track_id)
	if not w.is_empty():
		var weeks: Dictionary = style.get("weeks", {})
		var sn := int(w["season"])
		weeks[sn] = int(weeks.get(sn, 0)) | (1 << int(w["index"]))
		style["weeks"] = weeks
	var out: Array = []
	for b: Dictionary in STYLE_BADGES:
		var t := style_tier(b["id"])
		if t > int(before[b["id"]]):
			out.append("%s (%s)" % [b["name"], String(MEDAL_NAMES[t]).to_lower()])
	_save()
	return out


func _on_online(track_id: String) -> void:
	var rows: Array = RaceDb.online.get(track_id, {}).get("rows", [])
	if rows.is_empty():
		return
	var t := float(rows[0].get("time", 0.0))
	if t > 0.0 and absf(t - float(ref_time.get(track_id, 0.0))) > 0.0001:
		ref_time[track_id] = t
		_save()
		changed.emit()


# ---------------------------------------------------------------- odměny za jízdu

## Odměna za dojetou jízdu na běžné trati. `new_pb` = osobní rekord tratě.
## Vrací slovník pro výsledkovou obrazovku (viz `_finish_reward`).
func award_race(track_id: String, t: float, new_pb: bool, clean := false) -> Dictionary:
	var parts: Array = [["jízda", XP_RUN]]
	if new_pb:
		parts.append(["rekord", XP_PERSONAL_BEST])
	var old_medal := best_medal(track_id)
	var ref := float(ref_time.get(track_id, 0.0))
	# Rekord světa: lepší než nejlepší čas na serveru, nebo první čas na trati, jejíž tabulku jsme už načetli (je prázdná).
	var world_record := (ref > 0.0 and t < ref - 0.0005) or (ref <= 0.0 and RaceDb.online.has(track_id))
	# Medaile jde jen podle času; rekord světa je zvláštní údaj a bonus XP, medaili nepřepisuje.
	var medal := medal_for(track_id, t)
	if world_record:
		parts.append(["světový rekord", XP_WORLD_RECORD])
	var new_medal := maxi(medal, old_medal)
	if new_medal > old_medal:
		medals[track_id] = new_medal
		if old_medal == 0:
			Achievements.add_count("medals")
		parts.append([String(MEDAL_NAMES[new_medal]).to_lower(), MEDAL_XP[new_medal] - MEDAL_XP[old_medal]])
	var out := _grant(parts)
	out["medal"] = medal
	out["medal_up"] = new_medal > old_medal
	out["world_record"] = world_record
	out["badges"] = _note_finish(track_id, clean)
	# Co chybí do další medaile (podle času této jízdy).
	var nxt := next_medal(track_id, t)
	if nxt > 0:
		out["next_medal"] = nxt
		out["next_gap"] = t - medal_time(track_id, nxt)
	return out


## Odměna za denní výzvu. `res` = výsledek Challenge.submit (first_today, improved, streak).
func award_challenge(res: Dictionary) -> Dictionary:
	var parts: Array = []
	if res.get("first_today", false):
		parts.append(["výzva dne", 80])
		var streak := int(res.get("streak", 1))
		if streak > 1:
			parts.append(["série %d dní" % streak, 10 * mini(streak, 7)])
	elif res.get("improved", false):
		parts.append(["lepší čas", 30])
	else:
		parts.append(["jízda", 15])
	var out := _grant(parts)
	out["medal"] = 0
	out["challenge"] = true
	return out


## XP navíc mimo jízdu (úspěchy): `parts` = [[důvod, XP], ...].
## XP za turnaj: vyplatí se jednou za klíč; vrací výsledek `_grant` (prázdný, když už bylo vyplaceno).
func claim_tournament(keys: Array, parts: Array) -> Dictionary:
	var fresh := false
	for k in keys:
		if not t_claimed.has(k):
			t_claimed.append(k)
			fresh = true
	if not fresh or parts.is_empty():
		return {}
	if t_claimed.size() > 300:
		t_claimed = t_claimed.slice(t_claimed.size() - 300)
	return _grant(parts)


func grant_bonus(parts: Array) -> void:
	_grant(parts)


func _grant(parts: Array) -> Dictionary:
	var total := 0
	for p: Array in parts:
		total += int(p[1])
	var before := level()
	xp += total
	var after := level()
	_save()
	Account.queue_push()
	changed.emit()
	var unlocks: Array = []
	for l in range(before + 1, after + 1):
		for f: Dictionary in BODIES:
			if int(f.get("level", 0)) == l:
				unlocks.append("karoserie " + String(f["name"]))
		for f: Dictionary in FINISHES:
			if int(f.get("level", 0)) == l:
				unlocks.append("lak " + String(f["name"]))
		for f: Dictionary in FLAMES:
			if int(f.get("level", 0)) == l:
				unlocks.append("plamen " + String(f["name"]))
	return {"xp": total, "parts": parts, "level": after, "level_up": after > before,
		"unlocks": unlocks, "medal": 0, "medal_up": false}


# ---------------------------------------------------------------- odemykání kosmetiky

## Nejlepší sezónní odznak (1 zlato … 3 bronz), 0 = žádný.
## Zapíše rozjetí tratě (lokálně i na server).
func count_play(track_id: String) -> void:
	plays[track_id] = int(plays.get(track_id, 0)) + 1
	_save()
	RaceDb.log_play(track_id)


func badge_tier() -> int:
	var best := 0
	for b: Dictionary in badges:
		var t := int(b.get("tier", 0))
		if t > 0 and (best == 0 or t < best):
			best = t
	return best


func body_unlocked(i: int) -> bool:
	return i >= 0 and i < BODIES.size() and level() >= int(BODIES[i].get("level", 1))


func finish_unlocked(i: int) -> bool:
	return i >= 0 and i < FINISHES.size() and level() >= int(FINISHES[i].get("level", 1))


func flame_unlocked(i: int) -> bool:
	if i < 0 or i >= FLAMES.size():
		return false
	var f: Dictionary = FLAMES[i]
	if f.has("tier"):
		var bt := badge_tier()
		return bt > 0 and bt <= int(f["tier"])
	return level() >= int(f.get("level", 1))


## Popisek zamčené položky: „Lv 5“ nebo „TOP 3 sezóny“.
static func lock_text(item: Dictionary) -> String:
	if item.has("tier"):
		return "sezóna: " + String(TIER_NAMES[int(item["tier"])])
	return "Lv %d" % int(item.get("level", 1))


## Zamčený vzhled (např. po přepnutí účtu) se vrátí na výchozí.
func _clamp_cosmetics() -> void:
	var dirty := false
	if not body_unlocked(GameSettings.body):
		GameSettings.body = 0
		dirty = true
	if not finish_unlocked(GameSettings.finish):
		GameSettings.finish = 0
		dirty = true
	if not flame_unlocked(GameSettings.flame):
		GameSettings.flame = 0
		dirty = true
	if dirty:
		GameSettings.save()


# ---------------------------------------------------------------- účet a server

func _on_account() -> void:
	if Account.logged_in():
		check_beaten()
		fetch_badges()


## Přijme profil ze serveru: XP se bere vyšší z obou stran.
func apply_server(u: Dictionary) -> void:
	var sx := int(u.get("xp", 0))
	if sx > xp:
		xp = sx
		_save()
		changed.emit()
	elif xp > sx:
		Account.queue_push()
	_clamp_cosmetics()


## Zeptá se serveru, kdo hráče od poslední návštěvy předjel (jen s účtem).
func check_beaten() -> void:
	if not Account.logged_in():
		return
	if seen_ts == 0:
		seen_ts = int(Time.get_unix_time_from_system())  # první spuštění: nic neukazovat
		_save()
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
			beaten = data["rows"]
			beaten_updated.emit())
	if http.request("%s/beaten?since=%d" % [BASE, seen_ts], Account.auth_headers()) != OK:
		http.queue_free()


## Hráč upozornění viděl / klepl na něj: příště se už neukáže.
func dismiss_beaten() -> void:
	seen_ts = int(Time.get_unix_time_from_system())
	beaten = []
	_save()
	beaten_updated.emit()


func fetch_badges() -> void:
	if not Account.logged_in():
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
			badges = data["rows"]
			if data.get("medals") is Array:
				podium = data["medals"]
			_save()
			changed.emit())
	if http.request(BASE + "/badges", Account.auth_headers()) != OK:
		http.queue_free()


# ---------------------------------------------------------------- ukládání

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) != OK:
		return
	xp = int(cfg.get_value("p", "xp", 0))
	medals = cfg.get_value("p", "medals", {})
	ref_time = cfg.get_value("p", "ref", {})
	seen_ts = int(cfg.get_value("p", "seen_ts", 0))
	badges = cfg.get_value("p", "badges", [])
	plays = cfg.get_value("p", "plays", {})
	podium = cfg.get_value("p", "podium", [])
	style = cfg.get_value("p", "style", {})
	t_claimed = cfg.get_value("p", "t_claimed", [])
	var cur := Season.number()
	for k: String in medals.keys():
		var mw := Season.parse(k)
		if not mw.is_empty() and int(mw["season"]) < cur:
			medals.erase(k)  # průběžné medaile platí jen v týdnu, kdy se trať jede
	for k: String in ref_time.keys():
		var w := Season.parse(k)
		if not w.is_empty() and int(w["season"]) < cur - 1:
			ref_time.erase(k)  # rekordy dávných týdenních tratí už nikdo nepotřebuje


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("p", "xp", xp)
	cfg.set_value("p", "medals", medals)
	cfg.set_value("p", "ref", ref_time)
	cfg.set_value("p", "seen_ts", seen_ts)
	cfg.set_value("p", "badges", badges)
	cfg.set_value("p", "plays", plays)
	cfg.set_value("p", "podium", podium)
	cfg.set_value("p", "style", style)
	cfg.set_value("p", "t_claimed", t_claimed)
	cfg.save(FILE)
