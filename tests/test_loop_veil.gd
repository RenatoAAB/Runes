extends SceneTree

## O véu acompanha a anomalia real de uma batalha, some junto com o núcleo e
## não deixa nada para trás quando o loop termina ou a batalha é cancelada.
const RUNES := {
	Vector2i(1, 2): "common/rune_fluxo", Vector2i(2, 2): "uncommon/rune_rio",
	Vector2i(3, 2): "common/rune_vento", Vector2i(2, 1): "common/rune_rocha",
	Vector2i(2, 3): "common/rune_quartzo", Vector2i(3, 3): "common/rune_labareda"
}
var checks := 0
var failures := 0
var anomaly: Node2D
var phrases: GDScript
var veil_script: GDScript

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _entered(node: Node) -> void:
	if node.get_script() == load("res://scripts/ui/juice/loop_anomaly.gd"):
		anomaly = node

func veils() -> Array:
	return root.find_children("LoopVeil*", "Node2D", true, false).filter(func(v): return not v.is_queued_for_deletion())

func start_loop(main: MainController) -> void:
	anomaly = null
	var panel: PanelInstance = main._panel_manager.get_panel(0)
	for coord in RUNES:
		panel.unlock_slot(coord)
		var data := load("res://resources/runes/%s.tres" % RUNES[coord]) as RuneData
		panel.grid_manager.get_slot(coord).set_rune(RuneInstance.new(data))
	main._refresh_grid_ui_from_logic()
	panel.reader.reading_pace = null
	panel.reader.step_delay = 0.035
	main.game_manager.start_battle()
	var deadline := Time.get_ticks_msec() + 15000
	while not anomaly and Time.get_ticks_msec() < deadline:
		await process_frame

func open_main() -> MainController:
	var main := load("res://scenes/main.tscn").instantiate() as MainController
	root.add_child(main)
	current_scene = main
	for i in 8:
		await process_frame
	return main

func close_main(main: MainController) -> void:
	root.get_node("JuiceManager").register_grid_ui_slots({})
	root.get_node("EventBus").set_battle_references(null, null)
	main.queue_free()
	for i in 3:
		await process_frame

func check_phrases() -> void:
	var seen := {}
	for line in phrases.LINES:
		check(not line.strip_edges().is_empty(), "Every phrase has text")
		check(line.count("%") == line.count("%s") and line.count("%s") <= 1, "Only the rune count may be substituted: " + line)
		check(not seen.has(line), "Phrases are not repeated: " + line)
		seen[line] = true
		for amount in [1, 3, 40]:
			check(not "%" in phrases.resolved(line, amount), "The count is always written out: " + line)
	check(phrases.resolved("%s runas pagaram", 3) == "três runas pagaram", "The phrase uses the destroyed amount")
	check(phrases.resolved("%s runas pagaram", 1) == phrases.SINGLE, "A single rune uses the singular phrase")
	check(phrases.resolved("você lembra", 1) == "você lembra", "Other phrases keep their text")

func run() -> void:
	EffectLogger.enabled = false
	phrases = load("res://scripts/ui/juice/loop_phrases.gd")
	veil_script = load("res://scripts/ui/juice/loop_veil.gd")
	check_phrases()
	check(veil_script.pull_at(0.0) == 0.0 and is_equal_approx(veil_script.pull_at(0.80), 1.0), "The screen starts at rest and is gone before the core closes")
	node_added.connect(_entered)
	var jumps: int = veil_script.jumps

	var main: MainController = await open_main()
	var reader: Reader = main._panel_manager.get_panel(0).reader
	var resumed_with_veil := [false]
	check(veils().is_empty(), "No veil exists before a loop")
	await start_loop(main)
	check(anomaly != null, "The natural cycle opens the anomaly")
	var first := veils()
	check(first.size() == 1 and veil_script.jumps == jumps + 1, "One opening creates one veil and counts one jump")
	if first.size() == 1:
		var veil: Node2D = first[0]
		var angle: float = veil._start_angle
		check(veil.get_parent() == anomaly.get_parent() and veil.z_index < anomaly.z_index, "The anomaly stays in front of the falling screen")
		reader.step_started.connect(func(_c): resumed_with_veil[0] = resumed_with_veil[0] or not veils().is_empty())
		var matched := true
		var closed_early := false
		while is_instance_valid(anomaly) and not anomaly.is_queued_for_deletion():
			await process_frame
			if is_instance_valid(anomaly) and is_instance_valid(veil) and not anomaly.is_queued_for_deletion():
				matched = matched and veil.visible == anomaly.core_visible()
				closed_early = closed_early or not veil.visible
		check(matched and closed_early, "The panel returns on the frame the core closes")
		await process_frame
		check(veils().is_empty(), "The veil leaves with the anomaly")
		var deadline := Time.get_ticks_msec() + 15000
		while reader.is_running and Time.get_ticks_msec() < deadline:
			await process_frame
		check(not reader.is_running and not resumed_with_veil[0], "The reading resumes without the veil and finishes the round")
		await close_main(main)

		main = await open_main()
		await start_loop(main)
		var second := veils()
		check(second.size() == 1 and not is_equal_approx(second[0]._start_angle, angle), "The next jump shows another side of the page")
		root.get_node("EventBus").battle_context.cancel_loop_presentations()
		for i in 2:
			await process_frame
		check(veils().is_empty(), "Cancelling the battle removes the veil")
	await close_main(main)
	print("LOOP VEIL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
