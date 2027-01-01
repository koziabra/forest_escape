extends VBoxContainer
## Чертёж «своей схемы»: детали можно выбирать и таскать пальцем в трёх видах

const C := preload("res://scripts/custom.gd")
const D := preload("res://scripts/design.gd")
const ACC := Color(1, .52, .16)
const VIEWS := ["Сверху", "Сбоку", "Сзади"]

var h: Node3D                # ангар
var sel := 0
var view := 0
var pad: Control
var undo: Array = []
var _scale := 1.0            # пикселей на метр
var _mid := Vector2.ZERO
var _drag := false
var _side := 1.0
var _grab := Vector3.ZERO
var _from := Vector2.ZERO
var _moved := false

func setup(hangar: Node3D) -> void:
	h = hangar
	add_theme_constant_override("separation", 6)
	var r := _row()
	var bg := ButtonGroup.new()
	for i in 3:
		var b := _b(r, VIEWS[i], func():
			view = i
			pad.queue_redraw())
		b.toggle_mode = true
		b.button_group = bg
		b.button_pressed = i == view
	pad = Control.new()
	pad.custom_minimum_size.y = 232
	pad.clip_contents = true
	pad.draw.connect(_paint)
	pad.gui_input.connect(_input_pad)
	add_child(pad)
	r = _row()
	for t in C.ADD: _b(r, "+ " + C.DEF[t].n, _add.bind(t))
	r = _row()
	_b(r, "Копия", _copy)
	_b(r, "Удалить", _del)
	_b(r, "Отменить", _undo)
	_b(r, "Отцентровать", func():
		_keep()
		h.toast(C.balance(h.d, D.compute))
		_changed())

func _row() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 4)
	add_child(r)
	return r

func _b(r: Control, t: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size.y = 40
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 13)
	for k in ["normal", "hover", "pressed"]:
		var s: StyleBoxFlat = h.theme_sb(k)
		s.content_margin_left = 4
		s.content_margin_right = 4
		b.add_theme_stylebox_override(k, s)
	b.pressed.connect(f)
	r.add_child(b)
	return b

func part() -> Dictionary:
	sel = clampi(sel, 0, h.d.parts.size() - 1)
	return h.d.parts[sel]

func _keep() -> void:
	undo.append(h.d.parts.duplicate(true))
	if undo.size() > 30: undo.pop_front()

func _changed() -> void:
	h._dirty = true
	h._list.call_deferred()
	pad.queue_redraw()

func _undo() -> void:
	if undo.is_empty():
		h.toast("Отменять нечего")
		return
	h.d.parts = undo.pop_back()
	_changed()

func _room(q: Dictionary) -> bool:
	if h.d.parts.size() >= C.MAX_PARTS:
		h.toast("Больше %d деталей нельзя" % C.MAX_PARTS)
		return false
	if q.t == "motor" and C.motors(h.d.parts) + C.inst(q).size() > C.MAX_MOTORS:
		h.toast("Больше %d моторов нельзя" % C.MAX_MOTORS)
		return false
	return true

func _add(t: String) -> void:
	# новая деталь сразу соразмерна аппарату
	var e: float = maxf(h.st.extent.x, h.st.extent.z) * 100.0
	var q := C.make(t)
	match t:
		"motor": q.merge({"x": snappedf(e * .6, .5), "z": 0.0, "y": 2.0}, true)
		"wing": q.merge({"span": snappedf(clampf(e * 2.0, 10, 700), 1), "chord": snappedf(clampf(e * .4, 3, 220), .5)}, true)
		"fin": q.merge({"mir": 0, "z": snappedf(-e * .7, .5), "h": snappedf(clampf(e * .3, 2, 150), .5), "chord": snappedf(clampf(e * .25, 2, 120), .5)}, true)
		"body": q.merge({"mir": 1, "x": snappedf(e * .5, .5), "len": snappedf(clampf(e * .6, 5, 500), 1), "dia": snappedf(clampf(e * .1, 2, 60), .5)}, true)
		"beam": q.merge({"mir": 0, "len": snappedf(clampf(e, 3, 400), 1), "dia": snappedf(clampf(e * .03, .4, 12), .2)}, true)
	if not _room(q): return
	_keep()
	h.d.parts.append(q)
	h.d.parts = C.clean(h.d.parts)
	sel = h.d.parts.size() - 1
	_changed()

func _copy() -> void:
	var q: Dictionary = part().duplicate()
	if q.t in ["bat", "load"]:
		h.toast("Эта деталь одна на аппарат")
		return
	if not _room(q): return
	_keep()
	q.z = clampf(q.z - 10.0, -300, 300)
	h.d.parts.append(q)
	sel = h.d.parts.size() - 1
	_changed()

func _del() -> void:
	var t: String = part().t
	var n := 0
	for q in h.d.parts: n += int(q.t == t)
	if t in ["bat", "load"] or (t in ["motor", "body"] and n == 1):
		h.toast("Без этой детали аппарат не соберётся")
		return
	_keep()
	h.d.parts.remove_at(sel)
	sel = 0
	_changed()

# ------------------------------------------------------------------ чертёж
func flat(p: Vector3) -> Vector2: # метры, оси физики → плоскость вида
	match view:
		0: return Vector2(p.x, p.z)
		1: return Vector2(p.z, -p.y)
	return Vector2(p.x, -p.y)

func px(p: Vector3) -> Vector2: return pad.size * .5 + (flat(p) - _mid) * _scale

## Контуры детали в пикселях
func shapes(q: Dictionary) -> Array:
	var out := []
	if q.t == "wing":
		var g := C.wing_geo(q)
		for s: float in [-1.0, 1.0]:
			var a: Vector3 = g.root + Vector3(s * q.x * .01, 0, 0)
			var dh := deg_to_rad(q.dihed)
			var b: Vector3 = a + Vector3(s * g.semi * cos(dh), g.semi * sin(dh), g.semi * tan(deg_to_rad(q.sweep)))
			out.append(_poly([a - Vector3(0, 0, g.cr * .25), b - Vector3(0, 0, g.cr * q.taper * .25), b + Vector3(0, 0, g.cr * q.taper * .75), a + Vector3(0, 0, g.cr * .75)]))
		return out
	for p: Vector3 in C.inst(q):
		match String(q.t):
			"fin":
				var c: float = q.chord * .01
				var b := p + Vector3(0, q.h * .01, q.h * .01 * tan(deg_to_rad(q.sweep)))
				out.append(_poly([p - Vector3(0, 0, c * .5), b - Vector3(0, 0, c * q.taper * .5), b + Vector3(0, 0, c * q.taper * .5), p + Vector3(0, 0, c * .5)]))
			"body", "beam":
				var z: Vector3 = (Vector3.ONE * q.dia + C.axis(q) * (q.len - q.dia)) * .005
				out.append(_rect(p, z))
			"bat": out.append(_rect(p, Vector3(.02, .02, .05) * clampf(70.0 / _scale * 2.0, .4, 6)))
			"load": out.append(_rect(p, Vector3(.025, .025, .04) * clampf(70.0 / _scale * 2.0, .4, 6)))
			"motor":
				var r: float = h.st.get("D", .1) * .5
				out.append(_rect(p, Vector3(r, .004, r) if int(q.dir) == 0 else Vector3(r, r, .004)))
	return out

func _poly(v: Array) -> PackedVector2Array:
	var o := PackedVector2Array()
	for p in v: o.append(px(p))
	return o

func _rect(c: Vector3, z: Vector3) -> PackedVector2Array:
	var a := px(c)
	var e := flat(z).abs() * _scale
	e = e.max(Vector2(1.5, 1.5))
	return PackedVector2Array([a - e, a + Vector2(e.x, -e.y), a + e, a + Vector2(-e.x, e.y)])

func _fit() -> void:
	_scale = 1000.0      # меряем крупно, чтобы не мешала минимальная толщина линий
	_mid = Vector2.ZERO
	var half := pad.size * .5
	var r := Rect2()
	var first := true
	for q in h.d.parts:
		if q.t in ["bat", "load"]: continue
		for s in shapes(q):
			for v: Vector2 in s:
				if first: r = Rect2(v - half, Vector2.ZERO)
				else: r = r.expand(v - half)
				first = false
	r = Rect2(r.position / _scale, r.size / _scale)
	_mid = r.get_center()
	_scale = minf((pad.size.x - 36) / maxf(r.size.x, .05), (pad.size.y - 40) / maxf(r.size.y, .05))

func _paint() -> void:
	if not h.st.has("cg"): return      # расчёт ещё от прежней схемы
	if not _drag: _fit()
	pad.draw_rect(Rect2(Vector2.ZERO, pad.size), Color(.03, .05, .075))
	var step := .1
	while step * _scale < 16: step *= 2.0 if absf(fmod(log(step) / log(10) + 9.0, 1.0)) > .1 else 5.0
	var z0 := px(Vector3.ZERO)
	for i in range(-60, 61):
		var x := z0.x + i * step * _scale
		var y := z0.y + i * step * _scale
		var c := Color(.5, .7, 1, .16 if i == 0 else .06)
		if x > 0 and x < pad.size.x: pad.draw_line(Vector2(x, 0), Vector2(x, pad.size.y), c)
		if y > 0 and y < pad.size.y: pad.draw_line(Vector2(0, y), Vector2(pad.size.x, y), c)
	var order := ["beam", "wing", "body", "fin", "bat", "load", "motor"]
	part()
	for t in order:
		for i in h.d.parts.size():
			if h.d.parts[i].t == t and i != sel: _one(h.d.parts[i], false)
	_one(h.d.parts[sel], true)
	var f := pad.get_theme_default_font()
	var cg := px(h.st.cg)
	pad.draw_circle(cg, 6, Color(.2, .9, .5))
	pad.draw_string(f, cg + Vector2(9, 5), "ЦМ", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(.4, 1, .65))
	if view != 2 and h.st.cls != "copter" and h.st.has("np"):
		var n := px(Vector3(h.st.cg.x, h.st.cg.y, h.st.np))
		pad.draw_arc(n, 6, 0, TAU, 16, Color(1, .85, .3), 2)
		pad.draw_string(f, n + Vector2(-5, 21), "Ф", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, .85, .3))
	pad.draw_string(f, Vector2(8, 16), ["Нос вверху", "Нос слева", "Вид сзади"][view], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, .6))
	pad.draw_string(f, Vector2(8, pad.size.y - 7), "Клетка %d см" % roundi(step * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, .45))

func _one(q: Dictionary, on: bool) -> void:
	var col: Color = {"motor": Color(.55, .8, 1), "wing": Color(.75, .8, .88), "fin": Color(.85, .7, .9), "body": Color(.62, .67, .74), "beam": Color(.5, .55, .6), "bat": Color(.95, .8, .3), "load": Color(.95, .4, .3)}[q.t]
	if on: col = ACC
	if q.t == "motor":
		var face := (view == 0) == (int(q.dir) == 0) and (view != 1)
		for p: Vector3 in C.inst(q):
			var c := px(p)
			if face:
				var r: float = h.st.get("D", .1) * .5 * _scale
				pad.draw_circle(c, r, Color(col, .13))
				pad.draw_arc(c, r, 0, TAU, 40, Color(col, .8), 2.0 if on else 1.2, true)
			else:
				var s := _rect(p, Vector3(h.st.get("D", .1) * .5, 0, 0) if view != 1 else (Vector3(0, 0, h.st.get("D", .1) * .5) if int(q.dir) == 0 else Vector3(0, h.st.get("D", .1) * .5, 0)))
				pad.draw_polyline(s, col, 2)
			pad.draw_circle(c, 7 if on else 5, col)
		return
	for s: PackedVector2Array in shapes(q):
		var a := 0.0
		for i in s.size(): a += s[i].cross(s[(i + 1) % s.size()])
		if absf(a) > 12.0: pad.draw_colored_polygon(s, Color(col, .32 if on else .2))
		var l := s.duplicate()
		l.append(s[0])
		pad.draw_polyline(l, col, 2.5 if on else 1.3, true)

func _dist(q: Dictionary, at: Vector2) -> float:
	var best := 1e9
	if q.t == "motor":
		for p in C.inst(q): best = minf(best, maxf(px(p).distance_to(at) - 8.0, 0))
		return best
	for s: PackedVector2Array in shapes(q):
		if Geometry2D.is_point_in_polygon(at, s): return 0.0
		for i in s.size(): best = minf(best, Geometry2D.get_closest_point_to_segment(at, s[i], s[(i + 1) % s.size()]).distance_to(at))
	return best

func _input_pad(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		pad.accept_event()
		if e.pressed:
			var best := 1e9
			var pick := -1
			for i in h.d.parts.size():
				var q: Dictionary = h.d.parts[i]
				var s := _dist(q, e.position)
				if s > 24.0: continue
				s += {"motor": 0, "load": 2, "bat": 2, "fin": 4, "beam": 6, "wing": 9, "body": 11}[q.t] - (3 if i == sel else 0)
				if s < best:
					best = s
					pick = i
			if pick < 0: return
			sel = pick
			_drag = true
			_moved = false
			_from = e.position
			var q := part()
			_grab = Vector3(q.x, q.y, q.z)
			# у пары можно тащить любую половину
			_side = -1.0 if view != 1 and C.inst(q).size() == 2 and px(C.inst(q)[0]).distance_to(e.position) < px(C.inst(q)[1]).distance_to(e.position) else 1.0
			if q.x < 0 and C.inst(q).size() == 2: _side = -_side
			h._list.call_deferred()
			h._dirty = true
			pad.queue_redraw()
		elif _drag:
			_drag = false
			_changed()
	elif e is InputEventMouseMotion and _drag:
		pad.accept_event()
		var v: Vector2 = (e.position - _from) / _scale * 100.0
		if not _moved:
			if e.position.distance_to(_from) < 6: return
			_moved = true
			_keep()
		var q := part()
		var fixed: bool = q.t in ["wing", "bat", "load"]
		if view != 1 and not fixed:
			q.x = snappedf(clampf(_grab.x + v.x * _side, -300, 300), .5)
			if int(q.get("mir", 0)) == 0 and absf(q.x) * _scale * .01 < 7: q.x = 0.0 # прилипает к оси
		if view == 0: q.z = snappedf(clampf(_grab.z - v.y, -300, 300), .5)
		if view == 1: q.z = snappedf(clampf(_grab.z - v.x, -300, 300), .5)
		if view != 0: q.y = snappedf(clampf(_grab.y - v.y, -100, 100), .5)
		h._dirty = true
		pad.queue_redraw()
