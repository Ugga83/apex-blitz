class_name PodiumView
extends Control
## Stupně vítězů na úvodní straně: tři nejlepší piloti předchozího závodního dne
## (data ze serveru, `RaceDb.fetch_podium`). Střed = 1. místo, vlevo 2., vpravo 3.

const MEDALS := [Color("ffd24a"), Color("c9d2dc"), Color("d98b4a")]
## Výška stupně pro 1., 2., 3. místo.
const HEIGHTS := [92.0, 66.0, 46.0]
const STEP_W := 104.0
const GAP := 8.0

var _rows: Array = []
var _day := ""
var _players := 0
var _loaded := false
var _failed := false


func _ready() -> void:
	custom_minimum_size = Vector2(380, 250)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	RaceDb.podium_updated.connect(func(_t: String) -> void: _apply())
	_apply()


## Znovu stáhne včerejší výsledky (volá se při návratu na úvodní stranu).
func refresh() -> void:
	_apply()
	RaceDb.fetch_podium(GameSettings.selected_track)


func _apply() -> void:
	_rows = []
	_day = ""
	_loaded = false
	_failed = false
	if RaceDb.podium.has(GameSettings.selected_track):
		var p: Dictionary = RaceDb.podium[GameSettings.selected_track]
		_rows = p["rows"]
		_day = str(p["day"])
		_players = int(p["players"])
		_loaded = true
		_failed = bool(p.get("failed", false))
	queue_redraw()


func _draw() -> void:
	var font := UiKit.number_font()
	draw_style_box(UiKit.hud_box(UiKit.NEON_CYAN, UiKit.HUD_FILL, 18, UiKit.CUT_TL | UiKit.CUT_BR, 0.3),
		Rect2(Vector2.ZERO, size))
	draw_string(font, Vector2(20, 42), "STUPNĚ VÍTĚZŮ", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(1.0, 0.62, 0.2))
	var sub := "včerejší závodní den"
	var parts := _day.split("-")
	if parts.size() == 3:
		sub = "%s  ·  včera, %d. %d.  ·  pilotů: %d" % [TrackLayouts.info(GameSettings.selected_track)["name"], parts[2].to_int(), parts[1].to_int(), _players]
	draw_string(font, Vector2(20, 70), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UiKit.DIM)

	if _rows.is_empty():
		var msg := "Včera ještě nikdo nezávodil.\nDojeď trať a zítra stojíš na stupních ty!" if _loaded else "Načítám výsledky…"
		if _failed:
			msg = "Výsledky se nepodařilo načíst.\nZkontroluj připojení."
		var y := size.y * 0.5 + 18.0
		for line: String in msg.split("\n"):
			draw_string(font, Vector2(0, y), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, UiKit.DIM)
			y += 26.0
		return

	var base_y := size.y - 24.0
	var x0 := (size.x - (STEP_W * 3.0 + GAP * 2.0)) * 0.5
	# Pořadí zleva doprava: 2., 1., 3. místo.
	for slot in 3:
		var place: int = [1, 0, 2][slot]
		var x := x0 + slot * (STEP_W + GAP)
		var h: float = HEIGHTS[place]
		var col: Color = MEDALS[place]
		var step := Rect2(x, base_y - h, STEP_W, h)
		var has: bool = place < _rows.size()
		draw_rect(step, Color(col, 0.95 if has else 0.18))
		draw_rect(Rect2(step.position, Vector2(STEP_W, 5)), Color(1, 1, 1, 0.45 if has else 0.1))
		draw_rect(Rect2(step.position + Vector2(0, h * 0.5), Vector2(STEP_W, h * 0.5)), Color(0, 0, 0, 0.12))
		draw_rect(step, Color(1, 1, 1, 0.5 if has else 0.1), false, 2.0)
		draw_string(font, Vector2(x, base_y - h * 0.5 + 16), str(place + 1), HORIZONTAL_ALIGNMENT_CENTER,
			STEP_W, 56, Color(0.05, 0.05, 0.1, 0.85))
		if not has:
			continue
		var r: Dictionary = _rows[place]
		var sw := Rect2(x + 2, step.position.y - 50, 14, 14)
		draw_rect(sw, Color.html("#" + str(r.get("color", "e10600"))))
		draw_string(font, Vector2(x + 22, step.position.y - 38), str(r["name"]), HORIZONTAL_ALIGNMENT_LEFT,
			STEP_W - 22.0, 24, UiKit.TEXT)
		draw_string(font, Vector2(x + 2, step.position.y - 12), _fmt(float(r["time"])), HORIZONTAL_ALIGNMENT_LEFT,
			STEP_W, 28, col)


static func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]
