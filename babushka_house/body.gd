class_name Body
extends Node3D
# Тело героя: ноги шагают и встают на пол, руки держат фонарь и тянутся к предметам, лёжа — видно себя.
# Внутри модели: y — вверх, лицо смотрит в +z, левая рука в +x, ноль — пол под глазами.

const SIDE := 24            # костей на сторону: ключица, плечо, предплечье x2, кисть, 15 фаланг, бедро, голень, стопа, носок
const MAT := [["body_cloth", "body_cloth_n", 0.95, 0.2, 0.0], ["body_shoe", "", 0.62, 0.35, 0.0], ["body_hand", "body_hand_n", 0.60, 0.32, 1.0]]
# сгиб пальцев (большой, остальные) по фалангам: спокойно, кулак, ладонь прямо
const CURL := {"rest": [[0.15, 0.2, 0.2], [0.30, 0.38, 0.25]], "grip": [[0.45, 0.55, 0.45], [1.05, 1.25, 0.75]], "flat": [[0.0, 0.05, 0.05], [0.06, 0.10, 0.08]], "bar": [[0.35, 0.40, 0.30], [0.80, 1.05, 0.60]]}

var p: Player
var w: World
var sk := Skeleton3D.new()
var par := PackedInt32Array()
var J := PackedVector3Array()       # суставы в покое
var palm := []                      # на руку: [вперёд, ладонь, оси пальцев]
var gp := PackedVector3Array()
var gr: Array[Basis] = []
var mats: Array[ShaderMaterial] = []
var torch_mesh: MeshInstance3D
var hold := false                   # фонарь в правой руке
var hold_k := 0.0
var from := Transform3D()           # откуда берём фонарь
var lens := Vector3.ZERO
var ext := 0.42
var byaw := 0.0
var turning := false
var fear := 0.0                     # дрожь
var press := 0.0                    # большой палец жмёт кнопку фонаря
var guard := 0.0                    # левая рука выставлена вперёд
var grips := [{"k": 0.0, "on": false, "at": Callable(), "kind": "bar"}, {"k": 0.0, "on": false, "at": Callable(), "kind": "bar"}]
var feet := []
var fx: GroundFx                    # следы, брызги, круги на воде
var zone := ""
var t := 0.0
var noise := FastNoiseLite.new()


func setup(pl: Player, wo: World) -> void:
	p = pl
	w = wo
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	noise.frequency = 1.0
	add_child(sk)
	_load()
	torch_mesh = MeshInstance3D.new()
	torch_mesh.mesh = w.torch_prop.mesh
	torch_mesh.top_level = true
	torch_mesh.visible = false
	add_child(torch_mesh)
	for s in 2:
		feet.append({"pos": Vector3.ZERO, "from": Vector3.ZERO, "k": 1.0, "yaw": 0.0, "yaw0": 0.0, "dur": 0.3})
	snap()


func _v3(f: FileAccess, n: int) -> PackedVector3Array:
	var a := f.get_buffer(n * 12).to_float32_array()
	var o := PackedVector3Array()
	o.resize(n)
	for i in n:
		o[i] = Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])
	return o


func _load() -> void:
	var f := FileAccess.open("res://baked/body.bin", FileAccess.READ)
	var nb := f.get_32()
	for i in nb:
		par.append(f.get_buffer(4).decode_s32(0))
		J.append(_v3(f, 1)[0])
		gp.append(Vector3.ZERO)
		gr.append(Basis.IDENTITY)
		sk.add_bone("b%d" % i)
		if par[i] >= 0:
			sk.set_bone_parent(i, par[i])
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, J[i] - (J[par[i]] if par[i] >= 0 else Vector3.ZERO)))
	for s in 2:
		palm.append([_v3(f, 1)[0], _v3(f, 1)[0], _v3(f, 5)])
	sk.reset_bone_poses()
	var skin := sk.create_skin_from_rest_transforms()
	for q in f.get_32():
		var n := f.get_32()
		var k := f.get_32()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _v3(f, n)
		a[Mesh.ARRAY_NORMAL] = _v3(f, n)
		var uv := f.get_buffer(n * 8).to_float32_array()
		var u := PackedVector2Array()
		u.resize(n)
		for i in n:
			u[i] = Vector2(uv[i * 2], uv[i * 2 + 1])
		a[Mesh.ARRAY_TEX_UV] = u
		a[Mesh.ARRAY_BONES] = f.get_buffer(n * 16).to_int32_array()
		a[Mesh.ARRAY_WEIGHTS] = f.get_buffer(n * 16).to_float32_array()
		a[Mesh.ARRAY_INDEX] = f.get_buffer(k * 4).to_int32_array()
		var me := ArrayMesh.new()
		me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var mi := MeshInstance3D.new()
		if q < 3:
			var st := SurfaceTool.new()
			st.create_from(me, 0)
			st.generate_tangents()
			me = st.commit()
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/body.gdshader")
			m.set_shader_parameter("alb", w.tex(MAT[q][0]))
			if MAT[q][1] != "":
				m.set_shader_parameter("nrm", w.tex(MAT[q][1]))
			m.set_shader_parameter("grime_tex", w.tex("grime"))
			m.set_shader_parameter("rough", MAT[q][2])
			m.set_shader_parameter("spec", MAT[q][3])
			m.set_shader_parameter("skin", MAT[q][4])
			me.surface_set_material(0, m)
			mats.append(m)
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY   # голова видна только тенью
		mi.mesh = me
		mi.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 5, 4))
		sk.add_child(mi)
		mi.skin = skin
		mi.skeleton = NodePath("..")


# ---------------- команды сюжета ----------------
# Протянуть руку (0 — левая, 1 — правая) к точке; at — функция, чтобы рука шла за движущейся дверью
func reach(side: int, at: Callable, kind := "bar") -> void:
	grips[side].at = at
	grips[side].kind = kind
	grips[side].on = true

func release(side: int) -> void:
	grips[side].on = false

# Взять фонарь, лежащий в точке x
func take(x: Transform3D) -> void:
	from = x
	hold = true
	hold_k = 0.0

func snap() -> void:
	byaw = p.yaw
	for s in 2:
		feet[s].pos = _rest(s)
		feet[s].k = 1.0
		feet[s].yaw = byaw


# ---------------- расчёт позы ----------------
func _frame(d: Vector3, pole: Vector3) -> Basis:
	var y := d.normalized()
	var x := y.cross(pole)
	x = x.normalized() if x.length() > 1e-5 else y.cross(Vector3(0.31, 0.77, 0.55)).normalized()
	return Basis(x, y, x.cross(y))

func _bone(i: int, r: Basis) -> void:
	gr[i] = r
	gp[i] = gp[par[i]] + gr[par[i]] * (J[i] - J[par[i]])

# Два звена: a → b → конец; pole — куда смотрит локоть или колено
func _limb(a: int, b: int, c: int, to: Vector3, pole: Vector3, pole0: Vector3) -> void:
	var l1 := J[b].distance_to(J[a])
	var l2 := J[c].distance_to(J[b])
	var d := to - gp[a]
	var ln := clampf(d.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.997)
	d = d.normalized()
	var pl := (pole - d * pole.dot(d)).normalized()
	var x := (ln * ln + l1 * l1 - l2 * l2) / (2.0 * ln)
	var mid := gp[a] + d * x + pl * sqrt(maxf(l1 * l1 - x * x, 0.0))
	var end := gp[a] + d * ln
	gr[a] = _frame(mid - gp[a], pl) * _frame(J[b] - J[a], pole0).transposed()
	gp[b] = mid
	gr[b] = _frame(end - mid, pl) * _frame(J[c] - J[b], pole0).transposed()

func _rest(s: int) -> Vector3:      # где стопа стоит в покое
	var side := J[3 + s * SIDE + 22].x
	if p.bed_k > 0.0:      # сидя — ступни на полу у кровати
		var q0 := Vector3(Player.STAND.x + side * 1.15, 0, lerpf(Player.STAND.y - 0.1, -2.70, minf(p.bed_k, 1.0)))
		return Vector3(q0.x, World.F0, q0.z)
	var c := p.head.global_position - p.bend_off
	var q := c + Basis(Vector3.UP, byaw + PI) * Vector3(side, 0, -0.10)
	return Vector3(q.x, _floor(q), q.z)

func _floor(q: Vector3) -> float:
	var y := p.global_position.y
	if not is_inside_tree():
		return y
	var r := PhysicsRayQueryParameters3D.create(Vector3(q.x, y + 0.62, q.z), Vector3(q.x, y - 0.55, q.z))
	r.exclude = [p.get_rid()]
	r.collision_mask = 1
	var h := get_world_3d().direct_space_state.intersect_ray(r)
	if h and h.position.y < y + 0.45:
		return h.position.y - (fx.sink(h.position) if fx else 0.0)      # в лужу и грязь нога уходит
	return y

func _feet(dt: float, vel: Vector3, sp: float) -> void:
	for s in 2:
		var f: Dictionary = feet[s]
		var home := _rest(s)
		if sp > 0.25:
			var u := fposmod((p.bob - PI * (0.5 + s)) / TAU, 1.0)     # 0 — стопа касается земли (в этот миг звучит шаг)
			var goal := home + vel / sp * p.stride * 0.44
			if u > 0.52:
				if f.k >= 1.0:
					f.from = f.pos
					f.yaw0 = f.yaw
					if fx: fx.lift(s, f.pos, sp)
				f.k = minf((u - 0.52) / 0.48, 0.999)
				goal.y = _floor(goal)
				f.pos = (f.from as Vector3).lerp(goal, smoothstep(0.0, 1.0, f.k))
				f.yaw = lerp_angle(f.yaw0, byaw, f.k)
			else:
				if f.k < 1.0 and fx:
					fx.land(s, f.pos, f.yaw, vel)
				f.k = 1.0
				if (f.pos as Vector3).distance_to(home) > 0.75:
					f.pos = home
		else:
			var o: Dictionary = feet[1 - s]
			if f.k >= 1.0 and o.k >= 1.0 and (Vector2(f.pos.x - home.x, f.pos.z - home.z).length() > 0.09 or absf(angle_difference(f.yaw, byaw)) > 0.45):
				f.from = f.pos
				f.yaw0 = f.yaw
				f.k = 0.0
			if f.k < 1.0:
				f.k = minf(f.k + dt / 0.30, 1.0)
				f.pos = (f.from as Vector3).lerp(home, smoothstep(0.0, 1.0, f.k))
				f.yaw = lerp_angle(f.yaw0, byaw, f.k)
				if f.k >= 1.0 and fx:
					fx.land(s, f.pos, f.yaw, Vector3.ZERO)

func _fingers(s: int, a: Array, b: Array, k: float) -> void:
	var h := 3 + s * SIDE + 4
	for i in 5:
		var ax: Vector3 = palm[s][2][i]
		for j in 3:
			var c := lerpf(a[mini(i, 1)][j], b[mini(i, 1)][j], k) * (1.0 + 0.07 * (i - 2) * float(i > 0))
			sk.set_bone_pose_rotation(h + 1 + i * 3 + j, Quaternion(ax, c))

# Кисть: запястье в точке to, пальцы вдоль f, ладонь смотрит в n (всё в осях модели)
func _arm(s: int, to: Vector3, f: Vector3, n: Vector3, pole: Vector3) -> void:
	var b := 3 + s * SIDE
	var d := to - gp[b + 1]
	var full := J[b + 1].distance_to(J[b + 2]) + J[b + 2].distance_to(J[b + 4])
	if d.length() > full * 0.9:       # тянемся плечом
		gp[b + 1] += d.normalized() * minf(d.length() - full * 0.9, 0.07)
	_limb(b + 1, b + 2, b + 4, to, pole, Vector3(0, 0, -1))
	var e := J[b + 4] - J[b + 2]
	gr[b + 4] = _frame(f, n) * _frame(palm[s][0], palm[s][1]).transposed()
	# предплечье скручивается вместе с кистью
	var q := (gr[b + 2].transposed() * gr[b + 4]).get_rotation_quaternion()
	var ax := e.normalized()
	var tw := 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(ax), q.w)
	tw = clampf(wrapf(tw, -PI, PI), -1.7, 1.7)
	gr[b + 3] = gr[b + 2] * Basis(ax, tw * 0.55)
	gr[b + 2] = gr[b + 2] * Basis(ax, tw * 0.15)
	gp[b + 3] = gp[b + 2] + gr[b + 2] * (J[b + 3] - J[b + 2])
	gp[b + 4] = gp[b + 2] + gr[b + 2] * e


func update(dt: float, lk: float) -> void:
	t += dt
	var vel := Vector3(p.velocity.x, 0, p.velocity.z)
	var sp := vel.length()
	var amp := p.amp
	var cam := p.cam.global_transform
	# корпус поворачивается за взглядом с запозданием
	var df := angle_difference(byaw, p.yaw_s)
	if absf(df) > 0.6: turning = true
	if absf(df) < 0.06: turning = false
	if turning or sp > 0.25:
		byaw = lerp_angle(byaw, p.yaw_s, 1.0 - exp(-dt * (8.0 if sp > 0.25 else 5.0)))
	byaw = p.yaw_s - clampf(angle_difference(byaw, p.yaw_s), -0.95, 0.95)
	if p.bed_k > 0.0:
		byaw = PI
	var sk1 := smoothstep(0.0, 1.0, clampf(p.bed_k, 0.0, 1.0)) * (1.0 - lk)
	var bn := p.bend_all * (1.0 - lk)
	var down := maxf(-sin(p.pitch_s), 0.0)
	var eye := p.head.global_position - p.bend_off + p.head.global_basis * p.cam.position
	var bs := Basis(Vector3.UP, byaw + PI)
	var stand := Transform3D(bs, eye - bs * Vector3(0, Player.EYE, 0.07 + 0.15 * down))
	var X := stand
	if lk > 0.0:
		var a := 0.47
		var lb := Basis(Vector3(0, 0, -1), Vector3(-cos(a), sin(a), 0), Vector3(sin(a), cos(a), 0))
		var lie := Transform3D(lb, Player.PILLOW - lb * Vector3(0, Player.EYE, 0.10))
		X = Transform3D(Basis(bs.get_rotation_quaternion().slerp(lb.get_rotation_quaternion(), lk)), stand.origin.lerp(lie.origin, lk))
	global_transform = X
	var inv := X.affine_inverse()
	if lk < 0.05:
		_feet(dt, vel, sp)
	# корпус
	var br := sin(t * 1.5) * 0.012
	gp[0] = J[0] + Vector3(cos(p.bob) * 0.012 * amp, 0, 0)
	gr[0] = Basis(Vector3.UP, sin(p.bob) * 0.10 * amp) * Basis(Vector3.RIGHT, bn * 0.55 - 0.10 * sk1)
	_bone(1, Basis(Vector3.UP, -sin(p.bob) * 0.03 * amp) * Basis(Vector3.RIGHT, 0.03 * amp - br + bn * 0.9))
	_bone(2, Basis(Vector3.UP, -sin(p.bob) * 0.12 * amp) * Basis(Vector3.RIGHT, 0.05 * amp + br + bn * 1.1 + 0.08 * sk1))
	# ноги
	for s in 2:
		var b := 3 + s * SIDE + 20
		var sd := 1.0 - s * 2.0
		gp[b] = gp[0] + gr[0] * (J[b] - J[0])
		var f: Dictionary = feet[s]
		var up := 0.0
		var roll := 0.0
		if f.k < 1.0:
			up = sin(f.k * PI) * (0.055 + 0.075 * clampf(sp, 0.0, 1.0))
			roll = sin(minf(f.k * 1.6, 1.0) * PI) * 0.55 * clampf(sp, 0.2, 1.0) - smoothstep(0.55, 1.0, f.k) * 0.28 * clampf(sp, 0.0, 1.0)
		var fb := Basis(Vector3.UP, f.yaw - byaw) * Basis(Vector3.RIGHT, roll)
		var ank: Vector3 = inv * (f.pos + Vector3(0, J[b + 2].y + up + maxf(roll, 0.0) * 0.06, 0))
		var knee := Vector3(sd * 0.10, 0, 1)
		if lk > 0.0:
			var la := inv * Vector3(0.79, World.F0 + 0.80, Player.PILLOW.z - sd * 0.105)
			ank = ank.lerp(la, lk) + inv.basis * Vector3(0, 0.30 * sin(PI * lk), 0)      # ноги поднимаются над кроватью
			knee = knee.lerp(Vector3(sd * 0.25, 0.4, 1), lk)
			fb = Basis(fb.get_rotation_quaternion().slerp(Quaternion(Vector3.RIGHT, -0.42) * Quaternion(Vector3.UP, sd * 0.35), lk))
		_limb(b, b + 1, b + 2, ank, knee, Vector3(0, 0, 1))
		gr[b + 2] = fb
		gp[b + 2] = gp[b + 1] + gr[b + 1] * (J[b + 2] - J[b + 1])
		_bone(b + 3, fb * Basis(Vector3.RIGHT, -maxf(roll, 0.0) * 0.7))
		if fx:
			var at := X * gp[b + 2] - Vector3(0, J[b + 2].y, 0) + Basis(Vector3.UP, f.yaw + PI).z * 0.05
			for q in 2:
				mats[q].set_shader_parameter("foot_b" if s else "foot_a", Vector4(at.x, at.y, at.z, fx.mud[s]))
				mats[q].set_shader_parameter("foot_w", Vector2(fx.wet[0], fx.wet[1]))
	# руки
	hold_k = move_toward(hold_k, 1.0 if hold else 0.0, dt * 2.2)
	var hk := smoothstep(0.0, 1.0, hold_k) * (1.0 - lk)
	var tr := fear * 0.006
	press = maxf(press - dt * 5.0, 0.0)
	var shake := Vector3(noise.get_noise_2d(t * 9.0, 1.0), noise.get_noise_2d(t * 9.0, 7.0), noise.get_noise_2d(t * 9.0, 13.0)) * tr
	var room := p.ray.get_collision_point().distance_to(cam.origin) if p.ray.is_colliding() else 9.0
	ext = lerpf(ext, clampf(room - 0.24, 0.20, 0.43), 1.0 - exp(-dt * 9.0))
	var tb := p.torch.global_basis
	var zk := lerpf(1.0, tan(deg_to_rad(p.cam.fov) * 0.5) / tan(deg_to_rad(34.0)), 0.75)     # при наезде камеры руки остаются в кадре
	var bar := cam.origin + tb * Vector3(0.150 * zk, -0.190 * zk - (0.43 - ext) * 0.35, -ext) + shake
	for s in 2:
		var b := 3 + s * SIDE
		var sd := 1.0 - s * 2.0
		_bone(b, gr[2])
		_bone(b + 1, gr[2])
		var sw := sin(p.bob + PI * s) * amp
		# рука опущена
		var to := Vector3(sd * 0.265, 0.80 + absf(sw) * 0.02, -0.06 + sw * 0.17)
		var f := Vector3(0, -1, 0.12 + sw * 0.35)
		var n := Vector3(-sd, 0, -0.25)
		var pole := Vector3(sd * 0.35, 0, -1)
		var ca: Array = CURL.rest
		var cb: Array = CURL.rest
		var ck := 0.0
		if p.run_k > 0.0:      # бег: локти согнуты
			to = to.lerp(Vector3(sd * 0.23, 1.10 + sw * 0.05, 0.14 + sw * 0.20), p.run_k)
			f = f.lerp(Vector3(-sd * 0.2, 0.25 + sw * 0.3, 1), p.run_k)
			n = n.lerp(Vector3(-sd, 0, 0), p.run_k)
			cb = CURL.grip
			ck = p.run_k * 0.8
		if sk1 > 0.0:      # сидя — ладони упираются в край кровати
			to = to.lerp(Vector3(sd * 0.29, 0.955 - 0.05 * p.bend_all, 0.10), sk1)
			f = f.lerp(Vector3(sd * 0.25, -0.35, 1), sk1)
			n = n.lerp(Vector3(0, -1, -0.3), sk1)
			cb = CURL.flat
			ck = sk1 * 0.6
		if lk > 0.0:      # лёжа — ладони на животе
			to = to.lerp(Vector3(sd * 0.165, 0.985 + 0.045 * s, 0.125), lk)
			f = f.lerp(Vector3(-sd * 0.78, 0.60, 0.16), lk)
			n = n.lerp(Vector3(-sd * 0.05, 0.1, -1), lk)
			pole = pole.lerp(Vector3(sd, -0.2, -0.35), lk)
			cb = CURL.flat
			ck = lk * 0.7
		if s == 1 and hk > 0.0:      # фонарь в кулаке
			var F0 := Vector3(-0.66, -0.36, -0.66).normalized()     # кулак поперёк корпуса, предплечье справа снизу
			var A0 := (Vector3.FORWARD - F0 * F0.dot(Vector3.FORWARD)).normalized()
			var F := inv.basis * (tb * F0)
			var N := inv.basis * (tb * A0.cross(F0))
			to = to.lerp(inv * bar - F * 0.088 - N * 0.032, hk)
			f = f.lerp(F, hk)
			n = n.lerp(N, hk)
			pole = pole.lerp(Vector3(-0.55, -1, -0.5), hk)
			cb = CURL.grip
			ck = hk
		if s == 0 and guard > 0.0:      # заслоняемся
			var g := smoothstep(0.0, 1.0, guard)
			to = to.lerp(inv * (cam * Vector3(-0.20 * zk, -0.235 * zk, -0.36) + shake * 1.6), g)
			f = f.lerp((inv.basis * (cam.basis * Vector3(0.22, 0.95, -0.22))).normalized(), g)
			n = n.lerp((inv.basis * (cam.basis * Vector3(0.25, 0.15, -1))).normalized(), g)
			pole = pole.lerp(Vector3(0.6, -1, -0.3), g)
			cb = CURL.flat
			ck = g * 0.75
		var q: Dictionary = grips[s]
		q.k = move_toward(q.k, 1.0 if q.on else 0.0, dt * 2.9)
		if q.k > 0.0 and q.at.is_valid():
			var k := smoothstep(0.0, 1.0, q.k)
			var at: Vector3 = inv * (q.at.call() as Vector3)
			var d := (at - gp[b + 1]).normalized()
			var F := d
			var N := Vector3(-sd, 0, 0)
			match q.kind:
				"flat":
					F = Vector3(-sd * 0.15, 1, 0.25)
					N = Vector3(0, 0.1, 1)
				"down":
					F = (d + Vector3(0, -0.25, 0)).normalized()
					N = Vector3(-sd * 0.2, -1, 0)
				"cover":
					F = Vector3(-sd * 0.55, 0.65, 0.55)
					N = Vector3(-sd * 0.2, -0.55, 0.8)
			F = F.normalized()
			N = N.normalized()
			to = to.lerp(at - F * 0.088 - N * 0.03, k)
			f = f.lerp(F, k)
			n = n.lerp(N, k)
			pole = pole.lerp(Vector3(sd * 0.5, -1, -0.2), k)
			if s == 0 or not hold:
				ca = cb if ck > 0.5 else ca
				cb = CURL[{"flat": "flat", "down": "rest", "cover": "grip"}.get(q.kind, "bar")]
				ck = k
		_arm(s, to, f, n, pole)
		if s == 1 and hk > 0.5 and press > 0.0:
			ck -= 0.35 * sin(press * PI)
		_fingers(s, ca, cb, ck)
	# записываем позу
	for i in par.size():
		var g := (i - 3) % SIDE if i >= 3 else -1
		if g >= 5 and g < 20:
			continue      # пальцы уже заданы
		var pr := par[i]
		if pr < 0:
			sk.set_bone_pose_position(i, gp[i])
			sk.set_bone_pose_rotation(i, gr[i].get_rotation_quaternion())
		else:
			var ib := gr[pr].transposed()
			sk.set_bone_pose_position(i, ib * (gp[i] - gp[pr]))
			sk.set_bone_pose_rotation(i, (ib * gr[i]).get_rotation_quaternion())
	# фонарь: в кулаке, при подборе — летит вместе с рукой со стола
	torch_mesh.visible = hold and lk < 0.5
	var fwd := -tb.z
	var tm := Transform3D(Basis(fwd, tb.y, fwd.cross(tb.y)), bar - fwd * 0.01)
	if hold_k < 1.0:
		tm = Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(tm.basis.get_rotation_quaternion(), hk)), from.origin.lerp(tm.origin, hk))
	torch_mesh.global_transform = tm
	lens = bar + fwd * 0.155
	_light()


func _light() -> void:
	var z := zone_at(Vector2(global_position.x, global_position.z))
	for m in mats:
		if z != zone:
			w._apply_vol(m, z)
		m.set_shader_parameter("lens", lens)
		m.set_shader_parameter("spill", 1.0 if p.on else 0.0)
	zone = z


# чей запечённый свет действует в точке
static func zone_at(q: Vector2) -> String:
	var z := "banya" if World.BANYA.grow(1.0).has_point(q) else ("nura" if World.NURA.grow(1.0).has_point(q) else "house")
	var hi := World.hut_in(q, 1.0, true)
	if hi >= 0:
		z = "hut%d" % hi
	return z
