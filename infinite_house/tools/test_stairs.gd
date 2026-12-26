extends SceneTree
## Поднимается и спускается по найденным лестницам; координаты блока - миллиарды метров от старта.
var g; var f := 0; var jobs := []; var phase := 0; var t := 0; var ok := 0; var bad := 0; var st; var c0
func _initialize():
	g = load("res://Main.tscn").instantiate(); root.add_child(g)
func setup():
	var gg := HouseGen.new(); gg.world_seed = 9
	for x in 60:
		var c := Vector3i(50000000 + x, -3, -70000000)
		if gg.has_flight(c): jobs.append(c)
	jobs = jobs.slice(0, 10)
func go():
	c0 = jobs[0]; st = g.gen.stair_of(c0.x, c0.z) if g.gen.world_seed == 9 else null
	var h := HouseGen.new(); h.world_seed = 9; st = h.stair_of(c0.x, c0.z)
	var p = st.pt(0.8, 0.8)
	g.start(9, false, {"chunk": c0, "pos": Vector3(p.x, 0, p.y), "visited": {}, "notes": {}}); phase = 0; t = 0
func _process(_d):
	f += 1
	if f == 1: setup()
	if f == 2: go()
	if f < 3: return false
	if g.state == "load": OS.delay_msec(3); return false
	t += 1
	var tgt = st.pt([7.3, 0.7][phase], 0.8); var v = Vector3(tgt.x, 0, tgt.y) + g.off(c0) - g.pos; v.y = 0
	g.yaw = atan2(-v.x, -v.z); g.hud.stick = Vector2(0, -1)
	if v.length() < 0.25 or t > 200:
		var fl = g.chunk_at(g.pos).y - c0.y; var want = [1, 0][phase]
		if fl == want and t <= 200 and absf(g.pos.y - g.off(c0).y - want * 3.2) < 0.01: ok += 1
		else: bad += 1; print("FAIL ", c0, " phase ", phase, " floor ", fl, " y ", g.pos.y, " left ", v)
		t = 0; phase += 1
		if phase == 2:
			jobs.pop_front()
			if jobs.is_empty(): print("stairs ok ", ok, " bad ", bad); quit(); return false
			go()
	return false
