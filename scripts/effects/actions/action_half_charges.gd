class_name ActionHalfCharges
extends EffectAction

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	var pool: Array[GridSlot] = []
	for cell in ctx.battle.grid.grid:
		if not cell.is_void() and cell.rune:
			pool.append(cell)
	pool.shuffle()
	var bonus := ActionBuffActivation.new()
	bonus.value = ValueResolver.new()
	bonus.value.base = 1
	bonus.execute(ctx, pool.slice(0, ceili(pool.size() / 2.0)))

func get_keywords() -> Array[StringName]:
	return [Keywords.CHARGED]
