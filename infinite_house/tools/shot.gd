extends SceneTree
## Снимки комнат: TYPES=living,bath OUT=/путь
var g; var f := 0; var list; var i := 0; var wait := 0
func _initialize():
	list = OS.get_environment("TYPES").split(","); g = load("res://Main.tscn").instantiate(); root.add_child(g)
func _process(_d):
	f += 1
	if f == 2: g.start(int(OS.get_environment("SEED")), false); g.stamina = 1
	if f < 3 or g.state == "load" or g.build_queue or g.tasks or g.ready_chunks: return false
	if wait == 0:
		if i >= list.size(): quit(); return false
		if list[i] == "menu": g.show_menu(); g.hud.visible = false
		else:
			g.menu.visible = false
			# самая подходящая комната этого типа
			var best = null; var bs := -1.0
			var gg := HouseGen.new(); gg.world_seed = g.gen.world_seed
			for id in g.rooms:
				var r = g.rooms[id].b; var a: float = r.room.rect.get_area(); var nm = r.type
				if nm == list[i] and a > bs: bs = a; best = id
			if best == null or OS.has_environment("FORCE"):     # перестраиваем подходящую комнату под нужный тип
				var tt = RoomBuilder.TYPES[list[i]]; best = null; bs = -1
				for id in g.rooms:
					var a: float = g.rooms[id].b.room.rect.get_area()
					if a >= tt[1] and a <= minf(tt[2], 90) and a > bs and not g.rooms[id].b.room.stair: bs = a; best = id
				if best == null: print("no ", list[i]); i += 1; return false
				g.rooms[best].node.queue_free()
				g._make_room(RoomBuilder.new().build(g.rooms[best].b.room, g.gen.world_seed, list[i]), g.chunks[Vector3i(best.x, best.y, best.z)])
			var r = g.rooms[best]; var q = r.b.room.rect.grow(-0.55); var o = g.off(Vector3i(best.x, best.y, best.z))
			var c = r.b.room.rect.get_center(); var bp = null; var bd := -1.0
			for cx in 9: for cz in 9:
				var p = q.position + q.size * Vector2(cx / 8.0, cz / 8.0); var free := true
				for s in r.b.solids: if s.grow(0.3).has_point(p): free = false
				if free and p.distance_to(c) > bd: bd = p.distance_to(c); bp = p
			g.pos = Vector3(bp.x, 0, bp.y) + o; g.eye_y = g.pos.y; g.cur = r
			var v = Vector3(c.x, 0, c.y) + o - g.pos; g.yaw = atan2(-v.x, -v.z); g.pitch = -0.12
			if OS.has_environment("HOST"):
				g.hud.touch = true; g.nightmare = true; g.host_on = true; g.host_t = 50; g.host.visible = true; g.host_floor = best.y; g.state = "play"
				g.host.position = g.pos + v.normalized() * 3.0; g.host.rotation.y = atan2(v.x, v.z)
			print(list[i], " ", r.b.lamp.mode, " ", r.b.room.rect.size)
	wait += 1
	if wait == 5:
		root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/%s.png" % list[i]); i += 1; wait = 0
	return false
