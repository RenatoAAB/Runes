class_name GridHighlighter
extends Node

## Manages the visual highlighting of the grid based on Rune effects.
## Supports multiple effects affecting the same slot with split visualization.
## 3-pass system: Condition (green) → Target (effect color) → Value Source (dashed border).

@export var grid_manager: GridManager

# We need a context to run the queries.
var _preview_context: BattleContext

# Tracks which effect indices affect each slot position
# Dictionary[Vector2i, Array[int]]
var _slot_effect_indices: Dictionary = {}

# A condition can share a contributor with another effect.
var _slot_condition_indices: Dictionary = {}
var _focus_index := -1

# Tracks value source slots per effect index
# Dictionary[Vector2i, Array[int]]
var _slot_value_source_indices: Dictionary = {}

# Directional movement preview links.
# Array[Dictionary] with keys: source(Vector2i), destination(Vector2i), effect_index(int)
var _movement_links: Array[Dictionary] = []

func _ready() -> void:
	if grid_manager:
		_preview_context = BattleContext.new(grid_manager)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		# The drag source may already have been freed by a successful transfer.
		# Clear once centrally; SlotUI restores hover after replacements settle.
		clear_highlights()


func set_grid_manager(new_grid_manager: GridManager) -> void:
	if new_grid_manager == grid_manager:
		return
	grid_manager = new_grid_manager
	if grid_manager:
		_preview_context = BattleContext.new(grid_manager)
	else:
		_preview_context = null
	clear_highlights()

## Main entry point: highlights all effects of a rune from a given slot.
func highlight_rune_effects(rune: RuneInstance, origin_slot: GridSlot) -> void:
	clear_highlights()
	
	if not rune or not origin_slot:
		return
	
	for i in range(rune.data.effects.size()):
		var effect = rune.data.effects[i]
		if effect:
			_highlight_game_effect(effect, rune, origin_slot, i)
	
	# Emit all signals
	_emit_highlights()


## Highlights a new GameEffect using 3-pass system.
func _highlight_game_effect(effect: GameEffect, rune: RuneInstance, origin_slot: GridSlot, index: int) -> void:
	var ctx = EffectContext.new(rune, origin_slot, _preview_context)
	ctx.effect_index = index
	
	var highlights = effect.get_all_highlights(ctx)
	
	# Pass 1: Condition slots (always shown for feedback)
	for slot in highlights["condition"]:
		_add_index(_slot_condition_indices, slot.grid_position, index)
	
	# Evaluate condition for gating target/value_source
	if effect.get_preview_condition(ctx) != GameEffect.PreviewCondition.UNMET:
		# Pass 2: Target slots
		for slot in highlights["target"]:
			if effect.action and not effect.action.accepts_preview_target(slot):
				continue
			_add_index(_slot_effect_indices, slot.grid_position, index)
		
		# Pass 3: Value Source slots
		for slot in highlights["value_source"]:
			_add_index(_slot_value_source_indices, slot.grid_position, index)

		# Pass 4: Directional movement links (origin -> destination)
		if effect.action and effect.action.has_method("get_preview_links"):
			var links: Array = effect.action.get_preview_links(ctx, highlights["target"])
			for link in links:
				var source_pos = link.get("source")
				var destination_pos = link.get("destination")
				if not (source_pos is Vector2i) or not (destination_pos is Vector2i):
					continue

				# Ensure both endpoints are highlighted.
				_add_index(_slot_effect_indices, source_pos, index)
				_add_index(_slot_effect_indices, destination_pos, index)

				_movement_links.append({
					"source": source_pos,
					"destination": destination_pos,
					"effect_index": index,
				})


func _add_index(by_position: Dictionary, pos: Vector2i, effect_index: int) -> void:
	if not by_position.has(pos):
		by_position[pos] = []
	if not by_position[pos].has(effect_index):
		by_position[pos].append(effect_index)


## Paging changes only the visible part of the current planning preview.
func set_effect_focus(index: int) -> void:
	if _focus_index != index:
		_focus_index = index
		_emit_highlights()


## Emits all highlight signals after collecting data.
func _emit_highlights() -> void:
	# Emit condition highlights
	for pos in _slot_condition_indices:
		request_condition_highlight.emit(pos, has_condition_at_position(pos))
	
	# Emit effect highlights with all indices
	for pos in _slot_effect_indices:
		request_multi_effect_highlight.emit(pos, get_effects_at_position(pos))
	
	# Emit value source highlights
	for pos in _slot_value_source_indices:
		request_value_source_highlight.emit(pos, get_value_sources_at_position(pos))

	# Emit directional movement links
	if _focus_index < 0:
		request_movement_links.emit(_movement_links)
	else:
		var visible_links: Array[Dictionary] = []
		for link in _movement_links:
			if link.effect_index == _focus_index:
				visible_links.append(link)
		request_movement_links.emit(visible_links)

## Clears all highlights from the grid.
func clear_highlights() -> void:
	_slot_effect_indices.clear()
	_slot_condition_indices.clear()
	_focus_index = -1
	_slot_value_source_indices.clear()
	_movement_links.clear()
	
	for y in range(GridManager.GRID_SIZE):
		for x in range(GridManager.GRID_SIZE):
			var pos = Vector2i(x, y)
			request_multi_effect_highlight.emit(pos, [])
			request_condition_highlight.emit(pos, false)
			request_value_source_highlight.emit(pos, [])

	request_movement_links.emit([])

## Returns the effect indices affecting a specific position.
## Useful for UI queries.
func get_effects_at_position(pos: Vector2i) -> Array:
	return _visible_indices(_slot_effect_indices.get(pos, []))

## Returns whether a position has a condition highlight.
func has_condition_at_position(pos: Vector2i) -> bool:
	return not _visible_indices(_slot_condition_indices.get(pos, [])).is_empty()

## Returns the value source effect indices at a specific position.
func get_value_sources_at_position(pos: Vector2i) -> Array:
	return _visible_indices(_slot_value_source_indices.get(pos, []))


func _visible_indices(indices: Array) -> Array:
	if _focus_index < 0:
		return indices
	return [_focus_index] if _focus_index in indices else []

# Signals for UI updates
signal request_multi_effect_highlight(coord: Vector2i, effect_indices: Array)
signal request_condition_highlight(coord: Vector2i, has_condition: bool)
signal request_value_source_highlight(coord: Vector2i, effect_indices: Array)
signal request_movement_links(links: Array)

# Legacy signal for backwards compatibility (deprecated)
signal request_highlight(coord: Vector2i, color: Color)
