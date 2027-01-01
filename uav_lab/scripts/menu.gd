extends Node
## Главное меню и офис карьеры. Фоном крутится аппарат в ангаре

signal sandbox
signal job_chosen(job: Dictionary)

const Hangar := preload("res://scripts/hangar.gd")
const P := preload("res://scripts/parts.gd")
const K := preload("res://scripts/career.gd")
const R := preload("res://scripts/price.gd")

var bg: Node3D
var root: Control
var page := "main"
var c: Dictionary
var pick := 0
var _sure := false

func open(start: String, state: Dictionary) -> void:
	c = state
	bg = Hangar.new()
	add_child(bg)
	bg.showcase(P.preset(["Реактивная дельта", "Биплан", "Октокоптер-грузовик", "Двухбалочный дозорный", "Гоночный FPV 5″", "Утка"].pick_random()))
	var cl := CanvasLayer.new()
	add_child(cl)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Hangar.theme()
	cl.add_child(root)
	pick = K.open_jobs(c) - 1
	go(start)

func go(p: String) -> void:
	page = p
	for x in root.get_children(): x.queue_free()
	if p == "main": _main()
	else: _career()

func _label(par: Control, t: String, sz := 16, col := Color(.95, .96, .97)) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	par.add_child(l)
	return l

func _button(par: Control, t: String, f: Callable, h := 52, hot := false) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size.y = h
	if hot:
		b.add_theme_stylebox_override("normal", Hangar.sb(Color(.78, .32, .06)))
		b.add_theme_stylebox_override("hover", Hangar.sb(Color(.88, .38, .08)))
		b.add_theme_stylebox_override("disabled", Hangar.sb(Color(.2, .2, .2)))
	b.pressed.connect(f)
	par.add_child(b)
	return b

func _main() -> void:
	bg.shift = .32
	var p := PanelContainer.new()
	p.anchor_bottom = 1
	p.offset_right = 470
	p.add_theme_stylebox_override("panel", Hangar.sb(Color(.045, .052, .062, .93), 34))
	root.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	_label(v, "БПЛА\nКонструктор", 44)
	v.add_child(HSeparator.new())
	_mode(v, "Карьера", "Мало денег, три инвестора и один шанс показать, как он летает", func(): go("career"), true)
	_mode(v, "Песочница", "Любые детали без денег и ограничений", func(): sandbox.emit(), false)
	if OS.get_name() != "Web": _button(v, "Выйти", func(): get_tree().quit(), 46)

func _mode(par: Control, t: String, sub: String, f: Callable, hot: bool) -> void:
	var b := _button(par, "", f, 112, hot)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	_label(v, t, 25)
	_label(v, sub, 15, Color(1, 1, 1, .78))

func _career() -> void:
	bg.shift = 0.0
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.add_theme_stylebox_override("panel", Hangar.sb(Color(.045, .052, .062, .9), 18))
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	_button(h, "  Меню  ", func(): go("main"), 46)
	var tl := _label(h, "Моё конструкторское бюро", 24)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.autowrap_mode = TextServer.AUTOWRAP_OFF
	var mn := _label(h, "На счету %s" % R.rub(c.money), 24, Color(.55, .95, .62))
	mn.autowrap_mode = TextServer.AUTOWRAP_OFF
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	# ---- список проектов
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.x = 430
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.scroll_deadzone = 14
	row.add_child(sc)
	var ls := VBoxContainer.new()
	ls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ls.add_theme_constant_override("separation", 7)
	sc.add_child(ls)
	var n := K.open_jobs(c)
	for i in K.JOBS.size():
		var j: Dictionary = K.JOBS[i]
		var b := Button.new()
		b.custom_minimum_size.y = 62
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.disabled = i >= n
		b.add_theme_stylebox_override("disabled", Hangar.sb(Color(.08, .09, .1)))
		if i == pick: b.add_theme_stylebox_override("normal", Hangar.sb(Color(.30, .17, .08), 10, Hangar.ACC))
		b.text = "%d. %s\n" % [i + 1, j.n] + ("Откроется после проекта %d" % i if i >= n else ("Выполнен, получено %s" % R.rub(c.done[j.id]) if c.done.has(j.id) else "Инвестиции до %s" % R.rub(j.invest)))
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(func():
			pick = i
			go("career"))
		ls.add_child(b)
	_button(ls, "Точно начать заново? Деньги и проекты пропадут" if _sure else "Начать карьеру заново", func():
		if _sure:
			var f := K.fresh()
			for k in f: c[k] = f[k]
			K.write(c)
			pick = 0
		_sure = not _sure
		go("career"), 42).add_theme_font_size_override("font_size", 14)
	# ---- подробности
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var s2 := ScrollContainer.new()
	s2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s2.scroll_deadzone = 14
	right.add_child(s2)
	var r := VBoxContainer.new()
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_constant_override("separation", 7)
	s2.add_child(r)
	var job: Dictionary = K.JOBS[pick]
	var grey := Color(.68, .72, .77)
	_label(r, job.n, 30)
	_label(r, job.who, 16, Hangar.ACC)
	_label(r, job.text, 18)
	_label(r, "Бюджет на аппарат: %s      Инвестиции: до %s%s" % [R.rub(K.budget(c, job)), R.rub(K.prize(c, job)), " (повторный показ)" if c.done.has(job.id) else ""], 18, Color(.55, .95, .62))
	if K.budget(c, job) < int(job.budget): _label(r, "Сейчас на счету меньше, чем выделяют на этот проект. Повторный показ прошлых проектов приносит половину денег.", 15, Color(1, .62, .35))
	_label(r, "Аппарат должен", 15, grey)
	for q in job.need: _label(r, "•  " + K.need_text(q), 17)
	_label(r, "Программа показа", 15, grey)
	var t := ""
	for i in job.tasks.size(): t += ("  →  " if i else "") + K.task_text(job.tasks[i])
	_label(r, t, 17)
	_label(r, "Кто решает", 15, grey)
	for w in K.WHO: _label(r, "%s, %s. %s" % [w.n, w.r, w.like], 15)
	if not c.log.is_empty(): _label(r, "Последний показ: " + str(c.log[-1]), 15, grey)
	_button(right, "СОБИРАТЬ АППАРАТ", func(): job_chosen.emit(job), 62, true).add_theme_font_size_override("font_size", 21)
