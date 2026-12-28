extends "res://scripts/ui/grimoire_layout.gd"
## The handheld book prints into the animated leaf's ink buffer.
var motion := preload("res://scripts/ui/grimoire_motion.gd").new()
var _entry_key := ""


func _ready() -> void:
	super()
	definition.reparent(motion, false)
	definition.position = Vector2(189, 19)


func present(data: Dictionary) -> void:
	if data.is_empty():
		motion.release_entry()
		_history = []
		super(data)
		return
	var hovered := get_viewport().gui_get_hovered_control()
	var owner_id := hovered.get_instance_id() if hovered else 0
	var key := "%s:%s" % [owner_id, data.get("inspection_key", data.get("entity_id", data.title))]
	if visible and (is_same(data, _last_data) or (key == _entry_key and data == _last_data)) and data.get("history", []) == _history:
		return
	if key != _entry_key:
		page_index = 0
	_entry_key = key
	motion.recycling = data.get("recycling", false)
	super(data)
	_bind_leaf(0)


func turn_page(direction: int) -> bool:
	if not super(direction):
		return false
	_bind_leaf(direction)
	return true


func _bind_leaf(direction: int) -> void:
	var target := motion.inspect("%s:%d" % [_entry_key, page_index], get_global_mouse_position(), direction)
	if _print.get_parent() != target:
		_print.reparent(target, false)
	var bounds := motion.reading_bounds()
	size = bounds.size
	position = bounds.position


func investigate(active: bool) -> void:
	motion.spread(active)
	super(active)
	var buffer := _print.get_parent() as SubViewport
	if active:
		buffer.gui_disable_input = false
		buffer.notify_mouse_entered()
	else:
		buffer.notify_mouse_exited()
		buffer.gui_disable_input = true


func inspect_at(point: Vector2) -> void:
	var local := motion.to_local(point) - Vector2(30, 19)
	var move := InputEventMouseMotion.new()
	move.position = local
	move.global_position = local
	var buffer := _print.get_parent() as SubViewport
	buffer.push_input(move, true)
	_inspect_local(local)
