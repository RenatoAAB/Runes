extends SceneTree

# Keep the real resolution, result popup, economy, history and restart paths;
# skip content loading and inventory setup unrelated to the finish line.
class TestGameManager extends GameManager:
	var setups: int = 0
	func _ready() -> void:
		pass
	func _setup_initial_inventory() -> void:
		setups += 1
		start_level()

var checks: int = 0
var failures: int = 0
var wins: int = 0
var losses: int = 0
var endings: Array = []
var battle_results: Array = []
var panels: PanelManager
var battle_starts: int = 0
var round_end_hooks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func finish_battle(manager: GameManager, score: int, target: int) -> void:
	manager.current_target_score = target
	manager.current_phase = GameEnums.GamePhase.BATTLE
	var bus = root.get_node("EventBus")
	bus.begin_battle()
	bus.current_score = score
	panels.is_battle_running = true
	panels._finish_battle(score)

func _check_lensa() -> void:
	var shot = preload("res://scripts/ui/victory_laser.gd").new()
	root.add_child(shot)
	var completed: Array = []
	shot.finished.connect(func(): completed.append(shot.won))
	shot.play_outcome(true)
	check(not shot.playing, "No shot before the first round")
	var powers := [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 9, 9]
	for level in range(1, powers.size() + 1):
		shot.begin_round(level, 100)
		var landscape: int = shot.scene_index
		shot.play_outcome(true)
		var expected := "valley" if powers[level - 1] == 8 else "power/%02d/valley" % powers[level - 1]
		var prefix: String = shot.FOLDER + expected
		check(shot.playing and shot.won, "Victory starts at round %d" % level)
		if shot.playing:
			check(shot._sound.stream != null and shot._sound.stream.resource_path == prefix + ".wav", "Victory audio follows the round")
			shot.play_outcome(false)
			check(shot.won and shot.scene_index == landscape, "Reentry cannot replace the active shot")
			shot._process(1.0)
			check(shot._picture.texture.resource_path == "%s_%d_0.png" % [prefix, landscape], "First page matches round and landscape")
			shot._process(4.0)
			check(shot._picture.texture.resource_path == "%s_%d_1.png" % [prefix, landscape], "Second page keeps the same shot")
		shot.begin_round(level + 1, 101)
		check(not shot.playing and not shot.visible and not shot._sound.playing and shot._pages.is_empty(), "Changing round cancels the presentation")
		check(completed.size() == level, "Cancellation finishes exactly once")
	shot.begin_round(99, 100)
	shot.play_outcome(true)
	check(shot._sound.stream != null and shot._sound.stream.resource_path.ends_with("/power/09/valley.wav"), "A late round alone cannot trigger the final shot")
	# Defeat shares the round progression, even beyond round 18. It never uses 10.
	for level in range(1, powers.size() + 1):
		shot.begin_round(level, 100)
		var landscape: int = shot.scene_index
		var expected := "fall" if powers[level - 1] == 8 else "power/%02d/fall" % powers[level - 1]
		var prefix: String = shot.FOLDER + expected
		var count := completed.size()
		shot.play_outcome(false, level == powers.size())
		check(shot.playing and not shot.won, "Defeat starts at round %d" % level)
		if shot.playing:
			check(shot._sound.stream != null and shot._sound.stream.resource_path == prefix + ".wav", "Defeat audio at round %d" % level)
			shot.play_outcome(true, true)
			check(not shot.won and shot.scene_index == landscape, "Reentry cannot replace defeat")
			shot._process(1.0)
			check(shot._picture.texture.resource_path == "%s_%d_0.png" % [prefix, landscape], "Defeat starts on the chosen landscape")
			shot._process(4.0)
			check(shot._picture.texture.resource_path == "%s_%d_1.png" % [prefix, landscape], "Defeat keeps power through the second page")
			shot._process(5.0)
			check(not shot.playing and not shot.visible and shot._sound.stream == null and shot._pages.is_empty(), "Defeat releases the presentation")
			check(completed.size() == count + 1 and not completed.back(), "Defeat finishes once")
	shot.begin_round(1, 100)
	shot.play_outcome(true)
	check(shot._sound.stream != null and shot._sound.stream.resource_path.ends_with("/power/01/valley.wav"), "A new run resets power")
	shot.begin_round(1, 100)
	shot.free()

func _run() -> void:
	# Run with APPDATA pointing to a temporary runes-victory-tests directory.
	# The suite exercises real history writes, never the player's profile.
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		push_error("Set APPDATA to an isolated runes-victory-tests directory before running this suite.")
		quit(1)
		return
	EffectLogger.enabled = false
	_check_lensa()
	var stats = root.get_node("Stats")
	var bus = root.get_node("EventBus")
	var telemetry = root.get_node("Telemetry")
	telemetry.set("_enabled", false)
	telemetry.set("_run_active", false)
	for signal_info in bus.get_signal_list():
		for connection in bus.get_signal_connection_list(signal_info.name):
			if connection.callable.get_object() == telemetry:
				bus.disconnect(signal_info.name, connection.callable)
	bus.run_ended.connect(func(victory: bool, level: int): endings.append([victory, level]))
	bus.battle_ended.connect(func(score: int, target: int, won: bool): battle_results.append([score, target, won]))
	bus.battle_started.connect(func(_count: int): battle_starts += 1)
	bus.round_ending.connect(func(): round_end_hooks += 1)
	var manager := TestGameManager.new()
	root.add_child(manager)
	manager.add_to_group("game_manager")
	panels = PanelManager.new()
	root.add_child(panels)
	panels.initialize_default()
	manager.set_panel_manager(panels)
	manager.game_won.connect(func(): wins += 1)
	manager.game_lost.connect(func(_level: int): losses += 1)
	manager.start_game()
	var initial_completed: int = stats.history["runs_completed"]
	var initial_won: int = stats.history["runs_won"]
	check(manager.run_victory_score == 1_000_000, "Default finish line is one million")

	# Drive the same callback as MainController, including the wait before the popup.
	var shot = preload("res://scripts/ui/victory_laser.gd").new()
	root.add_child(shot)
	manager.level_started.connect(shot.begin_round)
	manager.present_outcome = shot.play_outcome
	shot.begin_round(manager.current_level, manager.current_target_score)
	var starting_landscape: int = shot.scene_index
	finish_battle(manager, 999_999, 100)
	check(shot.playing and shot._sound.stream.resource_path.ends_with("/power/01/valley.wav"), "A high score below the goal keeps round power")
	shot._process(10.0)
	check(not manager._run_victory_pending, "One point below goal is not run victory")
	check(manager._result_screen.title_label.text == "Anotações da rodada", "Round victory is distinct")
	check(manager._result_screen.continue_button.text == "Continuar >", "Normal round continues")
	manager._result_screen.continue_button.pressed.emit()
	check(manager.current_level == 2, "Normal round advances")
	check(wins == 0 and endings.is_empty(), "Normal round does not end run")
	check(stats.history["runs_completed"] == initial_completed, "Normal round does not finalize history")

	# Round scores sum above one million here; only this battle's score matters.
	finish_battle(manager, 100, 100)
	check(shot.playing and shot._sound.stream.resource_path.ends_with("/power/01/valley.wav"), "Second round keeps the opening shot")
	shot._process(10.0)
	check(not manager._run_victory_pending, "Cumulative run score does not trigger finish")
	manager._result_screen.continue_button.pressed.emit()
	check(manager.current_level == 3, "Meeting curve exactly still advances")
	finish_battle(manager, 1_000_000, 500)
	check(shot.playing and manager._result_screen == null, "Run victory waits for the final shot")
	check(shot._sound.stream.resource_path.ends_with("/power/10/valley.wav"), "Winning early plays the final audio")
	shot._process(5.0)
	check(shot._picture.texture.resource_path.ends_with("/power/10/valley_%d_1.png" % starting_landscape), "Run victory uses the starting landscape at final power")
	shot._process(5.0)
	check(manager._run_victory_pending, "Exact finish line wins")
	check(manager._result_screen.title_label.text == "Vitória!", "Run victory title")
	check(manager._result_screen.continue_button.text == "Nova partida >", "Run victory offers restart")
	check(manager._result_screen.target_label.text == "meta 1.000.000", "Victory displays finish line")
	var popup := manager._result_screen
	manager._on_battle_finished(0)
	check(manager._result_screen == popup, "Duplicate completion cannot replace victory")
	var click := InputEventMouseButton.new()
	click.pressed = true
	popup._gui_input(click)
	check(popup.visible, "Background click cannot dismiss run victory")
	popup.continue_button.pressed.emit()
	popup.continue_button.pressed.emit()
	manager._on_result_continue(true)
	check(wins == 1 and losses == 0, "Victory signal fires exactly once")
	check(endings.size() == 1 and endings[0] == [true, 3], "Run ending carries victory and final level")
	check(stats.history["runs_won"] == initial_won + 1, "History records win")
	check(stats.history["runs_completed"] == initial_completed + 1, "Restart does not double finalize")
	check(shot.scene_index != starting_landscape, "A new standalone run chooses a fresh landscape")
	check(manager.current_level == 1 and manager.current_phase == GameEnums.GamePhase.PLANNING, "New run starts at level one")
	check(not manager._run_victory_pending and not manager._result_pending, "New run clears terminal state")
	check(stats.get_money() == 0, "Test restart does not receive normal round victory reward")

	finish_battle(manager, 1_000_001, 2_000_000)
	check(shot.playing and shot._sound.stream.resource_path.ends_with("/power/10/valley.wav"), "Exceeding the goal takes priority over a higher target")
	shot._process(10.0)
	check(manager._run_victory_pending and manager._result_screen._is_victory, "Finish line takes precedence over curve")
	check(battle_results[-1] == [1_000_001, 2_000_000, true], "Battle event agrees with run victory")
	manager._result_screen.continue_button.pressed.emit()
	check(wins == 2 and losses == 0, "Overshooting goal also wins")
	finish_battle(manager, 99, 100)
	check(shot.playing and not shot.won and manager._result_screen == null, "The loss popup waits for the shot")
	check(shot._sound.stream != null and shot._sound.stream.resource_path.ends_with("/power/01/fall.wav"), "Restart resets defeat power")
	shot._process(10.0)
	manager.present_outcome = Callable()
	shot.free()
	check(manager._result_screen.title_label.text == "Fim da jornada", "Curve still defeats player below goal")
	manager._result_screen.continue_button.pressed.emit()
	check(losses == 1 and endings[-1] == [false, 1], "Loss event remains intact")
	check(stats.history["runs_won"] == initial_won + 2, "Loss does not count as win")
	check(stats.history["runs_completed"] == initial_completed + 3, "Every terminal outcome counts once")
	finish_battle(manager, 1_000, 2_000_000)
	check(not manager._run_victory_pending, "One thousand on the board is below the finish line")
	check(battle_results[-1] == [1_000, 2_000_000, false], "The battle event carries the exact score")
	check(stats.get_battle_stats()["total_score"] == 1_000, "History and result agree about the board")
	manager._result_screen.continue_button.pressed.emit()
	check(wins == 2 and stats.history["runs_won"] == initial_won + 2, "A lost board cannot count as a win")
	panels.setup_panel(root, 0.0)
	var panel := panels.get_active_panel()
	panel.reader.reading_pace = null
	var data := RuneData.new()
	data.id = "victory_test"
	var score_effect := load("res://resources/effects/rune_effects/ge_s3_score_100.tres").duplicate(true) as GameEffect
	score_effect.action.value.base = 1_000_000
	data.effects.assign([score_effect])
	panel.grid_manager.place_rune(data, Vector2i.ZERO)
	var starts_before := battle_starts
	var results_before := battle_results.size()
	var hooks_before := round_end_hooks
	manager.current_target_score = 100
	manager.start_battle()
	var deadline := Time.get_ticks_msec() + 5000
	while manager.current_phase == GameEnums.GamePhase.BATTLE and Time.get_ticks_msec() < deadline:
		await process_frame
	check(manager._run_victory_pending, "The board reaches the finish line in a real read")
	check(battle_starts == starts_before + 1, "The Reader starts battle statistics once")
	check(battle_results.size() == results_before + 1, "The Reader finalizes the battle once")
	check(round_end_hooks == hooks_before + 1, "Round-end hooks execute once")
	check(stats.run["rounds_played"] == 1, "The board counts as one round")
	check(stats.battle["total_score"] == 1_000_000, "Real Reader score reaches history intact")
	if manager._result_screen:
		manager._result_screen.continue_button.pressed.emit()
	panel.reader.queue_free()
	panel.grid_manager.queue_free()
	manager.queue_free()
	panels.queue_free()
	await process_frame
	print("RUN VICTORY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
