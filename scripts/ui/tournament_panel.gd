class_name TournamentPanel
extends PanelContainer
## Turnaje: seznam mých turnajů + připojení kódem, založení nového a detail (trati k odjetí,
## tabulka „každý s každým“ a matice výsledků dvojic). Data drží autoload Tournament.

signal back_pressed

const MEDALS := [Color("ffd24a"), Color("c9d2dc"), Color("d98b4a")]
const DAYS := [3, 7, 14]
const ROUND_DAYS := [1, 2, 3]

var _box: VBoxContainer
var _status: Label
var _invite_open := false
var _invite_sel: Dictionary = {}
var _confirm_start := false
var _confirm_cancel := false
var _show_pending := false
var _mode := "list"
var _code_edit: LineEdit
var _name_edit: LineEdit
var _players := 8
var _days_i := 1
var _show_matrix := false
## Formát nového turnaje: "duel" = zápasy každý s každým po 5 jízdách, "league" = časovka.
var _format := "duel"
var _round_i := 1
var _show_schedule := false


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style())
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	add_child(outer)
	var hdr := UiKit.page_header("TURNAJ", _on_back)
	outer.add_child(hdr)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	_box.custom_minimum_size = Vector2(620, 0)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Formulář (osm tratí) se do obrazovky nevejde: obsah jde posouvat.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Panel má na stránce celou obrazovku (main_menu._layout), posuvník zabere zbytek výšky.
	scroll.custom_minimum_size = Vector2(640, 200)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)
	outer.add_child(scroll)
	_status = UiKit.label("", 17, UiKit.ORANGE, HORIZONTAL_ALIGNMENT_RIGHT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	hdr.add_child(_status)
	hdr.move_child(_status, 1)
	Tournament.updated.connect(_on_updated)
	Tournament.mine_updated.connect(func() -> void:
		if _mode == "list":
			_rebuild())
	Tournament.failed.connect(func(m: String) -> void: _status.text = m)
	Tournament.xp_gained.connect(func(m: String) -> void: _status.text = m)
	Friends.message.connect(func(m: String) -> void: _status.text = m)
	Friends.updated.connect(func() -> void:
		if _mode == "list" and is_visible_in_tree():
			_rebuild())
	Achievements.changed.connect(func() -> void:
		if _mode == "list" and is_visible_in_tree():
			_rebuild())
	# Automatické obnovování, dokud je panel vidět (nové pozvánky, noví hráči v lobby, jízdy soupeře).
	var poll := Timer.new()
	poll.wait_time = 8.0
	poll.timeout.connect(_poll)
	add_child(poll)
	poll.start()
	_rebuild()


## Menu stránku otevře: s rozjetým turnajem (návrat ze závodu) rovnou jeho detail.
func open(id := "") -> void:
	_status.text = ""
	if id != "":
		_mode = "detail"
		Tournament.fetch(id)
	else:
		_mode = "list"
		Tournament.fetch_mine()
		Achievements.fetch_tournament()
	_rebuild()


func _poll() -> void:
	if not is_visible_in_tree() or not Account.logged_in():
		return
	if _mode == "detail":
		if str(Tournament.current.get("id", "")) != "":
			Tournament.fetch(str(Tournament.current["id"]), true)
	elif _mode == "list":
		Tournament.fetch_mine()
		Friends.refresh()


func _on_back() -> void:
	_confirm_cancel = false
	if _mode == "list":
		back_pressed.emit()
	else:
		_status.text = ""
		_mode = "list"
		Tournament.fetch_mine()
		_rebuild()


func _on_updated() -> void:
	_status.text = ""
	if _mode in ["create", "list"]:
		_mode = "detail"
	_rebuild()


func _clear() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()


func _rebuild() -> void:
	_clear()
	if not Account.logged_in():
		var l := UiKit.label("Turnaje potřebují účet.\nPřihlas se přes Google v Nastavení.", 22, UiKit.DIM,
			HORIZONTAL_ALIGNMENT_CENTER)
		l.custom_minimum_size = Vector2(0, 140)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_box.add_child(l)
		var login := UiKit.menu_button("Přihlásit se přes Google", 22, Vector2(0, 54))
		login.pressed.connect(func() -> void: Account.login())
		_box.add_child(login)
		return
	match _mode:
		"create": _build_create()
		"detail":
			_build_detail()
			_add_cancel()
		_: _build_list()


## Dva sloupce v obsahu stránky (obsah se vejde bez posouvání).
func _cols() -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var l := VBoxContainer.new()
	l.add_theme_constant_override("separation", 8)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(300, 0)
	var r := VBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.custom_minimum_size = Vector2(300, 0)
	row.add_child(l)
	row.add_child(r)
	_box.add_child(row)
	return [l, r]


# ---------------------------------------------------------------- seznam

func _build_list() -> void:
	var cols := _cols()
	var L: VBoxContainer = cols[0]
	var R: VBoxContainer = cols[1]
	L.add_child(UiKit.label("Soukromý turnaj s kamarády: každý odjede svůj čas na každé trati, tabulka se spočítá sama.",
		17, UiKit.DIM))
	(L.get_child(0) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "KÓD TURNAJE"
	_code_edit.max_length = 6
	_code_edit.custom_minimum_size = Vector2(220, 48)
	_code_edit.add_theme_font_size_override("font_size", 24)
	join_row.add_child(_code_edit)
	var join := UiKit.menu_button("PŘIPOJIT SE", 22, Vector2(0, 48), true)
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join.pressed.connect(func() -> void:
		var c := _code_edit.text.strip_edges().to_upper()
		if c.length() == 6:
			_status.text = "Připojuji…"
			Tournament.join(c))
	join_row.add_child(join)
	L.add_child(join_row)
	if not Friends.invites.is_empty():
		L.add_child(UiKit.label("POZVÁNKY DO TURNAJŮ", 20, UiKit.ACCENT))
		for inv: Dictionary in Friends.invites:
			L.add_child(_invite_row(inv))
	var create := UiKit.menu_button("+  NOVÝ TURNAJ", 22, Vector2(0, 52))
	create.pressed.connect(func() -> void:
		_mode = "create"
		_status.text = ""
		_rebuild())
	L.add_child(create)
	L.add_child(_stats_card())
	var active: Array = []
	var ended: Array = []
	for m: Dictionary in Tournament.mine:
		(ended if m.get("finished", false) else active).append(m)
	# Ukončené: od naposledy skončených.
	ended.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("end_ts", 0)) > int(b.get("end_ts", 0)))
	# Seznam turnajů je vpravo; kdyby jich bylo víc, než se vejde, posouvá se jen on.
	R.add_child(UiKit.label("MOJE TURNAJE  (%d)" % Tournament.mine.size(), 20, UiKit.ACCENT))
	var sc := ScrollContainer.new()
	sc.set_meta("allow_scroll", true)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size = Vector2(0, 200)
	R.add_child(sc)
	R.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	if active.is_empty():
		list.add_child(UiKit.label("Žádný rozehraný turnaj.", 18, UiKit.DIM))
	for m: Dictionary in active:
		var left := int(m.get("end_ts", 0)) - int(Time.get_unix_time_from_system())
		var tag := "zápasy" if str(m.get("kind", "")) == "duel" else "časovka"
		if str(m.get("kind", "")) == "duel" and str(m.get("status", "")) == "open":
			tag = "lobby"
		var b := UiKit.menu_button("%s   ·   %s   ·   %d hráčů   ·   %s" % [str(m["name"]), tag,
			int(m.get("players", 0)), Tournament.left_text(left)], 18, Vector2(0, 46))
		b.clip_text = true
		b.pressed.connect(func() -> void:
			_mode = "detail"
			Tournament.fetch(str(m["id"]))
			_rebuild())
		list.add_child(b)
	if not ended.is_empty():
		list.add_child(UiKit.label("UKONČENÉ", 20, UiKit.ACCENT))
	for m: Dictionary in ended:
		var rank: Variant = m.get("rank")
		var res := "%d. místo z %d" % [int(rank), int(m.get("players", 0))] if rank != null else "nerozehrán"
		var date := Time.get_datetime_dict_from_unix_time(int(m.get("end_ts", 0)))
		var eb := UiKit.menu_button("%s   ·   %s   ·   skončil %d. %d." % [str(m["name"]), res, int(date["day"]), int(date["month"])],
			18, Vector2(0, 44))
		eb.clip_text = true
		if rank != null and int(rank) <= 3:
			eb.add_theme_color_override("font_color", MEDALS[int(rank) - 1])
		eb.pressed.connect(func() -> void:
			_mode = "detail"
			Tournament.fetch(str(m["id"]))
			_rebuild())
		list.add_child(eb)


## Statistiky z dohraných turnajů zápasů (server: `Achievements.tour`).
func _stats_card() -> Control:
	var t: Dictionary = Achievements.tour
	var played := int(t.get("played", 0))
	var won := int(t.get("won", 0))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.hud_box(UiKit.NEON_MAGENTA, Color(0.08, 0.1, 0.16, 0.94), 12,
		UiKit.CUT_TL | UiKit.CUT_BR, 0.3))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)
	v.add_child(UiKit.label("MOJE STATISTIKY TURNAJŮ", 18, UiKit.ACCENT))
	if played == 0:
		v.add_child(UiKit.label("Zatím žádný dohraný turnaj.", 17, UiKit.DIM))
		return card
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 0)
	var items: Array = [
		["Odehráno", str(played)], ["Vítězství", str(won)],
		["Úspěšnost", "%d %%" % roundi(100.0 * won / played)], ["Na bedně", str(int(t.get("podiums", 0)))],
		["Zápasy V-R-P", "%d-%d-%d" % [int(t.get("mw", 0)), int(t.get("md", 0)), int(t.get("ml", 0))]],
		["Jízdy", "%d:%d" % [int(t.get("rw", 0)), int(t.get("rl", 0))]],
		["Neporažený", str(int(t.get("unbeaten", 0)))], ["Obrat 0:2", str(int(t.get("comeback", 0)))],
	]
	for it: Array in items:
		g.add_child(UiKit.label(str(it[0]), 15, UiKit.DIM))
		g.add_child(UiKit.label(str(it[1]), 18, UiKit.TEXT, HORIZONTAL_ALIGNMENT_RIGHT))
	v.add_child(g)
	return card


# ---------------------------------------------------------------- založení

func _invite_row(inv: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var n := UiKit.label("%s  ·  od %s" % [str(inv["tname"]), str(inv["from_name"])], 19, UiKit.TEXT)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(n)
	var yes := UiKit.menu_button("PŘIPOJIT", 16, Vector2(110, 44), true)
	yes.pressed.connect(func() -> void:
		Friends.respond_invite(str(inv["tid"]), true, func(tid: String) -> void:
			if tid != "":
				_mode = "detail"
				Tournament.fetch(tid)
				_rebuild()))
	row.add_child(yes)
	var no := UiKit.menu_button("ODMÍTNOUT", 16, Vector2(110, 44))
	no.pressed.connect(func() -> void: Friends.respond_invite(str(inv["tid"]), false, func(_t: String) -> void: pass))
	row.add_child(no)
	return row


## Náhodné procedurální tratě (id `w<sezóna>_<0–6>` ze sezón 1–400). Trať je jen předpis
## (seed), nic se neukládá, takže po turnaji není co mazat; v turnaji zůstanou jen časy.
func _random_tracks(count: int) -> Array:
	var out: Array = []
	while out.size() < count:
		var id := Season.track_id(randi_range(1, 400), randi() % Season.TRACKS)
		if not out.has(id):
			out.append(id)
	return out


## Zápasy: jedna trať na kolo (kol je n−1, u lichého počtu n); časovka: trať na hráče.
func _track_count() -> int:
	if _format == "duel":
		return _players if _players % 2 == 1 else _players - 1
	return _players


func _build_create() -> void:
	var cols := _cols()
	var L: VBoxContainer = cols[0]
	var R: VBoxContainer = cols[1]
	var fmt := UiKit.menu_button("", 20, Vector2(0, 50))
	var ftext := func() -> void:
		fmt.text = "Formát:  ZÁPASY DO 3 VÝHER" if _format == "duel" else "Formát:  ČASOVKA (body z časů)"
	ftext.call()
	fmt.pressed.connect(func() -> void:
		_format = "league" if _format == "duel" else "duel"
		_rebuild())
	L.add_child(fmt)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Název turnaje"
	_name_edit.max_length = 24
	_name_edit.custom_minimum_size = Vector2(0, 48)
	_name_edit.add_theme_font_size_override("font_size", 22)
	L.add_child(_name_edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var minus := UiKit.menu_button("–", 24, Vector2(56, 46))
	var plus := UiKit.menu_button("+", 24, Vector2(56, 46))
	var pl := UiKit.label("", 22, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	pl.custom_minimum_size = Vector2(190, 0)
	pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var upd := func() -> void: pl.text = "%d hráčů" % _players
	minus.pressed.connect(func() -> void:
		_players = maxi(_players - 1, 2)
		upd.call())
	plus.pressed.connect(func() -> void:
		_players = mini(_players + 1, 16)
		upd.call())
	upd.call()
	row.add_child(minus)
	row.add_child(pl)
	row.add_child(plus)
	L.add_child(row)
	var days := UiKit.menu_button("", 20, Vector2(0, 46))
	var dtext := func() -> void:
		if _format == "duel":
			days.text = "Jedno kolo trvá %d %s" % [ROUND_DAYS[_round_i], "den" if ROUND_DAYS[_round_i] == 1 else "dny"]
		else:
			days.text = "Jezdí se %d dní" % DAYS[_days_i]
	dtext.call()
	days.pressed.connect(func() -> void:
		if _format == "duel":
			_round_i = (_round_i + 1) % ROUND_DAYS.size()
		else:
			_days_i = (_days_i + 1) % DAYS.size()
		dtext.call())
	R.add_child(days)
	var note := UiKit.label("Tratě se vygenerují náhodně (jedna na každé kolo; zápas = 5 jízd na jedné trati).", 18, UiKit.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(360, 0)
	R.add_child(note)
	var go := UiKit.menu_button("VYTVOŘIT", 24, Vector2(0, 56), true)
	go.pressed.connect(func() -> void:
		var tracks := _random_tracks(_track_count())
		_status.text = "Zakládám…"
		if _format == "duel":
			Tournament.create_duel(_name_edit.text.strip_edges(), tracks, _players, ROUND_DAYS[_round_i])
		else:
			Tournament.create(_name_edit.text.strip_edges(), tracks, _players, DAYS[_days_i]))
	R.add_child(go)


# ---------------------------------------------------------------- detail

## Zakladatel může neskončený turnaj zrušit (s potvrzením); smaže se všem hráčům.
func _add_cancel() -> void:
	var d := Tournament.current
	if d.is_empty() or d.get("closed", false) or d.get("finished", false) or str(d.get("owner_id", "")) != str(d.get("me", "")):
		return
	var b := UiKit.button("ZRUŠIT TURNAJ" if not _confirm_cancel else "ANO, ZRUŠIT NAVŽDY", 18, Vector2(0, 42))
	if _confirm_cancel:
		b.add_theme_color_override("font_color", Color(1.0, 0.4, 0.35))
	b.pressed.connect(func() -> void:
		if not _confirm_cancel:
			_confirm_cancel = true
			_status.text = "Turnaj se smaže všem hráčům. Potvrď ještě jednou."
			_rebuild()
			return
		_confirm_cancel = false
		Tournament.cancel(str(d["id"]), func(ok: bool, msg: String) -> void:
			if ok:
				_status.text = "Turnaj zrušen."
				_mode = "list"
				Tournament.fetch_mine()
				_rebuild()
			else:
				_status.text = msg))
	_box.add_child(b)


func _build_detail() -> void:
	var d := Tournament.current
	if d.is_empty():
		_box.add_child(UiKit.label("Načítám…", 22, UiKit.DIM))
		return
	if str(d.get("kind", "league")) == "duel":
		_build_duel(d)
		return
	var tracks: Array = d.get("tracks", [])
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	head.add_child(UiKit.label(str(d.get("name", "")), 26, UiKit.TEXT))
	head.add_child(_code_button(str(d.get("id", ""))))
	_box.add_child(head)
	var rows: Array = d.get("rows", [])
	_box.add_child(UiKit.label("%d / %d hráčů   ·   %s" % [rows.size(), int(d.get("max_players", 0)),
		"skončil" if d.get("closed", false) else "zbývá %s" % Tournament.left_text(Tournament.seconds_left())],
		17, UiKit.DIM))
	if d.get("joined", false) and not d.get("closed", false):
		_box.add_child(_invite_section({"id": d.get("id", ""), "players": rows}))
	if not d.get("joined", false):
		var join := UiKit.menu_button("PŘIPOJIT SE", 24, Vector2(0, 54), true)
		join.pressed.connect(func() -> void: Tournament.join(str(d["id"])))
		_box.add_child(join)
	else:
		var me := Tournament.my_row()
		var tr := HBoxContainer.new()
		tr.add_theme_constant_override("separation", 8)
		for k in tracks:
			var tid := str(k)
			var mine: Variant = (me.get("times", {}) as Dictionary).get(tid)
			var tb := UiKit.menu_button("%s\n%s" % [str(TrackLayouts.info(tid)["name"]).to_upper(),
				_fmt(float(mine)) if mine != null else "odjeď"], 17, Vector2(0, 62), mine == null)
			tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tb.disabled = bool(d.get("closed", false))
			tb.pressed.connect(func() -> void: Tournament.start_race(get_tree(), tid))
			tr.add_child(tb)
		_box.add_child(tr)
	_box.add_child(UiKit.label("TABULKA", 20, UiKit.ACCENT))
	_box.add_child(_table(rows, tracks))
	var toggle := UiKit.button("Matice výsledků dvojic" if not _show_matrix else "Skrýt matici", 18, Vector2(0, 40))
	toggle.pressed.connect(func() -> void:
		_show_matrix = not _show_matrix
		_rebuild())
	_box.add_child(toggle)
	if _show_matrix:
		_box.add_child(_matrix(rows, d.get("matrix", {})))


func _table(rows: Array, tracks: Array) -> Control:
	var g := GridContainer.new()
	g.columns = 5 + tracks.size()
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 3)
	var heads: Array = ["#", "", "PILOT", "BODY", "V-R-P"]
	for k in tracks:
		heads.append(str(TrackLayouts.info(str(k))["name"]).get_slice(" ", 0).to_upper())
	for h: String in heads:
		g.add_child(UiKit.label(h, 15, UiKit.DIM))
	for i in rows.size():
		var r: Dictionary = rows[i]
		var col: Color = MEDALS[i] if i < 3 else UiKit.TEXT
		if str(r.get("id", "")) == str(Tournament.current.get("me", "")):
			col = UiKit.ORANGE
		g.add_child(UiKit.label("%d." % (i + 1), 20, col, HORIZONTAL_ALIGNMENT_RIGHT))
		var sw := ColorRect.new()
		sw.color = Color.html("#" + str(r.get("color", "e10600")))
		sw.custom_minimum_size = Vector2(14, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		g.add_child(sw)
		var n := UiKit.label(str(r["name"]), 20, col)
		n.custom_minimum_size = Vector2(150, 0)
		n.clip_text = true
		g.add_child(n)
		g.add_child(UiKit.label(str(int(r.get("points", 0))), 20, col, HORIZONTAL_ALIGNMENT_CENTER))
		g.add_child(UiKit.label("%d-%d-%d" % [int(r.get("w", 0)), int(r.get("d", 0)), int(r.get("l", 0))], 18, col))
		for k in tracks:
			var t: Variant = (r.get("times", {}) as Dictionary).get(str(k))
			g.add_child(UiKit.label(_fmt(float(t)) if t != null else "–", 17, Color(col, 0.85)))
	return g


func _matrix(rows: Array, matrix: Dictionary) -> Control:
	var g := GridContainer.new()
	g.columns = rows.size() + 1
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 2)
	g.add_child(Control.new())
	for r: Dictionary in rows:
		g.add_child(UiKit.label(str(r["name"]).left(3).to_upper(), 14, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	for a: Dictionary in rows:
		g.add_child(UiKit.label(str(a["name"]).left(8), 15, UiKit.TEXT))
		for b: Dictionary in rows:
			var res: Variant = (matrix.get(str(a["id"]), {}) as Dictionary).get(str(b["id"]))
			var txt := "·" if str(a["id"]) == str(b["id"]) or res == null else str(res)
			var c := UiKit.DIM
			if txt == "W":
				c = Color(0.4, 1.0, 0.55)
			elif txt == "L":
				c = Color(1.0, 0.4, 0.35)
			elif txt == "D":
				c = Color(1.0, 0.85, 0.4)
			g.add_child(UiKit.label(txt, 16, c, HORIZONTAL_ALIGNMENT_CENTER))
	return g


## Kód turnaje jako tlačítko: klepnutím se zkopíruje do schránky i s pozvánkou.
func _code_button(id: String) -> Button:
	var btn := UiKit.menu_button("KÓD  %s   ⧉" % id, 20, Vector2(0, 44), false)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	btn.pressed.connect(func() -> void:
		DisplayServer.clipboard_set("Připoj se k mému turnaji v Apex Blitz! Kód: %s" % id)
		btn.text = "ZKOPÍROVÁNO"
		get_tree().create_timer(1.5).timeout.connect(func() -> void:
			if is_instance_valid(btn):
				btn.text = "KÓD  %s   ⧉" % id))
	return btn


# ---------------------------------------------------------------- turnaj zápasů

func _build_duel(d: Dictionary) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	head.add_child(UiKit.label(str(d.get("name", "")), 26, UiKit.TEXT))
	var cb := _code_button(str(d.get("id", "")))
	cb.size_flags_horizontal = Control.SIZE_SHRINK_END
	cb.custom_minimum_size = Vector2(250, 44)
	if str(d.get("status", "")) != "running":
		head.add_child(cb)
		_box.add_child(head)
		_build_lobby(d)
		return
	var rounds := int(d.get("rounds", 1))
	var left := int(d.get("round_end_ts", 0)) - int(Time.get_unix_time_from_system())
	var info := UiKit.label("Každý s každým, zápas = 5 jízd  ·  %s" % (
		"TURNAJ SKONČIL" if d.get("finished", false) else "kolo %d / %d, do konce kola %s" % [
		int(d.get("round", 0)) + 1, rounds, Tournament.left_text(left)]), 17, UiKit.DIM)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(info)
	head.add_child(cb)
	_box.add_child(head)
	_build_duel_finished(d)


## Rozjetý i dohraný turnaj: tři sloupce vedle sebe (tabulka, můj zápas s porovnáním jízd, rozpis mých
## zápasů; po skončení i odveta), aby bylo vidět všechno najednou bez posouvání.
func _build_duel_finished(d: Dictionary) -> void:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_child(cols)
	var parts: Array[VBoxContainer] = []
	for i in 3:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.custom_minimum_size = Vector2(300, 0)
		cols.add_child(v)
		parts.append(v)
	parts[0].add_child(UiKit.label("KONEČNÁ TABULKA" if d.get("finished", false) else "TABULKA", 20, UiKit.ACCENT))
	parts[0].add_child(_duel_table(d.get("rows", [])))
	parts[1].add_child(_my_match_card(d))
	if d.get("joined", false) and d.get("finished", false):
		var rm := UiKit.menu_button("ODVETA  (nový turnaj se stejnými hráči)", 18, Vector2(0, 48), true)
		rm.pressed.connect(func() -> void:
			_status.text = "Zakládám odvetu…"
			Tournament.rematch())
		parts[1].add_child(rm)
	var mine: Array = d.get("mine", [])
	if not mine.is_empty():
		parts[2].add_child(UiKit.label("MOJE ZÁPASY", 20, UiKit.ACCENT))
		parts[2].add_child(_schedule(mine))


func _build_lobby(d: Dictionary) -> void:
	var cols := _cols()
	var L: VBoxContainer = cols[0]
	var R: VBoxContainer = cols[1]
	var players: Array = d.get("players", [])
	L.add_child(UiKit.label("LOBBY  ·  %d / %d hráčů  ·  kola po %d dnech" % [players.size(),
		int(d.get("max_players", 0)), int(d.get("round_days", 2))], 18, UiKit.DIM))
	L.add_child(UiKit.label("Pošli kamarádům kód. Až budete všichni, zakladatel turnaj zahájí. Rozpis: každý odehraje " +
		"zápas s každým (5 jízd, bod za každou vyhranou jízdu, bez restartu).", 16, UiKit.DIM))
	(L.get_child(L.get_child_count() - 1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var pgrid := GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 24)
	pgrid.add_theme_constant_override("v_separation", 4)
	L.add_child(pgrid)
	for p: Dictionary in players:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sw := ColorRect.new()
		sw.color = Color.html("#" + str(p.get("color", "e10600")))
		sw.custom_minimum_size = Vector2(14, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sw)
		row.add_child(UiKit.label(str(p["name"]), 22, UiKit.TEXT))
		var rdy := bool(p.get("ready", false))
		var tag := UiKit.label("PŘIPRAVEN" if rdy else "čeká", 16, Color(0.4, 1.0, 0.55) if rdy else UiKit.DIM)
		tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(tag)
		pgrid.add_child(row)
	var me_id := str(d.get("me", ""))
	if d.get("joined", false) and str(d.get("owner_id", "")) != me_id:
		var mine_ready := false
		for p: Dictionary in players:
			if str(p.get("id", "")) == me_id:
				mine_ready = bool(p.get("ready", false))
		var rb := UiKit.menu_button("ZRUŠIT PŘIPRAVENOST" if mine_ready else "JSEM PŘIPRAVEN", 20, Vector2(0, 48), not mine_ready)
		rb.pressed.connect(func() -> void: Tournament.set_ready(not mine_ready))
		R.add_child(rb)
	if not d.get("joined", false):
		var join := UiKit.menu_button("PŘIPOJIT SE", 24, Vector2(0, 54), true)
		join.pressed.connect(func() -> void: Tournament.join(str(d["id"])))
		R.add_child(join)
	elif str(d.get("owner_id", "")) == str(d.get("me", "")):
		var maxp := int(d.get("max_players", 0))
		var ready_n := 0
		for p: Dictionary in players:
			if bool(p.get("ready", false)):
				ready_n += 1
		var go := UiKit.menu_button("ZAHÁJIT TURNAJ  (%d z %d hráčů, %d připraveno)" % [players.size(), maxp, ready_n], 20, Vector2(0, 56), true)
		go.disabled = players.size() < 2
		go.pressed.connect(func() -> void:
			if players.size() < maxp and not _confirm_start:
				_confirm_start = true  # ještě nejsou všichni: nejdřív potvrzení
				_rebuild()
				return
			_confirm_start = false
			_status.text = "Zahajuji…"
			Tournament.start_tournament())
		if _confirm_start and players.size() < maxp:
			var warn := UiKit.label("Zahájit s %d z %d hráčů? Pozvánky se zruší a nikdo se už nepřipojí." % [players.size(), maxp], 18, UiKit.ORANGE)
			warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			R.add_child(warn)
			go.text = "ANO, ZAHÁJIT"
			var no := UiKit.button("Ještě počkám", 18, Vector2(0, 40))
			no.pressed.connect(func() -> void:
				_confirm_start = false
				_rebuild())
			R.add_child(go)
			R.add_child(no)
		else:
			R.add_child(go)
	else:
		R.add_child(UiKit.label("Čeká se, až zakladatel turnaj zahájí (nebo až se lobby naplní, začne sám).", 20, UiKit.ORANGE))
	if d.get("joined", false):
		R.add_child(_invite_section(d))
	if not (d.get("invited", []) as Array).is_empty():
		R.add_child(_pending_section(d))
	var refresh := UiKit.button("Obnovit", 18, Vector2(0, 40))
	refresh.pressed.connect(func() -> void: Tournament.fetch(str(d["id"])))
	R.add_child(refresh)


## Zakladatel: kolik pozvaných se už připojilo; klepnutí ukáže, kdo ještě neodpověděl, a dovolí pozvánku odebrat.
func _pending_section(d: Dictionary) -> Control:
	var invited: Array = d.get("invited", [])
	var joined := (d.get("players", []) as Array).size()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var b := UiKit.menu_button("PŘIJALO %d Z %d POZVANÝCH  %s" % [joined, joined + invited.size(), "▴" if _show_pending else "▾"], 18, Vector2(0, 46))
	b.pressed.connect(func() -> void:
		_show_pending = not _show_pending
		if _show_pending:
			_invite_open = false  # na výšku se vejde jen jedno z obou
		_rebuild())
	v.add_child(b)
	if _show_pending:
		v.add_child(UiKit.label("Ještě nepřijali:", 16, UiKit.DIM))
		for p: Dictionary in invited:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var n := UiKit.label(str(p.get("name", "")), 19, UiKit.TEXT)
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(n)
			var rm := UiKit.menu_button("ODEBRAT", 15, Vector2(110, 38))
			rm.pressed.connect(func() -> void:
				Tournament.uninvite(str(p.get("id", ""))))
			row.add_child(rm)
			v.add_child(row)
	return v


## Pozvání přátel z friendlistu: tlačítko otevře výběr, pozvánky přijdou přátelům do menu.
func _invite_section(d: Dictionary) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var in_ids: Array = []
	for p: Dictionary in d.get("players", []):
		in_ids.append(str(p.get("name", "")))
	var open := UiKit.menu_button("POZVAT PŘÁTELE", 20, Vector2(0, 48))
	open.pressed.connect(func() -> void:
		_invite_open = not _invite_open
		if _invite_open:
			_show_pending = false
		Friends.refresh()
		_rebuild())
	v.add_child(open)
	if not _invite_open:
		return v
	if not Account.logged_in() or Friends.friends.is_empty():
		v.add_child(UiKit.label("Zatím nemáš žádné přátele. Přidej je v menu PŘÁTELÉ podle jejich ID.", 17, UiKit.DIM))
		return v
	var n := 0
	var isc := ScrollContainer.new()
	isc.set_meta("allow_scroll", true)
	isc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	isc.custom_minimum_size = Vector2(0, 150)
	v.add_child(isc)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	isc.add_child(grid)
	for f: Dictionary in Friends.friends:
		if in_ids.has(str(f["name"])):
			continue  # už v turnaji
		var pid := str(f["pid"])
		var cb := CheckBox.new()
		var st := Friends.status_text(f)
		cb.text = "%s  ·  úroveň %d%s" % [str(f["name"]), Progress.level(int(f.get("xp", 0))), "  ·  " + st if st != "" else ""]
		if Friends.is_online(f):
			cb.add_theme_color_override("font_color", Color(0.4, 1.0, 0.55))
		cb.add_theme_font_size_override("font_size", 17)
		cb.button_pressed = bool(_invite_sel.get(pid, false))
		cb.toggled.connect(func(on: bool) -> void: _invite_sel[pid] = on)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cb)
		n += 1
	if n == 0:
		v.add_child(UiKit.label("Všichni tvoji přátelé už v turnaji jsou.", 17, UiKit.DIM))
		return v
	var send := UiKit.menu_button("ODESLAT POZVÁNKY", 20, Vector2(0, 48), true)
	send.pressed.connect(func() -> void:
		var pids: Array = []
		for k: String in _invite_sel:
			if _invite_sel[k]:
				pids.append(k)
		if pids.is_empty():
			_status.text = "Vyber aspoň jednoho přítele."
			return
		Friends.invite(str(d["id"]), pids)
		_invite_sel.clear()
		_invite_open = false
		_rebuild())
	v.add_child(send)
	return v


func _my_match_card(d: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.hud_box(UiKit.NEON_CYAN, Color(0.08, 0.1, 0.16, 0.94), 14,
		UiKit.CUT_TL | UiKit.CUT_BR, 0.3))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	if not d.get("joined", false):
		v.add_child(UiKit.label("Nejsi členem tohoto turnaje.", 20, UiKit.DIM))
		return card
	var m := Tournament.my_match()
	if m.is_empty():
		v.add_child(UiKit.label("V tomto kole máš volno.", 22, UiKit.DIM))
		return card
	v.add_child(UiKit.label("MŮJ ZÁPAS  ·  kolo %d  ·  trať %s" % [int(m["round"]) + 1,
		str(TrackLayouts.info(str(m.get("match_track", "")))["name"])], 17, UiKit.ACCENT))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	line.add_child(UiKit.label("vs  %s" % str(m["opp_name"]), 28, UiKit.TEXT))
	var sc := UiKit.label(("%d : %d" % [int(m["my"]), int(m["theirs"])]) if m.get("done", false) else "? : ?", 34, UiKit.ORANGE, HORIZONTAL_ALIGNMENT_RIGHT)
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(sc)
	v.add_child(line)
	v.add_child(UiKit.label("Odjeté jízdy:  ty %d / 5   ·   %s %d / 5" % [int(m.get("my_ridden", 0)),
		str(m["opp_name"]), int(m.get("opp_ridden", 0))], 18, UiKit.DIM))
	v.add_child(_react_row(str(m.get("opp", "")), str(m.get("opp_name", ""))))
	if m.get("done", false):
		var res := str(m.get("result", ""))
		v.add_child(UiKit.label("Zápas odehrán: " + ("VÝHRA" if res == "W" else "PROHRA" if res == "L" else "REMÍZA"),
			22, Color(0.4, 1.0, 0.55) if res == "W" else Color(1.0, 0.4, 0.35) if res == "L" else UiKit.ORANGE))
		v.add_child(_race_compare(m.get("races", [])))
	elif m.get("next_k") == null:
		v.add_child(UiKit.label("Všech 5 jízd odjeto. Výsledek se ukáže, až dojede i soupeř.", 19, UiKit.DIM))
	else:
		var k := int(m["next_k"])
		v.add_child(UiKit.label("Jízda %d / 5  ·  %s" % [k + 1, str(TrackLayouts.info(str(m["track"]))["name"])], 20, UiKit.TEXT))
		if m.get("racing", false):
			v.add_child(UiKit.label("Rozjetou jízdu jsi opustil – počítá se jako prohra.", 16, UiKit.ORANGE))
		var go := UiKit.menu_button("JEĎ  (bez restartu)", 24, Vector2(0, 56), true)
		go.disabled = bool(d.get("finished", false))
		go.pressed.connect(func() -> void:
			_status.text = "Startuji…"
			Tournament.duel_begin(get_tree()))
		v.add_child(go)
	return card


## Rychlé reakce soupeři: jde mu oznámení (push), např. po zápase „GG!“ nebo „Chci odvetu!“.
func _react_row(opp_id: String, opp_name: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var texts := ["GG", "DÍKY", "ODVETA?"]
	for i in texts.size():
		var b := UiKit.button(texts[i], 15, Vector2(0, 34))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			Tournament.react(opp_id, i, func(ok: bool) -> void:
				_status.text = "Poslal jsi %s hráči %s." % [texts[i], opp_name] if ok else "Reakci se nepodařilo odeslat."))
		row.add_child(b)
	return row


## Porovnání časů jízd zápasu: tvůj čas, soupeřův čas, kdo vyhrál.
func _race_compare(races: Array) -> Control:
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 2)
	for h: String in ["JÍZDA", "TY", "SOUPEŘ", ""]:
		g.add_child(UiKit.label(h, 15, UiKit.DIM))
	var green := Color(0.4, 1.0, 0.55)
	var red := Color(1.0, 0.4, 0.35)
	for k in races.size():
		var r: Dictionary = races[k]
		var w := str(r.get("r", "")) == "W"
		var l := str(r.get("r", "")) == "L"
		g.add_child(UiKit.label("%d." % (k + 1), 18, UiKit.TEXT))
		g.add_child(UiKit.label(_fmt(float(r["me"])) if r.get("me") != null else "–", 18, green if w else UiKit.TEXT))
		g.add_child(UiKit.label(_fmt(float(r["opp"])) if r.get("opp") != null else "–", 18, green if l else UiKit.TEXT))
		g.add_child(UiKit.label("VÝHRA" if w else "PROHRA" if l else "–", 16, green if w else red if l else UiKit.DIM))
	return g


func _duel_table(rows: Array) -> Control:
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 0)
	for h: String in ["#", "", "PILOT", "BODY", "ZÁPASY V-R-P", "JÍZDY"]:
		g.add_child(UiKit.label(h, 15, UiKit.DIM))
	for i in rows.size():
		var r: Dictionary = rows[i]
		var col: Color = MEDALS[i] if i < 3 else UiKit.TEXT
		if str(r.get("id", "")) == str(Tournament.current.get("me", "")):
			col = UiKit.ORANGE
		g.add_child(UiKit.label("%d." % (i + 1), 18, col, HORIZONTAL_ALIGNMENT_RIGHT))
		var sw := ColorRect.new()
		sw.color = Color.html("#" + str(r.get("color", "e10600")))
		sw.custom_minimum_size = Vector2(14, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		g.add_child(sw)
		var n := UiKit.label(str(r["name"]), 18, col)
		n.custom_minimum_size = Vector2(120, 0)
		n.clip_text = true
		g.add_child(n)
		g.add_child(UiKit.label(str(int(r.get("points", 0))), 18, col, HORIZONTAL_ALIGNMENT_CENTER))
		g.add_child(UiKit.label("%d-%d-%d" % [int(r.get("mw", 0)), int(r.get("md", 0)), int(r.get("ml", 0))], 17, col))
		g.add_child(UiKit.label("%d:%d" % [int(r.get("rw", 0)), int(r.get("rl", 0))], 18, Color(col, 0.85)))
	return g


func _schedule(mine: Array) -> Control:
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 0)
	for h: String in ["KOLO", "SOUPEŘ", "SKÓRE", "VÝSLEDEK"]:
		g.add_child(UiKit.label(h, 15, UiKit.DIM))
	for m: Dictionary in mine:
		var res := str(m.get("result", ""))
		var col := Color(0.4, 1.0, 0.55) if res == "W" else Color(1.0, 0.4, 0.35) if res == "L" else UiKit.TEXT
		g.add_child(UiKit.label(str(int(m["round"]) + 1), 18, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
		g.add_child(UiKit.label(str(m["opp_name"]), 18, UiKit.TEXT))
		g.add_child(UiKit.label("%d:%d" % [int(m["my"]), int(m["theirs"])] if int(m["my"]) + int(m["theirs"]) > 0 or m.get("done", false) else "–", 18, UiKit.TEXT))
		g.add_child(UiKit.label("VÝHRA" if res == "W" else "PROHRA" if res == "L" else "REMÍZA" if res == "D" else "čeká", 18, col))
	return g


static func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]
