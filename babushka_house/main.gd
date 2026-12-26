extends Node3D
# Бабушкин дом — атмосферная прогулка от первого лица.
# Главная сцена: собирает участок, игрока, звук и интерфейс.

var world: World
var player: Player
var ambience: Ambience
var hud: Hud
var t := 0.0
var inside := 0.0           # 0 — улица, 1 — помещение (плавно)
var fps_acc := 0.0
var fps_n := 0
var res_scale := 1.0
var ready_done := false
var flick := FastNoiseLite.new()


func _ready() -> void:
	flick.frequency = 1.0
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
	ambience = Ambience.new()
	add_child(ambience)
	ambience.setup(world, player)
	var mobile := OS.has_feature("mobile")
	res_scale = 0.75 if mobile else 1.0
	get_viewport().scaling_3d_scale = res_scale
	for i in 4:
		await get_tree().process_frame
	ready_done = true
	hud.reveal()


func _process(dt: float) -> void:
	t += dt
	RenderingServer.global_shader_parameter_set("wind_t", t)
	if world == null or player == null:
		return
	_lights()
	var p := player.global_position
	var tgt := 1.0 if (World.HOUSE.has_point(Vector2(p.x, p.z)) or World.BANYA.has_point(Vector2(p.x, p.z))) else 0.0
	inside = move_toward(inside, tgt, dt * 0.9)
	world.env.fog_density = lerpf(0.030, 0.010, inside)
	world.env.tonemap_exposure = lerpf(1.25, 1.6, inside)   # глаз привыкает к темноте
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
	world.lamp.light_energy = 2.6 * a
	world.porch.light_energy = 5.0 * b
	world.ember.light_energy = 3.2 * e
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
	if fps < 25.0 and res_scale <= 0.5 and world.moon.directional_shadow_max_distance > 16.0:
		world.moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		world.moon.directional_shadow_max_distance = 15.0
	if absf(old - res_scale) > 0.001:
		get_viewport().scaling_3d_scale = res_scale
