extends Node3D
# Физика лыжника. Все силы считаются в ускорениях (на единицу массы), шаг 1/240 с.
#   • ноги — пружина с амортизатором: сжимаются на буграх, при отрыве от снега — полёт;
#   • каждая лыжа даёт своё трение: вдоль (скольжение) и поперёк (кант);
#   • радиус дуги = боковой вырез лыжи × cos(угла закантовки), ограничен балансом и сцеплением;
#   • сопротивление воздуха зависит от стойки.

const G := 9.81
const MASS := 82.0
const DT := 1.0 / 240.0
const SIDECUT := 17.0           # радиус бокового выреза, м
const SKI_LEN := 1.78
const LEG := 0.97               # высота центра масс в стойке
const LEG_TUCK := 0.66
const LEG_MIN := 0.36
const LEG_REACH := 0.10         # на сколько нога может догнать уходящий склон
const SPRING := 95.0            # жёсткость ног, 1/с²
const DAMP := 14.5
const RHO := 1.15
const CDA_STAND := 0.58
const CDA_TUCK := 0.24
const EDGE_MAX := 1.02          # ~58°

var terrain: Node3D

# Управление (заполняет main.gd)
var in_steer := 0.0
var in_tuck := 0.0
var in_brake := 0.0
var in_push := false
var in_jump := false

# Состояние
var pos := Vector3.ZERO         # центр масс
var vel := Vector3.ZERO
var yaw := 0.0                  # направление лыж, 0 = вниз (-Z)
var yaw_rate := 0.0
var steer := 0.0
var tuck := 0.0
var brake := 0.0
var edge := 0.0                 # закантовка со знаком (+ вправо)
var lean := 0.0                 # наклон тела
var leg := LEG
var normal := Vector3.UP
var ski_up := Vector3.UP
var airborne := false
var air_time := 0.0
var air_spin := 0.0
var charge := 0.0
var pole_t := -1.0              # фаза толчка палками
var crashed := false
var crash_t := 0.0
var g_force := 1.0
var spray := 0.0                # сила снежного выброса
var slip := 0.0
var snow_kind := "Подготовленная трасса"
var frozen := true
var max_speed := 0.0
var _acc := 0.0
var _side_acc := 0.0
var _g_smooth := 1.0

signal crash_started(reason: String)
signal landed(air: float, spin: float, impact: float)

# Точки тела (мировые координаты)
var J := {}
var _bones: Array = []          # [узел, от, до, подсказка]
var skis: Array = []
var boots: Array = []
var upper_arms: Array = []
var ski_tf := [Transform3D(), Transform3D()]
var poles: Array = []
var head: Node3D
var pelvis_n: Node3D
var chest_n: Node3D
# Кукла при падении (Verlet)
var rag_p := {}
var rag_o := {}
var rag_links: Array = []
var ski_rag: Array = []


func reset_to(x: float, z: float, heading := 0.0) -> void:
	yaw = heading
	normal = terrain.normal(x, z)
	ski_up = normal
	pos = Vector3(x, terrain.height(x, z), z) + normal * LEG
	vel = Vector3.ZERO
	yaw_rate = 0.0
	steer = 0.0
	tuck = 0.0
	brake = 0.0
	edge = 0.0
	lean = 0.0
	leg = LEG
	airborne = false
	air_time = 0.0
	crashed = false
	pole_t = -1.0
	charge = 0.0
	spray = 0.0
	snow_kind = "Подготовленная трасса"
	_acc = 0.0
	_g_smooth = 1.0
	_side_acc = 0.0
	attach_boots()
	_pose(1.0)


# Задать начальную скорость вдоль склона
func launch(v: float) -> void:
	var f := forward()
	vel = (f - normal * f.dot(normal)).normalized() * v


func speed() -> float:
	return vel.length()


func forward() -> Vector3:
	return Vector3(sin(yaw), 0, -cos(yaw))


func _process(dt: float) -> void:
	if terrain == null:
		return
	dt = minf(dt, 0.05)
	if crashed:
		_ragdoll(dt)
		return
	if not frozen:
		_acc += dt
		while _acc >= DT and not crashed:
			_acc -= DT
			_step()
		max_speed = maxf(max_speed, speed())
	if not crashed:
		_pose(dt)


func _step() -> void:
	steer = move_toward(steer, in_steer, DT * (3.6 if absf(in_steer) > absf(steer) else 5.0))
	tuck = move_toward(tuck, in_tuck, DT * 3.0)
	brake = move_toward(brake, in_brake, DT * 4.0)
	var h: float = terrain.height(pos.x, pos.z)
	normal = terrain.normal(pos.x, pos.z)
	var l := (pos.y - h) * normal.y
	var target := lerpf(LEG, LEG_TUCK, maxf(tuck, charge * 0.75)) - 0.12 * absf(edge)

	# Прыжок: удерживать — присесть, отпустить — вытолкнуться
	if in_jump and not airborne:
		charge = minf(charge + DT * 2.2, 1.0)
	elif charge > 0.0:
		if not airborne:
			vel += normal * (1.5 + 2.1 * charge)
			airborne = true
			air_time = 0.0
			air_spin = 0.0
		charge = 0.0

	var acc := Vector3(0, -G, 0)
	var v := vel.length()
	acc -= vel * v * 0.5 * RHO * lerpf(CDA_STAND, CDA_TUCK, tuck) / MASS

	var vn := vel.dot(normal)
	if airborne:
		if l < target and vn < 0.0:
			_land(vn)
			if crashed:
				return
		else:
			_fly(acc)
			return
	elif l > target + LEG_REACH:
		airborne = true
		air_time = 0.0
		air_spin = 0.0
		_fly(acc)
		return

	# ---- Нормальная реакция: ноги-пружина ----
	var gn := G * normal.y
	var ext := target - l
	var n_acc := gn * clampf(1.0 + ext / LEG_REACH, 0.0, 1.0) + SPRING * ext - DAMP * vn
	n_acc = clampf(n_acc, 0.0, 130.0)
	if l < LEG_MIN:
		# Ноги сложились полностью: удар приходится на тело
		if vn < -3.4:
			_crash("Слишком жёсткое приземление")
			return
		pos += normal * (LEG_MIN - l)
		if vn < 0.0:
			vel -= normal * vn
	leg = l
	g_force = n_acc / G
	acc += normal * n_acc

	# ---- Снег под лыжами ----
	var s := -pos.z
	var groom: float = terrain.groom_at(pos.x, s)
	var ice: float = terrain.ice_at(pos.x, s)
	var mu := lerpf(0.085, 0.040, groom)
	mu = lerpf(mu, 0.018, ice)
	var grip := lerpf(lerpf(0.80, 1.22, groom), 0.42, ice)
	snow_kind = "Лёд" if ice > 0.5 else ("Подготовленная трасса" if groom > 0.5 else "Целина")

	var f3 := forward()
	var f := (f3 - normal * f3.dot(normal)).normalized()
	var r := f.cross(normal).normalized()
	var vt := vel - normal * vel.dot(normal)
	var vf := vt.dot(f)
	var vr := vt.dot(r)
	var vts := vt.length()

	# ---- Кант ----
	var hockey := brake * clampf(absf(steer) * 1.6 - 0.25, 0.0, 1.0)
	var edge_t := steer * EDGE_MAX * lerpf(0.55, 1.0, smoothstep(2.0, 11.0, vts))
	edge = lerpf(edge, edge_t, 1.0 - exp(-DT * 9.0))
	var ae := absf(edge)

	# ---- Поворот лыж ----
	var carve := vf / (SIDECUT * maxf(cos(ae), 0.45)) * clampf(edge / 0.16, -1.0, 1.0)
	var balance := n_acc * tan(ae) / maxf(vts, 1.0)       # не упасть внутрь дуги
	carve = clampf(carve, -balance, balance)
	var pivot := steer * 1.75 / (1.0 + vts * 0.16)         # доворот ногами на малой скорости
	var want := carve + pivot
	var beta := 0.0
	if vts > 0.6:
		beta = atan2(vr, absf(vf) + 0.01)
		# Лыжи сами встают по ходу движения
		want += signf(vf + 0.001) * beta * 2.6
	if hockey > 0.0:
		# Резкое торможение: развернуть лыжи поперёк движения и удержать
		var turned := atan2(-vr, vf)
		var hold := clampf((signf(steer) * 1.32 - turned) * 4.5, -4.8, 4.8) * smoothstep(0.8, 3.0, vts)
		want = lerpf(want, hold, hockey)
	if vf < -0.5 and vts < 4.0 and absf(steer) < 0.2:
		want += 1.2
	want = clampf(want, -5.0, 5.0)
	yaw_rate = lerpf(yaw_rate, want, 1.0 - exp(-DT * (11.0 if hockey > 0.1 else 8.0)))
	yaw += yaw_rate * DT
	slip = absf(beta)

	# ---- Трение каждой лыжи отдельно ----
	var plow := brake * (1.0 - hockey) * 0.60
	var shift := clampf(_side_acc / 9.0 + steer * plow * 1.3, -0.85, 0.85)
	var hill := sqrt(maxf(0.0, 1.0 - normal.y * normal.y))
	var fric := Vector3.ZERO
	var scrape := 0.0
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		var load := n_acc * 0.5 * (1.0 - sd * shift)       # вправо едем — давим левую
		var ang := -sd * plow                               # носки внутрь
		var fi := f * cos(ang) + r * sin(ang)
		var ri := fi.cross(normal).normalized()
		var vl := vt.dot(ri)
		var va := vt.dot(fi)
		var bite := clampf(0.30 + ae * 1.35 + hill * 0.8 + brake * 0.45, 0.0, 1.0)
		var lat := load * grip * bite
		if plow > 0.05 or hockey > 0.3:
			lat *= 0.68                                     # лыжа соскребает снег, а не режет
		var fl := -lat * clampf(vl / lerpf(0.09, 0.35, clampf(vts / 2.0, 0.0, 1.0)), -1.0, 1.0)
		fric += ri * fl
		fric -= fi * mu * load * clampf(va / 0.12, -1.0, 1.0)
		scrape += absf(fl * vl)
	# Целина: сопротивление рыхлого снега
	fric -= vt * vts * 0.0016 * (1.0 - groom)
	acc += fric
	_side_acc = lerpf(_side_acc, fric.dot(r), 1.0 - exp(-DT * 10.0))
	spray = lerpf(spray, scrape + ae * vts * 0.55 + (1.0 - groom) * vts * 0.9, 1.0 - exp(-DT * 14.0))

	# ---- Толчок палками ----
	if pole_t >= 0.0:
		pole_t += DT / 0.95
		if pole_t > 0.28 and pole_t < 0.62:
			acc += f * 4.6 * clampf(1.0 - vf / 8.0, 0.0, 1.0)
		if pole_t >= 1.0:
			pole_t = -1.0
	elif in_push and vf < 6.0 and brake < 0.1:
		pole_t = 0.0

	vel += acc * DT
	pos += vel * DT
	ski_up = ski_up.slerp(normal, 1.0 - exp(-DT * 40.0)).normalized()

	# Деревья и камни
	var o: Vector4 = terrain.hit_obstacle(pos - normal * leg * 0.4, 0.24)
	if o != Vector4.ZERO:
		var away := Vector3(pos.x - o.x, 0, pos.z - o.y).normalized()
		var into := -vel.dot(away)
		if into > 3.6:
			_crash("Столкновение с препятствием")
			return
		pos += away * maxf(0.0, o.z + 0.25 - Vector2(pos.x - o.x, pos.z - o.y).length())
		if into > 0.0:
			vel += away * into * 1.2


func _fly(acc: Vector3) -> void:
	air_time += DT
	g_force = 0.0
	spray = lerpf(spray, 0.0, DT * 12.0)
	edge = lerpf(edge, 0.0, DT * 5.0)
	_side_acc = lerpf(_side_acc, 0.0, DT * 4.0)
	if air_time > 0.25:
		# Закрутка корпусом: момент импульса небольшой, вращение набирается постепенно
		yaw_rate += steer * 7.5 * DT
		yaw_rate = clampf(yaw_rate, -5.6, 5.6)
		if absf(steer) < 0.1:
			yaw_rate = lerpf(yaw_rate, 0.0, DT * 3.0)
	else:
		yaw_rate = lerpf(yaw_rate, 0.0, DT * 6.0)
	yaw += yaw_rate * DT
	air_spin += yaw_rate * DT
	vel += acc * DT
	pos += vel * DT
	leg = lerpf(leg, lerpf(0.86, 0.6, tuck), DT * 5.0)
	# Лыжник держит лыжи параллельно точке приземления
	var ahead := pos + vel * 0.35
	ski_up = ski_up.slerp(terrain.normal(ahead.x, ahead.z), DT * 2.6).normalized()
	var o: Vector4 = terrain.hit_obstacle(pos, 0.2)
	if o != Vector4.ZERO:
		_crash("Столкновение в полёте")


func _land(vn: float) -> void:
	airborne = false
	var vt := Vector3(vel.x, 0, vel.z)
	if air_time > 0.35 and vt.length() > 6.0:
		var a := absf(forward().angle_to(vt.normalized()))
		if a > deg_to_rad(55.0) and a < deg_to_rad(125.0):
			_crash("Приземление поперёк склона")
			return
	yaw_rate *= 0.3
	if air_time > 0.3:
		landed.emit(air_time, air_spin, -vn)
	air_time = 0.0


# ================= Тело =================

func _mat(c: Color, rough := 0.8, metal := 0.0, cloth := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if cloth:
		m.normal_enabled = true
		m.normal_texture = terrain.detail_normal
		m.normal_scale = 0.55
		m.uv1_scale = Vector3(1.2, 1.2, 1.2)
		m.rim_enabled = true
		m.rim = 0.25
	return m


# Тело вращения с эллиптическим сечением. rings: [y, радиус x, радиус z, смещение z]
func _loft(rings: Array, mat: Material, seg := 20) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var pt := func(k: int, i: int) -> Vector3:
		var q: Array = rings[k]
		var a := TAU * i / seg
		return Vector3(cos(a) * q[1], q[0], sin(a) * q[2] + (q[3] if q.size() > 3 else 0.0))
	for k in rings.size() - 1:
		for i in seg:
			for c: Array in [[k, i], [k + 1, i + 1], [k + 1, i], [k, i], [k, i + 1], [k + 1, i + 1]]:
				st.set_uv(Vector2(float(c[1]) / seg * 2.0, rings[c[0]][0] * 2.5))
				st.add_vertex(pt.call(c[0], c[1] % seg))
	st.index()
	st.generate_normals(true)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi


func _mesh(m: Mesh, mat: Material, p := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = p
	if parent:
		parent.add_child(mi)
	return mi


func _ball(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 24
	s.rings = 12
	return s


func _bone(a: String, b: String, hint: Vector3, rings: Array, mat: Material) -> Node3D:
	var n := _loft(rings, mat)
	add_child(n)
	_bones.append([n, a, b, hint])
	return n


func build_body() -> void:
	var jacket := _mat(Color(0.72, 0.045, 0.05), 0.62, 0.0, true)
	var dark := _mat(Color(0.035, 0.045, 0.07), 0.7, 0.0, true)
	var pants := _mat(Color(0.05, 0.065, 0.10), 0.72, 0.0, true)
	var black := _mat(Color(0.02, 0.02, 0.022), 0.45)
	var boot := _mat(Color(0.75, 0.77, 0.80), 0.32)
	var shell := _mat(Color(0.88, 0.89, 0.91), 0.18)
	var metal := _mat(Color(0.7, 0.72, 0.75), 0.25, 0.9)
	var skin := _mat(Color(0.72, 0.47, 0.36), 0.6)
	var lens := _mat(Color(0.95, 0.42, 0.10), 0.06, 0.85)

	# Таз
	pelvis_n = Node3D.new()
	add_child(pelvis_n)
	pelvis_n.add_child(_loft([[-0.13, 0.06, 0.06], [-0.11, 0.135, 0.11], [-0.03, 0.178, 0.135, 0.01], [0.06, 0.172, 0.128], [0.15, 0.155, 0.115], [0.19, 0.10, 0.08]], pants))
	# Корпус: куртка
	chest_n = Node3D.new()
	add_child(chest_n)
	chest_n.add_child(_loft([[-0.05, 0.165, 0.128], [-0.03, 0.184, 0.142], [0.04, 0.178, 0.135], [0.14, 0.172, 0.130], [0.27, 0.190, 0.142, 0.005], [0.38, 0.203, 0.140, 0.01], [0.445, 0.178, 0.118, 0.008], [0.485, 0.115, 0.088], [0.52, 0.074, 0.074, -0.008], [0.575, 0.069, 0.070, -0.014], [0.58, 0.0, 0.0, -0.014]], jacket, 28))
	chest_n.add_child(_loft([[0.225, 0.1845, 0.1385], [0.23, 0.191, 0.145, 0.003], [0.285, 0.1955, 0.1475, 0.005], [0.29, 0.187, 0.139, 0.005]], shell, 28))
	# Рюкзак (локальная -Z — вперёд)
	chest_n.add_child(_loft([[0.05, 0.03, 0.02, 0.17], [0.06, 0.12, 0.06, 0.17], [0.22, 0.135, 0.085, 0.175], [0.38, 0.115, 0.06, 0.165], [0.42, 0.04, 0.02, 0.15]], dark, 24))

	# Голова: шлем, маска, лицо
	head = Node3D.new()
	add_child(head)
	_mesh(_ball(0.098), skin, Vector3(0, 0.0, -0.012), head).scale = Vector3(0.88, 1.12, 1.0)
	head.add_child(_loft([[-0.092, 0.092, 0.078, 0.042], [-0.098, 0.102, 0.088, 0.042], [-0.045, 0.126, 0.118, 0.034], [0.03, 0.131, 0.148, 0.016], [0.08, 0.120, 0.138, 0.014], [0.125, 0.088, 0.102, 0.013], [0.150, 0.045, 0.055, 0.012], [0.157, 0.0, 0.0, 0.012]], shell, 32))
	var gog := _mesh(_ball(0.1), lens, Vector3(0, 0.008, -0.070), head)
	gog.scale = Vector3(0.98, 0.50, 0.66)
	var frame := _mesh(_ball(0.1), black, Vector3(0, 0.008, -0.064), head)
	frame.scale = Vector3(1.10, 0.62, 0.64)
	head.add_child(_loft([[-0.012, 0.1285, 0.142, 0.017], [-0.012, 0.135, 0.151, 0.017], [0.03, 0.137, 0.154, 0.016], [0.03, 0.129, 0.146, 0.016]], black, 32))
	var buff := _loft([[-0.145, 0.078, 0.082, 0.01], [-0.10, 0.082, 0.090, 0.002], [-0.045, 0.090, 0.099, -0.010], [-0.025, 0.080, 0.090, -0.010]], dark, 24)
	head.add_child(buff)

	for i in 2:
		var q := "L" if i == 0 else "R"
		var sd := -1.0 if i == 0 else 1.0
		_bone("hip" + q, "knee" + q, Vector3(sd * 0.1, 0, 1), [[-0.07, 0.04, 0.04], [-0.04, 0.092, 0.098], [0.06, 0.106, 0.115], [0.2, 0.096, 0.104], [0.36, 0.078, 0.084], [0.44, 0.072, 0.078], [0.49, 0.05, 0.055], [0.51, 0.0, 0.0]], pants)
		_bone("knee" + q, "ank" + q, Vector3(sd * 0.1, 0, 1), [[-0.07, 0.0, 0.0], [-0.055, 0.045, 0.05], [0.0, 0.072, 0.079], [0.10, 0.078, 0.086, -0.008], [0.24, 0.080, 0.088, -0.005], [0.33, 0.088, 0.096], [0.335, 0.05, 0.05]], pants)
		upper_arms.append(_bone("sho" + q, "elb" + q, Vector3(0, 0, -1), [[-0.075, 0.0, 0.0], [-0.06, 0.045, 0.045], [-0.01, 0.075, 0.075], [0.08, 0.066, 0.068], [0.2, 0.056, 0.058], [0.28, 0.054, 0.056], [0.32, 0.035, 0.035], [0.335, 0.0, 0.0]], jacket))
		_bone("elb" + q, "han" + q, Vector3(0, 0, -1), [[-0.05, 0.0, 0.0], [-0.035, 0.035, 0.035], [0.0, 0.054, 0.056], [0.1, 0.051, 0.053], [0.2, 0.044, 0.045], [0.21, 0.02, 0.02]], jacket)
		# Перчатка
		var glove := Node3D.new()
		glove.add_child(_loft([[-0.075, 0.0, 0.0], [-0.07, 0.048, 0.048], [-0.02, 0.043, 0.043], [0.01, 0.046, 0.05], [0.05, 0.048, 0.052], [0.085, 0.036, 0.042], [0.1, 0.0, 0.0]], black, 14))
		add_child(glove)
		_bones.append([glove, "han" + q, "fin" + q, Vector3(0, 0, -1)])

		# Лыжа с ботинком: начало координат — точка снега под ботинком, -Z вперёд
		var ski := Node3D.new()
		add_child(ski)
		_make_ski(ski, metal, black)
		var bt := Node3D.new()
		ski.add_child(bt)
		boots.append(bt)
		bt.add_child(_loft([[0.055, 0.046, 0.135, -0.03], [0.07, 0.054, 0.152, -0.035], [0.105, 0.054, 0.148, -0.035], [0.135, 0.052, 0.115, -0.015], [0.17, 0.053, 0.085, 0.01], [0.25, 0.060, 0.080, 0.008], [0.36, 0.070, 0.088, -0.008], [0.385, 0.066, 0.084, -0.012], [0.38, 0.0, 0.0, -0.01]], boot, 20))
		for y: float in [0.115, 0.15, 0.22, 0.29]:
			var bx := BoxMesh.new()
			bx.size = Vector3(0.128 if y > 0.2 else 0.114, 0.014, 0.075)
			_mesh(bx, black, Vector3(0, y, -0.052 if y > 0.16 else -0.09), bt)
		skis.append(ski)

		var pole := Node3D.new()
		add_child(pole)
		var shaft := CylinderMesh.new()
		shaft.top_radius = 0.008
		shaft.bottom_radius = 0.005
		shaft.height = 1.15
		shaft.radial_segments = 8
		_mesh(shaft, metal, Vector3(0, -0.52, 0), pole)
		var grip := CylinderMesh.new()
		grip.top_radius = 0.017
		grip.bottom_radius = 0.014
		grip.height = 0.14
		_mesh(grip, black, Vector3(0, 0.02, 0), pole)
		var basket := CylinderMesh.new()
		basket.top_radius = 0.022
		basket.bottom_radius = 0.042
		basket.height = 0.014
		_mesh(basket, black, Vector3(0, -1.02, 0), pole)
		poles.append(pole)


func _make_ski(root: Node3D, metal: Material, black: Material) -> void:
	# Талия 68 мм, носок 122 мм, пятка 104 мм, загнутый носок
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 28
	var data: Array = []
	for i in rows + 1:
		var t := float(i) / rows
		var z := lerpf(0.80, -0.98, t)
		var c := (z + 0.02) / 0.9
		var w := 0.034 + c * c * (0.027 if z < 0.0 else 0.018)
		if t > 0.93:
			w *= sqrt(maxf(0.0, 1.0 - pow((t - 0.93) / 0.07, 2.0))) * 0.97 + 0.03
		if t < 0.03:
			w *= 0.75 + t / 0.03 * 0.25
		var lift := 0.16 * pow(maxf(0.0, (t - 0.86) / 0.14), 2.0) + 0.025 * pow(maxf(0.0, (0.05 - t) / 0.05), 2.0)
		var th := lerpf(0.018, 0.007, minf(absf(c), 1.0))
		data.append([z, w, 0.006 + lift, th])
	for i in rows:
		var a: Array = data[i]
		var b: Array = data[i + 1]
		var al := Vector3(-a[1], a[2], a[0])
		var ar := Vector3(a[1], a[2], a[0])
		var bl := Vector3(-b[1], b[2], b[0])
		var br := Vector3(b[1], b[2], b[0])
		var ua := Vector3(0, a[3], 0)
		var ub := Vector3(0, b[3], 0)
		var stripe := i in [5, 6, 7, 20, 21, 22]
		var top := Color(0.92, 0.93, 0.95) if stripe else Color(0.60, 0.02, 0.03)
		var edge_c := Color(0.45, 0.46, 0.48)
		var quads := [[al + ua, bl + ub, br + ub, ar + ua, top], [al, ar, br, bl, Color(0.03, 0.03, 0.03)], [al, bl, bl + ub, al + ua, edge_c], [ar, ar + ua, br + ub, br, edge_c]]
		for q: Array in quads:
			var nn: Vector3 = (q[2] - q[0]).cross(q[1] - q[0]).normalized()
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(q[4])
				st.set_normal(nn)
				st.add_vertex(q[k])
	var m := _mat(Color.WHITE, 0.22)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.clearcoat_enabled = true
	_mesh(st.commit(), m, Vector3.ZERO, root)
	for z: float in [-0.19, 0.16]:
		var bx := BoxMesh.new()
		bx.size = Vector3(0.062, 0.05, 0.10)
		_mesh(bx, black, Vector3(0, 0.045, z), root)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.066, 0.012, 0.06)
		_mesh(bm, metal, Vector3(0, 0.06, z), root)


# Двухзвенная обратная кинематика: возвращает положение колена/локтя
static func ik(a: Vector3, c: Vector3, l1: float, l2: float, hint: Vector3) -> Vector3:
	var d := c - a
	var dist := clampf(d.length(), 0.02, l1 + l2 - 0.001)
	var dir := d.normalized()
	var x := (dist * dist + l1 * l1 - l2 * l2) / (2.0 * dist)
	var h := sqrt(maxf(0.0, l1 * l1 - x * x))
	return a + dir * x + (hint - dir * hint.dot(dir)).normalized() * h


static func _basis(up: Vector3, back: Vector3) -> Basis:
	var y := up.normalized()
	var x := y.cross(back)
	if x.length_squared() < 1e-6:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y).normalized())


func _pose(dt: float) -> void:
	var p := pos + (vel * _acc if not frozen else Vector3.ZERO)
	var f3 := forward()
	var up := ski_up
	var f := (f3 - up * f3.dot(up)).normalized()
	var r := f.cross(up).normalized()

	# Наклон в дугу соответствует реальной боковой силе
	var want_lean := atan2(_side_acc, maxf(g_force * G, 5.0)) if not airborne else 0.0
	want_lean = clampf(want_lean, -1.0, 1.0) * clampf(speed() / 5.0, 0.0, 1.0)
	lean = lerpf(lean, want_lean, 1.0 - exp(-dt * 11.0))
	_g_smooth = lerpf(_g_smooth, g_force, 1.0 - exp(-dt * 12.0))
	# Опора тела: на пологом — ближе к вертикали, на крутом — перпендикулярно склону
	var body_up := up.slerp(Vector3.UP, 0.22 if not airborne else 0.35).normalized()
	body_up = body_up.rotated(f, lean)
	var lc := clampf(leg, 0.45, 1.0)
	var base := p - up * leg
	var hockey := brake * clampf(absf(steer) * 1.6 - 0.25, 0.0, 1.0)
	var plow := brake * (1.0 - hockey) * 0.45

	# --- Лыжи ---
	var stance := 0.155 + 0.16 * brake * (1.0 - hockey) + 0.05 * absf(lean) + 0.03 * tuck
	var ank := []
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		var c := base + r * sd * stance
		var ff := f.rotated(up, sd * plow)
		if not airborne:
			# Внутренняя лыжа чуть впереди, как при настоящем повороте
			c += f * clampf(lean * sd, -0.5, 0.5) * 0.22
			var a := c + ff * 0.7
			var b := c - ff * 0.6
			a.y = terrain.height(a.x, a.z)
			b.y = terrain.height(b.x, b.z)
			ff = (a - b).normalized()
			c.y = maxf(terrain.height(c.x, c.z), (a.y * 0.6 + b.y * 0.7) / 1.3) - 0.012
		var e := edge * 0.85 + lean * 0.15
		if hockey > 0.05:
			e = lerpf(e, clampf(steer, -1, 1) * 0.55, hockey)
		e -= sd * plow * 0.6
		var ski_u := up.rotated(f, clampf(e, -1.05, 1.05))
		var tf := Transform3D(_basis(ski_u - ff * ski_u.dot(ff), -ff), c)
		if not airborne:
			# Опираемся на кромку, а не проваливаемся центром
			tf.origin += up * absf(sin(e)) * 0.03
		ski_tf[i] = tf
		skis[i].global_transform = tf
		ank.append(tf.origin + tf.basis.y * 0.33 + ff * 0.045)

	# --- Таз и корпус ---
	var crouch := clampf((LEG - lc) / 0.45, 0.0, 1.0)
	var hip_h := clampf(lc - 0.02, 0.44, 0.93)
	var pel := base + body_up * hip_h - f * (0.10 + 0.20 * crouch)
	var pitch := lerpf(0.42, 1.28, maxf(tuck, crouch * 0.75))
	if airborne:
		pitch = lerpf(0.55, 1.2, tuck)
	var push := 0.0
	if pole_t >= 0.0:
		push = sin(clampf((pole_t - 0.15) / 0.6, 0.0, 1.0) * PI)
		pitch += push * 0.45
	# Ангуляция: корпус вертикальнее ног и смотрит вниз по склону
	var chest_up := body_up.rotated(f, -lean * 0.52)
	var travel := vel if vel.length() > 2.0 else f
	travel = (travel - chest_up * travel.dot(chest_up)).normalized()
	var face := f.slerp(travel, 0.65) if f.dot(travel) > -0.2 else f
	face = (face - chest_up * face.dot(chest_up)).normalized()
	var right := face.cross(chest_up).normalized()
	var spine := chest_up.rotated(right, -pitch)
	var chest_b := _basis(spine, -face)
	var pel_up := body_up.rotated(r, -pitch * 0.45)
	pelvis_n.global_transform = Transform3D(_basis(pel_up, -f), pel)
	var waist := pel + pel_up * 0.11
	chest_n.global_transform = Transform3D(chest_b, waist)
	var neck := waist + spine * 0.56 - chest_b.z * 0.02
	var look := face.lerp(Vector3(face.x, -0.25, face.z).normalized(), 0.4).normalized()
	var hb := _basis(chest_up.rotated(right, -0.12 - tuck * 0.15), -look)
	head.global_transform = Transform3D(hb, neck + hb.y * 0.10 + look * 0.045)
	J["pel"] = pel
	J["chest"] = waist + spine * 0.36
	J["head"] = head.global_position

	for i in 2:
		var q := "L" if i == 0 else "R"
		var sd := -1.0 if i == 0 else 1.0
		var hip := pel + r * sd * 0.095 - pel_up * 0.03
		var an: Vector3 = ank[i]
		J["hip" + q] = hip
		J["ank" + q] = an
		J["knee" + q] = ik(hip, an, 0.44, 0.335, f + r * (sd * 0.12 - plow * sd * 0.7) + r * edge * 0.35)
		var sho := waist + spine * 0.40 + right * sd * 0.175
		J["sho" + q] = sho
		# Кисти: впереди и чуть в стороны; в стойке — перед лицом
		var bounce := clampf(_g_smooth - 1.0, -0.6, 1.2) * -0.05
		var st_h := sho + face * 0.33 + right * sd * 0.17 - chest_up * (0.24 - bounce)
		if airborne:
			st_h = sho + face * 0.26 + right * sd * 0.34 - chest_up * 0.16
		var tk_h := J["head"] as Vector3 + face * 0.27 + right * sd * 0.075 - chest_up * 0.20
		var ha := st_h.lerp(tk_h, tuck)
		var pd := (-chest_up * 0.80 - face * 0.52 + right * sd * 0.10).normalized()
		pd = pd.lerp((-face * 0.96 - chest_up * 0.10 + right * sd * 0.14).normalized(), tuck).normalized()
		if pole_t >= 0.0:
			var a := clampf(pole_t / 0.25, 0.0, 1.0)
			var b := smoothstep(0.25, 0.65, pole_t)
			var c := smoothstep(0.72, 1.0, pole_t)
			var plant := sho + face * 0.46 + right * sd * 0.10 - chest_up * 0.02
			var back := pel - face * 0.18 + right * sd * 0.30 - chest_up * 0.02
			var h2 := ha.lerp(plant, a).lerp(back, b).lerp(ha, c)
			var d2 := (-chest_up - face * lerpf(0.25, 1.5, b)).normalized()
			pd = pd.lerp(d2, 1.0 - c).normalized()
			ha = h2
		var arm := ha - sho
		if arm.length() > 0.55:
			ha = sho + arm.normalized() * 0.55
		J["han" + q] = ha
		J["elb" + q] = ik(sho, ha, 0.30, 0.27, right * sd * 0.8 - chest_up * 0.9 - face * 0.25)
		J["fin" + q] = ha + (ha - (J["elb" + q] as Vector3)).normalized() * 0.08
		var grip_p := ha + (ha - (J["elb" + q] as Vector3)).normalized() * 0.045
		poles[i].global_transform = Transform3D(_basis(-pd, -face), grip_p)
	_place_bones(-f)


func _place_bones(back: Vector3) -> void:
	for b: Array in _bones:
		var a: Vector3 = J[b[1]]
		var c: Vector3 = J[b[2]]
		if a.distance_squared_to(c) > 1e-6:
			b[0].global_transform = Transform3D(_basis(c - a, back), a)


# ================= Падение =================

func force_crash(reason: String) -> void:
	if not crashed:
		_crash(reason)


func _crash(reason: String) -> void:
	crashed = true
	crash_t = 0.0
	spray = 0.0
	_pose(0.001)
	rag_p.clear()
	rag_o.clear()
	rag_links.clear()
	var tumble := Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)) * 2.0 + forward().cross(Vector3.UP) * -minf(vel.length() * 0.22, 4.5)
	# Столкновение гасит часть скорости
	var o: Vector4 = terrain.hit_obstacle(pos, 0.5)
	var v0 := vel
	if o != Vector4.ZERO:
		var away := Vector3(pos.x - o.x, 0, pos.z - o.y).normalized()
		v0 -= away * minf(v0.dot(away), 0.0) * 1.25
		v0 *= 0.55
	for k: String in J:
		if k.begins_with("fin"):
			continue
		var q: Vector3 = J[k]
		rag_p[k] = q
		rag_o[k] = q - (v0 + tumble.cross(q - pos) + Vector3(0, 1.2, 0)) / 120.0
	var links := [["pel", "chest"], ["chest", "head"], ["pel", "hipL"], ["pel", "hipR"], ["hipL", "hipR"], ["chest", "hipL"], ["chest", "hipR"],
		["chest", "shoL"], ["chest", "shoR"], ["shoL", "shoR"], ["shoL", "hipL"], ["shoR", "hipR"], ["shoL", "hipR"], ["shoR", "hipL"], ["shoL", "head"], ["shoR", "head"], ["pel", "head"],
		["hipL", "kneeL"], ["kneeL", "ankL"], ["hipR", "kneeR"], ["kneeR", "ankR"], ["shoL", "elbL"], ["elbL", "hanL"], ["shoR", "elbR"], ["elbR", "hanR"]]
	for l: Array in links:
		rag_links.append([l[0], l[1], (rag_p[l[0]] as Vector3).distance_to(rag_p[l[1]]), 0])
	# Чтобы суставы не складывались внутрь тела
	for l: Array in [["hipL", "ankL", 0.32], ["hipR", "ankR", 0.32], ["kneeL", "kneeR", 0.18], ["ankL", "ankR", 0.2], ["shoL", "hanL", 0.25], ["shoR", "hanR", 0.25], ["pel", "hanL", 0.25], ["pel", "hanR", 0.25], ["chest", "kneeL", 0.35], ["chest", "kneeR", 0.35]]:
		rag_links.append([l[0], l[1], l[2], 1])
	ski_rag.clear()
	for i in 2:
		ski_rag.append({"t": skis[i].global_transform, "v": v0 * randf_range(0.7, 1.05) + Vector3(randf_range(-2, 2), randf_range(1, 3.5), 0), "w": Vector3(randf_range(-6, 6), randf_range(-5, 5), randf_range(-6, 6))})
		boots[i].reparent(self)
	crash_started.emit(reason)


func _ragdoll(dt: float) -> void:
	crash_t += dt
	_acc += dt
	var h := 1.0 / 120.0
	while _acc >= h:
		_acc -= h
		for k: String in rag_p:
			var p: Vector3 = rag_p[k]
			var v: Vector3 = (p - rag_o[k]) * 0.9993
			var np := p + v + Vector3(0, -G * h * h, 0)
			var rad := 0.13 if k in ["pel", "chest", "head"] else 0.07
			var gy: float = terrain.height(np.x, np.z) + rad
			if np.y < gy:
				var n: Vector3 = terrain.normal(np.x, np.z)
				np += n * (gy - np.y) * n.y
				# Удар вязкий, скольжение по снегу с трением
				var nv := np - p
				var vn := n * nv.dot(n)
				var vt := nv - vn
				var drag := minf(1.0, 0.0011 / maxf(vt.length(), 1e-5) + 0.012)
				rag_o[k] = np - vt * (1.0 - drag)
			else:
				rag_o[k] = p
			var o: Vector4 = terrain.hit_obstacle(np, rad)
			if o != Vector4.ZERO:
				var away := Vector3(np.x - o.x, 0, np.z - o.y)
				var d := away.length()
				np += away / maxf(d, 0.01) * (o.z + rad - d)
			rag_p[k] = np
		for it in 5:
			for l: Array in rag_links:
				var a: Vector3 = rag_p[l[0]]
				var b: Vector3 = rag_p[l[1]]
				var d := b - a
				var len := maxf(d.length(), 1e-4)
				if l[3] == 1 and len > l[2]:
					continue
				var c: Vector3 = d * ((len - l[2]) / len * 0.5)
				rag_p[l[0]] = a + c
				rag_p[l[1]] = b - c
	for k: String in rag_p:
		J[k] = rag_p[k]
	var pel: Vector3 = J["pel"]
	var ch: Vector3 = J["chest"]
	var hd: Vector3 = J["head"]
	var spine: Vector3 = (ch - pel).normalized()
	var right: Vector3 = ((J["shoR"] as Vector3) - J["shoL"]).normalized()
	var back: Vector3 = right.cross(spine).normalized()
	pelvis_n.global_transform = Transform3D(_basis(spine, back), pel)
	chest_n.global_transform = Transform3D(_basis(spine, back), pel + spine * 0.10)
	head.global_transform = Transform3D(_basis((hd - ch).normalized(), back), hd)
	for i in 2:
		var q := "L" if i == 0 else "R"
		J["fin" + q] = (J["han" + q] as Vector3) + ((J["han" + q] as Vector3) - J["elb" + q]).normalized() * 0.08
		poles[i].global_transform = Transform3D(_basis(((J["elb" + q] as Vector3) - J["han" + q]).rotated(back, 0.9), back), J["han" + q])
		# Ботинок остаётся на ноге, лыжа отстёгивается
		var ank: Vector3 = J["ank" + q]
		var shin := ((J["knee" + q] as Vector3) - ank).normalized()
		var bt: Node3D = boots[i]
		var bb := _basis(shin, back)
		bt.global_transform = Transform3D(bb, ank - bb.y * 0.33)
		var s: Dictionary = ski_rag[i]
		var t: Transform3D = s.t
		s.v += Vector3(0, -G, 0) * dt
		t.origin += s.v * dt
		var gy: float = terrain.height(t.origin.x, t.origin.z) + 0.03
		if (s.w as Vector3).length() > 0.05:
			t.basis = Basis((s.w as Vector3).normalized(), (s.w as Vector3).length() * dt) * t.basis
		if t.origin.y < gy:
			t.origin.y = gy
			var n: Vector3 = terrain.normal(t.origin.x, t.origin.z)
			s.v -= n * minf((s.v as Vector3).dot(n), 0.0) * 1.2
			s.v *= exp(-dt * 1.6)
			s.w *= exp(-dt * 7.0)
			var fw := -t.basis.z
			fw = (fw - n * fw.dot(n)).normalized()
			t.basis = t.basis.orthonormalized().slerp(_basis(n, -fw), 1.0 - exp(-dt * 7.0))
		s.t = t
		skis[i].global_transform = t
	_place_bones(back)
	pos = pel
	vel = ((rag_p["pel"] as Vector3) - rag_o["pel"]) * 120.0


func attach_boots() -> void:
	# Вернуть ботинки в крепления после падения
	for i in 2:
		if boots[i].get_parent() != skis[i]:
			boots[i].reparent(skis[i], false)
		boots[i].transform = Transform3D.IDENTITY
