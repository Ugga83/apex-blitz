extends Node
## Přátelé a pozvánky do turnaje (server/friends.js). Přátelství je vzájemné se schválením; přidává se
## podle veřejného ID účtu (`Account.public_id`, neměnné, přezdívka se může měnit). Vyžaduje účet.

signal updated
signal profile_loaded(data: Dictionary)
signal message(text: String)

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
	if Account.logged_in():
		refresh()


func _clear() -> void:
	friends = []
	incoming = []
	outgoing = []
	invites = []
	updated.emit()


## Počet věcí, které čekají na odpověď (odznak v menu).
func pending_count() -> int:
	return incoming.size() + invites.size()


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
	_call(HTTPClient.METHOD_GET, "", null, func(code: int, data: Variant) -> void:
		if code == 200 and data is Dictionary:
			friends = data.get("friends", [])
			incoming = data.get("incoming", [])
			outgoing = data.get("outgoing", [])
			invites = data.get("invites", [])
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
