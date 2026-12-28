class_name SlotModifierManager
extends RefCounted

## Manages the application of modifiers to slots.
## Handles stacking, compatibility checks, and effect application.

signal modifier_applied(slot: GridSlot, modifier: SlotModifierData)
signal modifier_removed(slot: GridSlot, modifier_id: String)
signal application_failed(slot: GridSlot, modifier: SlotModifierData, reason: String)


## Apply a modifier to a slot
func apply_modifier(slot: GridSlot, modifier: SlotModifierData) -> bool:
	if not slot or not modifier:
		application_failed.emit(slot, modifier, "Invalid slot or modifier")
		return false
	
	var slot_instance = slot.slot
	
	# Check compatibility
	if not modifier.can_apply_to_slot(slot_instance):
		application_failed.emit(slot, modifier, "Modifier incompatible with slot")
		return false
	
	if not slot_instance.apply_modifier(modifier):
		application_failed.emit(slot, modifier, "Modifier application failed")
		return false
	
	modifier_applied.emit(slot, modifier)
	return true


## Check if a slot has a specific modifier
func has_modifier(slot_instance: SlotInstance, modifier_id: String) -> bool:
	return slot_instance.has_modifier(modifier_id)


func get_modifier_stack_count(slot_instance: SlotInstance, modifier_id: String) -> int:
	return slot_instance.get_modifier_stack_count(modifier_id)


## Get all modifiers applied to a slot
func get_applied_modifiers(slot_instance: SlotInstance) -> Dictionary:
	return slot_instance.get_meta("applied_modifiers", {})


## Remove a modifier from a slot (if removable)
func remove_modifier(slot: GridSlot, modifier_id: String, _remove_all_stacks: bool = false) -> bool:
	# Legacy permanent stacks have no inverse. Never report a partial removal.
	if not slot or slot.slot.slot_modifier_id != modifier_id or not slot.slot.unequip_modifier():
		return false
	modifier_removed.emit(slot, modifier_id)
	return true


## Calculate the total modifier bonus for display
func get_modifier_summary(slot_instance: SlotInstance) -> Dictionary:
	var summary = {
		"multiplier_bonus": slot_instance.get_meta("permanent_multiplier_bonus", 0.0),
		"trigger_bonus": slot_instance.get_meta("permanent_trigger_bonus", 0),
		"money_bonus": slot_instance.get_meta("bonus_money_on_activation", 0),
		"preserves_charges": slot_instance.get_meta("permanent_preserves_charges", false),
		"protects_fragile": slot_instance.get_meta("permanent_protects_fragile", false),
		"applied_modifiers": get_applied_modifiers(slot_instance)
	}
	return summary
