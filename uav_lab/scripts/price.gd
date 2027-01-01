extends RefCounted
## Сколько стоит аппарат (рубли). Используется в карьере и показывается в ангаре.

static func cost(d: Dictionary, s: Dictionary) -> Dictionary:
	var n := int(s.n)
	var o := {}
	var fm: float = s.wing_m if s.has("wing_m") else 0.0
	var body: float = maxf(s.parts["Планёр"] - fm, 0.0)
	o["Рама и корпус"] = 800.0 + body * [1500.0, 2500.0, 4000.0, 3500.0, 9000.0, 30000.0, 1200.0][int(d.mat)]
	if fm > 0.0: o["Крылья"] = 500.0 + fm * [1500.0, 3000.0, 5500.0, 13000.0][int(d.skin)]
	if s.cls == "copter" and s.lay != "custom": o["Рама и корпус"] += [0.0, 1500.0, 9000.0][int(d.canopy)] * (0.5 + d.size / 900.0)
	match int(d.eng):
		0, 1:
			var q: float = d.qual / 100.0
			o["Моторы"] = n * (700.0 + s.mmass * 24000.0 * q * q * (0.7 + 0.3 * d.tmax / 200.0)) * (0.45 if d.eng == 1 else 1.0)
			o["Регуляторы"] = n * (300.0 + d.esc * 22.0)
		2: o["Моторы"] = n * (12000.0 + d.cc * 750.0 * pow(d.rpm / 7000.0, 0.5))
		3: o["Моторы"] = n * (90000.0 + d.jet * 1900.0 / pow(maxf(d.lag, 0.3), 0.25))
	if s.prop:
		o["Винты"] = n * pow(d.pd, 1.6) * 14.0 * (0.5 + d.pb * 0.25) * [1.0, 0.9, 2.4, 1.6][int(d.pm)]
		if d.duct == 1: o["Винты"] += n * d.pd * 90.0
	var wh: float = s.ah * s.vfull * 0.9
	o["Питание"] = 200.0 + wh * 30.0 * [1.0, 1.15, 1.1, 0.9, 3.0][int(d.chem)] * (0.65 + minf(d.c, 160.0) / 200.0)
	if d.eng >= 2: o["Питание"] += 2500.0 + d.fuel * 400.0
	o["Электроника"] = 3000.0 + [4500.0, 1200.0, 16000.0][int(d.cam)] + d.vtx * 1.6
	if s.el.size() > 0: o["Электроника"] += 2400.0 + d.servo * 3.0
	if s.cls == "vtol": o["Электроника"] += 6000.0
	if s.servo >= 0: o["Электроника"] += 900.0
	if s.whn > 0:
		o["Груз / заряд"] = s.whn * (300.0 + d.wh_m * 250.0 if d.wh == 1 else 1200.0 + d.wh_m * 2500.0 * d.wh_pow / 100.0)
		if d.deliv == 1: o["Груз / заряд"] += 900.0
	return o

static func total(d: Dictionary, s: Dictionary) -> int:
	var c := 0.0
	var o := cost(d, s)
	for k in o: c += o[k]
	return int(ceilf(c / 100.0) * 100.0)

## 1234567 -> "1 234 567 ₽"
static func rub(v: float) -> String:
	var t := str(absi(int(v)))
	var o := ""
	while t.length() > 3:
		o = " " + t.right(3) + o
		t = t.left(-3)
	return ("-" if v < 0 else "") + t + o + " ₽"
