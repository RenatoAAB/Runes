class_name ActionFreeActivation
extends EffectAction

## Marks target runes so their next activation does not consume a charge.
## Used by Tempo: "A próxima ativação da runa inferior não gasta ativação"


func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	EffectLogger.log_action(ctx, self, targets)
	if not ctx:
		return

	for slot in targets:
		if slot.is_empty():
			continue
		if not slot.rune.next_activation_free:
			slot.rune.next_activation_free = true
			ctx.resolved(&"charge_reserved", slot)


func get_empty_preview_text() -> String:
	return "Nenhuma runa ao alcance"


func accepts_preview_target(slot: GridSlot) -> bool:
	return slot and not slot.is_empty()


func get_description() -> String:
	return "Next activation doesn't spend a charge"


func get_keywords() -> Array[StringName]:
	return [Keywords.BUFF, Keywords.CHARGED]
