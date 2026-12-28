class_name SlotPayloadAccumulatorStore
extends SlotEffectPayload

## Stores permanent score bonus from the current rune.

func execute(context: BattleContext, slot: GridSlot) -> void:
	if not slot or slot.is_empty() or not slot.slot:
		return
	var equipment := slot.slot.equipment
	equipment.bonus.clear()
	if equipment.store_score(slot.rune.permanent_buffs.get("score_bonus", 0)):
		ModifierActivationEvents.emit_result(context, slot, "slot_accumulator")

func get_description() -> String:
	return "Stores permanent score bonus"
