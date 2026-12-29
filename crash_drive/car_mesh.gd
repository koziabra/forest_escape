class_name CarMesh
extends RefCounted
## Строит кузов машины из чертежа (CarSpecs): подробная сетка, разбитая на
## панели, которые могут оторваться. Каждой вершине записаны координаты внутри
## физической решётки — по ним шейдер гнёт кузов вслед за узлами.

const R0 := [0.0, 0.10, 0.24, 0.38, 0.52, 0.66, 0.80, 0.91, 1.0]
const PROF := [0.925, 0.968, 0.988, 0.998, 1.0, 0.996, 0.985, 0.968, 0.945]

class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()

	func mesh() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_CUSTOM0] = c0
		a[Mesh.ARRAY_CUSTOM1] = c1
		var idx := PackedInt32Array()
		for i in v.size() / 4:
			var o := i * 4
			idx.append_array([o, o + 1, o + 2, o, o + 2, o + 3])
		a[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
			(Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
		m.custom_aabb = AABB(Vector3(-4, -3, -5), Vector3(8, 7, 10))
		return m

var s: Dictionary
var car: SoftCar
var parts := {}
var L: float
var hw: float


func _init(c: SoftCar) -> void:
	car = c
	s = c.spec
	L = s.L
	hw = s.W * 0.5
	_build()


func part(nm: String) -> Part:
	if not parts.has(nm):
		parts[nm] = Part.new()
	return parts[nm]


func _wscale(t: float) -> float:
	var f := 1.0
	if t < 0.42:
		var a := 1.0 - t / 0.42
		f = 1.0 - 0.13 * (1.0 - sqrt(1.0 - a * a)) - 0.0
	elif t > L - 0.32:
		var b := 1.0 - (L - t) / 0.32
		f = 1.0 - 0.10 * (1.0 - sqrt(maxf(0.0, 1.0 - b * b)))
	return f


func _bottom(t: float) -> float:
	var y: float = s.clear
	y += 0.07 * pow(clampf(1.0 - t / 0.5, 0.0, 1.0), 2.0)
	y += 0.10 * pow(clampf(1.0 - (L - t) / 0.7, 0.0, 1.0), 2.0)
	return y


func _side(t: float, j: int) -> Vector2:
	return Vector2(hw * _wscale(t) * PROF[j], lerpf(_bottom(t), CarSpecs.belt(s, t), R0[j]))


## Крайняя точка крыши (или капота) в сечении.
func _edge(t: float) -> Vector2:
	var b := CarSpecs.belt(s, t)
	var r := CarSpecs.roof(s, t)
	var g := clampf((r - b) / (s.H - b), 0.0, 1.0)
	return Vector2(hw * _wscale(t) * lerpf(0.945, s.roof_w, g), r - 0.03 * g)


func _in_bed(t: float) -> bool:
	return s.has("bed") and t > s.bed[0] and t < s.bed[1]


func _top(t: float, u: float) -> Vector2:
	var e := _edge(t)
	var crown := 0.045 * clampf(t / 0.5, 0.15, 1.0) * clampf((L - t) / 0.3, 0.1, 1.0)
	if s.has("bed") and t > s.bed[0] - 0.02:
		crown = 0.0
	if _in_bed(t) and absf(u) < 0.89:
		return Vector2(u * e.x, s.clear + 0.42)
	return Vector2(u * e.x, e.y + crown * (1.0 - u * u) + 0.012 * (1.0 - pow(absf(u), 6.0)))


func lattice(p: Vector3) -> Array:
	var c := car.col_x
	var q := Vector3.ZERO
	var iv := Vector3.ZERO
	var i := 0 if p.x < c[1] else (1 if p.x < c[2] else 2)
	q.x = i + clampf((p.x - c[i]) / (c[i + 1] - c[i]), 0, 1)
	iv.x = 1.0 / (c[i + 1] - c[i])
	var k := 0
	while k < 7 and p.z > car.plane_z[k + 1]:
		k += 1
	q.z = k + clampf((p.z - car.plane_z[k]) / (car.plane_z[k + 1] - car.plane_z[k]), 0, 1)
	iv.z = 1.0 / (car.plane_z[k + 1] - car.plane_z[k])
	var t := p.z + L * 0.5
	var y0: float = s.clear + SoftCar.SKIN
	var y1 := CarSpecs.belt(s, t) - 0.10
	var y2 := maxf(CarSpecs.roof(s, t) - SoftCar.SKIN, y1 + 0.25)
	if p.y < y1:
		q.y = clampf((p.y - y0) / (y1 - y0), 0, 1)
		iv.y = 1.0 / (y1 - y0)
	else:
		q.y = 1.0 + clampf((p.y - y1) / (y2 - y1), 0, 1)
		iv.y = 1.0 / (y2 - y1)
	return [q, iv]


func _vert(pt: Part, p: Vector3, nn: Vector3, kind: float, sv: float, e: Vector2, c := Color.WHITE) -> void:
	pt.v.append(p)
	pt.n.append(nn)
	pt.uv.append(Vector2(kind, sv))
	pt.uv2.append(e)
	pt.col.append(c)
	var l := lattice(p)
	pt.c0.append_array([l[0].x, l[0].y, l[0].z])
	pt.c1.append_array([l[1].x, l[1].y, l[1].z])


## Сетка поверхности: pos[a][b], куда смотрит наружу — hint, владелец ячейки — tag.
func _grid(pos: Array, ext: Array, kind: float, hint: Vector3, tag: Callable) -> void:
	var na := pos.size()
	var nb: int = pos[0].size()
	var nrm := []
	for a in na:
		var row := PackedVector3Array()
		for b in nb:
			var da: Vector3 = pos[mini(a + 1, na - 1)][b] - pos[maxi(a - 1, 0)][b]
			var db: Vector3 = pos[a][mini(b + 1, nb - 1)] - pos[a][maxi(b - 1, 0)]
			row.append(da.cross(db).normalized())
		nrm.append(row)
	var flip: bool = nrm[na / 2][nb / 2].dot(hint) < 0.0
	var sg := -1.0 if flip else 1.0
	for a in na - 1:
		for b in nb - 1:
			var nm: String = tag.call(a, b)
			if nm == "":
				continue
			var ids := [[a, b], [a, b + 1], [a + 1, b + 1], [a + 1, b]]
			if flip:
				ids = [[a, b], [a + 1, b], [a + 1, b + 1], [a, b + 1]]
			for t: String in nm.split(","):
				var pt := part(t)
				for i: Array in ids:
					_vert(pt, pos[i[0]][i[1]], nrm[i[0]][i[1]] * sg, kind, 0.0, ext[i[0]][i[1]])


func _stations() -> PackedFloat32Array:
	var must: Array = [0.0, 0.01, 0.03, 0.07, 0.14, 0.24, 0.35, 0.45, L - 0.45, L - 0.32, L - 0.22, L - 0.12, L - 0.05, L - 0.01, L]
	for g: float in s.glass:
		must.append(g)
	for d: float in s.doors:
		must.append(d)
	if s.has("bed"):
		for b: float in s.bed:
			must.append_array([b - 0.004, b + 0.004])
	must.sort()
	var out := PackedFloat32Array()
	for t: float in must:
		if out.is_empty():
			out.append(t)
			continue
		var last := out[-1]
		if t - last < 0.0035:
			continue
		var k := int(ceil((t - last) / 0.095))
		for i in range(1, k + 1):
			out.append(lerpf(last, t, float(i) / k))
	return out


func _build() -> void:
	var st := _stations()
	var ns := st.size()
	var d: Array = s.doors
	var g: Array = s.glass
	var nr := R0.size()
	const NG := 7
	const NT := 19
	var z := func(i: int) -> float: return st[i] - L * 0.5
	for sd: float in [-1.0, 1.0]:
		var sn := "l" if sd < 0 else "r"
		var pos := []
		var ext := []
		for i in ns:
			var r := PackedVector3Array()
			var e := PackedVector2Array()
			for j in nr:
				var p := _side(st[i], j)
				r.append(Vector3(p.x * sd, p.y, z.call(i)))
				e.append(Vector2.ZERO)
			pos.append(r)
			ext.append(e)
		_grid(pos, ext, 0.0, Vector3(sd, 0, 0), func(i: int, j: int) -> String:
			var t := (st[i] + st[i + 1]) * 0.5
			if t < 0.45 and j < 5: return "bumper_f"
			if t > L - 0.45 and j < 4: return "bumper_r"
			if j >= 1 and t > d[0] and t < d[1]: return "door_f" + sn
			if j >= 1 and t > d[1] and t < d[2]: return "door_r" + sn
			return "body")
		pos = []
		ext = []
		var i0 := st.find(st[maxi(0, st.bsearch(g[0]) - 1)])
		var i1 := mini(ns - 1, st.bsearch(g[3]) + 1)
		for i in range(i0, i1 + 1):
			var a := _side(st[i], nr - 1)
			var b := _edge(st[i])
			var r := PackedVector3Array()
			var e := PackedVector2Array()
			for j in NG:
				var f := float(j) / (NG - 1)
				var p := a.lerp(b, f)
				p.x += 0.02 * sin(f * PI) * clampf((b.y - a.y) * 2.0, 0.0, 1.0)
				r.append(Vector3(p.x * sd, p.y, z.call(i)))
				e.append(Vector2(p.y - a.y, b.y - p.y))
			pos.append(r)
			ext.append(e)
		_grid(pos, ext, 1.0, Vector3(sd, 0.2, 0), func(i: int, j: int) -> String:
			var t := (st[i + i0] + st[i + i0 + 1]) * 0.5
			var nm := "body"
			if j < NG - 2 and t > d[0] and t < d[1]: nm = "door_f" + sn
			elif j < NG - 2 and t > d[1] and t < d[2]: nm = "door_r" + sn
			return nm + ",glass")
	# верх: капот, лобовое, крыша, багажник
	var us := []
	for j in NT:
		us.append(lerpf(-1.0, 1.0, float(j) / (NT - 1)))
	us[1] = -0.893
	us[NT - 2] = 0.893
	us[2] = -0.80 / 0.945
	us[NT - 3] = 0.80 / 0.945
	var bed_us: Array = us.duplicate()
	bed_us[2] = -0.886
	bed_us[NT - 3] = 0.886
	var tp := []
	var te := []
	for i in ns:
		var r := PackedVector3Array()
		var e := PackedVector2Array()
		var arr: Array = bed_us if s.has("bed") and st[i] > g[3] else us
		for u: float in arr:
			var p := _top(st[i], u)
			r.append(Vector3(p.x, p.y, z.call(i)))
			e.append(Vector2(_edge(st[i]).x - absf(p.x), 0))
		tp.append(r)
		te.append(e)
	var has_trunk: bool = L - float(g[3]) > 0.45 and not s.has("bed")
	_grid(tp, te, 2.0, Vector3.UP, func(i: int, j: int) -> String:
		var t := (st[i] + st[i + 1]) * 0.5
		var mid := j >= 2 and j < NT - 3
		if t > 0.14 and t < g[0] and mid: return "hood"
		if has_trunk and t > g[3] and t < L - 0.05 and mid: return "trunk"
		if t > g[0] and t < g[3]: return "body,glass"
		return "body")
	# днище
	var fp := []
	var fe := []
	for i in ns:
		var r := PackedVector3Array()
		var e := PackedVector2Array()
		for j in 5:
			var a := _side(st[i], 0)
			r.append(Vector3(lerpf(-a.x, a.x, j / 4.0), a.y, z.call(i)))
			e.append(Vector2.ZERO)
		fp.append(r)
		fe.append(e)
	_grid(fp, fe, 5.0, Vector3.DOWN, func(_i: int, _j: int) -> String: return "body")
	# торцы: перёд и зад
	for back in [false, true]:
		var t := L if back else 0.0
		var pos := []
		var ext := []
		for j in nr:
			var a := _side(t, j)
			var r := PackedVector3Array()
			var e := PackedVector2Array()
			for u: float in us:
				var y := a.y + (_top(t, u).y - _edge(t).y) * pow(R0[j], 6.0)
				var bulge := 0.035 * (1.0 - pow(absf(u), 4.0)) * sin(PI * clampf(0.15 + R0[j] * 0.7, 0, 1))
				if j == 0 or j == nr - 1: bulge = 0.0
				r.append(Vector3(u * a.x, y, (L * 0.5 + bulge) if back else (-L * 0.5 - bulge)))
				e.append(Vector2.ZERO)
			pos.append(r)
			ext.append(e)
		_grid(pos, ext, 4.0 if back else 3.0, Vector3(0, 0, 1 if back else -1), func(j: int, _k: int) -> String:
			if back: return "bumper_r" if j < 4 else "body"
			return "bumper_f" if j < 5 else "body")
	_interior()


func _box(pt: Part, c: Vector3, h: Vector3, color: Color, pitch := 0.0) -> void:
	var b := Basis(Vector3.RIGHT, pitch)
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var nn := Vector3.ZERO
			nn[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = 1.0
			var v := nn.cross(u)
			for q: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
				var p := (nn + u * q.x + v * q.y) * h
				_vert(pt, c + b * p, b * nn, 6.0, 0.0, Vector2.ZERO, color)


func _interior() -> void:
	var b := part("body")
	var z0 := -L * 0.5
	var g: Array = s.glass
	var fl: float = s.clear + 0.10
	var bh := CarSpecs.belt(s, g[0])
	var dark := Color(0.05, 0.05, 0.055)
	var seat := Color(0.10, 0.09, 0.085)
	# салон: пол, торпедо, руль, сиденья
	var fz: float = s.doors[0] + 0.62
	_box(b, Vector3(0, bh - 0.10, z0 + g[0] + 0.32), Vector3(hw * 0.84, 0.13, 0.15), dark)
	_box(b, Vector3(-hw * 0.42, bh - 0.02, z0 + g[0] + 0.60), Vector3(0.18, 0.18, 0.015), Color(0.02, 0.02, 0.02), 0.45)
	for sx: float in [-1.0, 1.0]:
		_box(b, Vector3(sx * hw * 0.42, fl + 0.20, z0 + fz), Vector3(0.24, 0.09, 0.25), seat)
		_box(b, Vector3(sx * hw * 0.42, fl + 0.55, z0 + fz + 0.27), Vector3(0.23, 0.32, 0.06), seat, 0.22)
		_box(b, Vector3(sx * hw * 0.42, fl + 0.93, z0 + fz + 0.36), Vector3(0.12, 0.07, 0.04), seat, 0.22)
	if s.doors[2] - s.doors[1] > 0.5:
		_box(b, Vector3(0, fl + 0.20, z0 + s.doors[2] - 0.35), Vector3(hw * 0.78, 0.09, 0.25), seat)
		_box(b, Vector3(0, fl + 0.50, z0 + s.doors[2] - 0.06), Vector3(hw * 0.78, 0.30, 0.06), seat, 0.25)
	if s.has("cargo"):
		_box(b, Vector3(0, 0.95, z0 + s.doors[1] + 0.12), Vector3(hw * 0.86, 0.7, 0.02), Color(0.3, 0.3, 0.3))
	# мотор
	var ez: float = z0 + (s.front if s.engine_pos == "front" else s.front + s.wb + 0.05)
	var top := CarSpecs.belt(s, ez - z0) - 0.13
	_box(b, Vector3(0, (fl + top) * 0.5, ez), Vector3(0.30, (top - fl) * 0.5, 0.26), Color(0.16, 0.16, 0.17))
	_box(b, Vector3(0, top + 0.02, ez), Vector3(0.21, 0.035, 0.20), Color(0.45, 0.06, 0.04))
	_box(b, Vector3(0.45, top - 0.10, ez + 0.08), Vector3(0.10, 0.09, 0.13), Color(0.02, 0.02, 0.02))
	if s.engine_pos == "front":
		_box(b, Vector3(0, (fl + top) * 0.5, z0 + 0.32), Vector3(0.42, 0.22, 0.03), Color(0.22, 0.23, 0.24))
	# подкрылки
	for zc: float in [z0 + s.front, z0 + s.front + s.wb]:
		for sx: float in [-1.0, 1.0]:
			_box(b, Vector3(sx * (hw - 0.36), s.wheel_r, zc), Vector3(0.01, s.wheel_r * 1.15, s.wheel_r * 1.2), Color(0.02, 0.02, 0.02))
			for i in 8:
				var a := PI * (i + 0.5) / 8.0
				var c := Vector3(sx * (hw - 0.20), s.wheel_r + sin(a) * s.wheel_r * 1.22, zc + cos(a) * s.wheel_r * 1.22)
				_box(b, c, Vector3(0.165, 0.008, s.wheel_r * 0.25), Color(0.02, 0.02, 0.02), PI * 0.5 - a)
	# зеркала
	for sx: float in [-1.0, 1.0]:
		var m := part("mirror_l" if sx < 0 else "mirror_r")
		var mt: float = maxf(g[0] + 0.32, s.doors[0] + 0.12)
		var c: Color = s.color
		_box(m, Vector3(sx * (hw + 0.07), CarSpecs.belt(s, mt) + 0.10, z0 + mt), Vector3(0.10, 0.065, 0.045), Color(0.03, 0.03, 0.03))
		_box(m, Vector3(sx * (hw - 0.02), CarSpecs.belt(s, mt) + 0.04, z0 + mt), Vector3(0.06, 0.015, 0.02), Color(0.02, 0.02, 0.02))


## Колесо: шина и диск со спицами телом вращения.
static func wheel_mesh(r: float, wd: float, truck: bool) -> ArrayMesh:
	var m := ArrayMesh.new()
	var rim := r * (0.60 if truck else 0.70)
	var h := wd * 0.5
	var tire := SurfaceTool.new()
	tire.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lathe(tire, [[rim, -h * 0.80], [rim + 0.02, -h * 0.98], [r - 0.045, -h], [r - 0.012, -h * 0.86], [r, -h * 0.62], [r, h * 0.62], [r - 0.012, h * 0.86], [r - 0.045, h], [rim + 0.02, h * 0.98], [rim, h * 0.80]], 28)
	# протектор
	for i in 40 if not truck else 24:
		var a := TAU * i / (40.0 if not truck else 24.0)
		for sx: float in [-1.0, 1.0]:
			_wbox(tire, a + (0.04 if sx > 0 else 0.0), r - 0.002, Vector3(h * 0.26, 0.009 if not truck else 0.02, r * (0.045 if not truck else 0.07)), sx * h * 0.52)
	tire.commit(m)
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(0.035, 0.035, 0.038)
	tm.roughness = 0.92
	m.surface_set_material(0, tm)
	var disk := SurfaceTool.new()
	disk.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lathe(disk, [[rim + 0.004, -h * 0.80], [rim - 0.015, -h * 0.74], [rim - 0.03, 0.0], [rim - 0.015, h * 0.74], [rim + 0.004, h * 0.80]], 28)
	for sx: float in [-1.0, 1.0]:
		for i in 5:
			_wbox(disk, TAU * i / 5.0, rim * 0.54, Vector3(0.012, rim * 0.44, rim * 0.105), sx * h * 0.55)
		_lathe(disk, [[0.0, sx * h * 0.68], [rim * 0.2, sx * h * 0.66], [rim * 0.24, sx * h * 0.45]], 14)
	disk.commit(m)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.62, 0.63, 0.65)
	dm.metallic = 0.8
	dm.roughness = 0.3
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(1, dm)
	var br := SurfaceTool.new()
	br.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lathe(br, [[0.0, -0.012], [rim * 0.78, -0.012], [rim * 0.78, 0.012], [0.0, 0.012]], 20)
	br.commit(m)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.2, 0.19, 0.18)
	bm.metallic = 0.6
	bm.roughness = 0.5
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(2, bm)
	return m


static func _lathe(st: SurfaceTool, pr: Array, seg: int) -> void:
	for i in pr.size() - 1:
		var a := Vector2(pr[i][0], pr[i][1])
		var b := Vector2(pr[i + 1][0], pr[i + 1][1])
		var dn := Vector2(b.y - a.y, -(b.x - a.x)).normalized()
		for k in seg:
			var t0 := TAU * k / seg
			var t1 := TAU * (k + 1) / seg
			var q := [[a, t0], [b, t0], [b, t1], [a, t0], [b, t1], [a, t1]]
			for e: Array in q:
				var c := cos(e[1])
				var s1 := sin(e[1])
				st.set_normal(Vector3(dn.y, dn.x * c, dn.x * s1))
				st.add_vertex(Vector3(e[0].y, e[0].x * c, e[0].x * s1))


static func _wbox(st: SurfaceTool, ang: float, rad: float, h: Vector3, x: float) -> void:
	var b := Basis(Vector3.RIGHT, ang)
	var c := b * Vector3(0, rad, 0) + Vector3(x, 0, 0)
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var nn := Vector3.ZERO
			nn[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = 1.0
			var v := nn.cross(u)
			for q: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1)]:
				st.set_normal(b * nn)
				st.add_vertex(c + b * ((nn + u * q.x + v * q.y) * h))
