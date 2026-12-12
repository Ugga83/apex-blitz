extends Node
## Účet hráče přes Google: přihlášení jde přes server (Cloudflare Worker), hra otevře
## prohlížeč a čeká (poll), až se přihlášení dokončí. Účet se při prvním přihlášení vytvoří.
## Token relace se ukládá do user://account.cfg.

signal changed

const FILE := "user://account.cfg"
const BASE := "https://apex-blitz.vladimir-madar.workers.dev"
const POLL_SECONDS := 2.0
const TIMEOUT_SECONDS := 300.0

var token := ""
var user_name := ""
var email := ""
var busy := false  ## čeká se na dokončení přihlášení v prohlížeči

var _state := ""
var _elapsed := 0.0
var _timer: Timer


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		token = str(cfg.get_value("account", "token", ""))
		user_name = str(cfg.get_value("account", "name", ""))
		email = str(cfg.get_value("account", "email", ""))
	_timer = Timer.new()
	_timer.wait_time = POLL_SECONDS
	_timer.timeout.connect(_poll)
	add_child(_timer)
	if logged_in():
		_refresh_me()


func logged_in() -> bool:
	return token != ""


func auth_headers() -> PackedStringArray:
	return PackedStringArray(["Authorization: Bearer " + token]) if logged_in() else PackedStringArray()


func login() -> void:
	if busy:
		return
	var bytes := Crypto.new().generate_random_bytes(16)
	_state = bytes.hex_encode()
	busy = true
	_elapsed = 0.0
	_timer.start()
	OS.shell_open("%s/auth/login?state=%s" % [BASE, _state])
	changed.emit()


func cancel() -> void:
	busy = false
	_timer.stop()
	changed.emit()


func logout() -> void:
	if logged_in():
		var http := HTTPRequest.new()
		add_child(http)
		http.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void: http.queue_free())
		http.request(BASE + "/api/logout", auth_headers(), HTTPClient.METHOD_POST)
	token = ""
	user_name = ""
	email = ""
	_save()
	changed.emit()


func rename(new_name: String) -> void:
	user_name = new_name
	_save()
	if logged_in():
		var http := HTTPRequest.new()
		add_child(http)
		http.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void: http.queue_free())
		var h := auth_headers()
		h.append("Content-Type: application/json")
		http.request(BASE + "/api/me", h, HTTPClient.METHOD_POST, JSON.stringify({"name": new_name}))


func _poll() -> void:
	_elapsed += POLL_SECONDS
	if _elapsed > TIMEOUT_SECONDS:
		cancel()
		return
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if not busy or result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.has("token") and data.get("user") is Dictionary:
			busy = false
			_timer.stop()
			_apply_user(str(data["token"]), data["user"])
			# První přihlášení: jméno pilota převezme jméno z účtu.
			GameSettings.pilot_name = user_name
			GameSettings.save()
			RaceDb.fetch_online("canyon_run"))
	if http.request("%s/api/auth/poll?state=%s" % [BASE, _state]) != OK:
		http.queue_free()


func _refresh_me() -> void:
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS:
			return
		if code == 401:
			logout()  # relace vypršela / byla zrušena
			return
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if code == 200 and data is Dictionary and data.get("user") is Dictionary:
			_apply_user(token, data["user"]))
	if http.request(BASE + "/api/me", auth_headers()) != OK:
		http.queue_free()


func _apply_user(tok: String, u: Dictionary) -> void:
	token = tok
	user_name = str(u.get("name", "Pilot"))
	email = str(u.get("email", ""))
	_save()
	changed.emit()


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("account", "token", token)
	cfg.set_value("account", "name", user_name)
	cfg.set_value("account", "email", email)
	cfg.save(FILE)
