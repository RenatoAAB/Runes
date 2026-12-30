class_name SlotPayloadCharger
extends SlotEffectPayload

## Hands back at round start the charges its rune left over in the last round.
## They stay stored until the round completes, so a cancelled reading loses nothing.

func execute(context: BattleContext, slot: GridSlot) -> void:
	var equipment := slot.slot.equipment
	equipment.charges_delivered = false
	if slot.is_empty() or equipment.stored_charges <= 0:
		return
	var bonus := slot.rune.stat_modifiers
	bonus["activation_bonus"] = bonus.get("activation_bonus", 0) + equipment.stored_charges
	equipment.charges_delivered = true
	ModifierActivationEvents.emit_result(context, slot, "slot_charger")

func get_description() -> String:
	return "Devolve as cargas guardadas"
