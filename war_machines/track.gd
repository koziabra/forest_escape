extends MultiMeshInstance3D
## Живая гусеница: звенья бегут по контуру катков и повторяют ход подвески.

var step := 0.2
var sprockets: Array = []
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
	multimesh.instance_count = int((z1 - z0 + 1.0) * 2.3 / step) + int(2.0 / step)
	for z in [z0 - 0.3, z1 + 0.3]: # ведущая звёздочка и ленивец
		var s := MeshInstance3D.new()
		var sp := [["lathe", [Vector2(-w * 0.4, 0), Vector2(-w * 0.4, 0.2), Vector2(-w * 0.25, 0.25), Vector2(w * 0.25, 0.25), Vector2(w * 0.4, 0.2), Vector2(w * 0.4, 0)], Vector3.ZERO, "paint", Vector3(0, 90, 0), 18], ["lathe", [Vector2(-w * 0.45, 0), Vector2(-w * 0.45, 0.08), Vector2(w * 0.45, 0.08), Vector2(w * 0.45, 0)], Vector3.ZERO, "metal", Vector3(0, 90, 0), 12]]
		for i in 11: sp.append(["box", Vector3(w * 0.6, 0.06, 0.05), Vector3(0, cos(i * TAU / 11), sin(i * TAU / 11)) * 0.27, "metal", Vector3(i * 360.0 / 11, 0, 0)])
		s.mesh = P._mesh("sprk%.2f" % w, sp)
		s.position = Vector3(x, y + 0.1, z)
		add_child(s)
		sprockets.append(s)
	refresh()

func refresh() -> void:
	for s in sprockets: s.rotation.x = -travel / 0.3
	var pts: Array[Vector2] = [] # (z, y) по контуру
	for h in hubs:
		pts.append(Vector2(h.get_parent().position.z, h.position.y - float(h.get_meta("r"))))
	var rear := Vector2(z1 + 0.3, 0.1)
	var front := Vector2(z0 - 0.3, 0.1)
	for a in [-50, -10, 30, 60, 90]:
		pts.append(rear + Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * 0.32)
	for a in [90, 120, 150, 190, 230]:
		pts.append(front + Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * 0.32)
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
			t.setup(keys[i].x, keys[i].y, run.map(func(k): return nodes[k].get_node("wheel")))
			out.append(t)
			run = []
	return out
