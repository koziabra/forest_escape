extends Node3D
## Зрительные эффекты взрыва: вспышка, огненный шар, дым, пыль, искры, волна

const L := preload("res://scripts/lib.gd")
const PUFF := preload("res://shaders/puff.gdshader")
const SPARK := preload("res://shaders/spark.gdshader")
const SHOCK := preload("res://shaders/shock.gdshader")

var sun := Vector3.ONE
var amb := Vector3.ONE * .4
var wind := Vector3.ZERO
var q := 1.0        # множитель числа частиц
var _anim: Array = []
var _light: OmniLight3D

func _ready() -> void:
	_light = OmniLight3D.new()
	_light.visible = false
	_light.omni_attenuation = 1.3
	add_child(_light)

static func curve(pts: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 8.0
	for p in pts: c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	t.width = 64
	return t

func _puffmat(smoke: Color, heat: float, cool: float, dens: float, pr: int, fin := .04) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PUFF
	m.set_shader_parameter("atlas", L.tex("puff"))
	m.set_shader_parameter("smoke", smoke)
	m.set_shader_parameter("sun", sun)
	m.set_shader_parameter("amb", amb)
	m.set_shader_parameter("heat", heat)
	m.set_shader_parameter("cool", cool)
	m.set_shader_parameter("dens", dens)
	m.set_shader_parameter("fade_in", fin)
	m.render_priority = pr
	return m

func _emit(n: int, life: float, pm: ParticleProcessMaterial, mesh: Mesh, pos: Vector3, box: float, expl := 1.0, keep := false) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.amount = maxi(int(n * q), 3)
	g.lifetime = life
	g.one_shot = not keep
	g.explosiveness = expl
	g.process_material = pm
	g.draw_pass_1 = mesh
	g.fixed_fps = 60
	g.visibility_aabb = AABB(Vector3.ONE * -box, Vector3.ONE * box * 2)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.position = pos
	add_child(g)
	g.emitting = true
	if not keep:
		get_tree().create_timer(life * 2.0 + .5).timeout.connect(g.queue_free)
	return g

func _pm(r: float, v0: float, v1: float, damp: float, grav: Vector3, sc0: float, sc1: float, sc: CurveTexture) -> ParticleProcessMaterial:
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = r
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.damping_min = damp * .8
	p.damping_max = damp * 1.2
	p.gravity = grav
	p.scale_min = sc0
	p.scale_max = sc1
	p.scale_curve = sc
	p.angle_min = -180
	p.angle_max = 180
	p.lifetime_randomness = .45
	return p

func _quad(m: Material) -> QuadMesh:
	var a := QuadMesh.new()
	a.size = Vector2.ONE * 2.0
	a.material = m
	return a

## R — радиус огненного шара, h — высота над землёй
func explosion(pos: Vector3, R: float, h: float, type: int, dir: Vector3) -> void:
	var near := h < R * 2.0
	var fire := 1.0
	var smk := Color(.13, .115, .105)
	var life := clampf(.55 + R * .16, .6, 2.6)
	if type == 1: fire = 0.0; smk = Color(.15, .35, .95)
	if type == 5: fire = 1.15; smk = Color(.05, .045, .04)
	if type == 6: fire = 1.25; smk = Color(.8, .8, .78)
	if type == 4: smk = Color(.2, .2, .2)
	# вспышка
	if type != 1:
		_light.position = pos + Vector3(0, R * .4 + .3, 0)
		_light.visible = true
		_light.omni_range = 26.0 * maxf(R, .6)
		_light.light_color = Color(1, .72, .42)
		_anim.append({"t": 0.0, "k": "light", "e": 26.0 * sqrt(R), "T": life * .7})
		var fl := _quad(_flash_mat())
		var mi := MeshInstance3D.new()
		mi.mesh = fl
		mi.position = pos
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_anim.append({"t": 0.0, "k": "flash", "n": mi, "T": .14 + R * .015, "R": R * 5.0})
	# ударная волна
	var sh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radial_segments = 48
	sm.rings = 24
	var mm := ShaderMaterial.new()
	mm.shader = SHOCK
	mm.render_priority = -1
	sh.mesh = sm
	sh.material_override = mm
	sh.position = pos
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sh)
	_anim.append({"t": 0.0, "k": "shock", "n": sh, "T": .10 + R * .035, "R": R, "m": mm})
	# огненный шар
	var grow := curve([Vector2(0, .35), Vector2(.12, .85), Vector2(.4, 1.15), Vector2(1, 1.6)])
	if fire > 0.0:
		var p := _pm(R * .3, R * .5, R * 7.0, R * 13.0, Vector3(0, R * 1.4, 0), R * .45, R * .95, grow)
		if near: p.direction = Vector3.UP; p.spread = 105.0
		if type == 4: p.direction = dir; p.spread = 70.0
		_emit(56, life, p, _quad(_puffmat(smk * .7, fire * 1.05, 1.5, 1.0, 2, .01)), pos, R * 12)
	# дым
	var grow2 := curve([Vector2(0, .3), Vector2(.05, .75), Vector2(.3, 1.4), Vector2(1, 2.9)])
	var p2 := _pm(R * .5, R * .2, R * 3.6, R * 4.0, Vector3(wind.x * .16, .35 + R * .10, wind.z * .16), R * .7, R * 1.25, grow2)
	if near: p2.spread = 80.0
	_emit(64, clampf(4.0 + R * 1.7, 4, 15), p2, _quad(_puffmat(smk, fire * .6, 16.0, .62, 1)), pos, R * 30, .97)
	if near:
		# выброс грунта
		var p3 := _pm(R * .3, R * .6, R * 8.5, R * 7.0, Vector3(wind.x * .1, -2.5, wind.z * .1), R * .35, R * .8, curve([Vector2(0, .35), Vector2(.3, 1.3), Vector2(1, 2.6)]))
		p3.spread = 34.0
		_emit(70, 2.4 + R * .5, p3, _quad(_puffmat(Color(.27, .21, .15), 0.0, 1, .6, 1)), pos, R * 30)
		# пылевое кольцо
		var p4 := _pm(R * .3, R * 7.0, R * 13.0, R * 8.5, Vector3(wind.x * .2, .25, wind.z * .2), R * .5, R * 1.0, curve([Vector2(0, .3), Vector2(.2, 1.1), Vector2(1, 2.6)]))
		p4.direction = Vector3.RIGHT
		p4.spread = 180.0
		p4.flatness = .93
		_emit(70, 3.0 + R * .9, p4, _quad(_puffmat(Color(.36, .29, .21), 0.0, 1, .3, 0)), pos + Vector3(0, .15 * R, 0), R * 30)
		# комья
		var p5 := _pm(R * .2, R * 3.0 + 4, R * 7.0 + 13, .2, Vector3(0, -9.8, 0), .03 * R + .015, .09 * R + .03, curve([Vector2(0, 1), Vector2(1, 1)]))
		p5.spread = 58.0
		p5.angular_velocity_max = 500
		p5.particle_flag_rotate_y = true
		var rk := SphereMesh.new()
		rk.radius = .5; rk.height = .8; rk.radial_segments = 5; rk.rings = 2
		rk.material = L.mat("", Color(.12, .09, .06), 1, 0, 1)
		_emit(50, 3.0, p5, rk, pos, 80)
	# искры и осколки
	var n := 70 if type in [3, 7] else (110 if type == 6 else 34)
	if type != 1:
		var v := 85.0 if type != 7 else 24.0
		var p6 := _pm(.05, v * .15, v, v * .55, Vector3(0, -9.8, 0), .6, 1.2, curve([Vector2(0, 1), Vector2(1, .4)]))
		p6.particle_flag_align_y = true
		if near: p6.spread = 86.0
		if type == 6: p6.initial_velocity_max = 30; p6.damping_max = 8; p6.damping_min = 2
		if type == 4: p6.direction = dir; p6.spread = 24
		var st := QuadMesh.new()
		st.size = Vector2(.035 + R * .012, 1.1 + R * .2)
		var smt := ShaderMaterial.new()
		smt.shader = SPARK
		smt.render_priority = 3
		smt.set_shader_parameter("col", Color(1, .8, .5) if type != 7 else Color(.4, .8, 1))
		st.material = smt
		_emit(n, .75 if type != 6 and type != 7 else 2.2, p6, st, pos, 120)

var _fm: StandardMaterial3D
func _flash_mat() -> StandardMaterial3D:
	if _fm: return _fm
	_fm = StandardMaterial3D.new()
	_fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_fm.billboard_keep_scale = true
	_fm.disable_fog = true
	_fm.no_depth_test = true
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(3, 2.6, 2), Color(1.2, .7, .3, .6), Color(.5, .15, .02, 0)])
	g.offsets = PackedFloat32Array([0, .25, 1])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(.5, .5)
	t.fill_to = Vector2(1, .5)
	t.use_hdr = true
	_fm.albedo_texture = t
	return _fm

## Долгое горение с чёрным дымом
func burn(parent: Node3D, off: Vector3, r: float, secs: float, smoke_only := false) -> void:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = off
	var up := curve([Vector2(0, .5), Vector2(.4, 1.0), Vector2(1, .5)])
	var L1 := []
	if not smoke_only:
		var p := _pm(r * .5, .4, 1.2, .3, Vector3(wind.x * .4, 3.2, wind.z * .4), r * .35, r * .75, up)
		p.spread = 30
		L1.append(_burn_part(node, 16, .9, p, _puffmat(Color(.06, .05, .04), 1.15, .55, .85, 2, .12)))
	var p2 := _pm(r * .4, .8, 1.8, .1, Vector3(wind.x * .55, 1.7, wind.z * .55), r * .5, r * .9, curve([Vector2(0, .5), Vector2(1, 4.2)]))
	p2.spread = 18
	L1.append(_burn_part(node, 26, 6.0, p2, _puffmat(Color(.055, .05, .05) if not smoke_only else Color(.3, .3, .3), 0.0, 1, .55, 1, .1)))
	var a := AudioStreamPlayer3D.new()
	if not smoke_only:
		a.stream = L.snd("fire", true)
		a.unit_size = 5
		node.add_child(a)
		a.play()
	get_tree().create_timer(secs).timeout.connect(func():
		if is_instance_valid(node):
			for g in L1: g.emitting = false
			a.stop()
			get_tree().create_timer(7.0).timeout.connect(func(): if is_instance_valid(node): node.queue_free()))

func _burn_part(n: Node3D, c: int, life: float, p: ParticleProcessMaterial, m: Material) -> GPUParticles3D:
	var g := _emit(c, life, p, _quad(m), Vector3.ZERO, 60, 0.0, true)
	g.reparent(n, false)
	return g

func _process(dt: float) -> void:
	var i := 0
	while i < _anim.size():
		var a: Dictionary = _anim[i]
		a.t += dt
		var u: float = a.t / a.T
		if u >= 1.0:
			if a.k == "light": _light.visible = false
			else: a.n.queue_free()
			_anim.remove_at(i)
			continue
		match a.k:
			"light": _light.light_energy = a.e * pow(1.0 - u, 2.2) * randf_range(.85, 1.1)
			"flash": a.n.scale = Vector3.ONE * a.R * (.5 + .7 * u) * (1.0 - u * u)
			"shock":
				a.n.scale = Vector3.ONE * 2.0 * (a.R * .8 + a.t * (345.0 + 500.0 * exp(-a.t * 40.0)))
				a.m.set_shader_parameter("k", 1.0 - u)
		i += 1
