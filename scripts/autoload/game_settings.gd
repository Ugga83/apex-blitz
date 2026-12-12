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
## Komiksový vzhled (XIII): tuš, raster, tónování barev.
var comic := true
## Předvolba komiksového stylu (index do COMIC_STYLES).
var comic_style := 11
## Každý styl může přepsat parametry comic_post.gdshader; co chybí, se vrátí na výchozí (viz physics_sandbox).
const COMIC_STYLES := [
	{"name": "Starý bulvár (sépie + obrysy)", "outline_px": 2.5, "levels": 7.0, "levels_mix": 0.5, "saturation": 0.6, "desat": 0.4, "accent_sat": 0.9, "strength": 0.0, "edge_strength": 0.7, "edge_width": 1.0, "edge_color": Color(0.1, 0.06, 0.03), "tint": Color(1.0, 0.9, 0.72), "tint_amt": 0.85, "contrast": 1.12},
	{"name": "Starý bulvár + raster", "outline_px": 2.5, "levels": 7.0, "levels_mix": 0.5, "saturation": 0.6, "desat": 0.4, "accent_sat": 0.9, "mode": 0, "cell": 6.0, "strength": 0.3, "start": 0.45, "cap_bg": true, "dots": Color(0.15, 0.1, 0.05), "edge_strength": 0.7, "edge_width": 1.0, "edge_color": Color(0.1, 0.06, 0.03), "tint": Color(1.0, 0.9, 0.72), "tint_amt": 0.85, "contrast": 1.12},
	{"name": "Neon noc (synthwave)", "outline_px": 2.0, "levels": 5.0, "levels_mix": 0.6, "saturation": 1.6, "strength": 0.0, "edge_strength": 0.9, "edge_width": 1.2, "edge_color": Color(0.2, 1.0, 0.9), "tint": Color(0.8, 0.65, 1.25), "tint_amt": 0.65, "contrast": 1.3},
	{"name": "Arkáda (ploché barvy)", "outline_px": 3.0, "levels": 4.0, "levels_mix": 1.0, "saturation": 1.5, "strength": 0.0, "edge_strength": 1.0, "edge_width": 1.1, "edge_color": Color(0.02, 0.02, 0.06), "contrast": 1.15},
	{"name": "Akvarel (pastel)", "outline_px": 1.2, "levels": 10.0, "levels_mix": 0.35, "saturation": 0.75, "strength": 0.0, "edge_strength": 0.45, "edge_width": 1.0, "edge_color": Color(0.25, 0.2, 0.3), "tint": Color(1.0, 0.96, 0.88), "tint_amt": 0.5, "contrast": 0.88},
	{"name": "Noir (jen červená) + šrafy", "outline_px": 3.0, "levels": 6.0, "levels_mix": 0.6, "saturation": 1.0, "desat": 1.0, "accent_sat": 0.55, "mode": 1, "cell": 7.0, "strength": 0.55, "start": 0.4, "cap_bg": true, "dots": Color(0.02, 0.02, 0.03), "edge_strength": 0.9, "edge_width": 1.1, "edge_color": Color(0.0, 0.0, 0.0), "contrast": 1.25},
	{"name": "Plakát 60. let", "shader": "grade", "outline_px": 0.0, "gmix": 0.9, "ramp": [Color("14213d"), Color("1f7a8c"), Color("f26b3a"), Color("f6d8a8"), Color("fff6e0")], "levels": 6.0, "contrast": 1.1, "grain": 0.05, "vignette": 0.3},
	{"name": "Risograf (růžová + modrá)", "shader": "grade", "outline_px": 0.0, "gmix": 0.95, "ramp": [Color("171a78"), Color("2d52e0"), Color("ff4f9a"), Color("ffb8cf"), Color("fff3e4")], "levels": 5.0, "ht_amt": 0.45, "ht_cell": 5.0, "misreg": 1.6, "grain": 0.07, "vignette": 0.2},
	{"name": "Synthwave západ", "shader": "grade", "outline_px": 0.0, "gmix": 0.9, "ramp": [Color("0b0221"), Color("4a1a8c"), Color("e0309c"), Color("ff8a3d"), Color("ffe9a8")], "levels": 8.0, "levels_mix": 0.5, "contrast": 1.15, "edge_strength": 0.55, "edge_color": Color("36f5ff"), "scan": 0.07, "vignette": 0.4},
	{"name": "Blueprint (technický výkres)", "shader": "grade", "outline_px": 0.0, "gmix": 1.0, "ramp": [Color("041a3d"), Color("0a3a8a"), Color("1d6fd1"), Color("7cc4ff"), Color("eaf6ff")], "contrast": 0.9, "edge_strength": 1.0, "edge_color": Color("f2fbff"), "edge_width": 1.1, "grain": 0.03, "vignette": 0.35},
	{"name": "Miniatura (tilt-shift)", "shader": "grade", "outline_px": 2.0, "saturation": 1.55, "contrast": 1.1, "tilt": 3.2, "tilt_focus": 0.58, "tilt_band": 0.12, "grain": 0.02, "vignette": 0.25},
	{"name": "Film teal & orange", "shader": "grade", "outline_px": 0.0, "gmix": 0.4, "ramp": [Color("05283a"), Color("1b6f7d"), Color("a49c8a"), Color("f2a65a"), Color("fff0d2")], "saturation": 1.2, "contrast": 1.12, "grain": 0.05, "vignette": 0.45}
]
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
	comic = bool(cfg.get_value("game", "comic", comic))
	comic_style = clampi(int(cfg.get_value("game", "comic_style", comic_style)), 0, COMIC_STYLES.size() - 1)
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
	cfg.set_value("game", "comic", comic)
	cfg.set_value("game", "comic_style", comic_style)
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
