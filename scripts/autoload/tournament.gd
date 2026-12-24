extends Node
## Soukromé asynchronní turnaje (pozvánkový kód), vyžadují účet. Zakládá se jen **Pohár** (`kind = "cup"`,
## server/cup.js): 3 tratě, 5 pokusů na trať, body za pořadí, tabulka vidět průběžně. Starší formáty
## (`duel` = zápasy, `league` = časovka) jdou dohrát, viz server/tournament.js.
## `current` = poslední načtený turnaj: {id, name, tracks, max_players, end_ts, closed, owner, joined, me,
## rows: [{id, name, color, points, w, d, l, rank, times{track: čas}, total}], matrix{a: {b: "W"/"L"/"D"/null}}}.

signal updated
signal mine_updated
signal failed(message: String)
signal xp_gained(text: String)
## Výsledek odeslání jízdy poháru (pro obrazovku v cíli): "" = zapsáno, jinak text chyby.
signal cup_sent(error: String)

const CUP_TRIES := 5
const CUP_DAYS := [1, 3, 7]

## XP za zápas: výhra / remíza / prohra; za umístění v turnaji 1. / 2. / 3. / ostatní.
const XP_MATCH := {"W": 60, "D": 30, "L": 20}
const XP_PLACE := [300, 180, 100]
const XP_PLACE_OTHER := 40

const BASE := "https://apex-blitz.vladimir-madar.workers.dev/api/tournament"
const FILE := "user://tournament.cfg"

var current: Dictionary = {}
var mine: Array = []
## Kód naposledy otevřeného turnaje (menu ho při návratu ze závodu otevře znovu).
var last_id := ""
## Naposledy vyplacená odměna (obrazovka v cíli ji ukáže a vymaže).
var last_reward: Dictionary = {}


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		last_id = str(cfg.get_value("t", "last", ""))


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("t", "last", last_id)
	cfg.save(FILE)


func _call(method: int, url: String, body: Variant, cb: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, bytes: PackedByteArray) -> void:
		http.queue_free()
		var ok := result == HTTPRequest.RESULT_SUCCESS
		var text := bytes.get_string_from_utf8() if ok else ""
		cb.call(code if ok else 0, JSON.parse_string(text) if text.begins_with("{") else null))
	var headers := Account.auth_headers()
	headers.append("Content-Type: application/json")
	var payload := "" if body == null else JSON.stringify(body)
	if http.request(url, headers, method, payload) != OK:
		http.queue_free()
		cb.call(0, null)


static func error_text(code: int, data: Variant) -> String:
	var e := str(data.get("error", "")) if data is Dictionary else ""
	match e:
		"not_found": return "Turnaj s tímto kódem neexistuje."
		"full": return "Turnaj je plný."
		"closed": return "Turnaj už skončil."
		"auth": return "Přihlas se účtem Google (Nastavení)."
		"too_many": return "Máš už 5 běžících turnajů."
		"rejected": return "Server tento čas odmítl."
		"not_member": return "Nejsi členem turnaje."
		"not_owner": return "To může jen zakladatel turnaje."
		"few_players": return "Na zahájení jsou potřeba aspoň 2 hráči."
		"bye": return "V tomto kole máš volno."
		"match_done": return "Zápas už je rozhodnutý."
		"already_started": return "Tato jízda už začala (restart neexistuje)."
		"no_tries": return "Na téhle trati už nemáš žádný pokus."
		"no_attempt": return "Tenhle pokus už byl započítán."
		"ghost_required": return "Server tento čas odmítl."
	return "Server není dostupný." if code == 0 else "Chyba serveru (%d)." % code


func _apply(code: int, data: Variant) -> bool:
	if code == 200 and data is Dictionary and data.has("rows") and data.has("id"):
		current = data
		last_id = str(data["id"])
		_save()
		_claim_rewards()
		updated.emit()
		return true
	failed.emit(error_text(code, data))
	return false


## `quiet` = automatické obnovení: bez hlášení chyb a bez překreslení, když se data nezměnila.
## Vyplatí XP za dohrané zápasy a za konečné umístění (každé jen jednou na zařízení).
func _claim_rewards() -> void:
	var kind := str(current.get("kind", ""))
	if kind == "cup":
		_claim_cup()
		return
	if kind != "duel" or str(current.get("status", "")) != "running":
		return
	var tid := str(current.get("id", ""))
	var keys: Array = []
	var parts: Array = []
	for m: Dictionary in current.get("mine", []):
		if not bool(m.get("done", false)):
			continue
		var key := "m:%s:%d" % [tid, int(m.get("round", 0))]
		if Progress.t_claimed.has(key):
			continue
		var res := str(m.get("result", "L"))
		keys.append(key)
		parts.append(["zápas vs %s" % str(m.get("opp_name", "?")), int(XP_MATCH.get(res, 20))])
	var me := my_row()
	if bool(current.get("finished", false)) and not me.is_empty() and int(me.get("played", 0)) > 0:
		var key := "t:" + tid
		if not Progress.t_claimed.has(key):
			var rank := int(me.get("rank", 99))
			keys.append(key)
			parts.append(["%d. místo v turnaji" % rank, int(XP_PLACE[rank - 1]) if rank <= 3 else XP_PLACE_OTHER])
	var r := Progress.claim_tournament(keys, parts)
	if r.is_empty():
		return
	last_reward = r
	xp_gained.emit("+%d XP za turnaj" % int(r.get("xp", 0)))


## XP za konečné umístění v poháru (jen když jsem jel a měl jsem soupeře), jednou na zařízení.
func _claim_cup() -> void:
	var me := my_row()
	if not bool(current.get("finished", false)) or me.is_empty() or (me.get("times", {}) as Dictionary).is_empty():
		return
	var rode := 0
	for r: Dictionary in current.get("rows", []):
		if not (r.get("times", {}) as Dictionary).is_empty():
			rode += 1
	var key := "t:" + str(current.get("id", ""))
	if rode < 2 or Progress.t_claimed.has(key):
		return
	var rank := int(me.get("rank", 99))
	var r := Progress.claim_tournament([key], [["%d. místo v poháru" % rank, int(XP_PLACE[rank - 1]) if rank <= 3 else XP_PLACE_OTHER]])
	if r.is_empty():
		return
	last_reward = r
	xp_gained.emit("+%d XP za pohár" % int(r.get("xp", 0)))


func create_cup(days: int) -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/create", {"kind": "cup", "days": days, "name": ""}, _apply)


## Kolik pokusů mi na trati poháru zbývá.
func cup_left(track: String) -> int:
	return maxi(CUP_TRIES - int((current.get("my_tries", {}) as Dictionary).get(track, 0)), 0)


## Spotřebuje pokus (restart v jízdě neexistuje) a spustí závod na trati poháru.
func cup_begin(tree: SceneTree, track: String) -> void:
	var id := str(current.get("id", ""))
	_call(HTTPClient.METHOD_POST, BASE + "/cup/start", {"id": id, "track": track}, func(code: int, data: Variant) -> void:
		if code == 200 and data is Dictionary and data.has("used"):
			var tries: Dictionary = current.get("my_tries", {})
			tries[track] = int(data["used"])
			current["my_tries"] = tries
			GameSettings.challenge_mod = ""
			GameSettings.tournament_id = id
			GameSettings.tournament_track = track
			GameSettings.tournament_k = -1
			GameSettings.tournament_cup = true
			GameSettings.tournament_try = int(data["used"])
			tree.change_scene_to_file("res://scenes/sandbox/physics_sandbox.tscn")
		else:
			var msg := error_text(code, data)
			failed.emit(msg)
			cup_sent.emit(msg))


## Odešle čas rozjetého pokusu (ghost = GhostCar3D.encode, server ho vyžaduje).
func cup_submit(track: String, time: float, ghost: String) -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/cup/run", {"id": current.get("id", ""), "track": track, "time": time, "ghost": ghost},
		func(code: int, data: Variant) -> void:
			var ok := _apply(code, data)
			cup_sent.emit("" if ok else error_text(code, data)))


## Duch vedoucího na trati: done.call({"pos","head","prog","stride","name","time"}) nebo prázdný slovník.
func cup_ghost(track: String, done: Callable) -> void:
	var url := "%s/ghost?id=%s&track=%s" % [BASE, str(current.get("id", "")).uri_encode(), track.uri_encode()]
	_call(HTTPClient.METHOD_GET, url, null, func(code: int, data: Variant) -> void:
		var g := {}
		if code == 200 and data is Dictionary and data.get("ghost") is String:
			g = GhostCar3D.decode(data["ghost"])
			if not g.is_empty():
				g["name"] = str(data.get("name", ""))
				g["time"] = float(data.get("time", 0.0))
		done.call(g))


func fetch(id: String, quiet := false) -> void:
	_call(HTTPClient.METHOD_GET, "%s?id=%s" % [BASE, id.uri_encode()], null, func(code: int, data: Variant) -> void:
		if quiet:
			if code == 200 and data is Dictionary and data.has("rows") and data != current:
				_apply(code, data)
			return
		_apply(code, data))


func fetch_mine() -> void:
	if not Account.logged_in():
		return
	_call(HTTPClient.METHOD_GET, BASE + "/mine", null, func(code: int, data: Variant) -> void:
		if code == 200 and data is Dictionary and data.get("rows") is Array:
			if data["rows"] != mine:
				mine = data["rows"]
				mine_updated.emit())


func create(t_name: String, tracks: Array, max_players: int, days: int) -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/create",
		{"name": t_name, "tracks": tracks, "max_players": max_players, "days": days}, _apply)


## Turnaj zápasů každý s každým (5 jízd); `round_days` = délka jednoho kola.
func create_duel(t_name: String, tracks: Array, max_players: int, round_days: int) -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/create", {"name": t_name, "kind": "duel", "tracks": tracks,
		"max_players": max_players, "round_days": round_days}, _apply)


## Zakladatel zahájí turnaj z lobby (rozpis kol se vytvoří na serveru).
## Zakladatel turnaj zruší (smaže se i hráčům); vrací se do seznamu.
func cancel(id: String, done: Callable) -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/cancel", {"id": id}, func(code: int, data: Variant) -> void:
		if code == 200:
			if str(current.get("id", "")) == id:
				current = {}
			if last_id == id:
				last_id = ""
				_save()
			done.call(true, "")
		else:
			done.call(false, error_text(code, data)))


## Připravenost v lobby (vidí ji zakladatel).
func set_ready(on: bool) -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/ready", {"id": current.get("id", ""), "ready": on}, _apply)


## Zakladatel odebere nepřijatou pozvánku z lobby; po úspěchu se detail načte znovu.
func uninvite(user_id: String) -> void:
	var id := str(current.get("id", ""))
	_call(HTTPClient.METHOD_POST, BASE + "/uninvite", {"id": id, "user_id": user_id}, func(code: int, data: Variant) -> void:
		if code == 200:
			fetch(id)
		else:
			failed.emit(error_text(code, data)))


## Rychlá reakce soupeři (push): 0 = GG, 1 = díky, 2 = chci odvetu.
func react(to_id: String, code: int, done: Callable) -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/react", {"id": current.get("id", ""), "to": to_id, "code": code},
		func(c: int, data: Variant) -> void: done.call(c == 200))


## Odveta: nový turnaj se stejnými hráči (dostanou pozvánku) a novými tratěmi.
func rematch() -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/rematch", {"id": current.get("id", "")}, _apply)


func start_tournament() -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/start", {"id": current.get("id", "")}, _apply)


## Zapíše začátek další jízdy v mém zápasu (bez restartu!) a spustí závod na přidělené trati.
func duel_begin(tree: SceneTree) -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/duel/start", {"id": current.get("id", "")}, func(code: int, data: Variant) -> void:
		if code == 200 and data is Dictionary and data.has("k"):
			GameSettings.challenge_mod = ""
			GameSettings.tournament_id = str(current.get("id", ""))
			GameSettings.tournament_cup = false
			GameSettings.tournament_track = str(data["track"])
			GameSettings.tournament_k = int(data["k"])
			tree.change_scene_to_file("res://scenes/sandbox/physics_sandbox.tscn")
		else:
			failed.emit(error_text(code, data)))


## Odešle čas dojeté jízdy v zápase; server vrátí nový stav turnaje (signál `updated`).
func duel_submit(k: int, time: float, ghost := "") -> void:
	var body := {"id": current.get("id", ""), "k": k, "time": time}
	if ghost != "":
		body["ghost"] = ghost
	_call(HTTPClient.METHOD_POST, BASE + "/duel/run", body, _apply)


## Můj zápas v aktuálním kole (prázdné = volno / turnaj nezačal).
func my_match() -> Dictionary:
	for m: Dictionary in current.get("mine", []):
		if bool(m.get("current", false)):
			return m
	return {}


func join(id: String) -> void:
	_call(HTTPClient.METHOD_POST, BASE + "/join", {"id": id.strip_edges().to_upper()}, _apply)


## Odešle čas jízdy v aktuálním turnaji (server ponechá nejlepší); `ghost` = GhostCar3D.encode.
func submit_run(track: String, time: float, ghost := "") -> void:
	if current.is_empty():
		return
	var body := {"id": current["id"], "track": track, "time": time}
	if ghost != "":
		body["ghost"] = ghost
	_call(HTTPClient.METHOD_POST, BASE + "/run", body, _apply)


func my_row() -> Dictionary:
	for r: Dictionary in current.get("rows", []):
		if str(r.get("id", "")) == str(current.get("me", "")):
			return r
	return {}


## Žebříček jedné tratě v turnaji (od nejrychlejšího) ve formátu tabulky Records.
func track_rows(track: String) -> Array:
	var out: Array = []
	for r: Dictionary in current.get("rows", []):
		var t: Variant = (r.get("times", {}) as Dictionary).get(track)
		if t != null:
			out.append({"name": str(r["name"]), "time": float(t), "color": str(r.get("color", "e10600")), "date": ""})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] < b["time"])
	return out


func seconds_left() -> int:
	return maxi(int(current.get("end_ts", 0)) - int(Time.get_unix_time_from_system()), 0)


static func left_text(sec: int) -> String:
	if sec <= 0:
		return "skončil"
	if sec >= 86400:
		return "%d d %d h" % [sec / 86400, (sec % 86400) / 3600]
	return "%d h %02d min" % [sec / 3600, (sec % 3600) / 60]


## Spustí závod na trati turnaje (závodní scéna si trať a režim převezme z GameSettings).
func start_race(tree: SceneTree, track: String) -> void:
	GameSettings.challenge_mod = ""
	GameSettings.tournament_id = str(current.get("id", ""))
	GameSettings.tournament_cup = false
	GameSettings.tournament_track = track
	GameSettings.tournament_k = -1
	tree.change_scene_to_file("res://scenes/sandbox/physics_sandbox.tscn")
