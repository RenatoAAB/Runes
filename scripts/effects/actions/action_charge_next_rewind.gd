class_name ActionChargeNextRewind
extends EffectAction

## The next reader rewind gives +1 charge to every rune it passes. Used by Nuvem.
## Each cloud waits on its own, so two of them add up on the same rewind.

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	ctx.battle.pending_rewind_charges.append(Cloud.new(ctx.source_rune, ctx.source_slot))
	ctx.resolved(&"charge_reserved")


func get_keywords() -> Array[StringName]:
	return [Keywords.MOVE, Keywords.CHARGED]


class Cloud:
	var rune: RuneInstance
	var slot: GridSlot

	func _init(p_rune: RuneInstance, p_slot: GridSlot) -> void:
		rune = p_rune
		slot = p_slot

	func pour(battle: BattleContext, cells: Array[GridSlot]) -> void:
		var gift := ActionBuffActivation.new()
		gift.value = ValueResolver.new()
		gift.value.base = 1
		var ctx := EffectContext.new(rune, slot, battle)
		if battle.round_ledger:
			battle.round_ledger.begin_effect(rune)
		gift.begin_modifier_observation()
		gift.execute(ctx, cells)
		gift.end_modifier_observation(ctx)
		if battle.round_ledger:
			battle.round_ledger.end_effect()
