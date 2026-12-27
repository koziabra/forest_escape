class_name GroundFx
extends Node3D
# Ноги и земля: отпечатки подошв в грязи, брызги и круги в лужах, грязные следы на полу.
# Где сыро, а где лужа, считается по тем же узорам, что рисует ground.gdshader (карта baked/wet.bin).

const DROPS := 240
const OUT := 260            # следов на улице (потом самые старые исчезают)
const IN := 120             # следов в каждом доме

var w: World
var p: Player
var t := 0.0
var map := PackedByteArray()
var mud := [0.0, 0.0]       # грязь на ботинках (левый, правый)
var wet := [0.0, 0.0]       # вода на ботинках
var marks := {}             # дом -> {"mm", "n", "mat"}
var drops: MultiMesh
var drop_mat: ShaderMaterial
var drop_n := 0
var drop_end := 0.0
var rings: Array[Vector4] = []
var ring_n := 0
var ring_end := -1.0
var snd: AudioStreamPlayer
var sounds := {"water": [], "mud": []}
var last := {"water": -1, "mud": -1}
var count := {"mud": 0, "water": 0, "floor": 0}      # для проверок
var rng := RandomNumberGenerator.new()


func setup(wo: World, pl: Player) -> void:
	w = wo
	p = pl
	map = FileAccess.get_file_as_bytes("res://baked/wet.bin")
	snd = AudioStreamPlayer.new()
	snd.max_polyphony = 2
	add_child(snd)
	for i in 5: sounds.water.append(load("res://sounds/step_water%d.ogg" % (i + 1)))
	for i in 4: sounds.mud.append(load("res://sounds/step_mud%d.ogg" % (i + 1)))
	for i in 12: rings.append(Vector4(0, 0, -99, 0))
	drops = MultiMesh.new()
	drops.transform_format = MultiMesh.TRANSFORM_3D
	drops.use_custom_data = true
	drops.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	drop_mat = ShaderMaterial.new()
	drop_mat.shader = load("res://shaders/drop.gdshader")
	w._apply_vol(drop_mat, "house")
	q.material = drop_mat
	drops.mesh = q
	drops.instance_count = DROPS
	for i in DROPS:
		drops.set_instance_custom_data(i, Color(0, 0, 0, -99))
	_node(drops)


func _node(mm: MultiMesh) -> void:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(130, 15, 130))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)


func _process(dt: float) -> void:
	t += dt
	for s in 2:
		wet[s] = maxf(wet[s] - dt / 50.0, 0.0)
	if t < drop_end:
		drop_mat.set_shader_parameter("fx_t", t)
	if ring_end > 0.0:
		w.ground_mat.set_shader_parameter("fx_t", t)
		if t > ring_end:
			ring_end = -1.0
			w.ground_mat.set_shader_parameter("rings_on", 0.0)


# ---------------- где лужа ----------------
func _tex(layer: int, u: float, v: float) -> float:
	var x := fposmod(u, 1.0) * 256.0 - 0.5
	var y := fposmod(v, 1.0) * 256.0 - 0.5
	var i := int(floorf(x))
	var j := int(floorf(y))
	var fx := x - i
	var fy := y - j
	var o := layer * 65536
	var r := o + (j & 255) * 256
	var r1 := o + ((j + 1) & 255) * 256
	return lerpf(lerpf(map[r + (i & 255)], map[r + ((i + 1) & 255)], fx), lerpf(map[r1 + (i & 255)], map[r1 + ((i + 1) & 255)], fx), fy) / 255.0


func _grid(a: PackedFloat32Array, x: float, z: float) -> float:
	var u := clampf((x + 46.0) / 0.8, 0.0, 120.9)
	var v := clampf((z + 44.0) / 0.8, 0.0, 106.9)
	var i := int(u)
	var j := int(v)
	var k := j * 122 + i
	var fx := u - i
	var fz := v - j
	if fx > fz:
		return a[k] + (a[k + 1] - a[k]) * fx + (a[k + 123] - a[k + 1]) * fz
	return a[k] + (a[k + 122] - a[k]) * fz + (a[k + 123] - a[k + 122]) * fx


# x — насколько протоптано, y — сырость, z — лужа
func soil(x: float, z: float) -> Vector3:
	var k := _grid(w.gk, x, z)
	if k < 0.3:
		return Vector3(k, 0, 0)
	var low := _tex(0, x * 0.19 + 0.37, z * 0.19 + 0.37) + (_tex(1, x * 0.9, z * 0.9) - 0.5) * 0.12 - (_tex(2, x / 1.9 * 0.9, z / 1.9 * 0.9) * 2.0 - 1.0) * 0.10
	var ao := 1.0
	if w.gao_img:
		var g := w.gao_r
		var q := Vector2((x - g.x) / g.z, (z - g.y) / g.w)
		if q.x > 0.0 and q.x < 1.0 and q.y > 0.0 and q.y < 1.0:
			ao = w.gao_img.get_pixel(int(q.x * w.gao_img.get_width()), int(q.y * w.gao_img.get_height())).r
	return Vector3(k, smoothstep(0.40, 0.62, low) * smoothstep(0.35, 0.95, k) * smoothstep(0.55, 0.9, ao), smoothstep(0.62, 0.70, low) * smoothstep(0.75, 0.98, k) * smoothstep(0.7, 0.95, ao))


# стоит ли точка на голой земле (а не на полу или крыльце)
func on_soil(q: Vector3) -> bool:
	return q.y - _grid(w.gh, q.x, q.z) < 0.05


# насколько нога уходит вниз
func sink(q: Vector3) -> float:
	if not on_soil(q):
		return 0.0
	var s := soil(q.x, q.z)
	return maxf(0.034 * s.z, 0.012 * s.y)


# ---------------- шаги ----------------
func land(s: int, pos: Vector3, yaw: float, vel: Vector3) -> void:
	var bs := Basis(Vector3.UP, yaw + PI)
	var c := pos + bs.z * 0.062      # середина подошвы
	var r := PhysicsRayQueryParameters3D.create(c + Vector3(0, 0.35, 0), c - Vector3(0, 0.35, 0))
	r.exclude = [p.get_rid()]
	r.collision_mask = 1
	var h := get_world_3d().direct_space_state.intersect_ray(r)
	if h.is_empty() or h.normal.y < 0.7:
		return
	var at: Vector3 = h.position
	var sp := vel.length()
	var pw := clampf(sp / 1.75, 0.0, 1.5)
	if not on_soil(at):
		if mud[s] > 0.07:
			_mark(s, at, h.normal, bs, 1.0, mud[s])
			mud[s] *= 0.87
			count.floor += 1
		if wet[s] > 0.10:
			_mark(s, at, h.normal, bs, 2.0, wet[s])
			wet[s] *= 0.84
			count.floor += 1
		return
	var g := soil(at.x, at.z)
	if g.z > 0.35:
		count.water += 1
		_splash(at, vel, 0.25 + pw)
		_say("water", lerpf(-22.0, -8.0, clampf(pw, 0.0, 1.0)))
		wet[s] = 1.0
		mud[s] = maxf(mud[s] * 0.7, 0.35)      # вода смывает часть грязи
	elif g.y > 0.18:
		count.mud += 1
		_mark(s, at, h.normal, bs, 0.0, 0.70 + 0.30 * g.y)
		if pw > 0.2:
			_spatter(at, vel, pw * g.y)
		_say("mud", lerpf(-26.0, -13.0, clampf(pw, 0.0, 1.0)) + 4.0 * (g.y - 1.0))
		mud[s] = minf(mud[s] + 0.35 + 0.4 * g.y, 1.0)
	elif g.x > 0.55:      # сухая тропинка: лёгкий отпечаток
		_mark(s, at, h.normal, bs, 0.0, 0.50)
		mud[s] = maxf(mud[s] * 0.96, 0.12)
	else:                 # трава вытирает ботинки
		mud[s] *= 0.93


# нога вышла из лужи — с неё капает
func lift(s: int, pos: Vector3, sp: float) -> void:
	var c := pos + Basis(Vector3.UP, p.yaw + PI).z * 0.1
	if wet[s] > 0.9 and on_soil(c) and soil(c.x, c.z).z > 0.35:
		var y := _grid(w.gh, c.x, c.z)
		_ring(Vector2(c.x, c.z), 0.0, 0.45)
		for i in 5:
			_drop(Vector3(c.x, y + rng.randf_range(0.02, 0.10), c.z) + _disc(0.07), Vector3(p.velocity.x, 0, p.velocity.z) * rng.randf_range(0.3, 0.7) + Vector3(0, rng.randf_range(0.3, 1.0), 0), rng.randf_range(0.002, 0.0045), true, y)


func _say(n: String, db: float) -> void:
	var a: Array = sounds[n]
	var i := rng.randi() % a.size()
	if i == last[n]:
		i = (i + 1) % a.size()
	last[n] = i
	snd.stream = a[i]
	snd.volume_db = db + rng.randf_range(-1.5, 1.0)
	snd.pitch_scale = rng.randf_range(0.90, 1.10)
	snd.play()


# ---------------- следы ----------------
# вид: 0 — вмятина в земле, 1 — грязь на полу, 2 — вода на полу
func _mark(s: int, at: Vector3, n: Vector3, bs: Basis, kind: float, k: float) -> void:
	var z := Body.zone_at(Vector2(at.x, at.z))
	var key := "земля" if kind == 0.0 else z
	if not marks.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/print.gdshader")
		m.set_shader_parameter("sole", w.tex("sole"))
		m.set_shader_parameter("grime_tex", w.tex("grime"))
		w._apply_vol(m, "house" if kind == 0.0 else z)
		if kind == 0.0:
			w._apply_gao(m)
		m.render_priority = -1
		var q := PlaneMesh.new()
		q.size = Vector2(0.18, 0.36)
		q.material = m
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = q
		mm.instance_count = OUT if kind == 0.0 else IN
		mm.visible_instance_count = 0
		_node(mm)
		marks[key] = {"mm": mm, "n": 0, "mat": m}
	var e: Dictionary = marks[key]
	var mm: MultiMesh = e.mm
	var i: int = e.n % mm.instance_count
	e.n += 1
	mm.visible_instance_count = mini(e.n, mm.instance_count)
	var fw := (bs.z - n * bs.z.dot(n)).normalized().rotated(n, (0.10 if s == 0 else -0.10) + rng.randf_range(-0.05, 0.05))
	mm.set_instance_transform(i, Transform3D(Basis(n.cross(fw), n, fw), at + n * 0.004))
	e.mat.set_shader_parameter("fx_t", t)
	mm.set_instance_custom_data(i, Color(kind, clampf(k, 0.0, 1.0), t, 1.0 if s == 0 else -1.0))


# ---------------- вода и грязь летят ----------------
func _disc(r: float) -> Vector3:
	var a := rng.randf() * TAU
	var d := sqrt(rng.randf()) * r
	return Vector3(cos(a) * d, 0, sin(a) * d)


func _drop(from: Vector3, v: Vector3, size: float, water: bool, floor_y: float) -> void:
	var i := drop_n % DROPS
	drop_n += 1
	drops.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), from))
	drops.set_instance_custom_data(i, Color(v.x, v.y, v.z, t))
	drops.set_instance_color(i, Color(1.0 if water else 0.0, rng.randf(), clampf(from.y - floor_y, 0.0, 1.0), 1.0))
	drop_end = maxf(drop_end, t + 1.2)
	drop_mat.set_shader_parameter("fx_t", t)


func _splash(at: Vector3, vel: Vector3, k: float) -> void:
	_ring(Vector2(at.x, at.z), 0.0, 0.5 + 0.5 * minf(k, 1.2))
	var n := int(8 + 34 * k)
	var fw := vel * 0.45
	for i in n:
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var fine := rng.randf()
		var v := d * rng.randf_range(0.25, 1.25) * (0.5 + 0.6 * k) + fw * rng.randf_range(0.2, 1.0) + Vector3(0, rng.randf_range(0.5, 2.1) * (0.35 + 0.65 * k) * (0.55 + 0.45 * fine), 0)
		var from := at + Vector3(d.x * 0.06, 0.01, d.z * 0.06) + fw.normalized() * rng.randf_range(-0.08, 0.12)
		_drop(from, v, lerpf(0.0085, 0.0025, fine), true, at.y)
		if i < 4:      # крупные капли падают обратно и пускают свои круги
			var ft := 2.0 * v.y / 9.8
			_ring(Vector2(from.x + v.x * ft, from.z + v.z * ft), ft, 0.22)


func _spatter(at: Vector3, vel: Vector3, k: float) -> void:
	for i in int(3 + 9 * k):
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		_drop(at + d * 0.06 + Vector3(0, 0.01, 0), d * rng.randf_range(0.2, 0.8) + vel * rng.randf_range(0.1, 0.5) + Vector3(0, rng.randf_range(0.4, 1.3) * (0.5 + 0.5 * k), 0), rng.randf_range(0.002, 0.006), false, at.y)


func _ring(c: Vector2, delay: float, k: float) -> void:
	rings[ring_n % 12] = Vector4(c.x, c.y, t + delay, k)
	ring_n += 1
	ring_end = t + delay + 3.0
	w.ground_mat.set_shader_parameter("rings", rings)
	w.ground_mat.set_shader_parameter("fx_t", t)
	w.ground_mat.set_shader_parameter("rings_on", 1.0)
