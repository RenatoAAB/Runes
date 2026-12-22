extends StyleBox
## Whole pixels in canvas coordinates keep the same silhouette at every text height.
# Match the panel's two stone tones and garnet fittings.
const EDGE := Color("#2e222f")
const SPINE := Color("#45293f")
const LEATHER := Color("#7a3045")
const SHEET := Color("#fdcbb0")
const FOLD := Color("#fca790")
const BRASS := Color("#e6904e")

var compact: bool

func _init(small := false) -> void:
	compact = small
	content_margin_left = 16
	content_margin_right = 12
	content_margin_top = 8 if small else 13
	content_margin_bottom = 9 if small else 13

func _draw(canvas: RID, rect: Rect2) -> void:
	var box := Rect2i(rect.position.round(), rect.size.round())
	_binding(canvas, box)

func _bar(canvas: RID, x: int, y: int, w: int, h: int, ink: Color) -> void:
	if w > 0 and h > 0:
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x, y, w, h), ink)

func _binding(canvas: RID, r: Rect2i) -> void:
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	_bar(canvas, x, y+2, w, h-4, EDGE)
	_bar(canvas, x+2, y, w-4, h, EDGE)
	_bar(canvas, x+1, y+2, w-2, h-4, LEATHER)
	_bar(canvas, x+9, y+2, 2, h-4, SPINE)
	_bar(canvas, x+12, y+5, w-17, h-9, FOLD)
	_bar(canvas, x+14, y+4, w-21, h-11, SHEET)
	_bar(canvas, x+13, y+h-6, w-23, 1, LEATHER)
	for band in [y+7, y+h-10]:
		_bar(canvas, x+1, band-1, 9, 4, SPINE)
		_bar(canvas, x+1, band, 8, 2, BRASS)
	for i in 6:
		_bar(canvas, x+w-7+i, y+1+i, 6-i, 1, BRASS)
		_bar(canvas, x+w-7+i, y+h-2-i, 6-i, 1, BRASS)
	if not compact:
		var cy := y + (h >> 1)
		for i in range(-3, 4):
			_bar(canvas, x+2+absi(i), cy+i, 7-2*absi(i), 1, BRASS)
		_bar(canvas, x+5, cy-1, 1, 3, SPINE)
		_bar(canvas, x+w-29, y+1, 7, 7, LEATHER)
		_bar(canvas, x+w-29, y+8, 2, 2, LEATHER)
		_bar(canvas, x+w-24, y+8, 2, 2, LEATHER)
