class_name ActionBankHeat
extends EffectAction

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	var stored := ctx.battle.consume_heat()
	ctx.battle.next_heat_multiplier *= maxi(1, stored)
	if stored > 0:
		ctx.battle.heat_stored.emit()

func get_keywords() -> Array[StringName]:
	return [Keywords.HEAT]
