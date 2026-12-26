class_name Creature
extends Node3D
# Высокое чёрное существо: 20 костей, позы считаются кодом. Умеет стоять и смотреть, идти сгорбившись,
# ползти на четвереньках и тянуть руки. Внутри модели y — вверх, лицо смотрит в +z.

const EYES := [Vector3(0.024, 2.383, 0.366), Vector3(-0.044, 2.373, 0.365)]
const ARM := [6, 13]        # плечо; дальше предплечье, кисть, пальцы
const LEG := [10, 17]       # бедро; дальше голень, стопа

var target: Node3D
var m := ShaderMaterial.new()
var em := ShaderMaterial.new()
var head := Node3D.new()
var sk := Skeleton3D.new()
var par := PackedInt32Array()
var J := PackedVector3Array()
var gp := PackedVector3Array()
var gr: Array[Basis] = []
var hunch := 0.0            # 0 — прямо, 1 — согнулось под потолком
var crawl := 0.0            # 1 — на четвереньках
var grab := 0.0             # 1 — руки тянутся к grab_at
var grab_at := Vector3.ZERO
var shiver := 0.0           # дрожь, когда на него светят
var turn := 1.6             # как быстро поворачивает голову
var limbs := []             # четыре опоры: левая нога, правая нога, левая рука, правая рука
var dist := 0.0
var last := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var t := 0.0
var blink := 4.0
var lit := 1.0              # яркость глаз
var noise := FastNoiseLite.new()
signal slap                 # ладонь или стопа ударила о землю


func _ready() -> void:
	noise.frequency = 1.0
	add_child(sk)
	var f := FileAccess.open("res://baked/creature.bin", FileAccess.READ)
	var n := f.get_32()
	var k := f.get_32()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var ps := f.get_buffer(n * 12).to_float32_array()
	var ns := f.get_buffer(n * 12).to_float32_array()
	a[Mesh.ARRAY_VERTEX] = _v3(ps)
	a[Mesh.ARRAY_NORMAL] = _v3(ns)
	a[Mesh.ARRAY_CUSTOM0] = ps      # форма в покое: по ней ложится фактура кожи
	a[Mesh.ARRAY_CUSTOM1] = ns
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
	a[Mesh.ARRAY_BONES] = f.get_buffer(n * 16).to_int32_array()
	a[Mesh.ARRAY_WEIGHTS] = f.get_buffer(n * 16).to_float32_array()
	a[Mesh.ARRAY_INDEX] = f.get_buffer(k * 4).to_int32_array()
	for i in f.get_32():
		par.append(f.get_buffer(4).decode_s32(0))
		J.append(_v3(f.get_buffer(12).to_float32_array())[0])
		gp.append(J[i])
		gr.append(Basis.IDENTITY)
		sk.add_bone("b%d" % i)
		if par[i] >= 0:
			sk.set_bone_parent(i, par[i])
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, J[i] - (J[par[i]] if par[i] >= 0 else Vector3.ZERO)))
	sk.reset_bone_poses()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	m.shader = load("res://shaders/creature.gdshader")
	m.set_shader_parameter("noise_tex", load("res://textures/grime.png"))
	mesh.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	sk.add_child(mi)
	mi.skin = sk.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	add_child(head)
	em.shader = load("res://shaders/eye.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2(0.17, 0.17)
	q.material = em
	for e in EYES:
		var g := MeshInstance3D.new()
		g.mesh = q
		g.position = e - J[5] + Vector3(0, 0, 0.004)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(g)
	for i in 4:
		limbs.append({"pos": Vector3.ZERO, "from": Vector3.ZERO, "up": false, "ph": [0.05, 0.55, 0.5, 0.0][i]})
	plant()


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
	return head.global_transform * (Vector3(-0.01, 2.378, 0.366) - J[5])


# поставить на место, лицом к точке
func stand_at(p: Vector3, to: Vector3) -> void:
	position = p
	rotation = Vector3(0, atan2(to.x - p.x, to.z - p.z), 0)
	plant()


# все опоры — в исходное положение
func plant() -> void:
	last = global_position
	vel = Vector3.ZERO
	for i in 4:
		limbs[i].pos = _home(i)
		limbs[i].up = false


func _home(i: int) -> Vector3:
	var q: Vector3
	var sd := 1.0 - (i % 2) * 2.0
	if i < 2:
		q = J[LEG[i] + 2].lerp(Vector3(sd * 0.42, 0.10, -0.62), crawl)
	else:
		q = Vector3(sd * 0.40, 0.05, 0.52)
	var g := global_transform * Vector3(q.x, 0, q.z)
	return Vector3(g.x, _floor(g) + q.y, g.z)


func _floor(q: Vector3) -> float:
	if not is_inside_tree():
		return global_position.y
	var y := global_position.y
	var r := PhysicsRayQueryParameters3D.create(Vector3(q.x, y + 0.7, q.z), Vector3(q.x, y - 0.8, q.z))
	r.collision_mask = 1
	var h := get_world_3d().direct_space_state.intersect_ray(r)
	return h.position.y if h and h.position.y < y + 0.55 else y


func _frame(d: Vector3, pole: Vector3) -> Basis:
	var y := d.normalized()
	var x := y.cross(pole)
	x = x.normalized() if x.length() > 1e-5 else y.cross(Vector3(0.31, 0.77, 0.55)).normalized()
	return Basis(x, y, x.cross(y))


func _bone(i: int, r: Basis) -> void:
	gr[i] = r
	gp[i] = gp[par[i]] + gr[par[i]] * (J[i] - J[par[i]])


func _limb(a: int, to: Vector3, pole: Vector3) -> void:
	var b := a + 1
	var c := a + 2
	var l1 := J[b].distance_to(J[a])
	var l2 := J[c].distance_to(J[b])
	var r0 := (J[c] - J[a]).normalized()
	var p0 := J[b] - J[a]
	p0 = (p0 - r0 * p0.dot(r0)).normalized()
	var d := to - gp[a]
	var ln := clampf(d.length(), absf(l1 - l2) + 0.05, (l1 + l2) * 0.997)
	d = d.normalized()
	var pl := (pole - d * pole.dot(d)).normalized()
	var x := (ln * ln + l1 * l1 - l2 * l2) / (2.0 * ln)
	gr[a] = _frame(d * x + pl * sqrt(maxf(l1 * l1 - x * x, 0.0)), pl) * _frame(J[b] - J[a], p0).transposed()
	gp[b] = gp[a] + d * x + pl * sqrt(maxf(l1 * l1 - x * x, 0.0))
	gr[b] = _frame(gp[a] + d * ln - gp[b], pl) * _frame(J[c] - J[b], p0).transposed()
	gp[c] = gp[a] + d * ln


func _process(dt: float) -> void:
	if not visible:
		last = global_position
		return
	t += dt
	var mv := global_position - last
	last = global_position
	mv.y = 0.0
	if mv.length() > 1.0:
		plant()
		mv = Vector3.ZERO
	vel = vel.lerp(mv / maxf(dt, 0.001), 1.0 - exp(-dt * 12.0))
	var sp := vel.length()
	_steps(mv.length(), sp)
	var inv := global_transform.affine_inverse()
	var go := clampf(sp, 0.0, 1.0)
	# туловище
	var ph := dist / _stride() * TAU
	var sh := Vector3(noise.get_noise_2d(t * 26.0, 1), noise.get_noise_2d(t * 26.0, 5), noise.get_noise_2d(t * 26.0, 9)) * 0.02 * shiver
	var hc := maxf(hunch - crawl, 0.0)
	var pel := Vector3(sin(t * 0.41) * 0.008, 0, sin(t * 0.29 + 1.0) * 0.007) * (1.0 - crawl) + sh
	pel += Vector3(0, -0.30, -0.16) * hc + Vector3(0, -0.68, -0.50) * crawl
	pel += Vector3(sin(ph) * 0.045, absf(sin(ph)) * 0.035 - 0.05, 0) * go
	gp[0] = J[0] + pel
	var tw := sin(ph) * 0.14 * go
	var bend := [0.12, 0.36, 0.66, 0.92, 1.05]
	var flat := [1.02, 1.22, 1.34, 0.95, 0.35]
	var br := sin(t * 1.15) * 0.012
	for i in 5:
		var an: float = bend[i] * hc + flat[i] * crawl + br * i * 0.4
		var r := Basis(Vector3.UP, tw * (1.0 if i > 0 else -1.0)) * Basis(Vector3.RIGHT, an)
		if i == 0:
			gr[0] = r
		else:
			_bone(i, r)
	# голова смотрит на цель, с опозданием
	gp[5] = gp[4] + gr[4] * (J[5] - J[4])
	if target:
		var l := inv * target.global_position - gp[5] - Vector3(0, 0.09, 0)
		var k := 1.0 - exp(-dt * turn)
		yaw = lerp_angle(yaw, clampf(atan2(l.x, l.z), -1.35, 1.35), k)
		pitch = lerpf(pitch, clampf(-atan2(l.y, Vector2(l.x, l.z).length()), -0.7, 0.8), k)
	var jerk := noise.get_noise_2d(t * 0.9, 40.0)
	gr[5] = Basis.from_euler(Vector3(pitch, yaw, 0.10 * sin(t * 0.23) + 0.06 + 0.5 * maxf(jerk - 0.15, 0.0) * (crawl + hunch) + sh.x * 6.0))
	# ноги
	for s in 2:
		var sd := 1.0 - s * 2.0
		var a: int = LEG[s]
		_bone(a, gr[0])
		_limb(a, inv * (limbs[s].pos as Vector3), Vector3(sd * (0.25 + 1.0 * crawl), 0.9 * crawl, 1.0 - 0.6 * crawl))
		gr[a + 2] = Basis(Vector3.RIGHT, 0.55 * crawl + (0.5 if limbs[s].up else 0.0) * go)
	# руки
	for s in 2:
		var sd := 1.0 - s * 2.0
		var a: int = ARM[s]
		var ce := maxf(crawl, grab)
		_bone(a, gr[2])
		var fl: Vector3 = inv * (limbs[2 + s].pos as Vector3)
		var rest: Vector3 = J[a + 2] + pel * 0.6 + Vector3(0, -0.35 * hc, 0.22 * hc) + Vector3(0, 0, sin(ph + PI * s) * 0.16 * go) + gr[2] * (J[a] - J[2]) - (J[a] - J[2])
		var f0 := (J[a + 3] - J[a + 2]).normalized()
		var n0 := Vector3(-sd, 0, 0)
		var to := rest.lerp(fl + Vector3(0, 0.10, -0.03), crawl)
		var fd := f0.slerp(Vector3(sd * 0.25, -0.25, 1).normalized(), crawl)
		var nn := n0.slerp(Vector3(-sd * 0.05, -1, 0).normalized(), crawl)
		var pole := Vector3(sd * 0.3, 0, -1).lerp(Vector3(sd, 0.9, -0.3), crawl)
		var curl := 0.0
		if grab > 0.0:
			var g := inv * grab_at + Vector3(sd * 0.17, -0.02 + 0.05 * sin(t * 7.0 + s), -0.12)
			to = to.lerp(g, smoothstep(0.0, 1.0, grab))
			fd = fd.slerp(Vector3(-sd * 0.15, 0.75, 0.65).normalized(), grab)
			nn = nn.lerp(Vector3(-sd * 0.5, -0.4, 0.8), grab)
			pole = pole.lerp(Vector3(sd, -0.5, -0.2), grab)
			curl = 0.5 * grab
		_limb(a, to, pole)
		gr[a + 2] = Basis(_frame(fd, nn) * _frame(f0, n0).transposed()) if ce > 0.0 or hc > 0.0 or go > 0.0 else gr[a + 1]
		gp[a + 3] = gp[a + 2] + gr[a + 2] * (J[a + 3] - J[a + 2])
		gr[a + 3] = gr[a + 2] * Basis(f0.cross(n0).normalized(), curl + 0.12 * sin(t * 1.7 + s) * hc)
	for i in par.size():
		var pr := par[i]
		if pr < 0:
			sk.set_bone_pose_position(i, gp[i])
			sk.set_bone_pose_rotation(i, gr[i].get_rotation_quaternion())
		else:
			var ib := gr[pr].transposed()
			sk.set_bone_pose_position(i, ib * (gp[i] - gp[pr]))
			sk.set_bone_pose_rotation(i, (ib * gr[i]).get_rotation_quaternion())
	head.transform = Transform3D(gr[5], gp[5])
	m.set_shader_parameter("breath", sin(t * 1.15) + shiver * sin(t * 9.0))
	blink -= dt
	if blink < -0.13:
		blink = randf_range(5.0, 11.0)
	em.set_shader_parameter("power", lit * (0.0 if blink < 0.0 else 1.0))


func _stride() -> float:
	return lerpf(1.9, 1.5, crawl)      # метров на полный цикл


# опоры стоят на месте, пока тело идёт, и по очереди переставляются
func _steps(d: float, sp: float) -> void:
	if sp < 0.12:
		for i in 4:
			if limbs[i].up:
				limbs[i].up = false
				limbs[i].pos.y = _home(i).y
		return
	dist += d
	var st := _stride()
	for i in 4:
		var l: Dictionary = limbs[i]
		var u := fposmod(dist / st + l.ph, 1.0)
		var home := _home(i)
		if u > 0.6:
			if not l.up:
				l.up = true
				l.from = l.pos
			var k := (u - 0.6) / 0.4
			var goal := home + vel / sp * st * 0.30
			goal.y = _floor(goal) + (0.095 if i < 2 else 0.05)
			l.pos = (l.from as Vector3).lerp(goal, smoothstep(0.0, 1.0, k)) + Vector3(0, sin(k * PI) * 0.16, 0)
		else:
			if l.up:
				l.up = false
				l.pos.y = _floor(l.pos) + (0.095 if i < 2 else 0.05)
				if i < 2 or crawl > 0.5:
					slap.emit()
			if (l.pos as Vector3).distance_to(home) > st * 0.7:
				l.pos = home
