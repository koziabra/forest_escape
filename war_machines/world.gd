extends Node3D
## Остров-полигон: рельеф, взлётная полоса, море, мишени, препятствия.

const Parts := preload("res://parts.gd")
const N := 257
const CELL := 16.0
const BASE := 8.0
const RUN_HALF := Vector2(22, 480)
const SPAWNS := ["Полоса", "Полигон", "Горы", "Вода", "Воздух"]

var noise := FastNoiseLite.new()
var targets: Array = []
var killed := 0
var fx
var dynamic := Node3D.new()

func _ready() -> void:
	noise.seed = 11
	noise.frequency = 0.0022
	noise.fractal_octaves = 4
	add_child(dynamic)
	_sky()
	_terrain()
	_props()
	reset_targets()

func _raw(x: float, z: float) -> float:
	var d := Vector2(x, z).length()
	var h := BASE + (noise.get_noise_2d(x, z) + 0.15) * 130.0
	h = maxf(h, 3.0)
	# ровная площадка: полоса и полигон
	var ex := maxf(maxf(-80.0 - x, x - 460.0), 0.0)
	var ez := maxf(absf(z) - 560.0, 0.0)
	h = lerpf(BASE, h, smoothstep(0.0, 260.0, Vector2(ex, ez).length()))
	return lerpf(h, -28.0, smoothstep(1350.0, 1750.0, d))

## Высота земли: точная билинейная выборка по сетке рельефа.
func height(x: float, z: float) -> float:
	var gx := x / CELL
	var gz := z / CELL
	var x0 := floorf(gx)
	var z0 := floorf(gz)
	var fx_ := gx - x0
	var fz := gz - z0
	var a := lerpf(_raw(x0 * CELL, z0 * CELL), _raw((x0 + 1) * CELL, z0 * CELL), fx_)
	var b := lerpf(_raw(x0 * CELL, (z0 + 1) * CELL), _raw((x0 + 1) * CELL, (z0 + 1) * CELL), fx_)
	return maxf(lerpf(a, b, fz), 0.0)

## Коэффициент сцепления поверхности.
func grip(p: Vector3, col) -> float:
	if col is Node and col.has_meta("hard"):
		return 0.85
	if absf(p.x) < RUN_HALF.x and absf(p.z) < RUN_HALF.y:
		return 0.95
	if p.y < 2.5:
		return 0.5 # мокрый песок
	return 0.7

func _sky() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.42, 0.7)
	sm.sky_horizon_color = Color(0.72, 0.79, 0.84)
	sm.ground_horizon_color = Color(0.72, 0.79, 0.84)
	sm.ground_bottom_color = Color(0.5, 0.6, 0.66)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.78, 0.85)
	e.ambient_light_energy = 0.42
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 0.72
	e.tonemap_white = 2.0
	e.fog_enabled = true
	e.fog_light_color = Color(0.7, 0.78, 0.84)
	e.fog_density = 0.00022
	e.fog_sky_affect = 0.0
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_color = Color(1, 0.95, 0.86)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)

func _terrain() -> void:
	var half := (N - 1) / 2
	var hs := PackedFloat32Array()
	hs.resize(N * N)
	for z in N:
		for x in N:
			hs[z * N + x] = _raw((x - half) * CELL, (z - half) * CELL)
	var g := func(x: int, z: int) -> float: return hs[clampi(z, 0, N - 1) * N + clampi(x, 0, N - 1)]
	var tex := NoiseTexture2D.new()
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.width = 256
	tex.height = 256
	var tn := FastNoiseLite.new()
	tn.frequency = 0.04
	tn.fractal_octaves = 5
	tex.noise = tn
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.62, 0.62, 0.62))
	ramp.set_color(1, Color(1.15, 1.15, 1.15))
	tex.color_ramp = ramp
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_texture = tex
	m.uv1_scale = Vector3(0.12, 0.12, 0.12)
	m.roughness = 1.0
	m.metallic_specular = 0.1
	const CH := 32
	for cz in range(0, N - 1, CH):
		for cx in range(0, N - 1, CH):
			var v := PackedVector3Array()
			var nn := PackedVector3Array()
			var cc := PackedColorArray()
			var uv := PackedVector2Array()
			var ix := PackedInt32Array()
			for j in CH + 1:
				for i in CH + 1:
					var x := cx + i
					var z := cz + j
					var h: float = g.call(x, z)
					v.append(Vector3((x - half) * CELL, h, (z - half) * CELL))
					uv.append(Vector2(v[-1].x, v[-1].z))
					var n := Vector3(g.call(x - 1, z) - g.call(x + 1, z), 2.0 * CELL, g.call(x, z - 1) - g.call(x, z + 1)).normalized()
					nn.append(n)
					var c := Color(0.36, 0.43, 0.22).lerp(Color(0.44, 0.42, 0.26), clampf(noise.get_noise_2d(x * 60.0, z * 60.0) + 0.5, 0, 1))
					c = c.lerp(Color(0.45, 0.43, 0.4), smoothstep(0.93, 0.82, n.y))
					c = c.lerp(Color(0.76, 0.69, 0.5), smoothstep(5.5, 2.5, h))
					c = c.lerp(Color(0.05, 0.16, 0.22), smoothstep(-1.0, -9.0, h))
					cc.append(c)
			for j in CH:
				for i in CH:
					var a := j * (CH + 1) + i
					ix.append_array([a, a + 1, a + CH + 1, a + 1, a + CH + 2, a + CH + 1])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = v
			arr[Mesh.ARRAY_NORMAL] = nn
			arr[Mesh.ARRAY_COLOR] = cc
			arr[Mesh.ARRAY_TEX_UV] = uv
			arr[Mesh.ARRAY_INDEX] = ix
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(0, m)
			var mi := MeshInstance3D.new()
			mi.mesh = am
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = N
	hm.map_depth = N
	var sc := hs.duplicate()
	for i in sc.size():
		sc[i] /= CELL
	hm.map_data = sc
	cs.shape = hm
	cs.scale = Vector3.ONE * CELL
	body.add_child(cs)
	add_child(body)
	# дно за краем рельефа
	var sb := MeshInstance3D.new()
	var sp := PlaneMesh.new()
	sp.size = Vector2(24000, 24000)
	var sbm := StandardMaterial3D.new()
	sbm.albedo_color = Color(0.05, 0.16, 0.22)
	sbm.metallic_specular = 0.0
	sp.material = sbm
	sb.mesh = sp
	sb.position.y = -28.2
	add_child(sb)
	# море
	var w := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(24000, 24000)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.07, 0.24, 0.32, 0.93)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.12
	wm.metallic_specular = 0.7
	var wn := NoiseTexture2D.new()
	wn.seamless = true
	wn.as_normal_map = true
	wn.bump_strength = 3.0
	wn.noise = tn
	wm.normal_enabled = true
	wm.normal_scale = 0.35
	wm.normal_texture = wn
	wm.uv1_scale = Vector3(1200, 1200, 1)
	pm.material = wm
	w.mesh = pm
	add_child(w)

func box(size: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO, solid := true) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	bm.material = m
	mi.mesh = bm
	var root: Node3D = mi
	if solid:
		root = StaticBody3D.new()
		root.set_meta("hard", true)
		root.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		root.add_child(cs)
	root.position = pos
	root.rotation_degrees = rot
	add_child(root)
	return root

func _props() -> void:
	# полоса с разметкой
	box(Vector3(RUN_HALF.x * 2, 0.06, RUN_HALF.y * 2), Vector3(0, BASE + 0.03, 0), Color(0.2, 0.2, 0.21), Vector3.ZERO, false)
	for i in range(-11, 12):
		box(Vector3(0.7, 0.02, 20), Vector3(0, BASE + 0.08, i * 40), Color(0.85, 0.85, 0.82), Vector3.ZERO, false)
	# ангары и вышка
	for i in 3:
		box(Vector3(26, 10, 22), Vector3(-58, BASE + 5, 300 + i * 40), Color(0.42, 0.45, 0.42))
		box(Vector3(0.3, 7, 16), Vector3(-44.9, BASE + 3.5, 300 + i * 40), Color(0.2, 0.22, 0.22), Vector3.ZERO, false)
	box(Vector3(6, 18, 6), Vector3(-50, BASE + 9, 250), Color(0.7, 0.68, 0.62))
	box(Vector3(9, 4, 9), Vector3(-50, BASE + 20, 250), Color(0.2, 0.35, 0.42))
	# препятствия на полигоне
	var conc := Color(0.4, 0.39, 0.36)
	for i in 10: # «стиральная доска»
		box(Vector3(12, 0.5, 0.9), Vector3(80, BASE - 0.09, 180 - i * 4), conc)
	for i in 8: # шахматные бугры: проверка независимой подвески
		box(Vector3(3, 0.44, 2), Vector3(77.5 + (i % 2) * 5, BASE, 120 - i * 4), conc)
	box(Vector3(12, 1, 22), Vector3(80, BASE + 2.8, 60), conc, Vector3(17, 0, 0)) # трамплин
	box(Vector3(12, 1, 20), Vector3(110, BASE + 2.4, 170), conc, Vector3(20, 0, 0)) # горка 20°
	box(Vector3(12, 1, 14), Vector3(110, BASE + 5.35, 154.2), conc)
	box(Vector3(12, 1, 20), Vector3(110, BASE + 2.4, 138.4), conc, Vector3(-20, 0, 0))
	box(Vector3(14, 1, 30), Vector3(140, BASE + 6.6, 150), conc, Vector3(30, 0, 0)) # подъём 30°
	# деревья
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tree()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tr := []
	while tr.size() < 1400:
		var x := rng.randf_range(-1400, 1400)
		var z := rng.randf_range(-1400, 1400)
		if (x > -110 and x < 480 and absf(z) < 600) or noise.get_noise_2d(x * 3, z * 3) < -0.05:
			continue
		var h := height(x, z)
		if h < 5.0:
			continue
		tr.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.7)), Vector3(x, h - 0.2, z)))
	mm.instance_count = tr.size()
	for i in tr.size():
		mm.set_instance_transform(i, tr[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)
	var tb := StaticBody3D.new() # стволы — настоящие препятствия
	var cy := CylinderShape3D.new()
	cy.radius = 0.3
	cy.height = 6.0
	for t in tr:
		var cs := CollisionShape3D.new()
		cs.shape = cy
		cs.position = t.origin + Vector3.UP * 3.0
		tb.add_child(cs)
	add_child(tb)

func _tree() -> ArrayMesh:
	var am := ArrayMesh.new()
	var defs := [[0.12, 0.25, 3.0, 1.5, Color(0.28, 0.2, 0.13)], [0.0, 2.2, 3.6, 3.6, Color(0.15, 0.25, 0.13)], [0.0, 1.6, 3.2, 5.6, Color(0.18, 0.29, 0.15)]]
	for d in defs:
		var c := CylinderMesh.new()
		c.top_radius = d[0]
		c.bottom_radius = d[1]
		c.height = d[2]
		c.radial_segments = 7
		c.rings = 0
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(c, 0, Transform3D(Basis.IDENTITY, Vector3(0, d[3], 0)))
		st.commit(am)
		var m := StandardMaterial3D.new()
		m.albedo_color = d[4]
		m.roughness = 1.0
		am.surface_set_material(am.get_surface_count() - 1, m)
	return am

func reset_targets() -> void:
	for c in dynamic.get_children():
		c.queue_free()
	targets.clear()
	killed = 0
	# мишени-танки: дистанция растёт, броня толще
	for i in 7:
		_target(Vector3(150 + (i % 3) * 45, 0, 40 - i * 75), 40.0 + i * 55.0, 100.0, i * 0.7)
	_target(Vector3(300, 0, 200), 8.0, 25.0, 0.4)
	_target(Vector3(330, 0, 170), 8.0, 25.0, 1.4)
	_target(Vector3(280, 0, 150), 8.0, 25.0, 2.4)
	for i in 2: # корабли-мишени в море
		_target(Vector3(-1830 - i * 90, -999, -350 - i * 150), 30.0, 120.0, 0.0, true)
	# ящики: лёгкие физические предметы
	for y in 4:
		for x in 5:
			var rb := RigidBody3D.new()
			rb.collision_layer = 4
			rb.collision_mask = 15
			rb.mass = 60.0
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.4, 1.4, 1.4)
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.55, 0.4, 0.22)
			bm.material = m
			mi.mesh = bm
			rb.add_child(mi)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = bm.size
			cs.shape = bs
			rb.add_child(cs)
			rb.position = Vector3(52 + x * 1.45, BASE + 0.71 + y * 1.41, 100)
			dynamic.add_child(rb)

func _target(p: Vector3, armor: float, hp: float, yaw: float, ship := false) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 5
	b.set_meta("target", {armor = armor, hp = hp, dead = false})
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.6, 0.24, 0.16).lerp(Color(0.25, 0.22, 0.24), clampf(armor / 380.0, 0, 1))
	m.roughness = 0.8
	b.set_meta("mat", m)
	var bl := [[Vector3(3.4, 1.1, 6.4), Vector3(0, 1.0, 0)], [Vector3(2.1, 0.8, 2.6), Vector3(0, 1.95, 0.3)], [Vector3(0.18, 0.18, 4), Vector3(0, 2.0, -2.8)]]
	if armor < 10.0:
		bl = [[Vector3(2.2, 1.0, 5.0), Vector3(0, 0.9, 0)], [Vector3(2.2, 1.0, 1.5), Vector3(0, 1.9, -1.6)]]
	if ship:
		bl = [[Vector3(8, 4, 34), Vector3(0, 1, 0)], [Vector3(6, 5, 9), Vector3(0, 5.5, 4)], [Vector3(1, 7, 1), Vector3(0, 10, 4)]]
	for d in bl:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = d[0]
		bm.material = m
		mi.mesh = bm
		mi.position = d[1]
		b.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = d[0]
		cs.shape = bs
		cs.position = d[1]
		b.add_child(cs)
	p.y = 0.0 if ship else height(p.x, p.z)
	b.position = p
	b.rotation.y = yaw
	dynamic.add_child(b)
	targets.append(b)

func damage(b: Node3D, d: float) -> void:
	var t = b.get_meta("target")
	if t.dead:
		return
	t.hp -= d
	if t.hp <= 0.0:
		t.dead = true
		killed += 1
		b.get_meta("mat").albedo_color = Color(0.06, 0.055, 0.05)
		if fx:
			fx.explode.call_deferred(b.global_position + Vector3.UP * 2.0, 6.0, 0.0)
			fx.message.emit("Цель уничтожена: %d из %d" % [killed, targets.size()])

## Точка старта: [положение, курс, начальная скорость]
func spawn(i: int) -> Array:
	match i:
		1: return [Vector3(80, BASE, 230), 0.0, 0.0]
		2: return [Vector3(-420, height(-420, -100), -100), 0.6, 0.0]
		3: return [Vector3(-1830, 0.0, 0), 0.0, 0.0]
		4: return [Vector3(0, 450, 700), 0.0, 75.0]
	return [Vector3(0, BASE + 0.06, 450), 0.0, 0.0]
