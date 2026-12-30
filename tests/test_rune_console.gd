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
	await verify_restart(console)
	if current_scene: current_scene.queue_free()
	await process_frame
	print("RUNE CONSOLE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func click_control(button: Control) -> void:
	var window := button.get_viewport()
	var point := button.get_global_rect().get_center()
	if window != root:
		point += Vector2(window.position)
		window = root
	var move := InputEventMouseMotion.new()
	move.position = point
	move.global_position = point
	window.push_input(move,true)
	await process_frame
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = point
		event.global_position = point
		window.push_input(event,true)
		await process_frame

func verify_restart(console: Node) -> void:
	const Profile := preload("res://scripts/tutorial/lapidario/registro.gd")
	var profile := Profile.new()
	profile.skip_tutorials()
	profile.earn_book("cinzento")
	profile.store("cientista",{"step":"buy"})
	profile.open_shop_parts([1,2,3])
	profile.mark_shop_seen([1])
	profile.mark_lesson("neutro")
	profile.mark_tried("elementos")
	profile.relic_round_played()
	var before := profile.db.encode_to_text()
	var history: Dictionary = root.get_node("Stats").history.duplicate(true)
	var sound: float = root.get_node("SoundManager").master_volume
	key(KEY_TAB)
	await process_frame
	var button := console.get_node_or_null("Popup/Rows/Restart")
	check(button != null and button.is_visible_in_tree(),"Tab offers a fresh start")
	if not button: return
	await capture_reset("Console")
	await click_control(button)
	for i in 4: await process_frame
	var dialog = current_scene.get_node_or_null("ResetProgress")
	check(dialog != null and dialog.visible and paused,"Reset requires confirmation")
	if not dialog: return
	await capture_reset("Confirmar")
	await click_control(dialog.get_cancel_button())
	for i in 3: await process_frame
	check(not paused and Profile.new().db.encode_to_text()==before,"Cancel preserves the entire profile")
	key(KEY_TAB)
	await process_frame
	await click_control(button)
	for i in 4: await process_frame
	dialog = current_scene.get_node_or_null("ResetProgress")
	if not dialog:
		check(false,"Reset can be reopened")
		return
	set_meta(&"title_shown",true)
	set_meta(&"shelf_selection",3)
	set_meta(&"tutorial_world",1)
	set_meta(&"grimoire_choice",Vector2i(3,1))
	await click_control(dialog.get_ok_button())
	for i in 12: await process_frame
	check(current_scene and current_scene.scene_file_path=="res://scenes/entrance.tscn" and not paused,"Reset returns to the entrance")
	if not current_scene or not current_scene.get("pause_menu"): return
	var menu = current_scene.pause_menu
	check(menu.splash != null and menu.guided(0) and not menu.available(1) and menu.index==0,"Title and first Lapidário lesson")
	var after := Profile.new()
	check(after.db.get_sections().is_empty() and after.pending_books().is_empty(),"No checkpoints, shop, feats or lesson flags survive")
	var fallback := ConfigFile.new()
	check(fallback.load(Profile.PATH+".bak")==OK and fallback.get_sections().is_empty(),"Fallback is clean")
	var backup := ConfigFile.new()
	check(backup.load(Profile.PATH+".before_reset")==OK and backup.encode_to_text()==before,"Pre-reset copy is recoverable")
	check(root.get_node("Stats").history==history and root.get_node("SoundManager").master_volume==sound,"Statistics and sound survive")
	for screen in ["title","shelf"]:
		key(KEY_TAB)
		for i in 4: await process_frame
		dialog = current_scene.get_node_or_null("ResetProgress")
		check(dialog!=null and dialog.visible,"Tab opens the developer option on the "+screen)
		if not dialog:return
		await click_control(dialog.get_cancel_button())
		for i in 3:await process_frame
		check(not paused and (menu.splash!=null)==(screen=="title"),"Cancel returns to the "+screen)
		if screen=="title":
			key(KEY_ENTER)
			await create_timer(0.55,true).timeout
	check(current_scene.shelf.unlocked(0) and not current_scene.shelf.unlocked(1),"Fresh shelf offers only Lapidário")
	key(KEY_ENTER)
	await create_timer(1.0,true).timeout
	var first = current_scene.lesson
	check(first and first.step==0,"The first tutorial starts at the beginning")
	if not first:return
	key(KEY_TAB)
	for i in 4:await process_frame
	var lesson_console = first.board.get_node("RuneConsole")
	check(lesson_console.popup.visible,"The tutorial retains the developer catalog")
	await click_control(lesson_console.get_node("Popup/Rows/Restart"))
	for i in 4:await process_frame
	dialog = current_scene.get_node_or_null("ResetProgress")
	check(dialog!=null,"Tutorial input allows the reset option")
	if not dialog:return
	await click_control(dialog.get_ok_button())
	for i in 10:await process_frame
	check(current_scene.pause_menu.splash!=null and not paused and not Profile.new().done("lapidario"),"Reset also exits an active tutorial")

func capture_reset(_tag:String) -> void:
	pass
