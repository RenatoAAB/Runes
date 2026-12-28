extends "res://tests/test_round_result_data.gd"
var pulses: Array = []
var events: Array = []
func on_pulse(index: int, relic: RelicInstance, unit: int, total: int, seconds: float) -> void:
	pulses.append({"index":index,"relic":relic,"unit":unit,"total":total,"duration":seconds})
func on_event(event: RelicActivatedEvent) -> void:events.append(event)
func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):quit(1);return
	bus=root.get_node("EventBus");stats=root.get_node("Stats");EffectLogger.enabled=false
	var cases={
		"alchemist":["successful_conditions_count",1.05],"squire":["remaining_activations_total",1.1],
		"destroyer":["runes_destroyed_count",1.2],"creator":["runes_created_count",1.2],
		"engineer":["distinct_slot_types",1.1],"anomalous":["mana_anomalies_created_count",1.1],
		"child":["earth_formations_count",1.1],"void":["empty_slots_count",1.1],
		"return":["infinite_loops_count",2.0],"collector":["rare_plus_runes_in_panel",1.1],
		"conductor":["simultaneous_runes_activated_count",1.1],"clown":["slots_with_residue",1.1]}
	for key in cases:
		var data:RelicData=load("res://resources/relics/relic_%s.tres"%key)
		for amount in [0,1,4,40]:
			var snapshot:=BattleRoundStatistics.new();snapshot.set(cases[key][0],amount)
			check(data.calculator.get_activation_count(snapshot)==amount,"Exact accumulated condition count %s/%d"%[key,amount])
			check(is_equal_approx(data.calculator.calculate_multiplier(snapshot),pow(cases[key][1],amount)),"Unchanged multiplier %s/%d"%[key,amount])
	for key in ["boulder","inferno","ocean","sky","ether"]:
		var data:RelicData=load("res://resources/relics/relic_%s.tres"%key)
		for amount in [0,1,4,40]:
			var snapshot:=BattleRoundStatistics.new();snapshot.activations_by_element[data.calculator.element]=amount
			check(data.calculator.get_activation_count(snapshot)==amount,"Exact elemental units %s/%d"%[key,amount])
			check(is_equal_approx(data.calculator.calculate_multiplier(snapshot),pow(data.calculator.per_activation_multiplier,amount)),"Elemental formula unchanged %s/%d"%[key,amount])
	var bulwark:RelicData=load("res://resources/relics/relic_bulwark.tres")
	for amount in [0,12,13,40]:
		var snapshot:=BattleRoundStatistics.new();snapshot.largest_earth_formation_size=amount
		check(bulwark.calculator.get_activation_count(snapshot)==(1 if amount>12 else 0),"Threshold is one unit, never formation size %d"%amount)
		check(bulwark.calculator.calculate_multiplier(snapshot)==(2.0 if amount>12 else 1.0),"Threshold multiplier preserved %d"%amount)
	bus.relic_activated.connect(on_event)
	for amount in [0,1,4,16,40]:
		setup();start();pulses.clear();events.clear()
		reader.relic_step_delay=0.001;reader.relic_activation_pulse.connect(on_pulse)
		var data:RelicData=load("res://resources/relics/relic_creator.tres")
		var relic:=RelicInstance.new(data)
		var snapshot:=BattleRoundStatistics.new();snapshot.runes_created_count=amount
		var combined:float=await reader._process_relics_sequentially([relic],snapshot)
		check(pulses.size()==amount,"Reader emits precisely one distinct pulse per unit %d"%amount)
		check(events.size()==1 and relic.total_trigger_count==1,"Aggregate gameplay event and calculation remain once %d"%amount)
		check(is_equal_approx(combined,pow(1.2,amount)),"Reader combined score does not repeat multiplier %d"%amount)
		check(NotebookContent.relic(data, relic).get("history", []).is_empty(), "A pending relic has no partial history")
		bus.end_battle(0, 0)
		var history: Array = NotebookContent.relic(data, relic).get("history", [])
		check(history.size() == 1 and history[0].units == amount and is_equal_approx(history[0].multiplier, combined), "Commit one actual factor and unit count, including neutral relics %d" % amount)
		check(NotebookContent.relic(data, RelicInstance.new(data)).get("history", []).is_empty() and NotebookContent.relic(data).get("history", []).is_empty(), "Copies and shop descriptions never borrow history")
		var report: Dictionary = battle.round_ledger.snapshot().relics[0]
		check(report.get("notebook_history_by_level", []) == history and not history.is_empty(), "Round report keeps a frozen relic history")
		relic.reset_for_battle()
		if not history.is_empty():
			var old_level: int = history[0].level
			relic.record_level_result(old_level + 1, 2, 1.44)
			check(history.size() == 2 and report.notebook_history_by_level.size() == 1 and report.notebook_history_by_level[0].level == old_level, "The next level cannot change an earlier report")
		for i in pulses.size():check(pulses[i].unit==i and pulses[i].total==amount,"Ordered unit index %d/%d"%[i,amount])
		cleanup()
	for boundary in ["start","event","pulse","calculated"]:
		setup();start();pulses.clear();events.clear();reader.relic_activation_pulse.connect(on_pulse)
		var stop:Callable
		if boundary=="start":
			stop=func(_index,_relic):reader.stop_sequence()
			reader.relic_step_started.connect(stop)
		elif boundary=="event":
			stop=func(_event):reader.stop_sequence()
			bus.relic_activated.connect(stop)
		elif boundary=="pulse":
			stop=func(_i,_r,_u,_t,_d):reader.stop_sequence()
			reader.relic_activation_pulse.connect(stop)
		var snapshot:=BattleRoundStatistics.new();snapshot.runes_created_count=4
		var data:RelicData=load("res://resources/relics/relic_creator.tres")
		var first:=RelicInstance.new(data)
		if boundary=="calculated":first.relic_multiplier_calculated.connect(func(_r,_m):reader.stop_sequence())
		await reader._process_relics_sequentially([first,RelicInstance.new(data)],snapshot)
		check(pulses.size()==(1 if boundary=="pulse" else 0),"Synchronous cancellation stops all later pulses at "+boundary)
		check(events.size()==(0 if boundary in ["start","calculated"] else 1),"Cancellation cannot process second relic at "+boundary)
		check(NotebookContent.relic(data, first).get("history", []).is_empty(), "Cancellation cannot commit relic history at " + boundary)
		if boundary=="event":bus.relic_activated.disconnect(stop)
		cleanup()
	setup();start();pulses.clear();events.clear();reader.relic_activation_pulse.connect(on_pulse)
	var disabled:=RelicInstance.new(load("res://resources/relics/relic_creator.tres"));disabled.is_active=false
	var snapshot:=BattleRoundStatistics.new();snapshot.runes_created_count=4
	await reader._process_relics_sequentially([null,disabled],snapshot)
	check(pulses.is_empty() and events.is_empty() and disabled.total_trigger_count==0,"Disabled/null relics never pulse or apply")
	cleanup();bus.relic_activated.disconnect(on_event)
	print("%d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
