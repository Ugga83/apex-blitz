class_name ProfilePanel
extends PanelContainer
## Profil pilota: jméno, úroveň, rozjeté jízdy, stav právě běžící sezóny a výsledky uplynulých sezón
## (umístění podle průměru bodů ze 7 tratí a odznak zlato / stříbro / bronz).

signal back_pressed

var _box: VBoxContainer
var _list: VBoxContainer


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style())
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_box)
	Progress.changed.connect(_rebuild)
	RaceDb.board_updated.connect(_rebuild)
	Account.changed.connect(_rebuild)
	Achievements.changed.connect(_rebuild)
	_rebuild()


## Menu stránku otevře: stáhne čerstvé výsledky.
func open() -> void:
	Progress.fetch_badges()
	RaceDb.fetch_board()
	_rebuild()


func _rebuild() -> void:
	if _box == null:
		return
	for c in _box.get_children():
		c.queue_free()
	_box.add_child(UiKit.label("PROFIL", 34, UiKit.ACCENT))
	_box.add_child(UiKit.label("%s  ·  úroveň %d" % [GameSettings.pilot_name, Progress.level()], 26, UiKit.TEXT))
	if Account.logged_in() and Account.public_id != "":
		_box.add_child(UiKit.label("ID %s" % Account.public_id, 16, UiKit.DIM))
	var total_plays := 0
	for k: String in Progress.plays:
		total_plays += int(Progress.plays[k])
	_box.add_child(UiKit.label("%s  ·  rozjetých jízd: %d" % [Progress.level_text(), total_plays], 18, UiKit.DIM))

	# Právě běžící sezóna.
	_box.add_child(UiKit.label("SEZÓNA %d  ·  zbývá %s" % [Season.number(), Season.left_text()], 22, UiKit.ACCENT))
	var me: Variant = RaceDb.board.get("me")
	if me is Dictionary:
		_box.add_child(UiKit.label("%d. místo z %d  ·  průměr %.1f b  ·  odjeto %d/7 tratí" % [
			int(me["rank"]), int(RaceDb.board.get("players", 0)), float(me["score"]), int(me["tracks"])], 20, UiKit.TEXT))
	else:
		_box.add_child(UiKit.label("Zatím jsi v pořadí nejel – dojeď aspoň jednu trať.", 18, UiKit.DIM))

	# Konečné medaile TOP 3 na tratích (po skončení týdne) a odznaky stylu.
	var pc := Progress.podium_counts()
	_box.add_child(UiKit.label("MEDAILE ZA UMÍSTĚNÍ  ·  zlato %d  ·  stříbro %d  ·  bronz %d" % [pc[0], pc[1], pc[2]], 18,
		UiKit.TEXT if pc[0] + pc[1] + pc[2] > 0 else UiKit.DIM))

	# Úspěchy s ikonami; klepnutí na ikonu ukáže popis a postup, titul se volí tlačítkem.
	_box.add_child(UiKit.label("ÚSPĚCHY", 22, UiKit.ACCENT))
	var detail := UiKit.label("Klepni na ikonu pro popis.", 16, UiKit.DIM)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(detail)
	_box.add_child(AchievementGrid.build(Achievements.tiers(), 5, func(id: String) -> void:
		detail.text = Achievements.detail(id)))
	var tbtn := UiKit.menu_button("TITUL:  %s" % (Achievements.title_text() if Achievements.title_text() != "" else "žádný"), 16, Vector2(0, 40))
	tbtn.pressed.connect(func() -> void:
		Achievements.cycle_title()
		_rebuild())
	tbtn.disabled = Achievements.earned_ids().is_empty()
	_box.add_child(tbtn)

	# Výsledky uplynulých sezón.
	_box.add_child(UiKit.label("VÝSLEDKY SEZÓN", 22, UiKit.ACCENT))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 150)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	if Progress.badges.is_empty() and not Account.logged_in():
		_list.add_child(UiKit.label("Výsledky sezón se ukládají k účtu.\nPřihlas se v Nastavení.", 20, UiKit.DIM))
	elif Progress.badges.is_empty():
		_list.add_child(UiKit.label("Zatím žádná dokončená sezóna.\nPrvní se uzavře v pondělí o půlnoci.", 20, UiKit.DIM))
	for b: Dictionary in Progress.badges:
		_list.add_child(_season_row(b))
	var back := UiKit.button("‹  ZPĚT", 24, Vector2(0, 54))
	back.pressed.connect(func() -> void: back_pressed.emit())
	_box.add_child(back)


func _season_row(b: Dictionary) -> Control:
	var tier := int(b.get("tier", 0))
	var col: Color = Progress.MEDAL_COLORS[4 - tier] if tier > 0 else UiKit.TEXT
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size = Vector2(0, 32)
	var s := UiKit.label("Sezóna %d" % int(b.get("season", 0)), 20, UiKit.DIM)
	s.custom_minimum_size = Vector2(110, 0)
	row.add_child(s)
	var p := UiKit.label("%d. z %d" % [int(b.get("rank", 0)), int(b.get("total", 0))], 22, col)
	p.custom_minimum_size = Vector2(100, 0)
	row.add_child(p)
	var sc := UiKit.label("%.1f b  ·  %d/7" % [float(b.get("score", 0.0)), int(b.get("tracks", 0))], 18, UiKit.DIM)
	sc.custom_minimum_size = Vector2(140, 0)
	row.add_child(sc)
	var t := UiKit.label(String(Progress.TIER_NAMES[tier]).to_upper() if tier > 0 else "", 20, col, HORIZONTAL_ALIGNMENT_RIGHT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	return row


## Odznak stylu: název, stav počítadla (a práh další úrovně) a získaná úroveň.
func _style_row(b: Dictionary) -> Control:
	var id := str(b["id"])
	var tier := Progress.style_tier(id)
	var v := Progress.style_value(id)
	var steps: Array = b["steps"]
	var nxt := ""
	if tier < 3:
		nxt = "  /  %d" % int(steps[tier])
	var col: Color = Progress.MEDAL_COLORS[tier] if tier > 0 else UiKit.DIM
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var n := UiKit.label(str(b["name"]), 19, col)
	n.custom_minimum_size = Vector2(130, 0)
	row.add_child(n)
	row.add_child(UiKit.label("%d%s  ·  %s" % [v, nxt, str(b["desc"])], 16, UiKit.DIM))
	return row
