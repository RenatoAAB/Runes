class_name DiegeticNumerals
extends Control

## Atlas columns are 0–9 followed by minus. Each row is one hand-drawn cut.
const GLYPHS := "0123456789-"
const FRAME_SECONDS := 0.045
# Fourth atlas row: the stone is hot and the new groove is partly formed.
const HOT_RESTART_AGE := 3 * FRAME_SECONDS

enum Alignment { CENTER, RIGHT }

@export var atlas: Texture2D
@export var cell := Vector2i(9, 13)
@export var alignment := Alignment.CENTER

var digits := ""
var _ages := PackedFloat32Array()


func _ready() -> void:
	set_process(false)


func clear_value() -> void:
	digits = ""
	_ages.clear()
	set_process(false)
	queue_redraw()


func set_value(value: int) -> void:
	var updated := str(value)
	if updated == digits:
		return
	var changed_ages := PackedFloat32Array()
	var end_time := _end_time()
	for i in updated.length():
		# Match units with units when the number gains or loses a place.
		var old := i + digits.length() - updated.length()
		var age := 0.0
		if old >= 0 and old < digits.length():
			if updated[i] == digits[old]:
				age = _ages[old]
			elif _ages[old] < end_time - 0.00001:
				# A changing digit reheats the groove, even if it was almost cold.
				age = minf(_ages[old], HOT_RESTART_AGE)
		changed_ages.append(age)
	_ages = changed_ages
	digits = updated
	set_process(end_time > 0.0)
	queue_redraw()


func _end_time() -> float:
	return (atlas.get_height() / cell.y - 1) * FRAME_SECONDS


func _process(delta: float) -> void:
	var end_time := _end_time()
	var still_cutting := false
	for i in _ages.size():
		_ages[i] = minf(_ages[i] + delta, end_time)
		still_cutting = still_cutting or _ages[i] < end_time - 0.00001
	set_process(still_cutting)
	queue_redraw()


func glyph_rect(index: int) -> Rect2:
	# Keep native pixels for long targets. Wrap only beyond the physical face.
	var columns := maxi(1, floori(size.x / cell.x))
	var rows := ceili(float(digits.length()) / columns)
	if alignment == Alignment.RIGHT:
		# Count places from units. Overflow adds a row above the existing cut.
		var place := digits.length() - 1 - index
		var line_from_bottom := floori(float(place) / columns)
		var x := floori(size.x) - ((place % columns) + 1) * cell.x
		# The atlas has transparent outer rows; adjacent lines share one.
		var row_step := cell.y - 1
		var block_height := cell.y + (rows - 1) * row_step
		var block_top := floori((size.y - block_height) * 0.5)
		var y := block_top + (rows - 1 - line_from_bottom) * row_step
		return Rect2(Vector2i(x, y), cell)
	var row := floori(float(index) / columns)
	var count := mini(columns, digits.length() - row * columns)
	var left := floori((size.x - count * cell.x) * 0.5)
	var top := floori((size.y - rows * cell.y) * 0.5)
	return Rect2(left + (index % columns) * cell.x, top + row * cell.y, cell.x, cell.y)


func _draw() -> void:
	if not atlas:
		return
	for i in digits.length():
		var stage := floori((_ages[i] + 0.00001) / FRAME_SECONDS)
		var source := Rect2(GLYPHS.find(digits[i]) * cell.x, stage * cell.y, cell.x, cell.y)
		draw_texture_rect_region(atlas, glyph_rect(i), source)
