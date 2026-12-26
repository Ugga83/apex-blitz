extends Node
## Uživatelské nastavení hry (hlasitosti, vibrace, duch, jméno pilota a barvy formule).
## Ukládá se do user://settings.cfg (stejný soubor jako dřívější přepínač ducha).
## Hlasitosti se promítají do zvukových sběrnic (Master/Music/SFX), které se tu zakládají.

signal changed

const FILE := "user://settings.cfg"
const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"
## Výchozí lakování = původní vzhled formule.
## Verze lakování: při změně výchozího vzhledu se uložené barvy jednou přepíšou.
const LIVERY_VERSION := 2
const DEFAULT_PRIMARY := Color("1e4fc4")
const DEFAULT_SECONDARY := Color("eef1f6")
const DEFAULT_HELMET := Color("ff6a13")

## Hlasitosti 0..1 (lineárně).
var master := 1.0
var music := 0.6
var sfx := 0.9
var haptics := true
var ghost_on := true
## Pohled z kokpitu místo kamery za autem (tlačítko v závodě / klávesa C).
var cockpit := false
## Otáčecí minimapa v závodě.
var minimap := true
## Zvolená závodní trať (id z TrackLayouts.CATALOG).
var selected_track := Season.track_id(Season.number(), 0)
## Kvalita grafiky: 0 nízká, 1 střední, 2 vysoká (škála 3D, glow, korekce barev). Mobil začíná na střední.
var quality := 0 if OS.has_feature("mobile") else 1  ## 0 nízká, 1 střední (stíny), 2 vysoká (stíny + glow); mobil výchozí nízká
const QUALITY_NAMES := ["Nízká", "Střední", "Vysoká"]
## Vzhled grafiky: filmové barevné ladění (resources/grade_post.gdshader), jediný styl.
const FILM_STYLE := {"shader": "grade", "outline_px": 0.0, "gmix": 0.4, "ramp": [Color("05283a"), Color("1b6f7d"), Color("a49c8a"), Color("f2a65a"), Color("fff0d2")], "saturation": 1.2, "contrast": 1.12, "grain": 0.05, "vignette": 0.45}
var pilot_name := "Pilot"
## Úvodní obrazovka (přihlášení, přezdívka, lakování) proběhla. Nová instalace (bez settings.cfg) = false,
## existující soubor bez klíče (starší verze hry) = true, ať se stávajícím hráčům neukáže.
var onboarded := false
## Ovládání: 0 = dotyk (palce), 1 = náklon telefonu, 2 = posuvník dole (u 1 a 2 dotyk = brzda).
var control_mode := 0
var tilt_range := 0.5  ## citlivost náklonu 0..1 (0 = velký náklon, 1 = malý)
var touch_sens := 1.0  ## citlivost zatáčení dotykem 0..1 (1 = plné zatočení, výchozí)
var tilt_invert := false  ## obrátit směr náklonu (kdyby senzor hlásil opačně)
var show_online := true  ## ukazovat přátelům, že jsem online
var push_enabled := true  ## upozornění (předjetí, přátelé, pozvánky do turnaje)
## Lakování formule: karoserie, doplňky (křídla, prahy) a přilba / koncové desky.
var color_primary := DEFAULT_PRIMARY
var color_secondary := DEFAULT_SECONDARY
var color_helmet := DEFAULT_HELMET
## Povrch laku a barva plamene (indexy do Progress.FINISHES / Progress.FLAMES; zamčené se vrátí na 0).
var finish := 0
var body := 0
var flame := 0
## Denní výzva (jen za běhu, neukládá se): trať a modifikátor; prázdný modifikátor = běžná jízda.
var challenge_track := ""
var challenge_mod := ""
## Turnaj (jen za běhu): kód turnaje a trať, kterou hráč právě jede; prázdný kód = žádný turnaj.
var tournament_id := ""
var tournament_track := ""
## Číslo jízdy v sérii zápasu (0–4), -1 = turnaj-časovka bez zápasů.
var tournament_k := -1
## Jízda v Poháru (platí jen s `tournament_id`): číslo pokusu na trati 1–5.
var tournament_cup := false
var tournament_try := 0


## Trať, která se právě pojede (výzva dne má přednost před výběrem v menu).
func race_track() -> String:
	if tournament_id != "":
		return tournament_track
	return challenge_track if challenge_mod != "" else selected_track


func reset_colors() -> void:
	color_primary = DEFAULT_PRIMARY
	color_secondary = DEFAULT_SECONDARY
	color_helmet = DEFAULT_HELMET


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	load_settings()
	apply()


func _ensure_buses() -> void:
	for bus: StringName in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, &"Master")


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) != OK:
		return
	onboarded = bool(cfg.get_value("game", "onboarded", true))
	push_enabled = bool(cfg.get_value("game", "push_enabled", true))
	show_online = bool(cfg.get_value("game", "show_online", true))
	control_mode = clampi(int(cfg.get_value("game", "control_mode", 0)), 0, 1)
	tilt_range = clampf(float(cfg.get_value("game", "tilt_range", 0.5)), 0.0, 1.0)
	touch_sens = clampf(float(cfg.get_value("game", "touch_sens", 1.0)), 0.0, 1.0)
	tilt_invert = bool(cfg.get_value("game", "tilt_invert", false))
	quality = clampi(int(cfg.get_value("game", "quality", quality)), 0, 2)
	master = clampf(float(cfg.get_value("audio", "master", master)), 0.0, 1.0)
	music = clampf(float(cfg.get_value("audio", "music", music)), 0.0, 1.0)
	sfx = clampf(float(cfg.get_value("audio", "sfx", sfx)), 0.0, 1.0)
	haptics = bool(cfg.get_value("game", "haptics", haptics))
	ghost_on = bool(cfg.get_value("game", "ghost_on", ghost_on))
	cockpit = bool(cfg.get_value("game", "cockpit", cockpit))
	minimap = bool(cfg.get_value("game", "minimap", minimap))
	selected_track = str(cfg.get_value("game", "track", selected_track))
	selected_track = TrackLayouts.sanitize(selected_track)
	pilot_name = str(cfg.get_value("player", "name", pilot_name)).strip_edges().left(14)
	if pilot_name.is_empty():
		pilot_name = "Pilot"
	if int(cfg.get_value("car", "livery_version", 1)) < LIVERY_VERSION:
		return  # starý vzhled (červená formule) -> zůstanou nové výchozí barvy
	color_primary = _col(cfg.get_value("car", "primary", color_primary), color_primary)
	color_secondary = _col(cfg.get_value("car", "secondary", color_secondary), color_secondary)
	color_helmet = _col(cfg.get_value("car", "helmet", color_helmet), color_helmet)
	finish = int(cfg.get_value("car", "finish", 0))
	body = int(cfg.get_value("car", "body", 0))
	flame = int(cfg.get_value("car", "flame", 0))


static func _col(v: Variant, fallback: Color) -> Color:
	return v if v is Color else fallback


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(FILE)  # zachová cizí sekce
	cfg.set_value("audio", "master", master)
	cfg.set_value("audio", "music", music)
	cfg.set_value("audio", "sfx", sfx)
	cfg.set_value("game", "haptics", haptics)
	cfg.set_value("game", "ghost_on", ghost_on)
	cfg.set_value("game", "cockpit", cockpit)
	cfg.set_value("game", "minimap", minimap)
	cfg.set_value("game", "track", selected_track)
	cfg.set_value("game", "onboarded", onboarded)
	cfg.set_value("game", "push_enabled", push_enabled)
	cfg.set_value("game", "show_online", show_online)
	cfg.set_value("game", "control_mode", control_mode)
	cfg.set_value("game", "tilt_range", tilt_range)
	cfg.set_value("game", "touch_sens", touch_sens)
	cfg.set_value("game", "tilt_invert", tilt_invert)
	cfg.set_value("game", "quality", quality)
	cfg.set_value("player", "name", pilot_name)
	cfg.set_value("car", "livery_version", LIVERY_VERSION)
	cfg.set_value("car", "primary", color_primary)
	cfg.set_value("car", "secondary", color_secondary)
	cfg.set_value("car", "helmet", color_helmet)
	cfg.set_value("car", "finish", finish)
	cfg.set_value("car", "body", body)
	cfg.set_value("car", "flame", flame)
	cfg.save(FILE)


## Promítne hodnoty do sběrnic a haptiky, uloží a ohlásí změnu.
func apply(persist := true) -> void:
	_set_bus(&"Master", master)
	_set_bus(BUS_MUSIC, music)
	_set_bus(BUS_SFX, sfx)
	Haptics.enabled = haptics
	if persist:
		save()
	changed.emit()


func _set_bus(bus: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
