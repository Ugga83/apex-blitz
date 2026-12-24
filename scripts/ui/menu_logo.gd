extends TextureRect
## Logo APEX BLITZ: průhledné PNG (`resources/logo.png`, vzniká z `tools/gen_logo.py`).


func _init() -> void:
	texture = load("res://resources/logo.png")
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	custom_minimum_size = Vector2(400, 170)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
