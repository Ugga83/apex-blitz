class_name SeasonView
extends Control
## Průběžné pořadí týdenní sezóny na úvodní straně: číslo sezóny, zbývající čas a nejlepší piloti
## podle průměru bodů ze všech 7 tratí (na každé trati body podle umístění, nejetá trať = 0).
## Pod nimi vlastní řádek hráče, i když je mimo přední místa. Data: `RaceDb.board` (server).

const MEDALS := [Color("ffd24a"), Color("c9d2dc"), Color("d98b4a")]
const SHOWN := 4
const ROW_H := 28.0

var _t0 := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(380, 250)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	RaceDb.board_updated.connect(queue_redraw)
	# Zbývající čas se přepočítává jednou za půl minuty.
	var tm := Timer.new()
	tm.wait_time = 30.0
	tm.autostart = true
	tm.timeout.connect(queue_redraw)
	add_child(tm)
	refresh()


## Znovu stáhne pořadí (volá se při návratu na úvodní stranu).
func refresh() -> void:
	_t0 = Time.get_ticks_msec() / 1000.0
	RaceDb.fetch_board()
	queue_redraw()


func _draw() -> void:
	var font := UiKit.number_font()
	draw_style_box(UiKit.hud_box(UiKit.NEON_CYAN, UiKit.HUD_FILL, 18, UiKit.CUT_TL | UiKit.CUT_BR, 0.3),
		Rect2(Vector2.ZERO, size))
	draw_string(font, Vector2(20, 42), "SEZÓNA %d" % Season.number(), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(1.0, 0.62, 0.2))
	draw_string(font, Vector2(0, 40), "zbývá %s" % Season.left_text(), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 20.0, 22, UiKit.NEON_CYAN)
	var b := RaceDb.board
	if b.is_empty() or int(b.get("season", 0)) != Season.number():
		var offline := Time.get_ticks_msec() / 1000.0 - _t0 > 9.0
		draw_string(font, Vector2(20, 70), "průměr bodů ze 7 tratí", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UiKit.DIM)
		var msg := "Pořadí se nepodařilo načíst.\nZkontroluj připojení." if offline else "Načítám pořadí…"
		var y := size.y * 0.5 + 18.0
		for line: String in msg.split("\n"):
			draw_string(font, Vector2(0, y), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, UiKit.DIM)
			y += 26.0
		if not offline:
			get_tree().create_timer(3.0).timeout.connect(queue_redraw)  # po odmlčení ukaž chybu
		return
	draw_string(font, Vector2(20, 70), "průměr bodů ze 7 tratí  ·  pilotů: %d" % int(b.get("players", 0)),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UiKit.DIM)
	var rows: Array = b.get("rows", [])
	var me: Variant = b.get("me")
	if rows.is_empty():
		draw_string(font, Vector2(0, size.y * 0.5 + 18.0), "Zatím nikdo nejel.", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, UiKit.DIM)
		draw_string(font, Vector2(0, size.y * 0.5 + 46.0), "Dojeď tratě a veď pořadí!", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, UiKit.DIM)
		return
	var y := 104.0
	var me_shown := false
	for i in mini(rows.size(), SHOWN):
		var r: Dictionary = rows[i]
		_row(font, y, r)
		me_shown = me_shown or bool(r.get("me", false))
		y += ROW_H
	if me is Dictionary and not me_shown:
		draw_line(Vector2(20, y - 14.0), Vector2(size.x - 20.0, y - 14.0), Color(UiKit.DIM, 0.5), 1.0)
		_row(font, y + 2.0, me)
	elif not (me is Dictionary):
		draw_line(Vector2(20, y - 14.0), Vector2(size.x - 20.0, y - 14.0), Color(UiKit.DIM, 0.5), 1.0)
		draw_string(font, Vector2(20, y + 6.0), "Ty zatím nejsi v pořadí – dojeď trať.", HORIZONTAL_ALIGNMENT_LEFT, size.x - 40.0, 20, UiKit.DIM)


func _row(font: Font, y: float, r: Dictionary) -> void:
	var rank := int(r.get("rank", 0))
	var mine := bool(r.get("me", false))
	var col: Color = MEDALS[rank - 1] if rank >= 1 and rank <= 3 else UiKit.TEXT
	if mine:
		draw_rect(Rect2(10, y - 21, size.x - 20, ROW_H - 1), Color(UiKit.ORANGE, 0.2))
		col = UiKit.ORANGE
	draw_string(font, Vector2(14, y), "%d." % rank, HORIZONTAL_ALIGNMENT_RIGHT, 40, 22, col)
	draw_string(font, Vector2(62, y), str(r.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, 170, 22, col)
	draw_string(font, Vector2(236, y), "%.1f" % float(r.get("score", 0.0)), HORIZONTAL_ALIGNMENT_RIGHT, 70, 22, col)
	draw_string(font, Vector2(312, y), "%d/7" % int(r.get("tracks", 0)), HORIZONTAL_ALIGNMENT_RIGHT, 52, 18, UiKit.DIM)
