extends RefCounted
## Preserve the placement order. Opposite domino rotations occupy the same
## cells, but the small divider joints in the approved B1 print are asymmetric.
const SHEET := preload("res://sprites/slots/bronze_b1.png")
const CUTS := {
	"single": Rect2i(0, 0, 40, 40),
	"domino_gold": Rect2i(0, 40, 80, 40),
	"l_shape": Rect2i(0, 80, 80, 80),
	"tetromino_t": Rect2i(0, 160, 120, 80),
}
static var _frames := {}


static func texture_for(group: ManaPieceVisual) -> Texture2D:
	var shape: Array[Vector2i] = []
	for cell in group.cells:
		shape.append(cell - group.origin_cell)
	if _frames.is_empty():
		_build_frames()
	return _frames.get(shape)


static func _build_frames() -> void:
	var sheet := SHEET.get_image()
	for id in CUTS:
		var data := load("res://resources/slot_pieces/piece_%s.tres" % id) as SlotPieceData
		var image := sheet.get_region(CUTS[id])
		for turn in 4:
			var shape := data.get_rotated_shape(turn)
			if _frames.has(shape):
				break
			_frames[shape] = ImageTexture.create_from_image(image)
			# SlotPieceData maps (x, y) to (y, -x) in screen coordinates.
			image.rotate_90(COUNTERCLOCKWISE)

