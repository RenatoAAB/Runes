class_name SlotPayloadAccumulatorApply
extends SlotEffectPayload

## Applies the stored accumulator bonus to the current rune.

func execute(context: BattleContext, slot: GridSlot) -> void:
	if not slot or slot.is_empty() or not slot.slot:
		return
	var equipment := slot.slot.equipment
	equipment.bonus.apply(slot.rune, equipment.stored_score)
	if equipment.stored_score == 0:
		return
	ModifierActivationEvents.emit_result(context, slot, "slot_accumulator")

func get_description() -> String:
	return "Applies stored score bonus"
