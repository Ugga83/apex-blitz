extends Node2D
## Testovací scéna pro ladění fyziky a „game feel“. Propojuje auto s haptikou,
## kamerou a HUD. Restart je okamžitý: žádné reload_current_scene(), jen
## reset stavu auta a kamery na začátku fyzikálního tiku.
##
## Jízda je jedno kolo OTEVŘENÉ trati start → cíl. Čas běží od GO (po odpočtu 3-2-1),
## průjezd cílem ho zastaví a nabídne tlačítko Znovu. Duch = nejlepší jízda dané
## tratě, ukládá se zvlášť do user://ghost_<track_id>.dat.
##
## Navíc: boost šipky na trati, které naplní nitro a krátce přidají tah.

const FINISH_EPS := 6.0  # px před koncem křivky: průjezd cílovou čárou
const COUNTDOWN := 3.0
const MENU_SCENE := "res://scenes/menu/main_menu.tscn"
const BOOST_ACCEL := 450.0  # px/s² navíc po dobu nitra
const BOOST_TIME := 2.2  # s
const DRIFT_BOOST_MIN := 0.7  # s driftu pro mini-turbo

@onready var track: SplineTrack = $Track
@onready var car: Car = $Car
@onready var camera: RaceCamera = $RaceCamera
@onready var view: WorldView3D = $WorldView3D
@onready var hud: Control = $HUD/DebugHud
@onready var race_hud: RaceHud = $HUD/RaceHud

var _restart_pending := false
var _elapsed := 0.0
var _finished := false
var _nitro_time := 0.0
var _countdown := 0.0
var _ghost_on := true
var _ghost_file := ""
var _last_beep := 4
var _pause: PauseMenu
const Comic3D := preload("res://scripts/view3d/comic_3d.gd")
var _comic: ColorRect

# Duch nejlepší jízdy této tratě a záznam právě běžící jízdy.
var _best_time := INF
var _rec_pos := PackedVector2Array()
var _rec_head := PackedFloat32Array()
var _rec_prog := PackedFloat32Array()
var _ghost: GhostCar3D
var _records: Records


func _ready() -> void:
	camera.target = car
	hud.car = car
	hud.restart_requested.connect(func() -> void: _restart_pending = true)
	race_hud.restart_requested.connect(func() -> void: _restart_pending = true)
	race_hud.menu_requested.connect(_to_menu)
	race_hud.pause_requested.connect(func() -> void: _pause.open())
	_pause = PauseMenu.new()
	add_child(_pause)
	_pause.restart_requested.connect(func() -> void: _restart_pending = true)
	_pause.menu_requested.connect(_to_menu)
	get_tree().root.go_back_requested.connect(_on_go_back)
	GameSettings.changed.connect(_on_settings_changed)
	AudioManager.play_music("race")
	AudioManager.attach_car(car)
	_comic = ColorRect.new()
	_comic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_comic.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	_comic.material = sm
	var cl := CanvasLayer.new()
	cl.layer = 0  # pod HUD (layer 1), nad 3D scénou
	cl.add_child(_comic)
	add_child(cl)
	_comic.visible = GameSettings.comic
	_apply_comic_style()

	car.rumble.connect(_on_rumble)
	car.wall_hit.connect(_on_wall_hit)
	car.obstacle_hit.connect(func(v: float) -> void:
		Haptics.wall(v)
		AudioManager.metal_hit(v)
		camera.add_shake(clampf(v / 400.0, 0.3, 1.0)))
	car.track_limits_exceeded.connect(func() -> void: print("Track limits!"))
	car.drift_ended.connect(_on_drift_ended)

	_ghost_on = GameSettings.ghost_on
	_ghost = GhostCar3D.new()
	view.add_child(_ghost)
	_ghost.setup(track)
	_ghost_file = "user://ghost_%s.dat" % track.track_id
	_load_ghost()
	_ghost.hidden_by_user = not _ghost_on
	hud.set_ghost_state(_ghost_on)
	hud.ghost_toggled.connect(_on_ghost_toggled)
	_records = Records.new(track.track_id)
	race_hud.records = _records
	race_hud.car = car
	race_hud.track = track
	race_hud.track_length_m = track.get_length() * 0.1
	race_hud.build_minimap()

	_restart()


func _on_ghost_toggled(on: bool) -> void:
	_ghost_on = on
	_ghost.hidden_by_user = not on
	GameSettings.ghost_on = on
	GameSettings.apply()


func _on_go_back() -> void:
	_pause.toggle()


## Nastavení změněné v pauze (duch) se projeví hned.
func _on_settings_changed() -> void:
	_ghost_on = GameSettings.ghost_on
	_ghost.hidden_by_user = not _ghost_on
	hud.set_ghost_state(_ghost_on)
	_comic.visible = GameSettings.comic
	_apply_comic_style()


func _apply_comic_style() -> void:
	var sm := _comic.material as ShaderMaterial
	var st: Dictionary = GameSettings.COMIC_STYLES[GameSettings.comic_style]
	var shader_path := "res://resources/%s_post.gdshader" % str(st.get("shader", "comic"))
	if sm.shader == null or sm.shader.resource_path != shader_path:
		sm.shader = load(shader_path)
	var o := {"gmix": 0.0, "l_lo": 0.05, "l_hi": 0.95, "saturation": 1.0, "contrast": 1.0, "levels": 0.0,
		"levels_mix": 1.0, "ht_amt": 0.0, "ht_cell": 5.0, "edge_strength": 0.0, "edge_width": 1.0,
		"edge_color": Color.WHITE, "misreg": 0.0, "scan": 0.0, "grain": 0.03, "vignette": 0.25,
		"tilt": 0.0, "tilt_focus": 0.55, "tilt_band": 0.15}
	if st.get("shader", "comic") == "grade":
		for k: String in o:
			sm.set_shader_parameter(k, st.get(k, o[k]))
		var ramp: Array = st.get("ramp", [Color.BLACK, Color.BLACK, Color.WHITE, Color.WHITE, Color.WHITE])
		for i in 5:
			sm.set_shader_parameter("c%d" % i, ramp[i])
		sm.set_shader_parameter("px_scale", maxf(1.0, get_viewport().get_visible_rect().size.y / 720.0))
		Comic3D.set_enabled(GameSettings.comic, float(st.get("outline_px", 3.0)))
		return
	var d := {"mode": 0, "cell": 6.0, "strength": 0.75, "start": 0.3, "desat": 0.0, "contrast": 1.0,
		"accent_sat": 0.45, "levels": 0.0, "levels_mix": 0.9, "saturation": 1.0, "edge_strength": 0.0,
		"edge_width": 1.3, "edge_color": Color(0.02, 0.02, 0.05), "tint": Color.WHITE, "tint_amt": 0.0,
		"cap_bg": true, "dots": Color(0.04, 0.07, 0.21)}
	for k: String in d:
		sm.set_shader_parameter(k, st.get(k, d[k]))
	sm.set_shader_parameter("angle", deg_to_rad(45.0))
	var scale := maxf(1.0, get_viewport().get_visible_rect().size.y / 720.0)
	sm.set_shader_parameter("px_scale", scale)
	Comic3D.set_enabled(GameSettings.comic, float(st.get("outline_px", 3.0)))


func _to_menu() -> void:
	get_tree().paused = false
	AudioManager.attach_car(null)
	get_tree().change_scene_to_file(MENU_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		GameSettings.comic = true
		GameSettings.comic_style = (GameSettings.comic_style + 1) % GameSettings.COMIC_STYLES.size()
		GameSettings.apply()
		print("Styl grafiky: ", GameSettings.COMIC_STYLES[GameSettings.comic_style]["name"])
	if event.is_action_pressed(&"pause"):
		_pause.toggle()
		get_viewport().set_input_as_handled()


func _physics_process(dt: float) -> void:
	# Rodič se zpracuje před autem => reset proběhne před dalším krokem simulace.
	if _restart_pending or Input.is_action_just_pressed(&"restart"):
		_restart_pending = false
		_restart()
	if _finished:
		return

	if _countdown > 0.0:
		_countdown = maxf(_countdown - dt, 0.0)
		race_hud.countdown = _countdown
		var n := ceili(_countdown)
		if n < _last_beep:
			_last_beep = n
			AudioManager.sfx("go" if n == 0 else "beep")
		if _countdown == 0.0:
			car.frozen = false
			car.input.enabled = true
		return

	_elapsed += dt
	_update_boost(dt)
	_record_frame()

	var progress := car.get_track_sample().progress
	race_hud.elapsed = _elapsed
	race_hud.nitro = clampf(_nitro_time / BOOST_TIME, 0.0, 1.0)
	race_hud.distance_m = maxf(progress, 0.0) * 0.1
	view.car_model.boost = race_hud.nitro

	if progress >= track.get_length() - FINISH_EPS:
		_finish()


## Záznam jízdy (pro ducha) a přehrání ducha nejlepší jízdy ve stejném taktu.
func _record_frame() -> void:
	_rec_pos.append(car.state.position)
	_rec_head.append(car.state.heading)
	_rec_prog.append(car.get_track_sample().progress)
	_ghost.show_frame(_rec_pos.size() - 1)


## Cílová čára: čas se zastaví, a pokud je rekord tratě, uloží se jízda jako duch.
func _finish() -> void:
	_finished = true
	car.frozen = true
	AudioManager.engine_muted = true  # po cíli motor i smyk utichnou
	var t := _elapsed
	var new_record := t < _best_time
	if new_record:
		_best_time = t
		_ghost.set_frames(_rec_pos, _rec_head, _rec_prog)
		_save_ghost()
	AudioManager.sfx("finish", 0.0 if new_record else -4.0)
	AudioManager.sfx("cheer", -6.0 if new_record else -12.0)
	race_hud.last_rank = _records.add(t)
	race_hud.finish_time = t
	race_hud.best_time = _best_time
	race_hud.new_record = new_record
	race_hud.finished = true


func _save_ghost() -> void:
	var f := FileAccess.open(_ghost_file, FileAccess.WRITE)
	if f == null:
		return
	f.store_var({"track": track.track_id, "time": _best_time, "pos": _ghost.pos,
		"head": _ghost.heading, "prog": _ghost.progress})


func _load_ghost() -> void:
	if not FileAccess.file_exists(_ghost_file):
		return
	var f := FileAccess.open(_ghost_file, FileAccess.READ)
	if f == null:
		return
	var d: Variant = f.get_var()
	if d is Dictionary and d.has("pos") and d.has("time") and d.get("track", "") == track.track_id:
		_best_time = d["time"]
		_ghost.set_frames(d["pos"], d["head"], d["prog"])


## Boost šipky: dotek středem trati spustí nitro (přidává tah vpřed).
func _update_boost(dt: float) -> void:
	var s := car.get_track_sample()
	var total := track.get_length()
	var on_asphalt := s.lateral_distance < track.half_width - track.curb_width
	if on_asphalt:
		for o in track.boost_offsets:
			var d := absf(fposmod(s.progress - o + total * 0.5, total) - total * 0.5)
			if d < 100.0:
				if _nitro_time < BOOST_TIME * 0.5:
					AudioManager.sfx("boost", -4.0)
				_nitro_time = BOOST_TIME
	if _nitro_time > 0.0:
		_nitro_time = maxf(_nitro_time - dt, 0.0)
		car.state.velocity += car.state.forward() * BOOST_ACCEL * dt


func _restart() -> void:
	var t0 := Time.get_ticks_usec()
	car.frozen = true
	AudioManager.engine_muted = false
	car.input.enabled = false
	_countdown = COUNTDOWN
	_last_beep = 4
	race_hud.countdown = COUNTDOWN
	car.reset_to(track.get_start_transform())
	_elapsed = 0.0
	_finished = false
	_nitro_time = 0.0
	_rec_pos = PackedVector2Array()
	_rec_head = PackedFloat32Array()
	_rec_prog = PackedFloat32Array()
	_ghost.show_frame(0)  # duch čeká na startu (pokud existuje)
	race_hud.finished = false
	race_hud.new_record = false
	race_hud.last_rank = -1
	race_hud.finish_time = 0.0
	race_hud.best_time = _best_time
	race_hud.elapsed = 0.0
	race_hud.nitro = 0.0
	_debug_teleport()
	view.snap()
	camera.snap_to_target()
	print("Restart za %.3f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))


## Ladění: `godot -- --at=<offset px>` nebo `--at=bridge` postaví auto na dané místo trati.
func _debug_teleport() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--at="):
			continue
		var v := a.substr(5)
		var o := track.bridge_offset - 1500.0 if v == "bridge" else track.under_offset - 700.0 if v == "under" else v.to_float()
		var xf := track.curve.sample_baked_with_rotation(clampf(o, 0.0, track.get_length()))
		car.reset_to(Transform2D(xf.get_rotation(), xf.origin + track.global_position))
		car.state.velocity = car.state.forward() * 600.0
		car.state.speed = 600.0
		print("Teleport na %.0f px (most: %.0f, spodek: %.0f)" % [o, track.bridge_offset, track.under_offset])


## Odměna za čistý drift: delší smyk = delší mini-turbo na výjezdu ze zatáčky.
func _on_drift_ended(duration: float) -> void:
	if duration < DRIFT_BOOST_MIN or _finished or _countdown > 0.0:
		return
	if _nitro_time <= 0.0:
		AudioManager.sfx("boost", -8.0, 1.25)
	_nitro_time = maxf(_nitro_time, clampf(duration * 0.7, 0.6, BOOST_TIME))
	Haptics.wall(120.0)  # krátké „kopnutí“


func _on_rumble(intensity: float) -> void:
	Haptics.curb(intensity)
	AudioManager.curb(intensity)
	camera.add_shake(0.08 * intensity)


func _on_wall_hit(impact_speed: float) -> void:
	Haptics.wall(impact_speed)
	AudioManager.wall_hit(impact_speed)
	camera.add_shake(clampf(impact_speed / 500.0, 0.2, 1.0))
