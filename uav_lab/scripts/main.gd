extends Node
## Переключает экраны: меню, ангар, полёт. Хранит, в песочнице мы или в карьере

const Hangar := preload("res://scripts/hangar.gd")
const Flight := preload("res://scripts/flight.gd")
const Menu := preload("res://scripts/menu.gd")
const P := preload("res://scripts/parts.gd")
const K := preload("res://scripts/career.gd")
const R := preload("res://scripts/price.gd")

var cur: Node
var d: Dictionary            # аппарат песочницы
var job := {}                # текущий проект карьеры, пусто в песочнице
var career: Dictionary
var cover: ColorRect
var _busy := false

func _ready() -> void:
	get_tree().quit_on_go_back = false
	var cl := CanvasLayer.new()
	cl.layer = 50
	add_child(cl)
	cover = ColorRect.new()
	cover.color = Color(.03, .035, .042)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(cover)
	var l := Label.new()
	l.text = "Загрузка"
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 26)
	cover.add_child(l)
	d = P.defaults()
	if FileAccess.file_exists(Hangar.SAVE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(Hangar.SAVE))
		if j is Dictionary and j.get("__last") is Dictionary: d = Hangar.clean(j["__last"])
	career = K.read()
	menu()

func _swap() -> bool:
	if _busy: return false
	_busy = true
	cover.visible = true
	Engine.time_scale = 1.0
	await get_tree().process_frame
	await get_tree().process_frame
	if cur:
		cur.queue_free()
		await cur.tree_exited
	_busy = false
	return true

func menu(page := "main") -> void:
	if not await _swap(): return
	get_viewport().scaling_3d_scale = 1.0
	job = {}
	cur = Menu.new()
	add_child(cur)
	cur.open(page, career)
	cur.sandbox.connect(hangar)
	cur.job_chosen.connect(func(j):
		job = j
		hangar())
	cover.visible = false

func design() -> Dictionary:
	if job.is_empty(): return d
	return Hangar.clean(career.d) if not career.d.is_empty() else K.starter()

func hangar() -> void:
	if not await _swap(): return
	get_viewport().scaling_3d_scale = 1.0
	cur = Hangar.new()
	add_child(cur)
	cur.open(design(), job, K.budget(career, job) if not job.is_empty() else 0)
	cur.fly.connect(flight)
	cur.back.connect(func(x):
		_keep(x)
		menu("main" if job.is_empty() else "career"))
	cover.visible = false

func _keep(x: Dictionary) -> void:
	if job.is_empty(): d = x
	else:
		career.d = x
		K.write(career)

func flight(x: Dictionary, show := false) -> void:
	_keep(x)
	if not await _swap(): return
	var f := x.duplicate(true)
	if not job.is_empty(): # в карьере погоду задаёт проект
		var base := P.defaults()
		for p in P.TABS[-1][1]:
			if p.k != "gfx": f[p.k] = base[p.k]
		f.soc = 100
		f.merge(job.env, true)
	get_viewport().scaling_3d_scale = [.7, .85, 1.0][int(f.gfx)]
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if int(f.gfx) == 0 else Viewport.MSAA_2X
	cur = Flight.new()
	add_child(cur)
	cur.begin(f, job, show, K.prize(career, job) if not job.is_empty() else 0)
	cur.exit_to_hangar.connect(hangar)
	cur.restart.connect(flight.bind(x, show))
	if cur.demo and show: cur.demo.finished.connect(_result)
	await get_tree().process_frame
	await get_tree().process_frame
	cover.visible = false

func _result(r: Dictionary) -> void:
	career.money = maxi(career.money - r.price + r.back + r.sum, K.START)
	if r.yes > 0: career.done[r.id] = maxi(int(career.done.get(r.id, 0)), r.sum)
	career.log.append("%s, вложились %d из 3, %s" % [job.n, r.yes, R.rub(r.sum)])
	career.log = career.log.slice(-20)
	K.write(career)
	menu("career")

func _notification(w: int) -> void:
	if w != NOTIFICATION_WM_GO_BACK_REQUEST: return
	if cur is Hangar: cur.leave()
	elif cur is Menu:
		if cur.page == "main": get_tree().quit()
		else: cur.go("main")
