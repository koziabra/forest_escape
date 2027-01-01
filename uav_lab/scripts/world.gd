extends Node3D
## Полигон: рельеф, лес, небо, цели и расчёт взрыва

const L := preload("res://scripts/lib.gd")
const Target := preload("res://scripts/target.gd")
const Fx := preload("res://scripts/fx.gd")

signal shock_at_camera(kpa: float)
signal report(text: String)

const Data := preload("res://scripts/world_data.gd")
const N := 1025            # карта 8,2 × 8,2 км, точка рельефа каждые 8 м
const CELL := 8.0
const EDGE := 3850.0       # дальше связь теряется
const WATER := -4.0
const LAKE := Vector3(2000, 0, 1500)
const AIR := Vector3(-1900, 0, 1100)
const RUN_DIR := Vector2(0, 1)
const RUN_HALF := 650.0
# места: имя, точка, высота площадки, радиус выровненной земли; start — откуда можно взлетать
const PLACES := [
	{"id": "range", "n": "Полигон", "p": Vector3(0, 0, 0), "y": 0.0, "flat": 0.0, "start": Vector3(0, 0, 0)},
	{"id": "air", "n": "Аэродром", "p": AIR, "y": 7.0, "flat": 130.0, "start": Vector3(-1900, 0, 1680)},
	{"id": "town", "n": "Учебный городок", "p": Vector3(1500, 0, -1300), "y": 12.0, "flat": 230.0, "start": Vector3(1420, 0, -1060)},
	{"id": "far", "n": "Дальний рубеж", "p": Vector3(-1700, 0, -1500), "y": 15.0, "flat": 260.0, "start": Vector3(-1600, 0, -1230)},
	{"id": "lake", "n": "Озеро", "p": Vector3(1290, 0, 1160), "y": 3.0, "flat": 60.0, "start": Vector3(1290, 0, 1160)},
	{"id": "gorge", "n": "Ущелье", "p": Vector3(-560, 0, -1960), "y": 42.0, "flat": 50.0, "start": Vector3(-560, 0, -1960)},
	{"id": "wind", "n": "Ветряки", "p": Vector3(3050, 0, -450), "y": 0.0, "flat": 0.0},
	{"id": "mast", "n": "Радиомачта", "p": Vector3(-3000, 0, -250), "y": 0.0, "flat": 0.0},
]
const ROADS := [
	[[17, -290], [60, -430], [150, -650], [420, -860], [800, -980], [1180, -1180], [1500, -1300], [1900, -1290], [2300, -1100], [2750, -760], [3050, -450]],
	[[150, -650], [-180, -800], [-650, -930], [-1150, -1220], [-1700, -1500], [-2200, -1420], [-2700, -950], [-3000, -250]],
	[[9, 160], [-60, 380], [-120, 640], [-520, 860], [-1100, 980], [-1560, 1060], [-1830, 1100]],
	[[-120, 640], [240, 850], [640, 1020], [1000, 1080], [1290, 1160]],
	[[240, 850], [420, 1250], [420, 1650], [350, 2100], [250, 2500], [500, 2900], [700, 3250]],
	[[-650, -930], [-760, -1300], [-650, -1650], [-560, -1960]],
	[[1500, -1060], [1500, -1560]], [[1290, -1300], [1290, -1480], [1710, -1480], [1710, -1120], [1290, -1120], [1290, -1300]],
]
var data: Data
var focus := Vector3.ZERO     # вокруг этой точки деревья твёрдые
var hour_sun := 1.0
var _near := {}
var _solid := {}
var _forest := PackedByteArray()
var _tree_ms: Array = []
var _tshape: CylinderShape3D
var _rotors: Array = []
var hm := PackedFloat32Array()
var d: Dictionary
var fx: Node3D
var wind0 := Vector3.ZERO
var gust := 0.0
var nz := FastNoiseLite.new()
var targets: Array = []
var blocks := {}
var grass_mat: ShaderMaterial
var sun_light: DirectionalLight3D
var env: Environment
var time := 0.0
var total := 0
var killed := 0
var sock: Node3D
var _arrive: Array = []
var _sounds: Array = []
var gfx := 1

func build(design: Dictionary) -> void:
	d = design
	gfx = int(d.gfx)
	seed(5)
	var a := deg_to_rad(d.wdir)
	wind0 = Vector3(sin(a), 0, -cos(a)) * float(d.wind)
	gust = d.gust / 100.0
	nz.frequency = 0.02
	RenderingServer.global_shader_parameter_set("wind_v", wind0)
	_sky()
	_terrain()
	_trees()
	_range()
	_places()
	for q in targets: _cull(q)
	fx = Fx.new()
	fx.wind = wind0
	fx.q = [.5, 1.0, 1.5][gfx]
	var day: float = smoothstep(-.1, .3, _sun_dir().y)
	fx.sun = Vector3(sun_light.light_color.r, sun_light.light_color.g, sun_light.light_color.b) * (day * .95 + .03)
	fx.amb = Vector3(.42, .47, .55) * (day * .85 + .05)
	add_child(fx)

func _sun_dir() -> Vector3:
	var h: float = (d.tod - 6.0) / 12.0 * PI
	return Vector3(cos(h) * .8, sin(h) * .82, -.42 * absf(sin(h)) + .38).normalized()

func _sky() -> void:
	var sd := _sun_dir()
	var el := sd.y
	var day := smoothstep(-.06, .22, el)
	var ext := Vector3(exp(-.058 * .42 / (maxf(el, 0) + .07) * 1.2), exp(-.135 * .42 / (maxf(el, 0) + .07) * 1.2), exp(-.331 * .42 / (maxf(el, 0) + .07) * 1.2))
	var sc := Color(ext.x, ext.y, ext.z)
	var over: float = smoothstep(.55, 1.0, d.cloud / 100.0)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = lerpf(5.0, 1.0, day)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.tonemap_exposure = lerpf(2.2, 1.05, day)
	env.glow_enabled = gfx > 0
	env.glow_intensity = .45
	env.glow_bloom = .02
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.06
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = .00012 + pow(d.fog / 100.0, 2.0) * .016
	env.fog_light_color = Color(.62, .70, .80).lerp(sc, .35) * (day * .92 + .02)
	env.fog_sun_scatter = .25 * day
	env.fog_sky_affect = d.fog / 100.0 * .8
	env.fog_aerial_perspective = .0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun_light = DirectionalLight3D.new()
	add_child(sun_light)
	var ld := sd if el > -.02 else Vector3(-sd.x, absf(el) + .25, -sd.z).normalized()
	sun_light.look_at_from_position(ld * 10.0, Vector3.ZERO, Vector3.UP if absf(ld.y) < .99 else Vector3.RIGHT)
	sun_light.light_color = sc if el > -.02 else Color(.6, .72, 1)
	sun_light.light_energy = (3.1 * smoothstep(-.02, .2, el) * (1.0 - over * .75) + .12) if el > -.02 else .8
	sun_light.shadow_enabled = gfx > 0
	sun_light.shadow_opacity = 1.0 - over * .5
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if gfx < 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_max_distance = [40, 90, 170][gfx]
	sun_light.shadow_normal_bias = 1.4
	sun_light.shadow_blur = 1.2
	# запекаем небо в текстуру
	var vp := SubViewport.new()
	vp.size = Vector2i(2048, 1024) if gfx > 0 else Vector2i(1024, 512)
	vp.use_hdr_2d = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var r := ColorRect.new()
	r.size = Vector2(vp.size)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/sky_bake.gdshader")
	m.set_shader_parameter("sun_dir", sd)
	m.set_shader_parameter("cover", d.cloud / 100.0)
	m.set_shader_parameter("haze", d.fog / 100.0)
	m.set_shader_parameter("night", 1.0 - smoothstep(-.12, .08, el))
	m.set_shader_parameter("sun_col", Vector3(sc.r, sc.g, sc.b))
	r.material = m
	vp.add_child(r)
	add_child(vp)
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = vp.get_texture()
	var sky := Sky.new()
	sky.sky_material = pm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	# после первого кадра фиксируем картинку и освобождаем вьюпорт
	_freeze_sky(vp, pm)

func _freeze_sky(vp: SubViewport, pm: PanoramaSkyMaterial) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() == "headless" or not is_instance_valid(vp): return
	var img := vp.get_texture().get_image()
	if img and not img.is_empty():
		img.generate_mipmaps()
		pm.panorama = ImageTexture.create_from_image(img)
		vp.queue_free()

func height(x: float, z: float) -> float:
	var fx_ := clampf(x / CELL + (N - 1) * .5, 0, N - 1.001)
	var fz := clampf(z / CELL + (N - 1) * .5, 0, N - 1.001)
	var i := int(fx_)
	var k := int(fz)
	var u := fx_ - i
	var v := fz - k
	# земля состоит из треугольников, высота берётся ровно с них
	var q := k * N + i
	var y := hm[q] + u * (hm[q + 1] - hm[q]) + v * (hm[q + N] - hm[q]) if u + v < 1.0 else hm[q + N + 1] + (1.0 - u) * (hm[q + N] - hm[q + N + 1]) + (1.0 - v) * (hm[q + 1] - hm[q + N + 1])
	return y * CELL

## Уровень воды в этом месте; если сухо — глубоко под землёй
func water_at(x: float, z: float) -> float:
	return WATER if height(x, z) < WATER else -1000.0

## Густота леса 0…1
func forest_at(x: float, z: float) -> float:
	var i := int(x / 32.0 + 128.0)
	var k := int(z / 32.0 + 128.0)
	return _forest[k * 256 + i] / 255.0 if i >= 0 and k >= 0 and i < 256 and k < 256 and not _forest.is_empty() else 0.0

func wind_at(p: Vector3, t: float) -> Vector3:
	# у земли ветер слабее, порывы — бегущий шум
	var g := height(p.x, p.z)
	var h := maxf(p.y - maxf(g, WATER), .1)
	var k := clampf(pow(h / 10.0, .16), .35, 1.5)
	var sp := wind0.length()
	var q := gust * (sp * .55 + .4)
	# в лесу между стволами почти штиль, над кронами — болтанка
	var wood := forest_at(p.x, p.z) * (1.0 - smoothstep(7.0, 20.0, h))
	k *= 1.0 - .7 * wood
	# склон: с наветренной стороны поток идёт вверх, за гребнем вниз и с завихрениями
	var gx := (height(p.x + 40, p.z) - height(p.x - 40, p.z)) / 80.0
	var gz := (height(p.x, p.z + 40) - height(p.x, p.z - 40)) / 80.0
	var up := (wind0.x * gx + wind0.z * gz) * k * exp(-h / 160.0) * clampf(h / 15.0, 0, 1)
	var lee := 0.0
	if sp > .5:
		var back := p - wind0 / sp * 150.0
		lee = clampf((height(back.x, back.z) - g - h * .6) / 50.0, 0, 1)
		k *= 1.0 - .55 * lee
		up *= 1.0 - .4 * lee
		q *= 1.0 + 1.3 * lee
	# термики: солнце греет землю, столбы тёплого воздуха сносит ветром
	var c := nz.get_noise_2d((p.x - wind0.x * (t * .6 + h * .25)) * .22 + 700.0, (p.z - wind0.z * (t * .6 + h * .25)) * .22)
	up += hour_sun * (smoothstep(.12, .5, c) * 4.2 - .45) * smoothstep(15.0, 220.0, h) * (1.0 - smoothstep(900.0, 1500.0, h))
	return wind0 * k + Vector3(0, up, 0) + Vector3(nz.get_noise_3d(p.x + t * 24, p.y, p.z), nz.get_noise_3d(p.y, p.z + t * 28, p.x) * .5, nz.get_noise_3d(p.z, p.x + t * 24, p.y + 99)) * q * 2.4 * clampf(h * .4, .1, 1)

func _terrain() -> void:
	data = load("res://assets/world.res")
	hm = data.h
	hour_sun = clampf(_sun_dir().y * 1.3, 0, 1) * (1.0 - .8 * d.cloud / 100.0) * clampf((d.temp + 5.0) / 20.0, .1, 1.3)
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RF, hm.to_byte_array())
	var ht := ImageTexture.create_from_image(img)
	var mask := ImageTexture.create_from_image(data.mask)
	var fm := data.mask.duplicate() as Image
	fm.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	var fb := fm.get_data()
	_forest.resize(65536)
	for i in 65536: _forest[i] = fb[i * 3 + 2]
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://shaders/ground.gdshader")
	for t in ["grass", "dirt", "grass_n", "dirt_n"]: gm.set_shader_parameter(t, L.tex(t))
	gm.set_shader_parameter("conc", L.tex("concrete"))
	gm.set_shader_parameter("hmap", ht)
	gm.set_shader_parameter("mask", mask)
	var pd: Vector3 = PLACES[int(d.start)].start
	gm.set_shader_parameter("pad2", Vector2(pd.x, pd.z))
	# рельеф — куски по 512 м; форму даёт вершинный шейдер, вдали сетка реже
	var step := [1, 2, 4, 8]
	var reach := [[0.0, 450.0, 1100.0, 2400.0], [0.0, 700.0, 1500.0, 3000.0], [0.0, 1000.0, 2200.0, 4200.0]][gfx] as Array
	var ms := []
	for q: int in step: ms.append(_grid(q))
	for k in 16:
		for i in 16:
			var lo := 1e9
			var hi := -1e9
			for v in range(0, 65, 4):
				for u in range(0, 65, 4):
					var y := hm[(k * 64 + v) * N + i * 64 + u]
					lo = minf(lo, y)
					hi = maxf(hi, y)
			for q in 4:
				var mi := L.add(self, ms[q], gm, Vector3((i - 8) * 512.0, 0, (k - 8) * 512.0))
				mi.custom_aabb = AABB(Vector3(0, lo * CELL - 30, 0), Vector3(512, (hi - lo) * CELL + 40, 512))
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_begin = reach[q]
				if q < 3: mi.visibility_range_end = reach[q + 1]
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hs := HeightMapShape3D.new()
	hs.map_width = N
	hs.map_depth = N
	hs.map_data = hm
	cs.shape = hs
	cs.scale = Vector3.ONE * CELL
	body.add_child(cs)
	add_child(body)
	# вода
	var pm := PlaneMesh.new()
	pm.size = Vector2(8190, 8190)
	var wm := ShaderMaterial.new()
	wm.shader = preload("res://shaders/water.gdshader")
	wm.set_shader_parameter("hmap", ht)
	wm.set_shader_parameter("rip", L.tex("dirt_n"))
	var wa := L.add(self, pm, wm, Vector3(0, WATER, 0))
	wa.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# трава вокруг камеры
	if gfx == 0: return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := PI * k / 3
		var x := Vector3(cos(a), 0, sin(a)) * .34
		for v in [[-x, 0, 1], [x, 1, 1], [x + Vector3(0, .42, 0), 1, 0], [-x, 0, 1], [x + Vector3(0, .42, 0), 1, 0], [-x + Vector3(0, .42, 0), 0, 0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v[1], v[2]))
			st.add_vertex(v[0])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = [0, 14000, 30000][gfx]
	var ar: float = [0, 46.0, 72.0][gfx]
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * randf_range(.7, 1.2)), Vector3(randf() * ar, 0, randf() * ar)))
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = preload("res://shaders/grass.gdshader")
	grass_mat.set_shader_parameter("tex", L.tex("blades"))
	grass_mat.set_shader_parameter("dirt", L.tex("dirt"))
	grass_mat.set_shader_parameter("hmap", ht)
	grass_mat.set_shader_parameter("mask", mask)
	grass_mat.set_shader_parameter("area", ar)
	grass_mat.set_shader_parameter("pad2", Vector2(pd.x, pd.z))
	var g := MultiMeshInstance3D.new()
	g.multimesh = mm
	g.material_override = grass_mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.custom_aabb = AABB(Vector3(-4200, -100, -4200), Vector3(8400, 900, 8400))
	add_child(g)

## Плоская сетка куска с «юбкой» по краю, закрывающей щели между уровнями детализации
func _grid(st: int) -> ArrayMesh:
	var n := 64 / st + 3
	var vs := PackedVector3Array()
	var ix := PackedInt32Array()
	for k in n:
		for i in n:
			var x := clampi(i - 1, 0, n - 3)
			var z := clampi(k - 1, 0, n - 3)
			vs.append(Vector3(x * st * CELL, -6.0 * st if x != i - 1 or z != k - 1 else 0.0, z * st * CELL))
			if i < n - 1 and k < n - 1:
				var q := k * n + i
				ix.append_array([q, q + 1, q + n, q + 1, q + n + 1, q + n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_INDEX] = ix
	var ns := PackedVector3Array()
	ns.resize(vs.size())
	ns.fill(Vector3.UP)
	var ts := PackedFloat32Array()
	for i in vs.size(): ts.append_array([1, 0, 0, 1])
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TANGENT] = ts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

func _tree_mesh(pine: bool, lod: bool) -> ArrayMesh:
	var am := ArrayMesh.new()
	var tr := SurfaceTool.new()
	tr.append_from(L.cyl(.05 if pine else .1, .24, 11.0 if pine else 6.0, 7 if not lod else 4), 0, Transform3D(Basis(), Vector3(0, 5.5 if pine else 3.0, 0)))
	tr.commit(am)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rn := RandomNumberGenerator.new()
	rn.seed = 3
	var quad := func(o: Vector3, r: Vector3, u: Vector3, nc: Vector3, sh: float):
		for v in [[-r, 0, 1], [r, 1, 1], [r + u, 1, 0], [-r, 0, 1], [r + u, 1, 0], [-r + u, 0, 0]]:
			var p: Vector3 = o + v[0]
			st.set_normal((p - nc).normalized())
			st.set_uv(Vector2(v[1], v[2]))
			st.set_color(Color(1, 1.0 - v[2], sh * lerpf(1.0, .55, v[2])))
			st.add_vertex(p)
	if pine:
		var levels := 5 if lod else 13
		var per := 3 if lod else 5
		for i in levels:
			var f := float(i) / (levels - 1)
			var y := lerpf(1.6, 11.2, f)
			var len := lerpf(3.1, .7, pow(f, .85)) * (1.25 if lod else 1.0)
			for k in per:
				var a := TAU * k / per + i * 2.4 + rn.randf() * .5
				var o := Vector3(cos(a), 0, sin(a))
				var u := (o * len + Vector3(0, -len * lerpf(.42, .05, f), 0))
				var side := Vector3(-sin(a), 0, cos(a)) * len * (.62 if not lod else 1.0)
				quad.call(Vector3(0, y, 0), side, u, Vector3(0, y - 2.0, 0), lerpf(.75, 1.2, f))
		for k in 2:
			quad.call(Vector3(0, 10.4, 0), Vector3(cos(k * PI / 2), 0, sin(k * PI / 2)) * .55, Vector3(0, 1.9, 0), Vector3(0, 8, 0), 1.2)
	else:
		for i in (12 if lod else 40):
			var v := Vector3(rn.randfn(), rn.randfn() * .8, rn.randfn()).normalized() * pow(rn.randf(), .4)
			var c := Vector3(0, 6.6, 0) + v * Vector3(2.7, 2.7, 2.7)
			var a := rn.randf() * TAU
			var s := (1.9 if lod else 1.25) * rn.randf_range(.8, 1.2)
			var r := Vector3(cos(a), rn.randf_range(-.4, .4), sin(a)) * s
			var u := r.cross(Vector3(rn.randfn(), rn.randfn(), rn.randfn())).normalized() * s * 2
			quad.call(c - u * .5, r, u, Vector3(0, 5.6, 0), lerpf(.6, 1.2, clampf((c.y - 4.2) / 5.0, 0, 1)))
	st.commit(am)
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://shaders/foliage.gdshader")
	fm.set_shader_parameter("tex", L.tex("pine" if pine else "leaf"))
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(.23, .16, .11) if pine else Color(.45, .43, .38)
	bark.roughness = 1
	am.surface_set_material(0, bark)
	am.surface_set_material(1, fm)
	return am

func _trees() -> void:
	_tree_ms = [_tree_mesh(true, false), _tree_mesh(true, true), _tree_mesh(false, false), _tree_mesh(false, true)]
	_tshape = CylinderShape3D.new()
	_tshape.radius = .25
	_tshape.height = 9
	# дальний лес: простые конусы и шары, вблизи их прячет шейдер
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://shaders/far_tree.gdshader")
	fm.set_shader_parameter("from", _far_from())
	for pine: bool in [true, false]:
		var mesh := _far_mesh(pine)
		for bk in 8:
			for bi in 8:
				var buf := PackedFloat32Array()
				for ck in range(bk * 8, bk * 8 + 8):
					for ci in range(bi * 8, bi * 8 + 8):
						for q in _chunk(ck * 64 + ci):
							var s := data.trees[q + 3]
							if s > 0.0 != pine: continue
							var x := data.trees[q]
							var z := data.trees[q + 1]
							s = absf(s)
							buf.append_array([s, 0, 0, x, 0, s, 0, height(x, z) - .15, 0, 0, s, z])
				if buf.is_empty(): continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = mesh
				mm.instance_count = buf.size() / 12
				mm.buffer = buf
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				mi.material_override = fm
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)

func _far_from() -> float: return [260.0, 380.0, 560.0][gfx]

## Номера чисел, с которых начинаются деревья куска; на слабой графике берём не все
func _chunk(c: int) -> Array:
	var a := data.first[c]
	var b := data.first[c + 1]
	return range(a * 4, (a + int((b - a) * [.4, .7, 1.0][gfx])) * 4, 4)

func _far_mesh(pine: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [[12.0, 0.0], [1.4, 2.7]] if pine else [[9.6, 0.0], [7.0, 2.7], [3.4, 1.7]]
	for j in rings.size() - 1:
		for i in 5:
			var v := []
			for q in [[j, i], [j, i + 1], [j + 1, i], [j + 1, i + 1]]:
				var a: float = TAU * q[1] / 5.0
				v.append(Vector3(cos(a) * rings[q[0]][1], rings[q[0]][0], sin(a) * rings[q[0]][1]))
			for q: int in ([0, 3, 2] if rings[j][1] == 0.0 else [0, 1, 3, 0, 3, 2]):
				st.set_normal((v[q] * Vector3(1, 0, 1) + Vector3(0, .9 + .25 * v[q].y - 1.2, 0)).normalized())
				st.set_color(Color(1, 1, .5 + .5 * v[q].y / 11.0, 0.0 if pine else 1.0))
				st.add_vertex(v[q])
	return st.commit()

## Подробные деревья есть только у камеры: куски подгружаются по дороге
func _stream(cam: Vector3, budget: int) -> void:
	var rng := _far_from() + 130.0
	var ci := floori(cam.x / 128.0) + 32
	var ck := floori(cam.z / 128.0) + 32
	var w := ceili(rng / 128.0)
	for key in _near.keys():
		var c := Vector2((key % 64 - 31.5) * 128.0, (key / 64 - 31.5) * 128.0)
		if c.distance_to(Vector2(cam.x, cam.z)) > rng + 260.0:
			for n in _near[key]: n.queue_free()
			_near.erase(key)
	var todo := []
	for k in range(maxi(ck - w, 0), mini(ck + w + 1, 64)):
		for i in range(maxi(ci - w, 0), mini(ci + w + 1, 64)):
			if _near.has(k * 64 + i): continue
			var dist := Vector2((i - 31.5) * 128.0 - cam.x, (k - 31.5) * 128.0 - cam.z).length()
			if dist < rng: todo.append([dist, k * 64 + i])
	todo.sort()
	for q in todo.slice(0, budget): _near_chunk(q[1])

func _near_chunk(c: int) -> void:
	var list := []
	_near[c] = list
	var o := Vector3((c % 64 - 31.5) * 128.0, 0, (c / 64 - 31.5) * 128.0)
	o.y = height(o.x, o.z)
	var buf := [PackedFloat32Array(), PackedFloat32Array()]
	for q in _chunk(c):
		var x := data.trees[q]
		var z := data.trees[q + 1]
		var a := data.trees[q + 2]
		var s := absf(data.trees[q + 3])
		var sy := s * (.9 + fmod(a * 7.0, 1.0) * .25)
		(buf[0 if data.trees[q + 3] > 0.0 else 1] as PackedFloat32Array).append_array([cos(a) * s, 0, sin(a) * s, x - o.x, 0, sy, 0, height(x, z) - .15 - o.y, -sin(a) * s, 0, cos(a) * s, z - o.z])
	var lod_d: float = [70.0, 170.0, 300.0][gfx]
	for kind in 2:
		if buf[kind].is_empty(): continue
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _tree_ms[kind * 2 + lod]
			mm.instance_count = buf[kind].size() / 12
			mm.buffer = buf[kind]
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.position = o
			if lod == 0:
				mi.visibility_range_end = lod_d
			else:
				mi.visibility_range_begin = lod_d
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			list.append(mi)

## Стволы становятся твёрдыми только рядом с аппаратом
func _harden(p: Vector3) -> void:
	var ci := floori(p.x / 128.0) + 32
	var ck := floori(p.z / 128.0) + 32
	for k in range(maxi(ck - 1, 0), mini(ck + 2, 64)):
		for i in range(maxi(ci - 1, 0), mini(ci + 2, 64)):
			var c := k * 64 + i
			if _solid.has(c): continue
			var body := StaticBody3D.new()
			_solid[c] = body
			for q in _chunk(c):
				var x := data.trees[q]
				var z := data.trees[q + 1]
				PhysicsServer3D.body_add_shape(body.get_rid(), _tshape.get_rid(), Transform3D(Basis(), Vector3(x, height(x, z) + 4.0, z)))
			add_child(body)

# ------------------------------------------------------------------ объекты полигона
func _static(mesh: Mesh, m: Material, p: Vector3, r := Vector3.ZERO, box := Vector3.ZERO) -> StaticBody3D:
	var b := StaticBody3D.new()
	add_child(b)
	b.position = p + Vector3(0, height(p.x, p.z), 0)
	b.rotation_degrees = r
	L.add(b, mesh, m)
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = box if box != Vector3.ZERO else mesh.get_aabb().size
	c.shape = s
	b.add_child(c)
	return b

func _target(kind: String, title: String, p: Vector3, ry: float, sz: Vector3, off: Vector3, mass: float) -> RigidBody3D:
	var t := Target.new()
	t.kind = kind
	t.title = title
	t.world = self
	t.mass = mass
	add_child(t)
	t.position = p + Vector3(0, height(p.x, p.z), 0)
	t.rotation_degrees.y = ry
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = sz
	c.shape = s
	c.position = off
	t.add_child(c)
	t.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	t.center_of_mass = off * Vector3(1, .75, 1)
	t.area = maxf(sz.x, sz.z) * sz.y
	t.sleeping = true
	targets.append(t)
	if title != "": total += 1
	return t

func _range() -> void:
	var conc := L.mat("concrete", Color(.95, .95, .93), .9, 0, .35)
	var steel := L.mat("metal", Color(.45, .47, .5), .5, .7, .6)
	var dark := L.mat("", Color(.04, .04, .045), .8, 0, 1)
	# ангар-арка
	var ring := []
	for i in 17:
		var a := PI * i / 16
		var r := PackedVector3Array()
		for q in [[8.0, -11.0], [8.0, 11.0], [8.25, 11.0], [8.25, -11.0]]:
			var w: float = q[0] + (.06 if i % 2 else 0.0)
			r.append(Vector3(cos(a) * w, sin(a) * w * .85, q[1]))
		ring.append(r)
	var hg := _static(L.loft(ring, true), L.mat("metal", Color(.42, .47, .42), .55, .5, .35), Vector3(-34, 0, 14), Vector3(0, 65, 0), Vector3(.1, .1, .1))
	for x: float in [-1, 1]:
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = Vector3(2.5, 9, 22)
		c.shape = s
		c.position = Vector3(x * 7, 2, 0)
		hg.add_child(c)
	L.add(hg, L.box(15.6, 6.6, .3), steel, Vector3(0, 3.2, 10.6))
	# вышка
	for x: float in [-1, 1]:
		for z: float in [-1, 1]:
			L.add(self, L.cyl(.13, .15, 9, 10), steel, Vector3(26 + x * 1.6, 4.5 + height(26, 18), 18 + z * 1.6))
	for k in 4:
		for r in 2:
			L.add(self, L.box(4.4, .07, .07), steel, Vector3(26, 1.4 + k * 2.1 + height(26, 18), 18 + (1.6 if r else -1.6)), Vector3(0, 0, 33 if (k + r) % 2 else -33))
	var cab := _static(L.bevel(4.6, .3, 4.6, .05), conc, Vector3(26, 9, 18))
	L.add(cab, L.bevel(4.2, 1.0, 4.2, .05), L.mat("metal", Color(.8, .8, .78), .6, .2, .6), Vector3(0, .65, 0))
	L.add(cab, L.bevel(4.0, 1.2, 4.0, .03), L.mat("", Color(.05, .08, .1), .05, .6, 1), Vector3(0, 1.75, 0))
	L.add(cab, L.bevel(5.0, .25, 5.0, .08), steel, Vector3(0, 2.45, 0))
	# ветроуказатель
	L.add(self, L.cyl(.04, .06, 7, 8), steel, Vector3(13, 3.5 + height(13, 6), 6))
	sock = Node3D.new()
	add_child(sock)
	sock.position = Vector3(13, 6.9 + height(13, 6), 6)
	for i in 5:
		L.add(sock, L.cyl(.3 - i * .035, .3 - (i + 1) * .035, .5, 14), L.mat("", Color(.95, .3, .05) if i % 2 == 0 else Color(.9, .9, .88), .8, 0, 1), Vector3(0, 0, -.3 - i * .5), Vector3(-90, 0, 0))
	# бетонные блоки
	for i in 14:
		_static(L.bevel(2.4, .9, .6, .08), conc, Vector3(-40 + i * 6.1, .45, -34 - (i % 3) * .4), Vector3(0, randf_range(-8, 8), 0))
	for i in 4:
		var m := (i + 1) * 100
		if m > 350: continue
		var pp := Vector3(-24, 0, -m)
		L.add(self, L.cyl(.05, .05, 3, 8), steel, pp + Vector3(0, 1.5 + height(pp.x, pp.z), 0))
		var sg := Label3D.new()
		sg.text = "%d м" % m
		sg.font_size = 220
		sg.pixel_size = .006
		sg.outline_size = 40
		sg.modulate = Color(1, .9, .5)
		sg.position = pp + Vector3(0, 3.6 + height(pp.x, pp.z), 0)
		add_child(sg)
	# бункеры
	for q in [[-52.0, -150.0, 25.0], [48.0, -260.0, -30.0]]:
		var b := _static(L.bevel(9, 2.6, 7, .5), conc, Vector3(q[0], 1.0, q[1]), Vector3(0, q[2], 0))
		L.add(b, L.box(5.5, .45, .3), dark, Vector3(0, .35, 3.42))
		L.add(b, L.bevel(10, .5, 8, .2), conc, Vector3(0, 1.45, 0))
	# цели
	_truck(Vector3(-12, 0, -78), 35)
	_truck(Vector3(3, 0, -168), -70)
	_truck(Vector3(24, 0, -176), 100)
	_tank(Vector3(-16, 0, -128), 20)
	_tank(Vector3(28, 0, -232), 150)
	_tank(Vector3(-30, 0, -300), -40)
	var cols := [Color(.55, .16, .1), Color(.12, .27, .42), Color(.5, .42, .16), Color(.3, .36, .3)]
	for i in 7:
		var p: Vector3 = [Vector3(30, 0, -92), Vector3(33.2, 0, -92.4), Vector3(31.6, 2.62, -92.2), Vector3(-44, 0, -205), Vector3(-40.6, 0, -206), Vector3(20, 0, -318), Vector3(52, 0, -140)][i]
		_container(p, 90.0 if i in [5] else 3.0, cols[i % 4])
	for g in [Vector3(8, 0, -96), Vector3(-26, 0, -178), Vector3(14, 0, -240)]:
		for i in 7:
			_barrel(g + Vector3((i % 3) * .75, 0, (i / 3) * .75), i)
	_radar(Vector3(-4, 0, -270))
	_house(Vector3(22, 0, -58), 12, 0)
	if gfx > 0: _house(Vector3(-32, 0, -240), -20, 1)
	_wall(Vector3(-14, 0, -56), 0, 2)

# ------------------------------------------------------------------ дальние места
## Мелочь не рисуем издалека: у одной цели под сотню деталей
func _cull(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D and c.mesh:
			var sz: float = c.mesh.get_aabb().size.length()
			c.visibility_range_end = clampf(sz * 260.0, 120.0, 1600.0)
		_cull(c)

func _sheds(c: Vector3, n: int) -> void:
	for j in n:
		var ring := []
		for i in 13:
			var a := PI * i / 12
			var r := PackedVector3Array()
			for q in [[11.0, -15.0], [11.0, 15.0], [11.3, 15.0], [11.3, -15.0]]: r.append(Vector3(cos(a) * q[0], sin(a) * q[0] * .8, q[1]))
			ring.append(r)
		var p := c + Vector3(0, 0, j * 42)
		var b := _static(L.loft(ring, true), L.mat("metal", Color(.5, .55, .56), .55, .5, .35), p, Vector3(0, 90, 0), Vector3(20, 14, 30))
		L.add(b, L.box(21, 8.6, .3), L.mat("metal", Color(.3, .34, .38), .6, .4, .5), Vector3(0, 4.2, -14.6))

func _batch(mesh: Mesh, list: Array, far: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size(): mm.set_instance_transform(i, list[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = far
	add_child(mi)

func _home_mesh(w: float, h: float, l: float, wall: Color, roof: Color) -> ArrayMesh:
	var am := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.append_from(L.box(w, h, l), 0, Transform3D(Basis(), Vector3(0, h * .5, 0)))
	st.commit(am)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t := w * .42
	for x: float in [-1, 1]:
		var a := Vector3(x * (w * .5 + .4), h - .25, -l * .5 - .4)
		var b := Vector3(0, h + t, -l * .5 - .4)
		var z := Vector3(0, 0, l + .8)
		for v: Vector3 in ([a, b, b + z, a, b + z, a + z] if x > 0 else [a, b + z, b, a, a + z, b + z]): st.add_vertex(v)
	for z: float in [-1, 1]:
		var q := [Vector3(-w * .5, h, z * l * .5), Vector3(w * .5, h, z * l * .5), Vector3(0, h + t - .2, z * l * .5)]
		for v: Vector3 in (q if z < 0 else [q[1], q[0], q[2]]): st.add_vertex(v)
	st.generate_normals()
	st.commit(am)
	st = SurfaceTool.new()
	for f in int(h / 2.8):
		for x in int(l / 3.0):
			for s: float in [-1, 1]:
				st.append_from(L.box(.06, 1.3, 1.1), 0, Transform3D(Basis(), Vector3(s * (w * .5 + .01), 1.7 + f * 2.8, -l * .5 + 1.8 + x * 3.0)))
	for s: float in [-1, 1]:
		st.append_from(L.box(1.0, 2.1, .06), 0, Transform3D(Basis(), Vector3(w * .2 * s, 1.05, s * (l * .5 + .01))))
	st.commit(am)
	am.surface_set_material(0, L.mat("brick", wall, .95, 0, .35))
	var rm := L.mat("metal", roof, .7, .2, .5).duplicate() as StandardMaterial3D
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.surface_set_material(1, rm)
	am.surface_set_material(2, L.mat("", Color(.05, .07, .09), .1, .4, 1))
	return am

func _jet_target(p: Vector3, ry: float) -> void:
	var t := _target("truck", "Самолёт-мишень", p, ry, Vector3(3, 2.2, 11), Vector3(0, 1.9, 0), 7000)
	t.dp_kill = 60
	t.armor = 1
	var g := L.mat("metal", Color(.52, .55, .58), .5, .4, .6)
	var ring := []
	for q in [[-6.0, .1, 1.7], [-4.6, .6, 1.8], [-1.5, .95, 2.0], [2.5, .95, 2.0], [5.6, .5, 2.2]]:
		var r := PackedVector3Array()
		for i in 12: r.append(Vector3(cos(TAU * i / 12) * q[1], q[2] + sin(TAU * i / 12) * q[1], q[0]))
		ring.append(r)
	L.add(t, L.loft(ring, true), g)
	L.add(t, L.bevel(10.5, .18, 2.3, .06), g, Vector3(0, 1.7, .6))
	L.add(t, L.bevel(4.4, .12, 1.3, .04), g, Vector3(0, 2.3, 4.9))
	L.add(t, L.bevel(.14, 2.4, 1.6, .04), g, Vector3(0, 3.5, 4.8))
	L.add(t, L.bevel(.9, .6, 2.2, .2), L.mat("", Color(.03, .05, .07), .05, .6, 1), Vector3(0, 2.85, -2.2))
	for q in [Vector3(0, .35, -3.8), Vector3(-1.5, .35, 1), Vector3(1.5, .35, 1)]: _wheel(t, q, .35, .22)

func _places() -> void:
	var conc := L.mat("concrete", Color(.95, .95, .93), .9, 0, .35)
	var steel := L.mat("metal", Color(.45, .47, .5), .5, .7, .6)
	var white := L.mat("metal", Color(.86, .87, .88), .5, .2, .5)
	var glass := L.mat("", Color(.05, .08, .1), .05, .6, 1)
	# аэродром
	_sheds(AIR + Vector3(95, 0, -60), 3)
	var tw := _static(L.bevel(6, 15, 6, .2), conc, AIR + Vector3(84, 7.5, 130))
	L.add(tw, L.bevel(8.4, 2.6, 8.4, .1), glass, Vector3(0, 8.9, 0))
	L.add(tw, L.bevel(9.4, .4, 9.4, .1), white, Vector3(0, 10.4, 0))
	for i in 4:
		_jet_target(AIR + Vector3(56, 0, -150 + i * 26), 80)
		_static(L.cyl(4, 4, 6, 24), white, AIR + Vector3(120, 3, -130 - i * 11), Vector3.ZERO, Vector3(7, 6, 7))
	_truck(AIR + Vector3(66, 0, 60), 10)
	_truck(AIR + Vector3(66, 0, 75), -5)
	var lamps := []
	for i in 27:
		for x: float in [-23, 23]:
			var p := AIR + Vector3(x, 0, -RUN_HALF + i * 50)
			p.y = height(p.x, p.z) + .25
			lamps.append(Transform3D(Basis(), p))
	var lb := L.box(.35, .5, .35)
	lb.material = L.glow(Color(1, .8, .45), 3.0)
	_batch(lb, lamps, 2500)
	# учебный городок: пустые дома и цели между ними
	var town: Vector3 = PLACES[2].p
	var kinds := [[9.0, 3.2, 12.0, Color(1, .95, .9), Color(.42, .16, .11)], [11.0, 6.0, 15.0, Color(.85, .8, .7), Color(.24, .27, .3)], [13.0, 11.5, 30.0, Color(.9, .9, .88), Color(.3, .3, .32)]]
	var lists := [[], [], []]
	for k in 7:
		for i in 7:
			var p := town + Vector3((i - 3) * 62 + 31 * (1 if i > 2 else -1) * .5, 0, (k - 3) * 52 + 12)
			var r := Vector2(p.x - town.x, p.z - town.z).length()
			if r > 215.0 or minf(absf(p.x - town.x), absf(p.z - town.z)) < 14.0: continue
			if absf(absf(p.x - town.x) - 210.0) < 16.0 or absf(absf(p.z - town.z) - 180.0) < 17.0: continue
			var kd := 2 if r < 75.0 else (1 if (i + k) % 2 else 0)
			p.y = height(p.x, p.z) - .2
			var ry := PI * .5 * ((i * 3 + k) % 2) + sin(i * 9.0 + k) * .06
			lists[kd].append(Transform3D(Basis(Vector3.UP, ry), p))
			var b := StaticBody3D.new()
			add_child(b)
			b.transform = lists[kd][-1]
			var c := CollisionShape3D.new()
			var s := BoxShape3D.new()
			s.size = Vector3(kinds[kd][0], kinds[kd][1] + kinds[kd][0] * .25, kinds[kd][2])
			c.shape = s
			c.position.y = s.size.y * .5
			b.add_child(c)
	for i in 3: _batch(_home_mesh.callv(kinds[i]), lists[i], 3000)
	var wt := _static(L.cyl(4.5, 4.5, 6, 20), white, town + Vector3(-110, 23, 60), Vector3.ZERO, Vector3(8, 6, 8))
	L.add(wt, L.cyl(.3, 4.7, 2, 20), steel, Vector3(0, 4, 0))
	for i in 4: L.add(wt, L.cyl(.22, .22, 21, 8), steel, Vector3(3 if i % 2 else -3, -13, 3 if i > 1 else -3))
	for q in [[6, -60, 0], [-6, 90, 180], [90, 4, 90]]: _truck(town + Vector3(q[0], 0, q[1]), q[2])
	_tank(town + Vector3(-5, 0, 10), 200)
	_tank(town + Vector3(150, 0, -5), 95)
	# дальний рубеж
	var far: Vector3 = PLACES[3].p
	for i in 5: _truck(far + Vector3(-70 + i * 28, 0, 14 - i * 4), 98)
	for i in 4: _tank(far + Vector3(-95 + i * 48, 0, -90 - (i % 2) * 30), 170 + i * 12)
	_radar(far + Vector3(60, 0, -170))
	for q in [[-130, -20, 40], [120, -60, -35], [0, -190, 0]]:
		var b := _static(L.bevel(9, 2.6, 7, .5), conc, far + Vector3(q[0], 1.0, q[1]), Vector3(0, q[2], 0))
		L.add(b, L.bevel(10, .5, 8, .2), conc, Vector3(0, 1.45, 0))
		L.add(b, L.box(5.5, .45, .3), L.mat("", Color(.04, .04, .045), .8, 0, 1), Vector3(0, .35, 3.42))
	for i in 9: _barrel(far + Vector3(20 + (i % 3) * .75, 0, 60 + (i / 3) * .75), i)
	# озеро: плавучая площадка и причал
	var rf := _static(L.bevel(16, 1.2, 16, .15), conc, Vector3(0, 0, 0))
	rf.position = LAKE + Vector3(-60, WATER + .3, 20)
	for x: float in [-7.4, 7.4]:
		for z: float in [-7.4, 7.4]: L.add(rf, L.cyl(.12, .12, 1.6, 8), L.glow(Color(1, .5, .1), 2), Vector3(x, 1.2, z))
	# мост: настил между берегами
	var a := Vector3(385, 0, 1990)
	var e := Vector3(315, 0, 2215)
	a.y = height(a.x, a.z) + .3
	e.y = height(e.x, e.z) + .3
	var br := StaticBody3D.new()
	add_child(br)
	var ln := a.distance_to(e)
	br.look_at_from_position((a + e) * .5, e)
	L.add(br, L.box(8, .7, ln), conc, Vector3(0, -.35, 0))
	for x: float in [-1, 1]:
		L.add(br, L.box(.18, .18, ln), steel, Vector3(x * 3.8, 1.1, 0))
		for i in 18: L.add(br, L.box(.14, 1.1, .14), steel, Vector3(x * 3.8, .55, (i - 8.5) * ln / 18))
	for i in 4:
		var pz := (i - 1.5) * ln * .2
		_pole_col(br, Vector3(6, 14, 2), Vector3(0, -7.6, pz))
		L.add(br, L.box(6, 14, 2), conc, Vector3(0, -7.6, pz))
	_pole_col(br, Vector3(8, .7, ln), Vector3(0, -.35, 0))
	# ветряки
	for i in 6:
		var p := Vector3(2810 + i * 95, 0, -640 + (i % 3) * 170 + i * 20)
		p.y = height(p.x, p.z)
		var b := StaticBody3D.new()
		add_child(b)
		b.position = p
		L.add(b, L.cyl(1.1, 2.0, 70, 18), white, Vector3(0, 35, 0))
		_pole_col(b, Vector3(2.6, 70, 2.6), Vector3(0, 35, 0))
		b.rotation.y = atan2(wind0.x, wind0.z) + PI if wind0.length() > .1 else 0.0
		L.add(b, L.bevel(2.8, 2.8, 8, .5), white, Vector3(0, 71, -.5))
		var ro := Node3D.new()
		b.add_child(ro)
		ro.position = Vector3(0, 71, 4.2)
		L.add(ro, L.cyl(1.0, 1.3, 1.6, 16), white, Vector3.ZERO, Vector3(90, 0, 0))
		for k in 3:
			var ar := Node3D.new()
			ro.add_child(ar)
			ar.rotation.z = TAU * k / 3 + i
			L.add(ar, L.bevel(1.5, 30, .3, .1), white, Vector3(0, 16, 0), Vector3(0, 12, 0))
		_rotors.append([ro, clampf(wind0.length() * .18, 0.0, 1.7)])
	# радиомачта
	var mp := Vector3(-3000, 0, -250)
	mp.y = height(mp.x, mp.z)
	var mb := StaticBody3D.new()
	add_child(mb)
	mb.position = mp
	_pole_col(mb, Vector3(2, 90, 2), Vector3(0, 45, 0))
	var red := L.mat("metal", Color(.75, .12, .08), .6, .2, .5)
	for i in 9:
		for x: float in [-.8, .8]:
			for z: float in [-.8, .8]: L.add(mb, L.box(.16, 10, .16), red if i % 2 else white, Vector3(x, 5 + i * 10, z))
		for k in 4:
			for z: float in [-.8, .8]: L.add(mb, L.box(2.9, .08, .08), red if i % 2 else white, Vector3(0, 1.25 + i * 10 + k * 2.5, z), Vector3(0, 0, 56 if k % 2 else -56))
	L.add(mb, L.cyl(.25, .25, .6, 10), L.glow(Color(1, .05, .02), 6), Vector3(0, 90.4, 0))

func _pole_col(b: StaticBody3D, sz: Vector3, p: Vector3) -> void:
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = sz
	c.shape = s
	c.position = p
	b.add_child(c)

func _wheel(t: Node3D, p: Vector3, r: float, w: float) -> void:
	L.add(t, L.cyl(r, r, w, 18), L.mat("", Color(.03, .03, .032), .9, 0, 1), p, Vector3(0, 0, 90))
	L.add(t, L.cyl(r * .55, r * .55, w * 1.06, 14), L.mat("metal", Color(.3, .32, .28), .6, .5, 2), p, Vector3(0, 0, 90))

func _truck(p: Vector3, ry: float) -> void:
	var t := _target("truck", "Грузовик", p, ry, Vector3(2.4, 2.4, 6.6), Vector3(0, 1.5, 0), 5200)
	t.dp_kill = 85
	t.armor = 2
	var g := L.mat("metal", Color(.27, .31, .2), .65, .25, .9)
	var gl := L.mat("", Color(.03, .045, .05), .06, .5, 1)
	var cv := L.mat("dirt", Color(.55, .62, .42), .95, 0, .5)
	L.add(t, L.bevel(1.0, .3, 6.5, .04), L.mat("", Color(.05, .05, .05), .8, .3, 1), Vector3(0, .8, 0))
	L.add(t, L.bevel(2.2, 1.0, 1.9, .12), g, Vector3(0, 1.4, -2.3))
	L.add(t, L.bevel(2.05, .85, 1.35, .14), g, Vector3(0, 2.2, -2.1))
	L.add(t, L.box(1.8, .55, .06), gl, Vector3(0, 2.22, -2.76))
	for x: float in [-1, 1]:
		L.add(t, L.box(.05, .5, .8), gl, Vector3(x * 1.02, 2.22, -2.15))
		L.add(t, L.cyl(.13, .13, .08, 14), L.mat("", Color(.9, .9, .8), .1, .2, 1), Vector3(x * .8, 1.4, -3.27), Vector3(90, 0, 0))
		L.add(t, L.bevel(.5, .12, 1.2, .04), g, Vector3(x * .98, 1.12, -2.1))
		for z: float in [-2.1, 1.1, 2.3]: _wheel(t, Vector3(x * .98, .52, z), .52, .34)
	L.add(t, L.box(1.5, .5, .05), L.mat("", Color(.05, .05, .05), .6, .3, 1), Vector3(0, 1.4, -3.27))
	L.add(t, L.bevel(2.3, .3, .2, .05), g, Vector3(0, .85, -3.3))
	L.add(t, L.bevel(2.35, .7, 4.2, .05), g, Vector3(0, 1.4, 1.0))
	var ring := []
	for q in 2:
		var r := PackedVector3Array()
		for i in 13:
			var a := PI * i / 12
			r.append(Vector3(cos(a) * 1.15, 1.7 + pow(sin(a), .6) * 1.2, -1.05 + q * 4.1))
		ring.append(r)
	L.add(t, L.loft(ring), cv)

func _tank(p: Vector3, ry: float) -> void:
	var t := _target("tank", "Танк-мишень", p, ry, Vector3(3.3, 1.5, 6.6), Vector3(0, .85, 0), 38000)
	t.dp_kill = 900
	t.armor = 90
	var g := L.mat("metal", Color(.3, .32, .22), .75, .3, .55)
	var g2 := L.mat("metal", Color(.24, .26, .18), .75, .3, .8)
	var hull := []
	for q in [[-3.3, .75, .95], [-2.2, .4, 1.4], [2.9, .4, 1.4], [3.2, .65, 1.3]]:
		hull.append(PackedVector3Array([Vector3(1.05, q[1], q[0]), Vector3(1.05, q[1] + .3, q[0]), Vector3(1.6, 1.0, q[0]), Vector3(1.5, q[2], q[0]), Vector3(-1.5, q[2], q[0]), Vector3(-1.6, 1.0, q[0]), Vector3(-1.05, q[1] + .3, q[0]), Vector3(-1.05, q[1], q[0])]))
	L.add(t, L.loft(hull, false), g)
	for x: float in [-1, 1]:
		for i in 6: _wheel(t, Vector3(x * 1.35, .42, -2.1 + i * .84), .4, .42)
		for z: float in [-2.95, 2.9]: _wheel(t, Vector3(x * 1.35, .68, z), .3, .42)
		var tr := L.mat("", Color(.06, .055, .05), .85, .4, 1)
		for i in 26:
			L.add(t, L.box(.5, .07, .2), tr, Vector3(x * 1.36, .035, -2.4 + i * .19))
			if i < 24: L.add(t, L.box(.5, .06, .2), tr, Vector3(x * 1.36, 1.0, -2.75 + i * .24))
		L.add(t, L.bevel(.08, .5, 5.6, .02), g2, Vector3(x * 1.63, 1.0, 0))
	var tu := Node3D.new()
	t.add_child(tu)
	tu.position = Vector3(0, 1.4, -.3)
	tu.rotation_degrees.y = randf_range(-35, 35)
	var pts := []
	for q in [[0.0, 1.35], [.2, 1.38], [.5, 1.05], [.68, .6]]:
		var r := PackedVector3Array()
		for i in 14:
			var a := -TAU * i / 14
			r.append(Vector3(cos(a) * q[1] * .95, q[0], sin(a) * q[1] * 1.12))
		pts.append(r)
	L.add(tu, L.loft(pts, false), g)
	L.add(tu, L.cyl(.09, .1, 4.4, 16), g2, Vector3(0, .32, -3.2), Vector3(90, 0, 0))
	L.add(tu, L.cyl(.15, .15, .6, 16), g2, Vector3(0, .32, -3.4), Vector3(90, 0, 0))
	L.add(tu, L.bevel(.8, .45, .5, .1), g2, Vector3(0, .32, -1.2))
	L.add(tu, L.cyl(.3, .33, .22, 16), g2, Vector3(.45, .72, .2))
	L.add(tu, L.bevel(1.6, .4, .5, .08), g2, Vector3(0, .3, 1.5))
	t.turret = tu
	t.burn_at = Vector3(0, 1.4, 0)

func _container(p: Vector3, ry: float, col: Color) -> void:
	var t := _target("container", "Контейнер", p, ry, Vector3(2.44, 2.59, 6.06), Vector3(0, 1.3, 0), 2300)
	t.dp_kill = 70
	t.armor = 3
	var m := L.mat("metal", col, .6, .3, .5)
	L.add(t, L.box(2.3, 2.45, 5.95), m, Vector3(0, 1.3, 0))
	for x: float in [-1, 1]:
		var rb := MultiMesh.new()
		rb.transform_format = MultiMesh.TRANSFORM_3D
		rb.mesh = L.bevel(.09, 2.3, .16, .04)
		rb.instance_count = 20
		for i in 20: rb.set_instance_transform(i, Transform3D(Basis(), Vector3(x * 1.16, 1.3, -2.8 + i * .295)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = rb
		mi.material_override = m
		t.add_child(mi)
		for y: float in [.08, 2.51]:
			L.add(t, L.bevel(.14, .16, 6.06, .02), m, Vector3(x * 1.15, y, 0))
		for z: float in [-1, 1]: L.add(t, L.bevel(.16, 2.59, .16, .02), m, Vector3(x * 1.14, 1.3, z * 2.95))
		L.add(t, L.cyl(.025, .025, 2.3, 8), L.mat("", Color(.5, .5, .5), .4, .8, 1), Vector3(x * .4, 1.3, 3.03))

func _barrel(p: Vector3, i: int) -> void:
	var t := _target("barrel", "", p, 0, Vector3(.58, .88, .58), Vector3(0, .44, 0), 170)
	t.title = "Бочка с топливом"
	t.dp_kill = 38
	t.armor = 1
	t.chain = 4.0
	var m := L.mat("metal", [Color(.65, .12, .06), Color(.1, .25, .45), Color(.6, .5, .1)][i % 3], .45, .5, 1.5)
	L.add(t, L.cyl(.285, .285, .88, 24), m, Vector3(0, .44, 0))
	for y: float in [.02, .3, .58, .87]: L.add(t, L.tor(.275, .3), m, Vector3(0, y, 0))

func _radar(p: Vector3) -> void:
	var t := _target("radar", "Радар", p, 20, Vector3(2.2, 2.0, 4.5), Vector3(0, 1.2, 0), 3500)
	t.dp_kill = 45
	t.armor = 1
	var g := L.mat("metal", Color(.33, .36, .27), .65, .25, .9)
	L.add(t, L.bevel(2.1, 1.3, 4.2, .08), g, Vector3(0, 1.4, 0))
	for x: float in [-1, 1]:
		for z: float in [-1.3, 1.3]: _wheel(t, Vector3(x * .95, .48, z), .48, .3)
	var tu := Node3D.new()
	t.add_child(tu)
	tu.position = Vector3(0, 2.1, 0)
	L.add(tu, L.cyl(.12, .2, 1.6, 12), g, Vector3(0, .8, 0))
	L.add(tu, L.bevel(3.4, 1.9, .18, .05), g, Vector3(0, 2.2, 0), Vector3(-12, 0, 0))
	for i in 8: L.add(tu, L.box(3.3, .04, .05), L.mat("", Color(.6, .6, .6), .4, .7, 1), Vector3(0, 1.45 + i * .21, -.15 + i * .045))
	t.turret = tu

func _block(gid: int, p: Vector3, ry: float, sz: Vector3, m: Material, mesh: Mesh) -> void:
	var t := Target.new()
	t.kind = "block"
	t.world = self
	t.mass = sz.x * sz.y * sz.z * 1500
	t.freeze = true
	t.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	t.area = sz.x * sz.y
	t.group_id = gid
	add_child(t)
	t.position = p
	t.rotation_degrees.y = ry
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = sz * .995
	c.shape = s
	t.add_child(c)
	var mi := L.add(t, mesh, m)
	if gfx < 2: mi.visibility_range_end = 420
	targets.append(t)
	if not blocks.has(gid): blocks[gid] = []
	blocks[gid].append(t)

func _wall_line(gid: int, base: Vector3, ry: float, a: Vector3, len: int, rows: int, m: Material, mesh: Mesh, half: Mesh, hole: Callable, along_z: bool) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(ry))
	for r in rows:
		var odd := r % 2 == 1
		var x := 0.0
		while x < len - .01:
			var w := 1.0
			if odd and (x == 0.0 or x > len - .6): w = .5
			var o := a + (Vector3(0, 0, x + w * .5) if along_z else Vector3(x + w * .5, 0, 0)) + Vector3(0, r * .5 + .25, 0)
			if not hole.call(x + w * .5, r):
				_block(gid, base + b * o, ry + (90 if along_z else 0), Vector3(w, .5, .3), m, mesh if w > .6 else half)
			x += w

func _house(p: Vector3, ry: float, gid: int) -> void:
	p.y = height(p.x, p.z) - .05
	var m := L.mat("brick", Color(1, 1, 1), .95, 0, .5)
	var me := L.box(1, .5, .3)
	var hf := L.box(.5, .5, .3)
	var win := func(x: float, r: int) -> bool: return (r in [2, 3]) and ((x > 1 and x < 2.4) or (x > 4 and x < 5.4))
	var door := func(x: float, r: int) -> bool: return r < 4 and x > 2.4 and x < 3.6
	var none := func(_x: float, r: int) -> bool: return r in [2, 3] and _x > 1.4 and _x < 2.6
	_wall_line(gid, p, ry, Vector3(-3, 0, -2.35), 6, 6, m, me, hf, win, false)
	_wall_line(gid, p, ry, Vector3(-3, 0, 2.35), 6, 6, m, me, hf, door, false)
	_wall_line(gid, p, ry, Vector3(-2.85, 0, -2.2), 4, 6, m, me, hf, none, true)
	_wall_line(gid, p, ry, Vector3(2.85, 0, -2.2), 4, 6, m, me, hf, none, true)
	var b := Basis(Vector3.UP, deg_to_rad(ry))
	var slab := L.bevel(1.04, .18, 5.6, .02)
	for i in 6:
		_block(gid, p + b * Vector3(-2.6 + i * 1.04, 3.09, 0), ry, Vector3(1.04, .18, 5.6), L.mat("concrete", Color(.8, .8, .78), .9, 0, .4), slab)

func _wall(p: Vector3, ry: float, gid: int) -> void:
	p.y = height(p.x, p.z) - .05
	_wall_line(gid, p, ry, Vector3(-4, 0, 0), 8, 5, L.mat("concrete", Color(.85, .85, .83), .9, 0, .5), L.box(1, .5, .3), L.box(.5, .5, .3), func(_x: float, _r: int) -> bool: return false, false)

func release(t: RigidBody3D, r: float) -> void:
	if not t.freeze: return
	t.freeze = false
	for o: RigidBody3D in blocks[t.group_id]:
		if o.freeze:
			var q := o.global_position - t.global_position
			var above := q.y > .2 and Vector2(q.x, q.z).length() < .8 + q.y * .25
			if above or (q.y > 2.0 and q.length() < 3.6): o.freeze = false
			elif q.length() < r * .5: o.freeze = false

func log_hit(s: String) -> void: report.emit(s)

func target_down(t: RigidBody3D) -> void:
	if t.title != "" and t.kind != "barrel":
		killed += 1
		report.emit("%s уничтожен" % t.title)
	if t.chain > 0.0:
		report.emit("Детонация бочки")
		_after(randf_range(.05, .35), func():
			if is_instance_valid(t):
				t.apply_impulse(Vector3(randf_range(-1, 1), 5, randf_range(-1, 1)) * t.mass * 2.2)
				explode(t.global_position + Vector3(0, .5, 0), 5, .5, Vector3.DOWN, 12)
				fx.burn(t, Vector3(0, .5, 0), .6, 25)
				_char(t))
		return
	_char(t)
	if t.kind in ["truck", "tank", "radar"]:
		fx.burn(t, t.burn_at if t.burn_at != Vector3.ZERO else Vector3(0, 1.6, 0), 1.5, 90)
		_after(randf_range(.4, 1.6), func():
			if not is_instance_valid(t): return
			var pop: Node3D = t.turret
			if pop:
				var r := RigidBody3D.new()
				r.mass = 7000 if t.kind == "tank" else 300
				add_child(r)
				r.global_transform = pop.global_transform
				var c := CollisionShape3D.new()
				var s := BoxShape3D.new()
				s.size = Vector3(2.4, .7, 2.8) if t.kind == "tank" else Vector3(3.3, 1.8, .4)
				c.shape = s
				c.position = Vector3(0, .35 if t.kind == "tank" else 2.2, 0)
				r.add_child(c)
				pop.reparent(r)
				t.turret = null
				r.linear_velocity = Vector3(randf_range(-2, 2), 9 if t.kind == "tank" else 5, randf_range(-2, 2))
				r.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3))
			explode(t.global_position + Vector3(0, 1.8, 0), 5, 1.2, Vector3.UP, 0))

func _char(t: Node) -> void:
	var m := L.mat("metal", Color(.075, .065, .06), .95, .2, .9)
	for c in t.find_children("*", "MeshInstance3D", true, false): c.material_override = m
	for c in t.find_children("*", "MultiMeshInstance3D", true, false): c.material_override = m

var _later: Array = []
func _after(s: float, f: Callable) -> void: _later.append([time + s, f])

# ------------------------------------------------------------------ расчёт взрыва
## Избыточное давление на фронте волны, кПа (учебная формула подобия: r / куб.корень(m))
static func pressure(m: float, r: float) -> float:
	var c := pow(m, 1.0 / 3.0)
	var z := maxf(r / c, .35)
	return 84.0 / z + 270.0 / (z * z) + 700.0 / (z * z * z)

const FACT := [0.0, .004, 1.0, .7, .75, 2.2, .35, .05]
const BALL := [0.0, .8, 1.5, 1.2, 1.15, 2.3, 1.9, 1.2]

func explode(pos: Vector3, type: int, kg: float, dir: Vector3, frags: int, silent := false) -> Dictionary:
	var m: float = maxf(kg * FACT[type], .0008)
	var c := pow(m, 1.0 / 3.0)
	var h := pos.y - height(pos.x, pos.z)
	var R: float = pow(kg, 1.0 / 3.0) * BALL[type]
	fx.explosion(pos, R, h, type, dir)
	if silent: return {}
	if h < 1.2 * c + .6 and type != 1: _scorch(pos, clampf(c * 2.4, .6, 9))
	var cam := get_viewport().get_camera_3d()
	if cam:
		var dist := cam.global_position.distance_to(pos)
		_sounds.append([time + dist / 340.0, pos, m, dist])
	var space := get_world_3d().direct_space_state
	var reach := 24.0 * c + 2.0
	var res := {"kg": m, "R": R, "reach": reach, "pos": pos}
	for t in targets:
		if not is_instance_valid(t): continue
		var ctr: Vector3 = t.global_position + (Vector3(0, .9, 0) if t.kind != "block" else Vector3.ZERO)
		var dv := ctr - pos
		var r := dv.length()
		if r > reach: continue
		r = maxf(r - (1.0 if t.kind in ["truck", "tank", "container"] else .1), .25)
		var dp := pressure(m, r)
		if t.kind != "block" and r > 1.5:
			var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, .15, 0), ctr)
			q.exclude = [t.get_rid()]
			if not space.intersect_ray(q).is_empty(): dp *= .4 # укрытие ослабляет волну
		var imp: float = minf(210.0 * c * c / r, 4000.0 * c) * t.area     # Па·с * м²
		imp = minf(imp, t.mass * 28.0)
		_arrive.append([time + r / (345.0 + 900.0 * exp(-r / (3.0 * c))), t, dp, dv.normalized() * imp + Vector3(0, imp * .12, 0), -dv.normalized() * .5])
	# осколки
	if frags > 0 and type in [2, 3, 4, 5]:
		for i in frags:
			var a := Vector3(randfn(0, 1), randfn(0, .8), randfn(0, 1)).normalized()
			var q := PhysicsRayQueryParameters3D.create(pos, pos + a * (18.0 + 30.0 * c))
			var hit := space.intersect_ray(q)
			if hit.is_empty(): continue
			if i % 5 == 0: _spit(hit.position, hit.normal)
			if hit.collider is Target:
				var e := (30.0 if type == 3 else 14.0) * exp(-(hit.position as Vector3).distance_to(pos) / (25.0 * c + 8.0))
				hit.collider.hit(0.0, a * e * 2.0, e, 0.0, hit.position - hit.collider.global_position)
	if type == 4:
		var q := PhysicsRayQueryParameters3D.create(pos - dir * .3, pos + dir * 9.0)
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.collider is Target:
			hit.collider.hit(0.0, dir * 900.0 * c, 0.0, 320.0 * c * 1.3, hit.position - hit.collider.global_position)
	if type == 6:
		for i in 7:
			var o := Vector3(randfn(0, 1), 0, randfn(0, 1)) * R * 1.3
			var n := Node3D.new()
			add_child(n)
			n.position = Vector3(pos.x + o.x, height(pos.x + o.x, pos.z + o.z) + .1, pos.z + o.z)
			fx.burn(n, Vector3.ZERO, clampf(R * .3, .3, 1.6), 22 + randf() * 10)
		for t in targets:
			if t.kind != "block" and t.global_position.distance_to(pos) < R * 2.2: t.hit(60, Vector3.ZERO, 5, 0, Vector3.ZERO)
	return res

func _spit(p: Vector3, n: Vector3) -> void:
	var pm: ParticleProcessMaterial = fx._pm(.05, 1, 5, 6, Vector3(0, -1.5, 0), .08, .22, fx.curve([Vector2(0, .5), Vector2(1, 3)]))
	pm.direction = n
	pm.spread = 30
	fx._emit(6, 1.1, pm, fx._quad(fx._puffmat(Color(.34, .28, .2), 0, 1, .7, 1)), p, 5)

func _scorch(p: Vector3, r: float) -> void:
	var dc := Decal.new()
	dc.texture_albedo = L.tex("scorch")
	dc.size = Vector3(r * 2, 2.5, r * 2)
	dc.position = Vector3(p.x, height(p.x, p.z), p.z)
	dc.rotation.y = randf() * TAU
	dc.distance_fade_enabled = true
	dc.distance_fade_begin = 250
	add_child(dc)

func play(n: String, p: Vector3, vol: float, pitch: float, unit := 30.0) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = L.snd(n)
	a.unit_size = unit
	a.volume_db = vol
	a.max_db = 6
	a.pitch_scale = pitch
	a.attenuation_filter_cutoff_hz = 20500
	add_child(a)
	a.global_position = p
	a.play()
	a.finished.connect(a.queue_free)

func _physics_process(dt: float) -> void:
	time += dt
	_harden(focus)
	var i := 0
	while i < _arrive.size():
		if _arrive[i][0] <= time:
			var a: Array = _arrive[i]
			_arrive.remove_at(i)
			if is_instance_valid(a[1]): a[1].hit(a[2], a[3], 0.0, 0.0, a[4])
		else: i += 1
	i = 0
	while i < _later.size():
		if _later[i][0] <= time:
			var f: Callable = _later[i][1]
			_later.remove_at(i)
			f.call()
		else: i += 1
	i = 0
	while i < _sounds.size(): # звук и толчок приходят с задержкой: скорость звука
		if _sounds[i][0] <= time:
			var s: Array = _sounds[i]
			_sounds.remove_at(i)
			var c := pow(s[2], 1.0 / 3.0)
			var near := 1.0 - smoothstep(40.0, 260.0, s[3])
			var pt := clampf(1.15 - .13 * log(maxf(s[2], .02)), .6, 1.7)
			if near > .02: play("boom_near", s[1], linear_to_db(near * clampf(.5 + c * .6, .3, 1.8)), pt, 60 * maxf(c, .5))
			play("boom_far", s[1], linear_to_db(clampf(.35 + c * .5, .2, 1.6)), pt, 130 * maxf(c, .5))
			shock_at_camera.emit(pressure(s[2], maxf(s[3], 1.0)))
		else: i += 1

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam: _stream(cam.global_position, 200 if _near.is_empty() else 2)
	for q in _rotors: q[0].rotate_object_local(Vector3.BACK, q[1] * _dt)
	if cam and grass_mat: grass_mat.set_shader_parameter("center", cam.global_position)
	if sock:
		var w := wind_at(sock.position, time)
		var sp := w.length()
		if sp > .05: sock.rotation = Vector3(-lerpf(1.35, .05, clampf(sp / 9.0, 0, 1)), atan2(-w.x, -w.z), 0)
