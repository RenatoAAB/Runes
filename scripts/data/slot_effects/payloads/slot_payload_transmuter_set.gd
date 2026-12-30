class_name SlotPayloadTransmuterSet
extends SlotEffectPayload

## Permanently adds one element from the rune in the previous slot.

func execute(context: BattleContext, slot: GridSlot) -> void:
	if not context or not slot or not slot.rune:
		return
	var behind := SelectorSequence.new()
	behind.direction = SelectorSequence.Direction.PREVIOUS
	var cells := behind.select(EffectContext.new(slot.rune, slot, context))
	if cells.is_empty() or cells[0].is_empty():
		return
	var previous := cells[0].rune.get_elements()
	var current = slot.rune.get_base_elements()
	var candidates: Array[GameEnums.Element] = []
	for elem in previous:
		if elem not in current:
			candidates.append(elem)
	if candidates.is_empty():
		return
	var picked = candidates[randi_range(0, candidates.size() - 1)]
	slot.rune.add_permanent_element(picked)
	ModifierActivationEvents.emit_result(context, slot, "slot_transmuter", {"rune":slot.rune,"element":picked})

func get_description() -> String:
	return "Herda um elemento novo da runa anterior"
