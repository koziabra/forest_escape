class_name SoftCar
extends RefCounted
## Мягкотелая машина: узлы с массой, соединённые балками («node-beam»).
##
## Каждая балка — упругопластичная: до предела текучести пружинит, дальше сила
## не растёт, а балка НАВСЕГДА меняет длину (поглощая энергию удара). При сильном
## сжатии металл упрочняется. Расчёт методом XPBD, 480 подшагов в секунду.
## Здесь нет заранее нарисованных повреждений: вмятины — результат расчёта.

const HZ := 480.0
const DT := 1.0 / HZ
const G := 9.81
const NX := 4
const NY := 3
const NZ := 9
const SLOTS := NX * NY * NZ
const HUB_MASS := 36.0
const SKIN := 0.12        # толщина слоя контакта вокруг узлов

var spec: Dictionary
var world: World

# --- узлы ---
var n := 0
var x := PackedVector3Array()
var prev := PackedVector3Array()
var vel := PackedVector3Array()
var w := PackedFloat32Array()        # 1 / масса
var rest_x := PackedVector3Array()   # положение в целой машине (локально)
var slot_node := PackedInt32Array()  # ячейка решётки -> узел
var plane_z := PackedFloat32Array()  # z девяти поперечных сечений
var col_x := PackedFloat32Array()

# --- балки ---
var bn := 0
var ba := PackedInt32Array()
var bb := PackedInt32Array()
var br := PackedFloat32Array()   # текущая длина покоя
var br0 := PackedFloat32Array()  # исходная длина
var bk := PackedFloat32Array()   # 1/(w1+w2+податливость)
var bf := PackedFloat32Array()   # предел текучести * dt²
var bf0 := PackedFloat32Array()

# --- точки контакта: узлы, середины рёбер и центры граней ---
var pn := 0
var pa := PackedInt32Array()
var pb := PackedInt32Array()
var pc := PackedInt32Array()
var pd := PackedInt32Array()
var prest := PackedVector3Array()
var pk := PackedFloat32Array()   # сколько узлов у точки (1, 2 или 4)
var ppos := PackedVector3Array()

# --- кандидаты контактов на текущий тик ---
var cp := PackedInt32Array()
var cprim: Array[World.Prim] = []
var gp := PackedInt32Array()
var wprim: Array[World.Prim] = []
var wprim_w := PackedInt32Array()

# --- колёса ---
class Wheel:
	var hub := 0
	var m1 := 0
	var m2 := 0
	var t1 := 0
	var t2 := 0
	var arm1 := 0
	var arm2 := 0
	var side := 1.0
	var front := true
	var driven := false
	var attached := true
	var omega := 0.0
	var spin := 0.0
	var rest_len := 0.5
	var k := 30000.0
	var c := 3000.0
	var toe := 0.0
	var load := 0.0
	var slip := 0.0
	var grounded := false
	var contact := Vector3.ZERO
	var axle := Vector3.RIGHT
	var dirt := false
	var comp := 0.0
	var strut_ok := true
	var bent := 0.0
	var strike := 0.0        # скорость, с которой обод ударился о препятствие, м/с

var wheels: Array[Wheel] = []

# --- управление ---
var throttle := 0.0
var brake := 0.0
var handbrake := 0.0
var steer_in := 0.0
var steer := 0.0
var assists := true

# --- состояние ---
var frame := Transform3D()
var frame_vel := Vector3.ZERO
var speed := 0.0
var rpm := 900.0
var gear := 1
var shift_t := 0.0
var engine_health := 1.0
var damage_energy := 0.0       # Дж, потрачено на смятие металла
var tick_energy := 0.0
var g_now := 0.0
var g_peak := 0.0
var hit_force := 0.0           # пиковая сила контакта за тик, Н
var hit_pos := Vector3.ZERO
var scrape := 0.0
var asleep := false
var still := 0.0
var aabb := AABB()
var dents: Array[Vector4] = []     # xyz — место (локально), w — радиус
var dent_dir: Array[Vector3] = []
var wheel_lost: Array[int] = []
var center_rest := Vector3.ZERO
var broken := false
var flat := true               # под машиной ровная земля — считаем быстрее
var is_player := false


func _init(s: Dictionary, wd: World) -> void:
	spec = s
	world = wd
	_build_nodes()
	_build_beams()
	_build_wheels()
	_build_surface()
	rest_x = x.duplicate()
	prev = x.duplicate()
	vel.resize(n)
	for i in _cabin():
		center_rest += rest_x[i]
	center_rest /= float(_cabin().size())


func slot(i: int, j: int, k: int) -> int:
	return (k * NY + j) * NX + i


func _build_nodes() -> void:
	var L: float = spec.L
	var W: float = spec.W
	var hw := W * 0.5 - SKIN
	var zf := -L * 0.5
	var af: float = zf + spec.front
	var ar: float = af + spec.wb
	plane_z = PackedFloat32Array([zf + SKIN, af - 0.36, af + 0.36, 0, 0, 0, ar - 0.36, ar + 0.36, L * 0.5 - SKIN])
	for i in 3:
		plane_z[3 + i] = lerpf(af + 0.36, ar - 0.36, (i + 1) / 4.0)
	col_x = PackedFloat32Array([-hw, -hw * 0.36, hw * 0.36, hw])
	slot_node.resize(SLOTS)
	var g: Array = spec.glass
	var mass := PackedFloat32Array()
	for k in NZ:
		var t := plane_z[k] + L * 0.5
		# у концов кузов сужается, углы скруглены
		var taper := 1.0
		if k == 0 or k == NZ - 1:
			taper = 0.88
		for j in NY:
			for i in NX:
				var outer := i == 0 or i == 3
				var p := Vector3(col_x[i] * taper, 0, plane_z[k])
				if outer and k == 0:
					p.z += 0.10
				if outer and k == NZ - 1:
					p.z -= 0.07
				var m := 0.0
				if j == 0:
					p.y = spec.clear + SKIN
					p.x *= 0.96
					m = 1.45
				elif j == 1:
					p.y = CarSpecs.belt(spec, clampf(t, 0.08, L - 0.08)) - 0.10
					m = 1.0
				else:
					# узлы крыши есть только над салоном
					var has: bool = t > g[0] - 0.05 and t < g[3] - 0.10 and CarSpecs.roof(spec, t) > CarSpecs.belt(spec, t) + 0.22
					if not has:
						slot_node[slot(i, j, k)] = slot_node[slot(i, 1, k)]
						continue
					p.y = CarSpecs.roof(spec, t) - SKIN
					p.x *= spec.roof_w if outer else 0.9
					m = 0.38
				# двигатель
				var ek := [1, 2] if spec.engine_pos == "front" else [6, 7]
				if k in ek and not outer and j < 2:
					m += 2.6 if j == 0 else 1.3
				slot_node[slot(i, j, k)] = x.size()
				x.append(p)
				mass.append(m)
	n = x.size()
	var total := 0.0
	for m in mass:
		total += m
	var body_mass: float = spec.mass - 4.0 * HUB_MASS
	for i in n:
		w.append(total / (mass[i] * body_mass))


func _add_beam(a: int, b: int, k: float, fy: float) -> int:
	var l := x[a].distance_to(x[b])
	ba.append(a)
	bb.append(b)
	br.append(l)
	br0.append(l)
	bk.append(1.0 / (w[a] + w[b] + 1.0 / (k * DT * DT)))
	bf.append(fy * DT * DT)
	bf0.append(fy * DT * DT)
	bn += 1
	return bn - 1


## Прочность сечения: мягкие концы, жёсткая капсула салона.
func _zone(z: float) -> float:
	var u := (z - plane_z[0]) / (plane_z[2] - plane_z[0])
	var v := (plane_z[8] - z) / (plane_z[8] - plane_z[6])
	var e := minf(u, v)
	return lerpf(0.66, 1.7, clampf(e, 0.0, 1.0)) if e < 1.0 else 4.2


func _build_beams() -> void:
	var done := {}
	var str_k: float = spec.stiff * spec.mass / 1500.0
	var add := func(s1: int, s2: int, f: float) -> void:
		var a := slot_node[s1]
		var b := slot_node[s2]
		if a == b:
			return
		var key := mini(a, b) * 4096 + maxi(a, b)
		if done.has(key):
			return
		done[key] = true
		var z := (x[a].z + x[b].z) * 0.5
		var zn := _zone(z)
		# крыша и стойки слабее пола: держат около 4 весов машины
		if x[a].y > spec.H - 0.45 or x[b].y > spec.H - 0.45:
			zn *= 0.2
		_add_beam(a, b, 2.0e7 * str_k * maxf(1.0, zn), 31000.0 * str_k * zn * f)
	for k in NZ:
		for j in NY:
			for i in NX:
				var s := slot(i, j, k)
				var X := i + 1 < NX
				var Y := j + 1 < NY
				var Z := k + 1 < NZ
				if X: add.call(s, slot(i + 1, j, k), 1.0)
				if Y: add.call(s, slot(i, j + 1, k), 1.0)
				if Z: add.call(s, slot(i, j, k + 1), 1.0)
				if X and Y:
					add.call(s, slot(i + 1, j + 1, k), 0.6)
					add.call(slot(i + 1, j, k), slot(i, j + 1, k), 0.6)
				if X and Z:
					add.call(s, slot(i + 1, j, k + 1), 0.6)
					add.call(slot(i + 1, j, k), slot(i, j, k + 1), 0.6)
				if Y and Z:
					add.call(s, slot(i, j + 1, k + 1), 0.6)
					add.call(slot(i, j + 1, k), slot(i, j, k + 1), 0.6)


func _build_wheels() -> void:
	var r: float = spec.wheel_r
	for q in 4:
		var wh := Wheel.new()
		wh.front = q < 2
		wh.side = -1.0 if q % 2 == 0 else 1.0
		var k := 1 if wh.front else 6
		var ci := 1 if wh.side < 0 else 2
		var co := 0 if wh.side < 0 else 3
		wh.m1 = slot_node[slot(ci, 0, k)]
		wh.m2 = slot_node[slot(ci, 0, k + 1)]
		wh.t1 = slot_node[slot(co, 1, k)]
		wh.t2 = slot_node[slot(co, 1, k + 1)]
		wh.hub = x.size()
		var hx: float = wh.side * (spec.W * 0.5 - spec.wheel_w * 0.5 - 0.015)
		x.append(Vector3(hx, r, (plane_z[k] + plane_z[k + 1]) * 0.5))
		w.append(1.0 / HUB_MASS)
		wh.driven = spec.drive == "awd" or (spec.drive == "fwd") == wh.front
		n += 1
		var fy: float = 34000.0 * spec.mass / 1500.0
		wh.arm1 = _add_beam(wh.hub, wh.m1, 6.0e6, fy)
		wh.arm2 = _add_beam(wh.hub, wh.m2, 6.0e6, fy)
		wheels.append(wh)
	# нагрузка на ось -> жёсткость пружин из желаемой частоты колебаний
	var mz := 0.0
	var mt := 0.0
	for i in n - 4:
		mz += x[i].z / w[i]
		mt += 1.0 / w[i]
	var cz := mz / mt
	var zf := x[wheels[0].hub].z
	var zr := x[wheels[2].hub].z
	for wh in wheels:
		var share := (zr - cz) / (zr - zf) if wh.front else (cz - zf) / (zr - zf)
		var m := mt * share * 0.5
		wh.k = m * pow(TAU * spec.freq, 2.0)
		wh.c = 2.0 * 0.38 * sqrt(wh.k * m)
		var top := (x[wh.t1] + x[wh.t2]) * 0.5
		wh.rest_len = (top - x[wh.hub]).length() + m * G / wh.k


func _build_surface() -> void:
	var edges := {}
	var add_p := func(a: int, b: int, c: int, d: int) -> void:
		pa.append(a)
		pb.append(b)
		pc.append(c)
		pd.append(d)
		pk.append(1.0 if a == b else (2.0 if a == c else 4.0))
		prest.append((x[a] + x[b] + x[c] + x[d]) * 0.25)
		pn += 1
	var face := func(s0: int, s1: int, s2: int, s3: int) -> void:
		var a := slot_node[s0]
		var b := slot_node[s1]
		var c := slot_node[s2]
		var d := slot_node[s3]
		if a == b or b == c or c == d or d == a:
			return
		add_p.call(a, b, c, d)
		for e: Array in [[a, b], [b, c], [c, d], [d, a]]:
			var key := mini(e[0], e[1]) * 4096 + maxi(e[0], e[1])
			if not edges.has(key):
				edges[key] = true
				add_p.call(e[0], e[1], e[0], e[1])
	for i in n - 4:
		add_p.call(i, i, i, i)
	for k in NZ - 1:
		for i in NX - 1:
			face.call(slot(i, 0, k), slot(i + 1, 0, k), slot(i + 1, 0, k + 1), slot(i, 0, k + 1))
			var t := 1
			if slot_node[slot(i, 2, k)] != slot_node[slot(i, 1, k)] or slot_node[slot(i, 2, k + 1)] != slot_node[slot(i, 1, k + 1)]:
				t = 2
			face.call(slot(i, t, k), slot(i, t, k + 1), slot(i + 1, t, k + 1), slot(i + 1, t, k))
		for j in NY - 1:
			face.call(slot(0, j, k), slot(0, j, k + 1), slot(0, j + 1, k + 1), slot(0, j + 1, k))
			face.call(slot(3, j, k), slot(3, j + 1, k), slot(3, j + 1, k + 1), slot(3, j, k + 1))
	for i in NX - 1:
		face.call(slot(i, 0, 0), slot(i, 1, 0), slot(i + 1, 1, 0), slot(i + 1, 0, 0))
		face.call(slot(i, 0, 8), slot(i + 1, 0, 8), slot(i + 1, 1, 8), slot(i, 1, 8))
	ppos.resize(pn)


func _cabin() -> Array:
	var r := []
	for k in [3, 4, 5]:
		for j in 2:
			for i in NX:
				r.append(slot_node[slot(i, j, k)])
	return r


## Поставить машину целиком в новое место.
func place(t: Transform3D, v := Vector3.ZERO) -> void:
	for i in n:
		x[i] = t * rest_x[i]
		prev[i] = x[i]
		vel[i] = v
	for q in wheels:
		q.omega = -v.dot(t.basis.z) / float(spec.wheel_r)
		q.spin = 0.0
	still = 0.0
	asleep = false
	_update_frame(false)
	_fit_aabb()


func _fit_aabb() -> void:
	var lo := x[0]
	var hi := x[0]
	for p in x:
		lo = lo.min(p)
		hi = hi.max(p)
	aabb = AABB(lo, hi - lo).grow(0.1)


func _update_frame(measure := true) -> void:
	var c := Vector3.ZERO
	var v := Vector3.ZERO
	var fr := Vector3.ZERO
	var rt := Vector3.ZERO
	for k in [3, 4, 5]:
		for j in 2:
			for i in NX:
				var id := slot_node[slot(i, j, k)]
				var p := x[id]
				c += p
				v += vel[id]
				if k == 3: fr -= p
				elif k == 5: fr += p
				if i < 2: rt -= p
				else: rt += p
	c /= 24.0
	v /= 24.0
	var bz := fr.normalized()
	var bx := (rt - bz * rt.dot(bz)).normalized()
	var b := Basis(bx, bz.cross(bx), bz)
	frame = Transform3D(b, c - b * center_rest)
	if measure:
		var acc := (v - frame_vel) * 60.0 * tick_scale
		g_now = lerpf(g_now, acc.length() / G, 0.5)
		g_peak = maxf(g_peak, g_now)
	frame_vel = v
	speed = -v.dot(bz)

var tick_scale := 1.0


# ---------------------------------------------------------------- тик 60 Гц

func begin_tick(delta: float) -> void:
	tick_scale = 1.0 / (60.0 * delta)
	tick_energy = 0.0
	hit_force = 0.0
	scrape = 0.0
	_update_frame()
	_controls(delta)
	# сопротивление воздуха
	var sp := frame_vel.length()
	var dv: float = 0.5 * 1.2 * spec.cda * sp / spec.mass * delta
	var keep := 1.0 - minf(dv, 0.1)
	var lo := x[0]
	var hi := x[0]
	for i in n:
		vel[i] *= keep
		lo = lo.min(x[i])
		hi = hi.max(x[i])
	aabb = AABB(lo, hi - lo).grow(0.1)
	_gather(delta)


func _gather(delta: float) -> void:
	cp.clear()
	cprim.clear()
	gp.clear()
	wprim.clear()
	wprim_w.clear()
	var reach := SKIN + 0.09 + frame_vel.length() * delta * 1.3
	var ctr := aabb.get_center()
	var rad := aabb.size.length() * 0.5 + reach
	var near: Array[World.Prim] = []
	for p in world.prims:
		var rr := rad + p.bound
		if ctr.distance_squared_to(p.xf.origin) < rr * rr:
			near.append(p)
	for i in pn:
		ppos[i] = (x[pa[i]] + x[pb[i]] + x[pc[i]] + x[pd[i]]) * 0.25
	flat = world.is_flat(aabb.grow(reach))
	var low := (0.0 if flat else world.ground_max) + reach
	for i in pn:
		if ppos[i].y < low:
			gp.append(i)
	var r2: float = spec.wheel_r + reach
	for p in near:
		var m := reach + p.move_reach
		var e := p.h + Vector3(m, m, m)
		var iv := p.inv
		# быстрый отсев: коробка машины против препятствия
		if not (iv * aabb).intersects(AABB(-e, e * 2.0)):
			continue
		for i in pn:
			var q := (iv * ppos[i]).abs()
			if q.x < e.x and q.y < e.y and q.z < e.z:
				cp.append(i)
				cprim.append(p)
		var e2 := p.h + Vector3(r2, r2, r2) + Vector3.ONE * p.move_reach
		for qi in 4:
			var q2 := (iv * x[wheels[qi].hub]).abs()
			if q2.x < e2.x and q2.y < e2.y and q2.z < e2.z:
				wprim.append(p)
				wprim_w.append(qi)


## Крутящий момент мотора по оборотам.
func _torque(r: float) -> float:
	var u: float = r / spec.redline
	if u > 1.02:
		return 0.0
	return spec.torque * clampf(0.55 + 1.35 * u - 1.05 * u * u, 0.0, 1.0)

var _drive_t := 0.0
var _axle_f := 0.0

func _controls(delta: float) -> void:
	var sp := absf(speed)
	var lim := deg_to_rad(lerpf(36.0, 7.0, clampf(sp / 42.0, 0.0, 1.0) ** 0.6))
	steer = move_toward(steer, steer_in * lim, delta * lerpf(2.6, 1.0, clampf(sp / 40.0, 0, 1)))
	# коробка-автомат
	var om := 0.0
	var cnt := 0
	var spinning := 0.0
	for wh in wheels:
		if wh.driven and wh.attached:
			om += wh.omega
			cnt += 1
			spinning = maxf(spinning, wh.slip)
	om = om / maxf(cnt, 1)
	var ratio := 0.0
	var gears: Array = spec.gears
	if gear > 0:
		ratio = gears[gear - 1] * spec.final
	elif gear < 0:
		ratio = -gears[0] * spec.final
	var wr := om * ratio * 9.549
	var target := maxf(900.0 + throttle * 1500.0, wr)
	rpm = lerpf(rpm, minf(target, spec.redline * 1.03), 1.0 - exp(-delta * 14.0))
	if gear > 0 and shift_t <= 0.0:
		# выбираем по скорости машины, а не буксующих колёс
		var road: float = maxf(speed, 0.0) / spec.wheel_r * 9.549 * spec.final
		if gear < gears.size() and road * gears[gear - 1] > spec.redline * lerpf(0.42, 0.93, throttle):
			gear += 1
			shift_t = 0.22
		elif gear > 1 and road * gears[gear - 2] < spec.redline * lerpf(0.30, 0.68, throttle):
			gear -= 1
			shift_t = 0.15
	shift_t -= delta
	_drive_t = 0.0
	if engine_health > 0.02 and cnt > 0:
		if throttle > 0.01 and shift_t <= 0.0:
			var th := throttle
			if assists and spinning > 0.16:
				th *= clampf(1.0 - (spinning - 0.16) * 5.0, 0.12, 1.0)
			_drive_t = _torque(maxf(wr, rpm if gear == 1 or gear < 0 else wr)) * th * ratio * 0.9 * engine_health / cnt
		elif throttle <= 0.01:
			_drive_t = -signf(om) * minf(absf(om), 1.0) * spec.torque * 0.10 * absf(ratio) / cnt


# ------------------------------------------------------------- подшаг 480 Гц

func substep_a() -> void:
	_wheels_step()
	var gdt := G * DT
	for i in n:
		var v := vel[i]
		v.y -= gdt
		var p := x[i]
		prev[i] = p
		x[i] = p + v * DT
	_beams_step()
	_contacts_step()


func substep_b() -> void:
	for i in n:
		vel[i] = (x[i] - prev[i]) * HZ


func _beams_step() -> void:
	for i in bn:
		var a := ba[i]
		var b := bb[i]
		var d := x[b] - x[a]
		var l := d.length()
		var s := (l - br[i]) * bk[i]
		var f := bf[i]
		if s > f or s < -f:
			_yield(i, s)
			s = clampf(s, -bf[i], bf[i])
		elif s > f * 0.3 or s < f * -0.3:
			# гистерезис: при разгрузке металл возвращает лишь часть энергии
			if (l - prev[b].distance_to(prev[a])) * s < 0.0:
				s *= 0.3
		d *= s / l
		x[a] += d * w[a]
		x[b] -= d * w[b]


## Пластическая деформация: балка меняет длину, работа силы уходит в «урон».
func _yield(i: int, s: float) -> void:
	var f := bf[i]
	if f >= 1.0e6:
		return
	var over := (s - f if s > 0.0 else s + f) / bk[i]
	var r0 := br0[i]
	br[i] = maxf(br[i] + over, r0 * 0.2)
	tick_energy += absf(over) * f * HZ * HZ
	var e := br[i] / r0 - 1.0
	# упрочнение: смятая «гармошка» становится всё жёстче
	if e < 0.0:
		bf[i] = bf0[i] * (1.0 + 1.5 * e * e + (pow((-e - 0.5) * 8.0, 2.0) * 3.0 if e < -0.5 else 0.0))
	else:
		bf[i] = bf0[i] * (1.0 + 2.0 * e + (pow((e - 0.3) * 10.0, 2.0) * 3.0 if e > 0.3 else 0.0))


func _push(pi: int, nrm: Vector3, depth: float, mu: float, sv: Vector3) -> void:
	var a := pa[pi]
	var b := pb[pi]
	var c := pc[pi]
	var d := pd[pi]
	var mv := (x[a] - prev[a] + x[b] - prev[b] + x[c] - prev[c] + x[d] - prev[d]) * 0.25 - sv * DT
	var vn := mv.dot(nrm)
	# если точка уже была внутри препятствия — выталкиваем плавно, без «взрыва»
	depth = minf(depth, maxf(0.0, -vn) + 0.006)
	var tang := mv - nrm * vn
	var tl := tang.length()
	var corr := nrm * depth
	if tl > 1.0e-7:
		corr -= tang * minf(1.0, mu * depth / tl)
	x[a] += corr
	if b != a:
		x[b] += corr
		if c != a:
			x[c] += corr
			x[d] += corr
	var f := depth * HZ * HZ / w[a]
	if f > hit_force:
		hit_force = f
		hit_pos = x[a]
	if tl > 0.004:
		scrape += tl
	if depth > 0.0045:
		_dent(pi, nrm, depth)


## Мелкая вмятина в месте удара (добавляется к деформации каркаса).
func _dent(pi: int, nrm: Vector3, depth: float) -> void:
	var p := prest[pi]
	var dir := frame.basis.inverse() * nrm
	var amount := minf(depth * 0.5, 0.02)
	for i in dents.size():
		var q := dents[i]
		if Vector3(q.x, q.y, q.z).distance_squared_to(p) < 0.06:
			if dent_dir[i].length() < 0.075:
				dent_dir[i] += dir * amount
			return
	if dents.size() < 32:
		dents.append(Vector4(p.x, p.y, p.z, randf_range(0.2, 0.36)))
		dent_dir.append(dir * amount)


func _contacts_step() -> void:
	const R := SKIN
	for pi in gp:
		var a := pa[pi]
		var c := pc[pi]
		var p := (x[a] + x[pb[pi]] + x[c] + x[pd[pi]]) * 0.25
		if flat:
			if p.y < R:
				_push(pi, Vector3.UP, R - p.y, 0.45, Vector3.ZERO)
			continue
		var h := world.ground_h(p.x, p.z)
		if p.y < h + R:
			var nn := world.ground_n(p.x, p.z)
			_push(pi, nn, (h + R - p.y) * nn.y, 0.45, Vector3.ZERO)
	for ci in cp.size():
		var pi := cp[ci]
		var p := (x[pa[pi]] + x[pb[pi]] + x[pc[pi]] + x[pd[pi]]) * 0.25
		var pr := cprim[ci]
		var q := pr.inv * p
		var e := pr.h
		if pr.cyl:
			var dr := Vector2(q.x, q.z).length()
			var gr := e.x + R - dr
			var gy := e.y + R - absf(q.y)
			if gr <= 0.0 or gy <= 0.0:
				continue
			if gr < gy and dr > 1.0e-5:
				_push(pi, pr.xf.basis * Vector3(q.x / dr, 0, q.z / dr), gr, 0.4, pr.vel_at(p))
			else:
				_push(pi, pr.xf.basis.y * signf(q.y), gy, 0.4, pr.vel_at(p))
			continue
		var dx := e.x + R - absf(q.x)
		if dx <= 0.0: continue
		var dy := e.y + R - absf(q.y)
		if dy <= 0.0: continue
		var dz := e.z + R - absf(q.z)
		if dz <= 0.0: continue
		if dx < dy and dx < dz:
			_push(pi, pr.xf.basis.x * signf(q.x), dx, 0.4, pr.vel_at(p))
		elif dy < dz:
			_push(pi, pr.xf.basis.y * signf(q.y), dy, 0.4, pr.vel_at(p))
		else:
			_push(pi, pr.xf.basis.z * signf(q.z), dz, 0.4, pr.vel_at(p))


func _wheels_step() -> void:
	var up := frame.basis.y
	for qi in 4:
		var wh := wheels[qi]
		if not wh.attached:
			continue
		var h := wh.hub
		var hp := x[h]
		# --- пружина и амортизатор ---
		var d := (x[wh.t1] + x[wh.t2]) * 0.5 - hp
		var l := d.length()
		d /= maxf(l, 0.01)
		var comp := wh.rest_len - l
		wh.comp = comp
		var rv := ((vel[wh.t1] + vel[wh.t2]) * 0.5 - vel[h]).dot(d)
		var f := maxf(comp, -0.02) * wh.k
		var over := comp - 0.24
		if over > 0.0:
			f += over * 420000.0            # отбойник
		elif comp < -0.02:
			f += (comp + 0.02) * 160000.0   # ограничитель хода вниз
		f -= clampf(rv * wh.c, -14000.0, 14000.0)
		# стабилизатор поперечной устойчивости
		var other := wheels[qi ^ 1]
		if other.attached:
			f += (comp - other.comp) * wh.k * 0.35
		var imp := d * f * DT
		vel[h] -= imp * w[h]
		vel[wh.t1] += imp * 0.5 * w[wh.t1]
		vel[wh.t2] += imp * 0.5 * w[wh.t2]
		# --- ось колеса по фактическому (погнутому) креплению ---
		var ax := frame.basis.x
		var ang := wh.toe - (steer if wh.front else 0.0)
		if ang != 0.0:
			ax = ax.rotated(up, ang)
		wh.axle = ax
		wh.grounded = false
		wh.load = 0.0
		var drive := _drive_t if wh.driven else 0.0
		var brk: float = brake * spec.mass * (3.4 if wh.front else 2.1)
		if assists and wh.slip > 0.18 and absf(speed) > 2.5:
			brk *= 0.25
		if not wh.front:
			brk += handbrake * spec.mass * 3.2
		# --- контакты ---
		var touched := false
		if flat:
			if hp.y < spec.wheel_r:
				touched = _tire(wh, Vector3.UP, hp.y, world.ground_mu(hp.x, hp.z), Vector3.ZERO, drive, brk)
		elif hp.y < world.ground_max + 1.0:
			var gh := world.ground_h(hp.x, hp.z)
			var gn := world.ground_n(hp.x, hp.z)
			touched = _tire(wh, gn, (hp.y - gh) * gn.y, world.ground_mu(hp.x, hp.z), Vector3.ZERO, drive, brk)
		for c in wprim.size():
			if wprim_w[c] != qi:
				continue
			var pr := wprim[c]
			var q := pr.inv * hp
			var cl := q.clamp(-pr.h, pr.h)
			if pr.cyl:
				var rr := Vector2(q.x, q.z)
				if rr.length() > pr.h.x:
					rr = rr.normalized() * pr.h.x
				cl = Vector3(rr.x, clampf(q.y, -pr.h.y, pr.h.y), rr.y)
			var dl := q - cl
			var dist := dl.length()
			if dist < 1.0e-4:
				var g3 := pr.h - q.abs()
				if g3.y <= g3.x and g3.y <= g3.z:
					dl = Vector3(0, signf(q.y), 0)
					dist = -g3.y
				elif g3.x < g3.z:
					dl = Vector3(signf(q.x), 0, 0)
					dist = -g3.x
				else:
					dl = Vector3(0, 0, signf(q.z))
					dist = -g3.z
			else:
				dl /= dist
			if _tire(wh, pr.xf.basis * dl, dist, pr.mu, pr.vel_at(hp), 0.0 if touched else drive, 0.0 if touched else brk):
				touched = true
		if not touched:
			var I := 1.6
			wh.omega += drive / I * DT
			wh.omega = move_toward(wh.omega, 0.0, (brk + 2.0) / I * DT)
			wh.omega = clampf(wh.omega, -260.0, 260.0)
			wh.slip = 0.0
		wh.spin = fposmod(wh.spin + wh.omega * DT, TAU)


## Контакт шины: упругость резины + трение по «магической формуле» Пацейки.
func _tire(wh: Wheel, nn: Vector3, dist: float, mu: float, sv: Vector3, drive: float, brk: float) -> bool:
	var r: float = spec.wheel_r
	var ax := wh.axle
	var an := ax.dot(nn)
	var sup: float = r * sqrt(maxf(0.0, 1.0 - an * an)) + spec.wheel_w * 0.5 * absf(an)
	var pen := sup - dist
	if pen <= 0.0:
		return false
	var h := wh.hub
	var v := vel[h] - sv
	var vn := v.dot(nn)
	var N := clampf(pen * 260000.0 - vn * 1800.0, 0.0, 160000.0)
	var im := w[h]
	vel[h] += nn * N * DT * im
	# обод упёрся в препятствие
	var hard := pen - r * 0.42
	if hard > 0.0:
		x[h] += nn * hard
		if vn < 0.0:
			vel[h] -= nn * vn
			wh.strike = maxf(wh.strike, -vn)
		if hard * HZ > 2.0:
			hit_force = maxf(hit_force, hard * HZ * HZ * HUB_MASS)
			hit_pos = x[h]
	if N > wh.load:
		wh.load = N
		wh.contact = x[h] - nn * minf(dist, sup)
	var fw := nn.cross(ax)
	var fl := fw.length()
	if fl < 0.3:
		# колесо лежит на боку — просто скользит
		var tv := v - nn * vn
		vel[h] -= tv * minf(1.0, 0.8 * N * DT * im / maxf(tv.length(), 0.01))
		return false
	fw /= fl
	var lat := nn.cross(fw)
	var vx := v.dot(fw)
	var vy := v.dot(lat)
	wh.grounded = true
	var ref: float = spec.mass * G * 0.25
	var m: float = mu * spec.mu * clampf(1.06 - 0.07 * N / ref, 0.7, 1.05)
	var sx := wh.omega * r - vx
	var sl := sqrt(sx * sx + vy * vy)
	var s := sl / maxf(absf(vx), 4.0)
	wh.slip = s
	var F := m * N * sin(1.5 * atan(10.0 * s))
	var K := minf(F / maxf(sl, 1.0e-4), 0.7 * HUB_MASS * HZ)
	# неявный шаг для вращения колеса — устойчив при любой жёсткости
	var I := 1.6 + (1.5 if wh.driven else 0.0)
	var om := (wh.omega * I + DT * (drive + K * r * vx)) / (I + DT * K * r * r)
	var rr := brk + 0.012 * N * r
	om = move_toward(om, 0.0, rr * DT / (I + DT * K * r * r))
	wh.omega = om
	var force := fw * (K * (om * r - vx)) - lat * (K * vy)
	vel[h] += force * DT * im
	# сила приложена в пятне контакта, а не в ступице: момент на кузов
	var arm := frame.basis.y.dot(x[wh.t1] - x[wh.m1])
	if arm > 0.2:
		var cpl := force * (sup / arm) * 0.5 * DT
		vel[wh.t1] -= cpl * w[wh.t1]
		vel[wh.t2] -= cpl * w[wh.t2]
		vel[wh.m1] += cpl * w[wh.m1]
		vel[wh.m2] += cpl * w[wh.m2]
	return true


# ------------------------------------------------------------- конец тика

func end_tick(delta: float) -> void:
	damage_energy += tick_energy
	# поломки подвески
	for qi in 4:
		var wh := wheels[qi]
		if not wh.attached:
			continue
		var e1 := br[wh.arm1] / br0[wh.arm1]
		var e2 := br[wh.arm2] / br0[wh.arm2]
		wh.toe = clampf((e1 - e2) * 0.9 * wh.side, -0.7, 0.7)
		var top := (x[wh.t1] + x[wh.t2]) * 0.5
		# стойка пробита: пружина просела, рычаг погнут
		if wh.strike > 6.5 and wh.strut_ok:
			wh.strut_ok = false
			wh.rest_len -= 0.09
			wh.bent = randf_range(-0.12, 0.12)
		wh.toe += wh.bent
		if wh.strike > 13.0 or e1 < 0.7 or e2 < 0.7 or e1 > 1.22 or e2 > 1.22 or x[wh.hub].distance_to(top) > wh.rest_len + 0.28:
			detach_wheel(qi)
	# мотор страдает, когда сминается моторный отсек
	if tick_energy > 100.0:
		var k0 := 1 if spec.engine_pos == "front" else 6
		var a := (x[slot_node[slot(1, 0, k0)]] + x[slot_node[slot(2, 1, k0)]]) * 0.5
		var b := (x[slot_node[slot(1, 0, k0 + 1)]] + x[slot_node[slot(2, 1, k0 + 1)]]) * 0.5
		var u := a.distance_to(b) / 0.72
		engine_health = minf(engine_health, clampf((u - 0.45) / 0.35, 0.0, 1.0))
	# сон: стоящая машина не тратит процессор
	var mv := 0.0
	for i in n:
		mv = maxf(mv, vel[i].length_squared())
	if mv < 0.02 and throttle == 0.0 and tick_energy < 1.0:
		still += delta
	else:
		still = 0.0
	if not is_finite(mv) or mv > 40000.0:
		broken = true


func detach_wheel(qi: int) -> void:
	var wh := wheels[qi]
	wh.attached = false
	wh.grounded = false
	for b: int in [wh.arm1, wh.arm2]:
		bk[b] = 0.0
		bf[b] = 1.0e9
	wheel_lost.append(qi)


## Смещения узлов относительно целой машины — для шейдера кузова.
func displacements(out: PackedVector3Array) -> void:
	var iv := frame.affine_inverse()
	for s in SLOTS:
		var id := slot_node[s]
		out[s] = iv * x[id] - rest_x[id]


func wheel_transform(qi: int) -> Transform3D:
	var wh := wheels[qi]
	var bx := wh.axle
	var bz := bx.cross(frame.basis.y).normalized()
	var b := Basis(bx, bz.cross(bx), bz) * Basis(Vector3.RIGHT, -wh.spin)
	return Transform3D(b, x[wh.hub])


func wake() -> void:
	asleep = false
	still = 0.0


func point(i: int) -> Vector3:
	return (x[pa[i]] + x[pb[i]] + x[pc[i]] + x[pd[i]]) * 0.25


func point_prev(i: int) -> Vector3:
	return (prev[pa[i]] + prev[pb[i]] + prev[pc[i]] + prev[pd[i]]) * 0.25


func shift(i: int, d: Vector3) -> void:
	var a := pa[i]
	x[a] += d
	if pk[i] > 1.0:
		x[pb[i]] += d
		if pk[i] > 2.0:
			x[pc[i]] += d
			x[pd[i]] += d
