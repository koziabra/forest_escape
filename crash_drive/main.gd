extends Node3D
## Crash Drive — главный скрипт: меню, управление, камера, интерфейс, звук.

enum { MENU, DRIVE, PAUSE }

const COLORS := [Color(0.80, 0.09, 0.07), Color(0.10, 0.17, 0.32), Color(0.95, 0.62, 0.04), Color(0.16, 0.27, 0.17),
	Color(0.62, 0.64, 0.66), Color(0.88, 0.88, 0.85), Color(0.04, 0.04, 0.05), Color(0.05, 0.42, 0.52)]
const SHOW := Vector3(0, 0, 134)

var map: GameMap
var debris_root: Node3D
var specs: Array[Dictionary] = []
var sel := 0
var color := Color.RED
var state := MENU
var car: SoftCar
var view: CarView
var others: Array[CarView] = []
var spawn_i := 0
var slow := false

var cam: Camera3D
var cam_mode := 0
var orbit := Vector2(0.0, 0.25)
var orbit_t := 0.0
var cam_dir := Vector3.FORWARD
var cam_pos := Vector3.ZERO
var shake := 0.0

var next_gate := 0
var run_time := 0.0
var running := false
var best := 0.0
var gate_node: Node3D

var ui: CanvasLayer
var menu_ui: Control
var hud: Control
var pause_ui: Control
var lb := {}
var bars := {}
var touch := {}
var pedals := {}
var fingers := {}      # номер пальца -> педаль
var toast_t := 0.0

var snd := {}
var crash_cd := 0.0
var skid: Array[CPUParticles3D] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	specs = CarSpecs.all()
	map = GameMap.new()
	map.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(map)
	debris_root = Node3D.new()
	map.add_child(debris_root)
	cam = Camera3D.new()
	cam.fov = 62
	cam.far = 900
	add_child(cam)
	_make_gate()
	_make_audio()
	_make_ui()
	_park_cars()
	_select(0)
	_load_best()


# ------------------------------------------------------------------ машины

func _spawn(i: int, t: Transform3D, col: Color, player: bool) -> CarView:
	var c := SoftCar.new(specs[i], map)
	c.is_player = player
	map.cars.append(c)
	c.place(t)
	var v := CarView.new()
	map.add_child(v)
	v.setup(c, col, debris_root)
	v.glass_broken.connect(_on_glass)
	v.part_lost.connect(func(p: Vector3) -> void: _play3d("hit", p, 0.0))
	if not player:
		c.asleep = true
		v.tick()
	return v


func _remove(v: CarView) -> void:
	map.cars.erase(v.car)
	v.clear_debris()
	v.queue_free()


func _park_cars() -> void:
	for v in others:
		_remove(v)
	others.clear()
	for k in map.parked_spots.size():
		var s: Array = map.parked_spots[k]
		others.append(_spawn(s[0], s[1], COLORS[(k * 3 + 4) % COLORS.size()], false))


func _select(i: int) -> void:
	sel = posmod(i, specs.size())
	color = specs[sel].color
	_respawn(Transform3D(Basis(), SHOW + Vector3(0, 0.02, 0)))
	_refresh_menu()


func _respawn(t: Transform3D) -> void:
	if view:
		_remove(view)
	view = _spawn(sel, t, color, true)
	car = view.car
	cam_dir = -t.basis.z
	cam_pos = Vector3.ZERO


func _go(i: int) -> void:
	spawn_i = i
	var s: Dictionary = map.spawns[i]
	var t: Transform3D = s.t
	_respawn(Transform3D(t.basis, t.origin + Vector3(0, 0.03, 0)))
	running = false
	next_gate = 0 if s.has("course") else -1
	run_time = 0.0
	orbit = Vector2(0.0, 0.25)
	_place_gate()
	state = DRIVE
	get_tree().paused = false
	menu_ui.hide()
	pause_ui.hide()
	hud.show()
	_toast(s.name)


func _restart_all() -> void:
	map.reset_props()
	_park_cars()
	_go(spawn_i)


## Ремонт на месте: новая машина там же, на колёсах.
func _repair() -> void:
	var f := car.frame
	var fwd := -f.basis.z
	fwd.y = 0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var p := f.origin
	p.y = maxf(p.y, 0.0) + 0.35
	_respawn(Transform3D(Basis.looking_at(fwd), p))
	_toast("Машина починена")


# ------------------------------------------------------------------- физика

func _physics_process(delta: float) -> void:
	if state == PAUSE:
		return
	map.animate(delta)
	_input_car()
	map.step(delta)
	map.props_reaction(car)
	for v in others:
		if not v.car.asleep or v.car.wheel_lost.size() > 0:
			v.tick()
	view.tick()
	for v: CarView in [view] + others:
		if not v.car.asleep:
			_impacts(v)
	if car.broken:
		_repair()
	if state == DRIVE:
		_course(delta)
	crash_cd -= delta


func _input_car() -> void:
	if state != DRIVE:
		car.throttle = 0.0
		car.brake = 1.0
		car.steer_in = 0.0
		return
	var up: bool = _k(KEY_W, KEY_UP) or touch.get("gas", false)
	var dn: bool = _k(KEY_S, KEY_DOWN) or touch.get("brake", false)
	var f := 1.0 if up else 0.0
	var b := 1.0 if dn else 0.0
	var st := float(_k(KEY_D, KEY_RIGHT) or touch.get("right", false)) - float(_k(KEY_A, KEY_LEFT) or touch.get("left", false))
	if Input.get_connected_joypads().size() > 0:
		f = maxf(f, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT))
		b = maxf(b, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
		var jx := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
		if absf(jx) > 0.12:
			st = jx
	car.steer_in = st
	car.handbrake = 1.0 if Input.is_key_pressed(KEY_SPACE) or touch.get("hand", false) else 0.0
	# S тормозит, а на месте включает задний ход
	if car.gear > 0 and b > 0.1 and f < 0.1 and car.speed < 0.8:
		car.gear = -1
	elif car.gear < 0 and f > 0.1 and car.speed > -0.8:
		car.gear = 1
	if car.gear < 0:
		car.throttle = b
		car.brake = f
	else:
		car.throttle = f
		car.brake = b


func _k(a: Key, b: Key) -> bool:
	return Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b)


func _impacts(v: CarView) -> void:
	var c := v.car
	var a: float = c.tick_energy / c.spec.mass
	if a > 0.35 and crash_cd <= 0.0:
		crash_cd = 0.09
		_play3d("crash" if a > 3.0 else "hit", c.hit_pos, clampf(linear_to_db(a / 12.0), -20.0, 4.0))
		Fx.burst(debris_root, c.hit_pos, c.frame_vel, Color(1.0, 0.65, 0.2), clampi(int(a * 2.0), 4, 26), 0.03, true)
		if a > 3.0:
			Fx.burst(debris_root, c.hit_pos, c.frame_vel, Color(0.1, 0.1, 0.11), clampi(int(a), 4, 20), 0.07, false)
		if v == view:
			shake = maxf(shake, clampf(a * 0.03, 0.0, 0.5))
	elif c.scrape > 0.12 and Engine.get_physics_frames() % 3 == 0:
		Fx.burst(debris_root, c.hit_pos, c.frame_vel, Color(1.0, 0.7, 0.3), 3, 0.022, true)


func _on_glass(p: Vector3) -> void:
	_play3d("glass", p, -4.0)
	Fx.burst(debris_root, p, car.frame_vel, Color(0.7, 0.85, 0.88), 34, 0.03, false)


# ---------------------------------------------------------- отметки и время

func _make_gate() -> void:
	gate_node = Node3D.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.9, 1.0, 0.45)
	m.emission_enabled = true
	m.emission = Color(0.1, 0.8, 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for q: Array in [[-5.5, 2.0, 0.22, 4.0], [5.5, 2.0, 0.22, 4.0], [0.0, 4.0, 11.2, 0.22]]:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(q[2], q[3], 0.22)
		b.material = m
		mi.mesh = b
		mi.position = Vector3(q[0], q[1], 0)
		gate_node.add_child(mi)
	add_child(gate_node)
	gate_node.hide()


func _place_gate() -> void:
	gate_node.visible = next_gate >= 0
	if next_gate >= 0:
		var g: Dictionary = map.gates[next_gate]
		gate_node.transform = Transform3D(Basis(Vector3.UP, g.yaw), g.pos)


func _course(delta: float) -> void:
	if next_gate < 0:
		return
	if not running and car.frame.origin.z < 122.0:
		running = true
		run_time = 0.0
	if running:
		run_time += delta
	var q := gate_node.transform.affine_inverse() * car.frame.origin
	if absf(q.x) < 7.0 and absf(q.z) < 2.5:
		next_gate += 1
		_beep(1.0)
		if next_gate >= map.gates.size():
			next_gate = -1
			running = false
			var rec := best <= 0.0 or run_time < best
			if rec:
				best = run_time
				_save_best()
			_toast("ФИНИШ!  %s%s" % [_fmt(run_time), "  — РЕКОРД" if rec else ""], 6.0)
		_place_gate()


func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


func _load_best() -> void:
	var c := ConfigFile.new()
	if c.load("user://crash_drive.cfg") == OK:
		best = c.get_value("course", "best", 0.0)


func _save_best() -> void:
	var c := ConfigFile.new()
	c.set_value("course", "best", best)
	c.save("user://crash_drive.cfg")


# ------------------------------------------------------------ камера и кадр

func _process(delta: float) -> void:
	var real := delta / Engine.time_scale
	_camera(real)
	_update_hud(real)
	_update_audio()


func _camera(dt: float) -> void:
	var f := car.frame
	var s := car.spec
	var c := f * Vector3(0, 0.9, 0)
	if cam_pos != Vector3.ZERO and cam_pos.distance_to(c) > 25.0:
		cam_pos = Vector3.ZERO
	cam_pos = c if cam_pos == Vector3.ZERO else cam_pos.lerp(c, 1.0 - exp(-dt * 30.0))
	shake = move_toward(shake, 0.0, dt * 0.8)
	var jit := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * 0.25
	if state == MENU:
		orbit_t += dt * 0.35
		var d: float = s.L * 1.35
		cam.position = SHOW + Vector3(sin(orbit_t) * d, 1.7, cos(orbit_t) * d)
		cam.look_at(SHOW + Vector3(0, 0.55, 0))
		cam.h_offset = -0.9 if get_viewport().get_visible_rect().size.aspect() > 1.2 else 0.0
		return
	cam.h_offset = 0.0
	if cam_mode == 1:
		# с капота: положение берём у смятого кузова
		cam.global_transform = f * Transform3D(Basis(Vector3.RIGHT, -0.05), Vector3(0, CarSpecs.belt(s, s.glass[0]) + 0.28, -s.L * 0.5 + s.glass[0] - 0.15))
		cam.position += jit * 0.4
		cam.fov = 75
		return
	var v := car.frame_vel
	v.y = 0
	var want := -f.basis.z
	if v.length() > 4.0 and car.speed > 0.0:
		want = want.lerp(v.normalized(), 0.45)
	elif car.speed < -3.0:
		want = f.basis.z
	want.y = 0
	if want.length() > 0.1:
		cam_dir = cam_dir.slerp(want.normalized(), 1.0 - exp(-dt * 4.0)) if cam_dir.dot(want) > -0.99 * want.length() else want.normalized()
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and cam_mode == 0:
		orbit.x = lerp_angle(orbit.x, 0.0, 1.0 - exp(-dt * (2.0 if v.length() > 3.0 else 0.0)))
	var back := -cam_dir if cam_mode == 0 else Vector3.BACK
	back = back.rotated(Vector3.UP, orbit.x)
	var dist: float = (s.L * 0.95 + 1.9) * (1.0 if cam_mode == 0 else 1.25)
	var pos := cam_pos + (back * cos(orbit.y) + Vector3.UP * sin(orbit.y)) * dist + Vector3.UP * 0.35
	pos.y = maxf(pos.y, 0.35)
	cam.position = pos + jit
	cam.look_at(cam_pos + Vector3.UP * 0.35)
	cam.fov = lerpf(cam.fov, 62.0 + clampf(car.speed * 0.35, 0.0, 16.0), 1.0 - exp(-dt * 4.0))


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask != 0 and fingers.is_empty():
		orbit.x -= e.relative.x * 0.006
		orbit.y = clampf(orbit.y + e.relative.y * 0.005, -0.05, 1.4)
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var k: Key = e.physical_keycode
	if state == MENU:
		match k:
			KEY_LEFT, KEY_A: _select(sel - 1)
			KEY_RIGHT, KEY_D: _select(sel + 1)
			KEY_ENTER, KEY_SPACE: _go(0)
		return
	match k:
		KEY_ESCAPE: _pause(state != PAUSE)
		KEY_R: if state == DRIVE: _repair()
		KEY_BACKSPACE: if state == DRIVE: _restart_all()
		KEY_C: cam_mode = (cam_mode + 1) % 3
		KEY_T: _set_slow(not slow)
		KEY_F: _toggle_assist()
		_:
			if state == DRIVE and k >= KEY_1 and k < KEY_1 + map.spawns.size():
				_go(k - KEY_1)


func _toggle_assist() -> void:
	car.assists = not car.assists
	_toast("ABS и антибукс: " + ("вкл" if car.assists else "выкл"))


## Замедление: физика по-прежнему считает 480 шагов на игровую секунду,
## просто за один кадр их становится меньше — картинка остаётся плавной.
func _set_slow(on: bool) -> void:
	slow = on
	Engine.time_scale = 0.125 if on else 1.0
	Engine.physics_ticks_per_second = 480 if on else 60
	_toast("Замедление ×8" if on else "Обычная скорость")


func _pause(on: bool) -> void:
	state = PAUSE if on else DRIVE
	get_tree().paused = on
	pause_ui.visible = on
	hud.visible = not on


func _to_menu() -> void:
	get_tree().paused = false
	if slow:
		_set_slow(false)
	map.reset_props()
	_park_cars()
	state = MENU
	pause_ui.hide()
	hud.hide()
	menu_ui.show()
	next_gate = -1
	_place_gate()
	cam.fov = 50
	var c := color
	_select(sel)
	_paint(c)


# --------------------------------------------------------------- интерфейс

func _label(p: Node, text: String, size: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("outline_size", 5)
	p.add_child(l)
	return l


func _style(c: Color, r := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 9
	s.content_margin_bottom = 9
	return s


func _button(p: Node, text: String, f: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	var base := Color(0.86, 0.20, 0.10) if accent else Color(0.13, 0.14, 0.17, 0.88)
	b.add_theme_stylebox_override("normal", _style(base))
	b.add_theme_stylebox_override("hover", _style(base.lightened(0.14)))
	b.add_theme_stylebox_override("pressed", _style(base.darkened(0.2)))
	b.pressed.connect(f)
	p.add_child(b)
	return b


func _bar(p: Node, w: float, h: float, col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(w, h)
	b.show_percentage = false
	b.max_value = 1.0
	b.step = 0.001
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	bg.set_corner_radius_all(3)
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(3)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	p.add_child(b)
	return b


func _full(c: Control) -> Control:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(c)
	return c


func _make_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	menu_ui = _full(Control.new())
	hud = _full(Control.new())
	pause_ui = _full(Control.new())
	hud.hide()
	pause_ui.hide()
	# --- меню ---
	var pn := PanelContainer.new()
	pn.add_theme_stylebox_override("panel", _style(Color(0.07, 0.08, 0.10, 0.82), 10))
	pn.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	pn.offset_left = 28
	pn.offset_top = 28
	pn.offset_bottom = -28
	pn.offset_right = 428
	menu_ui.add_child(pn)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	pn.add_child(v)
	_label(v, "CRASH DRIVE", 40, Color(1.0, 0.42, 0.25))
	lb.kind = _label(v, "", 18, Color(0.7, 0.74, 0.8))
	var row := HBoxContainer.new()
	v.add_child(row)
	_button(row, "◀", func() -> void: _select(sel - 1))
	lb.name = _label(row, "", 30)
	lb.name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb.name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(row, "▶", func() -> void: _select(sel + 1))
	lb.info = _label(v, "", 17, Color(0.85, 0.87, 0.9))
	lb.info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.info.custom_minimum_size = Vector2(350, 48)
	var gr := GridContainer.new()
	gr.columns = 3
	gr.add_theme_constant_override("h_separation", 12)
	v.add_child(gr)
	for q: Array in [["power", "Мощность"], ["mass", "Масса"], ["grip", "Сцепление"], ["tough", "Прочность"]]:
		_label(gr, q[1], 16, Color(0.75, 0.78, 0.82))
		bars[q[0]] = _bar(gr, 130, 10, Color(1.0, 0.42, 0.25))
		bars[q[0]].size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lb[q[0]] = _label(gr, "", 16)
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 6)
	v.add_child(cr)
	for c: Color in COLORS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(38, 34)
		b.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, _style(c.lightened(0.15) if st == "hover" else c, 5))
		b.pressed.connect(_paint.bind(c))
		cr.add_child(b)
	_button(v, "ПОЕХАЛИ — полоса препятствий", _go.bind(0), true)
	_label(v, "или сразу на площадку:", 15, Color(0.7, 0.74, 0.8))
	var g2 := GridContainer.new()
	g2.columns = 2
	v.add_child(g2)
	for i in range(1, map.spawns.size()):
		var b := _button(g2, map.spawns[i].name, _go.bind(i))
		b.add_theme_font_size_override("font_size", 15)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# --- приборы ---
	var br := VBoxContainer.new()
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	br.grow_vertical = Control.GROW_DIRECTION_BEGIN
	br.offset_right = -28
	br.offset_bottom = -24
	br.offset_left = -28
	br.offset_top = -24
	hud.add_child(br)
	lb.speed = _label(br, "0", 64)
	lb.speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lb.gear = _label(br, "", 20, Color(0.85, 0.87, 0.9))
	lb.gear.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bars.rpm = _bar(br, 240, 9, Color(1.0, 0.42, 0.25))
	var tl := VBoxContainer.new()
	tl.position = Vector2(28, 22)
	hud.add_child(tl)
	lb.time = _label(tl, "", 30)
	lb.gate = _label(tl, "", 17, Color(0.85, 0.87, 0.9))
	lb.dmg = _label(tl, "", 17, Color(0.85, 0.87, 0.9))
	bars.dmg = _bar(tl, 220, 9, Color(0.95, 0.25, 0.15))
	lb.g = _label(tl, "", 17, Color(0.85, 0.87, 0.9))
	lb.toast = _label(hud, "", 34)
	lb.toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	lb.toast.offset_top = 90
	lb.toast.offset_bottom = 140
	lb.toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if DisplayServer.is_touchscreen_available() or "--touch" in OS.get_cmdline_user_args():
		_touch_ui()
	else:
		var hl := _label(hud, "WASD — ехать   Пробел — ручник   R — починить   T — замедление   C — камера   1–%d — площадки   Esc — пауза" % map.spawns.size(), 15, Color(0.85, 0.87, 0.9))
		hl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		hl.offset_left = 28
		hl.offset_top = -44
	# --- пауза ---
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_ui.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_ui.add_child(cc)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 10)
	pv.custom_minimum_size.x = 380
	cc.add_child(pv)
	_label(pv, "ПАУЗА", 38)
	_button(pv, "Продолжить", func() -> void: _pause(false), true)
	_button(pv, "Начать площадку заново", _restart_all)
	_button(pv, "Выбрать другую машину", _to_menu)
	for i in map.spawns.size():
		_button(pv, "%d. %s" % [i + 1, map.spawns[i].name], _go.bind(i)).add_theme_font_size_override("font_size", 16)


func _touch_ui() -> void:
	for q: Array in [["left", "◀", 0, 28, 110], ["right", "▶", 0, 152, 110], ["gas", "ГАЗ", 1, -140, 110], ["brake", "СТОП", 1, -264, 110], ["hand", "РУЧ", 1, -388, 90]]:
		var b := Panel.new()
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_theme_stylebox_override("panel", _style(Color(0.13, 0.14, 0.17, 0.62), 14))
		hud.add_child(b)
		b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if q[2] == 1 else Control.PRESET_BOTTOM_LEFT)
		b.offset_left = q[3]
		b.offset_right = q[3] + 112
		b.offset_bottom = -170 if q[2] == 1 else -30
		b.offset_top = b.offset_bottom - q[4]
		var l := _label(b, q[1], 26)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pedals[q[0]] = b
	var r := HBoxContainer.new()
	r.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	r.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	r.offset_left = -20
	r.offset_right = -20
	r.offset_top = 20
	hud.add_child(r)
	_button(r, "Ремонт", _repair)
	_button(r, "×8", func() -> void: _set_slow(not slow))
	_button(r, "Камера", func() -> void: cam_mode = (cam_mode + 1) % 3)
	_button(r, "II", func() -> void: _pause(true))


## Педали и руль: обычные кнопки не понимают несколько пальцев сразу,
## поэтому следим за каждым касанием сами.
func _input(e: InputEvent) -> void:
	if pedals.is_empty() or not (e is InputEventScreenTouch or e is InputEventScreenDrag):
		return
	var on := ""
	if state == DRIVE and not (e is InputEventScreenTouch and not e.pressed):
		for k: String in pedals:
			if pedals[k].get_global_rect().grow(8.0).has_point(e.position):
				on = k
	var was: String = fingers.get(e.index, "")
	if e is InputEventScreenTouch and not e.pressed:
		fingers.erase(e.index)
	elif on != "" or was != "":
		fingers[e.index] = on if on != "" else was
	touch.clear()
	for f: int in fingers:
		touch[fingers[f]] = true
	for k: String in pedals:
		pedals[k].modulate = Color(1.0, 0.55, 0.4) if touch.has(k) else Color.WHITE
	if on != "" or was != "":
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# кнопка «Назад» на Android
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == MENU:
			get_tree().quit()
		else:
			_pause(state != PAUSE)


func _paint(c: Color) -> void:
	color = c
	view.body_mat.set_shader_parameter("paint", c)


func _refresh_menu() -> void:
	var s := specs[sel]
	lb.kind.text = "%s  •  %s привод  •  %d из %d" % [s.kind, {"fwd": "передний", "rwd": "задний", "awd": "полный"}[s.drive], sel + 1, specs.size()]
	lb.name.text = s.name
	lb.info.text = s.info
	var hp := _power(s)
	bars.power.value = hp / 450.0
	lb.power.text = "%d л.с." % int(hp)
	bars.mass.value = s.mass / 2400.0
	lb.mass.text = "%d кг" % int(s.mass)
	bars.grip.value = s.mu / 1.25
	lb.grip.text = "%.2f g" % s.mu
	bars.tough.value = s.stiff * s.mass / 2900.0
	lb.tough.text = "%d %%" % int(s.stiff * s.mass / 28.0)


func _power(s: Dictionary) -> float:
	var m := 0.0
	for i in 40:
		var u := (i + 1) / 40.0
		m = maxf(m, s.torque * clampf(0.55 + 1.35 * u - 1.05 * u * u, 0, 1) * u * s.redline / 9549.0 * 1.36)
	return m


func _toast(t: String, sec := 2.2) -> void:
	lb.toast.text = t
	toast_t = sec


func _update_hud(dt: float) -> void:
	toast_t -= dt
	lb.toast.modulate.a = clampf(toast_t * 2.0, 0.0, 1.0)
	if state != DRIVE:
		return
	lb.speed.text = "%d" % int(absf(car.speed) * 3.6 + 0.3)
	lb.gear.text = "км/ч   передача %s" % ("R" if car.gear < 0 else str(car.gear))
	bars.rpm.value = car.rpm / car.spec.redline
	var dmg: float = 1.0 - exp(-car.damage_energy / (car.spec.mass * 130.0))
	bars.dmg.value = dmg
	lb.dmg.text = "Повреждения %d %%   мотор %d %%" % [int(dmg * 100.0), int(car.engine_health * 100.0)]
	lb.g.text = "Перегрузка %.1f g   пик %.0f g" % [car.g_now, car.g_peak]
	if next_gate >= 0:
		lb.time.text = _fmt(run_time)
		lb.gate.text = "Отметка %d из %d%s" % [next_gate + 1, map.gates.size(), "   рекорд " + _fmt(best) if best > 0 else ""]
	else:
		lb.time.text = map.spawns[spawn_i].name
		lb.gate.text = ""


# -------------------------------------------------------------------- звук

func _make_audio() -> void:
	for q: Array in [["engine", Fx.engine_sound()], ["skid", Fx.noise_loop(1.0, 0.7, 720.0)], ["wind", Fx.noise_loop(1.5, 0.07, 0.0)]]:
		var p := AudioStreamPlayer.new()
		p.stream = q[1]
		p.volume_db = -60
		add_child(p)
		p.play()
		snd[q[0]] = p
	snd.crash = Fx.crash_sound(true)
	snd.hit = Fx.crash_sound(false)
	snd.glass = Fx.glass_sound()
	var bp := AudioStreamPlayer.new()
	bp.stream = Fx.wav(0.18, false, func(t: float) -> float: return sin(TAU * 880.0 * t) * exp(-t * 16.0) * 0.4)
	add_child(bp)
	snd.beep = bp
	for i in 4:
		var s := CPUParticles3D.new()
		s.emitting = false
		s.amount = 24
		s.lifetime = 1.1
		s.local_coords = false
		s.direction = Vector3.UP
		s.spread = 40.0
		s.initial_velocity_min = 0.3
		s.initial_velocity_max = 1.0
		s.gravity = Vector3(0, 0.4, 0)
		s.scale_amount_min = 0.4
		s.scale_amount_max = 1.1
		s.color = Color(0.85, 0.85, 0.86, 0.28)
		s.color_ramp = Fx.fade()
		s.mesh = Fx.puff_mesh()
		map.add_child(s)
		skid.append(s)


func _beep(p: float) -> void:
	snd.beep.pitch_scale = p
	snd.beep.play()


func _play3d(nm: String, pos: Vector3, db: float) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = snd[nm]
	p.volume_db = db + 4.0
	p.unit_size = 14.0
	p.pitch_scale = randf_range(0.85, 1.12) * (0.55 if slow else 1.0)
	debris_root.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func _update_audio() -> void:
	var on := state == DRIVE
	var sl := 0.0
	for i in 4:
		var w := car.wheels[i]
		var s := w.slip * (w.load / 4000.0) if w.grounded and w.attached else 0.0
		if absf(car.speed) < 1.5 and absf(w.omega) < 4.0:
			s = 0.0
		sl = maxf(sl, s)
		skid[i].emitting = on and s > 0.22
		if skid[i].emitting:
			skid[i].global_position = w.contact
	var ts := 0.6 if slow else 1.0
	snd.engine.pitch_scale = maxf(0.2, car.rpm / 1700.0 * ts)
	snd.engine.volume_db = (lerpf(-19.0, -8.0, car.throttle) if car.engine_health > 0.02 else -60.0) if on else -60.0
	snd.skid.volume_db = clampf(linear_to_db(clampf(sl - 0.12, 0.0001, 0.5)) - 6.0, -60.0, -10.0) if on else -60.0
	snd.skid.pitch_scale = clampf(0.8 + sl * 0.3, 0.7, 1.3) * ts
	snd.wind.volume_db = clampf(linear_to_db(clampf(absf(car.speed) / 60.0, 0.0001, 1.0)) - 8.0, -60.0, -8.0) if on else -60.0
