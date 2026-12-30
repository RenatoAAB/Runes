class_name EffectContext
extends RefCounted

## Unified context object passed through the entire effect pipeline.
## Replaces the loose (source_rune, context, source_slot) parameter pattern.

var source_rune: RuneInstance
var source_slot: GridSlot
var battle: BattleContext
var effect_index: int = 0
var can_evaluate: bool = true
var previewing_read := false
## Path position whose effects are being repeated, so an echo of an echo keeps
## walking back instead of repeating itself.
var copy_index := -1
## A diagonal cell paid a cost or offered a soul through a Refractor.
var used_wide_side := false

## One contribution per GameEffect execution, including conditions inside actions.
## A stack preserves the parent scope when copied effects reuse this context.
var _condition_recorded_stack: Array[bool] = []


## Origin and target are the cells that actually took part, including the
## result of random choices. Previews never publish transient board feedback.
func resolved(kind: StringName, target: GridSlot = null, origin: GridSlot = null) -> void:
	if battle and not previewing_read:
		var start := origin if origin else source_slot
		battle.effect_resolved.emit(kind, start, target if target else start)


func note_side(cell: GridSlot) -> void:
	if cell and source_slot.widens_sides() and source_slot.is_diagonal_to(cell):
		used_wide_side = true


func begin_effect_execution() -> void:
	_condition_recorded_stack.append(false)


func end_effect_execution() -> void:
	_condition_recorded_stack.pop_back()


func record_successful_condition() -> void:
	if not battle:
		return
	if not _condition_recorded_stack.is_empty():
		var index := _condition_recorded_stack.size() - 1
		if _condition_recorded_stack[index]:
			return
		_condition_recorded_stack[index] = true
	battle.record_successful_condition()


func _init(p_source_rune: RuneInstance = null, p_source_slot: GridSlot = null, p_battle: BattleContext = null) -> void:
	source_rune = p_source_rune
	source_slot = p_source_slot
	battle = p_battle
