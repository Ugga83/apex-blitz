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
## Zvolená závodní trať (id z TrackLayouts.CATALOG).
var selected_track := "canyon_run"
## Kvalita grafiky: 0 nízká, 1 střední, 2 vysoká (škála 3D, glow, korekce barev). Mobil začíná na střední.
var quality := 0  # napevno nízká (uložená hodnota se ignoruje)
const QUALITY_NAMES := ["Nízká", "Střední", "Vysoká"]
## Vzhled grafiky: filmové barevné ladění (resources/grade_post.gdshader), jediný styl.
const FILM_STYLE := {"shader": "grade", "outline_px": 0.0, "gmix": 0.4, "ramp": [Color("05283a"), Color("1b6f7d"), Color("a49c8a"), Color("f2a65a"), Color("fff0d2")], "saturation": 1.2, "contrast": 1.12, "grain": 0.05, "vignette": 0.45}
## Fyzika auta: 0 = 2D (CarPhysics, výchozí, časy se odesílají), 1 = zkušební 3D VehicleBody3D (jen lokálně).
const PHYSICS_2D := 0
const PHYSICS_VEHICLE3D := 1
var physics_mode := PHYSICS_2D
var pilot_name := "Pilot"
## Lakování formule: karoserie, doplňky (křídla, prahy) a přilba / koncové desky.
var color_primary := DEFAULT_PRIMARY
var color_secondary := DEFAULT_SECONDARY
var color_helmet := DEFAULT_HELMET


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
	master = clampf(float(cfg.get_value("audio", "master", master)), 0.0, 1.0)
	music = clampf(float(cfg.get_value("audio", "music", music)), 0.0, 1.0)
	sfx = clampf(float(cfg.get_value("audio", "sfx", sfx)), 0.0, 1.0)
	haptics = bool(cfg.get_value("game", "haptics", haptics))
	ghost_on = bool(cfg.get_value("game", "ghost_on", ghost_on))
	selected_track = str(cfg.get_value("game", "track", selected_track))
	physics_mode = clampi(int(cfg.get_value("game", "physics_mode", physics_mode)), PHYSICS_2D, PHYSICS_VEHICLE3D)
	if not TrackLayouts.has_layout(selected_track):
		selected_track = TrackLayouts.DEFAULT_TRACK
	pilot_name = str(cfg.get_value("player", "name", pilot_name)).strip_edges().left(14)
	if pilot_name.is_empty():
		pilot_name = "Pilot"
	if int(cfg.get_value("car", "livery_version", 1)) < LIVERY_VERSION:
		return  # starý vzhled (červená formule) -> zůstanou nové výchozí barvy
	color_primary = _col(cfg.get_value("car", "primary", color_primary), color_primary)
	color_secondary = _col(cfg.get_value("car", "secondary", color_secondary), color_secondary)
	color_helmet = _col(cfg.get_value("car", "helmet", color_helmet), color_helmet)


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
	cfg.set_value("game", "track", selected_track)
	cfg.set_value("game", "physics_mode", physics_mode)
	cfg.set_value("player", "name", pilot_name)
	cfg.set_value("car", "livery_version", LIVERY_VERSION)
	cfg.set_value("car", "primary", color_primary)
	cfg.set_value("car", "secondary", color_secondary)
	cfg.set_value("car", "helmet", color_helmet)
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
