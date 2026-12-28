extends Node2D
## Two ink buffers keep the previous inscription on the turning sheet.
## Input and selection remain with TooltipManager, even during the exit delay.
@onready var _cover: Texture2D = load("res://sprites/ui/notebook/grimoire/cover.png")
@onready var _palm_texture: Texture2D = load("res://sprites/ui/notebook/grimoire/palm.png")
@onready var _thumb_texture: Texture2D = load("res://sprites/ui/notebook/grimoire/thumb.png")
const INK_SIZE := Vector2i(134, 184)
const LEFT := -146.0
const RIGHT := 439.0
# Above the embroidered balance (x=133), cover row 242 meets pouch row 300.
const LEFT_TOP := 57.0
const LEFT_GRIP := deg_to_rad(24.0)
const POUCH_EDGE := 193.0
const HINGE := Vector2(173, 236)
const WAIT := 0.370
const TURN := 0.350
const SLIDE := 0.410
const UP := 0.260
const DOWN := 0.250

var _leaf := preload("res://scripts/ui/grimoire_leaf.gd").new()
var _buffers: Array[SubViewport] = []
var _palm: Sprite2D
var _thumb: Sprite2D
var _text := Sprite2D.new()
var _current := 0
var _key := ""
var _from_key := ""
var _point := Vector2.ZERO
var _from_point := Vector2.ZERO
var _right := false
var _from_right := false
var _start_left := false
var _forward := true
var _turn := 1.0
var _wait := -1.0
var _lift := 0.0
var _start_height := 0.0
var _height := 0.0
var _raising := false
var investigating := false
var recycling := false


func spread(active: bool) -> void:
	investigating = active
	if active:
		if not _forward:
			_current = 1 - _current
			_right = _from_right
			_point = _from_point
		_forward = true
		_turn = 1.0
		_height = 1.0
		_lift = 1.0
		_wait = -1.0
	_pose()


func _ready() -> void:
	name = "Grimoire"
	texture_filter = TEXTURE_FILTER_NEAREST
	for i in 2:
		var buffer := SubViewport.new()
		buffer.size_2d_override = INK_SIZE
		buffer.size_2d_override_stretch = true
		buffer.gui_disable_input = true
		buffer.transparent_bg = true
		buffer.disable_3d = true
		buffer.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(buffer)
		_buffers.append(buffer)
	get_viewport().size_changed.connect(_resize_ink)
	_resize_ink()
	_palm = _sprite(_palm_texture)
	_sprite(_cover)
	_text.centered = false
	add_child(_text)
	_leaf.paper = _cover
	add_child(_leaf)
	_thumb = _sprite(_thumb_texture)
	cancel()


# Keep the page geometry in game pixels, but rasterize the glyphs at the
# same density as a RichTextLabel drawn directly on the game viewport.
func _resize_ink() -> void:
	var density := maxi(1, roundi(get_viewport().get_stretch_transform().get_scale().x))
	for buffer in _buffers:
		buffer.size = INK_SIZE * density
	_text.scale = Vector2.ONE / density


func _sprite(image: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = image
	add_child(sprite)
	return sprite


func cancel() -> void:
	investigating = false
	recycling = false
	_key = ""
	_from_key = ""
	_turn = 1.0
	_wait = -1.0
	_height = 0.0
	_raising = false
	_leaf.hide()
	for buffer in _buffers:
		buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	hide()
	set_process(false)


func release_entry() -> void:
	if visible and _raising and _wait < 0.0:
		_wait = WAIT
		set_process(true)


func inspect(key: String, point: Vector2, direction := 0) -> SubViewport:
	# Keep the 40 px slot around the pointer free on either side.
	var side := point.x <= RIGHT - 20
	_wait = -1.0
	if not visible:
		_right = side
		_from_right = side
		_forward = true
		_point = point
		_turn = 1.0
		show()
	elif key != _key:
		if key == _from_key and _turn < 1.0:
			_forward = not _forward
		else:
			_from_key = _key
			_from_point = _point
			_from_right = _right
			_current = 1 - _current
			_start_left = _right if side != _right else (point.x < _point.x or (is_equal_approx(point.x, _point.x) and point.y < _point.y))
			if direction != 0:
				_start_left = direction < 0
			_point = point
			_right = side
			_forward = true
			_turn = 0.0
	_key = key
	if not _raising:
		_raising = true
		_start_height = _height
		_lift = 0.0
	var index := _current if _forward else 1 - _current
	_buffers[1 - index].render_target_update_mode = SubViewport.UPDATE_DISABLED
	_buffers[index].render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)
	_pose()
	return _buffers[index]


func _process(delta: float) -> void:
	if (get_viewport().gui_is_dragging() and not recycling) or not is_visible_in_tree():
		cancel()
		return
	if _wait >= 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_wait = -1.0
			_raising = false
			_start_height = _height
			_lift = 0.0
	var duration := UP * maxf(0.35, 1.0 - _start_height) if _raising else DOWN
	_lift = minf(1.0, _lift + delta / duration)
	if _raising:
		_height = lerpf(_start_height, 1.0, 1.0 - pow(1.0 - _lift, 3))
	else:
		_height = _start_height * (1.0 - _lift * _lift * (2.0 - _lift))
		if _lift >= 1.0:
			cancel()
			return
	if _turn < 1.0:
		var speed := 1.0 / (SLIDE if _from_right != _right else TURN)
		_turn = move_toward(_turn, 1.0 if _forward else 0.0, delta * speed)
		if not _forward and _turn <= 0.0:
			_point = _from_point
			_right = _from_right
			_current = 1 - _current
			_forward = true
			_turn = 1.0
	_pose()
	if _lift >= 1.0 and _turn >= 1.0 and _wait < 0.0:
		set_process(false)


func _origin(right: bool) -> Vector2:
	return Vector2(30 if right else 189, 19)


func reading_bounds() -> Rect2:
	var side := _right if _forward else _from_right
	var area := get_viewport_rect()
	var book := Rect2(Vector2(RIGHT, 84) if side else Vector2(LEFT, LEFT_TOP), _cover.get_size())
	return area.intersection(book)


func _pose() -> void:
	var slide := sin(PI * _turn) * (int(_right) - int(_from_right))
	var sway := sin(PI * _lift) * ((1.0 if _raising else 0.0) - _start_height) * (-1 if _from_right else 1)
	var x := lerpf(RIGHT if _from_right else LEFT, RIGHT if _right else LEFT, smoothstep(0.0, 1.0, _turn))
	var y := 368.0 - 284.0 * _height - absf(slide) * 13.0
	if _raising:
		y -= sin(PI * _lift) * _lift * 10.0 * (1.0 - _start_height)
	var clearance := smoothstep(POUCH_EDGE, RIGHT, x)
	if not _right and _turn >= 0.999:
		x -= 210.0 * (1.0 - _height)
	y = lerpf(LEFT_TOP - absf(slide) * 7.0, y, clearance)
	# Pivot both halves of the hand around the grip, keeping the original
	# palm / cover / thumb draw order and the scene's inherited Z layer.
	var angle := 0.0 if investigating else LEFT_GRIP * (1.0 - clearance)
	_palm.rotation = angle
	_thumb.rotation = angle
	_palm.position = (HINGE - HINGE.rotated(angle)).round()
	sway *= clearance
	rotation = sway * 0.04 - slide * 0.043 * clearance
	position = Vector2(x + sway * 6.0, y).round() + HINGE - HINGE.rotated(rotation)
	_thumb.position = _palm.position + Vector2.DOWN * roundf(2.0 * sin(PI * _turn))
	var before := _buffers[1 - _current].get_texture()
	var after := _buffers[_current].get_texture()
	if investigating:
		rotation = 0
		position = Vector2(200, 84)
		_leaf.hide()
		_text.texture = after
		_text.position = _origin(true)
		return
	if _turn >= 0.999 or _turn <= 0.001:
		_leaf.hide()
		_text.texture = after if _turn > 0.5 else before
		_text.position = _origin(_right if _turn > 0.5 else _from_right)
		return
	var front := before if _start_left == _from_right else null
	var back := after if _start_left != _right else null
	_text.texture = null if _right != _from_right else (after if front else before)
	_text.position = _origin(_right)
	_leaf.rest_ink = _text.texture
	_leaf.show_fold(_turn, _start_left, front, back)
