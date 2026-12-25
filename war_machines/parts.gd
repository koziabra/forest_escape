extends RefCounted
## Каталог деталей: параметры (СИ: кг, Вт, Н, м) и внешний вид.
## Сетка: 1 клетка = 1 метр. Вперёд — это -Z, вправо +X.

const CATS := ["Корпус", "Ходовая", "Двигатели", "Авиация", "Оружие"]

## mass — масса, brk — скорость удара (м/с), при которой деталь отрывается,
## vol — вытесняемый объём (м³) для плавучести, cd — обтекаемость спереди.
const T := {
	"cockpit": {name = "Кабина", cat = 0, mass = 250.0, brk = 13.0, vol = 0.8, cd = 0.25, info = "Обязательна. Место водителя, одна на машину"},
	"frame": {name = "Рама", cat = 0, mass = 160.0, brk = 10.0, vol = 0.25, cd = 0.9, info = "Лёгкий стальной каркас"},
	"armor": {name = "Броня", cat = 0, mass = 900.0, brk = 18.0, vol = 0.95, cd = 0.9, info = "Тяжёлый бронеблок, самый прочный"},
	"wedge": {name = "Скос брони", cat = 0, mass = 500.0, brk = 17.0, vol = 0.5, cd = 0.35, rots = 8, info = "Наклонная броня, меньше сопротивление"},
	"alu": {name = "Фюзеляж", cat = 0, mass = 70.0, brk = 9.0, vol = 0.9, cd = 0.6, info = "Алюминий: для самолётов и вертолётов"},
	"nose": {name = "Обтекатель", cat = 0, mass = 40.0, brk = 8.0, vol = 0.4, cd = 0.12, rots = 4, info = "Конус: сильно снижает сопротивление воздуха"},
	"ponton": {name = "Поплавок", cat = 0, mass = 45.0, brk = 9.0, vol = 1.0, cd = 0.5, info = "Пустой внутри, держит на воде почти тонну"},
	"track": {name = "Гусеница", cat = 1, mass = 380.0, brk = 15.0, vol = 0.15, cd = 0.8, info = "Ставь в ряд по бокам. Поворот разницей тяги бортов"},
	"wheel": {name = "Колесо", cat = 1, mass = 110.0, brk = 11.0, vol = 0.25, cd = 0.6, info = "Ведущее колесо с подвеской"},
	"wheel_s": {name = "Рулевое колесо", cat = 1, mass = 120.0, brk = 11.0, vol = 0.25, cd = 0.6, info = "Ведущее и поворачивается"},
	"gear": {name = "Шасси", cat = 1, mass = 50.0, brk = 9.0, vol = 0.1, cd = 0.3, info = "Лёгкое колесо для самолёта, без привода, рулит на малой скорости"},
	"diesel": {name = "Дизель", cat = 2, mass = 1500.0, brk = 14.0, vol = 0.6, cd = 0.9, power = 600000.0, info = "Танковый мотор для гусениц, колёс и гребных винтов"},
	"motor": {name = "Лёгкий мотор", cat = 2, mass = 450.0, brk = 12.0, vol = 0.5, cd = 0.9, power = 180000.0, info = "Для лёгкой техники"},
	"screw": {name = "Гребной винт", cat = 2, mass = 120.0, brk = 10.0, vol = 0.2, cd = 0.7, info = "Тяга в воде, руль встроен. Ставь на корму, нужен мотор"},
	"prop": {name = "Авиавинт", cat = 3, mass = 650.0, brk = 9.0, vol = 0.4, cd = 0.25, rots = 4, info = "Поршневой мотор с винтом. Мощность, лопасти, диаметр и шаг настраиваются"},
	"jet": {name = "Реактивный", cat = 3, mass = 1100.0, brk = 10.0, vol = 0.4, cd = 0.4, rots = 4, info = "Медленно набирает обороты и много ест. Есть форсаж"},
	"wing": {name = "Крыло", cat = 3, mass = 160.0, brk = 8.0, vol = 0.6, cd = 0.05, info = "Подъёмная сила зависит от угла атаки, есть срыв. Элероны встроены"},
	"stab": {name = "Стабилизатор", cat = 3, mass = 45.0, brk = 8.0, vol = 0.1, cd = 0.05, info = "Горизонтальный хвост: руль высоты"},
	"fin": {name = "Киль", cat = 3, mass = 45.0, brk = 8.0, vol = 0.1, cd = 0.05, info = "Вертикальный хвост: руль направления"},
	"rotor": {name = "Несущий винт", cat = 3, mass = 800.0, brk = 10.0, vol = 0.3, cd = 0.6, info = "Поднимает около 7 т. Крутит корпус: нужен хвостовой винт или второй несущий"},
	"tail": {name = "Хвостовой винт", cat = 3, mass = 70.0, brk = 8.0, vol = 0.1, cd = 0.4, info = "Гасит вращение вертолёта. Ставь подальше назад"},
	"turret": {name = "Башня", cat = 4, mass = 6500.0, brk = 19.0, vol = 1.5, cd = 0.7, info = "3×3 клетки, ставь на крышу. Мощная отдача"},
	"auto": {name = "Автопушка", cat = 4, mass = 800.0, brk = 13.0, vol = 0.4, cd = 0.6, info = "Малая башня, скорострельная"},
	"mg": {name = "Пулемёт", cat = 4, mass = 60.0, brk = 9.0, vol = 0.1, cd = 0.3, rots = 4, info = "Неподвижный, стреляет вперёд"},
	"rockets": {name = "Блок ракет", cat = 4, mass = 250.0, brk = 9.0, vol = 0.2, cd = 0.4, rots = 4, info = "Неуправляемые ракеты: число и калибр на выбор"},
	"lamp": {name = "Фара", cat = 0, mass = 15.0, brk = 7.0, vol = 0.02, cd = 0.1, rots = 4, info = "Светит вперёд, пригодится ночью"},
	"tube": {name = "Цилиндр", cat = 0, mass = 90.0, brk = 11.0, vol = 0.4, cd = 0.5, rots = 4, info = "Декор: труба, бочка, балка. Меняй размеры как хочешь"},
	"bomb": {name = "Бомба", cat = 4, mass = 250.0, brk = 9.0, vol = 0.15, cd = 0.25, info = "Подвесь снизу, сбрасывай в полёте"},
}

## Настройки деталей: [ключ, название, мин, макс, шаг, по умолчанию, единица] или [ключ, название, [варианты], по умолчанию]
const DIM := [["sx", "Ширина", 0.1, 1.5, 0.05, 1.0, "м"], ["sy", "Высота", 0.1, 1.5, 0.05, 1.0, "м"], ["sz", "Длина", 0.1, 1.5, 0.05, 1.0, "м"], ["ox", "Сдвиг вбок", -0.5, 0.5, 0.05, 0.0, "м"], ["oy", "Сдвиг вверх", -0.5, 0.5, 0.05, 0.0, "м"], ["oz", "Сдвиг назад", -0.5, 0.5, 0.05, 0.0, "м"], ["pit", "Наклон", -60, 60, 1, 0, "°"]]
const METAL := ["met", "Материал", ["Сталь", "Алюминий", "Композит"], 0]
const PARAMS := {
	"cockpit": [["arm", "Броня", 2, 300, 1, 15, "мм"]],
	"frame": [],
	"armor": [["arm", "Толщина брони", 5, 400, 5, 70, "мм"], METAL],
	"wedge": [["arm", "Толщина брони", 5, 400, 5, 45, "мм"], METAL],
	"alu": [["arm", "Обшивка", 1, 20, 0.5, 2, "мм"]],
	"nose": [["arm", "Обшивка", 1, 20, 0.5, 2, "мм"]],
	"ponton": [],
	"tube": [["arm", "Стенка", 1, 60, 1, 5, "мм"]],
	"lamp": [["lum", "Яркость", 1, 20, 0.5, 8, ""], ["ang", "Угол луча", 10, 70, 1, 32, "°"]],
	"track": [["w", "Ширина ленты", 0.3, 0.95, 0.05, 0.6, "м"], ["r", "Радиус катка", 0.25, 0.48, 0.01, 0.4, "м"], ["trav", "Ход подвески", 0.1, 0.6, 0.05, 0.35, "м"], ["k", "Жёсткость", 0.4, 3.0, 0.1, 1.0, "×"], ["c", "Амортизаторы", 0.1, 2.0, 0.05, 0.55, ""]],
	"wheel": [["r", "Радиус", 0.3, 0.95, 0.05, 0.55, "м"], ["w", "Ширина", 0.15, 0.9, 0.05, 0.42, "м"], ["tyre", "Протектор", ["Универсальный", "Шоссе", "Грязь"], 0], ["drv", "Привод", ["Нет", "Да"], 1], ["str", "Угол поворота", -45, 45, 1, 0, "°"], ["trav", "Ход подвески", 0.1, 0.8, 0.05, 0.45, "м"], ["k", "Жёсткость", 0.4, 3.0, 0.1, 1.0, "×"], ["c", "Амортизаторы", 0.1, 2.0, 0.05, 0.55, ""]],
	"gear": [["r", "Радиус", 0.2, 0.7, 0.05, 0.35, "м"], ["w", "Ширина", 0.1, 0.5, 0.05, 0.2, "м"], ["trav", "Ход стойки", 0.1, 0.8, 0.05, 0.45, "м"], ["k", "Жёсткость", 0.4, 3.0, 0.1, 1.0, "×"], ["c", "Амортизаторы", 0.1, 2.0, 0.05, 0.55, ""]],
	"diesel": [["pw", "Мощность", 200, 2000, 20, 600, "кВт"], ["turbo", "Наддув", 0, 100, 5, 0, "%"], ["rev", "Макс. обороты", 1500, 4500, 100, 2200, "об/мин"]],
	"motor": [["pw", "Мощность", 30, 600, 10, 180, "кВт"], ["turbo", "Наддув", 0, 100, 5, 0, "%"], ["rev", "Макс. обороты", 2500, 9000, 100, 4500, "об/мин"]],
	"screw": [["dia", "Диаметр", 0.3, 1.4, 0.05, 0.72, "м"], ["bl", "Лопасти", 2, 6, 1, 3, ""]],
	"prop": [["pw", "Мощность", 100, 3000, 50, 900, "кВт"], ["dia", "Диаметр винта", 1.2, 5.0, 0.1, 3.0, "м"], ["bl", "Лопасти", 2, 8, 1, 3, ""], ["pch", "Шаг: тяга ↔ скорость", 0, 100, 5, 50, "%"], ["turbo", "Наддув", 0, 100, 5, 0, "%"]],
	"jet": [["thr", "Тяга", 5, 160, 1, 40, "кН"], ["ab", "Форсаж", ["Нет", "Есть"], 0], ["pit", "Отклонение сопла", -20, 90, 1, 0, "°"]],
	"wing": [["sp", "Размах", 1, 7, 1, 3, "м"], ["ch", "Хорда", 1, 4, 1, 2, "м"], ["tap", "Сужение к концу", 0, 80, 5, 0, "%"], ["thk", "Толщина профиля", 5, 24, 1, 12, "%"], ["cam", "Кривизна профиля", 0, 7, 0.5, 2.5, "%"], ["inc", "Угол установки", -5, 10, 0.5, 0, "°"], ["swp", "Стреловидность", -20, 55, 1, 0, "°"], ["dih", "Поперечное V", -20, 25, 1, 0, "°"], ["ail", "Элероны", 0, 100, 5, 60, "%"], ["flp", "Закрылки", 0, 100, 5, 50, "%"]],
	"stab": [["sp", "Размах", 1, 4, 1, 2, "м"], ["defl", "Ход руля", 5, 40, 1, 18, "°"], ["inc", "Угол установки", -8, 8, 0.5, -1, "°"], ["swp", "Стреловидность", 0, 50, 1, 0, "°"], ["dih", "Поперечное V", -30, 45, 1, 0, "°"]],
	"fin": [["sp", "Высота", 1, 4, 1, 2, "м"], ["defl", "Ход руля", 5, 40, 1, 18, "°"], ["swp", "Стреловидность", 0, 50, 1, 0, "°"]],
	"rotor": [["pw", "Мощность", 300, 6000, 100, 2000, "кВт"], ["rad", "Радиус винта", 2.5, 10, 0.5, 6, "м"], ["bl", "Лопасти", 2, 8, 1, 4, ""], ["tw", "Ширина лопасти", 0.2, 0.8, 0.05, 0.4, "м"]],
	"tail": [["rad", "Радиус", 0.5, 2.0, 0.1, 1.0, "м"], ["bl", "Лопасти", 2, 8, 1, 4, ""]],
	"turret": [["cal", "Калибр", 37, 203, 1, 125, "мм"], ["len", "Длина ствола", 15, 75, 1, 48, "калибров"], ["shl", "Снаряд", ["Бронебойный", "Фугасный", "Кумулятивный"], 0], ["chg", "Заряд", 60, 125, 5, 100, "%"], ["arm", "Броня башни", 10, 800, 10, 200, "мм"], ["auto", "Автомат заряжания", ["Нет", "Есть"], 0], ["brk", "Дульный тормоз", 0, 60, 5, 0, "%"], ["spd", "Привод башни", 10, 90, 5, 34, "°/с"], ["elv", "Подъём ствола", 10, 80, 1, 18, "°"], ["ts", "Размер башни", 0.6, 1.2, 0.05, 1.0, "×"]],
	"auto": [["cal", "Калибр", 12, 57, 1, 30, "мм"], ["len", "Длина ствола", 30, 100, 1, 63, "калибров"], ["rpm", "Темп стрельбы", 60, 1500, 20, 300, "выстр/мин"], ["shl", "Снаряд", ["Бронебойный", "Фугасный", "Кумулятивный"], 0], ["arm", "Броня", 3, 150, 1, 15, "мм"], ["spd", "Привод", 20, 180, 5, 92, "°/с"], ["elv", "Подъём ствола", 10, 88, 1, 60, "°"]],
	"mg": [["cal", "Калибр", 5, 20, 0.5, 7.5, "мм"], ["rpm", "Темп стрельбы", 300, 6000, 50, 750, "выстр/мин"], ["pit", "Наклон", -45, 60, 1, 0, "°"]],
	"rockets": [["n", "Число ракет", 1, 32, 1, 8, ""], ["cal", "Калибр", 57, 240, 1, 80, "мм"], ["pit", "Наклон", -45, 60, 1, 0, "°"]],
	"bomb": [["kg", "Масса", 50, 3000, 50, 250, "кг"]],
}
## Модули внутри блоков корпуса: [название, подпись, мин, макс, шаг, по умолчанию, единица, цвет, кг на единицу, кг базовые, описание]
const MODS := {
	"fuel": ["Топливный бак", "Объём", 20, 900, 10, 300, "л", Color(0.9, 0.55, 0.1), 0.84, 25.0, "Топливо расходуется и делает машину легче. Пробитый бак горит"],
	"ammo": ["Боеукладка", "Снарядов", 2, 60, 1, 20, "шт", Color(0.85, 0.2, 0.15), 22.0, 40.0, "Запас для пушек. При пробитии взрывается — прячь глубже"],
	"rad": ["Радиатор", "Охлаждение", 50, 1200, 50, 400, "кВт", Color(0.3, 0.65, 0.9), 0.35, 20.0, "Нужен мощным моторам и наддуву"],
	"box": ["Коробка передач", "Скорость на высшей", 15, 200, 5, 70, "км/ч", Color(0.6, 0.6, 0.65), 0.0, 350.0, "Больше скорость — меньше тяга на подъёме"],
	"crew": ["Экипаж", "Человек", 1, 3, 1, 1, "чел", Color(0.4, 0.8, 0.4), 90.0, 20.0, "Ускоряет перезарядку и чинит повреждения"],
	"fire": ["Огнетушитель", "Зарядов", 1, 5, 1, 2, "шт", Color(0.95, 0.1, 0.35), 12.0, 10.0, "Сам тушит пожар"],
	"gyro": ["Гиростабилизатор", "Момент", 5, 200, 5, 40, "кН·м", Color(0.7, 0.4, 0.95), 4.0, 60.0, "Гасит раскачку и помогает не перевернуться"],
	"bal": ["Балласт", "Масса", 50, 5000, 50, 500, "кг", Color(0.35, 0.35, 0.4), 1.0, 0.0, "Двигает центр масс"],
	"foam": ["Пенопласт", "Заполнение", 10, 100, 10, 100, "%", Color(0.95, 0.95, 0.85), 0.25, 0.0, "Плавучесть: блок не тонет даже пробитым"],
}
const HOLLOW := ["armor", "wedge", "frame", "alu", "ponton", "nose", "tube"]
const SIZED := ["armor", "wedge", "frame", "alu", "ponton", "nose", "tube", "lamp"]
const PATTERNS := ["Однотонный", "Камуфляж", "Полосы", "Цифровой"]

static func params(id: String) -> Array:
	return (DIM if id in SIZED else []) + PARAMS.get(id, PARAMS.get("wheel"))

## Значение настройки с подстановкой стандартного и ограничением диапазона.
static func val(id: String, g: Dictionary, key: String) -> float:
	for p in params(id):
		if p[0] == key:
			if p[2] is Array:
				return clampi(int(g.get(key, 32 if key == "str" else p[3])), 0, p[2].size() - 1)
			return clampf(float(g.get(key, 32.0 if key == "str" and id == "wheel_s" else p[5])), p[2], p[3])
	return 0.0

static func mod_amount(g: Dictionary) -> float:
	var m: Array = MODS[g.mod]
	return clampf(float(g.get("amt", m[5])), m[2], m[3])

static func mod_mass(g: Dictionary) -> float:
	if not MODS.has(g.get("mod", "")):
		return 0.0
	return MODS[g.mod][9] + MODS[g.mod][8] * mod_amount(g)

static func volume(id: String, g: Dictionary) -> float:
	var v: float = T[id].vol
	if id in SIZED:
		v *= val(id, g, "sx") * val(id, g, "sy") * val(id, g, "sz")
	return v

## Масса самой детали без модуля.
static func mass(id: String, g: Dictionary) -> float:
	var m: float = T[id].mass
	var scl := 1.0
	if id in SIZED:
		var a := val(id, g, "sx")
		var b := val(id, g, "sy")
		var c := val(id, g, "sz")
		scl = (a * b + b * c + a * c) / 3.0
	match id:
		"armor", "wedge": m = 80.0 + val(id, g, "arm") * 1.5 * [7.85, 2.8, 4.6][int(val(id, g, "met"))]
		"cockpit": m = 150.0 + val(id, g, "arm") * 6.7
		"alu": m = 40.0 + val(id, g, "arm") * 15.0
		"nose": m = 20.0 + val(id, g, "arm") * 10.0
		"tube": m = 15.0 + val(id, g, "arm") * 15.0
		"track": m = 90.0 + 290.0 * val(id, g, "w") / 0.6 * (0.5 + 0.5 * val(id, g, "r") / 0.4)
		"wheel", "wheel_s", "gear":
			var d := val(id, g, "r") / (0.35 if id == "gear" else 0.55)
			m *= 0.4 + 0.6 * d * d * val(id, g, "w") / (0.2 if id == "gear" else 0.42)
		"diesel": m = 300.0 + 2.0 * val(id, g, "pw") * (1.0 + 0.15 * val(id, g, "turbo") / 100.0) * sqrt(2200.0 / val(id, g, "rev"))
		"motor": m = 90.0 + 2.0 * val(id, g, "pw") * (1.0 + 0.15 * val(id, g, "turbo") / 100.0) * sqrt(4500.0 / val(id, g, "rev"))
		"screw": m = 60.0 + 115.0 * pow(val(id, g, "dia"), 2.0)
		"prop": m = 90.0 + 0.55 * val(id, g, "pw") + 7.0 * val(id, g, "dia") * val(id, g, "bl")
		"jet": m = 180.0 + 23.0 * val(id, g, "thr") * (1.15 if val(id, g, "ab") > 0 else 1.0)
		"wing": m = 26.7 * val(id, g, "sp") * val(id, g, "ch") * (1.0 - val(id, g, "tap") / 200.0) * (0.6 + 0.4 * val(id, g, "thk") / 12.0)
		"stab", "fin": m = 22.5 * val(id, g, "sp")
		"rotor": m = 150.0 + 0.23 * val(id, g, "pw") + 8.0 * val(id, g, "rad") * val(id, g, "bl") * val(id, g, "tw") / 0.8 * 1.0
		"tail": m = 30.0 + 40.0 * val(id, g, "rad")
		"turret":
			var ts := val(id, g, "ts")
			m = 900.0 + val(id, g, "arm") * 17.0 * ts * ts + pow(val(id, g, "cal") / 125.0, 3.0) * 2200.0 * (0.4 + 0.6 * val(id, g, "len") / 48.0) + 700.0 * val(id, g, "auto")
		"auto": m = 250.0 + val(id, g, "arm") * 14.0 + pow(val(id, g, "cal") / 30.0, 2.4) * 340.0 * val(id, g, "len") / 63.0
		"mg": m = 25.0 + val(id, g, "cal") * 4.7
		"rockets": m = 50.0 + val(id, g, "n") * 25.0 * pow(val(id, g, "cal") / 80.0, 2.5)
		"bomb": m = val(id, g, "kg")
	return m * scl

static func armor_mm(id: String, g: Dictionary) -> float:
	var a := 8.0
	for p in params(id):
		if p[0] == "arm":
			a = val(id, g, "arm")
	if id in ["armor", "wedge"]:
		a *= [1.0, 0.45, 1.3][int(val(id, g, "met"))]
	return a

## Баллистика из калибра, длины ствола и заряда. Масса снаряда растёт как куб калибра.
static func gun(id: String, g: Dictionary) -> Dictionary:
	if id == "bomb":
		var kg := val(id, g, "kg")
		return {v = 0.0, m = kg, gas = 0.0, k = 0.00008, pen = 200.0, boom = 16.0 * pow(kg / 250.0, 0.36), dmg = kg, reload = 0.4, tip = 0.0, cal = 300.0}
	var c := val(id, g, "cal")
	if id == "rockets":
		var q := c / 80.0
		return {v = 45.0, m = 8.0 * pow(q, 2.6), gas = 0.0, k = 0.0004 / q, pen = 250.0 * q, boom = 5.0 * pow(q, 0.9), dmg = 70.0 * q * q, reload = 0.3, tip = 0.8, burn = 1.1, acc = 480.0, cal = c}
	if id == "mg":
		var q := c / 7.5
		return {v = 850.0, m = 0.01 * pow(q, 3.0), gas = 3.0 * q * q, k = 0.0011 / q, pen = 12.0 * q, boom = 0.0, dmg = 2.0 * pow(q, 2.0), reload = 60.0 / val(id, g, "rpm"), tip = 0.9, cal = c}
	var L := val(id, g, "len")
	var chg := val(id, g, "chg") / 100.0 if id == "turret" else 1.0
	var v := 900.0 * pow(L / (48.0 if id == "turret" else 58.0), 0.35) * sqrt(chg)
	var m := 5.12e-6 * c * c * c if id == "turret" else 1.48e-5 * c * c * c
	var shl := int(val(id, g, "shl"))
	var pen := c * 3.6 * pow(v / 900.0, 1.4) * (1.0 if id == "turret" else 0.62)
	var boom := 4.0 * pow(c / 125.0, 1.1)
	var dmg := 100.0 * pow(c / 125.0, 1.5)
	if shl == 1:
		m *= 1.8
		v *= 0.8
		pen *= 0.12
		boom *= 2.2
		dmg *= 1.3
	elif shl == 2:
		m *= 1.2
		v *= 0.85
		pen = c * 3.9
		boom *= 1.3
		dmg *= 0.9
	var rl := 6.0 * pow(c / 125.0, 1.4) * (0.6 if val(id, g, "auto") > 0 else 1.0) if id == "turret" else 60.0 / val(id, g, "rpm")
	return {v = v, m = m, gas = m * v * 0.65 * chg, k = 0.0075 / c, pen = pen, boom = boom, dmg = dmg, reload = rl, tip = (1.3 + L * c / 1000.0 * 0.72) if id == "turret" else (0.5 + L * c / 1000.0), cal = c, heat = shl == 2, brake = val(id, g, "brk") / 100.0 if id == "turret" else 0.0}

const PAINTS := [["Хаки", Color(0.34, 0.39, 0.22)], ["Песок", Color(0.66, 0.56, 0.36)], ["Серый", Color(0.42, 0.46, 0.5)], ["Снег", Color(0.82, 0.85, 0.87)], ["Тёмный", Color(0.16, 0.18, 0.2)]]

static var mats := {}
static var cache := {}

static func mat(n: String) -> StandardMaterial3D:
	if mats.is_empty():
		var defs := {
			paint = [PAINTS[0][1], 0.1, 0.75], dark = [Color(0.12, 0.13, 0.13), 0.3, 0.7],
			metal = [Color(0.5, 0.51, 0.52), 0.8, 0.4], rubber = [Color(0.06, 0.06, 0.065), 0.0, 0.95],
			glass = [Color(0.25, 0.45, 0.55), 0.4, 0.08], red = [Color(0.7, 0.13, 0.1), 0.0, 0.6],
			glow = [Color(1, 0.55, 0.2), 0.0, 0.5]}
		for key in defs:
			var m := StandardMaterial3D.new()
			m.albedo_color = defs[key][0]
			m.metallic = defs[key][1]
			m.roughness = defs[key][2]
			mats[key] = m
		for key in ["dark", "metal", "rubber"]:
			mats[key].normal_enabled = true
			mats[key].normal_scale = 0.35
			mats[key].normal_texture = noise_tex(true)
			mats[key].uv1_triplanar = true
			mats[key].uv1_scale = Vector3.ONE * 1.7
		mats.glow.emission_enabled = true
		mats.glow.emission = Color(1, 0.4, 0.1)
	return mats[n]

static var paints := {}
static var _noise := {}
## Общие бесшовные текстуры шума: высота и нормали.
static func noise_tex(normal: bool) -> NoiseTexture2D:
	if not _noise.has(normal):
		var n := FastNoiseLite.new()
		n.frequency = 0.02
		n.fractal_octaves = 5
		var t := NoiseTexture2D.new()
		t.seamless = true
		t.generate_mipmaps = true
		t.width = 256
		t.height = 256
		t.noise = n
		t.as_normal_map = normal
		t.bump_strength = 6.0
		_noise[normal] = t
	return _noise[normal]

## Краска детали: у каждой свой материал, чтобы рисунок шёл через всю машину без швов.
static func paint_mat(g: Dictionary, body: Dictionary, c: Vector3i) -> ShaderMaterial:
	var key := str([g.get("c1", body.get("c1")), g.get("c2", body.get("c2")), g.get("ptn", body.get("ptn")), g.get("gls", body.get("gls")), g.get("mtl", body.get("mtl")), g.get("drt", body.get("drt")), c])
	if paints.has(key):
		return paints[key]
	if paints.size() > 900:
		paints.clear()
	var m := ShaderMaterial.new()
	paints[key] = m
	m.shader = preload("res://paint.gdshader")
	m.set_shader_parameter("c1", Color(str(g.get("c1", body.get("c1", "57633a")))))
	m.set_shader_parameter("c2", Color(str(g.get("c2", body.get("c2", "2f3622")))))
	m.set_shader_parameter("pattern", int(g.get("ptn", body.get("ptn", 1))))
	m.set_shader_parameter("gloss", float(g.get("gls", body.get("gls", 0.25))))
	m.set_shader_parameter("metal", float(g.get("mtl", body.get("mtl", 0.15))))
	m.set_shader_parameter("dirt", float(g.get("drt", body.get("drt", 0.35))))
	m.set_shader_parameter("cell", Vector3(c))
	m.set_shader_parameter("noise", noise_tex(false))
	m.set_shader_parameter("nrm", noise_tex(true))
	return m

## Клетки, которые занимает деталь, с центром-якорем в c.
static func cells(id: String, c: Vector3i, g := {}) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var s := side(c)
	match id:
		"wing":
			for x in int(val(id, g, "sp")):
				for z in int(val(id, g, "ch")):
					out.append(c + Vector3i(x * s, 0, z))
		"stab":
			for x in int(val(id, g, "sp")):
				out.append(c + Vector3i(x * s, 0, 0))
		"fin":
			for y in int(val(id, g, "sp")):
				out.append(c + Vector3i(0, y, 0))
		"turret":
			for x in range(-1, 2):
				for z in range(-1, 2):
					out.append(c + Vector3i(x, 0, z))
		_:
			out.append(c)
	return out

static func side(c: Vector3i) -> int:
	return -1 if c.x < 0 else 1

static func basis_of(rot: int, id := "", g := {}) -> Basis:
	var b := Basis(Vector3.UP, -PI / 2 * (rot % 4))
	if rot >= 4:
		b = b * Basis(Vector3.BACK, PI)
	if g.has("pit"):
		b = b * Basis(Vector3.RIGHT, deg_to_rad(val(id, g, "pit")))
	return b

static func mirror_rot(rot: int) -> int:
	return (rot / 4) * 4 + [0, 3, 2, 1][rot % 4]

## Сдвиг детали в клетке (по зеркалу x меняет знак).
static func offset(id: String, c: Vector3i, g: Dictionary) -> Vector3:
	if not id in SIZED:
		return Vector3.ZERO
	return Vector3(val(id, g, "ox") * side(c), val(id, g, "oy"), val(id, g, "oz"))

## Центр детали относительно якоря.
static func center(id: String, c: Vector3i, g := {}) -> Vector3:
	var s := float(side(c))
	match id:
		"wing":
			var sp := val(id, g, "sp")
			return Vector3((sp - 1) * 0.5 * s, sp * 0.5 * tan(deg_to_rad(val(id, g, "dih"))), (val(id, g, "ch") - 1) * 0.5 + sp * 0.5 * tan(deg_to_rad(val(id, g, "swp"))))
		"stab":
			var sp := val(id, g, "sp")
			return Vector3((sp - 1) * 0.5 * s, sp * 0.5 * tan(deg_to_rad(val(id, g, "dih"))), sp * 0.5 * tan(deg_to_rad(val(id, g, "swp"))))
		"fin":
			var sp := val(id, g, "sp")
			return Vector3(0, (sp - 1) * 0.5, sp * 0.5 * tan(deg_to_rad(val(id, g, "swp"))))
	return Vector3.ZERO

static func size(id: String, g := {}) -> Vector3:
	if id in SIZED:
		return Vector3(0.98 * val(id, g, "sx"), 0.98 * val(id, g, "sy"), val(id, g, "sz")) * (0.3 if id == "lamp" else 1.0)
	match id:
		"wing": return Vector3(val(id, g, "sp"), 0.2, val(id, g, "ch") - 0.1)
		"stab": return Vector3(val(id, g, "sp"), 0.14, 0.9)
		"fin": return Vector3(0.14, val(id, g, "sp"), 0.9)
		"turret": return Vector3(2.6 * val(id, g, "ts"), 0.95, 2.8 * val(id, g, "ts"))
		"track": return Vector3(val(id, g, "w") + 0.1, 0.75, 1)
		"wheel", "wheel_s": return Vector3(0.5, 0.6, 0.8)
		"gear": return Vector3(0.3, 0.6, 0.4)
		"mg": return Vector3(0.3, 0.3, 1)
		"rockets", "auto": return Vector3(0.8, 0.8, 0.95)
		"bomb": return Vector3(0.45, 0.6, 1) * bomb_scale(g)
		"tail", "screw": return Vector3(0.4, 0.5, 0.8)
	return Vector3(0.98, 0.98, 1.0)

static func bomb_scale(g: Dictionary) -> float:
	return clampf(pow(val("bomb", g, "kg") / 250.0, 0.333), 0.6, 2.0)

static func wedge_points() -> PackedVector3Array:
	var h := 0.49
	return PackedVector3Array([Vector3(-h, -h, -h), Vector3(h, -h, -h), Vector3(-h, -h, h), Vector3(h, -h, h), Vector3(-h, h, h), Vector3(h, h, h)])

static func shape(id: String, g := {}) -> Shape3D:
	if id == "wedge":
		var cv := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for p in wedge_points():
			pts.append(p * size(id, g))
		cv.points = pts
		return cv
	var b := BoxShape3D.new()
	b.size = size(id, g)
	return b

# ---------- Внешний вид ----------

## Склеивает примитивы в один меш. Элемент: [вид, размер, позиция, материал, поворот°]
static func _mesh(key: String, items: Array) -> ArrayMesh:
	if cache.has(key):
		return cache[key]
	var by := {}
	for it in items:
		var pm: Mesh
		if it[0] == "box":
			pm = _bevel(it[1])
		elif it[0] == "ball":
			pm = SphereMesh.new()
			pm.radius = 0.5
			pm.height = 1.0
			pm.radial_segments = 16
			pm.rings = 8
		else:
			pm = CylinderMesh.new() # размер: (верхний радиус, высота, нижний радиус)
			pm.top_radius = it[1].x
			pm.height = it[1].y
			pm.bottom_radius = it[1].z
			pm.radial_segments = 16
			pm.rings = 0
		var b := Basis.IDENTITY
		if it.size() > 4:
			b = Basis.from_euler(it[4] * PI / 180.0)
		if it[0] == "ball":
			b = b.scaled_local(it[1])
		if not by.has(it[3]):
			by[it[3]] = SurfaceTool.new()
			by[it[3]].begin(Mesh.PRIMITIVE_TRIANGLES)
		by[it[3]].append_from(pm, 0, Transform3D(b, it[2]))
	var am := ArrayMesh.new()
	for m in by:
		by[m].commit(am)
		am.surface_set_material(am.get_surface_count() - 1, mat(m))
	cache[key] = am
	return am

## Треугольник с правильным обходом относительно центра тела.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, o := Vector3.ZERO) -> void:
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - o) > 0:
		var q := b
		b = c
		c = q
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

## Коробка со снятыми фасками: края ловят блики.
static func _bevel(sz: Vector3) -> ArrayMesh:
	var h := sz * 0.5
	var bv := minf(0.03, minf(h.x, minf(h.y, h.z)) * 0.35)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	# точка у угла s на грани оси ax
	var pt := func(s: Vector3, ax: int) -> Vector3:
		var v := (h - Vector3.ONE * bv) * s
		v[ax] = h[ax] * s[ax]
		return v
	for ax in 3:
		var u := (ax + 1) % 3
		var w := (ax + 2) % 3
		for sg in [-1.0, 1.0]:
			var q := []
			for k in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var s := Vector3.ZERO
				s[ax] = sg
				s[u] = k[0]
				s[w] = k[1]
				q.append(pt.call(s, ax))
			_tri(st, q[0], q[1], q[2])
			_tri(st, q[0], q[2], q[3])
		for su in [-1.0, 1.0]: # рёбра вдоль оси ax
			for sw in [-1.0, 1.0]:
				var a := Vector3.ZERO
				a[u] = su
				a[w] = sw
				a[ax] = -1
				var b := a
				b[ax] = 1
				_tri(st, pt.call(a, u), pt.call(b, u), pt.call(b, w))
				_tri(st, pt.call(a, u), pt.call(b, w), pt.call(a, w))
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var s := Vector3(x, y, z)
				_tri(st, pt.call(s, 0), pt.call(s, 1), pt.call(s, 2))
	st.generate_normals()
	st.index()
	return st.commit()

## Настоящее крыло: профиль с кривизной, сужение, стреловидность, поперечное V. Корень в x=0.
static func _airfoil(key: String, sp: float, ch: float, tap: float, thk: float, cam: float, swp: float, dih: float, s: float) -> ArrayMesh:
	var k := "%s%s" % [key, [sp, ch, tap, thk, cam, swp, dih, s]]
	if cache.has(k):
		return cache[k]
	var prof: Array[Vector2] = [] # (доля хорды, высота)
	var xs := [0.0, 0.015, 0.06, 0.15, 0.3, 0.5, 0.72]
	for i in xs.size():
		prof.append(Vector2(xs[i], 1.0))
	var ring := func(x: float) -> Array:
		var f := x / sp
		var c := ch * (1.0 - tap * f)
		var o := Vector3(x * s, x * tan(dih), (ch - c) * 0.3 + x * tan(swp))
		var up := []
		var dn := []
		for q in xs:
			var t: float = 5.0 * thk * (0.2969 * sqrt(q) - 0.126 * q - 0.3516 * q * q + 0.2843 * q * q * q - 0.1015 * q * q * q * q) * c
			var m: float = cam * 4.0 * q * (1.0 - q) * c
			up.append(o + Vector3(0, m + t, q * c))
			dn.append(o + Vector3(0, m - t, q * c))
		dn.reverse()
		return up + dn.slice(0, dn.size() - 1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a: Array = ring.call(0.0)
	var b: Array = ring.call(sp)
	var n := a.size()
	var oa := Vector3.ZERO
	for v in a + b: oa += v / (n * 2.0)
	for i in n:
		var j := (i + 1) % n
		var o: Vector3 = (a[i] + b[i] + a[j] + b[j]) * 0.25
		o = Vector3(o.x, lerpf(a[0].y, b[0].y, 0.5) + cam * ch * 0.5, o.z)
		if i >= xs.size() - 1 and j == xs.size(): o.z -= 1.0
		st.set_smooth_group(0)
		_tri(st, a[i], b[i], b[j], o)
		_tri(st, a[i], b[j], a[j], o)
	st.set_smooth_group(-1)
	for r in [a, b]:
		for i in range(1, n - 1):
			_tri(st, r[0], r[i], r[i + 1], oa)
	st.generate_normals()
	var am := st.commit()
	am.surface_set_material(0, mat("paint"))
	cache[k] = am
	return am

static func _wedge_mesh() -> ArrayMesh:
	if cache.has("wedge"):
		return cache.wedge
	var p := wedge_points()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for t in [[0, 4, 5], [0, 5, 1], [2, 3, 5], [2, 5, 4], [0, 2, 4], [1, 5, 3], [0, 1, 3], [0, 3, 2]]:
		var a := p[t[0]]
		var b := p[t[1]]
		var c := p[t[2]]
		if (b - a).cross(c - a).dot((a + b + c) / 3.0 - Vector3(0, -0.16, 0.16)) > 0: # обход по часовой стрелке
			var q := b
			b = c
			c = q
		for v in [a, b, c]:
			st.add_vertex(v)
	st.generate_normals()
	var am := st.commit()
	am.surface_set_material(0, mat("paint"))
	cache["wedge"] = am
	return am

static func _mi(m: Mesh, parent: Node3D, n: String, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.name = n
	mi.position = pos
	parent.add_child(mi)
	return mi

const X90 := Vector3(90, 0, 0)
const Z90 := Vector3(0, 0, 90)

## Узел детали. Подвижные части — дети с именами wheel / yaw / yaw/pitch / spin.
static func visual(id: String, c: Vector3i, g := {}, body := {}) -> Node3D:
	var r := _visual(id, c, g)
	if id in SIZED:
		var o := offset(id, c, g)
		for n in r.get_children():
			n.position = n.position * size(id, g) + o
			n.scale = Vector3(val(id, g, "sx"), val(id, g, "sy"), val(id, g, "sz"))
	var pm := paint_mat(g, body, c)
	for m in r.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			if m.mesh.surface_get_material(i) == mat("paint"):
				m.set_surface_override_material(i, pm)
	if id in HOLLOW and MODS.has(g.get("mod", "")):
		var mm := _mi(BoxMesh.new(), r, "module", offset(id, c, g))
		mm.scale = Vector3(0.6, 0.6, 0.6) * Vector3(val(id, g, "sx"), val(id, g, "sy"), val(id, g, "sz"))
		var mt := StandardMaterial3D.new()
		mt.albedo_color = MODS[g.mod][7]
		mt.emission_enabled = true
		mt.emission = MODS[g.mod][7] * 0.45
		mm.material_override = mt
		mm.visible = false
	return r

static func _visual(id: String, c: Vector3i, g: Dictionary) -> Node3D:
	var r := Node3D.new()
	var s := float(side(c))
	var B := Vector3(0.98, 0.98, 0.98)
	match id:
		"cockpit":
			_mi(_mesh(id, [["box", Vector3(0.98, 0.5, 0.98), Vector3(0, -0.24, 0), "paint"], ["box", Vector3(0.8, 0.42, 0.75), Vector3(0, 0.2, 0.05), "glass"], ["box", Vector3(0.86, 0.06, 0.82), Vector3(0, 0.43, 0.06), "paint"], ["box", Vector3(0.05, 0.42, 0.77), Vector3(0, 0.2, 0.05), "paint"]]), r, "m")
		"frame":
			var it := []
			for a in [-0.45, 0.45]:
				for b in [-0.45, 0.45]:
					it.append(["box", Vector3(0.98, 0.08, 0.08), Vector3(0, a, b), "paint"])
					it.append(["box", Vector3(0.08, 0.98, 0.08), Vector3(a, 0, b), "paint"])
					it.append(["box", Vector3(0.08, 0.08, 0.98), Vector3(a, b, 0), "paint"])
			it.append(["box", Vector3(0.06, 1.25, 0.06), Vector3.ZERO, "dark", Vector3(45, 0, 0)])
			it.append(["box", Vector3(0.06, 1.25, 0.06), Vector3.ZERO, "dark", Vector3(-45, 0, 0)])
			_mi(_mesh(id, it), r, "m")
		"armor":
			var it := [["box", B, Vector3.ZERO, "paint"]]
			for a in [-0.4, 0.4]:
				for b in [-0.4, 0.4]:
					it.append(["cyl", Vector3(0.035, 1.02, 0.035), Vector3(a, 0, b), "metal"])
					it.append(["cyl", Vector3(0.035, 1.02, 0.035), Vector3(0, a, b), "metal", Z90])
			_mi(_mesh(id, it), r, "m")
		"wedge": _mi(_wedge_mesh(), r, "m")
		"alu":
			_mi(_mesh(id, [["cyl", Vector3(0.49, 1.0, 0.49), Vector3.ZERO, "paint", X90], ["cyl", Vector3(0.495, 0.03, 0.495), Vector3(0, 0, 0.47), "metal", X90]]), r, "m")
		"nose": _mi(_mesh(id, [["cyl", Vector3(0.49, 0.5, 0.42), Vector3(0, 0, 0.25), "paint", X90], ["ball", Vector3(0.84, 0.84, 1.0), Vector3.ZERO, "paint"]]), r, "m")
		"ponton": _mi(_mesh(id, [["box", Vector3(0.98, 0.8, 0.98), Vector3(0, 0.08, 0), "paint"], ["box", Vector3(0.7, 0.2, 0.98), Vector3(0, -0.38, 0), "dark"]]), r, "m")
		"track":
			_mi(_mesh(id, [["box", Vector3(0.3, 0.35, 1), Vector3(-0.25 * s, 0.12, 0), "paint"], ["box", Vector3(0.95, 0.05, 1), Vector3(0, 0.52, 0), "paint"]]) if s > 0 else _mesh("track_l", [["box", Vector3(0.3, 0.35, 1), Vector3(0.25, 0.12, 0), "paint"], ["box", Vector3(0.95, 0.05, 1), Vector3(0, 0.52, 0), "paint"]]), r, "m")
			_mi(_mesh("roadwheel", [["cyl", Vector3(0.4, 0.42, 0.4), Vector3.ZERO, "rubber", Z90], ["cyl", Vector3(0.31, 0.46, 0.31), Vector3.ZERO, "paint", Z90], ["cyl", Vector3(0.1, 0.5, 0.1), Vector3.ZERO, "metal", Z90], ["box", Vector3(0.47, 0.5, 0.06), Vector3.ZERO, "dark"]]), r, "wheel", Vector3(0, -0.42, 0)).scale = Vector3(val(id, g, "w") / 0.6, val(id, g, "r") / 0.4, val(id, g, "r") / 0.4)
			r.get_node("wheel").set_meta("r", val(id, g, "r") + 0.03)
			r.get_node("wheel").set_meta("w", val(id, g, "w"))
		"wheel", "wheel_s":
			_mi(_mesh("axle", [["box", Vector3(0.9, 0.14, 0.2), Vector3(0, 0, 0), "dark"], ["box", Vector3(0.14, 0.5, 0.14), Vector3(0, 0.1, 0), "metal"]]), r, "m")
			_mi(_mesh("tyre", [["cyl", Vector3(0.55, 0.42, 0.55), Vector3.ZERO, "rubber", Z90], ["cyl", Vector3(0.3, 0.46, 0.3), Vector3.ZERO, "paint", Z90], ["box", Vector3(0.48, 0.42, 0.08), Vector3.ZERO, "metal"], ["box", Vector3(0.43, 1.12, 0.1), Vector3.ZERO, "rubber"], ["box", Vector3(0.43, 0.1, 1.12), Vector3.ZERO, "rubber"]]), r, "wheel", Vector3(0, -0.3, 0)).scale = Vector3(val(id, g, "w") / 0.42, val(id, g, "r") / 0.55, val(id, g, "r") / 0.55)
		"gear":
			_mi(_mesh(id, [["cyl", Vector3(0.06, 0.9, 0.06), Vector3(0, 0.05, 0), "metal"]]), r, "m")
			_mi(_mesh("gearwheel", [["cyl", Vector3(0.35, 0.2, 0.35), Vector3.ZERO, "rubber", Z90], ["cyl", Vector3(0.18, 0.23, 0.18), Vector3.ZERO, "metal", Z90]]), r, "wheel", Vector3(0, -0.5, 0)).scale = Vector3(val(id, g, "w") / 0.2, val(id, g, "r") / 0.35, val(id, g, "r") / 0.35)
		"diesel": _mi(_mesh(id, [["box", Vector3(0.98, 0.7, 0.98), Vector3(0, -0.14, 0), "paint"], ["box", Vector3(0.86, 0.2, 0.86), Vector3(0, 0.3, 0), "dark"], ["box", Vector3(0.9, 0.04, 0.08), Vector3(0, 0.42, -0.25), "metal"], ["box", Vector3(0.9, 0.04, 0.08), Vector3(0, 0.42, 0), "metal"], ["box", Vector3(0.9, 0.04, 0.08), Vector3(0, 0.42, 0.25), "metal"]]), r, "m")
		"motor": _mi(_mesh(id, [["box", Vector3(0.9, 0.5, 0.9), Vector3(0, -0.22, 0), "dark"], ["box", Vector3(0.3, 0.35, 0.8), Vector3(-0.22, 0.18, 0), "metal", Vector3(0, 0, 20)], ["box", Vector3(0.3, 0.35, 0.8), Vector3(0.22, 0.18, 0), "metal", Vector3(0, 0, -20)]]), r, "m")
		"screw":
			_mi(_mesh(id, [["box", Vector3(0.2, 0.8, 0.5), Vector3(0, 0.1, -0.2), "dark"], ["cyl", Vector3(0.1, 0.7, 0.14), Vector3(0, -0.2, 0), "metal", X90]]), r, "m")
			_mi(_blades(int(val(id, g, "bl")), val(id, g, "dia") * 0.5, 0.2), r, "spin", Vector3(0, -0.2, 0.38))
		"prop":
			_mi(_mesh(id, [["cyl", Vector3(0.49, 0.9, 0.44), Vector3(0, 0, 0.05), "paint", X90], ["ball", Vector3(0.4, 0.4, 0.7), Vector3(0, 0, -0.45), "red"], ["box", Vector3(1.06, 0.08, 0.3), Vector3(0, 0, 0.1), "dark"]]), r, "m")
			_mi(_blades(int(val(id, g, "bl")), val(id, g, "dia") * 0.5, 0.2), r, "spin", Vector3(0, 0, -0.52))
		"jet":
			_mi(_mesh(id, [["cyl", Vector3(0.4, 1.0, 0.49), Vector3.ZERO, "paint", X90], ["cyl", Vector3(0.38, 0.04, 0.42), Vector3(0, 0, -0.5), "dark", X90], ["cyl", Vector3(0.32, 0.25, 0.38), Vector3(0, 0, 0.58), "metal", X90], ["cyl", Vector3(0.28, 0.02, 0.28), Vector3(0, 0, 0.7), "dark", X90]]), r, "m")
			_mi(_mesh("flame", [["cyl", Vector3(0.02, 1.0, 0.25), Vector3(0, 0, 0.5), "glow", X90]]), r, "flame", Vector3(0, 0, 0.7)).visible = false
			var js := clampf(0.7 + val(id, g, "thr") / 133.0, 0.7, 1.5)
			for n in r.get_children(): n.scale = Vector3(js, js, 1)
		"lamp":
			_mi(_mesh(id, [["cyl", Vector3(0.14, 0.16, 0.11), Vector3.ZERO, "paint", Vector3(-90, 0, 0)], ["cyl", Vector3(0.12, 0.02, 0.12), Vector3(0, 0, -0.085), "glass", X90], ["box", Vector3(0.05, 0.4, 0.05), Vector3(0, -0.25, 0.03), "dark"]]), r, "m")
			var l := SpotLight3D.new()
			l.name = "light"
			l.light_energy = val(id, g, "lum")
			l.spot_range = 90.0
			l.spot_angle = val(id, g, "ang")
			l.position.z = -0.2
			l.visible = false
			r.add_child(l)
		"tube": _mi(_mesh(id, [["cyl", Vector3(0.49, 1.0, 0.49), Vector3.ZERO, "paint", X90]]), r, "m")
		"wing", "stab", "fin":
			var sp := val(id, g, "sp")
			var ch := val(id, g, "ch") if id == "wing" else 1.0
			var tap := val(id, g, "tap") / 100.0 if id == "wing" else 0.25
			var h := Node3D.new() # крыло повёрнуто на угол установки вокруг четверти хорды
			h.name = "h"
			r.add_child(h)
			var ss := s
			if id == "fin":
				h.rotation.z = PI / 2
				ss = 1.0
				h.position = Vector3(0, -0.5, -0.5)
			else:
				h.position = Vector3(-0.5 * s, 0, -0.5)
				h.rotation.x = deg_to_rad(val(id, g, "inc"))
			var swp := deg_to_rad(val(id, g, "swp"))
			var dih := deg_to_rad(val(id, g, "dih")) if id != "fin" else 0.0
			_mi(_airfoil(id, sp, ch, tap, val(id, g, "thk") / 100.0 if id == "wing" else 0.09, val(id, g, "cam") / 100.0 if id == "wing" else 0.0, swp, dih, ss), h, "m")
			# рули: часть у конца — элерон, у корня — закрылок
			var part := [["flap", 0.55, 0.95]] if id == "wing" else [["flap", 0.05, 0.92]]
			if id == "wing": part.append(["fl2", 0.03, 0.5])
			for q in part:
				var x: float = sp * (q[1] + q[2]) * 0.5
				var c2: float = ch * (1.0 - tap * (q[1] + q[2]) * 0.5)
				var f := _mi(_mesh("ctl%.2f_%.2f" % [sp * (q[2] - q[1]), c2], [["box", Vector3(sp * (q[2] - q[1]), 0.045 + c2 * 0.012, c2 * 0.27), Vector3(0, 0, c2 * 0.135), "paint"]]), h, q[0], Vector3(x * ss, x * tan(dih) + (0.01 * c2 if id == "wing" else 0.0), (ch - c2) * 0.3 + x * tan(swp) + c2 * 0.725))
				f.rotation.y = -ss * atan(tan(swp) - 0.42 * ch * tap / sp)
				f.set_meta("rest", f.basis)
		"rotor":
			_mi(_mesh(id, [["box", Vector3(0.95, 0.55, 0.98), Vector3(0, -0.2, 0), "paint"], ["cyl", Vector3(0.1, 0.8, 0.14), Vector3(0, 0.3, 0), "metal"], ["cyl", Vector3(0.12, 0.3, 0.16), Vector3(-0.3, 0.05, 0.4), "dark", X90], ["cyl", Vector3(0.12, 0.3, 0.16), Vector3(0.3, 0.05, 0.4), "dark", X90]]), r, "m")
			var h := _mi(_blades(int(val(id, g, "bl")), val(id, g, "rad"), val(id, g, "tw")), r, "spin", Vector3(0, 0.72, 0))
			h.rotation.x = PI / 2
		"tail":
			_mi(_mesh(id, [["box", Vector3(0.3, 0.3, 0.9), Vector3.ZERO, "paint"], ["cyl", Vector3(0.05, 0.6, 0.05), Vector3(0.2, 0, 0), "metal", Z90]]), r, "m")
			var h := _mi(_blades(int(val(id, g, "bl")), val(id, g, "rad"), 0.16), r, "spin", Vector3(0.5, 0, 0))
			h.rotation.y = PI / 2
		"turret":
			var y := Node3D.new()
			y.name = "yaw"
			r.add_child(y)
			_mi(_mesh("ring", [["cyl", Vector3(1.25, 0.12, 1.3), Vector3(0, -0.45, 0), "dark"]]), r, "m")
			_mi(_mesh("turret", [["cyl", Vector3(1.05, 0.75, 1.35), Vector3(0, -0.02, 0.1), "paint"], ["box", Vector3(1.7, 0.6, 0.9), Vector3(0, 0, 1.0), "paint"], ["box", Vector3(1.3, 0.55, 0.8), Vector3(0, -0.03, -0.95), "paint"], ["cyl", Vector3(0.32, 0.14, 0.34), Vector3(-0.45, 0.42, 0.25), "dark"], ["cyl", Vector3(0.28, 0.1, 0.3), Vector3(0.45, 0.4, 0.3), "dark"], ["box", Vector3(0.25, 0.2, 0.3), Vector3(0.5, 0.42, -0.4), "glass"]]), y, "m")
			var gd := gun(id, g)
			var bl: float = gd.tip - 1.3
			var q: float = 0.35 + 0.65 * gd.cal / 125.0
			var it := [["cyl", Vector3(0.085 * q, bl, 0.12 * q), Vector3(0, 0, -bl * 0.5), "paint", Vector3(-90, 0, 0)], ["cyl", Vector3(0.16 * q, minf(0.7, bl * 0.2), 0.16 * q), Vector3(0, 0, -bl * 0.62), "paint", X90], ["box", Vector3(0.7, 0.45, 0.5), Vector3(0, 0, -0.1), "paint"]]
			if val(id, g, "brk") > 0:
				for z in 3:
					it.append(["cyl", Vector3(0.17 * q, 0.09, 0.17 * q), Vector3(0, 0, -bl + 0.1 + z * 0.17), "dark", X90])
			else:
				it.append(["cyl", Vector3(0.11 * q, 0.12, 0.11 * q), Vector3(0, 0, -bl + 0.06), "dark", X90])
			_mi(_mesh("barrel%.0f_%.2f_%.0f" % [gd.cal, bl, val(id, g, "brk")], it), y, "pitch", Vector3(0, 0, -1.2 * val(id, g, "ts")))
			y.get_node("m").scale = Vector3(val(id, g, "ts"), 1.0, val(id, g, "ts"))
		"auto":
			var y := Node3D.new()
			y.name = "yaw"
			r.add_child(y)
			_mi(_mesh(id, [["cyl", Vector3(0.36, 0.5, 0.47), Vector3(0, -0.24, 0), "paint"], ["box", Vector3(0.6, 0.4, 0.7), Vector3(0, 0.1, 0.05), "paint"], ["box", Vector3(0.18, 0.22, 0.25), Vector3(0.38, 0.12, -0.1), "dark"]]), y, "m")
			var gd := gun(id, g)
			var bl: float = gd.tip - 0.4
			var q: float = 0.4 + 0.6 * gd.cal / 30.0
			_mi(_mesh("abarrel%.0f_%.2f" % [gd.cal, bl], [["cyl", Vector3(0.035 * q, bl, 0.05 * q), Vector3(0, 0, -bl * 0.5), "dark", Vector3(-90, 0, 0)], ["cyl", Vector3(0.06 * q, 0.2, 0.06 * q), Vector3(0, 0, -bl), "metal", X90]]), y, "pitch", Vector3(0, 0.1, -0.3))
		"mg": _mi(_mesh(id, [["box", Vector3(0.22, 0.24, 0.6), Vector3(0, 0, 0.15), "dark"], ["cyl", Vector3(0.03, 0.8, 0.03), Vector3(0, 0.02, -0.5), "metal", X90], ["box", Vector3(0.9, 0.08, 0.12), Vector3(0, -0.05, 0.2), "paint"], ["box", Vector3(0.12, 0.9, 0.12), Vector3(0, 0, 0.25), "paint"]]), r, "m")
		"rockets":
			var it := [["cyl", Vector3(0.36, 0.95, 0.36), Vector3(0, 0, 0), "paint", X90], ["box", Vector3(0.12, 0.98, 0.4), Vector3(0, 0, 0.1), "paint"]]
			var n := int(val(id, g, "n"))
			var tr := minf(0.3 / sqrt(n), 0.12)
			for i in n: # трубы по спирали подсолнуха
				var a := i * 2.39996
				var d := 0.3 * sqrt((i + 0.5) / n) if n > 1 else 0.0
				it.append(["cyl", Vector3(tr, 0.03, tr), Vector3(cos(a) * d, sin(a) * d, -0.485), "red", X90])
			_mi(_mesh(id + str(n), it), r, "m")
		"bomb": _mi(_mesh(id, [["ball", Vector3(0.42, 0.42, 1.0), Vector3(0, -0.05, -0.05), "dark"], ["box", Vector3(0.5, 0.03, 0.25), Vector3(0, -0.05, 0.42), "metal"], ["box", Vector3(0.03, 0.5, 0.25), Vector3(0, -0.05, 0.42), "metal"], ["box", Vector3(0.1, 0.4, 0.3), Vector3(0, 0.3, 0), "paint"]]), r, "m").scale = Vector3.ONE * bomb_scale(g)
	return r

static func _blades(n: int, radius: float, w: float) -> ArrayMesh:
	var key := "bl%d_%.2f_%.2f" % [n, radius, w]
	var it := [["cyl", Vector3(0.1, 0.16, 0.1), Vector3.ZERO, "metal", X90]]
	for i in n:
		var a := TAU * i / n
		it.append(["box", Vector3(radius, w, 0.03), Vector3(cos(a), sin(a), 0) * radius * 0.5, "dark", Vector3(8, 0, rad_to_deg(a))])
	return _mesh(key, it)

# ---------- Готовые машины ----------

static func _add(d: Dictionary, id: String, x: int, y: int, z: int, rot := 0, sym := true) -> void:
	d[Vector3i(x, y, z)] = [id, rot]
	if sym and x != 0:
		d[Vector3i(-x, y, z)] = [id, mirror_rot(rot)]

const TEMPLATES := ["Танк", "Бронемашина", "Самолёт", "Реактивный", "Вертолёт", "Катер"]

static func _in(d: Dictionary, x: int, y: int, z: int, g: Dictionary) -> void:
	for c in [Vector3i(x, y, z), Vector3i(-x, y, z)]:
		if d.has(c):
			d[c] = [d[c][0], d[c][1], g.duplicate()]

static func template(n: String) -> Dictionary:
	var d := _template(n)
	match n:
		"Танк":
			_in(d, 1, 0, 2, {mod = "fuel", amt = 300})
			_in(d, 0, 0, 1, {mod = "ammo", amt = 28})
			_in(d, 1, 0, 3, {mod = "rad", amt = 300})
			_in(d, 0, 0, 0, {mod = "crew", amt = 2})
			_in(d, 0, 0, 2, {mod = "fire", amt = 2})
			_in(d, 0, 0, -1, {arm = 120})
		"Бронемашина":
			_in(d, 0, 0, 1, {mod = "fuel", amt = 200})
			_in(d, 0, 0, 0, {mod = "ammo", amt = 10})
			_in(d, 0, 0, 2, {mod = "crew", amt = 2})
		"Самолёт":
			_in(d, 0, 1, -1, {mod = "fuel", amt = 250})
			_in(d, 1, 1, -1, {dih = 5, ail = 0, flp = 80})
			_in(d, 1, 1, 4, {inc = 1.5})
			_in(d, 4, 1, -1, {dih = 5, tap = 35, ail = 70, flp = 0})
		"Реактивный":
			_in(d, 0, 1, 0, {mod = "fuel", amt = 600})
			_in(d, 0, 1, -1, {mod = "fuel", amt = 400})
			_in(d, 2, 1, 0, {tap = 20, thk = 10, swp = 14, ail = 0})
			_in(d, 5, 1, 0, {tap = 55, thk = 9, swp = 14, flp = 0})
		"Вертолёт":
			_in(d, 0, 1, 1, {mod = "fuel", amt = 400})
		"Катер":
			_in(d, 0, 0, 1, {mod = "fuel", amt = 200})
			_in(d, 0, 0, 0, {mod = "ammo", amt = 10})
	return d

static func _template(n: String) -> Dictionary:
	var d := {}
	match n:
		"Танк":
			for z in range(-3, 4):
				_add(d, "track", 2, 0, z)
				for x in 2:
					_add(d, "wedge" if z == -3 else "armor", x, 0, z)
			_add(d, "cockpit", 0, 0, -2)
			_add(d, "diesel", 0, 0, 3)
			_add(d, "turret", 0, 1, 0)
			_add(d, "lamp", 2, 1, -3)
		"Бронемашина":
			for z in range(-3, 4):
				for x in 2:
					_add(d, "wedge" if z == -3 else "frame", x, 1, z)
					if z > -3:
						_add(d, "armor" if z == -2 else "ponton", x, 0, z)
			_add(d, "cockpit", 0, 1, -2)
			_add(d, "motor", 0, 1, 2)
			_add(d, "motor", 0, 1, 3)
			_add(d, "auto", 0, 2, 0)
			_add(d, "lamp", 1, 2, -2)
			_add(d, "wheel_s", 2, 0, -2)
			_add(d, "wheel", 2, 0, 0)
			_add(d, "wheel", 2, 0, 2)
			_add(d, "screw", 0, 0, 4)
		"Самолёт":
			_add(d, "prop", 0, 1, -3)
			for z in range(-2, 5):
				_add(d, "alu", 0, 1, z)
			_add(d, "cockpit", 0, 1, 0)
			_add(d, "wing", 1, 1, -1)
			_add(d, "wing", 4, 1, -1)
			_add(d, "stab", 1, 1, 4)
			_add(d, "fin", 0, 2, 4)
			_add(d, "gear", 1, 0, 0)
			_add(d, "gear", 0, 0, -3)
			_add(d, "mg", 1, 2, -1)
			_add(d, "bomb", 0, 0, -1)
		"Реактивный":
			_add(d, "nose", 0, 1, -6)
			for z in range(-5, 4):
				_add(d, "alu", 0, 1, z)
			_add(d, "cockpit", 0, 1, -4)
			_add(d, "alu", 1, 1, 0)
			_add(d, "alu", 1, 1, 1)
			_add(d, "nose", 1, 1, -1)
			_add(d, "jet", 1, 1, 2)
			_add(d, "wing", 2, 1, 0)
			_add(d, "wing", 5, 1, 0)
			_add(d, "alu", 0, 1, 4)
			_add(d, "alu", 0, 1, 5)
			_add(d, "stab", 1, 1, 5)
			_add(d, "stab", 3, 1, 5)
			_add(d, "fin", 0, 2, 5)
			_add(d, "gear", 0, 0, -4)
			_add(d, "gear", 1, 0, 2)
			_add(d, "rockets", 3, 0, 0)
			_add(d, "bomb", 0, 0, 1)
			_add(d, "auto", 0, 0, -3)
		"Вертолёт":
			for z in range(-1, 3):
				for x in 2:
					_add(d, "alu", x, 1, z)
			_add(d, "cockpit", 0, 1, -2)
			for z in range(-1, 3):
				_add(d, "alu", 0, 2, z)
			_add(d, "rotor", 0, 3, 1)
			for z in range(3, 8):
				_add(d, "alu", 0, 2, z)
			_add(d, "tail", 0, 3, 7)
			_add(d, "stab", 1, 2, 6)
			_add(d, "gear", 1, 0, 2)
			_add(d, "gear", 0, 0, -2)
			_add(d, "rockets", 2, 1, 1)
			_add(d, "mg", 1, 1, -2)
		"Катер":
			for z in range(-4, 4):
				for x in 2:
					_add(d, "ponton", x, 0, z)
			for z in range(-2, 4):
				_add(d, "frame", 1, 1, z)
			for x in 2:
				_add(d, "wedge", x, 0, -5, 4)
				_add(d, "wedge", x, 1, -3)
			_add(d, "cockpit", 0, 1, 0)
			_add(d, "frame", 0, 1, -1)
			_add(d, "frame", 0, 1, -2)
			_add(d, "motor", 0, 1, 2)
			_add(d, "motor", 0, 1, 3)
			_add(d, "auto", 0, 2, -2)
			_add(d, "screw", 1, 0, 4)
	return d
