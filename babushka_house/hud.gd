class_name Hud
extends CanvasLayer
# Минимальный интерфейс: зерно/виньетка, стик, кнопка фонарика, затемнение на старте.

var player: Player
var root: Control
var ring: Panel
var knob: Panel
var btn: Button
var black: ColorRect
var title: Label
var sub: Label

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
	btn = Button.new()
	btn.text = "Фонарь"
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 17)
	btn.add_theme_color_override("font_color", Color(1, 0.93, 0.8, 0.75))
	for st in ["normal", "hover", "pressed"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(1, 0.9, 0.7, 0.16 if st == "pressed" else 0.06)
		s.border_color = Color(1, 0.93, 0.8, 0.22)
		s.set_border_width_all(2)
		s.set_corner_radius_all(48)
		btn.add_theme_stylebox_override(st, s)
	btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn.offset_left = -150
	btn.offset_top = -150
	btn.offset_right = -54
	btn.offset_bottom = -54
	btn.visible = DisplayServer.is_touchscreen_available()
	btn.mouse_filter = Control.MOUSE_FILTER_IGNORE   # касание ловит player.gd
	root.add_child(btn)
	black = ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(black)
	title = _label("Бабушкин дом", 46, 0.9)
	sub = _label("\n\n\n\nЛучше играть в наушниках", 18, 0.45)

func reveal() -> void:
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(black, "color:a", 0.0, 3.5).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(title, "modulate:a", 0.0, 2.4)
	tw.parallel().tween_property(sub, "modulate:a", 0.0, 1.4)
	tw.tween_callback(func(): black.visible = false)

func torch_state(on: bool) -> void:
	btn.modulate.a = 1.0 if on else 0.55

func stick_show(o: Vector2, v: Vector2) -> void:
	ring.visible = true
	knob.visible = true
	ring.position = o - ring.size * 0.5
	knob.position = o + v * 60.0 - knob.size * 0.5

func stick_hide() -> void:
	ring.visible = false
	knob.visible = false
