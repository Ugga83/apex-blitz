extends Node
## Účet hráče přes Google. Na Androidu se hráč přihlásí přímo účtem v telefonu (plugin ApexSignIn =
## Credential Manager, bez prohlížeče): hra dostane Google ID token a server (Cloudflare Worker) ho
## vymění za relaci. Bez pluginu (PC, telefon bez Google služeb) hra otevře prohlížeč a čeká (poll),
## až se přihlášení dokončí. Účet se při prvním přihlášení vytvoří. Token relace je v user://account.cfg.

signal changed

const FILE := "user://account.cfg"
const BASE := "https://apex-blitz.vladimir-madar.workers.dev"
const POLL_SECONDS := 2.0
const TIMEOUT_SECONDS := 300.0

var token := ""
var user_name := ""
var email := ""
## Veřejné ID účtu (AB12-CD34): podle něj se přidávají přátelé, přezdívka se smí měnit.
var public_id := ""
## Kdy nejdřív jde přezdívku změnit (unix s, 0 = kdykoli).
var name_next_ts := 0
var busy := false  ## čeká se na dokončení přihlášení v prohlížeči
## Hláška pro hráče, když server odmítl přezdívku (už ji má jiný pilot); prázdná = vše v pořádku.
var name_error := ""

var _state := ""
var _elapsed := 0.0
var _timer: Timer
var _push_timer: Timer
var _push_token := ""  ## token zařízení pro push (Firebase), plugin ApexPush


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		token = str(cfg.get_value("account", "token", ""))
		user_name = str(cfg.get_value("account", "name", ""))
		email = str(cfg.get_value("account", "email", ""))
		public_id = str(cfg.get_value("account", "public_id", ""))
		name_next_ts = int(cfg.get_value("account", "name_next_ts", 0))
	_timer = Timer.new()
	_timer.wait_time = POLL_SECONDS
	_timer.timeout.connect(_poll)
	add_child(_timer)
	_push_timer = Timer.new()
	_push_timer.one_shot = true
	_push_timer.wait_time = 1.0
	_push_timer.timeout.connect(_push_now)
	add_child(_push_timer)
	if logged_in():
		_refresh_me()


func logged_in() -> bool:
	return token != ""


func auth_headers() -> PackedStringArray:
	return PackedStringArray(["Authorization: Bearer " + token]) if logged_in() else PackedStringArray()


func login() -> void:
	if busy:
		return
	if Engine.has_singleton("ApexSignIn"):
		_login_native()
	else:
		_login_browser()


## Přihlášení účtem v telefonu: ID webového klienta si hra vyžádá od serveru, plugin ukáže systémový výběr účtu.
func _login_native() -> void:
	busy = true
	changed.emit()
	var plugin: Object = Engine.get_singleton("ApexSignIn")
	if not plugin.is_connected("sign_in_result", _on_native_result):
		plugin.connect("sign_in_result", _on_native_result)
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if result == HTTPRequest.RESULT_SUCCESS and code == 200 and data is Dictionary and data.has("client_id"):
			plugin.call("sign_in", str(data["client_id"]))
		else:
			_native_failed("config"))
	if http.request(BASE + "/api/auth/config") != OK:
		http.queue_free()
		_native_failed("config")


func _on_native_result(id_token: String, error: String) -> void:
	if not busy:
		return
	if error == "cancelled":
		cancel()
		return
	if id_token == "":
		_native_failed(error)
		return
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if result == HTTPRequest.RESULT_SUCCESS and code == 200 and data is Dictionary \
				and data.has("token") and data.get("user") is Dictionary:
			busy = false
			_apply_user(str(data["token"]), data["user"])
			GameSettings.save()
			RaceDb.fetch_online(GameSettings.selected_track)
		else:
			_native_failed("server %d" % code))
	var h := PackedStringArray(["Content-Type: application/json"])
	if http.request(BASE + "/api/auth/google", h, HTTPClient.METHOD_POST, JSON.stringify({"id_token": id_token})) != OK:
		http.queue_free()
		_native_failed("request")


## Nativní přihlášení selhalo (např. telefon bez Google služeb): zkusí se prohlížeč.
func _native_failed(reason: String) -> void:
	push_warning("Account: nativní přihlášení selhalo (%s), otevírám prohlížeč" % reason)
	busy = false
	_login_browser()


func _login_browser() -> void:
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
		_unregister_push()
		var http := HTTPRequest.new()
		add_child(http)
		http.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void: http.queue_free())
		http.request(BASE + "/api/logout", auth_headers(), HTTPClient.METHOD_POST)
	token = ""
	user_name = ""
	email = ""
	public_id = ""
	name_next_ts = 0
	_save()
	changed.emit()


func can_rename() -> bool:
	return name_next_ts <= int(Time.get_unix_time_from_system())


func rename(new_name: String) -> void:
	name_error = ""
	user_name = new_name
	_save()
	queue_push()


## Odešle jméno a lakování formule na server (s krátkým zpožděním, ať se neposílá každý tah posuvníku).
func queue_push() -> void:
	if logged_in():
		_push_timer.start()


func _push_now() -> void:
	if not logged_in():
		return
	var http := HTTPRequest.new()
	add_child(http)
	var sent_name := user_name  # jen potvrzené jméno (rozepsané se neposílá)
	http.request_completed.connect(func(_r: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if code == 409:
			# Přezdívku už má jiný pilot: vrať jméno, které drží server.
			var data: Variant = JSON.parse_string(body.get_string_from_utf8())
			if data is Dictionary and data.get("user") is Dictionary:
				user_name = str(data["user"].get("name", user_name))
				GameSettings.pilot_name = user_name
				GameSettings.save()
				GameSettings.changed.emit()
				_save()
			if data is Dictionary and data.get("error") == "name_cooldown":
				name_next_ts = int(data.get("next_ts", 0))
				_save()
				name_error = "Přezdívku jde měnit jednou za týden, další změna za %s." % cooldown_text()
				changed.emit()
			else:
				report_name_taken(sent_name)
		elif code == 200 and name_error != "":
			name_error = ""
			changed.emit())
	var h := auth_headers()
	h.append("Content-Type: application/json")
	var prof := {
		"p": GameSettings.color_primary.to_html(false),
		"s": GameSettings.color_secondary.to_html(false),
		"h": GameSettings.color_helmet.to_html(false),
		"f": GameSettings.finish,
		"b": GameSettings.body,
		"n": GameSettings.flame,
	}
	http.request(BASE + "/api/me", h, HTTPClient.METHOD_POST,
		JSON.stringify({"name": user_name, "profile": JSON.stringify(prof), "xp": Progress.xp,
			"stats": Achievements.stats_json()}))


## Zbývající čas do další možné změny přezdívky ("3 d 4 h").
func cooldown_text() -> String:
	var left := maxi(name_next_ts - int(Time.get_unix_time_from_system()), 0)
	if left >= 86400:
		return "%d d %d h" % [left / 86400, (left % 86400) / 3600]
	return "%d h %d min" % [left / 3600, (left % 3600) / 60]


## Zapíše hlášku o obsazené přezdívce (volá i RaceDb, když server odmítne čas).
func report_name_taken(taken: String) -> void:
	name_error = "Přezdívka „%s“ je obsazená, zvol jinou." % taken
	changed.emit()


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
			GameSettings.save()
			RaceDb.fetch_online(GameSettings.selected_track))
	if http.request("%s/api/auth/poll?state=%s" % [BASE, _state]) != OK:
		http.queue_free()


## Push notifikace: požádá o povolení oznámení, získá token zařízení (Firebase) a pošle ho serveru.
## Jen na Androidu s pluginem ApexPush a přihlášeným účtem; vypnuté volbou v Nastavení odhlásí zařízení.
func setup_push() -> void:
	if not Engine.has_singleton("ApexPush") or not logged_in():
		return
	var plugin: Object = Engine.get_singleton("ApexPush")
	if not plugin.is_connected("push_token", _on_push_token):
		plugin.connect("push_token", _on_push_token)
	if not GameSettings.push_enabled:
		_unregister_push()
		return
	plugin.call("request_permission")
	plugin.call("get_token")


func _on_push_token(token: String, error: String) -> void:
	if token == "":
		push_warning("Account: token pro push nezískán (%s)" % error)
		return
	_push_token = token
	if GameSettings.push_enabled:
		_post_push({"token": token})


func _unregister_push() -> void:
	if _push_token != "":
		_post_push({"token": _push_token, "remove": true})


func _post_push(body: Dictionary) -> void:
	if not logged_in():
		return
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void: http.queue_free())
	var h := auth_headers()
	h.append("Content-Type: application/json")
	http.request(BASE + "/api/push/register", h, HTTPClient.METHOD_POST, JSON.stringify(body))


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
	public_id = str(u.get("public_id", public_id))
	var changed_ts := int(u.get("name_changed_ts", 0))
	name_next_ts = changed_ts + 7 * 86400 if changed_ts > 0 else 0
	_save()
	Progress.apply_server(u)
	_sync_profile(u.get("profile"))
	setup_push()
	changed.emit()


## Jméno a lakování formule se přenáší s účtem: má-li server uložený profil, přepíše místní
## nastavení; jinak (první přihlášení) se na server nahraje místní lakování a vlastní přezdívka.
func _sync_profile(profile: Variant) -> void:
	var pr: Variant = JSON.parse_string(str(profile)) if profile != null else null
	if pr is Dictionary and pr.has("p") and pr.has("s") and pr.has("h"):
		GameSettings.pilot_name = user_name
		GameSettings.color_primary = Color.html(str(pr["p"]))
		GameSettings.color_secondary = Color.html(str(pr["s"]))
		GameSettings.color_helmet = Color.html(str(pr["h"]))
		GameSettings.finish = int(pr.get("f", 0))
		# Starší server klíč "b" neukládá; pak zůstane místní volba.
		GameSettings.body = int(pr.get("b", GameSettings.body))
		GameSettings.flame = int(pr.get("n", 0))
		Progress._clamp_cosmetics()
		GameSettings.save()
		GameSettings.changed.emit()
	else:
		if GameSettings.pilot_name == "Pilot":
			GameSettings.pilot_name = user_name
			GameSettings.save()
		else:
			user_name = GameSettings.pilot_name
			_save()
		queue_push()


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("account", "token", token)
	cfg.set_value("account", "name", user_name)
	cfg.set_value("account", "email", email)
	cfg.set_value("account", "public_id", public_id)
	cfg.set_value("account", "name_next_ts", name_next_ts)
	cfg.save(FILE)
