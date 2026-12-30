extends Node3D
# Следы лыж на снегу: ленты, которые дописываются по мере движения.

const SEG := 70
const MAX_CHUNKS := 56
var terrain: Node3D
var material: ShaderMaterial
var _pts := [[], []]
var _cur: Array = [null, null]
var _old: Array = []


func _ready() -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/track.gdshader")


func clear() -> void:
	for c in get_children():
		c.queue_free()
	_old.clear()
	_pts = [[], []]
	_cur = [null, null]


func lift(i: int) -> void:
	_pts[i] = []
	_cur[i] = null


func add(i: int, tf: Transform3D, vel: Vector3, depth: float) -> void:
	var p := tf.origin
	var list: Array = _pts[i]
	if not list.is_empty() and p.distance_squared_to(list[-1][0]) < 0.12:
		return
	if vel.length_squared() < 0.04:
		return
	var n: Vector3 = terrain.normal(p.x, p.z)
	var dir := (vel - n * vel.dot(n)).normalized()
	var side := dir.cross(n).normalized()
	# При скольжении боком след шире
	var f := -tf.basis.z
	var w := clampf(absf(f.dot(side)) * 0.75 + 0.055, 0.055, 0.85)
	list.append([p, side * w, n, depth])
	if list.size() < 2:
		return
	if _cur[i] == null:
		var mi := MeshInstance3D.new()
		mi.mesh = ArrayMesh.new()
		mi.material_override = material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_cur[i] = mi
		_old.append(mi)
		if _old.size() > MAX_CHUNKS:
			_old.pop_front().queue_free()
	_rebuild(_cur[i].mesh, list)
	if list.size() >= SEG:
		_pts[i] = [list[-1]]
		_cur[i] = null


func _rebuild(m: ArrayMesh, list: Array) -> void:
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	for q: Array in list:
		for sd: float in [-1.0, 0.0, 1.0]:
			var p: Vector3 = q[0] + q[1] * sd
			p.y = terrain.height(p.x, p.z) + 0.022
			v.append(p)
			nn.append((q[2] + (q[1] as Vector3).normalized() * -sd * 0.35).normalized())
			u.append(Vector2(sd * 0.5 + 0.5, 0))
			c.append(Color(1, 1, 1, q[3]))
	var idx := PackedInt32Array()
	for k in list.size() - 1:
		for e in 2:
			var a := k * 3 + e
			idx.append_array([a, a + 3, a + 1, a + 1, a + 3, a + 4])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
