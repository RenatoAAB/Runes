class_name SlotPayloadActivateAllConnectors
extends SlotEffectPayload

## Activates all other connector slots once (no recursion).

func execute(context: BattleContext, slot: GridSlot) -> void:
	if not context or not context.grid or not slot:
		return
	if not context.grid.slot_processor:
		return
	if context.grid.slot_processor.get_global_data("connector_chain_active", false):
		return
	var targets: Dictionary[GridSlot, RuneInstance] = {}
	for other_slot in context.grid.grid:
		if not other_slot or other_slot == slot:
			continue
		if not other_slot.slot or not other_slot.slot.data:
			continue
		if other_slot.slot.data.id != "slot_conector":
			continue
		if other_slot.is_empty():
			continue
		if other_slot.rune.can_activate():
			targets[other_slot] = other_slot.rune
	if targets.is_empty():
		return

	context.grid.slot_processor.set_global_data("connector_chain_active", true)
	# Only the recipients share the batch. A lone target inherits any outer batch.
	var grouped := targets.size() > 1
	if grouped:
		context.begin_simultaneous_batch()
	for other_slot in targets:
		var other_rune: RuneInstance = targets[other_slot]
		# Earlier effects may replace or exhaust a pending recipient.
		if other_slot.rune != other_rune or not other_rune.can_activate():
			continue
		var activations_before = other_rune.current_activations
		var should_preserve = other_slot.preserves_charges()
		other_rune.on_activate(context, other_slot)
		ModifierActivationEvents.emit_result(context, slot, "slot_conector")
		ModifierActivationEvents.emit_result(context, other_slot, "slot_conector", {"rune":other_rune})
		other_slot.on_rune_activation(context)
		if should_preserve:
			other_rune.current_activations = activations_before
		context.record_activation(other_rune, other_slot)
	if grouped:
		context.end_simultaneous_batch()
	context.grid.slot_processor.set_global_data("connector_chain_active", false)

func get_description() -> String:
	return "Activates all other connector runes"
