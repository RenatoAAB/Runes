extends Control
const logo := preload("res://sprites/ui/grimoire_shelf/runes_title.res")
var elapsed := 0.0
var opacity := 1.0
func _ready():
	texture_filter = TEXTURE_FILTER_NEAREST
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
func _process(delta):
	elapsed += delta
	queue_redraw()
func _draw():
	var center := (size*0.5).floor()
	draw_rect(Rect2(Vector2.ZERO,size),Color("110d20cb") * Color(1,1,1,opacity))
	var extent := logo.get_size() * 2.0
	var bounds := Rect2(center - extent * 0.5, extent)
	var ink := Color(1,1,1,opacity)
	draw_texture_rect(logo,Rect2(bounds.position + Vector2(0,5), extent),false,Color(0.075,0.04,0.11,opacity*0.86))
	draw_texture_rect(logo,bounds,false,ink)
	var pulse := smoothstep(-1.0,1.0,sin(elapsed*2.9))
	var point := center + Vector2(0,140 + round(2*pulse))
	var tint := Color("ffb892")*Color(1,1,1,(0.52+pulse*0.44)*opacity)
	for i in 5:
		draw_rect(Rect2(point+Vector2(i-4,i),Vector2(9-2*i,1)),tint)
	for side in [-1,1]:
		draw_rect(Rect2(point+Vector2(side*12-1,1),Vector2(2,2)),tint)
