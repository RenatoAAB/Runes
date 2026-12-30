extends SceneTree
## Follow each lesson with real Godot mouse events. The optional captures are
## for visual review; assertions use model events, input results and UI state.
var lessons: GDScript
const Ink := preload("res://scripts/ui/keyword_ink.gd")
const Objective := preload("res://scripts/practice/practice_objective.gd")
var checks := 0
var failures := 0
var runs_started := 0
var runs_ended := 0
var room
var input_view: Viewport
var pointer := Vector2.ZERO
var capture := false
var cases: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	cases.append({"case": message, "pass": ok})
	if not ok:
		failures += 1
		push_error(message)

func settle() -> void:
	for frame in 3:
		await process_frame

func move(point: Vector2, down := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = point - pointer
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	pointer = point
	input_view.push_input(event, true)
	await settle()

func press(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pointer
	event.global_position = pointer
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	input_view.push_input(event, true)
	await settle()

func key(code: Key, down := true, repeat := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = repeat
	input_view.push_input(event, true)
	await settle()

func pos(control: Control, local := Vector2.INF) -> Vector2:
	var where := control.get_global_transform_with_canvas() * (control.size * 0.5 if local == Vector2.INF else local)
	if room and is_instance_valid(room) and control.get_viewport() == room.display:
		where = room.get_node("Layout").get_global_transform_with_canvas() * where
	return where

func click(control: Control, local := Vector2.INF) -> void:
	if not control:
		check(false, "Requested control is present")
		return
	await move(pos(control, local))
	await press(true)
	await press(false)
	await create_timer(0.13).timeout

func drag(from: Control, to: Control, local := Vector2.INF) -> void:
	if not from or not to:
		check(false, "Both ends of the guided drag exist")
		return
	await move(pos(from))
	await press(true)
	await move(pointer + Vector2(14, 0), true)
	await move(pos(to, local), true)
	await press(false)
	await create_timer(0.13).timeout

func snap(id: String) -> void:
	if capture:
		await RenderingServer.frame_post_draw
		input_view.get_texture().get_image().save_png("res://tests/practice-" + id + ".png")


func opaque(control: Control) -> Vector2:
	var center := control.size * 0.5
	var best := Vector2.INF
	var distance := INF
	for y in int(control.size.y):
		for x in int(control.size.x):
			var point := Vector2(x + 0.5, y + 0.5)
			if center.distance_squared_to(point) < distance and control._has_point(point):
				best = point
				distance = center.distance_squared_to(point)
	return best

func rows(done: int) -> void:
	var list: VBoxContainer = room.journal.rows
	check(list.get_child_count() == room.lesson.steps.size(), "The paper lists one row per outcome in " + str(room.lesson.title))
	for i in list.get_child_count():
		var row := list.get_child(i) as Objective
		var state := Objective.State.DONE if i < done else (Objective.State.CURRENT if i == done else Objective.State.PENDING)
		check(row.state == state and row.get_parsed_text() == room.lesson.steps[i][0] and not row.accessibility_name.is_empty(), "Printed outcome %d records what the player did in %s" % [i, room.lesson.title])

func board_click(point: Vector2) -> void:
	await click(room.board.get_node("UI/GameUI"), point)

func check_prompt(goal: String, index: int) -> void:
	check(not paused and room.intro.index == index and room.goal() == goal, "Panel %d is ready for %s" % [index + 1, goal])
	check(not room.journal.heading.is_visible_in_tree() and not room.journal.rows.is_visible_in_tree(), "The introductory prompt replaces the heading and rows on panel %d" % (index + 1))
	check(not room.board.target_value_label.is_visible_in_tree() and not room.hint.is_visible_in_tree() and not room.action.is_visible_in_tree(), "No round target, hint or reading shortcut before completing panel %d" % (index + 1))
	check(room.journal.note.is_visible_in_tree() and not room.journal.note.get_parsed_text().strip_edges().is_empty(), "A current instruction is visible for " + goal)


func check_locked(reason: String) -> void:
	await board_click(Vector2(549, 129))
	check(not room.board.reader.is_running and room.game.current_phase == GameEnums.GamePhase.PLANNING, "The disc stays locked " + reason)
	await board_click(Vector2(25, 343))
	check(not room.board.shop_ui.is_visible_in_tree(), "The shop stays closed " + reason)


func inspect_rune(slot: SlotUI, id: String) -> void:
	if not slot or not slot.rune_ui:
		check(false, "The guided rune is present: " + id)
		return
	var target: RuneInstance = slot.rune_ui.rune_instance
	var tooltip: TooltipManager = room.board.get_node("UI/TooltipManager")
	await move(pos(slot))
	await create_timer(0.5).timeout
	check(target.data.id == id and tooltip.inspected_rune == target and tooltip.notebook.is_visible_in_tree(), "A sustained hover shows the actual notebook for " + id)


func enter_panel(exercise_errors := false) -> void:
	check_prompt("inspect", 0)
	check(room.stats.get_money() == 3 and room.targets.bag("chuva") != null and room.board.grid_manager.get_slot(lessons.A).is_empty(), "The new board starts with Chuva in the bag and three Mana")
	if exercise_errors:
		await snap("01-chuva-inicio")
		await check_locked("before inspecting Chuva")
	await inspect_rune(room.targets.bag("chuva"), "chuva")
	check_prompt("place", 0)
	check(room.marks.linked and room.marks.boxes.size() == 2, "The bag and Chuva's destination are linked")
	if exercise_errors:
		await snap("01-chuva-ficha-bolsa")
		await check_locked("before placing Chuva")
		await snap("01-chuva-arrastar")
		await drag(room.targets.bag("chuva"), room.board.get_node("UI/GameUI"), Vector2(470, 285))
		check(room.goal() == "place" and room.targets.bag("chuva") != null, "Dropping outside the board leaves the rune in the bag and the prompt active")
		await drag(room.targets.bag("chuva"), room.targets.cell_at(lessons.B))
		check(room.goal() == "place" and room.targets.rune_at("chuva") == lessons.B, "Dropping Chuva beside the intended cell does not unlock the disc")
		await check_locked("after dropping on the wrong cell")
		await snap("01-chuva-corrigir")
		await drag(room.targets.cell_at(lessons.B), room.targets.cell_at(lessons.A))
	else:
		await drag(room.targets.bag("chuva"), room.targets.cell_at(lessons.A))
	check_prompt("read_panel", 0)
	check(room.targets.rune_at("chuva") == lessons.A and room.targets.bag("chuva") == null, "Chuva now occupies the first cell")
	await move(pos(room.board.get_node("UI/GameUI"), Vector2(470, 285)))
	if exercise_errors:
		await snap("01-chuva-disco")


func advance_panel(index: int, next_goal: String) -> void:
	check(room.goal() == "next_panel" and not room.completed.has(0) and room.action.is_visible_in_tree() and room.action.text == "Avançar", "Only the current panel is complete before panel %d" % (index + 1))
	await snap("%02d-resultado" % index)
	await click(room.action)
	await settle()
	check_prompt(next_goal, index)
	await snap("%02d-inicio" % (index + 1))


func place_rune(id: String, coord: Vector2i, index: int) -> void:
	await drag(room.targets.bag(id), room.targets.cell_at(coord))
	check(room.targets.rune_at(id) == coord and room.targets.bag(id) == null, "The player placed " + id)
	check_prompt("read_panel", index)
	await move(pos(room.board.get_node("UI/GameUI"), Vector2(470, 285)))
	await snap("%02d-disco" % (index + 1))


func exercise_elements() -> void:
	await check_locked("on the element board")
	var cells := [lessons.E, lessons.I, lessons.A, lessons.G, lessons.C]
	var ids := ["rocha", "tempo", "queimadura", "brisa", "chuva"]
	for i in cells.size():
		await inspect_rune(room.targets.cell_at(cells[i]), ids[i])
		check(room.intro.seen.size() == i + 1 and room.intro.seen.has(ids[i]), "A distinct inspected rune counts once: " + ids[i])
		await snap("02-elemento-" + ids[i])
		if i < cells.size() - 1:
			check(room.goal() == "elements" and not room.action.is_visible_in_tree(), "Visiting only %d of five elements cannot finish the panel" % (i + 1))
		if i == 0:
			await move(pos(room.board.get_node("UI/GameUI"), Vector2(470, 285)))
			await inspect_rune(room.targets.cell_at(cells[i]), ids[i])
			check(room.intro.seen.size() == 1, "Reopening the same notebook cannot replace a different element")
	await move(pos(room.board.get_node("UI/GameUI"), Vector2(470, 285)))
	check(not room.board.reader.is_running and room.goal() == "next_panel", "All five notebooks finish the panel without a reading")


func exercise_intro(index: VBoxContainer) -> void:
	await enter_panel(true)
	await click(room.journal.index_button)
	check(room.index_open and room.journal.back_button.is_visible_in_tree(), "Lesson navigation stays on its own page")
	await snap("indice-curto")
	await click(index.get_child(0))
	check(not room.index_open and room.goal() == "read_panel" and room.targets.rune_at("chuva") == lessons.A, "Returning from the index preserves the setup")
	await start_reader()
	check(await play_reading(true) == ["Mana"], "Chuva stops only to show its Mana deposit")
	check(room.stats.get_money() == 4 and room.board.money_label.amount == 4 and room.journal.note.get_parsed_text().contains("4"), "Chuva grants exactly one Mana after the light reaches D")
	await check_locked("after completing the first panel")
	await click(room.journal.index_button)
	await click(room.journal.close_button)
	check(room.journal.note.is_visible_in_tree() and room.goal() == "next_panel" and room.stats.get_money() == 4, "The first result survives an index visit without a second credit")
	await advance_panel(1, "elements")
	await exercise_elements()

	await advance_panel(2, "place")
	check(room.targets.rune_at("labareda") == lessons.A, "Labareda is already in the first cell")
	await place_rune("queimadura", lessons.B, 2)
	# The fixed rune is still movable. Readiness must follow its live position.
	await drag(room.targets.cell_at(lessons.A), room.targets.cell_at(lessons.G))
	check(room.goal() == "place" and room.targets.rune_at("labareda") == lessons.G, "Moving a preset rune revokes readiness")
	await check_locked("while the original Labareda is misplaced")
	await drag(room.targets.cell_at(lessons.G), room.targets.cell_at(lessons.A))
	check_prompt("read_panel", 2)
	await start_reader()
	check(await play_reading() == ["Vizinhança"], "One adjacent fire rune produces one neighbour explanation")

	await advance_panel(3, "place")
	check(room.targets.rune_at("calor") == lessons.A, "Aquecimento precedes Incêndio")
	await place_rune("incendio", lessons.B, 3)
	await start_reader()
	check(await play_reading() == ["2 de Calor", "Pontos de Incêndio"], "Stored heat is shown before the multiplied result")
	check(room.board.reader.total_score == 200, "One neighbouring fire rune and two heat yield 200")

	await advance_panel(4, "place")
	check(room.stats.get_money() == 3 and not room.board.grid_manager.get_slot(lessons.F).slot.has_specific_residue("mana_anomaly"), "The anomaly board starts with fresh Mana and no planted mark")
	await place_rune("borbulhar", lessons.C, 4)
	await start_reader()
	check(await play_reading() == ["Anomalia", "Saldo de Mana"], "Borbulhar shows the deposit and subsequent debit separately")
	check(room.stats.get_money() == 2, "The anomaly consumes one Mana only once")

	await advance_panel(5, "place")
	check(room.targets.rune_at("fluxo") == lessons.A and room.targets.rune_at("queimadura") == lessons.B, "Fluxo and Queimadura precede Brisa")
	await place_rune("brisa", lessons.C, 5)
	await start_reader()
	check(await play_reading() == ["Recuo"], "The repeat activation explains the rewind once")
	check(room.board.reader.total_score == 400 and room.journal.note.get_parsed_text().contains("400") and room.goal() == "" and room.completed.has(0) and room.action.text == "Próxima", "The sixth panel finishes the chapter at 400 points")
	await snap("06-resultado")

func start_reader() -> void:
	room.board.reader.step_delay = 0.12
	room.board.reader.relic_step_delay = 0.03
	await board_click(Vector2(549, 129))
	check(room.board.reader.is_running, "The production activator starts a reading")

func play_reading(inspect_crystal := false) -> Array[String]:
	var seen: Array[String] = []
	var light = room.board.get_node("UI/GameUI/PanelInscription/ReaderLight")
	var checked_crystal := false
	var limit := Time.get_ticks_msec() + 20000
	while room.board.reader.is_running and Time.get_ticks_msec() < limit:
		if paused and room.journal.continue_button.is_visible_in_tree():
			var caption: String = room.marks.caption
			seen.append(caption)
			check(room.marks.shade.is_visible_in_tree() and not room.marks.boxes.is_empty(), "The live finding lights its controls: " + caption)
			check(not room.journal.note.text.is_empty() and room.journal.annotation.is_visible_in_tree(), "The explanation is readable at " + caption)
			if room.lesson_index == 0:
				check(not room.hint.is_visible_in_tree() and not room.board.target_value_label.is_visible_in_tree(), "The guided reading keeps the target and hint out of view at " + caption)
				await snap("%02d-pausa-%d" % [room.intro.index + 1, seen.size()])
			if caption == "Mana":
				var explanation: String = room.journal.note.get_parsed_text()
				check(explanation.contains("1 de Mana") and not explanation.to_lower().contains("gota"), "The first demonstration names the resource that Chuva produces")
				check(room.journal.note.text.contains("[mana_residue_fx]") and room.marks.accessibility_name == "Mana" and room.marks.get_child_count() == 1, "The light and the note identify the same keyword")
				var before: int = room.board.reader.current_index
				var money: int = room.stats.get_money()
				await create_timer(1.25).timeout
				check(paused and before == room.board.reader.current_index and money == room.stats.get_money(), "Game time and mana hold without a manual pause")
				check(money == 3 and room.game.current_phase == GameEnums.GamePhase.BATTLE and not room.completed.has(0), "Chuva's deposit pauses the live reading before awarding Mana")
				check(room.marks.boxes.has(room.targets.rect(room.targets.cell_at(lessons.D))) and room.board.grid_manager.get_slot(lessons.D).slot.has_specific_residue("mana_residue"), "The light points to Mana on the actual socket")
				await move(pos(room.targets.cell_at(lessons.A)))
				var notebook: TooltipManager = room.board.get_node("UI/TooltipManager")
				check(paused and notebook.inspected_rune == room.board.grid_manager.get_slot(lessons.A).rune and notebook.notebook.is_visible_in_tree(), "Hover can open Chuva's native notebook during the automatic hold")
				var rule := notebook.label.get_parsed_text()
				check(rule.contains("Mana") and rule.contains("abaixo") and not rule.contains("[mana_residue_fx]"), "The paper names the Mana placement without showing formatting tags")
				await snap("ficha-chuva")
				await key(KEY_SHIFT)
				check(notebook.label.get_parsed_text() == rule and not rule.contains("[color"), "Shift never replaces the handwritten rule")
				check(notebook.notebook.is_visible_in_tree() and room.marks.caption == caption, "The sheet and spotlight stay in place")
				await key(KEY_SHIFT, false)
				await move(pos(room.board.get_node("UI/GameUI"), Vector2(470, 285)))
				await click(room.journal.index_button)
				check(paused and room.index_open, "Browsing the index preserves an automatic hold")
				check(room.journal.book.get_theme_stylebox("panel") == Ink.surface() and not room.journal.book.has_node("Body/Format"), "The index uses the same book, with no format selection")
				await click(room.journal.close_button)
				check(paused and room.marks.caption == caption and room.journal.continue_button.is_visible_in_tree(), "The same explanation returns from the index")
				await snap("mana-pausada")
				# Click on the activator beneath the veil. Acknowledging must not activate it again.
				await board_click(Vector2(549, 129))
			else:
				var gauge = room.board.get_node("UI/GameUI/HeatPressure")
				if caption == "Anomalia":
					check(room.board.grid_manager.get_slot(lessons.F).slot.has_specific_residue("mana_anomaly") and room.stats.get_money() == 3, "Borbulhar deposits the anomaly in a future cell before the debit")
					check(room.journal.note.get_parsed_text().contains("Borbulhar") and room.marks.boxes.has(room.targets.rect(room.targets.cell_at(lessons.F))), "The deposit names its source and lights the marked cell")
					await snap("origem-anomalia")
				if caption == "Vizinhança":
					var explanation: String = room.journal.note.get_parsed_text()
					check(room.board.reader.total_score == 100 and explanation.contains("100") and explanation.contains("Queimadura"), "Labareda explains the hundred points from its neighbour Queimadura")
					check(room.targets.rune_at("labareda") == lessons.A and room.targets.rune_at("queimadura") == lessons.B, "The fire neighbours are adjacent during the explanation")
				if caption == "2 de Calor":
					check(gauge.heat == 2 and room.board.reader.battle_context.heat == 2 and gauge.fill_level > 0.0 and room.board.reader.total_score == 0, "The meter holds two heat before Incêndio scores")
					check(room.journal.note.get_parsed_text().contains("2") and room.journal.note.get_parsed_text().contains("Calor"), "The instruction describes the heat actually stored")
				if caption == "Saldo de Mana":
					check(room.stats.get_money() == 2 and room.journal.note.get_parsed_text().contains("3 para 2") and not room.board.grid_manager.get_slot(lessons.F).slot.has_specific_residue("mana_anomaly"), "The deposited anomaly disappears when its debit takes the balance from three to two")
					check(room.journal.note.text.contains("[mana_anomaly_fx]") and room.journal.note.text.contains("[mana_residue_fx]"), "Anomaly and Mana remain distinct in the same explanation")
					check(room.board.money_label.amount == 2 and room.board.money_label.readout.visible, "The Mana debit makes the pouch balance readable without hovering")
					await snap("anomalia")
				if caption == "Pontos de Incêndio":
					check(gauge.heat == 0 and is_zero_approx(gauge.fill_level) and room.board.reader.total_score == 200 and room.journal.note.get_parsed_text().contains("100 × 2 = 200"), "Incêndio spends two heat to double the actual base")
					var score: DiegeticNumerals = room.board.score_label
					var last_digit := score.get_global_transform_with_canvas() * score.glyph_rect(score.digits.length() - 1).get_center()
					check(room.marks.boxes.back().has_point(last_digit), "The highlight follows the live score through the units digit")
					check(room.board.score_label.digits == str(room.board.reader.total_score) and not room.board.score_label.is_processing(), "The held inscription has finished engraving the actual score")
					await snap("calor-pausado")
				if caption == "Recuo":
					check(room.reading.rewound and room.board.reader.total_score == 400, "Brisa sends the reader back for Queimadura's second activation")
					check(room.journal.note.get_parsed_text().contains("Brisa"), "The rewind explanation identifies Brisa")
				if caption == "Subtotal do painel":
					var socket: SlotUI = room.board.relic_slots_container.get_child(0)
					check(socket.item_ui.item_data == room.INFERNO and room.marks.boxes.has(room.targets.rect(socket)) and room.reading.relic_factor > 1, "The light follows the support that actually displays the equipped relic")
					await snap("reliquia-pausada")
				await click(room.journal.continue_button)
			if seen.size() > 8:
				check(false, "A fresh click acknowledges one explanation")
				break
		elif inspect_crystal and not checked_crystal and light.crystal.visible and light.crystal.frame >= 20:
			checked_crystal = true
			var area: Rect2 = light.crystal.get_global_transform_with_canvas() * light.crystal.get_rect()
			check(not area.intersects(room.journal.page.get_global_rect()), "The discharge leaves the whole paper readable")
			await key(KEY_P)
			var frame: int = light.crystal.frame
			await create_timer(0.3).timeout
			check(paused and frame == light.crystal.frame and not room.journal.continue_button.visible, "A manual crystal pause retains its frame and its own controls")
			await key(KEY_P)
		else:
			await process_frame
	await settle()
	check(not room.board.reader.is_running and not paused and room.game.current_phase == GameEnums.GamePhase.PLANNING, "The same pass finishes and returns control to the player")
	if inspect_crystal:
		check(checked_crystal, "The practice reading presented the native crystal")
	return seen

func next_lesson() -> void:
	check(room.completed.has(room.lesson_index) and room.goal() == "" and room.action.is_visible_in_tree(), "The next lesson is available after completing " + str(room.lesson.title))
	await click(room.action)
	await settle()

func right_click(control: Control, point := Vector2.INF) -> void:
	await move(pos(control, point))
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pointer
		event.global_position = pointer
		event.button_index = MOUSE_BUTTON_RIGHT
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
		event.pressed = down
		input_view.push_input(event, true)
		await settle()


func wheel_page(button: MouseButton, wait_for_turn := true) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pointer
		event.global_position = pointer
		event.button_index = button
		event.pressed = down
		input_view.push_input(event, true)
	if wait_for_turn:
		await create_timer(0.36).timeout


func inspect_grimoire(reader, index: int) -> void:
	var entries: Array = load("res://scripts/ui/grimoire_catalog.gd").RUNES[index]
	var paper = reader._pages[reader._active]
	check(not paper._left.visible, "Opening starts with its illustration")
	for i in entries.size():
		var icon: TextureRect = paper._portraits[i]
		await move(pos(reader, icon.position + icon.size * 0.5))
		check(reader.inspecting == i and paper._left.visible and paper._left.header.get_parsed_text() == paper._cards[i].title, "Hover shows the corresponding rune entry")
	await move(pos(reader, Vector2(181, 91)))
	check(reader.inspecting == -1 and not paper._left.visible, "Leaving the list restores the introduction")
	if index == 0:
		await wheel_page(MOUSE_BUTTON_WHEEL_UP)
		check(reader.spread == 0, "No previous page at the opening")
	var last := ceili(entries.size() * 0.5)
	for leaf in range(1, last + 1):
		await wheel_page(MOUSE_BUTTON_WHEEL_DOWN)
		paper = reader._pages[reader._active]
		var first := (leaf - 1) * 2
		check(reader.spread == leaf and paper._left.visible and paper._left.header.get_parsed_text() == paper._cards[first].title, "Wheel advances to the expected rune pair")
		check(paper._right.visible == (first + 1 < entries.size()), "Unused last page is empty")
	await wheel_page(MOUSE_BUTTON_WHEEL_DOWN)
	check(reader.spread == last, "End does not wrap")
	for leaf in last:
		await wheel_page(MOUSE_BUTTON_WHEEL_UP)
	check(reader.spread == 0 and reader.inspecting == -1, "Reverse turns restore the opening")
	if index == 0:
		await wheel_page(MOUSE_BUTTON_WHEEL_DOWN, false)
		await settle()
		check(reader._direction != 0, "A wheel step begins a turn")
		await key(KEY_ESCAPE)
		await key(KEY_ESCAPE, false)
		await create_timer(0.36).timeout
		check(not reader.visible and reader.book == -1, "Closing mid-turn cancels pending ink")
		await right_click(reader.get_parent().get_node("Book0"))
		await create_timer(0.35).timeout
		check(reader.visible and reader.spread == 0, "Reopened book starts on the first spread")


func enter_practice() -> bool:
	const PRACTICE := "res://scenes/practice/practice_room.tscn"
	if change_scene_to_file(PRACTICE) != OK:
		check(false, "The standalone practice scene loads")
		return false
	await scene_changed
	await settle()
	var arrived := current_scene != null and current_scene.scene_file_path == PRACTICE
	check(arrived, "Direct entry opens the practice room")
	return arrived


func dismiss_title() -> void:
	if current_scene.pause_menu.splash:
		check(current_scene.shelf._locked, "The title blocks clicks on the shelf")
		await key(KEY_ENTER)
		await key(KEY_ENTER, false)
		await create_timer(0.46, true).timeout
	check(not current_scene.pause_menu.splash and not current_scene.shelf._locked, "The shelf accepts input after the title fades")


func enter_from_shelf(expected: String) -> bool:
	var menu = current_scene
	var shelf = menu.shelf
	check(shelf.visible and runs_started == 1, "Browsing books does not start a run")
	await click(shelf.get_node("Book0"))
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE, false)
	check(paused and menu.pause_menu.opened and shelf.choice().x == 0, "Pause retains the chosen book")
	if not paused or not menu.pause_menu.opened:
		return false
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE, false)
	check(not paused and not menu.pause_menu.opened, "Resume returns to the shelf")
	var reader = shelf.get_node("Reader")
	var passage = shelf.get_node("Passage")
	await right_click(shelf.get_node("Book5"))
	check(reader.visible and reader.book == 5 and shelf.choice().x == 5, "Right click selects and opens a different book")
	if not reader.visible:
		return false
	await right_click(reader)
	check(not reader.visible and passage.visible and shelf.visible and shelf.choice().x == 5, "Right click closes only the consultation")
	for index in 7:
		var cover := shelf.get_node("Book%d" % index) as Button
		await click(cover)
		await create_timer(0.35).timeout
		check(shelf.choice().x == index and runs_started == 1 and not reader.visible and passage.visible, "Left click only selects cover %d" % index)
		var world_before: int = shelf.choice().y
		await right_click(cover)
		check(reader.visible and reader.book == index and reader.spread == 0, "Right click opens the selected grimoire")
		await inspect_grimoire(reader, index)
		await key(KEY_ESCAPE)
		await key(KEY_ESCAPE, false)
		check(not reader.visible and passage.visible and shelf.choice() == Vector2i(index, world_before) and runs_started == 1, "Closing a book preserves the selection and the world")
	await right_click(shelf.get_node("Book2"))
	check(reader.book == 2 and shelf.choice().x == 2, "Consulting a different book updates the selection")
	await click(reader, Vector2(574, 160))
	check(not reader.visible and passage.visible and shelf.choice().x == 2, "Click outside returns to the chosen cover")
	await click(shelf.get_node("Book6"))
	var world: int = shelf.choice().y
	var arrivals := []
	var audio := root.get_node("SoundManager")
	var observe := func(id: StringName):
		if id == &"interest_band":
			arrivals.append(false)
		if id == &"run_open":
			arrivals.append(current_scene is MainController)
	audio.cue_played.connect(observe)
	await click(passage)
	var deadline := Time.get_ticks_msec() + 20000
	while (not current_scene or current_scene.scene_file_path != expected) and Time.get_ticks_msec() < deadline:
		await process_frame
	await settle()
	audio.cue_played.disconnect(observe)
	check(arrivals == [true], "One arrival cue on the new board, never over the shelf")
	var arrived := current_scene != null and current_scene.scene_file_path == expected
	check(arrived, "The passage opens " + expected)
	if arrived:
		var ids := []
		for item in current_scene.inventory_manager.slots:
			if item:
				ids.append(str(item.data.id))
		check(ids == ["fluxo", "gelo", "pressao", "nuvem"], "Invernal supplies its four starting runes in order")
		check(current_scene.victory_laser.scene_index == world, "The window previews the first landscape")
		check(not has_meta(&"grimoire_choice"), "The run consumed its selection")
	return arrived

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	lessons = load("res://scripts/practice/practice_lessons.gd")
	EffectLogger.enabled = false
	capture = "--capture" in OS.get_cmdline_user_args()
	input_view = root
	var bus := root.get_node("EventBus")
	var stats := root.get_node("Stats")
	bus.run_started.connect(func(_seed: int, _level: int): runs_started += 1)
	bus.run_ended.connect(func(_win: bool, _level: int): runs_ended += 1)
	var history: Dictionary = stats.history.duplicate(true)
	var old_run: Dictionary = stats.run.duplicate(true)
	var saved_history := FileAccess.get_sha256(stats.SAVE_PATH) if FileAccess.file_exists(stats.SAVE_PATH) else ""
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await settle()
	check(current_scene.pause_menu.splash != null, "A new session opens with the title")
	await snap("entrada")
	await dismiss_title()
	check(current_scene.shelf.visible and runs_started == 0, "The title leads to the shelf without starting a run")
	if not await enter_practice():
		finish()
		return
	await settle()
	room = current_scene
	if not room or not room.has_method("open_lesson"):
		check(false, "The practice room exposes its lesson API")
		finish()
		return
	var lighting := room.board.shop_ui.get_node("FountainArt/RoomLighting") as Node
	var shadow_deadline := Time.get_ticks_msec() + 5000
	while not lighting.shadows_ready and Time.get_ticks_msec() < shadow_deadline:
		await process_frame
	check(lighting.shadows_ready and lighting.water_receiver_mask != null and lighting.foreground_receiver_mask != null,
		"The board receives all shop masks after asynchronous preparation")
	check(room.goal() == "inspect" and room.intro.index == 0, "Practice opens the first Chuva inspection")
	check(room.pause_tab.get_class() == "Node", "The keyboard pause controller has no on-screen button")
	current_scene.free()
	var stage := SubViewport.new()
	stage.size = Vector2i(1280, 720) if capture else Vector2i(640, 360)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	current_scene = stage
	input_view = stage
	room = load("res://scenes/practice/practice_room.tscn").instantiate()
	stage.add_child(room)
	await settle()
	var audio := root.get_node("SoundManager")
	var heard: Array[StringName] = []
	var listen := func(id: StringName): heard.append(id)
	audio.cue_played.connect(listen)
	var was_enabled: bool = audio.sfx_enabled
	audio.sfx_enabled = false
	audio.play_cue(&"rotate")
	check(heard.is_empty(), "Disabling SFX silences gestures")
	audio.sfx_enabled = true
	for id in audio.Foley.VOICES:
		check(audio._sounds[id] is AudioStream and audio._sounds[id].get_length() > 0, "Playable cue for %s" % id)
	check(runs_started == 0 and audio._game_manager == room.game and audio._shop_manager == room.shop, "The room uses its own board, audio and economy")
	var index: VBoxContainer = room.journal.contents.get_node("List")
	check(index.get_child_count() == 5 and lessons.ALL.size() == 5, "The six starting boards occupy a single chapter in the index")
	await exercise_intro(index)
	if room.goal() != "":
		finish()
		return
	await next_lesson()

	var shop: ShopUI = room.board.shop_ui
	check(shop.visible and room.marks.linked and room.marks.boxes.size() == 2, "The source rune and the fountain are lit together")
	await drag(room.targets.bag("chuva"), shop.sell_area, opaque(shop.sell_area))
	rows(1)
	await click(shop.get_node("ElementPedestals/Repeat"))
	check(room.goal() == "pedestal" and room.journal.note.text.contains("neutro"), "The neutral pedestal gives corrective guidance")
	await click(room.hint)
	await move(pos(shop.get_node("ElementPedestals/Fire")))
	var tooltip: TooltipManager = room.board.get_node("UI/TooltipManager")
	var fire: Rect2 = room.targets.rect(shop.get_node("ElementPedestals/Fire"))
	check(room.journal.details_open and tooltip.panel == tooltip.notebook and tooltip.notebook.is_visible_in_tree() and not room.journal.annotation.get_global_rect().intersects(fire) and not tooltip.notebook.get_global_rect().intersects(fire), "The expanded hint and tooltip leave the fire pedestal clear")
	await snap("dica-pedestal")
	await click(room.hint)
	await click(shop.get_node("ElementPedestals/Fire"))
	check(tooltip.panel == tooltip.notebook and tooltip.notebook.is_visible_in_tree() and room.marks.boxes.size() == 3 and room.marks.boxes.all(func(box: Rect2) -> bool: return not box.intersects(tooltip.notebook.get_global_rect())), "The pedestal description leaves all three offers in sight")
	await snap("pedestal")
	var before: int = stats.get_money()
	await key(KEY_P)
	await click(shop.purchasable_runes_container.get_child(0))
	check(paused and stats.get_money() == before and room.goal() == "buy_rune", "Reading a manually paused shop cannot buy its rune")
	await key(KEY_P)
	await click(shop.purchasable_runes_container.get_child(0))
	rows(2)
	await next_lesson()

	shop = room.board.shop_ui
	await click(shop.get_node("PurchasableSlotsModifiers/SlotModifier"))
	rows(1)
	await click(room.action)
	check(not room.board.shop_ui.visible and room.goal() == "expand", "The footer takes the player back to the actual board")
	await drag(room.targets.bag("", ItemUI.ItemType.PIECE), room.targets.cell_at(Vector2i(4,4)))
	check(room.goal() == "expand" and room.targets.bag("", ItemUI.ItemType.PIECE) != null, "A rejected expansion preserves the piece and the objective")
	await drag(room.targets.bag("", ItemUI.ItemType.PIECE), room.targets.cell_at(Vector2i(3,0)))
	check(room.goal() == "install_mod", "A real expansion advances the gesture within the same printed row")
	await drag(room.targets.bag("", ItemUI.ItemType.MODIFIER), room.targets.cell_at(Vector2i.RIGHT))
	check(room.goal() == "install_mod" and room.journal.note.text.contains("Mova"), "A misplaced Igniter can be recovered by moving the fire rune")
	await drag(room.targets.cell_at(lessons.A), room.targets.cell_at(Vector2i.RIGHT))
	check(room.goal() == "fire_mod", "Matching fire and modifier enables the guided reading")
	room.board.reader.step_delay = 0.12
	await click(room.action)
	check(room.board.reader.is_running, "The reading shortcut starts the same reader as the disc")
	check(await play_reading() == ["Pontos com Igniter"], "One pause explains the actual modified points")
	rows(2)
	await click(room.board.enter_shop_button)
	shop = room.board.shop_ui
	await move(pos(shop.overclock_button, opaque(shop.overclock_button)))
	tooltip = room.board.get_node("UI/TooltipManager")
	check(tooltip.has_shop_action() and tooltip.header.get_parsed_text() == "Overclock", "The new practice board opens the furnace book")
	await snap("fornalha")
	await click(shop.overclock_button, opaque(shop.overclock_button))
	var extra_mod: SlotUI = shop.get_node("PurchasableSlotsModifiers/Extra")
	var extra_piece: SlotUI = shop.get_node("PurchasableSlotsPieces/Extra")
	check(paused and room.marks.caption == "Ofertas extras" and room.marks.boxes.size() == 2 and room.marks.boxes[0].has_point(room.targets.rect(extra_mod).get_center()) and room.marks.boxes[1].has_point(room.targets.rect(extra_piece).get_center()), "The lever holds on both interactive overclock offers")
	check(room.journal.continue_button.is_visible_in_tree() and not tooltip.has_shop_action(), "The held overclock note replaces the hover note and shows how to continue")
	await snap("ofertas-pausadas")
	before = stats.get_money()
	await click(shop.get_node("PurchasableSlotsModifiers/Extra"))
	check(not paused and stats.get_money() == before and room.shop.available_modifiers.any(func(m: SlotModifierData) -> bool: return m.is_anomalous), "A click on a lit offer only acknowledges the overclock explanation")
	rows(3)
	await next_lesson()

	shop = room.board.shop_ui
	await click(shop.relic_seal_button, opaque(shop.relic_seal_button))
	check(room.goal() == "buy_relic" and room.shop.relic_sealed, "The seal remains usable without adding a mandatory step")
	await click(shop.purchasable_relics_container.get_child(0))
	await click(shop.enter_panel_button)
	await drag(room.targets.bag("", ItemUI.ItemType.RELIC), room.board.relic_slots_container.get_child(1))
	rows(1)
	await start_reader()
	check(await play_reading() == ["Subtotal do painel"], "The post-crystal relic gets one automatic pause")
	check(room.journal.note.text.contains("200") and room.journal.note.text.contains(str(room.board.reader.total_score)), "The altar compares the actual subtotal and final score in one reading")
	rows(2)
	await next_lesson()

	check(room.board.inventory_manager.slots.all(func(rune): return not rune or rune.data.id != "the_machine"), "Free practice starts without The Machine in the bag")
	await snap("pratica-livre")
	check(room.goal() == "free" and not room.marks.shade.is_visible_in_tree(), "Free practice releases the guided light")
	rows(0)
	await click(room.board.enter_shop_button)
	check(room.board.shop_ui.visible, "Free play includes the native shop")
	var pouch_area: Rect2 = room.board.money_label.get_global_transform_with_canvas() * room.board.money_label.ink_bounds()
	var page_area: Rect2 = room.journal.page.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, room.journal.page.size)
	check(not pouch_area.intersects(page_area), "The open practice book leaves the Mana pouch accessible")
	await click(room.board.shop_ui.enter_panel_button)
	check(not room.board.shop_ui.visible, "The pouch leaves the return shortcut clickable")
	await start_reader()
	check((await play_reading()).is_empty() and room.journal.note.text.contains("novas ofertas"), "Free readings restock the shop without automatic holds or run results")

	for id in [&"objective_ink", &"practice_free", &"battle_start", &"mana_gain", &"drag_start", &"drop_success", &"drop_fail", &"sell_item", &"reroll", &"purchase_success", &"overclock", &"seal", &"relic_activate"]:
		check(id in heard, "Playing the lessons produces %s" % id)
	check(heard.count(&"sell_item") == 1 and heard.count(&"overclock") == 1, "One sound per sale and overclock")
	audio.cue_played.disconnect(listen)
	audio.sfx_enabled = was_enabled
	await exercise_navigation(stage)
	stats.save_history()
	var persisted := FileAccess.get_sha256(stats.SAVE_PATH) if FileAccess.file_exists(stats.SAVE_PATH) else ""
	check(persisted == saved_history, "Training preserves the save file")
	await click(room.journal.index_button)
	await click(room.journal.back_button)
	await settle()
	input_view = root
	check(not paused and stats.history == history and stats.run == old_run and runs_ended == 0 and runs_started == 0, "Leaving practice restores history and releases any teaching hold")
	room = null
	if not await enter_practice():
		finish()
		return
	room = current_scene
	room.open_lesson(lessons.ALL.size() - 1)
	await settle()
	await click(room.action)
	await settle()
	check(current_scene is MainController and runs_started == 1 and runs_ended == 0, "Free practice starts a real match exactly once")
	check(stats.get_money() == ShopConfig.STARTING_MANA and audio._game_manager == current_scene.game_manager, "The match receives its normal resources and audio")
	await key(KEY_P)
	check(paused, "Manual pause remains available in the match")
	current_scene.queue_free()
	await settle()
	check(not paused, "Leaving a paused match releases the pause")
	# Use an in-memory profile so this navigation test never unlocks books on disk.
	var entry = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	entry.record.db = ConfigFile.new()
	for id in ["lapidario", "magmatico", "cientista", "cinzento", "tempestuoso", "alquimico", "invernal"]:
		entry.record.db.set_value("abertos", id, true)
	for id in ["lapidario", "magmatico", "cientista"]:
		entry.record.db.set_value("concluidos", id, true)
	root.add_child(entry)
	current_scene = entry
	await settle()
	await dismiss_title()
	if await enter_from_shelf("res://scenes/grimoire_game.tscn"):
		check(runs_started == 2, "The shelf starts exactly one new run")
		current_scene.queue_free()
		await settle()
	lessons = null
	finish()

func exercise_navigation(stage: SubViewport) -> void:
	for window_size in [Vector2i(960, 540), Vector2i(1280, 720)]:
		stage.size = window_size
		room.open_lesson(0)
		await settle()
		await enter_panel()
		var rain: Control = room.targets.cell_at(lessons.A)
		await move(pos(rain))
		await key(KEY_P)
		var tip: TooltipManager = room.board.get_node("UI/TooltipManager")
		check(paused and tip.inspected_rune == room.board.grid_manager.get_slot(lessons.A).rune, "The native rune notebook opens at %s" % window_size)
		await key(KEY_SHIFT)
		check(tip.notebook.is_visible_in_tree() and tip.inspected_rune == room.board.grid_manager.get_slot(lessons.A).rune, "Shift leaves the paused notebook on the same rune")
		await key(KEY_SHIFT, false)
		await key(KEY_P, true, true)
		check(paused, "A held P cannot resume the board")
		await key(KEY_P)
		await move(pos(rain))
		await press(true)
		await move(pointer + Vector2(20, 2), true)
		await key(KEY_P)
		await press(false)
		check(paused and not room.display.gui_is_dragging() and room.targets.rune_at("chuva") == lessons.A, "Pausing a drag restores Chuva and her effect source")
		await key(KEY_P)
		await start_reader()
		await click(room.journal.index_button)
		await click(room.journal.reset_button)
		await create_timer(0.3).timeout
		check(not paused and not room.board.reader.is_running and room.intro.index == 0 and room.goal() == "inspect" and room.stats.get_money() == 3 and room.targets.bag("chuva") != null, "Restart clears old callbacks and restores Chuva to the bag at %s" % window_size)
		await enter_panel()
		await start_reader()
		await click(room.journal.index_button)
		await click(room.journal.contents.get_node("List").get_child(1))
		check(not paused and room.board.shop_ui.visible and room.goal() == "sell", "Changing lessons cancels the frozen reading at %s" % window_size)
		await click(room.board.shop_ui.get_node("ElementPedestals/Fire"))
		await click(room.board.shop_ui.purchasable_runes_container.get_child(0))
		await drag(room.targets.bag("chuva"), room.board.shop_ui.sell_area, opaque(room.board.shop_ui.sell_area))
		check(room.goal() == "" and room.step_index == 2, "The shop remembers a valid purchase made before the sale at %s" % window_size)
	room.open_lesson(0)
	await settle()
	await enter_panel()
	await start_reader()

func finish() -> void:
	var file := FileAccess.open("res://tests/practice-results.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(cases, "\t"))
	print("PRACTICE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
