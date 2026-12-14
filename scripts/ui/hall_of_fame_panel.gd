class_name HallOfFamePanel
extends PanelContainer
## Síň slávy: vítězové uplynulých týdnů. U každé uzavřené sezóny TOP 3 podle průměru bodů ze 7 tratí
## a vítěz každé trati (data ze serveru, `GET /api/hall`). Časy na tratích jsou v tabulce sezóny v závodě.

signal back_pressed

const MEDALS := [Color("ffd24a"), Color("c9d2dc"), Color("d98b4a")]

var _rows: VBoxContainer


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	box.add_child(UiKit.label("SÍŇ SLÁVY", 34, UiKit.ACCENT))
	box.add_child(UiKit.label("Vítězové uplynulých týdnů", 18, UiKit.DIM))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	var back := UiKit.button("‹  ZPĚT", 24, Vector2(0, 54))
	back.pressed.connect(func() -> void: back_pressed.emit())
	box.add_child(back)
	RaceDb.hall_updated.connect(refresh)
	refresh()


## Menu stránku otevře (zpětná kompatibilita s voláním z menu): stáhne čerstvá data.
func select_current() -> void:
	RaceDb.fetch_hall()


func refresh() -> void:
	if _rows == null:
		return
	for c in _rows.get_children():
		c.queue_free()
	if RaceDb.hall.is_empty():
		var msg := "Načítám…" if not RaceDb.hall_loaded else "Zatím žádný uzavřený týden.\nPrvní vítězové se objeví po skončení sezóny\n(v pondělí o půlnoci)."
		var l := UiKit.label(msg, 22, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		l.custom_minimum_size = Vector2(0, 140)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_rows.add_child(l)
		return
	for s: Dictionary in RaceDb.hall:
		_season_block(s)


func _season_block(s: Dictionary) -> void:
	var n := int(s.get("season", 0))
	_rows.add_child(UiKit.label("SEZÓNA %d" % n, 24, UiKit.ACCENT))
	for t: Dictionary in s.get("top", []):
		var i := clampi(int(t.get("place", 1)) - 1, 0, 2)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var rank := UiKit.label("%d." % int(t.get("place", 1)), 22, MEDALS[i], HORIZONTAL_ALIGNMENT_RIGHT)
		rank.custom_minimum_size = Vector2(36, 0)
		row.add_child(rank)
		var name_l := UiKit.label(str(t.get("name", "")), 22, MEDALS[i])
		name_l.custom_minimum_size = Vector2(220, 0)
		name_l.clip_text = true
		row.add_child(name_l)
		row.add_child(UiKit.label("%.1f b" % float(t.get("score", 0.0)), 18, UiKit.DIM))
		_rows.add_child(row)
	var tracks: Array = s.get("tracks", [])
	if not tracks.is_empty():
		_rows.add_child(UiKit.label("Vítězové tratí", 17, UiKit.DIM))
	for w: Dictionary in tracks:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var tn := UiKit.label(Season.name_of(n, int(w.get("index", 0))), 18, UiKit.TEXT)
		tn.custom_minimum_size = Vector2(150, 0)
		row.add_child(tn)
		var nm := UiKit.label(str(w.get("name", "")), 18, MEDALS[0])
		nm.custom_minimum_size = Vector2(170, 0)
		nm.clip_text = true
		row.add_child(nm)
		var tm := float(w.get("time", 0.0))
		row.add_child(UiKit.label("%d:%05.2f" % [int(tm / 60.0), fmod(tm, 60.0)], 18, UiKit.DIM))
		_rows.add_child(row)
	_rows.add_child(Control.new())
