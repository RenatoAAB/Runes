extends SceneTree
## Regression contracts for the shipped pace resource and production panel reader.
var checks := 0
var failures := 0
var samples: Array[float] = []
var counts: Array[int] = []
var delays: Array[float] = []
var started_us := 0
var reader: Reader

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func near(actual: float, expected: float, label: String) -> void:
	check(absf(actual - expected) < 0.00001, "%s: got %.6f, expected %.6f" % [label, actual, expected])

func on_started(_coord: Vector2i) -> void:
	started_us = Time.get_ticks_usec()

func on_completed(_coord: Vector2i) -> void:
	samples.append(float(Time.get_ticks_usec() - started_us) / 1000000.0)
	counts.append(reader._activation_count)
	delays.append(reader.current_step_seconds)

func clear_samples() -> void:
	samples.clear()
	counts.clear()
	delays.clear()

func make_rune(index: int) -> RuneInstance:
	var data := RuneData.new()
	data.id = "pace_regression_%d" % index
	data.base_max_activations = 1
	return RuneInstance.new(data)

func check_loop_boundaries(length: int) -> void:
	var detector := InfiniteLoopDetector.new()
	var premature := false
	var confirmation := {}
	for activation in range(20 * length):
		var slot := activation % length
		detector.record_activation(StringName("cycle_%d" % slot), Vector2i(slot, 0), 1)
		confirmation = detector.check_for_loop()
		if activation < 20 * length - 1 and not confirmation.is_empty():
			premature = true
		if activation == 10 * length - 1:
			check(detector.heat_candidate().get("repeats") == 10, "Halfway after ten full laps of %d" % length)
	check(not premature, "No early confirmation for a cycle of %d" % length)
	check(confirmation.get("repetitions") == 20, "Twentieth lap confirms a cycle of %d" % length)

func check_loop_recovery(host: Node, pace: ReadingPaceConfig) -> void:
	var panel := PanelInstance.new()
	for coord in panel.unlocked_slots:
		panel.unlocked_slots[coord] = true
	panel.setup_grid_and_reader(host)
	var active_reader := panel.reader
	var config := pace.duplicate() as ReadingPaceConfig
	config.speed_initial = 0.08
	config.speed_min = 0.015
	active_reader.reading_pace = config
	var runes := {Vector2i(1, 2): "common/rune_fluxo", Vector2i(2, 2): "uncommon/rune_rio",
		Vector2i(3, 2): "common/rune_vento", Vector2i(2, 1): "common/rune_rocha",
		Vector2i(2, 3): "common/rune_quartzo", Vector2i(3, 3): "common/rune_labareda"}
	for coord in runes:
		var data := load("res://resources/runes/%s.tres" % runes[coord]) as RuneData
		panel.grid_manager.get_slot(coord).set_rune(RuneInstance.new(data))
	var at_break := {}
	var resumed := {}
	var on_loop := func(event: InfiniteLoopEvent):
		at_break.merge({"count": active_reader._activation_count, "repeats": event.loop_repetitions_detected,
			"ledger": active_reader.battle_context.round_ledger, "time": Time.get_ticks_usec()})
	var bus := root.get_node("EventBus")
	bus.infinite_loop_detected.connect(on_loop)
	active_reader.step_started.connect(func(_coord):
		if not at_break.is_empty() and resumed.is_empty():
			resumed.merge({"delay": active_reader.current_step_seconds, "count": active_reader._activation_count,
				"ledger": active_reader.battle_context.round_ledger, "time": Time.get_ticks_usec()})
	)
	active_reader.start_sequence()
	await active_reader.sequence_finished
	bus.infinite_loop_detected.disconnect(on_loop)
	check(at_break.get("repeats") == 20 and not resumed.is_empty(), "Natural loop confirms and reading resumes")
	if resumed.is_empty():
		return
	check(resumed.time - at_break.time >= 940000, "Reader waits after resolution before visiting the next slot")
	near(resumed.delay, config.speed_initial, "Resumed reader uses this panel's initial interval")
	check(resumed.count == at_break.count and resumed.ledger == at_break.ledger, "Recovery preserves activations and round ledger")
	check(active_reader._get_dynamic_step_delay() < config.speed_initial, "Later activations accelerate the reader again")

func run() -> void:
	EffectLogger.enabled = false
	var pace := load("res://resources/audio/reading_pace_default.tres") as ReadingPaceConfig
	check(pace != null, "Shipped pacing resource loads")
	if pace == null:
		quit(1)
		return
	# Concrete tuning targets: the old shipped coefficient must fail these.
	near(pace.get_delay(0), 0.5, "Starting interval unchanged")
	near(pace.get_delay(9), 0.3246753247, "Nine activations are moderately faster")
	near(pace.get_delay(25), 0.2, "Full board target interval")
	near(pace.get_delay(100), 1.0 / 14.0, "Long sequence target interval")
	near(pace.get_delay(10000), 0.05, "Long sequences respect the minimum interval")
	var previous := pace.get_delay(0)
	for n in range(1, 501):
		var current := pace.get_delay(n)
		check(current <= previous and current >= 0.05, "Nonincreasing bounded interval at %d" % n)
		previous = current
	var config := pace.duplicate() as ReadingPaceConfig
	config.speed_dynamic_enabled = false
	near(config.get_delay(100), 0.5, "Disabling acceleration preserves starting interval")
	config.speed_dynamic_enabled = true
	config.speed_curve_param = 0.1
	# Alternative supported curve modes retain meaningful boundary coverage.
	for curve in ["linear", "exponential", "logarithmic", "inverse", "step"]:
		config.speed_curve_type = curve
		near(config.get_delay(0), 0.5, "%s starts at initial interval" % curve)
		check(config.get_delay(10) < 0.5, "%s accelerates" % curve)
		near(config.get_delay(100000), 0.05, "%s minimum interval" % curve)
	config.speed_curve_type = "unknown"
	near(config.get_delay(10), 0.5, "Unknown curve has static fallback")
	config.speed_curve_type = "step"
	config.speed_curve_param2 = 0
	near(config.get_delay(10), 0.5, "Zero step size has safe fallback")
	var fallback := Reader.new()
	fallback.step_delay = 0.123
	fallback._activation_count = 100
	near(fallback._get_dynamic_step_delay(), 0.123, "Reader without pace uses static fallback")
	fallback.free()

	var host := Node.new()
	root.add_child(host)
	var panel := PanelInstance.new()
	for coord in panel.unlocked_slots:
		panel.unlocked_slots[coord] = true
	panel.setup_grid_and_reader(host)
	reader = panel.reader
	check(reader.reading_pace == pace, "Production panel setup binds shipped pacing resource")
	for i in range(panel.grid_manager.grid.size()):
		panel.grid_manager.grid[i].rune = make_rune(i)
	reader.step_started.connect(on_started)
	reader.step_completed.connect(on_completed)
	# Avoid the engine's startup-frame timing artifact in wall-clock assertions.
	await create_timer(0.15).timeout
	reader.start_sequence()
	await reader.sequence_finished
	await process_frame
	check(counts.size() == 25, "Full board finishes all 25 steps")
	for i in range(counts.size()):
		check(counts[i] == i + 1, "One pace increment per reader activation at %d" % i)
		near(delays[i], pace.get_delay(i), "Visit uses the interval from its start at %d" % i)
	# Compare several middle/end steps to avoid startup and scheduler noise.
	var early := 0.0
	var late := 0.0
	for i in range(2, 7):
		early += samples[i]
		late += samples[i + 17]
	early /= 5.0
	late /= 5.0
	print("PACE_TIMING early=%.4f late=%.4f" % [early, late])
	check(early > late + 0.065, "Actual reader timers accelerate across a full board")
	check(absf(late - 0.22) < 0.06, "Elapsed late-step timing follows tuned interval")

	# Next sequence: count resets; empty, disabled and preserving slots do not
	# advance pace; repeated executions in one slot advance it only once.
	for i in range(panel.grid_manager.grid.size()):
		var slot := panel.grid_manager.grid[i]
		slot.slot.data = slot.slot.data.duplicate()
		slot.slot.data.is_void = i >= 7
		slot.rune = make_rune(i)
	panel.grid_manager.grid[1].rune = null
	reader.step_started.connect(func(coord):
		if coord == Vector2i(2, 0):
			panel.grid_manager.grid[2].rune.is_disabled = true
	)
	panel.grid_manager.grid[6].rune.data.base_max_activations = 0
	panel.grid_manager.grid[3].slot.data.preserves_charges = true
	panel.grid_manager.grid[4].slot.data.trigger_count = 3
	panel.grid_manager.grid[4].rune.data.base_max_activations = 3
	clear_samples()
	reader.start_sequence()
	check(reader._activation_count == 1, "New sequence resets previous count before first activation")
	await reader.sequence_finished
	await process_frame
	check(counts == [1, 1, 1, 1, 2, 3, 3], "Counting rules preserved for empty/disabled/preserving/repeated/exhausted slots")
	near(delays[0], pace.get_delay(0), "New sequence restarts at initial pacing")
	check(panel.grid_manager.grid[4].rune.current_activations == 0, "Round-end rune state resets after repeated activation")
	check(panel.grid_manager.grid[3].rune.current_activations == 0, "Preserving slot leaves charges intact")
	# Each panel owns its count independently.
	var second := PanelInstance.new(null, 1)
	second.setup_grid_and_reader(host)
	check(second.reader._activation_count == 0, "New panel starts with independent pace count")
	near(second.reader._get_dynamic_step_delay(), 0.5, "New panel starts at original interval")
	check_loop_boundaries(3)
	check_loop_boundaries(5)
	await check_loop_recovery(host, pace)
	host.queue_free()
	await process_frame
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
