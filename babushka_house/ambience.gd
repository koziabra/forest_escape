class_name Ambience
extends Node3D
# Звуковая среда: ветер, гул дома, часы, печь, редкие далёкие звуки.

var world: World
var player: Player
var inside := 0.0
var loops := {}
var next_in := 9.0
var next_out := 14.0
var tod := "evening"
var quiet := false          # сюжет просит тишины: без случайных звуков
var echo: AudioEffectReverb
var heart_db := -80.0       # громкость сердцебиения

func _loop(n: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var s: AudioStreamOggVorbis = load("res://sounds/%s.ogg" % n)
	s.loop = true
	p.stream = s
	p.volume_db = db
	add_child(p)
	p.play()
	loops[n] = p
	return p

func _loop3(n: String, pos: Vector3, db: float, unit: float, mx: float) -> void:
	var p := AudioStreamPlayer3D.new()
	var s: AudioStreamOggVorbis = load("res://sounds/%s.ogg" % n)
	s.loop = true
	p.stream = s
	p.volume_db = db
	p.unit_size = unit
	p.max_distance = mx
	p.attenuation_filter_cutoff_hz = 6000.0
	p.position = pos
	add_child(p)
	p.play()

func _bus() -> void:
	# лёгкое эхо комнат: сила меняется при входе в дом
	if AudioServer.get_bus_index("room") >= 0:
		echo = AudioServer.get_bus_effect(AudioServer.get_bus_index("room"), 0)
		return
	var i := AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, "room")
	echo = AudioEffectReverb.new()
	echo.room_size = 0.32
	echo.damping = 0.75
	echo.hipass = 0.25
	echo.predelay_msec = 12.0
	AudioServer.add_bus_effect(i, echo)

func setup(w: World, p: Player) -> void:
	world = w
	player = p
	_bus()
	p.steps.bus = "room"
	p.body.fx.snd.bus = "room"
	_loop("crickets", -80.0)
	_loop("wind_out", -8.0)
	_loop("leaves", -20.0)
	_loop("wind_in", -60.0)
	_loop("drone", -60.0)
	_loop("birds", -80.0)
	_loop("heart", -80.0)
	_loop3("clock", Vector3(-1.3, 2.15, -0.85), -7.0, 1.6, 11.0)
	_loop3("fire", Vector3(13.3, 0.7, -4.1), -6.0, 1.5, 9.0)
	_loop3("buzz", Vector3(-3.4, 2.2, 4.75), -21.0, 0.9, 5.0)

func _one(n: String, pos: Vector3, db: float, unit := 5.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = load("res://sounds/%s.ogg" % n)
	p.volume_db = db
	p.unit_size = unit
	p.max_distance = 0.0
	p.pitch_scale = randf_range(0.9, 1.06)
	p.position = pos
	p.bus = "room"
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func _process(dt: float) -> void:
	if world == null:
		return
	loops.wind_out.volume_db = lerpf(-8.0, -23.0, inside)
	loops.leaves.volume_db = lerpf(-19.0, -42.0, inside)
	loops.wind_in.volume_db = lerpf(-45.0, -11.0, inside)
	loops.drone.volume_db = lerpf(-24.0, -13.0, inside)
	echo.wet = lerpf(0.02, 0.16, inside)
	var day := tod == "day"
	# сверчки ночью; когда рядом что-то есть — замолкают
	loops.crickets.volume_db = move_toward(loops.crickets.volume_db, -80.0 if day or quiet else lerpf(-20.0, -40.0, inside), dt * 30.0)
	loops.birds.volume_db = lerpf(-13.0, -27.0, inside) if day else -80.0
	loops.heart.volume_db = move_toward(loops.heart.volume_db, heart_db, dt * 40.0)
	loops.heart.pitch_scale = remap(clampf(heart_db, -22.0, -3.0), -22.0, -3.0, 0.95, 1.45)     # страшнее — чаще
	if day:
		loops.drone.volume_db = lerpf(-60.0, -24.0, inside)
		loops.wind_out.volume_db -= 7.0
	if quiet:
		loops.wind_in.volume_db -= 9.0
		return
	next_in -= dt
	next_out -= dt
	var c := player.global_position
	if next_in <= 0.0:
		next_in = randf_range(11.0, 30.0)
		if inside > 0.6:
			# скрип где-то в соседней комнате или на чердаке
			var a := randf() * TAU
			var pos := c + Vector3(cos(a) * randf_range(3, 6), randf_range(0.2, 3.0), sin(a) * randf_range(3, 6))
			_one("knock" if randf() < 0.22 else "creak%d" % (1 + randi() % 6), pos, randf_range(-17.0, -9.0), 4.0)
		elif randf() < 0.5:
			_one("creak%d" % (1 + randi() % 3), Vector3(-1.0, 1.0, 17.0) if randf() < 0.5 else Vector3(10.9, 1.0, -1.2), -10.0, 4.0)
	if next_out <= 0.0:
		next_out = randf_range(28.0, 70.0)
		var a := randf() * TAU
		if day:
			return
		_one(["owl", "owl", "dog", "dog", "howl"].pick_random(), c + Vector3(cos(a) * 45, 6, sin(a) * 45), lerpf(-2.0, -13.0, inside), 14.0)
