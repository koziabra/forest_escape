extends SceneTree
# Снимки для проверки: godot --path . -s tools/shots.gd -- имя1 имя2
const V := {
	"gate": [Vector3(-1.0, 1.65, 15.6), Vector3(0.6, 2.4, 0)], "porch": [Vector3(-2.6, 1.7, 9.2), Vector3(-3.4, 1.7, 4)], "yard": [Vector3(3.5, 1.7, 13.0), Vector3(10.5, 1.2, 0)],
	"banya": [Vector3(9.4, 1.7, 3.6), Vector3(12.0, 1.2, -2)], "banya_a": [Vector3(11.3, 1.9, -1.8), Vector3(10.4, 1.3, -4.6)], "banya_b": [Vector3(13.9, 1.85, -1.75), Vector3(12.9, 1.0, -4.3)], "banya_c": [Vector3(12.45, 1.9, -2.3), Vector3(14.8, 1.0, -3.6)],
	"seni": [Vector3(-3.4, 2.15, 3.7), Vector3(-2.3, 1.7, 1.2)], "seni2": [Vector3(-4.4, 2.15, 1.7), Vector3(-1.5, 1.6, 3.0)], "kitchen": [Vector3(-2.4, 2.15, 0.8), Vector3(-4.0, 1.4, -2.6)], "stove": [Vector3(-4.3, 2.15, 0.2), Vector3(-1.9, 1.4, -2.6)], "buffet": [Vector3(-3.2, 2.15, -1.6), Vector3(-3.9, 1.5, 1.0)],
	"hall": [Vector3(0.1, 2.15, 0.35), Vector3(3.6, 1.3, 2.8)], "hall2": [Vector3(4.5, 2.15, 3.2), Vector3(0.0, 1.4, -0.3)], "hall3": [Vector3(2.9, 2.15, 0.3), Vector3(4.6, 1.9, 3.8)], "tv": [Vector3(1.0, 2.15, 1.0), Vector3(2.2, 1.3, 3.8)], "wardrobe": [Vector3(1.5, 2.15, 0.8), Vector3(-1.0, 1.7, 2.6)],
	"road": [Vector3(-1.0, 1.65, 18.0), Vector3(3.0, 1.8, 30)], "road_l": [Vector3(1.0, 1.65, 21.0), Vector3(-16, 1.4, 28)], "road_r": [Vector3(3.0, 1.65, 21.0), Vector3(19, 1.6, 29)], "west": [Vector3(-7.0, 1.65, 12.0), Vector3(-24, 2.2, 8.5)], "east": [Vector3(14.0, 1.65, 12.0), Vector3(29, 2.2, 8)],
	"nura": [Vector3(1.5, 1.7, 26.0), Vector3(3.0, 1.8, 32)], "nura_a": [Vector3(1.5, 2.05, 29.7), Vector3(5.2, 1.0, 33.2)], "nura_b": [Vector3(6.3, 2.05, 34.2), Vector3(1.5, 1.2, 30.0)], "nura_c": [Vector3(5.2, 2.05, 31.6), Vector3(6.5, 1.2, 32.5)],
	"scare": [Vector3(-10.4, 1.75, 9.1), Vector3(-10.55, 1.45, 7.6)], "puddle": [Vector3(-1.2, 1.7, 14.2), Vector3(-2.0, 0.2, 10.8)], "shelf": [Vector3(0.6, 2.15, 1.2), Vector3(-0.6, 1.5, 2.9)],
	"bedroom": [Vector3(4.2, 2.15, -1.4), Vector3(-0.2, 1.1, -3.3)], "mirror": [Vector3(1.2, 2.15, -2.2), Vector3(4.6, 1.6, -1.6)], "back": [Vector3(-9.0, 1.7, 9.5), Vector3(-10.6, 1.0, -4)],
}
func _initialize() -> void:
	_run()
func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var off := a.has("off")
	var out := OS.get_environment("SHOTS")
	# кадры ожидания не рисуем (нужен --fixed-fps 60; убрать, если появятся GPU-частицы)
	RenderingServer.render_loop_enabled = false
	var main = load("res://Main.tscn").instantiate()
	main.story_on = false
	root.add_child(main)
	while not main.ready_done: await process_frame
	main.hud.black.visible = false
	var p = main.player
	p.set_physics_process(false)
	for n in V:
		if a.size() > (1 if off else 0) and not a.has(n): continue
		var e: Vector3 = V[n][0]
		var d: Vector3 = (V[n][1] - e).normalized()
		p.yaw = atan2(-d.x, -d.z); p.pitch = asin(d.y); p.yaw_s = p.yaw; p.pitch_s = p.pitch
		p.global_position = e - Vector3(0, 1.6, 0)
		p.reset_physics_interpolation()
		p.head.global_position = e
		main.inside = 1.0 if World.HOUSE.has_point(Vector2(e.x, e.z)) or World.BANYA.has_point(Vector2(e.x, e.z)) or World.NURA.has_point(Vector2(e.x, e.z)) else 0.0
		p.on = not off; p.torch.visible = not off; p.bounce.visible = not off
		for i in 12: await process_frame
		p.torch.global_basis = p.cam.global_basis
		RenderingServer.render_loop_enabled = true
		for i in 3: await process_frame
		root.get_texture().get_image().save_png("%s/%s%s.png" % [out, n, "_off" if off else ""])
		print(n, " draw ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prim ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		RenderingServer.render_loop_enabled = false
	quit()
