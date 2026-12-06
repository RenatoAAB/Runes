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
	var group_count:=panel.mana_visual_groups.size()
	await drag_item(item_for(piece),Vector2(620,15))
	check(main._extra_inventory.get_available_slot_pieces().has(piece) and panel.mana_visual_groups.size()==group_count,"Cancelled drag preserves inventory and group identities")
	await drag_item(item_for(piece),center(main.grid_ui_slots[Vector2i(0,0)]))
	check(main._extra_inventory.get_available_slot_pieces().has(piece) and panel.mana_visual_groups.size()==group_count,"Rejected overlap creates no group and consumes nothing")
	await drag_item(item_for(piece),center(main.grid_ui_slots[Vector2i(3,0)]))
	check(not main._extra_inventory.get_available_slot_pieces().has(piece) and panel.mana_visual_groups.size()==group_count+1,"Real valid drop consumes one item and creates one group")
	var added: ManaPieceVisual=panel.mana_visual_groups[-1]
	check(added.cells.size()==3 and added.phase_seconds!=starter.phase_seconds,"Placed L has its own domain and stable distinct phase")
	check(added.loop_seeded and added.energy()>0.001,"Actual placement immediately starts in mature loop at current panel epoch")
	check(main.grid_ui_slots[Vector2i(3,0)]._mana_group==added,"Placed piece automatically receives selected appearance")
	await snap("mana-real-placement")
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
	# Exact A/B/A epoch regression: hidden panel must not advance the old panel.
	panel.full_reset();main._generate_grid_ui();await settle()
	starter=panel.mana_visual_groups[0]
	var manager=main._panel_manager;manager.unlock_panel(1);manager.switch_to_panel(1);await settle()
	var tick: int=panel.mana_visual_clock.tick;old_field=starter.heights.duplicate()
	await create_timer(0.15).timeout
	check(panel.mana_visual_clock.tick==tick and starter.heights==old_field,"A-B switch freezes hidden A clock and field together")
	manager.switch_to_panel(0);await settle()
	check(main.grid_ui_slots[Vector2i(0,0)]._mana_group==starter,"A-B-A restores persistent piece identity")
	panel.full_reset();await settle()
	check(panel.mana_visual_groups.size()==1 and panel.mana_visual_groups[0]!=starter,"Full reset discards old groups and rebuilds starter")
	check(panel.mana_visual_groups[0].loop_seeded and panel.mana_visual_groups[0].energy()>0.001,"Reset constructs an already moving starter")
	check(main.grid_ui_slots[Vector2i(0,0)]._mana_group==panel.mana_visual_groups[0],"Full reset rebinds visible material through existing signals")
	FileAccess.open("res://tests/mana-results.json",FileAccess.WRITE).store_string(JSON.stringify(cases,"\t"))
	print("MANA INTEGRATION: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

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
	check(piece.get_current_shape()==shapes[1] and item._piece_preview_grid._cells[0].position.x>0, "Rotation: cancellation retains chosen orientation in inventory")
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
	panel.full_reset();main._generate_grid_ui();main._extra_inventory.clear_all();await settle()
	main._extra_inventory.add_slot_piece(piece);await settle()
	await start_piece_drag(piece,Vector2i(0,0));await right_button(true);await right_button(false);await button(false)
	check(main._extra_inventory.slot_pieces.has(piece) and data.slot_modifiers[0]==modifier and panel.mana_visual_groups.size()==1, "Rotation: rejected overlap retains same instance and modifier ordering")
	check(main._piece_preview_coords.is_empty(), "Rotation: rejected overlap clears highlights")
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
