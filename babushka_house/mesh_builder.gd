class_name MeshBuilder
extends RefCounted
# Собирает много деталей в один меш (по поверхности на материал).
# Попутно копит коллизии и «непрозрачные» коробки для запекания света.

class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

# сколько метров занимает один тайл фактуры (вдоль волокон, поперёк)
const TILE := {
	"log": Vector2(2.0, 0.85), "logwarm": Vector2(2.0, 0.85), "wood": Vector2(1.6, 0.8), "floor": Vector2(1.5, 1.25),
	"plank": Vector2(1.6, 0.95), "ceil": Vector2(1.6, 1.0), "furn": Vector2(1.1, 0.8), "plaster": Vector2(1.7, 1.7),
	"wallpaper": Vector2(1.06, 1.06), "wallpaper2": Vector2(1.06, 1.06), "slate": Vector2(1.8, 1.8),
	"brick": Vector2(1.04, 1.05), "cloth": Vector2(0.4, 0.4), "metal": Vector2(0.6, 0.6), "enamel": Vector2(0.5, 0.5),
	"bark": Vector2(0.9, 0.9), "birch": Vector2(0.7, 0.7), "paint": Vector2(1.1, 0.8), "soot": Vector2(1.0, 1.0),
}

var bufs := {}
var no_bev := false          # дальние дома: без фасок, вчетверо меньше треугольников
var solids: Array = []      # [Transform3D, size]
var rng := RandomNumberGenerator.new()

func _init(s := 1) -> void:
	rng.seed = s

func buf(m: String) -> Buf:
	if not bufs.has(m):
		bufs[m] = Buf.new()
	return bufs[m]

func vert(b: Buf, p: Vector3, nrm: Vector3, tan: Vector3, vdir: Vector3, uv: Vector2, c: Color) -> int:
	b.v.append(p); b.n.append(nrm)
	b.t.append(tan.x); b.t.append(tan.y); b.t.append(tan.z)
	b.t.append(1.0 if nrm.cross(tan).dot(vdir) < 0.0 else -1.0)
	b.u.append(uv); b.c.append(c)
	return b.v.size() - 1

# треугольник с автоматическим выбором обхода по нормали
func tri(b: Buf, x: int, y: int, z: int) -> void:
	var f := (b.v[y] - b.v[x]).cross(b.v[z] - b.v[x])
	if f.dot(b.n[x] + b.n[y] + b.n[z]) > 0.0:
		b.i.append(x); b.i.append(z); b.i.append(y)
	else:
		b.i.append(x); b.i.append(y); b.i.append(z)

func _ax(i: int) -> Vector3:
	return [Vector3.RIGHT, Vector3.UP, Vector3.BACK][i]

# Коробка с фаской. o: bev, col, uv ("grain"/"wall"/"fit"), solid, basis, skip(ось,знак)
func box(m: String, c: Vector3, s: Vector3, o := {}) -> void:
	var bas: Basis = o.get("basis", Basis.IDENTITY)
	var col: Color = o.get("col", Color.WHITE)
	var mode: String = o.get("uv", "grain")
	var h := s * 0.5
	var bev: float = 0.0 if no_bev else min(o.get("bev", 0.006), min(h.x, min(h.y, h.z)) * 0.45)
	if o.get("solid", s.x * s.y * s.z > 0.004):
		solids.append([Transform3D(bas, c), s])
	var b := buf(m)
	var tile: Vector2 = TILE.get(m, Vector2.ONE)
	var off := Vector2(rng.randf(), rng.randf()) if mode == "grain" and not o.get("noff", false) else Vector2.ZERO
	var jit := rng.randf_range(0.88, 1.08) if mode == "grain" else 1.0
	col = Color(col.r * jit, col.g * jit, col.b * jit)
	var idx := {}
	for a in 3:
		var u := (a + 1) % 3
		var v := (a + 2) % 3
		if mode == "grain":
			if s[v] > s[u]:
				var q := u; u = v; v = q
		elif v == 0 or u == 1:     # обои/рисунок: v — вертикаль
			var q := u; u = v; v = q
		for sg in [-1.0, 1.0]:
			var nl: Vector3 = _ax(a) * sg
			var ud := _ax(u)
			var vd := _ax(v)
			var flip := 1.0
			if mode != "grain" and v == 1:
				vd = -vd
			if mode == "fit" and nl.cross(ud).dot(vd) > 0.0:
				flip = -1.0
			for i in [-1, 1]:
				for j in [-1, 1]:
					var p := Vector3.ZERO
					p[a] = h[a] * sg
					p[u] = (h[u] - bev) * i
					p[v] = (h[v] - bev) * j
					var uv: Vector2
					if mode == "fit":
						uv = Vector2(p[u] * flip / s[u] + 0.5, p.dot(vd) / s[v] + 0.5)
					elif mode == "wall":
						var wp := c + bas * p
						uv = Vector2(wp.dot(bas * ud), wp.dot(bas * vd)) / tile
					else:
						uv = Vector2(p[u], p[v]) / tile + off
					idx[[a, int(sg), u, i, v, j]] = vert(b, c + bas * p, bas * nl, bas * ud * flip, bas * vd, uv, col)
					# упорядоченный доступ для фасок
					var k := [0, 0, 0]
					k[a] = int(sg); k[u] = i; k[v] = j
					idx[[a, k[0], k[1], k[2]]] = b.v.size() - 1
			var q0: int = idx[[a, int(sg), u, -1, v, -1]]
			tri(b, q0, idx[[a, int(sg), u, 1, v, -1]], idx[[a, int(sg), u, 1, v, 1]])
			tri(b, q0, idx[[a, int(sg), u, 1, v, 1]], idx[[a, int(sg), u, -1, v, 1]])
	if bev < 0.002:
		return
	for a in 3:
		var e := (a + 1) % 3
		var f := (a + 2) % 3
		for sa in [-1, 1]:
			for se in [-1, 1]:
				var r := []
				for sf in [-1, 1]:
					var k := [0, 0, 0]
					k[a] = sa; k[e] = se; k[f] = sf
					r.append(idx[[a, k[0], k[1], k[2]]]); r.append(idx[[e, k[0], k[1], k[2]]])
				tri(b, r[0], r[1], r[3]); tri(b, r[0], r[3], r[2])
	for x in [-1, 1]:
		for y in [-1, 1]:
			for z in [-1, 1]:
				tri(b, idx[[0, x, y, z]], idx[[1, x, y, z]], idx[[2, x, y, z]])

# Брус/доска от точки до точки
func beam(m: String, a: Vector3, b2: Vector3, w: float, t: float, o := {}) -> void:
	var d := b2 - a
	var z := d.normalized()
	var up := Vector3.UP if absf(z.y) < 0.9 else Vector3.BACK
	var x := up.cross(z).normalized()
	var oo := o.duplicate()
	oo["basis"] = Basis(x, z.cross(x), z)
	box(m, (a + b2) * 0.5, Vector3(w, t, d.length()), oo)

# Цилиндр/конус. along: фактура вдоль оси по U (true) или по V (кора)
func cyl(m: String, a: Vector3, b2: Vector3, r0: float, r1: float, seg := 10, o := {}) -> void:
	var b := buf(m)
	var col: Color = o.get("col", Color.WHITE)
	var along: bool = o.get("along", true)
	var tile: Vector2 = TILE.get(m, Vector2.ONE)
	var d := b2 - a
	var len := d.length()
	var z := d / len
	var x := (Vector3.UP if absf(z.y) < 0.9 else Vector3.RIGHT).cross(z).normalized()
	var y := z.cross(x)
	var ou := rng.randf()
	var ov := rng.randf()
	if o.get("solid", false):
		var w := r0 + r1
		solids.append([Transform3D(Basis(x, y, z), (a + b2) * 0.5), Vector3(w * 0.88, w * 0.88, len)])
	var circ := maxf(1.0, roundf(TAU * maxf(r0, r1) / (tile.y if along else tile.x))) if o.get("wrap", true) else TAU * r0 / tile.y
	var jit := rng.randf_range(0.85, 1.1)
	col = Color(col.r * jit, col.g * jit, col.b * jit, col.a)
	var st := b.v.size()
	for i in seg + 1:
		var an := TAU * i / seg
		var rd := x * cos(an) + y * sin(an)
		var td := y * cos(an) - x * sin(an)
		var cu := float(i) / seg * circ
		if along:
			vert(b, a + rd * r0, rd, z, td, Vector2(ou, ov + cu), col)
			vert(b, b2 + rd * r1, rd, z, td, Vector2(ou + len / tile.x, ov + cu), col)
		else:
			vert(b, a + rd * r0, rd, td, z, Vector2(ou + cu, ov), col)
			vert(b, b2 + rd * r1, rd, td, z, Vector2(ou + cu, ov + len / tile.y), col)
	for i in seg:
		var k := st + i * 2
		tri(b, k, k + 1, k + 3); tri(b, k, k + 3, k + 2)
	var cap: String = o.get("cap", "")
	if cap != "":
		var cb := buf(cap)
		for e in 2:
			var ce := a if e == 0 else b2
			var rr := r0 if e == 0 else r1
			var nn := -z if e == 0 else z
			var c0 := vert(cb, ce, nn, x, y, Vector2(0.5, 0.5), col)
			var fan := []
			for i in seg:
				var an := TAU * i / seg
				fan.append(vert(cb, ce + (x * cos(an) + y * sin(an)) * rr, nn, x, y, Vector2(0.5 + cos(an) * 0.48, 0.5 + sin(an) * 0.48), col))
			for i in seg:
				tri(cb, c0, fan[i], fan[(i + 1) % seg])

# Тело вращения: профиль [Vector2(радиус, высота)...]
func lathe(m: String, base: Vector3, prof: Array, seg := 16, col := Color.WHITE, bas := Basis.IDENTITY) -> void:
	var b := buf(m)
	var tile: Vector2 = TILE.get(m, Vector2.ONE)
	var st := b.v.size()
	var ln := 0.0
	for j in prof.size():
		var p: Vector2 = prof[j]
		var pa: Vector2 = prof[maxi(j - 1, 0)]
		var pb: Vector2 = prof[mini(j + 1, prof.size() - 1)]
		var tg := (pb - pa).normalized()
		if j > 0:
			ln += p.distance_to(pa)
		for i in seg + 1:
			var an := TAU * i / seg
			var rd := Vector3(cos(an), 0, sin(an))
			var nn := (rd * tg.y - Vector3.UP * tg.x).normalized()
			vert(b, base + bas * (rd * p.x + Vector3.UP * p.y), bas * nn, bas * Vector3(-sin(an), 0, cos(an)), bas * Vector3.DOWN, Vector2(float(i) / seg, ln / tile.y), col)
	for j in prof.size() - 1:
		for i in seg:
			var k := st + j * (seg + 1) + i
			tri(b, k, k + 1, k + seg + 2); tri(b, k, k + seg + 2, k + seg + 1)

# Подушка/камень/узел: сплюснутый «суперэллипсоид»
func blob(m: String, c: Vector3, s: Vector3, pw := 0.6, col := Color.WHITE, bas := Basis.IDENTITY, bump := 0.0, seg := 14) -> void:
	var b := buf(m)
	var tile: Vector2 = TILE.get(m, Vector2.ONE)
	var st := b.v.size()
	var rows := seg / 2 + 1
	var ph := rng.randf() * 9.0
	var e := lerpf(1.0, pw, 0.65)
	for j in rows + 1:
		var la := -PI / 2 + PI * j / rows
		for i in seg + 1:
			var lo := TAU * i / seg
			var p := Vector3(_sp(cos(la), e) * _sp(cos(lo), pw), _sp(sin(la), e), _sp(cos(la), e) * _sp(sin(lo), pw))
			var nn := Vector3(_sp(cos(la), 2.0 - e) * _sp(cos(lo), 2.0 - pw) / s.x, _sp(sin(la), 2.0 - e) / s.y, _sp(cos(la), 2.0 - e) * _sp(sin(lo), 2.0 - pw) / s.z).normalized()
			var k := 1.0 + bump * (sin(p.x * 5.0 + ph) * cos(p.z * 4.0 - ph) + 0.5 * sin(p.y * 7.0 + p.x * 3.0))
			vert(b, c + bas * (p * s * 0.5 * k), bas * nn, bas * Vector3(-sin(lo), 0, cos(lo)), bas * Vector3.DOWN, Vector2(p.x * s.x, p.z * s.z + p.y * s.y) / tile * 0.5, col)
	for j in rows:
		for i in seg:
			var k := st + j * (seg + 1) + i
			tri(b, k, k + 1, k + seg + 2); tri(b, k, k + seg + 2, k + seg + 1)

func _sp(x: float, p: float) -> float:
	return signf(x) * pow(absf(x), p)

# Произвольная сетка: f(u,v) -> Vector3. Нормали считаются по соседям.
func grid(m: String, nu: int, nv: int, f: Callable, uvs := Vector2.ONE, col := Color.WHITE, flip := false, afn := Callable()) -> void:
	var b := buf(m)
	var st := b.v.size()
	for j in nv + 1:
		for i in nu + 1:
			var u := float(i) / nu
			var v := float(j) / nv
			var du: Vector3 = f.call(u + 0.002, v) - f.call(u - 0.002, v)
			var dv: Vector3 = f.call(u, v + 0.002) - f.call(u, v - 0.002)
			var nn := dv.cross(du).normalized()
			if flip:
				nn = -nn
			var c := col
			if afn.is_valid():
				c.a = afn.call(u, v)
			vert(b, f.call(u, v), nn, du.normalized(), dv.normalized(), Vector2(u, v) * uvs, c)
	for j in nv:
		for i in nu:
			var k := st + j * (nu + 1) + i
			tri(b, k, k + 1, k + nu + 2); tri(b, k, k + nu + 2, k + nu + 1)

func quad(m: String, c: Vector3, ux: Vector3, uy: Vector3, r := Rect2(0, 0, 1, 1), col := Color.WHITE) -> void:
	# ux — вправо, uy — вверх (полные размеры)
	var b := buf(m)
	var nn := ux.cross(uy).normalized()
	var t := ux.normalized()
	var k := vert(b, c - ux * 0.5 + uy * 0.5, nn, t, -uy, r.position, col)
	vert(b, c + ux * 0.5 + uy * 0.5, nn, t, -uy, Vector2(r.end.x, r.position.y), col)
	vert(b, c + ux * 0.5 - uy * 0.5, nn, t, -uy, r.end, col)
	vert(b, c - ux * 0.5 - uy * 0.5, nn, t, -uy, Vector2(r.position.x, r.end.y), col)
	tri(b, k, k + 1, k + 2); tri(b, k, k + 2, k + 3)

func build(mats: Callable) -> ArrayMesh:
	var am := ArrayMesh.new()
	for m in bufs:
		var b: Buf = bufs[m]
		if b.v.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = b.v
		a[Mesh.ARRAY_NORMAL] = b.n
		a[Mesh.ARRAY_TANGENT] = b.t
		a[Mesh.ARRAY_TEX_UV] = b.u
		a[Mesh.ARRAY_COLOR] = b.c
		a[Mesh.ARRAY_INDEX] = b.i
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		am.surface_set_material(am.get_surface_count() - 1, mats.call(m))
	return am
