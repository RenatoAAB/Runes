extends "res://scripts/ui/panel_inscription.gd"

## A geode grows out of the panel jamb. The two inclusions in the active
## socket catch its tide; their light follows the Reader's own clock.
const GEODE_SHALE := Color("#323353")
const GEODE_VIOLET := Color("#6b3e75")
const GEODE_LILAC := Color("#905ea9")
const GEODE_DEEP := Color("#0b5e65")
const GEODE_BODY := Color("#0b8a8f")
const GEODE_MINT := Color("#30e1b9")
const GEODE_GLINT := Color("#8ff8e2")

func _geode_face(origin: Vector2, points: PackedVector2Array, color: Color, direction := Vector2.ONE) -> void:
	for i in points.size():
		points[i] = origin + points[i] * direction
	draw_colored_polygon(points, color)

func _geode_core(origin: Vector2, breath: float) -> void:
	# A low amethyst splinter and two unequal turquoise prisms share one root.
	_geode_face(origin, [Vector2(-13,-6), Vector2(-8,-5), Vector2(-2,4), Vector2(1,9), Vector2(-5,8), Vector2(-11,2)], GEODE_SHALE)
	_geode_face(origin, [Vector2(-12,-5), Vector2(-8,-3), Vector2(-4,5), Vector2(-8,2)], GEODE_LILAC)
	_geode_face(origin, [Vector2(-3,-16), Vector2(2,-11), Vector2(2,2), Vector2(-2,10), Vector2(-7,5), Vector2(-8,-9)], GEODE_SHALE)
	_geode_face(origin, [Vector2(-3,-14), Vector2(-2,-7), Vector2(-3,5), Vector2(-6,4), Vector2(-7,-8)], GEODE_MINT.lerp(GEODE_GLINT, breath))
	_geode_face(origin, [Vector2(-3,-14), Vector2(1,-10), Vector2(0,1), Vector2(-3,5), Vector2(-2,-7)], GEODE_BODY.lerp(GEODE_MINT, breath))
	_geode_face(origin, [Vector2(-1,0), Vector2(5,-6), Vector2(6,0), Vector2(2,7), Vector2(-2,10), Vector2(-4,6)], GEODE_SHALE)
	_geode_face(origin, [Vector2(4,-4), Vector2(3,1), Vector2(-2,7), Vector2(-2,3)], GEODE_GLINT)
	_geode_face(origin, [Vector2(5,-3), Vector2(5,0), Vector2(1,7), Vector2(-2,8), Vector2(3,1)], GEODE_DEEP.lerp(GEODE_BODY, breath))
	_geode_face(origin, [Vector2(-8,5), Vector2(-3,7), Vector2(2,5), Vector2(1,9), Vector2(-4,12), Vector2(-9,10)], GEODE_VIOLET)
	draw_line(origin + Vector2(-8,6), origin + Vector2(-4,8), GEODE_LILAC)

func _draw_guide(x: float, first: Vector2, _last: Vector2, _half: Vector2) -> void:
	var breath := 0.0
	if step.x >= 0:
		breath = clampf(1.0 - absf(read_progress - 0.21) * 2.5, 0.0, 1.0)
	_geode_core(Vector2(x - 2, first.y + 1), breath)

func _geode_inclusion(p: Vector2, axis: Vector2, breath: float) -> void:
	# Shards stay on the lip of the stone; their long faces open along the edge.
	var tip := 9.0 + roundf(4.0 * breath)
	var depth := 8.0 + roundf(3.0 * breath)
	_geode_face(p, [Vector2(0,1), Vector2(4,0), Vector2(tip,0), Vector2(tip-3,3), Vector2(6,4), Vector2(3,7), Vector2(2,depth), Vector2(0,depth-2)], GEODE_SHALE, axis)
	_geode_face(p, [Vector2(2,2), Vector2(6,1), Vector2(tip-1,1), Vector2(tip-4,3), Vector2(6,3), Vector2(3,5)], GEODE_BODY.lerp(GEODE_GLINT, breath), axis)
	_geode_face(p, [Vector2(1,3), Vector2(3,4), Vector2(2,depth-2), Vector2(1,depth-1)], GEODE_LILAC.lerp(GEODE_MINT, breath), axis)

func _draw_reader(rail_x: float, half: Vector2) -> void:
	var c := center_at(step)
	var top_left := c - half + Vector2(2,2)
	var lower_right := c + half - Vector2(2,2)
	var phase := read_progress
	var crest := sin(PI * phase)
	_geode_inclusion(top_left, Vector2.ONE, crest)
	_geode_inclusion(lower_right, -Vector2.ONE, sin(PI * smoothstep(0.15,1.0,phase)))
	# A brief packet of facets crosses the mortar then disappears into the socket.
	if phase < 0.57:
		var source_point := Vector2(rail_x - 3, center_at(Vector2i.ZERO).y + 6)
		var bend := Vector2(rail_x - 3, top_left.y - 2)
		var destination := top_left + Vector2(3,-2)
		var walked := smoothstep(0.0,0.57,phase) * (source_point.distance_to(bend) + bend.distance_to(destination))
		var vein := source_point.move_toward(bend, walked)
		if walked > source_point.distance_to(bend):
			vein = bend.move_toward(destination, walked - source_point.distance_to(bend))
		vein = vein.round()
		_geode_face(vein, [Vector2(-4,1),Vector2(-1,-2),Vector2(4,-1),Vector2(1,2)], GEODE_DEEP)
		draw_line(vein + Vector2(-1,0), vein + Vector2(2,-1), GEODE_GLINT)
