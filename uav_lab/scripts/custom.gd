extends RefCounted
## «Своя схема»: аппарат из отдельных деталей. Здесь описание деталей, перевод готовых схем в детали
## и расчёт: масса, центр масс, моменты инерции, крылья, раскладка тяги по моторам.
## Координаты деталей в сантиметрах: x вбок, y вверх, z ВПЕРЁД (в физике вперёд = -z).

const ID := 18            # номер схемы в parts.gd
const MAX_PARTS := 30
const MAX_MOTORS := 12

const X := {"k": "x", "n": "Вбок от оси", "u": "см", "v": 0, "a": -300, "b": 300, "s": 0.5}
const Y := {"k": "y", "n": "Вверх / вниз", "u": "см", "v": 0, "a": -100, "b": 100, "s": 0.5}
const Z := {"k": "z", "n": "Вперёд / назад", "u": "см", "v": 0, "a": -300, "b": 300, "s": 0.5}
const MIR := {"k": "mir", "n": "Симметрично", "v": 1, "o": ["Одна деталь", "Пара слева и справа"]}

## что можно поставить и что у детали настраивается
const DEF := {
	"motor": {"n": "Мотор", "f": [
		{"k": "dir", "n": "Куда тянет", "v": 0, "o": ["Вверх", "Вперёд, винт спереди", "Вперёд, винт сзади"]}, MIR, X, Z, Y]},
	"wing": {"n": "Крыло", "f": [
		{"k": "role", "n": "Чем управляет", "v": 0, "o": ["Крен (элероны)", "Высота (руль)", "Крен и высота", "Без рулей"]}, Z, Y,
		{"k": "span", "n": "Размах", "u": "см", "v": 120, "a": 10, "b": 700, "s": 1},
		{"k": "chord", "n": "Ширина у корня", "u": "см", "v": 22, "a": 3, "b": 220, "s": 0.5},
		{"k": "taper", "n": "Сужение (конец/корень)", "u": "", "v": 0.7, "a": 0.1, "b": 1.5, "s": 0.05},
		{"k": "sweep", "n": "Стреловидность", "u": "°", "v": 0, "a": -40, "b": 65, "s": 1},
		{"k": "dihed", "n": "Подъём концов", "u": "°", "v": 2, "a": -50, "b": 50, "s": 1},
		{"k": "inc", "n": "Угол установки", "u": "°", "v": 1, "a": -8, "b": 10, "s": 0.5},
		{"k": "x", "n": "Отступ от оси", "u": "см", "v": 0, "a": 0, "b": 200, "s": 0.5}]},
	"fin": {"n": "Киль", "f": [
		MIR, X, Z, Y,
		{"k": "h", "n": "Высота", "u": "см", "v": 18, "a": 2, "b": 150, "s": 0.5},
		{"k": "chord", "n": "Ширина", "u": "см", "v": 14, "a": 2, "b": 120, "s": 0.5},
		{"k": "taper", "n": "Сужение", "u": "", "v": 0.6, "a": 0.2, "b": 1.2, "s": 0.05},
		{"k": "sweep", "n": "Наклон назад", "u": "°", "v": 20, "a": -20, "b": 60, "s": 1}]},
	"body": {"n": "Корпус", "f": [
		{"k": "shape", "n": "Форма", "v": 0, "o": ["Обтекаемый", "Капля с хвостом", "Труба", "Коробка"]}, MIR,
		{"k": "len", "n": "Длина", "u": "см", "v": 40, "a": 5, "b": 500, "s": 1},
		{"k": "dia", "n": "Толщина", "u": "см", "v": 10, "a": 2, "b": 60, "s": 0.5}, X, Z, Y]},
	"beam": {"n": "Балка", "f": [
		{"k": "axis", "n": "Направление", "v": 0, "o": ["Вдоль", "Поперёк", "Вверх"]}, MIR,
		{"k": "len", "n": "Длина", "u": "см", "v": 60, "a": 3, "b": 400, "s": 1},
		{"k": "dia", "n": "Толщина", "u": "см", "v": 1.6, "a": 0.4, "b": 12, "s": 0.2}, X, Z, Y]},
	"bat": {"n": "Батарея и топливо", "f": [Z, Y]},
	"load": {"n": "Груз / заряд", "f": [Z, Y]},
}
const ADD := ["motor", "wing", "fin", "body", "beam"]

static func make(t: String, over := {}) -> Dictionary:
	var q := {"t": t, "x": 0.0, "y": 0.0, "z": 0.0}
	for f in DEF[t].f: q[f.k] = f.v
	q.merge(over, true)
	return q

## Приводит детали из файла к допустимым значениям и добавляет обязательные
static func clean(src) -> Array:
	var out := []
	var have := {}
	var motors := 0
	if src is Array:
		for q in src:
			if out.size() >= MAX_PARTS: break
			if not q is Dictionary or not DEF.has(q.get("t")): continue
			var t: String = q.t
			if t in ["bat", "load"] and have.has(t): continue
			var r := make(t)
			for f in DEF[t].f:
				var v = q.get(f.k)
				if not (v is float or v is int): continue
				if f.has("o"): r[f.k] = clampi(int(v), 0, f.o.size() - 1)
				else: r[f.k] = clampf(float(v), f.a, f.b)
			if t == "motor":
				var c := inst(r).size()
				if motors + c > MAX_MOTORS: continue
				motors += c
			have[t] = true
			out.append(r)
	if not have.has("body"): out.push_front(make("body"))
	if motors == 0: out.append(make("motor", {"x": 15.0, "z": 15.0}))
	if not have.has("bat"): out.append(make("bat"))
	if not have.has("load"): out.append(make("load", {"y": -5.0}))
	return out

## Положения детали в метрах, в осях физики. Пара даёт два, одиночная — одно
static func inst(q: Dictionary) -> Array:
	var p := Vector3(q.x, q.y, -q.z) * 0.01
	if q.t in ["wing", "bat", "load"]: return [Vector3(0, p.y, p.z)]
	if int(q.get("mir", 0)) == 1 and absf(p.x) > 0.002:
		return [Vector3(-p.x, p.y, p.z), p]
	return [p]

static func motors(parts: Array) -> int:
	var n := 0
	for q in parts:
		if q.t == "motor": n += inst(q).size()
	return n

static func axis(q: Dictionary) -> Vector3:
	if q.t == "beam": return [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)][int(q.axis)]
	return Vector3(0, 0, 1)

# ------------------------------------------------------------------ расчёт
## Заполняет s всем, что нужно физике и модели. Возвращает массу планёра
static func build(d: Dictionary, s: Dictionary, warn: Array, mpos: Array, spin: Array, m: Dictionary) -> float:
	var parts: Array = d.parts
	var dens: float = m.dens
	var t: float = d.arm * 0.001
	var items: Array = []          # [масса, центр, габарит]
	var solid: Array = []          # отрезки, к которым крепятся остальные детали: [a, b, радиус]
	var boxes: Array = []
	var fus := 0.0
	var wing_m := 0.0
	var low := 1e9
	var big := 0.0
	var front := Vector3.ZERO
	var front_z := 1e9
	var cda := 0.0
	var side_a := 0.0
	var top_a := 0.0
	var frontal := 0.0
	var destab := 0.0
	var main_body := Vector3.ZERO
	var reach := 0.1
	for q in parts:
		if q.t != "body" and q.t != "beam": continue
		var len: float = q.len * 0.01
		var dia: float = q.dia * 0.01
		var ax := axis(q)
		for p: Vector3 in inst(q):
			var mass: float = PI * dia * len * 0.8 * dens * 0.0009 if q.t == "body" else PI * dia * len * dens * minf(0.0012, dia * 0.1)
			if q.t == "body" and int(q.shape) == 3: mass *= 1.25
			fus += mass
			var sz := Vector3.ONE * dia + ax * (len - dia)
			items.append([mass, p, sz])
			boxes.append([sz, p])
			solid.append([p - ax * len * 0.5, p + ax * len * 0.5, dia * 0.5])
			low = minf(low, p.y - sz.y * 0.5)
			reach = maxf(reach, absf(p.z) + sz.z * 0.5)
			side_a += sz.z * sz.y * 0.7
			top_a += sz.x * sz.z * 0.7
			frontal += sz.x * sz.y * (0.78 if q.t == "body" else 1.0)
			if q.t == "body":
				cda += dia * dia * [0.13, 0.12, 0.3, 0.75][int(q.shape)]
				destab += 0.9 * dia * dia * len
				if dia * dia * len > big:
					big = dia * dia * len
					main_body = p
					s.body = clampf(dia, 0.05, 0.6)
				if p.z - len * 0.5 < front_z:
					front_z = p.z - len * 0.5
					front = Vector3(p.x, p.y, front_z)
					s.front_r = dia * 0.5
			else: cda += sz.x * sz.y * 0.6
	s.front = front
	# ---- крылья
	var mainw := {}
	var sw := 0.0
	for q in parts:
		if q.t == "wing":
			var a: float = q.span * q.chord * (1.0 + q.taper) * 0.5e-4
			sw += a
			if mainw.is_empty() or a > mainw.a: mainw = {"q": q, "a": a}
	var el: Array = []
	var ceff: float = sqrt(d.surf / 100.0) * 1.05
	var struts: Array = []
	var warea := 0.0
	s.span = 0.0
	s.mac = 0.2
	s.ar = 5.0
	for q in parts:
		if q.t != "wing": continue
		var g := wing_geo(q)
		var is_main: bool = q == mainw.q
		var ar: float = pow(q.span * 0.01, 2.0) / g.area
		if is_main:
			s.span = q.span * 0.01 + q.x * 0.02
			s.ar = ar
			s.mac = 2.0 / 3.0 * g.cr * (1.0 + q.taper + q.taper * q.taper) / (1.0 + q.taper)
		var skin: float = m.skin + d.thick * 0.02
		var wm: float = g.area * skin * (1.0 + 0.025 * ar)
		wing_m += wm
		var role := int(q.role)
		var a3: float = TAU * ar / (ar + 2.0) * cos(deg_to_rad(q.sweep))
		var dih: float = deg_to_rad(q.dihed)
		var behind: float = 0.0 if is_main else g.root.z - (mainw_root(mainw).z)
		var dw := 0.0
		if not is_main and behind > g.cr * 0.5:
			dw = 0.8 / (1.0 + 3.0 * absf(g.root.y - mainw_root(mainw).y) / maxf(s.mac, 0.05))
		for side: float in [-1.0, 1.0]:
			var a: Vector3 = g.root + Vector3(side * q.x * 0.01, 0, 0)
			var b: Vector3 = a + Vector3(side * g.semi * cos(dih), g.semi * sin(dih), g.semi * tan(deg_to_rad(q.sweep)))
			items.append([wm * 0.5, a.lerp(b, 0.45) + Vector3(0, 0, g.cr * 0.2), Vector3(g.semi, 0.02, g.cr)])
			boxes.append([Vector3(g.semi, 0.03, s.mac if is_main else g.cr * 0.8), a.lerp(b, 0.5) + Vector3(0, 0, g.cr * 0.15)])
			low = minf(low, b.y)
			reach = maxf(reach, b.z)
			solid.append([a + Vector3(0, 0, g.cr * 0.25), b + Vector3(0, 0, g.cr * q.taper * 0.25), maxf(d.thick * 0.003 * g.cr, 0.006)])
			for k in 4:
				var f := (k + 0.5) / 4.0
				var c: float = lerpf(g.cr, g.cr * q.taper, f)
				var a0: float = deg_to_rad(d.camber * 1.05) if role != 1 else 0.0
				if role == 2: a0 = a0 * (0.9 if k < 2 else 0.2) - (deg_to_rad(2.2) if k >= 2 else 0.0)
				a0 += deg_to_rad(q.inc)
				el.append({"p": a.lerp(b, f), "n": Vector3(-side * sin(dih), cos(dih), 0), "s": c * g.semi / 4.0, "a": a3, "a0": a0, "c": c,
					"cd0": 0.009 + 0.0004 * d.thick, "k": 1.0 / (PI * ar * 0.8),
					"ail": -side * ceff if (role == 0 and k >= 2) or (role == 2 and k >= 1) else 0.0,
					"ele": ceff if role == 1 or (role == 2 and k >= 1) else 0.0,
					"rud": -side * ceff * signf(dih) if role == 1 and absf(q.dihed) > 20 else 0.0,
					"dw": dw, "wing": side if is_main else 0.0, "st": deg_to_rad(10.0 + d.thick * 0.3 + (6.0 if ar < 3.0 else 0.0)),
					"cz": c * 0.25, "own": q})
		warea += g.area
	# ---- кили
	for q in parts:
		if q.t != "fin": continue
		var h: float = q.h * 0.01
		var c: float = q.chord * 0.01
		var area: float = h * c * (1.0 + q.taper) * 0.5
		for p: Vector3 in inst(q):
			var mid := p + Vector3(0, h * 0.45, h * 0.45 * tan(deg_to_rad(q.sweep)))
			wing_m += area * 1.4
			items.append([area * 1.4, mid, Vector3(0.01, h, c)])
			boxes.append([Vector3(0.02, h, c * 0.8), mid])
			reach = maxf(reach, mid.z + c * 0.5)
			var asp: float = h * h * 1.5 / area
			el.append({"p": mid - Vector3(0, 0, c * 0.25), "n": Vector3.RIGHT, "s": area, "a": TAU * asp / (asp + 2.0), "a0": 0.0, "c": c, "cd0": 0.012, "k": 0.2,
				"ail": 0.0, "ele": 0.0, "rud": ceff, "dw": 0.0, "wing": 0.0, "st": deg_to_rad(18), "cz": c * 0.25, "own": q})
	# ---- моторы и лучи до ближайшей опоры
	var mk: Array[int] = []
	var arms: Array = []
	var arm_m := 0.0
	var lift: Array[int] = []
	var push: Array[int] = []
	for q in parts:
		if q.t != "motor": continue
		for p: Vector3 in inst(q):
			var i := mpos.size()
			mpos.append(p)
			mk.append(int(q.dir))
			if int(q.dir) == 0: lift.append(i)
			else: push.append(i)
			items.append([m.motor, p, Vector3.ONE * 0.03])
			low = minf(low, p.y - 0.01)
			reach = maxf(reach, absf(p.z))
			var n := near(p, solid)
			if n.gap > 0.004:
				var ln: float = p.distance_to(n.p)
				var am: float = ln * t * t * 3.0 * dens * minf(1.0, 0.0055 / t)
				arm_m += am
				arms.append([n.p, p])
				items.append([am, (n.p + p) * 0.5, Vector3.ONE * ln * 0.6])
	# ---- подкосы: крыло, киль или балка, висящие отдельно от корпуса
	var hard: Array = []
	for q in parts:
		if q.t == "body":
			for p: Vector3 in inst(q): hard.append([p - Vector3(0, 0, q.len * 0.005), p + Vector3(0, 0, q.len * 0.005), q.dia * 0.005])
	for q in parts:
		if not q.t in ["wing", "fin", "beam", "body"]: continue
		var pts: Array = []
		if q.t == "wing":
			var g := wing_geo(q)
			for side: float in [-1.0, 1.0]: pts.append(g.root + Vector3(side * maxf(q.x * 0.01, 0.01), 0, g.cr * 0.25))
		elif q.t == "fin" or q.t == "beam" or not hard[0][0].is_equal_approx(inst(q)[0] - Vector3(0, 0, q.len * 0.005)):
			pts = inst(q)
		for p: Vector3 in pts:
			var pool: Array = hard if q.t != "fin" else solid
			var best := {"gap": 1e9}
			for sg in pool:
				if q.t == "body" and sg[0].distance_to(p - Vector3(0, 0, q.len * 0.005)) < 0.001: continue
				var from := p
				if q.t == "beam":
					var h2: Vector3 = axis(q) * q.len * 0.005
					from = Geometry3D.get_closest_points_between_segments(p - h2, p + h2, sg[0], sg[1])[0]
				var c: Vector3 = Geometry3D.get_closest_point_to_segment(from, sg[0], sg[1])
				var gap: float = c.distance_to(from) - sg[2]
				if gap < best.gap: best = {"gap": gap, "p": c, "from": from}
			if best.gap < 1e8 and best.gap > (0.012 if q.t != "beam" else 0.003):
				var ln: float = best.p.distance_to(best.from)
				var rr := clampf(ln * 0.02, 0.003, 0.014)
				struts.append([best.p, best.from, rr])
				var sm: float = PI * rr * 2.0 * ln * dens * 0.0012
				fus += sm
				items.append([sm, (best.p + best.from) * 0.5, Vector3.ONE * ln * 0.5])
				if low > minf(best.p.y, best.from.y): low = minf(best.p.y, best.from.y)
	fus += arm_m
	# ---- батарея, топливо, груз, электроника
	var pb := main_body
	var pl := main_body
	for q in parts:
		if q.t == "bat": pb = inst(q)[0]
		if q.t == "load": pl = inst(q)[0]
	items.append([m.bat + m.fuel, pb, Vector3(0.05, 0.05, 0.12)])
	items.append([m.elec, main_body, Vector3(0.05, 0.03, 0.05)])
	if m.wh > 0.0:
		items.append([m.wh, pl, Vector3.ONE * 0.1])
		low = minf(low, pl.y - 2.7 * pow(d.wh_m / (1750.0 * PI * 3.4), 1.0 / 3.0))
	# ---- центр масс и инерция
	var tot := 0.0
	var cg := Vector3.ZERO
	for it in items:
		tot += it[0]
		cg += it[1] * it[0]
	cg /= tot
	var I := Vector3.ZERO
	for it in items:
		var r: Vector3 = it[1] - cg
		var z: Vector3 = it[2]
		I += Vector3(r.y * r.y + r.z * r.z, r.x * r.x + r.z * r.z, r.x * r.x + r.y * r.y) * it[0]
		I += Vector3(z.y * z.y + z.z * z.z, z.x * z.x + z.z * z.z, z.x * z.x + z.y * z.y) * it[0] / 12.0
	s.inertia = I
	s.cg = cg
	s.pbat = pb
	s.pload = pl
	for i in mpos.size(): mpos[i] -= cg
	for e in el: e.p -= cg
	for b in boxes: b[1] -= cg
	for a in arms:
		a[0] -= cg
		a[1] -= cg
	for a in struts:
		a[0] -= cg
		a[1] -= cg
	s.arms = arms
	s.struts = struts
	s.boxes = boxes
	s.mk = mk
	s.lift = lift
	s.push = push
	s.el = el
	s.wing_m = wing_m
	s.fus_m = fus
	# ---- кто это такой
	var wings: bool = sw > 0.0
	if lift.size() >= 3 and not push.is_empty() and wings: s.cls = "vtol"
	elif lift.size() >= 3 or push.is_empty() or (not wings and not lift.is_empty()): s.cls = "copter"
	else: s.cls = "plane"
	s.plane = s.cls == "plane"
	spins(mpos, mk, lift, spin)
	s.wash = []
	for i in mpos.size():
		var k := 1.0
		if mk[i] == 0:
			for j in lift:
				if j != i and mpos[j].y > mpos[i].y + 0.01 and Vector2(mpos[j].x - mpos[i].x, mpos[j].z - mpos[i].z).length() < s.D * 0.5: k = 0.82
		s.wash.append(k)
	# ---- винты не должны рубить друг друга и корпус
	s.clash = false
	if s.prop:
		for i in mpos.size():
			for j in i:
				var dv: Vector3 = mpos[i] - mpos[j]
				var ax := dirv(mk[i])
				if mk[i] == mk[j] and absf(dv.dot(ax)) < 0.006 and (dv - ax * dv.dot(ax)).length() < s.D * 1.01: s.clash = true
		if s.clash: warn.append("Винты задевают друг друга! Раздвинь моторы или уменьши винт")
	# ---- аэродинамика
	var R := 0.05
	for i in lift: R = maxf(R, Vector2(mpos[i].x, mpos[i].z).length())
	s.area = Vector3(side_a, top_a + arms.size() * R * t * 3.0, frontal + arms.size() * (R * t + 0.0008))
	s.cd = 0.8
	s.extent = Vector3(maxf(R * 1.15, s.span * 0.5) if s.cls != "copter" else R * 1.2, s.body * 0.6, reach)
	s.damp_r = R * 1.2
	s.strength = 4.5 * m.strength * sqrt(maxf(t, 0.001) / 0.005)
	s.leg = cg.y - low + ((s.body * 0.4 + 0.02) if d.gear == 1 else 0.008)
	s.nose = front.z - cg.z
	s.sw = maxf(sw, 0.0001)
	s.fus_cda = cda + mpos.size() * 0.0006
	s.fus_side = side_a
	s.cd0 = 0.012 + 0.0004 * d.thick + s.fus_cda / s.sw + 0.002
	s.sm = 10.0
	s.lift_a = 1.0
	s.lift_0 = 0.0
	s.glim = 999.0
	s.np = cg.z
	if wings:
		var num := 0.0
		var den := 0.0
		var a3m: float = TAU * s.ar / (s.ar + 2.0)
		for e in el:
			if absf(e.n.y) < 0.4: continue
			var w: float = e.a * e.s * e.n.y * e.n.y * (1.0 - e.dw * 2.0 * a3m / (PI * s.ar))
			num += w * e.p.z
			den += w
			if e.wing != 0.0: s.lift_0 += e.a * e.s * e.a0
		num -= destab
		s.lift_a = den
		s.lift_0 /= den
		s.np = num / den + cg.z
		s.sm = num / den / s.mac * 100.0
		var g := wing_geo(mainw.q)
		s.glim = m.sig * 0.04 * pow(g.cr, 3.0) * pow(d.thick / 100.0, 2.0) / (tot * d.grav * g.semi * 0.5 * 0.42)
		s.slip = mk.has(1)
		# рули: спереди от центра масс работают наоборот
		var pe := 0.0
		var pa := 0.0
		var yaw := 0.0
		for e in el:
			var arm: float = e.p.z + e.cz
			var sg := signf(arm + 0.0001)
			e.ele *= sg
			e.rud *= sg
			pe += absf(e.ele * arm) * e.s * e.a
			pa += absf(e.ail * e.p.x) * e.s * e.a
			yaw += e.a * e.s * e.n.x * e.n.x * e.p.z
		if s.cls != "copter":
			if pe < 0.02 * sw * s.mac: warn.append("Нет руля высоты: поставь крыло с управлением «Высота»")
			if pa < 0.01 * sw * s.span * 0.5: warn.append("Нет элеронов: не сможет крениться")
			if yaw - destab * 0.35 < 0.004 * sw * s.span: warn.append("Мало киля сзади: будет рыскать")
			if s.sm < 3.0: warn.append("Центр масс слишком сзади (%d %%): опрокинется. Нажми «Отцентровать»" % s.sm)
			elif s.sm > 40.0: warn.append("Центр масс слишком спереди (%d %%): клюёт носом. Нажми «Отцентровать»" % s.sm)
	if s.cls == "copter":
		if lift.size() < 3: warn.append("Нужно хотя бы 3 мотора вверх или крыло и мотор вперёд")
		if not push.is_empty(): warn.append("Моторы вперёд без крыла не используются")
	return fus + wing_m

static func dirv(k: int) -> Vector3: return Vector3.UP if k == 0 else Vector3(0, 0, -1)

static func wing_geo(q: Dictionary) -> Dictionary:
	var cr: float = q.chord * 0.01
	var semi: float = q.span * 0.005
	# точка root — четверть хорды; место детали задаётся по середине хорды
	return {"cr": cr, "semi": semi, "root": Vector3(0, q.y, -q.z) * 0.01 - Vector3(0, 0, cr * 0.25), "area": maxf(q.span * q.chord * (1.0 + q.taper) * 0.5e-4, 1e-4)}

static func mainw_root(w: Dictionary) -> Vector3: return wing_geo(w.q).root

static func near(p: Vector3, segs: Array) -> Dictionary:
	var best := {"gap": 1e9, "p": p}
	for sg in segs:
		var c: Vector3 = Geometry3D.get_closest_point_to_segment(p, sg[0], sg[1])
		var gap: float = c.distance_to(p) - sg[2]
		if gap < best.gap: best = {"gap": gap, "p": c}
	return best

## Направления вращения: подбираются так, чтобы моменты винтов гасили друг друга
static func spins(mpos: Array, mk: Array, lift: Array, spin: Array) -> void:
	for i in mpos.size(): spin.append(1.0 if i % 2 == 0 else -1.0)
	var n := lift.size()
	if n < 2 or n > 10: return
	var best := 1e9
	for mask in 1 << (n - 1):
		var a := 0.0
		var x := 0.0
		var z := 0.0
		for j in n:
			var sg := -1.0 if mask >> j & 1 else 1.0
			var p: Vector3 = mpos[lift[j]]
			a += sg
			x += sg * p.x
			z += sg * p.z
		var c := absf(a) + (absf(x) + absf(z)) * 0.6
		# у диагональных соседей разное вращение даёт лучшее рыскание
		if c < best - 1e-6:
			best = c
			for j in n: spin[lift[j]] = -1.0 if mask >> j & 1 else 1.0

## Раскладка «общая тяга + моменты» по подъёмным моторам (наименьшие квадраты с затуханием)
static func mixer(s: Dictionary, yaw: bool) -> Array:
	var out := []
	var R := 0.02
	for i in s.lift: R = maxf(R, Vector2(s.mpos[i].x, s.mpos[i].z).length())
	var rows := []
	for i in s.lift:
		var p: Vector3 = s.mpos[i]
		rows.append([1.0, -p.z / R, p.x / R, -s.spin[i] if yaw else 0.0])
	var M := []
	for a in 4:
		var r := []
		for b in 4:
			var v := 1e-4 if a == b else 0.0
			for q in rows: v += q[a] * q[b]
			r.append(v)
		for b in 4: r.append(1.0 if a == b else 0.0)
		M.append(r)
	if not yaw: M[3][3] = 1.0
	for c in 4: # обращение матрицы 4×4
		var piv := c
		for r in range(c + 1, 4):
			if absf(M[r][c]) > absf(M[piv][c]): piv = r
		var tmp = M[c]
		M[c] = M[piv]
		M[piv] = tmp
		var k: float = M[c][c]
		for j in 8: M[c][j] /= k
		for r in 4:
			if r == c: continue
			var f: float = M[r][c]
			for j in 8: M[r][j] -= f * M[c][j]
	for q in rows: # сила мотора = T*[0] + Mx*[1] + Mz*[2] + My/kq*[3]
		var r := []
		for k in 4:
			var v := 0.0
			for j in 4: v += q[j] * M[j][4 + k]
			r.append(v / R if k == 1 or k == 2 else v)
		out.append(r)
	return out

# ------------------------------------------------------------------ удобства редактора
## Разбирает готовую схему на детали. s — её расчёт
static func from_design(d: Dictionary, s: Dictionary) -> Array:
	var out := []
	var cm := func(v: float) -> float: return snappedf(v * 100.0, 0.5)
	var add_m := func(k: int):
		for p: Vector3 in s.mpos:
			if p.x < -0.002: continue
			out.append(make("motor", {"dir": k, "mir": 1 if p.x > 0.002 else 0, "x": cm.call(p.x), "y": cm.call(p.y), "z": cm.call(-p.z)}))
	if not s.plane:
		var b: float = s.body
		out.append(make("body", {"shape": 3 if d.canopy == 0 else 0, "mir": 0, "len": cm.call(b * 1.5), "dia": maxf(cm.call(b * 0.5), 2.0)}))
		add_m.call(0)
		out.append(make("bat", {"y": cm.call(b * 0.35)}))
		out.append(make("load", {"y": cm.call(-b * 0.25)}))
		return out
	var L: float = d.fus_len
	var r: float = d.fus_d * 0.0005
	var slim: bool = s.lay in ["conv", "vtail", "ttail", "biplane"]
	out.append(make("body", {"shape": 1 if slim else (2 if s.lay == "tandem" else 0), "mir": 0, "len": cm.call(L), "dia": cm.call(r * 2.0), "z": cm.call(-(s.nose + L * 0.5))}))
	var cr: float = d.chord * 0.001
	var wy := r * 0.55 if slim or s.lay == "boom" else 0.0
	if s.lay == "biplane": wy = 0.0
	for w in s.ws:
		var role := 2 if s.lay in ["wing", "delta", "tandem"] else 0
		out.append(make("wing", {"role": role, "y": cm.call(w.y + wy), "z": cm.call(-(w.z - s.zcg + cr * 0.25)), "span": d.span * 100.0, "chord": cr * 100.0,
			"taper": d.taper, "sweep": d.sweep, "dihed": d.dihed, "inc": 1.0 if s.lay == "tandem" and w.z == 0.0 else 0.0}))
	var zt: float = s.zt - s.zcg
	if s.lay == "vtail":
		var pan: float = s.st + s.sv
		var sp := sqrt(pan * 0.5 * 2.5) * 2.0
		out.append(make("wing", {"role": 1, "y": 1.0, "z": cm.call(-(zt + pan / sp * 0.25)), "span": cm.call(sp), "chord": cm.call(pan / sp * 1.2), "taper": 0.65, "sweep": 12.0, "dihed": 40.0, "inc": -1.0}))
	elif s.st > 0.0:
		var sp := sqrt(s.st * 4.0)
		var y := 0.0
		if s.lay == "ttail": y = sqrt(s.sv * 1.5) + r * 0.2
		if s.lay == "boom": sp = maxf(sp, s.bx * 2.0)
		var c: float = s.st / sp
		out.append(make("wing", {"role": 1, "y": cm.call(y), "z": cm.call(-(zt + c * 0.25)), "span": cm.call(sp), "chord": cm.call(c * 1.1), "taper": 0.8, "sweep": 3.0, "dihed": 0.0, "inc": 2.0 if s.lay == "canard" else -1.0}))
	if not s.fins.is_empty():
		var sv: float = s.sv / s.fins.size()
		var h := sqrt(sv * 1.5)
		var q: Array = s.fins[-1]
		out.append(make("fin", {"mir": 1 if s.fins.size() == 2 else 0, "x": cm.call(q[0]), "y": cm.call(d.span * 0.5 * sin(deg_to_rad(d.dihed)) - h * 0.25 if s.lay == "wing" else r * 0.1),
			"z": cm.call(-(q[1] - s.zcg + sv / h * 0.25)), "h": cm.call(h), "chord": cm.call(sv / h * 1.25), "taper": 0.56, "sweep": 20.0}))
	if s.lay == "boom":
		var len: float = zt + sqrt(s.sv / 2.0 / 1.5) * 0.6 + s.zcg + cr * 0.3
		out.append(make("beam", {"mir": 1, "x": cm.call(s.bx), "y": cm.call(wy * 0.4), "len": cm.call(len), "dia": clampf(r * 22.0, 1.0, 4.0), "z": cm.call(-(-s.zcg - cr * 0.3 + len * 0.5))}))
	add_m.call(1 if int(d.eng_pos) in [0, 2] else 2)
	out.append(make("bat", {}))
	out.append(make("load", {"y": cm.call(-r * 0.98), "z": 0.0}))
	return out

## Двигает батарею так, чтобы центр масс встал куда надо. Возвращает текст для игрока
static func balance(d: Dictionary, calc: Callable) -> String:
	var bat := {}
	var reach := 20.0
	for q in d.parts:
		if q.t == "bat": bat = q
		if q.t == "body": reach = maxf(reach, absf(q.z) + q.len * 0.5)
	for k in 8:
		var s: Dictionary = calc.call(d)
		var want: float = s.np - 0.10 * s.mac      # физические координаты, назад +
		if s.cls != "plane":
			want = 0.0
			for i in s.lift: want += (s.mpos[i].z + s.cg.z) / s.lift.size()
		var err: float = want - s.cg.z
		var tol: float = 0.01 * s.mac if s.cls == "plane" else 0.002
		if absf(err) < tol: return "Центр масс на месте"
		var m: float = s.parts["Батарея"] + s.parts.get("Топливо", 0.0)
		var nz := clampf(bat.z - err * s.mass / m * 100.0, -reach, reach)
		if absf(nz - bat.z) < 0.01: return "Батареи не хватает: подвинь крыло или моторы"
		bat.z = nz
	return "Центр масс на месте"

## Гибрид: взлетает как коптер, летит как самолёт
static func hybrid() -> Array:
	return clean([
		make("body", {"shape": 0, "mir": 0, "len": 110.0, "dia": 16.0, "z": 5.0}),
		make("wing", {"role": 0, "span": 220.0, "chord": 28.0, "taper": 0.7, "y": 7.0, "z": 0.0, "dihed": 2.0, "inc": 2.0}),
		make("beam", {"axis": 0, "mir": 1, "x": 42.0, "y": 6.0, "len": 150.0, "dia": 2.4, "z": -20.0}),
		make("motor", {"dir": 0, "mir": 1, "x": 42.0, "y": 8.5, "z": 45.0}),
		make("motor", {"dir": 0, "mir": 1, "x": 42.0, "y": 8.5, "z": -45.0}),
		make("motor", {"dir": 2, "mir": 0, "x": 0.0, "y": 0.0, "z": -52.0}),
		make("wing", {"role": 1, "span": 84.0, "chord": 17.0, "taper": 1.0, "y": 7.0, "z": -88.0, "dihed": 0.0, "inc": -1.0}),
		make("fin", {"mir": 1, "x": 42.0, "y": 6.0, "z": -86.0, "h": 24.0, "chord": 18.0}),
		make("bat", {"z": 20.0}), make("load", {"y": -8.0}),
	])
