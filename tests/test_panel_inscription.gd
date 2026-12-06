extends "res://tests/test_rune_interactions.gd"

const LAGO := Vector2i(1, 0)
const EARTH := Vector2i(2, 0)
const SECOND_EARTH := Vector2i(1, 1)
const FIRE := Vector2i(0, 0)
const GOTA := Vector2i(0, 1)
const BELOW := Vector2i(0, 2)
const BLAST := Vector2i(2, 2)
var inscription: Node
var tooltip: TooltipManager
var enhanced_receiver: RuneInstance

func place(id: String, coord: Vector2i) -> RuneInstance:
	var data: RuneData = load("res://resources/runes/common/rune_" + id + ".tres")
	var rune := RuneInstance.new(data)
	check(main.grid_manager.place_rune_instance(rune, coord), "Place %s at %s" % [id, coord])
	return rune

func hover_cell(coord: Vector2i) -> void:
	await move_mouse(center(main.grid_ui_slots[coord]))

func wheel(direction: MouseButton, wait_for_board := true) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pointer
		event.global_position = pointer
		event.button_index = direction
		event.pressed = down
		viewport.push_input(event, true)
	await process_frame
	if wait_for_board:
		await process_frame

func shift(held: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SHIFT
	event.pressed = held
	viewport.push_input(event, true)
	await process_frame
	await process_frame

func effect_page(index: int) -> Dictionary:
	for page: Dictionary in tooltip.diagram.pages:
		if page.index == index:
			return page
	return {}

func displayed_indices() -> Array[int]:
	var result: Array[int] = []
	for page: Dictionary in tooltip.diagram.pages:
		result.append(page.index)
	return result

func no_insight() -> bool:
	return not inscription.preview and inscription.lit_cells.is_empty() and inscription.attuned_cells.is_empty() and inscription.stamped_cells.is_empty()

## Opening the second seal must keep its sibling visible. This early check also
## gives an actionable failure on older projects that routed Gota separately.
func shares_seal_layout() -> bool:
	var starter: RuneData = load("res://resources/runes/common/rune_derretimento.tres")
	var old_rune: RuneInstance = main.inventory_manager.get_rune_at(0)
	main.inventory_manager.set_rune_at(0, RuneInstance.new(starter))
	await settle()
	await move_mouse(center(main.inventory_ui_slots[0].rune_ui))
	var details_first: bool = tooltip.label.is_visible_in_tree() and tooltip.label.get_parsed_text().contains("Derretimento") and not tooltip.diagram.is_visible_in_tree()
	check(details_first, "Inventory hover starts with the full rune sheet before Shift")
	if not details_first:
		return false
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(tooltip.focused_effect_index == -1 and not tooltip.diagram.visible, "Wheel on the inventory sheet leaves the seals at overview")
	await shift(true)
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	var same_layout: bool = tooltip.diagram.is_visible_in_tree() and tooltip.diagram.pages.size() == 2 and tooltip.diagram.get_node_or_null("Action1") != null
	check(same_layout, "Rolling Derretimento keeps both engraved effects visible together, like Gota")
	await shift(false)
	await move_mouse(Vector2(630, 60))
	main.inventory_manager.set_rune_at(0, old_rune)
	return same_layout


func mana_material(coord: Vector2i) -> ShaderMaterial:
	var cell: SlotUI = main.grid_ui_slots[coord]
	return cell._slot_sprite.material as ShaderMaterial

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
	check(main.has_node("UI/GameUI/PanelInscription"), "The main scene owns the inscription before entering the tree")
	viewport.add_child(main)
	current_scene = viewport
	await settle()
	main._on_view_panel_requested()
	await settle()
	inscription = main.get_node_or_null("UI/GameUI/PanelInscription")
	check(inscription != null, "Normal main scene installs the planning inscription")
	if inscription:
		tooltip = get_first_node_in_group("tooltip_manager")
		await exercise_element_bands()
		if await shares_seal_layout():
			await exercise_catalog()
			await exercise_board()
	main.queue_free()
	await settle()
	FileAccess.open(OS.get_user_data_dir().path_join("panel-inscription-cases.json"), FileAccess.WRITE).store_string(JSON.stringify(cases, "\t"))
	print("PANEL INSCRIPTION: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func exercise_element_bands() -> void:
	var light = inscription.light
	var hybrid := RuneInstance.new(load("res://resources/runes/uncommon/rune_acido.tres"))
	light.touch(Vector2(100, 100))
	light.flash_elements(hybrid.get_elements(), 1)
	check(light.element_filter.visible and light.element_filter.elements.size() == 2, "Hybrid activation supplies two bands")
	await process_frame
	hybrid.set_element_override([GameEnums.Element.SPIRIT, GameEnums.Element.WATER])
	light.flash_elements(hybrid.get_elements(), 1)
	check(light.element_filter.elements == [GameEnums.Element.FIRE, GameEnums.Element.WATER, GameEnums.Element.SPIRIT], "Simultaneous activations retain distinct effective elements")
	await process_frame
	light.flash_elements(hybrid.get_elements(), -1)
	check(light.element_filter.elements == [GameEnums.Element.SPIRIT, GameEnums.Element.WATER], "A separate note replaces the previous spectrum with its effective elements")
	var reader: Reader = main.reader
	var saved_count := reader._activation_count
	var saved_origin := reader._pace_origin
	var filter = light.element_filter
	check(filter.reader == reader, "Element timing follows the displayed panel's reader")
	for count in [0, 25, 150]:
		reader._activation_count = count
		reader._pace_origin = 0
		var seconds := reader._get_dynamic_step_delay()
		light.flash_elements(hybrid.get_elements(), -1)
		filter.advance(seconds * 0.99)
		check(filter.visible and is_equal_approx(filter.elapsed_steps, 0.99), "Color is visible immediately before the end of the reader step at count %d" % count)
		filter.advance(seconds * 0.011)
		check(not filter.visible and filter.elements.is_empty(), "Color and radiance expire after one interval at count %d" % count)
	reader._pace_origin = reader._activation_count
	light.flash_elements(hybrid.get_elements(), -1)
	filter.advance(0.25)
	check(filter.visible and is_equal_approx(filter.elapsed_steps, 0.5), "A note after pace recovery uses the initial half-second interval")
	reader._activation_count = saved_count
	reader._pace_origin = saved_origin
	light.flash_elements(hybrid.get_elements(), -1)
	light.clear()
	check(not light.element_filter.visible and light.element_filter.elements.is_empty() and not light.orb.visible, "Cancelling the reader clears its elemental state")

## Use the production catalog and actual RuneUI mouse events. Replacing stock
## supplies deterministic fixtures without bypassing the shop or inventory UI.
func exercise_catalog() -> void:
	var catalog: Array[RuneData] = main.game_manager.available_runes
	check(not catalog.is_empty(), "Production rune catalog loaded")
	main._on_enter_shop_pressed()
	await settle()
	var shop: ShopUI = main.shop_ui
	var stock := shop.shop_manager.available_runes.duplicate()
	var offer := shop.purchasable_runes_container.get_child(0) as SlotUI
	for data in catalog:
		await move_mouse(Vector2(630, 60))
		shop.shop_manager.available_runes.assign([data])
		shop._refresh_rune_shop()
		await settle()
		await move_mouse(center(offer.rune_ui))
		var price := shop._get_rune_price_text(data)
		await exercise_rune_plate(offer.rune_ui.rune_instance, null, price, "shop")
		if data.id == "derretimento":
			await snap("panel-inscription-shop")
	await exercise_purchase(shop, offer)
	shop.shop_manager.available_runes.assign(stock)
	shop._refresh_rune_shop()
	main._on_view_panel_requested()
	await settle()
	var pocket: SlotUI = main.inventory_ui_slots[0]
	var original: RuneInstance = main.inventory_manager.get_rune_at(0)
	for data in catalog:
		await move_mouse(Vector2(630, 60))
		var rune := RuneInstance.new(data)
		main.inventory_manager.set_rune_at(0, rune)
		await settle()
		await move_mouse(center(pocket.rune_ui))
		await exercise_rune_plate(rune, null, "", "inventory")
		if data.id == "derretimento":
			await snap("panel-inscription-inventory")
	main.inventory_manager.set_rune_at(0, original)
	for data in catalog:
		await inspect_board_data(data)

	var sample: RuneData = load("res://resources/runes/common/rune_gota.tres").duplicate()
	sample.id = "unknown_catalog_test"
	sample.rune_name = "Runa de ensaio"
	await inspect_board_data(sample)
	var sample_rune := RuneInstance.new(sample)
	check(main.grid_manager.place_rune_instance(sample_rune, GOTA), "Place renamed composition")
	await hover_cell(GOTA)
	check(displayed_indices() == [2, 1, 0], "Renamed Gota composition keeps local destruction and residue before the lower charge")
	main.grid_manager.remove_rune(GOTA)
	var repeated: GameEffect = sample.effects[0].duplicate()
	repeated.description_override = "Efeito repetido de ensaio"
	sample.effects = [repeated, repeated]
	await move_mouse(Vector2(630, 60))
	check(main.grid_manager.place_rune_instance(sample_rune, GOTA), "Place repeated-effect fixture")
	await hover_cell(GOTA)
	await exercise_rune_plate(sample_rune, main.grid_manager.get_slot(GOTA), "", "board")
	await shift(true)
	check(tooltip.label.get_parsed_text().count(repeated.description_override) == 2, "Duplicate effects keep both authored rows")
	await shift(false)
	main.grid_manager.remove_rune(GOTA)
	sample.description_override = "DescriÃ§Ã£o especÃ­fica de ensaio"
	await move_mouse(Vector2(630, 60))
	check(main.grid_manager.place_rune_instance(sample_rune, GOTA), "Place description override fixture")
	await hover_cell(GOTA)
	await exercise_rune_plate(sample_rune, main.grid_manager.get_slot(GOTA), "", "board")
	await shift(true)
	var display := tooltip.label.get_parsed_text()
	check(display.contains(sample.description_override) and not display.contains(repeated.description_override), "Rune-level override takes precedence over effect rows")
	await shift(false)
	main.grid_manager.remove_rune(GOTA)
	await move_mouse(Vector2(630, 60))
	await exercise_distinct_targets()
	print("RUNE TOOLTIP CATALOG: %d resources in shop, inventory and board" % catalog.size())

func inspect_board_data(data: RuneData) -> void:
	await move_mouse(Vector2(630, 60))
	var rune := RuneInstance.new(data)
	check(main.grid_manager.place_rune_instance(rune, GOTA), "Place catalog resource " + data.id)
	await hover_cell(GOTA)
	check(inscription.preview and inscription.source_rune == rune, "Planning hover resolves catalog instance " + data.id)
	await exercise_rune_plate(rune, main.grid_manager.get_slot(GOTA), "", "board")
	main.grid_manager.remove_rune(GOTA)

func exercise_purchase(shop: ShopUI, offer: SlotUI) -> void:
	var manager := shop.shop_manager
	var data: RuneData = manager.available_runes[0]
	var inventory: InventoryManager = main.inventory_manager
	var first_empty := inventory._find_first_empty_slot()
	var previous_money: int = root.get_node("Stats").get_money()
	var previous_free := manager.free_rune_picks
	manager.free_rune_picks = 0
	var cost := ShopConfig.get_rune_buy_price(data.rarity)
	set_money(cost)
	await move_mouse(Vector2(630, 60))
	shop._refresh_rune_shop()
	await settle()
	await move_mouse(center(offer.rune_ui))
	var before := inventory.runes.duplicate()
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(tooltip.header.get_parsed_text().contains("%d Mana" % cost), "Focused page keeps the actual paid price")
	check(root.get_node("Stats").get_money() == cost and inventory.runes == before and manager.available_runes == [data], "Wheel preserves currency, inventory and stock")
	await button(true)
	await button(false)
	var bought := inventory.get_rune_at(first_empty)
	check(first_empty >= 0 and bought != null and bought.data == data and inventory.get_rune_count() == before.size() + 1 and manager.available_runes.is_empty() and root.get_node("Stats").get_money() == 0, "Clicking inspected offer charges exactly once and delivers the same rune")
	if bought:
		inventory.remove_rune_at(first_empty)
	manager.free_rune_picks = previous_free
	set_money(previous_money)

func exercise_rune_plate(rune: RuneInstance, slot: GridSlot, price: String, location: String) -> void:
	var identity := "%s in %s" % [rune.data.id, location]
	var expected_indices: Array[int] = []
	for i in rune.data.effects.size():
		if rune.data.effects[i]:
			expected_indices.append(i)
	var inventory_default := location == "inventory"
	if inventory_default:
		check_rune_plate(rune, slot, price, location)
		check(not tooltip.diagram.is_visible_in_tree(), "Inventory defaults to the sheet for " + identity)
		await shift(true)
	var indices := displayed_indices()
	check(tooltip.focused_effect_index == -1 and tooltip.diagram.focus_position == -1, "Hover starts at overview for " + identity)
	check(tooltip.header.is_visible_in_tree() and tooltip.header.get_parsed_text().contains(rune.data.rune_name), "Overview identifies " + identity)
	for element in GameEnums.normalize_elements(rune.get_elements()):
		check(tooltip.header.text.contains(ElementIcons.ICON_PATHS[element]), "Overview uses authored elemental icon for %s in %s" % [element, identity])
	if not price.is_empty():
		check(tooltip.header.get_parsed_text().contains(price), "Overview keeps the price for " + identity)
	if rune.data.description_override.is_empty() and not expected_indices.is_empty():
		var sorted := indices.duplicate()
		sorted.sort()
		check(tooltip.diagram.is_visible_in_tree() and sorted == expected_indices, "Shared overview covers every original effect index for " + identity)
		if rune.data.id == "gota":
			check(indices == [2, 1, 0], "Gota orders destruction, residue and charge the same way in " + location)
			await snap("panel-inscription-gota-" + location)
		for pos in indices.size():
			await wheel(MOUSE_BUTTON_WHEEL_DOWN, false)
			check_focused_page(rune, indices, pos, price, identity)
			if pos == 0 and rune.data.id == "derretimento":
				await shift(not inventory_default)
				check(not tooltip.diagram.is_visible_in_tree() and tooltip.label.get_parsed_text().contains("200"), "Shift opens the full entry while focused in " + location)
				await shift(inventory_default)
				check(tooltip.diagram.focus_position == pos and tooltip.focused_effect_index == indices[pos], "Shift restores the same seal in " + location)
				if location != "board":
					await snap("panel-inscription-%s-foco" % location)
		await wheel(MOUSE_BUTTON_WHEEL_DOWN, false)
		check(tooltip.focused_effect_index == -1 and tooltip.diagram.focus_position == -1, "Forward wheel wraps to overview for " + identity)
		await wheel(MOUSE_BUTTON_WHEEL_UP, false)
		check_focused_page(rune, indices, indices.size() - 1, price, identity)
		await wheel(MOUSE_BUTTON_WHEEL_DOWN, false)
	else:
		await wheel(MOUSE_BUTTON_WHEEL_DOWN)
		check(tooltip.focused_effect_index == -1 and tooltip.label.get_parsed_text().contains(rune.data.description_override), "Authored description survives wheel without inventing an effect index for " + identity)
	await shift(not inventory_default)
	check_rune_plate(rune, slot, price, location)
	await shift(false)

func check_focused_page(rune: RuneInstance, indices: Array[int], pos: int, price: String, identity: String) -> void:
	var index := indices[pos]
	var label := "%s, effect %d" % [identity, index]
	check(tooltip.focused_effect_index == index and tooltip.diagram.focus_position == pos and tooltip.diagram.is_visible_in_tree() and displayed_indices() == indices, "Focus highlights its own seal and preserves every sibling for " + label)
	if tooltip.diagram.pages.size() != indices.size():
		return
	for row in indices.size():
		var action := tooltip.diagram.get_node_or_null("Action%d" % row) as RichTextLabel
		var location := tooltip.diagram.get_node_or_null("Location%d" % row) as RichTextLabel
		var target := tooltip.diagram.get_node_or_null("Target%d" % row) as RichTextLabel
		check(action != null and action.is_visible_in_tree() and not action.text.is_empty() and target != null and target.is_visible_in_tree() and row_has_location(location), "Location, action and target of row %d remain engraved for %s" % [row, label])
		if row != pos or not action or not target or not location:
			continue
		var page: Dictionary = tooltip.diagram.pages[pos]
		check(page.index == index and tooltip.label.text.begins_with(tooltip._wrap_text(page.text, 90)) and not tooltip.label.get_parsed_text().strip_edges().is_empty(), "Visible explanation belongs to " + label)
		# Assert asset identity and order, independent of the size used in a socket.
		var after := 0
		for token: String in page.symbols.split("[/img]", false):
			var begin := token.find("res://")
			if begin >= 0:
				var glyph := token.substr(begin)
				var at := action.text.find(glyph, after)
				check(at >= after, "Focused seal shows glyph %s in effect order for %s" % [glyph.get_file(), label])
				after = at + glyph.length()
		if rune.data.id == "gota":
			check(location.get_parsed_text().contains("Abaixo" if index == 0 else "Aqui"), "Gota identifies the lower rune or current cell for " + label)
		if rune.data.id == "derretimento" and index == 1:
			check(not target.text.contains("sprites/runes") and location.get_parsed_text().contains("Aqui"), "Petrification identifies the cell independently of its occupant in " + identity)
	if not rune.data.effects[index].description_override.is_empty():
		check(tooltip.label.get_parsed_text().contains(rune.data.effects[index].description_override), "Focused page respects the authored effect text for " + label)
	if not price.is_empty():
		check(tooltip.header.get_parsed_text().contains(price), "Focused page keeps the offer price for " + label)


## Two adjacent local seals can share one "Aqui" etched on their row.
func row_has_location(location: RichTextLabel) -> bool:
	if not location or location.get_parsed_text().is_empty():
		return false
	for node in tooltip.diagram.get_children():
		var other := node as RichTextLabel
		if other and String(other.name).begins_with("Location") and other.is_visible_in_tree() and is_equal_approx(other.position.y, location.position.y) and other.get_parsed_text() == location.get_parsed_text():
			return true
	return false


func check_rune_plate(rune: RuneInstance, slot: GridSlot, price: String, location: String) -> void:
	var battle := BattleContext.new(main.grid_manager) if slot else null
	var ctx := EffectContext.new(rune, slot, battle)
	ctx.can_evaluate = slot != null
	var expected := TooltipBuilder.build_rune_tooltip(rune, ctx, ctx.can_evaluate, price)
	var label := "%s in %s" % [rune.data.id, location]
	var parsed := tooltip.label.get_parsed_text()
	check(tooltip.panel.is_visible_in_tree() and parsed.contains(rune.data.rune_name), "Visible tooltip identifies " + label)
	check(tooltip.label.text.begins_with(tooltip._wrap_text(expected, 90)), "Full generated description for " + label)
	check(viewport.get_visible_rect().encloses(tooltip.panel.get_global_rect()), "Complete rune card fits inside the playable viewport for " + label)
	for element in GameEnums.normalize_elements(rune.get_elements()):
		check(tooltip.label.text.contains(ElementIcons.ICON_PATHS[element]), "Authored elemental icon for %s in %s" % [element, label])
	check(tooltip.panel.get_theme_stylebox("panel") == tooltip.planning_style, "Common rune plate for " + label)
	if location == "shop":
		check(not price.is_empty() and parsed.contains(price), "Shop retains offer price for " + label)
	else:
		check(tooltip.panel.global_position.is_equal_approx(tooltip.planning_anchor.global_position), "Planning rail anchors " + label)

func exercise_distinct_targets() -> void:
	var data: RuneData = load("res://resources/runes/common/rune_gota.tres").duplicate()
	data.id = "two_directions"
	data.rune_name = "Duas direÃ§Ãµes"
	var above: GameEffect = data.effects[0].duplicate()
	var direction := SelectorDirectional.new()
	direction.direction = SelectorDirectional.Direction.ABOVE
	above.selector = direction
	data.effects = [above, data.effects[0]]
	var source := RuneInstance.new(data)
	var top := place("rocha", FIRE)
	var bottom := place("labareda", BELOW)
	check(main.grid_manager.place_rune_instance(source, GOTA), "Place two-direction charge fixture")
	await hover_cell(GOTA)
	check(inscription.targets.size() == 2 and FIRE in inscription.targets and BELOW in inscription.targets, "Overview lights both real receivers")
	for i in 2:
		var active: Vector2i = [FIRE, BELOW][i]
		var other: Vector2i = [BELOW, FIRE][i]
		await wheel(MOUSE_BUTTON_WHEEL_DOWN)
		check(tooltip.focused_effect_index == i and inscription.targets == [active] and main.grid_highlighter.get_effects_at_position(active) == [i] and main.grid_highlighter.get_effects_at_position(other).is_empty(), "Only selected directional effect lights its receiver %d" % i)
		check(mana_material(active).get_shader_parameter("insight_phase") >= 0.0 and mana_material(other).get_shader_parameter("insight_phase") < 0.0, "Pulse follows the selected effect %d" % i)
		var recipient: RuneInstance = main.grid_manager.get_slot(active).rune
		var target := tooltip.diagram.get_node_or_null("Target%d" % i) as RichTextLabel
		check(target != null and target.text.contains(recipient.data.textures[0].resource_path) and tooltip.diagram.pages[i].shape_cells == [active] and inscription.stamped_cells == [active], "Diagram identifies the actual destination and portrait %d" % i)
		await snap("panel-inscription-target-%d" % i)
	check(top.permanent_buffs.is_empty() and bottom.permanent_buffs.is_empty(), "Browsing two recipients grants no charges")
	await grab(main.grid_ui_slots[GOTA].rune_ui)
	check(no_insight() and tooltip.focused_effect_index == -1, "Dragging a focused page resets its focus and pulses")
	await move_mouse(Vector2(630, 60), true)
	await button(false)
	await hover_cell(GOTA)
	check(tooltip.focused_effect_index == -1 and inscription.targets.size() == 2, "Returning after rejected drag restores the overview")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await hover_cell(BELOW)
	check(tooltip.focused_effect_index == -1 and inscription.source_rune == bottom, "Hovering another rune resets its page")
	await wheel(MOUSE_BUTTON_WHEEL_UP)
	await move_mouse(Vector2(630, 60))
	check(tooltip.focused_effect_index == -1 and not tooltip.panel.visible and no_insight(), "Leaving a focused rune closes the plate and clears its pulse")
	check_preview_randomness(source)
	for cell in [GOTA, FIRE, BELOW]:
		main.grid_manager.remove_rune(cell)

func check_preview_randomness(rune: RuneInstance) -> void:
	var slot: GridSlot = main.grid_manager.get_slot(GOTA)
	var ctx := EffectContext.new(rune, slot, BattleContext.new(main.grid_manager))
	var random_empty := SelectorEmpty.new()
	random_empty.selection_mode = SelectorEmpty.SelectionMode.RANDOM
	var chain := SelectorChain.new()
	chain.selector_a = SelectorSelf.new()
	chain.selector_b = random_empty
	var move := ActionMoveRune.new()
	move.destination_selector = random_empty
	var candidates: Array[Vector2i] = []
	for cell: GridSlot in main.grid_manager.grid:
		if not cell.is_void() and cell.is_empty():
			candidates.append(cell.grid_position)
	seed(234567)
	var next_roll := randi()
	seed(234567)
	for repeat in 3:
		var selected := chain.get_preview(ctx)
		var links := move.get_preview_links(ctx, [slot])
		var all_empty := candidates.size() > 1 and selected.size() == candidates.size() and links.size() == candidates.size()
		for coord in candidates:
			all_empty = all_empty and main.grid_manager.get_slot(coord) in selected and {"source": GOTA, "destination": coord} in links
		check(all_empty, "Chain and movement forecast every eligible random destination on inspection %d" % repeat)
	check(randi() == next_roll, "Preview preserves the next random gameplay roll")
	randomize()

func check_lago_attunement(progress: String) -> void:
	var seal := tooltip.diagram.get_node_or_null("Condition0") as RichTextLabel
	check(seal != null and seal.is_visible_in_tree() and seal.text.contains(ElementIcons.ICON_PATHS[GameEnums.Element.EARTH]) and seal.get_parsed_text().contains(progress), "Lago's visible attunement seal identifies Earth and its contribution " + progress)


func exercise_board() -> void:
	var starter: RuneUI
	for cell in main.inventory_ui_slots:
		if cell.rune_ui and cell.rune_ui.rune_instance.data.id == "derretimento":
			starter = cell.rune_ui
	check(starter != null, "Derretimento is reachable from the initial inventory")
	if starter:
		await move_mouse(center(starter))
		check(tooltip.panel.visible and tooltip.panel.global_position.is_equal_approx(tooltip.planning_anchor.global_position) and tooltip.label.get_parsed_text().contains("Derretimento") and not tooltip.diagram.visible, "Inventory hover opens the anchored full sheet")
	for coord in main.grid_ui_slots:
		main.grid_manager.remove_rune(coord)
	place("derretimento", GOTA)
	await hover_cell(GOTA)
	check(inscription.preview and tooltip.panel.visible and tooltip.panel.global_position.is_equal_approx(tooltip.planning_anchor.global_position), "The first starter rune opens the anchored planning readout")
	await snap("panel-inscription-derretimento")
	check(tooltip.diagram.get_node("Action0").get_parsed_text().contains("200"), "Overview shows the value beside Derretimento's score symbol")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	var score_stamp := tooltip.diagram.get_node("Action0") as RichTextLabel
	check(tooltip.focused_effect_index == 0 and tooltip.label.get_parsed_text().contains("200") and score_stamp.text.contains("laser.png") and score_stamp.text.contains("200") and not score_stamp.text.contains("petrified.png"), "Derretimento isolates score and +200 in the first seal")
	check(inscription.stamped_cells == [GOTA] and inscription.stamp_symbols.contains("laser.png"), "The score is engraved over Derretimentoâ€™s own position")
	await snap("panel-inscription-derretimento-pontos")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	var stone_stamp := tooltip.diagram.get_node("Action1") as RichTextLabel
	check(tooltip.focused_effect_index == 1 and tooltip.label.get_parsed_text().to_lower().contains("petr") and stone_stamp.text.contains("petrified.png") and not stone_stamp.text.contains("laser.png"), "Derretimento isolates petrification with its distinct notebook symbol")
	check(inscription.stamped_cells == [GOTA] and inscription.stamp_symbols.contains("petrified.png") and not inscription.stamp_symbols.contains("laser.png"), "The next notch replaces the score glyph with stone on the same real cell")
	await capture_cell_stamp(GOTA)
	await snap("panel-inscription-derretimento-petrificar")
	await shift(true)
	check(tooltip.label.get_parsed_text().contains("200") and "petr" in tooltip.label.get_parsed_text().to_lower(), "Derretimento shows both authored effects")
	check(tooltip.label.text.contains("notebook_icons/laser.png") and tooltip.label.text.contains("notebook_icons/petrified.png"), "Scoring and petrification use distinct notebook symbols")
	await shift(false)
	main.grid_manager.remove_rune(GOTA)
	var drop := place("gota", GOTA)
	var receiver := place("labareda", BELOW)
	place("lago", LAGO)
	place("rocha", EARTH)
	place("labareda", FIRE)
	place("explosao", BLAST)
	await settle()
	await hover_cell(LAGO)
	check(inscription.preview and inscription.attuned_cells == [EARTH] and inscription.targets.is_empty(), "Lago shows contributing Earth before the bonus can apply")
	check_lago_attunement("1/2")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(inscription.stamped_cells.is_empty() and tooltip.label.get_parsed_text().contains("1/2"), "Affinity progress updates in the focused rune card")
	check(mana_material(EARTH).get_shader_parameter("affinity_element") == GameEnums.Element.EARTH and mana_material(EARTH).get_shader_parameter("affinity_weight") > 0.0, "The Earth neighbor's real mana material receives the elemental pulse")
	place("quartzo", SECOND_EARTH)
	await settle()
	check(inscription.attuned_cells.size() == 2 and EARTH in inscription.attuned_cells and SECOND_EARTH in inscription.attuned_cells, "Stationary hover picks up second Earth")
	check_lago_attunement("2/2")
	check(tooltip.focused_effect_index == 0 and tooltip.label.get_parsed_text().contains("2/2"), "Grid change recomputes the condition on the same page")
	check(inscription.targets.size() == 3 and EARTH in inscription.targets and SECOND_EARTH in inscription.targets and FIRE in inscription.targets, "The bonus includes Fire and excludes the diagonal Gota")
	await snap("panel-inscription-lago")
	await hover_cell(GOTA)
	check(inscription.source_rune == drop and effect_page(0).shape_cells == [BELOW] and effect_page(0).target.contains(receiver.data.textures[0].resource_path), "Gota finds the exact source and receiver")
	check(mana_material(EARTH).get_shader_parameter("affinity_weight") == 0.0 and mana_material(BELOW).get_shader_parameter("insight_phase") >= 0.0, "Leaving Lago clears Earth attunement and starts mana flow at Gota's receiver")
	check(displayed_indices() == [2, 1, 0] and effect_page(2).shape_cells == [GOTA] and effect_page(1).shape_cells == [GOTA], "Local destruction and residue share the source socket")
	check(effect_page(0).amount == "+1" and effect_page(0).text.to_lower().contains("permanent"), "Permanent +1 belongs to the rune below")
	await snap("panel-inscription-gota")
	await shift(true)
	check(no_insight() and tooltip.panel.is_visible_in_tree() and tooltip.label.get_parsed_text().contains("Gota"), "Shift reveals the native rune details")
	await shift(false)
	check(inscription.source_rune == drop and tooltip.diagram.is_visible_in_tree() and tooltip.diagram.focus_position == -1, "Releasing Shift restores Gota's inscription")
	for index in [2, 1, 0]:
		await wheel(MOUSE_BUTTON_WHEEL_DOWN)
		check(tooltip.focused_effect_index == index and inscription.stamp_symbols == effect_page(index).symbols, "Wheel engraves the selected Gota action %d" % index)
		check(inscription.stamped_cells == ([BELOW] if index == 0 else [GOTA]) and (BELOW in inscription.lit_cells) == (index == 0), "The Gota seal and pulse agree about its recipient for effect %d" % index)
	await shift(true)
	await shift(false)
	check(tooltip.focused_effect_index == 0 and inscription.stamped_cells == [BELOW], "Shift restores Gota's lower charge and the matching board stamp")
	await wheel(MOUSE_BUTTON_WHEEL_UP)
	check(tooltip.focused_effect_index == 1, "Reverse wheel returns to residue")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	main.grid_manager.remove_rune(BELOW)
	await settle()
	check(inscription.preview and displayed_indices() == [2, 1, 0] and effect_page(0).shape_cells.is_empty() and inscription.stamped_cells.is_empty() and inscription.stamp_symbols.is_empty(), "Removing recipient disables the focused charge and keeps both local seals")
	check(main.grid_manager.place_rune_instance(receiver, BELOW), "Restore original recipient")
	await settle()
	check(effect_page(0).target.contains(receiver.data.textures[0].resource_path) and inscription.stamped_cells == [BELOW], "Restored recipient updates under stationary pointer")


	check(int(receiver.permanent_buffs.get("activation_bonus", 0)) == 0 and main.grid_manager.get_slot(GOTA).rune == drop and not main.grid_manager.get_slot(GOTA).slot.has_specific_residue("mana_residue"), "Repeated inspection does not execute any of the effects")
	await grab(main.grid_ui_slots[GOTA].rune_ui)
	check(no_insight(), "Drag clears forecast and examination")
	await move_mouse(Vector2(630, 60), true)
	await button(false)
	check(main.grid_manager.get_slot(GOTA).rune == drop, "Rejected drop preserves Gota")
	var blast_cell: GridSlot = main.grid_manager.get_slot(BLAST)
	blast_cell.slot.apply_modifier(load("res://resources/slot_modifiers/slot_accumulator.tres"))
	main._on_grid_slot_changed(BLAST)
	root.get_node("Stats")._previous_round_score_by_rune["explosao"] = 23
	await hover_cell(BLAST)
	check(inscription.preview and inscription.source == BLAST and tooltip.focused_effect_index == -1, "ExplosÃ£o opens at its own overview")
	await shift(true)
	check(tooltip.label.get_parsed_text().contains("400") and tooltip.label.text.contains("notebook_icons/destroyed_x.png"), "ExplosÃ£o shows the score and destruction symbol")
	check(tooltip.panel.is_visible_in_tree() and tooltip.label.get_parsed_text().contains("buff"), "Modified slot keeps its native description during inspection")
	check(tooltip.stats_panel.is_visible_in_tree() and tooltip.stats_label.get_parsed_text().contains("+23"), "Previous-round statistics stay visible during inspection")
	await shift(false)
	await hover_cell(FIRE)
	check(inscription.preview and inscription.source == FIRE and tooltip.panel.is_visible_in_tree() and tooltip.header.get_parsed_text().contains("Labareda"), "Ordinary rune uses the planning plate with its name")
	await hover_cell(GOTA)
	await move_mouse(Vector2(630, 60))
	check(no_insight(), "Leaving the panel clears the forecast")
	check(mana_material(BELOW).get_shader_parameter("insight_phase") < 0.0, "Clearing the forecast resets the receiver's shader")
	await hover_cell(GOTA)
	main.grid_manager.remove_rune(GOTA)
	place("labareda", GOTA)
	await settle()
	check(inscription.preview and tooltip.panel.is_visible_in_tree() and tooltip.header.get_parsed_text().contains("Labareda"), "Replacing the hovered Gota restores the replacement rune's plate")
	main.grid_manager.remove_rune(GOTA)
	check(main.grid_manager.place_rune_instance(drop, GOTA), "Restore original Gota")
	await settle()
	check(inscription.source_rune == drop, "Stationary hover finds the restored Gota")
	await exercise_panels(drop)
	await exercise_read(receiver)

## Isolate the canvas over the occupied cell from its animated mana background.
## The focused rune and the visual parameters remain identical in both frames.
func capture_cell_stamp(coord: Vector2i) -> void:
	if not capture:
		return
	var slot: SlotUI = main.grid_ui_slots[coord]
	var bounds := Rect2i(slot.get_global_rect()).grow(-4)
	var slot_processing := slot.is_processing()
	slot.set_process(false)
	inscription.set_process(false)
	await RenderingServer.frame_post_draw
	var engraved := viewport.get_texture().get_image().get_region(bounds)
	inscription.hide()
	await RenderingServer.frame_post_draw
	var bare := viewport.get_texture().get_image().get_region(bounds)
	inscription.show()
	inscription.set_process(true)
	slot.set_process(slot_processing)
	engraved.save_png("res://tests/panel-inscription-casa-com-pedra.png")
	bare.save_png("res://tests/panel-inscription-casa-sem-carimbo.png")


func exercise_panels(drop: RuneInstance) -> void:
	var panels: PanelManager = main._panel_manager
	check(panels.unlock_panel(1), "Unlock second panel")
	panels.setup_all_panels(main)
	var first_reader: Reader = main.reader
	panels.switch_to_panel(1)
	await settle()
	check(main.reader != first_reader and no_insight(), "Switching panels discards old forecast and binds another Reader")
	enhanced_receiver = place("explosao", GOTA)
	await move_mouse(Vector2(630, 60))
	await hover_cell(GOTA)
	check(inscription.preview and inscription.source_name == main.grid_manager.get_slot(GOTA).rune.data.rune_name, "Same coordinates in second panel use that panel's rune")
	var second_grid: GridManager = main.grid_manager
	second_grid.get_slot(GOTA).slot.apply_modifier(load("res://resources/slot_modifiers/slot_enhancer.tres"))
	second_grid.slot_changed.emit(GOTA)
	place("gota", FIRE)
	await hover_cell(FIRE)
	check(effect_page(0).amount == "+2" and effect_page(0).shape_cells == [GOTA], "Enhancer at Gota's receiver doubles the predicted permanent charge")
	place("lago", LAGO)
	second_grid.get_slot(LAGO).slot.apply_modifier(load("res://resources/slot_modifiers/slot_refractor.tres"))
	second_grid.slot_changed.emit(LAGO)
	await hover_cell(LAGO)
	check(inscription.attuned_cells.is_empty() and FIRE in inscription.targets, "Refractor allows Lago's actual bonus with no false Earth affinity")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(tooltip.label.get_parsed_text().contains("Refrator") and tooltip.label.get_parsed_text().contains("0/2"), "The card explains the bypass separately from actual affinity")
	panels.switch_to_panel(0)
	await settle()
	await move_mouse(Vector2(630, 60))
	await hover_cell(GOTA)
	check(main.reader == first_reader and inscription.source_rune == drop, "Returning restores the first Reader and original Gota")

func exercise_read(receiver: RuneInstance) -> void:
	var grid: GridManager = main.grid_manager
	var panels: PanelManager = main._panel_manager
	var first_reader: Reader = main.reader
	var second_reader: Reader = panels.get_panel(1).reader
	for panel in main._panel_manager.get_unlocked_panels():
		panel.reader.reading_pace = null
		panel.reader.step_delay = 0.12
	panels.switch_to_panel(1)
	await move_mouse(Vector2(630, 60))
	await hover_cell(GOTA)
	check(inscription.preview, "Start from the second panel with ExplosÃ£o under the cursor")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(tooltip.focused_effect_index == 0, "Start round from a focused effect")
	var observed := {"notes": 0, "matched": true, "charged": false}
	var on_note := func(slot: GridSlot, rune: RuneInstance, _batch: int):
		if main.reader.is_running and main.reader.grid_manager.get_slot(slot.grid_position) == slot:
			observed.notes += 1
			if inscription.light.element_filter.reader != main.reader:
				observed.matched = false
			for element in rune.get_elements():
				if element not in inscription.light.element_filter.elements:
					observed.matched = false
	var bus := root.get_node("EventBus")
	bus.rune_activation_started.connect(on_note)
	main.game_manager.start_battle()
	check(no_insight() and tooltip.focused_effect_index == -1 and main.reader == first_reader, "Round clears focus and forecast and shows the first Reader under a stationary pointer")
	var clear_throughout := true
	var captured := false
	var saw_read := false
	var saw_second_reader := false
	var moved_cursor := false
	# Two active panels each finish their absorption and discharge.
	var deadline := Time.get_ticks_msec() + 18000
	while main.game_manager.current_phase == GameEnums.GamePhase.BATTLE and Time.get_ticks_msec() < deadline:
		await process_frame
		if inscription.light.crystal.visible and inscription.light.get_node("SceneExposure").visible:
			observed.charged = true
		clear_throughout = clear_throughout and no_insight()
		if not moved_cursor and main.reader.is_running:
			await hover_cell(LAGO)
			await wheel(MOUSE_BUTTON_WHEEL_DOWN)
			check(tooltip.focused_effect_index == -1 and no_insight(), "Wheel during the read keeps the planning forecast closed")
			moved_cursor = true
		if inscription.step == GOTA and main.reader == first_reader and first_reader.is_running:
			saw_read = true
			if capture and not captured:
				await snap("panel-inscription-reader")
				captured = true
		if second_reader.is_running and main.reader == second_reader and inscription.step == GOTA:
			saw_second_reader = true
	bus.rune_activation_started.disconnect(on_note)
	check(observed.notes > 0 and observed.matched, "Live activations feed the displayed panel's reader their effective elements")
	check(observed.charged and not inscription.light.get_node("SceneExposure").visible, "Crystal exposure runs during discharge and clears when combat ends")
	check(saw_read and moved_cursor and clear_throughout and no_insight(), "Reader passes through Gota while new hover stays out of combat")
	check(saw_second_reader, "Combat automatically shows the active second Reader")
	check(main.game_manager.current_phase != GameEnums.GamePhase.BATTLE, "Multi-panel round completes")
	check(main.reader == second_reader and panels.active_panel_index == 1, "The original planning selection survives the multi-panel read")
	check(grid.get_slot(BELOW).rune == receiver and receiver.permanent_buffs.get("activation_bonus", 0) == 1, "Surviving lower rune receives one permanent activation")
	check(grid.get_slot(GOTA).rune == null and grid.get_slot(GOTA).slot.has_specific_residue("mana_residue"), "Gota is destroyed and leaves mana residue on its original cell")
	check(grid.get_slot(BLAST).rune == null, "ExplosÃ£o destroys itself on the real read")
	check(enhanced_receiver.permanent_buffs.get("activation_bonus", 0) == 2, "The second Reader grants the two permanent activations forecast for the Enhancer")
