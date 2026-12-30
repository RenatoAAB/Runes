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

func no_insight() -> bool:
	return not inscription.preview and inscription.lit_cells.is_empty() and inscription.attuned_cells.is_empty()

func verify_single_sheet() -> void:
	var starter: RuneData = load("res://resources/runes/common/rune_derretimento.tres")
	var old_rune: RuneInstance = main.inventory_manager.get_rune_at(0)
	main.inventory_manager.set_rune_at(0, RuneInstance.new(starter))
	await settle()
	await move_mouse(center(main.inventory_ui_slots[0].rune_ui))
	var rule := tooltip.label.get_parsed_text()
	check(tooltip.header.get_parsed_text() == "Derretimento" and rule.contains("Calor"), "Inventory hover opens Derretimento")
	await shift(true)
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(tooltip.label.get_parsed_text() == rule and tooltip.header.get_parsed_text() == "Derretimento", "Shift and wheel never replace the inscription with a separate view")
	await shift(false)
	await move_mouse(Vector2(630, 60))
	main.inventory_manager.set_rune_at(0, old_rune)

func forecast(kind: String, receiver: Vector2i, origin := Vector2i(-1,-1)) -> bool:
	for event in inscription.resonance.plan:
		if event.kind == kind and event.target == receiver and (origin.x < 0 or origin == event.origin):
			return true
	return false

func exercise_resonance() -> void:
	var grid: GridManager = main.grid_manager
	await move_mouse(Vector2(630,60))
	for coord in main.grid_ui_slots:
		grid.remove_rune(coord)
	var life := RuneInstance.new(load("res://resources/runes/epic/rune_vida.tres"))
	var luz := RuneInstance.new(load("res://resources/runes/uncommon/rune_luz.tres"))
	var home := grid.get_slot(SECOND_EARTH)
	var left := grid.get_slot(GOTA)
	grid.place_rune_instance(life,SECOND_EARTH)
	grid.place_rune_instance(luz,GOTA)
	place("rocha", LAGO)
	place("chuva",Vector2i(1,2))
	var dest := Vector2i(2,1)
	await settle()
	await hover_cell(SECOND_EARTH)
	check(forecast("heat",SECOND_EARTH) and not forecast("ghost",dest), "Unbound Vida can generate heat but cannot create")
	left.loose_souls = 1
	grid.slot_changed.emit(GOTA)
	await settle()
	check(not forecast("bind",SECOND_EARTH) and not forecast("ghost",dest), "An adjacent soul cannot bind Vida")
	left.loose_souls = 0
	grid.slot_changed.emit(GOTA)
	home.loose_souls = 1
	grid.slot_changed.emit(SECOND_EARTH)
	await settle()
	check(forecast("bind",SECOND_EARTH) and forecast("ghost",dest,SECOND_EARTH), "Stationary hover predicts the local soul before duplication")
	await hover_cell(GOTA)
	check(forecast("ghost",dest,SECOND_EARTH) and forecast("score_permanent",GOTA,SECOND_EARTH), "Luz uses a ghost and only gains when a copy is possible")
	check(not life.alive and home.loose_souls == 1 and grid.get_slot(dest).is_empty() and luz.permanent_buffs.is_empty(), "Inspection never commits payment, birth or passive reward")
	life.current_activations = life.get_max_activations()
	grid.slot_changed.emit(SECOND_EARTH)
	await settle()
	check(not forecast("ghost",dest) and not forecast("score_permanent",GOTA), "Spent Vida gives Luz no prospective bonus")
	life.current_activations = 0
	life.alive = true
	home.loose_souls = 0
	grid.slot_changed.emit(SECOND_EARTH)
	await hover_cell(SECOND_EARTH)
	check(not forecast("bind",SECOND_EARTH) and forecast("ghost",dest), "Living Vida does not pay a second soul")
	await move_mouse(Vector2(630,60))
	grid.remove_rune(SECOND_EARTH)
	grid.remove_rune(Vector2i(1,2))
	var lab := RuneInstance.new(load("res://resources/runes/epic/rune_instabilidade.tres"))
	grid.place_rune_instance(lab,SECOND_EARTH)
	await settle()
	await hover_cell(SECOND_EARTH)
	check(not forecast("ghost",Vector2i(1,2)), "No payment, no projected model")
	left.loose_souls = 1
	grid.slot_changed.emit(GOTA)
	await settle()
	check(forecast("sacrifice",SECOND_EARTH,GOTA) and forecast("ghost",Vector2i(1,2)) and left.loose_souls==1, "Transformação previews the adjacent sacrifice before copying")
	place("gota",Vector2i(1,2))
	await settle()
	check(not forecast("sacrifice",SECOND_EARTH) and not forecast("ghost",Vector2i(1,2)), "Blocked destination also cancels the sacrifice")
	await move_mouse(Vector2(630,60))
	left.loose_souls = 0
	for coord in [SECOND_EARTH,GOTA,Vector2i(1,2)]:
		grid.remove_rune(coord)
	place("quartzo",FIRE)
	place("ametista",SECOND_EARTH)
	place("rocha",BLAST)
	await settle()
	await hover_cell(FIRE)
	check(forecast("formation",SECOND_EARTH) and not forecast("formation",BLAST) and forecast("score_permanent",FIRE), "Quartzo reaches around a corner but not across diagonals")
	grid.remove_rune(LAGO)
	await settle()
	check(not forecast("formation",SECOND_EARTH) and not forecast("score_permanent",FIRE), "Removing a bridge recomputes the formation")
	await move_mouse(Vector2(630,60))
	grid.remove_rune(SECOND_EARTH)
	left.slot.apply_residue("mana_anomaly")
	grid.slot_changed.emit(GOTA)
	var change := RuneInstance.new(load("res://resources/runes/uncommon/rune_mudanca.tres"))
	grid.place_rune_instance(change,SECOND_EARTH)
	await settle()
	var dust: ResidueVisual = main.grid_ui_slots[GOTA].residue_visual
	check(dust.get_current_residue_id()=="mana_residue" and "mana_anomaly" in left.slot.get_residue_ids(), "Mudança immediately presents Mana and preserves the original residue")
	grid.remove_rune(SECOND_EARTH)
	await settle()
	check(dust.get_current_residue_id()=="mana_anomaly", "Removing Mudança restores the anomaly before a read")
	left.slot.clear_residues()
	grid.slot_changed.emit(GOTA)
	grid.place_rune_instance(RuneInstance.new(load("res://resources/runes/legendary/rune_humano.tres")),SECOND_EARTH)
	await settle()
	await hover_cell(SECOND_EARTH)
	check(inscription.resonance.plan.is_empty(), "Humano does not expose the secret")
	await move_mouse(Vector2(630,60))
	for coord in [FIRE,SECOND_EARTH,BLAST]:
		grid.remove_rune(coord)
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
		await verify_single_sheet()
		await exercise_catalog()
		await exercise_resonance()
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
	await exercise_offer_positions(shop, catalog)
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
	check(tooltip.header.get_parsed_text() == sample.rune_name, "Renamed rune keeps its identity")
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
	sample.description_override = "Descrição específica de ensaio"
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

func exercise_offer_positions(shop: ShopUI, catalog: Array[RuneData]) -> void:
	var market := shop.shop_manager
	var inventory: InventoryManager = main.inventory_manager
	var old_money: int = root.get_node("Stats").get_money()
	var old_picks := market.free_rune_picks
	var old_runes := inventory.runes
	var slots := shop.purchasable_runes_container.get_children()
	market.available_runes.assign(catalog.slice(0, 3))
	market.free_rune_picks = 1
	set_money(100)
	shop._refresh_rune_shop()
	await settle()
	var left: RuneUI = slots[0].rune_ui
	var right: RuneUI = slots[2].rune_ui
	await click_control(slots[1])
	check(is_instance_valid(left) and is_instance_valid(right) and slots[0].rune_ui == left and slots[2].rune_ui == right, "Untouched offers retain their hover and animation controls")
	check(slots[1].rune_ui == null and slots[0].rune_ui != null and slots[2].rune_ui != null and slots[0].rune_ui.rune_instance.data == catalog[0] and slots[2].rune_ui.rune_instance.data == catalog[2], "Buying the middle rune leaves both other offers in their original slots")
	await snap("shop-middle-sold")
	await click_control(slots[1])
	check(root.get_node("Stats").get_money() == 100 and inventory.runes.size() == old_runes.size() + 1 and market.free_rune_picks == 0, "Clicking a sold slot cannot spend mana or buy another rune")
	await click_control(slots[2])
	check(slots[0].rune_ui != null and slots[1].rune_ui == null and slots[2].rune_ui == null, "The second purchase leaves only the unsold left rune")
	check(inventory.runes.size() == old_runes.size() + 2 and inventory.runes.back().data == catalog[2] and root.get_node("Stats").get_money() == 100 - ShopConfig.get_rune_buy_price(catalog[2].rarity), "The right offer still sells at its own price and index")
	for copy in inventory.runes:
		if copy not in old_runes: inventory.remove_rune(copy)
	market.free_rune_picks = old_picks
	set_money(old_money)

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
	check(tooltip.notebook.meta.get_parsed_text().to_lower().contains("%d mana" % cost), "The sheet keeps the actual paid price")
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
	check_rune_plate(rune, slot, price, location)
	var rule := tooltip.label.get_parsed_text()
	await wheel(MOUSE_BUTTON_WHEEL_DOWN, false)
	check(tooltip.inspected_rune == rune and tooltip.label.get_parsed_text() == rule, "Wheel keeps the entire rule for %s in %s" % [rune.data.id, location])

func book_on_screen() -> bool:
	return tooltip.notebook.is_visible_in_tree() and viewport.get_visible_rect().intersects(tooltip.notebook.get_global_rect())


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
	check(book_on_screen() and tooltip.header.is_visible_in_tree() and tooltip.notebook.meta.is_visible_in_tree(), "Notebook identifies the rune on screen for " + label)
	for element in GameEnums.normalize_elements(rune.get_elements()):
		check(tooltip.notebook.meta.text.contains(ElementIcons.ICON_PATHS[element]), "Elemental identity for %s in %s" % [element, label])
	if location == "shop":
		check(not price.is_empty() and tooltip.notebook.meta.get_parsed_text().to_lower().contains(price.to_lower()), "Shop retains offer price for " + label)

func exercise_distinct_targets() -> void:
	var data: RuneData = load("res://resources/runes/common/rune_gota.tres").duplicate()
	data.id = "two_directions"
	data.rune_name = "Duas direções"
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
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(inscription.targets.size() == 2 and FIRE in inscription.targets and BELOW in inscription.targets, "Wheel preserves both directional receivers")
	check(forecast("charge_permanent", FIRE) and forecast("charge_permanent", BELOW), "Planning shows both charge transfers")
	await shift(false)
	check(top.permanent_buffs.is_empty() and bottom.permanent_buffs.is_empty(), "Browsing recipients grants no charges")
	await grab(main.grid_ui_slots[GOTA].rune_ui)
	check(no_insight(), "Dragging a rune resets its focus and pulses")
	await move_mouse(Vector2(630, 60), true)
	await button(false)
	await hover_cell(GOTA)
	check(inscription.targets.size() == 2, "Returning after rejected drag restores the overview")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await hover_cell(BELOW)
	check(inscription.source_rune == bottom, "Hovering another rune resets its page")
	await wheel(MOUSE_BUTTON_WHEEL_UP)
	await move_mouse(Vector2(630, 60))
	check(not tooltip.panel.visible and no_insight(), "Leaving a rune closes the plate and clears its pulse")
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

func exercise_board() -> void:
	var starter: RuneUI
	for cell in main.inventory_ui_slots:
		if cell.rune_ui and cell.rune_ui.rune_instance.data.id == "derretimento":
			starter = cell.rune_ui
	check(starter != null, "Derretimento is reachable from the initial inventory")
	if starter:
		await move_mouse(center(starter))
		check(tooltip.panel.visible and book_on_screen() and tooltip.header.get_parsed_text() == "Derretimento", "Inventory hover opens the anchored compact rule")
	for coord in main.grid_ui_slots:
		main.grid_manager.remove_rune(coord)
	place("derretimento", GOTA)
	await hover_cell(GOTA)
	check(inscription.preview and tooltip.panel.visible and book_on_screen(), "The first starter rune opens the compact notebook in the lower left")
	await snap("panel-inscription-derretimento")
	check(tooltip.label.get_parsed_text().contains("Calor") and tooltip.label.get_parsed_text().contains("Cristalize"), "Compact rule shows heat and petrification")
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
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(forecast("earth",LAGO,EARTH) and not forecast("charge_shift",EARTH), "Earth contributes before Lago can grant a charge")
	place("quartzo", SECOND_EARTH)
	await settle()
	check(inscription.attuned_cells.size() == 2 and EARTH in inscription.attuned_cells and SECOND_EARTH in inscription.attuned_cells, "Stationary hover picks up second Earth")
	check(forecast("charge_shift", EARTH), "Second Earth enables the charge forecast")
	check(inscription.targets.size() == 3 and EARTH in inscription.targets and SECOND_EARTH in inscription.targets and FIRE in inscription.targets, "The bonus includes Fire and excludes the diagonal Gota")
	await snap("panel-inscription-lago")
	await hover_cell(GOTA)
	check(inscription.source_rune == drop and BELOW in inscription.targets, "Gota finds the exact source and receiver")
	check(not forecast("earth",LAGO,EARTH) and forecast("charge_permanent",BELOW,GOTA), "Switching from Lago to Gota changes contribution to incoming charge")
	await snap("panel-inscription-gota")
	check(inscription.source_rune == drop and tooltip.panel.is_visible_in_tree() and tooltip.header.get_parsed_text() == "Gota", "Gota's compact rule keeps the board preview")
	await shift(true)
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(inscription.preview and BELOW in inscription.targets and tooltip.header.get_parsed_text() == "Gota", "Shift cannot select or filter a planning effect")
	await shift(false)
	main.grid_manager.remove_rune(BELOW)
	await settle()
	check(inscription.preview and not forecast("charge_permanent", BELOW, GOTA), "A missing recipient cancels the charge forecast")
	check(main.grid_manager.place_rune_instance(receiver, BELOW), "Restore original recipient")
	await settle()
	check(forecast("charge_permanent", BELOW, GOTA), "Stationary hover tracks the restored recipient")


	check(int(receiver.permanent_buffs.get("activation_bonus", 0)) == 0 and main.grid_manager.get_slot(GOTA).rune == drop and not main.grid_manager.get_slot(GOTA).slot.has_specific_residue("mana_residue"), "Repeated inspection does not execute any of the effects")
	await grab(main.grid_ui_slots[GOTA].rune_ui)
	check(no_insight(), "Drag clears forecast and examination")
	await move_mouse(Vector2(630, 60), true)
	await button(false)
	check(main.grid_manager.get_slot(GOTA).rune == drop, "Rejected drop preserves Gota")
	var blast_cell: GridSlot = main.grid_manager.get_slot(BLAST)
	blast_cell.slot.apply_modifier(load("res://resources/slot_modifiers/slot_accumulator.tres"))
	blast_cell.slot.equipment.stored_score = 37
	main._on_grid_slot_changed(BLAST)
	root.get_node("Stats")._previous_round_score_by_rune["explosao"] = 23
	await hover_cell(BLAST)
	check(inscription.preview and inscription.source == BLAST, "Explosão opens at its own overview")
	check(tooltip.label.get_parsed_text().contains("200") and tooltip.label.get_parsed_text().contains("Calor"), "Explosão shows score and heat")
	var slot_notes: String = tooltip.label.get_parsed_text()
	check(not tooltip.label.get_parsed_text().contains("Neste slot") and "permanent" in tooltip.notebook.engraving.marks, "An occupied modified slot uses a glyph beside the rule")
	var key := InputEventKey.new()
	key.keycode = KEY_ALT
	key.pressed = true
	viewport.push_input(key, true)
	await move_mouse(tooltip.notebook.motion.position + Vector2(30,19) + Vector2(8,173))
	var note := tooltip.notebook.explanation
	check(tooltip.notebook.header.get_parsed_text() == "Explosão" and tooltip.panel.is_visible_in_tree() and note.is_visible_in_tree() and note.get_parsed_text().contains("Bônus guardado") and note.get_parsed_text().contains("+37 pontos"), "Alt over the installed modifier reveals its actual stored bonus")
	check(note.get_content_height() <= note.size.y, "Stored bonus and modifier rule fit the facing leaf")
	await snap("caderno-acumulador")
	key.keycode = KEY_ESCAPE
	viewport.push_input(key, true)
	await settle()
	check(not tooltip.notebook.result.visible and tooltip.notebook.result.get_parsed_text().is_empty() and not slot_notes.contains("+23"), "Planning excludes previous-round totals while preserving current slot bonuses")
	await hover_cell(FIRE)
	check(inscription.preview and inscription.source == FIRE and tooltip.panel.is_visible_in_tree() and tooltip.header.get_parsed_text().contains("Labareda"), "Ordinary rune uses the planning plate with its name")
	await hover_cell(GOTA)
	await move_mouse(Vector2(630, 60))
	check(no_insight(), "Leaving the panel clears the forecast")
	check(inscription.resonance.plan.is_empty() and inscription.resonance._muted.is_empty(), "Leaving the board clears both forecast and all temporary poses")
	await hover_cell(GOTA)
	main.grid_manager.remove_rune(GOTA)
	place("labareda", GOTA)
	await settle()
	check(inscription.preview and tooltip.panel.is_visible_in_tree() and tooltip.header.get_parsed_text().contains("Labareda"), "Replacing the hovered Gota restores the replacement rune's plate")
	main.grid_manager.remove_rune(GOTA)
	check(main.grid_manager.place_rune_instance(drop, GOTA), "Restore original Gota")
	await settle()
	check(inscription.source_rune == drop, "Stationary hover finds the restored Gota")
	await exercise_board_modifiers(drop)
	await exercise_read(receiver)

func exercise_board_modifiers(drop: RuneInstance) -> void:
	var grid: GridManager = main.grid_manager
	grid.remove_rune(SECOND_EARTH)
	grid.remove_rune(EARTH)
	place("gota", EARTH)
	var target := Vector2i(2,1)
	enhanced_receiver = place("rocha", target)
	grid.get_slot(target).slot.apply_modifier(load("res://resources/slot_modifiers/slot_enhancer.tres"))
	grid.slot_changed.emit(target)
	await hover_cell(EARTH)
	check(target in inscription.targets and forecast("charge_permanent", target, EARTH), "Enhanced receiver stays in the charge forecast")
	grid.get_slot(LAGO).slot.apply_modifier(load("res://resources/slot_modifiers/slot_refractor.tres"))
	place("rocha", SECOND_EARTH)
	grid.slot_changed.emit(LAGO)
	await hover_cell(LAGO)
	check(target in inscription.attuned_cells and SECOND_EARTH in inscription.attuned_cells and FIRE in inscription.targets, "Refractor lets a diagonal Pedra complete Lago's pair")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(FIRE in inscription.targets, "Wheel does not alter the Refractor reach")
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
	check(inscription.preview and inscription.source == BLAST, "The forecast remains active before reading")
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
	check(no_insight() and main.reader == reader, "Round clears the forecast and shows the board Reader under a stationary pointer")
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
			check(no_insight(), "Wheel during the read keeps the planning forecast closed")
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
