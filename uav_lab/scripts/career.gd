extends RefCounted
## Карьера: деньги компании, проекты, требования и сохранение

const P := preload("res://scripts/parts.gd")
const R := preload("res://scripts/price.gd")
const SAVE := "user://career.json"
const START := 35000      # и нижняя граница: ниже поддержит фонд, чтобы игра не зашла в тупик

## Проекты. need: требования к аппарату (проверяются в ангаре), tasks: программа показа.
## Точки заданы как [вбок, высота над землёй, вперёд] в метрах от старта.
const JOBS := [
	{"id": "race", "n": "Первый показ", "who": "Клуб дрон-рейсинга", "budget": 35000, "invest": 90000, "limit": 150,
		"text": "Клуб ищет недорогой скоростной дрон для школьной лиги. Денег мало, зато интерес большой.",
		"need": [["lift", 0], ["vtop", 90]], "env": {"tod": 16.5, "wind": 2.0, "gust": 20},
		"tasks": [{"t": "alt", "v": 5}, {"t": "ring", "p": [0, 7, 40], "r": 5}, {"t": "ring", "p": [22, 10, 76], "r": 5}, {"t": "ring", "p": [-4, 13, 112], "r": 5}, {"t": "speed", "v": 55}, {"t": "ring", "p": [-26, 9, 72], "r": 5}, {"t": "land"}]},
	{"id": "farm", "n": "Глаз фермера", "who": "Агрохолдинг «Колос»", "budget": 45000, "invest": 130000, "limit": 200,
		"text": "Нужен спокойный коптер для осмотра полей: долго висит, не дёргается, не пугает коров.",
		"need": [["lift", 0], ["time", 20], ["noload", 0]], "env": {"tod": 10.0, "wind": 3.5, "gust": 30},
		"tasks": [{"t": "alt", "v": 15}, {"t": "hover", "p": [30, 15, 60], "v": 6}, {"t": "hover", "p": [-25, 20, 110], "v": 6}, {"t": "ring", "p": [0, 12, 40], "r": 6}, {"t": "land"}]},
	{"id": "post", "n": "Посылка в деревню", "who": "Служба доставки «Тропа»", "budget": 60000, "invest": 180000, "limit": 200,
		"text": "Дорог нет, а лекарства нужны. Сбрось учебный груз точно на отметку и вернись.",
		"need": [["cargo", 1.0]], "env": {"tod": 13.0, "wind": 4.0, "gust": 30},
		"tasks": [{"t": "alt", "v": 12}, {"t": "drop", "p": [6, 0, 125], "r": 14}, {"t": "land"}]},
	{"id": "patrol", "n": "Дальний дозор", "who": "Лесная охрана", "budget": 90000, "invest": 260000, "limit": 260,
		"text": "Пожары замечают слишком поздно. Покажи аппарат, который обходит большой участок и долго не садится.",
		"need": [["time", 60]], "env": {"tod": 8.0, "wind": 5.0, "gust": 35},
		"tasks": [{"t": "alt", "v": 50}, {"t": "ring", "p": [60, 60, 260], "r": 18}, {"t": "ring", "p": [170, 80, 480], "r": 18}, {"t": "ring", "p": [-60, 80, 600], "r": 18}, {"t": "ring", "p": [-120, 60, 300], "r": 18}, {"t": "land"}]},
	{"id": "range", "n": "Учебные стрельбы", "who": "Полигон испытаний", "budget": 120000, "invest": 350000, "limit": 220,
		"text": "Полигону нужны аппараты, которые поражают старую технику. Уничтожь две любые мишени. Удобнее всего сбрасывать несколько зарядов.",
		"need": [["armed", 0]], "env": {"tod": 15.0, "wind": 4.0, "gust": 35},
		"tasks": [{"t": "alt", "v": 12}, {"t": "hit", "v": 1}, {"t": "hit", "v": 2}]},
	{"id": "storm", "n": "Спасатели и шторм", "who": "Горно-спасательная служба", "budget": 180000, "invest": 520000, "limit": 240,
		"text": "Ветер 11 метров в секунду, вечер, два лагеря ждут груз. Слабый аппарат просто унесёт.",
		"need": [["lift", 0], ["cargo", 3.0], ["bombs", 2]], "env": {"tod": 18.6, "wind": 11.0, "gust": 70, "cloud": 90, "fog": 35},
		"tasks": [{"t": "alt", "v": 12}, {"t": "drop", "p": [-20, 0, 105], "r": 14}, {"t": "drop", "p": [18, 0, 150], "r": 14}, {"t": "land"}]},
	{"id": "hybrid", "n": "Изобретатель", "who": "Фонд «Новый полёт»", "budget": 200000, "invest": 650000, "limit": 260,
		"text": "Фонд платит только за новое. Собери из деталей свой гибрид: взлёт как у коптера, полёт на крыле.",
		"need": [["custom", 0], ["vtol", 0]], "env": {"tod": 17.5, "wind": 3.0, "gust": 25},
		"tasks": [{"t": "hover", "p": [0, 14, 12], "v": 5}, {"t": "wing", "v": 3}, {"t": "ring", "p": [20, 30, 240], "r": 16}, {"t": "ring", "p": [90, 40, 420], "r": 18}, {"t": "ring", "p": [-40, 30, 260], "r": 18}, {"t": "land"}]},
	{"id": "heavy", "n": "Тяжеловес", "who": "Нефтяники Севера", "budget": 420000, "invest": 1200000, "limit": 260,
		"text": "Вертолёт дорог. Нужен беспилотник, который возит по 15 килограммов и ставит груз на площадку.",
		"need": [["lift", 0], ["cargo", 15.0], ["bombs", 2]], "env": {"tod": 12.0, "wind": 6.0, "gust": 40, "temp": -15},
		"tasks": [{"t": "alt", "v": 15}, {"t": "drop", "p": [0, 0, 95], "r": 12}, {"t": "drop", "p": [-12, 0, 160], "r": 12}, {"t": "land"}]},
	{"id": "fast", "n": "Быстрее ветра", "who": "Авиазавод «Комета»", "budget": 900000, "invest": 3000000, "limit": 200,
		"text": "Завод ищет скоростную мишень. 350 км/ч на глазах у комиссии, или разговора не будет.",
		"need": [["vtop", 380]], "env": {"tod": 19.2, "wind": 4.0, "gust": 30, "cloud": 60},
		"tasks": [{"t": "alt", "v": 40}, {"t": "ring", "p": [0, 60, 350], "r": 28}, {"t": "speed", "v": 350}, {"t": "ring", "p": [0, 70, 150], "r": 40}]},
]

const WHO := [
	{"n": "Вера Климова", "r": "банкир", "suit": Color(.32, .06, .12), "hair": Color(.25, .12, .05), "like": "Считает деньги: смета, сроки, целый аппарат"},
	{"n": "Олег Дорн", "r": "инженер", "suit": Color(.12, .16, .24), "hair": Color(.5, .5, .5), "like": "Ценит плавный полёт и надёжность"},
	{"n": "Тимур Сафин", "r": "продюсер", "suit": Color(.75, .55, .12), "hair": Color(.04, .04, .05), "like": "Хочет зрелища: скорость и темп"},
]

static func fresh() -> Dictionary: return {"money": START, "done": {}, "log": [], "d": {}}

static func read() -> Dictionary:
	var c := fresh()
	if FileAccess.file_exists(SAVE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if j is Dictionary:
			if j.get("money") is float: c.money = int(j.money)
			if j.get("done") is Dictionary: c.done = j.done
			if j.get("log") is Array: c.log = j.log
			if j.get("d") is Dictionary: c.d = j.d
	return c

static func write(c: Dictionary) -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(c))

static func open_jobs(c: Dictionary) -> int: # сколько проектов доступно
	var n := 1
	for i in JOBS.size():
		if c.done.has(JOBS[i].id): n = maxi(n, i + 2)
	return mini(n, JOBS.size())

static func budget(c: Dictionary, job: Dictionary) -> int: return mini(int(c.money), int(job.budget))

## Сколько дадут: повторный показ приносит половину
static func prize(c: Dictionary, job: Dictionary) -> int: return int(job.invest) / 2 if c.done.has(job.id) else int(job.invest)

## Первый аппарат новичка: дешёвый и слабоватый, его надо улучшить
static func starter() -> Dictionary:
	var d := P.defaults()
	d.merge({"kv": 1400, "st_d": 18, "st_h": 5, "esc": 20, "pd": 5.0, "pp": 2.6, "pb": 2, "mat": 1, "arm": 6, "s": 4, "mah": 1300, "c": 50, "wh": 0, "cam": 1, "vtx": 200, "c1": 3, "c2": 1, "c3": 0}, true)
	return d

static func need_text(q: Array) -> String:
	match q[0]:
		"lift": return "Взлетает вертикально и умеет висеть"
		"vtop": return "Скорость от %d км/ч" % q[1]
		"time": return "Время полёта от %d мин" % q[1]
		"noload": return "Без заряда"
		"cargo": return "Учебный груз на сброс, от %s кг всего" % String.num(q[1], 1)
		"bombs": return "Не меньше %d грузов" % q[1]
		"armed": return "Боевой заряд на борту"
		"custom": return "«Своя схема», собранная из деталей"
		"vtol": return "Гибрид: моторы вверх, мотор вперёд и крыло"
	return ""

static func need_ok(q: Array, d: Dictionary, s: Dictionary) -> bool:
	match q[0]:
		"lift": return not s.plane and s.twr > 1.2
		"vtop": return s.vtop * 3.6 >= q[1]
		"time": return s.time >= q[1] * 60.0
		"noload": return s.whn == 0
		"cargo": return s.whn > 0 and int(d.wh) == 1 and int(d.deliv) == 1 and s.whn * d.wh_m >= q[1] - 0.001
		"bombs": return s.whn >= q[1]
		"armed": return s.whn > 0 and int(d.wh) >= 2
		"custom": return int(d.frame) == P.CUSTOM
		"vtol": return s.cls == "vtol"
	return true

static func task_text(t: Dictionary) -> String:
	match t.t:
		"alt": return "Набери высоту %d м" % t.v
		"ring": return t.get("n", "Пройди через кольцо")
		"speed": return "Разгонись до %d км/ч" % t.v
		"hover": return "Зависни в сфере на %d с" % t.v
		"drop": return "Сбрось груз на отметку"
		"hit": return "Уничтожь мишень: %d" % t.v
		"wing": return "Перейди на крыло и лети %d с" % t.v
		"land": return "Сядь у старта"
	return ""

## Итог показа. f — что произошло в полёте, pitch — доверие после разговора
static func judge(f: Dictionary, pitch: Array) -> Array:
	var q: float = f.done
	var safe := 0.0 if f.crash else 1.0
	var sc := [
		q * (35.0 + 30.0 * f.eco + 15.0 * safe + 20.0 * f.time),
		q * (30.0 + 45.0 * f.smooth + 25.0 * safe),
		q * (35.0 + 45.0 * f.style + 20.0 * f.time) * (0.75 + 0.25 * safe)]
	var say := [
		["Дороговато, и отдача неясна. Я пас.", "Цифры сходятся. Я в деле!", "Разбитый аппарат в банк не принесёшь. Нет."],
		["Сыро. Доработайте и возвращайтесь.", "Летает чисто, сделано с умом. Поддержу.", "Он упал. Инженер за такое не платит."],
		["Скучно! Где скорость?", "Вот это шоу! Беру долю!", "Бабах был эффектный, но не такой. Нет."]]
	var part := ["Часть программы я так и не увидела. Рано вкладываться.", "Программа не выполнена. Доработайте и возвращайтесь.", "И это всё? Я ждал финала!"]
	var out := []
	for i in 3:
		var v: float = clampf(sc[i] + pitch[i], 0, 100)
		var yes := v >= 60.0
		out.append({"score": v, "yes": yes, "say": say[i][1] if yes else (say[i][2] if f.crash else (part[i] if q < 1.0 else say[i][0]))})
	return out
