class_name CarPreview
extends SubViewportContainer
## 3D náhled formule na otáčivé plošině (hlavní menu a garáž). Používá stejný model
## jako závod (CarModel3D), takže barvy v garáži odpovídají tomu, co jede na trati.

var _model: CarModel3D
var _pivot: Node3D
var _spin := true
var _angle := 0.6
var _drag := false


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.62, 0.7)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.8, 0.6)
	sun.light_energy = 1.4
	sun.rotation_degrees = Vector3(-35, 40, 0)
	vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.4, 0.6, 1.0)
	rim.light_energy = 0.8
	rim.rotation_degrees = Vector3(-15, -150, 0)
	vp.add_child(rim)

	var cam := Camera3D.new()
	cam.fov = 40.0
	vp.add_child(cam)
	cam.position = Vector3(7.0, 4.3, 8.6)
	cam.look_at_from_position(cam.position, Vector3(0, 1.75, 0))

	# Široký podstavec s fialovým prstencem pod plošinou.
	var base := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 3.8
	bc.bottom_radius = 4.0
	bc.height = 0.4
	base.mesh = bc
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.13, 0.14, 0.19)
	bm.metallic = 0.5
	bm.roughness = 0.5
	base.material_override = bm
	base.position.y = -0.32
	vp.add_child(base)
	var pring := MeshInstance3D.new()
	var ptor := TorusMesh.new()
	ptor.inner_radius = 3.75
	ptor.outer_radius = 3.9
	pring.mesh = ptor
	var prm := StandardMaterial3D.new()
	prm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	prm.albedo_color = Color(1.3, 0.35, 1.6)
	pring.material_override = prm
	pring.scale.y = 0.35
	pring.position.y = -0.4
	vp.add_child(pring)
	# Plošina s neonovým prstencem.
	var plate := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 3.4
	cyl.bottom_radius = 3.4
	cyl.height = 0.12
	plate.mesh = cyl
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.07, 0.07, 0.1)
	pm.metallic = 0.6
	pm.roughness = 0.35
	plate.material_override = pm
	plate.position.y = -0.06
	vp.add_child(plate)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 3.3
	tor.outer_radius = 3.45
	ring.mesh = tor
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.3, 0.7, 1.6)
	ring.material_override = rm
	ring.scale.y = 0.35
	vp.add_child(ring)

	_pivot = Node3D.new()
	vp.add_child(_pivot)
	set_colors(GameSettings.color_primary, GameSettings.color_secondary, GameSettings.color_helmet)


## Přestaví model v nových barvách.
func set_colors(primary: Color, secondary: Color, helmet: Color) -> void:
	if _model != null:
		_model.queue_free()
	_model = CarModel3D.new()
	_pivot.add_child(_model)
	var dummy := Car.new()
	_model.setup(dummy, primary, secondary, helmet)
	dummy.free()
	# Model sleduje simulaci jen v závodě; tady stojí a jen se otáčí.
	_model.car = null
	_model.preview_flames()
	_model.set_physics_process(false)
	_pivot.rotation.y = _angle


func _process(dt: float) -> void:
	if _spin and not _drag:
		_angle += dt * 0.5
	_pivot.rotation.y = _angle


func _gui_input(event: InputEvent) -> void:
	# Tažením prstem / myší lze auto otočit.
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed
	elif event is InputEventScreenTouch:
		_drag = (event as InputEventScreenTouch).pressed
	elif event is InputEventMouseMotion and _drag:
		_angle += (event as InputEventMouseMotion).relative.x * 0.012
	elif event is InputEventScreenDrag and _drag:
		_angle += (event as InputEventScreenDrag).relative.x * 0.012
