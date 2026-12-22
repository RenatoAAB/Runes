class_name ActionReappear
extends ActionMoveRune

func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	var destination := _pick_destination(ctx, ctx.source_slot)
	var cell := ctx.source_slot
	if destination and _move_between_slots(ctx.battle.grid, cell, destination):
		ctx.battle.record_rune_moved(ctx.source_rune)
		ctx.resolved(&"rune_reappear", destination)
		cell = destination
	if ctx.source_rune.alive:
		var cost := ActionPayMarks.new()
		cost.reward = ActionActivateFree.new()
		var moved_ctx := EffectContext.new(ctx.source_rune, cell, ctx.battle)
		cost.execute(moved_ctx, ctx.battle.grid.get_neighbors(cell.grid_position))
