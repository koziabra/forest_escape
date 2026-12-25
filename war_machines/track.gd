extends MultiMeshInstance3D
## Живая гусеница: звенья бегут по контуру катков и повторяют ход подвески.

const STEP := 0.2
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
	var bm := BoxMesh.new()
	bm.size = Vector3(float(wheels[0].get_meta("w")), 0.07, STEP * 0.86)
	bm.material = preload("res://parts.gd").mat("dark")
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = bm
	multimesh.instance_count = int((z1 - z0 + 1.0) * 2.3 / STEP) + 14
	refresh()

func refresh() -> void:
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
