extends SceneTree
## Exercise real deposits, visits and economy events without loading the UI.

var checks := 0
var failures := 0
var cues: Array[StringName] = []
var deposits: Array[int] = []
var credits: Array[int] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _resolved(kind: StringName, _origin: GridSlot, target: GridSlot) -> void:
	cues.append(kind)
	if kind == &"mana_deposit":
		deposits.append(target.slot.mana_residue_count())

func _transaction(event: EconomyEvent) -> void:
	credits.append(event.amount)

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	EffectLogger.enabled = false
	var stats := root.get_node("Stats")
	var bus := root.get_node("EventBus")
	stats.begin_practice()
	var grid := GridManager.new()
	root.add_child(grid)
	var battle := BattleContext.new(grid)
	battle.event_bus = bus
	battle.effect_resolved.connect(_resolved)
	bus.economy_transaction.connect(_transaction)
	var source := grid.get_slot(Vector2i.ZERO)
	var cell := grid.get_slot(Vector2i.RIGHT)
	var other := grid.get_slot(Vector2i.DOWN)
	source.set_rune(RuneInstance.new(preload("res://resources/runes/common/rune_chuva.tres")))
	var ctx := EffectContext.new(source.rune, source, battle)
	var put := ActionApplyResidue.new()
	put.residue_id = "mana_residue"
	var visit := grid.residue_processor
	put.execute(ctx, [cell, other])
	put.execute(ctx, [cell])
	put.execute(ctx, [cell])
	check(deposits == [1, 1, 2, 3], "Each deposit reports its new count on the receiving socket")
	check(cell.slot.mana_residue_count() == 3 and other.slot.mana_residue_count() == 1, "Sibling slots keep independent balances")
	check(cell.slot.get_residue_ids() == ["mana_residue"] and credits.is_empty(), "A stack is one physical mark and no advance credit")
	var pickup := visit.on_reader_visit(cell, battle)
	check(pickup.mana_delta == 3 and credits == [3] and stats.get_money() == 3, "One economy operation credits the entire stack")
	check(pickup.residues_consumed == ["mana_residue"] and cues.count(&"mana_collect") == 1 and cell.slot.mana_residue_count() == 0, "A stack has one pickup cue and leaves an empty socket")
	visit.on_reader_visit(cell, battle)
	check(credits == [3] and cues.count(&"mana_collect") == 1, "A second visit cannot collect the same stack again")
	for i in 1024:
		other.slot.apply_residue("mana_residue")
	check(other.slot.mana_residue_count() == 1025, "Existing deposits continue to accumulate beyond small counters")
	visit.on_reader_visit(other, battle)
	check(credits == [3, 1025] and stats.get_money() == 1028, "A large stack still makes a single exact credit")

	# Anomaly refresh remains idempotent and is processed after physical Mana.
	credits.clear()
	cues.clear()
	put.execute(ctx, [cell])
	put.execute(ctx, [cell])
	put.residue_id = "mana_anomaly"
	put.execute(ctx, [cell])
	put.execute(ctx, [cell])
	check(cues.count(&"anomaly_deposit") == 1 and cell.slot.mana_residue_count() == 2, "Anomaly refresh neither stacks nor overwrites Mana")
	pickup = visit.on_reader_visit(cell, battle)
	check(pickup.mana_delta == 0 and credits == [2, -2] and not cell.slot.has_residue(), "Physical Mana is credited once before a single anomaly debit")
	put.execute(ctx, [cell])
	cell.slot.apply_residue("mana_residue")
	ActionTransformResidue.new().execute(ctx, [cell])
	check(cell.slot.mana_residue_count() == 2 and not cell.slot.has_specific_residue("mana_anomaly") and &"mark_convert" in cues, "Conversion adds one to existing Mana and removes the anomaly")
	cell.slot.clear_residues()
	check(cell.slot.mana_residue_count() == 0, "Clearing residues removes the full quantity")

	other.slot.data = preload("res://resources/slot_data/slot_purifier.tres")
	other.set_rune(RuneInstance.new(source.rune.data))
	other.slot.apply_residue("mana_residue")
	other.slot.apply_residue("mana_residue")
	put.execute(ctx, [other])
	credits.clear()
	visit.on_reader_visit(other, battle)
	check(credits == [2] and &"anomaly_purified" in cues and not other.slot.has_residue(), "An occupied purifier neutralizes the anomaly without losing the Mana stack")
	var neighbor := grid.get_slot(Vector2i(2, 0))
	neighbor.set_rune(RuneInstance.new(preload("res://resources/runes/uncommon/rune_mudanca.tres")))
	put.execute(ctx, [cell])
	check(cell.slot.has_specific_residue("mana_residue") and cell.slot.mana_residue_count() == 0, "Mudança's aura does not invent a physical Mana deposit")
	credits.clear()
	visit.on_reader_visit(cell, battle)
	check(credits == [1] and &"anomaly_aura" in cues, "An aura-converted anomaly is credited only once")
	neighbor.remove_rune()

	cell.slot.data = preload("res://resources/slot_data/slot_condenser.tres")
	cell.slot.apply_residue("mana_residue")
	cell.slot.apply_residue("mana_residue")
	credits.clear()
	cues.clear()
	visit.on_reader_visit(cell, battle)
	check(credits == [2] and cell.slot.mana_residue_count() == 1 and cues.count(&"mark_restore") == 1, "The condenser restores one mark after collecting the stack")
	var consume: EffectAction = load("res://scripts/effects/actions/action_consume_residue.gd").new()
	consume.execute(ctx, [cell])
	check(credits == [2] and cell.slot.mana_residue_count() == 1 and cues.count(&"mark_restore") == 2, "Rune payment on a condenser restores the mark without income")
	cell.slot.clear_residue("mana_residue")
	cell.slot.apply_residue("mana_residue", 1)
	cell.slot.apply_residue("mana_residue", 1)
	cell.slot.process_states()
	check(cell.slot.mana_residue_count() == 0, "Expiry removes the complete stack")
	cell.slot.apply_residue("mana_residue")
	grid.clear_grid()
	check(cell.slot.mana_residue_count() == 0 and not cell.slot.has_residue(), "A board reset cannot retain a stale Mana balance")
	bus.economy_transaction.disconnect(_transaction)
	stats.end_practice()
	bus.current_money = stats.get_money()
	grid.free()
	print("MANA STACK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
