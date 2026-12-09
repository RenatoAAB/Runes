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

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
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
	var manager: TooltipManager = get_first_node_in_group("tooltip_manager")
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
			"gelo": check(sheet.result.get_parsed_text().contains("10 pontos agora") and not sheet.result.get_parsed_text().contains("permanentes"), "Gelo's last charge shows only immediate points")
			"corrente": check(sheet.result.get_parsed_text().contains("0 passos"), "Corrente shows zero recuo with the last charge")
			"golem": check(compact.contains("Se vivo e em uma Formação Rochosa, consuma") and sheet.label.text.contains(NotebookContent.LIFE_INK), "Golem conditions the consumption on both formation and life")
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
	var earth = shop.get_node("FountainArt").panel_hovers["earth"]
	await hover_opaque(earth.button, earth.source_image)
	var pedestal := manager.label.get_parsed_text()
	check(pedestal.contains("Pedra") and pedestal.contains("20 pontos percentuais") and pedestal.contains("alta raridade") and pedestal.contains("100%"), "The actual pedestal explains its element, trade-off and reroll at the cap")
	var market := shop.shop_manager
	var funds := root.get_node("Stats")
	funds.run.money = 5
	market.reset_elemental_probabilities()
	await button(true)
	await button(false)
	check(is_equal_approx(market.elemental_weights[GameEnums.Element.EARTH], 0.4) and funds.get_money() == 4 and market.get_rarity_decay(GameEnums.Rarity.RARE) < 1, "Pedestal spends one mana, moves twenty percentage points and reduces rare odds")
	for element in market.elemental_weights:
		market.elemental_weights[element] = 1.0 if element == GameEnums.Element.EARTH else 0.0
	var updates: Array[bool] = []
	market.shop_updated.connect(func(): updates.append(true), CONNECT_ONE_SHOT)
	await button(true)
	await button(false)
	check(market.elemental_weights[GameEnums.Element.EARTH] == 1.0 and funds.get_money() == 3 and updates == [true] and market.available_runes.size() == 3, "A capped pedestal still charges once and refreshes three offers")
	var furnace = shop.overclock_button
	await hover_opaque(furnace, furnace.source_image)
	check(furnace.info_panel.visible and furnace.info_label.text.contains("1 mana") and furnace.info_label.text.contains("duas ofertas") and furnace.info_label.text.contains("separadamente"), "Overclock hover distinguishes unlocking two offers from buying their items")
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
	await inspect_pieces(manager, shop)
	main._on_view_panel_requested()
	await move_mouse(Vector2(630, 60))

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
	await button(true)
	await button(false)
	check(shop.shop_manager.available_pieces.is_empty() and not manager.notebook.visible, "Buying the inspected piece clears the empty bench under a stationary pointer")
	await move_mouse(Vector2(630, 60))
	check(not manager.notebook.visible and not manager._plain.visible, "Leaving the piece bench clears its tooltip")
	check(shop.shop_manager.buy_overclock(), "The shop creates its real defective offer")
	await settle()
	var extra := shop.purchasable_pieces_container.get_node("Extra") as SlotUI
	await move_mouse(center(extra))
	check(manager.notebook.visible and manager.label.get_parsed_text().to_lower().contains("modificadores"), "The defective offer explains the restriction on installing modifiers")
	await capture_sheet("peca-overclock", manager.notebook)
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
		check(manager.diagram.visible and manager.diagram._overview.get("cells", []) == piece.get_current_shape(), "The inventory diagram follows the physical piece")
		await capture_sheet("peca-inventario-shift", manager.notebook)
		await shift(false)
		await button(true)
		await move_mouse(pointer + Vector2(18,0), true)
		check(viewport.gui_is_dragging() and not manager.notebook.visible, "The piece can be dragged clear of its tooltip")
		await move_mouse(Vector2(630,60), true)
		await button(false)
		check(main._extra_inventory.slot_pieces.has(piece), "Canceling a drag preserves the inspected piece")
