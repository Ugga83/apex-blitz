extends Node
## Snímky náhledu auta pro každý povrch laku a barvu plamene: godot --path . tools/finish_shot.tscn
## Env TAG = prefix souborů (shots/<TAG>_f<i>.png, <TAG>_fl<i>.png).

func _ready() -> void:
	var tag := OS.get_environment("TAG")
	if tag == "":
		tag = "fin"
	get_window().size = Vector2i(900, 600)
	var cp := CarPreview.new()
	cp.set_anchors_preset(Control.PRESET_FULL_RECT)
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	ui.add_child(cp)
	cp.size = Vector2(900, 600)
	cp._spin = false
	await get_tree().process_frame
	for i in Progress.FINISHES.size():
		GameSettings.finish = i
		GameSettings.flame = 0
		await _snap(cp, "%s_f%d" % [tag, i])
	GameSettings.finish = 0
	for j in Progress.FLAMES.size():
		GameSettings.flame = j
		await _snap(cp, "%s_fl%d" % [tag, j])
	get_tree().quit()


func _snap(cp: CarPreview, name: String) -> void:
	cp.set_colors(GameSettings.color_primary, GameSettings.color_secondary, GameSettings.color_helmet)
	for k in 25:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % name)
