extends Node
## Zvuk hry: hudba (menu / závod), zvuky formule (motor podle rychlosti, smyk, nárazy,
## obrubníky, odpočet, nitro, cíl) a UI. Vzorky jsou v res://audio (viz tools/gen_audio.py).
## Hlasitosti řeší sběrnice Music a SFX (zakládá GameSettings).
##
## Motor: simulace 6 převodů – otáčky stoupají v rámci převodu a po řazení klesnou.
## Zvuk = 4 smyčky (engine_0..3) pro různé otáčky, mezi nimi se plynule prolíná
## (rovnoměrný výkon) a každá se doladí pitch_scale; barva se tak mění s otáčkami.

const SFX_VOICES := 8
const GEARS := 6
const AUDIO_DIR := "res://audio/"
## Hudba (OGG ze Suna, tools/suno_music/make_loops.py): od kolika sekund se smyčka opakuje.
const MUSIC_LOOP_FROM := {"music_menu": 57.516, "music_race": 17.369}
## Otáčky (ot/min), pro které jsou nahrány vrstvy motoru (gen_audio.py: počet zážehů × 20).
const ENGINE_LAYER_RPM := [4560.0, 6960.0, 9960.0, 13560.0]
const ENGINE_RPM_MIN := 3800.0  # volnoběh / nejnižší otáčky
const ENGINE_RPM_MAX := 13800.0

var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer  # druhý přehrávač pro crossfade
var _music_cur := ""
var _sfx: Array[AudioStreamPlayer] = []
var _sfx_next := 0
var _streams := {}
var _engine: Array[AudioStreamPlayer] = []
var _skid: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _amb: AudioStreamPlayer  # ambient podmoří (jen na tratích s theme "sea")
var _amb_on := false
var _car: Car
var _rpm := 0.0
var _gear := 0
var _prev_speed := 0.0
var _acc_s := 0.0  # vyhlazené zrychlení (−1 brzdí … 1 zrychluje)
var _load := 1.0  # zátěž motoru 0.55–1
var _nitro_v := 0.0  # 0–1, jede se nad max. rychlostí (nitro)
var _t := 0.0
var _skid_vol := 0.0
var _engine_on := false
## Po dojetí do cíle (a mimo závod) motor i smyk ztichnou.
var engine_muted := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in ["engine_0", "engine_1", "engine_2", "engine_3",
			"skid", "wall_hit", "curb", "beep",
			"go", "boost", "finish", "click", "metal_hit", "shift", "wind", "cheer",
			"sea_hum", "glass_creak", "sector", "record"]:
		var s := load(AUDIO_DIR + n + ".wav") as AudioStreamWAV
		if s == null:
			push_warning("Chybí zvuk %s" % n)
			continue
		_streams[n] = s
	# Smyčky: hudba, motor a smyk.
	for n in ["engine_0", "engine_1", "engine_2", "engine_3",
			"skid", "wind", "sea_hum"]:
		_make_loop(n)
	for n: String in MUSIC_LOOP_FROM:
		var m := load(AUDIO_DIR + n + ".ogg") as AudioStreamOggVorbis
		if m == null:
			push_warning("Chybí hudba %s" % n)
			continue
		m.loop = true
		m.loop_offset = MUSIC_LOOP_FROM[n]
		_streams[n] = m

	_music_a = _player(GameSettings.BUS_MUSIC)
	_music_b = _player(GameSettings.BUS_MUSIC)
	for i in SFX_VOICES:
		_sfx.append(_player(GameSettings.BUS_SFX))
	for i in ENGINE_LAYER_RPM.size():
		var ep := _player(GameSettings.BUS_SFX)
		ep.stream = _streams.get("engine_%d" % i)
		_engine.append(ep)
	_skid = _player(GameSettings.BUS_SFX)
	_skid.stream = _streams.get("skid")
	_wind = _player(GameSettings.BUS_SFX)
	_wind.stream = _streams.get("wind")
	_amb = _player(GameSettings.BUS_SFX)
	_amb.stream = _streams.get("sea_hum")
	_amb.volume_db = -14.0


func _player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _make_loop(n: String) -> void:
	var s := _streams.get(n) as AudioStreamWAV
	if s == null:
		return
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	# Délka ve vzorcích (import může WAV komprimovat, proto ne podle velikosti dat).
	s.loop_end = roundi(s.get_length() * s.mix_rate)


# --- Hudba -----------------------------------------------------------------
## Přepne hudbu ("menu" / "race" / "" = ticho) s krátkým prolnutím.
func play_music(kind: String) -> void:
	if kind == _music_cur:
		return
	_music_cur = kind
	var stream: AudioStream = _streams.get("music_" + kind) if kind != "" else null
	# Starý přehrávač (a) doznívá, nový (b) nabíhá; poté se role prohodí.
	var old := _music_a
	var nw := _music_b
	_music_a = nw
	_music_b = old
	var tw := create_tween().set_parallel(true)
	if old.playing:
		tw.tween_property(old, "volume_db", -40.0, 0.8)
		tw.chain().tween_callback(old.stop)
	if stream != null:
		nw.stream = stream
		nw.volume_db = -40.0
		nw.play()
		tw.tween_property(nw, "volume_db", 0.0, 0.8)


# --- Jednorázové zvuky ------------------------------------------------------
func sfx(name: String, volume_db := 0.0, pitch := 1.0) -> void:
	var s: AudioStream = _streams.get(name)
	if s == null:
		return
	var p := _sfx[_sfx_next]
	_sfx_next = (_sfx_next + 1) % SFX_VOICES
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func click() -> void:
	sfx("click", -4.0)


func wall_hit(impact_speed: float) -> void:
	var k := clampf(impact_speed / 500.0, 0.2, 1.0)
	sfx("wall_hit", linear_to_db(k), randf_range(0.9, 1.1))


func metal_hit(impact_speed: float) -> void:
	var k := clampf(impact_speed / 500.0, 0.3, 1.0)
	sfx("metal_hit", linear_to_db(k), randf_range(0.9, 1.1))


## Zapne/vypne podmořský hukot (volá závodní scéna podle tématu tratě).
func set_ambience(on: bool) -> void:
	_amb_on = on
	if on and not _amb.playing:
		_amb.play()
	elif not on:
		_amb.stop()


## Prasknutí skla tubusu při silném nárazu (jen podmoří).
func glass_creak(impact_speed: float) -> void:
	sfx("glass_creak", linear_to_db(clampf(impact_speed / 450.0, 0.3, 1.0)) - 4.0, randf_range(0.9, 1.1))


func curb(intensity: float) -> void:
	sfx("curb", linear_to_db(clampf(0.25 + intensity * 0.6, 0.0, 1.0)) - 6.0, randf_range(0.85, 1.15))


# --- Motor a smyk -------------------------------------------------------------
## Zapne zvuk motoru pro dané auto (volá závodní scéna), `null` vypne.
func attach_car(c: Car) -> void:
	_car = c
	engine_muted = false
	_engine_on = c != null
	if _engine_on:
		_rpm = 0.0
		_gear = 0
		for ep in _engine:
			if not ep.playing:
				ep.play()
		if not _skid.playing:
			_skid.play()
		_skid.volume_db = -80.0
		_wind.volume_db = -80.0
		_wind.play()
	else:
		for ep in _engine:
			ep.stop()
		_skid.stop()
		_wind.stop()
		_amb.stop()


## Nastaví hlasitost a výšku vrstev motoru pro dané otáčky: dvě sousední vrstvy
## se prolínají (rovnoměrný výkon), ostatní jsou ticho.
func _update_engine_layers(real_rpm: float, paused: bool) -> void:
	var n := ENGINE_LAYER_RPM.size()
	var w: Array[float] = []
	w.resize(n)
	w.fill(0.0)
	if real_rpm <= ENGINE_LAYER_RPM[0]:
		w[0] = 1.0
	elif real_rpm >= ENGINE_LAYER_RPM[n - 1]:
		w[n - 1] = 1.0
	else:
		for i in n - 1:
			var a: float = ENGINE_LAYER_RPM[i]
			var b: float = ENGINE_LAYER_RPM[i + 1]
			if real_rpm >= a and real_rpm <= b:
				var t := (log(real_rpm) - log(a)) / (log(b) - log(a))
				w[i] = cos(t * PI * 0.5)
				w[i + 1] = sin(t * PI * 0.5)
				break
	# Hlasitost: zátěž + pomalé „dýchání“, nitro je o něco hlasitější.
	var breathe := 1.0 + 0.10 * sin(_t * 1.9) + 0.06 * sin(_t * 4.3 + 2.0)
	var loud := (0.5 + 0.4 * _rpm) * (0.6 + 0.4 * _load) * breathe * (1.0 + 0.2 * _nitro_v)
	for i in n:
		var ep := _engine[i]
		ep.pitch_scale = real_rpm / float(ENGINE_LAYER_RPM[i])
		ep.volume_db = -80.0 if (paused or w[i] < 0.01) else linear_to_db(loud * w[i]) - 7.0


func _process(dt: float) -> void:
	if not _engine_on or _car == null:
		return
	var paused := get_tree().paused or engine_muted
	# Před startem (auto stojí, ovládání ještě vypnuté) je motor úplně ticho; ozve se až po zelené.
	if _car.frozen and not _car.input.enabled:
		paused = true
	if _amb_on:
		_amb.volume_db = -80.0 if get_tree().paused else -14.0
	var st := _car.state
	var ratio := clampf(st.speed / _car.tuning.max_speed, 0.0, 1.3)
	# Převod podle rychlosti; otáčky = pozice v rámci převodu (po řazení skok dolů).
	var g := clampi(int(ratio * GEARS * 0.83), 0, GEARS - 1)
	var lo := float(g) / (GEARS * 0.83)
	var hi := float(g + 1) / (GEARS * 0.83)
	var in_gear := clampf((ratio - lo) / (hi - lo), 0.0, 1.0)
	var target := 0.18 + 0.82 * in_gear if st.speed > 8.0 else 0.0
	if _car.frozen and not _car.input.enabled:
		target = 0.05 + 0.04 * sin(Time.get_ticks_msec() * 0.01)  # volnoběh na startu
	# Zátěž motoru: zrychlení z rozdílu rychlosti (vyhlazené). Při uvolnění plynu / brzdění
	# otáčky klesnou a motor ztichne, takže se zvuk nelepí na jednu výšku.
	var acc := (st.speed - _prev_speed) / maxf(dt, 0.0001)
	_prev_speed = st.speed
	_acc_s = lerpf(_acc_s, clampf(acc / 250.0, -1.0, 1.0), 1.0 - exp(-4.0 * dt))
	var lift := clampf(-_acc_s, 0.0, 1.0)
	var nitro := clampf((ratio - 1.0) / 0.12, 0.0, 1.0)
	_load = lerpf(_load, 1.0 - 0.45 * lift, 1.0 - exp(-5.0 * dt))
	_nitro_v = lerpf(_nitro_v, nitro, 1.0 - exp(-6.0 * dt))
	target = clampf(target - 0.22 * lift, 0.0, 1.0)
	_rpm = lerpf(_rpm, target, 1.0 - exp(-(10.0 if g == _gear else 22.0) * dt))
	if g > _gear and st.speed > 100.0 and not paused:
		sfx("shift", -14.0, randf_range(0.95, 1.1))
	_gear = g
	_wind.volume_db = -80.0 if paused else linear_to_db(clampf(ratio * ratio, 0.0, 1.0) + 0.001) - 12.0
	_wind.pitch_scale = 0.8 + 0.5 * ratio
	var real_rpm := lerpf(ENGINE_RPM_MIN, ENGINE_RPM_MAX, _rpm) * (0.92 if _amb_on else 1.0)  # pod vodou o něco hlouběji
	# Pomalé kolísání otáček (několik nesouměrných vln), nejvíc při vysokých otáčkách,
	# kde by jinak motor držel jeden tón; nitro přidá výšku.
	_t += dt
	var wob := sin(_t * 2.3) * 0.020 + sin(_t * 5.1 + 1.7) * 0.012 + sin(_t * 0.7 + 0.4) * 0.025
	real_rpm *= 1.0 + wob * (0.5 + 0.8 * _rpm) * (0.4 + 0.6 * _load) + 0.04 * _nitro_v
	_update_engine_layers(real_rpm, paused)
	# Smyk: hlasitost podle míry skluzu, jen při pohybu.
	var want := 0.0
	if st.is_sliding and st.speed > 150.0 and not _car.frozen:
		want = clampf(st.speed / _car.tuning.max_speed, 0.3, 1.0)
	if _car.is_off_track:
		want = maxf(want, clampf(st.speed / _car.tuning.max_speed, 0.0, 1.0) * 0.5)
	_skid_vol = lerpf(_skid_vol, want, 1.0 - exp(-12.0 * dt))
	_skid.volume_db = -80.0 if (paused or _skid_vol < 0.02) else linear_to_db(_skid_vol) - 9.0
	_skid.pitch_scale = 0.8 + 0.4 * ratio
