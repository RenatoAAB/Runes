extends Control
## A paper-colored pair of brackets follows the real controls in board coordinates.
## The marks share the board canvas with the runes and never intercept a drop.
const GOLD := Color("#ffdf98")
const MINT := Color("#aaffde")
const INK := Color("#302338")
var boxes: Array[Rect2] = []
var linked := false
var caption := ""
var _contributions := {}
@onready var shade: ColorRect = $FocusShade

func point_to(rects: Array[Rect2], draw_link: bool, text := "", contributions := {}) -> void:
	for source: Rect2 in contributions:
		rects.push_front(source)
	if rects == boxes and linked == draw_link and caption == text and _contributions == contributions:
		return
	_contributions = contributions
	boxes = rects
	linked = draw_link
	caption = text
	accessibility_name = text
	shade.visible = not boxes.is_empty()
	if shade.visible:
		var areas := PackedVector4Array()
		areas.resize(8)
		var count := mini(areas.size(), boxes.size())
		for i in count:
			var center := boxes[i].get_center()
			var half := boxes[i].size * 0.5
			areas[i] = Vector4(center.x, center.y, half.x, half.y)
		shade.material.set_shader_parameter("areas", areas)
		shade.material.set_shader_parameter("area_count", count)
	queue_redraw()

func emphasize(active: bool) -> void:
	shade.self_modulate.a = 1.0 if active else 0.42

func _draw() -> void:
	if linked and boxes.size() == 2:
		var vector := boxes[1].get_center() - boxes[0].get_center()
		if vector.length() > 10:
			var dir := vector.normalized()
			var a := _edge(boxes[0], dir) + dir * 2
			var b := _edge(boxes[1], -dir) - dir * 2
			if (b - a).dot(dir) <= 6:
				var mid := (a + b) * 0.5 + dir.orthogonal() * 9
				a = mid - dir * 10
				b = mid + dir * 10
			if (b - a).dot(dir) > 6:
				draw_dashed_line(a, b, INK, 4, 7)
				draw_dashed_line(a, b, GOLD, 2, 7)
				draw_colored_polygon(PackedVector2Array([b, b-dir*7+dir.orthogonal()*4, b-dir*7-dir.orthogonal()*4]), GOLD)
	for i in boxes.size():
		var box := boxes[i].grow(2)
		var source := _contributions.has(boxes[i])
		if source:
			box = boxes[i].grow(-2)
		var color := MINT if i == 1 and linked else GOLD
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			var p: Vector2 = box.position + box.size * corner
			var d: Vector2 = Vector2.ONE - 2.0 * corner
			var n := minf(5.0 if source else 9.0, minf(box.size.x, box.size.y) * 0.35)
			for width in ([2.0, 1.0] if source else [4.0, 2.0]):
				var stroke := INK if width == (2.0 if source else 4.0) else color
				draw_line(p, p + Vector2(d.x*n, 0), stroke, width)
				draw_line(p, p + Vector2(0, d.y*n), stroke, width)

func _edge(box: Rect2, dir: Vector2) -> Vector2:
	var half := box.size * 0.5
	var distance := minf(half.x / maxf(absf(dir.x), 0.0001), half.y / maxf(absf(dir.y), 0.0001))
	return box.get_center() + dir * distance

