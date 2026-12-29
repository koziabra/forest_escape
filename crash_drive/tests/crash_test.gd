extends SceneTree
## Краш-тесты без графики:
## godot --headless --path crash_drive -s tests/crash_test.gd -- <номер машины | all>

func run(car: SoftCar, w: World, secs: float) -> void:
	for i in int(secs * 60):
		w.step(1.0 / 60.0)

func front(c: SoftCar) -> float:
	# статическое смятие: насколько перёд приблизился к салону
	var m := 0.0
	for i in 4:
		for j in 2:
			var id := c.slot_node[c.slot(i, j, 0)]
			m = maxf(m, (c.frame.affine_inverse() * c.x[id]).z - c.rest_x[id].z)
	return m

func mom(c: SoftCar) -> float:
	var m := 0.0
	for i in c.n:
		m += c.vel[i].z / c.w[i]
	return m

func ts() -> float:
	return Time.get_ticks_usec() / 1000.0

func _init() -> void:
	var arg := OS.get_cmdline_user_args()
	var ids := range(6) if arg.is_empty() or arg[0] == "all" else [int(arg[0])]
	for id: int in ids:
		var s := CarSpecs.all()[id]
		var w := World.new()
		var c := SoftCar.new(s, w)
		w.cars.append(c)
		c.is_player = true
		c.place(Transform3D(Basis(), Vector3(0, 0.02, 0)))
		var t0 := Time.get_ticks_usec()
		run(c, w, 3.0)
		var ms := (Time.get_ticks_usec() - t0) / 180000.0
		print("== %s: узлов %d балок %d точек %d | %.2f мс/тик" % [s.kind, c.n, c.bn, c.pn, ms])
		var hub := c.frame.affine_inverse() * c.x[c.wheels[0].hub]
		print("  покой: y=%.3f скорость=%.4f пластика=%.1f Дж, нагрузка перед/зад %.0f/%.0f Н, ход %.3f" % [c.frame.origin.y, c.frame_vel.length(), c.damage_energy, c.wheels[0].load, c.wheels[2].load, hub.y - s.wheel_r])
		# разгон до 100
		c.throttle = 1.0
		var t := 0.0
		while c.speed < 27.78 and t < 30:
			run(c, w, 0.1)
			t += 0.1
		var line := "  0-100: %.1f с" % t
		c.throttle = 0.0
		c.brake = 1.0
		var z0 := c.frame.origin.z
		t = 0.0
		while c.speed > 0.5 and t < 15:
			run(c, w, 0.05)
			t += 0.05
		print(line, " | тормозной путь со 100: %.1f м | пластика %.1f Дж | снос %.2f" % [absf(c.frame.origin.z - z0), c.damage_energy, c.frame.origin.x])
		# поворот на 60 км/ч
		c = SoftCar.new(s, w)
		w.cars = [c]
		c.is_player = true
		c.place(Transform3D(Basis(), Vector3(0, 0.02, 0)), Vector3(0, 0, -16.7))
		c.steer_in = 1.0
		c.throttle = 0.4
		run(c, w, 1.5)
		var a0 := c.frame_vel
		run(c, w, 0.1)
		print("  вираж: %.2f g, крен %.1f°, x=%.1f" % [(c.frame_vel - a0).length() / 0.1 / 9.81, rad_to_deg(asin(c.frame.basis.x.y)), c.frame.origin.x])
		# стена 56 км/ч
		for mode in ["стена 56 км/ч", "столб 50 км/ч", "стена 100 км/ч", "падение 5 м", "стена 10 км/ч", "стена 64 км/ч 40%", "бордюр 80 км/ч"]:
			var w2 := World.new()
			if mode.ends_with("40%"):
				w2.add_prim(Transform3D(Basis(), Vector3(-s.W * 0.1 - 2.0, 1.5, -8)), Vector3(2, 1.5, 1))
			elif mode.begins_with("бордюр"):
				w2.add_prim(Transform3D(Basis(), Vector3(-2, 0.0, -10)), Vector3(2, 0.13, 0.3))
			elif mode.begins_with("стена"):
				w2.add_prim(Transform3D(Basis(), Vector3(0, 1.5, -1.3 - s.L * 0.5)), Vector3(4, 1.5, 1))
			elif mode.begins_with("столб"):
				w2.add_prim(Transform3D(Basis(), Vector3(0, 2, -0.5 - s.L * 0.5)), Vector3(0.16, 2, 0), true)
			c = SoftCar.new(s, w2)
			w2.cars = [c]
			c.is_player = true
			var v := {"стена 56 км/ч": 15.6, "столб 50 км/ч": 13.9, "стена 100 км/ч": 27.8, "падение 5 м": 0.0, "стена 10 км/ч": 2.8, "стена 64 км/ч 40%": 17.8, "бордюр 80 км/ч": 22.0}[mode] as float
			c.place(Transform3D(Basis(), Vector3(0, 5.0 if v == 0.0 else 0.02, 0)), Vector3(0, 0, -v))
			# скорость непосредственно перед ударом
			var vi := v
			var reb := 0.0
			var ke := 0.0
			var mc := 0.0
			for i in 150:
				w2.step(1.0 / 60.0)
				if c.damage_energy < 50: ke = 0.5 * s.mass * c.frame_vel.length_squared(); vi = c.frame_vel.length()
				mc = maxf(mc, c.wheels[0].comp)
				reb = maxf(reb, c.frame_vel.z)
			var lost := 0
			for q in c.wheels:
				if not q.attached: lost += 1
			print("  %s: удар %.1f м/с, смятие %.0f мм, пик %.0f g, пластика %.0f из %.0f кДж, отскок %.1f м/с, мотор %.2f, колёс потеряно %d, ход %.2f, вмятин %d%s" % [mode, vi, front(c) * 1000, c.g_peak, c.damage_energy / 1000, ke / 1000, reb, c.engine_health, lost, mc, c.dents.size(), " ВЗРЫВ" if c.broken else ""])
		# лобовое двух машин, 50 + 50 км/ч: импульс должен сохраниться
		var w3 := World.new()
		var a := SoftCar.new(s, w3)
		var b := SoftCar.new(CarSpecs.all()[1], w3)
		w3.cars = [a, b]
		a.place(Transform3D(Basis(), Vector3(0, 0.02, 4)), Vector3(0, 0, -13.9))
		b.place(Transform3D(Basis(Vector3.UP, PI), Vector3(0.3, 0.02, -4)), Vector3(0, 0, 13.9))
		var worst := 0.0
		for i in 90:
			var tt := ts()
			w3.step(1.0 / 60.0)
			worst = maxf(worst, ts() - tt)
			if i == 9:
				print("  лобовое: импульс после %.0f (до %.0f) кг·м/с" % [mom(a) + mom(b), -13.9 * s.mass + 13.9 * b.spec.mass])
		print("  лобовое: смятие %.0f / %.0f мм, пик %.0f / %.0f g, зазор центров %.2f м (сумма полудлин %.2f), худший тик %.1f мс" % [front(a) * 1000, front(b) * 1000, a.g_peak, b.g_peak, a.frame.origin.distance_to(b.frame.origin), (s.L + b.spec.L) * 0.5, worst])
	quit()
