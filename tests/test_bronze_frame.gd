extends SceneTree
## Exercise the actual Overclock offer and placement path in an isolated test profile.
const Frame = preload("res://scripts/ui/bronze_frame.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(2)
		return
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 12:
		await process_frame
	main._on_enter_shop_pressed()
	for i in 5:
		await process_frame
	main._on_view_panel_requested()
	for i in 5:
		await process_frame
	var panel = main._panel_manager.get_active_panel()
	var market = main.shop_ui.shop_manager
	root.get_node("Stats").run.money = 1000
	var modifier = load("res://resources/slot_modifiers/slot_igniter.tres")
	var atlas := Frame.SHEET.get_image()
	var cases := 0
	for id in Frame.CUTS:
		var standard := load("res://resources/slot_pieces/piece_%s.tres" % id) as SlotPieceData
		market._piece_pool.assign([standard])
		market.available_pieces.assign([standard])
		market._available_piece_rotations.assign([0])
		market.overclock_purchased_this_round = false
		if not market.buy_overclock():
			check(false, "Overclock purchase failed")
			continue
		var extra = market.available_pieces.back()
		check(extra != standard and not extra.get_meta("can_receive_modifiers", true), id + " offer")
		check(standard.get_meta("can_receive_modifiers", true), id + " base unchanged")
		var expected := atlas.get_region(Frame.CUTS[id])
		for turn in 4:
			for special in [true, false]:
				panel.full_reset()
				var piece := SlotPieceInstance.new(extra if special else standard)
				for i in turn:
					piece.rotate_clockwise()
				var shape := piece.get_current_shape()
				var anchor := Vector2i(-1, -1)
				for y in 5:
					for x in 5:
						if anchor.x < 0 and panel.can_place_piece(shape, Vector2i(x, y)):
							anchor = Vector2i(x, y)
				var label := "%s turn %d special %s" % [id, turn, special]
				check(anchor.x >= 0, label + " anchor")
				check(panel.unlock_slots_from_piece(piece.data, anchor, shape, piece) == shape.size(), label + " placed")
				main._generate_grid_ui()
				await process_frame
				var starter = main.grid_ui_slots[Vector2i.ZERO]._mana_material
				check(starter.get_shader_parameter("bronze_frame") == null, label + " starter")
				var shared: Texture2D
				for offset in shape:
					var coord := anchor + offset
					var ui = main.grid_ui_slots[coord]
					var cell = main.grid_manager.get_slot(coord)
					var mat: ShaderMaterial = ui._mana_material
					var frame: Texture2D = mat.get_shader_parameter("bronze_frame")
					check((frame != null) == special, label + " frame")
					check(modifier.can_apply_to_slot(cell.slot) != special, label + " eligibility")
					check(mat.get_shader_parameter("wave_field") == ui._mana_group.field_texture, label + " live ether")
					if frame:
						check(mat.get_shader_parameter("bronze_enabled") == true, label + " enabled")
						check(shared == null or shared == frame, label + " same piece")
						shared = frame
						ui.update_slot_info(cell)
						check(ui._mana_material.get_shader_parameter("bronze_frame") == frame, label + " refresh")
				if special and shared:
					cases += 1
					check(shared.get_image().get_data() == expected.get_data(), label + " pixels")
			expected.rotate_90(COUNTERCLOCKWISE)
	check(cases == 16, "all four rotations for all four shapes")
	print("BRONZE %d orientations, %d checks, %d failures" % [cases, checks, failures])
	quit(int(failures > 0))

