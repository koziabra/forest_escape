class_name Hud
extends CanvasLayer
# Интерфейс: зерно/виньетка, стик, кнопки фонаря и действия, мысли героя, цель, затемнения с надписью.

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
var goal_l: Label         # что делать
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
	goal_l = _text(19, Color(0.80, 0.76, 0.68, 0.85))
	goal_l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	goal_l.offset_top = 22
	goal_l.offset_bottom = 60
	black = ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(black)
	title = _label("Бабушкин дом", 46, 0.9)
	sub = _label("\n\n\n\nЛучше играть в наушниках", 18, 0.45)
	act_btn = _button("", 22, 14, 0.16)
	act_btn.set_anchors_preset(Control.PRESET_CENTER)
	act_btn.offset_left = -170
	act_btn.offset_right = 170
	act_btn.offset_top = 96
	act_btn.offset_bottom = 160
	act_btn.visible = false
	root.add_child(act_btn)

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

func goal(t: String) -> void:
	goal_l.text = t

func action(t: String) -> void:
	act_btn.visible = t != ""
	act_btn.text = t if DisplayServer.is_touchscreen_available() else "[E]  " + t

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
