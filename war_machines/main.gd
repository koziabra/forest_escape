extends Node3D
## Военный конструктор: собери машину в ангаре и испытай её на полигоне.

const Vehicle := preload("res://vehicle.gd")
const World := preload("res://world.gd")
const Hangar := preload("res://hangar.gd")
const Hud := preload("res://hud.gd")
const Fx := preload("res://fx.gd")
const Parts := preload("res://parts.gd")

var world
var hangar
var hud
var fx
var car
var cam: Camera3D
var testing := false
var spot := 0
var cam_yaw := 0.0
var cam_pitch := 0.25
var look_idle := 10.0
var view := 0          # 0 — сзади, 1 — ближе/прицел, 2 — из кабины
var engine: AudioStreamPlayer
var tick := 0
var pin_world = null

func _ready() -> void:
	world = World.new()
	add_child(world)
	fx = Fx.new()
	fx.world = world
	world.fx = fx
	add_child(fx)
	cam = Camera3D.new()
	cam.far = 6000.0
	cam.near = 0.15
	cam.fov = 65
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.world = world
	hud.touch = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	layer.add_child(hud)
	hud.look.connect(_look)
	hud.pressed_cmd.connect(_cmd)
	fx.message.connect(hud.say)
	_engine_sound()
	hangar = Hangar.new()
	add_child(hangar)
	hangar.test_requested.connect(start_test)
	hangar.load_opts(1 if hud.touch else 2)
	hangar.settings_changed.connect(_settings)
	_settings()
	to_hangar()

func _engine_sound() -> void:
	var n := 11025
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n: # целое число периодов, поэтому петля без щелчка
		var t := float(i) / n
		var s := 0.0
		for k in [[55, 0.5], [110, 0.32], [27, 0.3], [165, 0.18], [221, 0.1]]:
			s += sin(TAU * k[0] * 0.5 * 2.0 * t) * k[1]
		s *= 0.75 + 0.25 * sin(TAU * 14 * t)
		data.encode_s16(i * 2, int(clampf(s * 0.6, -1, 1) * 28000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 11025
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	engine = AudioStreamPlayer.new()
	engine.stream = w
	add_child(engine)

func _settings() -> void:
	var o: Dictionary = hangar.opts
	world.set_quality(o.q)
	world.set_hour(o.hour if testing else 0)
	if not testing: # в ангаре ровный тёплый свет
		world.env.ambient_light_color = Color(0.95, 0.93, 0.88)
		world.env.ambient_light_energy = 0.6
	world.wind_k = o.wind
	world.sea = o.sea
	world.hostile = o.hostile > 0

func to_hangar() -> void:
	testing = false
	get_tree().quit_on_go_back = true
	if car:
		car.queue_free()
		car = null
	hud.car = null
	hud.visible = false
	hud.release_all()
	fx.clear()
	world.visible = false
	engine.stop()
	hangar.activate(true)
	_settings()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func start_test(s: int) -> void:
	spot = s
	hangar.activate(false)
	world.visible = true
	world.reset_targets()
	hud.visible = true
	testing = true
	get_tree().quit_on_go_back = false # «Назад» на Android возвращает в ангар
	view = 0
	if not hud.touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_settings()
	respawn()
	engine.play()
	hud.say({"plane": "Дай полный газ, на скорости тяни нос вверх", "heli": "Поднимайся и наклоняй машину, чтобы лететь"}.get(car.kind, "Море: корабли-мишени прямо по курсу" if s == 3 else "Полигон: препятствия впереди, мишени справа" if s == 1 else "Поехали!"))

func respawn() -> void:
	var assist := true
	if car:
		assist = car.assist
		car.queue_free()
	fx.clear()
	hud.release_all()
	car = Vehicle.new()
	car.world = world
	car.fx = fx
	car.assist = assist
	add_child(car)
	car.god = hangar.opts.god > 0
	car.setup(hangar.design, hangar.body)
	car.note.connect(hud.say)
	car.set_lights(world.hour == 3)
	world.car = car
	var low := 99.0
	for q in car.by_cell:
		low = minf(low, q.y)
	var sp: Array = world.spawn(spot)
	var up := 0.95 if spot != 3 else 0.2
	car.global_transform = Transform3D(Basis(Vector3.UP, sp[1]), sp[0] + Vector3.UP * (up - low))
	if car.kind != "ground":
		car.linear_velocity = -car.global_basis.z * sp[2] * (1.0 if car.kind == "plane" else 0.4)
		if sp[2] > 0.0:
			car.throttle = 0.8
			car.collective = 0.45
			for t in car.thrusters:
				t.spool = 0.8
	car.prev_v = car.linear_velocity
	hud.car = car
	cam_yaw = sp[1]
	cam_pitch = 0.22
	look_idle = 10.0
	cam.make_current()
	cam.global_position = car.global_position + Vector3(0, 6, 15).rotated(Vector3.UP, sp[1])

func _look(rel: Vector2) -> void:
	var k := 0.0045 if view == 0 else 0.0028
	cam_yaw -= rel.x * k
	cam_pitch = clampf(cam_pitch + rel.y * k, -1.2, 1.35)
	look_idle = 0.0

func _cmd(id: String) -> void:
	match id:
		"hangar": to_hangar.call_deferred()
		"reset": respawn.call_deferred()
		"lights":
			if car: car.set_lights(not car.lights)
		"flaps":
			if car:
				car.flaps = not car.flaps
				hud.say("Закрылки выпущены" if car.flaps else "Закрылки убраны")
		"view": view = (view + 1) % 3
		"assist":
			if car:
				car.assist = not car.assist
				hud.say("Помощник пилота включён" if car.assist else "Прямое управление: помощник выключен")

func _input(e: InputEvent) -> void:
	if not testing:
		return
	if hud.handle(e):
		if not hud.touch:
			hud.touch = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(e.relative * 0.6)
	elif e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		for b in hud.buttons(): # мышью тоже можно нажать экранную кнопку
			if e.position.distance_to(b[2]) < b[3]:
				_cmd(b[0])
				return
		hud.touch = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_B: _cmd("hangar")
			KEY_R: _cmd("reset")
			KEY_V: _cmd("view")
			KEY_F: _cmd("assist")
			KEY_L: _cmd("lights")
			KEY_G: _cmd("flaps")
			KEY_ESCAPE:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				else:
					_cmd("hangar")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and testing:
		to_hangar()

func _key(a: int, b: int) -> float:
	return float(Input.is_physical_key_pressed(a)) - float(Input.is_physical_key_pressed(b))

func _physics_process(_dt: float) -> void:
	if not testing or not car:
		return
	var cap := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	car.in_x = clampf(_key(KEY_D, KEY_A) + _key(KEY_RIGHT, KEY_LEFT) + _curve(hud.stick.x), -1, 1)
	car.in_y = clampf(_key(KEY_W, KEY_S) + _key(KEY_UP, KEY_DOWN) - _curve(hud.stick.y), -1, 1)
	car.in_yaw = clampf(_key(KEY_E, KEY_Q) + float(hud.is_held("yr")) - float(hud.is_held("yl")), -1, 1)
	car.in_lift = clampf(_key(KEY_SHIFT, KEY_CTRL) + float(hud.is_held("up")) - float(hud.is_held("down")), -1, 1)
	car.brake = Input.is_physical_key_pressed(KEY_SPACE) or hud.is_held("brake")
	car.fire1 = hud.is_held("fire1") or (cap and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	car.fire2 = hud.is_held("fire2") or (cap and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
	# куда смотрит камера — туда наводятся башни
	var o := cam.global_position
	var d := -cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(o, o + d * 2500.0, 5)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	car.aim = hit.position if hit else o + d * 1500.0
	car.has_aim = true
	tick += 1
	if tick % 8 == 0:
		_predict()

func _curve(v: float) -> float: # мёртвая зона и мягкий центр джойстика
	var a := absf(v)
	return 0.0 if a < 0.12 else signf(v) * pow((a - 0.12) / 0.88, 1.4)

## Расчёт точки падения снаряда по той же баллистике, что и в fx.gd.
func _predict() -> void:
	pin_world = null
	var g = null
	for id in ["turret", "auto", "mg", "rockets", "bomb"]:
		for p in car.guns:
			if p.id == id and p.get("rounds", 1) > 0:
				g = p
				break
		if g: break
	if g == null:
		return
	var gd: Dictionary = g.gd
	var m: Transform3D = car.muzzle(g)
	var pos := m.origin
	var vel: Vector3 = -m.basis.z * gd.v + car.linear_velocity
	var dir := vel.normalized()
	var space := get_world_3d().direct_space_state
	var dt := 0.06 if gd.v > 100.0 else 0.12
	var t := 0.0
	for i in 110:
		var r: Array = Fx.step(pos, vel, dir, gd, t, dt)
		t += dt
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos, r[0], 5))
		if hit or r[0].y < 0.0:
			pin_world = hit.position if hit else r[0]
			return
		pos = r[0]
		vel = r[1]
	pin_world = pos

func _process(dt: float) -> void:
	if not testing or not car:
		return
	look_idle += dt
	fx.car_fx(car, dt)
	var tr: Transform3D = car.get_global_transform_interpolated() if car.is_physics_interpolated_and_enabled() else car.global_transform
	var focus: Vector3 = tr * car.com
	if car.kind == "plane" and look_idle > 1.6 and car.linear_velocity.length() > 15.0: # камера следует за курсом
		var v: Vector3 = car.linear_velocity.normalized()
		cam_yaw = lerp_angle(cam_yaw, atan2(-v.x, -v.z), 1.0 - exp(-2.5 * dt))
		cam_pitch = lerpf(cam_pitch, 0.16 - asin(v.y) * 0.9, 1.0 - exp(-2.5 * dt))
	elif car.kind == "heli" and look_idle > 1.6:
		cam_yaw = lerp_angle(cam_yaw, tr.basis.get_euler().y, 1.0 - exp(-2.0 * dt))
	var b := Basis.from_euler(Vector3(-cam_pitch, cam_yaw, 0))
	if view == 2:
		var seat := Vector3.ZERO
		for p in car.parts:
			if p.id == "cockpit":
				seat = p.pos + Vector3(0, 0.75, -0.2)
		cam.global_transform = Transform3D(b if car.kind == "ground" else tr.basis.orthonormalized() * Basis.from_euler(Vector3(-cam_pitch + 0.16, 0, 0) if look_idle < 1.6 else Vector3.ZERO), tr * seat)
		cam.fov = 75.0
	else:
		var r: float = car.radius
		var ds := (r * 1.5 + 5.0) if view == 0 else (r * 0.6 + 2.5)
		focus += Vector3.UP * (r * 0.38 + 0.8) if view == 0 else Vector3.UP * (r * 0.3 + 1.4)
		var at := focus + b.z * ds
		at.y = maxf(at.y, world.height(at.x, at.z) + 0.6)
		cam.global_transform = Transform3D(b, at)
		cam.fov = lerpf(cam.fov, (66.0 if view == 0 else 38.0) + clampf(car.linear_velocity.length() * 0.05, 0.0, 10.0), 0.1)
	hud.pin = null
	if pin_world != null and not cam.is_position_behind(pin_world):
		hud.pin = cam.unproject_position(pin_world)
	# звук двигателя
	var load_: float = clampf(car.rpm / maxf(car.rev, 1.0), 0.0, 1.0) if car.kind == "ground" else car.throttle * float(car.fuel > 0.05 or car.god)
	engine.pitch_scale = lerpf(engine.pitch_scale, (0.6 if car.kind != "ground" else clampf(car.rev / 3600.0, 0.45, 1.3)) + load_ * (1.3 if car.kind == "ground" else 1.9), 0.1)
	engine.volume_db = -80.0 if car.parts.is_empty() or (car.power <= 0.0 and car.thrusters.is_empty() and car.rotors.is_empty()) else lerpf(-20.0, -9.0, load_)
