extends Node3D
## Ангар: сборка машины из деталей по сетке 1 м.

const Parts := preload("res://parts.gd")
const Track := preload("res://track.gd")
const Vehicle := preload("res://vehicle.gd")
const LIM_X := 8
const LIM_Y := 7
const LIM_Z := 10

signal test_requested(spot)

var design := {}
var occ := {}
var undo: Array = []
var nodes := {}
var tracks: Array = []
var tool_id := "armor"
var erase := false
var sym := true
var rot := 0
var paint := 0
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
var btn_paint: Button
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
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 50.0
	add_child(sun)
	_floor()
	com_mark = _mark(Color(1, 0.85, 0.1))
	lift_mark = _mark(Color(0.2, 0.65, 1))
	_make_icons()
	_build_ui()
	if not load_slot("auto"):
		design = Parts.template("Танк")
	refresh()

func _floor() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(LIM_X * 2 + 1, LIM_Z * 2 + 1)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.21, 0.2)
	m.roughness = 0.9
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
	var lm := _flat(Color(0.55, 0.6, 0.62))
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
		c.size = {"wing": 3.4, "turret": 5.2, "rotor": 6.0, "prop": 3.0, "fin": 2.5, "stab": 2.2, "auto": 2.4, "tail": 2.2}.get(id, 1.65)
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
	b.add_theme_font_size_override("font_size", 17)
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
	m.add_theme_font_size_override("font_size", 17)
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
	top.add_child(_menu("Чертежи", Parts.TEMPLATES, func(i): _push(); design = Parts.template(Parts.TEMPLATES[i]); refresh()))
	var sl := []
	for i in 5: sl.append("Сохранить в ячейку %d" % (i + 1))
	for i in 5: sl.append("Загрузить ячейку %d" % (i + 1))
	top.add_child(_menu("Мои машины", sl, _slot))
	btn_erase = _button("Удалять", func(): erase = not erase; _sync(), 96)
	btn_erase.toggle_mode = true
	btn_erase.tooltip_text = "Клавиша X или правая кнопка мыши"
	top.add_child(btn_erase)
	btn_rot = _button("Поворот", func(): rot += 1; _sync(), 118)
	top.add_child(btn_rot)
	btn_sym = _button("Зеркало", func(): sym = not sym; _sync(), 96)
	btn_sym.toggle_mode = true
	top.add_child(btn_sym)
	btn_paint = _button("", func(): paint = (paint + 1) % Parts.PAINTS.size(); Parts.set_paint(paint); _sync(); save_slot("auto"), 130)
	top.add_child(btn_paint)
	top.add_child(_button("Отмена", _undo))
	top.add_child(_button("Очистить", func(): _push(); design = {Vector3i(0, 1, 0): ["cockpit", 0]}; refresh()))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	spot_opt = OptionButton.new()
	spot_opt.focus_mode = Control.FOCUS_NONE
	spot_opt.custom_minimum_size = Vector2(120, 46)
	spot_opt.add_theme_font_size_override("font_size", 17)
	spot_opt.get_popup().add_theme_font_size_override("font_size", 20)
	spot_opt.get_popup().add_theme_constant_override("v_separation", 14)
	for s in ["Старт: авто"] + Array(preload("res://world.gd").SPAWNS):
		spot_opt.add_item(s)
	top.add_child(spot_opt)
	var go := _button("ИСПЫТАТЬ", _go, 130)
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
	var tb := HBoxContainer.new()
	tb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot.add_child(tb)
	for i in Parts.CATS.size():
		var b := _button(Parts.CATS[i], func(): _set_cat(i), 120)
		b.toggle_mode = true
		b.custom_minimum_size.y = 40
		tabs.append(b)
		tb.add_child(b)
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 118
	bot.add_child(sc)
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
		var b := _button(d.name, func(): tool_id = id; erase = false; rot = 0; _sync(), 126)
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
	btn_paint.text = "Цвет: " + Parts.PAINTS[paint][0]
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(i == cat)
	for id in part_btns:
		part_btns[id].set_pressed_no_signal(id == tool_id and not erase)
	var d: Dictionary = Parts.T[tool_id]
	info.text = "Режим удаления: нажми на деталь" if erase else "%s — %d кг. %s" % [d.name, d.mass, d.info]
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
		a.append([c.x, c.y, c.z, design[c][0], design[c][1]])
	var f := FileAccess.open("user://car_%s.json" % n, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({paint = paint, parts = a}))

func load_slot(n: String) -> bool:
	var path := "user://car_%s.json" % n
	if not FileAccess.file_exists(path):
		return false
	var j = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not j is Dictionary or not j.get("parts") is Array:
		return false
	var d := {}
	for a in j.parts:
		if a is Array and a.size() == 5 and Parts.T.has(a[3]):
			d[Vector3i(int(a[0]), int(a[1]), int(a[2]))] = [a[3], int(a[4])]
	if d.is_empty():
		return false
	design = d
	paint = clampi(int(j.get("paint", 0)), 0, Parts.PAINTS.size() - 1)
	Parts.set_paint(paint)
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
		refresh()

func refresh() -> void:
	occ.clear()
	for n in model.get_children():
		n.queue_free()
	nodes.clear()
	var tn := {}
	for c in design:
		for q in Parts.cells(design[c][0], c):
			occ[q] = c
		var v := Parts.visual(design[c][0], c)
		v.position = Vector3(c)
		v.basis = Parts.basis_of(design[c][1])
		model.add_child(v)
		nodes[c] = v
		if design[c][0] == "track":
			tn[c] = v
	Track.build_all(tn, model)
	_stats()
	save_slot("auto")
	ghost_key = ""

func _stats() -> void:
	var m := 0.0
	var com := Vector3.ZERO
	var pw := 0.0
	var vol := 0.0
	var lift := Vector3.ZERO
	var lw := 0.0
	var area := 0.0
	var thrust := 0.0
	var n := {}
	for c in design:
		var id: String = design[c][0]
		var d: Dictionary = Parts.T[id]
		var p := Vector3(c) + Parts.basis_of(design[c][1]) * Parts.center(id, c)
		n[id] = n.get(id, 0) + 1
		m += d.mass
		com += p * d.mass
		pw += d.get("power", 0.0)
		vol += d.vol
		if id == "wing" or id == "stab":
			var w := 6.0 * 4.6 if id == "wing" else 2.0 * 3.4 * 0.7
			lift += (p + Vector3(0, 0, -0.45 if id == "wing" else -0.2)) * w
			lw += w
			if id == "wing": area += 6.0
		if id == "prop": thrust += 18000.0
		if id == "jet": thrust += 40000.0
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
	if n.has("rotor"): t += "\nПодъёмная сила: %.1f т" % (n.rotor * 7.3)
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
	if n.has("rotor") and n.rotor * 6500 < m: w.append("Слишком тяжёлый для этого числа несущих винтов")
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
	for q in Parts.cells(id, c):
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
	design[c] = [tool_id, rot]
	var mc := Vector3i(-c.x, c.y, c.z)
	if sym and c.x != 0 and tool_id != "cockpit" and _free(tool_id, mc):
		design[mc] = [tool_id, Parts.mirror_rot(rot)]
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
	var h := _pick(at)
	if h.is_empty():
		return
	if del: _delete(h)
	else: _place(h)

func _unhandled_input(e: InputEvent) -> void:
	if not visible:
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
			KEY_X: erase = not erase; _sync()
			KEY_M: sym = not sym; _sync()
			KEY_Z: _undo()
			KEY_T, KEY_ENTER: _go()

func _pan(d: Vector2) -> void:
	focus += (-cam.global_basis.x * d.x + cam.global_basis.y * d.y) * dist * 0.0016
	focus = focus.clamp(Vector3(-6, 0, -9), Vector3(6, 6, 9))

func _hover(at: Vector2) -> void:
	var h := _pick(at)
	var c = null
	if not h.is_empty() and not erase:
		c = _fit(tool_id, h)
	var key := str(c) + tool_id + str(rot)
	if key == ghost_key:
		return
	ghost_key = key
	if ghost:
		ghost.queue_free()
		ghost = null
	if c != null:
		ghost = Parts.visual(tool_id, c)
		ghost.position = Vector3(c)
		ghost.basis = Parts.basis_of(rot)
		add_child(ghost)
		for m in ghost.find_children("*", "MeshInstance3D", true, false):
			m.material_override = _flat(Color(0.5, 1, 0.5, 0.35))

func _process(dt: float) -> void:
	if not visible:
		return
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
