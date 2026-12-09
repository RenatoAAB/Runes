extends EffectAction

const MACHINE := preload("res://resources/generated_runes/rune_the_machine.tres")

func execute(ctx: EffectContext, _targets: Array[GridSlot]) -> void:
	var slot := ctx.source_slot
	if slot.rune != ctx.source_rune or not ctx.source_rune.alive:
		return
	# Kill the bound soul before destruction can return it to this slot.
	ctx.source_rune.alive = false
	ActionDestroyRune.new().execute(ctx, [slot])
	var portal := RuneInstance.new(MACHINE)
	slot.set_rune(portal)
	if ctx.battle.event_bus:
		ctx.battle.event_bus.notify_rune_created(slot, portal)
	else:
		ctx.battle.on_rune_created(slot, portal)
	ctx.battle.grid.slot_changed.emit(slot.grid_position)

func get_keywords() -> Array[StringName]:
	return [Keywords.SOUL, Keywords.DESTROY, Keywords.CREATE]
