class_name ActionRecreateShuffled
extends EffectAction

## Destroys the runes on the source's sides and recreates them, fully charged,
## in the same slots in a random order. Used by Caos.

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	var cells: Array[GridSlot] = []
	var runes: Array[RuneInstance] = []
	for cell in ctx.battle.grid.get_sides(ctx.source_slot):
		if cell.rune:
			cells.append(cell)
	if cells.is_empty():
		ctx.source_rune.last_effect_success = false
		ctx.resolved(&"target_missing")
		return
	var recreated: Array[RuneInstance] = []
	for cell in cells:
		var original := cell.rune
		ctx.note_side(cell)
		ActionDestroyRune.new().execute(ctx, [cell])
		if cell.rune:
			# A Fênix has already come back on its own: it only changes place.
			runes.append(cell.remove_rune())
			continue
		var copy := RuneInstance.new(original.data)
		copy.permanent_buffs = original.permanent_buffs.duplicate()
		copy.permanent_elements = original.permanent_elements.duplicate()
		copy.history_by_level = original.history_by_level.duplicate(true)
		runes.append(copy)
		recreated.append(copy)
	runes.shuffle()
	for i in cells.size():
		cells[i].set_rune(runes[i])
		ctx.resolved(&"rune_duplicate", cells[i])
		ctx.battle.grid.slot_changed.emit(cells[i].grid_position)
	# Announce only once the board is whole, so the order never changes who grows.
	for cell in cells:
		if cell.rune not in recreated:
			continue
		if ctx.battle.event_bus:
			ctx.battle.event_bus.notify_rune_created(cell, cell.rune)
		else:
			ctx.battle.on_rune_created(cell, cell.rune)


func get_value_source_slots(ctx: EffectContext) -> Array[GridSlot]:
	if not ctx or not ctx.battle or not ctx.source_slot:
		return []
	return ctx.battle.grid.get_sides(ctx.source_slot).filter(func(cell: GridSlot) -> bool: return cell.rune != null)


func get_keywords() -> Array[StringName]:
	return [Keywords.DESTROY, Keywords.CREATE]
