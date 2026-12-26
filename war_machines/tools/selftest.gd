extends SceneTree
## Проверка физики без графики: godot --headless --path . --script res://tools/selftest.gd
## Можно запускать частями: ... -- ground apc boat plane heli crash inside
const Parts := preload("res://parts.gd")
var world
var fx
var v
var fails := 0

func _initialize() -> void:
	_run()

func start(design, spot: int, off := 1.2):
	if v: v.queue_free()
	v = load("res://vehicle.gd").new()
	v.world = world
	v.fx = fx
	root.add_child(v)
	v.note.connect(func(t): print("   note: ", t))
	v.setup(design)
	var s = world.spawn(spot)
	v.global_transform = Transform3D(Basis(Vector3.UP, s[1]), s[0] + Vector3.UP * off)
	v.linear_velocity = Vector3(0, 0, -s[2])
	v.prev_v = v.linear_velocity
	if s[2] > 0: v.throttle = 0.8

func wait(t: float, every := 0.0) -> void:
	var n := int(t * 120)
	for i in n:
		await physics_frame
		if every > 0 and i % int(every * 120) == 0:
			var e: Vector3 = v.global_rotation_degrees
			print("   t=%.1f pos=%s v=%.1f км/ч vy=%.1f rot=(%.0f %.0f %.0f) aoa=%.1f thr=%.2f gear=%d parts=%d" % [i / 120.0, v.global_position.snapped(Vector3.ONE * 0.1), v.linear_velocity.length() * 3.6, v.linear_velocity.y, e.x, e.y, e.z, v.aoa, v.throttle, v.gear + 1, v.parts.size()])

func check(n: String, ok: bool, info = "") -> void:
	print(("OK   " if ok else "FAIL ") + n + "  " + str(info))
	if not ok: fails += 1

func _run() -> void:
	world = load("res://world.gd").new()
	fx = load("res://fx.gd").new()
	fx.world = world
	world.fx = fx
	root.add_child(world)
	world.wind_k = 0
	world.sea = 0
	root.add_child(fx)
	fx.message.connect(func(t): print("   msg: ", t))
	await physics_frame
	await physics_frame
	var sp = world.get_world_3d().direct_space_state
	for p in [Vector2(-420, -100), Vector2(-700, 333), Vector2(610, -815)]:
		var h = sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 500, p.y), Vector3(p.x, -100, p.y), 1))
		check("рельеф совпадает с height()", h and absf(h.position.y - world.height(p.x, p.y)) < 1.5, [h.position.y if h else null, world.height(p.x, p.y)])
	for n in Parts.TEMPLATES:
		var d = Parts.template(n)
		var occ := {}
		var over := 0
		for c in d:
			for q in Parts.cells(d[c][0], c, d[c][2] if d[c].size() > 2 else {}):
				if occ.has(q): over += 1
				occ[q] = 1
		start(d, 0)
		check(n + ": сборка", over == 0 and v.parts.size() == d.size(), "деталей %d/%d наложений %d масса %.1f т тип %s cm %s" % [v.parts.size(), d.size(), over, v.mass / 1000, v.kind, v.com])
	var only := OS.get_cmdline_user_args()
	for t in ["ground", "apc", "boat", "plane", "heli", "crash", "inside"]:
		if only.is_empty() or t in only:
			await call("_t_" + t)
	print("ОШИБОК: ", fails)
	quit(fails)

func _t_ground() -> void:
	print("== Танк")
	start(Parts.template("Танк"), 0)
	await wait(3)
	var p0: Vector3 = v.global_position
	check("стоит", v.linear_velocity.length() < 0.05 and v.on_ground and v.parts.size() == 38, [v.linear_velocity.length(), v.global_position.y - 8, v.parts.size()])
	v.in_y = 1
	await wait(16, 4)
	check("разгон", v.speed * 3.6 > 35 and v.speed * 3.6 < 75, v.speed * 3.6)
	check("едет прямо", absf(v.global_position.x) < 3, v.global_position.x)
	v.in_y = 0; v.brake = true
	p0 = v.global_position
	await wait(4)
	check("тормоз", v.linear_velocity.length() < 0.1, v.global_position.distance_to(p0))
	v.brake = false; v.in_x = 1
	var y0: float = v.global_rotation.y
	await wait(2)
	check("разворот вправо на месте", v.angular_velocity.y < -0.28, v.angular_velocity.y)
	v.in_x = 0
	await wait(1.5)
	start(Parts.template("Танк"), 1)
	v.global_position = Vector3(150, 9.2, 80)
	v.has_aim = true
	v.aim = world.targets[0].global_position + Vector3.UP * 1.2
	await wait(4)
	v.fire1 = true
	var mv := 0.0
	for i in 60:
		await physics_frame
		mv = maxf(mv, v.linear_velocity.length())
	check("выстрел и отдача", mv > 0.04 and mv < 2.0, mv)
	await wait(1)
	check("цель поражена", world.killed == 1, world.killed)
	v.fire1 = false
	start(Parts.template("Танк"), 1)
	v.global_position = Vector3(140, 9.4, 185)
	v.in_y = 1
	for i in 14:
		await wait(1)
	check("подъём 30°", v.global_position.y > 14 or v.global_position.z < 130, v.global_position)

func _t_apc() -> void:
	print("== Бронемашина")
	start(Parts.template("Бронемашина"), 1)
	await wait(2)
	v.in_y = 0.25
	await wait(24, 3)
	check("проехала бугры", v.global_position.z < 135 and v.global_basis.y.y > 0.8, v.global_position)
	start(Parts.template("Бронемашина"), 0)
	v.in_y = 1
	await wait(12, 4)
	v.in_x = 1
	await wait(3, 1)
	check("поворот на скорости", v.global_basis.y.y > 0.8 and v.angular_velocity.y < -0.1, v.angular_velocity.y)
	start(Parts.template("Бронемашина"), 3)
	await wait(6)
	check("БТР плавает", v.global_position.y > -1.5 and v.global_basis.y.y > 0.9, [v.global_position, v.global_basis.y.y])
	start(Parts.template("Танк"), 3)
	await wait(4)
	check("танк тонет", v.global_position.y < -4, v.global_position.y)

func _t_boat() -> void:
	print("== Катер")
	start(Parts.template("Катер"), 3)
	await wait(4)
	check("плавает", v.global_position.y > -1.2 and v.global_basis.y.y > 0.95, [v.global_position, v.global_rotation_degrees])
	v.in_y = 1
	await wait(14, 3)
	check("ход", v.speed * 3.6 > 25, v.speed * 3.6)
	v.in_x = 1
	await wait(3, 1)
	check("руль вправо", v.angular_velocity.y < -0.1 and v.global_basis.y.y > 0.6, v.angular_velocity.y)

func _t_plane() -> void:
	for n in ["Самолёт", "Реактивный"]:
		print("== ", n)
		start(Parts.template(n), 0)
		await wait(2)
		check("стоит", v.linear_velocity.length() < 0.3 and v.parts.size() == Parts.template(n).size(), [v.linear_velocity.length(), v.global_rotation_degrees])
		v.throttle = 1.0
		for i in 3000:
			await physics_frame
			v.in_y = -0.5 if v.speed > 40 and v.global_position.y < 25 else 0.0
			if i % 240 == 0: await wait(0.02, 0.01)
			if v.global_position.y > 60: break
		check("взлёт", v.global_position.y > 20 and v.global_position.z > -480 and v.parts.size() > 10, [v.global_position, v.speed * 3.6])
		start(Parts.template(n), 4)
		await wait(10, 2)
		check("ровный полёт", absf(v.linear_velocity.y) < 15 and v.global_basis.y.y > 0.9 and not v.stalled, v.linear_velocity)
		v.in_x = 1
		await wait(6, 1)
		check("вираж вправо", v.global_basis.x.y < -0.5 and v.linear_velocity.x > 5, v.linear_velocity)
		v.in_x = 0
		await wait(5, 1)
		check("выравнивание", v.global_basis.y.y > 0.93, v.global_basis.y.y)
		v.in_y = -1
		await wait(3, 1)
		check("набор высоты", v.linear_velocity.y > 10, v.linear_velocity.y)
		start(Parts.template(n), 4)
		v.assist = false
		await wait(10, 2)
		check("без помощника: полёт устойчив", v.global_basis.y.y > 0.3, v.global_rotation_degrees)

func _t_heli() -> void:
	print("== Вертолёт")
	start(Parts.template("Вертолёт"), 0)
	await wait(3)
	check("стоит", v.linear_velocity.length() < 0.2, [v.linear_velocity.length(), v.global_rotation_degrees])
	v.in_lift = 1
	await wait(5, 1)
	v.in_lift = 0
	await wait(4, 1)
	check("висит", absf(v.linear_velocity.y) < 0.7 and v.global_basis.y.y > 0.98 and absf(v.angular_velocity.y) < 0.1 and v.global_position.y > 20, [v.linear_velocity, v.angular_velocity])
	v.in_y = 1
	await wait(10, 2)
	check("летит вперёд", v.speed * 3.6 > 100 and v.global_position.y > 15, v.speed * 3.6)
	v.in_y = 0; v.in_yaw = 1
	await wait(2, 1)
	check("рыскание вправо", v.angular_velocity.y < -0.2, v.angular_velocity.y)
	v.in_yaw = 0
	for p in v.parts.duplicate():
		if p.id == "tail": v._remove([p], true)
	await wait(2, 1)
	check("без хвостового винта крутит", absf(v.angular_velocity.y) > 0.8, v.angular_velocity.y)

func _t_crash() -> void:
	print("== Авария")
	start(Parts.template("Самолёт"), 4)
	v.global_position = Vector3(0, 60, 300)
	v.global_rotation.x = -0.9
	v.linear_velocity = -v.global_basis.z * 80
	v.prev_v = v.linear_velocity
	await wait(3)
	check("разрушение при ударе", v.parts.size() < 15, v.parts.size())

func _t_inside() -> void:
	print("== Настройки и внутренности")
	for id in Parts.T: # крайние значения всех настроек не должны ломать деталь
		for side in [2, 3]:
			var g := {}
			for p in Parts.params(id):
				g[p[0]] = p[side] if not p[2] is Array else (0 if side == 2 else p[2].size() - 1)
			var m := Parts.mass(id, g)
			var cor := []
			for i in 24: cor.append(randf_range(-0.3, 0.3))
			g.cor = cor
			for k in Parts.SLOTS: g["k_" + k] = "ff8800"
			m = Parts.mass(id, g)
			var n = Parts.visual(id, Vector3i(1, 0, 0), g)
			for q in n.find_children("*", "MeshInstance3D", true, false):
				if q.mesh and not q.mesh.get_aabb().is_finite(): check("меш " + id, false, q.name)
			if not (m > 0.0 and m < 1500000.0) or Parts.shape(id, g) == null: check("деталь " + id, false, [g, m])
			n.free()
	check("крайние настройки всех деталей", true)
	var d := Parts.template("Танк")
	for c in d:
		if d[c][0] == "diesel": d[c] = ["diesel", 0, {pw = 1500, turbo = 100}]
	start(d, 0)
	await wait(1)
	var f0: float = v.fuel
	v.in_y = 1
	await wait(20, 5)
	check("мощный мотор быстрее", v.speed * 3.6 > 55, [v.speed * 3.6, v.mass])
	check("топливо расходуется", v.fuel < f0 - 3.0, [f0, v.fuel])
	v.temp = 60.0
	await wait(30)
	check("наддув греет мотор", v.temp > 90, v.temp)
	start(Parts.template("Танк"), 0)
	await wait(1)
	for w in v.parts:
		if w.mod == "fuel": w.amt = 0.0
		if w.id == "diesel": w.tank = 0.1
	v.in_y = 1
	await wait(8)
	check("без топлива не едет", v.speed < 3.0, v.speed)
	start(Parts.template("Танк"), 0)
	await wait(1)
	var gd := Parts.gun("turret", {})
	v.take_hit(v.global_position + Vector3(0, 0.3, -3.4), Vector3(0, 0, 1) * 900, gd, 40.0, Vector3(0, 0, -1))
	await wait(0.2)
	check("слабый снаряд не пробил", v.parts.all(func(p): return p.hp > 80.0))
	for i in 6: v.take_hit(v.global_position + Vector3(2.6, 0.2, 2), Vector3(-1, 0, 0) * 900, gd, 450.0, Vector3(1, 0, 0))
	await wait(1)
	check("сильный пробил борт", v.parts.any(func(p): return p.hp < 80.0) or v.parts.size() < 38, v.parts.size())
	d = Parts.template("Реактивный")
	for c in d:
		if d[c][0] == "wing": d[c] = ["wing", 0, {thk = 5, swp = 0}]
	start(d, 4)
	v.linear_velocity = Vector3(0, 0, -260)
	v.prev_v = v.linear_velocity
	v.assist = false
	v.in_y = -1
	await wait(3)
	check("тонкое крыло ломается от перегрузки", v.parts.size() < d.size() or v.parts.any(func(p): return p.id == "wing" and Parts.val("wing", p.g, "sp") < 3), v.parts.size())
	print("== Ветер, волны, ответный огонь")
	world.wind_k = 2
	world.sea = 1
	start(Parts.template("Самолёт"), 4)
	await wait(12, 4)
	check("полёт в сильный ветер", v.global_basis.y.y > 0.7 and v.global_position.y > 380, v.global_position)
	start(Parts.template("Катер"), 3)
	var lo := 9.0
	var hi := -9.0
	await wait(3)
	for i in 900:
		await physics_frame
		lo = minf(lo, v.global_position.y)
		hi = maxf(hi, v.global_position.y)
	check("качает на волнах", hi - lo > 0.15 and v.global_basis.y.y > 0.85, hi - lo)
	world.wind_k = 0
	world.reset_targets()
	world.hostile = true
	start(Parts.template("Танк"), 1)
	v.global_position = Vector3(160, 9.0, 110)
	world.car = v
	var hp0: float = 100.0 * v.parts.size()
	for i in 24:
		await wait(1)
		if v.parts.is_empty(): break
	var hp := 0.0
	for p in v.parts: hp += p.hp
	check("мишени стреляют и попадают", hp < hp0, [hp0, hp, v.parts.size()])
	world.hostile = false
	print("== Лепка и разрушения")
	for n in Parts.TEMPLATES:
		var t := Parts.template(n)
		for k in Parts.PRESETS.size(): Parts.preset(t, k)
		var bad := 0
		for c in t:
			var m := Parts.mass(t[c][0], t[c][2] if t[c].size() > 2 else {})
			if is_nan(m) or m <= 0.0: bad += 1
		check("лепка: " + n, bad == 0, bad)
	var q := Parts.template("Танк")
	var hc := []
	for c in q:
		if q[c][0] in Parts.HULL: hc.append({k = c, p = Parts.corners(q[c][0], q[c][2] if q[c].size() > 2 else {}), r = 0.5})
	var t0 := Time.get_ticks_usec()
	for i in 5: Parts.Hull.build(hc.map(func(e): return {k = e.k, r = e.r, p = PackedVector3Array(Array(e.p).map(func(x): return x + Vector3(e.k)))}), 2)
	print("   оболочка танка: %.1f мс" % ((Time.get_ticks_usec() - t0) / 5000.0))
	start(Parts.template("Танк"), 0)
	await wait(1)
	var track = null
	for p in v.parts:
		if p.id == "track" and p.cell.x > 0: track = p; break
	v._hurt(track, 60.0)
	await wait(0.2)
	check("гусеница слетела", v.tracks.size() == 1 and track.has("thrown"), v.tracks.size())
	v.in_y = 1
	await wait(3)
	check("без гусеницы тянет вбок", absf(v.global_rotation.y) > 0.15 or v.speed < 4.0, [v.global_rotation.y, v.speed])
	v.in_y = 0
	for w in v.wheels:
		if w.has("thrown"): w.thrown = 0.05
	await wait(0.5)
	check("гусеницу натянули", v.tracks.size() == 2, v.tracks.size())
	var n0: int = fx.bits.size()
	for p in v.parts:
		if p.mod == "ammo":
			for o in v.parts:
				if o.id == "turret":
					o.toss = true
					v._hurt(o, 101.0)
	await wait(0.3)
	check("башню срывает целиком", not v.parts.any(func(p): return p.id == "turret") and fx.bits.size() > n0, fx.bits.size())
	start(Parts.template("Самолёт"), 4)
	await wait(0.5)
	var wp = null
	for p in v.parts:
		if p.id == "wing" and p.cell.x == 4: wp = p
	var m0: float = v.mass
	v._hurt(wp, 120.0)
	await wait(0.4)
	check("крыло ломается по месту", v.mass < m0 and v.parts.has(wp) and Parts.val("wing", wp.g, "sp") < 3, Parts.val("wing", wp.g, "sp"))
	start(Parts.template("Бронемашина"), 0)
	await wait(0.5)
	var pc: int = v.parts.size()
	v.linear_velocity = Vector3(0, 0, -30)
	v.hits.append([v.by_cell[Vector3i(1, 1, -2)], 26.0, Vector3(1, 1, -3), Vector3(0, 0, 1)])
	await wait(0.5)
	check("сильный удар разваливает на куски", v.parts.size() < pc, [pc, v.parts.size(), fx.bits.size()])
	print("== Ёлки, остов, гусеницы")
	for n in ["Танк", "Бронемашина"]:
		start(Parts.template(n), 1)
		await wait(0.5)
		var ti := 0
		for i in world.tree_x.size(): # ель на ровном месте
			var o: Vector3 = world.tree_x[i].origin
			if absf(world.height(o.x, o.z + 14) - o.y) < 0.9 and absf(world.height(o.x, o.z + 7) - o.y) < 0.6 and world.height(o.x, o.z) > 6.0:
				ti = i
				break
		var o: Vector3 = world.tree_x[ti].origin
		v.global_transform = Transform3D(Basis.IDENTITY, Vector3(o.x, world.height(o.x, o.z + 12) + 1.3, o.z + 12))
		v.linear_velocity = Vector3(0, 0, -22)
		v.prev_v = v.linear_velocity
		var c0: int = v.parts.size()
		await wait(0.9)
		check(n + " валит ёлку", world.felled.has(ti) and v.parts.size() > c0 * 0.8 and v.linear_velocity.length() > 8.0, [world.felled.size(), c0, v.parts.size(), v.linear_velocity.length()])
	world.regrow()
	start(Parts.template("Танк"), 0)
	await wait(1)
	for p in v.parts.duplicate():
		if p.id == "cockpit": v._hurt(p, 150.0)
	await wait(0.5)
	check("без кабины остаётся остов", v.wreck and v.parts.size() > 20, v.parts.size())
	for p in v.parts.duplicate():
		if p.id == "track" and p.cell.x > 0: v._hurt(p, 150.0)
	await wait(0.5)
	check("гусеница без катков падает", v.tracks.size() <= 1, v.tracks.size())
	v._remove(v.parts.duplicate(), true)
	await wait(0.3)
	check("лент в воздухе не остаётся", v.tracks.is_empty() and v.mounted.find_children("*", "MultiMeshInstance3D", true, false).is_empty() and v.speed == 0.0, v.tracks.size())
