class_name GridSlot
extends RefCounted

## Represents a single cell in the grid.
## Acts as a container for a SlotInstance (the slot type) and a RuneInstance (the rune).
## This is the "position" on the board, while SlotInstance defines the slot's properties.

const Contribution = preload("res://scripts/logic/rune_stat_contribution.gd")
var _state_bonus := Contribution.new()
var _obscured := false

var grid_position: Vector2i
var loose_souls := 0
var grid_manager: GridManager

## The slot type/instance at this position (never null - default slot if not set)
var slot: SlotInstance

## The rune placed in this slot (can be null)
var rune: RuneInstance = null


func _init(pos: Vector2i, slot_data: SlotData = null):
	grid_position = pos
	set_slot(SlotInstance.new(slot_data))


# --- Slot Delegation ---
# These methods delegate to SlotInstance for backwards compatibility

func get_multiplier() -> float:
	return slot.get_multiplier()


func get_trigger_count() -> int:
	return slot.get_trigger_count()


func preserves_charges() -> bool:
	return slot.preserves_charges()


func protects_fragile() -> bool:
	return slot.protects_fragile()


func is_void() -> bool:
	return slot.is_void()


func is_diagonal_to(other: GridSlot) -> bool:
	var gap := (other.grid_position - grid_position).abs()
	return gap == Vector2i.ONE


## Refractor: for the rune here, the four sides also cover the diagonals.
func widens_sides() -> bool:
	return slot and slot.data and slot.data.id == "slot_refractor"


# --- Slot Management ---

## Set a new slot type at this position
func set_slot(new_slot: SlotInstance) -> SlotInstance:
	var old_slot = slot
	if old_slot:
		old_slot.states_changed.disconnect(_apply_slot_buffs_to_rune)
		old_slot.grid_cell = null
		old_slot.equipment.release()
	slot = new_slot if new_slot else SlotInstance.new()
	slot.grid_cell = weakref(self)
	slot.states_changed.connect(_apply_slot_buffs_to_rune)
	_apply_slot_buffs_to_rune()
	return old_slot


## Upgrade the current slot
func upgrade_slot() -> bool:
	return slot.upgrade()


## Check if slot can be upgraded
func can_upgrade_slot() -> bool:
	return slot.can_upgrade()


# --- Rune Management ---

func is_empty() -> bool:
	return rune == null


func set_rune(new_rune: RuneInstance) -> void:
	if rune != new_rune:
		_release_rune()
		rune = new_rune
	_apply_slot_buffs_to_rune()


func _release_rune() -> void:
	_state_bonus.clear()
	slot.equipment.release()
	if rune and _obscured:
		rune.clear_element_override()
	_obscured = false


## Every permanent point a rune earns goes through its slot: an Accumulator keeps
## a copy for whoever stands here, and pays it from this very reading on.
func gain_permanent_score(amount: int, battle: BattleContext = null) -> void:
	rune.permanent_buffs["score_bonus"] = rune.permanent_buffs.get("score_bonus", 0) + amount
	if amount <= 0 or not slot.data or slot.data.id != "slot_accumulator":
		return
	var ledger := battle.round_ledger if battle else null
	if ledger:
		ledger.observe()
	slot.equipment.store(amount, rune)
	if ledger:
		# The slot's own share is not a new bonus given by the current effect.
		ledger.sync_restored(rune, "round", "score_bonus")
		ledger.record_modifier(rune, self, "stored_score", slot.equipment.stored_score)
	ModifierActivationEvents.emit_result(battle, self, "slot_accumulator")


func remove_rune(is_destroy: bool = false, battle: BattleContext = null) -> RuneInstance:
	var removed := rune
	_release_rune()
	rune = null
	if is_destroy and removed:
		_consume_petrified_residue_on_destroy()
		var inherit_soul := removed.alive and removed.data.rebirth_score > 0 and removed.data.keeps_soul_on_rebirth
		if removed.alive:
			removed.alive = false
			if not inherit_soul:
				loose_souls += 1
		if removed.data.rebirth_score > 0:
			var reborn := RuneInstance.new(removed.data)
			reborn.alive = inherit_soul
			reborn.permanent_buffs = removed.permanent_buffs.duplicate()
			reborn.permanent_elements = removed.permanent_elements.duplicate()
			reborn.rebirths_this_round = removed.rebirths_this_round + 1
			set_rune(reborn)
			gain_permanent_score(removed.data.rebirth_score, battle)
			if battle and battle.event_bus:
				battle.event_bus.notify_rune_created(self, reborn)
			elif battle:
				battle.on_rune_created(self, reborn)
			elif is_instance_valid(grid_manager) and grid_manager.event_bus:
				grid_manager.event_bus.notify_rune_created(self, reborn)
	return removed


func _consume_petrified_residue_on_destroy() -> void:
	if not slot:
		return
	# Support both migrated residue id and legacy plain state.
	if slot.has_specific_residue("petrified"):
		slot.clear_residue("petrified")
	if slot.has_state("petrified"):
		slot.remove_state("petrified")


func _apply_slot_buffs_to_rune() -> void:
	if not rune:
		return

	_state_bonus.apply(rune, slot.get_state_score_bonus(), slot.get_state_activation_bonus())
	if slot.has_state("obscurecido"):
		rune.set_element_override([])
		_obscured = true
	elif _obscured:
		rune.clear_element_override()
		_obscured = false


## Public method to apply slot buffs to a rune (used after rune reset)
func apply_buffs(target_rune: RuneInstance) -> void:
	if target_rune and target_rune == rune:
		_apply_slot_buffs_to_rune()


# --- State Management (delegated to SlotInstance) ---

func add_state(state_id: String, duration: int, score_bonus: int = 0, 
				activation_bonus: int = 0, multiplier_bonus: float = 0.0) -> void:
	slot.add_state(state_id, duration, score_bonus, activation_bonus, multiplier_bonus)
	

func has_state(state_id: String) -> bool:
	return slot.has_state(state_id)


func remove_state(state_id: String) -> void:
	slot.remove_state(state_id)


func process_states() -> void:
	slot.process_states()


func clear_states() -> void:
	slot.clear_states()


# --- Convenience Getters for UI ---

## Get active states for tooltip display
var active_states: Dictionary:
	get:
		return slot.active_states


## Get slot display info
func get_slot_info() -> Dictionary:
	return slot.get_display_info()


# --- Temporary Effect Helpers (for backwards compatibility) ---

func add_temp_multiplier(amount: float) -> void:
	slot.add_temp_multiplier(amount)


func add_permanent_multiplier(amount: float) -> void:
	# For permanent multiplier, we upgrade the slot or modify base
	# This is a simplification - ideally done via upgrade system
	slot.add_temp_multiplier(amount)  # TODO: Implement proper permanent system


func set_trigger_count(count: int) -> void:
	slot.temp_trigger_bonus = count - slot.data.trigger_count


func reset_temp_effects() -> void:
	slot.reset_temp_effects()


# --- Effect Execution ---

## Called when a rune activates in this slot
func on_rune_activation(context: BattleContext) -> void:
	if rune:
		slot.execute_after_rune_read(rune, context, self)


## Called before a rune activates in this slot
func on_before_rune_read(context: BattleContext) -> void:
	slot.execute_before_rune_read(context, self)


## Called at round start
func on_round_start(context: BattleContext) -> void:
	slot.execute_on_round_start(context, self)


## Called at round end
func on_round_end(context: BattleContext) -> void:
	slot.execute_on_round_end(context, self)
