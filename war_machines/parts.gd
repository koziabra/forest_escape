extends RefCounted
const Hull := preload("res://hull.gd")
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
const DIM := [["sx", "Ширина", 0.1, 4, 0.05, 1.0, "м"], ["sy", "Высота", 0.1, 4, 0.05, 1.0, "м"], ["sz", "Длина", 0.1, 4, 0.05, 1.0, "м"]]
const MOVE := [["ox", "Сдвиг вбок", -1.5, 1.5, 0.05, 0.0, "м"], ["oy", "Сдвиг вверх", -1.5, 1.5, 0.05, 0.0, "м"], ["oz", "Сдвиг назад", -1.5, 1.5, 0.05, 0.0, "м"]]
const TURN := [["pit", "Наклон", -180, 180, 1, 0, "°"], ["yw", "Разворот", -180, 180, 1, 0, "°"], ["rol", "Крен", -180, 180, 1, 0, "°"]]
## Блоки, которые сливаются в гладкую оболочку.
const HULL := ["armor", "wedge", "alu", "ponton", "nose", "cockpit", "diesel", "motor"]
const RND := {"armor": 0, "wedge": 0, "alu": 100, "ponton": 45, "nose": 100, "cockpit": 0, "diesel": 0, "motor": 30}
const TURRET := [["ts", "Размер башни", 0.3, 1.6, 0.05, 1.0, "×"], ["tw", "Ширина башни", 40, 160, 5, 100, "%"], ["th", "Высота башни", 40, 220, 5, 100, "%"], ["tl", "Длина башни", 50, 180, 5, 100, "%"], ["frn", "Ширина лба", 10, 130, 5, 60, "%"], ["fsl", "Наклон лба", 0, 100, 5, 40, "%"], ["slp", "Наклон бортов", 0, 90, 5, 25, "%"], ["bus", "Кормовая ниша", 0, 220, 5, 100, "%"], ["rnd", "Скругление", 0, 100, 5, 55, "%"], ["cup", "Командирская башенка", ["Нет", "Есть", "С антенной"], 2], ["msk", "Маска пушки", ["Нет", "Литая", "Клин", "Плита"], 1]]
const BARREL := [["nb", "Число стволов", 1, 6, 1, 1, ""], ["gat", "Блок стволов", ["Рядом", "Вращается"], 0], ["bsp", "Между стволами", 1.5, 12, 0.5, 4, "калибров"], ["bth", "Толщина стенок", 50, 250, 5, 100, "%"], ["btp", "Сужение к дулу", 0, 60, 5, 25, "%"], ["muz", "Дульное устройство", ["Нет", "Однокамерный тормоз", "Двухкамерный тормоз", "Щелевой тормоз", "Пламегаситель", "Раструб", "Глушитель"], 0], ["msz", "Размер устройства", 50, 250, 5, 100, "%"], ["evc", "Эжектор", ["Нет", "Есть"], 0], ["evp", "Место эжектора", 15, 90, 5, 60, "%"], ["slv", "Кожух", ["Нет", "Термокожух", "С отверстиями"], 0], ["bcl", "Цвет ствола", ["Как машина", "Воронёный", "Стальной"], 0], ["bhx", "Ствол вбок", -1, 1, 0.05, 0, "м"], ["bhy", "Ствол вверх", -0.5, 0.8, 0.05, 0, "м"]]
const RIM := [["rim", "Размер диска", 30, 85, 5, 58, "%"], ["spk", "Спицы (0 — сплошной)", 0, 14, 1, 6, ""]]
const BLADE := [["bw", "Ширина лопасти", 40, 250, 5, 100, "%"], ["btip", "Конец лопасти", 10, 160, 5, 60, "%"], ["twst", "Крутка лопасти", 0, 45, 1, 25, "°"]]
## Форма остальных деталей.
static var EXTRA := {
	"cockpit": [["cab", "Вид кабины", ["Люк", "Фонарь", "Остекление"], 0], ["cnh", "Высота фонаря", 30, 200, 5, 100, "%"], ["cnl", "Длина фонаря", 50, 250, 5, 100, "%"], ["tint", "Тонировка", 0, 100, 5, 30, "%"]],
	"nose": [["pt", "Заострение", 0, 100, 5, 72, "%"], ["ptx", "Нос вбок", -50, 50, 5, 0, "%"], ["pty", "Нос вверх", -50, 50, 5, -10, "%"]],
	"diesel": [["grl", "Решётка сверху", ["Нет", "Есть"], 1], ["exh", "Выхлопные трубы", 0, 4, 1, 2, ""]],
	"motor": [["grl", "Решётка сверху", ["Нет", "Есть"], 1], ["exh", "Выхлопные трубы", 0, 4, 1, 1, ""]],
	"frame": [["thk", "Толщина балок", 30, 250, 10, 100, "%"], ["crs", "Раскосы", ["Нет", "Есть"], 1]],
	"tube": [["frm", "Фигура", ["Цилиндр", "Труба", "Шар", "Полусфера", "Кольцо"], 0], ["r1", "Радиус спереди", 0, 100, 5, 100, "%"], ["r2", "Радиус сзади", 0, 100, 5, 100, "%"], ["seg", "Граней", 3, 32, 1, 24, ""]],
	"track": [["fnd", "Полка над гусеницей", ["Нет", "Есть"], 1], ["skt", "Бортовой экран", ["Нет", "Ровный", "Резной"], 0], ["skh", "Высота экрана", 15, 90, 5, 45, "см"], ["lnk", "Шаг звена", 0.1, 0.35, 0.01, 0.17, "м"], ["grs", "Грунтозацепы", 0, 10, 1, 4, "см"]] + RIM,
	"wheel": RIM, "wheel_s": RIM, "gear": RIM + [["std", "Толщина стойки", 50, 250, 10, 100, "%"]],
	"screw": [["shr", "Кольцевая насадка", ["Нет", "Есть"], 0]] + BLADE,
	"prop": [["spn", "Длина кока", 20, 250, 10, 100, "%"], ["cwl", "Диаметр капота", 50, 160, 5, 100, "%"]] + BLADE,
	"jet": [["dj", "Диаметр", 50, 170, 5, 100, "%"], ["lj", "Длина", 60, 300, 5, 100, "%"], ["npt", "Раскрытие сопла", 40, 110, 5, 78, "%"]],
	"stab": [["tap", "Сужение к концу", 0, 80, 5, 25, "%"]], "fin": [["tap", "Сужение к концу", 0, 80, 5, 25, "%"]],
	"rotor": BLADE, "tail": BLADE,
	"turret": TURRET.slice(1) + BARREL, "auto": TURRET + BARREL,
	"mg": [["len", "Длина ствола", 30, 200, 5, 100, "калибров"]] + BARREL,
	"rockets": [["pdr", "Толщина блока", 50, 200, 5, 100, "%"], ["pdl", "Длина блока", 60, 300, 5, 100, "%"], ["pns", "Обтекатель", ["Нет", "Есть"], 1]],
	"bomb": [["bln", "Удлинение", 60, 200, 5, 100, "%"], ["fnn", "Стабилизаторы", 0, 8, 1, 4, ""]],
}
## Растяжение деталей, у которых нет размеров в метрах.
const STRETCH := [["kx", "Растянуть вширь", 30, 300, 5, 100, "%"], ["ky", "Растянуть вверх", 30, 300, 5, 100, "%"], ["kz", "Растянуть в длину", 30, 300, 5, 100, "%"]]
const STRETCHY := ["turret", "auto", "mg", "rockets", "bomb", "jet", "prop", "tail", "rotor", "screw", "gear"]
const TURNABLE := ["turret", "auto", "mg", "rockets", "bomb", "jet", "prop"]
const HUB := ["hbs", "Размер втулки", 40, 250, 5, 100, "%"]
## Мелкие узлы деталей.
const MORE := {
	"cockpit": [["hts", "Размер люка", 50, 150, 5, 100, "%"], ["htp", "Перископы", 0, 10, 1, 5, ""]],
	"diesel": [["exl", "Длина труб", 40, 400, 10, 100, "%"], ["exd", "Толщина труб", 50, 250, 10, 100, "%"], ["exa", "Наклон труб", -80, 80, 5, 0, "°"]],
	"motor": [["exl", "Длина труб", 40, 400, 10, 100, "%"], ["exd", "Толщина труб", 50, 250, 10, 100, "%"], ["exa", "Наклон труб", -80, 80, 5, 0, "°"]],
	"frame": [["nds", "Размер узлов", 0, 300, 10, 100, "%"]],
	"track": [["sprd", "Концевая звезда", 50, 170, 5, 100, "%"], ["sprt", "Зубья звезды", 0, 24, 1, 11, ""], ["sph", "Высота звезды", -0.3, 0.4, 0.05, 0, "м"], ["ovr", "Вынос звезды", 0, 0.9, 0.05, 0.3, "м"], ["ret", "Верхний ролик", ["Нет", "Есть"], 1], ["arw", "Толщина рычага", 40, 250, 10, 100, "%"], HUB, ["nut", "Болты", 0, 16, 1, 8, ""]],
	"wheel": [["cmb", "Развал", -25, 25, 1, 0, "°"], ["prf", "Скругление шины", 10, 200, 10, 100, "%"], HUB, ["nut", "Болты", 0, 16, 1, 8, ""], ["axl", "Толщина оси", 40, 250, 10, 100, "%"], ["spr", "Толщина пружины", 0, 250, 10, 100, "%"]],
	"wheel_s": [["cmb", "Развал", -25, 25, 1, 0, "°"], ["prf", "Скругление шины", 10, 200, 10, 100, "%"], HUB, ["nut", "Болты", 0, 16, 1, 8, ""], ["axl", "Толщина оси", 40, 250, 10, 100, "%"], ["spr", "Толщина пружины", 0, 250, 10, 100, "%"]],
	"gear": [["cmb", "Развал", -25, 25, 1, 0, "°"], ["prf", "Скругление шины", 10, 200, 10, 100, "%"], HUB, ["nut", "Болты", 0, 16, 1, 8, ""], ["dor", "Створка", ["Нет", "Есть"], 0]],
	"screw": [HUB], "tail": [HUB],
	"prop": [HUB, ["oil", "Воздухозаборник", ["Нет", "Снизу", "Сверху"], 0]],
	"rotor": [HUB, ["mst", "Высота мачты", 60, 300, 10, 100, "%"]],
	"jet": [["inl", "Воздухозаборник", 60, 130, 5, 100, "%"], ["cne", "Конус на входе", 0, 400, 10, 100, "%"]],
	"wing": [["ailw", "Ширина рулей", 15, 45, 1, 29, "%"], ["wlt", "Законцовка вверх", 0, 1.5, 0.05, 0, "м"]],
	"stab": [["ch", "Ширина", 0.5, 1.8, 0.05, 1.0, "м"], ["thk", "Толщина профиля", 4, 24, 1, 9, "%"], ["ailw", "Ширина руля", 15, 45, 1, 29, "%"], ["wlt", "Шайба на конце", 0, 1.5, 0.05, 0, "м"]],
	"fin": [["ch", "Ширина", 0.5, 1.8, 0.05, 1.0, "м"], ["thk", "Толщина профиля", 4, 24, 1, 9, "%"], ["ailw", "Ширина руля", 15, 45, 1, 29, "%"]],
	"turret": [["cps", "Размер башенки", 40, 180, 5, 100, "%"], ["cpx", "Башенка вбок", -1, 1, 0.05, 0, "м"], ["cpz", "Башенка назад", -1, 1, 0.05, 0, "м"], ["ant", "Длина антенны", 20, 300, 10, 100, "%"], ["smk", "Дымовые гранатомёты", 0, 12, 1, 0, ""], ["bsk", "Корзина сзади", ["Нет", "Есть"], 0], ["rng", "Погон", 50, 130, 5, 100, "%"]],
	"auto": [["cps", "Размер башенки", 40, 180, 5, 100, "%"], ["cpx", "Башенка вбок", -1, 1, 0.05, 0, "м"], ["cpz", "Башенка назад", -1, 1, 0.05, 0, "м"], ["ant", "Длина антенны", 20, 300, 10, 100, "%"], ["smk", "Дымовые гранатомёты", 0, 12, 1, 0, ""], ["bsk", "Корзина сзади", ["Нет", "Есть"], 0], ["rng", "Погон", 50, 130, 5, 100, "%"]],
	"mg": [["pyl", "Высота крепления", 0, 200, 10, 100, "%"], ["box", "Патронный короб", ["Нет", "Есть"], 1]],
	"rockets": [["pyl", "Высота крепления", 0, 200, 10, 100, "%"]],
	"bomb": [["pyl", "Высота крепления", 0, 200, 10, 100, "%"]],
	"lamp": [["lfm", "Форма", ["Круглая", "Квадратная", "Прожектор"], 0], ["lst", "Ножка", ["Нет", "Есть"], 1], ["rng", "Дальность", 20, 200, 10, 90, "м"]],
}
## Цвета узлов: у каждого материала детали свой.
const SLOTS := {"dark": "Тёмные узлы", "metal": "Металл", "rubber": "Резина", "glass": "Стекло", "red": "Яркие узлы"}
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
	"turret": [["cal", "Калибр", 37, 203, 1, 125, "мм"], ["len", "Длина ствола", 15, 75, 1, 48, "калибров"], ["shl", "Снаряд", ["Бронебойный", "Фугасный", "Кумулятивный"], 0], ["chg", "Заряд", 60, 125, 5, 100, "%"], ["arm", "Броня башни", 10, 800, 10, 200, "мм"], ["auto", "Автомат заряжания", ["Нет", "Есть"], 0], ["spd", "Привод башни", 10, 90, 5, 34, "°/с"], ["elv", "Подъём ствола", 10, 80, 1, 18, "°"], TURRET[0]],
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
const SIZED := ["armor", "wedge", "frame", "alu", "ponton", "nose", "tube", "lamp", "cockpit", "diesel", "motor"]
const PATTERNS := ["Однотонный", "Камуфляж", "Полосы", "Цифровой"]

static var _pc := {}
static func params(id: String) -> Array:
	if not _pc.has(id):
		var a: Array = (DIM if id in SIZED else []) + PARAMS.get(id, PARAMS.get("wheel")) + EXTRA.get(id, []) + MORE.get(id, [])
		if id in HULL: a = a + [["rnd", "Скругление", 0, 100, 5, RND[id], "%"], ["pan", "Швы", ["Гладко", "Сварка", "Заклёпки"], 2 if id == "alu" or id == "nose" else 0]]
		if id in STRETCHY: a = a + STRETCH
		a = a + (MOVE if id != "track" else MOVE.slice(0, 2))
		if id in SIZED or id in TURNABLE: a = a + TURN.filter(func(t): return a.all(func(q): return q[0] != t[0]))
		_pc[id] = a
		_pi[id] = {}
		for p in a: _pi[id][p[0]] = p
	return _pc[id]
static var _pi := {}

## Значение настройки с подстановкой стандартного и ограничением диапазона.
static func val(id: String, g: Dictionary, key: String) -> float:
	if not _pi.has(id): params(id)
	var p = _pi[id].get(key)
	if p == null:
		return 0.0
	if p[2] is Array:
		return clampi(int(g.get(key, p[3])), 0, p[2].size() - 1)
	return clampf(float(g.get(key, 32.0 if key == "str" and id == "wheel_s" else p[5])), p[2], p[3])

## Углы блока в его собственной системе координат, с учётом размеров, заострения и лепки.
static func corners(id: String, g: Dictionary) -> PackedVector3Array:
	var d := Vector3(val(id, g, "sx"), val(id, g, "sy"), val(id, g, "sz"))
	var cor = g.get("cor")
	var out := PackedVector3Array()
	for i in 8:
		var p := Hull.unit(i)
		if id == "wedge" and i & 2 and not i & 4:
			p.y = -0.5
		elif id == "nose" and not i & 4:
			var k := 1.0 - val(id, g, "pt") / 100.0
			p = Vector3(p.x * k + val(id, g, "ptx") / 100.0, p.y * k + val(id, g, "pty") / 100.0, p.z)
		p *= d
		if cor is Array and cor.size() == 24:
			p += Vector3(cor[i * 3], cor[i * 3 + 1], cor[i * 3 + 2])
		out.append(p)
	return out

## Настройки для детали по другую сторону зеркала.
static func mirror_cfg(g: Dictionary) -> Dictionary:
	var o := g.duplicate(true)
	for k in ["yw", "rol", "ptx", "cpx", "bhx", "mx"]:
		if o.has(k): o[k] = -float(o[k])
	if g.has("cor"):
		var c := []
		c.resize(24)
		for i in 8:
			for a in 3: c[(i ^ 1) * 3 + a] = float(g.cor[i * 3 + a]) * (-1.0 if a == 0 else 1.0)
		o.cor = c
	return o

## Границы детали до лепки, в координатах её узла.
static func _box0(id: String, s: float, g: Dictionary) -> AABB:
	match id:
		"wing", "stab", "fin":
			var sp := val(id, g, "sp")
			var ch := val(id, g, "ch")
			var t := maxf(ch * val(id, g, "thk") / 100.0, 0.1)
			var up := sp * tan(deg_to_rad(val(id, g, "dih")))
			var bk := sp * tan(deg_to_rad(val(id, g, "swp")))
			var z0 := -0.5 + minf(bk, 0.0)
			var zl := ch + absf(bk)
			if id == "fin": return AABB(Vector3(-t * 0.5, -0.5, z0), Vector3(t, sp, zl))
			return AABB(Vector3(-0.5 if s > 0.0 else 0.5 - sp, minf(up, 0.0) - t * 0.5, z0), Vector3(sp, t + absf(up), zl))
		"turret", "auto":
			var b := AABB(Vector3(0, -0.4, 0), Vector3.ZERO)
			for c in _cage(id, g):
				for q in c.p: b = b.expand(q)
			return b
		"rotor": return AABB(Vector3(-0.5, -0.52, -0.65), Vector3(1, 1.25, 1.3))
		"track": return AABB(Vector3(-0.5, -0.3, -0.5), Vector3(1, 0.82, 1))
		"gear": return AABB(Vector3(-0.15, -0.45, -0.15), Vector3(0.3, 0.95, 0.5))
		"wheel", "wheel_s": return AABB(Vector3(-0.5, -0.25, -0.2), Vector3(1, 0.7, 0.4))
	var z := _size0(id, g)
	return AABB(-z * 0.5, z)

## Деталь растянута или вылеплена вручную?
static func warped(id: String, g: Dictionary) -> bool:
	if id in HULL: return false
	if g.has("cor"): return true
	return id in STRETCHY and (val(id, g, "kx") != 100.0 or val(id, g, "ky") != 100.0 or val(id, g, "kz") != 100.0)

## Восемь углов любой детали в координатах её узла.
static func cage(id: String, s: float, g: Dictionary) -> PackedVector3Array:
	if id in HULL: return corners(id, g)
	var b := _box0(id, s, g)
	var k := Vector3(val(id, g, "kx"), val(id, g, "ky"), val(id, g, "kz")) / 100.0 if id in STRETCHY else Vector3.ONE
	var o := b.get_center()
	if id in ["turret", "auto"]: o.y = b.position.y # башня растёт от погона вверх
	var cor = g.get("cor")
	var out := PackedVector3Array()
	for i in 8:
		var p := b.position + b.size * (Hull.unit(i) + Vector3.ONE * 0.5)
		p = o + (p - o) * k
		if cor is Array and cor.size() == 24: p += Vector3(cor[i * 3], cor[i * 3 + 1], cor[i * 3 + 2])
		out.append(p)
	return out

## Коэффициенты трилинейного сдвига: [границы, 8 векторов].
static func warp_of(id: String, s: float, g: Dictionary) -> Array:
	var b := _box0(id, s, g)
	b.size = b.size.max(Vector3.ONE * 0.02)
	var p := cage(id, s, g)
	var d := PackedVector3Array()
	for i in 8: d.append(p[i] - (b.position + b.size * (Hull.unit(i) + Vector3.ONE * 0.5)))
	return [b, d[0], d[1] - d[0], d[2] - d[0], d[4] - d[0], d[3] - d[1] - d[2] + d[0], d[5] - d[1] - d[4] + d[0], d[6] - d[2] - d[4] + d[0], d[7] - d[3] - d[5] - d[6] + d[1] + d[2] + d[4] - d[0]]

## Сдвиг точки детали. За пределами границ сдвиг как у ближайшей грани: ствол едет вместе со лбом башни.
static func nudge(w: Array, v: Vector3) -> Vector3:
	var u: Vector3 = ((v - w[0].position) / w[0].size).clampf(0.0, 1.0)
	return w[1] + w[2] * u.x + w[3] * u.y + w[4] * u.z + w[5] * (u.x * u.y) + w[6] * (u.x * u.z) + w[7] * (u.y * u.z) + w[8] * (u.x * u.y * u.z)

## Гнёт все меши детали по её восьми углам. Колёса и лопасти остаются круглыми: они крутятся.
static func _warp(r: Node3D, id: String, s: float, g: Dictionary, fine := true) -> void:
	var w := warp_of(id, s, g)
	var list := []
	var walk := func(n: Node3D, x: Transform3D, me: Callable) -> void:
		for q in n.get_children():
			if not q is Node3D or q.name == "wheel" or q.name == "module": continue
			var y: Transform3D = x * q.transform
			list.append([q, y])
			if q.name != "spin": me.call(q, y, me)
	walk.call(r, Transform3D.IDENTITY, walk)
	var at := {r: Transform3D.IDENTITY}
	for e in list:
		var n: Node3D = e[0]
		var x: Transform3D = e[1]
		if n.name in ["pitch", "spin", "light", "flame"] or n.has_meta("rest"):
			var px: Transform3D = at[n.get_parent()]
			n.position = px.affine_inverse() * (x.origin + nudge(w, x.origin))
		at[n] = at[n.get_parent()] * n.transform
		if n is MeshInstance3D and n.mesh and n.name != "spin" and n.name != "flame":
			var inv: Transform3D = at[n].affine_inverse()
			var am := ArrayMesh.new()
			for i in n.mesh.get_surface_count():
				var a: Array = n.mesh.surface_get_arrays(i)
				var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
				for j in vs.size():
					var v: Vector3 = x * vs[j]
					var o := nudge(w, v)
					if fine:
						var J := Basis(Vector3.RIGHT + (nudge(w, v + Vector3(0.01, 0, 0)) - o) * 100.0, Vector3.UP + (nudge(w, v + Vector3(0, 0.01, 0)) - o) * 100.0, Vector3.BACK + (nudge(w, v + Vector3(0, 0, 0.01)) - o) * 100.0)
						if J.determinant() > 0.02: ns[j] = (inv.basis * (J.inverse().transposed() * (x.basis * ns[j]))).normalized()
					vs[j] = inv * (v + o)
				a[Mesh.ARRAY_VERTEX] = vs
				a[Mesh.ARRAY_NORMAL] = ns
				var b := []
				b.resize(Mesh.ARRAY_MAX)
				for q in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]: b[q] = a[q]
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
				am.surface_set_material(i, n.mesh.surface_get_material(i))
			var keep := []
			for i in n.get_surface_override_material_count(): keep.append(n.get_surface_override_material(i))
			n.mesh = am
			for i in keep.size(): n.set_surface_override_material(i, keep[i])

## Площадь крыла сверху (киля — сбоку) с учётом лепки, доля от исходной.
static func plan(id: String, s: float, g: Dictionary) -> float:
	if not warped(id, g): return 1.0
	var f := func(p: Array) -> float:
		var ax := 0 if id == "fin" else 1
		var a := 0.0
		for q in ([[0, 2, 6, 4], [1, 3, 7, 5]] if id == "fin" else [[0, 1, 5, 4], [2, 3, 7, 6]]):
			a += absf((p[q[2]] - p[q[0]]).cross(p[q[3]] - p[q[1]])[ax]) * 0.25
		return a
	var b := _box0(id, s, g)
	var o := []
	for i in 8: o.append(b.position + b.size * (Hull.unit(i) + Vector3.ONE * 0.5))
	return clampf(f.call(Array(cage(id, s, g))) / maxf(f.call(o), 0.01), 0.1, 5.0)

## Площадь несущей поверхности, м².
static func lift_area(id: String, s: float, g: Dictionary) -> float:
	return val(id, g, "sp") * val(id, g, "ch") * (1.0 - (val(id, g, "tap") / 200.0 if id == "wing" else (val(id, g, "tap") - 25.0) / 230.0)) * plan(id, s, g)

## Положение узла детали в машине.
static func place(c: Vector3i, rot: int, id: String, g: Dictionary) -> Transform3D:
	return Transform3D(basis_of(rot, id, g), Vector3(c) + basis_of(rot) * offset(id, c, g))

## Границы детали относительно её центра.
static func box(id: String, g: Dictionary, s := 1.0) -> AABB:
	if id in HULL:
		var p := corners(id, g)
		var b := AABB(p[0], Vector3.ZERO)
		for q in p: b = b.expand(q)
		return b
	if warped(id, g):
		var o := center(id, Vector3i(int(s), 0, 0), g)
		var p := cage(id, s, g)
		var b := AABB(p[0] - o, Vector3.ZERO)
		for q in p: b = b.expand(q - o)
		return b
	var z := _size0(id, g)
	return AABB(-z * 0.5, z)

static func mod_amount(g: Dictionary) -> float:
	var m: Array = MODS[g.mod]
	return clampf(float(g.get("amt", m[5])), m[2], m[3])

static func mod_mass(g: Dictionary) -> float:
	if not MODS.has(g.get("mod", "")):
		return 0.0
	return MODS[g.mod][9] + MODS[g.mod][8] * mod_amount(g)

static func volume(id: String, g: Dictionary) -> float:
	var v: float = T[id].vol
	if id in HULL:
		return Hull.vol(corners(id, g)) * {"wedge": 1.0, "nose": 0.92}.get(id, v)
	if id in SIZED:
		v *= val(id, g, "sx") * val(id, g, "sy") * val(id, g, "sz")
	if warped(id, g): v *= _ratio(id, g, true)
	return v

## Во сколько раз лепка изменила объём или поверхность детали.
static func _ratio(id: String, g: Dictionary, vol := false) -> float:
	var h := g.duplicate()
	for k in ["cor", "kx", "ky", "kz"]: h.erase(k)
	var a := cage(id, 1.0, g)
	var b := cage(id, 1.0, h)
	return clampf(absf(Hull.vol(a)) / maxf(Hull.vol(b), 0.001) if vol else Hull.area(a) / maxf(Hull.area(b), 0.001), 0.05, 20.0)

## Масса самой детали без модуля.
static func mass(id: String, g: Dictionary) -> float:
	var m: float = T[id].mass
	var scl := 1.0
	if warped(id, g) and not id in ["turret", "auto", "bomb", "prop", "jet", "rotor", "wheel", "wheel_s", "track"]: scl = _ratio(id, g)
	if id in ["diesel", "motor"]:
		scl = 1.0
	elif id in HULL: # броня весит по площади настоящей поверхности
		scl = Hull.area(corners(id, g)) / {"wedge": 4.414, "nose": 3.73}.get(id, 6.0)
	elif id in SIZED:
		var a := val(id, g, "sx")
		var b := val(id, g, "sy")
		var c := val(id, g, "sz")
		scl *= (a * b + b * c + a * c) / 3.0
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
		"stab", "fin": m = 22.5 * val(id, g, "sp") * val(id, g, "ch") * (0.6 + 0.4 * val(id, g, "thk") / 9.0)
		"rotor": m = 150.0 + 0.23 * val(id, g, "pw") + 8.0 * val(id, g, "rad") * val(id, g, "bl") * val(id, g, "tw") / 0.8 * 1.0
		"tail": m = 30.0 + 40.0 * val(id, g, "rad")
		"turret":
			var ts := val(id, g, "ts")
			var bk := (0.4 + 0.6 * val(id, g, "bth") / 100.0) * (0.35 + 0.65 * val(id, g, "nb"))
			m = 900.0 + val(id, g, "arm") * 17.0 * ts * ts * _tarea(id, g) + bk * pow(val(id, g, "cal") / 125.0, 3.0) * 2200.0 * (0.4 + 0.6 * val(id, g, "len") / 48.0) + 700.0 * val(id, g, "auto")
		"auto": m = 250.0 + val(id, g, "arm") * 14.0 * pow(val(id, g, "ts"), 2.0) * _tarea(id, g) + (0.4 + 0.6 * val(id, g, "bth") / 100.0) * (0.35 + 0.65 * val(id, g, "nb")) * pow(val(id, g, "cal") / 30.0, 2.4) * 340.0 * val(id, g, "len") / 63.0
		"mg": m = 25.0 + val(id, g, "cal") * 4.7 * (0.6 + 0.4 * val(id, g, "len") / 100.0) * (0.5 + 0.5 * val(id, g, "nb"))
		"rockets": m = 50.0 + val(id, g, "n") * 25.0 * pow(val(id, g, "cal") / 80.0, 2.5)
		"bomb": m = val(id, g, "kg")
	return m * scl

static func _tarea(id: String, g: Dictionary) -> float:
	var w := val(id, g, "tw") / 100.0
	var l := val(id, g, "tl") / 100.0
	return (w * l + (w + l) * 0.5 * val(id, g, "th") / 100.0) * 0.5 * (_ratio(id, g) if warped(id, g) else 1.0)

## Доля отдачи, которую гасит дульное устройство.
static func brake(id: String, g: Dictionary) -> float:
	var k := clampf(val(id, g, "msz") / 100.0, 0.6, 1.5)
	var m := int(val(id, g, "muz"))
	if m == 0: return clampf(float(g.get("brk", 0.0)) / 100.0, 0.0, 0.6)
	return minf([0.0, 0.25, 0.4, 0.32, 0.05, -0.05, 0.1][m] * k, 0.6)

## Разброс (радианы): длинный тонкий ствол гнётся, термокожух помогает.
static func spread(id: String, g: Dictionary) -> float:
	var b: float = {"turret": 0.0005, "auto": 0.0016, "mg": 0.0025}.get(id, 0.004)
	return b * (0.4 + 0.6 * val(id, g, "len") / {"turret": 48.0, "auto": 63.0}.get(id, 100.0)) * pow(100.0 / val(id, g, "bth"), 0.8) * (0.7 if val(id, g, "slv") == 1.0 else 1.0)

## Место i-го ствола относительно оси качания.
static func barrel_at(id: String, g: Dictionary, i: int) -> Vector2:
	var n := int(val(id, g, "nb"))
	var o := Vector2(val(id, g, "bhx"), val(id, g, "bhy"))
	var d := val(id, g, "bsp") * val(id, g, "cal") / 1000.0
	if n == 1: return o
	if val(id, g, "gat") > 0.0: return o + Vector2.from_angle(TAU * i / n) * d * 0.5 / sin(PI / n)
	if n == 4: return o + Vector2((i % 2) - 0.5, (i / 2) - 0.5) * d
	return o + Vector2((i - (n - 1) * 0.5) * d, 0.0)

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
		var lk := pow(val(id, g, "len") / 100.0, 0.35)
		return {v = 850.0 * lk, m = 0.01 * pow(q, 3.0), gas = 3.0 * q * q, k = 0.0011 / q, pen = 12.0 * q * lk, boom = 0.0, dmg = 2.0 * pow(q, 2.0), reload = 60.0 / val(id, g, "rpm") / val(id, g, "nb"), tip = 0.15 + val(id, g, "len") * c / 1000.0, cal = c, brake = brake(id, g), sig = spread(id, g)}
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
	return {v = v, m = m, gas = m * v * 0.65 * chg, k = 0.0075 / c, pen = pen, boom = boom, dmg = dmg, reload = rl / val(id, g, "nb"), sig = spread(id, g), tip = (1.3 + L * c / 1000.0 * 0.72) if id == "turret" else (0.5 + L * c / 1000.0), cal = c, heat = shl == 2, brake = brake(id, g)}

const PAINTS := [["Хаки", Color(0.34, 0.39, 0.22)], ["Песок", Color(0.66, 0.56, 0.36)], ["Серый", Color(0.42, 0.46, 0.5)], ["Снег", Color(0.82, 0.85, 0.87)], ["Тёмный", Color(0.16, 0.18, 0.2)]]

static var mats := {}
static var cache := {}

static func mat(n: String) -> StandardMaterial3D:
	if mats.is_empty():
		var defs := {
			paint = [PAINTS[0][1], 0.1, 0.75], dark = [Color(0.12, 0.13, 0.13), 0.3, 0.7],
			metal = [Color(0.5, 0.51, 0.52), 0.8, 0.4], rubber = [Color(0.06, 0.06, 0.065), 0.0, 0.95],
			glass = [Color(0.05, 0.09, 0.11), 0.5, 0.06], red = [Color(0.7, 0.13, 0.1), 0.0, 0.6],
			glow = [Color(1, 0.55, 0.2), 0.0, 0.5], scorch = [Color(0.055, 0.048, 0.045), 0.55, 0.7]}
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
		mats.scorch.cull_mode = BaseMaterial3D.CULL_DISABLED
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
static func paint_mat(g: Dictionary, body: Dictionary, c: Vector3i, seam := 0) -> ShaderMaterial:
	var key := str([g.get("c1", body.get("c1")), g.get("c2", body.get("c2")), g.get("ptn", body.get("ptn")), g.get("gls", body.get("gls")), g.get("mtl", body.get("mtl")), g.get("drt", body.get("drt")), c, seam])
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
	m.set_shader_parameter("seam", seam)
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
	if g.has("yw"):
		b = b * Basis(Vector3.UP, -deg_to_rad(val(id, g, "yw")))
	if g.has("pit"):
		b = b * Basis(Vector3.RIGHT, deg_to_rad(val(id, g, "pit")))
	if g.has("rol"):
		b = b * Basis(Vector3.BACK, -deg_to_rad(val(id, g, "rol")))
	return b

static func mirror_rot(rot: int) -> int:
	return (rot / 4) * 4 + [0, 3, 2, 1][rot % 4]

## Сдвиг детали в клетке (по зеркалу x меняет знак).
static func offset(id: String, c: Vector3i, g: Dictionary) -> Vector3:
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

static func size(id: String, g := {}, s := 1.0) -> Vector3:
	return box(id, g, s).size

static func _size0(id: String, g := {}) -> Vector3:
	if id in SIZED:
		return Vector3(0.98 * val(id, g, "sx"), 0.98 * val(id, g, "sy"), val(id, g, "sz")) * (0.3 if id == "lamp" else 1.0)
	match id:
		"wing": return Vector3(val(id, g, "sp"), 0.2, val(id, g, "ch") - 0.1)
		"stab": return Vector3(val(id, g, "sp"), 0.14, 0.9 * val(id, g, "ch"))
		"fin": return Vector3(0.14, val(id, g, "sp"), 0.9 * val(id, g, "ch"))
		"turret", "auto":
			var q := val(id, g, "ts") * (1.0 if id == "turret" else 0.36)
			return Vector3(2.6 * q * val(id, g, "tw") / 100.0, 0.95 * q * val(id, g, "th") / 100.0, 2.8 * q * val(id, g, "tl") / 100.0)
		"track": return Vector3(val(id, g, "w") + 0.1, 0.75, 1)
		"wheel", "wheel_s": return Vector3(0.5, 0.6, 0.8)
		"gear": return Vector3(0.3, 0.6, 0.4)
		"mg": return Vector3(0.3, 0.3, 1)
		"rockets": return Vector3(0.8 * val(id, g, "pdr") / 100.0, 0.8 * val(id, g, "pdr") / 100.0, 0.95 * val(id, g, "pdl") / 100.0)
		"jet": return Vector3(val(id, g, "dj") / 100.0, val(id, g, "dj") / 100.0, val(id, g, "lj") / 100.0)
		"bomb": return Vector3(0.45, 0.6, 1) * bomb_scale(g)
		"tail", "screw": return Vector3(0.4, 0.5, 0.8)
	return Vector3(0.98, 0.98, 1.0)

static func bomb_scale(g: Dictionary) -> float:
	return clampf(pow(val("bomb", g, "kg") / 250.0, 0.333), 0.6, 2.0)

static func shape(id: String, g := {}, s := 1.0) -> Shape3D:
	var pts := PackedVector3Array()
	if id in HULL:
		var k := 1.0 - 0.13 * val(id, g, "rnd") / 100.0
		for p in corners(id, g): pts.append(p * Vector3(k, k, 1.0))
	elif id in ["turret", "auto"]: # наклон брони башни работает по-настоящему
		var w := warp_of(id, s, g)
		for c in _cage(id, g):
			for q in c.p: pts.append(q + nudge(w, q))
	elif warped(id, g):
		var o := center(id, Vector3i(int(s), 0, 0), g)
		for q in cage(id, s, g): pts.append(q - o)
	if not pts.is_empty():
		var cv := ConvexPolygonShape3D.new()
		cv.points = pts
		return cv
	var b := BoxShape3D.new()
	b.size = size(id, g)
	return b

## Башня — три ячейки оболочки: лоб, середина, ниша.
static func _cage(id: String, g: Dictionary) -> Array:
	var q := val(id, g, "ts") * (1.0 if id == "turret" else 0.36)
	var w := 1.28 * q * val(id, g, "tw") / 100.0
	var l := q * val(id, g, "tl") / 100.0
	var y0 := -0.4 if id == "turret" else -0.45
	var y1 := y0 + 0.8 * q * val(id, g, "th") / 100.0 * (1.0 if id == "turret" else 1.5)
	var sl := 1.0 - 0.75 * val(id, g, "slp") / 100.0
	var fw := w * val(id, g, "frn") / 100.0
	var bz := 0.75 * l + 0.85 * l * val(id, g, "bus") / 100.0
	var st := [[-1.4 * l, fw, -1.4 * l + 1.0 * l * val(id, g, "fsl") / 100.0, fw * sl, 0.0], [-0.35 * l, w, -0.3 * l, w * sl, 0.0], [0.75 * l, w, 0.7 * l, w * sl, 0.0], [bz, w * 0.72, bz - 0.05, w * 0.72 * sl, 0.22 * (y1 - y0)]]
	var out := []
	for i in 3:
		if i == 2 and val(id, g, "bus") < 1.0: continue
		var p := PackedVector3Array()
		for c in 8:
			var e: Array = st[i + (1 if c & 4 else 0)]
			var sx := 1.0 if c & 1 else -1.0
			p.append(Vector3(e[3] * sx, y1 - e[4] * 0.3, e[2]) if c & 2 else Vector3(e[1] * sx, y0 + e[4], e[0]))
		out.append({k = 0, p = p, r = val(id, g, "rnd") / 100.0})
	return out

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
			pm.radial_segments = 24
			pm.rings = 12
		elif it[0] == "lathe":
			pm = _indexed(Hull.lathe(it[1], it[5] if it.size() > 5 else 24))
		elif it[0] == "mesh":
			pm = _indexed(it[1])
		else:
			pm = CylinderMesh.new() # размер: (верхний радиус, высота, нижний радиус)
			pm.top_radius = it[1].x
			pm.height = it[1].y
			pm.bottom_radius = it[1].z
			pm.radial_segments = 20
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

## Для склейки у всех мешей должны быть индексы.
static func _indexed(m: Mesh) -> ArrayMesh:
	var a := Hull.soup(m, 0)
	var ix := PackedInt32Array(range(a[Mesh.ARRAY_VERTEX].size()))
	var b := []
	b.resize(Mesh.ARRAY_MAX)
	for q in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]: b[q] = a[q]
	if b[Mesh.ARRAY_TEX_UV] == null or b[Mesh.ARRAY_TEX_UV].size() != ix.size():
		var u := PackedVector2Array()
		u.resize(ix.size())
		b[Mesh.ARRAY_TEX_UV] = u
	b[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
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
static func _airfoil(key: String, sp: float, ch: float, tap: float, thk: float, cam: float, swp: float, dih: float, s: float, cut := 0.72) -> ArrayMesh:
	var k := "%s%s" % [key, [sp, ch, tap, thk, cam, swp, dih, s, cut]]
	if cache.has(k):
		return cache[k]
	var prof: Array[Vector2] = [] # (доля хорды, высота)
	var xs := [0.0, 0.015, 0.06, 0.15, 0.3, 0.5, cut]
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

## Оболочка одного блока, без соседей.
static func _single(id: String, g: Dictionary) -> ArrayMesh:
	var key := "h" + id + str([corners(id, g), val(id, g, "rnd"), val(id, g, "cab")])
	if not cache.has(key):
		if cache.size() > 1500: cache.clear()
		cache[key] = _surf(Hull.build([{k = 0, p = corners(id, g), r = val(id, g, "rnd") / 100.0, m = _faces(id, g)}], 2).meshes.get(0, {}), id, g)
	return cache[key]

static func _faces(id: String, g: Dictionary) -> Array:
	if id == "cockpit" and val(id, g, "cab") == 2.0:
		return ["glass", "glass", "paint", "paint", "glass", "paint"]
	return ["paint", "paint", "paint", "paint", "paint", "paint"]

static func _surf(by: Dictionary, _id := "", _g := {}) -> ArrayMesh:
	var am := ArrayMesh.new()
	for m in by:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, by[m])
		am.surface_set_material(am.get_surface_count() - 1, mat(m))
	return am

## Сшивает все блоки корпуса в одну гладкую поверхность. nodes: клетка -> узел. Возвращает внутренние грани.
static func skin(design: Dictionary, nodes: Dictionary, body := {}, level := 2) -> Dictionary:
	var cells := []
	var occ := {}
	for c in design:
		occ[c] = design[c][0]
	for c in design:
		var id: String = design[c][0]
		if not id in HULL or not nodes.has(c): continue
		var g: Dictionary = design[c][2] if design[c].size() > 2 else {}
		var tr := place(c, design[c][1], id, g)
		var p := PackedVector3Array()
		for q in corners(id, g): p.append(tr * q)
		var cap := 0
		for d in 6: # к винту, турбине и мотору корпус подходит ровным срезом
			if occ.get(c + Vector3i((basis_of(design[c][1]) * Hull.DIRS[d]).round()), "") in ["prop", "jet", "tail", "rotor", "screw"]:
				cap |= 1 << d
		cells.append({k = c, p = p, r = val(id, g, "rnd") / 100.0, m = _faces(id, g), cap = cap, inv = tr.affine_inverse()})
	if cells.size() > 160: level = mini(level, 1)
	var h := Hull.build(cells, level)
	for q in cells:
		var c: Vector3i = q.k
		var mi: MeshInstance3D = nodes[c].get_node("m")
		mi.mesh = _surf(h.meshes.get(c, {}))
		_paint(mi, design[c][2] if design[c].size() > 2 else {}, body, c, design[c][0])
		if nodes[c].has_node("top"): # люк или решётка видны, только если сверху ничего нет
			nodes[c].get_node("top").visible = h.open.get(c, 0) & 8 != 0
		if nodes[c].has_node("back"):
			nodes[c].get_node("back").visible = h.open.get(c, 0) & 32 != 0
	return h.inner

static func _paint(mi: MeshInstance3D, g: Dictionary, body: Dictionary, c: Vector3i, id: String) -> void:
	if mi.mesh == null: return
	for i in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(i) == mat("paint"):
			mi.set_surface_override_material(i, paint_mat(g, body, c, int(val(id, g, "pan")) if id in HULL and mi.name == "m" else 0))
		else:
			var t := tint(mi.get_active_material(i), g, body, mi.mesh.surface_get_material(i))
			if t: mi.set_surface_override_material(i, t)

## Перекрашенный материал узла или null, если цвет не меняли.
static func tint(m: Material, g: Dictionary, body: Dictionary, base: Material) -> Material:
	for k in SLOTS:
		if base != mat(k): continue
		var h = g.get("k_" + k, body.get("k_" + k))
		if h == null: return null
		var key := "%s%s%s" % [k, h, m.get_instance_id()]
		if not tints.has(key):
			if tints.size() > 400: tints.clear()
			var q: StandardMaterial3D = m.duplicate()
			var a := q.albedo_color.a
			q.albedo_color = Color(str(h))
			q.albedo_color.a = a
			tints[key] = q
		return tints[key]
	return null
static var tints := {}

## Площадка на грани блока: середина, наклон и размер.
static func _pad(id: String, g: Dictionary, f: int) -> Array:
	var p := corners(id, g)
	var q: Array = Hull.FACES[f]
	var o: Vector3 = (p[q[0]] + p[q[1]] + p[q[2]] + p[q[3]]) * 0.25
	var n := (p[q[2]] - p[q[0]]).cross(p[q[1]] - p[q[3]]).normalized()
	if n.length() < 0.5: n = Hull.DIRS[f]
	var fw := Vector3.BACK if f == 3 else Vector3.UP
	var x := (n.cross(fw) if f == 3 else fw.cross(n)).normalized()
	return [Transform3D(Basis(x, n, x.cross(n)), o - n * 0.09 * val(id, g, "rnd") / 100.0), p[1].distance_to(p[0]) if f != 3 else (p[3].distance_to(p[2]) + p[7].distance_to(p[6])) * 0.5]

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
static func visual(id: String, c: Vector3i, g := {}, body := {}, fine := true) -> Node3D:
	var r := _visual(id, c, g)
	if id in SIZED and not id in HULL:
		var z := Vector3(val(id, g, "sx"), val(id, g, "sy"), val(id, g, "sz"))
		for n in r.get_children():
			n.position *= z
			n.scale = z
	if warped(id, g): _warp(r, id, float(side(c)), g, fine)
	for m in r.find_children("*", "MeshInstance3D", true, false):
		_paint(m, g, body, c, id)
	if r.has_node("wheel"): r.get_node("wheel").set_meta("body", body)
	if id in HOLLOW and MODS.has(g.get("mod", "")):
		var mm := _mi(_mesh("mod" + g.mod, _module(g.mod)), r, "module", box(id, g).get_center() + mod_shift(g))
		mm.scale = (box(id, g).size * 0.62 * clampf(float(g.get("ms", 100)) / 100.0, 0.3, 1.5)).max(Vector3.ONE * 0.1)
		var mt := StandardMaterial3D.new()
		mt.albedo_color = MODS[g.mod][7]
		mt.emission_enabled = true
		mt.emission = MODS[g.mod][7] * 0.45
		mm.material_override = mt
		mm.visible = false
	return r

## Место модуля внутри блока.
static func mod_shift(g: Dictionary) -> Vector3:
	return Vector3(float(g.get("mx", 0)), float(g.get("my", 0)), float(g.get("mz", 0))).clampf(-0.5, 0.5)

## Вид модулей на рентгене.
static func _module(m: String) -> Array:
	match m:
		"fuel": return [["ball", Vector3(1, 1, 1), Vector3.ZERO, "paint"], ["cyl", Vector3(0.12, 0.2, 0.12), Vector3(0.2, 0.5, 0), "paint"]]
		"ammo":
			var a := []
			for i in 9: a.append(["lathe", [Vector2(-0.45, 0), Vector2(-0.45, 0.13), Vector2(0.15, 0.13), Vector2(0.5, 0.0)], Vector3((i % 3) * 0.33 - 0.33, (i / 3) * 0.33 - 0.33, 0), "paint", Vector3.ZERO, 12])
			return a
		"rad":
			var a := []
			for i in 7: a.append(["box", Vector3(0.06, 0.9, 0.9), Vector3(-0.45 + i * 0.15, 0, 0), "paint"])
			return a
		"crew": return [["ball", Vector3(0.4, 0.4, 0.4), Vector3(0, 0.3, 0), "paint"], ["cyl", Vector3(0.22, 0.6, 0.3), Vector3(0, -0.2, 0), "paint"]]
		"fire": return [["cyl", Vector3(0.22, 0.8, 0.22), Vector3.ZERO, "paint"], ["cyl", Vector3(0.08, 0.2, 0.08), Vector3(0, 0.45, 0), "paint"]]
		"gyro": return [["cyl", Vector3(0.5, 0.18, 0.5), Vector3.ZERO, "paint"], ["cyl", Vector3(0.06, 1.0, 0.06), Vector3.ZERO, "paint"]]
		"box": return [["cyl", Vector3(0.45, 0.5, 0.45), Vector3(0, 0, -0.2), "paint", X90], ["cyl", Vector3(0.28, 0.5, 0.35), Vector3(0, 0, 0.25), "paint", X90]]
	return [["box", Vector3(1, 1, 1), Vector3.ZERO, "paint"]]

static func _visual(id: String, c: Vector3i, g: Dictionary) -> Node3D:
	var r := Node3D.new()
	var s := float(side(c))
	var B := Vector3(0.98, 0.98, 0.98)
	match id:
		"cockpit", "armor", "wedge", "alu", "ponton", "nose", "diesel", "motor":
			_mi(_single(id, g), r, "m")
			var pd := _pad(id, g, 3)
			var pw: float = pd[1]
			if id == "cockpit" and val(id, g, "cab") < 2.0:
				var it := [["lathe", [Vector2(-0.05, 0.34), Vector2(0.03, 0.34), Vector2(0.07, 0.3), Vector2(0.07, 0.0)], Vector3.ZERO, "paint", X90], ["cyl", Vector3(0.05, 0.05, 0.05), Vector3(0.18, 0.09, 0), "metal"]]
				var pn := int(val(id, g, "htp"))
				for i in pn:
					var a := (i - (pn - 1) * 0.5) * 0.6
					it.append(["box", Vector3(0.14, 0.09, 0.07), Vector3(sin(a) * 0.42, 0.05, -cos(a) * 0.42), "glass", Vector3(0, -rad_to_deg(a), 0)])
				var n := _mi(_mesh("hatch%d" % pn, it), r, "top")
				if val(id, g, "cab") == 1.0:
					n.mesh = _mesh("canopy%.0f" % val(id, g, "tint"), [["ball", Vector3(0.78, 0.95, 1.5), Vector3.ZERO, "glass"], ["mesh", _hoop(), Vector3(0, 0, -0.28), "paint"], ["mesh", _hoop(), Vector3(0, 0, 0.3), "paint"], ["box", Vector3(0.05, 0.03, 1.2), Vector3(0, 0.46, 0), "paint"]])
					var gm: StandardMaterial3D = mat("glass").duplicate()
					gm.albedo_color = Color(0.45, 0.62, 0.7).lerp(Color(0.02, 0.03, 0.04), val(id, g, "tint") / 100.0)
					gm.albedo_color.a = 0.45 + 0.5 * val(id, g, "tint") / 100.0
					gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					for i in n.mesh.get_surface_count():
						if n.mesh.surface_get_material(i) == mat("glass"): n.set_surface_override_material(i, gm)
				n.transform = pd[0]
				if val(id, g, "cab") == 0.0: n.transform.basis *= val(id, g, "hts") / 100.0
				if val(id, g, "cab") == 1.0: n.transform.basis = n.transform.basis.scaled_local(Vector3(pw, val(id, g, "cnh") / 100.0, val(id, g, "cnl") / 100.0))
			if id in ["diesel", "motor"]:
				if val(id, g, "grl") > 0.0:
					var it := [["box", Vector3(0.84, 0.04, 0.84), Vector3(0, 0.0, 0), "dark"]]
					for i in 8: it.append(["box", Vector3(0.8, 0.02, 0.07), Vector3(0, 0.035, -0.36 + i * 0.103), "metal", Vector3(35, 0, 0)])
					_mi(_mesh("grille", it), r, "top").transform = pd[0].scaled_local(Vector3(pw, 1, 1))
				var ex := int(val(id, g, "exh"))
				if ex > 0:
					var it := []
					var xl := 0.24 * val(id, g, "exl") / 100.0
					var xr := 0.06 * val(id, g, "exd") / 100.0
					for i in ex: it.append(["lathe", [Vector2(-0.05, xr), Vector2(xl - 0.02, xr), Vector2(xl, xr * 0.85), Vector2(xl * 0.4, xr * 0.75), Vector2(xl * 0.4, 0.0)], Vector3((i - (ex - 1) * 0.5) * 0.24, 0, -0.25), "dark", X90 + Vector3(val(id, g, "exa"), 0, 0), 14])
					_mi(_mesh("exh%s" % [[ex, xl, xr, val(id, g, "exa")]], it), r, "back").transform = _pad(id, g, 5)[0]
		"frame":
			var it := []
			var t := 0.04 * val(id, g, "thk") / 100.0
			for a in [-0.46, 0.46]:
				for b in [-0.46, 0.46]:
					for rt in [Z90, Vector3.ZERO, X90]:
						it.append(["cyl", Vector3(t, 0.96, t), {Z90: Vector3(0, a, b), Vector3.ZERO: Vector3(a, 0, b), X90: Vector3(a, b, 0)}[rt], "paint", rt])
					if val(id, g, "nds") > 0.0:
						for q in [-0.46, 0.46]: it.append(["ball", Vector3.ONE * t * 3.0 * val(id, g, "nds") / 100.0, Vector3(a, b, q), "metal"])
			if val(id, g, "crs") > 0.0:
				for x in [-0.46, 0.46]:
					it.append(["cyl", Vector3(t * 0.7, 1.28, t * 0.7), Vector3(x, 0, 0), "dark", Vector3(45, 0, 0)])
				it.append(["cyl", Vector3(t * 0.7, 1.28, t * 0.7), Vector3(0, -0.46, 0), "dark", Vector3(90, 45, 0)])
			_mi(_mesh("frame%s" % [[t, val(id, g, "crs"), val(id, g, "nds")]], it), r, "m")
		"track":
			var w := val(id, g, "w")
			var aw := val(id, g, "arw") / 100.0
			var it := [["cyl", Vector3(0.06 * aw, 0.4, 0.06 * aw), Vector3(-0.3 * s, -0.2, 0.12), "metal", Vector3(40, 0, 0)], ["cyl", Vector3(0.09 * aw, 0.3, 0.09 * aw), Vector3(-0.35 * s, -0.05, 0), "dark", Z90]]
			if val(id, g, "ret") > 0.0: it.append(["lathe", [Vector2(-w * 0.4, 0), Vector2(-w * 0.4, 0.09), Vector2(w * 0.4, 0.09), Vector2(w * 0.4, 0)], Vector3(0, 0.31, 0), "dark", Vector3(0, 90, 0), 14])
			if val(id, g, "fnd") > 0.0:
				it.append(["box", Vector3(0.95, 0.035, 1), Vector3(0, 0.5, 0), "paint"])
				it.append(["box", Vector3(0.03, 0.09, 1), Vector3(0.47 * s, 0.46, 0), "paint"])
			var sk := val(id, g, "skh") / 100.0
			if val(id, g, "skt") > 0.0:
				it.append(["box", Vector3(0.03, sk, 0.99), Vector3(0.48 * s, 0.5 - sk * 0.5, 0), "paint"])
				if val(id, g, "skt") > 1.0:
					it.append(["box", Vector3(0.03, 0.18, 0.55), Vector3(0.48 * s, 0.45 - sk, 0), "paint"])
					for q in [-0.3, 0.3]: it.append(["cyl", Vector3(0.03, 0.04, 0.03), Vector3(0.5 * s, 0.4, q), "metal", Z90])
			_mi(_mesh("trk%s" % [[s, w, aw, val(id, g, "ret"), val(id, g, "fnd"), val(id, g, "skt"), sk]], it), r, "m")
			var wr := val(id, g, "r")
			var wm := _mi(_mesh("rw%s" % [[w, wr, val(id, g, "hbs"), val(id, g, "nut"), val(id, g, "rim"), val(id, g, "spk")]], _wheel(wr, w * 0.82, val(id, g, "rim") / 100.0 + 0.2, int(val(id, g, "spk")), 0, true, g, id)), r, "wheel", Vector3(0, -0.42, 0))
			wm.set_meta("r", wr + 0.03)
			wm.set_meta("w", w)
			wm.set_meta("g", g)
		"wheel", "wheel_s":
			var ax := val(id, g, "axl") / 100.0
			var sg := val(id, g, "spr") / 100.0
			var it := [["cyl", Vector3(0.07 * ax, 0.9, 0.07 * ax), Vector3(0, -0.1, 0), "dark", Z90]]
			if sg > 0.0:
				it.append(["cyl", Vector3(0.05 * sg, 0.6, 0.05 * sg), Vector3(-0.3 * s, 0.15, 0), "metal"])
				for i in 6: it.append(["lathe", [Vector2(-0.018, 0.075 * sg), Vector2(0, 0.1 * sg), Vector2(0.018, 0.075 * sg), Vector2(-0.018, 0.075 * sg)], Vector3(-0.3 * s, 0.06 + i * 0.055, 0), "red", X90 + Vector3(0, 0, 6), 14])
			_mi(_mesh("axle%s" % [[s, ax, sg]], it), r, "m")
			_mi(_mesh("ty%s" % [[val(id, g, "prf"), val(id, g, "hbs"), val(id, g, "nut"), val(id, g, "r"), val(id, g, "w"), val(id, g, "rim"), val(id, g, "spk"), val(id, g, "tyre")]], _wheel(val(id, g, "r"), val(id, g, "w"), val(id, g, "rim") / 100.0, int(val(id, g, "spk")), int(val(id, g, "tyre")), false, g, id)), r, "wheel", Vector3(0, -0.3, 0)).rotation.z = deg_to_rad(val(id, g, "cmb")) * s
		"gear":
			var q := 0.055 * val(id, g, "std") / 100.0
			var it := [["cyl", Vector3(q * 1.3, 0.5, q * 1.3), Vector3(0, 0.25, 0), "paint"], ["cyl", Vector3(q, 0.6, q), Vector3(0, -0.15, 0), "metal"], ["cyl", Vector3(q * 0.6, 0.5, q * 0.6), Vector3(0, 0.1, 0.16), "dark", Vector3(35, 0, 0)]]
			if val(id, g, "dor") > 0.0: it.append(["box", Vector3(0.025, 0.6, 0.42), Vector3((val(id, g, "w") * 0.5 + 0.06) * s, 0.0, 0), "paint", Vector3(0, 0, 6.0 * s)])
			_mi(_mesh("gear%s" % [[q, s, val(id, g, "dor"), val(id, g, "w")]], it), r, "m")
			_mi(_mesh("gw%s" % [[val(id, g, "prf"), val(id, g, "hbs"), val(id, g, "nut"), val(id, g, "r"), val(id, g, "w"), val(id, g, "rim"), val(id, g, "spk")]], _wheel(val(id, g, "r"), val(id, g, "w"), val(id, g, "rim") / 100.0, int(val(id, g, "spk")), 1, false, g, id)), r, "wheel", Vector3(0, -0.5, 0)).rotation.z = deg_to_rad(val(id, g, "cmb")) * s
		"screw":
			var d := val(id, g, "dia") * 0.5
			var it := [["lathe", [Vector2(-0.35, 0.05), Vector2(-0.2, 0.12), Vector2(0.15, 0.13), Vector2(0.4, 0.05), Vector2(0.45, 0)], Vector3(0, -0.2, 0), "metal"], ["mesh", Hull.blade(0.7, 0.35, 0, 0, 0.8), Vector3(0, -0.15, -0.2), "dark", Vector3(0, 90, 90)]]
			if val(id, g, "shr") > 0.0:
				it.append(["lathe", [Vector2(-0.14, d + 0.07), Vector2(0.1, d + 0.1), Vector2(0.16, d + 0.06), Vector2(0.1, d + 0.03), Vector2(-0.14, d + 0.03), Vector2(-0.14, d + 0.07)], Vector3(0, -0.2, 0.38), "paint"])
			_mi(_mesh("scr%.2f%.0f" % [d, val(id, g, "shr")], it), r, "m")
			_mi(_blades(id, g, d, 0.32 * d / 0.36), r, "spin", Vector3(0, -0.2, 0.38))
		"prop":
			var k := 0.48 * val(id, g, "cwl") / 100.0
			var it := [["lathe", [Vector2(-0.5, 0.47), Vector2(-0.2, lerpf(0.47, k, 0.7)), Vector2(0.2, k), Vector2(0.4, k * 0.95), Vector2(0.48, k * 0.8), Vector2(0.47, k * 0.62), Vector2(0.3, k * 0.6), Vector2(0.3, 0)], Vector3.ZERO, "paint"], ["cyl", Vector3(k * 0.6, 0.02, k * 0.6), Vector3(0, 0, -0.32), "dark", X90], ["lathe", [Vector2(-0.3, 0.05), Vector2(-0.1, 0.06), Vector2(0.0, 0.045), Vector2(-0.05, 0)], Vector3(k, -0.15, 0.1), "dark", Vector3(0, 160, 0), 12], ["lathe", [Vector2(-0.3, 0.05), Vector2(-0.1, 0.06), Vector2(0.0, 0.045), Vector2(-0.05, 0)], Vector3(-k, -0.15, 0.1), "dark", Vector3(0, 200, 0), 12]]
			var ol := int(val(id, g, "oil"))
			if ol > 0: it.append(["lathe", [Vector2(-0.35, 0.05), Vector2(0.0, k * 0.36), Vector2(0.3, k * 0.4), Vector2(0.36, k * 0.34), Vector2(0.25, k * 0.28), Vector2(0.25, 0)], Vector3(0, k * (-0.85 if ol == 1 else 0.85), 0), "paint"])
			_mi(_mesh("prop%s" % [[k, ol]], it), r, "m")
			var sp := 0.42 * val(id, g, "spn") / 100.0
			var b := _mi(_blades(id, g, val(id, g, "dia") * 0.5, 0.22), r, "spin", Vector3(0, 0, -0.55))
			_mi(_mesh("spn%.2f" % sp, [["lathe", [Vector2(-0.1, 0.2), Vector2(0.05, 0.21), Vector2(sp * 0.4, 0.18), Vector2(sp * 0.75, 0.1), Vector2(sp * 0.95, 0.03), Vector2(sp, 0)], Vector3.ZERO, "red"]]), b, "cone")
		"jet":
			var k := 0.47 * val(id, g, "dj") / 100.0
			var l := val(id, g, "lj") / 100.0
			var np := k * val(id, g, "npt") / 100.0
			var iq := val(id, g, "inl") / 100.0
			var cn := val(id, g, "cne") / 100.0 + 0.01
			_mi(_mesh("jet%s" % [[k, l, np, val(id, g, "inl"), val(id, g, "cne")]], [["lathe", [Vector2(-0.62 * l, k * 0.9), Vector2(-0.3 * l, k), Vector2(0.2 * l, k), Vector2(0.42 * l, k * 0.94 * iq), Vector2(0.5 * l, k * 0.84 * iq), Vector2(0.47 * l, k * 0.76 * iq), Vector2(0.2 * l, k * 0.74)], Vector3.ZERO, "paint"], ["cyl", Vector3(k * 0.76, 0.03, k * 0.76), Vector3(0, 0, -0.25 * l), "dark", X90], ["lathe", [Vector2(0, 0.12), Vector2(0.12 * cn, 0.08), Vector2(0.2 * cn, 0)], Vector3(0, 0, -0.25 * l), "metal"], ["lathe", [Vector2(-0.88 * l, np), Vector2(-0.6 * l, k * 0.9)], Vector3.ZERO, "dark"], ["lathe", [Vector2(-0.55 * l, k * 0.7), Vector2(-0.88 * l, np * 0.95)], Vector3.ZERO, "metal"], ["cyl", Vector3(k * 0.7, 0.02, k * 0.7), Vector3(0, 0, 0.56 * l), "dark", X90]]), r, "m")
			_mi(_mesh("flame%.2f" % np, [["lathe", [Vector2(-1.4, 0), Vector2(-0.6, np * 0.55), Vector2(0, np * 0.85), Vector2(0, 0)], Vector3.ZERO, "glow"]]), r, "flame", Vector3(0, 0, 0.8 * l)).visible = false
		"lamp":
			var it := []
			match int(val(id, g, "lfm")):
				0: it = [["cyl", Vector3(0.14, 0.16, 0.11), Vector3.ZERO, "paint", Vector3(-90, 0, 0)], ["cyl", Vector3(0.12, 0.02, 0.12), Vector3(0, 0, -0.085), "glass", X90]]
				1: it = [["box", Vector3(0.28, 0.22, 0.16), Vector3.ZERO, "paint"], ["box", Vector3(0.24, 0.18, 0.02), Vector3(0, 0, -0.085), "glass"]]
				2: it = [["lathe", [Vector2(-0.2, 0), Vector2(-0.18, 0.1), Vector2(-0.05, 0.17), Vector2(0.09, 0.19), Vector2(0.09, 0.165), Vector2(0.0, 0.15)], Vector3.ZERO, "paint"], ["cyl", Vector3(0.165, 0.02, 0.165), Vector3(0, 0, -0.07), "glass", X90], ["box", Vector3(0.33, 0.015, 0.015), Vector3(0, 0, -0.09), "metal"], ["box", Vector3(0.015, 0.33, 0.015), Vector3(0, 0, -0.09), "metal"]]
			if val(id, g, "lst") > 0.0: it.append(["box", Vector3(0.05, 0.4, 0.05), Vector3(0, -0.25, 0.03), "dark"])
			_mi(_mesh("lamp%s" % [[val(id, g, "lfm"), val(id, g, "lst")]], it), r, "m")
			var l := SpotLight3D.new()
			l.name = "light"
			l.light_energy = val(id, g, "lum")
			l.spot_range = val(id, g, "rng")
			l.light_color = Color(str(g.get("lc", "fff2d8")))
			l.spot_angle = val(id, g, "ang")
			l.position.z = -0.2
			l.visible = false
			r.add_child(l)
		"tube":
			var a := maxf(0.49 * val(id, g, "r1") / 100.0, 0.01)
			var b := maxf(0.49 * val(id, g, "r2") / 100.0, 0.01)
			var n := int(val(id, g, "seg"))
			var pts := [Vector2(-0.5, 0), Vector2(-0.5, b), Vector2(0.5, a), Vector2(0.5, 0)]
			match int(val(id, g, "frm")):
				1: pts = [Vector2(-0.5, b * 0.85), Vector2(-0.5, b), Vector2(0.5, a), Vector2(0.5, a * 0.85), Vector2(-0.5, b * 0.85)]
				2, 3:
					pts = []
					var half: bool = val(id, g, "frm") == 3.0
					for i in 13:
						var t := PI * i / 12.0
						pts.append(Vector2(-cos(t) * 0.5, sin(t) * 0.49) if not half else Vector2(-0.5 + sin(t * 0.5) , cos(t * 0.5) * 0.49))
					if half: pts.push_front(Vector2(-0.5, 0))
				4:
					pts = []
					for i in 13: pts.append(Vector2(-cos(TAU * i / 12.0) * 0.12, 0.37 + sin(TAU * i / 12.0) * 0.12))
			_mi(_mesh("tube%s" % [[pts, n]], [["lathe", pts, Vector3.ZERO, "paint", Vector3.ZERO, n]]), r, "m")
		"wing", "stab", "fin":
			var sp := val(id, g, "sp")
			var ch := val(id, g, "ch")
			var tap := val(id, g, "tap") / 100.0
			var aw := val(id, g, "ailw") / 100.0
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
			_mi(_airfoil(id, sp, ch, tap, val(id, g, "thk") / 100.0, val(id, g, "cam") / 100.0 if id == "wing" else 0.0, swp, dih, ss, 1.01 - aw), h, "m")
			if val(id, g, "wlt") > 0.0: # законцовка
				var wl := _mi(_airfoil("wl", val(id, g, "wlt"), ch * (1.0 - tap) * 0.92, 0.45, 0.08, 0.0, 0.5, 0.0, 1.0, 0.97), h, "wl", Vector3(sp * ss, sp * tan(dih), ch * tap * 0.3 + sp * tan(swp)))
				wl.rotation.z = deg_to_rad(90.0 - 12.0 * ss)
			# рули: часть у конца — элерон, у корня — закрылок
			var part := [["flap", 0.55, 0.95]] if id == "wing" else [["flap", 0.05, 0.92]]
			if id == "wing": part.append(["fl2", 0.03, 0.5])
			for q in part:
				var x: float = sp * (q[1] + q[2]) * 0.5
				var c2: float = ch * (1.0 - tap * (q[1] + q[2]) * 0.5)
				var f := _mi(_mesh("ctl%s" % [[sp * (q[2] - q[1]), c2, aw]], [["mesh", _airfoil("ct", sp * (q[2] - q[1]), c2 * aw, 0.0, 0.14, 0.0, 0.0, 0.0, 1.0), Vector3(-sp * (q[2] - q[1]) * 0.5, 0, -0.01), "paint"]]), h, q[0], Vector3(x * ss, x * tan(dih) + (0.01 * c2 if id == "wing" else 0.0), (ch - c2) * 0.3 + x * tan(swp) + c2 * (1.015 - aw)))
				f.rotation.y = -ss * atan(tan(swp) - 0.42 * ch * tap / sp)
				f.set_meta("rest", f.basis)
		"rotor":
			var hb := {k = 0, p = PackedVector3Array(), r = 0.75}
			for i in 8:
				var q := Hull.unit(i)
				hb.p.append(Vector3(q.x * (0.95 if not i & 2 else 0.55), q.y * 0.62 - 0.2, q.z * (1.3 if not i & 2 else 0.7)))
			var ms := val(id, g, "mst") / 100.0
			_mi(_mesh("rotor%.2f" % ms, [["mesh", _surf(Hull.build([hb], 2).meshes[0]), Vector3.ZERO, "paint"], ["cyl", Vector3(0.08, 0.75 * ms, 0.12), Vector3(0, 0.375 * ms - 0.025, 0), "metal"], ["lathe", [Vector2(-0.1, 0.16), Vector2(0.02, 0.16), Vector2(0.06, 0.1), Vector2(0.06, 0)], Vector3(0, 0.72 * ms - 0.22, 0), "dark", X90], ["cyl", Vector3(0.11, 0.35, 0.15), Vector3(-0.3, -0.05, 0.45), "dark", Vector3(75, 0, 0)], ["cyl", Vector3(0.11, 0.35, 0.15), Vector3(0.3, -0.05, 0.45), "dark", Vector3(75, 0, 0)]]), r, "m")
			var h := _mi(_blades(id, g, val(id, g, "rad"), val(id, g, "tw")), r, "spin", Vector3(0, 0.72 * ms, 0))
			h.rotation.x = PI / 2
		"tail":
			_mi(_mesh(id, [["ball", Vector3(0.36, 0.4, 1.0), Vector3.ZERO, "paint"], ["cyl", Vector3(0.05, 0.6, 0.05), Vector3(0.2, 0, 0), "metal", Z90]]), r, "m")
			var h := _mi(_blades(id, g, val(id, g, "rad"), 0.18), r, "spin", Vector3(0.5, 0, 0))
			h.rotation.y = PI / 2
		"turret", "auto":
			var y := Node3D.new()
			y.name = "yaw"
			r.add_child(y)
			var q := val(id, g, "ts") * (1.0 if id == "turret" else 0.36)
			var l := q * val(id, g, "tl") / 100.0
			var w := 1.28 * q * val(id, g, "tw") / 100.0
			var cage: Array = _cage(id, g)
			var top: float = cage[0].p[6].y
			var rg := w * val(id, g, "rng") / 100.0
			_mi(_mesh("ring%.2f" % rg, [["cyl", Vector3(rg * 0.92, 0.12, rg * 0.95), Vector3(0, -0.45, 0), "dark"]]), r, "m")
			var it := [["mesh", _surf(Hull.build(cage, 2).meshes[0]), Vector3.ZERO, "paint"]]
			var cu := int(val(id, g, "cup"))
			var cx := w * (1.0 - 0.75 * val(id, g, "slp") / 100.0) * 0.45
			var cs := q * val(id, g, "cps") / 100.0
			var co := Vector3(-cx + val(id, g, "cpx"), top, 0.25 * l + val(id, g, "cpz"))
			if cu > 0:
				it.append(["lathe", [Vector2(-0.1, 0.36 * cs), Vector2(0.12 * cs, 0.34 * cs), Vector2(0.18 * cs, 0.28 * cs), Vector2(0.18 * cs, 0)], co - Vector3(0, 0.02, 0), "paint", X90])
				for a in 6: it.append(["box", Vector3(0.16, 0.08, 0.06) * cs, co + Vector3(sin(a * TAU / 6.0) * 0.34, 0.07, cos(a * TAU / 6.0) * 0.34) * cs, "glass", Vector3(0, a * 60.0, 0)])
				it.append(["lathe", [Vector2(-0.1, 0.27 * q), Vector2(0.05 * q, 0.27 * q), Vector2(0.07 * q, 0.22 * q), Vector2(0.07 * q, 0)], Vector3(cx, top - 0.02, 0.3 * l), "paint", X90])
				it.append(["box", Vector3(0.24, 0.2, 0.26) * q, Vector3(cx, top + 0.08 * q, -0.15 * l), "dark"])
				it.append(["box", Vector3(0.2, 0.14, 0.02) * q, Vector3(cx, top + 0.1 * q, -0.15 * l - 0.13 * q), "glass"])
			var an := (1.6 * q + 0.3) * val(id, g, "ant") / 100.0
			if cu == 2: it.append(["cyl", Vector3(0.006, an, 0.012), Vector3(-cx * 0.9, top + an * 0.5 - 0.15, 0.72 * l), "dark"])
			var sk := int(val(id, g, "smk"))
			for i in sk: # гранатомёты веером по бортам
				var sd := 1.0 if i % 2 == 0 else -1.0
				it.append(["lathe", [Vector2(-0.12, 0.05), Vector2(0.14, 0.05), Vector2(0.14, 0.036), Vector2(0.05, 0.036), Vector2(0.05, 0)], Vector3(sd * w * 0.93, lerpf(-0.4, top, 0.6), -0.3 * l + (i / 2) * 0.13), "dark", Vector3(35, -sd * (25 + (i / 2) * 9), 0), 12])
			if val(id, g, "bsk") > 0.0:
				var bz: float = cage[-1].p[4].z
				var by := lerpf(-0.4, top, 0.45)
				for k in 3: it.append(["box", Vector3(w * 1.4, 0.025, 0.025), Vector3(0, by - 0.16 + k * 0.16, bz + 0.38), "dark"])
				for x in 6: it.append(["box", Vector3(0.025, 0.34, 0.025), Vector3((x / 5.0 - 0.5) * w * 1.4, by, bz + 0.38), "dark"])
				for sd in [-0.7, 0.7]:
					for k in 2: it.append(["box", Vector3(0.025, 0.025, 0.42), Vector3(sd * w, by - 0.16 + k * 0.32, bz + 0.18), "dark"])
				it.append(["box", Vector3(w * 1.1, 0.24, 0.26), Vector3(0, by - 0.02, bz + 0.2), "paint"])
			_mi(_mesh("tur%s" % [[id, q, l, w, val(id, g, "th"), val(id, g, "frn"), val(id, g, "fsl"), val(id, g, "slp"), val(id, g, "bus"), val(id, g, "rnd"), cu, cs, co, an, sk, val(id, g, "bsk")]], it), y, "m")
			var gd := gun(id, g)
			var pz := pivot(id, g)
			var ph := _mi(null, y, "pitch", pz)
			var mw := clampf(gd.cal / 1000.0 * 4.2 + (absf(barrel_at(id, g, 0).x - val(id, g, "bhx"))) + 0.06, 0.1, w)
			var mh := minf(mw, (top + 0.42) * 0.42)
			var mk := int(val(id, g, "msk"))
			var bo := Vector3(val(id, g, "bhx"), val(id, g, "bhy"), 0)
			if mk > 0:
				var mi := [["ball", Vector3(mw * 2.4, mh * 2.1, 0.9 * q), bo + Vector3(0, 0, -0.12 * q), "paint"]]
				if mk > 1:
					var pl := {k = 0, p = PackedVector3Array(), r = 0.0}
					for i in 8:
						var u := Hull.unit(i)
						var f := (0.35 if mk == 2 else 0.95) if not i & 4 else 1.0
						pl.p.append(bo + Vector3(u.x * mw * 2.3 * f, u.y * mh * 2.0 * f, u.z * 0.6 * q - 0.15 * q))
					mi = [["mesh", _surf(Hull.build([pl], 0).meshes[0]), Vector3.ZERO, "paint"]]
				ph.mesh = _mesh("msk%s" % [[mw, mh, q, mk, bo]], mi)
			_barrels(id, g, gd, ph, gd.tip - (1.3 if id == "turret" else 0.4))
		"mg":
			var py := val(id, g, "pyl") / 100.0
			var it := [["lathe", [Vector2(-0.45, 0), Vector2(-0.45, 0.07), Vector2(-0.35, 0.1), Vector2(0.1, 0.11), Vector2(0.18, 0.06), Vector2(0.18, 0)], Vector3.ZERO, "dark"]]
			if val(id, g, "box") > 0.0: it.append(["box", Vector3(0.16, 0.18, 0.22), Vector3(-0.14, -0.05, 0.1), "paint"])
			if py > 0.0: it.append(["mesh", Hull.blade(0.45 * py, 0.4, 0, 0, 1.0), Vector3(0, -0.05, 0.15), "paint", Vector3(0, 0, -90)])
			_mi(_mesh("mg%s" % [[py, val(id, g, "box")]], it), r, "m")
			var gd := gun(id, g)
			_barrels(id, g, gd, r.get_node("m"), gd.tip)
		"rockets":
			var n := int(val(id, g, "n"))
			var k := 0.36 * val(id, g, "pdr") / 100.0
			var l := 0.48 * val(id, g, "pdl") / 100.0
			var tr := minf(k * 0.83 / sqrt(n), k * 0.33)
			var it := [["lathe", [Vector2(-l, 0), Vector2(-l, k * 0.75), Vector2(-l * 0.7, k), Vector2(l * 0.8, k), Vector2(l, k * (0.88 if val(id, g, "pns") > 0.0 else 1.0)), Vector2(l, 0)], Vector3.ZERO, "paint"]]
			var py := val(id, g, "pyl") / 100.0
			if py > 0.0: it.append(["mesh", Hull.blade(0.55 * py, 0.5, 0, 0, 0.9), Vector3(0, 0, 0.05), "paint", Z90])
			for i in n: # трубы по спирали подсолнуха
				var a := i * 2.39996
				var d := k * 0.8 * sqrt((i + 0.5) / n) if n > 1 else 0.0
				it.append(["lathe", [Vector2(-0.01, tr), Vector2(0.015, tr), Vector2(0.015, tr * 0.86), Vector2(0.002, tr * 0.8), Vector2(0.002, 0)], Vector3(cos(a) * d, sin(a) * d, -l), "dark", Vector3.ZERO, 12])
				it.append(["ball", Vector3(tr, tr, tr * 2.0), Vector3(cos(a) * d, sin(a) * d, -l), "red"])
			_mi(_mesh("rk%s" % [[py, n, k, l, val(id, g, "pns")]], it), r, "m")
		"bomb":
			var l := 0.5 * val(id, g, "bln") / 100.0
			var it := [["lathe", [Vector2(-l, 0.05), Vector2(-l * 0.5, 0.15), Vector2(-l * 0.1, 0.21), Vector2(l * 0.35, 0.2), Vector2(l * 0.75, 0.12), Vector2(l * 0.95, 0.04), Vector2(l, 0)], Vector3(0, -0.05, 0), "dark"]]
			var py := val(id, g, "pyl") / 100.0
			if py > 0.0: it.append(["box", Vector3(0.08, 0.4 * py, 0.3), Vector3(0, 0.1 + 0.2 * py, 0), "paint"])
			var n := int(val(id, g, "fnn"))
			for i in n: it.append(["mesh", Hull.blade(0.28, 0.3, 0, 0, 0.7), Vector3(0, -0.05, l * 0.82), "metal", Vector3(0, 0, 45.0 + 360.0 * i / n)])
			_mi(_mesh("bomb%s" % [[l, n, py]], it), r, "m").scale = Vector3.ONE * bomb_scale(g)
	return r

static func _blades(id: String, g: Dictionary, radius: float, w: float) -> ArrayMesh:
	var n := int(val(id, g, "bl"))
	w *= val(id, g, "bw") / 100.0
	var tw := val(id, g, "twst") * (0.35 if id in ["rotor", "tail"] else 1.0)
	var hs := val(id, g, "hbs") / 100.0
	var key := "bl%s" % [[id, n, radius, w, tw, val(id, g, "btip"), hs]]
	if cache.has(key): return cache[key]
	var it := [["lathe", [Vector2(-0.09, 0), Vector2(-0.09, 0.1 * hs), Vector2(0.06, 0.1 * hs), Vector2(0.1, 0.05 * hs), Vector2(0.1, 0)], Vector3.ZERO, "metal"]]
	var b := Hull.blade(radius, w, 8.0 + tw, 8.0, val(id, g, "btip") / 100.0)
	for i in n: it.append(["mesh", b, Vector3.ZERO, "dark" if id != "screw" else "metal", Vector3(0, 0, 360.0 * i / n)])
	return _mesh(key, it)

static func _hoop() -> ArrayMesh:
	var pts := []
	for i in 9: pts.append(Vector2(-cos(TAU * i / 8.0) * 0.025, 0.455 + sin(TAU * i / 8.0) * 0.012))
	var st := SurfaceTool.new()
	st.append_from(Hull.lathe(pts, 24), 0, Transform3D(Basis.from_scale(Vector3(0.8, 0.98, 1.0)), Vector3.ZERO))
	return st.commit()

## Колесо: покрышка с рисунком, обод, ступица и спицы. Ось — X.
static func _wheel(r: float, w: float, rim: float, spokes: int, tread: int, track: bool, g := {}, id := "wheel") -> Array:
	var h := w * 0.5
	var q := r * minf(rim, 0.88)
	var sh := minf(minf(r - q, h) * (0.12 if track else 0.45 * val(id, g, "prf") / 100.0), h * 0.7)
	var hs := minf(val(id, g, "hbs") / 100.0, 2.6)
	var Y := Vector3(0, 90, 0)
	var it := [["lathe", [Vector2(-h * 0.85, q), Vector2(-h, q + (r - q) * 0.35), Vector2(-h, r - sh), Vector2(-h + sh * 0.6, r - sh * 0.2), Vector2(-h + sh * 1.3, r), Vector2(h - sh * 1.3, r), Vector2(h - sh * 0.6, r - sh * 0.2), Vector2(h, r - sh), Vector2(h, q + (r - q) * 0.35), Vector2(h * 0.85, q)], Vector3.ZERO, "rubber", Y, 32],
		["lathe", [Vector2(-h * 0.86, q * 0.86), Vector2(-h * 0.9, q * 1.02), Vector2(-h * 0.5, q * 0.94), Vector2(h * 0.5, q * 0.94), Vector2(h * 0.9, q * 1.02), Vector2(h * 0.86, q * 0.86), Vector2(-h * 0.86, q * 0.86)], Vector3.ZERO, "paint", Y, 28],
		["lathe", [Vector2(-h * 0.95, 0), Vector2(-h * 0.95, q * 0.2 * hs), Vector2(-h * 0.7, q * 0.3 * hs), Vector2(h * 0.7, q * 0.3 * hs), Vector2(h * 0.95, q * 0.2 * hs), Vector2(h * 0.95, 0)], Vector3.ZERO, "metal", Y, 18]]
	if spokes < 1:
		it.append(["lathe", [Vector2(-h * 0.5, q * 0.95), Vector2(-h * 0.75, q * 0.55), Vector2(-h * 0.6, q * 0.25), Vector2(h * 0.6, q * 0.25), Vector2(h * 0.75, q * 0.55), Vector2(h * 0.5, q * 0.95)], Vector3.ZERO, "paint", Y, 28])
	for i in spokes:
		var a := TAU * i / spokes
		it.append(["box", Vector3(h * 1.1, q * 0.8, minf(q * 0.28, q * 2.4 / spokes)), Vector3(0, cos(a), sin(a)) * q * 0.55, "paint", Vector3(rad_to_deg(a), 0, 0)])
	var nt := int(val(id, g, "nut"))
	for i in nt:
		var a := TAU * i / nt
		it.append(["cyl", Vector3(q * 0.035, w * 1.0, q * 0.035), Vector3(0, cos(a), sin(a)) * q * 0.2 * hs, "dark", Z90])
	if not track and tread != 1:
		var n := 16 if tread == 2 else 28
		for i in n:
			var a := TAU * i / n
			for sd in [-1.0, 1.0]:
				it.append(["box", Vector3(h * 0.8, 0.05 if tread == 2 else 0.02, TAU * r / n * 0.5), Vector3(sd * h * 0.48, cos(a + sd * PI / n * 0.5) * r, sin(a + sd * PI / n * 0.5) * r), "rubber", Vector3(rad_to_deg(a + sd * PI / n * 0.5), sd * 20.0, 0)])
	return it

## Ось качания ствола относительно башни.
static func pivot(id: String, g: Dictionary) -> Vector3:
	if id == "mg": return Vector3.ZERO
	return Vector3(0, 0, -1.2 * val(id, g, "ts") * val(id, g, "tl") / 100.0) if id == "turret" else Vector3(0, 0.1 * val(id, g, "ts") - 0.05, -0.3 * val(id, g, "ts") * val(id, g, "tl") / 100.0)

## Стволы: каждый выточен по профилю — стенки, сужение, эжектор, кожух, дульное устройство, канал.
static func _barrels(id: String, g: Dictionary, gd: Dictionary, parent: Node3D, bl: float) -> void:
	var c: float = gd.cal / 2000.0
	var k := val(id, g, "bth") / 100.0
	var tp := 1.0 - val(id, g, "btp") / 100.0
	var r0 := c * (1.0 + 0.95 * k) + 0.004
	var r1 := maxf(c * 1.12, r0 * tp)
	var at := func(t: float) -> float: return lerpf(r0, r1, t)
	var p := [Vector2(-0.1, r0 * 1.25), Vector2(bl * 0.12, r0 * 1.2), Vector2(bl * 0.14, at.call(0.14))]
	var ev := val(id, g, "evp") / 100.0
	var sl := int(val(id, g, "slv"))
	var evh := clampf(bl * 0.09, c * 3.0, 0.4)
	var add_ev := func() -> void:
		var x := bl * ev
		var ra: float = at.call(ev)
		p.append_array([Vector2(x - evh, ra), Vector2(x - evh * 0.7, ra + c * 0.9), Vector2(x + evh * 0.6, ra + c * 0.9), Vector2(x + evh, ra)])
	if sl == 1:
		for i in 5:
			var a := 0.16 + i * 0.155
			if val(id, g, "evc") > 0.0 and absf(a + 0.07 - ev) < 0.12: continue
			if val(id, g, "evc") > 0.0 and ev < a and p[-1].x < bl * ev: add_ev.call()
			p.append_array([Vector2(bl * a, at.call(a) * 1.02), Vector2(bl * (a + 0.004), at.call(a) * 1.28), Vector2(bl * (a + 0.14), at.call(a + 0.14) * 1.28), Vector2(bl * (a + 0.145), at.call(a + 0.14) * 1.02)])
		if val(id, g, "evc") > 0.0 and p[-1].x < bl * (ev - 0.05): add_ev.call()
	elif val(id, g, "evc") > 0.0: add_ev.call()
	var z := c * 2.0 * val(id, g, "msz") / 100.0
	var e := bl
	var dk := []
	match int(val(id, g, "muz")):
		0: p.append_array([Vector2(e - c * 2.0, r1), Vector2(e - c * 1.9, r1 * 1.12), Vector2(e, r1 * 1.12)])
		1, 2:
			var n := int(val(id, g, "muz"))
			p.append(Vector2(e - z * 2.2 * n, r1))
			for i in n:
				var x := e - z * 2.2 * (n - i)
				p.append_array([Vector2(x + z * 0.1, r1 + z * 0.55), Vector2(x + z * 0.6, r1 + z * 0.75), Vector2(x + z * 0.62, r1 * 1.02), Vector2(x + z * 1.3, r1 * 1.02), Vector2(x + z * 1.32, r1 + z * 0.8), Vector2(x + z * 2.1, r1 + z * 0.55)])
		3:
			p.append_array([Vector2(e - z * 4.0, r1), Vector2(e - z * 3.8, r1 + z * 0.35), Vector2(e, r1 + z * 0.35)])
			for i in 5:
				for sd in [-1.0, 1.0]: dk.append(["box", Vector3(z * 0.15, r1 * 1.3, z * 0.35), Vector3(sd * (r1 + z * 0.31), 0, -(e - z * 3.4 + i * z * 0.65)), "dark"])
		4: p.append_array([Vector2(e - z * 3.0, r1), Vector2(e - z * 2.9, r1 * 1.15), Vector2(e, r1 + z * 0.9)])
		5: p.append_array([Vector2(e - z * 2.0, r1), Vector2(e - z * 0.7, r1 + z * 0.35), Vector2(e, r1 + z * 1.3)])
		6: p.append_array([Vector2(e - z * 7.0, r1), Vector2(e - z * 6.9, r1 + z * 0.8), Vector2(e - z * 0.2, r1 + z * 0.8), Vector2(e, r1 + z * 0.6)])
	p.append_array([Vector2(e, c), Vector2(e - minf(c * 5.0, bl * 0.3), c * 0.98)])
	var mt: String = ["paint", "dark", "metal"][int(val(id, g, "bcl"))]
	if id != "turret" and not g.has("bcl"): mt = "dark"
	var it := [["lathe", p, Vector3.ZERO, mt], ["cyl", Vector3(c, 0.005, c), Vector3(0, 0, -(e - minf(c * 5.0, bl * 0.3) + 0.004)), "dark", X90]] + dk
	if sl == 2: # перфорированный кожух
		var rj := r0 * 1.7
		it.append(["lathe", [Vector2(0, rj * 0.9), Vector2(0.01, rj), Vector2(bl * 0.6, rj), Vector2(bl * 0.6, r1)], Vector3.ZERO, mt])
		for i in 8:
			for j in 6: it.append(["cyl", Vector3(rj * 0.22, 0.01, rj * 0.22), Vector3(cos(j * TAU / 6.0) * rj, sin(j * TAU / 6.0) * rj, -bl * (0.05 + i * 0.065)), "dark", Vector3(0, 0, rad_to_deg(j * TAU / 6.0) - 90.0)])
	var key := "brl%s" % [[p, mt, sl, dk.size(), c]]
	var hold := Node3D.new()
	hold.name = "brl"
	parent.add_child(hold)
	hold.position = Vector3(val(id, g, "bhx"), val(id, g, "bhy"), 0)
	for i in int(val(id, g, "nb")):
		var o := barrel_at(id, g, i)
		_mi(_mesh(key, it), hold, "b%d" % i, Vector3(o.x, o.y, 0) - hold.position)

## Вся машина одним мешем (для мишеней): [корпус, башня, центр башни]. Краска общая.
static func bake(design: Dictionary, body: Dictionary) -> Array:
	var root := Node3D.new()
	var nodes := {}
	var tn := {}
	for c in design:
		var g: Dictionary = design[c][2] if design[c].size() > 2 else {}
		var v := visual(design[c][0], c, g, body)
		v.transform = place(c, design[c][1], design[c][0], g)
		root.add_child(v)
		nodes[c] = v
		if design[c][0] == "track": tn[c] = v
	skin(design, nodes, body, 1)
	load("res://track.gd").build_all(tn, root)
	var out := [{}, {}, Vector3.ZERO]
	var walk := func(n: Node, x: Transform3D, k: int, me: Callable) -> void:
		if n is Node3D:
			if not n.visible or n.name == "module": return
			x = x * n.transform
			if n.name == "yaw":
				k = 1
				out[2] = x.origin
		if n is MeshInstance3D and n.mesh:
			for i in n.mesh.get_surface_count():
				var m = n.mesh.surface_get_material(i)
				if not out[k].has(m):
					out[k][m] = SurfaceTool.new()
					out[k][m].begin(Mesh.PRIMITIVE_TRIANGLES)
				var a := Hull.soup(n.mesh, i)
				var am := ArrayMesh.new()
				var b := []
				b.resize(Mesh.ARRAY_MAX)
				for q in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]: b[q] = a[q]
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
				out[k][m].append_from(am, 0, Transform3D(Basis.IDENTITY, -out[2] if k == 1 else Vector3.ZERO) * x)
		for ch in n.get_children(): me.call(ch, x, k, me)
	walk.call(root, Transform3D.IDENTITY, 0, walk)
	for k in 2:
		var am := ArrayMesh.new()
		for m in out[k]:
			out[k][m].commit(am)
			am.surface_set_material(am.get_surface_count() - 1, m)
		out[k] = am
	root.free()
	return out

# ---------- Лепка ----------

## Точки оболочки: [{p — место в машине, refs — [[клетка, угол], …]}]. Совпавшие углы соседей — одна точка.
static func points(design: Dictionary, only := []) -> Array:
	var out := {}
	for c in (design if only.is_empty() else only):
		if not design.has(c): continue
		var id: String = design[c][0]
		if only.is_empty() and not id in HULL: continue
		var g: Dictionary = design[c][2] if design[c].size() > 2 else {}
		var tr := place(c, design[c][1], id, g)
		var p := cage(id, float(side(c)), g)
		for i in 8:
			var q: Vector3 = tr * p[i]
			var k := Vector3i((q * 200.0).round())
			if not out.has(k): out[k] = {p = q, refs = []}
			out[k].refs.append([c, i])
	return out.values()

## Сдвигает точку вместе со всеми блоками, которые в ней сходятся.
static func shift(design: Dictionary, pt: Dictionary, d: Vector3) -> void:
	for r in pt.refs:
		var e: Array = design[r[0]]
		var g: Dictionary = (e[2] if e.size() > 2 else {}).duplicate(true)
		var cor: Array = g.get("cor", [])
		if cor.size() != 24:
			cor = []
			cor.resize(24)
			cor.fill(0.0)
		var l := basis_of(e[1], e[0], g).inverse() * d
		for a in 3: cor[r[1] * 3 + a] = snappedf(clampf(float(cor[r[1] * 3 + a]) + l[a], -2.5, 2.5), 0.001)
		g.cor = cor
		design[r[0]] = [e[0], e[1], g]
	pt.p += d

## Готовые формы корпуса. f(точка, t вдоль корпуса -1..1) -> новое место.
const PRESETS := ["Сигара", "Лодка", "Клин спереди", "Обтекаемый кузов", "Приплюснуть", "Сузить книзу"]
static func preset(design: Dictionary, n: int) -> void:
	var pts := points(design)
	if pts.is_empty(): return
	var bb := AABB(pts[0].p, Vector3.ZERO)
	for q in pts: bb = bb.expand(q.p)
	var o := bb.get_center()
	var h := bb.size * 0.5
	for q in pts:
		var p: Vector3 = q.p - o
		var t := p.z / maxf(h.z, 0.1)
		var u := p.y / maxf(h.y, 0.1)
		var w := p
		match n:
			0:
				var f := maxf(sqrt(maxf(1.0 - pow(absf(t), 2.4), 0.0)), 0.22)
				w = Vector3(p.x * f, p.y * f, p.z)
			1:
				var b := clampf(-t, 0.0, 1.0)
				w = Vector3(p.x * (1.0 - 0.8 * b * b) * (0.72 + 0.28 * (u * 0.5 + 0.5)), p.y + h.y * 0.9 * b * b * (0.5 - u * 0.5), p.z)
			2:
				var b := clampf((-t - 0.35) / 0.65, 0.0, 1.0)
				w = Vector3(p.x * (1.0 - 0.15 * b), lerpf(p.y, -h.y * 0.35, b * 0.85), p.z)
			3:
				var b := absf(t)
				w = Vector3(p.x * (1.0 - 0.25 * b * b) * (1.0 - 0.15 * maxf(u, 0.0)), p.y - maxf(u, 0.0) * h.y * 0.8 * b * b, p.z)
			4: w.y *= 0.75
			5: w.x *= 0.7 + 0.3 * (u * 0.5 + 0.5)
		shift(design, q, w - p)

## Меняет поперечный срез корпуса на расстоянии z: ширина, высота, сдвиг вверх.
static func _sect(d: Dictionary, z: float, sx: float, sy: float, yc: float, dy := 0.0) -> void:
	for q in points(d):
		if absf(q.p.z - z) < 0.05:
			shift(d, q, Vector3(q.p.x * (sx - 1.0), (q.p.y - yc) * (sy - 1.0) + dy, 0))

static func _vert(d: Dictionary, x: float, y: float, z: float, dl: Vector3) -> void:
	for q in points(d):
		if absf(absf(q.p.x) - x) < 0.05 and absf(q.p.y - y) < 0.05 and absf(q.p.z - z) < 0.05:
			shift(d, q, Vector3(dl.x * signf(q.p.x), dl.y, dl.z))

static func _all(d: Dictionary, ids: Array, g: Dictionary) -> void:
	for c in d:
		if d[c][0] in ids:
			var o: Dictionary = (d[c][2] if d[c].size() > 2 else {}).duplicate(true)
			o.merge(g)
			d[c] = [d[c][0], d[c][1], o]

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
			_all(d, ["turret"], {fsl = 55, slp = 40, rnd = 60, evc = 1, slv = 1, frn = 55, bus = 90, btp = 20})
			_all(d, ["track"], {skt = 2, skh = 40})
			_all(d, ["lamp"], {ox = -0.55, oy = -0.35, oz = 0.1})
			_sect(d, -3.5, 1.0, 1.0, 0.0, 0.4) # нос: верхний и нижний скат
			for x in [0.5, 1.5]:
				_vert(d, x, -0.5, -2.5, Vector3(0, 0.02, 0))
				_vert(d, x, -0.5, 3.5, Vector3(0, 0.4, 0.0))
				_vert(d, x, 0.5, 3.5, Vector3(0, -0.12, 0.1))
				_vert(d, x, 0.5, 2.5, Vector3(0, -0.04, 0))
		"Бронемашина":
			_in(d, 0, 0, 1, {mod = "fuel", amt = 200})
			_in(d, 0, 0, 0, {mod = "ammo", amt = 10})
			_in(d, 0, 0, 2, {mod = "crew", amt = 2})
			_all(d, ["cockpit"], {arm = 15})
			_all(d, ["armor"], {arm = 9, pan = 1})
			_all(d, ["ponton"], {rnd = 0})
			_all(d, ["auto"], {ts = 1.3, muz = 4, fsl = 60, slp = 50, rnd = 30})
			for z in range(-3, 4):
				_vert(d, 1.5, 1.5, z + 0.5, Vector3(-0.3, 0, 0))
				_vert(d, 1.5, -0.5, z + 0.5, Vector3(-0.35, 0.1, 0))
			_vert(d, 1.5, 1.5, -2.5, Vector3(0, 0, 0.35))
			_sect(d, -3.5, 0.8, 1.0, 0.5, 0.15)
			for x in [0.5, 1.5]: _vert(d, x, -0.5, -2.5, Vector3(0, 0.3, 0.1))
			for x in [0.5, 1.2]:
				_vert(d, x, 1.5, 3.5, Vector3(0, -0.15, 0))
				_vert(d, x, -0.4, 3.5, Vector3(0, 0.2, 0))
			_all(d, ["lamp"], {oy = -0.35, ox = 0.0, oz = 0.3})
		"Самолёт":
			_in(d, 0, 1, -1, {mod = "fuel", amt = 250})
			_in(d, 1, 1, -1, {dih = 5, ail = 0, flp = 80})
			_in(d, 1, 1, 4, {inc = 1.5})
			_in(d, 4, 1, -1, {dih = 5, oy = 0.26, tap = 35, ail = 70, flp = 0})
			_all(d, ["cockpit"], {cab = 1, rnd = 100, pan = 2})
			_all(d, ["stab"], {ox = -0.22, tap = 35, oy = 0.08})
			_all(d, ["fin"], {oy = -0.2, tap = 45, swp = 12})
			_all(d, ["prop"], {spn = 130, btip = 45})
			_all(d, ["gear"], {spk = 0})
			_sect(d, 0.5, 0.95, 1.0, 1.0, 0.03)
			_sect(d, 1.5, 0.88, 0.9, 1.0, 0.05)
			_sect(d, 2.5, 0.76, 0.78, 1.0, 0.07)
			_sect(d, 3.5, 0.62, 0.66, 1.0, 0.1)
			_sect(d, 4.5, 0.3, 0.45, 1.0, 0.12)
		"Реактивный":
			_in(d, 0, 1, 0, {mod = "fuel", amt = 600})
			_in(d, 0, 1, -1, {mod = "fuel", amt = 400})
			_in(d, 2, 1, 0, {tap = 20, thk = 10, swp = 14, ail = 0})
			_in(d, 5, 1, 0, {tap = 55, thk = 10, swp = 14, flp = 0, ch = 1.6, oz = 0.87})
			_all(d, ["cockpit"], {cab = 1, rnd = 100, cnl = 140, pan = 2, tint = 60})
			_all(d, ["nose"], {pt = 80})
			_all(d, ["stab"], {ox = -0.2})
			_all(d, ["fin"], {oy = -0.25, swp = 25, tap = 45})
			_all(d, ["jet"], {lj = 130})
			_all(d, ["auto"], {ts = 0.7, cup = 0, rnd = 90})
			_sect(d, -4.5, 0.88, 0.95, 1.0)
			_sect(d, 3.5, 0.9, 0.9, 1.0, 0.03)
			_sect(d, 4.5, 0.75, 0.78, 1.0, 0.06)
			_sect(d, 5.5, 0.4, 0.45, 1.0, 0.1)
		"Вертолёт":
			_in(d, 0, 1, 1, {mod = "fuel", amt = 400})
			_all(d, ["alu"], {pan = 0, rnd = 85})
			_all(d, ["cockpit"], {cab = 2, rnd = 70})
			_all(d, ["rotor"], {btip = 90, oy = -0.1})
			_sect(d, -2.5, 0.7, 0.45, 0.8)
			_sect(d, -1.5, 0.85, 1.0, 1.0)
			for x in [0.5, 1.5]:
				_vert(d, x, 0.5, 2.5, Vector3(-0.3 if x > 1.0 else 0.0, 0.5, 0))
				_vert(d, x, 1.5, 2.5, Vector3(-0.5 if x > 1.0 else 0.0, 0, 0))
			for z in range(3, 8): _sect(d, z + 0.5, 0.95 - (z - 2) * 0.1, 0.95 - (z - 2) * 0.1, 2.0, (z - 2) * 0.05)
			_all(d, ["stab"], {ox = -0.2, oy = 0.2})
			_all(d, ["tail"], {oy = -0.3})
		"Катер":
			_in(d, 0, 0, 1, {mod = "fuel", amt = 200})
			_in(d, 0, 0, 0, {mod = "ammo", amt = 10})
			for z in 3: _in(d, 1, 0, z, {mod = "bal", amt = 300})
			_all(d, ["ponton"], {rnd = 25})
			_all(d, ["wedge"], {arm = 12, rnd = 25})
			_all(d, ["alu"], {rnd = 25, pan = 0})
			_all(d, ["cockpit"], {cab = 2, rnd = 25})
			_all(d, ["auto"], {ts = 1.2, slp = 45, fsl = 50})
			for x in [0.5, 1.5]: _vert(d, x, 0.5, -5.5, Vector3(-x * 0.7, 0.12, -0.5)) # острый нос
			_vert(d, 1.5, 0.5, -4.5, Vector3(-0.45, 0.08, 0))
			_vert(d, 0.5, 0.5, -4.5, Vector3(-0.1, 0.08, 0))
			_vert(d, 1.5, -0.5, -4.5, Vector3(-0.6, 0, 0))
			for z in range(-4, 4): _vert(d, 1.5, -0.5, z + 0.5, Vector3(-0.15, 0, 0)) # киль уже палубы
			_sect(d, -2.5, 0.85, 1.0, 1.0)
			for z in range(-3, 4): _vert(d, 1.5, 1.5, z + 0.5, Vector3(-0.25, -0.1, 0))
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
					_add(d, "wedge" if z == -3 else "armor", x, 1, z)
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
				_add(d, "alu", 1, 1, z)
			for x in 2:
				_add(d, "wedge", x, 0, -5, 4)
				_add(d, "wedge", x, 1, -3)
			_add(d, "cockpit", 0, 1, 0)
			_add(d, "alu", 0, 1, -1)
			_add(d, "alu", 0, 1, -2)
			_add(d, "motor", 0, 1, 2)
			_add(d, "motor", 0, 1, 3)
			_add(d, "auto", 0, 2, -2)
			_add(d, "screw", 1, 0, 4)
	return d
