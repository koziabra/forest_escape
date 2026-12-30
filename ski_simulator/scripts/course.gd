extends Node3D
# Обстановка трассы: ворота гигантского слалома, старт, финиш, канатка, домики.

var terrain: Node3D
var gates: Array = []       # {s, x, l, r, done, poles:[{node, tilt, vel}]}
var gates_root: Node3D
var _chairs: MultiMesh
var _chair_path := PackedVector3Array()
var _chair_len := 0.0
var _chair_cum := PackedFloat32Array()
var _t := 0.0
var _mats := {}
const HALF := 4.8


func mat(c: Color, rough := 0.7, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var key := [c, rough, metal, emit]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	_mats[key] = m
	return m


func _add(mesh: Mesh, m: Material, p: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = p
	parent.add_child(mi)
	return mi


func _box(sz: Vector3, m: Material, p: Vector3, parent: Node3D) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = sz
	return _add(b, m, p, parent)


func _cyl(r0: float, r1: float, h: float, m: Material, p: Vector3, parent: Node3D, seg := 12) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return _add(c, m, p, parent)


func ground(x: float, s: float) -> Vector3:
	return Vector3(x, terrain.height(x, -s), -s)


func build() -> void:
	_build_gates()
	_build_start()
	_build_finish()
	_build_markers()
	_build_lift()


func _build_gates() -> void:
	gates_root = Node3D.new()
	add_child(gates_root)
	var s := 130.0
	var side := 1.0
	var i := 0
	while s < terrain.FINISH - 70.0:
		var near_kick := false
		for k: float in terrain.KICKERS:
			if s > k - 40.0 and s < k + 75.0:
				near_kick = true
		if not near_kick:
			var x: float = terrain.center_x(s) + side * (6.5 + 2.0 * sin(i * 1.7))
			_gate(x, s, i % 2 == 0)
			side = -side
			i += 1
		s += 46.0 + 6.0 * sin(i * 2.3)


func _gate(x: float, s: float, red: bool) -> void:
	var col := Color(0.82, 0.03, 0.05) if red else Color(0.02, 0.13, 0.70)
	var g := {"s": s, "x": x, "done": 0, "poles": [], "flags": []}
	for sd: float in [-1.0, 1.0]:
		var root := Node3D.new()
		root.position = ground(x + sd * HALF, s)
		gates_root.add_child(root)
		for q: float in [-0.35, 0.35]:
			_cyl(0.014, 0.014, 1.9, mat(col, 0.35), Vector3(q, 0.95, 0), root, 8)
		var flag := _box(Vector3(0.68, 0.48, 0.012), mat(col, 0.8), Vector3(0, 1.42, 0), root)
		_box(Vector3(0.68, 0.07, 0.016), mat(Color(0.95, 0.95, 0.95), 0.8), Vector3(0, 1.42, 0), root)
		g.poles.append({"n": root, "a": 0.0, "v": 0.0, "dir": Vector3.RIGHT})
		g.flags.append(flag)
	gates.append(g)


func reset_gates(show_gates: bool) -> void:
	gates_root.visible = show_gates
	for g: Dictionary in gates:
		g.done = 0
		for p: Dictionary in g.poles:
			p.a = 0.0
			p.v = 0.0
			p.n.basis = Basis.IDENTITY


# Возвращает +1 — ворота пройдены, -1 — пропущены, 0 — ничего
func check(prev: Vector3, now: Vector3, vel: Vector3) -> int:
	var res := 0
	for g: Dictionary in gates:
		if absf(g.s + now.z) < 3.0:
			for p: Dictionary in g.poles:
				var d := Vector2(now.x - p.n.position.x, now.z - p.n.position.z)
				if absf(d.x) < 0.75 and absf(d.y) < 0.6 and absf(p.v) < 0.5:
					p.v = clampf(vel.length() * 0.75, 2.0, 11.0)
					p.dir = Vector3.UP.cross(Vector3(vel.x, 0, vel.z)).normalized()
		if g.done == 0 and -now.z >= g.s:
			var t := clampf((g.s + prev.z) / minf(now.z - prev.z, -0.001) * -1.0, 0.0, 1.0)
			var x := lerpf(prev.x, now.x, t)
			g.done = 1 if absf(x - g.x) < HALF + 0.45 else -1
			res = g.done
	return res


func next_gate() -> Dictionary:
	for g: Dictionary in gates:
		if g.done == 0:
			return g
	return {}


func banner(text: String, w: float, s: float, x: float, col: Color) -> void:
	var root := Node3D.new()
	root.position = ground(x, s)
	add_child(root)
	# Надувная арка
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var pts: Array = []
	var hw := w * 0.5
	for i in 41:
		var a := PI * i / 40.0
		var c := cos(a)
		var q := sin(a)
		pts.append(Vector3(signf(c) * pow(absf(c), 0.45) * hw, pow(q, 0.5) * 6.4 - 0.4, 0))
	var seg := 14
	for i in 40:
		var rings := []
		for j in 2:
			var k: int = i + j
			var tan: Vector3 = (pts[mini(k + 1, 40)] - pts[maxi(k - 1, 0)]).normalized()
			var nx := tan.cross(Vector3.BACK)
			var ring := []
			for m in seg + 1:
				var a := TAU * m / seg
				ring.append(pts[k] + (nx * cos(a) + Vector3.BACK * sin(a)) * (0.62 + 0.03 * sin(k * 1.57)))
			rings.append(ring)
		for m in seg:
			for v: Vector3 in [rings[0][m], rings[0][m + 1], rings[1][m], rings[0][m + 1], rings[1][m + 1], rings[1][m]]:
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	var am := mat(col, 0.42)
	am.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add(st.commit(), am, Vector3.ZERO, root)
	for sd: float in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = text
		l.font_size = 220
		l.outline_size = 0
		l.pixel_size = 0.0052
		l.shaded = true
		l.double_sided = false
		l.position = Vector3(0, 6.0, 0.70 * sd)
		if sd < 0.0:
			l.rotation.y = PI
		root.add_child(l)


func _build_start() -> void:
	banner("СТАРТ", 13.0, 16.0, terrain.center_x(16.0), Color(0.03, 0.16, 0.50))
	cabin(-15.0, 2.0, 0.5, 6.0, 5.0)
	# Оградительные флажки
	for sd: float in [-1.0, 1.0]:
		for i in 7:
			var p := ground(sd * (6.8 + i * 0.12), 14.0 - i * 3.0)
			var r := Node3D.new()
			r.position = p
			add_child(r)
			_cyl(0.025, 0.025, 1.3, mat(Color(0.95, 0.45, 0.02), 0.5), Vector3(0, 0.6, 0), r, 8)


func _build_finish() -> void:
	var f: float = terrain.FINISH
	banner("ФИНИШ", 20.0, f, terrain.center_x(f), Color(0.72, 0.03, 0.05))
	var red := mat(Color(0.75, 0.05, 0.05), 0.8)
	_box(Vector3(18, 0.02, 0.6), red, ground(0, f) + Vector3(0, 0.02, 0), self)
	# Деревня у подножия
	for c: Array in [[-58.0, 40.0, 0.7, 13.0, 9.0], [-70.0, 78.0, 0.9, 9.0, 8.0], [60.0, 52.0, -0.6, 11.0, 8.0], [72.0, 95.0, -0.9, 9.0, 7.0], [-30.0, 142.0, 0.2, 12.0, 8.0], [28.0, 148.0, -0.15, 15.0, 9.0], [0.0, 175.0, 0.0, 10.0, 8.0], [-80.0, 125.0, 0.8, 10.0, 8.0]]:
		cabin(c[0], f + c[1], c[2], c[3], c[4])


func cabin(x: float, s: float, rot: float, w: float, d: float) -> void:
	var root := Node3D.new()
	root.position = ground(x, s) - Vector3(0, 0.3, 0)
	root.rotation.y = rot
	add_child(root)
	var wood := mat(Color(0.23, 0.12, 0.06), 0.85)
	var wood2 := mat(Color(0.12, 0.065, 0.035), 0.85)
	var stone := mat(Color(0.30, 0.29, 0.28), 0.95)
	var snow := mat(Color(0.90, 0.93, 0.97), 0.85)
	var glass := mat(Color(1.0, 0.66, 0.28), 0.2, 0.0, 1.4)
	var h := 3.0 if w < 8.0 else 5.4
	_box(Vector3(w + 0.3, 1.6, d + 0.3), stone, Vector3(0, 0.0, 0), root)
	var n := int(h / 0.26)
	for i in n:
		_box(Vector3(w, 0.235, d), wood if i % 2 == 0 else wood2, Vector3(0, 0.9 + i * 0.26, 0), root)
	var top := 0.8 + n * 0.26
	# Фронтоны
	var pr := PrismMesh.new()
	pr.size = Vector3(d, d * 0.36, w)
	var g := _add(pr, wood2, Vector3(0, top + d * 0.18, 0), root)
	g.rotation.y = PI / 2.0
	# Скаты со снегом
	var ang := atan(0.72)
	var ln := d * 0.5 / cos(ang) + 1.0
	for sd: float in [-1.0, 1.0]:
		var piv := Node3D.new()
		piv.position = Vector3(0, top + d * 0.36 + 0.08, 0)
		piv.rotation.x = ang * sd
		root.add_child(piv)
		_box(Vector3(w + 1.8, 0.14, ln), wood2, Vector3(0, 0, sd * ln * 0.5), piv)
		_box(Vector3(w + 1.7, 0.42, ln - 0.05), snow, Vector3(0, 0.27, sd * (ln * 0.5 - 0.02)), piv)
	_box(Vector3(0.9, 2.0, 0.9), stone, Vector3(w * 0.28, top + d * 0.36 + 0.4, d * 0.1), root)
	_box(Vector3(1.0, 0.2, 1.0), snow, Vector3(w * 0.28, top + d * 0.36 + 1.5, d * 0.1), root)
	# Окна и дверь
	for fl in (1 if h < 4.0 else 2):
		for i in int(w / 2.6):
			var wx := (i - (int(w / 2.6) - 1) * 0.5) * 2.5
			for sd: float in [-1.0, 1.0]:
				if fl == 0 and i == 0 and sd > 0.0:
					_box(Vector3(1.1, 2.1, 0.12), wood2, Vector3(wx, 1.85, d * 0.5 * sd), root)
					continue
				var p := Vector3(wx, 2.2 + fl * 2.6, d * 0.5 * sd)
				_box(Vector3(1.25, 1.25, 0.10), mat(Color(0.85, 0.83, 0.78), 0.7), p, root)
				_box(Vector3(1.05, 1.05, 0.14), glass, p, root)
				_box(Vector3(0.06, 1.05, 0.17), wood2, p, root)
				_box(Vector3(1.4, 0.10, 0.28), snow, p - Vector3(0, 0.66, 0), root)
	terrain.add_obstacle(x, -s, minf(w, d) * 0.55, root.position.y + top + 3.0)


func _build_markers() -> void:
	# Вешки по краям трассы: оранжевые верхушки
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var c := CylinderMesh.new()
	c.bottom_radius = 0.035
	c.top_radius = 0.035
	c.height = 1.0
	c.radial_segments = 8
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.6
	c.material = m
	mm.mesh = c
	var tf: Array = []
	var s := 40.0
	while s < terrain.FINISH - 10.0:
		for sd: float in [-1.0, 1.0]:
			var x: float = terrain.center_x(s) + sd * (terrain.half_width(s) + 1.0)
			var p := ground(x, s)
			tf.append([Transform3D(Basis.from_scale(Vector3(1, 1.4, 1)), p + Vector3(0, 0.6, 0)), Color(0.06, 0.06, 0.07)])
			tf.append([Transform3D(Basis.from_scale(Vector3(1.15, 0.45, 1.15)), p + Vector3(0, 1.5, 0)), Color(1.0, 0.32, 0.02)])
		s += 25.0
	mm.instance_count = tf.size()
	for i in tf.size():
		mm.set_instance_transform(i, tf[i][0])
		mm.set_instance_color(i, tf[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)


func _build_lift() -> void:
	var x: float = terrain.LIFT_X
	var steel := mat(Color(0.36, 0.40, 0.43), 0.5, 0.5)
	var cable_m := mat(Color(0.04, 0.04, 0.045), 0.6)
	var s := 30.0
	var s_end: float = terrain.FINISH + 30.0
	var tops: Array = []
	while s <= s_end:
		var p := ground(x, s)
		var h := 11.5
		tops.append(Vector3(x, p.y + h, -s))
		_cyl(0.42, 0.28, h + 1.0, steel, p + Vector3(0, h * 0.5 - 0.5, 0), self, 14)
		_box(Vector3(6.4, 0.34, 0.34), steel, p + Vector3(0, h + 0.2, 0), self)
		_box(Vector3(1.6, 0.8, 1.6), mat(Color(0.5, 0.5, 0.5), 0.95), p, self)
		for sd: float in [-1.0, 1.0]:
			_box(Vector3(0.18, 0.28, 2.6), cable_m, p + Vector3(sd * 2.9, h - 0.02, 0), self)
		terrain.add_obstacle(x, -s, 0.42, p.y + h)
		s += (s_end - 30.0) / 24.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lines := [[], []]
	for k in 2:
		var ox := -2.9 if k == 0 else 2.9
		for i in tops.size() - 1:
			for j in 10:
				var t := j / 10.0
				var v: Vector3 = (tops[i] as Vector3).lerp(tops[i + 1], t)
				lines[k].append(v + Vector3(ox, -4.0 * t * (1.0 - t) * 2.2, 0))
		lines[k].append((tops[-1] as Vector3) + Vector3(ox, 0, 0))
		for i in lines[k].size() - 1:
			var a: Vector3 = lines[k][i]
			var b: Vector3 = lines[k][i + 1]
			for w: Vector3 in [Vector3(0.03, 0, 0), Vector3(0, 0.03, 0)]:
				for v: Vector3 in [a - w, b - w, b + w, a - w, b + w, a + w]:
					st.set_normal(Vector3.UP)
					st.add_vertex(v)
	cable_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cm := _add(st.commit(), cable_m, Vector3.ZERO, self)
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Кресла едут по кругу
	lines[1].reverse()
	_chair_path = PackedVector3Array(lines[0] + lines[1] + [lines[0][0]])
	_chair_cum.append(0.0)
	for i in _chair_path.size() - 1:
		_chair_len += _chair_path[i].distance_to(_chair_path[i + 1])
		_chair_cum.append(_chair_len)
	var cs := SurfaceTool.new()
	cs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in [[Vector3(0.06, 2.3, 0.06), Vector3(0, -1.1, 0)], [Vector3(2.1, 0.07, 0.5), Vector3(0, -2.35, 0.1)], [Vector3(2.1, 0.6, 0.06), Vector3(0, -2.0, -0.18)], [Vector3(2.0, 0.04, 0.04), Vector3(0, -1.95, 0.42)], [Vector3(0.05, 0.05, 0.6), Vector3(-1.0, -1.95, 0.12)], [Vector3(0.05, 0.05, 0.6), Vector3(1.0, -1.95, 0.12)], [Vector3(1.8, 0.04, 0.04), Vector3(0, -2.95, 0.42)]]:
		var bm := BoxMesh.new()
		bm.size = b[0]
		cs.append_from(bm, 0, Transform3D(Basis.IDENTITY, b[1]))
	var chair := cs.commit()
	chair.surface_set_material(0, mat(Color(0.10, 0.12, 0.15), 0.5, 0.3))
	_chairs = MultiMesh.new()
	_chairs.transform_format = MultiMesh.TRANSFORM_3D
	_chairs.mesh = chair
	_chairs.instance_count = int(_chair_len / 38.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _chairs
	add_child(mi)


func _process(dt: float) -> void:
	_t += dt
	if _chairs:
		var seg := 0
		for i in _chairs.instance_count:
			var d := fmod(float(i) * _chair_len / _chairs.instance_count + _t * 3.0, _chair_len)
			seg = _chair_cum.bsearch(d) - 1
			seg = clampi(seg, 0, _chair_path.size() - 2)
			var a := _chair_path[seg]
			var b := _chair_path[seg + 1]
			var p := a.lerp(b, (d - _chair_cum[seg]) / maxf(_chair_cum[seg + 1] - _chair_cum[seg], 0.01))
			var sw := sin(_t * 0.9 + i * 1.7) * 0.035
			_chairs.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 0.0 if b.z > a.z else PI) * Basis(Vector3.RIGHT, sw), p))
	for g: Dictionary in gates:
		for p: Dictionary in g.poles:
			if absf(p.a) > 0.001 or absf(p.v) > 0.01:
				p.v += (-p.a * 60.0 - p.v * 4.0) * dt
				p.a = clampf(p.a + p.v * dt, -0.9, 1.35)
				p.n.basis = Basis(p.dir, p.a)
