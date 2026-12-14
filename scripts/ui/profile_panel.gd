class_name ProfilePanel
extends PanelContainer
## Profil pilota: jméno, úroveň, rozjeté jízdy, stav právě běžící sezóny a výsledky uplynulých sezón
## (umístění podle průměru bodů ze 7 tratí a odznak zlato / stříbro / bronz).

signal back_pressed

var _box: VBoxContainer
var _tab := 0  ## 0 = přehled, 1 = statistiky


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style())
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	add_child(_box)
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
		_box.remove_child(c)
		c.queue_free()
	_box.add_child(UiKit.page_header("PROFIL", func() -> void: back_pressed.emit()))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for i in 2:
		var tb := UiKit.button(["PŘEHLED", "STATISTIKY"][i], 18, Vector2(190, 42))
		tb.toggle_mode = true
		tb.set_pressed_no_signal(_tab == i)
		tb.pressed.connect(func() -> void:
			_tab = i
			_rebuild())
		tabs.add_child(tb)
	_box.add_child(tabs)
	if _tab == 1:
		_build_stats()
		return
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 32)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.add_child(cols)
	var left := _column(cols, 1.0)
	var mid := _column(cols, 1.25)
	var right := _column(cols, 1.0)

	# Vlevo: pilot a právě běžící sezóna.
	left.add_child(UiKit.label("%s  ·  úroveň %d" % [GameSettings.pilot_name, Progress.level()], 26, UiKit.TEXT))
	if Account.logged_in() and Account.public_id != "":
		left.add_child(UiKit.label("ID %s" % Account.public_id, 16, UiKit.DIM))
	var total_plays := 0
	for k: String in Progress.plays:
		total_plays += int(Progress.plays[k])
	left.add_child(_wrap(UiKit.label("%s  ·  rozjetých jízd: %d" % [Progress.level_text(), total_plays], 18, UiKit.DIM)))
	left.add_child(UiKit.label("SEZÓNA %d  ·  zbývá %s" % [Season.number(), Season.left_text()], 22, UiKit.ACCENT))
	var me: Variant = RaceDb.board.get("me")
	if me is Dictionary:
		left.add_child(_wrap(UiKit.label("%d. místo z %d  ·  průměr %.1f b  ·  odjeto %d/7 tratí" % [
			int(me["rank"]), int(RaceDb.board.get("players", 0)), float(me["score"]), int(me["tracks"])], 20, UiKit.TEXT)))
	else:
		left.add_child(_wrap(UiKit.label("Zatím jsi v pořadí nejel – dojeď aspoň jednu trať.", 18, UiKit.DIM)))
	var pc := Progress.podium_counts()
	left.add_child(UiKit.label("MEDAILE ZA UMÍSTĚNÍ", 20, UiKit.ACCENT))
	left.add_child(UiKit.label("zlato %d  ·  stříbro %d  ·  bronz %d" % [pc[0], pc[1], pc[2]], 18,
		UiKit.TEXT if pc[0] + pc[1] + pc[2] > 0 else UiKit.DIM))

	# Uprostřed: úspěchy s ikonami; klepnutí na ikonu ukáže popis a postup, titul se volí tlačítkem.
	mid.add_child(UiKit.label("ÚSPĚCHY", 22, UiKit.ACCENT))
	mid.add_child(AchievementGrid.build(Achievements.tiers(), 5, func(id: String) -> void:
		_detail.text = Achievements.detail(id)))
	_detail = UiKit.label("Klepni na ikonu pro popis.", 16, UiKit.DIM)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size = Vector2(0, 44)
	mid.add_child(_detail)
	var tbtn := UiKit.menu_button("TITUL:  %s" % (Achievements.title_text() if Achievements.title_text() != "" else "žádný"), 16, Vector2(0, 40))
	tbtn.pressed.connect(func() -> void:
		Achievements.cycle_title()
		_rebuild())
	tbtn.disabled = Achievements.earned_ids().is_empty()
	mid.add_child(tbtn)

	# Vpravo: výsledky uplynulých sezón (nejnovější; starší jsou v Síni slávy).
	right.add_child(UiKit.label("VÝSLEDKY SEZÓN", 22, UiKit.ACCENT))
	if Progress.badges.is_empty() and not Account.logged_in():
		right.add_child(_wrap(UiKit.label("Výsledky sezón se ukládají k účtu.\nPřihlas se v Nastavení.", 20, UiKit.DIM)))
	elif Progress.badges.is_empty():
		right.add_child(_wrap(UiKit.label("Zatím žádná dokončená sezóna.\nPrvní se uzavře v pondělí o půlnoci.", 20, UiKit.DIM)))
	else:
		# Všechny sezóny; seznam se posouvá jen sám (zbytek stránky stojí).
		var sc := ScrollContainer.new()
		sc.set_meta("allow_scroll", true)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.custom_minimum_size = Vector2(0, 200)
		right.add_child(sc)
		var lst := VBoxContainer.new()
		lst.add_theme_constant_override("separation", 4)
		lst.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(lst)
		for b: Dictionary in Progress.badges:
			lst.add_child(_season_row(b))


var _detail: Label


## Záložka statistik: vše jsou skutečné hodnoty z uložených dat (jízdy, počítadla, sezóny, turnaje).
func _build_stats() -> void:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 32)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.add_child(cols)
	var a := _column(cols, 1.0)
	var b := _column(cols, 1.0)
	var c := _column(cols, 1.0)

	var total_plays := 0
	var fav := ""
	var fav_n := 0
	for k: String in Progress.plays:
		var n := int(Progress.plays[k])
		total_plays += n
		if n > fav_n:
			fav_n = n
			fav = k
	var km := float(Achievements.counts.get("km_m", 0.0)) / 1000.0
	var fav_name := str(TrackLayouts.info(fav)["name"]) if fav != "" and TrackLayouts.has_layout(fav) else "–"
	_stat_block(a, "ZÁVODĚNÍ", [
		["Rozjetých jízd", str(total_plays)],
		["Najeto", "%.1f km" % km],
		["Průměr na jízdu", "%.2f km" % (km / total_plays) if total_plays > 0 else "–"],
		["Různých tratí", str(Progress.plays.size())],
		["Nejhranější trať", "%s (%d×)" % [fav_name, fav_n] if fav_n > 0 else "–"],
		["Sebraných zrychlovačů", str(int(Achievements.counts.get("boost", 0)))],
		["Osobních rekordů", str(int(Achievements.counts.get("records", 0)))],
		["Zlepšení o víc než 2 s", str(int(Achievements.counts.get("ghost", 0)))],
		["Čistých jízd", str(Progress.style_value("clean"))],
		["Denní výzva – série (dní)", str(Challenge.streak)],
	])
	var tiers := [0, 0, 0, 0]
	var best := 0
	var sum_rank := 0
	for bd: Dictionary in Progress.badges:
		tiers[int(bd.get("tier", 0))] += 1
		var r := int(bd.get("rank", 0))
		if r > 0:
			sum_rank += r
			best = r if best == 0 else mini(best, r)
	var pc := Progress.podium_counts()
	_stat_block(b, "SEZÓNY A MEDAILE", [
		["Dokončených sezón", str(Progress.badges.size())],
		["Nejlepší umístění", "%d." % best if best > 0 else "–"],
		["Průměrné umístění", "%.1f." % (float(sum_rank) / Progress.badges.size()) if not Progress.badges.is_empty() else "–"],
		["Odznaky sezón  zlato·stříbro·bronz", "%d · %d · %d" % [tiers[1], tiers[2], tiers[3]]],
		["Medaile tratí  zlato·stříbro·bronz", "%d · %d · %d" % [pc[0], pc[1], pc[2]]],
		["Medaile tohoto týdne", str(Progress.medals.size())],
		["Plných sezón (7/7 tratí)", str(Progress.style_value("full"))],
		["Týdnů v řadě", str(Progress.style_value("streak"))],
	])
	var t: Dictionary = Achievements.tour
	var played := int(t.get("played", 0))
	var won := int(t.get("won", 0))
	_stat_block(c, "TURNAJE A POSTUP", [
		["Dohraných turnajů", str(played)],
		["Vítězství", str(won)],
		["Úspěšnost", "%d %%" % roundi(100.0 * won / played) if played > 0 else "–"],
		["Na bedně", str(int(t.get("podiums", 0)))],
		["Zápasy V-R-P", "%d-%d-%d" % [int(t.get("mw", 0)), int(t.get("md", 0)), int(t.get("ml", 0))]],
		["Vyhrané jízdy", "%d z %d" % [int(t.get("rw", 0)), int(t.get("rw", 0)) + int(t.get("rl", 0))]],
		["Založených turnajů", str(int(t.get("founded", 0)))],
		["Úroveň", "%d  (%s)" % [Progress.level(), Progress.level_text()]],
		["Získané úspěchy", "%d z %d" % [Achievements.earned_ids().size(), Achievements.CATALOG.size()]],
	])


func _stat_block(col: VBoxContainer, title: String, rows: Array) -> void:
	col.add_child(UiKit.label(title, 22, UiKit.ACCENT))
	for r: Array in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var k := UiKit.label(str(r[0]), 18, UiKit.DIM)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		k.clip_text = true
		row.add_child(k)
		row.add_child(UiKit.label(str(r[1]), 19, UiKit.TEXT, HORIZONTAL_ALIGNMENT_RIGHT))
		col.add_child(row)


func _column(parent: HBoxContainer, ratio: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_stretch_ratio = ratio
	v.custom_minimum_size = Vector2(300, 0)
	parent.add_child(v)
	return v


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _season_row(b: Dictionary) -> Control:
	var tier := int(b.get("tier", 0))
	var col: Color = Progress.MEDAL_COLORS[4 - tier] if tier > 0 else UiKit.TEXT
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size = Vector2(0, 32)
	var s := UiKit.label("Sezóna %d" % int(b.get("season", 0)), 16, UiKit.DIM)
	s.custom_minimum_size = Vector2(76, 0)
	row.add_child(s)
	var p := UiKit.label("%d. z %d" % [int(b.get("rank", 0)), int(b.get("total", 0))], 20, col)
	p.custom_minimum_size = Vector2(72, 0)
	row.add_child(p)
	var sc := UiKit.label("%.1f b  ·  %d/7" % [float(b.get("score", 0.0)), int(b.get("tracks", 0))], 16, UiKit.DIM)
	sc.custom_minimum_size = Vector2(100, 0)
	row.add_child(sc)
	var t := UiKit.label(String(Progress.TIER_NAMES[tier]).to_upper() if tier > 0 else "", 18, col, HORIZONTAL_ALIGNMENT_RIGHT)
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
