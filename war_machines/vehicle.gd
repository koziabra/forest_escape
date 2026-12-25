extends RigidBody3D
## Собранная машина: одно твёрдое тело, силы считаются отдельно для каждой детали.

const Parts := preload("res://parts.gd")
const Track := preload("res://track.gd")
const RHO0 := 1.225
const GEARS := [0.12, 0.2, 0.32, 0.48, 0.7, 1.0]

signal part_lost(id)

var world            # world.gd
var fx               # fx.gd
var parts: Array = []      # активные детали (словари)
var by_cell := {}
var kind := "ground"       # ground / plane / heli
var assist := true
var com := Vector3.ZERO
var radius := 5.0

# Управление (задаёт main.gd)
var in_x := 0.0      # право +
var in_y := 0.0      # вперёд / нос вниз +
var in_yaw := 0.0    # право +
var in_lift := 0.0   # газ/высота +
var brake := false
var fire1 := false
var fire2 := false
var aim := Vector3.ZERO
var has_aim := false

# Показания
var throttle := 0.0
var speed := 0.0
var gear := 0
var rpm := 0.0
var aoa := 0.0
var g_load := 1.0
var on_ground := false
var in_water := false
var stalled := false
var ammo := {}
var reload_left := 0.0

var wheels: Array = []
var aero: Array = []
var thrusters: Array = []
var rotors: Array = []
var tails: Array = []
var guns: Array = []
var screws: Array = []
var tracks: Array = []
var power := 0.0
var drag_area := Vector3.ZERO    # Cd*A по осям
var drag_pos := Vector3.ZERO
var half_gauge := 1.0
var shift_t := 0.0
var steer := 0.0
var prev_v := Vector3.ZERO
var prev_w := Vector3.ZERO
var hold_pitch := 0.0
var i_pitch := 0.0
var i_roll := 0.0
var tail_fx := 0.0
var acc_f := 0.0
var collective := 0.0
var recoil: Array = []
var gun_t := {}
var mounted: Node3D
var hits: Array = []
var time := 0.0

func setup(design: Dictionary) -> void:
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 12
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.03
	collision_layer = 2
	collision_mask = 1 | 4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.45
	physics_material_override = pm
	mounted = Node3D.new()
	add_child(mounted)
	for c in connected(design):
		var id: String = design[c][0]
		var rot: int = design[c][1]
		var d: Dictionary = Parts.T[id]
		var b := Parts.basis_of(rot)
		var p := {id = id, cell = c, rot = rot, mass = d.mass, basis = b, pos = Vector3(c) + b * Parts.center(id, c), side = Parts.side(c), alive = true, cells = Parts.cells(id, c), used = false}
		p.node = Parts.visual(id, c)
		p.node.position = Vector3(c)
		p.node.basis = b
		mounted.add_child(p.node)
		var cs := CollisionShape3D.new()
		cs.shape = Parts.shape(id)
		cs.position = p.pos
		if id in ["track", "wheel", "wheel_s", "gear"]:
			cs.position.y += 0.1
		cs.basis = b
		cs.set_meta("part", p)
		add_child(cs)
		p.shape = cs
		if id == "rockets":
			p.rounds = 8
		for q in p.cells:
			by_cell[q] = p
		parts.append(p)
	_rebuild()
	_detect_kind()

## Клетки деталей, соединённых с кабиной.
static func connected(design: Dictionary) -> Array:
	var occ := {}
	var start = null
	for c in design:
		for q in Parts.cells(design[c][0], c):
			occ[q] = c
		if design[c][0] == "cockpit":
			start = c
	if start == null:
		return []
	var seen := {start: true}
	var queue := [start]
	while not queue.is_empty():
		var c = queue.pop_back()
		for q in Parts.cells(design[c][0], c):
			for n in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]:
				if occ.has(q + n) and not seen.has(occ[q + n]):
					seen[occ[q + n]] = true
					queue.append(occ[q + n])
	return seen.keys()

func _detect_kind() -> void:
	if not rotors.is_empty():
		kind = "heli"
	elif not thrusters.is_empty() and aero.any(func(p): return p.id == "wing"):
		kind = "plane"
	else:
		kind = "ground"

## Пересчёт массы, центра масс, моментов инерции и списков после сборки или поломки.
func _rebuild() -> void:
	var m := 0.0
	com = Vector3.ZERO
	for l in [wheels, aero, thrusters, rotors, tails, guns, screws]:
		l.clear()
	power = 0.0
	radius = 2.0
	for p in parts:
		m += p.mass
		com += p.pos * p.mass
	if m <= 0.0:
		return
	com /= m
	var inert := Vector3.ZERO
	for p in parts:
		var r: Vector3 = p.pos - com
		var s := Parts.size(p.id)
		inert += p.mass * Vector3(r.y * r.y + r.z * r.z + (s.y * s.y + s.z * s.z) / 12.0, r.x * r.x + r.z * r.z + (s.x * s.x + s.z * s.z) / 12.0, r.x * r.x + r.y * r.y + (s.x * s.x + s.y * s.y) / 12.0)
		radius = maxf(radius, r.length() + 1.0)
		match p.id:
			"track", "wheel", "wheel_s", "gear":
				p.r = {track = 0.43, gear = 0.35}.get(p.id, 0.55)
				p.trav = 0.35 if p.id == "track" else 0.45
				if not p.has("z"):
					p.z = Vector2.ZERO
					p.comp = 0.0
					p.n = 0.0
					p.spin = 0.0
				wheels.append(p)
			"wing", "stab", "fin": aero.append(p)
			"prop", "jet":
				if not p.has("spool"):
					p.spool = 0.0
				thrusters.append(p)
			"rotor": rotors.append(p)
			"tail": tails.append(p)
			"screw": screws.append(p)
			"diesel", "motor": power += Parts.T[p.id].power
		if Parts.GUNS.has(p.id):
			guns.append(p)
	mass = m
	center_of_mass = com
	inertia = inert
	half_gauge = 0.5
	var nw := 0
	for w in wheels:
		half_gauge = maxf(half_gauge, absf(w.pos.x - com.x))
		nw += 1
	for w in wheels: # подвеска подбирается под массу: статическая осадка около 15 см
		w.k = m * 9.8 / (nw * 0.15)
		w.c = 2.0 * 0.55 * sqrt(w.k * m / nw)
	_calc_drag()
	for t in tracks:
		t.queue_free()
	tracks.clear()
	var tn := {}
	for w in wheels:
		if w.id == "track":
			tn[w.cell] = w.node
	tracks = Track.build_all(tn, mounted)

## Сопротивление воздуха по силуэту: важно, что стоит первым в каждом столбце.
func _calc_drag() -> void:
	var front := {}
	var rear := {}
	var sx := {}
	var sy := {}
	for q in by_cell:
		var id: String = by_cell[q].id
		if id in ["wing", "stab", "fin"]:
			if id == "fin":
				continue
			sy[Vector2i(q.x, q.z)] = 0.0 # крыло считается отдельно
			continue
		var k := Vector2i(q.x, q.y)
		if not front.has(k) or q.z < front[k].z:
			front[k] = q
		if not rear.has(k) or q.z > rear[k].z:
			rear[k] = q
		sx[Vector2i(q.z, q.y)] = 1.0
		if not sy.has(Vector2i(q.x, q.z)):
			sy[Vector2i(q.x, q.z)] = 1.0
	drag_area = Vector3.ZERO
	drag_pos = Vector3.ZERO
	for k in front:
		drag_area.z += Parts.T[by_cell[front[k]].id].cd * 0.7 + 0.12
	for k in sx:
		drag_area.x += 0.9
		drag_pos += Vector3(0, k.y, k.x)
	if not sx.is_empty():
		drag_pos /= sx.size()
	for k in sy:
		drag_area.y += sy[k]

# ---------- Физика ----------

func _pv(at: Vector3) -> Vector3: # скорость точки корпуса (мировые координаты)
	return linear_velocity + angular_velocity.cross(at - to_global(com))

func _force(f: Vector3, at: Vector3) -> void:
	apply_force(f, at - global_position)

func _physics_process(dt: float) -> void:
	if parts.is_empty() or freeze:
		return
	time += dt
	_handle_damage()
	if parts.is_empty():
		return
	var b := global_basis
	var fwd := -b.z
	speed = linear_velocity.dot(fwd)
	var acc := (linear_velocity - prev_v) / dt
	g_load = lerpf(g_load, (acc + Vector3.UP * 9.8).dot(b.y) / 9.8, 0.05)
	acc_f = lerpf(acc_f, acc.dot(fwd) * signf(speed), 0.04)
	prev_v = linear_velocity
	prev_w = angular_velocity
	var rho := RHO0 * exp(-maxf(global_position.y, 0.0) / 8500.0)
	_ground(dt)
	_water(dt)
	_air(dt, rho)
	if kind == "heli" or not rotors.is_empty():
		_heli(dt, rho)
	_weapons(dt)
	for t in tracks:
		if in_view:
			t.refresh()

var in_view := true

func _ground(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	var up := global_basis.y
	var fwd := -global_basis.z
	var drive := in_y if kind == "ground" else 0.0
	var turn := in_x if kind == "ground" else (in_yaw if absf(in_yaw) > 0.05 else (in_x if kind == "plane" and on_ground else 0.0))
	steer = move_toward(steer, turn, dt * 2.5)
	var total_n := 0.0
	var drv_n := 0.0
	var side_n := [0.0, 0.0]
	var has_track := false
	on_ground = false
	for w in wheels:
		var top := to_global(w.pos)
		var ln: float = w.r + w.trav
		var q := PhysicsRayQueryParameters3D.create(top, top - up * ln, 5)
		var hit := space.intersect_ray(q)
		w.hit = not hit.is_empty() and hit.normal.dot(up) > 0.2
		w.n = 0.0
		if not w.hit:
			w.comp = 0.0
			w.z = Vector2.ZERO
			w.node.get_node("wheel").position.y = lerpf(w.node.get_node("wheel").position.y, -w.trav, 0.1)
			continue
		on_ground = true
		var comp: float = ln - top.distance_to(hit.position)
		w.pt = hit.position
		w.nrm = hit.normal
		w.mu = world.grip(hit.position, hit.collider) if world else 0.8
		var vup := _pv(hit.position).dot(up)
		var f: float = w.k * comp - w.c * vup
		if comp > w.trav: # отбойник подвески
			f += w.k * 6.0 * (comp - w.trav)
		w.n = clampf(f, 0.0, w.k * w.trav * 5.0)
		w.comp = comp
		w.node.get_node("wheel").position.y = -(ln - minf(comp, w.trav + 0.1) - w.r)
		total_n += w.n
		if w.id != "gear":
			drv_n += w.n
		if w.id == "track":
			has_track = true
			side_n[0 if w.pos.x < com.x else 1] += w.n
	# Коробка передач и мотор
	var vmax := 19.0 if wheels.any(func(p): return p.id == "track") else 30.0
	var av := absf(speed)
	var want := signf(drive)
	var opposite := want != 0.0 and speed * want < -0.8
	shift_t = maxf(shift_t - dt, 0.0)
	var top_v: float = GEARS[gear] * vmax
	var r := av / top_v
	if shift_t <= 0.0 and on_ground:
		# вверх — только если тяги следующей передачи хватит, чтобы не терять скорость (важно на подъёме)
		var pull := minf(power * 0.8 / top_v, total_n * 0.85) / mass
		if r > 0.95 and gear < (5 if speed > 0 else 1) and acc_f > pull * (1.0 - GEARS[gear] / GEARS[gear + 1]):
			gear += 1
			shift_t = 0.25
		elif gear > 0 and (av < GEARS[gear - 1] * vmax * 0.7 or (acc_f < -0.1 and av < GEARS[gear - 1] * vmax * 0.93)):
			gear -= 1
	var eng := clampf(r, 0.3, 1.1)
	if power <= 0.0:
		eng = 0.0
	rpm = lerpf(rpm, eng * 2200.0 if (absf(drive) > 0.05 or av > 1.0) else (700.0 if power > 0.0 else 0.0), dt * 6.0)
	var curve := 1.2 - 0.2 * eng if eng < 1.0 else maxf(0.0, 1.0 - (eng - 1.0) * 12.0)
	var f_drive := 0.0
	if not opposite and shift_t <= 0.0:
		f_drive = drive * power * 0.8 * curve / top_v
	if absf(drive) < 0.05 and av > 0.5: # торможение двигателем
		f_drive = -signf(speed) * minf(power * 0.05 / top_v, mass * 0.6)
	# Гусеничный поворот: разница тяги бортов
	var f_yaw := 0.0
	if has_track and power > 0.0 and absf(steer) > 0.02:
		var rate := -steer * lerpf(0.9, 0.35, clampf(av / 15.0, 0, 1))
		if speed < -1.0 and drive < 0.0:
			rate = -rate
		var yaw := angular_velocity.dot(up)
		f_yaw = clampf(inertia.y * (rate - yaw) * 9.0 / half_gauge * 0.5, -power * 0.8 / 2.0, power * 0.8 / 2.0)
	var stop := brake or opposite or (absf(drive) < 0.05 and av < 0.8 and f_yaw == 0.0 and (kind != "plane" or throttle < 0.02))
	for w in wheels:
		if not w.hit:
			w.spin = lerpf(w.spin, 0.0, dt)
			_spin_wheel(w, w.spin * dt)
			continue
		var f_dir := fwd
		if w.id == "wheel_s" or (w.id == "gear" and (w.pos.z - com.z) * _gear_sign() > 0.4):
			var a := -steer * deg_to_rad(32.0) / (1.0 + av * av / 220.0)
			a *= -1.0 if w.pos.z > com.z else 1.0 # задние колёса рулят в противофазе
			f_dir = fwd.rotated(up, a)
			w.node.get_node("wheel").rotation.y = a
		var nr: Vector3 = w.nrm
		f_dir = (f_dir - nr * f_dir.dot(nr)).normalized()
		var s_dir := f_dir.cross(nr)
		var v := _pv(w.pt)
		var vl := v.dot(f_dir)
		var vs := v.dot(s_dir)
		var me: float = maxf(w.n / 9.8, 1.0)
		var kz := me * 350.0
		var cz := me * 22.0
		var z: Vector2 = w.z
		z.y += vs * dt
		var fs := -(kz * z.y + cz * vs)
		var fl := 0.0
		if stop:
			z.x += vl * dt
			fl = -(kz * z.x + cz * vl)
		else:
			z.x = 0.0
			if w.id != "gear" and drv_n > 0.0:
				fl = f_drive * w.n / drv_n
			if w.id == "track":
				var sd := 0 if w.pos.x < com.x else 1
				if side_n[sd] > 0.0:
					fl += f_yaw * (1.0 if sd == 1 else -1.0) * w.n / side_n[sd]
			fl -= clampf(vl * 4.0, -1.0, 1.0) * w.n * (0.045 if w.id == "track" else 0.015) # сопротивление качению
		var lim: float = w.mu * w.n * (1.0 if w.id != "track" else 1.05)
		var lat := lerpf(0.75, 0.32, absf(steer)) if w.id == "track" else 1.0 # вбок гусеница срезает грунт и держит хуже
		var ft := Vector2(fl, fs / lat)
		var slip := 0.0
		if ft.length() > lim: # сцепление кончилось: занос или пробуксовка
			slip = signf(fl) * minf((absf(fl) - lim) / lim, 1.0) if absf(fl) > lim and not stop else 0.0
			ft = ft.normalized() * lim
			ft.y *= lat
			z.y = clampf(z.y, -lim * lat / kz, lim * lat / kz)
			z.x = clampf(z.x, -lim / kz, lim / kz)
		w.z = z
		_force(up * w.n + f_dir * ft.x + s_dir * ft.y, w.pt)
		var ws := 0.0 if (stop and brake) else vl / float(w.r) + slip * 9.0
		w.spin = ws
		_spin_wheel(w, ws * dt)
	for t in tracks:
		var h = t.hubs[t.hubs.size() / 2].get_parent()
		for w in wheels:
			if w.node == h:
				t.travel += w.spin * w.r * dt

func _gear_sign() -> float: # какие колёса шасси рулят: одиночное спереди или сзади
	var front := 0
	var rear := 0
	for w in wheels:
		if w.pos.z < com.z - 0.4: front += 1
		elif w.pos.z > com.z + 0.4: rear += 1
	return 1.0 if rear > 0 and rear < front else -1.0

func _spin_wheel(w: Dictionary, a: float) -> void:
	if in_view:
		w.node.get_node("wheel").rotate_object_local(Vector3.RIGHT, -a)

func _water(_dt: float) -> void:
	in_water = false
	if global_position.y > radius + 1.0:
		return
	for p in parts:
		var at := to_global(p.pos)
		var sub := clampf(0.5 - at.y, 0.0, 1.0) # доля под водой (уровень воды y = 0)
		if sub <= 0.0:
			continue
		in_water = true
		var v := _pv(at)
		var vol: float = Parts.T[p.id].vol
		var f := Vector3.UP * 1000.0 * 9.8 * vol * sub
		var lv := v * global_basis # вдоль корпуса вода обтекает легче, чем поперёк
		var k := Vector3(260, 420, 6) * sub * clampf(vol, 0.15, 1.0)
		if not by_cell.has(p.cell + Vector3i.FORWARD):
			k.z += 22.0 * sub * (0.4 if p.id in ["wedge", "nose"] else 1.0)
		var df := Vector3(-lv.x * (absf(lv.x) * k.x + 300 * sub), -lv.y * (absf(lv.y) * k.y + 900 * sub), -lv.z * (absf(lv.z) * k.z + 12 * sub))
		var fl: float = p.mass / get_physics_process_delta_time() * 0.4
		df = df.limit_length(maxf(fl * lv.length(), 0.0))
		_force(f + global_basis * df, at)
	for p in screws:
		var at := to_global(p.pos)
		var wet := clampf((0.5 - at.y) / 0.4, 0.0, 1.0) # лопасти чуть ниже центра детали
		if wet <= 0.0:
			p.spin = lerpf(p.get("spin", 0.0), 0.0, 0.02)
			continue
		var pw := power * 0.55 / screws.size()
		var t0 := pow(pw * pw * 2.0 * 1000.0 * 0.4, 1.0 / 3.0) * 0.8
		var t := in_y * t0 / (1.0 + absf(speed) * t0 / maxf(pw, 1.0)) if kind == "ground" else 0.0
		var dir := (-global_basis.z).rotated(global_basis.y, in_x * 0.55 * (1.0 if p.pos.z > com.z else -1.0))
		# руль работает и от набегающего потока
		var rud := global_basis.x * (-in_x * speed * absf(speed) * 60.0)
		_force((dir * t + rud) * wet, at)
		p.spin = in_y * 40.0

## Коэффициенты подъёмной силы и сопротивления с учётом срыва потока.
static func coeffs(a: float, slope: float, cd0: float, ar: float) -> Vector2:
	var cl := slope * a
	var cd := cd0 + cl * cl / (PI * ar * 0.8)
	var s := smoothstep(0.27, 0.40, absf(a)) # срыв от 15° до 23°
	if s > 0.0:
		cl = lerpf(cl, 1.1 * sin(2.0 * a), s)
		cd = lerpf(cd, 0.03 + 1.8 * sin(a) * sin(a), s)
	return Vector2(cl, cd)

func _air(dt: float, rho: float) -> void:
	var b := global_basis
	var lv := linear_velocity * b
	var air := lv.length()
	# Корпус
	var fd := -0.5 * rho * Vector3(drag_area.x * absf(lv.x) * lv.x, drag_area.y * absf(lv.y) * lv.y, drag_area.z * absf(lv.z) * lv.z)
	_force(b * Vector3(fd.x, fd.y, 0), to_global(Vector3(com.x, drag_pos.y, drag_pos.z)))
	_force(b * Vector3(0, 0, fd.z), to_global(com))
	aoa = rad_to_deg(atan2(-lv.y, -lv.z)) if air > 8.0 else 0.0
	# Автопилот-помощник или прямое управление
	var ail := in_x
	var ele := -in_y
	var rud := in_yaw
	var lw := angular_velocity * b
	if kind == "plane":
		throttle = clampf(throttle + in_lift * dt * 0.5, 0.0, 1.0)
		var auth := 1.0 / (1.0 + pow(air / 75.0, 2.0))
		if assist and not (on_ground and air < 25.0):
			var path := asin(clampf(linear_velocity.y / maxf(air, 1.0), -1, 1)) # угол траектории
			var bank := atan2(-b.x.y, b.y.y)
			ail = clampf((in_x * 1.05 - bank) * 1.6 + lw.z * 0.7, -1, 1)
			if absf(in_y) > 0.05 or on_ground:
				hold_pitch = path
			var qd := -in_y * 0.55 if absf(in_y) > 0.05 or on_ground else clampf((hold_pitch - path) * 0.9, -0.3, 0.3)
			var bk := clampf(bank, -1.1, 1.1)
			qd += 9.8 / maxf(air, 25.0) * tan(bk) * sin(bk) # в вираже нос подтягиваем
			if aoa > 5.0: # не даём сорваться
				qd = minf(qd, (12.0 - aoa) * 0.09)
			i_pitch = clampf(i_pitch + (qd - lw.x) * dt * 2.0, -1.0, 1.0)
			ele = clampf((qd - lw.x) * 2.0 + i_pitch, -1, 1)
			rud = clampf(in_yaw + lv.x / maxf(air, 5.0) * 1.5 + lw.y * 0.4, -1, 1)
		else:
			i_pitch = 0.0
		ail *= clampf(auth * 1.6, 0.0, 1.0)
		ele *= clampf(auth * 1.6, 0.0, 1.0)
	elif kind == "heli":
		ail = 0.0
		ele = 0.0
	stalled = false
	for p in aero:
		var c := to_global(p.pos)
		var v := _pv(c) * b
		var vf := -v.z
		var slope := 4.6
		var def := 0.0
		var area := 6.0
		var cd0 := 0.012
		var ar := 7.0
		var fin: bool = p.id == "fin"
		var vn := v.x if fin else v.y
		if p.id == "wing":
			def = 0.045 + ail * 0.2 * (-1.0 if p.pos.x > com.x else 1.0) * clampf((absf(p.pos.x) - 1.0) / 3.0, 0.25, 1.0)
			_flap(p, def - 0.045)
		else:
			slope = 3.4
			area = 2.0
			ar = 3.0
			var behind := 1.0 if p.pos.z > com.z else -1.0
			def = (-rud if fin else -ele) * 0.32 * behind
			if not fin:
				def -= 0.02 * behind # установочный угол хвоста: балансирует профиль крыла
			_flap(p, def)
		var v2 := vf * vf + vn * vn
		if v2 < 1.0:
			continue
		var a := atan2(-vn, vf)
		if p.id == "wing" and absf(a) > 0.33 and v2 > 200.0:
			stalled = true
		var cf := coeffs(a + def, slope, cd0, ar)
		var vm := sqrt(v2)
		var qs := 0.5 * rho * v2 * area
		var lf := qs * (cf.x * -vn / vm - cf.y * vf / vm)
		var ln := qs * (cf.x * vf / vm - cf.y * vn / vm)
		# ограничение для устойчивости расчёта на больших скоростях
		ln = clampf(ln, -mass * 150.0, mass * 150.0)
		var f := Vector3(ln, 0, -lf) if fin else Vector3(0, ln, -lf)
		_force(b * f, to_global(p.pos + Vector3(0, 0, -0.45 if p.id == "wing" else -0.2)))
	# Винты и реактивные двигатели
	for p in thrusters:
		var cmd := throttle if kind != "ground" else maxf(in_y, 0.0)
		p.spool = move_toward(p.spool, cmd, dt * (0.35 if p.id == "jet" else 0.9))
		var dir: Vector3 = b * (p.basis * Vector3.FORWARD)
		var va := linear_velocity.dot(dir)
		var t := 0.0
		if p.id == "prop":
			var pw: float = 900000.0 * p.spool * rho / RHO0
			var t0 := pow(pw * pw * 2.0 * rho * 7.0, 1.0 / 3.0) * 0.75
			t = t0 / (1.0 + maxf(va, 0.0) * t0 / maxf(pw * 0.82, 1.0))
			apply_torque(dir * -pw / 230.0) # реактивный момент винта
			p.spin = 10.0 + p.spool * 60.0
		else:
			t = 40000.0 * p.spool * rho / RHO0 * (1.0 - clampf(va / 900.0, 0.0, 0.5))
			var fl: Node3D = p.node.get_node("flame")
			fl.visible = p.spool > 0.1
			fl.scale = Vector3(1, 1, p.spool * randf_range(1.4, 2.0) + 0.05)
		if to_global(p.pos).y > 0.0:
			_force(dir * t, to_global(p.pos))

func _flap(p: Dictionary, a: float) -> void:
	if in_view:
		var n: Node3D = p.node.get_node("flap")
		if p.id == "fin": n.rotation.y = a * 1.5
		else: n.rotation.x = a * 1.5

func _heli(dt: float, rho: float) -> void:
	var b := global_basis
	if rotors.is_empty():
		return
	var n := rotors.size()
	var ge := 1.0
	if global_position.y < 40.0:
		var h: float = global_position.y - (world.height(global_position.x, global_position.z) if world else 0.0)
		ge = 1.0 + 0.15 * exp(-maxf(h, 0.0) / 5.0) # воздушная подушка у земли
	var hs := Vector2(linear_velocity.x, linear_velocity.z).length()
	var tmax := 72000.0 * (rho / RHO0) * ge * (1.0 + 0.2 * clampf(hs / 25.0, 0, 1))
	var lw := angular_velocity * b
	var pitch := asin(clampf(-b.z.y, -1, 1))
	var bank := atan2(-b.x.y, b.y.y)
	var target := 0.0
	if assist:
		if on_ground and in_lift <= 0.0:
			target = 0.0
		else:
			var up := maxf(b.y.y, 0.5)
			target = mass * (9.8 + 1.6 * (in_lift * 8.0 - linear_velocity.y)) / up / (tmax * n)
	else:
		throttle = clampf(throttle + in_lift * dt * 0.4, 0.0, 1.0)
		target = throttle
	collective = move_toward(collective, clampf(target, 0.0, 1.0), dt * 0.9)
	throttle = collective if assist else throttle
	var trust := tmax * collective
	var lim := (trust * 1.4 + 8000.0) * n
	var tq := Vector3.ZERO
	if assist:
		# ручка задаёт наклон; отпущена — вертолёт сам гасит скорость и зависает
		var flat := Basis(Vector3.UP, global_rotation.y).inverse() * linear_velocity
		var pd := -in_y * 0.42 if absf(in_y) > 0.05 else clampf(-flat.z * 0.05, -0.25, 0.25)
		var bd := in_x * 0.5 if absf(in_x) > 0.05 else clampf(-flat.x * 0.05, -0.25, 0.25)
		bd -= clampf(tail_fx / (mass * 9.8), -0.2, 0.2) # крен против тяги хвостового винта
		if not on_ground:
			i_pitch = clampf(i_pitch + (pd - pitch) * dt * 3.0, -2.5, 2.5)
			i_roll = clampf(i_roll + (bank - bd) * dt * 3.0, -2.5, 2.5)
		else:
			i_pitch = 0.0
			i_roll = 0.0
		tq.x = inertia.x * ((pd - pitch) * 5.0 + i_pitch - lw.x * 4.0)
		tq.z = inertia.z * ((bank - bd) * 5.0 + i_roll - lw.z * 4.0)
	else:
		tq.x = -in_y * lim * 0.35 - lw.x * inertia.x * 0.8
		tq.z = -in_x * lim * 0.25 - lw.z * inertia.z * 0.8
	tq.x = clampf(tq.x, -lim, lim)
	tq.z = clampf(tq.z, -lim, lim)
	if on_ground and collective < 0.3:
		tq *= collective / 0.3
	var react := 0.0
	for i in n:
		var p = rotors[i]
		var at := to_global(p.pos + Vector3.UP * 0.7)
		var tilt := Vector3(tq.z / -lim, 0, tq.x / lim) * 0.08 # наклон диска в сторону ручки
		_force((b * (Vector3.UP + tilt)).normalized() * trust, at)
		_force(-(linear_velocity - b.y * linear_velocity.dot(b.y)) * 65.0 * (0.3 + collective), at)
		react += (1.0 if i % 2 == 0 else -1.0) * pow(collective, 1.5) * 2000000.0 / 27.0
		p.spin = 6.0 + collective * 22.0
	if n > 1: # разница шагов несущих винтов даёт поворот
		tq.y = clampf(inertia.y * (-in_yaw * 0.9 - lw.y) * 3.0, -20000.0 * n, 20000.0 * n)
	apply_torque(b * (tq + Vector3.UP * react))
	tail_fx = 0.0
	for p in tails:
		var arm: float = p.pos.z - com.z
		if absf(arm) < 0.5:
			continue
		var need := -react + inertia.y * (-in_yaw * (0.9 if assist else 1.4) - lw.y) * (3.0 if assist else 1.0)
		# сила вбок F.x на плече arm по z даёт момент arm * F.x вокруг вертикали
		var f := clampf(need / arm / tails.size(), -20000.0, 20000.0)
		tail_fx += f
		_force(b.x * f, to_global(p.pos))
		p.spin = 90.0

# ---------- Оружие ----------

func _weapons(dt: float) -> void:
	for i in range(recoil.size() - 1, -1, -1): # отдача растянута по времени отката ствола
		var rc = recoil[i]
		_force(global_basis * rc.f, to_global(rc.at))
		rc.t -= dt
		if rc.t <= 0.0:
			recoil.remove_at(i)
	ammo = {}
	reload_left = 0.0
	var dropped = null
	for g in guns:
		if g.has("rounds"):
			ammo["Ракеты"] = ammo.get("Ракеты", 0) + g.rounds
		if g.id == "bomb":
			ammo["Бомбы"] = ammo.get("Бомбы", 0) + 1
		var gd: Dictionary = Parts.GUNS[g.id]
		g.cool = maxf(g.get("cool", 0.0) - dt, 0.0)
		if g.id == "turret":
			reload_left = maxf(reload_left, g.cool)
		if g.id in ["turret", "auto"]:
			_aim_turret(g, gd, dt)
		if (g.id in ["rockets", "bomb"] and not fire2) or (not g.id in ["rockets", "bomb"] and not fire1) or g.cool > 0.0:
			continue
		if g.has("rounds"):
			if g.rounds <= 0:
				continue
			g.rounds -= 1
		if g.id == "bomb":
			if dropped != null or gun_t.get("bomb", 0.0) > time:
				continue
			dropped = g
			gun_t.bomb = time + 0.4
		g.cool = gd.reload
		var m := muzzle(g)
		if fx:
			fx.shoot(g.id, m.origin, -m.basis.z * gd.v + _pv(m.origin), self)
		var imp: float = gd.m * gd.v + gd.gas
		if imp > 0.0 and g.id != "rockets":
			var tt := 0.25 if g.id == "turret" else 0.03
			recoil.append({f = (m.basis.z * global_basis) * imp / tt, at = to_local(m.origin + m.basis.z * gd.tip), t = tt})
	if dropped != null:
		_remove([dropped], false)

## Положение и направление ствола (-Z).
func muzzle(g: Dictionary) -> Transform3D:
	var gd: Dictionary = Parts.GUNS[g.id]
	if g.id in ["turret", "auto"]:
		var pt: Node3D = g.node.get_node("yaw/pitch")
		var tr := pt.global_transform.orthonormalized()
		return Transform3D(tr.basis, tr * Vector3(0, 0, -(gd.tip - 1.0)))
	var bs: Basis = (global_basis * g.basis).orthonormalized()
	return Transform3D(bs, to_global(g.pos) - bs.z * gd.tip)

func _aim_turret(g: Dictionary, gd: Dictionary, dt: float) -> void:
	var y: Node3D = g.node.get_node("yaw")
	var pt: Node3D = y.get_node("pitch")
	if not has_aim:
		return
	var piv := pt.global_position
	var to := aim - piv
	var dist := to.length()
	var tm: float = dist / gd.v * (1.0 + 0.5 * gd.k * dist)
	to.y += 4.9 * tm * tm # баллистический вычислитель: поправка на падение снаряда
	to -= linear_velocity * tm
	var l := to * global_basis
	var ty := atan2(-l.x, -l.z)
	var tp := atan2(l.y, Vector2(l.x, l.z).length())
	var rate := 0.6 if g.id == "turret" else 1.6
	y.rotation.y += clampf(angle_difference(y.rotation.y, ty), -rate * dt, rate * dt)
	pt.rotation.x = move_toward(pt.rotation.x, clampf(tp, deg_to_rad(-7), deg_to_rad(18 if g.id == "turret" else 60)), rate * 0.7 * dt)

# ---------- Разрушение ----------

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	for i in state.get_contact_count():
		var n := state.get_contact_local_normal(i)
		var at := state.get_contact_collider_position(i)
		var com_g := global_transform * com
		var v := prev_v + prev_w.cross(at - com_g) - state.get_contact_collider_velocity_at_position(i)
		var hit := -v.dot(n)
		if hit > 7.0:
			var o = shape_owner_get_owner(shape_find_owner(state.get_contact_local_shape(i)))
			if o and o.has_meta("part"):
				hits.append([o.get_meta("part"), hit])

func _handle_damage() -> void:
	if hits.is_empty():
		return
	var gone := []
	for h in hits:
		var reach := (h[1] as float) / 14.0
		for p in parts:
			var d: float = (p.pos - h[0].pos).length()
			if p.alive and d < reach and h[1] * (1.0 - 0.5 * d / reach) > Parts.T[p.id].brk:
				p.alive = false
				gone.append(p)
	hits.clear()
	if not gone.is_empty():
		_remove(gone, true)

func _remove(gone: Array, debris: bool) -> void:
	var com_old := to_global(com)
	for p in gone:
		_drop(p, debris)
	# всё, что потеряло связь с кабиной, отваливается
	var design := {}
	for p in parts:
		design[p.cell] = [p.id, p.rot]
	var ok := {}
	for c in connected(design):
		ok[c] = true
	for p in parts.duplicate():
		if not ok.has(p.cell):
			_drop(p, debris)
	_rebuild()
	if not parts.is_empty():
		linear_velocity += angular_velocity.cross(to_global(com) - com_old)
	else:
		freeze = true

func _drop(p: Dictionary, debris: bool) -> void:
	p.alive = false
	parts.erase(p)
	for q in p.cells:
		by_cell.erase(q)
	p.shape.queue_free()
	p.shape.remove_meta("part")
	var at := to_global(p.pos)
	if debris and fx:
		fx.debris(p, _pv(at))
		part_lost.emit(p.id)
	else:
		p.node.queue_free()

func _process(dt: float) -> void:
	for l in [thrusters, rotors, tails, screws]:
		for p in l:
			if p.node.has_node("spin"):
				p.node.get_node("spin").rotate_object_local(Vector3.BACK, p.get("spin", 0.0) * dt)
