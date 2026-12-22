extends "res://tests/test_rune_interactions.gd"
## Exercise both readings through production pointer and keyboard input.

const FIVE := {"oleo":"uncommon", "incendio":"uncommon", "derretimento":"common", "mudanca":"uncommon", "ninfa":"rare"}
var paper_tops := {}

func capture_sheet(id: String, book: RuneNotebookPage) -> void:
	if not capture: return
	var top_right := book.get_global_transform() * Vector2(book.size.x, 0)
	var origin := book.get_global_transform() * Vector2.ZERO
	paper_tops[id] = {"top": maxi(0, floori(top_right.y) - 2), "height": book.size.y,
		"origin_x": origin.x, "origin_y": origin.y, "angle": book.get_global_transform().get_rotation()}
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
	main = load("res://scenes/main.tscn").instantiate()
	viewport.add_child(main)
	current_scene = viewport
	await settle()
	main._on_view_panel_requested()
	await settle()
	var manager: TooltipManager = get_first_node_in_group("tooltip_manager")
	await inspect_mana(manager)
	var coords := [Vector2i(1,2), Vector2i(2,2), Vector2i(1,1), Vector2i(3,1), Vector2i(3,3)]
	var runes: Array[RuneInstance] = []
	for i in FIVE.size():
		var id: String = FIVE.keys()[i]
		var definition: RuneData = load("res://resources/runes/%s/rune_%s.tres" % [FIVE[id], id])
		var rune := RuneInstance.new(definition)
		if id == "ninfa": rune.alive = true
		if main.grid_manager.get_slot(coords[i]).rune: main.grid_manager.remove_rune(coords[i])
		check(main.grid_manager.place_rune_instance(rune, coords[i]), "Place " + id)
		runes.append(rune)
	await settle()
	for i in runes.size():
		var rune := runes[i]
		var id: String = rune.data.id
		await move_mouse(center(main.grid_ui_slots[coords[i]].rune_ui))
		check(manager.notebook.visible and manager.header.get_parsed_text() == rune.data.rune_name, "Real board hover identifies " + id)
		check(not manager.diagram.visible and not manager.label.get_parsed_text().is_empty(), "Compact rule without diagram for " + id)
		if id in ["oleo", "incendio"]:
			check(manager.label.get_parsed_text().replace(" "," ").contains("Consuma todo o Calor"), "Compact rule explicitly consumes all heat for " + id)
		if id == "ninfa":
			check(manager.label.get_parsed_text().replace(" "," ").contains("Se viva") and manager.label.get_parsed_text().contains("1.000"), "Ninfa has a separate living score")
		await capture_sheet(id, manager.notebook)
		await shift(true)
		check(manager.is_reading_details() and manager.diagram.visible and not manager.label.text.is_empty(), "Shift opens the actual effect data for " + id)
		await capture_sheet(id + "-shift", manager.notebook)
		await shift(false)
		check(not manager.diagram.visible, "Releasing Shift closes the diagram for " + id)
	await move_mouse(Vector2(630, 60))
	check(not manager.notebook.visible, "Leaving the board closes the notebook")
	await inspect_live_slot(manager, coords[0])
	await inspect_editorial_rules(manager, coords, runes)
	await inspect_families(manager)
	var store: Node = get_root().get_node("Stats")
	var ledger := RoundResultLedger.new()
	ledger.register_grid(main.grid_manager, 0)
	ledger.begin_activation(runes[1], main.grid_manager.get_slot(coords[1]), -1)
	ledger.end_activation()
	ledger.finish(0, 0, true)
	store._round_summary = ledger.snapshot()
	var popup := BattleResultScreen.create_popup(main, true, 0, 0)
	await settle()
	var row_index := -1
	for i in popup.summary.runes.size():
		if popup.summary.runes[i].rune_id == "incendio": row_index = i
	if row_index >= 0:
		var rect := popup.row_bounds[row_index]
		popup.scroll.scroll_vertical = maxi(0, int(rect.position.y) - 5)
		await settle()
		await move_mouse(popup.content.get_global_transform() * (rect.position + Vector2(12, 12)))
		check(popup.notebook.visible and popup.notebook.header.get_parsed_text() == "Incêndio", "Pointing at a result row opens its recorded rune")
		check(popup.notebook.result.get_parsed_text().contains("Nesta rodada"), "Result inspection reports the completed round")
		await snap("caderno-pos-vitoria")
		await shift(true)
		check(popup.notebook.diagram.visible, "The result modal receives Shift")
		await shift(false)
	else:
		check(false, "Round ledger retained the selected physical rune")
	if capture:
		FileAccess.open("res://tests/caderno-recortes.json", FileAccess.WRITE).store_string(JSON.stringify(paper_tops))
	popup.queue_free()
	main.queue_free()
	await settle()
	print("NOTEBOOK UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func inspect_live_slot(manager: TooltipManager, coord: Vector2i) -> void:
	var cell: GridSlot = main.grid_manager.get_slot(coord)
	var ui: SlotUI = main.grid_ui_slots[coord]
	var original_stats := cell.rune.stat_modifiers.duplicate()
	cell.slot.apply_residue("mana_residue")
	cell.slot.apply_residue("mana_anomaly")
	cell.add_state("burning", 2, 7)
	ui.update_slot_info(cell)
	await move_mouse(center(ui.rune_ui))
	var compact := manager.label.get_parsed_text().replace(" ", " ")
	check(compact.contains("Neste slot") and compact.contains("Mana\n+1 de mana ao ler.") and compact.contains("+1 de mana"), "Occupied slot shows its physical residue and payoff on hover")
	check(compact.contains("Anomalia\n−2 de mana") and compact.contains("2 de mana"), "A second mark keeps its own mana condition")
	check(compact.contains("2 rodadas") and compact.contains("+7 pontos"), "Active state includes remaining duration and bonus")
	check(compact.count("+7 pontos") == 1, "The slot bonus is not repeated as a second rune bonus")
	await capture_sheet("marcas", manager.notebook)
	await shift(true)
	check(manager.label.get_parsed_text().contains("Neste slot"), "Shift retains the inspected slot")
	await shift(false)
	await move_mouse(Vector2(630, 60))
	cell.clear_states()
	cell.rune.stat_modifiers = original_stats
	ui.update_slot_info(cell)
	await move_mouse(center(ui.rune_ui))
	check(not manager.label.get_parsed_text().contains("Neste slot"), "Consumed marks disappear on the next inspection")
	await move_mouse(Vector2(630, 60))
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
	check(purified.contains("×3 nos pontos") and purified.contains("sem gastar mana") and not purified.contains("−2 de mana"), "Occupied Purifier converts the anomaly instead of charging mana")
	check(purified.contains("Nesta runa") and purified.contains("+13 pontos") and purified.contains("permanente"), "An independent rune bonus remains visible alongside slot effects")
	await capture_sheet("purificador", manager.notebook)
	await move_mouse(Vector2(630, 60))
	cell.rune.permanent_buffs.erase("score_bonus")
	cell.set_slot(old_slot)
	ui.update_slot_info(cell)

func wheel_down() -> void:
	var event := InputEventMouseButton.new()
	event.position = pointer
	event.global_position = pointer
	event.button_index = MOUSE_BUTTON_WHEEL_DOWN
	event.pressed = true
	viewport.push_input(event, true)
	await settle()

func inspect_editorial_rules(manager: TooltipManager, coords: Array, original: Array[RuneInstance]) -> void:
	var choices := {"empatia":"rare", "gelo":"uncommon", "corrente":"rare", "golem":"rare", "djinn":"rare"}
	for i in coords.size():
		main.grid_manager.remove_rune(coords[i])
		var id: String = choices.keys()[i]
		var rune := RuneInstance.new(load("res://resources/runes/%s/rune_%s.tres" % [choices[id], id]))
		check(main.grid_manager.place_rune_instance(rune, coords[i]), "Place editorial example " + id)
	await settle()
	for i in coords.size():
		var id: String = choices.keys()[i]
		await move_mouse(center(main.grid_ui_slots[coords[i]].rune_ui))
		var sheet := manager.notebook
		var compact := sheet.label.get_parsed_text().replace("\u00a0", " ")
		check(sheet.visible and not sheet.diagram.visible and not compact.contains("perde 2 de mana"), "Hover opens the compact rule alone for " + id)
		match id:
			"empatia": check(compact.contains("Se conseguir") and compact.contains("última runa"), "Empatia links the copy to payment")
			"gelo": check(sheet.result.get_parsed_text().contains("Pontue 10 agora") and not sheet.result.get_parsed_text().contains("permanentes"), "Gelo's last charge shows only immediate points")
			"corrente": check(sheet.result.get_parsed_text().contains("0 passos"), "Corrente shows zero recuo with the last charge")
			"golem": check(compact.contains("Se vivo e em Formação Rochosa, consuma") and sheet.label.text.contains(NotebookContent.LIFE_INK), "Golem conditions the consumption on both formation and life")
			"djinn": check(compact.contains("ao seu lado") and sheet.label.text.contains(NotebookContent.LIFE_INK), "Djinn names its current neighborhood")
		await capture_sheet("editorial-" + id, sheet)
		await shift(true)
		check(sheet.diagram.visible and not sheet.label.get_parsed_text().is_empty(), "Shift exposes the rules of " + id)
		if id == "golem":
			check(sheet.hint.text.contains("Roda") and sheet.hint.text.contains("PgUp"), "An overflowing multi-effect sheet explains both controls")
			var key := InputEventKey.new()
			key.keycode = KEY_PAGEDOWN
			key.pressed = true
			viewport.push_input(key, true)
			await settle()
			check(sheet._body.position.y < 0 and manager.focused_effect_index == -1, "Page Down scrolls the current sheet without selecting a new effect")
			key.keycode = KEY_PAGEUP
			viewport.push_input(key, true)
			await settle()
		await capture_sheet("editorial-" + id + "-shift", sheet)
		for pos in manager.effect_pages.size():
			await wheel_down()
			check(manager.focused_effect_index == pos and not sheet.label.get_parsed_text().is_empty(), "Wheel follows actual effect %d of %s" % [pos, id])
		await shift(false)
		check(not sheet.diagram.visible, "Releasing Shift restores the compact " + id)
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
	await shift(true)
	check(manager.label.get_parsed_text().contains("100%"), "Expanded pedestal explains the cap")
	await shift(false)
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
	if DisplayServer.get_name() == "headless":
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
		var compact := manager.label.get_parsed_text()
		await shift(true)
		check(manager.label.get_parsed_text() != compact and manager.notebook.diagram_note.visible, "Shift opens details and diagram for " + name_expected)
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
		check(manager.label.get_parsed_text().contains("%d slot" % data.get_slot_count()) and not manager.diagram.visible, "A compact piece reports its own slot count")
		if ids[i] == "l_shape": await capture_sheet("peca-loja", manager.notebook)
		await shift(true)
		check(manager.diagram.visible and manager.diagram._overview.get("cells", []) == data.get_rotated_shape(rotation), "Shift draws the offered rotation of " + data.id)
		check(manager.label.get_parsed_text().contains("botão direito") and not manager.label.get_parsed_text().to_lower().contains("modificador"), "Placement instructions describe rotation and ordinary slots")
		await capture_sheet("peca-" + ids[i] + "-shift", manager.notebook)
		await shift(false)
		check(not manager.diagram.visible, "Releasing Shift hides the piece diagram")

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
	check(manager.notebook.visible and manager.label.get_parsed_text().to_lower().contains("modificadores"), "The defective offer explains the restriction on installing modifiers")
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
		await shift(true)
		check(manager.notebook.portrait.texture == item.texture, "The piece portrait comes from the carried kit")
		check(manager.diagram.visible and manager.diagram._overview.get("cells", []) == piece.get_current_shape(), "The inventory diagram follows the physical piece")
		await capture_sheet("peca-inventario-shift", manager.notebook)
		await shift(false)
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
	check(manager.panel != manager.notebook and manager.label.get_parsed_text().contains("Reciclagem"), "A carried rune shows sale feedback instead of element weights")
	viewport.gui_cancel_drag()
	await button(false)
	await settle()
	check(main.inventory_manager.has_rune(item) and funds.get_money() == money, "Cancelling over water preserves the rune and balance")
	check(manager.panel == manager.notebook and manager.header.get_parsed_text() == "Elementos", "The water book returns after cancellation")
	await grab(bag.rune_ui)
	await move_mouse(water, true)
	await button(false)
	await settle()
	check(not main.inventory_manager.has_rune(item) and funds.get_money() == money + price, "A drop on water sells exactly once")
	check(manager.panel == manager.notebook and manager.header.get_parsed_text() == "Elementos", "Water returns to elemental weights after selling")
