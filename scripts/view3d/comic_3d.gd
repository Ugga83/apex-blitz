extends RefCounted
## Komiksový 3D styl převzatý ze hry Hvězdný Odkaz (Darkstar): toon světlo (ostrý přechod
## světlo/stín, ostrý odlesk) a inkoustová linka metodou inverted hull jako next_pass.
## Linka se vypíná společně s komiksovým průchodem (F6 / Nastavení) přes set_enabled().

const INK := Color(0.024, 0.04, 0.11)
const PX := 3.0

static var _outline: ShaderMaterial


static func outline_material() -> ShaderMaterial:
	if _outline == null:
		_outline = ShaderMaterial.new()
		_outline.shader = load("res://resources/outline.gdshader")
		_outline.set_shader_parameter("ink", INK)
		_outline.set_shader_parameter("px", PX)
		_outline.set_shader_parameter("ref_h", 720.0)
		_outline.set_shader_parameter("max_w", 0.12)
		# Sloučené meshe (karoserie z mnoha kvádrů): linka po normálách, ne od středu tvaru.
		_outline.set_shader_parameter("smooth_k", 0.0)
		_outline.render_priority = -1
	return _outline


static func set_enabled(on: bool, px := PX) -> void:
	outline_material().set_shader_parameter("px", px if on else 0.0)


## Toon světlo (a volitelně inkoustová linka) pro pevný materiál; vrací stejný materiál.
static func toon(m: StandardMaterial3D, outline := true) -> StandardMaterial3D:
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.roughness = lerpf(0.04, 0.3, clampf(m.roughness, 0.0, 1.0))
	m.metallic = m.metallic * 0.0
	m.metallic_specular = 0.8
	if outline:
		m.next_pass = outline_material()
	return m
