extends EffectAction

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	var grid := ctx.battle.grid
	var position := ctx.source_slot.grid_position
	var model := grid.get_slot(position + Vector2i.UP)
	var destination := grid.get_slot(position + Vector2i.DOWN)
	if not model or model.is_void() or model.is_empty():
		return
	if not destination or destination.is_void() or not destination.is_empty():
		return
	for cell in grid.get_sides(ctx.source_slot):
		if not cell.is_void() and cell.loose_souls > 0:
			cell.loose_souls -= 1
			ctx.note_side(cell)
			ctx.resolved(&"transform_copy", destination, cell)
			var model_context := EffectContext.new(model.rune, model, ctx.battle)
			ActionDuplicateSelf.new().execute(model_context, [destination])
			grid.slot_changed.emit(cell.grid_position)
			return

func get_keywords() -> Array[StringName]:
	return [Keywords.SOUL, Keywords.CREATE]
