class_name Reader
extends Node

## The core game loop executor.
## Iterates through the grid sequentially and triggers runes.
## Emits events through EventBus for unified processing and recording.

const _RelicActivatedEvent = preload("res://scripts/core/events/relic_activated_event.gd")
const _InfiniteLoopEvent = preload("res://scripts/core/events/infinite_loop_event.gd")
const LOOP_RECOVERY_SECONDS := 1.0

signal loop_heat_changed(cells: Array, repeats: int)
signal step_started(coord: Vector2i)
signal step_completed(coord: Vector2i)
## The activation has resolved all jump requests. The next real visit is now known.
signal step_departing(destination: Vector2i, seconds: float)
signal sequence_stopped
signal sequence_started(context: BattleContext)
## A visible board can register a one-shot entrance on sequence_started.
## It targets the first actual contact, even after empty or void cells.
var release_light: Callable
## The visible panel may return a cancellable Tween for its crystal discharge.
var present_crystal: Callable
var present_relic: Callable
var relic_preview_score := 0
var _draining_silent_tail := false
var _crystal_tween: Tween
var _after_crystal: Callable
## Emitted when the reader visits a rune that will NOT activate.
## For the "it DID activate" side, listen to EventBus.rune_activation_started —
## it also covers activations that don't come from a reader step.
## reason: &"disabled", &"residue_skip" or &"exhausted".
signal rune_skipped(coord: Vector2i, rune: RuneInstance, reason: StringName)
signal sequence_finished(total_score: int)
signal score_updated(new_total: int)
signal relic_activation_pulse(relic_index: int, relic: RelicInstance, unit_index: int, unit_count: int, duration: float)
signal relic_step_started(relic_index: int, relic: RelicInstance)
signal relic_step_completed(relic_index: int, relic: RelicInstance, multiplier: float)
signal relic_processing_finished(combined_multiplier: float)

@export var grid_manager: GridManager
@export var step_delay: float = 0.5
## Legacy timing override scales the presentation pace (0.4 means normal speed).
@export var relic_step_delay: float = 0.4
@export var relic_pulse_duration: float = 0.22
@export var relic_pulse_minimum: float = 0.055
@export var relic_backlog_acceleration: float = 0.08
@export var relic_sequence_acceleration: float = 0.12

## Shared pacing resource — controls speed curve for steps and sound note duration.
## If null, falls back to the static step_delay value.
@export var reading_pace: ReadingPaceConfig

var is_running: bool = false
var current_index: int = 0
## Duration of this visit, sampled before any of its runes activate.
var current_step_seconds := 0.0
var total_score: int = 0
var battle_context: BattleContext
var traversal_order: Array[Vector2i] = []
## Total processed this sequence, also used for the symphony's pitch.
var _activation_count: int = 0
## Activation index where the current acceleration curve began.
var _pace_origin: int = 0
## Invalidates async continuations after cancellation or a new sequence.
var _sequence_generation: int = 0
var _reading_wait := ReadingWait.new()

## A caller may release the Reader as soon as a reading completes. Relay the
## wait from a separate object so that the Reader is free during that callback.
class ReadingWait:
	signal finished
	var source: Signal

	func until(next: Signal) -> Signal:
		source = next
		source.connect(wake, CONNECT_ONE_SHOT)
		return finished

	func wake() -> void:
		source = Signal()
		var active: ReadingWait = self
		active.finished.emit()

	func cancel() -> void:
		if not source.is_null() and source.is_connected(wake):
			source.disconnect(wake)
			wake()

## Owning panel instance (optional, for relic processing)
var panel_instance: PanelInstance = null

## Reference to EventBus autoload (set in _ready or via export)
var event_bus: Node = null

## Infinite loop detector instance
var loop_detector: InfiniteLoopDetector = null

## Returns the step delay for the current activation count.
## Delegates to ReadingPaceConfig if available; falls back to static step_delay.
func _get_dynamic_step_delay() -> float:
	if reading_pace:
		return reading_pace.get_delay(_activation_count - _pace_origin)
	return step_delay


func _ready() -> void:
	set_process(false)
	# Try to get EventBus autoload
	if has_node("/root/EventBus"):
		event_bus = get_node("/root/EventBus")


func start_sequence() -> void:
	if is_running:
		return
	_sequence_generation += 1
	
	is_running = true
	_draining_silent_tail = false
	current_index = 0
	total_score = 0
	_activation_count = 0
	_pace_origin = 0
	current_step_seconds = _get_dynamic_step_delay()
	
	# Initialize BattleContext
	battle_context = BattleContext.new(grid_manager)
	battle_context.score_event.connect(_on_score_event)
	battle_context.reader_jump_request.connect(_on_reader_jump_request)
	if panel_instance:
		battle_context.mana_feeds_relic = panel_instance.attached_relics.any(func(relic: RelicInstance) -> bool:
			return relic and relic.is_active and relic.data.calculator is RelicCalcPerManaCollected)
	# Share EventBus reference with context for destroy/create notifications
	battle_context.event_bus = event_bus
	
	# Initialize infinite loop detector
	loop_detector = InfiniteLoopDetector.new()
	print("[Reader] InfiniteLoopDetector initialized")
	# Analyze planning phase movements for relic stats
	if event_bus:
		var planning_events = event_bus.get("current_planning_events")
		if planning_events is Array:
			battle_context.analyze_planning_movements(planning_events, grid_manager)

	# Share references with EventBus so non-ON_READ triggers work
	if event_bus and event_bus.has_method("set_battle_references"):
		event_bus.set_battle_references(battle_context, grid_manager)

	# Build traversal order based on valid slots and share with context
	traversal_order = _build_traversal_order()
	battle_context.set_reader_path(traversal_order)
	
	grid_manager.prepare_round()
	# Establish this round's ledger before start hooks or an empty-panel finish.
	if not panel_instance and event_bus and event_bus.has_method("begin_battle"):
		event_bus.begin_battle(1)  # 1 panel for now
		event_bus.begin_panel(0)
	if battle_context.round_ledger:
		battle_context.round_ledger.register_grid(grid_manager, panel_instance.panel_index if panel_instance else 0)
	if panel_instance:
		panel_instance.battle_context = battle_context
	var started_context := battle_context
	sequence_started.emit(started_context)
	if not is_running or started_context != battle_context:
		return
	# Execute slot round-start effects after reset, before the first read.
	_execute_round_start_slot_effects()
	if traversal_order.is_empty():
		_finish_sequence()
		return
	
	_process_next_step()


func _build_traversal_order() -> Array[Vector2i]:
	var coords: Array[Vector2i] = []
	if not grid_manager:
		return coords
	
	# Traverse row-major order but include only non-void slots
	for y in range(GridManager.GRID_SIZE):
		for x in range(GridManager.GRID_SIZE):
			var coord = Vector2i(x, y)
			var slot = grid_manager.get_slot(coord)
			if slot and not slot.is_void():
				coords.append(coord)
	return coords


func _process_next_step() -> void:
	var generation := _sequence_generation
	var sequence_context := battle_context
	var sequence_ledger := battle_context.round_ledger if battle_context else null
	if current_index >= traversal_order.size():
		_finish_sequence()
		return
	
	# Safety check for infinite loops or out of bounds
	if current_index < 0:
		current_index = 0
	
	var coord: Vector2i = traversal_order[current_index]
	var slot = grid_manager.get_slot(coord)
	
	# Skip any invalid/void slot defensively
	if not slot or slot.is_void():
		current_index += 1
		if is_running:
			_process_next_step()
		return
	
	# Update context with traversal index
	if battle_context:
		battle_context.current_step_index = current_index
		battle_context.set_meta("reader_pending_jump_index", current_index)
	
	var first_visit := current_index == 0 and _activation_count == 0
	var has_contact := has_light_contact(slot)
	if has_contact and release_light.is_valid():
		var release := release_light
		release_light = Callable()
		_crystal_tween = release.call(coord)
		if not _is_current_sequence(generation, sequence_context, sequence_ledger):
			return
		if _wait_for_crystal(_resume_first_contact.bind(generation, sequence_context, sequence_ledger)):
			return
	current_step_seconds = _get_dynamic_step_delay()
	step_started.emit(coord)
	
	var score_before = total_score
	var loop_resolved := false
	
	# Process residues on reader visit (mana/anomaly) for ALL slots
	var visit_result: ResidueProcessor.ReaderVisitResult = null
	if grid_manager and grid_manager.residue_processor and battle_context:
		visit_result = grid_manager.residue_processor.on_reader_visit(slot, battle_context)
		if visit_result and not visit_result.residues_consumed.is_empty():
			grid_manager.slot_changed.emit(coord)

	if grid_manager and grid_manager.slot_processor and slot and slot.slot and slot.slot.data and slot.slot.data.id == "slot_purifier":
		var had_anomaly = visit_result != null and visit_result.residues_consumed.has("mana_anomaly")
		grid_manager.slot_processor.set_slot_data(slot, "purifier_had_anomaly", had_anomaly)
	
	var empty_visit := slot.is_empty()
	if not empty_visit:
		loop_resolved = _activate_rune(slot, coord, score_before)
	else:
		# Emit event for empty slot
		_emit_empty_slot_event(coord, score_before)
	
	# Keep the light orbiting this socket until its transformation settles.
	# The departure signal below still gets the normal travel duration.
	for reveal in sequence_context.contact_reveals:
		while reveal.is_running():
			await _next_reading_frame()
			if not _is_current_sequence(generation, sequence_context, sequence_ledger):
				return
	sequence_context.contact_reveals.clear()

	if loop_resolved:
		# Wait for the closing frame before starting the quiet beat. The next
		# visit resumes immediately after this beat with the panel's own pace.
		while sequence_context.has_visible_loop_presentation():
			await _next_reading_frame()
			if not _is_current_sequence(generation, sequence_context, sequence_ledger):
				return
	elif present_crystal.is_valid() and event_bus and event_bus.is_battle_active and not _has_pending_contact(current_index + 1):
		# Keep the last activation on its socket for its whole musical beat.
		# Silent tail visits still run their gameplay hooks without extra beats.
		_draining_silent_tail = true
		if has_contact:
			await _reading_wait.until(get_tree().create_timer(current_step_seconds, false).timeout)
	else:
		_draining_silent_tail = false
		var delay := current_step_seconds
		var destination := _next_light_contact(current_index + 1)
		if has_contact:
			step_departing.emit(destination if destination.x >= 0 else coord, delay)
		elif first_visit and destination.x >= 0 and not release_light.is_valid():
			delay = minf(delay, 0.30)
			step_departing.emit(destination, delay)
		else:
			# Keep the real per-slot hooks/signals, including newly created
			# contents, while the light travels directly between contacts.
			delay = 0.0
		await _reading_wait.until(get_tree().create_timer(delay, false).timeout)
	if not _is_current_sequence(generation, sequence_context, sequence_ledger):
		return
	# End the old note and clear its focus before the board rests.
	step_completed.emit(coord)
	if loop_resolved:
		await _reading_wait.until(get_tree().create_timer(LOOP_RECOVERY_SECONDS, false).timeout)
		if not _is_current_sequence(generation, sequence_context, sequence_ledger):
			return
		_pace_origin = _activation_count
	current_index += 1
	
	if is_running: # Check in case stopped mid-sequence
		_process_next_step()


## SceneTree.process_frame also fires during pause. Preserve the normal frame
## boundary, then wait for game time if the player stopped on that frame.
func _next_reading_frame() -> void:
	await _reading_wait.until(get_tree().process_frame)
	if is_inside_tree() and is_running and get_tree().paused:
		await _reading_wait.until(get_tree().create_timer(0.0, false).timeout)


## A residue or an anomalous socket can react even without a rune.
func has_light_contact(slot: GridSlot) -> bool:
	if not slot or slot.is_void():
		return false
	return _contact_can_react(slot) or (not _draining_silent_tail and not slot.is_empty())

func _contact_can_react(slot: GridSlot) -> bool:
	return (slot.rune and slot.rune.can_activate()) or slot.slot.has_residue() or slot.slot.has_anomalous_flag() or slot.slot.has_modifier("anomalous")

## Only the first teaching pass asks for a visible stop at an exhausted socket.
## This affects travel time alone, never recharge, score or activation.
var guided_return := Vector2i(-1,-1)

func _has_pending_contact(from_index: int) -> bool:
	if from_index >= 0 and from_index < traversal_order.size() and traversal_order[from_index] == guided_return:
		return true
	for i in range(from_index, traversal_order.size()):
		var slot := grid_manager.get_slot(traversal_order[i])
		if slot and not slot.is_void() and _contact_can_react(slot):
			return true
	return false

func _next_light_contact(from_index: int) -> Vector2i:
	for i in range(from_index, traversal_order.size()):
		var coord := traversal_order[i]
		if has_light_contact(grid_manager.get_slot(coord)):
			return coord
	return Vector2i(-1, -1)


func _activate_rune(slot: GridSlot, coord: Vector2i, score_before: int) -> bool:
	var rune = slot.rune
	
	if rune.is_disabled:
		rune_skipped.emit(coord, rune, &"disabled")
		_emit_disabled_slot_event(coord, rune, score_before)
		return false

	# Residue processing
	if grid_manager and grid_manager.residue_processor:
		if grid_manager.residue_processor.should_skip_read(slot):
			rune_skipped.emit(coord, rune, &"residue_skip")
			return false

	var can_activate = rune.can_activate()
	if not can_activate:
		rune_skipped.emit(coord, rune, &"exhausted")
		return false

	if can_activate:
		# Set context before activation so slot multiplier can be applied
		battle_context.set_current_context(slot, rune)

		# Residue: pre-activation hooks
		var residue_snapshot := {}
		if grid_manager and grid_manager.residue_processor:
			residue_snapshot = grid_manager.residue_processor.before_activation(slot, rune)
		
		# Capture state before activation
		var activations_before = rune.current_activations
		var activations_spent = 0
		
		# Check if slot preserves charges
		var should_preserve = slot.preserves_charges()
		
		# Get trigger count from slot (for Repeater/Pressurizer/Catalyzer slots)
		var slot_id := ""
		if slot.slot and slot.slot.data:
			slot_id = slot.slot.data.id

		var trigger_count = slot.get_trigger_count()
		var catalyzer_spent = -1
		var pressurizer_double_effect = false
		if slot_id == "slot_catalyzer":
			var remaining = max(rune.get_max_activations() - rune.current_activations, 1)
			trigger_count = remaining
			catalyzer_spent = maxi(int(ceil(float(remaining) / 2.0)), 0)
		elif slot_id == "slot_pressurizer" and GameEnums.has_element(rune.get_elements(), GameEnums.Element.AIR):
			pressurizer_double_effect = true

		var activation_cycles = trigger_count * 2 if pressurizer_double_effect else trigger_count
		
		var actual := 0
		# Execute the activation (potentially multiple times)
		for i in range(activation_cycles):
			if slot.rune != rune:
				break
			var spent_before: int = rune.current_activations
			var is_pressurizer_bonus = pressurizer_double_effect and (i % 2 == 1)
			slot.on_before_rune_read(battle_context)
			if is_pressurizer_bonus:
				# Bonus execution: duplicate effects while preserving activation cost.
				var original_activations = rune.current_activations
				rune.current_activations = max(rune.get_max_activations() - 1, 0)
				if rune.can_activate(): actual += 1
				rune.on_activate(battle_context, slot)
				rune.current_activations = original_activations
			else:
				if rune.can_activate(): actual += 1
				rune.on_activate(battle_context, slot)
			# Execute slot's on-activation effects
			slot.on_rune_activation(battle_context)
			# Residue: per-activation hooks
			if grid_manager and grid_manager.residue_processor:
				grid_manager.residue_processor.on_activation(slot, rune)
			if not is_pressurizer_bonus:
				activations_spent += maxi(0, rune.current_activations - spent_before)
		
		# Restore activation count if slot preserves charges.
		if should_preserve:
			rune.current_activations = activations_before
			activations_spent = 0
		elif catalyzer_spent >= 0 and not rune.data.free_reads:
			rune.current_activations = min(activations_before + catalyzer_spent, rune.get_max_activations())
			activations_spent = catalyzer_spent
		# Residue: post-activation hooks
		if grid_manager and grid_manager.residue_processor:
			grid_manager.residue_processor.after_activation(slot, rune, residue_snapshot)
		if battle_context.round_ledger:
			battle_context.round_ledger.observe()
		
		if battle_context.round_ledger:
			if pressurizer_double_effect and actual > trigger_count:
				battle_context.round_ledger.record_modifier(rune, slot, "effects", actual)
			elif catalyzer_spent >= 0 and actual > 0:
				battle_context.round_ledger.record_modifier(rune, slot, "batch", actual, str(rune.current_activations - activations_before))
			elif actual > 1:
				battle_context.round_ledger.record_modifier(rune, slot, "effects", actual)
			if should_preserve and actual > 0:
				battle_context.round_ledger.record_modifier(rune, slot, "charges_preserved", actual)
		if pressurizer_double_effect and actual > trigger_count:
			ModifierActivationEvents.emit_result(battle_context, slot, "slot_pressurizer")
		elif catalyzer_spent >= 0 and actual > 0:
			ModifierActivationEvents.emit_result(battle_context, slot, "slot_catalyzer")
		# Emit the slot read event with all details
		_emit_slot_read_event(coord, slot, rune, score_before, activations_before, activations_spent)
		
		# Track this activation for sequence-dependent effects (e.g., last element)
		if battle_context and activations_spent > 0:
			battle_context.record_activation(rune, slot)
			_activation_count += 1
			if event_bus and event_bus.has_method("notify_rune_activated"):
				event_bus.notify_rune_activated(slot, rune)

		# Feed the loop detector and check for infinite loops
		if loop_detector and actual > 0 and (activations_spent > 0 or rune.data.free_reads):
			var remaining: int = rune.get_max_activations() - rune.current_activations
			var rune_id: StringName = rune.data.id if rune.data.id else StringName(rune.data.rune_name)
			loop_detector.record_activation(rune_id, coord, remaining)
			if loop_heat_changed.has_connections():
				var heat := loop_detector.heat_candidate()
				loop_heat_changed.emit(heat.get("cells", []), heat.get("repeats", 0))
			var loop_result := loop_detector.check_for_loop()
			if not loop_result.is_empty():
				_handle_infinite_loop(loop_result)
				return true
	return false


func _emit_slot_read_event(coord: Vector2i, slot: GridSlot, rune: RuneInstance, score_before: int, activations_before: int, activations_spent: int) -> void:
	if not event_bus:
		return
	
	var event = SlotReadEvent.new()
	event.phase = GameEnums.GamePhase.BATTLE
	event.slot_coord = coord
	event.rune_id = rune.data.id if rune.data.id else StringName(rune.data.rune_name)
	event.rune_elements = rune.get_elements()
	event.rune_tier = rune.data.tier
	event.score_before = score_before
	event.score_after = total_score
	event.slot_multiplier = slot.get_multiplier()
	event.activations_used = activations_spent
	event.activations_remaining = rune.get_max_activations() - rune.current_activations
	event.was_empty = false
	event.was_disabled = false
	
	# Collect condition/payload results from effects
	for i in range(rune.data.effects.size()):
		var effect = rune.data.effects[i]
		var ctx = EffectContext.new(rune, slot, battle_context)
		if effect.condition:
			var was_met = effect.condition.evaluate(ctx)
			event.conditions_evaluated.append({
				"condition_type": effect.condition.get_class(),
				"met": was_met
			})
		if effect.action:
			event.payloads_executed.append({
				"payload_type": effect.action.get_class(),
				"success": rune.last_effect_success,
				"score_delta": total_score - score_before
			})
		else:
			if effect.condition:
				var was_met = effect.condition.evaluate(rune, battle_context, slot)
				event.conditions_evaluated.append({
					"condition_type": effect.condition.get_class(),
					"met": was_met
				})
			if effect.payload:
				event.payloads_executed.append({
					"payload_type": effect.payload.get_class(),
					"success": rune.last_effect_success,
					"score_delta": total_score - score_before
				})
	
	event_bus.emit(event)


func _emit_empty_slot_event(coord: Vector2i, score_before: int) -> void:
	if not event_bus:
		return
	
	var event = SlotReadEvent.new()
	event.phase = GameEnums.GamePhase.BATTLE
	event.slot_coord = coord
	event.was_empty = true
	event.score_before = score_before
	event.score_after = score_before
	
	event_bus.emit(event)


func _emit_disabled_slot_event(coord: Vector2i, rune: RuneInstance, score_before: int) -> void:
	if not event_bus:
		return
	
	var event = SlotReadEvent.new()
	event.phase = GameEnums.GamePhase.BATTLE
	event.slot_coord = coord
	event.rune_id = StringName(rune.data.id) if rune.data.id else StringName(rune.data.rune_name)
	event.rune_elements = rune.get_elements()
	event.was_disabled = true
	event.score_before = score_before
	event.score_after = score_before
	
	event_bus.emit(event)


func _on_score_event(amount: int, _source: RuneInstance) -> void:
	total_score += amount
	if battle_context:
		battle_context.current_score = total_score
	score_updated.emit(total_score)


func _on_reader_jump_request(target_index: int) -> void:
	if traversal_order.is_empty():
		return
	# _process_next_step increments current_index at the end, so offset by -1
	var clamped = clamp(target_index, 0, traversal_order.size() - 1)
	current_index = clamped - 1


func _finish_sequence() -> void:
	var generation := _sequence_generation
	var sequence_context := battle_context
	var sequence_ledger := battle_context.round_ledger if battle_context else null
	if not _is_current_sequence(generation, sequence_context, sequence_ledger):
		return

	# Execute slot round-end effects after the last step
	_execute_round_end_slot_effects()

	# Drain only the visible presentations captured for this completed panel.
	# Bounded lanes need at most two pulses; no presenter means no wait.
	var presentations: Array[Dictionary] = []
	if event_bus:
		presentations = event_bus.capture_modifier_presentations(grid_manager)
	var reveal_budget := get_tree().create_timer(2.0, false)
	var waited_for_reveal := false
	while (event_bus and event_bus.modifier_presentations_pending(presentations)) or (sequence_context and sequence_context.has_visible_loop_presentation()):
		waited_for_reveal = true
		await _next_reading_frame()
		if not _is_current_sequence(generation, sequence_context, sequence_ledger):return
		if reveal_budget.time_left <= 0.0:
			event_bus.cancel_modifier_presentations(presentations);break
	if waited_for_reveal:
		await _next_reading_frame()
		if not _is_current_sequence(generation, sequence_context, sequence_ledger):return

	loop_heat_changed.emit([], 0)
	var raw_score := total_score

	# Process relics after the grid has finished — one-by-one with visual delay
	var relic_multiplier := 1.0
	if panel_instance and panel_instance.attached_relics.size() > 0:
		var stats := BattleRoundStatistics.build_from(battle_context, grid_manager)
		relic_multiplier = await _process_relics_sequentially(panel_instance.attached_relics, stats)
		if not _is_current_sequence(generation, sequence_context, sequence_ledger):
			return

	# The light visits the relics before returning to the crystal.
	if present_crystal.is_valid():
		_crystal_tween = present_crystal.call()
	if not _is_current_sequence(generation, sequence_context, sequence_ledger):
		return
	# Complete the visible crystal before a panel/round transition.
	if _wait_for_crystal(_resolve_panel.bind(generation, sequence_context, sequence_ledger, raw_score, relic_multiplier)):
		return
	_resolve_panel(generation, sequence_context, sequence_ledger, raw_score, relic_multiplier)


func _resume_first_contact(generation: int, context: BattleContext, ledger: RoundResultLedger) -> void:
	if _is_current_sequence(generation, context, ledger):
		_process_next_step()


func _wait_for_crystal(resume: Callable) -> bool:
	if not _crystal_tween or not _crystal_tween.is_valid():
		return false
	_after_crystal = resume
	set_process(true)
	return true


func _process(_delta: float) -> void:
	# Hiding the board can kill the presentation without emitting Tween.finished.
	if _crystal_tween and _crystal_tween.is_valid():
		return
	set_process(false)
	_crystal_tween = null
	var resolve := _after_crystal
	_after_crystal = Callable()
	if resolve.is_valid():
		resolve.call()


func _resolve_panel(generation: int, sequence_context: BattleContext, sequence_ledger: RoundResultLedger, raw_score: int, relic_multiplier: float) -> void:
	if not _is_current_sequence(generation, sequence_context, sequence_ledger):
		return
	# Store relic multiplier on panel (calculate_final_score applies it once)
	if panel_instance:
		panel_instance.relic_multiplier = relic_multiplier
		panel_instance.current_score = raw_score

	# Compute the final score (raw * panel_multiplier which includes relic_multiplier)
	var final_score := raw_score
	if panel_instance:
		final_score = int(panel_instance.calculate_final_score())
	total_score = final_score

	# Update score label so the UI shows the final multiplied score
	score_updated.emit(total_score)

	# Emit panel complete event
	if event_bus and event_bus.has_method("emit"):
		var panel_event = PanelCompleteEvent.new()
		panel_event.phase = GameEnums.GamePhase.BATTLE
		panel_event.panel_index = panel_instance.panel_index if panel_instance else 0
		panel_event.panel_multiplier = relic_multiplier
		panel_event.raw_score = raw_score
		panel_event.final_score = total_score
		event_bus.emit(panel_event)
	
	# PanelManager owns the battle lifecycle across all panels. Resolve this
	# panel's hooks without ending the battle or resetting cumulative statistics.
	var standalone_target := 0
	var standalone_victory_score := 0
	if event_bus:
		event_bus.resolve_round_end_effects()
	if not panel_instance and event_bus:
		var game_manager = get_tree().get_first_node_in_group("game_manager")
		if game_manager:
			standalone_target = game_manager.current_target_score
			standalone_victory_score = game_manager.run_victory_score

	# Reset grid state after end-of-round effects have resolved
	if battle_context and battle_context.round_ledger:
		battle_context.round_ledger.observe()
	if grid_manager:
		grid_manager.process_round_end()
	if battle_context and battle_context.round_ledger:
		battle_context.round_ledger.capture_cleanup_removals(grid_manager)
		battle_context.round_ledger.finish_panel()
	if not panel_instance and event_bus and event_bus.has_method("end_battle"):
		event_bus.end_battle(standalone_target, -1, standalone_victory_score, false)
	
	is_running = false
	sequence_finished.emit(total_score)
	
	_release_context(sequence_context)


func _release_context(context: BattleContext) -> void:
	if not context:
		return
	if context.score_event.is_connected(_on_score_event):
		context.score_event.disconnect(_on_score_event)
	if context.reader_jump_request.is_connected(_on_reader_jump_request):
		context.reader_jump_request.disconnect(_on_reader_jump_request)
	if panel_instance and panel_instance.battle_context == context:
		panel_instance.battle_context = null
	if is_instance_valid(event_bus) and event_bus.battle_context == context:
		event_bus.set_battle_references(null, null)
	if battle_context == context:
		battle_context = null


## Process relics one-by-one with visual delay between each.
## Emits relic_step_started / relic_step_completed so the UI can highlight slots.
## Returns the combined multiplier.
func _process_relics_sequentially(relics: Array, stats: BattleRoundStatistics) -> float:
	var combined: float = 1.0
	var generation := _sequence_generation
	var sequence_context := battle_context
	var sequence_ledger := battle_context.round_ledger if battle_context else null

	for i in range(relics.size()):
		var relic = relics[i] as RelicInstance
		if relic == null or not relic.is_active or not relic.has_calculator():
			continue

		# Signal: highlight this relic slot
		relic_step_started.emit(i, relic)
		if not _is_current_sequence(generation, sequence_context, sequence_ledger):
			return combined

		# Calculate multiplier (updates relic.last_calculated_multiplier internally)
		var mult := relic.calculate_multiplier(stats)
		if not _is_current_sequence(generation, sequence_context, sequence_ledger):
			return combined
		var prior := combined
		combined *= mult

		var units := maxi(0, relic.data.calculator.get_activation_count(stats))
		# Emit EventBus event for stats / item_ui flash
		if event_bus and event_bus.has_method("emit"):
			var relic_event = _RelicActivatedEvent.new()
			relic_event.phase = GameEnums.GamePhase.BATTLE
			relic_event.panel_index = panel_instance.panel_index if panel_instance else 0
			relic_event.relic_id = StringName(relic.data.id)
			relic_event.set_meta("relic_data", relic.data)
			relic_event.set_meta("relic_instance", relic)
			relic_event.set_meta("activation_units", units)
			relic_event.set_meta("has_unit_presentation", true)
			relic_event.multiplier_value = mult
			relic_event.relic_order_index = i
			event_bus.emit(relic_event)
		if not _is_current_sequence(generation, sequence_context, sequence_ledger):
			return combined

		# Separate visual signals: never recalculate/reapply the multiplier or
		# duplicate gameplay/telemetry events for the accumulated units.
		if units == 0:
			# Keep a cancellation boundary even for neutral relics, without a pulse.
			await _reading_wait.until(get_tree().create_timer(get_relic_pulse_duration(1,0), false).timeout)
			if not _is_current_sequence(generation, sequence_context, sequence_ledger):return combined
		var travel: Tween
		if units > 0 and present_relic.is_valid():
			travel = present_relic.call(i, relic, true)
			while travel and travel.is_valid():
				await _next_reading_frame()
				if not _is_current_sequence(generation, sequence_context, sequence_ledger):return combined
		var base := 1.0
		if panel_instance and panel_instance.data:
			base = panel_instance.data.base_panel_multiplier + panel_instance.upgrade_level * 0.1
		for unit_index in units:
			var duration := get_relic_pulse_duration(units, unit_index)
			if travel:
				var frames := 17 if units >= 5 and unit_index == units - 1 else maxi(5, roundi(11.0 / (1.0 + 0.11 * unit_index)))
				duration = frames / 40.0
			# Interpolate the multiplicative units without rounding the running total.
			var partial := combined if unit_index + 1 == units else prior * pow(mult, float(unit_index + 1) / units)
			relic_preview_score = int(total_score * (base * partial))
			relic_activation_pulse.emit(i, relic, unit_index, units, duration)
			if not _is_current_sequence(generation, sequence_context, sequence_ledger):return combined
			await _reading_wait.until(get_tree().create_timer(duration, false).timeout)
			if not _is_current_sequence(generation, sequence_context, sequence_ledger):
				return combined

		if travel and present_relic.is_valid():
			travel = present_relic.call(i, relic, false)
			while travel and travel.is_valid():
				await _next_reading_frame()
				if not _is_current_sequence(generation, sequence_context, sequence_ledger):return combined
		# Signal: clear highlight
		relic_step_completed.emit(i, relic, mult)

	relic_processing_finished.emit(combined)
	return combined


func get_relic_pulse_duration(units: int, unit_index: int) -> float:
	var rate := 1.0 + relic_backlog_acceleration * maxi(units-1,0) + relic_sequence_acceleration * unit_index
	var duration := maxf(0.001, maxf(relic_pulse_minimum,relic_pulse_duration/maxf(rate,1.0)) * maxf(relic_step_delay,0.001)/0.4)
	# Three display frames preserve an attack and a resting frame at low FPS.
	# Timing controls still respect the display's ability to show each unit.
	return maxf(duration,get_process_delta_time()*3.0)

func _exit_tree() -> void:
	if is_running:
		stop_sequence()
	if is_instance_valid(event_bus) and battle_context and event_bus.battle_context == battle_context:
		event_bus.set_battle_references(null, null)


func stop_sequence() -> void:
	set_process(false)
	_after_crystal = Callable()
	if _crystal_tween:
		_crystal_tween.kill()
		_crystal_tween = null
	var interrupted := battle_context
	var was_running := is_running
	is_running = false
	_sequence_generation += 1
	if interrupted:
		if interrupted.round_ledger:
			interrupted.round_ledger.active = false
		if is_instance_valid(event_bus) and event_bus.has_method("cancel_battle"):
			event_bus.cancel_battle(interrupted)
		interrupted.finish_contact_reveals()
		interrupted.cancel_loop_presentations()
	_reading_wait.cancel()
	_release_context(interrupted)
	if was_running and is_instance_valid(grid_manager) and grid_manager.is_inside_tree():
		grid_manager.cancel_round()
	loop_heat_changed.emit([], 0)
	sequence_stopped.emit()


func _is_current_sequence(generation: int, context: BattleContext, ledger: RoundResultLedger) -> bool:
	if generation != _sequence_generation or context != battle_context:
		return false
	if ledger:
		return ledger.active and context.round_ledger == ledger and (not event_bus or event_bus.round_ledger == ledger)
	return true


func _destroy_rune(slot: GridSlot, rune: RuneInstance) -> void:
	if not slot or not rune:
		return
	if battle_context:
		if battle_context.event_bus:
			battle_context.event_bus.notify_rune_destroyed(slot, rune)
		else:
			battle_context.on_rune_destroyed(slot, rune)
	slot.remove_rune(true, battle_context)
	if grid_manager:
		grid_manager.slot_changed.emit(slot.grid_position)


## Handles an infinite loop detected by the loop detector.
## Destroys (or disables) the runes in the cycle and emits an InfiniteLoopEvent.
func _handle_infinite_loop(loop_data: Dictionary) -> void:
	var cycle_slots: Array = loop_data.get("cycle_slots", [])
	var cycle_runes: Array = loop_data.get("cycle_runes", [])
	var cycle_length: int = loop_data.get("cycle_length", 0)
	var repetitions: int = loop_data.get("repetitions", 0)
	
	print("[Reader] HANDLING INFINITE LOOP: destroying %d runes" % cycle_slots.size())
	
	var runes_destroyed: Array[Dictionary] = []
	var runes_disabled: Array[Dictionary] = []
	
	# Use a set to avoid processing duplicate slots
	var processed_slots: Dictionary = {}
	
	for i in range(cycle_slots.size()):
		var slot_pos: Vector2i = cycle_slots[i]
		var rune_id: StringName = cycle_runes[i]
		
		# Skip if already processed (same slot can appear multiple times in cycle)
		if processed_slots.has(slot_pos):
			continue
		processed_slots[slot_pos] = true
		
		var slot: GridSlot = grid_manager.get_slot(slot_pos) if grid_manager else null
		if not slot or slot.is_empty():
			continue
		
		var rune: RuneInstance = slot.rune
		var entry := {"rune_id": rune_id, "slot_position": slot_pos}
		
		# Check if rune is indestructible
		if rune.data.is_indestructible:
			# Disable instead of destroy
			rune.is_disabled = true
			runes_disabled.append(entry)
			print("[Reader] Disabled indestructible rune %s at %s" % [rune_id, str(slot_pos)])
		else:
			# Destroy the rune
			print("[Reader] Destroying rune %s at %s" % [rune_id, str(slot_pos)])
			rune.set_meta(&"loop_consumed", true)
			_destroy_rune(slot, rune)
			rune.remove_meta(&"loop_consumed")
			runes_destroyed.append(entry)
	
	# Update battle context
	if battle_context:
		battle_context.record_infinite_loop(loop_data)
	
	loop_heat_changed.emit([], 0)

	# Emit InfiniteLoopEvent
	if event_bus and event_bus.has_method("emit"):
		var loop_event = _InfiniteLoopEvent.new()
		loop_event.phase = GameEnums.GamePhase.BATTLE
		loop_event.loop_cycle_length = cycle_length
		loop_event.loop_repetitions_detected = repetitions
		loop_event.runes_destroyed = runes_destroyed
		loop_event.runes_disabled = runes_disabled
		loop_event.total_loops_this_round = battle_context.infinite_loops_detected if battle_context else 1
		event_bus.emit(loop_event)
	
	print("[Reader] Infinite loop resolved. Continuing from index %d" % (current_index + 1))


func _execute_round_start_slot_effects() -> void:
	if not grid_manager or not battle_context:
		return
	for slot in grid_manager.grid:
		if slot and not slot.is_void():
			if battle_context.round_ledger:
				battle_context.round_ledger.begin_effect(null)
			slot.on_round_start(battle_context)
			if battle_context.round_ledger:
				battle_context.round_ledger.end_effect()


func _execute_round_end_slot_effects() -> void:
	if not grid_manager or not battle_context:
		return
	for slot in grid_manager.grid:
		if slot and not slot.is_void():
			slot.on_round_end(battle_context)
