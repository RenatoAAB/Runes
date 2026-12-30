extends SceneTree
## Real production effects, Reader slot pipeline, EventBus lifecycle and Stats snapshot.
var checks := 0
var failures := 0
var bus: Node
var stats: Node
var grid: GridManager
var battle: BattleContext
var reader: Reader

class HistoryGame extends GameManager:
	func _ready() -> void:
		add_to_group("game_manager")

class FixedSelector extends EffectSelector:
	var slots: Array[GridSlot] = []
	func select(_ctx: EffectContext) -> Array[GridSlot]:
		return slots

class ReaderVisitAction extends EffectAction:
	func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
		for slot in targets:
			ctx.battle.grid.residue_processor.on_reader_visit(slot, ctx.battle)

class RejectCondition extends NewEffectCondition:
	func evaluate(_ctx: EffectContext) -> bool:
		return false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func setup(panel := 0, new_round := true) -> void:
	if new_round:
		bus.begin_battle(2)
	bus.begin_panel(panel)
	grid = GridManager.new()
	root.add_child(grid)
	battle = BattleContext.new(grid)
	battle.event_bus = bus
	bus.set_battle_references(battle, grid)
	reader = Reader.new()
	root.add_child(reader)
	reader.grid_manager = grid
	reader.battle_context = battle
	battle.score_event.connect(reader._on_score_event)

func put(index: int, id := "rocha", charges := 30) -> RuneInstance:
	var data: RuneData = load("res://resources/runes/common/rune_%s.tres" % id).duplicate()
	data.base_max_activations = charges
	var rune := RuneInstance.new(data)
	grid.grid[index].set_rune(rune)
	return rune

func start() -> void:
	battle.round_ledger.register_grid(grid, bus.current_panel_index)

func activate(index: int) -> void:
	reader._activate_rune(grid.grid[index], grid.grid[index].grid_position, reader.total_score)

func row(rune: RuneInstance) -> Dictionary:
	for item in battle.round_ledger.snapshot().runes:
		if item.instance_id == rune.get_instance_id():
			return item
	return {}

func action_effect(action: EffectAction, slots: Array[GridSlot]) -> GameEffect:
	var effect := GameEffect.new()
	var selector := FixedSelector.new()
	selector.slots = slots
	effect.selector = selector
	effect.action = action
	return effect

func score_action(amount: int, permanent := false) -> EffectAction:
	var action = load("res://scripts/effects/actions/action_score.gd").new()
	action.value = ValueResolver.new()
	action.value.base = amount
	action.is_permanent = permanent
	return action

func cleanup() -> void:
	# FixedSelector test fixtures reference live slots. Break that fixture-only cycle.
	for slot in grid.grid:
		if slot.rune:
			slot.rune.data.effects.clear()
	if battle.round_ledger:
		for rune in battle.round_ledger._runes.values():
			rune.data.effects.clear()
	reader.free()
	grid.free()
	bus.set_battle_references(null, null)
	battle = null

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		push_error("Use tools/run_tests.py to isolate saves")
		quit(1)
		return
	bus = root.get_node("EventBus")
	stats = root.get_node("Stats")
	EffectLogger.enabled = false
	setup()
	var rock := put(0)
	var quartz := put(1, "quartzo")
	for i in [2, 5, 6, 7]:
		put(i)
	rock.permanent_buffs.score_bonus = 110
	start()
	for i in range(3):
		activate(0)
	check(row(rock).points == 450, "Rocha 120 + 150 + 180 = 450 own score")
	check(row(rock).history.map(func(e): return e.score) == [120,150,180], "Actual rising execution history")
	check(row(rock).permanent_gains.score_bonus == 90, "Rocha gains 90 permanent, separate from scored points")
	check(row(rock).activations == 3 and row(rock).charges_consumed == 3, "Actual activations and costs")
	cleanup()

	setup()
	rock = put(0)
	for i in [1,2,5,6]:
		put(i)
	start()
	for i in range(20):
		activate(0)
	check(row(rock).points == 4950, "20 real executions 10 + 35 + ... + 485 = 4950")
	check(row(rock).history.size() == 20 and row(rock).history[19].score == 485, "Long history is not truncated in model")
	check(row(rock).permanent_gains.score_bonus == 500, "20 executions gain 500 permanent")
	cleanup()

	setup()
	rock = put(0)
	quartz = put(1, "quartzo")
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_enhancer.tres"))
	start()
	for i in range(4):
		activate(1)
	var received: Array = row(rock).buffs_received
	check(received.size() == 1, "Repeated incoming buff groups by source/attribute/duration/amount")
	check(received[0].source_instance_id == quartz.get_instance_id() and received[0].amount == 20 and received[0].count == 4, "Quartzo +10 x Enhancer2 x 4 = +80 provenance")
	check(rock.permanent_buffs.score_bonus == 80 and row(rock).permanent_gains.is_empty(), "Incoming permanent buff is not self gain")
	check(row(rock).modifiers.size() == 1 and row(rock).modifiers[0].buff_multiplier == 2 and row(rock).modifiers[0].count == 4 and row(rock).activations == 0, "Enhancer usage is visible on buff-only target without inventing activations")
	var enhancer: SlotModifierData = load("res://resources/slot_modifiers/slot_enhancer.tres")
	check(row(rock).modifiers[0].name == enhancer.display_name and row(rock).modifiers[0].icon == enhancer.icon, "Buff-only Enhancer exposes canonical name and icon")
	check(row(quartz).points == 0 and row(quartz).activations == 4, "Buff-only rune activates but does not score")
	cleanup()

	setup()
	var parent := put(0)
	var child := put(1)
	parent.data.effects.assign([action_effect(score_action(7), [grid.grid[0]])])
	child.data.effects.assign([action_effect(score_action(13), [grid.grid[1]])])
	var trigger := ActionTriggerActivation.new()
	trigger.simultaneous = true
	parent.data.effects.append(action_effect(trigger, [grid.grid[1]]))
	start()
	activate(0)
	check(row(parent).points == 7 and row(child).points == 13, "Nested trigger never assigns child score to parent")
	check(reader.total_score == 20, "Instrumentation preserves actual scoring")
	check(row(parent).history[0].score == 7 and row(child).history[0].score == 13, "Nested history owns only own score")
	check(row(child).history[0].batch_id > 0 and row(parent).history[0].batch_id == -1, "Simultaneous batch captured per execution")
	check(row(parent).instance_id != row(child).instance_id and row(parent).rune_id == row(child).rune_id, "Identical rune types remain separate copies")
	parent.next_activation_free = true
	activate(0)
	check(row(parent).activations == 2 and row(parent).charges_consumed == 1, "Free activation counted separately from charges")
	grid.grid[0].slot.data = grid.grid[0].slot.data.duplicate()
	grid.grid[0].slot.data.preserves_charges = true
	activate(0)
	check(row(parent).activations == 3 and row(parent).charges_consumed == 1, "Preservation restored charges observed after pipeline")
	parent.is_disabled = true
	activate(0)
	check(row(parent).activations == 3, "Disabled attempted read does not count as execution")
	parent.is_disabled = false
	parent.current_activations = parent.get_max_activations()
	activate(0)
	check(row(parent).activations == 3, "Exhausted attempted read does not count as execution")
	cleanup()

	setup()
	rock = put(0)
	quartz = put(1, "quartzo")
	rock.data.effects.clear()
	var buff = load("res://scripts/effects/actions/action_buff_activation.gd").new()
	buff.value = ValueResolver.new()
	buff.value.base = 2
	rock.data.effects.append(action_effect(buff, [grid.grid[1]]))
	start()
	activate(0)
	check(row(quartz).buffs_received[0].attribute == "activation_bonus", "Non-score attribute provenance")
	check(row(quartz).buffs_received[0].duration == "round", "Temporary duration separate from permanent")
	cleanup()

	setup()
	rock = put(0)
	rock.data.effects.clear()
	var residue := ActionApplyResidue.new()
	residue.residue_id = "mana_residue"
	rock.data.effects.append(action_effect(residue, [grid.grid[1]]))
	start()
	activate(0)
	check(row(rock).residues_produced.get("mana_residue") == 1, "Residue creation belongs to producer")
	stats.run.money = 0
	grid.residue_processor.on_reader_visit(grid.grid[1], battle)
	check(battle.round_ledger.summary.mana_net == 1, "Applied residue income counted")
	grid.grid[2].slot.apply_residue("mana_anomaly")
	battle.round_ledger.observe()
	grid.residue_processor.on_reader_visit(grid.grid[2], battle)
	check(battle.round_ledger.summary.mana_net == 0 and stats.get_money() == 0, "An anomaly spends the last Mana")
	check(battle.round_ledger.summary.residues_consumed.get("mana_anomaly") == 1, "One anomaly is consumed per visit")
	grid.grid[2].slot.apply_residue("mana_anomaly")
	battle.round_ledger.observe()
	grid.residue_processor.on_reader_visit(grid.grid[2], battle)
	check(stats.get_money() == 0 and battle.round_ledger.summary.mana_spent == 1 and not grid.grid[2].slot.has_specific_residue("mana_anomaly"), "An empty purse clears the anomaly without charging")
	stats.run.money = 5
	grid.grid[2].slot.apply_residue("mana_anomaly")
	battle.round_ledger.observe()
	grid.residue_processor.on_reader_visit(grid.grid[2], battle)
	check(battle.round_ledger.summary.mana_net == -1 and battle.round_ledger.summary.mana_spent == 2, "Successful anomaly debit uses applied economy event")
	var consume = load("res://scripts/effects/actions/action_consume_residue.gd").new()
	grid.grid[1].slot.apply_modifier(load("res://resources/slot_modifiers/slot_condenser.tres"))
	grid.grid[1].slot.apply_residue("mana_residue")
	battle.round_ledger.observe()
	action_effect(consume, [grid.grid[1]]).execute(EffectContext.new(rock, grid.grid[0], battle))
	check(row(rock).residues_consumed.get("mana_residue") == 1, "Condenser consumed residue recorded despite immediate restoration")
	check(grid.grid[1].slot.has_specific_residue("mana_residue"), "Condenser mechanics preserved")
	cleanup()

	setup()
	rock = put(0)
	rock.data.effects.assign([action_effect(ActionDuplicateSelf.new(), [grid.grid[1]])])
	start()
	activate(0)
	var created := grid.grid[1].rune
	check(row(rock).created.size() == 1 and row(rock).created[0].instance_id == created.get_instance_id(), "Created copy has canonical identity")
	var destroy := ActionDestroyRune.new()
	action_effect(destroy, [grid.grid[1]]).execute(EffectContext.new(rock, grid.grid[0], battle))
	check(row(rock).destroyed.size() == 1 and row(rock).destroyed[0].instance_id == created.get_instance_id(), "Destroyed copy remains in snapshot")
	check(row(created).rune_id == rock.data.id, "Created/destroyed copy is distinct from original")
	cleanup()

	setup()
	rock = put(0)
	quartz = put(1, "quartzo")
	rock.data.effects.clear()
	var composite := ActionComposite.new()
	var permanent_buff := score_action(10, true)
	permanent_buff.apply_mode = 1
	composite.actions.assign([permanent_buff, permanent_buff])
	start()
	action_effect(composite, [grid.grid[1]]).execute(EffectContext.new(rock, grid.grid[0], battle))
	check(row(quartz).buffs_received[0].count == 2 and row(quartz).buffs_received[0].amount == 10, "Composite repeated buff preserves two applications")
	residue = ActionApplyResidue.new()
	residue.residue_id = "mana_residue"
	consume = load("res://scripts/effects/actions/action_consume_residue.gd").new()
	composite.actions.assign([residue, consume])
	action_effect(composite, [grid.grid[2]]).execute(EffectContext.new(rock, grid.grid[0], battle))
	check(row(rock).residues_produced.get("mana_residue") == 1 and row(rock).residues_consumed.get("mana_residue") == 1, "Composite production then consumption both recorded")
	composite.actions.assign([ActionDuplicateSelf.new(), ActionDestroyRune.new()])
	action_effect(composite, [grid.grid[2]]).execute(EffectContext.new(rock, grid.grid[0], battle))
	check(row(rock).created.size() == 1 and row(rock).destroyed.size() == 1, "Composite create then destroy preserves intermediate copy identity")
	cleanup()

	setup()
	rock = put(0, "rocha", 7)
	rock.data.effects.assign([action_effect(score_action(11), [grid.grid[0]])])
	start()
	activate(0)
	var first_id := rock.get_instance_id()
	var first_copy := rock
	var ledger: RoundResultLedger = battle.round_ledger
	ledger.finish_panel()
	grid.process_round_end()
	check(first_copy.history_by_level.is_empty(), "Panel cleanup cannot commit partial history")
	check(ledger.summary.runes[0].charges_remaining == 6, "Remaining charges frozen before cleanup")
	cleanup()
	setup(1, false)
	rock = put(0)
	rock.data.effects.assign([action_effect(score_action(9), [grid.grid[0]])])
	start()
	activate(0)
	check(ledger.summary.runes.size() == 2 and ledger.summary.runes[0].instance_id == first_id, "Panel switch retains prior copies")
	check(ledger.summary.runes[0].points == 11 and row(rock).points == 9 and row(rock).panel_index == 1, "Each panel keeps independent raw contributions")
	bus.end_battle(50, 99, 0, false)
	var frozen: Dictionary = stats.get_round_summary()
	check(first_copy.history_by_level == [{"level": frozen.round_number, "points": 11, "charges": 1}], "First panel keeps its level score and spent charges after cleanup")
	check(rock.history_by_level == [{"level": frozen.round_number, "points": 9, "charges": 1}], "Same rune on another panel has independent history")
	check(frozen.complete and frozen.total_score == 99 and frozen.victory, "Combined score supplied by battle lifecycle")
	frozen.runes[0].points = 999999
	check(stats.get_round_summary().runes[0].points == 11, "Getter returns deep defensive snapshot")
	bus.emit_economy(EconomyEvent.create_round_bonus(1, 10, stats.get_money()))
	check(stats.get_round_summary().mana_net == 0, "Post-battle rewards excluded from combat mana")
	cleanup()

	setup()
	rock = put(0)
	rock.data.effects.assign([action_effect(score_action(5), [grid.grid[0]])])
	start()
	activate(0)
	var multiply := ActionMultiplyGlobalScore.new()
	multiply.value = ValueResolver.new()
	multiply.value.base = 2
	action_effect(multiply, [grid.grid[0]]).execute(EffectContext.new(rock, grid.grid[0], battle))
	check(row(rock).points == 10 and row(rock).passive_points == 5, "Global reactive score belongs to actual effect source")
	check(row(rock).history.size() == 1 and row(rock).history[0].score == 5 and row(rock).activations == 1, "Passive scores do not invent activations or pollute history")
	battle.multiply_global_score(2)
	check(battle.round_ledger.summary.unattributed_points == 10, "Source-free global score remains visible in round total")
	cleanup()

	setup()
	rock = put(0, "rocha", 4)
	rock.data.effects.assign([action_effect(score_action(10), [grid.grid[0]])])
	start()
	activate(0)
	grid.grid[0].slot.apply_residue("faminto")
	var endings: Array = []
	var on_end := func(_s, _t, _v): endings.append(stats.get_round_summary())
	bus.battle_ended.connect(on_end)
	await reader._finish_sequence()
	bus.battle_ended.disconnect(on_end)
	var ended: Dictionary = stats.get_round_summary()
	check(grid.grid[0].is_empty(), "Faminto destroyed rune during real Reader cleanup")
	check(ended.destroyed.size() == 1 and ended.destroyed[0].cause == "Faminto", "Faminto lifecycle captured after cleanup")
	check(ended.runes[0].charges_remaining == 3, "Cleanup destruction preserves pre-cleanup remaining charges")
	check(endings.size() == 1 and endings[0].destroyed.size() == 1, "Standalone emits one completed snapshot after cleanup")
	rock.data.effects.clear()
	cleanup()

	setup()
	rock = put(0)
	rock.data.effects.assign([action_effect(score_action(10), [grid.grid[0]])])
	var panel := PanelInstance.new(null, 0)
	reader.panel_instance = panel
	reader.relic_step_delay = 0.001
	var relic_data: RelicData = load("res://resources/relics/relic_squire.tres")
	panel.attached_relics.append(RelicInstance.new(relic_data))
	start()
	activate(0)
	await reader._finish_sequence()
	check(bus.is_battle_active and stats.get_round_summary().is_empty(), "Managed panel completion does not end battle")
	check(bus.round_ledger.summary.relics.size() == 1, "Production Reader records relic activation")
	var relic_row: Dictionary = bus.round_ledger.summary.relics[0]
	check(relic_row.name == relic_data.display_name and relic_row.icon == relic_data.icon, "Relic uses canonical name and icon")
	check(relic_row.multiplier == panel.relic_multiplier, "Recorded relic multiplier equals applied multiplier")
	bus.end_battle(1, reader.total_score, 0, false)
	check(stats.get_round_summary().panels.size() == 1 and stats.get_round_summary().complete, "Managed battle finalizes after panel cleanup")
	cleanup()

	setup()
	rock = put(0)
	start()
	activate(0)
	reader.stop_sequence()
	var count: int = row(rock).activations
	rock.on_activate(battle, grid.grid[0])
	check(row(rock).activations == count and stats.get_round_summary().is_empty(), "Cancelled round cannot publish or keep recording")
	cleanup()

	setup()
	rock = put(0)
	rock.data.effects.assign([action_effect(score_action(10), [grid.grid[0]])])
	for i in range(1, grid.grid.size()):
		grid.grid[i].slot.data.is_void = true
	panel = PanelInstance.new(null, 0)
	panel.attached_relics.append(RelicInstance.new(relic_data))
	panel.attached_relics.append(RelicInstance.new(relic_data))
	reader.panel_instance = panel
	reader.relic_step_delay = 0.05
	reader.step_delay = 0.001
	start()
	activate(0)
	var cancelled_ledger: RoundResultLedger = battle.round_ledger
	var finished: Array = []
	reader.sequence_finished.connect(func(score): finished.append(score))
	reader._finish_sequence()
	check(cancelled_ledger.summary.relics.size() == 1, "Cancellation fixture is suspended inside real relic timer")
	reader.stop_sequence()
	cancelled_ledger.finish(10, 1, true)
	check(rock.history_by_level.is_empty(), "Cancelled battle cannot append a level")
	check(not cancelled_ledger.summary.complete and stats.get_round_summary().is_empty(), "Inactive ledger refuses finalization and publication")
	bus.begin_battle(1)
	reader.relic_step_delay = 0.001
	reader.start_sequence()
	battle = reader.battle_context
	var restarted_ledger: RoundResultLedger = battle.round_ledger
	await reader.sequence_finished
	await create_timer(0.08).timeout
	check(restarted_ledger != cancelled_ledger and not cancelled_ledger.summary.complete, "Restart uses a distinct ledger from cancelled continuation")
	check(finished.size() == 1 and restarted_ledger.summary.panels.size() == 1, "Old await cannot finish or clean up restarted sequence")
	check(restarted_ledger.summary.relics.size() == 2 and cancelled_ledger.summary.relics.size() == 1, "Old await cannot append relics into new ledger")
	check(stats.get_round_summary().is_empty(), "No phantom battle publication while managed restarted panel awaits completion")
	bus.end_battle(1, reader.total_score, 0, false)
	check(stats.get_round_summary().complete and stats.get_round_summary().runes[0].activations == 1, "Only restarted battle can publish completed snapshot")
	cleanup()
	setup()
	check(battle.round_ledger.summary.runes.is_empty(), "New battle resets ledger completely")
	cleanup()

	setup()
	rock = put(0, "rocha", 3)
	rock.data.effects.assign([action_effect(score_action(10), [grid.grid[0]])])
	for i in range(1, grid.grid.size()):
		grid.grid[i].slot.data.is_void = true
	var charger: SlotModifierData = load("res://resources/slot_modifiers/slot_charger.tres")
	grid.grid[0].slot.apply_modifier(charger)
	grid.grid[0].slot.equipment.stored_charges = 1
	reader.step_delay = 0.001
	reader.start_sequence()
	battle = reader.battle_context
	var first_sequence_ledger: RoundResultLedger = battle.round_ledger
	await reader.sequence_finished
	await process_frame
	var charged: Dictionary = stats.get_round_summary().runes[0]
	check(charged.buffs_received.size() == 1 and charged.buffs_received[0].attribute == "activation_bonus" and charged.buffs_received[0].amount == 1, "Real round-start Charger buff captured before first activation")
	check(charged.buffs_received[0].source_name == charger.display_name and charged.buffs_received[0].source_icon == charger.icon, "Round-start buff retains canonical slot source")
	check(charged.activations == 1 and charged.charges_remaining == 3 and charged.buffs_received[0].duration == "round", "Start buff changes charge capacity without inventing extra activation")
	check(stats.get_round_summary().total_score == 10, "First nonempty standalone sequence completes normally")
	grid.grid[0].slot.data = grid.grid[0].slot.data.duplicate()
	grid.grid[0].slot.data.is_void = true
	var empty_completions: Array = []
	reader.sequence_finished.connect(func(score): empty_completions.append(score))
	reader.start_sequence()
	check(empty_completions == [0] and not reader.is_running, "Empty traversal after completed round still emits sequence_finished exactly once")
	check(bus.round_ledger != first_sequence_ledger and stats.get_round_summary().complete and stats.get_round_summary().total_score == 0, "Empty traversal starts and publishes a fresh completed ledger")
	check(stats.get_round_summary().runes[0].activations == 0 and stats.get_round_summary().runes[0].buffs_received.is_empty(), "Empty traversal does not retain old start buffs or activations")
	cleanup()
	await modifier_runtime_matrix()
	modifier_regression()
	residue_ownership_regression()
	heat_ownership_regression()
	level_history_regression()
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func level_history_regression() -> void:
	var game := HistoryGame.new()
	root.add_child(game)
	game.current_level = 7
	setup()
	var rock := put(0)
	var other := RuneInstance.new(rock.data)
	grid.grid[1].set_rune(other)
	rock.data.effects.assign([action_effect(score_action(11), [grid.grid[0]])])
	battle.round_ledger.summary.round_number = 42
	start()
	activate(0)
	rock.next_activation_free = true
	activate(0)
	activate(1)
	game.current_level = 8
	bus.end_battle(1, 33, 0, false)
	battle.round_ledger.finish(33, 1, true)
	var first_result := row(rock)
	check(rock.history_by_level == [{"level": 7, "points": 22, "charges": 1}], "One commit at the actual starting level counts paid charges, not free reads")
	check(other.history_by_level == [{"level": 7, "points": 11, "charges": 1}], "Copies sharing RuneData keep distinct level records")
	cleanup()

	# A retry, then enough levels to require several pages in the book.
	for level in range(7, 23):
		game.current_level = level
		setup()
		rock.reset_state()
		grid.grid[3].set_rune(rock)
		rock.data.effects.assign([action_effect(score_action(level), [grid.grid[3]])])
		start()
		activate(3)
		bus.end_battle(1, level, 0, false)
		cleanup()
	check(rock.history_by_level.size() == 16 and rock.history_by_level.front() == {"level": 7, "points": 29, "charges": 2}, "Repeat level merges on the same moved copy after reset")
	check(rock.history_by_level.map(func(entry): return entry.level) == range(7, 23), "All completed levels remain available in play order")
	check(first_result.notebook_history_by_level == [{"level": 7, "points": 22, "charges": 1}], "Earlier notebook rows stay frozen when the live book grows")
	game.free()

func heat_ownership_regression() -> void:
	setup()
	var source := put(0)
	var consumer := put(1)
	var heat := ActionGenerateHeat.new()
	heat.amount = 3
	source.data.effects = [action_effect(heat,[grid.grid[0]])]
	consumer.data.effects = [action_effect(ActionBankHeat.new(),[grid.grid[1]])]
	start()
	activate(0)
	check(battle.heat == 3, "The source leaves three unspent heat before the panel reset")
	battle.reset_round_state()
	check(battle.heat == 0 and battle.round_ledger.summary.get("heat_generated",-1) == 3 and battle.round_ledger.summary.get("heat_consumed",-1) == 0, "Discarding unspent heat at reset is not a rune expenditure")
	activate(1)
	check(row(consumer).get("heat_consumed",0) == 0, "Zero balance spent on oil contributes no heat")
	var previous_id := source.get_instance_id()
	var ledger := battle.round_ledger
	ledger.finish_panel()
	cleanup()
	setup(1,false)
	var second := put(0)
	second.data.effects = [action_effect(heat,[grid.grid[0]])]
	start()
	activate(0)
	var result := ledger.snapshot()
	check(battle.round_ledger == ledger and result.get("heat_generated",-1) == 6 and result.get("heat_consumed",-1) == 0, "Heat totals span two panels without treating either reset as spending")
	check(result.runes.any(func(r): return r.instance_id == previous_id and r.get("heat_generated",0) == 3) and row(second).get("heat_generated",0) == 3, "Copies of the same rune in different panels retain independent production")
	cleanup()

func residue_ownership_regression() -> void:
	setup()
	var source := put(0)
	var occupant := put(1, "quartzo")
	source.data.effects.clear()
	occupant.data.effects.clear()
	grid.grid[1].slot.apply_modifier(load("res://resources/slot_modifiers/slot_condenser.tres"))
	grid.grid[1].slot.apply_residue("mana_residue")
	grid.grid[1].slot.apply_residue("mana_anomaly")
	stats.run.money = 8
	start()
	# The reader visit runs inside a real effect and activation scope: null must
	# suppress both the occupied target and the outer source, including restore.
	source.data.effects.assign([action_effect(ReaderVisitAction.new(), [grid.grid[1]])])
	activate(0)
	check(row(source).residues_consumed.is_empty() and row(occupant).residues_consumed.is_empty(), "Nested reader collection belongs to neither source nor occupied rune")
	check(row(source).residues_produced.is_empty() and row(occupant).residues_produced.is_empty(), "Condenser reader restoration is environmental even under an activation")
	check(stats.get_money()==8 and battle.round_ledger.summary.mana_net==0, "Nested reader applies +1 residue and -1 anomaly once")
	check(grid.grid[1].slot.has_specific_residue("mana_residue") and grid.grid[1].slot.has_specific_residue("mana_anomaly"), "Reader condenser restores both residues")
	var consume = load("res://scripts/effects/actions/action_consume_residue.gd").new()
	var effect := action_effect(consume, [grid.grid[1]])
	source.data.effects.assign([effect])
	activate(0)
	check(row(source).residues_consumed.get("mana_residue",0)==1 and row(occupant).residues_consumed.is_empty(), "Explicit consumption belongs to effect source despite another rune on target")
	check(battle.round_ledger.summary.residues_consumed.get("mana_residue",0)==2 and stats.get_money()==8, "Explicit consumption is counted once and does not invent mana income")
	check(grid.grid[1].slot.has_specific_residue("mana_residue"), "Explicit condenser consumption preserves restoration")
	effect.condition = RejectCondition.new()
	activate(0)
	check(row(source).residues_consumed.get("mana_residue",0)==1 and grid.grid[1].slot.has_specific_residue("mana_residue"), "Rejected effect neither consumes nor records residue")
	effect.condition = null
	consume.residue_id = "petrified"
	activate(0)
	check(row(source).residues_consumed.get("petrified",0)==0, "Absent residue never fabricates consumption")
	var clear := ActionClearResidue.new()
	action_effect(clear,[grid.grid[1]]).execute(EffectContext.new(source,grid.grid[0],battle))
	check(row(source).residues_consumed.get("mana_residue",0)==1 and row(source).residues_consumed.get("mana_anomaly",0)==0, "Clearing residues is not explicit rune consumption")
	grid.grid[1].slot.apply_residue("mana_anomaly")
	battle.round_ledger.observe()
	action_effect(ActionTransformResidue.new(),[grid.grid[1]]).execute(EffectContext.new(source,grid.grid[0],battle))
	check(row(source).residues_consumed.get("mana_anomaly",0)==0, "Transforming residue is not explicit rune consumption")
	bus.end_battle(1,2,0,false)
	var report: Dictionary = stats.get_round_summary()
	check(report.runes.filter(func(r): return r.instance_id==occupant.get_instance_id())[0].residues_consumed.is_empty(), "Stats snapshot preserves absence of passive consumption on occupied rune")
	cleanup()

func modifier_regression() -> void:
	for fire in [true, false]:
		setup()
		var rune := put(0)
		rune.data.elements.assign([GameEnums.Element.FIRE if fire else GameEnums.Element.WATER])
		rune.data.effects.assign([action_effect(score_action(10), [grid.grid[0]])])
		grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_igniter.tres"))
		start()
		activate(0)
		check(row(rune).points == (30 if fire else 10), "Igniter real Reader preserves conditional scoring")
		check(row(rune).buffs_received.is_empty(), "Igniter apply/restore are not additive buffs")
		check(row(rune).modifiers.size() == (1 if fire else 0), "Igniter evidence only when applied")
		if fire and not row(rune).modifiers.is_empty():
			check(row(rune).modifiers[0].get("amount",0) == 3, "Igniter reports applied factor x3")
		check(rune.stat_modifiers.score_multiplier == 1, "Igniter gameplay restoration remains intact")
		cleanup()

class StatChangeAction extends EffectAction:
	func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
		for slot in targets:
			slot.rune.stat_modifiers.score_multiplier *= 2
			slot.rune.stat_modifiers.score_bonus -= 5

func modifier_runtime_matrix() -> void:
	# Paired conditional runtime paths, including nested action-based pipeline.
	for id in ["slot_resonator", "slot_stabilizer", "slot_pressurizer"]:
		for valid in [true,false]:
			setup()
			var source := put(0)
			var target := put(1)
			source.data.effects.clear()
			target.data.effects.assign([action_effect(score_action(10),[grid.grid[1]])])
			grid.grid[1].slot.apply_modifier(load("res://resources/slot_modifiers/"+id+".tres"))
			if id=="slot_pressurizer": target.data.elements.assign([GameEnums.Element.AIR if valid else GameEnums.Element.WATER])
			elif id=="slot_stabilizer" and not valid: source.data.elements.assign([GameEnums.Element.WATER])
			var trigger := ActionTriggerActivation.new()
			trigger.simultaneous = valid and id=="slot_resonator"
			source.data.effects.assign([action_effect(trigger,[grid.grid[1]])])
			start()
			activate(0)
			var factor := 3 if id=="slot_resonator" else 2
			check(row(target).points==(10*factor if valid else 10), id+" actual conditional nested score")
			check(row(target).modifiers.size()==(1 if valid else 0) and row(source).modifiers.is_empty(), id+" evidence is conditional and belongs to target")
			check(row(target).buffs_received.is_empty() and target.stat_modifiers.score_multiplier==1, id+" cleanup does not fabricate inverse buffs")
			cleanup()
	for has_anomaly in [true,false]:
		for disabled in [true,false]:
			setup()
			var rune := put(0)
			rune.data.effects.assign([action_effect(score_action(10),[grid.grid[0]])])
			reader.step_started.connect(func(_coord): rune.is_disabled=disabled)
			grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_purifier.tres"))
			if has_anomaly: grid.grid[0].slot.apply_residue("mana_anomaly")
			for i in range(1,grid.grid.size()): grid.grid[i].slot.data.is_void=true
			reader.step_delay=0.001
			reader.start_sequence()
			battle=reader.battle_context
			await reader.sequence_finished
			await process_frame
			var result: Dictionary = stats.get_round_summary().runes[0]
			check(result.points==(0 if disabled else (30 if has_anomaly else 10)),"Purifier Reader actual visit conditional score")
			check(result.modifiers.size()==(1 if has_anomaly and not disabled else 0),"Purifier consumed anomaly alone does not prove multiplier application")
			cleanup()
	setup()
	var rune := put(0,"rocha",5)
	rune.data.effects.assign([action_effect(score_action(10),[grid.grid[0]])])
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_catalyzer.tres"))
	start()
	activate(0)
	check(row(rune).activations==5 and rune.current_activations==3 and row(rune).points==50,"Catalyzer preserves actual ceil runtime spending")
	check(row(rune).modifiers[0].kind=="batch" and row(rune).modifiers[0].amount==5 and row(rune).modifiers[0].detail=="3","Catalyzer records actual executions and charge cost")
	cleanup()
	setup()
	rune=put(0)
	rune.data.effects.assign([action_effect(score_action(10),[grid.grid[0]])])
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_accumulator.tres"))
	grid.grid[0].slot.equipment.stored_score = 20
	rune.permanent_buffs.score_bonus=30
	start()
	activate(0)
	activate(0)
	check(row(rune).points==2*(10+30+20) and rune.stat_modifiers.score_bonus==0,"Accumulator adds its stored 20 to each activation and restores runtime value")
	check(row(rune).buffs_received.is_empty() and row(rune).modifiers.size()==1 and row(rune).modifiers[0].count==2,"Accumulator shows what it applied, without negative restore or false storage")
	cleanup()
	setup()
	var prior := put(0)
	rune=put(1)
	prior.data.elements.clear()
	prior.data.effects.clear()
	rune.data.effects.clear()
	grid.grid[1].slot.apply_modifier(load("res://resources/slot_modifiers/slot_transmuter.tres"))
	start()
	activate(1)
	check(row(rune).modifiers.is_empty(),"Transmuter no previous element has no evidence")
	prior.data.elements.assign([GameEnums.Element.FIRE])
	activate(1)
	activate(1)
	check(row(rune).modifiers.size()==1 and row(rune).modifiers[0].kind=="element" and row(rune).modifiers[0].count==1,"Transmuter records only actually added permanent element")
	cleanup()
	setup()
	prior=put(0)
	rune=put(1)
	prior.data.effects.clear()
	rune.data.effects.clear()
	for i in [0,1]: grid.grid[i].slot.apply_modifier(load("res://resources/slot_modifiers/slot_conector.tres"))
	start()
	activate(0)
	check(row(rune).activations==1 and row(rune).modifiers.size()==1 and row(rune).modifiers[0].kind=="connected","Connector records actual child activation")
	check(row(prior).modifiers.is_empty() and row(rune).history[0].batch_id==-1,"Connector does not invent score factor or simultaneous batch")
	rune.is_disabled=true
	activate(0)
	check(row(rune).modifiers[0].count==1,"Connector disabled child adds no evidence")
	cleanup()
	setup()
	rune=put(6)
	prior=put(0)
	prior.data.effects.clear()
	var effect := action_effect(score_action(10),[grid.grid[6]])
	effect.selector=SelectorAdjacent.new()
	var gift = load("res://scripts/effects/actions/action_buff_activation.gd").new()
	gift.value=ValueResolver.new()
	gift.value.base=1
	effect.action=gift
	rune.data.effects.assign([effect])
	grid.grid[6].slot.apply_modifier(load("res://resources/slot_modifiers/slot_refractor.tres"))
	start()
	activate(6)
	check(prior.stat_modifiers.activation_bonus==1 and row(rune).modifiers[0].kind=="wide_sides","Refractor records the diagonal it reached")
	grid.remove_rune(Vector2i.ZERO)
	activate(6)
	check(row(rune).modifiers[0].count==1,"Refractor without a diagonal target adds no evidence")
	cleanup()
	setup()
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_dispenser.tres"))
	start()
	reader._execute_round_end_slot_effects()
	rune=grid.grid[0].rune
	rune.data = rune.data.duplicate(true)
	check(rune!=null and row(rune).modifiers.size()==1 and row(rune).modifiers[0].kind=="created","Dispenser attributes actual created rune")
	reader._execute_round_end_slot_effects()
	check(row(rune).modifiers[0].count==1,"Occupied Dispenser creates no nominal occurrence")
	cleanup()
	setup()
	prior=put(0)
	rune=put(1)
	prior.data.effects.clear()
	rune.data.effects.clear()
	start()
	for i in 2:
		action_effect(StatChangeAction.new(),[grid.grid[1]]).execute(EffectContext.new(prior,grid.grid[0],battle))
	check(row(rune).buffs_received.any(func(b):return b.attribute=="score_multiplier" and b.operation=="multiply" and b.amount==2 and b.count==2),"Real rune multipliers preserve factor and repeated applications")
	check(row(rune).buffs_received.any(func(b):return b.attribute=="score_bonus" and b.amount==-5 and b.count==2),"Real negative buffs remain recorded")
	cleanup()

	setup()
	rune=put(0)
	rune.data.effects.clear()
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_enhancer.tres"))
	grid.grid[1].slot.apply_residue("mana_residue")
	start()
	var composite := ActionComposite.new()
	var consume = load("res://scripts/effects/actions/action_consume_residue.gd").new()
	consume.is_permanent=true
	consume.score_per_consumed=ValueResolver.new()
	consume.score_per_consumed.base=50
	composite.actions.assign([score_action(0,true),consume])
	action_effect(composite,[grid.grid[1]]).execute(EffectContext.new(rune,grid.grid[0],battle))
	check(row(rune).modifiers.is_empty() and row(rune).permanent_gains.score_bonus==50,"Zero Enhancer lookup cannot leak to following non-enhanced composite action")
	action_effect(score_action(10,true),[grid.grid[0]]).execute(EffectContext.new(rune,grid.grid[0],battle))
	check(row(rune).permanent_gains.score_bonus==50 and row(rune).buffs_received[0].amount==20 and not row(rune).buffs_received[0].amplification.is_empty(),"Own enhanced +20 stays linked apart from unenhanced aggregate +50")
	grid.grid[1].slot.apply_modifier(load("res://resources/slot_modifiers/slot_enhancer.tres"))
	var create_action = load("res://scripts/effects/actions/action_create_rune.gd").new()
	create_action.activation_bonus=3
	action_effect(create_action,[grid.grid[1]]).execute(EffectContext.new(rune,grid.grid[0],battle))
	var made := grid.grid[1].rune
	made.data = made.data.duplicate(true)
	check(made!=null and made.permanent_buffs.activation_bonus==6,"Enhanced creation retains gameplay activation bonus")
	check(row(made).buffs_received.size()==1 and row(made).buffs_received[0].amount==6 and row(made).buffs_received[0].amplification.amount==2,"Enhanced creation records actual initial buff and amplification")
	cleanup()
	setup()
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_condenser.tres"))
	grid.grid[0].slot.apply_residue("mana_residue")
	start()
	grid.residue_processor.on_reader_visit(grid.grid[0],battle)
	check(battle.round_ledger.summary.modifier_events.size()==1 and battle.round_ledger.summary.runes.is_empty(),"Empty Condenser records slot restoration without inventing rune recipient")
	check(battle.round_ledger.summary.residues_produced.is_empty(),"Condenser restoration does not manufacture residue production")
	cleanup()
	setup()
	rune=put(0)
	rune.data.elements.assign([GameEnums.Element.FIRE])
	rune.data.effects.assign([action_effect(score_action(10),[grid.grid[0]])])
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_igniter.tres"))
	grid.grid[0].slot.upgrade_level=1
	rune.stat_modifiers.score_multiplier=2
	start()
	activate(0)
	check(row(rune).modifiers.any(func(m):return m.id=="slot_igniter" and m.kind=="score_multiplier" and m.amount==3),"Igniter reports ratio 2 to 6 as x3 even with slot upgrade")
	check(row(rune).modifiers.filter(func(m):return m.id=="slot_igniter").size()==1,"Slot upgrade is never attributed to Igniter")
	var slot_effect := SlotEffect.new()
	slot_effect.payload=SlotPayloadIgniterApply.new()
	slot_effect.execute(battle,null)
	check(battle.round_ledger._sources.is_empty(),"Null slot payload keeps scope stack balanced")
	cleanup()

	setup()
	rune=put(0)
	rune.data.elements.assign([GameEnums.Element.AIR])
	rune.data.effects.assign([action_effect(ReenterOnceAction.new(),[grid.grid[0]]),action_effect(score_action(10),[grid.grid[0]])])
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_pressurizer.tres"))
	start()
	activate(0)
	check(row(rune).activations==4 and row(rune).points==40,"Pressurizer nested self activation runs four actual executions")
	check(row(rune).modifiers.size()==1 and row(rune).modifiers[0].amount==2 and row(rune).modifiers[0].count==2,"Pressurizer records two doubled pipelines, never nominal x4")
	cleanup()
	setup()
	rune=put(0)
	rune.data.elements.assign([GameEnums.Element.FIRE])
	rune.data.effects.assign([action_effect(StatChangeAction.new(),[grid.grid[0]]),action_effect(score_action(10),[grid.grid[0]])])
	grid.grid[0].slot.apply_modifier(load("res://resources/slot_modifiers/slot_igniter.tres"))
	start()
	activate(0)
	check(row(rune).points==30 and rune.stat_modifiers.score_bonus==-5 and rune.stat_modifiers.score_multiplier==1,"Igniter restore preserves gameplay and unrelated real negative delta")
	check(row(rune).buffs_received.size()==2 and row(rune).buffs_received.all(func(b):return b.source_instance_id==rune.get_instance_id()),"Actual rune multiplier/debuff inside Igniter retain rune provenance")
	check(row(rune).buffs_received.any(func(b):return b.operation=="multiply" and b.amount==2) and row(rune).buffs_received.any(func(b):return b.amount==-5),"Known multiplier restore neither fabricates inverse nor hides real buff and debuff")
	cleanup()

class ReenterOnceAction extends EffectAction:
	func execute(ctx: EffectContext, targets: Array[GridSlot]) -> void:
		if ctx.battle.get_meta("test_reentered",false): return
		ctx.battle.set_meta("test_reentered",true)
		_activate_with_slot_pipeline(ctx,targets[0])
