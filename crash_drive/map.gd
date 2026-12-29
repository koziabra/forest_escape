class_name GameMap
extends World
## Карта: полоса препятствий с отметками, краш-полигон, вышка и трамплины.
## Каждое препятствие добавляется сразу в три места: физика мягких тел,
## физика Godot (для обломков) и картинка.

const BUMP := Rect2(-7, -32, 14, 28)     # волнистый участок (x, z, ширина, длина)
const ICE := Rect2(52, 12, 16, 34)

var mats := {}
var props: Array[RigidBody3D] = []
var _prop_home: Array[Transform3D] = []
var _prop_v := PackedVector3Array()
var gates: Array[Dictionary] = []         # отметки полосы: pos, dir
var spawns: Array[Dictionary] = []
var parked_spots: Array[Array] = []       # [номер машины, Transform3D]
var _anim: Array[Dictionary] = []
var _time := 0.0


func _ready() -> void:
	ground_max = 0.4
	_env()
	_ground()
	_course()
	_crash_lab()
	_tower()
	_border()


# ------------------------------------------------------------------ рельеф

func ground_h(gx: float, gz: float) -> float:
	if gx < BUMP.position.x or gx > BUMP.end.x or gz < BUMP.position.y or gz > BUMP.end.y:
		return 0.0
	var e := minf(minf(gx - BUMP.position.x, BUMP.end.x - gx) / 1.5, minf(gz - BUMP.position.y, BUMP.end.y - gz) / 3.0)
	return clampf(e, 0.0, 1.0) * (0.19 + 0.11 * sin(gz * 1.5 + (0.9 if gx > 0.0 else 0.0) * clampf(absf(gx), 0, 1)) + 0.07 * sin(gx * 1.3 + gz * 0.7))


func ground_n(gx: float, gz: float) -> Vector3:
	if gx < BUMP.position.x or gx > BUMP.end.x or gz < BUMP.position.y or gz > BUMP.end.y:
		return Vector3.UP
	var h := ground_h(gx, gz)
	return Vector3((h - ground_h(gx + 0.1, gz)) * 10.0, 1.0, (h - ground_h(gx, gz + 0.1)) * 10.0).normalized()


func is_flat(b: AABB) -> bool:
	return not BUMP.intersects(Rect2(b.position.x, b.position.z, b.size.x, b.size.z))


func ground_mu(gx: float, gz: float) -> float:
	if ICE.has_point(Vector2(gx, gz)):
		return 0.24
	if absf(gx) < 8.0 or (gx > 50.0 and gx < 70.0) or (gx < -28.0 and gx > -112.0) or (gz < -122.0 and gx > -8.0 and gx < 70.0) or (gz > 118.0 and gz < 146.0):
		return 1.0
	return 0.62


# --------------------------------------------------------------- заготовки

func mat(kind: int, tint := Color.WHITE, stripes := 0.0) -> ShaderMaterial:
	var key := "%d %s %f" % [kind, tint, stripes]
	if not mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://ground.gdshader")
		m.set_shader_parameter("kind", kind)
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("stripes", stripes)
		mats[key] = m
	return mats[key]


func box(t: Transform3D, size: Vector3, m: Material, mu := 1.0, solid := true) -> Prim:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = m
	mi.mesh = bm
	mi.transform = t
	add_child(mi)
	if not solid:
		return null
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	mi.add_child(b)
	var p := add_prim(t, size * 0.5, false, mu)
	p.node = mi
	return p


func at(px: float, py: float, pz: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(px, py, pz))


func cyl(t: Transform3D, r: float, height: float, m: Material) -> Prim:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = height
	c.radial_segments = 24
	c.material = m
	mi.mesh = c
	mi.transform = t
	add_child(mi)
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = height
	cs.shape = sh
	b.add_child(cs)
	mi.add_child(b)
	var p := add_prim(t, Vector3(r, height * 0.5, r), true)
	p.node = mi
	return p


## Наклонная плита от точки a до точки b (по верхней поверхности).
func slab(a: Vector3, b: Vector3, width: float, m: Material, thick := 0.6) -> Prim:
	var d := b - a
	var z := -d.normalized()
	var rx := Vector3.UP.cross(z).normalized()
	var up := z.cross(rx)
	return box(Transform3D(Basis(rx, up, z), (a + b) * 0.5 - up * thick * 0.5), Vector3(width, thick, d.length()), m)


func _pad(r: Rect2, m: Material, y := 0.012) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = r.size
	pm.material = m
	mi.mesh = pm
	mi.position = Vector3(r.get_center().x, y, r.get_center().y)
	add_child(mi)


func _sign(text: String, pos: Vector3, yaw: float, size := 0.012) -> void:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = size
	l.font_size = 96
	l.outline_size = 24
	l.position = pos
	l.rotation.y = yaw
	add_child(l)


func _prop(pos: Vector3, mesh: Mesh, shape: Shape3D, mass: float) -> void:
	var rb := RigidBody3D.new()
	rb.mass = mass
	rb.collision_layer = 2
	rb.collision_mask = 1 | 2 | 4
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var cs := CollisionShape3D.new()
	cs.shape = shape
	rb.add_child(cs)
	rb.add_child(mi)
	rb.position = pos
	rb.can_sleep = true
	add_child(rb)
	rb.sleeping = true
	props.append(rb)
	_prop_home.append(rb.transform)
	_prop_v.append(Vector3.ZERO)


func _color(c: Color, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _env() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.20, 0.38, 0.66)
	sm.sky_horizon_color = Color(0.72, 0.76, 0.78)
	sm.ground_horizon_color = Color(0.60, 0.62, 0.60)
	sm.ground_bottom_color = Color(0.50, 0.54, 0.54)
	sm.sun_angle_max = 8.0
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	e.fog_light_color = Color(0.68, 0.74, 0.80)
	e.fog_density = 0.0011
	e.fog_sky_affect = 0.0
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -128, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.06
	add_child(sun)


func _ground() -> void:
	_pad(Rect2(-600, -600, 1200, 1200), mat(0), 0.0)
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(400, 2, 400)
	cs.shape = sh
	cs.position.y = -1
	b.add_child(cs)
	add_child(b)
	var road := mat(1)
	_pad(Rect2(-8, -140, 16, 286), road)
	_pad(Rect2(8, -140, 62, 18), road)
	_pad(Rect2(50, -122, 20, 268), road)
	_pad(Rect2(-112, 118, 120, 28), road)
	_pad(Rect2(8, 118, 42, 28), road)
	_pad(Rect2(-76, -110, 48, 228), road)
	_pad(Rect2(-112, -60, 20, 178), road)
	_pad(ICE, mat(4), 0.02)
	# волны
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 28
	var nz := 84
	for i in nx:
		for k in nz:
			var q := []
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var px := BUMP.position.x + BUMP.size.x * (i + o.x) / nx
				var pz := BUMP.position.y + BUMP.size.y * (k + o.y) / nz
				q.append(Vector3(px, ground_h(px, pz) + 0.014, pz))
			for v: Vector3 in q:
				st.set_normal(ground_n(v.x, v.z))
				st.add_vertex(v)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat(3))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	mi.create_trimesh_collision()
	# разметка
	var white := mat(5, Color(1.5, 1.5, 1.5))
	for k in 34:
		var z0 := 132.0 - k * 8.0
		if z0 < BUMP.end.y + 2 and z0 > BUMP.position.y - 2: continue
		_pad(Rect2(-0.08, z0, 0.16, 3.0), white, 0.02)
	for lane: float in [-52.0 - 8.0, -44.0]:
		_pad(Rect2(lane - 0.08, -100, 0.16, 216), white, 0.02)


func gate(pos: Vector3, yaw: float) -> void:
	gates.append({"pos": pos, "yaw": yaw})


# ---------------------------------------------------------- полоса препятствий

func _course() -> void:
	var con := mat(2)
	var hazard := mat(5, Color(1.6, 1.2, 0.1), 0.8)
	var wood := _color(Color(0.30, 0.19, 0.10), 0.9)
	spawns.append({"name": "Полоса препятствий", "t": at(0, 0, 134), "course": true})
	_sign("ПОЛОСА ПРЕПЯТСТВИЙ", Vector3(0, 6.2, 122), 0, 0.012)
	for sx: float in [-8.4, 8.4]:
		cyl(at(sx, 3.2, 122), 0.18, 6.4, hazard)
	box(at(0, 6.2, 122.2), Vector3(17, 1.4, 0.2), _color(Color(0.12, 0.13, 0.15)))
	# 1. лежачие полицейские
	for i in 4:
		cyl(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, -0.62, 108 - i * 5.0)), 0.75, 14.0, hazard)
	gate(Vector3(0, 0, 88), 0)
	# 2. змейка: бетонные столбы и конусы
	for i in 4:
		var x0 := 2.6 if i % 2 == 0 else -2.6
		cyl(at(x0, 0.7, 80 - i * 11.0), 0.35, 1.4, hazard)
		for c in 4:
			_cone(Vector3(x0 + (1.3 + c * 1.1) * signf(x0), 0, 80 - i * 11.0))
	gate(Vector3(0, 0, 40), 0)
	# 3. стол-трамплин
	slab(Vector3(0, 0, 32), Vector3(0, 1.5, 22), 9, con)
	slab(Vector3(0, 1.5, 22), Vector3(0, 1.5, 13), 9, con)
	slab(Vector3(0, 1.5, 13), Vector3(0, 0, 3), 9, con)
	for sx: float in [-4.7, 4.7]:
		box(at(sx, 0.65, 17.5), Vector3(0.4, 1.3, 9.4), con)
	gate(Vector3(0, 0, -1), 0)
	# 4. волны — рельеф земли
	gate(Vector3(0, 0, -34), 0)
	# 5. брёвна
	for i in 5:
		cyl(Transform3D(Basis(Vector3.BACK, PI * 0.5).rotated(Vector3.UP, 0.12 * (1 if i % 2 else -1)), Vector3(0, -0.05, -42 - i * 3.6)), 0.17, 12.0, wood)
	gate(Vector3(0, 0, -61), 0)
	# 6. молоты
	for i in 3:
		_hammer(Vector3(0, 0, -72 - i * 13.0), i * 1.9, 0.8 + i * 0.13)
	gate(Vector3(0, 0, -107), 0)
	# 7. поворот между блоками
	for i in 7:
		box(at(-7.6 + i * 2.4 if i < 1 else -7.6, 0.45, -110 - i * 4.0), Vector3(0.7, 0.9, 3.6), hazard if i % 2 else con)
	for i in 18:
		box(at(-5 + i * 4.0, 0.45, -139), Vector3(3.6, 0.9, 0.7), con if i % 2 else hazard)
	gate(Vector3(30, 0, -131), -PI * 0.5)
	# 8. большой трамплин через ряд машин
	slab(Vector3(60, 0, -108), Vector3(60, 2.7, -94), 8, con)
	box(at(60, 1.1, -94.5), Vector3(7.4, 2.2, 0.8), con)
	for i in 2:
		parked_spots.append([[0, 1, 0][i], Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(60, 0.02, -91.3 + i * 2.5))])
	slab(Vector3(60, 2.1, -86.2), Vector3(60, 0, -70), 10, con)
	box(at(60, 0.75, -85.6), Vector3(9.4, 1.6, 0.8), con)
	gate(Vector3(60, 0, -60), PI)
	# 9. колейный мост
	for sx: float in [-0.92, 0.92]:
		slab(Vector3(60 + sx, 0, -50), Vector3(60 + sx, 1.8, -41), 1.15, hazard, 0.4)
		slab(Vector3(60 + sx, 1.8, -41), Vector3(60 + sx, 1.8, -29), 1.15, con, 0.4)
		slab(Vector3(60 + sx, 1.8, -29), Vector3(60 + sx, 0, -20), 1.15, hazard, 0.4)
		for k in 3:
			box(at(60 + sx, 0.7, -40.0 + k * 5.0), Vector3(0.5, 1.4, 0.5), con)
	gate(Vector3(60, 0, -17), PI)
	# 10. ступени
	for i in 5:
		box(at(60, 0.05 * i, -5.0), Vector3(9, 0.1 * (i + 1), 14.0 - i * 2.4), con)
	gate(Vector3(60, 0, 7), PI)
	# 11. лёд со столбами
	for i in 4:
		var x1 := 57.0 if i % 2 == 0 else 63.0
		_barrel(Vector3(x1, 0, 18 + i * 7.5))
		_barrel(Vector3(x1 + (-0.7 if i % 2 == 0 else 0.7), 0, 18.4 + i * 7.5))
		_barrel(Vector3(x1 + (-1.4 if i % 2 == 0 else 1.4), 0, 18 + i * 7.5))
	gate(Vector3(60, 0, 48), PI)
	# 12. стена из ящиков
	for y in 4:
		for i in 9:
			_crate(Vector3(60 - 4.0 + i * 1.0 + (0.5 if y % 2 else 0.0), 0.45 + y * 0.9, 58))
	gate(Vector3(60, 0, 64), PI)
	# 13. прессы
	for i in 2:
		_press(Vector3(60, 0, 80 + i * 15.0), i * 2.4)
	gate(Vector3(60, 0, 108), PI)
	spawns.append({"name": "Большой трамплин", "t": Transform3D(Basis(Vector3.UP, PI * 0.5 + PI), Vector3(12, 0, -131)), "jump": true})
	spawns[-1].t = Transform3D(Basis(Vector3.UP, PI), Vector3(60, 0, -134))
	spawns.append({"name": "Пресс", "t": Transform3D(Basis(Vector3.UP, PI), Vector3(60, 0, 68))})


func _cone(p: Vector3) -> void:
	if not mats.has("cone"):
		var c := CylinderMesh.new()
		c.top_radius = 0.03
		c.bottom_radius = 0.17
		c.height = 0.6
		c.radial_segments = 12
		c.material = _color(Color(1.0, 0.32, 0.03))
		mats["cone"] = c
		var s := CylinderShape3D.new()
		s.radius = 0.15
		s.height = 0.6
		mats["cone_s"] = s
	_prop(p + Vector3(0, 0.3, 0), mats["cone"], mats["cone_s"], 2.5)


func _barrel(p: Vector3) -> void:
	if not mats.has("barrel"):
		var c := CylinderMesh.new()
		c.top_radius = 0.3
		c.bottom_radius = 0.3
		c.height = 0.9
		c.radial_segments = 18
		c.material = _color(Color(0.75, 0.10, 0.06), 0.4)
		mats["barrel"] = c
		var s := CylinderShape3D.new()
		s.radius = 0.3
		s.height = 0.9
		mats["barrel_s"] = s
	_prop(p + Vector3(0, 0.45, 0), mats["barrel"], mats["barrel_s"], 28.0)


func _crate(p: Vector3) -> void:
	if not mats.has("crate"):
		var c := BoxMesh.new()
		c.size = Vector3(0.96, 0.9, 0.9)
		c.material = _color(Color(0.62, 0.43, 0.22), 0.9)
		mats["crate"] = c
		var s := BoxShape3D.new()
		s.size = c.size
		mats["crate_s"] = s
	_prop(p, mats["crate"], mats["crate_s"], 16.0)


func _hammer(p: Vector3, phase: float, om: float) -> void:
	var steel := mat(5, Color(0.5, 0.52, 0.56))
	for sx: float in [-9.0, 9.0]:
		box(at(p.x + sx, 3.5, p.z), Vector3(0.6, 7.0, 0.6), steel)
	box(at(p.x, 7.2, p.z), Vector3(18.6, 0.5, 0.6), steel)
	var pr := box(at(p.x, 1.35, p.z), Vector3(1.7, 1.7, 1.7), mat(5, Color(1.6, 1.2, 0.1), 0.6))
	var rod := box(Transform3D(), Vector3(0.18, 5.6, 0.18), steel, 1.0, false)
	assert(rod == null)
	_mover(pr, {"kind": "hammer", "p": p, "phase": phase, "om": om, "rod": get_child(get_child_count() - 1)})


func _press(p: Vector3, phase: float) -> void:
	var steel := mat(5, Color(0.5, 0.52, 0.56))
	for sx: float in [-4.2, 4.2]:
		box(at(p.x + sx, 3.2, p.z), Vector3(0.7, 6.4, 1.4), steel)
	box(at(p.x, 6.6, p.z), Vector3(9.4, 0.7, 2.0), steel)
	var pr := box(at(p.x, 4.4, p.z), Vector3(7.4, 1.8, 3.4), mat(5, Color(1.6, 1.2, 0.1), 0.9))
	_mover(pr, {"kind": "press", "p": p, "phase": phase})


func _mover(pr: Prim, d: Dictionary) -> void:
	# у движущихся препятствий тело Godot тоже должно двигаться
	var old := pr.node.get_child(0) as StaticBody3D
	var ab := AnimatableBody3D.new()
	ab.sync_to_physics = false
	var cs := old.get_child(0)
	old.remove_child(cs)
	ab.add_child(cs)
	old.free()
	pr.node.add_child(ab)
	d.prim = pr
	pr.move_reach = 0.4
	_anim.append(d)
	movers.append(pr)


## Скорости движущихся препятствий на ближайший тик.
func animate(delta: float) -> void:
	_time += delta
	for d in _anim:
		var pr: Prim = d.prim
		var t: float = _time + d.phase
		var o: Vector3 = d.p
		if d.kind == "hammer":
			var a: float = 0.72 * sin(t * d.om)
			o += Vector3(sin(a) * 5.9, 7.2 - cos(a) * 5.9 + 0.05, 0)
			var rod: Node3D = d.rod
			rod.transform = Transform3D(Basis(Vector3.BACK, a), Vector3(d.p.x + sin(a) * 2.6, 7.2 - cos(a) * 2.6, d.p.z))
		else:
			var c := fposmod(t, 5.0)
			var y := 3.6
			if c < 1.0: y = lerpf(3.6, 0.95, c * c)
			elif c < 1.6: y = 0.95
			elif c < 3.2: y = lerpf(0.95, 3.6, (c - 1.6) / 1.6)
			o.y = y + 0.9
		pr.lv = (o - pr.xf.origin) / delta
		pr.move_reach = pr.lv.length() * delta + 0.05
		pr.node.position = o


# ------------------------------------------------------------- краш-полигон

func _crash_lab() -> void:
	var con := mat(2)
	var hz := mat(5, Color(1.6, 1.2, 0.1), 1.2)
	# полная стена
	box(at(-52, 1.5, -100), Vector3(8, 3, 3), hz)
	_sign("СТЕНА", Vector3(-52, 3.8, -98.4), 0)
	# 40 % перекрытие
	box(at(-38.8, 1.5, -100), Vector3(4, 3, 3), hz)
	_sign("40 %", Vector3(-38.8, 3.8, -98.4), 0)
	# столб
	cyl(at(-66, 2.5, -98), 0.17, 5.0, hz)
	_sign("СТОЛБ", Vector3(-66, 5.5, -98), 0)
	# стоящая машина-мишень
	parked_spots.append([1, Transform3D(Basis(), Vector3(-66, 0.02, -60))])
	box(at(-52, 0.6, -108), Vector3(48, 1.2, 1), con)
	spawns.append({"name": "Краш-тест: стена", "t": at(-52, 0, 100)})
	spawns.append({"name": "Краш-тест: 40 %", "t": at(-36, 0, 100)})
	spawns.append({"name": "Краш-тест: столб", "t": at(-66, 0, 100)})


func _tower() -> void:
	var con := mat(2)
	slab(Vector3(-102, 0, 80), Vector3(-102, 12, 22), 9, con, 0.8)
	slab(Vector3(-102, 12, 22), Vector3(-102, 12, 6), 9, con, 0.8)
	for k in 5:
		var z := 8.0 + k * 13.0
		var top := 11.2 if z < 22 else lerpf(11.2, 0.0, (z - 22.0) / 58.0)
		if top > 1.0:
			for sx: float in [-4.0, 4.0]:
				box(at(-102 + sx, top * 0.5 - 0.1, z), Vector3(0.7, top - 0.2, 0.7), con)
	for sx: float in [-4.35, 4.35]:
		slab(Vector3(-102 + sx, 0.5, 80), Vector3(-102 + sx, 12.5, 22), 0.3, mat(5, Color(1.5, 0.3, 0.1)), 0.5)
	parked_spots.append([0, Transform3D(Basis(Vector3.UP, 0.5), Vector3(-102, 0.02, -8))])
	parked_spots.append([5, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-102, 0.02, -17))])
	spawns.append({"name": "Вышка 12 м", "t": at(-102, 0, 108)})
	_sign("ВЫШКА 12 М", Vector3(-102, 2.5, 82), 0)


func _border() -> void:
	var con := mat(2, Color(0.8, 0.8, 0.8))
	for q: Array in [[0, -165, 300, 2], [0, 165, 300, 2], [-150, 0, 2, 332], [110, 0, 2, 332]]:
		box(at(q[0], 0.9, q[1]), Vector3(q[2], 1.8, q[3]), con)
	# лес за забором — только украшение
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.0
	trunk.bottom_radius = 2.6
	trunk.height = 9.0
	trunk.radial_segments = 7
	trunk.rings = 1
	trunk.material = _color(Color(0.07, 0.15, 0.07), 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = trunk
	mm.instance_count = 700
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 700:
		var p := Vector3(rng.randf_range(-300, 260), 0, rng.randf_range(-320, 320))
		while p.x > -158 and p.x < 118 and absf(p.z) < 173:
			p = Vector3(rng.randf_range(-300, 260), 0, rng.randf_range(-320, 320))
		var s := rng.randf_range(0.7, 1.7)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s * 1.1, s)), p + Vector3(0, 4.6 * s, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)


# ---------------------------------------------------------------- предметы

## Импульс, полученный предметами от машины, отнимаем у машины (3-й закон Ньютона).
var _owed := 0.0

func props_reaction(car: SoftCar) -> void:
	var v0 := car.frame_vel
	v0.y = 0.0
	if v0.length() < 0.3:
		_owed = 0.0
		return
	var dir := v0.normalized()
	var box_c := car.aabb.grow(1.2)
	for i in props.size():
		var rb := props[i]
		if rb.sleeping:
			_prop_v[i] = Vector3.ZERO
			continue
		var v := rb.linear_velocity
		if box_c.has_point(rb.global_position):
			# считаем и разгон, и торможение предмета, иначе дрожание
			# контакта складывалось бы в бесконечную силу
			_owed += (v - _prop_v[i]).dot(dir) * rb.mass
		_prop_v[i] = v
	if _owed > 0.0:
		var dv: float = minf(_owed / car.spec.mass, v0.length() * 0.5)
		for k in car.n:
			car.vel[k] -= dir * dv
		_owed = 0.0
	else:
		_owed *= 0.995


func reset_props() -> void:
	for i in props.size():
		props[i].linear_velocity = Vector3.ZERO
		props[i].angular_velocity = Vector3.ZERO
		props[i].transform = _prop_home[i]
		props[i].sleeping = true
