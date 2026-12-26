class_name Menu
extends CanvasLayer
# Главное меню (живой вид на село) и пауза.

signal picked(what: String)      # "новая", "продолжить", "прогулка:day", "дальше", "время:night", "в меню"

# откуда смотрит камера: [где, куда, куда плавно едет, время суток]
const VIEWS := [
	[Vector3(2.2, 1.35, 13.4), Vector3(-1.6, 2.35, 3.0), Vector3(-0.9, 0.12, -1.3)],
	[Vector3(-7.6, 1.5, 21.6), Vector3(3.4, 2.1, 30.0), Vector3(1.5, 0.05, 0.5)],
	[Vector3(-3.35, 2.0, 1.2), Vector3(-3.35, 1.65, 6.0), Vector3(0.0, 0.0, 0.9)],
	[Vector3(14.5, 1.6, 21.2), Vector3(24.0, 2.6, 31.0), Vector3(1.6, 0.05, 0.3)],
]
const SHOT := 15.0

var main: Node
var pause := false
var cam: Camera3D
var root := Control.new()
var box := VBoxContainer.new()
var black := ColorRect.new()       # затемнение между видами
var title: Label
var sub: Label
var font: Font
var t := 0.0
var view := -1
var beast: Creature
var music: AudioStreamPlayer
var tick: AudioStreamPlayer
var busy := false
var stack: Array[Callable] = []


static func face() -> Font:
	var f: FontFile = load("res://fonts/oranienbaum_cyr.woff2")
	f.fallbacks = [load("res://fonts/oranienbaum_lat.woff2")]
	return f


func setup(m: Node, as_pause: bool) -> void:
	main = m
	pause = as_pause
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = face()
	Input.emulate_mouse_from_touch = true      # кнопки меню понимают только мышь
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	black.color = Color(0, 0, 0, 0.0 if pause else 1.0)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(black)
	# тень слева, чтобы буквы читались на любом фоне
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0.88), Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.32, 0.78])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	var sh := TextureRect.new()
	sh.texture = gt
	sh.stretch_mode = TextureRect.STRETCH_SCALE
	sh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(sh)
	title = _text("НЕ ОТКРЫВАЙ" if not pause else "ПАУЗА", 104 if not pause else 64, Color(0.86, 0.80, 0.70))
	title.position = Vector2(84, 74 if not pause else 100)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/title.gdshader")
	sm.set_shader_parameter("n", load("res://textures/grime.png"))
	title.material = sm
	root.add_child(title)
	sub = _text("Две ночи в бабушкином доме", 25, Color(0.68, 0.28, 0.21))
	sub.position = Vector2(92, 202)
	sub.visible = not pause
	root.add_child(sub)
	box.position = Vector2(76, 272 if not pause else 210)
	box.add_theme_constant_override("separation", 4)
	root.add_child(box)
	tick = AudioStreamPlayer.new()
	tick.stream = load("res://sounds/click.ogg")
	tick.volume_db = -24.0
	add_child(tick)
	if not pause:
		cam = Camera3D.new()
		cam.fov = 58.0
		cam.near = 0.06
		cam.far = 140.0
		add_child(cam)
		cam.current = true
		beast = Creature.new()
		main.world.add_child(beast)
		beast.target = cam
		beast.veil(0.0, 0.0)
		beast.visible = false
		music = AudioStreamPlayer.new()
		music.stream = load("res://sounds/lullaby.ogg")
		music.stream.loop = true
		music.volume_db = -40.0
		add_child(music)
		music.play()
		create_tween().tween_property(music, "volume_db", -13.0, 5.0)
	root.modulate.a = 0.0
	create_tween().tween_property(root, "modulate:a", 1.0, 0.25 if pause else 1.6)
	_open(_home)


func _text(s: String, sz: int, c: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---------------- страницы ----------------
func _open(page: Callable) -> void:
	stack.append(page)
	_draw_page()


func _back() -> void:
	Save.write()
	if stack.size() > 1:
		stack.pop_back()
		_draw_page()
	elif pause:
		_pick("дальше")


func _draw_page() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	stack[-1].call()
	var i := 0
	for c: Control in box.get_children():      # строки появляются одна за другой
		c.modulate.a = 0.0
		create_tween().tween_property(c, "modulate:a", 1.0, 0.35).set_delay(0.05 * i)
		i += 1


func _item(txt: String, f: Callable, small := false) -> Button:
	var b := Button.new()
	b.text = txt
	b.name = txt.replace(" ", "_")
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(430, 50 if small else 58)
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 28 if small else 34)
	b.add_theme_color_override("font_color", Color(0.80, 0.76, 0.68))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.80))
	b.add_theme_color_override("font_pressed_color", Color(0.90, 0.42, 0.30))
	b.add_theme_color_override("font_hover_pressed_color", Color(0.90, 0.42, 0.30))
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0, 0, 0, 0) if st == "normal" else Color(0.55, 0.16, 0.10, 0.16)
		s.border_color = Color(0.72, 0.26, 0.18, 0.0 if st == "normal" else 0.9)
		s.border_width_left = 3
		s.content_margin_left = 16 if st == "normal" else 24
		b.add_theme_stylebox_override(st, s)
	b.mouse_entered.connect(func(): tick.play())
	b.pressed.connect(func():
		if not busy:
			tick.play()
			f.call())
	box.add_child(b)
	return b


func _home() -> void:
	if pause:
		_item("Вернуться", func(): _pick("дальше"))
		if main.roaming:
			_item("Время суток", func(): _open(_times.bind("время:")))
		_item("Настройки", func(): _open(_settings))
		_item("Выйти в меню", func(): _pick("в меню"))
		return
	if Save.part != "":
		_item("Продолжить", func(): _pick("продолжить"))
	_item("Новая игра", func(): _pick("новая"))
	if Save.done:
		_item("Гулять по селу", func(): _open(_times.bind("прогулка:")))
	_item("Настройки", func(): _open(_settings))
	if not OS.has_feature("web"):
		_item("Выход", func(): get_tree().quit())


func _times(pre: String) -> void:
	for q in [["Утро", "day"], ["Вечер", "evening"], ["Ночь", "night"]]:
		_item(q[0], func(): _pick(pre + q[1]))
	_item("Назад", _back, true)


func _settings() -> void:
	_slider("Громкость", 0.0, 1.0, Save.volume, func(x: float): Save.volume = x; Save.apply())
	_slider("Скорость взгляда", 0.3, 2.0, Save.sens, func(x: float): Save.sens = x)
	if not DisplayServer.is_touchscreen_available():
		var l := _text("WASD — идти     мышь — смотреть\nF — фонарь     E — рука     Esc — пауза", 21, Color(0.62, 0.58, 0.51))
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_left", 16)
		pad.add_theme_constant_override("margin_bottom", 12)
		pad.add_child(l)
		box.add_child(pad)
	_item("Назад", _back, true)


func _slider(txt: String, a: float, e: float, x: float, f: Callable) -> void:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(400, 84)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 16)
	pad.add_child(v)
	var l := _text(txt, 26, Color(0.80, 0.76, 0.68))
	v.add_child(l)
	var s := HSlider.new()
	s.min_value = a
	s.max_value = e
	s.step = 0.01
	s.value = x
	s.custom_minimum_size = Vector2(400, 40)
	s.focus_mode = Control.FOCUS_NONE
	for q in [["slider", Color(1, 0.93, 0.8, 0.18)], ["grabber_area", Color(0.72, 0.26, 0.18, 0.85)], ["grabber_area_highlight", Color(0.82, 0.32, 0.22, 0.95)]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = q[1]
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		sb.set_corner_radius_all(3)
		s.add_theme_stylebox_override(q[0], sb)
	s.value_changed.connect(f)
	v.add_child(s)
	box.add_child(pad)


func _pick(what: String) -> void:
	if busy:
		return
	busy = true
	picked.emit(what)


# ---------------- плавно уйти ----------------
func leave() -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(root, "modulate:a", 0.0, 0.2 if pause else 1.3)
	if music:
		tw.tween_property(music, "volume_db", -50.0, 1.3)
	await tw.finished
	Input.emulate_mouse_from_touch = false
	if beast:
		beast.queue_free()
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_back()


# ---------------- живой фон ----------------
func _process(dt: float) -> void:
	if cam == null or busy:
		return
	t += dt
	var i := int(t / SHOT) % VIEWS.size()
	var k := fmod(t, SHOT) / SHOT
	var q: Array = VIEWS[i]
	if i != view:
		view = i
		_stage(i)
	cam.position = q[0] + q[2] * smoothstep(-0.3, 1.3, k) + Vector3(sin(t * 0.7) * 0.012, sin(t * 1.1) * 0.010, 0)
	cam.look_at(q[1] + Vector3(sin(t * 0.31) * 0.05, sin(t * 0.43) * 0.04, 0))
	black.color.a = 1.0 - smoothstep(0.0, 0.11, k) * (1.0 - smoothstep(0.92, 1.0, k))
	# глаза загораются, смотрят и гаснут
	beast.visible = i != 3 and k > 0.45 and k < 0.86


func _stage(i: int) -> void:
	var at := [Vector2(-8.5, 1.5), Vector2(9.8, 28.6), Vector2(-4.6, 9.6), Vector2(18, 28)][i] as Vector2
	beast.stand_at(Vector3(at.x, main.world.ground(at.x, at.y), at.y), VIEWS[i][0])
	main.world.door_set(World.DOOR_OPEN if i == 2 else 0.0)
