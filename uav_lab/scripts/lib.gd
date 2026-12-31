extends RefCounted
## Общие заготовки: материалы, меши, звук

static var _mc := {}

static func tex(n: String) -> Texture2D:
	return load("res://assets/%s.png" % n)

static func snd(n: String, looped := false) -> AudioStreamWAV:
	var a: AudioStreamWAV = load("res://assets/%s.wav" % n)
	if looped:
		a.loop_mode = AudioStreamWAV.LOOP_FORWARD
		a.loop_begin = 0
		a.loop_end = int(a.get_length() * a.mix_rate)
	return a

## Материал с текстурой в мировых координатах (трипланарно)
static func mat(t: String, col: Color, rough: float, metal: float, scale: float, world := false) -> StandardMaterial3D:
	var key := "%s%s%s%s%s%s" % [t, col, rough, metal, scale, world]
	if _mc.has(key): return _mc[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if t != "":
		m.albedo_texture = tex(t)
		m.normal_enabled = true
		m.normal_texture = tex(t + "_n")
		m.uv1_triplanar = true
		m.uv1_world_triplanar = world
		m.uv1_scale = Vector3.ONE * scale
	_mc[key] = m
	return m

static func glow(col: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	return m

static func add(parent: Node3D, mesh: Mesh, m: Material, p := Vector3.ZERO, r := Vector3.ZERO) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = m
	i.position = p
	i.rotation_degrees = r
	parent.add_child(i)
	return i

static func box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b

static func cyl(r1: float, r2: float, h: float, seg := 20) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r2
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func tor(a: float, b: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = a
	t.outer_radius = b
	t.rings = 28
	t.ring_segments = 10
	return t

## Коробка со скошенными гранями: ловит блики, выглядит как настоящая деталь
static func bevel(x: float, y: float, z: float, c: float) -> ArrayMesh:
	c = minf(c, minf(x, minf(y, z)) * 0.45)
	var r := func(sx: float, sz: float, yy: float) -> PackedVector3Array:
		var a := PackedVector3Array()
		var hx := x * 0.5 - sx
		var hz := z * 0.5 - sz
		for q in [[1, -1], [1, 1], [-1, 1], [-1, -1]]:
			var p1 := Vector3(q[0] * hx, yy, q[1] * (hz - c))
			var p2 := Vector3(q[0] * (hx - c), yy, q[1] * hz)
			if q[0] * q[1] > 0:
				a.append(p1); a.append(p2)
			else:
				a.append(p2); a.append(p1)
		return a
	var h := y * 0.5
	return loft([r.call(c, c, -h), r.call(0.0, 0.0, -h + c), r.call(0.0, 0.0, h - c), r.call(c, c, h)], false)

## Поверхность по сечениям (кольцам точек)
static func loft(rings: Array, smooth := true, caps := true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0 if smooth else -1)
	var n: int = rings[0].size()
	# автоматическая ориентация граней наружу по знаку объёма
	var c0 := Vector3.ZERO
	for v: Vector3 in rings[0]: c0 += v / n
	var c1 := Vector3.ZERO
	for v: Vector3 in rings[-1]: c1 += v / n
	var org := (c0 + c1) * 0.5
	var vol := 0.0
	for i in rings.size() - 1:
		for k in n:
			var l := (k + 1) % n
			vol += (rings[i][k] - org).dot((rings[i + 1][k] - org).cross(rings[i + 1][l] - org))
			vol += (rings[i][k] - org).dot((rings[i + 1][l] - org).cross(rings[i][l] - org))
	if vol > 0.0:
		rings = rings.duplicate()
		rings.reverse()
	for i in rings.size() - 1:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		for k in n:
			var l := (k + 1) % n
			for v: Vector3 in [a[k], b[k], b[l], a[k], b[l], a[l]]:
				st.set_uv(Vector2(v.x + v.z, v.y + v.z))
				st.add_vertex(v)
	if caps:
		st.set_smooth_group(-1)
		for e in 2:
			var r: PackedVector3Array = rings[0] if e == 0 else rings[-1]
			var c := Vector3.ZERO
			for v in r: c += v / n
			for k in n:
				var l := (k + 1) % n
				for v: Vector3 in ([c, r[k], r[l]] if e == 0 else [c, r[l], r[k]]):
					st.set_uv(Vector2(v.x, v.z))
					st.add_vertex(v)
	st.generate_normals()
	return st.commit()

## Тело вращения вдоль оси Z: профиль [z, радиус]
static func lathe(pts: Array, seg := 24, sy := 1.0) -> ArrayMesh:
	var rings := []
	for p in pts:
		var a := PackedVector3Array()
		for k in seg:
			var t := TAU * k / seg
			a.append(Vector3(cos(t) * p[1], sin(t) * p[1] * sy, p[0]))
		rings.append(a)
	return loft(rings)

## Профиль крыла NACA: точки по контуру, хорда вдоль +Z, носик в -0.25*c
static func airfoil(c: float, th: float, cam: float, from := 0.0, to := 1.0, n := 12) -> PackedVector3Array:
	var up := []
	var dn := []
	for i in n + 1:
		var x := lerpf(from, to, 0.5 - 0.5 * cos(PI * i / n))
		var yt := 5.0 * th * (0.2969 * sqrt(x) - 0.126 * x - 0.3516 * x * x + 0.2843 * x * x * x - 0.1036 * x * x * x * x)
		var yc := 4.0 * cam * x * (1.0 - x)
		up.append(Vector3(0, (yc + yt) * c, (x - 0.25) * c))
		dn.append(Vector3(0, (yc - yt) * c - 0.0004, (x - 0.25) * c))
	var a := PackedVector3Array(up)
	dn.reverse()
	a.append_array(PackedVector3Array(dn))
	return a

static func wing(p0: Vector3, c0: float, p1: Vector3, c1: float, th: float, cam: float, from := 0.0, to := 1.0, up := Vector3.UP) -> ArrayMesh:
	var rings := []
	var steps := 5
	for i in steps + 1:
		var f := float(i) / steps
		var r := airfoil(lerpf(c0, c1, f), th, cam, from, to)
		var o := p0.lerp(p1, f)
		for k in r.size():
			r[k] = o + up * r[k].y + Vector3(0, 0, r[k].z)
		rings.append(r)
	return loft(rings)

## Лопасть с круткой; вращение вокруг +Y против часовой стрелки
static func blade(R: float, pitch: float, blades: int, width := 1.0) -> ArrayMesh:
	var rings := []
	var n := 12
	for i in n + 1:
		var f := lerpf(0.1, 1.0, float(i) / n)
		var r := f * R
		var c := R * 0.21 * width * (0.45 + 1.7 * f * (1.0 - f) * 1.6) * sqrt(maxf(1.0 - pow(f, 7.0), 0.03)) * pow(2.0 / blades, 0.15)
		var a := atan2(pitch, TAU * maxf(r, R * 0.18))
		var ring := PackedVector3Array()
		for q in [[-.5, 0.0], [-.3, .09], [0.0, .11], [.5, .0], [0.0, .0], [-.3, -.01]]:
			var u: float = q[0] * c
			var v: float = q[1] * c
			# передняя кромка смотрит в -z (для вращения против часовой при x>0)
			ring.append(Vector3(r, -sin(a) * u + cos(a) * v, cos(a) * u + sin(a) * v))
		rings.append(ring)
	return loft(rings)
