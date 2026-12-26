class_name Player
extends CharacterBody3D
# Ходьба, осмотр, фонарик. Тач: левая половина — идти, правая — смотреть. ПК: WASD + мышь, F — фонарь, E — действие.

const SPEED := 1.75
const PILLOW := Vector3(-0.66, 1.62, -3.40)
const EYE := 1.60
const SIT := Vector3(0.05, 1.95, -3.00)     # глаза, когда сидим на краю кровати
const STAND := Vector2(0.05, -2.56)         # где стоим перед кроватью
const SENS := 0.0042
const MOUSE := 0.0022

var hud: Hud
var head: Node3D
var cam: Camera3D
var torch: SpotLight3D
var bounce: OmniLight3D
var beam: MeshInstance3D      # видимый луч в тумане
var beam_on := true
var ray: RayCast3D
var steps: AudioStreamPlayer
var click: AudioStreamPlayer
var snd := {"wood": [], "grass": []}
var yaw := 0.0
var pitch := 0.0
var yaw_s := 0.0
var pitch_s := 0.0
var bob := 0.0
var amp := 0.0
var last_half := 0
var head_y := 0.0           # высота глаз без наклона
var run_k := 0.0            # 1 — бежит
var t := 0.0
var on := false
var has_torch := false      # фонарь появляется по сюжету
var speed_k := 1.0
var frozen := false         # сюжет держит игрока на месте
var lying := false          # лежит в кровати
var lie_k := 0.0
var bed_k := 0.0            # 0 — стоит, 1 — сидит на краю кровати, 2 — лежит
var bend := 0.0             # наклон корпуса вперёд, радианы
var squat := 0.0            # приседание, метры
var bend_all := 0.0         # итоговый наклон (для тела)
var bend_off := Vector3.ZERO
var shake := 0.0            # тряска камеры от удара
var auto := false           # сюжет ведёт игрока шагами к точке
var auto_to := Vector2.ZERO
var auto_v := 1.0
signal act                  # нажата кнопка действия
signal pause                # Esc или кнопка паузы
var active := false         # в меню игрок ничего не слышит
var last_step := -1
var body: Body               # видимое тело
var stride := 0.75          # длина шага
var move_id := -1
var look_id := -1
var origin := Vector2.ZERO
var stick := Vector2.ZERO


func _ready() -> void:
	var cs := CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.24
	c.height = 1.55      # ниже роста: в бане проёмы 1,68 м
	cs.shape = c
	cs.position.y = 0.785
	add_child(cs)
	collision_mask = 3
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50)
	head = Node3D.new()
	head.position.y = EYE
	head.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(head)
	head.top_level = true
	cam = Camera3D.new()
	cam.fov = 68.0
	cam.near = 0.06
	cam.far = 140.0
	head.add_child(cam)
	cam.current = true
	torch = SpotLight3D.new()
	torch.top_level = true
	torch.light_color = Color(1.0, 0.86, 0.66)
	torch.light_energy = 22.0
	torch.spot_range = 24.0
	torch.spot_angle = 39.0
	torch.spot_attenuation = 0.65
	torch.spot_angle_attenuation = 0.35
	torch.light_specular = 0.7
	torch.light_projector = load("res://textures/cookie.png")
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		torch.light_energy = 8.0                 # там нет узора пятна — светим слабее и мягче
		torch.spot_angle_attenuation = 1.8
	torch.shadow_enabled = true
	torch.shadow_bias = 0.03
	torch.shadow_normal_bias = 1.0
	torch.shadow_blur = 1.4
	add_child(torch)
	torch.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# отражённый свет от пятна фонаря
	bounce = OmniLight3D.new()
	bounce.top_level = true
	bounce.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	bounce.light_color = Color(1.0, 0.80, 0.58)
	bounce.light_specular = 0.0
	bounce.omni_range = 4.2
	bounce.omni_attenuation = 1.0
	bounce.light_energy = 0.0
	add_child(bounce)
	_beam()
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -14)
	cam.add_child(ray)
	ray.add_exception(self)
	_dust()
	steps = AudioStreamPlayer.new()
	steps.volume_db = -9.0
	add_child(steps)
	click = AudioStreamPlayer.new()
	click.stream = load("res://sounds/click.ogg")
	click.volume_db = -12.0
	add_child(click)
	for i in 8:
		snd.wood.append(load("res://sounds/step_wood%d.ogg" % (i + 1)))
		snd.grass.append(load("res://sounds/step_grass%d.ogg" % (i + 1)))
	head.global_position = global_position + Vector3(0, EYE, 0)
	torch.visible = false
	bounce.visible = false


# меню закрыто — мышь снова крутит головой
func activate(on: bool) -> void:
	active = on
	stick = Vector2.ZERO
	move_id = -1
	look_id = -1
	hud.stick_hide()
	hud.playing(on)
	if on and not DisplayServer.is_touchscreen_available() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _beam() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in [1.1, 2.4, 4.6, 8.0]:
		var r: float = z * 0.62
		for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			st.set_uv(Vector2(q[0], q[1]))
			st.add_vertex(Vector3((q[0] * 2 - 1) * r, (q[1] * 2 - 1) * r, -z))
	beam = MeshInstance3D.new()
	beam.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/beam.gdshader")
	m.set_shader_parameter("n", load("res://textures/grime.png"))
	beam.material_override = m
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torch.add_child(beam)


func _dust() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/dust.gdshader")
	q.material = m
	mm.mesh = q
	mm.instance_count = 420
	for i in 420:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(randf() * 7, randf() * 4, randf() * 7)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.top_level = true
	mi.custom_aabb = AABB(Vector3(-200, -200, -200), Vector3(400, 400, 400))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func toggle() -> void:
	if not has_torch:
		return
	click.play()
	if body:
		body.press = 1.0
	set_torch(not on)


func set_torch(v: bool) -> void:
	on = v
	torch.visible = on
	bounce.visible = on
	hud.torch_state(on, has_torch)


func try_act() -> void:
	if hud.act_btn.visible:
		act.emit()


# Видит ли игрок точку: она у центра взгляда (cone — косинус угла) и не закрыта стенами
func sees(p: Vector3, cone := 0.9) -> bool:
	var d := p - cam.global_position
	if d.normalized().dot(-cam.global_basis.z) < cone:
		return false
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, p)
	q.exclude = [get_rid()]
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _unhandled_input(e: InputEvent) -> void:
	if not active:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if hud.menu_btn.visible and hud.menu_btn.get_global_rect().grow(16).has_point(e.position):
				pause.emit()
			elif hud.act_btn.visible and hud.act_btn.get_global_rect().grow(14).has_point(e.position):
				try_act()
			elif hud.btn.visible and hud.btn.get_global_rect().grow(16).has_point(e.position):
				toggle()      # напрямую: работает и вторым пальцем на ходу
			elif e.position.x < get_viewport().get_visible_rect().size.x * 0.45 and move_id < 0:
				move_id = e.index
				origin = e.position
				stick = Vector2.ZERO
				hud.stick_show(origin, stick)
			elif look_id < 0:
				look_id = e.index
		elif e.index == move_id:
			move_id = -1
			stick = Vector2.ZERO
			hud.stick_hide()
		elif e.index == look_id:
			look_id = -1
	elif e is InputEventScreenDrag:
		if e.index == move_id:
			stick = ((e.position - origin) / 85.0).limit_length(1.0)
			hud.stick_show(origin, stick)
		elif e.index == look_id:
			_look(e.relative * SENS * Save.sens)
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(e.relative * MOUSE * Save.sens)
	elif e is InputEventMouseButton and e.pressed and not DisplayServer.is_touchscreen_available():
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and e.button_index == MOUSE_BUTTON_LEFT:
			try_act()
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and e.button_index == MOUSE_BUTTON_RIGHT:
			toggle()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_F:
			toggle()
		elif e.physical_keycode == KEY_E:
			try_act()
		elif e.physical_keycode == KEY_ESCAPE:
			pause.emit()


func _look(d: Vector2) -> void:
	yaw -= d.x
	pitch = clampf(pitch - d.y, -1.35, 1.35)
	if bed_k > 0.5 and bed_k < 1.5:
		yaw = PI + clampf(wrapf(yaw - PI, -PI, PI), -1.3, 1.3)
		pitch = clampf(pitch, -0.9, 0.7)
	if lying:      # лёжа голову далеко не повернёшь
		yaw = clampf(yaw, -PI * 0.5 - 1.35, -PI * 0.5 + 1.35)
		pitch = clampf(pitch, -0.45, 1.1)


func on_wood() -> bool:
	var p := Vector2(global_position.x, global_position.z)
	return World.HOUSE.grow(0.2).has_point(p) or World.BANYA.grow(0.2).has_point(p) or Rect2(-4.5, 4, 2.3, 2.7).has_point(p) or World.NURA.grow(0.2).has_point(p) or Rect2(0.5, 27, 2, 2).has_point(p) or World.hut_in(p, 0.2, true) in [0, 1, 2]


func _physics_process(dt: float) -> void:
	var v := stick
	if Input.is_physical_key_pressed(KEY_W): v.y -= 1
	if Input.is_physical_key_pressed(KEY_S): v.y += 1
	if Input.is_physical_key_pressed(KEY_A): v.x -= 1
	if Input.is_physical_key_pressed(KEY_D): v.x += 1
	v = Vector2.ZERO if frozen or lying or bed_k > 0.0 else v.limit_length(1.0)
	var d := Basis(Vector3.UP, yaw) * Vector3(v.x, 0, v.y) * SPEED * speed_k
	if auto:
		var q := auto_to - Vector2(global_position.x, global_position.z)
		q = q.normalized() * minf(auto_v, q.length() * 5.0)
		d = Vector3(q.x, 0, q.y)
	velocity.x = move_toward(velocity.x, d.x, dt * 9.0)
	velocity.z = move_toward(velocity.z, d.z, dt * 9.0)
	velocity.y = -0.5 if is_on_floor() else velocity.y - 9.8 * dt
	move_and_slide()


func _process(dt: float) -> void:
	if hud == null:
		return
	t += dt
	# голова движется с лёгкой инерцией, как ручная камера
	var k := 1.0 - exp(-dt * 18.0)
	yaw_s = lerp_angle(yaw_s, yaw, k)
	pitch_s = lerpf(pitch_s, pitch, k)
	var sp := Vector2(velocity.x, velocity.z).length()
	amp = lerpf(amp, clampf(sp / SPEED, 0, 1.45), 1.0 - exp(-dt * 7.0))
	var run := clampf((sp - 1.9) / 0.7, 0.0, 1.0)
	stride = lerpf(0.48, 0.80, clampf(sp / SPEED, 0, 1)) + 0.30 * run
	bob += dt * PI * sp / stride * float(sp > 0.15)
	var half := int(floor((bob + PI * 0.5) / PI))
	if half != last_half and sp > 0.3:
		last_half = half
		_step()
	var by := -absf(sin(bob)) * 0.034 * amp + sin(t * 1.35) * 0.0035
	var bx := cos(bob) * 0.017 * amp
	var base := get_global_transform_interpolated().origin
	var y := base.y + EYE if lie_k > 0.0 else lerpf(head_y, base.y + EYE, 1.0 - exp(-dt * 12.0))   # сглаживаем ступени
	if absf(y - base.y - EYE) > 0.6:
		y = base.y + EYE
	head_y = y
	lie_k = clampf(bed_k - 1.0, 0.0, 1.0)
	var lk := smoothstep(0.0, 1.0, lie_k)
	var sk := smoothstep(0.0, 1.0, clampf(bed_k, 0.0, 1.0))
	run_k = lerpf(run_k, run, 1.0 - exp(-dt * 5.0))
	# наклон вперёд: голова уходит вперёд и вниз; вставая и садясь, человек наклоняется сам
	bend_all = bend + 0.13 * run_k + 0.70 * sin(PI * clampf(bed_k, 0.0, 1.0))
	bend_off = Basis(Vector3.UP, yaw_s if bed_k <= 0.0 else PI) * Vector3(0, 0, -1) * sin(bend_all) * 0.66 - Vector3(0, (1.0 - cos(bend_all)) * 0.66, 0)
	var stand := Vector3(base.x, y - squat, base.z)
	head.global_position = stand.lerp(SIT, sk).lerp(PILLOW, lk) + bend_off + Vector3(0, 0.10 * sin(PI * lk), 0)
	shake = maxf(shake - dt * 1.8, 0.0)
	head.global_rotation = Vector3(0, yaw_s, 0)
	var jx := Vector3(sin(t * 61.0), sin(t * 73.0 + 1.0), sin(t * 53.0 + 2.0)) * shake * shake
	cam.position = Vector3(bx, by, 0) + jx * 0.05
	cam.rotation = jx * 0.05 + Vector3(pitch_s + sin(t * 0.7) * 0.0025, sin(t * 0.53) * 0.003, -bx * 0.22 + lk * 0.16)
	# фонарь отстаёт от взгляда — ощущение руки
	var q0 := torch.global_basis.get_rotation_quaternion()
	var q1 := (cam.global_basis * Basis.from_euler(Vector3(0.018 + sin(t * 1.1) * 0.006 + by * 0.5, 0.030 + sin(t * 0.8) * 0.007 + bx * 0.8, 0))).get_rotation_quaternion()
	torch.global_basis = Basis(q0.slerp(q1, 1.0 - exp(-dt * 9.0)))
	if body:
		body.update(dt, lk)
		torch.global_position = body.lens
	beam.visible = on and beam_on
	if on and ray.is_colliding():
		var h := ray.get_collision_point()
		var dist := h.distance_to(cam.global_position)
		bounce.global_position = bounce.global_position.lerp(h + ray.get_collision_normal() * 0.55, 1.0 - exp(-dt * 14.0))
		bounce.light_energy = 1.1 * smoothstep(12.0, 1.0, dist)
	else:
		bounce.light_energy = 0.0


func place(p: Vector3, y: float) -> void:
	global_position = p
	velocity = Vector3.ZERO
	yaw = y; yaw_s = y; pitch = 0.0; pitch_s = 0.0
	reset_physics_interpolation()
	head.global_position = p + Vector3(0, EYE, 0)
	head_y = p.y + EYE
	if body:
		body.snap()


func _step() -> void:
	var a: Array = snd.wood if on_wood() else snd.grass
	var i := randi() % a.size()
	if i == last_step:
		i = (i + 1) % a.size()
	last_step = i
	steps.stream = a[i]
	steps.pitch_scale = randf_range(0.92, 1.07)
	steps.volume_db = randf_range(-10.0, -7.0) - (0.0 if on_wood() else 4.0)
	steps.play()
