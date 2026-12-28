extends "res://tests/test_rune_interactions.gd"
## Real mouse motion, tooltip ownership and handoff to the production Reader.

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		push_error("Use tools/run_tests.py to isolate saves")
		quit(1)
		return
	capture = "--capture" in OS.get_cmdline_user_args()
	EffectLogger.enabled = false
	viewport = SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	main = load("res://scenes/main.tscn").instantiate()
	viewport.add_child(main)
	current_scene = viewport
	await settle()
	main._on_view_panel_requested()
	await settle()
	var entity: Node = main.get_node("UI/GameUI/PanelInscription/CrystalEntity")
	var light: Node = entity.get_node("../ReaderLight")
	var tips: TooltipManager = main.get_node("UI/TooltipManager")
	var layer: CanvasLayer = main.get_node("UI")
	var rest := layer.offset
	var a := Vector2i(1, 0)
	var b := Vector2i(2, 0)
	for coord in main.grid_ui_slots:
		main.grid_manager.remove_rune(coord)
	for coord in [a, b]:
		check(main.grid_manager.place_rune(load("res://resources/runes/common/rune_gota.tres"), coord), "Place a copy of Gota")
	await settle()
	await move_mouse(Vector2(66, 110))
	await create_timer(2.45, false).timeout
	check(entity.shadow.mode == "idle", "A brief hover does not summon the hand")
	await move_mouse(Vector2(68, 108))
	await create_timer(1.22, false).timeout
	check(entity.shadow.mode == "hand" and not tips.panel.visible, "The hand follows continuous hover across the same crystal")
	await snap("crystal-hand")
	await move_mouse(Vector2(145, 95))
	check(entity.shadow.mode == "idle", "Leaving the crystal dismisses the hand")
	var first: RuneUI = main.grid_ui_slots[a].rune_ui
	var second: RuneUI = main.grid_ui_slots[b].rune_ui
	await move_mouse(center(first))
	var key := tips.inspection_key()
	check(not key.is_empty() and tips.inspected_rune == first.rune_instance, "First real tooltip opens")
	await create_timer(2.8, false).timeout
	await move_mouse(center(second))
	check(key != tips.inspection_key() and tips.inspected_rune == second.rune_instance, "Two copies with the same name have separate inspection timers")
	await create_timer(2.7, false).timeout
	check(entity.shadow.mode == "idle", "Hover time does not carry over to the next rune")
	await move_mouse(center(second) + Vector2(2, 0))
	await create_timer(3.0, false).timeout
	check(entity.shadow.mode == "eye" and tips.panel.is_visible_in_tree(), "Five seconds on one tooltip summon the eye without intercepting input")
	# The notebook is below the eye, unlike a plain tooltip off to its side.
	var to_page: Vector2 = entity.shadow.center.direction_to(entity.to_local(tips.panel.get_global_rect().get_center()))
	var glance: Vector2 = entity.shadow.gaze_direction
	check(glance.normalized().dot(to_page) > 0.95, "The eye looks at the visible notebook, including its vertical direction")
	await snap("crystal-eye")
	await create_timer(1.65, false).timeout
	glance = entity.shadow.gaze_direction
	check(entity.shadow.mode == "eye" and glance.is_zero_approx(), "The open eye looks back at the player without closing the notebook")
	await snap("crystal-eye-player")
	await create_timer(1.65, false).timeout
	glance = entity.shadow.gaze_direction
	check(glance.normalized().dot(to_page) > 0.95, "The eye returns to the same tooltip without waiting another five seconds")
	var page_rect := tips.panel.get_global_rect()
	var shift := InputEventKey.new()
	shift.keycode = KEY_SHIFT
	shift.pressed = true
	viewport.push_input(shift, true)
	await create_timer(0.6, false).timeout
	var eye_position: Vector2 = entity.to_global(entity.shadow.center)
	var expanded := tips.panel.get_global_rect()
	check(tips.panel.get_global_rect() == page_rect and entity.shadow.mode == "eye" and not expanded.has_point(eye_position), "Shift leaves the open notebook intact and keeps the eye on the exposed crystal")
	check(entity.shadow.gaze_direction.dot(eye_position.direction_to(expanded.get_center())) > 0.95, "The same eye tracks the same page")
	await snap("crystal-eye-expanded")
	shift = shift.duplicate()
	shift.pressed = false
	viewport.push_input(shift, true)
	await move_mouse(Vector2(547, 128))
	check(entity.shadow.mode == "idle" and tips.inspection_key().is_empty(), "Closing the tooltip stops observation")
	var visits: Array[Vector2i] = []
	main.reader.step_started.connect(func(coord):
		if coord in [a, b]:
			visits.append(coord)
	)
	main.reader.reading_pace = null
	main.reader.step_delay = 0.3
	await button(true)
	await button(false)
	check(entity.phase == entity.Phase.LEAVING and visits.is_empty() and not light.orb.visible, "The first empty socket does not steal the release")
	await create_timer(0.42, false).timeout
	await snap("crystal-release")
	main.reader.stop_sequence()
	await settle()
	check(entity.phase == entity.Phase.INSIDE and layer.offset == rest and visits.is_empty(), "Cancelling a shake restores the canvas and entity without a contact")
	# stop_sequence retires its ledger. Open a fresh round, as the game manager does.
	var bus := root.get_node("EventBus")
	bus.begin_battle(1)
	bus.begin_panel(0)
	main.reader.start_sequence()
	var deadline := Time.get_ticks_msec() + 10000
	while visits.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(visits == [a] and light.orb.visible and entity.phase == entity.Phase.READING and layer.offset == rest, "Exactly one light arrives at the first occupied socket")
	await snap("crystal-reading")
	while not light.crystal.visible and Time.get_ticks_msec() < deadline:
		await process_frame
	check(light.absorbing and light.crystal.visible and visits == [a, b] and entity.phase == entity.Phase.READING, "Both notes precede the existing crystal absorption")
	await snap("crystal-absorption")
	while entity.phase != entity.Phase.INSIDE and Time.get_ticks_msec() < deadline:
		await process_frame
	check(entity.phase == entity.Phase.INSIDE and not light.orb.visible and not light.absorbing and layer.offset == rest, "After absorption only the resident entity remains")
	main.queue_free()
	await settle()
	print("CRYSTAL ENTITY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
