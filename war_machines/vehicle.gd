extends RigidBody3D
const Hull := preload("res://hull.gd")
## Собранная машина: одно твёрдое тело, силы считаются отдельно для каждой детали.

const Parts := preload("res://parts.gd")
const Track := preload("res://track.gd")
const RHO0 := 1.225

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
# Внутренности и состояние систем
var gears: Array = [0.12, 0.2, 0.32, 0.48, 0.7, 1.0]
var vmax := 19.0
var rev := 2200.0
var fuel := 0.0
var fuel_max := 1.0
var temp := 40.0
var cooling := 1.0
var gen_max := 1.0
var load_now := 0.0       # текущая нагрузка моторов 0..1
var base_power := 0.0
var crew := 0
var gyro := 0.0
var fire_t := 0.0
var flaps := false
var vrs := 0.0
var flap_pos := 0.0
var lights := false
var wing_ar := 7.0
var wing_cl := 0.0
var wing_z := 0.0
var fuel_t := 0.0
var fix_t := 0.0
var wind_v := Vector3.ZERO
var mach := 0.0
var god := false
var reload_full := 6.0
signal note(text)
var hits: Array = []
var time := 0.0

func setup(design: Dictionary, body := {}) -> void:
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
		var g: Dictionary = design[c][2] if design[c].size() > 2 else {}
		var b := Parts.basis_of(rot, id, g)
		var p := {id = id, cell = c, rot = rot, g = g, basis = b, side = Parts.side(c), alive = true, cells = Parts.cells(id, c, g), hp = 100.0, mod = g.get("mod", "") if id in Parts.HOLLOW else ""}
		_locate(p)
		p.mass0 = Parts.mass(id, g)
		p.size = Parts.size(id, g, p.side)
		p.box = Parts.box(id, g, p.side)
		if p.mod != "":
			p.amt = Parts.mod_amount(g)
			p.mod0 = Parts.MODS[p.mod][9]
			p.modk = Parts.MODS[p.mod][8]
		if id in ["diesel", "motor"]: # расходный бачок мотора, чтобы ездить можно было и без баков
			p.tank = 40.0
		elif id in ["prop", "rotor"]:
			p.tank = 120.0
		elif id == "jet":
			p.tank = 250.0
		p.tank0 = p.get("tank", 0.0)
		p.node = Parts.visual(id, c, g, body)
		p.node.transform = Parts.place(c, rot, id, g)
		mounted.add_child(p.node)
		var cs := CollisionShape3D.new()
		cs.shape = Parts.shape(id, g, p.side)
		cs.position = p.pos
		if id in ["track", "wheel", "wheel_s", "gear"]:
			cs.position.y += 0.1
		cs.basis = b
		cs.set_meta("part", p)
		add_child(cs)
		p.shape = cs
		if id == "rockets":
			p.rounds = int(Parts.val(id, g, "n"))
		for q in p.cells:
			by_cell[q] = p
		parts.append(p)
	var ds := {}
	var nd := {}
	for p in parts:
		ds[p.cell] = [p.id, p.rot, p.g]
		nd[p.cell] = p.node
	paint_body = body
	inner = Parts.skin(ds, nd, body)
	_rebuild()
	_detect_kind()

var paint_body := {}
var inner := {}          # клетка -> {сосед: контур общей грани}, чтобы показать рваное нутро
var holes := 0
var dent_t := 0.0

func _locate(p: Dictionary) -> void:
	p.pos = Vector3(p.cell) + Parts.basis_of(p.rot) * (Parts.center(p.id, p.cell, p.g) + Parts.offset(p.id, p.cell, p.g))

## Клетки деталей, соединённых с кабиной.
static func connected(design: Dictionary, from = null) -> Array:
	var occ := {}
	var start = null
	for c in design:
		for q in Parts.cells(design[c][0], c, design[c][2] if design[c].size() > 2 else {}):
			occ[q] = c
		if design[c][0] == "cockpit":
			start = c
	if from != null: start = from
	if start == null:
		return []
	var seen := {start: true}
	var queue := [start]
	while not queue.is_empty():
		var c = queue.pop_back()
		for q in Parts.cells(design[c][0], c, design[c][2] if design[c].size() > 2 else {}):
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

func _pmass(p: Dictionary) -> float:
	var m: float = p.mass0 + p.get("tank", 0.0) * 0.84
	if p.mod != "":
		m += p.mod0 + p.modk * p.amt
	return m

## Масса, центр масс и инерция: меняются, когда выгорает топливо и уходят боеприпасы.
func _mass_props() -> void:
	var m := 0.0
	com = Vector3.ZERO
	for p in parts:
		p.mass = _pmass(p)
		m += p.mass
		com += p.pos * p.mass
		if p.mod != "": com += p.basis * Parts.mod_shift(p.g) * (p.mass - p.mass0)
	com /= m
	var inert := Vector3.ZERO
	for p in parts:
		var q: Vector3 = p.pos - com
		var z: Vector3 = p.size
		inert += p.mass * Vector3(q.y * q.y + q.z * q.z + (z.y * z.y + z.z * z.z) / 12.0, q.x * q.x + q.z * q.z + (z.x * z.x + z.z * z.z) / 12.0, q.x * q.x + q.y * q.y + (z.x * z.x + z.y * z.y) / 12.0)
	mass = m
	center_of_mass = com
	inertia = inert

## Пересборка всех списков и характеристик после сборки или поломки.
func _rebuild() -> void:
	for l in [wheels, aero, thrusters, rotors, tails, guns, screws]:
		l.clear()
	base_power = 0.0
	radius = 2.0
	if parts.is_empty():
		speed = 0.0
		for t in tracks: t.queue_free()
		tracks.clear()
		return
	_mass_props()
	var rad := 0.0
	var box = null
	var turbo_heat := 0.0
	gen_max = 0.0
	fuel_max = 0.0
	crew = 0
	gyro = 0.0
	rev = 0.0
	var wa := 0.0
	var wx := 0.0
	for p in parts:
		var id: String = p.id
		var g: Dictionary = p.g
		radius = maxf(radius, (p.pos - com).length() + 1.0)
		fuel_max += p.tank0
		match p.mod:
			"fuel": fuel_max += Parts.mod_amount(g)
			"rad": rad += p.amt * 1000.0
			"box": box = p
			"crew": crew += int(p.amt)
			"gyro": gyro += p.amt * 1000.0
		match id:
			"track", "wheel", "wheel_s", "gear":
				p.r = Parts.val(id, g, "r") + (0.03 if id == "track" else 0.0)
				p.w = Parts.val(id, g, "w")
				p.cmb = deg_to_rad(Parts.val(id, g, "cmb")) * p.side
				p.trav = Parts.val(id, g, "trav")
				p.str = deg_to_rad(Parts.val(id, g, "str")) if id.begins_with("wheel") else 0.0
				if id.begins_with("wheel") and p.hp < 60.0: # спустило колесо
					p.r *= 0.82
				p.drv = (id == "track" and not p.has("thrown")) or (id != "gear" and Parts.val(id, g, "drv") > 0)
				p.tyre = int(Parts.val(id, g, "tyre")) if id.begins_with("wheel") else 0
				if not p.has("z"):
					p.z = Vector2.ZERO
					p.comp = 0.0
					p.n = 0.0
					p.spin = 0.0
					p.ang = 0.0
					p.scl = p.node.get_node("wheel").scale
				wheels.append(p)
			"wing", "stab", "fin":
				var sp := Parts.val(id, g, "sp")
				var swp := deg_to_rad(Parts.val(id, g, "swp"))
				var dih := deg_to_rad(Parts.val(id, g, "dih")) if id != "fin" else 0.0
				var ch := Parts.val(id, g, "ch")
				p.area = (0.45 + 0.55 * clampf(p.hp / 70.0, 0.0, 1.0)) * Parts.lift_area(id, p.side, g)
				p.swp = swp
				p.fr = Basis(Vector3.BACK, dih * p.side) # собственная система панели с учётом поперечного V
				p.inc = deg_to_rad(Parts.val(id, g, "inc")) if id != "fin" else 0.0
				p.thk = Parts.val(id, g, "thk") / 100.0
				p.cam = Parts.val(id, g, "cam") * 0.018 if id == "wing" else 0.0
				p.defl = deg_to_rad(Parts.val(id, g, "defl")) * Parts.val(id, g, "ailw") / 29.0 if id != "wing" else Parts.val(id, g, "ail") / 100.0 * 0.33 * Parts.val(id, g, "ailw") / 29.0
				p.flp = Parts.val(id, g, "flp") / 100.0 if id == "wing" else 0.0
				p.ac = p.pos + Vector3(0, 0, -0.25 * ch if id == "wing" else -0.2)
				p.lmax = p.area * 24000.0 * (p.thk / 0.12)
				p.over = 0.0
				if id == "wing":
					wa += p.area
					wx = maxf(wx, absf(p.pos.x - com.x) + sp * 0.5 + 0.4 * Parts.val(id, g, "wlt")) # законцовка снижает индуктивное сопротивление
				aero.append(p)
			"prop", "jet":
				if not p.has("spool"):
					p.spool = 0.0
				if id == "prop":
					p.pw = Parts.val(id, g, "pw") * 1000.0 * (1.0 + 0.5 * Parts.val(id, g, "turbo") / 100.0)
					p.disc = PI * pow(Parts.val(id, g, "dia") * 0.5, 2.0)
					p.pch = Parts.val(id, g, "pch") / 100.0
					p.sol = 0.82 + 0.06 * Parts.val(id, g, "bl")
				else:
					p.thr = Parts.val(id, g, "thr") * 1000.0
					p.ab = Parts.val(id, g, "ab") > 0
				thrusters.append(p)
			"rotor":
				p.pw = Parts.val(id, g, "pw") * 1000.0
				p.rad = Parts.val(id, g, "rad")
				p.sol = 0.86 + 0.035 * Parts.val(id, g, "bl") * Parts.val(id, g, "tw") / 0.4
				rotors.append(p)
			"tail":
				p.fmax = 20000.0 * pow(Parts.val(id, g, "rad"), 1.4) * (0.7 + 0.075 * Parts.val(id, g, "bl"))
				tails.append(p)
			"screw":
				p.disc = PI * pow(Parts.val(id, g, "dia") * 0.5, 2.0)
				p.sol = 0.7 + 0.1 * Parts.val(id, g, "bl")
				screws.append(p)
			"diesel", "motor":
				var tb := Parts.val(id, g, "turbo") / 100.0
				var pw: float = Parts.val(id, g, "pw") * 1000.0 * clampf(p.hp / 60.0, 0.15, 1.0)
				base_power += pw * (1.0 + 0.6 * tb)
				gen_max += pw * (1.0 + 1.1 * tb)
				turbo_heat += pw
				rev = maxf(rev, Parts.val(id, g, "rev"))
		if Parts.T[id].cat == 4:
			p.gd = Parts.gun(id, g)
			if not p.has("mag"):
				p.mag = {"turret": 10, "auto": 200, "mg": 1500}.get(id, 0)
			guns.append(p)
	if wreck: base_power = 0.0
	cooling = turbo_heat * 1.25 + rad
	if wa > 0.0:
		wing_ar = clampf(4.0 * wx * wx / wa, 1.0, 20.0)
	var nw := wheels.size()
	half_gauge = 0.5
	vmax = 30.0
	for w in wheels: # подвеска подбирается под массу: статическая осадка около 15 см
		half_gauge = maxf(half_gauge, absf(w.pos.x - com.x))
		w.k = mass * 9.8 / (nw * minf(0.15, w.trav * 0.45)) * Parts.val(w.id, w.g, "k")
		w.c = 2.0 * Parts.val(w.id, w.g, "c") * sqrt(w.k * mass / nw)
		if w.id == "track":
			vmax = 19.0
	if box != null:
		vmax = box.amt / 3.6
	_calc_drag()
	for t in tracks:
		t.queue_free()
	tracks.clear()
	var tn := {}
	for w in wheels:
		if w.id == "track" and not w.has("thrown"):
			tn[w.cell] = w.node
	tracks = Track.build_all(tn, mounted)
	_sum_fuel()

func _sum_fuel() -> void:
	fuel = 0.0
	for p in parts:
		fuel += p.get("tank", 0.0)
		if p.mod == "fuel":
			fuel += p.amt

## Забирает литры сначала из больших баков, потом из расходных бачков.
func _burn(l: float) -> void:
	for stage in 2:
		for p in parts:
			if l <= 0.0:
				return
			if stage == 0 and p.mod == "fuel" and p.amt > 0.0:
				var q := minf(l, p.amt)
				p.amt -= q
				l -= q
			elif stage == 1 and p.get("tank", 0.0) > 0.0:
				var q := minf(l, p.tank)
				p.tank -= q
				l -= q

## Топливо, температура, пожар, ремонт.
func _systems(dt: float) -> void:
	var has := fuel > 0.05 or god
	var hot := clampf((temp - 110.0) / 25.0, 0.0, 0.75)
	power = base_power * (1.0 - hot) if has else 0.0
	var use := base_power * (0.05 + 0.95 * load_now) * 2.4e-7 # л/с: ~205 г/кВт·ч, ускорено вчетверо
	for p in thrusters:
		use += p.pw * p.spool * 2.8e-7 if p.id == "prop" else p.thr * p.spool * 2.6e-5 * (2.2 if p.ab and p.spool > 0.95 else 1.0)
	for p in rotors:
		use += p.pw * collective * 3.2e-7
	if has and not god and power + thrusters.size() + rotors.size() > 0:
		_burn(use * dt)
	if base_power > 0.0 and is_inside_tree():
		var eq := 25.0 + 75.0 * gen_max * (0.12 + 0.88 * load_now) / (cooling * (1.0 + 0.01 * minf(absf(speed), 40.0)))
		if in_water: eq -= 25.0
		temp = lerpf(temp, eq, dt / 18.0)
	fuel_t += dt
	if fuel_t > 1.0:
		fuel_t = 0.0
		_mass_props()
		_sum_fuel()
		if temp > 128.0 and not god:
			for p in parts:
				if p.id in ["diesel", "motor"]:
					p.hp -= 3.0
			note.emit("Мотор перегрет! Сбавь газ или добавь радиатор")
			_rebuild()
		if fuel <= 0.05 and not god:
			note.emit("Топливо кончилось")
		if crew > 0: # экипаж понемногу чинит
			for p in parts:
				p.hp = minf(p.hp + 1.5 * crew, 100.0)
	if fire_t > 0.0:
		fire_t -= dt
		if fx and randf() < dt * 14.0:
			fx.fire(to_global(com + Vector3(randf_range(-1, 1), 0.6, randf_range(-1, 2))), radius * 0.16)
		for p in parts:
			if p.mod == "fire" and p.amt >= 1.0 and fire_t < 11.0:
				p.amt -= 1.0
				fire_t = 0.0
				note.emit("Пожар потушен")
				break
		if in_water and global_position.y < -0.8:
			fire_t = 0.0
		if randf() < dt * 1.2 and not god:
			var p: Dictionary = parts.pick_random()
			_hurt(p, 14.0)

## Урон детали; возвращает true, если она уничтожена.
func _hurt(p: Dictionary, d: float) -> bool:
	if god or not p.alive:
		return false
	var was: float = p.hp
	p.hp -= d
	if p.hp > 0.0:
		if was >= 50.0 and p.hp < 50.0:
			if p.id == "track": _throw_track(p)
			_char(p, 0.45)
			stale = true
		elif was >= 60.0 and p.hp < 60.0 and p.id.begins_with("wheel"):
			note.emit("Колесо пробито")
			stale = true
		elif p.id in ["wing", "stab", "fin"]: stale = true
		return false
	if p.id == "wing" and p.hp > -80.0 and _snap(p, 0):
		return false
	p.alive = false
	p.burst = p.hp < -25.0
	dead.append(p)
	return true

var stale := false

## Обугливание: краска темнеет вокруг повреждения.
func _char(p: Dictionary, k: float) -> void:
	k = maxf(k, p.get("burn", 0.0))
	p.burn = k
	for m in p.node.find_children("*", "MeshInstance3D", true, false):
		for i in m.get_surface_override_material_count():
			var o = m.get_surface_override_material(i)
			if o is ShaderMaterial:
				if not o.has_meta("own"):
					o = o.duplicate()
					o.set_meta("own", true)
					m.set_surface_override_material(i, o)
				o.set_shader_parameter("burn", k)

## Гусеница слетает: борт теряет тягу, экипаж потом натягивает её обратно.
func _throw_track(p: Dictionary) -> void:
	if p.has("thrown"): return
	note.emit("Гусеница порвана! Экипаж чинит")
	for t in tracks:
		if t.hubs.any(func(h): return h.get_parent() == p.node) and fx:
			fx.belt(t, linear_velocity)
			tracks.erase(t)
			break
	var c: Vector3i = p.cell
	for dz in [-1, 1]:
		var q := c
		while by_cell.has(q) and by_cell[q].id == "track":
			by_cell[q].thrown = 24.0 / (1.0 + crew * 0.5)
			q += Vector3i(0, 0, dz)
	stale = true

## Крыло ломается по месту: остаётся keep метров, остальное улетает.
func _snap(p: Dictionary, keep: int) -> bool:
	var sp := int(Parts.val("wing", p.g, "sp"))
	if keep < 1: keep = randi_range(1, maxi(sp - 1, 1))
	if sp < 2 or keep >= sp: return false
	var ch := Parts.val("wing", p.g, "ch")
	var tap := Parts.val("wing", p.g, "tap") / 100.0
	var mid := ch * (1.0 - tap * keep / sp)
	var og: Dictionary = p.g.duplicate(true)
	for k in ["cor"]: og.erase(k)
	og.sp = sp - keep
	og.ch = maxf(mid, 1.0)
	og.tap = 100.0 * (1.0 - ch * (1.0 - tap) / mid)
	var oc: Vector3i = p.cell + Vector3i(keep * p.side, 0, 0)
	var o := {id = "wing", cell = oc, rot = p.rot, g = og, basis = p.basis, side = p.side, size = Parts.size("wing", og), hp = 0.0}
	o.mass = Parts.mass("wing", og)
	_locate(o)
	o.node = Parts.visual("wing", oc, og, paint_body)
	o.node.transform = Parts.place(oc, p.rot, "wing", og)
	o.node.position += Vector3(0, tan(deg_to_rad(Parts.val("wing", og, "dih"))) * keep, tan(deg_to_rad(Parts.val("wing", og, "swp"))) * keep)
	mounted.add_child(o.node)
	var ocs := CollisionShape3D.new()
	ocs.shape = Parts.shape("wing", og)
	o.shape = ocs
	var g: Dictionary = p.g.duplicate(true)
	g.erase("cor")
	g.wlt = 0
	g.sp = keep
	g.tap = 100.0 * tap * keep / sp
	p.g = g
	p.hp = 45.0
	p.node.queue_free()
	p.node = Parts.visual("wing", p.cell, g, paint_body)
	p.node.transform = Parts.place(p.cell, p.rot, "wing", g)
	mounted.add_child(p.node)
	_locate(p)
	p.size = Parts.size("wing", g)
	p.box = Parts.box("wing", g)
	p.mass0 = Parts.mass("wing", g)
	p.shape.shape = Parts.shape("wing", g)
	p.shape.position = p.pos
	for q in p.cells:
		if by_cell.get(q) == p: by_cell.erase(q)
	p.cells = Parts.cells("wing", p.cell, g)
	for q in p.cells: by_cell[q] = p
	_dent(p.pos + Vector3(p.side * keep * 0.5, 0, 0), Vector3(-p.side * 0.5, 0.5, 0), 0.25, 0.7)
	if fx: fx.chunk([o], self, linear_velocity, angular_velocity)
	else: o.node.queue_free()
	part_lost.emit("wing")
	note.emit("Сломалось крыло!")
	stale = true
	return true

## Мнёт обшивку вокруг точки (координаты машины). Меняется и вид, и форма для столкновений.
func _dent(at: Vector3, dir: Vector3, depth: float, rad: float) -> void:
	var n := 0
	for p in parts:
		var bb: AABB = p.box
		var l: Vector3 = p.basis.inverse() * (at - p.pos)
		if bb.grow(rad * 1.3).has_point(l) == false or n > 9: continue
		n += 1
		for m in p.node.find_children("*", "MeshInstance3D", true, false):
			if m.mesh == null or m.name in ["module", "wheel", "spin", "flame", "cone", "hole"] or not m.is_visible_in_tree() and in_view: continue
			var x: Transform3D = mounted.global_transform.affine_inverse() * m.global_transform
			var xi := x.affine_inverse()
			var f := func(v: Vector3) -> Vector3:
				var w := x * v
				var e := w.distance_squared_to(at) / (rad * rad)
				if e > 2.2: return Vector3.ZERO
				var ns := sin(w.x * 9.1 + w.z * 5.3) * cos(w.y * 7.7 - w.z * 6.1)
				var ds := depth * exp(-e * 1.7) * (0.75 + 0.45 * ns)
				return xi.basis * (dir * ds + Vector3(ns, sin(w.z * 11.0), cos(w.x * 8.0)) * ds * 0.18)
			var nm := Hull.crumple(m.mesh, f)
			if nm:
				var keep := []
				for i in m.get_surface_override_material_count(): keep.append(m.get_surface_override_material(i))
				m.mesh = nm
				for i in keep.size(): m.set_surface_override_material(i, keep[i])
		if p.shape.shape is ConvexPolygonShape3D:
			var pts: PackedVector3Array = p.shape.shape.points
			for i in pts.size():
				var e: float = pts[i].distance_squared_to(l) / (rad * rad)
				pts[i] += (p.basis.inverse() * dir) * depth * exp(-e * 1.7) * 0.8
			p.shape.shape.points = pts

## Пробоина или выбоина на поверхности детали.
func _hole(p: Dictionary, at: Vector3, d: Vector3, cal: float, through: bool) -> void:
	if fx == null or holes > 90 or cal < 5.0: return
	var m = p.node.get_node_or_null("yaw/m") if p.node.has_node("yaw") else p.node.get_node_or_null("m")
	if m == null: m = p.node.get_node_or_null("h/m")
	if m == null or m.mesh == null: return
	var x: Transform3D = (mounted.global_transform.affine_inverse() * m.global_transform).affine_inverse()
	var tm: TriangleMesh = m.mesh.generate_triangle_mesh()
	if tm == null: return
	var h: Dictionary = tm.intersect_ray(x * (at - d * 1.2), (x.basis * d).normalized())
	if h.is_empty(): return
	holes += 1
	fx.hole(m, h.position, h.normal, cal, through)

var dead: Array = []

## Снаряд попал в машину: идём по его пути и пробиваем детали одну за другой.
func take_hit(at: Vector3, dir: Vector3, gd: Dictionary, pen: float, normal: Vector3) -> void:
	var l := to_local(at)
	var d := (dir * global_basis).normalized()
	var cs := maxf(absf(dir.normalized().dot(normal)), 0.12)
	var first := true
	var path := []
	for p in parts:
		var o: Vector3 = p.basis.inverse() * (l - d * 0.4 - p.pos)
		var q = p.box.intersects_ray(o, p.basis.inverse() * d)
		if q != null and o.distance_to(q) < 7.0:
			path.append([o.distance_to(q), p])
	path.sort_custom(func(a, b): return a[0] < b[0])
	for e in path:
		var p: Dictionary = e[1]
		if not p.alive:
			continue
		var a := Parts.armor_mm(p.id, p.g) / (cs if first else 1.0)
		if first and cs < 0.3 and a > gd.cal * 0.4 and not gd.get("heat", false):
			note.emit("Рикошет от нашей брони!")
			_hole(p, l, d, gd.cal, false)
			_dent(l, d, gd.cal * 0.0003, 0.35)
			return
		if pen < a:
			if first:
				note.emit("Броня выдержала: %d мм против %d мм" % [int(a), int(pen)])
				_hole(p, l, d, gd.cal, false)
				if gd.cal > 30.0: _dent(l, d, clampf(gd.cal * 0.0011, 0.02, 0.2), 0.45)
				if gd.boom > 3.0: _hurt(p, 12.0)
			return
		pen -= a
		var dm: float = gd.dmg * randf_range(0.5, 1.0) * (1.0 if first else 0.7)
		if first:
			note.emit("Нас пробили: %s" % Parts.T[p.id].name)
			_hole(p, l, d, gd.cal, true)
			if gd.cal > 30.0: _dent(l, d, clampf(gd.cal * 0.0008, 0.02, 0.15), 0.35)
			if fx: fx.sparks(at, normal, gd.cal)
		first = false
		_hurt(p, dm)
		if p.mod == "fuel" and p.amt > 5.0 and randf() < 0.55:
			fire_t = 14.0
			note.emit("Пробит бак — ПОЖАР!")
		elif p.mod == "ammo" and p.amt > 1.0 and randf() < 0.45:
			note.emit("ДЕТОНАЦИЯ боеукладки!")
			p.amt = 0.0
			if fx: fx.explode.call_deferred(to_global(p.pos), 7.0, 0.0)
			for o in parts:
				if o != p and (o.pos - p.pos).length() < 2.6:
					_dent(o.pos, (o.pos - p.pos).normalized(), 0.3, 0.8)
					if o.id in ["turret", "auto"]: # башню срывает целиком
						o.toss = true
						_hurt(o, 100.0)
						o.burst = false
					else: _hurt(o, randf_range(60, 160))
		elif p.id in ["diesel", "motor"]:
			note.emit("Повреждён двигатель")
			fire_t = maxf(fire_t, 12.0 if randf() < 0.3 else 0.0)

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
		var fp: Dictionary = by_cell[front[k]]
		drag_area.z += (Parts.T[fp.id].cd * 0.7 + 0.12) * clampf(fp.size.x * fp.size.y, 0.03, 1.2)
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
	if wreck:
		in_x = 0.0
		in_y = 0.0
		in_yaw = 0.0
		in_lift = -1.0
		throttle = 0.0
		fire1 = false
		fire2 = false
		has_aim = false
	_handle_damage()
	if not dead.is_empty():
		var dd := dead.duplicate()
		dead.clear()
		_remove(dd, true)
		stale = false
	dent_t = maxf(dent_t - dt, 0.0)
	for w in wheels:
		if w.has("thrown"):
			w.thrown -= dt
			if w.thrown <= 0.0 and not wreck:
				w.erase("thrown")
				w.hp = maxf(w.hp, 70.0)
				stale = true
	if stale and not parts.is_empty():
		stale = false
		_rebuild()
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
	_systems(dt)
	if gyro > 0.0:
		var gt := -(angular_velocity * b) * inertia * 3.0
		apply_torque(b * Vector3(clampf(gt.x, -gyro, gyro), 0, clampf(gt.z, -gyro, gyro)))
	wind_v = world.wind(global_position) if world else Vector3.ZERO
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
		# три луча повторяют окружность колеса, поэтому оно накатывается на препятствие, а не прыгает
		var hit := {}
		var best := 0.0
		for i in 3:
			var dx: float = [0.0, 0.72, -0.72][i] * w.r
			var cut: float = w.r - sqrt(w.r * w.r - dx * dx)
			var o := top + fwd * dx
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(o, o - up * (ln - cut), 5))
			if h and h.normal.dot(up) > 0.2:
				var cp: float = ln - cut - o.distance_to(h.position)
				if cp > best:
					best = cp
					hit = h
		w.hit = best > 0.0
		w.n = 0.0
		if not w.hit:
			w.comp = 0.0
			w.z = Vector2.ZERO
			w.node.get_node("wheel").position.y = lerpf(w.node.get_node("wheel").position.y, -w.trav, 0.1)
			continue
		on_ground = true
		var comp := best
		w.pt = hit.position
		w.nrm = hit.normal
		var soft: float = world.soft(hit.position, hit.collider) if world else 0.0
		w.mu = world.grip(hit.position, hit.collider) if world else 0.8
		if w.has("thrown"):
			w.mu *= 0.55
		elif w.id != "track":
			if w.hp < 60.0: w.mu *= 0.6
			w.mu *= [1.0, lerpf(1.12, 0.72, soft), lerpf(0.88, 1.18, soft)][w.tyre]
			w.mu *= clampf(1.12 - 0.12 * w.n / (w.w * w.r * 90000.0), 0.7, 1.12) # перегруженная шина держит хуже
		# мягкий грунт: чем выше давление на него, тем глубже колея и больше сопротивление
		var prs: float = w.n / (w.w * (1.0 if w.id == "track" else w.r * 0.7)) / 100000.0
		w.roll = (0.035 if w.id == "track" else 0.012) + soft * minf(0.035 * prs, 0.22)
		if w.has("thrown"): w.roll = 0.2 # голые катки зарываются
		w.soft = soft
		var vup := _pv(hit.position).dot(up)
		var f: float = w.k * comp - w.c * vup
		if comp > w.trav: # отбойник подвески
			f += w.k * 6.0 * (comp - w.trav)
		w.n = clampf(f, 0.0, w.k * w.trav * 5.0) if comp > 0.0 else 0.0
		w.comp = comp
		w.node.get_node("wheel").position.y = -(ln - minf(comp, w.trav + 0.1) - w.r)
		total_n += w.n
		if w.drv:
			drv_n += w.n
		if w.id == "track":
			has_track = true
			side_n[0 if w.pos.x < com.x else 1] += w.n
	# Коробка передач и мотор
	var av := absf(speed)
	var want := signf(drive)
	var opposite := want != 0.0 and speed * want < -0.8
	shift_t = maxf(shift_t - dt, 0.0)
	var top_v: float = gears[gear] * vmax
	var r := av / top_v
	if shift_t <= 0.0 and on_ground:
		# вверх — только если тяги следующей передачи хватит, чтобы не терять скорость (важно на подъёме)
		var cv := 1.2 - 0.2 * r if r < 1.0 else maxf(0.0, 1.0 - (r - 1.0) * 12.0)
		var resist := absf(drive) * minf(power * 0.8 * cv / top_v, total_n * 0.85) / mass - acc_f
		var up_ok: bool = r > 0.95 and gear < (5 if speed > 0 else 1)
		if up_ok and absf(drive) * minf(power * 0.8 * 1.05 / (gears[gear + 1] * vmax), total_n * 0.85) / mass > resist + 0.03:
			gear += 1
			shift_t = 0.25
		elif gear > 0 and (av < gears[gear - 1] * vmax * 0.7 or (acc_f < -0.1 and av < gears[gear - 1] * vmax * 0.93)):
			gear -= 1
	var eng := clampf(r, 0.3, 1.1)
	if power <= 0.0:
		eng = 0.0
	rpm = lerpf(rpm, eng * rev if (absf(drive) > 0.05 or av > 1.0) else (rev * 0.3 if power > 0.0 else 0.0), dt * 6.0)
	load_now = lerpf(load_now, maxf(absf(drive), absf(turn) * 0.5 if kind == "ground" else 0.0) if power > 0.0 else 0.0, dt * 2.0)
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
		var sa: float = w.str if w.id != "gear" else deg_to_rad(32.0)
		w.sa = 0.0
		if (sa != 0.0 and w.id != "gear") or (w.id == "gear" and (w.pos.z - com.z) * _gear_sign() > 0.4):
			var a := -steer * sa / (1.0 + av * av / 220.0)
			a *= -1.0 if w.pos.z > com.z else 1.0 # задние колёса рулят в противофазе
			f_dir = fwd.rotated(up, a)
			w.sa = a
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
			if w.drv and drv_n > 0.0:
				fl = f_drive * w.n / drv_n
			if w.id == "track":
				var sd := 0 if w.pos.x < com.x else 1
				if side_n[sd] > 0.0:
					fl += f_yaw * (1.0 if sd == 1 else -1.0) * w.n / side_n[sd]
			fl -= clampf(vl * 4.0, -1.0, 1.0) * w.n * w.roll # сопротивление качению и колея
		var lim: float = w.mu * w.n * (1.0 if w.id != "track" else 0.9 + 0.25 * w.w)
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
		w.ang = fposmod(w.ang + a, TAU)
		w.node.get_node("wheel").basis = (Basis(Vector3.BACK, w.cmb) * Basis(Vector3.UP, w.get("sa", 0.0)) * Basis(Vector3.RIGHT, -w.ang)).scaled_local(w.scl)

func _water(_dt: float) -> void:
	in_water = false
	if global_position.y > radius + 1.5:
		return
	for p in parts:
		var at := to_global(p.pos)
		var wl: float = world.wave(at.x, at.z) if world else 0.0
		var sub := clampf(0.5 + wl - at.y, 0.0, 1.0) # доля под водой с учётом волны
		if sub <= 0.0:
			continue
		in_water = true
		var v := _pv(at)
		var vol := Parts.volume(p.id, p.g)
		if p.mod == "foam":
			vol = maxf(vol, 0.95 * p.amt / 100.0)
		elif p.hp < 50.0: # пробоина: отсек заливает
			vol *= 0.25
		var f := Vector3.UP * 1000.0 * 9.8 * vol * sub
		var lv := v * global_basis # вдоль корпуса вода обтекает легче, чем поперёк
		var k := Vector3(260, 420, 6) * sub * clampf(vol, 0.15, 1.0)
		if not by_cell.has(p.cell + Vector3i.FORWARD):
			k.z += 22.0 * sub * (0.4 if p.id in ["wedge", "nose"] else 1.0)
		var df := Vector3(-lv.x * (absf(lv.x) * k.x + 300 * sub), -lv.y * (absf(lv.y) * k.y + 900 * sub), -lv.z * (absf(lv.z) * k.z + 12 * sub))
		var fl: float = p.mass / get_physics_process_delta_time() * 0.4
		# скула борта, на который сносит, глиссирует и выталкивает его вверх: катер кренится внутрь поворота
		if absf(lv.x) > 0.5 and not by_cell.has(p.cell + Vector3i(signi(int(signf(lv.x))), 0, 0)):
			df.y += absf(df.x) * 1.5
		df = df.limit_length(maxf(fl * lv.length(), 0.0))
		_force(f + global_basis * df, at)
	for p in screws:
		var at := to_global(p.pos)
		var wet := clampf((0.5 + (world.wave(at.x, at.z) if world else 0.0) - at.y) / 0.4, 0.0, 1.0) # лопасти чуть ниже центра детали
		if wet <= 0.0:
			p.spin = lerpf(p.get("spin", 0.0), 0.0, 0.02)
			continue
		var pw := power * 0.55 / screws.size()
		var t0: float = pow(pw * pw * 2.0 * 1000.0 * p.disc, 1.0 / 3.0) * 0.8 * p.sol
		var t := in_y * t0 / (1.0 + absf(speed) * t0 / maxf(pw, 1.0)) if kind == "ground" else 0.0
		var dir := (-global_basis.z).rotated(global_basis.y, in_x * 0.55 * (1.0 if p.pos.z > com.z else -1.0))
		# руль работает и от набегающего потока
		var rud := global_basis.x * (-in_x * speed * absf(speed) * 45.0)
		_force((dir * t + rud) * wet, at)
		p.spin = in_y * 40.0

## Коэффициенты подъёмной силы и сопротивления с учётом срыва потока.
static func coeffs(a: float, slope: float, cd0: float, ar: float, st := 0.27) -> Vector2:
	var cl := slope * a
	var cd := cd0 + cl * cl / (PI * ar * 0.8)
	var s := smoothstep(st, st + 0.13, absf(a)) # срыв от 15° до 23°
	if s > 0.0:
		cl = lerpf(cl, 1.1 * sin(2.0 * a), s)
		cd = lerpf(cd, 0.03 + 1.8 * sin(a) * sin(a), s)
	return Vector2(cl, cd)

func _air(dt: float, rho: float) -> void:
	var b := global_basis
	var rel := linear_velocity - wind_v
	var lv := rel * b
	mach = lv.length() / 335.0
	# волновой кризис: у скорости звука сопротивление резко растёт
	var wave := 1.0 + 2.2 * smoothstep(0.78, 1.05, mach) - 0.9 * smoothstep(1.1, 1.9, mach)
	var air := lv.length()
	# Корпус
	var fd := -0.5 * rho * Vector3(drag_area.x * absf(lv.x) * lv.x, drag_area.y * absf(lv.y) * lv.y, drag_area.z * wave * absf(lv.z) * lv.z)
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
	flap_pos = move_toward(flap_pos, 1.0 if flaps else 0.0, dt * 0.4)
	var gh: float = global_position.y - (world.height(global_position.x, global_position.z) if world and global_position.y < 200.0 else -1000.0)
	var geff := 1.0 - 0.45 * exp(-maxf(gh, 0.0) / 4.0) # экран земли уменьшает индуктивное сопротивление
	var cl_sum := 0.0
	var cl_n := 0.0
	var wash := 2.0 * wing_cl / (PI * wing_ar) # скос потока за крылом
	var broken := []
	for p in aero:
		var c := to_global(p.pos)
		var fr: Basis = p.fr
		var v := ((_pv(c) - wind_v) * b) * fr
		var vf := -v.z
		# обдув винтом: рули за винтом работают даже на месте
		for t in thrusters:
			if t.id == "prop" and t.pos.z < p.pos.z and absf(t.pos.y - p.pos.y) < 1.5 and absf(t.pos.x - p.pos.x) < 1.6:
				vf += t.get("slip", 0.0)
		var fin: bool = p.id == "fin"
		var vn := v.x if fin else v.y
		var ar := wing_ar if p.id == "wing" else 3.0
		var cosw: float = cos(p.swp)
		var slope := TAU / (1.0 + 2.0 / ar) * cosw * (0.95 if p.id == "wing" else 0.9)
		if mach < 0.95: slope /= sqrt(1.0 - minf(mach * mach, 0.6)) # сжимаемость
		var cd0: float = 0.004 + 0.066 * p.thk
		var mdd: float = 0.9 - p.thk + 0.35 * (1.0 - cosw) * 2.0
		cd0 += 0.09 * smoothstep(mdd, mdd + 0.2, mach) * cosw
		var st: float = 0.19 + 0.65 * p.thk + 0.25 * (1.0 - cosw)
		var def: float = p.inc
		if p.id == "wing":
			var sd := -1.0 if p.pos.x > com.x else 1.0
			var arm := clampf((absf(p.pos.x) - 1.0) / 3.0, 0.25, 1.0)
			def += p.cam + ail * p.defl * sd * arm + 0.24 * flap_pos * p.flp
			cd0 += 0.07 * flap_pos * p.flp
			_flap(p, ail * p.defl * sd * arm)
		else:
			var behind := 1.0 if p.pos.z > com.z else -1.0
			var u: float = (-rud if fin else -ele) * p.defl * behind
			def += u
			if not fin and p.pos.z > wing_z: def -= wash
			_flap(p, u)
		var v2 := vf * vf + vn * vn
		if v2 < 1.0:
			continue
		var a := atan2(-vn, vf)
		if p.id == "wing" and absf(a) > st + 0.05 and v2 > 200.0:
			stalled = true
		var cf := coeffs(a + def, slope, cd0, ar / geff, st + 0.05 * float(p.id == "wing") + absf(def) * 0.5)
		if p.id == "wing":
			cl_sum += cf.x * p.area
			cl_n += p.area
			wing_z = p.pos.z
		var vm := sqrt(v2)
		var qs: float = 0.5 * rho * v2 * p.area
		var lf := qs * (cf.x * -vn / vm - cf.y * vf / vm)
		var ln := qs * (cf.x * vf / vm - cf.y * vn / vm)
		ln = clampf(ln, -mass * 150.0, mass * 150.0)
		# прочность: перегруженное крыло отрывается
		p.over = p.over + dt if absf(ln) > p.lmax else 0.0
		if p.over > 0.15 and not god:
			if p.id == "wing" and _snap(p, 0): p.over = 0.0
			else: broken.append(p)
		var f := fr * (Vector3(ln, 0, -lf) if fin else Vector3(0, ln, -lf))
		_force(b * f, to_global(p.ac))
	if cl_n > 0.0:
		wing_cl = lerpf(wing_cl, cl_sum / cl_n, 0.2)
	if not broken.is_empty():
		note.emit("Перегрузка! Крыло не выдержало")
		for p in broken: p.alive = false
		dead.append_array(broken)
	# Винты и реактивные двигатели
	for p in thrusters:
		var cmd := throttle if kind != "ground" else maxf(in_y, 0.0)
		if fuel <= 0.05 and not god: cmd = 0.0
		p.spool = move_toward(p.spool, cmd, dt * (0.35 if p.id == "jet" else 0.9))
		var dir: Vector3 = b * (p.basis * Vector3.FORWARD)
		var va := rel.dot(dir)
		var t := 0.0
		if p.id == "prop":
			var pw: float = p.pw * p.spool * rho / RHO0
			# мелкий шаг хорош на старте, крупный — на скорости
			var t0: float = pow(pw * pw * 2.0 * rho * p.disc, 1.0 / 3.0) * lerpf(0.9, 0.6, p.pch) * p.sol
			var vs := lerpf(70.0, 230.0, p.pch)
			var eta := 0.84 * (1.0 - smoothstep(vs * 0.7, vs * 1.3, va))
			t = t0 / (1.0 + maxf(va, 0.0) * t0 / maxf(pw * eta, 1.0))
			p.slip = sqrt(maxf(va, 0.0) ** 2 + 2.0 * t / (rho * p.disc)) - maxf(va, 0.0)
			# гироскопический момент винта: рывок по тангажу уводит нос вбок
			var gy: Vector3 = dir * p.disc * 9.0 * p.spool
			apply_torque(gy.cross(angular_velocity) * -1.0)
			apply_torque(dir * -pw / 230.0) # реактивный момент винта
			p.spin = 10.0 + p.spool * 60.0
		else:
			var burn: bool = p.ab and p.spool > 0.95
			t = p.thr * p.spool * rho / RHO0 * (1.0 - clampf(va / 900.0, 0.0, 0.5)) * (1.55 if burn else 1.0)
			var fl: Node3D = p.node.get_node("flame")
			fl.visible = p.spool > 0.1
			fl.scale = Vector3(1, 1, p.spool * randf_range(1.4, 2.0) * (2.2 if burn else 1.0) + 0.05)
		if to_global(p.pos).y > 0.0:
			_force(dir * t, to_global(p.pos))

func _flap(p: Dictionary, a: float) -> void:
	if in_view:
		var n: Node3D = p.node.get_node("h/flap")
		n.basis = n.get_meta("rest") * Basis(Vector3.RIGHT, (a if p.id != "fin" else -a) * 1.6)
		if p.id == "wing":
			var f: Node3D = p.node.get_node("h/fl2")
			f.basis = f.get_meta("rest") * Basis(Vector3.RIGHT, flap_pos * p.flp * 0.7)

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
	var tmax := 0.0
	# вихревое кольцо: быстрый спуск без поступательной скорости срывает тягу
	vrs = smoothstep(6.0, 11.0, -linear_velocity.y) * (1.0 - smoothstep(6.0, 14.0, hs))
	for p in rotors:
		var pw: float = p.pw * (1.0 if fuel > 0.05 or god else 0.12)
		var t1: float = pow(pw * pw * 2.0 * RHO0 * PI * p.rad * p.rad, 1.0 / 3.0) * 0.71 * p.sol
		tmax += t1 / n
	tmax *= (rho / RHO0) * ge * (1.0 + 0.2 * clampf(hs / 25.0, 0, 1)) * (1.0 - 0.45 * vrs) * (1.0 - 0.5 * smoothstep(75.0, 110.0, hs))
	var lw := angular_velocity * b
	var pitch := asin(clampf(-b.z.y, -1, 1))
	var bank := atan2(-b.x.y, b.y.y)
	var target := 0.0
	if assist:
		if on_ground and in_lift <= 0.0:
			target = 0.0
		else:
			var up := maxf(b.y.y, 0.5)
			target = mass * (9.8 + 1.6 * ((in_lift * 8.0 if in_lift > 0.0 else in_lift * 5.0) - linear_velocity.y)) / up / (tmax * n)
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
		_force(-(linear_velocity - wind_v - b.y * linear_velocity.dot(b.y)) * 65.0 * (0.3 + collective), at)
		react += (1.0 if i % 2 == 0 else -1.0) * pow(collective, 1.5) * p.pw / (162.0 / p.rad)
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
		var f := clampf(need / arm / tails.size(), -p.fmax, p.fmax)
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
	var racks := 0.0
	for p in parts:
		if p.mod == "ammo": racks += p.amt
	var dropped = null
	for g in guns:
		if g.has("rounds"):
			ammo["Ракеты"] = ammo.get("Ракеты", 0) + g.rounds
		if g.id == "bomb":
			ammo["Бомбы"] = ammo.get("Бомбы", 0) + 1
		var gd: Dictionary = g.gd
		g.cool = maxf(g.get("cool", 0.0) - dt, 0.0)
		g.heat = maxf(g.get("heat", 0.0) - dt * 0.2, 0.0)
		if g.id == "turret":
			if g.cool >= reload_left:
				reload_left = g.cool
				reload_full = g.gd.reload * _crew_k()
			ammo["Снаряды"] = ammo.get("Снаряды", int(racks)) + g.mag
		elif g.id == "auto":
			ammo["Автопушка"] = ammo.get("Автопушка", int(racks * 12)) + g.mag
		if g.id in ["turret", "auto"]:
			_aim_turret(g, gd, dt)
		if (g.id in ["rockets", "bomb"] and not fire2) or (not g.id in ["rockets", "bomb"] and not fire1) or g.cool > 0.0:
			continue
		if g.hp < 25.0 and g.has("mag"):
			note.emit("Орудие разбито")
			g.cool = 3.0
			continue
		if g.has("mag") and not g.id in ["rockets", "bomb"] and not god:
			if g.mag > 0:
				g.mag -= 1
			elif not _take_round(1.0 if g.id == "turret" else (0.08 if g.id == "auto" else 0.005)):
				g.cool = 1.0
				note.emit("Боеприпасы кончились")
				continue
		if g.has("rounds"):
			if g.rounds <= 0:
				continue
			g.rounds -= 1
			g.mass0 -= 25.0 * pow(gd.cal / 80.0, 2.5)
		if g.id == "bomb":
			if dropped != null or gun_t.get("bomb", 0.0) > time:
				continue
			dropped = g
			gun_t.bomb = time + 0.4
		g.cool = gd.reload * (_crew_k() if g.id == "turret" else 1.0)
		var m := muzzle(g)
		if fx:
			var sg: float = gd.get("sig", 0.0) * (1.0 + 3.0 * g.get("heat", 0.0)) * (1.0 if g.hp > 50.0 else 4.0)
			var dr := (-m.basis.z + m.basis.x * randfn(0.0, sg) + m.basis.y * randfn(0.0, sg)).normalized()
			fx.shoot(g.id, gd, m.origin, dr * gd.v + _pv(m.origin), self)
		var nb := int(Parts.val(g.id, g.g, "nb"))
		if nb > 0:
			g.kick = 1.0
			g.last = g.get("shot", 0) % nb
			g.shot = (g.last + 1) % nb
			# ствол греется: короткие очереди точнее длинных
			g.heat = minf(g.get("heat", 0.0) + gd.reload * 0.35 * minf(gd.cal / 20.0, 1.5) / nb * 100.0 / Parts.val(g.id, g.g, "bth"), 1.0)
		var imp: float = gd.m * gd.v + gd.gas * (1.0 - 1.4 * gd.get("brake", 0.0))
		if imp > 0.0 and g.id != "rockets":
			var tt := 0.25 if g.id == "turret" else 0.03
			recoil.append({f = (m.basis.z * global_basis) * imp / tt, at = to_local(m.origin + m.basis.z * gd.tip), t = tt})
	if dropped != null:
		_remove([dropped], false)

func _crew_k() -> float:
	return 1.0 / (1.0 + 0.2 * mini(crew, 3))

func _take_round(q: float) -> bool:
	for p in parts:
		if p.mod == "ammo" and p.amt >= q:
			p.amt -= q
			return true
	return false

## Положение и направление ствола (-Z).
func muzzle(g: Dictionary) -> Transform3D:
	var gd: Dictionary = g.gd
	var o := Vector2.ZERO
	if Parts.val(g.id, g.g, "nb") > 0.0:
		o = Parts.barrel_at(g.id, g.g, g.get("shot", 0))
	if g.id in ["turret", "auto"]:
		var pt: Node3D = g.node.get_node("yaw/pitch")
		var tr := pt.global_transform.orthonormalized()
		return Transform3D(tr.basis, tr * Vector3(o.x, o.y, -(gd.tip - (1.2 if g.id == "turret" else 0.3))))
	var bs: Basis = (global_basis * g.basis).orthonormalized()
	var sh := Parts.nudge(Parts.warp_of(g.id, g.side, g.g), Vector3(0, 0, -0.5)) if Parts.warped(g.id, g.g) else Vector3.ZERO
	return Transform3D(bs, to_global(g.pos) + bs * (Vector3(o.x, o.y, -gd.tip) + sh))

func _aim_turret(g: Dictionary, gd: Dictionary, dt: float) -> void:
	var y: Node3D = g.node.get_node("yaw")
	var pt: Node3D = y.get_node("pitch")
	if not has_aim or g.hp < 30.0: # разбитый привод: башню заклинило
		return
	var piv := pt.global_position
	var to := aim - piv
	var dist := to.length()
	var tm: float = dist / gd.v * (1.0 + 0.5 * gd.k * dist)
	to.y += 4.9 * tm * tm # баллистический вычислитель: поправка на падение снаряда
	to -= linear_velocity * tm
	var l: Vector3 = to * (global_basis * g.basis) # башня может стоять под наклоном
	var ty := atan2(-l.x, -l.z)
	var tp := atan2(l.y, Vector2(l.x, l.z).length())
	var rate := deg_to_rad(Parts.val(g.id, g.g, "spd"))
	y.rotation.y += clampf(angle_difference(y.rotation.y, ty), -rate * dt, rate * dt)
	pt.rotation.x = move_toward(pt.rotation.x, clampf(tp, deg_to_rad(-7), deg_to_rad(Parts.val(g.id, g.g, "elv"))), rate * 0.7 * dt)

# ---------- Разрушение ----------

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	for i in state.get_contact_count():
		var n := state.get_contact_local_normal(i)
		var at := state.get_contact_collider_position(i)
		var com_g := global_transform * com
		var v := prev_v + prev_w.cross(at - com_g) - state.get_contact_collider_velocity_at_position(i)
		var hit := -v.dot(n)
		var col = state.get_contact_collider_object(i)
		if col is StaticBody3D and col.has_meta("trees") and world:
			var ti := state.get_contact_collider_shape(i)
			if world.felled.has(ti): continue
			var e: float = world.tree_energy(ti)
			var ke := 0.5 * mass * hit * hit
			if ke > e and hit > 0.8:
				world.fell(ti, v)
				# дерево забирает только свою энергию, машина едет дальше
				state.linear_velocity = prev_v * sqrt(1.0 - minf(e / ke, 1.0))
				state.angular_velocity = prev_w * 0.8
				var o0 = shape_owner_get_owner(shape_find_owner(state.get_contact_local_shape(i)))
				if o0 and o0.has_meta("part"): # лёгкую деталь (крыло) ствол ломает, броню — нет
					hit = minf(hit, sqrt(6.0 * e / clampf(o0.get_meta("part").mass0 * 5.0, 100.0, mass)))
		if hit > 3.5:
			var o = shape_owner_get_owner(shape_find_owner(state.get_contact_local_shape(i)))
			if o and o.has_meta("part"):
				hits.append([o.get_meta("part"), hit, to_local(at), (n * global_basis).normalized()])

func _handle_damage() -> void:
	if hits.is_empty():
		return
	var gone := []
	var top = null
	for h in hits:
		if top == null or h[1] > top[1]: top = h
	if not god and dent_t <= 0.0 and top[1] > 4.0:
		# энергия удара уходит в смятие металла
		var soft: float = clampf(1.4 - Parts.armor_mm(top[0].id, top[0].g) / 90.0, 0.25, 1.4)
		_dent(top[2], top[3], clampf((top[1] - 3.0) * 0.03, 0.02, 0.6) * soft, 0.55 + clampf(top[1] * 0.03, 0.0, 1.0))
		if fx: fx.sparks(to_global(top[2]), global_basis * top[3], top[1] * 6.0)
		dent_t = 0.1
	for h in hits:
		if h[1] < 7.0 or not parts.has(h[0]): continue
		var reach := (h[1] as float) / 14.0
		if h == top and h[0].alive:
			if h[0].id == "wing" and h[1] < 30.0 and h[1] > 8.0 and _snap(h[0], 0): continue
			h[0].hp = maxf(h[0].hp - (h[1] - 6.0) * 4.0, 5.0)
			stale = true
		for p in parts:
			var d: float = (p.pos - h[0].pos).length()
			if p.alive and d < reach and h[1] * (1.0 - 0.5 * d / reach) > Parts.T[p.id].brk * (1.0 if not p.id in ["armor", "wedge"] else clampf(0.8 + Parts.val(p.id, p.g, "arm") / 350.0, 0.7, 1.7)) * _shelter(p, h[0]):
				p.alive = false
				p.burst = h[1] > Parts.T[p.id].brk * 2.2 and p == h[0]
				gone.append(p)
	hits.clear()
	if god: 
		for p in gone: p.alive = true
		return
	if not gone.is_empty():
		_remove(gone, true)

## Деталь, закрытую со всех сторон, удар достаёт хуже: первыми сминаются соседи.
func _shelter(p: Dictionary, struck: Dictionary) -> float:
	if p == struck: return 1.0
	var n := 0
	for d in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]:
		var o = by_cell.get(p.cell + d)
		if o != null and o != p and o.alive: n += 1
	return 1.0 + 0.16 * n

var wreck := false       # кабины нет: остов лежит и катится, но не управляется

## Самый большой связный кусок: он и остаётся остовом, когда погибла кабина.
static func biggest(design: Dictionary) -> Array:
	var best := []
	var left := design.duplicate()
	while not left.is_empty():
		var got := connected(left, left.keys()[0])
		if got.size() > best.size(): best = got
		for c in got: left.erase(c)
	return best

func _remove(gone: Array, debris: bool) -> void:
	var com_old := to_global(com)
	var pieces := []
	for p in gone:
		if _take(p): pieces.append(p)
	# всё, что потеряло связь с кабиной, отваливается
	var design := {}
	for p in parts:
		design[p.cell] = [p.id, p.rot, p.g]
	var ok := {}
	var con := connected(design)
	if con.is_empty() and not design.is_empty():
		con = biggest(design)
		if not wreck:
			wreck = true
			lights = false
	for c in con:
		ok[c] = true
	for p in parts.duplicate():
		if not ok.has(p.cell):
			if _take(p): pieces.append(p)
			p.loose = true
	if debris and fx:
		_break_up(pieces)
	else:
		for p in pieces: p.node.queue_free()
	_drop_belts()
	_rebuild()
	if not parts.is_empty():
		linear_velocity += angular_velocity.cross(to_global(com) - com_old)
	else:
		freeze = true

## Лента, у которой пропал хоть один каток, рвётся и остаётся на земле.
func _drop_belts() -> void:
	var on := {}
	for p in parts: on[p.node] = p
	for t in tracks.duplicate():
		if t.hubs.all(func(h): return is_instance_valid(h) and on.has(h.get_parent())): continue
		tracks.erase(t)
		for h in t.hubs:
			if is_instance_valid(h) and on.has(h.get_parent()): on[h.get_parent()].thrown = 24.0 / (1.0 + crew * 0.5)
		if fx: fx.belt(t, linear_velocity)
		else: t.queue_free()

## Убирает деталь из машины и открывает рваный срез у соседей.
func _take(p: Dictionary) -> bool:
	p.alive = false
	if not parts.has(p):
		return false
	parts.erase(p)
	for q in p.cells:
		by_cell.erase(q)
	p.shape.disabled = true
	p.shape.queue_free()
	p.shape.remove_meta("part")
	part_lost.emit(p.id)
	return true

## Соседние куски держатся вместе: машина разваливается на крупные обломки, а не на отдельные детали.
func _break_up(ps: Array) -> void:
	var at := {}
	for p in ps:
		if p.get("burst", false):
			fx.shards(p, _pv(to_global(p.pos)))
			continue
		for q in p.cells: at[q] = p
	var left := ps.filter(func(p): return not p.get("burst", false))
	while not left.is_empty():
		var grp := [left.pop_back()]
		var i := 0
		while i < grp.size():
			var p: Dictionary = grp[i]
			i += 1
			if p.get("toss", false): continue
			for q in p.cells:
				for n in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]:
					var o = at.get(q + n)
					if o != null and left.has(o) and not o.get("toss", false) and (o.get("loose", false) and p.get("loose", false) or randf() < 0.55):
						left.erase(o)
						grp.append(o)
		var cells := {}
		for p in grp: cells[p.cell] = true
		for p in grp: _tear(p, cells)
		var v := linear_velocity
		if grp[0].get("toss", false):
			v += global_basis.y * randf_range(9, 14) + global_basis.x * randf_range(-2, 2)
		fx.chunk(grp, self, v, angular_velocity)
	var alive := {}
	for p in parts: alive[p.cell] = true
	for p in parts: _tear(p, alive)

## Рваные края там, где раньше был сосед.
func _tear(p: Dictionary, near: Dictionary) -> void:
	var inn: Dictionary = inner.get(p.cell, {})
	for o in inn.keys():
		if near.has(o): continue
		var poly: PackedVector3Array = inn[o]
		inn.erase(o)
		if fx: fx.torn(p.node, p.node.transform.affine_inverse(), poly, Vector3(p.cell) - Vector3(o))

func set_lights(on: bool) -> void:
	lights = on
	for p in parts:
		if p.id == "lamp":
			p.node.get_node("light").visible = on

func _process(dt: float) -> void:
	for l in [thrusters, rotors, tails, screws]:
		for p in l:
			if p.node.has_node("spin"):
				p.node.get_node("spin").rotate_object_local(Vector3.BACK, p.get("spin", 0.0) * dt)
	for g in guns: # откат ствола и вращающийся блок
		if g.get("kick", 0.0) <= 0.0: continue
		g.kick = maxf(g.kick - dt * (2.2 if g.id == "turret" else 12.0), 0.0)
		var h = g.node.find_child("brl", true, false)
		if h == null: continue
		var spin: bool = Parts.val(g.id, g.g, "gat") > 0.0 and h.get_child_count() > 1
		if spin:
			h.rotation.z += dt * 22.0
			h.position.z = 0.0
		elif g.get("last", 0) < h.get_child_count():
			h.get_child(g.last).position.z = g.kick * g.kick * g.gd.cal * 0.0032
