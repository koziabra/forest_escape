extends Control
## Приборы и сенсорное управление. Каждое касание обрабатывается отдельно (мультитач).

signal pressed_cmd(id)
signal look(rel)

var car
var world
var touch := false
var stick := Vector2.ZERO
var stick_id := -99
var stick_at := Vector2.ZERO
var held := {}         # индекс пальца -> id кнопки или "look"
var pin = null         # предсказанная точка попадания на экране
var msg := ""
var msg_t := 0.0
var zoomed := false
var font: Font

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font

func say(t: String) -> void:
	msg = t
	msg_t = 3.0

func is_held(id: String) -> bool:
	return held.values().has(id)

func buttons() -> Array:
	var w := size.x
	var h := size.y
	var out := [["hangar", "Ангар", Vector2(62, 44), 36], ["reset", "Заново", Vector2(146, 44), 36], ["view", "Вид", Vector2(230, 44), 36]]
	if not car:
		return out
	if car.parts.any(func(p): return p.id == "lamp"):
		out.append(["lights", "Фары", Vector2(62, 126), 34])
	if car.kind == "plane":
		out.append(["flaps", "Закрыл.\n" + ("вып" if car.flaps else "убр"), Vector2(146, 126), 34])
	if car.kind != "ground":
		out.append(["assist", "Помощь\n" + ("вкл" if car.assist else "выкл"), Vector2(314, 44), 36])
	if not touch:
		return out
	var ids: Array = car.guns.map(func(g): return g.id)
	if ids.any(func(i): return i in ["turret", "auto", "mg"]):
		out.append(["fire1", "ОГОНЬ", Vector2(w - 100, h - 110), 62])
	if ids.any(func(i): return i in ["rockets", "bomb"]):
		out.append(["fire2", "Ракеты\nБомбы", Vector2(w - 232, h - 78), 48])
	if car.kind != "plane" or car.on_ground:
		out.append(["brake", "Тормоз", Vector2(w - 232, h - 188), 44])
	if car.kind != "ground":
		out.append(["up", "Газ +" if car.kind == "plane" else "Вверх", Vector2(w - 62, h * 0.36), 44])
		out.append(["down", "Газ −" if car.kind == "plane" else "Вниз", Vector2(w - 62, h * 0.36 + 98), 44])
		out.append(["yl", "◄", Vector2(w - 262, h * 0.36), 36])
		out.append(["yr", "►", Vector2(w - 176, h * 0.36), 36])
	return out

func release_all() -> void:
	held.clear()
	stick_id = -99
	stick = Vector2.ZERO

func handle(e: InputEvent) -> bool:
	if e is InputEventScreenTouch:
		_touch(e.index, e.position, e.pressed)
		return true
	if e is InputEventScreenDrag:
		_drag(e.index, e.position, e.relative)
		return true
	return false

func _touch(i: int, p: Vector2, down: bool) -> void:
	if not down:
		held.erase(i)
		if i == stick_id:
			stick_id = -99
			stick = Vector2.ZERO
		return
	for b in buttons():
		if p.distance_to(b[2]) < b[3] * 1.15:
			held[i] = b[0]
			pressed_cmd.emit(b[0])
			return
	if p.x < size.x * 0.42 and stick_id == -99:
		stick_id = i
		stick_at = p
	else:
		held[i] = "look"

func _drag(i: int, p: Vector2, rel: Vector2) -> void:
	if i == stick_id:
		stick = ((p - stick_at) / 80.0).limit_length(1.0)
	elif held.get(i) == "look":
		look.emit(rel)

func _process(dt: float) -> void:
	msg_t = maxf(msg_t - dt, 0.0)
	if visible:
		queue_redraw()

func _text(p: Vector2, t: String, s := 18, c := Color.WHITE, al := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string_outline(font, p, t, al, w, s, 5, Color(0, 0, 0, 0.7))
	draw_string(font, p, t, al, w, s, c)

func _draw() -> void:
	if not is_instance_valid(car):
		return
	var w := size.x
	var h := size.y
	for b in buttons():
		var on: bool = held.values().has(b[0])
		draw_circle(b[2], b[3], Color(0.75, 0.4, 0.1, 0.8) if on else Color(0.08, 0.1, 0.1, 0.55))
		draw_arc(b[2], b[3], 0, TAU, 40, Color(1, 1, 1, 0.45), 2.0, true)
		var ln: PackedStringArray = b[1].split("\n")
		for i in ln.size():
			_text(b[2] + Vector2(-b[3], 5 + (i - (ln.size() - 1) * 0.5) * 17), ln[i], 13 if b[3] < 60 else 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, b[3] * 2)
	if touch:
		var c := stick_at if stick_id != -99 else Vector2(140, h - 140)
		draw_circle(c, 80, Color(0.08, 0.1, 0.1, 0.4))
		draw_arc(c, 80, 0, TAU, 48, Color(1, 1, 1, 0.35), 2.0, true)
		draw_circle(c + stick * 80, 32, Color(1, 1, 1, 0.45))
	# прицел
	var m := size * 0.5
	var col := Color(1, 1, 1, 0.8)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(m + d * 8, m + d * 20, col, 2.0)
	if pin != null:
		draw_arc(pin, 9, 0, TAU, 24, Color(1, 0.7, 0.2), 2.5, true)
		draw_circle(pin, 2, Color(1, 0.7, 0.2))
	if car.reload_left > 0.0:
		draw_arc(m, 28, -PI / 2, -PI / 2 + TAU * (1.0 - car.reload_left / maxf(car.reload_full, 0.1)), 40, Color(1, 0.7, 0.2, 0.9), 3.0, true)
	# приборы
	var y := 34.0
	var x := w - 270
	draw_style_box(_panel(), Rect2(x - 14, 8, 276, (190 if car.kind != "ground" else 144) + 20 * maxi(ceili(car.ammo.size() / 2.0) - 1, 0)))
	_text(Vector2(x, y + 6), "%d км/ч" % (car.linear_velocity.length() * 3.6), 30)
	var row := y + 32
	if car.kind == "ground":
		var gn: String = "Н" if absf(car.speed) < 0.3 and absf(car.in_y) < 0.05 else (("З" if car.speed < -0.3 else "") + str(car.gear + 1))
		_text(Vector2(x, row), "Передача %s   %d об/мин" % [gn, car.rpm])
		_text(Vector2(x, row + 22), "Крен %d°   Уклон %d°" % [_bank(), _pitch()])
		row += 44
	else:
		var gnd: float = car.global_position.y - world.height(car.global_position.x, car.global_position.z)
		_text(Vector2(x, row), "Высота %d м  (%+.0f м/с)" % [maxf(gnd, 0), car.linear_velocity.y])
		_text(Vector2(x, row + 22), "%s %d%%" % ["Газ" if car.kind == "plane" else "Шаг винта", car.throttle * 100])
		draw_rect(Rect2(x + 130, row + 11, 120, 10), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(x + 130, row + 11, 120 * car.throttle, 10), Color(0.95, 0.65, 0.2))
		_text(Vector2(x, row + 44), "Перегрузка %.1f g" % car.g_load, 18, Color.WHITE if absf(car.g_load) < 5 else Color(1, 0.5, 0.3))
		_text(Vector2(x, row + 66), "Угол атаки %d°" % car.aoa if car.kind == "plane" else "Крен %d°  Тангаж %d°" % [_bank(), _pitch()])
		row += 88
		_horizon(m)
		if car.stalled and car.kind == "plane" and not car.on_ground:
			_text(Vector2(0, h * 0.3), "СРЫВ ПОТОКА! Нос вниз", 28, Color(1, 0.35, 0.25), HORIZONTAL_ALIGNMENT_CENTER, w)
	var am := []
	for k in car.ammo:
		am.append("%s: %d" % [k, car.ammo[k]])
	if am.is_empty():
		am.append("Мишени: %d из %d" % [world.killed, world.targets.size()])
	for i in am.size(): # по два вида боеприпасов в строке
		_text(Vector2(x + 134 * (i % 2), row + 20 * (i >> 1)), am[i], 16)
	row += 20 * ((am.size() - 1) >> 1)
	row += 22
	if car.fuel_max > 0.0 and not car.god:
		var ft: float = car.fuel / car.fuel_max
		_text(Vector2(x, row), "Топливо %d л" % car.fuel, 16, Color.WHITE if ft > 0.15 else Color(1, 0.45, 0.3))
		if car.base_power > 0.0:
			_text(Vector2(x + 140, row), "Мотор %d°" % car.temp, 16, Color.WHITE if car.temp < 110.0 else Color(1, 0.45, 0.3))
	if car.fire_t > 0.0:
		_text(Vector2(0, h * 0.34), "ПОЖАР!", 30, Color(1, 0.4, 0.15), HORIZONTAL_ALIGNMENT_CENTER, w)
	if car.vrs > 0.4 and car.kind == "heli" and not car.on_ground:
		_text(Vector2(0, h * 0.3), "ВИХРЕВОЕ КОЛЬЦО! Лети вперёд", 26, Color(1, 0.35, 0.25), HORIZONTAL_ALIGNMENT_CENTER, w)
	if car.parts.is_empty() or car.wreck:
		_text(Vector2(0, h * 0.4), "Машина разрушена. Нажми «Заново» или «Ангар»", 28, Color(1, 0.6, 0.35), HORIZONTAL_ALIGNMENT_CENTER, w)
	if msg_t > 0.0:
		_text(Vector2(0, h * 0.24), msg, 24, Color(1, 0.88, 0.5, minf(msg_t, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, w)
	if not touch:
		var hint := "WASD — ехать   Пробел — тормоз   Мышь — прицел   ЛКМ — огонь   ПКМ — ракеты/бомбы   V — вид   R — заново   B — ангар"
		if car.kind == "plane":
			hint = "Shift/Ctrl — газ   S/W — нос вверх/вниз   A/D — крен   Q/E — руль   F — помощник   G — закрылки   ЛКМ/ПКМ — оружие   R — заново   B — ангар"
		elif car.kind == "heli":
			hint = "Shift/Ctrl — вверх/вниз   WASD — наклон   Q/E — поворот   F — помощник   ЛКМ/ПКМ — оружие   R — заново   B — ангар"
		_text(Vector2(0, h - 14), hint, 15, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, w)

func _bank() -> float:
	return rad_to_deg(atan2(-car.global_basis.x.y, car.global_basis.y.y))

func _pitch() -> float:
	return rad_to_deg(asin(clampf(-car.global_basis.z.y, -1, 1)))

func _horizon(m: Vector2) -> void:
	var a := -deg_to_rad(_bank())
	var o := m + Vector2(0, _pitch() * 4.0).rotated(a)
	var d := Vector2.RIGHT.rotated(a)
	draw_line(o - d * 190, o - d * 90, Color(0.5, 1, 0.6, 0.6), 2.0, true)
	draw_line(o + d * 90, o + d * 190, Color(0.5, 1, 0.6, 0.6), 2.0, true)

var _p: StyleBoxFlat
func _panel() -> StyleBoxFlat:
	if not _p:
		_p = StyleBoxFlat.new()
		_p.bg_color = Color(0.05, 0.07, 0.07, 0.55)
		_p.set_corner_radius_all(10)
	return _p
