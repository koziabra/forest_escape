extends Node3D
# «Не открывай» — хоррор от первого лица.
# Главная сцена: собирает село, игрока, звук, интерфейс, показывает меню и запускает сюжет (story.gd) или прогулку (roam.gd).

var world: World
var player: Player
var ambience: Ambience
var hud: Hud
var t := 0.0
var inside := 0.0           # 0 — улица, 1 — помещение (плавно)
var fps_acc := 0.0
var fps_n := 0
var res_scale := 1.0
var shafts_on := true
# старые телефоны без Vulkan: там рассеянный свет считается темнее, добавляем яркости
var old_gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
var ready_done := false
var flick := FastNoiseLite.new()
var story: Story
var story_from := ""        # "ночь" — начать сразу с ночи (для проверок)
var story_on := true        # инструменты проверки выключают сюжет: вечер, фонарь в руках
var skip_menu := false      # проверки начинают сразу с сюжета
var menu: Menu
var roaming := false
var T := {}                 # текущее время суток

const TOD := {
	"day": {"sky": Vector3(0.85, 0.90, 0.95), "in": Vector3(2.1, 2.05, 1.92), "pow": 0.80, "sun": 3.0, "suncol": Color(1.0, 0.86, 0.68), "day": 1.0, "fogc": Color(0.95, 0.97, 1.0), "foge": 0.42, "fog": Vector2(0.020, 0.006), "exp": Vector2(0.95, 1.5), "lamp": 0.0, "porch": 0.0, "icon": 0.7, "sat": 0.80},
	"evening": {"sky": Vector3(0.115, 0.138, 0.178), "in": Vector3(0.75, 0.64, 0.52), "pow": 0.6, "sun": 1.15, "suncol": Color(0.74, 0.83, 1.0), "day": 0.0, "fogc": Color(0.66, 0.75, 0.88), "foge": 0.021, "fog": Vector2(0.030, 0.010), "exp": Vector2(1.25, 1.6), "lamp": 1.0, "porch": 1.0, "icon": 1.0, "sat": 0.76},
	"night": {"sky": Vector3(0.030, 0.039, 0.056), "in": Vector3(0.44, 0.55, 0.76), "pow": 0.66, "sun": 0.38, "suncol": Color(0.70, 0.82, 1.0), "day": 0.0, "fogc": Color(0.60, 0.74, 0.92), "foge": 0.009, "fog": Vector2(0.034, 0.012), "exp": Vector2(1.25, 1.75), "lamp": 0.0, "porch": 0.0, "icon": 0.45, "sat": 0.66},
}


func _ready() -> void:
	flick.frequency = 1.0
	get_tree().paused = false
	Save.read()
	Save.apply()
	hud = Hud.new()
	add_child(hud)
	# даём экрану загрузки показаться
	for i in 3:
		await get_tree().process_frame
	world = World.new()
	add_child(world)
	world.build()
	player = Player.new()
	player.position = Vector3(-1.0, 0.1, 15.6)
	add_child(player)
	player.hud = hud
	hud.player = player
	player.body = Body.new()
	player.add_child(player.body)
	player.body.setup(player, world)
	var fx := GroundFx.new()
	add_child(fx)
	fx.setup(world, player)
	player.body.fx = fx
	ambience = Ambience.new()
	add_child(ambience)
	ambience.setup(world, player)
	set_tod("evening")
	var mobile := OS.has_feature("mobile")
	res_scale = 0.75 if mobile else 1.0
	get_viewport().scaling_3d_scale = res_scale
	for i in 4:
		await get_tree().process_frame
	player.pause.connect(_pause)
	ready_done = true
	if not story_on:
		player.has_torch = true
		player.body.hold = true
		player.set_torch(true)
		player.activate(true)
		hud.reveal()
	elif story_from != "" or skip_menu:
		start(Story.new())
	else:
		_menu()


# ---------------- меню, сюжет, прогулка ----------------
func _menu() -> void:
	player.visible = false
	player.frozen = true
	hud.root.visible = false
	menu = Menu.new()
	add_child(menu)
	menu.setup(self, false)
	var what: String = await menu.picked
	hud.black.color.a = 0.0
	hud.fade(1.0, 1.2)
	hud.root.visible = true
	await menu.leave()
	menu = null
	player.visible = true
	player.frozen = false
	player.cam.current = true
	if what.begins_with("прогулка:"):
		var r := Roam.new()
		r.tod = what.get_slice(":", 1)
		roaming = true
		start(r)
		return
	story_from = Save.part if what == "продолжить" else ""
	var s := Story.new()
	s.keep = true
	start(s)


func start(s: Story) -> void:
	story = s
	add_child(story)
	player.activate(true)
	story.setup(self)


func _pause() -> void:
	if menu or story == null:
		return
	player.activate(false)
	get_tree().paused = true
	menu = Menu.new()
	add_child(menu)
	hud.visible = false
	menu.setup(self, true)
	var what: String = await menu.picked
	if what == "в меню":
		get_tree().paused = false
		story.free()      # иначе сюжет попробует идти дальше уже без сцены
		story = null
		get_tree().reload_current_scene()
		return
	await menu.leave()
	menu = null
	hud.visible = true
	get_tree().paused = false
	player.activate(true)
	if what.begins_with("время:"):
		(story as Roam).change_time(what.get_slice(":", 1))


func _notification(n: int) -> void:
	if n == NOTIFICATION_WM_GO_BACK_REQUEST:      # «назад» на телефоне
		if menu:
			menu._back()
		else:
			_pause()


func set_tod(n: String) -> void:
	T = TOD[n]
	RenderingServer.global_shader_parameter_set("amb_sky", T.sky * (1.5 if old_gl else 1.0))
	RenderingServer.global_shader_parameter_set("amb_in", T["in"] * (2.3 if old_gl else 1.0))
	RenderingServer.global_shader_parameter_set("in_pow", T["pow"])
	world.moon.light_color = T.suncol
	world.moon.light_energy = T.sun
	var d: Vector3 = World.SUN if T.day > 0.0 else World.MOON
	world.moon.look_at_from_position(d * 10.0, Vector3.ZERO)
	world.sky_mat.set_shader_parameter("moon_dir", d)
	world.sky_mat.set_shader_parameter("day", T.day)
	world.env.fog_light_color = T.fogc
	world.env.fog_light_energy = T.foge * (0.8 if old_gl else 1.0)
	world.sky_mat.set_shader_parameter("gain", (2.0 if old_gl else 1.0) * (0.58 if n == "night" else 1.0))
	world.env.adjustment_saturation = T.sat
	RenderingServer.global_shader_parameter_set("sun_dir", d.normalized())
	RenderingServer.global_shader_parameter_set("sky_ref", Vector3(0.62, 0.64, 0.66) if T.day > 0.0 else Vector3(0.030, 0.038, 0.052) * (0.4 if n == "night" else 1.0))
	world.shaft_mat.set_shader_parameter("col", Vector3(0.019, 0.0155, 0.011) if T.day > 0.0 else Vector3(0.0022, 0.0030, 0.0042) * (0.4 if n == "night" else 1.0))
	world.lamp.visible = T.lamp > 0.0
	world.porch.visible = T.porch > 0.0
	ambience.tod = n


func _process(dt: float) -> void:
	t += dt
	RenderingServer.global_shader_parameter_set("wind_t", t)
	if world == null or player == null or T.is_empty():
		return
	_lights()
	var p := get_viewport().get_camera_3d().global_position      # в меню смотрим другой камерой
	var tgt := 1.0 if World.indoor(Vector2(p.x, p.z)) else 0.0
	inside = move_toward(inside, tgt, dt * 0.9)
	for s in world.shafts:      # с улицы лучей в комнатах не видно
		s[0].visible = shafts_on and inside > 0.05 and s[1] == (T.day > 0.0)
	world.env.fog_density = lerpf(T.fog.x, T.fog.y, inside)
	world.env.tonemap_exposure = lerpf(T.exp.x, T.exp.y, inside)   # глаз привыкает к темноте
	if ambience:
		ambience.inside = inside
	if world.pendulum:
		world.pendulum.rotation.x = sin(t * TAU * 0.5) * 0.17
	if ready_done and OS.has_feature("mobile"):
		_adapt(dt)


func _lights() -> void:
	# керосинка: мягкое дрожание; лампочка на крыльце: редкие провалы напряжения
	var a := 1.0 + flick.get_noise_2d(t * 5.0, 0) * 0.16 + flick.get_noise_2d(t * 1.1, 7) * 0.12
	var s := flick.get_noise_2d(t * 0.35, 20)
	var b := 1.0 + flick.get_noise_2d(t * 9.0, 30) * 0.05
	if s > 0.18:
		b *= 0.25 + 0.75 * float(flick.get_noise_2d(t * 14.0, 40) > -0.12)
	var e := 1.0 + flick.get_noise_2d(t * 2.6, 50) * 0.35
	var i := 1.0 + flick.get_noise_2d(t * 4.0, 60) * 0.30
	a *= T.lamp
	b *= T.porch
	i *= T.icon
	world.lamp.light_energy = 2.6 * a
	world.porch.light_energy = 5.0 * b
	world.ember.light_energy = 3.2 * e
	var vl := world.village
	if vl.hlamp.visible:      # свеча в доме со ставнями
		vl.candle(1.0 + flick.get_noise_2d(t * 5.5, 80) * 0.32 + flick.get_noise_2d(t * 1.3, 90) * 0.2)
	world.icon_l.light_energy = 1.25 * i
	var g := RenderingServer
	g.global_shader_parameter_set("amb_a", Vector3(1.0, 0.50, 0.19) * 1.5 * a)
	g.global_shader_parameter_set("amb_b", Vector3(1.0, 0.66, 0.34) * 1.9 * b)
	g.global_shader_parameter_set("amb_c", Vector3(1.0, 0.28, 0.08) * 1.3 * e)
	world.glow_set("glow_flame", "house", Vector3(9.0, 4.2, 1.1) * a)
	world.glow_set("glow_icon", "house", Vector3(6.0, 2.2, 0.5) * i)
	world.glow_set("glow_porch", "house", Vector3(7.0, 4.6, 2.1) * b)
	world.glow_set("glow_ember", "banya", Vector3(2.6, 0.62, 0.10) * e)


# Подстройка чёткости под телефон: держим плавность
func _adapt(dt: float) -> void:
	fps_acc += dt
	fps_n += 1
	if fps_acc < 2.0:
		return
	var fps := fps_n / fps_acc
	fps_acc = 0.0
	fps_n = 0
	var old := res_scale
	if fps < 38.0:
		res_scale = maxf(0.45, res_scale - 0.08)
	elif fps > 56.0:
		res_scale = minf(0.9, res_scale + 0.03)
	if fps < 30.0 and res_scale <= 0.55:      # слабый телефон: без отражений и лучей
		RenderingServer.global_shader_parameter_set("hq", 0.0)
		shafts_on = false
		player.beam_on = false
	if fps < 25.0 and res_scale <= 0.5 and world.moon.directional_shadow_max_distance > 16.0:
		world.moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		world.moon.directional_shadow_max_distance = 15.0
	if absf(old - res_scale) > 0.001:
		get_viewport().scaling_3d_scale = res_scale
