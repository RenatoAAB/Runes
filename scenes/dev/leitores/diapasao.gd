extends "res://scripts/ui/panel_inscription.gd"

## Each working socket carries its own folded fork. Its enamel belongs to
## the stone and remains the same when a different rune is placed on it.
const ENAMELS := [
	Color("#fbb954"), Color("#30e1b9"), Color("#a884f3"),
	Color("#4d9be6"), Color("#ed8099")
]
const MORTISE := Color("#62556555")
const METAL_SHADOW := Color("#45293f")
const METAL := Color("#966c6c")
const REFLECTION := Color("#c7dcd0")

func invalidate() -> void:
	super.invalidate()
	queue_redraw()

func _draw_guide(_x: float, _first: Vector2, _last: Vector2, half: Vector2) -> void:
	for slot: GridSlot in main.grid_manager.grid:
		var coord := slot.grid_position
		if slot.is_void() or not main.grid_ui_slots.has(coord):
			continue
		var foot := center_at(coord) + Vector2(0, half.y - 3)
		# Recessed tips sit flush with the lip, with no idle animation.
		draw_rect(Rect2(foot + Vector2(-4, 0), Vector2(2, 1)), MORTISE)
		draw_rect(Rect2(foot + Vector2(3, 0), Vector2(2, 1)), MORTISE)

func _draw_reader(_rail_x: float, half: Vector2) -> void:
	var tint: Color = ENAMELS[(step.x + 2 * step.y) % ENAMELS.size()]
	var foot := center_at(step) + Vector2(0, half.y - 3)
	var phase := read_progress
	var lift := smoothstep(0.0, 0.21, phase) * (1.0 - smoothstep(0.82, 1.0, phase))
	var strike := sin(phase * TAU * 2.0) * lift
	var reach := roundf(5 + 6 * lift)
	var gap := roundf(5 + 1.8 * strike)

	# Two wave fronts trace the inside bevel of this socket only.
	for start in [0.10, 0.37]:
		var wave := (phase - float(start)) / 0.58
		if wave > 0.0 and wave < 1.0:
			for side in [-1, 1]:
				_draw_wave(foot, half, side, wave, tint)

	for side in [-1, 1]:
		var tip := foot + Vector2(side * gap, -reach)
		var elbow := foot + Vector2(side * 4, -3)
		var shoulder := tip + Vector2(0, 3)
		var prong := PackedVector2Array([foot, elbow, shoulder, tip])
		draw_polyline(prong, METAL_SHADOW, 4)
		draw_polyline(prong, METAL, 2)
		draw_line(shoulder, tip, tint, 3)
		draw_rect(Rect2(tip - Vector2(1, 1), Vector2(2, 1)), REFLECTION)

	# The captured droplet flattens and stretches between the vibrating tines.
	var bead := foot - Vector2(0, roundf(reach * 0.57))
	var width := roundf(2.0 + lift + maxf(0.0, strike))
	var height := roundf(2.0 + lift + maxf(0.0, -strike))
	var gem := PackedVector2Array([bead + Vector2(0, -height), bead + Vector2(width, 0),
		bead + Vector2(0, height), bead - Vector2(width, 0)])
	draw_colored_polygon(gem, tint)
	draw_rect(Rect2(bead - Vector2(1, 1), Vector2.ONE), REFLECTION)
	draw_rect(Rect2(foot - Vector2(3, 1), Vector2(7, 3)), METAL_SHADOW)
	draw_rect(Rect2(foot - Vector2(2, 1), Vector2(5, 1)), METAL)

func _draw_wave(foot: Vector2, half: Vector2, side: int, phase: float, tint: Color) -> void:
	# Stone channel runs from beneath the fork, around the corner and up the side.
	var wall := half.x - 3
	var route := PackedVector2Array([Vector2(3, -1), Vector2(wall - 5, -1),
		Vector2(wall, -6), Vector2(wall, -half.y * 1.48)])
	var wave_head := phase * (wall + half.y * 1.48 + 6.0)
	var passed := 0.0
	var tail := wave_head - 7.0
	for i in range(1, route.size()):
		var start := route[i - 1]
		var end := route[i]
		var length := start.distance_to(end)
		var lo := clampf(tail - passed, 0.0, length)
		var hi := clampf(wave_head - passed, 0.0, length)
		if hi > lo:
			var axis := Vector2(side, 1)
			var a := foot + start.move_toward(end, lo).round() * axis
			var b := foot + start.move_toward(end, hi).round() * axis
			draw_line(a, b, Color(METAL_SHADOW, 0.78), 3)
			draw_line(a, b, tint, 2)
		passed += length
