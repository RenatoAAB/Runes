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
var _images := RegEx.create_from_string("\\[img[^\\]]*\\][^\\[]*\\[/img\\]")
var _markup := RegEx.create_from_string("\\[[^\\]]+\\]")

func words(bbcode: String) -> String:
	var plain := _markup.sub(_images.sub(bbcode, " ", true), "", true)
	return " ".join(plain.replace("\u00a0", " ").replace("\n", " ").split(" ", false))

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
	var compact_first := tooltip.header.is_visible_in_tree() and tooltip.header.get_parsed_text() == "Derretimento" and tooltip.label.get_parsed_text().contains("Calor") and not tooltip.diagram.is_visible_in_tree()
	check(compact_first, "Inventory hover shows the compact Derretimento rule before Shift")
	if not compact_first:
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
	await shift(true)
	check(displayed_indices() == [0, 1, 2], "Renamed Gota keeps the lower charge, residue and destruction in execution order")
	await shift(false)
	main.grid_manager.remove_rune(GOTA)
	var repeated: GameEffect = sample.effects[0].duplicate()
	repeated.description_override = "Efeito repetido de ensaio"
	sample.effects = [repeated, repeated]
	await move_mouse(Vector2(630, 60))
	check(main.grid_manager.place_rune_instance(sample_rune, GOTA), "Place repeated-effect fixture")
	await hover_cell(GOTA)
	await exercise_rune_plate(sample_rune, main.grid_manager.get_slot(GOTA), "", "board")
	check(tooltip.label.get_parsed_text().count(repeated.description_override) == 2, "Duplicate effects keep both authored rows")
	main.grid_manager.remove_rune(GOTA)
	sample.description_override = "DescriÃ§Ã£o especÃ­fica de ensaio"
	await move_mouse(Vector2(630, 60))
	check(main.grid_manager.place_rune_instance(sample_rune, GOTA), "Place description override fixture")
	await hover_cell(GOTA)
	await exercise_rune_plate(sample_rune, main.grid_manager.get_slot(GOTA), "", "board")
	var display := tooltip.label.get_parsed_text()
	check(display.contains(sample.description_override) and not display.contains(repeated.description_override), "Rune-level override takes precedence over effect rows")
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
	await shift(true)
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(tooltip.notebook.meta.get_parsed_text().to_lower().contains("%d mana" % cost), "Focused page keeps the actual paid price")
	check(root.get_node("Stats").get_money() == cost and inventory.runes == before and manager.available_runes == [data], "Wheel preserves currency, inventory and stock")
	await button(true)
	await button(false)
	await shift(false)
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
	check_rune_plate(rune, slot, price, location)
	check(not tooltip.diagram.is_visible_in_tree(), "Hover opens the compact rule for " + identity)
	await wheel(MOUSE_BUTTON_WHEEL_DOWN, false)
	check(tooltip.focused_effect_index == -1 and not tooltip.diagram.is_visible_in_tree(), "The wheel alone leaves the compact rule selected for " + identity)
	await shift(true)
	var indices := displayed_indices()
	var ctx := EffectContext.new(rune, slot, BattleContext.new(main.grid_manager) if slot else null)
	ctx.can_evaluate = slot != null
	var focus_texts: Dictionary = NotebookContent.rune(rune, tooltip.effect_pages, "", price, ctx).get("focus_texts", {})
	check(tooltip.focused_effect_index == -1 and tooltip.diagram.focus_position == -1 and page_at_lower_left(), "Shift opens the anchored overview for " + identity)
	check(tooltip.header.is_visible_in_tree() and tooltip.header.get_parsed_text() == NotebookContent.ACCENTS.get(rune.data.rune_name, rune.data.rune_name), "Overview identifies " + identity)
	for element in GameEnums.normalize_elements(rune.get_elements()):
		check(tooltip.notebook.meta.text.contains(ElementIcons.ICON_PATHS[element]), "Overview uses the rune's elemental icon for %s in %s" % [element, identity])
	if not price.is_empty():
		check(tooltip.notebook.meta.get_parsed_text().to_lower().contains(price.to_lower()), "Overview keeps the price for " + identity)
	if rune.data.description_override.is_empty() and not expected_indices.is_empty():
		check(tooltip.diagram.is_visible_in_tree() and indices == expected_indices, "Shared overview follows the original execution order for " + identity)
		if rune.data.id == "gota":
			check(indices == [0, 1, 2], "Gota orders charge, residue and destruction the same way in " + location)
			await snap("panel-inscription-gota-" + location)
		for pos in indices.size():
			await wheel(MOUSE_BUTTON_WHEEL_DOWN, false)
			check_focused_page(rune, indices, pos, price, identity, focus_texts)
			if pos == 0 and rune.data.id == "derretimento":
				await shift(false)
				check(not tooltip.diagram.is_visible_in_tree() and tooltip.focused_effect_index == -1 and tooltip.label.get_parsed_text().contains("Calor"), "Releasing Shift restores the compact rule while focused in " + location)
				await shift(true)
				check(tooltip.diagram.focus_position == pos and tooltip.focused_effect_index == indices[pos], "Holding Shift again restores the same seal in " + location)
				if location != "board":
					await snap("panel-inscription-%s-foco" % location)
		await wheel(MOUSE_BUTTON_WHEEL_DOWN, false)
		check(tooltip.focused_effect_index == -1 and tooltip.diagram.focus_position == -1, "Forward wheel wraps to overview for " + identity)
		await wheel(MOUSE_BUTTON_WHEEL_UP, false)
		check_focused_page(rune, indices, indices.size() - 1, price, identity, focus_texts)
		await wheel(MOUSE_BUTTON_WHEEL_DOWN, false)
	else:
		await wheel(MOUSE_BUTTON_WHEEL_DOWN)
		var entry := NotebookContent.RuneEntries.text_for(rune.data)
		var expected := NotebookContent.rich(entry[0]) if not entry.is_empty() else rune.data.description_override
		check(tooltip.focused_effect_index == -1 and words(tooltip.label.text) == words(expected), "A single reading keeps its authored text and has no invented effect index for " + identity)
	await shift(false)
	check(not tooltip.diagram.is_visible_in_tree() and tooltip.focused_effect_index == -1, "Releasing Shift closes inspection for " + identity)

func check_focused_page(rune: RuneInstance, indices: Array[int], pos: int, price: String, identity: String, focus_texts: Dictionary) -> void:
	var index := indices[pos]
	var label := "%s, effect %d" % [identity, index]
	check(tooltip.focused_effect_index == index and tooltip.diagram.focus_position == pos and tooltip.diagram.is_visible_in_tree() and displayed_indices() == indices, "Focus highlights its own seal and preserves every sibling for " + label)
	if tooltip.diagram.pages.size() != indices.size():
		return
	for row in indices.size():
		var action := tooltip.diagram.get_node_or_null("Action%d" % row) as RichTextLabel
		var location := tooltip.diagram.get_node_or_null("Location%d" % row) as RichTextLabel
		var target := tooltip.diagram.get_node_or_null("Target%d" % row) as RichTextLabel
		check(action != null and action.is_visible_in_tree() and not action.text.is_empty() and target != null and target.is_visible_in_tree() and location != null and location.is_visible_in_tree() and not location.get_parsed_text().is_empty(), "Location, action and target of row %d remain engraved for %s" % [row, label])
		if row != pos or not action or not target or not location:
			continue
		var page: Dictionary = tooltip.diagram.pages[pos]
		var expected: String = words(focus_texts.get(index, page.text))
		check(page.index == index and words(tooltip.label.text) == expected and not expected.is_empty(), "Visible explanation belongs to " + label)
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
		if rune.data.id == "derretimento" and index == 0:
			check(not target.text.contains("sprites/runes") and location.get_parsed_text().contains("Aqui"), "Petrification identifies the cell independently of its occupant in " + identity)
		if rune.data.id == "fluxo":
			var rule := words(tooltip.label.text)
			check(rule.contains("+2 ativações") and rule.contains("próximo slot") and rule.contains("nesta rodada"),
				"Fluxo describes its actual two temporary activations and next-slot recipient in Portuguese for " + identity)
	if not rune.data.effects[index].description_override.is_empty():
		var entry := NotebookContent.RuneEntries.text_for(rune.data)
		var expected := rune.data.effects[index].description_override
		if not entry.is_empty():
			var focused := NotebookContent.RuneEntries.focused_rule(rune.data, entry[0], index)
			if not focused.is_empty(): expected = NotebookContent.rich(focused)
		check(words(tooltip.label.text).contains(words(expected)), "Focused page preserves the catalog rule or the custom effect override for " + label)
	if not price.is_empty():
		check(tooltip.notebook.meta.get_parsed_text().to_lower().contains(price.to_lower()), "Focused page keeps the offer price for " + label)


func page_at_lower_left() -> bool:
	var corner := tooltip.panel.get_global_transform() * Vector2(0, tooltip.panel.size.y)
	var area := viewport.get_visible_rect()
	return is_zero_approx(corner.x - area.position.x) and absf(corner.y - area.end.y) <= 3


func check_rune_plate(rune: RuneInstance, slot: GridSlot, price: String, location: String) -> void:
	var label := "%s in %s" % [rune.data.id, location]
	var title: String = NotebookContent.ACCENTS.get(rune.data.rune_name, rune.data.rune_name)
	check(tooltip.panel == tooltip.notebook and tooltip.panel.is_visible_in_tree() and tooltip.inspected_rune == rune
		and tooltip.header.get_parsed_text() == title, "The shared notebook identifies the hovered instance for " + label)
	var authored := NotebookContent.RuneEntries.text_for(rune.data)
	if not authored.is_empty():
		check(words(tooltip.label.text) == words(NotebookContent.rich(authored[0])), "Compact rule uses the catalog entry and its effect values for " + label)
	elif not rune.data.description_override.is_empty():
		check(tooltip.label.get_parsed_text().contains(rune.data.description_override), "Compact rule keeps the rune-level override for " + label)
	else:
		var ctx := EffectContext.new(rune, slot, BattleContext.new(main.grid_manager) if slot else null)
		ctx.can_evaluate = slot != null
		for page in TooltipBuilder.build_rune_effect_pages(rune, ctx, ctx.can_evaluate):
			check(words(tooltip.label.text).contains(words(page.text)), "Generic rule includes original effect %d for %s" % [page.index, label])
	check(page_at_lower_left() and viewport.get_visible_rect().has_point(center(tooltip.header)) and viewport.get_visible_rect().has_point(center(tooltip.notebook.meta)), "Notebook and its identifying text stay anchored in the lower left for " + label)
	for element in GameEnums.normalize_elements(rune.get_elements()):
		check(tooltip.notebook.meta.text.contains(ElementIcons.ICON_PATHS[element]), "Elemental identity for %s in %s" % [element, label])
	if location == "shop":
		check(not price.is_empty() and tooltip.notebook.meta.get_parsed_text().to_lower().contains(price.to_lower()), "Shop retains offer price for " + label)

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
	await shift(true)
	check(inscription.preview and FIRE in inscription.targets and BELOW in inscription.targets, "Entering inspection keeps both recipients in the overview")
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
	await shift(false)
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
	var seal := tooltip.diagram.get_node_or_null("Target0") as RichTextLabel
	check(seal != null and seal.is_visible_in_tree() and seal.text.contains(ElementIcons.ICON_PATHS[GameEnums.Element.EARTH]) and seal.get_parsed_text().contains(progress), "Lago's visible attunement seal identifies Earth and its contribution " + progress)


func exercise_board() -> void:
	var starter: RuneUI
	for cell in main.inventory_ui_slots:
		if cell.rune_ui and cell.rune_ui.rune_instance.data.id == "derretimento":
			starter = cell.rune_ui
	check(starter != null, "Derretimento is reachable from the initial inventory")
	if starter:
		await move_mouse(center(starter))
		check(tooltip.panel.visible and page_at_lower_left() and tooltip.header.get_parsed_text() == "Derretimento" and not tooltip.diagram.visible, "Inventory hover opens the anchored compact rule")
	for coord in main.grid_ui_slots:
		main.grid_manager.remove_rune(coord)
	place("derretimento", GOTA)
	await hover_cell(GOTA)
	check(inscription.preview and tooltip.panel.visible and page_at_lower_left() and not tooltip.diagram.visible, "The first starter rune opens the compact notebook in the lower left")
	await snap("panel-inscription-derretimento")
	await shift(true)
	check(tooltip.diagram.pages.size() == 2, "Derretimento shows petrification and panel heat")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	var stone_stamp := tooltip.diagram.get_node("Action0") as RichTextLabel
	check(tooltip.focused_effect_index == 0 and stone_stamp.text.contains("petrified.png") and inscription.stamped_cells == [GOTA], "First seal petrifies the current cell")
	await capture_cell_stamp(GOTA)
	await snap("panel-inscription-derretimento-petrificar")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	var heat_stamp := tooltip.diagram.get_node("Action1") as RichTextLabel
	check(tooltip.focused_effect_index == 1 and heat_stamp.text.contains("notebook/icons/heat.png") and tooltip.label.get_parsed_text().contains("painel"), "Second seal explains panel-wide heat")
	await shift(false)
	check(tooltip.label.get_parsed_text().contains("Calor") and tooltip.label.get_parsed_text().contains("Petrifique"), "Compact rule shows heat and petrification")
	main.grid_manager.remove_rune(GOTA)
	var drop := place("gota", GOTA)
	var receiver := place("labareda", BELOW)
	place("lago", LAGO)
	place("rocha", EARTH)
	place("labareda", FIRE)
	place("explosao", BLAST)
	await settle()
	await hover_cell(LAGO)
	await shift(true)
	check(inscription.preview and inscription.attuned_cells == [EARTH] and inscription.targets.is_empty(), "Lago shows contributing Earth before the bonus can apply")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check_lago_attunement("1/2")
	check(inscription.stamped_cells.is_empty() and (tooltip.diagram.get_node("Target0") as RichTextLabel).get_parsed_text().contains("1/2"), "Affinity progress updates in the focused rune card")
	check(mana_material(EARTH).get_shader_parameter("affinity_element") == GameEnums.Element.EARTH and mana_material(EARTH).get_shader_parameter("affinity_weight") > 0.0, "The Earth neighbor's real mana material receives the elemental pulse")
	place("quartzo", SECOND_EARTH)
	await settle()
	check(inscription.attuned_cells.size() == 2 and EARTH in inscription.attuned_cells and SECOND_EARTH in inscription.attuned_cells, "Stationary hover picks up second Earth")
	check_lago_attunement("2/2")
	check(tooltip.focused_effect_index == 0 and (tooltip.diagram.get_node("Target0") as RichTextLabel).get_parsed_text().contains("2/2"), "Grid change recomputes the condition on the same page")
	check(inscription.targets.size() == 3 and EARTH in inscription.targets and SECOND_EARTH in inscription.targets and FIRE in inscription.targets, "The bonus includes Fire and excludes the diagonal Gota")
	await snap("panel-inscription-lago")
	await hover_cell(GOTA)
	check(inscription.source_rune == drop and effect_page(0).shape_cells == [BELOW] and effect_page(0).target.contains(receiver.data.textures[0].resource_path), "Gota finds the exact source and receiver")
	check(mana_material(EARTH).get_shader_parameter("affinity_weight") == 0.0 and mana_material(BELOW).get_shader_parameter("insight_phase") >= 0.0, "Leaving Lago clears Earth attunement and starts mana flow at Gota's receiver")
	check(displayed_indices() == [0, 1, 2] and effect_page(2).shape_cells == [GOTA] and effect_page(1).shape_cells == [GOTA], "Local destruction and residue share the source socket")
	check(effect_page(0).amount == "+1" and effect_page(0).text.to_lower().contains("permanent"), "Permanent +1 belongs to the rune below")
	await snap("panel-inscription-gota")
	await shift(false)
	check(inscription.source_rune == drop and tooltip.panel.is_visible_in_tree() and tooltip.header.get_parsed_text() == "Gota" and not tooltip.diagram.visible, "Gota's compact rule keeps the board preview")
	await shift(true)
	check(inscription.source_rune == drop and tooltip.diagram.is_visible_in_tree() and tooltip.diagram.focus_position == -1, "Shift opens Gota's inscription and keeps the board preview")
	for index in [0, 1, 2]:
		await wheel(MOUSE_BUTTON_WHEEL_DOWN)
		check(tooltip.focused_effect_index == index and inscription.stamp_symbols == effect_page(index).symbols, "Wheel engraves the selected Gota action %d" % index)
		check(inscription.stamped_cells == ([BELOW] if index == 0 else [GOTA]) and (BELOW in inscription.lit_cells) == (index == 0), "The Gota seal and pulse agree about its recipient for effect %d" % index)
	await shift(false)
	check(tooltip.focused_effect_index == -1 and inscription.preview and inscription.stamped_cells.is_empty(), "Releasing Shift clears the selected Gota stamp and retains the overview")
	await shift(true)
	check(tooltip.focused_effect_index == 2 and inscription.stamped_cells == [GOTA], "Shift restores Gota's destruction and the matching board stamp")
	await wheel(MOUSE_BUTTON_WHEEL_UP)
	check(tooltip.focused_effect_index == 1, "Reverse wheel returns to residue")
	await wheel(MOUSE_BUTTON_WHEEL_UP)
	main.grid_manager.remove_rune(BELOW)
	await settle()
	check(inscription.preview and displayed_indices() == [0, 1, 2] and effect_page(0).shape_cells.is_empty() and inscription.stamped_cells.is_empty() and inscription.stamp_symbols.is_empty(), "Removing recipient disables the focused charge and keeps both local seals")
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
	blast_cell.slot.set_meta("accumulator_score_bonus", 37)
	main._on_grid_slot_changed(BLAST)
	root.get_node("Stats")._previous_round_score_by_rune["explosao"] = 23
	await shift(false)
	await hover_cell(BLAST)
	check(inscription.preview and inscription.source == BLAST and tooltip.focused_effect_index == -1, "Explosão opens at its own overview")
	check(tooltip.label.get_parsed_text().contains("200") and tooltip.label.get_parsed_text().contains("Calor"), "Explosão shows score and heat")
	await shift(true)
	var slot_notes: String = tooltip.label.get_parsed_text()
	check(inscription.preview and tooltip.panel.is_visible_in_tree() and slot_notes.contains("Neste slot") and slot_notes.contains("Bônus guardado") and slot_notes.contains("+37 pontos"), "Inspection keeps the board preview and the actual storage of the modified slot")
	check(tooltip.notebook.result.is_visible_in_tree() and tooltip.notebook.result.get_parsed_text().contains("+23"), "The notebook result retains previous-round statistics during inspection")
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
	await shift(true)
	await exercise_board_modifiers(drop)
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


func exercise_board_modifiers(drop: RuneInstance) -> void:
	var grid: GridManager = main.grid_manager
	grid.remove_rune(SECOND_EARTH)
	grid.remove_rune(EARTH)
	place("gota", EARTH)
	var target := Vector2i(2,1)
	enhanced_receiver = place("explosao", target)
	grid.get_slot(target).slot.apply_modifier(load("res://resources/slot_modifiers/slot_enhancer.tres"))
	grid.slot_changed.emit(target)
	await hover_cell(EARTH)
	check(effect_page(0).amount == "+2" and effect_page(0).shape_cells == [target], "Enhancer at Gota's receiver doubles the predicted permanent charge")
	grid.get_slot(LAGO).slot.apply_modifier(load("res://resources/slot_modifiers/slot_refractor.tres"))
	grid.slot_changed.emit(LAGO)
	await hover_cell(LAGO)
	check(inscription.attuned_cells.is_empty() and FIRE in inscription.targets, "Refractor allows Lago's bonus with no false Earth affinity")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	var gate := (tooltip.diagram.get_node("Target0") as RichTextLabel).get_parsed_text()
	check(gate.contains("Refractor") and gate.contains("0/2"), "The card explains the bypass separately from actual affinity")
	await hover_cell(GOTA)
	check(inscription.source_rune == drop, "Original Gota and enhanced recipient share the same board")

func exercise_read(receiver: RuneInstance) -> void:
	var grid: GridManager = main.grid_manager
	var reader: Reader = main.reader
	reader.reading_pace = null
	reader.step_delay = 0.12
	await move_mouse(Vector2(630, 60))
	await hover_cell(BLAST)
	check(inscription.preview and inscription.source == BLAST, "The board shows the forecast for the hovered Explosão")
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
	check(no_insight() and tooltip.focused_effect_index == -1 and main.reader == reader, "Round clears focus and forecast and shows the board Reader under a stationary pointer")
	var clear_throughout := true
	var captured := false
	var saw_read := false
	var moved_cursor := false
	var deadline := Time.get_ticks_msec() + 18000
	while main.game_manager.current_phase == GameEnums.GamePhase.BATTLE and Time.get_ticks_msec() < deadline:
		await process_frame
		if inscription.light.crystal.visible and inscription.light.get_node("SceneExposure").visible:
			observed.charged = true
		clear_throughout = clear_throughout and no_insight()
		if not moved_cursor and main.reader.is_running:
			await hover_cell(LAGO)
			await wheel(MOUSE_BUTTON_WHEEL_DOWN)
			check(tooltip.focused_effect_index == -1 and not tooltip.diagram.is_visible_in_tree() and no_insight(), "Wheel during the read keeps the planning diagram and forecast closed")
			moved_cursor = true
		if inscription.step == GOTA and main.reader == reader and reader.is_running:
			saw_read = true
			if capture and not captured:
				await snap("panel-inscription-reader")
				captured = true
	bus.rune_activation_started.disconnect(on_note)
	check(observed.notes > 0 and observed.matched, "Live activations feed the displayed panel's reader their effective elements")
	check(observed.charged and not inscription.light.get_node("SceneExposure").visible, "Crystal exposure runs during discharge and clears when combat ends")
	check(saw_read and moved_cursor and clear_throughout and no_insight(), "Reader passes through Gota while new hover stays out of combat")
	check(main.game_manager.current_phase != GameEnums.GamePhase.BATTLE, "The round completes")
	check(main.reader == reader and main._panel_manager.get_panel(1) == null, "The same board and Reader return to planning")
	check(grid.get_slot(BELOW).rune == receiver and receiver.permanent_buffs.get("activation_bonus", 0) == 1, "Surviving lower rune receives one permanent activation")
	check(grid.get_slot(GOTA).rune == null and grid.get_slot(GOTA).slot.has_specific_residue("mana_residue"), "Gota is destroyed and leaves mana residue on its original cell")
	check(grid.get_slot(BLAST).rune != null and grid.get_slot(BLAST).rune.data.id == "explosao", "Explosão survives its real read")
	check(enhanced_receiver.permanent_buffs.get("activation_bonus", 0) == 2, "The Reader grants the two permanent activations forecast for the Enhancer")
