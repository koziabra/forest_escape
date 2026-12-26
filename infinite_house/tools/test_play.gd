extends SceneTree
## Бот ходит по дому: проверяет подгрузку, столкновения, лестницы, сдвиг координат.
var g; var f := 0; var path := []; var stuck := 0; var fails := 0; var last := Vector3(); var floors := {}; var far := 0; var teleported := false; var nulls := 0; var maxms := 0.0; var t0 := 0; var goal
func _initialize():
	g = load("res://Main.tscn").instantiate(); root.add_child(g)
func _process(_d):
	f += 1
	if f == 2: g.start(int(OS.get_environment("SEED")) , OS.get_environment("NIGHT") == "1")
	if f < 3 or g.state == "load":
		if f > 3: f = 3; OS.delay_msec(5)
		return false
	if g.state == "dead": print("dead after rooms ", g.count); _end(); return true
	if g.cur == null: nulls += 1; return false
	floors[g.chunk_at(g.pos).y] = true
	# случайное блуждание: выбираем дверь и идём
	if goal == null or goal[0] != g.cur.id or stuck > 90:
		if stuck > 90: fails += 1; g.pos = g.pos
		stuck = 0
		var ps = g.cur.b.room.portals.filter(func(p): return g.rooms.has(HouseGen.other(p, g.cur.id)))
		if ps.is_empty(): return false
		var un = ps.filter(func(p): return not g.visited.has(HouseGen.other(p, g.cur.id)))
		var p = (un if un else ps).pick_random()
		if OS.has_environment("BIAS") and randf() < 0.75:      # уходим всё дальше на восток
			for q in (un if un else ps):
				if HouseGen.local_p(q, g.cur.id).x > HouseGen.local_p(p, g.cur.id).x: p = q
		goal = [g.cur.id, p]
	var lp = HouseGen.local_p(goal[1], g.cur.id); var o = g.off(Vector3i(g.cur.id.x, g.cur.id.y, g.cur.id.z))
	var tgt = Vector3(lp.x, 0, lp.y) + o
	var way = route(g.cur, g.pos - o, lp)
	var v = Vector3(way.x, 0, way.y) + o - g.pos
	v.y = 0
	var axis_d := absf(lp.x + o.x - g.pos.x) if goal[1].axis == 0 else absf(lp.y + o.z - g.pos.z)
	var side_d := absf(lp.y + o.z - g.pos.z) if goal[1].axis == 0 else absf(lp.x + o.x - g.pos.x)
	if axis_d < 0.7 and side_d < 0.2:          # стоим перед проёмом - прямо сквозь него
		var cc = lp - g.cur.b.room.rect.get_center()
		v = Vector3(signf(cc.x), 0, 0) if goal[1].axis == 0 else Vector3(0, 0, signf(cc.y))
	if OS.has_environment("DBG") and f % 50 == 0: print(g.pos, g.cur.id, " ", g.cur.b.type, g.cur.b.room.rect, " lp ", lp, " way ", way, " v ", v)
	g.yaw = atan2(-v.x, -v.z); g.hud.stick = Vector2(0, -1)
	if g.pos.distance_to(last) < 0.01: stuck += 1
	last = g.pos
	if f > int(OS.get_environment("FRAMES")): _end(); return true
	return false
func route(r, p, d) -> Vector2:
	var R = r.b.room.rect.grow(-0.08); var c := 0.2; var w := int(ceil(R.size.x / c)); var h := int(ceil(R.size.y / c))
	var ag := AStarGrid2D.new(); ag.region = Rect2i(0, 0, w, h); ag.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES; ag.update()
	for y in h: for x in w:
		var q = R.position + Vector2(x + .5, y + .5) * c
		for s in r.b.solids: if s.grow(0.3).has_point(q): ag.set_point_solid(Vector2i(x, y)); break
	if r.b.room.stair: 
		for y in h: for x in w:
			var ab = r.b.room.stair.ab(R.position + Vector2(x + .5, y + .5) * c)
			if ab.x > 1.3 and ab.x < 6.7 and ab.y < 1.8: ag.set_point_solid(Vector2i(x, y))
	var ci = func(q): return Vector2i(clampi(int((q.x - R.position.x) / c), 0, w - 1), clampi(int((q.y - R.position.y) / c), 0, h - 1))
	var inn = d + (r.b.room.rect.get_center() - d).sign() * (Vector2(.55, 0) if goal[1].axis == 0 else Vector2(0, .55))
	var a = ci.call(Vector2(p.x, p.z)); ag.set_point_solid(a, false); ag.set_point_solid(ci.call(inn), false)
	var pa = ag.get_id_path(a, ci.call(inn))
	if pa.size() < 3: return d
	return R.position + (Vector2(pa[2]) + Vector2(.5, .5)) * c
func _end():
	print("seed ", g.gen.world_seed, " rooms ", g.count, " notes ", g.got_notes.size(), " stuck ", fails, " nullcur ", nulls, " org ", g.org, " pos ", g.pos, " loaded rooms ", g.rooms.size(), " doors ", g.doors.size(), " chunks ", g.chunks.size(), " host ", g.host_on)
