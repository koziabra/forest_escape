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
var time := 0.0
var sea := 1            # 0 штиль, 1 волны, 2 шторм
var wind_k := 1         # 0 нет, 1 слабый, 2 сильный
var hostile := false    # мишени стреляют в ответ
var hour := 0           # 0 день, 1 закат, 2 пасмурно, 3 ночь
var daylight := 1.0
var car
var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var hmap: ImageTexture
var water: MeshInstance3D
var water_mat: ShaderMaterial
var grass: MultiMeshInstance3D
var grass_mat: ShaderMaterial
var leaf_mat: ShaderMaterial
var gust := FastNoiseLite.new()
const SEA := [0.12, 0.7, 1.9]
const WIND := [0.0, 4.0, 12.0]
const HOURS := ["День", "Закат", "Пасмурно", "Ночь"]

func _ready() -> void:
	noise.seed = 11
	noise.frequency = 0.0022
	noise.fractal_octaves = 4
	add_child(dynamic)
	gust.frequency = 0.05
	_sky()
	_terrain()
	_props()
	_grass()
	set_hour(0)
	reset_targets()

## Высота волны — та же формула, что в water.gdshader.
func wave(x: float, z: float) -> float:
	return SEA[sea] * (0.28 * sin(0.11 * x + 0.05 * z + 1.09 * time) + 0.18 * sin(-0.06 * x + 0.17 * z + 1.33 * time) + 0.08 * sin(0.27 * x - 0.14 * z + 1.73 * time) + 0.3 * sin(0.02 * x + 0.046 * z + 0.7 * time))

## Ветер с порывами; у земли слабее.
func wind(p: Vector3) -> Vector3:
	if wind_k == 0:
		return Vector3.ZERO
	var w: float = WIND[wind_k]
	var a := gust.get_noise_2d(time * 9.0 + p.x * 0.05, p.z * 0.05)
	var b := gust.get_noise_2d(p.x * 0.05, time * 11.0 + p.z * 0.05 + 300.0)
	var k := clampf(0.35 + p.y / 120.0, 0.35, 1.0)
	return Vector3(w * (0.8 + a), w * b * 0.5 * k, w * (0.35 + b)) * k

## Насколько грунт мягкий: 0 — бетон, 1 — рыхлый песок.
func soft(p: Vector3, col) -> float:
	if (col is Node and col.has_meta("hard")) or (absf(p.x) < RUN_HALF.x and absf(p.z) < RUN_HALF.y):
		return 0.0
	return 0.85 if p.y < 4.5 else 0.35

func set_hour(h: int) -> void:
	hour = h
	#            верх неба            горизонт              солнце               высота, энергия, окружение, облака, звёзды
	var d: Array = [
		[Color(0.13, 0.3, 0.62), Color(0.66, 0.77, 0.87), Color(1, 0.94, 0.84), -46.0, 1.5, 0.5, 0.45, 0.0],
		[Color(0.16, 0.2, 0.42), Color(0.82, 0.56, 0.42), Color(1, 0.72, 0.48), -13.0, 1.3, 0.42, 0.55, 0.0],
		[Color(0.42, 0.47, 0.52), Color(0.62, 0.66, 0.69), Color(0.85, 0.88, 0.92), -55.0, 0.5, 0.75, 1.15, 0.0],
		[Color(0.012, 0.022, 0.06), Color(0.06, 0.085, 0.15), Color(0.5, 0.62, 0.9), -38.0, 0.45, 0.13, 0.35, 0.8]][h]
	sky_mat.set_shader_parameter("top", d[0])
	sky_mat.set_shader_parameter("hor", d[1])
	sky_mat.set_shader_parameter("sun_col", d[2] * (0.35 if h > 1 else 1.0))
	sky_mat.set_shader_parameter("clouds", d[6])
	sky_mat.set_shader_parameter("stars", d[7])
	sun.rotation_degrees = Vector3(d[3], 35, 0)
	sun.light_color = d[2]
	sun.light_energy = d[4]
	env.ambient_light_color = d[1].lerp(Color(0.6, 0.68, 0.8), [0.4, 0.75, 0.4, 0.0][h])
	env.ambient_light_energy = d[5]
	if h == 3:
		env.ambient_light_color = Color(0.32, 0.42, 0.7)
		env.ambient_light_energy = 0.3
	env.fog_light_color = d[1].lerp(Color(0.55, 0.58, 0.66), 0.12 if h == 1 else 0.0)
	env.fog_light_energy = 0.95 if h == 1 else 1.0
	env.fog_density = [0.00028, 0.0002, 0.0009, 0.00028][h]
	daylight = [1.0, 0.75, 0.75, 0.12][h]

## Качество графики: 0 низкое, 1 среднее, 2 высокое.
func set_quality(q: int) -> void:
	grass.multimesh.visible_instance_count = [0, 4000, 14000][q]
	sun.shadow_enabled = q > 0
	sun.directional_shadow_max_distance = [40.0, 90.0, 220.0][q]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q == 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	env.glow_enabled = q > 0
	if RenderingServer.get_current_rendering_method() == "forward_plus": # тени в щелях и отражения — только на ПК
		env.ssao_enabled = q == 2
		env.ssr_enabled = q == 2
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	get_viewport().scaling_3d_scale = [0.7, 0.9, 1.0][q]

func _process(_dt: float) -> void:
	if not is_visible_in_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var e := cam.global_position
	water.position = Vector3(snappedf(e.x, 4.0), 0, snappedf(e.z, 4.0))
	water_mat.set_shader_parameter("t", time)
	water_mat.set_shader_parameter("amp", SEA[sea])
	for m in [grass_mat, leaf_mat]:
		m.set_shader_parameter("t", time)
		m.set_shader_parameter("wind", float(wind_k))
	grass_mat.set_shader_parameter("eye", e)
	grass.visible = e.y - height(e.x, e.z) < 40.0

func _physics_process(dt: float) -> void:
	time += dt
	if hostile and is_instance_valid(car) and not car.parts.is_empty():
		_enemies(dt)

## Мишени наводятся с упреждением и стреляют; по воздушным целям бьют из автопушки.
func _enemies(dt: float) -> void:
	for b in targets:
		var t = b.get_meta("target")
		if t.dead or t.armor < 10.0:
			continue
		var from: Vector3 = b.global_position + Vector3.UP * (9.0 if t.ship else 2.6)
		var to: Vector3 = car.global_transform * car.com
		var dist := from.distance_to(to)
		if dist > 900.0:
			continue
		var air: bool = to.y - height(to.x, to.z) > 12.0
		var gd: Dictionary = t.aa if air else t.gun
		var tm: float = dist / gd.v * (1.0 + 0.5 * gd.k * dist)
		to += car.linear_velocity * tm + Vector3.UP * 4.9 * tm * tm
		var dir := (to - from).normalized()
		var tw: Node3D = b.get_node("tower")
		tw.global_rotation.y = rotate_toward(tw.global_rotation.y, atan2(-dir.x, -dir.z), dt * 0.7)
		t.cool -= dt
		if t.cool > 0.0 or absf(angle_difference(tw.global_rotation.y, atan2(-dir.x, -dir.z))) > 0.05:
			continue
		var los := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, car.global_transform * car.com, 1, [b.get_rid()]))
		if los:
			t.cool = 0.5
			continue
		t.cool = randf_range(0.15, 0.3) if air else randf_range(6.0, 10.0)
		if air and randf() < 0.06: t.cool = 4.0
		var sp := 0.012 if air else 0.006
		dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * sp).normalized()
		fx.shoot("auto" if air else "turret", gd, from + dir * 5.0, dir * gd.v, b)

func _grass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var a := i * 2.4
		var o := Vector3(cos(a), 0, sin(a)) * 0.13 * (i % 3)
		var d := Vector3(cos(a * 1.7), 0, sin(a * 1.7))
		var h := 0.35 + 0.2 * fmod(i * 0.37, 1.0)
		st.add_vertex(o - d * 0.035)
		st.add_vertex(o + d * 0.035)
		st.add_vertex(o + Vector3(d.z, 0, d.x) * 0.12 + Vector3.UP * h)
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = preload("res://grass.gdshader")
	grass_mat.set_shader_parameter("hmap", hmap)
	grass_mat.set_shader_parameter("noise", Parts.noise_tex(false))
	st.set_material(grass_mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = 14000
	var rng := RandomNumberGenerator.new()
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.3)), Vector3(rng.randf_range(-45, 45), 0, rng.randf_range(-45, 45))))
	grass = MultiMeshInstance3D.new()
	grass.multimesh = mm
	grass.custom_aabb = AABB(Vector3(-3000, -100, -3000), Vector3(6000, 900, 6000))
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)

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
	env = Environment.new()
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = preload("res://sky.gdshader")
	sky_mat.set_shader_parameter("noise", Parts.noise_tex(false))
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.0
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.glow_intensity = 0.5
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.2
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.5
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_bias = 0.05
	sun.shadow_blur = 1.3
	add_child(sun)

func _terrain() -> void:
	var half := (N - 1) / 2
	var hs := PackedFloat32Array()
	hs.resize(N * N)
	for z in N:
		for x in N:
			hs[z * N + x] = _raw((x - half) * CELL, (z - half) * CELL)
	var g := func(x: int, z: int) -> float: return hs[clampi(z, 0, N - 1) * N + clampi(x, 0, N - 1)]
	var im := Image.create_from_data(N, N, false, Image.FORMAT_RF, hs.to_byte_array())
	# тексель должен совпасть с узлом сетки: растягиваем карту на 4096 м
	var im2 := Image.create_empty(256, 256, false, Image.FORMAT_RF)
	for z in 256:
		for x in 256:
			im2.set_pixel(x, z, Color((im.get_pixel(x, z).r + im.get_pixel(x + 1, z).r + im.get_pixel(x, z + 1).r + im.get_pixel(x + 1, z + 1).r) * 0.25, 0, 0))
	im2.convert(Image.FORMAT_RH)
	hmap = ImageTexture.create_from_image(im2)
	var m := ShaderMaterial.new()
	m.shader = preload("res://terrain.gdshader")
	m.set_shader_parameter("noise", Parts.noise_tex(false))
	m.set_shader_parameter("nrm", Parts.noise_tex(true))
	const CH := 32
	for cz in range(0, N - 1, CH):
		for cx in range(0, N - 1, CH):
			var v := PackedVector3Array()
			var nn := PackedVector3Array()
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
			for j in CH:
				for i in CH:
					var a := j * (CH + 1) + i
					ix.append_array([a, a + 1, a + CH + 1, a + 1, a + CH + 2, a + CH + 1])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = v
			arr[Mesh.ARRAY_NORMAL] = nn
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
	sbm.albedo_color = Color(0.012, 0.05, 0.07)
	sbm.metallic_specular = 0.0
	sp.material = sbm
	sb.mesh = sp
	sb.position.y = -28.2
	add_child(sb)
	# море: сетка мелкая у камеры и крупная вдали
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SG := 72
	const RG := 62
	st.set_normal(Vector3.UP)
	for i in RG:
		var rad := 2.0 * (pow(1.152, i) - 1.0) * 1.2 + i * 1.5
		for k in SG:
			var a := TAU * k / SG
			st.add_vertex(Vector3(cos(a) * rad, 0, sin(a) * rad))
	for i in RG - 1:
		for k in SG:
			var a := i * SG + k
			var b := i * SG + (k + 1) % SG
			for v in [a, a + SG, b, b, a + SG, b + SG]:
				st.add_index(v)
	water_mat = ShaderMaterial.new()
	water_mat.shader = preload("res://water.gdshader")
	water_mat.set_shader_parameter("hmap", hmap)
	water_mat.set_shader_parameter("nrm", Parts.noise_tex(true))
	water_mat.set_shader_parameter("noise", Parts.noise_tex(false))
	st.set_material(water_mat)
	water = MeshInstance3D.new()
	water.mesh = st.commit()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.custom_aabb = AABB(Vector3(-15000, -5, -15000), Vector3(30000, 10, 30000))
	add_child(water)

func box(size: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO, solid := true) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	m.albedo_texture = Parts.noise_tex(false)
	m.albedo_color = Color(col.r * 1.7, col.g * 1.7, col.b * 1.7)
	m.normal_enabled = true
	m.normal_texture = Parts.noise_tex(true)
	m.normal_scale = 0.4
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.23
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
	tree_mm = mm
	tree_x = tr
	var tb := StaticBody3D.new() # стволы — настоящие препятствия
	tb.set_meta("trees", true)
	tree_body = tb
	var cy := CylinderShape3D.new()
	cy.radius = 0.3
	cy.height = 6.0
	for t in tr:
		var cs := CollisionShape3D.new()
		cs.shape = cy
		cs.position = t.origin + Vector3.UP * 3.0
		tb.add_child(cs)
		tree_cs.append(cs)
	add_child(tb)
	stump = CylinderMesh.new()
	stump.top_radius = 0.2
	stump.bottom_radius = 0.27
	stump.height = 0.9
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.2, 0.14, 0.09)
	stump.material = sm

var tree_mm: MultiMesh
var tree_x: Array = []
var tree_cs: Array = []
var tree_body: StaticBody3D
var stump: CylinderMesh
var felled := {}         # номер ели -> пенёк

## Сколько энергии (Дж) нужно, чтобы сломать ствол.
func tree_energy(i: int) -> float:
	return 22000.0 * pow(tree_x[i].basis.get_scale().x, 3.0)

## Валит ель: ствол ломается у земли и падает по направлению удара.
func fell(i: int, v: Vector3) -> void:
	if felled.has(i): return
	var t: Transform3D = tree_x[i]
	var k := t.basis.get_scale().x
	tree_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), t.origin - Vector3.UP * 50.0))
	tree_cs[i].set_deferred("disabled", true)
	var st := MeshInstance3D.new()
	st.mesh = stump
	st.scale = Vector3.ONE * k
	st.position = t.origin + Vector3.UP * 0.4 * k
	st.rotation = Vector3(randf_range(-0.1, 0.1), 0, randf_range(-0.1, 0.1))
	add_child(st)
	felled[i] = st
	if fx: fx.tree(tree_mm.mesh, t, k, v)

func fell_near(at: Vector3, rad: float) -> void:
	for i in tree_x.size():
		var o: Vector3 = tree_x[i].origin
		if absf(o.x - at.x) < rad and absf(o.z - at.z) < rad and Vector2(o.x - at.x, o.z - at.z).length() < rad and absf(o.y - at.y) < rad + 6.0:
			fell(i, (o - at).normalized() * 6.0)

func regrow() -> void:
	for i in felled:
		felled[i].queue_free()
		tree_mm.set_instance_transform(i, tree_x[i])
		tree_cs[i].set_deferred("disabled", false)
	felled.clear()

## Ель: ствол и пять ярусов рваных лап.
func _tree() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.16, 0.11, 0.07))
	for i in 6:
		var a := TAU * i / 6.0
		var b := TAU * (i + 1) / 6.0
		for v in [Vector3(cos(a) * 0.25, 0, sin(a) * 0.25), Vector3(0, 7, 0), Vector3(cos(b) * 0.25, 0, sin(b) * 0.25)]:
			st.set_normal(Vector3(v.x, 0.1, v.z).normalized())
			st.add_vertex(v)
	for l in 6:
		var y := 1.3 + l * 1.05
		var rad := 2.3 * (1.0 - l * 0.15)
		for i in 14:
			var a := TAU * i / 14.0 + l
			var b := TAU * (i + 1) / 14.0 + l
			var ra := rad * (1.0 if i % 2 == 0 else 0.68)
			var rb := rad * (0.68 if i % 2 == 0 else 1.0)
			var va := Vector3(cos(a) * ra, y - (0.35 if i % 2 == 0 else 0.0), sin(a) * ra)
			var vb := Vector3(cos(b) * rb, y - (0.0 if i % 2 == 0 else 0.35), sin(b) * rb)
			for q in [[Vector3(0, y + 1.9, 0), Color(0.035, 0.06, 0.025)], [vb, Color(0.085, 0.135, 0.05)], [va, Color(0.085, 0.135, 0.05)]]:
				st.set_color(q[1])
				st.set_normal((Vector3(q[0].x, 0.9, q[0].z)).normalized())
				st.add_vertex(q[0])
	leaf_mat = ShaderMaterial.new()
	leaf_mat.shader = preload("res://foliage.gdshader")
	leaf_mat.set_shader_parameter("noise", Parts.noise_tex(false))
	st.set_material(leaf_mat)
	return st.commit()

func reset_targets() -> void:
	for c in dynamic.get_children():
		c.queue_free()
	targets.clear()
	killed = 0
	regrow()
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
			rb.set_meta("crate", true)
			rb.position = Vector3(52 + x * 1.45, BASE + 0.71 + y * 1.41, 100)
			dynamic.add_child(rb)

var _baked := {}
func _target(p: Vector3, armor: float, hp: float, yaw: float, ship := false) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 5
	b.set_meta("target", {armor = armor, hp = hp, dead = false, ship = ship, cool = randf_range(2.0, 7.0), gun = Parts.gun("turret", {cal = clampf(45.0 + armor * 0.22, 45, 125)}), aa = Parts.gun("auto", {cal = 23})})
	var kind := 2 if ship else (1 if armor < 10.0 else 0)
	if not _baked.has(kind):
		_baked[kind] = Parts.bake(Parts.template(["Танк", "Бронемашина", "Катер"][kind]), {})
	var bk: Array = _baked[kind]
	var body := {c1 = Color(0.55, 0.26, 0.17).lerp(Color(0.26, 0.25, 0.28), clampf(armor / 380.0, 0, 1)).to_html(false), c2 = "2b2622", drt = 0.5}
	var pm := Parts.paint_mat({}, body, Vector3i(roundi(armor), 0, 0))
	var scl := 3.6 if ship else 1.0
	var tower := Node3D.new()
	tower.name = "tower"
	b.add_child(tower)
	tower.position = (bk[2] + Vector3.UP * 0.93) * scl
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.name = "mesh"
		mi.mesh = bk[k]
		mi.scale = Vector3.ONE * scl
		for i in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(i) == Parts.mat("paint"): mi.set_surface_override_material(i, pm)
		if k == 0: mi.position.y = 0.93 * scl
		(b if k == 0 else tower).add_child(mi)
		var cs := CollisionShape3D.new()
		var key := "s%d%d" % [kind, k]
		if not _baked.has(key):
			var bb: AABB = mi.mesh.get_aabb()
			if k == 1: # без ствола
				bb = bb.intersection(AABB(Vector3(-1.4, -0.5, -1.5), Vector3(2.8, 1.5, 3.1)))
			var sh := ConvexPolygonShape3D.new()
			var pts := PackedVector3Array()
			var sl := 0.28 if kind == 0 else 0.12
			for i in 8:
				var q := bb.position + bb.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
				if i & 2: q.z = lerpf(q.z, bb.get_center().z, sl if not i & 4 else 0.05)
				pts.append(q * scl)
			sh.points = pts
			_baked[key] = sh
		cs.shape = _baked[key]
		cs.position = mi.position if k == 0 else tower.position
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
		var tw: Node3D = b.get_node("tower")
		for mi in [b.get_node("mesh"), tw.get_node("mesh")]:
			var pv = null
			for i in mi.mesh.get_surface_count():
				var o = mi.get_surface_override_material(i)
				if o is ShaderMaterial:
					if pv == null:
						pv = o.duplicate()
						pv.set_shader_parameter("burn", 0.85)
					mi.set_surface_override_material(i, pv)
		if fx:
			fx.explode.call_deferred(b.global_position + Vector3.UP * 2.0, 6.0, 0.0)
			fx.burn(b, 40.0, 1.6 if not t.ship else 5.0)
			if not t.ship: # боеукладка срывает башню
				var bb: AABB = tw.get_node("mesh").mesh.get_aabb()
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(bb.size.x, bb.size.y * 0.6, minf(bb.size.z, 3.0))
				cs.shape = bs
				var rb := RigidBody3D.new()
				rb.collision_layer = 4
				rb.collision_mask = 1
				rb.mass = 6000.0 if t.armor > 10.0 else 900.0
				dynamic.add_child(rb)
				rb.global_transform = tw.global_transform
				rb.add_child(cs)
				tw.reparent(rb)
				if b.get_child_count() > 2: b.get_child(b.get_child_count() - 1).queue_free()
				rb.linear_velocity = Vector3(randf_range(-3, 3), randf_range(8, 14), randf_range(-3, 3))
				rb.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3))
				fx.sparks(b.global_position + Vector3.UP * 1.5, Vector3.UP, 120.0)
			fx.message.emit("Цель уничтожена: %d из %d" % [killed, targets.size()])

## Точка старта: [положение, курс, начальная скорость]
func spawn(i: int) -> Array:
	match i:
		1: return [Vector3(80, BASE, 230), 0.0, 0.0]
		2: return [Vector3(-420, height(-420, -100), -100), 0.6, 0.0]
		3: return [Vector3(-1830, 0.0, 0), 0.0, 0.0]
		4: return [Vector3(0, 450, 700), 0.0, 75.0]
	return [Vector3(0, BASE + 0.06, 450), 0.0, 0.0]
