class_name Village
extends RefCounted
# Соседние дома, калитки, дорога. Обстановка четырёх пустых домов — в huts.gd.

# [центр, поворот, полуширина, полуглубина, вид]
const HUTS := [[Vector2(-24.0, 8.5), 0.07, 3.8, 3.1, "заколоченный"], [Vector2(29.5, 8.0), -0.09, 4.2, 3.3, "ставни"],
	[Vector2(-15.0, 31.5), PI - 0.05, 3.7, 3.0, "пустой"], [Vector2(19.5, 31.0), PI + 0.06, 3.6, 3.0, "сгоревший"]]
# участки соседей: на прогулке по ним можно ходить
const LOTS := [Rect2(-33, 2, 19, 15), Rect2(20, 1, 19, 16), Rect2(-26, 25, 19, 13.5), Rect2(14, 25, 13.5, 13.5)]
const NF := World.NF
const NC := 2.35            # высота потолка у Нюры
const DOOR_OPEN := -1.95    # дверь Нюры открыта внутрь
const GATE_OPEN := 1.75

var w: World
var rng: RandomNumberGenerator
var gate := {}              # двери: узел, коллизия, размер
var ndoor := {}
var nbolt: MeshInstance3D
var nlamp: OmniLight3D
var spill: OmniLight3D
var wins: Array[MeshInstance3D] = []      # светящиеся окна (видны снаружи, когда горит лампа)
var note: MeshInstance3D
var granny: MeshInstance3D  # фигура на стуле
var claws: MeshInstance3D   # царапины на бабушкиной двери
var prints: MeshInstance3D  # следы
var hgates: Array = []      # калитки соседей
var hdoors: Array = []      # двери соседей (у сгоревшего дома двери нет)
var boards: MeshInstance3D  # доски на двери заколоченного дома
var boards_off: MeshInstance3D            # они же, оторванные
var hlamp: OmniLight3D      # свеча в доме со ставнями
var papers: Array = []      # записки в домах: [узел, текст]
var birch: Node3D
var cart: Node3D
var road_cols: Array[CollisionShape3D] = []        # береза и телега перегораживают дорогу
var free_cols: Array[CollisionShape3D] = []        # они же, убранные на обочину


func _init(wo: World) -> void:
	w = wo
	rng = w.rng


# расстояние до ближайшего соседского дома
static func lot_d(p: Vector2) -> float:
	var r := World.NURA
	var d := Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0)).length()
	for h in HUTS:
		var q := (p - h[0] as Vector2).rotated(h[1])
		d = minf(d, Vector2(maxf(absf(q.x) - h[2], 0), maxf(absf(q.y) - h[3], 0)).length())
	return d


# расстояние до четырёх пустых домов (без дома Нюры)
static func hut_d(p: Vector2) -> float:
	var d := 1e9
	for h in HUTS:
		var q := (p - h[0] as Vector2).rotated(h[1])
		d = minf(d, Vector2(maxf(absf(q.x) - h[2], 0), maxf(absf(q.y) - h[3], 0)).length())
	return d


static func in_lot(p: Vector2) -> bool:
	for r in LOTS:
		if r.grow(0.5).has_point(p):
			return true
	return false


# точка перед крыльцом и калитка напротив неё
static func porch_at(i: int, out := 2.6) -> Vector2:
	var h: Array = HUTS[i]
	return (h[0] as Vector2) + Vector2(-h[2] + 1.1, h[3] + out).rotated(-h[1])


static func gate_at(i: int) -> Vector2:
	return Vector2(porch_at(i, 6.0).x, 17.0 if HUTS[i][0].y < 21.0 else 25.0)


# палисадник между домом и дорогой: деревья там не растут
static func front(p: Vector2) -> bool:
	for h in HUTS:
		if absf(p.x - h[0].x) < h[2] + 2.6 and p.y > minf(h[0].y, 21.0) and p.y < maxf(h[0].y, 21.0):
			return true
	return Rect2(-21, 3, 7, 14).has_point(p) or Rect2(20, 3, 6, 14).has_point(p) or Rect2(-13, 24, 6, 8).has_point(p)


func build() -> void:
	var st := rng.state         # чтобы деревья и трава во дворе остались на своих местах
	for i in HUTS.size():
		_hut(i)
	_nura()
	_nura_room()
	gate = _wicket(Vector3(-1.58, 0, 17.0))
	_road()
	_marks()
	w.trim = World.BLUEP
	w.log_c = Color.WHITE
	rng.state = st


func _mesh(b: MeshBuilder, par: Node3D, v := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = b.build(func(m): return w.mat(m, v))
	par.add_child(mi)
	return mi


# ---------------- двери ----------------
func _leaf(par: Node3D, hinge: Vector3, size: Vector3, b: MeshBuilder, v: String) -> Dictionary:
	var n := Node3D.new()
	n.position = hinge
	par.add_child(n)
	_mesh(b, n, v)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	w.body.add_child(cs)
	return {"node": n, "col": cs, "size": size, "yaw": 0.0}


static func set_leaf(d: Dictionary, a: float) -> void:
	var n: Node3D = d.node
	n.rotation.y = d.yaw + a
	var bs := Basis(Vector3.UP, d.yaw + a)
	(d.col as CollisionShape3D).transform = Transform3D(bs, n.position + bs * Vector3(d.size.x * 0.5, d.size.y * 0.5, 0))


# калитка: распахивается во двор
func _wicket(at: Vector3) -> Dictionary:
	var b := MeshBuilder.new(71)
	for i in 8:
		b.box("log", Vector3(0.065 + i * 0.146, 0.80 + 0.05 * sin(i * 0.45), 0), Vector3(0.115, 1.4 + 0.1 * sin(i * 0.45), 0.024), {"col": World.GREY * b.rng.randf_range(0.8, 1.05), "bev": 0.004})
	for y in [0.35, 1.15]:
		b.box("wood", Vector3(0.58, y, -0.04), Vector3(1.15, 0.09, 0.035), {"col": World.GREY})
		b.box("metal", Vector3(0.14, y, -0.062), Vector3(0.30, 0.04, 0.006), {"col": World.IRON})
	b.beam("wood", Vector3(0.08, 0.4, -0.045), Vector3(1.08, 1.1, -0.045), 0.03, 0.08, {"col": World.GREY})
	b.lathe("metal", Vector3(1.03, 1.0, 0.03), [Vector2(0.034, 0), Vector2(0.041, 0.006), Vector2(0.034, 0.012), Vector2(0.027, 0.006), Vector2(0.034, 0)], 12, World.IRON, Basis(Vector3.RIGHT, PI * 0.5))
	b.beam("metal", Vector3(0.93, 1.02, -0.07), Vector3(1.17, 1.02, -0.07), 0.022, 0.012, {"col": World.IRON})
	var d := _leaf(w, at, Vector3(1.16, 1.7, 0.06), b, "")
	set_leaf(d, 0.0)
	return d


# ---------------- четыре пустых дома ----------------
func _hut(i: int) -> void:
	var h: Array = HUTS[i]
	var hx: float = h[2]
	var hz: float = h[3]
	var kind: String = h[4]
	var o := Transform3D(Basis(Vector3.UP, h[1]), Vector3(h[0].x, 0, h[0].y))
	w.xf = o
	var v := "hut%d" % i
	var b := w.zone(v + "_ext", v)
	var n := w.zone(v + "_int", v)
	b.no_bev = true
	var F := 0.5
	var H := 2.35
	var burnt := kind == "сгоревший"
	w.trim = [Color(0.40, 0.46, 0.42), Color(0.30, 0.50, 0.40), Color(0.55, 0.52, 0.45), Color(0.12, 0.11, 0.10)][i]
	w.log_c = [Color(0.72, 0.72, 0.74), Color(1.0, 0.85, 0.62), Color(0.85, 0.80, 0.76), Color(0.16, 0.145, 0.14)][i]
	for q in [[Vector3(0, 0.12, hz + 0.08), Vector3(hx * 2 + 0.4, 0.55, 0.3)], [Vector3(0, 0.12, -hz - 0.08), Vector3(hx * 2 + 0.4, 0.55, 0.3)], [Vector3(hx + 0.08, 0.12, 0), Vector3(0.3, 0.55, hz * 2)], [Vector3(-hx - 0.08, 0.12, 0), Vector3(0.3, 0.55, hz * 2)]]:
		b.box("brick", q[0], q[1], {"uv": "wall", "col": Color(0.75, 0.72, 0.70) * (0.4 if burnt else 1.0)})
		w.col(q[0], q[1])
	var dx := -hx + 1.1
	var wf := [[dx + 1.9, 0.9, 0.85, 1.15], [hx - 0.9, 0.9, 0.85, 1.15]]
	var ws := [[-0.9, 0.85, 0.85, 1.15], [1.1, 0.85, 0.85, 1.15]]
	var ds := [dx, 0.92, 0.0, 1.95]
	var top := F + H + 0.15
	if burnt:
		_burnt(b, hx, hz, F)
		Huts.new(self).ruin(n, hx, hz)
		w.xf = Transform3D()
		return
	w.log_wall(b, "log", 0, hz, -hx, hx, 0.42, top, 0.14, wf + [ds], false, F)
	w.log_wall(b, "log", 0, -hz, -hx, hx, 0.42, top, 0.14, [], false, F)
	w.log_wall(b, "log", 1, hx, -hz, hz, 0.42, top, 0.14, ws, true, F)
	w.log_wall(b, "log", 1, -hx, -hz, hz, 0.42, top, 0.14, ws, true, F)
	# комната: обои, пол, потолок
	var hu := Huts.new(self)
	var wc: Color = [Color(0.72, 0.66, 0.58), Color(1.0, 0.92, 0.84), Color(0.78, 0.80, 0.74)][i]
	var wm: String = ["wallpaper2", "wallpaper", "wallpaper2"][i]
	w.panel(n, wm, 0, hz - 0.10, -hx + 0.1, hx - 0.1, F, H, 0.14, wf + [ds], wc)
	w.panel(n, wm, 0, -hz + 0.10, -hx + 0.1, hx - 0.1, F, H, 0.14, [], wc)
	w.panel(n, wm, 1, hx - 0.10, -hz + 0.1, hz - 0.1, F, H, 0.14, ws, wc)
	w.panel(n, wm, 1, -hx + 0.10, -hz + 0.1, hz - 0.1, F, H, 0.14, ws, wc)
	n.box("floor", Vector3(0, F - 0.06, 0), Vector3(hx * 2 - 0.3, 0.12, hz * 2 - 0.3), {"uv": "grain", "bev": 0.0, "noff": true, "col": Color(0.80, 0.76, 0.72)})
	w.col(Vector3(0, F - 0.15, 0), Vector3(hx * 2, 0.3, hz * 2))
	n.box("ceil", Vector3(0, F + H + 0.05, 0), Vector3(hx * 2 - 0.2, 0.1, hz * 2 - 0.2), {"bev": 0.0, "noff": true, "col": Color(0.95, 0.88, 0.78)})
	for x in [-hx * 0.36, hx * 0.62]:
		n.box("wood", Vector3(x, F + H - 0.07, 0), Vector3(0.2, 0.16, hz * 2 - 0.3), {"col": Color(0.95, 0.82, 0.7), "bev": 0.015})
	for q in wf: w.window(0, hz - 0.10, 1.0, q[0], q[1], q[2], q[3], F, b, n, kind != "пустой")
	for q in ws:
		w.window(1, hx - 0.10, 1.0, q[0], q[1], q[2], q[3], F, b, n, kind != "пустой")
		w.window(1, -hx + 0.10, -1.0, q[0], q[1], q[2], q[3], F, b, n, kind != "пустой")
	w.door_frame(b, 0, hz - 0.05, dx, 0.92, 1.95, F, 0.36, World.GREY)
	# дверь открывается внутрь
	var lb := MeshBuilder.new(170 + i)
	w.door_leaf(lb, Vector3.ZERO, 0.88, 1.92, 0.0, [Color(0.6, 0.6, 0.6), Color(0.5, 0.75, 0.6), Color(0.8, 0.75, 0.7)][i], "plank", false)
	var leaf := _leaf(w, o * Vector3(dx - 0.44, F + 0.02, hz - 0.15), Vector3(0.88, 1.92, 0.06), lb, v)
	leaf.yaw = h[1]
	set_leaf(leaf, 0.6 if kind == "пустой" else 0.0)
	hdoors.append(leaf)
	hu.room(i, n, hx, hz, F)
	# крыльцо, на которое можно подняться
	w.col(Vector3(dx, 0.3125, hz + 0.82), Vector3(1.7, 0.32, 1.40))
	w.col(Vector3(dx, 0.045, hz + 2.28), Vector3(1.5, 0.2, 1.75), Basis(Vector3.RIGHT, 0.42))
	for x in [-0.86, 0.86]:
		w.col(Vector3(dx + x, 1.1, hz + 0.88), Vector3(0.08, 1.4, 1.2))
	w._roof(b, 0, 0, hx, hz, top + 0.02, 2.1 + 0.2 * i, 0.5, 0.5, false)
	# труба, крыльцо, козырёк
	b.box("brick", Vector3(0.6, top + 2.1, -0.5), Vector3(0.55, 1.7, 0.55), {"uv": "wall", "col": Color(0.8, 0.74, 0.7)})
	b.box("brick", Vector3(0.6, top + 2.9, -0.5), Vector3(0.67, 0.14, 0.67), {"uv": "wall", "col": Color(0.65, 0.6, 0.58)})
	for k in 8:
		b.box("log", Vector3(dx, 0.45, hz + 0.32 + k * 0.15), Vector3(1.7, 0.045, 0.142), {"col": World.GREY * b.rng.randf_range(0.7, 1.0)})
	for k in 2:
		b.box("log", Vector3(dx, 0.29 - k * 0.15, hz + 1.62 + k * 0.27), Vector3(1.3, 0.045, 0.27), {"col": World.GREY})
	for x in [-0.8, 0.8]:
		b.box("wood", Vector3(dx + x, 1.3, hz + 1.40), Vector3(0.09, 2.0, 0.09), {"col": World.GREY})
		b.box("wood", Vector3(dx + x, 1.2, hz + 0.85), Vector3(0.05, 0.05, 1.1), {"col": World.GREY})
		b.box("wood", Vector3(dx + x, 0.35, hz + 0.85), Vector3(0.06, 0.3, 1.2), {"col": World.GREY})
	b.grid("slate", 48, 2, func(u: float, v: float): return Vector3(dx - 1.05 + u * 2.1, 2.72 + 0.02 * sin(u * 14 * TAU) - v * 0.38, hz + 0.05 + v * 1.65), Vector2(1.2, 1))
	match kind:
		"заколоченный":
			# окна забиты крест-накрест, крыша провалилась, забытая лестница
			for q in wf: _boards(b, Vector3(q[0], F + 1.42, hz + 0.24), Vector3.RIGHT, Vector3.BACK)
			for q in ws: 
				_boards(b, Vector3(hx + 0.24, F + 1.42, q[0]), Vector3.BACK, Vector3.RIGHT)
				_boards(b, Vector3(-hx - 0.24, F + 1.42, q[0]), Vector3.BACK, Vector3.LEFT)
			var bb := MeshBuilder.new(180)
			_boards(bb, Vector3(dx, F + 1.0, hz + 0.20), Vector3.RIGHT, Vector3.BACK)
			boards = _place(bb, o)
			var bo := MeshBuilder.new(181)
			for q in [[-1.5, 0.05, 1.9, 0.5], [-1.2, 0.09, 2.3, -0.3], [-0.9, 0.55, 0.45, 1.25]]:
				bo.box("plank", Vector3(dx - q[0], q[1], hz + q[2]), Vector3(1.35, 0.17, 0.025), {"basis": Basis(Vector3.UP, q[3]) * Basis(Vector3.RIGHT, PI * 0.5 if q[1] < 0.3 else 0.3), "col": World.GREY * 0.8})
			boards_off = _place(bo, o)
			boards_off.visible = false
			var sl := Basis(Vector3.RIGHT, atan2(2.1, hz))
			b.box("soot", Vector3(1.9, top + 1.17, hz * 0.52), Vector3(1.7, 0.10, 1.5), {"basis": sl})
			for k in 5:
				b.box("wood", Vector3(1.25 + k * 0.33, top + 1.22, hz * 0.52), Vector3(0.06, 0.09, 1.7), {"basis": sl * Basis(Vector3.BACK, b.rng.randf_range(-0.1, 0.1)), "col": World.GREY * 0.7})
			for x in [-0.22, 0.22]:
				b.beam("wood", Vector3(hx + 0.95 + x * 0.1, 0.0, -0.1 + x), Vector3(hx + 0.32, 2.9, -0.1 + x), 0.05, 0.06, {"col": World.GREY})
			for k in 8:
				b.beam("wood", Vector3(hx + 0.90 - k * 0.075, 0.25 + k * 0.34, -0.34), Vector3(hx + 0.90 - k * 0.075, 0.25 + k * 0.34, 0.14), 0.035, 0.035, {"col": World.GREY})
		"ставни":
			for q in wf + []:
				for s in [-1, 1]:
					_shutter(b, Vector3(q[0] + s * 0.235, F + 1.42, hz + 0.245), Basis())
			for q in ws:
				for s in [-1, 1]:
					_shutter(b, Vector3(-hx - 0.245, F + 1.42, q[0] + s * 0.22), Basis(Vector3.UP, -PI * 0.5))
			# антенна, лавка, поленница, конура без собаки
			b.cyl("metal", Vector3(-1.6, top + 1.9, 0), Vector3(-1.6, top + 4.6, 0.05), 0.018, 0.015, 6, {"col": World.IRON})
			for k in 4:
				b.cyl("metal", Vector3(-1.6, top + 3.7 + k * 0.25, -0.5 + k * 0.08), Vector3(-1.6, top + 3.7 + k * 0.25, 0.5 - k * 0.08), 0.008, 0.008, 5, {"col": World.IRON})
			b.box("wood", Vector3(0.6, 0.45, hz + 0.6), Vector3(1.6, 0.05, 0.3), {"col": World.GREY})
			for x in [0.0, 1.2]:
				b.cyl("bark", Vector3(x, 0, hz + 0.6), Vector3(x, 0.43, hz + 0.6), 0.09, 0.09, 7, {"along": false})
			var c := Vector3(-hx - 1.6, 0, hz + 0.6)
			for s in [-1, 1]:
				b.box("log", c + Vector3(s * 0.4, 0.35, 0), Vector3(0.03, 0.7, 0.9), {"col": World.GREY})
				b.box("plank", c + Vector3(s * 0.26, 0.86, 0), Vector3(0.66, 0.03, 1.1), {"basis": Basis(Vector3.BACK, -s * 0.6), "col": World.GREY * 0.8})
			b.box("log", c + Vector3(0, 0.4, -0.44), Vector3(0.8, 0.8, 0.03), {"col": World.GREY})
			b.box("soot", c + Vector3(0, 0.33, 0.40), Vector3(0.78, 0.62, 0.02))
			for k in 9:
				b.cyl("metal", c + Vector3(0.05 * sin(k * 2.0), 0.03, 0.5 + k * 0.10), c + Vector3(0.05 * sin(k * 2.0 + 1.0), 0.03, 0.59 + k * 0.10), 0.012, 0.012, 5, {"col": World.IRON})
		"пустой":
			for q in wf:
				b.grid("cloth", 14, 5, func(u: float, v: float): return Vector3(q[0] - 0.48 + u * 0.42 * (1.0 + 0.2 * v), F + 2.05 - v * 1.1 - 0.1 * u, hz - 0.18 + 0.02 * sin(u * 22.0)), Vector2(1.5, 3), Color(0.45, 0.42, 0.35))
			b.box("wood", Vector3(0.9, 0.35, hz + 1.3), Vector3(1.1, 0.04, 0.5), {"basis": Basis(Vector3.BACK, 0.35), "col": World.GREY})
	w.xf = Transform3D()


func _place(b: MeshBuilder, o: Transform3D) -> MeshInstance3D:
	var mi := _mesh(b, w)
	mi.transform = o
	return mi


func _boards(b: MeshBuilder, c: Vector3, al: Vector3, ou: Vector3) -> void:
	var bs := Basis(al, Vector3.UP, al.cross(Vector3.UP))
	for q in [[0.42, 0.06], [0.05, -0.12], [-0.36, 0.10], [0.1, 0.72]]:
		b.box("plank", c + Vector3.UP * q[0] + ou * (0.075 + absf(q[1]) * 0.05), Vector3(b.rng.randf_range(1.25, 1.5), 0.17, 0.025), {"basis": bs * Basis(Vector3.BACK, q[1]), "col": World.GREY * b.rng.randf_range(0.65, 1.0)})


func _shutter(b: MeshBuilder, c: Vector3, bs: Basis) -> void:
	for k in 3:
		b.box("paint", c + bs * Vector3((k - 1) * 0.15, 0, 0.05), Vector3(0.145, 1.2, 0.025), {"basis": bs, "col": w.trim * b.rng.randf_range(1.5, 1.9)})
	for y in [-0.4, 0.4]:
		b.box("paint", c + bs * Vector3(0, y, 0.07), Vector3(0.44, 0.08, 0.02), {"basis": bs, "col": w.trim * 2.0})


# пожарище: обугленный сруб, рухнувшие балки и уцелевшая печь
func _burnt(b: MeshBuilder, hx: float, hz: float, F: float) -> void:
	w.log_wall(b, "log", 0, hz, -hx, hx, 0.42, 1.7, 0.135, [[-0.2, 0.9, 0.7, 2.0], [-hx + 1.1, 0.9, 0.0, 2.0]], false, F)
	w.log_wall(b, "log", 0, -hz, -hx, hx, 0.42, 2.5, 0.135, [[0.8, 0.9, 0.8, 1.1]], false, F)
	w.log_wall(b, "log", 1, hx, -hz, hz, 0.42, 1.25, 0.135, [], true, F)
	w.log_wall(b, "log", 1, -hx, -hz, hz, 0.42, 2.2, 0.135, [[0.5, 0.9, 0.8, 1.6]], true, F)
	b.box("soot", Vector3(0, 0.40, 0), Vector3(hx * 2 - 0.2, 0.1, hz * 2 - 0.2), {"col": Color(1.4, 1.3, 1.2)})
	var s := Vector3(0.7, 0.4, -0.6)
	b.box("brick", s + Vector3(0, 0.75, 0), Vector3(1.5, 1.5, 1.3), {"uv": "wall", "col": Color(0.55, 0.45, 0.42)})
	b.box("soot", s + Vector3(-0.2, 0.75, 0.655), Vector3(0.6, 0.5, 0.02))
	b.box("brick", s + Vector3(0.2, 3.0, -0.1), Vector3(0.62, 3.1, 0.62), {"uv": "wall", "col": Color(0.5, 0.42, 0.40)})
	b.box("brick", s + Vector3(0.2, 4.6, -0.1), Vector3(0.74, 0.16, 0.74), {"uv": "wall", "col": Color(0.4, 0.35, 0.33)})
	var c := Color(0.15, 0.14, 0.135)
	for q in [[Vector3(-3.2, 0.5, 2.4), Vector3(0.4, 2.3, -2.2)], [Vector3(3.0, 0.5, 1.8), Vector3(-0.6, 1.9, 2.9)], [Vector3(-1.8, 0.5, -1.0), Vector3(-3.3, 3.4, -2.8)], [Vector3(2.4, 0.5, 2.6), Vector3(3.3, 2.7, -2.4)], [Vector3(-0.9, 0.5, 1.1), Vector3(2.0, 0.8, 2.5)]]:
		b.cyl("log", q[0], q[1], 0.10, 0.08, 7, {"col": c})
	for k in 26:
		var p := Vector3(b.rng.randf_range(-hx, hx), 0.5, b.rng.randf_range(-hz, hz))
		b.beam("log", p, p + Vector3(b.rng.randf_range(-0.7, 0.7), b.rng.randf_range(0.0, 0.25), b.rng.randf_range(-0.7, 0.7)), 0.09, 0.05, {"col": c})
	# железная кровать, оставшаяся среди углей
	for z in [-0.4, 0.4]:
		for x in [-2.6, -1.0]:
			b.cyl("metal", Vector3(x, 0.45, z + 0.9), Vector3(x, 1.25, z + 0.9), 0.02, 0.02, 6, {"col": Color(0.4, 0.28, 0.22)})
	for x in [-2.6, -1.0]:
		for y in [0.85, 1.2]:
			b.cyl("metal", Vector3(x, y, 0.5), Vector3(x, y, 1.3), 0.014, 0.014, 6, {"col": Color(0.4, 0.28, 0.22)})


# ---------------- дом тёти Нюры ----------------
func _nura() -> void:
	var b := w.zone("nura_ext", "nura")
	var i := w.zone("nura_int", "nura")
	w.trim = Color(0.30, 0.42, 0.62)
	w.log_c = Color(0.92, 0.86, 0.80)
	var x0 := 0.0; var x1 := 7.0; var z0 := 29.0; var z1 := 35.0
	var ds := [1.5, 0.92, 0.0, 1.98]
	var wf := [[3.75, 0.9, 0.85, 1.15], [5.75, 0.9, 0.85, 1.15]]
	var wr := [[32.4, 0.9, 0.85, 1.15]]
	var wl := [[31.2, 0.9, 0.85, 1.15]]
	for q in [[Vector3(3.5, 0.08, z0 - 0.1), Vector3(7.5, 0.5, 0.34)], [Vector3(3.5, 0.08, z1 + 0.1), Vector3(7.5, 0.5, 0.34)], [Vector3(x0 - 0.1, 0.08, 32), Vector3(0.34, 0.5, 6.4)], [Vector3(x1 + 0.1, 0.08, 32), Vector3(0.34, 0.5, 6.4)]]:
		b.box("brick", q[0], q[1], {"uv": "wall", "col": Color(0.8, 0.78, 0.76)})
		w.col(q[0], q[1])
	var top := NF + NC + 0.16
	w.log_wall(b, "log", 0, z0 - 0.10, x0, x1, 0.32, top, 0.135, wf + [ds], false, NF)
	w.log_wall(b, "log", 0, z1 + 0.10, x0, x1, 0.32, top, 0.135, [], false, NF)
	w.log_wall(b, "log", 1, x1 + 0.10, z0, z1, 0.32, top, 0.135, wr, true, NF)
	w.log_wall(b, "log", 1, x0 - 0.10, z0, z1, 0.32, top, 0.135, wl, true, NF)
	w.panel(i, "wallpaper2", 0, z0, x0, x1, NF, NC, 0.14, wf + [ds])
	w.panel(i, "wallpaper2", 0, z1, x0, x1, NF, NC, 0.14)
	w.panel(i, "wallpaper2", 1, x1, z0, z1, NF, NC, 0.14, wr)
	w.panel(i, "wallpaper2", 1, x0, z0, z1, NF, NC, 0.14, wl)
	i.box("floor", Vector3(3.5, NF - 0.06, 32), Vector3(6.9, 0.12, 5.9), {"uv": "grain", "bev": 0.0, "noff": true, "col": Color(0.95, 0.88, 0.82)})
	w.col(Vector3(3.5, NF - 0.15, 32), Vector3(7.2, 0.3, 6.2))
	i.box("ceil", Vector3(3.5, NF + NC + 0.05, 32), Vector3(7, 0.1, 6), {"bev": 0.0, "noff": true, "col": Color(1.15, 1.05, 0.92)})
	for x in [2.4, 4.8]:
		i.box("wood", Vector3(x, NF + NC - 0.07, 32), Vector3(0.2, 0.16, 5.8), {"col": Color(1.1, 0.95, 0.8), "bev": 0.015})
	for q in wf: w.window(0, z0, -1.0, q[0], q[1], q[2], q[3], NF, b, i)
	for q in wr: w.window(1, x1, 1.0, q[0], q[1], q[2], q[3], NF, b, i)
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0.95, 0.46, 0.13), Color(0.50, 0.19, 0.04), Color(0.20, 0.06, 0.01)])
	gr.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.width = 64; gt.height = 64
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.6, 0.7); gt.fill_to = Vector2(0.0, 0.0)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.albedo_texture = gt
	gm.disable_fog = true
	for q in wf:
		var qm := QuadMesh.new()
		qm.size = Vector2(q[2], q[3])
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = gm
		mi.position = Vector3(q[0], NF + q[1] + q[3] * 0.5, z0 - 0.075)
		mi.rotation.y = PI
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		w.add_child(mi)
		wins.append(mi)
	w.window(1, x0, -1.0, wl[0][0], wl[0][1], wl[0][2], wl[0][3], NF, b, i)
	w.door_frame(i, 0, z0 - 0.05, ds[0], ds[1], ds[3], NF, 0.36, World.GREY)
	w._roof(b, 3.5, 32.0, 3.5, 3.0, top + 0.04, 2.3, 0.55, 0.55, true)
	b.box("brick", Vector3(1.1, 4.7, 33.9), Vector3(0.6, 2.4, 0.6), {"uv": "wall", "col": Color(0.85, 0.8, 0.78)})
	b.box("brick", Vector3(1.1, 5.9, 33.9), Vector3(0.72, 0.15, 0.72), {"uv": "wall", "col": Color(0.7, 0.66, 0.64)})
	# крыльцо
	var g := World.GREY
	for k in 7:
		b.box("log", Vector3(1.5, 0.40 + b.rng.randf_range(-0.005, 0.005), 28.70 - k * 0.15), Vector3(1.8, 0.045, 0.142), {"col": g * b.rng.randf_range(0.85, 1.05), "bev": 0.008})
	for k in 2:
		b.box("log", Vector3(1.5, 0.25 - k * 0.14, 27.56 - k * 0.28), Vector3(1.4, 0.045, 0.27), {"col": g, "bev": 0.01})
	b.box("wood", Vector3(1.5, 0.29, 27.73), Vector3(1.8, 0.16, 0.05), {"col": g})
	w.col(Vector3(1.5, 0.26, 28.25), Vector3(1.8, 0.32, 1.15))
	w.col(Vector3(1.5, -0.02, 26.88), Vector3(1.4, 0.2, 1.75), Basis(Vector3.RIGHT, -0.42))      # пологий скат вместо ступеней
	for x in [0.64, 2.36]:
		b.box("wood", Vector3(x, 1.4, 27.80), Vector3(0.1, 2.0, 0.1), {"col": g, "bev": 0.014})
		b.box("wood", Vector3(x, 1.25, 28.3), Vector3(0.06, 0.05, 0.95), {"col": g})
		for k in 5:
			b.box("wood", Vector3(x, 0.86, 27.98 + k * 0.17), Vector3(0.025, 0.75, 0.06), {"col": g, "solid": false})
		w.col(Vector3(x, 1.0, 28.3), Vector3(0.08, 1.2, 1.1))
	b.grid("slate", 52, 2, func(u: float, v: float): return Vector3(0.38 + u * 2.24, 2.62 + 0.022 * sin(u * 15 * TAU) - v * 0.34, 28.92 - v * 1.55), Vector2(1.3, 1), Color.WHITE, true)
	b.box("plank", Vector3(1.5, 2.42, 28.15), Vector3(2.2, 0.03, 1.5), {"basis": Basis(Vector3.RIGHT, -0.216), "bev": 0.0, "col": Color(0.8, 0.76, 0.7)})
	# пугающая мелочь: на перилах висят потухшие фонари
	for x in [0.64, 2.36]:
		var l := Vector3(x, 1.55, 27.70)
		b.lathe("metal", l, [Vector2(0.001, 0), Vector2(0.055, 0), Vector2(0.055, 0.03), Vector2(0.04, 0.045)], 10, World.IRON)
		b.lathe("glass", l + Vector3(0, 0.045, 0), [Vector2(0.036, 0), Vector2(0.05, 0.06), Vector2(0.036, 0.12)], 10)
		b.lathe("metal", l + Vector3(0, 0.165, 0), [Vector2(0.045, 0), Vector2(0.03, 0.03), Vector2(0.001, 0.05)], 10, World.IRON)
	# дверь с засовом: открывается внутрь
	var nb := MeshBuilder.new(77)
	w.door_leaf(nb, Vector3.ZERO, 0.88, 1.94, 0.0, Color(0.62, 0.72, 0.85), "plank", false)
	for x in [0.50, 0.72]:
		nb.box("metal", Vector3(x, 1.12, 0.052), Vector3(0.022, 0.075, 0.05), {"col": World.IRON, "solid": false})
	ndoor = _leaf(w, Vector3(1.06, NF + 0.02, 29.05), Vector3(0.88, 1.94, 0.06), nb, "nura")
	i.box("metal", Vector3(1.995, NF + 1.14, 29.125), Vector3(0.05, 0.075, 0.03), {"col": World.IRON, "solid": false})
	var bb := MeshBuilder.new(78)
	bb.cyl("metal", Vector3(-0.17, 0, 0), Vector3(0.17, 0, 0), 0.013, 0.013, 9, {"col": Color(0.6, 0.58, 0.55)})
	bb.cyl("metal", Vector3(-0.05, 0, 0), Vector3(-0.05, 0, 0.05), 0.009, 0.011, 8, {"col": Color(0.6, 0.58, 0.55)})
	nbolt = _mesh(bb, ndoor.node, "nura")
	nbolt.position = Vector3(0.64, 1.12, 0.058)
	set_leaf(ndoor, -0.45)
	# двор: забор, калитка настежь, грядка, бочка
	var y := w.zone("nura_yard", "")
	w.fence(Vector2(-7, 25), Vector2(0.9, 25), y, 1.5)
	w.fence(Vector2(2.1, 25), Vector2(14, 25), y, 1.5)
	w.fence(Vector2(-7, 25), Vector2(-7, 37), y)
	w.fence(Vector2(14, 25), Vector2(14, 37), y)
	w.col(Vector3(3.5, 1.5, 37), Vector3(21, 5, 0.3))
	for k in 8:
		var bs := Basis(Vector3.UP, -1.25)
		y.box("log", Vector3(2.15, 0, 25.0) + bs * Vector3(0.07 + k * 0.146, 0.78, 0), Vector3(0.115, 1.4, 0.024), {"basis": bs, "col": World.GREY * y.rng.randf_range(0.75, 1.0), "bev": 0.0, "solid": false})
	for h in [0.35, 1.15]:
		y.box("wood", Vector3(2.15, h, 25.0) + Basis(Vector3.UP, -1.25) * Vector3(0.58, 0, -0.03), Vector3(1.15, 0.09, 0.035), {"basis": Basis(Vector3.UP, -1.25), "col": World.GREY, "solid": false})
	w.col(Vector3(2.15, 0.8, 25.0) + Basis(Vector3.UP, -1.25) * Vector3(0.58, 0, 0), Vector3(1.16, 1.6, 0.06), Basis(Vector3.UP, -1.25))
	var br := Vector3(7.65, 0, 28.6)
	y.cyl("logwarm", br, br + Vector3(0, 0.85, 0), 0.29, 0.29, 14, {"cap": "soot", "col": Color(0.6, 0.55, 0.5)})
	for k in [0.12, 0.42, 0.72]:
		y.cyl("metal", br + Vector3(0, k, 0), br + Vector3(0, k + 0.035, 0), 0.30, 0.30, 14, {"col": World.IRON})
	w.col(br + Vector3(0, 0.4, 0), Vector3(0.55, 0.9, 0.55))
	w._woodpile(y, Vector3(-0.62, 0.0, 33.2), 2.2, 1.1)


# комната: печь, стол с лампой, кровать, огарки у каждого окна
func _nura_room() -> void:
	var i := w.zone("nura_int", "nura")
	var y := NF
	var R := i.rng
	# печь в углу
	var s := Vector3(0.95, y, 34.05)
	i.box("plaster", s + Vector3(0, 0.72, 0), Vector3(1.7, 1.44, 1.6), {"uv": "wall", "bev": 0.02, "col": Color(1.05, 1.02, 0.96)})
	i.box("plaster", s + Vector3(0.0, 1.9, 0.2), Vector3(0.75, 1.0, 0.8), {"uv": "wall", "bev": 0.015, "col": Color(0.95, 0.92, 0.88)})
	i.box("soot", s + Vector3(0.856, 0.95, -0.2), Vector3(0.012, 0.42, 0.55))
	i.box("brick", s + Vector3(0.93, 0.70, -0.2), Vector3(0.2, 0.06, 0.8), {"uv": "wall"})
	i.box("metal", s + Vector3(0.87, 0.30, 0.25), Vector3(0.02, 0.24, 0.28), {"col": World.IRON, "solid": false})
	w.col(s + Vector3(0, 0.8, 0), Vector3(1.75, 1.7, 1.65))
	for k in 3:
		i.blob("cloth", s + Vector3(-0.35 + k * 0.32, 1.50, -0.45), Vector3(0.42, 0.13, 0.5), 0.4, [Color(0.3, 0.2, 0.18), Color(0.45, 0.42, 0.36), Color(0.2, 0.24, 0.28)][k], Basis(), 0.05)
	# стол у правого окна: лампа, чашка, записка
	var t := Vector3(6.45, y, 32.4)
	w.table(i, t, Vector3(0.8, 0.76, 1.25), Color(1.1, 1.0, 0.9))
	i.box("oilcloth", t + Vector3(0, 0.764, 0), Vector3(0.85, 0.006, 1.30), {"uv": "fit", "solid": false, "bev": 0.0, "col": Color(0.8, 0.85, 0.95)})
	var L := t + Vector3(0.12, 0.768, -0.32)
	i.lathe("metal", L, [Vector2(0.001, 0), Vector2(0.075, 0), Vector2(0.078, 0.012), Vector2(0.03, 0.03), Vector2(0.025, 0.05), Vector2(0.066, 0.075), Vector2(0.07, 0.11), Vector2(0.045, 0.14), Vector2(0.028, 0.15), Vector2(0.032, 0.175), Vector2(0.001, 0.175)], 18, Color(1.1, 1.0, 0.8))
	i.lathe("glow_nlamp", L + Vector3(0, 0.178, 0), [Vector2(0.001, 0), Vector2(0.009, 0.012), Vector2(0.007, 0.028), Vector2(0.001, 0.052)], 8)
	i.lathe("glass", L + Vector3(0, 0.17, 0), [Vector2(0.03, 0), Vector2(0.048, 0.05), Vector2(0.04, 0.10), Vector2(0.024, 0.16), Vector2(0.022, 0.24)], 16)
	nlamp = w.omni(L + Vector3(0, 0.24, 0), Color(1.0, 0.56, 0.22), 1.5, 8.0)
	nlamp.distance_fade_begin = 60.0
	nlamp.distance_fade_shadow = 60.0
	nlamp.visible = false
	spill = w.omni(Vector3(4.75, 1.9, 28.2), Color(1.0, 0.56, 0.22), 1.0, 5.0, false)      # отсвет окон на траве
	spill.distance_fade_begin = 60.0
	spill.visible = false
	i.lathe("enamel", t + Vector3(-0.16, 0.768, 0.30), [Vector2(0.001, 0), Vector2(0.03, 0), Vector2(0.045, 0.055), Vector2(0.042, 0.055), Vector2(0.026, 0.008), Vector2(0.001, 0.008)], 14)
	i.lathe("enamel", t + Vector3(0.14, 0.768, 0.34), [Vector2(0.001, 0), Vector2(0.07, 0), Vector2(0.095, 0.05), Vector2(0.08, 0.11), Vector2(0.03, 0.13), Vector2(0.012, 0.15), Vector2(0.001, 0.155)], 16, Color(0.55, 0.7, 0.8))
	var nb := MeshBuilder.new(79)
	nb.grid("cloth", 6, 8, func(u: float, v: float): return Vector3((u - 0.5) * 0.15, 0.002 + 0.006 * sin(u * 5.0) * v, (v - 0.5) * 0.21), Vector2(0.05, 0.07), Color(0.98, 0.94, 0.82))
	for k in 9:
		nb.box("soot", Vector3(-0.004 * (k % 3), 0.0085, -0.082 + k * 0.019), Vector3(0.112 - 0.016 * (k % 4), 0.0006, 0.0022), {"bev": 0.0, "solid": false})
	note = _mesh(nb, w, "nura")
	note.position = t + Vector3(-0.22, 0.768, -0.05)
	note.rotation.y = -1.35
	# стулья: один опрокинут, на другом раньше сидела хозяйка
	w.chair(i, Vector3(5.0, y, 33.05), 0.0)
	var cb := Basis(Vector3.UP, 0.7) * Basis(Vector3.RIGHT, -PI * 0.5)
	for q in [[Vector3(0, 0.45, 0), Vector3(0.40, 0.035, 0.40)], [Vector3(0, 0.88, -0.23), Vector3(0.36, 0.07, 0.018)], [Vector3(0, 0.66, -0.21), Vector3(0.36, 0.07, 0.018)]]:
		i.box("furn", Vector3(3.55, y + 0.22, 33.9) + cb * q[0], q[1], {"basis": cb, "col": Color(1.2, 1.1, 1.0), "solid": false})
	for q in [[-0.17, 0.17, 0.0, 0.45], [0.17, 0.17, 0.0, 0.45], [-0.17, -0.19, 0.0, 0.95], [0.17, -0.19, 0.0, 0.95]]:
		i.beam("furn", Vector3(3.55, y + 0.22, 33.9) + cb * Vector3(q[0], q[2], q[1]), Vector3(3.55, y + 0.22, 33.9) + cb * Vector3(q[0], q[3], q[1]), 0.035, 0.035, {"col": Color(1.2, 1.1, 1.0), "solid": false})
	w.col(Vector3(3.6, y + 0.2, 34.2), Vector3(0.6, 0.5, 0.9))
	# кровать под окнами, смятая постель
	var c := Vector3(4.75, y, 29.62)
	for sx in [-0.95, 0.95]:
		i.box("furn", c + Vector3(sx, 0.45, 0), Vector3(0.05, 0.9 if sx > 0 else 0.7, 0.85), {"col": Color(1.1, 0.95, 0.85), "bev": 0.012})
	i.box("furn", c + Vector3(0, 0.32, 0), Vector3(1.9, 0.16, 0.8), {"col": Color(1.0, 0.9, 0.8)})
	i.blob("cloth", c + Vector3(0, 0.46, 0), Vector3(1.85, 0.22, 0.80), 0.25, Color(0.5, 0.47, 0.40), Basis(), 0.02, 22)
	i.blob("cloth", c + Vector3(0.68, 0.62, 0), Vector3(0.42, 0.18, 0.62), 0.45, Color(0.70, 0.67, 0.60), Basis(), 0.04, 16)
	i.grid("cloth", 30, 18, func(u: float, v: float): return c + Vector3(-0.85 + u * 1.2 + 0.1 * sin(v * 5.0), 0.585 + 0.05 * absf(sin(u * 9.0 + v * 4.0)) + 0.03 * sin(v * 15.0 + u * 6.0) - 0.42 * smoothstep(0.72, 1.0, v), -0.36 + v * 0.88), Vector2(3.2, 3.0), Color(0.16, 0.20, 0.30))
	w.col(c + Vector3(0, 0.35, 0), Vector3(1.95, 0.7, 0.85))
	# сундук слева, половики
	i.box("plank", Vector3(0.42, y + 0.24, 31.9), Vector3(0.52, 0.46, 1.0), {"col": Color(0.6, 0.65, 0.75), "bev": 0.012})
	i.box("plank", Vector3(0.42, y + 0.50, 31.9), Vector3(0.56, 0.07, 1.04), {"col": Color(0.65, 0.7, 0.8), "bev": 0.02})
	w.col(Vector3(0.42, y + 0.27, 31.9), Vector3(0.56, 0.55, 1.04))
	i.box("carpet", Vector3(3.6, y + 0.006, 31.8), Vector3(2.6, 0.012, 1.7), {"uv": "fit", "solid": false, "bev": 0.0, "basis": Basis(Vector3.UP, -0.06), "col": Color(0.75, 0.8, 0.9)})
	# иконы в углу и портреты с выцарапанными лицами
	var nn := Vector3(-1, 0, -1).normalized()
	w.frame(i, "icon", Vector3(6.72, y + 1.85, 34.72), (nn + Vector3(0, -0.12, 0)).normalized(), 0.32, 0.4, Rect2(0, 0, 1, 1), 0.0, Color(1.5, 1.2, 0.7))
	i.box("furn", Vector3(6.72, y + 1.62, 34.72), Vector3(0.55, 0.025, 0.22), {"basis": Basis(Vector3.UP, 0.7854), "solid": false})
	for q in [[4.7, 0.44, 0.54, Rect2(0.554, 0, 0.393, 0.5), 0.05], [3.9, 0.60, 0.50, Rect2(0, 0.55, 0.5, 0.42), -0.04]]:
		var pc := Vector3(q[0], y + 1.65, 34.93)
		w.frame(i, "photos", pc, Vector3.FORWARD, q[1], q[2], q[3], q[4], Color(0.7, 0.6, 0.5))
		for k in 16:      # выцарапано
			var o := pc + Vector3(R.randf_range(-0.10, 0.10), R.randf_range(-0.02, 0.16), -0.016)
			i.beam("cloth", o - Vector3(R.randf_range(0.03, 0.09), R.randf_range(-0.06, 0.06), 0), o + Vector3(R.randf_range(0.03, 0.09), R.randf_range(-0.06, 0.06), 0), 0.004, 0.002, {"col": Color(0.9, 0.88, 0.8), "solid": false, "bev": 0.0})
	# свечные огарки: соседка боялась темноты
	var cn := func(p: Vector3, h: float):
		i.cyl("enamel", p, p + Vector3(0, h, 0), 0.014, 0.012, 9, {"col": Color(1.15, 1.05, 0.80), "cap": "enamel"})
		i.blob("enamel", p + Vector3(0, 0.004, 0), Vector3(0.07, 0.012, 0.06), 0.9, Color(1.1, 1.0, 0.78), Basis(), 0.2, 9)
		i.cyl("soot", p + Vector3(0, h, 0), p + Vector3(0.002, h + 0.012, 0), 0.0015, 0.001, 4)
	for q in [[3.45, 29.13], [3.72, 29.15], [4.0, 29.13], [5.5, 29.14], [5.85, 29.13]]:
		cn.call(Vector3(q[0], NF + 0.868, q[1]), R.randf_range(0.02, 0.07))
	for q in [[0.13, 31.0], [0.14, 31.3], [6.86, 32.2], [6.87, 32.6]]:
		cn.call(Vector3(q[0], NF + 0.868, q[1]), R.randf_range(0.02, 0.06))
	for k in 17:      # круг из свечей вокруг стула
		var a := TAU * k / 17
		cn.call(Vector3(5.0 + cos(a) * 0.72, y, 33.05 + sin(a) * 0.72), R.randf_range(0.015, 0.06))
	# зарубки на стене у двери: дни
	for k in 34:
		var gx := 2.35 + (k % 17) * 0.034 + (k % 17) / 5 * 0.02
		i.beam("soot", Vector3(gx, y + 1.42 - (k / 17) * 0.17, 29.076), Vector3(gx + R.randf_range(-0.006, 0.006), y + 1.53 - (k / 17) * 0.17, 29.076), 0.005, 0.003, {"solid": false, "bev": 0.0})
	# занавески
	w.curtains(0, 29.07, 1.0, 3.75, 0.9, 0.85, 1.15, i, Color(0.30, 0.16, 0.14), 0.16, NF)
	w.curtains(0, 29.07, 1.0, 5.75, 0.9, 0.85, 1.15, i, Color(0.30, 0.16, 0.14), 0.16, NF)
	w.curtains(1, 6.93, -1.0, 32.4, 0.9, 0.85, 1.15, i, Color(0.30, 0.16, 0.14), 0.2, NF)
	w.curtains(1, 0.07, 1.0, 31.2, 0.9, 0.85, 1.15, i, Color(0.30, 0.16, 0.14), 0.3, NF)
	_figure()


# сгорбленная фигура в платке, спиной к двери
func _figure() -> void:
	var b := MeshBuilder.new(90)
	var c := Vector3(5.0, NF, 33.05)
	# плечи и спина под шалью: внизу широко, вверху узко, наклон вперёд
	b.grid("carpet", 66, 26, func(u: float, v: float):
		var a: float = u * TAU
		var h := lerpf(1.13, 0.34, v) - 0.02 * sin(a * 11.0) * v
		var sh := smoothstep(0.0, 0.22, v)
		var rx := lerpf(0.055, 0.235, sh) * (1.0 + 0.10 * v) * (1.0 + 0.075 * sin(a * 9.0 + v * 3.0) * v)
		var rz := lerpf(0.055, 0.150, sh) * (1.0 + 0.30 * v) * (1.0 + 0.09 * sin(a * 7.0) * v)
		var lean := 0.20 * pow(maxf(1.0 - v, 0.0), 1.4) + 0.05 * sin(v * PI)
		return c + Vector3(cos(a) * rx, h, sin(a) * rz - 0.10 + lean), Vector2(2.0, 1.2), Color(0.55, 0.50, 0.50), true)
	# юбка до пола
	b.grid("cloth", 40, 12, func(u: float, v: float):
		var a: float = u * TAU
		var f := smoothstep(0.0, 0.5, v)
		var r := 0.19 + 0.08 * v + 0.012 * sin(a * 13.0) * v
		return c + Vector3(cos(a) * r, 0.56 - 0.55 * v * v, sin(a) * r * 1.1 + 0.03 + 0.20 * f * maxf(sin(a), 0.0)), Vector2(6, 2.2), Color(0.075, 0.075, 0.095), true)
	# голова в платке: ткань облегает затылок, стянута на шее и расходится по плечам
	b.grid("wallpaper2", 40, 26, func(u: float, v: float):
		var a: float = u * TAU
		var pr := [Vector3(0.004, 1.365, 0.150), Vector3(0.060, 1.350, 0.145), Vector3(0.095, 1.300, 0.135), Vector3(0.106, 1.235, 0.125), Vector3(0.098, 1.165, 0.105), Vector3(0.086, 1.115, 0.080), Vector3(0.105, 1.075, 0.050), Vector3(0.165, 1.025, 0.020), Vector3(0.215, 0.950, -0.005), Vector3(0.225, 0.880, -0.010), Vector3(0.225, 0.880, -0.010)]
		var k := clampf(v, 0.0, 1.0) * 8.999
		var q: Vector3 = pr[int(k)].lerp(pr[int(k) + 1], k - floorf(k))
		var back := maxf(-sin(a), 0.0)
		var fold := 0.018 * sin(a * 5.0 + v * 31.0) + 0.05 * sin(a * 8.0 + v * 4.0) * smoothstep(0.45, 0.9, v)
		return c + Vector3(cos(a) * q.x * (1.0 + fold), q.y - 0.16 * pow(back, 3.0) * smoothstep(0.7, 1.0, v) + 0.03 * absf(cos(a)) * smoothstep(0.8, 1.0, v), q.z + sin(a) * q.x * lerpf(1.18, 0.80, smoothstep(0.5, 0.9, v)) * (1.0 + fold)), Vector2(1.6, 1.0), Color(0.62, 0.50, 0.50), true)
	for s in [-1.0, 1.0]:
		b.grid("cloth", 14, 8, func(u: float, v: float):
			var a: float = u * TAU
			return c + Vector3(s * (0.23 - 0.05 * v), 0.92 - 0.36 * v, 0.05 + 0.20 * v) + Vector3(cos(a) * 0.062, 0, sin(a) * 0.066), Vector2(1, 1.2), Color(0.07, 0.055, 0.06), s < 0)
	granny = _mesh(b, w, "nura")
	granny.visible = false


# ---------------- дорога ----------------
func _road() -> void:
	var b := w.zone("road", "")
	# заборы вдоль дороги; у каждого соседа своя калитка
	for i in HUTS.size():
		var g := gate_at(i)
		var r: Rect2 = LOTS[i]
		w.fence(Vector2(r.position.x, g.y), Vector2(g.x - 0.66, g.y), b)
		w.fence(Vector2(g.x + 0.66, g.y), Vector2(r.end.x, g.y), b)
		for x in [-0.66, 0.66]:
			b.cyl("log", Vector3(g.x + x, -0.2, g.y), Vector3(g.x + x, 1.75, g.y), 0.08, 0.07, 9, {"cap": "endgrain"})
		hgates.append(_wicket(Vector3(g.x - 0.58, 0, g.y)))
	# дальние края участков и конец прогулки
	for q in [[Vector2(-33, 17), Vector2(-33, 2)], [Vector2(-33, 2), Vector2(-14, 2)], [Vector2(39, 1), Vector2(39, 17)], [Vector2(20, 1), Vector2(39, 1)], [Vector2(-26, 25), Vector2(-26, 38.5)],
			[Vector2(-26, 38.5), Vector2(-7, 38.5)], [Vector2(-7, 37), Vector2(-7, 38.5)], [Vector2(27.5, 25), Vector2(27.5, 38.5)], [Vector2(14, 38.5), Vector2(27.5, 38.5)], [Vector2(14, 37), Vector2(14, 38.5)],
			[Vector2(-34, 25), Vector2(-26, 25)], [Vector2(27.5, 25), Vector2(40, 25)]]:
		w.fence(q[0], q[1], b)
	# дальше дороги нет: завал из старых елей
	for q in [[-33.6, 1.0], [39.6, -1.0]]:
		var gx: float = q[0]
		for k in 4:
			var p := Vector3(gx + b.rng.randf_range(-0.5, 0.5), 0.25 + 0.36 * (k % 3), 16.6)
			var t := Vector3(gx + b.rng.randf_range(-0.7, 0.7), 0.35 + 0.30 * ((k + 1) % 3), 25.4)
			b.cyl("bark", p, t, 0.24, 0.16, 9, {"along": false, "cap": "endgrain"})
			for j in 16:
				var c0 := p.lerp(t, b.rng.randf_range(0.05, 0.97))
				var a0 := b.rng.randf() * TAU
				b.cyl("bark", c0, c0 + Vector3(cos(a0) * 0.8, absf(sin(a0)) * 0.9 + 0.1, b.rng.randf_range(0.1, 0.8)), 0.03, 0.006, 4, {"along": false})
		w.col(Vector3(gx, 1.5, 21), Vector3(1.0, 6, 9.5))
	# поваленная берёза и телега перегораживают дорогу
	var gy := func(x: float, z: float) -> float: return w.ground(x, z)
	var road := b
	b = MeshBuilder.new(93)
	var a := Vector3(-12.6, 0.42, 16.2)
	var e := Vector3(-10.4, 0.62, 25.6)
	b.cyl("birch", a, a.lerp(e, 0.5), 0.27, 0.22, 12, {"along": false, "cap": "endgrain"})
	b.cyl("birch", a.lerp(e, 0.5), e, 0.22, 0.13, 10, {"along": false})
	for k in 26:
		var p := a.lerp(e, b.rng.randf_range(0.35, 0.98))
		var an := b.rng.randf() * TAU
		var d := Vector3(cos(an), absf(sin(an)) * 0.9 + 0.1, 0.8) * b.rng.randf_range(0.5, 1.6)
		b.cyl("bark", p, p + d * 0.6, 0.035, 0.018, 5, {"along": false})
		b.cyl("bark", p + d * 0.6, p + d + Vector3(b.rng.randf_range(-0.3, 0.3), 0.2, 0.2), 0.018, 0.005, 4, {"along": false})
	birch = _mesh(b, w)
	b = MeshBuilder.new(94)
	road_cols.append(_wall(Vector3(-11.5, 1.5, 21), Vector3(0.6, 5, 9), Basis(Vector3.UP, 0.23)))
	var c := Vector3(13.2, 0, 21.4)
	var bs := Basis(Vector3.UP, 1.2) * Basis(Vector3.BACK, 0.10)
	var P := func(x: float, y: float, z: float) -> Vector3: return c + bs * Vector3(x, y, z)
	for k in 6:
		b.box("log", P.call(0, 0.78, -0.55 + k * 0.22), Vector3(2.9, 0.04, 0.21), {"basis": bs, "col": World.GREY * b.rng.randf_range(0.7, 1.0)})
	for s in [-1.0, 1.0]:
		b.box("log", P.call(0, 1.0, s * 0.70), Vector3(2.9, 0.36, 0.035), {"basis": bs * Basis(Vector3.RIGHT, s * 0.25), "col": World.GREY * 0.9})
		b.cyl("log", P.call(1.4, 0.7, s * 0.4), P.call(3.4, 0.25, s * 0.45), 0.04, 0.035, 7)
		for wx in [-0.95, 0.95]:
			for k in 18:
				var q0 := TAU * k / 18
				var q1 := TAU * (k + 1) / 18
				b.beam("wood", P.call(wx + cos(q0) * 0.48, 0.48 + sin(q0) * 0.48, s * 0.86), P.call(wx + cos(q1) * 0.48, 0.48 + sin(q1) * 0.48, s * 0.86), 0.06, 0.06, {"col": World.GREY * 0.8, "solid": false})
			for k in 8:
				b.beam("wood", P.call(wx, 0.48, s * 0.86), P.call(wx + cos(TAU * k / 8) * 0.46, 0.48 + sin(TAU * k / 8) * 0.46, s * 0.86), 0.035, 0.03, {"col": World.GREY * 0.8, "solid": false})
			b.cyl("wood", P.call(wx, 0.48, s * 0.76), P.call(wx, 0.48, s * 0.95), 0.08, 0.07, 9, {"cap": "endgrain"})
	b.blob("cloth", P.call(-0.3, 0.98, 0.0), Vector3(1.9, 0.45, 1.1), 0.7, Color(0.55, 0.45, 0.25), bs, 0.12, 20)
	cart = _mesh(b, w)
	b = road
	road_cols.append(_wall(Vector3(14.6, 1.5, 21), Vector3(0.6, 5, 9)))
	road_cols.append(_wall(c + Vector3(0, 0.7, 0), Vector3(3.0, 1.4, 1.8), Basis(Vector3.UP, 1.2)))
	free_cols.append(_wall(Vector3(-17.6, 0.5, 18.15), Vector3(9.8, 1.0, 0.7)))
	free_cols.append(_wall(Vector3(10.0, 0.7, 23.75), Vector3(3.0, 1.4, 1.8)))
	road_free(false)
	# столбы вдоль дороги, провод к дому Нюры
	for x in [-36.0, 34.0]:
		var p := Vector3(x, gy.call(x, 18.4), 18.4)
		b.cyl("log", p - Vector3(0, 0.3, 0), p + Vector3(0, 7.3, 0), 0.13, 0.10, 8, {"cap": "endgrain"})
		b.box("wood", p + Vector3(0, 6.9, 0), Vector3(0.09, 0.09, 1.3), {"col": World.GREY})
	for k in 14:
		var f := func(t: float) -> Vector3: return Vector3(-6.4, 7.0, 18.4).lerp(Vector3(3.0, 3.4, 28.7), t) - Vector3(0, 3.6 * t * (1.0 - t), 0)
		b.cyl("soot", f.call(k / 14.0), f.call((k + 1) / 14.0), 0.008, 0.008, 3)


func _wall(c: Vector3, s: Vector3, bs := Basis()) -> CollisionShape3D:
	w.col(c, s, bs)
	return w.body.get_child(-1)


# на прогулке берёза и телега лежат на обочине
func road_free(on: bool) -> void:
	for c in road_cols: c.disabled = on
	for c in free_cols: c.disabled = not on
	birch.transform = Transform3D()
	cart.transform = Transform3D()
	if on:
		var a := Vector3(-12.6, 0.0, 16.2)
		var bs := Basis(Vector3.UP, -PI * 0.5 - 0.23)
		birch.transform = Transform3D(bs, Vector3(-12.8, -0.12, 18.15) - bs * a)
		bs = Basis(Vector3.UP, -1.2)
		cart.transform = Transform3D(bs, Vector3(10.0, 0, 23.75) - bs * Vector3(13.2, 0, 21.4))


# подготовить село к прогулке
func roam() -> void:
	road_free(true)
	boards.visible = false
	boards_off.visible = true
	granny.visible = false
	prints.visible = false
	claws.visible = true


# ---------------- следы ночного гостя ----------------
# высота земли так, как её рисует сетка
func surface(x: float, z: float) -> float:
	var i := floorf((x + 46.0) / 0.8)
	var j := floorf((z + 44.0) / 0.8)
	var fx := (x + 46.0) / 0.8 - i
	var fz := (z + 44.0) / 0.8 - j
	var g := func(a: float, b: float) -> float:
		var q := Vector2(-46.0 + a * 0.8, -44.0 + b * 0.8)
		var pd := w.path_d(q)
		return w.ground(q.x, q.y) - 0.05 * (1.0 - smoothstep(0.25, 1.1, pd)) * float(pd < 1.0)
	var o: float = g.call(i, j)
	var s: float = g.call(i + 1, j + 1)
	if fx > fz:
		var r: float = g.call(i + 1, j)
		return o + (r - o) * fx + (s - r) * fz
	var d: float = g.call(i, j + 1)
	return o + (d - o) * fz + (s - d) * fx


func _marks() -> void:
	# царапины: четыре пальца, три удара; на наружной стороне двери
	var b := MeshBuilder.new(91)
	for q in [[0.18, 1.72, 0.62, -0.16], [0.42, 1.50, 0.80, 0.10], [0.24, 1.02, 0.66, 0.14]]:
		for k in 4:
			var x0: float = q[0] + k * 0.062
			var ln: float = q[2] * (0.80 + 0.2 * sin(k * 1.7 + 1.0))
			for lay in 2:
				b.grid("plaster" if lay else "soot", 3, 16, func(u: float, v: float):
					var ww := (0.0095 if lay else 0.0165) * pow(sin(clampf(v, 0.02, 0.98) * PI), 0.5)
					return Vector3(x0 + q[3] * v + 0.010 * sin(v * 9.0 + k) + (u - 0.5) * 2.0 * ww, q[1] - k * 0.015 - v * ln, 0.0195 + lay * 0.0012 + (0.034 if absf(q[1] - v * ln - k * 0.015 - 1.64) < 0.068 or absf(q[1] - v * ln - k * 0.015 - 0.30) < 0.068 else 0.0)), Vector2(0.1, 0.8), Color(0.85, 0.60, 0.38) if lay else Color.WHITE)
	claws = _mesh(b, w.door, "house")
	claws.visible = false
	# мокрые следы босых ног: от крыльца через калитку к дому Нюры
	var f := MeshBuilder.new(92)
	var pts := [Vector2(-3.4, 4.5), Vector2(-3.4, 7.2), Vector2(-1.7, 12.0), Vector2(-1.0, 16.5), Vector2(-0.9, 19.5), Vector2(1.5, 25.0), Vector2(1.5, 28.5)]
	var side := 1.0
	var left := 0.0
	for n in pts.size() - 1:
		var d: Vector2 = pts[n + 1] - pts[n]
		var L := d.length()
		d /= L
		var s := left
		while s < L:
			var c: Vector2 = pts[n] + d * s + Vector2(-d.y, d.x) * 0.13 * side
			var yy := -99.0
			if Rect2(-4.4, 4.2, 2.0, 1.45).has_point(c): yy = 0.519
			elif Rect2(0.6, 27.75, 1.8, 1.1).has_point(c): yy = 0.429
			elif Rect2(-4.4, 5.6, 2.0, 1.0).has_point(c) or Rect2(0.6, 26.9, 1.8, 0.9).has_point(c): yy = -99.0
			else: yy = surface(c.x, c.y) + 0.014
			if yy > -90.0:
				_foot(f, c, d, yy, side, yy > 0.4)
			side = -side
			s += 0.78
		left = s - L
	prints = _mesh(f, w)
	prints.visible = false


func _foot(b: MeshBuilder, c: Vector2, d: Vector2, y: float, side: float, flat: bool) -> void:
	var n := Vector2(-d.y, d.x) * side
	var P := func(l: float, a: float) -> Vector3:
		var q := c + d * l + n * a
		return Vector3(q.x, y if flat else surface(q.x, q.y) + 0.014, q.y)
	b.grid("soot", 6, 10, func(u: float, v: float):
		var ww := 0.034 + 0.020 * smoothstep(0.45, 0.8, v) - 0.010 * exp(-pow((v - 0.42) / 0.16, 2.0))
		ww *= pow(maxf(sin(clampf(v, 0.01, 0.99) * PI), 0.0), 0.35)
		return P.call(-0.17 + v * 0.29, (u - 0.5) * 2.0 * ww + 0.012 * sin(v * 3.0)), Vector2(0.1, 0.3), Color(0.9, 0.8, 0.7), true)
	for k in 5:      # длинные пальцы
		var a := -0.042 + k * 0.021
		var l := 0.155 - absf(k - 1.0) * 0.012
		b.grid("soot", 3, 4, func(u: float, v: float): return P.call(l - 0.02 + v * (0.065 - k * 0.006), a + (u - 0.5) * 0.017 * sin(clampf(v, 0.08, 0.92) * PI)), Vector2(0.05, 0.1), Color(0.9, 0.8, 0.7), true)


# свет в окне соседки: 0 — темно, 1 — лампа горит
func lamp_level(v: float) -> void:
	nlamp.visible = v > 0.01
	nlamp.light_energy = 4.2 * v
	spill.visible = v > 0.01
	spill.light_energy = 1.1 * v
	RenderingServer.global_shader_parameter_set("amb_d", Vector3(1.0, 0.50, 0.19) * 2.5 * v)
	for m in wins: m.visible = v > 0.01
	w.glow_set("glow_nlamp", "nura", Vector3(9.0, 4.2, 1.1) * v)


# свеча в доме со ставнями
func candle(v: float) -> void:
	hlamp.visible = v > 0.01
	hlamp.light_energy = 1.7 * v
	RenderingServer.global_shader_parameter_set("amb_e", Vector3(1.0, 0.46, 0.15) * 2.0 * v)
	w.glow_set("glow_candle", "hut1", Vector3(9.0, 4.0, 1.0) * v)
