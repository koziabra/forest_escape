extends Node3D
## Снаряды, взрывы, обломки.

const Parts := preload("res://parts.gd")
var world
var shells: Array = []
var bits: Array = []       # временные объекты: [узел, время жизни, рост]
var sounds := {}
signal message(text)

func _ready() -> void:
	sounds.boom = _noise(1.4, 3.5, 0.06)
	sounds.gun = _noise(0.7, 7.0, 0.16)
	sounds.pop = _noise(0.12, 30.0, 0.5)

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
	for s in shells:
		s.node.queue_free()
	shells.clear()
	for b in bits:
		if is_instance_valid(b[0]):
			b[0].queue_free()
	bits.clear()

func shoot(id: String, at: Vector3, vel: Vector3, from) -> void:
	var g: Dictionary = Parts.GUNS[id]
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
			flash(at, 1.6 if id == "turret" else 0.35, 0.09)
		sound("gun" if id in ["turret", "rockets"] else "pop", at, 6.0 if id == "turret" else -6.0, 0.6 if id == "turret" else 1.0)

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
			flash(r[0], 0.6 + s.g.boom * 0.4, 0.4, Color(0.8, 0.9, 1.0))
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
		if s.vel.length() > 0.5 and absf(s.vel.normalized().y) < 0.999:
			s.node.look_at(s.pos + s.vel)

## Возвращает true, если снаряд закончил полёт (false — рикошет).
func _impact(s: Dictionary, hit: Dictionary) -> bool:
	var g: Dictionary = s.g
	var body = hit.collider
	if body is RigidBody3D:
		body.apply_impulse(s.vel * g.m * 0.8, hit.position - body.global_position)
	if body.has_meta("target"):
		var cs: float = absf(s.vel.normalized().dot(hit.normal))
		var tg = body.get_meta("target")
		if cs < 0.3 and s.id in ["turret", "auto", "mg"]:
			if s.id != "mg":
				message.emit("Рикошет!")
			sound("pop", hit.position, 0.0, 2.0)
			s.vel = s.vel.bounce(hit.normal) * 0.5
			s.pos = hit.position + hit.normal * 0.1
			return false
		var pen: float = g.pen * (s.vel.length() / g.v if g.v > 100.0 and not g.has("burn") else 1.0)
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
			sound("pop", hit.position, 0.0, 0.7)
	else:
		flash(hit.position, 0.15, 0.08)
	return true

func explode(at: Vector3, r: float, dmg: float, skip = null) -> void:
	flash(at, r * 0.7, 0.35)
	for i in 6:
		smoke(at + Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1)) * r * 0.35, r * 0.35)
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
	bits.append([_ball(at, r, Color(0.2, 0.19, 0.18, 0.55)), randf_range(1.2, 2.4), 0.6, 2.4])

func debris(p: Dictionary, vel: Vector3) -> void:
	var rb := RigidBody3D.new()
	rb.collision_layer = 8
	rb.collision_mask = 1
	rb.mass = p.mass
	var cs := CollisionShape3D.new()
	cs.shape = Parts.shape(p.id)
	rb.add_child(cs)
	add_child(rb)
	var tr: Transform3D = p.node.global_transform.orthonormalized()
	rb.global_transform = tr
	p.node.reparent(rb)
	cs.position = Parts.center(p.id, p.cell)
	rb.linear_velocity = vel + Vector3(randf_range(-1, 1), randf_range(0, 2), randf_range(-1, 1)) * 1.5
	rb.angular_velocity = Vector3(randf(), randf(), randf()) * 4.0
	bits.append([rb, 25.0, 0.0, 25.0])
	sound("pop", tr.origin, 4.0, 0.4)
	if p.id in ["diesel", "motor", "prop", "jet", "rotor"]:
		smoke(tr.origin, 1.0)

func _process(dt: float) -> void:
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
