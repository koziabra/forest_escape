extends SceneTree
## Считает карту полигона 8×8 км и сохраняет в assets/world.res
## Запуск: godot --headless --path . -s tools/bake_world.gd

const W := preload("res://scripts/world.gd")
const Data := preload("res://scripts/world_data.gd")
const N := W.N
const CELL := W.CELL
const HALF := (N - 1) * CELL * .5
const M := 1024          # точек в маске дорог, полей и леса
const RIVERS := [
	[[4150, 250], [3500, 420], [2900, 800], [2350, 1250], [2000, 1500]],
	[[2000, 1500], [1500, 1830], [900, 1930], [350, 2100], [-250, 2380], [-1300, 2720], [-2500, 2480], [-3300, 2700], [-4150, 2950]]]
const GORGE := [[-560, -2150], [-420, -2500], [-60, -2850], [480, -2960], [820, -3320], [1400, -3560], [2050, -3420]]

var h := PackedFloat32Array()
var n1 := FastNoiseLite.new()
var n2 := FastNoiseLite.new()

func line(a: Array) -> PackedVector2Array:
	var c := Curve2D.new()
	for i in a.size():
		var t := (Vector2(a[mini(i + 1, a.size() - 1)][0], a[mini(i + 1, a.size() - 1)][1]) - Vector2(a[maxi(i - 1, 0)][0], a[maxi(i - 1, 0)][1])) / 6.0
		c.add_point(Vector2(a[i][0], a[i][1]), -t, t)
	c.bake_interval = 6
	return c.get_baked_points()

## Расстояние до линии в каждой точке сетки рядом с ней; второе число — место вдоль линии 0…1
func near(pts: PackedVector2Array, reach: float, n: int, cell: float, off: float) -> Dictionary:
	var r := {}
	var w := int(reach / cell) + 1
	for s in pts.size() - 1:
		var a := pts[s]
		var b := pts[s + 1]
		var ci := roundi(a.x / cell + off)
		var ck := roundi(a.y / cell + off)
		for k in range(maxi(ck - w, 0), mini(ck + w + 1, n)):
			for i in range(maxi(ci - w, 0), mini(ci + w + 1, n)):
				var p := Vector2((i - off) * cell, (k - off) * cell)
				var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
				if d > reach: continue
				var q := k * n + i
				if not r.has(q) or r[q][0] > d: r[q] = [d, float(s) / pts.size()]
	return r

func at(x: float, z: float) -> float:
	var i := clampi(roundi(x / CELL + (N - 1) * .5), 0, N - 1)
	var k := clampi(roundi(z / CELL + (N - 1) * .5), 0, N - 1)
	return h[k * N + i]

func _init() -> void:
	seed(5)
	n1.frequency = .0016
	n1.fractal_octaves = 5
	n1.seed = 11
	n2.frequency = .00045
	n2.fractal_octaves = 3
	n2.seed = 4
	h.resize(N * N)
	for k in N:
		for i in N:
			var x := (i - (N - 1) * .5) * CELL
			var z := (k - (N - 1) * .5) * CELL
			var r := Vector2(x, z + 130).length()
			var n := n1.get_noise_2d(x, z)
			var v := smoothstep(230.0, 620.0, r) * (n * 34.0 + 8.0)
			var far := smoothstep(700.0, 1900.0, r)
			v += far * (n2.get_noise_2d(x, z) * 75.0 + 10.0)
			for q in [[3050, -450, 750, 130], [-3000, -250, 800, 165], [700, 3300, 900, 120]]:   # отдельные холмы
				v += q[3] * exp(-Vector2(x - q[0], z - q[1]).length_squared() / (q[2] * q[2] * .36))
			var ridge := 1.0 - absf(n1.get_noise_2d(x * .8 + 5000, z * .8)) * 2.2
			ridge *= ridge
			var north := smoothstep(-2050.0, -3300.0, z + n2.get_noise_2d(x * 2, 77) * 500)
			var edge := smoothstep(3250.0, 4050.0, maxf(absf(x), absf(z)))
			v += north * (ridge * 430.0 + 40.0) + edge * (1.0 - north) * (ridge * 150.0 + 60.0)
			v += n1.get_noise_2d(x * 9, z * 9) * 1.3 * smoothstep(28.0, 90.0, Vector2(x, z).length())
			if v < 1.0 and r > 620.0: v = 1.0 - 3.0 * (1.0 - exp((v - 1.0) / 3.0))       # низины не опускаются до уровня воды
			for q in W.PLACES:
				var c: Vector3 = q.p
				var dd := Vector2(x - c.x, z - c.z).length()
				if q.id == "air":
					var u: Vector2 = W.RUN_DIR * W.RUN_HALF
					dd = Vector2(x, z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(x, z), Vector2(c.x, c.z) - u, Vector2(c.x, c.z) + u))
				if q.flat > 0.0: v = lerpf(q.y + n1.get_noise_2d(x * 5, z * 5) * (0.0 if q.id == "air" else 1.5), v, smoothstep(q.flat, q.flat * 2.4 + 100.0, dd))
			h[k * N + i] = v
	# озеро
	for k in N:
		for i in N:
			var x := (i - (N - 1) * .5) * CELL
			var z := (k - (N - 1) * .5) * CELL
			var c: Vector3 = W.LAKE
			var a := Vector2(x - c.x, (z - c.z) * 1.25)
			if a.length() > 1200: continue
			var e := a.length() + n1.get_noise_2d(x * 2, z * 2) * 260.0
			var v := lerpf(W.WATER - 9.0, W.WATER + 2.5, smoothstep(330.0, 560.0, e))
			h[k * N + i] = lerpf(v, h[k * N + i], smoothstep(540.0, 900.0, e))
	for q in RIVERS:
		var m := near(line(q), 230, N, CELL, (N - 1) * .5)
		for j in m:
			var dd: float = m[j][0]
			h[j] = minf(h[j], lerpf(W.WATER - 4.0, W.WATER + 1.2, smoothstep(14.0, 34.0, dd)) + maxf(dd - 34.0, 0.0) * .05 + smoothstep(50.0, 230.0, dd) * maxf(h[j] - W.WATER, 0.0))
	var g := near(line(GORGE), 210, N, CELL, (N - 1) * .5)
	for j in g:
		h[j] = minf(h[j], lerpf(45, 150, g[j][1]) + pow(maxf(g[j][0] - 22.0, 0.0) / 60.0, 1.6) * 70.0 + smoothstep(120.0, 210.0, g[j][0]) * 400.0)
	# маска
	var mc := HALF * 2 / M
	var road := PackedFloat32Array()
	road.resize(M * M)
	road.fill(99)
	for q in W.ROADS:
		var m := near(line(q), 34, M, mc, M * .5 - .5)
		for j in m: road[j] = minf(road[j], m[j][0])
	var fn := FastNoiseLite.new()
	fn.frequency = .006
	var mask := Image.create(M, M, false, Image.FORMAT_RGB8)
	var map := Image.create(M / 2, M / 2, false, Image.FORMAT_RGB8)
	var forest := PackedFloat32Array()
	forest.resize(M * M)
	for k in M:
		for i in M:
			var x := (i + .5 - M * .5) * mc
			var z := (k + .5 - M * .5) * mc
			var y := at(x, z)
			var sl := Vector2(at(x + 16, z) - at(x - 16, z), at(x, z + 16) - at(x, z - 16)).length() / 32.0
			var r := Vector2(x, z + 130).length()
			var open := smoothstep(0.0, 1.0, (y - W.WATER - 1.5) / 2.0)
			for q in W.PLACES:
				var c: Vector3 = q.p
				var dd := Vector2(x - c.x, z - c.z).length()
				if q.id == "air":
					var u: Vector2 = W.RUN_DIR * W.RUN_HALF
					dd = Vector2(x, z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(x, z), Vector2(c.x, c.z) - u, Vector2(c.x, c.z) + u))
				if q.flat > 0.0: open *= smoothstep(q.flat * .9, q.flat * 1.25 + 20.0, dd)
			var outer := smoothstep(600.0, 900.0, r)
			var field := outer * open * smoothstep(.02, .1, n2.get_noise_2d(x * 2.2 + 900, z * 2.2)) * (1.0 - smoothstep(.10, .18, sl)) * (1.0 - smoothstep(50.0, 80.0, y))
			var big := smoothstep(-.10, .02, n2.get_noise_2d(x * 2.6 - 700, z * 2.6 + 300) + n1.get_noise_2d(x * 2, z * 2) * .25)
			var f := lerpf(smoothstep(-.13, -.02, fn.get_noise_2d(x, z)) * .32, big, outer)
			f *= open * (1.0 - smoothstep(.1, .5, field)) * (1.0 - smoothstep(.55, .85, sl)) * (1.0 - smoothstep(230.0, 340.0, y))
			f *= smoothstep(6.0, 14.0, road[k * M + i])
			forest[k * M + i] = f
			mask.set_pixel(i, k, Color(minf(road[k * M + i] / 32.0, 1.0), field, f))
			if i % 2 == 0 and k % 2 == 0:
				var c := Color(.42, .48, .28).lerp(Color(.66, .6, .36), field).lerp(Color(.16, .29, .15), f * .9)
				c = c.lerp(Color(.5, .47, .43), smoothstep(150.0, 330.0, y)).lerp(Color(.9, .9, .92), smoothstep(360.0, 430.0, y))
				c *= clampf(1.0 + (at(x + 16, z + 16) - at(x - 16, z - 16)) * .022, .45, 1.5)
				if road[k * M + i] < 9.0: c = Color(.85, .76, .58)
				if y < W.WATER: c = Color(.16, .36, .5)
				var rel := Vector2(x - W.AIR.x, z - W.AIR.z)
				if absf(rel.dot(W.RUN_DIR)) < W.RUN_HALF and absf(rel.dot(W.RUN_DIR.orthogonal())) < 24: c = Color(.8, .8, .82)
				map.set_pixel(i / 2, k / 2, c)
	# деревья
	var out := PackedFloat32Array()
	var first := PackedInt32Array()
	for ck in 64:
		for ci in 64:
			first.append(out.size() / 4)
			for t in 110:
				var x := (ci - 32 + randf()) * 128.0
				var z := (ck - 32 + randf()) * 128.0
				if absf(x) < 95.0 + 25.0 * fn.get_noise_1d(z * 4) and z > -430 and z < 90: continue
				var f := forest[clampi(int(z / mc + M * .5), 0, M - 1) * M + clampi(int(x / mc + M * .5), 0, M - 1)]
				if randf() > f * lerpf(1.0, .8, smoothstep(2000.0, 4000.0, Vector2(x, z).length())): continue
				var pine := fn.get_noise_2d(x * .3 + 300, z * .3) + randf_range(-.15, .15) + at(x, z) * .002 > -.05
				var s := randf_range(.75, 1.45) * lerpf(1.0, .7, smoothstep(150.0, 320.0, at(x, z)))
				out.append_array([x, z, randf() * TAU, s if pine else -s])
	first.append(out.size() / 4)
	var D := Data.new()
	for i in h.size(): h[i] /= CELL
	D.h = h
	D.mask = mask
	D.map = map
	D.trees = out
	D.first = first
	print("деревьев ", out.size() / 4, "  высота ", Array(h).min() * CELL, " … ", Array(h).max() * CELL)
	print(ResourceSaver.save(D, "res://assets/world.res", ResourceSaver.FLAG_COMPRESS))
	var s := OS.get_environment("PREVIEW")
	if s != "": map.save_png(s)
	quit()
