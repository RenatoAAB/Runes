extends "res://tests/test_rune_interactions.gd"
## Exercise one manuscript through production pointer and keyboard input.

const FIVE := {"oleo":"uncommon", "incendio":"uncommon", "derretimento":"common", "mudanca":"uncommon", "ninfa":"rare"}
var paper_tops := {}

func capture_sheet(id: String, book: RuneNotebookPage) -> void:
	if not capture: return
	var top_right := book.get_global_transform() * Vector2(book.size.x, 0)
	var origin := book.get_global_transform() * Vector2.ZERO
	paper_tops[id] = {"top": maxi(0, floori(top_right.y) - 2), "height": book.size.y,
		"origin_x": origin.x, "origin_y": origin.y, "angle": book.get_global_transform().get_rotation()}
	await create_timer(0.5).timeout
	await snap("caderno-" + id)

func shift(held: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SHIFT
	event.pressed = held
	viewport.push_input(event, true)
	await settle()

const Ink := preload("res://scripts/ui/keyword_ink.gd")

func inspect_ink() -> void:
	var sample := RichTextLabel.new()
	Ink.setup(sample, true)
	root.add_child(sample)
	for entry: Dictionary in Keywords.DATABASE.values():
		var word: String = entry.name
		var styled := Ink.format_text(word)
		sample.text = styled
		check((styled.contains("[rune_ink ") or styled.contains("[mana_")) and sample.get_parsed_text() == word and Ink.format_text(styled) == styled, "One legible effect for glossary term " + word)
	for word: String in ["Passiva", "Carga", "Calor", "Fogo", "Pedra", "Ar", "Água", "Espírito", "Alma", "Cristal", "Relíquia", "Modificador", "Expansão", "Overclock", "Runa", "Recuo", "Multiplicador"]:
		sample.text = Ink.format_text(word)
		check(sample.get_parsed_text() == word and sample.text.contains("[rune_ink "), "Live guide and tooltips animate " + word)
	var neutral := "3 × 100 = 300, 20 pontos percentuais, solte na água"
	check(Ink.format_text(neutral) == neutral, "Arithmetic, percentages and the fountain keep their ordinary ink")
	var protected := "[img]res://sprites/mana.png[/img] [color=#fab012]Fogo[/color]"
	check(Ink.format_text(protected) == protected, "Authored icons and color spans survive formatting")
	sample.free()

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(1)
		return
	inspect_ink()
	var marks := TooltipFormatter.format("Mana, Anomalias e +1 de mana.")
	check(marks == TooltipTexts.RESIDUE_LABEL + ", " + TooltipTexts.ANOMALIES_LABEL + " e +1 de mana.", "Mark effects preserve the plural and leave currency plain")
	check(TooltipFormatter.format(marks) == marks, "Formatting a styled mark preserves its single effect")
	capture = "--capture" in OS.get_cmdline_user_args()
	EffectLogger.enabled = false
	viewport = SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.notify_mouse_entered()
	main = load("res://scenes/main.tscn").instantiate()
	viewport.add_child(main)
	current_scene = viewport
	await settle()
	main._on_view_panel_requested()
	await settle()
	var manager: TooltipManager = get_first_node_in_group("tooltip_manager")
	await inspect_mana(manager)
	await inspect_relic_history(manager)
	var coords := [Vector2i(1,2), Vector2i(2,2), Vector2i(1,1), Vector2i(3,1), Vector2i(3,3)]
	var runes: Array[RuneInstance] = []
	for i in FIVE.size():
		var id: String = FIVE.keys()[i]
		var definition: RuneData = load("res://resources/runes/%s/rune_%s.tres" % [FIVE[id], id])
		var rune := RuneInstance.new(definition)
		if id == "ninfa": rune.alive = true
		main._panel_manager.get_active_panel().unlock_slot(coords[i])
		if main.grid_manager.get_slot(coords[i]).rune: main.grid_manager.remove_rune(coords[i])
		check(main.grid_manager.place_rune_instance(rune, coords[i]), "Place " + id)
		runes.append(rune)
	await settle()
	for i in runes.size():
		var rune := runes[i]
		var id: String = rune.data.id
		await move_mouse(center(main.grid_ui_slots[coords[i]].rune_ui))
		check(manager.notebook.visible and manager.header.get_parsed_text() == rune.data.rune_name, "Real board hover identifies " + id)
		check(not manager.label.get_parsed_text().is_empty(), "Compact rule without diagram for " + id)
		if id in ["oleo", "incendio"]:
			check(manager.label.get_parsed_text().replace(" "," ").contains("Consuma todo o Calor"), "Compact rule explicitly consumes all heat for " + id)
		if id == "ninfa":
			check(manager.label.get_parsed_text().replace(" "," ").contains("Se viva") and manager.label.get_parsed_text().contains("1.000"), "Ninfa has a separate living score")
		await capture_sheet(id, manager.notebook)
		var original := manager.label.get_parsed_text()
		var key := manager.inspection_key()
		for pressed in [true, false]:
			await shift(pressed)
			check(manager.inspection_key() == key and manager.label.get_parsed_text() == original and manager.notebook.motion.visible, "Shift leaves the same manuscript open for " + id)

	await move_mouse(Vector2(630, 60))
	check(not manager.notebook.visible, "Leaving the board closes the notebook")
	await inspect_live_slot(manager, coords[1])
	await inspect_pages(manager, coords[1])
	await inspect_editorial_rules(manager, coords, runes)
	await inspect_families(manager)
	var store: Node = get_root().get_node("Stats")
	runes[1].permanent_buffs.score_bonus = 24
	runes[1].permanent_buffs.activation_bonus = 2
	var ledger := RoundResultLedger.new()
	ledger.register_grid(main.grid_manager, 0)
	ledger.begin_activation(runes[1], main.grid_manager.get_slot(coords[1]), -1)
	ledger.end_activation()
	ledger.finish(0, 0, true)
	store._round_summary = ledger.snapshot()
	# Earlier ledgers have no heat row. Inspection must not create one.
	store._round_summary.erase("heat_generated")
	store._round_summary.erase("heat_consumed")
	runes[1].permanent_buffs.clear()
	var popup := BattleResultScreen.create_popup(main, true, 0, 0)
	await settle()
	var row_index := -1
	for i in popup.summary.runes.size():
		if popup.summary.runes[i].rune_id == "incendio": row_index = i
	if row_index >= 0:
		popup.set_spread(popup.row_spreads[row_index])
		await settle()
		await move_mouse(popup.content.get_global_transform() * popup.row_bounds[row_index].get_center())

		check(popup.notebook.visible and popup.notebook.header.get_parsed_text() == "Incêndio", "Pointing at a result row opens its recorded rune")
		check(popup.notebook.result.get_parsed_text().contains("Nesta rodada"), "Result inspection reports the completed round")
		check(popup.notebook.label.get_parsed_text().contains("+24") and popup.notebook.meta.get_parsed_text().contains("+2"), "Round inspection freezes both permanent gains")
		check(popup.notebook.page_count == popup.notebook.effect_pages + 1, "The completed result includes its history")
		await snap("caderno-pos-vitoria")
		await press_key(KEY_ALT)
		await move_mouse(popup.notebook.global_position + Vector2(87,41))
		check(popup.notebook.definition.visible and popup.notebook.definition.term == "carga" and not popup.content.visible, "Alt inspects the frozen counter inside the report")
		await snap("caderno-investigar-rodada")
		await press_key(KEY_ESCAPE)
		check(popup.content.visible and not popup.notebook.definition.visible, "Escape restores the report")
		check(not popup.heat_bar.visible, "Leaving Alt preserves the absence of a heat row in older records")
		await move_mouse(center(popup.notebook))
		for n in popup.notebook.effect_pages:
			await wheel(true)
		check(popup.notebook.engraving.rows == runes[1].history_by_level, "Turn from report to this copy's recorded levels")
		await create_timer(0.34).timeout
		await snap("caderno-historico-rodada")
		await shift(true)
		check(popup.notebook.visible and popup.notebook.result.get_parsed_text().contains("Nesta rodada"), "Shift retains the original report")
		await shift(false)
	else:
		check(false, "Round ledger retained the selected physical rune")
	if capture:
		FileAccess.open("res://tests/caderno-recortes.json", FileAccess.WRITE).store_string(JSON.stringify(paper_tops))
	popup.queue_free()
	await settle()
	await move_mouse(Vector2(630,60))
	await move_mouse(center(main.grid_ui_slots[coords[1]].rune_ui))
	check(manager.notebook.visible and manager.header.get_parsed_text() == "Incêndio" and not manager.notebook.result.visible and manager.notebook.result.get_parsed_text().is_empty(), "After review the same rune shows only its live rules")
	check(not store.get_round_summary().is_empty(), "Closing the review does not erase the ledger")
	await snap("caderno-apos-revisao")
	main.queue_free()
	await settle()
	print("NOTEBOOK UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func drag_relic(from: SlotUI, to: SlotUI) -> void:
	await move_mouse(center(from.item_ui))
	await button(true)
	await move_mouse(pointer + Vector2(18, 0), true)
	check(viewport.gui_is_dragging(), "Actual pointer drags the relic icon")
	await move_mouse(center(to), true)
	await button(false)

func inspect_relic_history(manager: TooltipManager) -> void:
	var relic := RelicInstance.new(load("res://resources/relics/relic_void.tres"))
	var other := RelicInstance.new(load("res://resources/relics/relic_squire.tres"))
	for level in range(1, 6):
		var ledger := RoundResultLedger.new()
		ledger.summary.round_number = level
		var event := RelicActivatedEvent.new()
		event.relic_id = StringName(relic.data.id)
		event.set_meta("relic_data", relic.data)
		event.set_meta("relic_instance", relic)
		event.set_meta("activation_units", level)
		event.multiplier_value = pow(1.1, level)
		ledger.record_relic(event)
		ledger.finish(100, 50, true)
	main._extra_inventory.add_relic(relic)
	main._extra_inventory.add_relic(other)
	await settle()
	var target: SlotUI = main._relic_slot_uis[0]
	await drag_relic(relic_inventory_slot(relic), target)
	await move_mouse(Vector2(630, 60))
	await move_mouse(center(target))
	var book = manager.notebook
	check(book.visible and book.header.get_parsed_text() == "O Nada" and book.page_count == book.effect_pages + 2, "Equipped relic tooltip has two history pages for five completed levels")
	for page in book.effect_pages: await wheel(true)
	check(book.header.get_parsed_text() == "Histórico" and book.engraving.rows.size() == 4 and book.engraving.rows[0].units == 1 and is_equal_approx(book.engraving.rows[0].multiplier, 1.1), "First four relic rows use unit counts and multipliers")
	await capture_sheet("historico-reliquia", book)
	await wheel(true)
	check(book.engraving.rows.size() == 1 and book.engraving.rows[0].level == 5, "Last page contains only the fifth level")
	await drag_relic(relic_inventory_slot(other), target)
	check(target._relic_instance == relic and relic_inventory_slot(other) != null, "Dropping on an equipped relic preserves both copies")
	var pocket: SlotUI = main.inventory_ui_slots[7]
	await drag_relic(target, relic_inventory_slot(other))
	check(target._relic_instance == relic and relic_inventory_slot(other) != null, "An occupied pocket cannot take a relic off the panel")
	await drag_relic(target, pocket)
	check(pocket.item_ui != null and pocket.item_ui.item_instance == relic and target.item_ui == null and not relic.is_attached(), "Dragging an equipped icon back to an empty pocket frees its socket")
	if relic_inventory_slot(relic):
		await move_mouse(Vector2(630, 60))
		await move_mouse(center(pocket))
		check(book.header.get_parsed_text() == "O Nada" and book.page_count == book.effect_pages + 2, "The same history follows the relic into the inventory")
		await drag_relic(relic_inventory_slot(other), target)
		check(target._relic_instance == other and relic_inventory_slot(other) == null, "The next relic can be equipped in the freed socket")
	if target._relic_instance: main._on_relic_clicked(target._relic_instance)
	main._extra_inventory.remove_relic(relic)
	main._extra_inventory.remove_relic(other)
	await move_mouse(Vector2(630, 60))

func inspect_live_slot(manager: TooltipManager, coord: Vector2i) -> void:
	var cell: GridSlot = main.grid_manager.get_slot(coord)
	var ui: SlotUI = main.grid_ui_slots[coord]
	var original_stats := cell.rune.stat_modifiers.duplicate()
	var original_buffs := cell.rune.permanent_buffs.duplicate()
	cell.rune.permanent_buffs.activation_bonus = 3
	cell.slot.apply_residue("mana_residue")
	cell.slot.apply_residue("mana_anomaly")
	cell.add_state("burning", 2, 7)
	ui.update_slot_info(cell)
	await move_mouse(center(ui.rune_ui))
	var compact := manager.label.get_parsed_text().replace(" ", " ")
	var info: Dictionary = manager.notebook._last_data
	check("residue" in info.marks and "anomaly" in info.marks, "Occupied slot has a glyph for each physical mark")
	check(not compact.contains("Neste slot") and not compact.contains("+7 pontos"), "Slot details do not replace the rune rule")
	check(info.details.contains("2 rodadas") and info.details.count("+7 pontos") == 1, "The separate record preserves state duration and bonus once")
	check(manager.notebook.meta.get_parsed_text().contains("+3"), "Permanent charges remain visible alongside slot marks")
	await capture_sheet("marcas", manager.notebook)
	await shift(true)
	check(manager.notebook._last_data.marks == info.marks, "Shift retains the inspected slot")
	await shift(false)
	await move_mouse(Vector2(630, 60))
	cell.clear_states()
	cell.rune.stat_modifiers = original_stats
	ui.update_slot_info(cell)
	await move_mouse(center(ui.rune_ui))
	check(manager.notebook._last_data.marks.is_empty(), "Consumed marks disappear on the next inspection")
	await move_mouse(Vector2(630, 60))
	check(manager.notebook.meta.get_parsed_text().contains("+3"), "Clearing the slot does not remove the permanent annotation")
	cell.rune.permanent_buffs = original_buffs
	var empty_coord := Vector2i(2, 3)
	var empty: GridSlot = main.grid_manager.get_slot(empty_coord)
	empty.slot.apply_residue("petrified")
	empty.loose_souls = 2
	main.grid_ui_slots[empty_coord].update_slot_info(empty)
	await move_mouse(center(main.grid_ui_slots[empty_coord]))
	var summary := manager.label.get_parsed_text()
	check(summary.contains("Petrificado") and summary.contains("×2"), "An empty slot lists its restriction and available souls together")
	await capture_sheet("petrificado", manager.notebook)
	empty.slot.clear_residue("petrified")
	empty.loose_souls = 0
	main.grid_ui_slots[empty_coord].update_slot_info(empty)
	await move_mouse(Vector2(630, 60))

	var near := Vector2i(2, 1)
	var neighbor: GridSlot = main.grid_manager.get_slot(near)
	var saved := neighbor.set_slot(SlotInstance.new())
	neighbor.slot.apply_residue("mana_anomaly")
	await move_mouse(center(main.grid_ui_slots[near]))
	var aura := manager.label.get_parsed_text().replace(" ", " ")
	check(aura.contains("+1 de mana com Mudança") and not aura.contains("Mana\n"), "Mudança changes the payoff without creating a second physical mark")
	await move_mouse(Vector2(630, 60))
	neighbor.set_slot(saved)
	var old_slot := cell.set_slot(SlotInstance.new())
	check(cell.slot.apply_modifier(load("res://resources/slot_modifiers/slot_purifier.tres")), "Install Purifier on the occupied cell")
	cell.slot.apply_residue("mana_anomaly")
	cell.rune.permanent_buffs["score_bonus"] = 13
	ui.update_slot_info(cell)
	await move_mouse(center(ui.rune_ui))
	var purified := manager.label.get_parsed_text().replace(" ", " ")
	var record: Dictionary = manager.notebook._last_data
	check(record.details.contains("×3 nos pontos") and record.details.contains("sem gastar mana") and not purified.contains("−2 de mana"), "Purifier conversion is preserved outside the rule")
	check("permanent" in record.marks and "anomaly" in record.marks and purified.contains("+13") and not purified.contains("Nesta runa"), "A permanent gain sits beside the score with separate slot marks")
	await capture_sheet("purificador", manager.notebook)
	await move_mouse(Vector2(630, 60))
	cell.rune.permanent_buffs.erase("score_bonus")
	cell.set_slot(old_slot)
	ui.update_slot_info(cell)

func press_key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	viewport.push_input(key, true)
	key.pressed = false
	viewport.push_input(key, true)
	await settle()

func inspect_pages(manager: TooltipManager, coord: Vector2i) -> void:
	var cell: GridSlot = main.grid_manager.get_slot(coord)
	var saved := cell.rune
	main.grid_manager.remove_rune(coord)
	var rune := RuneInstance.new(load("res://resources/runes/uncommon/rune_areia.tres"))
	rune.permanent_buffs["score_bonus"] = 50
	rune.permanent_buffs["activation_bonus"] = 2
	for i in 10:
		rune.history_by_level.append({"level":i+1, "points":i*1234, "charges":i%3})
	check(main.grid_manager.place_rune_instance(rune, coord), "Place a rune with ten recorded levels")
	await settle()
	var book := manager.notebook
	var face := center(main.grid_ui_slots[coord].rune_ui)
	await move_mouse(face)
	var key := manager.inspection_key()
	check(book.effect_pages == 1 and book.page_count == 4 and book.page_index == 0, "One rule and three history leaves for ten levels")
	check(book.meta.text.contains("[color=#c04a04]+2") and book.label.text.contains("[color=#c04a04]+50"), "Both permanent gains retain their orange ink")
	check(not book.label.text.contains("font_size") and book.label.get_parsed_text().contains("Pontue"), "Permanent points use the same body size as the base")
	check(not main.money_label.readout.visible and not book.get_global_rect().intersects(main.money_label.get_global_rect()), "Opening the book preserves the balance embroidered on the pouch")
	await capture_sheet("areia", book)
	for n in range(1, 4):
		await wheel(true)
		check(book.page_index == n and book.engraving.rows == rune.history_by_level.slice((n-1)*4, n*4), "No skipped or repeated levels on history page %d" % n)
		check(book.header.get_parsed_text() == "Histórico" and book._more.text == "%d / 4" % (n+1) and not book._clip.visible, "History owns the full leaf and counter")
		await capture_sheet("historico-%d" % n, book)
	await wheel(true)
	check(book.page_index == 3 and book.engraving.rows.size() == 2, "Last partial leaf does not wrap or pad")
	await press_key(KEY_ALT)
	await wheel(false)
	check(book.motion.investigating and book.page_index == 3, "Alt locks the current history leaf")
	await press_key(KEY_ESCAPE)
	check(not book.motion.investigating, "Escape releases the page")
	for i in 3: await wheel(false)
	await press_key(KEY_ALT)
	check(book.motion.investigating and book.definition.visible and book.page_index == 0, "Alt exposes the facing definition")
	await move_mouse(book.motion.position + Vector2(30,19) + book._clip.position + Vector2(30,7))
	check(book.definition.term == "pontos" and manager.inspection_key() == key, "Actual pointer over Pontue identifies that term without changing the rune")
	check(not main.money_label.readout.visible and book.motion.position.x > main.money_label.get_global_rect().end.x, "Investigation keeps the entire pouch in its original state")
	await capture_sheet("investigar", book)
	await move_mouse(book.motion.position + Vector2(30,19) + book._clip.position + Vector2(83,7))
	check(book.definition.term == "bonus", "Permanent gain has its own inspection target")
	await move_mouse(book.motion.position + Vector2(30,19) + Vector2(41,41))
	check(book.definition.term == "ar", "The first printed elemental sigil is inspectable")
	await move_mouse(book.motion.position + Vector2(30,19) + Vector2(87,41))
	check(book.definition.term == "carga", "The lightning glyph and counter identify charges")
	await button(true)
	await button(false)
	check(not viewport.gui_is_dragging() and book.motion.investigating and manager.inspection_key() == key, "Clicks cannot manipulate the board through the open leaves")
	await move_mouse(Vector2(630,60))
	check(book.visible and book.definition.term.is_empty() and book.header.get_parsed_text() == "Areia", "Leaving a word clears only its definition")
	await press_key(KEY_ALT)
	await move_mouse(face)
	await move_mouse(Vector2(630,60))
	check(not book.motion.investigating and not book.visible, "Second Alt restores normal hover")
	var glossary := preload("res://scripts/ui/grimoire_glossary.gd")
	check(not glossary.ENTRIES.fogo[2].contains("Igniter") and not glossary.ENTRIES.espirito[2].contains("Alma"), "Element definitions are isolated")
	main.grid_manager.remove_rune(coord)
	main.grid_manager.place_rune_instance(saved, coord)
	await settle()

func wheel(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pointer
	event.global_position = pointer
	event.button_index = MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	event.pressed = true
	viewport.push_input(event, true)
	await settle()

func inspect_editorial_rules(manager: TooltipManager, coords: Array, original: Array[RuneInstance]) -> void:
	var choices := {"empatia":"rare", "gelo":"uncommon", "corrente":"rare", "golem":"rare", "djinn":"rare"}
	for i in coords.size():
		main.grid_manager.remove_rune(coords[i])
		var id: String = choices.keys()[i]
		var rune := RuneInstance.new(load("res://resources/runes/%s/rune_%s.tres" % [choices[id], id]))
		if id == "golem":
			rune.history_by_level.append({"level":1, "points":25, "charges":1})
		check(main.grid_manager.place_rune_instance(rune, coords[i]), "Place editorial example " + id)
	await settle()
	for i in coords.size():
		var id: String = choices.keys()[i]
		await move_mouse(center(main.grid_ui_slots[coords[i]].rune_ui))
		var sheet := manager.notebook
		var compact := sheet.label.get_parsed_text().replace("\u00a0", " ")
		check(sheet.visible and not compact.contains("perde 2 de mana"), "Hover opens the compact rule alone for " + id)
		match id:
			"empatia": check(compact.contains("Se conseguir") and compact.contains("última runa"), "Empatia links the copy to payment")
			"gelo": check(compact.contains("por carga restante"), "Gelo keeps its gain rule")
			"corrente": check(compact.contains("Recue"), "Corrente keeps its movement rule")
			"golem": check(compact.contains("Se vivo e em Formação Rochosa, consuma") and sheet.label.text.contains(NotebookContent.LIFE_INK), "Golem conditions the consumption on both formation and life")
			"djinn": check(compact.contains("ao seu lado") and sheet.label.text.contains(NotebookContent.LIFE_INK), "Djinn names its current neighborhood")
		check(not sheet.result.visible and not sheet._result_rule.visible, "No projected result or divider for " + id)
		await capture_sheet("editorial-" + id, sheet)
		if id == "golem":
			check(sheet.page_count > 1 and sheet.page_index == 0, "A long rule opens on the first leaf")
			for code in [KEY_PAGEDOWN, KEY_PAGEUP]:
				var key := InputEventKey.new()
				key.keycode = code
				key.pressed = true
				viewport.push_input(key, true)
				await settle()
				check(sheet.page_index == 0 and sheet.label.get_v_scroll_bar().value == 0.0, "Keyboard never scrolls a manuscript or changes its leaf")
			await wheel(false)
			check(sheet.page_index == 0, "The wheel cannot go before the first leaf")
			for n in range(1, sheet.page_count):
				await wheel(true)
				check(sheet.page_index == n and sheet.label.get_v_scroll_bar().value == 0.0 and sheet.header.get_parsed_text() == ("Histórico" if n >= sheet.effect_pages else "Golem") and manager.inspected_rune.data.id == "golem", "Wheel turns a full leaf without changing rune")
				await capture_sheet("golem-%d" % n, sheet)
			await wheel(true)
			check(sheet.page_index == sheet.page_count - 1, "The wheel stops at the final leaf")
			for n in range(sheet.page_count - 1):
				await wheel(false)
			check(sheet.page_index == 0 and sheet.label.get_parsed_text().replace("\u00a0", " ") == compact, "Wheel returns to the same complete rule")

	await move_mouse(Vector2(630, 60))
	for i in coords.size():
		main.grid_manager.remove_rune(coords[i])
		main.grid_manager.place_rune_instance(original[i], coords[i])
	await settle()

func hover_opaque(control: Button, texture: Image) -> void:
	for y in texture.get_height():
		for x in texture.get_width():
			if texture.get_pixel(x,y).a > 0.5:
				await move_mouse(control.get_global_transform() * Vector2(x + 0.5,y + 0.5))
				return
	check(false, "The shop control contains an interactive area")

func inspect_families(manager: TooltipManager) -> void:
	var mod: SlotModifierData = load("res://resources/slot_modifiers/slot_accumulator.tres")
	var relic: RelicData = load("res://resources/relics/relic_squire.tres")
	main._on_enter_shop_pressed()
	await settle()
	var shop: ShopUI = main.shop_ui
	var machine := shop.element_distribution_hover_area
	await move_mouse(center(machine))
	var rates := manager.label.get_parsed_text()
	check(manager.panel == manager.notebook and manager.header.get_parsed_text() == "Raridades", "The shop machine opens the grimoire")
	var odds := shop.shop_manager.get_current_rarity_probabilities()
	for rarity in GameEnums.Rarity.values():
		var row := rates.split("\n")[rarity].split("\t")
		var named := row[0] == TooltipTexts.get_rarity_name(rarity)
		var percent := row[1].replace(",", ".").to_float() if row.size() == 2 else -1.0
		check(named and absf(percent - 100.0 * odds[rarity]) <= 0.051, "The machine reports the live chance for rarity %s" % rarity)
	check(rates.count("%") == 5 and not rates.contains("Elementos"), "Only rarity chances appear on the machine")
	await shift(true)
	check(manager.label.get_parsed_text() == rates, "Shift keeps the machine limited to rarities")
	await shift(false)
	var water := center(shop.sell_area) + Vector2(0, 21)
	await move_mouse(water)
	var weights := manager.label.get_parsed_text()
	check(manager.header.get_parsed_text() == "Elementos" and weights.count("%") == 5 and weights.contains("Pedra") and weights.contains("Espírito") and not weights.contains("Comum"), "Water shows all five elemental weights only")
	await shift(true)
	check(manager.label.get_parsed_text() == weights, "The full page keeps the same elemental distribution")
	await shift(false)
	var pedestals: Dictionary = shop.get_node("FountainArt").panel_hovers
	for key in ["neutral", "fire", "water", "air", "soul", "earth"]:
		var entry = pedestals[key]
		await hover_opaque(entry.button, entry.source_image)
		var copy := manager.label.get_parsed_text()
		check(manager.panel == manager.notebook and manager.header.get_parsed_text().begins_with("Pedestal") and not manager._plain.visible, "Pedestal uses the book without a second popup: " + key)
		check(manager.notebook.meta.get_parsed_text().contains("1 mana") and copy.contains("3 ofertas"), "Book includes cost and reroll for " + key)
		if key == "neutral":
			check(copy.contains("sem alterar"), "Neutral reroll keeps elemental weights")
		else:
			check(copy.contains(entry.ELEMENT_LABELS[key]) and copy.contains("20 pontos percentuais") and copy.contains("alta raridade"), "Pedestal trade-off matches " + key)
	var earth = pedestals["earth"]
	check(manager.label.get_parsed_text().contains("100%"), "Pedestal describes the cap")

	var market := shop.shop_manager
	var funds := root.get_node("Stats")
	funds.run.money = 5
	market.reset_elemental_probabilities()
	await button(true)
	await button(false)
	check(is_equal_approx(market.elemental_weights[GameEnums.Element.EARTH], 0.4) and funds.get_money() == 4 and market.get_rarity_decay(GameEnums.Rarity.RARE) < 1, "Pedestal spends one mana, moves twenty percentage points and reduces rare odds")
	await move_mouse(center(machine))
	var current := manager.label.get_parsed_text()
	check(current.count("%") == 5 and current != rates, "The machine reflects the updated rarity odds")
	await move_mouse(water)
	check(manager.label.get_parsed_text().contains("Pedra\t40%"), "The fountain reflects the pedestal purchase")

	await hover_opaque(earth.button, earth.source_image)
	for element in market.elemental_weights:
		market.elemental_weights[element] = 1.0 if element == GameEnums.Element.EARTH else 0.0
	var updates: Array[bool] = []
	market.shop_updated.connect(func(): updates.append(true), CONNECT_ONE_SHOT)
	await button(true)
	await button(false)
	check(market.elemental_weights[GameEnums.Element.EARTH] == 1.0 and funds.get_money() == 3 and updates == [true] and market.available_runes.size() == 3, "A capped pedestal still charges once and refreshes three offers")
	await check_water_sale(manager, water)
	var furnace = shop.overclock_button
	await hover_opaque(furnace, furnace.source_image)
	var explanation: String = manager.label.get_parsed_text()
	check(manager.panel == manager.notebook and manager.header.get_parsed_text() == "Overclock" and manager.notebook.meta.get_parsed_text().contains("1 Mana") and explanation.contains("duas ofertas") and explanation.contains("separadamente"), "Overclock hover distinguishes unlocking two offers from buying their items")
	shop.shop_manager.available_modifiers.assign([mod])
	shop.shop_manager.available_relics.assign([relic])
	shop._refresh_modifiers_shop()
	shop._refresh_relic_shop()
	await settle()
	var containers := [shop.purchasable_modifiers_container, shop.purchasable_relics_container]
	for i in containers.size():
		var name_expected := mod.display_name if i == 0 else relic.display_name
		var box := containers[i].get_child(0) as SlotUI
		await move_mouse(center(box))
		check(manager.notebook.is_visible_in_tree() and manager.header.get_parsed_text().contains(name_expected), "The shop notebook identifies " + name_expected)
		check(manager.notebook.meta.get_parsed_text().contains(box.get_shop_price_text()), "The notebook uses the actual offer price")
		if i == 1:
			check(not manager.notebook.meta.get_parsed_text().contains("Ao fim da leitura"), "Relic offers omit the timing line")
		var compact := manager.label.get_parsed_text()
		await shift(true)
		check(manager.label.get_parsed_text() == compact and manager.notebook.visible, "Shift leaves the same item rule for " + name_expected)
		await shift(false)
		await snap("caderno-modificador" if i == 0 else "caderno-reliquia")
	await inspect_grimoire(manager, containers[0].get_child(0), containers[1].get_child(0))
	await inspect_pieces(manager, shop)
	main._on_view_panel_requested()
	await move_mouse(Vector2(630, 60))

func inspect_grimoire(manager: TooltipManager, modifier: Control, relic: Control) -> void:
	var book := manager.notebook
	var gesture := book.motion
	await move_mouse(center(modifier))
	await create_timer(0.55).timeout
	check(book.visible and gesture.visible and book.header.get_parsed_text().contains("Accumulator"), "The book opens for the modifier")
	check(not book.get_global_rect().has_point(center(modifier)), "The printed entry leaves the hovered modifier clear")
	await move_mouse(Vector2(630, 60))
	check(not book.visible and gesture.visible and gesture._turn == 1.0, "Leaving releases inspection without starting a new page or hiding the raised book")
	await move_mouse(center(relic))
	check(book.visible and gesture.visible and book.header.get_parsed_text().contains("Escudeiro") and gesture._height == 1.0, "A quick hover reads the relic without lowering")
	check(not book.get_global_rect().has_point(center(relic)), "The book switches sides to clear the relic")
	await move_mouse(center(modifier))
	check(book.header.get_parsed_text().contains("Accumulator") and gesture.visible, "Reversing the turn restores the live modifier")
	await move_mouse(Vector2(630, 60))
	await create_timer(0.8).timeout
	check(not book.visible and not gesture.visible, "The book retires after the exit delay")

func check_purchased_kit(kit: Texture2D, shape: Array[Vector2i], name: String) -> void:
	await settle()
	var piece: SlotPieceInstance = main._extra_inventory.slot_pieces.back()
	var bag_icon: ItemUI
	for slot in main.inventory_ui_slots:
		if slot.item_ui and slot.item_ui.item_instance == piece:
			bag_icon = slot.item_ui
			break
	check(piece.get_current_shape() == shape, "Purchase retains offered orientation for " + name)
	check(bag_icon != null and bag_icon.texture == kit and kit != null, "Purchase retains the exact kit from the shelf in the bag for " + name)
	await snap("caderno-" + name + "-bolsa")

func check_pouch_reading(manager: TooltipManager, balance: int, interest: int, scenario: String) -> void:
	var pouch = main.money_label
	check(viewport.gui_get_hovered_control() == pouch and pouch.hovering, scenario + " reaches the actual pouch")
	check(not manager._plain.is_visible_in_tree() and not manager.notebook.is_visible_in_tree() and not pouch.readout.visible, scenario + " has no tooltip, book or duplicate guided balance")
	check(pouch.amount == balance and pouch.hover_balance() == balance and pouch.hover_interest() == interest, scenario + " presents the live balance and earned interest inside the pouch")

func inspect_passage(manager: TooltipManager) -> void:
	var shop: ShopUI = main.shop_ui
	var pouch = main.money_label
	var balance: int = root.get_node("Stats").get_money()
	var visits: Array[StringName] = []
	var entered := func(): visits.append(&"shop")
	var returned := func(): visits.append(&"panel")
	main.enter_shop_button.pressed.connect(entered)
	shop.view_panel_requested.connect(returned)
	# Exercise the edge itself, away from the former button's center.
	var corner := Vector2(6, 352)
	await move_mouse(corner)
	await button(true)
	await move_mouse(center(pouch), true)
	await button(false)
	check(not shop.visible and visits.is_empty(), "Dragging away from the corner cancels the trip")
	for in_shop in [false, true]:
		await move_mouse(center(pouch))
		await button(true)
		await button(false)
		check(shop.visible == in_shop, "Clicking the adjacent pouch stays in the same room")
		check_pouch_reading(manager, balance, ShopConfig.get_round_interest(balance), "Pouch next to the passage")
		await move_mouse(corner)
		check(not pouch.hovering and pouch.hover_balance() == -1 and pouch.hover_interest() == -1, "Entering the shadow leaves no pouch reading")
		var target: Button = shop.enter_panel_button if in_shop else main.enter_shop_button
		check(viewport.gui_get_hovered_control() == target, "The corner targets the active passage")
		await button(true)
		await button(false)
		check(shop.visible != in_shop and main.grid_container.visible == in_shop, "A click swaps the working surface")
		check(root.get_node("Stats").get_money() == balance and pouch.is_visible_in_tree(), "Changing rooms preserves the pouch and its contents")
	check(visits == [&"shop", &"panel"], "Exactly one entry and one return through the same corner")
	main.enter_shop_button.pressed.disconnect(entered)
	shop.view_panel_requested.disconnect(returned)
	await move_mouse(Vector2(620, 75))

func inspect_mana(manager: TooltipManager) -> void:
	var pouch = main.money_label
	var stats := root.get_node("Stats")
	var audio := root.get_node("SoundManager")
	var receipts: Array[StringName] = []
	var hear := func(id: StringName): receipts.append(id)
	audio.cue_played.connect(hear)
	var start_balance: int = stats.run.money
	stats.run.money = 3
	main._update_money_display()
	var bus := root.get_node("EventBus")
	bus.emit(EconomyEvent.create_rune_income(&"practice", 1, 3))
	check(not receipts.has(&"interest_band"), "No band accent for an ordinary coin within the same tier")
	bus.emit(EconomyEvent.create_rune_income(&"practice", 1, 4))
	check(receipts.count(&"interest_band") == 1 and pouch.amount == 5, "One new interest band is acknowledged on the actual balance change")
	bus.emit(EconomyEvent.create_interest(1, 5))
	check(receipts.count(&"interest_paid") == 1 and pouch.amount == 6, "Interest has a distinct receipt without changing the payout")
	bus.emit(EconomyEvent.create_rune_income(&"practice", 1, 29))
	check(receipts.count(&"interest_band") == 1, "Crossing a multiple of five beyond the cap is silent")
	audio.cue_played.disconnect(hear)
	stats.run.money = start_balance
	main._update_money_display()
	var saved: int = stats.get_money()
	await move_mouse(Vector2(620, 75))
	check(not pouch.readout.visible and pouch.hover_balance() == -1 and pouch.hover_interest() == -1, "The pouch keeps both readings hidden at rest")
	stats.run.money = 0
	main._update_money_display()
	await move_mouse(pouch.get_global_transform() * (pouch.size * Vector2(0.5, 0.86)))
	check_pouch_reading(manager, 0, 0, "Empty lining")
	await move_mouse(Vector2(620, 75))
	for sample in [[0,0], [1,1], [3,2], [5,3], [10,4], [15,5], [20,6], [25,7], [82,7]]:
		stats.run.money = sample[0]
		main._update_money_display()
		check(pouch.amount == sample[0] and pouch.tier == sample[1], "Pouch follows actual balance %d, including excess Mana" % sample[0])
		if capture:
			await create_timer(0.4).timeout
			await snap("caderno-mana-%d" % sample[0])
	await move_mouse(center(pouch))
	check_pouch_reading(manager, 82, 5, "Balance above the interest cap")
	stats.run.money = 7
	main._update_money_display()
	check_pouch_reading(manager, 7, 1, "Updated balance beneath a stationary pointer")
	bus.emit(EconomyEvent.create_rune_income(&"practice", 3, 7))
	await settle()
	check_pouch_reading(manager, 10, 2, "Live credit under a stationary pointer")
	await snap("caderno-mana-hover")
	await move_mouse(Vector2(620,75))
	check(not pouch.hovering and not pouch.readout.visible and pouch.hover_balance() == -1 and pouch.hover_interest() == -1 and not manager._plain.visible, "Leaving the pouch clears balance and interest")
	pouch.set_guided(true)
	check(pouch.readout.visible and pouch.readout.digits == "10", "A guided pause can reveal the balance without a pointer")
	await move_mouse(center(pouch))
	check_pouch_reading(manager, 10, 2, "Hover during a guided pause")
	await move_mouse(Vector2(620, 75))
	check(pouch.readout.visible and pouch.readout.digits == "10" and pouch.hover_balance() == -1 and pouch.hover_interest() == -1, "Leaving the pouch restores only the guided balance")
	pouch.set_guided(false)
	check(not pouch.readout.visible, "Ending guidance hides the stand-alone balance")
	await inspect_passage(manager)
	stats.run.money = saved
	main._update_money_display()

func inspect_pieces(manager: TooltipManager, shop: ShopUI) -> void:
	var offer := shop.purchasable_pieces_container.get_child(0) as SlotUI
	var ids := ["single", "domino_gold", "l_shape", "tetromino_t"]
	for i in ids.size():
		var data := load("res://resources/slot_pieces/piece_%s.tres" % ids[i]) as SlotPieceData
		var rotation := (i + 1) % 4
		await move_mouse(Vector2(630, 60))
		shop.shop_manager.available_pieces.assign([data])
		shop.shop_manager._available_piece_rotations.assign([rotation])
		shop._refresh_pieces_shop()
		await settle()
		await move_mouse(center(offer))
		check(manager.notebook.visible and not manager._plain.visible and manager.header.get_parsed_text() == data.display_name, "The offer opens a single notebook for " + data.id)
		check(manager.notebook.portrait.texture == offer._modifier_icon.texture and manager.notebook.portrait.visible, "The manuscript prints the offered kit for " + data.id)
		check(manager.notebook.meta.get_parsed_text().contains(offer.get_shop_price_text()), "The piece notebook shows its offer price")
		check(manager.label.get_parsed_text().contains("%d slot" % data.get_slot_count()), "A compact piece reports its own slot count")
		if ids[i] == "l_shape": await capture_sheet("peca-loja", manager.notebook)
		check(manager.label.get_parsed_text().contains("botão direito") and manager.notebook._last_data.overview.cells == data.get_rotated_shape(rotation), "Offer preserves rotation for " + data.id)

	var store: Node = root.get_node("Stats")
	store.run.money = 100
	var kit: Texture2D = offer._modifier_icon.texture
	var offered_shape: Array[Vector2i] = manager.notebook._last_data.overview.cells
	await button(true)
	await button(false)
	await check_purchased_kit(kit, offered_shape, "peca")
	check(shop.shop_manager.available_pieces.is_empty() and not manager.notebook.visible, "Buying the inspected piece clears the empty bench under a stationary pointer")
	await move_mouse(Vector2(630, 60))
	check(not manager.notebook.visible and not manager._plain.visible, "Leaving the piece bench clears its tooltip")
	var station = shop.overclock_button
	await hover_opaque(station, station.source_image)
	await button(true)
	await button(false)
	await settle()
	check(shop.shop_manager.overclock_purchased_this_round and manager.notebook.meta.get_parsed_text().contains("Já usado"), "Overclock book updates after buying the extra offers")
	await settle()
	var extra := shop.purchasable_pieces_container.get_node("Extra") as SlotUI
	await move_mouse(center(extra))
	check(manager.notebook.visible and manager.notebook.meta.get_parsed_text().contains("Danificada") and manager.notebook.meta.text.contains("[url=dano]") and not manager.label.get_parsed_text().contains("recusam"), "The damaged tag links to its isolated definition")
	await capture_sheet("peca-overclock", manager.notebook)
	kit = extra._modifier_icon.texture
	offered_shape = manager.notebook._last_data.overview.cells
	await button(true)
	await button(false)
	await check_purchased_kit(kit, offered_shape, "overclock")
	await move_mouse(center(main.money_label))
	var after_purchase: int = root.get_node("Stats").get_money()
	check_pouch_reading(manager, after_purchase, ShopConfig.get_round_interest(after_purchase), "Post-purchase shop balance")
	await snap("caderno-mana-loja")
	await move_mouse(Vector2(630, 60))
	main._on_view_panel_requested()
	main._extra_inventory.clear_all()
	var piece := SlotPieceInstance.new(load("res://resources/slot_pieces/piece_l_shape.tres"))
	piece.current_rotation = 3
	main._extra_inventory.add_slot_piece(piece)
	await settle()
	var item: ItemUI
	for slot in main.inventory_ui_slots:
		if slot.item_ui and slot.item_ui.item_instance == piece:
			item = slot.item_ui
			break
	check(item != null, "The rotated piece occupies an actual inventory item")
	if item:
		await move_mouse(center(item))
		check(manager.notebook.visible and manager.header.get_parsed_text() == piece.data.display_name and manager.notebook._last_data.get("price_text", "") == "", "Inventory inspection has the piece name and no shop price")
		check(manager.notebook.portrait.texture == item.texture, "The piece portrait comes from the carried kit")
		check(manager.notebook._last_data.overview.cells == piece.get_current_shape(), "The inventory page follows the physical piece")
		await create_timer(0.52).timeout
		var arm := manager.notebook.motion
		var pouch: Control = main.money_label
		# At the balance center the cover ends where the pouch begins.
		# The higher right rim should tuck behind it.
		var cover_edge := arm.to_global(Vector2(279, 243))
		var pouch_edge := pouch.global_position + Vector2(68, 16)
		check(is_zero_approx(arm.rotation) and cover_edge.is_equal_approx(pouch_edge), "The cover meets the pouch contour directly above the embroidered balance")
		check(arm.to_global(Vector2(307, 245)).y > pouch.global_position.y + 9, "The higher right rim sits behind the book")
		check(arm._palm.z_as_relative and arm._palm.z_index == 0 and arm._thumb.z_as_relative and manager.z_index > pouch.z_index, "The hand stays in the book layer above the pouch")
		check(arm._palm.to_global(arm.HINGE).distance_to(arm.to_global(arm.HINGE)) < 1.0 and not main.money_label.readout.visible, "The angled grip stays anchored without changing the original balance")
		await capture_sheet("peca-inventario", manager.notebook)

		await button(true)
		await move_mouse(pointer + Vector2(18,0), true)
		check(viewport.gui_is_dragging() and not manager.notebook.visible and not manager.notebook.motion.visible, "The piece can be dragged clear of its tooltip")
		await move_mouse(Vector2(630,60), true)
		await button(false)
		check(main._extra_inventory.slot_pieces.has(piece), "Canceling a drag preserves the inspected piece")

func check_water_sale(manager: TooltipManager, water: Vector2) -> void:
	var bag: SlotUI
	for cell: SlotUI in main.inventory_container.get_children():
		if cell.rune_ui and cell.rune_ui.is_visible_in_tree():
			bag = cell
			break
	check(bag != null, "The shop has an inventory rune to sell")
	if not bag: return
	var item := bag.rune_ui.rune_instance
	var funds := root.get_node("Stats")
	var money: int = funds.get_money()
	var price := ShopConfig.get_rune_sell_price(item.data.rarity, item.data.tier)
	await grab(bag.rune_ui)
	await move_mouse(water, true)
	check(manager.panel == manager.notebook and manager.notebook.motion.visible and not manager._plain.visible, "Recycling uses the same book during drag")
	check(manager.header.get_parsed_text() == "Reciclar " + NotebookContent.rune_title(item.data.rune_name) and manager.label.get_parsed_text() == "+%d Mana" % price, "Only the item and actual refund appear")
	check(manager._rune_text == manager.header.get_parsed_text() + "\n" + manager.label.get_parsed_text(), "Shop inspection identity matches the displayed refund")
	check(manager.notebook.portrait.texture == NotebookContent._portrait(item.data) and not manager.notebook.meta.visible and not manager.notebook.result.visible and manager.notebook.page_count == 1, "One engraved portrait without sale boilerplate")
	await capture_sheet("reciclar", manager.notebook)
	viewport.gui_cancel_drag()
	await button(false)
	await settle()
	check(main.inventory_manager.has_rune(item) and funds.get_money() == money, "Cancelling over water preserves the rune and balance")
	check(not manager._rune_text.begins_with("Reciclar "), "Cancelling the drag releases the refund identity")
	check(manager.panel == manager.notebook and manager.header.get_parsed_text() == "Elementos", "The water book returns after cancellation")
	await grab(bag.rune_ui)
	await move_mouse(water, true)
	await button(false)
	await settle()
	check(not main.inventory_manager.has_rune(item) and funds.get_money() == money + price, "A drop on water sells exactly once")
	check(manager.panel == manager.notebook and manager.header.get_parsed_text() == "Elementos", "Water returns to elemental weights after selling")
