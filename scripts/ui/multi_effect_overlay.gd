class_name MultiEffectOverlay
extends Control

## Recipient indices feed the book and inspection queries. Only placement
## validity is drawn here. PanelResonance presents the forecast.
# Current effect indices being displayed
var _effect_indices: Array = []

# Whether this slot has a condition highlight
var _has_condition: bool = false

# Value source effect indices (dashed border)
var _value_source_indices: Array = []

# Separate destination feedback from effect/condition colors and persistent buffs.
var _drop_state: int = -1  # -1: none, 0: rejected, 1: accepted

func set_drop_state(state: int) -> void:
	if _drop_state == state:
		return
	_drop_state = state
	queue_redraw()

func get_drop_state() -> int:
	return _drop_state

func _ready() -> void:
	# Ensure we don't block mouse events
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	# Force redraw when resized
	resized.connect(_on_resized)

func _on_resized() -> void:
	queue_redraw()

## Sets the effect indices to display. Pass empty array to clear.
func set_effect_indices(indices: Array) -> void:
	_effect_indices = indices.duplicate()
	queue_redraw()

## Sets whether to show condition highlight (border/glow).
func set_condition_highlight(has_condition: bool) -> void:
	_has_condition = has_condition
	queue_redraw()

## Sets the value source effect indices for dashed border display.
func set_value_source_indices(indices: Array) -> void:
	_value_source_indices = indices.duplicate()
	queue_redraw()

## Clears all highlights.
func clear() -> void:
	_effect_indices.clear()
	_has_condition = false
	_value_source_indices.clear()
	queue_redraw()

func _draw() -> void:
	var rect_size = size
	
	# Draw inside the slot, so the PanelContainer's clipping cannot cut the border.
	if _drop_state != -1:
		var color := Color("6bd66f") if _drop_state == 1 else Color("ef6464")
		draw_rect(Rect2(Vector2(2, 2), rect_size - Vector2(4, 4)), color, false, 3.0)


## Returns the current effect indices.
func get_effect_indices() -> Array:
	return _effect_indices.duplicate()

## Returns whether any effects are being displayed.
func has_effects() -> bool:
	return not _effect_indices.is_empty()

## Returns the number of effects being displayed.
func get_effect_count() -> int:
	return _effect_indices.size()

## Returns whether any value sources are being displayed.
func has_value_sources() -> bool:
	return not _value_source_indices.is_empty()
