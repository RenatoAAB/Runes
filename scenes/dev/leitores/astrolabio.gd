extends "res://scripts/ui/panel_inscription.gd"

## The seal's socket is carved into the frame. Its twin crowns turn around
## the occupied cell, leaving the rune and its elemental sign legible.
const SEAL_SHADE := Color("#45293f")
const SEAL_BASALT := Color("#625565")
const SEAL_FACE := Color("#7f708a")
const SEAL_EDGE := Color("#9babb2")
const SEAL_WINE := Color("#7a3045")
const SEAL_RUBY := Color("#c32454")
const SEAL_SPARK := Color("#fdcbb0")

func _seal_point(center: Vector2, radius: float, angle: float) -> Vector2:
	return center + (Vector2.from_angle(angle) * radius).round()

func _seal_stone(center: Vector2, radius: float, angle: float, half_span: float, hot: bool) -> void:
	# An individual voussoir has a bevel, two cut ends and an incised mark.
	var corners := PackedVector2Array()
	for fraction in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		corners.append(_seal_point(center, radius, angle + half_span * float(fraction)))
	for fraction in [1.0, 0.5, 0.0, -0.5, -1.0]:
		corners.append(_seal_point(center, radius - 3.0, angle + half_span * float(fraction)))
	draw_colored_polygon(corners, SEAL_FACE)
	corners.append(corners[0])
	draw_polyline(corners, SEAL_SHADE, 1.0)
	draw_line(corners[1], corners[2], SEAL_EDGE, 1.0)
	var cut := _seal_point(center, radius - 1.0, angle)
	draw_line(cut, _seal_point(center, radius - 3.0, angle + 0.08), SEAL_SPARK if hot else SEAL_WINE)

func _draw_guide(x: float, first: Vector2, _last: Vector2, _half: Vector2) -> void:
	var boss := Vector2(x - 5, first.y)
	# A tapered foot binds the small rose to the panel's bevel.
	diamond(boss + Vector2.DOWN * 3, 10, SEAL_SHADE)
	diamond(boss + Vector2.DOWN * 4, 7, SEAL_BASALT)
	draw_circle(boss, 10.0, SEAL_SHADE)
	draw_circle(boss, 8.0, SEAL_WINE)
	for i in 6:
		_seal_stone(boss, 9.0, i * TAU / 6.0 - PI / 2.0, 0.39, false)
	diamond(boss, 4, SEAL_SHADE)
	diamond(boss, 3, SEAL_RUBY)
	draw_rect(Rect2(boss + Vector2(-1,-2), Vector2(1,2)), SEAL_SPARK)

func _draw_reader(rail_x: float, half: Vector2) -> void:
	var center := center_at(step)
	var progress := read_progress
	var lock_in := smoothstep(0.03, 0.70, progress)
	var catch_light := progress >= 0.58 and progress < 0.91
	var radius := minf(half.x, half.y) - 2.5
	var offset := (1.0 - lock_in) * 0.75
	# Three keyed stones per crown turn with opposite handedness, then seat
	# in the same six cardinal bearings as the parent rose.
	for i in 6:
		var bearing := -PI / 2.0 + i * TAU / 6.0
		var twist := offset if i < 3 else -offset
		var outer := radius if i < 3 else radius - 1.0
		_seal_stone(center, outer, bearing + twist, 0.34, catch_light)
	# The keeper on the parent seal answers when the two crowns align.
	var boss := Vector2(rail_x - 5, center_at(Vector2i.ZERO).y)
	diamond(boss, 2, SEAL_SPARK if catch_light else SEAL_RUBY)
