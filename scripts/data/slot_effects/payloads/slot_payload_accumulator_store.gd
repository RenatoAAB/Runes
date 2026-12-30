class_name SlotPayloadAccumulatorStore
extends SlotEffectPayload

## Ends the payment of the stored points when the reading finishes.
## The points themselves were kept as the rune earned them (GridSlot.gain_permanent_score).

func execute(_context: BattleContext, slot: GridSlot) -> void:
	if slot and slot.slot:
		slot.slot.equipment.release()

func get_description() -> String:
	return "Encerra o pagamento dos pontos guardados"
