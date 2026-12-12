extends Node
## Registruje vstupní akce v kódu, takže project.godot nemusí obsahovat
## ručně serializovaný InputMap. Fyzické klávesy => funguje i na QWERTZ.

const ACTIONS := {
	&"steer_left": [KEY_A, KEY_LEFT],
	&"steer_right": [KEY_D, KEY_RIGHT],
	&"brake": [KEY_S, KEY_DOWN, KEY_SPACE],
	&"boost": [KEY_W, KEY_UP, KEY_SHIFT],      # rezerva pro KERS (Fáze 2)
	&"restart": [KEY_R, KEY_BACKSPACE],
	&"debug_toggle": [KEY_F1],
	&"pause": [KEY_ESCAPE, KEY_P],
}


func _enter_tree() -> void:
	# Každý dotyk se doručí hned, ne sloučený na konec snímku (menší zpoždění na mobilu).
	Input.use_accumulated_input = false
	for action: StringName in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for key: Key in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
