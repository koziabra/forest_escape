class_name Creature
extends Node3D
# Высокое чёрное существо. Стоит и смотрит: дышит, чуть покачивается, поворачивает голову за игроком.

const NECK := Vector3(0.002, 2.228, 0.151)
const EYES := [Vector3(0.024, 2.383, 0.366), Vector3(-0.044, 2.373, 0.365)]

var target: Node3D
var m := ShaderMaterial.new()
var em := ShaderMaterial.new()
var head := Node3D.new()
var yaw := 0.0
var pitch := 0.0
var t := 0.0
var blink := 4.0
var lit := 1.0              # яркость глаз


func _ready() -> void:
	var f := FileAccess.open("res://baked/creature.bin", FileAccess.READ)
	var n := f.get_32()
	var k := f.get_32()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v3(f.get_buffer(n * 12).to_float32_array())
	a[Mesh.ARRAY_NORMAL] = _v3(f.get_buffer(n * 12).to_float32_array())
	var uv := f.get_buffer(n * 8).to_float32_array()
	var u := PackedVector2Array()
	u.resize(n)
	for i in n:
		u[i] = Vector2(uv[i * 2], uv[i * 2 + 1])
	a[Mesh.ARRAY_TEX_UV] = u
	var c := f.get_buffer(n * 16).to_float32_array()
	var cc := PackedColorArray()
	cc.resize(n)
	for i in n:
		cc[i] = Color(c[i * 4], c[i * 4 + 1], c[i * 4 + 2], c[i * 4 + 3])
	a[Mesh.ARRAY_COLOR] = cc
	a[Mesh.ARRAY_INDEX] = f.get_buffer(k * 4).to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.shader = load("res://shaders/creature.gdshader")
	m.set_shader_parameter("noise_tex", load("res://textures/grime.png"))
	m.set_shader_parameter("neck", NECK)
	mesh.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	head.position = NECK
	add_child(head)
	em.shader = load("res://shaders/eye.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2(0.17, 0.17)
	q.material = em
	for e in EYES:
		var g := MeshInstance3D.new()
		g.mesh = q
		g.position = e - NECK + Vector3(0, 0, 0.004)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(g)


func _v3(f: PackedFloat32Array) -> PackedVector3Array:
	var o := PackedVector3Array()
	o.resize(f.size() / 3)
	for i in o.size():
		o[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	return o


# 0 — чернее темноты, 1 — видно в луче фонаря
func veil(v: float, dur: float) -> void:
	if dur <= 0.0:
		m.set_shader_parameter("seen", v)
		return
	create_tween().tween_method(func(x: float): m.set_shader_parameter("seen", x), 0.0, v, dur)


func eyes_pos() -> Vector3:
	return head.global_position + head.global_basis * Vector3(0, 0.17, 0.2)


func _process(dt: float) -> void:
	if not visible:
		return
	t += dt
	if target:
		var l := to_local(target.global_position) - NECK - Vector3(0, 0.17, 0)
		var k := 1.0 - exp(-dt * 1.6)      # голова поворачивается медленно, с опозданием
		yaw = lerp_angle(yaw, clampf(atan2(l.x, l.z), -1.2, 1.2), k)
		pitch = lerpf(pitch, clampf(-atan2(l.y, Vector2(l.x, l.z).length()), -0.5, 0.6), k)
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.10 * sin(t * 0.23) + 0.06))
	var s := Vector2(sin(t * 0.41) * 0.012, sin(t * 0.29 + 1.0) * 0.010)
	m.set_shader_parameter("head_rot", b)
	m.set_shader_parameter("breath", sin(t * 1.15))
	m.set_shader_parameter("sway", s)
	head.basis = b
	head.position = NECK + Vector3(s.x, 0, s.y) * 0.85
	blink -= dt
	if blink < -0.13:
		blink = randf_range(5.0, 11.0)
	em.set_shader_parameter("power", lit * (0.0 if blink < 0.0 else 1.0))
