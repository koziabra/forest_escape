class_name Roam
extends Story
# Прогулка по селу после финала: никто не гонится, все двери открываются, в домах лежат записки.
# Можно лечь в бабушкину кровать — проснёшься в другое время суток.

const NEXT := {"day": "evening", "evening": "night", "night": "day"}
const WAKE := {"day": "Утро", "evening": "Вечер", "night": "Ночь"}

var tod := "day"
var doors: Array = []       # {d — створка, open — угол, snd, at — ручка}
var eyes_in := 25.0         # через сколько секунд ночью в лесу загорятся глаза
var eyes_t := 0.0


func run() -> void:
	step = "прогулка"
	v.roam()
	w.torch_prop.visible = false
	w.pan.visible = false
	w.barrier.disabled = true
	w.bolt.position.x = 0.64
	w.door_set(0.0)
	doors = [
		{"d": {"node": w.door, "col": w.door_col, "size": Vector3(0.88, 1.94, 0.06), "yaw": 0.0}, "open": World.DOOR_OPEN, "snd": "door"},
		{"d": v.gate, "open": Village.GATE_OPEN, "snd": "gate"},
		{"d": v.ndoor, "open": Village.DOOR_OPEN, "snd": "door"},
	]
	Village.set_leaf(v.gate, 0.0)
	Village.set_leaf(v.ndoor, 0.0)
	for i in v.hgates.size():
		doors.append({"d": v.hgates[i], "open": Village.GATE_OPEN * (1.0 if i < 2 else -1.0), "snd": "gate"})
	for d in v.hdoors:
		doors.append({"d": d, "open": World.DOOR_OPEN, "snd": "door"})
	p.has_torch = true
	p.body.hold = true
	p.body.hold_k = 1.0
	p.place(Vector3(-1.0, 0.1, 15.6), 0.0)
	beast = Creature.new()
	w.add_child(beast)
	beast.target = p.head
	beast.veil(0.0, 0.0)
	beast.visible = false
	set_time(tod)
	await wait(1.2)
	await h.fade(0.0, 2.6)
	while true:
		await _choose()


func set_time(n: String) -> void:
	tod = n
	main.set_tod(n)
	a.quiet = false
	a.heart_db = -80.0
	v.lamp_level(1.0 if n == "evening" else 0.0)
	v.candle(0.0 if n == "day" else 1.0)
	if p.on != (n != "day"):
		p.set_torch(n != "day")
	h.torch_state(p.on, true)
	beast.visible = false
	eyes_in = 20.0


# сменить время из паузы
func change_time(n: String) -> void:
	p.frozen = true
	await h.fade(1.0, 0.7, WAKE[n])
	set_time(n)
	await wait(0.8)
	await h.fade(0.0, 1.6)
	p.frozen = false


func knob_of(d: Dictionary) -> Vector3:
	var z: float = signf((d.node.global_transform.affine_inverse() * p.cam.global_position).z)
	var gate: bool = d.size.x > 1.0
	return d.node.global_transform * Vector3(d.size.x - 0.09, 1.0, z * (0.05 if gate else 0.085))


# до чего можно дотянуться: дверь, записка или кровать
func _reach_for() -> Array:
	var c := p.cam.global_position
	var f := -p.cam.global_basis.z
	var ff := Vector2(f.x, f.z).normalized()
	var best := []
	var near := {"d": 1e9}
	var put := func(at: Vector3, r: float, cone: float, it: Array) -> void:
		var q := at - c
		var l := Vector2(q.x, q.z).length()
		if l < r and l < near.d and Vector2(q.x, q.z).normalized().dot(ff) > cone and absf(q.y) < 1.8:
			near.d = l
			best.assign(it)
	for e in doors:
		put.call(knob_of(e.d), 1.6, 0.6, ["дверь", e])
		put.call(e.d.node.global_transform * Vector3(e.d.size.x * 0.5, 1.0, 0), 1.5, 0.75, ["дверь", e])
	for n in v.papers + [[v.note, NURA_NOTE]]:
		if f.dot((n[0].global_position - c).normalized()) > 0.80:
			put.call(n[0].global_position, 1.45, 0.3, ["записка", n])
	put.call(BED, 1.7, 0.6, ["кровать"])
	return best


func _choose() -> void:
	pressed = false
	while true:
		var it := _reach_for()
		var nm: String = "" if it.is_empty() else it[0]
		if h.act_name != nm:
			h.action(nm)
		if nm != "" and pressed and not p.frozen:
			h.action("")
			pressed = false
			match nm:
				"дверь": await use_door(it[1])
				"записка": await read_paper(it[1])
				"кровать": await sleep()
			return
		pressed = false
		await get_tree().process_frame


# ---------------- двери ----------------
func use_door(e: Dictionary) -> void:
	var d: Dictionary = e.d
	var n: Node3D = d.node
	var from: float = n.rotation.y - d.yaw
	var to: float = 0.0 if absf(from) > 0.5 * absf(e.open) else e.open
	p.frozen = true
	var k := knob_of(d)
	var far := Vector2(p.global_position.x - k.x, p.global_position.z - k.z)
	turn_to(k, 0.35)
	if far.length() > 0.82:      # подойти на длину руки
		p.auto_to = Vector2(k.x, k.z) + far.normalized() * 0.72
		p.auto_v = 1.3
		p.auto = true
		await wait(clampf((far.length() - 0.72) / 1.3, 0.1, 0.8))
	lean(0.13, 0.02, 0.3)
	await hand(0, func(): return knob_of(d))
	p.auto = false
	var mid: Vector3 = n.global_position + Vector3(0, 1.0, 0)
	if e.snd == "gate":
		a._one("gate", mid, -4.0, 4.0)
	elif to != 0.0:
		a._one("door_open", mid, -4.0, 4.0)
	var dur := 1.25 if to != 0.0 else 0.95
	if _in_way(d, from, to):      # створка идёт на нас — отступаем
		var bs := Basis(Vector3.UP, d.yaw)
		var q := bs.inverse() * (p.global_position - n.global_position)
		var spot: Vector3 = n.global_position + bs * Vector3(d.size.x * 0.55, 0, signf(q.z) * 1.35)
		p.auto_to = Vector2(spot.x, spot.z)
		p.auto_v = 1.15
		p.auto = true
	lean(0.0, 0.0, dur * 0.8)
	get_tree().create_timer(dur * 0.55, false).timeout.connect(func(): p.body.release(0))
	d.col.disabled = true
	var tw := create_tween()
	tw.tween_method(func(x: float): n.rotation.y = d.yaw + x, from, to, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	Village.set_leaf(d, to)
	d.col.disabled = true
	if to == 0.0 and e.snd == "door":
		a._one("door_close", mid, -6.0, 4.0)
	p.auto = false
	p.body.release(0)
	p.frozen = false
	_solid_later(d)


# задевает ли створка игрока по пути
func _in_way(d: Dictionary, from: float, to: float) -> bool:
	var r: Vector3 = Basis(Vector3.UP, -d.yaw) * (p.global_position - d.node.global_position)
	if Vector2(r.x, r.z).length() > d.size.x + 0.38:
		return false
	var pa := atan2(-r.z, r.x)
	return pa > minf(from, to) - 0.5 and pa < maxf(from, to) + 0.5


# створка снова твёрдая, когда мы от неё отошли
func _solid_later(d: Dictionary) -> void:
	var n: Node3D = d.node
	var y := n.rotation.y
	while is_equal_approx(n.rotation.y, y):
		var q: Vector3 = n.global_transform.affine_inverse() * p.global_position
		if not (q.x > -0.35 and q.x < d.size.x + 0.32 and absf(q.z) < 0.33):
			d.col.disabled = false
			return
		await get_tree().process_frame


# ---------------- записки ----------------
func read_paper(n: Array) -> void:
	p.frozen = true
	turn_to(n[0].global_position, 0.5)
	lean(0.25, 0.04, 0.4)
	await hand(0, func(): return n[0].global_position + Vector3(0, 0.02, 0), "down")
	await wait(0.2)
	sound("paper", -10.0)
	n[0].visible = false
	h.paper(n[1])
	p.body.release(0)
	lean(0.0, 0.0, 0.6)
	await act_any("убрать")
	h.paper("")
	sound("page", -12.0)
	n[0].visible = true
	p.frozen = false


# ---------------- сон ----------------
func sleep() -> void:
	var had := p.on
	if had:
		p.set_torch(false)
	p.body.hold = false
	await lie_down()
	await wait(1.0)
	await h.fade(1.0, 1.8, WAKE[NEXT[tod]])
	set_time(NEXT[tod])
	in_bed(2.0)
	await wait(1.6)
	await h.fade(0.0, 2.4)
	await wait(0.6)
	await get_up()
	p.body.hold = true
	p.body.hold_k = 1.0
	p.has_torch = true


# ---------------- ночью кто-то смотрит из леса ----------------
func _process(dt: float) -> void:
	if beast == null or tod != "night" or step != "прогулка":
		return
	var c := p.cam.global_position
	if beast.visible:
		eyes_t -= dt
		var e := beast.eyes_pos()
		if eyes_t <= 0.0 or e.distance_to(c) < 11.0 or (p.on and p.sees(e, 0.965)):
			beast.visible = false
			a._one("crawl%d" % (1 + randi() % 4), e, -4.0, 8.0)
			eyes_in = randf_range(35.0, 80.0)
		return
	eyes_in -= dt
	if eyes_in > 0.0 or main.inside > 0.3:
		return
	eyes_in = 3.0
	var an := p.yaw + randf_range(-1.1, 1.1)
	var q := Vector2(c.x - sin(an) * 17.0, c.z - cos(an) * 17.0)
	if Village.lot_d(q) < 2.0 or w._dist_rect(World.HOUSE, q) < 3.0 or w._dist_rect(World.BANYA, q) < 2.5 or absf(q.y - 21.0) < 3.5:
		return
	beast.stand_at(Vector3(q.x, w.ground(q.x, q.y), q.y), c)
	beast.visible = true
	eyes_t = randf_range(5.0, 9.0)
