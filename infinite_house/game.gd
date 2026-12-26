extends Node3D
## Бесконечный дом: подгрузка комнат вокруг игрока, управление, Хозяин, меню.

const CH := HouseGen.CH
const FH := HouseGen.FH
const EYE := 1.6
const RAD := 0.28
const WALK := 2.7
const RUN := 4.8
const NOTES := [
	"Я считал двери. На четвёртой тысяче понял, что они тоже считают меня.",
	"Не ищи выход. Ищи комнату, в которой хочется остаться.",
	"Сегодня нашёл свою детскую. Та же лошадка, те же кубики. Только мы никогда здесь не жили.",
	"Если за спиной скрипнуло — не оборачивайся сразу. Дай ему встать ровно.",
	"Лестница ведёт вниз. Я спускаюсь третий день. Окна всё ещё показывают туман.",
	"Чай в чайной был горячим. Кто его налил?",
	"Мама, если найдёшь эту записку — значит, ты тоже зашла. Прости.",
	"Он не двигается, пока ты смотришь. Я очень устал смотреть.",
	"В комнате наоборот я спал на потолке. Впервые выспался.",
	"Картина с дверью. На ней дверь закрыта. Вчера была открыта.",
	"Дом не злой. Он просто не умеет заканчиваться.",
	"Я оставил свет включённым в сотне комнат. Возвращаюсь — везде темно.",
	"Часы в комнате часов показывают разное время. Одни — то, когда я вошёл.",
	"Здесь растут деревья. Они помнят, что были полом.",
]

class RN:                                   # построенная комната
	var b: RoomBuilder.Built
	var id: Vector4i
	var node: Node3D
	var furn: MeshInstance3D
	var shell: MeshInstance3D            # стены и люстра, без теней
	var light: OmniLight3D
	var energy := 0.0
	var note: Node3D = null
	var clock: AudioStreamPlayer3D = null

class DN:                                   # дверь или арка
	var p: HouseGen.Portal
	var node: Node3D
	var leaf: Node3D = null
	var open := 0.0
	var want := false
	var dir := 1.0
	var idle := 0.0

var gen := HouseGen.new()
var mtx := Mutex.new()
var ready_chunks := []                      # готово в потоке, ждёт сборки
var build_queue := []                       # комнаты на сборку в узлы
var run_id := 0
var tasks := []
var chunks := {}                            # Vector3i -> Node3D или null (строится)
var rooms := {}                             # Vector4i -> RN
var doors := {}                             # ключ -> DN
var org := Vector3i.ZERO                    # блок, лежащий в начале координат

var mats := {}
var snd := {}
var cam: Camera3D
var torch: SpotLight3D
var env: Environment
var world: Node3D
var hud: Hud
var vign: ShaderMaterial
var menu: Control
var menu_box: VBoxContainer
var amb: AudioStreamPlayer
var sfx: AudioStreamPlayer
var steps: AudioStreamPlayer
var heart: AudioStreamPlayer

var state := "menu"                         # menu, load, play, pause, dead
var pos := Vector3.ZERO                     # ступни игрока
var eye_y := 0.0
var yaw := 0.0
var pitch := 0.0
var cur: RN = null
var bob := 0.0
var step_acc := 0.0
var stamina := 1.0
var tired := false
var look_id := -1
var stick_id := -1
var run_id_touch := -1
var visited := {}
var count := 0
var got_notes := {}
var time := 0.0
var last_chunk := Vector3i(1 << 30, 0, 0)
var save_t := 0.0

var nightmare := false
var host: Node3D                            # Хозяин дома
var host_on := false
var host_t := 25.0
var host_floor := 0
var host_dark := 0.0
var dead_t := 0.0

var cfg := ConfigFile.new()
var sens := 1.0
var bright := 1.0
var volume := 0.8
var hq := true
var best := 0

func _ready() -> void:
	get_tree().set_quit_on_go_back(false)
	RoomBuilder.setup()
	cfg.load("user://save.cfg")
	sens = cfg.get_value("set", "sens", 1.0)
	bright = cfg.get_value("set", "bright", 1.0)
	volume = cfg.get_value("set", "volume", 0.8)
	hq = cfg.get_value("set", "hq", true)
	best = cfg.get_value("stat", "best", 0)
	_make_materials()
	_make_env()
	_make_audio()
	_make_ui()
	_make_host()
	_apply_settings()
	new_game(randi(), false)                # дом за спиной у меню
	state = "menu"
	show_menu()

# ---------------------------------------------------------------- подготовка

func _tex(n: String) -> Texture2D:
	return load("res://tex/%s.png" % n)

func _make_materials() -> void:
	var shell: Shader = load("res://shaders/shell.gdshader")
	var tiles := {"w_stripes": 1.6, "w_damask": 2.0, "w_floral": 1.6, "w_diamond": 1.8, "w_panel": 1.6, "w_brick": 1.1, "plaster": 3.0,
		"concrete": 3.0, "f_boards": 1.2, "f_parquet": 1.8, "f_checker": 1.8, "f_stone": 2.6, "carpet": 1.4, "tile": 1.7, "mosaic": 1.1, "c_panels": 2.4}
	var rough := {"f_parquet": 0.45, "f_checker": 0.3, "tile": 0.28, "mosaic": 0.35, "f_boards": 0.6, "carpet": 1.0, "w_panel": 0.55}
	for k in tiles:
		var m := ShaderMaterial.new()
		m.shader = shell
		m.set_shader_parameter("albedo", _tex(k))
		m.set_shader_parameter("nrm", _tex(k + "_n"))
		m.set_shader_parameter("tile", 1.0 / tiles[k])
		m.set_shader_parameter("rough", rough.get(k, 0.85))
		mats["#" + k] = m
	for e in [["wood", "wood", 0.55, 1.2], ["fabric", "fabric", 1.0, 2.0], ["plain", "", 0.35, 1], ["stone", "concrete", 0.85, 0.8], ["leaf", "", 0.8, 1], ["mirror", "", 0.05, 1], ["paint", "paintings", 0.5, 1]]:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = e[2]
		if e[1]:
			m.albedo_texture = _tex(e[1])
			m.uv1_scale = Vector3.ONE * e[3]
		if e[0] == "leaf":
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if e[0] == "mirror":
			m.metallic = 0.3
			m.metallic_specular = 0.9
		mats[e[0]] = m
	for k in ["glow", "screen", "shadow", "sky"]:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % k)
		mats[k] = m

func _make_env() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.006, 0.005, 0.007)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.6, 0.72)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.012, 0.01, 0.013)
	env.fog_density = 0.035
	env.glow_intensity = 0.5
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	world = Node3D.new()
	add_child(world)
	cam = Camera3D.new()
	cam.fov = 72
	cam.near = 0.06
	cam.far = 60
	add_child(cam)
	torch = SpotLight3D.new()
	torch.light_color = Color(1, 0.93, 0.8)
	torch.light_energy = 3.2
	torch.spot_range = 17
	torch.spot_angle = 33
	torch.spot_angle_attenuation = 0.9
	torch.spot_attenuation = 0.8
	torch.position = Vector3(0.18, -0.16, 0.1)
	cam.add_child(torch)

func _make_audio() -> void:
	for n in ["ambient", "door_open", "door_close", "clock", "heart", "scare", "paper", "click", "whisper",
			"step_wood0", "step_wood1", "step_wood2", "step_tile0", "step_tile1", "step_tile2", "step_soft0", "step_soft1", "step_soft2"]:
		snd[n] = load("res://snd/%s.wav" % n)
	for n in ["ambient", "clock"]:
		var w: AudioStreamWAV = snd[n]
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	amb = _player("ambient", -14)
	amb.play()
	sfx = _player("click", -6)
	steps = _player("step_wood0", -15)
	heart = _player("heart", -3)

func _player(n: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = snd[n]
	p.volume_db = db
	add_child(p)
	return p

func play(n: String, db := -6.0) -> void:
	sfx.stream = snd[n]
	sfx.volume_db = db
	sfx.play()

func play_at(n: String, p: Vector3, db := 0.0) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = snd[n]
	a.volume_db = db
	a.max_distance = 22
	a.pitch_scale = randf_range(0.85, 1.12)
	world.add_child(a)
	a.position = p
	a.play()
	a.finished.connect(a.queue_free)

func _make_host() -> void:
	var o := RoomBuilder.new()
	o.out = RoomBuilder.Built.new()
	var c := Color(0.045, 0.04, 0.05)
	o.lathe(Vector3.ZERO, [Vector2(0.3, 0), Vector2(0.2, 0.5), Vector2(0.13, 1.1), Vector2(0.2, 1.6), Vector2(0.15, 1.72), Vector2(0.05, 1.78), Vector2(0.05, 1.9)], c, "fabric", 12)
	o.ball(Vector3(0, 2.02, 0), 0.115, Color(0.5, 0.47, 0.44), "plain", 1.55)
	for s in [-1, 1]:
		o.ball(Vector3(s * 0.043, 2.05, -0.1), 0.027, Color(0, 0, 0), "plain", 1.3)
		o.ball(Vector3(s * 0.043, 2.05, -0.123), 0.007, Color(1, 1, 1), "glow")
		o.bx(Vector3(s * 0.25, 1.25, -0.03), Vector3(0.055, 0.8, 0.055), c, "fabric", 0.02, Basis(Vector3.BACK, s * 0.1))
		o.bx(Vector3(s * 0.29, 0.6, -0.07), Vector3(0.04, 0.6, 0.04), c, "fabric", 0.015, Basis(Vector3.RIGHT, -0.12))
		for f in 4:
			o.bx(Vector3(s * 0.29 + (f - 1.5) * 0.02, 0.2, -0.1), Vector3(0.01, 0.24, 0.01), Color(0.5, 0.47, 0.44), "plain", 0.003, Basis(Vector3.BACK, (f - 1.5) * 0.1))
	o.ball(Vector3(0, 1.94, -0.095), 0.035, Color(0, 0, 0), "plain", 1.5)
	host = Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(o.out.surf, false)
	mi.layers = 0xFFFFF
	host.add_child(mi)
	add_child(host)
	host.visible = false

# ---------------------------------------------------------------- мир

func off(c: Vector3i) -> Vector3:
	return Vector3((c.x - org.x) * CH, (c.y - org.y) * FH, (c.z - org.z) * CH)

func chunk_at(p: Vector3) -> Vector3i:
	return org + Vector3i(floori(p.x / CH), floori((p.y + FH * 0.5) / FH), floori(p.z / CH))

static func c3(id: Vector4i) -> Vector3i:
	return Vector3i(id.x, id.y, id.z)

func new_game(s: int, night: bool, saved := {}) -> void:
	run_id += 1
	for n in world.get_children():
		n.queue_free()
	mtx.lock()
	gen = HouseGen.new()                    # старые потоки допишут в старый объект
	gen.world_seed = s
	ready_chunks.clear()
	mtx.unlock()
	build_queue.clear()
	chunks.clear()
	rooms.clear()
	doors.clear()
	visited = saved.get("visited", {})
	got_notes = saved.get("notes", {})
	count = visited.size()
	nightmare = night
	host_on = false
	host.visible = false
	host_t = 25.0
	cur = null
	stamina = 1.0
	dead_t = 0
	time = saved.get("time", 0.0)
	org = saved.get("chunk", Vector3i.ZERO)
	yaw = saved.get("yaw", randf() * TAU)
	pitch = 0
	if saved:
		pos = saved.pos
	else:
		var r: HouseGen.Room = gen.chunk(org)[0]
		var c := r.rect.get_center()
		pos = Vector3(c.x, 0, c.y)
	eye_y = pos.y
	last_chunk = Vector3i(1 << 30, 0, 0)
	state = "load"

func _want() -> Dictionary:
	var c := chunk_at(pos)
	var w := {}
	for x in [0, -1, 1]:
		for z in [0, -1, 1]:
			var d := c + Vector3i(x, 0, z)
			w[d] = true
			if gen.has_flight(d): w[d + Vector3i(0, 1, 0)] = true
			if gen.has_flight(d - Vector3i(0, 1, 0)): w[d - Vector3i(0, 1, 0)] = true
	return w

func _stream() -> void:
	while tasks and WorkerThreadPool.is_task_completed(tasks[0]):
		WorkerThreadPool.wait_for_task_completion(tasks.pop_front())
	var c := chunk_at(pos)
	if c != last_chunk:
		last_chunk = c
		if maxi(absi(c.x - org.x), maxi(absi(c.z - org.z), absi(c.y - org.y))) > 6:
			_rebase(c)
		var w := _want()
		for d in chunks.keys():
			if not w.has(d) and chunks[d] != null and (Vector3(d - c) * Vector3(1, 1, 1)).length() > 1.9:
				_unload(d)
		for d in w:
			if not chunks.has(d):
				chunks[d] = null
				tasks.append(WorkerThreadPool.add_task(_job.bind(d, gen, run_id)))
	mtx.lock()
	var got := ready_chunks
	ready_chunks = []
	mtx.unlock()
	for e in got:
		if e[0] == run_id:
			build_queue.append([e[1], e[2], 0])
	var t := Time.get_ticks_usec()
	while build_queue and Time.get_ticks_usec() - t < (30000 if state == "load" else 3500):
		var bi := 0                          # сначала ближний блок
		for i in build_queue.size():
			if Vector3(build_queue[i][0] - c).length() < Vector3(build_queue[bi][0] - c).length():
				bi = i
		var q = build_queue[bi]
		if chunks.get(q[0]) == null:
			var n := Node3D.new()
			n.position = off(q[0])
			world.add_child(n)
			chunks[q[0]] = n
		_make_room(q[1][q[2]], chunks[q[0]])
		q[2] += 1
		if q[2] >= q[1].size():
			build_queue.remove_at(bi)

## Фоновый поток: планировка и геометрия блока
func _job(c: Vector3i, gg: HouseGen, rid: int) -> void:
	mtx.lock()
	var rs := gg.chunk(c)
	mtx.unlock()
	var res := []
	for r in rs:
		if rid != run_id:
			return
		res.append(RoomBuilder.new().build(r, gg.world_seed))
	mtx.lock()
	ready_chunks.append([rid, c, res])
	mtx.unlock()

func _exit_tree() -> void:
	run_id += 1                             # потоки увидят это и быстро закончат
	for t in tasks:
		WorkerThreadPool.wait_for_task_completion(t)

func _unload(c: Vector3i) -> void:
	for e in build_queue:
		if e[0] == c:
			return
	chunks[c].queue_free()
	chunks.erase(c)
	for id in rooms.keys():
		if c3(id) == c:
			rooms.erase(id)
	for k in doors.keys():
		var d: DN = doors[k]
		if not rooms.has(d.p.a) and not rooms.has(d.p.b):
			d.node.queue_free()
			doors.erase(k)

## Сдвигает весь мир к началу координат, чтобы вдали от старта не терялась точность
func _rebase(c: Vector3i) -> void:
	var d := off(c)
	org = c
	pos -= d
	eye_y -= d.y
	for n in world.get_children():
		n.position -= d
	host.position -= d

func _mesh(surf: Dictionary, shell: bool) -> ArrayMesh:
	var am := ArrayMesh.new()
	for k in surf:
		if (k[0] in "#!") != shell:
			continue
		var s: RoomBuilder.Surf = surf[k]
		if s.i.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = s.v
		a[Mesh.ARRAY_NORMAL] = s.n
		a[Mesh.ARRAY_COLOR] = s.c
		a[Mesh.ARRAY_INDEX] = s.i
		var fl := 0
		if k[0] == "#":
			a[Mesh.ARRAY_TANGENT] = s.t
			a[Mesh.ARRAY_CUSTOM0] = s.m
			fl = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		else:
			a[Mesh.ARRAY_TEX_UV] = s.u
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, fl)
		am.surface_set_material(am.get_surface_count() - 1, mats[k.trim_prefix("!")])
	return am

## У соседних комнат разные слои, чтобы лампа не светила сквозь стену
static func layer_of(id: Vector4i) -> int:
	return 1 << ((posmod(id.x + id.z, 2)) * 10 + id.w % 10)

func _make_room(b: RoomBuilder.Built, parent: Node3D) -> void:
	var rn := RN.new()
	rn.b = b
	rn.id = b.room.id
	rn.node = Node3D.new()
	var lay := layer_of(rn.id)
	var sh := MeshInstance3D.new()
	sh.mesh = _mesh(b.surf, true)
	sh.layers = lay
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rn.node.add_child(sh)
	rn.shell = sh
	rn.furn = MeshInstance3D.new()
	rn.furn.mesh = _mesh(b.surf, false)
	rn.furn.layers = lay
	rn.node.add_child(rn.furn)
	b.surf = {}
	if b.lamp.mode != "off":
		var l := OmniLight3D.new()
		l.position = b.lamp.pos
		l.light_color = b.lamp.color
		l.omni_range = b.lamp.range
		l.light_energy = b.lamp.energy
		l.omni_attenuation = 0.9
		l.light_specular = 0.4
		l.shadow_blur = 1.6
		l.shadow_bias = 0.06
		l.light_cull_mask = lay
		rn.light = l
		rn.energy = b.lamp.energy
		rn.node.add_child(l)
	else:
		rn.furn.set_instance_shader_parameter("k", 0.5)
		sh.set_instance_shader_parameter("k", 0.5)
	if b.clock != null:
		rn.clock = AudioStreamPlayer3D.new()
		rn.clock.stream = snd.clock
		rn.clock.position = b.clock
		rn.clock.max_distance = 9
		rn.clock.volume_db = -8
		rn.node.add_child(rn.clock)
	if b.spots and not got_notes.has(rn.id) and hash([gen.world_seed, "note", rn.id]) % 100 < 22:
		rn.note = MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(0.2, 0.006, 0.28)
		rn.note.mesh = q
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.95, 0.9, 0.75)
		m.emission_enabled = true
		m.emission = Color(0.5, 0.42, 0.25)
		rn.note.material_override = m
		rn.note.position = b.spots[0] + Vector3(0, 0.01, 0)
		rn.note.rotation.y = 0.4
		rn.node.add_child(rn.note)
	rn.node.visible = false
	parent.add_child(rn.node)
	rooms[rn.id] = rn
	for p in b.room.portals:
		if not doors.has(p.key):
			_make_door(p)

func _make_door(p: HouseGen.Portal) -> void:
	var d := DN.new()
	d.p = p
	d.node = Node3D.new()
	var o := RoomBuilder.new()
	o.out = RoomBuilder.Built.new()
	o.g.seed = hash(p.key)
	var col: Color = RoomBuilder.WOODS[p.style]
	var T := HouseGen.WT * 2 + 0.05
	for s in [-1, 1]:
		o.b(s * (p.w / 2 + 0.02), 0, 0, 0.1, p.h + 0.03, T, col * 0.9)
	o.b(0, p.h - 0.03, 0, p.w + 0.18, 0.1, T, col * 0.9)
	o.b(0, 0, 0, p.w, 0.012, T, col * 0.6)
	var lay := layer_of(p.a) | layer_of(p.b)
	var fr := MeshInstance3D.new()
	fr.mesh = _mesh(o.out.surf, false)
	fr.layers = lay
	d.node.add_child(fr)
	if p.door:
		o.out = RoomBuilder.Built.new()
		var w := p.w - 0.07
		var h := p.h - 0.05
		o.b(w / 2, 0.015, 0, w, h, 0.04, col)
		for z in [-1, 1]:
			match p.style % 3:
				0:
					for y in [0.18, 1.12]: o.b(w / 2, y, z * 0.02, w - 0.28, 0.74, 0.018, col * 1.18)
				1:
					for y in [0.15, 0.78, 1.41]:
						for x in [0.27, 0.73]: o.b(w * x, y, z * 0.02, w * 0.36, 0.52, 0.016, col * 1.15)
				2:
					for x in 5: o.b(w * (x + 0.5) / 5, 0.05, z * 0.02, w / 5 - 0.012, h - 0.08, 0.012, col * o.g.randf_range(0.95, 1.2))
			o.ball(Vector3(w - 0.09, 1.0, z * 0.065), 0.032, RoomBuilder.BRASS)
			o.b(w - 0.09, 0.94, z * 0.025, 0.05, 0.14, 0.012, RoomBuilder.BRASS, "plain")
		d.leaf = MeshInstance3D.new()
		d.leaf.mesh = _mesh(o.out.surf, false)
		d.leaf.layers = lay
		d.leaf.position.x = -w / 2
		d.node.add_child(d.leaf)
	d.node.position = off(c3(p.a)) + Vector3(p.p.x, 0, p.p.y)
	if p.axis == 0:
		d.node.rotation.y = PI / 2
	d.node.visible = false
	world.add_child(d.node)
	doors[p.key] = d

# ---------------------------------------------------------------- движение и столкновения

func room_at(p: Vector3) -> RN:
	var c := chunk_at(p)
	var q := Vector2(p.x, p.z) - Vector2(c.x - org.x, c.z - org.z) * CH
	for i in 64:
		var r: RN = rooms.get(Vector4i(c.x, c.y, c.z, i))
		if r == null:
			if i > 0 or not chunks.get(c): return null
			continue
		if r.b.room.rect.has_point(q):
			return r
	return null

func _near(p: Vector3, m: float) -> Array[RN]:
	var out: Array[RN] = []
	var fy := chunk_at(p).y
	for id in rooms:
		if id.y == fy:
			var r: RN = rooms[id]
			if r.b.room.rect.grow(m).has_point(Vector2(p.x, p.z) - Vector2(id.x - org.x, id.z - org.z) * CH):
				out.append(r)
	return out

## Высота пола относительно этажа; на лестнице - ближайший к ступням пролёт
func ground(r: RN, p: Vector3) -> float:
	var o := off(c3(r.id))
	var s := r.b.room.stair
	if s:
		var ab := s.ab(Vector2(p.x - o.x, p.z - o.z))
		if ab.x > HouseGen.ST_A0 and ab.x < HouseGen.ST_A1 and ab.y < HouseGen.ST_B:
			var t := (ab.x - HouseGen.ST_A0) / (HouseGen.ST_A1 - HouseGen.ST_A0)
			var rel := p.y - o.y
			var best_h := 999.0
			if r.b.room.up: best_h = t * FH
			if r.b.room.down and absf((t - 1) * FH - rel) < absf(best_h - rel): best_h = (t - 1) * FH
			if best_h < 900: return o.y + best_h
	return o.y

func push_out(p: Vector3, rad: float, near: Array[RN]) -> Vector3:
	for it in 2:
		for r in near:
			var o := Vector2(r.id.x - org.x, r.id.z - org.z) * CH
			var q := Vector2(p.x, p.z) - o
			for s in r.b.solids:
				var c := q.clamp(s.position, s.end)
				var d := q - c
				var l := d.length_squared()
				if l >= rad * rad:
					continue
				if l > 0.000001:
					q = c + d / sqrt(l) * rad
				else:                                   # центр внутри: выходим через ближнюю сторону
					var e := [q.x - s.position.x, s.end.x - q.x, q.y - s.position.y, s.end.y - q.y]
					var k := e.find(e.min())
					if k == 0: q.x = s.position.x - rad
					elif k == 1: q.x = s.end.x + rad
					elif k == 2: q.y = s.position.y - rad
					else: q.y = s.end.y + rad
			p.x = q.x + o.x
			p.z = q.y + o.y
	return p

func _try(to: Vector3, near: Array[RN]) -> bool:
	var q := push_out(to, RAD, near)
	var r := room_at(q)
	if r == null:
		return false
	var h := ground(r, q)
	if absf(h - pos.y) > 0.5:
		return false
	pos = Vector3(q.x, h, q.z)
	cur = r
	return true

func move(v: Vector3) -> void:
	var near := _near(pos, 0.8)
	var n := maxi(1, ceili(v.length() / 0.12))
	for i in n:
		var d := v / n
		if not _try(pos + d, near):
			if not _try(pos + Vector3(d.x, 0, 0), near):
				_try(pos + Vector3(0, 0, d.z), near)

func door_pos(d: DN) -> Vector3:
	return d.node.position

func _doors(dt: float) -> void:
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	for k in doors:
		var d: DN = doors[k]
		if d.leaf == null:
			continue
		var v := door_pos(d) - pos
		var hv := door_pos(d) - host.position
		var hd := host_on and hv.length() < 1.4
		if absf(v.y) < 1.0:
			v.y = 0
			var l := v.length()
			if not d.want and ((l < 1.9 and v.normalized().dot(fwd) > 0.65) or l < 0.75 or hd):
				d.want = true
				d.dir = 1.0 if d.node.global_basis.z.dot(hv if hd and l > 2 else v) < 0 else -1.0
				play_at("door_open", door_pos(d) + Vector3.UP, -7)
			d.idle = d.idle + dt if l > 3.6 and not hd else 0.0
		else:
			d.idle += dt
		if d.want and d.idle > 1.2:
			d.want = false
		var was := d.open
		d.open = move_toward(d.open, 1.0 if d.want else 0.0, dt * (2.8 if d.want else 1.7))
		if was != d.open:
			d.leaf.rotation.y = smoothstep(0, 1, d.open) * 1.75 * d.dir
			if d.open == 0.0:
				play_at("door_close", door_pos(d) + Vector3.UP, -8)

## Видны только комнаты, до которых взгляд доходит через открытые проёмы
func _visibility() -> void:
	if cur == null:
		return
	var seen := {cur.id: true}
	var q := [[cur, 0]]
	var fwd := -cam.global_basis.z
	var eye := cam.global_position
	while q:
		var e = q.pop_front()
		var r: RN = e[0]
		if e[1] < 7:
			for p in r.b.room.portals:
				var d: DN = doors.get(p.key)
				if d == null or (p.door and d.open < 0.02):
					continue
				var v := door_pos(d) + Vector3.UP - eye
				if v.length() > 2.5 and v.normalized().dot(fwd) < 0.2:
					continue
				var o: RN = rooms.get(HouseGen.other(p, r.id))
				if o and not seen.has(o.id):
					seen[o.id] = true
					q.append([o, e[1] + 1])
		for dy in [1, -1]:
			if (r.b.room.up if dy == 1 else r.b.room.down):
				var o: RN = rooms.get(r.id + Vector4i(0, dy, 0, 0))
				if o and not seen.has(o.id):
					seen[o.id] = true
					q.append([o, e[1] + 3])
	for id in rooms:
		var r: RN = rooms[id]
		var v := seen.has(id)
		if r.node.visible != v:
			r.node.visible = v
		if v:
			_lamp(r)
		if r.clock and r.clock.playing != (v or id == cur.id):
			r.clock.playing = v
	for k in doors:
		var d: DN = doors[k]
		d.node.visible = seen.has(d.p.a) or seen.has(d.p.b)

func _lamp(r: RN) -> void:
	if r.light == null:
		return
	var k := 1.0
	var h := float(hash(r.id) % 1000)
	match r.b.lamp.mode:
		"flicker":
			var n := sin(time * 13 + h) * sin(time * 7.3 + h * 2) + sin(time * 31 + h) * 0.4
			k = 0.12 if n > 0.62 or sin(time * 0.9 + h) > 0.93 else 1.0
		"fire":
			k = 0.85 + 0.12 * sin(time * 9 + h) + 0.08 * sin(time * 23)
	if host_on and host_floor == r.id.y:
		var hd := host.position.distance_to(r.node.global_position + r.light.position)
		if hd < 7:
			k *= 0.15 + 0.5 * absf(sin(time * 17 + h)) * (hd / 7)
	r.light.light_energy = r.energy * k
	r.furn.set_instance_shader_parameter("k", k)
	r.shell.set_instance_shader_parameter("k", k)
	var sh := hq and r == cur
	if r.light.shadow_enabled != sh:
		r.light.shadow_enabled = sh

# ---------------------------------------------------------------- Хозяин дома

## Видна ли точка b из a: стены и закрытые двери мешают
func clear_line(a: Vector3, b: Vector3) -> bool:
	var n := ceili(a.distance_to(b) / 0.12)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		var r := room_at(Vector3(p.x, a.y, p.z))
		if r == null:
			return false
		var q := Vector2(p.x, p.z) - Vector2(r.id.x - org.x, r.id.z - org.z) * CH
		for j in r.b.nwalls:
			if r.b.solids[j].has_point(q):
				return false
		for pt in r.b.room.portals:
			var d: DN = doors.get(pt.key)
			if d and d.leaf and d.open < 0.3 and Vector2(d.node.position.x - p.x, d.node.position.z - p.z).length() < pt.w * 0.5:
				return false
	return true

func _path(from: RN, to: RN) -> Array:       # список дверей
	var prev := {from.id: null}
	var q := [from]
	while q:
		var r: RN = q.pop_front()
		if r == to:
			var out := []
			var id := to.id
			while prev[id] != null:
				out.push_front(prev[id][1])
				id = prev[id][0]
			return out
		for p in r.b.room.portals:
			var o: RN = rooms.get(HouseGen.other(p, r.id))
			if o and not prev.has(o.id):
				prev[o.id] = [r.id, p]
				q.append(o)
	return []

func _host(dt: float) -> void:
	var danger := 0.0
	if not nightmare:
		return
	host_t -= dt
	if not host_on:
		if host_t <= 0 and cur:
			var opts := []
			for id in rooms:
				var r: RN = rooms[id]
				if id.y == cur.id.y and not r.node.visible:
					var c := off(c3(id)) + Vector3(r.b.room.rect.get_center().x, 0, r.b.room.rect.get_center().y)
					var dd := c.distance_to(pos)
					if dd > 8 and dd < 19 and _path(r, cur):
						opts.append([r, c])
			host_t = 3.0
			if opts:
				var o = opts.pick_random()
				host.position = push_out(o[1], 0.2, _near(o[1], 0.5))
				host_on = true
				host.visible = true
				host_floor = cur.id.y
				host_t = randf_range(40, 75)
				play_at("whisper", host.position + Vector3.UP * 1.6, 4)
	else:
		var hr := room_at(host.position)
		var d := host.position.distance_to(pos)
		var to := host.position + Vector3.UP * 1.7 - cam.global_position
		var clear := d < 22 and clear_line(pos, host.position)
		var seen := clear and to.normalized().dot(-cam.global_basis.z) > 0.55
		if hr == null or cur.id.y != host_floor or d > 32 or (host_t <= 0 and not clear):
			host_on = false
			host.visible = false
			host_t = randf_range(20, 45)
		elif not seen:
			host.visible = hr.node.visible
			var target := pos
			var path := _path(hr, cur) if hr != cur else []
			if path:
				var p: HouseGen.Portal = path[0]
				var dn: DN = doors[p.key]
				target = door_pos(dn)
				var side := dn.node.global_basis.z
				if Vector2(target.x - host.position.x, target.z - host.position.z).length() < 0.7 or absf((host.position - target).dot(side)) < 0.75:
					target += side * (-0.9 if (host.position - target).dot(side) > 0 else 0.9)   # проходим насквозь
				else:
					target += side * (0.6 if (host.position - target).dot(side) > 0 else -0.6)
			var v := target - host.position
			v.y = 0
			var sp := minf(2.3 + count * 0.012, 3.9)
			var np := host.position + v.normalized() * minf(sp * dt, v.length())
			np = push_out(np, 0.2, _near(np, 0.5))
			if np.distance_to(host.position) < sp * dt * 0.3 and v.length() > 0.3:   # обходим мебель
				var side2 := v.normalized().cross(Vector3.UP) * (1.0 if fmod(time, 3.0) < 1.5 else -1.0)
				np = push_out(host.position + side2 * sp * dt, 0.2, _near(np, 0.5))
			host.position = np
			var f := pos - host.position
			host.rotation.y = atan2(-f.x, -f.z)
		else:
			host.visible = true
		if d < 0.95 and clear and host_on:
			_die()
		danger = clampf(1.2 - d / 9.0, 0, 1)
		if host_on and danger > 0 and not heart.playing:
			heart.pitch_scale = 0.9 + danger * 0.7
			heart.volume_db = -14 + danger * 14
			heart.play()
	vign.set_shader_parameter("danger", danger)

func _die() -> void:
	state = "dead"
	dead_t = 0
	play("scare", 0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var to := host.position - pos
	to.y = 0
	if to.length() > 0.1: f = to.normalized()
	host.position = pos + f * 0.75
	host.position.y = pos.y - 0.35
	host.rotation.y = atan2(f.x, f.z)
	yaw = atan2(-f.x, -f.z)
	pitch = 0.05
	cfg.erase_section("run") if cfg.has_section("run") else null
	_stat()

func _stat() -> void:
	best = maxi(best, count)
	cfg.set_value("stat", "best", best)
	cfg.save("user://save.cfg")

func save_run() -> void:
	if state not in ["play", "pause"] or cur == null:
		return
	var c := chunk_at(pos)
	cfg.set_value("run", "data", {"seed": gen.world_seed, "night": nightmare, "chunk": c, "pos": pos - off(c), "yaw": yaw, "visited": visited, "notes": got_notes, "time": time})
	_stat()

# ---------------------------------------------------------------- кадр

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	time += dt
	_stream()
	if state == "load":
		var ok := true
		var c := chunk_at(pos)
		for x in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if not chunks.get(c + Vector3i(x, 0, z)): ok = false
		if ok and build_queue.is_empty():
			cur = room_at(pos)
			if cur:
				_try(pos, _near(pos, 0.8))
				state = "play"
	if state == "menu":
		yaw += dt * 0.06
		if cur == null:
			cur = room_at(pos)
	if state == "play":
		_play(dt)
	if state == "dead":
		dead_t += dt
		if dead_t > 1.3 and not menu.visible:
			show_menu("Дом забрал тебя", "Комнат пройдено: %d      Рекорд: %d" % [count, best])
	eye_y = lerpf(eye_y, pos.y, minf(1, dt * 14))
	var shake := Vector3(randf() - 0.5, randf() - 0.5, 0) * (0.05 if state == "dead" and dead_t < 1.0 else 0.0)
	cam.position = Vector3(pos.x, eye_y + EYE + sin(bob * 2) * 0.028, pos.z) + shake
	cam.rotation = Vector3(pitch, yaw, sin(bob) * 0.004)
	if cur and state != "pause":
		_doors(dt)
		_visibility()
	hud.visible = state == "play" or state == "load"
	if state == "load":
		hud.caption = "Дом строится…"
		hud.caption_t = 1.3
	hud.info = "Комнат: %d    Этаж: %d%s" % [count, chunk_at(pos).y, ("    Записок: %d" % got_notes.size()) if got_notes else ""]
	hud.stamina = stamina

func _play(dt: float) -> void:
	var v := hud.stick
	v.x += Input.get_axis("ui_left", "ui_right") + float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	v.y += Input.get_axis("ui_up", "ui_down") + float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	v = v.limit_length(1)
	var want_run: bool = (hud.run or Input.is_key_pressed(KEY_SHIFT)) and v.length() > 0.3
	if tired and stamina > 0.35: tired = false
	var running := want_run and not tired
	stamina = clampf(stamina + dt * (-0.16 if running else 0.14), 0, 1)
	if stamina <= 0: tired = true
	if v.length() > 0.05:
		var sp := RUN if running else WALK
		var was := pos
		move(Vector3(v.x, 0, v.y).rotated(Vector3.UP, yaw) * sp * dt)
		var l := Vector2(pos.x - was.x, pos.z - was.z).length()
		bob += l * 2.3
		step_acc += l
		if step_acc > (1.05 if running else 0.78):
			step_acc = 0
			steps.stream = snd["step_%s%d" % [cur.b.step, randi() % 3]]
			steps.pitch_scale = randf_range(0.9, 1.1)
			steps.volume_db = -9 if running else -15
			steps.play()
	if cur and not visited.has(cur.id):
		visited[cur.id] = true
		count += 1
		hud.caption = cur.b.title
		hud.caption_t = 2.6
	if cur and cur.note and cur.note.global_position.distance_to(pos + Vector3.UP * 0.8) < 1.5:
		hud.note = NOTES[hash(cur.id) % NOTES.size()]
		hud.note_t = 8.0
		got_notes[cur.id] = true
		cur.note.queue_free()
		cur.note = null
		play("paper", -4)
	_host(dt)
	save_t += dt
	if save_t > 10:
		save_t = 0
		save_run()

func _look(rel: Vector2, k: float) -> void:
	yaw = wrapf(yaw - rel.x * k * sens, -PI, PI)
	pitch = clampf(pitch - rel.y * k * sens, -1.4, 1.4)

func _toggle_light() -> void:
	torch.visible = not torch.visible
	hud.light = torch.visible
	play("click")

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		pause() if state == "play" else (resume() if state == "pause" else null)
	if state != "play":
		return
	if e is InputEventScreenTouch:
		var p: Vector2 = e.position
		if e.pressed:
			hud.touch = true
			if p.distance_to(hud.btn_pause()) < 45: pause()
			elif p.distance_to(hud.btn_light()) < 62: _toggle_light()
			elif p.distance_to(hud.btn_run()) < 74:
				run_id_touch = e.index
				hud.run = not hud.run
			elif p.x < hud.size.x * 0.45 and stick_id < 0:
				stick_id = e.index
				hud.stick_on = true
				hud.stick_from = p
				hud.stick = Vector2.ZERO
			elif look_id < 0:
				look_id = e.index
		else:
			if e.index == stick_id: _stick_off()
			if e.index == look_id: look_id = -1
	elif e is InputEventScreenDrag:
		if e.index == stick_id:
			hud.stick = ((e.position - hud.stick_from) / Hud.RAD).limit_length(1)
		elif e.index == look_id:
			_look(e.relative, 0.0045)
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(e.relative, 0.0025)
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F:
		_toggle_light()

func _stick_off() -> void:
	stick_id = -1
	hud.stick_on = false
	hud.stick = Vector2.ZERO

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == "play": pause()
		elif state == "pause": resume()
		elif state == "menu": get_tree().quit()
	elif w == NOTIFICATION_APPLICATION_PAUSED or w == NOTIFICATION_WM_CLOSE_REQUEST:
		if state == "play": pause()

# ---------------------------------------------------------------- меню

func _make_ui() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var v := ColorRect.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vign = ShaderMaterial.new()
	vign.shader = load("res://shaders/vignette.gdshader")
	v.material = vign
	cl.add_child(v)
	hud = Hud.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.touch = DisplayServer.is_touchscreen_available()
	cl.add_child(hud)
	menu = ColorRect.new()
	menu.color = Color(0.02, 0.012, 0.016, 0.62)
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(menu)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(cc)
	menu_box = VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 12)
	cc.add_child(menu_box)

func _clear() -> void:
	for c in menu_box.get_children():
		menu_box.remove_child(c)
		c.queue_free()
	menu.visible = true

func _label(t: String, s: int, c := Color(1, 0.92, 0.78)) -> void:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", s)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_y", 3)
	menu_box.add_child(l)

func _button(t: String, f: Callable) -> void:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(440, 62)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", Color(1, 0.92, 0.78))
	for e in [["normal", Color(0.16, 0.1, 0.08, 0.85)], ["hover", Color(0.3, 0.18, 0.11, 0.95)], ["pressed", Color(0.45, 0.26, 0.13)], ["focus", Color(0, 0, 0, 0)]]:
		var s := StyleBoxFlat.new()
		s.bg_color = e[1]
		s.set_corner_radius_all(8)
		s.border_color = Color(0.75, 0.55, 0.3, 0.5)
		s.set_border_width_all(0 if e[0] == "focus" else 1)
		b.add_theme_stylebox_override(e[0], s)
	b.pressed.connect(func():
		play("click")
		f.call())
	menu_box.add_child(b)

func _slider(t: String, a: float, z: float, val: float, f: Callable) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	var l := Label.new()
	l.text = t
	l.custom_minimum_size.x = 260
	l.add_theme_font_size_override("font_size", 24)
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = a
	s.max_value = z
	s.step = 0.05
	s.value = val
	s.custom_minimum_size = Vector2(360, 48)
	s.value_changed.connect(func(x):
		f.call(x)
		_apply_settings())
	h.add_child(s)
	menu_box.add_child(h)

func show_menu(title := "Бесконечный дом", sub := "") -> void:
	_clear()
	_label(title, 60)
	_label(sub if sub else ("Рекорд: %d комнат" % best if best else "Ты зашёл всего на минуту. Выхода больше нет."), 22, Color(0.85, 0.75, 0.62))
	if cfg.has_section_key("run", "data"):
		_button("Продолжить", func():
			var d: Dictionary = cfg.get_value("run", "data")
			start(d.seed, d.night, d))
	_button("Исследовать дом (спокойно)", func(): start(randi(), false))
	_button("Кошмар: за тобой идёт Хозяин", func(): start(randi(), true))
	_button("Настройки", show_settings.bind(show_menu.bind(title, sub)))
	if not OS.has_feature("web"):
		_button("Выйти из игры", func(): get_tree().quit())

func start(s: int, night: bool, saved := {}) -> void:
	new_game(s, night, saved)
	menu.visible = false
	_stick_off()
	look_id = -1
	hud.run = false
	hud.note_t = 0
	if night and not saved:
		hud.note = "Он не двигается, пока ты на него смотришь.\nЕсли лампы замигали — он рядом."
		hud.note_t = 9.0
	if not hud.touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func pause() -> void:
	save_run()
	state = "pause"
	_stick_off()
	look_id = -1
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_clear()
	_label("Пауза", 52)
	_label("Комнат пройдено: %d" % count, 22, Color(0.85, 0.75, 0.62))
	_button("Продолжить", resume)
	_button("Настройки", show_settings.bind(pause))
	_button("В главное меню", func():
		state = "menu"
		host_on = false
		host.visible = false
		show_menu())

func resume() -> void:
	menu.visible = false
	state = "play"
	if not hud.touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func show_settings(back: Callable) -> void:
	_clear()
	_label("Настройки", 44)
	_slider("Чувствительность", 0.3, 2.5, sens, func(x): sens = x)
	_slider("Яркость", 0.5, 2.5, bright, func(x): bright = x)
	_slider("Громкость", 0.0, 1.0, volume, func(x): volume = x)
	_button("Качество: " + ("высокое" if hq else "быстрое"), func():
		hq = not hq
		_apply_settings()
		show_settings(back))
	_button("Назад", func():
		cfg.save("user://save.cfg")
		back.call())

func _apply_settings() -> void:
	env.ambient_light_energy = 0.16 * bright
	env.tonemap_exposure = 0.85 + 0.25 * bright
	env.glow_enabled = hq
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	get_viewport().scaling_3d_scale = 1.0 if hq else 0.7
	get_viewport().msaa_3d = Viewport.MSAA_2X if hq else Viewport.MSAA_DISABLED
	for k in ["sens", "bright", "volume", "hq"]:
		cfg.set_value("set", k, get(k))
