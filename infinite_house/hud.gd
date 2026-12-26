class_name Hud
extends Control
## Рисует джойстик, кнопки и счётчики. Касания разбирает game.gd (нужен мультитач).

var stick_on := false
var stick_from := Vector2.ZERO
var stick := Vector2.ZERO
var run := false
var light := true
var stamina := 1.0
var touch := true
var info := ""
var caption := ""
var caption_t := 0.0
var note := ""
var note_t := 0.0
const RAD := 95.0

func btn_light() -> Vector2: return Vector2(size.x - 105, size.y - 250)
func btn_run() -> Vector2: return Vector2(size.x - 130, size.y - 110)
func btn_pause() -> Vector2: return Vector2(size.x - 60, 52)

func _process(d: float) -> void:
	caption_t = maxf(0, caption_t - d)
	note_t = maxf(0, note_t - d)
	queue_redraw()

func _center(f: Font, t: String, y: float, s: int, c: Color) -> void:
	draw_string(f, Vector2(2, y + 2), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, s, Color(0, 0, 0, c.a * 0.8))
	draw_string(f, Vector2(0, y), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, s, c)

func _draw() -> void:
	var f := get_theme_default_font()
	draw_string(f, Vector2(34, 48), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 0.92, 0.78, 0.75))
	if stamina < 0.99:
		draw_rect(Rect2(34, 62, 180, 5), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(34, 62, 180 * stamina, 5), Color(1, 0.85, 0.5, 0.8))
	if caption_t > 0:
		_center(f, caption, size.y * 0.2, 38, Color(1, 0.93, 0.8, clampf(minf(caption_t, 2.6 - caption_t) * 2, 0, 0.9)))
	if note_t > 0:
		var a := clampf(note_t * 1.5, 0, 1)
		var w := minf(size.x * 0.62, 760)
		var r := Rect2((size.x - w) / 2, size.y * 0.56, w, 150)
		draw_rect(r, Color(0.86, 0.8, 0.66, 0.94 * a))
		draw_rect(r, Color(0.3, 0.2, 0.1, a), false, 2)
		draw_multiline_string(f, r.position + Vector2(26, 46), note, HORIZONTAL_ALIGNMENT_CENTER, w - 52, 25, 4, Color(0.16, 0.1, 0.07, a))
	draw_circle(size / 2, 2.0, Color(1, 1, 1, 0.35))
	var p := btn_pause()
	draw_circle(p, 28, Color(0, 0, 0, 0.35))
	for s in [-1, 1]:
		draw_rect(Rect2(p + Vector2(s * 7 - 3, -11), Vector2(6, 22)), Color(1, 1, 1, 0.7))
	if not touch:
		return
	var c := stick_from if stick_on else Vector2(170, size.y - 170)
	draw_circle(c, RAD, Color(1, 1, 1, 0.07))
	draw_arc(c, RAD, 0, TAU, 40, Color(1, 1, 1, 0.25), 2, true)
	draw_circle(c + stick * RAD, 38, Color(1, 0.92, 0.78, 0.4 if stick_on else 0.2))
	_btn(f, btn_light(), 52, "Фонарь", light)
	_btn(f, btn_run(), 62, "Бег", run)

func _btn(f: Font, p: Vector2, r: float, t: String, on: bool) -> void:
	draw_circle(p, r, Color(1, 0.8, 0.45, 0.35) if on else Color(0, 0, 0, 0.35))
	draw_arc(p, r, 0, TAU, 40, Color(1, 0.9, 0.7, 0.5), 2, true)
	draw_string(f, p + Vector2(-r, 7), t, HORIZONTAL_ALIGNMENT_CENTER, r * 2, 20, Color(1, 1, 1, 0.85))
