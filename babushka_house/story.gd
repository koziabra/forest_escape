class_name Story
extends Node
# Сюжет: утро у бабушки → первая ночь (глаза за дверью) → следы ведут к соседке → записка →
# вторая ночь (голос за дверью) → погоня через дорогу → дом тёти Нюры.
# Всё идёт сверху вниз в run(): каждое await ждёт, пока игрок сделает нужное.

const DOOR := Vector3(-3.4, 1.6, 4.0)
const BED := Vector3(0.0, 1.2, -3.2)
const KITCHEN := Vector3(-3.4, 1.0, -1.1)
const TORCH := Vector3(-4.27, 1.35, -0.92)
const STAND := Vector2(-4.5, 8.0)          # где стоит существо: видно и из кухни, и из сеней

var main: Node
var w: World
var p: Player
var h: Hud
var a: Ambience
var beast: Creature
var v: Village
var chasing := false                       # оно гонится
var caught := false
var beast_s := 0.0                         # сколько прошло по тропе
var heat := 0.0                            # как долго на него светят
# тропа погони: кухня → сени → крыльцо → калитка → дом Нюры
const ROUTE := [Vector2(-2.6, -1.6), Vector2(-2.4, 1.2), Vector2(-3.2, 3.0), Vector2(-3.4, 5.2), Vector2(-3.4, 7.2), Vector2(-1.7, 12.0), Vector2(-1.0, 16.5), Vector2(-0.9, 19.5), Vector2(1.5, 25.0), Vector2(1.5, 28.4)]
const NDOOR := Vector3(1.5, 1.5, 29.0)
const CHAIR := Vector3(5.0, 1.2, 33.05)
var step := ""                             # текущая сцена (для проверок)
var pressed := false


func setup(m: Node) -> void:
	main = m
	w = m.world
	v = w.village
	p = m.player
	h = m.hud
	a = m.ambience
	p.act.connect(func(): pressed = true)
	run()


func wait(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


func flat(q: Vector3) -> float:
	return Vector2(p.global_position.x - q.x, p.global_position.z - q.z).length()


# Кнопка действия появляется рядом с предметом, если смотреть в его сторону
func act(txt: String, at: Vector3, r: float) -> void:
	pressed = false
	while true:
		var d := at - p.cam.global_position
		var ok := flat(at) < r and Vector2(d.x, d.z).normalized().dot(Vector2(-p.cam.global_basis.z.x, -p.cam.global_basis.z.z).normalized()) > 0.45
		if h.act_btn.visible != ok:
			h.action(txt if ok else "")
		if ok and pressed:
			break
		pressed = false
		await get_tree().process_frame
	h.action("")
	pressed = false


# Кнопка без привязки к месту
func act_any(txt: String) -> void:
	pressed = false
	h.action(txt)
	while not pressed:
		await get_tree().process_frame
	h.action("")
	pressed = false


func until(f: Callable) -> void:
	while not f.call():
		await get_tree().process_frame


func sound(n: String, db: float) -> void:
	var s := AudioStreamPlayer.new()
	s.stream = load("res://sounds/%s.ogg" % n)
	s.volume_db = db
	add_child(s)
	s.play()
	s.finished.connect(s.queue_free)


func door_to(ang: float, dur: float, ease_t := Tween.EASE_IN_OUT) -> void:
	w.door_col.disabled = true
	var tw := create_tween()
	tw.tween_property(w.door, "rotation:y", ang, dur).set_trans(Tween.TRANS_QUAD).set_ease(ease_t)
	await tw.finished
	w.door_set(ang)
	w.door_col.disabled = false


# Игрок сам делает несколько шагов к точке и поворачивается к look
func guide(to: Vector2, look: Vector3, dur: float) -> void:
	p.frozen = true
	var here := Vector2(p.global_position.x, p.global_position.z)
	var d := look - Vector3(to.x, p.global_position.y + Player.EYE, to.y)
	var yw := atan2(-d.x, -d.z)
	dur = maxf(dur, here.distance_to(to) / 1.5)
	p.auto_to = to
	p.auto_v = here.distance_to(to) / dur * 1.35
	p.auto = true
	var tw := create_tween().set_parallel()
	tw.tween_property(p, "yaw", p.yaw + wrapf(yw - p.yaw, -PI, PI), dur * 0.85).set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "pitch", atan2(d.y, Vector2(d.x, d.z).length()), dur * 0.85).set_trans(Tween.TRANS_SINE)
	await tw.finished
	var left := 0.6
	while left > 0.0 and Vector2(p.global_position.x, p.global_position.z).distance_to(to) > 0.04:
		left -= get_process_delta_time()
		await get_tree().process_frame
	p.auto = false
	p.velocity = Vector3.ZERO


# Повернуть взгляд
func turn_to(q: Vector3, dur: float) -> void:
	var d := q - p.cam.global_position
	var tw := create_tween().set_parallel()
	tw.tween_property(p, "yaw", p.yaw + wrapf(atan2(-d.x, -d.z) - p.yaw, -PI, PI), dur).set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "pitch", atan2(d.y, Vector2(d.x, d.z).length()), dur).set_trans(Tween.TRANS_SINE)
	await tw.finished


# Наклониться (радианы) и присесть (метры)
func lean(b: float, sq: float, dur: float) -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(p, "bend", b, dur).set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "squat", sq, dur).set_trans(Tween.TRANS_SINE)
	await tw.finished


# Дверь в деревне (калитка, дом Нюры)
func swing(d: Dictionary, ang: float, dur: float, ease_t := Tween.EASE_IN_OUT) -> void:
	d.col.disabled = true
	var tw := create_tween()
	tw.tween_property(d.node, "rotation:y", ang, dur).set_trans(Tween.TRANS_QUAD).set_ease(ease_t)
	await tw.finished
	Village.set_leaf(d, ang)
	d.col.disabled = false


# Рука тянется к предмету (0 — левая, 1 — правая); at — функция, чтобы рука шла за дверью
func hand(side: int, at: Callable, kind := "bar", db := -22.0) -> void:
	p.body.reach(side, at, kind)
	sound("cloth%d" % (1 + randi() % 3), db)
	await wait(0.34)


# Ручка двери (z > 0 — снаружи, z < 0 — изнутри)
func knob(z: float) -> Vector3:
	return w.door.global_transform * Vector3(0.79, 0.99, z)


# Подойти к кровати, сесть на край, закинуть ноги и лечь
func lie_down() -> void:
	await guide(Player.STAND, Vector3(1.2, 1.7, 0.6), 0.9)
	p.yaw = wrapf(p.yaw, 0.0, TAU) - TAU       # чтобы дальше поворачиваться в нужную сторону
	p.yaw_s = p.yaw
	sound("cloth1", -14.0)
	create_tween().tween_property(p, "pitch", -0.25, 0.7)
	await bed_to(1.0, 1.25)
	a._one("creak2", BED, -10.0, 3.0)
	await wait(0.45)
	sound("cloth2", -14.0)
	p.lying = true
	var tw := create_tween().set_parallel()
	tw.tween_property(p, "yaw", -PI * 0.5, 1.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "pitch", 0.10, 1.6).set_trans(Tween.TRANS_SINE)
	await bed_to(2.0, 1.9)
	a._one("creak1", BED, -13.0, 3.0)


func bed_to(k: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(p, "bed_k", k, dur).set_trans(Tween.TRANS_SINE)
	await tw.finished


# Сразу оказаться в кровати (под затемнением): k = 1 — сидя, 2 — лёжа
func in_bed(k: float) -> void:
	p.frozen = true
	p.lying = k > 1.5
	p.place(Vector3(Player.STAND.x, World.F0 + 0.02, Player.STAND.y), -PI * 0.5 if k > 1.5 else PI)
	p.bed_k = k
	p.pitch = 0.10 if k > 1.5 else -0.32


# Откинуть одеяло, сесть, опустить ноги, встать
func get_up() -> void:
	p.frozen = true
	if w.cover.visible:
		sound("cloth3", -8.0)
		var tw := create_tween()
		tw.tween_property(w.cover, "scale:x", 0.12, 0.9).set_trans(Tween.TRANS_SINE)
		await tw.finished
		w.cover.visible = false
	p.body.release(0)
	p.body.release(1)
	if p.bed_k > 1.0:
		sound("cloth2", -12.0)
		a._one("creak1", BED, -12.0, 3.0)
		p.yaw = wrapf(p.yaw, -TAU, 0.0)
		p.yaw_s = p.yaw
		var tw := create_tween().set_parallel()
		tw.tween_property(p, "yaw", -PI, 1.5).set_trans(Tween.TRANS_SINE)
		tw.tween_property(p, "pitch", -0.45, 1.5).set_trans(Tween.TRANS_SINE)
		await bed_to(1.0, 1.7)
		p.lying = false
		await wait(0.5)
	sound("cloth1", -12.0)
	a._one("creak2", BED, -9.0, 3.0)
	create_tween().tween_property(p, "pitch", -0.05, 1.3).set_trans(Tween.TRANS_SINE)
	await bed_to(0.0, 1.35)
	p.body.snap()
	p.frozen = false


# Закрыть бабушкину дверь: рука упирается в доски, корпус налегает
func shut_door() -> void:
	await guide(Vector2(-3.22, 2.95), Vector3(-3.70, 1.80, 3.9), 0.6)
	await hand(0, func(): return w.door.global_transform * Vector3(0.66, 1.36, 0.03), "flat")
	create_tween().tween_property(p, "yaw", p.yaw + wrapf(PI - 0.12 - p.yaw, -PI, PI), 0.7).set_trans(Tween.TRANS_SINE)
	lean(0.30, 0.03, 0.6)
	a._one("door_close", DOOR, 4.0, 6.0)
	await door_to(0.0, 0.76, Tween.EASE_IN)
	p.shake = 0.35
	if beast:
		beast.visible = false
	lean(0.0, 0.0, 0.5)
	await wait(0.35)
	p.body.release(0)
	p.frozen = false


# Засов: to = 0.80 — запереть, 0.64 — открыть
func slide_bolt(to: float) -> void:
	await guide(Vector2(-3.18, 3.36), Vector3(-3.18, 1.78, 4.0), 0.5)
	lean(0.16, 0.04, 0.35)
	await hand(0, func(): return w.bolt.global_transform * Vector3(-0.05, 0.045, -0.045))
	a._one("lock", DOOR, 2.0, 5.0)
	await wait(0.33)
	create_tween().tween_property(w.bolt, "position:x", to, 0.12)
	await wait(0.6)
	lean(0.0, 0.0, 0.4)
	p.body.release(0)
	await wait(0.2)
	p.frozen = false


# Открыть бабушкину дверь изнутри: тянем на себя и отступаем
func pull_door(dur: float) -> void:
	await guide(Vector2(-3.10, 3.25), Vector3(-3.1, 1.6, 4.0), 0.4)
	lean(0.12, 0.0, 0.3)
	await hand(1 if not p.body.hold else 0, func(): return knob(-0.09))
	a._one("door_open", DOOR, -3.0, 4.0)
	lean(-0.05, 0.0, dur * 0.6)
	p.auto_to = Vector2(-2.75, 2.75)
	p.auto_v = 0.75
	p.auto = true
	get_tree().create_timer(dur * 0.62).timeout.connect(func(): p.body.release(0); p.body.release(1))
	await door_to(World.DOOR_OPEN, dur)
	p.auto = false
	lean(0.0, 0.0, 0.3)
	p.frozen = false


# Натянуть одеяло до груди: руки держат его за край
func blanket() -> void:
	var b := w.cover
	b.visible = true
	b.scale.x = 0.12
	var edge := func(s: float) -> Callable: return func(): return b.global_transform * Vector3(-1.19, 0.41, s * 0.14)
	p.body.reach(0, edge.call(-1.0), "cover")
	p.body.reach(1, edge.call(1.0), "cover")
	sound("cloth3", -8.0)
	await wait(0.3)
	sound("cloth1", -8.0)
	var tw := create_tween()
	tw.tween_property(b, "scale:x", 1.0, 1.5).set_trans(Tween.TRANS_SINE)
	await tw.finished


# Взгляд «впивается» в точку: поле зрения сужается и потом возвращается
func zoom(f: float, dur: float) -> void:
	create_tween().tween_property(p.cam, "fov", f, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func run() -> void:
	var f: String = main.story_from
	if f != "":
		h.fade(1.0, 0.1)
	if f == "":
		await day()
	if f in ["", "ночь"]:
		if f != "":
			w.door_set(World.DOOR_OPEN)
			in_bed(2.0)
		await night()
	if f in ["", "ночь", "утро2"]:
		if f == "утро2":
			w.door_set(0.0)
			w.bolt.position.x = 0.80
			in_bed(2.0)
			await blanket()
		await second_day()
	if f in ["", "ночь", "утро2", "вторая ночь"]:
		await second_night()
	await finale()


func day() -> void:
	# ---------- УТРО ----------
	step = "утро"
	main.set_tod("day")
	w.door_set(0.0)
	h.torch_state(false, false)
	await wait(2.2)
	await h.fade(0.0, 3.0)
	h.say("Наконец-то доехал. Вот он, бабушкин дом… Сколько лет я здесь не был.")
	h.goal("Подойди к дому и открой дверь")
	await act("Открыть дверь", DOOR, 1.9)
	step = "вход"
	h.goal("")
	await guide(Vector2(-3.22, 4.62), Vector3(-3.1, 1.75, 4.0), 0.6)
	await hand(1, func(): return knob(0.09))
	a._one("door_open", DOOR, -4.0, 4.0)
	lean(0.20, 0.02, 0.7)
	p.auto_to = Vector2(-3.25, 4.22)
	p.auto_v = 0.42
	p.auto = true
	get_tree().create_timer(1.15).timeout.connect(func(): p.body.release(1); lean(0.0, 0.0, 0.6))
	await door_to(World.DOOR_OPEN, 1.7)
	p.auto = false
	p.frozen = false
	await until(func(): return p.global_position.z < 3.7 and main.inside > 0.3)
	h.say("Всё как раньше. Будто бабушка только что вышла.")

	# ---------- ОСМОТР ДОМА ----------
	step = "осмотр"
	var todo := {
		"кухня": [func(): return flat(KITCHEN) < 1.9, "Печь давно остыла. Пахнет сыростью и старым деревом."],
		"портреты в зале": [func(): return flat(Vector3(-1.1, 0, 1.65)) < 1.9 and p.sees(Vector3(-1.0, 2.15, 1.65), 0.80), "Бабушка и дед… Смотрят так, будто ждали меня."],
		"спальня": [func(): return flat(BED) < 2.4, "Здесь и лягу. Кровать та же, что в детстве."],
	}
	var next_say := 0.0
	while not todo.is_empty():
		h.goal("Осмотри дом: " + ", ".join(todo.keys()))
		next_say -= get_process_delta_time()
		for k in todo.keys():
			if next_say <= 0.0 and todo[k][0].call():
				h.say(todo[k][1])
				todo.erase(k)
				next_say = 3.0
				break
		await get_tree().process_frame
	h.goal("")
	await wait(4.5)

	# ---------- ПОЗДНИЙ ВЕЧЕР ----------
	step = "вечер"
	p.frozen = true
	await h.fade(1.0, 1.6, "Поздний вечер", "Весь день разбирал бабушкины вещи")
	main.set_tod("evening")
	p.place(Vector3(0.9, World.F0 + 0.02, 0.9), PI * 0.5)
	await wait(2.6)
	p.frozen = false
	await h.fade(0.0, 2.2)
	h.say("Уже за полночь. Глаза слипаются. Пора спать.")
	h.goal("Ложись спать в спальне")
	await act("Лечь спать", BED, 1.9)
	step = "лёг"
	h.goal("")
	await lie_down()
	h.say("Как же здесь тихо…", 2.5)
	await wait(3.5)
	await h.fade(1.0, 2.2, "Третий час ночи")


func night() -> void:
	# ---------- НЕ СПИТСЯ ----------
	step = "не спится"
	main.set_tod("night")
	a.quiet = true
	w.torch_prop.visible = true
	await wait(1.5)
	await h.fade(0.0, 2.5)
	h.say("Не могу уснуть…", 2.5)
	await wait(3.0)
	a._one("dish1", KITCHEN, 0.0, 7.0)
	await wait(2.6)
	h.say("Что это?.. На кухне?", 2.8)
	await wait(3.2)
	a._one("dish2", KITCHEN, 2.0, 7.0)
	a.heart_db = -22.0
	await wait(2.8)
	h.say("Там кто-то есть. Надо посмотреть.")
	await act_any("Встать")
	step = "на кухню"
	await get_up()
	w.barrier.disabled = false
	h.goal("Иди на кухню")
	p.speed_k = 0.8
	var nx := 5.0
	while not (p.global_position.x < -1.35 and p.global_position.z < 1.1):
		nx -= get_process_delta_time()
		if nx <= 0.0:
			nx = randf_range(6.0, 9.0)
			a._one("dish1" if randf() < 0.5 else "dish2", KITCHEN, -1.0, 6.0)
		await get_tree().process_frame

	# ---------- КУХНЯ ----------
	step = "кухня"
	h.goal("")
	w.pan.visible = true
	a._one("dish3", w.pan.position, 1.0, 5.0)
	var roll := create_tween().set_parallel()
	w.pan.position.x += 0.55
	roll.tween_property(w.pan, "position:x", w.pan.position.x - 0.55, 2.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	roll.tween_property(w.pan, "rotation:x", TAU * 0.8, 2.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await wait(2.8)
	h.say("Никого. Только кастрюля на полу.")
	await wait(1.6)
	h.goal("Возьми фонарь со стола")
	await act("Взять фонарь", TORCH, 1.7)
	await guide(Vector2(-3.72, -0.72), w.torch_prop.global_position, 0.5)
	lean(0.38, 0.05, 0.45)
	await hand(1, func(): return w.torch_prop.global_position, "down")
	await wait(0.15)
	w.torch_prop.visible = false
	p.body.take(w.torch_prop.global_transform)
	p.body.release(1)
	lean(0.0, 0.0, 0.6)
	p.frozen = false
	sound("click", -18.0)
	h.goal("")

	# ---------- ГЛАЗА ----------
	step = "оглянись"
	beast = Creature.new()
	w.add_child(beast)
	beast.position = Vector3(STAND.x, w.ground(STAND.x, STAND.y), STAND.y)
	beast.look_at(Vector3(-3.4, beast.position.y, 4.0), Vector3.UP, true)
	beast.target = p.head
	beast.veil(0.0, 0.0)      # пока без фонаря — только глаза
	await wait(1.4)
	a._one("creak3", DOOR, 0.0, 6.0)
	a.heart_db = -14.0
	await wait(1.6)
	h.say("Сквозняк… Входная дверь. Я забыл её закрыть.")
	h.goal("Оглянись на входную дверь")
	var seen := 0.0
	while seen < 0.4:
		seen = seen + get_process_delta_time() if p.sees(beast.eyes_pos(), 0.90) else 0.0
		await get_tree().process_frame
	step = "глаза"
	sound("dread", -3.0)
	zoom(46.0, 2.2)
	a.heart_db = -7.0
	p.speed_k = 0.55
	h.say("Там, на улице… Это что — глаза?", 3.5)
	create_tween().tween_property(p.body, "fear", 0.6, 2.0)
	await wait(1.8)
	p.has_torch = true
	h.torch_state(false, true)
	h.goal("Включи фонарь" if DisplayServer.is_touchscreen_available() else "Включи фонарь — клавиша F")
	await until(func(): return p.on and p.sees(beast.eyes_pos() - Vector3(0, 0.5, 0), 0.90))

	# ---------- ОНО СТОИТ И СМОТРИТ ----------
	step = "существо"
	beast.veil(1.2, 0.25)
	sound("sting", 1.0)
	p.body.fear = 1.0
	create_tween().tween_property(p.body, "guard", 1.0, 0.45).set_delay(0.25)      # заслоняется рукой
	zoom(38.0, 0.35)
	a.heart_db = -3.0
	h.goal("")
	await wait(2.4)
	h.say("Высокое… чёрное… Оно стоит и смотрит прямо на меня.", 3.6)
	await wait(2.6)
	sound("breath", -10.0)
	h.goal("Закрой входную дверь!")
	zoom(68.0, 1.6)
	create_tween().tween_property(p.body, "guard", 0.0, 0.9).set_delay(1.4)
	p.speed_k = 0.9
	await act("Закрыть дверь", DOOR, 1.8)
	step = "дверь"
	h.goal("")
	await shut_door()
	h.say("Замок! Быстрее!", 2.2)
	h.goal("Запри дверь на замок")
	await act("Запереть на замок", DOOR, 2.2)
	step = "заперто"
	h.goal("")
	await slide_bolt(0.80)
	await wait(2.6)
	# тяжёлые шаги по крыльцу — и тишина
	a.heart_db = -8.0
	for i in 3:
		a._one("thud%d" % (i + 1), Vector3(-3.4, 0.6, 5.6 - i * 0.5), -3.0 + i * 2.0, 4.0)
		await wait(1.15)
	h.say("Оно за дверью…", 2.6)
	await wait(3.2)
	h.say("Тихо. Лечь под одеяло. Не шевелиться.", 3.6)
	h.goal("Вернись в кровать")
	await act("Лечь в кровать", BED, 1.9)

	step = "кровать"
	h.goal("")
	if p.on:
		p.toggle()
	p.has_torch = false
	h.torch_state(false, false)
	# фонарь — на тумбочку
	var spot := Vector3(1.18, World.F0 + 0.615, -3.66)
	await guide(Vector2(1.10, -2.95), spot, 0.8)
	lean(0.55, 0.10, 0.5)
	p.body.reach(1, func(): return spot + Vector3(0, 0.05, 0.02), "down")
	await wait(0.6)
	p.body.hold = false
	p.body.hold_k = 0.0
	w.torch_prop.global_transform = Transform3D(Basis(Vector3.UP, 2.2), spot)
	w.torch_prop.visible = true
	sound("click", -16.0)
	p.body.release(1)
	await lean(0.0, 0.0, 0.6)
	await lie_down()
	await blanket()
	await wait(0.9)
	h.say("До самого утра я слушал, как скрипит крыльцо.", 4.5)
	a._one("creak3", DOOR, 0.0, 6.0)
	await wait(5.0)
	a.heart_db = -14.0
	await h.fade(1.0, 3.0, "Утро")
	a.heart_db = -80.0
	p.body.fear = 0.0
	if beast:
		beast.queue_free()
		beast = null


# ==================== ВТОРОЙ ДЕНЬ ====================
func second_day() -> void:
	step = "утро2"
	main.set_tod("day")
	a.quiet = false
	w.barrier.disabled = true
	w.pan.visible = false
	v.claws.visible = true
	v.prints.visible = true
	await wait(1.6)
	await h.fade(0.0, 3.0)
	h.say("Утро… Тихо. Может, мне всё приснилось?")
	await wait(1.6)
	await act_any("Встать")
	step = "к двери"
	h.goal("")
	await get_up()
	h.goal("Проверь входную дверь")
	await act("Отодвинуть засов", DOOR, 2.0)
	h.goal("")
	await slide_bolt(0.64)
	p.frozen = true
	await pull_door(1.5)
	p.body.release(0)
	step = "царапины"
	await wait(0.4)
	p.frozen = true
	await turn_to(w.door.global_transform * Vector3(0.40, 1.30, 0.03), 0.9)
	sound("dread", -10.0)
	lean(0.22, 0.05, 0.8)
	await wait(0.5)
	p.body.reach(1, func(): return w.door.global_transform * Vector3(0.62, 1.32 - 0.10 * sin(p.t * 1.6), 0.03), "flat")
	h.say("Царапины. Глубокие, как от ножа… Нет. Это был не сон.", 3.6)
	await wait(3.2)
	p.body.release(1)
	await lean(0.0, 0.0, 0.6)
	p.frozen = false
	h.goal("Выйди на улицу")
	await until(func(): return p.global_position.z > 4.6)
	step = "следы"
	h.say("Следы босых ног… Они ведут через дорогу, к дому тёти Нюры.", 4.0)
	h.goal("Иди по следам к дому тёти Нюры")
	await act("Открыть калитку", Vector3(-1.0, 1.0, 17.0), 1.7)
	step = "калитка"
	await open_gate()
	var seen := {}
	while p.global_position.z < 27.2 or absf(p.global_position.x - 1.5) > 1.0:
		var q := p.global_position
		if q.z > 18.0 and not seen.has("дома"):
			seen["дома"] = true
			h.say("Соседи давно разъехались. Осталась одна тётя Нюра.", 3.4)
		elif q.z > 19.0 and not seen.has("пожар") and p.sees(Vector3(18.5, 3.6, 31.6), 0.93):
			seen["пожар"] = true
			h.say("Сгоревший дом… Бабушка никогда не говорила, что там случилось.", 3.8)
		await get_tree().process_frame

	# ---------- ДОМ ТЁТИ НЮРЫ ----------
	step = "соседка"
	h.goal("Постучи к тёте Нюре")
	await act("Постучать", NDOOR, 1.9)
	h.goal("")
	await guide(Vector2(1.62, 28.25), Vector3(1.4, 1.7, 29.0), 0.6)
	var kn := {"z": 0.0}
	var at := func(): return v.ndoor.node.global_transform * Vector3(0.52, 1.36, -0.05 - kn.z)
	await hand(1, at)
	for i in 3:
		var tw := create_tween()
		tw.tween_method(func(x: float): kn.z = x, 0.0, 0.13, 0.13)
		tw.tween_method(func(x: float): kn.z = x, 0.13, 0.0, 0.07)
		await tw.finished
		a._one("knock", NDOOR, 0.0, 4.0)
		await wait(0.10)
	p.body.release(1)
	h.say("Тётя Нюра! Вы дома?", 2.4)
	await wait(2.4)
	a._one("creak3", NDOOR, 2.0, 5.0)
	await swing(v.ndoor, Village.DOOR_OPEN, 2.6)
	p.frozen = false
	h.say("Не заперто…", 2.2)
	h.goal("Зайди в дом")
	await until(func(): return p.global_position.z > 30.2)
	step = "у Нюры"
	h.goal("Осмотрись")
	h.say("Никого. Чай на столе ещё тёплый.", 3.0)
	var pics := Vector3(4.3, 2.1, 34.9)
	var said := false
	pressed = false
	var np := v.note.global_position
	# записка на столе; по пути можно заметить портреты
	get_tree().create_timer(4.0).timeout.connect(func(): h.goal("Осмотри стол"))
	while true:
		if not said and p.sees(pics + Vector3(0, 0, -0.1), 0.93) and flat(pics) < 3.4:
			said = true
			h.say("Лица на портретах… выцарапаны.", 3.2)
		var d := np - p.cam.global_position
		if flat(np) < 1.7 and d.normalized().dot(-p.cam.global_basis.z) > 0.6:
			break
		await get_tree().process_frame
	await act("Прочитать записку", np, 1.8)
	step = "записка"
	h.goal("")
	await read_note()
	step = "прочитал"
	h.say("Голосом родных?.. Что за бред. Где же сама тётя Нюра?", 3.8)
	await wait(4.2)
	h.say("Автобус только завтра. Придётся ночевать здесь ещё раз.", 3.6)
	await wait(3.6)
	p.frozen = true
	await h.fade(1.0, 2.0, "Вторая ночь", "Боится только света")
	await wait(2.0)


func open_gate() -> void:
	h.goal("")
	await guide(Vector2(-0.85, 16.30), Vector3(-0.6, 1.1, 17.0), 0.6)
	lean(0.15, 0.03, 0.4)
	await hand(1, func(): return v.gate.node.global_transform * Vector3(1.03, 1.02, -0.05))
	a._one("gate", Vector3(-1, 1, 17), -2.0, 4.0)
	lean(0.0, 0.0, 0.8)
	p.auto_to = Vector2(-0.45, 15.75)
	p.auto_v = 0.65
	p.auto = true
	get_tree().create_timer(1.1).timeout.connect(func(): p.body.release(1))
	await swing(v.gate, Village.GATE_OPEN, 1.7)
	p.auto = false
	p.frozen = false


func read_note() -> void:
	var n := v.note
	var from := n.global_transform
	await guide(Vector2(5.72, 32.42), from.origin, 0.6)
	lean(0.32, 0.03, 0.4)
	var side := func() -> Vector3: return n.global_transform * Vector3(-0.06, 0.0, 0.07)
	await hand(0, side, "down")
	sound("paper", -10.0)
	p.body.reach(0, side, "bar")
	lean(0.05, 0.0, 0.6)
	var k := {"v": 0.0}
	var move := func():
		var c := p.cam.global_transform
		var to := Transform3D(Basis(c.basis.x, c.basis.z, -c.basis.y), c * Vector3(-0.02, -0.07, -0.34))
		n.global_transform = from.interpolate_with(to, smoothstep(0.0, 1.0, k.v))
	create_tween().tween_property(p, "pitch", -0.15, 0.7)
	var tw := create_tween()
	tw.tween_method(func(x: float): k.v = x; move.call(), 0.0, 1.0, 0.8)
	await tw.finished
	h.paper("Если ты это читаешь — меня уже нет.\n\nОно приходит ночью. Стучит в дверь и зовёт ГОЛОСОМ РОДНЫХ.\nНе открывай. Кто бы ни звал.\n\nСвета оно боится. Свети на него — и оно замрёт.\n\n— Нюра")
	pressed = false
	h.action("Положить записку")
	while not pressed:
		move.call()
		await get_tree().process_frame
	h.action("")
	pressed = false
	h.paper("")
	sound("page", -10.0)
	lean(0.25, 0.0, 0.5)
	tw = create_tween()
	tw.tween_method(func(x: float): k.v = x; move.call(), 1.0, 0.0, 0.7)
	await tw.finished
	p.body.release(0)
	await lean(0.0, 0.0, 0.5)
	p.frozen = false


# ==================== ВТОРАЯ НОЧЬ ====================
func give_torch() -> void:
	w.torch_prop.visible = false
	p.has_torch = true
	p.body.hold = true
	p.body.hold_k = 1.0
	p.set_torch(true)


func bang(pw := 1.0) -> void:
	a._one("bang", DOOR, 6.0 * pw, 7.0)
	p.shake = maxf(p.shake, 0.9 * pw)
	var tw := create_tween()
	for i in 4:
		tw.tween_property(w.door, "rotation:y", 0.030 * pw * (1 if i % 2 == 0 else 0) / (i + 1.0), 0.05)
	tw.tween_property(w.door, "rotation:y", 0.0, 0.05)


func second_night() -> void:
	step = "вторая ночь"
	h.goal("")
	main.set_tod("night")
	a.quiet = true
	w.door_set(0.0)
	w.bolt.position.x = 0.80
	Village.set_leaf(v.gate, Village.GATE_OPEN)
	Village.set_leaf(v.ndoor, Village.DOOR_OPEN)
	v.prints.visible = false
	in_bed(1.0)
	give_torch()
	await wait(0.8)
	await h.fade(0.0, 2.5)
	h.say("Дверь на засове. Фонарь в руках. Досижу так до утра.", 3.4)
	await wait(4.6)
	for i in 3:
		a._one("knock", DOOR, 3.0, 8.0)
		await wait(0.55)
	a.heart_db = -20.0
	await wait(1.6)
	h.say("Стучат…", 1.8)
	await wait(2.2)
	a._one("voice1", DOOR, 5.0, 9.0)
	h.voice("— Внучек… Открой… Холодно мне…", 5.0)
	await wait(6.2)
	h.say("Это бабушкин голос. Но бабушка умерла весной.", 3.6)
	create_tween().tween_property(p.body, "fear", 0.5, 2.0)
	await wait(2.4)
	await act_any("Встать")
	step = "к голосу"
	await get_up()
	p.speed_k = 0.8
	h.goal("Подойди к двери, но НЕ открывай")
	await until(func(): return p.global_position.x < -1.6 and p.global_position.z > 1.5)
	a.heart_db = -14.0
	a._one("voice2", DOOR, 4.0, 6.0)
	h.voice("— Открой, внучек. Я же вижу тебя.", 4.6)
	await wait(4.0)
	h.goal("Прислушайся")
	await act("Прислушаться", DOOR, 2.0)
	step = "прислушался"
	h.goal("")
	await guide(Vector2(-3.25, 3.20), Vector3(-3.42, 1.95, 4.0), 0.7)
	lean(0.20, 0.06, 0.8)
	await hand(0, func(): return w.door.global_transform * Vector3(0.36, 1.40, -0.03), "flat")
	a.heart_db = -8.0
	h.say("Тишина. Даже ветер стих…", 2.6)
	await wait(2.2)
	a._one("scratch", DOOR, -2.0, 3.0)
	await wait(3.4)
	# удар
	sound("sting", -5.0)
	bang(1.0)
	p.body.release(0)
	p.body.fear = 1.0
	a.heart_db = -3.0
	lean(-0.16, 0.05, 0.18)
	p.auto_to = Vector2(-2.95, 2.35)
	p.auto_v = 1.9
	p.auto = true
	create_tween().tween_property(p.body, "guard", 1.0, 0.25)
	for i in 3:
		await wait(0.62)
		bang(0.9)
	await wait(0.9)
	p.auto = false
	lean(0.0, 0.0, 0.8)
	create_tween().tween_property(p.body, "guard", 0.0, 0.8)
	p.frozen = false
	await wait(1.4)
	h.say("Всё стихло. Ушло?..", 2.4)
	a.heart_db = -10.0
	await wait(3.0)
	await in_the_house()


# Оно уже внутри
func in_the_house() -> void:
	step = "в доме"
	new_beast()
	beast.crawl = 1.0
	beast.stand_at(Vector3(ROUTE[0].x, World.F0, ROUTE[0].y), Vector3(-2.4, 0, 1.2))
	beast.veil(0.25, 0.0)
	a._one("dish2", KITCHEN, 0.0, 6.0)
	await wait(1.5)
	a._one("voice3", KITCHEN, 6.0, 7.0)
	h.voice("— Внучек… Я уже в доме.", 5.0)
	a.heart_db = -4.0
	v.lamp_level(1.0)
	await wait(4.8)
	h.say("В окне у тёти Нюры горит свет! Бежать туда!", 3.0)
	h.goal("Открой дверь и беги к тёте Нюре!")
	await act("Открыть дверь", DOOR, 2.1)
	step = "бегство"
	h.goal("")
	await slide_bolt(0.64)
	a._one("growl1", KITCHEN, 4.0, 6.0)
	p.frozen = true
	await pull_door(0.9)
	await chase()


func new_beast() -> void:
	if beast:
		beast.queue_free()
	beast = Creature.new()
	w.add_child(beast)
	beast.target = p.head
	beast.turn = 6.0
	var n := {"i": 0}
	beast.slap.connect(func():
		n.i = (n.i + 1 + randi() % 2) % 4
		a._one("crawl%d" % (n.i + 1), beast.global_position, 0.0, 3.0))


# длина тропы до ближайшей к точке q точки
func route_at(q: Vector2) -> float:
	var best := 1e9
	var o := 0.0
	var l := 0.0
	for i in ROUTE.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(q, ROUTE[i], ROUTE[i + 1])
		if c.distance_to(q) < best:
			best = c.distance_to(q)
			o = l + c.distance_to(ROUTE[i])
		l += (ROUTE[i + 1] as Vector2).distance_to(ROUTE[i])
	return o


func route_pos(s: float) -> Vector2:
	for i in ROUTE.size() - 1:
		var l := (ROUTE[i + 1] as Vector2).distance_to(ROUTE[i])
		if s <= l:
			return (ROUTE[i] as Vector2).lerp(ROUTE[i + 1], maxf(s, 0.0) / l)
		s -= l
	return ROUTE[-1]


# ---------- ПОГОНЯ ----------
func chase() -> void:
	while true:
		step = "погоня"
		h.goal("Беги! Если оно близко — обернись и посвети на него")
		h.say("Бежать!", 1.6)
		beast.visible = true
		beast.veil(1.0, 0.0)
		beast.crawl = 1.0
		beast_s = route_at(Vector2(beast.global_position.x, beast.global_position.z))
		p.speed_k = 1.5
		p.frozen = false
		p.body.fear = 0.8
		a.heart_db = -3.0
		a._one("scream", beast.global_position, 0.0, 6.0)
		sound("breath_run", -11.0)
		caught = false
		heat = 0.0
		chasing = true
		await until(func(): return caught or (p.global_position.z > 28.0 and absf(p.global_position.x - 1.5) < 0.9))
		chasing = false
		p.stick = Vector2.ZERO
		if not caught:
			break
		# догнало
		step = "поймало"
		p.frozen = true
		h.goal("")
		beast.shiver = 0.0
		turn_to(beast.eyes_pos(), 0.18)
		create_tween().tween_property(p.body, "guard", 1.0, 0.15)
		sound("scream", 2.0)
		p.shake = 1.4
		await wait(0.5)
		await h.fade(1.0, 0.08, "Оно догнало тебя", "Свет фонаря его останавливает")
		p.body.guard = 0.0
		a.heart_db = -20.0
		await wait(1.0)
		await act_any("Попробовать ещё раз")
		w.door_set(World.DOOR_OPEN)
		p.place(Vector3(-3.3, World.F0 + 0.02, 3.4), PI)
		p.set_torch(true)
		beast.stand_at(Vector3(ROUTE[0].x, World.F0, ROUTE[0].y), Vector3(-2.4, 0, 1.2))
		await wait(0.4)
		await h.fade(0.0, 0.6)


func _process(dt: float) -> void:
	if not chasing or beast == null:
		return
	var b := Vector2(beast.global_position.x, beast.global_position.z)
	var q := Vector2(p.global_position.x, p.global_position.z)
	var dist := b.distance_to(q)
	var lit := p.on and dist < 17.0 and (p.sees(beast.eyes_pos(), 0.87) or p.sees(beast.global_position + Vector3(0, 0.7, 0), 0.87))
	beast.shiver = move_toward(beast.shiver, 1.0 if lit else 0.0, dt * 6.0)
	if lit:
		if heat == 0.0:
			a._one("growl2", beast.global_position, 2.0, 5.0)
		heat += dt
		if heat > 2.6:      # фонарь мигает: долго его не удержать
			heat = 0.0
			p.set_torch(false)
			sound("click", -8.0)
			if beast_s < 60.0:
				h.say("Батарейки садятся!", 1.6)
			get_tree().create_timer(0.8).timeout.connect(func():
				if step == "погоня" and not p.on:
					p.set_torch(true))
		return
	heat = maxf(heat - dt * 0.6, 0.001) if heat > 0.0 else 0.0
	if heat <= 0.002:
		heat = 0.0
	var sp := 2.2 if dist < 3.0 else (3.8 if dist > 9.0 else 2.8)      # игрок бежит 2,6 м/с
	var to: Vector2
	var ps := route_at(q)
	if dist < 2.6 and p.global_position.z > 4.5:
		to = q
		beast_s = route_at(b)
	else:
		beast_s = minf(beast_s + sp * dt, ps - 0.4 if ps > beast_s else beast_s)
		to = route_pos(beast_s)
		sp *= 1.35
	var d := to - b
	if d.length() > 0.01:
		var nb := b + d.normalized() * minf(d.length(), sp * dt)
		var pos := Vector3(nb.x, beast.global_position.y, nb.y)
		pos.y = lerpf(pos.y, beast._floor(pos), 1.0 - exp(-dt * 12.0))
		beast.global_position = pos
		var face := q - nb if dist < 4.0 else d
		beast.rotation.y = lerp_angle(beast.rotation.y, atan2(face.x, face.y), 1.0 - exp(-dt * 7.0))
	if dist < 1.15 and absf(beast.global_position.y - p.global_position.y) < 1.2:
		caught = true


# ==================== ДОМ НЮРЫ: КОНЕЦ ====================
func finale() -> void:
	if main.story_from == "финал":
		main.set_tod("night")
		a.quiet = true
		Village.set_leaf(v.ndoor, Village.DOOR_OPEN)
		new_beast()
		beast.stand_at(Vector3(1.5, 0.05, 24.0), Vector3(1.5, 0, 30))
		beast.crawl = 1.0
		p.place(Vector3(1.5, 0.45, 28.2), PI)
		give_torch()
		v.lamp_level(1.0)
		await h.fade(0.0, 0.5)
	step = "спасся"
	h.goal("")
	v.granny.visible = true
	p.speed_k = 1.0
	await guide(Vector2(1.85, 30.55), Vector3(1.9, 1.7, 33.0), 0.9)
	# захлопнуть дверь и налечь на неё
	await turn_to(v.ndoor.node.global_transform * Vector3(0.7, 1.4, 0), 0.35)
	await hand(0, func(): return v.ndoor.node.global_transform * Vector3(0.72, 1.32, -0.03 if v.ndoor.node.rotation.y < -1.0 else 0.04), "flat", -16.0)
	turn_to(Vector3(1.6, 1.8, 29.0), 0.55)
	a._one("door_close", NDOOR, 4.0, 6.0)
	p.auto_to = Vector2(1.72, 29.78)
	p.auto_v = 1.3
	p.auto = true
	lean(0.35, 0.04, 0.4)
	await swing(v.ndoor, 0.0, 0.5, Tween.EASE_IN)
	beast.visible = false
	p.shake = 0.5
	a._one("lock", NDOOR, 3.0, 5.0)
	p.body.release(0)
	await hand(0, func(): return v.nbolt.global_transform * Vector3(-0.05, 0.03, 0.045))
	create_tween().tween_property(v.nbolt, "position:x", 0.80, 0.12)
	await wait(0.4)
	p.auto = false
	for i in 2:
		a._one("bang", NDOOR, 5.0, 7.0)
		p.shake = 0.9
		var tw := create_tween()
		tw.tween_property(v.ndoor.node, "rotation:y", -0.03, 0.05)
		tw.tween_property(v.ndoor.node, "rotation:y", 0.0, 0.12)
		await wait(0.8)
	p.body.release(0)
	lean(0.0, 0.0, 0.7)
	sound("gasp", -10.0)
	await wait(1.2)
	a.heart_db = -12.0
	p.body.fear = 0.4
	h.say("Успел… Успел.", 2.0)
	await wait(2.2)
	await turn_to(CHAIR, 1.3)
	p.frozen = false
	step = "Нюра"
	p.speed_k = 0.7
	h.say("Тётя Нюра! Там, за дверью… Тётя Нюра?", 3.4)
	h.goal("Подойди к тёте Нюре")
	await until(func(): return flat(CHAIR) < 2.0)
	step = "голос"
	h.goal("")
	p.frozen = true
	turn_to(CHAIR, 0.9)
	await wait(1.0)
	a._one("voice4", CHAIR, 5.0, 6.0)
	h.voice("— Дверь запер, внучек?", 3.4)
	await wait(3.6)
	a.heart_db = -6.0
	h.say("Это не её голос… Это голос бабушки.", 3.0)
	await wait(3.2)
	# лампа гаснет
	for i in 7:
		v.lamp_level(0.15 if i % 2 == 0 else 0.9 - i * 0.08)
		await wait(randf_range(0.05, 0.17))
	sound("lamp_out", -4.0)
	v.lamp_level(0.0)
	if p.on:
		p.set_torch(false)
	v.granny.visible = false
	step = "темно"
	a.heart_db = -3.0
	await wait(2.4)
	a._one("creak5", CHAIR, 0.0, 4.0)
	h.torch_state(false, true)
	h.goal("Включи фонарь" if DisplayServer.is_touchscreen_available() else "Включи фонарь — клавиша F")
	await until(func(): return p.on)
	step = "пусто"
	h.goal("")
	h.say("Её нет…", 2.0)
	# оно за спиной
	new_beast()
	beast.crawl = 0.0
	beast.hunch = 1.0
	beast.turn = 12.0
	beast.veil(0.7, 0.0)      # вблизи видна серая сухая кожа
	await wait(2.0)
	put_behind()
	a._one("voice5", beast.global_position + Vector3(0, 1.4, 0), 7.0, 5.0)
	h.voice("— Вот и умница. Теперь мы вдвоём.", 6.0)
	await wait(1.2)
	h.goal("Обернись")
	var left := 7.0
	while left > 0.0 and not p.sees(beast.eyes_pos(), 0.80):
		left -= get_process_delta_time()
		await get_tree().process_frame
	step = "лицом к лицу"
	h.goal("")
	if not p.on:
		p.set_torch(true)
	turn_to(beast.eyes_pos(), 0.22)
	await wait(0.75)
	# бросок: взгляд не оторвать от лица
	sound("scream", 4.0)
	p.shake = 1.5
	create_tween().tween_property(p.body, "guard", 1.0, 0.18)
	lean(-0.22, 0.05, 0.2)
	zoom(52.0, 0.4)
	beast.grab_at = p.cam.global_position
	var tw := create_tween().set_parallel()
	tw.tween_property(beast, "grab", 1.0, 0.30)
	var go := (p.global_position - beast.global_position) * 0.42
	tw.tween_property(beast, "global_position", beast.global_position + Vector3(go.x, 0, go.z), 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var left2 := 0.62
	while left2 > 0.0:
		left2 -= get_process_delta_time()
		var d := beast.eyes_pos() - p.cam.global_position
		if d.length() > 0.25:
			p.yaw = lerp_angle(p.yaw, atan2(-d.x, -d.z), 0.35)
			p.pitch = lerpf(p.pitch, clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.0, 1.0), 0.35)
		await get_tree().process_frame
	p.shake = 1.5
	await h.fade(1.0, 0.05)
	p.frozen = true
	a.heart_db = -80.0
	step = "конец"
	await wait(2.6)
	await h.fade(1.0, 0.1, "Конец", "Утром в доме тёти Нюры никого не нашли.\nДверь была заперта изнутри.")
	await wait(2.0)
	await act_any("Начать сначала")
	get_tree().reload_current_scene()


# Поставить существо за спиной игрока, не залезая в стены
func put_behind() -> void:
	var c := Vector2(p.global_position.x, p.global_position.z)
	var bk := Vector2(sin(p.yaw), cos(p.yaw))
	var best := c
	for i in 24:      # сначала прямо за спиной, потом всё дальше в стороны
		var an := (i + 1) / 2 * 0.2 * (1 if i % 2 else -1)
		var q := c + bk.rotated(an) * 1.65
		if q.x > 0.7 and q.x < 5.7 and q.y > 30.4 and q.y < 34.4 and not (q.x < 2.2 and q.y > 32.9) and q.distance_to(Vector2(5.0, 33.05)) > 0.5:
			best = q
			break
	beast.stand_at(Vector3(best.x, World.NF, best.y), p.global_position)
	beast.yaw = 0.0
