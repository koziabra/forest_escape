extends Node3D
## Полигон: рельеф, лес, небо, цели и расчёт взрыва

const L := preload("res://scripts/lib.gd")
const Target := preload("res://scripts/target.gd")
const Fx := preload("res://scripts/fx.gd")

signal shock_at_camera(kpa: float)
signal report(text: String)

const N := 257
const CELL := 8.0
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
	env.fog_density = .00016 + pow(d.fog / 100.0, 2.0) * .016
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
	return lerpf(lerpf(hm[k * N + i], hm[k * N + i + 1], u), lerpf(hm[(k + 1) * N + i], hm[(k + 1) * N + i + 1], u), v)

func wind_at(p: Vector3, t: float) -> Vector3:
	# у земли ветер слабее, порывы — бегущий шум
	var h := maxf(p.y - height(p.x, p.z), .1)
	var k := clampf(pow(h / 10.0, .16), .35, 1.5)
	var sp := wind0.length()
	var q := gust * (sp * .55 + .4)
	return wind0 * k + Vector3(nz.get_noise_3d(p.x + t * 24, p.y, p.z), nz.get_noise_3d(p.y, p.z + t * 28, p.x) * .5, nz.get_noise_3d(p.z, p.x + t * 24, p.y + 99)) * q * 2.4 * clampf(h * .4, .1, 1)

func _terrain() -> void:
	var n1 := FastNoiseLite.new()
	n1.frequency = .0016
	n1.fractal_octaves = 5
	n1.seed = 11
	hm.resize(N * N)
	var img := Image.create(N, N, false, Image.FORMAT_RF)
	for k in N:
		for i in N:
			var x := (i - (N - 1) * .5) * CELL
			var z := (k - (N - 1) * .5) * CELL
			var r := Vector2(x, z + 130).length()
			var f := smoothstep(230.0, 620.0, r)
			var m := smoothstep(600.0, 1100.0, r)
			var n := n1.get_noise_2d(x, z)
			var h := f * (n * 34.0 + 8.0) + m * (absf(n1.get_noise_2d(x + 5000, z)) * 190.0 + 25.0)
			h += n1.get_noise_2d(x * 9, z * 9) * 1.3 * smoothstep(28.0, 90.0, Vector2(x, z).length())
			hm[k * N + i] = h
			img.set_pixel(i, k, Color(h, 0, 0))
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var ix := PackedInt32Array()
	vs.resize(N * N)
	ns.resize(N * N)
	for k in N:
		for i in N:
			var q := k * N + i
			vs[q] = Vector3((i - (N - 1) * .5) * CELL, hm[q], (k - (N - 1) * .5) * CELL)
			var l := hm[k * N + maxi(i - 1, 0)]
			var r := hm[k * N + mini(i + 1, N - 1)]
			var u := hm[maxi(k - 1, 0) * N + i]
			var b := hm[mini(k + 1, N - 1) * N + i]
			ns[q] = Vector3(l - r, 2.0 * CELL, u - b).normalized()
			if i < N - 1 and k < N - 1:
				ix.append_array(PackedInt32Array([q, q + 1, q + N, q + 1, q + N + 1, q + N]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://shaders/ground.gdshader")
	for t in ["grass", "dirt", "grass_n", "dirt_n"]: gm.set_shader_parameter(t, L.tex(t))
	gm.set_shader_parameter("conc", L.tex("concrete"))
	var mi := L.add(self, am, gm)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hs := HeightMapShape3D.new()
	hs.map_width = N
	hs.map_depth = N
	var sc := PackedFloat32Array()
	sc.resize(N * N)
	for q in N * N: sc[q] = hm[q] / CELL
	hs.map_data = sc
	cs.shape = hs
	cs.scale = Vector3.ONE * CELL
	body.add_child(cs)
	add_child(body)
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
	grass_mat.set_shader_parameter("hmap", ImageTexture.create_from_image(img))
	grass_mat.set_shader_parameter("area", ar)
	var g := MultiMeshInstance3D.new()
	g.multimesh = mm
	g.material_override = grass_mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.custom_aabb = AABB(Vector3(-1100, -100, -1100), Vector3(2200, 500, 2200))
	add_child(g)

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
	var fn := FastNoiseLite.new()
	fn.frequency = .006
	var chunks := {}
	var body := StaticBody3D.new()
	add_child(body)
	var rid := body.get_rid()
	var shape := CylinderShape3D.new()
	shape.radius = .25
	shape.height = 9
	set_meta("s", shape)
	var want: int = [1600, 4200, 7000][gfx]
	var tries := 0
	var n := 0
	while n < want and tries < want * 8:
		tries += 1
		var x := randf_range(-900, 900)
		var z := randf_range(-900, 900)
		if absf(x) < 95.0 + 25.0 * fn.get_noise_1d(z * 4) and z > -430 and z < 90: continue
		if fn.get_noise_2d(x, z) < -.12 + smoothstep(300.0, 900.0, Vector2(x, z).length()) * .1: continue
		n += 1
		var h := height(x, z)
		var pine := fn.get_noise_2d(x * .7 + 300, z * .7) + randf_range(-.15, .15) > -.05
		var s := randf_range(.75, 1.45)
		var t := Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(s, s * randf_range(.9, 1.15), s)), Vector3(x, h - .15, z))
		var key := [floori(x / 150), floori(z / 150), pine]
		if not chunks.has(key): chunks[key] = []
		chunks[key].append(t)
		if absf(x) < 420 and absf(z + 130) < 480:
			PhysicsServer3D.body_add_shape(rid, shape.get_rid(), Transform3D(Basis(), Vector3(x, h + 4.0, z)))
	var ms := [_tree_mesh(true, false), _tree_mesh(true, true), _tree_mesh(false, false), _tree_mesh(false, true)]
	var lod_d: float = [70.0, 170.0, 300.0][gfx]
	for key in chunks:
		var c := Vector3((key[0] + .5) * 150, 0, (key[1] + .5) * 150)
		c.y = height(c.x, c.z)
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = ms[(0 if key[2] else 2) + lod]
			mm.instance_count = chunks[key].size()
			for i in mm.instance_count:
				var t: Transform3D = chunks[key][i]
				t.origin -= c
				mm.set_instance_transform(i, t)
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.position = c
			if lod == 0:
				mi.visibility_range_end = lod_d
			else:
				mi.visibility_range_begin = lod_d
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)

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
	if cam and grass_mat: grass_mat.set_shader_parameter("center", cam.global_position)
	if sock:
		var w := wind_at(sock.position, time)
		var sp := w.length()
		if sp > .05: sock.rotation = Vector3(-lerpf(1.35, .05, clampf(sp / 9.0, 0, 1)), atan2(-w.x, -w.z), 0)
