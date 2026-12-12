class_name UiKit
extends RefCounted
## Společný vzhled menu: tmavé panely s neonovým akcentem (sjednoceno s RaceHud).

const ACCENT := Color(0.35, 0.75, 1.0)
const ORANGE := Color(1.0, 0.55, 0.12)
const PURPLE := Color(0.8, 0.4, 1.0)
const TEXT := Color(0.96, 0.97, 1.0)
const DIM := Color(0.7, 0.75, 0.9)
const PANEL_BG := Color(0.03, 0.03, 0.07, 0.86)

static var _theme: Theme


## Jediný Theme pro všechna menu (tlačítka, posuvníky, zaškrtávátka, textová pole).
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.set_default_font_size(22)
	t.set_color("font_color", "Label", TEXT)
	for cls in ["Button", "CheckButton", "OptionButton"]:
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, ORANGE)
		t.set_color("font_focus_color", cls, TEXT)
	t.set_stylebox("normal", "Button", _box(Color(0.08, 0.1, 0.18, 0.95), Color(ACCENT, 0.55), 2))
	t.set_stylebox("hover", "Button", _box(Color(0.12, 0.16, 0.28, 0.98), ACCENT, 2))
	t.set_stylebox("pressed", "Button", _box(Color(0.2, 0.12, 0.05, 0.98), ORANGE, 2))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), ORANGE, 2))
	t.set_stylebox("disabled", "Button", _box(Color(0.06, 0.06, 0.1, 0.8), Color(0.3, 0.3, 0.4), 1))
	# Posuvník.
	t.set_stylebox("slider", "HSlider", _track(Color(0.15, 0.17, 0.26)))
	t.set_stylebox("grabber_area", "HSlider", _track(ACCENT))
	t.set_stylebox("grabber_area_highlight", "HSlider", _track(ORANGE))
	# Přepínač: stav je vidět na samotném spínači, ne na podkladu tlačítka.
	for st in ["normal", "pressed", "hover", "hover_pressed", "focus"]:
		t.set_stylebox(st, "CheckButton", _box(Color(0.08, 0.1, 0.18, 0.95) if st != "hover" and st != "hover_pressed" else Color(0.12, 0.16, 0.28, 0.98), Color(ACCENT, 0.55), 2) if st != "focus" else _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0))
	t.set_color("font_pressed_color", "CheckButton", TEXT)
	t.set_color("font_hover_pressed_color", "CheckButton", Color.WHITE)
	t.set_icon("grabber", "HSlider", _dot(14, Color.WHITE))
	t.set_icon("grabber_highlight", "HSlider", _dot(14, ORANGE))
	t.set_icon("grabber_disabled", "HSlider", _dot(14, DIM))
	t.set_constant("center_grabber", "HSlider", 0)
	# Textové pole.
	t.set_stylebox("normal", "LineEdit", _box(Color(0.05, 0.06, 0.12), Color(ACCENT, 0.5), 2, 6, 8))
	t.set_stylebox("focus", "LineEdit", _box(Color(0.05, 0.06, 0.12), ORANGE, 2, 6, 8))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", ORANGE)
	_theme = t
	return t


static func _box(bg: Color, border: Color, bw := 2, radius := 8, margin := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin + 6
	sb.content_margin_right = margin + 6
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	return sb


static func _track(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(4)
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


static func _dot(d: int, c: Color) -> Texture2D:
	var img := Image.create(d * 2, d * 2, false, Image.FORMAT_RGBA8)
	var r := d
	for y in d * 2:
		for x in d * 2:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - dist, 0.0, 1.0)
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)


static func panel_style() -> StyleBoxFlat:
	var sb := _box(PANEL_BG, Color(ACCENT, 0.6), 2, 12, 18)
	return sb


static func label(text: String, size := 22, color := TEXT,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	return l


static func button(text: String, size := 24, min_size := Vector2(0, 54)) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = min_size
	b.pressed.connect(AudioManager.click)
	return b
