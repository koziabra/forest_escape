extends SceneTree
# Робот проходит сюжет целиком, как игрок: ходит, смотрит, жмёт кнопки.
# godot --headless --fixed-fps 60 --path . -s tools/story_test.gd            (проверка)
# SHOTS=папка … -s tools/story_test.gd -- shots   (ещё и кадры; нужен экран)
# добавить day или night — только половина сюжета
var m
var p
var h
var shots := false
var fr := 0
var fails := 0
func _initialize() -> void:
	_run()
func snap(n: String, wait_f := 0) -> void:
	await fwait(wait_f)
	if not shots: return
	RenderingServer.render_loop_enabled = true
	for i in 3: await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("SHOTS"), n])
	RenderingServer.render_loop_enabled = false
func fwait(n: int) -> void:
	for i in n: await process_frame
func look(q: Vector3, n := 40) -> void:
	for i in n:
		var d: Vector3 = q - p.cam.global_position
		p.yaw = atan2(-d.x, -d.z); p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await process_frame
func go(pts: Array) -> void:
	for a in pts:
		var tg := Vector2(a[0], a[1])
		var t := 0
		while Vector2(p.global_position.x, p.global_position.z).distance_to(tg) > 0.15 and t < 1500:
			var d := tg - Vector2(p.global_position.x, p.global_position.z)
			p.yaw = atan2(-d.x, -d.y); p.pitch = 0.0
			p.stick = Vector2(0, -minf(1.0, d.length() * 2.0 + 0.25))
			await physics_frame
			t += 1
		if t >= 1500:
			fails += 1
			print("ЗАСТРЯЛ -> ", a, " стоит ", p.global_position)
	p.stick = Vector2.ZERO
func step(s: String, mx := 1500) -> void:
	var t := 0
	while m.story.step != s and t < mx:
		await process_frame
		t += 1
	var ok: bool = m.story.step == s
	if not ok: fails += 1
	print("OK  " if ok else "ОШИБКА  ", s, "" if ok else " (сейчас: %s)" % m.story.step, "  цель: ", h.goal_l.text)
func press(txt: String, mx := 1500) -> void:
	var t := 0
	while not (h.act_btn.visible and h.act_btn.text.ends_with(txt)) and t < mx:
		await process_frame
		t += 1
	if t >= mx:
		fails += 1
		print("ОШИБКА  нет кнопки «", txt, "»")
		return
	await snap("k_" + txt.replace(" ", "_"))
	var e := InputEventKey.new()
	e.physical_keycode = KEY_E; e.pressed = true
	root.push_input(e, true)
	await process_frame
func _run() -> void:
	var ar := OS.get_cmdline_user_args()
	shots = ar.has("shots")
	# кадры ожидания не рисуем (нужен --fixed-fps 60; убрать, если появятся GPU-частицы)
	RenderingServer.render_loop_enabled = false
	m = load("res://Main.tscn").instantiate()
	if ar.has("night"): m.story_from = "ночь"
	root.add_child(m)
	current_scene = m
	while not m.ready_done: await process_frame
	p = m.player; h = m.hud
	if not ar.has("night"): await day()
	if ar.has("day"):
		await step("не спится")
		print("ИТОГ: ошибок ", fails)
		quit(fails)
		return
	await night()
func day() -> void:
	await step("утро")
	await look(Vector3(0.6, 2.4, 0)); await snap("t01_утро", 420)
	await go([[-1.6, 12], [-3.4, 8.2], [-3.4, 5.2]])
	await look(Vector3(-3.4, 1.5, 4)); await press("Открыть дверь")
	await step("вход"); await snap("t02_дверь", 78)
	await fwait(110)
	await go([[-3.4, 3.2], [-2.4, 1.9]])
	await step("осмотр")
	await go([[-2.4, 0.2], [-2.6, -0.4]]); await look(Vector3(-3.9, 1.4, -2.6)); await snap("t03_кухня_днём", 150)
	await go([[-2.0, 0.15], [-0.7, 0.15], [0.35, 1.0]]); await look(Vector3(-1.1, 2.12, 1.65)); await snap("t04_портреты", 240)
	await go([[0.6, 0.6], [3.2, 0.55], [3.72, -0.3], [3.7, -1.6], [1.8, -2.3]]); await look(Vector3(0, 1.1, -3.3)); await snap("t05_спальня_днём", 200)
	await step("вечер"); await fwait(420)
	await look(Vector3(-1.3, 1.9, 0.2)); await snap("t06_вечер", 60)
	await go([[3.2, 0.55], [3.72, -0.3], [3.7, -1.6], [1.4, -2.45]]); await look(Vector3(0, 1.2, -3.2)); await press("Лечь спать")
	await step("лёг"); await snap("t07_лежу", 170)
func night() -> void:
	await step("не спится"); await snap("t08_не_спится", 400)
	await press("Встать")
	await step("на кухню"); await fwait(110)
	await go([[1.4, -2.4]]); await snap("t09_ночь_спальня", 30)
	await go([[3.7, -1.6], [3.72, 0.2], [3.2, 0.55]]); await snap("t10_ночь_зал", 30)
	await go([[0.6, 0.6], [-0.7, 0.15], [-1.6, 0.15]])
	await step("кухня"); await look(Vector3(-3.6, 0.8, -1.2)); await snap("t11_кастрюля", 170)
	await go([[-2.6, 0.0], [-3.4, -0.35]]); await look(Vector3(-4.27, 1.35, -0.92)); await press("Взять фонарь")
	await step("оглянись"); await snap("t11б_взял", 12); await fwait(190)
	await go([[-2.6, 0.0], [-1.95, -0.3]]); await look(Vector3(-3.0, 1.9, 4)); await look(m.story.beast.eyes_pos(), 60)
	await step("глаза"); await snap("t12_глаза", 130)
	await fwait(20)
	p.toggle()
	await look(m.story.beast.eyes_pos() - Vector3(0, 0.6, 0), 30)
	await step("существо"); await snap("t13_фонарь", 60)
	await go([[-2.35, 0.7], [-2.5, 1.9], [-3.2, 2.7]]); await look(m.story.beast.eyes_pos() - Vector3(0, 0.7, 0), 60); await snap("t14_смотрит", 30)
	await press("Закрыть дверь")
	await step("дверь"); await snap("t15_закрываю", 84)
	await press("Запереть на замок")
	await step("заперто"); await snap("t16_засов", 68)
	await fwait(700)
	await go([[-2.4, 1.9], [-2.2, 0.2], [-0.7, 0.15], [0.6, 0.6], [3.2, 0.55], [3.72, -0.3], [3.7, -1.6], [1.4, -2.45]]); await look(Vector3(0, 1.2, -3.2)); await press("Лечь в кровать")
	await step("кровать"); await snap("t17а_одеяло", 150); await snap("t17_под_одеялом", 150)
	await step("конец"); await snap("t18_конец", 60)
	await press("Начать сначала")
	await fwait(20)
	var again: bool = is_instance_valid(current_scene) and current_scene != m and current_scene.scene_file_path == "res://Main.tscn"
	print("OK  игра началась заново" if again else "ОШИБКА  перезапуск")
	if not again: fails += 1
	print("ИТОГ: ошибок ", fails)
	quit(fails)
