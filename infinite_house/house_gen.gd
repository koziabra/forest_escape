class_name HouseGen
extends RefCounted
## Планировка бесконечного дома.
## Дом разбит на блоки 20x20 м. Каждый блок строится из зерна и своих координат,
## поэтому один и тот же блок всегда одинаковый, а хранить весь дом не нужно.

const CH := 20.0      # размер блока
const FH := 3.2       # высота этажа
const WT := 0.08      # половина толщины стены
const DOOR_NEED := 1.5
# лестничная клетка: a - вдоль лестницы, b - поперёк
const ST_L := 8.0
const ST_W := 4.2
const ST_A0 := 1.5
const ST_A1 := 6.5
const ST_B := 1.5

class Room:
	var id: Vector4i            # блок x,y,z + номер комнаты
	var rect: Rect2             # координаты внутри блока
	var portals: Array[Portal] = []
	var stair: Stair = null
	var up := false
	var down := false

class Portal:
	var key: String
	var a: Vector4i             # пос. p задана в координатах блока комнаты a
	var b: Vector4i
	var axis := 0               # 0: стена x=const, 1: стена z=const
	var p := Vector2.ZERO       # центр проёма
	var w := 1.0
	var h := 2.1
	var door := true
	var style := 0

class Stair:
	var along_x: bool
	var a0: float
	var asg: float
	var b0: float
	var bsg: float
	func pt(a: float, b: float) -> Vector2:
		var u := a0 + asg * a
		var v := b0 + bsg * b
		return Vector2(u, v) if along_x else Vector2(v, u)
	func ab(p: Vector2) -> Vector2:
		var u := p.x if along_x else p.y
		var v := p.y if along_x else p.x
		return Vector2((u - a0) * asg, (v - b0) * bsg)
	func rect(a1: float, b1: float, a2: float, b2: float) -> Rect2:
		var p := pt(a1, b1)
		var q := pt(a2, b2)
		return Rect2(p.min(q), (p - q).abs())

var world_seed := 1
var _cache := {}

func _rng(v: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([world_seed, v])
	return r

func stair_of(x: int, z: int) -> Stair:
	if x == 0 and z == 0:
		return null
	var r := _rng(["st", x, z])
	if r.randf() > 0.36:
		return null
	var s := Stair.new()
	s.along_x = r.randf() < 0.5
	var f := r.randf() < 0.5
	s.a0 = 0.0 if f else CH
	s.asg = 1.0 if f else -1.0
	f = r.randf() < 0.5
	s.b0 = 0.0 if f else CH
	s.bsg = 1.0 if f else -1.0
	return s

## Есть ли пролёт с этажа c.y на c.y+1
func has_flight(c: Vector3i) -> bool:
	return stair_of(c.x, c.z) != null and _rng(["fl", c]).randf() < 0.8

func _split(r: Rect2, g: RandomNumberGenerator, target: float, out: Array[Rect2]) -> void:
	var s := r.size
	var along_x := s.x > s.y
	var l := maxf(s.x, s.y)
	var m := minf(s.x, s.y)
	if l < 5.0 or (s.x * s.y < target and l / m < 2.3) or (m < 2.6 and l < 11.0):
		out.append(r)
		return
	var parts: Array[float] = []
	if l > 11.0 and m > 6.0 and g.randf() < 0.5:   # коридор посередине
		var cw := g.randf_range(1.9, 2.5)
		var at := g.randf_range(0.3, 0.62) * l
		parts = [at, cw, l - at - cw]
	else:
		var at := clampf(g.randf_range(0.32, 0.68) * l, 2.2, l - 2.2)
		parts = [at, l - at]
	var o := 0.0
	for p in parts:
		var q := Rect2(r.position + (Vector2(o, 0) if along_x else Vector2(0, o)), Vector2(p, s.y) if along_x else Vector2(s.x, p))
		o += p
		if p < 2.6 and parts.size() == 3:
			out.append(q)
		else:
			_split(q, g, target * g.randf_range(0.75, 1.3), out)

## Общий участок стены двух комнат: [axis, coord, from, to] или []
static func _shared(a: Rect2, b: Rect2) -> Array:
	var lo: float
	var hi: float
	if absf(a.end.x - b.position.x) < 0.01 or absf(b.end.x - a.position.x) < 0.01:
		lo = maxf(a.position.y, b.position.y)
		hi = minf(a.end.y, b.end.y)
		if hi - lo >= DOOR_NEED:
			return [0, a.end.x if absf(a.end.x - b.position.x) < 0.01 else a.position.x, lo, hi]
	if absf(a.end.y - b.position.y) < 0.01 or absf(b.end.y - a.position.y) < 0.01:
		lo = maxf(a.position.x, b.position.x)
		hi = minf(a.end.x, b.end.x)
		if hi - lo >= DOOR_NEED:
			return [1, a.end.y if absf(a.end.y - b.position.y) < 0.01 else a.position.y, lo, hi]
	return []

func _portal(sh: Array, a: Vector4i, b: Vector4i, g: RandomNumberGenerator) -> Portal:
	var p := Portal.new()
	p.a = a
	p.b = b
	p.axis = sh[0]
	var span: float = sh[3] - sh[2]
	if span > 2.6 and g.randf() < 0.24:
		p.door = false
		p.w = minf(g.randf_range(1.4, 2.4), span - 0.8)
		p.h = 2.25
	p.style = g.randi() % 6
	var m := p.w * 0.5 + 0.22
	var t := g.randf_range(sh[2] + m, sh[3] - m)
	p.p = Vector2(sh[1], t) if p.axis == 0 else Vector2(t, sh[1])
	p.key = "%s|%s" % [a, b]
	return p

## Комнаты блока и двери между ними (без дверей в соседние блоки)
func _layout(c: Vector3i) -> Array[Room]:
	if _cache.has(c):
		return _cache[c]
	if _cache.size() > 400:
		_cache.clear()
	var rooms: Array[Room] = []
	var st := stair_of(c.x, c.z)
	for attempt in 40:
		rooms = []
		var g := _rng(["lay", c, attempt])
		var rects: Array[Rect2] = []
		var target: float = [14.0, 22.0, 30.0, 45.0, 80.0, 130.0][g.rand_weighted(PackedFloat32Array([2, 4, 4, 3, 1.6, 0.8]))]
		if st:
			rects.append(st.rect(0, 0, ST_L, ST_W))
			_split(st.rect(ST_L, 0, CH, ST_W), g, target, rects)
			_split(st.rect(0, ST_W, CH, CH), g, target, rects)
		elif g.randf() < 0.05:
			rects.append(Rect2(0, 0, CH, CH))
		else:
			_split(Rect2(0, 0, CH, CH), g, target, rects)
		for i in rects.size():
			var r := Room.new()
			r.id = Vector4i(c.x, c.y, c.z, i)
			r.rect = rects[i]
			rooms.append(r)
		var cand := []
		for i in rooms.size():
			for j in range(i + 1, rooms.size()):
				var sh := _shared(rooms[i].rect, rooms[j].rect)
				if sh:
					cand.append([i, j, sh])
		for i in range(cand.size() - 1, 0, -1):
			var j := g.randi_range(0, i)
			var t = cand[i]
			cand[i] = cand[j]
			cand[j] = t
		var par := range(rooms.size())
		var joined := 1
		for e in cand:
			var x: int = e[0]
			var y: int = e[1]
			while par[x] != x: x = par[x]
			while par[y] != y: y = par[y]
			if x != y:
				par[x] = y
				joined += 1
			elif g.randf() > 0.3:
				continue
			var p := _portal(e[2], rooms[e[0]].id, rooms[e[1]].id, g)
			rooms[e[0]].portals.append(p)
			rooms[e[1]].portals.append(p)
		if joined == rooms.size():
			break
	if st:
		rooms[0].up = has_flight(c)
		rooms[0].down = has_flight(c - Vector3i(0, 1, 0))
		if rooms[0].up or rooms[0].down:
			rooms[0].stair = st
	_cache[c] = rooms
	return rooms

## Двери через границу блока c и соседа (dir 0: x+1, 1: z+1)
func _border(c: Vector3i, dir: int) -> Array[Portal]:
	var d := c + (Vector3i(1, 0, 0) if dir == 0 else Vector3i(0, 0, 1))
	var off := Vector2(CH, 0) if dir == 0 else Vector2(0, CH)
	var g := _rng(["bor", c, dir])
	var cand := []
	for a in _layout(c):
		for b in _layout(d):
			var sh := _shared(a.rect, Rect2(b.rect.position + off, b.rect.size))
			if not sh or sh[0] != dir:
				continue
			if _stair_wall(a, off * 0.5 + Vector2(CH, CH) * 0.5) or _stair_wall(b, Vector2(CH, CH) * 0.5 - off * 0.5):
				continue
			cand.append([a, b, sh])
	var out: Array[Portal] = []
	var n := g.randi_range(1, 3)
	while n > 0 and cand:
		var e = cand.pop_at(g.randi_range(0, cand.size() - 1))
		out.append(_portal(e[2], e[0].id, e[1].id, g))
		n -= 1
	return out

## Лежит ли глухая стена лестницы (b=0) на границе блока, середина которой в точке m
func _stair_wall(r: Room, m: Vector2) -> bool:
	if stair_of(r.id.x, r.id.z) == null or r.id.w != 0:
		return false
	return absf(stair_of(r.id.x, r.id.z).ab(m).y) < 0.01

## Полный блок: комнаты со всеми дверями. Возвращает новые объекты.
func chunk(c: Vector3i) -> Array[Room]:
	var out: Array[Room] = []
	for r in _layout(c):
		var n := Room.new()
		n.id = r.id
		n.rect = r.rect
		n.stair = r.stair
		n.up = r.up
		n.down = r.down
		n.portals = r.portals.duplicate()
		out.append(n)
	for dir in 2:
		for p in _border(c, dir):
			out[p.a.w].portals.append(p)
		for p in _border(c - (Vector3i(1, 0, 0) if dir == 0 else Vector3i(0, 0, 1)), dir):
			out[p.b.w].portals.append(p)
	return out

## Центр проёма в координатах блока комнаты rid
static func local_p(p: Portal, rid: Vector4i) -> Vector2:
	return p.p + Vector2(p.a.x - rid.x, p.a.z - rid.z) * CH

static func other(p: Portal, rid: Vector4i) -> Vector4i:
	return p.b if p.a == rid else p.a
