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
	touch(2, m.hud.btn.get_global_rect().get_center(), true)
	for i in 3: await process_frame
	print("фонарь на ходу: ", "OK" if not p.on else "ОШИБКА")
	touch(0, Vector2(200, 400), false)
	for i in 60: await process_frame
	print("остановка: ", "OK" if p.stick == Vector2.ZERO and Vector2(p.velocity.x, p.velocity.z).length() < 0.1 else "ОШИБКА")
	quit()
