class_name WorldView3D
extends Node3D
## 3D vykreslení světa pro chase kameru. Fyzika zůstává 2D (Car + SplineTrack),
## tohle jen staví 3D mesh trati (asfalt, neon, obrubníky, zdi, nadjezd s pilíři),
## kaňon a město v pozadí, západ slunce a model auta ze stejných dat.
## 2D grafika se skryje. 10 px = 1 m.

const PX_TO_M := 0.1
const WALL_HEIGHT := 1.2
const DECK_THICKNESS := 1.4
const STRIDE := 2  # každý 2. vzorek křivky => segmenty ~1,6 m
const ASPHALT_A := Color(0.17, 0.17, 0.2)
const ASPHALT_B := Color(0.2, 0.2, 0.235)
const RED := Color(0.85, 0.1, 0.1)
const WHITE := Color(0.95, 0.95, 0.95)
## Barvy vrcholů se ukládají jako 8bit (max 1.0), takže neon je v rozsahu 0–1
## a „přesvit“ nad 1.0 (glow, odlesk) dodává NEON_GAIN na materiálu.
const NEON_BLUE := Color(0.037, 0.637, 0.871)  # #36D1F0
const NEON_PURPLE := Color(0.694, 0.061, 0.863)  # #D946EF
const NEON_BOOST := Color(0.18, 1.0, 0.76)
const NEON_GAIN := 1.9
const START_LIGHT := Color(1.0, 0.08, 0.05)
const ASPHALT_BRIGHT := 1.2  # vyrovná ztmavení texturou (průměr ~0.8)
## Startovní brána stojí 30 m před startem, aby ji kamera za autem viděla celou (se semaforem).
const START_GATE_PX := 300.0
## Počet sektorů (shodný s physics_sandbox.SECTORS); mezi nimi stojí brány checkpointů.
const CHECKPOINTS := 3
const CHECKPOINT_COL := Color(0.25, 1.0, 0.55)
const RUNUP_STEPS := 20  # rozjezd před startem: 20 × 4 m
const RUNUP_STEP_PX := 40.0
const RUNOUT_STEPS := 40  # dojezd za cílem: 40 × 4 m
const ASPHALT_TILE_M := 20.0  # délka jedné dlaždice textury asfaltu (m)
const SAND := Color(0.78, 0.5, 0.28)
const TUBE_R := 26.0  # poloměr skleněného tubusu na Undersea (m)
const TUBE_CY := 8.0  # výška středu tubusu nad vozovkou (m)
const TUBE_SEG := 20  # úseků po obvodu
const SKY_FLOOR := -45.0  # hladina mraků pod mostem (Sky Bridge)
const TUBE_STEP := 80.0  # vzdálenost prstenců (px) = 8 m

const Comic3D := preload("res://scripts/view3d/comic_3d.gd")
## Brána a tribuna z Blenderu (tools/blender/make_track.py).
const TRACK_MODELS := preload("res://resources/models/track.glb")
## Balvany, kaktusy a sloup pro Canyon (tools/blender/make_canyon.py).
const CANYON_MODELS := preload("res://resources/models/canyon.glb")
## Objekty ostatních prostředí (tools/blender/make_nature.py).
const NATURE_MODELS := preload("res://resources/models/nature.glb")
const JungleValley := preload("res://scripts/view3d/jungle_valley.gd")
const Movers3D := preload("res://scripts/view3d/movers_3d.gd")

## Barvy obrubníků (střídavě) podle tématu; výchozí červeno-bílá.
const CURBS := {
	"night": [Color(0.85, 0.28, 0.94), Color(0.21, 0.82, 0.94)],
	"snow": [Color(0.2, 0.55, 0.85), WHITE],
	"sea": [Color(0.05, 0.6, 0.75), WHITE],
	"sky": [Color(1.0, 0.75, 0.25), WHITE],
	"jungle": [Color(0.2, 0.62, 0.3), Color(0.9, 0.85, 0.5)],
	"space": [Color(0.3, 0.55, 1.0), WHITE],
	"grid": [Color(0.04, 0.5, 1.0), Color(1.0, 0.3, 0.05)],
	"volcano": [Color(1.0, 0.42, 0.1), Color(0.1, 0.08, 0.08)],
	"sakura": [Color(0.9, 0.2, 0.3), WHITE],
	"aurora": [Color(0.2, 0.85, 0.6), WHITE],
}
## Barva oblouků nad tratí podle tématu (témata bez záznamu: beton).
const ARCH_COLORS := {
	"sunset": [Color(0.5, 0.34, 0.25), Color(0.66, 0.48, 0.34)],
	"night": [Color(0.12, 0.1, 0.2), Color(0.24, 0.2, 0.36)],
	"snow": [Color(0.62, 0.7, 0.8), Color(0.88, 0.93, 0.98)],
	"sky": [Color(0.8, 0.8, 0.88), Color(0.97, 0.95, 0.9)],
	"jungle": [Color(0.24, 0.17, 0.11), Color(0.4, 0.3, 0.18)],
	"volcano": [Color(0.1, 0.07, 0.07), Color(0.28, 0.14, 0.1)],
	"aurora": [Color(0.5, 0.6, 0.78), Color(0.82, 0.92, 1.0)],
}

## Vzhled prostředí podle `theme` tratě (TrackLayouts.CATALOG).
const THEMES := {
	"sunset": {
		"sky_top": Color(0.16, 0.26, 0.55), "sky_horizon": Color(0.957, 0.604, 0.243),  # #F49A3E
		"ground_horizon": Color(0.95, 0.52, 0.26), "ground_bottom": Color(0.35, 0.2, 0.18),
		"ambient": Color(1.0, 0.7, 0.55), "ambient_energy": 0.4,
		"fog": Color(1.0, 0.62, 0.36), "fog_density": 0.0004,
		"sun": Color(1.0, 0.66, 0.38), "sun_energy": 1.35, "sun_rot": Vector3(-11.0, -38.0, 0.0),
		"ground_tint": Color(1, 1, 1), "halo": true, "lamp": Color(1.0, 0.66, 0.32),
		"runoff": Color(0.686, 0.56, 0.466), "wall": RED,
		# Tonemapper a měkké dlouhé stíny nízkého slunce (jen jedno okno stínu = levné na mobilu).
		"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
		"shadows": true, "shadow_dist": 120.0,
		# Zrychlovač: oranžová magnetická matice s výstražnými pruhy.
		"boost": {"base": Color(0.16, 0.08, 0.04), "grid": Color(1.0, 0.55, 0.16),
			"chev": [Color(1.0, 0.82, 0.32), Color(1.0, 0.66, 0.2), Color(1.0, 0.5, 0.14)],
			"frame": Color(0.95, 0.5, 0.12), "hazard": Color(1.0, 0.78, 0.1), "post": Color(1.0, 0.6, 0.15)},
	},
	"night": {
		"sky_top": Color(0.02, 0.02, 0.1), "sky_horizon": Color(0.28, 0.1, 0.42),
		"ground_horizon": Color(0.18, 0.07, 0.3), "ground_bottom": Color(0.03, 0.02, 0.08),
		"ambient": Color(0.55, 0.45, 0.95), "ambient_energy": 0.55,
		"fog": Color(0.2, 0.08, 0.34), "fog_density": 0.0006,
		"sun": Color(0.6, 0.55, 1.0), "sun_energy": 0.7, "sun_rot": Vector3(-25.0, 20.0, 0.0),
		"ground_tint": Color(0.45, 0.4, 0.6), "halo": false, "lamp": Color(0.85, 0.28, 0.94),
		"runoff": Color(0.22, 0.2, 0.32), "wall": Color(0.85, 0.28, 0.94),
		"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
		"shadows": false, "shadow_dist": 100.0,
		# Zrychlovač: neonová digitální matice, azurová -> fialová.
		"boost": {"base": Color(0.03, 0.02, 0.09), "grid": Color(0.55, 0.2, 0.85),
			"chev": [Color(0.2, 0.9, 1.0), Color(0.45, 0.55, 1.0), Color(0.85, 0.3, 0.95)],
			"frame": Color(0.21, 0.82, 0.94), "post": Color(0.85, 0.28, 0.94)},
	},
	# Zima: studená obloha a mlha, nízké slunce; zrychlovače ledově modré. (Hory a stromy: _build_snow.)
	"snow": {
		"sky_top": Color(0.16, 0.34, 0.68), "sky_horizon": Color(0.9, 0.88, 0.9),
		"ground_horizon": Color(0.8, 0.86, 0.93), "ground_bottom": Color(0.45, 0.5, 0.6),
		"ambient": Color(0.75, 0.85, 1.0), "ambient_energy": 0.55,
		"fog": Color(0.78, 0.85, 0.94), "fog_density": 0.0003, "fog_sky": 0.25,
		"sun": Color(1.0, 0.9, 0.78), "sun_energy": 1.2, "sun_rot": Vector3(-14.0, 30.0, 0.0),
		"ground_tint": Color(1, 1, 1), "halo": true, "lamp": Color(1.0, 0.75, 0.4),
		"runoff": Color(0.85, 0.9, 0.96), "wall": Color(0.2, 0.55, 0.85),
		"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
		"shadows": true, "shadow_dist": 120.0,
		"boost": {"base": Color(0.04, 0.09, 0.16), "grid": Color(0.35, 0.75, 1.0),
			"chev": [Color(0.85, 0.97, 1.0), Color(0.5, 0.85, 1.0), Color(0.25, 0.65, 1.0)],
			"frame": Color(0.4, 0.8, 1.0), "hazard": Color(1.0, 0.8, 0.2), "post": Color(0.4, 0.85, 1.0)},
	},
	"sea": {
		"sky_top": Color(0.0, 0.12, 0.3), "sky_horizon": Color(0.05, 0.55, 0.7),
		"ground_horizon": Color(0.04, 0.4, 0.55), "ground_bottom": Color(0.0, 0.1, 0.2),
		"ambient": Color(0.4, 0.8, 0.95), "ambient_energy": 0.6,
		"fog": Color(0.02, 0.33, 0.47), "fog_density": 0.0017,
		"sun": Color(0.7, 0.95, 1.0), "sun_energy": 1.1, "sun_rot": Vector3(-68.0, 30.0, 0.0),
		"ground_tint": Color(1, 1, 1), "halo": false, "lamp": Color(0.26, 1.0, 0.79),
		"runoff": Color(0.16, 0.38, 0.45), "wall": Color(0.05, 0.6, 0.75),
		"tonemap": Environment.TONE_MAPPER_FILMIC, "exposure": 0.9, "white": 6.0,
		"shadows": false, "shadow_dist": 100.0,
		# Zrychlovač: hlubinná digitální matice (tyrkysová).
		"boost": {"base": Color(0.0, 0.12, 0.17), "grid": Color(0.1, 0.75, 0.85),
			"chev": [Color(0.55, 1.0, 0.95), Color(0.3, 0.95, 0.9), Color(0.15, 0.8, 0.9)],
			"frame": Color(0.2, 0.85, 0.9), "post": Color(0.26, 1.0, 0.79)},
	},
		# Dálnice nad mraky: zlatý východ slunce, světlé nebe.
		"sky": {
			"sky_top": Color(0.35, 0.58, 0.9), "sky_horizon": Color(1.0, 0.85, 0.5),
			"ground_horizon": Color(1.0, 0.85, 0.6), "ground_bottom": Color(0.8, 0.85, 0.95),
			"ambient": Color(0.95, 0.9, 0.85), "ambient_energy": 0.6,
			"fog": Color(1.0, 0.88, 0.65), "fog_density": 0.0002,
			"sun": Color(1.0, 0.85, 0.55), "sun_energy": 1.2, "sun_rot": Vector3(-9.0, -30.0, 0.0),
			"ground_tint": Color(0.82, 0.92, 1.0), "halo": true, "lamp": Color(1.0, 0.8, 0.4),
			"runoff": Color(0.62, 0.7, 0.85), "wall": Color(1.0, 0.75, 0.25),
			"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
			"shadows": false, "shadow_dist": 100.0,
			"boost": {"base": Color(0.12, 0.1, 0.06), "grid": Color(1.0, 0.8, 0.3),
				"chev": [Color(1.0, 0.95, 0.7), Color(1.0, 0.82, 0.35), Color(1.0, 0.65, 0.2)],
				"frame": Color(1.0, 0.8, 0.3), "post": Color(1.0, 0.85, 0.4)},
		},
		# Prales: zelená ranní mlha, měkké světlo.
		"jungle": {
			"sky_top": Color(0.3, 0.55, 0.5), "sky_horizon": Color(0.75, 0.9, 0.7),
			"ground_horizon": Color(0.5, 0.7, 0.5), "ground_bottom": Color(0.1, 0.22, 0.12),
			"ambient": Color(0.7, 0.95, 0.7), "ambient_energy": 0.6,
			"fog": Color(0.6, 0.8, 0.65), "fog_density": 0.0011,
			"sun": Color(1.0, 0.95, 0.75), "sun_energy": 1.1, "sun_rot": Vector3(-35.0, 25.0, 0.0),
			"ground_tint": Color(0.35, 0.6, 0.25), "halo": false, "lamp": Color(1.0, 0.9, 0.5),
			"runoff": Color(0.35, 0.33, 0.28), "wall": Color(0.2, 0.7, 0.3),
			"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
			"shadows": false, "shadow_dist": 100.0,
			"boost": {"base": Color(0.03, 0.1, 0.05), "grid": Color(0.4, 0.95, 0.3),
				"chev": [Color(0.85, 1.0, 0.5), Color(0.5, 0.95, 0.35), Color(0.25, 0.8, 0.3)],
				"frame": Color(0.45, 0.95, 0.3), "post": Color(0.6, 1.0, 0.4)},
		},
		# Vesmírná stanice: černé nebe, tvrdé slunce, Země na obzoru.
		"space": {
			"sky_top": Color(0.0, 0.0, 0.02), "sky_horizon": Color(0.02, 0.04, 0.12),
			"ground_horizon": Color(0.02, 0.03, 0.08), "ground_bottom": Color(0.0, 0.0, 0.02),
			"ambient": Color(0.5, 0.6, 0.9), "ambient_energy": 0.5,
			"fog": Color(0.02, 0.04, 0.1), "fog_density": 0.00012,
			"sun": Color(1.0, 0.97, 0.9), "sun_energy": 1.5, "sun_rot": Vector3(-30.0, 60.0, 0.0),
			"ground_tint": Color(0.3, 0.32, 0.4), "halo": false, "lamp": Color(0.5, 0.8, 1.0),
			"runoff": Color(0.3, 0.32, 0.38), "wall": Color(0.3, 0.7, 1.0),
			"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
			"shadows": false, "shadow_dist": 100.0,
			"boost": {"base": Color(0.02, 0.04, 0.12), "grid": Color(0.3, 0.7, 1.0),
				"chev": [Color(0.8, 0.95, 1.0), Color(0.45, 0.8, 1.0), Color(0.25, 0.55, 1.0)],
				"frame": Color(0.3, 0.7, 1.0), "post": Color(0.4, 0.8, 1.0)},
		},
		# Synthwave mřížka: černé nebe, modro-oranžové neonové prstence.
		"grid": {
			"sky_top": Color(0.0, 0.0, 0.03), "sky_horizon": Color(0.25, 0.05, 0.3),
			"ground_horizon": Color(0.1, 0.03, 0.15), "ground_bottom": Color(0.0, 0.0, 0.03),
			"ambient": Color(0.5, 0.5, 0.9), "ambient_energy": 0.5,
			"fog": Color(0.08, 0.03, 0.15), "fog_density": 0.0007,
			"sun": Color(0.6, 0.6, 1.0), "sun_energy": 0.6, "sun_rot": Vector3(-30.0, 20.0, 0.0),
			"ground_tint": Color(1, 1, 1), "halo": false, "lamp": Color(1.0, 0.5, 0.15),
			"runoff": Color(0.12, 0.1, 0.2), "wall": Color(1.0, 0.5, 0.15),
			"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
			"shadows": false, "shadow_dist": 100.0,
			"boost": {"base": Color(0.03, 0.02, 0.09), "grid": Color(1.0, 0.5, 0.15),
				"chev": [Color(0.3, 0.8, 1.0), Color(0.6, 0.6, 1.0), Color(1.0, 0.5, 0.15)],
				"frame": Color(1.0, 0.5, 0.15), "post": Color(0.3, 0.8, 1.0)},
		},
		# Sopečná pláň: rudé nebe, černý čedič se žhavými prasklinami, sopky na obzoru.
		"volcano": {
			"sky_top": Color(0.1, 0.03, 0.05), "sky_horizon": Color(0.88, 0.27, 0.08),
			"ground_horizon": Color(0.5, 0.15, 0.07), "ground_bottom": Color(0.08, 0.03, 0.03),
			"ambient": Color(1.0, 0.5, 0.35), "ambient_energy": 0.85,
			"fog": Color(0.5, 0.15, 0.08), "fog_density": 0.0007,
			"sun": Color(1.0, 0.42, 0.2), "sun_energy": 1.0, "sun_rot": Vector3(-12.0, -30.0, 0.0),
			"ground_tint": Color(1.9, 1.6, 1.5), "halo": true, "lamp": Color(1.0, 0.45, 0.1),
			"runoff": Color(0.2, 0.14, 0.12), "wall": Color(1.0, 0.35, 0.1),
			"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
			"shadows": false, "shadow_dist": 100.0,
			"boost": {"base": Color(0.14, 0.03, 0.02), "grid": Color(1.0, 0.35, 0.08),
				"chev": [Color(1.0, 0.9, 0.4), Color(1.0, 0.6, 0.15), Color(1.0, 0.3, 0.08)],
				"frame": Color(1.0, 0.4, 0.1), "hazard": Color(1.0, 0.8, 0.1), "post": Color(1.0, 0.5, 0.12)},
		},
		# Japonská zahrada: růžový soumrak, sakury, brány torii, hory se sněhem.
		"sakura": {
			"sky_top": Color(0.35, 0.38, 0.7), "sky_horizon": Color(1.0, 0.72, 0.78),
			"ground_horizon": Color(0.95, 0.75, 0.8), "ground_bottom": Color(0.3, 0.4, 0.3),
			"ambient": Color(1.0, 0.85, 0.9), "ambient_energy": 0.6,
			"fog": Color(1.0, 0.78, 0.84), "fog_density": 0.0006,
			"sun": Color(1.0, 0.78, 0.7), "sun_energy": 1.1, "sun_rot": Vector3(-15.0, -35.0, 0.0),
			"ground_tint": Color(1, 1, 1), "halo": true, "lamp": Color(1.0, 0.75, 0.8),
			"runoff": Color(0.7, 0.62, 0.55), "wall": Color(0.9, 0.2, 0.3),
			"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
			"shadows": false, "shadow_dist": 100.0,
			"boost": {"base": Color(0.14, 0.05, 0.09), "grid": Color(1.0, 0.45, 0.65),
				"chev": [Color(1.0, 0.95, 0.97), Color(1.0, 0.7, 0.82), Color(1.0, 0.45, 0.65)],
				"frame": Color(1.0, 0.55, 0.72), "hazard": Color(1.0, 0.85, 0.9), "post": Color(1.0, 0.6, 0.75)},
		},
		# Polární noc: hvězdy, záclony polární záře, zasněžená pláň s tmavými jehličnany.
		"aurora": {
			"sky_top": Color(0.0, 0.02, 0.09), "sky_horizon": Color(0.05, 0.2, 0.3),
			"ground_horizon": Color(0.1, 0.25, 0.35), "ground_bottom": Color(0.02, 0.05, 0.1),
			"ambient": Color(0.5, 0.7, 1.0), "ambient_energy": 0.55,
			"fog": Color(0.05, 0.12, 0.22), "fog_density": 0.0005,
			"sun": Color(0.5, 0.7, 1.0), "sun_energy": 0.6, "sun_rot": Vector3(-30.0, 20.0, 0.0),
			"ground_tint": Color(0.6, 0.75, 1.0), "halo": false, "lamp": Color(0.4, 1.0, 0.7),
			"runoff": Color(0.35, 0.42, 0.55), "wall": Color(0.2, 0.9, 0.6),
			"tonemap": Environment.TONE_MAPPER_ACES, "exposure": 1.0, "white": 6.0,
			"shadows": false, "shadow_dist": 100.0,
			"boost": {"base": Color(0.02, 0.08, 0.1), "grid": Color(0.2, 1.0, 0.6),
				"chev": [Color(0.8, 1.0, 0.9), Color(0.35, 1.0, 0.7), Color(0.6, 0.4, 1.0)],
				"frame": Color(0.3, 1.0, 0.65), "post": Color(0.5, 0.5, 1.0)},
		},
}
@export var track: SplineTrack
@export var car: Car
@export var hide_2d := true

var car_model: CarModel3D
var _env: Environment
var _start_lamps: Array[StandardMaterial3D] = []
var _green_t := 0.0

var _pts := PackedVector2Array()
var _nrm := PackedVector2Array()
var _tan := PackedVector2Array()
var _pts_off := PackedFloat32Array()
var _off := PackedFloat32Array()  # ujetá vzdálenost (px) každého bodu
var _h := PackedFloat32Array()  # výška středové čáry (m)
var _bank := PackedFloat32Array()  # klopení (rad), jen vzhled
var _origin := Vector2.ZERO
var _total := 1.0
var _radius := 500.0  # poloměr scény okolo středu (m)
var _center := Vector3.ZERO
var _podium_pos := Vector3(1.0e9, 0.0, 0.0)
var waterfall_spots: Array = []  # [pozice, směr k trati] (pro snímky)
var _stand_slots: Array = []  # [střed, tečna, kolmice, strana] každé tribuny (pro diváky)
var _model_cache := {}  # díl z .glb -> [[jméno materiálu, pole povrchu], ...]
var _weather: CPUParticles3D
var _weather_dir := Vector3.FORWARD
var _weather_prev := Vector3.ZERO


func _ready() -> void:
	if hide_2d:
		track.visible = false
		car.visible = false
	_build_environment()
	apply_quality()
	GameSettings.changed.connect(apply_quality)
	_build_track()
	car_model = CarModel3D.new()
	add_child(car_model)
	# Lakování z garáže (GameSettings); výchozí hodnoty odpovídají původnímu vzhledu.
	car_model.setup(car, GameSettings.color_primary, GameSettings.color_secondary,
		GameSettings.color_helmet)
	car_model.snap()


func snap() -> void:
	car_model.snap()


## Glow (několik rozmazávacích průchodů) a korekce barev jsou jen na vysoké kvalitě;
## filmový post-process shader dělá kontrast a sytost sám.
func apply_quality() -> void:
	if _env == null:
		return
	var hi := GameSettings.quality >= 2
	_env.glow_enabled = hi  # na nízké kvalitě glow v Compatibility nebylo vidět (LDR), jen by stálo výkon
	_env.adjustment_enabled = hi


# --- Prostředí: západ slunce ------------------------------------------------

func _theme() -> Dictionary:
	return THEMES.get(TrackLayouts.info(track.track_id).get("theme", "sunset"), THEMES["sunset"])


func _build_environment() -> void:
	var th := _theme()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = th["sky_top"]
	sky_mat.sky_horizon_color = th["sky_horizon"]
	sky_mat.sky_curve = 0.18
	sky_mat.ground_horizon_color = th["ground_horizon"]
	sky_mat.ground_bottom_color = th["ground_bottom"]
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 32.0
	sky_mat.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = th["ambient"]
	env.ambient_light_energy = th["ambient_energy"]
	env.tonemap_mode = th["tonemap"]
	env.tonemap_exposure = th["exposure"]
	env.tonemap_white = th["white"]
	env.fog_enabled = true
	env.fog_light_color = th["fog"]
	env.fog_density = th["fog_density"]
	env.fog_sun_scatter = 0.35
	env.fog_sky_affect = th.get("fog_sky", 1.0)  # mlha nesmí vybělit celou oblohu (zima)
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.18
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = th["sun_rot"]  # nízké slunce / měsíc
	sun.light_color = th["sun"]
	sun.light_energy = th["sun_energy"]
	if th["shadows"] and GameSettings.quality >= 1:  # stíny jsou na mobilu nejdražší; na nízké kvalitě pryč
		# Jediné okno stínu (ORTHOGONAL), menší atlas: nízké slunce dává dlouhé stíny
		# sloupů, bran a kaňonu; vyšší bias kvůli ostrému úhlu dopadu na vozovku.
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = th["shadow_dist"]
		sun.shadow_bias = 0.08
		sun.shadow_normal_bias = 2.0
		sun.shadow_blur = 2.0
	add_child(sun)
	# Záře slunce (náhrada lens flare): billboard ve směru slunce, bez mlhy.
	if not th.get("halo", true):
		return
	var halo := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(1500.0, 1500.0)
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = Scenery3D.make_halo_texture()
	hm.disable_fog = true
	hm.no_depth_test = false
	hq.material = hm
	halo.mesh = hq
	halo.position = sun.basis.z * 2900.0
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # jinak by zastínil celou scénu
	halo.top_level = false
	add_child(halo)


# --- Trať ------------------------------------------------------------------

func _build_track() -> void:
	_origin = track.global_position
	_total = track.get_length()
	var baked := track.curve.get_baked_points()
	if not track.open_track and baked.size() > 2:
		baked.remove_at(baked.size() - 1)  # poslední = první
	# Skutečná ujetá vzdálenost každého vzorku (výška se bere z get_height(offset);
	# dřív se offset počítal rovnoměrně a o pár metrů ujížděl => auto pod mostovkou).
	var cum := PackedFloat32Array()
	var acc := 0.0
	for k in baked.size():
		if k > 0:
			acc += baked[k].distance_to(baked[k - 1])
		cum.append(acc)
	_pts_off.clear()
	# Rozjezd před startem: rovný úsek se zdmi a obrubníky (jen vizuálně, záporné offsety),
	# aby za autem nekončila silnice uprostřed písku.
	if track.open_track and baked.size() > 2:
		var back := (baked[0] - baked[mini(2, baked.size() - 1)]).normalized()
		for k in range(RUNUP_STEPS, 0, -1):
			_pts.append(baked[0] + back * RUNUP_STEP_PX * float(k))
			_pts_off.append(-RUNUP_STEP_PX * float(k))
	for i in range(0, baked.size(), STRIDE):
		_pts.append(baked[i])
		_pts_off.append(cum[i])
	# Otevřená trať: koncový bod musí být v mesh vždy (jinak by končila o kus před cílem).
	var last := baked.size() - 1
	if track.open_track and last % STRIDE != 0:
		_pts.append(baked[last])
		_pts_off.append(cum[last])
	# Dojezd za cílem: rovný úsek se zdmi (jen vizuálně, offsety nad délku tratě), aby silnice
	# nekončila hned za cílovou čárou.
	if track.open_track and baked.size() > 2:
		var fwd := (baked[last] - baked[maxi(last - 2, 0)]).normalized()
		for k in range(1, RUNOUT_STEPS + 1):
			_pts.append(baked[last] + fwd * RUNUP_STEP_PX * float(k))
			_pts_off.append(cum[last] + RUNUP_STEP_PX * float(k))
	var n := _pts.size()
	if n < 3:
		return
	_nrm.resize(n)
	_tan.resize(n)
	_off.resize(n)
	_h.resize(n)
	_bank.resize(n)
	var lo := _pts[0]
	var hi := _pts[0]
	for i in n:
		var prev_i := (i - 1 + n) % n
		var next_i := (i + 1) % n
		if track.open_track:
			prev_i = maxi(i - 1, 0)
			next_i = mini(i + 1, n - 1)
		var t := (_pts[next_i] - _pts[prev_i]).normalized()
		_tan[i] = t
		_nrm[i] = Vector2(-t.y, t.x)
		_off[i] = _pts_off[i]
		_h[i] = track.get_height(clampf(_off[i], 0.0, _total))
		_bank[i] = track.get_bank(clampf(_off[i], 0.0, _total))
		lo = lo.min(_pts[i])
		hi = hi.max(_pts[i])
	var c2 := (lo + hi) * 0.5 + _origin
	_center = Vector3(c2.x, 0.0, c2.y) * PX_TO_M
	_radius = maxf(hi.x - lo.x, hi.y - lo.y) * PX_TO_M * 0.5

	var hw := track.half_width
	var cw := track.curb_width
	var rw := track.runoff_width
	var a := hw - cw
	var up := Vector3.UP
	var road := SurfaceTool.new()  # osvětlená geometrie (vertex color)
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var neon := SurfaceTool.new()  # svítící (unshaded) pruhy a šipky
	neon.begin(Mesh.PRIMITIVE_TRIANGLES)
	var asph_st := SurfaceTool.new()  # asfalt s UV (textura se stopami pneumatik)
	asph_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Otevřená trať nemá spojku konec → začátek (segmenty jen mezi sousedy).
	var segs := n if not track.open_track else n - 1
	var th_runoff: Color = _theme()["runoff"]
	var th_wall: Color = _theme()["wall"]
	var curb: Array = CURBS.get(_theme_id(), [RED, WHITE])
	for i in segs:
		var j := (i + 1) % n
		var asph := (ASPHALT_A if (i / 6) % 2 == 0 else ASPHALT_B) * ASPHALT_BRIGHT
		# u = napříč (0–1 přes asfalt), v = ujetá vzdálenost / délka dlaždice textury.
		var v0 := _off[i] * PX_TO_M / ASPHALT_TILE_M
		var v1 := (_off[i] + _p(i, 0.0, 0.0).distance_to(_p(j, 0.0, 0.0)) / PX_TO_M) * PX_TO_M / ASPHALT_TILE_M
		var pa := _p(i, -a, 0.0)
		var pb := _p(i, a, 0.0)
		var pc := _p(j, -a, 0.0)
		var pd := _p(j, a, 0.0)
		Scenery3D.tri(asph_st, pa, pb, pc, up, asph, asph, asph, Vector2(0, v0), Vector2(1, v0), Vector2(0, v1))
		Scenery3D.tri(asph_st, pb, pd, pc, up, asph, asph, asph, Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
		# Neonové okraje (modré) a pruhy jízdních pruhů (fialové, čárkované).
		for s: float in [-1.0, 1.0]:
			_q(neon, _p(i, s * (a - 6.0), 0.05), _p(i, s * (a - 12.0), 0.05),
				_p(j, s * (a - 6.0), 0.05), _p(j, s * (a - 12.0), 0.05), up, NEON_BLUE)
			if (i / 5) % 3 != 2:
				_q(neon, _p(i, s * a * 0.45 - 2.5, 0.05), _p(i, s * a * 0.45 + 2.5, 0.05),
					_p(j, s * a * 0.45 - 2.5, 0.05), _p(j, s * a * 0.45 + 2.5, 0.05), up, NEON_PURPLE)
		if (i / 4) % 2 == 0:
			_q(road, _p(i, -1.5, 0.06), _p(i, 1.5, 0.06), _p(j, -1.5, 0.06), _p(j, 1.5, 0.06), up, WHITE)
		var stripe: Color = curb[0] if (i / 3) % 2 == 0 else curb[1]
		var wall_col: Color = th_wall if (i / 4) % 2 == 0 else WHITE
		for s: float in [-1.0, 1.0]:
			_q(road, _p(i, s * a, 0.04), _p(i, s * hw, 0.04), _p(j, s * a, 0.04), _p(j, s * hw, 0.04), up, stripe)
			# Výjezd: betonový pás (u nadjezdu je to krajnice mostovky).
			_q(road, _p(i, s * hw, 0.0), _p(i, s * (hw + rw), 0.0), _p(j, s * hw, 0.0),
				_p(j, s * (hw + rw), 0.0), up, th_runoff)
			var off: float = s * (hw + rw)
			var inward: Vector3 = -s * Vector3(_nrm[i].x, 0.0, _nrm[i].y)
			_q(road, _p(i, off, 0.0), _p(i, off, WALL_HEIGHT), _p(j, off, 0.0), _p(j, off, WALL_HEIGHT), inward, wall_col)
			# Neonová linka na horní hraně zdi (fialová / modrá podle strany).
			var wn := NEON_PURPLE if s > 0.0 else NEON_BLUE
			_q(neon, _p(i, off, WALL_HEIGHT + 0.02), _p(i, off + s * 4.0, WALL_HEIGHT + 0.02),
				_p(j, off, WALL_HEIGHT + 0.02), _p(j, off + s * 4.0, WALL_HEIGHT + 0.02), up, wn)
			# Bok mostovky.
			var outward := -inward
			_q(road, _p(i, off, 0.0), _p(i, off, -DECK_THICKNESS), _p(j, off, 0.0),
				_p(j, off, -DECK_THICKNESS), outward, Scenery3D.CONCRETE_DARK)
		# Spodek mostovky (vidět zespodu, když pod ním projíždíš).
		if _h[i] > 1.5 or _h[j] > 1.5:
			# U tratě s křížením je spodek nadjezdu světlejší a má dvě řady svítících pásů,
			# jinak by podjezd byl obrovská tmavá plocha.
			var under_col: Color = Scenery3D.CONCRETE_DARK
			if track.bridge_offset >= 0.0:
				under_col = Color(0.6, 0.65, 0.73)
				if (i / 3) % 2 == 0:
					for s: float in [-1.0, 1.0]:
						var lc := s * (hw * 0.55)
						_q(neon, _p(i, lc - 0.6, -DECK_THICKNESS - 0.03), _p(i, lc + 0.6, -DECK_THICKNESS - 0.03),
							_p(j, lc - 0.6, -DECK_THICKNESS - 0.03), _p(j, lc + 0.6, -DECK_THICKNESS - 0.03), -up,
							Color(0.75, 0.95, 1.0))
			_q(road, _p(i, -(hw + rw), -DECK_THICKNESS), _p(i, hw + rw, -DECK_THICKNESS),
				_p(j, -(hw + rw), -DECK_THICKNESS), _p(j, hw + rw, -DECK_THICKNESS), -up,
				under_col)

	# Zrychlovače (nitro pady) přes celou šířku asfaltu, vzhled podle stylu trati.
	_build_boost_pads(road, neon)
	_build_slow_patches()

	# Startovní čára a brána s cílovými vlajkami (u otevřené trati i cílová brána na konci).
	_start_line(road, START_GATE_PX, true)
	if track.open_track:
		_start_line(road, _total, false)
	_build_pillars(road)
	_build_start_grid(road)
	if not _is_sea() and not _theme_is("sky", "space", "grid"):
		_build_stands(road, neon)
		_build_crowd()
	_build_gantries(road, neon)
	_build_lamps(road, neon)
	_build_trackside(road, neon)
	_build_tunnels(road, neon)

	var asph_tex := Scenery3D.make_asphalt_textures()
	var asph_mat := StandardMaterial3D.new()
	asph_mat.vertex_color_use_as_albedo = true
	asph_mat.albedo_texture = asph_tex[0]
	asph_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# Světlejší (hrubší) zrno, stopy pneumatik jsou tmavší = lesklejší (roughness z téhož kanálu).
	asph_mat.roughness = 0.55 if _theme_is("night") else 1.0  # Neon = mokrý, lesklejší asfalt
	asph_mat.roughness_texture = asph_tex[0]
	asph_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	asph_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ai := MeshInstance3D.new()
	ai.mesh = asph_st.commit()
	ai.material_override = asph_mat
	add_child(ai)

	var road_mat := StandardMaterial3D.new()
	road_mat.vertex_color_use_as_albedo = true
	road_mat.roughness = 0.9
	road_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = road.commit()
	mi.material_override = road_mat
	add_child(mi)

	var neon_mat := _neon_material()
	neon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ni := MeshInstance3D.new()
	ni.mesh = neon.commit()
	ni.material_override = neon_mat
	add_child(ni)

	_build_ground()
	if _is_sea():
		_build_sea()
	elif _is_snow():
		_build_snow()
	elif _theme_is("sky"):
		_build_sky()
	elif _theme_is("jungle"):
		_build_jungle()
	elif _theme_is("space"):
		_build_space()
	elif _theme_is("grid"):
		_build_grid()
	elif _theme_is("volcano"):
		_build_volcano()
	elif _theme_is("sakura"):
		_build_sakura()
	elif _theme_is("aurora"):
		_build_aurora()
	else:
		_build_canyon_and_city()
	_build_finish_podium()
	_build_roadside()
	_build_movers()
	_build_weather()


func _build_ground() -> void:
	var size := (_radius + 3000.0) * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Scenery3D.make_seabed_texture() if _is_sea() else \
		Scenery3D.make_snow_texture() if (_is_snow() or _theme_is("sky", "space", "aurora")) else \
		Scenery3D.make_grid_texture() if _theme_is("grid") else \
		Scenery3D.make_lava_texture() if _theme_is("volcano") else \
		Scenery3D.make_petal_texture() if _theme_is("sakura") else Scenery3D.make_sand_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.uv1_scale = Vector3(size / 160.0, size / 160.0, 1.0)
	mat.roughness = 1.0
	mat.albedo_color = _theme()["ground_tint"]
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = mat
	mi.position = Vector3(_center.x, SKY_FLOOR if _theme_is("sky") else -0.15, _center.z)
	add_child(mi)


# --- Kaňon a město --------------------------------------------------------

func _build_canyon_and_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var rocks := SurfaceTool.new()
	rocks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var towers := SurfaceTool.new()
	towers.begin(Mesh.PRIMITIVE_TRIANGLES)
	var neon := SurfaceTool.new()
	neon.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Skály: kruh okolo trati, hustší na „západní“ polovině (kaňon vlevo).
	var r0 := _radius + 160.0
	for i in 60:
		var ang := TAU * i / 60.0 + rng.randf_range(-0.03, 0.03)
		var west := 0.5 + 0.5 * cos(ang - PI)  # 1 = západ, 0 = východ
		var dist := r0 + rng.randf_range(0.0, 380.0) + (1.0 - west) * 500.0
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var w := rng.randf_range(60.0, 190.0)
		var hgt := rng.randf_range(50.0, 190.0) * (0.45 + 0.7 * west)
		_mesa(rocks, pos, rng, w, hgt, Scenery3D.ROCK_DARK, Scenery3D.ROCK_MID, Scenery3D.ROCK_LIGHT)

	# Město: východní polovina, za kaňonem a částečně mezi skalami.
	for i in 240:
		var ang := TAU + rng.randf_range(-1.9, 1.9)  # kolem východu
		var dist := r0 + 380.0 + rng.randf_range(0.0, 1000.0)
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var w := rng.randf_range(22.0, 60.0)
		var hgt := rng.randf_range(45.0, 170.0) + (dist - r0) * rng.randf_range(0.0, 0.2)
		var yaw := ang + rng.randf_range(-0.2, 0.2)
		var t := Vector3(cos(yaw), 0.0, sin(yaw))
		var nn := Vector3(-sin(yaw), 0.0, cos(yaw))
		var d := w * rng.randf_range(0.7, 1.2)
		var tint := Color(0.75, 0.7, 0.75).lerp(Color(1.0, 0.8, 0.6), rng.randf())
		var style := rng.randi_range(0, 4)
		var across := Basis(t, Vector3.UP, nn)
		var paint := {"wall": tint, "trim": tint * 0.45, "glow_a": NEON_BLUE if i % 2 == 0 else Color(0.85, 0.28, 0.94)}
		_add_model(towers, "tower_%d" % style, Transform3D(across * Basis.from_scale(Vector3(w, hgt, d)), pos),
			paint, neon, Vector2(48.0, 96.0))
		# Anténa s červeným světlem na vyšších věžích.
		if rng.randf() < 0.5 and style != 2 and style != 3:
			_add_model(towers, "antenna", Transform3D(across, pos + Vector3.UP * hgt * 1.02),
				{"trim": tint * 0.5, "glow_a": Color(1.0, 0.15, 0.1)}, neon)
		# Svítící svislá hrana na každém pátém věžáku.
		if i % 5 == 0 and style == 0:
			var corner := pos + t * w * 0.5 + nn * d * 0.5
			var ec := Color(0.4, 1.4, 1.7) if i % 2 == 0 else Color(1.5, 0.4, 1.6)
			Scenery3D.obox(neon, corner, t, nn, 0.7, hgt * 0.61, 0.7, 1.0, ec, ec)

	# Balvany a kaktusy u trati (nikdy na ní: hlídá se vzdálenost od středové čáry).
	var lo3 := _center - Vector3(_radius * 1.3, 0.0, _radius * 1.3)
	var span := _radius * 2.6
	var placed := 0
	var tries := 0
	while placed < 150 and tries < 4000:
		tries += 1
		var q := Vector3(lo3.x + rng.randf() * span, 0.0, lo3.z + rng.randf() * span)
		var p2 := Vector2(q.x, q.z) / PX_TO_M - _origin
		var best := INF
		for k in range(0, _pts.size(), 3):
			best = minf(best, _pts[k].distance_squared_to(p2))
		var lim := track.half_width + track.runoff_width + 120.0
		if best < lim * lim or best > 2200.0 * 2200.0:
			continue
		if placed % 3 == 0:
			_add_cactus(rocks, q, rng)
		else:
			_add_boulder(rocks, q, rng, rng.randf_range(3.0, 11.0), rng.randf_range(2.0, 8.0))
		placed += 1

	# Vzdálené vícepatrové dálnice mezi věžáky.
	for k in 3:
		var ang := PI + rng.randf_range(-1.3, 1.3) + PI
		var dist := r0 + 600.0 + rng.randf_range(0.0, 500.0)
		var mid := _center + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var dir := Vector3(-sin(ang), 0.0, cos(ang))
		var perp := Vector3(cos(ang), 0.0, sin(ang))
		var lvl := 30.0 + k * 14.0
		Scenery3D.obox(towers, mid + Vector3.UP * lvl, dir, perp, 700.0, 3.0, 16.0, 1.0,
			Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE_DARK)
		for s: float in [-1.0, 1.0]:
			Scenery3D.obox(neon, mid + Vector3.UP * (lvl + 3.0) + perp * s * 7.0, dir, perp, 700.0,
				0.4, 0.6, 1.0, NEON_BLUE, NEON_BLUE)
		for q in range(-3, 4, 2):
			Scenery3D.obox(towers, mid + dir * (q * 100.0), dir, perp, 6.0, lvl, 6.0, 1.0,
				Scenery3D.CONCRETE, Scenery3D.CONCRETE)

	var rock_mat := StandardMaterial3D.new()
	rock_mat.vertex_color_use_as_albedo = true
	rock_mat.roughness = 1.0
	Comic3D.toon(rock_mat, false)
	var ri := MeshInstance3D.new()
	ri.mesh = rocks.commit()
	ri.material_override = rock_mat
	add_child(ri)

	var tower_mat := StandardMaterial3D.new()
	tower_mat.vertex_color_use_as_albedo = true
	var wtex := Scenery3D.make_window_texture(7)
	tower_mat.albedo_texture = wtex
	tower_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	tower_mat.emission_enabled = true
	tower_mat.emission_texture = wtex
	tower_mat.emission_energy_multiplier = 1.6
	tower_mat.roughness = 0.8
	var ti := MeshInstance3D.new()
	ti.mesh = towers.commit()
	ti.material_override = tower_mat
	add_child(ti)

	var neon_mat := _neon_material()
	var nm := MeshInstance3D.new()
	nm.mesh = neon.commit()
	nm.material_override = neon_mat
	add_child(nm)



# --- Zima (trať Frost Run) ---------------------------------------------------

func _is_snow() -> bool:
	return TrackLayouts.info(track.track_id).get("theme", "") == "snow"


## Zasněžené hory v kruhu okolo trati a jehličnany podél silnice (dva meshe, žádné město).
func _build_snow() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7311
	var peaks := SurfaceTool.new()
	peaks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trees := SurfaceTool.new()
	trees.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r0 := _radius + 220.0
	for i in 44:
		var ang := TAU * i / 44.0 + rng.randf_range(-0.05, 0.05)
		var dist := r0 + rng.randf_range(0.0, 650.0)
		var pw := rng.randf_range(120.0, 320.0)
		var ph := rng.randf_range(90.0, 330.0)
		# Hora nesmí zasahovat do trati (konec trati může ležet blízko prstence): odsuň ji dál.
		var dir3 := Vector3(cos(ang), 0.0, sin(ang))
		var pos := _center + dir3 * dist
		for _n in 60:
			var pp := Vector2(pos.x, pos.z) / PX_TO_M - _origin
			var dmin := INF
			for k in range(0, _pts.size(), 2):
				dmin = minf(dmin, _pts[k].distance_squared_to(pp))
			if sqrt(dmin) * PX_TO_M > pw * 1.1 + 80.0:
				break
			dist += 60.0
			pos = _center + dir3 * dist
		_peak(peaks, pos, rng, pw, ph,
			Color(0.08, 0.11, 0.2), Color(0.28, 0.36, 0.52), Color(1.0, 1.0, 1.0), 0.42)
	# Stromy a kameny podél trati (nikdy na ní ani v dosahu zdí).
	var lo := _center - Vector3(_radius * 1.3, 0.0, _radius * 1.3)
	var span := _radius * 2.6
	var placed := 0
	var tries := 0
	var lim := track.half_width + track.runoff_width + 70.0
	# Lesíky: střed shluku mimo trať, kolem něj 6–14 stromů (menší na okrajích) a občas kámen.
	while placed < 320 and tries < 12000:
		tries += 1
		var cq := Vector3(lo.x + rng.randf() * span, 0.0, lo.z + rng.randf() * span)
		var cp := Vector2(cq.x, cq.z) / PX_TO_M - _origin
		var cbest := INF
		for k in range(0, _pts.size(), 2):
			cbest = minf(cbest, _pts[k].distance_squared_to(cp))
		if cbest < (lim + 20.0) * (lim + 20.0) or cbest > 2500.0 * 2500.0:
			continue
		var grove := rng.randi_range(6, 14)
		var gr := rng.randf_range(18.0, 40.0)
		for g in grove:
			var a2 := rng.randf() * TAU
			var rr := gr * sqrt(rng.randf())
			var q := cq + Vector3(cos(a2), 0.0, sin(a2)) * rr
			var p2 := Vector2(q.x, q.z) / PX_TO_M - _origin
			var best := INF
			for k in range(0, _pts.size(), 2):
				best = minf(best, _pts[k].distance_squared_to(p2))
			if best < lim * lim or _tree_blocked(q):
				continue
			_pine(trees, q, rng, rng.randf_range(7.0, 16.0) * (1.15 - 0.5 * rr / gr))
			placed += 1
		if rng.randf() < 0.4:
			_boulder_col(peaks, cq, rng, rng.randf_range(3.0, 10.0), rng.randf_range(2.0, 7.0),
				Color(0.3, 0.34, 0.42), Color(0.6, 0.66, 0.74), Color(0.97, 0.98, 1.0))
	# Dálná řada vyšších hor v mlze (světlá, modrá); leží daleko za prstencem.
	for i in 26:
		var fa := TAU * i / 26.0 + rng.randf_range(-0.1, 0.1)
		var fpos := _center + Vector3(cos(fa), 0.0, sin(fa)) * (_radius + 1500.0 + rng.randf_range(0.0, 900.0))
		_peak(peaks, fpos, rng, rng.randf_range(350.0, 700.0), rng.randf_range(300.0, 620.0),
			Color(0.45, 0.55, 0.72), Color(0.66, 0.74, 0.88), Color(1.0, 1.0, 1.0), 0.38)
	_build_snow_clouds(rng)
	for st: SurfaceTool in [peaks, trees]:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 1.0
		Comic3D.toon(m, false)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		add_child(mi)


## Vysoké řídké mraky nad zimní krajinou (zploštělé koule v MultiMesh, bez stínu).
func _build_snow_clouds(rng: RandomNumberGenerator) -> void:
	var count := 46
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sph := SphereMesh.new()
	sph.radial_segments = 12
	sph.rings = 6
	mm.mesh = sph
	mm.instance_count = count
	for i in count:
		var ang := TAU * i / count + rng.randf_range(-0.1, 0.1)
		var d := _radius + rng.randf_range(300.0, 3200.0)
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * d
		pos.y = rng.randf_range(380.0, 620.0)
		var w := rng.randf_range(260.0, 620.0)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(
			Vector3(w, w * rng.randf_range(0.12, 0.2), w * rng.randf_range(0.5, 0.9))).rotated(Vector3.UP, rng.randf() * TAU), pos))
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.albedo_color = Color(1.0, 1.0, 1.0, 0.55)
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cmi := MultiMeshInstance3D.new()
	cmi.multimesh = mm
	cmi.material_override = cm
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cmi)


# --- Další prostředí: Sky Bridge, Jungle, Orbital, Grid -----------------------

func _theme_is(a: String, b := "", c := "") -> bool:
	var t: String = TrackLayouts.info(track.track_id).get("theme", "")
	return t == a or (b != "" and t == b) or (c != "" and t == c)


## Náhodné body mimo trať (pro dekorace); `clear` = min. vzdálenost od středové čáry v px.
func _scatter(rng: RandomNumberGenerator, count: int, clear: float, far: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var lo := _center - Vector3(_radius * 1.3, 0.0, _radius * 1.3)
	var span := _radius * 2.6
	var tries := 0
	while out.size() < count and tries < count * 40:
		tries += 1
		var q := Vector3(lo.x + rng.randf() * span, 0.0, lo.z + rng.randf() * span)
		var p2 := Vector2(q.x, q.z) / PX_TO_M - _origin
		var best := INF
		for k in range(0, _pts.size(), 3):
			best = minf(best, _pts[k].distance_squared_to(p2))
		if best < clear * clear or best > far * far or _tree_blocked(q):
			continue
		out.append(q)
	return out


func _commit_toon(st: SurfaceTool, glow := false) -> void:
	var m: StandardMaterial3D
	if glow:
		m = _neon_material()
	else:
		m = StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 1.0
		Comic3D.toon(m, false)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)


func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Sky Bridge: moře průhledných mraků (zploštělé koule v MultiMesh), vzdálené mosty na pilířích.
func _build_sky() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5105
	var mass := _new_st()
	var spots: Array[Vector3] = []  # x,z = pozice, y = velikost
	# Mraky stojí min. 150 m od osy (jsou do 120 m široké, aby nezakryly trať).
	for q: Vector3 in _scatter(rng, 200, 1500.0, 4000.0):
		spots.append(Vector3(q.x, SKY_FLOOR + rng.randf_range(0.0, 30.0), q.z))
	var r0 := _radius + 400.0
	for i in 40:
		var ang := TAU * i / 40.0 + rng.randf_range(-0.08, 0.08)
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * (r0 + rng.randf_range(0.0, 1200.0))
		spots.append(Vector3(pos.x, SKY_FLOOR + rng.randf_range(0.0, 40.0), pos.z))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sph := SphereMesh.new()
	sph.radial_segments = 12
	sph.rings = 6
	mm.mesh = sph
	mm.instance_count = spots.size()
	for i in spots.size():
		var w := rng.randf_range(50.0, 120.0)
		if i >= 200:
			w = rng.randf_range(140.0, 320.0)
		var tr := Transform3D(Basis.from_scale(Vector3(w, w * rng.randf_range(0.18, 0.3), w * rng.randf_range(0.7, 1.2))), spots[i])
		mm.set_instance_transform(i, tr)
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.albedo_color = Color(1.0, 1.0, 1.0, 0.5)
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cmi := MultiMeshInstance3D.new()
	cmi.multimesh = mm
	cmi.material_override = cm
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cmi)
	# Dálné mosty: dlouhá mostovka na pilířích mizející v mracích.
	for k in 6:
		var ang := TAU * k / 6.0 + rng.randf_range(-0.2, 0.2)
		var mid := _center + Vector3(cos(ang), 0.0, sin(ang)) * (_radius + 900.0 + rng.randf_range(0.0, 600.0))
		var dir := Vector3(-sin(ang), 0.0, cos(ang))
		var perp := Vector3(cos(ang), 0.0, sin(ang))
		var lvl := 24.0 + k * 6.0
		Scenery3D.obox(mass, mid + Vector3.UP * lvl, dir, perp, 900.0, 3.0, 18.0, 1.0,
			Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE)
		for q in range(-4, 5, 2):
			_add_pier(mass, mid + dir * (q * 100.0) + Vector3.UP * SKY_FLOOR, dir, lvl - SKY_FLOOR - 1.5, false, 3.5)
	_commit_toon(mass)


## Jungle Falls: obří stromy, skalní stěny s vodopády.
func _build_jungle() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1919
	var trees := _new_st()
	var rocks := _new_st()
	var falls := _new_st()
	# Údolí kolem trati (osa po ~10 m).
	var path := PackedVector2Array()
	for k in _pts.size():
		var p := (_pts[k] + _origin) * PX_TO_M
		if path.is_empty() or path[path.size() - 1].distance_to(p) >= 10.0:
			path.append(p)
	var valley := JungleValley.new(path, rng)
	valley.build_terrain(rocks, rng)
	valley.build_river(falls, rng)
	valley.build_falls(falls, rng)
	waterfall_spots = valley.spots
	# Stromy na dně, na stěnách i na hraně údolí.
	var lim := track.half_width + track.runoff_width + 60.0
	for q: Vector3 in _scatter(rng, 340, lim, 2200.0):
		var q2 := Vector2(q.x, q.z)
		var rd := valley.road_dist(q2)
		if absf(rd - JungleValley.RIVER_LAT) < 9.0 or _near_fall(q, 16.0):
			continue
		q.y = maxf(valley.height_at(q2) - 0.8, 0.0)
		# Na strmé stěně jen nízké stromky.
		var tall := rng.randf_range(10.0, 18.0) if q.y > 2.0 else rng.randf_range(18.0, 34.0)
		_jungle_tree(trees, q, rng, tall)
	_commit_toon(trees)
	_commit_toon(rocks)
	_commit_toon(falls)


## True, když bod leží u proudu vodopádu.
func _near_fall(q: Vector3, r: float) -> bool:
	for w: Array in waterfall_spots:
		var foot: Vector3 = w[0]
		var dir: Vector3 = w[1]
		var rel := Vector3(q.x - foot.x, 0.0, q.z - foot.z)
		var along := rel.dot(-dir)  # od paty nahoru po stěně
		if along > -20.0 and along < 70.0 and (rel + dir * along).length() < r:
			return true
	return false


## Orbital Loop: hvězdy, Země na obzoru, stanice a prstence u trati.
func _build_space() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5050
	var stars := _new_st()
	for i in 320:
		var d := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.02, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		var p := _center + d * 3000.0
		var sz := rng.randf_range(3.0, 9.0)
		var c := Color(0.8, 0.9, 1.0) if i % 3 else Color(1.0, 0.9, 0.7)
		Scenery3D.obox(stars, p, Vector3.RIGHT, Vector3.BACK, sz, sz, sz, 1.0, c, c)
	_commit_toon(stars, true)
	var earth := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1200.0
	sm.height = 2400.0
	sm.radial_segments = 32
	sm.rings = 16
	var em := StandardMaterial3D.new()
	em.albedo_color = Color(0.1, 0.3, 0.65)
	em.emission_enabled = true
	em.emission = Color(0.05, 0.18, 0.45)
	em.disable_fog = true
	earth.mesh = sm
	earth.material_override = em
	var fwd := Vector3(_tan[0].x, 0.0, _tan[0].y)
	# Země musí ležet celá mimo oblast trati (dřív stála 2300 m před startem a trať jí na konci projížděla).
	var side := Vector3(fwd.z, 0.0, -fwd.x)
	earth.position = _center + side * (_radius * 1.45 + 1200.0 + 250.0) + Vector3.UP * 250.0
	add_child(earth)
	var hull := _new_st()
	var glow := _new_st()
	for i in 14:
		var ang := TAU * i / 14.0 + rng.randf_range(-0.2, 0.2)
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * (_radius + 350.0 + rng.randf_range(0.0, 700.0))
		var t := Vector3(cos(ang + 1.0), 0.0, sin(ang + 1.0))
		var n := Vector3(-sin(ang + 1.0), 0.0, cos(ang + 1.0))
		var h := rng.randf_range(40.0, 120.0)
		_add_model(hull, "station", Transform3D(Basis(t, Vector3.UP, n) * Basis.from_scale(Vector3.ONE * (h + 40.0)), pos), {
			"metal_light": Color(0.55, 0.58, 0.66), "snow": Color(0.82, 0.84, 0.9), "panel": Color(0.12, 0.25, 0.62),
			"glow_a": Color(0.6, 0.9, 1.0),
		}, glow)
	_commit_toon(hull)
	_commit_toon(glow, true)
	_build_rings(200.0, true)


## Grid Tunnel: neonové prstence nad tratí, střídavě modré a oranžové po sektorech.
func _build_grid() -> void:
	_build_rings(120.0, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2002
	var pylons := _new_st()
	for q: Vector3 in _scatter(rng, 70, track.half_width + track.runoff_width + 120.0, 2500.0):
		var c := Color(0.04, 0.5, 1.0) if rng.randf() < 0.5 else Color(1.0, 0.22, 0.02)
		var ph := rng.randf_range(30.0, 150.0)
		_prop(pylons, "pylon", q, rng, Vector3(60.0, ph, 60.0), {"glow_a": c, "glow_tip": Color(1.0, 0.9, 0.8)})
	_commit_toon(pylons, true)


## Volcano: sopky s žhavými krátery na obzoru, lávová jezírka, zuhelnatělé stromy a černé skály.
func _build_volcano() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8808
	var cones := _new_st()
	var glow := _new_st()
	var rocks := _new_st()
	var trees := _new_st()
	var r0 := _radius + 300.0
	for i in 12:
		var ang := TAU * i / 12.0 + rng.randf_range(-0.1, 0.1)
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * (r0 + rng.randf_range(0.0, 800.0))
		var vw := rng.randf_range(260.0, 520.0)
		var vh := rng.randf_range(200.0, 460.0)
		var shade := rng.randf_range(0.85, 1.1)
		_prop(cones, "volcano", pos, rng, Vector3(vw * 0.9, vh, vw * 0.9), {
			"rock_dark": Color(0.13, 0.09, 0.09) * shade, "rock_mid": Color(0.2, 0.14, 0.13) * shade,
			"rock_light": Color(0.3, 0.2, 0.17) * shade, "glow_a": Color(1.0, 0.45, 0.1),
		}, glow)
	var lim := track.half_width + track.runoff_width + 60.0
	for q: Vector3 in _scatter(rng, 90, lim, 2400.0):
		_boulder_col(rocks, q, rng, rng.randf_range(4.0, 14.0), rng.randf_range(3.0, 10.0),
			Color(0.07, 0.05, 0.05), Color(0.17, 0.11, 0.1), Color(0.3, 0.18, 0.14))
	for q: Vector3 in _scatter(rng, 120, lim, 2200.0):
		_charred(trees, q, rng, rng.randf_range(8.0, 20.0))
	# Lávová jezírka: ploché svítící plochy dál od trati.
	var lava := Color(1.0, 0.4, 0.08)
	for q: Vector3 in _scatter(rng, 36, lim + 1200.0, 2400.0):
		var yaw := rng.randf() * TAU
		var t := Vector3(cos(yaw), 0.0, sin(yaw))
		Scenery3D.obox(glow, q + Vector3.UP * -0.05, t, Vector3(-t.z, 0.0, t.x), rng.randf_range(30.0, 110.0), 0.2,
			rng.randf_range(20.0, 70.0), 1.0, lava, lava * 1.15)
	_commit_toon(cones)
	_commit_toon(rocks)
	_commit_toon(trees)
	_commit_toon(glow, true)


## Sakura: růžové koruny podél trati, brány torii nad ní (stojí za zdí) a zasněžené hory na obzoru.
func _build_sakura() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3535
	var peaks := _new_st()
	var trees := _new_st()
	var gates := _new_st()
	var r0 := _radius + 260.0
	for i in 18:
		var ang := TAU * i / 18.0 + rng.randf_range(-0.08, 0.08)
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * (r0 + rng.randf_range(0.0, 700.0))
		_peak(peaks, pos, rng, rng.randf_range(180.0, 380.0), rng.randf_range(160.0, 380.0),
			Color(0.3, 0.33, 0.55), Color(0.5, 0.52, 0.75), Color(0.98, 0.95, 1.0), 0.5)
	var lim := track.half_width + track.runoff_width + 50.0
	for q: Vector3 in _scatter(rng, 240, lim, 2500.0):
		_sakura(trees, q, rng, rng.randf_range(10.0, 24.0))
	# Torii přes trať přibližně každých 600 m (pilíře za zdí a runoffem, trať je pod trámem volná).
	var seg_px := maxf(_off[1] - _off[0], 1.0)
	var step := maxi(int(600.0 * 10.0 / seg_px), 1)
	var half_px := track.half_width + track.runoff_width + 22.0
	for i in range(step, _pts.size() - 1, step):
		var l := _p(i, -half_px, 0.0)
		var r := _p(i, half_px, 0.0)
		var across := r - l
		across.y = 0.0
		var wdt := across.length()
		if wdt < 1.0:
			continue
		across /= wdt
		# Ne na mostě ani tam, kde by brána prošla jiným úsekem (nadjezd, podjezd).
		if (l.y + r.y) * 0.5 > 1.5 or _near_other_road((l + r) * 0.5, _off[i], wdt * 0.5 + 6.0):
			continue
		var torii_xf := Basis(across, Vector3.UP, Vector3(-across.z, 0.0, across.x)) * Basis.from_scale(Vector3(wdt / 20.0, 1.0, 1.0))
		_add_model(gates, "torii", Transform3D(torii_xf, (l + r) * 0.5), {
			"red": Color(0.85, 0.12, 0.1), "dark": Color(0.14, 0.09, 0.09),
		})
	_commit_toon(peaks)
	_commit_toon(trees)
	_commit_toon(gates)


## Aurora: hvězdy, tři záclony polární záře (průhledné svítící pásy), tmavé jehličnany a ledové skály.
func _build_aurora() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6161
	var stars := _new_st()
	for i in 260:
		var d := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.05, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		var sz := rng.randf_range(3.0, 8.0)
		var c := Color(0.85, 0.92, 1.0) if i % 4 else Color(1.0, 0.95, 0.8)
		Scenery3D.obox(stars, _center + d * 3000.0, Vector3.RIGHT, Vector3.BACK, sz, sz, sz, 1.0, c, c)
	_commit_toon(stars, true)
	# Záclony polární záře: kruhový pás okolo scény, výška i jas se vlní.
	var curtains := _new_st()
	var segs := 72
	for b in 4:
		var rad := _radius + 450.0 + b * 260.0
		var ph := rng.randf() * TAU
		var low := 60.0 + b * 35.0
		for s in segs:
			var a0 := TAU * s / segs
			var a1 := TAU * (s + 1) / segs
			var p0 := _center + Vector3(cos(a0), 0.0, sin(a0)) * rad
			var p1 := _center + Vector3(cos(a1), 0.0, sin(a1)) * rad
			var h0 := 330.0 + 150.0 * sin(a0 * 3.0 + ph) + 50.0 * sin(a0 * 11.0 + b)
			var h1 := 330.0 + 150.0 * sin(a1 * 3.0 + ph) + 50.0 * sin(a1 * 11.0 + b)
			var al0 := clampf(1.1 * (0.6 + 0.4 * sin(a0 * 5.0 + ph * 1.7)), 0.0, 1.0)
			var al1 := clampf(1.1 * (0.6 + 0.4 * sin(a1 * 5.0 + ph * 1.7)), 0.0, 1.0)
			var g0 := Color(0.2, 1.0, 0.55, al0)
			var g1 := Color(0.2, 1.0, 0.55, al1)
			var t0 := Color(0.6, 0.3, 1.0, 0.25)
			var a := p0 + Vector3.UP * low
			var bb := p1 + Vector3.UP * low
			var c := p0 + Vector3.UP * (low + h0)
			var d := p1 + Vector3.UP * (low + h1)
			var nrm := -Vector3(cos(a0), 0.0, sin(a0))
			Scenery3D.tri(curtains, a, bb, c, nrm, g0, g1, t0)
			Scenery3D.tri(curtains, bb, d, c, nrm, g1, t0, t0)
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cm.vertex_color_use_as_albedo = true
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.disable_fog = true
	var cmi := MeshInstance3D.new()
	cmi.mesh = curtains.commit()
	cmi.material_override = cm
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cmi)
	# Hory, jehličnany a ledové balvany.
	var peaks := _new_st()
	var trees := _new_st()
	var r0 := _radius + 240.0
	for i in 30:
		var ang := TAU * i / 30.0 + rng.randf_range(-0.07, 0.07)
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * (r0 + rng.randf_range(0.0, 600.0))
		_peak(peaks, pos, rng, rng.randf_range(120.0, 300.0), rng.randf_range(90.0, 300.0),
			Color(0.1, 0.18, 0.3), Color(0.3, 0.45, 0.62), Color(0.85, 0.95, 1.0), 0.4)
	var lim := track.half_width + track.runoff_width + 70.0
	var n := 0
	for q: Vector3 in _scatter(rng, 200, lim, 2800.0):
		if n % 7 == 6:
			_boulder_col(peaks, q, rng, rng.randf_range(3.0, 9.0), rng.randf_range(2.0, 6.0),
				Color(0.2, 0.3, 0.45), Color(0.5, 0.7, 0.85), Color(0.9, 0.98, 1.0))
		else:
			_pine(trees, q, rng, rng.randf_range(7.0, 16.0))
		n += 1
	_commit_toon(peaks)
	_commit_toon(trees)


## Svítící oblouky přes trať každých `step_m` m (stojky stojí za zdí, nejsou překážka).
func _build_rings(step_m: float, blue_only: bool) -> void:
	var glow := _new_st()
	var seg_px := maxf(_off[1] - _off[0], 1.0)
	var step := maxi(int(step_m * 10.0 / seg_px), 1)
	var half_px := track.half_width + track.runoff_width + 22.0
	var sector := maxf(_total / 3.0, 1.0)
	for i in range(step, _pts.size() - 1, step):
		var warm := (not blue_only) and int(_off[i] / sector) % 2 == 1
		var c := Color(1.0, 0.22, 0.02) if warm else Color(0.04, 0.5, 1.0)
		var t3 := Vector3(_tan[i].x, 0.0, _tan[i].y)
		var n3 := Vector3(_nrm[i].x, 0.0, _nrm[i].y)
		# Oblouk nesmí zasahovat do jiného úseku téže trati (rovnoběžné/blízké části, křížení).
		var lp := _pts[i] - _nrm[i] * half_px
		var rp := _pts[i] + _nrm[i] * half_px
		var clear_d := track.half_width + track.runoff_width + 40.0
		var blocked := false
		for j in _pts.size():
			if absf(_off[j] - _off[i]) < 800.0:
				continue
			for k in 7:
				if _pts[j].distance_squared_to(lp.lerp(rp, k / 6.0)) < clear_d * clear_d:
					blocked = true
					break
			if blocked:
				break
		if blocked:
			continue
		var l := _p(i, -half_px, 0.0)
		var r := _p(i, half_px, 0.0)
		var top := 15.0
		for pt: Vector3 in [l, r]:
			Scenery3D.obox(glow, pt, t3, n3, 1.2, top, 1.2, 1.0, c, c)
		var mid := (l + r) * 0.5 + Vector3.UP * top
		Scenery3D.obox(glow, mid, t3, n3, 1.2, 1.2, l.distance_to(r), 1.0, c, c)
	_commit_toon(glow, true)


# --- Podmoří (trať Undersea) -------------------------------------------------

const CORAL_COLORS := [
	Color(1.0, 0.35, 0.5), Color(1.0, 0.55, 0.2), Color(0.75, 0.35, 0.95),
	Color(0.75, 0.95, 0.3), Color(0.3, 0.85, 0.95), Color(1.0, 0.8, 0.3),
]
const SEA_ROCK_DARK := Color(0.08, 0.16, 0.26)
const SEA_ROCK_MID := Color(0.2, 0.38, 0.48)
const SEA_ROCK_LIGHT := Color(0.45, 0.7, 0.72)


func _is_sea() -> bool:
	return TrackLayouts.info(track.track_id).get("theme", "") == "sea"


func _build_sea() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711
	var reef := SurfaceTool.new()
	reef.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Vzdálené skalní věže a útesy dokola, na patě porostlé obřími korály.
	var r0 := _radius + 160.0
	for i in 48:
		var ang := TAU * i / 48.0 + rng.randf_range(-0.04, 0.04)
		var dist := r0 + rng.randf_range(0.0, 900.0)
		var pos := _center + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var w := rng.randf_range(50.0, 170.0)
		var hgt := rng.randf_range(40.0, 170.0)
		_boulder_col(reef, pos, rng, w, hgt * 0.8, SEA_ROCK_DARK, SEA_ROCK_MID, SEA_ROCK_LIGHT)
		for k in rng.randi_range(2, 5):
			var q := pos + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * w * 0.7
			_coral(reef, "coral_%d" % rng.randi_range(0, 1), q, rng, CORAL_COLORS[rng.randi() % CORAL_COLORS.size()],
				rng.randf_range(10.0, 26.0), glow)
	# Lesy řas v dálce.
	for i in 50:
		var ang2 := rng.randf() * TAU
		var dist2 := r0 + rng.randf_range(100.0, 1100.0)
		_kelp(reef, _center + Vector3(cos(ang2), 0.0, sin(ang2)) * dist2, rng, rng.randf_range(20.0, 45.0))

	# Útes u trati (nikdy na ní: hlídá se vzdálenost od středové čáry).
	var lo3 := _center - Vector3(_radius * 1.3, 0.0, _radius * 1.3)
	var span := _radius * 2.6
	var placed := 0
	var tries := 0
	var vents: Array = []
	while placed < 380 and tries < 9000:
		tries += 1
		var q2 := Vector3(lo3.x + rng.randf() * span, 0.0, lo3.z + rng.randf() * span)
		var p2 := Vector2(q2.x, q2.z) / PX_TO_M - _origin
		var best := INF
		for k in range(0, _pts.size(), 3):
			best = minf(best, _pts[k].distance_squared_to(p2))
		var lim := track.half_width + track.runoff_width + 120.0  # mimo skleněný tubus
		if best < lim * lim or best > 1500.0 * 1500.0:
			continue
		var col: Color = CORAL_COLORS[rng.randi() % CORAL_COLORS.size()]
		var kind := rng.randf()
		if kind < 0.36:
			for j in rng.randi_range(2, 5):
				_coral(reef, "coral_%d" % rng.randi_range(0, 1), q2 + Vector3(rng.randf_range(-1.8, 1.8), 0.0, rng.randf_range(-1.8, 1.8)),
					rng, col.lerp(CORAL_COLORS[rng.randi() % CORAL_COLORS.size()], 0.3), rng.randf_range(2.5, 7.0), glow)
		elif kind < 0.52:
			_coral(reef, "coral_table", q2, rng, col, rng.randf_range(4.0, 11.0))
		elif kind < 0.66:
			_coral(reef, "coral_fan", q2, rng, col, rng.randf_range(3.0, 7.0))
		elif kind < 0.86:
			for j in rng.randi_range(2, 4):
				_kelp(reef, q2 + Vector3(rng.randf_range(-1.5, 1.5), 0.0, rng.randf_range(-1.5, 1.5)),
					rng, rng.randf_range(6.0, 15.0))
		else:
			_boulder_col(reef, q2, rng, rng.randf_range(3.0, 11.0), rng.randf_range(2.0, 8.0),
				SEA_ROCK_DARK, SEA_ROCK_MID, SEA_ROCK_LIGHT)
		if placed % 24 == 0:
			vents.append(q2)
		placed += 1

	_build_sea_tube(reef, glow)

	var reef_mat := StandardMaterial3D.new()
	reef_mat.vertex_color_use_as_albedo = true
	reef_mat.roughness = 1.0
	Comic3D.toon(reef_mat, false)
	var ri := MeshInstance3D.new()
	ri.mesh = reef.commit()
	ri.material_override = reef_mat
	add_child(ri)

	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.vertex_color_use_as_albedo = true
	var gi := MeshInstance3D.new()
	gi.mesh = glow.commit()
	gi.material_override = glow_mat
	add_child(gi)

	_build_light_shafts(rng)

	# Hejna rybek podél trati (střídavě po obou stranách) a bubliny z trhlin ve dně.
	var schools: Array = []
	var centerline := PackedVector2Array()
	var co := 0.0
	while co <= _total:
		var cp := _at(co, 0.0, 0.0)
		centerline.append(Vector2(cp.x, cp.z))
		co += 100.0
	for k in 16:
		var o := _total * (k + rng.randf_range(0.1, 0.9)) / 16.0
		var side := 1.0 if k % 2 == 0 else -1.0
		# Hejno smí plavat jen VENKU: celá jeho oběžná dráha musí být za tubusem
		# (i u jiných částí trati, kam se kroutí). Když se nevejde, hledá se dál od trati.
		var base_lat := track.half_width + track.runoff_width + rng.randf_range(120.0, 320.0)
		for attempt in 6:
			var cand := _at(o, side * (base_lat + attempt * 150.0), 0.0)
			if _orbit_clear(cand, centerline, 40.0):
				schools.append(cand)
				break
	var life := SeaLife3D.new()
	add_child(life)
	life.setup(schools, vents, _center, _radius, 4242, _tube_centers(), TUBE_R)


## Středy tubusu podél trati (každých ~8 m) – dráhy rybek u skla.
func _tube_centers() -> PackedVector3Array:
	var out := PackedVector3Array()
	var last := -1.0e9
	for i in _pts.size():
		if _off[i] - last >= TUBE_STEP:
			out.append(_p(i, 0.0, TUBE_CY))
			last = _off[i]
	return out


## Poškození tubusu při nárazu do zdi: prasklina ve skle na straně nárazu a bublinky
## prosakující ven. `world_pos` = poloha auta ve 3D. Jen na tratích s tubusem.
func tube_damage(world_pos: Vector3, impact: float) -> void:
	if not _is_sea() or _pts.size() < 3:
		return
	var best := 0
	var bd := INF
	var p2 := Vector2(world_pos.x, world_pos.z)
	for i in range(0, _pts.size(), 2):
		var q := _p(i, 0.0, 0.0)
		var d := Vector2(q.x, q.z).distance_squared_to(p2)
		if d < bd:
			bd = d
			best = i
	var nxt := mini(best + 1, _pts.size() - 1)
	var prv := maxi(best - 1, 0)
	var c := _p(best, 0.0, TUBE_CY)
	var lat := (p2 - Vector2(c.x, c.z)).dot(_nrm[best])
	var ang := 0.35 if lat >= 0.0 else PI - 0.35
	var at := _tube_pt(best, ang, TUBE_R - 0.1)
	var tg := (_p(nxt, 0.0, 0.0) - _p(prv, 0.0, 0.0)).normalized()
	var out := (at - c).normalized()
	var up := out.cross(tg).normalized()
	# Hvězdicovitá prasklina: paprsky s lomem, tenké dvojité proužky (z obou stran vidět).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var scale := clampf(impact / 400.0, 0.6, 1.4)
	var col := Color(0.85, 1.0, 1.0)
	for k in rng.randi_range(6, 9):
		var a := TAU * k / 7.0 + rng.randf_range(-0.3, 0.3)
		var dir := (tg * cos(a) + up * sin(a)).normalized()
		var perp := out.cross(dir).normalized()
		var pt := at
		var len_total := rng.randf_range(1.5, 4.5) * scale
		var segs := 3
		for sgi in segs:
			var nd := (dir + perp * rng.randf_range(-0.45, 0.45)).normalized()
			var nxt_pt := pt + nd * (len_total / segs)
			var w := 0.05 * (1.0 - float(sgi) / segs)
			Scenery3D.quad(st, pt + perp * w, pt - perp * w, nxt_pt + perp * w * 0.6, nxt_pt - perp * w * 0.6,
				out, col, col)
			pt = nxt_pt
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1, 1, 1, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.add_to_group("tube_crack")
	add_child(mi)
	# Nejvýš 12 prasklin najednou, nejstarší mizí.
	var cracks := get_tree().get_nodes_in_group("tube_crack")
	if cracks.size() > 12:
		cracks[0].queue_free()
	# Bublinky prosakující ven a stoupající vzhůru.
	var bub := CPUParticles3D.new()
	bub.position = at + out * 0.3
	bub.amount = 14
	bub.lifetime = 2.4
	bub.one_shot = true
	bub.explosiveness = 0.15
	bub.direction = Vector3.UP
	bub.spread = 35.0
	bub.initial_velocity_min = 1.0
	bub.initial_velocity_max = 3.0
	bub.gravity = Vector3(0, 2.5, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	sm.radial_segments = 6
	sm.rings = 3
	bub.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color = Color(0.75, 0.97, 1.0, 0.5)
	bub.material_override = bm
	add_child(bub)
	bub.emitting = true
	get_tree().create_timer(3.5).timeout.connect(bub.queue_free)


## Smaže praskliny (restart jízdy).
func clear_tube_damage() -> void:
	for n in get_tree().get_nodes_in_group("tube_crack"):
		n.queue_free()


## True, když oběžná dráha hejna kolem `c` (max. poloměr ~35 m) nikde nezasáhne
## do vzdálenosti `min_d` od osy trati (tubus má poloměr TUBE_R) .
func _orbit_clear(c: Vector3, centerline: PackedVector2Array, min_d: float) -> bool:
	var reach := 36.0
	var need := (min_d + reach) * (min_d + reach)
	var c2 := Vector2(c.x, c.z)
	for q in centerline:
		if q.distance_squared_to(c2) < need:
			# Blízko: ověř skutečné body dráhy.
			for s in 16:
				var a := TAU * s / 16.0
				for rr: float in [reach, 0.0]:
					var pt := c2 + Vector2(cos(a), sin(a)) * rr
					if pt.distance_squared_to(q) < min_d * min_d:
						return false
	return true


## Bod na obvodu tubusu: index bodu trati, úhel (0 = pravý bok, PI/2 = strop), poloměr (m).
func _tube_pt(i: int, ang: float, r: float) -> Vector3:
	return _p(i, cos(ang) * r / PX_TO_M, TUBE_CY + sin(ang) * r)


## Skleněný tubus kolem celé trati: průhledný plášť, ocelová žebra každých ~32 m
## a svítící pásy podél boků. Voda a útes jsou všude okolo; uvnitř je auto "na suchu".
## `solid` = osvětlená geometrie (žebra), `neon` = svítící (unshaded) pásy.
func _build_sea_tube(solid: SurfaceTool, neon: SurfaceTool) -> void:
	var idx: Array[int] = []
	var last := -1.0e9
	for i in _pts.size():
		if _off[i] - last >= TUBE_STEP:
			idx.append(i)
			last = _off[i]
	if idx.size() < 2:
		return
	if idx[idx.size() - 1] != _pts.size() - 1:
		idx.append(_pts.size() - 1)
	# Plášť začíná a končí v úrovni dna (kružnice protíná rovinu y = 0).
	var a_start := -asin(TUBE_CY / TUBE_R)
	var span := PI - 2.0 * a_start
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gcol := Color(0.45, 0.95, 1.0, 0.1)
	var steel := Color(0.1, 0.2, 0.28)
	var steel_lit := Color(0.22, 0.4, 0.5)
	var cyan := Color(0.3, 1.6, 1.5)
	var ice := Color(0.7, 1.4, 1.8)
	for k in idx.size() - 1:
		var i: int = idx[k]
		var j: int = idx[k + 1]
		for s in TUBE_SEG:
			var a0 := a_start + span * s / TUBE_SEG
			var a1 := a_start + span * (s + 1) / TUBE_SEG
			Scenery3D.quad(glass, _tube_pt(i, a0, TUBE_R), _tube_pt(i, a1, TUBE_R),
				_tube_pt(j, a0, TUBE_R), _tube_pt(j, a1, TUBE_R), Vector3.UP, gcol, gcol)
		# Svítící pásy podél tubusu (úhly 36°, 144° a strop).
		for pair: Array in [[PI * 0.2, cyan], [PI * 0.8, cyan], [PI * 0.5, ice]]:
			var am: float = pair[0]
			var c: Color = pair[1]
			var w := 0.025 if am == PI * 0.5 else 0.035
			Scenery3D.quad(neon, _tube_pt(i, am - w, TUBE_R - 0.15), _tube_pt(i, am + w, TUBE_R - 0.15),
				_tube_pt(j, am - w, TUBE_R - 0.15), _tube_pt(j, am + w, TUBE_R - 0.15), Vector3.UP, c, c)
		# Žebro (oblouk) každé 4. okénko.
		if k % 4 != 0:
			continue
		var f := Vector3(_tan[i].x, 0.0, _tan[i].y) * 0.6
		for s in TUBE_SEG:
			var a0 := a_start + span * s / TUBE_SEG
			var a1 := a_start + span * (s + 1) / TUBE_SEG
			var am := (a0 + a1) * 0.5
			var out := Vector3(_nrm[i].x * cos(am), sin(am), _nrm[i].y * cos(am)).normalized()
			var ro := TUBE_R + 0.6
			Scenery3D.quad(solid, _tube_pt(i, a0, ro) + f, _tube_pt(i, a1, ro) + f,
				_tube_pt(i, a0, ro) - f, _tube_pt(i, a1, ro) - f, out, steel, steel)
			Scenery3D.quad(solid, _tube_pt(i, a0, TUBE_R) + f, _tube_pt(i, a1, TUBE_R) + f,
				_tube_pt(i, a0, TUBE_R) - f, _tube_pt(i, a1, TUBE_R) - f, -out, steel_lit, steel_lit)
			for sg: float in [-1.0, 1.0]:
				Scenery3D.quad(solid, _tube_pt(i, a0, TUBE_R) + f * sg, _tube_pt(i, a1, TUBE_R) + f * sg,
					_tube_pt(i, a0, ro) + f * sg, _tube_pt(i, a1, ro) + f * sg,
					Vector3(_tan[i].x, 0.0, _tan[i].y) * sg, steel_lit, steel_lit)
			# Neonový proužek uprostřed vnitřní strany žebra.
			var g := f * 0.3
			Scenery3D.quad(neon, _tube_pt(i, a0, TUBE_R - 0.04) + g, _tube_pt(i, a1, TUBE_R - 0.04) + g,
				_tube_pt(i, a0, TUBE_R - 0.04) - g, _tube_pt(i, a1, TUBE_R - 0.04) - g, -out, cyan, cyan)
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.vertex_color_use_as_albedo = true
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gi := MeshInstance3D.new()
	gi.mesh = glass.commit()
	gi.material_override = gmat
	add_child(gi)


## Světelné paprsky shora (aditivní průhledné pruhy, dole slábnou).
func _build_light_shafts(rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var ang := rng.randf() * TAU
		var dist := rng.randf() * (_radius + 300.0)
		var base := _center + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var lean := Vector3(28.0, 0.0, 12.0)
		var w := rng.randf_range(8.0, 22.0)
		for yaw in [0.0, PI * 0.5]:
			var d := Vector3(cos(yaw), 0.0, sin(yaw)) * w
			var top := base + Vector3.UP * 110.0 + lean
			Scenery3D.quad(st, base - d, base + d, top - d * 1.8, top + d * 1.8, Vector3.UP,
				Color(0.5, 0.95, 1.0, 0.0), Color(0.5, 0.95, 1.0, 0.07))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)


# --- Detaily trati ----------------------------------------------------------

## Bod trati: offset po trati (px), boční odsun (px), podélný posun (px), výška (m).
## Zaregistruje kruhovou překážku (sloup) u ujeté vzdálenosti `o` a příčné polohy `lat` (px).
func _add_obstacle(o: float, lat: float, radius_px: float) -> void:
	if car == null:
		return
	var xf := track.curve.sample_baked_with_rotation(fposmod(o, _total))
	car.obstacle_pos.append(xf.origin + xf.y.normalized() * lat + track.global_position)
	car.obstacle_radius.append(radius_px)


func _at(offset: float, lat: float, y: float) -> Vector3:
	var o := clampf(offset, 0.0, _total) if track.open_track else fposmod(offset, _total)
	var xf := track.curve.sample_baked_with_rotation(o)
	var q := xf.origin + xf.y.normalized() * lat + _origin
	var sb := sin(track.get_bank(o))
	var by := (track.half_width * absf(sb) - clampf(lat, -track.half_width, track.half_width) * sb) * PX_TO_M
	return Vector3(q.x * PX_TO_M, track.get_height(o) + y + by, q.y * PX_TO_M)


## Zrychlovače: texturovaný pás přes celou šířku asfaltu (délka 2 × SplineTrack.BOOST_HALF_PX) a po
## stranách nízké sloupky se svítícím pruhem. Textura i barvy jsou v `THEMES[..]["boost"]` (jeden vzor).
func _build_boost_pads(road: SurfaceTool, neon: SurfaceTool) -> void:
	if track.boost_offsets.is_empty():
		return
	var th: Dictionary = _theme()["boost"]
	var a := track.half_width - track.curb_width
	var half := SplineTrack.BOOST_HALF_PX
	var pad := SurfaceTool.new()
	pad.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 6
	var white := Color(1, 1, 1)
	var post_col: Color = th["post"]
	for pi in track.boost_offsets.size():
		var o: float = track.boost_offsets[pi]
		var plat: float = track.boost_lat[pi]
		var phw: float = track.boost_half_w[pi]
		for k in SEGS:
			var o0 := o + half - 2.0 * half * k / SEGS  # vpředu v = 0
			var o1 := o + half - 2.0 * half * (k + 1) / SEGS
			var v0 := float(k) / SEGS
			var v1 := float(k + 1) / SEGS
			var a0 := _at(o0, plat - phw, 0.075)
			var b0 := _at(o0, plat + phw, 0.075)
			var a1 := _at(o1, plat - phw, 0.075)
			var b1 := _at(o1, plat + phw, 0.075)
			Scenery3D.tri(pad, a0, b0, a1, Vector3.UP, white, white, white, Vector2(0, v0), Vector2(1, v0), Vector2(0, v1))
			Scenery3D.tri(pad, b0, b1, a1, Vector3.UP, white, white, white, Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
		var f := _frame_at(o)
		var t: Vector3 = f[1]
		var n: Vector3 = f[2]
		for sd: float in [-1.0, 1.0]:
			if phw < a * 0.99:
				continue  # úzký pás: bez sloupků u krajnice
			var pb := _at(o, sd * (track.half_width + 2.0), 0.0)
			Scenery3D.obox(road, pb, t, n, half * 0.2, 1.1, 0.9, 0.85,
				Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE_DARK)
			Scenery3D.obox(neon, pb + Vector3.UP * 1.12, t, n, half * 0.18, 0.08, 0.5, 1.0, post_col, post_col)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = Scenery3D.make_boost_texture(th)
	mat.albedo_color = Color(1.25, 1.25, 1.25)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = pad.commit()
	mi.material_override = mat
	add_child(mi)


## Startovní/cílová brána v ujeté vzdálenosti `o` (px): bílý pruh na trati + brána s šachovnicí.
func _start_line(st: SurfaceTool, o: float, is_start: bool) -> void:
	var a := track.half_width - track.curb_width
	var f := _frame_at(o)
	var t0: Vector3 = f[1]
	var n0: Vector3 = f[2]
	var sgn := 1.0 if is_start else -1.0  # start: pruh dopředu; cíl: pruh dozadu (před cílem)
	# Šachovnice napříč vozovkou (2 řady) + bílé pruhy před ní.
	var flat := SurfaceTool.new()
	flat.begin(Mesh.PRIMITIVE_TRIANGLES)
	Scenery3D.quad(flat, _at(o, -a, 0.09), _at(o, a, 0.09), _at(o + 36.0 * sgn, -a, 0.09),
		_at(o + 36.0 * sgn, a, 0.09), Vector3.UP, WHITE, WHITE, Vector2(2.0 * a / 18.0, 2.0))
	var fmi := MeshInstance3D.new()
	fmi.mesh = flat.commit()
	fmi.material_override = _checker_material()
	add_child(fmi)
	Scenery3D.quad(st, _at(o - 30.0 * sgn, -a, 0.07), _at(o - 30.0 * sgn, a, 0.07), _at(o - 38.0 * sgn, -a, 0.07),
		_at(o - 38.0 * sgn, a, 0.07), Vector3.UP, WHITE, WHITE)
	# Brána: dva sloupy a nad nimi pruh s šachovnicí (samostatný mesh).
	var post_lat := track.half_width + track.runoff_width * 0.6
	var h := 7.0
	var neon_gate := _new_st()
	# Osy modelu: X napříč tratí, +Z proti směru jízdy (čelo brány).
	var across := Basis(n0, Vector3.UP, -t0)
	var paint := {
		"steel": Color(0.34, 0.36, 0.42), "steel_dark": Color(0.05, 0.05, 0.08),
		"concrete": Scenery3D.CONCRETE, "concrete_dark": Scenery3D.CONCRETE_DARK,
		"trim": RED, "lamp": _theme()["lamp"],
	}
	for s: float in [-1.0, 1.0]:
		_add_obstacle(o, s * post_lat, 9.0)
		_add_model(st, "gate_pillar", Transform3D(across, _at(o, s * post_lat, 0.0)), paint, neon_gate)
	# Příčné ocelové vzpěry mezi sloupy a trámem + svítící lišta (barva podle startu/cíle).
	var gate_col := Color(1.0, 0.5, 0.1) if is_start else Color(0.3, 1.0, 0.6)
	for s: float in [-1.0, 1.0]:
		var p := _at(o, s * post_lat, 0.0)
		Scenery3D.obox(neon_gate, p - t0 * 0.85, t0, n0, 0.12, h, 0.5, 1.0, gate_col, gate_col)
	var left := _at(o, -post_lat, h)
	var right := _at(o, post_lat, h)
	# Trám: příhradové segmenty po ~2 m roztažené přesně mezi sloupy.
	var span := left.distance_to(right)
	var beam_x := (right - left) / span
	var beam_z := beam_x.cross(Vector3.UP).normalized()
	if beam_z.dot(t0) > 0.0:
		beam_z = -beam_z
	var count := maxi(1, roundi(span / 2.0))
	var stretch := Basis(beam_x * (span / count / 2.0), Vector3.UP, beam_z)
	for i in count:
		_add_model(st, "gate_beam", Transform3D(stretch, left.lerp(right, (i + 0.5) / count)), paint)
	# Startovní semafor: tmavé pouzdro na přední straně trámu a čtyři lampy (viz start_lights).
	if is_start:
		var ctr := _at(o, 0.0, h)
		_add_model(st, "gate_lights", Transform3D(across, ctr), paint)
		_start_lamps.clear()
		for k in 4:
			var lamp := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.72
			sm.height = 1.44
			sm.radial_segments = 8
			sm.rings = 4
			lamp.mesh = sm
			lamp.position = ctr + Vector3.UP * -0.3 - t0 * 1.15 + n0 * (float(k) - 1.5) * 2.0
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var lm := StandardMaterial3D.new()
			lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lm.disable_fog = true
			lamp.material_override = lm
			add_child(lamp)
			_start_lamps.append(lm)
		start_lights(0)
	# Cílová šachovnice jako samostatný trojúhelníkový pár s UV.
	var chk := SurfaceTool.new()
	chk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bl := left - Vector3.UP * 3.0 - t0 * 0.9
	var br := right - Vector3.UP * 3.0 - t0 * 0.9
	var tl := left - Vector3.UP * 1.2 - t0 * 0.9
	var tr := right - Vector3.UP * 1.2 - t0 * 0.9
	Scenery3D.quad(chk, bl, br, tl, tr, -t0, WHITE, WHITE, Vector2(8.0, 1.0))
	var cmi := MeshInstance3D.new()
	cmi.mesh = chk.commit()
	cmi.material_override = _checker_material()
	add_child(cmi)
	_commit_toon(neon_gate, true)
	# Nápis nad bránou (čte se při příjezdu, tedy čelem proti směru jízdy).
	var sign_ctr := _at(o, 0.0, h + 2.6)
	_add_model(st, "gate_sign", Transform3D(across, sign_ctr), paint)
	var lb := Label3D.new()
	lb.text = "START" if is_start else "CÍL"
	lb.font = UiKit.number_font()
	lb.font_size = 160
	lb.pixel_size = 0.016
	lb.outline_size = 14
	lb.modulate = gate_col
	lb.outline_modulate = Color(0.05, 0.03, 0.02)
	lb.shaded = false
	lb.double_sided = false
	lb.position = sign_ctr - t0 * 0.3
	lb.basis = Basis.looking_at(t0, Vector3.UP)
	add_child(lb)
	# Vlajky na tyčích u brány.
	for s: float in [-1.0, 1.0]:
		var fp := _at(o, s * (post_lat + 30.0), 0.0)
		Scenery3D.obox(st, fp, t0, n0, 0.2, 10.0, 0.2, 1.0, Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE_DARK)
		for k in 3:
			var fc := WHITE if k % 2 == 0 else RED
			Scenery3D.obox(st, fp + Vector3.UP * (8.2 - k * 1.2) + t0 * 0.15, t0, n0, 2.2, 1.0, 0.06, 1.0, fc, fc)


func _checker_material() -> StandardMaterial3D:
	var cm := StandardMaterial3D.new()
	cm.albedo_texture = Scenery3D.make_checker_texture()
	cm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	cm.vertex_color_use_as_albedo = true
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.texture_repeat = true
	return cm


## Rozestavení na startu: rošt (pole + střídavé řady), boxy garáží po straně rozjezdu a nízká zeď.
## Rozjezd je jen vizuální rovný úsek před offsetem 0 (indexy 0..RUNUP_STEPS-1).
func _build_start_grid(st: SurfaceTool) -> void:
	if not track.open_track or _pts_off.size() <= RUNUP_STEPS or _pts_off[0] >= 0.0:
		return
	var i0 := RUNUP_STEPS
	var base := _p(i0, 0.0, 0.0)
	var fwd := Vector3(_tan[i0].x, 0.0, _tan[i0].y)
	var nrm := Vector3(_nrm[i0].x, 0.0, _nrm[i0].y)
	var y := Vector3.UP * 0.075
	for r in 6:
		var lat := 0.0 if r == 0 else (3.0 if r % 2 == 1 else -3.0)
		var c := base + fwd * (-1.0 - 8.0 * r) + nrm * lat
		_slot_lines(st, c, fwd, nrm, 5.4, 2.7, 0.16, y)
		if r > 0:
			# Číslo pozice jako svítící tečky nelze, ale „T“ stopka před boxem zvýrazní řadu.
			Scenery3D.quad(st, c + fwd * 3.2 - nrm * 0.9 + y, c + fwd * 3.2 + nrm * 0.9 + y,
				c + fwd * 3.5 - nrm * 0.9 + y, c + fwd * 3.5 + nrm * 0.9 + y, Vector3.UP, WHITE, WHITE)
	# Garáže (jen vpravo od jízdy): řada boxů za zdí, tmavé vrata + barevný pruh na střeše.
	var side_lat := (track.half_width + track.runoff_width) + 100.0
	var hues := [Color(0.9, 0.25, 0.2), Color(0.2, 0.55, 0.95), Color(0.95, 0.75, 0.15), Color(0.3, 0.8, 0.4)]
	for k in 4:
		var gi := i0 - 3 * k - 2
		if gi < 1:
			break
		var gp := _p(gi, side_lat / 1.0, 0.0)
		var gt := Vector3(_tan[gi].x, 0.0, _tan[gi].y)
		var gn := Vector3(_nrm[gi].x, 0.0, _nrm[gi].y)
		# Model má vrata na -Z, tedy k trati.
		_add_model(st, "garage", Transform3D(Basis(Vector3.UP.cross(gn), Vector3.UP, gn), gp), {
			"stone_light": Scenery3D.CONCRETE, "stone": Scenery3D.CONCRETE_DARK, "dark": Color(0.06, 0.06, 0.09),
			"metal_light": Color(0.4, 0.43, 0.5), "screen": hues[k], "snow": Color(0.95, 0.95, 0.95),
			"lamp": Color(1.0, 0.85, 0.6),
		})


func _slot_lines(st: SurfaceTool, c: Vector3, f: Vector3, n: Vector3, len: float, wid: float, th: float, y: Vector3) -> void:
	var hl := len * 0.5
	var hw := wid * 0.5
	# Dvě příčné a dvě podélné bílé čáry (U-tvar: zadní strana otevřená).
	for e: Array in [[-hl, -hw, hl, -hw + th], [-hl, hw - th, hl, hw], [hl - th, -hw, hl, hw]]:
		Scenery3D.quad(st, c + f * e[0] + n * e[1] + y, c + f * e[0] + n * e[3] + y,
			c + f * e[2] + n * e[1] + y, c + f * e[2] + n * e[3] + y, Vector3.UP, WHITE, WHITE)


## Betonové pilíře pod zvýšenými úseky.
func _build_pillars(st: SurfaceTool) -> void:
	var n := _pts.size()
	# Spodní větev trati, která nadjezdem prochází – tam pilíře stavět nelze.
	var under := PackedVector2Array()
	if track.under_offset >= 0.0:
		var o := track.under_offset - 2000.0
		while o <= track.under_offset + 2000.0:
			under.append(track.curve.sample_baked(fposmod(o, _total)))
			o += 32.0
	var deck_half := track.half_width + track.runoff_width  # px, okraj mostovky
	var clear := deck_half + 60.0
	for i in range(0, n, 14):
		var h := _h[i]
		var sky := _theme_is("sky")
		if h < 2.5 and not sky:
			continue
		var blocked := false
		for u in under:
			if u.distance_to(_pts[i]) < clear + deck_half:
				blocked = true
				break
		if blocked:
			continue
		var t3 := Vector3(_tan[i].x, 0.0, _tan[i].y)
		var n3 := Vector3(_nrm[i].x, 0.0, _nrm[i].y)
		var base := _p(i, 0.0, 0.0)
		base.y = SKY_FLOOR if sky else -0.1
		var height := h - DECK_THICKNESS + 0.1 - (SKY_FLOOR if sky else 0.0)
		# Dvojice pilířů + příčník pod mostovkou. Pilíře stojí pod krajnicemi, ne uprostřed vozovky.
		var off := deck_half * PX_TO_M - 1.5
		for side: float in [-1.0, 1.0]:
			_add_pier(st, base + n3 * side * off, t3, height, not sky)
		var top := base + Vector3.UP * height
		_add_model(st, "pier_beam", Transform3D(Basis(t3, Vector3.UP, t3.cross(Vector3.UP)) *
			Basis.from_scale(Vector3(1.0, 1.0, off * 2.0)), top), _concrete_colors(Color.WHITE))


## Pilíř z modelů: patka, dřík roztažený na výšku a hlavice (ta se neroztahuje). `foot` = bod na zemi,
## `along` = směr mostovky.
func _add_pier(st: SurfaceTool, foot: Vector3, along: Vector3, height: float, footing := true,
		width := 1.0) -> void:
	var basis := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	var colors := _concrete_colors(Color.WHITE)
	_add_model(st, "pier_shaft", Transform3D(basis * Basis.from_scale(Vector3(width, height, width)), foot), colors)
	_add_model(st, "pier_cap", Transform3D(basis * Basis.from_scale(Vector3(width, 1.0, width)),
		foot + Vector3.UP * height), colors)
	if footing:
		_add_model(st, "pier_base", Transform3D(basis * Basis.from_scale(Vector3(width, 1.0, width)), foot), colors)


func _concrete_colors(lamp: Color) -> Dictionary:
	return {
		"concrete_light": Scenery3D.CONCRETE.lightened(0.25), "concrete": Scenery3D.CONCRETE,
		"concrete_dark": Scenery3D.CONCRETE_DARK, "trim": Color(0.75, 0.12, 0.1),
		"white": Color(0.85, 0.85, 0.85), "lamp": lamp,
	}


## Tribuny a barevné davy na vnější straně trati (jen u země).
const STAND_ROWS := 6
const STAND_DEPTH := 1.9
const STAND_RISE := 1.25
const STAND_W := 36.0


## Tribuny na vnější straně trati (jen u země): model z Blenderu, barvy sedaček a lemu se u každé liší.
func _build_stands(st: SurfaceTool, neon: SurfaceTool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var count := 14
	for k in count:
		var o := _total * (k + 0.3) / count
		if track.get_height(o) > 1.0 or track.get_height(o - 300.0) > 1.0 \
				or track.get_height(o + 300.0) > 1.0:
			continue
		var side := 1.0 if k % 2 == 0 else -1.0
		var lat := side * (track.half_width + track.runoff_width + 160.0)
		var base := _at(o, lat, 0.0)
		var tan3 := (_at(o + 10.0, lat, 0.0) - _at(o - 10.0, lat, 0.0))
		tan3.y = 0.0
		tan3 = tan3.normalized()
		var nrm3 := Vector3(-tan3.z, 0.0, tan3.x)
		# Trať s křížením: tribuna nesmí stát na jiném úseku téže tratě (most, podjezd).
		if _near_other_road(base + nrm3 * side * 8.0, o, 30.0):
			continue
		_stand_slots.append([base, tan3, nrm3, side])
		var hue := rng.randf()
		var col := Color.from_hsv(hue, 0.65, 0.85)
		var col2 := Color.from_hsv(fposmod(hue + 0.5, 1.0), 0.55, 0.9)
		# Osy modelu: -Z k trati; X otočené s ním, aby se model nezrcadlil.
		_add_model(st, "stand", Transform3D(Basis(tan3 * side, Vector3.UP, nrm3 * side), base), {
			"concrete": Scenery3D.CONCRETE, "concrete_dark": Scenery3D.CONCRETE_DARK,
			"steel": Color(0.4, 0.42, 0.48), "steel_dark": Color(0.07, 0.07, 0.1),
			"seat_a": col, "seat_b": col.lerp(col2, 0.55), "trim": col2, "lamp": _theme()["lamp"],
			"ad_a": Color.from_hsv(rng.randf(), 0.7, 0.9), "ad_b": Color.from_hsv(rng.randf(), 0.7, 0.9),
			"white": Color(0.92, 0.92, 0.92),
		}, neon)


## Balvan z Blenderu roztažený na šířku a výšku v metrech, náhodně natočený.
func _add_boulder(st: SurfaceTool, pos: Vector3, rng: RandomNumberGenerator, width: float, height: float) -> void:
	var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(width, height, width))
	var tone := rng.randf_range(0.88, 1.08)
	_add_model(st, "boulder_%d" % rng.randi_range(0, 2), Transform3D(basis, pos), {
		"rock_dark": Scenery3D.ROCK_DARK * tone, "rock_mid": Scenery3D.ROCK_MID * tone,
		"rock_light": Scenery3D.ROCK_LIGHT * tone,
	})


## Kaktus (model je vysoký 4 m); `k` = měřítko, 0 = náhodné menší.
func _add_cactus(st: SurfaceTool, pos: Vector3, rng: RandomNumberGenerator, k := 0.0) -> void:
	if k <= 0.0:
		k = rng.randf_range(0.6, 1.15)
	var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(k, k, k))
	var g := Color(0.16, 0.38, 0.17)
	_add_model(st, "cactus_%d" % rng.randi_range(0, 2), Transform3D(basis, pos), {
		"cactus": g * 0.75, "cactus_light": g * 1.15, "flower": Color(0.9, 0.25, 0.45),
	})


## Přidá díl z .glb do sdíleného meshe trati (žádné další draw cally). `colors` = barva
## podle jména materiálu; spodek dílu je o něco tmavší, aby plochy nesplývaly.
## `window_size` = rozměr textury oken v metrech pro plochy "wall".
## Svítící plochy ("lamp", "glow…", "screen…") jdou do `glow`, pokud je zadán.
func _add_model(st: SurfaceTool, part: String, xf: Transform3D, colors: Dictionary,
		glow: SurfaceTool = null, window_size := Vector2.ZERO) -> void:
	var normal_xf := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
	for surf: Array in _model_surfaces(part):
		var key: String = surf[0]
		var col: Color = colors.get(key, Color.MAGENTA)
		var lit := glow != null and (key == "lamp" or key.begins_with("glow") or key.begins_with("screen"))
		var out := glow if lit else st
		var verts: PackedVector3Array = xf * (surf[1] as PackedVector3Array)
		var norms: PackedVector3Array = normal_xf * (surf[2] as PackedVector3Array)
		for i in verts.size():
			var v := verts[i]
			var shade := 1.0 if lit else clampf(0.805 + (v.y - xf.origin.y) * 0.047, 0.72, 1.0)
			out.set_color(Color(col.r * shade, col.g * shade, col.b * shade))
			out.set_normal(norms[i].normalized())
			var uv := Vector2.ZERO
			var nr := norms[i].normalized()
			if key == "wall" and window_size != Vector2.ZERO and absf(nr.y) < 0.7:
				# Okna v metrech: u podél stěny, v po výšce.
				var side := Vector3(-nr.z, 0.0, nr.x).normalized()
				uv = Vector2(v.dot(side) / window_size.x, -v.y / window_size.y)
			out.set_uv(uv)
			out.add_vertex(v)


## Povrchy dílu [jméno materiálu, vrcholy, normály] už rozbalené podle indexů (cache).
func _model_surfaces(part: String) -> Array:
	if _model_cache.has(part):
		return _model_cache[part]
	for scene: PackedScene in [TRACK_MODELS, CANYON_MODELS, NATURE_MODELS]:
		var root := scene.instantiate()
		var node := root.find_child(part) as MeshInstance3D
		if node != null:
			var surfaces := []
			for i in node.mesh.get_surface_count():
				var arr := node.mesh.surface_get_arrays(i)
				var verts := PackedVector3Array()
				var norms := PackedVector3Array()
				for k: int in arr[Mesh.ARRAY_INDEX]:
					verts.append(arr[Mesh.ARRAY_VERTEX][k])
					norms.append(arr[Mesh.ARRAY_NORMAL][k])
				surfaces.append([node.mesh.surface_get_material(i).resource_name, verts, norms])
			_model_cache[part] = surfaces
		root.free()
		if _model_cache.has(part):
			return _model_cache[part]
	push_error("Chybí model: " + part)
	return []


## Model postavený na `pos` s náhodným natočením kolem svislé osy.
func _prop(st: SurfaceTool, part: String, pos: Vector3, rng: RandomNumberGenerator, size: Vector3,
		colors: Dictionary, glow: SurfaceTool = null) -> void:
	var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(size)
	_add_model(st, part, Transform3D(basis, pos), colors, glow)


## Balvan/závěj: model boulder_* s vlastní paletou.
func _boulder_col(st: SurfaceTool, pos: Vector3, rng: RandomNumberGenerator, width: float, height: float,
		dark: Color, mid: Color, light: Color) -> void:
	_prop(st, "boulder_%d" % rng.randi_range(0, 2), pos, rng, Vector3(width, height, width),
		{"rock_dark": dark, "rock_mid": mid, "rock_light": light})


func _mesa(st: SurfaceTool, pos: Vector3, rng: RandomNumberGenerator, width: float, height: float,
		dark: Color, mid: Color, light: Color) -> void:
	_prop(st, "mesa_%d" % rng.randi_range(0, 2), pos, rng, Vector3(width, height, width),
		{"rock_dark": dark, "rock_mid": mid, "rock_light": light})


## Horský štít z modelu peak_*: tmavá a střední skála, sníh od výšky podle `snow_line`.
func _peak(st: SurfaceTool, pos: Vector3, rng: RandomNumberGenerator, width: float, height: float,
		c_dark: Color, c_mid: Color, c_light: Color, snow_line := 0.5) -> void:
	_prop(st, "peak_%d" % rng.randi_range(0, 2), pos, rng, Vector3(width, minf(height, width * 0.85), width), {
		"rock_dark": c_dark, "rock_mid": c_mid, "snow_low": c_light if snow_line < 0.6 else c_mid, "snow": c_light,
	})


func _pine(st: SurfaceTool, pos: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var green := Color(0.07, 0.25, 0.17) * rng.randf_range(0.8, 1.25)
	_prop(st, "pine_%d" % rng.randi_range(0, 1), pos, rng, Vector3.ONE * height, {
		"trunk": Color(0.24, 0.15, 0.1), "leaf_dark": green, "snow": green.lerp(Color(0.93, 0.96, 1.0), 0.65),
	})


func _charred(st: SurfaceTool, pos: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	_prop(st, "charred_%d" % rng.randi_range(0, 1), pos, rng, Vector3.ONE * height, {"dark": Color(0.12, 0.09, 0.09)})


func _sakura(st: SurfaceTool, pos: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var pink := Color(1.0, 0.62, 0.76) * rng.randf_range(0.88, 1.08)
	_prop(st, "sakura_%d" % rng.randi_range(0, 1), pos, rng, Vector3.ONE * height, {
		"trunk": Color(0.25, 0.15, 0.13), "leaf": pink * 0.82, "leaf_light": pink.lerp(Color(1.0, 0.9, 0.94), 0.4),
	})


func _jungle_tree(st: SurfaceTool, pos: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var leaf := Color(0.1, 0.38, 0.14) * rng.randf_range(0.8, 1.3)
	_prop(st, "jungle_%d" % rng.randi_range(0, 1), pos, rng, Vector3.ONE * height, {
		"trunk": Color(0.28, 0.2, 0.12), "leaf_dark": leaf * 0.65, "leaf": leaf,
		"leaf_light": leaf.lerp(Color(0.5, 0.8, 0.3), 0.45),
	})


## Korál "coral_0/1", "coral_table", "coral_fan" nebo chaluha "kelp_0/1" v dané barvě.
func _coral(st: SurfaceTool, part: String, pos: Vector3, rng: RandomNumberGenerator, col: Color, size: float,
		glow: SurfaceTool = null) -> void:
	_prop(st, part, pos, rng, Vector3.ONE * size, {
		"leaf_dark": col * 0.55, "leaf": col * 0.85, "leaf_light": col, "glow_tip": col * 1.8,
	}, glow)


func _kelp(st: SurfaceTool, pos: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	var g := Color(0.1, 0.45, 0.22).lerp(Color(0.35, 0.65, 0.2), rng.randf())
	_coral(st, "kelp_%d" % rng.randi_range(0, 1), pos, rng, g, height)


## Díl z nature.glb jako samostatný uzel (pro pohyblivé objekty).
func _model_node(part: String, colors: Dictionary) -> MeshInstance3D:
	var st := _new_st()
	_add_model(st, part, Transform3D.IDENTITY, colors)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	Comic3D.toon(m, false)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Barvy strojů: trup, pruhy a okna.
func _craft_colors(body: Color, stripe: Color) -> Dictionary:
	return {
		"screen": body, "screen_mark": stripe, "dark": Color(0.1, 0.1, 0.13), "lamp": Color(1.0, 0.85, 0.5),
		"trim": Color(0.35, 0.65, 0.85), "snow": Color(0.93, 0.95, 0.98), "stone": Color(0.5, 0.52, 0.58),
	}


## Vzducholodě, vrtulníky, ponorka a větrníky podle tématu.
func _build_movers() -> void:
	var kinds: Array = {
		"sunset": ["blimp", "mill"], "night": ["blimp", "heli"], "snow": ["heli", "mill"],
		"sakura": ["blimp", "mill"], "volcano": ["heli"], "jungle": ["heli"], "aurora": ["blimp"],
		"sea": ["submarine"], "sky": ["blimp"],
	}.get(_theme_id(), [])
	if kinds.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var movers := Movers3D.new()
	add_child(movers)
	var paints := [Color(0.9, 0.25, 0.2), Color(0.2, 0.45, 0.85), Color(0.95, 0.75, 0.15)]
	for k: String in kinds:
		match k:
			"blimp", "heli":
				for i in 3:
					var c := _at(_total * (0.18 + 0.32 * i), 0.0, 0.0)
					var blimp := k == "blimp"
					c.y = rng.randf_range(48.0, 70.0) if blimp else rng.randf_range(32.0, 44.0)
					if _theme_is("jungle"):
						c.y += 50.0  # nad hranou údolí
					var cols := _craft_colors(paints[i], Color(0.95, 0.95, 0.95))
					var node := _model_node(k, cols)
					if not blimp:
						var rotor := _model_node("heli_rotor", cols)
						rotor.position = Vector3(0.0, 1.75, 0.0)
						node.add_child(rotor)
						movers.spin(rotor, Vector3.UP, 22.0)
					movers.orbit(node, c, rng.randf_range(60.0, 110.0), 6.0 if blimp else 16.0, rng.randf() * TAU)
			"submarine":
				var placed := 0
				for tries in 60:
					if placed >= 2:
						break
					var c := _center + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * _radius
					var r := rng.randf_range(50.0, 120.0)
					if not _ring_clear(c, r, 55.0):
						continue
					c.y = rng.randf_range(16.0, 30.0)
					movers.orbit(_model_node("submarine", _craft_colors(Color(0.95, 0.7, 0.1), Color(0.2, 0.22, 0.28))),
						c, r, 7.0, rng.randf() * TAU)
					placed += 1
			"mill":
				var cols := _craft_colors(Color.WHITE, Color.WHITE)
				for q: Vector3 in _scatter(rng, 8, track.half_width + track.runoff_width + 250.0, 900.0):
					var tower := _model_node("mill_tower", cols)
					var yaw := rng.randf() * TAU
					tower.position = q
					tower.rotation.y = yaw
					movers.add_child(tower)
					var blades := _model_node("mill_blades", cols)
					blades.position = Vector3(0.0, 24.0, 1.8)
					tower.add_child(blades)
					movers.spin(blades, Vector3.BACK, rng.randf_range(0.9, 1.5))


## Stupně vítězů s pohárem vedle cílové rovinky (za zdí a diváky).
func _build_finish_podium() -> void:
	if not track.open_track or _theme_is("sea", "space") or _theme_is("sky", "grid"):
		return
	var edge := track.half_width + track.runoff_width
	for back: float in [350.0, 600.0, 900.0]:
		for sd: float in [-1.0, 1.0]:
			var o := _total - back
			var pos := _at(o, sd * (edge + 150.0), 0.0)
			if pos.y > 1.0 or _near_stand(pos) or _near_other_road(pos, o, 10.0):
				continue
			var f := _frame_at(o)
			var across: Vector3 = (f[2] as Vector3) * sd  # od trati ven; čelo modelu (-Z) míří k trati
			var st := _new_st()
			_add_model(st, "podium", Transform3D(Basis(Vector3.UP.cross(across), Vector3.UP, across), pos), {
				"stone_light": Color(0.95, 0.76, 0.2), "stone": Color(0.7, 0.73, 0.8), "snow": Color(0.95, 0.95, 0.97),
				"lamp": Color(1.0, 0.85, 0.5), "dark": Color(0.08, 0.08, 0.11), "metal_light": Color(0.45, 0.47, 0.55),
				"screen": Color(0.75, 0.1, 0.12), "screen_mark": Color(0.97, 0.97, 0.97), "gold": Color(1.0, 0.78, 0.15),
			})
			_commit_toon(st)
			_podium_pos = pos
			return


## True, když celý kruh o poloměru `r` leží aspoň `clear` m od osy trati.
func _ring_clear(c: Vector3, r: float, clear: float) -> bool:
	var lim := clear / PX_TO_M
	for i in 24:
		var p := c + Vector3(cos(TAU * i / 24.0), 0.0, sin(TAU * i / 24.0)) * r
		var p2 := Vector2(p.x, p.z) / PX_TO_M - _origin
		for k in range(0, _pts.size(), 3):
			if _pts[k].distance_to(p2) < lim:
				return false
	return true


## True, když by koruna stromu (poloměr ~13 m) zasáhla do tribuny nebo do mostovky.
func _tree_blocked(q: Vector3, r := 13.0) -> bool:
	for sl: Array in _stand_slots:
		var d := q - (sl[0] as Vector3)
		var out := d.dot((sl[2] as Vector3) * float(sl[3]))
		if absf(d.dot(sl[1])) < 18.0 + r and out > -r - 6.0 and out < 14.0 + r:
			return true
	var lim := r + (track.half_width + track.runoff_width) * PX_TO_M
	for k in range(0, _pts.size(), 2):
		if _h[k] > 2.0 and ((_pts[k] + _origin) * PX_TO_M).distance_squared_to(Vector2(q.x, q.z)) < lim * lim:
			return true
	return false


## True, když bod leží v tribuně nebo těsně u ní (půdorys 36 × ~12 m + rezerva).
func _near_stand(pos: Vector3) -> bool:
	for sl: Array in _stand_slots:
		var d := pos - (sl[0] as Vector3)
		var along := absf(d.dot(sl[1]))
		var out := d.dot((sl[2] as Vector3) * float(sl[3]))
		if along < 25.0 and out > -14.0 and out < 18.0:
			return true
	return false


## True, když je v okruhu `r` m od bodu `pos` vozovka úseku vzdáleného od `o` o víc než 600 px
## (jiný průjezd téže tratě, např. u křížení).
func _near_other_road(pos: Vector3, o: float, r: float) -> bool:
	var lim := r + (track.half_width + track.runoff_width) * PX_TO_M
	# Vlastní úsek trati (i ten o kus dál po trati) se nepočítá, jinak by velký poloměr vyšel vždy.
	var own := maxf(600.0, lim / PX_TO_M * 1.5)
	for k in _pts.size():
		if absf(_off[k] - o) < own:
			continue
		var q := (_pts[k] + _origin) * PX_TO_M
		if Vector2(q.x - pos.x, q.y - pos.z).length() < lim:
			return true
	return false


## Orientace trati v ujeté vzdálenosti: [střed (m), tečna, kolmice] ve vodorovné rovině.
func _frame_at(o: float) -> Array:
	var c := _at(o, 0.0, 0.0)
	var t := _at(o + 10.0, 0.0, 0.0) - _at(o - 10.0, 0.0, 0.0)
	t.y = 0.0
	t = t.normalized()
	return [c, t, Vector3(-t.z, 0.0, t.x)]


## Brány checkpointů (hranice sektorů, CHECKPOINTS - 1 bran): zelený neonový portál.
## Jiné brány na trati nejsou.
func _build_gantries(st: SurfaceTool, neon: SurfaceTool) -> void:
	for k in range(1, CHECKPOINTS):
		var o := _total * k / CHECKPOINTS
		var f := _frame_at(o)
		var c: Vector3 = f[0]
		var t: Vector3 = f[1]
		var n: Vector3 = f[2]
		var reach := (track.half_width + track.runoff_width * 0.5) * PX_TO_M
		var h := 9.5
		var across := Basis(n, Vector3.UP, -t)
		var steel := {
			"steel": Color(0.34, 0.36, 0.42), "steel_dark": Color(0.05, 0.05, 0.08),
			"concrete": Scenery3D.CONCRETE, "concrete_dark": Scenery3D.CONCRETE_DARK,
			"trim": CHECKPOINT_COL.darkened(0.55), "lamp": CHECKPOINT_COL,
		}
		for sd: float in [-1.0, 1.0]:
			_add_obstacle(o, sd * reach / PX_TO_M, 7.0)
			_add_model(st, "gate_pillar", Transform3D(across * Basis.from_scale(Vector3(0.75, h / 7.6, 0.75)), c + n * reach * sd),
				steel, neon)
			Scenery3D.obox(neon, c + n * reach * sd - t * 0.65, t, n, 0.1, h, 0.5, 1.0,
				CHECKPOINT_COL, CHECKPOINT_COL)
		var count := maxi(1, roundi(reach))
		for i in count:
			var x := -reach + (i + 0.5) * 2.0 * reach / count
			_add_model(st, "truss", Transform3D(across * Basis.from_scale(Vector3(reach / count, 1.0, 1.0)),
				c + n * x + Vector3.UP * (h + 0.6)), steel)
		Scenery3D.obox(neon, c + Vector3.UP * (h - 0.05) - t * 0.75, t, n, 0.16, 0.16,
			reach * 2.0, 1.0, CHECKPOINT_COL, CHECKPOINT_COL)
		Scenery3D.obox(neon, c + Vector3.UP * (h + 3.2) - t * 0.75, t, n, 0.16, 0.16,
			reach * 2.0, 1.0, CHECKPOINT_COL, CHECKPOINT_COL)
		Scenery3D.obox(neon, c + Vector3.UP * (h + 1.65) - t * 0.75, t, n, 0.1, 1.5,
			reach * 2.0 - 1.0, 1.0, CHECKPOINT_COL.darkened(0.55), CHECKPOINT_COL.darkened(0.55))
		# Svítící čára přes vozovku (kde se měří sektor), šikmé šípy na sloupech, patky a nápis.
		var aa := track.half_width - track.curb_width
		Scenery3D.quad(neon, _at(o, -aa, 0.1), _at(o, aa, 0.1), _at(o + 8.0, -aa, 0.1), _at(o + 8.0, aa, 0.1), Vector3.UP,
			CHECKPOINT_COL.darkened(0.2), CHECKPOINT_COL.darkened(0.2))
		for sd: float in [-1.0, 1.0]:
			var pc := c + n * reach * sd
			for q in 3:
				Scenery3D.obox(neon, pc - t * 0.66 + Vector3.UP * (2.0 + q * 2.4), t, n, 0.08, 0.9, 0.7, 1.0,
					CHECKPOINT_COL, CHECKPOINT_COL)
		var lb := Label3D.new()
		lb.text = "SEKTOR %d" % k
		lb.font = UiKit.number_font()
		lb.font_size = 96
		lb.pixel_size = 0.014
		lb.outline_size = 10
		lb.modulate = CHECKPOINT_COL
		lb.outline_modulate = Color(0.0, 0.08, 0.04)
		lb.shaded = false
		lb.double_sided = false
		lb.position = c + Vector3.UP * (h + 1.65) - t * 0.85
		lb.basis = Basis.looking_at(t, Vector3.UP)
		add_child(lb)


func _theme_id() -> String:
	return TrackLayouts.info(track.track_id).get("theme", "sunset")


## True, když ujetá vzdálenost `o` (px) leží v tunelu (± `pad` px).
func _in_tunnel(o: float, pad := 0.0) -> bool:
	for f: Dictionary in track.sprint_features:
		if f.get("type", "") == "tunnel" and o >= float(f["from"]) - pad and o <= float(f["to"]) + pad:
			return true
	return false


## Vybavení okraje trati (jen vzhled): sloupky s odrazkami podél zdi, šípy v zatáčkách na vnější straně,
## tabule vzdálenosti do cíle a velké oblouky nad tratí (tvar a barva podle tématu).
func _build_trackside(st: SurfaceTool, neon: SurfaceTool) -> void:
	var n := _pts.size()
	if n < 8:
		return
	var th: Dictionary = _theme()
	var th_wall: Color = th["wall"]
	var lamp: Color = th["lamp"]
	var hw := track.half_width
	var rw := track.runoff_width
	var seg_px := maxf(_off[1] - _off[0], 1.0)
	var step := maxi(int(120.0 / seg_px), 1)
	var dark := Color(0.16, 0.16, 0.19)

	# Sloupky s odrazkami (každých ~12 m), mimo tunely.
	for i in range(2, n - 1, step):
		if _in_tunnel(_off[i], 40.0):
			continue
		var t3 := Vector3(_tan[i].x, 0.0, _tan[i].y)
		var n3 := Vector3(_nrm[i].x, 0.0, _nrm[i].y)
		for sd: float in [-1.0, 1.0]:
			var base := _p(i, sd * (hw + rw + 4.0), 0.0)
			var rc := th_wall if ((i / step) % 2 == 0) == (sd > 0.0) else WHITE
			_add_model(st, "post", Transform3D(Basis(t3, Vector3.UP, n3), base),
				{"stone": Scenery3D.CONCRETE_DARK, "dark": dark, "glow_a": rc}, neon)

	# Šípy v zatáčkách: tabule na vnější straně, šípka míří dovnitř zatáčky.
	var k := maxi(int(600.0 / seg_px), 1)
	for i in range(k, n - 1 - k, step * 2):
		if _in_tunnel(_off[i], 40.0):
			continue
		var ta := _tan[i - k]
		var tb := _tan[i + k]
		var cr := ta.x * tb.y - ta.y * tb.x
		if absf(cr) < 0.3:
			continue
		var turn := signf(cr)  # + = zatáčí ve směru _nrm
		var t3 := Vector3(_tan[i].x, 0.0, _tan[i].y)
		var n3 := Vector3(_nrm[i].x, 0.0, _nrm[i].y)
		var base := _p(i, -turn * (hw + rw + 12.0), 0.0)
		_add_model(st, "chevron_board", Transform3D(Basis(t3, Vector3.UP, n3), base),
			{"dark": dark, "metal_light": Color(0.4, 0.43, 0.5)})
		var cc := base + Vector3.UP * 2.05 - t3 * 0.09
		var d3 := n3 * turn
		var pt := func(x: float, y: float) -> Vector3: return cc + d3 * x + Vector3.UP * y
		_q(neon, pt.call(-0.8, 0.55), pt.call(-0.4, 0.55), pt.call(-0.05, 0.0), pt.call(0.35, 0.0), -t3, lamp)
		_q(neon, pt.call(-0.05, 0.0), pt.call(0.35, 0.0), pt.call(-0.8, -0.55), pt.call(-0.4, -0.55), -t3, lamp)

	_build_corner_boards(st, neon, dark)

	# Tabule „x m do cíle“ na pravé straně.
	if track.open_track:
		for dm: int in [500, 250, 100]:
			var o := _total - dm * 10.0
			if o < START_GATE_PX + 400.0 or _in_tunnel(o, 60.0):
				continue
			var f := _frame_at(o)
			var c: Vector3 = f[0]
			var t: Vector3 = f[1]
			var nn: Vector3 = f[2]
			var base := _at(o, hw + rw + 14.0, 0.0)
			_add_model(st, "distance_board", Transform3D(Basis(t, Vector3.UP, nn), base),
				{"dark": dark, "metal_light": Color(0.4, 0.43, 0.5)})
			Scenery3D.obox(neon, base + Vector3.UP * 2.14 - t * 0.09, t, nn, 0.05, 0.08, 3.6, 1.0, th_wall, th_wall)
			var lb := Label3D.new()
			lb.text = "%d m" % dm
			lb.font = UiKit.number_font()
			lb.font_size = 96
			lb.pixel_size = 0.012
			lb.outline_size = 8
			lb.modulate = Color(1, 1, 1)
			lb.outline_modulate = Color(0.0, 0.0, 0.05)
			lb.shaded = false
			lb.double_sided = false
			lb.position = base + Vector3.UP * 2.95 - t * 0.1
			lb.basis = Basis.looking_at(t, Vector3.UP)
			add_child(lb)

	# Velké oblouky nad tratí (jinde než u bran sektorů; ne v tunelu, na nadjezdu ani u jiného úseku).
	if _theme_is("sea", "space", "grid") or _theme_is("sakura"):
		return
	var cols: Array = ARCH_COLORS.get(_theme_id(), [Scenery3D.CONCRETE_DARK, Scenery3D.CONCRETE])
	for fr: float in [1.0 / 6.0, 0.5, 5.0 / 6.0]:
		var o := _total * fr
		if _in_tunnel(o, 400.0):
			continue
		var f := _frame_at(o)
		var c: Vector3 = f[0]
		var t: Vector3 = f[1]
		var nn: Vector3 = f[2]
		if c.y > 1.5 or _near_other_road(c, o, 60.0):
			continue
		var W := (hw + rw + 22.0) * PX_TO_M
		# Model má poloosu 30 m v X (napříč tratí) a 14 m na výšku.
		_add_model(st, "arch", Transform3D(Basis(nn, Vector3.UP, -t) * Basis.from_scale(Vector3(W / 30.0, 1.0, 1.0)), c), {
			"arch_a": cols[0], "arch_b": cols[1], "glow_a": th_wall,
			"stone": Scenery3D.CONCRETE_DARK, "stone_light": Scenery3D.CONCRETE,
		}, neon)


## Tabule 150 / 100 / 50 m před každou zatáčkou na její vnější straně: číslo, šipka směru a pruh
## v barvě ostrosti. Vynechá se, kde by stála v předchozí zatáčce, v tunelu nebo u jiného úseku.
func _build_corner_boards(st: SurfaceTool, neon: SurfaceTool, dark: Color) -> void:
	var edge := track.half_width + track.runoff_width
	var prev_to := 0.0
	for c: Dictionary in track.corners:
		var dir := float(c["dir"])
		var col: Color = RaceHud.HINT_COLORS[int(c["level"]) - 1]
		for dm: int in [150, 100, 50]:
			var o := float(c["from"]) - dm * 10.0
			if o < maxf(prev_to - 300.0, START_GATE_PX + 300.0) or _in_tunnel(o, 60.0):
				continue
			var f := _frame_at(o)
			var t: Vector3 = f[1]
			var nn: Vector3 = f[2]
			var base := _at(o, -dir * (edge + 24.0), 0.0)
			if _near_other_road(base, o, 6.0):
				continue
			_add_model(st, "distance_board", Transform3D(Basis(t, Vector3.UP, nn) * Basis.from_scale(Vector3(1.0, 1.3, 1.05)), base),
				{"dark": dark, "metal_light": Color(0.4, 0.43, 0.5)})
			var face := base - t * 0.11
			var k := 1.5  # čitelnost ve vysoké rychlosti
			Scenery3D.obox(neon, face + Vector3.UP * 1.82 * 1.3, t, nn, 0.04, 0.2, 3.6, 1.0, col, col)
			# Šipka u kraje tabule blíž k trati, míří do zatáčky.
			var cc := face + Vector3.UP * 2.6 * 1.3 + nn * dir * 1.1
			var d3 := nn * dir
			var pt := func(x: float, y: float) -> Vector3: return cc + d3 * x * k + Vector3.UP * y * k
			_q(neon, pt.call(-0.35, 0.42), pt.call(-0.05, 0.42), pt.call(0.1, 0.0), pt.call(0.4, 0.0), -t, col)
			_q(neon, pt.call(0.1, 0.0), pt.call(0.4, 0.0), pt.call(-0.35, -0.42), pt.call(-0.05, -0.42), -t, col)
			var lb := Label3D.new()
			lb.text = str(dm)
			lb.font = UiKit.number_font()
			lb.font_size = 96
			lb.pixel_size = 0.016
			lb.outline_size = 8
			lb.outline_modulate = Color(0.0, 0.0, 0.05)
			lb.double_sided = false
			lb.position = face + Vector3.UP * 2.6 * 1.3 - nn * dir * 0.65
			lb.basis = Basis.looking_at(t, Vector3.UP)
			add_child(lb)
		prev_to = float(c["to"])


## Objekty těsně u trati podle tématu (10–40 m za zdí): při rychlosti se míjejí a dávají pocit rychlosti
## i charakter prostředí. Jen vzhled; stojí na zemi, mimo tunely, mosty a jiné úseky téže tratě.
func _build_roadside() -> void:
	var tid := _theme_id()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7007 + absi(hash(track.track_id)) % 1000
	var st := _new_st()
	var glow := _new_st()
	var n := _pts.size()
	var seg_px := maxf(_off[1] - _off[0], 1.0)
	var gap := maxi(int(300.0 / seg_px), 1)
	var edge := track.half_width + track.runoff_width
	var dark := Color(0.16, 0.16, 0.19)
	for i in range(4, n - 4, gap):
		var o := _off[i]
		if _in_tunnel(o, 60.0) or o < START_GATE_PX + 200.0:
			continue
		if _h[i] > 1.5 and tid != "sky":
			continue
		var idx := i / gap
		var sd := 1.0 if rng.randf() < 0.5 else -1.0
		var lat := edge + rng.randf_range(80.0, 260.0)  # 8–26 m za zdí
		if tid == "sea":
			lat = TUBE_R * 10.0 + rng.randf_range(80.0, 500.0)
		if tid == "space" or tid == "sky":
			# Řídce a rozptýleně (40–220 m od okraje), ne řada podél trati.
			if rng.randf() < 0.82:
				continue
			lat = edge + rng.randf_range(400.0, 2200.0)
		var q := _p(i, sd * lat, 0.0)
		if tid != "sky":
			q.y = 0.0
		if _near_other_road(q, o, 25.0) or q.distance_to(_podium_pos) < 20.0:
			continue
		# Pozemní prostředí: objekty nesmí stát v tribunách ani v divácích u cíle.
		if not (tid in ["sunset", "sea", "space", "sky"]) and (o > _total - 400.0 or _near_stand(q)):
			continue
		var t3 := Vector3(_tan[i].x, 0.0, _tan[i].y)
		var n3 := Vector3(_nrm[i].x, 0.0, _nrm[i].y)
		var r := rng.randf()
		match tid:
			"sunset":
				# Velké objekty hned za zdí: vzdálenost se počítá od okraje objektu, ne od středu,
				# aby nic nezasáhlo do trati; tribuny a cílové diváky vynechá.
				var out := n3 * sd  # směr od trati
				var wall := _p(i, sd * edge, 0.0)
				wall.y = 0.0
				if o < _total - 400.0 and not _near_stand(wall + out * 6.0):
					if r < 0.4:
						for k in rng.randi_range(2, 3):
							var w := rng.randf_range(3.5, 8.0)
							_add_boulder(st, wall + out * (w * 0.65 + rng.randf_range(0.5, 5.0))
								+ t3 * rng.randf_range(-7.0, 7.0), rng, w, rng.randf_range(2.5, 6.5))
					elif r < 0.75:
						for k in 2:
							_add_cactus(st, wall + out * rng.randf_range(2.8, 7.0) + t3 * (k * 6.0), rng,
								rng.randf_range(1.2, 1.9))
				# Sloupy vedení po jedné straně, příčník a izolátory.
				if idx % 2 == 0:
					var pb := _p(i, edge + 40.0, 0.0)
					pb.y = 0.0
					if not _near_stand(pb) and not _near_other_road(pb, o, 6.0):
						# Příčníky modelu (osa Z) míří napříč trati.
						_add_model(st, "pole", Transform3D(Basis(t3, Vector3.UP, n3) * Basis.from_scale(Vector3.ONE * 1.25), pb), {
							"wood": Color(0.36, 0.25, 0.17), "insulator": Color(0.55, 0.68, 0.72),
						})
			"night":
				if r < 0.5:
					# Billboard čelem proti směru jízdy.
					var c1 := Color(0.85, 0.28, 0.94) if idx % 2 == 0 else Color(0.21, 0.82, 0.94)
					_add_model(st, "billboard", Transform3D(Basis(t3, Vector3.UP, n3), q), {
						"dark": dark, "metal_light": Color(0.35, 0.37, 0.45), "screen": c1 * 0.55,
						"screen_mark": Color(1.0, 0.95, 1.0), "lamp": Color(1.0, 0.85, 0.6),
					}, glow)
				else:
					for k in 4:
						var cc := Color(0.21, 0.82, 0.94) if k % 2 == 0 else Color(0.85, 0.28, 0.94)
						_prop(st, "neon_post", q + t3 * (k * 2.5), rng, Vector3.ONE * rng.randf_range(2.0, 4.5),
							{"dark": dark, "glow_a": cc}, glow)
			"snow":
				if r < 0.5:
					_boulder_col(st, q, rng, rng.randf_range(4.0, 9.0), rng.randf_range(1.5, 3.2),
						Color(0.7, 0.78, 0.9), Color(0.88, 0.93, 1.0), Color(1.0, 1.0, 1.0))
				else:
					_pine(st, q, rng, rng.randf_range(9.0, 16.0))
				var pb := _p(i, sd * (edge + 55.0), 0.0)
				pb.y = 0.0
				_prop(st, "marker", pb, rng, Vector3.ONE, {
					"red": Color(1.0, 0.45, 0.1), "snow": Color(0.95, 0.97, 1.0), "dark": dark,
					"lamp": Color(1.0, 0.5, 0.1),
				}, glow)
			"volcano":
				if r < 0.55:
					_boulder_col(st, q, rng, rng.randf_range(4.0, 9.0), rng.randf_range(2.5, 6.0),
						Color(0.07, 0.05, 0.05), Color(0.17, 0.11, 0.1), Color(0.3, 0.18, 0.14))
					var lv := Color(1.0, 0.4, 0.08)
					Scenery3D.obox(glow, q + n3 * sd * 2.5 + Vector3.UP * 0.05, t3, n3, rng.randf_range(3.0, 7.0), 0.12, rng.randf_range(0.6, 1.4), 1.0, lv, lv * 1.1)
				else:
					_charred(st, q, rng, rng.randf_range(6.0, 14.0))
			"sakura":
				if r < 0.5:
					_sakura(st, q, rng, rng.randf_range(7.0, 13.0))
				else:
					var stone := Color(0.45, 0.45, 0.5)
					_prop(st, "lantern", q, rng, Vector3.ONE, {
						"stone": stone, "stone_light": stone * 1.3, "lamp": Color(1.0, 0.72, 0.4),
					}, glow)
			"aurora":
				if r < 0.65:
					for k in rng.randi_range(2, 3):
						var b := q + t3 * rng.randf_range(-4.0, 4.0) + n3 * rng.randf_range(-3.0, 3.0)
						_prop(st, "crystal", b, rng, Vector3.ONE * rng.randf_range(2.5, 7.0), {
							"ice": Color(0.55, 0.75, 0.98), "snow": Color(0.88, 0.97, 1.0), "glow_a": Color(0.3, 0.95, 0.75),
						}, glow)
				else:
					_pine(st, q, rng, rng.randf_range(8.0, 15.0))
			"jungle":
				if r < 0.55:
					for k in rng.randi_range(2, 4):
						var b := q + t3 * rng.randf_range(-4.0, 4.0) + n3 * rng.randf_range(-3.0, 3.0)
						var leaf := Color(0.14, 0.45, 0.16) * rng.randf_range(0.85, 1.2)
						_prop(st, "bush", b, rng, Vector3.ONE * rng.randf_range(1.6, 3.0), {
							"leaf_dark": leaf * 0.6, "leaf": leaf, "leaf_light": leaf.lerp(Color(0.5, 0.8, 0.3), 0.5),
						})
				else:
					_jungle_tree(st, q, rng, rng.randf_range(10.0, 20.0))
			"grid":
				var gc := Color(0.04, 0.5, 1.0) if rng.randf() < 0.5 else Color(1.0, 0.25, 0.04)
				for k in rng.randi_range(2, 3):
					_prop(st, "grid_cube", q + t3 * rng.randf_range(-5.0, 5.0) + n3 * rng.randf_range(-3.0, 3.0), rng,
						Vector3.ONE * rng.randf_range(1.2, 3.4), {"glow_a": gc, "glow_tip": gc * 0.55}, glow)
			"space":
				if r < 0.7:
					# Asteroid se dvěma menšími úlomky okolo.
					var ap := Vector3(q.x, rng.randf_range(12.0, 50.0), q.z)
					var ar := rng.randf_range(2.5, 7.0)
					var rocks := {"rock_dark": Color(0.16, 0.15, 0.17), "rock_mid": Color(0.34, 0.31, 0.31),
						"rock_light": Color(0.52, 0.49, 0.46)}
					_prop(st, "asteroid_0", ap, rng, Vector3.ONE * ar, rocks)
					for k in 2:
						var off := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.6, 0.8), rng.randf_range(-1.0, 1.0))
						_prop(st, "asteroid_1", ap + off * ar * 2.0, rng, Vector3.ONE * ar * rng.randf_range(0.2, 0.4), rocks)
				else:
					_prop(st, "beacon", q, rng, Vector3.ONE, {
						"metal_light": Color(0.5, 0.53, 0.62), "dark": dark, "panel": Color(0.12, 0.25, 0.62),
						"snow": Color(0.85, 0.87, 0.92), "glow_a": Color(0.6, 0.9, 1.0),
					}, glow)
			"sky":
				# Barevné balóny vznášející se u mostu.
				if r < 0.6:
					var bp := Vector3(q.x, q.y + rng.randf_range(6.0, 30.0), q.z)
					var bc: Color = [Color(1.0, 0.45, 0.3), Color(1.0, 0.85, 0.3), Color(0.4, 0.8, 1.0), Color(0.9, 0.5, 1.0)][rng.randi() % 4]
					_prop(st, "balloon", bp, rng, Vector3.ONE, {
						"screen": bc, "screen_mark": Color(1.0, 0.96, 0.86), "trunk": Color(0.45, 0.32, 0.2),
						"dark": dark, "lamp": Color(1.0, 0.7, 0.3),
					})  # bez svítícího meshe: ten by barvy přesvítil do bíla
			"sea":
				# Medúzy ve vodě za sklem.
				if r < 0.55:
					var jp := Vector3(q.x, rng.randf_range(6.0, 30.0), q.z)
					var jc := Color(0.4, 0.95, 1.0) if rng.randf() < 0.5 else Color(1.0, 0.5, 0.9)
					_prop(st, "jellyfish", jp, rng, Vector3.ONE * rng.randf_range(1.2, 3.0),
						{"glow_a": jc * 0.75, "glow_tip": jc}, glow)
	_commit_toon(st)
	_commit_toon(glow, true)


## Sloupy veřejného osvětlení se žlutým světlem, střídavě po obou stranách.
func _build_lamps(st: SurfaceTool, neon: SurfaceTool) -> void:
	var n := _pts.size()
	var warm: Color = _theme()["lamp"]
	for i in range(6, n, 26):
		var sd := 1.0 if (i / 26) % 2 == 0 else -1.0
		var t3 := Vector3(_tan[i].x, 0.0, _tan[i].y)
		var n3 := Vector3(_nrm[i].x, 0.0, _nrm[i].y)
		var base := _p(i, sd * (track.half_width + track.runoff_width + 6.0), 0.0)
		# Rameno modelu míří k -Z, tedy k trati.
		var across := n3 * sd
		_add_model(st, "lamp_post", Transform3D(Basis(Vector3.UP.cross(across), Vector3.UP, across), base),
			{"stone": Scenery3D.CONCRETE_DARK, "dark": Color(0.1, 0.1, 0.13), "lamp": warm}, neon)


## Tunely sprintových tratí (`sprint_features` typu "tunnel"): betonová půlelipsa přes vozovku od `from`
## do `to` s žebry, portály na koncích a řadou svítidel pod stropem. Jen vzhled (zeď řeší fyzika).
func _build_tunnels(st: SurfaceTool, neon: SurfaceTool) -> void:
	if _is_sea():
		return  # v Undersea je trať ve skleněném tubusu, tunely jsou zbytečné
	var lamp: Color = _theme()["lamp"]
	var inner := Color(0.16, 0.17, 0.2)
	var inner_hi := Color(0.3, 0.31, 0.36)
	var outer := Color(0.36, 0.34, 0.33)
	var rib := Color(0.5, 0.5, 0.56)
	var w_in := (track.half_width + track.runoff_width) + 12.0   # px (vnitřní poloosa)
	var w_out := w_in + 14.0
	var h_in := 8.5
	var h_out := 10.0
	var seg := 14
	for f: Dictionary in track.sprint_features:
		if f.get("type", "") != "tunnel":
			continue
		var o0: float = f["from"]
		var o1: float = f["to"]
		var idx: Array[int] = []
		var last := -1.0e9
		for i in _pts.size():
			if _off[i] < o0 or _off[i] > o1:
				continue
			if _off[i] - last >= 40.0:
				idx.append(i)
				last = _off[i]
		if idx.size() < 3:
			continue
		for k in idx.size() - 1:
			var i: int = idx[k]
			var j: int = idx[k + 1]
			for s in seg:
				var a0 := PI * s / seg
				var a1 := PI * (s + 1) / seg
				var am := (a0 + a1) * 0.5
				var out := Vector3(_nrm[i].x * cos(am), sin(am), _nrm[i].y * cos(am)).normalized()
				var c_in := inner_hi if s % 3 == 1 else inner
				st_quad(st, i, j, a0, a1, w_in, h_in, -out, c_in)
				st_quad(st, i, j, a0, a1, w_out, h_out, out, outer)
			# Svítidla: dvě řady pod stropem.
			for am: float in [PI * 0.36, PI * 0.64]:
				if k % 2 == 1:
					continue
				var wd := 0.028
				var pa := _tun_pt(i, am - wd, w_in - 4.0, h_in - 0.1)
				var pb := _tun_pt(i, am + wd, w_in - 4.0, h_in - 0.1)
				var pc := _tun_pt(j, am - wd, w_in - 4.0, h_in - 0.1)
				var pd := _tun_pt(j, am + wd, w_in - 4.0, h_in - 0.1)
				Scenery3D.quad(neon, pa, pb, pc, pd, Vector3.DOWN, lamp, lamp)
			# Žebro každý 5. prstenec.
			if k % 4 == 0:
				for s in seg:
					var a0 := PI * s / seg
					var a1 := PI * (s + 1) / seg
					var fwd := Vector3(_tan[i].x, 0.0, _tan[i].y) * 0.7
					Scenery3D.quad(st, _tun_pt(i, a0, w_in - 3.0, h_in - 0.3) + fwd, _tun_pt(i, a1, w_in - 3.0, h_in - 0.3) + fwd,
						_tun_pt(i, a0, w_in - 3.0, h_in - 0.3) - fwd, _tun_pt(i, a1, w_in - 3.0, h_in - 0.3) - fwd,
						Vector3.DOWN, rib, rib)
		# Portály: čelní věnec mezi vnitřní a vnější elipsou + neonový lem.
		for end_i: int in [idx[0], idx[idx.size() - 1]]:
			var tdir := Vector3(_tan[end_i].x, 0.0, _tan[end_i].y)
			if end_i == idx[0]:
				tdir = -tdir
			# Model: +Z ven z tunelu, vnitřní poloosa 10 m a výška 8,5 m.
			var face := Basis(Vector3.UP.cross(tdir), Vector3.UP, tdir) * Basis.from_scale(Vector3(w_in * PX_TO_M / 10.0, h_in / 8.5, 1.0))
			_add_model(st, "tunnel_portal", Transform3D(face, _p(end_i, 0.0, 0.0)), _concrete_colors(lamp), neon)
			for s in seg:
				var a0 := PI * s / seg
				var a1 := PI * (s + 1) / seg
				Scenery3D.quad(neon, _tun_pt(end_i, a0, w_in - 3.0, h_in - 0.3) + tdir * 0.05,
					_tun_pt(end_i, a1, w_in - 3.0, h_in - 0.3) + tdir * 0.05,
					_tun_pt(end_i, a0, w_in - 8.0, h_in - 0.8) + tdir * 0.05,
					_tun_pt(end_i, a1, w_in - 8.0, h_in - 0.8) + tdir * 0.05, tdir, lamp, lamp)


## Bod půlelipsy tunelu: `a` úhel 0…PI (zprava doleva), `w` poloosa v px, `h` výška v m.
func _tun_pt(i: int, a: float, w: float, h: float) -> Vector3:
	return _p(i, cos(a) * w, sin(a) * h)


func st_quad(st: SurfaceTool, i: int, j: int, a0: float, a1: float, w: float, h: float,
		normal: Vector3, col: Color) -> void:
	Scenery3D.quad(st, _tun_pt(i, a0, w, h), _tun_pt(i, a1, w, h), _tun_pt(j, a0, w, h),
		_tun_pt(j, a1, w, h), normal, col, col)


## Startovní semafor: `lit` rozsvítí tolik červených lamp zleva; `green` rozsvítí všechny zeleně
## a po ~1,2 s je zhasne (start závodu).
func start_lights(lit: int, green := false) -> void:
	for i in _start_lamps.size():
		var m := _start_lamps[i]
		if green:
			m.albedo_color = Color(0.3, 2.0, 0.55)
		elif i < lit:
			m.albedo_color = Color(1.0, 0.04, 0.02)
		else:
			m.albedo_color = Color(0.13, 0.03, 0.03)
	_green_t = 1.2 if green else 0.0


func _process(dt: float) -> void:
	_update_weather(dt)
	if _green_t > 0.0:
		_green_t -= dt
		if _green_t <= 0.0:
			start_lights(0)

# --- Zpomalovače, diváci, počasí ---------------------------------------------

## Barvy zpomalovačů podle tématu: [kluzká skvrna (kaluž/led/olej), drsná (písek/štěrk/bláto)].
const SLOW_LOOKS := {
	"sunset": [Color(0.07, 0.06, 0.06), Color(0.72, 0.55, 0.34)],
	"night": [Color(0.05, 0.12, 0.28), Color(0.3, 0.3, 0.36)],
	"snow": [Color(0.66, 0.86, 1.0), Color(0.95, 0.97, 1.0)],
	"sea": [Color(0.1, 0.36, 0.26), Color(0.76, 0.7, 0.5)],
	"sky": [Color(0.62, 0.76, 0.92), Color(0.62, 0.62, 0.64)],
	"jungle": [Color(0.14, 0.28, 0.14), Color(0.32, 0.21, 0.12)],
	"space": [Color(0.24, 0.12, 0.46), Color(0.42, 0.42, 0.48)],
	"grid": [Color(0.0, 0.34, 0.44), Color(0.34, 0.12, 0.44)],
	"volcano": [Color(0.5, 0.12, 0.03), Color(0.2, 0.2, 0.2)],
	"sakura": [Color(0.22, 0.28, 0.4), Color(0.9, 0.6, 0.68)],
	"aurora": [Color(0.5, 0.9, 0.95), Color(0.9, 0.95, 1.0)],
}


## Zpomalovače (jen týdenní tratě): průhledné skvrny na asfaltu, kluzké se lesknou, drsné jsou zrnité.
func _build_slow_patches() -> void:
	if track.slow_offsets.is_empty():
		return
	var look: Array = SLOW_LOOKS.get(TrackLayouts.info(track.track_id).get("theme", "sunset"), SLOW_LOOKS["sunset"])
	var sts: Array[SurfaceTool] = []
	for k in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts.append(st)
	const SEGS := 8
	var white := Color(1, 1, 1)
	for pi in track.slow_offsets.size():
		var o: float = track.slow_offsets[pi]
		var half: float = track.slow_half_len[pi]
		var plat: float = track.slow_lat[pi]
		var phw: float = track.slow_half_w[pi]
		var st: SurfaceTool = sts[track.slow_kind[pi]]
		for k in SEGS:
			var o0 := o + half - 2.0 * half * k / SEGS
			var o1 := o + half - 2.0 * half * (k + 1) / SEGS
			var v0 := float(k) / SEGS
			var v1 := float(k + 1) / SEGS
			var a0 := _at(o0, plat - phw, 0.085)
			var b0 := _at(o0, plat + phw, 0.085)
			var a1 := _at(o1, plat - phw, 0.085)
			var b1 := _at(o1, plat + phw, 0.085)
			Scenery3D.tri(st, a0, b0, a1, Vector3.UP, white, white, white, Vector2(0, v0), Vector2(1, v0), Vector2(0, v1))
			Scenery3D.tri(st, b0, b1, a1, Vector3.UP, white, white, white, Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
	for kind in 2:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = Scenery3D.make_slow_texture(kind, look[kind])
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.1 if kind == SplineTrack.SLOW_SLICK else 1.0
		mat.metallic_specular = 0.9 if kind == SplineTrack.SLOW_SLICK else 0.2
		mat.render_priority = 1
		var mi := MeshInstance3D.new()
		mi.mesh = sts[kind].commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_build_slow_warnings()


## Upozornění na zpomalovač, aby byl vidět včas: svítící pruhy přes jeho stopu před ním (směrem ke skvrně
## hustší) a nad ním vznášející se výstražný trojúhelník. Oranžový = klouže, červený = brzdí. Jen vzhled.
func _build_slow_warnings() -> void:
	const WARN := [Color(1.0, 0.62, 0.0), Color(1.0, 0.12, 0.08)]
	const BARS := [[700.0, 9.0], [500.0, 11.0], [320.0, 13.0], [170.0, 15.0], [45.0, 17.0]]  # [px před skvrnou, délka]
	var sts: Array[SurfaceTool] = []
	for k in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts.append(st)
	var meshes: Array[QuadMesh] = []
	for kind in 2:
		var sign_mat := StandardMaterial3D.new()
		sign_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sign_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sign_mat.albedo_texture = Scenery3D.make_warning_texture(WARN[kind])
		sign_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sign_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		sign_mat.disable_fog = true
		# Zblízka se rozplyne, aby nezakrývala výhled, když pod ní auto projíždí.
		sign_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		sign_mat.distance_fade_min_distance = 9.0
		sign_mat.distance_fade_max_distance = 22.0
		var q := QuadMesh.new()
		q.size = Vector2(6.4, 5.8)
		q.material = sign_mat
		meshes.append(q)
	for pi in track.slow_offsets.size():
		var kind: int = track.slow_kind[pi]
		var front: float = track.slow_offsets[pi] - track.slow_half_len[pi]
		var plat: float = track.slow_lat[pi]
		var phw: float = track.slow_half_w[pi]
		var col: Color = WARN[kind]
		for bar: Array in BARS:
			var o1: float = front - float(bar[0])
			var o0: float = o1 - float(bar[1])
			var a0 := _at(o0, plat - phw, 0.095)
			var b0 := _at(o0, plat + phw, 0.095)
			var a1 := _at(o1, plat - phw, 0.095)
			var b1 := _at(o1, plat + phw, 0.095)
			Scenery3D.tri(sts[kind], a0, b0, a1, Vector3.UP, col, col, col)
			Scenery3D.tri(sts[kind], b0, b1, a1, Vector3.UP, col, col, col)
		# Svítící rám přesně kolem místa, kde zpomalovač působí.
		var half: float = track.slow_half_len[pi]
		var rects := [[0.0, 2.0 * half, -phw, -phw + 4.0], [0.0, 2.0 * half, phw - 4.0, phw],
			[0.0, 8.0, -phw, phw], [2.0 * half - 8.0, 2.0 * half, -phw, phw]]  # [od, do, vlevo, vpravo]
		for rc: Array in rects:
			var steps := maxi(ceili((float(rc[1]) - float(rc[0])) / 25.0), 1)
			for k in steps:
				var o0: float = front + lerpf(rc[0], rc[1], float(k) / steps)
				var o1: float = front + lerpf(rc[0], rc[1], float(k + 1) / steps)
				var a0 := _at(o0, plat + float(rc[2]), 0.1)
				var b0 := _at(o0, plat + float(rc[3]), 0.1)
				var a1 := _at(o1, plat + float(rc[2]), 0.1)
				var b1 := _at(o1, plat + float(rc[3]), 0.1)
				Scenery3D.tri(sts[kind], a0, b0, a1, Vector3.UP, col, col, col)
				Scenery3D.tri(sts[kind], b0, b1, a1, Vector3.UP, col, col, col)
		var mark := MeshInstance3D.new()
		mark.mesh = meshes[kind]
		mark.position = _at(track.slow_offsets[pi], plat, 5.6)
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mark)
	for kind in 2:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.disable_fog = true
		var mesh := sts[kind].commit()
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Diváci na tribunách a v řadách za zdí u startu a cíle (jeden MultiMesh, poskakují ve vertex shaderu).
func _build_crowd() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var xfs: Array[Transform3D] = []
	var cols := PackedColorArray()
	var cus := PackedColorArray()
	for sl: Array in _stand_slots:
		var base: Vector3 = sl[0]
		var t: Vector3 = sl[1]
		var n: Vector3 = sl[2]
		var side: float = sl[3]
		for row in STAND_ROWS:
			var rb := base + n * side * (float(row) - 0.1) * STAND_DEPTH + Vector3.UP * (STAND_RISE * (row + 1))
			var cnt := 30
			for k in cnt:
				if rng.randf() < 0.12:
					continue
				var p := rb + t * (-STAND_W * 0.5 + 1.0 + (k + rng.randf() * 0.7) * (STAND_W - 2.0) / cnt) + n * (rng.randf() - 0.5) * 0.7
				_add_spectator(rng, xfs, cols, cus, p)
	for o: float in [START_GATE_PX, _total]:
		if track.get_height(o) > 1.0:
			continue
		for side: float in [-1.0, 1.0]:
			for row in 4:
				var lat := side * (track.half_width + track.runoff_width + 55.0 + row * 12.0)
				for k in 44:
					if rng.randf() < 0.15:
						continue
					var p := _at(o + (float(k) - 22.0) * 9.0 + rng.randf() * 5.0, lat + (rng.randf() - 0.5) * 6.0, 0.0)
					_add_spectator(rng, xfs, cols, cus, p)
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = Scenery3D.spectator_mesh()
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, cols[i])
		mm.set_instance_custom_data(i, cus[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Scenery3D.spectator_material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _add_spectator(rng: RandomNumberGenerator, xfs: Array[Transform3D], cols: PackedColorArray,
		cus: PackedColorArray, p: Vector3) -> void:
	var sc := 0.88 + rng.randf() * 0.24
	var b := Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0)).scaled(Vector3(sc, sc, sc))
	xfs.append(Transform3D(b, p))
	cols.append(Color.from_hsv(rng.randf(), 0.45 + rng.randf() * 0.4, 0.55 + rng.randf() * 0.4))
	cus.append(Color(rng.randf() * TAU, 5.0 + rng.randf() * 5.0, rng.randf(), 0.0))


## Počasí podle tématu: částice kolem auta (rain / snow / petal / ember / dust). Bez počasí: moře, nebe, vesmír, mřížka.
const WEATHER := {
	"night": {"fx": "rain", "color": Color(0.6, 0.82, 1.0, 0.32), "amount": 420},
	"jungle": {"fx": "rain", "color": Color(0.82, 0.96, 0.86, 0.3), "amount": 480},
	"snow": {"fx": "snow", "color": Color(1, 1, 1, 0.9), "amount": 360},
	"aurora": {"fx": "snow", "color": Color(0.8, 1.0, 0.98, 0.75), "amount": 170},
	"sakura": {"fx": "petal", "color": Color(1.0, 0.72, 0.82, 0.95), "amount": 190},
	"volcano": {"fx": "ember", "color": Color(1.0, 0.5, 0.12, 1.0), "amount": 190},
	"sunset": {"fx": "dust", "color": Color(0.95, 0.8, 0.55, 0.4), "amount": 150},
}


func _build_weather() -> void:
	var cfg: Dictionary = WEATHER.get(TrackLayouts.info(track.track_id).get("theme", ""), {})
	if cfg.is_empty():
		return
	var fx: String = cfg["fx"]
	var lite := GameSettings.quality < 1 and OS.has_feature("mobile")
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.amount = int(int(cfg["amount"]) * (0.55 if lite else 1.0))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.gravity = Vector3.ZERO
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.custom_aabb = AABB(Vector3(-250, -250, -250), Vector3(500, 500, 500))
	var quad := QuadMesh.new()
	var life := 4.5
	match fx:
		"rain":
			quad.size = Vector2(0.035, 1.1)
			life = 0.9
			p.emission_box_extents = Vector3(30, 12, 30)
			p.direction = Vector3(0.08, -1, 0.04)
			p.spread = 3.0
			p.initial_velocity_min = 26.0
			p.initial_velocity_max = 31.0
		"snow":
			quad.size = Vector2(0.13, 0.13)
			life = 4.5
			p.emission_box_extents = Vector3(32, 12, 32)
			p.direction = Vector3(0.2, -1, 0.1)
			p.spread = 30.0
			p.initial_velocity_min = 1.6
			p.initial_velocity_max = 3.0
		"petal":
			quad.size = Vector2(0.22, 0.22)
			life = 5.0
			p.emission_box_extents = Vector3(32, 12, 32)
			p.direction = Vector3(0.5, -1, 0.2)
			p.spread = 35.0
			p.initial_velocity_min = 1.0
			p.initial_velocity_max = 2.4
		"ember":
			quad.size = Vector2(0.14, 0.14)
			life = 4.0
			p.emission_box_extents = Vector3(32, 6, 32)
			p.direction = Vector3(0.2, 1, 0.1)
			p.spread = 30.0
			p.initial_velocity_min = 2.0
			p.initial_velocity_max = 5.0
		_:  # dust: vítr nese prach napříč tratí
			quad.size = Vector2(0.16, 0.16)
			life = 3.0
			p.emission_box_extents = Vector3(34, 4, 34)
			p.direction = Vector3(1, 0.05, 0.3)
			p.spread = 20.0
			p.initial_velocity_min = 7.0
			p.initial_velocity_max = 12.0
	p.lifetime = life
	p.preprocess = life
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var ramp := Gradient.new()  # plynulý nástup a doznění, ať částice nevyskakují
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	p.color = cfg["color"]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED if fx != "rain" else BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_color = Color(1.6, 1.6, 1.6) if fx == "ember" else Color(1, 1, 1)
	quad.material = mat
	p.mesh = quad
	_weather = p
	add_child(p)


## Počasí se drží před autem (podle směru jízdy), částice zůstávají ve světě, takže jimi auto projíždí.
func _update_weather(dt: float) -> void:
	if _weather == null or car_model == null or dt <= 0.0:
		return
	var pos := car_model.global_position
	var vel := (pos - _weather_prev) / dt
	_weather_prev = pos
	if vel.length() > 3.0 and vel.length() < 300.0:
		_weather_dir = _weather_dir.lerp(Vector3(vel.x, 0.0, vel.z).normalized(), clampf(dt * 4.0, 0.0, 1.0)).normalized()
	_weather.global_position = pos + _weather_dir * 26.0 + Vector3.UP * 6.0


## Svítící (unshaded) materiál s HDR násobkem: hodnoty nad 1.0 rozsvítí glow, kde je zapnutý.
func _neon_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(NEON_GAIN, NEON_GAIN, NEON_GAIN)
	m.disable_fog = false
	return m


## Bod na kolmici k trati: i = index bodu, off = odsun v px, y = výška v m (nad středovou čárou).
func _p(i: int, off: float, y: float) -> Vector3:
	var q := _pts[i] + _nrm[i] * off + _origin
	# Klopení: vozovka se naklání kolem středové čáry (vnitřek zatáčky níž), mimo asfalt konstantně.
	var by := (track.half_width * absf(sin(_bank[i])) - clampf(off, -track.half_width, track.half_width) * sin(_bank[i])) * PX_TO_M
	return Vector3(q.x * PX_TO_M, y + _h[i] + by, q.y * PX_TO_M)


## Čtyřúhelník a-b / c-d (a-b-d-c po obvodu), vždy správně otočený podle normály.
static func _q(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		normal: Vector3, color: Color) -> void:
	Scenery3D.quad(st, a, b, c, d, normal, color, color)
