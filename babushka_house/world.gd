class_name World
extends Node3D
# Строит участок: бабушкин дом, баня, двор, лес. Единица = 1 метр, юг (калитка) = +Z.

const F0 := 0.55            # высота пола в доме
const CEIL := 2.45          # высота потолка
const BF := 0.30            # пол в бане
const HOUSE := Rect2(-5, -4, 10, 8)
const BANYA := Rect2(10, -5, 5, 3.6)
const YARD := Rect2(-14, -14, 34, 31)
const NURA := Rect2(0, 29, 7, 6)      # дом соседки через дорогу
const NF := 0.45                      # пол у соседки
const WOODC := Color(1.25, 1.15, 1.0)
const GREY := Color(1.15, 1.12, 1.08)
const BLUEP := Color(0.42, 0.62, 0.70)
const IRON := Color(0.35, 0.34, 0.33)

var rng := RandomNumberGenerator.new()
var body: StaticBody3D
var zones := {}             # имя -> [MeshBuilder, объём]
var mats := {}
var tex_cache := {}
var vol := {}
var gao: ImageTexture        # тени на земле
var gao_img: Image
var ground_mat: ShaderMaterial
var gh := PackedFloat32Array()      # высота и «протоптанность» земли в узлах сетки
var gk := PackedFloat32Array()
var gao_r := Vector4(0, 0, 1, 1)
var shafts: Array = []       # лучи из окон: [узел, сторона света]
var shaft_mat: ShaderMaterial
var lamp: OmniLight3D
var porch: OmniLight3D
var ember: OmniLight3D
var icon_l: OmniLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var door: Node3D
var door_col: CollisionShape3D
var bolt: MeshInstance3D
var barrier: CollisionShape3D
var torch_prop: MeshInstance3D
var pan: MeshInstance3D
var cover: MeshInstance3D   # одеяло, которым герой накрывается
var pendulum: MeshInstance3D
var village: Village
var trim := BLUEP                # краска наличников
var log_c := Color.WHITE         # оттенок брёвен
var xf := Transform3D()          # куда ставится то, что сейчас строим (соседские дома слегка повёрнуты)
var paths: Array = [[Vector2(-1, 16.5), Vector2(-1.6, 12)], [Vector2(-1.6, 12), Vector2(-3.4, 7)], [Vector2(-2.6, 9), Vector2(7, 3.5)], [Vector2(7, 3.5), Vector2(11, -0.8)],
	[Vector2(0.5, 9.0), Vector2(4.3, 9.6)], [Vector2(-3.6, 7), Vector2(-7.5, 5)], [Vector2(-7.5, 5), Vector2(-9.6, -7.6)], [Vector2(-50, 20.5), Vector2(60, 21.5)], [Vector2(-1, 16.5), Vector2(-1, 21)],
	[Vector2(-1, 21), Vector2(1.5, 25)], [Vector2(1.5, 25), Vector2(1.5, 28.6)]]
	# тропинки к соседям: [от дороги, до крыльца] — добавляются в build()
const MOON := Vector3(0.42, 0.56, -1.0)
const SUN := Vector3(0.62, 0.42, 1.0)


func tex(n: String) -> Texture2D:
	if not tex_cache.has(n):
		tex_cache[n] = load("res://textures/%s.png" % n)
	return tex_cache[n]

# ---------------- материалы ----------------
# имя: [цвет, нормаль, оттенок, рельеф, шероховатость, грязь, металл, двусторонний]
const DEFS := {
	"log": ["log", "log_n", Color(0.86, 0.84, 0.82), 1.4, 1.0, 0.6, 0.0, false],
	"logwarm": ["log", "log_n", Color(1.0, 0.80, 0.60), 1.2, 0.9, 0.7, 0.0, false],
	"wood": ["log", "log_n", Color(0.95, 0.86, 0.74), 1.0, 0.95, 0.5, 0.0, false],
	"plank": ["plank", "plank_n", Color(0.95, 0.92, 0.88), 1.2, 1.0, 0.6, 0.0, false],
	"ceil": ["plank", "plank_n", Color(1.0, 0.92, 0.80), 1.0, 1.0, 0.8, 0.0, false],
	"floor": ["floor", "floor_n", Color(0.92, 0.95, 0.95), 1.0, 1.0, 0.6, 0.0, false],
	"furn": ["furn", "furn_n", Color(0.80, 0.95, 1.0), 0.8, 0.9, 0.35, 0.0, false],
	"paint": ["furn", "furn_n", Color(1.0, 1.0, 1.0), 0.8, 1.0, 0.5, 0.0, false],
	"plaster": ["plaster", "plaster_n", Color(0.92, 0.90, 0.86), 1.1, 1.0, 0.7, 0.0, false],
	"wallpaper": ["wallpaper", "wallpaper_n", Color(0.88, 0.84, 0.78), 1.0, 1.0, 0.9, 0.0, false],
	"wallpaper2": ["wallpaper", "wallpaper_n", Color(0.62, 0.74, 0.70), 1.0, 1.0, 1.0, 0.0, false],
	"slate": ["slate", "slate_n", Color(0.85, 0.85, 0.85), 1.0, 1.0, 0.7, 0.0, true],
	"brick": ["brick", "brick_n", Color.WHITE, 1.4, 1.0, 0.8, 0.0, false],
	"cloth": ["cloth", "cloth_n", Color.WHITE, 0.7, 1.0, 0.4, 0.0, true],
	"oilcloth": ["oilcloth", "oilcloth_n", Color(0.85, 0.82, 0.78), 0.8, 1.0, 0.5, 0.0, true],
	"carpet": ["carpet", "carpet_n", Color(0.95, 0.9, 0.85), 1.0, 1.0, 0.6, 0.0, true],
	"metal": ["metal", "metal_n", Color.WHITE, 1.0, 1.0, 0.4, 0.55, true],
	"enamel": ["enamel", "enamel_n", Color(0.74, 0.73, 0.70), 1.0, 1.0, 0.3, 0.0, true],
	"soot": ["plaster", "plaster_n", Color(0.05, 0.045, 0.04), 1.2, 1.0, 0.5, 0.0, true],
	"bark": ["bark", "bark_n", Color(1.1, 1.05, 1.0), 1.4, 1.0, 0.3, 0.0, false],
	"birch": ["birch", "birch_n", Color(0.85, 0.85, 0.85), 1.0, 1.0, 0.3, 0.0, false],
	"endgrain": ["endgrain", "endgrain_n", Color(0.75, 0.70, 0.64), 1.0, 1.0, 0.5, 0.0, false],
	"dirt": ["dirt", "dirt_n", Color(0.8, 0.78, 0.75), 1.4, 1.0, 0.4, 0.0, true],
	"photos": ["photos", "", Color(0.9, 0.9, 0.9), 0.0, 1.0, 0.3, 0.0, false],
	"icon": ["icon_holy", "icon_holy_n", Color(0.8, 0.75, 0.7), 1.0, 1.0, 0.4, 0.2, false],
}

# насколько поверхность отражает комнату
const GLOSS := {"floor": 0.9, "furn": 0.55, "enamel": 1.0, "metal": 1.2, "oilcloth": 1.0, "photos": 0.5, "icon": 0.8, "paint": 0.7}

func mat(n: String, v: String) -> Material:
	var key := n + "|" + v
	if mats.has(key):
		return mats[key]
	var m := ShaderMaterial.new()
	if n == "glass" or n == "lace":
		m.shader = load("res://shaders/clear.gdshader")
		m.set_shader_parameter("alb", tex(n))
		m.set_shader_parameter("mul", 1.0 if n == "glass" else 0.45)
		m.set_shader_parameter("rough", 0.12 if n == "glass" else 0.95)
		m.set_shader_parameter("sway", 0.0 if n == "glass" else 0.012)
	elif n.begins_with("glow"):
		m.shader = load("res://shaders/surf.gdshader")
		m.set_shader_parameter("tint", Color(0.1, 0.08, 0.06))
		m.set_shader_parameter("nrm", tex("plaster_n"))
	elif n == "leaf":
		m.shader = load("res://shaders/foliage.gdshader")
		m.set_shader_parameter("alb", tex("spruce"))
	else:
		var d: Array = DEFS[n]
		m.shader = load("res://shaders/surf2.gdshader" if d[7] else "res://shaders/surf.gdshader")
		m.set_shader_parameter("alb", tex(d[0]))
		m.set_shader_parameter("nrm", tex(d[1]) if d[1] != "" else tex("cloth_n"))
		m.set_shader_parameter("tint", d[2])
		m.set_shader_parameter("nstr", d[3])
		m.set_shader_parameter("rough_mul", d[4])
		m.set_shader_parameter("grime", d[5])
		m.set_shader_parameter("metal", d[6])
		m.set_shader_parameter("cg", 1.8 if n == "cloth" else 1.0)
		m.set_shader_parameter("spec", 0.08 if n in ["bark", "birch"] else (0.25 if n in ["log", "cloth", "slate"] else 0.45))
		m.set_shader_parameter("grime_tex", tex("grime"))
	if n in GLOSS:
		m.set_shader_parameter("gloss", GLOSS[n])
	_apply_vol(m, v)
	mats[key] = m
	return m

func _apply_vol(m: ShaderMaterial, v: String) -> void:
	m.set_shader_parameter("vol_d", 1.0 if v == "nura" else (2.0 if v.begins_with("hut") else 0.0))
	if vol.has(v):
		m.set_shader_parameter("vol_on", 1.0)
		m.set_shader_parameter("vol_tex", vol[v][0])
		m.set_shader_parameter("vol_min", vol[v][1])
		m.set_shader_parameter("vol_size", vol[v][2])
	if vol.has(v + "_ao"):
		m.set_shader_parameter("ao_on", 1.0)
		m.set_shader_parameter("ao_tex", vol[v + "_ao"][0])
		m.set_shader_parameter("ao_min", vol[v + "_ao"][1])
		m.set_shader_parameter("ao_size", vol[v + "_ao"][2])

func _load_vol(v: String) -> void:
	var p := "res://baked/%s.bin" % v
	if not FileAccess.file_exists(p):
		return
	var f := FileAccess.open(p, FileAccess.READ)
	var d := Vector3i(f.get_32(), f.get_32(), f.get_32())
	var mn := Vector3(f.get_float(), f.get_float(), f.get_float())
	var vx := f.get_float()
	var one := v.ends_with("_ao")      # тени — один канал, свет — четыре
	var fmt := Image.FORMAT_R8 if one else Image.FORMAT_RGBA8
	var im: Array[Image] = []
	for z in d.z:
		im.append(Image.create_from_data(d.x, d.y, false, fmt, f.get_buffer(d.x * d.y * (1 if one else 4))))
	var t := ImageTexture3D.new()
	t.create(fmt, d.x, d.y, d.z, false, im)
	vol[v] = [t, mn, Vector3(d) * vx]

# тени на земле вокруг домов, колодца, забора
func _load_gao() -> void:
	if not FileAccess.file_exists("res://baked/ground_ao.bin"):
		return
	var f := FileAccess.open("res://baked/ground_ao.bin", FileAccess.READ)
	var w := f.get_32()
	var h := f.get_32()
	gao_r = Vector4(f.get_float(), f.get_float(), f.get_float(), f.get_float())
	gao_img = Image.create_from_data(w, h, false, Image.FORMAT_R8, f.get_buffer(w * h))
	gao = ImageTexture.create_from_image(gao_img)

func _apply_gao(m: ShaderMaterial) -> void:
	if gao:
		m.set_shader_parameter("gao", gao)
		m.set_shader_parameter("gao_r", gao_r)

func zone(n: String, v: String) -> MeshBuilder:
	if not zones.has(n):
		zones[n] = [MeshBuilder.new(hash(n)), v, xf]
	return zones[n][0]

func col(c: Vector3, s: Vector3, b := Basis.IDENTITY) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	cs.transform = xf * Transform3D(b, c)
	body.add_child(cs)

# ---------------- сборка ----------------
func build() -> void:
	rng.seed = 20
	_load_vol("house")
	_load_vol("banya")
	_load_vol("house_ao")
	_load_vol("banya_ao")
	_load_vol("nura")
	_load_vol("nura_ao")
	for i in Village.HUTS.size():
		_load_vol("hut%d" % i)
		_load_vol("hut%d_ao" % i)
		paths.append([Village.gate_at(i), Village.porch_at(i)])
	_load_gao()
	body = StaticBody3D.new()
	add_child(body)
	_environment()
	_terrain()
	_house_shell()
	_seni()
	_kitchen()
	_hall()
	_bedroom()
	_banya()
	_yard()
	_story_props()
	village = Village.new(self)
	village.build()
	for z in zones:
		var mi := MeshInstance3D.new()
		mi.name = z
		var v: String = zones[z][1]
		mi.mesh = zones[z][0].build(func(m): return mat(m, v))
		if z in ["seni", "kitchen", "hall", "bedroom", "banya_int"]:
			mi.layers = 2
			mi.visibility_range_end = 26.0
		if z == "nura_int":
			mi.layers = 2
			mi.visibility_range_end = 46.0
		if z.begins_with("hut") and z.ends_with("_int"):
			mi.layers = 2
			mi.visibility_range_end = 34.0
		mi.transform = zones[z][2]
		add_child(mi)
	_grass()
	_leaves()
	_forest()
	_mist()
	_shafts()

func _environment() -> void:
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	sm.set_shader_parameter("moon_dir", MOON)
	sm.set_shader_parameter("noise_tex", tex("grime"))
	sky.sky_material = sm
	sky_mat = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.25
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.75, 0.88)
	env.fog_light_energy = 0.021
	env.fog_density = 0.030
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.03
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.76
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.74, 0.83, 1.0)
	moon.light_energy = 1.15
	moon.light_angular_distance = 0.0
	moon.shadow_enabled = true
	moon.shadow_bias = 0.04
	moon.shadow_normal_bias = 1.2
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 26.0
	moon.shadow_caster_mask = 1      # мебель (слой 2) не участвует в лунных тенях
	moon.directional_shadow_fade_start = 0.7
	add_child(moon)
	moon.look_at_from_position(MOON * 10.0, Vector3.ZERO)

func omni(p: Vector3, c: Color, e: float, r: float, sh := true) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = xf * p
	l.light_color = c
	l.light_energy = e
	l.omni_range = r
	l.omni_attenuation = 1.3
	l.shadow_enabled = sh
	l.shadow_bias = 0.05
	l.shadow_blur = 1.6
	l.omni_shadow_mode = OmniLight3D.SHADOW_CUBE if RenderingServer.get_current_rendering_method() == "gl_compatibility" else OmniLight3D.SHADOW_DUAL_PARABOLOID
	l.distance_fade_enabled = true
	l.distance_fade_begin = 26.0
	l.distance_fade_shadow = 34.0
	add_child(l)
	return l

# номер соседского дома, внутри которого точка (или -1); с крыльцом — если porch
static func hut_in(p: Vector2, grow := 0.0, porch := false) -> int:
	for i in Village.HUTS.size():
		var h: Array = Village.HUTS[i]
		var q := (p - h[0] as Vector2).rotated(h[1])
		if absf(q.x) < h[2] - 0.12 + grow and absf(q.y) < h[3] - 0.12 + grow:
			return i
		if porch and absf(q.x + h[2] - 1.1) < 0.9 and q.y > 0.0 and q.y < h[3] + 1.5:
			return i
	return -1

# под крышей ли точка (сгоревший дом — без крыши)
static func indoor(p: Vector2) -> bool:
	if HOUSE.has_point(p) or BANYA.has_point(p) or NURA.has_point(p):
		return true
	var i := hut_in(p)
	return i >= 0 and i != 3

func _dist_rect(r: Rect2, p: Vector2) -> float:
	return Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0)).length()

func ground(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var k := smoothstep(0.8, 5.0, minf(_dist_rect(HOUSE.grow(0.5).merge(Rect2(-4.6, 4, 2.4, 3)), p), _dist_rect(BANYA.grow(0.6), p)))
	if z > 24.0 or x < -15.0 or x > 21.0:
		k = minf(k, smoothstep(0.5, 5.0, Village.lot_d(p)))
		k = minf(k, smoothstep(2.7, 7.5, Village.hut_d(p)))      # у соседских крылец ровно
	var out := smoothstep(0.0, 14.0, _dist_rect(YARD, p))
	return ((sin(x * 0.31) * cos(z * 0.27) * 0.13 + sin(x * 0.9 + z * 0.7) * 0.035) + out * (sin(x * 0.11 + 1.0) * cos(z * 0.13) * 1.1 + 0.4)) * k * (1.0 - smoothstep(16.5, 19.0, z) * (1.0 - smoothstep(24.0, 28.0, z)) * 0.9)

func path_d(p: Vector2) -> float:
	var d := 99.0
	for s in paths:
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])) - (1.4 if s[0].x < -40 else 0.0))
	return d

func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := -46.0
	var z0 := -44.0
	var stp := 0.8
	var nx := 122
	var nz := 108
	for j in nz:
		for i in nx:
			var x := x0 + i * stp
			var z := z0 + j * stp
			var pd := path_d(Vector2(x, z))
			var k := 1.0 - smoothstep(0.25, 1.1, pd)
			k = maxf(k, 1.0 - smoothstep(0.1, 0.9, minf(_dist_rect(HOUSE, Vector2(x, z)), _dist_rect(BANYA, Vector2(x, z)))))
			k = maxf(k, 1.0 - smoothstep(0.1, 0.9, Village.lot_d(Vector2(x, z))))
			if Rect2(-13, 4, 4.4, 7).has_point(Vector2(x, z)):
				k = 1.0
			st.set_color(Color(k, 1, 0))
			st.set_uv(Vector2(x, z))
			var e := 0.2
			st.set_normal(Vector3(ground(x - e, z) - ground(x + e, z), 2 * e, ground(x, z - e) - ground(x, z + e)).normalized())
			st.set_tangent(Plane(1, 0, 0, 1))
			var gy := ground(x, z) - 0.05 * k * float(pd < 1.0)
			gh.append(gy)
			gk.append(k)
			st.add_vertex(Vector3(x, gy, z))
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			for q in [a, a + 1, a + nx + 1, a, a + nx + 1, a + nx]:
				st.add_index(q)
	var me := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = me
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ground.gdshader")
	for q in [["alb", "ground"], ["nrm", "ground_n"], ["alb2", "dirt"], ["nrm2", "dirt_n"], ["grime_tex", "grime"]]:
		m.set_shader_parameter(q[0], tex(q[1]))
	_apply_vol(m, "house")
	_apply_gao(m)
	ground_mat = m
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = me.create_trimesh_shape()
	body.add_child(cs)

# ---- стены ----
# проём: [центр вдоль стены, ширина, низ, высота] (низ — от пола)
func panel(b: MeshBuilder, m: String, ax: int, fix: float, a: float, e: float, y0: float, h: float, th: float, ops := [], c := Color.WHITE) -> void:
	var cur := a
	var os := ops.duplicate()
	os.sort_custom(func(p, q): return p[0] < q[0])
	var put := func(l: float, r: float, lo: float, hi: float):
		if r - l < 0.005 or hi - lo < 0.005:
			return
		var ce := Vector3((l + r) * 0.5, y0 + (lo + hi) * 0.5, fix) if ax == 0 else Vector3(fix, y0 + (lo + hi) * 0.5, (l + r) * 0.5)
		var si := Vector3(r - l, hi - lo, th) if ax == 0 else Vector3(th, hi - lo, r - l)
		b.box(m, ce, si, {"uv": "wall", "bev": 0.0, "col": c, "solid": th > 0.05})
		if th > 0.05:
			col(ce, si)
	for o in os:
		put.call(cur, o[0] - o[1] * 0.5, 0.0, h)
		put.call(o[0] - o[1] * 0.5, o[0] + o[1] * 0.5, 0.0, o[2])
		put.call(o[0] - o[1] * 0.5, o[0] + o[1] * 0.5, o[2] + o[3], h)
		cur = o[0] + o[1] * 0.5
	put.call(cur, e, 0.0, h)

func log_wall(b: MeshBuilder, m: String, ax: int, fix: float, a: float, e: float, y0: float, y1: float, r: float, ops: Array, half: bool, base: float) -> void:
	var y := y0 + (r * 0.93 if half else 0.0)
	while y < y1:
		var spans := [[a - 0.28 - rng.randf() * 0.05, e + 0.28 + rng.randf() * 0.05]]
		for o in ops:
			if y + r * 0.6 > base + o[2] and y - r * 0.6 < base + o[2] + o[3]:
				var ns := []
				for s in spans:
					var l: float = o[0] - o[1] * 0.5
					var q: float = o[0] + o[1] * 0.5
					if s[0] < l: ns.append([s[0], minf(s[1], l)])
					if s[1] > q: ns.append([maxf(s[0], q), s[1]])
				spans = ns
		for s in spans:
			if s[1] - s[0] < 0.05:
				continue
			var rr := r * rng.randf_range(0.97, 1.05)
			var j := rng.randf_range(-0.012, 0.012)
			var p := Vector3(s[0], y, fix + j) if ax == 0 else Vector3(fix + j, y, s[0])
			var q := Vector3(s[1], y, fix - j) if ax == 0 else Vector3(fix - j, y, s[1])
			b.cyl(m, p, q, rr, rr * rng.randf_range(0.94, 1.0), 7 if b.no_bev else 10, {"cap": "endgrain", "col": log_c})
		y += r * 1.86

func window(ax: int, fix: float, outw: float, ce: float, w: float, lo: float, h: float, y0: float, b: MeshBuilder, bi: MeshBuilder, fancy := true) -> void:
	# локальные оси: along — вдоль стены, out — наружу
	var al := Vector3.RIGHT if ax == 0 else Vector3.BACK
	var ou := (Vector3.BACK if ax == 0 else Vector3.RIGHT) * outw
	var o := al * ce + ou * absf(fix) + Vector3.UP * (y0 + lo + h * 0.5)
	if signf(fix) != outw:
		o = al * ce + (Vector3.BACK if ax == 0 else Vector3.RIGHT) * fix + Vector3.UP * (y0 + lo + h * 0.5)
	var bs := Basis(al, Vector3.UP, al.cross(Vector3.UP))
	var bx := func(bb: MeshBuilder, m: String, p: Vector3, s: Vector3, c: Color):
		bb.box(m, o + al * p.x + Vector3.UP * p.y + ou * p.z, s, {"basis": bs, "col": c, "solid": false, "bev": 0.008})
	# откосы
	for s in [-1, 1]:
		bx.call(b, "wood", Vector3(s * (w * 0.5 + 0.005), 0, 0.09), Vector3(0.035, h, 0.36), GREY)
		bx.call(b, "wood", Vector3(0, s * (h * 0.5 + 0.005), 0.09), Vector3(w, 0.035, 0.36), GREY)
	# рама
	var white := Color(3.0, 3.0, 2.9)
	for s in [-1, 1]:
		bx.call(b, "wood", Vector3(s * (w * 0.5 - 0.035), 0, 0.06), Vector3(0.05, h, 0.05), white)
		bx.call(b, "wood", Vector3(0, s * (h * 0.5 - 0.035), 0.06), Vector3(w, 0.05, 0.05), white)
	if w > 0.6:
		bx.call(b, "wood", Vector3(0, -0.1, 0.06), Vector3(0.04, h * 0.78, 0.045), white)
	bx.call(b, "wood", Vector3(0, h * 0.22, 0.06), Vector3(w, 0.04, 0.045), white)
	b.quad("glass", o + ou * 0.06, al * w, Vector3.UP * h)
	# наличники
	for s in [-1, 1]:
		bx.call(b, "paint", Vector3(s * (w * 0.5 + 0.07), 0, 0.27), Vector3(0.14, h + 0.1, 0.03), trim * 2.6)
	bx.call(b, "paint", Vector3(0, -h * 0.5 - 0.06, 0.29), Vector3(w + 0.36, 0.07, 0.09), trim * 2.6)
	bx.call(b, "paint", Vector3(0, h * 0.5 + 0.09, 0.28), Vector3(w + 0.34, 0.18, 0.035), trim * 2.6)
	if fancy:
		for i in 7:
			var t := (i - 3) / 3.0
			bx.call(b, "paint", Vector3(t * (w * 0.5 + 0.08), h * 0.5 + 0.21 + 0.07 * (1.0 - t * t), 0.28), Vector3(0.13, 0.13, 0.025), trim * 2.4)
		bx.call(b, "paint", Vector3(0, h * 0.5 + 0.36, 0.30), Vector3(w + 0.44, 0.03, 0.10), trim * 2.2)
	# подоконник
	bx.call(bi, "wood", Vector3(0, -h * 0.5 - 0.012, -0.14), Vector3(w + 0.16, 0.035, 0.20), white * 0.9)
	for s in [-1, 1]:
		bx.call(bi, "wood", Vector3(s * (w * 0.5 + 0.04), 0, -0.078), Vector3(0.08, h + 0.06, 0.02), white * 0.85)
	bx.call(bi, "wood", Vector3(0, h * 0.5 + 0.04, -0.078), Vector3(w + 0.16, 0.08, 0.02), white * 0.85)

func curtains(ax: int, fix: float, inw: float, ce: float, w: float, lo: float, h: float, bi: MeshBuilder, c: Color, open := 0.35, y0 := F0) -> void:
	var al := Vector3.RIGHT if ax == 0 else Vector3.BACK
	var iv := (Vector3.BACK if ax == 0 else Vector3.RIGHT) * inw
	var top := y0 + lo + h + 0.14
	var base := al * ce + iv * 0.17
	if ax == 0: base.z += fix
	else: base.x += fix
	bi.cyl("metal", base + al * (-w * 0.5 - 0.22) + Vector3.UP * top, base + al * (w * 0.5 + 0.22) + Vector3.UP * top, 0.009, 0.009, 6, {"col": IRON})
	# кружевная «половинка»
	var ly := y0 + lo + h * 0.52
	bi.grid("lace", 26, 3, func(u: float, v: float): return base - iv * 0.06 + al * ((u - 0.5) * (w + 0.06)) + iv * (sin(u * 34.0) * 0.018) + Vector3.UP * (ly - v * h * 0.55), Vector2(1.6, 1), Color(1, 1, 1, 1), false, func(_u: float, v: float): return v)
	for s in [-1.0, 1.0]:
		var ww := w * open + 0.12
		var ln := h + 0.55 + rng.randf() * 0.1
		var ph := rng.randf() * 6.0
		bi.grid("cloth", 28, 6, func(u: float, v: float):
			var gather := 1.0 - 0.45 * sin(clampf(v * 1.35, 0, 1) * PI)
			return base + al * (s * (w * 0.5 + 0.18 - u * ww * gather)) + iv * (sin(u * 30.0 + ph + v) * (0.022 + 0.02 * v) + 0.01) + Vector3.UP * (top - v * ln), Vector2(ww / 0.3, ln / 0.4), c)

func door_leaf(b: MeshBuilder, hinge: Vector3, w: float, h: float, ang: float, paint := Color(1, 1, 1), m := "plank", static_col := true) -> void:
	var bs := Basis(Vector3.UP, ang)
	var P := func(p: Vector3) -> Vector3: return hinge + bs * p
	var n := 5
	for i in n:
		b.box(m, P.call(Vector3((i + 0.5) * w / n, h * 0.5, 0)), Vector3(w / n - 0.004, h, 0.035), {"basis": bs, "col": paint, "bev": 0.005, "solid": false})
	for y in [0.3, h - 0.3]:
		b.box("wood", P.call(Vector3(w * 0.5, y, 0.032)), Vector3(w * 0.96, 0.13, 0.03), {"basis": bs, "col": paint * 1.05, "solid": false})
		b.box("metal", P.call(Vector3(w * 0.3, y, 0.05)), Vector3(w * 0.6, 0.045, 0.006), {"basis": bs, "col": IRON, "solid": false})
	b.beam("wood", P.call(Vector3(0.08, 0.36, 0.032)), P.call(Vector3(w - 0.08, h - 0.36, 0.032)), 0.028, 0.11, {"col": paint * 1.05, "solid": false})
	for s in [-1, 1]:
		b.cyl("metal", P.call(Vector3(w - 0.09, h * 0.47, s * 0.07)), P.call(Vector3(w - 0.09, h * 0.47 + 0.15, s * 0.07)), 0.009, 0.009, 7, {"col": IRON})
		for y in [0.0, 0.15]:
			b.cyl("metal", P.call(Vector3(w - 0.09, h * 0.47 + y, s * 0.015)), P.call(Vector3(w - 0.09, h * 0.47 + y, s * 0.075)), 0.007, 0.007, 6, {"col": IRON})
	if not static_col:
		return
	b.solids.append([Transform3D(bs, P.call(Vector3(w * 0.5, h * 0.5, 0))), Vector3(w, h, 0.05)])
	col(P.call(Vector3(w * 0.5, h * 0.5, 0)), Vector3(w, h, 0.06), bs)

# Входная дверь — отдельный узел: открывается, закрывается, запирается на засов
const DOOR_OPEN := 1.95

func _front_door(b: MeshBuilder) -> void:
	var hinge := Vector3(-3.84, F0 + 0.02, 3.96)
	var bs := Basis(Vector3.UP, DOOR_OPEN)
	b.solids.append([Transform3D(bs, hinge + bs * Vector3(0.44, 0.97, 0)), Vector3(0.88, 1.94, 0.05)])   # для запекания света дверь открыта
	b.box("metal", Vector3(-2.905, F0 + 1.14, 3.885), Vector3(0.05, 0.075, 0.03), {"col": IRON, "solid": false})   # петля засова на косяке
	door = Node3D.new()
	door.position = hinge
	add_child(door)
	var nb := MeshBuilder.new()
	door_leaf(nb, Vector3.ZERO, 0.88, 1.94, 0.0, Color(0.75, 0.68, 0.58), "plank", false)
	for x in [0.50, 0.72]:
		nb.box("metal", Vector3(x, 1.12, -0.036), Vector3(0.022, 0.075, 0.05), {"col": IRON, "solid": false})
	var mk := func(q: MeshBuilder, par: Node3D) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = q.build(func(m): return mat(m, "house"))
		par.add_child(mi)
		return mi
	mk.call(nb, door)
	var bb := MeshBuilder.new()
	bb.cyl("metal", Vector3(-0.17, 0, 0), Vector3(0.17, 0, 0), 0.013, 0.013, 9, {"col": Color(0.6, 0.58, 0.55)})
	bb.cyl("metal", Vector3(-0.05, 0, 0), Vector3(-0.05, 0, -0.05), 0.009, 0.011, 8, {"col": Color(0.6, 0.58, 0.55)})
	bolt = mk.call(bb, door)
	bolt.position = Vector3(0.64, 1.12, -0.042)
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.88, 1.94, 0.06)
	door_col = CollisionShape3D.new()
	door_col.shape = sh
	body.add_child(door_col)
	# ночью наружу не выйти
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.2, 2.2, 0.1)
	barrier = CollisionShape3D.new()
	barrier.shape = bx
	barrier.position = Vector3(-3.4, F0 + 1.1, 4.12)
	barrier.disabled = true
	var bb2 := StaticBody3D.new()
	bb2.collision_layer = 2       # взгляд и луч фонаря проходят насквозь
	bb2.add_child(barrier)
	add_child(bb2)
	door_set(DOOR_OPEN)

func door_set(a: float) -> void:
	door.rotation.y = a
	var bs := Basis(Vector3.UP, a)
	door_col.transform = Transform3D(bs, door.position + bs * Vector3(0.44, 0.97, 0))

# Предметы сюжета: фонарь на кухонном столе и упавшая кастрюля
func _story_props() -> void:
	var b := MeshBuilder.new()
	# старый жестяной фонарик: ось вдоль +x
	var ax := Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1))
	b.lathe("enamel", Vector3.ZERO, [Vector2(0.001, -0.072), Vector2(0.014, -0.071), Vector2(0.0195, -0.066), Vector2(0.0205, -0.058), Vector2(0.0190, -0.056), Vector2(0.0190, -0.050), Vector2(0.0200, -0.048), Vector2(0.0200, 0.070)], 16, Color(0.95, 0.20, 0.15), ax)
	b.lathe("enamel", Vector3.ZERO, [Vector2(0.0200, 0.070), Vector2(0.0225, 0.073), Vector2(0.0225, 0.081), Vector2(0.0210, 0.084), Vector2(0.0240, 0.096), Vector2(0.0325, 0.116), Vector2(0.0350, 0.120), Vector2(0.0350, 0.134), Vector2(0.0315, 0.135), Vector2(0.0300, 0.128), Vector2(0.001, 0.126)], 18, Color(0.62, 0.60, 0.54), ax)
	b.box("enamel", Vector3(0.045, 0.020, 0), Vector3(0.026, 0.006, 0.010), {"col": Color(0.35, 0.34, 0.32), "solid": false})
	torch_prop = MeshInstance3D.new()
	torch_prop.mesh = b.build(func(m): return mat(m, "house"))
	torch_prop.position = Vector3(-4.27, F0 + 0.795, -1.0)
	torch_prop.rotation.y = 0.7
	torch_prop.visible = false
	add_child(torch_prop)
	b = MeshBuilder.new()
	b.lathe("enamel", Vector3.ZERO, [Vector2(0.001, 0), Vector2(0.10, 0), Vector2(0.115, 0.02), Vector2(0.118, 0.13), Vector2(0.125, 0.135), Vector2(0.112, 0.13), Vector2(0.108, 0.02), Vector2(0.001, 0.008)], 22, Color(0.65, 0.75, 0.85))
	pan = MeshInstance3D.new()
	pan.mesh = b.build(func(m): return mat(m, "house"))
	pan.position = Vector3(-3.35, F0 + 0.13, -1.15)
	pan.rotation = Vector3(0, 0.5, PI * 0.5)
	pan.visible = false
	add_child(pan)
	# одеяло поверх героя: начало координат — в ногах кровати, растёт к подушке
	b = MeshBuilder.new()
	b.grid("cloth", 44, 34, func(u: float, v: float):
		var x := -1.30 * u
		var s: float = v * 2.0 - 1.0
		var sd := clampf((absf(s) - 0.70) / 0.30, 0, 1)
		var feet := 0.17 * exp(-pow((u - 0.085) / 0.075, 2.0)) * (exp(-pow((s - 0.26) / 0.20, 2.0)) + exp(-pow((s + 0.26) / 0.20, 2.0)))
		var legs := (0.13 + 0.11 * lerpf(exp(-pow((absf(s) - 0.23) / 0.13, 2.0)), 1.0, smoothstep(0.5, 0.7, u))) * exp(-pow(s / 0.62, 6.0)) * smoothstep(-0.02, 0.05, u)
		var trunk := smoothstep(0.60, 0.98, u) * 0.17 * exp(-pow(s / 0.62, 6.0))
		var fold := 0.010 * sin(x * 19.0 + s * 7.0) + 0.009 * sin(s * 21.0 - x * 9.0) + 0.012 * sin(x * 6.0 + s * 3.0)
		return Vector3(x, feet + legs + trunk + fold - 0.17 * smoothstep(0.90, 1.0, u) - sd * (0.27 + 0.02 * sin(x * 15.0)), signf(s) * minf(absf(s) / 0.70, 1.0) * 0.475 + sd * 0.02 * sin(x * 15.0)), Vector2(3.4, 3.4), Color(0.32, 0.13, 0.12), true)
	cover = MeshInstance3D.new()
	cover.mesh = b.build(func(m): return mat(m, "house"))
	cover.position = Vector3(0.90, F0 + 0.665, -3.42)
	cover.visible = false
	add_child(cover)

func door_frame(b: MeshBuilder, ax: int, fix: float, ce: float, w: float, h: float, y0: float, th: float, c: Color) -> void:
	var al := Vector3.RIGHT if ax == 0 else Vector3.BACK
	var nn := Vector3.BACK if ax == 0 else Vector3.RIGHT
	var o := al * ce + nn * fix + Vector3.UP * y0
	var sz := func(a: float, y: float, d: float) -> Vector3: return Vector3(a, y, d) if ax == 0 else Vector3(d, y, a)
	for s in [-1, 1]:
		b.box("wood", o + al * (s * (w * 0.5 - 0.015)) + Vector3.UP * h * 0.5, sz.call(0.04, h, th + 0.02), {"col": c, "solid": false})
		for q in [-1, 1]:
			b.box("wood", o + al * (s * (w * 0.5 + 0.045)) + nn * (q * (th * 0.5 + 0.012)) + Vector3.UP * (h * 0.5 + 0.04), sz.call(0.1, h + 0.08, 0.024), {"col": c, "solid": false})
	b.box("wood", o + Vector3.UP * (h - 0.015), sz.call(w, 0.04, th + 0.02), {"col": c, "solid": false})
	for q in [-1, 1]:
		b.box("wood", o + nn * (q * (th * 0.5 + 0.012)) + Vector3.UP * (h + 0.045), sz.call(w + 0.19, 0.1, 0.026), {"col": c, "solid": false})
	b.box("wood", o + Vector3.UP * 0.012, sz.call(w, 0.03, th + 0.06), {"col": GREY, "solid": false})

const W_S := [[0.8, 0.9, 0.85, 1.2], [3.3, 0.9, 0.85, 1.2]]
const D_S := [-3.4, 0.92, 0.0, 1.98]
const W_N := [[-3.7, 0.9, 0.85, 1.2], [1.8, 0.9, 0.85, 1.2]]
const W_E := [[1.6, 0.9, 0.85, 1.2], [-2.4, 0.9, 0.85, 1.2]]
const W_W := [[-1.4, 0.9, 0.85, 1.2], [2.7, 0.45, 1.05, 0.55]]

func _house_shell() -> void:
	var b := zone("house_ext", "house")
	var h := CEIL
	# фундамент/завалинка
	for q in [[Vector3(0, 0.12, 4.1), Vector3(10.5, 0.5, 0.34)], [Vector3(0, 0.12, -4.1), Vector3(10.5, 0.5, 0.34)], [Vector3(5.1, 0.12, 0), Vector3(0.34, 0.5, 8.4)], [Vector3(-5.1, 0.12, 0), Vector3(0.34, 0.5, 8.4)]]:
		b.box("brick", q[0], q[1], {"uv": "wall", "col": Color(0.8, 0.78, 0.76)})
		col(q[0], q[1])
	var top := F0 + h + 0.18
	log_wall(b, "log", 0, 4.10, -5, 5, 0.42, top, 0.135, W_S + [D_S], false, F0)
	log_wall(b, "log", 0, -4.10, -5, 5, 0.42, top, 0.135, W_N, false, F0)
	log_wall(b, "log", 1, 5.10, -4, 4, 0.42, top, 0.135, W_E, true, F0)
	log_wall(b, "log", 1, -5.10, -4, 4, 0.42, top, 0.135, W_W, true, F0)
	# внутренние стороны наружных стен
	var i := zone("house_walls", "house")
	panel(i, "wallpaper", 0, 4.0, -1.2, 5.0, F0, h, 0.14, W_S)
	panel(i, "plank", 0, 4.0, -5.0, -1.2, F0, h, 0.14, [D_S])
	panel(i, "wallpaper2", 0, -4.0, -5.0, -1.2, F0, h, 0.14, [W_N[0]])
	panel(i, "wallpaper", 0, -4.0, -1.2, 5.0, F0, h, 0.14, [W_N[1]])
	panel(i, "wallpaper", 1, 5.0, -4.0, 4.0, F0, h, 0.14, W_E)
	panel(i, "wallpaper2", 1, -5.0, -4.0, 1.2, F0, h, 0.14, [W_W[0]])
	panel(i, "plank", 1, -5.0, 1.2, 4.0, F0, h, 0.14, [W_W[1]])
	# перегородки
	var dk := [-2.4, 0.86, 0.0, 1.98]
	var dz := [0.2, 0.86, 0.0, 1.98]
	var db := [3.7, 0.86, 0.0, 1.98]
	panel(i, "wallpaper2", 0, 1.17, -4.93, -1.25, F0, h, 0.07, [dk])
	panel(i, "plank", 0, 1.235, -4.93, -1.25, F0, h, 0.06, [dk])
	panel(i, "wallpaper2", 1, -1.23, -3.93, 1.2, F0, h, 0.06, [dz])
	panel(i, "plank", 1, -1.23, 1.2, 3.93, F0, h, 0.06, [])
	panel(i, "wallpaper", 1, -1.17, -3.93, 3.93, F0, h, 0.06, [dz])
	panel(i, "wallpaper", 0, -0.8, -1.14, 4.93, F0, h, 0.12, [db])
	var white := Color(2.6, 2.5, 2.3)
	door_frame(i, 0, 4.05, D_S[0], D_S[1], D_S[3], F0, 0.36, GREY * 1.2)
	door_frame(i, 0, 1.2, dk[0], dk[1], dk[3], F0, 0.13, white)
	door_frame(i, 1, -1.2, dz[0], dz[1], dz[3], F0, 0.12, white)
	door_frame(i, 0, -0.8, db[0], db[1], db[3], F0, 0.12, white)
	# двери: все приоткрыты
	_front_door(i)
	door_leaf(i, Vector3(-2.80, F0 + 0.02, 1.14), 0.82, 1.94, 1.88, Color(1.5, 1.42, 1.25))
	door_leaf(i, Vector3(-1.12, F0 + 0.02, 0.60), 0.82, 1.94, 0.12, Color(1.5, 1.42, 1.25))
	# пол
	b.box("floor", Vector3(0, F0 - 0.06, 0), Vector3(9.9, 0.12, 7.9), {"uv": "grain", "bev": 0.0, "noff": true})
	col(Vector3(0, F0 - 0.15, 0), Vector3(10.2, 0.3, 8.2))
	# потолок с матицами
	i.box("ceil", Vector3(0, F0 + h + 0.05, 0), Vector3(10, 0.1, 8), {"bev": 0.0, "noff": true, "col": Color(1.35, 1.28, 1.15)})
	for z in [-2.6, 0.05, 2.6]:
		i.box("wood", Vector3(-3.05 if z < 1 else -3.05, F0 + h - 0.07, z if z != 0.05 else -0.4), Vector3(3.68, 0.16, 0.2), {"col": Color(1.3, 1.1, 0.9), "bev": 0.015})
	i.box("wood", Vector3(1.9, F0 + h - 0.07, 1.7), Vector3(6.05, 0.16, 0.2), {"col": Color(1.3, 1.1, 0.9), "bev": 0.015})
	i.box("wood", Vector3(1.9, F0 + h - 0.07, -2.5), Vector3(6.05, 0.16, 0.2), {"col": Color(1.3, 1.1, 0.9), "bev": 0.015})
	# плинтусы
	for q in [[0, 3.92, -1.13, 4.93], [1, 4.92, -0.7, 3.93], [0, -0.73, -1.13, 3.2], [1, 4.92, -3.93, -0.9], [0, -3.92, -1.13, 4.93], [0, -0.87, -1.13, 3.2], [1, -4.92, -3.9, 1.1], [1, -1.13, 0.75, 3.9]]:
		var l: float = q[3] - q[2]
		var m: float = (q[2] + q[3]) * 0.5
		i.box("furn", Vector3(m, F0 + 0.04, q[1]) if q[0] == 0 else Vector3(q[1], F0 + 0.04, m), Vector3(l, 0.09, 0.022) if q[0] == 0 else Vector3(0.022, 0.09, l), {"col": Color(1.6, 1.2, 1.0), "solid": false})
	for w in W_S: window(0, 4.0, 1.0, w[0], w[1], w[2], w[3], F0, b, i)
	for w in W_N: window(0, -4.0, -1.0, w[0], w[1], w[2], w[3], F0, b, i)
	for w in W_E: window(1, 5.0, 1.0, w[0], w[1], w[2], w[3], F0, b, i)
	for w in W_W: window(1, -5.0, -1.0, w[0], w[1], w[2], w[3], F0, b, i, w[1] > 0.6)
	_roof(b, 0.0, 0.0, 5.0, 4.0, F0 + h + 0.22, 2.7, 0.62, 0.55, true)
	# труба
	b.box("brick", Vector3(-1.85, 5.2, -1.2), Vector3(0.62, 2.7, 0.62), {"uv": "wall", "col": Color(0.85, 0.8, 0.78)})
	b.box("brick", Vector3(-1.85, 6.5, -1.2), Vector3(0.74, 0.16, 0.74), {"uv": "wall", "col": Color(0.7, 0.66, 0.64)})
	b.box("soot", Vector3(-1.85, 6.585, -1.2), Vector3(0.4, 0.02, 0.4))
	_porch(b)
	# скамейка и дрова под окнами
	b.box("wood", Vector3(2.05, 0.46, 4.85), Vector3(1.9, 0.05, 0.32), {"col": GREY, "bev": 0.012})
	for x in [1.35, 2.75]:
		b.cyl("bark", Vector3(x, -0.1, 4.85), Vector3(x, 0.44, 4.85), 0.10, 0.10, 9, {"along": false})
	col(Vector3(2.05, 0.25, 4.85), Vector3(1.9, 0.5, 0.35))
	_woodpile(b, Vector3(5.62, 0.02, 0.35), 2.6, 1.35)

func _roof(b: MeshBuilder, cx: float, cz: float, hx: float, hz: float, y0: float, rise: float, ohx: float, ohz: float, gable_win: bool) -> void:
	var L := hx + ohx
	var slope := rise / hz
	for s in [-1.0, 1.0]:
		# обрешётка снизу
		var a := Vector3(cx, y0 + rise, cz)
		var e := Vector3(cx, y0 - slope * ohz, cz + s * (hz + ohz))
		var d := (e - a)
		var zz := d.normalized()
		var xx := Vector3.RIGHT
		b.box("plank", (a + e) * 0.5 - Vector3.UP * 0.035, Vector3(L * 2, 0.03, d.length()), {"basis": Basis(xx, zz.cross(xx), zz), "bev": 0.0, "col": Color(0.7, 0.66, 0.6)})
		# волнистый шифер, 3 ряда внахлёст
		var rows := 3
		for r in rows:
			var t0 := float(r) / rows
			var t1 := float(r + 1) / rows + (0.035 if r < rows - 1 else 0.02)
			var nw := int(L * 2 / 0.15)
			var sag := rng.randf() * 5.0
			b.grid("slate", nw * 4, 2, func(u: float, v: float):
				var t := lerpf(t0, t1, v)
				var x := lerpf(-L - 0.06, L + 0.06, u)
				return a + Vector3(x, 0.02 + 0.026 * sin(u * nw * TAU) + 0.03 * (v) + 0.02 * sin(x * 0.8 + sag) - 0.05 * sin(t * PI) , 0) + d * t, Vector2(L * 2 / 1.8, d.length() / rows / 1.8), Color(1, 1, 1).darkened(rng.randf() * 0.15), s < 0)
		# ветровые доски
		for q in [-1.0, 1.0]:
			b.beam("paint", a + Vector3(q * L, -0.03, 0), e + Vector3(q * L, -0.03, 0), 0.03, 0.17, {"col": trim * 2.0, "solid": false})
	b.beam("slate", Vector3(cx - L - 0.08, y0 + rise + 0.06, cz), Vector3(cx + L + 0.08, y0 + rise + 0.06, cz), 0.26, 0.05, {"solid": false, "bev": 0.02})
	# фронтоны
	for q in [-1.0, 1.0]:
		var n := int(hz * 2 / 0.16)
		for i in n:
			var z := -hz + (i + 0.5) * hz * 2 / n
			var hh := rise * (1.0 - absf(z) / hz) + 0.02
			if gable_win and absf(z) < 0.3:
				b.box("plank", Vector3(cx + q * hx, y0 + 0.35, cz + z), Vector3(0.03, 0.7, hz * 2 / n - 0.006), {"col": Color(0.95, 0.9, 0.85) * log_c, "bev": 0.004})
				b.box("plank", Vector3(cx + q * hx, y0 + (hh + 1.35) * 0.5, cz + z), Vector3(0.03, hh - 1.35, hz * 2 / n - 0.006), {"col": Color(0.95, 0.9, 0.85) * log_c, "bev": 0.004})
			else:
				b.box("log", Vector3(cx + q * hx, y0 + hh * 0.5 - 0.05, cz + z), Vector3(0.03, hh + 0.05, hz * 2 / n - 0.006), {"col": Color(0.95, 0.9, 0.85) * log_c, "bev": 0.004})
		if gable_win:
			b.box("soot", Vector3(cx + q * (hx - 0.1), y0 + 1.0, cz), Vector3(0.02, 0.7, 0.62))
			for z in [-0.3, 0.0, 0.3]:
				b.box("paint", Vector3(cx + q * (hx + 0.03), y0 + 1.02, cz + z), Vector3(0.04, 0.74, 0.05), {"col": trim * 2.4})
			for y in [0.67, 1.02, 1.38]:
				b.box("paint", Vector3(cx + q * (hx + 0.03), y0 + y, cz), Vector3(0.05, 0.05, 0.68), {"col": trim * 2.4})

func _porch(b: MeshBuilder) -> void:
	var g := GREY * 0.95
	for i in 9:
		b.box("log", Vector3(-3.4, 0.49 + rng.randf_range(-0.006, 0.006), 4.32 + i * 0.152), Vector3(2.0, 0.045, 0.144), {"col": g, "bev": 0.008})
	b.box("wood", Vector3(-3.4, 0.38, 5.56), Vector3(2.0, 0.16, 0.05), {"col": g})
	for x in [-4.36, -2.44]:
		b.box("wood", Vector3(x, 0.38, 4.9), Vector3(0.05, 0.16, 1.36), {"col": g})
	for i in 3:
		b.box("log", Vector3(-3.4 + rng.randf_range(-0.02, 0.02), 0.37 - i * 0.145, 5.72 + i * 0.27), Vector3(1.4, 0.045, 0.28), {"col": g, "bev": 0.01})
	for x in [-4.05, -2.75]:
		b.beam("wood", Vector3(x, 0.38, 5.55), Vector3(x, -0.1, 6.5), 0.05, 0.2, {"col": g})
	col(Vector3(-3.4, 0.35, 4.9), Vector3(2.0, 0.32, 1.5))
	var an := atan2(0.51, 1.15)
	col(Vector3(-3.4, 0.165, 6.20), Vector3(1.4, 0.2, 1.62), Basis(Vector3.RIGHT, an))
	for x in [-4.33, -2.47]:
		for z in [4.42, 5.5]:
			b.box("wood", Vector3(x, 1.5, z), Vector3(0.1, 2.05, 0.1), {"col": g, "bev": 0.014})
			col(Vector3(x, 1.5, z), Vector3(0.1, 2.05, 0.1))
		b.box("wood", Vector3(x, 1.36, 4.96), Vector3(0.07, 0.05, 1.05), {"col": g, "bev": 0.012})
		b.box("wood", Vector3(x, 0.66, 4.96), Vector3(0.05, 0.05, 1.05), {"col": g})
		for i in 6:
			b.box("wood", Vector3(x, 1.0, 4.58 + i * 0.152), Vector3(0.025, 0.68, 0.07), {"col": g, "solid": false})
		col(Vector3(x, 0.95, 4.96), Vector3(0.08, 0.9, 1.1))
	# козырёк
	b.box("plank", Vector3(-3.4, 2.68, 5.02), Vector3(2.5, 0.03, 1.75), {"basis": Basis(Vector3.RIGHT, 0.24), "bev": 0.0, "col": Color(0.8, 0.76, 0.7)})
	b.grid("slate", 68, 2, func(u: float, v: float): return Vector3(-4.68 + u * 2.56, 2.93 + 0.022 * sin(u * 17 * TAU) - v * 0.44, 4.16 + v * 1.76), Vector2(1.4, 1))
	for z in [4.42, 5.5]:
		b.box("wood", Vector3(-3.4, 2.50 - (z - 4.42) * 0.10, z), Vector3(2.1, 0.09, 0.08), {"col": g})
	for x in [-4.33, -2.47]:
		b.beam("wood", Vector3(x, 2.62, 4.2), Vector3(x, 2.36, 5.8), 0.07, 0.09, {"col": g})
	# лампочка на проводе
	b.cyl("metal", Vector3(-3.4, 2.72, 4.75), Vector3(-3.4, 2.34, 4.75), 0.005, 0.005, 5, {"col": Color(0.1, 0.1, 0.1)})
	b.cyl("metal", Vector3(-3.4, 2.37, 4.75), Vector3(-3.4, 2.29, 4.75), 0.018, 0.02, 9, {"col": Color(0.15, 0.13, 0.12)})
	b.lathe("glow_porch", Vector3(-3.4, 2.18, 4.75), [Vector2(0.001, 0), Vector2(0.02, 0.006), Vector2(0.032, 0.03), Vector2(0.032, 0.05), Vector2(0.018, 0.09), Vector2(0.015, 0.11)], 12)
	porch = omni(Vector3(-3.4, 2.10, 4.80), Color(1.0, 0.72, 0.40), 1.5, 8.0)
	# половик
	b.box("cloth", Vector3(-3.4, 0.52, 4.62), Vector3(0.75, 0.012, 0.45), {"col": Color(0.25, 0.2, 0.16), "solid": false})

func _woodpile(b: MeshBuilder, o: Vector3, ln: float, ht: float) -> void:
	var y := 0.08
	var row := 0
	while y < ht:
		var z := -ln * 0.5 + (0.08 if row % 2 else 0.0)
		while z < ln * 0.5:
			var r := rng.randf_range(0.055, 0.085)
			var j := rng.randf_range(-0.05, 0.05)
			b.cyl("birch" if rng.randf() < 0.75 else "bark", o + Vector3(-0.23 + j, y, z), o + Vector3(0.23 + j, y + rng.randf_range(-0.01, 0.01), z), r, r * 0.95, 7, {"along": false, "cap": "endgrain"})
			z += 0.155
		y += 0.128
		row += 1
	for z in [-ln * 0.5 - 0.1, ln * 0.5 + 0.1]:
		b.box("wood", o + Vector3(0, ht * 0.5, z), Vector3(0.09, ht + 0.3, 0.09), {"col": GREY})
	b.solids.append([Transform3D(Basis(), o + Vector3(0, ht * 0.5, 0)), Vector3(0.4, ht, ln)])
	col(o + Vector3(0, ht * 0.5, 0), Vector3(0.5, ht, ln + 0.2))

# ---- мебель ----
func table(b: MeshBuilder, c: Vector3, s: Vector3, colr := Color.WHITE) -> void:
	b.box("furn", c + Vector3(0, s.y - 0.015, 0), Vector3(s.x, 0.03, s.z), {"col": colr, "bev": 0.008})
	b.box("furn", c + Vector3(0, s.y - 0.08, 0), Vector3(s.x - 0.12, 0.1, s.z - 0.12), {"col": colr})
	for x in [-1, 1]:
		for z in [-1, 1]:
			b.box("furn", c + Vector3(x * (s.x * 0.5 - 0.07), s.y * 0.5, z * (s.z * 0.5 - 0.07)), Vector3(0.055, s.y - 0.03, 0.055), {"col": colr, "bev": 0.01})
	col(c + Vector3(0, s.y * 0.5, 0), s)

func chair(b: MeshBuilder, c: Vector3, a: float, colr := Color(1.2, 1.1, 1.0)) -> void:
	var bs := Basis(Vector3.UP, a)
	var P := func(x: float, y: float, z: float) -> Vector3: return c + bs * Vector3(x, y, z)
	b.box("furn", P.call(0, 0.45, 0), Vector3(0.40, 0.035, 0.40), {"basis": bs, "col": colr, "bev": 0.012})
	for x in [-0.17, 0.17]:
		b.beam("furn", P.call(x, 0, 0.17), P.call(x, 0.44, 0.17), 0.035, 0.035, {"col": colr, "solid": false})
		b.beam("furn", P.call(x, 0, -0.20), P.call(x, 0.45, -0.175), 0.035, 0.035, {"col": colr, "solid": false})
		b.beam("furn", P.call(x, 0.45, -0.175), P.call(x, 0.95, -0.24), 0.035, 0.03, {"col": colr, "solid": false})
		b.beam("furn", P.call(x, 0.2, 0.17), P.call(x, 0.2, -0.19), 0.02, 0.025, {"col": colr, "solid": false})
	for y in [0.66, 0.88]:
		b.box("furn", P.call(0, y, -0.2 - (y - 0.45) * 0.09), Vector3(0.36, 0.07, 0.018), {"basis": bs, "col": colr, "solid": false})
	b.beam("furn", P.call(-0.17, 0.25, 0.17), P.call(0.17, 0.25, 0.17), 0.02, 0.025, {"col": colr, "solid": false})
	col(c + Vector3(0, 0.45, 0), Vector3(0.38, 0.9, 0.38), bs)

func frame(b: MeshBuilder, m: String, c: Vector3, nn: Vector3, w: float, h: float, r := Rect2(0, 0, 1, 1), tilt := 0.0, colr := Color(1, 1, 1)) -> void:
	var up := Vector3.UP.rotated(nn, tilt)
	var rt := up.cross(nn)
	var bs := Basis(rt, up, nn)
	b.quad(m, c + nn * 0.012, rt * w, up * h, r)
	for s in [-1, 1]:
		b.box("furn", c + rt * (s * (w * 0.5 + 0.015)) + nn * 0.012, Vector3(0.035, h + 0.065, 0.028), {"basis": bs, "col": colr, "solid": false})
		b.box("furn", c + up * (s * (h * 0.5 + 0.015)) + nn * 0.012, Vector3(w, 0.035, 0.028), {"basis": bs, "col": colr, "solid": false})

func bulb(b: MeshBuilder, p: Vector3) -> void:
	b.cyl("metal", p, p - Vector3(0, 0.42, 0), 0.004, 0.004, 5, {"col": Color(0.15, 0.14, 0.13)})
	b.cyl("metal", p - Vector3(0, 0.40, 0), p - Vector3(0, 0.47, 0), 0.018, 0.02, 8, {"col": Color(0.12, 0.11, 0.1)})
	b.lathe("enamel", p - Vector3(0, 0.62, 0), [Vector2(0.17, 0.0), Vector2(0.12, 0.09), Vector2(0.03, 0.17), Vector2(0.02, 0.2)], 16, Color(0.5, 0.6, 0.5))
	b.lathe("enamel", p - Vector3(0, 0.60, 0), [Vector2(0.001, 0), Vector2(0.028, 0.012), Vector2(0.03, 0.04), Vector2(0.015, 0.09)], 10, Color(0.35, 0.33, 0.28))

func pot(b: MeshBuilder, m: String, c: Vector3, r: float, h: float, colr := Color.WHITE) -> void:
	b.lathe(m, c, [Vector2(0.001, 0), Vector2(r * 0.6, 0), Vector2(r * 0.95, h * 0.35), Vector2(r, h * 0.6), Vector2(r * 0.78, h * 0.88), Vector2(r * 0.86, h), Vector2(r * 0.80, h), Vector2(r * 0.72, h * 0.86), Vector2(r * 0.8, h * 0.5)], 16, colr)

func _seni() -> void:
	var b := zone("seni", "house")
	var y := F0
	# лавка с вёдрами
	b.box("wood", Vector3(-4.68, y + 0.45, 1.95), Vector3(0.36, 0.05, 1.2), {"col": GREY, "bev": 0.012})
	for z in [1.5, 2.4]:
		b.box("wood", Vector3(-4.68, y + 0.21, z), Vector3(0.32, 0.43, 0.05), {"col": GREY})
	col(Vector3(-4.68, y + 0.25, 1.95), Vector3(0.36, 0.5, 1.2))
	for z in [1.68, 2.12]:
		b.lathe("metal", Vector3(-4.68, y + 0.475, z), [Vector2(0.001, 0.01), Vector2(0.10, 0.01), Vector2(0.145, 0.27), Vector2(0.152, 0.275), Vector2(0.14, 0.27), Vector2(0.10, 0.05), Vector2(0.001, 0.05)], 18, Color(1.3, 1.3, 1.35))
	# вешалка с одеждой — силуэт человека в темноте
	b.box("wood", Vector3(-1.30, y + 1.72, 2.6), Vector3(0.03, 0.12, 1.5), {"col": Color(1.1, 0.9, 0.7)})
	for i in 5:
		var z := 2.0 + i * 0.3
		b.cyl("metal", Vector3(-1.31, y + 1.70, z), Vector3(-1.40, y + 1.73, z), 0.007, 0.006, 6, {"col": IRON})
	for q in [[2.3, 1.18, Color(0.10, 0.11, 0.10), 0.27], [2.78, 1.0, Color(0.24, 0.17, 0.11), 0.24], [3.2, 0.75, Color(0.17, 0.08, 0.08), 0.2]]:
		var z0: float = q[0]; var ln: float = q[1]; var hw: float = q[3]
		b.grid("cloth", 24, 9, func(u: float, v: float):
			var a: float = u * PI
			var sh := hw * (0.35 + 0.65 * smoothstep(0.0, 0.18, v)) * (1.0 + 0.18 * v)
			var fold := 1.0 + 0.10 * sin(a * 9.0 + z0 * 5.0) * v
			return Vector3(-1.29 - sin(a) * 0.17 * fold * (0.35 + 0.65 * smoothstep(0.0, 0.15, v)), y + 1.72 - v * ln, z0 + cos(a) * sh * fold), Vector2(2.4, ln / 0.4), q[2], true)
	b.blob("cloth", Vector3(-1.42, y + 1.80, 2.3), Vector3(0.22, 0.14, 0.24), 1.0, Color(0.13, 0.12, 0.11), Basis(), 0.05)
	# сапоги, галоши
	for q in [[2.22, 0.0], [2.40, 0.15]]:
		var c := Vector3(-1.45, y, q[0])
		b.cyl("furn", c + Vector3(0, 0.03, 0), c + Vector3(0.0, 0.34, 0), 0.052, 0.068, 10, {"col": Color(0.22, 0.22, 0.25)})
		b.blob("furn", c + Vector3(-0.08, 0.045, 0), Vector3(0.28, 0.11, 0.10), 0.7, Color(0.22, 0.22, 0.25), Basis(Vector3.UP, q[1]))
	# кадка, веник, коса на стене
	b.cyl("wood", Vector3(-4.55, y, 3.45), Vector3(-4.55, y + 0.6, 3.45), 0.24, 0.27, 16, {"col": GREY, "solid": true})
	for h in [0.12, 0.47]:
		b.cyl("metal", Vector3(-4.55, y + h, 3.45), Vector3(-4.55, y + h + 0.035, 3.45), 0.257 + h * 0.03, 0.258 + h * 0.03, 16, {"col": Color(0.8, 0.6, 0.5)})
	b.cyl("wood", Vector3(-4.55, y + 0.6, 3.45), Vector3(-4.55, y + 0.62, 3.45), 0.29, 0.29, 16, {"cap": "endgrain", "col": GREY})
	col(Vector3(-4.55, y + 0.3, 3.45), Vector3(0.5, 0.6, 0.5))
	b.beam("wood", Vector3(-1.45, y, 3.70), Vector3(-1.32, y + 1.45, 3.82), 0.03, 0.03, {"col": GREY, "solid": false})
	for i in 22:
		var a := rng.randf() * TAU
		b.beam("wood", Vector3(-1.43, y + 0.36, 3.71), Vector3(-1.47 + cos(a) * 0.09, y + 0.01, 3.68 + sin(a) * 0.12), 0.006, 0.006, {"col": Color(1.3, 1.1, 0.7), "solid": false, "bev": 0.0})
	b.beam("wood", Vector3(-4.75, y + 1.9, 1.32), Vector3(-3.2, y + 1.80, 1.32), 0.03, 0.03, {"col": GREY, "solid": false})
	b.grid("metal", 14, 2, func(u: float, v: float): return Vector3(-3.2 - u * 0.62, y + 1.78 - sin(u * 2.4) * 0.12 - v * 0.055 * (1.0 - u), 1.31), Vector2(1, 0.2), IRON * 1.6)
	bulb(b, Vector3(-3.1, y + CEIL, 2.6))

func _kitchen() -> void:
	var b := zone("kitchen", "house")
	var y := F0
	# ---- русская печь ----
	var white := Color(1.0, 0.98, 0.94)
	b.box("brick", Vector3(-2.08, y + 0.06, -2.9), Vector3(1.62, 0.12, 2.02), {"uv": "wall"})
	for s in [-1, 1]:
		b.box("plaster", Vector3(-2.08 + s * 0.545, y + 0.72, -2.95), Vector3(0.51, 1.25, 1.9), {"uv": "wall", "bev": 0.035, "col": white})
	b.box("plaster", Vector3(-2.08, y + 0.36, -2.95), Vector3(0.6, 0.6, 1.9), {"uv": "wall", "bev": 0.01, "col": white})
	b.box("plaster", Vector3(-2.08, y + 1.215, -2.95), Vector3(0.6, 0.27, 1.9), {"uv": "wall", "bev": 0.01, "col": white})
	# арка устья
	for i in 7:
		var a0 := PI * i / 7.0
		var a := a0 + PI / 14.0
		b.box("brick", Vector3(-2.08 + cos(a) * 0.32, y + 0.82 + sin(a) * 0.27, -1.99), Vector3(0.142, 0.09, 0.05), {"basis": Basis(Vector3.BACK, a + PI / 2), "col": Color(0.8, 0.75, 0.72), "solid": false})
	b.box("soot", Vector3(-2.08, y + 0.88, -3.0), Vector3(0.62, 0.42, 0.04))
	for s in [-1, 1]:
		b.box("soot", Vector3(-2.08 + s * 0.285, y + 0.88, -2.5), Vector3(0.012, 0.4, 0.98))
	b.box("soot", Vector3(-2.08, y + 0.668, -2.5), Vector3(0.58, 0.012, 0.98))
	b.box("soot", Vector3(-2.08, y + 1.074, -2.5), Vector3(0.58, 0.012, 0.98))
	# шесток
	b.box("plaster", Vector3(-2.08, y + 0.62, -1.86), Vector3(1.5, 0.08, 0.36), {"uv": "wall", "bev": 0.02, "col": white * 0.9})
	b.box("plaster", Vector3(-2.08, y + 0.30, -1.90), Vector3(1.4, 0.58, 0.24), {"uv": "wall", "bev": 0.02, "col": white})
	b.box("soot", Vector3(-2.08, y + 0.22, -1.775), Vector3(0.42, 0.36, 0.01))
	b.box("metal", Vector3(-1.62, y + 0.24, -1.77), Vector3(0.24, 0.2, 0.02), {"col": IRON})
	# труба печи и лежанка
	b.box("plaster", Vector3(-1.85, y + 1.86, -2.25), Vector3(0.95, 1.18, 0.5), {"uv": "wall", "bev": 0.03, "col": white})
	b.box("metal", Vector3(-1.85, y + 1.75, -1.995), Vector3(0.17, 0.17, 0.02), {"col": IRON})
	b.blob("cloth", Vector3(-2.05, y + 1.39, -3.25), Vector3(1.45, 0.14, 1.15), 0.3, Color(0.35, 0.18, 0.14), Basis(), 0.05)
	b.blob("cloth", Vector3(-1.65, y + 1.50, -3.55), Vector3(0.55, 0.2, 0.42), 0.5, Color(0.62, 0.58, 0.5), Basis(Vector3.UP, 0.2), 0.03)
	b.blob("cloth", Vector3(-2.4, y + 1.48, -3.2), Vector3(0.7, 0.24, 0.6), 0.7, Color(0.20, 0.20, 0.22), Basis(Vector3.UP, 0.7), 0.13)
	col(Vector3(-2.08, y + 0.7, -2.85), Vector3(1.62, 1.4, 2.3))
	pot(b, "metal", Vector3(-2.18, y + 0.66, -1.95), 0.115, 0.2, Color(0.2, 0.19, 0.18))
	pot(b, "metal", Vector3(-1.62, y + 0.66, -1.86), 0.085, 0.15, Color(0.22, 0.2, 0.19))
	# ухват и кочерга
	b.beam("wood", Vector3(-2.98, y, -1.72), Vector3(-2.96, y + 1.5, -1.98), 0.028, 0.028, {"col": Color(1.2, 1, 0.8), "solid": false})
	for s in [-1, 1]:
		b.beam("metal", Vector3(-2.96, y + 1.5, -1.98), Vector3(-2.96 + s * 0.09, y + 1.60, -2.0), 0.012, 0.012, {"col": IRON, "solid": false})
		b.beam("metal", Vector3(-2.96 + s * 0.09, y + 1.60, -2.0), Vector3(-2.96 + s * 0.07, y + 1.73, -2.02), 0.012, 0.012, {"col": IRON, "solid": false})
	b.beam("metal", Vector3(-3.08, y, -1.66), Vector3(-3.0, y + 1.1, -1.9), 0.012, 0.012, {"col": IRON, "solid": false})
	# дрова у печи
	for i in 7:
		var r := rng.randf_range(0.04, 0.06)
		var zz := -1.55 + (i % 4) * 0.11
		b.cyl("birch", Vector3(-1.95 + rng.randf() * 0.05, y + 0.05 + (i / 4) * 0.10, zz), Vector3(-1.5, y + 0.05 + (i / 4) * 0.10, zz + 0.02), r, r, 7, {"along": false, "cap": "endgrain"})
	# стол у окна
	var t := Vector3(-4.5, y, -1.35)
	table(b, t, Vector3(0.75, 0.76, 1.25), Color(1.2, 1.1, 1.0))
	b.box("oilcloth", t + Vector3(0, 0.764, 0), Vector3(0.80, 0.006, 1.30), {"uv": "fit", "solid": false, "bev": 0.0})
	for s in [-1.0, 1.0]:
		b.grid("oilcloth", 20, 3, func(u: float, v: float): return t + Vector3((u - 0.5) * 0.8, 0.766 - v * 0.2, s * (0.65 + 0.015 * sin(u * 14.0) * v + 0.01 * v)), Vector2(1, 0.25))
	b.grid("oilcloth", 28, 3, func(u: float, v: float): return t + Vector3(0.40 + 0.018 * sin(u * 19.0) * v + 0.01 * v, 0.766 - v * 0.2, (0.5 - u) * 1.3), Vector2(1.5, 0.25))
	# керосиновая лампа
	var L := t + Vector3(-0.05, 0.768, 0.12)
	b.lathe("metal", L, [Vector2(0.001, 0), Vector2(0.075, 0), Vector2(0.078, 0.012), Vector2(0.03, 0.03), Vector2(0.025, 0.05), Vector2(0.066, 0.075), Vector2(0.07, 0.11), Vector2(0.045, 0.14), Vector2(0.028, 0.15), Vector2(0.032, 0.175), Vector2(0.001, 0.175)], 18, Color(1.5, 1.1, 0.6))
	b.lathe("glow_flame", L + Vector3(0, 0.178, 0), [Vector2(0.001, 0), Vector2(0.009, 0.012), Vector2(0.007, 0.028), Vector2(0.001, 0.052)], 8)
	b.lathe("glass", L + Vector3(0, 0.17, 0), [Vector2(0.03, 0), Vector2(0.048, 0.05), Vector2(0.04, 0.10), Vector2(0.024, 0.16), Vector2(0.022, 0.24)], 16)
	lamp = omni(L + Vector3(0, 0.23, 0), Color(1.0, 0.56, 0.22), 1.5, 7.0)
	# на столе
	b.lathe("enamel", t + Vector3(0.12, 0.768, -0.22), [Vector2(0.001, 0), Vector2(0.06, 0), Vector2(0.115, 0.025), Vector2(0.118, 0.028), Vector2(0.06, 0.008), Vector2(0.001, 0.008)], 20, Color(0.95, 0.92, 0.85))
	b.lathe("enamel", t + Vector3(0.17, 0.768, 0.05), [Vector2(0.001, 0), Vector2(0.036, 0), Vector2(0.04, 0.08), Vector2(0.037, 0.08), Vector2(0.033, 0.01), Vector2(0.001, 0.01)], 14, Color(0.6, 0.75, 0.85))
	b.blob("cloth", t + Vector3(-0.12, 0.81, -0.36), Vector3(0.24, 0.10, 0.14), 0.8, Color(0.28, 0.16, 0.08), Basis(Vector3.UP, 0.5), 0.04)
	b.beam("metal", t + Vector3(0.05, 0.775, -0.42), t + Vector3(0.24, 0.775, -0.36), 0.018, 0.003, {"col": Color(1.6, 1.6, 1.6), "solid": false})
	chair(b, Vector3(-3.72, y, -1.15), -PI / 2 + 0.35)
	b.box("furn", Vector3(-4.45, y + 0.44, -0.42), Vector3(0.32, 0.035, 0.32), {"col": Color(1.4, 1.3, 1.2)})
	for x in [-0.12, 0.12]:
		for z in [-0.12, 0.12]:
			b.box("furn", Vector3(-4.45 + x, y + 0.21, -0.42 + z), Vector3(0.035, 0.43, 0.035), {"col": Color(1.4, 1.3, 1.2), "solid": false})
	col(Vector3(-4.45, y + 0.23, -0.42), Vector3(0.32, 0.46, 0.32))
	# буфет
	_cupboard(b, Vector3(-4.15, y, 0.90), PI, 1.1, Color(1.9, 1.75, 1.45))
	# рукомойник, таз, полотенце
	var r := Vector3(-3.35 - 1.15, y, -3.66)
	b.box("paint", r + Vector3(0, 0.36, 0), Vector3(0.55, 0.72, 0.42), {"col": Color(1.9, 1.9, 1.8), "bev": 0.012})
	col(r + Vector3(0, 0.36, 0), Vector3(0.55, 0.72, 0.42))
	b.lathe("enamel", r + Vector3(0, 0.722, 0), [Vector2(0.001, 0), Vector2(0.12, 0), Vector2(0.20, 0.085), Vector2(0.21, 0.085), Vector2(0.12, 0.01), Vector2(0.001, 0.01)], 20)
	b.lathe("enamel", r + Vector3(0, 1.22, -0.14), [Vector2(0.001, -0.07), Vector2(0.012, -0.06), Vector2(0.014, 0), Vector2(0.085, 0.01), Vector2(0.095, 0.2), Vector2(0.06, 0.24), Vector2(0.001, 0.25)], 16, Color(0.75, 0.85, 0.9))
	b.box("wood", r + Vector3(0, 1.32, -0.25), Vector3(0.28, 0.42, 0.02), {"col": GREY})
	# полка с посудой
	b.box("wood", Vector3(-3.0 - 0.15, y + 1.62, -3.83), Vector3(0.62, 0.025, 0.2), {"col": Color(1.4, 1.2, 1.0)})
	for i in 3:
		pot(b, "enamel" if i != 1 else "metal", Vector3(-3.35 + i * 0.2, y + 1.633, -3.83), 0.07, 0.11 + 0.02 * i, Color(0.8, 0.75, 0.65))
	# ходики
	var ck := Vector3(-1.262, y + 1.62, -0.85)
	b.box("furn", ck + Vector3(-0.03, 0, 0), Vector3(0.07, 0.24, 0.18), {"col": Color(1.3, 1, 0.8), "solid": false})
	b.beam("furn", ck + Vector3(-0.04, 0.12, -0.12), ck + Vector3(-0.04, 0.21, 0.0), 0.02, 0.09, {"solid": false})
	b.beam("furn", ck + Vector3(-0.04, 0.12, 0.12), ck + Vector3(-0.04, 0.21, 0.0), 0.02, 0.09, {"solid": false})
	b.cyl("enamel", ck + Vector3(-0.064, 0.01, 0), ck + Vector3(-0.069, 0.01, 0), 0.075, 0.075, 20, {"cap": "enamel"})
	for q in [[0.9, 0.05, 0.008], [2.3, 0.062, 0.005]]:
		b.beam("soot", ck + Vector3(-0.072, 0.01, 0), ck + Vector3(-0.072, 0.01 + cos(q[0]) * q[1], sin(q[0]) * q[1]), q[2], 0.002, {"solid": false, "bev": 0.0})
	for q in [[0.04, 0.55], [-0.04, 0.38]]:
		b.beam("metal", ck + Vector3(-0.03, -0.12, q[0]), ck + Vector3(-0.03, -q[1], q[0]), 0.003, 0.003, {"solid": false, "bev": 0.0})
		b.blob("metal", ck + Vector3(-0.03, -q[1] - 0.05, q[0]), Vector3(0.035, 0.12, 0.035), 1.0, Color(0.5, 0.4, 0.3))
	var pb := MeshBuilder.new(5)
	pb.beam("metal", Vector3.ZERO, Vector3(0, -0.28, 0), 0.006, 0.002, {"col": Color(1.4, 1.1, 0.7), "solid": false, "bev": 0.0})
	pb.cyl("metal", Vector3(-0.004, -0.29, 0), Vector3(0.004, -0.29, 0), 0.03, 0.03, 14, {"cap": "metal", "col": Color(1.6, 1.2, 0.7)})
	pendulum = MeshInstance3D.new()
	pendulum.mesh = pb.build(func(m): return mat(m, "house"))
	pendulum.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # иначе тени ламп пересчитываются каждый кадр
	pendulum.position = ck + Vector3(-0.055, -0.10, 0)
	add_child(pendulum)
	# половик-дорожка
	b.box("cloth", Vector3(-3.1, y + 0.006, -0.1), Vector3(0.75, 0.012, 2.1), {"col": Color(0.42, 0.26, 0.2), "solid": false, "basis": Basis(Vector3.UP, 0.04)})
	for i in 9:
		b.box("cloth", Vector3(-3.1, y + 0.013, -1.05 + i * 0.235), Vector3(0.74, 0.003, 0.06), {"col": [Color(0.18, 0.2, 0.3), Color(0.5, 0.42, 0.25), Color(0.3, 0.1, 0.09)][i % 3], "solid": false, "bev": 0.0, "basis": Basis(Vector3.UP, 0.04)})
	bulb(b, Vector3(-3.2, y + CEIL, -0.9))
	curtains(1, -4.93, 1.0, -1.4, 0.9, 0.85, 1.2, b, Color(0.42, 0.40, 0.30), 0.18)
	curtains(0, -3.93, 1.0, -3.7, 0.9, 0.85, 1.2, b, Color(0.42, 0.40, 0.30), 0.18)

func _cupboard(b: MeshBuilder, c: Vector3, a: float, w: float, cc: Color) -> void:
	var bs := Basis(Vector3.UP, a)
	var P := func(x: float, y: float, z: float) -> Vector3: return c + bs * Vector3(x, y, z)
	var o := {"basis": bs, "col": cc}
	b.box("paint", P.call(0, 0.45, 0), Vector3(w, 0.86, 0.45), o)
	b.box("paint", P.call(0, 0.90, 0.01), Vector3(w + 0.05, 0.035, 0.5), o)
	for s in [-1, 1]:
		b.box("paint", P.call(s * (w * 0.5 - 0.015), 1.42, -0.09), Vector3(0.03, 0.95, 0.27), o)
		b.box("paint", P.call(s * w * 0.25, 0.42, 0.232), Vector3(w * 0.45, 0.66, 0.018), o)
		b.box("paint", P.call(s * w * 0.25, 0.42, 0.243), Vector3(w * 0.34, 0.5, 0.01), {"basis": bs, "col": cc * 0.85, "solid": false})
		b.cyl("metal", P.call(s * 0.05, 0.5, 0.24), P.call(s * 0.05, 0.5, 0.265), 0.012, 0.014, 8, {"col": Color(0.9, 0.7, 0.4)})
		b.quad("glass", P.call(s * w * 0.25, 1.42, 0.045), bs.x * w * 0.46, Vector3.UP * 0.88)
		for q in [-1, 1]:
			b.box("paint", P.call(s * w * 0.25 + q * w * 0.22, 1.42, 0.045), Vector3(0.035, 0.9, 0.02), {"basis": bs, "col": cc, "solid": false})
			b.box("paint", P.call(s * w * 0.25, 1.42 + q * 0.435, 0.045), Vector3(w * 0.44, 0.035, 0.02), {"basis": bs, "col": cc, "solid": false})
	b.box("paint", P.call(0, 1.42, -0.215), Vector3(w, 0.95, 0.02), {"basis": bs, "col": cc * 0.8})
	for y in [1.16, 1.5, 1.90]:
		b.box("paint", P.call(0, y, -0.09), Vector3(w - 0.03 + (0.09 if y > 1.8 else 0.0), 0.02 if y < 1.8 else 0.05, 0.26 if y < 1.8 else 0.33), o)
	for y in [0.92, 1.17, 1.51]:
		for i in 5:
			var x := (i - 2) * w * 0.18 + rng.randf_range(-0.02, 0.02)
			if rng.randf() < 0.45:
				var p: Vector3 = P.call(x, y + 0.075, -0.17)
				b.cyl("enamel", p, p + bs.z * 0.012, 0.07, 0.075, 16, {"cap": "enamel", "col": Color(0.95, 0.9, 0.85)})
			else:
				pot(b, "enamel", P.call(x, y, -0.09), rng.randf_range(0.032, 0.05), rng.randf_range(0.07, 0.13), [Color(0.9, 0.85, 0.75), Color(0.5, 0.65, 0.8), Color(0.7, 0.35, 0.3)][rng.randi() % 3])
	col(c + Vector3(0, 0.95, 0), Vector3(w, 1.9, 0.46), bs)

func _hall() -> void:
	var b := zone("hall", "house")
	var y := F0
	b.box("carpet", Vector3(2.0, y + 0.006, 1.75), Vector3(2.9, 0.012, 1.9), {"uv": "fit", "solid": false, "bev": 0.0, "basis": Basis(Vector3.UP, 0.03)})
	# ковёр на стене над диваном
	b.grid("carpet", 30, 8, func(u: float, v: float): return Vector3(0.05 + u * 2.35, y + 2.12 - v * 1.35 - 0.02 * sin(u * PI * 4.0) * (1.0 - v), -0.725 + 0.008 * sin(u * 22.0)), Vector2.ONE)
	_sofa(b, Vector3(1.22, y, -0.26))
	# круглый стол с кружевной скатертью
	var t := Vector3(2.15, y, 1.85)
	b.lathe("furn", t, [Vector2(0.001, 0.0), Vector2(0.05, 0.0), Vector2(0.06, 0.12), Vector2(0.04, 0.2), Vector2(0.055, 0.4), Vector2(0.045, 0.7), Vector2(0.2, 0.72)], 12)
	for i in 3:
		var a := TAU * i / 3 + 0.4
		b.beam("furn", t + Vector3(0, 0.16, 0), t + Vector3(cos(a) * 0.38, 0.03, sin(a) * 0.38), 0.05, 0.06, {"solid": false})
	b.cyl("furn", t + Vector3(0, 0.72, 0), t + Vector3(0, 0.75, 0), 0.52, 0.52, 28, {"cap": "furn", "solid": true})
	b.cyl("cloth", t + Vector3(0, 0.751, 0), t + Vector3(0, 0.758, 0), 0.53, 0.525, 40, {"cap": "cloth", "col": Color(0.72, 0.68, 0.58)})
	b.grid("cloth", 90, 5, func(u: float, v: float):
		var a: float = u * TAU
		var r := 0.528 + v * (0.035 + 0.028 * sin(a * 13.0) + 0.012 * sin(a * 7.0))
		return t + Vector3(cos(a) * r, 0.75 - v * (0.26 + 0.02 * sin(a * 4.0)), sin(a) * r), Vector2(9, 0.8), Color(0.72, 0.68, 0.58), true)
	col(t + Vector3(0, 0.38, 0), Vector3(0.85, 0.76, 0.85))
	# ваза с сухими цветами, фотография, чашка
	b.lathe("enamel", t + Vector3(0.05, 0.76, -0.05), [Vector2(0.001, 0), Vector2(0.045, 0), Vector2(0.065, 0.07), Vector2(0.03, 0.16), Vector2(0.04, 0.2), Vector2(0.034, 0.2), Vector2(0.025, 0.16)], 16, Color(0.28, 0.35, 0.42))
	for i in 11:
		var a := rng.randf() * TAU
		var e := t + Vector3(0.05 + cos(a) * rng.randf_range(0.05, 0.2), 0.76 + rng.randf_range(0.34, 0.52), -0.05 + sin(a) * rng.randf_range(0.05, 0.2))
		b.beam("wood", t + Vector3(0.05, 0.93, -0.05), e, 0.004, 0.004, {"solid": false, "bev": 0.0, "col": Color(0.6, 0.55, 0.35)})
		b.blob("cloth", e, Vector3(0.045, 0.03, 0.045), 1.0, Color(0.23, 0.13, 0.10), Basis(), 0.4, 8)
	b.lathe("enamel", t + Vector3(-0.25, 0.76, 0.15), [Vector2(0.001, 0), Vector2(0.03, 0), Vector2(0.045, 0.055), Vector2(0.042, 0.055), Vector2(0.026, 0.008), Vector2(0.001, 0.008)], 14)
	chair(b, t + Vector3(-0.78, 0, 0.1), PI / 2 + 0.1)
	chair(b, t + Vector3(0.25, 0, 0.85), PI + 0.35)
	# бабушкино кресло — развёрнуто к окну, спиной к двери
	_armchair(b, Vector3(3.75, y, 2.75), 0.62)
	# комод с телевизором
	b.box("furn", Vector3(2.05, y + 0.34, 3.66), Vector3(1.0, 0.6, 0.46), {"col": Color(1.3, 1.2, 1.1), "bev": 0.012})
	for s in [-1, 1]:
		b.box("furn", Vector3(2.05 + s * 0.24, y + 0.34, 3.425), Vector3(0.45, 0.5, 0.02), {"col": Color(1.5, 1.35, 1.2)})
		b.beam("furn", Vector3(2.05 + s * 0.42, y, 3.66), Vector3(2.05 + s * 0.42, y + 0.06, 3.66), 0.05, 0.3)
	col(Vector3(2.05, y + 0.5, 3.66), Vector3(1.0, 1.0, 0.46))
	var tv := Vector3(2.0, y + 0.64, 3.68)
	b.box("furn", tv + Vector3(0, 0.27, 0), Vector3(0.68, 0.5, 0.38), {"col": Color(1.7, 1.4, 1.1), "bev": 0.02})
	b.box("soot", tv + Vector3(-0.07, 0.275, -0.186), Vector3(0.48, 0.42, 0.02), {"bev": 0.008})
	b.blob("glow_tv", tv + Vector3(-0.07, 0.275, -0.19), Vector3(0.43, 0.36, 0.05), 0.35, Color.WHITE)
	b.box("metal", tv + Vector3(0.255, 0.275, -0.19), Vector3(0.12, 0.42, 0.015), {"col": Color(0.6, 0.55, 0.5)})
	for i in 2:
		b.cyl("enamel", tv + Vector3(0.255, 0.4 - i * 0.09, -0.19), tv + Vector3(0.255, 0.4 - i * 0.09, -0.22), 0.028, 0.024, 12, {"cap": "enamel", "col": Color(0.2, 0.18, 0.16)})
	for s in [-1, 1]:
		b.beam("metal", tv + Vector3(0, 0.52, 0.02), tv + Vector3(s * 0.28, 0.98, 0.05), 0.005, 0.005, {"solid": false, "bev": 0.0, "col": Color(1.4, 1.4, 1.4)})
	b.grid("lace", 16, 8, func(u: float, v: float): return tv + Vector3((u - 0.5) * 0.52, 0.527 - 0.16 * smoothstep(0.62, 1.0, v) * v, 0.16 - minf(v, 0.66) * 0.53 - 0.012 * v), Vector2(1, 1), Color(1, 1, 1, 0))
	# сервант у восточной стены
	_cupboard(b, Vector3(4.69, y, 0.02), -PI / 2, 1.2, Color(1.0, 0.9, 0.8))
	# шкаф
	var w := Vector3(-0.83, y, 3.0)
	b.box("furn", w + Vector3(0, 1.0, 0), Vector3(0.55, 1.95, 1.25), {"col": Color(1.1, 1, 0.95), "bev": 0.012})
	b.box("furn", w + Vector3(0.01, 2.0, 0), Vector3(0.62, 0.06, 1.33), {"col": Color(1.2, 1.1, 1.0), "bev": 0.015})
	b.box("soot", w + Vector3(0.272, 1.0, 0.05), Vector3(0.01, 1.75, 1.0))   # щель приоткрытой дверцы
	var da := Basis(Vector3.UP, 0.22)
	b.box("furn", w + Vector3(0.29, 1.0, -0.305), Vector3(0.022, 1.78, 0.59), {"col": Color(1.35, 1.2, 1.1)})
	b.box("furn", w + Vector3(0.285, 1.0, 0.6) + da * Vector3(0, 0, -0.295), Vector3(0.022, 1.78, 0.59), {"basis": da, "col": Color(1.35, 1.2, 1.1)})
	b.cyl("metal", w + Vector3(0.30, 1.0, -0.05), w + Vector3(0.33, 1.0, -0.05), 0.012, 0.014, 8, {"col": Color(1, 0.8, 0.5)})
	col(w + Vector3(0.02, 1.0, 0), Vector3(0.6, 2.0, 1.25))
	b.box("furn", w + Vector3(0.0, 2.15, 0.1), Vector3(0.42, 0.22, 0.62), {"col": Color(0.9, 0.65, 0.5), "bev": 0.02})
	# портреты
	var ph := [[Vector3(-1.13, y + 1.62, 1.35), Vector3.RIGHT, 0.44, 0.56, Rect2(0.054, 0.0, 0.393, 0.5), 0.0], [Vector3(-1.13, y + 1.58, 1.95), Vector3.RIGHT, 0.44, 0.56, Rect2(0.554, 0, 0.393, 0.5), -0.03],
		[Vector3(-0.55, y + 1.65, -0.73), Vector3.BACK, 0.62, 0.52, Rect2(0, 0.55, 0.5, 0.42), 0.03], [Vector3(2.85, y + 1.62, -0.73), Vector3.BACK, 0.60, 0.53, Rect2(0.5, 0.545, 0.5, 0.44), 0.0]]
	for q in ph:
		frame(b, "photos", q[0], q[1], q[2], q[3], q[4], q[5], Color(0.8, 0.7, 0.6))
	# красный угол
	var ic := Vector3(4.72, y + 1.78, 3.72)
	var nn := Vector3(-1, 0, -1).normalized()
	b.box("furn", ic + Vector3(0.02, -0.02, 0.02), Vector3(0.62, 0.025, 0.24), {"basis": Basis(Vector3.UP, 0.7854), "solid": false, "col": Color(1.2, 1, 0.8)})
	frame(b, "icon", ic + Vector3(0, 0.24, 0) + nn * -0.03, (nn + Vector3(0, -0.12, 0)).normalized(), 0.32, 0.4, Rect2(0, 0, 1, 1), 0.0, Color(1.5, 1.2, 0.7))
	for s in [-1.0, 1.0]:
		var rt: Vector3 = Vector3(1, 0, -1).normalized() * s
		b.grid("cloth", 10, 8, func(u: float, v: float): return ic + rt * (0.24 + u * 0.15 + 0.02 * v) + nn * (0.03 + 0.012 * sin(u * 15.0)) + Vector3.UP * (0.55 - v * 0.95), Vector2(0.5, 2.2), Color(0.78, 0.74, 0.66))
		b.grid("cloth", 10, 1, func(u: float, v: float): return ic + rt * (0.258 + u * 0.15) + nn * (0.036 + 0.012 * sin(u * 15.0)) + Vector3.UP * (-0.24 - v * 0.1), Vector2(0.5, 0.25), Color(0.45, 0.06, 0.05))
	var lp := ic + nn * 0.22 + Vector3(0, 0.02, 0)
	b.lathe("metal", lp, [Vector2(0.001, -0.05), Vector2(0.02, -0.035), Vector2(0.034, 0.0), Vector2(0.036, 0.03), Vector2(0.032, 0.03), Vector2(0.028, 0.0)], 14, Color(1.6, 1.1, 0.5))
	b.lathe("glow_icon", lp + Vector3(0, 0.022, 0), [Vector2(0.001, 0), Vector2(0.006, 0.008), Vector2(0.001, 0.034)], 8)
	for i in 3:
		var a := TAU * i / 3
		b.beam("metal", lp + Vector3(cos(a) * 0.034, 0.03, sin(a) * 0.034), lp + Vector3(0, 0.40, 0), 0.0025, 0.0025, {"solid": false, "bev": 0.0, "col": Color(1.4, 1, 0.5)})
	icon_l = omni(lp + Vector3(0, 0.07, 0), Color(1.0, 0.44, 0.17), 0.55, 3.4)
	bulb(b, Vector3(2.1, y + CEIL, 1.1))
	curtains(0, 3.93, -1.0, 0.8, 0.9, 0.85, 1.2, b, Color(0.34, 0.16, 0.12))
	curtains(0, 3.93, -1.0, 3.3, 0.9, 0.85, 1.2, b, Color(0.34, 0.16, 0.12))
	curtains(1, 4.93, -1.0, 1.6, 0.9, 0.85, 1.2, b, Color(0.34, 0.16, 0.12), 0.2)
	# занавеска в проёме спальни
	b.grid("cloth", 40, 8, func(u: float, v: float): return Vector3(3.27 + u * (0.42 + 0.05 * v), y + 1.96 - v * 1.88, -0.70 + sin(u * 26.0) * (0.03 + 0.02 * v)), Vector2(3, 4.6), Color(0.30, 0.27, 0.19))

func _sofa(b: MeshBuilder, c: Vector3) -> void:
	var cl := Color(0.24, 0.21, 0.13)
	b.box("furn", c + Vector3(0, 0.14, 0), Vector3(1.95, 0.14, 0.78), {"col": Color(1, 0.9, 0.8)})
	for x in [-0.9, 0.9]:
		for z in [-0.32, 0.32]:
			b.box("furn", c + Vector3(x, 0.04, z), Vector3(0.06, 0.09, 0.06))
	for s in [-1, 1]:
		b.blob("cloth", c + Vector3(s * 0.45, 0.33, 0.06), Vector3(0.95, 0.27, 0.80), 0.3, cl * rng.randf_range(0.9, 1.1), Basis(), 0.02, 20)
		b.blob("cloth", c + Vector3(s * 0.45, 0.66, -0.28), Vector3(0.95, 0.62, 0.26), 0.4, cl, Basis(Vector3.RIGHT, -0.12), 0.03, 20)
		b.blob("cloth", c + Vector3(s * 1.0, 0.42, 0.02), Vector3(0.22, 0.52, 0.86), 0.45, cl * 0.9, Basis(), 0.02, 18)
	b.blob("cloth", c + Vector3(-0.68, 0.56, -0.02), Vector3(0.42, 0.40, 0.17), 0.45, Color(0.42, 0.12, 0.10), Basis(Vector3.RIGHT, -0.4).rotated(Vector3.UP, 0.4), 0.03)
	# скомканный плед
	b.grid("cloth", 22, 14, func(u: float, v: float): return c + Vector3(0.25 + u * 0.62, 0.475 + 0.025 * sin(u * 13.0 + v * 5.0) + 0.02 * sin(v * 17.0) - smoothstep(0.62, 0.78, v) * (v - 0.62) * 1.05, -0.1 + minf(v, 0.70) * 0.86 + 0.01 * sin(u * 20.0)), Vector2(1.6, 2.2), Color(0.30, 0.25, 0.27), false)
	col(c + Vector3(0, 0.4, 0), Vector3(2.1, 0.8, 0.8))

func _armchair(b: MeshBuilder, c: Vector3, a: float) -> void:
	var bs := Basis(Vector3.UP, a)
	var P := func(x: float, y: float, z: float) -> Vector3: return c + bs * Vector3(x, y, z)
	var cl := Color(0.24, 0.13, 0.10)
	b.blob("cloth", P.call(0, 0.34, 0.03), Vector3(0.62, 0.26, 0.62), 0.35, cl, bs, 0.03, 18)
	b.blob("cloth", P.call(0, 0.78, -0.30), Vector3(0.66, 0.92, 0.2), 0.45, cl, bs * Basis(Vector3.RIGHT, -0.14), 0.025, 18)
	for s in [-1, 1]:
		b.box("furn", P.call(s * 0.36, 0.60, 0.0), Vector3(0.07, 0.04, 0.62), {"basis": bs, "bev": 0.014, "solid": false})
		b.beam("furn", P.call(s * 0.36, 0, 0.28), P.call(s * 0.36, 0.6, 0.26), 0.05, 0.05, {"solid": false})
		b.beam("furn", P.call(s * 0.36, 0, -0.36), P.call(s * 0.36, 0.62, -0.28), 0.05, 0.05, {"solid": false})
	b.box("furn", P.call(0, 0.2, 0), Vector3(0.7, 0.06, 0.6), {"basis": bs})
	# пуховый платок на спинке
	var bk := bs * Basis(Vector3.RIGHT, -0.14)
	b.grid("cloth", 26, 24, func(u: float, v: float):
		var s := v * 2.0 - 1.0
		var k := clampf(s / 0.24, -1.0, 1.0)              # перегиб через верх спинки
		var dn := maxf(absf(s) - 0.24, 0.0) * 0.60 * (1.0 - 0.5 * absf(u - 0.5))
		var y := 0.492 - 0.05 * k * k - dn + 0.008 * sin(u * 9.0)
		var z := (0.126 + 0.008 * sin(u * 23.0 + s * 3.0) * smoothstep(0.2, 0.6, absf(s))) * sin(k * PI * 0.5)
		return P.call(0, 0.78, -0.30) + bk * Vector3((u - 0.5) * 0.72 * (1.0 + 0.05 * sin(v * 9.0)), y, z), Vector2(1.8, 2.6), Color(0.33, 0.32, 0.31))
	b.solids.append([Transform3D(bs, P.call(0, 0.5, -0.1)), Vector3(0.66, 0.9, 0.5)])
	col(c + Vector3(0, 0.5, 0), Vector3(0.75, 1.0, 0.7), bs)

func _bedroom() -> void:
	var b := zone("bedroom", "house")
	var y := F0
	# железная кровать
	var c := Vector3(-0.05, y, -3.42)
	var ir := Color(0.75, 0.75, 0.78)
	for s in [-1, 1]:
		var hh := 1.12 if s < 0 else 0.88
		for z in [-0.42, 0.42]:
			b.cyl("metal", c + Vector3(s * 0.98, 0, z), c + Vector3(s * 0.98, hh, z), 0.019, 0.019, 9, {"col": ir})
			b.blob("metal", c + Vector3(s * 0.98, hh + 0.03, z), Vector3(0.065, 0.065, 0.065), 1.0, Color(1.7, 1.3, 0.7), Basis(), 0.0, 10)
		b.cyl("metal", c + Vector3(s * 0.98, hh - 0.06, -0.42), c + Vector3(s * 0.98, hh - 0.06, 0.42), 0.013, 0.013, 8, {"col": ir})
		b.cyl("metal", c + Vector3(s * 0.98, 0.42, -0.42), c + Vector3(s * 0.98, 0.42, 0.42), 0.013, 0.013, 8, {"col": ir})
		for i in 6:
			var z := -0.30 + i * 0.12
			b.cyl("metal", c + Vector3(s * 0.98, 0.42, z), c + Vector3(s * 0.98, hh - 0.06, z), 0.006, 0.006, 6, {"col": ir})
	b.blob("cloth", c + Vector3(0, 0.46, 0), Vector3(1.94, 0.26, 0.92), 0.25, Color(0.5, 0.46, 0.38), Basis(), 0.01, 24)
	# одеяло: под ним будто кто-то лежал
	b.grid("cloth", 40, 26, func(u: float, v: float):
		var x := -0.42 + u * 1.38
		var s: float = v * 2.0 - 1.0
		var hz := 0.47
		var sd := clampf((absf(s) - 0.72) / 0.28, 0, 1)
		var by := 0.605 + 0.09 * exp(-pow((s + 0.05) / 0.34, 2.0)) * (1.0 - 0.35 * u) + 0.012 * sin(x * 21.0 + s * 9.0) + 0.012 * sin(s * 17.0 - x * 8.0)
		return c + Vector3(x, by - sd * 0.30, signf(s) * minf(absf(s) / 0.72, 1.0) * hz + sd * 0.025 * sin(x * 16.0)), Vector2(3.6, 3.4), Color(0.32, 0.13, 0.12), false)
	b.grid("cloth", 8, 26, func(u: float, v: float):
		var s: float = v * 2.0 - 1.0
		var sd := clampf((absf(s) - 0.72) / 0.28, 0, 1)
		return c + Vector3(-0.50 + u * 0.24, 0.632 + 0.09 * exp(-pow((s + 0.05) / 0.34, 2.0)) + 0.01 * sin(s * 15.0) + 0.02 * sin(u * PI) - sd * 0.26, signf(s) * minf(absf(s) / 0.72, 1.0) * 0.485), Vector2(0.7, 3.4), Color(0.70, 0.67, 0.60), false)
	for q in [[Vector3(-0.74, 0.68, 0.0), Vector3(0.44, 0.20, 0.74), 0.25], [Vector3(-0.79, 0.84, 0.02), Vector3(0.38, 0.17, 0.6), 0.32], [Vector3(-0.81, 0.98, 0.0), Vector3(0.32, 0.14, 0.44), 0.38]]:
		b.blob("cloth", c + q[0], q[1], 0.45, Color(0.72, 0.69, 0.62), Basis(Vector3.BACK, q[2]), 0.035, 18)
	col(c + Vector3(0, 0.4, 0), Vector3(2.0, 0.8, 0.95))
	# ночной горшок/тазик под кроватью, тапочки
	b.lathe("enamel", c + Vector3(0.4, 0, 0.1), [Vector2(0.001, 0), Vector2(0.10, 0), Vector2(0.14, 0.14), Vector2(0.155, 0.145), Vector2(0.13, 0.13), Vector2(0.09, 0.01), Vector2(0.001, 0.01)], 18)
	for z in [0.0, 0.14]:
		b.blob("cloth", c + Vector3(-0.1 + z, 0.03, 0.78 + z * 0.3), Vector3(0.10, 0.06, 0.25), 0.7, Color(0.25, 0.14, 0.12), Basis(Vector3.UP, 0.15 + z), 0.05)
	# тумбочка со свечным огарком и очками
	var n := Vector3(1.22 - 0.02, y, -3.70)
	b.box("furn", n + Vector3(0, 0.3, 0), Vector3(0.4, 0.58, 0.38), {"col": Color(1.2, 1.1, 1), "bev": 0.01})
	b.box("furn", n + Vector3(0, 0.44, 0.195), Vector3(0.34, 0.16, 0.012), {"col": Color(1.5, 1.3, 1.1), "solid": false})
	col(n + Vector3(0, 0.3, 0), Vector3(0.4, 0.6, 0.38))
	b.lathe("enamel", n + Vector3(-0.05, 0.592, 0.02), [Vector2(0.001, 0), Vector2(0.05, 0), Vector2(0.06, 0.012), Vector2(0.02, 0.012), Vector2(0.018, 0.045), Vector2(0.001, 0.05)], 14, Color(0.85, 0.8, 0.6))
	# комод и зеркало, занавешенное чёрным
	var d := Vector3(4.68, y, -2.4 + 1.02)
	b.box("furn", d + Vector3(0, 0.42, 0), Vector3(0.46, 0.8, 0.95), {"col": Color(1.2, 1.1, 1), "bev": 0.01})
	for i in 3:
		b.box("furn", d + Vector3(-0.235, 0.17 + i * 0.25, 0), Vector3(0.018, 0.22, 0.88), {"col": Color(1.5, 1.35, 1.2), "solid": false})
		for s in [-1, 1]:
			b.cyl("metal", d + Vector3(-0.24, 0.17 + i * 0.25, s * 0.24), d + Vector3(-0.27, 0.17 + i * 0.25, s * 0.24), 0.013, 0.016, 8, {"col": Color(1.1, 0.9, 0.5)})
	col(d + Vector3(0, 0.42, 0), Vector3(0.48, 0.84, 0.95))
	b.box("furn", d + Vector3(0.10, 1.32, 0), Vector3(0.05, 0.95, 0.64), {"col": Color(1.2, 1, 0.9), "bev": 0.015})
	b.grid("cloth", 44, 16, func(u: float, v: float):
		var s: float = u * 2.0 - 1.0
		var side := smoothstep(0.82, 1.0, absf(s))
		var top := smoothstep(0.0, 0.08, v)
		return d + Vector3(0.13 - 0.085 * top * (1.0 - 0.9 * side) - 0.018 * sin(u * 34.0 + sin(v * 4.0)) * v * (1.0 - side), 1.81 - 0.02 * s * s - v * (0.94 + 0.05 * sin(u * 8.0)), s * (0.345 + 0.03 * v)), Vector2(2, 2.4), Color(0.035, 0.034, 0.038), true)
	# сундук
	var t := Vector3(3.2 - 0.6, y, -1.15)
	b.box("plank", t + Vector3(0, 0.22, 0), Vector3(1.0, 0.42, 0.5), {"col": Color(0.8, 0.55, 0.4), "bev": 0.012})
	b.box("plank", t + Vector3(0, 0.47, 0), Vector3(1.04, 0.07, 0.54), {"col": Color(0.85, 0.58, 0.42), "bev": 0.02})
	for x in [-0.36, 0.36]:
		b.box("metal", t + Vector3(x, 0.245, 0), Vector3(0.05, 0.50, 0.555), {"col": Color(0.7, 0.6, 0.5), "bev": 0.01, "solid": false})
	b.box("metal", t + Vector3(0, 0.40, -0.265), Vector3(0.09, 0.12, 0.02), {"col": Color(0.7, 0.6, 0.5), "solid": false})
	col(t + Vector3(0, 0.25, 0), Vector3(1.04, 0.5, 0.54))
	# половик, портрет над кроватью
	b.box("cloth", Vector3(1.6, y + 0.006, -2.35), Vector3(2.6, 0.012, 0.75), {"col": Color(0.32, 0.27, 0.24), "solid": false, "basis": Basis(Vector3.UP, -0.03)})
	for i in 10:
		b.box("cloth", Vector3(0.45 + i * 0.255, y + 0.013, -2.35 - 0.0), Vector3(0.07, 0.003, 0.73), {"col": [Color(0.4, 0.12, 0.1), Color(0.16, 0.2, 0.22), Color(0.5, 0.42, 0.28)][i % 3], "solid": false, "bev": 0.0})
	frame(b, "photos", Vector3(-1.13, y + 1.72, -3.3), Vector3.RIGHT, 0.42, 0.54, Rect2(0.055, 0, 0.389, 0.5), 0.06, Color(0.5, 0.45, 0.4))
	chair(b, Vector3(3.6, y, -3.45), -0.5)
	b.grid("cloth", 20, 10, func(u: float, v: float): return Vector3(3.6, y, -3.45) + Basis(Vector3.UP, -0.5) * Vector3((u - 0.5) * 0.44, 0.97 - 0.48 * absf(v * 2.0 - 1.0) + 0.01 * sin(u * 20.0), -0.235 + (v - 0.5) * 0.07 + 0.012 * sin(u * 19.0)), Vector2(1.2, 2.4), Color(0.22, 0.24, 0.30))
	bulb(b, Vector3(2.0, y + CEIL, -2.1))
	curtains(0, -3.93, 1.0, 1.8, 0.9, 0.85, 1.2, b, Color(0.28, 0.25, 0.17), 0.12)
	curtains(1, 4.93, -1.0, -2.4, 0.9, 0.85, 1.2, b, Color(0.28, 0.25, 0.17), 0.3)

# ---------------- баня ----------------
func _banya() -> void:
	var b := zone("banya_ext", "banya")
	var i := zone("banya_int", "banya")
	var h := 2.05
	var y := BF
	var x0 := 10.0; var x1 := 15.0; var z0 := -5.0; var z1 := -1.4
	var ds := [10.95, 0.78, 0.0, 1.72]
	var ws := [13.7, 0.5, 0.95, 0.42]
	var wp := [-3.4, 0.36, 1.0, 0.36]
	for q in [[0, z1, x0, x1, [ds, ws], false], [0, z0, x0, x1, [], false], [1, x0, z0, z1, [wp], true], [1, x1, z0, z1, [], true]]:
		log_wall(b, "log", q[0], q[1], q[2], q[3], 0.12, y + h + 0.12, 0.12, q[4], q[5], y)
		# тонкая тёмная сердцевина закрывает щели между брёвнами
		panel(i, "logwarm", q[0], q[1], q[2], q[3], y - 0.3, h + 0.35, 0.075, [[q[4][0][0], q[4][0][1], q[4][0][2] + (0.0 if q[4][0][2] == 0.0 else 0.3), q[4][0][3] + (0.3 if q[4][0][2] == 0.0 else 0.0)]] + ([[ws[0], ws[1], ws[2] + 0.3, ws[3]]] if q[4].size() > 1 else []) if q[4].size() > 0 else [], Color(0.4, 0.35, 0.3))
	# перегородка
	var dp := [-2.15, 0.72, 0.0, 1.68]
	log_wall(i, "logwarm", 1, 12.0, z0 + 0.28, z1 - 0.28, 0.25, y + h, 0.085, [dp], false, y)
	panel(i, "logwarm", 1, 12.0, z0, z1, y, h, 0.075, [dp], Color(0.4, 0.35, 0.3))
	i.box("floor", Vector3(12.5, y - 0.04, -3.2), Vector3(4.95, 0.08, 3.55), {"bev": 0.0, "noff": true, "col": Color(0.62, 0.66, 0.68)})
	col(Vector3(12.5, y - 0.15, -3.2), Vector3(5.2, 0.3, 3.8))
	i.box("ceil", Vector3(12.5, y + h + 0.04, -3.2), Vector3(5, 0.08, 3.6), {"bev": 0.0, "noff": true, "col": Color(0.62, 0.52, 0.42)})
	i.box("wood", Vector3(12.5, y + h - 0.06, -3.6), Vector3(4.9, 0.13, 0.16), {"col": Color(0.6, 0.5, 0.4), "bev": 0.015})
	_roof(b, 12.5, -3.2, 2.5, 1.8, y + h + 0.16, 1.45, 0.4, 0.45, false)
	door_frame(b, 0, z1, ds[0], ds[1], ds[3], y, 0.28, GREY * 0.9)
	door_frame(i, 1, 12.0, dp[0], dp[1], dp[3], y, 0.2, GREY * 0.9)
	door_leaf(b, Vector3(ds[0] + 0.38, y + 0.02, z1 + 0.15), 0.75, 1.68, -0.95, Color(0.85, 0.8, 0.72))
	door_leaf(i, Vector3(12.13, y + 0.02, -1.80), 0.68, 1.64, -0.22, Color(0.8, 0.65, 0.5))
	# окошко
	b.quad("glass", Vector3(ws[0], y + ws[2] + ws[3] * 0.5, z1), Vector3.RIGHT * ws[1], Vector3.UP * ws[3])
	b.quad("glass", Vector3(x0, y + wp[2] + wp[3] * 0.5, wp[0]), Vector3.BACK * wp[1], Vector3.UP * wp[3])
	for s in [-1, 1]:
		b.box("wood", Vector3(ws[0] + s * ws[1] * 0.5, y + ws[2] + ws[3] * 0.5, z1), Vector3(0.05, ws[3] + 0.08, 0.3), {"col": GREY, "solid": false})
		b.box("wood", Vector3(ws[0], y + ws[2] + ws[3] * 0.5 + s * ws[3] * 0.5, z1), Vector3(ws[1] + 0.05, 0.05, 0.3), {"col": GREY, "solid": false})
		b.box("wood", Vector3(x0, y + wp[2] + wp[3] * 0.5, wp[0] + s * wp[1] * 0.5), Vector3(0.3, wp[3] + 0.08, 0.05), {"col": GREY, "solid": false})
		b.box("wood", Vector3(x0, y + wp[2] + wp[3] * 0.5 + s * wp[3] * 0.5, wp[0]), Vector3(0.3, 0.05, wp[1] + 0.05), {"col": GREY, "solid": false})
	b.box("wood", Vector3(ws[0], y + ws[2] + ws[3] * 0.5, z1), Vector3(0.025, ws[3], 0.03), {"col": GREY, "solid": false})
	# ступени
	b.box("log", Vector3(ds[0], 0.17, z1 + 0.42), Vector3(1.0, 0.06, 0.42), {"col": GREY, "bev": 0.012})
	for x in [-0.4, 0.4]:
		b.cyl("bark", Vector3(ds[0] + x, 0.06, z1 + 0.24), Vector3(ds[0] + x, 0.06, z1 + 0.62), 0.08, 0.08, 8, {"cap": "endgrain"})
	col(Vector3(ds[0], -0.075, z1 + 0.68), Vector3(1.0, 0.3, 1.5), Basis(Vector3.RIGHT, 0.36))
	# предбанник: лавка, крючки, простыня, веники
	i.box("log", Vector3(10.36, y + 0.44, -3.75), Vector3(0.4, 0.05, 1.9), {"col": Color(1.1, 0.95, 0.75), "bev": 0.012})
	for z in [-4.5, -3.0]:
		i.box("wood", Vector3(10.36, y + 0.21, z), Vector3(0.34, 0.42, 0.05), {"col": GREY})
	col(Vector3(10.36, y + 0.23, -3.75), Vector3(0.4, 0.46, 1.9))
	for k in 5:
		var v := Vector3(10.5 + k * 0.3, y + 1.82, -4.72)
		i.cyl("wood", v, v - Vector3(0, 0.16, 0), 0.013, 0.02, 7)
		for q in 34:
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.02, 0.13)
			var e := v + Vector3(cos(a) * r, -rng.randf_range(0.36, 0.58), sin(a) * r * 0.6)
			i.beam("wood", v - Vector3(0, 0.12, 0), e, 0.004, 0.004, {"solid": false, "bev": 0.0, "col": Color(0.6, 0.5, 0.35)})
			i.box("cloth", e.lerp(v, rng.randf() * 0.45), Vector3(0.045, 0.055, 0.002), {"solid": false, "bev": 0.0, "basis": Basis.from_euler(Vector3(rng.randf() * 3, rng.randf() * 6, rng.randf() * 3)), "col": Color(0.15, 0.17, 0.07) * rng.randf_range(0.7, 1.3)})
	i.grid("cloth", 26, 10, func(u: float, v: float): return Vector3(10.17 + 0.03 * sin(u * 24.0) * (0.3 + v), y + 1.65 - v * 1.05 - 0.10 * sin(u * PI), -3.05 + u * 0.7 * (1.0 - 0.15 * v) - 0.35), Vector2(2, 2.6), Color(0.62, 0.59, 0.52), true)
	# парная: печь-каменка
	var s := Vector3(12.72, y, -4.25)
	i.box("brick", s + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 1.0), {"uv": "wall", "bev": 0.01, "col": Color(0.75, 0.68, 0.65)})
	i.box("metal", s + Vector3(0, 1.02, 0), Vector3(0.92, 0.04, 0.92), {"col": IRON})
	for k in 42:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.36
		var sz := rng.randf_range(0.09, 0.17)
		i.blob("slate", s + Vector3(cos(a) * r, 1.07 + rng.randf() * 0.17 * (1.0 - r), sin(a) * r), Vector3(sz, sz * 0.7, sz * 0.85), 0.9, Color(0.6, 0.57, 0.55) * rng.randf_range(0.5, 1.1), Basis.from_euler(Vector3(rng.randf(), rng.randf() * 6, rng.randf())), 0.10, 8)
	i.cyl("metal", s + Vector3(-0.22, 1.04, -0.25), s + Vector3(-0.22, 2.1, -0.25), 0.075, 0.075, 14, {"col": Color(0.5, 0.45, 0.42)})
	b.cyl("metal", s + Vector3(-0.22, 2.0, -0.25), s + Vector3(-0.22, 3.6, -0.25), 0.085, 0.085, 14, {"col": Color(0.8, 0.7, 0.65)})
	# топка с углями: щель вокруг дверцы светится
	i.box("soot", s + Vector3(0.504, 0.40, 0.1), Vector3(0.012, 0.34, 0.36))
	i.box("glow_ember", s + Vector3(0.508, 0.32, 0.1), Vector3(0.012, 0.10, 0.28), {"bev": 0.0, "solid": false})
	var da := Basis(Vector3.UP, 0.75)
	i.box("metal", s + Vector3(0.515, 0.40, -0.08) + da * Vector3(0.02, 0, 0.17), Vector3(0.018, 0.30, 0.32), {"basis": da, "col": IRON, "solid": false})
	for q in 14:
		i.blob("glow_ember", s + Vector3(0.50 + rng.randf() * 0.02, 0.27 + rng.randf() * 0.06, -0.03 + rng.randf() * 0.26), Vector3(0.05, 0.035, 0.05), 0.9, Color.WHITE, Basis(), 0.2, 8)
	col(s + Vector3(0, 0.6, 0), Vector3(1.0, 1.2, 1.0))
	ember = omni(s + Vector3(0.74, 0.36, 0.12), Color(1.0, 0.32, 0.08), 1.3, 5.0)
	# полок
	for q in [[0.95, 14.55, 0.8], [0.48, 13.95, 0.42]]:
		var n := int(q[2] / 0.11)
		for k in n:
			i.box("log", Vector3(q[1] - q[2] * 0.5 + (k + 0.5) * q[2] / n, y + q[0], -3.2), Vector3(q[2] / n - 0.012, 0.035, 3.2), {"col": Color(1.35, 1.15, 0.9), "bev": 0.008})
		for z in [-4.6, -3.2, -1.8]:
			i.box("wood", Vector3(q[1] - q[2] * 0.4, y + q[0] * 0.5 - 0.02, z), Vector3(0.07, q[0] - 0.02, 0.07), {"col": Color(1.1, 0.95, 0.8)})
		col(Vector3(q[1], y + q[0] * 0.5, -3.2), Vector3(q[2], q[0], 3.2))
	# бочка, ковш, таз, ведро
	var br := Vector3(13.35, y, -1.82)
	i.cyl("logwarm", br, br + Vector3(0, 0.72, 0), 0.25, 0.27, 18, {"col": Color(1, 0.9, 0.8), "solid": true})
	for k in [0.1, 0.36, 0.6]:
		i.cyl("metal", br + Vector3(0, k, 0), br + Vector3(0, k + 0.03, 0), 0.262 + k * 0.02, 0.263 + k * 0.02, 18, {"col": Color(0.7, 0.55, 0.5)})
	i.cyl("soot", br + Vector3(0, 0.66, 0), br + Vector3(0, 0.665, 0), 0.25, 0.25, 18, {"cap": "glow_water"})
	col(br + Vector3(0, 0.36, 0), Vector3(0.5, 0.72, 0.5))
	i.lathe("metal", Vector3(14.0, y + 0.50, -2.4), [Vector2(0.001, 0), Vector2(0.16, 0), Vector2(0.23, 0.11), Vector2(0.24, 0.11), Vector2(0.16, 0.015), Vector2(0.001, 0.015)], 20, Color(1.5, 1.5, 1.55))
	i.lathe("metal", Vector3(12.9, y, -3.1), [Vector2(0.001, 0.01), Vector2(0.10, 0.01), Vector2(0.14, 0.26), Vector2(0.147, 0.265), Vector2(0.135, 0.26), Vector2(0.10, 0.05), Vector2(0.001, 0.05)], 18, Color(1.3, 1.2, 1.1))

# ---------------- двор ----------------
# забор от a до e; gx — середина калитки
func fence(a: Vector2, e: Vector2, bb: MeshBuilder, gx := 1e9, solid := true) -> void:
	var L := a.distance_to(e)
	var d := (e - a) / L
	var an := atan2(-d.y, d.x)
	var s := 0.0
	while s < L:
		var p := a + d * s
		var miss := rng.randf() < 0.05
		if not (absf(p.x - gx) < 0.62) and not miss:
			var g := ground(p.x, p.y)
			var ht := rng.randf_range(1.28, 1.5)
			var bs := Basis(Vector3.UP, an) * Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05) + (rng.randf_range(-0.35, 0.35) if rng.randf() < 0.03 else 0.0)) * Basis(Vector3.RIGHT, rng.randf_range(-0.05, 0.05))
			bb.box("log", Vector3(p.x, g + ht * 0.5 - 0.02, p.y), Vector3(rng.randf_range(0.085, 0.12), ht, 0.022), {"basis": bs, "col": GREY * rng.randf_range(0.75, 1.1), "bev": 0.0, "solid": false})
		s += 0.142
	var k := 0.0
	while k < L:
		var p := a + d * k
		var q := a + d * minf(k + 2.5, L)
		if not (absf(p.x - gx) < 1.9):
			for y in [0.4, 1.05]:
				bb.beam("log", Vector3(p.x, ground(p.x, p.y) + y, p.y) + Vector3(-d.y, 0, d.x) * 0.03, Vector3(q.x, ground(q.x, q.y) + y, q.y) + Vector3(-d.y, 0, d.x) * 0.03, 0.04, 0.09, {"col": GREY * 0.85, "bev": 0.0, "solid": false})
		bb.cyl("bark", Vector3(p.x, ground(p.x, p.y) - 0.2, p.y), Vector3(p.x, ground(p.x, p.y) + 1.42, p.y), 0.065, 0.055, 7, {"along": false, "cap": "endgrain"})
		k += 2.5
	var m: Vector2 = (a + e) * 0.5
	if solid:
		col(Vector3(m.x, 1.5, m.y), Vector3(L, 5, 0.3), Basis(Vector3.UP, an))

func _yard() -> void:
	var b := zone("yard_s", "")
	var n := zone("yard_n", "")
	# забор
	var r := YARD
	fence(Vector2(r.position.x, r.end.y), Vector2(-1.6, r.end.y), b, -1.0)
	fence(Vector2(-0.4, r.end.y), r.end, b, -1.0)
	fence(Vector2(r.end.x, r.end.y), Vector2(r.end.x, r.position.y), n)
	fence(Vector2(r.end.x, r.position.y), r.position, n)
	fence(r.position, Vector2(r.position.x, r.end.y), n)
	# столбы калитки (сама калитка — в village.gd: она открывается)
	for x in [-1.66, -0.34]:
		b.cyl("log", Vector3(x, -0.2, 17), Vector3(x, 1.95, 17), 0.09, 0.08, 10, {"cap": "endgrain"})
	b.box("wood", Vector3(-1.0, 2.0, 17), Vector3(1.75, 0.1, 0.16), {"col": GREY, "bev": 0.015})
	_well(b, Vector3(4.6, ground(4.6, 9.8), 9.8))
	_outhouse(n, Vector3(-10.2, ground(-10.2, -8.6), -8.6))
	# бельевая верёвка с простынями
	var pa := Vector3(6.6, ground(6.6, 6.3), 6.3)
	var pb := Vector3(11.6, ground(11.6, 4.6), 4.6)
	for p in [pa, pb]:
		b.cyl("log", p - Vector3(0, 0.2, 0), p + Vector3(0, 1.95, 0), 0.05, 0.045, 8, {"cap": "endgrain"})
		b.beam("wood", p + Vector3(0, 1.85, -0.25), p + Vector3(0, 1.85, 0.25), 0.05, 0.05, {"col": GREY})
	for k in 10:
		var f := func(t: float) -> Vector3: return pa.lerp(pb, t) + Vector3(0, 1.84 - 0.22 * sin(t * PI), 0)
		b.cyl("cloth", f.call(k / 10.0), f.call((k + 1) / 10.0), 0.005, 0.005, 4, {"col": Color(0.4, 0.38, 0.33)})
	_sheets(pa, pb)
	# грядки и пугало
	for k in 4:
		var x: float = -12.2 + k * 1.05
		n.grid("dirt", 5, 20, func(u: float, v: float): return Vector3(x + (u - 0.5) * 0.8, ground(x, 7.4) - 0.03 + 0.20 * sin(u * PI) * smoothstep(0.0, 0.06, v) * smoothstep(1.0, 0.94, v) + 0.03 * sin(v * 60.0 + u * 7.0), 4.5 + v * 5.6), Vector2(0.6, 4), Color.WHITE)
	_scarecrow(n, Vector3(-10.6, ground(-10.6, 7.6), 7.6))
	# столб с проводами
	var pole := Vector3(-6.5, 0, 18.4)
	b.cyl("log", pole - Vector3(0, 0.3, 0), pole + Vector3(0.12, 7.4, 0), 0.13, 0.10, 10, {"cap": "endgrain"})
	b.box("wood", pole + Vector3(0.11, 6.9, 0), Vector3(1.3, 0.09, 0.09), {"col": GREY})
	for s in [-0.55, 0.55]:
		b.lathe("enamel", pole + Vector3(0.11 + s, 6.95, 0), [Vector2(0.02, 0), Vector2(0.045, 0.03), Vector2(0.03, 0.06), Vector2(0.045, 0.09), Vector2(0.001, 0.13)], 10)
		for w in [[Vector3(-3.0 + s * 0.3, 3.15, 4.3), 0.7], [Vector3(-36, 7.0, 18.4 + s), 1.4], [Vector3(34, 7.0, 18.4 + s), 1.4]]:
			var f := func(t: float) -> Vector3: return (pole + Vector3(0.11 + s, 7.05, 0)).lerp(w[0], t) - Vector3(0, w[1] * 4.0 * t * (1.0 - t), 0)
			for k in 12:
				b.cyl("soot", f.call(k / 12.0), f.call((k + 1) / 12.0), 0.008, 0.008, 3)
	col(pole + Vector3(0, 2, 0), Vector3(0.3, 4, 0.3))
	# колода с топором, козлы, поваленные чурбаки
	var c := Vector3(7.6, ground(7.6, 0.4), 0.4)
	b.cyl("bark", c, c + Vector3(0, 0.48, 0), 0.27, 0.25, 14, {"along": false, "cap": "endgrain"})
	col(c + Vector3(0, 0.24, 0), Vector3(0.45, 0.5, 0.45))
	b.beam("wood", c + Vector3(-0.02, 0.60, 0.02), c + Vector3(-0.42, 0.98, 0.22), 0.025, 0.035, {"col": Color(1.4, 1.2, 0.9)})
	b.beam("metal", c + Vector3(0.09, 0.46, -0.03), c + Vector3(-0.06, 0.63, 0.04), 0.022, 0.12, {"col": Color(0.8, 0.7, 0.65)})
	for k in 9:
		var a := rng.randf() * TAU
		var p := Vector3(7.6 + cos(a) * rng.randf_range(0.5, 1.4), 0, 0.4 + sin(a) * rng.randf_range(0.5, 1.4))
		p.y = ground(p.x, p.z) + 0.05
		var d := Vector3(cos(a * 3.0), 0, sin(a * 3.0)) * 0.21
		b.cyl("birch", p - d, p + d, 0.06, 0.055, 7, {"along": false, "cap": "endgrain"})

func _sheets(pa: Vector3, pb: Vector3) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/sheet.gdshader")
	m.set_shader_parameter("alb", tex("cloth"))
	m.set_shader_parameter("nrm", tex("cloth_n"))
	m.set_shader_parameter("grime_tex", tex("grime"))
	var b := MeshBuilder.new(9)
	var d := (pb - pa).normalized()
	var o := pa
	for q in [[0.10, 1.45, 1.30], [0.46, 1.25, 1.38], [0.76, 0.62, 0.7]]:
		var s: Vector3 = o + (pb - pa) * q[0]
		b.grid("cloth", 26, 18, func(u: float, v: float): return s + d * (u * q[1]) + Vector3(0, 1.84 - 0.22 * sin((q[0] + u * q[1] / 5.3) * PI) - v * q[2], 0) + Vector3(0, 0, 1) * 0.05 * sin(u * 9.0 + q[0] * 20.0) * v, Vector2(q[1], q[2]) / 0.4, Color(0.95, 0.94, 0.90), false, func(_u: float, v: float): return v)
	var mi := MeshInstance3D.new()
	mi.mesh = b.build(func(_m): return m)
	add_child(mi)

func _well(b: MeshBuilder, c: Vector3) -> void:
	for k in 7:
		for s in [-1, 1]:
			b.cyl("log", c + Vector3(-0.66, 0.06 + k * 0.13, s * 0.5), c + Vector3(0.66, 0.06 + k * 0.13, s * 0.5), 0.07, 0.07, 8, {"cap": "endgrain"})
			b.cyl("log", c + Vector3(s * 0.5, 0.125 + k * 0.13, -0.66), c + Vector3(s * 0.5, 0.125 + k * 0.13, 0.66), 0.07, 0.07, 8, {"cap": "endgrain"})
	b.box("soot", c + Vector3(0, 0.35, 0), Vector3(0.95, 0.02, 0.95))
	for s in [-1, 1]:
		b.box("wood", c + Vector3(s * 0.62, 1.05, 0), Vector3(0.1, 2.1, 0.1), {"col": GREY})
		b.box("plank", c + Vector3(0, 2.18, s * 0.36), Vector3(1.75, 0.03, 0.92), {"basis": Basis(Vector3.RIGHT, s * 0.62), "col": GREY * 0.8, "bev": 0.0})
	b.cyl("log", c + Vector3(-0.72, 1.42, 0), c + Vector3(0.72, 1.42, 0), 0.085, 0.085, 12, {"cap": "endgrain"})
	b.beam("metal", c + Vector3(0.74, 1.42, 0), c + Vector3(0.74, 1.14, 0.1), 0.02, 0.02, {"col": IRON})
	b.beam("metal", c + Vector3(0.74, 1.14, 0.1), c + Vector3(0.95, 1.14, 0.1), 0.02, 0.02, {"col": IRON})
	b.cyl("metal", c + Vector3(0.1, 1.42, 0.085), c + Vector3(0.1, 1.05, 0.085), 0.006, 0.006, 5, {"col": IRON})
	b.lathe("metal", c + Vector3(0.1, 0.78, 0.085), [Vector2(0.001, 0), Vector2(0.10, 0), Vector2(0.135, 0.25), Vector2(0.125, 0.25), Vector2(0.09, 0.02)], 14, Color(1, 0.9, 0.85))
	col(c + Vector3(0, 0.6, 0), Vector3(1.3, 1.4, 1.3))

func _outhouse(b: MeshBuilder, c: Vector3) -> void:
	for i in 8:
		var t := -0.52 + i * 0.149
		b.box("log", c + Vector3(t, 1.05, -0.6), Vector3(0.143, 2.1, 0.022), {"col": GREY, "bev": 0.0})
		for s in [-1, 1]:
			b.box("log", c + Vector3(s * 0.6, 1.05 + 0.10, t), Vector3(0.022, 2.2, 0.143), {"col": GREY, "bev": 0.0})
	for s in [-1, 1]:
		b.box("log", c + Vector3(s * 0.52, 1.13, 0.6), Vector3(0.14, 2.26, 0.03), {"col": GREY, "bev": 0.0})
	b.box("log", c + Vector3(0, 2.16, 0.6), Vector3(0.95, 0.22, 0.03), {"col": GREY, "bev": 0.0})
	b.box("plank", c + Vector3(0, 2.3, 0.05), Vector3(1.5, 0.03, 1.6), {"basis": Basis(Vector3.RIGHT, -0.13), "col": GREY * 0.75, "bev": 0.0})
	b.box("plank", c + Vector3(0, 0.22, -0.3), Vector3(1.16, 0.44, 0.56), {"col": GREY, "bev": 0.01})
	b.box("soot", c + Vector3(0, 0.443, -0.28), Vector3(0.24, 0.006, 0.28))
	b.box("plank", c + Vector3(0, 0.03, 0.2), Vector3(1.16, 0.05, 0.8), {"col": GREY, "bev": 0.0})
	door_leaf(b, c + Vector3(-0.45, 0.08, 0.62), 0.88, 1.94, -0.6, GREY * 0.9, "log")
	for q in [[Vector3(0, 1, -0.6), Vector3(1.2, 2, 0.1)], [Vector3(-0.6, 1, 0), Vector3(0.1, 2, 1.2)], [Vector3(0.6, 1, 0), Vector3(0.1, 2, 1.2)], [Vector3(0, 0.22, -0.3), Vector3(1.1, 0.44, 0.56)]]:
		col(c + q[0], q[1])

func _scarecrow(b: MeshBuilder, c: Vector3) -> void:
	b.cyl("log", c - Vector3(0, 0.2, 0), c + Vector3(0.04, 1.75, 0), 0.03, 0.028, 7)
	b.cyl("log", c + Vector3(-0.72, 1.34, 0.02), c + Vector3(0.76, 1.42, 0), 0.022, 0.02, 7, {"cap": "endgrain"})
	var cl := Color(0.13, 0.12, 0.11)
	b.grid("cloth", 28, 10, func(u: float, v: float):
		var a: float = u * TAU
		var r := lerpf(0.10, 0.25, smoothstep(0.0, 0.2, v)) * (1.0 + 0.25 * v + 0.10 * sin(a * 7.0) * v)
		return c + Vector3(0.03 + cos(a) * r * 1.1, 1.46 - v * (0.95 + 0.07 * sin(a * 5.0)), sin(a) * r * 0.6), Vector2(1.9, 1.5), cl, true)
	for s in [-1.0, 1.0]:
		b.grid("cloth", 14, 6, func(u: float, v: float):
			var a: float = u * TAU
			var r := 0.075 + 0.02 * v
			return c + Vector3(s * (0.12 + v * 0.55), 1.38 + s * 0.03 * v + cos(a) * r - 0.05 * v * float(cos(a) < 0), sin(a) * r), Vector2(0.8, 0.9), cl, s < 0)
	# голова — набитый мешок: складки, перетянутая верёвкой шея, пустые глаза и зашитый рот
	var hb := Basis(Vector3.BACK, 0.24) * Basis(Vector3.RIGHT, 0.20)
	var hc := c + Vector3(0.05, 1.70, 0.02)
	var sack := Color(0.40, 0.34, 0.24)
	var head := func(u: float, v: float) -> Vector3:
		var a: float = u * TAU
		var y := v * 0.40 - 0.24
		var r := 0.128 * pow(maxf(sin(clampf((v - 0.10) / 0.90, 0.0, 1.0) * PI), 0.0), 0.42)
		r = maxf(r, lerpf(0.085, 0.040, smoothstep(0.0, 0.12, v))) if v < 0.24 else r
		r *= 1.0 + 0.045 * sin(a * 9.0 + v * 5.0) * smoothstep(0.7, 0.1, v) + 0.035 * sin(a * 3.0 + v * 9.0)
		var e := 0.0
		for sx in [-1.0, 1.0]:
			e += exp(-(pow((angle_difference(a, PI * 0.5 + sx * 0.42)) / 0.20, 2.0) + pow((v - 0.64) / 0.055, 2.0)))
		var mo := exp(-(pow(angle_difference(a, PI * 0.5) / 0.55, 2.0) + pow((v - 0.42) / 0.022, 2.0)))
		r -= 0.030 * e + 0.012 * mo
		return hc + hb * Vector3(cos(a) * r, y, sin(a) * r * 0.96)
	b.grid("cloth", 40, 30, head, Vector2(1.2, 0.6), sack, true)
	for sx in [-1.0, 1.0]:
		b.blob("soot", hc + hb * Vector3(-sx * 0.047, 0.018, 0.098), Vector3(0.046, 0.034, 0.030), 1.0, Color(0.4, 0.4, 0.4), hb)
	for k in 7:
		var x := (k - 3) * 0.018
		var z := 0.119 - x * x * 5.0
		b.beam("soot", hc + hb * Vector3(x - 0.004, -0.092, z), hc + hb * Vector3(x + 0.004, -0.055, z + 0.004), 0.004, 0.004, {"solid": false})
	b.beam("soot", hc + hb * Vector3(-0.062, -0.073, 0.103), hc + hb * Vector3(0.0, -0.075, 0.122), 0.004, 0.005, {"solid": false})
	b.beam("soot", hc + hb * Vector3(0.0, -0.075, 0.122), hc + hb * Vector3(0.062, -0.071, 0.103), 0.004, 0.005, {"solid": false})
	for k in 3:
		b.lathe("cloth", hc + hb * Vector3(0, -0.205 + k * 0.011, 0), [Vector2(0.052, 0.0), Vector2(0.060, 0.006), Vector2(0.052, 0.012)], 12, Color(0.5, 0.42, 0.28), hb)
	# солома торчит из рукавов, ворота и подола
	for k in 90:
		var g := k % 5
		var o := c + (Vector3(-0.66, 1.355, 0.02) if g < 2 else (Vector3(0.67, 1.40, 0.0) if g < 4 else Vector3(0.04, 1.47, 0.0)))
		var dr := Vector3(-1, -0.25, 0) if g < 2 else (Vector3(1, -0.2, 0) if g < 4 else Vector3(0, 0.15, 0))
		dr = (dr + Vector3(b.rng.randf_range(-0.6, 0.6), b.rng.randf_range(-0.7, 0.35), b.rng.randf_range(-0.6, 0.6)) * (1.0 if g < 4 else 1.5)).normalized()
		o += Vector3(0, b.rng.randf_range(-0.04, 0.04), b.rng.randf_range(-0.04, 0.04))
		b.beam("wood", o, o + dr * b.rng.randf_range(0.08, 0.20), 0.004, 0.003, {"col": Color(1.5, 1.25, 0.7) * b.rng.randf_range(0.6, 1.1), "bev": 0.0, "solid": false})
	# старая шляпа с обвисшими полями
	b.grid("cloth", 32, 9, func(u: float, v: float):
		var a: float = u * TAU
		var pr := [Vector2(0.001, 0.13), Vector2(0.07, 0.135), Vector2(0.108, 0.115), Vector2(0.118, 0.06), Vector2(0.125, 0.0), Vector2(0.17, -0.012), Vector2(0.215, -0.030), Vector2(0.245, -0.055), Vector2(0.245, -0.055)]
		var k := clampf(v, 0.0, 1.0) * 7.999
		var p: Vector2 = pr[int(k)].lerp(pr[int(k) + 1], k - floorf(k))
		var brim := smoothstep(0.45, 1.0, v)
		return hc + hb * Vector3(cos(a) * p.x * (1.0 + 0.06 * sin(a * 2.0) * brim), 0.105 + p.y + brim * (0.030 * sin(a * 3.0 + 1.0) - 0.028 * sin(a * 2.0)), sin(a) * p.x), Vector2(1.3, 0.7), Color(0.16, 0.14, 0.12))

# ---------------- растительность ----------------
func _grass() -> void:
	var g := MeshBuilder.new(3)
	for k in 3:
		var a := PI * k / 3.0
		var d := Vector3(cos(a), 0, sin(a))
		var b := g.buf("grass")
		var up := Vector3.UP
		var i0 := b.v.size()
		for q in [[-0.5, 1.0, Vector2(0, 0), 1.0], [0.5, 1.0, Vector2(1, 0), 1.0], [0.5, -0.04, Vector2(1, 1), 0.0], [-0.5, -0.04, Vector2(0, 1), 0.0]]:
			b.v.append(d * q[0] + up * q[1]); b.n.append(up); b.t.append_array(PackedFloat32Array([1, 0, 0, 1])); b.u.append(q[2]); b.c.append(Color(1, 1, 1, q[3]))
		b.i.append_array(PackedInt32Array([i0, i0 + 1, i0 + 2, i0, i0 + 2, i0 + 3]))
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage.gdshader")
	m.set_shader_parameter("alb", tex("grass"))
	m.set_shader_parameter("sway", 0.055)
	m.set_shader_parameter("base_dark", 1.0)
	m.set_shader_parameter("bright", 0.9)
	m.set_shader_parameter("cut", 0.34)
	m.set_shader_parameter("patchy", 1.0)
	m.set_shader_parameter("grime_tex", tex("grime"))
	_apply_gao(m)
	var mesh := g.build(func(_m): return m)
	var cells := {}
	for i in 24000:
		var p := Vector2(rng.randf_range(-24, 30), rng.randf_range(-22, 25))
		if i >= 19000:      # участки соседей
			p = Vector2(rng.randf_range(-33, -14), rng.randf_range(2, 17)) if i % 2 else Vector2(rng.randf_range(20, 39), rng.randf_range(1, 17))
		elif i >= 15000:      # за дорогой
			p = Vector2(rng.randf_range(-22, 25), rng.randf_range(24.4, 38))
		var inside := YARD.has_point(p)
		if not inside and rng.randf() < 0.35:
			continue
		var pd := path_d(p)
		if pd < 0.5 or Village.lot_d(p) < 0.35 or _dist_rect(HOUSE.grow(0.38), p) <= 0.0 or _dist_rect(BANYA.grow(0.3), p) <= 0.0 or Rect2(-4.6, 4, 2.4, 2.9).has_point(p) or Rect2(-10.9, -9.3, 1.4, 1.5).has_point(p):
			continue
		if Rect2(3.9, 9.1, 1.4, 1.4).has_point(p) or Rect2(5.3, -1.1, 0.7, 3.0).has_point(p) or (Rect2(-12.7, 4.4, 4.0, 5.8).has_point(p) and rng.randf() < 0.8):
			continue
		var ht := rng.randf_range(0.18, 0.42) * smoothstep(0.4, 1.6, pd) + 0.10
		var edge := minf(minf(p.x - YARD.position.x, YARD.end.x - p.x), minf(p.y - YARD.position.y, YARD.end.y - p.y))
		if edge < 1.6:
			ht *= 1.7
		if not inside:
			ht *= 1.5
		var w := rng.randf_range(0.45, 0.85)
		var key := Vector2i(floori(p.x / 9.0), floori(p.y / 9.0))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, ht, w)), Vector3(p.x, ground(p.x, p.y), p.y)))
	_mm(cells, mesh, 9.0, 34.0, false)

func _mm(cells: Dictionary, mesh: Mesh, cs: float, vis: float, shadow: bool) -> void:
	for key in cells:
		var o := Vector3((key.x + 0.5) * cs, 0, (key.y + 0.5) * cs)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = cells[key].size()
		for i in mm.instance_count:
			var t: Transform3D = cells[key][i]
			t.origin -= o
			mm.set_instance_transform(i, t)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = o
		if vis > 0:
			mi.visibility_range_end = vis
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _spruce_mesh(sd: int, h: float) -> ArrayMesh:
	var g := MeshBuilder.new(sd)
	var r := g.rng
	g.cyl("bark", Vector3(0, -0.3, 0), Vector3(0, h * 0.97, 0), h * 0.018, 0.012, 7, {"along": false})
	var y := h * r.randf_range(0.10, 0.16)
	var ph := 0.0
	while y < h * 0.97:
		var t := y / h
		var ln := (h * 0.25) * pow(1.0 - t, 0.8) + 0.18
		var n := 5 if t < 0.8 else 4
		ph += 0.7
		for i in n:
			var a := ph + TAU * i / n + r.randf_range(-0.25, 0.25)
			var d := Vector3(cos(a), 0, sin(a))
			var sd2 := Vector3(-d.z, 0, d.x)
			var l := ln * r.randf_range(0.75, 1.15)
			var dr := lerpf(0.55, -0.25, t)
			var b := g.buf("leaf")
			var st := b.v.size()
			for q in 3:
				var u := q / 2.0
				var p := Vector3(0, y, 0) + d * l * u + Vector3(0, -dr * l * (u * u * 0.8 + u * 0.15), 0)
				for s in [-1, 1]:
					b.v.append(p + sd2 * (s * l * 0.42) - Vector3(0, 0.10 * l * u, 0))
					b.n.append((Vector3.UP * 0.8 + d * 0.6 + sd2 * s * 0.25).normalized())
					b.t.append_array(PackedFloat32Array([1, 0, 0, 1])); b.u.append(Vector2(0.5 + s * 0.5, u))
					b.c.append(Color(1, 1, 1, u * 0.6 * t + 0.1 * u))
			for q in 2:
				var k := st + q * 2
				b.i.append_array(PackedInt32Array([k, k + 1, k + 3, k, k + 3, k + 2]))
		y += h * 0.052 * (1.15 - t * 0.6)
	return g.build(func(m): return mat(m, ""))

func _bare_mesh(sd: int, h: float, bk: String, spread: float, depth: int) -> ArrayMesh:
	var g := MeshBuilder.new(sd)
	var r := g.rng
	var grow := func(self_: Callable, p: Vector3, d: Vector3, l: float, rad: float, lv: int) -> void:
		var n := 3 if lv < 2 else 2
		for i in n:
			var nd := (d + Vector3(r.randf_range(-1, 1), r.randf_range(-0.6, 0.9), r.randf_range(-1, 1)) * 0.20 * (1.0 + lv * 0.35)).normalized()
			var e := p + nd * l / n
			var r1 := rad * (1.0 - 0.28 / n * (i + 1))
			g.cyl(bk if lv < 2 else "bark", p, e, rad * (1.0 - 0.28 / n * i), maxf(r1, 0.004), [8, 6, 4, 3, 3][lv], {"along": false})
			p = e; d = nd
			if lv < depth and (lv > 0 or i > 0):
				for k in (2 if lv < depth - 1 else 3):
					var a := r.randf() * TAU
					var sd2 := Vector3(cos(a), r.randf_range(0.1, 0.8), sin(a))
					self_.call(self_, p, (d * (1.0 - spread) + sd2 * spread).normalized(), l * r.randf_range(0.42, 0.66), r1 * 0.58, lv + 1)
	grow.call(grow, Vector3(0, -0.2, 0), Vector3.UP, h, h * 0.022, 0)
	return g.build(func(m): return mat(m, ""))

func _forest() -> void:
	var hs := [9.0, 12.0, 15.0]
	var groups := [[], [], []]
	var tries := 0
	var placed: Array = []
	while placed.size() < 250 and tries < 6000:
		tries += 1
		var p := Vector2(rng.randf_range(-42, 48), rng.randf_range(-40, 38))
		var d := _dist_rect(YARD, p)
		if d < 1.8 or absf(p.y - 21.0) < 4.6 or Village.lot_d(p) < 3.2 or Rect2(-7.5, 24, 22, 14.5).has_point(p) or Village.front(p) or path_d(p) < 1.0 or (d > 14 and rng.randf() < 0.55):
			continue
		var ok := true
		for q in placed:
			if q.distance_squared_to(p) < 4.0:
				ok = false
				break
		if not ok:
			continue
		placed.append(p)
		if Village.in_lot(p):      # там гуляют: сквозь ствол не пройти
			col(Vector3(p.x, 2.0, p.y), Vector3(0.42, 5.0, 0.42))
		var s := rng.randf_range(0.75, 1.25)
		groups[rng.randi() % 3].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s)), Vector3(p.x, ground(p.x, p.y) - 0.1, p.y)))
	for q in [[-37.5, 18.5], [-38.5, 22.0], [-37.0, 24.6], [-41.5, 20.0], [-42.5, 23.8], [-43.5, 17.6], [43.6, 17.8], [44.4, 21.3], [43.0, 24.4], [47.0, 19.6], [48.0, 23.2]]:      # дорога кончается в лесу
		groups[int(absf(q[0])) % 3].append(Transform3D(Basis(Vector3.UP, q[1]), Vector3(q[0], ground(q[0], q[1]) - 0.1, q[1])))
	for i in 3:
		var me := _spruce_mesh(40 + i, hs[i])
		var cells := {}
		for t in groups[i]:
			var key := Vector2i(floori(t.origin.x / 24.0), floori(t.origin.z / 24.0))
			if not cells.has(key):
				cells[key] = []
			cells[key].append(t)
		_mm(cells, me, 24.0, 0.0, true)
	# голые деревья: яблони в саду, берёзы у калитки и за забором
	var apple := _bare_mesh(61, 3.0, "bark", 0.62, 3)
	var birch := _bare_mesh(66, 9.0, "birch", 0.42, 3)
	for q in [[apple, -9.5, 0.6, 1.0, 0.0], [apple, -11.0, -4.2, 0.9, 2.0], [apple, 8.4, 11.6, 1.08, 4.0], [apple, 15.5, 6.5, 0.95, 1.1], [apple, 3.0, -9.5, 1.0, 3.0],
		[birch, 1.9, 14.6, 1.0, 0.5], [birch, 17.6, -0.5, 0.95, 2.2], [birch, -12.6, 13.6, 1.1, 1.0], [birch, 6.5, -12.2, 1.05, 3.3], [birch, -5.0, 26.6, 1.1, 5.0], [birch, 10.4, 27.2, 1.2, 2.7], [birch, 21.8, 9.0, 1.0, 0.1]]:
		var mi := MeshInstance3D.new()
		mi.mesh = q[0]
		mi.position = Vector3(q[1], ground(q[1], q[2]), q[2])
		mi.rotation.y = q[4]
		mi.scale = Vector3.ONE * q[3]
		add_child(mi)
		col(mi.position + Vector3(0, 1.5, 0), Vector3(0.3, 3.0, 0.3))

func _mist() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/mist.gdshader")
	m.set_shader_parameter("n", tex("grime"))
	qm.material = m
	for i in 26:
		var p := Vector2(rng.randf_range(-24, 30), rng.randf_range(-20, 24))
		if Rect2(-11, 4, 15, 22).has_point(p):      # напротив двери: туман выдал бы существо раньше фонаря
			continue
		if _dist_rect(HOUSE.grow(4.5), p) <= 0.0 or _dist_rect(BANYA.grow(4.5), p) <= 0.0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.position = Vector3(p.x, ground(p.x, p.y), p.y)
		mi.custom_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 4, 12))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

# опавшие листья на земле и крыльце
func _leaves() -> void:
	var b := MeshBuilder.new(4)
	var f := b.buf("bark")
	var pts := [Vector3(0, 0, -0.5), Vector3(0.32, 0.10, -0.12), Vector3(0.22, 0.16, 0.30), Vector3(0, 0.02, 0.5), Vector3(-0.22, 0.14, 0.30), Vector3(-0.32, 0.12, -0.12)]
	f.v.append(Vector3.ZERO); f.n.append(Vector3.UP); f.t.append_array(PackedFloat32Array([1, 0, 0, 1])); f.u.append(Vector2(0.5, 0.5)); f.c.append(Color(0.7, 0.7, 0.7))
	for p in pts:
		f.v.append(p); f.n.append(Vector3(p.x * 0.8, 1, p.z * 0.3).normalized()); f.t.append_array(PackedFloat32Array([1, 0, 0, 1])); f.u.append(Vector2(p.x + 0.5, p.z + 0.5) * 0.2); f.c.append(Color.WHITE)
	for i in 6:
		f.i.append_array(PackedInt32Array([0, i + 1, (i + 1) % 6 + 1]))
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/leaf.gdshader")
	m.set_shader_parameter("grime_tex", tex("grime"))
	_apply_gao(m)
	var mesh := b.build(func(_m): return m)
	var trees := [Vector2(1.9, 14.6), Vector2(-9.5, 0.6), Vector2(-11, -4.2), Vector2(8.4, 11.6), Vector2(15.5, 6.5), Vector2(-12.6, 13.6), Vector2(17.6, -0.5), Vector2(-3.0, 9.0), Vector2(3.0, 6.0)]
	var cells := {}
	for i in 5200:
		var p := Vector2(rng.randf_range(-14, 20), rng.randf_range(-14, 17))
		if rng.randf() < 0.75:
			var a := rng.randf() * TAU
			p = trees[rng.randi() % trees.size()] + Vector2(cos(a), sin(a)) * rng.randf() * 4.6
		if _dist_rect(HOUSE.grow(0.35), p) <= 0.0 or _dist_rect(BANYA.grow(0.3), p) <= 0.0:
			continue
		var y := ground(p.x, p.y) - 0.05 * float(path_d(p) < 0.6) + 0.012
		if Rect2(-4.6, 4, 2.4, 2.9).has_point(p):
			continue
		var key := Vector2i(floori(p.x / 9.0), floori(p.y / 9.0))
		if not cells.has(key):
			cells[key] = []
		var bs := Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35))).scaled(Vector3.ONE * rng.randf_range(0.045, 0.085))
		cells[key].append(Transform3D(bs, Vector3(p.x, y, p.y)))
	_mm(cells, mesh, 9.0, 15.0, false)

# лучи солнца или луны сквозь пыль в комнатах
func _shafts() -> void:
	shaft_mat = ShaderMaterial.new()
	shaft_mat.shader = load("res://shaders/shaft.gdshader")
	shaft_mat.set_shader_parameter("n", tex("grime"))
	for q in [[2, 4.0, W_S, SUN], [0, 5.0, W_E, SUN], [2, -4.0, W_N, MOON], [0, 5.0, W_E, MOON]]:
		for w in q[2]:
			var d: Vector3 = -(q[3] as Vector3).normalized()
			var along := Vector3.RIGHT if q[0] == 2 else Vector3.BACK
			var c := Vector3(w[0], F0 + w[2] + w[3] * 0.5, q[1]) if q[0] == 2 else Vector3(q[1], F0 + w[2] + w[3] * 0.5, w[0])
			var hw: float = w[1] * 0.42
			var hh: float = w[3] * 0.45
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var L := (c.y + hh - F0) / absf(d.y) * 0.95
			var sheets := []
			for k in 5:
				sheets.append([c + along * hw * (k / 2.0 - 1.0), Vector3.UP * hh])
			for k in 3:
				sheets.append([c + Vector3.UP * hh * (k - 1.0) * 0.8, along * hw])
			for s in sheets:
				var nn: Vector3 = (s[1] as Vector3).cross(d).normalized()
				for t in [[0, 0], [0, 1], [1, 1], [0, 0], [1, 1], [1, 0]]:
					st.set_color(Color(t[0], t[1], 0))
					st.set_normal(nn)
					st.add_vertex(s[0] + s[1] * (t[1] * 2.0 - 1.0) + d * L * t[0])
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = shaft_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 14.0
			add_child(mi)
			shafts.append([mi, q[3] == SUN])

func glow_set(n: String, v: String, c: Vector3) -> void:
	(mat(n, v) as ShaderMaterial).set_shader_parameter("glow_col", c)
