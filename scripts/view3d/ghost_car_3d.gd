class_name GhostCar3D
extends Node3D
## Duch nejrychlejšího kola – poloprůhledný model, který přehrává zaznamenanou jízdu.
## Snímek: pozice (px), natočení, ujetá vzdálenost po trati (pro výšku a sklon).

const PX_TO_M := 0.1
## Online ghost se posílá po každém STRIDE-tém fyzikálním ticku (15 Hz) a při přehrávání se interpoluje.
const NET_STRIDE := 4

var track: SplineTrack
var hidden_by_user := false
## Kolik fyzikálních ticků připadá na jeden uložený snímek (1 = záznam v plném taktu).
var stride := 1
var pos := PackedVector2Array()
var heading := PackedFloat32Array()
var progress := PackedFloat32Array()
var _mat: StandardMaterial3D


func setup(p_track: SplineTrack, color := Color(0.45, 0.9, 1.0, 0.16)) -> void:
	track = p_track
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat = mat
	_box(Vector3(4.5, 0.4, 1.9), Vector3(0, 0.25, 0), mat)
	_box(Vector3(1.5, 0.3, 1.7), Vector3(1.55, 0.3, 0), mat)
	_box(Vector3(1.7, 0.45, 1.3), Vector3(-0.25, 0.6, 0), mat)
	_box(Vector3(0.5, 0.05, 1.9), Vector3(2.3, 0.1, 0), mat)
	_box(Vector3(0.6, 0.06, 1.9), Vector3(-2.2, 1.1, 0), mat)
	for sx: float in [-1.45, 1.4]:
		for sz: float in [-0.95, 0.95]:
			_box(Vector3(0.75, 0.7, 0.35), Vector3(sx, 0.35, sz), mat)
	visible = false


## Změní barvu (a průhlednost) ducha.
func set_color(c: Color) -> void:
	if _mat != null:
		_mat.albedo_color = c


func set_frames(p: PackedVector2Array, h: PackedFloat32Array, pr: PackedFloat32Array, p_stride := 1) -> void:
	pos = p
	heading = h
	progress = pr
	stride = maxi(p_stride, 1)


## Počet fyzikálních ticků, které duch přehraje.
func frame_count() -> int:
	return 0 if pos.is_empty() else (pos.size() - 1) * stride + 1


## Postaví ducha na fyzikální tick i (mimo rozsah => schovaný). Řidší záznam se interpoluje.
func show_frame(i: int) -> void:
	show_at(float(i))


## Jako show_frame, ale na libovolném (necelém) ticku: přehrávání zpomalené/zrychlené (cílový duch medaile).
func show_at(f: float) -> void:
	if f < 0.0 or f > float(frame_count() - 1) or pos.is_empty() or hidden_by_user:
		visible = false
		return
	var fi := f / float(stride)
	var a := mini(int(fi), pos.size() - 1)
	var b := mini(a + 1, pos.size() - 1)
	var t := fi - float(a)
	var o := lerpf(progress[a], progress[b], t)
	var p := pos[a].lerp(pos[b], t)
	var h := lerp_angle(heading[a], heading[b], t)
	var y := track.get_height(o) + track.bank_dy_at(o, p)
	var dh := track.get_height(o + 30.0) - track.get_height(o - 30.0)
	position = Vector3(p.x * PX_TO_M, y, p.y * PX_TO_M)
	basis = Basis(Vector3.UP, -h) * Basis(Vector3(0, 0, 1), atan2(dh, 6.0)) \
		* Basis(Vector3(1, 0, 0), track.get_bank(o))
	visible = true


## Zakóduje záznam jízdy pro server: "<krok>:<base64 float32 [x, y, natočení, ujetá vzdálenost]*N>".
## Záznam se zředí na každý NET_STRIDE-tý tick (poslední snímek zůstane zachován).
static func encode(p: PackedVector2Array, h: PackedFloat32Array, pr: PackedFloat32Array) -> String:
	var n := p.size()
	if n < 2:
		return ""
	var out := PackedFloat32Array()
	var i := 0
	while i < n:
		out.append_array(PackedFloat32Array([p[i].x, p[i].y, h[i], pr[i]]))
		if i == n - 1:
			break
		i = mini(i + NET_STRIDE, n - 1)
	return "%d:%s" % [NET_STRIDE, Marshalls.raw_to_base64(out.to_byte_array())]


## Opak `encode`. Vrací {"pos","head","prog","stride"} nebo prázdný slovník při chybném záznamu.
static func decode(s: String) -> Dictionary:
	var sep := s.find(":")
	if sep < 1:
		return {}
	var step := s.substr(0, sep).to_int()
	var raw := Marshalls.base64_to_raw(s.substr(sep + 1))
	if step < 1 or raw.size() < 32 or raw.size() % 16 != 0:
		return {}
	var f := raw.to_float32_array()
	var n := f.size() / 4
	var p := PackedVector2Array()
	var h := PackedFloat32Array()
	var pr := PackedFloat32Array()
	for k in n:
		p.append(Vector2(f[k * 4], f[k * 4 + 1]))
		h.append(f[k * 4 + 2])
		pr.append(f[k * 4 + 3])
	return {"pos": p, "head": h, "prog": pr, "stride": step}


func _box(size: Vector3, p: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = p
	add_child(m)
