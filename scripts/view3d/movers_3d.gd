extends Node3D
## Pohyblivé objekty prostředí: kroužící vzducholodě, vrtulníky a ponorka, točící se větrníky.
## Jen vzhled; meshe staví WorldView3D z nature.glb.

var _orbits: Array = []  # [uzel, střed, poloměr, úhlová rychlost, fáze]
var _spins: Array = []   # [uzel, lokální osa, rad/s]
var _time := 0.0


## Uzel krouží vodorovně kolem středu; příď modelu (+X) míří po směru letu.
func orbit(node: Node3D, center: Vector3, radius: float, speed: float, phase: float) -> void:
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	_orbits.append([node, center, radius, speed / radius, phase])


func spin(node: Node3D, axis: Vector3, speed: float) -> void:
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_spins.append([node, axis, speed])


func _process(dt: float) -> void:
	_time += dt
	for o: Array in _orbits:
		var a: float = o[4] + _time * float(o[3])
		var node: Node3D = o[0]
		node.position = (o[1] as Vector3) + Vector3(cos(a), 0.0, sin(a)) * float(o[2]) \
			+ Vector3.UP * sin(_time * 0.7 + float(o[4])) * 1.2
		node.rotation.y = -a - PI / 2.0
	for s: Array in _spins:
		(s[0] as Node3D).rotate_object_local(s[1], float(s[2]) * dt)
