extends SceneTree
# Робот проходит меню и прогулку: открывает двери, заходит в каждый дом, читает записки.
# godot --headless --fixed-fps 60 --path . -s tools/roam_test.gd -- menu|home|west|east|sleep
var m
var p
var h
var r
var fails := 0
func _initialize() -> void:
	_run()
func ok(c: bool, t: String) -> void:
	if not c: fails += 1
	print("OK  " if c else "ОШИБКА  ", t)
func fwait(n: int) -> void:
	for i in n: await process_frame
func tap(q: Vector2) -> void:
	for on in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0; e.position = root.get_screen_transform() * q; e.pressed = on
		Input.parse_input_event(e)
		await fwait(3)
func item(txt: String) -> void:      # нажать строку меню пальцем
	for i in 60:
		await process_frame
		if m.menu and not m.menu.busy and m.menu.box.has_node(txt.replace(" ", "_")): break
	if m.menu == null or not m.menu.box.has_node(txt.replace(" ", "_")):
		ok(false, "нет строки меню «%s»" % txt)
		return
	await fwait(4)
	await tap(m.menu.box.get_node(txt.replace(" ", "_")).get_global_rect().get_center())
func has(txt: String) -> bool:
	return m.menu != null and m.menu.box.has_node(txt.replace(" ", "_"))
func loc(i: int, x: float, z: float) -> Vector2:      # местные координаты дома -> мир
	return (Village.HUTS[i][0] as Vector2) + Vector2(x, z).rotated(-Village.HUTS[i][1])
func go(pts: Array) -> void:
	while p.frozen: await process_frame
	for tg: Vector2 in pts:
		var t := 0
		while Vector2(p.global_position.x, p.global_position.z).distance_to(tg) > 0.18 and t < 1500:
			var d := tg - Vector2(p.global_position.x, p.global_position.z)
			p.yaw = atan2(-d.x, -d.y); p.pitch = 0.0
			p.stick = Vector2(0, -minf(1.0, d.length() * 2.0 + 0.25))
			await physics_frame
			t += 1
		if t >= 1500: ok(false, "застрял на пути к %s, стоит %s" % [tg, p.global_position])
	p.stick = Vector2.ZERO
func use(at: Vector3, nm: String) -> void:
	for i in 40:
		var d: Vector3 = at - p.cam.global_position
		p.yaw = atan2(-d.x, -d.z); p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await process_frame
	if h.act_name != nm:
		ok(false, "нет руки «%s» у %s (есть «%s»), стоит %s" % [nm, at, h.act_name, p.global_position])
		return
	p.try_act()
	await fwait(4)
func door(e: Dictionary, want_open: bool, nm: String) -> void:
	await use(r.knob_of(e.d), "дверь")
	while p.frozen: await process_frame
	await fwait(3)
	var an: float = absf(e.d.node.rotation.y - e.d.yaw)
	ok((an > 1.0) == want_open, "%s: %s" % [nm, "открыта" if want_open else "закрыта"])
func note(i: int) -> void:
	var n: Array = r.v.papers[i]
	await use(n[0].global_position, "записка")
	await fwait(80)
	ok(h.sheet != null and h.sheet.visible, "записка %d читается" % (i + 1))
	p.try_act()
	while p.frozen: await process_frame
	await fwait(40)
	ok(not h.sheet.visible, "записка %d убрана" % (i + 1))
func hut(i: int, inner: Array, back: Array) -> void:
	var g := Village.gate_at(i)
	var s := 1.0 if i < 2 else -1.0      # с какой стороны дорога
	await go([g + Vector2(0, s * 0.95)])
	await door(r.doors[3 + i], true, "калитка %d" % (i + 1))
	await go([g + Vector2(0.05, -s * 0.9), Village.porch_at(i, 3.0), Village.porch_at(i, 0.85)])
	if i < 3: await door(r.doors[7 + i], true, "дом %d" % (i + 1))
	await go(inner)
	ok(World.hut_in(Vector2(p.global_position.x, p.global_position.z)) == i, "внутри дома %d (пол %.2f)" % [i + 1, p.global_position.y])
	await note(i)
	await go(back)
	if i < 3:
		await door(r.doors[7 + i], false, "дом %d изнутри" % (i + 1))
		await door(r.doors[7 + i], true, "дом %d снова" % (i + 1))
	var dx: float = -Village.HUTS[i][2] + 1.1
	await go([loc(i, dx, Village.HUTS[i][3] - 0.9), Village.porch_at(i, 0.9), Village.porch_at(i, 3.0), g + Vector2(0.05, -s * 0.9), g + Vector2(0, s * 1.2)])
func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var part: String = a[0] if a.size() > 0 else "menu"
	Save.file = "user://save_test_%s.cfg" % part      # настоящее сохранение не трогаем
	Save.done = part != "menu"
	Save.part = ""
	Save.write()
	RenderingServer.render_loop_enabled = false
	m = load("res://Main.tscn").instantiate()
	root.add_child(m)
	current_scene = m
	while not m.ready_done: await process_frame
	await fwait(130)
	ok(m.menu != null and has("Новая игра") and has("Настройки"), "меню открылось")
	if part == "menu":
		await menu_part()
	else:
		await item("Гулять по селу")
		await item("Утро")
		while m.story == null or m.story.step != "прогулка": await process_frame
		p = m.player; h = m.hud; r = m.story
		await fwait(300)
		ok(p.visible and not p.frozen and p.active, "прогулка началась")
		await call(part)
	print("ИТОГ %s: ошибок %d" % [part, fails])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.file))
	quit(fails)
func menu_part() -> void:
	ok(not has("Гулять по селу") and not has("Продолжить"), "до финала прогулка скрыта")
	for i in 4:      # все виды камеры
		await fwait(700)
		ok(m.menu.view == int(m.menu.t / Menu.SHOT) % 4, "вид %d" % (m.menu.view + 1))
	await item("Настройки")
	ok(m.menu.box.get_child_count() >= 3, "настройки")
	await item("Назад")
	await item("Новая игра")
	while m.story == null: await process_frame
	p = m.player; h = m.hud
	await fwait(420)
	ok(m.story.step == "утро" and p.active and p.visible and not h.black.visible, "новая игра началась")
	p.pause.emit()
	await fwait(30)
	ok(paused and has("Вернуться") and not has("Время суток"), "пауза")
	await item("Вернуться")
	await fwait(60)
	ok(not paused and m.menu == null and p.active, "снова играем")
	p.pause.emit()
	await item("Выйти в меню")
	for i in 60:
		await fwait(5)
		if is_instance_valid(current_scene) and current_scene != m and current_scene.menu: break
	ok(current_scene != m and current_scene.menu != null, "вышли в меню")
func home() -> void:
	await go([Vector2(-1.7, 12), Vector2(-3.4, 7.6), Vector2(-3.4, 5.0)])
	await door(r.doors[0], true, "бабушкин дом")
	await go([Vector2(-3.4, 3.2), Vector2(-3.0, 2.9)])
	await door(r.doors[0], false, "бабушкин дом изнутри")
	await door(r.doors[0], true, "бабушкин дом снова")
	await go([Vector2(-3.4, 3.2), Vector2(-3.4, 7.6), Vector2(-1.7, 12), Vector2(-0.85, 16.0)])
	await door(r.doors[1], true, "калитка")
	await go([Vector2(-0.9, 16.6), Vector2(-0.9, 20), Vector2(1.5, 25), Vector2(1.5, 28.1)])
	await door(r.doors[2], true, "дом Нюры")
	await go([Vector2(1.8, 30.6), Vector2(4.0, 31.6), Vector2(5.5, 32.1)])
	await use(r.v.note.global_position, "записка"); await fwait(60)
	ok(h.sheet != null and h.sheet.visible, "записка Нюры")
	p.try_act()
	while p.frozen: await process_frame
	await go([Vector2(4.0, 31.6), Vector2(1.8, 30.4)])
	await door(r.doors[2], false, "дом Нюры изнутри")
func west() -> void:
	p.place(Vector3(-0.9, 0.1, 20.5), 0.0)
	await go([Vector2(-10, 21.5), Vector2(-13, 23.4)])
	await hut(2, [loc(2, -2.6, 1.7), loc(2, -1.0, 1.0), loc(2, -0.8, 0.5)], [loc(2, -1.4, 1.2), loc(2, -2.4, 1.3)])
	await go([Vector2(-20, 21.5), Vector2(-26.4, 20.5)])
	await hut(0, [loc(0, -2.7, 1.6), loc(0, -1.6, 0.5), loc(0, 0.2, 0.5), loc(0, 0.3, 1.6), loc(0, 1.7, 1.75), loc(0, 1.9, -0.8), loc(0, 1.7, 1.75), loc(0, 0.3, 1.6), loc(0, 0.2, 0.3), loc(0, -1.2, -0.1)], [loc(0, -1.8, 1.0), loc(0, -2.5, 1.45)])
	await go([Vector2(-30, 21)])
func east() -> void:
	p.place(Vector3(-0.9, 0.1, 20.5), 0.0)
	await go([Vector2(9, 21.0), Vector2(20, 21.5)])
	await hut(3, [loc(3, -2.5, 2.4), loc(3, -2.9, 1.8), loc(3, -2.95, -0.3), loc(3, -1.35, -0.7)], [loc(3, -2.95, -0.3), loc(3, -2.9, 1.8)])
	await go([Vector2(26.2, 20.5)])
	await hut(1, [loc(1, -3.1, 1.8), loc(1, 0.5, 1.9), loc(1, 1.35, 1.95), loc(1, 2.3, 1.2), loc(1, 2.5, -1.3), loc(1, 2.3, 1.2), loc(1, 1.35, 1.95), loc(1, 0.5, 1.9), loc(1, -2.4, 1.6), loc(1, -2.45, 0.2)], [loc(1, -2.4, 1.4), loc(1, -2.9, 1.65)])
	await go([Vector2(33, 21)])
func sleep() -> void:
	r.doors[0].d.col.disabled = true
	p.place(Vector3(1.4, World.F0 + 0.02, -2.4), 0.0)
	await fwait(20)
	await use(Story.BED, "кровать")
	for i in 1500:
		await process_frame
		if r.tod == "evening" and not p.frozen: break
	ok(r.tod == "evening" and not p.frozen and p.bed_k == 0.0 and p.on, "проснулся вечером")
	p.pause.emit()
	await item("Время суток")
	await item("Ночь")
	await fwait(420)
	ok(r.tod == "night" and not p.frozen and m.menu == null, "время из паузы: ночь")
	# глаза в лесу
	p.place(Vector3(-0.9, 0.1, 20.5), 0.0)
	r.eyes_in = 0.5
	var seen := false
	for i in 3000:
		await process_frame
		if r.beast.visible: seen = true; break
	ok(seen, "глаза в лесу загорелись")
	for i in 900: await process_frame
	ok(r.eyes_in > 0.0, "и погасли")
