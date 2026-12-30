extends Node3D
# Лыжный симулятор: сборка сцены, камера, правила заезда.

const Terrain := preload("res://scripts/terrain.gd")
const Skier := preload("res://scripts/skier.gd")
const Course := preload("res://scripts/course.gd")
const Tracks := preload("res://scripts/tracks.gd")
const Audio := preload("res://scripts/audio.gd")
const Hud := preload("res://scripts/hud.gd")
const SAVE := "user://ski_records.cfg"
const PENALTY := 2.0

var terrain: Node3D
var skier: Node3D
var course: Node3D
var tracks: Node3D
var audio: Node
var hud: CanvasLayer
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var dust: Array = []
var grains: Array = []
var snowfall: GPUParticles3D

var state := "load"          # load, menu, count, run, finish
var race := true
var run_time := 0.0
var penalties := 0
var passed := 0
var countdown := 0.0
var best := 0.0
var cam_mode := 0
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
var cam_dir := Vector3.FORWARD
var cam_roll := 0.0
var shake := 0.0
var prev_pos := Vector3.ZERO
var finish_t := 0.0
var menu_t := 0.0
var safe_s := 0.0
var auto_pilot := false
var lite := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	lite = OS.has_feature("mobile") or OS.has_feature("web")
	hud = Hud.new()
	add_child(hud)
	_build_environment()
	cam = Camera3D.new()
	cam.far = 14000.0
	cam.near = 0.08
	cam.fov = 68.0
	add_child(cam)
	await get_tree().process_frame
	await get_tree().process_frame

	terrain = Terrain.new()
	terrain.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(terrain)
	terrain.progress.connect(func(t: String, v: float) -> void:
		hud.load_label.text = t
		hud.load_bar.value = v)
	await terrain.build(lite)
	course = Course.new()
	course.process_mode = Node.PROCESS_MODE_PAUSABLE
	course.terrain = terrain
	add_child(course)
	course.build()
	tracks = Tracks.new()
	tracks.terrain = terrain
	add_child(tracks)
	skier = Skier.new()
	skier.process_mode = Node.PROCESS_MODE_PAUSABLE
	skier.terrain = terrain
	add_child(skier)
	skier.build_body()
	skier.crash_started.connect(_on_crash)
	skier.landed.connect(_on_landed)
	hud.load_label.text = "Звук…"
	hud.load_bar.value = 0.95
	await get_tree().process_frame
	audio = Audio.new()
	add_child(audio)
	audio.build()
	_build_particles()

	hud.start_race.connect(func() -> void: _start(true))
	hud.start_free.connect(func() -> void: _start(false))
	hud.weather_changed.connect(set_weather)
	hud.quality_changed.connect(set_quality)
	hud.resume.connect(func() -> void:
		if state == "finish":
			_start(race)
		else:
			_pause(false))
	hud.to_menu.connect(_menu)
	hud.pause_pressed.connect(func() -> void: _pause(true))
	var cfg := ConfigFile.new()
	var q := 0 if lite else 2
	if cfg.load(SAVE) == OK:
		best = cfg.get_value("slalom", "best", 0.0)
		q = cfg.get_value("options", "quality", q)
	hud.set_quality(clampi(q, 0, 2))
	_apply_quality(clampi(q, 0, 2))
	set_weather(0)
	_menu()


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("slalom", "best", best)
	cfg.set_value("options", "quality", hud.quality)
	cfg.save(SAVE)


# ---------- Свет, небо, погода ----------

func _build_environment() -> void:
	env = Environment.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var fn := FastNoiseLite.new()
	fn.frequency = 0.008
	fn.fractal_octaves = 5
	var img := fn.get_seamless_image(512, 512)
	img.generate_mipmaps()
	sky_mat.set_shader_parameter("noise", ImageTexture.create_from_image(img))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL if not lite else Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.3
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.045
	sun.directional_shadow_split_2 = 0.13
	sun.directional_shadow_split_3 = 0.38
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.light_angular_distance = 0.5
	add_child(sun)


func set_weather(i: int) -> void:
	var w: Dictionary = [
		{"rot": Vector2(-27, 128), "col": Color(1.0, 0.94, 0.85), "e": 1.45, "zen": Color(0.08, 0.23, 0.56), "hor": Color(0.58, 0.74, 0.90), "tint": Color(1.0, 0.92, 0.78), "cloud": 0.44, "sky": 0.95, "amb": 0.62, "fog": Color(0.62, 0.74, 0.88), "fd": 0.00011, "snow": false, "exp": 0.90},
		{"rot": Vector2(-8.5, 152), "col": Color(1.0, 0.60, 0.32), "e": 1.75, "zen": Color(0.12, 0.17, 0.40), "hor": Color(0.93, 0.56, 0.38), "tint": Color(1.0, 0.55, 0.25), "cloud": 0.50, "sky": 0.75, "amb": 0.62, "fog": Color(0.78, 0.53, 0.46), "fd": 0.00016, "snow": false, "exp": 0.92},
		{"rot": Vector2(-38, 120), "col": Color(0.86, 0.91, 1.0), "e": 0.42, "zen": Color(0.50, 0.57, 0.66), "hor": Color(0.70, 0.75, 0.80), "tint": Color(0.85, 0.88, 0.92), "cloud": 0.9, "sky": 0.80, "amb": 0.85, "fog": Color(0.68, 0.73, 0.79), "fd": 0.0040, "snow": true, "exp": 0.86},
	][i]
	sun.rotation_degrees = Vector3(w.rot.x, w.rot.y, 0)
	sun.light_color = w.col
	sun.light_energy = w.e
	sky_mat.set_shader_parameter("zenith", w.zen)
	sky_mat.set_shader_parameter("horizon", w.hor)
	sky_mat.set_shader_parameter("sun_tint", w.tint)
	sky_mat.set_shader_parameter("cloud_cover", w.cloud)
	sky_mat.set_shader_parameter("energy", w.sky)
	env.ambient_light_energy = w.amb
	env.fog_light_color = w.fog
	env.fog_density = w.fd
	env.fog_sun_scatter = 0.12 if i < 2 else 0.0
	env.fog_sky_affect = 0.0 if i < 2 else 0.85
	# В режиме Compatibility (браузер) снег ярче — компенсируем экспозицией
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	env.tonemap_exposure = w.exp * (0.78 if compat else 1.0)
	if snowfall:
		snowfall.visible = w.snow
		snowfall.emitting = w.snow
	if terrain:
		terrain.snow_mat.set_shader_parameter("sun_dir", sun.global_basis.z)
		terrain.snow_mat.set_shader_parameter("sparkle_strength", 1.0 if i < 2 else 0.0)


func set_quality(i: int) -> void:
	_apply_quality(i)
	_save()


func _apply_quality(i: int) -> void:
	var vp := get_viewport()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][i]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if i == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_scale = [0.75, 1.0, 1.0][i]
	env.ssao_enabled = i == 2
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.6
	sun.directional_shadow_max_distance = [110.0, 200.0, 340.0][i]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if i == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS


# ---------- Частицы снега ----------

func _puff_texture() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.frequency = 0.045
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 1.4) * clampf(0.65 + n.get_noise_2d(x, y) * 0.9, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _flake_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.55, Color(1, 1, 1, 0.9))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 32
	t.height = 32
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


func _emitter(amount: int, life: float, size: float, grav: float, tex: Texture2D, alpha: float, grow: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.fixed_fps = 60
	p.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(0.07, 0.02, 0.75)
	m.gravity = Vector3(0, -grav, 0)
	m.spread = 15.0
	m.damping_min = 0.6
	m.damping_max = 2.0
	m.scale_min = 0.5
	m.scale_max = 1.4
	m.angle_min = -180.0
	m.angle_max = 180.0
	var cv := Curve.new()
	cv.max_value = maxf(grow, 1.0)
	cv.add_point(Vector2(0, 0.5))
	cv.add_point(Vector2(1, grow))
	var ct := CurveTexture.new()
	ct.curve = cv
	m.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, alpha))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var qm := StandardMaterial3D.new()
	qm.albedo_texture = tex
	qm.albedo_color = Color(0.80, 0.87, 0.97)
	qm.vertex_color_use_as_albedo = true
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.billboard_keep_scale = true
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	qm.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	qm.roughness = 1.0
	qm.metallic_specular = 0.0
	q.material = qm
	p.draw_pass_1 = q
	p.amount_ratio = 0.0
	add_child(p)
	return p


func _build_particles() -> void:
	var tex := _puff_texture()
	for i in 2:
		dust.append(_emitter(200 if lite else 650, 1.0, 0.50, 1.6, tex, 0.42, 3.4))
		grains.append(_emitter(250 if lite else 800, 0.8, 0.055, 9.0, tex, 0.95, 1.0))
	snowfall = _emitter(1500 if lite else 5000, 1.8, 0.065, 0.0, tex, 0.95, 1.0)
	snowfall.amount_ratio = 1.0
	var fm: StandardMaterial3D = (snowfall.draw_pass_1 as QuadMesh).material
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 1.0, 1.0)
	fm.albedo_texture = _flake_texture()
	snowfall.preprocess = 1.5
	var m: ParticleProcessMaterial = snowfall.process_material
	m.emission_box_extents = Vector3(17, 9, 17)
	m.direction = Vector3(0.5, -1, 0.1)
	m.initial_velocity_min = 1.0
	m.initial_velocity_max = 2.0
	m.damping_min = 0.0
	m.damping_max = 0.0
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.6
	snowfall.visibility_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))
	snowfall.visible = false


func _update_particles() -> void:
	var v: float = skier.speed()
	var on: bool = not skier.airborne and not skier.crashed and v > 1.5 and state != "load"
	var r: Vector3 = skier.forward().cross(skier.normal).normalized()
	var side := signf(-skier._side_acc)
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		var tf: Transform3D = skier.ski_tf[i]
		var k := clampf(skier.spray / 75.0, 0.0, 1.0)
		# Нагруженная внешняя лыжа поднимает больше снега
		k *= clampf(0.65 + sd * side * 0.35, 0.3, 1.0)
		for p: GPUParticles3D in [dust[i], grains[i]]:
			p.global_transform = tf
			p.amount_ratio = clampf(k, 0.0, 1.0) if on else 0.0
			var m: ParticleProcessMaterial = p.process_material
			var out: Vector3 = skier.vel * 0.58 + r * side * (1.0 + v * 0.13) * clampf(absf(skier._side_acc) / 5.0, 0.1, 1.0) + skier.normal * (1.0 + k * 3.6)
			# Направление задаётся в системе координат излучателя
			m.direction = (tf.basis.inverse() * out).normalized()
			m.initial_velocity_min = out.length() * 0.55
			m.initial_velocity_max = out.length() * 1.1
	if skier.crashed and skier.crash_t < 2.5 and skier.speed() > 1.5:
		dust[0].global_position = skier.pos
		dust[0].amount_ratio = 0.8
		grains[0].global_position = skier.pos
		grains[0].amount_ratio = 0.9
	if snowfall.visible:
		snowfall.global_position = cam.global_position + Vector3(0, 3, 0) + skier.vel * 0.9


# ---------- Ход игры ----------

func _menu() -> void:
	get_tree().paused = false
	state = "menu"
	menu_t = 0.0
	auto_pilot = true
	course.reset_gates(true)
	tracks.clear()
	skier.reset_to(terrain.center_x(520.0), -520.0, 0.0)
	skier.launch(14.0)
	skier.frozen = false
	_snap_camera()
	hud.l_best.text = "Лучшее время: " + hud.fmt(best) if best > 0.0 else "Рекорда пока нет"
	hud.show_screen("menu")


func _start(is_race: bool) -> void:
	get_tree().paused = false
	race = is_race
	auto_pilot = false
	run_time = 0.0
	penalties = 0
	passed = 0
	finish_t = 0.0
	safe_s = 0.0
	skier.max_speed = 0.0
	course.reset_gates(race)
	tracks.clear()
	skier.reset_to(0.0, 0.0, 0.0)
	skier.frozen = true
	prev_pos = skier.pos
	countdown = 3.0
	state = "count"
	_snap_camera()
	hud.fade.color.a = 1.0
	hud.show_screen("game")
	audio.play("beep")


func _pause(on: bool) -> void:
	if state not in ["run", "count"]:
		return
	get_tree().paused = on
	hud.show_screen("pause" if on else "game")


func _respawn() -> void:
	var s := clampf(safe_s, 0.0, terrain.FINISH - 5.0)
	# Не ставим лыжника прямо перед трамплином
	for k: float in terrain.KICKERS:
		if s > k - 45.0 and s < k + 4.0:
			s = k - 45.0
	var x: float = terrain.center_x(s)
	var d: float = terrain.center_x(s + 6.0) - x
	skier.reset_to(x, -s, atan2(d, 6.0))
	skier.launch(3.0)
	prev_pos = skier.pos
	tracks.lift(0)
	tracks.lift(1)
	hud.fade.color.a = 0.9
	_snap_camera()


func _on_crash(reason: String) -> void:
	audio.play("crash", clampf(skier.speed() / 14.0, 0.4, 1.1))
	shake = 0.6
	for i in 2:
		tracks.lift(i)
	if state == "run":
		hud.message(reason, 2.4)


func _on_landed(air: float, spin: float, impact: float) -> void:
	audio.play("land", clampf(impact / 7.0, 0.15, 1.0))
	shake = maxf(shake, clampf(impact * 0.03, 0.0, 0.35))
	if state == "run" and air > 0.6:
		var turns := int(round(absf(spin) / PI)) * 180
		if turns >= 180:
			hud.message("Вращение %d°, в воздухе %.1f с" % [turns, air])
		else:
			hud.message("В воздухе %.1f с" % air)


func _finish() -> void:
	state = "finish"
	finish_t = 0.0
	auto_pilot = true
	audio.play("win", 1.0)
	var total := run_time + penalties * PENALTY
	var body := "Время: %s\nМаксимальная скорость: %d км/ч" % [hud.fmt(run_time), int(skier.max_speed * 3.6)]
	hud.res_title.text = "Финиш"
	if race:
		body += "\nВорота: %d из %d" % [passed, course.gates.size()]
		if penalties > 0:
			body += "\nШтраф: +%d с\nИтог: %s" % [int(penalties * PENALTY), hud.fmt(total)]
		if best <= 0.0 or total < best:
			best = total
			hud.res_title.text = "Новый рекорд"
			_save()
		else:
			body += "\nРекорд: " + hud.fmt(best)
	hud.res_body.text = body


func _key(a: Key, b: Key = KEY_NONE) -> bool:
	return Input.is_physical_key_pressed(a) or (b != KEY_NONE and Input.is_physical_key_pressed(b))


func _unhandled_input(e: InputEvent) -> void:
	if (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventJoypadButton and e.pressed):
		var k: int = e.physical_keycode if e is InputEventKey else KEY_NONE
		var j: int = e.button_index if e is InputEventJoypadButton else -1
		if k == KEY_ESCAPE or j == JOY_BUTTON_START:
			_pause(not get_tree().paused)
		elif (k == KEY_C or j == JOY_BUTTON_Y) and state in ["run", "count"]:
			cam_mode = (cam_mode + 1) % 3
			_snap_camera()
		elif (k == KEY_R or j == JOY_BUTTON_BACK) and state == "run":
			_respawn()


func _read_input() -> void:
	if auto_pilot:
		_autopilot()
		return
	var st := float(_key(KEY_D, KEY_RIGHT)) - float(_key(KEY_A, KEY_LEFT))
	var jx := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	if absf(jx) > 0.12:
		st += jx
	st += hud.touch_steer
	skier.in_steer = clampf(st, -1.0, 1.0)
	var w: bool = _key(KEY_W, KEY_UP) or hud.touch.tuck or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.3
	var b: bool = _key(KEY_S, KEY_DOWN) or hud.touch.brake or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.3
	skier.in_push = w and not b
	skier.in_tuck = 1.0 if w and not b and skier.speed() > 6.0 else 0.0
	skier.in_brake = 1.0 if b else 0.0
	skier.in_jump = _key(KEY_SPACE) or hud.touch.jump or Input.is_joy_button_pressed(0, JOY_BUTTON_A)


func _autopilot() -> void:
	# Виртуальный лыжник для меню и выката после финиша
	var s: float = -skier.pos.z
	var tx: float = terrain.center_x(s + 22.0)
	var ts := s + 22.0
	if race or state == "menu":
		for g: Dictionary in course.gates:
			if g.s > s + 3.0:
				if g.s < s + 60.0:
					tx = g.x
					ts = g.s
				break
	for k: float in terrain.KICKERS:
		if s > k - 60.0 and s < k + 5.0:
			tx = terrain.center_x(ts)
	var want := atan2(tx - skier.pos.x, maxf(ts - s, 4.0))
	var vdir: float = atan2(skier.vel.x, -skier.vel.z) if skier.speed() > 2.0 else skier.yaw
	var err := wrapf(want - vdir, -PI, PI)
	skier.in_steer = clampf(err * 3.2, -1.0, 1.0)
	skier.in_jump = false
	skier.in_push = skier.speed() < 4.0
	skier.in_tuck = 1.0 if absf(err) < 0.06 and skier.speed() < 19.0 and skier.speed() > 6.0 else 0.0
	skier.in_brake = 1.0 if skier.speed() > 23.0 else 0.0
	if state == "finish" or s > terrain.FINISH + 5.0:
		skier.in_push = false
		skier.in_tuck = 0.0
		skier.in_brake = 1.0
		skier.in_steer = 0.9 if skier.speed() > 3.0 else 0.0


func _process(dt: float) -> void:
	if state == "load" or get_tree().paused:
		return
	_read_input()
	var s: float = -skier.pos.z
	match state:
		"menu":
			menu_t += dt
			if s > terrain.FINISH + 30.0 or (skier.crashed and skier.crash_t > 2.5):
				_menu()
		"count":
			var c0 := ceili(countdown)
			countdown -= dt
			if ceili(countdown) != c0 and countdown > 0.0:
				audio.play("beep")
			hud.l_count.text = str(ceili(countdown))
			if countdown <= 0.0:
				state = "run"
				skier.frozen = false
				audio.play("go")
				hud.l_count.text = ""
				hud.message("Старт! Держите «Стойка», чтобы разогнаться" if hud.touch_box.visible else "Старт! Держите W, чтобы разогнаться", 2.5)
		"run":
			run_time += dt
			if race:
				var g: int = course.check(prev_pos, skier.pos, skier.vel)
				if g > 0:
					passed += 1
					audio.play("gate", 0.6)
				elif g < 0:
					penalties += 1
					audio.play("miss", 0.8)
					hud.message("Мимо ворот: +%d с" % int(PENALTY))
			if not skier.crashed and absf(skier.pos.x - terrain.center_x(s)) < terrain.half_width(s) + 30.0:
				safe_s = maxf(safe_s, s) if not race else s
			if skier.crashed and skier.crash_t > 3.2:
				_respawn()
			# Границы склона
			if absf(skier.pos.x) > 285.0 or s < -90.0:
				hud.message("Вы покинули курорт")
				_respawn()
			if s >= terrain.FINISH:
				_finish()
		"finish":
			finish_t += dt
			if finish_t > 2.6 and not hud.result.visible:
				hud.show_screen("result")
	prev_pos = skier.pos

	if not skier.crashed:
		for i in 2:
			if skier.airborne:
				tracks.lift(i)
			else:
				var groom: float = terrain.groom_at(skier.pos.x, -skier.pos.z)
				var ice: float = terrain.ice_at(skier.pos.x, -skier.pos.z)
				tracks.add(i, skier.ski_tf[i], skier.vel, lerpf(1.0, 0.72, groom) * (1.0 - ice * 0.7))
	_update_particles()
	_update_camera(dt)
	audio.update(skier, dt, true)
	AudioServer.set_bus_volume_db(0, -14.0 if state == "menu" else 0.0)
	_update_hud()


func _update_hud() -> void:
	if not hud.game.visible:
		return
	var v: float = skier.speed()
	hud.l_speed.text = str(int(round(v * 3.6)))
	hud.l_time.text = hud.fmt(run_time)
	var s: float = -skier.pos.z
	hud.bar.value = clampf(s / terrain.FINISH, 0.0, 1.0)
	hud.l_gates.text = "Ворота %d / %d%s" % [passed, course.gates.size(), "    штраф +%d с" % int(penalties * PENALTY) if penalties > 0 else ""] if race else "Свободный спуск"
	hud.l_info.text = "%s    уклон %d°    высота %d м    %.1f g" % [skier.snow_kind if not skier.airborne else "В полёте", int(rad_to_deg(acos(clampf(skier.normal.y, -1, 1)))), int(2450.0 + skier.pos.y), skier._g_smooth]


# ---------- Камера ----------

func _snap_camera() -> void:
	cam_dir = skier.forward()
	cam_pos = Vector3.INF
	cam_roll = 0.0


func _update_camera(dt: float) -> void:
	shake = move_toward(shake, 0.0, dt * 0.9)
	var v: float = skier.speed()
	var p: Vector3 = skier.pos + (skier.vel * skier._acc if not skier.crashed and not skier.frozen else Vector3.ZERO)
	var jit := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
	var rumble := clampf((v - 8.0) / 30.0, 0.0, 1.0) * (0.0 if skier.airborne or skier.frozen else 1.0)
	var mode := cam_mode if state in ["run", "count"] else 0
	skier.head.visible = mode != 1 or skier.crashed
	skier.chest_n.visible = mode != 1 or skier.crashed
	for a: Node3D in skier.upper_arms:
		a.visible = mode != 1 or skier.crashed
	var fov := 64.0 + clampf(v / 34.0, 0.0, 1.0) * 20.0

	if mode == 1 and not skier.crashed:
		# Из глаз
		var h: Transform3D = skier.head.global_transform
		var tgt: Vector3 = skier.vel.normalized() if v > 3.0 else skier.forward()
		tgt = (tgt + skier.forward() * 0.8 + Vector3(0, -0.10, 0)).normalized()
		cam_dir = cam_dir.slerp(tgt, 1.0 - exp(-dt * 9.0)).normalized()
		cam_roll = lerpf(cam_roll, -skier.lean * 0.45, 1.0 - exp(-dt * 8.0))
		cam.global_position = h.origin + h.basis.y * 0.05 + cam_dir * 0.12 + jit * 0.003 * rumble
		cam.look_at(cam.global_position + cam_dir, Vector3.UP)
		cam.rotate_object_local(Vector3.BACK, cam_roll)
		cam.fov = fov + 12.0
		return

	var hv := Vector3(skier.vel.x, 0, skier.vel.z)
	var want: Vector3 = hv.normalized() if hv.length() > 2.5 else skier.forward()
	if not skier.crashed or v > 2.5:
		cam_dir = cam_dir.slerp(want, 1.0 - exp(-dt * 3.4)).normalized()
	var dist := 4.3 if mode == 0 else 8.5
	var height := 1.25 if mode == 0 else 2.9
	dist += v * 0.035
	# Камера спускается вместе со склоном
	var slope: float = skier.vel.y / maxf(hv.length(), 4.0) if not skier.crashed else -0.2
	slope = clampf(slope, -0.55, 0.15)
	if state == "menu":
		var a := sin(menu_t * 0.13) * 0.9 + 0.55
		cam_pos = p - cam_dir.rotated(Vector3.UP, a) * 6.2 + Vector3(0, 1.0 - slope * 2.0, 0)
	else:
		var goal := p - cam_dir * dist + Vector3(0, height - slope * dist * 0.55, 0)
		if cam_pos == Vector3.INF:
			cam_pos = goal
			cam_look = p
		# По горизонтали — жёстко, по вертикали — с мягкостью
		var y := lerpf(cam_pos.y + skier.vel.y * dt, goal.y, 1.0 - exp(-dt * 6.0))
		cam_pos = Vector3(goal.x, y, goal.z)
	var gy: float = terrain.height(cam_pos.x, cam_pos.z) + 0.55
	cam_pos.y = maxf(cam_pos.y, gy)
	cam_look = p + cam_dir * 2.2 + Vector3(0, 0.25 + slope * 1.6, 0)
	if state == "menu":
		# Смещаем лыжника вправо от кнопок
		var rt := (p - cam_pos).cross(Vector3.UP).normalized()
		cam_look = p - rt * 1.6 + Vector3(0, 0.3, 0)
	cam_roll = lerpf(cam_roll, -skier.lean * 0.10, 1.0 - exp(-dt * 5.0))
	cam.global_position = cam_pos + jit * (0.007 * rumble + shake * 0.09)
	cam.look_at(cam_look, Vector3.UP)
	cam.rotate_object_local(Vector3.BACK, cam_roll)
	cam.fov = lerpf(cam.fov, fov, 1.0 - exp(-dt * 4.0))
