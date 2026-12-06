class_name ModifierActivationEvents
extends RefCounted
## Observational success event. No state mutation or random selection here.
static func emit_result(context: BattleContext, slot: GridSlot, id: String, result: Dictionary = {}) -> void:
	if not context or not context.event_bus or not slot or slot.is_void():return
	if not slot.slot or not slot.slot.data or slot.slot.data.id!=id:return
	var event:=result.duplicate()
	if not event.has("rune"):event.rune=slot.rune
	context.event_bus.modifier_effect_applied.emit(slot,id,event)
