extends Label
## The original label text is also the accessible level in practice and normal play.
const ENTALHE: FontFile = preload("res://text/fonts/RunesEntalhe.res")
const STAVE := "ᛁ"
const FONT_SIZE := 15
# Ink, shadow and cut edge from the crystal target (crystal_digits.png).
const INK := Color("#323353")
const DEPTH := Color("#0b5e65")
const EDGE := Color("#0b8a8f")


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func tally_groups() -> Array[int]:
	var count := text.to_int()
	var groups: Array[int] = []
	while count > 0:
		groups.append(mini(5, count))
		count -= 5
	return groups


## Group origins depend only on their index. Adding a second row never shifts the first.
func group_origin(index: int) -> Vector2:
	return Vector2(10 + (index % 2) * 22, 14 + floori(index / 2.0) * 15)


func _draw() -> void:
	var groups := tally_groups()
	for index in groups.size():
		var origin := group_origin(index)
		for i in mini(groups[index], 4):
			_cut(origin + Vector2(i * 4, 0), false)
		if groups[index] == 5:
			_cut(origin + Vector2(6, 0), true)


func _cut(center: Vector2, crossing: bool) -> void:
	# Tilt a longer copy of the very same rune across the four upright cuts.
	var size_px := 27 if crossing else FONT_SIZE
	var width := ENTALHE.get_char_size(STAVE.unicode_at(0), size_px).x
	var pen := Vector2(-roundf(width * 0.5), 10 if crossing else 5)
	draw_set_transform(center, 1.04 if crossing else 0.0)
	if not crossing:
		draw_char(ENTALHE, pen + Vector2.RIGHT, STAVE, size_px, EDGE)
	draw_char(ENTALHE, pen, STAVE, size_px, DEPTH)
	draw_char(ENTALHE, pen + Vector2.LEFT, STAVE, size_px, INK)
	draw_set_transform(Vector2.ZERO)
