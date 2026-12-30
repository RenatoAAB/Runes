extends Control
## Two transparent ink layers let the page bend around the spine while the
## binding, paper and hand stay in the same coordinates as the shelf.
const Spread := preload("res://scripts/ui/pause/ink.gd")
const COVER := preload("res://sprites/ui/notebook/grimoire/cover.png")
const PALM := preload("res://sprites/ui/notebook/grimoire/palm.png")
const THUMB := preload("res://sprites/ui/notebook/grimoire/thumb.png")
const Leaf := preload("res://scripts/ui/grimoire_leaf.gd")
const TURN := 0.32
const BINDING := Rect2(92, 5, 456, 344)
const GRIP := Vector2(147, 67)

var book := -1
var spread := 0
var _direction := 0
var _queued := 0
var _elapsed := 0.0
var _active := 0
var _layers: Array[SubViewport] = []
var _pages: Array[Spread] = []
var _leaf := Leaf.new()
var _thumb := Sprite2D.new()
var _faces: Array[SubViewport] = []
var _ink: Array[Sprite2D] = []


func _ready() -> void:
	name = "Reader"
	texture_filter = TEXTURE_FILTER_NEAREST
	size = Vector2(640, 360)
	for i in 2:
		var layer := SubViewport.new()
		layer.size_2d_override = Vector2i(size)
		layer.size_2d_override_stretch = true
		layer.disable_3d = true
		layer.transparent_bg = true
		layer.gui_disable_input = true
		layer.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		layer.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(layer)
		_layers.append(layer)
		var page := Spread.new()
		page.menu = get_parent()
		layer.add_child(page)
		_pages.append(page)
	# Crop both sides from the existing spreads at their native shelf density.
	# The shared leaf samples the same 134 × 184 print area as the handheld book.
	_leaf.paper = COVER
	_leaf.position = BINDING.position
	_leaf.scale = BINDING.size / COVER.get_size()
	for side in 2:
		var face := SubViewport.new()
		face.size = Vector2i((Vector2(134, 184) * _leaf.scale).round())
		face.disable_3d = true
		face.transparent_bg = true
		face.gui_disable_input = true
		face.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(face)
		_faces.append(face)
		var ink := Sprite2D.new()
		ink.centered = false
		ink.texture_filter = TEXTURE_FILTER_NEAREST
		face.add_child(ink)
		_ink.append(ink)
	add_child(_leaf)
	_thumb.centered = false
	_thumb.position = GRIP
	_thumb.texture = THUMB
	add_child(_thumb)
	get_viewport().size_changed.connect(_resize_ink, CONNECT_DEFERRED)
	mouse_filter = MOUSE_FILTER_IGNORE
	close()


func close() -> void:
	_leaf.hide()
	_thumb.position = GRIP
	hide()
	set_process(false)
	book = -1
	spread = 0
	_direction = 0
	_queued = 0


func open(index: int) -> void:
	close()
	book = index
	_resize_ink()
	_print(_active, 0)
	show()
	queue_redraw()


# Keep the hit regions and the physical leaf in book units. Rasterize the
# ink at the displayed page density, including the entrance layout's scale.
func _resize_ink() -> void:
	if book < 0 or not is_inside_tree():
		return
	var pixels := Vector2i((size * (get_viewport().get_stretch_transform() * get_global_transform_with_canvas()).get_scale()).round())
	if pixels.x < 2 or pixels.y < 2 or _layers[0].size == pixels:
		return
	for i in 2:
		_layers[i].size = pixels
		_ink[i].scale = size / Vector2(pixels)
		if i == _active or _direction:
			_layers[i].render_target_update_mode = SubViewport.UPDATE_ONCE
		if _direction:
			_faces[i].render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func _print(layer: int, number: int, hover := -1) -> void:
	_pages[layer].present(book, number, hover)
	_layers[layer].render_target_update_mode = SubViewport.UPDATE_ONCE


func turn(direction: int) -> void:
	if book < 0:
		return
	if _direction:
		_queued = direction
		return
	var target := spread + direction
	if target < 0 or target > 1:
		return
	_direction = direction
	_elapsed = 0.0
	_print(1 - _active, target)
	# Front is the departing page. Its reverse belongs to the next spread.
	for i in 2:
		var left := (direction < 0) == (i == 0)
		var origin := Vector2(30 if left else 189, 19)
		_ink[i].position = -(BINDING.position + origin * _leaf.scale).round()
		_ink[i].texture = _layers[_active if i == 0 else 1 - _active].get_texture()
		_faces[i].render_target_update_mode = SubViewport.UPDATE_ONCE
	_fold(0.0)
	set_process(true)
	queue_redraw()


func _fold(progress: float) -> void:
	_leaf.show_fold(progress, _direction < 0, _faces[0].get_texture(), _faces[1].get_texture())
	_thumb.position = GRIP + Vector2.DOWN * roundi(2 * sin(PI * progress))


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < TURN:
		_fold(_elapsed / TURN)
	else:
		_leaf.hide()
		_thumb.position = GRIP
		spread += _direction
		_active = 1 - _active
		_direction = 0
		set_process(false)
		if _queued:
			var next := _queued
			_queued = 0
			turn(next)
	queue_redraw()


func _draw() -> void:
	if book < 0:
		return
	draw_texture(PALM, GRIP)
	draw_texture_rect(COVER, BINDING, false)
	var current := _layers[_active].get_texture()
	if not _direction:
		draw_texture_rect(current, Rect2(Vector2.ZERO, size), false)
		return
	# Only the two stationary halves stay underneath the turning mesh.
	var next := _layers[1 - _active].get_texture()
	var left := Rect2(0, 0, 320, 360)
	var right := Rect2(320, 0, 320, 360)
	var half := current.get_size() * Vector2(0.5, 1.0)
	draw_texture_rect_region(current if _direction > 0 else next, left, Rect2(Vector2.ZERO, half))
	draw_texture_rect_region(next if _direction > 0 else current, right, Rect2(Vector2(half.x, 0), half))
