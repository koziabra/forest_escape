extends SceneTree
func _init():
	var bad := 0; var nob := 0; var nr := 0; var areas := []; var t := Time.get_ticks_usec(); var fl := 0; var thin := 0
	for s in 4:
		var g = load("res://house_gen.gd").new(); g.world_seed = s * 77 + 1
		for x in range(-9, 9):
			for z in range(-9, 9):
				var c := Vector3i(x * (1 if s < 3 else 100000000), s, z)
				var rs = g.chunk(c); nr += rs.size()
				var seen := {0: true}; var q := [0]
				while q:
					for p in rs[q.pop_back()].portals:
						if Vector3i(p.a.x, p.a.y, p.a.z) == c and Vector3i(p.b.x, p.b.y, p.b.z) == c:
							for k in [p.a.w, p.b.w]:
								if not seen.has(k): seen[k] = true; q.append(k)
				if seen.size() != rs.size(): bad += 1
				for r in rs:
					areas.append(r.rect.get_area()); fl += int(r.up); thin += int(minf(r.rect.size.x, r.rect.size.y) < 1.8)
				for d in 2:
					if g._border(c, d).is_empty(): nob += 1
	areas.sort()
	print("rooms ", nr, " unconnected ", bad, " borders without doors ", nob, " flights ", fl, " thin ", thin, " area min/med/max ", areas[0], " ", areas[areas.size() / 2], " ", areas[-1], " us/chunk ", (Time.get_ticks_usec() - t) / 1296)
	quit()
