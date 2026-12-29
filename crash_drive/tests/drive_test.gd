extends Node
## Автопилот проезжает полосу препятствий:
## godot --headless --fixed-fps 60 --path crash_drive tests/DriveTest.tscn -- <номер машины>
var m
var t := 0.0
var idx := 0
var last := -1
var stuck := 0.0
var worst := 0.0
var sum := 0.0
var cnt := 0
var part := [0]
var awake := 0
const V := [9, 7, 12, 12, 5, 6, 6, 19, 5, 5, 4.5, 12, 6]

func _ready() -> void:
	m = load("res://Main.tscn").instantiate()
	add_child(m)
	m.sel = int(OS.get_cmdline_user_args()[0])
	m._go(0)
	m.set_physics_process(false)

func path() -> Array:
	var p := [Vector3(0, 0, 100), Vector3(0, 0, 88)]
	for i in 4:
		p.append(Vector3(-2.6 if i % 2 == 0 else 2.6, 0, 80 - i * 11.0))
	p.append_array([Vector3(0, 0, 40), Vector3(0, 0, 30), Vector3(0, 0, 10), Vector3(0, 0, -1), Vector3(0, 0, -34), Vector3(0, 0, -61), Vector3(0, 0, -90), Vector3(0, 0, -107), Vector3(1.5, 0, -122), Vector3(10, 0, -131), Vector3(30, 0, -131), Vector3(48, 0, -132), Vector3(57, 0, -126), Vector3(60, 0, -116), Vector3(60, 0, -96), Vector3(60, 0, -66), Vector3(60, 0, -58), Vector3(60, 0, -50), Vector3(60, 0, -30), Vector3(60, 0, -17), Vector3(60, 0, 7), Vector3(63, 0, 16), Vector3(63, 0, 20), Vector3(57, 0, 27), Vector3(63, 0, 35), Vector3(58, 0, 42), Vector3(60, 0, 48), Vector3(60, 0, 64), Vector3(60, 0, 108), Vector3(60, 0, 125)])
	return p

var P := path()

func _physics_process(d: float) -> void:
	t += d
	var c: SoftCar = m.car
	var pos := c.frame.origin
	while idx < P.size() - 1 and Vector2(P[idx].x - pos.x, P[idx].z - pos.z).length() < 3.5:
		idx += 1
	var q := c.frame.affine_inverse() * Vector3(P[idx].x, pos.y, P[idx].z)
	var ang := atan2(q.x, -q.z)
	c.steer_in = clampf(ang * 2.5, -1, 1)
	var g: int = m.next_gate if m.next_gate >= 0 else 0
	var want: float = V[mini(g, V.size() - 1)]
	if g == 7 and (absf(ang) > 0.12 or pos.z < -128.0): want = 7.0
	if g == 8 and c.frame.basis.y.y > 0.9 and pos.z > -66.0 and absf(ang) > 0.2: want = 3.0
	# перед молотом и прессом ждём, пока путь освободится
	for a: Dictionary in m.map._anim:
		var h: Vector3 = a.prim.xf.origin
		var ahead := c.frame.affine_inverse() * Vector3(a.p.x, pos.y, a.p.z)
		var fr: float = -ahead.z - c.spec.L * 0.5
		if absf(ahead.x) > 4.0: continue
		if a.kind == "hammer" and fr > 1.0 and fr < 5.0 and not (absf(h.x - a.p.x) > 1.6 and a.prim.lv.x * h.x > 0.0): want = 0.0
		if a.kind == "press" and fr > 1.0 and fr < 4.5 and not (fposmod(m.map._time + a.phase, 5.0) > 2.9 and fposmod(m.map._time + a.phase, 5.0) < 4.0): want = 0.0
	c.gear = maxi(c.gear, 1)
	c.throttle = clampf((want - c.speed) * 0.5, 0, 1)
	c.brake = clampf((c.speed - want - 1.0) * 0.3, 0, 1) if want > 0.0 else 1.0
	var u := Time.get_ticks_usec()
	m.map.animate(d)
	m.map.step(d)
	part[0] += Time.get_ticks_usec() - u
	awake = 0
	for k in m.map.cars: awake += 0 if k.asleep else 1
	m.map.props_reaction(c)
	for v in m.others:
		if not v.car.asleep: v.tick()
	m.view.tick()
	m._course(d)
	var ms := (Time.get_ticks_usec() - u) / 1000.0
	worst = maxf(worst, ms)
	sum += ms
	cnt += 1
	if m.next_gate != last:
		last = m.next_gate
		stuck = 0.0
		var lost := 0
		for w in c.wheels: lost += 0 if w.attached else 1
		print("%s отметка %d: %.1f с, урон %.0f кДж, пик %.0f g, мотор %.2f, колёс потеряно %d, тик ср %.1f / макс %.1f мс, физика %.1f, машин не спит %d" % [c.spec.name, last, t, c.damage_energy / 1000, c.g_peak, c.engine_health, lost, sum / cnt, worst, part[0] / 1000.0 / cnt, awake])
		worst = 0.0
	stuck += d
	if last == -1 or stuck > 30.0 or c.broken:
		print("  скорость %.2f, газ %.2f, тормоз %.2f, руль %.2f, передача %d, цель %s, обороты колёс %s, сцеплены %s" % [c.speed, c.throttle, c.brake, c.steer_in, c.gear, P[idx], c.wheels.map(func(w): return snappedf(w.omega, 0.1)), c.wheels.map(func(w): return w.grounded)])
		print("ИТОГ %s: %s, позиция %s, верх %.2f" % [c.spec.name, "ФИНИШ" if last == -1 else ("ВЗРЫВ" if c.broken else "ЗАСТРЯЛ у %d" % last), pos, c.frame.basis.y.y])
		get_tree().quit()
