class_name ActionConsumeResidue
extends EffectAction

## Consumes a specific residue from target slots.
## Sets source_rune.last_effect_success to indicate if any residue was consumed.
## Used by Spirit runes: Ordem, Caos, Entropia, Mudança, Golem, Empatia, Djinn.

@export var residue_id: String = "mana_residue"
@export var max_consume: int = -1  ## -1 = consume all matching, >0 = limit

## Optional: score per consumed residue
@export var score_per_consumed: ValueResolver
@export var is_permanent: bool = false  ## If true, score is added as permanent buff to source rune
@export var heat_per_consumed: int = 0


func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
	EffectLogger.log_action(ctx, self, targets)
	if not ctx or residue_id.is_empty():
		return

	var consumed_count = 0
	for slot in targets:
		if max_consume > 0 and consumed_count >= max_consume:
			break
		if not slot or slot.is_void():
			continue
		if slot.slot and slot.slot.has_specific_residue(residue_id):
			var physical_key := slot.slot.residue_key(residue_id)
			var removed = slot.slot.clear_residue(physical_key)
			if not removed:
				continue
			ctx.resolved(&"mark_paid", ctx.source_slot, slot)
			if ctx.battle and ctx.battle.round_ledger:
				ctx.battle.round_ledger.observe()
				ctx.battle.round_ledger.record_rune_consumption(residue_id, ctx.source_rune)
			if _should_restore_condenser_mana_residue(slot, residue_id):
				slot.slot.apply_residue(physical_key)
				ctx.resolved(&"mark_restore", slot)
				ModifierActivationEvents.emit_result(ctx.battle, slot, "slot_condenser", {"residue":residue_id})
				if ctx.battle and ctx.battle.round_ledger:
					ctx.battle.round_ledger.restored_residue(slot, residue_id, ctx.source_rune)
				if residue_id == "mana_anomaly" and ctx.battle:
					ctx.battle.record_residue_created("mana_anomaly")
			consumed_count += 1
			if ctx.battle and ctx.battle.grid:
				ctx.battle.grid.slot_changed.emit(slot.grid_position)

	if ctx.source_rune:
		ctx.source_rune.last_effect_success = consumed_count > 0

	if heat_per_consumed > 0 and consumed_count > 0 and ctx.battle:
		ctx.battle.heat += heat_per_consumed * consumed_count

	# Optional: score per consumed
	if score_per_consumed and consumed_count > 0 and ctx.battle:
		var base_amount = score_per_consumed.resolve_int(ctx, targets)
		var total = base_amount * consumed_count
		if is_permanent and ctx.source_rune:
			var current = ctx.source_rune.permanent_buffs.get("score_bonus", 0)
			ctx.source_rune.permanent_buffs["score_bonus"] = current + total
			if total != 0:
				ctx.resolved(&"score_permanent")
			EffectLogger.log_score(ctx, total, ctx.source_rune.data.id if ctx.source_rune.data else "?")
			if ctx.source_slot:
				EventBus.notify_buff_received(ctx.source_slot, ctx.source_rune)
		else:
			ctx.battle.add_score(total, ctx.source_rune)


func accepts_preview_target(slot: GridSlot) -> bool:
	return slot.slot != null and slot.slot.has_specific_residue(residue_id)


func applies_to_cell() -> bool:
	return true


func get_description() -> String:
	var res_name = _format_residue_name(residue_id, false)
	var desc = "Consume %s from targets" % res_name
	if max_consume > 0:
		desc = "Consume up to %d %s" % [max_consume, res_name]
	if score_per_consumed:
		var perm_str = " permanent" if is_permanent else ""
		desc += ", %s%s score per consumed" % [score_per_consumed.get_description(), perm_str]
	if heat_per_consumed > 0:
		desc += ", %d heat per consumed" % heat_per_consumed
	return desc


func get_keywords() -> Array[StringName]:
	var keys: Array[StringName] = [Keywords.ABSORB]
	if heat_per_consumed > 0:
		keys.append(Keywords.HEAT)
	return keys


func _should_restore_condenser_mana_residue(slot: GridSlot, target_residue_id: String) -> bool:
	if not slot or not slot.slot or not slot.slot.data:
		return false
	if slot.slot.data.id != "slot_condenser":
		return false
	return target_residue_id == "mana_residue" or target_residue_id == "mana_anomaly"
