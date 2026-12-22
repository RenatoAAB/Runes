extends Control
## Seekable assembly of the actual mounted overlay. Does not own the slot or its mana.
## Coordinates are half-open source rectangles followed by the rivet/contact point.
const PARTS := {
	"accumulator": [
		[0,0,7,7, 3,4], [34,0,40,7, 35,2], [7,0,34,7, 7,1],
		[0,7,7,33, 2,7], [0,33,7,40, 2,34]],
	"charger": [
		[0,0,6,5, 2,2], [33,0,40,6, 35,2], [6,0,33,5, 30,2],
		[0,5,6,25, 1,5], [0,25,6,40, 2,25]],
	"conector": [
		[0,5,10,35, 2,20], [30,5,40,35, 37,20], [0,0,40,5, 19,2], [0,35,40,40, 19,37]],
	"stabilizer": [
		[0,0,10,10, 2,2], [30,30,40,40, 37,37], [30,0,40,10, 37,2], [0,30,10,40, 2,37]],
	"condenser": [
		[33,0,40,9, 36,7], [32,30,40,40, 36,32], [33,9,40,30, 37,10], [22,34,32,40, 30,37]],
	"resonator": [
		[0,0,16,7, 2,2], [24,33,40,40, 37,37], [24,0,40,7, 37,2], [0,33,16,40, 2,37]],
	"igniter": [
		[0,0,7,7, 2,3], [0,33,7,40, 3,36], [7,0,18,7, 7,1],
		[0,7,7,33, 2,18], [7,33,33,40, 15,37], [33,33,40,40, 35,37]],
	"pressurizer": [
		[0,0,7,8, 3,5], [0,34,7,40, 3,35], [7,0,26,8, 7,2],
		[0,8,7,34, 2,9], [7,34,33,40, 12,37], [33,30,40,40, 34,37]],
	"refractor": [
		[0,28,8,40, 2,36], [32,34,40,40, 34,37], [0,12,6,28, 2,14],
		[8,34,20,40, 9,37], [20,34,32,40, 21,37], [0,5,6,12, 2,10]],
	"catalyzer": [
		[0,0,7,8, 3,5], [34,0,40,8, 35,2], [7,0,20,8, 9,2],
		[20,0,34,8, 28,2], [0,8,7,22, 2,10], [0,22,7,40, 2,23]],
	"dispenser": [
		[8,8,32,20, 19,9], [8,20,32,34, 19,30], [0,12,8,30, 6,20], [32,12,40,30, 33,19]],
	"enhancer": [
		[0,0,6,15, 3,4], [34,0,40,15, 36,4], [6,0,34,6, 12,2],
		[0,20,6,34, 2,23], [34,20,40,34, 37,23]],
	"purifier": [
		[33,0,40,8, 36,5], [33,33,40,40, 37,34], [13,0,33,6, 31,2],
		[34,8,40,33, 37,9], [7,0,13,6, 11,2]],
	"transmuter": [
		[32,0,40,5, 37,2], [33,33,40,40, 37,35], [35,5,40,33, 37,10],
		[16,0,32,5, 30,2], [0,0,16,5, 14,2]]
}
const HOT := Color("#fbff86")
const GOLD := Color("#f9c22b")
const COPPER := Color("#fb6b1d")
const COAL := Color("#cd683d")
const CENTER := Vector2(20,20)
var _art: Texture2D
var _seconds := 0.0
var _parts: Array = []

func configure(texture: Texture2D) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size = Vector2(40,40)
	_art = texture
	var key := texture.resource_path.get_file().get_basename().trim_suffix("-overlay")
	var layout: Array = PARTS.get(key, [[0,0,20,20, 3,3], [20,20,40,40, 36,36],
		[20,0,40,20, 36,3], [0,20,20,40, 3,36]])
	_parts.clear()
	var pixels := texture.get_image()
	if pixels.is_compressed():
		pixels.decompress()
	for piece: Array in layout:
		# Trim empty margins so the flight follows each component's real center.
		var box := Rect2i(piece[0],piece[1],piece[2]-piece[0],piece[3]-piece[1])
		var used := pixels.get_region(box).get_used_rect()
		if used.has_area():
			_parts.append([Rect2(used.position+box.position,used.size),Vector2(piece[4],piece[5])])
	seek(0.0)

func seek(seconds: float) -> void:
	_seconds = seconds
	queue_redraw()

func _contact(i: int) -> float:
	return 0.28 + floorf(i*0.5)*0.115 + (i%2)*0.027

func _travel(center: Vector2, age: float) -> Vector2:
	var normal := (center-CENTER).normalized()
	var tangent := Vector2(-normal.y,normal.x)
	var t := clampf(1.0 + age/0.28,0,1)
	return normal * (29.0*(1.0-t*t)) + tangent * (sin(t*PI)*3.0)

func _draw() -> void:
	if not _art or _seconds < 0.0:
		return
	for i in _parts.size():
		var src: Rect2 = _parts[i][0]
		var age := _seconds - _contact(i)
		var launch := _contact(i) - 0.28
		if _seconds < launch - 0.00001:
			continue
		var offset := _travel(src.get_center(),age).round() if age < 0 else Vector2.ZERO
		var dest := Rect2(src.position+offset,src.size)
		if age < 0.0:
			var lift := minf(4.0,1.0+offset.length()*0.12)
			draw_texture_rect_region(_art,Rect2(dest.position+Vector2(1,roundf(lift)),src.size),
				src,Color(0.07,0.04,0.10,0.47))
		draw_texture_rect_region(_art,dest,src)
	for i in _parts.size():
		var age := _seconds-_contact(i)
		if age >= 0.0 and age < 0.26:
			_strike(_parts[i][1],age,i)

func _strike(at: Vector2, age: float, index: int) -> void:
	if age < 0.088:
		var r := 3 if age < 0.044 else 1
		draw_rect(Rect2(at-Vector2(r+1,1),Vector2(2*r+3,3)),Color(1.0,0.42,0.08,0.45))
		draw_rect(Rect2(at-Vector2(1,r+1),Vector2(3,2*r+3)),Color(1.0,0.42,0.08,0.45))
		draw_rect(Rect2(at-Vector2(r,0),Vector2(2*r+1,1)),HOT)
		draw_rect(Rect2(at-Vector2(0,r),Vector2(1,2*r+1)),HOT)
		draw_rect(Rect2(at,Vector2.ONE),Color.WHITE)
	for j in 7:
		var seed_value := (index*37+j*13)%17
		var life := 0.135 + seed_value*0.007
		var t := age/life
		if t > 1.0:
			continue
		var velocity := Vector2.from_angle(-PI-0.22+j*0.59 + (seed_value-8)*0.031)
		var arc := velocity * (7.0+seed_value*0.57)
		var pos := at + arc*(1.5*t-0.5*t*t) + Vector2(0,6*t*t)
		if t < 0.66:
			draw_rect(Rect2((pos-velocity*2.0).round(),Vector2.ONE),COAL)
			draw_rect(Rect2((pos-velocity).round(),Vector2.ONE),COPPER)
		var color := HOT if t < 0.22 else (GOLD if t < 0.52 else (COPPER if t < 0.8 else COAL))
		draw_rect(Rect2(pos.round(),Vector2.ONE),color)
