extends RefCounted
## The shelf, bag and manuscript use one print for each oriented shape.
## The drag preview remains a grid because it must match the cells on the board.
static var _prints := {}

const SINGLE_KIT := preload("res://sprites/scenes/shop/piece-kits/one.png")
const LARGE_CASE := preload("res://sprites/scenes/shop/piece-kits/case.png")
const INK := Color8(143, 211, 255)
const LID_CENTER := Vector2(22, 14)
const ACROSS := Vector2(6, 2)
const DOWN := Vector2(-2, 6)


static func texture_for(shape: Array[Vector2i]) -> Texture2D:
	if shape.is_empty():
		return null
	if shape.size() == 1:
		return SINGLE_KIT

	if _prints.has(shape):
		return _prints[shape]
	var low := shape[0]
	var high := low
	for cell in shape:
		low = low.min(cell)
		high = high.max(cell)
	var dimensions := high - low + Vector2i.ONE
	# Three columns by two rows fit at the original Aseprite print pitch.
	var scale_factor := minf(1.0, minf(3.0 / dimensions.x, 2.0 / dimensions.y))
	var across := ACROSS * scale_factor
	var down := DOWN * scale_factor
	var origin := LID_CENTER - (across * dimensions.x + down * dimensions.y) * 0.5
	var image := LARGE_CASE.get_image()
	if image.is_compressed():
		image.decompress()
	for cell in shape:
		var p := origin + across * (cell.x - low.x) + down * (cell.y - low.y)
		_print_edge(image, p, p + across)
		_print_edge(image, p + down, p + down + across)
		_print_edge(image, p, p + down)
		_print_edge(image, p + across, p + across + down)
	var kit := ImageTexture.create_from_image(image)
	# Never retain a reference to a gameplay array that may rotate in place.
	_prints[shape.duplicate()] = kit
	return kit


static func _print_edge(image: Image, start: Vector2, finish: Vector2) -> void:
	for pixel in Geometry2D.bresenham_line(Vector2i(start.round()), Vector2i(finish.round())):
		image.set_pixelv(pixel, INK)
