class_name Huts
extends RefCounted
# Обстановка четырёх пустых домов. Координаты — от центра дома, крыльцо смотрит в сторону +z.
# У каждого дома своя история: записки лежат на видном месте, остальное — в деталях.

var v: Village
var w: World

# буквы из прямых черт: точки на сетке 0…1
const ABC := {
	"Н": [[0, 0, 0, 1], [1, 0, 1, 1], [0, 0.5, 1, 0.5]], "Е": [[0, 0, 0, 1], [0, 1, 1, 1], [0, 0.5, 0.8, 0.5], [0, 0, 1, 0]],
	"О": [[0.1, 0, 0, 0.9], [0, 0.9, 0.9, 1], [0.9, 1, 1, 0.1], [1, 0.1, 0.1, 0]], "Т": [[0.5, 0, 0.5, 1], [0, 1, 1, 1]],
	"К": [[0, 0, 0, 1], [0, 0.45, 0.9, 1], [0.15, 0.55, 1, 0]], "Р": [[0, 0, 0, 1], [0, 1, 0.9, 0.9], [0.9, 0.9, 0.9, 0.5], [0.9, 0.5, 0, 0.42]],
	"Ы": [[0, 0, 0, 1], [0, 0.5, 0.6, 0.45], [0.6, 0.45, 0.6, 0.05], [0.6, 0.05, 0, 0], [1, 0, 1, 1]],
	"В": [[0, 0, 0, 1], [0, 1, 0.8, 0.85], [0.8, 0.85, 0.7, 0.55], [0.7, 0.55, 0, 0.5], [0.7, 0.5, 1, 0.25], [1, 0.25, 0.8, 0], [0.8, 0, 0, 0]],
	"А": [[0, 0, 0.5, 1], [0.5, 1, 1, 0], [0.2, 0.4, 0.8, 0.4]], "Й": [[0, 0, 0, 1], [0, 0, 1, 1], [1, 0, 1, 1], [0.3, 1.25, 0.7, 1.2]],
}
const NOTES := [
	"Заколотил все окна. Снаружи плачет жена, просится домой.\n\nКатя моя… Я же сам тебя хоронил.\n\nТретья ночь без сна. Только бы не открыть.",
	"Дети приехали! Все четверо, как раньше. Постучали ночью — я и открыла.\n\nСидят за столом. Молчат. Не едят ничего.\nИ всё просят задуть свечу.\n\nСейчас задую.",
	"Оно ходит по стенам. Я слышу его шаги над головой.\n\nПока сижу и не шевелюсь — оно меня не видит.\n\nСпички кончились.",
	"Прости меня, Степан.\n\nКогда я поняла, кто сидит в вашем доме и говорит твоим голосом, я подпёрла дверь и подожгла.\n\nОно вышло из огня. И постучалось ко мне.\n\n— Вера, соседка",
]


func _init(vi: Village) -> void:
	v = vi
	w = vi.w


func room(i: int, b: MeshBuilder, hx: float, hz: float, y: float) -> void:
	match i:
		0: _boarded(b, hx, hz, y)
		1: _shutters(b, hx, hz, y)
		2: _empty(b, hx, hz, y)


# ---------------- общие предметы ----------------
# печь: топка смотрит в сторону bs.x
func _stove(b: MeshBuilder, s: Vector3, a: float, c := Color.WHITE) -> void:
	var bs := Basis(Vector3.UP, a)
	var bx := func(m: String, p: Vector3, sz: Vector3, k: Color, uv := "wall"):
		b.box(m, s + bs * p, sz, {"basis": bs, "uv": uv, "bev": 0.015, "col": k})
	bx.call("plaster", Vector3(0, 0.72, 0), Vector3(1.6, 1.44, 1.5), Color(0.95, 0.92, 0.86) * c)
	bx.call("plaster", Vector3(0, 1.89, 0.2), Vector3(0.72, 0.94, 0.75), Color(0.88, 0.85, 0.80) * c)
	bx.call("soot", Vector3(0.806, 0.95, -0.15), Vector3(0.012, 0.42, 0.55), Color.WHITE)
	bx.call("brick", Vector3(0.87, 0.70, -0.15), Vector3(0.2, 0.06, 0.8), Color.WHITE)
	bx.call("metal", Vector3(0.815, 0.30, 0.3), Vector3(0.02, 0.24, 0.28), World.IRON, "grain")
	for k in 7:      # копоть над топкой
		bx.call("soot", Vector3(0.803, 1.19 + k * 0.035, -0.15 + 0.02 * sin(k * 2.0)), Vector3(0.004, 0.03, 0.5 - k * 0.055), Color(3.0, 2.8, 2.6))
	w.col(s + Vector3(0, 0.8, 0), Vector3(1.65, 1.7, 1.55), bs)


# кровать вдоль x, изголовье в сторону +x (до поворота)
func _bed(b: MeshBuilder, c: Vector3, a: float, wd: float, cl: Color, neat: bool) -> void:
	var bs := Basis(Vector3.UP, a)
	for sx in [-0.95, 0.95]:
		b.box("furn", c + bs * Vector3(sx, 0.45, 0), Vector3(0.05, 0.95 if sx > 0 else 0.7, wd + 0.05), {"basis": bs, "col": Color(1.1, 0.95, 0.85), "bev": 0.012})
	b.box("furn", c + bs * Vector3(0, 0.32, 0), Vector3(1.9, 0.16, wd), {"basis": bs, "col": Color(1.0, 0.9, 0.8)})
	b.blob("cloth", c + Vector3(0, 0.46, 0), Vector3(1.85, 0.22, wd), 0.25, Color(0.5, 0.47, 0.40), bs, 0.02, 20)
	var n := 2 if wd > 1.1 else 1
	for k in n:
		b.blob("cloth", c + bs * Vector3(0.68, 0.63, (k - (n - 1) * 0.5) * 0.62), Vector3(0.40, 0.18, 0.56), 0.45, Color(0.70, 0.67, 0.60), bs, 0.03, 16)
	var q := 0.012 if neat else 0.045
	b.grid("cloth", 26, 22, func(u: float, t: float):
		var s: float = t * 2.0 - 1.0
		var sd := clampf((absf(s) - 0.8) / 0.2, 0, 1)
		return c + bs * Vector3(-0.92 + u * 1.32, 0.585 + q * absf(sin(u * 9.0 + t * 4.0)) + q * 0.7 * sin(t * 15.0 + u * 6.0) - sd * 0.24, s * (wd * 0.5 + 0.04)), Vector2(3.2, 3.0), cl)
	w.col(c + Vector3(0, 0.35, 0), Vector3(1.95, 0.7, wd + 0.05), bs)


func _wardrobe(b: MeshBuilder, c: Vector3, a: float, open: float) -> void:
	var bs := Basis(Vector3.UP, a)
	var P := func(p: Vector3) -> Vector3: return c + bs * p
	var o := {"basis": bs, "col": Color(1.05, 0.92, 0.82), "bev": 0.012}
	b.box("furn", P.call(Vector3(0, 1.0, -0.26)), Vector3(1.2, 1.95, 0.03), o)
	for s in [-1, 1]:
		b.box("furn", P.call(Vector3(s * 0.59, 1.0, 0)), Vector3(0.03, 1.95, 0.54), o)
	for h in [0.05, 1.94]:
		b.box("furn", P.call(Vector3(0, h, 0)), Vector3(1.24, 0.06, 0.58), o)
	b.box("soot", P.call(Vector3(0, 1.0, -0.23)), Vector3(1.14, 1.8, 0.02), {"basis": bs})
	for s in [-1, 1]:      # дверцы
		var d := bs * Basis(Vector3.UP, -s * (0.05 if s < 0 else open))
		var h: Vector3 = P.call(Vector3(s * 0.58, 1.0, 0.28))
		b.box("furn", h + d * Vector3(-s * 0.285, 0, 0), Vector3(0.57, 1.82, 0.022), {"basis": d, "col": Color(1.25, 1.1, 1.0)})
	b.cyl("wood", P.call(Vector3(-0.58, 1.72, 0)), P.call(Vector3(0.58, 1.72, 0)), 0.014, 0.014, 7)
	for k in 4:      # пальто на плечиках
		var x := -0.36 + k * 0.22
		b.grid("cloth", 14, 10, func(u: float, t: float):
			var an: float = u * TAU
			var r := lerpf(0.05, 1.0, smoothstep(0.0, 0.14, t))
			return P.call(Vector3(x + cos(an) * 0.06 * r, 1.66 - t * (0.9 + 0.1 * (k % 2)), sin(an) * 0.20 * r * (1.0 + 0.08 * sin(t * 9.0)))), Vector2(2, 3), [Color(0.12, 0.10, 0.09), Color(0.20, 0.12, 0.10), Color(0.10, 0.12, 0.16), Color(0.16, 0.15, 0.11)][k])
	w.col(c + Vector3(0, 1.0, 0), Vector3(1.24, 2.0, 0.58), bs)


func _candle(b: MeshBuilder, p: Vector3, h: float) -> void:
	b.cyl("enamel", p, p + Vector3(0, h, 0), 0.014, 0.012, 9, {"col": Color(1.15, 1.05, 0.80), "cap": "enamel"})
	b.blob("enamel", p + Vector3(0, 0.004, 0), Vector3(0.07, 0.012, 0.06), 0.9, Color(1.1, 1.0, 0.78), Basis(), 0.2, 9)
	b.cyl("soot", p + Vector3(0, h, 0), p + Vector3(0.002, h + 0.012, 0), 0.0015, 0.001, 4)


func _plate(b: MeshBuilder, p: Vector3) -> void:
	b.lathe("enamel", p, [Vector2(0.001, 0), Vector2(0.06, 0), Vector2(0.105, 0.018), Vector2(0.10, 0.021), Vector2(0.06, 0.006), Vector2(0.001, 0.006)], 18, Color(0.95, 0.92, 0.88))


func _cup(b: MeshBuilder, p: Vector3, c := Color.WHITE) -> void:
	b.lathe("enamel", p, [Vector2(0.001, 0), Vector2(0.03, 0), Vector2(0.045, 0.055), Vector2(0.042, 0.055), Vector2(0.026, 0.008), Vector2(0.001, 0.008)], 14, c)


func _tin(b: MeshBuilder, p: Vector3, side: bool, a := 0.0) -> void:
	var u := Basis(Vector3.UP, a) * (Vector3.RIGHT if side else Vector3.UP)
	b.cyl("metal", p + Vector3(0, 0.04 if side else 0.0, 0), p + Vector3(0, 0.04 if side else 0.0, 0) + u * 0.11, 0.04, 0.04, 12, {"cap": "soot", "col": Color(0.9, 0.75, 0.6)})


# рваные обои: полосы отстали от стены (al — вдоль стены, iv — внутрь комнаты)
func _torn(b: MeshBuilder, p: Vector3, al: Vector3, iv: Vector3, ln: float, wd: float, c: Color) -> void:
	b.grid("wallpaper2", 5, 14, func(u: float, t: float):
		var bend := smoothstep(0.15, 1.0, t)
		return p + al * ((u - 0.5) * wd * (1.0 - 0.3 * t)) + iv * (0.012 + 0.26 * bend * bend + 0.02 * sin(u * 7.0 + t * 4.0) * t) - Vector3.UP * ln * (t - 0.12 * bend), Vector2(0.4, 1.0), c)


func _rubble(b: MeshBuilder, c: Vector3, r: float, n: int) -> void:
	for k in n:
		var a := b.rng.randf() * TAU
		var q := sqrt(b.rng.randf()) * r
		var s := b.rng.randf_range(0.04, 0.14)
		b.box("plaster" if k % 3 else "log", c + Vector3(cos(a) * q, s * 0.3, sin(a) * q), Vector3(s * (1.5 if k % 3 else 4.0), s * 0.5, s), {"basis": Basis.from_euler(Vector3(b.rng.randf_range(-0.3, 0.3), b.rng.randf() * TAU, b.rng.randf_range(-0.3, 0.3))), "col": Color(0.6, 0.57, 0.52), "bev": 0.0, "solid": false})


# лист с записью: его можно прочитать на прогулке
func _paper(i: int, p: Vector3, a: float) -> void:
	var nb := MeshBuilder.new(190 + i)
	nb.grid("cloth", 6, 8, func(u: float, t: float): return Vector3((u - 0.5) * 0.15, 0.002 + 0.006 * sin(u * 5.0) * t, (t - 0.5) * 0.21), Vector2(0.05, 0.07), Color(0.98, 0.94, 0.82))
	for k in 8:
		nb.box("soot", Vector3(-0.004 * (k % 3), 0.0085, -0.078 + k * 0.020), Vector3(0.112 - 0.016 * ((k + i) % 4), 0.0006, 0.0022), {"bev": 0.0, "solid": false})
	var m := MeshInstance3D.new()
	m.mesh = nb.build(func(n): return w.mat(n, "hut%d" % i))
	m.transform = w.xf * Transform3D(Basis(Vector3.UP, a), p)
	w.add_child(m)
	v.papers.append([m, NOTES[i]])


# надпись, бурой краской: al — вдоль строки, nn — от стены
func _scrawl(b: MeshBuilder, txt: String, p: Vector3, al: Vector3, nn: Vector3, h: float, wd: float) -> void:
	var x := 0.0
	for ch in txt:
		var jy := b.rng.randf_range(-0.05, 0.05)
		var tl := b.rng.randf_range(-0.06, 0.06)
		for s in ABC.get(ch, []):
			for k in 3:      # каждую черту обвели несколько раз
				var j := func() -> float: return b.rng.randf_range(-0.045, 0.045)
				var a: Vector3 = p + al * (x + (s[0] + j.call() + tl * s[1]) * wd) + Vector3.UP * ((s[1] + j.call() + jy) * h) + nn * 0.004
				var e: Vector3 = p + al * (x + (s[2] + j.call() + tl * s[3]) * wd) + Vector3.UP * ((s[3] + j.call() + jy) * h) + nn * 0.004
				b.beam("plaster", a, e, 0.024, 0.005, {"solid": false, "bev": 0.0, "col": Color(0.10, 0.018, 0.012)})
		x += wd * 1.42


# ---------------- 1. заколоченный: хозяин запирался сам ----------------
func _boarded(b: MeshBuilder, hx: float, hz: float, y: float) -> void:
	var ix := hx - 0.17
	var iz := hz - 0.17
	# перегородка с проёмом
	var dp := [1.75, 0.95, 0.0, 1.98]
	w.panel(b, "wallpaper2", 1, 0.9, -iz, iz, y, 2.35, 0.12, [dp], Color(0.72, 0.66, 0.58))
	w.door_frame(b, 1, 0.9, dp[0], dp[1], dp[3], y, 0.16, World.GREY)
	_stove(b, Vector3(-ix + 0.85, y, -iz + 0.8), 0.0, Color(0.85, 0.82, 0.8))
	# надпись во всю стену — первое, что видно от двери
	_scrawl(b, "НЕ", Vector3(-0.62, y + 1.46, -iz), Vector3.RIGHT, Vector3.BACK, 0.40, 0.25)
	_scrawl(b, "ОТКРЫВАЙ", Vector3(-1.32, y + 0.86, -iz), Vector3.RIGHT, Vector3.BACK, 0.36, 0.165)
	for k in 47:      # зарубки: дни
		var z := 0.0 + (k % 16) * 0.05 + (k % 16) / 5 * 0.03
		b.beam("plaster", Vector3(0.838, y + 1.62 - (k / 16) * 0.2, z), Vector3(0.838, y + 1.75 - (k / 16) * 0.2, z + b.rng.randf_range(-0.01, 0.01)), 0.009, 0.004, {"solid": false, "bev": 0.0, "col": Color(0.10, 0.018, 0.012)})
	# стол опрокинут и придвинут к окну, стул сломан
	var tb := Basis(Vector3.RIGHT, -PI * 0.5 + 0.12)
	var t := Vector3(-0.75, y + 0.43, iz - 0.40)
	b.box("furn", t + Vector3(0, 0, 0.30), Vector3(1.25, 0.03, 0.82), {"basis": tb, "col": Color(1.0, 0.9, 0.8)})
	for x in [-0.55, 0.55]:
		for h in [-0.33, 0.33]:
			b.box("furn", t + Vector3(x, h, -0.06), Vector3(0.055, 0.055, 0.70), {"basis": Basis(Vector3.RIGHT, 0.12), "col": Color(1.0, 0.9, 0.8)})
	w.col(t + Vector3(0, 0, 0.05), Vector3(1.3, 0.9, 0.85))
	for q in [[Vector3(-1.75, 0.04, 0.55), 0.5], [Vector3(-1.45, 0.05, 0.95), 1.9], [Vector3(-1.95, 0.03, 1.1), 2.7]]:
		b.beam("furn", Vector3(q[0].x, y + q[0].y, q[0].z), Vector3(q[0].x, y + q[0].y, q[0].z) + Basis(Vector3.UP, q[1]) * Vector3(0.45, 0.01, 0), 0.035, 0.035, {"col": Color(1.1, 1.0, 0.9), "solid": false})
	# тюфяк у стены с надписью, огарки, консервы
	b.blob("cloth", Vector3(-0.35, y + 0.08, -iz + 0.62), Vector3(1.75, 0.18, 0.80), 0.3, Color(0.42, 0.38, 0.30), Basis(Vector3.UP, 0.08), 0.03, 22)
	b.grid("cloth", 26, 16, func(u: float, t2: float): return Vector3(-1.05 + u * 1.15 + 0.1 * sin(t2 * 5.0), y + 0.18 + 0.06 * absf(sin(u * 8.0 + t2 * 5.0)) + 0.03 * sin(t2 * 14.0) - 0.15 * smoothstep(0.78, 1.0, t2), -iz + 0.28 + t2 * 0.86), Vector2(3, 3), Color(0.17, 0.15, 0.13))
	w.col(Vector3(-0.35, y + 0.06, -iz + 0.62), Vector3(1.7, 0.12, 0.75), Basis(Vector3.UP, 0.08))
	for k in 9:
		_candle(b, Vector3(-1.05 + b.rng.randf_range(0, 1.5), y, -iz + 1.28 + b.rng.randf_range(0, 0.25)), b.rng.randf_range(0.015, 0.07))
	for k in 6:
		_tin(b, Vector3(0.45 + b.rng.randf_range(-0.2, 0.2), y, -0.55 + k * 0.13), k % 2 == 0, k * 1.3)
	w.chair(b, Vector3(-2.05, y, -0.35), PI * 0.5)
	_paper(0, Vector3(-2.05, y + 0.470, -0.35), 1.4)
	# ведро, половик
	b.lathe("metal", Vector3(-ix + 0.3, y, 0.35), [Vector2(0.001, 0.01), Vector2(0.10, 0.01), Vector2(0.14, 0.26), Vector2(0.147, 0.265), Vector2(0.135, 0.26), Vector2(0.10, 0.05), Vector2(0.001, 0.05)], 18, Color(1.0, 0.9, 0.8))
	b.box("carpet", Vector3(-1.6, y + 0.006, 0.7), Vector3(1.9, 0.012, 1.2), {"uv": "fit", "solid": false, "bev": 0.0, "basis": Basis(Vector3.UP, 0.25), "col": Color(0.5, 0.48, 0.45)})
	# дверь изнутри тоже забивали: оторванные доски, гвозди
	for q in [[Vector3(-1.7, 0.02, iz - 0.75), 0.4], [Vector3(-3.35, 0.45, iz - 0.10), 1.35]]:
		b.box("plank", Vector3(q[0].x, y + q[0].y, q[0].z), Vector3(1.2, 0.16, 0.025), {"basis": Basis(Vector3.UP, q[1]) * Basis(Vector3.RIGHT, PI * 0.5) if q[0].y < 0.1 else Basis(Vector3.BACK, q[1]), "col": World.GREY * 0.75})
	_torn(b, Vector3(-ix, y + 2.3, 0.15), Vector3.BACK, Vector3.RIGHT, 1.2, 0.5, Color(0.72, 0.66, 0.58))
	# вторая комната: детская. Потолок провис под дырой в крыше
	var cx := 1.9
	for k in 5:
		b.box("plank", Vector3(cx - 0.45 + k * 0.23, y + 2.02 - 0.07 * (k % 3), hz * 0.42), Vector3(0.18, 0.03, 1.3), {"basis": Basis(Vector3.RIGHT, 0.35 + 0.1 * (k % 2)), "col": Color(0.7, 0.62, 0.52)})
	_rubble(b, Vector3(cx + 0.1, y, hz * 0.45), 0.75, 34)
	_crib(b, Vector3(2.95, y, -iz + 0.55))
	# стульчик лицом в угол
	w.chair(b, Vector3(1.45, y, -iz + 0.5), PI + 0.6, Color(1.0, 0.75, 0.7))
	_doll(b, Vector3(1.45, y + 0.47, -iz + 0.5), PI + 0.6)
	w.curtains(1, ix, -1.0, -0.9, 0.85, 0.85, 1.15, b, Color(0.25, 0.22, 0.2), 0.3, y)


func _crib(b: MeshBuilder, c: Vector3) -> void:
	var ir := Color(0.62, 0.55, 0.50)
	for x in [-0.6, 0.6]:
		for z in [-0.32, 0.32]:
			b.cyl("metal", c + Vector3(x, 0, z), c + Vector3(x, 0.98, z), 0.014, 0.014, 7, {"col": ir})
		for k in 5:
			b.cyl("metal", c + Vector3(x, 0.4, -0.24 + k * 0.12), c + Vector3(x, 0.92, -0.24 + k * 0.12), 0.005, 0.005, 5, {"col": ir})
		for h in [0.4, 0.92]:
			b.cyl("metal", c + Vector3(x, h, -0.32), c + Vector3(x, h, 0.32), 0.009, 0.009, 6, {"col": ir})
	for h in [0.4, 0.85]:
		for z in [-0.32, 0.32]:
			b.cyl("metal", c + Vector3(-0.6, h, z), c + Vector3(0.6, h, z), 0.009, 0.009, 6, {"col": ir})
	b.blob("cloth", c + Vector3(0, 0.46, 0), Vector3(1.15, 0.14, 0.6), 0.3, Color(0.5, 0.45, 0.38), Basis(), 0.03, 16)
	b.grid("cloth", 16, 10, func(u: float, t: float): return c + Vector3(-0.5 + u * 0.7, 0.55 + 0.03 * sin(u * 9.0 + t * 6.0) - 0.3 * smoothstep(0.75, 1.0, t), -0.28 + t * 0.66), Vector2(2, 2), Color(0.30, 0.34, 0.40))
	w.col(c + Vector3(0, 0.5, 0), Vector3(1.24, 1.0, 0.68))


# тряпичная кукла
func _doll(b: MeshBuilder, c: Vector3, a: float) -> void:
	var bs := Basis(Vector3.UP, a)
	var cl := Color(0.62, 0.52, 0.42)
	b.blob("cloth", c + bs * Vector3(0, 0.10, -0.03), Vector3(0.13, 0.20, 0.10), 0.7, Color(0.36, 0.13, 0.12), bs, 0.04, 12)
	b.blob("cloth", c + bs * Vector3(0.01, 0.255, 0.0), Vector3(0.115, 0.125, 0.11), 0.9, cl, bs * Basis(Vector3.BACK, 0.25), 0.03, 12)
	for s in [-1.0, 1.0]:
		b.cyl("cloth", c + bs * Vector3(s * 0.035, 0.03, 0.0), c + bs * Vector3(s * 0.05, 0.015, 0.17), 0.022, 0.018, 7, {"col": cl})
		b.cyl("cloth", c + bs * Vector3(s * 0.06, 0.16, -0.02), c + bs * Vector3(s * 0.11, 0.06, 0.05), 0.016, 0.014, 7, {"col": cl})
		b.cyl("soot", c + bs * Vector3(0.012 + s * 0.022, 0.262, 0.050), c + bs * Vector3(0.012 + s * 0.022, 0.262, 0.057), 0.011, 0.011, 8, {"cap": "soot"})
	for k in 14:      # волосы из пряжи
		var an := -1.9 + k * 0.29
		b.beam("cloth", c + bs * Vector3(0.01, 0.315, -0.01), c + bs * Vector3(0.01 + sin(an) * 0.075, 0.20, -cos(an) * 0.06 - 0.01), 0.008, 0.008, {"col": Color(0.14, 0.10, 0.07), "solid": false, "bev": 0.0})


# ---------------- 2. со ставнями: стол накрыт, свеча горит ----------------
func _shutters(b: MeshBuilder, hx: float, hz: float, y: float) -> void:
	var ix := hx - 0.17
	var iz := hz - 0.17
	var dp := [1.95, 0.95, 0.0, 1.98]
	var wc := Color(1.0, 0.92, 0.84)
	w.panel(b, "wallpaper", 1, 1.35, -iz, iz, y, 2.35, 0.12, [dp], wc)
	w.door_frame(b, 1, 1.35, dp[0], dp[1], dp[3], y, 0.16, Color(1.6, 1.55, 1.45))
	_stove(b, Vector3(0.45, y, -iz + 0.8), PI)
	w._sofa(b, Vector3(-1.75, y, -iz + 0.46))
	w._cupboard(b, Vector3(-ix + 0.24, y, -2.15), PI * 0.5, 1.15, Color(0.75, 0.85, 0.75))
	# стол на четверых детей
	var t := Vector3(-0.95, y, 0.15)
	w.table(b, t, Vector3(1.6, 0.76, 0.9), Color(1.1, 1.0, 0.9))
	b.grid("cloth", 30, 20, func(u: float, k: float):
		var s: float = k * 2.0 - 1.0
		var q: float = u * 2.0 - 1.0
		var sz := clampf((absf(s) - 0.72) / 0.28, 0, 1)
		var sx := clampf((absf(q) - 0.84) / 0.16, 0, 1)
		return t + Vector3(signf(q) * minf(absf(q) / 0.84, 1.0) * (0.81 + 0.01 * sx), 0.766 - maxf(sz, sx) * (0.20 + 0.015 * sin(q * 22.0 + s * 17.0)), signf(s) * minf(absf(s) / 0.72, 1.0) * (0.46 + 0.012 * sz * sin(q * 25.0))), Vector2(4, 3), Color(0.74, 0.71, 0.64))
	for q in [[-0.45, 0.27, 0.0], [0.45, 0.27, 0.0], [-0.45, -0.27, PI], [0.45, -0.27, PI]]:
		_plate(b, t + Vector3(q[0], 0.770, q[1]))
		_cup(b, t + Vector3(q[0] + 0.2, 0.770, q[1] * 0.6), Color(0.9, 0.7, 0.6))
		w.chair(b, t + Vector3(q[0] + b.rng.randf_range(-0.04, 0.04), 0, signf(q[1]) * 0.72), PI if q[2] == 0.0 else 0.0)
		b.box("metal", t + Vector3(q[0] - 0.15, 0.772, q[1]), Vector3(0.016, 0.004, 0.17), {"solid": false, "bev": 0.0, "col": Color(1.5, 1.5, 1.5)})
	w.pot(b, "enamel", t + Vector3(0.0, 0.768, -0.12), 0.12, 0.17, Color(0.5, 0.62, 0.72))
	b.box("logwarm", t + Vector3(-0.02, 0.785, 0.26), Vector3(0.2, 0.03, 0.13), {"col": Color(1.1, 1.0, 0.8), "basis": Basis(Vector3.UP, 0.3), "solid": false})
	b.blob("dirt", t + Vector3(-0.02, 0.83, 0.26), Vector3(0.16, 0.09, 0.10), 0.7, Color(0.9, 0.7, 0.5), Basis(Vector3.UP, 0.3), 0.06, 12)
	# свеча в подсвечнике
	var c := t + Vector3(0.12, 0.768, 0.05)
	b.lathe("metal", c, [Vector2(0.001, 0), Vector2(0.055, 0), Vector2(0.06, 0.008), Vector2(0.014, 0.014), Vector2(0.012, 0.05), Vector2(0.02, 0.055), Vector2(0.001, 0.055)], 14, Color(1.4, 1.1, 0.6))
	b.cyl("enamel", c + Vector3(0, 0.05, 0), c + Vector3(0, 0.17, 0), 0.012, 0.011, 9, {"col": Color(1.15, 1.05, 0.80), "cap": "enamel"})
	b.lathe("glow_candle", c + Vector3(0, 0.178, 0), [Vector2(0.001, 0), Vector2(0.007, 0.010), Vector2(0.005, 0.024), Vector2(0.001, 0.045)], 8)
	v.hlamp = w.omni(c + Vector3(0, 0.24, 0), Color(1.0, 0.52, 0.20), 1.7, 7.0)
	v.hlamp.distance_fade_begin = 40.0
	v.hlamp.distance_fade_shadow = 40.0
	v.hlamp.visible = false
	_paper(1, t + Vector3(-0.68, 0.772, 0.02), 1.5)
	# все портреты повёрнуты лицом к стене
	for q in [[-2.55, 1.62, 0.44, 0.54, 0.04], [-1.85, 1.72, 0.50, 0.42, -0.05], [-1.15, 1.60, 0.40, 0.50, 0.08]]:
		_back(b, Vector3(q[0], y + q[1], -iz + 0.02), Vector3.BACK, q[2], q[3], q[4])
	_back(b, Vector3(-ix + 0.02, y + 1.6, 0.12), Vector3.RIGHT, 0.42, 0.52, -0.03)
	# а один упал и лежит лицом вверх
	w.frame(b, "photos", Vector3(-2.8, y + 0.02, 1.3), Vector3.UP, 0.50, 0.44, Rect2(0.5, 0.545, 0.5, 0.44), 0.7, Color(0.7, 0.6, 0.5))
	b.box("carpet", Vector3(-1.0, y + 0.006, 0.3), Vector3(3.2, 0.012, 2.1), {"uv": "fit", "solid": false, "bev": 0.0, "col": Color(0.85, 0.75, 0.7)})
	# вешалка у двери: четыре детских пальто
	b.box("wood", Vector3(-0.2 + 0.95, y + 1.35, iz - 0.02), Vector3(0.95, 0.09, 0.03), {"col": World.GREY, "solid": false})
	for k in 4:
		var x := 0.40 + k * 0.24
		b.grid("cloth", 14, 10, func(u: float, s: float):
			var an: float = u * TAU
			var r := lerpf(0.2, 1.0, smoothstep(0.0, 0.2, s))
			return Vector3(x + cos(an) * 0.085 * r, y + 1.33 - s * (0.52 + 0.05 * k), iz - 0.09 + sin(an) * 0.05 * r), Vector2(1.6, 2.4), [Color(0.42, 0.12, 0.11), Color(0.16, 0.22, 0.32), Color(0.34, 0.28, 0.14), Color(0.20, 0.24, 0.18)][k])
		for s in [-0.045, 0.045]:      # и валенки под каждым
			b.blob("cloth", Vector3(x + s, y + 0.05, iz - 0.16), Vector3(0.07, 0.10, 0.17), 0.6, Color(0.16, 0.15, 0.14), Basis(), 0.02, 10)
			b.cyl("cloth", Vector3(x + s, y + 0.05, iz - 0.11), Vector3(x + s, y + 0.22, iz - 0.11), 0.036, 0.040, 9, {"col": Color(0.16, 0.15, 0.14), "cap": "soot"})
	# спальня
	_bed(b, Vector3(ix - 1.02, y, -iz + 0.82), 0.0, 1.35, Color(0.34, 0.15, 0.17), true)
	_wardrobe(b, Vector3(1.72, y, 0.55), PI * 0.5, 0.9)
	w._armchair(b, Vector3(3.1, y, 2.15), PI * 0.8)
	b.box("carpet", Vector3(2.8, y + 0.006, 0.1), Vector3(2.0, 0.012, 1.4), {"uv": "fit", "solid": false, "bev": 0.0, "col": Color(0.7, 0.75, 0.8)})
	# зеркало занавешено простынёй
	var mz := Vector3(ix - 0.04, y + 1.35, 0.12)
	b.grid("cloth", 20, 14, func(u: float, s: float): return mz + Vector3(-0.06 - 0.02 * sin(u * 17.0) * (0.3 + s) - 0.02 * sin(s * 5.0), 0.62 - s * (1.35 + 0.05 * sin(u * 9.0)), (u - 0.5) * 0.75), Vector2(2, 3.4), Color(0.72, 0.70, 0.66))
	for q in [[0, iz, -1.0, -1.2], [0, iz, -1.0, 3.3], [1, -ix, 1.0, 1.1], [1, ix, -1.0, 1.1], [1, ix, -1.0, -0.9]]:
		w.curtains(q[0], q[1], q[2], q[3], 0.85, 0.85, 1.15, b, Color(0.40, 0.17, 0.13), 0.22, y)
	w.bulb(b, Vector3(-0.9, y + 2.35, 0.9))


# портрет лицом к стене: видно картонку и верёвку
func _back(b: MeshBuilder, c: Vector3, nn: Vector3, wd: float, h: float, tilt: float) -> void:
	var up := Vector3.UP.rotated(nn, tilt)
	var bs := Basis(up.cross(nn), up, nn)
	b.box("plank", c + nn * 0.012, Vector3(wd, h, 0.012), {"basis": bs, "col": Color(0.9, 0.75, 0.55), "solid": false})
	for s in [-1, 1]:
		b.box("furn", c + bs.x * (s * (wd * 0.5 + 0.012)) + nn * 0.012, Vector3(0.035, h + 0.06, 0.03), {"basis": bs, "col": Color(0.8, 0.7, 0.6), "solid": false})
		b.box("furn", c + up * (s * (h * 0.5 + 0.012)) + nn * 0.012, Vector3(wd, 0.035, 0.03), {"basis": bs, "col": Color(0.8, 0.7, 0.6), "solid": false})
		b.beam("cloth", c + bs.x * (s * wd * 0.42) + up * h * 0.3 + nn * 0.022, c + up * (h * 0.5 + 0.10) + nn * 0.01, 0.004, 0.004, {"col": Color(0.4, 0.35, 0.28), "solid": false, "bev": 0.0})


# ---------------- 3. пустой: стул посреди комнаты и следы по стенам ----------------
func _empty(b: MeshBuilder, hx: float, hz: float, y: float) -> void:
	var ix := hx - 0.17
	var iz := hz - 0.17
	_stove(b, Vector3(ix - 0.85, y, -iz + 0.8), PI, Color(0.8, 0.8, 0.76))
	var c := Vector3(0.1, y, 0.1)
	w.chair(b, c, -0.75)
	_paper(2, c + Vector3(0.0, 0.470, 0.0), -0.5)
	for k in 26:      # кольцо сгоревших спичек
		var a := TAU * k / 26 + b.rng.randf_range(-0.1, 0.1)
		var p := c + Vector3(cos(a), 0, sin(a)) * b.rng.randf_range(0.5, 0.62) + Vector3(0, 0.003, 0)
		var d := Vector3(cos(a * 3.7), 0, sin(a * 3.7)) * 0.022
		b.beam("wood", p - d, p + d, 0.0025, 0.0025, {"solid": false, "bev": 0.0, "col": Color(1.4, 1.2, 0.9)})
		b.box("soot", p + d, Vector3(0.006, 0.004, 0.006), {"solid": false, "bev": 0.0})
	for k in 5:
		_candle(b, c + Vector3(cos(k * 1.3) * 0.42, 0, sin(k * 1.3) * 0.42), 0.012)
	# следы: по полу вокруг стула, вверх по стене и дальше по потолку
	var path: Array = []
	for k in 26:
		var a := 1.2 - k * 0.235
		path.append([c + Vector3(cos(a) * 1.25, 0.004, sin(a) * 1.25), Vector3(sin(a), 0, -cos(a)), Vector3.UP])
	for k in 4:
		path.append([Vector3(-1.05, y + 0.004, -1.35 - k * 0.42), Vector3.FORWARD, Vector3.UP])
	for k in 6:
		path.append([Vector3(-1.05, y + 0.25 + k * 0.38, -iz + 0.004), Vector3.UP, Vector3.BACK])
	for k in 10:
		path.append([Vector3(-1.05 + 0.10 * k, y + 2.345, -iz + 0.25 + k * 0.42), Vector3(0.23, 0, 0.97), Vector3.DOWN])
	for k in path.size():
		_print(b, path[k][0], path[k][1], path[k][2], 1.0 if k % 2 else -1.0)
	for q in [[Vector3(-ix, y + 2.33, 0.1), Vector3.BACK, Vector3.RIGHT, 1.6, 0.55], [Vector3(-ix, y + 2.33, -2.2), Vector3.BACK, Vector3.RIGHT, 1.1, 0.7], [Vector3(0.6, y + 2.33, -iz), Vector3.RIGHT, Vector3.BACK, 1.3, 0.6],
			[Vector3(ix, y + 2.33, 0.1), Vector3.BACK, Vector3.LEFT, 1.4, 0.6], [Vector3(-2.4, y + 2.33, -iz), Vector3.RIGHT, Vector3.BACK, 1.7, 0.5]]:
		_torn(b, q[0], q[1], q[2], q[3], q[4], Color(0.78, 0.80, 0.74))
	# светлые прямоугольники от увезённой мебели и портретов
	for q in [[-2.0, 1.55, 0.44, 0.54], [0.1, 1.62, 0.6, 0.5]]:
		b.box("plaster", Vector3(q[0], y + q[1], -iz + 0.001), Vector3(q[2], q[3], 0.004), {"uv": "wall", "bev": 0.0, "solid": false, "col": Color(1.0, 0.95, 0.85)})
	# лавка, газеты, битая посуда
	b.box("log", Vector3(-ix + 0.24, y + 0.44, -1.5), Vector3(0.36, 0.05, 1.9), {"col": Color(1.0, 0.88, 0.72)})
	for z in [-2.25, -0.75]:
		b.box("wood", Vector3(-ix + 0.24, y + 0.21, z), Vector3(0.30, 0.42, 0.05), {"col": World.GREY})
	w.col(Vector3(-ix + 0.24, y + 0.23, -1.5), Vector3(0.38, 0.47, 1.9))
	_cup(b, Vector3(-ix + 0.24, y + 0.466, -1.2), Color(0.8, 0.8, 0.9))
	for k in 7:
		var p := Vector3(b.rng.randf_range(0.6, 2.8), y + 0.004, b.rng.randf_range(0.2, 2.3))
		var bs := Basis(Vector3.UP, b.rng.randf() * TAU)
		b.grid("cloth", 6, 6, func(u: float, s: float): return p + bs * Vector3((u - 0.5) * 0.42, 0.004 + 0.02 * absf(sin(u * 4.0 + s * 3.0 + k)), (s - 0.5) * 0.30), Vector2(0.1, 0.1), Color(0.72, 0.68, 0.55))
	_rubble(b, Vector3(2.7, y, 2.2), 0.5, 16)
	b.box("wood", Vector3(1.0, y + 0.02, 2.45), Vector3(0.9, 0.03, 0.12), {"col": World.GREY, "basis": Basis(Vector3.UP, 0.3), "solid": false})


# отпечаток босой ступни на любой поверхности: d — куда идёт, nn — от поверхности
func _print(b: MeshBuilder, o: Vector3, d: Vector3, nn: Vector3, side: float) -> void:
	d = d.normalized()
	var n := d.cross(nn).normalized() * side
	o += n * 0.12
	var P := func(l: float, a: float) -> Vector3: return o + d * l + n * a
	b.grid("soot", 6, 10, func(u: float, t: float):
		var ww := 0.034 + 0.020 * smoothstep(0.45, 0.8, t) - 0.010 * exp(-pow((t - 0.42) / 0.16, 2.0))
		ww *= pow(maxf(sin(clampf(t, 0.01, 0.99) * PI), 0.0), 0.35)
		return P.call(-0.17 + t * 0.29, (u - 0.5) * 2.0 * ww), Vector2(0.1, 0.3), Color(1.2, 1.0, 0.8), side < 0)
	for k in 5:
		var a := -0.042 + k * 0.021
		var l := 0.155 - absf(k - 1.0) * 0.012
		b.grid("soot", 3, 4, func(u: float, t: float): return P.call(l - 0.02 + t * (0.065 - k * 0.006), a + (u - 0.5) * 0.017 * sin(clampf(t, 0.08, 0.92) * PI)), Vector2(0.05, 0.1), Color(1.2, 1.0, 0.8), side < 0)


# ---------------- 4. сгоревший ----------------
func ruin(b: MeshBuilder, hx: float, hz: float) -> void:
	var y := 0.45
	w.col(Vector3(0, 0.30, 0), Vector3(hx * 2, 0.3, hz * 2))
	var dx := -hx + 1.1
	# стены: спереди слева — проём двери
	w.col(Vector3((dx - 0.46 - hx) * 0.5, 1.2, hz), Vector3(hx + dx - 0.46, 2.4, 0.3))
	w.col(Vector3((dx + 0.46 + hx) * 0.5, 1.2, hz), Vector3(hx - dx - 0.46, 2.4, 0.3))
	w.col(Vector3(0, 1.2, -hz), Vector3(hx * 2, 2.4, 0.3))
	for s in [-1, 1]:
		w.col(Vector3(s * hx, 1.2, 0), Vector3(0.3, 2.4, hz * 2))
	w.col(Vector3(0.7, 1.2, -0.6), Vector3(1.55, 1.7, 1.35))      # печь
	w.col(Vector3(-1.8, 0.8, 0.9), Vector3(1.7, 0.8, 0.85))       # кровать
	# ступени из камней
	for q in [[0.30, 0.42, 1.3], [0.13, 0.85, 1.5]]:
		b.box("brick", Vector3(dx, q[0] - 0.09, hz + q[1]), Vector3(q[2], 0.18, 0.42), {"uv": "wall", "col": Color(0.6, 0.56, 0.54)})
	w.col(Vector3(dx, -0.02, hz + 0.98), Vector3(1.4, 0.2, 1.8), Basis(Vector3.RIGHT, 0.42))
	# на печи — целый портрет: его принесли сюда уже после пожара
	w.frame(b, "photos", Vector3(0.75, 1.90 + 0.31, -0.06), Vector3(0, 0.22, 1).normalized(), 0.42, 0.54, Rect2(0.554, 0, 0.393, 0.5), 0.03, Color(0.9, 0.75, 0.6))
	for x in [0.32, 1.15]:
		_candle(b, Vector3(x, 1.90, -0.06), 0.05)
	# жестяная коробка с письмом — на чурбаке у печи
	var c := Vector3(-0.50, y + 0.55, -0.45)
	b.cyl("bark", c - Vector3(0, 0.55, 0), c, 0.24, 0.23, 12, {"along": false, "cap": "endgrain", "col": Color(0.5, 0.45, 0.42)})
	w.col(c - Vector3(0, 0.27, 0), Vector3(0.42, 0.55, 0.42))
	b.box("metal", c + Vector3(0, 0.03, -0.11), Vector3(0.24, 0.06, 0.13), {"col": Color(0.8, 0.45, 0.35), "solid": false})
	_paper(3, c + Vector3(0.0, 0.002, 0.07), 0.2)
	# обугленная люлька
	var k0 := Vector3(2.6, y, 1.6)
	for s in [-1.0, 1.0]:
		b.box("log", k0 + Vector3(0, 0.32, s * 0.24), Vector3(0.85, 0.30, 0.03), {"basis": Basis(Vector3.RIGHT, s * 0.2), "col": Color(0.16, 0.145, 0.14)})
		b.box("log", k0 + Vector3(s * 0.42, 0.34, 0), Vector3(0.03, 0.36, 0.46), {"col": Color(0.16, 0.145, 0.14)})
	w.col(k0 + Vector3(0, 0.3, 0), Vector3(0.95, 0.6, 0.6))
