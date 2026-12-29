class_name CarView
extends Node3D
## Видимая машина: передаёт деформацию в шейдер, отрывает панели, бьёт стёкла.

signal glass_broken(pos: Vector3)
signal part_lost(pos: Vector3)

## На сколько метров должно исказиться место крепления, чтобы панель оторвалась.
const BREAK := {"bumper_f": 0.17, "bumper_r": 0.17, "hood": 0.42, "trunk": 0.36,
	"door_fl": 0.15, "door_fr": 0.15, "door_rl": 0.15, "door_rr": 0.15, "mirror_l": 0.05, "mirror_r": 0.05}

var car: SoftCar
var parts := {}
var part_slots := {}
var body_mat: ShaderMaterial
var glass_mat: ShaderMaterial
var wheel_nodes: Array[MeshInstance3D] = []
var disp := PackedVector3Array()
var panes := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var pane_slots := []
var debris: Array[Node3D] = []
var debris_root: Node3D
var proxy: AnimatableBody3D
var smoke: CPUParticles3D
var _shapes: Array[CollisionShape3D] = []
var _last_dents := -1
static var _wheel_cache := {}


func setup(c: SoftCar, color: Color, root: Node3D) -> void:
	car = c
	debris_root = root
	disp.resize(SoftCar.SLOTS)
	var s := c.spec
	var b := CarMesh.new(c)
	body_mat = ShaderMaterial.new()
	body_mat.shader = preload("res://car_body.gdshader")
	glass_mat = ShaderMaterial.new()
	glass_mat.shader = preload("res://car_glass.gdshader")
	var d: Array = s.doors
	var g: Array = s.glass
	for m: ShaderMaterial in [body_mat, glass_mat]:
		m.set_shader_parameter("car_dim", Vector4(s.L, s.W, s.H, s.clear))
		m.set_shader_parameter("glass_t", Vector4(g[0], g[1], g[2], g[3]))
		m.set_shader_parameter("doors_t", Vector4(d[0], d[1], d[2], 1.0 if s.has("cargo") else 0.0))
	body_mat.set_shader_parameter("paint", color)
	var truck: bool = s.wheel_r > 0.39
	body_mat.set_shader_parameter("axle", Vector4(s.front, s.front + s.wb, s.wheel_r, 0.05 if truck else 0.008))
	body_mat.set_shader_parameter("belt_y", Vector4(CarSpecs.belt(s, 0.1), CarSpecs.belt(s, s.L - 0.05), 0, 1.0 if s.has("bed") else 0.0))
	for nm: String in b.parts:
		var mi := MeshInstance3D.new()
		mi.mesh = b.parts[nm].mesh()
		mi.material_override = glass_mat if nm == "glass" else body_mat
		add_child(mi)
		parts[nm] = mi
	var key := "%s" % s.kind
	if not _wheel_cache.has(key):
		_wheel_cache[key] = CarMesh.wheel_mesh(s.wheel_r, s.wheel_w, truck)
	for i in 4:
		var w := MeshInstance3D.new()
		w.mesh = _wheel_cache[key]
		w.top_level = true
		add_child(w)
		wheel_nodes.append(w)
	_slots()
	_make_proxy()
	smoke = _make_smoke()
	add_child(smoke)
	sync()


func _slots() -> void:
	var f := func(is_: Array, js: Array, ks: Array) -> PackedInt32Array:
		var r := PackedInt32Array()
		for k: int in ks:
			for j: int in js:
				for i: int in is_:
					r.append(car.slot(i, j, k))
		return r
	part_slots = {
		"bumper_f": f.call([0, 1, 2, 3], [0, 1], [0, 1]), "bumper_r": f.call([0, 1, 2, 3], [0, 1], [7, 8]),
		"hood": f.call([0, 1, 2, 3], [1], [0, 1]), "trunk": f.call([0, 1, 2, 3], [1], [7, 8]),
		"door_fl": f.call([0], [0, 1], [2, 3, 4]), "door_fr": f.call([3], [0, 1], [2, 3, 4]),
		"door_rl": f.call([0], [0, 1], [4, 5]), "door_rr": f.call([3], [0, 1], [4, 5]),
		"mirror_l": f.call([0], [1], [2, 3]), "mirror_r": f.call([3], [1], [2, 3]),
	}
	var rk := []
	for k in SoftCar.NZ:
		if car.slot_node[car.slot(1, 2, k)] != car.slot_node[car.slot(1, 1, k)]:
			rk.append(k)
	var a: int = rk[0]
	var z: int = rk[-1]
	pane_slots = [
		[car.slot(0, 1, a - 1), car.slot(3, 1, a - 1), car.slot(0, 2, a), car.slot(3, 2, a)],
		[car.slot(0, 1, mini(z + 1, 8)), car.slot(3, 1, mini(z + 1, 8)), car.slot(0, 2, z), car.slot(3, 2, z)],
		[car.slot(0, 1, a - 1), car.slot(0, 1, a + 1), car.slot(0, 2, a), car.slot(0, 2, a + 1)],
		[car.slot(0, 1, z - 1), car.slot(0, 1, z), car.slot(0, 2, z - 1), car.slot(0, 2, z)],
		[car.slot(3, 1, a - 1), car.slot(3, 1, a + 1), car.slot(3, 2, a), car.slot(3, 2, a + 1)],
		[car.slot(3, 1, z - 1), car.slot(3, 1, z), car.slot(3, 2, z - 1), car.slot(3, 2, z)],
	]


## Кинематическая оболочка, которой машина толкает лёгкие предметы (Jolt).
func _make_proxy() -> void:
	proxy = AnimatableBody3D.new()
	proxy.sync_to_physics = false
	proxy.top_level = true
	proxy.collision_layer = 4
	proxy.collision_mask = 0
	for i in 2:
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		proxy.add_child(cs)
		_shapes.append(cs)
	add_child(proxy)


func _fit_proxy() -> void:
	for q in 2:
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for k in SoftCar.NZ:
			for j in ([0, 1] if q == 0 else [1, 2]):
				for i in SoftCar.NX:
					var sl := car.slot(i, j, k)
					if q == 1 and car.slot_node[car.slot(i, 2, k)] == car.slot_node[car.slot(i, 1, k)]:
						continue
					var p := car.rest_x[car.slot_node[sl]] + disp[sl]
					lo = lo.min(p)
					hi = hi.max(p)
		var g := SoftCar.SKIN
		(_shapes[q].shape as BoxShape3D).size = (hi - lo + Vector3.ONE * g * 2.0).max(Vector3.ONE * 0.2)
		_shapes[q].position = (hi + lo) * 0.5


func _make_smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 28
	p.lifetime = 2.2
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 18.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0, 0.6, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.6
	p.scale_amount_curve = Fx.grow()
	p.color = Color(0.75, 0.75, 0.78, 0.35)
	p.mesh = Fx.puff_mesh()
	p.color_ramp = Fx.fade()
	var s := car.spec
	p.position = Vector3(0, 0.95, -s.L * 0.5 + (0.6 if s.engine_pos == "front" else s.L - 0.8))
	return p


func sync() -> void:
	global_transform = car.frame
	car.displacements(disp)
	for m: ShaderMaterial in [body_mat, glass_mat]:
		m.set_shader_parameter("disp", disp)
	var dn := car.dents.size()
	if dn > 0:
		var a := car.dents.duplicate()
		var b := car.dent_dir.duplicate()
		a.resize(32)
		b.resize(32)
		for m: ShaderMaterial in [body_mat, glass_mat]:
			m.set_shader_parameter("dents", a)
			m.set_shader_parameter("dent_dir", b)
			m.set_shader_parameter("dent_count", dn)
	body_mat.set_shader_parameter("brake_on", 1.0 if car.brake > 0.05 else 0.0)
	body_mat.set_shader_parameter("reverse_on", 1.0 if car.gear < 0 else 0.0)
	for i in 4:
		if car.wheels[i].attached:
			wheel_nodes[i].global_transform = car.wheel_transform(i)
	proxy.global_transform = car.frame


## Вызывается раз в физический тик для неспящих машин.
func tick() -> void:
	sync()
	if car.tick_energy > 1.0:
		_fit_proxy()
		_check_parts()
		_check_glass()
	elif _last_dents < 0:
		_last_dents = 0
		_fit_proxy()
	for qi: int in car.wheel_lost:
		_drop_wheel(qi)
	car.wheel_lost.clear()
	smoke.emitting = car.engine_health < 0.75
	smoke.color = Color(0.8, 0.8, 0.82, 0.16).lerp(Color(0.16, 0.16, 0.16, 0.26), clampf(1.0 - car.engine_health * 2.0, 0, 1))


func _check_parts() -> void:
	for nm: String in part_slots:
		if not parts.has(nm):
			continue
		var m := 0.0
		# искажение самой панели, а не её сдвиг относительно салона
		var q: PackedInt32Array = part_slots[nm]
		for a in q.size():
			for b in range(a + 1, q.size()):
				var ra := car.rest_x[car.slot_node[q[a]]]
				var rb := car.rest_x[car.slot_node[q[b]]]
				m = maxf(m, absf((ra + disp[q[a]]).distance_to(rb + disp[q[b]]) - ra.distance_to(rb)))
		if m > BREAK[nm]:
			detach(nm)


func detach(nm: String) -> void:
	var mi: MeshInstance3D = parts[nm]
	parts.erase(nm)
	var sl: PackedInt32Array = part_slots[nm]
	var v := Vector3.ZERO
	for q in sl:
		v += car.vel[car.slot_node[q]]
	v /= sl.size()
	# панель остаётся такой же мятой: «замораживаем» параметры шейдера
	var mat := body_mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter("brake_on", 0.0)
	mat.set_shader_parameter("lamps_ok", Vector2.ZERO)
	var src: PackedVector3Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for i in range(0, src.size(), 4):
		lo = lo.min(src[i])
		hi = hi.max(src[i])
	var shift := Vector3.ZERO
	for q in sl:
		shift += disp[q]
	shift /= sl.size()
	var c := (lo + hi) * 0.5 + shift
	var size := (hi - lo).max(Vector3.ONE * 0.06)
	if nm.begins_with("bumper"):
		size.z = 0.3
	remove_child(mi)
	mi.material_override = mat
	mi.position = -c
	_spawn(mi, Transform3D(car.frame.basis, car.frame * c), size * 0.92, v, 8.0 if nm.begins_with("mirror") == false else 1.0)
	part_lost.emit(car.frame * c)
	if nm == "bumper_f":
		body_mat.set_shader_parameter("lamps_ok", Vector2(0.4, 1.0))


func _drop_wheel(qi: int) -> void:
	var w := wheel_nodes[qi]
	var t := w.global_transform
	var v := car.vel[car.wheels[qi].hub]
	remove_child(w)
	w.top_level = false
	w.transform = Transform3D()
	var rb := _spawn(w, t, Vector3(car.spec.wheel_w, car.spec.wheel_r * 2.0, 0), v, 20.0)
	rb.angular_velocity = -t.basis.x * car.wheels[qi].omega * 0.6
	part_lost.emit(t.origin)


func _spawn(vis: Node3D, t: Transform3D, size: Vector3, v: Vector3, mass: float) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.mass = mass
	rb.collision_layer = 8
	rb.collision_mask = 1 | 8
	var cs := CollisionShape3D.new()
	if size.z == 0.0:
		var cy := CylinderShape3D.new()
		cy.height = size.x
		cy.radius = size.y * 0.5
		cs.shape = cy
		cs.rotation.z = PI * 0.5
	else:
		var bx := BoxShape3D.new()
		bx.size = size
		cs.shape = bx
	rb.add_child(cs)
	rb.add_child(vis)
	debris_root.add_child(rb)
	rb.global_transform = t
	rb.linear_velocity = v * 0.9 + Vector3(randf_range(-1, 1), randf_range(0.6, 2.2), randf_range(-1, 1))
	rb.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	debris.append(rb)
	return rb


func _check_glass() -> void:
	var changed := false
	for i in 6:
		if panes[i] > 1.5:
			continue
		var q: Array = pane_slots[i]
		var m := 0.0
		for a in 4:
			for b in range(a + 1, 4):
				var pa := car.rest_x[car.slot_node[q[a]]]
				var pb := car.rest_x[car.slot_node[q[b]]]
				var l0 := pa.distance_to(pb)
				if l0 > 0.05:
					m = maxf(m, absf((pa + disp[q[a]]).distance_to(pb + disp[q[b]]) / l0 - 1.0))
		# лобовое — триплекс: долго держится в трещинах; боковые рассыпаются сразу
		var st := 0.0
		if m > (0.16 if i == 0 else 0.028): st = 2.0
		elif m > 0.010: st = 1.0
		if st > panes[i]:
			panes[i] = st
			changed = true
			if st > 1.5:
				var c := Vector3.ZERO
				for sl: int in q:
					c += car.x[car.slot_node[sl]] * 0.25
				glass_broken.emit(c)
	if changed:
		for m2: ShaderMaterial in [body_mat, glass_mat]:
			m2.set_shader_parameter("glass_ok_a", Vector4(panes[0], panes[1], panes[2], panes[3]))
			m2.set_shader_parameter("glass_ok_b", Vector4(panes[4], panes[5], 0, 0))


func clear_debris() -> void:
	for d in debris:
		if is_instance_valid(d):
			d.queue_free()
	debris.clear()
