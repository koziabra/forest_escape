class_name Story
extends Node
# Сюжет: утро у бабушки → поздний вечер → звуки на кухне → глаза за дверью → засов → кровать.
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
var step := ""                             # текущая сцена (для проверок)
var pressed := false


func setup(m: Node) -> void:
	main = m
	w = m.world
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


# Плавно поставить игрока на место и повернуть к точке
func guide(to: Vector2, look: Vector3, dur: float) -> void:
	p.frozen = true
	var d := look - Vector3(to.x, p.global_position.y + Player.EYE, to.y)
	var yw := atan2(-d.x, -d.z)
	var tw := create_tween().set_parallel()
	tw.tween_property(p, "global_position", Vector3(to.x, p.global_position.y, to.y), dur).set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "yaw", p.yaw + wrapf(yw - p.yaw, -PI, PI), dur * 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "pitch", atan2(d.y, Vector2(d.x, d.z).length()), dur * 0.8).set_trans(Tween.TRANS_SINE)
	await tw.finished


func lie_down() -> void:
	p.lying = true
	var tw := create_tween().set_parallel()
	tw.tween_property(p, "yaw", p.yaw + wrapf(-PI * 0.5 - p.yaw, -PI, PI), 1.3).set_trans(Tween.TRANS_SINE)
	tw.tween_property(p, "pitch", 0.32, 1.3).set_trans(Tween.TRANS_SINE)
	a._one("creak2", BED, -10.0, 3.0)
	await tw.finished


# Взгляд «впивается» в точку: поле зрения сужается и потом возвращается
func zoom(f: float, dur: float) -> void:
	create_tween().tween_property(p.cam, "fov", f, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func run() -> void:
	if main.story_from != "ночь":
		await day()
	else:
		w.door_set(World.DOOR_OPEN)
		p.global_position = Vector3(0.9, World.F0 + 0.02, -2.4)
		h.fade(1.0, 0.1)
		await lie_down()
	await night()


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
	a._one("door_open", DOOR, -4.0, 4.0)
	h.goal("")
	if p.global_position.z < 5.4:
		await guide(Vector2(-3.4, 5.0), DOOR, 0.5)
	await door_to(World.DOOR_OPEN, 1.7)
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
	a._one("creak1", BED, -12.0, 3.0)
	p.global_position = Vector3(0.35, World.F0 + 0.02, -2.45)
	p.reset_physics_interpolation()
	p.lying = false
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
	w.torch_prop.visible = false
	sound("click", -14.0)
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
	await wait(1.8)
	p.has_torch = true
	h.torch_state(false, true)
	h.goal("Включи фонарь" if DisplayServer.is_touchscreen_available() else "Включи фонарь — клавиша F")
	await until(func(): return p.on and p.sees(beast.eyes_pos() - Vector3(0, 0.5, 0), 0.90))

	# ---------- ОНО СТОИТ И СМОТРИТ ----------
	step = "существо"
	beast.veil(1.0, 0.25)
	sound("sting", 1.0)
	zoom(38.0, 0.35)
	a.heart_db = -3.0
	h.goal("")
	await wait(2.4)
	h.say("Высокое… чёрное… Оно стоит и смотрит прямо на меня.", 3.6)
	await wait(2.6)
	sound("breath", -10.0)
	h.goal("Закрой входную дверь!")
	zoom(68.0, 1.6)
	p.speed_k = 0.9
	await act("Закрыть дверь", DOOR, 1.8)
	step = "дверь"
	h.goal("")
	await guide(Vector2(-3.15, 2.62), Vector3(-3.5, 1.95, 4.0), 0.6)
	a._one("door_close", DOOR, 4.0, 6.0)
	await door_to(0.0, 0.76, Tween.EASE_IN)
	beast.visible = false
	p.frozen = false
	h.say("Замок! Быстрее!", 2.2)
	h.goal("Запри дверь на замок")
	await act("Запереть на замок", DOOR, 2.2)
	step = "заперто"
	a._one("lock", DOOR, 2.0, 5.0)
	h.goal("")
	await wait(0.33)
	var tw := create_tween()
	tw.tween_property(w.bolt, "position:x", 0.80, 0.12)
	await wait(2.6)
	# тяжёлые шаги по крыльцу — и тишина
	a.heart_db = -8.0
	for i in 3:
		a._one("knock", Vector3(-3.4, 0.6, 5.6 - i * 0.5), -3.0 + i * 2.0, 4.0)
		await wait(1.15)
	h.say("Оно за дверью…", 2.6)
	await wait(3.2)
	h.say("Тихо. Лечь под одеяло. Не шевелиться.", 3.6)
	h.goal("Вернись в кровать")
	await act("Лечь в кровать", BED, 1.9)

	# ---------- КОНЕЦ ----------
	step = "кровать"
	h.goal("")
	if p.on:
		p.toggle()
	p.has_torch = false
	h.torch_state(false, false)
	await lie_down()
	await wait(1.5)
	h.say("До самого утра я слушал, как скрипит крыльцо.", 4.5)
	a._one("creak3", DOOR, 0.0, 6.0)
	await wait(5.0)
	a.heart_db = -14.0
	await h.fade(1.0, 3.5, "Конец")
	a.heart_db = -80.0
	step = "конец"
	await wait(1.5)
	await act_any("Начать сначала")
	get_tree().reload_current_scene()
