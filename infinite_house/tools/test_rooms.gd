extends SceneTree
func _init():
	RoomBuilder.setup()
	var gen := HouseGen.new(); gen.world_seed = 5
	var t := Time.get_ticks_usec(); var n := 0; var vmax := 0; var cnt := {}; var mx := 0; var blocked := 0
	for x in range(-7, 7):
		for z in range(-7, 7):
			for r in gen.chunk(Vector3i(x, 0, z)):
				var bb := RoomBuilder.new(); var t0 := Time.get_ticks_usec()
				var o := bb.build(r, 5); mx = maxi(mx, Time.get_ticks_usec() - t0); n += 1
				cnt[o.type] = cnt.get(o.type, 0) + 1
				var v := 0
				for k in o.surf: v += o.surf[k].v.size()
				if v > vmax: vmax = v; print(o.type, " ", v)
				if not bb._walkable(Rect2(-99, -99, 0, 0)): blocked += 1; print("blocked ", o.type, r.rect)
	print(n, " rooms; avg us ", (Time.get_ticks_usec() - t) / n, " max us ", mx, " verts max ", vmax, " blocked ", blocked); print(cnt)
	quit()
