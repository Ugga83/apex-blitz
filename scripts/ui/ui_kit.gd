class_name UiKit
extends RefCounted
## Společný vzhled menu: tmavé panely s neonovým akcentem (sjednoceno s RaceHud).

const ACCENT := Color(0.35, 0.75, 1.0)
const ORANGE := Color(1.0, 0.55, 0.12)
const PURPLE := Color(0.8, 0.4, 1.0)
const TEXT := Color(0.96, 0.97, 1.0)
const DIM := Color(0.7, 0.75, 0.9)
const PANEL_BG := Color(0.03, 0.03, 0.07, 0.86)
## Arkádový HUD: tmavě šedomodré průhledné panely se zkosenými rohy a neonovým okrajem.
const NEON_CYAN := Color("36D1F0")
const NEON_MAGENTA := Color("D946EF")
const HUD_FILL := Color(0.169, 0.192, 0.231, 0.78)  # #2B313B
const CUT_TL := 1
const CUT_TR := 2
const CUT_BR := 4
const CUT_BL := 8
## Šířky tlačítek horní řady uprostřed (Duch, Rekordy) a mezera.
const TOP_ROW_W := [148.0, 128.0]
## Pauza a Restart: vpravo nahoře vlevo od panelu rychlosti, uvnitř horního pruhu bez ovládání;
## větší (snadný stisk) a s velkou mezerou (aby se nestiskly omylem).
const SIDE_BTN_W := [124.0, 144.0]
const SIDE_BTN_H := 56.0
const SIDE_BTN_GAP := 24.0
const SPEED_PANEL_W := 310.0
const TOP_ROW_GAP := 8.0
const TOP_ROW_H := 42.0

static var _theme: Theme
static var _num_font: Font


## Sportovní font HUD (Rajdhani Bold, OFL); chybějící znaky (↻) dokreslí výchozí font.
static func number_font() -> Font:
	if _num_font == null:
		var f := load("res://resources/fonts/Rajdhani-Bold.ttf") as Font
		if f == null:
			_num_font = ThemeDB.fallback_font
		else:
			var fv := FontVariation.new()
			fv.base_font = f
			fv.fallbacks = [ThemeDB.fallback_font]
			_num_font = fv
	return _num_font


## Jediný Theme pro všechna menu (tlačítka, posuvníky, zaškrtávátka, textová pole).
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.set_default_font(number_font())
	t.set_default_font_size(24)
	t.set_color("font_color", "Label", TEXT)
	for cls in ["Button", "CheckButton", "OptionButton"]:
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, ORANGE)
		t.set_color("font_focus_color", cls, TEXT)
	# Všechna tlačítka sdílí vzhled hlavního menu: seříznuté rohy, cyan okraj; zvolené = oranžový.
	t.set_stylebox("normal", "Button", _bevel(Color(NEON_CYAN, 0.5), Color(0.07, 0.1, 0.17, 0.94), 0.22))
	t.set_stylebox("hover", "Button", _bevel(NEON_CYAN, Color(0.12, 0.2, 0.3, 0.96), 0.5))
	t.set_stylebox("pressed", "Button", _bevel(ORANGE, Color(0.2, 0.12, 0.05, 0.98), 0.6))
	t.set_stylebox("hover_pressed", "Button", _bevel(ORANGE, Color(0.24, 0.14, 0.06, 0.98), 0.7))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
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
	t.set_stylebox("normal", "LineEdit", _bevel(Color(NEON_CYAN, 0.5), Color(0.05, 0.06, 0.1, 0.95), 0.0))
	t.set_stylebox("focus", "LineEdit", _bevel(ORANGE, Color(0.05, 0.06, 0.1, 0.95), 0.4))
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


static func _bevel(border: Color, fill: Color, glow: float) -> StyleBoxFlat:
	var sb := hud_box(border, fill, 10, CUT_TR | CUT_BR, glow)
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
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


## Panel se zkosenými rohy (StyleBoxFlat s corner_detail 1 = seříznutý roh) a zářícím okrajem.
static func hud_box(border: Color, fill := HUD_FILL, cut := 12, mask := CUT_TL | CUT_BR,
		glow := 0.35) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.corner_detail = 1
	sb.corner_radius_top_left = cut if mask & CUT_TL else 0
	sb.corner_radius_top_right = cut if mask & CUT_TR else 0
	sb.corner_radius_bottom_right = cut if mask & CUT_BR else 0
	sb.corner_radius_bottom_left = cut if mask & CUT_BL else 0
	sb.shadow_color = Color(border, glow)
	sb.shadow_size = 6
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	return sb


## Tlačítko v arkádovém stylu HUD (skosené rohy, neonový okraj).
static func hud_button(b: Button, font_size := 18) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", number_font())
	b.add_theme_font_size_override("font_size", font_size + 4)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	var fill := Color(HUD_FILL, 0.88)
	b.add_theme_stylebox_override("normal", hud_box(Color(NEON_CYAN, 0.85), fill, 9, CUT_TL | CUT_BR, 0.25))
	b.add_theme_stylebox_override("hover", hud_box(NEON_CYAN, Color(0.22, 0.27, 0.34, 0.92), 9, CUT_TL | CUT_BR, 0.5))
	b.add_theme_stylebox_override("pressed", hud_box(NEON_MAGENTA, Color(0.25, 0.14, 0.3, 0.95), 9, CUT_TL | CUT_BR, 0.55))
	b.add_theme_stylebox_override("hover_pressed", hud_box(NEON_MAGENTA, Color(0.25, 0.14, 0.3, 0.95), 9, CUT_TL | CUT_BR, 0.55))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## Tlačítko hlavního menu: tmavý panel se seříznutými rohy; `primary` = oranžové HRÁT.
static func menu_button(text: String, size := 28, min_size := Vector2(0, 58), primary := false) -> Button:
	var b := button(text, size, min_size)
	b.add_theme_font_override("font", number_font())
	b.add_theme_font_size_override("font_size", size + 4)
	var m := 8.0 if primary else 6.0
	var norm: StyleBoxFlat
	var hov: StyleBoxFlat
	var prs: StyleBoxFlat
	if primary:
		norm = hud_box(Color(1.0, 0.72, 0.38), Color(0.82, 0.38, 0.08, 0.96), 14, CUT_TL | CUT_BR, 0.6)
		hov = hud_box(Color(1.0, 0.85, 0.55), Color(0.95, 0.5, 0.12, 0.98), 14, CUT_TL | CUT_BR, 0.8)
		prs = hud_box(NEON_MAGENTA, Color(0.6, 0.25, 0.1, 0.98), 14, CUT_TL | CUT_BR, 0.7)
	else:
		norm = hud_box(Color(NEON_CYAN, 0.5), Color(0.07, 0.1, 0.17, 0.94), 10, CUT_TR | CUT_BR, 0.22)
		hov = hud_box(NEON_CYAN, Color(0.12, 0.2, 0.3, 0.96), 10, CUT_TR | CUT_BR, 0.5)
		prs = hud_box(NEON_MAGENTA, Color(0.22, 0.12, 0.3, 0.97), 10, CUT_TR | CUT_BR, 0.55)
	for sb: StyleBoxFlat in [norm, hov, prs]:
		sb.content_margin_top = m
		sb.content_margin_bottom = m
	b.add_theme_stylebox_override("normal", norm)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", prs)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	return b


## Levý okraj (px, relativně k PRAVÉMU okraji obrazovky, záporný) tlačítka 0 = Pauza, 1 = Restart.
static func side_btn_x(i: int) -> float:
	var x := -SPEED_PANEL_W - 16.0 - float(SIDE_BTN_W[1])
	if i == 0:
		x -= SIDE_BTN_GAP + float(SIDE_BTN_W[0])
	return x


## Levý okraj (px, relativně k PRAVÉMU okraji obrazovky, záporný) i-tého tlačítka řady Duch, Rekordy:
## navazuje zleva na Pauzu, takže se tlačítka nepřekrývají ani na užším displeji.
static func top_row_x(i: int) -> float:
	var x := side_btn_x(0) - 16.0
	for k in range(TOP_ROW_W.size() - 1, i - 1, -1):
		x -= float(TOP_ROW_W[k]) + (TOP_ROW_GAP if k < TOP_ROW_W.size() - 1 else 0.0)
	return x


static func panel_style() -> StyleBoxFlat:
	var sb := hud_box(Color(NEON_CYAN, 0.7), Color(0.1, 0.11, 0.16, 0.93), 22, CUT_TL | CUT_BR, 0.3)
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 20.0
	sb.content_margin_bottom = 20.0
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


## Jednotná hlavička stránek menu: nadpis vlevo, tlačítko ZPĚT vpravo nahoře (šetří výšku, žádné posouvání).
static func page_header(title: String, on_back: Callable, back_text := "‹  ZPĚT") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var t := label(title, 34, ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var b := button(back_text, 22, Vector2(190, 48))
	b.pressed.connect(on_back)
	h.add_child(b)
	return h


## Dva sloupce vedle sebe pod hlavičkou; vrací [řádek, levý, pravý].
static func two_columns(sep := 28) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", sep)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var l := VBoxContainer.new()
	l.add_theme_constant_override("separation", 10)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var r := VBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(r)
	return [row, l, r]
