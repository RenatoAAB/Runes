class_name ActionScoreFormationPermanent
extends ActionScore

## Scores the permanent points of the other runes in the source's formation.
## Their points count once: the source's own bonuses only multiply. Used by Golem.

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	var total := _total(ctx)
	if total > 0:
		ctx.battle.add_score(total, ctx.source_rune)
	else:
		ctx.source_rune.last_effect_success = false


func _total(ctx: EffectContext) -> int:
	var sum := 0
	for cell in get_value_source_slots(ctx):
		sum += int(cell.rune.permanent_buffs["score_bonus"])
	return int(sum * _get_total_score_multiplier(ctx.source_rune))


func get_value_source_slots(ctx: EffectContext) -> Array[GridSlot]:
	var sources: Array[GridSlot] = []
	if not ctx or not ctx.battle or not ctx.source_slot:
		return sources
	for cell in ctx.battle.grid.get_earth_formation(ctx.source_slot.grid_position):
		if cell != ctx.source_slot and cell.rune.permanent_buffs.get("score_bonus", 0) > 0:
			sources.append(cell)
	return sources


func get_preview_amount(ctx: EffectContext, _targets: Array[GridSlot]) -> String:
	return str(_total(ctx)) if ctx else ""
