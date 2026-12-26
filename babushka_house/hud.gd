class_name Hud
extends CanvasLayer
# Интерфейс: зерно/виньетка, стик, фонарь, знак руки (можно что-то сделать), мысли героя, затемнения с надписью.

var player: Player
var root: Control
var ring: Panel
var knob: Panel
var btn: Button
var black: ColorRect
var title: Label
var sub: Label
var act_btn: Button
var cap: Label            # мысли героя
var act_name := ""        # что сделает рука (на экране не пишется)
var menu_btn: Button      # пауза (на телефоне)
var hand: Control
var cap_tw: Tween
var sheet: Panel          # записка
var black_tw: Tween

func _circle(d: float, fill: Color, line: Color) -> Panel:
	var p := Panel.new()
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = line
	s.set_border_width_all(2)
	s.set_corner_radius_all(int(d / 2))
	p.add_theme_stylebox_override("panel", s)
	p.size = Vector2(d, d)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = false
	root.add_child(p)
	return p

func _label(txt: String, sz: int, a: float) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(0.75, 0.70, 0.62, a))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.add_child(l)
	return l

func _ready() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var post := ColorRect.new()
	post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/post.gdshader")
	post.material = m
	root.add_child(post)
	ring = _circle(170, Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.13))
	knob = _circle(64, Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.18))
	btn = _button("Фонарь", 17, 48, 0.06)
	btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn.offset_left = -150
	btn.offset_top = -150
	btn.offset_right = -54
	btn.offset_bottom = -54
	btn.visible = false
	root.add_child(btn)
	cap = _text(25, Color(0.93, 0.90, 0.84))
	cap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	cap.offset_left = 220
	cap.offset_right = -220
	cap.offset_top = -150
	cap.offset_bottom = -34
	menu_btn = _button("", 10, 30, 0.02)
	menu_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	menu_btn.offset_left = -92
	menu_btn.offset_right = -36
	menu_btn.offset_top = 26
	menu_btn.offset_bottom = 82
	menu_btn.draw.connect(func():
		for x in [22.0, 34.0]:
			menu_btn.draw_line(Vector2(x, 18), Vector2(x, 38), Color(1, 0.93, 0.8, 0.45), 4.0, true))
	menu_btn.visible = false
	root.add_child(menu_btn)
	black = ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(black)
	title = _label("", 46, 0.9)
	sub = _label("", 18, 0.45)
	title.add_theme_font_override("font", Menu.face())
	title.add_theme_font_size_override("font_size", 54)
	act_btn = _button("", 22, 14, 0.16)
	act_btn.set_anchors_preset(Control.PRESET_CENTER)
	hand = Control.new()
	hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hand.draw.connect(_draw_hand)
	act_btn.add_child(hand)
	act_btn.visible = false
	root.add_child(act_btn)

# раскрытая ладонь
func _draw_hand() -> void:
	var c := hand.size * 0.5
	var k := Color(1, 0.94, 0.84, 0.88)
	hand.draw_circle(c, 37, Color(0.04, 0.03, 0.02, 0.42))
	hand.draw_arc(c, 37, 0, TAU, 48, Color(1, 0.93, 0.8, 0.28), 2.0, true)
	var ln := func(a: Vector2, b: Vector2, wd: float):
		hand.draw_line(c + a, c + b, k, wd, true)
		hand.draw_circle(c + a, wd * 0.5, k)
		hand.draw_circle(c + b, wd * 0.5, k)
	ln.call(Vector2(-7.5, 1), Vector2(-10.5, -13), 4.6)
	ln.call(Vector2(-2.3, -1), Vector2(-3.4, -18), 4.8)
	ln.call(Vector2(3.0, -1), Vector2(3.8, -17), 4.8)
	ln.call(Vector2(8.0, 1), Vector2(10.6, -11), 4.4)
	ln.call(Vector2(-6.5, 11), Vector2(-15.5, 1), 5.0)
	hand.draw_colored_polygon(PackedVector2Array([c + Vector2(-9.8, 0), c + Vector2(10.2, 0), c + Vector2(10.0, 9), c + Vector2(5.5, 18), c + Vector2(-4.5, 18), c + Vector2(-9.0, 12)]), k)


func _button(txt: String, sz: int, rad: int, a: float) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE   # касание ловит player.gd
	b.add_theme_font_size_override("font_size", sz)
	b.add_theme_color_override("font_color", Color(1, 0.93, 0.8, 0.85))
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.10, 0.08, 0.06, 0.45) if a > 0.1 else Color(1, 0.9, 0.7, a)
	s.border_color = Color(1, 0.93, 0.8, 0.30)
	s.set_border_width_all(2)
	s.set_corner_radius_all(rad)
	b.add_theme_stylebox_override("normal", s)
	return b

func _text(sz: int, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 7)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l

# мысль героя внизу экрана
func say(t: String, dur := 0.0) -> void:
	if cap_tw:
		cap_tw.kill()
	cap.text = t
	cap.add_theme_color_override("font_color", Color(0.93, 0.90, 0.84))
	cap.modulate.a = 0.0
	cap_tw = create_tween()
	cap_tw.tween_property(cap, "modulate:a", 1.0, 0.35)
	cap_tw.tween_interval(dur if dur > 0.0 else 2.2 + t.length() * 0.055)
	cap_tw.tween_property(cap, "modulate:a", 0.0, 0.9)

# чужой голос — другим цветом
func voice(t: String, dur := 4.0) -> void:
	say(t, dur)
	cap.add_theme_color_override("font_color", Color(0.86, 0.42, 0.34))

# лист бумаги поверх экрана; пустая строка — убрать
func paper(t: String) -> void:
	if sheet == null:
		sheet = Panel.new()
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.80, 0.74, 0.60)
		s.border_color = Color(0.45, 0.36, 0.24, 0.8)
		s.set_border_width_all(3)
		s.shadow_color = Color(0, 0, 0, 0.7)
		s.shadow_size = 26
		sheet.add_theme_stylebox_override("panel", s)
		sheet.set_anchors_preset(Control.PRESET_CENTER)
		sheet.offset_left = -270; sheet.offset_right = 270
		sheet.offset_top = -318; sheet.offset_bottom = 66
		sheet.pivot_offset = Vector2(270, 192)
		sheet.rotation = -0.02
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := Label.new()
		l.name = "l"
		l.add_theme_font_size_override("font_size", 21)
		l.add_theme_color_override("font_color", Color(0.13, 0.10, 0.20))
		l.add_theme_constant_override("line_spacing", 3)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 30)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sheet.add_child(l)
		root.add_child(sheet)
		root.move_child(sheet, black.get_index())
	if t != "":
		(sheet.get_node("l") as Label).text = t
	sheet.visible = true
	var tw := create_tween()
	tw.tween_property(sheet, "modulate:a", 1.0 if t != "" else 0.0, 0.4).from(0.0 if t != "" else 1.0)
	if t == "":
		tw.tween_callback(func(): sheet.visible = false)

# рука на экране: здесь можно что-то сделать. words — показать надпись (для кнопок на чёрном экране)
func action(t: String, words := false) -> void:
	act_name = t
	act_btn.visible = t != ""
	act_btn.text = t if words else ""
	hand.visible = not words
	(act_btn.get_theme_stylebox("normal") as StyleBoxFlat).bg_color.a = 0.45 if words else 0.0
	(act_btn.get_theme_stylebox("normal") as StyleBoxFlat).border_color.a = 0.30 if words else 0.0
	var h := Vector2(170, 32) if words else Vector2(42, 42)
	act_btn.offset_left = -h.x
	act_btn.offset_right = h.x
	act_btn.offset_top = 128 - h.y
	act_btn.offset_bottom = 128 + h.y


# затемнение с надписью: a = 1 — чёрный экран
func fade(a: float, dur: float, big := "", small := "") -> void:
	if black_tw:
		black_tw.kill()
	black.visible = true
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if a > 0.5:
		title.text = big
		sub.text = "" if small == "" else "\n\n\n\n" + small
		title.modulate.a = 0.0
		sub.modulate.a = 0.0
	black_tw = create_tween()
	if a > 0.5:
		black_tw.tween_property(black, "color:a", 1.0, dur)
		black_tw.tween_property(title, "modulate:a", 1.0, 0.8)
		black_tw.parallel().tween_property(sub, "modulate:a", 1.0, 1.2)
	else:
		black_tw.tween_property(title, "modulate:a", 0.0, 0.7)
		black_tw.parallel().tween_property(sub, "modulate:a", 0.0, 0.7)
		black_tw.tween_property(black, "color:a", 0.0, dur).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		black_tw.tween_callback(func(): black.visible = false)
	await black_tw.finished

func reveal() -> void:
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(black, "color:a", 0.0, 3.5).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(title, "modulate:a", 0.0, 2.4)
	tw.parallel().tween_property(sub, "modulate:a", 0.0, 1.4)
	tw.tween_callback(func(): black.visible = false)

# игра идёт: на телефоне видна кнопка паузы
func playing(on: bool) -> void:
	menu_btn.visible = on and DisplayServer.is_touchscreen_available()


func torch_state(on: bool, has := true) -> void:
	btn.visible = has and DisplayServer.is_touchscreen_available()
	btn.modulate.a = 1.0 if on else 0.55

func stick_show(o: Vector2, v: Vector2) -> void:
	ring.visible = true
	knob.visible = true
	ring.position = o - ring.size * 0.5
	knob.position = o + v * 60.0 - knob.size * 0.5

func stick_hide() -> void:
	ring.visible = false
	knob.visible = false
