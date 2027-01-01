extends Control
## Пульт на экране: стики, кнопки (мультитач) и телеметрия поверх видео

signal pressed(id: String)

var fl: Node            # flight.gd
var dr: RigidBody3D
var sticks := {"L": {"id": -1, "v": Vector2.ZERO, "c": Vector2.ZERO}, "R": {"id": -1, "v": Vector2.ZERO, "c": Vector2.ZERO}}
var btn := {}
var hold := {}
var log_lines: Array = []
var f: Font
const RS := 92.0
const INK := Color(.93, .97, .95)
const HOT := Color(1, .36, .22)

func _ready() -> void:
	f = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func add_log(s: String) -> void:
	log_lines.append([s, 6.0])
	if log_lines.size() > 5: log_lines.pop_front()

func _layout() -> void:
	var w := size.x
	var h := size.y
	sticks.L.c = Vector2(150, h - 160)
	sticks.R.c = Vector2(w - 150, h - 160)
	btn = {"menu": [Rect2(16, 14, 104, 44), "Ангар"], "again": [Rect2(128, 14, 104, 44), "Заново"],
		"cam": [Rect2(w - 120, 14, 104, 44), "Камера"], "mode": [Rect2(w - 232, 14, 104, 44), "Режим"], "slow": [Rect2(w - 344, 14, 104, 44), "Замедл."]}
	if dr.t <= 0.0 and not dr.flying:
		btn["go"] = [Rect2(w * .5 - 110, h - 130, 220, 72), "СТАРТ"]
	elif fl.ammo > 0 and not fl.over:
		btn["fire"] = [Rect2(w - 330, h - 118, 104, 84), "СБРОС" if fl.d.deliv == 1 else "ПОДРЫВ"]
	btn["map"] = [_map_rect(), ""]
	if dr.s.cls == "vtol" and dr.flying and not fl.over:
		btn["vtol"] = [Rect2(260, h - 118, 120, 84), "САМОЛЁТ" if dr.trans == 0 else "КОПТЕР"]
	if fl.demo and fl.demo.show:
		btn.erase("again")
		btn.erase("menu")
		btn["quit"] = [Rect2(16, 14, 190, 44), "Завершить"]
		return
	if fl.over:
		btn["again2"] = [Rect2(w * .5 - 230, h - 150, 220, 64), "Ещё раз"]
		btn["menu2"] = [Rect2(w * .5 + 10, h - 150, 220, 64), "В ангар"]

func _input(e: InputEvent) -> void:
	if not visible: return
	if e is InputEventScreenTouch:
		var p: Vector2 = get_global_transform_with_canvas().affine_inverse() * e.position
		if e.pressed:
			for k in btn:
				if (btn[k][0] as Rect2).grow(6).has_point(p):
					hold[k] = e.index
					if k == "map": big = not big
					pressed.emit(k)
					return
			for s in sticks:
				if sticks[s].id < 0 and p.distance_to(sticks[s].c) < RS * 1.7:
					sticks[s].id = e.index
					_move(s, p)
		else:
			for k in hold.keys():
				if hold[k] == e.index: hold.erase(k)
			for s in sticks:
				if sticks[s].id == e.index:
					sticks[s].id = -1
					# газ не возвращается сам, кроме режима удержания высоты
					if s == "R" or dr.mode == 2: sticks[s].v = Vector2.ZERO
					else: sticks[s].v.x = 0.0
	elif e is InputEventScreenDrag:
		for s in sticks:
			if sticks[s].id == e.index: _move(s, get_global_transform_with_canvas().affine_inverse() * e.position)

func _move(s: String, p: Vector2) -> void:
	sticks[s].v = ((p - sticks[s].c) / RS).clamp(-Vector2.ONE, Vector2.ONE) * Vector2(1, -1)

func _process(dt: float) -> void:
	_layout()
	for l in log_lines: l[1] -= dt / maxf(Engine.time_scale, .05)
	log_lines = log_lines.filter(func(l): return l[1] > 0)
	queue_redraw()

func _txt(p: Vector2, s: String, sz := 18, c := INK, al := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string_outline(f, p, s, al, w, sz, 5, Color(0, 0, 0, .55))
	draw_string(f, p, s, al, w, sz, c)

func _draw() -> void:
	if dr == null: return
	var w := size.x
	var h := size.y
	var cx := Vector2(w, h) * .5
	for s in sticks:
		if fl.over or fl.boom: break
		var c: Vector2 = sticks[s].c
		var r := Rect2(c - Vector2.ONE * RS, Vector2.ONE * RS * 2)
		draw_rect(r, Color(0, 0, 0, .22))
		draw_rect(r, Color(1, 1, 1, .28), false, 1.5)
		draw_line(c - Vector2(RS, 0), c + Vector2(RS, 0), Color(1, 1, 1, .14))
		draw_line(c - Vector2(0, RS), c + Vector2(0, RS), Color(1, 1, 1, .14))
		var v: Vector2 = c + sticks[s].v * Vector2(1, -1) * RS
		draw_circle(v, 30, Color(1, 1, 1, .32 if sticks[s].id < 0 else .6))
		draw_arc(v, 30, 0, TAU, 32, Color(1, 1, 1, .8), 1.5, true)
		_txt(c + Vector2(-RS, RS + 22), "газ / поворот" if s == "L" else ("вперёд / вбок" if not dr.s.plane else "тангаж / крен"), 14, Color(1, 1, 1, .7), HORIZONTAL_ALIGNMENT_CENTER, RS * 2)
	for k in btn:
		if k == "map": continue
		var r: Rect2 = btn[k][0]
		var hot: bool = k in ["fire", "go"]
		draw_rect(r, (Color(.72, .17, .08, .82) if hot else Color(.03, .04, .05, .5)) if not hold.has(k) else Color(1, 1, 1, .4))
		draw_rect(r, Color(1, 1, 1, .5), false, 1.5)
		var t: String = btn[k][1]
		if k == "slow" and fl.slow: t = "1 : 1"
		if k == "fire" and fl.ammo > 1: t += " %d" % fl.ammo
		var sz := 17 if r.size.x < 150 else 24
		_txt(r.position + Vector2(0, r.size.y * .5 + sz * .36), t, sz, INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if fl.over:
		if fl.demo == null or not fl.demo.show: _report(cx)
		return
	if fl.boom: 
		_logs(w)
		return
	# --- телеметрия
	var v: Vector3 = dr.linear_velocity
	var gs := Vector2(v.x, v.z).length()
	var col := INK
	_txt(Vector2(cx.x - 250, cx.y + 8), "%d" % roundi(dr.airspeed * 3.6), 34, col if not dr.s.plane or dr.airspeed > dr.s.v_stall * 1.1 or not dr.flying else HOT, HORIZONTAL_ALIGNMENT_RIGHT, 80)
	_txt(Vector2(cx.x - 250, cx.y + 28), "км/ч", 14, col, HORIZONTAL_ALIGNMENT_RIGHT, 80)
	_txt(Vector2(cx.x + 180, cx.y + 8), "%.1f" % maxf(dr.agl, 0), 34)
	_txt(Vector2(cx.x + 180, cx.y + 28), "м   %+.1f м/с" % v.y, 14)
	# горизонт
	var b := dr.global_basis
	var rol := atan2(-b.x.y, b.y.y)
	var pit := asin(clampf(-b.z.y, -1, 1))
	draw_set_transform(cx + Vector2(0, 0), -rol)
	for a in [-60, -30, 0, 30, 60]:
		var y: float = (pit - deg_to_rad(a)) * 240.0
		if absf(y) > 130: continue
		var L := 120.0 if a == 0 else 46.0
		draw_line(Vector2(-L, y), Vector2(-28, y), Color(.93, .97, .95, .75), 2.0 if a == 0 else 1.2, true)
		draw_line(Vector2(28, y), Vector2(L, y), Color(.93, .97, .95, .75), 2.0 if a == 0 else 1.2, true)
	draw_set_transform(Vector2.ZERO)
	draw_arc(cx, 5, 0, TAU, 20, HOT, 2, true)
	draw_line(cx - Vector2(16, 0), cx - Vector2(8, 0), HOT, 2)
	draw_line(cx + Vector2(16, 0), cx + Vector2(8, 0), HOT, 2)
	# верхняя строка
	var hd := fposmod(rad_to_deg(atan2(b.z.x * -1.0, b.z.z)), 360)
	var home: Vector3 = dr.global_position - dr.home
	_txt(Vector2(cx.x - 200, 34), "%s%s   курс %d°   до старта %d м" % [["АКРО", "СТАБ", "GPS"][dr.mode], "" if dr.s.cls != "vtol" else ["/КОПТЕР", "/РАЗГОН", "/КРЫЛО"][dr.trans], hd, Vector2(home.x, home.z).length()], 17, INK, HORIZONTAL_ALIGNMENT_CENTER, 400)
	_txt(Vector2(cx.x - 200, 56), "земля %d км/ч   ветер %.1f м/с   %.1f g" % [gs * 3.6, dr.wind.length(), dr.gload], 14, Color(1, 1, 1, .8), HORIZONTAL_ALIGNMENT_CENTER, 400)
	# левая колонка: силовая установка
	var y := 96.0
	var rows := []
	if dr.s.eng <= 1:
		var cv: float = dr.vbat / dr.s.cells
		var tm := 0.0
		for q in dr.temp: tm = maxf(tm, q)
		rows = [["Батарея", "%d %%  %.1f В" % [maxf(dr.soc, 0) * 100, dr.vbat], cv < 3.4 or dr.soc < .15], ["Ток", "%d А" % dr.ibat, dr.ibat > dr.s.imax_b], ["Моторы", "%d °C" % tm, tm > dr.d.tmax * .85]]
	else:
		rows = [["Топливо", "%.2f кг" % maxf(dr.fuel, 0), dr.fuel < dr.s.fuel0 * .15]]
	if dr.s.prop: rows.append(["Обороты", "%d" % (Array(dr.w).max() * 60 / TAU), false])
	else: rows.append(["Тяга", "%d Н" % dr.thrust[0], false])
	rows.append(["Видео", "%d %%" % (fl.link * 100), fl.link < .4])
	for r in rows:
		_txt(Vector2(18, y), r[0], 14, Color(1, 1, 1, .7))
		_txt(Vector2(92, y), r[1], 17, HOT if r[2] else INK)
		y += 24
	for i in dr.duty.size(): # тяга каждого мотора
		var rr := Rect2(18 + i * 14, y - 4, 10, 46)
		draw_rect(rr, Color(0, 0, 0, .35))
		var k: float = clampf(dr.thrust[i] / dr.s.fmax, 0, 1)
		draw_rect(Rect2(rr.position + Vector2(0, 46 * (1 - k)), Vector2(10, 46 * k)), Color(.5, .9, .6) if dr.alive[i] else HOT)
		if not dr.alive[i]: draw_line(rr.position, rr.end, HOT, 2)
	# предупреждения
	var wn := ""
	if dr.stalled: wn = "СВАЛИВАНИЕ"
	elif dr.alive.has(false): wn = "ОТКАЗ МОТОРА"
	elif not dr._fuel_ok(): wn = "ЭНЕРГИЯ КОНЧИЛАСЬ"
	elif fl.link < .25: wn = "СЛАБЫЙ СИГНАЛ"
	if wn != "" and fmod(Time.get_ticks_msec() / 1000.0, .6) < .4: _txt(Vector2(cx.x - 200, cx.y - 130), wn, 28, HOT, HORIZONTAL_ALIGNMENT_CENTER, 400)
	if fl.ammo > 0:
		_txt(Vector2(cx.x - 200, h - 20), ("БЧ взведена" if fl.live else "Предохранитель: ещё %d м" % maxf(fl.d.safe - dr.global_position.distance_to(dr.home), 0)) + ("   таймер %d с" % maxf(fl.d.fuse_t - dr.t, 0) if fl.d.fuse == 2 and fl.d.deliv == 0 and dr.flying else ""), 16, HOT if fl.live else INK, HORIZONTAL_ALIGNMENT_CENTER, 400)
	_logs(w)
	_draw_map()

var big := false
var _map: ImageTexture

func _map_rect() -> Rect2:
	if big:
		var a := minf(size.y - 90.0, 620.0)
		return Rect2((size.x - a) * .5, 70, a, a)
	return Rect2(18, 272, 128, 128)

## Карта: маленькая показывает 2,2 км вокруг аппарата, по касанию открывается весь полигон
func _draw_map() -> void:
	if fl.world.data == null: return
	if _map == null: _map = ImageTexture.create_from_image(fl.world.data.map)
	var r := _map_rect()
	var p := Vector2(dr.global_position.x, dr.global_position.z)
	var full := 8200.0
	var view := full if big else 2200.0
	var c := Vector2.ZERO if big else p.clampf(-(full - view) * .5, (full - view) * .5)
	var k := r.size.x / view
	draw_rect(r.grow(2), Color(0, 0, 0, .6))
	draw_texture_rect_region(_map, r, Rect2((c - Vector2.ONE * view * .5 + Vector2.ONE * full * .5) / full * 512.0, Vector2.ONE * view / full * 512.0), Color(1, 1, 1, .95 if big else .85))
	var to := func(q: Vector2) -> Vector2: return r.get_center() + (q - c) * k
	for t in fl.world.targets:
		if not is_instance_valid(t) or t.title == "" or t.down: continue
		var q: Vector2 = to.call(Vector2(t.global_position.x, t.global_position.z))
		if r.has_point(q): draw_circle(q, 2.5 if big else 2.0, HOT)
	if fl.demo and fl.demo.show == false or fl.demo == null:
		for q in fl.World.PLACES:
			var m: Vector2 = to.call(Vector2(q.p.x, q.p.z))
			if not r.has_point(m): continue
			if big:
				draw_arc(m, 7, 0, TAU, 20, INK, 2, true)
				_txt(m + Vector2(-90, -12), q.n, 15, INK, HORIZONTAL_ALIGNMENT_CENTER, 180)
				_txt(m + Vector2(-90, 24), "%.1f км" % (p.distance_to(Vector2(q.p.x, q.p.z)) / 1000.0), 12, INK, HORIZONTAL_ALIGNMENT_CENTER, 180)
	var hm: Vector2 = to.call(Vector2(dr.home.x, dr.home.z))
	if r.has_point(hm): draw_rect(Rect2(hm - Vector2(4, 4), Vector2(8, 8)), Color(.3, 1, .5), false, 2)
	var f := dr.global_basis.z * -1.0
	var a := Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > .05 else Vector2.UP
	var me: Vector2 = to.call(p).clamp(r.position, r.end)
	draw_colored_polygon(PackedVector2Array([me + a * 10, me - a * 6 + a.orthogonal() * 6, me - a * 6 - a.orthogonal() * 6]), Color(1, 1, 1))
	if not big: _txt(Vector2(r.position.x + 4, r.end.y - 6), "карта", 12, Color(1, 1, 1, .75))

func _logs(w: float) -> void:
	var y := 100.0
	if fl.demo: y = _program(w, y)
	else: _txt(Vector2(w - 330, y), "Цели: %d из %d" % [fl.world.killed, fl.world.total], 17, INK, HORIZONTAL_ALIGNMENT_RIGHT, 314)
	for l in log_lines:
		y += 24
		_txt(Vector2(w - 430, y), l[0], 15, Color(1, .88, .6, minf(l[1], 1)), HORIZONTAL_ALIGNMENT_RIGHT, 414)

## Программа показа: задание, время, интерес инвесторов и метка на цель
func _program(w: float, y: float) -> float:
	var m: Node3D = fl.demo
	_txt(Vector2(w - 430, y), m.progress(), 20, Color(1, .8, .45), HORIZONTAL_ALIGNMENT_RIGHT, 414)
	y += 24
	_txt(Vector2(w - 430, y), "%d из %d   осталось %d с" % [m.cur, m.tasks.size(), m.left], 16, HOT if m.left < 20 else INK, HORIZONTAL_ALIGNMENT_RIGHT, 414)
	if m.show:
		y += 12
		var r := Rect2(w - 196, y, 180, 9)
		draw_rect(r, Color(0, 0, 0, .45))
		draw_rect(Rect2(r.position, Vector2(r.size.x * m.mood / 100.0, 9)), Color(1, .4, .2).lerp(Color(.4, .9, .5), clampf((m.mood - 30) / 40.0, 0, 1)))
		_txt(Vector2(w - 430, y + 10), "интерес", 14, Color(1, 1, 1, .7), HORIZONTAL_ALIGNMENT_RIGHT, 226)
		y += 10
	var tg = m.target()
	if tg != null and dr.flying:
		var c: Camera3D = fl.cam
		var k := size / get_viewport_rect().size
		var q := c.unproject_position(tg) * k
		var back := c.is_position_behind(tg)
		var mid := size * .5
		if back: q = mid - (q - mid).normalized() * 2000.0
		var lim := Rect2(Vector2(250, 120), size - Vector2(500, 300))
		var inside := lim.has_point(q) and not back
		if not inside:
			var dv := q - mid
			var s := minf(lim.size.x * .5 / maxf(absf(dv.x), 1), lim.size.y * .5 / maxf(absf(dv.y), 1))
			q = mid + dv * minf(s, 1.0)
			var n := dv.normalized()
			draw_colored_polygon([q + n * 20, q + n.orthogonal() * 11, q - n.orthogonal() * 11], Color(1, .55, .15))
		else: draw_arc(q, 15, 0, TAU, 28, Color(1, .55, .15), 2.5, true)
		_txt(q + Vector2(-60, 38), "%d м" % dr.global_position.distance_to(tg), 16, Color(1, .8, .45), HORIZONTAL_ALIGNMENT_CENTER, 120)
	return y

func _report(cx: Vector2) -> void:
	var r := Rect2(cx.x - 290, 90, 580, 330)
	draw_rect(r, Color(.03, .04, .05, .72))
	draw_rect(r, Color(1, 1, 1, .25), false, 1)
	_txt(r.position + Vector2(24, 44), fl.verdict, 27, Color(1, .75, .4))
	var y := 84.0
	for l in fl.summary():
		_txt(r.position + Vector2(24, y), l[0], 17, Color(1, 1, 1, .7))
		_txt(r.position + Vector2(300, y), l[1], 18)
		y += 27
