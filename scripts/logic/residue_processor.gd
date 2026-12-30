class_name ResidueProcessor
extends RefCounted

## Centralized processing for rune residues (slot states).
## Handles both legacy states (descompassado, etc.) and new residue system
## (mana_residue, mana_anomaly, petrified, faminto).

const ANOMALY_COST := 1

## Result of processing a reader visit on a slot
class ReaderVisitResult:
	var mana_delta: int = 0
	var should_destroy_rune: bool = false
	var residues_consumed: Array[String] = []

func should_skip_read(slot: GridSlot) -> bool:
	# Descompassado: skip first read each round
	if slot.has_state("descompassado") and not slot.slot.skipped_first_read_this_round:
		slot.slot.skipped_first_read_this_round = true
		return true
	# Desestabilizado: 50% chance to do nothing when read
	if slot.has_state("desestabilizado") and randf() < 0.5:
		return true
	return false


func before_activation(slot: GridSlot, rune: RuneInstance) -> Dictionary:
	var snapshot := {}
	# Descarregado: only one activation per round
	if slot.has_state("descarregado"):
		rune.set_max_activations_override(1)
	# Vitrificado: snapshot buffs to restore after activation
	if slot.has_state("vitrificado"):
		snapshot["permanent_buffs"] = rune.permanent_buffs.duplicate(true)
		snapshot["stat_modifiers"] = rune.stat_modifiers.duplicate(true)
		snapshot["temporary_buffs"] = rune.temporary_buffs.duplicate(true)
	return snapshot


func on_activation(slot: GridSlot, rune: RuneInstance) -> void:
	# Gosmento: permanent score penalty per activation
	if slot.has_state("gosmento"):
		var current_penalty = rune.permanent_buffs.get("score_bonus", 0)
		rune.permanent_buffs["score_bonus"] = current_penalty - 5


func after_activation(slot: GridSlot, rune: RuneInstance, snapshot: Dictionary) -> void:
	# Vitrificado: restore buffs after activation
	if slot.has_state("vitrificado") and not snapshot.is_empty():
		if snapshot.has("permanent_buffs"):
			rune.permanent_buffs = snapshot["permanent_buffs"]
		if snapshot.has("stat_modifiers"):
			rune.stat_modifiers = snapshot["stat_modifiers"]
		if snapshot.has("temporary_buffs"):
			rune.temporary_buffs = snapshot["temporary_buffs"]
	# Descarregado: clear override after activation
	if slot.has_state("descarregado"):
		rune.clear_max_activations_override()


## Process the reader visiting a slot (runs for ALL slots, including empty).
## Returns a ReaderVisitResult describing what happened.
func on_reader_visit(slot: GridSlot, context: BattleContext) -> ReaderVisitResult:
	var result = ReaderVisitResult.new()
	if not slot or not slot.slot:
		return result
	if context.round_ledger:
		# Explicit environmental scope also masks an enclosing rune effect.
		context.round_ledger.begin_effect(null)

	var slot_id = slot.slot.data.id if slot.slot and slot.slot.data else ""
	var is_condenser = slot_id == "slot_condenser"
	var is_purifier_with_rune = slot_id == "slot_purifier" and not slot.is_empty()
	
	# One pickup and one credit for the entire physical stack.
	var mana := slot.slot.mana_residue_count()
	if mana > 0:
		slot.slot.clear_residue("mana_residue")
		if context.round_ledger:
			context.round_ledger.observe()
		result.mana_delta += mana
		result.residues_consumed.append("mana_residue")
		context.collect_mana(mana, slot)
		if is_condenser:
			slot.slot.apply_residue("mana_residue")
			context.effect_resolved.emit(&"mark_restore", slot, slot)
			ModifierActivationEvents.emit_result(context, slot, "slot_condenser", {"residue":"mana_residue"})
			if context.round_ledger: context.round_ledger.restored_residue(slot, "mana_residue")
	
	# Mana Anomaly: reader picks it up. Purifier converts it into a score bonus.
	if slot.slot.has_specific_residue("mana_anomaly"):
		slot.slot.clear_residue("mana_anomaly")
		if context.round_ledger:
			context.round_ledger.observe()
		result.residues_consumed.append("mana_anomaly")
		if slot.slot.under_anomaly_aura():
			result.mana_delta += 1
			context.collect_mana(1, slot)
			context.effect_resolved.emit(&"anomaly_aura", slot, slot)
		elif is_purifier_with_rune:
			context.effect_resolved.emit(&"anomaly_purified", slot, slot)
		elif context.remove_money(ANOMALY_COST, null, &"mana_anomaly"):
			result.mana_delta -= ANOMALY_COST
			context.effect_resolved.emit(&"mana_debit", slot, slot)
		else:
			context.effect_resolved.emit(&"anomaly_unpaid", slot, slot)
		if is_condenser:
			slot.slot.apply_residue("mana_anomaly")
			context.effect_resolved.emit(&"mark_restore", slot, slot)
			ModifierActivationEvents.emit_result(context, slot, "slot_condenser", {"residue":"mana_anomaly"})
			if context.round_ledger: context.round_ledger.restored_residue(slot, "mana_anomaly")
			if context:
				context.record_residue_created("mana_anomaly")
	
	# Se o slot tem a flag anomalous (independente de qual modificador está combinado), produz anomalia de mana
	if slot.slot.has_anomalous_flag() or slot.slot.has_modifier("anomalous"):
		slot.slot.apply_residue("mana_anomaly")
		if context:
			context.record_residue_created("mana_anomaly")
	
	if context.round_ledger:
		context.round_ledger.end_effect()
	return result


func handle_round_end_for_slot(slot: GridSlot, grid_manager: GridManager) -> void:
	# Faminto: destroy rune at end of round
	if slot.has_state("faminto") and slot.rune:
		slot.remove_rune(true)
		if grid_manager:
			grid_manager.slot_changed.emit(slot.grid_position)
	# Also check residue-based faminto
	if slot.slot and slot.slot.has_specific_residue("faminto") and slot.rune:
		slot.remove_rune(true)
		if grid_manager:
			grid_manager.slot_changed.emit(slot.grid_position)
