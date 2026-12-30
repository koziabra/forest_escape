extends Node3D
# Гора: сетка высот, трасса, трамплины, лес, камни, дальние хребты.
# Склон идёт вдоль -Z. Координата s = -z: метры вниз от старта.

const CELL := 2.0
const NX := 301
const NZ := 1551
const X0 := -300.0
const S0 := -120.0
const FINISH := 2600.0
const CH := 50              # клеток в одном куске меша
const LIFT_X := 165.0       # линия кресельной канатки
const KICKERS := [430.0, 940.0, 1720.0, 2230.0]
const KICK_LEN := 13.0
const KICK_H := 1.7

var heights := PackedFloat32Array()
var normals := PackedVector3Array()
var drop := PackedFloat32Array()     # перепад высоты вдоль склона
var n_broad := FastNoiseLite.new()
var n_mid := FastNoiseLite.new()
var n_small := FastNoiseLite.new()
var n_ice := FastNoiseLite.new()
var n_wood := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()

var obstacles := {}                  # Vector2i -> Array[Vector4(x, z, радиус, верх)]
var detail_normal: Texture2D
var detail_noise: Texture2D
var snow_mat: ShaderMaterial
var fir_mat: ShaderMaterial
var lite := false                    # облегчённый режим (телефон / браузер)

signal progress(text: String, value: float)


func _setup_noise(n: FastNoiseLite, sd: int, freq: float, oct: int) -> void:
	n.seed = sd
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = oct


# ---------- Форма склона ----------

func center_x(s: float) -> float:
	var k := smoothstep(20.0, 260.0, s) * (1.0 - smoothstep(2330.0, 2600.0, s))
	return (45.0 * sin(s / 210.0) + 14.0 * sin(s / 93.0 + 1.3)) * k


func half_width(s: float) -> float:
	return 25.0 + 7.0 * sin(s / 300.0 + 2.0) + 16.0 * smoothstep(2480.0, 2640.0, s)


func _grade(s: float) -> float:
	if s < -18.0:
		return lerpf(0.42, 0.05, smoothstep(-45.0, -18.0, s))
	var g := 0.27 + 0.07 * sin(s / 170.0) + 0.045 * sin(s / 67.0 + 1.0)
	g += 0.17 * smoothstep(1230.0, 1300.0, s) * (1.0 - smoothstep(1460.0, 1560.0, s))
	g = lerpf(0.05, g, smoothstep(4.0, 45.0, s))
	g = lerpf(g, 0.05, smoothstep(FINISH - 90.0, FINISH + 20.0, s))
	return lerpf(g, -0.10, smoothstep(FINISH + 90.0, FINISH + 190.0, s))


func _raw_height(x: float, s: float) -> float:
	var iz := int(round((s - S0) / CELL))
	var y := -drop[iz]
	var calm := smoothstep(20.0, 120.0, s) * (1.0 - smoothstep(FINISH - 120.0, FINISH - 20.0, s))
	var d := absf(x - center_x(s)) - half_width(s)
	var off := smoothstep(0.0, 28.0, d)
	y += n_broad.get_noise_2d(x, s) * 9.0 * calm
	y += n_mid.get_noise_2d(x * 0.6, s) * lerpf(1.1, 4.2, off) * lerpf(calm, 1.0, off)
	y += n_small.get_noise_2d(x, s) * 0.55 * off
	if d > 0.0:
		y += 0.05 * d + 0.0011 * d * d
	# Трамплины: разбег, стол, приземление
	for k: float in KICKERS:
		var t := s - (k - KICK_LEN)
		if t > 0.0 and t < KICK_LEN + 4.0:
			var side := absf(x - center_x(s))
			var w := 1.0 - smoothstep(4.0, 7.0, side)
			var p := t / KICK_LEN
			y += w * KICK_H * (p * p if p <= 1.0 else maxf(0.0, 1.0 - (t - KICK_LEN) / 4.0))
	return y


func groom_at(x: float, s: float) -> float:
	return 1.0 - smoothstep(-1.0, 1.5, absf(x - center_x(s)) - half_width(s))


func ice_at(x: float, s: float) -> float:
	var g := groom_at(x, s)
	if g <= 0.0:
		return 0.0
	return g * smoothstep(0.32, 0.5, n_ice.get_noise_2d(x, s)) * smoothstep(300.0, 400.0, s) * (1.0 - smoothstep(FINISH - 100.0, FINISH, s))


func wood_at(x: float, s: float) -> float:
	var d := absf(x - center_x(s)) - half_width(s)
	if d < 5.0 or absf(x - LIFT_X) < 9.0:
		return 0.0
	var line := smoothstep(150.0, 750.0, s + n_wood.get_noise_2d(x + 900.0, s) * 260.0)
	var clump := smoothstep(-0.32, 0.18, n_wood.get_noise_2d(x, s))
	return line * clump * smoothstep(5.0, 16.0, d) * (1.0 - smoothstep(FINISH + 40.0, FINISH + 90.0, s) * (1.0 - smoothstep(60.0, 90.0, absf(x))))


# ---------- Быстрые выборки для физики ----------

func height(x: float, z: float) -> float:
	var fx := clampf((x - X0) / CELL, 0.0, NX - 1.001)
	var fz := clampf((-z - S0) / CELL, 0.0, NZ - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * NX + ix
	return lerpf(lerpf(heights[i], heights[i + 1], tx), lerpf(heights[i + NX], heights[i + NX + 1], tx), tz)


func normal(x: float, z: float) -> Vector3:
	var fx := clampf((x - X0) / CELL, 0.0, NX - 1.001)
	var fz := clampf((-z - S0) / CELL, 0.0, NZ - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * NX + ix
	return normals[i].lerp(normals[i + 1], tx).lerp(normals[i + NX].lerp(normals[i + NX + 1], tx), tz).normalized()


# ---------- Построение ----------

func build(is_lite: bool) -> void:
	lite = is_lite
	_setup_noise(n_broad, 11, 1.0 / 260.0, 2)
	_setup_noise(n_mid, 23, 1.0 / 55.0, 3)
	_setup_noise(n_small, 37, 1.0 / 11.0, 2)
	_setup_noise(n_ice, 41, 1.0 / 46.0, 2)
	_setup_noise(n_wood, 53, 1.0 / 95.0, 3)
	_setup_noise(n_ridge, 67, 1.0 / 2600.0, 6)
	n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n_ridge.fractal_gain = 0.36

	progress.emit("Рельеф горы…", 0.05)
	drop.resize(NZ)
	var acc := 0.0
	for i in NZ:
		drop[i] = acc
		acc += _grade(S0 + i * CELL) * CELL
	var zero := drop[int(-S0 / CELL)]
	for i in NZ:
		drop[i] -= zero

	var rows: Array = []
	rows.resize(NZ)
	await _parallel(NZ, func(iz: int) -> void:
		var row := PackedFloat32Array()
		row.resize(NX)
		for ix in NX:
			row[ix] = _raw_height(X0 + ix * CELL, S0 + iz * CELL)
		rows[iz] = row)
	for r: PackedFloat32Array in rows:
		heights.append_array(r)
	await _parallel(NZ, func(iz: int) -> void:
		var row := PackedVector3Array()
		row.resize(NX)
		for ix in NX:
			var xa := maxi(ix - 1, 0)
			var xb := mini(ix + 1, NX - 1)
			var za := maxi(iz - 1, 0)
			var zb := mini(iz + 1, NZ - 1)
			var dx := (heights[iz * NX + xb] - heights[iz * NX + xa]) / ((xb - xa) * CELL)
			var ds := (heights[zb * NX + ix] - heights[za * NX + ix]) / ((zb - za) * CELL)
			row[ix] = Vector3(-dx, 1.0, ds).normalized()
		rows[iz] = row)
	for r: PackedVector3Array in rows:
		normals.append_array(r)

	progress.emit("Снежные текстуры…", 0.25)
	await _make_textures()
	snow_mat = ShaderMaterial.new()
	snow_mat.shader = load("res://shaders/snow.gdshader")
	snow_mat.set_shader_parameter("detail_normal", detail_normal)
	snow_mat.set_shader_parameter("detail_noise", detail_noise)

	progress.emit("Склон…", 0.4)
	await _build_chunks()
	progress.emit("Горные хребты…", 0.6)
	await get_tree().process_frame
	await _build_far()
	progress.emit("Еловый лес…", 0.75)
	await get_tree().process_frame
	_build_forest()
	_build_rocks()


func _parallel(count: int, fn: Callable) -> void:
	var id := WorkerThreadPool.add_group_task(fn, count)
	while not WorkerThreadPool.is_group_task_completed(id):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(id)


func _make_textures() -> void:
	var fn := FastNoiseLite.new()
	fn.seed = 5
	fn.frequency = 0.012
	fn.fractal_octaves = 5
	var size := 512 if lite else 1024
	var img := fn.get_seamless_image(size, size)
	await get_tree().process_frame
	img.generate_mipmaps()
	detail_noise = ImageTexture.create_from_image(img)
	var nimg := fn.get_seamless_image(size, size)
	nimg.convert(Image.FORMAT_RGBA8)
	nimg.bump_map_to_normal_map(6.0)
	nimg.generate_mipmaps(true)
	detail_normal = ImageTexture.create_from_image(nimg)


func _build_chunks() -> void:
	var cx := (NX - 1) / CH
	var cz := (NZ - 1) / CH
	var lod_dist := 260.0 if lite else 460.0
	var out: Array = []
	out.resize(cx * cz * 2)
	await _parallel(cx * cz * 2, func(i: int) -> void:
		var c := i / 2
		out[i] = _chunk_arrays(c % cx, c / cx, 1 if i % 2 == 0 else 5))
	for i in out.size():
		var c := i / 2
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out[i])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = snow_mat
		mi.position = Vector3(X0 + (c % cx) * CH * CELL, 0, -(S0 + (c / cx) * CH * CELL))
		if i % 2 == 0:
			mi.visibility_range_end = lod_dist
		else:
			mi.visibility_range_begin = lod_dist
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _chunk_arrays(cx: int, cz: int, step: int) -> Array:
	var n := CH / step + 1
	var verts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			var gx := cx * CH + i * step
			var gz := cz * CH + j * step
			var g := gz * NX + gx
			var x := X0 + gx * CELL
			var s := S0 + gz * CELL
			verts.append(Vector3(i * step * CELL, heights[g], -j * step * CELL))
			nrm.append(normals[g])
			col.append(Color(groom_at(x, s), ice_at(x, s), wood_at(x, s)))
			uv.append(Vector2(x - center_x(s), s))
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array([a, a + n, a + 1, a + 1, a + n, a + n + 1])
	# «Юбка» по краям, чтобы не было щелей между уровнями детализации
	var ring := PackedInt32Array()
	for i in n - 1: ring.append(i)
	for j in n - 1: ring.append(j * n + n - 1)
	for i in n - 1: ring.append((n - 1) * n + n - 1 - i)
	for j in n - 1: ring.append((n - 1 - j) * n)
	var base := verts.size()
	for r in ring:
		verts.append(verts[r] - Vector3(0, 3.0, 0))
		nrm.append(nrm[r])
		col.append(col[r])
		uv.append(uv[r])
	for k in ring.size():
		var k2 := (k + 1) % ring.size()
		idx.append_array([ring[k], ring[k2], base + k, ring[k2], base + k2, base + k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


func _far_height(x: float, s: float) -> float:
	var s_end := S0 + (NZ - 1) * CELL
	var ex := maxf(absf(x) - 300.0, 0.0)
	var up := maxf(S0 - s, 0.0)
	var down := maxf(s - s_end, 0.0)
	var y := height(clampf(x, -299.0, 299.0), -clampf(s, S0 + 1.0, s_end - 1.0))
	var inside := smoothstep(0.0, 70.0, 300.0 - absf(x)) * smoothstep(0.0, 70.0, s - S0) * smoothstep(0.0, 70.0, s_end - s)
	y -= 30.0 * inside
	var valley := -drop[NZ - 1] - 60.0
	# Боковые отроги постепенно спускаются в долину
	y = lerpf(y, valley, smoothstep(500.0, 2600.0, ex) * 0.75)
	y = lerpf(y, valley, smoothstep(0.0, 900.0, down))
	y += minf(up, 900.0) * 0.38
	var r := n_ridge.get_noise_2d(x, s) * 0.5 + 0.5
	var m := maxf(smoothstep(60.0, 2600.0, ex), smoothstep(100.0, 1500.0, up))
	m = maxf(m * (1.0 - smoothstep(0.0, 1200.0, down) * 0.8), smoothstep(1700.0, 4600.0, down))
	return y + pow(r, 1.35) * 1450.0 * m


func _build_far() -> void:
	var step := 100.0 if lite else 62.5
	var nx := int(15000.0 / step) + 1
	var rows: Array = []
	rows.resize(nx)
	await _parallel(nx, func(j: int) -> void:
		var row := PackedVector3Array()
		for i in nx:
			var x := -7500.0 + i * step
			var s := -4500.0 + j * step
			row.append(Vector3(x, _far_height(x, s), -s))
		rows[j] = row)
	var verts := PackedVector3Array()
	for r: PackedVector3Array in rows:
		verts.append_array(r)
	var nrm := PackedVector3Array()
	nrm.resize(verts.size())
	var idx := PackedInt32Array()
	for j in nx:
		for i in nx:
			var l := verts[j * nx + maxi(i - 1, 0)]
			var r := verts[j * nx + mini(i + 1, nx - 1)]
			var u := verts[maxi(j - 1, 0) * nx + i]
			var d := verts[mini(j + 1, nx - 1) * nx + i]
			nrm[j * nx + i] = (r - l).cross(d - u).normalized()
			if i < nx - 1 and j < nx - 1:
				var a := j * nx + i
				idx.append_array([a, a + nx, a + 1, a + 1, a + nx, a + nx + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/mountains.gdshader")
	mat.set_shader_parameter("detail_normal", detail_normal)
	mat.set_shader_parameter("detail_noise", detail_noise)
	mat.set_shader_parameter("valley_y", -drop[NZ - 1] - 60.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ---------- Лес ----------

func _needle_texture() -> ImageTexture:
	# Рисуем еловую лапу: стебель, веточки, иголки. Синий канал — где лежит снег.
	var sz := 256
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.1, 0.3, 0.1, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var draw := func(a: Vector2, b: Vector2, c: Color, w: int) -> void:
		var n := int(a.distance_to(b)) + 1
		for i in n + 1:
			var p := a.lerp(b, float(i) / n)
			for ox in w:
				for oy in w:
					var px := int(p.x) + ox
					var py := int(p.y) + oy
					if px >= 0 and px < sz and py >= 0 and py < sz:
						img.set_pixel(px, py, c)
	for k in 46:
		var t := k / 46.0
		var side := 1.0 if k % 2 == 0 else -1.0
		var a := Vector2(4 + t * 236, 128)
		var ln := (1.0 - pow(t, 1.6)) * 118.0 * rng.randf_range(0.78, 1.0) + 10.0
		var dir := Vector2(0.62, side).normalized()
		var tip := a + dir * ln
		draw.call(a, tip, Color(0.2, 0.25, 0.1, 1), 2)
		var m := int(ln / 2.6)
		for q in m:
			var p := a.lerp(tip, float(q) / m)
			for sd in [-1.0, 1.0]:
				var nd := dir.rotated(sd * rng.randf_range(0.5, 0.95))
				var g := rng.randf_range(0.2, 0.75)
				draw.call(p, p + nd * rng.randf_range(7, 13), Color(0.1, g, 0.12, 1), 1)
	# Снежные подушки
	for k in 210:
		var t := rng.randf()
		var ln := (1.0 - pow(t, 1.6)) * 92.0
		var c := Vector2(8 + t * 224, 128) + Vector2(0.55, 1.0 if rng.randf() < 0.5 else -1.0) * rng.randf() * ln
		var r := rng.randf_range(3.0, 8.5)
		for y in range(int(c.y - r), int(c.y + r) + 1):
			for x in range(int(c.x - r), int(c.x + r) + 1):
				if x >= 0 and x < sz and y >= 0 and y < sz and Vector2(x, y).distance_to(c) < r:
					img.set_pixel(x, y, Color(0.9, 0.6, 1.0, 1))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _fir_mesh(sd: int, whorls: int, per: int, slim: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for w in whorls:
		var t := float(w) / whorls
		var y := lerpf(0.10, 0.93, pow(t, 0.9))
		var ln := slim * (pow(1.0 - t, 0.85) * 0.92 + 0.10) * rng.randf_range(0.88, 1.1)
		var droop := lerpf(0.52, 0.10, t)
		var cnt := maxi(per - int(t * 2.0), 4)
		var a0 := rng.randf() * TAU
		for b in cnt:
			var ang := a0 + TAU * b / cnt + rng.randf_range(-0.25, 0.25)
			var l := ln * rng.randf_range(0.82, 1.14)
			var out := Vector3(cos(ang), 0, sin(ang))
			var side := Vector3(-out.z, 0, out.x)
			var p0 := Vector3(0, y + rng.randf_range(-0.012, 0.012), 0)
			var mid := p0 + out * l * 0.55 - Vector3(0, droop * l * 0.40, 0)
			var tip := p0 + out * l - Vector3(0, droop * l * 0.95, 0)
			var hw := l * 0.46 * (5.5 / cnt + 0.25)
			var pts := [p0, mid, tip]
			var us := [0.0, 0.55, 1.0]
			for sg: float in [-1.0, 1.0]:
				for seg in 2:
					var q := [[seg, 0], [seg + 1, 0], [seg + 1, 1], [seg, 0], [seg + 1, 1], [seg, 1]]
					for v: Array in q:
						var c: Vector3 = pts[v[0]]
						var e: float = v[1]
						var pos := c + side * sg * hw * e - Vector3(0, hw * 0.45 * e, 0)
						var nn: Vector3 = (out * 0.7 * us[v[0]] + Vector3.UP * 0.85 + side * sg * e * 0.6).normalized()
						st.set_normal(nn)
						st.set_uv(Vector2(us[v[0]], 0.5 + 0.5 * sg * e))
						st.set_color(Color(1.0 - us[v[0]], us[v[0]] * (0.4 + t), 0))
						st.add_vertex(pos)
	st.set_material(fir_mat)
	var mesh := st.commit()
	# Ствол
	var tr := CylinderMesh.new()
	tr.top_radius = 0.003
	tr.bottom_radius = 0.021
	tr.height = 1.0
	tr.radial_segments = 6
	tr.rings = 1
	var arr := tr.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in vs.size():
		vs[i].y += 0.46
	arr[Mesh.ARRAY_VERTEX] = vs
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.14, 0.10, 0.075)
	bark.roughness = 0.95
	mesh.surface_set_material(mesh.get_surface_count() - 1, bark)
	return mesh


func add_obstacle(x: float, z: float, r: float, top: float) -> void:
	var key := Vector2i(floori(x / 8.0), floori(z / 8.0))
	if not obstacles.has(key):
		obstacles[key] = []
	obstacles[key].append(Vector4(x, z, r, top))


func hit_obstacle(p: Vector3, r: float) -> Vector4:
	var kx := floori(p.x / 8.0)
	var kz := floori(p.z / 8.0)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: Variant = obstacles.get(Vector2i(kx + dx, kz + dz))
			if list == null:
				continue
			for o: Vector4 in list:
				if p.y < o.w and Vector2(p.x - o.x, p.z - o.y).length_squared() < (o.z + r) * (o.z + r):
					return o
	return Vector4.ZERO


func _spawn_multi(groups: Dictionary, meshes: Array, near_end: float, far_mesh: Array, shadows: bool) -> void:
	# groups: Vector3i(кусок x, кусок z, вариант) -> Array[Transform3D]
	for key: Vector3i in groups:
		var list: Array = groups[key]
		var origin := Vector3(X0 + (key.x + 0.5) * 100.0, 0, -(S0 + (key.y + 0.5) * 100.0))
		origin.y = height(origin.x, origin.z)
		for lod in 2:
			if lod == 1 and far_mesh.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[key.z] if lod == 0 else far_mesh[key.z]
			mm.instance_count = list.size()
			for i in list.size():
				var t: Transform3D = list[i]
				mm.set_instance_transform(i, Transform3D(t.basis, t.origin - origin))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.position = origin
			if lod == 0:
				mi.visibility_range_end = near_end
			else:
				mi.visibility_range_begin = near_end
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)


func _build_forest() -> void:
	fir_mat = ShaderMaterial.new()
	fir_mat.shader = load("res://shaders/fir.gdshader")
	fir_mat.set_shader_parameter("albedo_tex", _needle_texture())
	var near := [_fir_mesh(1, 17, 8, 0.21), _fir_mesh(2, 15, 8, 0.27), _fir_mesh(3, 19, 7, 0.17)]
	var far := [_fir_mesh(1, 8, 5, 0.21), _fir_mesh(2, 7, 5, 0.27), _fir_mesh(3, 9, 4, 0.17)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var groups := {}
	var step := 9.5 if lite else 6.6
	var s := S0 + 30.0
	while s < S0 + (NZ - 1) * CELL - 5.0:
		var gx := X0 + 5.0
		while gx < -X0 - 5.0:
			var x := gx + rng.randf_range(-0.45, 0.45) * step
			var z := -(s + rng.randf_range(-0.45, 0.45) * step)
			gx += step
			if rng.randf() > wood_at(x, -z) * 0.72:
				continue
			if normal(x, z).y < 0.76:
				continue
			var h := lerpf(3.0, 14.0, pow(rng.randf(), 0.8)) * lerpf(0.55, 1.15, smoothstep(200.0, 1300.0, -z))
			var y := height(x, z)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(h * rng.randf_range(0.88, 1.1), h, h * rng.randf_range(0.88, 1.1)))
			b = Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf() * 0.05) * b
			var key := Vector3i(int((x - X0) / 100.0), int((-z - S0) / 100.0), rng.randi() % 3)
			if not groups.has(key):
				groups[key] = []
			groups[key].append(Transform3D(b, Vector3(x, y - 0.15, z)))
			add_obstacle(x, z, 0.05 + h * 0.021, y + h)
		s += step
	_spawn_multi(groups, near, 95.0 if lite else 170.0, far, true)


func _build_rocks() -> void:
	var meshes: Array = []
	var rn := FastNoiseLite.new()
	rn.frequency = 0.9
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/rock.gdshader")
	mat.set_shader_parameter("detail_noise", detail_noise)
	for k in 3:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 20
		sm.rings = 12
		var arr := sm.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			var v := vs[i]
			var q := v.snapped(Vector3.ONE * 0.45)
			vs[i] = v.lerp(q, 0.4) * (1.0 + 0.55 * rn.get_noise_3d(v.x + k * 9.0, v.y, v.z)) * Vector3(1.0, 0.75, 0.85)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i: int in arr[Mesh.ARRAY_INDEX]:
			st.set_smooth_group(0)
			st.add_vertex(vs[i])
		st.generate_normals()
		st.set_material(mat)
		meshes.append(st.commit())
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var groups := {}
	for i in 520:
		var s := rng.randf_range(-80.0, FINISH - 80.0)
		var x := rng.randf_range(-290.0, 290.0)
		var d := absf(x - center_x(s)) - half_width(s)
		if d < 7.0 or absf(x - LIFT_X) < 8.0:
			continue
		var r := lerpf(0.4, 2.6, pow(rng.randf(), 3.0)) * lerpf(1.6, 0.8, smoothstep(100.0, 800.0, s))
		var y := height(x, -s)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, r * rng.randf_range(0.7, 1.1), r))
		var key := Vector3i(int((x - X0) / 100.0), int((s - S0) / 100.0), i % 3)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(Transform3D(b, Vector3(x, y + r * 0.12, -s)))
		add_obstacle(x, -s, r * 0.75, y + r * 0.7)
	_spawn_multi(groups, meshes, 0.0, [], true)
