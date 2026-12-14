class_name FriendsPanel
extends PanelContainer
## Přátelé: veřejné ID, přidání podle ID, žádosti, pozvánky do turnajů a profil přítele.

signal back_pressed
signal open_tournament(id: String)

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


func _rebuild() -> void:
	if _box == null:
		return
	for c in _box.get_children():
		c.queue_free()
	if _profile_pid != "":
		_build_profile()
		return
	_box.add_child(UiKit.label("PŘÁTELÉ", 34, UiKit.ACCENT))
	if not Account.logged_in():
		var l := UiKit.label("Přátelé se ukládají k účtu.\nPřihlas se v Nastavení.", 20, UiKit.DIM)
		_box.add_child(l)
		_box.add_child(_back_button())
		return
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
	_box.add_child(idrow)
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
	_box.add_child(addrow)
	_status = UiKit.label("", 16, UiKit.DIM)
	_box.add_child(_status)
	# Žádosti a pozvánky.
	if not Friends.invites.is_empty():
		_box.add_child(UiKit.label("POZVÁNKY DO TURNAJŮ", 20, UiKit.ACCENT))
		for inv: Dictionary in Friends.invites:
			_box.add_child(_invite_row(inv))
	if not Friends.incoming.is_empty():
		_box.add_child(UiKit.label("ŽÁDOSTI O PŘÁTELSTVÍ", 20, UiKit.ACCENT))
		for f: Dictionary in Friends.incoming:
			_box.add_child(_request_row(f))
	_box.add_child(UiKit.label("MOJI PŘÁTELÉ  (%d)" % Friends.friends.size(), 20, UiKit.ACCENT))
	if Friends.friends.is_empty():
		_box.add_child(UiKit.label("Zatím nikoho. Pošli kamarádovi své ID.", 18, UiKit.DIM))
	for f: Dictionary in Friends.friends:
		_box.add_child(_friend_row(f))
	for f: Dictionary in Friends.outgoing:
		_box.add_child(UiKit.label("%s  ·  čeká na potvrzení" % str(f["name"]), 16, UiKit.DIM))
	_box.add_child(_back_button())


func _back_button() -> Button:
	var back := UiKit.button("‹  ZPĚT", 24, Vector2(0, 54))
	back.pressed.connect(func() -> void: back_pressed.emit())
	return back


func _swatch(color_hex: String) -> ColorRect:
	var sw := ColorRect.new()
	sw.color = Color.html("#" + color_hex)
	sw.custom_minimum_size = Vector2(14, 14)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return sw


func _friend_row(f: Dictionary) -> Control:
	var b := UiKit.menu_button("%s   ·   úroveň %d" % [str(f["name"]), Progress.level(int(f.get("xp", 0)))], 18, Vector2(0, 48))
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
				open_tournament.emit(tid)))
	row.add_child(yes)
	var no := UiKit.menu_button("ODMÍTNOUT", 16, Vector2(110, 44))
	no.pressed.connect(func() -> void: Friends.respond_invite(str(inv["tid"]), false, func(_t: String) -> void: pass))
	row.add_child(no)
	return row


# ---------------------------------------------------------------- profil přítele

func _build_profile() -> void:
	var back := UiKit.button("‹  ZPĚT NA PŘÁTELE", 20, Vector2(0, 46))
	back.pressed.connect(func() -> void:
		_profile_pid = ""
		_rebuild())
	_box.add_child(back)
	if _profile.is_empty():
		_box.add_child(UiKit.label("Načítám…", 22, UiKit.DIM))
		return
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(_swatch(str(_profile.get("color", "e10600"))))
	head.add_child(UiKit.label(str(_profile.get("name", "")), 30, UiKit.TEXT))
	_box.add_child(head)
	var xp := int(_profile.get("xp", 0))
	_box.add_child(UiKit.label("Úroveň %d  ·  %d XP  ·  ID %s" % [Progress.level(xp), xp, str(_profile.get("pid", ""))], 18, UiKit.DIM))
	var counts := [0, 0, 0]
	for m: Dictionary in _profile.get("medals", []):
		var p := int(m.get("place", 0))
		if p >= 1 and p <= 3:
			counts[p - 1] = int(m.get("n", 0))
	_box.add_child(UiKit.label("MEDAILE ZA UMÍSTĚNÍ  ·  zlato %d  ·  stříbro %d  ·  bronz %d" % counts, 18, UiKit.TEXT))
	_box.add_child(UiKit.label("ÚSPĚCHY", 22, UiKit.ACCENT))
	var stats: Dictionary = _profile.get("stats", {}) if _profile.get("stats") is Dictionary else {}
	_box.add_child(AchievementGrid.build(stats.get("ach", {}), 4))
	var seasons: Array = _profile.get("seasons", [])
	if not seasons.is_empty():
		_box.add_child(UiKit.label("SEZÓNY", 22, UiKit.ACCENT))
		for s: Dictionary in seasons:
			var pl := int(s.get("place", 0))
			var tier := 1 if pl == 1 else 2 if pl == 2 else 3 if pl == 3 else 0
			var col: Color = Progress.MEDAL_COLORS[4 - tier] if tier > 0 else UiKit.TEXT
			_box.add_child(UiKit.label("%s  ·  %d. místo" % [str(s.get("season", "")), pl], 18, col))
	var rm := UiKit.button("ODEBRAT Z PŘÁTEL", 18, Vector2(0, 46))
	rm.pressed.connect(func() -> void:
		Friends.remove(_profile_pid)
		_profile_pid = ""
		_rebuild())
	_box.add_child(rm)
