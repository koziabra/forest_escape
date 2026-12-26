extends Node3D
## Ангар: сборка машины из деталей по сетке 1 м.

const Parts := preload("res://parts.gd")
const Track := preload("res://track.gd")
const Vehicle := preload("res://vehicle.gd")
const LIM_X := 8
const LIM_Y := 7
const LIM_Z := 10

signal test_requested(spot)
signal settings_changed

## Общие настройки игры (меню «Мир и графика»).
var opts := {q = 1, hour = 0, wind = 1, sea = 1, hostile = 0, god = 0}
const OPTS := [["q", "Графика", ["Низкая", "Средняя", "Высокая"]], ["hour", "Время", ["День", "Закат", "Пасмурно", "Ночь"]], ["wind", "Ветер", ["Штиль", "Слабый", "Сильный"]], ["sea", "Море", ["Спокойное", "Волны", "Шторм"]], ["hostile", "Мишени стреляют в ответ", ["Нет", "Да"]], ["god", "Бесконечные ресурсы, без поломок", ["Нет", "Да"]]]
var body := {}              # окраска всей машины
var tune := false           # режим настройки детали
var sel = null              # выбранная клетка
var sculpt := false         # лепка корпуса
var smode := 0              # 0 точка, 1 грань, 2 срез, 3 линия
var pts: Array = []         # точки оболочки
var picked: Array = []      # выбранные точки (места в машине)
var dots: MultiMeshInstance3D
var pull := false           # тянем точку
var pull_d := Vector3.ZERO
var btn_sculpt: Button
const SMODES := ["Точка корпуса", "Грань блока", "Поперечный срез", "Линия вдоль", "Одна деталь (любая)"]
var sc = null               # деталь, которую лепим отдельно
var pcur: Container         # куда добавляются строки панели
var opened := {"ГЛАВНОЕ": true}  # развёрнутые разделы
var sum_l: Label
var last_cfg := {}          # новая деталь наследует последние настройки своего типа
var xray := false
var panel: PanelContainer
var bar: VBoxContainer
var pbox: VBoxContainer
var btn_tune: Button
var btn_xray: Button
var opt_menu: MenuButton
var push_t := 0.0
var dirty := false

var design := {}
var occ := {}
var undo: Array = []
var nodes := {}
var tracks: Array = []
var tool_id := "armor"
var erase := false
var sym := true
var rot := 0
var cat := 0
var cam: Camera3D
var yaw := 0.7
var pitch := 0.45
var dist := 15.0
var focus := Vector3(0, 1.5, 0)
var model := Node3D.new()
var ghost: Node3D
var ghost_key := ""
var com_mark: Node3D
var lift_mark: Node3D
var ui: Control
var stats: Label
var warn: Label
var part_box: HBoxContainer
var info: Label
var tabs: Array = []
var part_btns := {}
var icons := {}
var btn_erase: Button
var btn_sym: Button
var btn_rot: Button
var spot_opt: OptionButton
var drag := false
var press_at := Vector2.ZERO
var moved := 0.0
var touches := {}
var pinch := 0.0
var multi := false
var note_t := 0.0

func _ready() -> void:
	add_child(model)
	cam = Camera3D.new()
	cam.fov = 55
	add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 50.0
	add_child(sun)
	_floor()
	com_mark = _mark(Color(1, 0.85, 0.1))
	lift_mark = _mark(Color(0.2, 0.65, 1))
	dots = MultiMeshInstance3D.new()
	dots.multimesh = MultiMesh.new()
	dots.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	dots.multimesh.use_colors = true
	var ds := SphereMesh.new()
	ds.radial_segments = 10
	ds.rings = 5
	ds.radius = 0.5
	ds.height = 1.0
	var dm := _flat(Color.WHITE, true)
	dm.vertex_color_use_as_albedo = true
	ds.material = dm
	dots.multimesh.mesh = ds
	dots.visible = false
	add_child(dots)
	_make_icons()
	_build_ui()
	if not load_slot("auto"):
		design = Parts.template("Танк")
	refresh()

func _floor() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(110, 110)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.17, 0.175, 0.175)
	m.roughness = 0.75
	m.metallic_specular = 0.2
	m.normal_enabled = true
	m.normal_texture = Parts.noise_tex(true)
	m.normal_scale = 0.12
	m.uv1_scale = Vector3(14, 14, 1)
	_room()
	pm.material = m
	mi.mesh = pm
	mi.position.y = -0.52
	add_child(mi)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for x in range(-LIM_X, LIM_X + 2):
		im.surface_add_vertex(Vector3(x - 0.5, -0.5, -LIM_Z - 0.5))
		im.surface_add_vertex(Vector3(x - 0.5, -0.5, LIM_Z + 0.5))
	for z in range(-LIM_Z, LIM_Z + 2):
		im.surface_add_vertex(Vector3(-LIM_X - 0.5, -0.5, z - 0.5))
		im.surface_add_vertex(Vector3(LIM_X + 0.5, -0.5, z - 0.5))
	im.surface_end()
	var lm := _flat(Color(0.7, 0.75, 0.78, 0.28))
	var g := MeshInstance3D.new()
	g.mesh = im
	g.material_override = lm
	add_child(g)
	# стрелка «вперёд»
	var ar := MeshInstance3D.new()
	var pr := PrismMesh.new()
	pr.size = Vector3(1.6, 1.4, 0.05)
	ar.mesh = pr
	ar.material_override = _flat(Color(0.95, 0.75, 0.2))
	ar.rotation_degrees = Vector3(-90, 0, 0)
	ar.position = Vector3(0, -0.48, -LIM_Z - 1.6)
	add_child(ar)
	var lb := Label3D.new()
	lb.text = "ПЕРЁД"
	lb.font_size = 96
	lb.rotation_degrees = Vector3(-90, 0, 0)
	lb.position = Vector3(0, -0.47, -LIM_Z - 3.0)
	add_child(lb)

## Стены ангара видны только изнутри.
func _room() -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(110, 34, 110)
	bm.flip_faces = true
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.15, 0.17, 0.175)
	m.uv1_scale = Vector3(6, 6, 6)
	m.roughness = 0.8
	bm.material = m
	mi.mesh = bm
	mi.position.y = 16.4
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	for i in range(-3, 4): # рёбра стен и лампы
		for s in [-1, 1]:
			for ax in 2:
				var rb := MeshInstance3D.new()
				rb.mesh = Parts._bevel(Vector3(1.0, 34, 1.4))
				rb.material_override = Parts.mat("dark")
				rb.position = Vector3(i * 15, 16.4, s * 54.5) if ax == 0 else Vector3(s * 54.5, 16.4, i * 15)
				if ax == 1: rb.rotation.y = PI / 2
				rb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(rb)
		if absi(i) < 3:
			var lp := MeshInstance3D.new()
			var lb := BoxMesh.new()
			lb.size = Vector3(1.2, 0.3, 60)
			lp.mesh = lb
			var e := _flat(Color(2.2, 2.2, 2.0))
			lp.material_override = e
			lp.position = Vector3(i * 16, 31, 0)
			lp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(lp)

func _flat(c: Color, over := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = over
	if over:
		m.render_priority = 10
	return m

func _mark(c: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.16
	s.height = 0.32
	mi.mesh = s
	mi.material_override = _flat(c, true)
	add_child(mi)
	return mi

## Рисует картинки деталей один раз в маленьких вьюпортах.
func _make_icons() -> void:
	for id in Parts.T:
		var vp := SubViewport.new()
		vp.size = Vector2i(112, 84)
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)
		vp.add_child(Parts.visual(id, Vector3i.ZERO))
		var l := DirectionalLight3D.new()
		l.rotation_degrees = Vector3(-45, -20, 0)
		l.light_energy = 1.6
		vp.add_child(l)
		var l2 := DirectionalLight3D.new()
		l2.rotation_degrees = Vector3(-20, 130, 0)
		l2.light_energy = 0.7
		vp.add_child(l2)
		var c := Camera3D.new()
		c.projection = Camera3D.PROJECTION_ORTHOGONAL
		c.size = {"lamp": 0.7, "wing": 3.4, "turret": 5.8, "rotor": 6.0, "prop": 3.0, "fin": 2.5, "stab": 2.2, "auto": 2.4, "tail": 2.2}.get(id, 1.65)
		var ce := Parts.center(id, Vector3i.ZERO)
		if id == "turret":
			ce.z = -1.3
		c.look_at_from_position(ce + Vector3(-4, 3, -4.5), ce)
		vp.add_child(c)
		icons[id] = vp.get_texture()

# ---------- Интерфейс ----------

func _style(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(8)
	s.set_content_margin_all(8)
	return s

func _button(t: String, cb: Callable, w := 0.0) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, 46)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", _style(Color(0.13, 0.16, 0.15, 0.92)))
	b.add_theme_stylebox_override("hover", _style(Color(0.2, 0.25, 0.22, 0.95)))
	b.add_theme_stylebox_override("pressed", _style(Color(0.45, 0.5, 0.2, 0.95)))
	b.pressed.connect(cb)
	return b

func _menu(t: String, items: Array, cb: Callable) -> MenuButton:
	var m := MenuButton.new()
	m.text = t
	m.flat = false
	m.custom_minimum_size = Vector2(0, 46)
	m.add_theme_font_size_override("font_size", 15)
	m.add_theme_stylebox_override("normal", _style(Color(0.13, 0.16, 0.15, 0.92)))
	m.add_theme_stylebox_override("hover", _style(Color(0.2, 0.25, 0.22, 0.95)))
	var p := m.get_popup()
	p.add_theme_font_size_override("font_size", 20)
	p.add_theme_constant_override("v_separation", 14)
	for i in items.size():
		p.add_item(items[i], i)
	p.id_pressed.connect(cb)
	return m

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 10)
	top.add_theme_constant_override("separation", 7)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(top)
	top.add_child(_menu("Чертежи", Parts.TEMPLATES, func(i): _push(); body = {}; sel = null; design = Parts.template(Parts.TEMPLATES[i]); refresh()))
	var sl := []
	for i in 5: sl.append("Сохранить в ячейку %d" % (i + 1))
	for i in 5: sl.append("Загрузить ячейку %d" % (i + 1))
	top.add_child(_menu("Гараж", sl, _slot))
	btn_tune = _button("Настроить", func(): tune = not tune; sculpt = false; erase = false; sel = null; _show_panel(); _sync(), 88)
	btn_tune.toggle_mode = true
	top.add_child(btn_tune)
	btn_sculpt = _button("Лепить", _toggle_sculpt, 72)
	btn_sculpt.toggle_mode = true
	top.add_child(btn_sculpt)
	btn_erase = _button("Удалять", func(): erase = not erase; tune = false; sculpt = false; sel = null; _show_panel(); _sync(), 76)
	btn_erase.toggle_mode = true
	btn_erase.tooltip_text = "Клавиша X или правая кнопка мыши"
	top.add_child(btn_erase)
	btn_rot = _button("Поворот", func(): rot += 1; _sync(), 96)
	top.add_child(btn_rot)
	btn_sym = _button("Зеркало", func(): sym = not sym; _sync(), 84)
	btn_sym.toggle_mode = true
	top.add_child(btn_sym)
	btn_xray = _button("Рентген", func(): xray = not xray; _sync(); _apply_xray(), 80)
	btn_xray.toggle_mode = true
	top.add_child(btn_xray)
	top.add_child(_button("Отмена", _undo))
	top.add_child(_button("Очистить", func(): _push(); sel = null; design = {Vector3i(0, 1, 0): ["cockpit", 0]}; refresh()))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	opt_menu = _menu("Мир", OPTS.map(func(o): return o[1]), _set_opt)
	opt_menu.get_popup().hide_on_item_selection = false
	top.add_child(opt_menu)
	spot_opt = OptionButton.new()
	spot_opt.focus_mode = Control.FOCUS_NONE
	spot_opt.custom_minimum_size = Vector2(110, 46)
	spot_opt.add_theme_font_size_override("font_size", 15)
	spot_opt.get_popup().add_theme_font_size_override("font_size", 20)
	spot_opt.get_popup().add_theme_constant_override("v_separation", 14)
	for s in ["Старт: авто"] + Array(preload("res://world.gd").SPAWNS):
		spot_opt.add_item(s)
	top.add_child(spot_opt)
	var go := _button("ИСПЫТАТЬ", _go, 104)
	go.add_theme_stylebox_override("normal", _style(Color(0.72, 0.36, 0.08, 0.98)))
	go.add_theme_stylebox_override("hover", _style(Color(0.85, 0.45, 0.12, 1)))
	top.add_child(go)

	var left := VBoxContainer.new()
	left.position = Vector2(12, 70)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(left)
	stats = Label.new()
	stats.add_theme_font_size_override("font_size", 16)
	stats.add_theme_stylebox_override("normal", _style(Color(0.06, 0.08, 0.08, 0.72)))
	stats.custom_minimum_size.x = 250
	left.add_child(stats)
	warn = Label.new()
	warn.add_theme_font_size_override("font_size", 15)
	warn.add_theme_color_override("font_color", Color(1, 0.8, 0.35))
	warn.add_theme_stylebox_override("normal", _style(Color(0.16, 0.1, 0.03, 0.78)))
	warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn.custom_minimum_size.x = 250
	left.add_child(warn)

	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.06, 0.08, 0.08, 0.9)))
	ui.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -372
	panel.offset_right = -10
	panel.offset_top = 66
	panel.offset_bottom = -12
	var ps := ScrollContainer.new()
	ps.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(ps)
	pbox = VBoxContainer.new()
	pbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pbox.add_theme_constant_override("separation", 5)
	ps.add_child(pbox)
	pcur = pbox
	panel.visible = false

	var bot := VBoxContainer.new()
	bot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 8)
	bot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(bot)
	info = Label.new()
	info.add_theme_font_size_override("font_size", 16)
	info.add_theme_constant_override("outline_size", 6)
	info.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	bot.add_child(info)
	bar = VBoxContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot.add_child(bar)
	var tb := HBoxContainer.new()
	tb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(tb)
	for i in Parts.CATS.size():
		var b := _button(Parts.CATS[i], func(): _set_cat(i), 120)
		b.toggle_mode = true
		b.custom_minimum_size.y = 40
		tabs.append(b)
		tb.add_child(b)
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 118
	bar.add_child(sc)
	part_box = HBoxContainer.new()
	sc.add_child(part_box)
	_set_cat(0)

func _set_cat(c: int) -> void:
	cat = c
	for b in part_box.get_children():
		b.queue_free()
	part_btns.clear()
	for id in Parts.T:
		var d: Dictionary = Parts.T[id]
		if d.cat != c:
			continue
		var b := _button(d.name, func(): tool_id = id; erase = false; tune = false; sculpt = false; sel = null; _show_panel(); rot = 0; _sync(), 126)
		b.toggle_mode = true
		b.icon = icons[id]
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_font_size_override("font_size", 13)
		b.custom_minimum_size.y = 114
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		part_box.add_child(b)
		part_btns[id] = b
	_sync()

func _sync() -> void:
	rot = rot % int(Parts.T[tool_id].get("rots", 1))
	btn_erase.set_pressed_no_signal(erase)
	btn_sym.set_pressed_no_signal(sym)
	btn_rot.text = "Поворот %d°" % ((rot % 4) * 90) + (" ⇅" if rot >= 4 else "")
	btn_rot.disabled = not Parts.T[tool_id].has("rots")
	btn_tune.set_pressed_no_signal(tune)
	btn_xray.set_pressed_no_signal(xray)
	btn_sculpt.set_pressed_no_signal(sculpt)
	for i in OPTS.size():
		opt_menu.get_popup().set_item_text(i, "%s:  %s" % [OPTS[i][1], OPTS[i][2][opts[OPTS[i][0]]]])
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(i == cat)
	for id in part_btns:
		part_btns[id].set_pressed_no_signal(id == tool_id and not erase and not tune and not sculpt)
	var d: Dictionary = Parts.T[tool_id]
	info.text = "Режим удаления: нажми на деталь" if erase else ("Нажми на любую деталь, чтобы изменить её" if tune else "%s — %d кг. %s" % [d.name, Parts.mass(tool_id, last_cfg.get(tool_id, {})), d.info])
	info.modulate = Color.WHITE
	ghost_key = ""

func note(t: String) -> void:
	info.text = t
	info.modulate = Color(1, 0.6, 0.4)
	note_t = 2.5

func _slot(i: int) -> void:
	if i < 5:
		save_slot(str(i + 1))
		note("Сохранено в ячейку %d" % (i + 1))
	else:
		_push()
		if load_slot(str(i - 4)):
			refresh()
		else:
			note("Ячейка %d пуста" % (i - 4))

func save_slot(n: String) -> void:
	var a := []
	for c in design:
		a.append([c.x, c.y, c.z, design[c][0], design[c][1], cfg(c)])
	var f := FileAccess.open("user://car_%s.json" % n, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({body = body, parts = a}))

func load_slot(n: String) -> bool:
	var path := "user://car_%s.json" % n
	if not FileAccess.file_exists(path):
		return false
	var j = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not j is Dictionary or not j.get("parts") is Array:
		return false
	var d := {}
	for a in j.parts:
		if a is Array and a.size() >= 5 and Parts.T.has(a[3]):
			d[Vector3i(int(a[0]), int(a[1]), int(a[2]))] = [a[3], int(a[4]), a[5] if a.size() > 5 and a[5] is Dictionary else {}]
	if d.is_empty():
		return false
	design = d
	body = j.body if j.get("body") is Dictionary else {}
	sel = null
	_sync()
	return true

func _go() -> void:
	if Vehicle.connected(design).is_empty():
		note("Сначала поставь кабину!")
		return
	var s := spot_opt.selected - 1
	if s < 0:
		var ids := design.values().map(func(p): return p[0])
		var wheels := ids.any(func(i): return i in ["track", "wheel", "wheel_s"])
		if "rotor" in ids or (("prop" in ids or "jet" in ids) and "wing" in ids): s = 0
		elif "screw" in ids and not wheels: s = 3
		else: s = 1
	test_requested.emit(s)

# ---------- Сборка ----------

func _push() -> void:
	undo.append(design.duplicate(true))
	if undo.size() > 60:
		undo.pop_front()

func _undo() -> void:
	if not undo.is_empty():
		design = undo.pop_back()
		if sc != null and not design.has(sc): sc = null
		picked = []
		refresh()
		_show_panel()

func refresh() -> void:
	occ.clear()
	for n in model.get_children():
		n.queue_free()
	nodes.clear()
	var tn := {}
	for c in design:
		for q in Parts.cells(design[c][0], c, cfg(c)):
			occ[q] = c
		var v := Parts.visual(design[c][0], c, cfg(c), body)
		v.transform = Parts.place(c, design[c][1], design[c][0], cfg(c))
		model.add_child(v)
		nodes[c] = v
		if design[c][0] == "track":
			tn[c] = v
	Parts.skin(design, nodes, body)
	Track.build_all(tn, model)
	_apply_xray()
	_dots()
	_stats()
	save_slot("auto")
	ghost_key = ""

func cfg(c: Vector3i) -> Dictionary:
	return design[c][2] if design[c].size() > 2 else {}

## Рентген: корпус почти прозрачный, видно модули внутри.
func _apply_xray() -> void:
	var gm := _flat(Color(0.55, 0.75, 0.85, 0.13))
	for c in nodes:
		if not design.has(c): continue
		var hollow: bool = not design[c][0] in ["diesel", "motor", "screw", "jet", "prop"]
		for m in nodes[c].find_children("*", "MeshInstance3D", true, false):
			if m.name == "module":
				m.visible = xray
			else:
				m.material_override = gm if xray and hollow else null
		var on: bool = (sel != null and c == sel) or (sculpt and smode == 4 and sc != null and c == sc)
		for m in nodes[c].find_children("*", "MeshInstance3D", true, false):
			m.material_overlay = sel_over if on else null

var sel_over := _flat(Color(0.3, 0.9, 1.0, 0.28))

func _set_opt(i: int) -> void:
	var o: Array = OPTS[i]
	opts[o[0]] = (int(opts[o[0]]) + 1) % o[2].size()
	_sync()
	var f := FileAccess.open("user://settings.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(opts))
	settings_changed.emit()

func load_opts(default_q: int) -> void:
	opts.q = default_q
	var j = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json")) if FileAccess.file_exists("user://settings.json") else null
	if j is Dictionary:
		for o in OPTS:
			if j.has(o[0]): opts[o[0]] = clampi(int(j[o[0]]), 0, o[2].size() - 1)
	_sync()

# ---------- Лепка корпуса ----------

func _toggle_sculpt() -> void:
	sculpt = not sculpt
	tune = false
	erase = false
	sel = null
	picked = []
	_dots()
	_show_panel()
	_sync()

func _is_picked(p: Vector3) -> bool:
	for q in picked:
		if q.distance_squared_to(p) < 0.0004: return true
	return false

## Рисует ручки. Внутренние точки не показываем: их всё равно не видно.
func _dots() -> void:
	dots.visible = sculpt
	if not sculpt: return
	pts = _pts()
	var mm := dots.multimesh
	mm.instance_count = pts.size()
	for i in pts.size():
		var on := _is_picked(pts[i].p)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * dist * (0.017 if on else 0.011)), pts[i].p))
		mm.set_instance_color(i, Color(1, 0.55, 0.1) if on else Color(0.55, 0.95, 1.0))

## Что можно тянуть: весь корпус или восемь углов одной детали (и её зеркальной пары).
func _pts() -> Array:
	if smode != 4: return Parts.points(design)
	return Parts.points(design, _sc_cells()) if sc != null and design.has(sc) else []

func _sc_cells() -> Array:
	var m := Vector3i(-sc.x, sc.y, sc.z)
	return [sc, m] if sym and sc.x != 0 and design.has(m) and design[m][0] == design[sc][0] else [sc]

func _sculpt_part(c) -> void:
	sculpt = true
	tune = false
	erase = false
	smode = 4
	sc = c
	sel = null
	picked = []
	_dots()
	_show_panel()
	_sync()

## Выбирает грань отдельной детали: d — номер стороны или -1 (вся деталь).
func _pick_side(d: int) -> void:
	picked = []
	var id: String = design[sc][0]
	var tr := Parts.place(sc, design[sc][1], id, cfg(sc))
	var p := Parts.cage(id, float(Parts.side(sc)), cfg(sc))
	for i in (range(8) if d < 0 else Parts.Hull.FACES[d]): picked.append(tr * p[i])
	_dots()
	_show_panel()

func _near_point(at: Vector2, rad: float):
	var best = null
	var bd := INF
	for q in pts:
		if cam.is_position_behind(q.p): continue
		var d := cam.unproject_position(q.p).distance_to(at)
		var k := d + cam.global_position.distance_to(q.p) * 1.5 # ближняя точка важнее дальней
		if d < rad and k < bd:
			bd = k
			best = q
	return best

func _pick_points(at: Vector2) -> void:
	picked = []
	if smode == 4:
		var q = _near_point(at, 34.0)
		if q != null: picked = [q.p]
		else:
			var h := _pick(at)
			if not h.is_empty() and occ.has(h[0]): sc = occ[h[0]]
	elif smode == 1:
		var h := _pick(at)
		if not h.is_empty() and occ.has(h[0]):
			var c: Vector3i = occ[h[0]]
			if design[c][0] in Parts.HULL:
				var l := (Parts.basis_of(design[c][1]).inverse() * Vector3(h[1])).round()
				var f := Parts.Hull.DIRS.find(l)
				var tr := Parts.place(c, design[c][1], design[c][0], cfg(c))
				var p := Parts.corners(design[c][0], cfg(c))
				if f >= 0:
					for i in Parts.Hull.FACES[f]: picked.append(tr * p[i])
	else:
		var q = _near_point(at, 34.0)
		if q != null:
			for o in pts:
				var ok: bool = o.p.distance_to(q.p) < 0.01
				if smode == 2: ok = absf(o.p.z - q.p.z) < 0.26
				elif smode == 3: ok = absf(o.p.x - q.p.x) < 0.26 and absf(o.p.y - q.p.y) < 0.26
				if ok: picked.append(o.p)
	_dots()
	_show_panel()

## Двигает выбранные точки; f(точка) -> смещение. Зеркальная сторона повторяет.
func _move(f: Callable, live := false) -> void:
	if picked.is_empty():
		note("Сначала выбери точку на корпусе")
		return
	if push_t <= 0.0: _push()
	push_t = 1.0
	var sd := 1.0
	for q in picked:
		if absf(q.x) > 0.01:
			sd = signf(q.x)
			break
	var src := picked.duplicate()
	var np := []
	for o in _pts():
		var p: Vector3 = o.p
		var m := Vector3(-p.x, p.y, p.z)
		var a := false
		var b := false
		for q in src:
			if q.distance_squared_to(p) < 0.0004: a = true
			if sym and q.distance_squared_to(m) < 0.0004: b = true
		if not a and not b: continue
		var d: Vector3
		if sym and absf(p.x) < 0.01:
			d = f.call(p)
			d.x = 0.0
		elif sym and signf(p.x) != sd:
			d = f.call(m)
			d.x = -d.x
		else: d = f.call(p)
		Parts.shift(design, o, d)
		if a: np.append(o.p)
	picked = np
	if live:
		if smode == 4:
			for c in _sc_cells():
				if design[c][0] in Parts.HULL: continue
				nodes[c].free()
				nodes[c] = Parts.visual(design[c][0], c, cfg(c), body, false)
				nodes[c].transform = Parts.place(c, design[c][1], design[c][0], cfg(c))
				model.add_child(nodes[c])
		if smode != 4 or design[sc][0] in Parts.HULL: Parts.skin(design, nodes, body, 1)
		_dots()
	else: _touch_cfg()

func _pull_input(e: InputEvent) -> bool:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed and touches.size() < 2:
			var q = _near_point(e.position, 34.0)
			if q != null:
				if not _is_picked(q.p):
					if smode == 1: return false
					_pick_points(e.position)
				pull = true
				pull_d = Vector3.ZERO
				moved = 0.0
				return true
		elif not e.pressed and pull:
			pull = false
			refresh()
			return true
	elif e is InputEventMouseMotion and pull:
		if touches.size() > 1:
			pull = false
			refresh()
			return false
		if picked.is_empty(): return true
		# точка идёт за пальцем по двум осям; ось, что смотрит в камеру, не трогаем
		var ax := [0, 1, 2]
		ax.erase((cam.global_basis.z).abs().max_axis_index())
		var o: Vector3 = picked[0]
		var u := Vector3.ZERO
		var w := Vector3.ZERO
		u[ax[0]] = 0.1
		w[ax[1]] = 0.1
		var su := (cam.unproject_position(o + u) - cam.unproject_position(o)) * 10.0
		var sw := (cam.unproject_position(o + w) - cam.unproject_position(o)) * 10.0
		var det := su.cross(sw)
		if absf(det) < 1.0: return true
		pull_d[ax[0]] += e.relative.cross(sw) / det
		pull_d[ax[1]] += su.cross(e.relative) / det
		pull_d = pull_d.clampf(-1.0, 1.0)
		var st := (pull_d / 0.05).round() * 0.05
		if st != Vector3.ZERO:
			pull_d -= st
			_move(func(_p): return st, true)
		return true
	return false

## Новый блок подхватывает уже вылепленные углы соседей.
func _join(c: Vector3i) -> void:
	if not design[c][0] in Parts.HULL: return
	var g := cfg(c)
	for k in ["sx", "sy", "sz"]:
		if g.has(k): return
	var rest := {}
	for o in design:
		if o == c or not design[o][0] in ["armor", "alu", "ponton", "cockpit", "diesel", "motor"]: continue
		var og := cfg(o)
		if not og.has("cor") or (o - c).length_squared() > 3: continue
		var tr := Parts.place(o, design[o][1], design[o][0], og)
		var p := Parts.corners(design[o][0], og)
		for i in 8: rest[Vector3i(((Vector3(o) + Parts.basis_of(design[o][1]) * Parts.Hull.unit(i)) * 2.0).round())] = tr * p[i]
	for q in Parts.points({c: design[c]}):
		var k := Vector3i((q.p * 2.0).round())
		if rest.has(k) and q.refs.size() == 1:
			var one := {c: design[c]}
			Parts.shift(one, q, rest[k] - q.p)
			design[c] = one[c]

func _sculpt_ui() -> void:
	_lbl("ЛЕПКА КОРПУСА", 19, Color(1, 0.8, 0.4))
	_lbl("Тяни голубые точки пальцем или мышью. Мимо точек — поворот камеры. «Зеркало» лепит обе стороны сразу.", 14, Color(0.75, 0.8, 0.8))
	_choice("Что тянуть", SMODES, smode, func(i): smode = i; sc = null; picked = []; _dots(); _show_panel())
	if smode == 4:
		if sc == null or not design.has(sc):
			_lbl("Нажми на любую деталь: башню, крыло, винт, пулемёт, фару…", 16, Color(1, 0.85, 0.5))
			return
		_lbl(Parts.T[design[sc][0]].name.to_upper(), 17, Color(1, 0.8, 0.4))
		if design[sc][0].begins_with("wheel") or design[sc][0] in ["track", "gear", "screw", "prop", "tail", "rotor"]:
			_lbl("Крутящиеся части (колесо, лопасти) остаются круглыми — их размеры в «Настроить».", 13, Color(0.75, 0.8, 0.8))
		_lbl("Выбрать сразу:")
		var fs := HFlowContainer.new()
		pcur.add_child(fs)
		fs.add_child(_button("Всё", func(): _pick_side(-1), 60))
		for d in 6:
			var dv: Vector3 = Parts.Hull.DIRS[d]
			var nm := "Перед" if dv.z < 0 else "Зад" if dv.z > 0 else "Верх" if dv.y > 0 else "Низ" if dv.y < 0 else "Право" if dv.x > 0 else "Лево"
			fs.add_child(_button(nm, func(): _pick_side(d), 60))
		pcur.add_child(_button("Настройки этой детали", func(): var c = sc; _toggle_sculpt(); tune = true; sel = c; _show_panel(); _sync()))
		pcur.add_child(_button("Сбросить форму детали", func():
			_push()
			for c in _sc_cells():
				var g := cfg(c).duplicate()
				g.erase("cor")
				design[c] = [design[c][0], design[c][1], g]
			picked = []
			refresh()
			_show_panel()))
	_lbl("Выбрано точек: %d" % picked.size(), 15, Color(0.7, 0.9, 1.0))
	if not picked.is_empty():
		for a in [["Вбок", Vector3.RIGHT], ["Вверх", Vector3.UP], ["Вперёд", Vector3.FORWARD]]:
			var h := HBoxContainer.new()
			pcur.add_child(h)
			var l := Label.new()
			l.text = a[0]
			l.custom_minimum_size.x = 74
			h.add_child(l)
			for v in [-0.25, -0.05, 0.05, 0.25]:
				var sg: float = signf(picked[0].x) if a[0] == "Вбок" and picked[0].x != 0.0 else 1.0
				h.add_child(_button("%+.2f" % v, func(): _move(func(_p): return a[1] * v * sg), 58))
		if picked.size() > 1:
			for a in [["Ширина", 0], ["Высота", 1], ["Длина", 2]]:
				var h := HBoxContainer.new()
				pcur.add_child(h)
				var l := Label.new()
				l.text = a[0]
				l.custom_minimum_size.x = 74
				h.add_child(l)
				for v in [0.8, 0.95, 1.05, 1.25]:
					h.add_child(_button("×%.2f" % v, func():
						var o := Vector3.ZERO
						for q in picked: o += q / picked.size()
						if sym and smode != 1 and (smode != 4 or sc.x == 0): o.x = 0.0
						_move(func(p):
							var d := Vector3.ZERO
							d[a[1]] = (p[a[1]] - o[a[1]]) * (v - 1.0)
							return d), 58))
	if smode == 4: return
	_lbl("ВЕСЬ КОРПУС", 16, Color(1, 0.8, 0.4))
	_slider("Скругление", 0, 100, 5, _avg_rnd(), "%", func(v):
		if push_t <= 0.0: _push()
		push_t = 1.0
		for c in design:
			if design[c][0] in Parts.HULL:
				var g := cfg(c).duplicate()
				g.rnd = v
				design[c] = [design[c][0], design[c][1], g]
		_touch_cfg())
	_lbl("Готовая форма (можно нажать несколько раз):")
	var fl := HFlowContainer.new()
	pcur.add_child(fl)
	for i in Parts.PRESETS.size():
		fl.add_child(_button(Parts.PRESETS[i], func(): _push(); Parts.preset(design, i); picked = []; refresh(); _show_panel(), 100))
	pcur.add_child(_button("Сбросить форму", func():
		_push()
		for c in design:
			var g := cfg(c).duplicate()
			if design[c][0] in Parts.HULL: g.erase("cor")
			design[c] = [design[c][0], design[c][1], g]
		picked = []
		refresh()
		_show_panel()))

func _avg_rnd() -> float:
	var a := 0.0
	var n := 0
	for c in design:
		if design[c][0] in Parts.HULL:
			a += Parts.val(design[c][0], cfg(c), "rnd")
			n += 1
	return a / maxi(n, 1)

# ---------- Панель настройки ----------

func _lbl(t: String, sz := 15, c := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pcur.add_child(l)
	return l

## Сворачиваемый раздел: дальше строки добавляются в него.
func _sec(t: String) -> bool:
	pcur = pbox
	var on: bool = opened.get(t, false)
	var b := _button(("▼  " if on else "▶  ") + t, func(): opened[t] = not on; _show_panel.call_deferred())
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_color_override("font_color", Color(1, 0.8, 0.4))
	pbox.add_child(b)
	return on

func _slider(name_: String, a: float, b: float, st: float, v: float, unit: String, cb: Callable) -> void:
	var l := _lbl("")
	var f := func(x: float) -> void: l.text = "%s:  %s %s" % [name_, str(snappedf(x, st)), unit]
	f.call(v)
	var h := HBoxContainer.new()
	pcur.add_child(h)
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = st
	s.value = v
	s.custom_minimum_size.y = 34
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_NONE
	s.scrollable = false
	s.value_changed.connect(func(x): f.call(x); cb.call(x))
	var bs := []
	for d in [-1, 1]: # точная подстройка
		var bt := _button("−" if d < 0 else "+", func(): s.value += st * d, 38)
		bt.custom_minimum_size.y = 34
		bs.append(bt)
	h.add_child(bs[0])
	h.add_child(s)
	h.add_child(bs[1])

func _choice(name_: String, items: Array, v: int, cb: Callable) -> void:
	_lbl(name_ + ":")
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size.y = 40
	o.add_theme_font_size_override("font_size", 16)
	o.get_popup().add_theme_font_size_override("font_size", 19)
	o.get_popup().add_theme_constant_override("v_separation", 12)
	for i in items: o.add_item(i)
	o.selected = v
	o.item_selected.connect(cb)
	pcur.add_child(o)

func _color(name_: String, v: String, cb: Callable) -> void:
	_lbl(name_ + ":")
	var g := HFlowContainer.new()
	pcur.add_child(g)
	for h in ["57633a", "2f3622", "a08a5a", "6b7078", "d8dcdf", "2a2d31", "7a2b20", "1f3a5f", "c9a227", "e8e4d8"]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(38, 34)
		b.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, _style(Color(h)))
		b.pressed.connect(func(): cb.call(h))
		g.add_child(b)
	var cp := ColorPickerButton.new()
	cp.custom_minimum_size = Vector2(110, 34)
	cp.text = "Любой"
	cp.color = Color(v)
	cp.focus_mode = Control.FOCUS_NONE
	cp.edit_alpha = false
	cp.color_changed.connect(func(c): cb.call(c.to_html(false)))
	g.add_child(cp)

func _show_panel() -> void:
	panel.visible = tune or sculpt
	bar.visible = not panel.visible
	for c in pbox.get_children():
		pbox.remove_child(c)
		c.queue_free()
	pcur = pbox
	sum_l = null
	if sculpt:
		_sculpt_ui()
		_apply_xray()
		return
	if not tune:
		_apply_xray()
		return
	if sel == null or not design.has(sel):
		sel = null
		_lbl("ВСЯ МАШИНА", 19, Color(1, 0.8, 0.4))
		_lbl("Здесь окраска целиком. Чтобы изменить одну деталь, нажми на неё. Форму корпуса меняет кнопка «Лепить».", 14, Color(0.75, 0.8, 0.8))
		_paint_ui(body, func(k, v): body[k] = v; _touch_cfg())
		_lbl("ЦВЕТА УЗЛОВ", 16, Color(1, 0.8, 0.4))
		_slots_ui(body, Parts.SLOTS.keys(), func(k, v): body[k] = v; _touch_cfg())
		_apply_xray()
		return
	var id: String = design[sel][0]
	var g := cfg(sel)
	_lbl(Parts.T[id].name.to_upper(), 19, Color(1, 0.8, 0.4))
	sum_l = _lbl("", 14, Color(0.7, 0.9, 1.0))
	_summary()
	if id in Parts.HOLLOW:
		var keys := [""] + Parts.MODS.keys()
		_choice("Внутри", ["Пусто"] + Parts.MODS.values().map(func(m): return m[0]), keys.find(g.get("mod", "")), func(i):
			_set_cfg("mod", keys[i], false)
			_set_cfg("amt", Parts.MODS[keys[i]][5] if keys[i] != "" else 0)
			if keys[i] != "" and not xray:
				xray = true
				_sync()
			_show_panel.call_deferred())
		if Parts.MODS.has(g.get("mod", "")):
			var m: Array = Parts.MODS[g.mod]
			_lbl(m[10], 13, Color(0.75, 0.8, 0.8))
			_slider(m[1], m[2], m[3], m[4], Parts.mod_amount(g), m[6], func(v): _set_cfg("amt", v))
			if _sec("МЕСТО ВНУТРИ БЛОКА"):
				for q in [["mx", "Вбок"], ["my", "Вверх"], ["mz", "Назад"]]:
					_slider(q[1], -0.5, 0.5, 0.05, float(g.get(q[0], 0.0)), "м", func(v): _set_cfg(q[0], v))
				_slider("Размер", 30, 150, 5, float(g.get("ms", 100)), "%", func(v): _set_cfg("ms", v))
	pcur = pbox
	pcur.add_child(_button("Лепить эту деталь за точки", func(): _sculpt_part(sel)))
	var sec := {"sx": "РАЗМЕР", "kx": "РАСТЯНУТЬ", "ox": "ПОЛОЖЕНИЕ И НАКЛОН", "nb": "СТВОЛ", "rim": "КОЛЁСНЫЙ ДИСК", "bw": "ЛОПАСТИ"}
	if id in Parts.HULL: sec["rnd"] = "ФОРМА"
	for q in [[Parts.PARAMS.get(id, []), "ГЛАВНОЕ"], [Parts.EXTRA.get(id, []), "ФОРМА"], [Parts.MORE.get(id, []), "МЕЛКИЕ УЗЛЫ"]]:
		if not q[0].is_empty() and not sec.has(q[0][0][0]): sec[q[0][0][0]] = q[1]
	var on := true
	for p in Parts.params(id):
		var k: String = p[0]
		if sec.has(k): on = _sec(sec[k])
		if not on: continue
		if p[2] is Array:
			_choice(p[1], p[2], int(Parts.val(id, g, k)), func(i): _set_cfg(k, i))
		else:
			_slider(p[1], p[2], p[3], p[4], Parts.val(id, g, k), p[6], func(v): _set_cfg(k, v))
	if _sec("ОКРАСКА"):
		_paint_ui(g, func(k, v): _set_cfg(k, v))
	if _sec("ЦВЕТА УЗЛОВ"):
		if id == "lamp": _color("Цвет света", str(g.get("lc", "fff2d8")), func(c): _set_cfg("lc", c))
		_slots_ui(g, _slots_of(sel), func(k, v): _set_cfg(k, v))
	pcur = pbox
	pcur.add_child(_button("Применить ко всем таким же", _copy_all))
	pcur.add_child(_button("Сбросить настройки", func(): _push(); _write(sel, {}); refresh(); _show_panel()))
	pcur.add_child(_button("Удалить деталь", func(): _delete([_cell_of(sel), Vector3i.UP]); sel = null; _show_panel()))
	_apply_xray()

func _cell_of(c: Vector3i) -> Vector3i:
	return Parts.cells(design[c][0], c, cfg(c))[0]

## Какие материалы, кроме краски, есть у детали.
func _slots_of(c: Vector3i) -> Array:
	var out := []
	if design[c][0] == "track": out = ["dark", "metal", "rubber"]
	for m in nodes[c].find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or m.name == "module": continue
		for i in m.mesh.get_surface_count():
			for k in Parts.SLOTS:
				if m.mesh.surface_get_material(i) == Parts.mat(k) and not k in out: out.append(k)
	return out

func _slots_ui(g: Dictionary, ks: Array, cb: Callable) -> void:
	if ks.is_empty(): _lbl("У этой детали всё под краской.", 13, Color(0.75, 0.8, 0.8))
	for k in ks:
		_color(Parts.SLOTS[k], str(g.get("k_" + k, body.get("k_" + k, Parts.mat(k).albedo_color.to_html(false)))), func(c): cb.call("k_" + k, c))

func _paint_ui(g: Dictionary, cb: Callable) -> void:
	var pick := func(k: String, d): return g.get(k, body.get(k, d))
	_choice("Рисунок", Parts.PATTERNS, int(pick.call("ptn", 1)), func(i): cb.call("ptn", i))
	_color("Основной цвет", str(pick.call("c1", "57633a")), func(c): cb.call("c1", c))
	_color("Второй цвет", str(pick.call("c2", "2f3622")), func(c): cb.call("c2", c))
	for p in [["gls", "Блеск", 0.25], ["mtl", "Металлик", 0.15], ["drt", "Грязь и износ", 0.35]]:
		_slider(p[1], 0, 1, 0.05, float(pick.call(p[0], p[2])), "", func(v): cb.call(p[0], v))

func _summary() -> void:
	var l = sum_l
	if l == null or sel == null: return
	var id: String = design[sel][0]
	var g := cfg(sel)
	var t := "Масса: %d кг" % (Parts.mass(id, g) + Parts.mod_mass(g))
	if Parts.T[id].cat == 4:
		var d := Parts.gun(id, g)
		if id in ["turret", "auto"]:
			t += "\nРазброс на 1 км: %.1f м" % (d.sig * 1000.0)
			t += "\nСкорость снаряда %d м/с, пробитие %d мм\nСнаряд %.1f кг, перезарядка %.2f с" % [d.v, d.pen, d.m, d.reload]
		else:
			t += "\nПробитие %d мм, урон %d" % [d.pen, d.dmg]
	elif id in ["armor", "wedge"]:
		t += "\nЗащита: как %d мм стали" % Parts.armor_mm(id, g)
	elif id in ["diesel", "motor"]:
		t += "\nС наддувом: %d кВт" % (Parts.val(id, g, "pw") * (1 + 0.6 * Parts.val(id, g, "turbo") / 100.0))
	l.text = t

func _write(c: Vector3i, g: Dictionary) -> void:
	design[c] = [design[c][0], design[c][1], g]
	var m := Vector3i(-c.x, c.y, c.z)
	if sym and c.x != 0 and design.has(m) and design[m][0] == design[c][0]:
		design[m] = [design[m][0], design[m][1], Parts.mirror_cfg(g)]

## Меняет одну настройку. Размер крыла может не поместиться — тогда откат.
func _set_cfg(k: String, v, live := true) -> void:
	if sel == null or not design.has(sel): return
	if push_t <= 0.0: _push()
	push_t = 1.0
	var old := cfg(sel)
	var g := old.duplicate()
	g[k] = v
	if g.get("mod", "x") == "": g.erase("mod")
	var id: String = design[sel][0]
	if k in ["sp", "ch"]:
		var m := Vector3i(-sel.x, sel.y, sel.z)
		for c in ([sel, m] if sym and sel.x != 0 else [sel]):
			if not design.has(c) or design[c][0] != id: continue
			for q in Parts.cells(id, c, g):
				if (occ.has(q) and occ[q] != c) or not _in_grid(q):
					note("Не помещается: мешает соседняя деталь или край")
					_show_panel.call_deferred()
					return
	_write(sel, g)
	var keep := g.duplicate()
	for x in ["mod", "amt", "mx", "my", "mz", "ms", "ox", "oy", "oz", "cor", "yw", "rol"]: keep.erase(x)
	last_cfg[id] = keep
	if live: _touch_cfg()

func _touch_cfg() -> void:
	dirty = true

func _copy_all() -> void:
	_push()
	var id: String = design[sel][0]
	var src := cfg(sel)
	var n := 0
	for c in design.keys():
		if design[c][0] != id: continue
		var g := src.duplicate()
		for k in ["mod", "amt", "mx", "my", "mz", "ms", "sp", "ch", "cor", "ox", "oy", "oz", "yw", "rol", "ptx"]: # модули и габариты крыльев у каждой детали свои
			g.erase(k)
			if cfg(c).has(k): g[k] = cfg(c)[k]
		design[c] = [id, design[c][1], g]
		n += 1
	refresh()
	note("Применено к деталям: %d" % n)

func _stats() -> void:
	var m := 0.0
	var com := Vector3.ZERO
	var pw := 0.0
	var vol := 0.0
	var lift := Vector3.ZERO
	var lw := 0.0
	var area := 0.0
	var thrust := 0.0
	var heat := 0.0
	var cool := 0.0
	var fl := 0.0
	var am := 0.0
	var rl := 0.0
	var n := {}
	for c in design:
		var id: String = design[c][0]
		var d: Dictionary = Parts.T[id]
		var g := cfg(c)
		var p := Vector3(c) + Parts.basis_of(design[c][1]) * (Parts.center(id, c, g) + Parts.offset(id, c, g))
		var pm: float = Parts.mass(id, g) + Parts.mod_mass(g) + {"diesel": 34.0, "motor": 34.0, "prop": 100.0, "rotor": 100.0, "jet": 210.0}.get(id, 0.0)
		n[id] = n.get(id, 0) + 1
		m += pm
		com += p * pm
		if id in ["diesel", "motor"]:
			var tb := Parts.val(id, g, "turbo") / 100.0
			pw += Parts.val(id, g, "pw") * 1000.0 * (1.0 + 0.6 * tb)
			heat += Parts.val(id, g, "pw") * (1.0 + 1.1 * tb)
			cool += Parts.val(id, g, "pw") * 1.25
		match g.get("mod", ""):
			"fuel": fl += Parts.mod_amount(g)
			"rad": cool += Parts.mod_amount(g)
			"ammo": am += Parts.mod_amount(g)
		vol += Parts.volume(id, g)
		if id == "wing" or id == "stab":
			var ar := Parts.lift_area(id, float(Parts.side(c)), g)
			var w := ar * (4.6 if id == "wing" else 2.4)
			lift += (p + Vector3(0, 0, -0.25 * Parts.val(id, g, "ch") if id == "wing" else -0.2)) * w
			lw += w
			if id == "wing": area += ar
		if id == "prop":
			var pp := Parts.val(id, g, "pw") * 1000.0 * (1.0 + 0.5 * Parts.val(id, g, "turbo") / 100.0)
			thrust += pow(pp * pp * 2.0 * 1.225 * PI * pow(Parts.val(id, g, "dia") / 2.0, 2.0), 1.0 / 3.0) * 0.75
		if id == "jet": thrust += Parts.val(id, g, "thr") * 1000.0 * (1.55 if Parts.val(id, g, "ab") > 0 else 1.0)
		if id == "rotor":
			var pp := Parts.val(id, g, "pw") * 1000.0
			rl += pow(pp * pp * 2.0 * 1.225 * PI * pow(Parts.val(id, g, "rad"), 2.0), 1.0 / 3.0) * 0.71 / 9800.0
	if m > 0: com /= m
	com_mark.visible = m > 0
	com_mark.position = com
	lift_mark.visible = area > 0
	if lw > 0:
		lift /= lw
		lift_mark.position = lift
	var t := "Деталей: %d    Масса: %.1f т" % [design.size(), m / 1000.0]
	if pw > 0: t += "\nМощность: %d кВт (%.0f л.с./т)" % [pw / 1000.0, pw / 735.5 / (m / 1000.0)]
	if area > 0:
		t += "\nКрыло: %d м², отрыв от %d км/ч" % [area, sqrt(2.0 * m * 9.8 / (1.225 * area * 1.05)) * 3.6]
	if thrust > 0: t += "\nТяга/вес: %.2f" % (thrust / (m * 9.8))
	if rl > 0: t += "\nПодъёмная сила: %.1f т" % rl
	if fl > 0 or am > 0: t += "\nТопливо: %d л    Боеукладка: %d" % [fl, am]
	if heat > 0: t += "\nОхлаждение: %d%%" % int(cool / heat * 100.0)
	t += "\nПлавучесть: %d%%" % int(vol * 1000.0 / maxf(m, 1.0) * 100.0) + (" (плавает)" if vol * 1000.0 > m * 1.1 else " (тонет)")
	t += "\nЖёлтый шар — центр масс"
	if area > 0: t += "\nСиний шар — центр подъёмной силы"
	stats.text = t
	var w: Array[String] = []
	var con: Array = Vehicle.connected(design)
	if not n.has("cockpit"): w.append("Нет кабины")
	elif con.size() < design.size(): w.append("Не прикреплено деталей: %d (они останутся в ангаре)" % (design.size() - con.size()))
	var drive: int = n.get("track", 0) + n.get("wheel", 0) + n.get("wheel_s", 0) + n.get("screw", 0)
	if drive > 0 and pw <= 0: w.append("Нет мотора: добавь дизель или мотор")
	if drive == 0 and thrust <= 0 and not n.has("rotor"): w.append("Нечем двигаться: нужны колёса, гусеницы или винты")
	if n.get("rotor", 0) == 1 and not n.has("tail"): w.append("Без хвостового винта вертолёт закрутит")
	if n.has("rotor") and rl * 900.0 < m: w.append("Слишком тяжёлый для этого числа несущих винтов")
	if heat > cool: w.append("Мотор будет перегреваться: поставь радиатор внутрь блока")
	if area > 0 and thrust > 0 and not n.has("rotor"):
		if not n.has("stab"): w.append("Нет стабилизатора: не будет управления по высоте")
		if not n.has("fin"): w.append("Нет киля: будет рыскать")
		if lift.z < com.z + 0.05: w.append("Центр масс (жёлтый) должен быть впереди синего, иначе самолёт неустойчив")
		elif lift.z > com.z + 1.6: w.append("Центр масс слишком далеко впереди: нос будет тяжёлым")
		if thrust / (m * 9.8) < 0.2: w.append("Мало тяги для взлёта")
	warn.text = "\n".join(w.map(func(s): return "• " + s))
	warn.visible = not w.is_empty()

func _in_grid(q: Vector3i) -> bool:
	return absi(q.x) <= LIM_X and q.y >= 0 and q.y <= LIM_Y and absi(q.z) <= LIM_Z

## Куда попадает луч: [клетка, нормаль] или пусто. Пол даёт клетку под ним.
func _pick(at: Vector2) -> Array:
	var o := cam.project_ray_origin(at)
	var d := cam.project_ray_normal(at)
	var best := INF
	var res := []
	for q in occ:
		var h = AABB(Vector3(q) - Vector3.ONE * 0.5, Vector3.ONE).intersects_ray(o, d)
		if h != null and o.distance_to(h) < best:
			best = o.distance_to(h)
			var l: Vector3 = h - Vector3(q)
			var ax := l.abs().max_axis_index()
			var n := Vector3i.ZERO
			n[ax] = 1 if l[ax] > 0 else -1
			res = [q, n]
	if res.is_empty() and d.y < 0:
		var t := (-0.5 - o.y) / d.y
		var p := o + d * t
		var q := Vector3i(roundi(p.x), -1, roundi(p.z))
		if absi(q.x) <= LIM_X and absi(q.z) <= LIM_Z:
			res = [q, Vector3i.UP]
	return res

func _free(id: String, c: Vector3i) -> bool:
	for q in Parts.cells(id, c, last_cfg.get(id, {})):
		if occ.has(q) or not _in_grid(q):
			return false
	return true

## Подбирает якорь для установки: крупные детали отодвигаются от грани.
func _fit(id: String, hit: Array) -> Variant:
	for i in range(1, 4):
		var c: Vector3i = hit[0] + hit[1] * i
		if _free(id, c):
			if id == "turret" and sym and c.x != 0 and absi(c.x) < 2:
				return null
			return c
	return null

func _place(hit: Array) -> void:
	var c = _fit(tool_id, hit)
	if c == null:
		note("Сюда не помещается: занято или край площадки")
		return
	_push()
	if tool_id == "cockpit":
		for k in design.keys():
			if design[k][0] == "cockpit":
				design.erase(k)
	var ng: Dictionary = last_cfg.get(tool_id, {})
	design[c] = [tool_id, rot, ng.duplicate()]
	_join(c)
	var mc := Vector3i(-c.x, c.y, c.z)
	if sym and c.x != 0 and tool_id != "cockpit" and _free(tool_id, mc):
		design[mc] = [tool_id, Parts.mirror_rot(rot), Parts.mirror_cfg(ng)]
		_join(mc)
	refresh()

func _delete(hit: Array) -> void:
	if not occ.has(hit[0]):
		return
	_push()
	var c: Vector3i = occ[hit[0]]
	var id: String = design[c][0]
	design.erase(c)
	var mc := Vector3i(-c.x, c.y, c.z)
	if sym and design.has(mc) and design[mc][0] == id:
		design.erase(mc)
	refresh()

func _act(at: Vector2, del: bool) -> void:
	if sculpt and not del:
		_pick_points(at)
		return
	var h := _pick(at)
	if tune and not del:
		sel = occ[h[0]] if not h.is_empty() and occ.has(h[0]) else null
		_show_panel()
		return
	if h.is_empty():
		return
	if del: _delete(h)
	else: _place(h)

func _unhandled_input(e: InputEvent) -> void:
	if not visible:
		return
	if sculpt and _pull_input(e):
		return
	if e is InputEventScreenTouch:
		if e.pressed: touches[e.index] = e.position
		else: touches.erase(e.index)
		if touches.size() >= 2:
			multi = true
			var k := touches.values()
			pinch = k[0].distance_to(k[1])
	elif e is InputEventScreenDrag and touches.has(e.index):
		var old: Vector2 = touches[e.index]
		touches[e.index] = e.position
		if touches.size() == 2:
			var k := touches.values()
			var d: float = k[0].distance_to(k[1])
			dist = clampf(dist * pinch / maxf(d, 10.0), 4.0, 40.0)
			pinch = d
			_pan((e.position - old) * 0.5)
	elif e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if e.pressed:
				drag = true
				multi = touches.size() > 1
				press_at = e.position
				moved = 0.0
			else:
				if drag and moved < 14.0 and not multi:
					_act(e.position, erase or e.button_index == MOUSE_BUTTON_RIGHT)
				drag = false
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: dist = maxf(dist * 0.9, 4.0)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: dist = minf(dist * 1.1, 40.0)
	elif e is InputEventMouseMotion:
		if drag and touches.size() < 2:
			moved += e.relative.length()
			if moved >= 14.0 and not multi:
				yaw -= e.relative.x * 0.007
				pitch = clampf(pitch + e.relative.y * 0.007, -0.5, 1.5)
		elif e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_pan(e.relative)
		if e.device != InputEvent.DEVICE_ID_EMULATION:
			_hover(e.position)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_R: rot += 1; _sync()
			KEY_G: _toggle_sculpt()
			KEY_X: erase = not erase; tune = false; sculpt = false; _show_panel(); _sync()
			KEY_C: tune = not tune; sculpt = false; erase = false; sel = null; _show_panel(); _sync()
			KEY_V: xray = not xray; _sync(); _apply_xray()
			KEY_M: sym = not sym; _sync()
			KEY_Z: _undo()
			KEY_T, KEY_ENTER: _go()

func _pan(d: Vector2) -> void:
	focus += (-cam.global_basis.x * d.x + cam.global_basis.y * d.y) * dist * 0.0016
	focus = focus.clamp(Vector3(-6, 0, -9), Vector3(6, 6, 9))

func _hover(at: Vector2) -> void:
	var h := _pick(at)
	var c = null
	if not h.is_empty() and not erase and not tune and not sculpt:
		c = _fit(tool_id, h)
	var key := str(c) + tool_id + str(rot)
	if key == ghost_key:
		return
	ghost_key = key
	if ghost:
		ghost.queue_free()
		ghost = null
	if c != null:
		ghost = Parts.visual(tool_id, c, last_cfg.get(tool_id, {}))
		ghost.transform = Parts.place(c, rot, tool_id, last_cfg.get(tool_id, {}))
		add_child(ghost)
		for m in ghost.find_children("*", "MeshInstance3D", true, false):
			m.material_override = _flat(Color(0.5, 1, 0.5, 0.35))

func _process(dt: float) -> void:
	if not visible:
		return
	push_t = maxf(push_t - dt, 0.0)
	if dirty: # не чаще раза в кадр, чтобы ползунки шли плавно
		dirty = false
		refresh()
		_summary()
	if note_t > 0.0:
		note_t -= dt
		if note_t <= 0.0:
			_sync()
	cam.position = focus + Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * dist
	cam.look_at(focus)

func activate(on: bool) -> void:
	visible = on
	ui.visible = on
	touches.clear()
	drag = false
	if ghost:
		ghost.queue_free()
		ghost = null
	if on:
		cam.make_current()
