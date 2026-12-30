extends "res://tests/test_diegetic_numerals.gd"
## Exercise the production Reader, repeated rebirths, nested activations and the victory notebook.

var grid: GridManager
var gm: GameManager
var rebirths: Array[RuneInstance] = []
var absorptions: Array[RuneInstance] = []
var live_reads: Array[RuneInstance] = []

func place(path: String, coord: Vector2i) -> RuneInstance:
	var data: RuneData = load("res://resources/runes/" + path + ".tres")
	check(grid.place_rune(data, coord), "Place " + data.rune_name)
	return grid.get_slot(coord).rune

func watch_soul(rune: RuneInstance) -> void:
	rune.soul_absorbed.connect(func(slot: GridSlot): absorptions.append(slot.rune))

func on_created(slot: GridSlot, rune: RuneInstance) -> void:
	if rune.data.id == "fenix":
		rebirths.append(rune)
		check(rune.alive and slot.rune == rune and slot.loose_souls == 0, "The created Phoenix is already bound when creation listeners run")
		watch_soul(rune)

func start_round() -> void:
	gm.current_target_score = 1
	gm.start_battle()
	await wait_for_resolution(gm)
	check(gm.current_phase == GameEnums.GamePhase.RESOLUTION and gm._result_screen != null, "Round reached the real result page")

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	capture = "--capture" in OS.get_cmdline_user_args()
	EffectLogger.enabled = false
	viewport = SubViewport.new()
	viewport.size = Vector2i(640,360)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	main = load("res://scenes/main.tscn").instantiate()
	viewport.add_child(main)
	current_scene = viewport
	await settle()
	main._on_view_panel_requested()
	grid = main.grid_manager
	gm = main.game_manager
	grid.clear_grid()
	var cell := grid.get_slot(Vector2i.ZERO)
	place("uncommon/rune_vacuo", cell.grid_position)
	place("common/rune_rocha", Vector2i.RIGHT)
	place("uncommon/rune_lava", Vector2i(2,0))
	place("uncommon/rune_ordem", Vector2i.ONE)
	await start_round()
	var opening_labels: Array = gm._result_screen.content.get_children().filter(func(child): return child is Label).map(func(label): return label.text.replace("\n"," "))
	check(gm._result_screen.heat_generated_label.text == "Calor gerado 0" and gm._result_screen.heat_consumed_label.text == "Calor consumido 0", "An uneventful round reports both zero values in its header")
	check("Gerado por" not in opening_labels, "A round without generation has no invented sources")
	check(opening_labels.count("Gerou 0 e consumiu 0 de Calor") == 2, "Lava and Ordem both report zero when activated without heat")
	await continue_from_result(gm)
	main._on_view_panel_requested()
	check(cell.rune == null and cell.loose_souls == 1, "Nascimento leaves a real soul through next planning")
	grid.remove_rune(Vector2i.RIGHT)
	grid.remove_rune(Vector2i(2,0))
	grid.remove_rune(Vector2i.ONE)
	var first := place("rare/rune_fenix", cell.grid_position)
	watch_soul(first)
	place("uncommon/rune_acido", Vector2i.RIGHT)
	place("common/rune_explosao", Vector2i(2,0))
	place("epic/rune_gravidade", Vector2i.DOWN)
	# A long rewind reads the reborn Phoenix again. Ordem then spends everything forward.
	place("common/rune_vento", Vector2i.ONE).permanent_buffs.reader_return_bonus = 2
	place("uncommon/rune_ordem", Vector2i(2,1))
	place("common/rune_explosao", Vector2i(0,2))
	place("uncommon/rune_oleo", Vector2i(1,2))
	var bus := root.get_node("EventBus")
	bus.rune_created.connect(on_created)
	bus.rune_activation_started.connect(func(_slot: GridSlot, rune: RuneInstance, _batch: int):
		if rune.data.id == "fenix" and rune.alive: live_reads.append(rune))
	await start_round()
	check(rebirths.size() == 2 and absorptions == [first] and live_reads.size() == 2, "Two rebirths, two living activations and exactly one absorption on the actual board")
	check(cell.rune.alive and cell.loose_souls == 0 and not first.alive, "Only the surviving Phoenix retains the soul")
	var marker = main.grid_ui_slots[cell.grid_position].get_node_or_null("LooseSoul")
	check(marker != null and not marker.visible, "The board has no loose soul marker after the sacrifices")
	var popup := gm._result_screen
	var report: Dictionary = popup.summary
	check(report.get("heat_generated",-1) == 16 and report.get("heat_consumed",-1) == 16, "Round tracks gross generation and spending even when its balance ends at zero")
	var produced := {"fenix":6, "explosao":8, "gravidade":2}
	var consumed := {"ordem":12, "oleo":4}
	var heat_by_id := {}
	var cost_by_id := {}
	var phoenix_row := -1
	var explosion_row := -1
	var order_row := -1
	for i in report.runes.size():
		var row: Dictionary = report.runes[i]
		var gain := int(row.get("heat_generated",0))
		var cost := int(row.get("heat_consumed",0))
		if gain: heat_by_id[row.rune_id] = heat_by_id.get(row.rune_id,0) + gain
		if cost: cost_by_id[row.rune_id] = cost_by_id.get(row.rune_id,0) + cost
		if row.rune_id == "explosao": explosion_row = i
		if row.rune_id == "ordem": order_row = i
		if row.rune_id == "fenix" and gain:
			phoenix_row = i
			check(live_reads.size() == 2 and row.instance_id == live_reads.back().get_instance_id() and gain == 6, "Heat belongs to the exact twice-reborn Phoenix which actually produced it")
	check(heat_by_id == produced and cost_by_id == consumed, "Nested activations attribute heat to their own runes, including only the increase from Gravity")
	var visible_text := []
	for control in popup.content.get_children():
		if control is Label: visible_text.append(control.text.replace("\n"," "))
	check(popup.heat_generated_label.text == "Calor gerado 16" and popup.heat_consumed_label.text == "Calor consumido 16", "The initial report shows generation and consumption separately")
	check("Gerado por" not in visible_text, "The opening does not repeat other rune entries above the first copy")
	for i in report.runes.size():
		var source: Dictionary = report.runes[i]
		if source.heat_generated > 0:
			var amount := "Gerou %d de Calor" % source.heat_generated
			check(popup.content.get_children().any(func(n): return n is Label and n.get_meta("card_index",-1) == i and n.text.replace("\n"," ").contains(amount)), "Heat stays on its generating copy: " + source.rune_id)
	check("Gerou 4 de Calor" in visible_text and "Consumiu 12 de Calor" in visible_text, "The round page shows generated and spent heat for the individual runes")
	check("Gerou 0 e consumiu 0 de Calor" in visible_text, "The living Phoenix's first activation can explicitly report zero heat")
	await settle()
	await snap("calor-anotacoes")
	var header_rect := popup.heat_generated_label.get_global_rect()
	if explosion_row >= 0:
		popup.set_spread(popup.row_spreads[explosion_row])
		await settle()
		await snap("calor-por-runa")
	if order_row >= 0:
		popup.set_spread(popup.row_spreads[order_row])
		await settle()
		await snap("calor-consumido")
		check(popup.heat_generated_label.get_global_rect() == header_rect and popup.heat_generated_label.is_visible_in_tree(), "Calor gerado remains visible while looking at the consumers")
	if capture:
		for rune_id in ["explosao","gravidade","fenix","ordem","oleo"]:
			for i in report.runes.size():
				var row: Dictionary = report.runes[i]
				if row.rune_id != rune_id or (rune_id == "fenix" and i != phoenix_row):
					continue
				var box: Rect2 = popup.row_bounds[i]
				popup.set_spread(popup.row_spreads[i])
				await settle()
				await move_mouse(popup.content.get_global_transform()*(box.position+Vector2(15,12)))
				await snap("calor-ficha-"+rune_id)
				break
	if phoenix_row >= 0:
		var box: Rect2 = popup.row_bounds[phoenix_row]
		popup.set_spread(popup.row_spreads[phoenix_row])
		await settle()
		await move_mouse(popup.content.get_global_transform()*(box.position+Vector2(15,12)))
		check(popup.notebook.header.get_parsed_text() == "Fênix" and popup.notebook.result.get_parsed_text().contains("Gerou 6 de Calor"), "The selected historical Phoenix reports its own actual heat")
		check(popup.notebook.header.get_parsed_text() == "Fênix" and popup.notebook.result.get_parsed_text().contains("Gerou 6 de Calor"), "Hover identifies the exact heat producer")
		check(popup.notebook.meta.is_visible_in_tree() and popup.notebook.meta.get_parsed_text().contains("Viva") and popup.notebook.meta.text.contains("[url=vida]"), "The historical sheet preserves the inspectable living state of the Phoenix that generated the heat")
		await snap("calor-fenix")
	await continue_from_result(gm)
	check(cell.rune.alive and cell.loose_souls == 0, "The soul is still bound after advancing to the next planning phase")
	bus.rune_created.disconnect(on_created)
	main.queue_free()
	await settle()
	print("PHOENIX HEAT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
