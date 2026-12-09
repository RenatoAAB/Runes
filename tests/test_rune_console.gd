extends SceneTree
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func key(code: Key, unicode_value := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.unicode = unicode_value
		event.pressed = down
		root.push_input(event, true)

func enter_text(console: Node, text: String) -> void:
	console.query.grab_focus()
	console.query.select_all()
	for c in text:
		key(c.to_upper().unicode_at(0) as Key, c.unicode_at(0))
	await process_frame
	await process_frame

func select_row(console: Node, index: int) -> void:
	var point: Vector2 = console.matches.global_position + console.matches.get_item_rect(index).get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)
		await process_frame

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):
		quit(2)
		return
	# Open the script first, as the editor can do before the main scene is loaded.
	var console_script := load("res://scripts/debug/rune_console.gd") as GDScript
	var console_scene := load("res://scenes/debug/rune_console.tscn") as PackedScene
	var standalone := console_scene.instantiate()
	var bound: bool = console_script != null and standalone.get_script() == console_script
	check(bound, "Loading the console script first preserves the scene root script")
	standalone.free()
	if not bound:
		quit(1)
		return
	root.size = Vector2i(640,360)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 4: await process_frame
	var console = main.get_node("RuneConsole")
	key(KEY_TAB)
	for i in 3: await process_frame
	check(console.popup.visible and console.query.has_focus() and console.matches.item_count > 10, "Tab opens the catalog prompt in the current game")
	key(KEY_DOWN)
	check(console.matches.get_selected_items() == PackedInt32Array([1]), "Down selects the next catalog entry")
	await enter_text(console, "painel ácido @2,3")
	check(console.matches.item_count == 1 and console.matches.get_item_metadata(0).id == "acido", "Typing matches accented names and IDs")
	key(KEY_ENTER)
	await process_frame
	var spot: GridSlot = main.grid_manager.get_slot(Vector2i(1,2))
	check(spot.rune != null and spot.rune.data.id == "acido" and main.grid_ui_slots[Vector2i(1,2)].rune_ui.rune_instance == spot.rune, "Enter inserts directly into the addressed live panel cell")
	var existing := spot.rune
	key(KEY_ENTER)
	check(spot.rune == existing and console.status.text.contains("ocupada"), "Occupied coordinates preserve the original instance")
	await enter_text(console, "painel plasma @5,5")
	key(KEY_ENTER)
	check(main.grid_manager.get_slot(Vector2i(4,4)).rune == null, "Locked panel cells are skipped")
	await enter_text(console, "painel plasma @0,6")
	key(KEY_ENTER)
	check(console.status.text.contains("fora"), "Invalid coordinates are rejected")
	await enter_text(console, "painel plasma")
	key(KEY_ENTER)
	await process_frame
	check(main.grid_manager.get_slot(Vector2i.ZERO).rune != null and main.grid_manager.get_slot(Vector2i.ZERO).rune.data.id == "plasma", "An unaddressed panel command uses the first open cell")
	var initial: int = main.inventory_manager.get_rune_count()
	await enter_text(console, "inv quartzo")
	await select_row(console, 0)
	var shown := false
	for cell in main.inventory_ui_slots:
		if cell.rune_ui and cell.rune_ui.rune_instance.data.id == "quartzo": shown = true
	check(main.inventory_manager.get_rune_count() == initial + 1 and shown, "Clicking a catalog result adds one visible rune to the live inventory")
	for i in main.inventory_manager.max_slots + 1:
		key(KEY_ENTER)
	var full_count: int = main.inventory_manager.get_rune_count()
	key(KEY_ENTER)
	check(main.inventory_manager.get_rune_count() == full_count and console.status.text.contains("cheio"), "Full inventory rejects further insertions")
	await enter_text(console, "zzinexistente")
	key(KEY_ENTER)
	check(console.matches.item_count == 0 and main.inventory_manager.get_rune_count() == full_count, "Unknown names do not insert runes")
	key(KEY_ESCAPE)
	await process_frame
	check(not console.popup.visible and spot.rune == existing, "Closing the console keeps changes in the game")
	key(KEY_TAB)
	await process_frame
	key(KEY_TAB)
	await process_frame
	check(not console.popup.visible, "Tab also closes the console")
	main.queue_free()
	await process_frame
	print("RUNE CONSOLE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
