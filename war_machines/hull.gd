extends RefCounted
## Геометрия корпуса. Блоки — не кубы, а ячейки с восемью свободными углами:
## общие грани соседей исчезают, оставшаяся поверхность сглаживается (Кэтмулл — Кларк).
## Угол i: бит 0 — вправо, бит 1 — вверх, бит 2 — назад.

const FACES := [[0, 2, 6, 4], [1, 5, 7, 3], [0, 4, 5, 1], [2, 3, 7, 6], [0, 1, 3, 2], [4, 6, 7, 5]]
const DIRS := [Vector3.LEFT, Vector3.RIGHT, Vector3.DOWN, Vector3.UP, Vector3.FORWARD, Vector3.BACK]
const EK := 1000000

static func unit(i: int) -> Vector3:
	return Vector3(0.5 if i & 1 else -0.5, 0.5 if i & 2 else -0.5, 0.5 if i & 4 else -0.5)

static func vol(p: PackedVector3Array) -> float:
	var v := 0.0
	for f in FACES:
		v -= p[f[0]].dot(p[f[1]].cross(p[f[2]])) + p[f[0]].dot(p[f[2]].cross(p[f[3]]))
	return absf(v) / 6.0

static func area(p: PackedVector3Array) -> float:
	var a := 0.0
	for f in FACES:
		a += (p[f[1]] - p[f[0]]).cross(p[f[2]] - p[f[0]]).length() + (p[f[2]] - p[f[0]]).cross(p[f[3]] - p[f[0]]).length()
	return a * 0.5

## cells: [{k — ключ меша, p — 8 углов, r — скругление 0..1, m — материалы граней, cap — маска граней с жёстким краем, inv — в систему узла}]
## Возвращает meshes[k] = {материал: массивы}, open[k] — маска наружных граней, inner[k][сосед] — контур общей грани.
static func build(cells: Array, level: int) -> Dictionary:
	var V := PackedVector3Array()
	var ids := {}
	var F := []
	var U := []
	var FC := PackedInt32Array()
	var FR := PackedFloat32Array()
	var FD := PackedInt32Array()
	var pair := {}
	var raw := []
	for ci in cells.size():
		var c: Dictionary = cells[ci]
		var ix := PackedInt32Array()
		for q in c.p:
			var key := Vector3i((q * 200.0).round())
			if not ids.has(key):
				ids[key] = V.size()
				V.append(q)
			ix.append(ids[key])
		for d in 6:
			var f := []
			var uv := []
			for j in 4:
				var v := ix[FACES[d][j]]
				if not v in f:
					f.append(v)
					uv.append([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)][j])
			if f.size() < 3:
				continue
			var s := f.duplicate()
			s.sort()
			var pk := str(s)
			raw.append([ci, d, f, uv, pk])
			if not pair.has(pk): pair[pk] = []
			pair[pk].append(raw.size() - 1)
	var open := {}
	var inner_raw := []
	var W := {}
	for i in raw.size():
		var q: Array = raw[i]
		var c: Dictionary = cells[q[0]]
		if not open.has(c.k): open[c.k] = 0
		if pair[q[4]].size() == 2:
			var o: int = pair[q[4]][0] if pair[q[4]][1] == i else pair[q[4]][1]
			inner_raw.append([c.k, cells[raw[o][0]].k, q[2]])
			continue
		open[c.k] |= 1 << q[1]
		F.append(q[2])
		U.append(q[3])
		FC.append(q[0])
		FR.append(c.r)
		FD.append(q[1])
		if c.get("cap", 0) & (1 << q[1]):
			for j in q[2].size():
				var a: int = q[2][j]
				var b: int = q[2][(j + 1) % q[2].size()]
				W[mini(a, b) * EK + maxi(a, b)] = 1.0
	var E1 := {}
	for lv in level:
		var n := V.size()
		var fs := PackedVector3Array()
		var es := PackedVector3Array()
		var cs := PackedVector3Array()
		var fn := PackedFloat32Array()
		var cn := PackedInt32Array()
		var cw := PackedFloat32Array()
		for a in [fs, es, cs, fn, cn, cw]: a.resize(n)
		for a in [fn, cn, cw]: a.fill(0)
		for a in [fs, es, cs]: a.fill(Vector3.ZERO)
		var E := {}
		var FP := PackedVector3Array()
		for i in F.size():
			var f: Array = F[i]
			var p := Vector3.ZERO
			for v in f: p += V[v]
			p /= f.size()
			FP.append(p)
			for j in f.size():
				var a: int = f[j]
				var b: int = f[(j + 1) % f.size()]
				fs[a] += p
				fn[a] += 1.0
				var k := mini(a, b) * EK + maxi(a, b)
				var e = E.get(k)
				if e == null:
					E[k] = [a, b, p, 1, FR[i], 0]
				else:
					e[2] += p
					e[3] += 1
					e[4] += FR[i]
		var NV := V.duplicate()
		var NW := {}
		for k in E:
			var e: Array = E[k]
			var a: int = e[0]
			var b: int = e[1]
			var mid := (V[a] + V[b]) * 0.5
			var w: float = W.get(k, 1.0 - e[4] / e[3])
			if e[3] != 2: w = 1.0
			es[a] += mid
			es[b] += mid
			if w > 0.02:
				cn[a] += 1
				cn[b] += 1
				cs[a] += V[b]
				cs[b] += V[a]
				cw[a] += w
				cw[b] += w
			var id := NV.size()
			e[5] = id
			NV.append(((V[a] + V[b] + e[2]) / (2.0 + e[3])).lerp(mid, w))
			NW[a * EK + id] = w
			NW[b * EK + id] = w
		for v in n:
			var m := fn[v]
			if m < 1.0: continue
			var s := (fs[v] / m + 2.0 * es[v] / m + V[v] * (m - 3.0)) / m
			if cn[v] >= 2:
				s = s.lerp((cs[v] + V[v] * 6.0) / 8.0 if cn[v] == 2 else V[v], cw[v] / cn[v])
			NV[v] = s
		if lv == 0: E1 = E
		var nF := []
		var nU := []
		var nC := PackedInt32Array()
		var nR := PackedFloat32Array()
		var nD := PackedInt32Array()
		for i in F.size():
			var f: Array = F[i]
			var u: Array = U[i]
			var z := f.size()
			var c := NV.size()
			NV.append(FP[i])
			var uc := Vector2.ZERO
			for q in u: uc += q / z
			for j in z:
				var a: int = f[j]
				var b: int = f[(j + 1) % z]
				var d: int = f[(j + z - 1) % z]
				nF.append([a, E[mini(a, b) * EK + maxi(a, b)][5], c, E[mini(a, d) * EK + maxi(a, d)][5]])
				nU.append([u[j], (u[j] + u[(j + 1) % z]) * 0.5, uc, (u[j] + u[(j + z - 1) % z]) * 0.5])
				nC.append(FC[i])
				nR.append(FR[i])
				nD.append(FD[i])
		V = NV
		F = nF
		U = nU
		FC = nC
		FR = nR
		FD = nD
		W = NW
	# нормали: сглаживаем только пологие стыки, острые рёбра остаются острыми
	var N := PackedVector3Array()
	var near := []
	near.resize(V.size())
	var groups := {}
	for i in F.size():
		var f: Array = F[i]
		var nn: Vector3 = (V[f[2]] - V[f[0]]).cross(V[f[1]] - (V[f[3]] if f.size() == 4 else V[f[0]]))
		N.append(nn)
		for v in f:
			if near[v] == null: near[v] = []
			near[v].append(i)
		var c: Dictionary = cells[FC[i]]
		var mt: String = c.m[FD[i]] if c.has("m") else "paint"
		if not groups.has(c.k): groups[c.k] = {}
		if not groups[c.k].has(mt): groups[c.k][mt] = []
		groups[c.k][mt].append(i)
	var U3 := PackedVector3Array()
	for q in N: U3.append(q.normalized())
	var out := {}
	for k in groups:
		out[k] = {}
		for mt in groups[k]:
			var pv := PackedVector3Array()
			var pn := PackedVector3Array()
			var pu := PackedVector2Array()
			for i in groups[k][mt]:
				var f: Array = F[i]
				var inv: Transform3D = cells[FC[i]].get("inv", Transform3D.IDENTITY)
				var lim := lerpf(0.93, 0.45, FR[i])
				var ps := []
				var ns := []
				for v in f:
					var s := Vector3.ZERO
					for o in near[v]:
						if U3[o].dot(U3[i]) > lim: s += N[o]
					ps.append(inv * V[v])
					ns.append((inv.basis * s).normalized())
				for t in ([0, 1, 2, 0, 2, 3] if f.size() == 4 else [0, 1, 2]):
					pv.append(ps[t])
					pn.append(ns[t])
					pu.append(U[i][t])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = pv
			arr[Mesh.ARRAY_NORMAL] = pn
			arr[Mesh.ARRAY_TEX_UV] = pu
			out[k][mt] = arr
	var inner := {}
	for q in inner_raw:
		var poly := PackedVector3Array()
		var f: Array = q[2]
		for j in f.size():
			var a: int = f[j]
			var b: int = f[(j + 1) % f.size()]
			poly.append(V[a])
			var e = E1.get(mini(a, b) * EK + maxi(a, b))
			poly.append(V[e[5]] if e != null else (V[a] + V[b]) * 0.5)
		if not inner.has(q[0]): inner[q[0]] = {}
		inner[q[0]][q[1]] = poly
	return {meshes = out, open = open, inner = inner}

## Тело вращения вдоль -Z. pts: (расстояние вперёд, радиус), обход снаружи вперёд, затем внутрь.
static func lathe(pts: Array, seg: int) -> ArrayMesh:
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pu := PackedVector2Array()
	var nm := []
	for i in pts.size() - 1:
		var t: Vector2 = pts[i + 1] - pts[i]
		nm.append(Vector2(-t.y, t.x).normalized())
	var flat := seg < 8
	for i in pts.size() - 1:
		var n0: Vector2 = nm[i]
		var n1: Vector2 = nm[i]
		if i > 0 and nm[i - 1].dot(nm[i]) > 0.7: n0 = (nm[i - 1] + nm[i]).normalized()
		if i < nm.size() - 1 and nm[i + 1].dot(nm[i]) > 0.7: n1 = (nm[i + 1] + nm[i]).normalized()
		for j in seg:
			var a := TAU * j / seg
			var b := TAU * (j + 1) / seg
			var q := []
			for h in [[pts[i], a, n0], [pts[i], b, n0], [pts[i + 1], b, n1], [pts[i + 1], a, n1]]:
				var an: float = h[1]
				var am := (a + b) * 0.5 if flat else an
				q.append([Vector3(cos(an) * h[0].y, sin(an) * h[0].y, -h[0].x), Vector3(cos(am) * h[2].y, sin(am) * h[2].y, -h[2].x)])
			for t in [[0, 1, 2], [0, 2, 3]]:
				var o: Array = t
				var cr: Vector3 = (q[o[1]][0] - q[o[0]][0]).cross(q[o[2]][0] - q[o[0]][0])
				if cr.length_squared() < 1e-14: continue
				if cr.dot(q[o[0]][1] + q[o[2]][1]) > 0.0: o = [o[0], o[2], o[1]]
				for v in o:
					pv.append(q[v][0])
					pn.append(q[v][1])
					pu.append(Vector2.ZERO)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pv
	arr[Mesh.ARRAY_NORMAL] = pn
	arr[Mesh.ARRAY_TEX_UV] = pu
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Лопасть вдоль +X: сужается, закручена, с заострёнными кромками.
static func blade(ln: float, w: float, tw0: float, tw1: float, tip: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for i in 7:
		var t := i / 6.0
		var c := w * lerpf(1.0, tip, t) * (0.45 if i == 0 else (0.75 if i == 6 else 1.0)) * 0.5
		var th := lerpf(0.05, 0.012, t) * clampf(w * 3.0, 0.5, 1.6)
		var b := Basis(Vector3.RIGHT, deg_to_rad(lerpf(tw0, tw1, t)))
		var r := []
		for q in [Vector2(-1, 0), Vector2(-0.4, 1), Vector2(0.5, 0.6), Vector2(1, 0), Vector2(0.4, -0.4), Vector2(-0.5, -0.4)]:
			r.append(b * Vector3(0, q.x * c, q.y * th) + Vector3(ln * t, 0, 0))
		rings.append(r)
	for i in 6:
		var o: Vector3 = (rings[i][0] + rings[i][3] + rings[i + 1][0] + rings[i + 1][3]) * 0.25
		for j in 6:
			var k := (j + 1) % 6
			_tri(st, rings[i][j], rings[i + 1][j], rings[i + 1][k], o)
			_tri(st, rings[i][j], rings[i + 1][k], rings[i][k], o)
	for j in range(1, 5): _tri(st, rings[6][0], rings[6][j], rings[6][j + 1], Vector3.ZERO)
	st.generate_normals()
	return st.commit()

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, o: Vector3) -> void:
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - o) > 0.0:
		var q := b
		b = c
		c = q
	for v in [a, b, c]: st.add_vertex(v)

## Развёрнутые в треугольники массивы поверхности.
static func soup(m: Mesh, s: int) -> Array:
	var a := m.surface_get_arrays(s)
	var ix = a[Mesh.ARRAY_INDEX]
	if ix == null or ix.is_empty():
		return a
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pu := PackedVector2Array()
	var has_uv: bool = a[Mesh.ARRAY_TEX_UV] != null
	for i in ix:
		pv.append(a[Mesh.ARRAY_VERTEX][i])
		pn.append(a[Mesh.ARRAY_NORMAL][i])
		pu.append(a[Mesh.ARRAY_TEX_UV][i] if has_uv else Vector2.ZERO)
	var o := []
	o.resize(Mesh.ARRAY_MAX)
	o[Mesh.ARRAY_VERTEX] = pv
	o[Mesh.ARRAY_NORMAL] = pn
	o[Mesh.ARRAY_TEX_UV] = pu
	return o

## Мнёт меш: f(точка) -> смещение. Возвращает новый меш или null, если ничего не задето.
## Дробит крупные треугольники там, где металл мнётся: иначе вмятине не на чем появиться.
static func _refine(a: Array, f: Callable) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if v.size() > 15000: return
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var has := u.size() == v.size()
	var i := 0
	while i < v.size() - 2 and v.size() < 18000:
		var e := 0
		var best := 0.0
		for j in 3:
			var l := v[i + j].distance_squared_to(v[i + (j + 1) % 3])
			if l > best:
				best = l
				e = j
		if best < 0.05: # мельче 22 см не делим
			i += 3
			continue
		var p := i + e
		var q := i + (e + 1) % 3
		var r := i + (e + 2) % 3
		var m := (v[p] + v[q]) * 0.5
		var near := false
		for t in [m, (v[p] + v[q] + v[r]) / 3.0, v[p], v[q], v[r], (v[q] + v[r]) * 0.5, (v[r] + v[p]) * 0.5]:
			if f.call(t) != Vector3.ZERO:
				near = true
				break
		if not near:
			i += 3
			continue
		var nm := (n[p] + n[q]).normalized()
		# второй кусок уходит в конец, первый делим дальше
		v.append_array([m, v[q], v[r]])
		n.append_array([nm, n[q], n[r]])
		if has:
			var um := (u[p] + u[q]) * 0.5
			u.append_array([um, u[q], u[r]])
			u[q] = um
		v[q] = m
		n[q] = nm
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	if has: a[Mesh.ARRAY_TEX_UV] = u

static func crumple(m: Mesh, f: Callable) -> ArrayMesh:
	var out := ArrayMesh.new()
	var any := false
	for s in m.get_surface_count():
		var a := soup(m, s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		_refine(a, f)
		v = a[Mesh.ARRAY_VERTEX]
		n = a[Mesh.ARRAY_NORMAL]
		for i in range(0, v.size() - 2, 3):
			var hit := false
			for j in 3:
				var d: Vector3 = f.call(v[i + j])
				if d.length_squared() > 0.00004:
					v[i + j] += d
					hit = true
			if hit: # помятый металл — в мелкую грань
				any = true
				var nn := (v[i + 2] - v[i]).cross(v[i + 1] - v[i]).normalized()
				for j in 3: n[i + j] = (n[i + j] * 0.35 + nn).normalized()
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		var b := []
		b.resize(Mesh.ARRAY_MAX)
		for q in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]: b[q] = a[q]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		out.surface_set_material(s, m.surface_get_material(s))
	return out if any else null

## Рвёт поверхность на осколки с толщиной: [{pts, front: массивы, side: массивы, mat}]
static func shatter(m: Mesh, count: int, thick: float) -> Array:
	var seeds := PackedVector3Array()
	var bb := m.get_aabb()
	for i in count:
		seeds.append(bb.position + bb.size * Vector3(randf(), randf(), randf()))
	var res := []
	for s in m.get_surface_count():
		var v: PackedVector3Array = soup(m, s)[Mesh.ARRAY_VERTEX]
		var cl := {}
		for i in range(0, v.size() - 2, 3):
			var c := (v[i] + v[i + 1] + v[i + 2]) / 3.0
			var best := 0
			for j in count:
				if seeds[j].distance_squared_to(c) < seeds[best].distance_squared_to(c): best = j
			if not cl.has(best): cl[best] = []
			cl[best].append(i)
		for k in cl:
			var nn := Vector3.ZERO
			for i in cl[k]: nn += (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
			var off := -nn.normalized() * thick
			var fr := PackedVector3Array()
			var sd := PackedVector3Array()
			var ed := {}
			for i in cl[k]:
				for j in 3:
					fr.append(v[i + j])
					var a := v[i + j]
					var b := v[i + (j + 1) % 3]
					var rk := [Vector3i((b * 500).round()), Vector3i((a * 500).round())]
					if ed.has(rk): ed.erase(rk)
					else: ed[[rk[1], rk[0]]] = [a, b]
				for j in [0, 2, 1]: sd.append(v[i + j] + off)
			for e in ed.values():
				sd.append_array([e[0], e[1] + off, e[1], e[0], e[0] + off, e[1] + off])
			res.append({front = fr, side = sd, mat = s})
	return res

static func flat_arrays(v: PackedVector3Array) -> Array:
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	u.resize(v.size())
	for i in range(0, v.size() - 2, 3):
		var q := (v[i + 2] - v[i]).cross(v[i + 1] - v[i]).normalized()
		n.append_array([q, q, q])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = u
	return a
