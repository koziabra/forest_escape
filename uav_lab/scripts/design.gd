extends RefCounted
## Инженерный расчёт: из настроек получает массы, моменты инерции, тягу, аэродинамику и прогноз лётных данных.

const P := preload("res://scripts/parts.gd")
const C := preload("res://scripts/custom.gd")
const FRAME_DENS := [1050.0, 1140.0, 1850.0, 2700.0, 1600.0, 4430.0, 650.0]
const FRAME_STR := [0.5, 0.7, 1.1, 1.3, 1.7, 2.6, 0.55]
const SKIN_MASS := [1.1, 1.3, 2.3, 1.8]      # кг/м² крыла
const SKIN_SIG := [5.0e6, 9.0e6, 18.0e6, 45.0e6]   # эффективная прочность, Па
const PROP_DENS := [1.0, 0.95, 1.15, 0.75]
const CHEM := [ # Вт·ч/кг, номинал, полный, пустой (В на банку)
	[150.0, 3.7, 4.2, 3.3], [155.0, 3.8, 4.35, 3.35], [225.0, 3.6, 4.2, 2.8], [105.0, 3.2, 3.6, 2.6], [320.0, 3.75, 4.3, 3.2]]
const IN := 0.0254

static func ocv(chem: int, soc: float) -> float:
	var c: Array = CHEM[chem]
	soc = clampf(soc, 0.0, 1.0)
	return lerpf(c[3], c[1], smoothstep(0.0, 0.18, soc)) + (c[2] - c[1]) * pow(soc, 1.7)

static func air_density(alt: float, temp: float) -> float:
	return 101325.0 * exp(-alt * 9.81 / (287.0 * (temp + 273.15))) / (287.0 * (temp + 273.15))

static func box_i(m: float, x: float, y: float, z: float) -> Vector3:
	return Vector3(y * y + z * z, x * x + z * z, x * x + y * y) * m / 12.0

static func compute(src: Dictionary) -> Dictionary:
	var d := {}
	for k in src:   # все числа дробные, чтобы не было целочисленного деления
		d[k] = float(src[k]) if src[k] is int else src[k]
	var s := {}
	var warn: Array[String] = []
	var plane := int(d.frame) in P.FW
	var lay: String = P.LAYOUT[int(d.frame)]
	s.lay = lay
	var eng := int(d.eng)
	s.plane = plane
	s.eng = eng
	s.rho = air_density(d.alt0, d.temp)
	var g: float = d.grav
	var custom := lay == "custom"
	var n: int = int(d.eng_n) if plane else int(P.MOTORS[int(d.frame)])
	if custom: n = C.motors(d.parts)
	var coax := lay in ["x8", "y6"]
	s.coax = coax
	s.n = n
	# ---- двигатель и винт
	var D: float = d.pd * IN
	var x: float = d.pp / d.pd
	var xs: float = minf(x, 1.05)
	var B: float = d.pb
	s.prop = eng != 3
	s.D = D
	s.ct0 = (0.055 + 0.085 * xs) * pow(B / 2.0, 0.75) * (1.12 if d.duct == 1 else 1.0)
	s.cp0 = (0.012 + 0.02 * x + 0.055 * x * x) * pow(B / 2.0, 0.85)
	s.j0 = 1.05 * x + 0.12
	var pmass := 0.000075 * pow(d.pd, 2.3) * pow(B / 2.0, 0.9) * float(PROP_DENS[int(d.pm)])
	var duct_m: float = 0.0 if d.duct == 0 else 1.1 * D * D * 0.9
	var mmass := 0.0
	var rated := 0.0
	if eng <= 1:
		var vol: float = PI / 4.0 * d.st_d * d.st_d * d.st_h
		mmass = 0.000113 * pow(vol, 0.72) * (1.25 if eng == 1 else 1.0)
		var kt: float = 9.549 / d.kv
		var km2: float = 4.97e-4 * pow(vol / 2661.0, 1.4) * d.qual / 100.0 * (0.45 if eng == 1 else 1.0)
		s.kt = kt
		s.r = kt * kt / km2
		s.q0 = 0.0045 * vol / 2661.0 * (2.0 if eng == 1 else 1.0)
		s.cool = 0.6 * pow(vol / 2661.0, 0.667)
		s.heat = mmass * 0.8 * 450.0
		s.esc = d.esc
		s.j = mmass * 0.5 * pow(d.st_d * 0.0006, 2.0)
	elif eng == 2:
		mmass = 0.2 + 0.034 * d.cc
		rated = d.rpm * TAU / 60.0
		s.pmax = 78.0 * d.cc * (d.rpm / 7000.0) ** 0.6 * s.rho / 1.225
		s.qmax = s.pmax / rated * 1.12
		s.wr = rated
		s.j = mmass * 0.0006
		warn.append_array([] if not plane else [])
	else:
		mmass = 0.35 + d.jet / 95.0
		s.jet = d.jet * s.rho / 1.225
		s.lag = d.lag
		s.j = 0.0
		pmass = 0.0
		duct_m = 0.0
	s.j += pmass * D * D / 4.0 / 3.0 * 0.6
	s.kq = s.cp0 * s.rho * pow(D, 5) / pow(TAU, 3)     # момент = kq*w²
	s.kf = s.ct0 * s.rho * pow(D, 4) / pow(TAU, 2)     # тяга = kf*w²
	s.mmass = mmass
	# винт как несущий диск: T = ρA(ΩR)²·K·(θ - λ), λ — полный поток сквозь диск. K и θ подобраны так,
	# чтобы на месте получались ct0 и cp0, а нулевая тяга наступала при поступи j0
	var ct: float = s.ct0 * 4.0 / pow(PI, 3.0)
	var lam: float = sqrt(ct / 2.0)
	var cps: float = s.cp0 * 4.0 / pow(PI, 4.0)
	s.rA = PI * D * D * 0.25
	s.rth = maxf(s.j0 / PI, lam * 1.3)
	s.rK = ct / (s.rth - lam)
	s.cpp = maxf(cps - 1.12 * ct * lam, 0.15 * cps)       # профильные потери лопастей
	s.kap = (cps - s.cpp) / (ct * lam)                    # индуктивные потери сверх идеальных
	# ---- питание
	var ch: Array = CHEM[int(d.chem)]
	var ah: float = d.mah / 1000.0 * d.p
	var bat: float = d.s * ah * ch[1] / ch[0] + 0.01
	s.ah = ah
	s.rb = d.s * (0.42 / (d.c * ah)) + 0.002
	s.imax_b = d.c * ah
	s.cells = int(d.s)
	s.chem = int(d.chem)
	if d.temp < 5.0 and int(d.chem) < 3:
		s.rb *= 1.0 + (5.0 - d.temp) * 0.035
	s.soc0 = d.soc / 100.0
	var fuel: float = d.fuel * (0.74 if eng == 2 else 0.8) if eng >= 2 else 0.0
	s.fuel0 = fuel
	# ---- заряд
	var whn: int = 0 if d.wh == 0 else (int(d.wh_n) if d.deliv == 1 else 1)
	var whm: float = whn * d.wh_m
	s.whn = whn
	# ---- геометрия и масса планёра
	var elec: float = 0.028 + (n * d.esc * 0.0002 if eng <= 1 else 0.05) + d.vtx * 0.000015
	var frame_m := 0.0
	var mpos: Array[Vector3] = []
	var spin: Array[float] = []
	var I := Vector3.ZERO
	var dens: float = FRAME_DENS[int(d.mat)]
	if custom:
		frame_m = C.build(d, s, warn, mpos, spin, {"dens": dens, "strength": FRAME_STR[int(d.mat)], "skin": SKIN_MASS[int(d.skin)], "sig": SKIN_SIG[int(d.skin)],
			"motor": mmass + pmass + duct_m, "bat": bat, "fuel": fuel, "elec": elec + 0.02, "wh": whm})
		plane = s.plane
		I = s.inertia
	elif not plane:
		var R: float = d.size * 0.0005
		var t: float = d.arm * 0.001
		var na := n / 2 if coax else n      # число лучей
		var ends: Array[Vector3] = []
		for i in na:
			var a := TAU * (i + (0.0 if lay == "plus" else 0.5)) / na
			var e := Vector3(sin(a) * R, 0.0, -cos(a) * R * d.stretch)
			ends.append(e)
			var sp := 1.0 if i % 2 == 0 or lay == "y6" else -1.0
			mpos.append(e)
			spin.append(sp)
			if coax: # второй мотор снизу крутится навстречу
				mpos.append(e - Vector3(0, t * 1.1, 0))
				spin.append(-sp)
		if na == 3: # тяга трёх лучей должна уравновешиваться относительно центра масс
			var cz := (ends[0].z + ends[1].z + ends[2].z) / 3.0
			for i in na: ends[i].z -= cz
			for i in n: mpos[i].z -= cz
		s.ends = ends
		var arm_m: float = R * t * t * 3.0 * dens * minf(1.0, 0.0055 / t)  # толстые лучи полые
		var body: float = clampf(d.size * 0.00036, 0.06, 0.42)
		s.body = body
		var plates: float = body * body * 1.5 * (minf(t * 0.45, 0.0025) + 0.0006) * dens * 2.0
		var can: float = [0.0, body * body * 3.0, body * body * 9.0][int(d.canopy)]
		var gear: float = 0.0 if d.gear == 0 else 0.10 * (arm_m * na + plates)
		frame_m = arm_m * na + plates + can + gear
		for i in n:
			var pm := mmass + pmass + duct_m
			I += Vector3(mpos[i].z ** 2, mpos[i].length_squared(), mpos[i].x ** 2) * (pm + arm_m / 3.0)
		I += box_i(bat + plates + can + elec + whm + fuel, body, body * 0.8, body * 1.4)
		var dmin: float = 1e9
		for i in na:
			dmin = minf(dmin, ends[i].distance_to(ends[(i + 1) % na]))
		if s.prop and D * 1.02 > dmin:
			warn.append("Винты задевают друг друга! Увеличь раму или уменьши винт")
		s.clash = s.prop and D * 1.02 > dmin
		s.area = Vector3(body * 1.5 * body * 0.55, body * 1.5 * body + n * R * t * 3.0, body * body * 0.55) 
		s.area += Vector3(R * t * n * 0.4 + n * 0.0011 * pow(mmass / 0.033, 0.667), 0, R * t * n * 0.4 + n * 0.0011 * pow(mmass / 0.033, 0.667))
		s.cd = [1.15, 0.6, 0.95][int(d.canopy)]
		s.strength = 4.0 * FRAME_STR[int(d.mat)] * sqrt(maxf(t, 0.001) / 0.005) * (1.5 if d.canopy == 2 else 1.0)
		s.extent = Vector3(R * 1.5, body * 0.55, R * 1.5 * d.stretch)
	else:
		_plane(d, s, warn, mpos, spin)
		frame_m = s.wing_m + s.fus_m
		s.strength = 6.0 * [0.8, 0.7, 1.2, 1.6][int(d.skin)]
		if s.prop and D > d.span / maxi(n, 1) and d.eng_pos >= 2:
			warn.append("Винты на крыле слишком большие")
	s.mpos = mpos
	s.spin = spin
	s.parts = {"Планёр": frame_m, "Двигатели": mmass * n, "Винты": (pmass + duct_m) * n, "Батарея": bat, "Электроника": elec + 0.02}
	if fuel > 0.0:
		s.parts["Топливо"] = fuel
	if whm > 0.0:
		s.parts["Боевая часть"] = whm
	var mass := 0.0
	for k in s.parts:
		mass += s.parts[k]
	s.mass = mass
	if plane and not custom:
		var L: float = d.fus_len
		var semi: float = d.span * 0.5
		var mw: float = s.wing_m
		I = Vector3(mw * d.chord * d.chord * 1e-6 / 12.0, mw * d.span * d.span / 12.0, mw * d.span * d.span / 12.0) * 0.75
		I += box_i(mass - mw, d.fus_d * 0.001, d.fus_d * 0.001, L * 0.8)
		if lay == "tandem": I += Vector3(1, 1, 0) * mw * pow(d.fus_len * 0.3, 2.0)
		if d.eng_pos >= 2:
			for p in mpos:
				I += Vector3(0, p.x * p.x, p.x * p.x) * mmass
		s.extent = Vector3(semi, d.fus_d * 0.0005, L * 0.5)
	s.inertia = I
	if not custom: # общие для всех схем списки: какие моторы держат, какие толкают
		var all: Array[int] = []
		var none: Array[int] = []
		for i in n: all.append(i)
		s.cls = "plane" if plane else "copter"
		s.lift = none if plane else all
		s.push = all if plane else none
		s.mk = []
		s.wash = []
		for i in n:
			s.mk.append((2 if int(d.eng_pos) in [1, 3] else 1) if plane else 0)
			s.wash.append(0.82 if coax and i % 2 == 1 else 1.0)
		s.slip = plane and int(d.eng_pos) in [0, 2]
		s.span = d.span if plane else 0.0
		s.sm = d.cg
		s.damp_r = s.extent.x
		s.leg = s.body * (0.76 if d.gear == 1 else 0.4)
		if not plane: s.el = []
	s.servo = -1      # мотор с поворотным приводом: нужен, когда подъёмных моторов три
	if s.lift.size() == 3:
		s.servo = s.lift[0]
		for i in s.lift:
			if mpos[i].z > mpos[s.servo].z: s.servo = i
	s.mix = C.mixer(s, s.prop and s.servo < 0) if not s.lift.is_empty() else []
	# ---- статическая тяга с просадкой батареи
	s.vfull = ocv(s.chem, s.soc0) * s.cells
	var full := static_point(s, 1.0)
	s.fmax = full.f
	s.imot = full.i
	var share := 0.0      # самая нагруженная доля: важно, если центр масс не посередине
	s.neff = 0.0          # нижние винты соосных пар работают в потоке верхних
	for i in (s.push if plane else s.lift): s.neff += s.wash[i]
	for q in s.mix: share = maxf(share, q[0])
	s.twr = full.f * s.neff / (mass * g)
	if custom and not plane:
		s.twr = minf(s.twr, full.f / (maxf(share, 0.01) * mass * g))
		for q in s.mix:
			if q[0] < 0.02 and s.lift.size() >= 3:
				warn.append("Центр масс не между моторами: перевернётся. Нажми «Отцентровать»")
				break
	var nact: int = s.push.size() if plane else s.lift.size()      # сколько моторов работает одновременно
	if s.cls == "vtol": nact = maxi(nact, s.push.size())
	s.rpm = full.w * 60.0 / TAU
	s.mach = full.w * D * 0.5 / (331.3 * sqrt(1.0 + d.temp / 273.15)) if s.prop else 0.0
	if eng <= 1:
		if full.i > d.esc * 0.98:
			warn.append("Регулятор ограничивает ток (%d А)" % int(d.esc))
		if full.i * nact > s.imax_b:
			warn.append("Батарея перегружена: %d А при норме %d А" % [full.i * nact, s.imax_b])
		var ploss: float = full.i * full.i * s.r
		var teq: float = d.temp + ploss / s.cool
		if teq > d.tmax:
			warn.append("На полном газу моторы сгорят (до %d °C)" % int(minf(teq, 999)))
	if s.mach > 0.85:
		warn.append("Концы лопастей почти сверхзвуковые: потеря тяги")
	# ---- лётные данные
	s.v_stall = 0.0
	if not plane:
		s.hover = sqrt(clampf(1.0 / maxf(s.twr, 0.01), 0.0, 1.0))
		if s.twr < 1.05:
			warn.append("Не взлетит: тяги меньше веса")
		elif s.twr < 1.5:
			warn.append("Малый запас тяги, управление вялое")
		var nl: int = maxi(s.lift.size(), 1)
		var hp := thrust_power(s, mass * g / nl)
		s.time = _endurance(s, hp * nl)
		s.time_hover = s.time
		var tilt_f := sqrt(maxf(s.twr * s.twr - 1.0, 0.0)) * mass * g * 0.8
		var vd := sqrt(tilt_f / (0.5 * s.rho * s.cd * (s.area.z + s.area.y * 0.35) + 0.004))
		s.vtop = minf(vd, full.w / TAU * D * s.j0 * 0.72) if s.prop else vd
		if s.eng == 2:
			warn.append("ДВС на коптере медленно меняет тягу: летит нестабильно")
		if s.eng == 3:
			warn.append("Турбины не дают рыскания и реагируют с задержкой")
	if s.cls != "copter":
		n = maxi(s.push.size(), 1)
		var clm: float = 1.15 + d.camber * 0.06
		s.v_stall = sqrt(2.0 * mass * g / (s.rho * s.sw * clm))
		var ar: float = s.ar
		var cd0: float = s.cd0
		var lo := 0.0
		var hi := 400.0
		for i in 20:
			var v := (lo + hi) / 2.0
			var q: float = 0.5 * s.rho * v * v
			var cl: float = mass * g / (q * s.sw + 0.001)
			var drag: float = q * s.sw * (cd0 + cl * cl / (PI * ar * 0.8)) if v > s.v_stall else 0.0
			var th: float
			if s.prop:
				th = air_thrust(s, v) * n
			else:
				th = s.jet * n * maxf(1.0 - v / 900.0, 0.1)
			if th > drag: lo = v
			else: hi = v
		s.vtop = lo
		s.vcruise = maxf(1.5 * s.v_stall, minf(lo * 0.6, 2.2 * s.v_stall))
		var q2: float = 0.5 * s.rho * s.vcruise * s.vcruise
		var cl2: float = mass * g / (q2 * s.sw)
		var dr: float = q2 * s.sw * (cd0 + cl2 * cl2 / (PI * ar * 0.8))
		s.ld = mass * g / dr
		s.drag_cr = dr
		s.time = _endurance(s, dr * s.vcruise / 0.62) if s.prop else fuel / (4.4e-5 * dr / 0.9)
		if s.vtop < s.v_stall * 1.25:
			warn.append("Не полетит: мало тяги для этой массы")
		if d.cg < 3 and not custom:
			warn.append("Центровка слишком задняя: будет сваливаться")
		if s.glim < 3.5:
			warn.append("Крыло слабое: сломается при %.1f g" % s.glim)
	if bat > mass * 0.6:
		warn.append("Батарея весит больше половины аппарата")
	s.warn = warn
	return s

static func _endurance(s: Dictionary, p: float) -> float:
	if s.eng <= 1:
		return s.ah * s.vfull * 0.93 * s.soc0 * 0.82 / (p + 6.0) * 3600.0
	if s.eng == 2:
		return s.fuel0 / ((p + 0.12 * s.pmax) * 0.55 / 1000.0 / 3600.0 + 1e-6)
	return s.fuel0 / (4.4e-5 * s.mass * 9.81)

## Электрическая мощность на мотор для заданной тяги в висении
static func thrust_power(s: Dictionary, f: float) -> float:
	if not s.prop:
		return 1.0
	var w := sqrt(f / s.kf)
	var q: float = s.kq * w * w
	if s.eng == 2:
		return q * w
	var i: float = (q + s.q0) / s.kt
	return (i * s.r + s.kt * w) * i / 0.96

## Установившийся режим на стенде при газе u: тяга f, обороты w, ток i
static func static_point(s: Dictionary, u: float) -> Dictionary:
	if s.eng == 3:
		return {"f": s.jet * u, "w": 0.0, "i": 0.0}
	if s.eng == 2:
		var w := 10.0
		for k in 40:
			w = lerpf(w, sqrt(maxf(ice_torque(s, u, w), 0.0) / s.kq), 0.3)
		return {"f": s.kf * w * w * tip_loss(s, w), "w": w, "i": 0.0}
	var i := 0.0
	var w2 := 0.0
	for k in 30:
		var v: float = maxf(s.vfull - s.n * i * u * s.rb, 1.0) * u
		var a: float = s.kt * s.kt / s.r
		var c: float = s.kt * v / s.r - s.q0
		w2 = (-a + sqrt(maxf(a * a + 4.0 * s.kq * c, 0.0))) / (2.0 * s.kq)
		var ii: float = (v - s.kt * w2) / s.r
		if ii > s.esc:
			ii = s.esc
			w2 = sqrt(maxf(s.kt * ii - s.q0, 0.0) / s.kq)
		i = lerpf(i, ii, 0.4)
	return {"f": s.kf * w2 * w2 * tip_loss(s, w2), "w": w2, "i": i}

static func ice_torque(s: Dictionary, u: float, w: float) -> float:
	var r: float = w / s.wr
	return s.qmax * (0.09 + 0.91 * u) * clampf(1.12 - 0.25 * r * r * r, 0.0, 1.2) * clampf(3.2 - 2.4 * r, 0.0, 1.0)

static func tip_loss(s: Dictionary, w: float) -> float:
	var m: float = w * s.D * 0.5 / 340.0
	return 1.0 - 0.5 * smoothstep(0.85, 1.25, m)

## Винт в осевом потоке v при оборотах w: [тяга, момент]. Скорость отсасывания находится из теоремы импульсов
static func rotor(s: Dictionary, w: float, v: float) -> Array:
	var u: float = maxf(w * s.D * 0.5, 0.1)
	var a: float = u * s.rK
	var b: float = 2.0 * v + a
	var c: float = a * (s.rth * u - v)
	var vi: float = (-b + sqrt(maxf(b * b + 8.0 * c, 0.0))) * 0.25
	var f: float = s.rho * s.rA * a * (s.rth * u - v - vi) * tip_loss(s, w)
	return [f, s.rho * s.rA * u * u * s.cpp * s.D * 0.5 + f * (v + s.kap * vi) / maxf(w, 1.0)]

## Тяга на полном газу на скорости v: обороты, при которых момент мотора равен моменту винта
static func air_thrust(s: Dictionary, v: float) -> float:
	var lo := 1.0
	var hi: float = s.vfull / s.kt if s.eng <= 1 else s.wr * 1.4
	for k in 16:
		var w := (lo + hi) * 0.5
		var q: float
		if s.eng <= 1:
			var i := 0.0
			var vb: float = s.vfull
			for j in 2:
				i = clampf((vb - s.kt * w) / s.r, 0.0, s.esc)
				vb = s.vfull - maxi(s.push.size(), 1) * i * s.rb
			q = s.kt * i - s.q0
		else: q = ice_torque(s, 1.0, w)
		if q > float(rotor(s, w, v)[1]): lo = w
		else: hi = w
	return rotor(s, lo, v)[0]

static func _plane(d: Dictionary, s: Dictionary, warn: Array, mpos: Array, spin: Array) -> void:
	var lay: String = s.lay
	var tail := int(d.frame) in P.TAILED
	var elevon := lay in ["wing", "delta"]
	var cr: float = d.chord * 0.001
	var ct: float = cr * d.taper
	var semi: float = d.span * 0.5
	var one: float = d.span * (cr + ct) * 0.5      # площадь одного крыла
	var ar: float = d.span * d.span / one
	var mac: float = 2.0 / 3.0 * cr * (1.0 + d.taper + d.taper * d.taper) / (1.0 + d.taper)
	var L: float = d.fus_len
	var fd: float = d.fus_d * 0.001
	# список крыльев: смещение от основного и знак работы рулём высоты
	var gap: float = L * 0.6
	var ws: Array = [{"y": 0.0, "z": 0.0, "ele": 1.0 if elevon else 0.0, "ail": true}]
	if lay == "tandem":
		ws = [{"y": 0.0, "z": 0.0, "ele": -1.0, "ail": true}, {"y": 0.0, "z": gap, "ele": 1.0, "ail": true}]
	elif lay == "biplane":
		ws = [{"y": -cr * 0.55, "z": 0.0, "ele": 0.0, "ail": true}, {"y": cr * 0.55, "z": -cr * 0.12, "ele": 0.0, "ail": true}]
	s.ws = ws
	var sw: float = one * ws.size()
	var ew: float = 0.8 if lay != "biplane" else 0.62   # крылья биплана мешают друг другу
	s.sw = sw
	s.ar = ar
	s.mac = mac
	var a3: float = TAU * ar / (ar + 2.0) * cos(deg_to_rad(d.sweep))
	var el: Array = []
	var dih: float = deg_to_rad(d.dihed)
	var tsw: float = tan(deg_to_rad(d.sweep))
	var a0: float = deg_to_rad(d.camber * 1.05)
	var ceff: float = sqrt(d.surf / 100.0) * 1.05
	# каждая консоль — 4 полосы (ось z назад, четверть хорды корня в z=0)
	for wi in ws.size():
		var wg: Dictionary = ws[wi]
		for side: float in [-1.0, 1.0]:
			for k in 4:
				var f := (k + 0.5) / 4.0
				var y := f * semi
				var c := lerpf(cr, ct, f)
				var nrm := Vector3(-side * sin(dih), cos(dih), 0)
				var e := {"p": Vector3(side * y, y * sin(dih) + wg.y, y * tsw + wg.z), "n": nrm, "s": c * semi / 4.0, "a": a3 * (0.88 if lay == "biplane" else 1.0), "a0": a0, "c": c,
					"cd0": 0.009 + 0.0004 * d.thick, "k": 1.0 / (PI * ar * ew), "ail": 0.0, "ele": 0.0, "rud": 0.0, "dw": 0.6 if lay == "tandem" and wi == 1 else 0.0, "wing": side, "st": deg_to_rad(10.0 + d.thick * 0.3 + (8.0 if lay == "delta" else 0.0))}
				if elevon:
					if k >= 1:
						e.ail = -side * ceff
						e.ele = ceff
					e.a0 = a0 * (0.9 if k < 2 else 0.2) - (deg_to_rad(2.2) if k >= 2 else 0.0)  # крутка и S-профиль
				elif lay == "tandem":
					e.ele = ceff * wg.ele * 0.8
					if k >= 2: e.ail = -side * ceff * 0.8
					if wi == 0: e.a0 += deg_to_rad(1.0)
				elif k >= 2: e.ail = -side * ceff
				el.append(e)
	# ---- оперение
	var st: float = sw * d.tail_s / 100.0 if tail else 0.0
	var sv: float = sw * d.fin_s / 100.0
	var zt := maxf(L * 0.62, cr * 1.2)
	if lay == "boom": zt = maxf(d.boom, cr * 1.1)
	if lay == "canard": zt = -maxf(L * 0.5, cr * 1.1)
	s.st = st
	s.sv = sv
	if lay == "vtail":
		# две наклонные плоскости работают и рулём высоты, и рулём направления
		var pan := (st + sv) * 0.5
		for side: float in [-1.0, 1.0]:
			var v := sqrt(pan * 2.5) * 0.45
			el.append({"p": Vector3(side * v * 0.77, v * 0.64, zt), "n": Vector3(-side * 0.64, 0.77, 0), "s": pan, "a": TAU * 4.5 / 6.5, "a0": deg_to_rad(-1.0), "c": sqrt(pan / 2.5),
				"cd0": 0.012, "k": 0.1, "ail": 0.0, "ele": ceff * 1.1, "rud": -side * ceff, "dw": 0.7, "wing": 0.0, "st": deg_to_rad(16)})
	elif tail:
		var ty: float = sqrt(sv * 1.5) + fd * 0.1 if lay == "ttail" else 0.0
		for side: float in [-1.0, 1.0]:
			el.append({"p": Vector3(side * sqrt(st * 4.0) * 0.25, ty, zt), "n": Vector3.UP, "s": st * 0.5, "a": TAU * 4.0 / 6.0, "a0": deg_to_rad(2.5 if lay == "canard" else -1.0), "c": sqrt(st / 4.0),
				"cd0": 0.012, "k": 0.1, "ail": 0.0, "ele": ceff * (-1.1 if lay == "canard" else 1.1), "rud": 0.0, "dw": {"ttail": 0.4, "canard": 0.0}.get(lay, 1.0), "wing": 0.0, "st": deg_to_rad(15)})
	# кили: [x, z] каждого
	var fins: Array = []
	var end := L * 0.64
	match lay:
		"wing": fins = [[-semi, semi * tsw + ct * 0.3], [semi, semi * tsw + ct * 0.3]]
		"boom":
			s.bx = maxf(s.D * 0.55 + 0.04 if s.prop else fd * 0.8, d.span * 0.11)
			fins = [[-s.bx, zt], [s.bx, zt]]
		"delta": fins = [[0.0, cr * 0.5]]
		"canard": 
			end = zt - L * 0.08 + L
			fins = [[0.0, maxf(end - sqrt(sv / 1.5) * 0.6, cr * 0.6)]]
		"tandem":
			end = gap + L * 0.2
			fins = [[0.0, end - sqrt(sv / 1.5) * 0.6]]
		"vtail": fins = []
		_: fins = [[0.0, zt]]
	s.fins = fins
	for q in fins:
		var one_v: float = sv / fins.size()
		el.append({"p": Vector3(q[0], sqrt(one_v * 1.5) * 0.45 + (fd * 0.4 if fins.size() == 1 else 0.0), q[1]), "n": Vector3.RIGHT, "s": one_v, "a": TAU * 1.6 / 3.6, "a0": 0.0, "c": sqrt(one_v / 1.5), "cd0": 0.012, "k": 0.2,
			"ail": 0.0, "ele": 0.0, "rud": ceff, "dw": 0.0, "wing": 0.0, "st": deg_to_rad(18)})
	# фокус аппарата и центр масс
	var num := 0.0
	var den := 0.0
	for e in el:
		if absf(e.n.y) > 0.5:
			var w: float = e.a * e.s * e.n.y * e.n.y * (1.0 - e.dw * 2.0 * a3 / (PI * ar))
			num += w * e.p.z
			den += w
	num -= 0.6 * fd * fd * L * 1.5 # дестабилизация фюзеляжа
	var np := num / den
	s.lift_a = den          # прирост подъёмной силы на радиан, м²
	s.lift_0 = 0.0
	for e in el:
		if e.wing != 0.0: s.lift_0 += e.a * e.s * e.a0 / den
	var zcg: float = np - d.cg / 100.0 * mac
	s.zcg = zcg
	s.zt = zt
	for e in el:
		e.p.z -= zcg
	s.el = el
	s.wing_m = sw * (SKIN_MASS[int(d.skin)] + d.thick * 0.02) * (1.0 + 0.05 * ar * 0.5) + (st + sv) * 1.2
	if lay == "boom": s.wing_m += zt * 2.0 * 0.12 * (0.5 + fd * 2.0)
	if lay == "biplane": s.wing_m *= 1.08   # стойки
	s.fus_m = PI * fd * L * 0.75 * (FRAME_DENS[int(d.mat)] * 0.0009)
	# нос фюзеляжа относительно ЦМ
	match lay:
		"wing", "delta": s.nose = -L * 0.5 - zcg + cr * 0.32
		"boom": s.nose = -L * 0.62 - zcg + cr * 0.2
		"canard", "tandem": s.nose = end - L - zcg
		_: s.nose = -L * 0.36 - zcg
	var n := int(s.n)
	for i in n:
		spin.append(1.0 if i % 2 == 0 else -1.0)
		var off := (i - (n - 1) * 0.5)
		if d.eng_pos >= 2:
			if n == 1:
				mpos.append(Vector3(0, 0, s.nose - 0.02 if d.eng_pos == 2 else s.nose + L + 0.02))
			else:
				var xx: float = off / ((n - 1) * 0.5) * semi * 0.5
				mpos.append(Vector3(xx, absf(xx) * sin(dih), absf(xx) * tsw - zcg + (-cr * 0.4 if d.eng_pos == 2 else lerpf(cr, ct, 0.5) * 0.75 + 0.03)))
		else:
			var sp: float = minf(s.D * 1.05 if s.prop else fd * 0.62, d.span / maxi(n, 1))
			mpos.append(Vector3(off * sp, 0, s.nose - 0.02 if d.eng_pos == 0 else s.nose + L + 0.02))
	s.cd0 = 0.012 + 0.0004 * d.thick + (PI * fd * fd * 0.25 * 0.16 + n * 0.0006) / sw + 0.014 * ((st + sv) / sw) + 0.0014
	s.fus_cda = PI * fd * fd * 0.25 * 0.16 + n * 0.0006
	s.fus_side = fd * L * 0.7
	var mroot: float = SKIN_SIG[int(d.skin)] * 0.04 * cr ** 3 * pow(d.thick / 100.0, 2.0)
	s.mroot = mroot
	var m_est: float = 0.0
	m_est = s.wing_m + s.fus_m + s.mmass * n + s.fuel0 + (0.0 if d.wh == 0 else d.wh_m * s.whn) + 0.2 + d.s * d.mah * 0.001 * d.p * CHEM[int(d.chem)][1] / CHEM[int(d.chem)][0]
	s.glim = mroot * ws.size() / (m_est * d.grav * semi * 0.5 * 0.42)
	s.body = fd
