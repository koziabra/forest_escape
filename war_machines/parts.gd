extends RefCounted
## Каталог деталей: параметры (СИ: кг, Вт, Н, м) и внешний вид.
## Сетка: 1 клетка = 1 метр. Вперёд — это -Z, вправо +X.

const CATS := ["Корпус", "Ходовая", "Двигатели", "Авиация", "Оружие"]

## mass — масса, brk — скорость удара (м/с), при которой деталь отрывается,
## vol — вытесняемый объём (м³) для плавучести, cd — обтекаемость спереди.
const T := {
	"cockpit": {name = "Кабина", cat = 0, mass = 250.0, brk = 13.0, vol = 0.8, cd = 0.25, info = "Обязательна. Место водителя, одна на машину"},
	"frame": {name = "Рама", cat = 0, mass = 160.0, brk = 10.0, vol = 0.25, cd = 0.9, info = "Лёгкий стальной каркас"},
	"armor": {name = "Броня", cat = 0, mass = 900.0, brk = 18.0, vol = 0.95, cd = 0.9, info = "Тяжёлый бронеблок, самый прочный"},
	"wedge": {name = "Скос брони", cat = 0, mass = 500.0, brk = 17.0, vol = 0.5, cd = 0.35, rots = 8, info = "Наклонная броня, меньше сопротивление"},
	"alu": {name = "Фюзеляж", cat = 0, mass = 70.0, brk = 9.0, vol = 0.9, cd = 0.6, info = "Алюминий: для самолётов и вертолётов"},
	"nose": {name = "Обтекатель", cat = 0, mass = 40.0, brk = 8.0, vol = 0.4, cd = 0.12, rots = 4, info = "Конус: сильно снижает сопротивление воздуха"},
	"ponton": {name = "Поплавок", cat = 0, mass = 45.0, brk = 9.0, vol = 1.0, cd = 0.5, info = "Пустой внутри, держит на воде почти тонну"},
	"track": {name = "Гусеница", cat = 1, mass = 380.0, brk = 15.0, vol = 0.15, cd = 0.8, info = "Ставь в ряд по бокам. Поворот разницей тяги бортов"},
	"wheel": {name = "Колесо", cat = 1, mass = 110.0, brk = 11.0, vol = 0.25, cd = 0.6, info = "Ведущее колесо с подвеской"},
	"wheel_s": {name = "Рулевое колесо", cat = 1, mass = 120.0, brk = 11.0, vol = 0.25, cd = 0.6, info = "Ведущее и поворачивается"},
	"gear": {name = "Шасси", cat = 1, mass = 50.0, brk = 9.0, vol = 0.1, cd = 0.3, info = "Лёгкое колесо для самолёта, без привода, рулит на малой скорости"},
	"diesel": {name = "Дизель 600 кВт", cat = 2, mass = 1500.0, brk = 14.0, vol = 0.6, cd = 0.9, power = 600000.0, info = "Танковый мотор для гусениц, колёс и гребных винтов"},
	"motor": {name = "Мотор 180 кВт", cat = 2, mass = 450.0, brk = 12.0, vol = 0.5, cd = 0.9, power = 180000.0, info = "Для лёгкой техники"},
	"screw": {name = "Гребной винт", cat = 2, mass = 120.0, brk = 10.0, vol = 0.2, cd = 0.7, info = "Тяга в воде, руль встроен. Ставь на корму, нужен мотор"},
	"prop": {name = "Авиавинт 900 кВт", cat = 3, mass = 650.0, brk = 9.0, vol = 0.4, cd = 0.25, rots = 4, info = "Поршневой мотор с винтом. Тяга падает с ростом скорости"},
	"jet": {name = "Реактивный", cat = 3, mass = 1100.0, brk = 10.0, vol = 0.4, cd = 0.4, rots = 4, info = "Тяга 40 кН. Медленно набирает обороты"},
	"wing": {name = "Крыло 3×2 м", cat = 3, mass = 160.0, brk = 8.0, vol = 0.6, cd = 0.05, info = "Подъёмная сила зависит от угла атаки, есть срыв. Элероны встроены"},
	"stab": {name = "Стабилизатор", cat = 3, mass = 45.0, brk = 8.0, vol = 0.1, cd = 0.05, info = "Горизонтальный хвост: руль высоты"},
	"fin": {name = "Киль", cat = 3, mass = 45.0, brk = 8.0, vol = 0.1, cd = 0.05, info = "Вертикальный хвост: руль направления"},
	"rotor": {name = "Несущий винт", cat = 3, mass = 800.0, brk = 10.0, vol = 0.3, cd = 0.6, info = "Поднимает около 7 т. Крутит корпус: нужен хвостовой винт или второй несущий"},
	"tail": {name = "Хвостовой винт", cat = 3, mass = 70.0, brk = 8.0, vol = 0.1, cd = 0.4, info = "Гасит вращение вертолёта. Ставь подальше назад"},
	"turret": {name = "Башня 125 мм", cat = 4, mass = 6500.0, brk = 19.0, vol = 1.5, cd = 0.7, info = "3×3 клетки, ставь на крышу. Мощная отдача"},
	"auto": {name = "Автопушка 30 мм", cat = 4, mass = 800.0, brk = 13.0, vol = 0.4, cd = 0.6, info = "Малая башня, скорострельная"},
	"mg": {name = "Пулемёт", cat = 4, mass = 60.0, brk = 9.0, vol = 0.1, cd = 0.3, rots = 4, info = "Неподвижный, стреляет вперёд"},
	"rockets": {name = "Блок ракет", cat = 4, mass = 250.0, brk = 9.0, vol = 0.2, cd = 0.4, rots = 4, info = "8 неуправляемых ракет"},
	"bomb": {name = "Бомба 250 кг", cat = 4, mass = 250.0, brk = 9.0, vol = 0.15, cd = 0.25, info = "Подвесь снизу, сбрасывай в полёте"},
}

## Оружие: v — скорость снаряда, m — масса, gas — доп. импульс газов, k — сопротивление, pen — пробитие, мм
const GUNS := {
	"turret": {v = 900.0, m = 10.0, gas = 6000.0, k = 0.00006, pen = 450.0, boom = 4.0, dmg = 100.0, reload = 6.0, tip = 5.6},
	"auto": {v = 950.0, m = 0.4, gas = 120.0, k = 0.0006, pen = 70.0, boom = 0.6, dmg = 12.0, reload = 0.2, tip = 2.3},
	"mg": {v = 850.0, m = 0.01, gas = 4.0, k = 0.0011, pen = 12.0, boom = 0.0, dmg = 2.0, reload = 0.08, tip = 0.9},
	"rockets": {v = 45.0, m = 8.0, gas = 0.0, k = 0.0004, pen = 250.0, boom = 5.0, dmg = 70.0, reload = 0.3, tip = 0.8, burn = 1.1, acc = 480.0},
	"bomb": {v = 0.0, m = 250.0, gas = 0.0, k = 0.00008, pen = 200.0, boom = 16.0, dmg = 250.0, reload = 0.4, tip = 0.0},
}

const PAINTS := [["Хаки", Color(0.34, 0.39, 0.22)], ["Песок", Color(0.66, 0.56, 0.36)], ["Серый", Color(0.42, 0.46, 0.5)], ["Снег", Color(0.82, 0.85, 0.87)], ["Тёмный", Color(0.16, 0.18, 0.2)]]

static var mats := {}
static var cache := {}

static func mat(n: String) -> StandardMaterial3D:
	if mats.is_empty():
		var defs := {
			paint = [PAINTS[0][1], 0.1, 0.75], dark = [Color(0.12, 0.13, 0.13), 0.3, 0.7],
			metal = [Color(0.5, 0.51, 0.52), 0.8, 0.4], rubber = [Color(0.06, 0.06, 0.065), 0.0, 0.95],
			glass = [Color(0.25, 0.45, 0.55), 0.4, 0.08], red = [Color(0.7, 0.13, 0.1), 0.0, 0.6],
			glow = [Color(1, 0.55, 0.2), 0.0, 0.5]}
		var n2 := FastNoiseLite.new()
		n2.frequency = 0.012
		var tex := NoiseTexture2D.new()
		tex.seamless = true
		tex.width = 128
		tex.height = 128
		tex.noise = n2
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.72, 0.72, 0.72))
		ramp.set_color(1, Color(1.1, 1.1, 1.1))
		tex.color_ramp = ramp
		for key in defs:
			var m := StandardMaterial3D.new()
			m.albedo_color = defs[key][0]
			m.metallic = defs[key][1]
			m.roughness = defs[key][2]
			mats[key] = m
		mats.paint.albedo_texture = tex
		mats.paint.uv1_triplanar = true
		mats.glow.emission_enabled = true
		mats.glow.emission = Color(1, 0.4, 0.1)
	return mats[n]

static func set_paint(i: int) -> void:
	mat("paint").albedo_color = PAINTS[i][1]

## Клетки, которые занимает деталь, с центром-якорем в c.
static func cells(id: String, c: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var s := side(c)
	match id:
		"wing":
			for x in 3:
				for z in 2:
					out.append(c + Vector3i(x * s, 0, z))
		"stab":
			out.append(c)
			out.append(c + Vector3i(s, 0, 0))
		"fin":
			out.append(c)
			out.append(c + Vector3i(0, 1, 0))
		"turret":
			for x in range(-1, 2):
				for z in range(-1, 2):
					out.append(c + Vector3i(x, 0, z))
		_:
			out.append(c)
	return out

static func side(c: Vector3i) -> int:
	return -1 if c.x < 0 else 1

static func basis_of(rot: int) -> Basis:
	var b := Basis(Vector3.UP, -PI / 2 * (rot % 4))
	if rot >= 4:
		b = b * Basis(Vector3.BACK, PI)
	return b

static func mirror_rot(rot: int) -> int:
	return (rot / 4) * 4 + [0, 3, 2, 1][rot % 4]

## Центр масс и габарит детали относительно якоря.
static func center(id: String, c: Vector3i) -> Vector3:
	var s := float(side(c))
	match id:
		"wing": return Vector3(s, 0, 0.5)
		"stab": return Vector3(0.5 * s, 0, 0)
		"fin": return Vector3(0, 0.5, 0)
	return Vector3.ZERO

static func size(id: String) -> Vector3:
	match id:
		"wing": return Vector3(3, 0.2, 1.9)
		"stab": return Vector3(2, 0.14, 0.9)
		"fin": return Vector3(0.14, 2, 0.9)
		"turret": return Vector3(2.6, 0.95, 2.8)
		"track": return Vector3(0.75, 0.75, 1)
		"wheel", "wheel_s": return Vector3(0.5, 0.6, 0.8)
		"gear": return Vector3(0.3, 0.6, 0.4)
		"mg": return Vector3(0.3, 0.3, 1)
		"rockets", "auto": return Vector3(0.8, 0.8, 0.95)
		"bomb": return Vector3(0.45, 0.6, 1)
		"tail", "screw": return Vector3(0.4, 0.5, 0.8)
	return Vector3(0.98, 0.98, 1.0)

static func wedge_points() -> PackedVector3Array:
	var h := 0.49
	return PackedVector3Array([Vector3(-h, -h, -h), Vector3(h, -h, -h), Vector3(-h, -h, h), Vector3(h, -h, h), Vector3(-h, h, h), Vector3(h, h, h)])

static func shape(id: String) -> Shape3D:
	if id == "wedge":
		var cv := ConvexPolygonShape3D.new()
		cv.points = wedge_points()
		return cv
	var b := BoxShape3D.new()
	b.size = size(id)
	return b

# ---------- Внешний вид ----------

## Склеивает примитивы в один меш. Элемент: [вид, размер, позиция, материал, поворот°]
static func _mesh(key: String, items: Array) -> ArrayMesh:
	if cache.has(key):
		return cache[key]
	var by := {}
	for it in items:
		var pm: Mesh
		if it[0] == "box":
			pm = BoxMesh.new()
			pm.size = it[1]
		elif it[0] == "ball":
			pm = SphereMesh.new()
			pm.radius = 0.5
			pm.height = 1.0
			pm.radial_segments = 16
			pm.rings = 8
		else:
			pm = CylinderMesh.new() # размер: (верхний радиус, высота, нижний радиус)
			pm.top_radius = it[1].x
			pm.height = it[1].y
			pm.bottom_radius = it[1].z
			pm.radial_segments = 16
			pm.rings = 0
		var b := Basis.IDENTITY
		if it.size() > 4:
			b = Basis.from_euler(it[4] * PI / 180.0)
		if it[0] == "ball":
			b = b.scaled_local(it[1])
		if not by.has(it[3]):
			by[it[3]] = SurfaceTool.new()
			by[it[3]].begin(Mesh.PRIMITIVE_TRIANGLES)
		by[it[3]].append_from(pm, 0, Transform3D(b, it[2]))
	var am := ArrayMesh.new()
	for m in by:
		by[m].commit(am)
		am.surface_set_material(am.get_surface_count() - 1, mat(m))
	cache[key] = am
	return am

static func _wedge_mesh() -> ArrayMesh:
	if cache.has("wedge"):
		return cache.wedge
	var p := wedge_points()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for t in [[0, 4, 5], [0, 5, 1], [2, 3, 5], [2, 5, 4], [0, 2, 4], [1, 5, 3], [0, 1, 3], [0, 3, 2]]:
		var a := p[t[0]]
		var b := p[t[1]]
		var c := p[t[2]]
		if (b - a).cross(c - a).dot((a + b + c) / 3.0 - Vector3(0, -0.16, 0.16)) > 0: # обход по часовой стрелке
			var q := b
			b = c
			c = q
		for v in [a, b, c]:
			st.add_vertex(v)
	st.generate_normals()
	var am := st.commit()
	am.surface_set_material(0, mat("paint"))
	cache["wedge"] = am
	return am

static func _mi(m: Mesh, parent: Node3D, n: String, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.name = n
	mi.position = pos
	parent.add_child(mi)
	return mi

const X90 := Vector3(90, 0, 0)
const Z90 := Vector3(0, 0, 90)

## Узел детали. Подвижные части — дети с именами wheel / yaw / yaw/pitch / spin.
static func visual(id: String, c: Vector3i) -> Node3D:
	var r := Node3D.new()
	var s := float(side(c))
	var B := Vector3(0.98, 0.98, 0.98)
	match id:
		"cockpit":
			_mi(_mesh(id, [["box", Vector3(0.98, 0.5, 0.98), Vector3(0, -0.24, 0), "paint"], ["box", Vector3(0.8, 0.42, 0.75), Vector3(0, 0.2, 0.05), "glass"], ["box", Vector3(0.86, 0.06, 0.82), Vector3(0, 0.43, 0.06), "paint"], ["box", Vector3(0.05, 0.42, 0.77), Vector3(0, 0.2, 0.05), "paint"]]), r, "m")
		"frame":
			var it := []
			for a in [-0.45, 0.45]:
				for b in [-0.45, 0.45]:
					it.append(["box", Vector3(0.98, 0.08, 0.08), Vector3(0, a, b), "paint"])
					it.append(["box", Vector3(0.08, 0.98, 0.08), Vector3(a, 0, b), "paint"])
					it.append(["box", Vector3(0.08, 0.08, 0.98), Vector3(a, b, 0), "paint"])
			it.append(["box", Vector3(0.06, 1.25, 0.06), Vector3.ZERO, "dark", Vector3(45, 0, 0)])
			it.append(["box", Vector3(0.06, 1.25, 0.06), Vector3.ZERO, "dark", Vector3(-45, 0, 0)])
			_mi(_mesh(id, it), r, "m")
		"armor":
			var it := [["box", B, Vector3.ZERO, "paint"]]
			for a in [-0.4, 0.4]:
				for b in [-0.4, 0.4]:
					it.append(["cyl", Vector3(0.035, 1.02, 0.035), Vector3(a, 0, b), "metal"])
					it.append(["cyl", Vector3(0.035, 1.02, 0.035), Vector3(0, a, b), "metal", Z90])
			_mi(_mesh(id, it), r, "m")
		"wedge": _mi(_wedge_mesh(), r, "m")
		"alu":
			_mi(_mesh(id, [["cyl", Vector3(0.49, 1.0, 0.49), Vector3.ZERO, "paint", X90], ["cyl", Vector3(0.495, 0.03, 0.495), Vector3(0, 0, 0.47), "metal", X90]]), r, "m")
		"nose": _mi(_mesh(id, [["cyl", Vector3(0.49, 0.5, 0.42), Vector3(0, 0, 0.25), "paint", X90], ["ball", Vector3(0.84, 0.84, 1.0), Vector3.ZERO, "paint"]]), r, "m")
		"ponton": _mi(_mesh(id, [["box", Vector3(0.98, 0.8, 0.98), Vector3(0, 0.08, 0), "paint"], ["box", Vector3(0.7, 0.2, 0.98), Vector3(0, -0.38, 0), "dark"]]), r, "m")
		"track":
			_mi(_mesh(id, [["box", Vector3(0.3, 0.35, 1), Vector3(-0.25 * s, 0.12, 0), "paint"], ["box", Vector3(0.95, 0.05, 1), Vector3(0, 0.52, 0), "paint"]]) if s > 0 else _mesh("track_l", [["box", Vector3(0.3, 0.35, 1), Vector3(0.25, 0.12, 0), "paint"], ["box", Vector3(0.95, 0.05, 1), Vector3(0, 0.52, 0), "paint"]]), r, "m")
			_mi(_mesh("roadwheel", [["cyl", Vector3(0.4, 0.42, 0.4), Vector3.ZERO, "rubber", Z90], ["cyl", Vector3(0.31, 0.46, 0.31), Vector3.ZERO, "paint", Z90], ["cyl", Vector3(0.1, 0.5, 0.1), Vector3.ZERO, "metal", Z90], ["box", Vector3(0.47, 0.5, 0.06), Vector3.ZERO, "dark"]]), r, "wheel", Vector3(0, -0.42, 0))
		"wheel", "wheel_s":
			_mi(_mesh("axle", [["box", Vector3(0.9, 0.14, 0.2), Vector3(0, 0, 0), "dark"], ["box", Vector3(0.14, 0.5, 0.14), Vector3(0, 0.1, 0), "metal"]]), r, "m")
			_mi(_mesh("tyre", [["cyl", Vector3(0.55, 0.42, 0.55), Vector3.ZERO, "rubber", Z90], ["cyl", Vector3(0.3, 0.46, 0.3), Vector3.ZERO, "paint", Z90], ["box", Vector3(0.48, 0.42, 0.08), Vector3.ZERO, "metal"], ["box", Vector3(0.43, 1.12, 0.1), Vector3.ZERO, "rubber"], ["box", Vector3(0.43, 0.1, 1.12), Vector3.ZERO, "rubber"]]), r, "wheel", Vector3(0, -0.3, 0))
		"gear":
			_mi(_mesh(id, [["cyl", Vector3(0.06, 0.9, 0.06), Vector3(0, 0.05, 0), "metal"]]), r, "m")
			_mi(_mesh("gearwheel", [["cyl", Vector3(0.35, 0.2, 0.35), Vector3.ZERO, "rubber", Z90], ["cyl", Vector3(0.18, 0.23, 0.18), Vector3.ZERO, "metal", Z90]]), r, "wheel", Vector3(0, -0.5, 0))
		"diesel": _mi(_mesh(id, [["box", Vector3(0.98, 0.7, 0.98), Vector3(0, -0.14, 0), "paint"], ["box", Vector3(0.86, 0.2, 0.86), Vector3(0, 0.3, 0), "dark"], ["box", Vector3(0.9, 0.04, 0.08), Vector3(0, 0.42, -0.25), "metal"], ["box", Vector3(0.9, 0.04, 0.08), Vector3(0, 0.42, 0), "metal"], ["box", Vector3(0.9, 0.04, 0.08), Vector3(0, 0.42, 0.25), "metal"]]), r, "m")
		"motor": _mi(_mesh(id, [["box", Vector3(0.9, 0.5, 0.9), Vector3(0, -0.22, 0), "dark"], ["box", Vector3(0.3, 0.35, 0.8), Vector3(-0.22, 0.18, 0), "metal", Vector3(0, 0, 20)], ["box", Vector3(0.3, 0.35, 0.8), Vector3(0.22, 0.18, 0), "metal", Vector3(0, 0, -20)]]), r, "m")
		"screw":
			_mi(_mesh(id, [["box", Vector3(0.2, 0.8, 0.5), Vector3(0, 0.1, -0.2), "dark"], ["cyl", Vector3(0.1, 0.7, 0.14), Vector3(0, -0.2, 0), "metal", X90]]), r, "m")
			_mi(_blades(3, 0.36, 0.2, "screwb"), r, "spin", Vector3(0, -0.2, 0.38))
		"prop":
			_mi(_mesh(id, [["cyl", Vector3(0.49, 0.9, 0.44), Vector3(0, 0, 0.05), "paint", X90], ["ball", Vector3(0.4, 0.4, 0.7), Vector3(0, 0, -0.45), "red"], ["box", Vector3(1.06, 0.08, 0.3), Vector3(0, 0, 0.1), "dark"]]), r, "m")
			_mi(_blades(3, 1.5, 0.2, "propb"), r, "spin", Vector3(0, 0, -0.52))
		"jet":
			_mi(_mesh(id, [["cyl", Vector3(0.4, 1.0, 0.49), Vector3.ZERO, "paint", X90], ["cyl", Vector3(0.38, 0.04, 0.42), Vector3(0, 0, -0.5), "dark", X90], ["cyl", Vector3(0.32, 0.25, 0.38), Vector3(0, 0, 0.58), "metal", X90], ["cyl", Vector3(0.28, 0.02, 0.28), Vector3(0, 0, 0.7), "dark", X90]]), r, "m")
			_mi(_mesh("flame", [["cyl", Vector3(0.02, 1.0, 0.25), Vector3(0, 0, 0.5), "glow", X90]]), r, "flame", Vector3(0, 0, 0.7)).visible = false
		"wing":
			_mi(_mesh(id + str(s), [["box", Vector3(3, 0.16, 0.9), Vector3(s, 0, 0.05), "paint"], ["cyl", Vector3(0.1, 3, 0.1), Vector3(s, 0, -0.4), "paint", Z90], ["box", Vector3(3, 0.09, 0.6), Vector3(s, 0, 0.75), "paint"]]), r, "m")
			_mi(_mesh("aileron", [["box", Vector3(2.5, 0.06, 0.4), Vector3(0, 0, 0.2), "dark"]]), r, "flap", Vector3(s, 0, 1.05))
		"stab":
			_mi(_mesh(id + str(s), [["box", Vector3(2, 0.12, 0.6), Vector3(0.5 * s, 0, -0.15), "paint"]]), r, "m")
			_mi(_mesh("elev", [["box", Vector3(1.9, 0.07, 0.35), Vector3(0, 0, 0.17), "dark"]]), r, "flap", Vector3(0.5 * s, 0, 0.15))
		"fin":
			_mi(_mesh(id, [["box", Vector3(0.12, 2, 0.6), Vector3(0, 0.5, -0.15), "paint"]]), r, "m")
			_mi(_mesh("rudder", [["box", Vector3(0.07, 1.9, 0.35), Vector3(0, 0, 0.17), "dark"]]), r, "flap", Vector3(0, 0.5, 0.15))
		"rotor":
			_mi(_mesh(id, [["box", Vector3(0.95, 0.55, 0.98), Vector3(0, -0.2, 0), "paint"], ["cyl", Vector3(0.1, 0.8, 0.14), Vector3(0, 0.3, 0), "metal"], ["cyl", Vector3(0.12, 0.3, 0.16), Vector3(-0.3, 0.05, 0.4), "dark", X90], ["cyl", Vector3(0.12, 0.3, 0.16), Vector3(0.3, 0.05, 0.4), "dark", X90]]), r, "m")
			var h := _mi(_blades(4, 6.0, 0.4, "rotorb"), r, "spin", Vector3(0, 0.72, 0))
			h.rotation.x = PI / 2
		"tail":
			_mi(_mesh(id, [["box", Vector3(0.3, 0.3, 0.9), Vector3.ZERO, "paint"], ["cyl", Vector3(0.05, 0.6, 0.05), Vector3(0.2, 0, 0), "metal", Z90]]), r, "m")
			var h := _mi(_blades(4, 1.0, 0.16, "tailb"), r, "spin", Vector3(0.5, 0, 0))
			h.rotation.y = PI / 2
		"turret":
			var y := Node3D.new()
			y.name = "yaw"
			r.add_child(y)
			_mi(_mesh("ring", [["cyl", Vector3(1.25, 0.12, 1.3), Vector3(0, -0.45, 0), "dark"]]), r, "m")
			_mi(_mesh("turret", [["cyl", Vector3(1.05, 0.75, 1.35), Vector3(0, -0.02, 0.1), "paint"], ["box", Vector3(1.7, 0.6, 0.9), Vector3(0, 0, 1.0), "paint"], ["box", Vector3(1.3, 0.55, 0.8), Vector3(0, -0.03, -0.95), "paint"], ["cyl", Vector3(0.32, 0.14, 0.34), Vector3(-0.45, 0.42, 0.25), "dark"], ["cyl", Vector3(0.28, 0.1, 0.3), Vector3(0.45, 0.4, 0.3), "dark"], ["box", Vector3(0.25, 0.2, 0.3), Vector3(0.5, 0.42, -0.4), "glass"]]), y, "m")
			_mi(_mesh("barrel", [["cyl", Vector3(0.09, 4.3, 0.12), Vector3(0, 0, -2.2), "paint", Vector3(-90, 0, 0)], ["cyl", Vector3(0.16, 0.7, 0.16), Vector3(0, 0, -2.7), "paint", X90], ["cyl", Vector3(0.13, 0.35, 0.13), Vector3(0, 0, -4.3), "dark", X90], ["box", Vector3(0.6, 0.4, 0.4), Vector3(0, 0, -0.1), "dark"]]), y, "pitch", Vector3(0, 0, -1.2))
		"auto":
			var y := Node3D.new()
			y.name = "yaw"
			r.add_child(y)
			_mi(_mesh(id, [["cyl", Vector3(0.36, 0.5, 0.47), Vector3(0, -0.24, 0), "paint"], ["box", Vector3(0.6, 0.4, 0.7), Vector3(0, 0.1, 0.05), "paint"]]), y, "m")
			_mi(_mesh("abarrel", [["cyl", Vector3(0.035, 1.9, 0.05), Vector3(0, 0, -0.95), "dark", Vector3(-90, 0, 0)], ["cyl", Vector3(0.06, 0.2, 0.06), Vector3(0, 0, -1.85), "metal", X90]]), y, "pitch", Vector3(0, 0.1, -0.3))
		"mg": _mi(_mesh(id, [["box", Vector3(0.22, 0.24, 0.6), Vector3(0, 0, 0.15), "dark"], ["cyl", Vector3(0.03, 0.8, 0.03), Vector3(0, 0.02, -0.5), "metal", X90], ["box", Vector3(0.9, 0.08, 0.12), Vector3(0, -0.05, 0.2), "paint"], ["box", Vector3(0.12, 0.9, 0.12), Vector3(0, 0, 0.25), "paint"]]), r, "m")
		"rockets":
			var it := [["cyl", Vector3(0.36, 0.95, 0.36), Vector3(0, 0, 0), "paint", X90], ["box", Vector3(0.12, 0.98, 0.4), Vector3(0, 0, 0.1), "paint"]]
			for i in 8:
				var a := TAU * i / 8.0
				it.append(["cyl", Vector3(0.075, 0.03, 0.075), Vector3(cos(a) * 0.24, sin(a) * 0.24, -0.485), "red", X90])
			_mi(_mesh(id, it), r, "m")
		"bomb": _mi(_mesh(id, [["ball", Vector3(0.42, 0.42, 1.0), Vector3(0, -0.05, -0.05), "dark"], ["box", Vector3(0.5, 0.03, 0.25), Vector3(0, -0.05, 0.42), "metal"], ["box", Vector3(0.03, 0.5, 0.25), Vector3(0, -0.05, 0.42), "metal"], ["box", Vector3(0.1, 0.4, 0.3), Vector3(0, 0.3, 0), "paint"]]), r, "m")
	return r

static func _blades(n: int, radius: float, w: float, key: String) -> ArrayMesh:
	var it := [["cyl", Vector3(0.1, 0.16, 0.1), Vector3.ZERO, "metal", X90]]
	for i in n:
		var a := TAU * i / n
		it.append(["box", Vector3(radius, w, 0.03), Vector3(cos(a), sin(a), 0) * radius * 0.5, "dark", Vector3(0, 0, rad_to_deg(a))])
	return _mesh(key, it)

# ---------- Готовые машины ----------

static func _add(d: Dictionary, id: String, x: int, y: int, z: int, rot := 0, sym := true) -> void:
	d[Vector3i(x, y, z)] = [id, rot]
	if sym and x != 0:
		d[Vector3i(-x, y, z)] = [id, mirror_rot(rot)]

const TEMPLATES := ["Танк", "Бронемашина", "Самолёт", "Реактивный", "Вертолёт", "Катер"]

static func template(n: String) -> Dictionary:
	var d := {}
	match n:
		"Танк":
			for z in range(-3, 4):
				_add(d, "track", 2, 0, z)
				for x in 2:
					_add(d, "wedge" if z == -3 else "armor", x, 0, z)
			_add(d, "cockpit", 0, 0, -2)
			_add(d, "diesel", 0, 0, 3)
			_add(d, "turret", 0, 1, 0)
		"Бронемашина":
			for z in range(-3, 4):
				for x in 2:
					_add(d, "wedge" if z == -3 else "frame", x, 1, z)
					if z > -3:
						_add(d, "armor" if z == -2 else "ponton", x, 0, z)
			_add(d, "cockpit", 0, 1, -2)
			_add(d, "motor", 0, 1, 2)
			_add(d, "motor", 0, 1, 3)
			_add(d, "auto", 0, 2, 0)
			_add(d, "wheel_s", 2, 0, -2)
			_add(d, "wheel", 2, 0, 0)
			_add(d, "wheel", 2, 0, 2)
			_add(d, "screw", 0, 0, 4)
		"Самолёт":
			_add(d, "prop", 0, 1, -3)
			for z in range(-2, 5):
				_add(d, "alu", 0, 1, z)
			_add(d, "cockpit", 0, 1, 0)
			_add(d, "wing", 1, 1, -1)
			_add(d, "wing", 4, 1, -1)
			_add(d, "stab", 1, 1, 4)
			_add(d, "fin", 0, 2, 4)
			_add(d, "gear", 1, 0, 0)
			_add(d, "gear", 0, 0, -3)
			_add(d, "mg", 1, 2, -1)
			_add(d, "bomb", 0, 0, -1)
		"Реактивный":
			_add(d, "nose", 0, 1, -6)
			for z in range(-5, 4):
				_add(d, "alu", 0, 1, z)
			_add(d, "cockpit", 0, 1, -4)
			_add(d, "alu", 1, 1, 0)
			_add(d, "alu", 1, 1, 1)
			_add(d, "nose", 1, 1, -1)
			_add(d, "jet", 1, 1, 2)
			_add(d, "wing", 2, 1, 0)
			_add(d, "wing", 5, 1, 0)
			_add(d, "alu", 0, 1, 4)
			_add(d, "alu", 0, 1, 5)
			_add(d, "stab", 1, 1, 5)
			_add(d, "stab", 3, 1, 5)
			_add(d, "fin", 0, 2, 5)
			_add(d, "gear", 0, 0, -4)
			_add(d, "gear", 1, 0, 2)
			_add(d, "rockets", 3, 0, 0)
			_add(d, "bomb", 0, 0, 1)
			_add(d, "auto", 0, 0, -3)
		"Вертолёт":
			for z in range(-1, 3):
				for x in 2:
					_add(d, "alu", x, 1, z)
			_add(d, "cockpit", 0, 1, -2)
			for z in range(-1, 3):
				_add(d, "alu", 0, 2, z)
			_add(d, "rotor", 0, 3, 1)
			for z in range(3, 8):
				_add(d, "alu", 0, 2, z)
			_add(d, "tail", 0, 3, 7)
			_add(d, "stab", 1, 2, 6)
			_add(d, "gear", 1, 0, 2)
			_add(d, "gear", 0, 0, -2)
			_add(d, "rockets", 2, 1, 1)
			_add(d, "mg", 1, 1, -2)
		"Катер":
			for z in range(-4, 4):
				for x in 2:
					_add(d, "ponton", x, 0, z)
			for z in range(-2, 4):
				_add(d, "frame", 1, 1, z)
			for x in 2:
				_add(d, "wedge", x, 0, -5, 4)
				_add(d, "wedge", x, 1, -3)
			_add(d, "cockpit", 0, 1, 0)
			_add(d, "frame", 0, 1, -1)
			_add(d, "frame", 0, 1, -2)
			_add(d, "motor", 0, 1, 2)
			_add(d, "motor", 0, 1, 3)
			_add(d, "auto", 0, 2, -2)
			_add(d, "screw", 1, 0, 4)
	return d
