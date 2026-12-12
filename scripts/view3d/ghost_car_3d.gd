class_name GhostCar3D
extends Node3D
## Duch nejrychlejšího kola – poloprůhledný model, který přehrává zaznamenanou jízdu.
## Snímek: pozice (px), natočení, ujetá vzdálenost po trati (pro výšku a sklon).

const PX_TO_M := 0.1

var track: SplineTrack
var hidden_by_user := false
var pos := PackedVector2Array()
var heading := PackedFloat32Array()
var progress := PackedFloat32Array()


func setup(p_track: SplineTrack) -> void:
	track = p_track
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.45, 0.9, 1.0, 0.4)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_box(Vector3(4.5, 0.4, 1.9), Vector3(0, 0.25, 0), mat)
	_box(Vector3(1.5, 0.3, 1.7), Vector3(1.55, 0.3, 0), mat)
	_box(Vector3(1.7, 0.45, 1.3), Vector3(-0.25, 0.6, 0), mat)
	_box(Vector3(0.5, 0.05, 1.9), Vector3(2.3, 0.1, 0), mat)
	_box(Vector3(0.6, 0.06, 1.9), Vector3(-2.2, 1.1, 0), mat)
	for sx: float in [-1.45, 1.4]:
		for sz: float in [-0.95, 0.95]:
			_box(Vector3(0.75, 0.7, 0.35), Vector3(sx, 0.35, sz), mat)
	visible = false


func set_frames(p: PackedVector2Array, h: PackedFloat32Array, pr: PackedFloat32Array) -> void:
	pos = p
	heading = h
	progress = pr


func frame_count() -> int:
	return pos.size()


## Postaví ducha na snímek i (mimo rozsah => schovaný).
func show_frame(i: int) -> void:
	if i < 0 or i >= pos.size():
		visible = false
		return
	if hidden_by_user:
		visible = false
		return
	var o := progress[i]
	var y := track.get_height(o)
	var dh := track.get_height(o + 30.0) - track.get_height(o - 30.0)
	position = Vector3(pos[i].x * PX_TO_M, y, pos[i].y * PX_TO_M)
	basis = Basis(Vector3.UP, -heading[i]) * Basis(Vector3(0, 0, 1), atan2(dh, 6.0))
	visible = true


func _box(size: Vector3, p: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = p
	add_child(m)
