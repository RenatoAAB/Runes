extends Node2D
## A moving fold or a chamber reveal. No Control is moved, hidden or made unclickable.
enum Gesture { LEAF, ARRIVAL, CLOSE }
var _gesture := Gesture.LEAF
var _age := 0.0
var _duration := 0.18

static func turn(surface: Control) -> void:
	_start(surface, Gesture.LEAF, 0.18)

static func arrive(surface: Control) -> void:
	_start(surface, Gesture.ARRIVAL, 0.30)

static func close(surface: Control) -> void:
	_start(surface, Gesture.CLOSE, 0.20)

static func _start(surface: Control, gesture: Gesture, duration: float) -> void:
	var old := surface.get_node_or_null("BookMotion")
	if old:
		old.free()
	var motion = new()
	motion.name = "BookMotion"
	motion._gesture = gesture
	motion._duration = duration
	motion.process_mode = Node.PROCESS_MODE_ALWAYS
	surface.add_child(motion)

func _process(delta: float) -> void:
	_age += delta
	if _age >= _duration:
		set_process(false)
		hide()
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var ratio := clampf(_age / _duration, 0, 1)
	if _gesture != Gesture.LEAF:
		# The full scene art is 640 × 360 even when the canvas root has no minimum size.
		var veil := Color("#2e222f")
		veil.a = (0.25 if _gesture == Gesture.ARRIVAL else 0.14) * (1.0 - ratio)
		var edge := floorf(360.0 * ratio)
		draw_rect(Rect2(0, edge, 640, 360 - edge), veil)
		if _gesture == Gesture.ARRIVAL:
			draw_rect(Rect2(0, maxf(0, edge - 18), 640, minf(edge, 18)), Color(1, 0.78, 0.60, 0.055))
		return
	var page := get_parent() as Control
	if page.size.x < 30 or page.size.y < 24:
		return
	var x := floorf(15 + (page.size.x - 28) * (1.0 - pow(1.0 - ratio, 2)))
	var h := page.size.y - 12
	draw_rect(Rect2(x, 5, 3, h), Color(0.32, 0.15, 0.23, 0.12))
	draw_rect(Rect2(x + 3, 5, 4, h), Color(1, 0.94, 0.76, 0.20))
