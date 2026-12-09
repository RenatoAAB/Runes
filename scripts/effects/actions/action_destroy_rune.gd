class_name ActionDestroyRune
extends EffectAction

## Destroys runes in target slots.
## When max_targets > 0, a random subset of that size is picked from targets.

@export var max_targets: int = 0  ## 0 = destroy all targets, >0 = random pick N
@export var double_heat_on_destroy := false


func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	EffectLogger.log_action(ctx, self, targets)
	if not ctx or not ctx.battle:
		return

	var actual_targets := targets
	if max_targets > 0 and actual_targets.size() > max_targets:
		var shuffled := actual_targets.duplicate()
		shuffled.shuffle()
		actual_targets = shuffled.slice(0, max_targets)

	for slot in actual_targets:
		if slot.is_empty():
			continue
		var rune = slot.rune
		if ctx.battle.event_bus:
			ctx.battle.event_bus.notify_rune_destroyed(slot, rune)
		else:
			ctx.battle.on_rune_destroyed(slot, rune)
		var removed := slot.remove_rune(true, ctx.battle)
		if double_heat_on_destroy and removed == rune:
			ctx.battle.heat *= 2
		ctx.battle.grid.slot_changed.emit(slot.grid_position)


func accepts_preview_target(slot: GridSlot) -> bool:
	return not slot.is_empty()


func has_random_preview_targets(count: int) -> bool:
	return max_targets > 0 and count > max_targets


func get_description() -> String:
	return "Destrói as runas selecionadas" if max_targets <= 0 else "Destrói até %d ao acaso" % max_targets

func get_preview_description(_ctx: EffectContext, selector: EffectSelector, _effect_index: int) -> String:
	return "A própria runa se desfaz" if selector is SelectorSelf else get_description()


func get_keywords() -> Array[StringName]:
	if double_heat_on_destroy:
		return [Keywords.DESTROY, Keywords.HEAT]
	return [Keywords.DESTROY]
