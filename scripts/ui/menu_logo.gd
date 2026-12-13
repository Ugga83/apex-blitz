extends Control
## Logo APEX BLITZ: šikmé písmo se silným obrysem a dvě šachovnicové vlajky po stranách.

const OUTLINE := Color(0.05, 0.06, 0.12)
const SKEW := 0.22


func _init() -> void:
	custom_minimum_size = Vector2(440, 176)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var font := UiKit.number_font()
	_flag(Vector2(34, 74), -0.32)
	_flag(Vector2(size.x - 34, 74), 0.32)
	_line(font, "APEX", 96, 84.0, Color(0.93, 0.96, 1.0), Color(0.45, 0.78, 1.0))
	_line(font, "BLITZ", 96, 160.0, Color(1.0, 0.42, 0.12), Color(0.9, 0.12, 0.1))


## Jeden řádek: šikmý text s obrysem; barva přechází z `top` do `bottom` po vrstvách (svislý pruh).
func _line(font: Font, text: String, fs: int, baseline: float, top: Color, bottom: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := (size.x - w) * 0.5
	draw_set_transform_matrix(Transform2D(Vector2(1, 0), Vector2(-SKEW, 1), Vector2(0, baseline)))
	draw_string_outline(font, Vector2(x, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 14, OUTLINE)
	draw_string(font, Vector2(x, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, top.lerp(bottom, 0.5))
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _flag(c: Vector2, ang: float) -> void:
	draw_set_transform(c, ang, Vector2.ONE)
	draw_line(Vector2(0, 50), Vector2(0, -52), Color(0.7, 0.72, 0.8), 4.0)
	var sq := 11.0
	for gy in 4:
		for gx in 5:
			var col := Color.WHITE if (gx + gy) % 2 == 0 else Color(0.08, 0.08, 0.1)
			draw_rect(Rect2(2 + gx * sq, -50 + gy * sq, sq, sq), col)
	draw_set_transform_matrix(Transform2D.IDENTITY)
