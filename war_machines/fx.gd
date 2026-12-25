extends Node3D
## Снаряды, взрывы, обломки.

const Parts := preload("res://parts.gd")
var world
var shells: Array = []
var bits: Array = []       # временные объекты: [узел, время жизни, рост]
var sounds := {}
signal message(text)

const PN := 420
const MN := 700
var pm: MultiMesh          # все клубы дыма и пыли — один вызов отрисовки
var puffs: Array = []
var pi_ := 0
var marks: MultiMesh       # следы гусениц и колёс
var mi_ := 0
var puff_mat: ShaderMaterial
var acc := 0.0

func _ready() -> void:
	puff_mat = ShaderMaterial.new()
	puff_mat.shader = preload("res://puff.gdshader")
	puff_mat.set_shader_parameter("noise", Parts.noise_tex(false))
	pm = MultiMesh.new()
	pm.transform_format = MultiMesh.TRANSFORM_3D
	pm.use_colors = true
	pm.use_custom_data = true
	var qm := QuadMesh.new()
	qm.material = puff_mat
	pm.mesh = qm
	pm.instance_count = PN
	_multi(pm)
	for i in PN:
		puffs.append(null)
		pm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -900, 0)))
		pm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	marks = MultiMesh.new()
	marks.transform_format = MultiMesh.TRANSFORM_3D
	var mk := PlaneMesh.new()
	mk.size = Vector2.ONE
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.07, 0.05, 0.03, 0.5)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.roughness = 1.0
	mk.material = mm
	marks.mesh = mk
	marks.instance_count = MN
	_multi(marks)
	_clear_marks()
	sounds.boom = _noise(1.4, 3.5, 0.06)
	sounds.gun = _noise(0.7, 7.0, 0.16)
	sounds.pop = _noise(0.12, 30.0, 0.5)

func _multi(m: MultiMesh) -> void:
	var n := MultiMeshInstance3D.new()
	n.multimesh = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-9000, -900, -9000), Vector3(18000, 6000, 18000))
	add_child(n)

func _clear_marks() -> void:
	for i in MN:
		marks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -900, 0)))

func mark(at: Vector3, n: Vector3, dir: Vector3, w: float, ln: float) -> void:
	var x := dir.cross(n).normalized()
	marks.set_instance_transform(mi_, Transform3D(Basis(x * w, n, x.cross(n) * ln), at + n * 0.03))
	mi_ = (mi_ + 1) % MN

func puff(at: Vector3, vel: Vector3, sz: float, grow: float, life: float, col: Color, up := 0.0) -> void:
	puffs[pi_] = [at, vel, sz, grow, life, life, col, randf(), up]
	pi_ = (pi_ + 1) % PN

func fire(at: Vector3, r: float) -> void:
	puff(at, Vector3(randf_range(-0.5, 0.5), 2.0, randf_range(-0.5, 0.5)), r * 1.4, r, 0.5, Color(2.6, 1.0, 0.25, 0.85), 1.0)
	puff(at + Vector3.UP * r, Vector3(0, 2.5, 0), r * 1.8, r * 1.5, 2.2, Color(0.07, 0.065, 0.06, 0.6), 0.6)

## Пыль, выхлоп, брызги и следы от машины игрока.
func car_fx(car, dt: float) -> void:
	acc += dt
	var tick := acc > 0.05
	if tick: acc = 0.0
	for w in car.wheels:
		if not w.get("hit", false) or w.get("soft", 0.0) < 0.05: continue
		var last: Vector3 = w.get("mk", Vector3.INF)
		var ln := last.distance_to(w.pt)
		if ln > 0.8:
			if ln < 4.0:
				mark((last + w.pt) * 0.5, w.nrm, (w.pt - last) / ln, w.w, ln * 1.08)
			w.mk = w.pt
		var sp: float = maxf(absf(car.speed), absf(w.spin * w.r) * 0.6)
		if tick and sp > 3.0 and randf() < sp * 0.03 and w.pos.z > car.com.z:
			puff(w.pt + Vector3.UP * 0.2, car.linear_velocity * 0.25 + Vector3(randf_range(-1, 1), 0.7, randf_range(-1, 1)), 0.7, 2.2, 1.6, Color(0.36, 0.3, 0.2, 0.3))
	if not tick: return
	for p in car.parts:
		if p.id in ["diesel", "motor"] and car.power > 0.0 and randf() < 0.25 + car.load_now * 0.75:
			var dark: float = 0.25 - 0.17 * car.load_now
			puff(car.to_global(p.pos + Vector3(0, 0.5, 0.4)), car.linear_velocity * 0.6 + car.global_basis * Vector3(0, 1.2, 1.5), 0.25, 1.2, 1.1, Color(dark, dark, dark, 0.12 + 0.25 * car.load_now), 0.4)
		elif p.hp < 45.0 and randf() < 0.25:
			puff(car.to_global(p.pos), car.linear_velocity * 0.5 + Vector3.UP, 0.5, 1.6, 1.8, Color(0.09, 0.09, 0.09, 0.4), 0.7)
	if car.in_water and absf(car.speed) > 2.0:
		for s in [-1.0, 1.0]:
			var q: Vector3 = car.to_global(Vector3(s * car.half_gauge * 1.6, 0, car.com.z - car.radius * 0.6))
			q.y = world.wave(q.x, q.z) + 0.1
			puff(q, car.global_basis.x * s * 1.5 + Vector3.UP * minf(absf(car.speed) * 0.15, 2.0) + car.linear_velocity * 0.3, 0.5, 1.8, 0.9, Color(0.85, 0.92, 0.95, 0.4), -3.0)
	if not car.rotors.is_empty() and car.collective > 0.25:
		var gy: float = world.height(car.global_position.x, car.global_position.z)
		if car.global_position.y - gy < 14.0:
			var a := randf() * TAU
			var d := Vector3(cos(a), 0, sin(a))
			puff(Vector3(car.global_position.x, gy + 0.4, car.global_position.z) + d * 6.0, d * 9.0 + Vector3.UP, 1.2, 3.5, 1.3, Color(0.42, 0.36, 0.25, 0.25) if gy > 0.5 else Color(0.8, 0.88, 0.9, 0.3))
	if car.kind == "plane" and (car.g_load > 4.0 or car.mach > 0.93):
		for p in car.aero:
			if p.id == "wing" and randf() < 0.7:
				puff(car.to_global(p.pos + Vector3(p.side * 1.4, 0, 0.5)), car.linear_velocity * 0.85, 0.5, 0.6, 0.35, Color(0.95, 0.97, 1.0, 0.35))

## Синтез выстрела: шум через фильтр с затуханием.
func _noise(ln: float, decay: float, cut: float) -> AudioStreamWAV:
	var n := int(ln * 22050)
	var data := PackedByteArray()
	data.resize(n * 2)
	var y := 0.0
	for i in n:
		y += (randf_range(-1, 1) - y) * cut
		var s := y * exp(-decay * i / 22050.0) * minf(2.2, 0.55 / cut)
		data.encode_s16(i * 2, int(clampf(s, -1, 1) * 30000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = data
	return w

func sound(n: String, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = sounds[n]
	a.unit_size = 40.0
	a.max_db = 6.0
	a.volume_db = db
	a.pitch_scale = pitch * randf_range(0.93, 1.07)
	add_child(a)
	a.global_position = at
	a.finished.connect(a.queue_free)
	a.play()

func clear() -> void:
	_clear_marks()
	for i in PN:
		puffs[i] = null
		pm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	for s in shells:
		s.node.queue_free()
	shells.clear()
	for b in bits:
		if is_instance_valid(b[0]):
			b[0].queue_free()
	bits.clear()

func shoot(id: String, g: Dictionary, at: Vector3, vel: Vector3, from) -> void:
	var mi := MeshInstance3D.new()
	if id == "bomb":
		mi.mesh = Parts.visual("bomb", Vector3i.ZERO).get_node("m").mesh
	else:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.12, 5.0) if id == "turret" else (Vector3(0.14, 0.14, 1.2) if id == "rockets" else Vector3(0.05, 0.05, 6.0))
		bm.material = Parts.mat("glow")
		mi.mesh = bm
	add_child(mi)
	mi.global_position = at
	shells.append({id = id, pos = at, vel = vel, dir = vel.normalized() if vel.length() > 1.0 else Vector3.FORWARD, g = g, t = 0.0, node = mi, from = from})
	if id != "bomb":
		if id != "rockets":
			var q: float = g.cal / 125.0
			var d := vel.normalized()
			_light(at + d, 9.0 * q + 1.0, 14.0 * q + 3.0, 0.08)
			for i in (9 if q > 0.4 else 1):
				puff(at + d * i * 0.35 * q, d * randf_range(2, 14) * q + Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1)) * 2.0 * q, 0.5 * q + 0.15, 3.5 * q, 0.07 if i < 4 else 1.4, Color(3.0, 1.7, 0.6, 0.95) if i < 4 else Color(0.5, 0.48, 0.45, 0.4))
			if q > 0.4 and from and world.height(at.x, at.z) > at.y - 4.0: # дульная волна поднимает пыль
				for i in 8:
					var a := i * TAU / 8.0
					puff(Vector3(at.x, world.height(at.x, at.z) + 0.2, at.z), Vector3(cos(a), 0.15, sin(a)) * 5.0, 0.9, 3.0, 1.5, Color(0.38, 0.32, 0.22, 0.35))
		sound("gun" if id in ["turret", "rockets"] else "pop", at, 6.0 if id == "turret" else -6.0, clampf(0.6 * pow(125.0 / g.cal, 0.35), 0.45, 1.4) if id == "turret" else clampf(pow(30.0 / g.cal, 0.3), 0.6, 1.5))

static func step(pos: Vector3, vel: Vector3, dir: Vector3, g: Dictionary, t: float, dt: float) -> Array:
	var a: Vector3 = Vector3(0, -9.8, 0) - vel * vel.length() * float(g.k)
	if g.has("burn") and t < g.burn:
		a += dir * g.acc
	vel += a * dt
	return [pos + vel * dt, vel]

func _physics_process(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	for i in range(shells.size() - 1, -1, -1):
		var s = shells[i]
		s.t += dt
		var r := step(s.pos, s.vel, s.dir, s.g, s.t, dt)
		var q := PhysicsRayQueryParameters3D.create(s.pos, r[0], 7)
		if is_instance_valid(s.from):
			q.exclude = [s.from.get_rid()]
		var hit := space.intersect_ray(q)
		var done: bool = s.t > 40.0
		if hit:
			done = _impact(s, hit)
		elif r[0].y < 0.0:
			for _k in 3 + int(minf(s.g.boom, 8.0)) * 2:
				puff(r[0], Vector3(randf_range(-1, 1), randf_range(3, 8), randf_range(-1, 1)) * (0.4 + s.g.boom * 0.16), 0.4 + s.g.boom * 0.12, 1.0 + s.g.boom * 0.2, 1.3, Color(0.85, 0.92, 0.95, 0.6), -9.0)
			if s.g.boom > 3.0:
				explode(r[0], s.g.boom * 0.6, s.g.dmg * 0.4)
			done = true
		if done:
			s.node.queue_free()
			shells.remove_at(i)
			continue
		if not hit:
			s.pos = r[0]
			s.vel = r[1]
		s.node.global_position = s.pos
		if s.id == "rockets" and s.t < s.g.burn:
			puff(s.pos, -s.dir * 6.0, 0.35, 1.2, 0.9, Color(0.75, 0.74, 0.72, 0.45))
			puff(s.pos, s.vel * 0.8, 0.4, 0.0, 0.05, Color(3, 1.6, 0.5, 0.9))
		if s.vel.length() > 0.5 and absf(s.vel.normalized().y) < 0.999:
			s.node.look_at(s.pos + s.vel)

## Возвращает true, если снаряд закончил полёт (false — рикошет).
func _impact(s: Dictionary, hit: Dictionary) -> bool:
	var g: Dictionary = s.g
	var body = hit.collider
	if body is RigidBody3D:
		body.apply_impulse(s.vel * g.m * 0.8, hit.position - body.global_position)
	if body.has_method("take_hit"):
		var pw: float = g.pen * (s.vel.length() / g.v if g.v > 100.0 and not g.get("heat", false) else 1.0)
		body.take_hit(hit.position, s.vel, g, pw, hit.normal)
	if body.has_meta("target"):
		var cs: float = absf(s.vel.normalized().dot(hit.normal))
		var tg = body.get_meta("target")
		if cs < 0.3 and s.id in ["turret", "auto", "mg"] and not g.get("heat", false) and g.boom < 6.0:
			if s.id != "mg":
				message.emit("Рикошет!")
			sound("pop", hit.position, 0.0, 2.0)
			s.vel = s.vel.bounce(hit.normal) * 0.5
			s.pos = hit.position + hit.normal * 0.1
			return false
		var pen: float = g.pen * (s.vel.length() / g.v if g.v > 100.0 and not g.has("burn") and not g.get("heat", false) else 1.0)
		var armor: float = tg.armor / maxf(cs, 0.1) # наклон увеличивает приведённую толщину
		if pen >= armor:
			world.damage(body, g.dmg)
			if s.id != "mg":
				message.emit("Пробитие! Броня %d мм" % int(armor))
		elif s.id != "mg":
			message.emit("Не пробил: %d мм против %d мм" % [int(pen), int(armor)])
	if g.boom > 0.0:
		if g.boom > 3.0:
			explode(hit.position, g.boom, g.dmg * 0.5, body)
		else:
			flash(hit.position, g.boom, 0.15)
			puff(hit.position, hit.normal * 2.0, 0.4, 1.5, 0.7, Color(0.3, 0.27, 0.22, 0.5))
			sound("pop", hit.position, 0.0, 0.7)
	else:
		flash(hit.position, 0.12, 0.05)
		puff(hit.position, hit.normal * 1.5, 0.2, 1.0, 0.5, Color(0.36, 0.31, 0.23, 0.5))
	return true

func explode(at: Vector3, r: float, dmg: float, skip = null) -> void:
	_light(at + Vector3.UP, 18.0 + r * 2.0, 10.0 + r * 5.0, 0.35)
	var sq := sqrt(r)
	for i in 10:
		var d := Vector3(randf_range(-1, 1), randf_range(0.1, 1.3), randf_range(-1, 1)).normalized()
		puff(at + d * r * 0.15, d * sq * randf_range(1.5, 4.5), r * 0.45, r * 1.1, randf_range(0.25, 0.55), Color(3.2, randf_range(1.1, 1.9), 0.35, 0.95))
	for i in 12:
		var d := Vector3(randf_range(-1, 1), randf_range(0.2, 1.6), randf_range(-1, 1))
		var k := randf_range(0.06, 0.2)
		puff(at + d * r * 0.2, d * sq * 1.4, r * 0.5, r * 0.55, randf_range(1.8, 4.0), Color(k, k * 0.93, k * 0.85, 0.65), 0.5)
	for i in 12: # комья земли
		var d := Vector3(randf_range(-1, 1), randf_range(1.0, 2.5), randf_range(-1, 1))
		puff(at, d * sq * 3.0, 0.22 * sq, 0.1, 1.4, Color(0.13, 0.1, 0.07, 0.95), -9.8)
	sound("boom", at, 4.0 + r * 0.4, clampf(1.5 - r * 0.05, 0.6, 1.5))
	var q := PhysicsShapeQueryParameters3D.new()
	var sp := SphereShape3D.new()
	sp.radius = r * 1.5
	q.shape = sp
	q.transform.origin = at
	q.collision_mask = 6
	var seen := {}
	for h in get_world_3d().direct_space_state.intersect_shape(q, 24):
		var b = h.collider
		if seen.has(b):
			continue
		seen[b] = true
		var d: Vector3 = b.global_position - at
		var f := clampf(1.3 - d.length() / (r * 1.5), 0.0, 1.0)
		if b is RigidBody3D:
			b.apply_central_impulse((d.normalized() + Vector3.UP * 0.6) * f * minf(r * 900.0, b.mass * 12.0))
		if b.has_meta("target") and b != skip and dmg * f > b.get_meta("target").armor * 0.35:
			world.damage(b, dmg * f)

func _light(at: Vector3, e: float, rng: float, life: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.65, 0.3)
	l.light_energy = e
	l.omni_range = rng
	add_child(l)
	l.global_position = at
	bits.append([l, life, 0.0, life])

func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	return m

func _ball(at: Vector3, r: float, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = _unshaded(c)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at
	mi.scale = Vector3.ONE * r * 2.0
	return mi

func flash(at: Vector3, r: float, life: float, c := Color(1.0, 0.75, 0.35)) -> void:
	bits.append([_ball(at, r, c), life, 1.5, life])

func smoke(at: Vector3, r: float) -> void:
	for i in 4:
		puff(at, Vector3(randf_range(-1, 1), 1.5, randf_range(-1, 1)), r, r, randf_range(1.2, 2.6), Color(0.12, 0.115, 0.11, 0.55), 0.6)

func debris(p: Dictionary, vel: Vector3) -> void:
	var rb := RigidBody3D.new()
	rb.collision_layer = 8
	rb.collision_mask = 1
	rb.mass = maxf(p.mass, 1.0)
	var cs := CollisionShape3D.new()
	cs.shape = Parts.shape(p.id, p.g)
	rb.add_child(cs)
	add_child(rb)
	var tr: Transform3D = p.node.global_transform.orthonormalized()
	rb.global_transform = tr
	p.node.reparent(rb)
	cs.position = Parts.center(p.id, p.cell, p.g) + Parts.offset(p.id, p.cell, p.g)
	rb.linear_velocity = vel + Vector3(randf_range(-1, 1), randf_range(0, 2), randf_range(-1, 1)) * 1.5
	rb.angular_velocity = Vector3(randf(), randf(), randf()) * 4.0
	bits.append([rb, 25.0, 0.0, 25.0])
	sound("pop", tr.origin, 4.0, 0.4)
	if p.id in ["diesel", "motor", "prop", "jet", "rotor"]:
		smoke(tr.origin, 1.0)

func _process(dt: float) -> void:
	if world:
		puff_mat.set_shader_parameter("light", world.daylight)
	for i in PN:
		var q = puffs[i]
		if q == null: continue
		q[4] -= dt
		if q[4] <= 0.0:
			puffs[i] = null
			pm.set_instance_custom_data(i, Color(0, 0, 0, 0))
			continue
		q[1] *= 1.0 - minf(dt * (1.4 if q[8] > -1.0 else 0.2), 0.9)
		q[1].y += q[8] * dt
		q[0] += q[1] * dt
		if world and q[8] > -1.0: q[0] += world.wind(q[0]) * dt * 0.5
		q[2] += q[3] * dt
		var k: float = q[4] / q[5]
		var c: Color = q[6]
		c.a *= minf(k * 1.6, 1.0) * minf((1.0 - k) * 8.0 + 0.4, 1.0)
		pm.set_instance_transform(i, Transform3D(Basis.IDENTITY, q[0]))
		pm.set_instance_color(i, c)
		pm.set_instance_custom_data(i, Color(q[7], q[2], 0, 0))
	for i in range(bits.size() - 1, -1, -1):
		var b = bits[i]
		if not is_instance_valid(b[0]):
			bits.remove_at(i)
			continue
		b[1] -= dt
		if b[1] <= 0.0:
			b[0].queue_free()
			bits.remove_at(i)
		elif b[2] > 0.0:
			b[0].scale *= 1.0 + b[2] * dt
			var m: StandardMaterial3D = b[0].material_override
			m.albedo_color.a = clampf(b[1] / b[3], 0, 1) * 0.8
			if b[2] < 1.0:
				b[0].position.y += dt * 1.5
