class_name ActionBankHeat
extends EffectAction

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	ctx.battle.next_heat_multiplier *= maxi(1, ctx.battle.consume_heat())

func get_keywords() -> Array[StringName]:
	return [Keywords.HEAT]
