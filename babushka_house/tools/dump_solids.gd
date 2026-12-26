extends SceneTree
# Выгружает непрозрачные детали и источники света для tools/bake_light.py
func _initialize() -> void:
	var w = load("res://world.gd").new()
	root.add_child(w)
	var t := Time.get_ticks_msec()
	w.build()
	print("build ms ", Time.get_ticks_msec() - t)
	var out := {"boxes": [], "lights": {}, "moon": [w.MOON.x, w.MOON.y, w.MOON.z]}
	var tris := 0
	for z in w.zones:
		var n := 0
		for m in w.zones[z][0].bufs: n += w.zones[z][0].bufs[m].i.size() / 3
		tris += n
		print(z, " tris ", n, " surf ", w.zones[z][0].bufs.size())
		for s in w.zones[z][0].solids:
			var q: Transform3D = s[0]
			out.boxes.append([q.basis.x.x, q.basis.x.y, q.basis.x.z, q.basis.y.x, q.basis.y.y, q.basis.y.z, q.basis.z.x, q.basis.z.y, q.basis.z.z, q.origin.x, q.origin.y, q.origin.z, s[1].x, s[1].y, s[1].z])
	print("total ", tris)
	for l in ["lamp", "porch", "ember", "icon_l"]:
		var p: Vector3 = w.get(l).position
		out.lights[l] = [p.x, p.y, p.z]
	var f := FileAccess.open("res://build/solids.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	quit()
