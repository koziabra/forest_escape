extends CanvasLayer
# Интерфейс: загрузка, меню, приборы, пауза, итоги, сенсорные кнопки.

signal start_race
signal start_free
signal weather_changed(i: int)
signal quality_changed(i: int)
signal resume
signal to_menu
signal pause_pressed

const INK := Color(0.055, 0.10, 0.17)
const PAPER := Color(0.965, 0.98, 1.0)
const RED := Color(0.84, 0.09, 0.12)

var root: Control
var load_box: Control
var load_label: Label
var load_bar: ProgressBar
var menu: Control
var game: Control
var pause: Control
var result: Control
var res_title: Label
var res_body: Label
var l_speed: Label
var l_time: Label
var l_gates: Label
var l_info: Label
var l_msg: Label
var l_count: Label
var l_best: Label
var bar: ProgressBar
var fade: ColorRect
var weather_btn: Button
var quality_btn: Button
var touch_box: Control
var weather := 0
var quality := 2
var msg_t := 0.0
var touch_steer := 0.0
var touch := {"tuck": false, "brake": false, "jump": false}
const WEATHER := ["Ясное утро", "Закат", "Снегопад"]
const QUALITY := ["Низкая", "Средняя", "Высокая"]


func _style(c: Color, r := 6, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s


func _label(t: String, size: int, c := PAPER, shadow := true) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0.03, 0.08, 0.16, 0.55))
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.add_theme_constant_override("shadow_outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(t: String, primary := false) -> Button:
	var b := Button.new()
	b.text = t
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(380, 56)
	b.add_theme_font_size_override("font_size", 23)
	var base := RED if primary else Color(1, 1, 1, 0.92)
	b.add_theme_stylebox_override("normal", _style(base, 6, 20))
	b.add_theme_stylebox_override("hover", _style(base.lightened(0.12) if primary else Color(1, 1, 1, 1), 6, 20))
	b.add_theme_stylebox_override("pressed", _style(base.darkened(0.12), 6, 20))
	var fs := _style(Color(0, 0, 0, 0), 6, 20)
	fs.set_border_width_all(3)
	fs.border_color = Color(0.2, 0.55, 0.95)
	b.add_theme_stylebox_override("focus", fs)
	for n: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(n, PAPER if primary else INK)
	return b


func _full() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	return c


func _place(c: Control, parent: Control, preset: int, off: Vector2) -> void:
	parent.add_child(c)
	c.set_anchors_preset(preset)
	c.grow_horizontal = [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN][int(c.anchor_left * 2.0)]
	c.grow_vertical = [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN][int(c.anchor_top * 2.0)]
	c.offset_left = off.x
	c.offset_right = off.x
	c.offset_top = off.y
	c.offset_bottom = off.y


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_game()
	_build_menu()
	_build_pause()
	_build_result()
	fade = ColorRect.new()
	fade.color = Color(0.93, 0.96, 1.0, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)
	load_box = _full()
	var bg := ColorRect.new()
	bg.color = Color(0.80, 0.88, 0.95)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	load_box.add_child(bg)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.add_child(_label("Лыжный симулятор", 52, INK, false))
	load_label = _label("Готовим склон…", 22, INK, false)
	v.add_child(load_label)
	load_bar = ProgressBar.new()
	load_bar.custom_minimum_size = Vector2(460, 8)
	load_bar.show_percentage = false
	load_bar.max_value = 1.0
	load_bar.add_theme_stylebox_override("background", _style(Color(1, 1, 1, 0.7), 4, 0))
	load_bar.add_theme_stylebox_override("fill", _style(RED, 4, 0))
	v.add_child(load_bar)
	_place(v, load_box, Control.PRESET_CENTER, Vector2.ZERO)
	show_screen("load")


func _build_menu() -> void:
	menu = _full()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.add_child(_label("Лыжный\nсимулятор", 72))
	l_best = _label("", 21)
	v.add_child(l_best)
	var gap := Control.new()
	gap.custom_minimum_size.y = 14
	v.add_child(gap)
	var b := _button("Гигантский слалом", true)
	b.pressed.connect(func() -> void: start_race.emit())
	v.add_child(b)
	b = _button("Свободный спуск")
	b.pressed.connect(func() -> void: start_free.emit())
	v.add_child(b)
	weather_btn = _button("Погода: " + WEATHER[0])
	weather_btn.pressed.connect(func() -> void:
		weather = (weather + 1) % 3
		weather_btn.text = "Погода: " + WEATHER[weather]
		weather_changed.emit(weather))
	v.add_child(weather_btn)
	quality_btn = _button("Графика: " + QUALITY[quality])
	quality_btn.pressed.connect(func() -> void:
		set_quality((quality + 1) % 3)
		quality_changed.emit(quality))
	v.add_child(quality_btn)
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		b = _button("Выход")
		b.pressed.connect(func() -> void: get_tree().quit())
		v.add_child(b)
	_place(v, menu, Control.PRESET_CENTER_LEFT, Vector2(90, 0))
	var h := _label("A D — повороты    W — толчок и стойка    S — плуг, с поворотом — резкое торможение\nПробел — прыжок (удерживать)    C — камера    R — вернуться на трассу    Esc — пауза", 18)
	if OS.has_feature("mobile"):
		h.text = "Ведите пальцем по левой половине экрана — повороты. Кнопки справа: стойка, тормоз, прыжок.\nТормоз вместе с поворотом — резкая остановка."
	_place(h, menu, Control.PRESET_BOTTOM_LEFT, Vector2(90, -36))


func set_quality(i: int) -> void:
	quality = i
	quality_btn.text = "Графика: " + QUALITY[i]


func _build_game() -> void:
	game = _full()
	var sp := HBoxContainer.new()
	sp.add_theme_constant_override("separation", 10)
	l_speed = _label("0", 92)
	l_speed.custom_minimum_size.x = 170
	l_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sp.add_child(l_speed)
	var unit := _label("км/ч", 26)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	unit.custom_minimum_size.y = 52
	sp.add_child(unit)
	_place(sp, game, Control.PRESET_BOTTOM_RIGHT, Vector2(-44, -52))
	l_info = _label("", 18)
	l_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(l_info, game, Control.PRESET_BOTTOM_RIGHT, Vector2(-44, -28))
	l_time = _label("0:00.00", 46)
	_place(l_time, game, Control.PRESET_TOP_LEFT, Vector2(44, 28))
	l_gates = _label("", 22)
	_place(l_gates, game, Control.PRESET_TOP_LEFT, Vector2(46, 90))
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(420, 6)
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", _style(Color(0.05, 0.12, 0.22, 0.35), 3, 0))
	bar.add_theme_stylebox_override("fill", _style(RED, 3, 0))
	_place(bar, game, Control.PRESET_CENTER_TOP, Vector2(0, 40))
	l_msg = _label("", 38)
	l_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(l_msg, game, Control.PRESET_CENTER_TOP, Vector2(0, 110))
	l_count = _label("", 170)
	l_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(l_count, game, Control.PRESET_CENTER, Vector2(0, -120))
	# Сенсорное управление
	touch_box = _full()
	touch_box.reparent(game)
	touch_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_box.visible = DisplayServer.is_touchscreen_available()
	var i := 0
	for d: Array in [["tuck", "Стойка"], ["brake", "Тормоз"], ["jump", "Прыжок"]]:
		var b := Button.new()
		b.text = d[1]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 110)
		b.add_theme_font_size_override("font_size", 24)
		b.add_theme_stylebox_override("normal", _style(Color(0.05, 0.12, 0.22, 0.45), 16, 10))
		b.add_theme_stylebox_override("pressed", _style(Color(0.84, 0.09, 0.12, 0.8), 16, 10))
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(b, touch_box, Control.PRESET_BOTTOM_RIGHT, Vector2(-44 - i * 166, -170))
		b.set_meta("k", d[0])
		i += 1
	var pb := Button.new()
	pb.text = "II"
	pb.focus_mode = Control.FOCUS_NONE
	pb.custom_minimum_size = Vector2(70, 60)
	pb.add_theme_stylebox_override("normal", _style(Color(0.05, 0.12, 0.22, 0.45), 12, 10))
	pb.pressed.connect(func() -> void: pause_pressed.emit())
	_place(pb, touch_box, Control.PRESET_TOP_RIGHT, Vector2(-34, 28))


# Сенсорный ввод: левая половина — руль, справа кнопки
var _steer_id := -1
var _steer_x := 0.0
var _btn_ids := {}

func _input(e: InputEvent) -> void:
	if not game.visible or get_tree().paused:
		return
	if e is InputEventScreenTouch:
		touch_box.visible = true
		if e.pressed:
			for b in touch_box.get_children():
				if b.has_meta("k") and (b as Control).get_global_rect().grow(10).has_point(e.position):
					_btn_ids[e.index] = b.get_meta("k")
					touch[b.get_meta("k")] = true
					return
			if e.position.x < root.size.x * 0.5:
				_steer_id = e.index
				_steer_x = e.position.x
		else:
			if _btn_ids.has(e.index):
				touch[_btn_ids[e.index]] = false
				_btn_ids.erase(e.index)
			if e.index == _steer_id:
				_steer_id = -1
				touch_steer = 0.0
	elif e is InputEventScreenDrag and e.index == _steer_id:
		touch_steer = clampf((e.position.x - _steer_x) / 130.0, -1.0, 1.0)


func _panel(title: String) -> Array:
	var c := _full()
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.09, 0.16, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(dim)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	var t := _label(title, 60)
	v.add_child(t)
	return [c, v, t]


func _build_pause() -> void:
	var p := _panel("Пауза")
	pause = p[0]
	var b := _button("Продолжить", true)
	b.pressed.connect(func() -> void: resume.emit())
	p[1].add_child(b)
	b = _button("В меню")
	b.pressed.connect(func() -> void: to_menu.emit())
	p[1].add_child(b)
	_place(p[1], pause, Control.PRESET_CENTER, Vector2.ZERO)


func _build_result() -> void:
	var p := _panel("Финиш")
	result = p[0]
	res_title = p[2]
	res_body = _label("", 26)
	p[1].add_child(res_body)
	var b := _button("Ещё раз", true)
	b.pressed.connect(func() -> void: resume.emit())
	p[1].add_child(b)
	b = _button("В меню")
	b.pressed.connect(func() -> void: to_menu.emit())
	p[1].add_child(b)
	_place(p[1], result, Control.PRESET_CENTER, Vector2.ZERO)


func show_screen(n: String) -> void:
	load_box.visible = n == "load"
	menu.visible = n == "menu"
	game.visible = n in ["game", "pause"]
	pause.visible = n == "pause"
	result.visible = n == "result"
	touch_steer = 0.0
	for k: String in touch:
		touch[k] = false
	var scr: Control = {"menu": menu, "pause": pause, "result": result}.get(n)
	if scr:
		var btns := scr.find_children("*", "Button", true, false)
		if not btns.is_empty():
			btns[0].grab_focus()


static func fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


func message(t: String, sec := 1.8) -> void:
	l_msg.text = t
	msg_t = sec


func _process(dt: float) -> void:
	if msg_t > 0.0:
		msg_t -= dt
		l_msg.modulate.a = clampf(msg_t * 2.5, 0.0, 1.0)
	else:
		l_msg.text = ""
	fade.color.a = move_toward(fade.color.a, 0.0, dt * 1.6)
