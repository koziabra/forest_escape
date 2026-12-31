extends Node3D
## Собирает 3D-модель аппарата по настройкам: видна каждая деталь

const L := preload("res://scripts/lib.gd")
const P := preload("res://scripts/parts.gd")
const DISC := preload("res://shaders/disc.gdshader")

var rotors: Array[Node3D] = []      # вращающаяся часть
var blades: Array[Node3D] = []
var discs: Array[MeshInstance3D] = []
var arms: Array[Node3D] = []
var surf := {}                      # подвижные рули
var wings := {}
var bombs: Array[Node3D] = []
var leds: Array[StandardMaterial3D] = []
var nozzles: Array[StandardMaterial3D] = []
var cam_pos := Vector3.ZERO
var d: Dictionary
var s: Dictionary
var ang := 0.0
var paint: StandardMaterial3D
var accent: StandardMaterial3D

func build(design: Dictionary, stats: Dictionary) -> void:
	d = design
	s = stats
	paint = _paint(P.COLORS[int(d.c1)])
	accent = _paint(P.COLORS[int(d.c2)])
	if s.plane: _plane()
	else: _copter()
	_motors()

func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = d.metal / 100.0 * 0.85
	m.roughness = 1.0 - d.gloss / 100.0 * 0.85
	return m

func _frame_mat() -> Material:
	match int(d.mat):
		0, 1: return paint
		2: return L.mat("carbon", Color(.75, .85, .5), .5, 0.0, 14.0)
		3: return L.mat("", Color(.72, .74, .77), .32, .95, 1.0)
		4: return L.mat("carbon", Color(.62, .62, .66), .32, .15, 14.0)
		5: return L.mat("", Color(.46, .44, .43), .4, .95, 1.0)
	return L.mat("dirt", Color(1.6, 1.25, .85), .7, 0.0, 4.0)

const DARK := Color(.035, .035, .04)

func _copter() -> void:
	var b: float = s.body
	var t: float = maxf(d.arm * 0.001, 0.002)
	var fm := _frame_mat()
	var al := L.mat("", Color(.75, .1, .06), .3, .9, 1.0)
	var steel := L.mat("", Color(.6, .6, .62), .3, .95, 1.0)
	var blk := L.mat("", DARK, .55, 0.0, 1.0)
	var h := b * 0.34
	# лучи
	for p: Vector3 in s.mpos:
		var a := Node3D.new()
		add_child(a)
		a.rotation.y = atan2(-p.x, -p.z)
		var len := p.length()
		var w := t * 3.0
		if t > 0.009:
			L.add(a, L.cyl(t * 0.9, t * 0.9, len, 16), fm, Vector3(0, 0, -len * 0.5), Vector3(90, 0, 0))
			L.add(a, L.bevel(t * 2.6, t * 2.4, t * 3, t * .3), al, Vector3(0, 0, -b * 0.55))
		else:
			L.add(a, L.bevel(w, t, len, t * 0.25), fm, Vector3(0, 0, -len * 0.5))
			L.add(a, L.bevel(w * .8, t * .5, len * .28, t * .2), L.mat("", Color(.02, .05, .03), .4, .1, 1.0), Vector3(0, t * .7, -len * 0.62)) # ESC
		for q in 3: # провода мотора
			L.add(a, L.cyl(t * .16, t * .16, len * 0.5, 6), L.mat("", [Color(.6, .04, .03), DARK, Color(.6, .5, .05)][q], .5, 0, 1), Vector3((q - 1) * t * .5, t * (.65 if t < .009 else 1.0), -len * 0.68), Vector3(90, 0, 0))
		L.add(a, L.cyl(s.D * 0.07 if s.prop else 0.03, s.D * 0.06 if s.prop else 0.03, t, 20), fm, Vector3(0, 0, -len))
		if d.gear == 0 or b < .12:
			L.add(a, L.cyl(t * .8, t * .5, b * .12, 10), blk, Vector3(0, -b * .06 - t * .5, -len))
		_led(a, Vector3(0, -t * .8, -len * 0.9), t * 0.7, p.z > 0)
		arms.append(a)
	# пластины, стойки, стек электроники
	var pt := clampf(t * .5, .0015, .004)
	L.add(self, L.bevel(b * .62, pt, b * 1.45, pt * .3), fm, Vector3(0, t * .6, 0))
	L.add(self, L.bevel(b * .62, pt, b * 1.45, pt * .3), fm, Vector3(0, -t * .6, 0))
	L.add(self, L.bevel(b * .5, pt, b * 1.5, pt * .3), fm, Vector3(0, h, 0))
	for x: float in [-1, 1]:
		for z: float in [-.66, -.22, .3, .66]:
			L.add(self, L.cyl(b * .028, b * .028, h - t * .6, 10), al if z < 0 else accent, Vector3(x * b * .21, (h + t * .6) * .5, z * b))
			L.add(self, L.cyl(b * .036, b * .036, b * .02, 8), steel, Vector3(x * b * .21, h + pt, z * b))
	for i in 3:
		L.add(self, L.bevel(b * .34, b * .018, b * .34, .0005), L.mat("", [Color(.02, .06, .035), Color(.02, .02, .025), Color(.03, .03, .09)][i], .35, .1, 1), Vector3(0, t * .6 + b * (.07 + i * .075), 0))
		for k in 5:
			L.add(self, L.box(b * .06, b * .02, b * .05), blk, Vector3(b * (.05 * k - .1), t * .6 + b * (.088 + i * .075), b * (.1 if k % 2 else -.08)))
	# батарея с ремнями
	var bm: float = s.parts["Батарея"]
	var vol := pow(bm / 2100.0 / 1.9, 1.0 / 3.0)
	var bs := Vector3(vol * 1.0, vol * .95, vol * 2.0)
	var by := h + pt * .5 + bs.y * .5 + .001
	if int(d.canopy) > 0: by = h * .55
	var bat := L.add(self, L.bevel(bs.x, bs.y, bs.z, bs.y * .09), L.mat("", Color(.05, .05, .06), .45, .1, 1), Vector3(0, by, 0))
	L.add(bat, L.bevel(bs.x * 1.004, bs.y * .7, bs.z * .6, .0002), accent)
	for z: float in [-.3, .3]:
		L.add(bat, L.bevel(bs.x * 1.03, bs.y * 1.03, bs.x * .28, .0005), L.mat("", Color(.03, .03, .03), .95, 0, 1), Vector3(0, 0, z * bs.z))
	for q in 2:
		L.add(bat, L.cyl(b * .022, b * .022, b * .4, 8), L.mat("", [Color(.65, .03, .02), DARK][q], .5, 0, 1), Vector3(b * (.05 - q * .1), -bs.y * .1, bs.z * .5 + b * .08), Vector3(65, 0, 0))
	var top := by + bs.y * .5
	if int(d.canopy) == 0: top = h
	else:
		var r := maxf(b * .55, bs.x * .75)
		var hh := maxf(h * 1.25, top + b * .08)
		var m := paint
		var pts := []
		for i in 13:
			var u := i / 12.0
			pts.append([lerpf(-1.05, .95, u) * maxf(b, bs.z * .62), maxf(r * pow(sin(PI * clampf(u * .93 + .035, 0, 1)), .55), .001)])
		var c := L.add(self, L.lathe(pts, 32, hh / r * .9), m, Vector3(0, b * .06, 0))
		L.add(c, L.tor(r * 1.0, r * 1.03), accent, Vector3(0, 0, 0), Vector3(90, 0, 0)).scale = Vector3(1, 1, hh / r * .9)
		if d.canopy == 2:
			for x: float in [-1, 1]:
				L.add(self, L.bevel(b * .05, hh * .8, b * 1.5, b * .02), L.mat("metal", P.COLORS[int(d.c1)] * .7, .6, .5, 3), Vector3(x * r * 1.02, b * .06, 0), Vector3(0, 0, x * 14))
		top = hh
	# антенна, приёмник
	for x: float in [-1, 1]:
		L.add(self, L.cyl(b * .012, b * .014, b * .7, 8), blk, Vector3(x * b * .17, h + b * .26, b * .82), Vector3(28, 0, -x * 28))
		L.add(self, L.cyl(b * .035, b * .035, b * .1, 12), accent, Vector3(x * b * .17 + x * b * .19, h + b * .52, b * .82 + b * .15), Vector3(28, 0, -x * 28))
	_camera_node(Vector3(0, h * .52, -b * .74), b * .3)
	# шасси
	if d.gear == 1:
		var gh := b * .75
		for x: float in [-1, 1]:
			for z: float in [-.45, .45]:
				L.add(self, L.cyl(b * .022, b * .022, gh, 10), fm, Vector3(x * b * .42, -gh * .5, z * b), Vector3(0, 0, x * 14))
			L.add(self, L.cyl(b * .03, b * .03, b * 1.5, 12), blk, Vector3(x * b * .51, -gh, 0), Vector3(90, 0, 0))
	if int(d.eng) >= 2: _tank(Vector3(0, -b * .12, b * .3), b)
	_payload(Vector3(0, -t * .6 - .002, 0))

func _tank(p: Vector3, b: float) -> void:
	var r := pow(d.fuel * .001 / PI / 3.0, 1.0 / 3.0)
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = r * 4.0
	L.add(self, c, L.mat("", Color(.85, .82, .7), .35, 0, 1), p, Vector3(90, 0, 0))
	L.add(self, L.cyl(r * .3, r * .3, r * .3, 12), accent, p + Vector3(0, r, 0))

func _camera_node(p: Vector3, z: float) -> void:
	z = clampf(z, .015, .09)
	cam_pos = p + Vector3(0, 0, -z * .7)
	var c := Node3D.new()
	add_child(c)
	c.position = p
	c.rotation_degrees.x = d.camt
	L.add(c, L.bevel(z, z, z * .8, z * .1), L.mat("", DARK, .4, .2, 1))
	L.add(c, L.cyl(z * .38, z * .42, z * .5, 24), L.mat("", Color(.09, .09, .1), .3, .7, 1), Vector3(0, 0, -z * .55), Vector3(-90, 0, 0))
	var sp := SphereMesh.new()
	sp.radius = z * .33
	sp.height = z * .5
	L.add(c, sp, L.mat("", Color(.02, .015, .06), .04, .6, 1), Vector3(0, 0, -z * .72))
	if d.cam == 2:
		for i in 6:
			var a := TAU * i / 6
			L.add(c, L.cyl(z * .05, z * .05, z * .1, 8), L.glow(Color(.5, .02, .05), 1.5), Vector3(cos(a), sin(a), 0) * z * .42 + Vector3(0, 0, -z * .42), Vector3(90, 0, 0))

func _led(n: Node3D, p: Vector3, r: float, back: bool) -> void:
	if d.led == 0: return
	var col: Color = P.COLORS[int(d.c4)] if not back else Color(1, .06, .03)
	var m := L.glow(col, 6.0)
	leds.append(m)
	var sp := SphereMesh.new()
	sp.radius = r
	sp.height = r * 2
	sp.radial_segments = 10
	sp.rings = 5
	L.add(n, sp, m, p)

## Боевая часть / груз
func warhead_mesh() -> Node3D:
	var n := Node3D.new()
	var r: float = pow(d.wh_m / (1750.0 * PI * 3.4), 1.0 / 3.0)
	var body := L.mat("", Color(.17, .21, .13), .5, .3, 1)
	var st := L.mat("", Color(.35, .35, .36), .35, .9, 1)
	var band: Color = [Color.WHITE, Color(.1, .4, .9), Color(.8, .65, .05), Color(.8, .1, .05), Color(.05, .05, .05), Color(.85, .35, .05), Color(.75, .05, .05), Color(.8, .2, .8)][int(d.wh)]
	var bm := L.mat("", band, .5, .1, 1)
	match int(d.wh):
		4:
			L.add(n, L.lathe([[-r * 3.4, r * .12], [-r * 3.0, r * .16], [-r * 2.0, r * .3], [-r * 1.2, r], [r * 1.0, r], [r * 1.8, r * .5], [r * 2.4, r * .35]]), body)
		3:
			L.add(n, L.lathe([[-r * 2.1, r * .3], [-r * 1.9, r * .9], [-r * 1.7, r * 1.05], [r * 1.6, r * 1.05], [r * 1.9, r * .7]]), body)
			for i in 6:
				L.add(n, L.tor(r * .98, r * 1.1), st, Vector3(0, 0, r * (-1.4 + i * .55)), Vector3(90, 0, 0))
		5:
			L.add(n, L.lathe([[-r * 2.3, r * .5], [-r * 2.0, r * 1.05], [r * 1.9, r * 1.05], [r * 2.2, r * .5]]), L.mat("", Color(.55, .56, .55), .4, .6, 1))
		_:
			var pts := []
			for i in 11:
				var u := i / 10.0
				pts.append([lerpf(-2.7, 2.2, u) * r, maxf(r * pow(clampf(u * 2.6, 0, 1), .55) * (1.0 - .5 * smoothstep(.7, 1.0, u)), r * .08)])
			L.add(n, L.lathe(pts), body if d.wh != 1 else L.mat("", Color(.1, .3, .75), .5, .1, 1))
	L.add(n, L.cyl(r * 1.07, r * 1.07, r * .3, 24), bm, Vector3(0, 0, -r * .3), Vector3(90, 0, 0))
	if d.deliv == 1:
		for i in 4:
			var f := Node3D.new()
			n.add_child(f)
			f.rotation.z = TAU * i / 4 + PI / 4
			L.add(f, L.box(r * .08, r * 1.0, r * 1.3), st, Vector3(0, r * .9, r * 2.4))
		L.add(n, L.tor(r * 1.25, r * 1.36), st, Vector3(0, 0, r * 2.6), Vector3(90, 0, 0))
	return n

func _payload(p: Vector3) -> void:
	var c := int(s.whn)
	var r: float = pow(d.wh_m / (1750.0 * PI * 3.4), 1.0 / 3.0)
	for i in c:
		var n := warhead_mesh()
		add_child(n)
		var col := i % 2 if c > 1 else 0
		var x := (col * 2 - 1) * r * 1.4 if c > 1 else 0.0
		if d.deliv == 1 and c > 1:
			var per := mini(c, 4)
			x = (i % per - (per - 1) * .5) * r * 2.9
			n.position = p + Vector3(x, -r * 1.5, (i / per) * r * 5.4 - (r * 2.7 if c > 4 else 0.0))
			if s.plane: n.position.y += absf(x) * sin(deg_to_rad(d.dihed)) - r * .2
		else:
			n.position = p + Vector3(x, -r * 1.12, 0)
		L.add(n, L.box(r * .3, r * .5, r * 1.2), L.mat("", DARK, .5, .3, 1), Vector3(0, r * 1.15, 0))
		bombs.append(n)

func _motors() -> void:
	var mir := P.COLORS[int(d.c3)] as Color
	var pm: Material
	match int(d.pm):
		2: pm = L.mat("carbon", Color(.55, .55, .58), .35, .1, 20)
		3: pm = L.mat("dirt", Color(1.7, 1.2, .7), .4, 0, 6)
		_:
			pm = L.mat("", mir, .22, 0, 1).duplicate()
	for i in int(s.n):
		var h := Node3D.new()
		add_child(h)
		h.position = s.mpos[i]
		if s.plane: # ось мотора вперёд
			h.rotation_degrees.x = -90.0
		elif d.tilt > 0: h.rotation_degrees.x = -d.tilt
		var rot := Node3D.new()
		var top := 0.0
		if d.eng <= 1:
			var r: float = d.st_d * .00062
			var mh: float = d.st_h * .0016 + r * .3
			var base: float = maxf(d.arm * .0006, .002) if not s.plane else 0.0
			var dark := L.mat("", Color(.05, .05, .055), .28, .9, 1)
			L.add(h, L.cyl(r * .85, r * .9, mh * .18, 24), dark, Vector3(0, base + mh * .09, 0))
			L.add(h, L.cyl(r * .78, r * .78, mh * .5, 24), L.mat("", Color(.72, .33, .12), .3, .95, 1), Vector3(0, base + mh * .4, 0)) # медь
			rot.position.y = base
			L.add(rot, L.cyl(r, r, mh * .55, 28), dark, Vector3(0, mh * .62, 0))
			L.add(rot, L.tor(r * .93, r * 1.02), accent, Vector3(0, mh * .88, 0))
			L.add(rot, L.cyl(r * .5, r * .95, mh * .16, 28), accent, Vector3(0, mh * .97, 0))
			for k in 6:
				var a := TAU * k / 6
				L.add(rot, L.box(r * .16, mh * .05, r * .5), dark, Vector3(cos(a) * r * .65, mh * .99, sin(a) * r * .65), Vector3(0, -rad_to_deg(a) + 90, 0))
			top = mh * 1.08
			L.add(rot, L.cyl(r * .14, r * .14, mh * .7, 10), L.mat("", Color(.7, .7, .72), .25, 1, 1), Vector3(0, mh * 1.25, 0))
			L.add(rot, L.cyl(r * .2, r * .26, mh * .2, 6), accent, Vector3(0, top + r * .5, 0))
		elif d.eng == 2:
			var r := pow(d.cc, 1.0 / 3.0) * .0115
			var al := L.mat("", Color(.55, .56, .58), .4, .9, 1)
			L.add(h, L.bevel(r * 1.6, r * 2.0, r * 1.6, r * .2), al, Vector3(0, -r * .2, 0))
			for q: float in [-1, 1]:
				for k in 7:
					L.add(h, L.bevel(r * .12, r * 1.5, r * 1.5, r * .04), al, Vector3(q * r * (.95 + k * .22), -r * .2, 0))
				L.add(h, L.cyl(r * .1, r * .14, r * .5, 8), L.mat("", Color(.85, .85, .8), .3, 0, 1), Vector3(q * r * 2.6, -r * .2, 0), Vector3(0, 0, 90))
			L.add(h, L.cyl(r * .35, r * .35, r * 2.6, 14), L.mat("metal", Color(.5, .4, .35), .5, .8, 5), Vector3(0, -r * .3, r * 1.3), Vector3(0, 0, 90))
			rot.position.y = r * .8
			L.add(rot, L.cyl(r * .35, r * .5, r * .7, 20), al, Vector3(0, r * .3, 0))
			top = r * .6
		else:
			var r := pow(d.jet, 1.0 / 3.0) * .0092
			var m := L.mat("", Color(.62, .62, .64), .3, .95, 1)
			var body := L.add(h, L.lathe([[-r * 2.0, r * .5], [-r * 1.9, r * .62], [-r * .8, r], [r * 1.2, r], [r * 1.6, r * .82], [r * 1.9, r * .86]]), m, Vector3.ZERO, Vector3(90, 0, 0))
			L.add(body, L.tor(r * .95, r * 1.08), accent, Vector3(0, 0, r * .4), Vector3(90, 0, 0))
			var g := L.glow(Color(1, .35, .1), 0.0)
			nozzles.append(g)
			L.add(h, L.cyl(r * .5, r * .5, r * .05, 24), g, Vector3(0, -r * 2.02, 0))
			for k in 11: # лопатки турбины
				var a := TAU * k / 11
				L.add(rot, L.box(r * .6, r * .03, r * .2), L.mat("", Color(.2, .2, .22), .3, .9, 1), Vector3(cos(a) * r * .38, 0, sin(a) * r * .38), Vector3(35, -rad_to_deg(a), 0))
			rot.position.y = r * 1.75
		h.add_child(rot)
		rotors.append(rot)
		if s.prop:
			var R: float = s.D * .5
			var bl := Node3D.new()
			rot.add_child(bl)
			bl.position.y = top + R * .03
			var dir: float = s.spin[i]
			var mesh := L.blade(R, d.pp * .0254, int(d.pb))
			for k in int(d.pb):
				var q := L.add(bl, mesh, pm, Vector3.ZERO, Vector3(0, 360.0 * k / d.pb, 0))
				if dir < 0:
					q.scale = Vector3(1, 1, -1)
					(q.material_override as Material)
			L.add(bl, L.cyl(R * .075, R * .085, R * .07, 20), pm)
			if s.plane:
				L.add(bl, L.lathe([[-R * .3, .0008], [-R * .24, R * .045], [-R * .12, R * .09], [0, R * .11]]), accent, Vector3.ZERO, Vector3(90, 0, 0)).visible = d.eng_pos != 1
			blades.append(bl)
			var dm := ShaderMaterial.new()
			dm.shader = DISC
			dm.set_shader_parameter("col", mir if d.pm < 2 else (Color(.1, .1, .1) if d.pm == 2 else Color(.5, .3, .15)))
			dm.set_shader_parameter("blades", float(d.pb))
			dm.set_shader_parameter("dir", dir)
			var pl := PlaneMesh.new()
			pl.size = Vector2(R, R) * 2.0
			var di := L.add(rot.get_parent(), pl, dm, Vector3(0, rot.position.y + bl.position.y + R * .02, 0))
			di.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			di.visible = false
			discs.append(di)
			if d.duct == 1:
				var y := rot.position.y + bl.position.y
				var ring := []
				for k in 41:
					var a := TAU * k / 40
					var rr := PackedVector3Array()
					for q in [[1.03, -.13], [1.03, .1], [1.06, .15], [1.1, .12], [1.08, -.13]]:
						rr.append(Vector3(cos(a) * R * q[0], y + R * q[1], sin(a) * R * q[0]))
					ring.append(rr)
				L.add(h, L.loft(ring, true, false), paint)
				for k in 3:
					var a := TAU * k / 3 + .5
					L.add(h, L.box(R * 1.04, R * .02, R * .06), paint, Vector3(cos(a), 0, sin(a)) * R * .52 + Vector3(0, y - R * .12, 0), Vector3(0, -rad_to_deg(a), 0))

func _plane() -> void:
	var tail := int(d.frame) == 3
	var fd: float = s.body
	var Lf: float = d.fus_len
	var zn: float = s.nose
	var cr: float = d.chord * .001
	var ct: float = cr * d.taper
	var semi: float = d.span * .5
	var zc: float = -s.zcg
	var skin: Material = [paint, paint, paint, L.mat("carbon", Color(.62, .62, .66), .3, .15, 6)][int(d.skin)]
	var r := fd * .5
	var pts := []
	if tail:
		for q in [[0.0, .08], [.01, .32], [.04, .6], [.1, .86], [.2, 1.0], [.42, 1.0], [.55, .86], [.7, .55], [.85, .36], [1.0, .24]]:
			pts.append([zn + q[0] * Lf, r * q[1]])
	else:
		for q in [[0.0, .05], [.015, .3], [.05, .56], [.12, .82], [.25, 1.0], [.6, 1.0], [.85, .88], [1.0, .72]]:
			pts.append([zn + q[0] * Lf, r * q[1]])
	L.add(self, L.lathe(pts, 32), paint)
	for z: float in [.18, .3]:
		L.add(self, L.cyl(r * 1.012, r * 1.012, Lf * .012, 32), accent, Vector3(0, 0, zn + Lf * (z if tail else z + .12)), Vector3(90, 0, 0))
	# люк и антенна
	L.add(self, L.bevel(r * 1.0, r * .12, Lf * .16, r * .04), accent, Vector3(0, r * .96, zn + Lf * .32))
	L.add(self, L.cyl(r * .03, r * .05, r * 1.4, 8), L.mat("", DARK, .5, 0, 1), Vector3(0, r * 1.4, zn + Lf * .46), Vector3(18, 0, 0))
	var th: float = d.thick / 100.0
	var cam: float = d.camber / 100.0
	var ch: float = 1.0 - d.surf / 100.0
	var wy := r * .55 if tail else 0.0
	var tip := Vector3(semi, semi * sin(deg_to_rad(d.dihed)) + wy, semi * tan(deg_to_rad(d.sweep)) + zc)
	for side: float in [-1.0, 1.0]:
		var w := Node3D.new()
		add_child(w)
		wings[side] = w
		var a := Vector3(0, wy, zc)
		var b := Vector3(tip.x * side, tip.y, tip.z)
		var m1 := a.lerp(b, .3)
		var c1 := lerpf(cr, ct, .3)
		var m2 := a.lerp(b, .96)
		var c2 := lerpf(cr, ct, .96)
		L.add(w, L.wing(a, cr, m1, c1, th, cam), skin)
		L.add(w, L.wing(m1, c1, m2, c2, th, cam, 0.0, ch), skin)
		L.add(w, L.wing(m2, c2, b, ct, th, cam), accent)
		# элерон на петле
		var hp := m1 + Vector3(0, 4 * cam * ch * (1 - ch) * c1, (ch - .25) * c1)
		var hq := m2 + Vector3(0, 4 * cam * ch * (1 - ch) * c2, (ch - .25) * c2)
		var pv := Node3D.new()
		w.add_child(pv)
		pv.position = hp
		var ax := (hq - hp).normalized() * side
		pv.basis = Basis(ax, Vector3.UP.cross(ax).cross(ax) * -1.0, ax.cross(Vector3.UP)).orthonormalized()
		var hinge := Node3D.new()
		pv.add_child(hinge)
		var fl := L.add(hinge, L.wing(m1, c1, m2, c2, th, cam, ch + .01, 1.0), accent if not tail else skin)
		fl.transform = pv.transform.affine_inverse()
		surf["a%d" % side] = hinge
		_led(w, b + Vector3(side * .004, 0, 0), clampf(cr * .025, .004, .02), side < 0)
		var svh: float = s.sw * d.fin_s / 100.0
		if not tail:
			var hf := sqrt(svh * .5 * 1.5) * 1.3
			var cf := svh * .5 / hf * 1.4
			L.add(w, L.wing(b + Vector3(0, -hf * .3, ct * .1), cf * 1.1, b + Vector3(side * .02, hf * .75, ct * .1 + cf * .5), cf * .6, .08, 0.0, 0, 1, Vector3.RIGHT), accent)
		elif absf(d.sweep) < 60:
			L.add(w, L.wing(b, ct, b + Vector3(side * ct * .1, ct * .35, ct * .25), ct * .5, .09, 0, 0, 1, Vector3.LEFT * side), accent)
	if tail:
		var st: float = s.sw * d.tail_s / 100.0
		var sp := sqrt(st * 4.0)
		var c := st / sp
		var zt: float = s.zt + zc
		for side: float in [-1.0, 1.0]:
			L.add(self, L.wing(Vector3(0, 0, zt), c * 1.15, Vector3(side * sp * .5, 0, zt + c * .15), c * .85, .09, 0, 0, .65), skin)
			var hg := Node3D.new()
			add_child(hg)
			hg.position = Vector3(0, 0, zt + .42 * c)
			var e := L.add(hg, L.wing(Vector3(0, 0, zt), c * 1.15, Vector3(side * sp * .5, 0, zt + c * .15), c * .85, .09, 0, .67, 1), accent)
			e.position = -hg.position
			surf["e%d" % side] = hg
		var sv: float = s.sw * d.fin_s / 100.0
		var hf := sqrt(sv * 1.5)
		var cf := sv / hf
		var f0 := Vector3(0, r * .1, zt)
		var f1 := Vector3(0, hf + r * .2, zt + cf * .35)
		L.add(self, L.wing(f0, cf * 1.25, f1, cf * .7, .09, 0, 0, .65, Vector3.RIGHT), skin)
		var rh := Node3D.new()
		add_child(rh)
		rh.position = Vector3(0, 0, zt + .5 * cf)
		var ru := L.add(rh, L.wing(f0, cf * 1.25, f1, cf * .7, .09, 0, .67, 1, Vector3.RIGHT), accent)
		ru.position = -rh.position
		surf["r"] = rh
	if d.eng_pos == 2 and s.n > 1:
		for p: Vector3 in s.mpos:
			L.add(self, L.lathe([[-.02, r * .3], [cr * .1, r * .42], [cr * .5, r * .34], [cr * .8, r * .05]]), paint, p)
	elif s.n > 1:
		for p: Vector3 in s.mpos:
			L.add(self, L.box(absf(p.x) + .01, .012, .03), L.mat("", DARK, .5, .5, 1), Vector3(p.x * .5, 0, p.z + (.04 if d.eng_pos == 0 else -.04)))
	_camera_node(Vector3(0, -r * .5, zn + Lf * (.1 if d.eng_pos != 0 else .16)) + Vector3(0, -r * .5, 0), r * .5)
	if d.eng_pos != 0: cam_pos = Vector3(0, r * .1, zn - .03)
	else: cam_pos = Vector3(0, -r * 1.35, zn + Lf * .1)
	if d.deliv == 1: _payload(Vector3(0, -r * .98 if s.whn == 1 else minf(-cr * th * .5 + wy, -r * .2), zc + cr * .2))

## Анимация по состоянию физики
func animate(dt: float, w: PackedFloat64Array, alive: Array, ail: float, ele: float, rud: float, time: float) -> void:
	for i in rotors.size():
		var om: float = w[i]
		if s.prop:
			var vis_blur: bool = om > 90.0 and alive[i]
			discs[i].visible = vis_blur
			blades[i].visible = not vis_blur and (alive[i] or om > 0.0)
			(discs[i].material_override as ShaderMaterial).set_shader_parameter("k", clampf(om / 500.0, .2, 1.0))
			(discs[i].material_override as ShaderMaterial).set_shader_parameter("ph", fmod(time * (om * .013 + 3.0), TAU))
			rotors[i].rotation.y = fmod(rotors[i].rotation.y + s.spin[i] * minf(om, 38.0) * dt, TAU)
		else:
			rotors[i].rotation.y += 30.0 * dt
			nozzles[i].emission_energy_multiplier = om * 5.0
	var df: float = deg_to_rad(d.defl) if s.plane else 0.0
	if surf.has("a1"):
		var e := 0.0 if d.frame == 3 else ele
		surf["a1"].rotation.x = (ail + e) * -df
		surf["a-1"].rotation.x = (-ail + e) * -df
	if surf.has("e1"):
		surf["e1"].rotation.x = -ele * df
		surf["e-1"].rotation.x = -ele * df
		surf["r"].rotation.y = rud * df
	if d.led == 2:
		var on := fmod(time, 1.0) < .12 or (fmod(time, 1.0) > .24 and fmod(time, 1.0) < .36)
		for m in leds: m.emission_energy_multiplier = 9.0 if on else .3
