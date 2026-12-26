extends SceneTree
# Робот проходит сюжет целиком, как игрок: ходит, смотрит, жмёт кнопки.
# godot --headless --fixed-fps 60 --path . -s tools/story_test.gd            (проверка)
# SHOTS=папка … -s tools/story_test.gd -- shots   (ещё и кадры; нужен экран)
# добавить day, night, day2, night2 или final — только часть сюжета
const FROM := {"day": "", "night": "ночь", "day2": "утро2", "night2": "вторая ночь", "final": "финал"}
var m
var p
var h
var shots := false
var warm := false
var fr := 0
var fails := 0
func _initialize() -> void:
	_run()
func snap(n: String, wait_f := 0) -> void:
	await fwait(wait_f)
	if not shots: return
	RenderingServer.render_loop_enabled = true
	for i in (3 if warm else 45): await process_frame      # первые кадры после запуска темнее настоящих
	warm = true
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
	while p.frozen: await process_frame
	for a in pts:
		var tg := Vector2(a[0], a[1])
		var t := 0
		while Vector2(p.global_position.x, p.global_position.z).distance_to(tg) > (0.15 if p.speed_k < 1.2 else 0.3) and t < 1500 and not p.frozen:
			var d := tg - Vector2(p.global_position.x, p.global_position.z)
			p.yaw = atan2(-d.x, -d.y); p.pitch = 0.0
			p.stick = Vector2(0, -minf(1.0, d.length() * (2.0 if p.speed_k < 1.2 else 9.0) + 0.25))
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
	print("OK  " if ok else "ОШИБКА  ", s, "" if ok else " (сейчас: %s)" % m.story.step)
func press(txt: String, mx := 1500) -> void:
	var t := 0
	while not (h.act_btn.visible and h.act_name == txt) and t < mx:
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
	var part := ""
	for q in FROM:
		if ar.has(q): part = q
	m.story_from = FROM.get(part, "")
	m.skip_menu = true
	root.add_child(m)
	current_scene = m
	while not m.ready_done: await process_frame
	p = m.player; h = m.hud
	# часть кончается там, где начинается следующая
	if part in ["", "day"]:
		await day()
		if part != "": await step("не спится")
	if part in ["", "night"]:
		await night()
		if part != "": await step("утро2")
	if part in ["", "day2"]:
		await day2()
		await step("вторая ночь")
	if part in ["", "night2"]: await night2()
	if part in ["", "night2", "final"]: await final()
	print("ИТОГ: ошибок ", fails)
	quit(fails)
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
	await step("утро2")
func day2() -> void:
	await step("утро2"); await snap("u01_утро", 260); await press("Встать")
	await step("к двери")
	for i in [40, 50, 40, 40]: await fwait(i); await snap("u02_встаю_%d" % p.t)
	await fwait(80)
	await go([[1.4, -2.4], [3.7, -1.6], [3.72, 0.2], [3.2, 0.55], [0.6, 0.6], [-0.7, 0.15], [-2.2, 0.2], [-2.4, 1.9], [-3.1, 2.9]])
	await look(Vector3(-3.4, 1.5, 4)); await press("Отодвинуть засов"); await snap("u03_засов", 62)
	await step("царапины"); await snap("u04_царапины", 200)
	while p.frozen: await process_frame
	await go([[-3.4, 3.4], [-3.4, 5.2]]); await step("следы"); await look(Vector3(-3.0, 0.3, 9)); await snap("u05_следы", 60)
	await go([[-3.4, 7.4], [-1.7, 12.0], [-1.0, 16.0]]); await look(Vector3(-0.8, 1.1, 17)); await press("Открыть калитку")
	await step("калитка"); await snap("u06_калитка", 74)
	while p.frozen: await process_frame
	await go([[-0.9, 16.4], [-0.9, 20.0]]); await look(Vector3(18.5, 3.6, 31.6)); await snap("u07_пожар", 90)
	await go([[1.5, 25.0], [1.5, 27.6]]); await step("соседка"); await look(Vector3(1.5, 1.5, 29.0)); await press("Постучать"); await snap("u08_стучу", 62)
	while p.frozen: await process_frame
	await snap("u09_открылась", 10)
	await go([[1.6, 28.4], [1.8, 30.6]]); await step("у Нюры"); await look(Vector3(4.3, 1.8, 35)); await snap("u10_внутри", 60)
	await go([[3.0, 31.8], [5.4, 32.2]]); await look(m.story.v.note.global_position); await press("Прочитать записку")
	await step("записка"); await snap("u11_беру", 66); await fwait(100); await press("Положить записку")
	await step("прочитал")
func night2() -> void:
	await step("вторая ночь"); await snap("w01_сижу", 200); await press("Встать", 2500)
	await step("к голосу"); await fwait(100)
	await go([[1.4, -2.4], [3.7, -1.6], [3.72, 0.2], [3.2, 0.55], [0.6, 0.6], [-0.7, 0.15], [-2.2, 0.2], [-2.4, 1.9], [-3.0, 2.9]])
	await look(Vector3(-3.4, 1.5, 4)); await press("Прислушаться"); await step("прислушался"); await snap("w02_слушаю", 150)
	await fwait(280); await snap("w03_удар", 0)
	await step("в доме"); await look(m.story.beast.eyes_pos(), 60); await snap("w04_в_доме", 40)
	await fwait(330); await look(Vector3(-3.4, 1.5, 4)); await press("Открыть дверь"); await step("бегство"); await snap("w05_открываю", 150)
	await step("погоня")
	# первый раз — стоим и ждём: должно догнать
	if p.on: p.toggle()
	await step("поймало"); await snap("w06_поймало", 14)
	await press("Попробовать ещё раз"); await step("погоня")
	while p.frozen: await process_frame
	await go([[-3.4, 5.2], [-3.4, 7.2], [-1.7, 12.0]])
	await look(m.story.beast.eyes_pos(), 30); await snap("w07_оглянулся", 0)
	var b0: Vector3 = m.story.beast.global_position
	await fwait(20)
	var ok: bool = m.story.beast.global_position.distance_to(b0) < 0.05
	if not ok: fails += 1
	print("OK  свет держит" if ok else "ОШИБКА  свет не держит")
	await go([[-1.0, 16.5], [-0.9, 19.5]]); await snap("w08_бегу", 0)
	await go([[1.5, 25.0], [1.5, 28.3]])
func final() -> void:
	await step("спасся"); await snap("x01_дверь", 95); await snap("x02_держу", 50)
	await step("Нюра"); await snap("x03_нюра", 60)
	while p.frozen: await process_frame
	await go([[2.8, 31.4], [3.6, 32.0]]); await step("голос"); await snap("x04_голос", 80)
	await step("темно"); await fwait(200); await snap("x05_темно", 0); p.toggle()
	await step("пусто"); await snap("x06_пусто", 60); await fwait(160)
	await look(m.story.beast.eyes_pos(), 20)
	await step("лицом к лицу"); await snap("x07_оно", 6); await snap("x08_бросок", 48); await snap("x08б_бросок", 12)
	await step("конец"); await snap("x09_конец", 230)
	await press("В меню")
	for i in 60:
		await fwait(10)
		if is_instance_valid(current_scene) and current_scene != m and current_scene.menu: break
	var again: bool = is_instance_valid(current_scene) and current_scene != m and current_scene.menu != null
	print("OK  вернулись в меню" if again else "ОШИБКА  меню после конца")
	if not again: fails += 1
