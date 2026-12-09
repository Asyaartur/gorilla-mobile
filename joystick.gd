extends Control
## Floating virtual joystick. A touch that starts inside `zone` claims it.
## value.x = right, value.y = up, both in -1..1

var zone := Rect2()
var home := Vector2(200, 500)
var label := ""
var radius := 110.0
var touch_index := -1
var center := Vector2.ZERO
var knob := Vector2.ZERO
var value := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if touch_index == -1 and zone.has_point(event.position):
				touch_index = event.index
				center = event.position
				_set_knob(event.position)
				get_viewport().set_input_as_handled()
		elif event.index == touch_index:
			touch_index = -1
			knob = Vector2.ZERO
			value = Vector2.ZERO
			get_viewport().set_input_as_handled()
		queue_redraw()
	elif event is InputEventScreenDrag and event.index == touch_index:
		_set_knob(event.position)
		get_viewport().set_input_as_handled()
		queue_redraw()


func _set_knob(pos: Vector2) -> void:
	var d := pos - center
	if d.length() > radius:
		d = d.normalized() * radius
	knob = d
	value = Vector2(d.x, -d.y) / radius


func _draw() -> void:
	var c := center if touch_index != -1 else home
	draw_circle(c, radius, Color(1, 1, 1, 0.12))
	draw_arc(c, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.5), 3.0)
	draw_circle(c + knob, radius * 0.42, Color(1, 1, 1, 0.45))
	draw_string(ThemeDB.fallback_font, c + Vector2(-44, -radius - 14), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 1, 1, 0.8))
