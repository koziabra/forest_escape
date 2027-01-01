extends Node3D
## Показ перед инвесторами: трибуна и зрители, разговор до полёта, программа полёта, решение.
## Без инвесторов (show = false) работает как бесплатная репетиция той же программы.

signal finished(result: Dictionary)

const L := preload("res://scripts/lib.gd")
const K := preload("res://scripts/career.gd")
const R := preload("res://scripts/price.gd")
const Hangar := preload("res://scripts/hangar.gd")

var fl: Node3D
var job: Dictionary
var show := true
var phase := "fly"           # pitch, fly, result
var tasks: Array = []
var cur := 0
var left := 0.0
var mood := 50.0             # общий интерес, виден на экране
var price := 0
var prize := 0
var trust := [0.0, 0.0, 0.0]
var brag := [false, false, false]
var people: Array = []       # инвесторы
var crowd: Array = []
var ui: Control
var box: VBoxContainer
var _hold := 0.0
var _prev := Vector3.ZERO
var _rough := 0.0
var _rn := 0
var _ask := 0
var _t := 0.0
var _done_t := -1.0
var _crash := false
var _hits0 := 0
var _verdict: Array = []
var _drops := 0
const STAND := Vector3(-13, 0, 7)

func setup(f: Node3D, j: Dictionary, real: bool, pay: int) -> void:
	fl = f
	job = j
	show = real
	prize = pay
	price = R.total(fl.d, fl.s)
	left = job.limit
	var prev := Vector3.ZERO
	for t0 in job.tasks:
		var t: Dictionary = t0.duplicate(true)
		if t.t == "land" and fl.s.plane: t = {"t": "ring", "p": [0, 22, 30], "r": 18, "n": "Вернись и пройди над стартом"}
		if t.has("p"):
			var g: float = fl.world.height(t.p[0], -t.p[2])
			t.pos = Vector3(t.p[0], g + t.p[1], -t.p[2])
			var r: float = t.get("r", 5.0)
			if t.t == "ring":
				r = maxf(r * (2.0 if fl.s.plane and r < 10 else 1.0), fl.s.extent.x * 2.5)
				t.node = _ring(t.pos, r, prev)
			elif t.t == "hover":
				r = maxf(4.0, fl.s.extent.x * 2.0)
				t.node = _ring(t.pos, r, t.pos + Vector3.UP)
			elif t.t == "drop": t.node = _mark(t.pos, r)
			t.r = r
			prev = t.pos
		tasks.append(t)
	fl.dr.crashed.connect(func(dv): if dv > fl.s.strength: _crash = true)
	fl.dropped.connect(_on_drop)
	_prev = fl.dr.global_position
	if show:
		_stand()
		phase = "pitch"
		fl.hud.visible = false
		_panel()
		_question()
	_paint()

# ------------------------------------------------------------------ предметы на полигоне
func _ring(p: Vector3, r: float, from: Vector3) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.position = p
	var dir := p - from
	var flat := absf(dir.normalized().y) > .9
	if flat: n.rotation_degrees.x = 90
	else: n.look_at_from_position(p, p + dir, Vector3.UP)
	var w := clampf(r * .035, .1, .6)
	var m := L.glow(Color(1, .5, .1), 2.0)
	var o := L.add(n, L.tor(r - w, r + w), m, Vector3.ZERO, Vector3(90, 0, 0))
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.set_meta("m", m)
	return n

func _mark(p: Vector3, r: float) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.position = p + Vector3(0, .12, 0)
	var m := L.glow(Color(1, .5, .1), 1.6)
	for k in 3: L.add(n, L.tor(r * (k + 1) / 3.0 - .18, r * (k + 1) / 3.0 + .18), m).scale.y = .25
	var pole := L.add(n, L.cyl(.12, .12, 9, 8), m, Vector3(0, 4.5, 0))
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.set_meta("m", m)
	return n

func _paint() -> void:
	for i in tasks.size():
		if not tasks[i].has("node"): continue
		var m: StandardMaterial3D = tasks[i].node.get_meta("m")
		var c := Color(.25, .9, .4) if i < cur else (Color(1, .5, .1) if i == cur else Color(.45, .5, .55))
		m.albedo_color = c
		m.emission = c
		m.emission_energy_multiplier = 3.0 if i == cur else .5
		tasks[i].node.visible = i >= cur

func _stand() -> void:
	var g: float = fl.world.height(STAND.x, STAND.z)
	var st := Node3D.new()
	add_child(st)
	st.position = Vector3(STAND.x, g, STAND.z)
	st.look_at_from_position(st.position, Vector3(0, g, -3))      # -z трибуны смотрит на площадку
	var conc := L.mat("concrete", Color(.8, .8, .78), .9, 0, .5)
	var steel := L.mat("metal", Color(.5, .52, .55), .45, .7, .8)
	L.add(st, L.bevel(9, .24, 2.4, .05), conc, Vector3(0, .12, .3))
	for k in 2: L.add(st, L.bevel(9, .5 + k * .5, 1.1, .05), conc, Vector3(0, .25 + k * .25, 2.1 + k * 1.1))
	# ограждение и навес
	for x in 7: L.add(st, L.cyl(.025, .025, 1.0, 8), steel, Vector3(-4.2 + x * 1.4, .74, -.75))
	L.add(st, L.cyl(.03, .03, 8.5, 8), steel, Vector3(0, 1.24, -.75), Vector3(0, 0, 90))
	for x: float in [-4.3, 4.3]:
		L.add(st, L.cyl(.06, .06, 4.2, 10), steel, Vector3(x, 2.1, 3.9))
		L.add(st, L.cyl(.05, .05, 3.4, 10), steel, Vector3(x, 1.7, -.7))
	L.add(st, L.bevel(9.4, .1, 5.4, .03), L.mat("", Color(.72, .22, .05), .7, 0, 1), Vector3(0, 3.8, 1.5), Vector3(-9, 0, 0))
	for i in 3:
		var w: Dictionary = K.WHO[i]
		var q := _person(st, Vector3((1 - i) * 1.9, .24, 0), w.suit, w.hair, i == 0)
		people.append(q)
		var tag := Label3D.new()
		tag.text = w.n
		tag.font_size = 48
		tag.pixel_size = .0032
		tag.outline_size = 14
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = Vector3(0, 2.05, 0)
		q.n.add_child(tag)
		q.tag = tag
	var cols := [Color(.2, .3, .45), Color(.35, .36, .38), Color(.16, .3, .2), Color(.5, .2, .18), Color(.6, .58, .5)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 2:
		for i in 6:
			if fl.world.gfx == 0 and i % 2: continue
			crowd.append(_person(st, Vector3(-3.6 + i * 1.42 + rng.randf_range(-.2, .2), .5 + k * .5, 2.1 + k * 1.1), cols[rng.randi() % 5], [Color(.1, .07, .05), Color(.35, .2, .1), Color(.6, .45, .25)][rng.randi() % 3], rng.randf() > .5, false))

func _person(par: Node3D, p: Vector3, suit: Color, hair: Color, lady: bool, fine := true) -> Dictionary:
	var n := Node3D.new()
	par.add_child(n)
	n.position = p
	n.scale = Vector3.ONE * (.95 if lady else 1.02)
	var cloth := L.mat("", suit, .8, 0, 1)
	var dark := L.mat("", Color(.05, .05, .07), .8, 0, 1)
	var skin := L.mat("", Color(.78, .56, .43), .6, 0, 1)
	for x: float in [-1, 1]: L.add(n, L.cyl(.085, .065, .86, 10), dark, Vector3(x * .1, .43, 0))
	var torso := L.add(n, L.lathe([[-.34, .05], [-.33, .16], [-.1, .15], [.12, .19], [.26, .2], [.32, .12], [.36, .06]], 16), cloth, Vector3(0, 1.14, 0), Vector3(-90, 0, 0))
	torso.scale = Vector3(1.05, .68, 1)
	var head := Node3D.new()
	n.add_child(head)
	head.position = Vector3(0, 1.63, 0)
	var sp := SphereMesh.new()
	sp.radius = .105
	sp.height = .26
	sp.radial_segments = 14
	sp.rings = 8
	L.add(head, sp, skin)
	var hm := SphereMesh.new()
	hm.radius = .118
	hm.height = .25
	hm.radial_segments = 14
	hm.rings = 8
	L.add(head, hm, L.mat("", hair, .7, 0, 1), Vector3(0, .035, .028))
	if lady and fine: L.add(head, L.bevel(.21, .3, .09, .04), L.mat("", hair, .7, 0, 1), Vector3(0, -.08, .085))
	if fine:
		var hm2 := L.mat("", hair.darkened(.3), .8, 0, 1)
		var white := L.mat("", Color(.95, .95, .93), .4, 0, 1)
		for x: float in [-1, 1]:
			var eye := L.add(head, L.cyl(.016, .016, .006, 12), white, Vector3(x * .038, .012, -.097), Vector3(90, 0, 0))
			eye.scale = Vector3(1.1, 1, .5)
			L.add(head, L.cyl(.007, .007, .006, 8), dark, Vector3(x * .038, .012, -.101), Vector3(90, 0, 0))
			L.add(head, L.box(.036, .007, .01), hm2, Vector3(x * .039, .036, -.098), Vector3(0, 0, x * 5))
			L.add(head, L.cyl(.02, .02, .012, 8), skin, Vector3(x * .105, .0, .005), Vector3(0, 0, 90))
		L.add(head, L.bevel(.022, .045, .026, .009), skin, Vector3(0, -.014, -.108))
		L.add(head, L.box(.045, .008, .01), L.mat("", Color(.62, .22, .2) if lady else Color(.55, .32, .27), .6, 0, 1), Vector3(0, -.058, -.092))
		L.add(n, L.cyl(.05, .058, .1, 12), skin, Vector3(0, 1.49, 0))
		L.add(n, L.box(.1, .26, .02), L.mat("", Color(.9, .9, .9), .7, 0, 1), Vector3(0, 1.3, -.125))
		L.add(n, L.box(.03, .22, .02), dark, Vector3(0, 1.28, -.137))
	var hands := []
	for x: float in [-1, 1]:
		var a := Node3D.new()
		n.add_child(a)
		a.position = Vector3(x * .21, 1.4, 0)
		a.rotation_degrees.z = x * 7
		L.add(a, L.cyl(.05, .04, .56, 8), cloth, Vector3(0, -.28, 0))
		if fine:
			var h := SphereMesh.new()
			h.radius = .045
			h.height = .1
			L.add(a, h, skin, Vector3(0, -.6, 0))
		hands.append(a)
	return {"n": n, "head": head, "arm": hands, "up": 0.0, "want": 0.0, "ph": randf() * TAU}

# ------------------------------------------------------------------ разговор
func _panel() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 5
	add_child(cl)
	ui = PanelContainer.new()
	ui.theme = Hangar.theme()
	ui.anchor_left = .5
	ui.anchor_right = .5
	ui.anchor_top = 1
	ui.anchor_bottom = 1
	ui.offset_left = -430
	ui.offset_right = 430
	ui.offset_top = -24
	ui.offset_bottom = -24
	ui.grow_vertical = Control.GROW_DIRECTION_BEGIN
	cl.add_child(ui)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	ui.add_child(box)

func _clear() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	ui.offset_top = -24

func _say(t: String, sz := 17, c := Color(.95, .96, .97)) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	box.add_child(l)
	return l

func _btn(t: String, f: Callable, hot := false) -> void:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size.y = 50
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER if hot else HORIZONTAL_ALIGNMENT_LEFT
	if hot:
		b.add_theme_stylebox_override("normal", Hangar.sb(Color(.78, .32, .06)))
		b.add_theme_stylebox_override("hover", Hangar.sb(Color(.88, .38, .08)))
	b.pressed.connect(f)
	box.add_child(b)

func _question() -> void:
	_clear()
	var s: Dictionary = fl.s
	var mins: float = s.time / 60.0
	var q: Array = [
		["Сколько стоит прототип и на чём вы сэкономили?", "Смета %s, вот каждая деталь." % R.rub(price), "Себестоимость втрое ниже рынка, проверять не нужно!", "Точно не считал."],
		["Сколько он держится в воздухе и что будет при отказе?", "По расчёту %d мин. Запас тяги %.1f." % [mins, s.twr], "%d мин, и сломаться он не может!" % (mins * 3.0), "Ещё не проверяли."],
		["Чем вы нас удивите?", "Разгоняется до %d км/ч. Смотрите сами." % (s.vtop * 3.6), "Выполню всё без единой ошибки, вы такого не видели!", "Это пока просто прототип."]][_ask]
	var w: Dictionary = K.WHO[_ask]
	_say("%s, %s" % [w.n, w.r], 15, Hangar.ACC)
	_say(q[0], 20)
	_btn(q[1], _answer.bind(0))
	_btn(q[2], _answer.bind(1))
	_btn(q[3], _answer.bind(2))
	people[_ask].want = .35

func _answer(k: int) -> void:
	# честный ответ слегка поднимает доверие, обещание сработает, только если полёт его подтвердит
	trust[_ask] = [6.0, 0.0, -6.0][k]
	brag[_ask] = k == 1
	people[_ask].want = 0.0
	mood += [3.0, 6.0, -3.0][k]
	_ask += 1
	if _ask < 3: _question()
	else: _brief()

func _brief() -> void:
	_clear()
	_say("Программа показа, %d с на всё" % job.limit, 15, Hangar.ACC)
	var t := ""
	for i in tasks.size(): t += ("   •   " if i else "") + K.task_text(tasks[i])
	_say(t, 17)
	_btn("К ПОЛЁТУ", func():
		phase = "fly"
		for q in people: q.tag.visible = true
		ui.visible = false
		fl.hud.visible = true, true)

# ------------------------------------------------------------------ полёт
func target() -> Variant:
	if phase != "fly" or cur >= tasks.size(): return null
	if tasks[cur].has("pos"): return tasks[cur].pos
	return fl.dr.home if tasks[cur].t == "land" else null

func progress() -> String:
	if cur >= tasks.size(): return "Программа выполнена!"
	var t: Dictionary = tasks[cur]
	if t.t in ["hover", "wing"] and _hold > 0.0: return K.task_text(t) + ": %.1f" % _hold
	return K.task_text(t)

func _physics_process(dt: float) -> void:
	if phase != "fly": return
	var dr: RigidBody3D = fl.dr
	var p := dr.global_position
	if dr.flying and _done_t < 0.0:
		left = maxf(left - dt, 0.0)
		_rough += minf(absf(dr.gload - 1.0), 2.0) + dr.angular_velocity.length() * .05
		_rn += 1
		mood = clampf(mood + (minf(dr.airspeed / maxf(fl.s.vtop, 1.0), 1.0) - .25) * dt * .8, 0, 100)
	if cur < tasks.size() and dr.flying: _check(tasks[cur], dr, p, dt)
	_prev = p
	if _done_t < 0.0 and (cur >= tasks.size() or left <= 0.0 or fl.over): _done_t = 0.0
	if _done_t >= 0.0:
		_done_t += dt / Engine.time_scale
		if _done_t > (1.6 if not fl.over else .1): _end()

func _check(t: Dictionary, dr: RigidBody3D, p: Vector3, dt: float) -> void:
	var ok := false
	match t.t:
		"alt": ok = dr.agl >= t.v
		"speed": ok = dr.airspeed * 3.6 >= t.v
		"ring": ok = Geometry3D.get_closest_point_to_segment(t.pos, _prev, p).distance_to(t.pos) < t.r
		"hover":
			if p.distance_to(t.pos) < t.r: _hold += dt
			else: _hold = maxf(_hold - dt * 2.0, 0.0)
			ok = _hold >= t.v
		"wing":
			if dr.trans == 2: _hold += dt
			ok = _hold >= t.v
		"hit":
			ok = fl.world.killed - _hits0 >= t.v
			if not ok and fl.ammo == 0 and fl._bombs.is_empty():
				_hold += dt
				if _hold > 5.0: # волна и пожар уже сделали своё
					fl.hud.add_log("Зарядов больше нет")
					left = 0.0
		"drop":
			if fl.ammo == 0 and fl._bombs.is_empty() and _drops >= fl.s.whn: # груз кончился, а отметка не взята
				fl.hud.add_log("Груза больше нет")
				left = minf(left, 3.0)
		"land":
			var near := Vector2(p.x - dr.home.x, p.z - dr.home.z).length() < 9.0
			if near and dr.linear_velocity.length() < .6 and dr.agl < fl.s.leg + .35: _hold += dt
			else: _hold = 0.0
			ok = _hold > 1.0
	if ok: _pass()

func _pass() -> void:
	cur += 1
	_hold = 0.0
	mood = clampf(mood + 8.0, 0, 100)
	fl.world.play("click", fl.cam.global_position, 4, 1.4, 8)
	fl.hud.add_log("Выполнено %d из %d" % [cur, tasks.size()])
	for q in people + crowd: if randf() < .7: q.want = 1.0
	_paint()

func _on_drop(pos: Vector3) -> void:
	_drops += 1
	if phase != "fly" or cur >= tasks.size() or tasks[cur].t != "drop": return
	var t: Dictionary = tasks[cur]
	var r := Vector2(pos.x - t.pos.x, pos.z - t.pos.z).length()
	if r <= t.r:
		fl.hud.add_log("Точность %.1f м" % r)
		mood = clampf(mood + (1.0 - r / t.r) * 8.0, 0, 100)
		_pass()
	else: fl.hud.add_log("Мимо: %.0f м от отметки" % r)

func result() -> Dictionary:
	var kamikaze: bool = not fl.boom.is_empty() and int(fl.d.deliv) == 0
	var q := float(cur) / tasks.size()
	return {"done": q, "crash": (_crash or fl.dr.dead) and not (kamikaze and q > .99), "time": clampf(left / job.limit * 1.25, 0, 1),
		"eco": clampf((1.0 - float(price) / job.budget) * 2.2, 0, 1), "smooth": clampf(1.15 - _rough / maxi(_rn, 1) * 1.6, 0, 1),
		"style": clampf(fl.maxv / maxf(fl.s.vtop * .6, 1.0), 0, 1)}

func _end() -> void:
	phase = "result"
	Engine.time_scale = 1.0
	if not show:
		fl.verdict = "Репетиция: %d из %d" % [cur, tasks.size()]
		fl.over = true
		phase = "over"
		return
	var f := result()
	for i in 3:
		if brag[i]: trust[i] = 14.0 if f.done > .99 and not f.crash else -18.0
	_verdict = K.judge(f, trust)
	var yes := 0
	for v in _verdict: yes += int(v.yes)
	# доля каждого инвестора — треть, сильное впечатление добавляет до 15 %
	var sum := 0
	for v in _verdict:
		v.sum = int(roundf(prize / 3.0 * (1.0 + clampf((v.score - 75.0) / 25.0, -.5, 1.0) * .15) / 100.0) * 100.0) if v.yes else 0
		sum += v.sum
	fl.hud.visible = false
	fl.dr.mode = 2 # самолёт ходит кругами, коптер висит
	fl.hud.sticks.L.v = Vector2.ZERO
	fl.hud.sticks.R.v = Vector2(.6 if fl.s.plane or fl.dr.trans == 2 else 0.0, 0)
	ui.visible = true
	_clear()
	_ask = 0
	_reveal(f, sum, yes)

func _reveal(f: Dictionary, sum: int, yes: int) -> void:
	_clear()
	if _ask < 3:
		var w: Dictionary = K.WHO[_ask]
		var v: Dictionary = _verdict[_ask]
		people[_ask].want = 1.0 if v.yes else 0.0
		_say("%s, %s. Впечатление: %d из 100 (нужно 60)" % [w.n, w.r, v.score], 15, Hangar.ACC)
		_say(v.say, 21)
		if brag[_ask]: _say("Обещание подтвердилось делом." if trust[_ask] > 0 else "Ты обещал больше, чем показал.", 15, Color(.7, .74, .78))
		_say("Вкладывает %s" % R.rub(v.sum) if v.yes else "Не вкладывает", 19, Color(.5, .95, .6) if v.yes else Color(1, .5, .35))
		_btn("Дальше", func():
			_ask += 1
			_reveal(f, sum, yes), true)
		return
	_say(["Никто не вложился", "Есть один инвестор", "Двое инвесторов из трёх", "Вложились все трое!"][yes], 26, Color(.5, .95, .6) if yes else Color(1, .5, .35))
	_say("Программа: %d из %d   •   плавность %d %%   •   смета %s" % [cur, tasks.size(), f.smooth * 100, R.rub(price)], 16, Color(.75, .78, .82))
	var back := 0
	if yes:
		_say("Инвестиции %s, прототип остаётся у инвесторов. Чистый итог: %s" % [R.rub(sum), R.rub(sum - price)], 18)
	else:
		back = int(price * (.7 if f.crash else 1.0))
		_say("Детали проданы обратно за %s%s." % [R.rub(back), ", минус ремонт после аварии" if f.crash else ""], 18)
		_say(_hint(f), 16, Color(.75, .78, .82))
	_btn("Забрать и вернуться в офис", func(): finished.emit({"id": job.id, "sum": sum, "yes": yes, "price": price, "back": back}), true)

func _hint(f: Dictionary) -> String:
	if f.crash: return "Совет: главное — вернуть аппарат целым. Порепетируй, это бесплатно."
	if f.done < 1.0: return "Совет: инвесторам важна вся программа. Порепетируй её без зрителей."
	if f.smooth < .5: return "Совет: летай плавнее или уменьши «Макс. наклон» в автопилоте."
	return "Совет: снизь смету и отвечай на вопросы честно."

# ------------------------------------------------------------------ камера и оживление зрителей
func camera(cam: Camera3D) -> bool:
	if phase == "fly" or phase == "over" or not show: return false
	var craft: Vector3 = fl.dr.home
	var who: Node3D = people[mini(_ask, 2)].n
	var head := who.global_position + Vector3(0, 1.5, 0)
	cam.fov = 42
	for q in people: q.tag.visible = _ask >= 3      # вблизи имя уже написано в разговоре
	if _ask < 3:
		var f := -who.global_basis.z.normalized()
		cam.global_position = cam.global_position.lerp(head + f * 2.5 + who.global_basis.x.normalized() * .5 + Vector3(0, .15, 0), .12)
		cam.look_at(head + Vector3(0, -.34, 0))
	else:
		var st := people[1].n.global_position as Vector3
		var to := (craft - st) * Vector3(1, 0, 1)
		cam.global_position = cam.global_position.lerp(st + to.normalized() * 8.5 + Vector3(0, 2.0, 0), .08)
		cam.look_at(st + Vector3(0, .9, 0))
	return true

func _process(dt: float) -> void:
	_t += dt
	var look: Vector3 = fl.cam.global_position if phase != "fly" else fl.dr.global_position
	for q in people + crowd:
		var h: Node3D = q.head
		if not h.is_inside_tree(): continue
		var v: Vector3 = (q.n as Node3D).global_transform.affine_inverse() * look - h.position
		var y := clampf(atan2(-v.x, -v.z), -1.3, 1.3)
		var x := clampf(atan2(v.y, Vector2(v.x, v.z).length()), -.5, 1.0)
		h.rotation = h.rotation.lerp(Vector3(x, y, 0), minf(dt * 5.0, 1))
		q.up = move_toward(q.up, q.want, dt * 3.0)
		for k in 2: # поднятые руки и хлопки
			var a: Node3D = q.arm[k]
			a.rotation.x = q.up * (1.5 + sin(_t * 15.0 + q.ph) * .12)
			a.rotation.z = (k * 2 - 1) * (.12 - q.up * (.38 + sin(_t * 15.0 + q.ph) * .12))
		if q.up >= 1.0 and phase == "fly" and randf() < dt * .8: q.want = 0.0
