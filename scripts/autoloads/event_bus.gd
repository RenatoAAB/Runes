## Central event bus for the game.
## All gameplay events flow through here for processing AND recording.
## Also manages effect triggers for non-ON_READ effects.
## This is an Autoload - add to Project Settings > Autoload as "EventBus".
extends Node

# =============================================================================
# SIGNALS - UI and other systems subscribe to these
# =============================================================================

## Emitted for every event (for debugging/logging)
signal event_emitted(event: GameEvent)

## Emitted when a slot is read during battle
signal slot_read(event: SlotReadEvent)

## Emitted when a panel completes processing
signal panel_completed(event: PanelCompleteEvent)

## Emitted when a planning action occurs
signal planning_action(event: PlanningEvent)

## Emitted when a relic is processed post-panel
signal relic_activated(event: RelicActivatedEvent)

## Emitted when an economy transaction occurs
signal economy_transaction(event: EconomyEvent)

## Emitted when the battle sequence starts
signal battle_started(panel_count: int)

## Emitted when the battle sequence ends
signal battle_ended(total_score: int, target_score: int, victory: bool)

## Emitted when a new run begins (seed from ShopManager, starting level)
signal run_started(run_seed: int, level: int)

## Emitted when a run ends (loss today; win when a victory condition exists)
signal run_ended(victory: bool, final_level: int)

## Emitted when the player acquires any item (shop, reward, free pick, starting items)
signal item_acquired(item_type: StringName, item_id: StringName)

# --- Trigger Signals (for non-ON_READ effects) ---

## Emitted when a rune is destroyed
signal rune_destroyed(slot: GridSlot, rune: RuneInstance)

## Emitted when a rune is created during battle
signal rune_created(slot: GridSlot, rune: RuneInstance)

## Emitted only when a modifier actually applies its benefit.
signal modifier_effect_applied(slot: GridSlot, modifier_id: String, result: Dictionary)

## Emitted when a rune is activated (after all its effects execute)
signal rune_activated(slot: GridSlot, rune: RuneInstance)

## Emitted the instant a rune starts activating, from any source (reader step,
## triggered activation, simultaneous batch, connector chain).
## Relayed from BattleContext. Use for activation feedback (audio, juice).
## batch_id is the simultaneous batch id, or -1 when not in a batch.
signal rune_activation_started(slot: GridSlot, rune: RuneInstance, batch_id: int)

## Emitted when a permanent buff is applied to a rune
signal buff_applied_to_rune(slot: GridSlot, rune: RuneInstance)

## Emitted at round start
signal round_started()

## Emitted at round end (before cleanup)
signal round_ending()

## Emitted when an infinite loop is detected and broken
signal infinite_loop_detected(event: InfiniteLoopEvent)

## Emitted when a drag operation starts (for SFX)
signal drag_started()

## Emitted when a drag operation ends (for SFX)
signal drag_ended(success: bool)

## Emitted when the player advances to a new round/level
signal round_advanced(old_level: int, new_level: int, new_target: int)

# =============================================================================
# STATE - Current battle/round tracking
# =============================================================================

## All events from the current battle sequence
var current_battle_events: Array[GameEvent] = []

## All planning events from the current planning phase
var current_planning_events: Array[PlanningEvent] = []

## Slot events for the current panel being processed
var current_panel_slot_events: Array[SlotReadEvent] = []

## Current accumulated score
var current_score: int = 0

## Current money (economy)
var current_money: int = 0

## Whether a battle is in progress
var is_battle_active: bool = false

## The current panel index being processed
var current_panel_index: int = 0

## Reference to BattleContext (set by Reader when battle starts)
var battle_context: BattleContext = null

## Reference to GridManager (set during initialization or by battle)
var grid_manager: GridManager = null

## Observational per-copy record shared across every panel in this battle.
var round_ledger: RoundResultLedger = null

# =============================================================================
# LIFECYCLE
# =============================================================================

func _ready() -> void:
	print("[EventBus] Initialized")


## Set references for trigger processing
func set_battle_references(context: BattleContext, grid: GridManager) -> void:
	# Stop relaying from the previous context (a new one is built per battle/panel)
	if battle_context and battle_context.rune_activation_started.is_connected(_relay_rune_activation_started):
		battle_context.rune_activation_started.disconnect(_relay_rune_activation_started)

	battle_context = context
	grid_manager = grid
	if battle_context:
		battle_context.round_ledger = round_ledger

	if battle_context and not battle_context.rune_activation_started.is_connected(_relay_rune_activation_started):
		battle_context.rune_activation_started.connect(_relay_rune_activation_started)


## Relays the context-level activation signal to the global bus.
func _relay_rune_activation_started(slot: GridSlot, rune: RuneInstance, batch_id: int) -> void:
	rune_activation_started.emit(slot, rune, batch_id)


## Call at the start of a new battle sequence
func begin_battle(panel_count: int = 1) -> void:
	round_ledger = RoundResultLedger.new()
	if battle_context:
		battle_context.round_ledger = round_ledger
	current_battle_events.clear()
	current_panel_slot_events.clear()
	current_score = 0
	current_panel_index = 0
	is_battle_active = true
	round_started.emit()
	battle_started.emit(panel_count)
	print("[EventBus] Battle started with %d panel(s)" % panel_count)


## Call at the end of a battle sequence
func resolve_round_end_effects() -> void:
	# Process round end triggers before finalizing
	round_ending.emit()
	_process_round_end_effects()


func end_battle(target_score: int, final_score: int = -1, run_victory_score: int = 0, resolve_effects: bool = true) -> void:
	if resolve_effects:
		resolve_round_end_effects()
	
	is_battle_active = false
	# PanelManager supplies the same combined score used by GameManager.
	# Standalone readers keep the existing current_score behavior.
	if final_score >= 0:
		current_score = final_score
	var victory = current_score >= target_score or (run_victory_score > 0 and current_score >= run_victory_score)
	if round_ledger:
		round_ledger.finish(current_score, target_score, victory)
	battle_ended.emit(current_score, target_score, victory)
	print("[EventBus] Battle ended. Score: %d/%d - %s" % [
		current_score, target_score, "Victory!" if victory else "Defeat"
	])


func reset_session() -> void:
	if round_ledger:
		round_ledger.active = false
	set_battle_references(null, null)
	is_battle_active = false
	round_ledger = null
	current_score = 0
	current_panel_index = 0
	current_battle_events.clear()
	current_panel_slot_events.clear()
	current_planning_events.clear()

## Discard only the interrupted generation. No rewards or battle_ended signal.
func cancel_battle(context: BattleContext) -> void:
	if not context or battle_context != context:
		return
	if round_ledger:
		round_ledger.active = false
	is_battle_active = false
	current_score = 0
	current_battle_events.clear()
	current_panel_slot_events.clear()
	set_battle_references(null, null)


## Call at the start of a planning phase
func begin_planning() -> void:
	current_planning_events.clear()
	print("[EventBus] Planning phase started")


## Call when starting to process a new panel
func begin_panel(panel_index: int) -> void:
	current_panel_index = panel_index
	current_panel_slot_events.clear()
	print("[EventBus] Processing panel %d" % panel_index)


# =============================================================================
# EVENT EMISSION - The main entry points
# =============================================================================

## Emit any event (routes to specific handlers)
func emit(event: GameEvent) -> void:
	event.processed = true
	current_battle_events.append(event)
	event_emitted.emit(event)
	
	# Route to specific signal
	if event is SlotReadEvent:
		_handle_slot_read(event as SlotReadEvent)
	elif event is PanelCompleteEvent:
		_handle_panel_complete(event as PanelCompleteEvent)
	elif event is RelicActivatedEvent:
		_handle_relic_activated(event as RelicActivatedEvent)
	elif event is PlanningEvent:
		_handle_planning_action(event as PlanningEvent)
	elif event is EconomyEvent:
		_handle_economy_transaction(event as EconomyEvent)
	elif event is InfiniteLoopEvent:
		_handle_infinite_loop(event as InfiniteLoopEvent)


## Convenience: emit a slot read event
func emit_slot_read(event: SlotReadEvent) -> void:
	emit(event)


## Convenience: emit a planning event
func emit_planning(event: PlanningEvent) -> void:
	emit(event)


## Convenience: emit an economy event
func emit_economy(event: EconomyEvent) -> void:
	emit(event)


# =============================================================================
# EVENT HANDLERS - Process events and update state
# =============================================================================

func _handle_slot_read(event: SlotReadEvent) -> void:
	# Update score
	current_score = event.score_after
	
	# Track for panel aggregation
	current_panel_slot_events.append(event)
	
	# Emit specific signal
	slot_read.emit(event)
	
	# Debug output
	if OS.is_debug_build():
		print("  %s" % event.get_summary())


func _handle_panel_complete(event: PanelCompleteEvent) -> void:
	if is_battle_active and round_ledger:
		round_ledger.record_panel(event)
	# Copy slot events to the panel event
	event.slot_events = current_panel_slot_events.duplicate()
	event.aggregate_from_slots()
	
	# Update total score
	current_score = event.get_total_contribution()
	
	# Emit specific signal
	panel_completed.emit(event)
	
	# Debug output
	if OS.is_debug_build():
		print(event.get_summary())


func _handle_relic_activated(event: RelicActivatedEvent) -> void:
	if is_battle_active and round_ledger:
		round_ledger.record_relic(event)
	relic_activated.emit(event)

	# Debug output
	if OS.is_debug_build():
		print(event.get_summary())


func _handle_planning_action(event: PlanningEvent) -> void:
	current_planning_events.append(event)
	planning_action.emit(event)
	
	# Debug output
	if OS.is_debug_build():
		print(event.get_summary())


func _handle_economy_transaction(event: EconomyEvent) -> void:
	if is_battle_active and round_ledger:
		round_ledger.record_economy(event)
	# Update money tracking
	current_money = event.balance_after
	
	economy_transaction.emit(event)
	
	# Debug output
	if OS.is_debug_build():
		print(event.get_summary())


func _handle_infinite_loop(event: InfiniteLoopEvent) -> void:
	infinite_loop_detected.emit(event)
	
	# Debug output
	if OS.is_debug_build():
		print(event.get_summary())


# =============================================================================
# QUERY METHODS - For statistics and conditions
# =============================================================================

## Get all slot reads for a specific rune ID in current battle
func get_slot_reads_for_rune(rune_id: StringName) -> Array[SlotReadEvent]:
	var result: Array[SlotReadEvent] = []
	for event in current_battle_events:
		if event is SlotReadEvent:
			var sre = event as SlotReadEvent
			if sre.rune_id == rune_id:
				result.append(sre)
	return result


## Get total activations for an element in current battle
func get_activations_for_element(element: GameEnums.Element) -> int:
	var count = 0
	for event in current_battle_events:
		if event is SlotReadEvent:
			var sre = event as SlotReadEvent
			if element in sre.rune_elements and not sre.was_empty and not sre.was_disabled:
				count += sre.activations_used
	return count


## Get total activations in current battle
func get_total_activations() -> int:
	var count = 0
	for event in current_battle_events:
		if event is SlotReadEvent:
			var sre = event as SlotReadEvent
			if not sre.was_empty and not sre.was_disabled:
				count += sre.activations_used
	return count


## Get score contributed by a specific rune in current battle
func get_score_for_rune(rune_id: StringName) -> int:
	var total = 0
	for event in current_battle_events:
		if event is SlotReadEvent:
			var sre = event as SlotReadEvent
			if sre.rune_id == rune_id:
				total += sre.get_score_delta()
	return total


## Get the last N slot read events
func get_recent_slot_reads(count: int) -> Array[SlotReadEvent]:
	var result: Array[SlotReadEvent] = []
	var slot_events: Array[SlotReadEvent] = []
	
	for event in current_battle_events:
		if event is SlotReadEvent:
			slot_events.append(event as SlotReadEvent)
	
	var start_idx = maxi(0, slot_events.size() - count)
	for i in range(start_idx, slot_events.size()):
		result.append(slot_events[i])
	
	return result


## Check if a specific rune was activated at a specific position
func was_rune_activated_at(rune_id: StringName, coord: Vector2i) -> bool:
	for event in current_battle_events:
		if event is SlotReadEvent:
			var sre = event as SlotReadEvent
			if sre.rune_id == rune_id and sre.slot_coord == coord:
				if not sre.was_disabled and sre.had_successful_payload():
					return true
	return false


# =============================================================================
# TRIGGER PROCESSING - Execute effects based on trigger type
# =============================================================================

## Notify that a rune was destroyed
func notify_rune_destroyed(slot: GridSlot, rune: RuneInstance) -> void:
	if not is_battle_active or not battle_context:
		return
	
	battle_context.on_rune_destroyed(slot, rune)
	rune_destroyed.emit(slot, rune)
	
	# Process ON_DESTROY effects for this rune
	_process_trigger_effects(rune, slot, GameEnums.EffectTrigger.ON_DESTROY)


## Notify that a rune was created during battle
func notify_rune_created(slot: GridSlot, rune: RuneInstance) -> void:
	if not is_battle_active or not battle_context:
		return
	
	battle_context.on_rune_created(slot, rune)
	rune_created.emit(slot, rune)
	
	# Process ON_CREATED effects for this rune
	_process_trigger_effects(rune, slot, GameEnums.EffectTrigger.ON_CREATED)


## Notify that a rune was activated (called after all ON_READ effects)
func notify_rune_activated(slot: GridSlot, rune: RuneInstance) -> void:
	if not is_battle_active or not battle_context:
		return
	
	rune_activated.emit(slot, rune)
	
	# Check for ON_ADJACENT_ACTIVATED effects on neighbors
	_process_adjacent_activation_effects(slot, rune)


## Notify that a permanent buff was applied to a rune
func notify_buff_received(slot: GridSlot, rune: RuneInstance) -> void:
	if not is_battle_active or not battle_context:
		return
	
	buff_applied_to_rune.emit(slot, rune)
	_process_trigger_effects(rune, slot, GameEnums.EffectTrigger.ON_BUFF_RECEIVED)


## Process effects with a specific trigger for a rune
func _process_trigger_effects(rune: RuneInstance, slot: GridSlot, trigger_type: GameEnums.EffectTrigger) -> void:
	if not rune or not rune.data or not battle_context:
		return
	
	for effect in rune.data.effects:
		if effect.trigger == trigger_type:
			var ctx = EffectContext.new(rune, slot, battle_context)
			effect.execute(ctx)


## Process ON_ADJACENT_ACTIVATED effects when a rune activates
func _process_adjacent_activation_effects(activated_slot: GridSlot, activated_rune: RuneInstance) -> void:
	if not grid_manager or not battle_context:
		return
	
	var neighbors = grid_manager.get_neighbors(activated_slot.grid_position, false)
	for neighbor_slot in neighbors:
		if neighbor_slot.is_empty():
			continue
		
		var neighbor_rune = neighbor_slot.rune
		for effect in neighbor_rune.data.effects:
			if effect.trigger == GameEnums.EffectTrigger.ON_ADJACENT_ACTIVATED:
				var ctx = EffectContext.new(neighbor_rune, neighbor_slot, battle_context)
				effect.execute(ctx)


## Process ON_ROUND_END effects for all runes on the grid
func _process_round_end_effects() -> void:
	if not grid_manager or not battle_context:
		return
	
	print("[EventBus] Processing round end effects...")
	
	for slot in grid_manager.grid:
		if slot.is_empty():
			continue
		
		var rune = slot.rune
		for effect in rune.data.effects:
			if effect.trigger == GameEnums.EffectTrigger.ON_ROUND_END:
				var ctx = EffectContext.new(rune, slot, battle_context)
				effect.execute(ctx)
	
	# Process resurrections
	battle_context.process_resurrections()


## Process ON_ROUND_START effects for all runes (call at beginning of battle)
func process_round_start_effects() -> void:
	if not grid_manager or not battle_context:
		return
	
	print("[EventBus] Processing round start effects...")
	
	for slot in grid_manager.grid:
		if slot.is_empty():
			continue
		
		var rune = slot.rune
		for effect in rune.data.effects:
			if effect.trigger == GameEnums.EffectTrigger.ON_ROUND_START:
				var ctx = EffectContext.new(rune, slot, battle_context)
				effect.execute(ctx)


var _modifier_presenters: Array[WeakRef] = []
func register_modifier_presenter(presenter: Node) -> void:
	_modifier_presenters.append(weakref(presenter))

func capture_modifier_presentations(grid: GridManager) -> Array[Dictionary]:
	var captured: Array[Dictionary] = []
	for index in range(_modifier_presenters.size()-1,-1,-1):
		var presenter = _modifier_presenters[index].get_ref()
		if not is_instance_valid(presenter) or presenter.is_queued_for_deletion():
			_modifier_presenters.remove_at(index);continue
		if grid and presenter.bound_slot in grid.grid and presenter.is_pending():
			captured.append({"presenter":weakref(presenter),"epoch":presenter.epoch})
	return captured

func modifier_presentations_pending(captured: Array[Dictionary]) -> bool:
	for entry in captured:
		var presenter = entry.presenter.get_ref()
		if is_instance_valid(presenter) and presenter.epoch==entry.epoch and presenter.is_pending():return true
	return false

func cancel_modifier_presentations(captured: Array[Dictionary]) -> void:
	for entry in captured:
		var presenter = entry.presenter.get_ref()
		if is_instance_valid(presenter) and presenter.epoch==entry.epoch:presenter.cancel()

