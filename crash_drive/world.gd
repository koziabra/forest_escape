class_name World
extends Node3D
## Физический мир для мягкотелых машин: список простых препятствий + рельеф.

class Prim:
	var xf := Transform3D()
	var inv := Transform3D()
	var h := Vector3.ONE      # половины размеров (у цилиндра x — радиус, y — полувысота)
	var cyl := false
	var mu := 1.0
	var bound := 1.0
	var lv := Vector3.ZERO
	var av := Vector3.ZERO
	var move_reach := 0.0
	var node: Node3D

	func vel_at(p: Vector3) -> Vector3:
		if move_reach == 0.0:
			return Vector3.ZERO
		return lv + av.cross(p - xf.origin)

	func set_xf(t: Transform3D) -> void:
		xf = t
		inv = t.affine_inverse()

var prims: Array[Prim] = []
var cars: Array[SoftCar] = []
var ground_max := 0.0
var movers: Array[Prim] = []

# пары контактов машина-машина на текущий тик
var _pairs: Array = []


func add_prim(t: Transform3D, half: Vector3, cyl := false, mu := 1.0) -> Prim:
	var p := Prim.new()
	p.set_xf(t)
	p.h = Vector3(half.x, half.y, half.x) if cyl else half
	p.cyl = cyl
	p.mu = mu
	p.bound = p.h.length()
	prims.append(p)
	return p


func ground_h(_x: float, _z: float) -> float:
	return 0.0

func ground_n(_x: float, _z: float) -> Vector3:
	return Vector3.UP

func is_flat(_b: AABB) -> bool:
	return true

func ground_mu(_x: float, _z: float) -> float:
	return 1.0


func step(delta: float) -> void:
	var sub := maxi(1, roundi(delta * SoftCar.HZ))
	var act: Array[SoftCar] = []
	for c in cars:
		if c.asleep and _should_wake(c):
			c.wake()
		if not c.asleep:
			c.begin_tick(delta)
	for c in cars:
		if not c.asleep:
			act.append(c)
	_find_pairs(delta)
	for s in sub:
		for m in movers:
			m.set_xf(Transform3D(m.xf.basis, m.xf.origin + m.lv * SoftCar.DT))
		if act.size() > 1:
			# каждая машина считается на своём ядре процессора
			WorkerThreadPool.wait_for_group_task_completion(
				WorkerThreadPool.add_group_task(func(i: int) -> void: act[i].substep_a(), act.size(), -1, true))
		else:
			for c in act:
				c.substep_a()
		for p: Array in _pairs:
			_solve_pair(p[0], p[1], p[2], p[3], p[4], p[5])
		for c in act:
			c.substep_b()
	for c in act:
		c.end_tick(delta)
		if c.still > 1.2 and not c.is_player:
			c.asleep = true


func _should_wake(c: SoftCar) -> bool:
	for o in cars:
		if o != c and not o.asleep and o.still < 0.5 and o.aabb.grow(0.25 + o.frame_vel.length() * 0.05).intersects(c.aabb):
			return true
	for m in movers:
		if m.lv.length_squared() > 0.01 and c.aabb.grow(0.3).intersects(m.xf * AABB(-m.h, m.h * 2.0)):
			return true
	return false


## Контакт двух мягких тел. Поверхность каждой машины — плотный слой сфер
## (узлы, середины рёбер, центры граней); зазоры между ними меньше самих сфер,
## поэтому кузова не могут пройти друг сквозь друга, как бы их ни смяло.
const PAIR_D := SoftCar.SKIN * 2.0 + 0.03

func _find_pairs(delta: float) -> void:
	_pairs.clear()
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var a := cars[i]
			var b := cars[j]
			if a.asleep or b.asleep:
				continue
			var step_v := (a.frame_vel - b.frame_vel) * delta
			var reach := PAIR_D + step_v.length() + 0.1
			if a.aabb.grow(reach).intersects(b.aabb):
				_collect(a, b, reach, step_v)


func _collect(a: SoftCar, b: SoftCar, reach: float, sv: Vector3) -> void:
	var abox := a.aabb.grow(reach)
	var bbox := b.aabb.grow(reach)
	var ia := PackedInt32Array()
	var ib := PackedInt32Array()
	for i in a.pn:
		if bbox.has_point(a.ppos[i]):
			ia.append(i)
	for i in b.pn:
		if abox.has_point(b.ppos[i]):
			ib.append(i)
	var pa := PackedInt32Array()
	var pb := PackedInt32Array()
	var s2 := maxf(sv.length_squared(), 1.0e-6)
	var lim := PAIR_D + 0.05 + 0.3 * sv.length()
	lim *= lim
	for i in ia.size():
		var p := a.ppos[ia[i]]
		for j in ib.size():
			var d := p - b.ppos[ib[j]]
			# ближайшее сближение за тик
			if (d + sv * clampf(-d.dot(sv) / s2, 0.0, 1.0)).length_squared() < lim:
				pa.append(i)
				pb.append(j)
	if pa.size() > 0:
		_pairs.append([a, b, ia, ib, pa, pb])


func _solve_pair(a: SoftCar, b: SoftCar, ia: PackedInt32Array, ib: PackedInt32Array, pa: PackedInt32Array, pb: PackedInt32Array) -> void:
	var xa := PackedVector3Array()
	var xb := PackedVector3Array()
	xa.resize(ia.size())
	xb.resize(ib.size())
	for i in ia.size():
		xa[i] = a.point(ia[i])
	for i in ib.size():
		xb[i] = b.point(ib[i])
	const D2 := PAIR_D * PAIR_D
	for k in pa.size():
		if xa[pa[k]].distance_squared_to(xb[pb[k]]) >= D2:
			continue
		var pi := ia[pa[k]]
		var qi := ib[pb[k]]
		var p := a.point(pi)
		var q := b.point(qi)
		var nn := p - q
		var dist := nn.length()
		var depth := PAIR_D - dist
		if depth <= 0.0 or dist < 1.0e-4:
			continue
		nn /= dist
		var a0 := a.pa[pi]
		var b0 := b.pa[qi]
		var ka := a.pk[pi]
		var kb := b.pk[qi]
		var wsum := a.w[a0] / ka + b.w[b0] / kb
		var tang := (p - a.point_prev(pi)) - (q - b.point_prev(qi))
		var vn := tang.dot(nn)
		depth = minf(depth, maxf(0.0, -vn) + 0.006)
		tang -= nn * vn
		var tl := tang.length()
		var corr := nn * depth
		if tl > 1.0e-7:
			corr -= tang * minf(1.0, 0.35 * depth / tl)
		corr /= wsum
		a.shift(pi, corr * (a.w[a0] / ka))
		b.shift(qi, corr * (-b.w[b0] / kb))
		var fo := depth / wsum * SoftCar.HZ * SoftCar.HZ
		if fo > a.hit_force:
			a.hit_force = fo
			a.hit_pos = p
		if fo > b.hit_force:
			b.hit_force = fo
			b.hit_pos = p
		if depth > 0.006:
			a._dent(pi, nn, depth)
			b._dent(qi, -nn, depth)
