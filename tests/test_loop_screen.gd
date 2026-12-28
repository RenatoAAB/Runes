extends SceneTree

const RUNES := {
	Vector2i(1, 2): "common/rune_fluxo", Vector2i(2, 2): "uncommon/rune_rio",
	Vector2i(3, 2): "common/rune_vento", Vector2i(2, 1): "common/rune_rocha",
	Vector2i(2, 3): "common/rune_quartzo", Vector2i(3, 3): "common/rune_labareda"
}
var checks := 0
var failures := 0
var warning_ids := []
var opening_ids := []
var confirmed := false
var resumed := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

# Inspect the actual scene tree so a second capture or material cannot pass
# merely by advertising the expected state on the first renderer.
func visible_pass_ids() -> Array:
	var ids := []
	for copy in root.find_children("*", "BackBufferCopy", true, false):
		# The veil samples the bench for the backdrop. It is not a screen pass.
		if copy.get_parent().name.begins_with("LoopVeil"):
			continue
		var layer := copy.get_canvas_layer_node() as CanvasLayer
		if not layer or not layer.visible or not copy.is_visible_in_tree():
			continue
		for rect in layer.find_children("*", "ColorRect", true, false):
			if rect.is_visible_in_tree() and rect.material is ShaderMaterial:
				ids.append([copy.get_instance_id(), rect.get_instance_id(), rect.material.get_instance_id()])
	return ids

func run() -> void:
	EffectLogger.enabled = false
	var main := load("res://scenes/main.tscn").instantiate() as MainController
	root.add_child(main)
	current_scene = main
	for i in range(8):
		await process_frame
	var panel: PanelInstance = main._panel_manager.get_panel(0)
	for coord in RUNES:
		panel.unlock_slot(coord)
		var data := load("res://resources/runes/%s.tres" % RUNES[coord]) as RuneData
		panel.grid_manager.get_slot(coord).set_rune(RuneInstance.new(data))
	main._refresh_grid_ui_from_logic()
	var reader := panel.reader
	reader.reading_pace = null
	reader.step_delay = 0.035
	var landscape: int = main.victory_laser.scene_index
	reader.loop_heat_changed.connect(func(_cells, laps):
		if laps == 10 and warning_ids.is_empty():
			check(main.victory_laser.scene_index == landscape, "Warning preserves the landscape")
			warning_ids = visible_pass_ids()
	)
	root.get_node("EventBus").infinite_loop_detected.connect(func(_event):
		confirmed = true
		opening_ids = visible_pass_ids()
	)
	reader.step_started.connect(func(_coord):
		if confirmed and not resumed:
			resumed = true
			check(visible_pass_ids().is_empty(), "Postprocessing is idle at the first resumed visit")
	)
	main.game_manager.start_battle()
	var deadline := Time.get_ticks_msec() + 15000
	while not confirmed and Time.get_ticks_msec() < deadline:
		await process_frame
	check(main.victory_laser.scene_index == landscape, "An actual opening preserves the starting landscape")
	check(confirmed, "The natural three-slot cycle reaches the opening")
	check(warning_ids.size() == 1, "A single screen pass presents the warning polygon")
	check(opening_ids.size() == 1 and opening_ids == warning_ids, "Opening reuses the warning capture, rectangle and material")
	if confirmed:
		await create_timer(0.8).timeout
		check(visible_pass_ids() == opening_ids and not resumed, "The opening keeps its renderer while the reader is paused")
		if opening_ids.size() == 1:
			var material := instance_from_id(opening_ids[0][2]) as ShaderMaterial
			check(material != null and material.get_shader_parameter("core_visible") == true and material.get_shader_parameter("impact_active") == false,
				"The window for full-screen inversion outlasts the initial shake and follows the visible core")
		while not resumed and Time.get_ticks_msec() < deadline:
			await process_frame
	check(resumed, "The same battle resumes after the hole closes")
	while reader.is_running and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not reader.is_running and main.game_manager.current_phase == GameEnums.GamePhase.RESOLUTION, "The Reader releases the panel only after the discharge and round resolution")
	root.get_node("JuiceManager").register_grid_ui_slots({})
	root.get_node("EventBus").set_battle_references(null, null)
	main.queue_free()
	await process_frame
	await process_frame
	print("LOOP SCREEN: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
