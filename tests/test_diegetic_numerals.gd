extends "res://tests/test_rune_interactions.gd"

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	capture = "--capture" in OS.get_cmdline_user_args()
	EffectLogger.enabled = false
	main = load("res://scenes/main.tscn").instantiate()
	viewport = SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var host := SubViewportContainer.new()
	host.size = Vector2(640, 360)
	root.size = Vector2i(640, 360)
	root.add_child(host)
	host.add_child(viewport)
	viewport.add_child(main)
	current_scene = host
	await settle()
	main._on_view_panel_requested()
	await settle()
	var stone: DiegeticNumerals = main.score_label
	var crystal: DiegeticNumerals = main.target_value_label
	var gm: GameManager = main.game_manager
	check(stone.digits.is_empty(), "Starting the first round clears the stone")
	check(crystal.digits == str(gm.current_target_score), "Crystal shows the actual planning target")
	main.reader.score_updated.emit(-1)
	check(stone.digits.is_empty(), "Stale reader totals cannot engrave during planning")
	main._on_enter_shop_pressed()
	main._on_view_panel_requested()
	check(stone.digits.is_empty(), "Returning from shop preserves the empty inscription")
	for coord in main.grid_ui_slots:
		main.grid_manager.remove_rune(coord)
	var fire: RuneData = load("res://resources/runes/common/rune_labareda.tres")
	main.grid_manager.place_rune(fire, Vector2i(1, 0))
	main.grid_manager.place_rune(fire, Vector2i(2, 0))
	await settle()
	await snap("numerals-planning")
	if capture:
		# Offscreen rendering polls the desktop cursor. Replay the activator action.
		gm.start_battle()
	else:
		var sprite: Sprite2D = main.activator_node.get_node("Sprite2D")
		var hit := sprite.get_rect().position + Vector2(sprite.texture.get_image().get_used_rect().get_center())
		var motion := InputEventMouseMotion.new()
		motion.position = sprite.to_global(hit)
		motion.global_position = motion.position
		Input.parse_input_event(motion)
		await settle()
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = motion.position
		click.global_position = click.position
		click.pressed = true
		Input.parse_input_event(click)
		await settle()
		click.pressed = false
		Input.parse_input_event(click)
	check(gm.current_phase == GameEnums.GamePhase.BATTLE, "Activator starts the round")
	check(stone.digits == "0", "Firing before the first scoring rune engraves zero")
	var units := stone.glyph_rect(0)
	var seen: Array[String] = []
	var frame := 0
	while gm.current_phase == GameEnums.GamePhase.BATTLE and frame < 1800:
		if not stone.digits in seen:
			seen.append(stone.digits)
			check(stone.glyph_rect(stone.digits.length() - 1) == units,
				"Units stay in the same engraved column as the Reader reaches " + stone.digits)
		if capture and frame < 150:
			await snap("numerals-run-%03d" % frame)
		else:
			await process_frame
		frame += 1
	check("100" in seen and "300" in seen, "Both Labareda activations reach the engraved digits with their resonance bonus")
	check(gm.current_phase == GameEnums.GamePhase.RESOLUTION, "Scoring sequence reaches resolution")
	if gm._result_screen:
		gm._result_screen.continue_pressed.emit()
	await settle()
	check(gm.current_level == 2 and stone.digits.is_empty(), "Next round erases the previous score")
	check(crystal.digits == str(gm.current_target_score), "Second planning phase uses the new crystal target")
	await snap("numerals-next-round")
	check_column_positions(stone, crystal, units)
	if capture:
		await create_timer(0.5).timeout
		await snap("numerals-int64")
	stone.set_value(1208)
	# Interrupt late in the first cut; its completion must not settle the new one.
	stone._process(0.36)
	stone.set_value(1209)
	stone._process(0.09)
	check(stone.digits == "1209" and stone.is_processing(), "An interrupted cut keeps engraving the new digit")
	stone.set_value(-1210)
	await create_timer(0.5).timeout
	check(stone.digits == "-1210" and not stone.is_processing(), "Rapid signed changes settle on the newest total")
	stone.set_value(1)
	stone.clear_value()
	await settle()
	check(stone.digits.is_empty() and not stone.is_processing(), "Erasure cancels an unfinished cut")
	print("%d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func check_column_positions(stone: DiegeticNumerals, crystal: DiegeticNumerals, units: Rect2) -> void:
	var board_midpoint: float = main.grid_container.get_global_rect().get_center().x
	var units_center := stone.global_position.x + units.get_center().x
	check(absf(units_center - board_midpoint) <= units.size.x,
		"The stone's units column sits near the middle of the board")
	check(absf(units.get_center().y - stone.size.y * 0.5) <= 0.5,
		"A single engraved line is vertically centered on the stone")
	stone.set_value(1000)
	var tens := stone.glyph_rect(2)
	stone.set_value(70)
	check(stone.glyph_rect(1) == units and stone.glyph_rect(0) == tens,
		"Shortening the score preserves units and tens")
	stone.set_value(-70)
	check(stone.glyph_rect(2) == units and stone.glyph_rect(1) == tens and stone.glyph_rect(0).end.x == tens.position.x,
		"The minus sign occupies the next free column left of the magnitude")
	stone.set_value(12345678901)
	var low_places: Array[Rect2] = []
	for i in stone.digits.length():
		low_places.append(stone.glyph_rect(i))
	stone.set_value(-9223372036854775807 - 1)
	var prefix_length := stone.digits.length() - low_places.size()
	var fixed_places := true
	for i in low_places.size():
		fixed_places = fixed_places and low_places[i].position.x == stone.glyph_rect(prefix_length + i).position.x
	check(fixed_places, "Overflow adds higher places without moving any existing column")
	check(stone.digits == "-9223372036854775808", "The largest signed magnitude keeps every digit and sign")
	var first := stone.glyph_rect(0)
	var last := stone.glyph_rect(stone.digits.length() - 1)
	check(first.position.y < last.position.y and last.position.x == units.position.x,
		"Higher places appear above the units row in reading order")
	check(absf(first.merge(last).get_center().y - stone.size.y * 0.5) <= 0.5,
		"The block of two engraved lines is vertically centered on the stone")
	var readable := true
	var surface := Rect2(Vector2.ZERO, stone.size)
	for i in stone.digits.length():
		var rect := stone.glyph_rect(i)
		readable = readable and surface.encloses(rect)
		if i > 0:
			var previous := stone.glyph_rect(i - 1)
			readable = readable and (rect.position.y > previous.position.y or rect.position.x >= previous.end.x)
	check(readable, "All glyphs fit within the stone, left to right and top to bottom")
	var target_span := crystal.glyph_rect(0).merge(crystal.glyph_rect(crystal.digits.length() - 1))
	check(absf(target_span.get_center().x - crystal.size.x * 0.5) <= 0.5, "The crystal target stays centered")
