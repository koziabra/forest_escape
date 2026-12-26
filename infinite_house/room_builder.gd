class_name RoomBuilder
extends RefCounted
## Превращает комнату из HouseGen в готовую геометрию: стены, пол, мебель, препятствия, лампу.
## Работает в фоновом потоке, поэтому здесь только данные и никаких узлов.
## Мебель рисуется в местной системе: x - вдоль стены, z - от стены в комнату, y - вверх.

# id: [название, мин. площадь, макс. площадь, вес, странность]
const TYPES := {
	"living": ["Гостиная", 15, 70, 10, 0], "bedroom": ["Спальня", 10, 40, 11, 0],
	"kitchen": ["Кухня", 9, 36, 9, 0], "bath": ["Ванная", 4, 20, 9, 0],
	"dining": ["Столовая", 15, 80, 6, 0], "library": ["Библиотека", 11, 170, 7, 0],
	"study": ["Кабинет", 8, 32, 7, 0], "nursery": ["Детская", 9, 34, 5, 0],
	"storage": ["Кладовая", 4, 30, 6, 0], "laundry": ["Прачечная", 6, 24, 4, 0],
	"music": ["Музыкальная комната", 16, 80, 4, 0], "garden": ["Зимний сад", 14, 200, 5, 0],
	"gallery": ["Галерея", 20, 420, 5, 0], "ballroom": ["Бальный зал", 60, 420, 12, 0],
	"cafe": ["Чайная", 26, 160, 4, 0], "fireplace": ["Каминная", 14, 60, 6, 0],
	"cinema": ["Кинозал", 28, 170, 4, 0], "workshop": ["Мастерская", 10, 50, 4, 0],
	"empty": ["Пустая комната", 5, 90, 4, 0], "pool": ["Купальня", 30, 420, 5, 0],
	"ward": ["Палата", 24, 170, 3, 1], "upside": ["Комната наоборот", 9, 60, 4, 1],
	"clocks": ["Комната часов", 9, 80, 4, 1], "chairs": ["Комната стульев", 12, 120, 4, 1],
	"tvs": ["Комната экранов", 8, 60, 4, 1], "red": ["Красная комната", 6, 90, 4, 1],
	"trees": ["Лес внутри", 24, 420, 5, 1], "boxes": ["Склад вещей", 24, 420, 4, 0],
	"mannequins": ["Примерочная", 12, 100, 4, 1], "doors": ["Комната дверей", 9, 80, 3, 1],
	"white": ["Белая комната", 9, 160, 3, 1], "beds": ["Общая спальня", 34, 300, 4, 1],
}
const WOODS := [Color("6b4226"), Color("4a2c1a"), Color("8a5f3a"), Color("a67c52"), Color("35221a"), Color("7b3f2a"), Color("d8d0c0"), Color("5a6660")]
const CLOTH := [Color("7a2e2e"), Color("2e4a5c"), Color("3f5a3c"), Color("8c6d3a"), Color("5c3a5e"), Color("94867a"), Color("a8583a"), Color("33363f"), Color("b59a5a"), Color("3a6b6b")]
const WALL_T := [Color("b8a888"), Color("8fa38c"), Color("a87c6c"), Color("7f93a3"), Color("b5946a"), Color("9a7f96"), Color("c4b8a4"), Color("6d8577"), Color("a35f55"), Color("c2a45c"), Color("64748a"), Color("8a8f6a")]
const PASTEL := [Color("cfe0dc"), Color("e2d4dc"), Color("d8e0c4"), Color("c6d4e6"), Color("e8dcc0")]
const WHITE := Color(0.86, 0.85, 0.82)
const DARK := Color(0.07, 0.07, 0.08)
const BRASS := Color(0.72, 0.55, 0.25)
const STEEL := Color(0.55, 0.57, 0.6)

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var t := PackedFloat32Array()    # касательные (только у стен и пола)
	var m := PackedFloat32Array()    # x, y, ширина, высота в метрах
	var i := PackedInt32Array()

class Built:
	var room: HouseGen.Room
	var surf := {}
	var solids: Array[Rect2] = []
	var title := ""
	var type := ""
	var h := 2.8
	var step := "wood"
	var lamp := {}
	var spots: Array[Vector3] = []
	var clock = null
	var nwalls := 0                  # первые nwalls препятствий - стены

static var _bs := PackedVector3Array()
static var _bi := PackedVector3Array()
static var _bidx := PackedInt32Array()

## Заготовка куба со скошенными рёбрами; вызвать один раз до запуска потоков
static func setup() -> void:
	if _bs:
		return
	var pos := []
	for k in 8:
		var s := Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1)
		for ax in 3:
			var ins := -s
			ins[ax] = 0
			_bs.append(s)
			_bi.append(ins)
			pos.append(s + ins * 0.2)
	var tri := func(a: int, b: int, c: int):
		var cr: Vector3 = (pos[b] - pos[a]).cross(pos[c] - pos[a])
		if cr.dot(pos[a] + pos[b] + pos[c]) > 0:
			_bidx.append_array([a, c, b])
		else:
			_bidx.append_array([a, b, c])
	for ax in 3:
		var o1 := 1 << ((ax + 1) % 3)
		var o2 := 1 << ((ax + 2) % 3)
		for s in [0, 1 << ax]:
			var q := [s * 3 + ax, (s | o1) * 3 + ax, (s | o1 | o2) * 3 + ax, (s | o2) * 3 + ax]
			tri.call(q[0], q[1], q[2])
			tri.call(q[0], q[2], q[3])
	for ax in 3:
		var a1 := (ax + 1) % 3
		var a2 := (ax + 2) % 3
		for k in 4:
			var c0 := (1 << a1 if k & 1 else 0) | (1 << a2 if k & 2 else 0)
			var c1 := c0 | (1 << ax)
			tri.call(c0 * 3 + a1, c1 * 3 + a1, c1 * 3 + a2)
			tri.call(c0 * 3 + a1, c1 * 3 + a2, c0 * 3 + a2)
	for k in 8:
		tri.call(k * 3, k * 3 + 1, k * 3 + 2)

var g := RandomNumberGenerator.new()
var out: Built
var M := Transform3D()              # текущее положение предмета
var R: Rect2                        # комната внутри стен
var occ: Array[Rect2] = []          # занятые места на полу
var hang := [[], [], [], []]        # занятые участки стен
var doors: Array[Vector2] = []
var wood: Color
var wood2: Color
var cloth: Color
var cloth2: Color
var flipped := false

# ---------------------------------------------------------------- примитивы

var pre := ""                      # "!" - предмет не отбрасывает тень (люстры)

func _s(k: String) -> Surf:
	k = pre + k
	if not out.surf.has(k):
		out.surf[k] = Surf.new()
	return out.surf[k]

func bx(pos: Vector3, size: Vector3, col: Color, k := "wood", bevel := 0.012, rot := Basis()) -> void:
	var s := _s(k)
	var hs := size * 0.5
	bevel = minf(bevel, minf(hs.x, minf(hs.y, hs.z)) * 0.8)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	v.resize(24)
	n.resize(24)
	u.resize(24)
	var long := size.max_axis_index()
	var o := g.randf()
	for j in 24:
		var ax := j % 3
		var p := _bs[j] * hs + _bi[j] * bevel
		v[j] = p
		var nn := Vector3.ZERO
		nn[ax] = _bs[j][ax]
		n[j] = nn
		var a := long if long != ax else (ax + 1) % 3
		u[j] = Vector2(p[3 - a - ax] + o, p[a] + o * 3.0)
	var T := M * Transform3D(rot, pos)
	var base := s.v.size()
	s.v.append_array(T * v)
	s.n.append_array(Transform3D(T.basis, Vector3.ZERO) * n)
	s.u.append_array(u)
	var c := PackedColorArray()
	c.resize(24)
	c.fill(col)
	s.c.append_array(c)
	for j in _bidx:
		s.i.append(base + j)

## x,z - центр, y - низ
func b(x: float, y: float, z: float, sx: float, sy: float, sz: float, col: Color, k := "wood", bevel := 0.012) -> void:
	bx(Vector3(x, y + sy * 0.5, z), Vector3(sx, sy, sz), col, k, bevel)

## Тело вращения: профиль из точек (радиус, высота)
func lathe(pos: Vector3, prof: Array, col: Color, k := "plain", seg := 12, rot := Basis()) -> void:
	var s := _s(k)
	var T := M * Transform3D(rot, pos)
	for q in prof.size() - 1:
		var p0: Vector2 = prof[q]
		var p1: Vector2 = prof[q + 1]
		var d := (p1 - p0)
		var nr := Vector2(d.y, -d.x).normalized()
		var base := s.v.size()
		for j in seg + 1:
			var a := TAU * j / seg
			var ca := cos(a)
			var sa := sin(a)
			var n := (T.basis * Vector3(ca * nr.x, nr.y, sa * nr.x)).normalized()
			s.v.append(T * Vector3(ca * p0.x, p0.y, sa * p0.x))
			s.v.append(T * Vector3(ca * p1.x, p1.y, sa * p1.x))
			s.n.append(n)
			s.n.append(n)
			s.c.append(col)
			s.c.append(col)
			s.u.append(Vector2(float(j) / seg * p0.x * 6.0, p0.y))
			s.u.append(Vector2(float(j) / seg * p0.x * 6.0, p1.y))
			if j < seg:
				var e := base + j * 2
				s.i.append_array([e, e + 2, e + 1, e + 1, e + 2, e + 3])

func cyl(x: float, y: float, z: float, r: float, h: float, col: Color, k := "plain", seg := 12) -> void:
	lathe(Vector3(x, y, z), [Vector2(0, 0), Vector2(r, 0), Vector2(r, h), Vector2(0, h)], col, k, seg)

func ball(p: Vector3, r: float, col: Color, k := "plain", sy := 1.0) -> void:
	var pr := []
	for j in 7:
		var a := -PI / 2 + PI * j / 6
		pr.append(Vector2(maxf(cos(a) * r, 0), sin(a) * r * sy))
	lathe(p, pr, col, k, 10)

## Четырёхугольник с произвольными UV (картины, листья, тени)
func quad(o: Vector3, ex: Vector3, ey: Vector3, col: Color, k: String, uv := Rect2(0, 0, 1, 1)) -> void:
	var s := _s(k)
	var base := s.v.size()
	var n := (M.basis * ex.cross(ey)).normalized()
	for j in 4:
		var a := 1.0 if j == 1 or j == 2 else 0.0
		var c := 1.0 if j >= 2 else 0.0
		s.v.append(M * (o + ex * a + ey * c))
		s.n.append(n)
		s.c.append(col)
		s.u.append(uv.position + Vector2(a, 1.0 - c) * uv.size)
	s.i.append_array([base, base + 2, base + 1, base, base + 3, base + 2])

## Плоскость стены/пола: uv в метрах, full - полный размер стены (для затемнения углов)
func plane(o: Vector3, ex: Vector3, ey: Vector3, r: Rect2, full: Vector2, col: Color, k: String) -> void:
	if r.size.x < 0.005 or r.size.y < 0.005:
		return
	var s := _s("#" + k)
	var base := s.v.size()
	var n := (M.basis * ex.cross(ey)).normalized()
	var tg := M.basis * ex
	for j in 4:
		var q := r.position + r.size * Vector2(1.0 if j == 1 or j == 2 else 0.0, 1.0 if j >= 2 else 0.0)
		s.v.append(M * (o + ex * q.x + ey * q.y))
		s.n.append(n)
		s.c.append(col)
		s.t.append_array([tg.x, tg.y, tg.z, 1.0])
		s.m.append_array([q.x, q.y, full.x, full.y])
	s.i.append_array([base, base + 2, base + 1, base, base + 3, base + 2])

# ---------------------------------------------------------------- размещение

func _side(s: int) -> Transform3D:
	var c := R.get_center()
	match s:
		0: return Transform3D(Basis(), Vector3(c.x, 0, R.position.y))
		1: return Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(R.end.x, 0, c.y))
		2: return Transform3D(Basis(Vector3.UP, PI), Vector3(c.x, 0, R.end.y))
	return Transform3D(Basis(Vector3.UP, PI / 2), Vector3(R.position.x, 0, c.y))

func _len(s: int) -> float:
	return R.size.x if s % 2 == 0 else R.size.y

static func _rect(T: Transform3D, x0: float, z0: float, x1: float, z1: float) -> Rect2:
	var p := T * Vector3(x0, 0, z0)
	var q := T * Vector3(x1, 0, z1)
	return Rect2(minf(p.x, q.x), minf(p.z, q.z), absf(p.x - q.x), absf(p.z - q.z))

func _free(r: Rect2) -> bool:
	if not R.grow(0.02).encloses(r):
		return false
	for o in occ:
		if o.intersects(r):
			return false
	return true

## Проверяет, что из каждой двери можно дойти до каждой, если поставить ещё и r
func _walkable(r: Rect2) -> bool:
	if doors.size() < 2:
		return true
	var cell := 0.25 if R.get_area() < 90 else 0.4
	var w := int(ceil(R.size.x / cell))
	var h := int(ceil(R.size.y / cell))
	var grid := PackedByteArray()
	grid.resize(w * h)
	for q in out.solids + [r]:
		var e: Rect2 = q.grow(0.34)
		var x0 := maxi(0, ceili((e.position.x - R.position.x) / cell - 0.5))
		var x1 := mini(w - 1, floori((e.end.x - R.position.x) / cell - 0.5))
		var y0 := maxi(0, ceili((e.position.y - R.position.y) / cell - 0.5))
		var y1 := mini(h - 1, floori((e.end.y - R.position.y) / cell - 0.5))
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				grid[y * w + x] = 1
	var goals := {}
	var start := -1
	for d in doors:
		var c := ((d - R.position) / cell).floor()
		start = clampi(int(c.y), 0, h - 1) * w + clampi(int(c.x), 0, w - 1)
		if grid[start]:
			return false
		goals[start] = true
	var q := PackedInt32Array([start])
	grid[start] = 1
	while q:
		var p := q[-1]
		q.resize(q.size() - 1)
		goals.erase(p)
		if goals.is_empty():
			return true
		var x := p % w
		if x > 0 and not grid[p - 1]: grid[p - 1] = 1; q.append(p - 1)
		if x < w - 1 and not grid[p + 1]: grid[p + 1] = 1; q.append(p + 1)
		if p >= w and not grid[p - w]: grid[p - w] = 1; q.append(p - w)
		if p < w * (h - 1) and not grid[p + w]: grid[p + w] = 1; q.append(p + w)
	return false

func _put(r: Rect2, solid: bool) -> bool:
	if not _free(r):
		return false
	if solid and not flipped:
		if not _walkable(r):
			return false
		out.solids.append(r)
	occ.append(r)
	if solid and not flipped:
		var keep := M
		M = Transform3D(Basis(), Vector3(r.get_center().x, 0.012, r.get_center().y))
		var e := r.size * 0.5 + Vector2(0.14, 0.14)
		quad(Vector3(-e.x, 0, e.y), Vector3(e.x * 2, 0, 0), Vector3(0, 0, -e.y * 2), Color(0, 0, 0, 0.75), "shadow")
		M = keep
	return true

func _flip() -> void:
	if flipped:
		M = M * Transform3D(Basis(Vector3.BACK, PI), Vector3(0, out.h, 0))

## Ставит предмет w x d к стене. side -1 - любая стена, corner - в угол
func wall(w: float, d: float, tall := false, solid := true, side := -1, corner := false) -> bool:
	for t in 12:
		var s := side if side >= 0 else g.randi() % 4
		var L := _len(s)
		if L < w + 0.05:
			continue
		var x := g.randf_range(-L / 2 + w / 2, L / 2 - w / 2)
		if corner:
			x = (L / 2 - w / 2) * (1 if g.randf() < 0.5 else -1)
		var T := _side(s)
		if tall and _busy(s, x - w / 2, x + w / 2):
			continue
		M = T * Transform3D(Basis(), Vector3(x, 0, 0))
		if _put(_rect(M, -w / 2, 0.0, w / 2, d), solid):
			if tall:
				hang[s].append([x - w / 2, x + w / 2])
			_flip()
			return true
	return false

func _busy(s: int, a: float, z: float) -> bool:
	for e in hang[s]:
		if e[0] < z and e[1] > a:
			return true
	return false

## Вешает предмет шириной w на стену (M - на поверхности стены)
func hung(w: float, side := -1) -> bool:
	for t in 10:
		var s := side if side >= 0 else g.randi() % 4
		var L := _len(s)
		if L < w + 0.3:
			continue
		var x := g.randf_range(-L / 2 + w / 2 + 0.1, L / 2 - w / 2 - 0.1)
		if _busy(s, x - w / 2 - 0.08, x + w / 2 + 0.08):
			continue
		hang[s].append([x - w / 2, x + w / 2])
		M = _side(s) * Transform3D(Basis(), Vector3(x, 0, 0))
		return true
	return false

## Ставит предмет в комнате не у стены (M - центр предмета)
func mid(w: float, d: float, center := false, solid := true, margin := 0.0) -> bool:
	for t in 12:
		var turn := g.randi() % 4
		var W := w if turn % 2 == 0 else d
		var D := d if turn % 2 == 0 else w
		if R.size.x < W + 0.1 or R.size.y < D + 0.1:
			continue
		var p := R.get_center()
		if center:
			p += Vector2(g.randf_range(-0.2, 0.2), g.randf_range(-0.2, 0.2)) * (1 + t * 0.4)
		else:
			p = Vector2(g.randf_range(R.position.x + W / 2, R.end.x - W / 2), g.randf_range(R.position.y + D / 2, R.end.y - D / 2))
		var r := Rect2(p - Vector2(W, D) / 2, Vector2(W, D))
		if not _free(r.grow(margin)):
			continue
		if _put(r, solid):
			M = Transform3D(Basis(Vector3.UP, turn * PI / 2), Vector3(p.x, 0, p.y))
			_flip()
			return true
	return false

func at(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))

func pick(a: Array) -> Variant:
	return a[g.randi() % a.size()]

func vary(c: Color, k := 0.12) -> Color:
	return c * g.randf_range(1.0 - k, 1.0 + k)

func spot(x: float, y: float, z: float) -> void:
	if not flipped:
		out.spots.append(M * Vector3(x, y, z))

# ---------------------------------------------------------------- мебель

func legs(w: float, d: float, h: float, z0: float, t := 0.05, col := wood) -> void:
	for sx in [-1, 1]:
		b(sx * (w / 2 - t), 0, z0 + t, t, h, t, col)
		b(sx * (w / 2 - t), 0, z0 + d - t, t, h, t, col)

func chair_at(T: Transform3D, col := wood, seat := cloth) -> void:
	var keep := M
	M = M * T
	legs(0.42, 0.42, 0.45, -0.21, 0.035, col)
	b(0, 0.43, 0, 0.44, 0.05, 0.44, seat, "fabric", 0.02)
	for sx in [-1, 1]:
		b(sx * 0.19, 0.45, -0.2, 0.035, 0.5, 0.03, col)
	b(0, 0.82, -0.2, 0.36, 0.12, 0.022, col)
	b(0, 0.62, -0.2, 0.36, 0.05, 0.02, col)
	M = keep

func sofa(w: float) -> void:
	var c := cloth
	b(0, 0.08, 0.46, w, 0.3, 0.86, c, "fabric", 0.04)
	b(0, 0.3, 0.17, w, 0.52, 0.26, c, "fabric", 0.07)
	for s in [-1, 1]:
		b(s * (w / 2 - 0.1), 0.1, 0.47, 0.2, 0.5, 0.86, c * 0.93, "fabric", 0.06)
	var n := maxi(1, int(round((w - 0.4) / 0.65)))
	var cw := (w - 0.42) / n
	for j in n:
		b((j - (n - 1) * 0.5) * cw, 0.37, 0.58, cw - 0.02, 0.14, 0.6, c * 1.1, "fabric", 0.05)
	if g.randf() < 0.7:
		bx(Vector3(w / 2 - 0.42, 0.65, 0.4), Vector3(0.38, 0.38, 0.13), cloth2, "fabric", 0.05, Basis(Vector3.RIGHT, -0.35))
	legs(w - 0.1, 0.8, 0.08, 0.05)

func table(w: float, d: float, h: float, z0 := 0.0) -> void:
	legs(w - 0.06, d - 0.06, h - 0.04, z0 + 0.03, 0.06)
	b(0, h - 0.045, z0 + d / 2, w, 0.045, d, wood)
	b(0, h - 0.12, z0 + d / 2, w - 0.16, 0.08, d - 0.16, wood * 0.85)
	spot(0.1, h + 0.005, z0 + d / 2)

func books(x0: float, x1: float, y: float, z: float, hmax: float) -> void:
	var x := x0
	while x < x1 - 0.05:
		if g.randf() < 0.06:
			x += g.randf_range(0.05, 0.2)
			continue
		var w := g.randf_range(0.03, 0.075)
		var h := hmax * g.randf_range(0.66, 0.95)
		b(x + w / 2, y, z, w - 0.004, h, 0.18, vary(pick(CLOTH), 0.35), "fabric", 0.004)
		x += w

func shelf(w: float, h: float, filled := 0.9) -> void:
	for s in [-1, 1]:
		b(s * (w / 2 - 0.02), 0, 0.15, 0.04, h, 0.3, wood)
	b(0, 0, 0.012, w - 0.04, h, 0.02, wood * 0.7)
	var n := int(h / 0.36)
	for j in n + 1:
		b(0, minf(j * (h - 0.04) / n, h - 0.04), 0.15, w - 0.06, 0.035, 0.28, wood)
		if j < n and g.randf() < filled:
			books(-w / 2 + 0.05, w / 2 - 0.05, j * (h - 0.04) / n + 0.036, 0.14, (h - 0.04) / n - 0.05)

func wardrobe(w: float, h: float) -> void:
	b(0, 0.06, 0.29, w, h - 0.06, 0.56, wood * 0.85)
	b(0, h, 0.3, w + 0.06, 0.05, 0.62, wood)
	for s in [-1, 1]:
		b(s * w / 4, 0.12, 0.575, w / 2 - 0.03, h - 0.2, 0.025, wood)
		b(s * w / 4, 0.24, 0.59, w / 2 - 0.2, h - 0.44, 0.014, wood * 1.12)
		cyl(s * 0.05, h * 0.5, 0.6, 0.015, 0.09, BRASS)

func dresser(w: float, h: float) -> void:
	b(0, 0.05, 0.22, w, h - 0.05, 0.42, wood * 0.85)
	b(0, h, 0.23, w + 0.04, 0.03, 0.46, wood)
	for j in 3:
		var e := (h - 0.12) / 3
		b(0, 0.08 + j * e, 0.435, w - 0.06, e - 0.03, 0.02, wood * 1.1)
		for s in [-1, 1]:
			ball(Vector3(s * w * 0.25, 0.08 + j * e + e * 0.45, 0.455), 0.018, BRASS)
	spot(0.12, h + 0.035, 0.22)

func bed(w: float) -> void:
	b(0, 0.18, 1.02, w, 0.16, 2.0, wood)
	b(0, 0, 0.03, w + 0.06, g.randf_range(0.9, 1.25), 0.06, wood)
	b(0, 0, 2.03, w + 0.06, 0.5, 0.05, wood)
	b(0, 0.34, 1.03, w - 0.06, 0.2, 1.92, WHITE, "fabric", 0.05)
	b(0, 0.37, 1.35, w + 0.03, 0.2, 1.3, cloth, "fabric", 0.05)
	b(0, 0.53, 0.74, w + 0.02, 0.05, 0.26, cloth2, "fabric", 0.02)
	for j in (2 if w > 1.2 else 1):
		b((j - 0.5) * 0.7 if w > 1.2 else 0.0, 0.53, 0.32, 0.56, 0.13, 0.36, WHITE, "fabric", 0.06)

func table_lamp(x: float, y: float, z: float) -> void:
	lathe(Vector3(x, y, z), [Vector2(0.07, 0), Vector2(0.075, 0.02), Vector2(0.02, 0.05), Vector2(0.045, 0.14), Vector2(0.012, 0.24)], cloth2)
	lathe(Vector3(x, y + 0.2, z), [Vector2(0.13, 0), Vector2(0.08, 0.18)], _glow(), "glow")

func _glow() -> Color:
	return out.lamp.get("color", Color(1, 0.7, 0.4)) if out.lamp.get("mode", "off") != "off" else Color(0.12, 0.1, 0.08)

func floor_lamp() -> void:
	cyl(0, 0, 0.2, 0.15, 0.03, DARK)
	cyl(0, 0, 0.2, 0.013, 1.5, DARK, "plain", 6)
	lathe(Vector3(0, 1.4, 0.2), [Vector2(0.2, 0), Vector2(0.12, 0.26)], _glow(), "glow", 14)

func tv(z := 0.2, w := 0.9, on := true) -> void:
	b(0, 0.5, z, w, w * 0.62, 0.07, DARK, "plain")
	var c := Color(0.25, 0.4, 0.55) if on else Color(0.02, 0.02, 0.025)
	quad(Vector3(-w / 2 + 0.03, 0.53, z + 0.037), Vector3(w - 0.06, 0, 0), Vector3(0, w * 0.62 - 0.06, 0), c, "screen" if on else "plain")

func plant(h := 1.0, z := 0.25) -> void:
	lathe(Vector3(0, 0, z), [Vector2(0, 0), Vector2(0.13, 0), Vector2(0.19, 0.3), Vector2(0.17, 0.3), Vector2(0.0, 0.27)], vary(pick([Color("9c5a3c"), WHITE, Color("41556b")])))
	leaves(Vector3(0, 0.27, z), h, g.randi_range(9, 15), pick([Color("3d6b35"), Color("2e5a3f"), Color("5d7a34")]))

func leaves(o: Vector3, h: float, n: int, col: Color) -> void:
	for j in n:
		var a := TAU * j / n + g.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), 0, sin(a))
		var sd := Vector3(-d.z, 0, d.x) * g.randf_range(0.04, 0.08) * (0.6 + h * 0.6)
		var r := h * g.randf_range(0.25, 0.55)
		var p1 := o + d * r * 0.45 + Vector3(0, h * g.randf_range(0.5, 0.95), 0)
		var p2 := p1 + d * r * 0.6 + Vector3(0, h * g.randf_range(-0.25, 0.1), 0)
		var c := vary(col, 0.25)
		_leaf(o, p1, sd * 0.3, sd, c)
		_leaf(p1, p2, sd, sd * 0.05, c * 1.1)

func _leaf(p: Vector3, q: Vector3, w0: Vector3, w1: Vector3, col: Color) -> void:
	var s := _s("leaf")
	var base := s.v.size()
	var n := (M.basis * (q - p).cross(w1 + w0)).normalized()
	if n.y < 0: n = -n
	for v in [p - w0, p + w0, q + w1, q - w1]:
		s.v.append(M * v)
		s.n.append(n)
		s.c.append(col)
		s.u.append(Vector2.ZERO)
	s.i.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

func tree(h: float) -> void:
	var col := vary(Color(0.24, 0.17, 0.12), 0.25)
	var p := Vector3.ZERO
	var r := g.randf_range(0.11, 0.2)
	for j in 5:
		var q := p + Vector3(g.randf_range(-0.12, 0.12), h / 5, g.randf_range(-0.12, 0.12))
		var up := (q - p).normalized()
		var x := up.cross(Vector3.BACK).normalized()
		lathe(p, [Vector2(r, -0.02), Vector2(r * 0.86, h / 5 + 0.02)], col, "wood", 8, Basis(x, up, x.cross(up)))
		r *= 0.86
		p = q
		if j > 1:
			for e in 3:
				var a := g.randf() * TAU
				var d := Vector3(cos(a), g.randf_range(0.2, 0.7), sin(a)).normalized()
				var bl := g.randf_range(0.5, 1.1)
				var xx := d.cross(Vector3.UP).normalized()
				lathe(p, [Vector2(0.035, 0), Vector2(0.008, bl)], col, "wood", 5, Basis(xx, d, xx.cross(d)))

func crate(x: float, y: float, z: float, s: float, col: Color) -> void:
	b(x, y, z, s, s * 0.8, s, col, "wood", 0.01)
	b(x, y + s * 0.3, z, s * 0.16, s * 0.51, s * 1.012, col * 1.25, "wood", 0.003)

func painting(w: float, h: float, y: float) -> void:
	var c: Color = pick([BRASS, wood, DARK])
	b(0, y, 0.02, w + 0.1, h + 0.1, 0.035, c, "wood", 0.015)
	var k := g.randi() % 16
	quad(Vector3(-w / 2, y + 0.05, 0.0395), Vector3(w, 0, 0), Vector3(0, h, 0), Color.WHITE, "paint", Rect2((k % 4) * 0.25 + 0.002, (k / 4) * 0.25 + 0.002, 0.246, 0.246))

func window(w: float) -> void:
	var c := Color(0.13, 0.17, 0.23) * g.randf_range(0.5, 1.6)
	var hh := out.h - 1.35
	quad(Vector3(-w / 2, 0.9, 0.005), Vector3(w, 0, 0), Vector3(0, hh, 0), c, "sky")
	for s in [-1, 0, 1]:
		b(s * w / 2, 0.86, 0.03, 0.07 if s else 0.04, hh + 0.08, 0.06, WHITE * 0.8)
	for y in [0.86, 0.9 + hh * 0.6, 0.86 + hh]:
		b(0, y, 0.03, w + 0.05, 0.05, 0.06, WHITE * 0.8)
	b(0, 0.83, 0.07, w + 0.2, 0.04, 0.16, WHITE * 0.8)
	if g.randf() < 0.75:                      # шторы
		for s in [-1, 1]:
			for j in 5:
				b(s * (w / 2 + 0.16 - j * 0.085), 0.25, 0.1 + 0.025 * (j % 2), 0.09, out.h - 0.55, 0.05, cloth * (0.85 + 0.2 * (j % 2)), "fabric", 0.02)
		b(0, out.h - 0.3, 0.12, w + 0.6, 0.03, 0.03, BRASS, "plain")

func clock_wall(r: float, y: float) -> void:
	var up := Basis(Vector3.RIGHT, PI / 2)
	lathe(Vector3(0, y, 0), [Vector2(r, 0), Vector2(r, 0.05), Vector2(r * 0.88, 0.06), Vector2(r * 0.88, 0.035), Vector2(0, 0.035)], wood, "wood", 18, up)
	lathe(Vector3(0, y, 0.002), [Vector2(r * 0.88, 0.035), Vector2(0, 0.036)], WHITE, "plain", 18, up)
	for k in 2:
		var a := g.randf() * TAU
		var l := r * (0.5 if k else 0.75)
		bx(Vector3(sin(a) * l / 2, y + cos(a) * l / 2, 0.045), Vector3(0.018, l, 0.006), DARK, "plain", 0.001, Basis(Vector3.BACK, -a))

func grandfather() -> void:
	b(0, 0, 0.18, 0.5, 0.4, 0.34, wood)
	b(0, 0.4, 0.17, 0.38, 1.1, 0.26, wood * 0.9)
	b(0, 1.5, 0.18, 0.5, 0.5, 0.32, wood)
	b(0, 2.0, 0.18, 0.56, 0.07, 0.38, wood * 1.1)
	b(0, 0.55, 0.302, 0.24, 0.8, 0.01, DARK, "plain")
	b(0.03, 0.75, 0.312, 0.02, 0.5, 0.008, BRASS, "plain")
	ball(Vector3(0.03, 0.75, 0.32), 0.055, BRASS, "plain", 1.0)
	var keep := M
	M = M * at(0, 0, 0.34)
	clock_wall(0.2, 1.75)
	M = keep
	out.clock = M * Vector3(0, 1.4, 0.3)

func piano() -> void:
	var c := Color(0.05, 0.045, 0.05)
	b(0, 0, 0.22, 1.5, 1.2, 0.4, c, "plain")
	b(0, 0.62, 0.52, 1.5, 0.1, 0.34, c, "plain")
	for s in [-1, 1]:
		b(s * 0.7, 0, 0.6, 0.07, 0.62, 0.07, c, "plain")
	b(0, 0.72, 0.56, 1.36, 0.02, 0.2, WHITE, "plain", 0.003)
	for j in 24:
		if j % 7 != 2 and j % 7 != 6:
			b(-0.64 + j * 0.0555, 0.738, 0.52, 0.026, 0.014, 0.11, DARK, "plain", 0.002)
	cyl(0, 0, 1.05, 0.17, 0.48, DARK, "fabric")

func counter(w: float) -> void:
	var c := cloth.lerp(WHITE, 0.45)
	var n := maxi(1, int(round(w / 0.6)))
	var cw := w / n
	var sink := g.randi() % n
	var stove := (sink + 2) % n if n > 2 else -1
	b(0, 0.86, 0.31, w, 0.045, 0.64, Color(0.3, 0.29, 0.28), "plain")
	for j in n:
		var x := (j - (n - 1) * 0.5) * cw
		if j == stove:
			b(x, 0.02, 0.3, cw - 0.01, 0.84, 0.6, WHITE, "plain")
			b(x, 0.2, 0.605, cw - 0.1, 0.42, 0.012, DARK, "plain")
			b(x, 0.68, 0.63, cw - 0.12, 0.025, 0.025, STEEL, "plain")
			for e in 4:
				cyl(x + (0.13 if e & 1 else -0.13), 0.905, 0.3 + (0.13 if e & 2 else -0.13), 0.085, 0.012, DARK)
			if g.randf() < 0.6:
				lathe(Vector3(x - 0.13, 0.92, 0.17), [Vector2(0, 0), Vector2(0.11, 0), Vector2(0.115, 0.13), Vector2(0.1, 0.13), Vector2(0.1, 0.02), Vector2(0, 0.02)], pick([STEEL, Color("8c3b2e")]))
			continue
		b(x, 0.08, 0.29, cw - 0.004, 0.78, 0.56, c * 0.8)
		b(x, 0.12, 0.578, cw - 0.03, 0.7, 0.02, c)
		b(x, 0.76, 0.6, 0.14, 0.015, 0.02, STEEL, "plain")
		if j == sink:
			b(x, 0.875, 0.33, cw - 0.12, 0.035, 0.4, STEEL, "plain")
			b(x, 0.907, 0.33, cw - 0.18, 0.006, 0.34, STEEL * 0.35, "plain")
			cyl(x, 0.9, 0.08, 0.014, 0.25, STEEL, "plain", 6)
			b(x, 1.14, 0.15, 0.025, 0.02, 0.17, STEEL, "plain")
		elif g.randf() < 0.5:
			lathe(Vector3(x, 0.905, 0.25), [Vector2(0.04, 0), Vector2(0.11, 0.06), Vector2(0.1, 0.06), Vector2(0, 0.015)], vary(pick(PASTEL)))
	spot(w / 2 - 0.15, 0.91, 0.42)
	if out.h > 2.3 and g.randf() < 0.8:
		b(0, 1.45, 0.17, w, 0.62, 0.32, c * 0.8)
		for j in n:
			b((j - (n - 1) * 0.5) * cw, 1.47, 0.338, cw - 0.03, 0.58, 0.02, c)

func fridge() -> void:
	var c := WHITE if g.randf() < 0.6 else cloth.lerp(WHITE, 0.6)
	b(0, 0.03, 0.31, 0.62, 1.75, 0.6, c, "plain", 0.04)
	b(0, 1.2, 0.612, 0.6, 0.012, 0.02, DARK, "plain")
	b(-0.24, 1.28, 0.63, 0.03, 0.28, 0.03, STEEL, "plain")
	b(-0.24, 0.8, 0.63, 0.03, 0.34, 0.03, STEEL, "plain")

func toilet() -> void:
	b(0, 0.38, 0.1, 0.4, 0.36, 0.18, WHITE, "plain", 0.03)
	lathe(Vector3(0, 0, 0.42), [Vector2(0.12, 0), Vector2(0.11, 0.18), Vector2(0.2, 0.36), Vector2(0.21, 0.4), Vector2(0.14, 0.4), Vector2(0.08, 0.28), Vector2(0, 0.27)], WHITE, "plain", 14)
	b(0, 0.15, 0.24, 0.22, 0.24, 0.18, WHITE, "plain", 0.03)

func basin() -> void:
	cyl(0, 0, 0.24, 0.08, 0.76, WHITE)
	lathe(Vector3(0, 0.74, 0.26), [Vector2(0.09, 0), Vector2(0.26, 0.12), Vector2(0.24, 0.13), Vector2(0.1, 0.04), Vector2(0, 0.035)], WHITE, "plain", 16)
	b(0, 0.85, 0.06, 0.05, 0.13, 0.05, STEEL, "plain")
	b(0, 0.96, 0.13, 0.03, 0.025, 0.16, STEEL, "plain")
	b(0, 1.25, 0.015, 0.56, 0.72, 0.03, wood)
	b(0, 1.29, 0.033, 0.48, 0.64, 0.01, Color(0.45, 0.52, 0.55), "mirror", 0.001)

func tub(w: float) -> void:
	for s in [-1, 1]:
		b(s * (w / 2 - 0.04), 0.1, 0.38, 0.08, 0.48, 0.74, WHITE, "plain", 0.03)
		b(0, 0.1, 0.38 + s * 0.34, w, 0.48, 0.07, WHITE, "plain", 0.03)
	b(0, 0.1, 0.38, w - 0.08, 0.1, 0.68, WHITE, "plain")
	if g.randf() < 0.5:
		b(0, 0.4, 0.38, w - 0.12, 0.01, 0.62, pick([Color(0.12, 0.2, 0.2), Color(0.03, 0.03, 0.04), Color(0.2, 0.03, 0.03)]), "mirror", 0.001)
	cyl(w / 2 - 0.12, 0.58, 0.38, 0.015, 0.2, STEEL, "plain", 6)

func washer() -> void:
	b(0, 0.02, 0.3, 0.6, 0.85, 0.58, WHITE, "plain", 0.02)
	var up := Basis(Vector3.RIGHT, PI / 2)
	lathe(Vector3(0, 0.42, 0.585), [Vector2(0.2, 0), Vector2(0.2, 0.03), Vector2(0.15, 0.035), Vector2(0.14, 0.01), Vector2(0, 0.0)], STEEL * 0.5, "plain", 16, up)
	b(0, 0.76, 0.6, 0.5, 0.07, 0.01, STEEL, "plain")

func fireplace_mesh() -> void:
	var c := Color(0.5, 0.45, 0.42) if g.randf() < 0.5 else Color(0.5, 0.26, 0.2)
	for s in [-1, 1]:
		b(s * 0.62, 0, 0.2, 0.3, 1.1, 0.4, c, "stone", 0.02)
	b(0, 0.75, 0.2, 0.96, 0.36, 0.4, c, "stone", 0.02)
	b(0, 1.1, 0.22, 1.7, 0.08, 0.5, wood)
	b(0, 1.18, 0.15, 1.1, out.h - 1.18, 0.28, c * 0.95, "stone", 0.02)
	b(0, 0, 0.05, 0.94, 0.76, 0.08, Color(0.03, 0.025, 0.025), "plain")
	b(0, 0, 0.35, 1.4, 0.04, 0.7, c * 0.7, "stone")
	for j in 3:
		bx(Vector3(0, 0.1 + 0.05 * (j % 2), 0.2 + j * 0.04), Vector3(0.6, 0.08, 0.08), Color(0.12, 0.07, 0.05), "wood", 0.03, Basis(Vector3.UP, 0.4 * (j - 1)))
	if _lit():
		for j in 7:
			var hh := g.randf_range(0.15, 0.4)
			lathe(Vector3(g.randf_range(-0.25, 0.25), 0.1, g.randf_range(0.16, 0.3)), [Vector2(0.01, 0), Vector2(0.06, hh * 0.3), Vector2(0.0, hh)], Color(1.0, g.randf_range(0.25, 0.5), 0.05), "glow", 6)
	table_lamp(-0.6, 1.18, 0.3)

func _lit() -> bool:
	return out.lamp.mode != "off"

func column(h: float, r: float, col: Color) -> void:
	b(0, 0, 0, r * 2.8, 0.12, r * 2.8, col, "stone")
	b(0, h - 0.14, 0, r * 2.8, 0.14, r * 2.8, col, "stone")
	lathe(Vector3.ZERO, [Vector2(r * 1.25, 0.12), Vector2(r * 1.25, 0.2), Vector2(r, 0.26), Vector2(r * 0.88, h - 0.3), Vector2(r * 1.2, h - 0.2), Vector2(r * 1.2, h - 0.14)], col, "stone", 16)

func rug(w: float, d: float, round := false) -> void:
	if round:
		cyl(0, 0.0, 0, w / 2, 0.015, cloth2, "fabric", 24)
		cyl(0, 0.0, 0, w / 2 - 0.12, 0.018, cloth, "fabric", 24)
		return
	b(0, 0, 0, w, 0.014, d, cloth2, "fabric", 0.004)
	b(0, 0, 0, w - 0.2, 0.017, d - 0.2, cloth, "fabric", 0.002)
	b(0, 0, 0, w - 0.5, 0.02, d - 0.5, cloth2 * 1.2, "fabric", 0.002)
	b(0, 0, 0, w - 0.58, 0.023, d - 0.58, cloth * 0.85, "fabric", 0.002)

func mannequin() -> void:
	var c := Color(0.75, 0.66, 0.56)
	cyl(0, 0, 0, 0.17, 0.025, DARK)
	cyl(0, 0, 0, 0.015, 0.9, STEEL, "plain", 6)
	lathe(Vector3(0, 0.82, 0), [Vector2(0.0, 0), Vector2(0.15, 0.03), Vector2(0.17, 0.12), Vector2(0.12, 0.32), Vector2(0.18, 0.52), Vector2(0.17, 0.62), Vector2(0.05, 0.68), Vector2(0.045, 0.74)], c if g.randf() < 0.5 else cloth, "fabric", 12)
	if g.randf() < 0.7:
		ball(Vector3(0, 1.67, 0), 0.1, c, "plain", 1.3)

func mug_set(w: float, d: float, y: float) -> void:
	for j in 4:
		var p := Vector3((w / 2 - 0.25) * (1 if j & 1 else -1), y, (d / 2 - 0.18) * (1 if j & 2 else -1))
		lathe(p, [Vector2(0, 0.004), Vector2(0.07, 0.004), Vector2(0.115, 0.02), Vector2(0.11, 0.024), Vector2(0, 0.01)], WHITE, "plain", 12)

func set_table(w: float, d: float) -> void:   # стол со стульями, центр в M
	var keep := M
	M = M * at(0, 0, -d / 2)
	table(w, d, 0.75)
	M = keep
	mug_set(w, d, 0.752)
	lathe(Vector3(0, 0.75, 0), [Vector2(0.05, 0), Vector2(0.07, 0.1), Vector2(0.03, 0.18), Vector2(0.045, 0.24)], cloth2)
	leaves(Vector3(0, 0.96, 0), 0.25, 7, pick([Color("8a3b46"), Color("5b6b34"), Color("6a5a48")]))
	var n := maxi(1, int(w / 0.65))
	for j in n:
		var x := (j - (n - 1) * 0.5) * (w / n)
		chair_at(at(x, 0, -d / 2 - 0.12, g.randf_range(-0.15, 0.15)))
		chair_at(at(x, 0, d / 2 + 0.12, PI + g.randf_range(-0.15, 0.15)))

func fake_door() -> void:
	b(0, 0, 0.02, 1.08, 2.12, 0.05, wood * 0.75)
	b(0, 0, 0.045, 0.9, 2.02, 0.03, wood)
	for y in [0.2, 1.1]:
		b(0, y, 0.058, 0.62, 0.72, 0.02, wood * 1.15)
	ball(Vector3(0.37, 1.0, 0.1), 0.035, BRASS)

# ---------------------------------------------------------------- тёмный коробочный декор

func decor(pictures: int, wins: int) -> void:
	for j in wins:
		var w := g.randf_range(0.9, 1.5)
		if hung(w + 0.4): window(w)
	for j in pictures:
		var w := g.randf_range(0.35, 1.0)
		var h := w * g.randf_range(0.75, 1.3)
		if hung(w + 0.12):
			painting(w, minf(h, 1.0), clampf(1.55 - h / 2, 0.9, 1.5))

func corner_things() -> void:
	if g.randf() < 0.5 and wall(0.5, 0.5, true, true, -1, true): plant(g.randf_range(0.5, 1.2))
	if g.randf() < 0.45 and wall(0.42, 0.42, true, true, -1, true): floor_lamp()

# ---------------------------------------------------------------- сборка комнаты

func build(room: HouseGen.Room, world_seed: int, forced := "") -> Built:
	out = Built.new()
	out.room = room
	g.seed = hash([world_seed, "room", room.id])
	var area := room.rect.get_area()
	var ms := minf(room.rect.size.x, room.rect.size.y)
	var dist := Vector2(room.id.x, room.id.z).length() + absf(room.id.y)
	var odd := clampf(0.25 + dist * 0.07, 0.0, 1.6)     # чем дальше, тем страннее
	if room.stair:
		out.type = "stairs"
		out.title = "Лестница"
	elif ms < 2.7 and area > 11:
		out.type = "corridor"
		out.title = "Коридор"
	else:
		var keys := []
		var ws := PackedFloat32Array()
		for k in TYPES:
			var t = TYPES[k]
			if area >= t[1] and area <= t[2]:
				keys.append(k)
				ws.append(t[3] * (odd if t[4] else 1.0))
		out.type = keys[g.rand_weighted(ws)]
		out.title = TYPES[out.type][0]
	if forced and not room.stair:
		out.type = forced
		out.title = TYPES[forced][0] if TYPES.has(forced) else "Коридор"
	if room.id == Vector4i(0, 0, 0, 0) and not forced:
		out.type = "corridor"
		out.title = "Прихожая"
	out.h = 3.0 if room.stair or area > 60 else pick([2.45, 2.6, 2.75, 2.9, 3.0])
	R = room.rect.grow(-HouseGen.WT)
	wood = vary(pick(WOODS))
	wood2 = vary(pick(WOODS))
	cloth = vary(pick(CLOTH))
	cloth2 = vary(pick(CLOTH))
	_light(area)
	_shell()
	out.nwalls = out.solids.size()
	call("_r_" + out.type)
	return out

func _light(area: float) -> void:
	var l := {}
	var warm: Color = pick([Color(1, 0.72, 0.42), Color(1, 0.8, 0.55), Color(1, 0.62, 0.32), Color(0.95, 0.9, 0.78)])
	l.mode = ["on", "flicker", "off"][g.rand_weighted(PackedFloat32Array([0.68, 0.12, 0.2]))]
	match out.type:
		"red": warm = Color(1, 0.08, 0.05)
		"bath", "ward", "laundry", "white", "pool", "kitchen": warm = pick([Color(0.8, 0.95, 1.0), Color(0.85, 1.0, 0.88), Color(1, 0.95, 0.85)])
		"tvs", "cinema": warm = Color(0.4, 0.6, 1.0)
		"trees", "garden": warm = pick([Color(0.65, 1.0, 0.6), Color(0.5, 0.7, 1.0)])
	if out.type in ["white", "red", "tvs"]:
		l.mode = "on"
	l.color = warm
	l.range = clampf(room_diag() * 0.75, 4.0, 15.0)
	l.energy = clampf(1.1 + area * 0.018, 1.2, 4.0)
	var c := R.get_center()
	if out.room.stair:
		c = out.room.stair.pt(HouseGen.ST_L / 2, 3.0)
	l.pos = Vector3(c.x, out.h - 0.65, c.y)
	out.lamp = l

func room_diag() -> float:
	return R.size.length()

func _ceiling_lamp() -> void:
	var c: Vector3 = out.lamp.pos
	var gl := _glow()
	M = Transform3D(Basis(), Vector3(c.x, 0, c.z))
	var H := out.h
	var style := g.randi() % 4
	if out.type in ["ballroom", "dining", "library"] and H > 2.8: style = 4
	if out.type in ["bath", "ward", "laundry", "storage", "workshop", "white", "boxes", "pool"]: style = 5
	if out.type in ["trees", "tvs"]: return
	match style:
		0:
			cyl(0, H - 0.4, 0, 0.008, 0.4, DARK, "plain", 4)
			lathe(Vector3(0, H - 0.6, 0), [Vector2(0.24, 0), Vector2(0.05, 0.2)], cloth2, "leaf", 14)
			ball(Vector3(0, H - 0.54, 0), 0.055, gl, "glow")
		1:
			lathe(Vector3(0, H - 0.13, 0), [Vector2(0, 0), Vector2(0.14, 0.02), Vector2(0.2, 0.1), Vector2(0.2, 0.13)], gl, "glow", 16)
		2:
			cyl(0, H - 0.35, 0, 0.006, 0.35, DARK, "plain", 4)
			ball(Vector3(0, H - 0.4, 0), 0.05, gl, "glow")
		3:
			cyl(0, H - 0.3, 0, 0.012, 0.3, BRASS, "plain", 5)
			ball(Vector3(0, H - 0.42, 0), 0.15, gl, "glow")
		4:
			cyl(0, H - 0.5, 0, 0.02, 0.5, BRASS, "plain", 6)
			ball(Vector3(0, H - 0.52, 0), 0.07, BRASS)
			for j in 6:
				var a := TAU * j / 6
				var d := Vector3(cos(a), 0, sin(a))
				bx(Vector3(0, H - 0.5, 0) + d * 0.2, Vector3(0.4, 0.02, 0.02), BRASS, "plain", 0.005, Basis(Vector3.UP, -a))
				cyl(d.x * 0.4, H - 0.49, d.z * 0.4, 0.018, 0.09, WHITE, "plain", 6)
				ball(Vector3(0, H - 0.37, 0) + d * 0.4, 0.03, gl, "glow", 1.5)
		5:
			var lx := R.size.x > R.size.y
			b(0, H - 0.07, 0, 1.3 if lx else 0.18, 0.07, 0.18 if lx else 1.3, WHITE, "plain")
			b(0, H - 0.1, 0, 1.2 if lx else 0.06, 0.04, 0.06 if lx else 1.2, gl, "glow")

# Оформление: [стены, пол, потолок]
func _style() -> Array:
	match out.type:
		"bath", "laundry": return [pick(["tile", "mosaic", "tile"]), pick(["f_checker", "tile", "mosaic"]), "plaster", pick(PASTEL), pick([WHITE, Color("a9b8b4"), Color("8f9aa3")])]
		"pool": return [pick(["tile", "mosaic"]), "mosaic", "c_panels", pick([Color("b9dad6"), Color("cfdcc8"), Color("d9d2b8")]), Color("9fc4c4")]
		"kitchen": return [pick(["plaster", "tile", "w_stripes"]), pick(["f_checker", "tile", "f_boards"]), "plaster", pick(PASTEL + WALL_T), pick([WHITE, Color("c9a27a")])]
		"storage", "workshop", "boxes": return [pick(["concrete", "w_brick", "w_panel"]), pick(["concrete", "f_boards"]), pick(["concrete", "f_boards"]), pick([Color("a39a8c"), Color("8c6a58"), Color("9a8468")]), Color("8c8478")]
		"garden", "trees": return [pick(["w_brick", "plaster", "f_stone"]), pick(["f_stone", "carpet"]), pick(["c_panels", "f_boards"]), pick([Color("8c9a84"), Color("9c7a66"), Color("a8a894")]), pick([Color("6f7a5c"), Color("4f5f3c")])]
		"ballroom", "gallery": return [pick(["w_damask", "plaster", "w_diamond"]), pick(["f_checker", "f_parquet", "f_parquet"]), "c_panels", pick(WALL_T), pick([WHITE, Color("a8744a"), Color("c49a6c")])]
		"nursery": return [pick(["w_stripes", "w_floral"]), pick(["carpet", "f_boards"]), "plaster", pick(PASTEL), pick([Color("c4a888"), Color("a8b8c8")])]
		"red": return [pick(["w_damask", "plaster", "w_stripes"]), pick(["carpet", "f_checker"]), "plaster", Color("a82420"), Color("a03028")]
		"white": return ["plaster", "tile", "plaster", Color(1.1, 1.1, 1.1), Color(1.1, 1.1, 1.1)]
		"ward": return [pick(["tile", "plaster"]), "tile", "c_panels", Color("a8bfae"), Color("a4aca4")]
		"library", "study", "fireplace": return [pick(["w_panel", "w_damask", "w_stripes"]), pick(["f_parquet", "f_boards", "carpet"]), pick(["f_boards", "plaster", "c_panels"]), pick([Color("7a5238"), Color("5c6b55"), Color("7a3f36"), Color("4f5f70")]), pick([Color("8a5a38"), Color("6b4a34"), Color("9c7048")])]
		"cinema": return [pick(["w_diamond", "carpet"]), "carpet", "plaster", pick([Color("5c2a30"), Color("33405c")]), pick([Color("5a2028"), Color("30323c")])]
	return [pick(["w_stripes", "w_damask", "w_floral", "w_diamond", "plaster", "w_panel", "w_brick"]), pick(["f_parquet", "f_boards", "f_boards", "carpet", "f_checker"]), pick(["plaster", "plaster", "f_boards", "c_panels"]), pick(WALL_T), pick([Color("a8744a"), Color("8a5a38"), Color("c49a6c"), Color("9a8a78"), Color("6b4a34")])]

func _shell() -> void:
	var st := _style()
	var wm: String = st[0]
	var fm: String = st[1]
	var cm: String = st[2]
	var wc := vary(st[3], 0.1)
	var fc := vary(st[4], 0.1)
	var cc := Color(0.8, 0.77, 0.7) if cm != "f_boards" else wood
	if out.type == "red": cc = Color("7a2420")
	if fm == "f_checker" and g.randf() < 0.4:
		fc = pick([Color("c08a78"), Color("8fa88c"), Color("d0bc8c")])
	out.step = "soft" if fm == "carpet" else ("wood" if fm in ["f_parquet", "f_boards"] else "tile")
	var H := out.h
	# пол и потолок с проёмом под лестницу
	var hole := Rect2()
	var s := out.room.stair
	if s:
		hole = s.rect(HouseGen.ST_A0, 0, HouseGen.ST_A1, HouseGen.ST_B).intersection(R)
	M = Transform3D()
	for q in _minus(R, hole if out.room.down else Rect2()):
		plane(Vector3(R.position.x, 0, R.end.y), Vector3.RIGHT, Vector3.FORWARD, Rect2(q.position.x - R.position.x, R.end.y - q.end.y, q.size.x, q.size.y), R.size, fc, fm)
	for q in _minus(R, hole if out.room.up else Rect2()):
		plane(Vector3(R.position.x, H, R.position.y), Vector3.RIGHT, Vector3.BACK, Rect2(q.position - R.position, q.size), R.size, cc, cm)
	# стены
	var wains := wm in ["w_stripes", "w_damask", "w_floral", "w_diamond", "plaster"] and g.randf() < 0.45 and out.type != "white"
	var low := "w_panel" if g.randf() < 0.7 else "plaster"
	var trim := wood if g.randf() < 0.6 else WHITE * 0.85
	if out.type == "white": trim = WHITE
	var tiled := wm in ["tile", "mosaic", "concrete", "w_brick", "f_stone"]
	for sd in 4:
		var T := _side(sd)
		var L := _len(sd)
		M = T
		var ops := []
		for p in out.room.portals:
			var lp := HouseGen.local_p(p, out.room.id)
			var e := T.affine_inverse() * Vector3(lp.x, 0, lp.y)
			if absf(e.z) < 0.2 and absf(e.x) < L / 2:
				ops.append([e.x - p.w / 2, e.x + p.w / 2, p.h])
				hang[sd].append([e.x - p.w / 2 - 0.14, e.x + p.w / 2 + 0.14])
				var clear := 1.15 if p.door else 0.7
				occ.append(_rect(T, e.x - p.w / 2 - 0.12, 0, e.x + p.w / 2 + 0.12, clear))
				var w := T * Vector3(e.x, 0, 0.5)
				doors.append(Vector2(w.x, w.z))
		ops.sort_custom(func(a, b2): return a[0] < b2[0])
		var x := -L / 2
		ops.append([L / 2, L / 2, 0])
		for o in ops:
			_wallpiece(x, o[0], 0, H, L, wm, low, wc, trim, wains)
			if o[0] - x > 0.02:
				b((x + o[0]) / 2, 0, 0.012, o[0] - x, 0.09 if tiled else 0.13, 0.024, trim, "wood", 0.006)
				if wains:
					b((x + o[0]) / 2, 0.98, 0.014, o[0] - x, 0.05, 0.03, trim, "wood", 0.008)
				var sr := _rect(T, x, -HouseGen.WT, o[0], 0.0)
				out.solids.append(sr)
			if o[1] > o[0]:
				_wallpiece(o[0], o[1], o[2], H, L, wm, low, wc, trim, wains)
			x = o[1]
		if not tiled:
			b(0, H - 0.07, 0.025, L, 0.07, 0.05, trim, "wood", 0.02)
	if s:
		_stairs(s, H, wm, wc, trim, fm, fc)
	pre = "!"
	_ceiling_lamp()
	pre = ""

func _wallpiece(x0: float, x1: float, y0: float, y1: float, L: float, wm: String, low: String, wc: Color, trim: Color, wains: bool) -> void:
	var full := Vector2(L, out.h)
	var o := Vector3(-L / 2, 0, 0)
	if wains and y0 < 1.0:
		plane(o, Vector3.RIGHT, Vector3.UP, Rect2(x0 + L / 2, y0, x1 - x0, 1.0 - y0), full, trim, low)
		y0 = 1.0
	plane(o, Vector3.RIGHT, Vector3.UP, Rect2(x0 + L / 2, y0, x1 - x0, y1 - y0), full, wc, wm)

static func _minus(a: Rect2, h: Rect2) -> Array[Rect2]:
	if h.size == Vector2.ZERO:
		return [a]
	return [
		Rect2(a.position.x, a.position.y, h.position.x - a.position.x, a.size.y),
		Rect2(h.end.x, a.position.y, a.end.x - h.end.x, a.size.y),
		Rect2(h.position.x, a.position.y, h.size.x, h.position.y - a.position.y),
		Rect2(h.position.x, h.end.y, h.size.x, a.end.y - h.end.y)]

func _stairs(s: HouseGen.Stair, H: float, wm: String, wc: Color, trim: Color, fm: String, fc: Color) -> void:
	var A0 := HouseGen.ST_A0
	var A1 := HouseGen.ST_A1
	var W := HouseGen.ST_B
	var FH := HouseGen.FH
	# местная система: x - вдоль лестницы (a), z - поперёк (b); может быть зеркальной, поэтому считаем точки через pt
	var box := func(a: float, y: float, bb: float, sa: float, sy: float, sb: float, col: Color, k := "wood", bev := 0.012):
		var p := s.pt(a, bb)
		b(p.x, y, p.y, sa if s.along_x else sb, sy, sb if s.along_x else sa, col, k, bev)
	M = Transform3D()
	if out.room.up:
		var n := 16
		var run := (A1 - A0) / n
		for j in n:
			var top := (j + 1) * FH / n
			var a := A0 + (j + 0.5) * run
			var hh := 0.34 if out.room.down else top - 0.02
			hh = minf(hh, top)
			box.call(a, top - hh, W / 2 + 0.04, run, hh - 0.04, W - 0.1, trim, "wood", 0.002)
			box.call(a - 0.015, top - 0.04, W / 2 + 0.04, run + 0.05, 0.04, W - 0.06, wood)
			box.call(a - 0.015, top - 0.002, W / 2 + 0.04, run + 0.03, 0.012, W - 0.6, cloth, "fabric", 0.004)
			box.call(a, top, W - 0.03, 0.035, 0.85, 0.035, trim)
		# перила
		var p0 := s.pt(A0, W - 0.03)
		var p1 := s.pt(A1, W - 0.03)
		var v0 := Vector3(p0.x, 0.98, p0.y)
		var v1 := Vector3(p1.x, FH + 0.98, p1.y)
		var d := (v1 - v0)
		var up := d.cross(Vector3.UP).cross(d).normalized()
		bx((v0 + v1) / 2, Vector3(0.07, 0.05, d.length()), wood, "wood", 0.02, Basis(up.cross(d.normalized()), up, d.normalized()))
		# стенки проёма в потолке
		var hr := s.rect(A0, 0, A1, W).intersection(R)
		var full := Vector2(5, 3)
		var y := Rect2(0, 0, hr.size.x, FH - H)
		plane(Vector3(hr.position.x, H, hr.position.y), Vector3.RIGHT, Vector3.UP, y, full, wc, wm)
		plane(Vector3(hr.end.x, H, hr.end.y), Vector3.LEFT, Vector3.UP, y, full, wc, wm)
		y.size.x = hr.size.y
		plane(Vector3(hr.position.x, H, hr.end.y), Vector3.FORWARD, Vector3.UP, y, full, wc, wm)
		plane(Vector3(hr.end.x, H, hr.position.y), Vector3.BACK, Vector3.UP, y, full, wc, wm)
	if out.room.down:                        # ограждение дыры в полу
		for j in 14:
			box.call(A0 + 0.05 + j * (A1 - A0 - 0.1) / 13, 0, W + 0.04, 0.03, 0.92, 0.03, trim)
		box.call((A0 + A1) / 2, 0.92, W + 0.04, A1 - A0 + 0.05, 0.05, 0.08, wood)
		if not out.room.up:
			for j in 5:
				box.call(A0, 0, 0.15 + j * 0.32, 0.03, 0.92, 0.03, trim)
			box.call(A0, 0.92, W / 2 + 0.06, 0.08, 0.05, W, wood)
	out.solids.append(s.rect(A0, W, A1, W + 0.08))
	occ.append(s.rect(0, 0, HouseGen.ST_L, W + 1.0))
	for sd in 4:                             # на глухой стене ничего не вешаем
		var c := _side(sd).origin
		if s.ab(Vector2(c.x, c.z)).y < 0.3:
			hang[sd].append([-99, 99])

# ---------------------------------------------------------------- типы комнат

func _r_stairs() -> void:
	decor(3, 1)
	corner_things()

func _r_corridor() -> void:
	M = at(R.get_center().x, 0, R.get_center().y, 0.0 if R.size.x > R.size.y else PI / 2)
	if g.randf() < 0.6: rug(maxf(R.size.x, R.size.y) - 0.6, minf(R.size.x, R.size.y) - 0.9)
	var L := maxf(R.size.x, R.size.y)
	for j in int(L / 4) + 1:
		if g.randf() < 0.4 and wall(g.randf_range(0.7, 1.0), 0.36, true):
			table(0.8, 0.32, 0.8)
			if g.randf() < 0.6: table_lamp(-0.2, 0.8, 0.16)
		elif g.randf() < 0.3 and wall(0.45, 0.5): chair_at(at(0, 0, 0.26))
		elif g.randf() < 0.3 and wall(0.45, 0.45): plant(g.randf_range(0.4, 0.9), 0.22)
	decor(int(L / 1.8), g.randi() % 2)

func _r_living() -> void:
	if mid(minf(R.size.x - 1, 3.0), minf(R.size.y - 1, 2.2), true, false):
		rug(minf(R.size.x - 1, 3.0), minf(R.size.y - 1, 2.2))
		occ.pop_back()
	if wall(g.randf_range(1.6, 2.3), 1.9):
		var keep := M
		sofa(1.6)
		M = keep * at(0, 0, 1.3)
		if not flipped:
			table(0.9, 0.5, 0.4)
	if wall(1.3, 0.45):
		dresser(1.2, 0.48)
		tv(0.22, g.randf_range(0.7, 1.1), g.randf() < 0.4)
	if wall(1.0, 0.95): sofa(0.95)
	if g.randf() < 0.7 and wall(1.1, 0.32, true): shelf(1.0, minf(2.1, out.h - 0.2))
	if g.randf() < 0.3 and wall(0.56, 0.4, true): grandfather()
	corner_things()
	decor(3, 1)

func _r_bedroom() -> void:
	var w: float = 1.6 if R.get_area() > 14 and g.randf() < 0.7 else 0.95
	if wall(w + 0.1, 2.1, false): bed(w)
	for j in 2:
		if wall(0.5, 0.46):
			dresser(0.46, 0.5)
			table_lamp(-0.08, 0.53, 0.2)
	if wall(1.25, 0.64, true): wardrobe(1.2, minf(2.1, out.h - 0.15))
	if g.randf() < 0.6 and wall(1.05, 0.48): dresser(1.0, 0.8)
	if g.randf() < 0.5 and mid(1.5, 1.5, true, false): rug(1.5, 1.5, true)
	corner_things()
	decor(2, 1)

func _r_kitchen() -> void:
	var s := 0 if R.size.x > R.size.y else 1
	for k in [_len(s) - 0.05, 3.0, 2.4, 1.8, 1.2]:
		if k <= 4.8 and wall(k, 0.68, true, true, s + (g.randi() % 2) * 2):
			counter(k)
			break
	if wall(0.66, 0.66, true): fridge()
	if wall(1.8, 0.68, true): counter(1.8)
	if R.get_area() > 11 and mid(1.3, 1.6, true): set_table(1.2, 0.7)
	decor(1, 1)
	if hung(0.4): clock_wall(0.16, 1.8)

func _r_bath() -> void:
	if wall(1.6, 0.76): tub(1.55)
	if wall(0.62, 0.6, true): basin()
	if wall(0.46, 0.75): toilet()
	if R.get_area() > 9 and wall(0.62, 0.6, true): basin()
	if g.randf() < 0.6 and wall(0.62, 0.62): washer()
	if g.randf() < 0.6 and mid(0.9, 0.6, false, false): rug(0.9, 0.6, false)
	if g.randf() < 0.3: decor(0, 1)

func _r_dining() -> void:
	var along := maxf(R.size.x, R.size.y)
	for w in [clampf(along - 2.4, 1.4, 5.0), 1.8, 1.3]:
		if mid(w + 0.1, 1.9, true):
			set_table(w, 0.95)
			break
	if wall(1.4, 0.48): dresser(1.3, 0.9)
	if g.randf() < 0.5 and wall(1.25, 0.64, true): wardrobe(1.2, 2.0)
	if g.randf() < 0.4 and wall(0.56, 0.4, true): grandfather()
	corner_things()
	decor(4, 1)

func _r_library() -> void:
	var hh := minf(out.h - 0.12, 2.6)
	for j in int((R.size.x + R.size.y) * 1.1):
		if out.surf.has("fabric") and out.surf["fabric"].v.size() > 16000: break
		if wall(1.02, 0.32, true): shelf(1.0, hh, 0.95)
	if R.get_area() > 40:
		for j in 3:
			if mid(2.0, 0.66, false, true, 0.7):
				shelf(1.9, 1.8)
				M = M * at(0, 0, 0, PI)
				shelf(1.9, 1.8)
	if mid(1.2, 1.5, true): set_table(1.0, 0.7)
	if wall(1.0, 0.95): sofa(0.95)
	corner_things()
	decor(1, 0)

func _desk() -> void:
	table(1.35, 0.65, 0.76)
	b(0.45, 0.1, 0.33, 0.38, 0.6, 0.55, wood * 0.9)
	table_lamp(-0.5, 0.76, 0.2)
	b(0.15, 0.76, 0.35, 0.21, 0.02 + g.randf() * 0.1, 0.29, WHITE, "fabric", 0.002)
	chair_at(at(-0.1, 0, 0.85, PI + g.randf_range(-0.5, 0.5)))

func _r_study() -> void:
	if wall(1.4, 1.15): _desk()
	for j in 3:
		if wall(1.0, 0.32, true): shelf(0.98, minf(2.2, out.h - 0.15))
	if g.randf() < 0.6 and wall(1.0, 0.95): sofa(0.95)
	if g.randf() < 0.5 and mid(1.8, 1.4, true, false): rug(1.8, 1.4)
	if g.randf() < 0.5 and wall(0.56, 0.4, true): grandfather()
	corner_things()
	decor(3, 1)

func _r_nursery() -> void:
	if mid(1.8, 1.8, true, false):
		rug(1.8, 1.8, true)
		for j in 9:
			var s := g.randf_range(0.07, 0.13)
			bx(Vector3(g.randf_range(-0.7, 0.7), s / 2 + 0.02, g.randf_range(-0.7, 0.7)), Vector3.ONE * s, vary(pick([Color("b8433a"), Color("3f74a8"), Color("d2a63c"), Color("4f8f5a")])), "plain", 0.01, Basis(Vector3.UP, g.randf() * 3))
		if g.randf() < 0.7: ball(Vector3(g.randf_range(-0.5, 0.5), 0.15, 0.4), 0.13, Color("b8433a"))
	if wall(1.3, 0.72):
		b(0, 0.25, 0.36, 1.2, 0.16, 0.62, WHITE, "fabric", 0.03)
		b(0, 0.4, 0.42, 0.8, 0.06, 0.6, cloth, "fabric", 0.02)
		for sx in [-1, 1]: b(sx * 0.62, 0, 0.36, 0.04, 0.95, 0.68, wood)
		for j in 11:
			for z in [0.04, 0.68]: b(-0.55 + j * 0.11, 0.25, z, 0.02, 0.62, 0.02, wood, "wood", 0.004)
		for z in [0.04, 0.68]: b(0, 0.86, z, 1.24, 0.04, 0.035, wood)
	if wall(0.5, 0.95):            # лошадка-качалка
		b(0, 0.42, 0.48, 0.18, 0.2, 0.55, wood, "wood", 0.06)
		bx(Vector3(0, 0.72, 0.75), Vector3(0.12, 0.42, 0.16), wood, "wood", 0.04, Basis(Vector3.RIGHT, 0.4))
		bx(Vector3(0, 0.9, 0.87), Vector3(0.12, 0.14, 0.26), wood, "wood", 0.04, Basis(Vector3.RIGHT, 0.5))
		for sx in [-1, 1]:
			for z in [0.28, 0.68]: b(sx * 0.1, 0.06, z, 0.04, 0.38, 0.05, wood)
			b(sx * 0.12, 0.02, 0.48, 0.04, 0.05, 0.9, cloth2)
	if wall(1.0, 2.1): bed(0.85)
	if wall(1.05, 0.48): dresser(1.0, 0.7)
	if wall(1.0, 0.32, true): shelf(0.98, 1.3, 0.6)
	decor(3, 1)

func _r_storage() -> void:
	for j in 4:
		if wall(1.1, 0.42, true):
			for sx in [-1, 1]:
				for z in [0.03, 0.37]: b(sx * 0.52, 0, z, 0.035, 1.9, 0.035, STEEL, "plain")
			for k in 4:
				b(0, 0.1 + k * 0.56, 0.2, 1.08, 0.025, 0.38, STEEL * 0.8, "plain")
				for e in 3:
					if g.randf() < 0.65:
						var x := (e - 1) * 0.34
						if g.randf() < 0.5: crate(x, 0.125 + k * 0.56, 0.2, g.randf_range(0.2, 0.3), Color("9c7a52"))
						else: cyl(x, 0.125 + k * 0.56, 0.2, g.randf_range(0.05, 0.1), g.randf_range(0.12, 0.28), vary(pick(CLOTH)))
	for j in 3:
		if wall(0.65, 0.65): _pile()

func _pile() -> void:
	var y := 0.0
	for j in g.randi_range(1, 3):
		var s := 0.6 - j * 0.1
		crate(g.randf_range(-0.03, 0.03), y, 0.32, s, vary(Color("9c7a52"), 0.2))
		y += s * 0.8

func _r_laundry() -> void:
	for j in 4:
		if wall(0.62, 0.62): washer()
	if wall(1.3, 0.62):
		table(1.25, 0.6, 0.8)
		for j in 4: b(-0.4 + j * 0.27, 0.8, 0.3, 0.24, 0.05 + g.randf() * 0.2, 0.3, vary(pick(CLOTH)), "fabric", 0.03)
	if wall(0.62, 0.6, true): basin()
	for j in 2:
		M = at(R.get_center().x, out.h - 0.5, R.position.y + R.size.y * (0.3 + 0.4 * j))
		b(0, 0, 0, R.size.x, 0.01, 0.01, WHITE, "plain")
		for e in int(R.size.x / 0.8):
			if g.randf() < 0.65: b(-R.size.x / 2 + 0.5 + e * 0.8, -0.62, 0, 0.55, 0.63, 0.02, vary(pick(CLOTH + PASTEL)), "fabric", 0.008)

func _r_music() -> void:
	if wall(1.6, 1.25, true): piano()
	if mid(2.4, 2.0, true, false):
		rug(2.4, 2.0)
		occ.pop_back()
	for j in 5:
		if mid(0.5, 0.5, false, true, 0.15):
			chair_at(at(0, 0, 0))
			if g.randf() < 0.6:
				cyl(0, 0, 0.55, 0.012, 1.0, DARK, "plain", 5)
				bx(Vector3(0, 1.1, 0.55), Vector3(0.42, 0.3, 0.012), DARK, "plain", 0.003, Basis(Vector3.RIGHT, 0.4))
	if wall(0.5, 0.45):              # виолончель
		ball(Vector3(0, 0.42, 0.25), 0.22, Color("7b3f1e"), "wood", 1.0)
		ball(Vector3(0, 0.76, 0.22), 0.17, Color("7b3f1e"), "wood", 1.0)
		b(0, 0.8, 0.2, 0.045, 0.75, 0.04, DARK)
	if wall(0.56, 0.4, true): grandfather()
	corner_things()
	decor(3, 1)

func _r_garden() -> void:
	for j in int(R.get_area() / 2.5):
		if j > 26: break
		if wall(0.6, 0.6, false): plant(g.randf_range(0.7, 1.9), 0.3)
	for j in int(R.get_area() / 14):
		if mid(1.4, 0.9, false, true, 0.6):
			b(0, 0, 0, 1.4, 0.45, 0.9, Color(0.45, 0.4, 0.36), "stone", 0.03)
			b(0, 0.4, 0, 1.24, 0.07, 0.74, Color(0.12, 0.08, 0.05), "fabric")
			for e in 5: leaves(Vector3(-0.5 + e * 0.25, 0.46, g.randf_range(-0.2, 0.2)), g.randf_range(0.4, 1.3), 8, pick([Color("3d6b35"), Color("2e5a3f"), Color("5d7a34"), Color("7a3f4c")]))
	if mid(1.3, 0.5):
		b(0, 0.4, 0, 1.25, 0.05, 0.42, wood)
		for sx in [-1, 1]: b(sx * 0.5, 0, 0, 0.06, 0.4, 0.38, DARK, "plain")
	decor(0, 3)

func _r_gallery() -> void:
	for sd in 4:
		for j in int(_len(sd) / 1.6):
			var w := g.randf_range(0.5, 1.4)
			if hung(w + 0.25, sd): painting(w, w * g.randf_range(0.7, 1.1) if w < 1 else 1.0, 1.0)
	for j in int(R.get_area() / 16):
		if j > 7: break
		if mid(0.55, 0.55, false, true, 0.8):
			b(0, 0, 0, 0.5, 0.95, 0.5, WHITE, "stone", 0.02)
			match g.randi() % 4:
				0: lathe(Vector3(0, 0.95, 0), [Vector2(0.08, 0), Vector2(0.17, 0.2), Vector2(0.06, 0.42), Vector2(0.1, 0.5)], cloth2)
				1: ball(Vector3(0, 1.15, 0), 0.2, BRASS)
				2:
					ball(Vector3(0, 1.3, 0), 0.12, WHITE, "stone", 1.3)
					lathe(Vector3(0, 0.95, 0), [Vector2(0.17, 0), Vector2(0.19, 0.12), Vector2(0.05, 0.2), Vector2(0.05, 0.28)], WHITE, "stone")
				3:
					for e in 5: bx(Vector3(0, 1.0 + e * 0.1, 0), Vector3(0.28, 0.08, 0.28) * (1 - e * 0.12), cloth, "plain", 0.01, Basis(Vector3.UP, e * 0.35))
	if mid(1.5, 0.5, true): b(0, 0, 0, 1.5, 0.42, 0.5, cloth, "fabric", 0.05)

func _columns(r: float, col: Color, step_m: float) -> void:
	var nx := maxi(2, int(R.size.x / step_m))
	var ny := maxi(2, int(R.size.y / step_m))
	for i in nx:
		for j in ny:
			var p := R.position + Vector2((i + 0.5) * R.size.x / nx, (j + 0.5) * R.size.y / ny)
			if _put(Rect2(p - Vector2.ONE * r * 1.4, Vector2.ONE * r * 2.8), true):
				M = at(p.x, 0, p.y)
				column(out.h, r, col)

func _r_ballroom() -> void:
	_columns(0.24, pick([WHITE, Color("b8a890"), Color("8c9a94")]), 4.0)
	for j in 14:
		if wall(0.5, 0.5): chair_at(at(0, 0, 0.27))
	if wall(1.6, 1.25, true): piano()
	for j in 3: corner_things()
	decor(6, 4)

func _r_cafe() -> void:
	for j in int(R.get_area() / 7):
		if j > 9: break
		if mid(0.8, 1.9, false, true, 0.3):
			lathe(Vector3.ZERO, [Vector2(0.24, 0), Vector2(0.22, 0.03), Vector2(0.04, 0.06), Vector2(0.04, 0.7), Vector2(0.4, 0.72), Vector2(0.4, 0.75), Vector2(0, 0.75)], wood, "wood", 16)
			table_lamp(0, 0.75, 0)
			spot(0.2, 0.755, 0.1)
			chair_at(at(0, 0, -0.65))
			chair_at(at(0, 0, 0.65, PI))
	if wall(2.4, 0.68, true): counter(2.4)
	corner_things()
	decor(4, 2)

func _r_fireplace() -> void:
	if wall(1.75, 0.75, true):
		fireplace_mesh()
		if _lit() and not flipped:
			out.lamp.pos = M * Vector3(0, 0.9, 1.0)
			out.lamp.color = Color(1, 0.5, 0.2)
			out.lamp.mode = "fire"
	for j in 3:
		if mid(1.0, 0.95, false, true, 0.3):
			M = M * at(0, 0, -0.47)
			sofa(0.95)
	if mid(2.2, 1.6, true, false): rug(2.2, 1.6)
	if wall(1.0, 0.32, true): shelf(0.98, minf(2.2, out.h - 0.15))
	if wall(0.56, 0.4, true): grandfather()
	decor(3, 1)

func _r_cinema() -> void:
	var s := 0 if R.size.x < R.size.y else 1
	if hung(minf(_len(s) - 1.6, 3.2), s) or hung(1.8):
		var w := 1.7 if _busy(s, 9, 9) else minf(_len(s) - 1.8, 3.0)
		b(0, 0.7, 0.02, w + 0.1, 1.65, 0.04, DARK, "plain")
		quad(Vector3(-w / 2, 0.75, 0.045), Vector3(w, 0, 0), Vector3(0, 1.55, 0), Color(0.45, 0.5, 0.55), "screen")
	var T := _side(s)
	for r in int((_len(1 - s) - 2.4) / 1.3):
		for q in [-1, 1]:
			var L := _len(s)
			var n := int((L / 2 - 1.1) / 0.62)
			if n < 1: continue
			var w := n * 0.62
			M = T * at(q * (0.55 + w / 2), 0, 2.4 + r * 1.3)
			if _put(_rect(M, -w / 2, -0.35, w / 2, 0.35), true):
				for e in n:
					var x := (e - (n - 1) * 0.5) * 0.62
					b(x, 0.2, 0, 0.5, 0.24, 0.55, cloth, "fabric", 0.05)
					b(x, 0.35, 0.28, 0.5, 0.65, 0.13, cloth, "fabric", 0.05)
					b(x + 0.29, 0, 0, 0.07, 0.62, 0.5, DARK)
	decor(3, 0)

func _r_workshop() -> void:
	for j in 2:
		if wall(1.9, 0.7, true):
			table(1.8, 0.66, 0.88)
			b(0, 1.2, 0.02, 1.7, 0.9, 0.03, Color("8c6d4a"))
			for e in 9:
				var x := -0.72 + e * 0.18
				b(x, 1.35 + g.randf() * 0.2, 0.05, 0.03, g.randf_range(0.2, 0.4), 0.025, pick([wood, STEEL, Color("a83a2c")]), "plain")
				if g.randf() < 0.5: b(x, 1.72, 0.05, 0.12, 0.06, 0.03, STEEL, "plain")
			crate(0.6, 0.88, 0.35, 0.3, Color("9c7a52"))
	for j in 3:
		if wall(0.65, 0.65): _pile()
	if mid(1.6, 0.8, true): table(1.5, 0.75, 0.85, -0.37)
	if wall(1.0, 0.32, true): shelf(0.98, 1.8, 0.3)
	decor(0, 1)

func _r_empty() -> void:
	if g.randf() < 0.5 and mid(0.5, 0.5, true): chair_at(at(0, 0, 0))
	if g.randf() < 0.5: decor(1, 0)

func _r_pool() -> void:
	var m := minf(R.size.x, R.size.y) * 0.24
	var r := Rect2(R.position + Vector2(m, m) * 1.0, R.size - Vector2(m, m) * 2)
	if _put(r, true):
		M = at(r.get_center().x, 0, r.get_center().y)
		var c := Color("d8dcd4")
		for s in [-1, 1]:
			b(s * (r.size.x / 2 - 0.15), 0, 0, 0.3, 0.42, r.size.y, c, "stone", 0.03)
			b(0, 0, s * (r.size.y / 2 - 0.15), r.size.x, 0.42, 0.3, c, "stone", 0.03)
		b(0, 0, 0, r.size.x - 0.4, 0.32, r.size.y - 0.4, pick([Color(0.05, 0.3, 0.33), Color(0.08, 0.36, 0.3), Color(0.02, 0.05, 0.07)]), "mirror", 0.001)
	if R.get_area() > 80: _columns(0.2, Color("c8d0c8"), 4.0)
	for j in 3:
		if wall(1.5, 0.45): b(0, 0, 0.22, 1.5, 0.42, 0.4, Color("b8c4bc"), "stone", 0.03)
	if g.randf() < 0.5: decor(0, 3)

func _r_ward() -> void:
	wood = WHITE * 0.8
	cloth = Color("7f9a90")
	for j in 10:
		if wall(0.95, 2.1, false):
			bed(0.85)
			cyl(0.42, 0, 0.3, 0.012, 1.7, STEEL, "plain", 5)
	for j in 2:
		if wall(0.5, 0.46): dresser(0.46, 0.6)
	decor(0, 2)

func _r_beds() -> void:
	for j in 16:
		if wall(1.0, 2.1, false): bed(0.85)
	for j in 6:
		if wall(0.5, 0.46): dresser(0.46, 0.5)
	decor(2, 2)

func _r_upside() -> void:
	flipped = true
	call(pick(["_r_living", "_r_bedroom", "_r_dining", "_r_study"]))
	flipped = false

func _r_clocks() -> void:
	for sd in 4:
		for j in int(_len(sd) * 2.2):
			var r := g.randf_range(0.09, 0.26)
			if hung(r * 2, sd):
				clock_wall(r, g.randf_range(1.2, 1.9))
				if g.randf() < 0.6: clock_wall(g.randf_range(0.08, 0.13), 0.7)
	for j in 4:
		if wall(0.56, 0.42, false): grandfather()
	out.clock = Vector3(R.get_center().x, 1.5, R.get_center().y)
	if mid(0.5, 0.5, true): chair_at(at(0, 0, 0))

func _r_chairs() -> void:
	for j in int(minf(R.get_area() * 0.6, 40)):
		if mid(0.5, 0.5, false, true, 0.02): chair_at(at(0, 0, 0))
	if g.randf() < 0.6 and mid(1.4, 1.4, true):
		for j in 12:
			var y := 0.0 if j < 4 else (0.75 if j < 9 else 1.4)
			var rr := 0.45 if y == 0 else 0.25
			var a := j * 2.4
			chair_at(Transform3D(Basis.from_euler(Vector3(g.randf_range(-1, 1) * y, a, g.randf_range(-1.2, 1.2) * y)), Vector3(cos(a) * rr, y, sin(a) * rr)))

func _r_tvs() -> void:
	for j in 9:
		if wall(0.85, 0.5, true):
			var y := 0.0
			for k in g.randi_range(1, 4):
				var w := g.randf_range(0.5, 0.8)
				if y + w * 0.75 > out.h - 0.1: break
				b(0, y, 0.25, w, w * 0.75, 0.46, pick([DARK, wood, WHITE * 0.6]), "plain", 0.03)
				quad(Vector3(-w / 2 + 0.05, y + 0.06, 0.483), Vector3(w - 0.16, 0, 0), Vector3(0, w * 0.75 - 0.12, 0), Color(0.45, 0.55, 0.6) * g.randf_range(0.6, 1.2), "screen")
				y += w * 0.75
	if mid(1.0, 0.95, true):
		M = M * at(0, 0, -0.47)
		sofa(0.95)

func _r_red() -> void:
	cloth = Color("8a1c1c")
	cloth2 = Color("3a0c0c")
	wood = Color("2a1210")
	if mid(0.5, 0.5, true): chair_at(at(0, 0, 0))
	if g.randf() < 0.5 and wall(1.7, 0.95): sofa(1.6)
	for sd in 4:                         # шторы по стенам
		if hung(minf(_len(sd) * 0.5, 2.5), sd):
			var n := int(minf(_len(sd) * 0.5, 2.5) / 0.1)
			for j in n: b((j - (n - 1) * 0.5) * 0.1, 0.02, 0.07 + 0.03 * (j % 2), 0.11, out.h - 0.1, 0.06, cloth * (0.8 + 0.3 * (j % 2)), "fabric", 0.025)
	decor(2, 0)

func _r_trees() -> void:
	for j in int(minf(R.get_area() * 0.16, 26)):
		if mid(0.42, 0.42, false, true, 0.5): tree(out.h)
	for j in int(minf(R.get_area() * 0.35, 40)):
		M = at(g.randf_range(R.position.x + 0.3, R.end.x - 0.3), 0, g.randf_range(R.position.y + 0.3, R.end.y - 0.3))
		leaves(Vector3.ZERO, g.randf_range(0.2, 0.5), 6, Color("44602f"))
	if g.randf() < 0.5 and mid(1.3, 0.5): b(0, 0.4, 0, 1.25, 0.05, 0.42, wood)

func _r_boxes() -> void:
	for j in int(minf(R.get_area() * 0.3, 40)):
		if mid(0.7, 0.7, false, true, 0.05):
			M = M * at(0, 0, -0.32)
			_pile()
	for j in 3:
		if wall(1.25, 0.64, true): wardrobe(1.2, 2.0)
	if mid(1.7, 1.0): sofa(1.6)

func _r_mannequins() -> void:
	for j in int(minf(R.get_area() * 0.35, 16)):
		if mid(0.45, 0.45, false, true, 0.25):
			M = M * at(0, 0, 0, g.randf() * TAU)
			mannequin()
	if wall(1.25, 0.64, true): wardrobe(1.2, 2.0)
	for j in 2:
		if hung(0.9):
			b(0, 0.15, 0.02, 0.85, 1.9, 0.04, BRASS)
			b(0, 0.2, 0.04, 0.75, 1.8, 0.012, Color(0.45, 0.52, 0.55), "mirror", 0.001)

func _r_doors() -> void:
	for sd in 4:
		for j in int(_len(sd) * 1.6):
			if hung(1.1, sd):
				wood = vary(pick(WOODS))
				fake_door()

func _r_white() -> void:
	if g.randf() < 0.6 and mid(0.5, 0.5, true): chair_at(at(0, 0, 0), WHITE, WHITE)
