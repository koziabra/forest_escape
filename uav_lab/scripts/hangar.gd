extends Node3D
## Ангар-конструктор: 3D-модель в центре, слева настройки, справа расчёт

signal fly(d: Dictionary)

const P := preload("res://scripts/parts.gd")
const D := preload("res://scripts/design.gd")
const Model := preload("res://scripts/model.gd")
const L := preload("res://scripts/lib.gd")
const SAVE := "user://designs.json"

var d: Dictionary
var model: Node3D
var cam: Camera3D
var pivot: Node3D
var list: VBoxContainer
var stats: VBoxContainer
var tabs: VBoxContainer
var tab := 0
var saved := {}
var yaw := .7
var pitch := .38
var zoom := 1.0
var size_m := 1.0
var _drag := {}
var _pinch := 0.0
var _dirty := false
var _spin := true
var rig: Node3D
var popup: PanelContainer
var pop_box: VBoxContainer
const ACC := Color(1, .52, .16)

func open(design: Dictionary) -> void:
	d = design
	_load()
	_stage()
	_view(int(d.frame))
	_ui()
	_rebuild()

func _load() -> void:
	if FileAccess.file_exists(SAVE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if j is Dictionary: saved = j

func _save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(saved))

static func clean(x: Dictionary) -> Dictionary:
	var o := P.defaults()
	for t in P.TABS:
		for p in t[1]:
			var v = x.get(p.k)
			if not (v is float or v is int): continue
			if p.has("o"): o[p.k] = clampi(int(v), 0, p.o.size() - 1)
			elif p.has("c"): o[p.k] = clampi(int(v), 0, P.COLORS.size() - 1)
			else: o[p.k] = clampf(float(v), p.a, p.b)
	return o

func _stage() -> void:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(.022, .025, .03)
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(.75, .8, .9)
	sm.sky_horizon_color = Color(.12, .13, .16)
	sm.ground_bottom_color = Color(.03, .03, .035)
	sm.ground_horizon_color = Color(.12, .13, .16)
	sm.sky_curve = .5
	var sk := Sky.new()
	sk.sky_material = sm
	e.sky = sk
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = .7
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.15
	e.glow_enabled = true
	e.glow_intensity = .4
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Color(.022, .025, .03)
	e.fog_depth_begin = 7
	e.fog_depth_end = 26
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	var k := DirectionalLight3D.new()
	k.rotation_degrees = Vector3(-52, -38, 0)
	k.light_color = Color(1, .93, .84)
	k.light_energy = 1.0
	k.shadow_enabled = true
	k.directional_shadow_max_distance = 22
	k.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	rig = Node3D.new()
	add_child(rig)
	rig.add_child(k)
	var r := DirectionalLight3D.new()
	r.rotation_degrees = Vector3(-18, 145, 0)
	r.light_color = Color(.55, .7, 1)
	r.light_energy = 1.2
	rig.add_child(r)
	pivot = Node3D.new()
	add_child(pivot)
	L.add(self, L.box(60, .1, 60), L.mat("concrete", Color(.11, .115, .125), .75, 0, .13), Vector3(0, -.05, 0))
	cam = Camera3D.new()
	cam.fov = 38
	cam.near = .02
	add_child(cam)
	cam.current = true

func _rebuild() -> void:
	_dirty = false
	var s := D.compute(d)
	if model: model.queue_free()
	model = Model.new()
	pivot.add_child(model)
	model.build(d, s)
	size_m = s.extent.length()
	# ставим на пол: масштаб сцены подгоняем под размер аппарата
	var k: float = (1.3 if s.plane else 1.6) / size_m
	model.scale = Vector3.ONE * k
	var lo := 1e9
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var ab := (model.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		lo = minf(lo, ab.position.y)
	pivot.position.y = -lo * k + (.02 if not s.plane else .45)
	_stats(s)

func _process(dt: float) -> void:
	if _dirty: _rebuild()
	if _spin and _drag.is_empty(): yaw += dt * .12
	var c := pivot.position + Vector3(0, .1, 0)
	var dist := 4.9 * zoom
	cam.position = c + Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * dist
	cam.position.y = maxf(cam.position.y, .06)
	cam.look_at(c)
	var vs := get_viewport().get_visible_rect().size
	cam.h_offset = -(480.0 - 262.0) * .5 / vs.y * 2.0 * tan(deg_to_rad(19)) * dist
	if model:
		var w := PackedFloat64Array()
		var a := []
		for i in model.rotors.size(): w.append(1.2 if model.s.prop else .25); a.append(true)
		var t := Time.get_ticks_msec() / 1000.0
		model.animate(dt, w, a, sin(t * 1.3) * .5, sin(t * .9) * .5, sin(t * .7) * .5, t)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed: _drag[e.index] = e.position
		else: _drag.erase(e.index)
		_pinch = 0
		_spin = false
	elif e is InputEventScreenDrag and _drag.has(e.index):
		_drag[e.index] = e.position
		if _drag.size() == 1:
			yaw += e.relative.x * .007
			pitch = clampf(pitch + e.relative.y * .005, -.05, 1.45)
		elif _drag.size() == 2:
			var v: Array = _drag.values()
			var l: float = v[0].distance_to(v[1])
			if _pinch > 0: zoom = clampf(zoom * _pinch / l, .3, 2.2)
			_pinch = l
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = maxf(zoom * .92, .3)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(zoom * 1.08, 2.2)

# ------------------------------------------------------------------ интерфейс
static func sb(c: Color, m := 10, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(5)
	s.set_content_margin_all(m)
	if border.a > 0:
		s.border_color = border
		s.set_border_width_all(1)
	return s

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	t.set_stylebox("normal", "Button", sb(Color(.13, .145, .165)))
	t.set_stylebox("hover", "Button", sb(Color(.17, .19, .215)))
	t.set_stylebox("pressed", "Button", sb(Color(.30, .17, .08), 10, ACC))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_pressed_color", "Button", Color(1, .8, .6))
	t.set_stylebox("panel", "PanelContainer", sb(Color(.045, .052, .062, .93), 12))
	var g := sb(Color(.2, .22, .25), 0)
	g.content_margin_top = 3
	g.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", g)
	var h := sb(ACC, 0)
	h.content_margin_top = 3
	h.content_margin_bottom = 3
	t.set_stylebox("grabber_area", "HSlider", h)
	t.set_stylebox("grabber_area_highlight", "HSlider", h)
	var im := Image.create(28, 28, false, Image.FORMAT_RGBA8)
	for y in 28:
		for x in 28:
			var r := Vector2(x - 13.5, y - 13.5).length()
			im.set_pixel(x, y, Color(.97, .95, .92, clampf(13.0 - r, 0, 1)))
	var tx := ImageTexture.create_from_image(im)
	for n in ["grabber", "grabber_highlight", "grabber_disabled"]: t.set_icon(n, "HSlider", tx)
	return t

func _ui() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme()
	cl.add_child(root)
	var left := PanelContainer.new()
	left.anchor_bottom = 1
	left.offset_right = 480
	root.add_child(left)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	left.add_child(hb)
	tabs = VBoxContainer.new()
	tabs.custom_minimum_size.x = 118
	tabs.add_theme_constant_override("separation", 5)
	hb.add_child(tabs)
	var bg := ButtonGroup.new()
	for i in P.TABS.size():
		var b := Button.new()
		b.text = P.TABS[i][0]
		b.toggle_mode = true
		b.button_group = bg
		b.button_pressed = i == tab
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): tab = i; _list())
		tabs.add_child(b)
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.scroll_deadzone = 14
	hb.add_child(sc)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	sc.add_child(list)
	var right := PanelContainer.new()
	right.anchor_left = 1
	right.anchor_right = 1
	right.anchor_bottom = 1
	right.offset_left = -262
	root.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right.add_child(rv)
	var ct := Button.new()
	ct.text = "Каталог БПЛА"
	ct.custom_minimum_size.y = 46
	ct.add_theme_stylebox_override("normal", sb(Color(.30, .17, .08), 10, ACC))
	ct.pressed.connect(_catalog)
	rv.add_child(ct)
	var pr := Button.new()
	pr.text = "Мои проекты"
	pr.custom_minimum_size.y = 42
	pr.pressed.connect(_projects)
	rv.add_child(pr)
	var sc2 := ScrollContainer.new()
	sc2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rv.add_child(sc2)
	stats = VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("separation", 3)
	sc2.add_child(stats)
	var go := Button.new()
	go.text = "НА ПОЛИГОН"
	go.custom_minimum_size.y = 64
	go.add_theme_font_size_override("font_size", 22)
	go.add_theme_stylebox_override("normal", sb(Color(.78, .32, .06)))
	go.add_theme_stylebox_override("hover", sb(Color(.88, .38, .08)))
	go.pressed.connect(func():
		saved["__last"] = d
		_save()
		fly.emit(d))
	rv.add_child(go)
	popup = PanelContainer.new()
	popup.visible = false
	popup.set_anchors_preset(Control.PRESET_CENTER)
	popup.custom_minimum_size = Vector2(620, 520)
	popup.position = Vector2(-310, -260)
	popup.add_theme_stylebox_override("panel", sb(Color(.06, .07, .083, .99), 16, Color(1, 1, 1, .15)))
	popup.anchor_left = .5; popup.anchor_right = .5; popup.anchor_top = .5; popup.anchor_bottom = .5
	popup.offset_left = -310; popup.offset_right = 310; popup.offset_top = -270; popup.offset_bottom = 270
	root.add_child(popup)
	_list()

func _put(k: String, v) -> void:
	d[k] = v
	_dirty = true

## Новая схема: подбирает под неё рабочие размеры, моторы, питание и заряд;
## окраска, камера и полигон остаются от игрока
func _frame(i: int) -> void:
	var old := int(d.frame)
	if i == old: return
	if not (i in P.MR and old in P.MR and P.MOTORS[i] == P.MOTORS[old]):
		for n: String in P.PRESETS:
			var base := P.preset(n)
			if int(base.frame) != i: continue
			for t in P.TABS:
				if t[0] in ["Камера", "Окраска", "Полигон"]: continue
				for p in t[1]: d[p.k] = base[p.k]
			break
	_view(i)
	_put("frame", i)

## Самолёты показываем сзади-сбоку, чтобы было видно мотор
func _view(i: int) -> void:
	yaw = 2.45 if i in P.FW else .7
	rig.rotation.y = .7 - yaw      # свет всегда со стороны зрителя

func _list() -> void:
	for c in list.get_children(): c.queue_free()
	var plane := int(d.frame) in P.FW
	if tab == 1 and not plane:
		_note("Крыло есть только у самолётных схем. Выбери любую из них во вкладке «Рама».")
		return
	if tab == 3 and int(d.eng) == 3:
		_note("У турбореактивного двигателя нет винта.")
		return
	for p in P.TABS[tab][1]:
		if not P.visible(p, d): continue
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		list.add_child(v)
		var h := HBoxContainer.new()
		v.add_child(h)
		var l := Label.new()
		l.text = p.n
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_color_override("font_color", Color(.78, .81, .85))
		h.add_child(l)
		if p.has("c"): _colors(v, p)
		elif p.has("o"): _options(v, p)
		else: _slider(v, h, p)

func _note(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(l)

func _fmt(p: Dictionary) -> String:
	var v: float = d[p.k]
	var dec := 0 if p.s >= 1 else (1 if absf(p.s * 10.0 - roundf(p.s * 10.0)) < .001 else 2)
	return ("%." + str(dec) + "f") % v + (" " + p.u if p.u != "" else "")

func _slider(v: Control, h: Control, p: Dictionary) -> void:
	var val := Label.new()
	val.text = _fmt(p)
	h.add_child(val)
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	v.add_child(r)
	var s := HSlider.new()
	s.min_value = p.a
	s.max_value = p.b
	s.step = p.s
	s.exp_edit = p.a > 0 and p.b / p.a > 25.0
	s.value = d[p.k]
	s.custom_minimum_size.y = 38
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(func(x):
		_put(p.k, x)
		val.text = _fmt(p))
	for q in [-1, 1]:
		var b := Button.new()
		b.text = "-" if q < 0 else "+"
		b.custom_minimum_size = Vector2(38, 38)
		b.pressed.connect(func(): s.value += p.s * q)
		if q > 0: r.add_child(s)
		r.add_child(b)

func _options(v: Control, p: Dictionary) -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	v.add_child(g)
	var bg := ButtonGroup.new()
	for i in p.o.size():
		var b := Button.new()
		b.text = p.o[i]
		b.toggle_mode = true
		b.button_group = bg
		b.button_pressed = int(d[p.k]) == i
		b.custom_minimum_size.y = 42
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			if p.k == "frame": _frame(i)
			else: _put(p.k, i)
			_list.call_deferred())
		g.add_child(b)

func _colors(v: Control, p: Dictionary) -> void:
	var g := GridContainer.new()
	g.columns = 6
	v.add_child(g)
	for i in P.COLORS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(48, 42)
		var on := int(d[p.k]) == i
		for st in ["normal", "hover", "pressed"]:
			var x := sb(P.COLORS[i], 4, Color.WHITE if on else Color(1, 1, 1, .12))
			if on: x.set_border_width_all(3)
			b.add_theme_stylebox_override(st, x)
		b.pressed.connect(func():
			_put(p.k, i)
			_list.call_deferred())
		g.add_child(b)

func _row(a: String, b: String, c := Color(.95, .96, .97)) -> void:
	var h := HBoxContainer.new()
	stats.add_child(h)
	var l := Label.new()
	l.text = a
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color(.62, .66, .71))
	h.add_child(l)
	var r := Label.new()
	r.text = b
	r.add_theme_font_size_override("font_size", 15)
	r.add_theme_color_override("font_color", c)
	h.add_child(r)

func _kg(m: float) -> String: return "%d г" % roundi(m * 1000) if m < 1.0 else "%.2f кг" % m

func _stats(s: Dictionary) -> void:
	for c in stats.get_children(): c.queue_free()
	for w in s.warn:
		var l := Label.new()
		l.text = w
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", Color(1, .62, .35))
		l.add_theme_stylebox_override("normal", sb(Color(.32, .11, .03, .6), 7))
		stats.add_child(l)
	_row("Взлётная масса", _kg(s.mass))
	_row("Тяга / вес", "%.2f" % s.twr, Color(1, .5, .3) if s.twr < (1.3 if not s.plane else .25) else Color(.6, .95, .65))
	_row("Общая тяга", "%.1f кгс" % (s.fmax * s.neff / 9.81))
	if s.plane:
		_row("Скорость сваливания", "%d км/ч" % (s.v_stall * 3.6))
		_row("Крейсерская", "%d км/ч" % (s.vcruise * 3.6))
	else: _row("Газ висения", "%d %%" % (s.hover * 100))
	_row("Макс. скорость", "%d км/ч" % (s.vtop * 3.6))
	_row("Время полёта", "%.1f мин" % (s.time / 60) if s.time < 7200 else "%.1f ч" % (s.time / 3600))
	if s.prop:
		_row("Обороты винта", "%d" % s.rpm)
		_row("Скорость концов", "%.2f Маха" % s.mach, Color(1, .5, .3) if s.mach > .85 else Color.WHITE)
	if s.eng <= 1:
		_row("Ток на мотор", "%d А" % s.imot)
		_row("Батарея", "%.1f В, до %d А" % [s.vfull, s.imax_b])
	if s.plane:
		_row("Качество K", "%.1f" % s.ld)
		_row("Удлинение", "%.1f" % s.ar)
		_row("Нагрузка на крыло", "%.1f кг/м²" % (s.mass / s.sw))
		_row("Предел перегрузки", "%.0f g" % s.glim if s.glim < 100 else "> 100 g")
	stats.add_child(HSeparator.new())
	for k in s.parts:
		if s.parts[k] > 0: _row(k, _kg(s.parts[k]))

## Загружает аппарат, оставляя настройки полигона как есть
func _use(x: Dictionary) -> void:
	var env := {}
	for p in P.TABS[-1][1]: env[p.k] = d[p.k]
	d = clean(x)
	d.merge(env, true)
	_view(int(d.frame))
	popup.visible = false
	_kind = ""
	_dirty = true
	_list()

func _popup_size(w: float, h: float) -> void:
	popup.custom_minimum_size = Vector2(w, h)
	popup.offset_left = -w * .5
	popup.offset_right = w * .5
	popup.offset_top = -h * .5
	popup.offset_bottom = h * .5

func _catalog() -> void:
	if popup.visible and _kind == "cat":
		popup.visible = false
		return
	_kind = "cat"
	for c in popup.get_children(): c.queue_free()
	_popup_size(940, 670)
	var v := VBoxContainer.new()
	popup.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var tl := Label.new()
	tl.text = "Каталог: %d готовых аппаратов" % P.PRESETS.size()
	tl.add_theme_font_size_override("font_size", 21)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tl)
	var x := Button.new()
	x.text = "Закрыть"
	x.custom_minimum_size.y = 42
	x.pressed.connect(func(): popup.visible = false)
	h.add_child(x)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.scroll_deadzone = 14
	v.add_child(sc)
	var g := VBoxContainer.new()
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("separation", 6)
	sc.add_child(g)
	for i in P.CATS.size():
		var l := Label.new()
		l.text = P.CATS[i]
		l.add_theme_color_override("font_color", ACC)
		g.add_child(l)
		var gr := GridContainer.new()
		gr.columns = 3
		gr.add_theme_constant_override("h_separation", 6)
		gr.add_theme_constant_override("v_separation", 6)
		g.add_child(gr)
		for n: String in P.PRESETS:
			if P.PRESETS[n]._c != i: continue
			var b := Button.new()
			b.text = n + "\n" + P.PRESETS[n]._d
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 14)
			b.clip_text = true
			b.custom_minimum_size = Vector2(0, 62)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.mouse_filter = Control.MOUSE_FILTER_PASS
			b.pressed.connect(func(): _use(P.preset(n)))
			gr.add_child(b)
	popup.visible = true

var _kind := ""
func _projects() -> void:
	if popup.visible and _kind == "proj":
		popup.visible = false
		return
	_kind = "proj"
	_popup_size(620, 540)
	for c in popup.get_children(): c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	popup.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var e := LineEdit.new()
	e.placeholder_text = "Название проекта"
	e.max_length = 24
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.custom_minimum_size.y = 44
	h.add_child(e)
	var sv := Button.new()
	sv.text = "Сохранить текущий"
	sv.pressed.connect(func():
		var n := e.text.strip_edges()
		if n == "" or n == "__last": n = "Проект %d" % (saved.size() + 1)
		saved[n] = d.duplicate()
		_save()
		popup.visible = false
		_projects())
	h.add_child(sv)
	var x := Button.new()
	x.text = "Закрыть"
	x.pressed.connect(func(): popup.visible = false)
	h.add_child(x)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := VBoxContainer.new()
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(g)
	var item := func(n: String, get_d: Callable, own: bool):
		var r := HBoxContainer.new()
		g.add_child(r)
		var b := Button.new()
		b.text = n
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 46
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_use(get_d.call()))
		r.add_child(b)
		if own:
			var del := Button.new()
			del.text = "Удалить"
			del.pressed.connect(func():
				saved.erase(n)
				_save()
				r.queue_free())
			r.add_child(del)
	if saved.size() - int(saved.has("__last")) == 0:
		var em := Label.new()
		em.text = "Пока пусто. Собери аппарат и сохрани его здесь."
		g.add_child(em)
	for n in saved:
		if n != "__last": item.call(n, func(): return saved[n], true)
	popup.visible = true
