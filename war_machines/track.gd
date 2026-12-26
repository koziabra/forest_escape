extends MultiMeshInstance3D
## Живая гусеница: звенья бегут по контуру катков и повторяют ход подвески.

var step := 0.2
var sprockets: Array = []
var ends: Array = []     # [центр (z, y), радиус ленты] спереди и сзади
var x := 0.0
var y := 0.0
var z0 := 0.0
var z1 := 0.0
var hubs: Array = []   # узлы катков от переднего к заднему
var travel := 0.0

func setup(px: float, py: float, wheels: Array) -> void:
	x = px
	y = py
	hubs = wheels
	z0 = wheels[0].get_parent().position.z
	z1 = wheels[-1].get_parent().position.z
	var P = load("res://parts.gd")
	var g: Dictionary = wheels[0].get_meta("g")
	var w := float(wheels[0].get_meta("w"))
	step = P.val("track", g, "lnk")
	var gr: float = P.val("track", g, "grs") / 100.0
	# звено: траки, гребень, грунтозацеп и пальцы
	var it := [["box", Vector3(w, 0.045, step * 0.84), Vector3.ZERO, "dark"], ["box", Vector3(0.05, 0.11, step * 0.4), Vector3(0, 0.07, 0), "dark"], ["cyl", Vector3(0.018, w * 1.04, 0.018), Vector3(0, 0, step * 0.5), "metal", Vector3(0, 0, 90)]]
	if gr > 0.0:
		it.append(["box", Vector3(w * 0.96, gr, 0.03), Vector3(0, -0.02 - gr * 0.5, 0), "metal"])
	var bm: Mesh = P._mesh("link%s" % [[w, step, gr]], it)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = bm
	multimesh.instance_count = int((z1 - z0 + 1.6) * 2.3 / step) + int(2.0 / step)
	var body: Dictionary = wheels[0].get_meta("body", {})
	for i in bm.get_surface_count(): # свой цвет звеньев
		var tm: Material = P.tint(bm.surface_get_material(i), g, body, bm.surface_get_material(i))
		if tm:
			if multimesh.mesh == bm: multimesh.mesh = bm.duplicate()
			multimesh.mesh.surface_set_material(i, tm)
	for e in 2: # звёздочка и ленивец: каждый настраивается у своей крайней детали
		var h: Node3D = wheels[0 if e == 0 else -1]
		var gg: Dictionary = h.get_meta("g")
		var k: float = P.val("track", gg, "sprd") / 100.0
		var nt := int(P.val("track", gg, "sprt"))
		var ov: float = P.val("track", gg, "ovr")
		var at := Vector2(z0 - ov if e == 0 else z1 + ov, h.get_parent().position.y - py + 0.1 + float(P.val("track", gg, "sph")))
		ends.append([at, 0.32 * k])
		var s := MeshInstance3D.new()
		var sp := [["lathe", [Vector2(-w * 0.4, 0), Vector2(-w * 0.4, 0.2 * k), Vector2(-w * 0.25, 0.25 * k), Vector2(w * 0.25, 0.25 * k), Vector2(w * 0.4, 0.2 * k), Vector2(w * 0.4, 0)], Vector3.ZERO, "paint", Vector3(0, 90, 0), 18], ["lathe", [Vector2(-w * 0.45, 0), Vector2(-w * 0.45, 0.08 * k), Vector2(w * 0.45, 0.08 * k), Vector2(w * 0.45, 0)], Vector3.ZERO, "metal", Vector3(0, 90, 0), 12]]
		for i in nt: sp.append(["box", Vector3(w * 0.6, 0.06, minf(0.05, k * 0.6 / nt)), Vector3(0, cos(i * TAU / nt), sin(i * TAU / nt)) * 0.27 * k, "metal", Vector3(i * 360.0 / nt, 0, 0)])
		s.mesh = P._mesh("sprk%s" % [[w, k, nt]], sp)
		P._paint(s, gg, body, Vector3i(roundi(px), roundi(py), roundi(at.x)), "track")
		s.position = Vector3(x, y + at.y, at.x)
		add_child(s)
		sprockets.append(s)
	refresh()

func refresh() -> void:
	for s in sprockets: s.rotation.x = -travel / 0.3
	var pts: Array[Vector2] = [] # (z, y) по контуру
	for h in hubs:
		pts.append(Vector2(h.get_parent().position.z, h.get_parent().position.y - y + h.position.y - float(h.get_meta("r"))))
	for a in [-50, -10, 30, 60, 90]:
		pts.append(ends[1][0] + Vector2.from_angle(deg_to_rad(a)) * ends[1][1])
	for a in [90, 120, 150, 190, 230]:
		pts.append(ends[0][0] + Vector2.from_angle(deg_to_rad(a)) * ends[0][1])
	pts.append(pts[0])
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	var n := multimesh.instance_count
	var gap := total / n
	var pos := fposmod(travel, gap)
	var seg := 0
	var acc := 0.0
	var ln := pts[0].distance_to(pts[1])
	for i in n:
		while pos > acc + ln and seg < pts.size() - 2:
			acc += ln
			seg += 1
			ln = pts[seg].distance_to(pts[seg + 1])
		var t := (pos - acc) / maxf(ln, 0.001)
		var p := pts[seg].lerp(pts[seg + 1], t)
		var d := (pts[seg + 1] - pts[seg]).normalized()
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT, -atan2(d.y, d.x)), Vector3(x, y + p.y, p.x)))
		pos += gap

## Создаёт гусеницы для всех непрерывных рядов. nodes: клетка -> узел детали.
static func build_all(nodes: Dictionary, parent: Node3D) -> Array:
	var out := []
	var keys := nodes.keys()
	keys.sort_custom(func(a, b): return [a.x, a.y, a.z] < [b.x, b.y, b.z])
	var run := []
	for i in keys.size():
		run.append(keys[i])
		if i == keys.size() - 1 or keys[i + 1] != keys[i] + Vector3i(0, 0, 1):
			var t = load("res://track.gd").new()
			parent.add_child(t)
			t.setup(nodes[run[0]].position.x, keys[i].y, run.map(func(k): return nodes[k].get_node("wheel")))
			out.append(t)
			run = []
	return out
