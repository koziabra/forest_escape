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
			var q: Transform3D = w.zones[z][2] * s[0]
			out.boxes.append([q.basis.x.x, q.basis.x.y, q.basis.x.z, q.basis.y.x, q.basis.y.y, q.basis.y.z, q.basis.z.x, q.basis.z.y, q.basis.z.z, q.origin.x, q.origin.y, q.origin.z, s[1].x, s[1].y, s[1].z])
	print("total ", tris)
	var np: Vector3 = w.village.nlamp.position
	out.lights["nlamp"] = [np.x, np.y, np.z]
	np = w.village.hlamp.position
	out.lights["hcandle"] = [np.x, np.y, np.z]
	for l in ["lamp", "porch", "ember", "icon_l"]:
		var p: Vector3 = w.get(l).position
		out.lights[l] = [p.x, p.y, p.z]
	# все треугольники — для мелких теней (tools/bake_ao.py)
	var tf := FileAccess.open("res://build/tris.bin", FileAccess.WRITE)
	for z in w.zones:
		for m in w.zones[z][0].bufs:
			if m == "glass" or m == "lace" or m.begins_with("glow"):
				continue
			var b = w.zones[z][0].bufs[m]
			var pv := PackedVector3Array()
			pv.resize(b.i.size())
			for k in b.i.size():
				pv[k] = w.zones[z][2] * b.v[b.i[k]]
			tf.store_buffer(pv.to_byte_array())
	out["trees"] = []
	for c in w.get_children():
		if c is MeshInstance3D and c.scale.x > 0.5 and c.mesh is ArrayMesh and c.position.length() > 3.0 and absf(c.position.y) < 1.5:
			out.trees.append([c.position.x, c.position.z])
	var gh := PackedFloat32Array()
	for j in 440:
		for i in 592:
			gh.append(w.ground(-34.0 + (i + 0.5) * 0.125, -16.0 + (j + 0.5) * 0.125))
	out["ground"] = Array(gh)
	var f := FileAccess.open("res://build/solids.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	quit()
