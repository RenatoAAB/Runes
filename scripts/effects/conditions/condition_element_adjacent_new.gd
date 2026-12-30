class_name ConditionElementAdjacentNew
extends NewEffectCondition

## True if at least [min_count] adjacent slots have a rune with required element(s).

@export var required_elements: Array[GameEnums.Element] = []
@export var min_count: int = 1
@export var include_diagonals: bool = false


func evaluate(ctx: EffectContext) -> bool:
	if not ctx or not ctx.source_slot or not ctx.battle or not ctx.battle.grid:
		return false

	var neighbors = ctx.battle.grid.get_sides(ctx.source_slot, include_diagonals)
	var count := 0
	for slot in neighbors:
		if slot.is_empty():
			continue
		for elem in slot.rune.get_elements():
			if elem in required_elements:
				count += 1
				break
	var result := count >= min_count
	EffectLogger.log_condition(ctx, self, result)
	return result


func get_highlight_slots(ctx: EffectContext) -> Array[GridSlot]:
	if not ctx or not ctx.source_slot or not ctx.battle or not ctx.battle.grid:
		return []
	var neighbors = ctx.battle.grid.get_sides(ctx.source_slot, include_diagonals)
	var result: Array[GridSlot] = []
	for slot in neighbors:
		if slot.is_empty():
			continue
		for elem in slot.rune.get_elements():
			if elem in required_elements:
				result.append(slot)
				break
	return result


func get_description() -> String:
	var icons := ElementIcons.join(required_elements, 9, " ou ")
	var neighbors := "%d+ vizinhas" % min_count if min_count > 1 else "uma vizinha"
	var diagonals := " (inclui diagonais)" if include_diagonals else ""
	return "houver %s %s%s" % [neighbors, icons, diagonals]


func get_keywords() -> Array[StringName]:
	return [Keywords.ADJACENT, Keywords.ELEMENT_SYNC]


func reads_sides() -> bool:
	return not include_diagonals
