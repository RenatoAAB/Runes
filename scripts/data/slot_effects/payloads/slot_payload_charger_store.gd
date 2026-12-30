class_name SlotPayloadChargerStore
extends SlotEffectPayload

## Keeps the charges left on this slot's rune when the round ends.

func execute(context: BattleContext, slot: GridSlot) -> void:
	var equipment := slot.slot.equipment
	var rune := slot.rune
	if not rune:
		# Charges already handed over left with the rune; untouched ones wait.
		if equipment.charges_delivered:
			equipment.stored_charges = 0
		return
	var left := 0
	if not rune.data.free_reads and not rune.data.anomaly_aura:
		left = maxi(0, rune.get_max_activations() - rune.current_activations)
	equipment.stored_charges = left
	if left > 0:
		if context and context.round_ledger:
			context.round_ledger.record_modifier(rune, slot, "stored_charges", left)
		ModifierActivationEvents.emit_result(context, slot, "slot_charger")

func get_description() -> String:
	return "Guarda as cargas que sobraram"
