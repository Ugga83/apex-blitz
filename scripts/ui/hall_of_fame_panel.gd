class_name HallOfFamePanel
extends PanelContainer
## Hall of Fame: TOP 10 nejlepších časů trati z lokální databáze (RaceDb) se jménem
## pilota, barvou jeho formule a datem. Podium (1.–3.) je zvýrazněné.

signal back_pressed

const MEDALS := [Color("ffd24a"), Color("c9d2dc"), Color("d98b4a")]

var _track := 0
var _picker: HBoxContainer
var _rows: VBoxContainer
var _stats: Label
var _title: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	box.add_child(UiKit.label("HALL OF FAME", 34, UiKit.ORANGE))
	_title = UiKit.label("", 22, UiKit.ACCENT)
	box.add_child(_title)
	_picker = HBoxContainer.new()
	_picker.add_theme_constant_override("separation", 8)
	box.add_child(_picker)
	for i in TrackLayouts.catalog().size():
		var b := UiKit.button(str(TrackLayouts.catalog()[i]["name"]), 18, Vector2(0, 42))
		b.pressed.connect(_select.bind(i))
		_picker.add_child(b)
	_stats = UiKit.label("", 17, UiKit.DIM)
	box.add_child(_stats)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	_rows.custom_minimum_size = Vector2(0, 330)
	box.add_child(_rows)
	var back := UiKit.button("‹  ZPĚT", 24, Vector2(0, 54))
	back.pressed.connect(func() -> void: back_pressed.emit())
	box.add_child(back)
	RaceDb.online_updated.connect(func(_t: String) -> void: refresh())
	_track = maxi(TrackLayouts.catalog().find_custom(func(t: Dictionary) -> bool: return t["id"] == GameSettings.selected_track), 0)
	RaceDb.fetch_online(TrackLayouts.catalog()[_track]["id"])
	refresh()


## Přepne na trať zvolenou v menu (volá menu při otevření stránky).
func select_current() -> void:
	_track = maxi(TrackLayouts.catalog().find_custom(func(t: Dictionary) -> bool: return t["id"] == GameSettings.selected_track), 0)
	RaceDb.fetch_online(TrackLayouts.catalog()[_track]["id"])


func _select(i: int) -> void:
	_track = i
	RaceDb.fetch_online(TrackLayouts.catalog()[_track]["id"])
	refresh()


func refresh() -> void:
	var id: String = TrackLayouts.catalog()[_track]["id"]
	_title.text = "Trať: %s" % TrackLayouts.catalog()[_track]["name"]
	for c in _rows.get_children():
		c.queue_free()
	var is_online := RaceDb.online.has(id)
	var top: Array = _best_per_player(RaceDb.online[id]["rows"] if is_online else RaceDb.top(id, 1000))
	var total: int = RaceDb.online[id]["total"] if is_online else RaceDb.count(id)
	_stats.text = ("Online" if is_online else "Offline") + "   ·   Dojetých jízd: %d" % total + ("   ·   Rekord: %s" % _fmt(top[0]["time"]) if not top.is_empty() else "")
	if top.is_empty():
		var l := UiKit.label("Zatím tu nikdo není.\nDojeď trať a zapiš se mezi legendy!", 22, UiKit.DIM,
			HORIZONTAL_ALIGNMENT_CENTER)
		l.custom_minimum_size = Vector2(0, 120)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_rows.add_child(l)
		return
	for i in top.size():
		_rows.add_child(_row(i, top[i]))


## Každý pilot jen jednou, svým nejlepším časem (řádky jsou seřazené od nejrychlejšího); max. 10 pilotů.
static func _best_per_player(rows: Array) -> Array:
	var seen := {}
	var out: Array = []
	for r: Dictionary in rows:
		var n := str(r.get("name", ""))
		if seen.has(n):
			continue
		seen[n] = true
		out.append(r)
		if out.size() >= 10:
			break
	return out


func _row(i: int, e: Dictionary) -> Control:
	var col: Color = MEDALS[i] if i < 3 else UiKit.TEXT
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size = Vector2(0, 30)
	var rank := UiKit.label("%d." % (i + 1), 22, col, HORIZONTAL_ALIGNMENT_RIGHT)
	rank.custom_minimum_size = Vector2(36, 0)
	row.add_child(rank)
	var sw := ColorRect.new()
	sw.color = Color.html("#" + str(e.get("color", "e10600")))
	sw.custom_minimum_size = Vector2(16, 16)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sw)
	var name_l := UiKit.label(str(e["name"]), 22, col)
	name_l.custom_minimum_size = Vector2(190, 0)
	name_l.clip_text = true
	row.add_child(name_l)
	var t := UiKit.label(_fmt(e["time"]), 22, col)
	t.custom_minimum_size = Vector2(110, 0)
	row.add_child(t)
	var d := UiKit.label(str(e["date"]), 17, Color(col, 0.75), HORIZONTAL_ALIGNMENT_RIGHT)
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(d)
	return row


static func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]
