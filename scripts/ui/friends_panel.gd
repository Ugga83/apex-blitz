class_name FriendsPanel
extends PanelContainer
## Přátelé: veřejné ID, přidání podle ID, žádosti a profil přítele.

signal back_pressed

var _box: VBoxContainer
var _status: Label
var _id_edit: LineEdit
var _profile_pid := ""
var _profile: Dictionary = {}


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)
	Friends.updated.connect(_rebuild)
	Account.changed.connect(_rebuild)
	Friends.message.connect(func(t: String) -> void:
		if _status != null and is_instance_valid(_status):
			_status.text = t)
	Friends.profile_loaded.connect(func(d: Dictionary) -> void:
		_profile = d
		_rebuild())
	_rebuild()


func open() -> void:
	_profile_pid = ""
	_profile = {}
	Friends.refresh()
	_rebuild()


const PER_PAGE := 16  ## přátel na stránce (2 sloupce × 8), další se listují
var _fpage := 0


func _rebuild() -> void:
	if _box == null:
		return
	var typed := _id_edit.text if _id_edit != null and is_instance_valid(_id_edit) else ""
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	if _profile_pid != "":
		_build_profile()
		return
	_box.add_child(UiKit.page_header("PŘÁTELÉ", func() -> void: back_pressed.emit()))
	if not Account.logged_in():
		_box.add_child(UiKit.label("Přátelé se ukládají k účtu.\nPřihlas se v Nastavení.", 20, UiKit.DIM))
		return
	var cols := UiKit.two_columns(32)
	_box.add_child(cols[0])
	var left: VBoxContainer = cols[1]
	var right: VBoxContainer = cols[2]
	left.custom_minimum_size = Vector2(380, 0)
	left.size_flags_stretch_ratio = 0.8
	right.custom_minimum_size = Vector2(440, 0)
	# Moje ID.
	var idrow := HBoxContainer.new()
	idrow.add_theme_constant_override("separation", 10)
	idrow.add_child(UiKit.label("TVOJE ID", 18, UiKit.DIM))
	idrow.add_child(UiKit.label(Account.public_id if Account.public_id != "" else "…", 26, UiKit.ORANGE))
	var copy := UiKit.menu_button("KOPÍROVAT", 16, Vector2(0, 40))
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set("Přidej si mě v Apex Blitz! Moje ID: %s" % Account.public_id)
		copy.text = "ZKOPÍROVÁNO"
		get_tree().create_timer(1.5).timeout.connect(func() -> void:
			if is_instance_valid(copy):
				copy.text = "KOPÍROVAT"))
	idrow.add_child(copy)
	left.add_child(idrow)
	# Přidání přítele.
	var addrow := HBoxContainer.new()
	addrow.add_theme_constant_override("separation", 8)
	_id_edit = LineEdit.new()
	_id_edit.placeholder_text = "ID přítele (AB12-CD34)"
	_id_edit.max_length = 9
	_id_edit.custom_minimum_size = Vector2(0, 46)
	_id_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_id_edit.add_theme_font_size_override("font_size", 22)
	addrow.add_child(_id_edit)
	var add := UiKit.menu_button("PŘIDAT", 18, Vector2(120, 46), true)
	add.pressed.connect(func() -> void:
		var t := _id_edit.text.strip_edges()
		if t != "":
			_status.text = "Odesílám…"
			Friends.request(t)
			_id_edit.text = "")
	addrow.add_child(add)
	_id_edit.text = typed
	left.add_child(addrow)
	_status = UiKit.label("", 16, UiKit.DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_status)
	# Žádosti o přátelství (pozvánky do turnaje jsou v menu TURNAJ).
	if not Friends.incoming.is_empty():
		left.add_child(UiKit.label("ŽÁDOSTI O PŘÁTELSTVÍ", 20, UiKit.ACCENT))
		for f: Dictionary in Friends.incoming.slice(0, 4):
			left.add_child(_request_row(f))
		if Friends.incoming.size() > 4:
			left.add_child(UiKit.label("+ %d dalších žádostí" % (Friends.incoming.size() - 4), 16, UiKit.DIM))
	for f: Dictionary in Friends.outgoing.slice(0, 4):
		left.add_child(UiKit.label("%s  ·  čeká na potvrzení" % str(f["name"]), 16, UiKit.DIM))
	# Vpravo: moji přátelé po stránkách.
	right.add_child(UiKit.label("MOJI PŘÁTELÉ  (%d)" % Friends.friends.size(), 20, UiKit.ACCENT))
	if Friends.friends.is_empty():
		right.add_child(UiKit.label("Zatím nikoho. Pošli kamarádovi své ID.", 18, UiKit.DIM))
	var pages := maxi(ceili(float(Friends.friends.size()) / PER_PAGE), 1)
	_fpage = clampi(_fpage, 0, pages - 1)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	for i in range(_fpage * PER_PAGE, mini((_fpage + 1) * PER_PAGE, Friends.friends.size())):
		g.add_child(_friend_row(Friends.friends[i]))
	right.add_child(g)
	if pages > 1:
		var pg := HBoxContainer.new()
		pg.alignment = BoxContainer.ALIGNMENT_CENTER
		pg.add_theme_constant_override("separation", 16)
		var pv := UiKit.button("‹", 22, Vector2(70, 42))
		pv.disabled = _fpage <= 0
		pv.pressed.connect(func() -> void:
			_fpage -= 1
			_rebuild())
		pg.add_child(pv)
		pg.add_child(UiKit.label("%d / %d" % [_fpage + 1, pages], 20, UiKit.DIM))
		var nx := UiKit.button("›", 22, Vector2(70, 42))
		nx.disabled = _fpage >= pages - 1
		nx.pressed.connect(func() -> void:
			_fpage += 1
			_rebuild())
		pg.add_child(nx)
		right.add_child(pg)


func _swatch(color_hex: String) -> ColorRect:
	var sw := ColorRect.new()
	sw.color = Color.html("#" + color_hex)
	sw.custom_minimum_size = Vector2(14, 14)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return sw


func _friend_row(f: Dictionary) -> Control:
	var st := Friends.status_text(f)
	var b := UiKit.menu_button("%s  ·  úr. %d%s" % [str(f["name"]), Progress.level(int(f.get("xp", 0))),
		"  ·  " + st if st != "" else ""], 17, Vector2(0, 48))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	if Friends.is_online(f):
		b.add_theme_color_override("font_color", Color(0.4, 1.0, 0.55))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void:
		_profile_pid = str(f["pid"])
		_profile = {}
		Friends.fetch_profile(_profile_pid)
		_rebuild())
	return b


func _request_row(f: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_swatch(str(f.get("color", "e10600"))))
	var n := UiKit.label(str(f["name"]), 20, UiKit.TEXT)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(n)
	var yes := UiKit.menu_button("PŘIJMOUT", 16, Vector2(120, 44), true)
	yes.pressed.connect(func() -> void: Friends.respond(str(f["pid"]), true))
	row.add_child(yes)
	var no := UiKit.menu_button("ODMÍTNOUT", 16, Vector2(120, 44))
	no.pressed.connect(func() -> void: Friends.respond(str(f["pid"]), false))
	row.add_child(no)
	return row


# ---------------------------------------------------------------- profil přítele

func _build_profile() -> void:
	_box.add_child(UiKit.page_header("PŘÁTELÉ", func() -> void:
		_profile_pid = ""
		_rebuild(), "‹  ZPĚT NA SEZNAM"))
	if _profile.is_empty():
		_box.add_child(UiKit.label("Načítám…", 22, UiKit.DIM))
		return
	var cols := UiKit.two_columns(32)
	_box.add_child(cols[0])
	var left: VBoxContainer = cols[1]
	var right: VBoxContainer = cols[2]
	left.custom_minimum_size = Vector2(340, 0)
	right.custom_minimum_size = Vector2(440, 0)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(_swatch(str(_profile.get("color", "e10600"))))
	head.add_child(UiKit.label(str(_profile.get("name", "")), 30, UiKit.TEXT))
	left.add_child(head)
	var xp := int(_profile.get("xp", 0))
	left.add_child(UiKit.label("Úroveň %d  ·  %d XP  ·  ID %s" % [Progress.level(xp), xp, str(_profile.get("pid", ""))], 18, UiKit.DIM))
	var counts := [0, 0, 0]
	for m: Dictionary in _profile.get("medals", []):
		var p := int(m.get("place", 0))
		if p >= 1 and p <= 3:
			counts[p - 1] = int(m.get("n", 0))
	left.add_child(UiKit.label("MEDAILE ZA UMÍSTĚNÍ", 20, UiKit.ACCENT))
	left.add_child(UiKit.label("zlato %d  ·  stříbro %d  ·  bronz %d" % counts, 18, UiKit.TEXT))
	var seasons: Array = _profile.get("seasons", [])
	if not seasons.is_empty():
		left.add_child(UiKit.label("SEZÓNY", 20, UiKit.ACCENT))
		for s: Dictionary in seasons.slice(0, 6):
			var pl := int(s.get("place", 0))
			var tier := 1 if pl == 1 else 2 if pl == 2 else 3 if pl == 3 else 0
			var col: Color = Progress.MEDAL_COLORS[4 - tier] if tier > 0 else UiKit.TEXT
			left.add_child(UiKit.label("%s  ·  %d. místo" % [str(s.get("season", "")), pl], 18, col))
	_add_h2h(right, _profile.get("h2h"))
	var rm := UiKit.button("ODEBRAT Z PŘÁTEL", 18, Vector2(0, 46))
	rm.pressed.connect(func() -> void:
		Friends.remove(_profile_pid)
		_profile_pid = ""
		_rebuild())
	left.add_child(rm)
	right.add_child(UiKit.label("ÚSPĚCHY", 22, UiKit.ACCENT))
	var stats: Dictionary = _profile.get("stats", {}) if _profile.get("stats") is Dictionary else {}
	right.add_child(AchievementGrid.build(stats.get("ach", {}), 5))


## Společná historie s přítelem: zápasy a jízdy z turnajů + srovnání na týdenních tratích.
func _add_h2h(parent: VBoxContainer, h: Variant) -> void:
	if not (h is Dictionary):
		return
	parent.add_child(UiKit.label("VY × %s" % str(_profile.get("name", "")).to_upper(), 22, UiKit.ACCENT))
	var m: Dictionary = h.get("matches", {})
	var r: Dictionary = h.get("races", {})
	if int(m.get("played", 0)) > 0:
		parent.add_child(UiKit.label("Zápasy turnajů: %d  ·  vyhráno %d  ·  remíza %d  ·  prohráno %d" % [
			int(m["played"]), int(m.get("won", 0)), int(m.get("draw", 0)), int(m.get("lost", 0))], 18, UiKit.TEXT))
		parent.add_child(UiKit.label("Jízdy: %d : %d" % [int(r.get("won", 0)), int(r.get("lost", 0))], 18, UiKit.TEXT))
		for l: Dictionary in h.get("last", []):
			var res := str(l.get("res", "D"))
			var col := Color(0.4, 1.0, 0.55) if res == "W" else Color(1.0, 0.45, 0.4) if res == "L" else UiKit.DIM
			parent.add_child(UiKit.label("%s  ·  %d : %d  (%s)" % [str(l.get("tname", "")), int(l.get("my", 0)),
				int(l.get("their", 0)), {"W": "výhra", "L": "prohra", "D": "remíza"}[res]], 16, col))
	else:
		parent.add_child(UiKit.label("Zatím jste spolu nedohráli žádný zápas turnaje.", 16, UiKit.DIM))
	var w: Dictionary = h.get("weekly", {})
	var tracks: Array = w.get("tracks", [])
	var both := 0
	for t: Dictionary in tracks:
		if t.get("me") != null and t.get("them") != null:
			both += 1
	if both > 0:
		parent.add_child(UiKit.label("Tento týden na tratích: %d : %d" % [int(w.get("mine", 0)), int(w.get("theirs", 0))], 18, UiKit.TEXT))
	else:
		parent.add_child(UiKit.label("Tento týden jste nejeli stejnou trať.", 16, UiKit.DIM))
