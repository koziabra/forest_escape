extends Node
## Экстремальные случаи: пресс, молот, вышка, крыша, 200 км/ч, ремонт, замедление.
## godot --headless --fixed-fps 60 --path crash_drive tests/StressTest.tscn -- <номер машины>
var m

func _ready() -> void:
	m = load("res://Main.tscn").instantiate()
	add_child(m)
	m.set_physics_process(false)
	m.sel = int(OS.get_cmdline_user_args()[0])
	var U := Basis(Vector3.UP, 0)
	var cases := [
		["пресс 12 с", Transform3D(U, Vector3(60, 0.03, 80)), Vector3.ZERO, 720],
		["молот 8 с", Transform3D(U, Vector3(0, 0.03, -72)), Vector3.ZERO, 480],
		["вышка", Transform3D(U, Vector3(-102, 12.05, 12)), Vector3(0, 0, -16), 240],
		["на крышу 4 м", Transform3D(Basis(Vector3.BACK, PI), Vector3(20, 4.0 + m.specs[m.sel].H, 60)), Vector3.ZERO, 180],
		["стена 200 км/ч", Transform3D(U, Vector3(-52, 0.03, -80)), Vector3(0, 0, -55), 180],
		["боком в столб 60 км/ч", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-66, 0.03, -90)), Vector3(0, 0, -16.7), 180],
	]
	for c: Array in cases:
		m._go(0)
		m.set_physics_process(false)
		m.car.place(c[1], c[2])
		var worst := 0.0
		var spread := 0.0
		var bad := false
		var up := 0.0
		for i in c[3]:
			var u := Time.get_ticks_usec()
			m.map.animate(1.0 / 60.0)
			m.map.step(1.0 / 60.0)
			m.view.tick()
			for v in m.others:
				if not v.car.asleep: v.tick()
			worst = maxf(worst, (Time.get_ticks_usec() - u) / 1000.0)
			up = maxf(up, m.car.frame_vel.y)
			bad = bad or m.car.broken
		var car: SoftCar = m.car
		for i in car.n - 4:
			spread = maxf(spread, car.x[i].distance_to(car.frame * car.center_rest))
		var mr := 0.0
		for i in car.n - 4:
			mr = maxf(mr, car.rest_x[i].distance_to(car.center_rest))
		var lost := 0
		for w in car.wheels: lost += 0 if w.attached else 1
		var hh := 0.0
		for i in car.n - 4: hh = maxf(hh, car.x[i].y)
		print("%s | %s: %s, урон %.0f кДж, верх кузова %.2f м, разброс %.2f (целая %.2f), скорость %.2f, отскок вверх %.1f м/с, панелей потеряно %d, колёс %d, стёкла %s, тик макс %.0f мс" % [car.spec.name, c[0], "ВЗРЫВ" if bad else "ок", car.damage_energy / 1000, hh, spread, mr, car.frame_vel.length(), up, 12 - m.view.parts.size(), lost, m.view.panes, worst])
	# ремонт и замедление
	m._repair()
	m._set_slow(true)
	for i in 100: m.map.step(1.0 / 480.0)
	m._set_slow(false)
	m._to_menu()
	print("ремонт/замедление/меню: ок, урон %.1f" % m.car.damage_energy)
	get_tree().quit()
