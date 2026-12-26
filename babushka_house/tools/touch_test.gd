extends SceneTree
# Имитация касаний: godot --headless --fixed-fps 60 --path . -s tools/touch_test.gd
func _initialize() -> void:
	_run()
func touch(i: int, p: Vector2, on: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i; e.position = p; e.pressed = on
	root.push_input(e, true)
func drag(i: int, p: Vector2, r: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i; e.position = p; e.relative = r
	root.push_input(e, true)
func _run() -> void:
	var m = load("res://Main.tscn").instantiate()
	m.story_on = false
	root.add_child(m)
	while not m.ready_done: await process_frame
	for i in 600: await process_frame
	var p = m.player
	var z: float = p.global_position.z
	touch(0, Vector2(200, 500), true)
	drag(0, Vector2(200, 400), Vector2(0, -100))
	for i in 60: await process_frame
	print("ходьба: ", "OK" if z - p.global_position.z > 1.0 else "ОШИБКА", " ", z - p.global_position.z)
	touch(1, Vector2(900, 300), true)
	drag(1, Vector2(1000, 300), Vector2(100, 0))
	for i in 3: await process_frame
	print("осмотр: ", "OK" if absf(p.yaw) > 0.2 else "ОШИБКА")
	m.hud.torch_state(true); m.hud.btn.visible = true      # как на телефоне
	touch(2, m.hud.btn.get_global_rect().get_center(), true)
	for i in 3: await process_frame
	print("фонарь на ходу: ", "OK" if not p.on else "ОШИБКА")
	touch(0, Vector2(200, 400), false)
	for i in 60: await process_frame
	print("остановка: ", "OK" if p.stick == Vector2.ZERO and Vector2(p.velocity.x, p.velocity.z).length() < 0.1 else "ОШИБКА")
	var got := [false]
	p.act.connect(func(): got[0] = true)
	touch(3, m.hud.btn.get_global_rect().get_center() + Vector2(-400, -400), true)
	for i in 3: await process_frame
	var idle: bool = not got[0]
	touch(3, Vector2.ZERO, false)
	m.hud.action("Проверка")
	for i in 3: await process_frame
	touch(4, m.hud.act_btn.get_global_rect().get_center(), true)
	for i in 3: await process_frame
	print("кнопка действия: ", "OK" if idle and got[0] else "ОШИБКА")
	quit()
