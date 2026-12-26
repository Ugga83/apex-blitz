extends Node2D
## Testovací scéna pro ladění fyziky a „game feel“. Propojuje auto s haptikou,
## kamerou a HUD. Restart je okamžitý: žádné reload_current_scene(), jen
## reset stavu auta a kamery na začátku fyzikálního tiku.
##
## Jízda je jedno kolo OTEVŘENÉ trati start → cíl. Čas běží od GO (po odpočtu 3-2-1),
## průjezd cílem ho zastaví a nabídne tlačítko Znovu. Duch = nejlepší jízda dané
## tratě, ukládá se zvlášť do user://ghost_<track_id>.dat. Zlatý duch = soupeř ze serveru:
## nejrychlejší jízda včerejšího dne (a když žádná není, rekordní jízda tratě).
##
## Navíc: boost šipky na trati, které naplní nitro a krátce přidají tah.

const FINISH_EPS := 6.0  # px před koncem křivky: průjezd cílovou čárou
const COUNTDOWN := 3.0
const MENU_SCENE := "res://scenes/menu/main_menu.tscn"
const BOOST_ACCEL := 450.0  # px/s² navíc po dobu nitra
const BOOST_TIME := 2.8  # s (1,6 s plný tah + 1,2 s slábnutí = dřívější 2,2 s)
const BOOST_FADE := 1.2  # s – tah nitra slábne v posledním úseku
const DRIFT_BOOST_MIN := 0.7  # s driftu pro mini-turbo
const SECTORS := 3  # počet sektorů trati (mezičasy po 1/3 délky)

@onready var track: SplineTrack = $Track
@onready var car: Car = $Car
@onready var camera: RaceCamera = $RaceCamera
@onready var view: WorldView3D = $WorldView3D
@onready var hud: Control = $HUD/DebugHud
@onready var race_hud: RaceHud = $HUD/RaceHud

var _restart_pending := false
var _elapsed := 0.0
var _finished := false
## Jízda zatím bez nárazu do zdi nebo sloupu (odznak Čistá jízda).
var _clean := true
var _nitro_time := 0.0
## Druh zpomalovače, na kterém auto právě je (-1 = nic), viz SplineTrack.slow_at.
var _slow_kind := -1
var _countdown := 0.0
var _ghost_on := true
var _ghost_file := ""
## Klíč záznamů (časy, duch): u zkušební 3D fyziky zvlášť a jen lokálně, ať se nemíchá s 2D časy.
var _record_key := ""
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
var _rival: GhostCar3D
## Cílový duch medaile: duch rekordu přehrávaný pomaleji, aby dojel v čase další medaile.
var _target: GhostCar3D
var _target_k := 1.0
var _records: Records
## Denní výzva: aktivní modifikátor ("" = běžná jízda) a čas poslední penalizace.
var _challenge := false
var _tournament := false
var _duel := false
var _cup := false
var _mod := ""
var _last_pen_ms := 0
## Snímky, ve kterých padl trest +1 s (aktuální jízda a jízda ducha) – pro mezičasy.
var _rec_pen := PackedInt32Array()
var _ghost_pen := PackedInt32Array()
## Mezičasy: další hranice sektoru a referenční časy (z ducha nejlepší jízdy).
var _sector_next := 1
var _last_crack_ms := 0
## Adaptivní rozlišení (mobil): při dlouhodobě nízkém FPS se 3D škála postupně snižuje.
const ADAPT_MIN_SCALE := 0.45
const ADAPT_FPS := 45.0
var _adapt_t := 0.0
var _adapt_frames := 0
var _adapt_warm := 3.0
var _adapt_cap := 1.0
var _sector_ref := PackedFloat32Array()
## Přelet tratí před prvním startem (náhled): čas v s, -1 = neběží.
const FLY_TIME := 7.0
var _fly_t := -1.0
var _fly_layer: CanvasLayer
var _fly_fade: ColorRect
var _fly_label: Label


## Trať se nastaví PŘED _ready() uzlu Track (rodič dostane _enter_tree dřív než děti _ready).
func _enter_tree() -> void:
	var info := TrackLayouts.info(GameSettings.race_track())
	var t: SplineTrack = get_node("Track")
	t.layout_id = info["id"]
	t.layout_length = info["length"]
	t.track_id = info["id"]


func _ready() -> void:
	if OS.has_feature("mobile"):
		# Mobilní GPU nezvládnou plné rozlišení 3D + post-process => plynulejší snímky, tedy i ovládání.
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		Engine.max_fps = 60
	_apply_quality()
	camera.target = car
	camera.model = view.car_model
	camera.apply_view()
	hud.camera_toggled.connect(_toggle_camera)
	hud.restart_requested.connect(func() -> void: _restart_pending = true)
	race_hud.restart_requested.connect(func() -> void: _restart_pending = true)
	race_hud.menu_requested.connect(_to_menu)
	race_hud.pause_requested.connect(func() -> void: _pause.open())
	_pause = PauseMenu.new()
	_pause.cup = GameSettings.tournament_id != "" and GameSettings.tournament_cup
	_pause.duel = GameSettings.tournament_id != "" and (GameSettings.tournament_k >= 0 or GameSettings.tournament_cup)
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
	_apply_comic_style()

	car.rumble.connect(_on_rumble)
	car.wall_hit.connect(_on_wall_hit)
	car.obstacle_hit.connect(func(v: float) -> void:
		_clean = false
		_add_penalty(v)
		Haptics.wall(v)
		AudioManager.metal_hit(v)
		camera.add_shake(clampf(v / 400.0, 0.3, 1.0)))
	car.track_limits_exceeded.connect(func() -> void: print("Track limits!"))
	car.drift_ended.connect(_on_drift_ended)

	_ghost_on = GameSettings.ghost_on
	_ghost = GhostCar3D.new()
	view.add_child(_ghost)
	_ghost.setup(track)
	_mod = GameSettings.challenge_mod
	_challenge = _mod != ""
	_tournament = GameSettings.tournament_id != "" and not _challenge
	_duel = _tournament and GameSettings.tournament_k >= 0
	_cup = _tournament and GameSettings.tournament_cup
	if _duel:
		_ghost_on = false  # v zápase se nejede proti vlastnímu duchovi
	_record_key = track.track_id if not _challenge else "%s_%s" % [track.track_id, _mod]
	if _tournament:
		_record_key = "%s_t%s" % [track.track_id, GameSettings.tournament_id]
	_ghost_file = "user://ghost_%s.dat" % _record_key.replace("@", "_")
	if not _duel:
		_load_ghost()
	_update_sector_refs()
	_ghost.hidden_by_user = not _ghost_on
	_rival = GhostCar3D.new()
	view.add_child(_rival)
	_rival.setup(track, Color(1.0, 0.82, 0.29, 0.16))
	_rival.hidden_by_user = not _ghost_on
	_target = GhostCar3D.new()
	view.add_child(_target)
	_target.setup(track, Color(0.8, 0.5, 0.2, 0.16))
	_target.hidden_by_user = not _ghost_on
	if not _challenge and not _tournament:
		_load_rival("record")
		RaceDb.fetch_rank(track.track_id)
		Progress.changed.connect(_refresh_target)
		Progress.rank_changed.connect(func(_id: String) -> void: _refresh_target())
	elif _challenge:
		_apply_modifier()
	hud.set_ghost_state(_ghost_on)
	hud.ghost_toggled.connect(_on_ghost_toggled)
	hud.set_duel_mode(_duel or _cup, _cup)  # pohár nemá restart, ducha ale ano
	race_hud.duel = _duel
	race_hud.cup = _cup
	if _cup:
		Tournament.cup_ghost(track.track_id, _set_rival)
		Tournament.cup_sent.connect(_on_cup_sent)
	race_hud.next_requested.connect(_duel_next)
	Tournament.updated.connect(_refresh_duel_info)
	_records = Records.new(track.track_id, _challenge, _tournament)
	AudioManager.set_ambience(TrackLayouts.info(track.track_id).get("theme", "") == "sea")
	race_hud.records = _records
	race_hud.car = car
	race_hud.track = track
	race_hud.track_name = TrackLayouts.info(track.track_id)["name"]
	race_hud.mod_name = String(Challenge.mod_info(_mod)["name"]) if _challenge else (("JÍZDA %d/5" % (GameSettings.tournament_k + 1) if _duel else "POKUS %d/5" % GameSettings.tournament_try if _cup else "Turnaj") if _tournament else "")
	race_hud.mod_label = "POHÁR" if _cup else "TURNAJ" if _tournament else "VÝZVA"
	_refresh_target()
	race_hud.track_length_m = track.get_length() * 0.1
	if get_tree().current_scene == self:  # nástroje (snímky, testy) scénu vkládají jinam
		_start_flyover.call_deferred()

	_restart()


## Stáhne zlatého ducha rekordu z Hall of Fame; bez internetu nebo když rekord ducha nemá, zůstane jen vlastní duch.
func _load_rival(kind: String) -> void:
	RaceDb.fetch_ghost(track.track_id, kind, _set_rival)


## Duch soupeře (rekord tratě, v poháru vedoucí na trati).
func _set_rival(g: Dictionary) -> void:
	if not is_inside_tree() or g.is_empty():
		return
	_rival.set_frames(g["pos"], g["head"], g["prog"], g["stride"])
	race_hud.rival_name = g["name"]
	race_hud.rival_time = g["time"]
	_rival.show_frame(maxi(_rec_pos.size() - 1, 0))
	_refresh_target()


## Nastaví cíl další medaile: údaj v HUD a (pro bronz a stříbro) cílového ducha, tj. ducha rekordu
## zpomaleného tak, aby dojel právě v čase medaile. Pro zlato stačí sám duch rekordu.
func _refresh_target() -> void:
	if _challenge or _tournament or race_hud == null:
		return
	var nm := Progress.next_medal(track.track_id, _best_time)
	race_hud.target_medal = nm
	race_hud.medal_times = [Progress.medal_time(track.track_id, 1), Progress.medal_time(track.track_id, 2),
		Progress.medal_time(track.track_id, 3)]
	race_hud.target_time = Progress.medal_time(track.track_id, nm) if nm > 0 else 0.0
	_target.visible = false
	var rt := race_hud.rival_time
	if nm in [1, 2] and rt > 0.0 and race_hud.target_time > rt and not _rival.pos.is_empty():
		_target_k = race_hud.target_time / rt
		_target.set_frames(_rival.pos, _rival.heading, _rival.progress, _rival.stride)
		var c: Color = Progress.MEDAL_COLORS[nm]
		_target.set_color(Color(c, 0.16))
		_target.show_at(float(maxi(_rec_pos.size() - 1, 0)) / _target_k)
	else:
		_target.set_frames(PackedVector2Array(), PackedFloat32Array(), PackedFloat32Array())


## Modifikátor denní výzvy, který se dá nastavit předem (ostatní se projeví za jízdy).
func _apply_modifier() -> void:
	car.vehicle3d.grip_scale = 0.55 if _mod == "slippery" else 1.0


func _on_ghost_toggled(on: bool) -> void:
	_ghost_on = on
	_ghost.hidden_by_user = not on
	_rival.hidden_by_user = not on
	_target.hidden_by_user = not on
	GameSettings.ghost_on = on
	GameSettings.apply()


func _toggle_camera() -> void:
	GameSettings.cockpit = not GameSettings.cockpit
	GameSettings.apply()
	camera.apply_view()
	hud.set_camera_state(GameSettings.cockpit)


func _on_go_back() -> void:
	_pause.toggle()


## Nastavení změněné v pauze (duch) se projeví hned.
func _on_settings_changed() -> void:
	_ghost_on = GameSettings.ghost_on
	_ghost.hidden_by_user = not _ghost_on
	_rival.hidden_by_user = not _ghost_on
	_target.hidden_by_user = not _ghost_on
	hud.set_ghost_state(_ghost_on)
	_apply_quality()
	_apply_comic_style()


## Škála 3D rozlišení podle kvality (jen mobil; na PC vždy plné rozlišení).
func _apply_quality() -> void:
	if OS.has_feature("mobile"):
		get_viewport().scaling_3d_scale = minf([0.6, 0.75, 0.9][GameSettings.quality], _adapt_cap)


## Každé ~2 s změří průměrné FPS; pod ADAPT_FPS sníží škálu o 0,07 (nikdy ji nezvyšuje).
func _process(dt: float) -> void:
	if not OS.has_feature("mobile") or get_tree().paused:
		return
	if _adapt_warm > 0.0:
		_adapt_warm -= dt  # první sekundy po startu / načtení se neměří
		return
	_adapt_t += dt
	_adapt_frames += 1
	if _adapt_t < 2.0:
		return
	var fps := _adapt_frames / _adapt_t
	_adapt_t = 0.0
	_adapt_frames = 0
	var cur := get_viewport().scaling_3d_scale
	if fps < ADAPT_FPS and cur > ADAPT_MIN_SCALE + 0.001:
		_adapt_cap = maxf(cur - 0.07, ADAPT_MIN_SCALE)
		get_viewport().scaling_3d_scale = _adapt_cap


func _apply_comic_style() -> void:
	var sm := _comic.material as ShaderMaterial
	var st: Dictionary = GameSettings.FILM_STYLE
	var shader_path := "res://resources/grade_post.gdshader"
	if sm.shader == null or sm.shader.resource_path != shader_path:
		sm.shader = load(shader_path)
	var o := {"gmix": 0.0, "l_lo": 0.05, "l_hi": 0.95, "saturation": 1.0, "contrast": 1.0,
		"grain": 0.03, "vignette": 0.25}
	for k: String in o:
		sm.set_shader_parameter(k, st.get(k, o[k]))
	var ramp: Array = st["ramp"]
	for i in 5:
		sm.set_shader_parameter("c%d" % i, ramp[i])
	sm.set_shader_parameter("px_scale", maxf(1.0, get_viewport().get_visible_rect().size.y / 720.0))
	Comic3D.set_enabled(true, float(st.get("outline_px", 0.0)))


func _to_menu() -> void:
	get_tree().paused = false
	AudioManager.attach_car(null)
	AudioManager.set_ambience(false)
	get_tree().change_scene_to_file(MENU_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		_pause.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"camera") and _fly_t < 0.0:
		_toggle_camera()
		get_viewport().set_input_as_handled()


func _physics_process(dt: float) -> void:
	# Rodič se zpracuje před autem => reset proběhne před dalším krokem simulace.
	if _restart_pending or Input.is_action_just_pressed(&"restart"):
		_restart_pending = false
		if not _duel and not _cup:  # v zápase ani v poháru restart neexistuje
			_restart()
	if _finished:
		return

	if _fly_t >= 0.0:
		_update_flyover(dt)
		return
	if _countdown > 0.0:
		_countdown = maxf(_countdown - dt, 0.0)
		race_hud.countdown = _countdown
		var n := ceili(_countdown)
		view.start_lights(4 - n)
		if n < _last_beep:
			_last_beep = n
			AudioManager.sfx("go" if n == 0 else "beep")
		if _countdown == 0.0:
			view.start_lights(4, true)
			car.frozen = false
			car.input.enabled = true
			Progress.count_play(track.track_id)  # počítadlo her tratě (lokálně i na serveru)
		return

	_elapsed += dt
	_update_boost(dt)
	_update_slow(dt)
	_record_frame()

	var progress := car.get_track_sample().progress
	race_hud.elapsed = _elapsed
	race_hud.nitro = clampf(_nitro_time / BOOST_TIME, 0.0, 1.0)
	race_hud.distance_m = maxf(progress, 0.0) * 0.1
	view.car_model.boost = race_hud.nitro

	_check_sectors(progress)
	if progress >= track.get_length() - FINISH_EPS:
		_finish()


## Referenční časy hranic sektorů z ducha nejlepší jízdy (čas = index snímku × tik).
func _update_sector_refs() -> void:
	_sector_ref = PackedFloat32Array()
	var pr := _ghost.progress
	if pr.size() < 2 or _ghost.stride != 1:
		return
	var dt := 1.0 / Engine.physics_ticks_per_second
	var total := track.get_length()
	for k in range(1, SECTORS):
		var bound := total * k / SECTORS
		var t := -1.0
		for i in pr.size():
			if pr[i] >= bound:
				t = (i + 1) * dt
				for p in _ghost_pen:
					if p <= i:
						t += 1.0
				break
		_sector_ref.append(t)


## Průjezd hranicí sektoru: mezičas a rozdíl proti nejlepší jízdě.
func _check_sectors(progress: float) -> void:
	while _sector_next < SECTORS and progress >= track.get_length() * _sector_next / SECTORS:
		var idx := _sector_next
		_sector_next += 1
		var delta := NAN
		if idx - 1 < _sector_ref.size() and _sector_ref[idx - 1] > 0.0:
			delta = _elapsed - _sector_ref[idx - 1]
		race_hud.show_sector(idx, _elapsed, delta)
		AudioManager.sfx("sector", -4.0)


## Záznam jízdy (pro ducha) a přehrání ducha nejlepší jízdy ve stejném taktu.
func _record_frame() -> void:
	_rec_pos.append(car.state.position)
	_rec_head.append(car.state.heading)
	_rec_prog.append(car.get_track_sample().progress)
	_ghost.show_frame(_rec_pos.size() - 1)
	_rival.show_frame(_rec_pos.size() - 1)
	_target.show_at(float(_rec_pos.size() - 1) / _target_k)


## Cílová čára: čas se zastaví, a pokud je rekord tratě, uloží se jízda jako duch.
func _finish() -> void:
	_finished = true
	car.frozen = true
	AudioManager.engine_muted = true  # po cíli motor i smyk utichnou
	var t := _elapsed
	var new_record := t < _best_time and not _duel
	var prev_best := _best_time
	if new_record:
		_best_time = t
		_ghost.set_frames(_rec_pos, _rec_head, _rec_prog)
		_ghost_pen = _rec_pen.duplicate()
		_save_ghost()
		_update_sector_refs()
		AudioManager.sfx("record", -2.0)
	AudioManager.sfx("finish", 0.0 if new_record else -4.0)
	AudioManager.sfx("cheer", -6.0 if new_record else -12.0)
	if _duel:
		race_hud.duel_info = {"wait": true}
		Tournament.duel_submit(GameSettings.tournament_k, t,
			GhostCar3D.encode(_rec_pos, _rec_head, _rec_prog))
	else:
		race_hud.last_rank = _records.add(t, {"pos": _rec_pos, "head": _rec_head, "prog": _rec_prog})
	# Úspěchy: ujeté km, osobní rekord na týdenní trati, výrazné zlepšení proti vlastnímu rekordu.
	Achievements.add_distance_m(track.get_length() / 10.0)
	if new_record and not _challenge and not _tournament:
		if not Season.parse(track.track_id).is_empty():
			Achievements.add_count("records")
		if is_finite(prev_best) and prev_best - t > 2.0:
			Achievements.add_count("ghost")
	if _challenge:
		race_hud.reward = Progress.award_challenge(_records.challenge_result)
	elif _tournament:
		race_hud.reward = {}  # XP za turnaj až po jeho konci
	else:
		race_hud.reward = Progress.award_race(track.track_id, t, new_record, _clean and not _tournament)
		_refresh_target()
	if not race_hud.reward.is_empty():
		var nb: Array = race_hud.reward.get("badges", [])
		nb.append_array(Achievements.take_new())
		race_hud.reward["badges"] = nb
	race_hud.finish_time = t
	race_hud.best_time = _best_time
	race_hud.new_record = new_record
	race_hud.finished = true


## Po odeslání jízdy poháru: hlášení chyby na obrazovce v cíli.
func _on_cup_sent(error: String) -> void:
	race_hud.cup_error = error


## Po odeslání jízdy: stav zápasu pro obrazovku v cíli a tlačítko další jízdy.
func _refresh_duel_info() -> void:
	if not _duel or not _finished:
		return
	var m := Tournament.my_match()
	if m.is_empty():
		return
	var info := m.duplicate()
	info["can_next"] = m.get("next_k") != null
	info["ridden"] = GameSettings.tournament_k + 1
	race_hud.duel_info = info
	if not Tournament.last_reward.is_empty():
		race_hud.reward = Tournament.last_reward
		Tournament.last_reward = {}


## Další jízda v zápase: server zapíše její začátek (a trať), pak se načte závod znovu.
func _duel_next() -> void:
	if _cup:
		Tournament.cup_begin(get_tree(), track.track_id)
	else:
		Tournament.duel_begin(get_tree())


func _save_ghost() -> void:
	var f := FileAccess.open(_ghost_file, FileAccess.WRITE)
	if f == null:
		return
	f.store_var({"track": _record_key, "time": _best_time, "pos": _ghost.pos,
		"head": _ghost.heading, "prog": _ghost.progress, "pen": _ghost_pen})


func _load_ghost() -> void:
	if not FileAccess.file_exists(_ghost_file):
		return
	var f := FileAccess.open(_ghost_file, FileAccess.READ)
	if f == null:
		return
	var d: Variant = f.get_var()
	if d is Dictionary and d.has("pos") and d.has("time") and d.get("track", "") == _record_key:
		_best_time = d["time"]
		_ghost.set_frames(d["pos"], d["head"], d["prog"])
		_ghost_pen = d.get("pen", PackedInt32Array())


## Boost šipky: dotek středem trati spustí nitro (přidává tah vpřed).
func _update_boost(dt: float) -> void:
	if _mod == "no_nitro":
		_nitro_time = 0.0
		return
	var s := car.get_track_sample()
	var total := track.get_length()
	var on_asphalt := s.lateral_distance < track.half_width - track.curb_width + 10.0
	var lat := s.side * s.lateral_distance
	if on_asphalt:
		for bi in track.boost_offsets.size():
			var o: float = track.boost_offsets[bi]
			var d := absf(fposmod(s.progress - o + total * 0.5, total) - total * 0.5)
			if d < SplineTrack.BOOST_HALF_PX + 15.0 and absf(lat - track.boost_lat[bi]) < track.boost_half_w[bi] + 8.0:  # pás + náběh; úzké pásy jen v jejich pruhu
				if _nitro_time < BOOST_TIME * 0.5:
					AudioManager.sfx("boost", -4.0)
					Achievements.add_boost()
				_nitro_time = BOOST_TIME
	if _nitro_time > 0.0:
		_nitro_time = maxf(_nitro_time - dt, 0.0)
		# Konec nitra: tah plynule slábne, ať odpor nad max. rychlostí nesráží auto skokem („náraz“).
		var fade := smoothstep(0.0, BOOST_FADE, _nitro_time)
		car.boost_push(BOOST_ACCEL * (1.9 if _mod == "turbo" else 1.0) * fade, dt)


## Zpomalovače: kaluž/led = menší přilnavost, písek/štěrk = větší odpor. Změna se vyhlazuje, ať auto nenarazí na zeď.
func _update_slow(dt: float) -> void:
	var v3 := car.vehicle3d
	var kind := -1
	if not track.slow_offsets.is_empty():
		var s := car.get_track_sample()
		if s.lateral_distance < track.half_width + 10.0:
			kind = track.slow_at(s.progress, s.side * s.lateral_distance)
	var grip := 1.0
	var drag := 0.0
	if kind == SplineTrack.SLOW_SLICK:
		grip = 0.4
		drag = 0.15
	elif kind == SplineTrack.SLOW_ROUGH:
		grip = 0.75
		drag = 0.7
	v3.hazard_grip = move_toward(v3.hazard_grip, grip, dt * 6.0)
	v3.hazard_drag = move_toward(v3.hazard_drag, drag, dt * 3.0)
	if kind != _slow_kind:
		_slow_kind = kind
		if kind >= 0:  # najetí na skvrnu: zatřesení a zvuk
			camera.add_shake(0.35 if kind == SplineTrack.SLOW_ROUGH else 0.15)
			AudioManager.curb(0.9)
			Haptics.curb(0.8)


## Bod na ose trati v metrech (x, výška, z) pro dráhu kamery přeletu.
func _fly_point(o: float) -> Vector3:
	var oo := clampf(o, 0.0, track.get_length())
	var p := track.curve.sample_baked(oo) + track.global_position
	return Vector3(p.x * 0.1, track.get_height(oo) + track.bank_lift(oo), p.y * 0.1)


func _start_flyover() -> void:
	if _fly_t >= 0.0 or not is_inside_tree():
		return
	_fly_t = 0.0
	$HUD.visible = false
	_fly_layer = CanvasLayer.new()
	_fly_layer.layer = 5
	add_child(_fly_layer)
	var f := UiKit.number_font()
	var bar_top := ColorRect.new()
	bar_top.color = Color(0, 0, 0, 0.85)
	bar_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar_top.offset_bottom = 54
	bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_layer.add_child(bar_top)
	var bar_bot := ColorRect.new()
	bar_bot.color = Color(0, 0, 0, 0.85)
	bar_bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar_bot.offset_top = -54
	bar_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_layer.add_child(bar_bot)
	var nm := Label.new()
	nm.text = "%s  ·  %.1f km" % [String(TrackLayouts.info(track.track_id)["name"]).to_upper(), track.get_length() * 0.1 / 1000.0]
	nm.add_theme_font_override("font", f)
	nm.add_theme_font_size_override("font_size", 30)
	nm.add_theme_color_override("font_color", UiKit.NEON_CYAN)
	nm.set_anchors_preset(Control.PRESET_TOP_LEFT)
	nm.position = Vector2(28, 8)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_layer.add_child(nm)
	_fly_label = Label.new()
	_fly_label.text = "NÁHLED TRATĚ  ·  klepnutím přeskočíš"
	_fly_label.add_theme_font_override("font", f)
	_fly_label.add_theme_font_size_override("font_size", 22)
	_fly_label.add_theme_color_override("font_color", Color(0.85, 0.88, 1.0, 0.85))
	_fly_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_fly_label.position = Vector2(28, -42)
	_fly_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_layer.add_child(_fly_label)
	_fly_fade = ColorRect.new()
	_fly_fade.color = Color(0, 0, 0, 1)
	_fly_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fly_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_layer.add_child(_fly_fade)
	camera.manual = true
	_update_flyover(0.0)


func _update_flyover(dt: float) -> void:
	_fly_t += dt
	var u := clampf(_fly_t / FLY_TIME, 0.0, 1.0)
	var e := lerpf(u, smoothstep(0.0, 1.0, u), 0.6)
	var o := track.get_length() * e
	var h := 20.0 + 34.0 * sin(PI * u)
	var from := _fly_point(o - 320.0) + Vector3.UP * h
	var to := _fly_point(o + 700.0) + Vector3.UP * 1.0
	camera.fov = 72.0
	camera.look_at_from_position(from, to, Vector3.UP)
	# Zatmívačka: náběh na začátku, zhasnutí na konci.
	_fly_fade.color.a = maxf(1.0 - _fly_t / 0.6, smoothstep(0.9, 1.0, u))
	if u >= 1.0:
		_end_flyover()


func _end_flyover() -> void:
	if _fly_t < 0.0:
		return
	_fly_t = -1.0
	camera.manual = false
	camera.snap_to_target()
	$HUD.visible = true
	if _fly_layer != null:
		var l := _fly_layer
		_fly_layer = null
		var fade := _fly_fade
		fade.color.a = 1.0
		var tw := create_tween()
		tw.tween_property(fade, "color:a", 0.0, 0.5)
		tw.tween_callback(l.queue_free)


func _input(event: InputEvent) -> void:
	if _fly_t < 0.3:
		return
	if (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed) \
			or (event is InputEventKey and event.pressed and not event.echo):
		_end_flyover()
		get_viewport().set_input_as_handled()


func _restart() -> void:
	_end_flyover()
	var t0 := Time.get_ticks_usec()
	car.frozen = true
	AudioManager.engine_muted = false
	car.input.enabled = false
	_countdown = COUNTDOWN
	_last_beep = 4
	race_hud.countdown = COUNTDOWN
	view.start_lights(1)
	car.reset_to(track.get_start_transform())
	_elapsed = 0.0
	_finished = false
	_clean = true
	_sector_next = 1
	view.clear_tube_damage()
	race_hud.sector_t = 0.0
	_nitro_time = 0.0
	_slow_kind = -1
	car.vehicle3d.hazard_grip = 1.0
	car.vehicle3d.hazard_drag = 0.0
	_rec_pos = PackedVector2Array()
	_rec_head = PackedFloat32Array()
	_rec_prog = PackedFloat32Array()
	_rec_pen = PackedInt32Array()
	_ghost.show_frame(0)  # duch čeká na startu (pokud existuje)
	_rival.show_frame(0)
	_target.show_at(0.0)
	race_hud.reward = {}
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
	if duration < DRIFT_BOOST_MIN or _finished or _countdown > 0.0 or _mod == "no_nitro":
		return
	if _nitro_time <= 0.0:
		AudioManager.sfx("boost", -8.0, 1.25)
	_nitro_time = maxf(_nitro_time, clampf(duration * 0.7, 0.6, BOOST_TIME))
	Haptics.wall(120.0)  # krátké „kopnutí“


func _on_rumble(intensity: float) -> void:
	Haptics.curb(intensity)
	AudioManager.curb(intensity)
	camera.add_shake(0.08 * intensity)


## Modifikátor „Čistá jízda“: každý náraz přidá k času sekundu (nejvýš jednou za 0,7 s).
func _add_penalty(impact_speed: float) -> void:
	var now := Time.get_ticks_msec()
	if _mod != "clean" or _finished or _countdown > 0.0 or impact_speed < 120.0 or now - _last_pen_ms < 700:
		return
	_last_pen_ms = now
	_elapsed += 1.0
	_rec_pen.append(_rec_pos.size())
	race_hud.add_penalty(1.0)


func _on_wall_hit(impact_speed: float) -> void:
	if impact_speed >= 80.0:
		_clean = false
	_add_penalty(impact_speed)
	Haptics.wall(impact_speed)
	AudioManager.wall_hit(impact_speed)
	camera.add_shake(clampf(impact_speed / 500.0, 0.2, 1.0))
	if view.car_model != null and impact_speed >= 80.0:
		view.car_model.spark_burst(impact_speed)
	# Silný náraz na podmořské trati: praskne sklo tubusu (max. jednou za 0,8 s).
	var now := Time.get_ticks_msec()
	if impact_speed >= 300.0 and now - _last_crack_ms > 800 and view.car_model != null:
		_last_crack_ms = now
		view.tube_damage(view.car_model.global_position, impact_speed)
		if TrackLayouts.info(track.track_id).get("theme", "") == "sea":
			AudioManager.glass_creak(impact_speed)
