extends "res://tests/test_rune_interactions.gd"
## Real panel input plus model/lifecycle checks for the approved piece-owned mana.

func item_for(piece: SlotPieceInstance) -> ItemUI:
	for slot in main.inventory_ui_slots:
		if slot.item_ui and slot.item_ui.item_instance==piece:return slot.item_ui
	return null

func drag_item(item: ItemUI,target: Vector2) -> void:
	await move_mouse(center(item));await button(true)
	await move_mouse(pointer+Vector2(16,0),true)
	check(viewport.gui_is_dragging(),"Real pointer begins piece drag")
	await move_mouse(target,true);await button(false)

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):quit(1);return
	test_mature_constructor()
	test_half_speed_clock()
	capture="--capture" in OS.get_cmdline_user_args()
	EffectLogger.enabled=false
	main=load("res://scenes/main.tscn").instantiate()
	viewport=SubViewport.new();viewport.size=Vector2i(640,360);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var host := SubViewportContainer.new()
	host.size = Vector2(640,360)
	root.size = Vector2i(640,360)
	root.add_child(host);host.add_child(viewport);viewport.add_child(main);current_scene=host
	await settle();main._on_view_panel_requested();await settle()
	await test_drag_rotation()
	var panel: PanelInstance=main._panel_manager.get_panel(0)
	var starter: ManaPieceVisual=panel.mana_visual_groups[0]
	check(panel.mana_visual_groups.size()==1 and starter.cells.size()==9,"Starter3x3 is one real piece domain")
	check(starter.topology_texture!=null and starter.topology_joints.size()==12,"Starter binds cached topology with four crossings and eight attachments")
	var slot: SlotUI=main.grid_ui_slots[Vector2i(0,0)]
	check(slot._mana_group==starter and slot._slot_sprite.material==slot._mana_material,"Production SlotUI binds mana automatically without fixture parameters")
	for inventory in main.inventory_ui_slots:check(inventory._mana_material==null,"Inventory has no panel mana material")
	var saved: GridSlot=slot.current_slot_data
	for context in [SlotUI.SlotContext.INVENTORY,SlotUI.SlotContext.SHOP,SlotUI.SlotContext.RELIC]:
		slot.set_slot_context(context);check(slot._mana_material==null,"Non-panel context clears material")
	slot.set_slot_context(SlotUI.SlotContext.PANEL)
	check(slot._mana_group==starter,"Returning to PANEL restores material without unrelated update")
	slot.set_locked_state(false);check(slot._mana_material==null,"Locked state removes mana")
	slot.set_locked_state(true);slot.update_slot_info(saved)
	check(slot._mana_group==starter,"Unlock refresh restores original group")
	var original_map:=starter.topology_texture
	starter.manual_stepping=true
	var old_field:=starter.heights.duplicate();var old_phase:=starter.phase_seconds
	main._generate_grid_ui();await settle()
	check(main.grid_ui_slots[Vector2i(0,0)]._mana_group==starter and starter.heights==old_field and starter.phase_seconds==old_phase and starter.topology_texture==original_map,"Rebuild preserves shared field, phase and cached map")
	starter.manual_stepping=false
	var before:=starter.step_count;await create_timer(0.12).timeout
	check(starter.step_count>before,"Visible production panel advances continuously")
	set_money(50);main._on_enter_shop_pressed();await settle()
	before=starter.step_count;await create_timer(0.12).timeout
	check(starter.step_count==before,"Shop view pauses hidden panel simulation and cost")
	main._on_view_panel_requested();await settle()
	await create_timer(0.12).timeout
	check(starter.step_count>before and main.grid_ui_slots[Vector2i(0,0)]._mana_group==starter,"Returning from shop resumes the same field")
	main._extra_inventory.clear_all()
	var piece:=SlotPieceInstance.new(load("res://resources/slot_pieces/piece_l_shape.tres"))
	main._extra_inventory.add_slot_piece(piece);await settle()
	var openings: Array[int] = []
	var record_open := func(kind: StringName):
		if kind == &"open" or kind == &"crack":
			openings.append(Engine.get_process_frames())
	main.shop_ui.feedback.gesture_started.connect(record_open)
	var group_count:=panel.mana_visual_groups.size()
	await drag_item(item_for(piece),Vector2(620,15))
	check(main._extra_inventory.get_available_slot_pieces().has(piece) and panel.mana_visual_groups.size()==group_count,"Cancelled drag preserves inventory and group identities")
	await drag_item(item_for(piece),center(main.grid_ui_slots[Vector2i(0,0)]))
	check(main._extra_inventory.get_available_slot_pieces().has(piece) and panel.mana_visual_groups.size()==group_count,"Rejected overlap creates no group and consumes nothing")
	await drag_item(item_for(piece),center(main.grid_ui_slots[Vector2i(3,0)]))
	check(not main._extra_inventory.get_available_slot_pieces().has(piece) and panel.mana_visual_groups.size()==group_count+1,"Real valid drop consumes one item and creates one group")
	for coord in [Vector2i(3,0), Vector2i(3,1), Vector2i(4,1)]:
		check(main.grid_ui_slots[coord].has_node("StoneAssembly"), "Each newly opened cell starts carving on the valid drop")
	check(not main.grid_ui_slots[Vector2i.ZERO].has_node("StoneAssembly"), "Starter cells stay untouched")
	var added: ManaPieceVisual=panel.mana_visual_groups[-1]
	check(added.cells.size()==3 and added.phase_seconds!=starter.phase_seconds,"Placed L has its own domain and stable distinct phase")
	check(added.loop_seeded and added.energy()>0.001,"Actual placement immediately starts in mature loop at current panel epoch")
	check(main.grid_ui_slots[Vector2i(3,0)]._mana_group==added,"Placed piece automatically receives selected appearance")
	await create_timer(0.13).timeout
	check(openings.size() == 3 and openings[0] < openings[2], "A three-cell expansion seats its sockets successively")
	main.shop_ui.feedback.gesture_started.disconnect(record_open)
	await snap("mana-real-placement")
	await create_timer(0.9).timeout
	for coord in added.cells:
		check(not main.grid_ui_slots[coord].has_node("StoneAssembly") and main.grid_ui_slots[coord]._mana_group == added, "Finished carving leaves the same live mana group")
	# Exercise every installed piece type at all four existing model rotations,
	# retaining shape order (modifier index mapping) through actual mouse drops.
	for name in ["piece_single","piece_domino_gold","piece_l_shape","piece_tetromino_t"]:
		for rotation in range(4):
			panel.full_reset();main._generate_grid_ui();main._extra_inventory.clear_all();await settle()
			var instance:=SlotPieceInstance.new(load("res://resources/slot_pieces/"+name+".tres"))
			for j in rotation:instance.rotate_clockwise()
			var shape:=instance.get_current_shape().duplicate()
			var anchor:=Vector2i(-1,-1)
			for y in 5:
				for x in 5:
					if anchor.x<0 and panel.can_place_piece(shape,Vector2i(x,y)):anchor=Vector2i(x,y)
			check(anchor.x>=0,"Legal anchor exists for "+name+" rotation"+str(rotation))
			if anchor.x<0:continue
			main._extra_inventory.add_slot_piece(instance);await settle()
			await drag_item(item_for(instance),center(main.grid_ui_slots[anchor]))
			check(panel.mana_visual_groups.size()==2,"Actual rotated placement creates exactly one group")
			if panel.mana_visual_groups.size()!=2:continue
			var group: ManaPieceVisual=panel.mana_visual_groups[1]
			var expected: Array[Vector2i]=[]
			for c in shape:expected.append(anchor+c)
			check(group.cells==expected and instance.get_current_shape()==shape,"Rotated piece keeps exact ordered membership")
			var bound:=true
			for c in expected:bound=bound and main.grid_ui_slots[c]._mana_group==group and main.grid_ui_slots[c]._mana_material.get_shader_parameter("opening_map")==group.topology_texture
			check(bound,"All rotated cells share one topology map and wave field")
			check(group.topology_joints.all(func(j):return j.complete),"All generated rotated joints fit completely")
	# Leaving the board for the shop freezes its simulation and preserves each piece.
	panel.full_reset();main._generate_grid_ui();await settle()
	starter=panel.mana_visual_groups[0]
	main._on_enter_shop_pressed();await settle()
	var tick: int=panel.mana_visual_clock.tick
	old_field=starter.heights.duplicate()
	await create_timer(0.15).timeout
	check(panel.mana_visual_clock.tick==tick and starter.heights==old_field,"The shop freezes the board's clock and field together")
	main._on_view_panel_requested();await settle()
	check(main.grid_ui_slots[Vector2i(0,0)]._mana_group==starter,"Returning to the board restores the same piece")
	panel.full_reset();await settle()
	check(panel.mana_visual_groups.size()==1 and panel.mana_visual_groups[0]!=starter,"Full reset discards old groups and rebuilds starter")
	check(panel.mana_visual_groups[0].loop_seeded and panel.mana_visual_groups[0].energy()>0.001,"Reset constructs an already moving starter")
	check(main.grid_ui_slots[Vector2i(0,0)]._mana_group==panel.mana_visual_groups[0],"Full reset rebinds visible material through existing signals")
	await test_bench_feedback()
	await test_fountain_pedestals()
	await create_timer(0.65).timeout
	FileAccess.open("res://tests/mana-results.json",FileAccess.WRITE).store_string(JSON.stringify(cases,"\t"))
	print("MANA INTEGRATION: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func test_bench_feedback() -> void:
	var shop: ShopUI = main.shop_ui
	var events: Array[StringName] = []
	var record := func(kind: StringName): events.append(kind)
	shop.feedback.gesture_started.connect(record)
	await move_mouse(center(main.enter_shop_button))
	await button(true)
	await button(false)
	check(shop.visible and events.count(&"water") == 1, "Opening the shop releases one ripple")
	var stats := root.get_node("Stats")
	var balance: int = stats.get_money()
	stats.run.money = 0
	var piece: SlotPieceData = load("res://resources/slot_pieces/piece_single.tres")
	shop.shop_manager.available_pieces.assign([piece])
	shop.shop_manager._available_piece_rotations.assign([0])
	shop._refresh_pieces_shop()
	await settle()
	var origin := shop.purchasable_pieces_container.get_child(0) as SlotUI
	await move_mouse(center(origin))
	await button(true)
	await button(false)
	check(events.count(&"refused") == 1 and not events.has(&"delivery") and shop.shop_manager.available_pieces.has(piece), "Insufficient Mana signals the pouch and preserves the offer")
	stats.run.money = 80
	await button(true)
	await button(false)
	await settle()
	check(events.count(&"delivery") == 1 and shop.shop_manager.available_pieces.is_empty(), "The actual kit purchase has one flight to its inventory slot")
	var surface: Node = shop.get_node("RunePresentation")
	var repeat: Control = shop.get_node("ElementPedestals/Repeat")
	var money: int = stats.get_money()
	var old: Array = surface.snapshot()
	await move_mouse(center(repeat))
	await button(true)
	await button(false)
	check(events.count(&"pedestal") == 1 and stats.get_money() == money-1 and surface.renewal_time >= 0.0, "Neutral pedestal begins a single paid regeneration")
	check(not old.is_empty() and surface._previous == old, "Only the old engraved faces sink")
	var inventory: Array = shop.shop_manager.available_runes.duplicate()
	await move_mouse(Vector2(265, 264))
	for frame in 48:
		if surface.renewal_time < 0.0 or surface.renewal_time >= 0.48:
			break
		await process_frame
	await snap("r9-regeneracao")
	check(surface._emerged and surface.renewal_time >= 0.0 and not surface.states[0].visual.visible, "New engravings rise from the pool without duplicated static faces")
	await create_timer(0.45).timeout
	check(surface.renewal_time < 0.0 and surface._previous.is_empty() and surface.states[0].visual.visible and shop.shop_manager.available_runes == inventory, "Hover targets and paid stock survive the tide")
	stats.run.money = 0
	await move_mouse(center(repeat))
	await button(true)
	await button(false)
	check(events.count(&"pedestal") == 1 and surface.renewal_time < 0.0 and shop.shop_manager.available_runes == inventory, "A rejected pedestal never regenerates an offer")
	stats.run.money = money - 1
	await move_mouse(center(shop.get_node("ElementPedestals/Fire")))
	await button(true)
	await button(false)
	check(surface.renewal_time >= 0.0 and events.count(&"pedestal") == 2, "An elemental pedestal pulses at the selected stone")
	await move_mouse(center(shop.purchasable_runes_container.get_child(0)))
	check(surface.renewal_time < 0.0 and surface.states[0].visual.visible, "Hover reveals the current rune immediately")
	await move_mouse(Vector2(265, 264))
	var light: Node = shop.get_node("FountainArt/RoomLighting")
	check(shop.shop_manager.buy_overclock(), "A real overclock transaction succeeds")
	await create_timer(0.72).timeout
	check(light.tubes.vent_time >= 0 and light.tubes.animation == "surge", "Vents use the furnace clock")
	await snap("r9-vapor")
	await create_timer(1.95).timeout
	check(light.heated and light.tubes.vent_time < 0 and light.tubes.animation == "idle", "Tubes rest once, keeping the purchased state")
	var bought: SlotPieceInstance = main._extra_inventory.slot_pieces[-1]
	money = stats.get_money()
	if DisplayServer.get_name() == "headless":
		await drag_item(item_for(bought), center(shop.sell_area) + Vector2(0, 21))
	else:
		# Offscreen windows report a hardware pointer at (0, 0) to the
		# fountain mask. Exercise its real local hit test and drop callbacks
		# directly in render captures, without warping the user's mouse.
		var water: Vector2 = shop.sell_area.size * 0.5 + Vector2(0, 21)
		var payload := {"item_type":"piece", "item_instance":bought, "item_data":bought.data, "source_ui":item_for(bought)}
		var allowed := shop.sell_area._can_drop_data(water, payload)
		check(allowed, "The fountain's water mask accepts the inventory kit")
		if allowed:
			shop.sell_area._drop_data(water, payload)
		await settle()
	check(events.count(&"sale") == 1 and stats.get_money() > money and not main._extra_inventory.slot_pieces.has(bought), "A sold piece leaves once, sending Mana from the pool to the bag")
	var modifier: SlotModifierData = load("res://resources/slot_modifiers/slot_accumulator.tres")
	shop.shop_manager.available_modifiers.assign([modifier])
	shop._refresh_modifiers_shop()
	var stock_before: Array = shop.shop_manager.available_modifiers.duplicate()
	for candidate in 8:
		if main.is_inventory_full():
			break
		main._extra_inventory.add_slot_piece(SlotPieceInstance.new(piece))
	await settle()
	money = stats.get_money()
	shop._on_buy_modifier_pressed(0)
	check(events.count(&"full") == 1 and stats.get_money() == money and shop.shop_manager.available_modifiers == stock_before, "The full box rejects a purchase without a delivery or debit")
	main._extra_inventory.clear_all()
	await settle()
	shop._on_buy_modifier_pressed(0)
	await settle()
	check(events.count(&"gear") == 2 and events.count(&"delivery") == 2, "The modifier purchase moves exactly one machine to the box")
	shop.shop_manager.available_relics.assign([load("res://resources/relics/relic_alchemist.tres")])
	shop._refresh_relic_shop()
	shop._on_relic_seal_pressed()
	check(shop.shop_manager.relic_sealed and events.count(&"seal") == 2, "Both crystals bind the existing offering")
	shop._on_relic_seal_pressed()
	check(not shop.shop_manager.relic_sealed and events.count(&"unseal") == 2 and shop.shop_manager.available_relics.size() == 1, "Release reverses the two crystal paths without restocking")
	shop._on_relic_seal_pressed()
	shop._on_buy_relic_pressed(0)
	await settle()
	check(events.count(&"altar") == 1 and events.count(&"delivery") == 3 and not shop.shop_manager.relic_sealed, "Buying a sealed relic releases the altar, then travels to its actual slot")
	await move_mouse(center(shop.enter_panel_button))
	await button(true)
	await button(false)
	await settle()
	check(not shop.visible and events.count(&"return") == 1, "Returning from the shop clears the delivery and signals the panel once")
	var relic: RelicInstance = main._extra_inventory.relics[-1]
	var sockets: Array = main._relic_slot_uis
	main._on_relic_dropped(relic, sockets[0], null)
	await settle()
	check(events.count(&"equip") == 1 and sockets[0]._relic_instance == relic, "Attaching a relic responds at its final socket")
	var peer := RelicInstance.new(load("res://resources/relics/relic_alchemist.tres"))
	main._extra_inventory.add_relic(peer)
	main._on_relic_dropped(peer, sockets[1], null)
	await settle()
	main._on_relic_dropped(relic, sockets[2], sockets[0])
	await settle()
	check(events.count(&"transfer") == 1 and not events.has(&"relic_return") and sockets[1]._relic_instance == relic, "A socket move follows the compacted order without a spurious return")
	main._on_relic_clicked(relic)
	await settle()
	check(events.count(&"relic_return") == 1 and main._extra_inventory.relics.has(relic), "Detaching returns the same relic to its real inventory slot")
	var dest: SlotUI = main.grid_ui_slots[Vector2i.ZERO]
	var kit: ItemUI
	for slot in main.inventory_ui_slots:
		if slot.item_ui and slot.item_ui.item_data == modifier:
			kit = slot.item_ui
			break
	dest.current_slot_data.slot.set_meta("can_receive_modifiers", false)
	await drag_item(kit, center(dest))
	check(events.count(&"blocked") == 1 and main._extra_inventory.modifiers.has(modifier), "A rejected mount signals only on release and keeps the modifier in the box")
	check(not dest.has_node("FitAssembly"), "A blocked kit never starts fitting")
	dest.current_slot_data.slot.remove_meta("can_receive_modifiers")
	await drag_item(kit, center(dest))
	check(events.count(&"fit") == 1 and events.count(&"dust") == 1 and not main._extra_inventory.modifiers.has(modifier), "Fitting a valid modifier seats it once and kicks up dust")
	var fit := dest.get_node_or_null("FitAssembly")
	check(is_instance_valid(fit), "One valid kit starts a transient assembly")
	dest.update_slot_info(dest.current_slot_data)
	await settle()
	check(is_instance_valid(fit) and dest.get_node_or_null("FitAssembly") == fit, "An ordinary repaint keeps the same flight")
	var sample := make_rune()
	main.inventory_manager.add_rune(sample)
	await settle()
	for slot in main.inventory_ui_slots:
		if slot.rune_ui and slot.rune_ui.rune_instance == sample:
			await grab(slot.rune_ui)
			break
	var ground: SlotUI = main.grid_ui_slots[Vector2i(1,1)]
	await move_mouse(center(ground), true)
	await button(false)
	check(events.count(&"dust") == 2 and ground.current_slot_data.rune == sample, "A real rune drop lands without a delayed second impact")
	await create_timer(0.9).timeout
	check(not dest.has_node("FitAssembly") and dest._modifier_overlay.visible, "Fitting ends with the mounted equipment still bound")
	main._extra_inventory.add_modifier(modifier)
	await settle()
	for cell in main.inventory_ui_slots:
		if cell.item_ui and cell.item_ui.item_data == modifier:
			await drag_item(cell.item_ui, center(dest))
			break
	check(dest.has_node("FitAssembly") and events.count(&"fit") == 2 and not main._extra_inventory.modifiers.has(modifier), "Replacing the same kind of kit triggers one new assembly")
	main.grid_container.hide()
	await settle()
	main.grid_container.show()
	check(not dest.has_node("FitAssembly") and dest.current_slot_data.slot.slot_modifier_id == modifier.id, "Hiding the board clears flight without removing the modifier")
	stats.run.money = balance
	shop.feedback.gesture_started.disconnect(record)

func move_mouse(point: Vector2, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = point - pointer
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	pointer = point
	Input.parse_input_event(event)
	await settle()

func button(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pointer
	event.global_position = pointer
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	Input.parse_input_event(event)
	await settle()

func right_button(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pointer
	event.global_position = pointer
	event.button_index = MOUSE_BUTTON_RIGHT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT | (MOUSE_BUTTON_MASK_RIGHT if pressed else 0)
	event.pressed = pressed
	Input.parse_input_event(event)
	await settle()

func start_piece_drag(piece: SlotPieceInstance, coord: Vector2i) -> ItemUI:
	var item := item_for(piece)
	await move_mouse(center(item));await button(true)
	await move_mouse(pointer + Vector2(16,0), true)
	await move_mouse(center(main.grid_ui_slots[coord]), true)
	return item

func test_drag_rotation() -> void:
	var gestures: Array[StringName] = []
	var record := func(kind: StringName): gestures.append(kind)
	main.shop_ui.feedback.gesture_started.connect(record)
	var panel: PanelInstance = main._panel_manager.get_panel(0)
	main._extra_inventory.clear_all()
	var data: SlotPieceData = load("res://resources/slot_pieces/piece_l_shape.tres").duplicate()
	var modifier: SlotModifierData = load("res://resources/slot_modifiers/slot_accumulator.tres")
	data.slot_modifiers.assign([modifier, null, null])
	var piece := SlotPieceInstance.new(data)
	main._extra_inventory.add_slot_piece(piece);await settle()
	var original := piece.get_current_shape().duplicate()
	var item := await start_piece_drag(piece, Vector2i(3,0))
	check(viewport.gui_is_dragging(), "Rotation: native drag starts with left held")
	var shapes: Array = [
		[Vector2i(1,0),Vector2i(0,0),Vector2i(0,1)],
		[Vector2i(1,1),Vector2i(1,0),Vector2i(0,0)],
		[Vector2i(0,1),Vector2i(1,1),Vector2i(1,0)], original]
	for turn in 4:
		await right_button(true)
		check(viewport.gui_is_dragging(), "Rotation: right press preserves native drag")
		check(piece.get_current_shape() == shapes[turn], "Rotation: actual geometry turns clockwise in screen coordinates")
		var coords: Array[Vector2i] = []
		for offset in shapes[turn]:coords.append(Vector2i(3,0)+offset)
		check(main._piece_preview_coords == coords, "Rotation: stationary pointer updates highlighted cells immediately")
		var preview = viewport.find_child("DraggedPieceShape", true, false)
		check(preview != null and preview._cells.size() == 3, "Rotation: carried preview displays the actual piece cells")
		if preview:
			var step: int = preview._cell_size + preview._cell_gap
			for i in 3:check(preview._cells[i].position == Vector2(shapes[turn][i])*step, "Rotation: carried cell position follows orientation")
		var rotation := piece.current_rotation
		await right_button(false)
		check(viewport.gui_is_dragging() and piece.current_rotation == rotation, "Rotation: right release neither cancels nor rotates twice")
		await snap("piece-rotation-"+str(turn+1))
	check(piece.get_current_shape() == original, "Rotation: four clicks restore ordered shape and modifier indices")
	await right_button(true);await right_button(false)
	await move_mouse(Vector2(620,15),true)
	await right_button(true);await right_button(false)
	check(viewport.gui_is_dragging() and main._piece_preview_coords.is_empty(), "Rotation: outside-panel click does not revive stale highlights")
	await button(false)
	check(main._extra_inventory.slot_pieces.has(piece) and panel.mana_visual_groups.size()==1 and not piece.is_placed, "Rotation: cancel preserves item and creates no mana group")
	check(piece.get_current_shape()==shapes[1] and item.texture == preload("res://scripts/ui/shop_piece_kit.gd").texture_for(piece.get_current_shape()), "Rotation: cancellation retains chosen orientation in inventory")
	check(main._piece_preview_coords.is_empty(), "Rotation: cancellation clears all highlighted coordinates")
	# Reject an out-of-bounds domino, then place its rotated shape without another motion.
	main._extra_inventory.clear_all()
	var domino := SlotPieceInstance.new(load("res://resources/slot_pieces/piece_domino_gold.tres"))
	main._extra_inventory.add_slot_piece(domino);await settle()
	await start_piece_drag(domino, Vector2i(4,1))
	check(not main.can_place_piece_at_coord(domino,domino.data,Vector2i(4,1)), "Rotation: original out-of-bounds placement is rejected")
	await button(false)
	check(main._extra_inventory.slot_pieces.has(domino) and panel.mana_visual_groups.size()==1, "Rotation: out-of-bounds drop consumes nothing")
	await start_piece_drag(domino, Vector2i(3,1))
	await right_button(true);await right_button(false)
	await button(false)
	check(not main._extra_inventory.slot_pieces.has(domino) and panel.mana_visual_groups.size()==2, "Rotation: rotated valid drop consumes exactly one item and creates one group")
	check(panel.mana_visual_groups[-1].cells == [Vector2i(3,1),Vector2i(3,2)], "Rotation: placed mana group uses rotated ordered cells")
	check(main._piece_preview_coords.is_empty(), "Rotation: successful drop clears preview")
	await create_timer(0.14).timeout
	check(gestures.count(&"open") >= 2 and gestures.count(&"current") >= 2, "A successful expansion reveals each socket and circulates Mana through it")
	gestures.clear()
	panel.full_reset();main._generate_grid_ui();main._extra_inventory.clear_all();await settle()
	main._extra_inventory.add_slot_piece(piece);await settle()
	await start_piece_drag(piece,Vector2i(0,0));await right_button(true);await right_button(false);await button(false)
	check(main._extra_inventory.slot_pieces.has(piece) and data.slot_modifiers[0]==modifier and panel.mana_visual_groups.size()==1, "Rotation: rejected overlap retains same instance and modifier ordering")
	check(main._piece_preview_coords.is_empty(), "Rotation: rejected overlap clears highlights")
	check(not gestures.has(&"open") and not gestures.has(&"crack"), "An invalid overlap never animates a new socket")
	main.shop_ui.feedback.gesture_started.disconnect(record)
	# Place the asymmetric decorated piece with a real right click at a legal anchor.
	await start_piece_drag(piece,Vector2i(3,0));await right_button(true);await right_button(false)
	var placed_shape := piece.get_current_shape().duplicate()
	await button(false)
	check(not main._extra_inventory.slot_pieces.has(piece) and panel.mana_visual_groups.size()==2, "Rotation: decorated piece drops without another pointer motion")
	check(main.grid_manager.get_slot(Vector2i(3,0)+placed_shape[0]).slot.slot_modifier_id==modifier.id, "Rotation: modifier remains on its original cell index after placement")
	for i in range(1,3):check(main.grid_manager.get_slot(Vector2i(3,0)+placed_shape[i]).slot.slot_modifier_id=="", "Rotation: modifier does not leak onto other rotated cells")
	panel.full_reset();main._generate_grid_ui()
	main._extra_inventory.clear_all();await settle()
	# Other native drag types keep their existing right-click behavior and contents.
	main._extra_inventory.add_modifier(modifier);await settle()
	var modifier_item: ItemUI
	for inventory in main.inventory_ui_slots:
		if inventory.item_ui and inventory.item_ui.item_type==ItemUI.ItemType.MODIFIER:modifier_item=inventory.item_ui
	await move_mouse(center(modifier_item));await button(true);await move_mouse(pointer+Vector2(16,0),true)
	await right_button(true);await right_button(false);await button(false)
	check(main._extra_inventory.modifiers.has(modifier) and panel.mana_visual_groups.size()==1, "Rotation: modifier right click preserves existing contents and creates no piece")
	main._extra_inventory.clear_all();await settle()
	var corner := SlotPieceInstance.new(data)
	main._extra_inventory.add_slot_piece(corner);await settle()
	await start_piece_drag(corner,Vector2i(2,2))
	check(not main.can_place_piece_at_coord(corner,data,Vector2i(2,2)) and main.grid_ui_slots[Vector2i(2,2)].buff_rect.color.r>0.5, "Rotation: corner initially overlaps and shows red")
	for turn in 3:await right_button(true);await right_button(false)
	check(main.can_place_piece_at_coord(corner,data,Vector2i(2,2)) and main.grid_ui_slots[Vector2i(3,2)].buff_rect.color.g>0.5, "Rotation: stationary corner becomes valid and green after three clicks")
	await button(false)
	check(not main._extra_inventory.slot_pieces.has(corner) and panel.mana_visual_groups[-1].cells==[Vector2i(2,3),Vector2i(3,3),Vector2i(3,2)], "Rotation: immediate release commits newly valid corner shape")
	panel.full_reset();main._generate_grid_ui();main._extra_inventory.clear_all();await settle()
	corner = SlotPieceInstance.new(data)
	main._extra_inventory.add_slot_piece(corner);await settle()
	await start_piece_drag(corner,Vector2i(2,2))
	for turn in 2:await right_button(true);await right_button(false)
	# All three final events are dispatched in the same frame: no deferred work
	# or timer may be required between rotation and the user's left release.
	for edge in [[MOUSE_BUTTON_RIGHT,true,3],[MOUSE_BUTTON_RIGHT,false,1],[MOUSE_BUTTON_LEFT,false,0]]:
		var event := InputEventMouseButton.new()
		event.position=pointer;event.global_position=pointer
		event.button_index=edge[0];event.pressed=edge[1];event.button_mask=edge[2]
		Input.parse_input_event(event)
	await settle()
	check(not viewport.gui_is_dragging() and not main._extra_inventory.slot_pieces.has(corner) and panel.mana_visual_groups.size()==2, "Rotation: same-frame right press/release and left release commit newly valid shape")
	check(main._piece_preview_coords.is_empty(), "Rotation: same-frame drop leaves no delayed highlight or ghost")
	panel.full_reset();main._generate_grid_ui();main._extra_inventory.clear_all();await settle()

func test_mature_constructor() -> void:
	for folder in ["res://resources/panels","res://resources/slot_pieces"]:
		for name in DirAccess.get_files_at(folder):
			if not name.ends_with(".tres"):continue
			var data:=load(folder+"/"+name)
			var shapes:Array=[]
			if data is PanelData:shapes.append(data.get_initial_unlocked_positions())
			elif data is SlotPieceData:
				for rotation in 4:shapes.append(data.get_rotated_shape(rotation))
			for coords in shapes:
				for epoch in [0,137]:
					var group:=ManaPieceVisual.new(name,coords,0,0.25,{"tick":epoch,"accumulator":0.0,"frame":-1})
					check(group.loop_seeded and group.energy()>0.001,"Installed domain has mature height and velocity immediately: "+name+" epoch"+str(epoch))
					var h:=group.heights.duplicate();var v:=group.velocities.duplicate()
					for tick in 96:group.step_fixed()
					var error_h:=0.0;var error_v:=0.0
					for i in group.active:
						error_h=maxf(error_h,absf(group.heights[i]-h[i]));error_v=maxf(error_v,absf(group.velocities[i]-v[i]))
					check(error_h<0.00002 and error_v<0.00002,"Mature constructor remains periodic in both fields: "+name+" epoch"+str(epoch))
	# Parameter invalidation is independent of JSON's harmless last-digit rounding.
	var original:Dictionary=ManaPieceVisual.LOOP_BANK.get_meta("parameters")
	var changed:=original.duplicate();changed.speed+=1.0
	ManaPieceVisual.LOOP_BANK.set_meta("parameters",changed)
	var unsupported:=ManaPieceVisual.new("invalid-recipe",[Vector2i.ZERO])
	check(not unsupported.loop_seeded,"Changed physics parameters invalidate the precomputed bank")
	ManaPieceVisual.LOOP_BANK.set_meta("parameters",original)

func test_half_speed_clock() -> void:
	var clock:={"tick":0,"accumulator":0.0,"frame":-1}
	var shape:Array[Vector2i]=[Vector2i.ZERO,Vector2i.DOWN,Vector2i.ONE]
	var group:=ManaPieceVisual.new("slow",shape,0,0.0,clock)
	var peer:=ManaPieceVisual.new("peer",[Vector2i.ZERO],0,0.25,clock)
	var reference:=ManaPieceVisual.new("reference",shape)
	var initial:=group.heights.duplicate()
	var tick_at_half:=0
	for frame in 192:
		# Replay deterministic 60Hz wall frames; many slots share each same frame.
		clock.frame=-1;group._last_frame=-1;peer._last_frame=-1
		for cell in 9:group.advance_frame(1.0/60.0)
		for cell in 3:peer.advance_frame(1.0/60.0)
		if frame%2==1:reference.step_fixed()
		if frame==95:tick_at_half=clock.tick
	check(tick_at_half==48 and clock.tick==96,"Half-speed playback:1.6 wall seconds advances48ticks;3.2seconds advances96")
	check(group.step_count==96 and peer.step_count==96,"Shared slot and group calls advance the panel clock only once per frame")
	check(group.heights==reference.heights and group.velocities==reference.velocities,"Half-speed replays exactly the unchanged fixed-integrator trajectory")
	var error:=0.0
	for i in group.active:error=maxf(error,absf(group.heights[i]-initial[i]))
	check(error<0.00002,"Same mature loop closes after3.2seconds of wall time")
	var late:=ManaPieceVisual.new("late",[Vector2i.ZERO],0,0.25,clock)
	check(late.loop_seeded and late.clock_tick==96 and late.energy()>0.001,"New placement starts mature at the slowed shared epoch")
	check(late.phase_seconds==peer.phase_seconds and group.phase_seconds!=peer.phase_seconds,"Slowing preserves per-piece phase offsets")


func test_fountain_pedestals() -> void:
	var shop: ShopUI = main.shop_ui
	var pool := shop.get_node_or_null("FountainArt/ManaSurface")
	check(pool != null and pool.has_method("active_wave_count"), "The production fountain exposes the active pedestal waves")
	if pool == null or not pool.has_method("active_wave_count"):
		return
	var stats := root.get_node("Stats")
	var balance: int = stats.get_money()
	var manager: ShopManager = shop.shop_manager
	manager.reset_elemental_probabilities()
	await click_control(main.enter_shop_button)
	check(shop.visible and pool.active_wave_count() == 0, "Entering the shop does not simulate a paid pedestal")
	var initial := manager.elemental_weights.duplicate()
	var stock := manager.available_runes.duplicate()
	stats.run.money = 0
	await click_control(shop.get_node("ElementPedestals/Fire"))
	check(stats.get_money() == 0 and manager.elemental_weights == initial and manager.available_runes == stock, "Refusing an unfunded elemental click preserves Mana, weights and offers")
	check(pool.active_wave_count() == 0, "An unfunded pedestal launches no wave")
	stats.run.money = 6
	await click_control(shop.get_node("ElementPedestals/Repeat"))
	check(stats.get_money() == 5 and manager.elemental_weights == initial, "Neutral spends one Mana without changing any elemental weight")
	check(pool.active_wave_count() == 1 and pool.last_pedestal == "neutral", "A paid neutral click starts exactly one wave at the top stone")
	var buttons := ["Fire", "Water", "Earth", "Air", "Spirit"]
	var elements := [GameEnums.Element.FIRE, GameEnums.Element.WATER, GameEnums.Element.EARTH, GameEnums.Element.AIR, GameEnums.Element.SPIRIT]
	var origins := ["fire", "water", "earth", "air", "soul"]
	for i in buttons.size():
		var prior := manager.elemental_weights.duplicate()
		var chosen: int = elements[i]
		var weight: float = prior[chosen]
		await click_control(shop.get_node("ElementPedestals/" + buttons[i]))
		check(stats.get_money() == 4 - i and manager.available_runes.size() == 3, buttons[i] + " spends exactly one Mana and stocks three runes")
		check(pool.active_wave_count() > 0 and pool.last_pedestal == origins[i], buttons[i] + " launches the wave from its own stone")
		if i == 0:
			check(pool.active_wave_count() == 2, "A second paid click overlaps the neutral wave")
		for key in prior:
			var expected: float = weight + 0.2 if key == chosen else prior[key] * (0.8 - weight) / (1.0 - weight)
			check(is_equal_approx(manager.elemental_weights[key], expected), buttons[i] + " redistributes weight proportionally for element " + str(key))
	await create_timer(2.1).timeout
	check(pool.active_wave_count() == 0, "Pedestal waves settle without another purchase")
	stats.run.money = 1
	await click_control(shop.get_node("ElementPedestals/Fire"))
	check(pool.active_wave_count() == 1, "Another paid click can start after the water settles")
	var paid_mix := manager.elemental_weights.duplicate()
	await click_control(shop.enter_panel_button)
	check(not shop.visible and pool.active_wave_count() == 0, "Leaving the shop clears all pending pedestal waves")
	await click_control(main.enter_shop_button)
	check(shop.visible and pool.active_wave_count() == 0 and manager.elemental_weights == paid_mix, "Reopening keeps the paid mixture without replaying old waves")
	await click_control(shop.enter_panel_button)
	stats.run.money = balance
