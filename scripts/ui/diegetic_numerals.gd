class_name DiegeticNumerals
extends Control

## Atlas columns are 0–9 followed by minus. Each row is one hand-drawn cut.
const GLYPHS := "0123456789-"
const FRAME_SECONDS := 0.045
# Fourth atlas row: the stone is hot and the new groove is partly formed.
const HOT_RESTART_AGE := 3 * FRAME_SECONDS

# Entalhe at stitch scale. Each row is a seven-bit cross-section of the thread.
const STITCH_DIGITS := [
	[8,28,54,99,99,99,99,99,54,28,8],
	[8,24,56,104,24,24,24,24,24,127,127],
	[8,28,54,99,3,6,12,24,48,127,127],
	[127,127,6,12,24,12,6,99,54,28,8],
	[6,14,30,54,102,102,127,127,6,6,6],
	[127,127,96,96,124,118,3,99,54,28,8],
	[3,6,12,24,54,99,99,99,54,28,8],
	[127,127,3,6,7,62,120,24,24,48,48],
	[8,28,54,99,54,28,54,99,54,28,8],
	[8,28,54,99,99,99,54,12,24,48,96]
]

enum Alignment { CENTER, RIGHT }

@export var atlas: Texture2D
@export var cell := Vector2i(9, 13)
@export var alignment := Alignment.CENTER

var _dissolve: Tween
var digits := ""
var inscription_rate := 1.0
var _ages := PackedFloat32Array()


func _ready() -> void:
	set_process(false)


func clear_value() -> void:
	_end_dissolve()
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


## Reveal a new target on the crystal without delaying its actual value.
func reveal_target(value: int) -> void:
	var reveal := not digits.is_empty() and digits != str(value)
	_end_dissolve()
	set_value(value)
	if not reveal or not is_visible_in_tree() or get_tree().paused:
		return
	# Uniform change of ink keeps the new target legible throughout the reveal.
	_reveal = 0.0
	_dissolve = create_tween()
	_dissolve.tween_method(_set_reveal, 0.0, 1.0, 0.30)
	_dissolve.tween_callback(_clear_ink)

var _reveal := 1.0
const ENTALHE := preload("res://text/fonts/RunesEntalhe.res")

func _set_reveal(t: float) -> void:
	_reveal = t
	queue_redraw()

func _clear_ink() -> void:
	_set_reveal(1.0)
	_dissolve = null

func _end_dissolve() -> void:
	if _dissolve:
		_dissolve.kill()
		_clear_ink()


func _end_time() -> float:
	return (atlas.get_height() / cell.y - 1) * FRAME_SECONDS


## On a teaching hold, leave the updated number engraved and readable.
func finish_inscription() -> void:
	_end_dissolve()
	if not digits.is_empty() and atlas:
		_ages.fill(_end_time())
		set_process(false)
		queue_redraw()


func _process(delta: float) -> void:
	var end_time := _end_time()
	var still_cutting := false
	for i in _ages.size():
		_ages[i] = minf(_ages[i] + delta * inscription_rate, end_time)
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


var _rim_atlas: ImageTexture

func _edge_mask() -> Texture2D:
	if not _rim_atlas:
		var mask := atlas.get_image()
		mask.convert(Image.FORMAT_RGBA8)
		for y in mask.get_height():
			for x in mask.get_width():
				if mask.get_pixel(x, y).a > 0:
					mask.set_pixel(x, y, Color.WHITE)
		_rim_atlas = ImageTexture.create_from_image(mask)
	return _rim_atlas

func _draw_target() -> void:
	var ink := Color("#323353").lerp(Color("#2e222f"), _reveal)
	var rows := ceili(digits.length() / 7.0)
	for row in rows:
		var line := digits.substr(7 * row, 7)
		# Preserve a full-size cut as long as possible. Narrow the side
		# bearings before reducing stroke height for exceptionally long targets.
		var px := 17 if line.length() <= 4 else (16 if line.length() == 5 else (15 if line.length() == 6 else 14))
		px = mini(px, 15 if rows == 2 else (12 if rows > 2 else 19))
		var advance := minf(11.0, (size.x - 5.0) / line.length())
		if line.length() == 7:
			advance = 8.4
		var center_y := size.y * 0.5 + (row - (rows - 1) * 0.5) * minf(16.0, size.y / rows)
		for index in line.length():
			var center_x := size.x * 0.5 + (index - (line.length()-1)*0.5) * advance
			var width := ENTALHE.get_char_size(line.unicode_at(index), px).x
			var pen := Vector2(center_x - width * 0.5, center_y + px * 0.34).floor()
			draw_char(ENTALHE, pen, line[index], px, ink)

func _draw() -> void:
	if not atlas:
		return
	if atlas.resource_path == "res://sprites/ui/crystal_digits.png":
		_draw_target()
		return
	for i in digits.length():
		var stage := floori((_ages[i] + 0.00001) / FRAME_SECONDS)
		var source := Rect2(GLYPHS.find(digits[i]) * cell.x, stage * cell.y, cell.x, cell.y)
		var dst := glyph_rect(i)
		var stone := atlas.resource_path == "res://sprites/ui/stone_digits.png"
		if stone and _ages[i] >= _end_time() - 0.00001 and material == null and digits.length() * cell.x <= size.x:
			var lip := dst
			lip.position += Vector2.DOWN
			draw_texture_rect_region(_edge_mask(), lip, source, Color("#fdcbb0"))
			lip.position = dst.position + Vector2.UP
			draw_texture_rect_region(_edge_mask(), lip, source, Color("#cd683d"))
		draw_texture_rect_region(atlas, dst, source)
