class_name ActionSilenceRune
extends EffectAction

## The target rune does not activate again this round. Used by Estagnação.

func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	for cell in targets:
		if cell.rune and not cell.rune.is_disabled:
			cell.rune.is_disabled = true
			ctx.resolved(&"disabled", cell)
			ctx.battle.grid.slot_changed.emit(cell.grid_position)


func accepts_preview_target(slot: GridSlot) -> bool:
	return not slot.is_empty()


func get_keywords() -> Array[StringName]:
	return [Keywords.DEBUFF]
