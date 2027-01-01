extends RigidBody3D
## Физика полёта. Внутри каждого шага движка делаются 4 подшага (480 Гц):
## электромоторы (ток, противо-ЭДС, нагрев, просадка батареи), винты (тяга и момент от скорости набегания),
## экранный эффект, вихревое кольцо, гироскопический момент, крыло по полосам со срывом потока.

const Design := preload("res://scripts/design.gd")
const SUB := 4

signal crashed(dv: float)
signal prop_broken(i: int, pos: Vector3)
signal wing_broken
signal motor_burnt(i: int)
signal drowned

var d: Dictionary
var s: Dictionary
var world: Object            # height(x, z), wind_at(pos, t)
var model: Node3D

# пульт: газ 0..1, остальное -1..1
var in_thr := 0.0
var in_yaw := 0.0
var in_pitch := 0.0          # + нос вниз / вперёд
var in_roll := 0.0           # + вправо
var mode := 2
var armed := false
var flying := false

# состояние
var w: PackedFloat64Array = []        # обороты, рад/с
var temp: PackedFloat64Array = []
var alive: Array[bool] = []
var duty: PackedFloat64Array = []
var thrust: PackedFloat64Array = []
var soc := 1.0
var fuel := 0.0
var ibat := 0.0
var vbat := 0.0
var t := 0.0
var wind := Vector3.ZERO
var airspeed := 0.0
var gload := 1.0
var agl := 0.0
var alpha := 0.0
var stalled := false
var wing_ok := {-1.0: true, 1.0: true}
var ail := 0.0
var ele := 0.0
var rud := 0.0
var signal_q := 1.0
var dead := false

var _last_v := Vector3.ZERO
var _int := Vector3.ZERO
var _prev_om := Vector3.ZERO
var _dterm := Vector3.ZERO
var _hist: Array = []
var _hold := Vector3.ZERO
var _hold_ok := false
var _hold_y := 0.0
var _hold_h := 0.0
var _iv := 0.0
var _ivel := Vector3.ZERO
var _aclp := 0.0
var _clw := 0.0
var _wc := 20.0
var _vi := PackedFloat64Array()      # скорость потока, отбрасываемого каждым винтом
var _hf: Array[Vector3] = []         # боковая сила и момент втулки
var _hm: Array[Vector3] = []
var _gx := Vector3.ZERO              # разница ветра между левым и правым бортом, на метр
var _rho := 1.225                    # плотность воздуха на текущей высоте
var _vp := 0.0                       # медленная часть просадки батареи
var _thr := 0.0                      # положение дросселя ДВС
var _lag := PackedFloat64Array()     # запаздывание срыва по полосам крыла
var _real := false                   # мир настоящий (в проверках вместо него заглушка)
var wet := false
var trans := 0          # гибрид: 0 как коптер, 1 разгон, 2 как самолёт
var _g := 9.81
var _i := Vector3.ONE
var _buf := 0.0
var _buf_dir := Vector3.ZERO
var home := Vector3.ZERO

func setup(design: Dictionary, stats: Dictionary, wd: Object) -> void:
	d = design
	s = stats
	world = wd
	mode = int(d.mode)
	_g = d.grav
	_i = s.inertia
	for i in int(s.n):
		w.append(0.0); temp.append(d.temp); alive.append(true); duty.append(0.0); thrust.append(0.0); _qr.append(0.0); _iv_m.append(0.0); _vi.append(0.0); _hf.append(Vector3.ZERO); _hm.append(Vector3.ZERO)
	if s.get("clash", false):
		for i in int(s.n):
			alive[i] = i % 2 == 0
	_lag.resize(s.el.size())
	_rho = s.rho
	_real = wd != null and wd.has_method("water_at")
	soc = s.soc0
	fuel = s.fuel0
	vbat = s.vfull
	mass = s.mass
	inertia = s.inertia
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	custom_integrator = true
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.7
	physics_material_override.bounce = 0.15
	if not s.plane:
		# постоянная времени мотора определяет, насколько резким может быть регулятор
		var tau: float = 0.05
		if s.eng <= 1:
			var wh: float = sqrt(s.mass * _g / maxi(s.lift.size(), 1) / s.kf)
			tau = s.j / (s.kt * s.kt / s.r + 2.0 * s.kq * wh)
		elif s.eng == 2: tau = 0.35
		else: tau = s.lag
		_wc = clampf(0.42 / (tau + 0.006), 1.2, 26.0)
		if s.lay != "custom": _add_box(Vector3(s.body, s.body * 0.8, s.body * 1.4), Vector3.ZERO)
		for p: Vector3 in s.mpos:
			var c := CollisionShape3D.new()
			var sh := SphereShape3D.new()
			sh.radius = maxf(s.body * 0.14, 0.018)
			c.shape = sh
			c.position = p + Vector3(0, 0.01, 0)
			add_child(c)
		if s.lay == "custom": _add_box(Vector3(s.body * 1.6, 0.012, s.body * 1.6), Vector3(0, -s.leg + 0.006, 0))
		elif d.gear == 1:
			_add_box(Vector3(s.body * 1.2, 0.01, s.body * 1.2), Vector3(0, -s.body * 0.4 - s.body * 0.35, 0))
	else: _wc = 7.0
	if s.lay == "custom":
		for q in s.boxes: _add_box(q[0], q[1])
	elif s.plane:
		_add_box(Vector3(s.body, s.body, d.fus_len), Vector3(0, 0, s.nose + d.fus_len * 0.5))
		_add_box(Vector3(d.span, 0.03, s.mac), Vector3(0, 0, d.span * 0.25 * tan(deg_to_rad(d.sweep)) - s.zcg))
		if s.lay == "tandem": _add_box(Vector3(d.span, 0.03, s.mac), Vector3(0, 0, s.ws[1].z - s.zcg))

func _add_box(sz: Vector3, p: Vector3) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz.max(Vector3.ONE * 0.02)
	b.margin = minf(0.04, sz[sz.min_axis_index()] * 0.2)
	c.shape = b
	c.position = p
	add_child(c)

func start(pos: Vector3, yaw: float = 0.0) -> void:
	home = pos
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)

func launch() -> void:
	armed = true
	freeze = false
	flying = true
	if s.plane:
		var v: float = maxf(s.v_stall * 1.45, 10.0)
		linear_velocity = -global_basis.z * v
		_last_v = linear_velocity
		_hold_h = global_position.y + 25.0
		in_thr = maxf(in_thr, 0.8)
		for i in w.size():
			w[i] = Design.static_point(s, 0.8).w
			thrust[i] = 0.5 * s.fmax

func blast(impulse: Vector3) -> void:
	_buf_dir += impulse / mass

func _expo(x: float) -> float:
	var e: float = d.expo / 100.0
	return x * (1.0 - e) + x * x * x * e

func _wrap_ctrl(dt: float) -> Array:
	_hist.append([t, in_thr, in_yaw, in_pitch, in_roll])
	var out: Array = _hist[0]
	while _hist.size() > 1 and _hist[1][0] <= t - d.late / 1000.0:
		_hist.pop_front()
		out = _hist[0]
	return out

func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if not flying:
		return
	var dt := st.step
	t += dt
	var b := st.transform.basis.orthonormalized()
	var v := st.linear_velocity
	var om := b.inverse() * st.angular_velocity
	var pos := st.transform.origin
	# удар: скачок скорости, который внёс решатель столкновений
	if st.get_contact_count() > 0:
		var dv := (v - _last_v).length()
		if dv > 1.0:
			_impact(dv, st, b)
	if _buf_dir != Vector3.ZERO:
		v += _buf_dir
		om += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _buf_dir.length() * 1.5
		if _buf_dir.length() > s.strength * 1.5:
			_break_random()
		_buf_dir = Vector3.ZERO
	wind = world.wind_at(pos, t)
	agl = pos.y - world.height(pos.x, pos.z)
	if _real: agl = minf(agl, pos.y - world.water_at(pos.x, pos.z))
	# плотность падает с высотой, порыв по-разному бьёт по левому и правому борту
	_rho = s.rho * exp(-maxf(pos.y - home.y, -200.0) / (29.27 * (d.temp + 273.15)))
	var arm: float = maxf(s.extent.x * 0.7, 0.1)
	_gx = b.inverse() * (world.wind_at(pos + b.x * arm, t) - world.wind_at(pos - b.x * arm, t)) / (2.0 * arm)
	var fuel0 := fuel
	var c := _wrap_ctrl(dt)
	var fu := _fuel_ok()
	if s.cls == "vtol":
		_vtol_fc(dt, c, b, v, om, pos)
	elif s.plane:
		_plane_fc(dt, c, b, v, om, pos)
	else:
		_copter_fc(dt, c, b, v, om, pos)
	var h := dt / SUB
	var v0 := v
	var isum := 0.0
	for k in SUB:
		var va := b.inverse() * (v - wind)       # скорость относительно воздуха в осях аппарата
		var f := Vector3.ZERO
		var tq := Vector3.ZERO
		isum += _motors(h, va, om, b, fu)
		for i in w.size():
			var th: float = thrust[i]
			var p: Vector3 = s.mpos[i]
			var up: bool = s.mk[i] == 0
			var tv := Vector3(0, 0, -th)
			if up:
				var ti: float = deg_to_rad(d.tilt) if s.cls == "copter" else 0.0
				tv = Vector3(0, th * cos(ti), -th * sin(ti))
				if i == s.servo: tv = Vector3(th * sin(_tri), th * cos(_tri), 0)
				tq.y += _qr[i]
			else: tq.z -= _qr[i]
			tv += _hf[i]
			f += tv
			tq += p.cross(tv) + _hm[i]
			if s.prop: # гироскопический момент винта
				var L: float = s.j * w[i] * s.spin[i]
				tq -= om.cross(Vector3(0, L, 0) if up else Vector3(0, 0, -L))
		if not s.el.is_empty():
			_aero(f, tq, va, om, h)
			f += _af
			tq += _at
		if s.cls == "copter":
			var q: Vector3 = Vector3(va.x * absf(va.x), va.y * absf(va.y), va.z * absf(va.z)) * s.area * (0.5 * _rho * s.cd)
			f -= q
			tq -= om * om.length() * s.rho * pow(s.damp_r, 5) * 0.08 + om * s.rho * va.length() * pow(s.damp_r, 4) * 0.05
			tq += Vector3(-q.z, 0, q.x) * s.body * 0.06
		if _real and agl < 0.0 and pos.y < world.water_at(pos.x, pos.z): # в воде: выталкивание и вязкое сопротивление
			wet = true
			f += b.inverse() * (Vector3(0, mass * _g * minf(1.15, -agl / maxf(s.body, 0.1) * 1.3), 0) - v * mass * 2.5 - v * v.length() * mass * 1.2)
			tq -= om * (_i * 3.0)
		var a := b * f / mass + Vector3(0, -_g, 0)
		v += a * h
		om += (tq - om.cross(_i * om)) / _i * h
		if om.length() > 60.0:
			om = om.normalized() * 60.0
		if om.length_squared() > 1e-9:
			b = (b * Basis(om.normalized(), om.length() * h)).orthonormalized()
	var acc := (v - v0) / dt + Vector3(0, _g, 0)
	gload = lerpf(gload, acc.dot(b.y) / _g, 0.15)
	ibat = isum / SUB
	_vp += (ibat * s.rb * 0.4 - _vp) * dt / 6.0
	if s.eng >= 2: mass = maxf(mass - maxf(fuel0 - fuel, 0.0), 0.05)     # топливо выгорает, аппарат легчает
	if wet and armed:
		armed = false
		drowned.emit()
	if s.eng <= 1:
		soc -= ibat * dt / 3600.0 / s.ah
	if s.span > 0.0 and t > 0.5 and absf(gload) > s.glim and wing_ok[1.0] and wing_ok[-1.0]:
		_break_wing(1.0 if randf() > 0.5 else -1.0)
	airspeed = (v - wind).length()
	if s.eng <= 1:
		_thermal(dt)
	st.linear_velocity = v
	st.angular_velocity = b * om
	_last_v = v

var _tri := 0.0        # наклон хвостового мотора трикоптера
var _qr := PackedFloat64Array()
var _iv_m := PackedFloat64Array()

func _fuel_ok() -> bool:
	return soc > 0.0 if s.eng <= 1 else fuel > 0.0

func _motors(h: float, va: Vector3, om: Vector3, b: Basis, fu: bool) -> float:
	var itot := 0.0
	var eng: int = s.eng
	if eng <= 1:
		vbat = maxf(Design.ocv(s.chem, soc) * s.cells - ibat * s.rb * (0.6 + 0.5 * pow(1.0 - clampf(soc, 0.0, 1.0), 6.0)) - _vp, 0.0)
	if eng == 2: _thr += (clampf(duty[0] if s.cls == "plane" else 1.0, 0.0, 1.0) - _thr) * minf(h / 0.12, 1.0)
	for i in w.size():
		var u: float = clampf(duty[i], 0.0, 1.0) if armed and alive[i] and fu else 0.0
		if eng == 3:
			var tgt: float = s.jet * _rho / s.rho * u * maxf(1.0 + va.z / 900.0 if s.mk[i] > 0 else 1.0, 0.1)
			thrust[i] += (tgt - thrust[i]) * minf(h / (s.lag * (1.5 if tgt > thrust[i] else 0.8)), 1.0)
			fuel -= thrust[i] * 4.4e-5 * h
			_qr[i] = 0.0
			continue
		var wi := w[i]
		var w0 := wi
		var p: Vector3 = s.mpos[i]
		# поток относительно втулки: осевой (положителен по направлению тяги) и боковой
		var vl := va + om.cross(p) - _gx * p.x
		var up: bool = s.mk[i] == 0
		var ax := Vector3.UP if up else Vector3.FORWARD
		var vax := vl.dot(ax)
		var vs := vl - ax * vax
		var kq: float = s.kq * 0.05
		var th := 0.0
		_hf[i] = Vector3.ZERO
		_hm[i] = Vector3.ZERO
		if alive[i]:
			var R: float = s.D * 0.5
			var ra: float = _rho * s.rA
			var tip := maxf(wi * R, 0.5)
			var mu := vs / tip
			var mu2 := minf(mu.length_squared(), 1.0)
			var vi := _vi[i]
			var tl: float = Design.tip_loss(s, wi) * s.wash[i]
			th = ra * tip * tip * s.rK * (s.rth * (1.0 + 1.5 * mu2) - (vax + vi) / tip) * tl
			# скорость, с которой диск отбрасывает воздух (Глауэрт); устанавливается не мгновенно
			var vh := sqrt(absf(th) / (2.0 * ra))
			var eq := th / (2.0 * ra * sqrt(vs.length_squared() + pow(vax + vi, 2.0) + 0.05))
			var x := vax / (vh + 0.05)
			if x < 0.0 and th > 0.0: # снижение: вихревое кольцо и авторотация
				var own := 1.0 - 1.125 * x - 1.372 * x * x - 1.718 * x * x * x - 0.655 * x * x * x * x if x > -2.0 else -x * 0.5 - sqrt(x * x * 0.25 - 1.0)
				var ring := smoothstep(0.35, 0.9, -x) * (1.0 - smoothstep(1.5, 2.0, -x))
				own += ring * (0.16 * sin(t * 31.0 + i * 2.1) + 0.11 * sin(t * 57.0 + i * 4.0) + 0.1 * sin(t * 13.0 + i * 1.3))
				eq = lerpf(eq, own * vh, clampf(1.25 - vs.length() / (vh + 0.05), 0.0, 1.0) * smoothstep(0.0, 0.25, -x))
			if up:
				var hh := maxf(agl + (b * p).y, R * 0.55)
				if b.y.y > 0.6 and hh < R * 5.0: eq *= 1.0 - pow(R / (4.0 * hh), 2.0) * b.y.y      # экранный эффект
			_vi[i] = clampf(vi + (eq - vi) * minf(h / (0.4 * R / (absf(eq) + 0.5) + h), 0.35), -tip, tip)
			var u2 := ra * tip * tip
			kq = (u2 * s.cpp * (1.0 + 4.65 * mu2) * (2.0 - tl / s.wash[i]) * R + th * (vax + s.kap * vi) / maxf(wi, 1.0)) / maxf(wi * wi, 1.0)
			kq = clampf(kq, -0.4 * s.kq, 3.0 * s.kq) if wi > 5.0 else s.kq
			# диск заваливается назад от встречного потока и тормозит; набегающая лопасть тянет сильнее
			_hf[i] = -mu * (th * 0.35 * 2.0 * maxf(2.0 * s.rth - (vax + vi) / tip, 0.0) + u2 * 2.0 * s.cpp)
			_hm[i] = (mu.cross(ax) * -0.18 - mu * s.spin[i] * 0.10) * th * R
		if eng <= 1:
			var vm := vbat * u
			var a: float = s.kt * s.kt / s.r
			var cur: float = (vm - s.kt * wi) / s.r
			var fr: float = s.q0 * clampf(wi / 20.0, 0.0, 1.0)
			if u <= 0.0 and not armed: # обмотки разомкнуты
				wi = (wi - h / s.j * fr) / (1.0 + h / s.j * kq * wi)
				cur = 0.0
			elif cur > s.esc:
				cur = s.esc
				wi = (wi + h / s.j * (s.kt * cur - fr)) / (1.0 + h / s.j * kq * wi)
			else:
				wi = (wi + h / s.j * (s.kt * vm / s.r - fr)) / (1.0 + h / s.j * (a + kq * wi))
				cur = maxf((vm - s.kt * wi) / s.r, 0.0)
			_iv_m[i] = cur
			itot += cur * u
		else:
			var q: float = Design.ice_torque(s, minf(u, _thr) if s.cls == "plane" else u, wi) * _rho / s.rho if u > 0.0 else 0.0
			if u > 0.0 and wi < s.wr * 0.18:
				q = maxf(q, s.qmax * 0.35) # стартер
			wi += h / s.j * (q - kq * wi * wi)
			fuel -= q * wi * 0.55 / 1000.0 / 3600.0 * h + (0.02 * s.pmax * h * 1.5e-7)
		wi = maxf(wi, 0.0)
		w[i] = wi
		thrust[i] = th
		_qr[i] = -s.spin[i] * (kq * wi * wi + s.j * (wi - w0) / h)     # разгон ротора тоже толкает корпус
	return itot

func _thermal(dt: float) -> void:
	for i in w.size():
		var cur := _iv_m[i]
		var loss: float = cur * cur * s.r + s.q0 * w[i]
		var wash: float = 0.25 + 0.75 * clampf(w[i] / (s.rpm * TAU / 60.0 + 1.0), 0.0, 1.0) + airspeed * 0.01
		temp[i] += (loss - (temp[i] - d.temp) * s.cool * wash) / s.heat * dt
		if alive[i] and temp[i] > d.tmax:
			alive[i] = false
			motor_burnt.emit(i)

# ---------------------------------------------------------------- автопилот коптера
func _copter_fc(dt: float, c: Array, b: Basis, v: Vector3, om: Vector3, pos: Vector3) -> void:
	var n: int = s.lift.size()
	if n == 0: return
	var yaw_r: float = -_expo(c[2]) * deg_to_rad(d.yrate)
	var sp := Vector3.ZERO
	var fmax_t: float = s.fmax * n
	var up_ok := maxf(b.y.y, 0.35)
	var tot: float = c[1] * c[1] * fmax_t if mode < 2 else 0.0
	var yawb := Basis(Vector3.UP, atan2(b.z.x, b.z.z) if absf(b.z.y) < 0.98 else 0.0)
	if mode == 0:
		sp = Vector3(-_expo(c[3]), 0, -_expo(c[4])) * deg_to_rad(d.rate)
	else:
		var tilt := Vector2(c[4], c[3]) * tan(deg_to_rad(d.ang))
		if mode == 2:
			# удержание позиции и высоты
			var rel := yawb.inverse() * v
			var want := Vector3(_expo(c[4]), 0, -_expo(c[3])) * float(d.vmax)
			var free := Vector2(c[4], c[3]).length() < 0.06
			if free and not _hold_ok and Vector2(v.x, v.z).length() < 1.5:
				_hold = pos; _hold_ok = true; 
			if not free: _hold_ok = false
			if _hold_ok:
				# приёмник GPS сам «плавает» на десятки сантиметров
				var gps := Vector3(0.3 * sin(t * 0.21) + 0.2 * sin(t * 0.53 + 1.0), 0, 0.3 * sin(t * 0.17 + 2.0) + 0.2 * sin(t * 0.61))
				want = (yawb.inverse() * (_hold + gps - pos)).limit_length(3.0) * 0.8
			var er := want - rel
			er.y = 0
			_ivel = (_ivel + er * dt * 0.5).limit_length(tan(deg_to_rad(d.ang)) * 0.7 * _g)
			var acc := er * 1.6 + _ivel
			tilt = Vector2(acc.x, -acc.z) / _g
			if _level: tilt = Vector2(c[4] * 0.3, 0.0)
			elif s.cls == "vtol" and airspeed > s.v_stall * 0.45: tilt = tilt.limit_length(0.12)
			var stick: float = c[1] * 2.0 - 1.0
			var vs := 0.0
			if absf(stick) > 0.08:
				vs = stick * (6.0 if stick > 0 else 3.5)
				_hold_y = pos.y
			else:
				vs = clampf((_hold_y - pos.y) * 1.2, -2.0, 2.0)
			var ev := vs - v.y
			_iv = clampf(_iv + ev * dt * 2.5, -_g * 0.35, _g * 0.7)
			tot = mass * maxf(_g + ev * 4.0 + _iv, _g * 0.2) / up_ok      # немного тяги всегда нужно для управления
			if agl < maxf(s.body, s.leg) + 0.25 and stick < -0.5:
				tot = 0.0
				_iv = 0.0
		tilt = tilt.limit_length(tan(deg_to_rad(d.ang)))
		var des := (yawb * Vector3(tilt.x, 1.0, -tilt.y)).normalized()
		var e := Vector3.UP.cross(b.inverse() * des)
		if (b.inverse() * des).y < 0: e = e.normalized()
		sp = Vector3(e.x, 0, e.z) * minf(_wc * 0.4, 7.0)
		sp = sp.limit_length(deg_to_rad(maxf(d.rate, 60.0)))
	# разворот вокруг вертикали
	sp += (b.inverse() * Vector3.UP if mode > 0 else Vector3.UP) * yaw_r
	var err := sp - om
	var lowthr := tot < mass * _g * 0.12 and agl < maxf(0.6, s.leg + 0.3)
	_int = Vector3.ZERO if lowthr else (_int + err * dt * _wc * 0.6).clamp(Vector3.ONE * -4.0, Vector3.ONE * 4.0)
	_dterm = _dterm.lerp((om - _prev_om) / dt, 0.25)
	_prev_om = om
	var kp: float = d.kp / 100.0
	var ac: Vector3 = err * _wc * kp + _int * _wc * 0.5 * (d.ki / 100.0) - _dterm * 0.12 * (d.kd / 100.0)
	ac.y = (err.y * minf(_wc * 0.35, 6.0) + _int.y * 1.0 * (d.ki / 100.0)) * d.ky / 100.0
	var tq := ac * _i + om.cross(_i * om)
	if lowthr: tq *= 0.2
	# микшер
	var kqf: float = s.kq / s.kf if s.prop else 0.0
	var tri: bool = s.servo >= 0
	if tri: # рыскание создаёт сервопривод, наклоняя задний мотор
		var react := 0.0
		for i in s.lift: react += _qr[i]
		var want := asin(clampf((tq.y - react) / maxf(s.mpos[s.servo].z * thrust[s.servo], 0.01), -0.6, 0.6))
		_tri = move_toward(_tri, 0.0 if lowthr else want, 9.0 * dt)
		tq.y = 0.0
	var fr: Array[float] = []
	var ymax := 0.0
	for i in n:
		ymax = maxf(ymax, absf(tq.y / (n * kqf + 1e-6)) if s.prop else 0.0)
	var ylim: float = s.fmax * 0.18
	var ys := minf(1.0, ylim / maxf(ymax, 1e-6))
	var lo := 1e9
	var hi := -1e9
	for i in n:
		var q: Array = s.mix[i]
		var f: float = tq.x * q[1] + tq.z * q[2]
		if s.prop: f += q[3] * tq.y / kqf * ys
		fr.append(f)
		lo = minf(lo, f)
		hi = maxf(hi, f)
	var rng := hi - lo
	var k := minf(1.0, s.fmax / maxf(rng, 1e-6))
	# доля каждого мотора в общей тяге; пределы оставляют запас на стабилизацию
	var bmin := 0.0
	var bmax := 1e9
	for i in n:
		var sh: float = maxf(s.mix[i][0], 0.02)
		bmin = maxf(bmin, minf(-fr[i] * k, s.fmax * 0.5) / sh)
		bmax = minf(bmax, maxf(s.fmax - fr[i] * k, 0.0) / sh)
	var base := clampf(tot, 0.0 if lowthr else minf(bmin, bmax), bmax)
	var vr: float = s.vfull / maxf(vbat, 1.0) if s.eng <= 1 else 1.0
	for i in n:
		var x: float = clampf((base * s.mix[i][0] + fr[i] * k) / s.fmax, 0.0, 1.0)
		duty[s.lift[i]] = clampf((sqrt(x) if s.prop else x) * lerpf(1.0, vr, 0.5), 0.045 if s.eng != 3 else 0.0, 1.0)

# ---------------------------------------------------------------- гибрид: коптер + самолёт
var _level := false
var _mode0 := 2

func toggle_vtol() -> void:
	if trans == 0: trans = 1
	else: trans = 0
	_reset_hold()

func _reset_hold() -> void:
	_hold_ok = false
	_hold_y = global_position.y
	_hold_h = global_position.y
	_int = Vector3.ZERO
	_ivel = Vector3.ZERO
	_iv = 0.0

func _vtol_fc(dt: float, c: Array, b: Basis, v: Vector3, om: Vector3, pos: Vector3) -> void:
	var va := (v - wind).length()
	if trans == 2:
		_plane_fc(dt, c, b, v, om, pos)
		for i in s.lift: duty[i] = 0.0
		if va < s.v_stall * 1.02 or b.y.y < -0.2: # подхват: снова держимся на подъёмных винтах
			trans = 1
			_reset_hold()
		return
	_level = trans == 1
	var m := mode
	if trans == 1: mode = 2
	_copter_fc(dt, c, b, v, om, pos)
	mode = m
	_level = false
	ail = 0.0
	ele = 0.0
	rud = 0.0
	for i in s.push: duty[i] = 1.0 if trans == 1 else 0.0
	if trans == 1 and va > minf(s.v_stall * 1.35, s.vtop * 0.85):
		trans = 2
		_reset_hold()

# ---------------------------------------------------------------- автопилот самолёта
func _plane_fc(dt: float, c: Array, b: Basis, v: Vector3, om: Vector3, pos: Vector3) -> void:
	var va: float = maxf((v - wind).length(), 3.0)
	var qs: float = clampf(pow(s.vcruise / va, 2.0), 0.15, 4.0)
	var thr: float = c[1]
	var ae := 0.0
	var aa := 0.0
	var ar := 0.0
	var sr := _expo(c[4])
	var sp := -_expo(c[3])       # на себя = нос вверх
	if mode == 0:
		aa = sr
		ae = sp + _trim(va)
		ar = c[2]
	else:
		var pit := asin(clampf(-b.z.y, -1.0, 1.0))
		var rol := atan2(-b.x.y, b.y.y)
		var want_r: float = sr * deg_to_rad(d.ang)
		var want_p: float = sp * deg_to_rad(28.0)
		if mode == 1: # угол, при котором крыло на этой скорости держит вес, плюс лёгкий набор
			var hold: float = mass * _g / (0.5 * _rho * va * va * s.lift_a) - s.lift_0
			want_p += clampf(hold, deg_to_rad(-3), deg_to_rad(12)) + deg_to_rad(1.0)
		if mode == 2:
			if absf(sp) > 0.06:
				_hold_h = pos.y + v.y * 0.8
				want_p = sp * deg_to_rad(25.0)
			else:
				if c[1] > 0.15: _hold_h = maxf(_hold_h, pos.y - agl + 8.0)      # не даём удерживать высоту ниже земли
				var vs := clampf((_hold_h - pos.y) * clampf(14.0 / va, 0.2, 0.5), -5.0, 0.16 * s.vcruise + 1.0)
				_iv = clampf(_iv + (vs - v.y) * dt * 0.012, -0.2, 0.25)
				want_p = clampf((vs - v.y) / va * 1.0 + vs / va + _iv, deg_to_rad(-20), deg_to_rad(20))
			# автомат тяги
			# стик посередине — крейсерская, вверх до упора — предельная скорость
			var vt: float = s.vcruise * (0.6 + 0.8 * c[1]) if c[1] < 0.5 else lerpf(s.vcruise, maxf(s.vtop, s.vcruise), (c[1] - 0.5) * 2.0)
			vt = clampf(maxf(vt, s.v_stall * 1.25 / sqrt(maxf(cos(rol), 0.4))), 0.0, s.vtop)
			_ivel.x = clampf(_ivel.x + (vt - va) * dt * 0.04, -0.3, 0.8)
			thr = clampf(0.2 + (vt - va) * 0.12 + _ivel.x + maxf(want_p, 0.0), 0.0, 1.0)
		if va < s.v_stall * 1.15: want_p = minf(want_p, deg_to_rad(-3.0))
		var rr := clampf((want_r - rol) * 3.0, -1, 1) * deg_to_rad(d.rate)
		var pr := (want_p - pit) * 2.5 + _g / va * tan(clampf(rol, -1.2, 1.2)) * sin(rol)
		pr = clampf(pr, -deg_to_rad(d.rate) * 0.5, deg_to_rad(d.rate) * 0.5)
		var er := rr + om.z          # крен вправо = отрицательная ось z
		var ep := pr - om.x
		var kp: float = d.kp / 100.0
		_int.x = clampf(_int.x + ep * dt * 1.2 * (d.ki / 100.0), -1, 1)
		_int.z = clampf(_int.z + er * dt * 0.5 * (d.ki / 100.0), -0.5, 0.5)
		aa = (er * 0.22 * kp + _int.z) * qs
		ae = (ep * 0.45 * kp + _int.x) * qs - om.x * 0.05 * (d.kd / 100.0) * qs
		var yr := -_g / va * sin(rol)
		ar = c[2] * 0.8 + (om.y - yr) * 0.25 * (d.ky / 100.0) * qs
	var step: float = d.servo / d.defl * dt
	ail = move_toward(ail, clampf(aa, -1, 1), step)
	ele = move_toward(ele, clampf(ae, -1, 1), step)
	rud = move_toward(rud, clampf(ar, -1, 1), step)
	for i in s.push:
		duty[i] = clampf(thr, 0.06, 1.0)

func _trim(va: float) -> float:
	var ref: float = s.vcruise
	return clampf(0.03 + clampf(s.sm, -8.0, 40.0) * 0.006 * pow(ref / va, 2.0), -0.2, 0.5)

# ---------------------------------------------------------------- аэродинамика крыла
var _af := Vector3.ZERO
var _at := Vector3.ZERO

func _aero(_f: Vector3, _q: Vector3, va: Vector3, om: Vector3, h: float) -> void:
	var F := Vector3.ZERO
	var M := Vector3.ZERO
	var df: float = deg_to_rad(d.defl)
	# у земли воздух не может скатываться вниз: меньше скос потока и индуктивное сопротивление
	var gr := 1.0
	if s.span > 0.0:
		var hb: float = 16.0 * maxf(agl, 0.05) / s.span
		gr = hb * hb / (1.0 + hb * hb)
	var eps: float = 2.0 * _clw / (PI * s.ar) * gr
	var mach := minf(va.length() / (20.05 * sqrt(d.temp + 273.15)), 0.85)
	var pg := 1.0 / sqrt(1.0 - mach * mach)                     # сжимаемость
	var wave := 12.0 * pow(maxf(mach - 0.62, 0.0), 3.0)
	var ei := -1
	var clsum := 0.0
	var cnt := 0
	var fwd := Vector3(0, 0, -1)
	var st_any := 0
	var slip: float = 0.0
	var th0: float = thrust[s.push[0]] if not s.push.is_empty() else 0.0
	if s.prop and th0 > 0.0 and s.get("slip", false): # обдув хвоста винтом
		slip = sqrt(maxf(va.z * va.z + 2.0 * th0 / (s.rho * PI * 0.25 * s.D * s.D), 0.0)) - absf(va.z)
	for e: Dictionary in s.el:
		ei += 1
		if e.wing != 0.0 and not wing_ok[e.wing] and absf(e.p.x) > s.span * 0.1:
			continue
		var vl: Vector3 = va + om.cross(e.p) - _gx * e.p.x
		var nr: Vector3 = e.n
		var u := -vl.z
		if e.wing == 0.0: u += slip * 0.5
		var wn := vl.dot(nr)
		var v2 := u * u + wn * wn
		if v2 < 0.04: continue
		var al := atan2(-wn, u)
		if e.dw > 0.0: al -= eps
		var ctl: float = e.ail * ail * df - e.ele * ele * df - e.rud * rud * df
		var ac: float = al + e.a0 + ctl
		var V := sqrt(v2)
		# маленькое и медленное крыло срывается раньше и тормозит сильнее (число Рейнольдса)
		var re: float = V * e.get("c", s.mac) * _rho / 1.8e-5
		var st: float = e.st - 0.055 * (1.0 - smoothstep(4.0e4, 2.2e5, re))
		# срыв развивается и исчезает с запаздыванием в несколько хорд пути
		var aa := absf(al + e.a0 * 0.5 + ctl * 0.4)
		_lag[ei] += (aa - _lag[ei]) * minf(h * V / (3.5 * float(e.get("c", s.mac)) + 0.01), 1.0)
		var stall: float = smoothstep(st - 0.035, st + 0.10, _lag[ei])
		var cl: float = lerpf(e.a * pg * ac, 1.05 * sin(2.0 * al) + ctl * 0.4, stall)
		var cd: float = e.cd0 * clampf(pow(3.0e5 / maxf(re, 1.0e4), 0.2), 0.7, 2.0) + wave + e.k * gr * cl * cl * (1.0 - stall) + ctl * ctl * 0.12 + stall * (0.1 + 1.7 * pow(sin(al), 2.0))
		if e.wing != 0.0:
			clsum += cl
			cnt += 1
			if stall > 0.5: st_any += 1
		var q: float = 0.5 * _rho * v2 * e.s
		var lift := (nr * u - fwd * wn) / V
		var drag := -(fwd * u + nr * wn) / V
		var ff := lift * (q * cl) + drag * (q * cd)
		F += ff
		M += e.p.cross(ff)
		if e.has("cz") and ctl != 0.0: # подъёмная сила руля приложена позади четверти хорды
			M.x -= e.cz * nr.y * q * e.a * ctl * (1.0 - stall)
			M.y += e.cz * nr.x * q * e.a * ctl * (1.0 - stall)
	_clw = lerpf(_clw, clsum / maxi(cnt, 1), minf(h * 60.0, 1.0))
	stalled = st_any >= 3
	alpha = atan2(-va.y, -va.z)
	# фюзеляж
	if s.cls == "copter":
		_af = F
		_at = M
		return
	F -= Vector3(va.x * absf(va.x) * s.fus_side, va.y * absf(va.y) * s.fus_side * 0.8, va.z * absf(va.z) * s.fus_cda) * 0.5 * _rho * (1.0 + 20.0 * wave)
	_af = F
	_at = M

# ---------------------------------------------------------------- повреждения
func _impact(dv: float, st: PhysicsDirectBodyState3D, b: Basis) -> void:
	crashed.emit(dv)
	if dv > s.strength:
		var lp := b.inverse() * (st.get_contact_local_position(0) - st.transform.origin)
		if s.plane:
			if absf(lp.x) > s.span * 0.12 or dv > s.strength * 2.0:
				_break_wing(signf(lp.x + 0.001))
			if dv > s.strength * 1.5:
				for i in alive.size(): _break_prop(i)
		else:
			for i in alive.size():
				if (s.mpos[i] as Vector3).distance_to(lp) < s.extent.x * (0.6 + dv / s.strength * 0.35):
					_break_prop(i)
		if dv > s.strength * 2.2:
			dead = true
			armed = false

func _break_prop(i: int) -> void:
	if alive[i]:
		alive[i] = false
		prop_broken.emit(i, s.mpos[i])

func _break_random() -> void:
	if s.plane: _break_wing([-1.0, 1.0].pick_random())
	else: _break_prop(randi() % alive.size())

func _break_wing(side: float) -> void:
	if wing_ok[side]:
		wing_ok[side] = false
		wing_broken.emit()

func thrust_ratio() -> PackedFloat64Array:
	var a := PackedFloat64Array()
	for x in thrust: a.append(x / s.fmax)
	return a
