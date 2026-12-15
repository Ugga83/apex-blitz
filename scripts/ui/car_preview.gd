class_name CarPreview
extends SubViewportContainer
## 3D náhled formule na otáčivé plošině (hlavní menu a garáž). Používá stejný model
## jako závod (CarModel3D), takže barvy v garáži odpovídají tomu, co jede na trati.

var _model: CarModel3D
var _pivot: Node3D
var _spin := true
var _angle := 0.6
var _drag := false
var _cam: Camera3D
var _t := 0.0
var _spin_ring: Node3D
## Zleva zabraná šířka (px): kontejner je přes celé okno, aby se podstavec neořízl,
## a auto se kamerou posune doprava od panelu.
var left_pad := 0.0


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

	# Záběr trochu zespodu = formule působí větší a výraznější.
	_cam = Camera3D.new()
	_cam.fov = 38.0
	vp.add_child(_cam)
	_cam.look_at_from_position(Vector3(8.4, 3.0, 9.6), Vector3(1.0, 1.5, 0))
	# Barevné světlo zespodu zdůrazní neon, shora chladný reflektor se stínem pod autem.
	var under := OmniLight3D.new()
	under.light_color = Color(0.85, 0.3, 1.0)
	under.light_energy = 2.2
	under.omni_range = 7.0
	under.position = Vector3(0, 0.5, 0)
	vp.add_child(under)
	var spot := SpotLight3D.new()
	spot.light_color = Color(0.75, 0.88, 1.0)
	spot.light_energy = 5.0
	spot.spot_range = 16.0
	spot.spot_angle = 30.0
	spot.position = Vector3(0, 9.0, 0)
	spot.rotation_degrees = Vector3(-90, 0, 0)
	vp.add_child(spot)
	# Zářící sloupy světla kolem plošiny (průhledné válce).
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var beam := MeshInstance3D.new()
		var bm2 := CylinderMesh.new()
		bm2.top_radius = 0.05
		bm2.bottom_radius = 0.11
		bm2.height = 6.0
		beam.mesh = bm2
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.albedo_color = Color(0.35, 0.8, 1.0, 0.16) if i % 2 == 0 else Color(0.95, 0.35, 1.0, 0.16)
		beam.material_override = bmat
		beam.position = Vector3(cos(a) * 4.2, 2.7, sin(a) * 4.2)
		vp.add_child(beam)
	# Jiskry a prach vznášející se nad plošinou.
	var sparks := CPUParticles3D.new()
	sparks.amount = 40
	sparks.lifetime = 5.0
	sparks.preprocess = 5.0
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 4.0
	sparks.direction = Vector3.UP
	sparks.spread = 20.0
	sparks.initial_velocity_min = 0.2
	sparks.initial_velocity_max = 0.6
	sparks.gravity = Vector3.ZERO
	sparks.position = Vector3(0, 0.3, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.025
	sm.height = 0.05
	sm.radial_segments = 6
	sm.rings = 3
	sparks.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.4, 0.9, 0.6)
	sparks.material_override = smat
	vp.add_child(sparks)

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

	_spin_ring = Node3D.new()
	vp.add_child(_spin_ring)
	for i in 8:
		var seg := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.9, 0.04, 0.12)
		seg.mesh = sb
		var smt := StandardMaterial3D.new()
		smt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smt.albedo_color = Color(1.6, 0.4, 1.7) if i % 2 == 0 else Color(0.3, 1.2, 1.7)
		seg.material_override = smt
		var sa := TAU * i / 8.0
		seg.position = Vector3(cos(sa) * 3.0, 0.02, sin(sa) * 3.0)
		seg.rotation.y = -sa + PI * 0.5
		_spin_ring.add_child(seg)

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
	_t += dt
	_spin_ring.rotation.y = -_t * 0.35
	# Jemné vznášení kamery (živý záběr).
	_cam.look_at_from_position(Vector3(8.4 + sin(_t * 0.4) * 0.35, 3.0 + sin(_t * 0.55) * 0.15, 9.6),
		Vector3(1.0, 1.5, 0))
	# Střed záběru se posune o polovinu zabrané šířky (vzdálenost auta od kamery je asi 12,3 m).
	var world_per_px := 2.0 * 12.3 * tan(deg_to_rad(_cam.fov * 0.5)) / maxf(size.y, 1.0)
	_cam.h_offset = -left_pad * 0.5 * world_per_px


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
