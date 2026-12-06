class_name SlotEffect
extends Resource

## Modular slot effect composed of: Trigger (WHEN), optional Condition (IF), and Payload (WHAT).

const SlotEffectCondition = preload("res://scripts/data/slot_effects/slot_effect_condition.gd")
const SlotEffectPayload = preload("res://scripts/data/slot_effects/slot_effect_payload.gd")

enum SlotEffectTrigger {
	ROUND_START,
	BEFORE_RUNE_READ,
	AFTER_RUNE_READ,
	ROUND_END,
	PASSIVE
}

@export var trigger: SlotEffectTrigger = SlotEffectTrigger.AFTER_RUNE_READ
@export var condition: SlotEffectCondition
@export var payload: SlotEffectPayload

func execute(context: BattleContext, source_slot: GridSlot) -> void:
	if not payload:
		push_warning("SlotEffect missing payload.")
		return
	if condition and not condition.evaluate(context, source_slot):
		return
	var ledger := context.round_ledger if context and source_slot and source_slot.slot and source_slot.slot.data else null
	var rune := source_slot.rune if source_slot else null
	var elements: Array = rune.get_elements().duplicate() if rune else []
	var stored: int = source_slot.slot.get_meta("accumulator_score_bonus", 0) if source_slot and source_slot.slot else 0
	if ledger: ledger.begin_slot_effect(source_slot)
	payload.execute(context, source_slot)
	if ledger:
		# These payloads undo implementation scaffolding, not a gameplay debuff.
		if payload is SlotPayloadRestoreMultiplier or payload is SlotPayloadStabilizerEnd:
			ledger.sync_restored(rune, "round", "score_multiplier")
		elif payload is SlotPayloadAccumulatorStore:
			ledger.sync_restored(rune, "round", "score_bonus")
			var saved: int = source_slot.slot.get_meta("accumulator_score_bonus", 0)
			if saved > stored: ledger.record_modifier(rune, source_slot, "stored_score", saved)
		if rune and payload is SlotPayloadTransmuterSet:
			for element in rune.get_elements():
				if element not in elements:
					ledger.record_modifier(rune, source_slot, "element", element)
		ledger.end_effect()

func get_description() -> String:
	if payload and payload.has_method("get_description"):
		return payload.get_description()
	return ""

func get_keywords() -> Array[StringName]:
	var keywords: Array[StringName] = []
	if condition and condition.has_method("get_keywords"):
		for kw in condition.get_keywords():
			if kw not in keywords:
				keywords.append(kw)
	if payload and payload.has_method("get_keywords"):
		for kw in payload.get_keywords():
			if kw not in keywords:
				keywords.append(kw)
	return keywords
