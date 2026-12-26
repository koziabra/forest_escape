extends SceneTree
# Автопроход по точкам: godot --headless --fixed-fps 60 --path . -s tools/walk_test.gd
const W := [["крыльцо", -3.4, 7.2], ["", -3.4, 5.0], ["сени", -3.1, 2.9], ["", -2.4, 1.9], ["кухня", -2.4, 0.4], ["стол", -3.3, -0.5], ["", -2.0, 0.15], ["", -0.7, 0.15], ["зал", 0.6, 0.6], ["", 3.2, 0.55], ["", 3.72, -0.3], ["спальня", 3.7, -1.6],
	["кровать", 1.6, -2.4], ["", 3.7, -1.6], ["", 3.72, 0.2], ["икона", 4.3, 1.4], ["", 3.2, 0.55], ["", 0.5, 0.5], ["", -0.7, 0.15], ["", -2.2, 0.2], ["", -2.4, 1.9], ["", -3.4, 3.2], ["", -3.4, 7.2], ["", 6.0, 3.8], ["", 10.95, 0.6], ["", 10.95, -1.4], ["предбанник", 11.1, -2.4], ["", 11.5, -2.2], ["парная", 13.0, -2.4], ["", 11.5, -2.2], ["", 10.95, -1.4], ["", 10.95, 0.6], ["колодец", 3.4, 9.8], ["", -3.4, 8.0], ["", -7.5, 5.5], ["туалет", -9.0, -6.5], ["", -7.5, 5.5], ["", -1.7, 12.0], ["", -0.9, 16.0], ["дорога", -0.9, 20.0], ["", 1.5, 25.0], ["крыльцо Нюры", 1.5, 28.2], ["дом Нюры", 1.9, 30.6], ["", 4.0, 31.6], ["стол Нюры", 5.5, 32.1], ["", 4.0, 31.6], ["", 1.9, 30.6], ["", 1.5, 28.2], ["", 1.5, 25.0], ["телега", 9.0, 21.5], ["берёза", -9.0, 21.0]]
func _initialize() -> void:
	_run()
func _run() -> void:
	var m = load("res://Main.tscn").instantiate()
	m.story_on = false
	root.add_child(m)
	while not m.ready_done: await process_frame
	var p = m.player
	var vl = m.world.village
	Village.set_leaf(vl.gate, Village.GATE_OPEN)
	Village.set_leaf(vl.ndoor, Village.DOOR_OPEN)
	var bad := 0
	for w in W:
		var t := 0
		var tg := Vector2(w[1], w[2])
		while Vector2(p.global_position.x, p.global_position.z).distance_to(tg) > 0.15 and t < 1400:
			var d := (tg - Vector2(p.global_position.x, p.global_position.z)).normalized()
			p.yaw = 0.0
			p.stick = d
			await physics_frame
			t += 1
		if t >= 1400:
			bad += 1
			print("ЗАСТРЯЛ -> ", w, " стоит ", p.global_position)
			p.global_position = Vector3(tg.x, p.global_position.y + 0.2, tg.y)
		elif w[0] != "":
			print("ok ", w[0], " y=%.2f" % p.global_position.y, " пол=", "дерево" if p.on_wood() else "трава")
	print("ИТОГ: застреваний ", bad)
	quit()
