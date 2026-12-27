extends SceneTree
# Ноги и земля: проходим лужу, грязь и пол соседки. godot --headless --fixed-fps 60 --path . -s tools/steps_test.gd
var fails := 0
func _initialize() -> void:
	_run()
func ok(c: bool, t: String) -> void:
	if not c: fails += 1
	print("OK  " if c else "ОШИБКА  ", t)
func _run() -> void:
	var m = load("res://Main.tscn").instantiate()
	m.story_on = false
	root.add_child(m)
	while not m.ready_done: await process_frame
	var p = m.player
	var fx = p.body.fx
	m.world.village.roam()      # дорога свободна
	Village.set_leaf(m.world.village.ndoor, Village.DOOR_OPEN)
	var go := func(pts: Array):
		for tg: Vector2 in pts:
			for i in 1500:
				var d := tg - Vector2(p.global_position.x, p.global_position.z)
				if d.length() < 0.15: break
				if i == 1499: ok(false, "застрял у %s" % p.global_position)
				p.yaw = atan2(-d.x, -d.y)
				p.stick = Vector2(0, -1)
				await physics_frame
		p.stick = Vector2.ZERO
		for i in 60: await process_frame
	ok(fx.map.size() == 3 * 65536, "карта сырости на месте")
	p.place(Vector3(3.4, 1.0, 1.0), 0.0)
	await go.call([Vector2(3.4, 0.6), Vector2(0.6, 0.6)])
	ok(fx.count.floor == 0, "чистые ботинки не пачкают пол")
	p.place(Vector3(-12, 0.2, 21.3), 0.0)
	await go.call([Vector2(13, 21.5)])
	print(fx.count, " грязь ", fx.mud, " вода ", fx.wet)
	ok(fx.count.water >= 3, "лужи брызгают")
	ok(fx.count.mud >= 3, "в грязи остаются следы")
	ok(fx.mud[0] > 0.2 and fx.mud[1] > 0.2, "ботинки испачкались")
	ok(fx.marks.has("земля") and fx.marks["земля"].mm.visible_instance_count >= fx.count.mud, "отпечатки на земле")
	await go.call([Vector2(1.5, 25.0), Vector2(1.5, 28.2), Vector2(1.9, 30.6), Vector2(4.0, 31.6)])
	print(fx.count, " грязь ", fx.mud)
	ok(fx.count.floor >= 4 and fx.marks.has("nura"), "грязные следы в доме Нюры")
	for i in 5: await go.call([Vector2(2.0, 31.0), Vector2(4.0, 31.6)])
	ok(fx.mud[0] < 0.12, "грязь с ботинок сошла")
	for i in 400: fx._mark(0, Vector3(0, 0, 21), Vector3.UP, Basis(), 0.0, 1.0)
	ok(fx.marks["земля"].mm.visible_instance_count == 260, "старые следы заменяются новыми")
	print("ИТОГ: ошибок ", fails)
	quit(fails)
