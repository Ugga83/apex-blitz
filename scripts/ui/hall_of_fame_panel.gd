class_name HallOfFamePanel
extends PanelContainer
## Síň slávy: vítězové uplynulých týdnů. U každé uzavřené sezóny TOP 3 podle průměru bodů ze 7 tratí
## a vítěz každé trati (data ze serveru, `GET /api/hall`). Sezóny jsou sloupce vedle sebe, starší
## se listují tlačítky (žádné posouvání). Časy na tratích jsou v tabulce sezóny v závodě.

signal back_pressed

const MEDALS := [Color("ffd24a"), Color("c9d2dc"), Color("d98b4a")]
const PER_PAGE := 4  ## sezón na stránce

var _rows: HBoxContainer
var _page := 0
var _pager: HBoxContainer
var _page_label: Label
var _prev: Button
var _next: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	box.add_child(UiKit.page_header("SÍŇ SLÁVY", func() -> void: back_pressed.emit()))
	box.add_child(UiKit.label("Vítězové uplynulých týdnů", 18, UiKit.DIM))
	_rows = HBoxContainer.new()
	_rows.add_theme_constant_override("separation", 24)
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.custom_minimum_size = Vector2(0, 330)
	box.add_child(_rows)
	_pager = HBoxContainer.new()
	_pager.alignment = BoxContainer.ALIGNMENT_CENTER
	_pager.add_theme_constant_override("separation", 20)
	_prev = UiKit.button("‹  NOVĚJŠÍ", 20, Vector2(200, 46))
	_prev.pressed.connect(func() -> void: _go(-1))
	_next = UiKit.button("STARŠÍ  ›", 20, Vector2(200, 46))
	_next.pressed.connect(func() -> void: _go(1))
	_page_label = UiKit.label("", 20, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_page_label.custom_minimum_size = Vector2(140, 0)
	_pager.add_child(_prev)
	_pager.add_child(_page_label)
	_pager.add_child(_next)
	box.add_child(_pager)
	RaceDb.hall_updated.connect(refresh)
	refresh()


func _go(d: int) -> void:
	_page += d
	refresh()


## Menu stránku otevře: první stránka a čerstvá data.
func select_current() -> void:
	_page = 0
	RaceDb.fetch_hall()


func refresh() -> void:
	if _rows == null:
		return
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var pages := maxi(ceili(float(RaceDb.hall.size()) / PER_PAGE), 1)
	_page = clampi(_page, 0, pages - 1)
	_pager.visible = pages > 1
	_prev.disabled = _page <= 0
	_next.disabled = _page >= pages - 1
	_page_label.text = "%d / %d" % [_page + 1, pages]
	if RaceDb.hall.is_empty():
		var msg := "Načítám…" if not RaceDb.hall_loaded else "Zatím žádný uzavřený týden.\nPrvní vítězové se objeví po skončení sezóny\n(v pondělí o půlnoci)."
		var l := UiKit.label(msg, 22, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_rows.add_child(l)
		return
	for i in range(_page * PER_PAGE, mini((_page + 1) * PER_PAGE, RaceDb.hall.size())):
		_season_block(RaceDb.hall[i])


func _season_block(s: Dictionary) -> void:
	var n := int(s.get("season", 0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_child(col)
	col.add_child(UiKit.label("SEZÓNA %d" % n, 24, UiKit.ACCENT))
	for t: Dictionary in s.get("top", []):
		var i := clampi(int(t.get("place", 1)) - 1, 0, 2)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var rank := UiKit.label("%d." % int(t.get("place", 1)), 22, MEDALS[i], HORIZONTAL_ALIGNMENT_RIGHT)
		rank.custom_minimum_size = Vector2(30, 0)
		row.add_child(rank)
		var name_l := UiKit.label(str(t.get("name", "")), 22, MEDALS[i])
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.clip_text = true
		row.add_child(name_l)
		row.add_child(UiKit.label("%.1f b" % float(t.get("score", 0.0)), 18, UiKit.DIM))
		col.add_child(row)
	var tracks: Array = s.get("tracks", [])
	if not tracks.is_empty():
		col.add_child(UiKit.label("Vítězové tratí", 17, UiKit.DIM))
	for w: Dictionary in tracks:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var tn := UiKit.label(Season.name_of(n, int(w.get("index", 0))), 16, UiKit.TEXT)
		tn.custom_minimum_size = Vector2(96, 0)
		row.add_child(tn)
		var nm := UiKit.label(str(w.get("name", "")), 16, MEDALS[0])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		row.add_child(nm)
		var tm := float(w.get("time", 0.0))
		row.add_child(UiKit.label("%d:%05.2f" % [int(tm / 60.0), fmod(tm, 60.0)], 16, UiKit.DIM))
		col.add_child(row)
