extends RefCounted

const INK := preload("res://scripts/ui/notebook_page.gd").INK


static func draw(p: Control) -> void:
	# Each 19 px slot leaves a 16 px opening and a 1 px gap to its neighbour.
	for y in 3:
		for x in 3:
			var center := Vector2(48 + 19 * x, 36 + 19 * y)
			var corner := center - Vector2(9, 9)
			p.draw_rect(Rect2(corner, Vector2(18, 1)), INK)
			p.draw_rect(Rect2(corner + Vector2(0, 17), Vector2(18, 1)), INK)
			p.draw_rect(Rect2(corner + Vector2(0, 1), Vector2(1, 16)), INK)
			p.draw_rect(Rect2(corner + Vector2(17, 1), Vector2(1, 16)), INK)
