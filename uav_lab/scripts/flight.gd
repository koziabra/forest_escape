extends Node3D
## Вылет: связывает аппарат, полигон, камеры, звук, боевую часть и пульт

signal exit_to_hangar
signal restart
signal dropped(pos: Vector3)

const Design := preload("res://scripts/design.gd")
const Drone := preload("res://scripts/drone.gd")
const Model := preload("res://scripts/model.gd")
const World := preload("res://scripts/world.gd")
const Hud := preload("res://scripts/hud.gd")
const Demo := preload("res://scripts/demo.gd")
const L := preload("res://scripts/lib.gd")

var d: Dictionary
var s: Dictionary
var world: Node3D
var dr: RigidBody3D
var model: Node3D
var hud: Control
var cam: Camera3D
var video: ColorRect
var cam_mode := 1              # 0 FPV, 1 погоня, 2 с земли, 3 вокруг
var ammo := 0
var live := false
var over := false
var slow := false
var link := 1.0
var verdict := ""
var boom := {}
var maxv := 0.0
var maxh := 0.0
var _snd := {}
var _shake := 0.0
var _end_t := -1.0
var _look := Vector3.ZERO
var _orbit := 0.0
var _bombs: Array = []
var _spect := Vector3.ZERO
var _debris: Array = []
var _ramp: Node3D
var org := Vector3.ZERO     # место старта
var _warned := false
var _los_t := 0
var _shade := 0.0
var _shade_now := 0.0
var demo: Node3D          # показ или репетиция в карьере

func begin(design: Dictionary, job := {}, show := false, prize := 0) -> void:
	d = design
	s = Design.compute(d)
	world = World.new()
	add_child(world)
	world.build(d)
	dr = Drone.new()
	dr.setup(d, s, world)
	add_child(dr)
	model = Model.new()
	dr.add_child(model)
	model.build(d, s)
	ammo = s.whn
	org = World.PLACES[int(d.start)].start
	org.y = world.height(org.x, org.z)
	var y: float = org.y
	world.focus = org
	if s.plane:
		var pos := Vector3(org.x, y + 2.6 + d.span * .1, org.z + 4)
		dr.start(pos)
		dr.rotate_x(deg_to_rad(10))
		_ramp = Node3D.new()
		add_child(_ramp)
		_ramp.position = Vector3(org.x, 0, org.z)
		var st := L.mat("metal", Color(.5, .5, .48), .5, .7, 1.5)
		for x: float in [-1, 1]:
			L.add(_ramp, L.bevel(.09, .12, 5.5, .02), st, Vector3(x * .22, pos.y - s.body * .5 - .1, 4), Vector3(10, 0, 0))
		for z: float in [2.0, 6.0]:
			for x: float in [-1, 1]:
				var hh: float = pos.y - s.body * .5 - .15 - (z - 4) * .176 - y
				L.add(_ramp, L.cyl(.035, .035, hh, 8), st, Vector3(x * .5, y + hh * .5, z), Vector3(0, 0, x * 7))
	else:
		var r: float = pow(d.wh_m / (1750.0 * PI * 3.4), 1.0 / 3.0) if ammo > 0 else 0.0
		var gh: float = s.leg
		# груз не должен проваливаться в площадку
		dr.start(Vector3(org.x, y + maxf(gh, r * 2.6) + .03, org.z))
	dr.freeze = true
	dr.crashed.connect(_on_crash)
	dr.drowned.connect(func():
		hud.add_log("Аппарат в воде, электроника залита")
		_finish("Утонул"))
	dr.prop_broken.connect(_on_prop)
	dr.wing_broken.connect(_on_wing)
	dr.motor_burnt.connect(func(_i): hud.add_log("Мотор сгорел!"); world.fx.burn(dr, Vector3.ZERO, .15, 20))
	cam = Camera3D.new()
	cam.far = 9000
	cam.near = .03
	add_child(cam)
	cam.current = true
	var ear := AudioListener3D.new()
	cam.add_child(ear)
	ear.make_current()
	var cl := CanvasLayer.new()
	add_child(cl)
	video = ColorRect.new()
	video.set_anchors_preset(Control.PRESET_FULL_RECT)
	video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = preload("res://shaders/video.gdshader")
	vm.set_shader_parameter("kind", int(d.cam))
	video.material = vm
	video.visible = false
	cl.add_child(video)
	hud = Hud.new()
	hud.fl = self
	hud.dr = dr
	cl.add_child(hud)
	hud.pressed.connect(_press)
	world.report.connect(hud.add_log)
	world.shock_at_camera.connect(func(k): _shake = maxf(_shake, clampf(k * .05, 0, 1.4)))
	for q in [["prop", 5.0], ["whine", 3.0], ["engine", 9.0], ["jet", 14.0], ["wind", 1.0]]:
		var a := AudioStreamPlayer3D.new()
		a.stream = L.snd(q[0], true)
		a.unit_size = q[1] * (1.0 + s.D * 1.5)
		a.volume_db = -80
		a.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		dr.add_child(a)
		_snd[q[0]] = a
	cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP
	_snd.wind.stream = L.snd("wind", true)
	_look = dr.global_position
	# прогрев шейдеров взрыва под землёй, чтобы первый подрыв не дёргал
	_warm.call_deferred()
	if ammo == 0: hud.add_log("Аппарат без боевой части")
	hud.add_log("Нажми СТАРТ" + (": взлёт с катапульты" if s.plane else ", затем левый стик вверх"))
	if not job.is_empty():
		demo = Demo.new()
		add_child(demo)
		demo.setup(self, job, show, prize)

## В первом кадре движок ещё не знает, где стоят новые источники частиц, и рисует их в начале координат — ждём кадр
func _warm() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(world): world.explode(org + Vector3(0, -40, -20), 2, .2, Vector3.DOWN, 0, true)

func _press(id: String) -> void:
	match id:
		"menu", "menu2": exit_to_hangar.emit()
		"again", "again2": restart.emit()
		"quit": over = true
		"cam": cam_mode = (cam_mode + 1) % 4; _orbit = 0
		"mode":
			dr.mode = (dr.mode + 1) % 3
			hud.sticks.L.v = Vector2(0, 0.0 if dr.mode == 2 else (2.0 * s.hover - 1.0 if not s.plane else 0.3))
			dr._hold_ok = false
			dr._hold_y = dr.global_position.y
			dr._hold_h = dr.global_position.y
			dr._int = Vector3.ZERO
			dr._ivel = Vector3.ZERO
			dr._iv = 0
		"slow": slow = not slow; Engine.time_scale = .2 if slow else 1.0
		"vtol": dr.toggle_vtol(); hud.add_log(["Режим коптера: торможу и зависаю", "Разгон: скоро полечу на крыле", ""][dr.trans])
		"go":
			if dr.flying or dr.t > 0.0: return
			dr.launch()
			if not s.plane:
				dr._hold_y = dr.global_position.y
				hud.sticks.L.v.y = 0.0 if dr.mode == 2 else -1.0
				if dr.mode == 2: dr._hold_y += 1.6
			elif dr.mode < 2: hud.sticks.L.v.y = .6
		"fire":
			if d.deliv == 1: _drop()
			else:
				if live: _detonate(dr.global_position)
				else: hud.add_log("Предохранитель ещё включён")

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_GO_BACK_REQUEST:
		if demo == null or not demo.show: exit_to_hangar.emit()
		elif hud.visible: over = true
	if w == NOTIFICATION_PREDELETE: Engine.time_scale = 1.0

func _keys() -> Array:
	var k := func(a: int, b: int) -> float: return float(Input.is_physical_key_pressed(b)) - float(Input.is_physical_key_pressed(a))
	var l := Vector2(k.call(KEY_A, KEY_D), k.call(KEY_S, KEY_W))
	var r := Vector2(k.call(KEY_LEFT, KEY_RIGHT), k.call(KEY_DOWN, KEY_UP))
	if not Input.get_connected_joypads().is_empty():
		var q: int = Input.get_connected_joypads()[0]
		var dz := func(x: float) -> float: return x if absf(x) > .07 else 0.0
		l += Vector2(dz.call(Input.get_joy_axis(q, JOY_AXIS_LEFT_X)), -dz.call(Input.get_joy_axis(q, JOY_AXIS_LEFT_Y)))
		r += Vector2(dz.call(Input.get_joy_axis(q, JOY_AXIS_RIGHT_X)), -dz.call(Input.get_joy_axis(q, JOY_AXIS_RIGHT_Y)))
	return [l, r]

func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.is_echo() or not hud.visible: return
	match e.physical_keycode:
		KEY_SPACE: _press("go" if not dr.flying else "fire")
		KEY_C: _press("cam")
		KEY_M: _press("mode")
		KEY_T: _press("slow")
		KEY_R: if demo == null or not demo.show: _press("again")
		KEY_V: if s.cls == "vtol": _press("vtol")
		KEY_ESCAPE: _press("menu" if demo == null or not demo.show else "quit")

func _physics_process(dt: float) -> void:
	if dr == null: return
	var k := _keys()
	var lv: Vector2 = hud.sticks.L.v
	var rv: Vector2 = hud.sticks.R.v
	if absf(k[0].y) > 0.0:
		if dr.mode == 2: lv.y = k[0].y
		else:
			hud.sticks.L.v.y = clampf(hud.sticks.L.v.y + k[0].y * dt * 1.4, -1, 1)
			lv = hud.sticks.L.v
	lv.x += k[0].x
	rv += k[1]
	link = _link()
	var ctl := 1.0 if link > .06 else 0.0
	dr.in_thr = (lv.y + 1.0) * .5
	dr.in_yaw = clampf(lv.x, -1, 1) * ctl
	dr.in_pitch = clampf(rv.y, -1, 1) * ctl
	dr.in_roll = clampf(rv.x, -1, 1) * ctl
	if dr.flying and not over:
		maxv = maxf(maxv, dr.airspeed)
		maxh = maxf(maxh, dr.agl)
		live = ammo > 0 and dr.global_position.distance_to(dr.home) >= d.safe or (live and ammo > 0)
		if live and d.deliv == 0:
			if d.fuse == 1 and dr.agl < d.fuse_h and dr.linear_velocity.y < -.5: _detonate(dr.global_position)
			elif d.fuse == 2 and dr.t > d.fuse_t: _detonate(dr.global_position)
		world.focus = dr.global_position
		var side := maxf(absf(dr.global_position.x), absf(dr.global_position.z))
		if side > World.EDGE - 350.0 and not _warned:
			_warned = true
			hud.add_log("Скоро край полигона, разворачивайся")
		elif side < World.EDGE - 500.0: _warned = false
		if side > World.EDGE: _finish("Связь потеряна: край полигона")
	for b in _bombs.duplicate(): _bomb(b, dt)
	if _end_t >= 0.0:
		_end_t += dt / Engine.time_scale
		if _end_t > 4.0 and not over: over = true

func _link() -> float:
	var r: float = dr.global_position.distance_to(dr.home)
	var rng: float = 700.0 * sqrt(d.vtx / 100.0)
	# холм между антенной и аппаратом глушит сигнал
	_los_t -= 1
	if _los_t <= 0:
		_los_t = 12
		var a: Vector3 = dr.home + Vector3(0, 5, 0)
		var deep := 0.0
		for i in 24:
			var p := a.lerp(dr.global_position, (i + 1) / 26.0)
			deep = maxf(deep, world.height(p.x, p.z) - p.y)
		_shade = clampf(deep / 40.0, 0, 1) * .75
	_shade_now = move_toward(_shade_now, _shade, .01)
	var low := clampf(1.0 - (dr.agl + .5) / 3.0, 0, 1) * smoothstep(60.0, 400.0, r) * .35
	return clampf(1.15 - pow(r / rng, 1.5) - low - _shade_now, 0, 1)

# ---------------------------------------------------------------- боевая часть
func _on_crash(dv: float) -> void:
	if dv > 2.0: world.play("hit", dr.global_position, clampf(dv * 1.5 - 14, -20, 4), randf_range(.8, 1.2) / clampf(pow(s.mass, .12), .8, 1.8), 6)
	if boom: return
	if live and d.deliv == 0 and d.fuse == 0 and dv >= d.fuse_v:
		_detonate.call_deferred(dr.global_position)
	elif dv > s.strength * 2.2:
		if _end_t < 0:
			hud.add_log("Аппарат разбит, удар %.0f м/с" % dv)
			if s.eng >= 2 or dv > s.strength * 3.0: world.fx.burn(dr, Vector3.ZERO, clampf(s.body, .15, .9), 40)
			_finish("Крушение")

func _finish(v: String) -> void:
	if _end_t < 0:
		verdict = v
		_end_t = 0.0

func _detonate(p: Vector3) -> void:
	if boom or ammo <= 0: return
	ammo = 0
	boom = world.explode(p, int(d.wh), d.wh_m * d.wh_pow / 100.0, -dr.global_basis.z, int(d.wh_fr))
	_spect = cam.global_position
	if cam_mode == 0 or _spect.distance_to(p) < 14.0 + boom.R * 4:
		var back: Vector3 = dr.global_basis.z * Vector3(1, 0, 1)
		back = back.normalized() if back.length() > .1 else Vector3.BACK
		_spect = p + back * (16.0 + boom.R * 5) + Vector3(0, 4.0 + boom.R * 1.6, 0)
		_spect.y = maxf(_spect.y, world.height(_spect.x, _spect.z) + 2.0)
	_look = p
	_debris_burst(p)
	dr.visible = false
	dr.armed = false
	dr.freeze = true
	dr.flying = false
	dr.dead = true
	dr.collision_layer = 0
	dr.collision_mask = 0
	for a in _snd.values(): a.stop()
	_finish("Подрыв")

func _debris_burst(p: Vector3) -> void:
	for m in model.blades: _loose(m, p, 16.0)
	for m in model.arms: _loose(m, p, 12.0)
	for m in model.wings.values(): _loose(m, p, 10.0)

func _loose(n: Node3D, from: Vector3, v: float) -> void:
	if not is_instance_valid(n) or not n.is_inside_tree(): return
	var r := RigidBody3D.new()
	r.mass = maxf(s.mass * .04, .02)
	r.collision_layer = 2
	r.collision_mask = 1
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(s.D * .6 + .05, .03, .06) if n in model.blades else Vector3(.1, .04, .1)
	c.shape = b
	r.add_child(c)
	add_child(r)
	r.global_transform = Transform3D(n.global_basis.orthonormalized(), n.global_position)
	n.reparent(r)
	n.visible = true
	var o := (n.global_position - from).normalized() + Vector3(randf_range(-.6, .6), randf_range(.3, 1.2), randf_range(-.6, .6))
	r.linear_velocity = dr.linear_velocity * .5 + o * v * randf_range(.4, 1)
	r.angular_velocity = Vector3(randfn(0, 14), randfn(0, 14), randfn(0, 14))

func _on_prop(i: int, _p: Vector3) -> void:
	hud.add_log("Сломан винт %d" % (i + 1) if s.prop else "Повреждён двигатель %d" % (i + 1))
	if s.prop and i < model.blades.size():
		_loose(model.blades[i], dr.global_position, 5.0)
		model.discs[i].visible = false

func _on_wing() -> void:
	hud.add_log("Крыло разрушено, перегрузка %.1f g" % dr.gload)
	for sd in [-1.0, 1.0]:
		if not dr.wing_ok[sd] and model.wings.has(sd) and is_instance_valid(model.wings[sd]):
			_loose(model.wings[sd], dr.global_position, 3.0)
			model.wings.erase(sd)

func _drop() -> void:
	if ammo <= 0: return
	ammo -= 1
	var m: Node3D = model.bombs[ammo]
	var r := RigidBody3D.new()
	r.mass = d.wh_m
	r.continuous_cd = true
	r.contact_monitor = true
	r.max_contacts_reported = 2
	r.collision_layer = 2
	r.collision_mask = 1
	r.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	r.gravity_scale = d.grav / 9.8
	var rad: float = pow(d.wh_m / (1750.0 * PI * 3.4), 1.0 / 3.0)
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(rad * 2, rad * 2, rad * 5)
	c.shape = b
	r.add_child(c)
	r.add_collision_exception_with(dr)      # не цепляет сам аппарат
	add_child(r)
	r.global_transform = Transform3D(m.global_basis.orthonormalized(), m.global_position - dr.global_basis.y * rad * .5)
	m.reparent(r)
	r.linear_velocity = dr.linear_velocity
	r.angular_velocity = dr.angular_velocity * .3
	_bombs.append({"n": r, "t": 0.0, "v": r.linear_velocity, "r": rad})
	# аппарат стал легче: пересчёт массы
	dr.mass -= d.wh_m
	world.play("click", r.global_position, 0, .8, 5)

func _bomb(b: Dictionary, dt: float) -> void:
	var r: RigidBody3D = b.n
	b.t += dt
	var v: Vector3 = r.linear_velocity - world.wind_at(r.global_position, world.time)
	# сопротивление и стабилизация хвостом
	r.apply_central_force(-v * v.length() * .5 * s.rho * exp(-maxf(r.global_position.y - org.y, 0.0) / 8400.0) * (.22 + .5 * smoothstep(240.0, 330.0, v.length())) * PI * b.r * b.r)
	if v.length() > 1.0:
		var ax := (-r.global_basis.z).cross(v.normalized())
		r.angular_velocity = r.angular_velocity.lerp(ax * clampf(v.length() * .35, 0, 8), minf(dt * 5.0, 1))
	var hh: float = r.global_position.y - world.height(r.global_position.x, r.global_position.z)
	var dv: float = (r.linear_velocity - b.v).length()
	b.v = r.linear_velocity
	var go := false
	var safe: bool = r.global_position.distance_to(dr.home) >= d.safe
	match int(d.fuse):
		0: go = dv > maxf(d.fuse_v, 1.0) and b.t > .2
		1: go = hh < d.fuse_h and b.t > .4 and r.linear_velocity.y < 0
		2: go = b.t > d.fuse_t
		3: go = r.get_contact_count() > 0 and hud.hold.has("fire")
	if d.wh == 1: go = r.get_contact_count() > 0 and b.t > .1      # учебный груз: важно только место касания
	if hh < -3: go = true
	if go: dropped.emit(r.global_position)
	if go and safe:
		_bombs.erase(b)
		var p := r.global_position
		var dir := -r.global_basis.z
		r.queue_free()
		var res: Dictionary = world.explode(p, int(d.wh), d.wh_m * d.wh_pow / 100.0, dir, int(d.wh_fr))
		var dist: float = p.distance_to(dr.global_position)
		if dr.flying and d.wh != 1:
			var kpa: float = World.pressure(res.kg, dist)
			if kpa > 4.0: dr.blast((dr.global_position - p).normalized() * kpa * 40.0 * s.body * s.body * 4.0)
		hud.add_log(("Груз упал в %d м от старта" if d.wh == 1 else "Подрыв в %d м от старта") % p.distance_to(dr.home))
	elif go:
		_bombs.erase(b)
		hud.add_log("Не взорвался: предохранитель (ближе %d м)" % d.safe)

func summary() -> Array:
	var a := [["Целей уничтожено", "%d из %d" % [world.killed, world.total]], ["Время полёта", "%d с" % dr.t], ["Макс. скорость", "%d км/ч" % (maxv * 3.6)], ["Макс. высота", "%d м" % maxh]]
	if s.eng <= 1: a.append(["Остаток батареи", "%d %%" % (maxf(dr.soc, 0) * 100)])
	else: a.append(["Остаток топлива", "%.2f кг" % maxf(dr.fuel, 0)])
	if boom:
		a.append(["Расстояние от старта", "%d м" % boom.pos.distance_to(dr.home)])
		a.append(["Огненный шар", "%.1f м" % (boom.R * 2)])
		a.append(["Давление волны в 5 / 10 / 20 м", "%d / %d / %d кПа" % [World.pressure(boom.kg, 5), World.pressure(boom.kg, 10), World.pressure(boom.kg, 20)]])
	return a

# ---------------------------------------------------------------- камеры и звук
func _process(dt: float) -> void:
	if dr == null: return
	var rdt := dt / Engine.time_scale
	model.animate(dt, dr.w if s.prop else dr.thrust_ratio(), dr.alive, dr.ail, dr.ele, dr.rud, dr.t)
	if s.servo >= 0: model.mounts[s.servo].rotation.z = -dr._tri
	if boom.is_empty(): _audio()
	_shake = maxf(_shake - rdt * 1.6, 0)
	var tr := dr.get_global_transform_interpolated() if dr.is_physics_interpolated() else dr.global_transform
	var p := tr.origin
	var sz: float = maxf(s.extent.length(), .25)
	video.visible = cam_mode == 0 and boom.is_empty() and (demo == null or demo.phase in ["fly", "over"])
	if demo and demo.camera(cam): return
	cam.fov = 68
	if not boom.is_empty():
		cam.global_position = cam.global_position.lerp(_spect, minf(rdt * 6, 1)) if cam.global_position.distance_to(_spect) < 25 else _spect
		cam.look_at(_look + Vector3(0, boom.R * .5, 0))
	else:
		match cam_mode:
			0:
				var pt: float = deg_to_rad(d.camt)
				cam.global_transform = tr * Transform3D(Basis(Vector3.RIGHT, pt), model.cam_pos)
				cam.fov = clampf(rad_to_deg(2.0 * atan(tan(deg_to_rad(d.fov) * .5) * .62)), 15, 110)
				(video.material as ShaderMaterial).set_shader_parameter("q", clampf(link * 1.25, 0, 1))
			1:
				var back := tr.basis.z * Vector3(1, 0, 1)
				back = back.normalized() if back.length() > .15 else (cam.global_position - p).normalized() * Vector3(1, 0, 1)
				var want := p + back * sz * (3.4 if s.plane else 4.2) + Vector3(0, sz * 1.35, 0)
				want.y = maxf(want.y, world.height(want.x, want.z) + .25)
				var k := 1.0 - exp(-rdt * (7.0 if s.plane else 6.0))
				if cam.global_position.distance_to(p) > sz * 60: k = 1.0
				cam.global_position = (cam.global_position + dr.linear_velocity * dt * .85).lerp(want, k)
				_look = p + Vector3(0, sz * .25, 0)
				if cam.global_position.distance_to(_look) > .05: cam.look_at(_look)
			2:
				var o := Vector3(org.x + 4.5, world.height(org.x + 4.5, org.z + 9) + 1.75, org.z + 9)
				cam.global_position = o
				if o.distance_to(p) > .1: cam.look_at(p)
				cam.fov = clampf(rad_to_deg(atan(sz * 7.0 / maxf(o.distance_to(p), 1))) * 2, 7, 68)
			3:
				_orbit += rdt * .35
				cam.global_position = p + Vector3(sin(_orbit), .38, cos(_orbit)) * sz * 3.6
				cam.global_position.y = maxf(cam.global_position.y, world.height(cam.global_position.x, cam.global_position.z) + .1)
				cam.look_at(p)
	if _shake > 0:
		cam.rotate_object_local(Vector3.RIGHT, randfn(0, .012) * _shake)
		cam.rotate_object_local(Vector3.UP, randfn(0, .012) * _shake)
		cam.rotate_object_local(Vector3.BACK, randfn(0, .02) * _shake)

func _audio() -> void:
	var om := 0.0
	var n := 0
	for i in dr.w.size():
		if dr.alive[i] and (s.cls != "vtol" or dr.w[i] > 60.0):
			om += dr.w[i]
			n += 1
	om /= maxi(n, 1)
	var ts := lerpf(Engine.time_scale, 1.0, .35)
	var thr := 0.0
	for q in dr.thrust: thr += q
	var set_a := func(k: String, vol: float, pitch: float):
		var a: AudioStreamPlayer3D = _snd[k]
		if vol < .004:
			a.stop()
			return
		if not a.playing: a.play(randf() * 1.5)
		a.volume_db = linear_to_db(vol)
		a.pitch_scale = clampf(pitch * ts, .05, 6)
	if s.prop:
		var bpf: float = om / TAU * d.pb
		set_a.call("prop", clampf(pow(om / (s.rpm * TAU / 60 + 1), 1.4), 0, 1) * 1.1, bpf / 200.0)
		set_a.call("whine", clampf(om / 2500.0, 0, .4) * (.8 if s.eng <= 1 else 0.0), om / TAU * 7.0 / 1400.0)
		if s.eng == 2: set_a.call("engine", .9 if om > 20 else 0.0, om / TAU / 100.0)
	else: set_a.call("jet", clampf(.12 + thr / (s.fmax * s.n), 0, 1) if dr.armed else 0.0, .55 + .6 * thr / (s.fmax * s.n))
	set_a.call("wind", clampf(dr.airspeed / 45.0, 0, 1) * (.8 if cam_mode == 0 else .3), .7 + dr.airspeed / 60.0)
