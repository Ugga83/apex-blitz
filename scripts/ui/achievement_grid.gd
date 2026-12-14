class_name AchievementGrid
extends RefCounted
## Mřížka ikon úspěchů. `tiers` = {id: stupeň 0–3}; nezískané jsou zamčené (šedé). `on_select(id)` se zavolá po klepnutí.

static func build(tiers: Variant, cols := 5, on_select := Callable()) -> Control:
	var tr: Dictionary = tiers if tiers is Dictionary else {}
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 8)
	for a: Dictionary in Achievements.CATALOG:
		var id := str(a["id"])
		var t := int(tr.get(id, 0))
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var b := TextureButton.new()
		b.texture_normal = Achievements.icon(id, t)
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = Vector2(76, 76)
		if on_select.is_valid():
			b.pressed.connect(func() -> void: on_select.call(id))
		cell.add_child(b)
		var l := UiKit.label(str(a["name"]), 13, UiKit.TEXT if t > 0 else UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		l.custom_minimum_size = Vector2(84, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cell.add_child(l)
		g.add_child(cell)
	return g
