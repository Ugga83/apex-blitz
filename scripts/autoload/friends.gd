extends Node
## Přátelé a pozvánky do turnaje (server/friends.js). Přátelství je vzájemné se schválením; přidává se
## podle veřejného ID účtu (`Account.public_id`, neměnné, přezdívka se může měnit). Vyžaduje účet.

signal updated
signal profile_loaded(data: Dictionary)
signal message(text: String)
signal notice(text: String)  ## nová žádost / pozvánka zjištěná při automatickém obnovení

const POLL_SEC := 12.0
var _loaded := false
var _seq := 0

const BASE := "https://apex-blitz.vladimir-madar.workers.dev/api/friends"

var friends: Array = []   ## [{pid, name, color, xp}]
var incoming: Array = []  ## žádosti, které čekají na mě
var outgoing: Array = []  ## žádosti, které jsem poslal
var invites: Array = []   ## pozvánky do turnajů [{tid, tname, from_name, from_pid}]


func _ready() -> void:
	Account.changed.connect(func() -> void:
		if Account.logged_in():
			refresh()
		else:
			_clear())
	var poll := Timer.new()
	poll.wait_time = POLL_SEC
	poll.timeout.connect(refresh)
	add_child(poll)
	poll.start()
	if Account.logged_in():
		refresh()


func _clear() -> void:
	_loaded = false
	friends = []
	incoming = []
	outgoing = []
	invites = []
	updated.emit()


## Počet žádostí o přátelství, které čekají na odpověď (odznak PŘÁTELÉ v menu).
## Stav přítele jako text: „online“, „v závodě“, „před 2 h“ (prázdný = neznámý / skrytý).
static func status_text(f: Dictionary) -> String:
	match str(f.get("act", "")):
		"menu": return "online"
		"race": return "v závodě"
	var seen := int(f.get("seen", 0))
	if seen <= 0:
		return ""
	var d := int(Time.get_unix_time_from_system()) - seen
	if d < 3600:
		return "před %d min" % maxi(d / 60, 1)
	if d < 86400:
		return "před %d h" % (d / 3600)
	return "před %d d" % (d / 86400)


static func is_online(f: Dictionary) -> bool:
	return str(f.get("act", "")) != ""


func pending_count() -> int:
	return incoming.size()


func _call(method: int, path: String, body: Variant, cb: Callable) -> void:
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
	if http.request(BASE + path, headers, method, payload) != OK:
		http.queue_free()
		cb.call(0, null)


static func error_text(code: int, data: Variant) -> String:
	var e := str(data.get("error", "")) if data is Dictionary else ""
	match e:
		"not_found": return "Hráč s tímto ID neexistuje."
		"self": return "To je tvoje vlastní ID."
		"limit": return "Máš plný seznam přátel."
		"rate": return "Moc rychle, zkus to za chvíli."
		"auth": return "Přihlas se účtem Google (Nastavení)."
		"not_friends": return "Profil vidí jen přátelé."
		"closed": return "Turnaj už začal nebo skončil."
		"full": return "Turnaj je plný."
		"no_invite": return "Pozvánka už neplatí."
		"not_member": return "Nejsi členem turnaje."
	return "Server není dostupný." if code == 0 else "Chyba serveru (%d)." % code


func refresh() -> void:
	if not Account.logged_in():
		return
	# Součástí načtení je „tep“: kde jsem (menu / závod) a zda smím být vidět online.
	var scene := get_tree().current_scene
	var st := "race" if scene != null and scene.scene_file_path.contains("physics_sandbox") else "menu"
	var q := "?st=%s&vis=%d" % [st, 1 if GameSettings.show_online else 0]
	_seq += 1
	var my_seq := _seq
	_call(HTTPClient.METHOD_GET, q, null, func(code: int, data: Variant) -> void:
		# Starší odpověď (např. pravidelné obnovení vyslané před přijetím žádosti) nesmí přepsat novější stav.
		if my_seq != _seq:
			return
		if code == 200 and data is Dictionary:
			var nf: Array = data.get("friends", [])
			var ni: Array = data.get("incoming", [])
			var no: Array = data.get("outgoing", [])
			var nv: Array = data.get("invites", [])
			nf.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var oa := str(a.get("act", "")) != ""
				var ob := str(b.get("act", "")) != ""
				return oa and not ob if oa != ob else str(a.get("name", "")).to_lower() < str(b.get("name", "")).to_lower())
			var changed := nf != friends or ni != incoming or no != outgoing or nv != invites
			# Nová žádost / pozvánka od posledního načtení = hlášení v menu (push se při otevřené hře nezobrazí).
			if _loaded:
				if ni.size() > incoming.size():
					notice.emit("Nová žádost o přátelství")
				if nv.size() > invites.size():
					notice.emit("Nová pozvánka do turnaje")
				if nf.size() > friends.size() and ni.size() <= incoming.size():
					notice.emit("Máš nového přítele")
			_loaded = true
			friends = nf
			incoming = ni
			outgoing = no
			invites = nv
			if changed:
				updated.emit())


func _simple(path: String, body: Dictionary, ok_text: String) -> void:
	_call(HTTPClient.METHOD_POST, path, body, func(code: int, data: Variant) -> void:
		if code == 200:
			if ok_text != "":
				message.emit(ok_text)
			refresh()
		else:
			message.emit(error_text(code, data)))


func request(pid: String) -> void:
	var p := pid.strip_edges().to_upper()
	_call(HTTPClient.METHOD_POST, "/request", {"pid": p}, func(code: int, data: Variant) -> void:
		if code == 200 and data is Dictionary:
			message.emit("Teď jste přátelé." if data.get("state") == "friends" else "Žádost odeslána.")
			refresh()
		else:
			message.emit(error_text(code, data)))


func respond(pid: String, accept: bool) -> void:
	_simple("/respond", {"pid": pid, "accept": accept}, "Přidáno do přátel." if accept else "")


func remove(pid: String) -> void:
	_simple("/remove", {"pid": pid}, "Odebráno.")


func invite(tid: String, pids: Array) -> void:
	_call(HTTPClient.METHOD_POST, "/invite", {"id": tid, "pids": pids}, func(code: int, data: Variant) -> void:
		if code == 200 and data is Dictionary:
			message.emit("Pozváno: %d" % int(data.get("sent", 0)))
		else:
			message.emit(error_text(code, data)))


## Přijetí pozvánky připojí hráče do turnaje; `joined` dostane kód turnaje (nebo "" při chybě).
func respond_invite(tid: String, accept: bool, joined: Callable) -> void:
	_call(HTTPClient.METHOD_POST, "/invite/respond", {"id": tid, "accept": accept}, func(code: int, data: Variant) -> void:
		if code == 200:
			refresh()
			joined.call(tid if accept else "")
		else:
			message.emit(error_text(code, data))
			refresh()
			joined.call(""))


func fetch_profile(pid: String) -> void:
	_call(HTTPClient.METHOD_GET, "/profile?pid=%s" % pid.uri_encode(), null, func(code: int, data: Variant) -> void:
		if code == 200 and data is Dictionary:
			profile_loaded.emit(data)
		else:
			message.emit(error_text(code, data)))
