extends Node

const Hangar := preload("res://scripts/hangar.gd")
const Flight := preload("res://scripts/flight.gd")
const P := preload("res://scripts/parts.gd")

var cur: Node
var d: Dictionary
var cover: ColorRect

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
	l.text = "Готовим полигон"
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 26)
	cover.add_child(l)
	d = P.defaults()
	if FileAccess.file_exists(Hangar.SAVE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(Hangar.SAVE))
		if j is Dictionary and j.get("__last") is Dictionary: d = Hangar.clean(j["__last"])
	hangar()

func _swap() -> void:
	cover.visible = true
	Engine.time_scale = 1.0
	await get_tree().process_frame
	await get_tree().process_frame
	if cur:
		cur.queue_free()
		await cur.tree_exited

func hangar() -> void:
	await _swap()
	get_viewport().scaling_3d_scale = 1.0
	cur = Hangar.new()
	add_child(cur)
	cur.open(d)
	cur.fly.connect(flight, CONNECT_ONE_SHOT)
	cover.visible = false

func flight(design: Dictionary) -> void:
	d = design
	await _swap()
	get_viewport().scaling_3d_scale = [.7, .85, 1.0][int(d.gfx)]
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if int(d.gfx) == 0 else Viewport.MSAA_2X
	cur = Flight.new()
	add_child(cur)
	cur.begin(d)
	cur.exit_to_hangar.connect(hangar, CONNECT_ONE_SHOT)
	cur.restart.connect(flight.bind(d), CONNECT_ONE_SHOT)
	await get_tree().process_frame
	await get_tree().process_frame
	cover.visible = false

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_GO_BACK_REQUEST and cur is Hangar: get_tree().quit()
